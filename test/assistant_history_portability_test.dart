import 'dart:convert';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/chat/data/chat_database.dart';
import 'package:luma/features/chat/data/chat_repository.dart';

Uint8List _json(Object value) =>
    Uint8List.fromList(utf8.encode(jsonEncode(value)));

Map<String, Object?> _node(String? parent, [Map<String, Object>? message]) => {
  'parent': parent,
  'message': message,
};

Map<String, Object> _message(
  String role,
  List<Object> parts, {
  bool hidden = false,
}) => {
  'author': {'role': role},
  'content': {'content_type': 'multimodal_text', 'parts': parts},
  'metadata': {'is_visually_hidden_from_conversation': hidden},
  'create_time': 1720000000,
};

Map<String, Object> _chatGptConversation() => {
  'id': 'chatgpt-original',
  'title': 'Imported from ChatGPT',
  'is_archived': true,
  'create_time': 1720000000,
  'update_time': 1720000100,
  'current_node': 'selected',
  'mapping': {
    'root': _node(null),
    'prompt': _node('root', _message('user', ['Question'])),
    'hidden': _node(
      'prompt',
      _message('assistant', ['Reasoning'], hidden: true),
    ),
    'selected': _node(
      'hidden',
      _message('assistant', [
        'Current answer',
        {'asset_pointer': 'file'},
      ]),
    ),
    'old': _node('prompt', _message('assistant', ['Older answer'])),
  },
};

void main() {
  late ChatDatabase db;
  late ChatRepository repo;
  late AssistantHistoryPortability history;

  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  setUp(() {
    db = ChatDatabase(NativeDatabase.memory());
    repo = ChatRepository(db);
    history = AssistantHistoryPortability(repo);
  });

  tearDown(() => db.close());

  test(
    'Luma text export round-trips archive, dates and transcript only',
    () async {
      final otherDb = ChatDatabase(NativeDatabase.memory());
      addTearDown(otherDb.close);
      final otherRepo = ChatRepository(otherDb);
      final otherHistory = AssistantHistoryPortability(otherRepo);
      final timestamp = DateTime.utc(2021, 2, 3);
      final chatId = await db
          .into(db.chatConversations)
          .insert(
            ChatConversationsCompanion.insert(
              title: 'Unicode: café ☕',
              createdAt: Value(timestamp),
              updatedAt: Value(timestamp),
              pinned: const Value(true),
              archived: const Value(true),
            ),
          );
      await db
          .into(db.chatMessages)
          .insert(
            ChatMessagesCompanion.insert(
              conversationId: chatId,
              role: 'user',
              content: 'Preserve **formatting** and accents',
              metadataJson: const Value(
                '{"imagePath":"C:/private/secret.png"}',
              ),
              createdAt: Value(timestamp),
            ),
          );
      await repo.createConversation(title: 'Unused draft');

      final bytes = await history.exportJson();
      expect(utf8.decode(bytes), isNot(contains('secret.png')));
      expect(await history.importJson(bytes), 0);
      expect(await otherHistory.importJson(bytes), 1);
      final archived =
          (await otherRepo.watchConversations(archived: true).first).single;
      expect(archived.title, 'Unicode: café ☕');
      expect(archived.pinned, isTrue);
      expect(
        archived.createdAt.millisecondsSinceEpoch,
        timestamp.millisecondsSinceEpoch,
      );
      final message = (await otherRepo.loadMessages(archived.id)).single;
      expect(message.content, 'Preserve **formatting** and accents');
      expect(
        message.createdAt.millisecondsSinceEpoch,
        timestamp.millisecondsSinceEpoch,
      );
      expect(message.metadataJson, isNull);
      expect(await otherRepo.watchConversations().first, isEmpty);
      expect(await otherHistory.exportJson(), bytes);
    },
  );

  test(
    'ChatGPT import uses the selected visible branch and skips duplicates',
    () async {
      final existing = await repo.createConversation(title: 'Keep me');
      final bytes = _json([_chatGptConversation(), _chatGptConversation()]);
      expect(await history.importJson(bytes), 1);
      final imported =
          (await repo.watchConversations(archived: true).first).single;
      expect(imported.title, 'Imported from ChatGPT');
      expect(imported.updatedAt.millisecondsSinceEpoch, 1720000100000);
      final messages = await repo.loadMessages(imported.id);
      expect(messages.map((message) => message.content), [
        'Question',
        'Current answer',
      ]);
      expect(messages.map((message) => message.role), ['user', 'assistant']);
      expect((await repo.watchConversations().first).single.id, existing);

      await repo.renameConversation(imported.id, 'Local title');
      expect(await history.importJson(bytes), 0);
      expect(
        (await repo.watchConversations(archived: true).first).single.title,
        'Local title',
      );
      await repo.deleteConversation(imported.id);
      expect(await history.importJson(bytes), 0);
      expect(await repo.watchConversations(archived: true).first, isEmpty);
    },
  );

  test(
    'a broken parent chain rejects the file without adding earlier chats',
    () async {
      final bad = {
        'id': 'bad',
        'current_node': 'loop',
        'mapping': {
          'loop': _node('loop', _message('user', ['loop'])),
        },
      };
      await expectLater(
        history.importJson(_json([_chatGptConversation(), bad])),
        throwsFormatException,
      );
      expect(await db.select(db.chatConversations).get(), isEmpty);
      expect(await db.select(db.chatMessages).get(), isEmpty);
    },
  );
}
