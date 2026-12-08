import '../../../../finance/data/database.dart';

/// How often a grocery list's budget resets.
enum GroceryBudgetPeriod {
  week,
  month;

  static GroceryBudgetPeriod? parse(String? value) {
    for (final p in values) {
      if (p.name == value) return p;
    }
    return null;
  }
}

/// What the budget_period column holds for a budget that follows the pot's
/// income instead of a typed amount.
const groceryBudgetFromPotColumn = 'pot';

/// A grocery list linked to a Finance pot, with a spending cap per period.
/// With [fromPotIncome] the cap is not typed in but worked out from the
/// money that flows into the pot, as a weekly budget; [budgetCents] and
/// [period] are then unused.
class GroceryBudget {
  const GroceryBudget({
    required this.potId,
    required this.budgetCents,
    required this.period,
  }) : fromPotIncome = false;

  const GroceryBudget.fromPot(this.potId)
    : budgetCents = 0,
      period = GroceryBudgetPeriod.week,
      fromPotIncome = true;

  final int potId;
  final int budgetCents;
  final GroceryBudgetPeriod period;
  final bool fromPotIncome;

  /// The value stored in the budget_period column.
  String get periodColumn =>
      fromPotIncome ? groceryBudgetFromPotColumn : period.name;

  /// The budget that applies right now: itself for a typed amount, or a
  /// weekly budget of [income] for one that follows the pot. Null when it
  /// follows the pot and nothing flows into it regularly.
  GroceryBudget? resolve(PotIncome? income) {
    if (!fromPotIncome) return this;
    if (income == null || income.weeklyCents <= 0) return null;
    return GroceryBudget(
      potId: potId,
      budgetCents: income.weeklyCents,
      period: GroceryBudgetPeriod.week,
    );
  }

  /// The budget stored on a list row, or null when the list has none or the
  /// stored fields are incomplete.
  static GroceryBudget? fromColumns(
    int? potId,
    int? budgetCents,
    String? period,
  ) {
    if (potId != null && period == groceryBudgetFromPotColumn) {
      return GroceryBudget.fromPot(potId);
    }
    final parsed = GroceryBudgetPeriod.parse(period);
    if (potId == null || budgetCents == null || parsed == null) return null;
    return GroceryBudget(
      potId: potId,
      budgetCents: budgetCents,
      period: parsed,
    );
  }
}

/// The current period as a half-open range: weeks start on Monday, months
/// on the 1st, both at local midnight.
({DateTime start, DateTime end}) budgetPeriodRange(
  GroceryBudgetPeriod period,
  DateTime now,
) {
  switch (period) {
    case GroceryBudgetPeriod.week:
      final today = DateTime(now.year, now.month, now.day);
      final start = DateTime(
        today.year,
        today.month,
        today.day - (today.weekday - 1),
      );
      return (
        start: start,
        end: DateTime(start.year, start.month, start.day + 7),
      );
    case GroceryBudgetPeriod.month:
      return (
        start: DateTime(now.year, now.month),
        end: DateTime(now.year, now.month + 1),
      );
  }
}

/// Where a linked list stands against its budget this period.
class GroceryBudgetStatus {
  const GroceryBudgetStatus({
    required this.budgetCents,
    required this.spentCents,
    required this.listCents,
    required this.potBalanceCents,
  });

  final int budgetCents;

  /// Expenses paid from the pot so far this period.
  final int spentCents;

  /// What the list currently adds up to.
  final int listCents;

  final int potBalanceCents;

  int get leftCents => budgetCents - spentCents;

  /// Budget left once this list is bought; negative when it doesn't fit.
  int get leftAfterListCents => leftCents - listCents;

  bool get listFits => leftAfterListCents >= 0;

  /// Whether the pot itself holds enough to pay for the list.
  bool get potCoversList => potBalanceCents >= listCents;

  /// Share of the budget used by what's spent plus this list, 0..1+.
  double get usedFraction => budgetCents <= 0
      ? (spentCents + listCents > 0 ? 1 : 0)
      : (spentCents + listCents) / budgetCents;
}

/// Sums the expenses booked on [potId] within the current [budget] period.
/// Withdrawals and transfers (negative allocations) move money but aren't
/// spending, so they don't count.
int potSpentInPeriod(
  Iterable<FinanceTransaction> txns,
  int potId,
  GroceryBudgetPeriod period,
  DateTime now,
) {
  final range = budgetPeriodRange(period, now);
  var total = 0;
  for (final t in txns) {
    if (t.kind != TxnKind.expense || t.potId != potId) continue;
    if (t.date.isBefore(range.start) || !t.date.isBefore(range.end)) continue;
    total += t.amountCents;
  }
  return total;
}

/// The regular money going into one pot, from Finance's distribution rules
/// and from recurring income booked straight onto it.
class PotIncome {
  const PotIncome({
    required this.weeklyInCents,
    required this.monthlyInCents,
    required this.percentRules,
  });

  /// Fixed amounts that arrive every week.
  final int weeklyInCents;

  /// Fixed amounts that arrive every month.
  final int monthlyInCents;

  /// Percentage distributions into the pot. Their size depends on the
  /// balance on the day they run, so they can't be part of the budget.
  final int percentRules;

  /// A monthly amount is split evenly over four weeks; a weekly amount is
  /// the week's budget as it is.
  int get weeklyCents => weeklyInCents + monthlyInCents ~/ 4;

  bool get isEmpty => weeklyInCents <= 0 && monthlyInCents <= 0;
}

/// Adds up the active rules that put a fixed amount into [potId] on a
/// schedule.
PotIncome potIncome(
  int potId,
  Iterable<RecurringRule> recurring,
  Iterable<AllocationRule> allocations,
) {
  var weekly = 0;
  var monthly = 0;
  var percent = 0;
  void add(int cents, Cadence cadence) {
    if (cents <= 0) return;
    switch (cadence) {
      case Cadence.weekly:
        weekly += cents;
      case Cadence.monthly:
        monthly += cents;
    }
  }

  for (final a in allocations) {
    if (!a.active || a.potId != potId) continue;
    if (a.mode == AllocMode.fixed) {
      add(a.valueCents, a.cadence);
    } else if (a.percentBps > 0) {
      percent++;
    }
  }
  for (final r in recurring) {
    if (!r.active || r.potId != potId || r.kind != TxnKind.income) continue;
    add(r.amountCents, r.cadence);
  }
  return PotIncome(
    weeklyInCents: weekly,
    monthlyInCents: monthly,
    percentRules: percent,
  );
}

/// Euros as a grocery list holds them, rounded to whole cents.
int euroToCents(double euros) => (euros * 100).round();

/// Reads a typed euro amount ("80", "80,50", "€ 1.234,5", "80.5") as cents,
/// or null when it isn't a positive amount.
int? parseEuroCents(String input) {
  var s = input.replaceAll(RegExp(r'[€\s]'), '');
  if (s.isEmpty) return null;
  final comma = s.lastIndexOf(',');
  final dot = s.lastIndexOf('.');
  final decimalAt = comma > dot ? comma : dot;
  if (decimalAt >= 0 && s.length - decimalAt - 1 <= 2) {
    final whole = s.substring(0, decimalAt).replaceAll(RegExp(r'[.,]'), '');
    s = '$whole.${s.substring(decimalAt + 1)}';
  } else {
    s = s.replaceAll(RegExp(r'[.,]'), '');
  }
  final value = double.tryParse(s);
  if (value == null || value <= 0) return null;
  return (value * 100).round();
}
