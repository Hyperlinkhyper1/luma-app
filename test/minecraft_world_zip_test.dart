import 'dart:io';
import 'dart:math';

import 'package:archive/archive.dart';
import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/data/minecraft_launcher_database.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/external_instance_import.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/world_reader.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_repository.dart';
import 'package:luma/security/secure_secret_store.dart';
import 'package:luma/storage/storage_guard.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _SupportPaths extends PathProviderPlatform {
  _SupportPaths(this.path);
  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}

final _s = Platform.pathSeparator;

File _at(Directory base, String path) =>
    File('${base.path}$_s${path.replaceAll('/', _s)}');

void _put(Directory base, String path, List<int> bytes) => _at(base, path)
  ..parent.createSync(recursive: true)
  ..writeAsBytesSync(bytes);

List<int> _noise(int length, int seed) {
  final random = Random(seed);
  return List.generate(length, (_) => random.nextInt(256));
}

Map<String, List<int>> _snapshot(Directory dir) => {
  for (final file in dir.listSync(recursive: true).whereType<File>())
    file.path.substring(dir.path.length + 1).replaceAll(_s, '/'): file
        .readAsBytesSync(),
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory temp;
  late Directory saves;
  late PathProviderPlatform previousPaths;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('luma-world-zip-');
    previousPaths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _SupportPaths(temp.path);
    saves = Directory(
      [temp.path, 'minecraft', 'instances', 'a', 'saves'].join(_s),
    )..createSync(recursive: true);
  });

  tearDown(() {
    PathProviderPlatform.instance = previousPaths;
    temp.deleteSync(recursive: true);
  });

  File zipOf(Map<String, List<int>> files, {String name = 'Shared.zip'}) {
    final archive = Archive();
    for (final MapEntry(:key, :value) in files.entries) {
      archive.addFile(ArchiveFile.bytes(key, value));
    }
    return _at(temp, name)..writeAsBytesSync(ZipEncoder().encode(archive));
  }

  Future<void> refuses(File zip) async {
    final before = _snapshot(saves);
    await expectLater(
      WorldReader.importWorldZip('a', zip),
      throwsA(isA<WorldReaderException>()),
    );
    expect(_snapshot(saves), before);
    expect(
      saves.listSync().where((e) => e.path.contains('.luma-import-')),
      isEmpty,
    );
  }

  test('a backup comes back exactly as it was', () async {
    _put(saves, 'W/level.dat', [1]);
    _put(saves, 'W/data/empty.dat', []);
    for (var i = 0; i < 5; i++) {
      _put(saves, 'W/region/r.$i.0.mca', _noise(1500000, i));
    }
    final world = Directory('${saves.path}${_s}W');
    final before = _snapshot(world);
    final zip = await WorldReader.backupWorld('a', 'W');
    world.deleteSync(recursive: true);
    expect(await WorldReader.importWorldZip('a', zip), 'W');
    expect(_snapshot(world), before);
  });

  test('restoring leaves the world that is there alone, open or not', () async {
    _put(saves, 'W/level.dat', [1]);
    _put(saves, 'W/session.lock', [1]);
    final zip = await WorldReader.backupWorld('a', 'W');
    _put(saves, 'W/level.dat', [2]);
    _put(saves, 'W/region/r.1.0.mca', [2]);
    final game = _at(saves, 'W/session.lock').openSync(mode: FileMode.append)
      ..lockSync(FileLock.exclusive);
    try {
      expect(await WorldReader.importWorldZip('a', zip), 'W (2)');
      expect(await WorldReader.importWorldZip('a', zip), 'W (3)');
    } finally {
      game.unlockSync();
      game.closeSync();
    }
    expect(_snapshot(Directory('${saves.path}${_s}W')), {
      'level.dat': [2],
      'session.lock': [1],
      'region/r.1.0.mca': [2],
    });
    expect(_snapshot(Directory('${saves.path}${_s}W (2)')), {
      'level.dat': [1],
      'session.lock': [1],
    });
  });

  test('a damaged zip adds nothing', () async {
    final zip = zipOf({
      'W/level.dat': [1],
      'W/region/r.0.0.mca': _noise(300000, 1),
    });
    final whole = zip.readAsBytesSync();
    final flipped = [...whole];
    flipped[150000] ^= 0xff;
    zip.writeAsBytesSync(flipped);
    await refuses(zip);
    zip.writeAsBytesSync(whole.sublist(0, 200000));
    await refuses(zip);
  });

  test('a zip without exactly one world adds nothing', () async {
    await refuses(zipOf({'readme.txt': [1]}));
    await refuses(zipOf({'A/level.dat': [1], 'B/level.dat': [2]}));
    await refuses(zipOf({'W/level.dat': [1], 'W/../../../evil.txt': [2]}));
  });

  test('the world is found wherever it is in the zip', () async {
    final loose = zipOf({'level.dat': [1], 'region/r.mca': [2]});
    expect(await WorldReader.importWorldZip('a', loose), 'Shared');
    final deep = zipOf({
      'readme.txt': [0],
      'saves/Island/level.dat': [1],
      'saves/Island/backup/level.dat': [3],
    });
    expect(await WorldReader.importWorldZip('a', deep), 'Island');
    expect(_snapshot(Directory('${saves.path}${_s}Island')), {
      'level.dat': [1],
      'backup/level.dat': [3],
    });
  });

  group('copying an instance from another launcher', () {
    late Directory game;
    late MinecraftLauncherDatabase db;
    late MinecraftLauncherRepository repository;

    setUp(() {
      StorageGuard.instance = StorageGuardService();
      FlutterSecureStorage.setMockInitialValues({});
      db = MinecraftLauncherDatabase(NativeDatabase.memory());
      repository = MinecraftLauncherRepository(
        db,
        secretStore: SecureSecretStore(
          storageDir: Directory('${temp.path}${_s}secrets')..createSync(),
        ),
      );
      game = Directory('${temp.path}${_s}theirs')..createSync();
      _put(game, 'saves/W/level.dat', [1, 2, 3]);
      _put(game, 'saves/W/session.lock', [1, 2, 3]);
      _put(game, 'options.txt', [1, 2, 3]);
    });

    tearDown(() async {
      await db.close();
      StorageGuard.instance.dispose();
    });

    Future<List<String>> copyWhileLocked(String path) async {
      final skipped = <String>[];
      final file = _at(game, path).openSync(mode: FileMode.append)
        ..lockSync(FileLock.exclusive);
      try {
        await ExternalInstanceImporter.importInstance(
          repository: repository,
          source: ExternalInstance(
            launcher: ExternalLauncher.modrinth,
            name: 'Pack',
            mcVersion: '26.2',
            loader: 'fabric',
            loaderVersion: '0.20.1',
            gameDir: game,
          ),
          onSkipped: skipped.addAll,
          identifyOnModrinth: false,
        );
      } finally {
        file.unlockSync();
        file.closeSync();
      }
      return skipped;
    }

    test('names a file it could not read', () async {
      expect(await copyWhileLocked('options.txt'), ['options.txt']);
      expect(await repository.watchInstances().first, hasLength(1));
    });

    test('never brings an open or incomplete world', () async {
      for (final path in ['saves/W/session.lock', 'saves/W/level.dat']) {
        await expectLater(
          copyWhileLocked(path),
          throwsA(isA<WorldReaderException>()),
        );
        expect(await repository.watchInstances().first, isEmpty);
      }
    });
    // Only another program is kept out by a lock on Linux.
  }, skip: !Platform.isWindows);
}
