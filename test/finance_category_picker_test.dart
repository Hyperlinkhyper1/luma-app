import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:luma/finance/data/database.dart';
import 'package:luma/finance/finance_repository.dart';
import 'package:luma/finance/ui/add_transaction_sheet.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/storage/storage_guard.dart';
import 'package:luma/theme/luma_theme.dart';

/// The entry dialog's category picker: income entries carry a category, and
/// a category made from the picker is saved, selected and booked.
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

  testWidgets('income entry gets a newly made category', (tester) async {
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final lists = await tester.runAsync(
      () async => (await repo.allCategories(), await repo.allPots()),
    );
    final (categories, pots) = lists!;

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
                merchants: const [],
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

    await tester.tap(find.text('Income'));
    await settle(tester);
    await tester.enterText(find.byType(TextField).first, '1250,00');

    await tester.tap(find.text('No category'));
    await settle(tester);
    expect(find.text(categories.first.name), findsWidgets);
    final create = find.text('New category');
    await tester.ensureVisible(create);
    await tester.tap(create);
    await settle(tester);

    await tester.enterText(
      find.widgetWithText(TextField, 'e.g. Salary'),
      'Salary',
    );
    await tester.pump();
    await tester.tap(find.text('Create'));
    await settle(tester);

    expect(find.text('Salary'), findsOneWidget);
    await tester.tap(find.text('Add entry'));
    await settle(tester);

    final saved = await tester.runAsync(
      () async => (
        await db.select(db.financeTransactions).get(),
        await repo.allCategories(),
      ),
    );
    final (txns, after) = saved!;
    final salary = after.singleWhere((c) => c.name == 'Salary');
    expect(after, hasLength(categories.length + 1));
    expect(txns, hasLength(1));
    expect(txns.single.kind, TxnKind.income);
    expect(txns.single.amountCents, 125000);
    expect(txns.single.categoryId, salary.id);

    await tester.pumpWidget(const SizedBox.shrink());
    StorageGuardService.instance.dispose();
    await tester.pump(const Duration(seconds: 4));
  });

  test('createCategory reuses a same-named category', () async {
    final first = await repo.createCategory(
      name: 'Side gig',
      colorValue: 0xFF4CAF50,
      iconCodepoint: Icons.work_rounded.codePoint,
    );
    final again = await repo.createCategory(
      name: '  side GIG ',
      colorValue: 0xFF2196F3,
      iconCodepoint: Icons.payments_rounded.codePoint,
    );
    expect(again, first);
    final names = (await repo.allCategories()).map((c) => c.name);
    expect(names.where((n) => n == 'Side gig'), hasLength(1));
  });
}
