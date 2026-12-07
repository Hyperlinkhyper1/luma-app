import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/groceries/data/groceries_database.dart';
import 'package:luma/features/plugins/installed/groceries/groceries_page.dart';
import 'package:luma/features/plugins/installed/groceries/groceries_repository.dart';
import 'package:luma/features/plugins/installed/groceries/groceries_scope.dart';
import 'package:luma/features/plugins/installed/groceries/grocery_budget.dart';
import 'package:luma/features/plugins/installed/groceries/grocery_budget_ui.dart';
import 'package:luma/finance/data/database.dart';
import 'package:luma/finance/finance_repository.dart';
import 'package:luma/finance/finance_scope.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/settings/settings_controller.dart';
import 'package:luma/settings/settings_scope.dart';
import 'package:luma/theme/luma_theme.dart';

void main() {
  group('budget periods', () {
    test('weeks run Monday to Monday at local midnight', () {
      final r = budgetPeriodRange(
        GroceryBudgetPeriod.week,
        DateTime(2026, 12, 6, 23, 30),
      );
      expect(r.start, DateTime(2026, 11, 30));
      expect(r.end, DateTime(2026, 12, 7));

      final monday = budgetPeriodRange(
        GroceryBudgetPeriod.week,
        DateTime(2026, 12, 7, 0, 1),
      );
      expect(monday.start, DateTime(2026, 12, 7));
    });

    test('months run from the 1st, across the year end', () {
      final r = budgetPeriodRange(
        GroceryBudgetPeriod.month,
        DateTime(2026, 12, 31, 12),
      );
      expect(r.start, DateTime(2026, 12));
      expect(r.end, DateTime(2027, 1));
    });
  });

  test('only expenses from the pot inside the period count as spent', () {
    final now = DateTime(2026, 12, 9);
    final txns = [
      _txn(1, TxnKind.expense, 2500, DateTime(2026, 12, 7, 9), potId: 3),
      _txn(2, TxnKind.expense, 1000, DateTime(2026, 12, 9), potId: 3),
      _txn(3, TxnKind.expense, 4000, DateTime(2026, 12, 6, 23), potId: 3),
      _txn(4, TxnKind.expense, 700, DateTime(2026, 12, 8), potId: 4),
      _txn(5, TxnKind.expense, 900, DateTime(2026, 12, 8)),
      _txn(6, TxnKind.allocation, -5000, DateTime(2026, 12, 8), potId: 3),
    ];
    expect(potSpentInPeriod(txns, 3, GroceryBudgetPeriod.week, now), 3500);
    expect(potSpentInPeriod(txns, 3, GroceryBudgetPeriod.month, now), 7500);
  });

  test('status says whether the list still fits', () {
    const fits = GroceryBudgetStatus(
      budgetCents: 8000,
      spentCents: 3500,
      listCents: 4200,
      potBalanceCents: 10000,
    );
    expect(fits.leftCents, 4500);
    expect(fits.leftAfterListCents, 300);
    expect(fits.listFits, isTrue);
    expect(fits.potCoversList, isTrue);

    const over = GroceryBudgetStatus(
      budgetCents: 8000,
      spentCents: 5000,
      listCents: 4200,
      potBalanceCents: 1000,
    );
    expect(over.leftAfterListCents, -1200);
    expect(over.listFits, isFalse);
    expect(over.potCoversList, isFalse);
  });

  test('typed amounts read as cents in Dutch and English notation', () {
    expect(parseEuroCents('80'), 8000);
    expect(parseEuroCents('80,5'), 8050);
    expect(parseEuroCents('80.50'), 8050);
    expect(parseEuroCents('€ 1.234,56'), 123456);
    expect(parseEuroCents('1,234.56'), 123456);
    expect(parseEuroCents('1.250'), 125000);
    expect(parseEuroCents(''), isNull);
    expect(parseEuroCents('0'), isNull);
    expect(parseEuroCents('abc'), isNull);
  });

  test('a stored budget needs all three fields', () {
    expect(GroceryBudget.fromColumns(1, 8000, 'week')?.period,
        GroceryBudgetPeriod.week);
    expect(GroceryBudget.fromColumns(null, 8000, 'week'), isNull);
    expect(GroceryBudget.fromColumns(1, null, 'month'), isNull);
    expect(GroceryBudget.fromColumns(1, 8000, 'year'), isNull);
  });

  group('repository', () {
    test('links, reads back and unlinks a budget', () async {
      final db = GroceriesDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = GroceriesRepository(db);
      final id = await db
          .into(db.groceryLists)
          .insert(GroceryListsCompanion.insert(name: 'Weekly'));

      expect(await repo.watchBudget(id).first, isNull);

      await repo.setBudget(
        id,
        const GroceryBudget(
          potId: 7,
          budgetCents: 8000,
          period: GroceryBudgetPeriod.month,
        ),
      );
      final budget = await repo.watchBudget(id).first;
      expect(budget?.potId, 7);
      expect(budget?.budgetCents, 8000);
      expect(budget?.period, GroceryBudgetPeriod.month);
      final listed = (await repo.watchLists().first).single.budget;
      expect(listed?.budgetCents, 8000);

      await repo.setBudget(id, null);
      expect(await repo.watchBudget(id).first, isNull);
    });

    test('a version 1 database gains the budget columns', () async {
      final db = GroceriesDatabase(
        NativeDatabase.memory(
          setup: (raw) {
            raw.execute(
              'CREATE TABLE grocery_lists (id INTEGER PRIMARY KEY '
              'AUTOINCREMENT, name TEXT NOT NULL, created_at INTEGER NOT NULL, '
              'updated_at INTEGER NOT NULL)',
            );
            raw.execute(
              'CREATE TABLE grocery_list_items (id INTEGER PRIMARY KEY '
              'AUTOINCREMENT, list_id INTEGER NOT NULL, product_id TEXT, '
              'market TEXT NOT NULL, market_name TEXT NOT NULL, name TEXT NOT '
              'NULL, brand TEXT, image_url TEXT, category TEXT, price REAL, '
              'quantity INTEGER NOT NULL DEFAULT 1, added_at INTEGER NOT NULL)',
            );
            raw.execute(
              "INSERT INTO grocery_lists (name, created_at, updated_at) "
              "VALUES ('Old list', 1700000000, 1700000000)",
            );
            raw.execute('PRAGMA user_version = 1');
          },
        ),
      );
      addTearDown(db.close);
      final repo = GroceriesRepository(db);
      final lists = await repo.watchLists().first;
      expect(lists.single.name, 'Old list');
      expect(lists.single.budget, isNull);
      await repo.setBudget(
        lists.single.id,
        const GroceryBudget(
          potId: 1,
          budgetCents: 5000,
          period: GroceryBudgetPeriod.week,
        ),
      );
      expect((await repo.watchBudget(lists.single.id).first)?.budgetCents, 5000);
    });
  });

  testWidgets('an empty overview offers one way to create a list', (
    tester,
  ) async {
    late SettingsController settings;
    await tester.runAsync(() async {
      settings = await SettingsController.load();
    });
    settings.setSelectedPlanId('orbit');

    await tester.pumpWidget(
      _app(
        SettingsScope(
          controller: settings,
          child: GroceriesScope(
            repository: _FakeGroceries(lists: const []),
            child: const GroceriesPage(),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('No lists yet'), findsOneWidget);
    expect(find.text('Create your first list'), findsOneWidget);
    expect(find.text('New list'), findsNothing);
  });

  testWidgets('budget card shows what is left and pays from the pot', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final now = DateTime.now();
    final finance = _FakeFinance(
      pots: [
        Pot(
          id: 3,
          name: 'Boodschappen',
          colorValue: 0xFF57D9A3,
          iconCodepoint: Icons.shopping_cart_rounded.codePoint,
          sortOrder: 0,
        ),
      ],
      txns: [
        _txn(1, TxnKind.allocation, 10000, now, potId: 3),
        _txn(2, TxnKind.expense, 3500, now, potId: 3),
      ],
    );
    final groceries = _FakeGroceries(
      budget: const GroceryBudget(
        potId: 3,
        budgetCents: 8000,
        period: GroceryBudgetPeriod.week,
      ),
    );

    await tester.pumpWidget(
      _app(
        FinanceScope(
          repository: finance,
          child: SingleChildScrollView(
            child: GroceryBudgetCard(
              listId: 1,
              listName: 'Weekly',
              listCents: 4200,
              repo: groceries,
              finance: finance,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('€80.00 per week'), findsOneWidget);
    expect(find.text('€35.00'), findsOneWidget);
    expect(find.text('€42.00'), findsOneWidget);
    expect(find.text('Left after this list'), findsOneWidget);
    expect(find.text('€3.00'), findsOneWidget);
    expect(find.text('In Boodschappen: €65.00'), findsOneWidget);

    await tester.tap(find.text('Pay from pot'));
    await tester.pumpAndSettle();
    expect(find.text('Pay €42.00 from Boodschappen?'), findsOneWidget);
    await tester.tap(find.text('Pay from pot').last);
    await tester.pump();
    await tester.pump();

    expect(finance.added, hasLength(1));
    expect(finance.added.single.amountCents, 4200);
    expect(finance.added.single.potId, 3);
    expect(finance.added.single.kind, TxnKind.expense);
    expect(finance.added.single.note, 'Weekly');

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('without a link the card offers to link a pot', (tester) async {
    final finance = _FakeFinance(pots: const [], txns: const []);
    await tester.pumpWidget(
      _app(
        GroceryBudgetCard(
          listId: 1,
          listName: 'Weekly',
          listCents: 4200,
          repo: _FakeGroceries(),
          finance: finance,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Link a pot'), findsOneWidget);

    await tester.tap(find.text('Link a pot'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('You have no pots yet'),
      findsOneWidget,
    );
  });
}

Widget _app(Widget child) => MaterialApp(
  locale: const Locale('en'),
  theme: LumaTheme.dark,
  localizationsDelegates: L.localizationsDelegates,
  supportedLocales: L.supportedLocales,
  home: Scaffold(body: child),
);

FinanceTransaction _txn(
  int id,
  TxnKind kind,
  int cents,
  DateTime date, {
  int? potId,
}) => FinanceTransaction(
  id: id,
  kind: kind,
  amountCents: cents,
  date: date,
  potId: potId,
  createdAt: date,
);

class _FakeGroceries implements GroceriesRepository {
  _FakeGroceries({this.lists = const [], this.budget});

  final List<GroceryListRecord> lists;
  final GroceryBudget? budget;

  @override
  Stream<List<GroceryListRecord>> watchLists() => Stream.value(lists);

  @override
  Stream<GroceryBudget?> watchBudget(int id) => Stream.value(budget);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Added {
  _Added(this.kind, this.amountCents, this.potId, this.note);
  final TxnKind kind;
  final int amountCents;
  final int? potId;
  final String? note;
}

class _FakeFinance implements FinanceRepository {
  _FakeFinance({required this.pots, required this.txns});

  final List<Pot> pots;
  final List<FinanceTransaction> txns;
  final added = <_Added>[];

  @override
  Stream<List<Pot>> watchPots() => Stream.value(pots);

  @override
  Future<List<Pot>> allPots() async => pots;

  @override
  Stream<List<FinanceTransaction>> watchTransactions({int? limit}) =>
      Stream.value(txns);

  @override
  Future<List<Category>> allCategories() async => const [];

  @override
  Future<int> addTransaction({
    required TxnKind kind,
    required int amountCents,
    required DateTime date,
    String? note,
    int? potId,
    int? merchantId,
    int? categoryId,
  }) async {
    added.add(_Added(kind, amountCents, potId, note));
    return added.length;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
