import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:luma/finance/data/database.dart';
import 'package:luma/finance/finance_repository.dart';
import 'package:luma/finance/ui/add_transaction_sheet.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/storage/storage_guard.dart';
import 'package:luma/theme/luma_theme.dart';

/// The entry dialog's company picker lets users add and select their own
/// company when it isn't in the seeded list.
///
/// Drift's futures only complete in real time, so frames are driven by
/// [settle] rather than `pumpAndSettle`.
void main() {
  late AppDatabase db;
  late FinanceRepository repo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = FinanceRepository(db);
    StorageGuardService.instance = StorageGuardService();
  });
  tearDown(() => db.close());

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
    }
  }

  testWidgets('expense entry gets a custom company', (tester) async {
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final lists = await tester.runAsync(
      () async => (
        await repo.allMerchants(),
        await repo.allCategories(),
        await repo.allPots(),
      ),
    );
    final (merchants, categories, pots) = lists!;

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        theme: LumaTheme.dark,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showAddTransaction(
                context,
                repo: repo,
                merchants: merchants,
                categories: categories,
                pots: pots,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await settle(tester);

    await tester.enterText(find.byType(TextField).first, '12,50');
    await tester.tap(find.text('Pick a company (optional)'));
    await settle(tester);

    final searchField = find.widgetWithText(
      TextField,
      'Search or add a company',
    );
    await tester.enterText(searchField, 'Bakkerij Jansen');
    await tester.pump();

    expect(find.text('Add "Bakkerij Jansen"'), findsOneWidget);
    await tester.tap(find.text('Add "Bakkerij Jansen"'));
    await settle(tester);

    expect(find.text('Bakkerij Jansen'), findsOneWidget);
    await tester.tap(find.text('Add entry'));
    await settle(tester);

    final saved = await tester.runAsync(
      () async => (
        await db.select(db.financeTransactions).get(),
        await repo.allMerchants(),
      ),
    );
    final (txns, after) = saved!;
    final created = after.singleWhere((m) => m.name == 'Bakkerij Jansen');
    expect(after, hasLength(merchants.length + 1));
    expect(txns, hasLength(1));
    expect(txns.single.kind, TxnKind.expense);
    expect(txns.single.amountCents, 1250);
    expect(txns.single.merchantId, created.id);

    await tester.pumpWidget(const SizedBox.shrink());
    StorageGuardService.instance.dispose();
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('offers adding a custom name alongside partial matches', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final lists = await tester.runAsync(
      () async => (
        await repo.allMerchants(),
        await repo.allCategories(),
        await repo.allPots(),
      ),
    );
    final (merchants, categories, pots) = lists!;

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        theme: LumaTheme.dark,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showAddTransaction(
                context,
                repo: repo,
                merchants: merchants,
                categories: categories,
                pots: pots,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await settle(tester);

    await tester.tap(find.text('Pick a company (optional)'));
    await settle(tester);

    final searchField = find.widgetWithText(
      TextField,
      'Search or add a company',
    );
    await tester.enterText(searchField, 'Al');
    await tester.pump();
    expect(find.text('Albert Heijn'), findsOneWidget);
    expect(find.text('Aldi'), findsOneWidget);
    expect(find.text('Add "Al"'), findsOneWidget);

    await tester.enterText(searchField, 'aldi');
    await tester.pump();
    expect(find.text('Add "aldi"'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    StorageGuardService.instance.dispose();
    await tester.pump(const Duration(seconds: 4));
  });

  test('createMerchant reuses a same-named merchant', () async {
    final first = await repo.createMerchant(name: 'Local Roasters');
    final again = await repo.createMerchant(name: '  local ROASTERS ');
    expect(again, first);
    final names = (await repo.allMerchants()).map((m) => m.name);
    expect(names.where((n) => n == 'Local Roasters'), hasLength(1));
  });
}
