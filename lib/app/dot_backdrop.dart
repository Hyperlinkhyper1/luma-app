import 'dart:ui' show PointMode;

import 'package:flutter/material.dart';

import '../theme/luma_theme.dart';

/// Faint dot-grid paper behind a page, with a soft accent glow under the
/// header so the page has some depth.
class DotBackdrop extends StatelessWidget {
  const DotBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return CustomPaint(
      painter: _DotBackdropPainter(
        dot: luma.textMuted.withValues(alpha: 0.13),
        glow: luma.accent.withValues(alpha: 0.09),
      ),
      child: child,
    );
  }
}

class _DotBackdropPainter extends CustomPainter {
  _DotBackdropPainter({required this.dot, required this.glow});

  final Color dot;
  final Color glow;

  static const double _spacing = 22;

  @override
  void paint(Canvas canvas, Size size) {
    final glowRect = Rect.fromCenter(
      center: Offset(size.width / 2, 0),
      width: size.width * 1.2,
      height: 520,
    );
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = RadialGradient(
          colors: [glow, glow.withValues(alpha: 0)],
        ).createShader(glowRect),
    );
    final points = <Offset>[
      for (var y = _spacing / 2; y < size.height; y += _spacing)
        for (var x = _spacing / 2; x < size.width; x += _spacing) Offset(x, y),
    ];
    canvas.drawPoints(
      PointMode.points,
      points,
      Paint()
        ..color = dot
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_DotBackdropPainter old) =>
      old.dot != dot || old.glow != glow;
}
