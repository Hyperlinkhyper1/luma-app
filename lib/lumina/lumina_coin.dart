import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';
import '../theme/luma_theme.dart';

/// The coin's name, the same in every language.
const kLuminaName = 'Lumina';

/// The Lumina coin: a silver-blue disc with a crescent moon and a star.
class LuminaCoin extends StatelessWidget {
  const LuminaCoin({super.key, this.size = 18});
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(size: Size.square(size), painter: const _CoinPainter()),
  );
}

class _CoinPainter extends CustomPainter {
  const _CoinPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide / 2;
    final center = Offset(size.width / 2, size.height / 2);
    final disc = Rect.fromCircle(center: center, radius: r);
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF2F4FF), Color(0xFF8F9BD6), Color(0xFF5A64A8)],
        ).createShader(disc),
    );
    final face = Rect.fromCircle(center: center, radius: r * 0.82);
    canvas.drawCircle(
      center,
      r * 0.82,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.35, -0.45),
          radius: 1.2,
          colors: [Color(0xFF4A56A6), Color(0xFF232A5E)],
        ).createShader(face),
    );
    final moon = Path.combine(
      PathOperation.difference,
      Path()..addOval(
        Rect.fromCircle(
          center: center + Offset(-r * 0.06, 0),
          radius: r * 0.56,
        ),
      ),
      Path()..addOval(
        Rect.fromCircle(
          center: center + Offset(r * 0.2, -r * 0.14),
          radius: r * 0.46,
        ),
      ),
    );
    canvas.drawPath(moon, Paint()..color = const Color(0xFFF7F3D9));
    final star = Path();
    final at = center + Offset(r * 0.3, -r * 0.16);
    for (var i = 0; i < 8; i++) {
      final reach = r * (i.isEven ? 0.24 : 0.085);
      final angle = i * math.pi / 4;
      final point = at + Offset(math.sin(angle), -math.cos(angle)) * reach;
      i == 0
          ? star.moveTo(point.dx, point.dy)
          : star.lineTo(point.dx, point.dy);
    }
    canvas.drawPath(star..close(), Paint()..color = const Color(0xFFF7F3D9));
  }

  @override
  bool shouldRepaint(_CoinPainter oldDelegate) => false;
}

String luminaNumber(BuildContext context, int amount) =>
    NumberFormat.decimalPattern(
      Localizations.localeOf(context).toLanguageTag(),
    ).format(amount);

/// The coin with an amount next to it.
class LuminaAmount extends StatelessWidget {
  const LuminaAmount(
    this.amount, {
    super.key,
    this.size = 14,
    this.color,
    this.weight = FontWeight.w700,
  });

  final int amount;

  /// The text's; the coin goes with it.
  final double size;
  final Color? color;
  final FontWeight weight;

  @override
  Widget build(BuildContext context) => Semantics(
    label: L.of(context).luminaAmount(luminaNumber(context, amount)),
    excludeSemantics: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        LuminaCoin(size: size * 1.25),
        SizedBox(width: size * 0.42),
        Text(
          luminaNumber(context, amount),
          style: TextStyle(
            color: color ?? context.luma.textPrimary,
            fontSize: size,
            fontWeight: weight,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    ),
  );
}
