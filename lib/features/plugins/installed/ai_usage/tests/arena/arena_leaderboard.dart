import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;

import '../../../../../../app/widgets.dart';
import '../../../../../../l10n/app_localizations.dart';
import '../../../../../../theme/luma_theme.dart';
import '../../leaderboard/vendor_logos.dart';
import '../ai_benchmark.dart';
import '../pagoda_test_page.dart' show pagodaVendorKey, pagodaVendorName;
import 'arena_votes.dart';

/// The ranking a test's votes add up to: a headline row, the index as a bar
/// chart with confidence whiskers, and the same numbers as a table.
class ArenaLeaderboard extends StatelessWidget {
  const ArenaLeaderboard({
    super.key,
    required this.ranking,
    required this.contestants,
  });

  final ArenaRanking ranking;
  final Map<String, AiBenchmark> contestants;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final standings = [
      for (final s in ranking.standings)
        if (contestants.containsKey(s.id)) s,
    ];
    if (standings.length < 2) return const SizedBox.shrink();
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            t.aiArenaIndexTitle,
            style: TextStyle(
              color: luma.textPrimary,
              fontSize: 22,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 16),
          _Headlines(standings: standings, contestants: contestants),
          const SizedBox(height: 20),
          LumaCard(
            child: ArenaBarChart(
              standings: standings,
              contestants: contestants,
            ),
          ),
          const SizedBox(height: 16),
          LumaCard(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: _RankingTable(
              standings: standings,
              contestants: contestants,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            t.aiArenaMethodNote(ranking.votes, arenaPreliminaryBattles),
            style: TextStyle(color: luma.textMuted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

/// The index to one decimal (`67.3`); [decimals] 0 for axis ticks.
String _fmt(BuildContext context, double value, {int decimals = 1}) =>
    NumberFormat.decimalPatternDigits(
      locale: Localizations.localeOf(context).toString(),
      decimalDigits: decimals,
    ).format(value);

class _Headlines extends StatelessWidget {
  const _Headlines({required this.standings, required this.contestants});

  final List<ArenaStanding> standings;
  final Map<String, AiBenchmark> contestants;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final top = standings.first;
    final gap = top.rating - standings[1].rating;

    final upperHalf = standings
        .take((standings.length / 2).ceil())
        .where((s) => contestants[s.id]!.hasRunStats)
        .toList();
    ArenaStanding? best(int Function(AiBenchmark b) cost) => upperHalf.isEmpty
        ? null
        : upperHalf.reduce(
            (a, b) =>
                cost(contestants[b.id]!) < cost(contestants[a.id]!) ? b : a,
          );
    final fastest = upperHalf.length < 2 ? null : best((b) => b.durationSec);
    final leanest = upperHalf.length < 2 ? null : best((b) => b.tokens);

    final cards = [
      _Headline(
        label: t.aiArenaTopRated,
        benchmark: contestants[top.id]!,
        body: t.aiArenaTopRatedBody(
          _fmt(context, top.rating),
          _fmt(context, gap),
        ),
      ),
      if (fastest != null)
        _Headline(
          label: t.aiArenaFastest,
          benchmark: contestants[fastest.id]!,
          body: t.aiArenaFastestBody(
            _fmt(context, fastest.rating),
            formatBenchmarkDuration(contestants[fastest.id]!.durationSec),
          ),
        ),
      if (leanest != null)
        _Headline(
          label: t.aiArenaLeanest,
          benchmark: contestants[leanest.id]!,
          body: t.aiArenaLeanestBody(
            _fmt(context, leanest.rating),
            formatBenchmarkTokens(contestants[leanest.id]!.tokens),
          ),
        ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        const gapWidth = 24.0;
        final columns = constraints.maxWidth < 640 ? 1 : cards.length;
        final width =
            (constraints.maxWidth - gapWidth * (columns - 1)) / columns;
        return Wrap(
          spacing: gapWidth,
          runSpacing: 16,
          children: [
            for (final card in cards) SizedBox(width: width, child: card),
          ],
        );
      },
    );
  }
}

class _Headline extends StatelessWidget {
  const _Headline({
    required this.label,
    required this.benchmark,
    required this.body,
  });

  final String label;
  final AiBenchmark benchmark;
  final String body;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Container(
      padding: const EdgeInsets.only(left: 14),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: luma.border, width: 1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: TextStyle(
              color: luma.textMuted,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              letterSpacing: 1.4,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _Logo(benchmark: benchmark, size: 28),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  benchmark.model,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.4,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(body, style: TextStyle(color: luma.textSecondary, fontSize: 13)),
        ],
      ),
    );
  }
}

class _Logo extends StatelessWidget {
  const _Logo({required this.benchmark, required this.size});

  final AiBenchmark benchmark;
  final double size;

  @override
  Widget build(BuildContext context) => VendorLogo(
    vendor: pagodaVendorKey(benchmark.model, vendor: benchmark.vendor) ?? '',
    vendorName: pagodaVendorName(benchmark.model, vendor: benchmark.vendor),
    size: size,
  );
}

/// Y-axis bounds and tick step for the index chart: a floor below the
/// lowest whisker and a ceiling above the highest, on round numbers and
/// never outside the index's 0–100.
({double lo, double hi, double step}) arenaAxis(List<ArenaStanding> standings) {
  final low = standings.map((s) => s.low).reduce(math.min);
  final high = standings.map((s) => s.high).reduce(math.max);
  final span = math.max(high - low, 10.0);
  final step = span <= 12
      ? 2.0
      : span <= 30
      ? 5.0
      : span <= 60
      ? 10.0
      : 20.0;
  final lo = math.max(0.0, ((low - span * 0.2) / step).floor() * step);
  final hi = math.min(100.0, ((high + span * 0.12) / step).ceil() * step);
  return (lo: lo, hi: hi, step: step);
}

/// The index as vertical bars, best first, each with its 95% whisker, the
/// rating above it and the model's logo and name below.
class ArenaBarChart extends StatelessWidget {
  const ArenaBarChart({
    super.key,
    required this.standings,
    required this.contestants,
  });

  final List<ArenaStanding> standings;
  final Map<String, AiBenchmark> contestants;

  static const double _plotHeight = 300;
  static const double _labelHeight = 96;
  static const double _axisWidth = 48;
  static const double _minSlot = 76;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final axis = arenaAxis(standings);
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth - _axisWidth;
        final slot = math.max(_minSlot, available / standings.length);
        final contentWidth = slot * standings.length;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: _axisWidth,
              height: _plotHeight,
              child: CustomPaint(
                painter: _AxisPainter(
                  lo: axis.lo,
                  hi: axis.hi,
                  step: axis.step,
                  color: luma.textMuted,
                  format: (v) => _fmt(context, v, decimals: 0),
                  base: DefaultTextStyle.of(context).style,
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: contentWidth,
                  child: Column(
                    children: [
                      SizedBox(
                        height: _plotHeight,
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: CustomPaint(
                                painter: _BarsPainter(
                                  standings: standings,
                                  lo: axis.lo,
                                  hi: axis.hi,
                                  step: axis.step,
                                  slot: slot,
                                  bar: luma.accent,
                                  whisker: luma.textPrimary,
                                  grid: luma.border,
                                  label: luma.textPrimary,
                                  format: (v) => _fmt(context, v),
                                  base: DefaultTextStyle.of(context).style,
                                ),
                              ),
                            ),
                            Row(
                              children: [
                                for (final s in standings)
                                  SizedBox(
                                    width: slot,
                                    height: _plotHeight,
                                    child: Tooltip(
                                      message: t.aiArenaBarTooltip(
                                        contestants[s.id]!.model,
                                        _fmt(context, s.rating),
                                        _fmt(context, s.low),
                                        _fmt(context, s.high),
                                        t.aiArenaVoteCount(s.battles),
                                      ),
                                      child: const SizedBox.expand(),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      SizedBox(
                        height: _labelHeight,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final s in standings)
                              SizedBox(
                                width: slot,
                                child: _BarLabel(
                                  benchmark: contestants[s.id]!,
                                  preliminary: s.preliminary,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _BarLabel extends StatelessWidget {
  const _BarLabel({required this.benchmark, required this.preliminary});

  final AiBenchmark benchmark;
  final bool preliminary;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
      child: Column(
        children: [
          _Logo(benchmark: benchmark, size: 22),
          const SizedBox(height: 6),
          Text(
            benchmark.model,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: luma.textPrimary,
              fontSize: 12,
              height: 1.25,
            ),
          ),
          if (preliminary)
            Text(
              t.aiArenaPreliminary,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: luma.textMuted, fontSize: 11),
            ),
        ],
      ),
    );
  }
}

class _AxisPainter extends CustomPainter {
  _AxisPainter({
    required this.lo,
    required this.hi,
    required this.step,
    required this.color,
    required this.format,
    required this.base,
  });

  final double lo;
  final double hi;
  final double step;
  final Color color;
  final String Function(double) format;
  final TextStyle base;

  @override
  void paint(Canvas canvas, Size size) {
    final top = _BarsPainter.topPad;
    final plot = size.height - top;
    for (var v = lo; v <= hi + 0.001; v += step) {
      final y = top + plot * (1 - (v - lo) / (hi - lo));
      final tp = TextPainter(
        text: TextSpan(
          text: format(v),
          style: base.copyWith(color: color, fontSize: 11),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(size.width - tp.width - 8, y - tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(_AxisPainter old) =>
      old.lo != lo || old.hi != hi || old.step != step || old.color != color;
}

class _BarsPainter extends CustomPainter {
  _BarsPainter({
    required this.standings,
    required this.lo,
    required this.hi,
    required this.step,
    required this.slot,
    required this.bar,
    required this.whisker,
    required this.grid,
    required this.label,
    required this.format,
    required this.base,
  });

  /// Room above the axis ceiling for the topmost rating label.
  static const double topPad = 0;

  final List<ArenaStanding> standings;
  final double lo;
  final double hi;
  final double step;
  final double slot;
  final Color bar;
  final Color whisker;
  final Color grid;
  final Color label;
  final String Function(double) format;
  final TextStyle base;

  @override
  void paint(Canvas canvas, Size size) {
    final plot = size.height - topPad;
    double y(double v) =>
        topPad + plot * (1 - ((v - lo) / (hi - lo)).clamp(0.0, 1.0));

    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var v = lo; v <= hi + 0.001; v += step) {
      canvas.drawLine(Offset(0, y(v)), Offset(size.width, y(v)), gridPaint);
    }

    final barPaint = Paint()..color = bar;
    final whiskerPaint = Paint()
      ..color = whisker.withValues(alpha: 0.7)
      ..strokeWidth = 1.5;
    final barWidth = math.min(64.0, slot * 0.66);
    for (var i = 0; i < standings.length; i++) {
      final s = standings[i];
      final cx = slot * i + slot / 2;
      final top = y(s.rating);
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTRB(cx - barWidth / 2, top, cx + barWidth / 2, y(lo)),
          topLeft: const Radius.circular(4),
          topRight: const Radius.circular(4),
        ),
        barPaint,
      );

      final wTop = y(s.high);
      final wBottom = y(s.low);
      const cap = 6.0;
      canvas
        ..drawLine(Offset(cx, wTop), Offset(cx, wBottom), whiskerPaint)
        ..drawLine(Offset(cx - cap, wTop), Offset(cx + cap, wTop), whiskerPaint)
        ..drawLine(
          Offset(cx - cap, wBottom),
          Offset(cx + cap, wBottom),
          whiskerPaint,
        );

      final tp = TextPainter(
        text: TextSpan(
          text: format(s.rating),
          style: base.copyWith(
            color: label,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final labelY = math.max(0.0, math.min(wTop, top) - tp.height - 6);
      tp.paint(canvas, Offset(cx - tp.width / 2, labelY));
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      old.standings != standings ||
      old.lo != lo ||
      old.hi != hi ||
      old.slot != slot ||
      old.bar != bar ||
      old.grid != grid;
}

class _RankingTable extends StatelessWidget {
  const _RankingTable({required this.standings, required this.contestants});

  final List<ArenaStanding> standings;
  final Map<String, AiBenchmark> contestants;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final phone = context.isPhoneWidth;
    final stats =
        !phone && standings.any((s) => contestants[s.id]!.hasRunStats);
    final axis = arenaAxis(standings);
    final header = TextStyle(
      color: luma.textMuted,
      fontSize: 11,
      fontWeight: FontWeight.w600,
      letterSpacing: 1.1,
    );

    Widget row(List<Widget> cells, {bool divider = true}) => Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: divider ? Border(bottom: BorderSide(color: luma.border)) : null,
      ),
      child: Row(children: cells),
    );

    return Column(
      children: [
        row([
          Expanded(
            child: Text(t.aiArenaColRanking.toUpperCase(), style: header),
          ),
          SizedBox(
            width: 56,
            child: Text(t.aiArenaColIndex.toUpperCase(), style: header),
          ),
          if (!phone) const SizedBox(width: 156),
          SizedBox(
            width: 64,
            child: Text(
              t.aiArenaColVotes.toUpperCase(),
              style: header,
              textAlign: TextAlign.end,
            ),
          ),
          SizedBox(
            width: 84,
            child: Text(
              t.aiArenaColWinRate.toUpperCase(),
              style: header,
              textAlign: TextAlign.end,
            ),
          ),
          if (stats) ...[
            SizedBox(
              width: 76,
              child: Text(
                t.aiArenaColTokens.toUpperCase(),
                style: header,
                textAlign: TextAlign.end,
              ),
            ),
            SizedBox(
              width: 82,
              child: Text(
                t.aiArenaColTime.toUpperCase(),
                style: header,
                textAlign: TextAlign.end,
              ),
            ),
          ],
        ]),
        for (final (i, s) in standings.indexed)
          () {
            final b = contestants[s.id]!;
            final value = TextStyle(
              color: luma.textPrimary,
              fontSize: 13.5,
              fontFeatures: const [FontFeature.tabularFigures()],
            );
            return row(divider: i != standings.length - 1, [
              _RankBadge(rank: i + 1),
              const SizedBox(width: 10),
              _Logo(benchmark: b, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  s.preliminary
                      ? '${b.model} · ${t.aiArenaPreliminary}'
                      : b.model,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: luma.textPrimary, fontSize: 14),
                ),
              ),
              SizedBox(
                width: 56,
                child: Text(
                  _fmt(context, s.rating),
                  style: value.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              if (!phone)
                SizedBox(
                  width: 156,
                  height: 14,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 16),
                    child: CustomPaint(
                      painter: _RangeBarPainter(
                        standing: s,
                        lo: axis.lo,
                        hi: axis.hi,
                        track: luma.border,
                        fill: luma.accent,
                        whisker: luma.textPrimary,
                      ),
                    ),
                  ),
                ),
              SizedBox(
                width: 64,
                child: Text(
                  '${s.battles}',
                  style: value,
                  textAlign: TextAlign.end,
                ),
              ),
              SizedBox(
                width: 84,
                child: Text(
                  '${(s.winRate * 100).round()}%',
                  style: value,
                  textAlign: TextAlign.end,
                ),
              ),
              if (stats) ...[
                SizedBox(
                  width: 76,
                  child: Text(
                    b.hasRunStats ? formatBenchmarkTokens(b.tokens) : '–',
                    style: value,
                    textAlign: TextAlign.end,
                  ),
                ),
                SizedBox(
                  width: 82,
                  child: Text(
                    b.hasRunStats
                        ? formatBenchmarkDuration(b.durationSec)
                        : '–',
                    style: value,
                    textAlign: TextAlign.end,
                  ),
                ),
              ],
            ]);
          }(),
      ],
    );
  }
}

class _RankBadge extends StatelessWidget {
  const _RankBadge({required this.rank});

  final int rank;

  static const _medals = {
    1: Color(0xFFF2C94C),
    2: Color(0xFFD9D4CC),
    3: Color(0xFFD9A066),
  };

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final medal = _medals[rank];
    return Container(
      width: 26,
      height: 26,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: medal ?? luma.surfaceHover,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '$rank',
        style: TextStyle(
          color: medal == null ? luma.textSecondary : const Color(0xFF1F1A12),
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _RangeBarPainter extends CustomPainter {
  _RangeBarPainter({
    required this.standing,
    required this.lo,
    required this.hi,
    required this.track,
    required this.fill,
    required this.whisker,
  });

  final ArenaStanding standing;
  final double lo;
  final double hi;
  final Color track;
  final Color fill;
  final Color whisker;

  @override
  void paint(Canvas canvas, Size size) {
    double x(double v) => size.width * ((v - lo) / (hi - lo)).clamp(0.0, 1.0);
    final mid = size.height / 2;
    const h = 10.0;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, mid - h / 2, size.width, h),
        const Radius.circular(2),
      ),
      Paint()..color = track,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, mid - h / 2, x(standing.rating), h),
        const Radius.circular(2),
      ),
      Paint()..color = fill,
    );
    final p = Paint()
      ..color = whisker.withValues(alpha: 0.75)
      ..strokeWidth = 1.5;
    final l = x(standing.low);
    final r = x(standing.high);
    canvas
      ..drawLine(Offset(l, mid), Offset(r, mid), p)
      ..drawLine(Offset(l, mid - 4), Offset(l, mid + 4), p)
      ..drawLine(Offset(r, mid - 4), Offset(r, mid + 4), p);
  }

  @override
  bool shouldRepaint(_RangeBarPainter old) =>
      old.standing != standing || old.fill != fill || old.track != track;
}
