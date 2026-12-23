import 'dart:convert';
import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/app/app_shell.dart';
import 'package:luma/app/bottom_nav.dart';
import 'package:luma/app/nav_rail.dart';
import 'package:luma/app/window_title_bar.dart';
import 'package:luma/family/family_repository.dart';
import 'package:luma/family/family_scope.dart';
import 'package:luma/features/plugins/installed/auto_clicker/auto_clicker_repository.dart';
import 'package:luma/features/plugins/installed/auto_clicker/auto_clicker_scope.dart';
import 'package:luma/features/plugins/installed/calculator/calculator_page.dart';
import 'package:luma/features/plugins/plugin_repository.dart';
import 'package:luma/features/plugins/plugin_scope.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/pet/pet_repository.dart';
import 'package:luma/pet/pet_scope.dart';
import 'package:luma/settings/full_screen_plugins_picker.dart';
import 'package:luma/settings/settings_controller.dart';
import 'package:luma/settings/settings_scope.dart';
import 'package:luma/sync/sync_scope.dart';
import 'package:luma/sync/sync_service.dart';
import 'package:luma/theme/luma_theme.dart';

InstalledPluginRecord _plugin(String id, String name) => InstalledPluginRecord(
  pluginId: id,
  name: name,
  icon: 'extension',
  version: '1.0.0',
  installedAt: DateTime(2026),
  downloadCount: 1,
);

class _Plugins extends Fake implements PluginRepository {
  @override
  Stream<List<InstalledPluginRecord>> watchInstalled() => Stream.value([
    _plugin('calculator', 'Calculator'),
    _plugin('not-a-real-plugin', 'Mystery'),
  ]);
}

late Directory _directory;

/// The Assistant's island and some pages animate for as long as they are
/// open, so the shell never settles by itself.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

File get _file => File('${_directory.path}/luma_settings.json');

Future<SettingsController> _load(WidgetTester tester) async {
  final settings = (await tester.runAsync(SettingsController.load))!;
  addTearDown(settings.dispose);
  return settings;
}

Future<SettingsController> _pumpShell(
  WidgetTester tester, {
  Size size = const Size(1200, 850),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  _file.writeAsStringSync('{"startScreen":"converter"}');
  final settings = await _load(tester);
  final sync = SyncService(collections: []);
  final family = FamilyRepository(sync);
  final autoClicker = AutoClickerRepository();
  addTearDown(sync.dispose);
  addTearDown(family.dispose);
  addTearDown(autoClicker.dispose);
  await tester.pumpWidget(
    SettingsScope(
      controller: settings,
      child: PluginScope(
        repository: _Plugins(),
        child: AutoClickerScope(
          repository: autoClicker,
          child: SyncScope(
            service: sync,
            child: FamilyScope(
              repository: family,
              child: PetScope(
                repository: PetRepository(),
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
  await _settle(tester);
  return settings;
}

final _rail = find.byType(NavRail).hitTestable();
final _topBar = find.byType(WindowTitleBar).hitTestable();
final _calculator = find.byKey(const ValueKey('plugin:calculator'));
final _mystery = find.byKey(const ValueKey('plugin:not-a-real-plugin'));
final _handle = find.byKey(const ValueKey('full-screen-handle'));

void _expectBars(bool shown) {
  expect(_rail, shown ? findsOneWidget : findsNothing);
  expect(_topBar, shown ? findsOneWidget : findsNothing);
}

void main() {
  setUp(() {
    _directory = Directory.systemTemp.createTempSync('luma-full-screen');
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => _directory.path,
        );
  });

  tearDown(() {
    try {
      _directory.deleteSync(recursive: true);
    } on FileSystemException {
      // The settings are saved in the background and may still have it open.
    }
  });

  testWidgets('off keeps the bars around a plugin', (tester) async {
    final settings = await _pumpShell(tester);
    expect(settings.fullScreenPlugins, FullScreenPlugins.off);
    await tester.tap(_calculator);
    await _settle(tester);
    expect(find.byType(CalculatorPage), findsOneWidget);
    _expectBars(true);
    expect(_handle, findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  }, skip: !Platform.isWindows);

  testWidgets('on gives every plugin the whole window, and keeps its state', (
    tester,
  ) async {
    final settings = await _pumpShell(tester);
    await tester.tap(_calculator);
    await _settle(tester);
    final page = find.byType(CalculatorPage);
    final state = tester.state(page);

    settings.setFullScreenPlugins(FullScreenPlugins.on);
    await _settle(tester);
    _expectBars(false);
    expect(tester.getRect(page), const Rect.fromLTWH(0, 0, 1200, 850));
    expect(tester.state(page), same(state));

    settings.setFullScreenPlugins(FullScreenPlugins.off);
    await _settle(tester);
    _expectBars(true);
    expect(tester.state(page), same(state));
    await tester.pumpWidget(const SizedBox.shrink());
  }, skip: !Platform.isWindows);

  testWidgets('the edges and the handle bring the bars back', (tester) async {
    final settings = await _pumpShell(tester);
    settings.setFullScreenPlugins(FullScreenPlugins.on);
    await tester.tap(_calculator);
    await _settle(tester);
    _expectBars(false);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: const Offset(600, 400));
    for (final edge in const [Offset(300, 2), Offset(2, 400)]) {
      await mouse.moveTo(edge);
      await tester.pump(const Duration(milliseconds: 50));
      _expectBars(false);
      await tester.pump(const Duration(milliseconds: 200));
      await _settle(tester);
      _expectBars(true);
      await mouse.moveTo(const Offset(600, 400));
      await tester.pump(const Duration(milliseconds: 400));
      await _settle(tester);
      _expectBars(false);
    }

    await tester.tap(_handle);
    await _settle(tester);
    _expectBars(true);
    await tester.tapAt(const Offset(600, 500));
    await _settle(tester);
    _expectBars(false);

    await tester.tap(_handle);
    await _settle(tester);
    await tester.tap(_mystery);
    await _settle(tester);
    _expectBars(false);

    await tester.tap(_handle);
    await _settle(tester);
    await tester.tap(find.byTooltip('Settings'));
    await _settle(tester);
    _expectBars(true);
    expect(_handle, findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  }, skip: !Platform.isWindows);

  testWidgets('selected only applies to the picked plugins', (tester) async {
    final settings = await _pumpShell(tester);
    settings.setFullScreenPlugins(FullScreenPlugins.selected);
    settings.setPluginFullScreen('calculator', true);
    await tester.tap(_mystery);
    await _settle(tester);
    _expectBars(true);
    await tester.tap(_calculator);
    await _settle(tester);
    _expectBars(false);

    settings.setPluginFullScreen('calculator', false);
    settings.setPluginFullScreen('builtin:converter', true);
    await _settle(tester);
    _expectBars(true);
    await tester.tap(find.byKey(const ValueKey('fixed:1')));
    await _settle(tester);
    _expectBars(false);
    await tester.pumpWidget(const SizedBox.shrink());
  }, skip: !Platform.isWindows);

  testWidgets('a phone hides and shows its bottom bar too', (tester) async {
    final settings = await _pumpShell(tester, size: const Size(400, 850));
    final bottom = find.byType(BottomNav).hitTestable();
    expect(bottom, findsOneWidget);
    settings.setFullScreenPlugins(FullScreenPlugins.on);
    await _settle(tester);
    expect(bottom, findsNothing);
    expect(_topBar, findsNothing);
    await tester.tap(_handle);
    await _settle(tester);
    expect(bottom, findsOneWidget);
    expect(_topBar, findsOneWidget);
    expect(tester.getRect(find.byType(BottomNav)).bottom, 850);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  }, skip: !Platform.isWindows);

  testWidgets('the picker lists built-in and downloaded plugins', (
    tester,
  ) async {
    final settings = await _load(tester);
    await tester.pumpWidget(
      SettingsScope(
        controller: settings,
        child: PluginScope(
          repository: _Plugins(),
          child: MaterialApp(
            theme: LumaTheme.dark,
            localizationsDelegates: L.localizationsDelegates,
            supportedLocales: L.supportedLocales,
            home: const Scaffold(body: FullScreenPluginsPicker()),
          ),
        ),
      ),
    );
    await _settle(tester);
    expect(find.byType(FilterChip), findsNWidgets(7));
    await tester.tap(find.text('Mystery'));
    await _settle(tester);
    expect(settings.fullScreenPluginIds, {'not-a-real-plugin'});
    await tester.tap(find.text('Mystery'));
    await _settle(tester);
    expect(settings.fullScreenPluginIds, isEmpty);
  });

  testWidgets('the choice survives a restart and a reset clears it', (
    tester,
  ) async {
    _file.writeAsStringSync(
      jsonEncode({
        'fullScreenPlugins': 'selected',
        'fullScreenPluginIds': ['calculator'],
      }),
    );
    final settings = await _load(tester);
    expect(settings.opensFullScreen('calculator'), isTrue);
    expect(settings.opensFullScreen('calendar'), isFalse);

    await tester.runAsync(() async {
      settings.setPluginFullScreen('calendar', true);
      for (var i = 0; i < 100; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        if (_file.readAsStringSync().contains('calendar')) break;
      }
    });
    final again = await _load(tester);
    expect(again.fullScreenPlugins, FullScreenPlugins.selected);
    expect(again.fullScreenPluginIds, {'calculator', 'calendar'});

    await tester.runAsync(() async {
      again.resetToDefaults();
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    expect(again.fullScreenPlugins, FullScreenPlugins.off);
    expect(again.fullScreenPluginIds, isEmpty);
  });
}
