import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/data/minecraft_launcher_database.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/external_instance_import.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_repository.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/import_instances_view.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/security/secure_secret_store.dart';
import 'package:luma/storage/storage_guard.dart';
import 'package:luma/theme/luma_theme.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

class _SupportPaths extends PathProviderPlatform {
  _SupportPaths(this.path);
  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}

String _p(Directory base, String relative) =>
    '${base.path}${Platform.pathSeparator}${relative.replaceAll('/', Platform.pathSeparator)}';

Future<File> _write(Directory base, String relative, Object content) async {
  final file = File(_p(base, relative));
  await file.parent.create(recursive: true);
  if (content is List<int>) {
    await file.writeAsBytes(content);
  } else {
    await file.writeAsString(content is String ? content : jsonEncode(content));
  }
  return file;
}

Map<String, dynamic> _atLauncherJson({String mc = '1.20.1', String loaderType = 'Fabric', String loaderVersion = '0.15.11'}) => {
      'id': mc,
      'type': 'release',
      'launcher': {
        'name': 'Cozy Pack',
        'loaderVersion': {'type': loaderType, 'version': loaderVersion},
        'mods': [
          {
            'name': 'Sodium',
            'file': 'sodium.jar',
            'type': 'mods',
            'path': 'mods',
            'modrinthProject': {'id': 'AANobbMI', 'title': 'Sodium', 'icon_url': 'https://cdn/sodium.png'},
            'modrinthVersion': {'id': 'ver123'},
          },
          {
            'name': 'JEI',
            'file': 'jei.jar',
            'type': 'mods',
            'curseForgeProjectId': 238222,
            'curseForgeFileId': 5000001,
          },
        ],
      },
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('loader normalisation', () {
    test('maps every launcher spelling onto luma ids', () {
      expect(normalizeLoader('Fabric'), 'fabric');
      expect(normalizeLoader('NeoForge'), 'neoforge');
      expect(normalizeLoader('neoforged'), 'neoforge');
      expect(normalizeLoader('MinecraftForge'), 'forge');
      expect(normalizeLoader('quilt'), 'quilt');
      expect(normalizeLoader('vanilla'), 'vanilla');
      expect(normalizeLoader('liteloader'), isNull);
    });

    test('strips the Minecraft version some launchers wrap around a loader version', () {
      expect(normalizeLoaderVersion('forge', '1.20.1-47.2.0', '1.20.1'), '47.2.0');
      expect(normalizeLoaderVersion('fabric', '0.15.11-1.20.1', '1.20.1'), '0.15.11');
      expect(normalizeLoaderVersion('fabric', '0.15.11', '1.20.1'), '0.15.11');
      expect(normalizeLoaderVersion('vanilla', '1.0', '1.20.1'), isNull);
    });
  });

  group('parsers', () {
    final dir = Directory('instance');

    test('ATLauncher instance.json gives the version, loader and catalogue ids', () {
      final instance = parseAtLauncherInstance(_atLauncherJson(), dir)!;
      expect(instance.launcher, ExternalLauncher.atLauncher);
      expect(instance.name, 'Cozy Pack');
      expect(instance.mcVersion, '1.20.1');
      expect(instance.loader, 'fabric');
      expect(instance.loaderVersion, '0.15.11');
      expect(instance.hints['mods/sodium.jar']!.projectId, 'AANobbMI');
      expect(instance.hints['mods/sodium.jar']!.versionId, 'ver123');
      expect(instance.hints['mods/jei.jar']!.projectId, 'cf:238222');
      expect(instance.hints['mods/jei.jar']!.versionId, 'cf:5000001');
    });

    test('ATLauncher Forge versions lose their Minecraft prefix', () {
      final instance = parseAtLauncherInstance(
        _atLauncherJson(loaderType: 'Forge', loaderVersion: '1.20.1-47.2.0'),
        dir,
      )!;
      expect(instance.loader, 'forge');
      expect(instance.loaderVersion, '47.2.0');
    });

    test('Prism / MultiMC components and instance.cfg', () {
      final instance = parseMmcInstance(
        pack: {
          'components': [
            {'uid': 'org.lwjgl3', 'version': '3.3.1'},
            {'uid': 'net.minecraft', 'version': '1.21.1'},
            {'uid': 'net.neoforged', 'version': '21.1.77'},
          ],
        },
        instanceCfg: '[General]\nname=Neo World\niconKey=default\n',
        dir: dir,
        launcher: ExternalLauncher.prism,
      )!;
      expect(instance.name, 'Neo World');
      expect(instance.mcVersion, '1.21.1');
      expect(instance.loader, 'neoforge');
      expect(instance.loaderVersion, '21.1.77');
      expect(instance.gameDir.path, endsWith('.minecraft'));
    });

    test('CurseForge minecraftinstance.json', () {
      final fabric = parseCurseForgeInstance({
        'name': 'CF Fabric',
        'gameVersion': '1.20.1',
        'baseModLoader': {'name': 'fabric-0.15.11-1.20.1', 'minecraftVersion': '1.20.1'},
        'installedAddons': [
          {
            'addonID': 306612,
            'name': 'Fabric API',
            'installedFile': {'id': 4787692, 'fileName': 'fabric-api.jar'},
          },
        ],
      }, dir)!;
      expect(fabric.loader, 'fabric');
      expect(fabric.loaderVersion, '0.15.11');
      expect(fabric.hints['mods/fabric-api.jar']!.projectId, 'cf:306612');

      final forge = parseCurseForgeInstance({
        'name': 'CF Forge',
        'gameVersion': '1.20.1',
        'baseModLoader': {'name': 'forge-47.2.0'},
      }, dir)!;
      expect(forge.loader, 'forge');
      expect(forge.loaderVersion, '47.2.0');
    });

    test('instances without a Minecraft version are skipped', () {
      expect(parseAtLauncherInstance({'launcher': {'name': 'x'}}, dir), isNull);
      expect(parseMmcInstance(pack: {'components': []}, instanceCfg: '', dir: dir, launcher: ExternalLauncher.prism), isNull);
      expect(parseCurseForgeInstance({'name': 'x'}, dir), isNull);
    });
  });

  group('scanning folders', () {
    late Directory temp;
    setUp(() async => temp = await Directory.systemTemp.createTemp('luma-ext-scan-'));
    tearDown(() => temp.delete(recursive: true));

    test('finds ATLauncher instances from its data folder', () async {
      await _write(temp, 'ATLauncher/instances/Cozy/instance.json', _atLauncherJson());
      await Directory(_p(temp, 'ATLauncher/instances/Broken')).create(recursive: true);
      final found = await ExternalInstanceScanner.scanFolder(Directory(_p(temp, 'ATLauncher')));
      expect(found.map((i) => i.name), ['Cozy Pack']);
    });

    test('follows a relocated Prism instance folder', () async {
      await _write(temp, 'Prism/prismlauncher.cfg', 'InstanceDir=elsewhere\n');
      await _write(temp, 'Prism/elsewhere/Pack/mmc-pack.json', {
        'components': [
          {'uid': 'net.minecraft', 'version': '1.19.2'},
        ],
      });
      await _write(temp, 'Prism/elsewhere/Pack/instance.cfg', 'name=Relocated\n');
      final found = await ExternalInstanceScanner.scanFolder(Directory(_p(temp, 'Prism')));
      expect(found.single.name, 'Relocated');
      expect(found.single.loader, 'vanilla');
    });

    test('reads the Modrinth App database read-only', () async {
      final root = Directory(_p(temp, 'ModrinthApp'));
      await Directory(_p(root, 'profiles/My Pack/mods')).create(recursive: true);
      final db = sqlite.sqlite3.open(_p(root, 'app.db'));
      db.execute('CREATE TABLE instances (id TEXT, path TEXT, applied_content_set_id TEXT, name TEXT, icon_path TEXT)');
      db.execute('CREATE TABLE instance_content_sets (id TEXT, game_version TEXT, loader TEXT, loader_version TEXT)');
      db.execute("INSERT INTO instances VALUES ('a', 'My Pack', 's1', 'My Pack Name', NULL)");
      db.execute("INSERT INTO instances VALUES ('b', 'Gone', 's2', 'Deleted folder', NULL)");
      db.execute("INSERT INTO instance_content_sets VALUES ('s1', '26.2', 'fabric', '0.19.3')");
      db.execute("INSERT INTO instance_content_sets VALUES ('s2', '26.2', 'fabric', '0.19.3')");
      db.close();

      final found = await ExternalInstanceScanner.scanFolder(root);
      expect(found, hasLength(1));
      expect(found.single.launcher, ExternalLauncher.modrinth);
      expect(found.single.name, 'My Pack Name');
      expect(found.single.mcVersion, '26.2');
      expect(found.single.loaderVersion, '0.19.3');
    });

    test('reads the older Modrinth App profiles table', () async {
      final root = Directory(_p(temp, 'theseus'));
      await Directory(_p(root, 'profiles/Old')).create(recursive: true);
      final db = sqlite.sqlite3.open(_p(root, 'app.db'));
      db.execute('CREATE TABLE profiles (path TEXT, name TEXT, icon_path TEXT, game_version TEXT, mod_loader TEXT, mod_loader_version TEXT)');
      db.execute("INSERT INTO profiles VALUES ('Old', 'Old Profile', NULL, '1.20.4', 'quilt', '0.25.0')");
      db.close();

      final found = await ExternalInstanceScanner.scanFolder(root);
      expect(found.single.loader, 'quilt');
      expect(found.single.mcVersion, '1.20.4');
    });

    test('a picked instance folder is recognised on its own', () async {
      await _write(temp, 'Single/minecraftinstance.json', {'name': 'Solo', 'gameVersion': '1.18.2'});
      final found = await ExternalInstanceScanner.scanFolder(Directory(_p(temp, 'Single')));
      expect(found.single.launcher, ExternalLauncher.curseForge);
    });
  });

  group('importing', () {
    late Directory temp;
    late Directory support;
    late MinecraftLauncherRepository repository;
    late PathProviderPlatform previousPaths;

    setUp(() async {
      StorageGuard.instance = StorageGuardService();
      FlutterSecureStorage.setMockInitialValues({});
      temp = await Directory.systemTemp.createTemp('luma-ext-import-');
      support = Directory(_p(temp, 'support'))..createSync();
      previousPaths = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _SupportPaths(support.path);
      final db = MinecraftLauncherDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      repository = MinecraftLauncherRepository(
        db,
        secretStore: SecureSecretStore(storageDir: Directory(_p(temp, 'secrets'))..createSync()),
      );
    });

    tearDown(() async {
      PathProviderPlatform.instance = previousPaths;
      StorageGuard.instance.dispose();
      await temp.delete(recursive: true);
    });

    test('copies the game folder, keeps disabled mods disabled and records content', () async {
      final src = Directory(_p(temp, 'ATLauncher/instances/Cozy'));
      await _write(src, 'instance.json', _atLauncherJson());
      await _write(src, 'instance.png', [137, 80, 78, 71]);
      final sodium = await _write(src, 'mods/sodium.jar', [1, 2, 3]);
      await _write(src, 'mods/jei.jar', [4, 5, 6]);
      await _write(src, 'disabledmods/old.jar', [7, 8, 9]);
      await _write(src, 'resourcepacks/faithful.zip', [10]);
      await _write(src, 'saves/World/level.dat', [11]);
      await _write(src, 'options.txt', 'fov:90');
      await _write(src, 'logs/latest.log', 'noise');

      final source = (await ExternalInstanceScanner.scanFolder(src)).single;
      final id = await ExternalInstanceImporter.importInstance(
        repository: repository,
        source: source,
        identifyOnModrinth: false,
      );

      final instance = (await repository.watchInstance(id).first)!;
      expect(instance.name, 'Cozy Pack');
      expect(instance.versionId, '1.20.1');
      expect(instance.loader, 'fabric');
      expect(instance.loaderVersion, '0.15.11');
      expect(instance.iconPath, isNotNull);

      final dest = Directory(_p(support, 'minecraft/instances/$id'));
      expect(File(_p(dest, 'saves/World/level.dat')).existsSync(), isTrue);
      expect(File(_p(dest, 'options.txt')).readAsStringSync(), 'fov:90');
      expect(File(_p(dest, 'mods/old.jar.disabled')).existsSync(), isTrue);
      expect(File(_p(dest, 'logs/latest.log')).existsSync(), isFalse);
      expect(File(_p(dest, 'instance.json')).existsSync(), isFalse);

      final content = await repository.watchInstalledContent(id).first;
      final byName = {for (final c in content) c.fileName: c};
      expect(byName.keys, containsAll(['sodium.jar', 'jei.jar', 'old.jar', 'faithful.zip']));
      expect(byName['sodium.jar']!.projectId, 'AANobbMI');
      expect(byName['sodium.jar']!.projectName, 'Sodium');
      expect(byName['sodium.jar']!.sha1, sha1.convert(await sodium.readAsBytes()).toString());
      expect(byName['jei.jar']!.projectId, 'cf:238222');
      expect(byName['old.jar']!.enabled, isFalse);
      expect(byName['faithful.zip']!.kind, 'resourcepack');

      expect(File(_p(src, 'disabledmods/old.jar')).existsSync(), isTrue, reason: 'the source is never moved');
    });
  });

  testWidgets('import view lists found instances by launcher and counts the picks', (tester) async {
    final instances = [
      ExternalInstance(
        launcher: ExternalLauncher.modrinth,
        name: 'Fabulously Optimized',
        mcVersion: '26.3',
        loader: 'fabric',
        loaderVersion: '0.19.5',
        gameDir: Directory('a'),
      ),
      ExternalInstance(
        launcher: ExternalLauncher.atLauncher,
        name: 'Blackhole Menu',
        mcVersion: '26.1.2',
        loader: 'vanilla',
        gameDir: Directory('b'),
      ),
    ];
    await tester.pumpWidget(MaterialApp(
      theme: LumaTheme.light,
      localizationsDelegates: L.localizationsDelegates,
      supportedLocales: L.supportedLocales,
      home: Scaffold(body: ImportInstancesView(scan: () async => instances)),
    ));
    await tester.pumpAndSettle();

    expect(find.text('ATLauncher'), findsOneWidget);
    expect(find.text('Modrinth App'), findsOneWidget);
    expect(find.text('26.3 · Fabric 0.19.5'), findsOneWidget);
    expect(find.text('Import 0 instances'), findsOneWidget);

    await tester.tap(find.text('Blackhole Menu'));
    await tester.pump();
    expect(find.text('Import 1 instance'), findsOneWidget);
  });
}
