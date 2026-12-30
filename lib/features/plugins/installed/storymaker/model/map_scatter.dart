import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset;

import 'map_mark.dart';
import 'story_terrain.dart';

/// One small tree, mountain or wave. Sizes and positions are in
/// [StoryTerrain.width] by [StoryTerrain.height].
class MapSprite {
  const MapSprite(this.kind, this.foot, this.size, this.variant);

  final MapScatter kind;

  /// Where it stands on the map.
  final Offset foot;

  /// The side of the square it is drawn in.
  final double size;
  final int variant;
}

/// Works out where everything stands that was scattered on a map. The places
/// follow from the strokes alone, so they are the same on every device and
/// stay where they are while a stroke grows.
class MapScattering {
  MapScattering._(this.sprites);

  /// From the top of the map to the bottom, so the nearest are drawn last.
  final List<MapSprite> sprites;

  static const variants = 6;

  static final _known = Expando<Map<(MapScatter, int, int, int), MapSprite>>();

  /// How large [kind] usually is.
  static double sizeOf(MapScatter kind) => _shape(kind).$1.toDouble();

  /// The side of one drawing, and how far apart they stand as a part of it.
  static (double, double, double) _shape(MapScatter kind) => switch (kind) {
    MapScatter.mountains => (62, .5, .34),
    MapScatter.hills => (36, .8, .5),
    MapScatter.forest => (25, .46, .3),
    MapScatter.pines => (26, .44, .34),
    MapScatter.palms => (28, .62, .5),
    MapScatter.marsh => (22, 1.15, .85),
    MapScatter.dunes => (32, 1.1, .62),
    MapScatter.waves => (32, 1.9, 1.2),
    MapScatter.clear => (0, 1, 1),
  };

  static MapScattering of(
    List<MapMark> marks, {
    required bool Function(Offset at) isLand,
  }) {
    final standing = <(MapScatter, int, int, int), MapSprite>{};
    for (final mark in marks) {
      final kind = mark.scatter;
      if (kind == null) continue;
      if (kind == MapScatter.clear) {
        final reach = mark.size * StoryTerrain.width;
        final line = _line(mark);
        standing.removeWhere((_, s) => _distance(line, s.foot) < reach);
      } else {
        standing.addAll(_known[mark] ??= _place(mark, kind));
      }
    }
    if (standing.isEmpty) return MapScattering._(const []);
    final open = _Clearing(marks);
    final sprites = [
      for (final s in standing.values)
        if (_fits(s, isLand) && !open.covers(s)) s,
    ]..sort((a, b) => a.foot.dy.compareTo(b.foot.dy));
    return MapScattering._(sprites);
  }

  /// Trees stand on land. Waves are wide, so all of one has to be at sea.
  static bool _fits(MapSprite s, bool Function(Offset at) isLand) {
    bool land(double right, double up) => isLand(
      Offset(
        (s.foot.dx + right * s.size) / StoryTerrain.width,
        (s.foot.dy - up * s.size) / StoryTerrain.height,
      ),
    );
    if (s.kind != MapScatter.waves) return land(0, 0);
    return !land(-.4, .1) && !land(0, .1) && !land(.4, .1) && !land(0, .3);
  }

  static List<Offset> _line(MapMark mark) => [
    for (final p in mark.points)
      Offset(p.dx * StoryTerrain.width, p.dy * StoryTerrain.height),
  ];

  static Map<(MapScatter, int, int, int), MapSprite> _place(
    MapMark mark,
    MapScatter kind,
  ) {
    final (base, across, down) = _shape(kind);
    final size = base * mark.scale;
    final w = size * across, h = size * down;
    // A thin stroke still leaves a row of trees.
    final reach = math.max(mark.size * StoryTerrain.width, w * .62);
    final near = <(int, int), double>{};
    final line = _line(mark);
    for (var i = 0; i < line.length; i++) {
      final a = line[i == 0 ? 0 : i - 1], b = line[i];
      final x0 = ((math.min(a.dx, b.dx) - reach) / w).floor() - 1;
      final x1 = ((math.max(a.dx, b.dx) + reach) / w).ceil() + 1;
      final y0 = ((math.min(a.dy, b.dy) - reach) / h).floor() - 1;
      final y1 = ((math.max(a.dy, b.dy) + reach) / h).ceil() + 1;
      for (var y = y0; y <= y1; y++) {
        for (var x = x0; x <= x1; x++) {
          final away = _toSegment(_spot(kind, x, y, w, h), a, b);
          if (away > reach) continue;
          final known = near[(x, y)];
          if (known == null || away < known) near[(x, y)] = away;
        }
      }
    }
    final grow = (mark.scale * 100).round();
    final rises = kind == MapScatter.mountains || kind == MapScatter.hills;
    return {
      for (final MapEntry(key: (x, y), value: away) in near.entries)
        (kind, grow, x, y): MapSprite(
          kind,
          _spot(kind, x, y, w, h),
          size *
              (.82 + _chance(kind, x, y, 3) * .36) *
              // A range is highest in the middle.
              (rises ? 1.12 - .5 * away / reach : 1),
          (_chance(kind, x, y, 4) * variants).floor().clamp(0, variants - 1),
        ),
    };
  }

  static Offset _spot(MapScatter kind, int x, int y, double w, double h) =>
      Offset(
        (x + (y.isOdd ? .5 : 0) + (_chance(kind, x, y, 1) - .5) * .7) * w,
        (y + (_chance(kind, x, y, 2) - .5) * .7) * h,
      );

  /// Always the same number from 0 to 1 for the same place.
  static double _chance(MapScatter kind, int x, int y, int salt) {
    var n =
        (x * 73856093) ^ (y * 19349663) ^ ((kind.index * 8 + salt) * 83492791);
    n = (n ^ (n >> 13)) & 0x3fffffff;
    n = (n * 1274126177) & 0x3fffffff;
    n = (n ^ (n >> 11)) & 0xffff;
    return n / 0x10000;
  }

  static double _distance(List<Offset> line, Offset at) {
    var least = double.infinity;
    for (var i = 0; i < line.length; i++) {
      least = math.min(
        least,
        _toSegment(at, line[i == 0 ? 0 : i - 1], line[i]),
      );
    }
    return least;
  }

  static double _toSegment(Offset p, Offset a, Offset b) {
    final d = b - a, q = p - a;
    final t = d.distanceSquared == 0
        ? 0.0
        : ((q.dx * d.dx + q.dy * d.dy) / d.distanceSquared).clamp(0.0, 1.0);
    return (q - d * t).distance;
  }
}

/// Where rivers, roads and towns are, so no tree stands in them.
class _Clearing {
  _Clearing(List<MapMark> marks) {
    for (final mark in marks) {
      final double reach;
      if (mark.line != null) {
        reach = mark.size * StoryTerrain.width / 2 + 3;
      } else if (mark.symbol != null) {
        reach = mark.size * StoryTerrain.width * .42;
      } else {
        continue;
      }
      final line = MapScattering._line(mark);
      for (var i = 0; i < line.length; i++) {
        final a = line[i == 0 ? 0 : i - 1], b = line[i];
        final steps = ((b - a).distance / _cell).ceil();
        for (var s = i == 0 ? 0 : 1; s <= math.max(steps, 1); s++) {
          _open(Offset.lerp(a, b, s / math.max(steps, 1))!, reach);
        }
      }
    }
  }

  static const _cell = 3;
  static const _columns = StoryTerrain.width ~/ _cell;
  static const _rows = StoryTerrain.height ~/ _cell;
  final _cells = Uint8List(_columns * _rows);

  void _open(Offset at, double reach) {
    final r = (reach / _cell).ceil();
    final cx = at.dx ~/ _cell, cy = at.dy ~/ _cell;
    for (var y = math.max(cy - r, 0); y <= math.min(cy + r, _rows - 1); y++) {
      for (
        var x = math.max(cx - r, 0);
        x <= math.min(cx + r, _columns - 1);
        x++
      ) {
        final dx = (x + .5) * _cell - at.dx, dy = (y + .5) * _cell - at.dy;
        if (dx * dx + dy * dy <= reach * reach) _cells[y * _columns + x] = 1;
      }
    }
  }

  bool covers(MapSprite sprite) {
    // The foot and the middle, since a tree also hides what is behind it.
    for (final up in const [0.0, .3]) {
      final x = sprite.foot.dx ~/ _cell;
      final y = (sprite.foot.dy - sprite.size * up) ~/ _cell;
      if (x < 0 || y < 0 || x >= _columns || y >= _rows) continue;
      if (_cells[y * _columns + x] == 1) return true;
    }
    return false;
  }
}
