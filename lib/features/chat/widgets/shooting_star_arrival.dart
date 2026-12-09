import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../theme/luma_theme.dart';

/// Plays the arrival of a "Luma Shooting Star" model over the whole app: a
/// star streaks in from the top corner, lands on the widget behind
/// [anchor] (the model pill) and bursts into sparkles, then a small card
/// names the model. The overlay ignores the pointer and removes itself.
void showShootingStarArrival(BuildContext anchor, {required String name}) {
  final overlay = Overlay.maybeOf(anchor, rootOverlay: true);
  final box = anchor.findRenderObject();
  final overlayBox = overlay?.context.findRenderObject();
  if (overlay == null ||
      box is! RenderBox ||
      !box.attached ||
      !box.hasSize ||
      overlayBox is! RenderBox) {
    return;
  }
  final target = Rect.fromPoints(
    box.localToGlobal(Offset.zero, ancestor: overlayBox),
    box.localToGlobal(box.size.bottomRight(Offset.zero), ancestor: overlayBox),
  );
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => ShootingStarArrival(
      target: target,
      name: name,
      onDone: () {
        if (entry.mounted) entry.remove();
      },
    ),
  );
  overlay.insert(entry);
}

class ShootingStarArrival extends StatefulWidget {
  const ShootingStarArrival({
    super.key,
    required this.target,
    required this.name,
    required this.onDone,
  });

  /// Where the star lands, in the overlay's coordinates.
  final Rect target;
  final String name;
  final VoidCallback onDone;

  static const duration = Duration(milliseconds: 4600);

  @override
  State<ShootingStarArrival> createState() => _ShootingStarArrivalState();
}

class _ShootingStarArrivalState extends State<ShootingStarArrival>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: ShootingStarArrival.duration)
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed) widget.onDone();
        })
        ..forward();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final calm = MediaQuery.disableAnimationsOf(context);
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          return AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final t = _controller.value;
              return Stack(
                children: [
                  if (!calm)
                    Positioned.fill(
                      child: CustomPaint(
                        painter: ShootingStarPainter(
                          t: t,
                          target: widget.target,
                          accent: luma.accent,
                        ),
                      ),
                    ),
                  _card(context, size, t),
                ],
              );
            },
          );
        },
      ),
    );
  }

  /// The card rises out of the impact just after the star lands, and fades
  /// once the sparkles have settled.
  Widget _card(BuildContext context, Size size, double t) {
    const width = 270.0;
    final appear = Curves.easeOutBack.transform(
      ((t - ShootingStarPainter.impact - 0.03) / 0.12).clamp(0.0, 1.0),
    );
    final fade = 1 - ((t - 0.86) / 0.14).clamp(0.0, 1.0);
    final opacity = (appear.clamp(0.0, 1.0) * fade).clamp(0.0, 1.0);
    if (opacity <= 0) return const SizedBox.shrink();
    final target = widget.target;
    final below = target.center.dy < size.height * 0.4;
    final left = (target.center.dx - width / 2)
        .clamp(12.0, math.max(12.0, size.width - width - 12))
        .toDouble();
    final lift = (1 - appear) * 14;
    return Positioned(
      left: left,
      width: width,
      top: below ? target.bottom + 12 - lift : null,
      bottom: below ? null : size.height - target.top + 12 - lift,
      child: Align(
        alignment: below ? Alignment.topCenter : Alignment.bottomCenter,
        child: Opacity(
          opacity: opacity,
          child: Transform.scale(
            scale: lerpDouble(0.85, 1, appear.clamp(0.0, 1.0)),
            alignment: below ? Alignment.topCenter : Alignment.bottomCenter,
            child: _ArrivalCard(name: widget.name, t: t),
          ),
        ),
      ),
    );
  }
}

class _ArrivalCard extends StatelessWidget {
  const _ArrivalCard({required this.name, required this.t});

  final String name;
  final double t;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final l = L.of(context);
    return Material(
      type: MaterialType.transparency,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
        decoration: BoxDecoration(
          color: luma.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: luma.accent.withValues(alpha: 0.45)),
          boxShadow: [
            BoxShadow(
              color: luma.accent.withValues(alpha: 0.28),
              blurRadius: 22,
              spreadRadius: -4,
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.18),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(
              dimension: 22,
              child: CustomPaint(
                painter: _TwinklePainter(color: luma.accent, t: t),
              ),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    l.assistantPromoArrivedTitle,
                    style: TextStyle(
                      color: luma.accent,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.3,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    l.assistantPromoArrivedBody(name),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: luma.textPrimary,
                      fontSize: 12.5,
                      height: 1.25,
                    ),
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

/// The card's little star, which keeps slowly turning and breathing while
/// the card is up.
class _TwinklePainter extends CustomPainter {
  const _TwinklePainter({required this.color, required this.t});

  final Color color;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final pulse = 0.85 + 0.15 * math.sin(t * math.pi * 10);
    canvas.drawCircle(
      c,
      size.width * 0.5,
      Paint()
        ..shader = RadialGradient(
          colors: [color.withValues(alpha: 0.35), color.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: c, radius: size.width * 0.5)),
    );
    drawSparkle(
      canvas,
      c,
      size.width * 0.46 * pulse,
      color,
      rotation: t * math.pi * 0.6,
    );
    drawSparkle(canvas, c, size.width * 0.2, Colors.white, rotation: 0);
  }

  @override
  bool shouldRepaint(_TwinklePainter old) => old.t != t || old.color != color;
}

/// A four-pointed star: the shape every sparkle in the animation uses.
void drawSparkle(
  Canvas canvas,
  Offset center,
  double radius,
  Color color, {
  double rotation = 0,
}) {
  if (radius <= 0.1 || color.a <= 0) return;
  final inner = radius * 0.28;
  final path = Path();
  for (var i = 0; i < 8; i++) {
    final r = i.isEven ? radius : inner;
    final a = rotation + i * math.pi / 4 - math.pi / 2;
    final p = center + Offset(math.cos(a) * r, math.sin(a) * r);
    i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
  }
  path.close();
  canvas.drawPath(path, Paint()..color = color);
}

/// Paints the star's flight and its landing for a moment [t] in 0..1 of
/// [ShootingStarArrival.duration].
class ShootingStarPainter extends CustomPainter {
  ShootingStarPainter({
    required this.t,
    required this.target,
    required this.accent,
  });

  final double t;
  final Rect target;
  final Color accent;

  /// The moment the star lands on the pill.
  static const impact = 0.28;

  static const _gold = Color(0xFFFFE08A);
  static const _trailLength = 0.32;
  static const _shed = 22;
  static const _burst = 18;

  @override
  void paint(Canvas canvas, Size size) {
    final end = target.center;
    final fromLeft = end.dx > size.width / 2;
    final start = Offset(
      fromLeft ? -80 : size.width + 80,
      math.min(-60, end.dy - size.height * 1.1),
    );
    final chord = end - start;
    final normal = Offset(-chord.dy, chord.dx) / chord.distance;
    final control =
        Offset.lerp(start, end, 0.5)! +
        normal * (fromLeft ? 1 : -1) * chord.distance * 0.18;
    Offset at(double s) {
      final u = 1 - s;
      return start * (u * u) + control * (2 * u * s) + end * (s * s);
    }

    final flight = (t / impact).clamp(0.0, 1.0);
    final s = Curves.easeInQuad.transform(flight);

    _paintShed(canvas, at);
    if (t < impact) {
      _paintTrail(canvas, at, s);
      _paintHead(canvas, at(s), flight);
    } else {
      final after = (t - impact) / (1 - impact);
      _paintFadingTrail(canvas, at, after);
      _paintLanding(canvas, end, t - impact);
    }
  }

  /// Glowing streak behind the head, thickening and whitening towards it.
  void _paintTrail(Canvas canvas, Offset Function(double) at, double s) {
    const steps = 28;
    final from = math.max(0.0, s - _trailLength);
    if (s - from < 0.002) return;
    for (var i = 0; i < steps; i++) {
      final a = i / steps;
      final b = (i + 1) / steps;
      final p0 = at(lerpDouble(from, s, a)!);
      final p1 = at(lerpDouble(from, s, b)!);
      final color = Color.lerp(accent, Colors.white, b * b)!;
      canvas.drawLine(
        p0,
        p1,
        Paint()
          ..color = accent.withValues(alpha: 0.25 * b)
          ..strokeWidth = 14 * b
          ..strokeCap = StrokeCap.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );
      canvas.drawLine(
        p0,
        p1,
        Paint()
          ..color = color.withValues(alpha: b)
          ..strokeWidth = 0.6 + 4.2 * b
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  /// After landing the streak's ghost shrinks into the pill.
  void _paintFadingTrail(
    Canvas canvas,
    Offset Function(double) at,
    double after,
  ) {
    final k = (after / 0.08).clamp(0.0, 1.0);
    if (k >= 1) return;
    const steps = 16;
    final from = 1 - _trailLength * (1 - k);
    for (var i = 0; i < steps; i++) {
      final b = (i + 1) / steps;
      canvas.drawLine(
        at(lerpDouble(from, 1, i / steps)!),
        at(lerpDouble(from, 1, b)!),
        Paint()
          ..color = Colors.white.withValues(alpha: b * (1 - k))
          ..strokeWidth = 4 * b * (1 - k)
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  void _paintHead(Canvas canvas, Offset p, double flight) {
    final r = 16 + 6 * flight;
    canvas.drawCircle(
      p,
      r,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(alpha: 0.95),
            accent.withValues(alpha: 0.55),
            accent.withValues(alpha: 0),
          ],
          stops: const [0, 0.3, 1],
        ).createShader(Rect.fromCircle(center: p, radius: r)),
    );
    drawSparkle(
      canvas,
      p,
      11 + 4 * math.sin(flight * math.pi * 6).abs(),
      Colors.white,
      rotation: flight * math.pi * 2,
    );
    canvas.drawCircle(p, 2.8, Paint()..color = Colors.white);
  }

  /// Little sparkles the star sheds along its path; each drifts down and
  /// twinkles out, some still falling after the landing.
  void _paintShed(Canvas canvas, Offset Function(double) at) {
    for (var i = 0; i < _shed; i++) {
      final rand = math.Random(i * 7919 + 13);
      final birthFlight = (i + rand.nextDouble() * 0.6) / _shed * 0.96;
      final born = birthFlight * impact;
      final age = (t - born) / (0.16 + rand.nextDouble() * 0.1);
      if (age <= 0 || age >= 1) continue;
      final origin = at(Curves.easeInQuad.transform(birthFlight));
      final drift = Offset(
        (rand.nextDouble() - 0.5) * 30 * age,
        (8 + rand.nextDouble() * 26) * age * age + 10 * age,
      );
      final twinkle = 0.6 + 0.4 * math.sin(age * math.pi * 6 + i);
      final color = switch (i % 3) {
        0 => Colors.white,
        1 => _gold,
        _ => accent,
      };
      drawSparkle(
        canvas,
        origin + drift,
        (2.5 + rand.nextDouble() * 2.5) * (1 - age) * twinkle,
        color.withValues(alpha: (1 - age).clamp(0.0, 1.0)),
        rotation: age * math.pi,
      );
    }
  }

  /// The landing: a flash, a ring rolling outward, a burst of falling
  /// sparkles and a soft halo hugging the pill.
  void _paintLanding(Canvas canvas, Offset c, double since) {
    final flash = (since / 0.1).clamp(0.0, 1.0);
    if (flash < 1) {
      canvas.drawCircle(
        c,
        10 + 46 * Curves.easeOut.transform(flash),
        Paint()
          ..shader = RadialGradient(
            colors: [
              Colors.white.withValues(alpha: 0.9 * (1 - flash)),
              accent.withValues(alpha: 0.5 * (1 - flash)),
              accent.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: c, radius: 56)),
      );
    }

    for (final (delay, reach) in const [(0.0, 110.0), (0.05, 70.0)]) {
      final ring = ((since - delay) / 0.22).clamp(0.0, 1.0);
      if (ring <= 0 || ring >= 1) continue;
      canvas.drawCircle(
        c,
        8 + reach * Curves.easeOutCubic.transform(ring),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5 * (1 - ring)
          ..color = Color.lerp(
            Colors.white,
            accent,
            ring,
          )!.withValues(alpha: 1 - ring),
      );
    }

    final halo = (since / 0.45).clamp(0.0, 1.0);
    if (halo < 1) {
      final glow = math.sin(halo * math.pi);
      canvas.drawRRect(
        RRect.fromRectAndRadius(target.inflate(3), const Radius.circular(10)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = accent.withValues(alpha: 0.9 * glow)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
    }

    for (var i = 0; i < _burst; i++) {
      final rand = math.Random(i * 104729 + 7);
      final life = 0.24 + rand.nextDouble() * 0.12;
      final age = since / life;
      if (age >= 1) continue;
      final angle = i / _burst * math.pi * 2 + (rand.nextDouble() - 0.5) * 0.5;
      final speed = 60 + rand.nextDouble() * 90;
      final out = Curves.easeOutCubic.transform(age);
      final p =
          c +
          Offset(math.cos(angle), math.sin(angle)) * speed * out +
          Offset(0, 46 * age * age);
      final color = switch (i % 3) {
        0 => Colors.white,
        1 => _gold,
        _ => accent,
      };
      final twinkle = 0.7 + 0.3 * math.sin(age * math.pi * 8 + i);
      drawSparkle(
        canvas,
        p,
        (3 + rand.nextDouble() * 3.5) * (1 - age) * twinkle,
        color.withValues(alpha: 1 - age),
        rotation: angle + age * math.pi,
      );
    }
  }

  @override
  bool shouldRepaint(ShootingStarPainter old) =>
      old.t != t || old.target != target || old.accent != accent;
}
