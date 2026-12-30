import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset;

import 'map_mark.dart';

String encodeOutline(List<Offset> points) => jsonEncode([
  for (final p in points) ...[_short(p.dx), _short(p.dy)],
]);

List<Offset> decodeOutline(String json) {
  try {
    final value = jsonDecode(json);
    return value is List ? _points(value) : const [];
  } on FormatException {
    return const [];
  }
}

double _short(double v) => (v * 10000).round() / 10000;

List<Offset> _points(List<Object?> flat) {
  final numbers = flat.whereType<num>().toList();
  return [
    for (var i = 0; i + 1 < numbers.length; i += 2)
      Offset(numbers[i].toDouble(), numbers[i + 1].toDouble()),
  ];
}

/// One sweep of the land or sea brush, or a coast that was drawn around.
class TerrainStroke {
  const TerrainStroke({
    required this.land,
    required this.radius,
    required this.points,
    this.filled = false,
  });

  /// Raises land when true, digs sea when false.
  final bool land;

  /// As a part of the map's width.
  final double radius;
  final List<Offset> points;

  /// Whether [points] go around the shape instead of along the brush.
  final bool filled;
}

/// The land of a drawn map. Only the recipe is stored: the same seed and
/// strokes give the same map on every device.
class StoryTerrain {
  const StoryTerrain({
    required this.seed,
    this.land = 0.42,
    this.strokes = const [],
    this.marks = const [],
    this.style = MapStyle.atlas,
    this.rugged = false,
    this.span = 4000,
  });

  static const width = 960;
  static const height = 600;
  static const aspectRatio = width / height;

  final int seed;

  /// The part of the map that is land before anything was drawn on it. At 0
  /// the map starts as open sea.
  final double land;
  final List<TerrainStroke> strokes;

  /// What was drawn on top, oldest first.
  final List<MapMark> marks;
  final MapStyle style;

  /// Whether the coasts get bays and headlands of their own.
  final bool rugged;

  /// How many kilometres the map is across, to measure with.
  final double span;

  StoryTerrain copyWith({
    List<TerrainStroke>? strokes,
    List<MapMark>? marks,
    MapStyle? style,
    bool? rugged,
    double? span,
  }) => StoryTerrain(
    seed: seed,
    land: land,
    strokes: strokes ?? this.strokes,
    marks: marks ?? this.marks,
    style: style ?? this.style,
    rugged: rugged ?? this.rugged,
    span: span ?? this.span,
  );

  /// The marks that colour the land and the sea.
  Iterable<MapMark> get grounds => marks.where((m) => m.ground != null);

  /// Whether [other] has the same coasts and grounds, whatever is drawn on
  /// top of them.
  bool sameLand(StoryTerrain other) =>
      seed == other.seed &&
      land == other.land &&
      style == other.style &&
      rugged == other.rugged &&
      identical(strokes, other.strokes) &&
      (identical(marks, other.marks) || _sameGrounds(other));

  bool _sameGrounds(StoryTerrain other) {
    final mine = grounds.toList(), theirs = other.grounds.toList();
    if (mine.length != theirs.length) return false;
    for (var i = 0; i < mine.length; i++) {
      if (!identical(mine[i], theirs[i])) return false;
    }
    return true;
  }

  String encode() => jsonEncode({
    'seed': seed,
    'land': land,
    'style': style.name,
    if (rugged) 'rugged': true,
    if (span != 4000) 'span': span,
    'strokes': [
      for (final s in strokes)
        {
          'land': s.land,
          'r': s.radius,
          if (s.filled) 'fill': true,
          'p': [
            for (final p in s.points) ...[_short(p.dx), _short(p.dy)],
          ],
        },
    ],
    if (marks.isNotEmpty) 'marks': [for (final m in marks) m.toJson()],
  });

  static StoryTerrain decode(String json) {
    try {
      final value = jsonDecode(json);
      if (value is! Map) return const StoryTerrain(seed: 1);
      return StoryTerrain(
        seed: (value['seed'] as num?)?.toInt() ?? 1,
        land: (value['land'] as num?)?.toDouble() ?? 0.42,
        style: MapStyle.values.asNameMap()[value['style']] ?? MapStyle.atlas,
        rugged: value['rugged'] == true,
        span: switch (value['span']) {
          final num span when span > 0 => span.toDouble(),
          _ => 4000,
        },
        marks: [
          if (value['marks'] case final List<Object?> marks)
            for (final m in marks) ?MapMark.fromJson(m),
        ],
        strokes: [
          if (value['strokes'] case final List<Object?> strokes)
            for (final s in strokes)
              if (s case {
                'land': final bool land,
                'r': final num r,
                'p': final List<Object?> p,
              })
                TerrainStroke(
                  land: land,
                  radius: r.toDouble(),
                  points: _points(p),
                  filled: s['fill'] == true,
                ),
        ],
      );
    } on FormatException {
      return const StoryTerrain(seed: 1);
    }
  }

  /// How far every pixel is above (positive) or below the sea.
  Float32List heights() {
    final out = Float32List(width * height);
    final noise = MapNoise(seed);
    for (var y = 0; y < height; y++) {
      final ny = y / height;
      for (var x = 0; x < width; x++) {
        final nx = x / width;
        final edge = math.max((nx - .5).abs(), (ny - .5).abs()) * 2;
        out[y * width + x] =
            noise.fractal(nx * 5.2, ny * 3.25, 6) - math.pow(edge, 4) * .45;
      }
    }
    final sorted = Float32List(out.length ~/ 16);
    for (var i = 0; i < sorted.length; i++) {
      sorted[i] = out[i * 16];
    }
    sorted.sort();
    final at = ((1 - land.clamp(0.0, 1.0)) * (sorted.length - 1)).round();
    // Open sea keeps its relief, but far enough down to stay under water.
    final sea = land <= 0 ? sorted.last + .15 : sorted[at];
    for (var i = 0; i < out.length; i++) {
      out[i] -= sea;
    }
    for (final stroke in strokes) {
      _apply(stroke, out, noise);
    }
    return out;
  }

  static void _apply(TerrainStroke stroke, Float32List out, MapNoise noise) {
    final radius = stroke.filled ? 40.0 : stroke.radius * width;
    if (radius <= 0 || stroke.points.isEmpty) return;
    final box = StrokeDistance.of(
      [for (final p in stroke.points) Offset(p.dx * width, p.dy * height)],
      radius,
      filled: stroke.filled,
      columns: width,
      rows: height,
    );
    for (var y = 0; y < box.height; y++) {
      for (var x = 0; x < box.width; x++) {
        final at = y * box.width + x;
        final square = box.squares[at];
        final double base;
        if (box.inside != null) {
          final part = math.min(math.sqrt(square) / radius, 1.0);
          if (box.inside![at] == 0 && part >= 1) continue;
          base = box.inside![at] == 0 ? -part : part;
        } else {
          if (square > radius * radius) continue;
          base = 1 - math.sqrt(square) / radius;
        }
        final px = box.left + x, py = box.top + y;
        // A ragged edge, so a coast doesn't look like a round brush.
        final rough = noise.fractal(px / 34 + 90, py / 34 + 40, 3) - .5;
        final depth = base + rough * .55;
        if (depth <= 0.08) continue;
        final i = py * width + px;
        final level = math.min(depth, 1.0) * .16;
        out[i] = stroke.land
            ? math.max(out[i], level + rough * .09)
            : math.min(out[i], -level - .01);
      }
    }
  }

  /// The map as RGBA pixels.
  Uint8List paint() {
    final heights = this.heights();
    final wet = MapNoise(seed ^ 0x5bd1e995);
    final out = Uint8List(width * height * 4);
    for (var y = 0; y < height; y++) {
      final pole = ((y / height - .5).abs() * 2);
      for (var x = 0; x < width; x++) {
        final i = y * width + x;
        final h = heights[i];
        final before = heights[y > 0 && x > 0 ? i - width - 1 : i];
        var color = h <= 0
            ? _mix(_sea, -h / .22)
            : _land(
                h,
                wet.fractal(x / 170, y / 170, 4),
                pole + (wet.fractal(x / 60 + 30, y / 60, 2) - .5) * .25,
              );
        final shade = h <= 0 ? 0.0 : ((h - before) * 9).clamp(-.22, .22);
        // A darker line along the coast, like on a printed map.
        if (h > 0 && h < .006) color = _blend(color, 0x6b5b45, .45);
        for (var c = 0; c < 3; c++) {
          final v = (color >> (16 - 8 * c)) & 0xff;
          out[i * 4 + c] = (v * (1 + shade)).round().clamp(0, 255);
        }
        out[i * 4 + 3] = 255;
      }
    }
    return out;
  }

  static const _sea = [0x9cc9d3, 0x78afc4, 0x5a93b2, 0x477c9f];

  static int _land(double h, double wet, double pole) {
    if (h < .012) return 0xe3d3a3;
    final low = pole > .82
        ? 0xe6ebe8
        : pole > .66
        ? _blend(0x9db184, 0xe6ebe8, (pole - .66) / .16)
        : wet < .42 && pole < .5
        ? _blend(0xdcc88c, 0xb7bd78, (wet - .28) / .14)
        : _blend(0xa9bd76, 0x6f9a5c, (wet - .42) / .2);
    if (h < .14) return low;
    if (h < .24) return _blend(low, 0x9c8b72, (h - .14) / .1);
    return _blend(0x9c8b72, 0xf4f4f2, (h - .24) / .08);
  }

  static int _mix(List<int> ramp, double t) {
    final at = t.clamp(0.0, 1.0) * (ramp.length - 1);
    final i = math.min(at.floor(), ramp.length - 2);
    return _blend(ramp[i], ramp[i + 1], at - i);
  }

  static int _blend(int a, int b, double t) {
    final k = t.clamp(0.0, 1.0);
    int channel(int shift) {
      final from = (a >> shift) & 0xff, to = (b >> shift) & 0xff;
      return (from + (to - from) * k).round() << shift;
    }

    return channel(16) | channel(8) | channel(0);
  }
}

/// How far the cells around a stroke are from it.
class StrokeDistance {
  const StrokeDistance._(
    this.left,
    this.top,
    this.width,
    this.height,
    this.squares,
    this.inside,
  );

  final int left;
  final int top;
  final int width;
  final int height;

  /// The squared distance to the line, infinite where it is out of reach.
  final Float32List squares;

  /// 1 for every cell within a filled stroke. Null for a brush stroke.
  final Uint8List? inside;

  /// [points] are in cells of a grid of [columns] by [rows].
  static StrokeDistance of(
    List<Offset> points,
    double reach, {
    required bool filled,
    required int columns,
    required int rows,
  }) {
    if (filled) {
      // A quick hand leaves few points, which would show as corners.
      for (var i = 0; i < 2 && points.length < 200; i++) {
        points = _rounded(points);
      }
    }
    var left = points.first.dx, right = left;
    var top = points.first.dy, bottom = top;
    for (final p in points) {
      left = math.min(left, p.dx);
      right = math.max(right, p.dx);
      top = math.min(top, p.dy);
      bottom = math.max(bottom, p.dy);
    }
    final x0 = (left - reach).floor().clamp(0, columns - 1);
    final x1 = (right + reach).ceil().clamp(0, columns - 1);
    final y0 = (top - reach).floor().clamp(0, rows - 1);
    final y1 = (bottom + reach).ceil().clamp(0, rows - 1);
    // The nearest distance to the stroke, kept per cell of its box so
    // sweeping over the same spot twice doesn't pile up.
    final w = x1 - x0 + 1, h = y1 - y0 + 1;
    final near = Float32List(w * h)..fillRange(0, w * h, double.infinity);
    for (var i = 0; i < points.length; i++) {
      final a = i > 0
          ? points[i - 1]
          : filled
          ? points.last
          : points.first;
      final b = points[i];
      final d = b - a;
      final length = d.distanceSquared;
      final sx0 = (math.min(a.dx, b.dx) - reach).floor().clamp(x0, x1);
      final sx1 = (math.max(a.dx, b.dx) + reach).ceil().clamp(x0, x1);
      final sy0 = (math.min(a.dy, b.dy) - reach).floor().clamp(y0, y1);
      final sy1 = (math.max(a.dy, b.dy) + reach).ceil().clamp(y0, y1);
      for (var y = sy0; y <= sy1; y++) {
        for (var x = sx0; x <= sx1; x++) {
          final px = x - a.dx, py = y - a.dy;
          final t = length == 0
              ? 0.0
              : ((px * d.dx + py * d.dy) / length).clamp(0.0, 1.0);
          final ex = px - d.dx * t, ey = py - d.dy * t;
          final square = ex * ex + ey * ey;
          final at = (y - y0) * w + x - x0;
          if (square < near[at]) near[at] = square;
        }
      }
    }
    return StrokeDistance._(
      x0,
      y0,
      w,
      h,
      near,
      filled ? _fill(points, x0, y0, w, h) : null,
    );
  }

  static List<Offset> _rounded(List<Offset> points) => [
    for (final (i, p) in points.indexed) ...[
      Offset.lerp(p, points[(i + 1) % points.length], .25)!,
      Offset.lerp(p, points[(i + 1) % points.length], .75)!,
    ],
  ];

  /// Counts windings, so a line that crosses itself leaves no holes.
  static Uint8List _fill(List<Offset> points, int x0, int y0, int w, int h) {
    final out = Uint8List(w * h);
    final turns = Int32List(w + 1);
    for (var y = 0; y < h; y++) {
      turns.fillRange(0, w + 1, 0);
      final line = (y + y0).toDouble();
      for (var i = 0; i < points.length; i++) {
        final a = points[i == 0 ? points.length - 1 : i - 1], b = points[i];
        if ((a.dy <= line) == (b.dy <= line)) continue;
        final x = a.dx + (line - a.dy) / (b.dy - a.dy) * (b.dx - a.dx);
        turns[(x.ceil() - x0).clamp(0, w)] += a.dy <= line ? 1 : -1;
      }
      var winding = 0;
      for (var x = 0; x < w; x++) {
        winding += turns[x];
        if (winding != 0) out[y * w + x] = 1;
      }
    }
    return out;
  }
}

/// Smooth value noise between 0 and 1.
class MapNoise {
  MapNoise(int seed) {
    final random = math.Random(seed);
    for (var i = 0; i < 256; i++) {
      _values[i] = random.nextDouble();
      _order[i] = i;
    }
    for (var i = 255; i > 0; i--) {
      final j = random.nextInt(i + 1);
      final held = _order[i];
      _order[i] = _order[j];
      _order[j] = held;
    }
  }

  final _values = Float64List(256);
  final _order = Uint8List(256);

  double _at(int x, int y) => _values[_order[(_order[x & 255] + y) & 255]];

  double _value(double x, double y) {
    final x0 = x.floor(), y0 = y.floor();
    final fx = x - x0, fy = y - y0;
    final u = fx * fx * (3 - 2 * fx), v = fy * fy * (3 - 2 * fy);
    final top = _at(x0, y0) + (_at(x0 + 1, y0) - _at(x0, y0)) * u;
    final low = _at(x0, y0 + 1) + (_at(x0 + 1, y0 + 1) - _at(x0, y0 + 1)) * u;
    return top + (low - top) * v;
  }

  double fractal(double x, double y, int octaves) {
    var sum = 0.0, size = .5, total = 0.0;
    for (var i = 0; i < octaves; i++) {
      sum += _value(x, y) * size;
      total += size;
      size *= .5;
      x = x * 2.03 + 17.1;
      y = y * 2.03 + 9.7;
    }
    return sum / total;
  }
}
