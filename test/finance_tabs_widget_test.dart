import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:luma/finance/data/database.dart';
import 'package:luma/finance/finance_page.dart';
import 'package:luma/finance/finance_repository.dart';
import 'package:luma/finance/finance_scope.dart';
import 'package:luma/settings/settings_controller.dart';
import 'package:luma/settings/settings_scope.dart';
import 'package:luma/storage/storage_guard.dart';
import 'package:luma/theme/luma_theme.dart';
import 'package:luma/l10n/app_localizations.dart';

/// Renders every Finance tab touched by budgets, goals, debts, the forecast,
/// the subscription detector, reports and dividends — on a desktop window and
/// on a phone — against a real in-memory database. A layout overflow fails
/// the test on its own.
///
/// Drift's futures only complete in real time, so every query runs through
/// `runAsync` and frames are driven by [settle] rather than `pumpAndSettle`
/// (StreamData's spinner never stops animating).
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
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
    }
  }

  Future<void> seed() async {
    final now = DateTime.now();
    final cats = await repo.allCategories();
    await repo.setCategoryBudgets({cats[0].id: 20000, cats[1].id: 5000});

    final potId = await repo.createPot(
      name: 'Holiday',
      colorValue: 0xFF2196F3,
      iconCodepoint: 0xe0b0,
    );
    await repo.setPotGoal(
      potId,
      goalCents: 150000,
      goalDate: DateTime(now.year + 1, now.month, 1),
    );
    await repo.allocateToPot(potId, 40000);

    await repo.addTransaction(
      kind: TxnKind.income,
      amountCents: 300000,
      date: now,
    );
    await repo.addTransaction(
      kind: TxnKind.expense,
      amountCents: 18000,
      date: now,
      categoryId: cats[0].id,
      note: 'Groceries',
    );
    await repo.addTransaction(
      kind: TxnKind.expense,
      amountCents: 7000,
      date: now,
      categoryId: cats[1].id,
      note: 'Night out',
    );
    final merchant = (await repo.allMerchants()).first;
    for (var i = 0; i < 4; i++) {
      await repo.addTransaction(
        kind: TxnKind.expense,
        amountCents: 1399,
        date: DateTime(now.year, now.month - i, 3),
        merchantId: merchant.id,
      );
    }

    await repo.createRecurring(
      RecurringRulesCompanion.insert(
        name: 'Rent',
        kind: TxnKind.expense,
        amountCents: 450000,
        cadence: Cadence.monthly,
        nextDue: now.add(const Duration(days: 5)),
      ),
    );

    final debtId = await repo.createDebt(
      DebtsCompanion.insert(
        name: 'Student loan with a rather long name',
        direction: DebtDirection.owe,
        principalCents: 2500000,
        interestBps: const Value(256),
        monthlyPaymentCents: const Value(25000),
        startDate: DateTime(2022),
      ),
    );
    final debt = (await db.select(db.debts).get()).firstWhere(
      (d) => d.id == debtId,
    );
    await repo.addDebtPayment(debt: debt, amountCents: 25000, date: now);
    await repo.createDebt(
      DebtsCompanion.insert(
        name: 'Sam',
        direction: DebtDirection.owed,
        principalCents: 4500,
        startDate: now,
      ),
    );

    await repo.upsertHolding(
      HoldingsCompanion.insert(
        ticker: 'AAPL',
        name: 'Apple Inc.',
        shares: 3,
        avgCostCents: 15000,
        lastPriceCents: const Value(22000),
        lastPriceAt: Value(now),
        currency: const Value('USD'),
        eurPerUnit: const Value(0.92),
      ),
    );
    final holding = (await db.select(db.holdings).get()).single;
    await repo.addDividend(holding: holding, amountCents: 120, date: now);
  }

  testWidgets('monthly spend cap warns at 80% and allows more expenses', (
    tester,
  ) async {
    final now = DateTime.now();
    Future<int> expense(int cents, DateTime date) => repo.addTransaction(
      kind: TxnKind.expense,
      amountCents: cents,
      date: date,
    );
    final settings = (await tester.runAsync(SettingsController.load))!;
    addTearDown(settings.dispose);
    settings.setMonthlySpendCapCents(10000);
    await tester.runAsync(() async {
      await expense(8000, DateTime(now.year, now.month - 1, 1));
      await expense(7999, now);
    });
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        theme: LumaTheme.dark,
        home: SettingsScope(
          controller: settings,
          child: FinanceScope(
            repository: repo,
            child: const Scaffold(body: FinancePage()),
          ),
        ),
      ),
    );
    final warning = find.textContaining('at least 80%');
    await settle(tester);
    expect(find.text('€79.99 of €100.00 spent'), findsOneWidget);
    expect(warning, findsNothing);

    await tester.runAsync(() => expense(1, now));
    await settle(tester);
    expect(warning, findsOneWidget);

    await tester.runAsync(() => expense(2100, now));
    await settle(tester);
    expect(
      find.textContaining('reached your monthly spend cap'),
      findsOneWidget,
    );
    expect(find.text('€101.00 of €100.00 spent'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    StorageGuardService.instance.dispose();
    await tester.pump(const Duration(seconds: 4));
  });

  for (final size in const [Size(1280, 900), Size(390, 844)]) {
    final label = size.width < 600 ? 'phone' : 'desktop';

    testWidgets('finance tabs render on $label', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.runAsync(seed);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: L.localizationsDelegates,
          supportedLocales: L.supportedLocales,
          theme: LumaTheme.dark,
          home: Scaffold(
            body: FinanceScope(repository: repo, child: const FinancePage()),
          ),
        ),
      );
      await settle(tester);

      Future<void> open(String tab) async {
        final finder = find.text(tab).first;
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await settle(tester);
      }

      // Overview: forecast, budgets and the pot goal.
      expect(find.text('Cash-flow forecast'), findsOneWidget);
      expect(find.text('Budgets'), findsOneWidget);
      expect(find.textContaining('Heading below'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.textContaining('% of '),
        200,
        scrollable: find
            .ancestor(
              of: find.text('Budgets'),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.textContaining('% of '), findsWidgets);

      await open('Pots');
      expect(find.textContaining('/month until'), findsOneWidget);
      expect(find.text('In pots'), findsOneWidget);
      expect(find.text('0 of 1 reached'), findsOneWidget);
      expect(find.textContaining('On pace to reach it by'), findsOneWidget);

      final withdraw = find.text('Withdraw').first;
      await tester.ensureVisible(withdraw);
      await tester.tap(withdraw);
      await settle(tester);
      expect(find.textContaining('Take money out of'), findsOneWidget);
      expect(find.text('In this pot: €400.00'), findsOneWidget);
      expect(find.text('Reason (required)'), findsOneWidget);
      await tester.tap(find.text('All (€400.00)'));
      final submitWithdrawal = find.descendant(
        of: find.byType(Dialog),
        matching: find.text('Withdraw'),
      );
      await tester.ensureVisible(submitWithdrawal);
      await tester.tap(submitWithdrawal);
      await settle(tester);
      expect(find.text('Enter a reason for the withdrawal.'), findsOneWidget);
      expect(find.text('In this pot: €400.00'), findsOneWidget);
      await tester.ensureVisible(find.text('Cancel'));
      await tester.tap(find.text('Cancel'));
      await settle(tester);

      await tester.tap(find.text('Holiday').first);
      await settle(tester);
      expect(find.text('Monthly pace (90 days)'), findsOneWidget);
      expect(find.text('Savings goal'), findsOneWidget);
      expect(find.text('Set up auto-save'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close_rounded));
      await settle(tester);

      await open('Recurring');
      expect(find.text('1 possible subscription'), findsOneWidget);
      expect(find.text('Fixed costs / month'), findsOneWidget);
      expect(find.text('Coming up'), findsOneWidget);
      expect(find.text('Costs (1)'), findsOneWidget);
      final recurringScroll = find
          .ancestor(
            of: find.text('Fixed costs / month'),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Where fixed costs go'),
        200,
        scrollable: recurringScroll,
      );
      final rowMenu = find.byIcon(Icons.more_vert_rounded);
      await tester.ensureVisible(rowMenu);
      await tester.tap(rowMenu);
      await settle(tester);
      await tester.tap(find.text('Edit').last);
      await settle(tester);
      expect(find.text('Edit recurring entry'), findsOneWidget);
      expect(find.text('Next due date'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await settle(tester);
      await tester.ensureVisible(rowMenu);
      await tester.tap(rowMenu);
      await settle(tester);
      await tester.tap(find.text('Skip next'));
      await settle(tester);
      expect(find.text('Skipped the next "Rent".'), findsOneWidget);

      await open('Debts');
      expect(find.textContaining('Paid off by'), findsOneWidget);
      expect(find.text('Owed to you'), findsWidgets);

      await open('Stocks');
      expect(find.text('Market value'), findsOneWidget);
      expect(find.textContaining('Dividends'), findsWidgets);
      final stocksScroll = find
          .ancestor(
            of: find.text('Market value'),
            matching: find.byType(Scrollable),
          )
          .first;
      // The foreign price is quoted in its own currency.
      await tester.scrollUntilVisible(
        find.textContaining('220.00 USD'),
        200,
        scrollable: stocksScroll,
      );
      await tester.scrollUntilVisible(
        find.text('Allocation'),
        200,
        scrollable: stocksScroll,
      );
      await tester.tap(find.text('Apple Inc.').first);
      await settle(tester);
      await tester.scrollUntilVisible(
        find.text('Key stats'),
        200,
        scrollable: stocksScroll,
      );
      expect(find.text('Cost basis'), findsOneWidget);

      await open('Reports');
      expect(find.text('Spending by category'), findsOneWidget);
      expect(find.text('Top merchants'), findsOneWidget);
      await open('Year');
      expect(find.text('Month by month'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      StorageGuardService.instance.dispose();
      await tester.pump(const Duration(seconds: 4));
    });
  }
}
