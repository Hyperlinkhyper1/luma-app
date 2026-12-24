import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/account/account_page.dart';
import 'package:luma/family/family_repository.dart';
import 'package:luma/family/family_scope.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/settings/settings_controller.dart';
import 'package:luma/settings/settings_scope.dart';
import 'package:luma/sync/sync_scope.dart';
import 'package:luma/sync/sync_service.dart';
import 'package:luma/theme/luma_theme.dart';

void main() {
  testWidgets('Plan shows one-time AI credit packs below the current plan', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final settings = (await tester.runAsync(SettingsController.load))!;
    final sync = SyncService(collections: []);
    final family = FamilyRepository(sync);
    addTearDown(settings.dispose);
    addTearDown(sync.dispose);
    addTearDown(family.dispose);

    await tester.pumpWidget(
      SettingsScope(
        controller: settings,
        child: SyncScope(
          service: sync,
          child: FamilyScope(
            repository: family,
            child: MaterialApp(
              locale: const Locale('en'),
              localizationsDelegates: L.localizationsDelegates,
              supportedLocales: L.supportedLocales,
              theme: LumaTheme.dark,
              home: Scaffold(body: AccountPage(onOpenFamily: () {})),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final t = lookupL(const Locale('en'));
    await tester.tap(find.text(t.accountPlanTitle).first);
    await tester.pumpAndSettle();

    final credits = find.text(t.planCreditsHeader);
    expect(
      tester.getTopLeft(credits).dy,
      greaterThan(tester.getBottomLeft(find.text(t.accountPlanIncluded)).dy),
    );
    for (final (tokens, price) in [
      ('1M', r'$2'),
      ('2.5M', r'$4'),
      ('5M', r'$7.50'),
      ('10M', r'$14'),
    ]) {
      expect(find.text(t.planCreditsPackTokens(tokens)), findsOneWidget);
      expect(find.text(t.planCreditsBuy(price)), findsOneWidget);
    }

    await tester.tap(find.text(t.planCreditsBuy(r'$2')));
    await tester.pumpAndSettle();
    expect(find.text(t.planCreditsNotOpen('1M', r'$2')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
