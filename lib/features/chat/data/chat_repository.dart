import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:path/path.dart' as p;

import '../../../app/png_icon.dart';
import '../../../l10n/current_l.dart';
import 'chat_database.dart';

part 'assistant_history_portability.dart';

/// A saved conversation with the AI assistant.
class ChatConversationRecord {
  const ChatConversationRecord({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
    required this.pinned,
    this.archived = false,
    this.projectId,
  });

  final int id;
  final String title;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool pinned;
  final bool archived;
  final int? projectId;
}

class ChatProjectRecord {
  const ChatProjectRecord({
    required this.id,
    required this.name,
    required this.description,
    required this.memory,
    this.notes = const [],
    this.icon,
  });
  final int id;
  final String name;
  final String description;
  final String memory;
  final List<ChatProjectNote> notes;

  /// The project's PNG icon, or null to show the name's first letter.
  final Uint8List? icon;
}

/// A note the user keeps on a project; every chat in the project gets it as
/// context.
class ChatProjectNote {
  const ChatProjectNote({
    required this.id,
    required this.title,
    required this.body,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final String body;
  final DateTime updatedAt;

  static const maxTitleLength = 200;
  static const maxBodyLength = 20000;

  Map<String, Object> toJson() => {
    'id': id,
    'title': title,
    'body': body,
    'updatedAt': updatedAt.millisecondsSinceEpoch,
  };

  static ChatProjectNote? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    if (id is! String || id.isEmpty) return null;
    final title = '${raw['title'] ?? ''}'.trim();
    final body = '${raw['body'] ?? ''}'.trim();
    if (title.isEmpty && body.isEmpty) return null;
    final updated = raw['updatedAt'];
    return ChatProjectNote(
      id: id,
      title: title.length > maxTitleLength
          ? title.substring(0, maxTitleLength)
          : title,
      body: body.length > maxBodyLength
          ? body.substring(0, maxBodyLength)
          : body,
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        updated is int ? updated : 0,
      ),
    );
  }

  static List<ChatProjectNote> decodeList(String? json) {
    if (json == null || json.trim().isEmpty) return const [];
    try {
      final raw = jsonDecode(json);
      if (raw is! List) return const [];
      return [for (final item in raw) ?ChatProjectNote.fromJson(item)];
    } on FormatException {
      return const [];
    }
  }

  static String encodeList(List<ChatProjectNote> notes) =>
      jsonEncode([for (final note in notes) note.toJson()]);
}

class ChatArtifactRecord {
  const ChatArtifactRecord({
    required this.id,
    required this.name,
    required this.path,
    required this.mimeType,
    required this.createdAt,
    this.conversationId,
  });
  final int id;
  final int? conversationId;
  final String name;
  final String path;
  final String mimeType;
  final DateTime createdAt;
}

/// A single message within a conversation.
class ChatMessageRecord {
  const ChatMessageRecord({
    required this.id,
    required this.conversationId,
    required this.role,
    required this.content,
    required this.createdAt,
    this.metadataJson,
  });

  final int id;
  final int conversationId;
  final String role;
  final String content;
  final DateTime createdAt;
  final String? metadataJson;
}

/// CRUD over the local chat history.
class ChatRepository {
  ChatRepository(this._db);

  final ChatDatabase _db;

  Stream<bool> watchHasFewerUserMessages(int limit) {
    final messages = _db.chatMessages;
    final query = _db.selectOnly(messages)
      ..addColumns([messages.id])
      ..where(messages.role.equals('user'))
      ..limit(limit);
    return query.watch().map((rows) => rows.length < limit).distinct();
  }

  Stream<List<ChatConversationRecord>> watchConversations({
    String query = '',
    bool archived = false,
  }) {
    final search = query.trim();
    final pattern =
        '%${search.replaceAll('\\', '\\\\').replaceAll('%', '\\%').replaceAll('_', '\\_')}%';
    final messageMatches = _db.selectOnly(_db.chatMessages)
      ..addColumns([_db.chatMessages.conversationId])
      ..where(_db.chatMessages.content.like(pattern, escapeChar: '\\'));
    final conversations = _db.select(_db.chatConversations)
      ..where(
        (t) =>
            t.archived.equals(archived) &
            (search.isEmpty
                ? const Constant(true)
                : t.title.like(pattern, escapeChar: '\\') |
                      t.id.isInQuery(messageMatches)),
      )
      ..orderBy([
        (t) => OrderingTerm.desc(t.pinned),
        (t) => OrderingTerm.desc(t.updatedAt),
      ]);
    return conversations.watch().map(
      (rows) => rows.map(_toConversation).toList(growable: false),
    );
  }

  Stream<ChatConversationRecord?> watchConversation(int id) =>
      _conversationById(id).watchSingleOrNull().map(
        (row) => row == null ? null : _toConversation(row),
      );

  Future<ChatConversationRecord?> loadConversation(int id) async {
    final row = await _conversationById(id).getSingleOrNull();
    return row == null ? null : _toConversation(row);
  }

  SimpleSelectStatement<$ChatConversationsTable, ChatConversation>
  _conversationById(int id) =>
      _db.select(_db.chatConversations)..where((t) => t.id.equals(id));

  Stream<List<ChatProjectRecord>> watchProjects() =>
      (_db.select(_db.chatProjects)
            ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
          .watch()
          .map((rows) => rows.map(_toProject).toList());

  ChatProjectRecord _toProject(ChatProject row) => ChatProjectRecord(
    id: row.id,
    name: row.name,
    description: row.description,
    memory: row.memory,
    notes: ChatProjectNote.decodeList(row.notes),
    icon: row.icon,
  );

  Future<ChatProjectRecord?> loadProject(int id) async {
    final row = await (_db.select(
      _db.chatProjects,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _toProject(row);
  }

  Future<ChatProjectRecord?> projectForConversation(int id) async {
    final row = await (_db.select(
      _db.chatConversations,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row?.projectId == null ? null : loadProject(row!.projectId!);
  }

  Future<int> createProject(String name, {String description = ''}) => _db
      .into(_db.chatProjects)
      .insert(
        ChatProjectsCompanion.insert(
          name: name.trim(),
          description: Value(description.trim()),
        ),
      );

  Future<void> updateProject(
    int id, {
    required String name,
    required String description,
    required String memory,
  }) => (_db.update(_db.chatProjects)..where((t) => t.id.equals(id))).write(
    ChatProjectsCompanion(
      name: Value(name.trim()),
      description: Value(description.trim()),
      memory: Value(memory.trim()),
      modifiedAt: Value(DateTime.now()),
    ),
  );

  /// Sets project [id]'s icon to [png], or back to its first letter when null.
  /// Anything but a PNG of at most [kMaxIconPngBytes] is refused.
  Future<void> setProjectIcon(int id, Uint8List? png) {
    if (png != null && checkPngIcon(png) != null) {
      throw ArgumentError('Project icons must be a PNG of at most 350 KB.');
    }
    return (_db.update(_db.chatProjects)..where((t) => t.id.equals(id))).write(
      ChatProjectsCompanion(
        icon: Value(png),
        modifiedAt: Value(DateTime.now()),
      ),
    );
  }

  /// Adds a note to project [projectId], or replaces the note with [noteId].
  /// Returns the note's id.
  Future<String> saveProjectNote(
    int projectId, {
    String? noteId,
    required String title,
    required String body,
  }) => _db.transaction(() async {
    final project = await loadProject(projectId);
    if (project == null) throw StateError('Project no longer exists.');
    final note = ChatProjectNote(
      id: noteId ?? newChatSyncId(),
      title: _clipText(title.trim(), ChatProjectNote.maxTitleLength),
      body: _clipText(body.trim(), ChatProjectNote.maxBodyLength),
      updatedAt: DateTime.now(),
    );
    final notes = [...project.notes];
    final index = notes.indexWhere((n) => n.id == note.id);
    if (index < 0) {
      notes.insert(0, note);
    } else {
      notes[index] = note;
    }
    await _writeNotes(projectId, notes);
    return note.id;
  });

  Future<void> deleteProjectNote(int projectId, String noteId) =>
      _db.transaction(() async {
        final project = await loadProject(projectId);
        if (project == null) return;
        await _writeNotes(projectId, [
          for (final n in project.notes)
            if (n.id != noteId) n,
        ]);
      });

  Future<void> _writeNotes(int projectId, List<ChatProjectNote> notes) =>
      (_db.update(
        _db.chatProjects,
      )..where((t) => t.id.equals(projectId))).write(
        ChatProjectsCompanion(
          notes: Value(ChatProjectNote.encodeList(notes)),
          modifiedAt: Value(DateTime.now()),
        ),
      );

  static String _clipText(String s, int max) {
    if (s.length <= max) return s;
    final lastUnit = s.codeUnitAt(max - 1);
    final splitsSurrogatePair = lastUnit >= 0xD800 && lastUnit <= 0xDBFF;
    return s.substring(0, splitsSurrogatePair ? max - 1 : max);
  }

  Future<void> rememberProjectFact(int id, String fact) =>
      rememberProjectFacts(id, [fact]);

  Future<void> rememberProjectFacts(int id, List<String> facts) =>
      _db.transaction(() async {
        final project = await loadProject(id);
        if (project == null) throw StateError('Project no longer exists.');
        final lines = project.memory
            .split('\n')
            .where((line) => line.trim().isNotEmpty)
            .toList();
        final known = lines.map((line) => line.trim().toLowerCase()).toSet();
        for (final fact in facts.map((fact) => fact.trim())) {
          if (fact.isNotEmpty && known.add(fact.toLowerCase())) lines.add(fact);
        }
        await updateProject(
          id,
          name: project.name,
          description: project.description,
          memory: lines.join('\n'),
        );
      });

  Future<void> moveConversation(int id, int? projectId) async {
    if (projectId != null && await loadProject(projectId) == null) {
      throw ArgumentError('Project does not exist.');
    }
    await (_db.update(
      _db.chatConversations,
    )..where((t) => t.id.equals(id))).write(
      ChatConversationsCompanion(
        projectId: Value(projectId),
        modifiedAt: Value(DateTime.now()),
      ),
    );
  }

  /// Remembers that the record [syncId] was deleted, so a sync with a device
  /// that still has it removes it there instead of restoring it here.
  Future<void> _tombstone(String? syncId) async {
    if (syncId == null) return;
    await _db
        .into(_db.chatTombstones)
        .insertOnConflictUpdate(
          ChatTombstonesCompanion.insert(
            syncId: syncId,
            deletedAt: DateTime.now(),
          ),
        );
  }

  Future<void> deleteProject(int id) => _db.transaction(() async {
    final project = await (_db.select(
      _db.chatProjects,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    await _tombstone(project?.syncId);
    await (_db.update(_db.chatConversations)
          ..where((t) => t.projectId.equals(id)))
        .write(const ChatConversationsCompanion(projectId: Value(null)));
    await (_db.delete(_db.chatProjects)..where((t) => t.id.equals(id))).go();
  });

  Future<int> addArtifact({
    int? conversationId,
    required String name,
    required String path,
    required String mimeType,
    DateTime? createdAt,
  }) => _db
      .into(_db.chatArtifacts)
      .insert(
        ChatArtifactsCompanion.insert(
          conversationId: Value(conversationId),
          name: name,
          path: path,
          mimeType: mimeType,
          createdAt: createdAt == null
              ? const Value.absent()
              : Value(createdAt),
        ),
        mode: InsertMode.insertOrIgnore,
      );

  Stream<List<ChatArtifactRecord>> watchArtifacts() =>
      (_db.select(
        _db.chatArtifacts,
      )..orderBy([(t) => OrderingTerm.desc(t.createdAt)])).watch().map(
        (rows) => rows
            .map(
              (row) => ChatArtifactRecord(
                id: row.id,
                conversationId: row.conversationId,
                name: row.name,
                path: row.path,
                mimeType: row.mimeType,
                createdAt: row.createdAt,
              ),
            )
            .toList(),
      );

  /// Index pictures saved by earlier versions without moving the files.
  Future<void> indexExistingArtifacts() async {
    final messages = await (_db.select(
      _db.chatMessages,
    )..where((t) => t.role.equals('assistant'))).get();
    for (final message in messages) {
      try {
        final metadata = jsonDecode(message.metadataJson ?? '{}');
        final path = metadata is Map ? metadata['imagePath'] : null;
        if (path is String && path.isNotEmpty) {
          await addArtifact(
            conversationId: message.conversationId,
            name: p.basename(path),
            path: path,
            mimeType: switch (p.extension(path).toLowerCase()) {
              '.jpg' || '.jpeg' => 'image/jpeg',
              '.webp' => 'image/webp',
              _ => 'image/png',
            },
            createdAt: message.createdAt,
          );
        }
      } on FormatException {
        continue;
      }
    }
  }

  Future<int> createConversation({String? title, int? projectId}) async {
    if (projectId != null && await loadProject(projectId) == null) {
      throw ArgumentError('Project does not exist.');
    }
    return _db
        .into(_db.chatConversations)
        .insert(
          ChatConversationsCompanion.insert(
            title: title ?? currentL.assistantNewConversation,
            projectId: Value(projectId),
          ),
        );
  }

  /// Copies the saved turns through the selected message into an independent
  /// chat. When editing a prompt, its preceding turns are the new context.
  Future<int?> branchConversation(
    int conversationId,
    int messageId, {
    required String title,
    bool includeMessage = true,
  }) => _db.transaction(() async {
    final source = await _conversationById(conversationId).getSingleOrNull();
    if (source == null) return null;

    final messageTable = _db.chatMessages;
    const roles = ['user', 'assistant'];
    final anchor =
        await (_db.select(messageTable)..where(
              (t) =>
                  t.conversationId.equals(conversationId) &
                  t.id.equals(messageId) &
                  t.role.isIn(roles),
            ))
            .getSingleOrNull();
    if (anchor == null) return null;

    final prefix =
        await (_orderedMessages()..where((t) {
              final earlier = t.createdAt.isSmallerThanValue(anchor.createdAt);
              final sameTime = t.createdAt.equals(anchor.createdAt);
              final inRange = includeMessage
                  ? t.id.isSmallerOrEqualValue(anchor.id)
                  : t.id.isSmallerThanValue(anchor.id);
              return t.conversationId.equals(conversationId) &
                  t.role.isIn(roles) &
                  (earlier | (sameTime & inRange));
            }))
            .get();
    final branch = await createConversation(
      title: _clipText(title, 200),
      projectId: source.projectId,
    );
    if (prefix.isEmpty) return branch;

    // History sync sorts timestamp ties by sync ID. Assign fresh IDs in
    // ascending order so copied messages keep their order on every device.
    final ids = [for (final _ in prefix) newChatSyncId()]..sort();
    await _db.batch((batch) {
      batch.insertAll(messageTable, [
        for (final (index, message) in prefix.indexed)
          ChatMessagesCompanion.insert(
            conversationId: branch,
            role: message.role,
            content: message.content,
            metadataJson: Value(message.metadataJson),
            createdAt: Value(message.createdAt),
            syncId: Value(ids[index]),
          ),
      ]);
    });
    return branch;
  });

  Future<void> renameConversation(int id, String title) {
    return (_db.update(
      _db.chatConversations,
    )..where((t) => t.id.equals(id))).write(
      ChatConversationsCompanion(
        title: Value(title),
        updatedAt: Value(DateTime.now()),
        modifiedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> setPinned(int id, bool pinned) {
    return (_db.update(
      _db.chatConversations,
    )..where((t) => t.id.equals(id))).write(
      ChatConversationsCompanion(
        pinned: Value(pinned),
        modifiedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> setArchived(int id, bool archived) =>
      _setArchived(archived, id: id);

  Future<void> archiveAllConversations() => _setArchived(true);

  Future<void> _setArchived(bool archived, {int? id}) async {
    final now = DateTime.now().microsecondsSinceEpoch;
    await _db.customUpdate(
      'UPDATE chat_conversations SET archived = ?, '
      'archive_changed_at = max(coalesce(archive_changed_at, 0) + 1, ?) '
      'WHERE archived != ?${id == null ? '' : ' AND id = ?'}',
      variables: [
        Variable<bool>(archived),
        Variable<int>(now),
        Variable<bool>(archived),
        if (id != null) Variable<int>(id),
      ],
      updates: {_db.chatConversations},
      updateKind: UpdateKind.update,
    );
  }

  Future<void> deleteConversation(int id) => _db.transaction(() async {
    final conversation = await (_db.select(
      _db.chatConversations,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    await _tombstone(conversation?.syncId);
    await (_db.update(_db.chatArtifacts)
          ..where((t) => t.conversationId.equals(id)))
        .write(const ChatArtifactsCompanion(conversationId: Value(null)));
    await (_db.delete(
      _db.chatMessages,
    )..where((t) => t.conversationId.equals(id))).go();
    await (_db.delete(
      _db.chatConversations,
    )..where((t) => t.id.equals(id))).go();
  });

  /// Deletes every conversation that has no messages — i.e. ones that were
  /// created but never used. Called on app close so the list stays clean.
  Future<void> purgeEmptyConversations() async {
    final conversations = await (_db.select(_db.chatConversations)).get();
    for (final c in conversations) {
      final messages =
          await (_db.select(_db.chatMessages)
                ..where((t) => t.conversationId.equals(c.id))
                ..limit(1))
              .get();
      if (messages.isEmpty) {
        await (_db.delete(
          _db.chatConversations,
        )..where((t) => t.id.equals(c.id))).go();
      }
    }
  }

  Stream<List<ChatMessageRecord>> watchMessages(int conversationId) {
    final query = _orderedMessages()
      ..where((t) => t.conversationId.equals(conversationId));
    return query.watch().map(
      (rows) => rows.map(_toMessage).toList(growable: false),
    );
  }

  Future<List<ChatMessageRecord>> loadMessages(int conversationId) async {
    final query = _orderedMessages()
      ..where((t) => t.conversationId.equals(conversationId));
    final rows = await query.get();
    return rows.map(_toMessage).toList(growable: false);
  }

  SimpleSelectStatement<$ChatMessagesTable, ChatMessage> _orderedMessages() =>
      _db.select(_db.chatMessages)..orderBy([
        (t) => OrderingTerm.asc(t.createdAt),
        (t) => OrderingTerm.asc(t.id),
      ]);

  Future<void> addMessage(
    int conversationId,
    String role,
    String content, {
    String? metadataJson,
  }) async {
    await _db
        .into(_db.chatMessages)
        .insert(
          ChatMessagesCompanion.insert(
            conversationId: conversationId,
            role: role,
            content: content,
            metadataJson: Value(metadataJson),
          ),
        );
    await (_db.update(_db.chatConversations)
          ..where((t) => t.id.equals(conversationId)))
        .write(ChatConversationsCompanion(updatedAt: Value(DateTime.now())));
  }

  ChatConversationRecord _toConversation(ChatConversation row) =>
      ChatConversationRecord(
        id: row.id,
        title: row.title,
        createdAt: row.createdAt,
        updatedAt: row.updatedAt,
        pinned: row.pinned,
        archived: row.archived,
        projectId: row.projectId,
      );

  ChatMessageRecord _toMessage(ChatMessage row) => ChatMessageRecord(
    id: row.id,
    conversationId: row.conversationId,
    role: row.role,
    content: row.content,
    createdAt: row.createdAt,
    metadataJson: row.metadataJson,
  );
}
