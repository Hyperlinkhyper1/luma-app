import '../../l10n/current_l.dart';
import '../data/database.dart';
import 'finance_logic.dart';

// ---- Subscription detector --------------------------------------------------

/// A charge that repeats on a steady schedule but isn't tracked as a
/// recurring rule yet.
class SubscriptionCandidate {
  const SubscriptionCandidate({
    required this.key,
    required this.name,
    required this.amountCents,
    required this.cadence,
    required this.lastDate,
    required this.occurrences,
    this.merchantId,
    this.categoryId,
  });

  /// Stable identity used to remember a dismissal ("m:12" or "n:netflix").
  final String key;
  final String name;

  /// The most recent charge, which is what the next one will likely cost.
  final int amountCents;
  final Cadence cadence;
  final DateTime lastDate;
  final int occurrences;
  final int? merchantId;
  final int? categoryId;

  DateTime get nextDue => advanceDate(lastDate, cadence);
}

/// Scans expenses for charges that repeat weekly or monthly at a similar
/// amount and are still running, skipping anything an existing recurring
/// rule already covers and any key in [dismissed].
///
/// Charges are grouped by merchant, or by their note when they have none
/// (digits stripped, so "Order 1234" and "Order 5678" group together).
List<SubscriptionCandidate> detectSubscriptions({
  required Iterable<FinanceTransaction> txns,
  required Iterable<RecurringRule> rules,
  required Map<int, String> merchantNames,
  required DateTime now,
  Set<String> dismissed = const {},
}) {
  final trackedMerchants = {
    for (final r in rules)
      if (r.merchantId != null) r.merchantId!,
  };
  final trackedNames = {for (final r in rules) _normalize(r.name)};

  final groups = <String, List<FinanceTransaction>>{};
  final since = now.subtract(const Duration(days: 400));
  for (final t in txns) {
    if (t.kind != TxnKind.expense || t.date.isBefore(since)) continue;
    // Entries a rule booked carry the rule's name as their note.
    if (t.note != null && trackedNames.contains(_normalize(t.note!))) continue;
    final String key;
    if (t.merchantId != null) {
      if (trackedMerchants.contains(t.merchantId)) continue;
      key = 'm:${t.merchantId}';
    } else {
      final n = _normalize(t.note ?? '');
      if (n.isEmpty) continue;
      key = 'n:$n';
    }
    groups.putIfAbsent(key, () => []).add(t);
  }

  final found = <SubscriptionCandidate>[];
  groups.forEach((key, list) {
    if (dismissed.contains(key)) return;
    list.sort((a, b) => a.date.compareTo(b.date));
    // One charge per day: a split payment isn't a second occurrence.
    final daily = <FinanceTransaction>[];
    for (final t in list) {
      if (daily.isNotEmpty && _sameDay(daily.last.date, t.date)) continue;
      daily.add(t);
    }
    if (daily.length < 3) return;

    final gaps = [
      for (var i = 1; i < daily.length; i++)
        _dayDiff(daily[i - 1].date, daily[i].date),
    ];
    final medianGap = _median(gaps);
    final Cadence cadence;
    final int minGap, maxGap;
    if (medianGap >= 6 && medianGap <= 8) {
      cadence = Cadence.weekly;
      minGap = 5;
      maxGap = 9;
      if (daily.length < 4) return;
    } else if (medianGap >= 26 && medianGap <= 35) {
      cadence = Cadence.monthly;
      minGap = 24;
      maxGap = 38;
    } else {
      return;
    }
    final steady = gaps.where((g) => g >= minGap && g <= maxGap).length;
    if (steady < gaps.length * 0.75) return;

    final amounts = [for (final t in daily) t.amountCents];
    final medianAmount = _median(amounts);
    final similar = amounts
        .where((a) => (a - medianAmount).abs() <= medianAmount * 0.15)
        .length;
    if (similar < amounts.length * 0.75) return;

    // A subscription that stopped charging has been cancelled.
    final last = daily.last;
    if (_dayDiff(last.date, now) > medianGap * 1.6) return;

    final merchantId = last.merchantId;
    found.add(
      SubscriptionCandidate(
        key: key,
        name: merchantId != null
            ? merchantNames[merchantId] ?? currentL.financeUnknownMerchant
            : last.note!.trim(),
        amountCents: last.amountCents,
        cadence: cadence,
        lastDate: DateTime(last.date.year, last.date.month, last.date.day),
        occurrences: daily.length,
        merchantId: merchantId,
        categoryId: last.categoryId,
      ),
    );
  });
  found.sort((a, b) => b.amountCents.compareTo(a.amountCents));
  return found;
}

String _normalize(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'[0-9]'), '')
    .replaceAll(RegExp(r'[^a-zÀ-ɏ]+'), ' ')
    .trim();

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

int _dayDiff(DateTime a, DateTime b) => DateTime.utc(
  b.year,
  b.month,
  b.day,
).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

int _median(List<int> values) {
  final sorted = [...values]..sort();
  return sorted[sorted.length ~/ 2];
}

// ---- Period reports ---------------------------------------------------------

/// Whether a report covers one month or one whole year.
enum ReportSpan { month, year }

/// A calendar month or year.
class ReportPeriod {
  ReportPeriod(this.span, DateTime anchor)
    : start = span == ReportSpan.month
          ? DateTime(anchor.year, anchor.month, 1)
          : DateTime(anchor.year, 1, 1);

  final ReportSpan span;
  final DateTime start;

  DateTime get end => span == ReportSpan.month
      ? DateTime(start.year, start.month + 1, 1)
      : DateTime(start.year + 1, 1, 1);

  ReportPeriod get previous => ReportPeriod(
    span,
    span == ReportSpan.month
        ? DateTime(start.year, start.month - 1, 1)
        : DateTime(start.year - 1, 1, 1),
  );

  ReportPeriod get next => ReportPeriod(span, end);

  bool contains(DateTime d) => !d.isBefore(start) && d.isBefore(end);

  /// How many slices the pace chart cuts this period into: one per day of
  /// the month, or one per month of the year.
  int get bucketCount => span == ReportSpan.month
      ? DateTime(start.year, start.month + 1, 0).day
      : 12;

  /// The slice [d] falls in; only meaningful when [contains] is true.
  int bucketOf(DateTime d) =>
      span == ReportSpan.month ? d.day - 1 : d.month - 1;

  /// Slices that have begun by [now]: none before the period, all after it.
  int elapsedBuckets(DateTime now) {
    if (now.isBefore(start)) return 0;
    if (!now.isBefore(end)) return bucketCount;
    return bucketOf(now) + 1;
  }

  /// Calendar days in the whole period.
  int get dayCount => _dayDiff(start, end);

  /// Calendar days of the period that have begun by [now], today included.
  int elapsedDays(DateTime now) {
    if (now.isBefore(start)) return 0;
    final stop = now.isBefore(end)
        ? DateTime(now.year, now.month, now.day + 1)
        : end;
    return _dayDiff(start, stop);
  }

  @override
  bool operator ==(Object other) =>
      other is ReportPeriod && other.span == span && other.start == start;

  @override
  int get hashCode => Object.hash(span, start);
}

/// Spending on one merchant (or free-text payee) within a period.
class MerchantTotal {
  const MerchantTotal(this.name, this.cents, this.count);
  final String name;
  final int cents;
  final int count;
}

/// Income, spending and where it went for one [ReportPeriod]. Allocations
/// only move money between the user's own balances, so they are neither.
class PeriodReport {
  PeriodReport._({
    required this.period,
    required this.incomeCents,
    required this.expenseCents,
    required this.byCategory,
    required this.previousByCategory,
    required this.previousExpenseCents,
    required this.previousIncomeCents,
    required this.incomeByCategory,
    required this.spendingByBucket,
    required this.previousSpendingByBucket,
    required this.largestExpenses,
    required this.topMerchants,
    required this.transactions,
  });

  final ReportPeriod period;
  final int incomeCents;
  final int expenseCents;

  /// Expense per category id (null = uncategorized).
  final Map<int?, int> byCategory;
  final Map<int?, int> previousByCategory;
  final int previousExpenseCents;
  final int previousIncomeCents;

  /// Income per category id (null = uncategorized).
  final Map<int?, int> incomeByCategory;

  /// Spending per [ReportPeriod.bucketOf] slice, for this period and for
  /// the one before it.
  final List<int> spendingByBucket;
  final List<int> previousSpendingByBucket;

  /// The period's biggest single expenses, largest first.
  final List<FinanceTransaction> largestExpenses;
  final List<MerchantTotal> topMerchants;

  /// Every entry in the period, newest first.
  final List<FinanceTransaction> transactions;

  int get netCents => incomeCents - expenseCents;

  int get previousNetCents => previousIncomeCents - previousExpenseCents;

  /// Share of income that wasn't spent, or null without income.
  double? get savingsRate => incomeCents <= 0 ? null : netCents / incomeCents;

  double? get previousSavingsRate =>
      previousIncomeCents <= 0 ? null : previousNetCents / previousIncomeCents;

  int get expenseCount =>
      transactions.where((t) => t.kind == TxnKind.expense).length;

  /// Average spending per calendar day that has begun by [now], or null
  /// before the period starts.
  int? averageDailySpend(DateTime now) {
    final days = period.elapsedDays(now);
    return days <= 0 ? null : (expenseCents / days).round();
  }

  /// Where spending lands at the period's end if it keeps the pace it has
  /// had so far. Only for the period [now] falls in, once money was spent
  /// and a week has gone by: before that one rent payment reads as a pace.
  int? projectedExpenseCents(DateTime now) {
    if (!period.contains(now) || expenseCents <= 0) return null;
    final days = period.elapsedDays(now);
    if (days < 7 || days >= period.dayCount) return null;
    return (expenseCents * period.dayCount / days).round();
  }

  factory PeriodReport.build({
    required ReportPeriod period,
    required Iterable<FinanceTransaction> txns,
    required Map<int, String> merchantNames,
    int topMerchantCount = 5,
    int largestCount = 5,
  }) {
    final previous = period.previous;
    var income = 0, expense = 0, prevExpense = 0, prevIncome = 0;
    final byCategory = <int?, int>{};
    final prevByCategory = <int?, int>{};
    final incomeByCategory = <int?, int>{};
    final buckets = List.filled(period.bucketCount, 0);
    final prevBuckets = List.filled(previous.bucketCount, 0);
    final merchants = <String, (int, int)>{};
    final inPeriod = <FinanceTransaction>[];
    final expenses = <FinanceTransaction>[];

    for (final t in txns) {
      if (period.contains(t.date)) {
        inPeriod.add(t);
        if (t.kind == TxnKind.income) {
          income += t.amountCents;
          incomeByCategory[t.categoryId] =
              (incomeByCategory[t.categoryId] ?? 0) + t.amountCents;
        }
        if (t.kind != TxnKind.expense) continue;
        expense += t.amountCents;
        expenses.add(t);
        buckets[period.bucketOf(t.date)] += t.amountCents;
        byCategory[t.categoryId] =
            (byCategory[t.categoryId] ?? 0) + t.amountCents;
        final name = t.merchantId != null
            ? merchantNames[t.merchantId]
            : (t.note?.trim().isNotEmpty ?? false)
            ? t.note!.trim()
            : null;
        if (name == null) continue;
        final (cents, count) = merchants[name] ?? (0, 0);
        merchants[name] = (cents + t.amountCents, count + 1);
      } else if (previous.contains(t.date)) {
        if (t.kind == TxnKind.income) prevIncome += t.amountCents;
        if (t.kind != TxnKind.expense) continue;
        prevExpense += t.amountCents;
        prevBuckets[previous.bucketOf(t.date)] += t.amountCents;
        prevByCategory[t.categoryId] =
            (prevByCategory[t.categoryId] ?? 0) + t.amountCents;
      }
    }

    final top = [
      for (final e in merchants.entries)
        MerchantTotal(e.key, e.value.$1, e.value.$2),
    ]..sort((a, b) => b.cents.compareTo(a.cents));
    inPeriod.sort((a, b) {
      final byDate = b.date.compareTo(a.date);
      return byDate != 0 ? byDate : b.id.compareTo(a.id);
    });
    expenses.sort((a, b) => b.amountCents.compareTo(a.amountCents));

    return PeriodReport._(
      period: period,
      incomeCents: income,
      expenseCents: expense,
      byCategory: byCategory,
      previousByCategory: prevByCategory,
      previousExpenseCents: prevExpense,
      previousIncomeCents: prevIncome,
      incomeByCategory: incomeByCategory,
      spendingByBucket: buckets,
      previousSpendingByBucket: prevBuckets,
      largestExpenses: expenses.take(largestCount).toList(),
      topMerchants: top.take(topMerchantCount).toList(),
      transactions: inPeriod,
    );
  }
}

/// The closest period of [from]'s span that has any entry, for a report
/// that came up empty: the latest one before [from], or else the first one
/// after it.
ReportPeriod? nearestPeriodWithEntries(
  Iterable<FinanceTransaction> txns,
  ReportPeriod from,
) {
  DateTime? before, after;
  for (final t in txns) {
    if (t.date.isBefore(from.start)) {
      if (before == null || t.date.isAfter(before)) before = t.date;
    } else if (!t.date.isBefore(from.end)) {
      if (after == null || t.date.isBefore(after)) after = t.date;
    }
  }
  final pick = before ?? after;
  return pick == null ? null : ReportPeriod(from.span, pick);
}

// ---- CSV export -------------------------------------------------------------

/// Renders [txns] as RFC 4180 CSV with a header row. Amounts are signed
/// decimals with a dot ("-12.50"), so spreadsheets read them as numbers;
/// allocations are negative from the main balance's point of view.
String transactionsToCsv({
  required Iterable<FinanceTransaction> txns,
  required Map<int, String> categoryNames,
  required Map<int, String> merchantNames,
  required Map<int, String> potNames,
}) {
  final out = StringBuffer('Date,Type,Amount,Category,Merchant,Pot,Note\r\n');
  for (final t in txns) {
    final signed = t.kind == TxnKind.income ? t.amountCents : -t.amountCents;
    final d = t.date;
    out.write(
      [
        '${d.year}-${_two(d.month)}-${_two(d.day)}',
        t.kind.name,
        _decimal(signed),
        t.categoryId == null ? '' : categoryNames[t.categoryId] ?? '',
        t.merchantId == null ? '' : merchantNames[t.merchantId] ?? '',
        t.potId == null ? '' : potNames[t.potId] ?? '',
        t.note ?? '',
      ].map(_csvField).join(','),
    );
    out.write('\r\n');
  }
  return out.toString();
}

String _two(int n) => n.toString().padLeft(2, '0');

String _decimal(int cents) {
  final sign = cents < 0 ? '-' : '';
  final abs = cents.abs();
  return '$sign${abs ~/ 100}.${_two(abs % 100)}';
}

String _csvField(String value) {
  // A leading =, + or @ makes spreadsheets run the cell as a formula. A
  // leading - is left alone: it is how every negative amount starts.
  final safe = RegExp(r'^[=+@]').hasMatch(value) ? "'$value" : value;
  if (!safe.contains(RegExp(r'[",\r\n]'))) return safe;
  return '"${safe.replaceAll('"', '""')}"';
}
