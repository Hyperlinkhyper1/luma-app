import 'dart:math' as math;

import 'package:image/image.dart' as img;
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/wardrobe/cosmetics.dart';

/// The sides of a box as the wearer has them: [right] is their right hand's
/// side, [back] what someone behind them sees.
enum Side { front, back, right, left, top, bottom }

/// The colour of texel [x], [y] on a side of [w] by [h] texels.
typedef Paint = int Function(Side side, int x, int y, int w, int h);

/// Something to wear before it is built: [build] is run once for every
/// colouring, and has to put the same boxes in the same places each time.
class Design {
  const Design(
    this.id,
    this.slot, {
    required this.names,
    required this.looks,
    required this.build,
    this.translucent = false,
    this.frames = 1,
    this.frameTime = 0,
    this.shift,
  });

  final String id;
  final CosmeticSlot slot;

  /// English, Dutch, French, Spanish, Chinese.
  final List<String> names;

  /// Variant id to its colours. The first one is on its dot.
  final Map<String, List<int>> looks;
  final List<CosmeticPart> Function(Studio studio, List<int> colors) build;
  final bool translucent;

  /// A moving picture: the texture is painted this many times, and [Studio.moment]
  /// tells the paint how far along it is.
  final int frames;
  final double frameTime;

  /// Lowest and highest vertical offset in head pixels for a simple face item.
  final (double, double)? shift;
}

/// Hands out room on a texture for every box and paints it.
class Studio {
  static const _width = 128;

  final _patches = <CosmeticCube, Paint>{};
  int _x = 0, _y = 0, _row = 0, _right = 0;

  /// From 0 up to 1 while the pictures of a moving texture are painted.
  double moment = 0;

  /// A box with its lowest corner at [x], [y], [z]. [detail] is how many
  /// texels go in one pixel of the player.
  CosmeticCube box(
    double x,
    double y,
    double z,
    double w,
    double h,
    double d,
    Paint paint, {
    double grow = 0,
    double detail = 1,
    bool glow = false,
  }) {
    int texels(double length) =>
        length == 0 ? 0 : math.max(1, (length * detail).round());
    return _add(
      [x, y, z],
      [w, h, d],
      [texels(w), texels(h), texels(d)],
      grow,
      glow,
      paint,
    );
  }

  CosmeticCube _add(
    List<double> at,
    List<double> size,
    List<int> tex,
    double grow,
    bool glow,
    Paint paint,
  ) {
    final [w, h, d] = tex;
    final across = 2 * (w + d), down = h + d;
    if (_x + across > _width) {
      _x = 0;
      _y += _row;
      _row = 0;
    }
    final cube = CosmeticCube(
      at: [for (final v in at) _tidy(v)],
      size: [for (final v in size) _tidy(v)],
      uv: [_x, _y],
      tex: tex,
      grow: _tidy(grow),
      glow: glow,
    );
    _x += across;
    _right = math.max(_right, _x);
    _row = math.max(_row, down);
    _patches[cube] = paint;
    return cube;
  }

  static double _tidy(double v) => (v * 1000).round() / 1000;

  /// [part] on the other side of the body.
  CosmeticPart mirrored(CosmeticPart part) => CosmeticPart(
    bone: switch (part.bone) {
      AvatarBone.leftArm => AvatarBone.rightArm,
      AvatarBone.rightArm => AvatarBone.leftArm,
      AvatarBone.leftLeg => AvatarBone.rightLeg,
      AvatarBone.rightLeg => AvatarBone.leftLeg,
      final bone => bone,
    },
    pivot: [-part.pivot[0], part.pivot[1], part.pivot[2]],
    turn: [part.turn[0], -part.turn[1], -part.turn[2]],
    waves: [
      for (final wave in part.waves)
        CosmeticWave(
          on: wave.on,
          by: switch (wave.on) {
            MotionAxis.ry || MotionAxis.rz || MotionAxis.px => -wave.by,
            _ => wave.by,
          },
          every: wave.every,
          at: wave.at,
        ),
    ],
    spin: -part.spin,
    drape: part.drape,
    cubes: [
      for (final cube in part.cubes)
        _add(
          [-(cube.at[0] + cube.size[0]), cube.at[1], cube.at[2]],
          cube.size,
          cube.tex,
          cube.grow,
          cube.glow,
          _flipped(_patches[cube]!),
        ),
    ],
    parts: [for (final child in part.parts) mirrored(child)],
  );

  /// [part] and its mirror image.
  List<CosmeticPart> pair(CosmeticPart part) => [part, mirrored(part)];

  /// [part] on the left leg and its mirror on the right, with every left-leg
  /// cube that crosses x = 0 bumped out by [delta] so the two legs never
  /// z-fight along the centre seam when standing still.
  List<CosmeticPart> legPair(CosmeticPart left, {double delta = 0.03}) {
    final right = mirrored(left);
    return [_bumpCenter(left, delta), right];
  }

  CosmeticPart _bumpCenter(CosmeticPart part, double delta) => CosmeticPart(
    bone: part.bone,
    pivot: part.pivot,
    turn: part.turn,
    waves: part.waves,
    spin: part.spin,
    drape: part.drape,
    clear: part.clear,
    ring: part.ring,
    cubes: [
      for (final cube in part.cubes)
        if (cube.size[2] > 0 && cube.at[0] - cube.grow < 0.01)
          _repatch(
            cube,
            CosmeticCube(
              at: cube.at,
              size: cube.size,
              uv: cube.uv,
              tex: cube.tex,
              grow: _tidy(cube.grow + delta),
              glow: cube.glow,
            ),
          )
        else
          cube,
    ],
    parts: [for (final child in part.parts) _bumpCenter(child, delta)],
  );

  CosmeticCube _repatch(CosmeticCube oldCube, CosmeticCube newCube) {
    _patches[newCube] = _patches.remove(oldCube)!;
    return newCube;
  }

  static Paint _flipped(Paint paint) =>
      (side, x, y, w, h) => paint(
        switch (side) {
          Side.left => Side.right,
          Side.right => Side.left,
          _ => side,
        },
        w - 1 - x,
        y,
        w,
        h,
      );

  img.Image texture([int frames = 1]) {
    final height = math.max(1, _y + _row);
    final image = img.Image(
      width: math.max(1, _right),
      height: height * frames,
      numChannels: 4,
    );
    for (var frame = 0; frame < frames; frame++) {
      moment = frame / frames;
      _paint(image, height * frame);
    }
    return image;
  }

  void _paint(img.Image image, int below) {
    for (final MapEntry(key: cube, value: paint) in _patches.entries) {
      final [u, v] = cube.uv;
      final [w, h, d] = cube.tex;
      void side(Side side, int left, int top, int w, int h) {
        for (var y = 0; y < h; y++) {
          for (var x = 0; x < w; x++) {
            final c = paint(side, x, y, w, h);
            image.setPixelRgba(
              left + x,
              below + top + y,
              c >> 16 & 0xFF,
              c >> 8 & 0xFF,
              c & 0xFF,
              c >>> 24,
            );
          }
        }
      }

      side(Side.front, u + d, v + d, w, h);
      if (d == 0) continue;
      side(Side.back, u + 2 * d + w, v + d, w, h);
      side(Side.right, u, v + d, d, h);
      side(Side.left, u + d + w, v + d, d, h);
      side(Side.top, u + d, v, w, d);
      side(Side.bottom, u + d + w, v, w, d);
    }
  }
}

const clear = 0x00000000;

int mix(int a, int b, double t) {
  int part(int shift) {
    final from = a >> shift & 0xFF, to = b >> shift & 0xFF;
    return (from + (to - from) * t).round().clamp(0, 255) << shift;
  }

  return part(24) | part(16) | part(8) | part(0);
}

/// Lighter above 1 and darker below, with a little of a hue shift: shadows go
/// towards blue and light towards yellow, as in good pixel art.
int shade(int color, double by) => by >= 1
    ? mix(color, (color & 0xFF000000) | 0xFFF6DE, (by - 1).clamp(0, 1))
    : mix((color & 0xFF000000) | 0x140C26, color, by.clamp(0, 1));

int faded(int color, int alpha) => alpha << 24 | color & 0xFFFFFF;

/// The same number from 0 to 1 for the same place, every time.
double noise(int x, int y, [int seed = 0]) {
  var n = x * 374761393 + y * 668265263 + seed * 1442695041;
  n = (n ^ n >> 13) * 1274126177 & 0x7FFFFFFF;
  return ((n ^ n >> 16) & 0xFFFF) / 0xFFFF;
}

/// Like [noise], but running over from one place into the next: blotches about
/// [size] texels wide.
double blotches(num x, num y, double size, [int seed = 0]) {
  final fx = x / size, fy = y / size;
  final ix = fx.floor(), iy = fy.floor();
  double ease(double t) => t * t * (3 - 2 * t);
  double between(double a, double b, double t) => a + (b - a) * t;
  final across = ease(fx - ix);
  return between(
    between(noise(ix, iy, seed), noise(ix + 1, iy, seed), across),
    between(noise(ix, iy + 1, seed), noise(ix + 1, iy + 1, seed), across),
    ease(fy - iy),
  );
}

/// One of [tones] for a number from 0 to 1.
int oneOf(List<int> tones, double t) =>
    tones[(t * tones.length).floor().clamp(0, tones.length - 1)];

/// How far round a box of [w] by [d] texels column [x] of [side] is, so a
/// pattern runs on round the corners.
int girth(Side side, int x, int w, int d) => switch (side) {
  Side.front || Side.top || Side.bottom => d + x,
  Side.left => d + w + x,
  Side.back => 2 * d + w + x,
  Side.right => x,
};

/// Paints a box of [w] by [h] by [d] texels as one piece. [color] is told
/// where a texel is, counted from the wearer's right, the top and the back.
Paint whole(
  int w,
  int h,
  int d,
  int Function(Side side, int x, int y, int z) color,
) =>
    (side, x, y, _, _) => switch (side) {
      Side.front => color(side, x, y, d - 1),
      Side.back => color(side, w - 1 - x, y, 0),
      Side.right => color(side, 0, y, x),
      Side.left => color(side, w - 1, y, d - 1 - x),
      Side.top => color(side, x, 0, y),
      Side.bottom => color(side, x, h - 1, d - 1 - y),
    };

int _seedOf(Side side) => side.index * 31;

/// How much light a side catches at [y] of [h], before any pattern.
double _tone(Side side, int y, int h) => switch (side) {
  Side.top => 1.1,
  Side.bottom => 0.72,
  _ =>
    (side == Side.front || side == Side.back ? 1.04 : 0.96) -
        0.16 * (h <= 1 ? 0 : y / (h - 1)),
};

/// Woven stuff: darker towards the bottom, with an uneven grain.
Paint cloth(int color, {double grain = 0.07, int seed = 0}) =>
    (side, x, y, w, h) {
      final n = (noise(x, y, seed + _seedOf(side)) * 4).floor() / 3 - 0.5;
      return shade(color, _tone(side, y, h) + n * 2 * grain);
    };

/// Hard and shiny: a light edge at the top and left, a dark one opposite.
Paint metal(int color, {double grain = 0.03}) => (side, x, y, w, h) {
  var tone = _tone(side, y, h);
  if (y == 0 || x == 0) tone += 0.16;
  if (h > 2 && y == h - 1 || w > 2 && x == w - 1) tone -= 0.14;
  if ((x + y) % 7 == 0) tone += 0.06;
  return shade(color, tone + (noise(x, y, _seedOf(side)) - 0.5) * 2 * grain);
};

/// Knitted: ribs of alternating light.
Paint knit(int color, {int seed = 0}) => (side, x, y, w, h) {
  final stitch = (x + (y.isOdd ? 1 : 0)).isEven ? 0.07 : -0.05;
  return shade(
    color,
    _tone(side, y, h) + stitch + (noise(x, y, seed) - 0.5) * 0.05,
  );
};

/// Long hair: streaks from top to bottom.
Paint fur(int color, {int seed = 0}) => (side, x, y, w, h) {
  final streak = (noise(x, y ~/ 2, seed + _seedOf(side)) * 3).floor() / 2 - 0.5;
  return shade(color, _tone(side, y, h) + streak * 0.17);
};

/// Lit from inside, brightest in the middle.
Paint light(int color, {double edge = 0.25}) => (side, x, y, w, h) {
  final dx = w <= 1 ? 0.0 : (x / (w - 1) - 0.5).abs() * 2;
  final dy = h <= 1 ? 0.0 : (y / (h - 1) - 0.5).abs() * 2;
  return shade(color, 1.35 - math.max(dx, dy) * (0.35 + edge));
};

/// [over] on top of [under], wherever it says something.
Paint layered(
  Paint under,
  int? Function(Side side, int x, int y, int w, int h) over,
) =>
    (side, x, y, w, h) => over(side, x, y, w, h) ?? under(side, x, y, w, h);

/// Only the given [sides]; the others are left out.
Paint only(Set<Side> sides, Paint paint) =>
    (side, x, y, w, h) =>
        sides.contains(side) ? paint(side, x, y, w, h) : clear;

const around = {Side.front, Side.back, Side.left, Side.right};

/// Four tones of one leaf, from its shadow to where the sun is on it.
List<int> leafTones(int color) => [
  shade(color, 0.58),
  shade(color, 0.78),
  color,
  shade(color, 1.2),
];

/// Leaves hanging down, [least] to [most] texels long. [bare] says where there
/// are none.
Paint vines(
  List<int> tones,
  int w,
  int d, {
  required int least,
  required int most,
  int seed = 0,
  int top = 0,
}) => (side, x, y, _, h) {
  if (side == Side.bottom) return clear;
  final a = girth(side, x, w, d);
  final n = noise(a, y, seed + 5);
  if (side == Side.top) return oneOf(tones, 0.25 + n * 0.75);
  final long = least + noise(a ~/ 2, 3, seed) * (most - least);
  final ragged = a.isOdd ? 0 : 1.5;
  if (y < top || y - top > long - ragged) return clear;
  return oneOf(tones, n * 0.8 + (1 - (y - top) / long) * 0.2);
};

/// Where the light of a berry is at the end of the vines of [vines].
Paint berries(
  int color,
  int w,
  int d, {
  required int least,
  required int most,
  int seed = 0,
  int top = 0,
}) => (side, x, y, _, h) {
  if (!around.contains(side)) return clear;
  final a = girth(side, x, w, d);
  if (noise(a ~/ 2, 9, seed) < 0.66) return clear;
  final long = least + noise(a ~/ 2, 3, seed) * (most - least);
  final end = top + long.round() - 1;
  if (y < end - 1 || y > end) return clear;
  return shade(color, y == end ? 0.86 : (a.isEven ? 1.45 : 1.1));
};

/// A drawing in letters. [key] gives each letter a colour; anything else is
/// see-through.
int? drawing(List<String> rows, Map<String, int> key, int x, int y) =>
    y < 0 || y >= rows.length || x < 0 || x >= rows[y].length
    ? null
    : key[rows[y][x]];

/// [art] on the sides that have one, in letters: one for each pixel of the
/// skin below it. A dot lets [under] through, and `_` is a hole.
Paint drawn(Map<Side, List<String>> art, Map<String, int> key, Paint under) =>
    (side, x, y, w, h) =>
        drawing(art[side] ?? const [], {...key, '_': clear}, x, y) ??
        under(side, x, y, w, h);

/// Flat patches of a few [tones], as coarse as the skin itself.
Paint patches(List<int> tones, {int seed = 0, double size = 1.6}) =>
    (side, x, y, w, h) =>
        oneOf(tones, blotches(x, y, size, seed + side.index) * 1.3 - 0.15);

/// The same, but every texel for itself.
Paint specks(List<int> tones, {int seed = 0}) =>
    (side, x, y, w, h) => oneOf(tones, noise(x, y, seed + side.index * 7));

/// luma's moon, 5 by 5.
const moonRows = ['.###.', '##...', '##...', '##..#', '.###.'];

double toSegment(
  double px,
  double py,
  double ax,
  double ay,
  double bx,
  double by,
) {
  final dx = bx - ax, dy = by - ay;
  final length = dx * dx + dy * dy;
  final t = length == 0
      ? 0.0
      : (((px - ax) * dx + (py - ay) * dy) / length).clamp(0.0, 1.0);
  return math.sqrt(
    math.pow(px - ax - dx * t, 2) + math.pow(py - ay - dy * t, 2),
  );
}

bool inside(List<(double, double)> shape, double x, double y) {
  var within = false;
  for (var i = 0, j = shape.length - 1; i < shape.length; j = i++) {
    final (xi, yi) = shape[i];
    final (xj, yj) = shape[j];
    if ((yi > y) != (yj > y) && x < (xj - xi) * (y - yi) / (yj - yi) + xi) {
      within = !within;
    }
  }
  return within;
}

CosmeticWave wave(MotionAxis on, double by, double every, [double at = 0]) =>
    CosmeticWave(on: on, by: by, every: every, at: at);
