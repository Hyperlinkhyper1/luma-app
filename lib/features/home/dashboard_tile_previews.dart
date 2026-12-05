import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/luma_theme.dart';
import 'dashboard_extra_tiles.dart';

/// A miniature of what a dashboard tile looks like, drawn for the Add tile
/// picker. It is an illustration only: no scopes, no data, nothing that can
/// fail or take time, so every kind renders even before its plugin exists.
class DashboardTilePreview extends StatelessWidget {
  const DashboardTilePreview({
    super.key,
    required this.kind,
    required this.color,
  });
  final String kind;
  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: IgnorePointer(
      child: Padding(padding: const EdgeInsets.all(12), child: _body(context)),
    ),
  );

  Widget _body(BuildContext context) {
    final p = context.luma;
    return switch (kind) {
      'income' => _metric(p, '€2,480', p.success, const [2, 3, 2.5, 4, 3.6, 5]),
      'spending' => _metric(p, '€912', p.danger, const [4, 3, 3.5, 2.4, 3, 2]),
      'pots' => _pots(p),
      'investments' => _metric(p, '€7,315', p.success, const [
        2,
        2.6,
        2.2,
        3.4,
        3.1,
        4.4,
        4.9,
      ]),
      'shortcut' => _shortcut(p, Icons.smart_toy_rounded),
      'plugin' => _shortcut(p, Icons.extension_rounded),
      'recent_activity' => _rows(p, 3, trailing: true, leadingDot: true),
      'finance' => _finance(p),
      'note' => _note(p),
      'sticky' => _sticky(p),
      'minecraft' => _minecraft(p),
      'errands' => _checks(p),
      'stocks' => _chart(p, const [
        3,
        3.4,
        2.9,
        3.8,
        3.5,
        4.6,
        4.2,
        5.1,
      ], chip: '+2.4%'),
      'steam_game_price' => _steam(p),
      'cs2_skin_price' => _skin(p),
      'cs2_tracked_graph' => _multiChart(p),
      'github_graph' => _heatmap(p),
      'github_issues' => _issues(p),
      'ai_usage' => _ring(p),
      'calculator' => _calculator(p),
      'clock' => _bigText(p, '09:41', bar: true),
      'timer' => _bigText(p, '25:00', pill: Icons.play_arrow_rounded),
      'stopwatch' => _bigText(p, '00:42.7', pill: Icons.flag_rounded),
      'countdown' => _countdown(p),
      'quick_links' => _chips(p),
      'calendar' => _calendar(p),
      'time_progress' => _progress(p, [
        (.62, p.warning),
        (.45, p.accent),
        (.13, p.success),
        (.93, p.danger),
      ]),
      'pot_goals' => _progress(p, [
        (.8, p.accent),
        (.35, p.success),
        (.55, p.warning),
      ], labels: true),
      'recent_notes' => _rows(p, 3, icon: Icons.description_outlined),
      'top_spending' => _hbars(p),
      'upcoming_bills' => _bills(p),
      'cash_flow' => CustomPaint(
        size: Size.infinite,
        painter: CashFlowBarsPainter(
          const [(5, 3), (4, 4.5), (6, 3.2), (5.5, 4), (6.4, 3.6), (5, 2.4)],
          income: p.success,
          spending: p.danger,
          baseline: p.border,
        ),
      ),
      _ => Center(child: Icon(Icons.widgets_outlined, color: color, size: 36)),
    };
  }

  Widget _bar(
    LumaPalette p,
    double width, {
    double h = 6,
    Color? c,
    double a = 1,
  }) => Container(
    width: width,
    height: h,
    decoration: BoxDecoration(
      color: (c ?? p.textMuted).withValues(alpha: c == null ? .35 * a : a),
      borderRadius: BorderRadius.circular(h),
    ),
  );

  Widget _label(String text, Color c, {double size = 22}) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Text(
      text,
      maxLines: 1,
      style: TextStyle(
        fontSize: size,
        fontWeight: FontWeight.w900,
        letterSpacing: -.8,
        color: c,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    ),
  );

  Widget _metric(LumaPalette p, String amount, Color c, List<double> line) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _bar(p, 54),
          const SizedBox(height: 6),
          _label(amount, p.textPrimary),
          const SizedBox(height: 6),
          Expanded(child: _Spark(line, c)),
        ],
      );

  Widget _pots(LumaPalette p) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _bar(p, 54),
      const SizedBox(height: 6),
      _label('€1,250', p.textPrimary),
      const Spacer(),
      Row(
        children: [
          for (final (flex, c) in [
            (5, p.accent),
            (3, p.success),
            (2, p.warning),
          ])
            Expanded(
              flex: flex,
              child: Container(
                height: 10,
                margin: const EdgeInsets.only(right: 3),
                decoration: BoxDecoration(
                  color: c,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
        ],
      ),
    ],
  );

  Widget _shortcut(LumaPalette p, IconData icon) => Container(
    decoration: BoxDecoration(
      color: color.withValues(alpha: .14),
      borderRadius: BorderRadius.circular(14),
    ),
    padding: const EdgeInsets.all(12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: color, size: 26),
            const Spacer(),
            Icon(Icons.arrow_outward_rounded, color: color, size: 18),
          ],
        ),
        const Spacer(),
        _bar(p, 70, h: 8, c: p.textPrimary, a: .7),
        const SizedBox(height: 5),
        _bar(p, 100),
      ],
    ),
  );

  Widget _rows(
    LumaPalette p,
    int count, {
    bool trailing = false,
    bool leadingDot = false,
    IconData? icon,
  }) => Column(
    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
    children: [
      for (var i = 0; i < count; i++)
        Row(
          children: [
            if (icon != null)
              Icon(icon, size: 16, color: p.warning)
            else
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: [
                    p.success,
                    p.danger,
                    p.accent,
                  ][i % 3].withValues(alpha: leadingDot ? .8 : .3),
                ),
              ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _bar(p, [90.0, 64.0, 78.0][i % 3], c: p.textPrimary, a: .6),
                  const SizedBox(height: 4),
                  _bar(p, [52.0, 70.0, 40.0][i % 3], h: 4),
                ],
              ),
            ),
            if (trailing)
              _bar(p, 30, c: [p.success, p.danger, p.danger][i % 3]),
          ],
        ),
    ],
  );

  Widget _finance(LumaPalette p) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _bar(p, 70),
      const SizedBox(height: 6),
      _label('€3,904', p.accent, size: 26),
      const Spacer(),
      _bar(p, 110, h: 5),
      const SizedBox(height: 5),
      _bar(p, 84, h: 5),
    ],
  );

  Widget _note(LumaPalette p) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _bar(p, 80, h: 8, c: p.textPrimary, a: .7),
      const SizedBox(height: 10),
      for (final (done, w) in [(true, 70.0), (false, 96.0), (false, 56.0)])
        Padding(
          padding: const EdgeInsets.only(bottom: 7),
          child: Row(
            children: [
              _box(p, done, p.warning),
              const SizedBox(width: 7),
              _bar(p, w, a: done ? .6 : 1),
            ],
          ),
        ),
    ],
  );

  Widget _box(LumaPalette p, bool done, Color c) => Container(
    width: 13,
    height: 13,
    decoration: BoxDecoration(
      color: done ? c : null,
      border: Border.all(color: done ? c : p.textMuted, width: 1.5),
      borderRadius: BorderRadius.circular(4),
    ),
    child: done ? Icon(Icons.check_rounded, size: 10, color: p.surface) : null,
  );

  Widget _sticky(LumaPalette p) => Transform.rotate(
    angle: -.035,
    child: Container(
      decoration: BoxDecoration(
        color: p.warning.withValues(alpha: .22),
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(4),
          topRight: Radius.circular(4),
          bottomLeft: Radius.circular(4),
          bottomRight: Radius.circular(18),
        ),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final w in [100.0, 84.0, 92.0, 46.0])
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _bar(p, w, h: 5, c: p.warning, a: .8),
            ),
        ],
      ),
    ),
  );

  Widget _minecraft(LumaPalette p) => Row(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      SizedBox(
        width: 46,
        height: 46,
        child: Column(
          children: [
            Container(height: 14, color: const Color(0xFF5DA03A)),
            Expanded(child: Container(color: const Color(0xFF7A5434))),
          ],
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _bar(p, 70, h: 8, c: p.textPrimary, a: .7),
            const SizedBox(height: 5),
            _bar(p, 50, h: 4),
            const SizedBox(height: 10),
            _pill(p, Icons.play_arrow_rounded, p.success),
          ],
        ),
      ),
    ],
  );

  Widget _pill(LumaPalette p, IconData icon, Color c) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: c,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: p.surface),
        const SizedBox(width: 4),
        _bar(p, 22, h: 4, c: p.surface, a: .9),
      ],
    ),
  );

  Widget _checks(LumaPalette p) => Column(
    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
    children: [
      for (final (done, w) in [(true, 80.0), (false, 100.0), (false, 64.0)])
        Row(
          children: [
            _box(p, done, color),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _bar(p, w, c: p.textPrimary, a: done ? .3 : .6),
                  const SizedBox(height: 3),
                  _bar(p, 40, h: 4),
                ],
              ),
            ),
          ],
        ),
    ],
  );

  Widget _chart(LumaPalette p, List<double> line, {String? chip}) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          _bar(p, 44, h: 8, c: p.textPrimary, a: .7),
          const Spacer(),
          if (chip != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: p.success.withValues(alpha: .15),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                chip,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: p.success,
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 8),
      Expanded(child: _Spark(line, p.success)),
    ],
  );

  Widget _steam(LumaPalette p) => Row(
    children: [
      Container(
        width: 44,
        height: 62,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [color, color.withValues(alpha: .35)],
          ),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _bar(p, 70, h: 7, c: p.textPrimary, a: .7),
            const SizedBox(height: 8),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: p.success,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    '-60%',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      color: p.surface,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(child: _label('€11.99', p.textPrimary, size: 15)),
              ],
            ),
          ],
        ),
      ),
    ],
  );

  Widget _skin(LumaPalette p) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Transform.rotate(
            angle: math.pi / 4,
            child: Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [const Color(0xFFEB4B4B), color],
                ),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Flexible(child: _label('€84.20', p.textPrimary, size: 18)),
        ],
      ),
      const SizedBox(height: 8),
      Expanded(child: _Spark(const [3, 3.2, 3.1, 3.9, 3.6, 4.1], color)),
    ],
  );

  Widget _multiChart(LumaPalette p) => Stack(
    children: [
      Positioned.fill(child: _Spark(const [2, 2.5, 2.3, 3.4, 3.9, 4.4], color)),
      Positioned.fill(
        child: _Spark(
          const [3.2, 3, 3.5, 3.1, 2.8, 3.3],
          p.warning,
          fill: false,
        ),
      ),
    ],
  );

  Widget _heatmap(LumaPalette p) {
    final random = math.Random(7);
    return LayoutBuilder(
      builder: (context, constraints) {
        const rows = 7;
        final cell = math.min(constraints.maxHeight / rows, 12.0);
        final cols = (constraints.maxWidth / cell).floor();
        return Wrap(
          direction: Axis.vertical,
          children: [
            for (var i = 0; i < rows * cols; i++)
              Padding(
                padding: const EdgeInsets.all(1),
                child: Container(
                  width: cell - 2,
                  height: cell - 2,
                  decoration: BoxDecoration(
                    color: p.success.withValues(
                      alpha: [.1, .1, .3, .55, .85][random.nextInt(5)],
                    ),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _issues(LumaPalette p) => Column(
    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
    children: [
      for (var i = 0; i < 3; i++)
        Row(
          children: [
            Icon(Icons.adjust_rounded, size: 16, color: p.success),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _bar(p, [100.0, 76.0, 88.0][i], c: p.textPrimary, a: .6),
                  const SizedBox(height: 3),
                  _bar(p, 36, h: 4),
                ],
              ),
            ),
          ],
        ),
    ],
  );

  Widget _ring(LumaPalette p) => Row(
    children: [
      SizedBox.square(
        dimension: 62,
        child: CircularProgressIndicator(
          value: .62,
          strokeWidth: 8,
          color: color,
          backgroundColor: color.withValues(alpha: .15),
          strokeCap: StrokeCap.round,
        ),
      ),
      const SizedBox(width: 14),
      Expanded(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _label('62%', p.textPrimary, size: 20),
            const SizedBox(height: 6),
            _bar(p, 70, h: 4),
          ],
        ),
      ),
    ],
  );

  Widget _calculator(LumaPalette p) => Column(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      _label('128', color, size: 20),
      const SizedBox(height: 6),
      Expanded(
        child: Column(
          children: [
            for (var row = 0; row < 3; row++)
              Expanded(
                child: Row(
                  children: [
                    for (var col = 0; col < 4; col++)
                      Expanded(
                        child: Container(
                          margin: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            color: col == 3
                                ? color.withValues(alpha: .25)
                                : p.textMuted.withValues(alpha: .14),
                            borderRadius: BorderRadius.circular(5),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ],
  );

  Widget _bigText(
    LumaPalette p,
    String text, {
    bool bar = false,
    IconData? pill,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      _label(text, color, size: 34),
      const SizedBox(height: 8),
      if (bar) _bar(p, 100, h: 5),
      if (bar) const SizedBox(height: 5),
      if (bar) _bar(p, 60, h: 4),
      if (pill != null) _pill(p, pill, color),
    ],
  );

  Widget _countdown(LumaPalette p) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisAlignment: MainAxisAlignment.end,
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          _label('12', color, size: 40),
          const SizedBox(width: 6),
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _bar(p, 50, h: 6),
          ),
        ],
      ),
      const SizedBox(height: 6),
      _bar(p, 90, h: 4),
    ],
  );

  Widget _chips(LumaPalette p) => Wrap(
    spacing: 5,
    runSpacing: 6,
    children: [
      for (final w in [40.0, 54.0, 34.0, 46.0, 30.0])
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
          decoration: BoxDecoration(
            border: Border.all(color: p.border),
            borderRadius: BorderRadius.circular(8),
          ),
          child: _bar(p, w, h: 5, c: p.textPrimary, a: .5),
        ),
    ],
  );

  Widget _calendar(LumaPalette p) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _bar(p, 60, h: 7, c: p.textPrimary, a: .7),
      const SizedBox(height: 6),
      Expanded(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final cell = math.min(
              constraints.maxWidth / 7,
              constraints.maxHeight / 5,
            );
            return Wrap(
              children: [
                for (var i = 0; i < 35; i++)
                  SizedBox(
                    width: cell,
                    height: cell,
                    child: Padding(
                      padding: const EdgeInsets.all(1.5),
                      child: Container(
                        decoration: BoxDecoration(
                          color: i == 17
                              ? color
                              : i < 2 || i > 31
                              ? null
                              : p.textMuted.withValues(alpha: i < 17 ? .1 : .2),
                          borderRadius: BorderRadius.circular(4),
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
  );

  Widget _progress(
    LumaPalette p,
    List<(double, Color)> rows, {
    bool labels = false,
  }) => Column(
    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (value, c) in rows)
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _bar(p, labels ? 50 : 36, h: 4, c: p.textPrimary, a: .5),
                const Spacer(),
                Text(
                  '${(value * 100).round()}%',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    color: c,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: value,
                minHeight: 6,
                color: c,
                backgroundColor: c.withValues(alpha: .15),
              ),
            ),
          ],
        ),
    ],
  );

  Widget _hbars(LumaPalette p) => LayoutBuilder(
    builder: (context, constraints) => Column(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (f, c) in [
          (1.0, p.danger),
          (.7, p.warning),
          (.45, p.accent),
          (.25, p.success),
        ])
          Row(
            children: [
              _bar(p, 30, h: 4, c: p.textPrimary, a: .5),
              const SizedBox(width: 6),
              Container(
                width: (constraints.maxWidth - 40) * f,
                height: 9,
                decoration: BoxDecoration(
                  color: c,
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
            ],
          ),
      ],
    ),
  );

  Widget _bills(LumaPalette p) => Column(
    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
    children: [
      for (var i = 0; i < 3; i++)
        Row(
          children: [
            Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: (i == 0 ? p.danger : color).withValues(alpha: .15),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '${[4, 9, 15][i]}',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  color: i == 0 ? p.danger : color,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: _bar(p, [70.0, 52.0, 80.0][i], c: p.textPrimary, a: .6),
              ),
            ),
            _bar(p, 26, h: 5),
          ],
        ),
    ],
  );
}

class _Spark extends StatelessWidget {
  const _Spark(this.values, this.color, {this.fill = true});
  final List<double> values;
  final Color color;
  final bool fill;
  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.infinite,
    painter: _SparkPainter(values, color, fill),
  );
}

class _SparkPainter extends CustomPainter {
  _SparkPainter(this.values, this.color, this.fill);
  final List<double> values;
  final Color color;
  final bool fill;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2 || size.isEmpty) return;
    final low = values.reduce(math.min);
    final high = values.reduce(math.max);
    final span = high - low == 0 ? 1 : high - low;
    Offset at(int i) => Offset(
      size.width * i / (values.length - 1),
      size.height - (values[i] - low) / span * size.height * .85 - 2,
    );
    final line = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < values.length; i++) {
      final a = at(i - 1), b = at(i);
      final mid = (a.dx + b.dx) / 2;
      line.cubicTo(mid, a.dy, mid, b.dy, b.dx, b.dy);
    }
    if (fill) {
      final area = Path.from(line)
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close();
      canvas.drawPath(
        area,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [color.withValues(alpha: .28), color.withValues(alpha: 0)],
          ).createShader(Offset.zero & size),
      );
    }
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_SparkPainter old) =>
      old.values != values || old.color != color || old.fill != fill;
}
