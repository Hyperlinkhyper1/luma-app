import 'dart:math' as math;
import 'dart:ui' show Offset;

/// How a drawn map looks. The names are stored, like those of everything
/// below, so never rename one.
enum MapStyle {
  atlas,
  modern,
  pirate,
  ink;

  /// Drawn with a pen on paper instead of printed in colour.
  bool get inked => this == pirate || this == ink;
}

/// The colours of the pen. Every style has its own shade of them.
enum MapPen { ink, brown, red, yellow, green, blue, white }

enum MapLine { river, road, route, border }

enum MapGround {
  grass,
  sand,
  rock,
  snow,
  swamp,
  forest,
  jungle,
  desert,
  tundra,
  lake,
  shallow,
  deep;

  /// Painted on the sea instead of on land.
  bool get wet => this == shallow || this == deep;
}

/// What a brush fills a stretch of the map with, many small ones at a time.
enum MapScatter {
  mountains,
  hills,
  forest,
  pines,
  palms,
  marsh,
  dunes,
  waves,

  /// Takes away what was scattered there before.
  clear,
}

/// Something that is put down one at a time.
enum MapSymbol {
  city,
  castle,
  village,
  tower,
  ruins,
  temple,
  harbor,
  lighthouse,
  mine,
  camp,
  battle,
  volcano,
  ship,
  serpent,
  whirlpool,
  compass,
  skull,
  cross,
}

enum MapMarkKind {
  pen,
  line,
  ground,
  text,

  /// Ground poured over everything of one kind that hangs together.
  fill,
  scatter,
  symbol,

  /// A text on a plate, like the name of the whole map.
  title;

  /// Whether it is one thing in one place, that can be picked up.
  bool get single => this == text || this == symbol || this == title;

  /// Whether it covers a stretch of the map with other marks on top.
  bool get spread => this == ground || this == fill || this == scatter;
}

/// Something drawn on top of the land.
class MapMark {
  const MapMark({
    required this.kind,
    required this.what,
    required this.size,
    required this.points,
    this.scale = 1,
  });

  MapMark.pen(MapPen pen, this.points, this.size)
    : kind = MapMarkKind.pen,
      scale = 1,
      what = pen.name;

  MapMark.line(MapLine line, this.points, this.size)
    : kind = MapMarkKind.line,
      scale = 1,
      what = line.name;

  MapMark.ground(MapGround ground, this.points, this.size)
    : kind = MapMarkKind.ground,
      scale = 1,
      what = ground.name;

  MapMark.fill(MapGround ground, Offset at)
    : kind = MapMarkKind.fill,
      what = ground.name,
      size = 0,
      scale = 1,
      points = [at];

  MapMark.scatter(MapScatter scatter, this.points, this.size, {this.scale = 1})
    : kind = MapMarkKind.scatter,
      what = scatter.name;

  MapMark.symbol(MapSymbol symbol, Offset at, this.size)
    : kind = MapMarkKind.symbol,
      what = symbol.name,
      scale = 1,
      points = [at];

  MapMark.text(String text, Offset at, this.size, {bool plate = false})
    : kind = plate ? MapMarkKind.title : MapMarkKind.text,
      what = text,
      scale = 1,
      points = [at];

  final MapMarkKind kind;

  /// The name of the pen, line, ground and so on, or the text itself.
  final String what;

  /// As a part of the map's width: how wide a line is, the radius
  /// of a brush, the height of a letter or the width of a symbol.
  final double size;

  /// How large the scattered trees and mountains are, 1 being usual.

  final double scale;

  /// From 0 to 1 over the map.
  final List<Offset> points;

  MapPen? get pen =>
      kind == MapMarkKind.pen ? MapPen.values.asNameMap()[what] : null;
  MapLine? get line =>
      kind == MapMarkKind.line ? MapLine.values.asNameMap()[what] : null;
  MapGround? get ground =>
      kind == MapMarkKind.ground || kind == MapMarkKind.fill
      ? MapGround.values.asNameMap()[what]
      : null;
  MapScatter? get scatter =>
      kind == MapMarkKind.scatter ? MapScatter.values.asNameMap()[what] : null;
  MapSymbol? get symbol =>
      kind == MapMarkKind.symbol ? MapSymbol.values.asNameMap()[what] : null;

  MapMark movedTo(Offset at) =>
      MapMark(kind: kind, what: what, size: size, scale: scale, points: [at]);

  MapMark written(String text) =>
      MapMark(kind: kind, what: text, size: size, scale: scale, points: points);

  /// Whether [at] is on this mark. [ratio] is the map's width over its height.
  bool touches(Offset at, double ratio) {
    Offset flat(Offset p) => Offset(p.dx, p.dy / ratio);
    final p = flat(at);
    switch (kind) {
      case MapMarkKind.symbol:
        return (flat(points.first) - p).distance < size * .5;
      case MapMarkKind.text:
      case MapMarkKind.title:
        final d = flat(points.first) - p;
        return d.dy.abs() < size * .7 &&
            d.dx.abs() < math.max(what.length * size * .28, size * .7);
      case MapMarkKind.pen:
      case MapMarkKind.line:
      case MapMarkKind.ground:
      case MapMarkKind.fill:
      case MapMarkKind.scatter:
        final reach = kind == MapMarkKind.fill
            ? .012
            : kind.spread
            ? size
            : size / 2 + .007;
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
    if (scale != 1) 'z': _short(scale),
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
        scale: switch (json['z']) {
          final num z when z > .1 => z.toDouble(),
          _ => 1,
        },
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
