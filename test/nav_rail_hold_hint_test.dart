import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/app/nav_rail.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/settings/settings_controller.dart';
import 'package:luma/settings/settings_scope.dart';
import 'package:luma/theme/luma_theme.dart';

const _hint =
    'Hold still to move it: keep the pointer steady until the icon lifts.';

Future<void> _pumpRail(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1000, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final directory = Directory.systemTemp.createTempSync('luma-rail-hint');
  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(pathProvider, (_) async => directory.path);
  addTearDown(() {
    messenger.setMockMethodCallHandler(pathProvider, null);
    try {
      directory.deleteSync(recursive: true);
    } on FileSystemException {
      // The settings file may still be held open on Windows.
    }
  });

  final settings = (await tester.runAsync(SettingsController.load))!;
  addTearDown(settings.dispose);

  await tester.pumpWidget(
    SettingsScope(
      controller: settings,
      child: MaterialApp(
        theme: LumaTheme.dark,
        locale: const Locale('en'),
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        home: Scaffold(
          body: Row(
            children: [
              NavRail(
                selectedIndex: 0,
                onSelect: (_) {},
                onSelectPlugin: (_) {},
              ),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('moving while holding a rail icon shows the hold-still hint', (
    tester,
  ) async {
    await _pumpRail(tester);
    final icon = tester.getCenter(find.byIcon(Icons.dashboard_rounded));

    final gesture = await tester.startGesture(
      icon,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump(const Duration(milliseconds: 300));
    await gesture.moveBy(const Offset(0, 30));
    await tester.pump(const Duration(milliseconds: 200));
    await gesture.up();
    await tester.pump();

    expect(find.text(_hint), findsOneWidget);
    final box = tester.getBottomRight(find.text(_hint));
    expect(box.dx, greaterThan(800));
    expect(box.dy, greaterThan(700));

    await tester.pump(const Duration(seconds: 3));
    expect(find.text(_hint), findsNothing);
  });

  testWidgets('a quick click or a steady hold shows no hint', (tester) async {
    await _pumpRail(tester);
    final icon = tester.getCenter(find.byIcon(Icons.dashboard_rounded));

    await tester.tapAt(icon, kind: PointerDeviceKind.mouse);
    await tester.pump();

    final quickDrag = await tester.startGesture(
      icon,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump(const Duration(milliseconds: 50));
    await quickDrag.moveBy(const Offset(0, 30));
    await quickDrag.up();
    await tester.pump();

    final hold = await tester.startGesture(
      icon,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump(const Duration(milliseconds: 700));
    await hold.moveBy(const Offset(0, 30));
    await tester.pump(const Duration(milliseconds: 100));
    await hold.up();
    await tester.pumpAndSettle();

    expect(find.text(_hint), findsNothing);
  });
}
