import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../model/map_mark.dart';
import '../model/map_scatter.dart';

/// The colours a style draws its trees, mountains and towns in.
class MapInk {
  const MapInk({
    required this.line,
    required this.paper,
    required this.leaf,
    required this.pine,
    required this.stone,
    required this.roof,
    required this.water,
    required this.accent,
  });

  final Color line;
  final Color paper;
  final Color leaf;
  final Color pine;
  final Color stone;
  final Color roof;
  final Color water;
  final Color accent;

  static MapInk of(MapStyle style) => switch (style) {
    MapStyle.ink => const MapInk(
      line: Color(0xFF15130F),
      paper: Color(0xFFFFFFFF),
      leaf: Color(0xFFFFFFFF),
      pine: Color(0xFFFFFFFF),
      stone: Color(0xFFFFFFFF),
      roof: Color(0xFF15130F),
      water: Color(0xFF15130F),
      accent: Color(0xFF15130F),
    ),
    MapStyle.pirate => const MapInk(
      line: Color(0xFF3F2A17),
      paper: Color(0xFFF4E3BA),
      leaf: Color(0xFFDDD3A0),
      pine: Color(0xFFCFC892),
      stone: Color(0xFFEBD6A8),
      roof: Color(0xFF7A3B20),
      water: Color(0xFF4F6A68),
      accent: Color(0xFFA3271C),
    ),
    _ => const MapInk(
      line: Color(0xFF26313A),
      paper: Color(0xFFF7F3EA),
      leaf: Color(0xFF5E9A4B),
      pine: Color(0xFF3B7350),
      stone: Color(0xFFB9AFA4),
      roof: Color(0xFFB4553D),
      water: Color(0xFFD6E9F7),
      accent: Color(0xFFD13A32),
    ),
  };
}

/// Every drawing the scatter brush uses, on one picture per style, so
/// thousands of trees are drawn at once. They are about as large as they end
/// up on screen, because small copies of a large picture lose their lines.
class MapSprites {
  MapSprites._(this._picture, this._detail);

  final ui.Image _picture;

  /// Pixels per unit of the map.
  final double _detail;

  static const _square = 128.0;

  /// Where the foot of a drawing is in its square.
  static const _foot = Offset(64, 112);

  static final _made = <(MapStyle, double), MapSprites>{};

  /// How far down the picture every kind starts, in units of the map.
  static final Map<MapScatter, double> _rows = () {
    var top = 0.0;
    return {
      for (final kind in MapScatter.values)
        if (kind != MapScatter.clear)
          kind:
              (top += MapScattering.sizeOf(kind)) - MapScattering.sizeOf(kind),
    };
  }();

  /// [pixels] is how many pixels of the screen one unit of the map takes.
  static MapSprites of(MapStyle style, double pixels) {
    var detail = .25;
    while (detail < pixels && detail < 8) {
      detail *= 2;
    }
    if (_made[(style, detail)] case final known?) return known;
    if (_made.length > 5) _made.remove(_made.keys.first);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(detail);
    final ink = MapInk.of(style);
    for (final MapEntry(key: kind, value: top) in _rows.entries) {
      final side = MapScattering.sizeOf(kind);
      for (var i = 0; i < MapScattering.variants; i++) {
        canvas
          ..save()
          ..translate(i * side, top)
          ..scale(side / _square)
          ..clipRect(const Rect.fromLTWH(2, 2, _square - 4, _square - 4));
        paintScatter(canvas, kind, i, ink);
        canvas.restore();
      }
    }
    final picture = recorder.endRecording();
    final last = _rows.keys.last;
    final widest = MapScattering.sizeOf(MapScatter.mountains);
    final image = picture.toImageSync(
      (widest * MapScattering.variants * detail).ceil(),
      ((_rows[last]! + MapScattering.sizeOf(last)) * detail).ceil(),
    );
    picture.dispose();
    return _made[(style, detail)] = MapSprites._(image, detail);
  }

  void draw(Canvas canvas, List<MapSprite> sprites) {
    if (sprites.isEmpty) return;
    canvas.drawAtlas(
      _picture,
      [
        for (final s in sprites)
          () {
            final side = MapScattering.sizeOf(s.kind) * _detail;
            return RSTransform.fromComponents(
              rotation: 0,
              scale: s.size / side,
              anchorX: _foot.dx / _square * side,
              anchorY: _foot.dy / _square * side,
              translateX: s.foot.dx,
              translateY: s.foot.dy,
            );
          }(),
      ],
      [
        for (final s in sprites)
          () {
            final side = MapScattering.sizeOf(s.kind) * _detail;
            return Rect.fromLTWH(
              s.variant * side,
              _rows[s.kind]! * _detail,
              side,
              side,
            );
          }(),
      ],
      null,
      null,
      null,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }
}

Paint _stroke(Color color, double width) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round
  ..strokeWidth = width;

Paint _fill(Color color) => Paint()..color = color;

Path _poly(List<double> flat, {bool close = false}) => Path()
  ..addPolygon([
    for (var i = 0; i < flat.length; i += 2) Offset(flat[i], flat[i + 1]),
  ], close);

/// Draws one tree, mountain and so on in a square of 128, with its foot at
/// (64, 112).
void paintScatter(Canvas canvas, MapScatter kind, int variant, MapInk ink) {
  final random = math.Random(kind.index * 100 + variant + 7);
  double some(double from, double to) =>
      from + random.nextDouble() * (to - from);
  switch (kind) {
    case MapScatter.mountains:
      _mountain(canvas, ink, some);
    case MapScatter.hills:
      final top = some(66, 78), left = some(12, 20), right = some(108, 116);
      final hill = Path()
        ..moveTo(left, 112)
        ..cubicTo(left + 22, top - 4, 60, top - 14, 74, top)
        ..cubicTo(90, top + 12, 100, 100, right, 112);
      canvas
        ..drawPath(hill, _fill(ink.stone))
        ..drawPath(hill, _stroke(ink.line, 4));
      for (var i = 0; i < 6; i++) {
        final x = 74 + i * 6.0, y = top + 5 + i * i * .9;
        canvas.drawLine(
          Offset(x, y),
          Offset(x - some(2, 6), y + some(12, 24)),
          _stroke(ink.line, 2.4),
        );
      }
    case MapScatter.forest:
      canvas.drawPath(
        _poly([60, 92, 59, 112, 68, 112, 68, 92]),
        _stroke(ink.line, 4),
      );
      final middle = Offset(64 + some(-3, 3), 62);
      final wide = some(30, 37), high = some(34, 41);
      final crown = Path();
      const lobes = 9;
      Offset rim(double turn, double out) =>
          middle +
          Offset(math.cos(turn) * wide * out, math.sin(turn) * high * out);
      final turns = [
        for (var i = 0; i < lobes; i++)
          (i + some(-.22, .22)) * 2 * math.pi / lobes,
      ];
      crown.moveTo(rim(turns.first, 1).dx, rim(turns.first, 1).dy);
      for (var i = 0; i < lobes; i++) {
        final to = turns[(i + 1) % lobes] + (i == lobes - 1 ? 2 * math.pi : 0);
        final bump = rim((turns[i] + to) / 2, 1.34);
        final end = rim(to, 1);
        crown.quadraticBezierTo(bump.dx, bump.dy, end.dx, end.dy);
      }
      crown.close();
      canvas
        ..drawPath(crown, _fill(ink.leaf))
        ..drawPath(crown, _stroke(ink.line, 4.4));
      for (final (turn, out) in [
        (-.35, .66),
        (.35, .7),
        (1.05, .7),
        (.2, .3),
      ]) {
        final at = rim(turn + some(-.15, .15), out);
        canvas.drawArc(
          Rect.fromCircle(center: at, radius: some(7, 10)),
          -.5,
          2.2,
          false,
          _stroke(ink.line, 2.8),
        );
      }
    case MapScatter.pines:
      final top = some(14, 26);
      canvas.drawLine(
        const Offset(64, 98),
        const Offset(64, 112),
        _stroke(ink.line, 6),
      );
      const tiers = 4;
      final right = <double>[], left = <double>[];
      for (var i = 0; i < tiers; i++) {
        final y = top + (100 - top) * (i + 1) / tiers;
        final w = 9 + 7.6 * (i + 1) + some(-2, 2);
        right.addAll([64 + w, y + some(-2, 2), 64 + w * .5, y - 5]);
        left.addAll([64 - w, y + some(-2, 2), 64 - w * .5, y - 5]);
      }
      final tree = _poly([
        64,
        top,
        ...right.take(right.length - 2),
        for (var i = left.length - 4; i >= 0; i -= 2) ...[left[i], left[i + 1]],
      ], close: true);
      canvas
        ..drawPath(tree, _fill(ink.pine))
        ..drawPath(tree, _stroke(ink.line, 4));
      for (var i = 0; i < 5; i++) {
        final y = top + 26 + i * 13.0;
        canvas.drawLine(
          Offset(66 + i * 1.5, y),
          Offset(70 + i * 4.2, y + 9),
          _stroke(ink.line, 3),
        );
      }
    case MapScatter.palms:
      final lean = some(-14, 14);
      final crown = Offset(64 + lean, some(42, 50));
      canvas.drawPath(
        Path()
          ..moveTo(64, 112)
          ..quadraticBezierTo(64 - lean * .3, 80, crown.dx, crown.dy),
        _stroke(ink.line, 6),
      );
      for (var i = 0; i < 7; i++) {
        final turn = math.pi * (1.12 - i * .206);
        final far =
            crown + Offset(math.cos(turn) * 40, -math.sin(turn) * 26 + 13);
        final up =
            crown + Offset(math.cos(turn) * 25, -math.sin(turn) * 28 - 12);
        final under = Offset.lerp(up, crown, .3)! + const Offset(0, 12);
        final leaf = Path()
          ..moveTo(crown.dx, crown.dy)
          ..quadraticBezierTo(up.dx, up.dy, far.dx, far.dy)
          ..quadraticBezierTo(under.dx, under.dy, crown.dx, crown.dy);
        canvas
          ..drawPath(leaf, _fill(ink.leaf))
          ..drawPath(leaf, _stroke(ink.line, 3.2));
      }
    case MapScatter.marsh:
      final reeds = _stroke(ink.line, 4.4);
      for (var i = 0; i < 7; i++) {
        final x = 40 + i * 8.0;
        final high = 26 + 30 * math.sin((i + 1) * math.pi / 8) + some(-6, 6);
        canvas.drawPath(
          Path()
            ..moveTo(52 + i * 4, 104)
            ..quadraticBezierTo(
              54 + i * 3.4,
              104 - high * .6,
              x + (i - 3) * 5,
              104 - high,
            ),
          reeds,
        );
      }
      canvas
        ..drawLine(const Offset(26, 107), Offset(some(80, 92), 107), reeds)
        ..drawLine(const Offset(58, 116), Offset(some(98, 110), 116), reeds);
    case MapScatter.dunes:
      final top = some(80, 90), lean = some(-6, 6);
      canvas
        ..drawPath(
          Path()
            ..moveTo(10, 110)
            ..quadraticBezierTo(42 + lean, top - 12, 70 + lean, top)
            ..quadraticBezierTo(86, top + 20, 118, 110),
          _stroke(ink.line, 3.8),
        )
        ..drawPath(
          Path()
            ..moveTo(70 + lean, top)
            ..quadraticBezierTo(56, top + 14, 66, 110),
          _stroke(ink.line, 2.6),
        );
      for (var i = 0; i < 5; i++) {
        canvas.drawCircle(
          Offset(some(74, 98), some(103, 112)),
          1.8,
          _fill(ink.line),
        );
      }
    case MapScatter.waves:
      final pen = _stroke(ink.water, 3.8);
      for (var row = 0; row < 2 + variant % 2; row++) {
        final x = some(10, 34), y = 82 + row * 14.0;
        final path = Path()..moveTo(x, y);
        final crests = 1 + random.nextInt(2);
        for (var i = 0; i < crests; i++) {
          final from = x + i * 34;
          path
            ..quadraticBezierTo(from + 14, y - 1, from + 19, y - 9)
            ..quadraticBezierTo(from + 21, y, from + 36, y);
        }
        canvas.drawPath(path, pen);
      }
    case MapScatter.clear:
      break;
  }
}

/// A peak with a lit and a hatched side, like an old engraving.
void _mountain(
  Canvas canvas,
  MapInk ink,
  double Function(double from, double to) some,
) {
  final peak = Offset(some(52, 74), some(8, 24));
  final from = Offset(some(4, 12), 112), to = Offset(some(114, 124), 112);
  List<Offset> slope(Offset a, Offset b, int steps, double rough) => [
    a,
    for (var i = 1; i < steps; i++)
      Offset.lerp(a, b, i / steps)! + Offset(some(-1, 1), some(-1, 1)) * rough,
    b,
  ];
  final left = slope(peak, from, 8, 3.4), right = slope(peak, to, 8, 3.4);
  final foot = Offset(peak.dx + some(4, 14), 112);
  // The ridge runs down from the peak in zigzags.
  final ridge = [
    for (var i = 0; i <= 7; i++)
      Offset.lerp(peak, foot, i / 7)! +
          (i == 0 ? Offset.zero : Offset(i.isEven ? 5 : -5, 0) * (.5 + i / 9)),
  ];
  final whole = Path()..addPolygon([...left.reversed, ...right.skip(1)], true);
  final shade = Path()..addPolygon([...ridge.reversed, ...right.skip(1)], true);
  canvas
    ..drawPath(whole, _fill(ink.stone))
    ..save()
    ..clipPath(shade);
  for (var i = 0; i < 17; i++) {
    final t = i / 17;
    final start = Offset.lerp(peak, to, t)! + Offset(0, some(-2, 2));
    final long = (112 - start.dy) * some(.35, .95);
    canvas.drawLine(
      start,
      start + Offset(-long * some(.2, .34), long),
      _stroke(ink.line, some(1.8, 3)),
    );
  }
  canvas.restore();
  // Gullies on the side in the light.
  for (var i = 0; i < 5; i++) {
    final t = .2 + i * .16;
    final start = Offset.lerp(peak, from, t)! + Offset(some(3, 7), some(3, 8));
    final long = (112 - start.dy) * some(.25, .5);
    canvas.drawPath(
      _poly([
        start.dx,
        start.dy,
        start.dx + long * .16,
        start.dy + long * .45,
        start.dx + long * .08,
        start.dy + long,
      ]),
      _stroke(ink.line, 1.9),
    );
  }
  canvas
    ..drawPath(Path()..addPolygon(ridge, false), _stroke(ink.line, 2.8))
    ..drawPath(Path()..addPolygon(left, false), _stroke(ink.line, 3.6))
    ..drawPath(Path()..addPolygon(right, false), _stroke(ink.line, 4.2));
}

/// Draws a symbol in a square around [at], [size] wide.
void paintSymbol(
  Canvas canvas,
  MapSymbol symbol,
  Offset at,
  double size,
  MapInk ink,
) {
  canvas
    ..save()
    ..translate(at.dx - size / 2, at.dy - size / 2)
    ..scale(size / 100);
  final line = _stroke(ink.line, 3.4), thin = _stroke(ink.line, 2.2);
  final dark = _fill(ink.line),
      paper = _fill(ink.paper),
      roof = _fill(ink.roof);

  void shape(Path path, Paint fill, [Paint? pen]) => canvas
    ..drawPath(path, fill)
    ..drawPath(path, pen ?? line);
  void box(double l, double t, double r, double b, [Paint? fill]) =>
      shape(Path()..addRect(Rect.fromLTRB(l, t, r, b)), fill ?? paper);
  void battlements(double l, double t, double r, double b, int teeth) {
    final step = (r - l) / (teeth * 2 - 1);
    shape(
      _poly([
        l,
        b,
        for (var i = 0; i < teeth; i++) ...[
          l + step * i * 2,
          t,
          l + step * (i * 2 + 1),
          t,
          if (i < teeth - 1) ...[
            l + step * (i * 2 + 1),
            t + 6,
            l + step * (i * 2 + 2),
            t + 6,
          ],
        ],
        r,
        b,
      ], close: true),
      paper,
    );
  }

  void house(double l, double b, double w, double h) {
    box(l, b - h, l + w, b);
    shape(
      _poly([
        l - 3,
        b - h,
        l + w / 2,
        b - h - w * .62,
        l + w + 3,
        b - h,
      ], close: true),
      roof,
    );
  }

  void spire(double x, double top, double b, double w) {
    box(x - w / 2, top + w * 1.5, x + w / 2, b);
    shape(
      _poly([
        x - w / 2 - 3,
        top + w * 1.5,
        x,
        top,
        x + w / 2 + 3,
        top + w * 1.5,
      ], close: true),
      roof,
    );
  }

  switch (symbol) {
    case MapSymbol.city:
      spire(24, 22, 80, 13);
      house(34, 80, 18, 24);
      spire(60, 8, 80, 15);
      house(70, 80, 18, 20);
      battlements(6, 62, 94, 86, 9);
      canvas.drawPath(
        Path()
          ..moveTo(43, 86)
          ..lineTo(43, 78)
          ..arcToPoint(const Offset(57, 78), radius: const Radius.circular(7))
          ..lineTo(57, 86)
          ..close(),
        dark,
      );
    case MapSymbol.castle:
      battlements(34, 18, 66, 84, 4);
      battlements(8, 40, 30, 84, 3);
      battlements(70, 40, 92, 84, 3);
      battlements(28, 56, 72, 84, 5);
      canvas
        ..drawPath(
          Path()
            ..moveTo(42, 84)
            ..lineTo(42, 74)
            ..arcToPoint(const Offset(58, 74), radius: const Radius.circular(8))
            ..lineTo(58, 84)
            ..close(),
          dark,
        )
        ..drawRect(const Rect.fromLTWH(47, 34, 6, 11), dark)
        ..drawRect(const Rect.fromLTWH(17, 54, 4, 9), dark)
        ..drawRect(const Rect.fromLTWH(79, 54, 4, 9), dark)
        ..drawLine(const Offset(50, 18), const Offset(50, 3), thin);
      shape(
        _poly([50, 3, 66, 7, 50, 12], close: true),
        _fill(ink.accent),
        thin,
      );
    case MapSymbol.village:
      house(38, 54, 22, 14);
      house(12, 80, 24, 15);
      house(58, 82, 26, 16);
    case MapSymbol.tower:
      shape(_poly([36, 88, 40, 34, 60, 34, 64, 88], close: true), paper);
      battlements(33, 20, 67, 36, 4);
      canvas
        ..drawRect(const Rect.fromLTWH(47, 46, 6, 11), dark)
        ..drawRect(const Rect.fromLTWH(45, 74, 10, 14), dark);
    case MapSymbol.ruins:
      for (final (x, top) in [
        (14.0, 34.0),
        (36.0, 22.0),
        (58.0, 46.0),
        (78.0, 30.0),
      ]) {
        shape(
          _poly([
            x,
            82,
            x,
            top + 6,
            x + 4,
            top,
            x + 7,
            top + 5,
            x + 11,
            top + 1,
            x + 11,
            82,
          ], close: true),
          paper,
        );
        canvas.drawLine(Offset(x + 5, top + 14), Offset(x + 5, 74), thin);
      }
      shape(_poly([11, 32, 13, 24, 52, 13, 53, 21], close: true), paper);
      canvas
        ..drawLine(const Offset(6, 84), const Offset(95, 84), line)
        ..drawCircle(const Offset(68, 90), 3, line);
    case MapSymbol.temple:
      shape(_poly([8, 38, 50, 14, 92, 38], close: true), paper);
      for (var i = 0; i < 5; i++) {
        box(14 + i * 16.2, 38, 21 + i * 16.2, 78);
      }
      box(8, 78, 92, 86);
      canvas.drawCircle(const Offset(50, 29), 4, dark);
    case MapSymbol.harbor:
      final anchor = Path()
        ..addOval(Rect.fromCircle(center: const Offset(50, 17), radius: 8))
        ..moveTo(50, 25)
        ..lineTo(50, 86)
        ..moveTo(32, 36)
        ..lineTo(68, 36)
        ..moveTo(16, 58)
        ..quadraticBezierTo(22, 84, 50, 86)
        ..quadraticBezierTo(78, 84, 84, 58)
        ..moveTo(9, 66)
        ..lineTo(16, 57)
        ..lineTo(25, 65)
        ..moveTo(75, 65)
        ..lineTo(84, 57)
        ..lineTo(91, 66);
      canvas
        ..drawPath(anchor, _stroke(ink.paper, 14))
        ..drawPath(anchor, _stroke(ink.line, 6.5));
    case MapSymbol.lighthouse:
      for (final (a, b) in const [
        (Offset(38, 20), Offset(12, 10)),
        (Offset(38, 25), Offset(10, 30)),
        (Offset(62, 20), Offset(88, 10)),
        (Offset(62, 25), Offset(90, 30)),
      ]) {
        canvas.drawLine(a, b, thin);
      }
      shape(_poly([37, 86, 42, 34, 58, 34, 63, 86], close: true), paper);
      canvas
        ..drawPath(
          _poly([40.4, 52, 41.4, 42, 58.6, 42, 59.6, 52], close: true),
          _fill(ink.accent),
        )
        ..drawPath(
          _poly([38.4, 72, 39.4, 62, 60.6, 62, 61.6, 72], close: true),
          _fill(ink.accent),
        );
      box(42, 17, 58, 34);
      shape(_poly([38, 17, 50, 5, 62, 17], close: true), roof);
      canvas.drawLine(const Offset(22, 88), const Offset(78, 88), line);
    case MapSymbol.mine:
      shape(
        Path()
          ..moveTo(6, 86)
          ..quadraticBezierTo(22, 22, 50, 16)
          ..quadraticBezierTo(80, 24, 94, 86)
          ..close(),
        _fill(ink.stone),
      );
      canvas.drawPath(
        Path()
          ..moveTo(30, 86)
          ..lineTo(30, 62)
          ..quadraticBezierTo(50, 34, 70, 62)
          ..lineTo(70, 86)
          ..close(),
        dark,
      );
      for (final (x, y) in const [
        (20.0, 64.0),
        (33.0, 38.0),
        (68.0, 36.0),
        (80.0, 62.0),
      ]) {
        canvas.drawLine(Offset(x, y), Offset(x + 6, y + 9), thin);
      }
    case MapSymbol.camp:
      shape(_poly([8, 82, 44, 20, 80, 82], close: true), paper);
      canvas
        ..drawPath(_poly([32, 82, 44, 40, 56, 82], close: true), dark)
        ..drawLine(const Offset(44, 20), const Offset(38, 10), line)
        ..drawLine(const Offset(44, 20), const Offset(50, 10), line);
      shape(_poly([64, 54, 72, 40, 94, 82, 80, 82], close: true), paper);
    case MapSymbol.battle:
      for (final flip in const [false, true]) {
        canvas.save();
        if (flip) {
          canvas
            ..translate(100, 0)
            ..scale(-1, 1);
        }
        shape(_poly([84, 8, 86, 20, 36, 74, 28, 66], close: true), paper, thin);
        canvas
          ..drawLine(
            const Offset(22, 60),
            const Offset(42, 80),
            _stroke(ink.line, 6),
          )
          ..drawLine(
            const Offset(31, 70),
            const Offset(16, 86),
            _stroke(ink.line, 7),
          )
          ..restore();
      }
    case MapSymbol.volcano:
      shape(
        _poly([
          4,
          88,
          24,
          60,
          36,
          36,
          44,
          40,
          52,
          36,
          62,
          38,
          76,
          62,
          96,
          88,
        ], close: true),
        _fill(ink.stone),
      );
      canvas.drawPath(
        _poly([
          40,
          40,
          46,
          56,
          42,
          66,
          50,
          78,
          54,
          60,
          51,
          50,
          58,
          39,
        ], close: true),
        _fill(ink.accent),
      );
      for (var i = 0; i < 6; i++) {
        canvas.drawLine(
          Offset(64 + i * 4.6, 46 + i * 7.0),
          Offset(60 + i * 4.0, 64 + i * 4.6),
          thin,
        );
      }
      canvas.drawPath(
        Path()
          ..moveTo(44, 30)
          ..quadraticBezierTo(32, 24, 42, 16)
          ..quadraticBezierTo(50, 10, 44, 4)
          ..moveTo(56, 30)
          ..quadraticBezierTo(68, 24, 60, 16)
          ..quadraticBezierTo(54, 9, 64, 4),
        thin,
      );
    case MapSymbol.ship:
      canvas
        ..drawLine(const Offset(48, 8), const Offset(48, 70), line)
        ..drawLine(const Offset(26, 24), const Offset(26, 68), line)
        ..drawLine(const Offset(70, 26), const Offset(70, 68), line);
      for (final (x, t, w, b) in const [
        (48.0, 14.0, 13.0, 36.0),
        (48.0, 38.0, 16.0, 62.0),
        (26.0, 28.0, 10.0, 58.0),
        (70.0, 30.0, 10.0, 58.0),
      ]) {
        shape(
          Path()
            ..moveTo(x - w, t)
            ..lineTo(x + w * .8, t)
            ..quadraticBezierTo(x + w * 1.5, (t + b) / 2, x + w * .8, b)
            ..lineTo(x - w, b)
            ..quadraticBezierTo(x - w * .4, (t + b) / 2, x - w, t)
            ..close(),
          paper,
          thin,
        );
      }
      shape(
        _poly([48, 8, 64, 5, 48, 13], close: true),
        _fill(ink.accent),
        thin,
      );
      shape(
        Path()
          ..moveTo(6, 62)
          ..lineTo(18, 68)
          ..lineTo(78, 68)
          ..lineTo(96, 58)
          ..quadraticBezierTo(90, 84, 78, 88)
          ..lineTo(24, 88)
          ..quadraticBezierTo(12, 82, 6, 62)
          ..close(),
        _fill(ink.roof),
      );
      canvas.drawPath(
        Path()
          ..moveTo(2, 94)
          ..quadraticBezierTo(14, 87, 26, 94)
          ..quadraticBezierTo(38, 87, 50, 94)
          ..quadraticBezierTo(62, 87, 74, 94)
          ..quadraticBezierTo(86, 87, 98, 94),
        _stroke(ink.water, 2.6),
      );
    case MapSymbol.serpent:
      Path hump(double l, double r, double top) => Path()
        ..moveTo(l, 80)
        ..cubicTo(l, top, r, top, r, 80)
        ..lineTo(r - 9, 80)
        ..cubicTo(r - 10, top + 17, l + 10, top + 17, l + 9, 80)
        ..close();
      shape(hump(38, 68, 34), _fill(ink.leaf));
      shape(hump(70, 92, 50), _fill(ink.leaf));
      shape(
        Path()
          ..moveTo(18, 80)
          ..cubicTo(14, 60, 30, 52, 24, 36)
          ..lineTo(6, 38)
          ..lineTo(4, 30)
          ..quadraticBezierTo(16, 14, 30, 20)
          ..cubicTo(48, 32, 24, 60, 30, 80)
          ..close(),
        _fill(ink.leaf),
      );
      canvas
        ..drawCircle(const Offset(20, 27), 2.6, dark)
        ..drawPath(_poly([30, 20, 36, 12, 37, 27, 43, 27, 37, 37]), thin)
        ..drawPath(
          Path()
            ..moveTo(4, 86)
            ..quadraticBezierTo(16, 79, 28, 86)
            ..quadraticBezierTo(40, 79, 52, 86)
            ..quadraticBezierTo(64, 79, 76, 86)
            ..quadraticBezierTo(86, 79, 98, 86),
          _stroke(ink.water, 2.8),
        );
    case MapSymbol.whirlpool:
      for (var arm = 0; arm < 3; arm++) {
        final path = Path();
        for (var i = 0; i <= 40; i++) {
          final t = i / 40;
          final turn = arm * 2 * math.pi / 3 + t * 5;
          final p = Offset(
            50 + math.cos(turn) * 44 * (1 - t),
            50 + math.sin(turn) * 30 * (1 - t),
          );
          i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
        }
        canvas.drawPath(path, _stroke(ink.water, 3));
      }
    case MapSymbol.compass:
      canvas
        ..drawCircle(const Offset(50, 54), 32, thin)
        ..drawCircle(const Offset(50, 54), 28, _stroke(ink.line, 1.2));
      for (final (long, wide, start) in const [
        (26.0, 6.0, math.pi / 4),
        (43.0, 8.0, 0.0),
      ]) {
        for (var i = 0; i < 4; i++) {
          final turn = start + i * math.pi / 2;
          Offset at(double angle, double far) =>
              const Offset(50, 54) +
              Offset(math.sin(angle), -math.cos(angle)) * far;
          final tip = at(turn, long);
          for (final side in const [-1, 1]) {
            final waist = at(turn + side * math.pi / 4, wide * 1.3);
            shape(
              Path()..addPolygon([const Offset(50, 54), tip, waist], true),
              side > 0 ? dark : paper,
              _stroke(ink.line, 1.4),
            );
          }
        }
      }
      canvas.drawPath(
        _poly([45, 9, 45, 0, 55, 9, 55, 0]),
        _stroke(ink.accent, 2.4),
      );
    case MapSymbol.skull:
      for (final (a, b) in const [
        (Offset(14, 66), Offset(86, 92)),
        (Offset(86, 66), Offset(14, 92)),
      ]) {
        canvas
          ..drawLine(a, b, _stroke(ink.line, 11))
          ..drawLine(a, b, _stroke(ink.paper, 5));
        for (final end in [a, b]) {
          canvas
            ..drawCircle(end, 6, paper)
            ..drawCircle(end, 6, thin);
        }
      }
      shape(
        Path()
          ..moveTo(34, 74)
          ..lineTo(33, 60)
          ..cubicTo(12, 48, 20, 8, 50, 8)
          ..cubicTo(80, 8, 88, 48, 67, 60)
          ..lineTo(66, 74)
          ..close(),
        paper,
      );
      canvas
        ..drawOval(const Rect.fromLTWH(30, 34, 15, 16), dark)
        ..drawOval(const Rect.fromLTWH(55, 34, 15, 16), dark)
        ..drawPath(_poly([50, 50, 46, 58, 54, 58], close: true), dark)
        ..drawLine(const Offset(43, 65), const Offset(43, 74), thin)
        ..drawLine(const Offset(50, 65), const Offset(50, 74), thin)
        ..drawLine(const Offset(57, 65), const Offset(57, 74), thin);
    case MapSymbol.cross:
      canvas
        ..drawPath(
          Path()
            ..moveTo(16, 18)
            ..quadraticBezierTo(54, 44, 86, 84),
          _stroke(ink.accent, 13),
        )
        ..drawPath(
          Path()
            ..moveTo(84, 14)
            ..quadraticBezierTo(52, 48, 18, 86),
          _stroke(ink.accent, 13),
        );
  }
  canvas.restore();
}

/// A small example of a symbol or something to scatter, for on a button.
class MapSample extends StatelessWidget {
  const MapSample.symbol(
    MapSymbol this.symbol, {
    super.key,
    required this.style,
  }) : scatter = null;
  const MapSample.scatter(
    MapScatter this.scatter, {
    super.key,
    required this.style,
  }) : symbol = null;

  final MapSymbol? symbol;
  final MapScatter? scatter;
  final MapStyle style;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _SamplePainter(symbol, scatter, style));
}

class _SamplePainter extends CustomPainter {
  const _SamplePainter(this.symbol, this.scatter, this.style);

  final MapSymbol? symbol;
  final MapScatter? scatter;
  final MapStyle style;

  @override
  void paint(Canvas canvas, Size size) {
    final ink = MapInk.of(style);
    if (symbol case final symbol?) {
      paintSymbol(canvas, symbol, size.center(Offset.zero), size.width, ink);
    } else if (scatter case final scatter?) {
      canvas.scale(size.width / 128);
      paintScatter(canvas, scatter, 1, ink);
    }
  }

  @override
  bool shouldRepaint(_SamplePainter old) =>
      old.symbol != symbol || old.scatter != scatter || old.style != style;
}
