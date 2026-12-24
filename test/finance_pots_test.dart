import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/finance/data/database.dart';
import 'package:luma/finance/finance_repository.dart';
import 'package:luma/finance/logic/finance_logic.dart';
import 'package:luma/finance/logic/money.dart';
import 'package:luma/finance/logic/planning.dart';
import 'package:luma/finance/logic/pots.dart';
import 'package:luma/storage/storage_guard.dart';

var _nextId = 1;

FinanceTransaction _txn(
  TxnKind kind,
  int cents,
  DateTime date, {
  int? potId,
}) => FinanceTransaction(
  id: _nextId++,
  kind: kind,
  amountCents: cents,
  date: date,
  potId: potId,
  createdAt: date,
);

Pot _pot(int id, {int? goal, DateTime? goalDate, int sortOrder = 0}) => Pot(
  id: id,
  name: 'Pot $id',
  colorValue: 0,
  iconCodepoint: 0,
  sortOrder: sortOrder,
  goalCents: goal,
  goalDate: goalDate,
);

void main() {
  final now = DateTime(2026, 12, 15);

  group('potActivity', () {
    test('splits this month into money in and money out', () {
      final txns = [
        _txn(TxnKind.allocation, 10000, DateTime(2026, 12, 2), potId: 1),
        _txn(TxnKind.income, 2000, DateTime(2026, 12, 3), potId: 1),
        _txn(TxnKind.expense, 1500, DateTime(2026, 12, 4), potId: 1),
        _txn(TxnKind.allocation, -3000, DateTime(2026, 12, 5), potId: 1),
        _txn(TxnKind.allocation, 9999, DateTime(2026, 12, 5), potId: 2),
        _txn(TxnKind.allocation, 5000, DateTime(2026, 11, 20), potId: 1),
      ];
      final a = potActivity(1, txns, now);
      expect(a.inThisMonthCents, 12000);
      expect(a.outThisMonthCents, 4500);
    });

    test('pace averages the last 90 days per 30 days', () {
      final txns = [
        _txn(TxnKind.allocation, 9000, DateTime(2026, 10, 1), potId: 1),
        _txn(TxnKind.allocation, 9000, DateTime(2026, 11, 1), potId: 1),
        _txn(TxnKind.allocation, 9000, DateTime(2026, 12, 1), potId: 1),
        _txn(TxnKind.allocation, 50000, DateTime(2026, 6, 1), potId: 1),
        _txn(TxnKind.allocation, 7000, DateTime(2027, 1, 1), potId: 1),
      ];
      expect(potActivity(1, txns, now).monthlyPaceCents, 9000);
    });

    test('a shrinking pot has a negative pace', () {
      final txns = [
        _txn(TxnKind.expense, 3000, DateTime(2026, 12, 1), potId: 1),
      ];
      expect(potActivity(1, txns, now).monthlyPaceCents, -1000);
    });
  });

  group('goal projection', () {
    final goal = goalProgress(
      _pot(1, goal: 100000, goalDate: DateTime(2027, 12, 1)),
      40000,
      now,
    )!;

    test('projects the month the remainder is covered', () {
      expect(projectedGoalDate(goal, 10000, now), DateTime(2027, 6, 1));
      expect(projectedGoalDate(goal, 7000, now), DateTime(2027, 9, 1));
    });

    test('no projection without growth or once reached', () {
      expect(projectedGoalDate(goal, 0, now), isNull);
      expect(projectedGoalDate(goal, -500, now), isNull);
      final reached = goalProgress(_pot(1, goal: 100), 100, now)!;
      expect(projectedGoalDate(reached, 1000, now), isNull);
    });

    test('on pace compares the projection with the goal month', () {
      expect(onPaceForGoal(goal, 10000, now), isTrue);
      expect(onPaceForGoal(goal, 5000, now), isTrue);
      expect(onPaceForGoal(goal, 4000, now), isFalse);
      expect(onPaceForGoal(goal, 0, now), isFalse);
      final undated = goalProgress(_pot(1, goal: 100000), 0, now)!;
      expect(onPaceForGoal(undated, 1000, now), isNull);
    });
  });

  test('summarizePots counts each pot only up to its goal', () {
    final pots = [
      _pot(1, goal: 10000),
      _pot(2, goal: 20000),
      _pot(3),
    ];
    final balances = {1: 15000, 2: 5000, 3: 7000};
    final s = summarizePots(pots, (id) => balances[id] ?? 0);
    expect(s.totalCents, 27000);
    expect(s.goalTotalCents, 30000);
    expect(s.goalSavedCents, 15000);
    expect(s.goalsReached, 1);
    expect(s.goalCount, 2);
    expect(s.goalFraction, 0.5);
  });

  test('reorderedPotIds moves one place and stops at the ends', () {
    final pots = [_pot(1), _pot(2), _pot(3)];
    expect(reorderedPotIds(pots, 2, -1), [2, 1, 3]);
    expect(reorderedPotIds(pots, 2, 1), [1, 3, 2]);
    expect(reorderedPotIds(pots, 1, -1), [1, 2, 3]);
    expect(reorderedPotIds(pots, 3, 1), [1, 2, 3]);
  });

  test('allocationAmountText shows the direction', () {
    expect(const FinanceMoney().allocationAmountText(5000), startsWith('→'));
    expect(const FinanceMoney().allocationAmountText(-5000), startsWith('←'));
    expect(const FinanceMoney().allocationAmountText(-5000), isNot(contains('-')));
  });

  group('repository', () {
    late AppDatabase db;
    late FinanceRepository repo;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      repo = FinanceRepository(db);
      StorageGuardService.instance = StorageGuardService();
    });
    tearDown(() async {
      StorageGuardService.instance.dispose();
      await db.close();
    });

    Future<Balances> balances() async =>
        computeBalances(await db.select(db.financeTransactions).get());

    test(
      'withdraw returns money to the main balance and records the reason',
      () async {
        final pot = await repo.createPot(
          name: 'Holiday',
          colorValue: 0,
          iconCodepoint: 0,
        );
        await repo.addTransaction(
          kind: TxnKind.income,
          amountCents: 50000,
          date: DateTime.now(),
        );
        await repo.allocateToPot(pot, 20000);
        await repo.withdrawFromPot(pot, 5000, reason: '  Train tickets  ');
        final txns = await db.select(db.financeTransactions).get();
        final withdrawal = txns.singleWhere((t) => t.amountCents < 0);
        expect(withdrawal.note, 'Train tickets');
        final b = computeBalances(txns);
        expect(b.balanceForPot(pot), 15000);
        expect(b.mainCents, 35000);
        expect(b.totalCents, 50000);
      },
    );

    test(
      'withdraw rejects a blank reason before recording a transaction',
      () async {
        final pot = await repo.createPot(
          name: 'Holiday',
          colorValue: 0,
          iconCodepoint: 0,
        );
        await repo.allocateToPot(pot, 20000);

        expect(
          () => repo.withdrawFromPot(pot, 5000, reason: ' \t '),
          throwsArgumentError,
        );
        expect((await balances()).balanceForPot(pot), 20000);
      },
    );

    test('transfer moves money between pots, main untouched', () async {
      final a = await repo.createPot(name: 'A', colorValue: 0, iconCodepoint: 0);
      final c = await repo.createPot(name: 'C', colorValue: 0, iconCodepoint: 0);
      await repo.addTransaction(
        kind: TxnKind.income,
        amountCents: 30000,
        date: DateTime.now(),
      );
      await repo.allocateToPot(a, 10000);
      await repo.transferBetweenPots(
        fromPotId: a,
        toPotId: c,
        amountCents: 4000,
        fromName: 'A',
        toName: 'C',
      );
      final b = await balances();
      expect(b.balanceForPot(a), 6000);
      expect(b.balanceForPot(c), 4000);
      expect(b.mainCents, 20000);
      final notes = (await db.select(db.financeTransactions).get())
          .map((t) => t.note)
          .toList();
      expect(notes, contains('Moved to C'));
      expect(notes, contains('Moved from A'));
    });

    test('reorderPots rewrites the sort order', () async {
      final ids = [
        for (final n in ['A', 'B', 'C'])
          await repo.createPot(name: n, colorValue: 0, iconCodepoint: 0),
      ];
      final pots = await repo.allPots();
      await repo.reorderPots(reorderedPotIds(pots, ids[2], -1));
      final names = (await repo.allPots()).map((p) => p.name).toList();
      expect(names, ['A', 'C', 'B']);
    });
  });
}
