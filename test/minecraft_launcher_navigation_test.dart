import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/app/app_shell.dart';
import 'package:luma/app/nav_rail.dart';
import 'package:luma/app/window_title_bar.dart';
import 'package:luma/family/family_repository.dart';
import 'package:luma/family/family_scope.dart';
import 'package:luma/features/plugins/installed/auto_clicker/auto_clicker_repository.dart';
import 'package:luma/features/plugins/installed/auto_clicker/auto_clicker_scope.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/data/minecraft_launcher_database.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_repository.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_scope.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/instance_detail_page.dart';
import 'package:luma/features/plugins/plugin_repository.dart';
import 'package:luma/features/plugins/plugin_scope.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/pet/pet_repository.dart';
import 'package:luma/pet/pet_scope.dart';
import 'package:luma/settings/settings_controller.dart';
import 'package:luma/settings/settings_scope.dart';
import 'package:luma/sync/sync_service.dart';
import 'package:luma/theme/luma_theme.dart';

class _Sync extends ChangeNotifier implements SyncService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Plugins extends Fake implements PluginRepository {
  @override
  Stream<List<InstalledPluginRecord>> watchInstalled() => Stream.value([
    InstalledPluginRecord(
      pluginId: 'minecraft-launcher',
      name: 'Minecraft Launcher',
      icon: 'extension',
      version: '1.0.0',
      installedAt: DateTime(2026),
      downloadCount: 1,
    ),
  ]);
}

class _Minecraft extends Fake implements MinecraftLauncherRepository {
  final instance = McInstance(
    id: 'test-instance',
    name: 'Test modpack',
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
  );

  @override
  Stream<List<McInstance>> watchInstances() => Stream.value([instance]);

  @override
  Stream<McInstance?> watchInstance(String id) => Stream.value(instance);

  @override
  Stream<List<McLaunchHistoryData>> watchSessions() => Stream.value(const []);

  @override
  Stream<List<McAccount>> watchAccounts() => Stream.value(const []);

  @override
  Stream<List<McInstalledMod>> watchInstalledContent(
    String instanceId, {
    String? kind,
  }) => Stream.value(const []);
}

Future<void> _finishTransition(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump();
}

void main() {
  testWidgets(
    'instance details keep the app rail and top bar visible from Library and search',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 850);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final directory = Directory.systemTemp.createTempSync(
        'luma-minecraft-nav',
      );
      const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        pathProvider,
        (_) async => directory.path,
      );
      addTearDown(() {
        messenger.setMockMethodCallHandler(pathProvider, null);
        directory.deleteSync(recursive: true);
      });

      final settings = (await tester.runAsync(() async {
        File(
          '${directory.path}/luma_settings.json',
        ).writeAsStringSync('{"startScreen":"converter"}');
        return SettingsController.load();
      }))!;
      final sync = _Sync();
      final family = FamilyRepository(sync);
      final autoClicker = AutoClickerRepository();
      final pet = PetRepository();
      final minecraft = _Minecraft();
      addTearDown(settings.dispose);
      addTearDown(sync.dispose);
      addTearDown(family.dispose);
      addTearDown(autoClicker.dispose);

      await tester.pumpWidget(
        SettingsScope(
          controller: settings,
          child: PluginScope(
            repository: _Plugins(),
            child: MinecraftLauncherScope(
              repository: minecraft,
              child: AutoClickerScope(
                repository: autoClicker,
                child: FamilyScope(
                  repository: family,
                  child: PetScope(
                    repository: pet,
                    child: MaterialApp(
                      theme: LumaTheme.dark,
                      locale: const Locale('en'),
                      localizationsDelegates: L.localizationsDelegates,
                      supportedLocales: L.supportedLocales,
                      home: const AppShell(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await _finishTransition(tester);

      final launcher = find.byKey(const ValueKey('plugin:minecraft-launcher'));
      final instanceName = find.text(minecraft.instance.name);
      final details = find.byType(InstanceDetailPage);
      final rail = find.byType(NavRail);
      final topBar = find.byType(WindowTitleBar);
      final launcherRail = find.byKey(
        const ValueKey('minecraft-launcher-rail'),
      );
      final launcherBar = find.byKey(
        const ValueKey('minecraft-launcher-top-bar'),
      );

      // The page opens inside the launcher, which itself sits inside luma's
      // shell: app rail, launcher rail, page; title bar, launcher bar, page.
      void expectDetailsInShell() {
        expect(details, findsOneWidget);
        expect(rail, findsOneWidget);
        expect(topBar, findsOneWidget);
        expect(launcherRail, findsOneWidget);
        expect(launcherBar, findsOneWidget);
        expect(tester.getRect(launcherRail).left, tester.getRect(rail).right);
        expect(tester.getRect(launcherBar).top, tester.getRect(topBar).bottom);
        expect(
          tester.getTopLeft(details).dx,
          tester.getRect(launcherRail).right,
        );
        expect(
          tester.getTopLeft(details).dy,
          tester.getRect(launcherBar).bottom,
        );
      }

      await tester.tap(launcher);
      await _finishTransition(tester);
      await tester.tap(instanceName);
      await _finishTransition(tester);
      expectDetailsInShell();

      final converter = find.byKey(const ValueKey('fixed:1'));
      await tester.tap(converter);
      await _finishTransition(tester);
      expect(
        find.descendant(of: details, matching: instanceName).hitTestable(),
        findsNothing,
      );
      await tester.tap(launcher);
      await _finishTransition(tester);
      expectDetailsInShell();

      await tester.tap(find.byTooltip('Back'));
      await _finishTransition(tester);
      expect(details, findsNothing);
      expect(instanceName, findsOneWidget);

      await tester.tap(find.byTooltip('Search'));
      await _finishTransition(tester);
      final search = find.byType(TextField);
      expect(search, findsOneWidget);
      await tester.tap(instanceName);
      await _finishTransition(tester);
      expectDetailsInShell();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(details, findsNothing);
      expect(search, findsOneWidget);
      expect(instanceName, findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    },
    skip: !Platform.isWindows,
  );
}
