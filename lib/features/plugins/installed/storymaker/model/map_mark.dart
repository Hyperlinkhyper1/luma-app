import 'dart:math' as math;
import 'dart:ui' show Offset;

/// How a drawn map looks. The names are stored, like those of everything
/// below, so never rename one.
enum MapStyle { atlas, modern, pirate }

/// The colours of the pen. Every style has its own shade of them.
enum MapPen { ink, brown, red, yellow, green, blue, white }

enum MapLine { river, road, route, border }

enum MapGround { grass, sand, rock, snow, swamp }

enum MapMarkKind { pen, line, ground, text }

/// Something drawn on top of the land.
class MapMark {
  const MapMark({
    required this.kind,
    required this.what,
    required this.size,
    required this.points,
  });

  MapMark.pen(MapPen pen, this.points, this.size)
    : kind = MapMarkKind.pen,
      what = pen.name;

  MapMark.line(MapLine line, this.points, this.size)
    : kind = MapMarkKind.line,
      what = line.name;

  MapMark.ground(MapGround ground, this.points, this.size)
    : kind = MapMarkKind.ground,
      what = ground.name;

  MapMark.text(String text, Offset at, this.size)
    : kind = MapMarkKind.text,
      what = text,
      points = [at];

  final MapMarkKind kind;

  /// The name of the pen, line or ground, or the text itself.
  final String what;

  /// As a part of the map's width: how wide a line is, the radius
  /// of a ground brush, or the height of a letter.
  final double size;

  /// From 0 to 1 over the map.
  final List<Offset> points;

  MapPen? get pen =>
      kind == MapMarkKind.pen ? MapPen.values.asNameMap()[what] : null;
  MapLine? get line =>
      kind == MapMarkKind.line ? MapLine.values.asNameMap()[what] : null;
  MapGround? get ground =>
      kind == MapMarkKind.ground ? MapGround.values.asNameMap()[what] : null;

  MapMark movedTo(Offset at) =>
      MapMark(kind: kind, what: what, size: size, points: [at]);

  /// Whether [at] is on this mark. [ratio] is the map's width over its height.
  bool touches(Offset at, double ratio) {
    Offset flat(Offset p) => Offset(p.dx, p.dy / ratio);
    final p = flat(at);
    switch (kind) {
      case MapMarkKind.text:
        final d = flat(points.first) - p;
        return d.dy.abs() < size * .7 &&
            d.dx.abs() < math.max(what.length * size * .28, size * .7);
      case MapMarkKind.pen:
      case MapMarkKind.line:
      case MapMarkKind.ground:
        final reach = kind == MapMarkKind.ground ? size : size / 2 + .007;
        for (var i = 0; i < points.length; i++) {
          final a = flat(points[i == 0 ? 0 : i - 1]);
          final d = flat(points[i]) - a;
          final t = d.distanceSquared == 0
              ? 0.0
              : (((p - a).dx * d.dx + (p - a).dy * d.dy) / d.distanceSquared)
                    .clamp(0.0, 1.0);
          if ((a + d * t - p).distance < reach) return true;
        }
        return false;
    }
  }

  Map<String, Object?> toJson() => {
    'k': kind.name,
    'w': what,
    's': _short(size),
    'p': [
      for (final p in points) ...[_short(p.dx), _short(p.dy)],
    ],
  };

  static MapMark? fromJson(Object? json) {
    if (json case {
      'k': final String k,
      'w': final String what,
      's': final num size,
      'p': final List<Object?> flat,
    }) {
      final kind = MapMarkKind.values.asNameMap()[k];
      final n = flat.whereType<num>().toList();
      if (kind == null || n.length < 2) return null;
      return MapMark(
        kind: kind,
        what: what,
        size: size.toDouble(),
        points: [
          for (var i = 0; i + 1 < n.length; i += 2)
            Offset(n[i].toDouble(), n[i + 1].toDouble()),
        ],
      );
    }
    return null;
  }

  static double _short(double v) => (v * 10000).round() / 10000;
}
