import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/app/plugin_shortcuts.dart';
import 'package:luma/features/plugins/plugin_repository.dart';
import 'package:luma/features/plugins/plugin_scope.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/settings/plugin_shortcuts_dialog.dart';
import 'package:luma/settings/settings_controller.dart';
import 'package:luma/settings/settings_scope.dart';
import 'package:luma/theme/luma_theme.dart';

class _FakeShortcuts extends PluginShortcuts {
  _FakeShortcuts(this.places) : super.forTesting();

  @override
  final List<ShortcutPlace> places;

  final existing = <ShortcutPlace, Set<String>>{};
  bool allowed = true;
  bool declined = false;
  final shown = <String>[];

  @override
  Future<Map<ShortcutPlace, Set<String>>> read() async => {
    for (final entry in existing.entries) entry.key: {...entry.value},
  };

  @override
  Future<ShortcutResult> add(ShortcutPlace place, ShortcutPlugin plugin) async {
    if (declined) return ShortcutResult.declined;
    if (allowed) existing.putIfAbsent(place, () => {}).add(plugin.id);
    return allowed ? ShortcutResult.done : ShortcutResult.failed;
  }

  @override
  Future<bool> remove(ShortcutPlace place, String pluginId) async {
    if (allowed) existing[place]?.remove(pluginId);
    return allowed;
  }

  @override
  Future<bool> showForTaskbar(ShortcutPlugin plugin) async {
    shown.add(plugin.id);
    return true;
  }
}

class _FakePlugins implements PluginRepository {
  @override
  Stream<List<InstalledPluginRecord>> watchInstalled() =>
      Stream.value(const []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pump(
  WidgetTester tester,
  _FakeShortcuts shortcuts, {
  Size size = const Size(900, 800),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late SettingsController settings;
  await tester.runAsync(() async => settings = await SettingsController.load());
  await tester.pumpWidget(
    SettingsScope(
      controller: settings,
      child: PluginScope(
        repository: _FakePlugins(),
        child: MaterialApp(
          theme: LumaTheme.from(Brightness.light),
          localizationsDelegates: L.localizationsDelegates,
          supportedLocales: L.supportedLocales,
          home: PluginShortcutsDialog(shortcuts: shortcuts),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _chip(ShortcutPlace place, String id) =>
    find.byKey(ValueKey('shortcut-${place.name}-$id'));

bool _on(WidgetTester tester, ShortcutPlace place, String id) =>
    tester.widget<FilterChip>(_chip(place, id)).selected;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const windows = [ShortcutPlace.desktop, ShortcutPlace.taskbar];

  test('the icon is an .ico whose entries point at PNGs', () async {
    final ico = await PluginShortcuts.renderIco(Icons.lock_rounded);
    final data = ByteData.sublistView(ico);
    expect(data.getUint16(2, Endian.little), 1);
    final count = data.getUint16(4, Endian.little);
    expect(count, 6);
    var end = 6 + 16 * count;
    for (var i = 0; i < count; i++) {
      final entry = 6 + 16 * i;
      final offset = data.getUint32(entry + 12, Endian.little);
      expect(offset, end);
      expect(ico.sublist(offset, offset + 4), [0x89, 0x50, 0x4E, 0x47]);
      final width = data.getUint32(offset + 16);
      expect(ico[entry], width % 256);
      end = offset + data.getUint32(entry + 8, Endian.little);
    }
    expect(end, ico.length);
  });

  testWidgets('desktop and taskbar are switched apart', (tester) async {
    final shortcuts = _FakeShortcuts(windows);
    await _pump(tester, shortcuts);

    await tester.tap(_chip(ShortcutPlace.desktop, 'builtin:notes'));
    await tester.pumpAndSettle();
    expect(_on(tester, ShortcutPlace.desktop, 'builtin:notes'), isTrue);
    expect(_on(tester, ShortcutPlace.taskbar, 'builtin:notes'), isFalse);

    await tester.tap(_chip(ShortcutPlace.desktop, 'builtin:notes'));
    await tester.pumpAndSettle();
    expect(_on(tester, ShortcutPlace.desktop, 'builtin:notes'), isFalse);
  });

  testWidgets('a taskbar that refuses is explained', (tester) async {
    final shortcuts = _FakeShortcuts(windows)..allowed = false;
    await _pump(tester, shortcuts);

    await tester.tap(_chip(ShortcutPlace.taskbar, 'builtin:notes'));
    await tester.pumpAndSettle();
    expect(find.text('Pin it yourself'), findsOneWidget);
    await tester.tap(find.text('Show shortcut'));
    await tester.pumpAndSettle();
    expect(shortcuts.shown, ['builtin:notes']);
    expect(_on(tester, ShortcutPlace.taskbar, 'builtin:notes'), isFalse);
  });

  testWidgets('saying no to Windows is left at that', (tester) async {
    final shortcuts = _FakeShortcuts(windows)..declined = true;
    await _pump(tester, shortcuts);

    await tester.tap(_chip(ShortcutPlace.taskbar, 'builtin:notes'));
    await tester.pumpAndSettle();
    expect(find.text('Pin it yourself'), findsNothing);
    expect(_on(tester, ShortcutPlace.taskbar, 'builtin:notes'), isFalse);
  });

  testWidgets('a shortcut removed outside luma is noticed', (tester) async {
    final shortcuts = _FakeShortcuts(windows)
      ..existing[ShortcutPlace.desktop] = {'builtin:finance'};
    await _pump(tester, shortcuts);
    expect(_on(tester, ShortcutPlace.desktop, 'builtin:finance'), isTrue);

    shortcuts.existing.clear();
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(_on(tester, ShortcutPlace.desktop, 'builtin:finance'), isFalse);
  });

  testWidgets('search narrows the list, and it fits a phone', (tester) async {
    await _pump(
      tester,
      _FakeShortcuts(const [ShortcutPlace.homeScreen]),
      size: const Size(360, 640),
    );
    expect(_chip(ShortcutPlace.homeScreen, 'builtin:notes'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('shortcuts-search')),
      'finance',
    );
    await tester.pumpAndSettle();
    expect(_chip(ShortcutPlace.homeScreen, 'builtin:finance'), findsOneWidget);
    expect(_chip(ShortcutPlace.homeScreen, 'builtin:notes'), findsNothing);
  });

  test('the uninstaller and the runner agree on the argument', () {
    final installer = File('windows/installer/luma.iss').readAsStringSync();
    final runner = File('windows/runner/main.cpp').readAsStringSync();
    expect(installer, contains('"--remove-shortcuts"'));
    expect(runner, contains('"--remove-shortcuts"'));
  });
}
