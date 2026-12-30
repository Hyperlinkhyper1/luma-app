import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show compute, listEquals;
import 'package:flutter/material.dart';

import '../model/map_coast.dart';
import '../model/map_mark.dart';
import '../model/map_scatter.dart';
import '../model/story_terrain.dart';
import 'map_symbols.dart';

const mapInk = Color(0xFF3F2A17);

/// What a map in [style] is drawn with.
Color mapLineColor(MapStyle style) => MapInk.of(style).line;

/// What is left open around letters, so they can be read on anything.
Color mapHalo(MapStyle style) => switch (style) {
  MapStyle.pirate => const Color(0xD9F3E3BC),
  MapStyle.ink => const Color(0xF2FFFFFF),
  _ => const Color(0xD9FFFFFF),
};

Color mapPenColor(MapPen pen, MapStyle style) {
  final pirate = style == MapStyle.pirate;
  return Color(switch (pen) {
    MapPen.ink =>
      pirate
          ? 0xFF3F2A17
          : style == MapStyle.ink
          ? 0xFF15130F
          : 0xFF26313A,
    MapPen.brown => pirate ? 0xFF8A6236 : 0xFF9A7049,
    MapPen.red => pirate ? 0xFFA3271C : 0xFFE0443E,
    MapPen.yellow => pirate ? 0xFFD9A93F : 0xFFF5C542,
    MapPen.green => pirate ? 0xFF6E7B45 : 0xFF5FA05A,
    MapPen.blue => pirate ? 0xFF4F7480 : 0xFF3F8FC4,
    MapPen.white => pirate ? 0xFFFBF1D8 : 0xFFFFFFFF,
  });
}

/// Printed in colour, washed on old paper, or tinted on a white sheet.
Color mapGroundColor(MapGround ground, MapStyle style) => Color(switch (style) {
  MapStyle.pirate => switch (ground) {
    MapGround.grass => 0xFFD9D59B,
    MapGround.sand => 0xFFF2D08A,
    MapGround.rock => 0xFFCDB48C,
    MapGround.snow => 0xFFFFFBF0,
    MapGround.swamp => 0xFFB3B384,
    MapGround.forest => 0xFFBFC283,
    MapGround.jungle => 0xFFA5B077,
    MapGround.desert => 0xFFEBC27C,
    MapGround.tundra => 0xFFDAD6BC,
    MapGround.lake => 0xFFB9C2A6,
    MapGround.shallow => 0xFFD6CFA6,
    MapGround.deep => 0xFFC2B98F,
  },
  MapStyle.ink => switch (ground) {
    MapGround.grass => 0xFFE6F0D8,
    MapGround.sand => 0xFFF8EFD2,
    MapGround.rock => 0xFFE4E0DB,
    MapGround.snow => 0xFFF4F9FC,
    MapGround.swamp => 0xFFDDE3CB,
    MapGround.forest => 0xFFD3E5C8,
    MapGround.jungle => 0xFFC0DDC3,
    MapGround.desert => 0xFFF6E2B8,
    MapGround.tundra => 0xFFE3EAE6,
    MapGround.lake => 0xFFD3E7F2,
    MapGround.shallow => 0xFFE3F1F7,
    MapGround.deep => 0xFFC9DFEA,
  },
  _ => switch (ground) {
    MapGround.grass => 0xFF93B65A,
    MapGround.sand => 0xFFE3CE9B,
    MapGround.rock => 0xFF8B7D6E,
    MapGround.snow => 0xFFF2F5F7,
    MapGround.swamp => 0xFF67733F,
    MapGround.forest => 0xFF4B803A,
    MapGround.jungle => 0xFF24693F,
    MapGround.desert => 0xFFDDB26B,
    MapGround.tundra => 0xFFA7B6A2,
    MapGround.lake => 0xFF4A88C2,
    MapGround.shallow => 0xFF3A72A8,
    MapGround.deep => 0xFF1E3E64,
  },
});

/// What of a map is shown. This isn't part of the map itself.
class MapLook {
  const MapLook({this.relief = true, this.grid = false, this.lines = true});

  /// Light and shadow on the land of a modern map.
  final bool relief;
  final bool grid;

  /// Roads, routes and borders.
  final bool lines;

  @override
  bool operator ==(Object other) =>
      other is MapLook &&
      other.relief == relief &&
      other.grid == grid &&
      other.lines == lines;

  @override
  int get hashCode => Object.hash(relief, grid, lines);
}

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
  const MapPicture({
    super.key,
    required this.terrain,
    this.begun = const [],
    this.look = const MapLook(),
    this.zoom = 1,
    this.onLandReady,
  });

  final StoryTerrain terrain;

  /// What is being drawn right now, on top of the rest.
  final List<MapMark> begun;
  final MapLook look;

  /// How far it is zoomed in by what is around it.
  final double zoom;

  /// Called once the coasts and grounds of the given terrain are on screen.
  final void Function(StoryTerrain terrain, MapInkLand land)? onLandReady;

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
    _land?.dispose();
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
        compute(_work, terrain.copyWith(marks: terrain.grounds.toList())),
        terrain.style == MapStyle.pirate ? _loadPaper() : Future<void>.value(),
      ).wait;
      final pixels = land.pixels;
      final picture = pixels == null
          ? null
          : await _image(pixels, StoryTerrain.width, StoryTerrain.height);
      final shades = land.coast.relief;
      final relief = shades == null
          ? null
          : await _image(shades, MapCoast.reliefWidth, MapCoast.reliefHeight);
      final ready = MapInkLand(land.coast, terrain, picture, relief);
      if (!mounted) return ready.dispose();
      setState(() {
        _land?.dispose();
        _land = ready;
      });
      widget.onLandReady?.call(terrain, ready);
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
              painter: _MapPainter(
                land,
                widget.terrain.marks,
                widget.begun,
                widget.look,
                detail: widget.zoom * MediaQuery.devicePixelRatioOf(context),
              ),
            ),
    );
  }
}

/// Coasts ready to be drawn, in the look they were traced for.
class MapInkLand {
  MapInkLand(this.coast, StoryTerrain terrain, this.picture, this.relief)
    : style = terrain.style,
      _traced = terrain.grounds.toSet(),
      land = _outline(coast.coast),
      shelf = _outline(coast.shelf),
      grounds = {
        for (final MapEntry(:key, :value) in coast.grounds.entries)
          key: _outline(value),
      },
      rings = [for (final ring in coast.rings) _outline(ring)];

  final MapCoast coast;
  final MapStyle style;

  /// The painted land of an atlas map.
  final ui.Image? picture;

  /// Light and shadow of a modern map.
  final ui.Image? relief;
  final Path land;

  /// Where the sea is shallow by itself.
  final Path shelf;
  final Map<MapGround, Path> grounds;
  final List<Path> rings;

  /// The grounds that [grounds] was made of.
  final Set<MapMark> _traced;

  List<MapMark> _scattered = const [];
  MapScattering? _scattering;

  void dispose() {
    picture?.dispose();
    relief?.dispose();
  }

  /// What was painted at a point from 0 to 1 over the map.
  MapGround? groundAt(Offset at) {
    final p = Offset(at.dx * _size.width, at.dy * _size.height);
    final wet = !coast.isLand(at);
    for (final MapEntry(:key, :value) in grounds.entries) {
      if (key.wet == wet && value.contains(p)) return key;
    }
    return null;
  }

  /// Worked out again only when something in it, or in its way, changed.
  MapScattering scattering(Iterable<MapMark> marks) {
    final now = [
      for (final m in marks)
        if (m.kind == MapMarkKind.scatter || m.line != null || m.symbol != null)
          m,
    ];
    if (_scattering case final known? when listEquals(now, _scattered)) {
      return known;
    }
    _scattered = now;
    return _scattering = MapScattering.of(now, isLand: coast.isLand);
  }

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

/// The map by itself, with whatever [onTop] adds.
ui.Picture recordMap(
  MapInkLand land,
  List<MapMark> marks,
  MapLook look,
  Size size,
  void Function(Canvas canvas) onTop,
) {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  _MapPainter(land, marks, const [], look, square: true).paint(canvas, size);
  onTop(canvas);
  return recorder.endRecording();
}

class _MapPainter extends CustomPainter {
  _MapPainter(
    this.land,
    this._kept,
    this.begun,
    this.look, {
    this.square = false,
    this.detail = 1,
  }) : marks = [..._kept, ...begun];

  final MapInkLand land;
  final List<MapMark> _kept;
  final List<MapMark> begun;
  final MapLook look;

  /// Without rounded corners, to put it on something else.
  final bool square;

  /// How many pixels one pixel of the canvas becomes.
  final double detail;
  final List<MapMark> marks;

  bool get pirate => land.style == MapStyle.pirate;
  bool get inked => land.style.inked;
  Color get ink => mapLineColor(land.style);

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
      _drawn(canvas, size);
      canvas.restore();
      _frame(canvas);
    } else {
      final all = Offset.zero & _size;
      canvas.clipRRect(
        RRect.fromRectAndRadius(all, Radius.circular(square ? 0 : 10)),
      );
      if (land.picture case final picture?) {
        paintImage(
          canvas: canvas,
          rect: Offset.zero & _size,
          image: picture,
          fit: BoxFit.fill,
          filterQuality: FilterQuality.medium,
        );
        _grounds(canvas, wet: true);
        _grounds(canvas, wet: false);
      } else if (inked) {
        canvas.drawRect(all, Paint()..color = Colors.white);
        _grounds(canvas, wet: true);
        _grounds(canvas, wet: false);
      } else {
        _modernBase(canvas);
      }
      _drawn(canvas, size);
    }
    canvas.restore();
  }

  void _modernBase(Canvas canvas) {
    Color of(MapGround ground) => mapGroundColor(ground, land.style);
    canvas
      ..drawRect(Offset.zero & _size, Paint()..color = of(MapGround.deep))
      ..drawPath(land.shelf, Paint()..color = of(MapGround.shallow));
    _grounds(canvas, wet: true);
    canvas.drawPath(land.land, Paint()..color = of(MapGround.grass));
    _grounds(canvas, wet: false);
    canvas
      ..save()
      ..clipPath(land.land)
      // Half of it falls in the sea, so the beach is as wide as this over 2.
      ..drawPath(land.land, _pen(of(MapGround.sand), 5));
    if (land.relief case final relief? when look.relief) {
      canvas.drawImageRect(
        relief,
        Offset.zero & Size(relief.width * 1.0, relief.height * 1.0),
        Offset.zero & _size,
        Paint()..filterQuality = FilterQuality.medium,
      );
    }
    canvas.restore();
  }

  void _parchment(Canvas canvas) {
    final all = Offset.zero & _size;
    canvas
      ..drawRect(all, Paint()..color = const Color(0xFFE9D2A0))
      ..save()
      ..clipRect(_framed);
    _grounds(canvas, wet: true);
    canvas.drawPath(land.land, Paint()..color = const Color(0xFFF6E7C1));
    _grounds(canvas, wet: false);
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

  void _grounds(Canvas canvas, {required bool wet}) {
    final fresh = [
      for (final m in marks)
        if (m.kind == MapMarkKind.ground &&
            m.ground?.wet == wet &&
            !land._traced.contains(m))
          m,
    ];
    if (fresh.isEmpty && !land.grounds.keys.any((g) => g.wet == wet)) return;
    canvas
      ..save()
      ..clipPath(
        wet
            ? (Path()
                ..fillType = PathFillType.evenOdd
                ..addRect(Offset.zero & _size)
                ..addPath(land.land, Offset.zero))
            : land.land,
      );
    Paint paint(MapGround ground) {
      final paint = Paint()..color = mapGroundColor(ground, land.style);
      // Washes bleed a little on paper.
      if (land.style != MapStyle.modern) {
        paint.maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
      }
      return paint;
    }

    for (final MapEntry(key: ground, value: outline) in land.grounds.entries) {
      if (ground.wet != wet) continue;
      canvas.drawPath(outline, paint(ground));
      if (land.style == MapStyle.modern) {
        // Closes the hairline between two grounds that touch.
        canvas.drawPath(outline, _pen(mapGroundColor(ground, land.style), .8));
      }
      if (ground == MapGround.lake && inked) {
        canvas.drawPath(outline, _pen(ink, 1.3));
      }
    }
    for (final mark in fresh) {
      final points = [for (final p in mark.points) _on(p)];
      final brush = paint(mark.ground!);
      final radius = mark.size * _size.width;
      if (points.length == 1) {
        canvas.drawCircle(points.single, radius, brush);
      } else {
        canvas.drawPath(
          _smooth(points),
          brush
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = radius * 2,
        );
      }
    }
    canvas.restore();
  }

  static Paint _pen(Color color, double width) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = width;

  void _drawn(Canvas canvas, Size size) {
    _rivers(canvas);
    if (inked) {
      for (final (i, ring) in land.rings.indexed) {
        canvas.drawPath(
          ring,
          _pen(ink.withValues(alpha: const [.42, .26, .14][i]), .9),
        );
      }
      canvas.drawPath(land.land, _pen(ink, 2.1));
    }
    if (look.lines) {
      for (final kind in const [MapLine.border, MapLine.road, MapLine.route]) {
        for (final mark in marks) {
          if (mark.line == kind) _line(canvas, mark);
        }
      }
    }
    if (look.grid) _grid(canvas);
    MapSprites.of(
      land.style,
      size.width / _size.width * detail,
    ).draw(canvas, land.scattering(marks).sprites);
    for (final mark in marks) {
      if (mark.symbol case final symbol?) {
        paintSymbol(
          canvas,
          symbol,
          _on(mark.points.first),
          mark.size * _size.width,
          MapInk.of(land.style),
        );
      }
    }
    for (final mark in marks) {
      final pen = mark.pen;
      if (pen == null) continue;
      final color = mapPenColor(pen, land.style);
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
      if (mark.kind == MapMarkKind.text || mark.kind == MapMarkKind.title) {
        _text(canvas, mark);
      }
    }
  }

  void _grid(Canvas canvas) {
    const cell = 80.0;
    final pen = _pen(
      inked ? ink.withValues(alpha: .28) : const Color(0x40FFFFFF),
      .8,
    );
    for (var x = cell; x < _size.width; x += cell) {
      canvas.drawLine(Offset(x, 0), Offset(x, _size.height), pen);
    }
    for (var y = 60.0; y < _size.height; y += cell) {
      canvas.drawLine(Offset(0, y), Offset(_size.width, y), pen);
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
    if (inked) {
      for (final (path, width) in rivers) {
        canvas.drawPath(path, _pen(ink, width + 1.8));
      }
    }
    for (final (path, width) in rivers) {
      canvas.drawPath(
        path,
        _pen(switch (land.style) {
          MapStyle.pirate => const Color(0xFFC9BE93),
          MapStyle.ink => Colors.white,
          _ => mapGroundColor(MapGround.lake, land.style),
        }, width),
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
      case MapLine.road when inked:
        canvas.drawPath(
          _dashed(path, [w * 1.6, w * 1.3]),
          _pen(pirate ? const Color(0xFF6B4623) : ink, math.max(w * .55, 1)),
        );
      case MapLine.road:
        canvas
          ..drawPath(path, _pen(const Color(0xFFC79F54), w + 1.6))
          ..drawPath(path, _pen(const Color(0xFFFFE08A), w));
      case MapLine.route:
        canvas.drawPath(
          _dashed(path, [w * 2.6, w * 2.4]),
          _pen(switch (land.style) {
            MapStyle.pirate => const Color(0xFFA3271C),
            MapStyle.ink => ink,
            _ => const Color(0xFFFFF1C9),
          }, w),
        );
      case MapLine.border:
        canvas.drawPath(
          _dashed(path, [w * 3, w * 1.8, .1, w * 1.8]),
          _pen(
            inked ? ink.withValues(alpha: .85) : const Color(0xFF2C2436),
            math.max(w * .7, 1),
          ),
        );
    }
  }

  void _text(Canvas canvas, MapMark mark) {
    final height = mark.size * _size.width;
    final plate = mark.kind == MapMarkKind.title;
    final halo = mapHalo(land.style);
    final painter = TextPainter(
      text: TextSpan(
        text: mark.what,
        style:
            (inked
                    ? pirateLettering.copyWith(
                        color: ink,
                        fontWeight: FontWeight.w700,
                      )
                    : const TextStyle(
                        color: Color(0xFF2F3A44),
                        fontWeight: FontWeight.w600,
                      ))
                .copyWith(
                  fontSize: height,
                  height: 1.1,
                  letterSpacing: height * (inked ? .02 : .06),
                  shadows: [
                    for (var i = 0; i < 8 && !plate; i++)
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
    if (plate) {
      _plate(
        canvas,
        Rect.fromCenter(
          center: _on(mark.points.first),
          width: painter.width + height * 1.9,
          height: painter.height + height * 1.1,
        ),
        height * .42,
      );
    }
    painter
      ..paint(
        canvas,
        _on(mark.points.first) - Offset(painter.width / 2, painter.height / 2),
      )
      ..dispose();
  }

  /// A name plate with its corners cut out in a curve.
  void _plate(Canvas canvas, Rect box, double corner) {
    Path cut(Rect r, double c) {
      final round = Radius.circular(c);
      return Path()
        ..moveTo(r.left + c, r.top)
        ..lineTo(r.right - c, r.top)
        ..arcToPoint(
          Offset(r.right, r.top + c),
          radius: round,
          clockwise: false,
        )
        ..lineTo(r.right, r.bottom - c)
        ..arcToPoint(
          Offset(r.right - c, r.bottom),
          radius: round,
          clockwise: false,
        )
        ..lineTo(r.left + c, r.bottom)
        ..arcToPoint(
          Offset(r.left, r.bottom - c),
          radius: round,
          clockwise: false,
        )
        ..lineTo(r.left, r.top + c)
        ..arcToPoint(Offset(r.left + c, r.top), radius: round, clockwise: false)
        ..close();
    }

    canvas
      ..drawPath(cut(box, corner), Paint()..color = MapInk.of(land.style).paper)
      ..drawPath(cut(box, corner), _pen(ink, corner * .22))
      ..drawPath(
        cut(box.deflate(corner * .34), corner),
        _pen(ink, corner * .07),
      );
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
      !identical(old.land, land) ||
      !identical(old._kept, _kept) ||
      old.look != look ||
      old.detail != detail ||
      old.begun.isNotEmpty ||
      begun.isNotEmpty;
}
