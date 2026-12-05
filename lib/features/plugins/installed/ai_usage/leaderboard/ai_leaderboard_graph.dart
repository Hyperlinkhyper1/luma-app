import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import 'ai_catalog_scope.dart';
import 'ai_leaderboard_metric.dart';
import 'ai_leaderboard_sort.dart' show vendorsOf;
import 'ai_model.dart';
import 'ai_pareto.dart';
import 'ai_vendor_style.dart';

/// The Leaderboard's **Graph** view: any two metrics plotted against each
/// other, with picked models highlighted.
///
/// Every model is one dot; hovering shows exactly what it is. The two axis
/// pickers can never both be set to the same metric — comparing a metric
/// against itself is always a straight line and never a question worth
/// asking, so the picker enforces it instead of leaving it to notice.
class AiLeaderboardGraphView extends StatefulWidget {
  const AiLeaderboardGraphView({super.key});

  @override
  State<AiLeaderboardGraphView> createState() => _AiLeaderboardGraphViewState();
}

class _AiLeaderboardGraphViewState extends State<AiLeaderboardGraphView> {
  AiMetric _x = AiMetric.blendedPrice;
  AiMetric _y = AiMetric.llmStats;
  bool _logX = true;
  bool _logY = false;
  final Set<String> _highlighted = {};
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    AiCatalogScope.of(context).load();
  }

  void _setX(AiMetric m) {
    setState(() {
      if (m == _y) _y = _x; // swap rather than collide
      _x = m;
      if (!_x.logUseful) _logX = false;
    });
  }

  void _setY(AiMetric m) {
    setState(() {
      if (m == _x) _x = _y;
      _y = m;
      if (!_y.logUseful) _logY = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final repo = AiCatalogScope.of(context);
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
        if (repo.catalog.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(24),
            child: LumaEmptyState(
              icon: Icons.scatter_plot_outlined,
              title: t.aiLeaderboardGraphEmptyTitle,
              subtitle: t.aiLeaderboardGraphEmptySubtitle,
            ),
          );
        }

        final models = repo.catalog.models;
        final points = pointsFor(models, _x, _y, logX: _logX, logY: _logY);

        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final chart = points.length < 2
                  ? Center(
                      child: Text(
                        t.aiLeaderboardGraphNotEnough(_x.label, _y.label),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: context.luma.textMuted),
                      ),
                    )
                  : _Scatter(
                      points: points,
                      x: _x,
                      y: _y,
                      logX: _logX,
                      logY: _logY,
                      highlighted: _highlighted,
                    );
              final controls = _AxisControls(
                x: _x,
                y: _y,
                logX: _logX,
                logY: _logY,
                onX: _setX,
                onY: _setY,
                onLogX: (v) => setState(() => _logX = v),
                onLogY: (v) => setState(() => _logY = v),
                models: models,
                highlighted: _highlighted,
                onToggleHighlight: (id) => setState(() {
                  if (!_highlighted.remove(id)) _highlighted.add(id);
                }),
              );
              if (constraints.maxWidth < 640) {
                return SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(height: 360, child: chart),
                      const SizedBox(height: 16),
                      controls,
                    ],
                  ),
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: chart),
                  const SizedBox(width: 16),
                  SizedBox(
                    width: 240,
                    child: SingleChildScrollView(child: controls),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}

class _AxisControls extends StatelessWidget {
  const _AxisControls({
    required this.x,
    required this.y,
    required this.logX,
    required this.logY,
    required this.onX,
    required this.onY,
    required this.onLogX,
    required this.onLogY,
    required this.models,
    required this.highlighted,
    required this.onToggleHighlight,
  });

  final AiMetric x;
  final AiMetric y;
  final bool logX;
  final bool logY;
  final ValueChanged<AiMetric> onX;
  final ValueChanged<AiMetric> onY;
  final ValueChanged<bool> onLogX;
  final ValueChanged<bool> onLogY;
  final List<AiModel> models;
  final Set<String> highlighted;
  final ValueChanged<String> onToggleHighlight;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(t.aiLeaderboardGraphXAxis, style: _labelStyle(luma)),
        const SizedBox(height: 6),
        // The other axis's metric is excluded here — plotting a value
        // against itself is never a useful question.
        _MetricDropdown(value: x, exclude: y, onChanged: onX),
        if (x.logUseful) ...[
          const SizedBox(height: 6),
          _LogToggle(value: logX, onChanged: onLogX),
        ],
        const SizedBox(height: 18),
        Text(t.aiLeaderboardGraphYAxis, style: _labelStyle(luma)),
        const SizedBox(height: 6),
        _MetricDropdown(value: y, exclude: x, onChanged: onY),
        if (y.logUseful) ...[
          const SizedBox(height: 6),
          _LogToggle(value: logY, onChanged: onLogY),
        ],
        const SizedBox(height: 22),
        Text(t.aiLeaderboardGraphVendors, style: _labelStyle(luma)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 6,
          children: [
            for (final vendor in vendorsOf(models))
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: vendorColor(vendor.key),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    vendor.name,
                    style: TextStyle(color: luma.textSecondary, fontSize: 11.5),
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: 22),
        Text(t.aiLeaderboardGraphHighlight, style: _labelStyle(luma)),
        const SizedBox(height: 4),
        Text(
          t.aiLeaderboardGraphHighlightHint,
          style: TextStyle(color: luma.textMuted, fontSize: 11),
        ),
        const SizedBox(height: 8),
        LumaCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: SizedBox(
            height: 260,
            child: ListView(
              shrinkWrap: true,
              primary: false,
              children: [
                for (final m in models)
                  _HighlightRow(
                    model: m,
                    selected: highlighted.contains(m.id),
                    onTap: () => onToggleHighlight(m.id),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  TextStyle _labelStyle(LumaPalette luma) => TextStyle(
    color: luma.textMuted,
    fontSize: 11,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.6,
  );
}

class _HighlightRow extends StatelessWidget {
  const _HighlightRow({
    required this.model,
    required this.selected,
    required this.onTap,
  });

  final AiModel model;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.check_box_rounded
                  : Icons.check_box_outline_blank_rounded,
              size: 17,
              color: selected ? luma.accent : luma.textMuted,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                model.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected ? luma.textPrimary : luma.textSecondary,
                  fontSize: 12.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricDropdown extends StatelessWidget {
  const _MetricDropdown({
    required this.value,
    required this.exclude,
    required this.onChanged,
  });

  final AiMetric value;
  final AiMetric exclude;
  final ValueChanged<AiMetric> onChanged;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: luma.surface,
        border: Border.all(color: luma.border),
        borderRadius: BorderRadius.circular(9),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<AiMetric>(
          value: value,
          isExpanded: true,
          dropdownColor: luma.surface,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: luma.textPrimary,
            fontSize: 13,
          ),
          items: [
            for (final m in AiMetric.values)
              DropdownMenuItem(
                // Disabled rather than omitted: the item stays visible so the
                // picker doesn't seem to have lost an option, it's just not
                // choosable while the other axis holds it.
                enabled: m != exclude,
                value: m,
                child: Text(
                  m.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: m == exclude ? TextStyle(color: luma.textMuted) : null,
                ),
              ),
          ],
          onChanged: (m) {
            if (m != null && m != exclude) onChanged(m);
          },
        ),
      ),
    );
  }
}

class _LogToggle extends StatelessWidget {
  const _LogToggle({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return Row(
      children: [
        Switch(
          value: value,
          onChanged: onChanged,
          activeThumbColor: luma.accent,
        ),
        const SizedBox(width: 4),
        Text(
          t.aiLeaderboardGraphLogScale,
          style: TextStyle(color: luma.textSecondary, fontSize: 12.5),
        ),
      ],
    );
  }
}

class _Scatter extends StatelessWidget {
  const _Scatter({
    required this.points,
    required this.x,
    required this.y,
    required this.logX,
    required this.logY,
    required this.highlighted,
  });

  final List<({AiModel model, double x, double y})> points;
  final AiMetric x;
  final AiMetric y;
  final bool logX;
  final bool logY;
  final Set<String> highlighted;

  static const _axisNameSize = 17.0;
  static const _leftTitleSize = 46.0;
  static const _bottomTitleSize = 26.0;
  static const _borderWidth = 1.0;

  double _scale(double v, bool log) => log ? math.log(v) / math.ln10 : v;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);

    final priceOnX = x.isPrice && y.isPerformance;
    final priceOnY = y.isPrice && x.isPerformance;
    final scoreMetric = priceOnX ? y : x;
    final scoreDirection = scoreMetric.higherIsBetter ? 1.0 : -1.0;
    final frontier = priceOnX || priceOnY
        ? paretoFrontier([
            for (final p in points)
              if ((priceOnX ? p.x : p.y) > 0)
                (
                  model: p.model,
                  cost: priceOnX ? p.x : p.y,
                  score: scoreDirection * (priceOnX ? p.y : p.x),
                ),
          ])
        : const <AiFrontierPoint>[];
    final showFrontier = frontier.length > 1;
    final frontierIds = {
      if (showFrontier)
        for (final p in frontier) p.model.id,
    };
    FlSpot frontierSpot(double cost, double score) {
      final performance = score * scoreDirection;
      return FlSpot(
        _scale(priceOnX ? cost : performance, logX),
        _scale(priceOnX ? performance : cost, logY),
      );
    }

    final anyHighlighted = highlighted.isNotEmpty;
    final spots = [
      for (final p in points)
        ScatterSpot(
          _scale(p.x, logX),
          _scale(p.y, logY),
          show: true,
          dotPainter: FlDotCirclePainter(
            radius: highlighted.contains(p.model.id) ? 9 : 5.5,
            color: highlighted.contains(p.model.id)
                ? luma.accent
                : vendorColor(
                    p.model.vendor,
                  ).withValues(alpha: anyHighlighted ? 0.35 : 1),
            strokeWidth:
                highlighted.contains(p.model.id) ||
                    frontierIds.contains(p.model.id)
                ? 2
                : 0,
            strokeColor: frontierIds.contains(p.model.id)
                ? luma.success
                : luma.textPrimary,
          ),
        ),
    ];

    final xs = [for (final spot in spots) spot.x];
    final ys = [for (final spot in spots) spot.y];
    final xPad = (xs.reduce(math.max) - xs.reduce(math.min)) * 0.08 + 0.01;
    final yPad = (ys.reduce(math.max) - ys.reduce(math.min)) * 0.08 + 0.01;
    final minX = xs.reduce(math.min) - xPad;
    final maxX = xs.reduce(math.max) + xPad;
    final minY = ys.reduce(math.min) - yPad;
    final maxY = ys.reduce(math.max) + yPad;
    final frontierLine = showFrontier
        ? LineChartData(
            minX: minX,
            maxX: maxX,
            minY: minY,
            maxY: maxY,
            titlesData: const FlTitlesData(show: false),
            gridData: const FlGridData(show: false),
            borderData: FlBorderData(show: false),
            lineTouchData: const LineTouchData(enabled: false),
            lineBarsData: [
              LineChartBarData(
                spots: [
                  frontierSpot(frontier.first.cost, frontier.first.score),
                  for (var i = 1; i < frontier.length; i++) ...[
                    frontierSpot(frontier[i].cost, frontier[i - 1].score),
                    frontierSpot(frontier[i].cost, frontier[i].score),
                  ],
                ],
                color: luma.success,
                barWidth: 2,
                isStrokeCapRound: true,
                dotData: const FlDotData(show: false),
              ),
            ],
          )
        : null;

    return LumaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 16,
            runSpacing: 6,
            children: [
              Text(
                t.aiLeaderboardGraphPlotted(points.length),
                style: TextStyle(color: luma.textSecondary, fontSize: 11.5),
              ),
              if (showFrontier)
                Tooltip(
                  message: t.aiLeaderboardGraphFrontierHelp,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 18,
                        height: 2,
                        decoration: BoxDecoration(
                          color: luma.success,
                          borderRadius: BorderRadius.circular(1),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          t.aiLeaderboardGraphFrontier,
                          style: TextStyle(
                            color: luma.textPrimary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final tickCount = ((constraints.maxWidth - _leftTitleSize) / 78)
                    .floor()
                    .clamp(2, 14);
                final rawInterval = (maxX - minX) / tickCount;
                final magnitude = math
                    .pow(10, (math.log(rawInterval) / math.ln10).floor())
                    .toDouble();
                final xInterval = [1, 2, 2.5, 5, 10]
                    .map((step) => step * magnitude)
                    .firstWhere((step) => step >= rawInterval);
                final grid = FlGridData(
                  verticalInterval: xInterval,
                  getDrawingHorizontalLine: (_) =>
                      FlLine(color: luma.border, strokeWidth: 1),
                  getDrawingVerticalLine: (_) =>
                      FlLine(color: luma.border, strokeWidth: 1),
                );

                return Stack(
                  fit: StackFit.expand,
                  children: [
                    if (frontierLine != null)
                      Positioned.fill(
                        // Match the scatter plot's title gutters and border.
                        left: _axisNameSize + _leftTitleSize + _borderWidth,
                        bottom: _axisNameSize + _bottomTitleSize + _borderWidth,
                        top: _borderWidth,
                        right: _borderWidth,
                        child: IgnorePointer(
                          child: LineChart(
                            frontierLine.copyWith(gridData: grid),
                            duration: Duration.zero,
                          ),
                        ),
                      ),
                    ScatterChart(
                      duration: Duration.zero,
                      ScatterChartData(
                        scatterSpots: spots,
                        minX: minX,
                        maxX: maxX,
                        minY: minY,
                        maxY: maxY,
                        gridData: frontierLine == null
                            ? grid
                            : const FlGridData(show: false),
                        borderData: FlBorderData(
                          show: true,
                          border: Border.all(
                            color: luma.border,
                            width: _borderWidth,
                          ),
                        ),
                        titlesData: FlTitlesData(
                          topTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          rightTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          bottomTitles: AxisTitles(
                            axisNameSize: _axisNameSize,
                            axisNameWidget: Text(
                              x.axisLabel,
                              style: TextStyle(
                                color: luma.textMuted,
                                fontSize: 11,
                              ),
                            ),
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: _bottomTitleSize,
                              interval: xInterval,
                              minIncluded: false,
                              maxIncluded: false,
                              getTitlesWidget: (value, meta) => Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  x.formatTick(
                                    logX
                                        ? math.pow(10, value).toDouble()
                                        : value,
                                  ),
                                  style: TextStyle(
                                    color: luma.textMuted,
                                    fontSize: 10,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          leftTitles: AxisTitles(
                            axisNameSize: _axisNameSize,
                            axisNameWidget: Text(
                              y.axisLabel,
                              style: TextStyle(
                                color: luma.textMuted,
                                fontSize: 11,
                              ),
                            ),
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: _leftTitleSize,
                              minIncluded: false,
                              maxIncluded: false,
                              getTitlesWidget: (value, meta) => Text(
                                y.formatTick(
                                  logY ? math.pow(10, value).toDouble() : value,
                                ),
                                style: TextStyle(
                                  color: luma.textMuted,
                                  fontSize: 10,
                                ),
                              ),
                            ),
                          ),
                        ),
                        scatterTouchData: ScatterTouchData(
                          // Dots on a 300+ model chart are necessarily small; without
                          // this the hoverable area is exactly the visual dot, which
                          // is smaller than a mouse can reliably land on.
                          touchSpotThreshold: 12,
                          touchTooltipData: ScatterTouchTooltipData(
                            getTooltipColor: (_) => luma.surfaceHover,
                            getTooltipItems: (spot) {
                              final index = spots.indexOf(spot);
                              if (index < 0 || index >= points.length) {
                                return null;
                              }
                              final p = points[index];
                              return ScatterTooltipItem(
                                '${p.model.name}\n'
                                '${x.label}: ${x.format(p.x)}   '
                                '${y.label}: ${y.format(p.y)}',
                                textStyle: TextStyle(
                                  color: luma.textPrimary,
                                  fontSize: 12,
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
