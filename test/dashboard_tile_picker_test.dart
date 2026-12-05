import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/home/add_tile_sheet.dart';
import 'package:luma/features/home/dashboard_tile_logic.dart';
import 'package:luma/features/home/dashboard_tiles.dart';
import 'package:luma/features/home/home_layout.dart';
import 'package:luma/finance/data/database.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

Widget _app(Widget child) => MaterialApp(
  localizationsDelegates: L.localizationsDelegates,
  supportedLocales: L.supportedLocales,
  theme: ThemeData(extensions: const [LumaPalette.light]),
  home: Scaffold(body: child),
);

FinanceTransaction _txn(
  TxnKind kind,
  int cents,
  DateTime date, {
  int? categoryId,
}) => FinanceTransaction(
  id: 0,
  kind: kind,
  amountCents: cents,
  date: date,
  categoryId: categoryId,
  createdAt: date,
);

const _newKinds = [
  'calendar',
  'countdown',
  'sticky',
  'time_progress',
  'stopwatch',
  'recent_notes',
  'pot_goals',
  'top_spending',
  'upcoming_bills',
  'cash_flow',
];

void main() {
  group('tile logic', () {
    test('period progress at noon on a Wednesday mid-year', () {
      final p = periodProgress(
        DateTime(2026, 7, 1, 12),
        firstDayOfWeekIndex: 1,
      );
      expect(p.day, closeTo(.5, 1e-9));
      expect(p.week, closeTo(2.5 / 7, 1e-9));
      expect(p.month, closeTo(.5 / 31, 1e-9));
      expect(p.year, inInclusiveRange(.49, .5));
    });

    test('week progress respects a Sunday start', () {
      final p = periodProgress(DateTime(2026, 7, 5), firstDayOfWeekIndex: 0);
      expect(p.week, 0);
    });

    test('days until counts calendar days, not 24-hour blocks', () {
      expect(daysUntil(DateTime(2026, 3, 30), DateTime(2026, 3, 28, 23)), 2);
      expect(daysUntil(DateTime(2026, 12, 4), DateTime(2026, 12, 4, 18)), 0);
      expect(daysUntil(DateTime(2026, 12, 1), DateTime(2026, 12, 4)), -3);
    });

    test('month grid offset', () {
      expect(monthGridOffset(2026, 12, 1), 1);
      expect(monthGridOffset(2026, 12, 0), 2);
      expect(monthGridOffset(2026, 6, 1), 0);
    });

    test('monthly cash flow buckets six months and skips allocations', () {
      final now = DateTime(2026, 12, 4);
      final months = monthlyCashFlow([
        _txn(TxnKind.income, 1000, DateTime(2026, 12, 1)),
        _txn(TxnKind.expense, 400, DateTime(2026, 12, 2)),
        _txn(TxnKind.allocation, 300, DateTime(2026, 12, 2)),
        _txn(TxnKind.expense, 50, DateTime(2026, 7, 31)),
        _txn(TxnKind.income, 99, DateTime(2026, 6, 30)),
      ], now);
      expect(months, hasLength(6));
      expect(months.first.month, DateTime(2026, 7));
      expect(months.first.spendingCents, 50);
      expect(months.first.incomeCents, 0);
      expect(months.last.incomeCents, 1000);
      expect(months.last.spendingCents, 400);
    });

    test('spending by category sorts largest first, this month only', () {
      final now = DateTime(2026, 12, 4);
      final totals = spendingByCategory([
        _txn(TxnKind.expense, 100, DateTime(2026, 12, 1), categoryId: 1),
        _txn(TxnKind.expense, 300, DateTime(2026, 12, 2), categoryId: 2),
        _txn(TxnKind.expense, 50, DateTime(2026, 12, 3)),
        _txn(TxnKind.expense, 999, DateTime(2026, 11, 3), categoryId: 1),
        _txn(TxnKind.income, 999, DateTime(2026, 12, 3), categoryId: 1),
      ], now);
      expect(totals.map((e) => (e.key, e.value)).toList(), [
        (2, 300),
        (1, 100),
        (null, 50),
      ]);
    });
  });

  testWidgets('every tile has a localized title and description', (
    tester,
  ) async {
    late BuildContext context;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    final kinds = dashboardTileDefinitions.map((d) => d.kind).toList();
    expect(kinds.toSet(), hasLength(kinds.length));
    expect(kinds, containsAll(_newKinds));
    for (final d in dashboardTileDefinitions) {
      expect(d.localizedTitle(context), isNot(d.kind), reason: d.kind);
      expect(d.localizedDescription(context), isNotEmpty, reason: d.kind);
    }
  });

  testWidgets('picker shows a preview card per tile, filters and picks', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    DashboardTileDefinition? picked;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async => picked = await showAddTileSheet(context),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final grid = find.descendant(
      of: find.byKey(AddTileSheet.gridKey),
      matching: find.byType(Scrollable),
    );
    for (final title in ['Calendar', 'Cash flow', 'Stopwatch', 'AI usage']) {
      await tester.scrollUntilVisible(find.text(title), 200, scrollable: grid);
      expect(find.text(title), findsOneWidget);
      expect(tester.takeException(), isNull);
    }

    await tester.tap(find.widgetWithText(ChoiceChip, 'Games'));
    await tester.pumpAndSettle();
    expect(find.text('Steam game price'), findsOneWidget);
    expect(find.text('Calendar'), findsNothing);

    await tester.tap(find.widgetWithText(ChoiceChip, 'All'));
    await tester.enterText(find.byType(TextField), 'lap');
    await tester.pumpAndSettle();
    expect(find.text('Stopwatch'), findsOneWidget);
    expect(find.text('Calendar'), findsNothing);

    await tester.enterText(find.byType(TextField), 'zzzz');
    await tester.pumpAndSettle();
    expect(find.text('No tiles match that search.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'countdown');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Countdown'));
    await tester.pumpAndSettle();
    expect(picked?.kind, 'countdown');
  });

  testWidgets('new tiles render on their own, finance ones without Finance', (
    tester,
  ) async {
    for (final kind in _newKinds) {
      await tester.pumpWidget(
        _app(
          SizedBox(
            width: 420,
            height: 360,
            child: DashboardTileContent(
              tile: HomeTile(
                id: kind,
                kind: kind,
                x: 0,
                y: 0,
                w: 4,
                h: 6,
                config: switch (kind) {
                  'countdown' => {'date': '2099-01-01', 'label': 'Launch'},
                  'sticky' => {'text': 'Buy milk'},
                  _ => const {},
                },
              ),
              onNavigate: (_) {},
              onPlugin: (_) {},
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull, reason: kind);
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('stopwatch starts, laps and resets', (tester) async {
    await tester.pumpWidget(
      _app(
        DashboardTileContent(
          tile: const HomeTile(
            id: 'sw-test',
            kind: 'stopwatch',
            x: 0,
            y: 0,
            w: 4,
            h: 6,
          ),
          onNavigate: (_) {},
          onPlugin: (_) {},
        ),
      ),
    );
    await tester.tap(find.text('Start'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Lap'));
    await tester.pump();
    expect(find.text('Lap 1'), findsOneWidget);
    await tester.tap(find.text('Pause'));
    await tester.pump();
    await tester.tap(find.text('Reset'));
    await tester.pump();
    expect(find.text('Lap 1'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
