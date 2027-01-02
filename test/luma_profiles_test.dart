import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart' show IconData, Icons;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/mc_paths.dart';
import 'package:luma/profiles/luma_profiles.dart';
import 'package:luma/security/secure_secret_store.dart';
import 'package:luma/sync/server_access.dart';
import 'package:luma/sync/sync_collections.dart';
import 'package:luma/sync/sync_service.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _Paths extends PathProviderPlatform {
  _Paths(this.path);
  final String path;
  @override
  Future<String?> getApplicationSupportPath() async => '$path/support';
  @override
  Future<String?> getApplicationDocumentsPath() async => '$path/documents';
}

/// Keeps its data in the open profile, like every feature does.
class _Memory extends SyncCollection {
  Future<File> _file() async =>
      File('${(await getApplicationSupportDirectory()).path}/memory.json');
  @override
  String get id => 'assistant_memory';
  @override
  String get label => 'Memory';
  @override
  IconData get icon => Icons.memory;
  @override
  Stream<void> get changes => const Stream.empty();
  @override
  Future<Object?> export() async {
    final file = await _file();
    return await file.exists() ? jsonDecode(await file.readAsString()) : null;
  }

  @override
  Future<void> import(Object? data) async =>
      (await _file()).writeAsString(jsonEncode(data));
}

class _Server {
  _Server(this._server) {
    _server.listen((request) async {
      final body = await request.fold<List<int>>([], (a, b) => a..addAll(b));
      final path = request.uri.path;
      Object answer = const <String, Object>{};
      if (path.endsWith('/auth/params')) {
        answer = {
          'kdfSalt': base64Encode(List.filled(16, 3)),
          'kdfIterations': 50000,
        };
      } else if (path.endsWith('/auth/login')) {
        answer = {
          'token': 'token-of-${jsonDecode(utf8.decode(body))['email']}',
          'expiresAtMs': 1 << 40,
          'quotaBytes': 1 << 30,
        };
      } else if (path.endsWith('/account')) {
        answer = {
          'email': 'x',
          'usedBytes': 0,
          'quotaBytes': 1 << 30,
          'planId': 'nova',
          'status': 'active',
          'collections': <Object>[],
        };
      } else if (request.method == 'PUT') {
        uploads.add(request.headers.value('authorization')!);
        answer = {'version': 1, 'usedBytes': 1, 'quotaBytes': 1 << 30};
      }
      request.response
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(answer));
      await request.response.close();
    });
  }
  final HttpServer _server;
  final uploads = <String>[];
  String get url => 'http://127.0.0.1:${_server.port}';
  Future<void> close() => _server.close(force: true);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late _Server server;
  late SyncService sync;
  var restarts = 0;
  const a = 'a@example.com';
  const b = 'b@example.com';

  Future<void> start() async {
    final profiles = await LumaProfiles.open(finishSwitch: true);
    profiles.restart = () async => restarts++;
    sync = SyncService(collections: [_Memory()], profiles: profiles);
    await sync.init();
  }

  /// What a restart does: everything is opened again from the disk.
  Future<void> restart() async {
    sync.dispose();
    await pumpEventQueue();
    await start();
  }

  Future<void> signIn(String email) => sync.signIn(
    serverUrl: server.url,
    email: email,
    password: 'a-long-password-of-$email',
  );

  Future<Object?> memory() => _Memory().export();

  setUp(() async {
    HttpOverrides.global = null;
    FlutterSecureStorage.setMockInitialValues({});
    SecureSecretStore.profile = '';
    dir = await Directory.systemTemp.createTemp('luma_profiles_test');
    await Directory('${dir.path}/support').create();
    PathProviderPlatform.instance = _Paths(dir.path);
    server = _Server(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));
    restarts = 0;
    await start();
  });

  tearDown(() async {
    sync.dispose();
    await pumpEventQueue();
    LumaProfiles.instance = null;
    SecureSecretStore.profile = '';
    ServerAccessGate.instance.setApproved(false);
    await server.close();
    // A round of sync that was under way may still save its state.
    for (var i = 0; i < 20 && await dir.exists(); i++) {
      try {
        await dir.delete(recursive: true);
      } on FileSystemException {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
  });

  test('a second account never sees or uploads the data of the first', () async {
    await _Memory().import('secret of A');
    await signIn(a);
    await sync.syncNow();
    expect(restarts, 0, reason: 'the first account keeps what is here');
    expect(server.uploads, contains('Bearer token-of-$a'));

    await sync.signOut();
    expect(restarts, 1);
    await restart();
    expect(sync.signedIn, isFalse);
    expect(await memory(), isNull);

    await signIn(b);
    expect(restarts, 1, reason: 'B takes over the profile without an owner');
    await _Memory().import('secret of B');
    await sync.syncNow();
    await sync.signOut();
    await restart();
    expect(await memory(), isNull);

    server.uploads.clear();
    await signIn(a);
    expect(restarts, 3);
    expect(sync.signedIn, isFalse, reason: 'not in the profile that is open');
    expect(server.uploads, isEmpty);
    await restart();
    expect(sync.email, a);
    expect(sync.serverReady, isTrue);
    expect(await memory(), 'secret of A');
  });

  test('another account signing in over an ended session gets its own', () async {
    await signIn(a);
    await _Memory().import('secret of A');
    await signIn(b);
    expect(restarts, 1);
    expect(sync.email, a);
    await restart();
    expect(sync.email, b);
    expect(await memory(), isNull);
  });

  test('saved keys are apart', () async {
    await signIn(a);
    await SecureSecretStore.instance.write('vault', 'key of A');
    await signIn(b);
    await restart();
    expect(await SecureSecretStore.instance.read('vault'), isNull);
    expect(
      await const FlutterSecureStorage().read(key: 'luma.vault'),
      'key of A',
      reason: 'the first profile keeps the names from before profiles',
    );
    expect(
      (await const FlutterSecureStorage().readAll()).keys.where(
        (key) => key.contains('handover'),
      ),
      isEmpty,
    );
  });

  test('data from before profiles stays where it is, with its account', () async {
    await signIn(a);
    await _Memory().import('old data');
    await LumaProfiles.instance!.release();
    await restart();
    expect(sync.email, a);
    expect(await memory(), 'old data');
    expect(LumaProfiles.instance!.isFirst, isTrue);
    expect(
      await LumaProfiles.instance!.owner(),
      LumaProfiles.ownerKey(server.url, a),
    );
  });

  test('an unreadable pointer opens nobody\'s data', () async {
    await signIn(a);
    await _Memory().import('secret of A');
    await File('${dir.path}/support/luma_profiles.json').writeAsString('{');
    await restart();
    expect(sync.signedIn, isFalse);
    expect(await memory(), isNull);
    await signIn(a);
    await restart();
    expect(await memory(), 'secret of A');
  });

  test('a sign-out that was cut off is completed at the next start', () async {
    await signIn(a);
    await _Memory().import('secret of A');
    LumaProfiles.instance!.restart = null;
    await expectLater(sync.signOut(), throwsStateError);
    await File(
      '${dir.path}/support/luma_profiles.json',
    ).writeAsString('{"active":""}');
    await restart();
    expect(restarts, 1);
    await restart();
    expect(await memory(), isNull);
  });

  test('downloads are shared, instances and documents are not', () async {
    await signIn(a);
    final versions = (await McPaths.versions()).path;
    final instances = (await McPaths.instancesRoot()).path;
    final documents = (await getProfileDocumentsDirectory()).path;
    expect(documents, '${dir.path}/documents');
    await signIn(b);
    await restart();
    expect((await McPaths.versions()).path, versions);
    expect((await McPaths.instancesRoot()).path, isNot(instances));
    expect((await getProfileDocumentsDirectory()).path, isNot(documents));
  });
}
