import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:luma/finance/data/database.dart';
import 'package:luma/finance/finance_repository.dart';
import 'package:luma/finance/logic/recurring.dart';
import 'package:luma/storage/storage_guard.dart';

var _nextId = 1;

RecurringRule _rule(
  TxnKind kind,
  int cents, {
  Cadence cadence = Cadence.monthly,
  DateTime? nextDue,
  bool active = true,
  bool isBill = false,
  int? categoryId,
  int? potId,
}) => RecurringRule(
  id: _nextId++,
  name: 'rule $_nextId',
  kind: kind,
  amountCents: cents,
  cadence: cadence,
  nextDue: nextDue ?? DateTime(2026, 12, 10),
  categoryId: categoryId,
  potId: potId,
  active: active,
  isBill: isBill,
  reminderDaysBefore: 7,
);

AllocationRule _alloc({
  AllocMode mode = AllocMode.fixed,
  int valueCents = 0,
  int percentBps = 0,
  Cadence cadence = Cadence.monthly,
  DateTime? nextDue,
  bool active = true,
}) => AllocationRule(
  id: _nextId++,
  potId: 1,
  mode: mode,
  valueCents: valueCents,
  percentBps: percentBps,
  cadence: cadence,
  nextDue: nextDue ?? DateTime(2026, 12, 25),
  active: active,
);

void main() {
  test('weekly amounts are averaged over 52 weeks, not 4', () {
    expect(monthlyEquivalentCents(1000, Cadence.weekly), 4333);
    expect(monthlyEquivalentCents(1000, Cadence.monthly), 1000);
    expect(yearlyCents(1000, Cadence.weekly), 52000);
    expect(yearlyCents(1000, Cadence.monthly), 12000);
  });

  test('summary counts only active rules and fixed distributions', () {
    final s = summarizeRecurring(
      [
        _rule(TxnKind.income, 300000),
        _rule(TxnKind.expense, 100000, isBill: true),
        _rule(TxnKind.expense, 1000, cadence: Cadence.weekly),
        _rule(TxnKind.expense, 99999, active: false),
      ],
      [
        _alloc(valueCents: 20000),
        _alloc(mode: AllocMode.percent, percentBps: 1000),
        _alloc(valueCents: 50000, active: false),
      ],
    );
    expect(s.incomeMonthlyCents, 300000);
    expect(s.costsMonthlyCents, 104333);
    expect(s.toPotsMonthlyCents, 20000);
    expect(s.percentRuleCount, 1);
    expect(s.billCount, 1);
    expect(s.pausedCount, 2);
    expect(s.leftOverMonthlyCents, 300000 - 104333 - 20000);
    expect(s.costShareOfIncome, closeTo(0.348, 0.001));
  });

  test('due count includes every missed period and skips paused rules', () {
    final now = DateTime(2026, 12, 4);
    expect(
      dueNowCount(
        [
          _rule(TxnKind.expense, 100, nextDue: DateTime(2026, 10, 4)),
          _rule(TxnKind.expense, 100, nextDue: DateTime(2026, 12, 5)),
          _rule(
            TxnKind.expense,
            100,
            nextDue: DateTime(2026, 1, 1),
            active: false,
          ),
        ],
        [_alloc(valueCents: 1, nextDue: DateTime(2026, 12, 4))],
        now,
      ),
      4,
    );
  });

  test('upcoming lists runs in date order with overdue ones on today', () {
    final now = DateTime(2026, 12, 4, 15);
    final items = upcomingOccurrences(
      rules: [
        _rule(TxnKind.expense, 1500, nextDue: DateTime(2026, 12, 1)),
        _rule(
          TxnKind.income,
          5000,
          cadence: Cadence.weekly,
          nextDue: DateTime(2026, 12, 4),
        ),
        _rule(TxnKind.expense, 1, active: false),
      ],
      allocations: [_alloc(mode: AllocMode.percent, percentBps: 2500)],
      now: now,
    );
    expect(items.first.date, DateTime(2026, 12, 4));
    expect(items.first.kind, TxnKind.income);
    expect(items[1].kind, TxnKind.expense);
    expect(items.where((i) => i.kind == TxnKind.income).length, 5);
    final alloc = items.singleWhere((i) => i.kind == TxnKind.allocation);
    expect(alloc.amountCents, isNull);
    expect(alloc.percentBps, 2500);
    expect(alloc.signedCents, 0);
    for (var i = 1; i < items.length; i++) {
      expect(items[i].date.isBefore(items[i - 1].date), isFalse);
    }
    final totals = upcomingTotals(items);
    expect(totals.inCents, 25000);
    expect(totals.outCents, 1500 * 2);
  });

  test('fixed costs group by category, biggest first, paused left out', () {
    final slices = fixedCostsByCategory([
      _rule(TxnKind.expense, 1000, categoryId: 1),
      _rule(TxnKind.expense, 5000, categoryId: 2),
      _rule(TxnKind.expense, 500, categoryId: 1),
      _rule(TxnKind.expense, 700),
      _rule(TxnKind.expense, 9000, categoryId: 3, active: false),
      _rule(TxnKind.income, 9000, categoryId: 3),
    ]);
    expect([for (final s in slices) s.categoryId], [2, 1, null]);
    expect([for (final s in slices) s.monthlyCents], [5000, 1500, 700]);
  });

  test('filters match the pills', () {
    final bill = _rule(TxnKind.expense, 1, isBill: true);
    final income = _rule(TxnKind.income, 1, active: false);
    expect(matchesRecurringFilter(bill, RecurringFilter.costs), isTrue);
    expect(matchesRecurringFilter(bill, RecurringFilter.bills), isTrue);
    expect(matchesRecurringFilter(bill, RecurringFilter.paused), isFalse);
    expect(matchesRecurringFilter(income, RecurringFilter.income), isTrue);
    expect(matchesRecurringFilter(income, RecurringFilter.paused), isTrue);
    expect(matchesRecurringFilter(income, RecurringFilter.costs), isFalse);
  });

  test('days until is counted in calendar days', () {
    final now = DateTime(2026, 3, 28, 23, 30);
    expect(daysUntil(DateTime(2026, 3, 29), now), 1);
    expect(daysUntil(DateTime(2026, 3, 30, 1), now), 2);
    expect(daysUntil(DateTime(2026, 3, 27), now), -1);
  });

  group('repository', () {
    late AppDatabase db;
    late FinanceRepository repo;
    setUp(() {
      StorageGuardService.instance = _TestStorageGuard();
      db = AppDatabase(NativeDatabase.memory());
      repo = FinanceRepository(db);
    });
    tearDown(() async {
      StorageGuardService.instance.dispose();
      await db.close();
    });

    test('skipping moves the next run on without booking anything', () async {
      final id = await repo.createRecurring(
        RecurringRulesCompanion.insert(
          name: 'Gym',
          kind: TxnKind.expense,
          amountCents: 2999,
          cadence: Cadence.monthly,
          nextDue: DateTime(2026, 1, 31),
        ),
      );
      var rule = (await repo.watchRecurring().first).single;
      await repo.skipRecurring(rule);
      rule = (await repo.watchRecurring().first).single;
      expect(rule.id, id);
      expect(rule.nextDue, DateTime(2026, 2, 28));
      expect(await repo.watchTransactions().first, isEmpty);
    });

    test('a paused rule books nothing until it is resumed', () async {
      final id = await repo.createRecurring(
        RecurringRulesCompanion.insert(
          name: 'Rent',
          kind: TxnKind.expense,
          amountCents: 90000,
          cadence: Cadence.monthly,
          nextDue: DateTime(2026, 11, 1),
        ),
      );
      await repo.setRecurringActive(id, false);
      expect(await repo.applyDue(DateTime(2026, 12, 4)), 0);
      await repo.setRecurringActive(id, true);
      expect(await repo.applyDue(DateTime(2026, 12, 4)), 2);
    });

    test('editing an allocation rule keeps its id', () async {
      final potId = await repo.createPot(
        name: 'Holiday',
        colorValue: 0xFF2196F3,
        iconCodepoint: 0xe0b0,
      );
      final id = await repo.createAllocationRule(
        AllocationRulesCompanion.insert(
          potId: potId,
          mode: AllocMode.fixed,
          cadence: Cadence.monthly,
          nextDue: DateTime(2026, 12, 25),
          valueCents: const Value(5000),
        ),
      );
      await repo.updateAllocationRule(
        id,
        const AllocationRulesCompanion(
          mode: Value(AllocMode.percent),
          percentBps: Value(1500),
        ),
      );
      await repo.setAllocationActive(id, false);
      final rule = (await repo.watchAllocationRules().first).single;
      expect(rule.id, id);
      expect(rule.mode, AllocMode.percent);
      expect(rule.percentBps, 1500);
      expect(rule.active, isFalse);
    });
  });
}

class _TestStorageGuard extends StorageGuardService {
  @override
  void scheduleRefresh() {}
}
