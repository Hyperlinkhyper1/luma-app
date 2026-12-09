import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app/widgets.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/luma_theme.dart';
import '../data/database.dart';
import '../finance_repository.dart';
import '../finance_scope.dart';
import '../fx_service.dart';
import '../logic/holding_value.dart';
import '../../settings/settings_scope.dart';
import '../logic/money.dart';
import '../logic/portfolio_stats.dart';
import '../stock_service.dart';
import 'finance_form.dart';
import 'stocks_chart.dart';
import 'stocks_panels.dart';

class StocksTab extends StatefulWidget {
  const StocksTab({super.key});

  @override
  State<StocksTab> createState() => _StocksTabState();
}

/// How long a stored price stays trustworthy before the tab quietly refetches
/// it. Without this the portfolio total keeps showing whatever the price was
/// the last time "Refresh prices" was pressed, while the chart — which always
/// fetches fresh — shows today's, so the two disagree.
const _maxPriceAge = Duration(minutes: 15);

/// Width at which the key-stats and allocation cards move into a sidebar.
const _sidebarBreakpoint = 1100.0;

/// Saves a fetched quote with its currency and today's euro rate. A failed
/// rate lookup passes null, which keeps the holding's last good rate.
Future<void> _storeQuote(
  FinanceRepository repo,
  int holdingId,
  StockQuote quote,
) async {
  final currency = quote.currency;
  final rate = currency == null ? null : await FxService.eurPerUnit(currency);
  await repo.updateHoldingPrice(
    holdingId,
    quote.priceCents,
    currency: currency,
    eurPerUnit: rate,
  );
}

class _CachedSeries {
  const _CachedSeries(this.points, this.fetchedAt);
  final List<PricePoint> points;
  final DateTime fetchedAt;
}

class _CachedDetails {
  const _CachedDetails(this.details, this.fetchedAt);
  final StockDetails? details;
  final DateTime fetchedAt;
}

class _StocksTabState extends State<StocksTab> {
  bool _refreshing = false;
  bool _autoRefreshing = false;
  DateTime? _lastAutoRefresh;

  // Chart state.
  int? _selectedHoldingId; // null => aggregate of all holdings
  ChartRange _range = ChartRange.day;
  List<double>? _chartValues;
  List<DateTime>? _chartTimes;
  bool _loadingChart = false;
  bool _chartUnavailable = false;

  // Cache fetched series, keyed by "ticker|range". Entries expire after
  // [_maxPriceAge] so flipping between ranges can't resurrect an old price.
  final Map<String, _CachedSeries> _historyCache = {};
  // Identifies the (selection, range, holdings) combination currently loaded.
  String? _activeKey;

  // Live session stats (previous close, ranges, volume), keyed by upper-case
  // ticker, and the tickers currently being fetched.
  final Map<String, _CachedDetails> _details = {};
  final Set<String> _detailsInFlight = {};

  String _holdingsSig(List<Holding> holdings) =>
      (holdings.map((h) => '${h.id}:${h.ticker}:${h.shares}').toList()..sort())
          .join(',');

  String _chartKey(List<Holding> holdings) =>
      '${_selectedHoldingId ?? "all"}|${_range.name}|${_holdingsSig(holdings)}';

  void _maybeLoadChart(List<Holding> holdings) {
    final key = _chartKey(holdings);
    if (key == _activeKey) return;
    _activeKey = key;
    _loadChart(holdings, key);
  }

  Future<List<PricePoint>> _history(String ticker) async {
    final cacheKey = '$ticker|${_range.name}';
    final cached = _historyCache[cacheKey];
    if (cached != null &&
        DateTime.now().difference(cached.fetchedAt) < _maxPriceAge) {
      return cached.points;
    }
    final series = await StockService.fetchHistory(ticker, _range);
    _historyCache[cacheKey] = _CachedSeries(series, DateTime.now());
    return series;
  }

  Future<void> _loadChart(List<Holding> holdings, String key) async {
    final repo = FinanceScope.of(context);
    setState(() {
      _loadingChart = true;
      _chartUnavailable = false;
    });

    final included = _selectedHoldingId == null
        ? holdings
        : holdings.where((h) => h.id == _selectedHoldingId).toList();

    final seriesByHolding = <int, List<PricePoint>>{};
    for (final h in included) {
      seriesByHolding[h.id] = await _history(h.ticker);
    }

    // Ignore if a newer request superseded this one.
    if (!mounted || key != _activeKey) return;

    // The freshly fetched series is the most recent price we have; store it so
    // the portfolio total is quoting exactly what the chart is drawing.
    await _syncPricesFromHistory(repo, included, seriesByHolding);
    if (!mounted || key != _activeKey) return;

    final (times, values) = _buildValueSeries(included, seriesByHolding);
    setState(() {
      _loadingChart = false;
      _chartValues = values;
      _chartTimes = times;
      _chartUnavailable = values.length < 2;
    });
  }

  /// Writes the last point of each fetched series back onto its holding, so
  /// the rows, the portfolio total and the chart all quote one price.
  Future<void> _syncPricesFromHistory(
    FinanceRepository repo,
    List<Holding> holdings,
    Map<int, List<PricePoint>> seriesByHolding,
  ) async {
    for (final h in holdings) {
      final series = seriesByHolding[h.id];
      if (series == null || series.isEmpty) continue;
      final latest = series.last.priceCents;
      if (latest == h.lastPriceCents) continue;
      await repo.updateHoldingPrice(h.id, latest);
    }
  }

  bool _isStale(Holding h) {
    final at = h.lastPriceAt;
    if (h.lastPriceCents == null || at == null) return true;
    return DateTime.now().difference(at) > _maxPriceAge;
  }

  /// Quietly brings stale prices up to date when the tab is opened, so the
  /// total reflects the market instead of the last manual refresh. Failures
  /// are silent — the rows keep their previous price and the "as of" stamp
  /// shows how old it is.
  Future<void> _maybeRefreshStalePrices(
    FinanceRepository repo,
    List<Holding> holdings,
  ) async {
    if (_refreshing || _autoRefreshing) return;
    final last = _lastAutoRefresh;
    if (last != null && DateTime.now().difference(last) < _maxPriceAge) return;
    final stale = holdings.where(_isStale).toList();
    if (stale.isEmpty) return;

    _autoRefreshing = true;
    _lastAutoRefresh = DateTime.now();
    try {
      for (final h in stale) {
        final quote = await StockService.fetchQuote(h.ticker);
        if (quote == null) continue;
        await _storeQuote(repo, h.id, quote);
      }
    } finally {
      _autoRefreshing = false;
    }
  }

  /// Fetches session stats for any holding whose are missing or older than
  /// [_maxPriceAge]. A failed fetch is cached as null so it isn't retried on
  /// every rebuild.
  Future<void> _maybeLoadDetails(List<Holding> holdings) async {
    final now = DateTime.now();
    final due = <String>{
      for (final h in holdings)
        if (!_detailsInFlight.contains(h.ticker.toUpperCase()) &&
            (_details[h.ticker.toUpperCase()] == null ||
                now.difference(_details[h.ticker.toUpperCase()]!.fetchedAt) >
                    _maxPriceAge))
          h.ticker.toUpperCase(),
    };
    if (due.isEmpty) return;
    _detailsInFlight.addAll(due);
    await Future.wait(
      due.map((ticker) async {
        final d = await StockService.fetchDetails(ticker);
        _details[ticker] = _CachedDetails(d, DateTime.now());
        _detailsInFlight.remove(ticker);
      }),
    );
    if (mounted) setState(() {});
  }

  Map<String, StockDetails> get _knownDetails => {
    for (final e in _details.entries)
      if (e.value.details != null) e.key: e.value.details!,
  };

  /// Portfolio value (shares × price, summed) sampled across the union of all
  /// timestamps, carrying each holding's last known price forward.
  (List<DateTime>, List<double>) _buildValueSeries(
    List<Holding> holdings,
    Map<int, List<PricePoint>> seriesByHolding,
  ) {
    final times = <DateTime>{};
    for (final s in seriesByHolding.values) {
      for (final p in s) {
        times.add(p.time);
      }
    }
    if (times.isEmpty) return (const [], const []);
    final sorted = times.toList()..sort();

    final values = <double>[];
    for (final t in sorted) {
      var sum = 0.0;
      for (final h in holdings) {
        final series = seriesByHolding[h.id];
        if (series == null || series.isEmpty) continue;
        final priceCents =
            _priceAtOrBefore(series, t) ?? series.first.priceCents;
        // Today's rate across the whole range: the line shows how the
        // holdings moved, not how the currency did.
        sum += h.shares * priceCents * h.eurRate / 100.0;
      }
      values.add(sum);
    }
    return (sorted, values);
  }

  int? _priceAtOrBefore(List<PricePoint> series, DateTime t) {
    int? price;
    for (final p in series) {
      if (p.time.isAfter(t)) break;
      price = p.priceCents;
    }
    return price;
  }

  Future<void> _refreshAll(
    FinanceRepository repo,
    List<Holding> holdings,
  ) async {
    setState(() => _refreshing = true);
    var failed = 0;
    for (final h in holdings) {
      final quote = await StockService.fetchQuote(h.ticker);
      if (quote != null) {
        await _storeQuote(repo, h.id, quote);
      } else {
        failed++;
      }
    }
    // Force the chart and the key stats to refetch too.
    _historyCache.clear();
    _details.clear();
    _activeKey = null;
    _lastAutoRefresh = DateTime.now();
    if (mounted) {
      setState(() => _refreshing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            failed == 0
                ? L.of(context).financeStocksPricesUpdated
                : L.of(context).financeStocksUpdatedWithFailures(failed),
          ),
        ),
      );
    }
  }

  void _toggleSelected(int id) =>
      setState(() => _selectedHoldingId = _selectedHoldingId == id ? null : id);

  Future<void> _deleteHolding(FinanceRepository repo, Holding h) async {
    final ok = await confirmFinanceDelete(
      context,
      L.of(context).financeStocksRemoveTitle(h.ticker),
      L.of(context).financeStocksDividendsKept,
    );
    if (ok) await repo.deleteHolding(h.id);
  }

  @override
  Widget build(BuildContext context) {
    final repo = FinanceScope.of(context);
    return StreamData<List<Dividend>>(
      stream: repo.watchDividends(),
      builder: (context, dividends) => StreamData<List<Holding>>(
        stream: repo.watchHoldings(),
        builder: (context, holdings) {
          // If the selected holding was deleted, fall back to the aggregate.
          if (_selectedHoldingId != null &&
              !holdings.any((h) => h.id == _selectedHoldingId)) {
            _selectedHoldingId = null;
          }
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            _maybeRefreshStalePrices(repo, holdings);
            _maybeLoadChart(holdings);
            _maybeLoadDetails(holdings);
          });

          final t = L.of(context);
          final dividendsByHolding = <int, int>{};
          for (final d in dividends) {
            final id = d.holdingId;
            if (id == null) continue;
            dividendsByHolding[id] =
                (dividendsByHolding[id] ?? 0) + d.amountCents;
          }
          final stats = computePortfolio(
            holdings,
            details: _knownDetails,
            dividendsByHolding: dividendsByHolding,
          );
          DateTime? asOf;
          for (final h in holdings) {
            final at = h.lastPriceAt;
            // The total is only as current as its oldest price.
            if (h.lastPriceCents != null &&
                at != null &&
                (asOf == null || at.isBefore(asOf))) {
              asOf = at;
            }
          }
          final selected = _selectedHoldingId == null
              ? null
              : stats.holdings.firstWhere(
                  (s) => s.holding.id == _selectedHoldingId,
                );
          final allDividends = dividends.fold<int>(
            0,
            (s, d) => s + d.amountCents,
          );

          final header = _Header(
            hasHoldings: holdings.isNotEmpty,
            showDividends: holdings.isNotEmpty || dividends.isNotEmpty,
            asOfLabel: _asOfLabel(context, asOf, refreshing: _refreshing),
            foreignWarning: holdings.any((h) => h.missingFxRate),
            dividendsLabel: t.financeStocksDividendsButton(
              context.financeMoney.formatCents(_thisYear(dividends)),
            ),
            refreshing: _refreshing,
            onDividends: () => showFinanceDialog<void>(
              context,
              _DividendHistory(repo: repo, dividends: dividends),
              maxWidth: 480,
            ),
            onRefresh: () => _refreshAll(repo, holdings),
            onAdd: () => _openHoldingEditor(context, repo),
          );

          if (holdings.isEmpty) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  header,
                  Expanded(
                    child: LumaEmptyState(
                      icon: Icons.show_chart_rounded,
                      title: t.financeStocksNoHoldings,
                      subtitle: t.financeStocksNoHoldingsHint,
                    ),
                  ),
                ],
              ),
            );
          }

          return LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= _sidebarBreakpoint;
              final chart = StocksChartCard(
                title: selected?.holding.name ?? t.financeStocksAllHoldings,
                subtitle: selected != null
                    ? selected.holding.ticker.toUpperCase()
                    : t.financeStocksHoldingsCombined(holdings.length),
                values: _chartValues,
                times: _chartTimes,
                loading: _loadingChart,
                error: _chartUnavailable
                    ? t.financeStocksNoChartDataAvailable
                    : null,
                range: _range,
                onRange: (r) => setState(() => _range = r),
                onShowAll: selected != null
                    ? () => setState(() => _selectedHoldingId = null)
                    : null,
                height: wide ? 240 : 180,
              );
              final table = StocksHoldingsTable(
                holdings: stats.holdings,
                selectedId: _selectedHoldingId,
                onSelect: _toggleSelected,
                onDividend: (h) => showFinanceDialog<void>(
                  context,
                  _DividendEditor(repo: repo, holding: h),
                ),
                onDelete: (h) => _deleteHolding(repo, h),
              );
              final focus = selected != null
                  ? StocksKeyStatsCard(
                      stats: selected,
                      detailsPending: _detailsInFlight.contains(
                        selected.holding.ticker.toUpperCase(),
                      ),
                    )
                  : StocksInsightsCard(stats: stats, onSelect: _toggleSelected);
              final allocation = StocksAllocationCard(
                stats: stats,
                selectedId: _selectedHoldingId,
                onSelect: _toggleSelected,
              );
              const gap = SizedBox(height: 16);

              return ListView(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                children: [
                  header,
                  gap,
                  StocksSummaryTiles(
                    stats: stats,
                    dividendsThisYear: _thisYear(dividends),
                    dividendsAllTime: allDividends,
                  ),
                  gap,
                  if (wide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [chart, gap, table],
                          ),
                        ),
                        const SizedBox(width: 16),
                        SizedBox(
                          width: 360,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [focus, gap, allocation],
                          ),
                        ),
                      ],
                    )
                  else ...[
                    chart,
                    gap,
                    table,
                    gap,
                    focus,
                    gap,
                    allocation,
                  ],
                ],
              );
            },
          );
        },
      ),
    );
  }
}

int _thisYear(List<Dividend> dividends) {
  final year = DateTime.now().year;
  return dividends
      .where((d) => d.date.year == year)
      .fold(0, (s, d) => s + d.amountCents);
}

/// Title, freshness stamp and the tab's actions. The buttons sit in
/// [IntrinsicWidth] so a [Wrap] can't stretch them to the full row.
class _Header extends StatelessWidget {
  const _Header({
    required this.hasHoldings,
    required this.showDividends,
    required this.asOfLabel,
    required this.foreignWarning,
    required this.dividendsLabel,
    required this.refreshing,
    required this.onDividends,
    required this.onRefresh,
    required this.onAdd,
  });

  final bool hasHoldings;
  final bool showDividends;
  final String asOfLabel;
  final bool foreignWarning;
  final String dividendsLabel;
  final bool refreshing;
  final VoidCallback onDividends;
  final VoidCallback onRefresh;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return Wrap(
      spacing: 16,
      runSpacing: 10,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (hasHoldings)
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t.financeStocksPortfolioTitle,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                asOfLabel,
                style: TextStyle(color: luma.textMuted, fontSize: 11.5),
              ),
              if (foreignWarning)
                Text(
                  t.financeStocksForeignNotConverted,
                  style: TextStyle(color: luma.warning, fontSize: 11.5),
                ),
            ],
          ),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            if (showDividends)
              IntrinsicWidth(
                child: LumaGhostButton(
                  label: dividendsLabel,
                  icon: Icons.payments_rounded,
                  onTap: onDividends,
                ),
              ),
            if (hasHoldings)
              IntrinsicWidth(
                child: LumaGhostButton(
                  label: refreshing
                      ? t.financeStocksRefreshing
                      : t.homeStocksRefreshPrices,
                  icon: Icons.refresh_rounded,
                  onTap: refreshing ? null : onRefresh,
                ),
              ),
            IntrinsicWidth(
              child: LumaPrimaryButton(
                label: t.financeStocksAddHolding,
                icon: Icons.add_rounded,
                onTap: onAdd,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

Future<void> _openHoldingEditor(BuildContext context, FinanceRepository repo) {
  return showDialog<void>(
    context: context,
    builder: (_) => Dialog(
      backgroundColor: context.luma.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: _HoldingEditor(repo: repo),
      ),
    ),
  );
}

class _HoldingEditor extends StatefulWidget {
  const _HoldingEditor({required this.repo});
  final FinanceRepository repo;

  @override
  State<_HoldingEditor> createState() => _HoldingEditorState();
}

class _HoldingEditorState extends State<_HoldingEditor> {
  final _ticker = TextEditingController();
  final _name = TextEditingController();
  final _shares = TextEditingController();
  final _avgCost = TextEditingController();
  bool _invalid = false;
  bool _saving = false;

  @override
  void dispose() {
    _ticker.dispose();
    _name.dispose();
    _shares.dispose();
    _avgCost.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final ticker = _ticker.text.trim();
    final shares = double.tryParse(_shares.text.replaceAll(',', '.'));
    final avgCost = parseToCents(_avgCost.text);
    if (ticker.isEmpty || shares == null || shares <= 0 || avgCost == null) {
      setState(() => _invalid = true);
      return;
    }
    setState(() => _saving = true);

    // Try to enrich with a live quote (name + current price).
    final quote = await StockService.fetchQuote(ticker);
    final name = _name.text.trim().isNotEmpty
        ? _name.text.trim()
        : (quote?.name ?? ticker.toUpperCase());
    final currency = quote?.currency;
    final rate = currency == null ? null : await FxService.eurPerUnit(currency);

    await widget.repo.upsertHolding(
      HoldingsCompanion.insert(
        ticker: ticker.toUpperCase(),
        name: name,
        shares: shares,
        avgCostCents: avgCost,
        lastPriceCents: Value(quote?.priceCents),
        lastPriceAt: Value(quote != null ? DateTime.now() : null),
        currency: Value(currency),
        eurPerUnit: Value(rate),
      ),
    );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Padding(
      padding: const EdgeInsets.all(22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            L.of(context).financeStocksAddHolding,
            style: TextStyle(
              color: luma.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 16),
          _field(
            luma,
            L.of(context).financeStocksTicker,
            _ticker,
            hint: L.of(context).financeStocksTickerHint,
          ),
          const SizedBox(height: 12),
          _field(
            luma,
            L.of(context).financeStocksNameOptional,
            _name,
            hint: L.of(context).financeStocksNameHint,
          ),
          const SizedBox(height: 12),
          _field(
            luma,
            L.of(context).financeStocksShares,
            _shares,
            hint: L.of(context).financeStocksSharesHint,
            number: true,
          ),
          const SizedBox(height: 12),
          _field(
            luma,
            L.of(context).financeStocksAvgCost,
            _avgCost,
            hint: '0,00',
            number: true,
          ),
          if (_invalid) ...[
            const SizedBox(height: 12),
            Text(
              L.of(context).financeStocksEnterHoldingFields,
              style: TextStyle(color: luma.danger, fontSize: 13),
            ),
          ],
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              LumaGhostButton(
                label: L.of(context).commonCancel,
                onTap: () => Navigator.pop(context),
              ),
              const SizedBox(width: 10),
              LumaPrimaryButton(
                label: L.of(context).commonAdd,
                icon: Icons.check_rounded,
                loading: _saving,
                onTap: _save,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

Widget _field(
  LumaPalette luma,
  String label,
  TextEditingController controller, {
  String? hint,
  String? prefix,
  bool number = false,
}) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(
          label,
          style: TextStyle(
            color: luma.textSecondary,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      TextField(
        controller: controller,
        keyboardType: number
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text,
        style: TextStyle(color: luma.textPrimary),
        decoration: InputDecoration(
          isDense: true,
          hintText: hint,
          hintStyle: TextStyle(color: luma.textMuted),
          prefixText: prefix,
          prefixStyle: TextStyle(color: luma.textSecondary),
          filled: true,
          fillColor: luma.background,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 12,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: luma.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: luma.accent),
          ),
        ),
      ),
    ],
  );
}

/// Says how current the portfolio total is, so a price that could not be
/// refreshed reads as old rather than as today's value.
String _asOfLabel(
  BuildContext context,
  DateTime? asOf, {
  required bool refreshing,
}) {
  if (refreshing) return L.of(context).financeStocksUpdatingPrices;
  if (asOf == null) return L.of(context).financeStocksAtCostNoQuote;
  final now = DateTime.now();
  final sameDay =
      asOf.year == now.year && asOf.month == now.month && asOf.day == now.day;
  final stamp = sameDay
      ? DateFormat('HH:mm').format(asOf)
      : DateFormat('d MMM, HH:mm').format(asOf);
  return L.of(context).financeStocksPricesAsOf(stamp);
}

class _DividendEditor extends StatefulWidget {
  const _DividendEditor({required this.repo, required this.holding});
  final FinanceRepository repo;
  final Holding holding;

  @override
  State<_DividendEditor> createState() => _DividendEditorState();
}

class _DividendEditorState extends State<_DividendEditor> {
  late final _money = context.financeMoney;
  final _amount = TextEditingController();
  final _note = TextEditingController();
  DateTime _date = DateTime.now();
  bool _book = true;
  bool _invalid = false;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final cents = _money.parseInput(_amount.text);
    if (cents == null || cents <= 0) {
      setState(() => _invalid = true);
      return;
    }
    await widget.repo.addDividend(
      holding: widget.holding,
      amountCents: cents,
      date: _date,
      note: _note.text.trim().isEmpty ? null : _note.text.trim(),
      bookAsIncome: _book,
    );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return FinanceDialogScaffold(
      title: L.of(context).financeStocksDividendFrom(widget.holding.ticker),
      confirmLabel: L.of(context).financeStocksLog,
      onConfirm: _save,
      error: _invalid ? L.of(context).financeStocksEnterAmount : null,
      children: [
        FinanceField(
          label: L.of(context).financeStocksReceived,
          controller: _amount,
          autofocus: true,
          hint: '0,00',
          prefix: '${_money.symbol} ',
          number: true,
        ),
        const SizedBox(height: 12),
        FinanceDateField(
          label: L.of(context).financeStocksPaidOn,
          date: _date,
          onChanged: (d) => setState(() => _date = d),
        ),
        const SizedBox(height: 12),
        FinanceField(
          label: L.of(context).financeStocksNoteOptional,
          controller: _note,
        ),
        const SizedBox(height: 8),
        FinanceCheckRow(
          value: _book,
          onChanged: (v) => setState(() => _book = v),
          label: L.of(context).financeStocksAlsoIncome,
        ),
      ],
    );
  }
}

class _DividendHistory extends StatelessWidget {
  const _DividendHistory({required this.repo, required this.dividends});
  final FinanceRepository repo;
  final List<Dividend> dividends;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final total = dividends.fold<int>(0, (s, d) => s + d.amountCents);
    return Padding(
      padding: const EdgeInsets.all(22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            L.of(context).financeStocksDividendsTitle,
            style: TextStyle(
              color: luma.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            L
                .of(context)
                .financeStocksDividendTotals(
                  context.financeMoney.formatCents(_thisYear(dividends)),
                  context.financeMoney.formatCents(total),
                ),
            style: TextStyle(color: luma.textSecondary, fontSize: 13),
          ),
          const SizedBox(height: 12),
          if (dividends.isEmpty)
            Text(
              L.of(context).financeStocksLogOneHint,
              style: TextStyle(color: luma.textMuted, fontSize: 13),
            )
          else
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final d in dividends)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        d.ticker,
                        style: TextStyle(
                          color: luma.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        [longDate(d.date), ?d.note].join(' · '),
                        style: TextStyle(color: luma.textMuted),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            context.financeMoney.formatCents(d.amountCents),
                            style: TextStyle(
                              color: luma.success,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          IconButton(
                            tooltip: L.of(context).commonDelete,
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                              color: luma.textMuted,
                            ),
                            onPressed: () async {
                              await repo.deleteDividend(d);
                              if (context.mounted) Navigator.pop(context);
                            },
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: LumaGhostButton(
              label: L.of(context).commonClose,
              onTap: () => Navigator.pop(context),
            ),
          ),
        ],
      ),
    );
  }
}
