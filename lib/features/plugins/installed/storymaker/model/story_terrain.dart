import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset;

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

/// One sweep of the land or sea brush.
class TerrainStroke {
  const TerrainStroke({
    required this.land,
    required this.radius,
    required this.points,
  });

  /// Raises land when true, digs sea when false.
  final bool land;

  /// As a part of the map's width.
  final double radius;
  final List<Offset> points;
}

/// The land of a drawn map. Only the recipe is stored: the same seed and
/// strokes give the same map on every device.
class StoryTerrain {
  const StoryTerrain({
    required this.seed,
    this.land = 0.42,
    this.strokes = const [],
  });

  static const width = 960;
  static const height = 600;
  static const aspectRatio = width / height;

  final int seed;

  /// The part of the map that is land before anything was drawn on it. At 0
  /// the map starts as open sea.
  final double land;
  final List<TerrainStroke> strokes;

  StoryTerrain withStrokes(List<TerrainStroke> strokes) =>
      StoryTerrain(seed: seed, land: land, strokes: strokes);

  String encode() => jsonEncode({
    'seed': seed,
    'land': land,
    'strokes': [
      for (final s in strokes)
        {
          'land': s.land,
          'r': s.radius,
          'p': [
            for (final p in s.points) ...[_short(p.dx), _short(p.dy)],
          ],
        },
    ],
  });

  static StoryTerrain decode(String json) {
    try {
      final value = jsonDecode(json);
      if (value is! Map) return const StoryTerrain(seed: 1);
      return StoryTerrain(
        seed: (value['seed'] as num?)?.toInt() ?? 1,
        land: (value['land'] as num?)?.toDouble() ?? 0.42,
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
    final noise = _Noise(seed);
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

  static void _apply(TerrainStroke stroke, Float32List out, _Noise noise) {
    final radius = stroke.radius * width;
    if (radius <= 0 || stroke.points.isEmpty) return;
    final points = [
      for (final p in stroke.points) Offset(p.dx * width, p.dy * height),
    ];
    var left = points.first.dx, right = left;
    var top = points.first.dy, bottom = top;
    for (final p in points) {
      left = math.min(left, p.dx);
      right = math.max(right, p.dx);
      top = math.min(top, p.dy);
      bottom = math.max(bottom, p.dy);
    }
    final x0 = (left - radius).floor().clamp(0, width - 1);
    final x1 = (right + radius).ceil().clamp(0, width - 1);
    final y0 = (top - radius).floor().clamp(0, height - 1);
    final y1 = (bottom + radius).ceil().clamp(0, height - 1);
    // The nearest distance to the stroke, kept per pixel of its box so
    // sweeping over the same spot twice doesn't pile up.
    final w = x1 - x0 + 1;
    final near = Float32List(w * (y1 - y0 + 1))
      ..fillRange(0, w * (y1 - y0 + 1), double.infinity);
    for (var i = 0; i < points.length; i++) {
      final a = points[i == 0 ? 0 : i - 1];
      final b = points[i];
      final d = b - a;
      final length = d.distanceSquared;
      final sx0 = (math.min(a.dx, b.dx) - radius).floor().clamp(x0, x1);
      final sx1 = (math.max(a.dx, b.dx) + radius).ceil().clamp(x0, x1);
      final sy0 = (math.min(a.dy, b.dy) - radius).floor().clamp(y0, y1);
      final sy1 = (math.max(a.dy, b.dy) + radius).ceil().clamp(y0, y1);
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
    for (var y = y0; y <= y1; y++) {
      for (var x = x0; x <= x1; x++) {
        final square = near[(y - y0) * w + x - x0];
        if (square > radius * radius) continue;
        // A ragged edge, so a coast doesn't look like a round brush.
        final rough = noise.fractal(x / 34 + 90, y / 34 + 40, 3) - .5;
        final depth = 1 - math.sqrt(square) / radius + rough * .55;
        if (depth <= 0.08) continue;
        final i = y * width + x;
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
    final wet = _Noise(seed ^ 0x5bd1e995);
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

/// Smooth value noise between 0 and 1.
class _Noise {
  _Noise(int seed) {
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
