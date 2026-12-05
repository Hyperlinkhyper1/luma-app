import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/account/family_page.dart';
import 'package:luma/app/app_shell.dart';
import 'package:luma/app/nav_rail.dart';
import 'package:luma/app/window_title_bar.dart';
import 'package:luma/family/family_api.dart';
import 'package:luma/family/family_repository.dart';
import 'package:luma/family/family_scope.dart';
import 'package:luma/features/plugins/installed/auto_clicker/auto_clicker_repository.dart';
import 'package:luma/features/plugins/installed/auto_clicker/auto_clicker_scope.dart';
import 'package:luma/features/plugins/plugin_repository.dart';
import 'package:luma/features/plugins/plugin_scope.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/pet/pet_repository.dart';
import 'package:luma/pet/pet_scope.dart';
import 'package:luma/settings/settings_controller.dart';
import 'package:luma/settings/settings_scope.dart';
import 'package:luma/sync/sync_scope.dart';
import 'package:luma/sync/sync_service.dart';
import 'package:luma/theme/luma_theme.dart';

class _Plugins extends Fake implements PluginRepository {
  @override
  Stream<List<InstalledPluginRecord>> watchInstalled() => Stream.value([]);
}

class _Family extends FamilyRepository {
  _Family(super.sync);

  @override
  RemoteFamily? family = const RemoteFamily(
    id: 'family',
    name: 'Test family',
    ownerUserId: 'owner',
    createdAtMs: 0,
    slotLimit: 12,
    slotsUsed: 1,
    members: [],
    pendingInvites: [],
  );

  void clearFamily() {
    family = null;
    notifyListeners();
  }
}

void main() {
  testWidgets('Family management opens inside the app shell', (tester) async {
    tester.view.physicalSize = const Size(1200, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final directory = Directory.systemTemp.createTempSync('luma-family-nav');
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
    final sync = SyncService(collections: []);
    final family = _Family(sync);
    final autoClicker = AutoClickerRepository();
    final pet = PetRepository();
    addTearDown(settings.dispose);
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
    await tester.pumpAndSettle();

    final t = lookupL(const Locale('en'));
    final rail = find.byType(NavRail);
    final topBar = find.byType(WindowTitleBar);
    final page = find.byType(FamilyPage);
    final account = find.byTooltip(t.navAccount);
    final manage = find.text(t.accountManageFamily);
    final converter = find.byKey(const ValueKey('fixed:1'));

    await tester.tap(account);
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.familyTitle).hitTestable().first);
    await tester.pumpAndSettle();
    await tester.tap(manage);
    await tester.pumpAndSettle();

    expect(page, findsOneWidget);
    expect(rail, findsOneWidget);
    expect(topBar, findsOneWidget);
    expect(tester.getTopLeft(page).dx, tester.getRect(rail).right);
    expect(tester.getTopLeft(page).dy, tester.getRect(topBar).bottom);

    await tester.tap(converter);
    await tester.pumpAndSettle();
    expect(page.hitTestable(), findsNothing);
    await tester.tap(account);
    await tester.pumpAndSettle();
    expect(find.byTooltip(t.familyBackToAccount).hitTestable(), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(page, findsNothing);
    expect(manage.hitTestable(), findsOneWidget);

    family.clearFamily();
    await tester.pumpAndSettle();
    final create = find.text(t.accountCreateFamily);
    await tester.tap(create);
    await tester.pumpAndSettle();
    expect(page, findsOneWidget);
    expect(rail, findsOneWidget);
    expect(topBar, findsOneWidget);
    await tester.tap(find.byTooltip(t.familyBackToAccount));
    await tester.pumpAndSettle();
    expect(page, findsNothing);
    expect(create.hitTestable(), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  }, skip: !Platform.isWindows);
}
