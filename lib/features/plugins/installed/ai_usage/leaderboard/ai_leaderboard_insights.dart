import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../../../app/web_link.dart';
import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import 'ai_catalog_scope.dart';
import 'ai_leaderboard_format.dart';
import 'ai_leaderboard_metric.dart';
import 'ai_model.dart';
import 'ai_model_detail_page.dart';
import 'ai_pareto.dart';
import 'ai_vendor_style.dart';
import 'vendor_logos.dart';

/// The Leaderboard's **Insights** view: a scrollable page of everything that
/// doesn't fit a single table or chart — the price/performance frontier,
/// what's best for each job, and recent releases.
class AiLeaderboardInsightsView extends StatefulWidget {
  const AiLeaderboardInsightsView({super.key});

  @override
  State<AiLeaderboardInsightsView> createState() =>
      _AiLeaderboardInsightsViewState();
}

class _AiLeaderboardInsightsViewState
    extends State<AiLeaderboardInsightsView> {
  AiMetric _frontierMetric = AiMetric.llmStats;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    AiCatalogScope.of(context).load();
  }

  @override
  Widget build(BuildContext context) {
    final repo = AiCatalogScope.of(context);
    final luma = context.luma;
    final t = L.of(context);

    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        if (repo.loading) {
          return const Center(
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.4),
            ),
          );
        }
        final catalog = repo.catalog;
        if (catalog.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(24),
            child: LumaEmptyState(
              icon: Icons.insights_outlined,
              title: t.aiLeaderboardGraphEmptyTitle,
              subtitle: t.aiLeaderboardInsightsEmptySubtitle,
            ),
          );
        }

        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          children: [
            _SectionHeader(
              eyebrow: t.aiLeaderboardInsightsEyebrowEfficiency,
              title: t.aiLeaderboardInsightsPriceVsPerformance,
              trailing: _FrontierMetricPicker(
                value: _frontierMetric,
                onChanged: (m) => setState(() => _frontierMetric = m),
              ),
            ),
            Text(
              t.aiLeaderboardInsightsFrontierBlurb(_frontierMetric.label),
              style: TextStyle(color: luma.textMuted, fontSize: 12.5, height: 1.4),
            ),
            const SizedBox(height: 12),
            _FrontierChart(models: catalog.models, scoreMetric: _frontierMetric),
            const SizedBox(height: 28),
            _SectionHeader(
              eyebrow: t.aiLeaderboardInsightsEyebrowBestByTask,
              title: t.aiLeaderboardInsightsCategoryLeaders,
            ),
            const SizedBox(height: 12),
            _BestByTask(models: catalog.models),
            const SizedBox(height: 28),
            if (catalog.news.isNotEmpty) ...[
              _SectionHeader(
                eyebrow: t.aiLeaderboardInsightsEyebrowResearch,
                title: t.aiLeaderboardInsightsLatestNews,
              ),
              const SizedBox(height: 12),
              _NewsList(items: catalog.news),
            ],
          ],
        );
      },
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.eyebrow, required this.title, this.trailing});

  final String eyebrow;
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  eyebrow,
                  style: TextStyle(
                    color: luma.textMuted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1,
                  ),
                ),
                Text(
                  title,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

// ─── Price vs performance ───────────────────────────────────────────────────

/// Which score axis the frontier chart is judged on. Kept to the rating
/// indices — plotting the frontier against price itself would be circular.
const List<AiMetric> _kFrontierMetrics = [
  AiMetric.llmStats,
  AiMetric.reasoning,
  AiMetric.math,
];

class _FrontierMetricPicker extends StatelessWidget {
  const _FrontierMetricPicker({required this.value, required this.onChanged});

  final AiMetric value;
  final ValueChanged<AiMetric> onChanged;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return PopupMenuButton<AiMetric>(
      tooltip: t.aiLeaderboardInsightsScoreAxis,
      color: luma.surface,
      onSelected: onChanged,
      itemBuilder: (context) => [
        for (final m in _kFrontierMetrics)
          PopupMenuItem(value: m, child: Text(m.label)),
      ],
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: luma.surface,
          border: Border.all(color: luma.border),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(value.label, style: TextStyle(color: luma.textPrimary, fontSize: 12.5)),
            const SizedBox(width: 4),
            Icon(Icons.expand_more_rounded, size: 16, color: luma.textMuted),
          ],
        ),
      ),
    );
  }
}

// fl_chart lays the plot out as: axis name + reserved title strip on the left
// and bottom, then the border. The overlay painters below draw the frontier
// line, the log ticks and the point labels in the same pixel space, so these
// numbers must stay in sync with the chart's FlTitlesData / FlBorderData.
const double _kAxisNameSize = 16;
const double _kLeftReserved = 34;
const double _kBottomReserved = 20;
const double _kBorderWidth = 1;
const double _kFrontierRadius = 7;
const double _kDominatedRadius = 5;

class _FrontierChart extends StatelessWidget {
  const _FrontierChart({required this.models, required this.scoreMetric});

  final List<AiModel> models;
  final AiMetric scoreMetric;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final all = [
      for (final m in models)
        if (AiMetric.blendedPrice.valueOf(m) case final cost?)
          if (cost > 0)
            if (scoreMetric.valueOf(m) case final score?)
              (model: m, cost: cost, score: score),
    ];

    if (all.length < 2) {
      return LumaCard(
        child: SizedBox(
          height: 200,
          child: Center(
            child: Text(
              t.aiLeaderboardInsightsNotEnoughPriced(scoreMetric.label),
              style: TextStyle(color: luma.textMuted),
            ),
          ),
        ),
      );
    }

    final frontier = frontierOf(models,
        costMetric: AiMetric.blendedPrice, scoreMetric: scoreMetric);
    final frontierIds = frontier.map((p) => p.model.id).toSet();
    bool onFrontier(AiFrontierPoint p) => frontierIds.contains(p.model.id);

    double sx(double cost) => math.log(cost) / math.ln10;

    final logCosts = [for (final p in all) sx(p.cost)];
    final minX = logCosts.reduce(math.min) - 0.12;
    final maxX = logCosts.reduce(math.max) + 0.12;
    final xTicks = _logTicks(
        math.pow(10, minX).toDouble(), math.pow(10, maxX).toDouble());

    final scores = [for (final p in all) p.score];
    final yAxis = _niceAxis(scores.reduce(math.min), scores.reduce(math.max));

    // Dominated points first, so frontier dots always paint on top of them.
    final ordered = [
      ...all.where((p) => !onFrontier(p)),
      ...all.where(onFrontier),
    ];

    final labelStyle = TextStyle(color: luma.textMuted, fontSize: 10);

    return LumaCard(
      child: SizedBox(
        height: 340,
        child: LayoutBuilder(builder: (context, constraints) {
          final size = Size(constraints.maxWidth, constraints.maxHeight);
          final plot = Rect.fromLTRB(
            _kAxisNameSize + _kLeftReserved + _kBorderWidth,
            _kBorderWidth,
            size.width - _kBorderWidth,
            size.height - _kAxisNameSize - _kBottomReserved - _kBorderWidth,
          );
          Offset toPx(double cost, double score) => Offset(
                plot.left + (sx(cost) - minX) / (maxX - minX) * plot.width,
                plot.bottom -
                    (score - yAxis.min) / (yAxis.max - yAxis.min) * plot.height,
              );

          return Stack(
            children: [
              // Under the chart: grid ticks, frontier step line, labels. Kept
              // underneath so hover tooltips always draw over them.
              Positioned.fill(
                child: CustomPaint(
                  painter: _FrontierBackdropPainter(
                    plot: plot,
                    xTicks: [
                      for (final v in xTicks)
                        (x: toPx(v, yAxis.min).dx, label: _tickLabel(v)),
                    ],
                    frontier: [
                      for (final p in frontier)
                        (at: toPx(p.cost, p.score), label: p.model.name),
                    ],
                    dominated: [
                      for (final p in all)
                        if (!onFrontier(p)) toPx(p.cost, p.score),
                    ],
                    gridColor: luma.border,
                    lineColor: luma.success,
                    tickStyle: labelStyle,
                    pointLabelStyle: TextStyle(
                      color: luma.textSecondary,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w500,
                    ),
                    labelBackground: luma.surface,
                  ),
                ),
              ),
              ScatterChart(
                ScatterChartData(
                  minX: minX,
                  maxX: maxX,
                  minY: yAxis.min,
                  maxY: yAxis.max,
                  gridData: FlGridData(
                    show: true,
                    // Vertical lines sit at the log ticks, which aren't evenly
                    // spaced, so the backdrop draws them.
                    drawVerticalLine: false,
                    horizontalInterval: yAxis.step,
                    getDrawingHorizontalLine: (_) =>
                        FlLine(color: luma.border, strokeWidth: 1),
                  ),
                  borderData: FlBorderData(
                    show: true,
                    border: Border.all(color: luma.border, width: _kBorderWidth),
                  ),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false)),
                    rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false)),
                    bottomTitles: AxisTitles(
                      axisNameSize: _kAxisNameSize,
                      axisNameWidget: Text(
                          t.aiLeaderboardInsightsBlendedCostAxis,
                          style: TextStyle(
                              color: luma.textMuted, fontSize: 11)),
                      // Space only: the backdrop paints the log tick labels.
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: _kBottomReserved,
                        interval: maxX - minX,
                        getTitlesWidget: (_, _) => const SizedBox.shrink(),
                      ),
                    ),
                    leftTitles: AxisTitles(
                      axisNameSize: _kAxisNameSize,
                      axisNameWidget: Text(scoreMetric.label,
                          style: TextStyle(
                              color: luma.textMuted, fontSize: 11)),
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: _kLeftReserved,
                        interval: yAxis.step,
                        getTitlesWidget: (value, meta) => SideTitleWidget(
                          meta: meta,
                          child: Text(
                            value.toStringAsFixed(
                                yAxis.step % 1 == 0 ? 0 : 1),
                            style: labelStyle,
                          ),
                        ),
                      ),
                    ),
                  ),
                  scatterSpots: [
                    for (final p in ordered)
                      ScatterSpot(
                        sx(p.cost),
                        p.score,
                        dotPainter: onFrontier(p)
                            ? FlDotCirclePainter(
                                radius: _kFrontierRadius,
                                color: luma.success,
                                strokeWidth: 2,
                                strokeColor: luma.surface,
                              )
                            : FlDotCirclePainter(
                                radius: _kDominatedRadius,
                                // Translucent so stacked models read as a
                                // darker cluster instead of one dot.
                                color: luma.textSecondary
                                    .withValues(alpha: 0.5),
                                strokeWidth: 0,
                              ),
                      ),
                  ],
                  scatterTouchData: ScatterTouchData(
                    touchSpotThreshold: 12,
                    touchTooltipData: ScatterTouchTooltipData(
                      getTooltipColor: (_) => luma.surfaceHover,
                      tooltipBorder: BorderSide(color: luma.border),
                      tooltipRoundedRadius: 8,
                      tooltipPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      maxContentWidth: 240,
                      fitInsideHorizontally: true,
                      fitInsideVertically: true,
                      getTooltipItems: (spot) {
                        final match = all.firstWhere(
                          (p) =>
                              (sx(p.cost) - spot.x).abs() < 1e-6 &&
                              (p.score - spot.y).abs() < 1e-6,
                          orElse: () => all.first,
                        );
                        return ScatterTooltipItem(
                          '${match.model.name}\n',
                          textStyle: TextStyle(
                            color: luma.textPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                          textAlign: TextAlign.start,
                          children: [
                            TextSpan(
                              text: '${formatPrice(match.cost)}/M · '
                                  '${scoreMetric.label} '
                                  '${match.score.toStringAsFixed(1)}',
                              style: TextStyle(
                                color: luma.textSecondary,
                                fontSize: 11,
                                fontWeight: FontWeight.w400,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ],
          );
        }),
      ),
    );
  }
}

/// Round-number ticks for a log axis spanning [lo]..[hi]: 1-2-5 per decade
/// on a narrow range, 1-3 on a typical one, decades only on a very wide one.
List<double> _logTicks(double lo, double hi) {
  final decades = math.log(hi / lo) / math.ln10;
  final mantissas = decades > 4.5
      ? const [1.0]
      : decades > 1.6
          ? const [1.0, 3.0]
          : const [1.0, 2.0, 5.0];
  final ticks = <double>[];
  final first = (math.log(lo) / math.ln10).floor();
  final last = (math.log(hi) / math.ln10).ceil();
  for (var k = first; k <= last; k++) {
    for (final m in mantissas) {
      final v = m * math.pow(10, k);
      if (v >= lo && v <= hi) ticks.add(v);
    }
  }
  return ticks;
}

String _tickLabel(double v) =>
    v >= 1 ? '\$${v.round()}' : '\$${v.toStringAsPrecision(1)}';

/// A linear axis on round numbers (1, 2, 2.5 or 5 × 10ⁿ steps, about seven
/// of them) that never dips below zero for all-positive data and leaves a
/// little headroom above the best score so its dot isn't clipped.
({double min, double max, double step}) _niceAxis(double lo, double hi) {
  final span = math.max(hi - lo, 1.0);
  final raw = span / 7;
  final mag = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
  final norm = raw / mag;
  final step = (norm <= 1
          ? 1
          : norm <= 2
              ? 2
              : norm <= 2.5
                  ? 2.5
                  : norm <= 5
                      ? 5
                      : 10) *
      mag;
  var min = (lo / step).floor() * step;
  if (lo >= 0 && min < 0) min = 0;
  var max = (hi / step).ceil() * step;
  if (max - hi < step * 0.25) max += step;
  return (min: min, max: max, step: step);
}

/// Paints everything the scatter chart can't: vertical grid lines and labels
/// at uneven log ticks, the pareto frontier as a step line with the
/// dominated region faintly shaded, and name labels on frontier models.
class _FrontierBackdropPainter extends CustomPainter {
  _FrontierBackdropPainter({
    required this.plot,
    required this.xTicks,
    required this.frontier,
    required this.dominated,
    required this.gridColor,
    required this.lineColor,
    required this.tickStyle,
    required this.pointLabelStyle,
    required this.labelBackground,
  });

  final Rect plot;
  final List<({double x, String label})> xTicks;
  final List<({Offset at, String label})> frontier;
  final List<Offset> dominated;
  final Color gridColor;
  final Color lineColor;
  final TextStyle tickStyle;
  final TextStyle pointLabelStyle;
  final Color labelBackground;

  @override
  void paint(Canvas canvas, Size size) {
    _paintTicks(canvas, size);

    canvas.save();
    canvas.clipRect(plot);
    _paintFrontier(canvas);
    canvas.restore();

    _paintPointLabels(canvas);
  }

  void _paintTicks(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    var lastRight = double.negativeInfinity;
    for (final tick in xTicks) {
      canvas.drawLine(
          Offset(tick.x, plot.top), Offset(tick.x, plot.bottom), grid);
      final tp = TextPainter(
        text: TextSpan(text: tick.label, style: tickStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      final left =
          (tick.x - tp.width / 2).clamp(0.0, size.width - tp.width);
      // Skip a label rather than let two overlap on a narrow card.
      if (left < lastRight + 6) continue;
      tp.paint(canvas, Offset(left, plot.bottom + 5));
      lastRight = left + tp.width;
    }
  }

  void _paintFrontier(Canvas canvas) {
    if (frontier.isEmpty) return;
    final pts = [for (final p in frontier) p.at];

    // A staircase, not straight segments: between two frontier models the
    // best score you can actually buy is the cheaper one's, until the next
    // model's price is reached. A diagonal would imply models that don't
    // exist. The last step runs on to the right edge.
    final line = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length; i++) {
      line
        ..lineTo(pts[i].dx, pts[i - 1].dy)
        ..lineTo(pts[i].dx, pts[i].dy);
    }
    line.lineTo(plot.right, pts.last.dy);

    final shade = Path.from(line)
      ..lineTo(plot.right, plot.bottom)
      ..lineTo(pts.first.dx, plot.bottom)
      ..close();
    canvas.drawPath(shade, Paint()..color = lineColor.withValues(alpha: 0.06));
    canvas.drawPath(
      line,
      Paint()
        ..color = lineColor.withValues(alpha: 0.75)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
  }

  /// Greedy placement: try a few spots around each frontier dot and take the
  /// first that stays inside the plot and clear of other labels and dots.
  /// A label that fits nowhere is dropped; hovering still names the model.
  void _paintPointLabels(Canvas canvas) {
    const gap = 4.0;
    const padX = 4.0;
    const padY = 1.5;
    final dotRects = [
      for (final p in frontier)
        Rect.fromCircle(center: p.at, radius: _kFrontierRadius + 1),
    ];
    final grayRects = [
      for (final p in dominated)
        Rect.fromCircle(center: p, radius: _kDominatedRadius),
    ];
    final placed = <Rect>[];
    final bounds = plot.deflate(2);

    for (final p in frontier) {
      final tp = TextPainter(
        text: TextSpan(text: p.label, style: pointLabelStyle),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: 140);
      final w = tp.width + padX * 2;
      final h = tp.height + padY * 2;
      final c = p.at;
      const r = _kFrontierRadius;
      final candidates = [
        Rect.fromLTWH(c.dx - w / 2, c.dy - r - gap - h, w, h), // above
        Rect.fromLTWH(c.dx + r + gap, c.dy - h / 2, w, h), // right
        Rect.fromLTWH(c.dx - r - gap - w, c.dy - h / 2, w, h), // left
        Rect.fromLTWH(c.dx - w / 2, c.dy + r + gap, w, h), // below
        Rect.fromLTWH(c.dx - w, c.dy - r - gap - h, w, h), // above-left
        Rect.fromLTWH(c.dx, c.dy + r + gap, w, h), // below-right
      ];

      bool fits(Rect rect, {required bool avoidGray}) {
        if (!bounds.contains(rect.topLeft) ||
            !bounds.contains(rect.bottomRight)) {
          return false;
        }
        final padded = rect.inflate(1);
        if (placed.any(padded.overlaps)) return false;
        if (dotRects.any(padded.overlaps)) return false;
        if (avoidGray && grayRects.any(padded.overlaps)) return false;
        return true;
      }

      // Prefer a clean spot; settle for one over grey dots before giving up.
      final spot = candidates
              .where((rect) => fits(rect, avoidGray: true))
              .firstOrNull ??
          candidates.where((rect) => fits(rect, avoidGray: false)).firstOrNull;
      if (spot == null) continue;

      placed.add(spot);
      canvas.drawRRect(
        RRect.fromRectAndRadius(spot, const Radius.circular(4)),
        Paint()..color = labelBackground.withValues(alpha: 0.85),
      );
      tp.paint(canvas, Offset(spot.left + padX, spot.top + padY));
    }
  }

  @override
  bool shouldRepaint(_FrontierBackdropPainter old) =>
      old.plot != plot ||
      old.frontier != frontier ||
      old.dominated != dominated ||
      old.xTicks != xTicks ||
      old.gridColor != gridColor ||
      old.lineColor != lineColor ||
      old.labelBackground != labelBackground;
}

// ─── Best by task ───────────────────────────────────────────────────────────

enum _TaskKind { reasoning, coding, fastest, cheapest, largest }

class _TaskSpec {
  const _TaskSpec(this.kind, this.metric, this.icon);
  final _TaskKind kind;
  final AiMetric metric;
  final IconData icon;

  String label(L t) => switch (kind) {
        _TaskKind.reasoning => t.aiLeaderboardInsightsTaskReasoning,
        _TaskKind.coding => t.aiLeaderboardInsightsTaskCoding,
        _TaskKind.fastest => t.aiLeaderboardInsightsTaskFastest,
        _TaskKind.cheapest => t.aiLeaderboardInsightsTaskCheapest,
        _TaskKind.largest => t.aiLeaderboardInsightsTaskLargest,
      };
}

const List<_TaskSpec> _kTasks = [
  _TaskSpec(_TaskKind.reasoning, AiMetric.reasoning, Icons.psychology_outlined),
  // Artificial Analysis stopped publishing its Coding and Agentic indices, so
  // "best for coding" goes by the Code Arena rating instead.
  _TaskSpec(_TaskKind.coding, AiMetric.codeArena, Icons.code_rounded),
  _TaskSpec(_TaskKind.fastest, AiMetric.speed, Icons.bolt_rounded),
  _TaskSpec(_TaskKind.cheapest, AiMetric.blendedPrice, Icons.savings_outlined),
  _TaskSpec(_TaskKind.largest, AiMetric.context, Icons.unfold_more_rounded),
];

class _BestByTask extends StatelessWidget {
  const _BestByTask({required this.models});

  final List<AiModel> models;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 900
            ? 3
            : constraints.maxWidth >= 560
                ? 2
                : 1;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final task in _kTasks)
              SizedBox(
                width: (constraints.maxWidth - (columns - 1) * 12) / columns,
                child: _TaskCard(task: task, model: bestAt(models, task.metric)),
              ),
          ],
        );
      },
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({required this.task, required this.model});

  final _TaskSpec task;
  final AiModel? model;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final value = model == null ? null : task.metric.valueOf(model!);
    return LumaCard(
      child: InkWell(
        onTap: model == null
            ? null
            : () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => AiModelDetailPage(modelId: model!.id),
                )),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: luma.accentSubtle,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(task.icon, size: 19, color: luma.accent),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(task.label(t),
                      style: TextStyle(color: luma.textMuted, fontSize: 11)),
                  Text(
                    model?.name ?? '–',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: luma.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (value != null)
                    Text(
                      task.metric.format(value),
                      style: TextStyle(color: luma.textSecondary, fontSize: 12),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── News ───────────────────────────────────────────────────────────────────

/// A responsive card grid, wide cards on a wide window and a single column
/// on a narrow one — the same breakpoint math as [_BestByTask].
class _NewsList extends StatelessWidget {
  const _NewsList({required this.items});

  final List<AiNewsItem> items;

  @override
  Widget build(BuildContext context) {
    final textScaler = MediaQuery.textScalerOf(context);
    final border = context.lumaDecor.borderWidth * 2;
    // Reserve space for the maximum body height (meta row + 2-line title +
    // 2-line summary) so every card across all rows has the exact same size.
    final metaHeight = math.max(
      15.0,
      (textScaler.scale(11) * 1.3).ceilToDouble(),
    );
    final titleHeight = (textScaler.scale(14) * 1.3 * 2).ceilToDouble();
    final summaryHeight = (textScaler.scale(12.5) * 1.4 * 2).ceilToDouble();
    final bodyHeight = 28 + metaHeight + 5 + titleHeight + 5 + summaryHeight + 4;

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 920
            ? 3
            : constraints.maxWidth >= 560
                ? 2
                : 1;
        final width = (constraints.maxWidth - (columns - 1) * 14) / columns;
        final bannerHeight = (width - border) / 2;
        final cardHeight = border + bannerHeight + 2 + bodyHeight;
        return Wrap(
          spacing: 14,
          runSpacing: 14,
          children: [
            for (final item in items.take(9))
              SizedBox(
                width: width,
                height: cardHeight,
                child: _NewsCard(item: item),
              ),
          ],
        );
      },
    );
  }
}

class _NewsCard extends StatefulWidget {
  const _NewsCard({required this.item});

  final AiNewsItem item;

  @override
  State<_NewsCard> createState() => _NewsCardState();
}

class _NewsCardState extends State<_NewsCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final luma = context.luma;
    final brand = newsSourceColor(item.source);
    final still = MediaQuery.disableAnimationsOf(context);
    const motion = Duration(milliseconds: 240);
    return LumaCard(
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(context.lumaDecor.cardRadius),
        child: InkWell(
          onTap: () => openWebLink(item.url),
          onHover: (hovered) => setState(() => _hovered = hovered),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 2,
                child: ClipRect(
                  child: AnimatedScale(
                    scale: _hovered && !still ? 1.04 : 1,
                    duration: still ? Duration.zero : motion,
                    curve: Curves.easeOutCubic,
                    child: _NewsBanner(item: item, brand: brand),
                  ),
                ),
              ),
              AnimatedContainer(
                duration: still ? Duration.zero : motion,
                height: 2,
                color: brand.withValues(alpha: _hovered ? 0.95 : 0.45),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              item.publishedAt == null
                                  ? item.source
                                  : relativeDay(item.publishedAt!),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: luma.textMuted,
                                fontSize: 11,
                                height: 1.3,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.north_east_rounded,
                            size: 15,
                            color: _hovered ? brand : luma.textMuted,
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: luma.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          height: 1.3,
                        ),
                      ),
                      if (item.summary != null) ...[
                        const SizedBox(height: 5),
                        Flexible(
                          child: Text(
                            _firstSentence(item.summary!),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: luma.textMuted,
                              fontSize: 12.5,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The card's top banner: the article's own lead image when the feed
/// supplied one, or — since most of the feeds here never do — generated
/// cover art in the source's colour. Either way the source's masthead sits
/// bottom-left, so every card is identifiable at a glance.
class _NewsBanner extends StatelessWidget {
  const _NewsBanner({required this.item, required this.brand});

  final AiNewsItem item;
  final Color brand;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final art = RepaintBoundary(
      child: CustomPaint(
        painter: _BannerArtPainter(
          brand: brand,
          seed: _stableSeed(item.id.isEmpty ? item.url : item.id),
          dark: dark,
          monogram: newsSourceInitials(item.source),
        ),
      ),
    );
    final hasImage = item.imageUrl != null;
    final published = item.publishedAt;
    final fresh =
        published != null &&
        DateTime.now().difference(published) < const Duration(hours: 48);

    return Stack(
      fit: StackFit.expand,
      children: [
        if (hasImage)
          Image.network(
            item.imageUrl!,
            fit: BoxFit.cover,
            loadingBuilder: (context, child, progress) =>
                progress == null ? child : art,
            errorBuilder: (context, error, stack) => art,
          )
        else
          art,
        if (hasImage)
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0.45, 1],
                colors: [Color(0x00000000), Color(0x99000000)],
              ),
            ),
          ),
        Positioned(
          left: 14,
          right: 14,
          bottom: 12,
          child: _SourceMasthead(
            source: item.source,
            brand: brand,
            onDark: hasImage || dark,
          ),
        ),
        if (fresh)
          Positioned(top: 12, right: 12, child: _FreshPill(brand: brand)),
      ],
    );
  }
}

/// The source's mark and name, set like a publication masthead.
class _SourceMasthead extends StatelessWidget {
  const _SourceMasthead({
    required this.source,
    required this.brand,
    required this.onDark,
  });

  final String source;
  final Color brand;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final vendor = kNewsSourceVendor[source];
    return Row(
      children: [
        if (vendor != null)
          VendorLogo(vendor: vendor, vendorName: source, size: 26)
        else
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: brand,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(color: brand.withValues(alpha: 0.45), blurRadius: 10),
              ],
            ),
            child: Text(
              newsSourceInitials(source),
              style: TextStyle(
                color: _inkOn(brand),
                fontSize: 9.5,
                fontWeight: FontWeight.w800,
                height: 1,
              ),
            ),
          ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            source,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: onDark ? Colors.white : const Color(0xFF14121A),
              fontSize: 14,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.1,
              shadows: onDark
                  ? const [Shadow(color: Color(0x66000000), blurRadius: 6)]
                  : null,
            ),
          ),
        ),
      ],
    );
  }
}

/// Flags an article from the last two days.
class _FreshPill extends StatelessWidget {
  const _FreshPill({required this.brand});

  final Color brand;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: brand,
        borderRadius: BorderRadius.circular(context.lumaDecor.pillRadius),
      ),
      child: Text(
        t.aiLeaderboardInsightsNewBadge,
        style: TextStyle(
          color: _inkOn(brand),
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}

/// Black or white, whichever reads on [fill] — the brand colours run from
/// xAI's near-white to DeepSeek's indigo.
Color _inkOn(Color fill) =>
    fill.computeLuminance() > 0.4 ? const Color(0xFF14121A) : Colors.white;

/// FNV-1a over the key, so an article keeps the same cover art across runs
/// (`String.hashCode` makes no such promise).
int _stableSeed(String key) {
  var hash = 0x811c9dc5;
  for (final unit in key.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0x7fffffff;
  }
  return hash;
}

/// Cover art for an article with no image of its own: a wash in the
/// source's colour, two glows, one of four line motifs and an oversized
/// monogram, all placed by [seed] — every card from one source shares a
/// palette but no two look the same.
class _BannerArtPainter extends CustomPainter {
  _BannerArtPainter({
    required this.brand,
    required this.seed,
    required this.dark,
    required this.monogram,
  });

  final Color brand;
  final int seed;
  final bool dark;
  final String monogram;

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(seed);
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;
    final hsl = HSLColor.fromColor(brand);
    final sat = math.min(hsl.saturation, 0.8);
    final base = hsl.withSaturation(sat);
    final shifted = base.withHue((hsl.hue + 24 + rnd.nextDouble() * 36) % 360);
    final ink = dark ? Colors.white : Colors.black;

    final angle = rnd.nextDouble() * math.pi;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment(-math.cos(angle), -math.sin(angle)),
          end: Alignment(math.cos(angle), math.sin(angle)),
          colors: [
            base.withLightness(dark ? 0.20 : 0.84).toColor(),
            shifted
                .withSaturation(sat * 0.7)
                .withLightness(dark ? 0.07 : 0.95)
                .toColor(),
          ],
        ).createShader(rect),
    );

    final hot = Offset(
      w * (0.55 + rnd.nextDouble() * 0.4),
      h * (-0.1 + rnd.nextDouble() * 0.5),
    );
    _glow(
      canvas,
      hot,
      w * 0.6,
      base.withLightness(dark ? 0.55 : 0.62).toColor().withValues(alpha: 0.55),
    );
    _glow(
      canvas,
      Offset(w * rnd.nextDouble() * 0.4, h * (0.7 + rnd.nextDouble() * 0.4)),
      w * 0.45,
      shifted
          .withLightness(dark ? 0.5 : 0.7)
          .toColor()
          .withValues(alpha: dark ? 0.35 : 0.45),
    );

    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    switch (seed % 4) {
      case 0:
        final dot = Paint();
        for (var x = 8.0; x < w; x += 16) {
          for (var y = 8.0; y < h; y += 16) {
            dot.color = ink.withValues(alpha: 0.16 * (x / w));
            canvas.drawCircle(Offset(x, y), 1.2, dot);
          }
        }
      case 1:
        for (var r = 20.0; r < w; r += 20) {
          line.color = ink.withValues(alpha: 0.13 * (1 - r / w));
          canvas.drawCircle(hot, r, line);
        }
      case 2:
        line.color = ink.withValues(alpha: 0.07);
        for (var x = -h; x < w; x += 14) {
          canvas.drawLine(Offset(x, h), Offset(x + h, 0), line);
        }
      default:
        final nodes = [
          for (var i = 0; i < 7; i++)
            Offset(
              w * (0.4 + rnd.nextDouble() * 0.56),
              h * (0.08 + rnd.nextDouble() * 0.7),
            ),
        ];
        line.color = ink.withValues(alpha: 0.2);
        for (var i = 0; i < nodes.length; i++) {
          canvas.drawLine(nodes[i], nodes[(i + 1) % nodes.length], line);
          if (i.isEven) {
            canvas.drawLine(nodes[i], nodes[(i + 3) % nodes.length], line);
          }
        }
        final node = Paint()..color = ink.withValues(alpha: 0.45);
        for (final n in nodes) {
          canvas.drawCircle(n, 2.6, node);
        }
        canvas.drawCircle(
          nodes.first,
          7,
          line
            ..color = base.withLightness(dark ? 0.72 : 0.4).toColor()
            ..strokeWidth = 1.6,
        );
    }

    final mark = TextPainter(
      text: TextSpan(
        text: monogram,
        style: TextStyle(
          fontSize: h * 0.9,
          fontWeight: FontWeight.w900,
          height: 1,
          letterSpacing: -h * 0.04,
          color: ink.withValues(alpha: dark ? 0.08 : 0.07),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    mark.paint(canvas, Offset(w - mark.width * 0.9, h - mark.height * 0.8));
    mark.dispose();

    // Seats the masthead.
    final shade = dark ? Colors.black : Colors.white;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0.45, 1],
          colors: [shade.withValues(alpha: 0), shade.withValues(alpha: 0.35)],
        ).createShader(rect),
    );
  }

  void _glow(Canvas canvas, Offset center, double radius, Color color) {
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [color, color.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
  }

  @override
  bool shouldRepaint(_BannerArtPainter old) =>
      old.brand != brand ||
      old.seed != seed ||
      old.dark != dark ||
      old.monogram != monogram;
}

/// The excerpt shown under the title: just the opening sentence rather than
/// a mid-sentence cut wherever the 2-line clamp happens to land.
String _firstSentence(String text) {
  final match = RegExp(r'^.*?[.!?](?=\s|$)').firstMatch(text);
  return match == null ? text : match.group(0)!;
}
