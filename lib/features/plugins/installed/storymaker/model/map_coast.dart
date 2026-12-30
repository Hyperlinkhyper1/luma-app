import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset;

import 'map_mark.dart';
import 'story_terrain.dart';

/// The coasts of a map as closed lines, so they stay sharp however far the
/// map is zoomed in. Positions are in [StoryTerrain.width] by
/// [StoryTerrain.height], as x, y, x, y.
class MapCoast {
  const MapCoast(
    this.coast,
    this.rings, {
    this.shelf = const [],
    this.grounds = const {},
    this.level,
    this.relief,
  });

  final List<Float32List> coast;

  /// Lines in the sea around the coast, [ringDistances] away from it.
  final List<List<Float32List>> rings;

  /// Where the sea around the land is shallow.
  final List<Float32List> shelf;

  /// The outlines of every kind of ground, wherever it was painted last.
  final Map<MapGround, List<Float32List>> grounds;

  /// About how far every cell is from the coast, positive on land.
  final Float32List? level;

  /// Light and shadow of the land, as RGBA pixels of [reliefWidth] by
  /// [reliefHeight].
  final Uint8List? relief;

  static const ringDistances = [6.0, 13.0, 22.0];

  static const _step = 2;
  // One cell of sea around the map closes land that runs off its edge.
  static const _columns = StoryTerrain.width ~/ _step + 3;
  static const _rows = StoryTerrain.height ~/ _step + 3;
  static const _far = 60.0;
  static const _margin = 18.0;

  static const reliefWidth = StoryTerrain.width ~/ _step;
  static const reliefHeight = StoryTerrain.height ~/ _step;

  static MapCoast trace(StoryTerrain terrain) {
    final modern = terrain.style == MapStyle.modern;
    final marks = terrain.grounds.toList();
    final rugged = terrain.rugged || modern || marks.isNotEmpty;
    final wobble = rugged ? _wobble(terrain.seed) : null;
    final level = _levels(terrain, terrain.rugged ? wobble : null);
    final away = _away(level);
    // How far every cell is into the mountains, snow on top included.
    final high = Float32List(level.length)..fillRange(0, level.length, -_far);
    final fields = marks.isEmpty
        ? const <MapGround, Float32List>{}
        : _grounds(marks, level, wobble!, high);
    return MapCoast(
      _contour(level),
      [
        for (final distance in ringDistances)
          _contour(_around(away, (_) => distance)),
      ],
      shelf: modern
          ? _contour(_around(away, (i) => 34 + wobble![i] * 26))
          : const [],
      grounds: {
        for (final MapEntry(:key, :value) in fields.entries)
          key: _contour(_closed(value)),
      },
      level: level,
      relief: modern ? _relief(level, fields, high, terrain.seed) : null,
    );
  }

  /// Whether there is land at a point from 0 to 1 over the map.
  bool isLand(Offset at) => (level?[_cell(at)] ?? 0) > 0;

  static int _cell(Offset at) {
    final x = (at.dx * StoryTerrain.width / _step).round() + 1;
    final y = (at.dy * StoryTerrain.height / _step).round() + 1;
    return y.clamp(0, _rows - 1) * _columns + x.clamp(0, _columns - 1);
  }

  /// From -1 to 1, what makes a line drawn by hand uneven.
  static Float32List _wobble(int seed) {
    final noise = MapNoise(seed ^ 0x2f6e2b1);
    final out = Float32List(_columns * _rows);
    for (var y = 0; y < _rows; y++) {
      for (var x = 0; x < _columns; x++) {
        out[y * _columns + x] = ((noise.fractal(x / 13, y / 13, 4) - .5) * 3)
            .clamp(-1.0, 1.0);
      }
    }
    return out;
  }

  static StrokeDistance _reach(
    List<Offset> points,
    double radius, {
    bool filled = false,
  }) => StrokeDistance.of(
    [
      for (final p in points)
        Offset(
          p.dx * StoryTerrain.width / _step + 1,
          p.dy * StoryTerrain.height / _step + 1,
        ),
    ],
    radius / _step,
    filled: filled,
    columns: _columns,
    rows: _rows,
  );

  static Float32List _levels(StoryTerrain terrain, Float32List? wobble) {
    final out = Float32List(_columns * _rows)
      ..fillRange(0, _columns * _rows, -_far);
    if (terrain.land > 0) {
      final heights = terrain.copyWith(strokes: const []).heights();
      for (var y = 1; y < _rows - 1; y++) {
        for (var x = 1; x < _columns - 1; x++) {
          final px = math.min((x - 1) * _step, StoryTerrain.width - 1);
          final py = math.min((y - 1) * _step, StoryTerrain.height - 1);
          out[y * _columns + x] = (heights[py * StoryTerrain.width + px] * 300)
              .clamp(-_far, _far);
        }
      }
    }
    final margin = wobble == null ? 6.0 : _margin;
    for (final stroke in terrain.strokes) {
      final radius = stroke.filled ? 0.0 : stroke.radius * StoryTerrain.width;
      if (stroke.points.isEmpty) continue;
      // A small lake or islet would be gone with the bays of a continent.
      final rough = stroke.filled ? 9.0 : math.min(9.0, radius * .45);
      final box = _reach(stroke.points, radius + margin, filled: stroke.filled);
      for (var y = 0; y < box.height; y++) {
        for (var x = 0; x < box.width; x++) {
          final at = y * box.width + x;
          final away = math.sqrt(box.squares[at]) * _step;
          final i = (y + box.top) * _columns + x + box.left;
          final within =
              (box.inside?[at] == 1 ? math.min(away, _far) : radius - away) +
              (wobble == null ? 0 : wobble[i] * rough);
          if (within < -margin) continue;
          out[i] = stroke.land
              ? math.max(out[i], within)
              : math.min(out[i], -within);
        }
      }
    }
    return _closed(out);
  }

  /// Without anything on the outermost cells, so every outline closes.
  static Float32List _closed(Float32List out) {
    for (var x = 0; x < _columns; x++) {
      out[x] = out[(_rows - 1) * _columns + x] = -_far;
    }
    for (var y = 0; y < _rows; y++) {
      out[y * _columns] = out[y * _columns + _columns - 1] = -_far;
    }
    return out;
  }

  /// How far every cell is within each kind of ground. Later ones take the
  /// place of what was there.
  static Map<MapGround, Float32List> _grounds(
    List<MapMark> marks,
    Float32List level,
    Float32List wobble,
    Float32List high,
  ) {
    final fields = <MapGround, Float32List>{};
    void put(MapGround ground, int i, double within) {
      if (ground == MapGround.rock || ground == MapGround.snow) {
        high[i] = math.max(high[i], within);
      } else if (!ground.wet) {
        high[i] = math.min(high[i], -within);
      }
      for (final MapEntry(:key, :value) in fields.entries) {
        if (key == ground) {
          value[i] = math.max(value[i], within);
        } else if (key.wet == ground.wet) {
          value[i] = math.min(value[i], -within);
        }
      }
    }

    for (final mark in marks) {
      final ground = mark.ground!;
      if (mark.points.isEmpty) continue;
      final field = fields.putIfAbsent(
        ground,
        () =>
            Float32List(_columns * _rows)
              ..fillRange(0, _columns * _rows, -_far),
      );
      if (mark.kind == MapMarkKind.fill) {
        _pour(ground, _cell(mark.points.first), fields, field, level, put);
        continue;
      }
      final radius = mark.size * StoryTerrain.width;
      final rough = math.min(13.0, radius * .5);
      final box = _reach(mark.points, radius + _margin);
      for (var y = 0; y < box.height; y++) {
        for (var x = 0; x < box.width; x++) {
          final i = (y + box.top) * _columns + x + box.left;
          final away = math.sqrt(box.squares[y * box.width + x]) * _step;
          final within = radius - away + wobble[i] * rough;
          if (within >= -_margin) put(ground, i, within);
        }
      }
    }
    return fields;
  }

  /// Fills what hangs together with [start]: the same ground on the same
  /// side of the coast.
  static void _pour(
    MapGround ground,
    int start,
    Map<MapGround, Float32List> fields,
    Float32List own,
    Float32List level,
    void Function(MapGround, int, double) put,
  ) {
    bool dry(int i) => level[i] > 0;
    if (dry(start) == ground.wet || own[start] > 0) return;
    final others = [
      for (final MapEntry(:key, :value) in fields.entries)
        if (key.wet == ground.wet) value,
    ];
    final under = others.where((f) => f[start] > 0).firstOrNull;
    final depth = Float32List(level.length);
    for (var i = 0; i < depth.length; i++) {
      if (under != null) {
        depth[i] = under[i];
      } else {
        var most = -_far;
        for (final f in others) {
          most = math.max(most, f[i]);
        }
        depth[i] = -most;
      }
    }
    final seen = Uint8List(level.length);
    var edge = [start];
    seen[start] = 1;
    final cells = [start];
    while (edge.isNotEmpty) {
      final next = <int>[];
      for (final i in edge) {
        final x = i % _columns, y = i ~/ _columns;
        for (final (nx, ny) in [
          (x - 1, y),
          (x + 1, y),
          (x, y - 1),
          (x, y + 1),
        ]) {
          if (nx < 0 || ny < 0 || nx >= _columns || ny >= _rows) continue;
          final n = ny * _columns + nx;
          if (seen[n] != 0 || dry(n) == ground.wet || depth[n] <= 0) continue;
          seen[n] = 1;
          next.add(n);
          cells.add(n);
        }
      }
      edge = next;
    }
    // A little further, so the colour runs on under the line of the coast.
    final reach = Uint8List(level.length);
    for (final i in cells) {
      final x = i % _columns, y = i ~/ _columns;
      for (
        var ny = math.max(y - 2, 0);
        ny <= math.min(y + 2, _rows - 1);
        ny++
      ) {
        for (
          var nx = math.max(x - 2, 0);
          nx <= math.min(x + 2, _columns - 1);
          nx++
        ) {
          reach[ny * _columns + nx] = 1;
        }
      }
    }
    for (var i = 0; i < reach.length; i++) {
      if (reach[i] == 1) put(ground, i, depth[i]);
    }
  }

  static Uint8List _relief(
    Float32List level,
    Map<MapGround, Float32List> fields,
    Float32List mountains,
    int seed,
  ) {
    final noise = MapNoise(seed ^ 0x51ab3);
    double part(double within, double over) =>
        (within / over).clamp(0.0, 1.0).toDouble();
    final height = Float32List(level.length);
    for (var y = 0; y < _rows; y++) {
      for (var x = 0; x < _columns; x++) {
        final i = y * _columns + x;
        if (level[i] <= 0) continue;
        var high = part(level[i], 16) * 1.2;
        final swell = noise.fractal(x / 26 + 8, y / 26 + 3, 4);
        high += part(level[i], 30) * swell * 5;
        if (mountains[i] > 0) {
          final ridge =
              1 - (noise.fractal(x / 17 + 60, y / 17 + 20, 4) - .5).abs() * 4;
          high += part(mountains[i], 26) * (6 + ridge * 11);
        }
        for (final MapEntry(:key, :value) in fields.entries) {
          final here = value[i];
          if (here <= 0) continue;
          switch (key) {
            case MapGround.desert || MapGround.sand:
              high +=
                  part(here, 12) *
                  math.sin((x + y * .7) / 3 + swell * 16) *
                  .35;
            case MapGround.forest || MapGround.jungle:
              high += part(here, 6) * noise.fractal(x / 2.2, y / 2.2, 1) * 1.3;
            case MapGround.lake:
              high -= part(here, 4) * 2;
            default:
              break;
          }
        }
        height[i] = high;
      }
    }
    final out = Uint8List(reliefWidth * reliefHeight * 4);
    for (var y = 0; y < reliefHeight; y++) {
      for (var x = 0; x < reliefWidth; x++) {
        final i = (y + 1) * _columns + x + 1;
        if (level[i] <= 0) continue;
        final slope =
            (height[i + 1] - height[i - 1]) +
            (height[i + _columns] - height[i - _columns]);
        final light = (slope * .055).clamp(-.42, .42);
        final at = (y * reliefWidth + x) * 4;
        final alpha = (light.abs() * 255).round();
        if (light > 0) {
          out.fillRange(at, at + 3, alpha);
          out[at + 3] = alpha;
        } else {
          out[at + 3] = alpha;
        }
      }
    }
    return out;
  }

  /// About how far every cell of the sea is from land, 0 on land.
  static Float32List _away(Float32List level) {
    final away = Float32List(level.length);
    for (var i = 0; i < level.length; i++) {
      away[i] = level[i] >= 0
          ? 0
          : level[i] > -3
          ? -level[i]
          : 1e6;
    }
    const straight = _step * 1.0, slant = _step * 1.41421356;
    void pull(int i, int from, double cost) {
      final d = away[from] + cost;
      if (d < away[i]) away[i] = d;
    }

    for (var y = 1; y < _rows; y++) {
      for (var x = 1; x < _columns - 1; x++) {
        final i = y * _columns + x;
        pull(i, i - 1, straight);
        pull(i, i - _columns, straight);
        pull(i, i - _columns - 1, slant);
        pull(i, i - _columns + 1, slant);
      }
    }
    for (var y = _rows - 2; y >= 0; y--) {
      for (var x = _columns - 2; x >= 1; x--) {
        final i = y * _columns + x;
        pull(i, i + 1, straight);
        pull(i, i + _columns, straight);
        pull(i, i + _columns + 1, slant);
        pull(i, i + _columns - 1, slant);
      }
    }
    return away;
  }

  static Float32List _around(Float32List away, double Function(int) reach) {
    final field = Float32List(away.length);
    for (var i = 0; i < field.length; i++) {
      field[i] = reach(i) - math.min(away[i], 1000);
    }
    return _closed(field);
  }

  /// Marching squares. Every edge between land and sea has one line leaving
  /// it, with the land always on the same side, so following them closes.
  static List<Float32List> _contour(Float32List level) {
    // An edge is named after its first corner: even to the right, odd down.
    final next = Int32List(_columns * _rows * 2)
      ..fillRange(0, _columns * _rows * 2, -1);
    for (var y = 0; y < _rows - 1; y++) {
      for (var x = 0; x < _columns - 1; x++) {
        final i = y * _columns + x;
        final a = level[i] > 0, b = level[i + 1] > 0;
        final d = level[i + _columns] > 0, c = level[i + _columns + 1] > 0;
        if (a == b && b == c && c == d) continue;
        final top = i * 2, left = i * 2 + 1;
        final right = (i + 1) * 2 + 1, bottom = (i + _columns) * 2;
        // Clockwise round the cell: from where land ends to where it began.
        final sides = [
          (a, b, top),
          (b, c, right),
          (c, d, bottom),
          (d, a, left),
        ];
        for (var s = 0; s < 4; s++) {
          final (from, to, edge) = sides[s];
          if (!from || to) continue;
          for (var back = 1; back < 4; back++) {
            final (f, t, start) = sides[(s + 4 - back) % 4];
            if (!f && t) {
              next[edge] = start;
              break;
            }
          }
        }
      }
    }
    final out = <Float32List>[];
    for (var start = 0; start < next.length; start++) {
      if (next[start] < 0) continue;
      final line = <double>[];
      var edge = start;
      while (edge >= 0 && next[edge] >= 0) {
        final i = edge >> 1, down = edge.isOdd;
        final from = level[i], to = level[down ? i + _columns : i + 1];
        final part = from / (from - to);
        line
          ..add((i % _columns - 1.0 + (down ? 0.0 : part)) * _step)
          ..add((i ~/ _columns - 1.0 + (down ? part : 0.0)) * _step);
        final then = next[edge];
        next[edge] = -1;
        edge = then;
      }
      if (line.length >= 6) out.add(Float32List.fromList(line));
    }
    return out;
  }
}
