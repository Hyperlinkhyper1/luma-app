import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/data/minecraft_launcher_database.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/content_folder.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/external_instance_import.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/instance_duplicator.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/instance_mover.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/mc_paths.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/other_launchers/hand_over.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/other_launchers/mmc_launcher.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/other_launchers/other_launcher.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/safe_copy.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_repository.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/instance_actions.dart';
import 'package:luma/security/secure_secret_store.dart';
import 'package:luma/storage/storage_guard.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _SupportPaths extends PathProviderPlatform {
  _SupportPaths(this.path);
  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}

final _s = Platform.pathSeparator;

File _file(Directory base, String relative) =>
    File('${base.path}$_s${relative.replaceAll('/', _s)}');

void _write(Directory base, String relative, String content) =>
    _file(base, relative)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(content);

Map<String, String> _snapshot(Directory dir) => {
  for (final file in dir.listSync(recursive: true).whereType<File>())
    file.path.substring(dir.path.length + 1).replaceAll(_s, '/'): file
        .readAsStringSync(),
};

const _pack = {
  'mods/sodium.jar': 'sodium',
  'config/sodium.json': '{"a":1}',
  'saves/World/level.dat': 'world',
  'saves/World/region/r.0.0.mca': 'chunks',
  'options.txt': 'fov:90',
};

Matcher _moveFails({required bool restored}) => throwsA(
  isA<InstanceMoveException>().having((e) => e.restored, 'restored', restored),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory temp;
  late Directory from;
  late Directory to;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('luma transfer ');
    from = Directory('${temp.path}${_s}from')..createSync();
    to = Directory('${temp.path}${_s}to')..createSync();
  });
  tearDown(() => temp.delete(recursive: true));

  void fill(Directory dir) => _pack.forEach((k, v) => _write(dir, k, v));

  group('a copy', () {
    test('never replaces a file', () async {
      _write(from, 'a', 'new');
      _write(to, 'a', 'old');
      await expectLater(
        SafeCopy.copy(_file(from, 'a'), _file(to, 'a').path),
        throwsA(isA<FileSystemException>()),
      );
      await expectLater(
        SafeCopy.rename(_file(from, 'a'), _file(to, 'a').path),
        throwsA(isA<FileSystemException>()),
      );
      expect(_snapshot(to), {'a': 'old'});
      expect(_snapshot(from), {'a': 'new'});
    });

    test('is the same to the last byte, also past one buffer', () async {
      final bytes = List.generate((1 << 20) + 13, (i) => i * 31 % 251);
      final source = _file(from, 'big')..writeAsBytesSync(bytes);
      _write(to, 'big${SafeCopy.partial}', 'of a copy that was cut off');
      await SafeCopy.copy(source, _file(to, 'big').path, flush: true);
      expect(_file(to, 'big').readAsBytesSync(), bytes);
      expect(to.listSync(), hasLength(1));

      final other = _file(from, 'other')
        ..writeAsBytesSync([...bytes]..last ^= 1);
      expect(await SafeCopy.isStartOf(other, source), isFalse);
      other.writeAsBytesSync(bytes.sublist(0, 1 << 20));
      expect(await SafeCopy.isStartOf(other, source), isTrue);
      expect(await SafeCopy.isStartOf(source, other), isFalse);
    });
  });

  for (final canRename in [true, false]) {
    group(canRename ? 'on one drive' : 'across drives', () {
      Future<void> move({
        Future<void> Function()? onInPlace,
        void Function(String, double?)? onStatus,
      }) => InstanceMover.move(
        from: from,
        to: to,
        skip: const {},
        canRename: canRename,
        onInPlace: onInPlace,
        onStatus: onStatus,
      );
      Future<void> finish() => InstanceMover.finish(
        from: from,
        to: to,
        skip: const {'logs'},
        canRename: canRename,
      );

      test('everything goes back when luma can\'t record the move', () async {
        fill(from);
        await expectLater(
          move(onInPlace: () => throw StateError('database is locked')),
          _moveFails(restored: true),
        );
        expect(_snapshot(from), _pack);
        expect(_snapshot(to), isEmpty);
      });

      test('a file in the way is not replaced', () async {
        fill(from);
        _write(to, 'options.txt', 'mine');
        await expectLater(move(), _moveFails(restored: true));
        expect(_snapshot(from), _pack);
        expect(_snapshot(to), {'options.txt': 'mine'});
      });

      test('finishing brings a split instance together', () async {
        // Everything but the mods has moved, and luma made its folder anew.
        fill(to);
        Directory('${to.path}${_s}mods').deleteSync(recursive: true);
        Directory('${to.path}${_s}mods').createSync();
        _write(from, 'mods/sodium.jar', 'sodium');
        _write(from, 'logs/latest.log', 'theirs');
        await finish();
        expect(_snapshot(to), _pack);
        expect(_snapshot(from), {'logs/latest.log': 'theirs'});
      });

      test('finishing clears copies that are already there', () async {
        fill(to);
        fill(from);
        _write(from, 'config/big.json${SafeCopy.partial}', 'hal');
        await finish();
        expect(_snapshot(to), _pack);
        expect(from.listSync(), isEmpty);
      });

      test('finishing keeps both when they differ', () async {
        fill(to);
        _write(from, 'options.txt', 'fov:70');
        _write(from, 'saves/World/level.dat', 'another world');
        _write(from, 'saves/World/region/r.1.0.mca', 'other chunks');
        await finish();
        final all = _snapshot(to);
        expect(
          {for (final key in _pack.keys) key: all.remove(key)},
          _pack,
          reason: 'what is in place stays, and no world gets mixed',
        );
        expect(all.remove('saves/World (2)/level.dat'), 'another world');
        expect(all.remove('saves/World (2)/region/r.1.0.mca'), 'other chunks');
        expect(all.keys.single, startsWith(InstanceMover.asideFolder));
        expect(all.values.single, 'fov:70');
        expect(from.listSync(), isEmpty);
      });
    });
  }

  test('putting files back does not replace a newer one', () async {
    fill(from);
    await expectLater(
      InstanceMover.move(
        from: from,
        to: to,
        skip: const {},
        canRename: true,
        onInPlace: () async {
          _write(from, 'options.txt', 'newer');
          throw const FileSystemException();
        },
      ),
      _moveFails(restored: false),
    );
    expect(_snapshot(from), {..._pack, 'options.txt': 'newer'});
    expect(_snapshot(to), {'options.txt': 'fov:90'});
  });

  test('a file that changes during the copy stops the move', () async {
    fill(from);
    await expectLater(
      InstanceMover.move(
        from: from,
        to: to,
        skip: const {},
        canRename: false,
        onStatus: (_, fraction) {
          if (fraction == 1) _write(from, 'saves/World/level.dat', 'played on');
        },
      ),
      _moveFails(restored: true),
    );
    expect(_snapshot(from), {..._pack, 'saves/World/level.dat': 'played on'});
    expect(_snapshot(to), isEmpty);
  });

  test('a link goes along and what it leads to stays', () async {
    final shared = Directory('${temp.path}${_s}shared');
    _write(shared, 'World/level.dat', 'shared world');
    _write(from, 'options.txt', 'fov:90');
    try {
      Link('${from.path}${_s}saves').createSync(shared.path);
    } on FileSystemException {
      markTestSkipped('this account may not make links');
      return;
    }
    await InstanceMover.move(
      from: from,
      to: to,
      skip: const {},
      canRename: false,
    );
    expect(_snapshot(shared), {'World/level.dat': 'shared world'});
    expect(_snapshot(to), {
      'options.txt': 'fov:90',
      'saves/World/level.dat': 'shared world',
    });
    expect(from.listSync(), isEmpty);
  });

  group('with a library', () {
    late MinecraftLauncherDatabase db;
    late MinecraftLauncherRepository repository;
    late PathProviderPlatform previousPaths;
    late McInstance instance;
    late Directory own;

    Future<McInstance> fresh() async =>
        (await repository.watchInstance(instance.id).first)!;

    setUp(() async {
      StorageGuard.instance = StorageGuardService();
      FlutterSecureStorage.setMockInitialValues({});
      final support = Directory('${temp.path}${_s}support')..createSync();
      previousPaths = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _SupportPaths(support.path);
      db = MinecraftLauncherDatabase(NativeDatabase.memory());
      repository = MinecraftLauncherRepository(
        db,
        secretStore: SecureSecretStore(
          storageDir: Directory('${temp.path}${_s}secrets')..createSync(),
        ),
      );
      final id = await repository.createInstance(
        name: 'Pack',
        versionId: '1.20.1',
      );
      instance = (await repository.watchInstance(id).first)!;
      own = await McPaths.ownDir(id);
    });
    tearDown(() async {
      await db.close();
      PathProviderPlatform.instance = previousPaths;
      StorageGuard.instance.dispose();
    });

    group('playing with another launcher', () {
      late Directory root;
      late Directory game;
      late List<List<String>> started;

      LauncherHandOver handOver() => LauncherHandOver(
        repository,
        launcherFor: (kind, at) => _prism(at, started),
      );
      void cutOff({required bool returning}) => _write(
        own,
        LauncherHandOver.recordFile,
        jsonEncode(
          HandOverRecord(
            launcher: ExternalLauncher.prism,
            root: root.path,
            entry: LauncherEntry(
              id: 'Half',
              folder: game.parent.path,
              gameDir: game.path,
            ),
            returning: returning,
          ).toJson(),
        ),
      );

      setUp(() {
        started = [];
        root = Directory('${temp.path}${_s}prism')..createSync();
        game = Directory('${root.path}${_s}instances${_s}Half$_s.minecraft')
          ..createSync(recursive: true);
      });

      test('cut off on the way there, with an empty folder made since', () async {
        fill(own);
        Directory('${own.path}${_s}mods').renameSync('${game.path}${_s}mods');
        Directory('${own.path}${_s}mods').createSync();
        cutOff(returning: false);
        await handOver().bringBack(instance);
        expect(_snapshot(own), _pack);
        expect(await LauncherHandOver.recordOf(instance.id), isNull);
        expect(game.existsSync(), isFalse);
      });

      test('cut off on the way back, the next Play has everything', () async {
        fill(game);
        await repository.setLinkedDir(instance.id, game.path);
        Directory('${game.path}${_s}saves').renameSync('${own.path}${_s}saves');
        cutOff(returning: true);
        await handOver().play(await fresh(), _prism(root, started));
        expect(started, hasLength(1));
        final there = Directory((await fresh()).linkedDir!);
        expect(_snapshot(there), _pack);
        expect(_snapshot(own).keys, [LauncherHandOver.recordFile]);
      });

      test('a way back that fails is a whole instance over there', () async {
        fill(own);
        await handOver().play(instance, _prism(root, started));
        final there = Directory((await fresh()).linkedDir!);
        // The game at its title screen has a mod open, but no log.
        final open = _file(there, 'mods/sodium.jar').openSync(
          mode: FileMode.append,
        );
        try {
          await expectLater(
            handOver().bringBack(await fresh()),
            _moveFails(restored: true),
          );
        } finally {
          open.closeSync();
        }
        expect(_snapshot(there), _pack);
        expect(
          (await LauncherHandOver.recordOf(instance.id))!.returning,
          isFalse,
        );
        await handOver().bringBack(await fresh());
        expect(_snapshot(own), _pack);
      }, skip: !Platform.isWindows);

      test('deleting one keeps worlds that are halfway back', () async {
        fill(game);
        await repository.setLinkedDir(instance.id, game.path);
        expect(
          await forgetInstance(repository, await fresh(), files: false),
          isTrue,
        );

        final id = await repository.createInstance(
          name: 'Pack',
          versionId: '1.20.1',
        );
        instance = (await repository.watchInstance(id).first)!;
        own = await McPaths.ownDir(id);
        await repository.setLinkedDir(id, game.path);
        Directory('${game.path}${_s}saves').renameSync('${own.path}${_s}saves');
        cutOff(returning: true);
        expect(
          await forgetInstance(repository, await fresh(), files: false),
          isFalse,
        );
        expect(_snapshot(own), _pack);
      });

      test('a second job waits for the first', () async {
        fill(own);
        await Future.wait([
          handOver().play(instance, _prism(root, started)),
          handOver().bringBack(instance),
          handOver().play(instance, _prism(root, started)),
        ]);
        expect(_snapshot(Directory((await fresh()).linkedDir!)), _pack);
      });
    });

    test('a move into luma that was cut off is completed', () async {
      _write(own, 'mods/sodium.jar', 'sodium');
      _write(own, 'saves/World/level.dat', 'world');
      _write(
        own,
        ExternalInstanceImporter.moveRecord,
        jsonEncode({'from': from.path}),
      );
      fill(from);
      _write(from, 'profile.json', '{}');
      await ContentFolder.pickUpNewFiles(
        repository: repository,
        instance: instance,
      );
      expect(_snapshot(own), _pack);
      expect(_snapshot(from), {'profile.json': '{}'});
    });

    test('a duplicate has what links lead to, and no notes', () async {
      final shared = Directory('${temp.path}${_s}shared');
      _write(shared, 'mod.json', 'shared config');
      fill(own);
      _write(own, '${InstanceMover.asideFolder}/1/options.txt', 'old');
      var linked = true;
      try {
        Link('${own.path}${_s}config${_s}shared').createSync(shared.path);
      } on FileSystemException {
        linked = false;
      }
      final id = await InstanceDuplicator.duplicate(
        repository: repository,
        source: instance,
        name: 'Copy',
      );
      expect(_snapshot(await McPaths.ownDir(id)), {
        ..._pack,
        if (linked) 'config/shared/mod.json': 'shared config',
      });
    });

    test('an import keeps both of two mods with one name', () async {
      fill(from);
      _write(from, 'mods/off.jar.disabled', 'in mods');
      _write(from, 'disabledmods/off.jar', 'set aside');
      final id = await ExternalInstanceImporter.importInstance(
        repository: repository,
        source: ExternalInstance(
          launcher: ExternalLauncher.atLauncher,
          name: 'Theirs',
          mcVersion: '1.20.1',
          loader: 'vanilla',
          gameDir: from,
          extraDisabledDir: Directory('${from.path}${_s}disabledmods'),
        ),
        identifyOnModrinth: false,
      );
      final copy = _snapshot(await McPaths.instanceDir(id));
      expect(copy, {..._pack, 'mods/off.jar.disabled': 'in mods'});
      expect(_snapshot(from), hasLength(_pack.length + 2));
    });
  });
}

MmcLauncher _prism(Directory root, List<List<String>> started) => MmcLauncher(
  kind: ExternalLauncher.prism,
  root: root,
  exe: File('prismlauncher.exe'),
  running: () async => false,
  startProgram: (exe, args) async => started.add(args),
);
