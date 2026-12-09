import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app/widgets.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/luma_theme.dart';
import '../../settings/settings_scope.dart';
import '../stock_service.dart';

/// The portfolio (or one holding's) value over [range]. Hovering or dragging
/// across the line scrubs the header to the value at that moment.
class StocksChartCard extends StatefulWidget {
  const StocksChartCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.values,
    required this.times,
    required this.loading,
    required this.error,
    required this.range,
    required this.onRange,
    required this.onShowAll,
    this.height = 200,
  });

  final String title;
  final String subtitle;

  /// Euro value at each of [times].
  final List<double>? values;
  final List<DateTime>? times;
  final bool loading;
  final String? error;
  final ChartRange range;
  final ValueChanged<ChartRange> onRange;
  final VoidCallback? onShowAll;
  final double height;

  @override
  State<StocksChartCard> createState() => _StocksChartCardState();
}

class _StocksChartCardState extends State<StocksChartCard> {
  int? _hover;

  @override
  void didUpdateWidget(StocksChartCard old) {
    super.didUpdateWidget(old);
    if (old.values != widget.values) _hover = null;
  }

  void _scrub(double dx, double width, int count) {
    if (count < 2 || width <= 0) return;
    final i = (dx / width * (count - 1)).round().clamp(0, count - 1);
    if (i != _hover) setState(() => _hover = i);
  }

  String _timeLabel(DateTime t) {
    switch (widget.range) {
      case ChartRange.day:
        return DateFormat('HH:mm').format(t);
      case ChartRange.week:
        return DateFormat('EEE d MMM, HH:mm').format(t);
      case ChartRange.month:
      case ChartRange.sixMonths:
      case ChartRange.year:
        return DateFormat('d MMM yyyy').format(t);
    }
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final vals = widget.values;
    final times = widget.times;
    final hasData = vals != null && vals.length >= 2;
    final first = hasData ? vals.first : 0.0;
    final hover = hasData && _hover != null && _hover! < vals.length
        ? _hover
        : null;
    final shown = hasData ? vals[hover ?? vals.length - 1] : 0.0;
    final change = shown - first;
    final pct = (hasData && first != 0) ? change / first * 100 : 0.0;
    final up = hasData && vals.last >= first;
    final lineColor = up ? luma.success : luma.danger;
    final changeColor = change >= 0 ? luma.success : luma.danger;
    final high = hasData ? vals.reduce(math.max) : 0.0;
    final low = hasData ? vals.reduce(math.min) : 0.0;
    final hoverTime = hover != null && times != null && hover < times.length
        ? _timeLabel(times[hover])
        : null;

    return LumaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          widget.title,
                          style: TextStyle(
                            color: luma.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (widget.onShowAll != null)
                          MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: GestureDetector(
                              onTap: widget.onShowAll,
                              child: Text(
                                t.financeStocksShowAll,
                                style: TextStyle(
                                  color: luma.accent,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hoverTime ?? widget.subtitle,
                      style: TextStyle(color: luma.textMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              if (hasData)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      context.financeMoney.formatCents((shown * 100).round()),
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${context.financeMoney.formatSignedCents((change * 100).round())}  (${formatPct(pct)})',
                      style: TextStyle(
                        color: changeColor,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: widget.height,
            child: widget.loading
                ? Center(
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        valueColor: AlwaysStoppedAnimation(luma.accent),
                      ),
                    ),
                  )
                : !hasData
                ? Center(
                    child: Text(
                      widget.error ?? t.financeStocksNoChartData,
                      style: TextStyle(color: luma.textMuted, fontSize: 13),
                    ),
                  )
                : LayoutBuilder(
                    builder: (context, c) => MouseRegion(
                      cursor: SystemMouseCursors.precise,
                      onHover: (e) =>
                          _scrub(e.localPosition.dx, c.maxWidth, vals.length),
                      onExit: (_) => setState(() => _hover = null),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onHorizontalDragUpdate: (e) =>
                            _scrub(e.localPosition.dx, c.maxWidth, vals.length),
                        onHorizontalDragEnd: (_) =>
                            setState(() => _hover = null),
                        onTapDown: (e) =>
                            _scrub(e.localPosition.dx, c.maxWidth, vals.length),
                        child: CustomPaint(
                          painter: StocksLineChartPainter(
                            values: vals,
                            color: lineColor,
                            fillColor: lineColor.withValues(alpha: 0.14),
                            baselineColor: luma.textMuted.withValues(
                              alpha: 0.45,
                            ),
                            hoverColor: luma.textSecondary,
                            surfaceColor: luma.surface,
                            hoverIndex: hover,
                          ),
                          size: Size.infinite,
                        ),
                      ),
                    ),
                  ),
          ),
          if (hasData) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 28,
              runSpacing: 10,
              children: [
                _MiniStat(
                  label: t.financeStocksRangeStart,
                  value: context.financeMoney.formatCents(
                    (first * 100).round(),
                  ),
                ),
                _MiniStat(
                  label: t.financeStocksRangeHigh,
                  value: context.financeMoney.formatCents((high * 100).round()),
                ),
                _MiniStat(
                  label: t.financeStocksRangeLow,
                  value: context.financeMoney.formatCents((low * 100).round()),
                ),
                _MiniStat(
                  label: t.financeStocksRangeChange,
                  value: formatPct(
                    first == 0 ? 0 : (vals.last - first) / first * 100,
                  ),
                  color: up ? luma.success : luma.danger,
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          LumaSegmentedTabs(
            tabs: ChartRange.values.map((r) => r.label).toList(),
            selectedIndex: ChartRange.values.indexOf(widget.range),
            onSelect: (i) => widget.onRange(ChartRange.values[i]),
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value, this.color});
  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: luma.textMuted, fontSize: 11)),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            color: color ?? luma.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

/// A signed percentage with two decimals, e.g. "+0.53%".
String formatPct(double pct) =>
    '${pct >= 0 ? '+' : ''}${pct.toStringAsFixed(2)}%';

/// Area line chart with a dashed start-value baseline and an optional
/// crosshair at [hoverIndex].
class StocksLineChartPainter extends CustomPainter {
  StocksLineChartPainter({
    required this.values,
    required this.color,
    required this.fillColor,
    required this.baselineColor,
    required this.hoverColor,
    required this.surfaceColor,
    this.hoverIndex,
  });

  final List<double> values;
  final Color color;
  final Color fillColor;
  final Color baselineColor;
  final Color hoverColor;
  final Color surfaceColor;
  final int? hoverIndex;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    const padV = 8.0;
    final minV = values.reduce(math.min);
    final maxV = values.reduce(math.max);
    final span = (maxV - minV).abs() < 1e-9 ? 1.0 : (maxV - minV);
    final h = size.height;
    final w = size.width;

    double yOf(double v) => h - padV - ((v - minV) / span) * (h - 2 * padV);
    Offset pointAt(int i) =>
        Offset(i / (values.length - 1) * w, yOf(values[i]));

    final line = Path()..moveTo(pointAt(0).dx, pointAt(0).dy);
    for (var i = 1; i < values.length; i++) {
      final p = pointAt(i);
      line.lineTo(p.dx, p.dy);
    }

    final area = Path.from(line)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [fillColor, fillColor.withValues(alpha: 0)],
        ).createShader(Offset.zero & size),
    );

    final baseY = yOf(values.first);
    final dash = Paint()
      ..color = baselineColor
      ..strokeWidth = 1;
    for (var x = 0.0; x < w; x += 8) {
      canvas.drawLine(
        Offset(x, baseY),
        Offset(math.min(x + 4, w), baseY),
        dash,
      );
    }

    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );

    final hi = hoverIndex;
    if (hi != null && hi >= 0 && hi < values.length) {
      final p = pointAt(hi);
      canvas.drawLine(
        Offset(p.dx, 0),
        Offset(p.dx, h),
        Paint()
          ..color = hoverColor.withValues(alpha: 0.5)
          ..strokeWidth = 1,
      );
      canvas.drawCircle(p, 5.5, Paint()..color = surfaceColor);
      canvas.drawCircle(p, 4, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(StocksLineChartPainter old) =>
      old.values != values ||
      old.color != color ||
      old.hoverIndex != hoverIndex ||
      old.fillColor != fillColor;
}
