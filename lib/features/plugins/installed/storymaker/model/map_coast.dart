import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset;

import 'story_terrain.dart';

/// The coasts of a map as closed lines, so they stay sharp however far the
/// map is zoomed in. Positions are in [StoryTerrain.width] by
/// [StoryTerrain.height], as x, y, x, y.
class MapCoast {
  const MapCoast(this.coast, this.rings);

  final List<Float32List> coast;

  /// Lines in the sea around the coast, [ringDistances] away from it.
  final List<List<Float32List>> rings;

  static const ringDistances = [6.0, 13.0, 22.0];

  static const _step = 2;
  // One cell of sea around the map closes land that runs off its edge.
  static const _columns = StoryTerrain.width ~/ _step + 3;
  static const _rows = StoryTerrain.height ~/ _step + 3;
  static const _far = 60.0;

  static MapCoast trace(StoryTerrain terrain) {
    final level = _levels(terrain);
    return MapCoast(_contour(level), _rings(level));
  }

  /// About how many pixels every cell is from the coast, positive on land.
  static Float32List _levels(StoryTerrain terrain) {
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
    const margin = 6.0;
    for (final stroke in terrain.strokes) {
      final radius = stroke.filled ? 0.0 : stroke.radius * StoryTerrain.width;
      if (stroke.points.isEmpty) continue;
      final box = StrokeDistance.of(
        [
          for (final p in stroke.points)
            Offset(
              p.dx * StoryTerrain.width / _step + 1,
              p.dy * StoryTerrain.height / _step + 1,
            ),
        ],
        (radius + margin) / _step,
        filled: stroke.filled,
        columns: _columns,
        rows: _rows,
      );
      for (var y = 0; y < box.height; y++) {
        for (var x = 0; x < box.width; x++) {
          final at = y * box.width + x;
          final away = math.sqrt(box.squares[at]) * _step;
          final within = box.inside?[at] == 1
              ? math.min(away, _far)
              : radius - away;
          if (within < -margin) continue;
          final i = (y + box.top) * _columns + x + box.left;
          out[i] = stroke.land
              ? math.max(out[i], within)
              : math.min(out[i], -within);
        }
      }
    }
    for (var x = 0; x < _columns; x++) {
      out[x] = out[(_rows - 1) * _columns + x] = -_far;
    }
    for (var y = 0; y < _rows; y++) {
      out[y * _columns] = out[y * _columns + _columns - 1] = -_far;
    }
    return out;
  }

  static List<List<Float32List>> _rings(Float32List level) {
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
    return [
      for (final distance in ringDistances)
        () {
          final field = Float32List(level.length);
          for (var y = 0; y < _rows; y++) {
            for (var x = 0; x < _columns; x++) {
              final i = y * _columns + x;
              final edge =
                  x == 0 || y == 0 || x == _columns - 1 || y == _rows - 1;
              field[i] = edge ? -_far : distance - math.min(away[i], 1000);
            }
          }
          return _contour(field);
        }(),
    ];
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
