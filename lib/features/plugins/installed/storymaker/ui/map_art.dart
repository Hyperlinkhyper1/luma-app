import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';

import '../model/map_coast.dart';
import '../model/map_mark.dart';
import '../model/story_terrain.dart';

const mapInk = Color(0xFF3F2A17);

Color mapPenColor(MapPen pen, {required bool pirate}) => Color(switch (pen) {
  MapPen.ink => pirate ? 0xFF3F2A17 : 0xFF2F3A44,
  MapPen.brown => pirate ? 0xFF8A6236 : 0xFF9A7049,
  MapPen.red => pirate ? 0xFFA3271C : 0xFFE0443E,
  MapPen.yellow => pirate ? 0xFFD9A93F : 0xFFF5C542,
  MapPen.green => pirate ? 0xFF6E7B45 : 0xFF5FA05A,
  MapPen.blue => pirate ? 0xFF4F7480 : 0xFF3F8FC4,
  MapPen.white => pirate ? 0xFFFBF1D8 : 0xFFFFFFFF,
});

/// Letters with a hand to them, from whatever serif the device has.
const pirateLettering = TextStyle(
  fontFamily: 'Palatino Linotype',
  fontFamilyFallback: ['Book Antiqua', 'Georgia', 'Noto Serif', 'serif'],
  fontStyle: FontStyle.italic,
  color: mapInk,
);

const _size = Size(StoryTerrain.width * 1.0, StoryTerrain.height * 1.0);

typedef _Land = ({MapCoast coast, Uint8List? pixels});

_Land _work(StoryTerrain terrain) => (
  coast: MapCoast.trace(terrain),
  pixels: terrain.style == MapStyle.atlas ? terrain.paint() : null,
);

const _paperWidth = 480, _paperHeight = 300;

/// Stains and grain, to multiply with the colours of a pirate map.
Uint8List _makePaper(int seed) {
  final noise = MapNoise(seed);
  final out = Uint8List(_paperWidth * _paperHeight * 4);
  for (var y = 0; y < _paperHeight; y++) {
    for (var x = 0; x < _paperWidth; x++) {
      final stain = noise.fractal(x / 90, y / 90, 4);
      final grain = noise.fractal(x / 3 + 50, y / 9 + 20, 2);
      final edge = math.min(
        math.min(x, _paperWidth - x),
        math.min(y, _paperHeight - y),
      );
      final burnt = math.max(0.0, 1 - edge / (28 + stain * 50));
      final v =
          1 -
          math.max(0.0, stain - .45) * .42 -
          (grain - .5).abs() * .1 -
          burnt * burnt * .42;
      final i = (y * _paperWidth + x) * 4;
      out[i] = (255 * math.min(1, v + .02)).round();
      out[i + 1] = (255 * v).round();
      out[i + 2] = (255 * math.max(0, v - (1 - v) * .35)).round();
      out[i + 3] = 255;
    }
  }
  return out;
}

Future<ui.Image> _image(Uint8List pixels, int width, int height) {
  final done = Completer<ui.Image>();
  ui.decodeImageFromPixels(
    pixels,
    width,
    height,
    ui.PixelFormat.rgba8888,
    done.complete,
  );
  return done.future;
}

/// One sheet for every pirate map, kept because it never changes.
ui.Image? _paper;

Future<void> _loadPaper() async {
  if (_paper != null) return;
  final pixels = await compute(_makePaper, 7);
  _paper ??= await _image(pixels, _paperWidth, _paperHeight);
}

/// A map somebody drew. The last coasts stay up while new ones are being
/// worked out.
class MapPicture extends StatefulWidget {
  const MapPicture({super.key, required this.terrain, this.onLandReady});

  final StoryTerrain terrain;

  /// Called once the coasts of the given terrain are on screen.
  final ValueChanged<StoryTerrain>? onLandReady;

  @override
  State<MapPicture> createState() => _MapPictureState();
}

class _MapPictureState extends State<MapPicture> {
  MapInkLand? _land;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_trace());
  }

  @override
  void didUpdateWidget(MapPicture oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.terrain.sameLand(widget.terrain)) unawaited(_trace());
  }

  @override
  void dispose() {
    _land?.picture?.dispose();
    super.dispose();
  }

  /// One at a time: whatever changed meanwhile is worked out right after.
  Future<void> _trace() async {
    if (_busy) return;
    _busy = true;
    StoryTerrain? done;
    while (mounted && !(done?.sameLand(widget.terrain) ?? false)) {
      final terrain = done = widget.terrain;
      final (land, _) = await (
        compute(_work, terrain.copyWith(marks: const [])),
        terrain.style == MapStyle.pirate ? _loadPaper() : Future<void>.value(),
      ).wait;
      final pixels = land.pixels;
      final picture = pixels == null
          ? null
          : await _image(pixels, StoryTerrain.width, StoryTerrain.height);
      if (!mounted) {
        picture?.dispose();
        return;
      }
      setState(() {
        _land?.picture?.dispose();
        _land = MapInkLand(land.coast, terrain.style, picture);
      });
      widget.onLandReady?.call(terrain);
    }
    _busy = false;
  }

  @override
  Widget build(BuildContext context) {
    final land = _land;
    return RepaintBoundary(
      child: land == null
          ? const SizedBox.expand()
          : CustomPaint(
              size: Size.infinite,
              painter: _MapPainter(land, widget.terrain.marks),
            ),
    );
  }
}

/// Coasts ready to be drawn, in the look they were traced for.
class MapInkLand {
  MapInkLand(MapCoast coast, this.style, this.picture)
    : land = _outline(coast.coast),
      rings = [for (final ring in coast.rings) _outline(ring)];

  final MapStyle style;

  /// The painted land of an atlas map.
  final ui.Image? picture;
  final Path land;
  final List<Path> rings;

  static Path _outline(List<Float32List> lines) {
    final path = Path();
    for (final line in lines) {
      path.addPath(
        _smooth([
          for (var i = 0; i < line.length; i += 2) Offset(line[i], line[i + 1]),
        ], closed: true),
        Offset.zero,
      );
    }
    return path;
  }
}

/// Rounds a line off by bending towards every point instead of through it.
Path _smooth(List<Offset> points, {bool closed = false}) {
  final path = Path();
  if (points.isEmpty) return path;
  if (points.length < 3) return path..addPolygon(points, false);
  Offset middle(int i) => (points[i] + points[(i + 1) % points.length]) / 2;
  if (closed) {
    final start = middle(points.length - 1);
    path.moveTo(start.dx, start.dy);
    for (var i = 0; i < points.length; i++) {
      final to = middle(i);
      path.quadraticBezierTo(points[i].dx, points[i].dy, to.dx, to.dy);
    }
    return path..close();
  }
  path.moveTo(points.first.dx, points.first.dy);
  for (var i = 1; i < points.length - 1; i++) {
    final to = i == points.length - 2 ? points.last : middle(i);
    path.quadraticBezierTo(points[i].dx, points[i].dy, to.dx, to.dy);
  }
  return path;
}

Path _dashed(Path path, List<double> pattern) {
  final out = Path();
  for (final line in path.computeMetrics()) {
    var at = 0.0;
    for (var i = 0; at < line.length; i++) {
      final step = pattern[i % pattern.length];
      if (i.isEven) out.addPath(line.extractPath(at, at + step), Offset.zero);
      at += step;
    }
  }
  return out;
}

/// The inside of the frame around a pirate map.
final _framed = (Offset.zero & _size).deflate(30);

/// Paper with a worn edge.
final Path _sheet = () {
  final random = math.Random(5);
  final points = <Offset>[];
  void side(Offset from, Offset to, Offset inwards) {
    final steps = ((to - from).distance / 9).round();
    var depth = 5.0;
    for (var i = 0; i < steps; i++) {
      depth = (depth + (random.nextDouble() - .5) * 5).clamp(1.0, 11.0);
      final tear = random.nextInt(34) == 0 ? 7.0 : 0.0;
      points.add(Offset.lerp(from, to, i / steps)! + inwards * (depth + tear));
    }
  }

  final all = Offset.zero & _size;
  side(all.topLeft, all.topRight, const Offset(0, 1));
  side(all.topRight, all.bottomRight, const Offset(-1, 0));
  side(all.bottomRight, all.bottomLeft, const Offset(0, -1));
  side(all.bottomLeft, all.topLeft, const Offset(1, 0));
  return _smooth(points, closed: true);
}();

class _MapPainter extends CustomPainter {
  const _MapPainter(this.land, this.marks);

  final MapInkLand land;
  final List<MapMark> marks;

  bool get pirate => land.style == MapStyle.pirate;

  Offset _on(Offset p) => Offset(p.dx * _size.width, p.dy * _size.height);

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / _size.width, size.height / _size.height);
    if (pirate) {
      canvas.clipPath(_sheet);
      _parchment(canvas);
      canvas
        ..save()
        ..clipRect(_framed);
      _drawn(canvas);
      canvas.restore();
      _frame(canvas);
    } else {
      canvas.clipRRect(
        RRect.fromRectAndRadius(Offset.zero & _size, const Radius.circular(10)),
      );
      if (land.picture case final picture?) {
        paintImage(
          canvas: canvas,
          rect: Offset.zero & _size,
          image: picture,
          fit: BoxFit.fill,
          filterQuality: FilterQuality.medium,
        );
        canvas
          ..save()
          ..clipPath(land.land);
        _grounds(canvas);
        canvas.restore();
      } else {
        _modernBase(canvas);
      }
      _drawn(canvas);
    }
    canvas.restore();
  }

  void _modernBase(Canvas canvas) {
    canvas.drawRect(
      Offset.zero & _size,
      Paint()..color = const Color(0xFFB4DAE8),
    );
    for (final (ring, color) in [
      (land.rings[2], const Color(0xFFC4E3EE)),
      (land.rings[1], const Color(0xFFD5ECF4)),
    ]) {
      canvas.drawPath(ring, Paint()..color = color);
    }
    canvas
      ..drawPath(land.land, Paint()..color = const Color(0xFFF6F2E8))
      ..save()
      ..clipPath(land.land);
    _grounds(canvas);
    canvas
      ..restore()
      ..drawPath(land.land, _pen(const Color(0xFF7FAFC2), 1.5));
  }

  void _parchment(Canvas canvas) {
    final all = Offset.zero & _size;
    canvas
      ..drawRect(all, Paint()..color = const Color(0xFFE9D2A0))
      ..save()
      ..clipRect(_framed)
      ..drawPath(land.land, Paint()..color = const Color(0xFFF6E7C1))
      ..clipPath(land.land);
    _grounds(canvas);
    canvas.restore();
    if (_paper case final paper?) {
      canvas.drawImageRect(
        paper,
        Offset.zero & const Size(_paperWidth * 1.0, _paperHeight * 1.0),
        all,
        Paint()
          ..blendMode = BlendMode.multiply
          ..filterQuality = FilterQuality.medium,
      );
    }
    // Where the sheet was folded.
    for (final (from, to, side) in [
      for (final x in const [1 / 3, 2 / 3])
        (
          Offset(_size.width * x, 0),
          Offset(_size.width * x, _size.height),
          const Offset(1.4, 0),
        ),
      (
        Offset(0, _size.height / 2),
        Offset(_size.width, _size.height / 2),
        const Offset(0, 1.4),
      ),
    ]) {
      canvas
        ..drawLine(from, to, _pen(const Color(0x1F5A3A1A), 1.6))
        ..drawLine(from + side, to + side, _pen(const Color(0x33FFF6DC), 1.4));
    }
    canvas.drawPath(
      _sheet,
      _pen(const Color(0x8C5A3214), 9)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
  }

  void _grounds(Canvas canvas) {
    for (final mark in marks) {
      final ground = mark.ground;
      if (ground == null) continue;
      final color = switch (ground) {
        MapGround.grass => pirate ? 0xFFD9D59B : 0xFFCBE2AF,
        MapGround.sand => pirate ? 0xFFF2D08A : 0xFFF3DFA6,
        MapGround.rock => pirate ? 0xFFCDB48C : 0xFFD3CEC6,
        MapGround.snow => pirate ? 0xFFFFFBF0 : 0xFFFFFFFF,
        MapGround.swamp => pirate ? 0xFFB3B384 : 0xFFA9C19B,
      };
      final points = [for (final p in mark.points) _on(p)];
      final paint = Paint()..color = Color(color);
      // Washes bleed a little on paper.
      if (land.style != MapStyle.modern) {
        paint.maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
      }
      final radius = mark.size * _size.width;
      if (points.length == 1) {
        canvas.drawCircle(points.single, radius, paint);
      } else {
        canvas.drawPath(
          _smooth(points),
          paint
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = radius * 2,
        );
      }
    }
  }

  static Paint _pen(Color color, double width) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = width;

  void _drawn(Canvas canvas) {
    if (pirate) {
      _rivers(canvas);
      for (final (i, ring) in land.rings.indexed) {
        canvas.drawPath(
          ring,
          _pen(mapInk.withValues(alpha: const [.42, .26, .14][i]), .9),
        );
      }
      canvas.drawPath(land.land, _pen(mapInk, 2.1));
    } else {
      _rivers(canvas);
    }
    for (final kind in const [MapLine.border, MapLine.road, MapLine.route]) {
      for (final mark in marks) {
        if (mark.line == kind) _line(canvas, mark);
      }
    }
    for (final mark in marks) {
      final pen = mark.pen;
      if (pen == null) continue;
      final color = mapPenColor(pen, pirate: pirate);
      final width = mark.size * _size.width;
      if (mark.points.length == 1) {
        canvas.drawCircle(
          _on(mark.points.single),
          width / 2,
          Paint()..color = color,
        );
      } else {
        canvas.drawPath(
          _smooth([for (final p in mark.points) _on(p)]),
          _pen(color, width),
        );
      }
    }
    for (final mark in marks) {
      if (mark.kind == MapMarkKind.text) _text(canvas, mark);
    }
  }

  void _rivers(Canvas canvas) {
    canvas
      ..save()
      ..clipPath(land.land);
    final rivers = [
      for (final m in marks)
        if (m.line == MapLine.river)
          (_smooth([for (final p in m.points) _on(p)]), m.size * _size.width),
    ];
    // All banks before any water, so rivers run into each other.
    if (pirate) {
      for (final (path, width) in rivers) {
        canvas.drawPath(path, _pen(mapInk, width + 1.8));
      }
    }
    for (final (path, width) in rivers) {
      canvas.drawPath(
        path,
        _pen(pirate ? const Color(0xFFC9BE93) : const Color(0xFF7DBEDD), width),
      );
    }
    canvas.restore();
  }

  void _line(Canvas canvas, MapMark mark) {
    final path = _smooth([for (final p in mark.points) _on(p)]);
    final w = mark.size * _size.width;
    switch (mark.line!) {
      case MapLine.river:
        break;
      case MapLine.road when pirate:
        canvas.drawPath(
          _dashed(path, [w * 1.6, w * 1.3]),
          _pen(const Color(0xFF6B4623), math.max(w * .55, 1)),
        );
      case MapLine.road:
        canvas
          ..drawPath(path, _pen(const Color(0xFFC79F54), w + 1.6))
          ..drawPath(path, _pen(const Color(0xFFFFE08A), w));
      case MapLine.route:
        canvas.drawPath(
          _dashed(path, [w * 2.6, w * 2.4]),
          _pen(pirate ? const Color(0xFFA3271C) : const Color(0xFF5B57D9), w),
        );
      case MapLine.border:
        canvas.drawPath(
          _dashed(path, [w * 3, w * 1.8, .1, w * 1.8]),
          _pen(
            pirate ? mapInk.withValues(alpha: .75) : const Color(0xFF8C7FA8),
            math.max(w * .7, 1),
          ),
        );
    }
  }

  void _text(Canvas canvas, MapMark mark) {
    final height = mark.size * _size.width;
    final halo = pirate ? const Color(0xCCF3E3BC) : const Color(0xE6FFFFFF);
    final painter = TextPainter(
      text: TextSpan(
        text: mark.what,
        style:
            (pirate
                    ? pirateLettering
                    : const TextStyle(
                        color: Color(0xFF2F3A44),
                        fontWeight: FontWeight.w600,
                      ))
                .copyWith(
                  fontSize: height,
                  height: 1.1,
                  letterSpacing: height * .06,
                  shadows: [
                    for (var i = 0; i < 8; i++)
                      Shadow(
                        color: halo,
                        offset: Offset.fromDirection(
                          i * math.pi / 4,
                          height * .06,
                        ),
                        blurRadius: height * .06,
                      ),
                  ],
                ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: _size.width * .8);
    painter
      ..paint(
        canvas,
        _on(mark.points.first) - Offset(painter.width / 2, painter.height / 2),
      )
      ..dispose();
  }

  void _frame(Canvas canvas) {
    final outer = _framed.inflate(8);
    canvas
      ..drawRect(_framed, _pen(mapInk, 1.6))
      ..drawRect(outer, _pen(mapInk, 1.6));
    final band = Paint()..color = mapInk.withValues(alpha: .85);
    const across = 20, down = 12;
    for (var i = 0; i < across; i += 2) {
      final w = _framed.width / across;
      canvas
        ..drawRect(
          Rect.fromLTWH(_framed.left + i * w, outer.top + 2, w, 4),
          band,
        )
        ..drawRect(
          Rect.fromLTWH(_framed.left + (i + 1) * w, _framed.bottom + 2, w, 4),
          band,
        );
    }
    for (var i = 0; i < down; i += 2) {
      final h = _framed.height / down;
      canvas
        ..drawRect(
          Rect.fromLTWH(outer.left + 2, _framed.top + i * h, 4, h),
          band,
        )
        ..drawRect(
          Rect.fromLTWH(_framed.right + 2, _framed.top + (i + 1) * h, 4, h),
          band,
        );
    }
  }

  @override
  bool shouldRepaint(_MapPainter old) =>
      !identical(old.land, land) || !identical(old.marks, marks);
}
