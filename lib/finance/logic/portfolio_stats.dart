import '../data/database.dart';
import '../stock_service.dart';
import 'holding_value.dart';

/// One holding's numbers in euros, plus its share of the portfolio.
class HoldingStats {
  const HoldingStats({
    required this.holding,
    required this.valueCents,
    required this.costCents,
    required this.dividendCents,
    required this.weight,
    this.details,
    this.dayChangeCents,
  });

  final Holding holding;
  final int valueCents;
  final int costCents;

  /// Every dividend logged for this holding, in euros.
  final int dividendCents;

  /// Share of the portfolio's market value, 0..1.
  final double weight;

  /// Live session stats, when they could be fetched.
  final StockDetails? details;

  /// Euro move since the previous close, when it is known.
  final int? dayChangeCents;

  int get gainCents => valueCents - costCents;

  double? get returnPct => costCents == 0 ? null : gainCents / costCents * 100;

  double? get dayChangePct => details?.dayChangePct;

  /// Dividends received as a percentage of what the position cost.
  double? get yieldOnCostPct => costCents == 0 || dividendCents == 0
      ? null
      : dividendCents / costCents * 100;
}

/// Portfolio totals and per-holding breakdown.
class PortfolioStats {
  const PortfolioStats({
    required this.holdings,
    required this.valueCents,
    required this.costCents,
    this.dayChangeCents,
  });

  final List<HoldingStats> holdings;
  final int valueCents;
  final int costCents;

  /// Euro move since the previous close across the holdings it is known for;
  /// null when it is known for none.
  final int? dayChangeCents;

  int get gainCents => valueCents - costCents;

  double? get returnPct => costCents == 0 ? null : gainCents / costCents * 100;

  /// Today's move as a percentage of yesterday's closing value.
  double? get dayChangePct {
    final day = dayChangeCents;
    if (day == null) return null;
    final known = holdings
        .where((h) => h.dayChangeCents != null)
        .fold<int>(0, (s, h) => s + h.valueCents);
    final before = known - day;
    return before == 0 ? null : day / before * 100;
  }

  HoldingStats? get largest => holdings.isEmpty
      ? null
      : holdings.reduce((a, b) => b.valueCents > a.valueCents ? b : a);

  HoldingStats? get best => _byReturn(true);
  HoldingStats? get worst => _byReturn(false);

  HoldingStats? _byReturn(bool highest) {
    HoldingStats? pick;
    for (final h in holdings) {
      final r = h.returnPct;
      if (r == null) continue;
      final current = pick?.returnPct;
      if (current == null || (highest ? r > current : r < current)) pick = h;
    }
    return pick;
  }
}

/// Builds the euro breakdown of [holdings]. [details] is keyed by upper-case
/// ticker; [dividendsByHolding] by holding id.
PortfolioStats computePortfolio(
  List<Holding> holdings, {
  Map<String, StockDetails> details = const {},
  Map<int, int> dividendsByHolding = const {},
}) {
  final value = portfolioEurCents(holdings);
  var cost = 0;
  int? day;
  final stats = <HoldingStats>[];
  for (final h in holdings) {
    final v = h.valueEurCents;
    final c = h.costEurCents;
    cost += c;
    final d = details[h.ticker.toUpperCase()];
    final move = d?.dayChangeCents;
    final dayEur = move == null ? null : (move * h.shares * h.eurRate).round();
    if (dayEur != null) day = (day ?? 0) + dayEur;
    stats.add(
      HoldingStats(
        holding: h,
        valueCents: v,
        costCents: c,
        dividendCents: dividendsByHolding[h.id] ?? 0,
        weight: value == 0 ? 0 : v / value,
        details: d,
        dayChangeCents: dayEur,
      ),
    );
  }
  return PortfolioStats(
    holdings: stats,
    valueCents: value,
    costCents: cost,
    dayChangeCents: day,
  );
}
