import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../homescreen_models.dart';
import 'symbols.dart';

/// Draws an [IconDesign] at any size.
class IconView extends StatelessWidget {
  const IconView({super.key, required this.design, required this.size});

  final IconDesign design;
  final double size;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(design.radius * size);
    final filled = design.fill != IconFill.none;
    final turn = design.angle * math.pi / 180;
    final along = Alignment(math.sin(turn), -math.cos(turn));
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: radius,
        color: design.fill == IconFill.solid ? Color(design.color) : null,
        gradient: design.fill == IconFill.gradient
            ? LinearGradient(
                begin: -along,
                end: along,
                colors: [Color(design.color), Color(design.color2)],
              )
            : null,
        boxShadow: [
          if (design.shadow && filled)
            BoxShadow(
              color: const Color(0x40000000),
              blurRadius: size * 0.1,
              offset: Offset(0, size * 0.03),
            ),
        ],
      ),
      foregroundDecoration: design.borderWidth > 0
          ? BoxDecoration(
              borderRadius: radius,
              border: Border.all(
                color: Color(design.borderColor),
                width: design.borderWidth * size,
              ),
            )
          : null,
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (final layer in design.layers) _LayerView(layer, size),
          ],
        ),
      ),
    );
  }
}

class _LayerView extends StatelessWidget {
  const _LayerView(this.layer, this.size);

  final IconLayer layer;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = Color(layer.color);
    final side = layer.scale * size;
    if (layer.type == IconLayerType.drawing) {
      return Positioned.fill(
        child: Opacity(
          opacity: layer.opacity,
          child: Transform.translate(
            offset: Offset(layer.x * size, layer.y * size),
            child: CustomPaint(painter: _StrokePainter(layer.strokes)),
          ),
        ),
      );
    }
    return Positioned(
      left: (0.5 + layer.x) * size - side / 2,
      top: (0.5 + layer.y) * size - side / 2,
      width: side,
      height: side,
      child: Opacity(
        opacity: layer.opacity,
        child: Transform.rotate(
          angle: layer.rotation * math.pi / 180,
          child: switch (layer.type) {
            IconLayerType.symbol => Icon(
              kSymbols[layer.value] ?? Icons.apps_rounded,
              size: side,
              color: color,
            ),
            IconLayerType.text => FittedBox(
              child: Text(
                layer.value.isEmpty ? ' ' : layer.value,
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  color: color,
                  fontSize: 40,
                  height: 1.1,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            IconLayerType.shape => CustomPaint(
              painter: _ShapePainter(
                IconShape.values.asNameMap()[layer.value] ?? IconShape.circle,
                color,
              ),
            ),
            _ => Image.file(
              File(layer.value),
              fit: BoxFit.contain,
              gaplessPlayback: true,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, _, _) => Icon(
                Icons.insert_drive_file_rounded,
                size: side * 0.7,
                color: const Color(0xFFB8BCC6),
              ),
            ),
          },
        ),
      ),
    );
  }
}

class _StrokePainter extends CustomPainter {
  const _StrokePainter(this.strokes);

  final List<IconStroke> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    for (final stroke in strokes) {
      if (stroke.points.isEmpty) continue;
      final paint = Paint()
        ..color = Color(stroke.color)
        ..strokeWidth = stroke.width * size.width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      final points = [
        for (final point in stroke.points)
          Offset(point.dx * size.width, point.dy * size.height),
      ];
      if (points.length == 1) {
        canvas.drawCircle(
          points.single,
          paint.strokeWidth / 2,
          Paint()..color = paint.color,
        );
        continue;
      }
      final path = Path()..moveTo(points.first.dx, points.first.dy);
      for (var i = 1; i < points.length - 1; i++) {
        final middle = (points[i] + points[i + 1]) / 2;
        path.quadraticBezierTo(
          points[i].dx,
          points[i].dy,
          middle.dx,
          middle.dy,
        );
      }
      path.lineTo(points.last.dx, points.last.dy);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_StrokePainter old) => old.strokes != strokes;
}

class _ShapePainter extends CustomPainter {
  const _ShapePainter(this.shape, this.color);

  final IconShape shape;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final fill = Paint()..color = color;
    final middle = size.center(Offset.zero);
    switch (shape) {
      case IconShape.circle:
        canvas.drawCircle(middle, w / 2, fill);
      case IconShape.square:
        canvas.drawRRect(
          RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(w * 0.1)),
          fill,
        );
      case IconShape.ring:
        canvas.drawCircle(
          middle,
          w * 0.43,
          fill
            ..style = PaintingStyle.stroke
            ..strokeWidth = w * 0.14,
        );
      case IconShape.line:
        canvas.drawRRect(
          RRect.fromLTRBR(0, h * 0.42, w, h * 0.58, Radius.circular(h * 0.08)),
          fill,
        );
      case IconShape.triangle:
        _polygon(canvas, fill, [
          Offset(w / 2, h * 0.06),
          Offset(w, h * 0.94),
          Offset(0, h * 0.94),
        ]);
      case IconShape.diamond:
        _polygon(canvas, fill, [
          Offset(w / 2, 0),
          Offset(w, h / 2),
          Offset(w / 2, h),
          Offset(0, h / 2),
        ]);
      case IconShape.star:
        _polygon(canvas, fill, [
          for (var i = 0; i < 10; i++)
            middle +
                Offset.fromDirection(
                  i * math.pi / 5 - math.pi / 2,
                  w * (i.isEven ? 0.5 : 0.21),
                ),
        ]);
      case IconShape.heart:
        canvas.drawPath(
          Path()
            ..moveTo(w / 2, h * 0.92)
            ..cubicTo(-w * 0.28, h * 0.42, w * 0.16, -h * 0.1, w / 2, h * 0.26)
            ..cubicTo(w * 0.84, -h * 0.1, w * 1.28, h * 0.42, w / 2, h * 0.92),
          fill,
        );
    }
  }

  static void _polygon(Canvas canvas, Paint paint, List<Offset> points) =>
      canvas.drawPath(Path()..addPolygon(points, true), paint);

  @override
  bool shouldRepaint(_ShapePainter old) =>
      old.shape != shape || old.color != color;
}
