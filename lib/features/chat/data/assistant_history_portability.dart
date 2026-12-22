part of 'chat_repository.dart';

/// Local text transcripts independent of the encrypted Assistant sync format.
class AssistantHistoryPortability {
  AssistantHistoryPortability(this._repository);

  final ChatRepository _repository;

  Future<Uint8List> exportJson() async {
    final db = _repository._db;
    final history = await db.transaction(() async {
      final conversations =
          await (db.select(db.chatConversations)
                ..where((table) => table.isPrivate.not())
                ..orderBy([
                (table) => OrderingTerm.desc(table.updatedAt),
                (table) => OrderingTerm.asc(table.id),
              ]))
              .get();
      final table = db.chatMessages;
      final messages =
          await (db.selectOnly(table)
                ..addColumns([
                  table.id,
                  table.conversationId,
                  table.syncId,
                  table.role,
                  table.content,
                  table.createdAt,
                ])
                ..where(table.role.isIn(_portableRoles) & table.sealed.not())
                ..orderBy([
                  OrderingTerm.asc(table.createdAt),
                  OrderingTerm.asc(table.id),
                ]))
              .get();
      final grouped = <int, List<Map<String, Object>>>{};
      for (final message in messages) {
        final content = message.read(table.content)!;
        if (content.trim().isEmpty) continue;
        final conversationId = message.read(table.conversationId)!;
        final createdAt = message.read(table.createdAt)!;
        (grouped[conversationId] ??= []).add({
          'id':
              message.read(table.syncId) ??
              _portableId(
                'luma-message',
                '${message.read(table.id)}:$createdAt',
              ),
          'role': message.read(table.role)!,
          'content': content,
          'createdAt': createdAt.millisecondsSinceEpoch,
        });
      }
      return {
        'format': _portableFormat,
        'version': _portableVersion,
        'conversations': [
          for (final row in conversations)
            if (grouped.containsKey(row.id))
              {
                'id':
                    row.syncId ??
                    _portableId('luma-chat', '${row.id}:${row.createdAt}'),
                'title': row.title,
                'createdAt': row.createdAt.millisecondsSinceEpoch,
                'updatedAt': row.updatedAt.millisecondsSinceEpoch,
                'pinned': row.pinned,
                'archived': row.archived,
                'messages': grouped[row.id],
              },
        ],
      };
    });
    return compute(_encodeAssistantHistory, history);
  }

  /// Adds missing transcripts in a single transaction. Returns the number
  /// added, leaving existing chats and deletion tombstones intact.
  Future<int> importJson(Uint8List bytes) async {
    final history = await compute(_decodeAssistantHistory, bytes);
    final db = _repository._db;
    return db.transaction(() async {
      final tombstones = await db.select(db.chatTombstones).get();
      final table = db.chatConversations;
      final local = await (db.selectOnly(
        table,
      )..addColumns([table.syncId])).get();
      final known = {
        for (final row in local) row.read(table.syncId),
        for (final row in tombstones) row.syncId,
      };
      final importedAt = DateTime.now().microsecondsSinceEpoch;
      var imported = 0;
      for (final conversation in history) {
        if (!known.add(conversation.id)) continue;
        final conversationId = await db
            .into(table)
            .insert(
              ChatConversationsCompanion.insert(
                syncId: Value(conversation.id),
                title: ChatRepository._clipText(conversation.title, 200),
                createdAt: Value(conversation.createdAt),
                updatedAt: Value(conversation.updatedAt),
                pinned: Value(conversation.pinned),
                archived: Value(conversation.archived),
                archiveChangedAt: Value(
                  conversation.archived ? importedAt : null,
                ),
              ),
            );
        await db.batch((batch) {
          batch.insertAll(db.chatMessages, [
            for (final message in conversation.messages)
              ChatMessagesCompanion.insert(
                syncId: Value(message.id),
                conversationId: conversationId,
                role: message.role,
                content: message.content,
                createdAt: Value(message.createdAt),
              ),
          ]);
        });
        imported++;
      }
      return imported;
    });
  }
}

const _portableFormat = 'luma-assistant-history';
const _portableVersion = 1;
const _portableRoles = {'user', 'assistant'};
const _unsupportedHistory = FormatException('Unsupported chat history JSON.');
final _portableIdPattern = RegExp(r'^[0-9a-f]{32}$');

typedef _PortableConversation = ({
  String id,
  String title,
  DateTime createdAt,
  DateTime updatedAt,
  bool pinned,
  bool archived,
  List<_PortableMessage> messages,
});

typedef _PortableMessage = ({
  String id,
  String role,
  String content,
  DateTime createdAt,
});

Uint8List _encodeAssistantHistory(Map<String, Object> history) =>
    Uint8List.fromList(utf8.encode(jsonEncode(history)));

List<_PortableConversation> _decodeAssistantHistory(Uint8List bytes) {
  final raw = jsonDecode(utf8.decode(bytes));
  if (raw is Map &&
      raw['format'] == _portableFormat &&
      raw['version'] == _portableVersion) {
    final conversations = raw['conversations'];
    if (conversations is! List) throw _unsupportedHistory;
    final parsed = <_PortableConversation>[];
    final chatIds = <String>{};
    final messageIds = <String>{};
    for (final item in conversations) {
      final conversation = _decodeLumaConversation(item);
      if (conversation == null || !chatIds.add(conversation.id)) continue;
      if (conversation.messages.any((message) => !messageIds.add(message.id))) {
        throw _unsupportedHistory;
      }
      parsed.add(conversation);
    }
    return parsed;
  }
  if (raw is List) {
    final claudeConversations = raw.whereType<Map>().where(
      (item) => item.containsKey('chat_messages'),
    );
    if (claudeConversations.isNotEmpty) {
      return [
        for (final item in claudeConversations)
          ?_decodeClaudeConversation(item),
      ];
    }
    return [for (final item in raw) ?_decodeChatGptConversation(item)];
  }
  throw _unsupportedHistory;
}

String _portableId(String namespace, String value) => sha256
    .convert(utf8.encode('$namespace:$value'))
    .toString()
    .substring(0, 32);

// Sync orders messages with the same timestamp by ID. The prefix preserves
// the order of those messages in the source transcript.
String _orderedPortableMessageId(String namespace, String value, int index) {
  final order = index.toRadixString(16).padLeft(8, '0');
  return '$order${_portableId(namespace, value).substring(0, 24)}';
}

String _requirePortableId(Object? value) {
  if (value is String && _portableIdPattern.hasMatch(value)) return value;
  throw _unsupportedHistory;
}

DateTime? _dateFromMillis(Object? value) {
  if (value is! int || value < -8640000000000000 || value > 8640000000000000) {
    return null;
  }
  return DateTime.fromMillisecondsSinceEpoch(value, isUtc: true);
}

DateTime? _dateFromSeconds(Object? value) =>
    value is num && value.isFinite && value.abs() <= 8640000000000
    ? _dateFromMillis((value * 1000).round())
    : null;

_PortableConversation? _decodeLumaConversation(Object? raw) {
  if (raw is! Map) throw _unsupportedHistory;
  final id = _requirePortableId(raw['id']);
  final title = raw['title'];
  final createdAt = _dateFromMillis(raw['createdAt']);
  final updatedAt = _dateFromMillis(raw['updatedAt']);
  final rawMessages = raw['messages'];
  if (title is! String ||
      createdAt == null ||
      updatedAt == null ||
      rawMessages is! List) {
    throw _unsupportedHistory;
  }
  final messages = <_PortableMessage>[];
  final messageIds = <String>{};
  for (final rawMessage in rawMessages) {
    if (rawMessage is! Map) throw _unsupportedHistory;
    final role = rawMessage['role'];
    final content = rawMessage['content'];
    final sentAt = _dateFromMillis(rawMessage['createdAt']);
    final messageId = _requirePortableId(rawMessage['id']);
    if (role is! String ||
        !_portableRoles.contains(role) ||
        content is! String ||
        sentAt == null ||
        !messageIds.add(messageId)) {
      throw _unsupportedHistory;
    }
    if (content.trim().isNotEmpty) {
      messages.add((
        id: messageId,
        role: role,
        content: content,
        createdAt: sentAt,
      ));
    }
  }
  if (messages.isEmpty) return null;
  return (
    id: id,
    title: title,
    createdAt: createdAt,
    updatedAt: updatedAt,
    pinned: raw['pinned'] == true,
    archived: raw['archived'] == true,
    messages: messages,
  );
}

_PortableConversation? _decodeChatGptConversation(Object? raw) {
  if (raw is! Map || raw['mapping'] is! Map) throw _unsupportedHistory;
  final mapping = raw['mapping'] as Map;
  if (mapping.isEmpty) return null;
  final currentNode = raw['current_node'] ?? _latestChatGptNode(mapping);
  final branch = <(String, Map)>[];
  final visited = <String>{};
  Object? key = currentNode;
  while (key != null) {
    if (key is! String || !visited.add(key)) throw _unsupportedHistory;
    final node = mapping[key];
    if (node is! Map) throw _unsupportedHistory;
    branch.add((key, node));
    key = node['parent'];
  }
  if (branch.isEmpty) return null;
  final externalId = raw['id'] ?? raw['conversation_id'];
  final sourceId = externalId is String && externalId.isNotEmpty
      ? externalId
      : branch.reversed
            .firstWhere(
              (entry) => entry.$2['message'] is Map,
              orElse: () => branch.last,
            )
            .$1;
  final id = _portableId('chatgpt-chat', sourceId);
  final createdAt = _dateFromSeconds(raw['create_time']);
  var lastSentAt =
      createdAt ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
  final messages = <_PortableMessage>[];
  for (final (nodeId, node) in branch.reversed) {
    final message = node['message'];
    if (message is! Map) continue;
    final author = message['author'];
    final role = author is Map ? author['role'] : null;
    if (role is! String || !_portableRoles.contains(role)) continue;
    final content = _visibleChatGptText(message);
    if (content == null) continue;
    final sentAt = _dateFromSeconds(message['create_time']) ?? lastSentAt;
    messages.add((
      id: _orderedPortableMessageId(
        'chatgpt-message',
        '$id:$nodeId',
        messages.length,
      ),
      role: role,
      content: content,
      createdAt: sentAt,
    ));
    lastSentAt = sentAt;
  }
  if (messages.isEmpty) return null;
  final title = raw['title'];
  return (
    id: id,
    title: title is String ? title : '',
    createdAt: createdAt ?? messages.first.createdAt,
    updatedAt: _dateFromSeconds(raw['update_time']) ?? messages.last.createdAt,
    pinned: raw['is_starred'] == true,
    archived: raw['is_archived'] == true,
    messages: messages,
  );
}

_PortableConversation? _decodeClaudeConversation(Map raw) {
  final sourceId = raw['uuid'];
  final rawMessages = raw['chat_messages'];
  if (sourceId is! String || sourceId.isEmpty || rawMessages is! List) {
    throw _unsupportedHistory;
  }
  final id = _portableId('claude-chat', sourceId);
  final createdAt = _dateFromIso(raw['created_at']);
  var lastSentAt =
      createdAt ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
  final messages = <_PortableMessage>[];
  for (final (index, message) in rawMessages.indexed) {
    if (message is! Map) continue;
    final role = switch (message['sender']) {
      'human' => 'user',
      'assistant' => 'assistant',
      _ => null,
    };
    if (role == null) continue;
    final content = _visibleClaudeText(message);
    if (content == null) continue;
    final sentAt = _dateFromIso(message['created_at']) ?? lastSentAt;
    final sourceMessageId = message['uuid'];
    messages.add((
      id: _orderedPortableMessageId(
        'claude-message',
        '$id:${sourceMessageId is String ? sourceMessageId : index}',
        messages.length,
      ),
      role: role,
      content: content,
      createdAt: sentAt,
    ));
    lastSentAt = sentAt;
  }
  if (messages.isEmpty) return null;
  final name = raw['name'];
  return (
    id: id,
    title: name is String ? name : '',
    createdAt: createdAt ?? messages.first.createdAt,
    updatedAt: _dateFromIso(raw['updated_at']) ?? messages.last.createdAt,
    pinned: raw['is_starred'] == true,
    archived: false,
    messages: messages,
  );
}

DateTime? _dateFromIso(Object? value) =>
    value is String ? DateTime.tryParse(value) : null;

String? _visibleClaudeText(Map message) {
  final blocks = message['content'];
  final text = switch (blocks) {
    final List items when items.isNotEmpty => [
      for (final item in items)
        if (item case {
          'type': 'text',
          'text': final String content,
        } when content.trim().isNotEmpty)
          content,
    ].join('\n\n'),
    null || [] => message['text'],
    _ => null,
  };
  return text is String && text.trim().isNotEmpty ? text : null;
}

/// Older exports may omit the selected node. Pick the latest timestamped
/// message and still follow a single parent chain.
Object? _latestChatGptNode(Map mapping) {
  var latest = mapping.keys.last;
  num? timestamp;
  for (final MapEntry(:key, value: node) in mapping.entries) {
    final message = node is Map ? node['message'] : null;
    final time = message is Map ? message['create_time'] : null;
    if (time is num &&
        time.isFinite &&
        (timestamp == null || time >= timestamp)) {
      timestamp = time;
      latest = key;
    }
  }
  return latest;
}

String? _visibleChatGptText(Map message) {
  final metadata = message['metadata'];
  if (metadata is Map &&
      (metadata['is_visually_hidden_from_conversation'] == true ||
          metadata['is_user_system_message'] == true)) {
    return null;
  }
  final recipient = message['recipient'];
  if ((recipient != null && recipient != 'all') ||
      message['channel'] == 'analysis') {
    return null;
  }
  final content = message['content'];
  if (content is! Map ||
      !const {'text', 'multimodal_text'}.contains(content['content_type'])) {
    return null;
  }
  final parts = content['parts'];
  if (parts is! List) return null;
  final text = parts.whereType<String>().join('\n\n');
  return text.trim().isEmpty ? null : text;
}
