import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import 'ai_benchmark_scope.dart';
import 'decider_results.dart';

/// AI Tools and Data → Tests → Decider Test: the results of one of the admin
/// dashboard's Decider tests, moderation or support emails. Decision models are scored on the server; this
/// page only shows each model's latest run, cost against accuracy.
class DeciderTestPage extends StatefulWidget {
  const DeciderTestPage({super.key, this.test = DeciderTest.moderation});

  final DeciderTest test;

  @override
  State<DeciderTestPage> createState() => _DeciderTestPageState();
}

class _DeciderTestPageState extends State<DeciderTestPage> {
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    AiBenchmarkScope.of(context).loadDecider(widget.test);
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final repo = AiBenchmarkScope.of(context);
    final test = widget.test;
    final loading = repo.deciderLoading(test);
    return Scaffold(
      backgroundColor: luma.background,
      appBar: AppBar(
        backgroundColor: luma.background,
        elevation: 0,
        title: Text(switch (test) {
          DeciderTest.moderation => t.aiTestDeciderTitle,
          DeciderTest.support => t.aiTestDeciderSupportTitle,
        }),
        actions: [
          if (repo.canRefresh)
            IconButton(
              tooltip: t.commonRefresh,
              icon: const Icon(Icons.refresh_rounded),
              onPressed: loading ? null : () => repo.loadDecider(test),
            ),
        ],
      ),
      body: ListenableBuilder(
        listenable: repo,
        builder: (context, _) {
          final board = repo.decider(test);
          return SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  switch (test) {
                    DeciderTest.moderation => t.aiDeciderIntro,
                    DeciderTest.support => t.aiDeciderSupportIntro,
                  },
                  style: TextStyle(color: luma.textSecondary, fontSize: 13),
                ),
                if (board != null && board.cases > 0) ...[
                  const SizedBox(height: 6),
                  Text(
                    t.aiDeciderSuiteLine(
                      '${board.cases}',
                      board.chance.toStringAsFixed(1),
                    ),
                    style: TextStyle(color: luma.textMuted, fontSize: 12),
                  ),
                ],
                const SizedBox(height: 20),
                if (board == null && repo.deciderLoading(test))
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(32),
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.4),
                      ),
                    ),
                  )
                else if (board == null || board.entries.isEmpty)
                  LumaEmptyState(
                    icon: switch (test) {
                      DeciderTest.moderation => Icons.gavel_rounded,
                      DeciderTest.support => Icons.support_agent_rounded,
                    },
                    title: t.aiDeciderEmpty,
                    subtitle: !repo.canRefresh
                        ? t.aiBenchmarkSignInToFetch
                        : repo.deciderError(test) ??
                            (board != null &&
                                    board.otherSuite + board.unfinished > 0
                                ? t.aiDeciderHidden(
                                    '${board.otherSuite}',
                                    '${board.unfinished}',
                                  )
                                : t.aiDeciderEmptyDetail),
                  )
                else ...[
                  LumaCard(child: _chart(context, board)),
                  const SizedBox(height: 20),
                  Text(
                    t.aiDeciderRanking,
                    style: TextStyle(
                      color: luma.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (final (i, e) in board.entries.indexed) ...[
                    _row(context, i + 1, e),
                    const SizedBox(height: 8),
                  ],
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _chart(BuildContext context, DeciderBoard board) {
    final luma = context.luma;
    final t = L.of(context);
    final vendors = {for (final e in board.entries) e.vendor}.toList()..sort();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t.aiDeciderChartTitle,
          style: TextStyle(
            color: luma.textPrimary,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 12),
        AspectRatio(
          aspectRatio: context.isPhoneWidth ? 1.1 : 2.1,
          child: DeciderChart(board: board),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 14,
          runSpacing: 6,
          children: [
            for (final v in vendors)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: deciderVendorColor(v),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    v,
                    style: TextStyle(color: luma.textSecondary, fontSize: 12),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }

  Widget _row(BuildContext context, int rank, DeciderEntry e) {
    final luma = context.luma;
    final t = L.of(context);
    final color = deciderVendorColor(e.vendor);
    return LumaCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          SizedBox(
            width: 28,
            child: Text(
              '$rank',
              style: TextStyle(
                color: luma.textMuted,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  e.shortName,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${e.vendor}${e.direct ? ' · ${t.aiDeciderDirect(e.providerLabel)}' : ''}'
                  ' · ${t.aiDeciderPerThousand(deciderMoney(e.costPer1k))}',
                  style: TextStyle(color: luma.textMuted, fontSize: 12),
                ),
                if (e.byQuestion.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    [
                      for (final q in e.byQuestion.entries)
                        '${_questionName(t, q.key)} ${q.value.toStringAsFixed(1)}%',
                    ].join(' · '),
                    style: TextStyle(color: luma.textSecondary, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
          Text(
            t.aiDeciderRight(e.accuracy.toStringAsFixed(1)),
            style: TextStyle(
              color: e.accuracy >= 50
                  ? luma.success
                  : e.accuracy >= 30
                      ? luma.warning
                      : luma.danger,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// How a suite's question is called on the page.
String _questionName(L t, String question) => switch (question) {
      'department' => t.aiDeciderDepartment,
      'urgency' => t.aiDeciderUrgency,
      _ => question,
    };

/// The cost against accuracy chart. Pointing at a dot or its name (tapping on
/// a phone) shows that model's results.
class DeciderChart extends StatefulWidget {
  const DeciderChart({super.key, required this.board});

  final DeciderBoard board;

  @override
  State<DeciderChart> createState() => _DeciderChartState();
}

class _DeciderChartState extends State<DeciderChart> {
  List<DeciderEntry> _hovered = const [];
  Offset _at = Offset.zero;

  @override
  void didUpdateWidget(DeciderChart old) {
    super.didUpdateWidget(old);
    if (old.board != widget.board) _hovered = const [];
  }

  void _point(Offset at, Size size) {
    final hits = DeciderChartLayout(widget.board, size).hitTest(at);
    if (hits.isEmpty && _hovered.isEmpty) return;
    setState(() {
      _hovered = hits;
      _at = at;
    });
  }

  void _clear() {
    if (_hovered.isEmpty) return;
    setState(() => _hovered = const []);
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        return TapRegion(
          onTapOutside: (_) => _clear(),
          child: MouseRegion(
            cursor: _hovered.isEmpty
                ? MouseCursor.defer
                : SystemMouseCursors.click,
            onHover: (e) => _point(e.localPosition, size),
            onExit: (_) => _clear(),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) => _point(d.localPosition, size),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: DeciderChartPainter(
                        board: widget.board,
                        hovered: _hovered,
                        text: luma.textMuted,
                        label: luma.textPrimary,
                        grid: luma.border,
                        accent: luma.accent,
                        danger: luma.danger,
                        warning: luma.warning,
                        axisLabel: t.aiDeciderCostAxis,
                        guessingLabel: t.aiDeciderGuessing(
                          widget.board.chance.toStringAsFixed(1),
                        ),
                        ceilingLabel: t.aiDeciderCeiling,
                        freeLabel: t.aiDeciderFree,
                      ),
                    ),
                  ),
                  if (_hovered.isNotEmpty)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomSingleChildLayout(
                          delegate: _TooltipPosition(_at),
                          child: _DeciderTooltip(entries: _hovered),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _TooltipPosition extends SingleChildLayoutDelegate {
  _TooltipPosition(this.at);

  final Offset at;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(maxWidth: math.min(280, constraints.maxWidth));

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    var dx = at.dx + 14;
    if (dx + childSize.width > size.width) dx = at.dx - 14 - childSize.width;
    final dy = math.min(at.dy + 14, size.height - childSize.height);
    return Offset(
      dx.clamp(0, math.max(0, size.width - childSize.width)),
      math.max(0, dy),
    );
  }

  @override
  bool shouldRelayout(_TooltipPosition old) => old.at != at;
}

/// The results of the model under the pointer. Models drawn on top of each
/// other are listed together, without their scores per skill.
class _DeciderTooltip extends StatelessWidget {
  const _DeciderTooltip({required this.entries});

  static const _most = 4;

  final List<DeciderEntry> entries;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final single = entries.length == 1;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: luma.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: luma.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x40000000),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: IntrinsicWidth(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, e) in entries.take(_most).indexed) ...[
              if (i > 0) Divider(height: 16, color: luma.border),
              ..._model(context, e, skills: single),
            ],
            if (entries.length > _most)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '+${entries.length - _most}',
                  style: TextStyle(color: luma.textMuted, fontSize: 12),
                ),
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _model(BuildContext context, DeciderEntry e,
      {required bool skills}) {
    final luma = context.luma;
    final t = L.of(context);
    String pct(double v) => '${v.toStringAsFixed(1)}%';
    Widget line(String name, String value) => Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  style: TextStyle(color: luma.textSecondary, fontSize: 12),
                ),
              ),
              const SizedBox(width: 16),
              Text(
                value,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        );
    return [
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: deciderVendorColor(e.vendor),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              e.shortName,
              style: TextStyle(
                color: luma.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 2),
      Text(
        '${e.vendor}${e.direct ? ' · ${t.aiDeciderDirect(e.providerLabel)}' : ''}',
        style: TextStyle(color: luma.textMuted, fontSize: 11.5),
      ),
      const SizedBox(height: 4),
      line(t.aiDeciderAccuracy, pct(e.accuracy)),
      for (final q in e.byQuestion.entries)
        line(_questionName(t, q.key), pct(q.value)),
      line(t.aiDeciderPTrue, pct(e.meanPTrue)),
      line(t.aiDeciderCostPerThousand, deciderMoney(e.costPer1k)),
      line(t.aiDeciderRunCost, deciderMoney(e.costUsd)),
      if (skills && e.bySkill.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text(
          t.aiDeciderBySkill,
          style: TextStyle(color: luma.textMuted, fontSize: 11.5),
        ),
        for (final skill in e.bySkill.keys.toList()..sort())
          line(skill, pct(e.bySkill[skill]!)),
      ],
    ];
  }
}

/// Where everything on the chart sits at one size, shared by the painter and
/// the pointer.
class DeciderChartLayout {
  DeciderChartLayout(this.board, this.size) {
    final costs = [
      for (final e in board.entries)
        if (e.costPer1k > 0) e.costPer1k,
    ];
    var low = costs.isEmpty
        ? -4
        : (math.log(costs.reduce(math.min)) / math.ln10).floor();
    var high = costs.isEmpty
        ? -2
        : (math.log(costs.reduce(math.max)) / math.ln10).ceil();
    if (high - low < 2) {
      low -= 1;
      high += 1;
    }
    lo = low;
    hi = high;

    final placed = <Offset>[];
    final byCost = [...board.entries]
      ..sort((a, b) => a.costPer1k.compareTo(b.costPer1k));
    for (final e in byCost) {
      final p = Offset(x(e.costPer1k), y(e.accuracy));
      var ly = p.dy - 12;
      while (placed
          .any((q) => (q.dy - ly).abs() < 13 && (q.dx - p.dx).abs() < 150)) {
        ly -= 13;
      }
      placed.add(Offset(p.dx, ly));
      final rightSide = p.dx > size.width - 170;
      final name = TextPainter(
        text: TextSpan(
          text: labelOf(e),
          style: const TextStyle(fontSize: labelSize),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final anchor = Offset(p.dx + (rightSide ? -9 : 9), ly);
      points.add((
        entry: e,
        dot: p,
        anchor: anchor,
        rightSide: rightSide,
        label: Rect.fromLTWH(
          rightSide ? anchor.dx - name.width : anchor.dx,
          anchor.dy - name.height / 2,
          name.width,
          name.height,
        ),
      ));
      name.dispose();
    }
  }

  static const left = 44.0, right = 12.0, top = 10.0, bottom = 40.0;
  static const freeGap = 34.0, labelSize = 11.5, reach = 9.0;

  static String labelOf(DeciderEntry e) =>
      '${e.shortName} · ${e.accuracy.toStringAsFixed(1)}%';

  final DeciderBoard board;
  final Size size;
  late final int lo, hi;

  /// Cheapest first, the order they are drawn in.
  final points = <({
    DeciderEntry entry,
    Offset dot,
    Offset anchor,
    bool rightSide,
    Rect label,
  })>[];

  double get plotLeft => left;
  double get plotRight => size.width - right;
  double get plotTop => top;
  double get plotBottom => size.height - bottom;

  double x(double c) => c > 0
      ? plotLeft +
          freeGap +
          (math.log(c) / math.ln10 - lo) /
              (hi - lo) *
              (plotRight - plotLeft - freeGap)
      : plotLeft + 10;

  double y(double v) => plotTop + (1 - v / 100) * (plotBottom - plotTop);

  /// Every model whose dot is under [at], nearest first; failing that, the one
  /// whose name is.
  List<DeciderEntry> hitTest(Offset at) {
    final dots = [
      for (final p in points)
        if ((p.dot - at).distance <= reach) p,
    ]..sort((a, b) => (a.dot - at).distance.compareTo((b.dot - at).distance));
    if (dots.isNotEmpty) return [for (final p in dots) p.entry];
    for (final p in points.reversed) {
      if (p.label.contains(at)) return [p.entry];
    }
    return const [];
  }
}

/// Cost per 1,000 cases (log scale) across, accuracy up. One dot per model
/// in its company's colour, the cost/accuracy frontier as a line, and
/// guides for random guessing and the suite's 50% ceiling.
class DeciderChartPainter extends CustomPainter {
  DeciderChartPainter({
    required this.board,
    this.hovered = const [],
    required this.text,
    required this.label,
    required this.grid,
    required this.accent,
    required this.danger,
    required this.warning,
    required this.axisLabel,
    required this.guessingLabel,
    required this.ceilingLabel,
    required this.freeLabel,
  });

  final DeciderBoard board;
  final List<DeciderEntry> hovered;
  final Color text;
  final Color label;
  final Color grid;
  final Color accent;
  final Color danger;
  final Color warning;
  final String axisLabel;
  final String guessingLabel;
  final String ceilingLabel;
  final String freeLabel;

  void _text(Canvas canvas, String s, Offset at, Color color,
      {double size = 11, TextAlign align = TextAlign.left, FontWeight? weight}) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(color: color, fontSize: size, fontWeight: weight),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final dx = switch (align) {
      TextAlign.right => at.dx - tp.width,
      TextAlign.center => at.dx - tp.width / 2,
      _ => at.dx,
    };
    tp.paint(canvas, Offset(dx, at.dy - tp.height / 2));
  }

  void _dashed(Canvas canvas, double y, double x0, double x1, Paint paint,
      double dash, double gap) {
    for (var x = x0; x < x1; x += dash + gap) {
      canvas.drawLine(Offset(x, y), Offset(math.min(x + dash, x1), y), paint);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height;
    final layout = DeciderChartLayout(board, size);
    final plotLeft = layout.plotLeft, plotRight = layout.plotRight;
    final plotTop = layout.plotTop, plotBottom = layout.plotBottom;
    final lo = layout.lo, hi = layout.hi;
    final x = layout.x, y = layout.y;

    final gridPaint = Paint()
      ..color = grid.withValues(alpha: 0.6)
      ..strokeWidth = 1;
    for (var v = 0; v <= 100; v += 20) {
      canvas.drawLine(Offset(plotLeft, y(v.toDouble())),
          Offset(plotRight, y(v.toDouble())), gridPaint);
      _text(canvas, '$v%', Offset(plotLeft - 6, y(v.toDouble())), text,
          align: TextAlign.right);
    }
    for (var e = lo; e <= hi; e++) {
      final c = math.pow(10, e).toDouble();
      canvas.drawLine(Offset(x(c), plotTop), Offset(x(c), plotBottom), gridPaint);
      _text(canvas, deciderMoney(c), Offset(x(c), plotBottom + 12), text,
          align: TextAlign.center);
    }
    if (board.entries.any((e) => e.costPer1k <= 0)) {
      _text(canvas, freeLabel, Offset(plotLeft + 10, plotBottom + 12), text,
          align: TextAlign.center);
    }
    _text(canvas, axisLabel, Offset((plotLeft + plotRight) / 2, h - 8), text,
        align: TextAlign.center);

    final ceiling = Paint()
      ..color = warning.withValues(alpha: 0.75)
      ..strokeWidth = 1;
    _dashed(canvas, y(50), plotLeft, plotRight, ceiling, 2, 4);
    _text(canvas, ceilingLabel, Offset(plotRight, y(50) - 9), text,
        align: TextAlign.right);
    if (board.chance > 0) {
      final guess = Paint()
        ..color = danger.withValues(alpha: 0.7)
        ..strokeWidth = 1;
      _dashed(canvas, y(board.chance), plotLeft, plotRight, guess, 5, 4);
      _text(canvas, guessingLabel, Offset(plotRight, y(board.chance) - 9), text,
          align: TextAlign.right);
    }

    final front = board.frontier;
    if (front.length > 1) {
      final path = Path()
        ..moveTo(x(front.first.costPer1k), y(front.first.accuracy));
      for (final e in front.skip(1)) {
        path.lineTo(x(e.costPer1k), y(e.accuracy));
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = accent.withValues(alpha: 0.5)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }

    for (final point in layout.points) {
      final e = point.entry, p = point.dot;
      final radius = front.contains(e) ? 7.0 : 6.0;
      if (hovered.contains(e)) {
        canvas.drawCircle(p, radius + 5,
            Paint()..color = deciderVendorColor(e.vendor).withValues(alpha: 0.3));
      }
      canvas.drawCircle(
          p, radius, Paint()..color = deciderVendorColor(e.vendor));
      canvas.drawCircle(
        p,
        radius,
        Paint()
          ..color = e.direct ? Colors.white : Colors.black.withValues(alpha: 0.5)
          ..style = PaintingStyle.stroke
          ..strokeWidth = e.direct ? 2 : 1.2,
      );
      _text(
        canvas,
        DeciderChartLayout.labelOf(e),
        point.anchor,
        label,
        size: DeciderChartLayout.labelSize,
        align: point.rightSide ? TextAlign.right : TextAlign.left,
      );
    }
  }

  @override
  bool shouldRepaint(DeciderChartPainter old) =>
      old.board != board ||
      old.hovered != hovered ||
      old.text != text ||
      old.label != label;
}
