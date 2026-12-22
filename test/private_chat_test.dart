import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Variable;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/chat/data/chat_database.dart';
import 'package:luma/features/chat/data/chat_repository.dart';
import 'package:luma/features/chat/sync/chat_sync.dart';

/// What is said on the Assistant tab is encrypted on disk and never leaves
/// the device through sync or an export.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ChatDatabase db;
  late ChatRepository chats;

  ChatVault vault([int fill = 7]) =>
      ChatVault(loadKey: () async => Uint8List(32)..fillRange(0, 32, fill));

  setUp(() {
    db = ChatDatabase(NativeDatabase.memory());
    chats = ChatRepository(db, vault: vault());
  });
  tearDown(() => db.close());

  Future<int> talk() async {
    final id = await chats.createConversation(
      title: 'My secret plan',
      private: true,
    );
    await chats.addMessage(id, 'user', 'I am planning a secret party');
    await chats.addMessage(
      id,
      'assistant',
      'What secret fun!',
      metadataJson: '{"activity":[{"tool":"x","detail":"secret"}]}',
    );
    return id;
  }

  Future<String> onDisk() async {
    final out = StringBuffer();
    for (final table in ['chat_conversations', 'chat_messages']) {
      for (final row in await db.customSelect('SELECT * FROM $table').get()) {
        out.write(row.data);
      }
    }
    return '$out';
  }

  test('reads back, and is unreadable on disk', () async {
    final id = await talk();
    final messages = await chats.loadMessages(id);
    expect(messages.map((m) => m.content), [
      'I am planning a secret party',
      'What secret fun!',
    ]);
    expect(messages.last.metadataJson, contains('secret'));
    expect((await chats.watchMessages(id).first).length, 2);
    expect((await chats.loadConversation(id))!.title, 'My secret plan');
    expect(await onDisk(), isNot(contains('secret')));

    await chats.renameConversation(id, 'Another secret');
    expect((await chats.watchConversation(id).first)!.title, 'Another secret');
    expect(await onDisk(), isNot(contains('secret')));
  });

  test('is listed apart from ordinary chats and not found there', () async {
    final id = await talk();
    final open = await chats.createConversation(title: 'Open');
    Future<List<int>> ids({bool private = false, String query = ''}) async => [
      for (final c
          in await chats
              .watchConversations(private: private, query: query)
              .first)
        c.id,
    ];
    expect(await ids(), [open]);
    expect(await ids(private: true), [id]);
    expect(await ids(query: 'secret'), isEmpty);

    await chats.archiveAllConversations();
    expect(await ids(), isEmpty);
    expect(await ids(private: true), [id]);
  });

  test('stays out of sync and the export, files included', () async {
    final id = await talk();
    final open = await chats.createConversation(title: 'Open');
    await chats.addMessage(open, 'user', 'hello');
    final dir = await Directory.systemTemp.createTemp('luma_private');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/party.txt')..writeAsStringSync('balloons');
    await chats.addArtifact(
      conversationId: id,
      name: 'party.txt',
      path: file.path,
      mimeType: 'text/plain',
    );

    Future<void> expectNothingLeaves() async {
      final snapshot = await ChatHistorySync(db).export() as Map;
      expect(snapshot['conversations'], hasLength(1));
      expect(snapshot['messages'], hasLength(1));
      expect(snapshot['artifacts'], isEmpty);
      expect(snapshot['tombstones'], isEmpty);
      final files =
          await ArtifactFileSync(db, budgetBytes: () => null).export() as Map;
      expect(files['files'], isEmpty);
      final export = jsonDecode(
        utf8.decode(await AssistantHistoryPortability(chats).exportJson()),
      );
      expect(export['conversations'], hasLength(1));
    }

    await expectNothingLeaves();
    await chats.deleteConversation(id);
    await expectNothingLeaves();
  });

  test('a branch is private too, a project is refused', () async {
    final id = await talk();
    final first = (await chats.loadMessages(id)).first;
    final branch = await chats.branchConversation(
      id,
      first.id,
      title: 'secret branch',
    );
    expect((await chats.loadConversation(branch!))!.isPrivate, isTrue);
    expect((await chats.loadMessages(branch)).single.content, first.content);
    expect(await onDisk(), isNot(contains('secret')));

    final project = await chats.createProject('P');
    expect(() => chats.moveConversation(id, project), throwsArgumentError);
    expect(
      () => chats.createConversation(projectId: project, private: true),
      throwsArgumentError,
    );
  });

  test('nothing is written when the key cannot be reached', () async {
    chats = ChatRepository(
      db,
      vault: ChatVault(loadKey: () async => throw StateError('no keyring')),
    );
    await expectLater(talk(), throwsA(isA<PrivateChatUnavailable>()));
    expect(await db.select(db.chatConversations).get(), isEmpty);
    await chats.addMessage(await chats.createConversation(), 'user', 'fine');
  });

  test('a lost key or a swapped message shows as unreadable', () async {
    final id = await talk();
    final other = ChatRepository(db, vault: vault(8));
    expect((await other.loadMessages(id)).map((m) => m.role), [
      'error',
      'error',
    ]);
    expect(
      (await other.loadConversation(id))!.title,
      isNot(contains('secret')),
    );

    final rows = await db.select(db.chatMessages).get();
    await db.customUpdate(
      'UPDATE chat_messages SET content = ? WHERE id = ?',
      variables: [Variable(rows.first.content), Variable(rows.last.id)],
    );
    expect((await chats.loadMessages(id)).last.role, 'error');
  });

  test('deleting all private conversations leaves the others', () async {
    await talk();
    await talk();
    final open = await chats.createConversation(title: 'Open');
    await chats.addMessage(open, 'user', 'hello');
    await chats.deletePrivateConversations();
    expect((await db.select(db.chatConversations).get()).single.id, open);
    expect(await db.select(db.chatMessages).get(), hasLength(1));
  });
}
