import '../data/database.dart';
import 'finance_logic.dart';

/// What one occurrence of [amountCents] at [cadence] costs per month on
/// average: a weekly amount lands 52 times a year, not 4 times a month.
int monthlyEquivalentCents(int amountCents, Cadence cadence) =>
    switch (cadence) {
      Cadence.monthly => amountCents,
      Cadence.weekly => (amountCents * 52 / 12).round(),
    };

/// What [amountCents] at [cadence] adds up to over a year.
int yearlyCents(int amountCents, Cadence cadence) => switch (cadence) {
  Cadence.monthly => amountCents * 12,
  Cadence.weekly => amountCents * 52,
};

/// Monthly totals of the active rules, for the tiles above the lists.
class RecurringSummary {
  const RecurringSummary({
    required this.incomeMonthlyCents,
    required this.costsMonthlyCents,
    required this.toPotsMonthlyCents,
    required this.percentRuleCount,
    required this.billCount,
    required this.pausedCount,
  });

  final int incomeMonthlyCents;
  final int costsMonthlyCents;

  /// Fixed-amount distribution rules only: a percentage rule's size depends
  /// on the balance on the day it runs, so it is counted in
  /// [percentRuleCount] instead.
  final int toPotsMonthlyCents;
  final int percentRuleCount;
  final int billCount;
  final int pausedCount;

  /// Income left after fixed costs and fixed distributions.
  int get leftOverMonthlyCents =>
      incomeMonthlyCents - costsMonthlyCents - toPotsMonthlyCents;

  /// Share of fixed income that fixed costs take, 0 when there is no income.
  double get costShareOfIncome => incomeMonthlyCents <= 0
      ? 0
      : (costsMonthlyCents / incomeMonthlyCents).clamp(0.0, 1.0);
}

RecurringSummary summarizeRecurring(
  Iterable<RecurringRule> rules,
  Iterable<AllocationRule> allocations,
) {
  var income = 0;
  var costs = 0;
  var toPots = 0;
  var percent = 0;
  var bills = 0;
  var paused = 0;
  for (final r in rules) {
    if (!r.active) {
      paused++;
      continue;
    }
    final monthly = monthlyEquivalentCents(r.amountCents, r.cadence);
    switch (r.kind) {
      case TxnKind.income:
        income += monthly;
      case TxnKind.expense:
        costs += monthly;
        if (r.isBill) bills++;
      case TxnKind.allocation:
        break;
    }
  }
  for (final a in allocations) {
    if (!a.active) {
      paused++;
      continue;
    }
    if (a.mode == AllocMode.fixed) {
      toPots += monthlyEquivalentCents(a.valueCents, a.cadence);
    } else {
      percent++;
    }
  }
  return RecurringSummary(
    incomeMonthlyCents: income,
    costsMonthlyCents: costs,
    toPotsMonthlyCents: toPots,
    percentRuleCount: percent,
    billCount: bills,
    pausedCount: paused,
  );
}

/// How many ledger entries "Apply due now" would create at [now], before any
/// percentage rule turns out to be zero.
int dueNowCount(
  Iterable<RecurringRule> rules,
  Iterable<AllocationRule> allocations,
  DateTime now,
) {
  var n = 0;
  for (final r in rules) {
    if (r.active) n += dueOccurrences(r.nextDue, r.cadence, now).length;
  }
  for (final a in allocations) {
    if (a.active) n += dueOccurrences(a.nextDue, a.cadence, now).length;
  }
  return n;
}

/// The filter pills above the fixed costs & income list.
enum RecurringFilter { all, costs, income, bills, paused }

bool matchesRecurringFilter(RecurringRule r, RecurringFilter filter) =>
    switch (filter) {
      RecurringFilter.all => true,
      RecurringFilter.costs => r.kind == TxnKind.expense,
      RecurringFilter.income => r.kind == TxnKind.income,
      RecurringFilter.bills => r.isBill,
      RecurringFilter.paused => !r.active,
    };

/// One upcoming run of a recurring rule or a distribution rule.
class UpcomingItem {
  const UpcomingItem({
    required this.date,
    required this.kind,
    this.rule,
    this.allocation,
    this.amountCents,
    this.percentBps,
  });

  final DateTime date;
  final TxnKind kind;
  final RecurringRule? rule;
  final AllocationRule? allocation;

  /// Positive magnitude; null for a percentage distribution, whose size is
  /// only known on the day it runs.
  final int? amountCents;
  final int? percentBps;

  int? get potId => rule?.potId ?? allocation?.potId;

  /// Effect on the main balance when the rule is not tied to a pot, or on
  /// the pot when it is. Zero for a percentage distribution.
  int get signedCents {
    final amount = amountCents ?? 0;
    return kind == TxnKind.income ? amount : -amount;
  }
}

/// Every run of the active rules from today through [days] days ahead,
/// soonest first. Overdue runs are shown on today, because that is when the
/// app will book them.
List<UpcomingItem> upcomingOccurrences({
  required Iterable<RecurringRule> rules,
  required Iterable<AllocationRule> allocations,
  required DateTime now,
  int days = 30,
}) {
  final start = DateTime(now.year, now.month, now.day);
  final end = start.add(Duration(days: days));
  final items = <UpcomingItem>[];

  Iterable<DateTime> dates(DateTime nextDue, Cadence cadence) sync* {
    var due = DateTime(nextDue.year, nextDue.month, nextDue.day);
    var safety = 0;
    while (!due.isAfter(end) && safety < 600) {
      yield due.isBefore(start) ? start : due;
      due = advanceDate(due, cadence);
      safety++;
    }
  }

  for (final r in rules) {
    if (!r.active) continue;
    for (final d in dates(r.nextDue, r.cadence)) {
      items.add(
        UpcomingItem(
          date: d,
          kind: r.kind,
          rule: r,
          amountCents: r.amountCents,
        ),
      );
    }
  }
  for (final a in allocations) {
    if (!a.active) continue;
    for (final d in dates(a.nextDue, a.cadence)) {
      items.add(
        UpcomingItem(
          date: d,
          kind: TxnKind.allocation,
          allocation: a,
          amountCents: a.mode == AllocMode.fixed ? a.valueCents : null,
          percentBps: a.mode == AllocMode.percent ? a.percentBps : null,
        ),
      );
    }
  }
  items.sort((a, b) {
    final byDate = a.date.compareTo(b.date);
    if (byDate != 0) return byDate;
    return _kindOrder(a.kind).compareTo(_kindOrder(b.kind));
  });
  return items;
}

int _kindOrder(TxnKind k) => switch (k) {
  TxnKind.income => 0,
  TxnKind.expense => 1,
  TxnKind.allocation => 2,
};

/// Money in and out across a list of [UpcomingItem]s. Distributions only
/// move money between the main balance and a pot, so they count in neither.
({int inCents, int outCents}) upcomingTotals(Iterable<UpcomingItem> items) {
  var inCents = 0;
  var outCents = 0;
  for (final i in items) {
    if (i.kind == TxnKind.income) inCents += i.amountCents ?? 0;
    if (i.kind == TxnKind.expense) outCents += i.amountCents ?? 0;
  }
  return (inCents: inCents, outCents: outCents);
}

/// One slice of the fixed-costs breakdown. [categoryId] is null for costs
/// without a category.
class CostSlice {
  const CostSlice(this.categoryId, this.monthlyCents);
  final int? categoryId;
  final int monthlyCents;
}

/// Monthly fixed costs per category, biggest first.
List<CostSlice> fixedCostsByCategory(Iterable<RecurringRule> rules) {
  final totals = <int?, int>{};
  for (final r in rules) {
    if (!r.active || r.kind != TxnKind.expense) continue;
    totals[r.categoryId] =
        (totals[r.categoryId] ?? 0) +
        monthlyEquivalentCents(r.amountCents, r.cadence);
  }
  final slices = [
    for (final e in totals.entries)
      if (e.value > 0) CostSlice(e.key, e.value),
  ]..sort((a, b) => b.monthlyCents.compareTo(a.monthlyCents));
  return slices;
}

/// Whole days from [now]'s date to [due]'s date; negative when overdue.
int daysUntil(DateTime due, DateTime now) => DateTime.utc(
  due.year,
  due.month,
  due.day,
).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
