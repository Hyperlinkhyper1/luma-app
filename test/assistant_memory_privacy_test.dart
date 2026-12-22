import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart' show Icons;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/chat/data/chat_vault.dart';
import 'package:luma/features/chat/memory/assistant_memory_repository.dart';
import 'package:luma/sync/sync_collections.dart';
import 'package:luma/sync/sync_service.dart';

import 'test_vault.dart';

class _RealHttpOverrides extends HttpOverrides {}

/// Memory is encrypted on disk, and one that can't be read never takes the
/// place of the synced copy.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  FlutterSecureStorage.setMockInitialValues({});
  late Directory dir;
  final open = <AssistantMemoryRepository>[];

  setUp(() async => dir = await Directory.systemTemp.createTemp('luma_mem_'));
  tearDown(() async {
    for (final memory in open) {
      memory.dispose();
    }
    open.clear();
    await dir.delete(recursive: true);
  });

  File file() => File('${dir.path}/luma_assistant_memory.json');

  Future<AssistantMemoryRepository> load([ChatVault? vault]) async {
    final memory = AssistantMemoryRepository(
      vault: vault ?? testVault(),
      supportDirectoryProvider: () async => dir,
    );
    open.add(memory);
    await memory.ready;
    return memory;
  }

  Future<void> learn(AssistantMemoryRepository memory, String fact) =>
      memory.remember(section: MemorySection.you, title: 'You', fact: fact);

  test('is unreadable on disk and reads back', () async {
    final memory = await load();
    await learn(memory, 'Likes tea');
    await memory.setProfile(const AssistantUserProfile(callMe: 'Sam'));
    final text = file().readAsStringSync();
    for (final word in ['tea', 'Sam', 'entries', 'profile']) {
      expect(text, isNot(contains(word)));
    }
    final again = await load();
    expect(again.entries.single.body, 'Likes tea');
    expect(again.profile.callMe, 'Sam');
  });

  test('a memory from before is taken over and encrypted at once', () async {
    file().writeAsStringSync(
      jsonEncode({
        'entries': [
          {'id': '1', 'section': 'you', 'title': 'You', 'body': 'Likes tea'},
        ],
        'language': 'nl',
      }),
    );
    final memory = await load();
    expect(memory.entries.single.body, 'Likes tea');
    expect(memory.languageCode, 'nl');
    expect(await memory.copyLost(), isFalse);
    expect(file().readAsStringSync(), isNot(contains('tea')));
    expect(dir.listSync(), hasLength(1));
    expect((await load()).entries.single.body, 'Likes tea');
  });

  test('without the key nothing changes, and it recovers', () async {
    await learn(await load(), 'Likes tea');
    final before = file().readAsStringSync();
    var reachable = false;
    final memory = await load(
      ChatVault(
        loadKey: () async =>
            reachable ? Uint8List(32) : throw StateError('locked'),
      ),
    );
    expect(memory.locked, isTrue);
    expect(memory.memoryEnabled, isFalse);
    await memory.setProfile(const AssistantUserProfile(callMe: 'Sam'));
    await expectLater(
      learn(memory, 'Likes coffee'),
      throwsA(isA<AssistantMemoryLocked>()),
    );
    await expectLater(
      memory.exportData(),
      throwsA(isA<AssistantMemoryLocked>()),
    );
    expect(file().readAsStringSync(), before);

    reachable = true;
    await learn(memory, 'Likes coffee');
    expect(memory.locked, isFalse);
    expect(memory.entries.single.body, 'Likes tea\nLikes coffee');
  });

  test('a file that cannot be opened any more is kept aside', () async {
    await learn(await load(), 'Likes tea');
    final before = file().readAsStringSync();
    final memory = await load(testVault(9));
    expect(memory.entries, isEmpty);
    expect(await memory.copyLost(), isTrue);
    expect(file().readAsStringSync(), before);

    await learn(memory, 'Likes coffee');
    final aside = dir.listSync().whereType<File>().where(
      (f) => f.path.contains('.unreadable-'),
    );
    expect(aside.single.readAsStringSync(), before);
    expect((await load(testVault(9))).entries.single.body, 'Likes coffee');
  });

  group('synced', () {
    late HttpServer server;
    late AssistantMemoryRepository memory;
    late SyncService sync;
    Uint8List? blob;
    var version = 0;

    Future<void> start() => HttpOverrides.runWithHttpOverrides(() async {
      blob = null;
      version = 0;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) async {
        final response = request.response;
        final path = request.uri.path;
        Object result = {};
        if (path.endsWith('/auth/params')) {
          result = {
            'kdfSalt': base64Encode(List<int>.filled(16, 7)),
            'kdfIterations': 50000,
          };
        } else if (path.endsWith('/auth/login')) {
          result = {'token': 'fixture-session'};
        } else if (path.endsWith('/account')) {
          result = {
            'email': 'alice@example.test',
            'status': 'active',
            'collections': [
              if (blob != null)
                {
                  'name': kAssistantMemoryCollectionId,
                  'version': version,
                  'size': blob!.length,
                  'payloadSavedAtMs': 1,
                },
            ],
          };
        } else if (path.endsWith('/sync/$kAssistantMemoryCollectionId')) {
          if (request.method == 'GET') {
            response.headers.set('x-version', version);
            response.headers.set('x-payload-saved-at', 1);
            response.add(blob!);
            await response.close();
            return;
          }
          final bytes = BytesBuilder();
          await request.forEach(bytes.add);
          blob = bytes.toBytes();
          result = {'version': ++version};
        } else {
          response.statusCode = 404;
        }
        response.headers.contentType = ContentType.json;
        response.write(jsonEncode(result));
        await response.close();
      });
      sync = SyncService(
        collections: [
          JsonStoreSyncCollection(
            id: kAssistantMemoryCollectionId,
            label: 'Memory',
            icon: Icons.psychology,
            listenable: memory,
            exporter: () => memory.exportData(),
            importer: (data) => memory.importData(data),
            lossChecker: () => memory.copyLost(),
          ),
        ],
      );
      addTearDown(sync.dispose);
      await sync.init();
      await sync.signIn(
        serverUrl: 'http://127.0.0.1:${server.port}',
        email: 'alice@example.test',
        password: 'fixture-password',
      );
      await sync.syncNow();
      expect(sync.lastError, isNull);
      expect(blob, isNotNull);
    }, _RealHttpOverrides());

    test('a lost memory comes back from the server', () async {
      memory = await load();
      await learn(memory, 'Likes tea');
      await start();
      final pushed = version;

      memory = await load(testVault(9));
      expect(memory.entries, isEmpty);
      await sync.syncNow();
      expect(sync.lastError, isNull);
      expect(memory.entries.single.body, 'Likes tea');
      expect(await memory.copyLost(), isFalse);
      expect(version, pushed, reason: 'nothing empty was uploaded');
      expect((await load(testVault(9))).entries.single.body, 'Likes tea');
    });

    test('a locked memory leaves the server copy alone', () async {
      memory = await load();
      await learn(memory, 'Likes tea');
      await start();
      final pushed = version;

      memory = await load(ChatVault(loadKey: () async => throw StateError('')));
      await sync.syncNow();
      expect(sync.lastError, contains('Memory'));
      expect(version, pushed);
    });

    test('a fresh start is synced when the server had nothing', () async {
      await learn(await load(), 'Likes tea');
      memory = await load(testVault(9));
      await start();
      await learn(memory, 'Likes coffee');
      final pushed = version;
      await sync.syncNow();
      expect(version, greaterThan(pushed));
      expect(memory.entries.single.body, 'Likes coffee');
    });
  });
}
