import 'dart:math' as math;

import 'package:luma/features/plugins/installed/minecraft_launcher/logic/wardrobe/cosmetics.dart';

import 'studio.dart';

const _head = AvatarBone.head;

/// Leaves lying over each other, one tone for each.
Paint _leaves(List<int> tones, {int seed = 0}) => (side, x, y, w, h) {
  final leaf = noise((x + y ~/ 2) ~/ 2, y ~/ 2, seed + side.index * 5);
  final fine = noise(x, y, seed + side.index);
  return shade(oneOf(tones, leaf * 0.8 + fine * 0.2), 0.94 + fine * 0.12);
};

/// A flower that gives light: petals around a bright heart.
Paint _bloom(int petals, int heart) => (side, x, y, w, h) {
  final dx = (x + 0.5 - w / 2).abs() / (w / 2);
  final dy = (y + 0.5 - h / 2).abs() / (h / 2);
  if (dx > 0.6 && dy > 0.6) return clear;
  final near = math.max(dx, dy);
  if (near < 0.42) return shade(heart, 1.15);
  return shade(petals, near < 0.75 ? 1.2 : 0.86);
};

/// The branches of [_canopy], on a sheet of 38 by 36 texels.
const _branches = <(double, double, double, double, double)>[
  (0, 15, 9, 7, 1.7),
  (9, 7, 24, 4, 1.4),
  (24, 4, 37, 11, 1),
  (3, 13, 7, 22, 0.9),
  (9, 7, 14, 17, 0.9),
  (14, 17, 18, 27, 0.6),
  (17, 6, 24, 15, 0.8),
  (24, 15, 29, 24, 0.6),
  (24, 4, 32, 13, 0.7),
  (32, 13, 36, 19, 0.5),
];

/// Where the leaves of [_canopy] end: in points, one below each twig.
const _crown = <(double, double)>[
  (0, 13),
  (9, 5),
  (24, 2),
  (38, 9),
  (37, 20),
  (32, 17),
  (30, 26),
  (24, 21),
  (19, 30),
  (13, 22),
  (7, 26),
  (2, 19),
];

/// A wing that grew: branches with leaves hanging from them.
Paint _canopy(List<int> tones, int bark, {bool twigs = true, int seed = 0}) =>
    (side, x, y, w, h) {
      final px = x + 0.5, py = y + 0.5;
      var branch = double.infinity;
      for (final (ax, ay, bx, by, thick) in _branches) {
        branch = math.min(branch, toSegment(px, py, ax, ay, bx, by) - thick);
      }
      if (twigs && branch < 0) {
        return shade(bark, 1.18 + branch * 0.3 + (noise(x, y, 3) - 0.5) * 0.3);
      }
      final n = noise(x, y, seed + 2);
      // Two by two, so the edge looks like leaves and not like dust.
      final frayed = noise(x ~/ 2, y ~/ 2, seed + 7) * 2.6 - 1.3;
      if (!inside(_crown, px + frayed, py + frayed) || n > 0.95) return clear;
      final clump = noise(x ~/ 2, (y + x % 2) ~/ 2, seed + 4);
      final near = branch < 1.4 ? -0.2 : 0.0;
      return oneOf(tones, clump * 0.72 + n * 0.28 + near);
    };

final wildGear = [
  Design(
    'half_void',
    CosmeticSlot.face,
    names: [
      'Half Void',
      'Half leegte',
      'Moitié de néant',
      'Mitad vacío',
      '半身虚空',
    ],
    frames: 32,
    frameTime: 0.11,
    looks: {
      // On its dot, its eye, and then from its rim to its light.
      'violet': [
        0xFFA40CE2,
        0xFF140434,
        0xFF5C0696,
        0xFF9A08D6,
        0xFFC806F6,
        0xFFEE38FF,
      ],
      'abyss': [
        0xFF1478F0,
        0xFF020A2C,
        0xFF063A94,
        0xFF0C6ADC,
        0xFF10A2FA,
        0xFF4CE0FF,
      ],
      'crimson': [
        0xFFE01230,
        0xFF2A0210,
        0xFF86041E,
        0xFFCC0C28,
        0xFFFF3424,
        0xFFFF8A3C,
      ],
    },
    build: (s, c) {
      final tones = c.sublist(2);
      const turn = 2 * math.pi;

      // It gives light, so the game leaves out the shadow on its sides.
      int lit(Side side, int color) => switch (side) {
        Side.front || Side.back || Side.top => color,
        _ => mix(0xFF000000, color, 0.88),
      };

      /// Patches that drift round in a circle, so the last picture runs into
      /// the first.
      double drift(num a, num b, int seed) {
        final t = s.moment * turn;
        return blotches(
          a + math.cos(t) * 1.3,
          b + math.sin(t) * 1.3,
          1.7,
          seed,
        );
      }

      /// The first column that is no longer void, at [along] the edge.
      int edgeAt(int along, int seed) {
        final t = s.moment * turn;
        final crawl = math.sin(t + (along ~/ 2) * 1.9 + seed);
        final middle = along >= 2 && along <= 5 ? 0.9 : 0.0;
        final ragged = noise(along, 2, seed) * 0.7;
        return (3.9 +
                middle +
                ragged +
                noise(along ~/ 2, 4, seed) +
                crawl * 0.5)
            .floor();
      }

      // As coarse as the skin below it: one texel for each of its pixels.
      final skin = whole(8, 8, 8, (side, x, y, z) {
        if (side == Side.left) return clear;
        if (side == Side.right) {
          final rim = math.min(math.min(z, 7 - z), math.min(y, 7 - y));
          final n = drift(z, y, 11);
          if (rim == 0) return lit(side, n > 0.66 ? tones[1] : tones[0]);
          return lit(side, oneOf(tones, 0.3 + rim * 0.11 + (n - 0.4) * 0.85));
        }
        final along = side == Side.top || side == Side.bottom ? z : y;
        final edge = edgeAt(along, side.index);
        if (x >= edge) return clear;
        if (side == Side.front && y == 4 && (x == 1 || x == 2)) {
          final shut = s.moment > 0.9 && s.moment < 0.97;
          return shut ? tones[0] : c[1];
        }
        if (x == edge - 1) return lit(side, tones[3]);
        final n = drift(x, along, side.index + 20);
        final deep = x == 0 ? 0.0 : x / edge * 0.62;
        return lit(side, oneOf(tones, deep + (n - 0.3) * 0.55));
      });

      // Squares of it that came loose rise a finger's breadth off the head.
      final loose = whole(10, 10, 10, (side, x, y, z) {
        if (side == Side.left || side == Side.bottom) return clear;
        final risen = (s.moment * 10).floor();
        final a = side == Side.right ? z : x + 20;
        final b = side == Side.top ? z : (y + risen) % 10;
        final outer = side == Side.top
            ? x <= 5
            : y <= 1 || y >= 8 || (side == Side.right ? z <= 1 : x >= 4);
        if (x > 6 || !outer) return clear;
        if (side == Side.front && y >= 3 && y <= 6) return clear;
        final n = noise(a, b, side.index + 60);
        if (n < 0.78) return clear;
        return lit(side, tones[((n - 0.78) * 18).floor().clamp(0, 3)]);
      });
      return [
        CosmeticPart(
          bone: _head,
          cubes: [
            s.box(-4, 24, -4, 8, 8, 8, skin, grow: 0.6, glow: true),
            s.box(-5, 23, -5, 10, 10, 10, loose, grow: 0.1, glow: true),
          ],
        ),
      ];
    },
  ),
  Design(
    'leaf_hat',
    CosmeticSlot.hat,
    names: [
      'Leafy Sun Hat',
      'Bladerhoed',
      'Chapeau de feuilles',
      'Sombrero de hojas',
      '树叶遮阳帽',
    ],
    looks: {
      // Leaves, the odd one out, band.
      'green': [0xFF63A84A, 0xFFC9CE5C, 0xFF2C4A1F],
      'autumn': [0xFFDB7A2B, 0xFFF3C443, 0xFF6B2A1C],
      'blossom': [0xFFF195BE, 0xFFFFE3EE, 0xFF7E3A62],
    },
    build: (s, c) {
      final tones = [
        shade(c[0], 0.6),
        shade(c[0], 0.82),
        c[0],
        shade(c[0], 1.18),
        c[1],
        shade(c[0], 0.94),
      ];
      final cover = _leaves(tones, seed: 3);
      return [
        CosmeticPart(
          bone: _head,
          pivot: const [0, 31, 0],
          turn: const [-3, 0, 3],
          cubes: [
            s.box(
              -4.7,
              30.8,
              -4.7,
              9.4,
              3.4,
              9.4,
              layered(
                cover,
                (side, x, y, w, h) => around.contains(side) && y >= h - 3
                    ? shade(c[2], (y == h - 3 ? 1.12 : 0.9) + (x % 3) * 0.06)
                    : null,
              ),
              detail: 1.7,
            ),
            s.box(-3.4, 34.2, -3.4, 6.8, 0.8, 6.8, cover, detail: 1.7),
            // The brim is nothing but leaves, so its edge is not straight.
            s.box(-7.6, 30.4, -7.6, 15.2, 0.6, 15.2, (side, x, y, w, h) {
              if (side != Side.top && side != Side.bottom) return clear;
              final dx = (x + 0.5 - w / 2).abs(), dy = (y + 0.5 - h / 2).abs();
              final out = math.max(dx, dy) + math.min(dx, dy) * 0.34;
              final long = w / 2 + 0.6 + noise(x ~/ 2, y ~/ 2, 6) * 3.2;
              if (out > long || math.max(dx, dy) > w / 2 - noise(x, y, 9)) {
                return clear;
              }
              final tone = side == Side.bottom ? 0.7 : 1.0;
              return shade(cover(Side.top, x, y, w, h), tone);
            }, detail: 1.4),
          ],
          parts: [
            for (final (turn, out, dip) in const [
              (20.0, 6.0, 16.0),
              (95.0, 6.4, 22.0),
              (150.0, 6.0, 12.0),
              (215.0, 6.2, 24.0),
              (300.0, 6.4, 14.0),
            ])
              CosmeticPart(
                pivot: const [0, 30.8, 0],
                turn: [0, turn, 0],
                parts: [
                  CosmeticPart(
                    pivot: [0, 30.8, out],
                    turn: [dip, 0, 0],
                    waves: [wave(MotionAxis.rx, 5, 2.6, turn / 360)],
                    cubes: [
                      s.box(-1.1, 30.7, out, 2.2, 0.25, 2.8, (
                        side,
                        x,
                        y,
                        w,
                        h,
                      ) {
                        if (side != Side.top && side != Side.bottom) {
                          return clear;
                        }
                        final from = (x + 0.5 - w / 2).abs();
                        if (from > (h - y) * 0.7) return clear;
                        return shade(
                          turn > 200 ? c[1] : c[0],
                          from < 0.6 ? 0.8 : 1.12,
                        );
                      }, detail: 2),
                    ],
                  ),
                ],
              ),
          ],
        ),
      ];
    },
  ),
  Design(
    'vine_circlet',
    CosmeticSlot.hat,
    names: [
      'Vine Circlet',
      'Rankenkrans',
      'Couronne de lianes',
      'Corona de enredaderas',
      '藤蔓头环',
    ],
    looks: {
      // Leaves, twigs, petals, heart.
      'amber': [0xFF6E9433, 0xFF5E3A1E, 0xFFEB7F22, 0xFFFFE066],
      'azure': [0xFF3F8A5C, 0xFF4A3A34, 0xFF3FA8F0, 0xFFD5FBFF],
      'rose': [0xFF5B8F4A, 0xFF5A3630, 0xFFF0659C, 0xFFFFE9B0],
    },
    build: (s, c) {
      final tones = leafTones(c[0]);
      return [
        CosmeticPart(
          bone: _head,
          cubes: [
            s.box(
              -4,
              27.4,
              -4,
              8,
              4.4,
              8,
              (side, x, y, w, h) {
                if (!around.contains(side)) return clear;
                final a = girth(side, x, w, w);
                // It dips over the forehead and hangs lower at the ears.
                final low = side == Side.front ? 1 : 5;
                final top = 1 + (blotches(a, 1, 4, 2) * 2.4).floor();
                final end = top + 2 + noise(a ~/ 2, 5, 3) * low;
                if (y < top || y > end) return clear;
                if (y == top + 1 && noise(a, 2, 6) > 0.62) {
                  return shade(c[1], 0.8 + noise(a, y, 2) * 0.5);
                }
                return oneOf(tones, noise(a, y, 4));
              },
              grow: 0.7,
              detail: 2,
            ),
          ],
          parts: [
            // The flower at the temple lights up.
            CosmeticPart(
              pivot: const [-5, 29.4, 1.6],
              waves: [wave(MotionAxis.rx, 6, 3.2)],
              cubes: [
                s.box(-5.3, 28.2, 1.3, 0.6, 1.8, 0.6, cloth(c[1]), detail: 1.5),
                s.box(
                  -5.9,
                  25.6,
                  0.2,
                  1.2,
                  2.8,
                  2.8,
                  _bloom(c[2], c[3]),
                  detail: 2,
                  glow: true,
                ),
                s.box(
                  -5.65,
                  24.8,
                  1.1,
                  0.7,
                  0.9,
                  1,
                  (side, x, y, w, h) => shade(c[2], 0.8),
                  glow: true,
                ),
              ],
            ),
            for (final (x, y, z) in const [
              (3.2, 29.6, 4.5),
              (-2.2, 30.4, 4.6),
              (4.5, 28.4, -1.6),
              (0.6, 29.2, -5.3),
            ])
              CosmeticPart(
                cubes: [
                  s.box(
                    x,
                    y,
                    z,
                    0.9,
                    0.9,
                    0.9,
                    (side, x, y, w, h) => shade(c[3], x + y == 0 ? 1.3 : 0.94),
                    detail: 2,
                    glow: true,
                  ),
                ],
              ),
            // A sprig stands up at the back.
            for (final (x, tilt) in const [(2.2, -16.0), (3.2, -40.0)])
              CosmeticPart(
                pivot: [x, 31, -3.4],
                turn: [-14, 0, tilt],
                waves: [wave(MotionAxis.rz, 5, 2.9, tilt / 90)],
                cubes: [
                  s.box(x - 0.9, 31, -3.5, 1.8, 3.2, 0.3, (side, x, y, w, h) {
                    final from = (x + 0.5 - w / 2).abs();
                    if (side != Side.front && side != Side.back) return clear;
                    if (from > math.min(y + 0.7, h - y + 0.3)) return clear;
                    return from < 0.6
                        ? shade(tilt < -20 ? c[2] : c[0], 0.74)
                        : shade(tilt < -20 ? c[2] : c[0], 1.1);
                  }, detail: 2),
                ],
              ),
          ],
        ),
      ];
    },
  ),
  Design(
    'squid_hat',
    CosmeticSlot.hat,
    names: [
      'Lantern Squid Hat',
      'Lantaarninktvismuts',
      'Bonnet calmar-lanterne',
      'Gorro de calamar linterna',
      '灯笼乌贼帽',
    ],
    looks: {
      // Skin, light.
      'teal': [0xFF1F8C8C, 0xFFA5FFC4],
      'violet': [0xFF6A3FB4, 0xFFFFA8F2],
      'coral': [0xFFD9523F, 0xFFFFE08A],
    },
    build: (s, c) {
      Paint hide(int seed) => (side, x, y, w, h) {
        final n = blotches(x, y, 2.6, seed + side.index);
        final fine = noise(x, y, seed + side.index);
        final tone = n < 0.3 ? 0.6 : (n < 0.62 ? 0.86 : 1.12);
        return shade(c[0], tone + fine * 0.12 - y / h * 0.1);
      };
      // Spots of light, small and large.
      int? spots(Side side, int x, int y) {
        for (var i = 0; i < 6; i++) {
          final sx = (noise(i, side.index, 3) * 13).floor();
          final sy = (noise(i, side.index, 9) * 13).floor() + 1;
          final size = i.isEven ? 2 : 1;
          if (x >= sx && x < sx + size && y >= sy && y < sy + size + 1) {
            return shade(c[1], y == sy ? 1.3 : 0.95);
          }
        }
        return null;
      }

      final body = layered(hide(2), (side, x, y, w, h) {
        if (side != Side.front) return null;
        // Two big eyes, wide apart.
        final from = x < w / 2 ? x - 1 : w - 2 - x;
        final row = y - (h - 7);
        if (from < 0 || from > 3 || row < 0 || row > 3) return null;
        if ((from == 0 || from == 3) && (row == 0 || row == 3)) return null;
        if (from == 1 && row == 1) return 0xFFFFFFFF;
        return row == 3 || from == 0 ? shade(c[1], 0.8) : 0xFF10202C;
      });
      CosmeticPart tentacle(int i) => CosmeticPart(
        pivot: const [0, 32, 0],
        turn: [0, i * 45.0 + 22.5, 0],
        parts: [
          CosmeticPart(
            pivot: const [0, 32, 4],
            turn: [6 + (i % 3) * 5, 0, 0],
            waves: [wave(MotionAxis.rx, 7, 3.4, i * 0.31)],
            cubes: [s.box(-0.9, 31.1, 3.4, 1.8, 1.5, 4, hide(12), detail: 1.6)],
            parts: [
              CosmeticPart(
                pivot: const [0, 32, 7.2],
                turn: [i.isEven ? 16 : -12, 0, 0],
                waves: [wave(MotionAxis.rx, 11, 3.4, i * 0.31 - 0.12)],
                cubes: [
                  s.box(-0.8, 31.2, 7.1, 1.6, 1.3, 1.8, hide(13), detail: 1.6),
                  s.box(
                    -0.95,
                    31.05,
                    8.7,
                    1.9,
                    1.6,
                    1.6,
                    light(c[1]),
                    detail: 1.6,
                    glow: true,
                  ),
                ],
              ),
            ],
          ),
        ],
      );
      return [
        CosmeticPart(
          bone: _head,
          pivot: const [0, 31, 0],
          turn: const [-3, 0, 0],
          waves: [wave(MotionAxis.rz, 1.6, 3.8)],
          cubes: [
            s.box(-4.6, 30.9, -4.6, 9.2, 2, 9.2, hide(5), detail: 1.6),
            s.box(-4.2, 32.6, -4.2, 8.4, 8, 8.4, body, detail: 1.7),
            s.box(-3.1, 40.6, -3.1, 6.2, 1.4, 6.2, hide(8), detail: 1.7),
            s.box(
              -4.2,
              32.6,
              -4.2,
              8.4,
              8,
              8.4,
              (side, x, y, w, h) =>
                  side == Side.front && y > h - 8 || side == Side.bottom
                  ? clear
                  : spots(side, x, y) ?? clear,
              grow: 0.05,
              detail: 1.7,
              glow: true,
            ),
          ],
          parts: [
            for (var i = 0; i < 8; i++) tentacle(i),
            // Fins at the top.
            ...s.pair(
              CosmeticPart(
                pivot: const [3, 41, 0],
                turn: const [0, 0, 14],
                waves: [wave(MotionAxis.rz, 9, 2.6)],
                cubes: [
                  s.box(3, 38.4, -0.2, 3, 4.4, 0.5, (side, x, y, w, h) {
                    if (side == Side.front || side == Side.back) {
                      final out = side == Side.front ? x : w - 1 - x;
                      if ((y - h * 0.45).abs() > (w - out) * 0.85) return clear;
                      return out > w - 3
                          ? shade(c[1], 0.9)
                          : hide(4)(side, x, y, w, h);
                    }
                    return clear;
                  }, detail: 2),
                ],
              ),
            ),
          ],
        ),
      ];
    },
  ),
  Design(
    'bunny_hood',
    CosmeticSlot.hat,
    names: [
      'Bunny Hood',
      'Konijnenkap',
      'Capuche lapin',
      'Capucha de conejo',
      '兔子兜帽',
    ],
    looks: {
      // Fur, inside of the ears.
      'brown': [0xFF9C846C, 0xFFE2CDBF],
      'white': [0xFFF1EDEE, 0xFFF7B4C6],
      'night': [0xFF3B3844, 0xFFB58AA6],
    },
    build: (s, c) {
      Paint pelt(int seed) => (side, x, y, w, h) {
        final n = blotches(x, y, 2, seed + side.index);
        final fine = noise(x, y, seed + side.index);
        final tone = side == Side.top ? 1.1 : 1.02 - y / h * 0.2;
        return shade(c[0], tone + (n < 0.3 ? -0.14 : 0) + (fine - 0.5) * 0.12);
      };
      Paint ear(int seed, {bool tip = false}) =>
          layered(pelt(seed), (side, x, y, w, h) {
            if (side != Side.front) return null;
            final top = tip ? 1 : 0;
            if (x == 0 || x == w - 1 || y < top) return null;
            return shade(c[1], 1.02 - (x == 1 ? 0.12 : 0) - y * 0.01);
          });
      return [
        CosmeticPart(
          bone: _head,
          cubes: [
            s.box(
              -4,
              24,
              -4,
              8,
              8,
              8,
              layered(pelt(3), (side, x, y, w, h) {
                if (side == Side.bottom) return clear;
                if (side != Side.front) return null;
                final rim = x == 0 || x == w - 1 || y <= 1 || y == h - 1;
                return rim ? null : clear;
              }),
              grow: 0.68,
              detail: 1.6,
            ),
            // A fluffy edge around the face.
            s.box(-4.9, 24, 4.3, 1.1, 7.4, 1, pelt(6), detail: 1.6),
            s.box(3.8, 24, 4.3, 1.1, 7.4, 1, pelt(7), detail: 1.6),
            s.box(-4.9, 31.2, 4.2, 9.8, 1.6, 1.2, pelt(8), detail: 1.6),
          ],
          parts: [
            CosmeticPart(
              pivot: const [-2.4, 32.4, -0.4],
              turn: const [-5, 0, 5],
              waves: [
                wave(MotionAxis.rx, 3.4, 3.1),
                wave(MotionAxis.rz, 2, 4.3),
              ],
              cubes: [
                s.box(
                  -3.8,
                  32.4,
                  -1.1,
                  2.8,
                  8.6,
                  1.4,
                  ear(11, tip: true),
                  detail: 1.6,
                ),
              ],
            ),
            // This one never stays up.
            CosmeticPart(
              pivot: const [2.4, 32.4, -0.4],
              turn: const [-3, 0, -8],
              waves: [
                wave(MotionAxis.rx, 3, 3.4, 0.3),
                wave(MotionAxis.rz, 2, 4.7, 0.2),
              ],
              cubes: [s.box(1, 32.4, -1.1, 2.8, 5, 1.4, ear(12), detail: 1.6)],
              parts: [
                CosmeticPart(
                  pivot: const [2.4, 37.3, 0.2],
                  turn: const [58, 0, 0],
                  waves: [wave(MotionAxis.rx, 7, 2.6, 0.4)],
                  cubes: [
                    s.box(
                      1.05,
                      37,
                      -1.05,
                      2.7,
                      4,
                      1.3,
                      ear(13, tip: true),
                      detail: 1.6,
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ];
    },
  ),
  Design(
    'llama_hat',
    CosmeticSlot.hat,
    names: [
      'Caravan Llama Hat',
      'Karavaanlamamuts',
      'Bonnet lama de caravane',
      'Gorro de llama de caravana',
      '商队羊驼帽',
    ],
    looks: {
      // Wool, blanket, its stripes, tassels, baskets.
      'cream': [0xFFE9DABB, 0xFF3A62AB, 0xFFF0AE22, 0xFF9E1B14, 0xFFA8641F],
      'brown': [0xFF9A6B45, 0xFFB5323A, 0xFFF3DFA6, 0xFF2F7F6A, 0xFF6A4326],
      'grey': [0xFFC4C6CF, 0xFF7E4BB0, 0xFF7FE0D0, 0xFFF08FB4, 0xFF7C5B3C],
    },
    build: (s, c) {
      final wool = fur(c[0], seed: 5);
      // Bands of diamonds, all the way over the head.
      int woven(int along, int row) {
        final band = row % 7;
        if (band == 0) return c[3];
        if (band == 1 || band == 6) return c[2];
        final near = (along % 6 - 3).abs() + (band - 3.5).abs();
        if (near < 1.6) return c[2];
        return near < 2.7 ? c[3] : c[1];
      }

      Paint wicker() => (side, x, y, w, h) {
        if (side == Side.top) {
          final rim = x == 0 || y == 0 || x == w - 1 || y == h - 1;
          return shade(c[4], rim ? 1.22 : 0.92 + (x + y) % 2 * 0.1);
        }
        if (y == 1) return shade(c[4], 0.6);
        if (side == Side.front && (x - (w - 1) / 2).abs() < 1 && y == 2) {
          return shade(c[2], 1.1);
        }
        return shade(c[4], ((x ~/ 2 + y).isEven ? 1.06 : 0.82) - y * 0.02);
      };
      return [
        CosmeticPart(
          bone: _head,
          cubes: [
            s.box(
              -4,
              26,
              -4,
              8,
              6,
              8,
              (side, x, y, w, h) {
                if (side == Side.front || side == Side.bottom) return clear;
                if (side == Side.top) {
                  return cloth(woven(x, y), grain: 0.04)(side, x, y, w, h);
                }
                // Threads hang from the edge.
                if (y >= h - 2) return x.isEven ? c[3] : clear;
                return cloth(woven(x, y + 2), grain: 0.04)(side, x, y, w, h);
              },
              grow: 0.76,
              detail: 1.7,
            ),
            // The llama looks out over your eyes.
            s.box(
              -4.5,
              29.1,
              3.5,
              9,
              4.6,
              2.2,
              layered(wool, (side, x, y, w, h) {
                if (side != Side.front) return null;
                final from = x < w / 2 ? x : w - 1 - x;
                if (y == 3 && from >= 1 && from <= 4) return shade(c[0], 0.7);
                if (y >= 4 && y <= 5 && from >= 2 && from <= 3) {
                  return y == 4 && from == 2 ? 0xFFFFFFFF : 0xFF241A20;
                }
                return null;
              }),
              detail: 1.9,
            ),
            s.box(
              -1.8,
              28.9,
              5.5,
              3.6,
              2.7,
              2.2,
              layered(cloth(shade(c[0], 1.12), grain: 0.03), (
                side,
                x,
                y,
                w,
                h,
              ) {
                if (side != Side.front) return null;
                final from = x < w / 2 ? x : w - 1 - x;
                if (y == 1 && from == 1) return 0xFF4A3230;
                if (y == 3 && from > 0) return shade(c[0], 0.55);
                return y < 2 && from > 1 ? shade(c[0], 0.78) : null;
              }),
              detail: 1.9,
            ),
            // Curls on its forehead.
            s.box(
              -2.4,
              33.2,
              3.2,
              4.8,
              1.3,
              2.2,
              fur(shade(c[0], 1.1), seed: 9),
              detail: 1.8,
            ),
          ],
          parts: [
            ...s.pair(
              CosmeticPart(
                pivot: const [3.4, 33.2, 4],
                turn: const [0, 0, -16],
                waves: [wave(MotionAxis.rz, 5, 2.7)],
                cubes: [
                  s.box(
                    2.7,
                    33,
                    3.6,
                    1.5,
                    2.8,
                    1,
                    layered(
                      wool,
                      (side, x, y, w, h) =>
                          side == Side.front && x > 0 && x < w - 1 && y > 0
                          ? 0xFFDCA79C
                          : null,
                    ),
                    detail: 2,
                  ),
                ],
              ),
            ),
            ...s.pair(
              CosmeticPart(
                cubes: [
                  s.box(0.6, 32.6, -3.8, 3.8, 3, 4.6, wicker(), detail: 1.9),
                ],
              ),
            ),
            ...s.pair(
              CosmeticPart(
                pivot: const [5, 27.6, 1.6],
                waves: [
                  wave(MotionAxis.rx, 9, 2.4),
                  wave(MotionAxis.rz, 4, 3.3),
                ],
                cubes: [
                  s.box(4.75, 24.4, 1.1, 0.9, 2.9, 0.9, (side, x, y, w, h) {
                    if (y == 0) return c[2];
                    return shade(c[3], x.isEven ? 1.1 : 0.86);
                  }, detail: 2),
                ],
              ),
            ),
          ],
        ),
      ];
    },
  ),
  Design(
    'canopy_wings',
    CosmeticSlot.wings,
    names: [
      'Canopy Wings',
      'Bladerdakvleugels',
      'Ailes de feuillage',
      'Alas de follaje',
      '林冠之翼',
    ],
    looks: {
      // Leaves, bark, petals, heart.
      'summer': [0xFF5E8F30, 0xFF6A431A, 0xFFF08422, 0xFFFFE46A],
      'autumn': [0xFFC7622A, 0xFF4F3222, 0xFFF7C23A, 0xFFFFF6C0],
      'blossom': [0xFFEC8FBC, 0xFF5B3A3E, 0xFF9AF0D8, 0xFFFFFFFF],
    },
    build: (s, c) {
      final tones = leafTones(c[0]);
      final shadow = [for (final tone in tones) shade(tone, 0.76)];
      // Where a flower opens, in texels of the wing.
      CosmeticPart flower(double x, double y, double size, double at) {
        final px = 0.8 + x / 2, py = 24 - y / 2;
        return CosmeticPart(
          pivot: [px, py + size / 2, -2.9],
          waves: [wave(MotionAxis.rz, 6, 3.1, at)],
          cubes: [
            s.box(
              px - size / 2,
              py - size / 2,
              -3.4,
              size,
              size,
              1,
              _bloom(c[2], c[3]),
              detail: 2,
              glow: true,
            ),
          ],
        );
      }

      return s.pair(
        CosmeticPart(
          bone: AvatarBone.body,
          pivot: const [0.8, 19, -2.9],
          turn: const [0, 26, 9],
          waves: [wave(MotionAxis.ry, 11, 3), wave(MotionAxis.rz, 3, 3, 0.2)],
          cubes: [
            s.box(0.8, 6, -2.9, 19, 18, 0, _canopy(tones, c[1]), detail: 2),
          ],
          parts: [
            // A second layer that comes along a little later.
            CosmeticPart(
              pivot: const [0.8, 19, -2.6],
              turn: const [0, -6, -7],
              waves: [wave(MotionAxis.ry, 4, 3, 0.85)],
              cubes: [
                s.box(
                  0.8,
                  6,
                  -2.5,
                  19,
                  18,
                  0,
                  _canopy(shadow, c[1], twigs: false, seed: 30),
                  detail: 2,
                ),
              ],
            ),
            flower(14, 14, 3, 0),
            flower(27, 21, 2.5, 0.3),
            flower(7, 21, 2, 0.6),
            flower(32, 12, 2, 0.8),
          ],
        ),
      );
    },
  ),
];
