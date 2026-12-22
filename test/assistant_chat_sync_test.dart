import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/chat/data/chat_database.dart';
import 'package:luma/features/chat/data/chat_repository.dart';
import 'package:luma/features/chat/sync/artifact_screening.dart';
import 'package:luma/features/chat/sync/chat_sync.dart';
import 'package:path/path.dart' as p;

final _png = Uint8List.fromList([
  0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 1, 2, 3, 4, //
]);

Uint8List _office(Map<String, String> parts) {
  final archive = Archive();
  parts.forEach((name, body) {
    final bytes = utf8.encode(body);
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  });
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

class _Device {
  _Device(this.root) : db = ChatDatabase(NativeDatabase.memory()) {
    repo = ChatRepository(db);
    history = ChatHistorySync(db, syncedDirectory: () async => synced);
    files = ArtifactFileSync(
      db,
      budgetBytes: () => budget,
      syncedDirectory: () async => synced,
    );
  }

  final Directory root;
  final ChatDatabase db;
  late final ChatRepository repo;
  late final ChatHistorySync history;
  late final ArtifactFileSync files;
  int? budget;

  Directory get synced => Directory(p.join(root.path, 'synced'));
  Directory get own => Directory(p.join(root.path, 'own'))..createSync();

  Future<List<String>> titles() async =>
      (await db.select(db.chatConversations).get()).map((c) => c.title).toList()
        ..sort();

  /// Round-trips through JSON so nothing in-memory leaks between devices.
  Future<Object?> exportHistory() async =>
      jsonDecode(jsonEncode(await history.export()));
  Future<Object?> exportFiles() async =>
      jsonDecode(jsonEncode(await files.export()));
}

void main() {
  late Directory tmp;
  late _Device a;
  late _Device b;

  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('chat_sync');
    a = _Device(Directory(p.join(tmp.path, 'a'))..createSync());
    b = _Device(Directory(p.join(tmp.path, 'b'))..createSync());
  });

  tearDown(() async {
    await a.db.close();
    await b.db.close();
    tmp.deleteSync(recursive: true);
  });

  group('chat history', () {
    test(
      'a branch keeps its project, files and message order through sync',
      () async {
        final project = await a.repo.createProject('Research');
        final source = await a.repo.createConversation(
          title: 'Original',
          projectId: project,
        );
        final picture = File(p.join(a.own.path, 'preview.png'))
          ..writeAsBytesSync(_png);
        await a.repo.addArtifact(
          conversationId: source,
          name: 'preview.png',
          path: picture.path,
          mimeType: 'image/png',
        );
        await a.repo.addMessage(source, 'user', 'Draw a sketch');
        await a.repo.addMessage(source, 'error', 'A failed attempt');
        await a.repo.addMessage(
          source,
          'assistant',
          'Here is the sketch',
          metadataJson: jsonEncode({'imagePath': picture.path}),
        );
        await a.repo.addMessage(source, 'user', 'Later follow-up');
        await a.repo.setPinned(source, true);
        await a.repo.setArchived(source, true);
        final timestamp = DateTime.utc(2025, 6, 1, 12);
        await a.db
            .update(a.db.chatMessages)
            .write(ChatMessagesCompanion(createdAt: Value(timestamp)));
        final originalMessages = await a.repo.loadMessages(source);

        final branch = (await a.repo.branchConversation(
          source,
          originalMessages[2].id,
          title: 'Branch: Original',
        ))!;

        final branchRecord = (await a.repo.loadConversation(branch))!;
        expect(branchRecord.projectId, project);
        expect(branchRecord.pinned, isFalse);
        expect(branchRecord.archived, isFalse);
        final copied = await a.repo.loadMessages(branch);
        expect(copied.map((message) => message.content), [
          'Draw a sketch',
          'Here is the sketch',
        ]);
        expect(
          copied.map((message) => message.createdAt.millisecondsSinceEpoch),
          everyElement(timestamp.millisecondsSinceEpoch),
        );
        expect(
          jsonDecode(copied.last.metadataJson!)['imagePath'],
          picture.path,
        );
        expect(await a.repo.loadMessages(source), hasLength(4));

        await b.history.import(await a.exportHistory());
        await b.files.import(await a.exportFiles());
        final remoteBranch = (await b.repo.watchConversations().first).single;
        final remoteMessages = await b.repo.loadMessages(remoteBranch.id);
        expect(remoteMessages.map((message) => message.content), [
          'Draw a sketch',
          'Here is the sketch',
        ]);
        expect(
          (await b.repo.projectForConversation(remoteBranch.id))?.name,
          'Research',
        );
        final remotePicture = (await b.repo.watchArtifacts().first).single;
        expect(
          jsonDecode(remoteMessages.last.metadataJson!)['imagePath'],
          remotePicture.path,
        );
        expect(File(remotePicture.path).readAsBytesSync(), _png);

        await a.repo.deleteConversation(source);
        await b.history.import(await a.exportHistory());
        expect(await b.titles(), ['Branch: Original']);
        expect(await b.repo.loadMessages(remoteBranch.id), hasLength(2));
      },
    );

    test(
      'editing in a branch excludes the selected prompt and later turns',
      () async {
        final source = await a.repo.createConversation(title: 'Original');
        await a.repo.addMessage(source, 'user', 'First prompt');
        await a.repo.addMessage(source, 'assistant', 'A reply');
        await a.repo.addMessage(source, 'user', 'Prompt to revise');
        await a.repo.addMessage(source, 'error', 'A failure');
        final messages = await a.repo.loadMessages(source);
        final other = await a.repo.createConversation(title: 'Other');

        final edit = (await a.repo.branchConversation(
          source,
          messages[2].id,
          title: 'Edit',
          includeMessage: false,
        ))!;
        expect(
          (await a.repo.loadMessages(edit)).map((message) => message.content),
          ['First prompt', 'A reply'],
        );
        final empty = (await a.repo.branchConversation(
          source,
          messages.first.id,
          title: 'Edit first',
          includeMessage: false,
        ))!;
        expect(await a.repo.loadMessages(empty), isEmpty);
        expect(await a.repo.loadMessages(source), hasLength(4));

        expect(
          await a.repo.branchConversation(
            other,
            messages.first.id,
            title: 'Wrong chat',
          ),
          isNull,
        );
        expect(
          await a.repo.branchConversation(
            source,
            messages.last.id,
            title: 'Error',
          ),
          isNull,
        );
        expect(await a.titles(), ['Edit', 'Edit first', 'Original', 'Other']);
      },
    );

    test('archives chats without removing their messages or project', () async {
      final project = await a.repo.createProject('School');
      final essay = await a.repo.createConversation(
        title: 'Essay',
        projectId: project,
      );
      final active = await a.repo.createConversation(title: 'Active');
      await a.repo.addMessage(essay, 'user', 'Grammar advice');
      await a.repo.setPinned(essay, true);

      await a.repo.setArchived(essay, true);

      expect((await a.repo.watchConversations().first).single.id, active);
      expect(await a.repo.watchConversations(query: 'Grammar').first, isEmpty);
      final archived =
          (await a.repo
                  .watchConversations(archived: true, query: 'Grammar')
                  .first)
              .single;
      expect(archived.id, essay);
      expect(archived.projectId, project);
      expect(archived.pinned, isTrue);
      expect((await a.repo.watchConversation(essay).first)?.archived, isTrue);
      expect(
        (await a.repo.loadMessages(essay)).single.content,
        'Grammar advice',
      );

      await a.repo.archiveAllConversations();
      expect(await a.repo.watchConversations().first, isEmpty);
      expect(
        await a.repo.watchConversations(archived: true).first,
        hasLength(2),
      );

      await a.repo.setArchived(essay, false);
      expect((await a.repo.watchConversations().first).single.id, essay);
      expect(
        (await a.repo.watchConversations(archived: true).first).single.id,
        active,
      );
    });

    test('archive and restore sync independently of older clients', () async {
      final id = await a.repo.createConversation(title: 'Transcript');
      await a.repo.addMessage(id, 'user', 'Saved history');
      await b.history.import(await a.exportHistory());

      await a.repo.setArchived(id, true);
      final archived = await a.exportHistory();
      await b.history.import(archived);
      final bChat =
          (await b.repo.watchConversations(archived: true).first).single;

      final oldClient = await b.exportHistory() as Map;
      final oldClientChat = (oldClient['conversations'] as List).single as Map;
      oldClientChat
        ..remove('archived')
        ..remove('archiveChangedAt')
        ..['title'] = 'Renamed by an older client'
        ..['modifiedAt'] = DateTime.now()
            .add(const Duration(minutes: 1))
            .millisecondsSinceEpoch;
      await b.history.import(oldClient);
      final renamed = (await b.repo.watchConversation(bChat.id).first)!;
      expect(renamed.title, 'Renamed by an older client');
      expect(renamed.archived, isTrue);

      await a.repo.setArchived(id, false);
      await b.history.import(await a.exportHistory());
      await b.history.import(archived);
      final restored = (await b.repo.watchConversations().first).single;
      expect(restored.title, 'Renamed by an older client');
      expect(restored.archived, isFalse);
    });

    test('two devices that chatted apart end up with both chats', () async {
      final ca = await a.repo.createConversation(title: 'From A');
      await a.repo.addMessage(ca, 'user', 'hello from a');
      final cb = await b.repo.createConversation(title: 'From B');
      await b.repo.addMessage(cb, 'user', 'hello from b');

      await b.history.import(await a.exportHistory());
      await a.history.import(await b.exportHistory());

      expect(await a.titles(), ['From A', 'From B']);
      expect(await b.titles(), ['From A', 'From B']);
      final bChats = await b.db.select(b.db.chatConversations).get();
      final fromA = bChats.firstWhere((c) => c.title == 'From A');
      final messages = await b.repo.loadMessages(fromA.id);
      expect(messages.single.content, 'hello from a');
    });

    test('importing twice does not duplicate anything', () async {
      final c = await a.repo.createConversation(title: 'Once');
      await a.repo.addMessage(c, 'user', 'x');
      final snapshot = await a.exportHistory();
      await b.history.import(snapshot);
      await b.history.import(snapshot);
      expect(await b.db.select(b.db.chatConversations).get(), hasLength(1));
      expect(await b.db.select(b.db.chatMessages).get(), hasLength(1));
      expect(
        jsonEncode(await b.history.export()),
        jsonEncode(await a.history.export()),
      );
    });

    test('a deletion travels and is not undone by an older copy', () async {
      final c = await a.repo.createConversation(title: 'Doomed');
      await a.repo.addMessage(c, 'user', 'bye');
      await b.history.import(await a.exportHistory());
      final staleFromB = await b.exportHistory();

      await a.repo.deleteConversation(c);
      await a.history.import(staleFromB);
      expect(await a.titles(), isEmpty);

      await b.history.import(await a.exportHistory());
      expect(await b.titles(), isEmpty);
      expect(await b.db.select(b.db.chatMessages).get(), isEmpty);
    });

    test('the newest rename wins', () async {
      final c = await a.repo.createConversation(title: 'Old');
      await a.repo.addMessage(c, 'user', 'x');
      await b.history.import(await a.exportHistory());
      final bId = (await b.db.select(b.db.chatConversations).get()).single.id;
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      await b.repo.renameConversation(bId, 'New on B');
      await a.history.import(await b.exportHistory());
      expect(await a.titles(), ['New on B']);
    });

    test('projects and the chat-to-project link sync', () async {
      final project = await a.repo.createProject('School');
      final c = await a.repo.createConversation(
        title: 'Essay',
        projectId: project,
      );
      await a.repo.addMessage(c, 'user', 'x');
      await b.history.import(await a.exportHistory());
      final bProject = (await b.db.select(b.db.chatProjects).get()).single;
      final bChat = (await b.db.select(b.db.chatConversations).get()).single;
      expect(bProject.name, 'School');
      expect(bChat.projectId, bProject.id);
    });

    test(
      'project notes sync and an older copy without notes keeps them',
      () async {
        final project = await a.repo.createProject('School');
        await a.repo.saveProjectNote(
          project,
          title: 'Rubric',
          body: 'Max 800 words',
        );
        await b.history.import(await a.exportHistory());
        final bProject = (await b.repo.watchProjects().first).single;
        expect(bProject.notes.single.title, 'Rubric');
        expect(bProject.notes.single.body, 'Max 800 words');

        final older = await a.exportHistory() as Map;
        for (final p in older['projects'] as List) {
          (p as Map).remove('notes');
          p['modifiedAt'] = DateTime.now()
              .add(const Duration(minutes: 1))
              .millisecondsSinceEpoch;
        }
        await b.history.import(older);
        expect(
          (await b.repo.watchProjects().first).single.notes.single.body,
          'Max 800 words',
        );
      },
    );

    test(
      'a project icon syncs, survives an older copy and can be removed',
      () async {
        final png = Uint8List.fromList([
          0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1, 2, 3, //
        ]);
        final project = await a.repo.createProject('School');
        await a.repo.setProjectIcon(project, png);
        await b.history.import(await a.exportHistory());
        expect((await b.repo.watchProjects().first).single.icon, png);

        var minutesAhead = 0;
        Map newer(Map snapshot, String name, void Function(Map) edit) {
          minutesAhead++;
          for (final p in snapshot['projects'] as List) {
            edit(p as Map);
            p['name'] = name;
            p['modifiedAt'] = DateTime.now()
                .add(Duration(minutes: minutesAhead))
                .millisecondsSinceEpoch;
          }
          return snapshot;
        }

        await b.history.import(
          newer(await a.exportHistory() as Map, 'Older client', (p) {
            p.remove('icon');
          }),
        );
        var bProject = (await b.repo.watchProjects().first).single;
        expect(bProject.name, 'Older client');
        expect(bProject.icon, png);

        await b.history.import(
          newer(await a.exportHistory() as Map, 'Broken icon', (p) {
            p['icon'] = base64Encode(utf8.encode('not a png'));
          }),
        );
        bProject = (await b.repo.watchProjects().first).single;
        expect(bProject.name, 'Broken icon');
        expect(bProject.icon, png);

        await b.history.import(
          newer(await a.exportHistory() as Map, 'Removed', (p) {
            p['icon'] = null;
          }),
        );
        bProject = (await b.repo.watchProjects().first).single;
        expect(bProject.name, 'Removed');
        expect(bProject.icon, isNull);
      },
    );

    test('project icons must be a PNG of at most 350 KB', () async {
      final project = await a.repo.createProject('School');
      final tooBig = Uint8List(350 * 1024 + 1)
        ..setAll(0, [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
      expect(() => a.repo.setProjectIcon(project, tooBig), throwsArgumentError);
      expect(
        () => a.repo.setProjectIcon(project, Uint8List.fromList([0xFF, 0xD8])),
        throwsArgumentError,
      );
      expect((await a.repo.watchProjects().first).single.icon, isNull);
    });

    test('empty conversations and image bytes are left out', () async {
      await a.repo.createConversation(title: 'Empty');
      final c = await a.repo.createConversation(title: 'Pic');
      await a.repo.addMessage(
        c,
        'user',
        'look',
        metadataJson: jsonEncode({
          'attachments': [
            {'name': 'cat.png', 'mimeType': 'image/png', 'base64Data': 'AAAA'},
          ],
        }),
      );
      final snapshot = await a.exportHistory() as Map;
      expect((snapshot['conversations'] as List), hasLength(1));
      final metadata = jsonDecode(
        (snapshot['messages'] as List).single['metadata'] as String,
      );
      expect(metadata['attachments'][0]['name'], 'cat.png');
      expect(metadata['attachments'][0]['base64Data'], isNull);
    });
  });

  group('artifact files', () {
    Future<int> addPng(_Device d, {int? conversation}) async {
      final file = File(p.join(d.own.path, 'pic.png'))..writeAsBytesSync(_png);
      await d.repo.addArtifact(
        conversationId: conversation,
        name: 'pic.png',
        path: file.path,
        mimeType: 'image/png',
      );
      return conversation ?? 0;
    }

    test(
      'a file and the message that points at it reach the other device',
      () async {
        final c = await a.repo.createConversation(title: 'Pic');
        await addPng(a, conversation: c);
        final artifact = (await a.db.select(a.db.chatArtifacts).get()).single;
        await a.repo.addMessage(
          c,
          'assistant',
          '',
          metadataJson: jsonEncode({'imagePath': artifact.path}),
        );

        await b.history.import(await a.exportHistory());
        await b.files.import(await a.exportFiles());

        final row = (await b.db.select(b.db.chatArtifacts).get()).single;
        expect(p.isWithin(b.synced.path, row.path), isTrue);
        expect(File(row.path).readAsBytesSync(), _png);
        final message = (await b.db.select(b.db.chatMessages).get()).single;
        expect(jsonDecode(message.metadataJson!)['imagePath'], row.path);
        expect(b.files.skipped, isEmpty);
      },
    );

    test('files arrive even when chats are not synced', () async {
      await addPng(a);
      await b.files.import(await a.exportFiles());
      final row = (await b.db.select(b.db.chatArtifacts).get()).single;
      expect(File(row.path).readAsBytesSync(), _png);
    });

    test('a tampered file is refused and never written', () async {
      await addPng(a);
      final snapshot = await a.exportFiles() as Map;
      final entry = (snapshot['files'] as Map).values.single as Map;
      entry['data'] = base64Encode([..._png, 9]);
      await b.files.import(snapshot);
      expect(await b.db.select(b.db.chatArtifacts).get(), isEmpty);
      expect(b.files.skipped.single.reason, contains('integrity'));
      expect(b.synced.existsSync(), isFalse);
    });

    test('a program disguised as a picture is refused on the way in', () async {
      final bytes = Uint8List.fromList([0x4d, 0x5a, 0x90, 0, 3, 0, 0, 0]);
      final snapshot = {
        'format': 1,
        'files': {
          newChatSyncId(): {
            'name': 'cat.png',
            'mimeType': 'image/png',
            'sha256': _sha(bytes),
            'data': base64Encode(bytes),
          },
          newChatSyncId(): {
            'name': 'setup.exe',
            'mimeType': 'application/octet-stream',
            'sha256': _sha(bytes),
            'data': base64Encode(bytes),
          },
        },
      };
      await b.files.import(snapshot);
      expect(await b.db.select(b.db.chatArtifacts).get(), isEmpty);
      expect(b.files.skipped, hasLength(2));
    });

    test('a hostile file name cannot escape the synced folder', () async {
      final snapshot = {
        'format': 1,
        'files': {
          newChatSyncId(): {
            'name': r'..\..\..\Startup\evil.png',
            'mimeType': 'image/png',
            'sha256': _sha(_png),
            'data': base64Encode(_png),
          },
        },
      };
      await b.files.import(snapshot);
      final row = (await b.db.select(b.db.chatArtifacts).get()).single;
      expect(p.isWithin(b.synced.path, row.path), isTrue);
      expect(p.basename(row.path), endsWith('_evil.png'));
    });

    test('files that do not fit in the remaining quota are left out', () async {
      await addPng(a);
      a.budget = 100;
      final snapshot = await a.exportFiles() as Map;
      expect(snapshot['files'], isEmpty);
      expect(a.files.skipped.single.reason, 'quota');
    });

    test('the budget keeps a reserve for other collections', () {
      expect(
        artifactSyncBudget(
          quotaBytes: 5 * 1024 * 1024,
          usedBytes: 1024 * 1024,
          currentArtifactBlobBytes: 0,
        ),
        5 * 1024 * 1024 - 1024 * 1024 - 512 * 1024,
      );
      expect(
        artifactSyncBudget(
          quotaBytes: 100,
          usedBytes: 200,
          currentArtifactBlobBytes: 0,
        ),
        0,
      );
      expect(
        artifactSyncBudget(
          quotaBytes: null,
          usedBytes: null,
          currentArtifactBlobBytes: 0,
        ),
        isNull,
      );
    });
  });

  group('screening', () {
    void ok(String name, String mime, List<int> bytes) => screenArtifactFile(
      name: name,
      mimeType: mime,
      bytes: Uint8List.fromList(bytes),
    );
    Matcher refused() => throwsA(isA<ArtifactRejected>());

    test('accepts the files luma makes', () {
      ok('a.png', 'image/png', _png);
      ok('a.txt', 'text/plain', utf8.encode('hi'));
      ok('a.html', 'text/html', utf8.encode('<p>hi</p>'));
      ok('a.json', 'application/json', utf8.encode('{"a":1}'));
      ok(
        'a.svg',
        'image/svg+xml',
        utf8.encode('<svg viewBox="0 0 1 1"></svg>'),
      );
      ok('a.pdf', 'application/pdf', latin1.encode('%PDF-1.7\n1 0 obj<<>>'));
      ok(
        'a.docx',
        syncableArtifactTypes['docx']!,
        _office({
          '[Content_Types].xml': '<Types/>',
          'word/document.xml': '<w:document/>',
        }),
      );
    });

    test('refuses types that are not on the list', () {
      expect(
        () => ok('a.exe', 'application/octet-stream', [0x4d, 0x5a]),
        refused(),
      );
      expect(() => ok('a.docm', 'application/vnd.ms-word', [0x50]), refused());
      expect(() => ok('a.js', 'text/javascript', utf8.encode('x')), refused());
    });

    test('refuses a type that lies about itself', () {
      expect(() => ok('a.png', 'image/png', [0x4d, 0x5a, 0x90, 0]), refused());
      expect(() => ok('a.png', 'text/html', _png), refused());
      expect(() => ok('a.txt', 'text/plain', [0x4d, 0x5a, 0, 0]), refused());
      expect(
        () => ok('a.pdf', 'application/pdf', utf8.encode('hello')),
        refused(),
      );
    });

    test('refuses active content', () {
      expect(
        () => ok(
          'a.svg',
          'image/svg+xml',
          utf8.encode('<svg><script>alert(1)</script></svg>'),
        ),
        refused(),
      );
      expect(
        () => ok(
          'a.svg',
          'image/svg+xml',
          utf8.encode('<svg onload="x()"></svg>'),
        ),
        refused(),
      );
      expect(
        () => ok(
          'a.pdf',
          'application/pdf',
          latin1.encode('%PDF-1.7 << /OpenAction << /S /JavaScript >> >>'),
        ),
        refused(),
      );
      expect(
        () => ok(
          'a.docx',
          syncableArtifactTypes['docx']!,
          _office({
            '[Content_Types].xml': '<Types/>',
            'word/document.xml': '<w:document/>',
            'word/vbaProject.bin': 'macro',
          }),
        ),
        refused(),
      );
      expect(
        () => ok(
          'a.xlsx',
          syncableArtifactTypes['xlsx']!,
          _office({
            '[Content_Types].xml':
                '<Types><Override ContentType="application/vnd.ms-excel.sheet.macroEnabled.main+xml"/></Types>',
            'xl/workbook.xml': '<workbook/>',
          }),
        ),
        refused(),
      );
    });

    test('file names are made safe', () {
      expect(sanitizeArtifactName(r'..\..\evil.png'), 'evil.png');
      expect(sanitizeArtifactName('CON.txt'), 'artifact_CON.txt');
      expect(sanitizeArtifactName('a<b>:c.md'), 'a_b__c.md');
      expect(sanitizeArtifactName('report.final.pdf'), 'report_final.pdf');
      expect(() => sanitizeArtifactName('x.png.exe'), refused());
    });
  });

  test('a fresh database has sync ids and unique indexes', () async {
    final c = await a.repo.createConversation(title: 'x');
    final row = await (a.db.select(
      a.db.chatConversations,
    )..where((t) => t.id.equals(c))).getSingle();
    expect(row.syncId, hasLength(32));
    final indexes = await a.db
        .customSelect("SELECT name FROM sqlite_master WHERE type = 'index'")
        .get();
    expect(
      indexes.map((r) => r.read<String>('name')),
      containsAll(['chat_messages_sync_id', 'chat_artifacts_sync_id']),
    );
  });

  test('a version 3 database upgrades and gets sync ids', () async {
    final db = ChatDatabase(
      NativeDatabase.memory(
        setup: (raw) {
          raw.execute('''
            CREATE TABLE chat_projects (id INTEGER PRIMARY KEY AUTOINCREMENT,
              name TEXT NOT NULL, description TEXT NOT NULL DEFAULT '',
              memory TEXT NOT NULL DEFAULT '', created_at INTEGER NOT NULL);
            CREATE TABLE chat_conversations (id INTEGER PRIMARY KEY AUTOINCREMENT,
              title TEXT NOT NULL, created_at INTEGER NOT NULL,
              updated_at INTEGER NOT NULL, pinned INTEGER NOT NULL DEFAULT 0,
              project_id INTEGER NULL REFERENCES chat_projects (id));
            CREATE TABLE chat_messages (id INTEGER PRIMARY KEY AUTOINCREMENT,
              conversation_id INTEGER NOT NULL REFERENCES chat_conversations (id),
              role TEXT NOT NULL, content TEXT NOT NULL, metadata_json TEXT NULL,
              created_at INTEGER NOT NULL);
            CREATE TABLE chat_artifacts (id INTEGER PRIMARY KEY AUTOINCREMENT,
              conversation_id INTEGER NULL, name TEXT NOT NULL,
              path TEXT NOT NULL UNIQUE, mime_type TEXT NOT NULL,
              created_at INTEGER NOT NULL);
            INSERT INTO chat_projects (name, created_at) VALUES ('P', 1);
            INSERT INTO chat_conversations (title, created_at, updated_at)
              VALUES ('Old chat', 1, 1);
            INSERT INTO chat_messages (conversation_id, role, content, created_at)
              VALUES (1, 'user', 'hi', 1);
            INSERT INTO chat_artifacts (name, path, mime_type, created_at)
              VALUES ('a.png', '/x/a.png', 'image/png', 1);
            PRAGMA user_version = 3;
          ''');
        },
      ),
    );
    addTearDown(db.close);
    final message = (await db.select(db.chatMessages).get()).single;
    final project = (await db.select(db.chatProjects).get()).single;
    final artifact = (await db.select(db.chatArtifacts).get()).single;
    final conversation = (await db.select(db.chatConversations).get()).single;
    expect(message.syncId, hasLength(32));
    expect(project.syncId, hasLength(32));
    expect(artifact.syncId, hasLength(32));
    expect(conversation.archived, isFalse);
    expect(conversation.archiveChangedAt, isNull);
    expect(conversation.isPrivate, isFalse);
    expect(artifact.isPrivate, isFalse);
    expect(message.sealed, isFalse);
    final snapshot = await ChatHistorySync(db).export() as Map;
    expect((snapshot['messages'] as List).single['content'], 'hi');
  });
}

String _sha(List<int> bytes) => sha256.convert(bytes).toString();
