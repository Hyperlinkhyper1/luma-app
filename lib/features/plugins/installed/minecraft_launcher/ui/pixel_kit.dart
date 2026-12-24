import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../../theme/luma_theme.dart';
import '../logic/mc_textures.dart';

/// One pixel of the launcher's pixel art, in logical pixels: about two, and
/// always a whole number on the screen so edges stay sharp.
double mcPixel(BuildContext context) {
  final ratio = MediaQuery.devicePixelRatioOf(context);
  return math.max(1, (2 * ratio).round()) / ratio;
}

/// Lettering in luma's own pixel face, with the hard shadow text has in the
/// game. It is drawn on a grid of eight, so [size] is best a multiple of 8.
TextStyle mcPixelText(
  Color color, {
  double size = 16,
  bool shadow = true,
  bool bold = false,
}) => TextStyle(
  color: color,
  fontFamily: 'LumaPixel',
  fontSize: size,
  height: 1.2,
  fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
  shadows: shadow
      ? [
          Shadow(
            color:
                (color.computeLuminance() > 0.4
                        ? Color.lerp(color, Colors.black, 0.75)!
                        : Colors.black)
                    .withValues(
                      alpha: color.computeLuminance() > 0.4 ? 0.9 : 0.16,
                    ),
            offset: Offset(size / 8, size / 8),
          ),
        ]
      : null,
);

/// The heading of a panel on the Overview.
TextStyle mcHeading(BuildContext context, {double size = 15}) =>
    context.lumaDecor.applyDisplayFont(
      TextStyle(
        color: context.luma.textPrimary,
        fontSize: size,
        height: 1.25,
        fontWeight: FontWeight.w600,
      ),
    )!;

/// A figure, with digits of one width so it stays put while it changes.
TextStyle mcFigure(BuildContext context, {double size = 20}) => TextStyle(
  color: context.luma.textPrimary,
  fontSize: size,
  height: 1.15,
  letterSpacing: size >= 28 ? -0.8 : -0.2,
  fontWeight: FontWeight.w600,
  fontFeatures: const [FontFeature.tabularFigures()],
);

/// The hairline around a panel or a button.
BorderSide mcHairline(BuildContext context) => BorderSide(
  color: context.luma.border.withValues(alpha: 0.7),
  width: context.lumaDecor.borderWidth,
);

/// A flat panel with a hairline around it.
class McPanel extends StatelessWidget {
  const McPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: ShapeDecoration(
      color: context.luma.surface,
      shape: context.lumaDecor.cardShape(side: mcHairline(context)),
    ),
    child: child,
  );
}

/// An item from the game: its own picture, or [icon] on a device that has no
/// copy of the game yet.
class McItemPicture extends StatelessWidget {
  const McItemPicture({
    super.key,
    required this.item,
    required this.icon,
    this.scale = 2,
  });

  final String item;
  final IconData icon;

  /// Pixels of the page per pixel of the picture, in steps of [mcPixel].
  final double scale;

  @override
  Widget build(BuildContext context) {
    final picture = 8 * mcPixel(context) * scale;
    return SizedBox.square(
      dimension: picture,
      child: ListenableBuilder(
        listenable: McTextures.instance,
        builder: (context, _) {
          final image = McTextures.instance.item(item);
          return image == null
              ? Icon(icon, size: picture * 0.8, color: context.luma.accent)
              : RawImage(
                  image: image,
                  fit: BoxFit.fill,
                  filterQuality: FilterQuality.none,
                );
        },
      ),
    );
  }
}

/// A slim experience bar, filled to [progress].
class McExperienceBar extends StatelessWidget {
  const McExperienceBar({super.key, required this.progress});
  final double progress;

  static const _green = Color(0xFF7CC83A);

  @override
  Widget build(BuildContext context) => LinearProgressIndicator(
    value: progress.clamp(0.0, 1.0),
    minHeight: 6,
    borderRadius: BorderRadius.circular(3),
    color: _green,
    backgroundColor: context.luma.textPrimary.withValues(alpha: 0.08),
  );
}

/// The five bars that say how far away a server is, or a red cross when it
/// did not answer.
class McPingBars extends StatelessWidget {
  const McPingBars({super.key, required this.latency});

  /// Null for a server that is offline.
  final Duration? latency;

  /// The same steps as the game's server list.
  static int barsFor(Duration latency) => switch (latency.inMilliseconds) {
    < 150 => 5,
    < 300 => 4,
    < 600 => 3,
    < 1000 => 2,
    _ => 1,
  };

  @override
  Widget build(BuildContext context) {
    final pixel = mcPixel(context);
    return CustomPaint(
      size: Size(pixel * 9, pixel * 7),
      painter: _PingPainter(
        latency == null ? 0 : barsFor(latency!),
        pixel: pixel,
        lit: context.luma.success,
        unlit: context.luma.textMuted.withValues(alpha: 0.4),
        cross: context.luma.danger,
      ),
    );
  }
}

class _PingPainter extends CustomPainter {
  const _PingPainter(
    this.bars, {
    required this.pixel,
    required this.lit,
    required this.unlit,
    required this.cross,
  });

  final int bars;
  final double pixel;
  final Color lit;
  final Color unlit;
  final Color cross;

  @override
  void paint(Canvas canvas, Size size) {
    final p = pixel;
    final paint = Paint()..isAntiAlias = false;
    if (bars == 0) {
      paint.color = cross;
      for (var i = 0; i < 5; i++) {
        for (final x in [i, 4 - i]) {
          canvas.drawRect(Rect.fromLTWH((x + 2) * p, (i + 1) * p, p, p), paint);
        }
      }
      return;
    }
    for (var i = 0; i < 5; i++) {
      canvas.drawRect(
        Rect.fromLTRB(i * 2 * p, (5 - i) * p, (i * 2 + 1) * p, 7 * p),
        paint..color = i < bars ? lit : unlit,
      );
    }
  }

  @override
  bool shouldRepaint(_PingPainter old) =>
      old.bars != bars ||
      old.pixel != pixel ||
      old.lit != lit ||
      old.unlit != unlit ||
      old.cross != cross;
}

/// A flat button. Without a [fill] it is see-through until it is hovered.
class McFlatButton extends StatelessWidget {
  const McFlatButton({
    super.key,
    required this.child,
    required this.onTap,
    this.fill,
    this.outlined = false,
    this.tooltip,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    this.minSize = Size.zero,
  });

  final Widget child;
  final VoidCallback? onTap;
  final Color? fill;
  final bool outlined;
  final String? tooltip;
  final EdgeInsetsGeometry padding;
  final Size minSize;

  @override
  Widget build(BuildContext context) {
    final button = Material(
      color: fill ?? Colors.transparent,
      shape: context.lumaDecor.pillShape(
        side: outlined ? mcHairline(context) : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        hoverColor: context.luma.textPrimary.withValues(alpha: 0.07),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: minSize.width,
            minHeight: minSize.height,
          ),
          child: Padding(
            padding: padding,
            child: Center(widthFactor: 1, heightFactor: 1, child: child),
          ),
        ),
      ),
    );
    return tooltip == null
        ? button
        : Tooltip(
            message: tooltip,
            waitDuration: const Duration(milliseconds: 350),
            child: button,
          );
  }
}
