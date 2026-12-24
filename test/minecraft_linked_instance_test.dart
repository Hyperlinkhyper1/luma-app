import 'dart:io';

import 'package:archive/archive.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/data/minecraft_launcher_database.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/content_folder.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/external_instance_import.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/instance_duplicator.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/instance_mover.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/launcher_storage.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/mc_paths.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/native_library_extractor.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_repository.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_scope.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/import_instances_view.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/instance_actions.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/instance_detail_page.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/security/secure_secret_store.dart';
import 'package:luma/storage/storage_guard.dart';
import 'package:luma/theme/luma_theme.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _SupportPaths extends PathProviderPlatform {
  _SupportPaths(this.path);
  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}

final sep = Platform.pathSeparator;

Future<void> _write(Directory base, String relative, String content) async {
  final file = File('${base.path}$sep${relative.replaceAll('/', sep)}');
  await file.parent.create(recursive: true);
  await file.writeAsString(content);
}

/// Every file below [dir] with its content, to compare before and after.
Map<String, String> _snapshot(Directory dir) => {
  for (final file in dir.listSync(recursive: true).whereType<File>())
    file.path.substring(dir.path.length + 1).replaceAll(sep, '/'): file
        .readAsStringSync(),
};

McInstance _instance({String id = 'a', String? linkedDir}) => McInstance(
  id: id,
  name: 'Pack',
  versionId: '26.2',
  loader: 'fabric',
  minMemoryMb: 1024,
  maxMemoryMb: 4096,
  resolutionWidth: 854,
  resolutionHeight: 480,
  fullscreen: false,
  createdAt: DateTime(2026),
  totalPlayTimeSeconds: 0,
  pinned: false,
  linkedDir: linkedDir,
);

class _FakeRepository extends Fake implements MinecraftLauncherRepository {
  _FakeRepository(this.instances);
  final List<McInstance> instances;

  @override
  Stream<List<McInstance>> watchInstances() => Stream.value(instances);

  @override
  Stream<McInstance?> watchInstance(String id) => Stream.value(instances.first);
}

Widget _app(Widget home, {MinecraftLauncherRepository? repository}) {
  final app = MaterialApp(
    theme: LumaTheme.light,
    localizationsDelegates: L.localizationsDelegates,
    supportedLocales: L.supportedLocales,
    home: Scaffold(body: home),
  );
  return repository == null
      ? app
      : MinecraftLauncherScope(repository: repository, child: app);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('a linked instance', () {
    late Directory temp;
    late Directory profile;
    late MinecraftLauncherDatabase db;
    late MinecraftLauncherRepository repository;
    late PathProviderPlatform previousPaths;

    setUp(() async {
      StorageGuard.instance = StorageGuardService();
      FlutterSecureStorage.setMockInitialValues({});
      temp = await Directory.systemTemp.createTemp('luma-mc-linked-');
      final support = Directory('${temp.path}${sep}support')..createSync();
      previousPaths = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _SupportPaths(support.path);
      db = MinecraftLauncherDatabase(NativeDatabase.memory());
      repository = MinecraftLauncherRepository(
        db,
        secretStore: SecureSecretStore(
          storageDir: Directory('${temp.path}${sep}secrets')..createSync(),
        ),
      );
      profile = Directory('${temp.path}${sep}profiles${sep}H4 Smp');
      await _write(profile, 'mods/sodium.jar', 'sodium');
      await _write(profile, 'mods/old.jar.disabled', 'old');
      await _write(profile, 'saves/World/level.dat', 'world');
      await _write(profile, 'logs/latest.log', 'their log');
      await _write(profile, 'natives/keep.dll', 'theirs');
      await _write(profile, 'options.txt', 'fov:90');
      await _write(temp, 'cover.png', 'icon');
    });

    tearDown(() async {
      await db.close();
      PathProviderPlatform.instance = previousPaths;
      StorageGuard.instance.dispose();
      await temp.delete(recursive: true);
    });

    Future<McInstance> import(
      ImportMode mode, {
      Directory? disabledMods,
    }) async {
      final id = await ExternalInstanceImporter.importInstance(
        repository: repository,
        source: ExternalInstance(
          launcher: ExternalLauncher.modrinth,
          name: 'H4 Smp',
          mcVersion: '26.3',
          loader: 'fabric',
          loaderVersion: '0.20.1',
          gameDir: Directory('${profile.path}$sep'),
          iconFile: File('${temp.path}${sep}cover.png'),
          extraDisabledDir: disabledMods,
        ),
        mode: mode,
        identifyOnModrinth: false,
      );
      return (await repository.watchInstance(id).first)!;
    }

    Future<McInstance> link() => import(ImportMode.link);

    test('plays from the original folder and copies nothing', () async {
      final before = _snapshot(profile);
      final instance = await link();

      expect(instance.linkedDir, profile.path);
      expect((await McPaths.instanceDir(instance.id)).path, profile.path);
      expect(
        (await McPaths.instanceSubDir(instance.id, 'saves')).path,
        '${profile.path}${sep}saves',
      );
      final own = await McPaths.ownDir(instance.id);
      expect(_snapshot(own).keys, ['icon.png']);
      expect(instance.iconPath, startsWith(own.path));
      expect(_snapshot(profile), before);

      final content = {
        for (final c in await repository.installedContent(instance.id))
          c.fileName: c.enabled,
      };
      expect(content, {'sodium.jar': true, 'old.jar': false});
    });

    test('is found again after a restart', () async {
      final instance = await link();
      McPaths.setLinkedFolder(instance.id, null);
      await repository.watchInstances().first;
      expect((await McPaths.instanceDir(instance.id)).path, profile.path);
    });

    test('keeps luma\'s natives and clean-ups out of that folder', () async {
      final before = _snapshot(profile);
      final instance = await link();
      await NativeLibraryExtractor.extractAll(instance.id, const []);
      await _write(await McPaths.ownDir(instance.id), 'logs/1.log', 'ours');

      await LauncherStorage.clearLogs({instance.id});
      expect(
        Directory(
          '${(await McPaths.ownDir(instance.id)).path}${sep}logs',
        ).existsSync(),
        isFalse,
      );
      await repository.deleteInstance(instance.id);
      await LauncherStorage.deleteInstanceFiles(instance.id);
      expect(_snapshot(profile), before);
    });

    test('follows what the other launcher changes', () async {
      final instance = await link();
      await File('${profile.path}${sep}mods${sep}sodium.jar').delete();
      await _write(profile, 'mods/sodium-2.jar', 'newer');
      await File(
        '${profile.path}${sep}mods${sep}old.jar.disabled',
      ).rename('${profile.path}${sep}mods${sep}old.jar');

      await ContentFolder.pickUpNewFiles(
        repository: repository,
        instance: instance,
      );
      final content = {
        for (final c in await repository.installedContent(instance.id))
          c.fileName: c.enabled,
      };
      expect(content, {'sodium-2.jar': true, 'old.jar': true});
    });

    test('a mod the other launcher updates keeps its category', () async {
      final instance = await link();
      Future<void> put(String name) => File(
        '${profile.path}${sep}mods${sep}$name',
      ).writeAsBytes(
        ZipEncoder().encodeBytes(
          Archive()
            ..addFile(ArchiveFile.string('fabric.mod.json', '{"name":"Iris"}')),
        ),
      );
      Future<McInstalledMod> look() async {
        await ContentFolder.pickUpNewFiles(
          repository: repository,
          instance: instance,
        );
        return (await repository.installedContent(
          instance.id,
        )).singleWhere((c) => c.projectName == 'Iris');
      }

      await put('iris-1.jar');
      await repository.setContentCategory([(await look()).id], 'Visuals');
      await File('${profile.path}${sep}mods${sep}iris-1.jar').delete();
      await put('iris-2.jar');
      final updated = await look();
      expect(updated.fileName, 'iris-2.jar');
      expect(updated.category, 'Visuals');
    });

    test('a folder that is gone is reported, not created again', () async {
      final instance = await link();
      await profile.delete(recursive: true);

      await expectLater(
        McPaths.instanceSubDir(instance.id, 'mods'),
        throwsA(isA<LinkedFolderMissingException>()),
      );
      await expectLater(
        ContentFolder.pickUpNewFiles(
          repository: repository,
          instance: instance,
        ),
        throwsA(isA<LinkedFolderMissingException>()),
      );
      expect(profile.existsSync(), isFalse);
      expect(await repository.installedContent(instance.id), hasLength(2));
    });

    test('a duplicate is an ordinary copy', () async {
      final instance = await link();
      final id = await InstanceDuplicator.duplicate(
        repository: repository,
        source: instance,
        name: 'Copy',
      );
      final copy = (await repository.watchInstance(id).first)!;
      final own = await McPaths.ownDir(id);
      expect(copy.linkedDir, isNull);
      expect((await McPaths.instanceDir(id)).path, own.path);
      expect(copy.iconPath, startsWith(own.path));
      expect(File(copy.iconPath!).existsSync(), isTrue);
      expect(_snapshot(own)['saves/World/level.dat'], 'world');
    });

    test('moving leaves only the other launcher\'s own files behind', () async {
      await _write(profile, 'profile.json', '{}');
      await _write(profile, 'icon.png', 'the pack\'s own');
      await _write(profile, 'disabledmods/off.jar', 'off');
      await _write(profile, 'disabledmods/old.jar', 'another old');
      final instance = await import(
        ImportMode.move,
        disabledMods: Directory('${profile.path}${sep}disabledmods'),
      );

      expect(instance.linkedDir, isNull);
      expect(_snapshot(profile), {
        'profile.json': '{}',
        'logs/latest.log': 'their log',
        'natives/keep.dll': 'theirs',
        'disabledmods/old.jar': 'another old',
      });
      expect(_snapshot(await McPaths.instanceDir(instance.id)), {
        'mods/sodium.jar': 'sodium',
        'mods/old.jar.disabled': 'old',
        'mods/off.jar.disabled': 'off',
        'saves/World/level.dat': 'world',
        'options.txt': 'fov:90',
        'icon.png': 'the pack\'s own',
        'luma-icon.png': 'icon',
      });
      expect(instance.iconPath, endsWith('luma-icon.png'));
    });

    test(
      'a move the game blocks puts everything back',
      () async {
        final before = _snapshot(profile);
        final open = await File(
          '${profile.path}${sep}saves${sep}World${sep}level.dat',
        ).open(mode: FileMode.append);
        try {
          await expectLater(
            import(ImportMode.move),
            throwsA(
              isA<InstanceMoveException>().having(
                (e) => e.restored,
                'restored',
                isTrue,
              ),
            ),
          );
        } finally {
          await open.close();
        }
        expect(_snapshot(profile), before);
        expect(await repository.watchInstances().first, isEmpty);
        expect((await McPaths.instancesRoot()).listSync(), isEmpty);
      },
      skip: Platform.isWindows ? false : 'only Windows locks open files',
    );

    test('across drives the originals go once every copy is there', () async {
      final to = Directory('${temp.path}${sep}other-drive')..createSync();
      final before = _snapshot(profile);
      await InstanceMover.move(
        from: profile,
        to: to,
        skip: const {'logs', 'natives'},
        canRename: false,
      );
      expect({..._snapshot(profile), ..._snapshot(to)}, before);
      expect(_snapshot(profile).keys, ['logs/latest.log', 'natives/keep.dll']);
      expect(Directory('${profile.path}${sep}saves').existsSync(), isFalse);
    });

    test('a copy that fails across drives deletes no original', () async {
      final to = Directory('${temp.path}${sep}other-drive')..createSync();
      // A folder in the way of a file makes that one copy fail.
      Directory(
        '${to.path}${sep}saves${sep}World${sep}level.dat',
      ).createSync(recursive: true);
      final before = _snapshot(profile);
      await expectLater(
        InstanceMover.move(
          from: profile,
          to: to,
          skip: const {},
          canRename: false,
        ),
        throwsA(isA<InstanceMoveException>()),
      );
      expect(_snapshot(profile), before);
    });
  });

  testWidgets('moving asks first', (tester) async {
    await tester.pumpWidget(
      _app(
        ImportInstancesView(
          scan: () async => [
            ExternalInstance(
              launcher: ExternalLauncher.modrinth,
              name: 'H4 Smp',
              mcVersion: '26.3',
              loader: 'fabric',
              gameDir: Directory('pack'),
            ),
          ],
        ),
        repository: _FakeRepository(const []),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move into luma'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('H4 Smp'));
    await tester.pump();
    await tester.tap(find.text('Import 1 instance'));
    await tester.pumpAndSettle();
    expect(find.text('Move 1 instance into luma?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Import 1 instance'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('a folder that is already linked can only be copied', (
    tester,
  ) async {
    final folder = Directory('linked-pack');
    await tester.pumpWidget(
      _app(
        ImportInstancesView(
          scan: () async => [
            ExternalInstance(
              launcher: ExternalLauncher.modrinth,
              name: 'H4 Smp',
              mcVersion: '26.3',
              loader: 'fabric',
              gameDir: folder,
            ),
            ExternalInstance(
              launcher: ExternalLauncher.modrinth,
              name: 'Other',
              mcVersion: '26.3',
              loader: 'fabric',
              gameDir: Directory('other-pack'),
            ),
          ],
        ),
        repository: _FakeRepository([
          _instance(linkedDir: McPaths.normalizeFolder(folder)),
        ]),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('H4 Smp'));
    await tester.tap(find.text('Other'));
    await tester.pump();
    expect(find.text('Import 2 instances'), findsOneWidget);

    await tester.tap(find.text('Play from the original folder'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Nothing is copied'), findsOneWidget);
    expect(find.textContaining('Already linked'), findsOneWidget);
    expect(find.text('Import 1 instance'), findsOneWidget);
    await tester.tap(find.text('H4 Smp'));
    await tester.pump();
    expect(find.text('Import 1 instance'), findsOneWidget);
  });

  testWidgets('the instance page says when the original folder is gone', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const InstanceDetailPage(instanceId: 'a'),
        repository: _FakeRepository([_instance(linkedDir: r'C:\gone\H4 Smp')]),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Linked'), findsOneWidget);
    expect(find.text('Original folder not found'), findsOneWidget);
  });

  testWidgets('deleting only offers to erase files luma owns', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    final repository = _FakeRepository(const []);

    confirmDeleteInstance(
      context,
      repository,
      _instance(linkedDir: r'C:\Modrinth\H4 Smp'),
    ).ignore();
    await tester.pumpAndSettle();
    expect(find.byType(CheckboxListTile), findsNothing);
    expect(find.textContaining(r'stay in C:\Modrinth\H4 Smp'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    confirmDeleteInstance(context, repository, _instance()).ignore();
    await tester.pumpAndSettle();
    expect(find.byType(CheckboxListTile), findsOneWidget);
  });
}
