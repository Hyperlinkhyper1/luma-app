import 'dart:math' as math;
import 'dart:ui' as ui;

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

/// The outline of a panel in the game: corners cut by one pixel, a dark line
/// around it, lit from the top left. [sunken] turns the light round, for a
/// slot something lies in.
class PixelBorder extends ShapeBorder {
  const PixelBorder({
    required this.pixel,
    required this.line,
    required this.light,
    required this.dark,
  });

  factory PixelBorder.on(
    BuildContext context,
    Color fill, {
    bool sunken = false,
    Color? line,
  }) {
    final light = Color.lerp(fill, Colors.white, 0.13)!;
    final dark = Color.lerp(fill, Colors.black, 0.28)!;
    return PixelBorder(
      pixel: mcPixel(context),
      line: line ?? Color.lerp(fill, Colors.black, 0.62)!,
      light: sunken ? dark : light,
      dark: sunken ? light : dark,
    );
  }

  final double pixel;
  final Color line;
  final Color light;
  final Color dark;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(pixel * 2);

  @override
  ShapeBorder scale(double t) =>
      PixelBorder(pixel: pixel * t, line: line, light: light, dark: dark);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRect(rect.deflate(pixel * 2));

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final p = pixel;
    return Path()..addPolygon([
      Offset(rect.left + p, rect.top),
      Offset(rect.right - p, rect.top),
      Offset(rect.right - p, rect.top + p),
      Offset(rect.right, rect.top + p),
      Offset(rect.right, rect.bottom - p),
      Offset(rect.right - p, rect.bottom - p),
      Offset(rect.right - p, rect.bottom),
      Offset(rect.left + p, rect.bottom),
      Offset(rect.left + p, rect.bottom - p),
      Offset(rect.left, rect.bottom - p),
      Offset(rect.left, rect.top + p),
      Offset(rect.left + p, rect.top + p),
    ], true);
  }

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    final p = pixel;
    void bar(double l, double t, double r, double b, Color color) =>
        canvas.drawRect(
          Rect.fromLTRB(l, t, r, b),
          Paint()
            ..color = color
            ..isAntiAlias = false,
        );
    final Rect(:left, :top, :right, :bottom) = rect;
    bar(left + p, top + p, right - p, top + p * 2, light);
    bar(left + p, top + p, left + p * 2, bottom - p, light);
    bar(left + p * 2, bottom - p * 2, right - p, bottom - p, dark);
    bar(right - p * 2, top + p * 2, right - p, bottom - p, dark);
    bar(left + p, top, right - p, top + p, line);
    bar(left + p, bottom - p, right - p, bottom, line);
    bar(left, top + p, left + p, bottom - p, line);
    bar(right - p, top + p, right, bottom - p, line);
  }

  @override
  bool operator ==(Object other) =>
      other is PixelBorder &&
      other.pixel == pixel &&
      other.line == line &&
      other.light == light &&
      other.dark == dark;

  @override
  int get hashCode => Object.hash(pixel, line, light, dark);
}

/// A raised panel, the way the game frames its screens.
class McPanel extends StatelessWidget {
  const McPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final fill = context.luma.surface;
    return Container(
      padding: padding,
      decoration: ShapeDecoration(
        color: fill,
        shape: PixelBorder.on(context, fill),
      ),
      child: child,
    );
  }
}

/// An inventory slot with an item in it: the game's own picture, or [icon]
/// on a device that has no copy of the game yet.
class McItemSlot extends StatelessWidget {
  const McItemSlot({
    super.key,
    required this.item,
    required this.icon,
    this.scale = 2,
    this.fill,
  });

  final String item;
  final IconData icon;

  /// Pixels of the page per pixel of the picture, in steps of [mcPixel].
  final double scale;
  final Color? fill;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final pixel = mcPixel(context);
    final picture = 8 * pixel * scale;
    final color = fill ?? Color.lerp(luma.background, Colors.black, 0.12)!;
    return Container(
      width: picture + pixel * 8,
      height: picture + pixel * 8,
      alignment: Alignment.center,
      decoration: ShapeDecoration(
        color: color,
        shape: PixelBorder.on(context, color, sunken: true),
      ),
      child: ListenableBuilder(
        listenable: McTextures.instance,
        builder: (context, _) {
          final image = McTextures.instance.item(item);
          return image == null
              ? Icon(icon, size: picture * 0.8, color: luma.accent)
              : SizedBox.square(
                  dimension: picture,
                  child: RawImage(
                    image: image,
                    fit: BoxFit.fill,
                    filterQuality: FilterQuality.none,
                  ),
                );
        },
      ),
    );
  }
}

/// A block's texture laid side by side behind [child] and shaded, like the
/// dirt behind the game's menus.
class McBlockWall extends StatelessWidget {
  const McBlockWall({
    super.key,
    required this.block,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.shade = 0.6,
  });

  final String block;
  final Widget child;
  final EdgeInsetsGeometry padding;

  /// How dark the wall is, from 0 to 1.
  final double shade;

  @override
  Widget build(BuildContext context) {
    final pixel = mcPixel(context);
    return ListenableBuilder(
      listenable: McTextures.instance,
      builder: (context, child) => CustomPaint(
        painter: _WallPainter(
          McTextures.instance.block(block),
          pixel: pixel,
          shade: shade,
        ),
        child: child,
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

class _WallPainter extends CustomPainter {
  const _WallPainter(this.image, {required this.pixel, required this.shade});
  final ui.Image image;
  final double pixel;
  final double shade;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final border = PixelBorder(
      pixel: pixel,
      line: const Color(0xFF0D0A08),
      light: Colors.white.withValues(alpha: 0.16),
      dark: Colors.black.withValues(alpha: 0.35),
    );
    final scale = 16 / image.width * pixel;
    canvas
      ..save()
      ..clipPath(border.getOuterPath(rect), doAntiAlias: false)
      ..drawRect(
        rect,
        Paint()
          ..shader = ImageShader(
            image,
            TileMode.repeated,
            TileMode.repeated,
            Matrix4.diagonal3Values(scale, scale, 1).storage,
            filterQuality: FilterQuality.none,
          ),
      )
      ..drawRect(
        rect,
        Paint()
          ..shader = ui.Gradient.linear(Offset.zero, Offset(0, size.height), [
            Colors.black.withValues(alpha: shade * 0.82),
            Colors.black.withValues(alpha: math.min(1, shade * 1.12)),
          ]),
      )
      ..restore();
    border.paint(canvas, rect);
  }

  @override
  bool shouldRepaint(_WallPainter old) =>
      old.image != image || old.pixel != pixel || old.shade != shade;
}

/// The green experience bar, filled to [progress].
class McExperienceBar extends StatelessWidget {
  const McExperienceBar({super.key, required this.progress});
  final double progress;

  @override
  Widget build(BuildContext context) {
    final pixel = mcPixel(context);
    return SizedBox(
      height: pixel * 7,
      width: double.infinity,
      child: CustomPaint(painter: _ExperiencePainter(progress, pixel)),
    );
  }
}

class _ExperiencePainter extends CustomPainter {
  const _ExperiencePainter(this.progress, this.pixel);
  final double progress;
  final double pixel;

  static const _notches = 20;

  @override
  void paint(Canvas canvas, Size size) {
    final p = pixel;
    final paint = Paint()..isAntiAlias = false;
    void bar(double l, double t, double r, double b, int color) {
      if (r > l) {
        canvas.drawRect(Rect.fromLTRB(l, t, r, b), paint..color = Color(color));
      }
    }

    void rows(double to, List<int> shades) {
      for (var i = 0; i < 5; i++) {
        bar(p, p * (i + 1), to, p * (i + 2), shades[i]);
      }
    }

    final w = size.width;
    bar(p, 0, w - p, size.height, 0xFF0A0F06);
    bar(0, p, w, size.height - p, 0xFF0A0F06);
    rows(w - p, const [
      0xFF24301C,
      0xFF33432A,
      0xFF33432A,
      0xFF2B3923,
      0xFF1D2716,
    ]);
    final end = p + (w - p * 2) * progress.clamp(0.0, 1.0);
    final filled = progress <= 0 ? 0.0 : math.max(p * 3, (end / p).round() * p);
    rows(filled, const [
      0xFFB6F05A,
      0xFF8FDB2E,
      0xFF80CC20,
      0xFF63A816,
      0xFF45790E,
    ]);
    for (var i = 1; i < _notches; i++) {
      final x = (w * i / _notches / p).round() * p;
      bar(x, p, x + p, p * 6, 0x66000000);
    }
  }

  @override
  bool shouldRepaint(_ExperiencePainter old) =>
      old.progress != progress || old.pixel != pixel;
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

/// A button with the bevel of the game's own.
class McPixelButton extends StatelessWidget {
  const McPixelButton({
    super.key,
    required this.child,
    required this.onTap,
    this.fill,
    this.pressed = false,
    this.tooltip,
    this.padding = const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
    this.minSize = Size.zero,
  });

  final Widget child;
  final VoidCallback? onTap;
  final Color? fill;
  final bool pressed;
  final String? tooltip;
  final EdgeInsetsGeometry padding;
  final Size minSize;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final color = fill ?? luma.surfaceHover;
    final button = Material(
      color: color,
      shape: PixelBorder.on(context, color, sunken: pressed),
      clipBehavior: Clip.hardEdge,
      child: InkWell(
        onTap: onTap,
        hoverColor: Colors.white.withValues(alpha: 0.10),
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

/// A wooden sign on its post, for telling the player there is nothing here
/// yet. The planks look the same in every theme, so its text does too.
class McSign extends StatelessWidget {
  const McSign({super.key, required this.title, required this.subtitle});
  final String title;
  final String subtitle;

  static const _ink = Color(0xFF20140A);

  @override
  Widget build(BuildContext context) {
    final pixel = mcPixel(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 330),
          child: McBlockWall(
            block: 'oak_planks',
            shade: 0,
            padding: EdgeInsets.all(pixel * 5),
            child: Container(
              color: const Color(0xD9BD9862),
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: mcPixelText(_ink, shadow: false, bold: true),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    subtitle,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 12.5,
                      height: 1.35,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        SizedBox(
          width: pixel * 8,
          height: pixel * 18,
          child: const McBlockWall(
            block: 'oak_log',
            shade: 0.2,
            child: SizedBox.expand(),
          ),
        ),
      ],
    );
  }
}
