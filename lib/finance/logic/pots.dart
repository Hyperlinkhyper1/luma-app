import '../data/database.dart';
import 'planning.dart';

/// Signed effect of one ledger entry on the pot it belongs to. An allocation
/// with a negative amount is money taken back out of the pot.
int potDeltaCents(FinanceTransaction t) => switch (t.kind) {
  TxnKind.allocation => t.amountCents,
  TxnKind.income => t.amountCents,
  TxnKind.expense => -t.amountCents,
};

/// How money has moved through one pot recently.
class PotActivity {
  const PotActivity({
    required this.inThisMonthCents,
    required this.outThisMonthCents,
    required this.monthlyPaceCents,
  });

  /// Money put into the pot since the first of this month.
  final int inThisMonthCents;

  /// Money spent or taken out of the pot since the first of this month, as a
  /// positive amount.
  final int outThisMonthCents;

  /// Average net change per month over the last [potPaceDays] days. Negative
  /// when the pot is shrinking.
  final int monthlyPaceCents;
}

/// The window the saving pace is averaged over.
const potPaceDays = 90;

PotActivity potActivity(
  int potId,
  Iterable<FinanceTransaction> txns,
  DateTime now,
) {
  final monthStart = DateTime(now.year, now.month);
  final paceStart = DateTime(
    now.year,
    now.month,
    now.day,
  ).subtract(const Duration(days: potPaceDays));
  var inMonth = 0;
  var outMonth = 0;
  var paceNet = 0;
  for (final t in txns) {
    if (t.potId != potId || t.date.isAfter(now)) continue;
    final delta = potDeltaCents(t);
    if (!t.date.isBefore(monthStart)) {
      if (delta >= 0) {
        inMonth += delta;
      } else {
        outMonth -= delta;
      }
    }
    if (!t.date.isBefore(paceStart)) paceNet += delta;
  }
  return PotActivity(
    inThisMonthCents: inMonth,
    outThisMonthCents: outMonth,
    monthlyPaceCents: (paceNet * 30 / potPaceDays).round(),
  );
}

/// When the goal is reached at [monthlyPaceCents] per month, counted from
/// [now]. Null when it is already reached or the pace never gets there.
DateTime? projectedGoalDate(
  GoalProgress progress,
  int monthlyPaceCents,
  DateTime now,
) {
  if (progress.reached || monthlyPaceCents <= 0) return null;
  final months =
      (progress.remainingCents + monthlyPaceCents - 1) ~/ monthlyPaceCents;
  if (months > 1200) return null;
  return DateTime(now.year, now.month + months, 1);
}

/// Whether the current pace reaches the goal by its date. Null when the goal
/// has no date or is already reached.
bool? onPaceForGoal(GoalProgress progress, int monthlyPaceCents, DateTime now) {
  final due = progress.goalDate;
  if (due == null || progress.reached) return null;
  final projected = projectedGoalDate(progress, monthlyPaceCents, now);
  if (projected == null) return false;
  return !projected.isAfter(DateTime(due.year, due.month, 1));
}

/// Totals across every pot, for the summary above the grid.
class PotsSummary {
  const PotsSummary({
    required this.totalCents,
    required this.goalSavedCents,
    required this.goalTotalCents,
    required this.goalsReached,
    required this.goalCount,
  });

  final int totalCents;

  /// Saved towards goals, counting each pot only up to its own goal.
  final int goalSavedCents;
  final int goalTotalCents;
  final int goalsReached;
  final int goalCount;

  double get goalFraction => goalTotalCents <= 0
      ? 0
      : (goalSavedCents / goalTotalCents).clamp(0.0, 1.0);
}

PotsSummary summarizePots(List<Pot> pots, int Function(int potId) balanceOf) {
  var total = 0;
  var saved = 0;
  var goals = 0;
  var reached = 0;
  var count = 0;
  for (final p in pots) {
    final balance = balanceOf(p.id);
    total += balance;
    final goal = p.goalCents;
    if (goal == null || goal <= 0) continue;
    count++;
    goals += goal;
    saved += balance.clamp(0, goal);
    if (balance >= goal) reached++;
  }
  return PotsSummary(
    totalCents: total,
    goalSavedCents: saved,
    goalTotalCents: goals,
    goalsReached: reached,
    goalCount: count,
  );
}

/// Ids of [pots] after moving [potId] one place earlier (negative [by]) or
/// later (positive [by]). Unchanged when it is already at that end.
List<int> reorderedPotIds(List<Pot> pots, int potId, int by) {
  final ids = [for (final p in pots) p.id];
  final from = ids.indexOf(potId);
  if (from < 0) return ids;
  final to = (from + by).clamp(0, ids.length - 1);
  if (to == from) return ids;
  ids.removeAt(from);
  ids.insert(to, potId);
  return ids;
}
