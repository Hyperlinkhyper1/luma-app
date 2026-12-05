import '../../finance/data/database.dart';

/// How far [now] is through the current day, week, month and year, each as a
/// fraction from 0 to 1. [firstDayOfWeekIndex] follows
/// `MaterialLocalizations.firstDayOfWeekIndex`: 0 is Sunday, 1 is Monday.
({double day, double week, double month, double year}) periodProgress(
  DateTime now, {
  int firstDayOfWeekIndex = 1,
}) {
  double through(DateTime start, DateTime end) {
    final total = end.difference(start).inSeconds;
    if (total <= 0) return 0;
    return (now.difference(start).inSeconds / total).clamp(0.0, 1.0);
  }

  final today = DateTime(now.year, now.month, now.day);
  final weekday = now.weekday % 7;
  final back = (weekday - firstDayOfWeekIndex + 7) % 7;
  final weekStart = DateTime(now.year, now.month, now.day - back);
  return (
    day: through(today, DateTime(now.year, now.month, now.day + 1)),
    week: through(
      weekStart,
      DateTime(weekStart.year, weekStart.month, weekStart.day + 7),
    ),
    month: through(
      DateTime(now.year, now.month),
      DateTime(now.year, now.month + 1),
    ),
    year: through(DateTime(now.year), DateTime(now.year + 1)),
  );
}

/// Whole calendar days from [now] to [target]: positive ahead, negative past.
int daysUntil(DateTime target, DateTime now) {
  final from = DateTime.utc(now.year, now.month, now.day);
  final to = DateTime.utc(target.year, target.month, target.day);
  return to.difference(from).inDays;
}

/// The leading blank cells before day one when a month grid starts its weeks
/// on [firstDayOfWeekIndex] (0 Sunday … 6 Saturday).
int monthGridOffset(int year, int month, int firstDayOfWeekIndex) =>
    (DateTime(year, month).weekday % 7 - firstDayOfWeekIndex + 7) % 7;

class CashFlowMonth {
  const CashFlowMonth(this.month, this.incomeCents, this.spendingCents);
  final DateTime month;
  final int incomeCents;
  final int spendingCents;
}

/// Income and spending per calendar month for the last [months] months,
/// oldest first, ending with the month [now] is in. Allocations into pots
/// move money around rather than in or out, so they are left out.
List<CashFlowMonth> monthlyCashFlow(
  Iterable<FinanceTransaction> txns,
  DateTime now, {
  int months = 6,
}) {
  final income = List.filled(months, 0);
  final spending = List.filled(months, 0);
  final last = now.year * 12 + now.month - 1;
  for (final t in txns) {
    final index = months - 1 - (last - (t.date.year * 12 + t.date.month - 1));
    if (index < 0 || index >= months) continue;
    switch (t.kind) {
      case TxnKind.income:
        income[index] += t.amountCents;
      case TxnKind.expense:
        spending[index] += t.amountCents;
      case TxnKind.allocation:
        break;
    }
  }
  return [
    for (var i = 0; i < months; i++)
      CashFlowMonth(
        DateTime(now.year, now.month - (months - 1 - i)),
        income[i],
        spending[i],
      ),
  ];
}

/// This month's spending per category, largest first. Spending without a
/// category is grouped under a null key.
List<MapEntry<int?, int>> spendingByCategory(
  Iterable<FinanceTransaction> txns,
  DateTime now,
) {
  final totals = <int?, int>{};
  for (final t in txns) {
    if (t.kind != TxnKind.expense ||
        t.date.year != now.year ||
        t.date.month != now.month) {
      continue;
    }
    totals[t.categoryId] = (totals[t.categoryId] ?? 0) + t.amountCents;
  }
  return totals.entries.where((e) => e.value > 0).toList()
    ..sort((a, b) => b.value.compareTo(a.value));
}
