// A round of sync comes by every ten seconds. These tests guard that it leaves
// a collection alone while nothing changed, and still notices every change.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart' show Icons, ValueNotifier;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/finance/data/database.dart';
import 'package:luma/sync/server_access.dart';
import 'package:luma/sync/sync_collections.dart';
import 'package:luma/sync/sync_service.dart';

class _RealHttpOverrides extends HttpOverrides {}

class _CountingCollection extends DriftSyncCollection {
  _CountingCollection(AppDatabase db)
    : super(id: 'finance', label: 'Finance', icon: Icons.wallet, db: db);

  int exports = 0;

  @override
  Future<Object?> export() {
    exports++;
    return super.export();
  }
}

/// The few endpoints a sync round uses, holding one encrypted copy.
class _FakeServer {
  _FakeServer(this._server) {
    _server.listen(_answer);
  }

  static Future<_FakeServer> start() async =>
      _FakeServer(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));

  final HttpServer _server;
  Uint8List? blob;
  int version = 0;
  int savedAt = 0;

  String get url => 'http://127.0.0.1:${_server.port}';
  Future<void> close() => _server.close(force: true);

  Future<void> _answer(HttpRequest request) async {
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
              'name': 'finance',
              'version': version,
              'size': blob!.length,
              'payloadSavedAtMs': savedAt,
            },
        ],
      };
    } else if (path.endsWith('/sync/finance') && request.method == 'GET') {
      response.headers.set('x-version', version);
      response.headers.set('x-payload-saved-at', savedAt);
      response.add(blob!);
      await response.close();
      return;
    } else if (path.endsWith('/sync/finance') && request.method == 'PUT') {
      final bytes = BytesBuilder();
      await request.forEach(bytes.add);
      blob = bytes.takeBytes();
      savedAt = int.parse(request.headers.value('x-payload-saved-at')!);
      result = {'version': ++version};
    } else {
      response.statusCode = 404;
      result = {'code': 'not_found', 'message': 'unexpected path'};
    }
    response.headers.contentType = ContentType.json;
    response.write(jsonEncode(result));
    await response.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  tearDown(() => ServerAccessGate.instance.setApproved(false));

  Future<void> withDevices(
    Future<void> Function(
      _FakeServer server,
      Future<(AppDatabase, _CountingCollection, SyncService)> Function() device,
    )
    body,
  ) => HttpOverrides.runWithHttpOverrides(() async {
    final server = await _FakeServer.start();
    addTearDown(server.close);
    await body(server, () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final collection = _CountingCollection(db);
      final sync = SyncService(collections: [collection]);
      addTearDown(sync.dispose);
      await sync.init();
      await sync.signIn(
        serverUrl: server.url,
        email: 'alice@example.test',
        password: 'fixture-password',
      );
      await sync.enableCollection('finance');
      await sync.syncNow(silent: true);
      await pumpEventQueue();
      await sync.syncNow(silent: true);
      expect(sync.lastError, isNull);
      return (db, collection, sync);
    });
  }, _RealHttpOverrides());

  Future<void> addPot(AppDatabase db, String name) => db
      .into(db.pots)
      .insert(
        PotsCompanion.insert(
          name: name,
          colorValue: 0xFF112233,
          iconCodepoint: 42,
        ),
      );

  Future<Iterable<String>> potNames(AppDatabase db) async =>
      (await db.select(db.pots).get()).map((pot) => pot.name);

  test('a quiet collection is not exported again', () async {
    await withDevices((server, device) async {
      final (_, collection, sync) = await device();
      final version = server.version;
      collection.exports = 0;
      for (var round = 0; round < 5; round++) {
        await sync.syncNow(silent: true);
      }
      expect(collection.exports, 0);
      expect(server.version, version);

      await sync.syncNow();
      expect(collection.exports, greaterThan(0));
    });
  });

  test('a change here is uploaded by the next round', () async {
    await withDevices((server, device) async {
      final (db, _, sync) = await device();
      final version = server.version;
      await addPot(db, 'Holiday');
      await pumpEventQueue();
      await sync.syncNow(silent: true);
      expect(server.version, version + 1);

      await (db.delete(db.pots)..where((p) => p.name.equals('Holiday'))).go();
      await pumpEventQueue();
      await sync.syncNow(silent: true);
      expect(server.version, version + 2);
    });
  });

  test('a change on another device still comes in', () async {
    await withDevices((server, device) async {
      final (dbA, _, syncA) = await device();
      final (dbB, _, syncB) = await device();
      await syncA.syncNow(silent: true);
      await syncB.syncNow(silent: true);

      await addPot(dbA, 'Bicycle');
      await pumpEventQueue();
      await syncA.syncNow(silent: true);
      await syncB.syncNow(silent: true);
      expect(syncB.lastError, isNull);
      expect(await potNames(dbB), contains('Bicycle'));

      await addPot(dbB, 'Garden');
      await pumpEventQueue();
      await syncB.syncNow(silent: true);
      await syncA.syncNow(silent: true);
      expect(await potNames(dbA), containsAll(['Bicycle', 'Garden']));
    });
  });

  test('a quiet JsonStoreSyncCollection is not exported again', () async {
    await HttpOverrides.runWithHttpOverrides(() async {
      final server = await _FakeServer.start();
      addTearDown(server.close);
      final revision = ValueNotifier<int>(0);
      var value = 'alpha';
      var exports = 0;
      final collection = JsonStoreSyncCollection(
        id: 'finance',
        label: 'Notes',
        icon: Icons.note,
        listenable: revision,
        exporter: () async {
          exports++;
          return {'value': value};
        },
        importer: (data) async {
          value = (data as Map<String, dynamic>)['value'] as String;
        },
      );
      final sync = SyncService(collections: [collection]);
      addTearDown(sync.dispose);
      await sync.init();
      await sync.signIn(
        serverUrl: server.url,
        email: 'alice@example.test',
        password: 'fixture-password',
      );
      await sync.enableCollection('finance');
      await sync.syncNow(silent: true);
      await pumpEventQueue();
      await sync.syncNow(silent: true);
      expect(sync.lastError, isNull);

      final version = server.version;
      exports = 0;
      for (var round = 0; round < 5; round++) {
        await sync.syncNow(silent: true);
      }
      expect(exports, 0);
      expect(server.version, version);

      value = 'beta';
      revision.value++;
      await pumpEventQueue();
      await sync.syncNow(silent: true);
      expect(exports, 1);
      expect(server.version, version + 1);
    }, _RealHttpOverrides());
  });
}
