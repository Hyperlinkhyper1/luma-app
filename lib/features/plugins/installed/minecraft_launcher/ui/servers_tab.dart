import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../../app/smooth_scroll.dart';
import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';

const _kineticUrl = 'https://billing.kinetichosting.com/aff.php?aff=1433';

/// Servers tab: a partner card for Minecraft server hosting. Tapping it opens
/// the Kinetic Hosting affiliate link in the browser.
class ServersTab extends StatelessWidget {
  const ServersTab({super.key});

  Future<void> _open(BuildContext context) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final couldNotOpen = L.of(context).mcLauncherCouldNotOpenBrowser;
    final opened = await launchUrl(
      Uri.parse(_kineticUrl),
      mode: LaunchMode.externalApplication,
    );
    if (!opened) {
      messenger?.showSnackBar(SnackBar(content: Text(couldNotOpen)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);

    return SmoothScroll(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        children: [
          Text(
            t.mcLauncherServersTitle,
            style: TextStyle(
              color: luma.textPrimary,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            t.mcLauncherServersIntro,
            style: TextStyle(color: luma.textMuted, fontSize: 12),
          ),
          const SizedBox(height: 16),
          _KineticBanner(onTap: () => _open(context)),
          const SizedBox(height: 16),
          LumaCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Kinetic Hosting',
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  t.mcLauncherKineticBody,
                  style: TextStyle(color: luma.textMuted, fontSize: 12),
                ),
                const SizedBox(height: 14),
                Align(
                  alignment: Alignment.centerLeft,
                  child: LumaPrimaryButton(
                    label: t.mcLauncherBrowsePlans,
                    icon: Icons.open_in_new_rounded,
                    onTap: () => _open(context),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _KineticBanner extends StatefulWidget {
  const _KineticBanner({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_KineticBanner> createState() => _KineticBannerState();
}

class _KineticBannerState extends State<_KineticBanner> {
  bool _hovering = false;
  bool _pressed = false;
  bool _focused = false;

  static const _violet = Color(0xFF7C4DFF);
  static const _violetBright = Color(0xFF9E7BFF);
  static const _lilac = Color(0xFFCBB6FF);

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final decor = context.lumaDecor;
    final active = _hovering || _focused;
    final borderRadius = decor.cardBorderRadius;

    return Semantics(
      button: true,
      label: 'Kinetic Hosting — ${t.mcLauncherStartToday}',
      child: FocusableActionDetector(
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap();
              return null;
            },
          ),
        },
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovering = true),
          onExit: (_) => setState(() => _hovering = false),
          child: GestureDetector(
            onTap: widget.onTap,
            onTapDown: (_) => _setPressed(true),
            onTapUp: (_) => _setPressed(false),
            onTapCancel: () => _setPressed(false),
            child: AnimatedScale(
              scale: _pressed ? 0.994 : 1.0,
              duration: const Duration(milliseconds: 110),
              curve: Curves.easeOutCubic,
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: active ? 1.0 : 0.0),
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                builder: (context, hover, child) {
                  final borderColor = Color.lerp(
                    _violetBright.withValues(alpha: 0.30),
                    _lilac.withValues(alpha: 0.80),
                    hover,
                  )!;
                  final shape = decor.cardShape(
                    side: BorderSide(
                      color: borderColor,
                      width: decor.notched ? decor.borderWidth : 1.15,
                    ),
                  );
                  final shadows = [
                    const BoxShadow(
                      color: Color(0x52080412),
                      blurRadius: 14,
                      offset: Offset(0, 6),
                    ),
                    BoxShadow(
                      color: _violet.withValues(alpha: 0.18 + 0.24 * hover),
                      blurRadius: 24 + 16 * hover,
                      spreadRadius: -2 + 2 * hover,
                      offset: Offset(0, 8 + 2 * hover),
                    ),
                  ];

                  final inner = CustomPaint(
                    painter: _KineticBackdropPainter(hover: hover),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 28,
                        vertical: 20,
                      ),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final wide = constraints.maxWidth >= 640;
                          final left = _BannerCopy(
                            eyebrow: t.mcLauncherServerHostingEyebrow,
                            headline: t.mcLauncherServerHostingHeadline,
                            supportLabel: t.mcLauncherPillSupport,
                            modSupportLabel: t.mcLauncherPillModSupport,
                          );
                          final right = _BannerAction(
                            ctaLabel: t.mcLauncherStartToday,
                            hover: hover,
                            pressed: _pressed,
                            alignEnd: wide,
                            notched: decor.notched,
                          );
                          if (wide) {
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(child: left),
                                const SizedBox(width: 28),
                                right,
                              ],
                            );
                          }
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              left,
                              const SizedBox(height: 18),
                              right,
                            ],
                          );
                        },
                      ),
                    ),
                  );

                  return Container(
                    decoration: ShapeDecoration(shape: shape, shadows: shadows),
                    child: decor.notched
                        ? ClipPath(
                            clipper: ShapeBorderClipper(shape: shape),
                            child: inner,
                          )
                        : ClipRRect(borderRadius: borderRadius, child: inner),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BannerCopy extends StatelessWidget {
  const _BannerCopy({
    required this.eyebrow,
    required this.headline,
    required this.supportLabel,
    required this.modSupportLabel,
  });

  final String eyebrow;
  final String headline;
  final String supportLabel;
  final String modSupportLabel;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            color: const Color(0xFF7C4DFF).withValues(alpha: 0.14),
            border: Border.all(
              color: const Color(0xFFCBB6FF).withValues(alpha: 0.24),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 5.5,
                height: 5.5,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFFBCA5FF),
                  boxShadow: [
                    BoxShadow(
                      color: Color(0xCC9E7BFF),
                      blurRadius: 6,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  eyebrow,
                  style: const TextStyle(
                    color: Color(0xFFD7C8FF),
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.5,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 9),
        ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (bounds) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFFFFFF), Color(0xFFDCD0FF)],
          ).createShader(bounds),
          child: Text(
            headline,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 24,
              height: 1.12,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.2,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _FeaturePill(
              icon: Icons.support_agent_rounded,
              label: supportLabel,
            ),
            _FeaturePill(
              icon: Icons.extension_rounded,
              label: modSupportLabel,
            ),
          ],
        ),
      ],
    );
  }
}

class _BannerAction extends StatelessWidget {
  const _BannerAction({
    required this.ctaLabel,
    required this.hover,
    required this.pressed,
    required this.alignEnd,
    required this.notched,
  });

  final String ctaLabel;
  final double hover;
  final bool pressed;
  final bool alignEnd;
  final bool notched;

  @override
  Widget build(BuildContext context) {
    final ctaRadius = notched
        ? BorderRadius.circular(6)
        : BorderRadius.circular(999);
    final ctaStart = Color.lerp(
      const Color(0xFF9468FF),
      const Color(0xFFAA86FF),
      hover,
    )!;
    final ctaEnd = Color.lerp(
      const Color(0xFF6A34F5),
      const Color(0xFF7D4CFF),
      hover,
    )!;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: alignEnd
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFFA27BFF), Color(0xFF6730EB)],
                ),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.28),
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(
                      0xFF8B5CF6,
                    ).withValues(alpha: 0.35 + 0.25 * hover),
                    blurRadius: 10 + 4 * hover,
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: const Icon(
                Icons.bolt_rounded,
                color: Colors.white,
                size: 16,
              ),
            ),
            const SizedBox(width: 9),
            const Text(
              'KINETIC HOSTING',
              style: TextStyle(
                color: Color(0xFFF3EEFF),
                fontSize: 13,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.5,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 13),
          decoration: BoxDecoration(
            borderRadius: ctaRadius,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: pressed
                  ? [
                      Color.lerp(ctaStart, Colors.black, 0.08)!,
                      Color.lerp(ctaEnd, Colors.black, 0.08)!,
                    ]
                  : [ctaStart, ctaEnd],
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.24 + 0.20 * hover),
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(
                  0xFF7C4DFF,
                ).withValues(alpha: 0.38 + 0.28 * hover),
                blurRadius: 18 + 8 * hover,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                ctaLabel,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.9,
                ),
              ),
              const SizedBox(width: 8),
              Transform.translate(
                offset: Offset(hover * 4, 0),
                child: const Icon(
                  Icons.arrow_forward_rounded,
                  color: Colors.white,
                  size: 16,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FeaturePill extends StatelessWidget {
  const _FeaturePill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: Colors.white.withValues(alpha: 0.06),
        border: Border.all(color: Colors.white.withValues(alpha: 0.13)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: const Color(0xFFC4AEFF)),
          const SizedBox(width: 7),
          Text(
            label,
            style: const TextStyle(
              color: Color(0xFFECE6FF),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Layered obsidian-violet background with ambient light pools, a subtle
/// isometric server-block cluster bridging wide layouts, and a top glass rim.
class _KineticBackdropPainter extends CustomPainter {
  const _KineticBackdropPainter({required this.hover});

  final double hover;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;

    // 1. Deep multi-stop obsidian-indigo base.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(size.width, size.height),
          const [Color(0xFF1E143B), Color(0xFF120D23), Color(0xFF1F1340)],
          const [0.0, 0.50, 1.0],
        ),
    );

    // 2. Ambient radial light blooms.
    void drawGlow(Offset center, double radius, Color color) {
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = ui.Gradient.radial(
            center,
            radius,
            [color, color.withValues(alpha: 0)],
          ),
      );
    }

    // Primary violet bloom behind the right-hand brand & CTA anchor.
    drawGlow(
      Offset(size.width * 0.86, size.height * 0.52),
      math.max(size.height * 1.45, size.width * 0.30),
      const Color(0xFF8B5CF6).withValues(alpha: 0.25 + 0.18 * hover),
    );

    // Soft center-right aura behind the isometric server cluster.
    if (size.width >= 560) {
      drawGlow(
        Offset(size.width * 0.58, size.height * 0.54),
        math.max(size.height * 0.95, size.width * 0.16),
        const Color(0xFF7C4DFF).withValues(alpha: 0.11 + 0.09 * hover),
      );
    }

    // Cool indigo rim light top-left.
    drawGlow(
      Offset(size.width * 0.12, -size.height * 0.15),
      math.max(size.height * 1.15, size.width * 0.22),
      const Color(0xFF6366F1).withValues(alpha: 0.18 + 0.08 * hover),
    );

    // Warm lilac highlight accent bottom-right.
    drawGlow(
      Offset(size.width * 0.96, size.height * 1.05),
      size.height * 0.95,
      const Color(0xFFC084FC).withValues(alpha: 0.12 + 0.10 * hover),
    );

    // 3. Soft diagonal light ribbon across the midground (fades out at both edges).
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(size.width * 0.24, 0),
          Offset(size.width * 0.72, size.height),
          [
            const Color(0xFF9E7BFF).withValues(alpha: 0.0),
            const Color(0xFF9E7BFF).withValues(alpha: 0.055 + 0.035 * hover),
            const Color(0xFF9E7BFF).withValues(alpha: 0.0),
          ],
          const [0.0, 0.5, 1.0],
        ),
    );

    // 4. Subtle dot matrix across the center-right midground.
    const spacing = 18.0;
    final dotPaint = Paint();
    final startX = size.width * 0.30;
    final endX = size.width * 0.96;
    for (double x = startX; x < endX; x += spacing) {
      final nx = ((x - startX) / math.max(1.0, endX - startX)).clamp(0.0, 1.0);
      final fadeX = math.sin(nx * math.pi);
      for (double y = spacing * 0.6; y < size.height; y += spacing) {
        final ny = y / math.max(1.0, size.height);
        final fadeY = 0.4 + 0.6 * math.sin(ny * math.pi);
        final alpha = (0.085 + 0.05 * hover) * fadeX * fadeY;
        if (alpha <= 0.005) continue;
        dotPaint.color = const Color(0xFFD4C4FF).withValues(alpha: alpha);
        canvas.drawCircle(Offset(x, y), 1.05, dotPaint);
      }
    }

    // 5. Translucent isometric server-block cluster + faint link lines.
    if (size.width >= 540) {
      final drift = hover * 4.0;
      final cMain = Offset(size.width * 0.59, size.height * 0.56 - drift);
      final cLeft = Offset(size.width * 0.49, size.height * 0.32 + drift * 0.6);
      final cTop = Offset(size.width * 0.68, size.height * 0.25 - drift * 0.5);
      final cLow = Offset(size.width * 0.45, size.height * 0.76 - drift * 0.3);

      final linkPaint = Paint()
        ..color = const Color(0xFFCBB6FF).withValues(alpha: 0.09 + 0.08 * hover)
        ..strokeWidth = 1.0;
      canvas
        ..drawLine(cLeft, cMain, linkPaint)
        ..drawLine(cMain, cTop, linkPaint)
        ..drawLine(cLow, cMain, linkPaint);

      _drawIsometricCube(
        canvas,
        center: cLow,
        radius: math.min(14.0, size.height * 0.10),
        opacity: 0.09 + 0.06 * hover,
      );
      _drawIsometricCube(
        canvas,
        center: cLeft,
        radius: math.min(20.0, size.height * 0.14),
        opacity: 0.12 + 0.07 * hover,
      );
      _drawIsometricCube(
        canvas,
        center: cTop,
        radius: math.min(17.0, size.height * 0.12),
        opacity: 0.13 + 0.08 * hover,
      );
      _drawIsometricCube(
        canvas,
        center: cMain,
        radius: math.min(38.0, size.height * 0.26),
        opacity: 0.18 + 0.10 * hover,
      );
    }

    // 6. Crisp 1px top specular highlight along the upper inner edge.
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, 1.2),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(size.width, 0),
          [
            Colors.white.withValues(alpha: 0.0),
            Colors.white.withValues(alpha: 0.18 + 0.12 * hover),
            const Color(0xFFD8C6FF).withValues(alpha: 0.30 + 0.22 * hover),
            Colors.white.withValues(alpha: 0.0),
          ],
          const [0.0, 0.35, 0.78, 1.0],
        ),
    );
  }

  void _drawIsometricCube(
    Canvas canvas, {
    required Offset center,
    required double radius,
    required double opacity,
  }) {
    final dx = radius * 0.866; // cos(30°)
    final dy = radius * 0.5; // sin(30°)

    final top = Offset(center.dx, center.dy - radius);
    final topRight = Offset(center.dx + dx, center.dy - dy);
    final bottomRight = Offset(center.dx + dx, center.dy + dy);
    final bottom = Offset(center.dx, center.dy + radius);
    final bottomLeft = Offset(center.dx - dx, center.dy + dy);
    final topLeft = Offset(center.dx - dx, center.dy - dy);

    final topFace = Path()
      ..moveTo(top.dx, top.dy)
      ..lineTo(topRight.dx, topRight.dy)
      ..lineTo(center.dx, center.dy)
      ..lineTo(topLeft.dx, topLeft.dy)
      ..close();
    final leftFace = Path()
      ..moveTo(topLeft.dx, topLeft.dy)
      ..lineTo(center.dx, center.dy)
      ..lineTo(bottom.dx, bottom.dy)
      ..lineTo(bottomLeft.dx, bottomLeft.dy)
      ..close();
    final rightFace = Path()
      ..moveTo(center.dx, center.dy)
      ..lineTo(topRight.dx, topRight.dy)
      ..lineTo(bottomRight.dx, bottomRight.dy)
      ..lineTo(bottom.dx, bottom.dy)
      ..close();

    canvas
      ..drawPath(
        topFace,
        Paint()..color = const Color(0xFFCBB6FF).withValues(alpha: opacity * 0.6),
      )
      ..drawPath(
        leftFace,
        Paint()..color = const Color(0xFF9E7BFF).withValues(alpha: opacity * 0.32),
      )
      ..drawPath(
        rightFace,
        Paint()..color = const Color(0xFF7C4DFF).withValues(alpha: opacity * 0.18),
      );

    final stroke = Paint()
      ..color = const Color(0xFFD8C6FF).withValues(alpha: opacity * 1.1)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..strokeJoin = StrokeJoin.round;

    final outline = Path()
      ..moveTo(top.dx, top.dy)
      ..lineTo(topRight.dx, topRight.dy)
      ..lineTo(bottomRight.dx, bottomRight.dy)
      ..lineTo(bottom.dx, bottom.dy)
      ..lineTo(bottomLeft.dx, bottomLeft.dy)
      ..lineTo(topLeft.dx, topLeft.dy)
      ..close();

    canvas
      ..drawPath(outline, stroke)
      ..drawLine(topLeft, center, stroke)
      ..drawLine(topRight, center, stroke)
      ..drawLine(center, bottom, stroke);
  }

  @override
  bool shouldRepaint(_KineticBackdropPainter oldDelegate) =>
      oldDelegate.hover != hover;
}
