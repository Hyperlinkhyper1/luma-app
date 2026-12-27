import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/data/minecraft_launcher_database.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/launcher_prefs.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/mc_paths.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/shared_game_settings.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_repository.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_scope.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/instance_settings_section.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/settings_tab.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/security/secure_secret_store.dart';
import 'package:luma/storage/storage_guard.dart';
import 'package:luma/theme/luma_theme.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _SupportPaths extends PathProviderPlatform {
  _SupportPaths(this.path);
  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final sep = Platform.pathSeparator;

  group('LauncherPrefs shared settings', () {
    test('round-trips shared settings fields and computes per-instance flags', () {
      const prefs = LauncherPrefs(
        shareKeybinds: true,
        shareGameSettings: true,
        sharedSettingsOff: {'pack-1'},
      );
      final back = LauncherPrefs.fromJson(
        jsonDecode(jsonEncode(prefs.toJson())) as Map<String, dynamic>,
      );
      expect(back.shareKeybinds, isTrue);
      expect(back.shareGameSettings, isTrue);
      expect(back.sharedSettingsOff, {'pack-1'});
      expect(back.hasSharedSettings, isTrue);
      expect(back.usesSharedSettings('pack-2'), isTrue);
      expect(back.usesSharedKeybinds('pack-2'), isTrue);
      expect(back.usesSharedGameSettings('pack-2'), isTrue);
      expect(back.usesSharedSettings('pack-1'), isFalse);
      expect(back.usesSharedKeybinds('pack-1'), isFalse);
      expect(back.usesSharedGameSettings('pack-1'), isFalse);

      final defaults = LauncherPrefs.fromJson(const {});
      expect(defaults.hasSharedSettings, isFalse);
      expect(defaults.usesSharedSettings('any'), isFalse);
    });
  });

  group('SharedGameSettings options.txt merge logic', () {
    test('parses and formats options with colons in values', () {
      const raw =
          'version:4189\n'
          'fov:90\n'
          'lastServer:play.example.com:25565\n'
          'resourcePacks:["vanilla","file/my:pack.zip"]\n'
          'key_key.sprint:key.keyboard.r\n'
          '\n'
          'malformed_line_without_colon\n';
      final parsed = SharedGameSettings.parseOptions(raw);
      expect(parsed['version'], '4189');
      expect(parsed['fov'], '90');
      expect(parsed['lastServer'], 'play.example.com:25565');
      expect(parsed['resourcePacks'], '["vanilla","file/my:pack.zip"]');
      expect(parsed['key_key.sprint'], 'key.keyboard.r');
      expect(parsed.containsKey('malformed_line_without_colon'), isFalse);

      final formatted = SharedGameSettings.formatOptions(parsed);
      expect(SharedGameSettings.parseOptions(formatted), parsed);
    });

    test('mergeIntoInstance respects keybinds vs general vs per-instance keys', () {
      final instance = {
        'version': '3955',
        'fov': '70',
        'renderDistance': '12',
        'resourcePacks': '["vanilla","file/local.zip"]',
        'incompatibleResourcePacks': '["file/old.zip"]',
        'lastServer': 'local.server:25565',
        'key_key.sprint': 'key.keyboard.left.control',
      };
      final shared = {
        'version': '4189',
        'fov': '95',
        'renderDistance': '16',
        'resourcePacks': '["vanilla","file/other.zip"]',
        'incompatibleResourcePacks': '[]',
        'lastServer': 'other.server:25565',
        'key_key.sprint': 'key.keyboard.r',
        'key_key.luma_client.zoom': 'key.keyboard.v',
      };

      final keysOnly = SharedGameSettings.mergeIntoInstance(
        instanceOptions: instance,
        sharedOptions: shared,
        includeKeybinds: true,
        includeGeneral: false,
      );
      expect(keysOnly['version'], '3955');
      expect(keysOnly['fov'], '70');
      expect(keysOnly['renderDistance'], '12');
      expect(keysOnly['resourcePacks'], '["vanilla","file/local.zip"]');
      expect(keysOnly['lastServer'], 'local.server:25565');
      expect(keysOnly['key_key.sprint'], 'key.keyboard.r');
      expect(keysOnly['key_key.luma_client.zoom'], 'key.keyboard.v');

      final generalOnly = SharedGameSettings.mergeIntoInstance(
        instanceOptions: instance,
        sharedOptions: shared,
        includeKeybinds: false,
        includeGeneral: true,
      );
      expect(generalOnly['version'], '3955');
      expect(generalOnly['fov'], '95');
      expect(generalOnly['renderDistance'], '16');
      expect(generalOnly['resourcePacks'], '["vanilla","file/local.zip"]');
      expect(generalOnly['incompatibleResourcePacks'], '["file/old.zip"]');
      expect(generalOnly['lastServer'], 'local.server:25565');
      expect(generalOnly['key_key.sprint'], 'key.keyboard.left.control');
      expect(generalOnly.containsKey('key_key.luma_client.zoom'), isFalse);
    });

    test('mergeIntoInstance seeds version on a brand-new options.txt', () {
      final merged = SharedGameSettings.mergeIntoInstance(
        instanceOptions: const {},
        sharedOptions: const {
          'version': '4189',
          'fov': '90',
          'key_key.sprint': 'key.keyboard.r',
        },
        includeKeybinds: true,
        includeGeneral: true,
      );
      expect(merged.keys.first, 'version');
      expect(merged['version'], '4189');
      expect(merged['fov'], '90');
      expect(merged['key_key.sprint'], 'key.keyboard.r');
    });

    test('mergeIntoShared keeps mod keybinds and merges concurrent sessions', () {
      final shared0 = {
        'version': '4189',
        'fov': '90',
        'mouseSensitivity': '0.5',
        'key_key.sprint': 'key.keyboard.r',
        'key_key.jei.toggleOverlay': 'key.keyboard.o',
      };

      // Two instances both start from shared0.
      final beforeA = Map<String, String>.of(shared0);
      final beforeB = Map<String, String>.of(shared0);

      // Instance A (Vanilla, no JEI) changes fov and drops the unknown JEI key.
      final afterA = {
        'version': '4189',
        'fov': '100',
        'mouseSensitivity': '0.5',
        'key_key.sprint': 'key.keyboard.r',
      };
      final shared1 = SharedGameSettings.mergeIntoShared(
        sharedOptions: shared0,
        afterOptions: afterA,
        beforeOptions: beforeA,
        includeKeybinds: true,
        includeGeneral: true,
      );
      expect(shared1['fov'], '100');
      expect(shared1['key_key.jei.toggleOverlay'], 'key.keyboard.o');

      // Instance B changes mouseSensitivity and unbinds sprint while A's fov stays.
      final afterB = {
        'version': '4189',
        'fov': '90',
        'mouseSensitivity': '0.75',
        'key_key.sprint': 'key.keyboard.unknown',
        'key_key.create.rotate': 'key.keyboard.g',
      };
      final shared2 = SharedGameSettings.mergeIntoShared(
        sharedOptions: shared1,
        afterOptions: afterB,
        beforeOptions: beforeB,
        includeKeybinds: true,
        includeGeneral: true,
      );
      expect(shared2['fov'], '100');
      expect(shared2['mouseSensitivity'], '0.75');
      expect(shared2['key_key.sprint'], 'key.keyboard.unknown');
      expect(shared2['key_key.jei.toggleOverlay'], 'key.keyboard.o');
      expect(shared2['key_key.create.rotate'], 'key.keyboard.g');
    });
  });

  group('SharedGameSettings filesystem lifecycle', () {
    late Directory temp;
    late Directory root;
    late PathProviderPlatform previousPaths;
    late MinecraftLauncherDatabase db;
    late MinecraftLauncherRepository repository;

    setUp(() async {
      StorageGuard.instance = StorageGuardService();
      FlutterSecureStorage.setMockInitialValues({});
      temp = await Directory.systemTemp.createTemp('luma-mc-shared-');
      root = Directory('${temp.path}${sep}minecraft')..createSync();
      previousPaths = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _SupportPaths(temp.path);
      db = MinecraftLauncherDatabase(NativeDatabase.memory());
      repository = MinecraftLauncherRepository(
        db,
        secretStore: SecureSecretStore(
          storageDir: Directory('${temp.path}${sep}secrets')..createSync(),
        ),
      );
    });

    tearDown(() async {
      await db.close();
      PathProviderPlatform.instance = previousPaths;
      StorageGuard.instance.dispose();
      await temp.delete(recursive: true);
    });

    test('syncs options.txt and luma-client.json across launches and exits', () async {
      final dirA = Directory('${root.path}${sep}instances${sep}inst-a')
        ..createSync(recursive: true);
      final dirB = Directory('${root.path}${sep}instances${sep}inst-b')
        ..createSync(recursive: true);
      final dirOptOut = Directory('${root.path}${sep}instances${sep}inst-c')
        ..createSync(recursive: true);

      const prefs = LauncherPrefs(
        shareKeybinds: true,
        shareGameSettings: true,
        sharedSettingsOff: {'inst-c'},
      );

      // Instance A launches with empty shared store, then player edits settings.
      final snapA = await SharedGameSettings.prepareForLaunch(
        instanceId: 'inst-a',
        instanceDir: dirA,
        prefs: prefs,
        includeLumaClient: true,
        root: root,
      );
      await File('${dirA.path}${sep}options.txt').writeAsString(
        'version:4189\n'
        'fov:95\n'
        'autoJump:false\n'
        'resourcePacks:["vanilla","file/a-only.zip"]\n'
        'key_key.sprint:key.keyboard.r\n'
        'key_key.luma_client.zoom:key.keyboard.v\n',
      );
      final clientConfigA = File(
        '${dirA.path}${sep}config${sep}luma-client.json',
      );
      await clientConfigA.parent.create(recursive: true);
      await clientConfigA.writeAsString(
        jsonEncode({
          'zoomStrength': 6.0,
          'hudSize': 1.2,
          'serversJoined': {'a.example.com': 12345},
          'takeBackOutfit': true,
        }),
      );

      await SharedGameSettings.captureAfterExit(
        instanceId: 'inst-a',
        instanceDir: dirA,
        prefs: prefs,
        snapshot: snapA,
        root: root,
      );

      final summary = await SharedGameSettings.summary(root: root);
      expect(summary.keybindCount, 2);
      expect(summary.generalSettingCount, 2);
      expect(summary.hasLumaClientSettings, isTrue);

      // Instance B starts with its own resourcePacks and serversJoined.
      await File('${dirB.path}${sep}options.txt').writeAsString(
        'version:3955\n'
        'fov:70\n'
        'resourcePacks:["vanilla","file/b-only.zip"]\n'
        'key_key.sprint:key.keyboard.left.control\n',
      );
      final clientConfigB = File(
        '${dirB.path}${sep}config${sep}luma-client.json',
      );
      await clientConfigB.parent.create(recursive: true);
      await clientConfigB.writeAsString(
        jsonEncode({
          'zoomStrength': 4.0,
          'serversJoined': {'b.example.com': 99999},
        }),
      );

      await SharedGameSettings.prepareForLaunch(
        instanceId: 'inst-b',
        instanceDir: dirB,
        prefs: prefs,
        includeLumaClient: true,
        root: root,
      );

      final optionsB = SharedGameSettings.parseOptions(
        await File('${dirB.path}${sep}options.txt').readAsString(),
      );
      expect(optionsB['version'], '3955');
      expect(optionsB['fov'], '95');
      expect(optionsB['autoJump'], 'false');
      expect(optionsB['resourcePacks'], '["vanilla","file/b-only.zip"]');
      expect(optionsB['key_key.sprint'], 'key.keyboard.r');
      expect(optionsB['key_key.luma_client.zoom'], 'key.keyboard.v');

      final configB =
          jsonDecode(await clientConfigB.readAsString())
              as Map<String, dynamic>;
      expect(configB['zoomStrength'], 6.0);
      expect(configB['hudSize'], 1.2);
      expect(configB['serversJoined'], {'b.example.com': 99999});
      expect(configB.containsKey('takeBackOutfit'), isFalse);

      // Opted-out instance C is left untouched.
      await File('${dirOptOut.path}${sep}options.txt').writeAsString(
        'version:4189\nfov:65\nkey_key.sprint:key.keyboard.x\n',
      );
      await SharedGameSettings.prepareForLaunch(
        instanceId: 'inst-c',
        instanceDir: dirOptOut,
        prefs: prefs,
        includeLumaClient: false,
        root: root,
      );
      final optionsC = SharedGameSettings.parseOptions(
        await File('${dirOptOut.path}${sep}options.txt').readAsString(),
      );
      expect(optionsC['fov'], '65');
      expect(optionsC['key_key.sprint'], 'key.keyboard.x');
      expect(
        File('${dirOptOut.path}${sep}config${sep}luma-client.json').existsSync(),
        isFalse,
      );
    });

    test('copyFromInstance, applyToAllInstances, and clear work end to end', () async {
      final idA = await repository.createInstance(name: 'Survival', versionId: '26.2');
      final idB = await repository.createInstance(name: 'Creative', versionId: '26.2');
      final idC = await repository.createInstance(name: 'Modpack', versionId: '1.20.1', loader: 'forge');
      final dirA = await McPaths.instanceDir(idA);
      final dirB = await McPaths.instanceDir(idB);
      final dirC = await McPaths.instanceDir(idC);

      await File('${dirA.path}${sep}options.txt').writeAsString(
        'version:4189\nfov:100\nkey_key.forward:key.keyboard.w\nkey_key.sprint:key.keyboard.f\n',
      );
      final clientFileA = File('${dirA.path}${sep}config${sep}luma-client.json');
      await clientFileA.parent.create(recursive: true);
      await clientFileA.writeAsString(jsonEncode({'zoomStrength': 5.5}));

      final copied = await SharedGameSettings.copyFromInstance(
        instanceDir: dirA,
        includeKeybinds: true,
        includeGeneral: true,
        root: root,
      );
      expect(copied.keybindCount, 2);
      expect(copied.generalSettingCount, 1);
      expect(copied.hasLumaClientSettings, isTrue);

      final instances = await repository.watchInstances().first;
      final appliedCount = await SharedGameSettings.applyToAllInstances(
        instances: instances,
        prefs: const LauncherPrefs(
          shareKeybinds: true,
          shareGameSettings: true,
        ),
        skipInstanceIds: {idA},
        root: root,
      );
      expect(appliedCount, 2);

      final optionsB = SharedGameSettings.parseOptions(
        await File('${dirB.path}${sep}options.txt').readAsString(),
      );
      expect(optionsB['fov'], '100');
      expect(optionsB['key_key.sprint'], 'key.keyboard.f');
      // B is compatible with Luma Client (26.2 vanilla), so client config applies.
      expect(
        File('${dirB.path}${sep}config${sep}luma-client.json').existsSync(),
        isTrue,
      );
      // C is Forge 1.20.1 (no Luma Client), so options.txt applies but luma-client.json is not created.
      final optionsC = SharedGameSettings.parseOptions(
        await File('${dirC.path}${sep}options.txt').readAsString(),
      );
      expect(optionsC['fov'], '100');
      expect(
        File('${dirC.path}${sep}config${sep}luma-client.json').existsSync(),
        isFalse,
      );

      await SharedGameSettings.clear(root: root);
      expect((await SharedGameSettings.summary(root: root)).isEmpty, isTrue);
    });
  });

  group('Shared settings UI', () {
    late Directory temp;
    late PathProviderPlatform previousPaths;
    late MinecraftLauncherDatabase db;
    late MinecraftLauncherRepository repository;

    setUp(() async {
      StorageGuard.instance = StorageGuardService();
      FlutterSecureStorage.setMockInitialValues({});
      temp = await Directory.systemTemp.createTemp('luma-mc-shared-ui-');
      previousPaths = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _SupportPaths(temp.path);
      db = MinecraftLauncherDatabase(NativeDatabase.memory());
      repository = MinecraftLauncherRepository(
        db,
        secretStore: SecureSecretStore(
          storageDir: Directory('${temp.path}${sep}secrets')..createSync(),
        ),
      );
      await LauncherPrefsStore.instance.save(const LauncherPrefs());
      await SharedGameSettings.clear();
    });

    tearDown(() async {
      await db.close();
      PathProviderPlatform.instance = previousPaths;
      StorageGuard.instance.dispose();
      await temp.delete(recursive: true);
    });

    testWidgets('SettingsTab toggles shared keybinds/settings and copies from an instance', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1400, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      late Directory dirB;
      await tester.runAsync(() async {
        final idA = await repository.createInstance(
          name: 'Main Survival',
          versionId: '26.2',
        );
        final idB = await repository.createInstance(
          name: 'Creative',
          versionId: '26.2',
        );
        final dirA = await McPaths.instanceDir(idA);
        dirB = await McPaths.instanceDir(idB);
        await File('${dirA.path}${sep}options.txt').writeAsString(
          'version:4189\nfov:92\nkey_key.sprint:key.keyboard.r\n',
        );
      });

      Future<void> settle([int steps = 30]) async {
        for (var i = 0; i < steps; i++) {
          await tester.pump(const Duration(milliseconds: 30));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
        }
      }

      await tester.pumpWidget(
        MaterialApp(
          theme: LumaTheme.dark,
          localizationsDelegates: L.localizationsDelegates,
          supportedLocales: L.supportedLocales,
          home: MinecraftLauncherScope(
            repository: repository,
            child: const Scaffold(body: SettingsTab()),
          ),
        ),
      );
      await settle();

      expect(find.text('Launcher-wide game settings'), findsOneWidget);
      await tester.ensureVisible(find.text('Keybinds'));
      await tester.tap(find.text('Keybinds'));
      await settle();
      await tester.ensureVisible(find.text('General settings'));
      await tester.tap(find.text('General settings'));
      await settle();

      expect(LauncherPrefsStore.instance.value.shareKeybinds, isTrue);
      expect(LauncherPrefsStore.instance.value.shareGameSettings, isTrue);
      expect(find.text('Copy from an instance'), findsOneWidget);

      await tester.ensureVisible(find.text('Copy from an instance'));
      await tester.tap(find.text('Copy from an instance'));
      await settle();
      expect(find.text('Main Survival'), findsOneWidget);

      await tester.tap(find.text('Main Survival'));
      await settle(40);

      expect(find.text('1 keybind · 1 setting saved'), findsOneWidget);
      expect(find.text('Apply to all instances'), findsOneWidget);

      await tester.ensureVisible(find.text('Apply to all instances'));
      await tester.tap(find.text('Apply to all instances'));
      await settle(40);

      final optionsB = await tester.runAsync(() async {
        return SharedGameSettings.parseOptions(
          await File('${dirB.path}${sep}options.txt').readAsString(),
        );
      });
      expect(optionsB!['fov'], '92');
      expect(optionsB['key_key.sprint'], 'key.keyboard.r');

      await tester.pumpWidget(const SizedBox());
      await settle(10);
    });

    testWidgets('InstanceSettingsSection allows opting an instance out', (
      tester,
    ) async {
      late String id;
      late McInstance inst;
      await tester.runAsync(() async {
        id = await repository.createInstance(name: 'Special', versionId: '26.2');
        inst = (await repository.watchInstance(id).first)!;
        await LauncherPrefsStore.instance.save(
          const LauncherPrefs(shareKeybinds: true, shareGameSettings: true),
        );
      });

      Future<void> settle() async {
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 40));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
        }
      }

      await tester.pumpWidget(
        MaterialApp(
          theme: LumaTheme.dark,
          localizationsDelegates: L.localizationsDelegates,
          supportedLocales: L.supportedLocales,
          home: MinecraftLauncherScope(
            repository: repository,
            child: Scaffold(
              body: SingleChildScrollView(
                child: InstanceSettingsSection(
                  instance: inst,
                  repository: repository,
                ),
              ),
            ),
          ),
        ),
      );
      await settle();

      expect(find.text('Launcher-wide game settings'), findsOneWidget);
      expect(
        find.text('Uses the launcher’s shared keybinds and general settings.'),
        findsOneWidget,
      );

      await tester.ensureVisible(find.text('Launcher-wide game settings'));
      await tester.tap(find.text('Launcher-wide game settings'));
      await settle();

      expect(LauncherPrefsStore.instance.value.sharedSettingsOff, contains(id));
      expect(
        find.text('Keeps its own keybinds and in-game settings.'),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox());
      await settle();
    });
  });
}
