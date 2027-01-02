import 'dart:math' as math;

import 'package:luma/features/plugins/installed/minecraft_launcher/logic/wardrobe/cosmetics.dart';

import 'studio.dart';

const _head = AvatarBone.head;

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

/// A ripe berry: round by its light, with a leafy cap where the stalk is.
Paint _berry(int skin, int shine, List<int> leaves) => (side, x, y, w, h) {
  if (side == Side.top) return leaves[(x + y).isEven ? 3 : 2];
  if (side == Side.bottom) return shade(skin, 0.6);
  if (y == 0) return x.isEven ? leaves[2] : shade(skin, 0.86);
  if (x == 1 && y == 1) return mix(skin, shine, 0.8);
  if (y == h - 1) return shade(skin, x == w - 1 ? 0.62 : 0.76);
  return shade(skin, x == w - 1 ? 0.84 : 1.04);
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
        shade(c[0], 0.5),
        shade(c[0], 0.86),
        mix(c[0], 0xFFC8FF8C, 0.14),
        mix(c[0], 0xFFC8FF8C, 0.42),
        c[1],
      ];
      // Leaves two texels long, lying either way.
      int leaf(int x, int y, int seed) {
        final along = noise(x ~/ 3, y ~/ 3, seed) > 0.5;
        final n = noise(along ? x ~/ 2 : x, along ? y : y ~/ 2, seed + 1);
        return n < 0.2
            ? tones[0]
            : n < 0.45
            ? tones[1]
            : n < 0.7
            ? tones[2]
            : n < 0.88
            ? tones[3]
            : tones[4];
      }

      return [
        CosmeticPart(
          bone: _head,
          cubes: [
            s.box(-5, 30.6, -5, 10, 2.7, 10, (side, x, y, w, h) {
              if (side == Side.top) return leaf(x, y, 3);
              if (side == Side.bottom) return clear;
              if (y == h - 1) return shade(c[2], x.isEven ? 1 : 0.86);
              final n = noise(girth(side, x, w, w), y, 5);
              return n > 0.86 ? tones[4] : tones[n < 0.4 ? 1 : 2 + y % 2];
            }),
            // The brim is nothing but leaves, so its edge is not straight.
            s.box(-8, 30.4, -8, 16, 0.4, 16, (side, x, y, w, h) {
              if (side != Side.top && side != Side.bottom) return clear;
              final dx = math.max(x, w - 1 - x) - w ~/ 2;
              final dy = math.max(y, h - 1 - y) - h ~/ 2;
              final far = math.max(dx, dy), near = math.min(dx, dy);
              if (far == 7 && (x + y).isEven) return clear;
              if (far == 7 && near > 4 || near == 6 && (x + y).isOdd) {
                return clear;
              }
              return leaf(x, side == Side.top ? y : h - 1 - y, 9);
            }),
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
      final key = {
        'g': shade(c[0], 0.72),
        'G': c[0],
        'L': mix(c[0], 0xFFC8D020, 0.28),
        'b': shade(c[1], 0.72),
        'B': c[1],
      };
      // High over the forehead, low at the temples.
      const front = [
        '....LG..',
        '..LgLG..',
        'gbGLb..G',
        'g......L',
        '........',
      ];
      const right = [
        'g.......',
        'GgGbBg.g',
        'gLgGbLgG',
        'LG.gLgGg',
        'g...G..L',
      ];
      const left = ['.......G', 'gGLgbGgL', 'GgBbgLGg', 'LgG.Lg.G', '.G...g..'];
      const back = ['..gG....', 'GgLGgbgG', 'gBbgLGgL', 'Lg.G..Gg', '...g....'];
      final flame = {'o': shade(c[2], 0.72), 'O': c[2], 'y': c[3], 's': c[1]};
      return [
        CosmeticPart(
          bone: _head,
          cubes: [
            s.box(
              -4,
              26.9,
              -4,
              8,
              5,
              8,
              drawn(
                const {
                  Side.front: front,
                  Side.right: right,
                  Side.left: left,
                  Side.back: back,
                },
                key,
                (side, x, y, w, h) => clear,
              ),
              grow: 0.72,
            ),
          ],
          parts: [
            // The flower at the temple hangs down and gives light.
            CosmeticPart(
              pivot: const [-5, 30, 0.5],
              waves: [wave(MotionAxis.rx, 6, 3.2)],
              cubes: [
                s.box(
                  -5.38,
                  25,
                  -1,
                  0.7,
                  5,
                  3,
                  (side, x, y, w, h) => side == Side.right || side == Side.left
                      ? drawing(
                              const ['.o.', '.y.', 'oyO', 'OOO', '.oo'],
                              flame,
                              x,
                              y,
                            ) ??
                            clear
                      : clear,
                  glow: true,
                ),
              ],
            ),
            // One more stands up at the back.
            CosmeticPart(
              pivot: const [2.6, 31.6, -4.4],
              turn: const [-6, 0, -8],
              waves: [wave(MotionAxis.rz, 4, 2.9)],
              cubes: [
                s.box(
                  1.8,
                  31.4,
                  -4.6,
                  2,
                  2,
                  0.5,
                  (side, x, y, w, h) => flame[y == 0 && x == 0 ? 'O' : 'o']!,
                  glow: true,
                ),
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
      final skin = [
        shade(c[0], 0.5),
        shade(c[0], 0.82),
        mix(c[0], c[1], 0.2),
        mix(c[0], c[1], 0.36),
      ];
      final key = {
        'k': skin[0],
        'd': skin[1],
        's': skin[2],
        'l': skin[3],
        'm': c[1],
        'c': mix(c[0], c[1], 0.55),
      };
      const front = [
        'dsslllssls',
        'ssllssslll',
        'kkkslllkks',
        'mmsslsldmm',
        'mmdslssdmm',
        'mmslssdsmm',
        'ccsdssslcc',
        'sdssdsssds',
        'dssdssdssd',
        'sdssssdssd',
      ];
      const right = [
        'dmmddsdsdd',
        'kmmdsddkds',
        'ddsdkddsds',
        'kddsddsskk',
        'dkdddsdsdd',
        'ddkdmdsdds',
        'kddkmddsds',
        'kkddddsdsd',
        'dkkdddddds',
        'kdkddkdsdd',
      ];
      const left = [
        'sdsdsddmmd',
        'dsddkddmmk',
        'ssdsddsdkd',
        'kkssddsddk',
        'ddmdsdddkd',
        'sdmddsddkd',
        'dsddsdkddk',
        'ddsdsdddkk',
        'sddddddkkd',
        'dsdkddkdkd',
      ];
      final glowing = {key['m'], key['c']};
      final hide = drawn(
        const {Side.front: front, Side.right: right, Side.left: left},
        key,
        patches([skin[0], skin[1], skin[2], skin[2]], seed: 4),
      );
      CosmeticPart tentacle(int i) => CosmeticPart(
        pivot: const [0, 32, 0],
        turn: [0, i * 45.0 + 20, 0],
        parts: [
          CosmeticPart(
            pivot: const [0, 32, 4],
            turn: [6.0 + (i % 3) * 3, 0, 0],
            waves: [wave(MotionAxis.rx, 6, 3.4, i * 0.31)],
            cubes: [
              s.box(-1.3, 31, 3.6, 2.6, 1.6, 5.4, (side, x, y, w, h) {
                final out = switch (side) {
                  Side.top => y,
                  Side.bottom => h - 1 - y,
                  Side.left => w - 1 - x,
                  _ => x,
                };
                return skin[(out ~/ 2 + 1).clamp(0, 3)];
              }),
              s.box(
                -1.3,
                31,
                9,
                2.6,
                1.6,
                2,
                (side, x, y, w, h) =>
                    side == Side.front || side == Side.top && y == 1
                    ? c[1]
                    : mix(c[0], c[1], 0.75),
                glow: true,
              ),
            ],
          ),
        ],
      );
      return [
        CosmeticPart(
          bone: _head,
          cubes: [
            s.box(-5, 31.4, -5, 10, 10, 10, hide),
            s.box(
              -5,
              31.4,
              -5,
              10,
              10,
              10,
              (side, x, y, w, h) {
                final color = hide(side, x, y, w, h);
                return glowing.contains(color) ? color : clear;
              },
              grow: 0.04,
              glow: true,
            ),
          ],
          parts: [for (var i = 0; i < 8; i++) tentacle(i)],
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
      final pelt = [
        mix(c[0], 0xFF5A4228, 0.4),
        mix(c[0], 0xFF5A4228, 0.2),
        c[0],
        mix(c[0], c[1], 0.1),
        mix(c[0], c[1], 0.22),
      ];
      Paint fluff(int seed) => (side, x, y, w, h) {
        final n = noise(x, y, seed + side.index * 5);
        if (side == Side.top) return pelt[n > 0.8 ? 1 : 3];
        // Darker spots towards the bottom.
        final low = h < 3 ? 0.0 : y / (h - 1);
        if (n < 0.1 + low * 0.18) return pelt[low > 0.8 ? 0 : 1];
        return pelt[n > 0.88 ? 4 : 2];
      };
      final inside = [
        c[1],
        mix(c[1], 0xFFFFFFFF, 0.3),
        mix(c[1], 0xFFFFFFFF, 0.42),
      ];
      CosmeticPart ear(double x, bool left) => CosmeticPart(
        pivot: [x + 1.5, 32.4, -0.4],
        turn: [0, 0, left ? -2 : 2],
        waves: [
          wave(MotionAxis.rx, 3, 3.1, left ? 0.3 : 0),
          wave(MotionAxis.rz, 1.6, 4.3, left ? 0.2 : 0),
        ],
        cubes: [
          s.box(
            x,
            32.4,
            -1.4,
            3,
            9,
            2,
            layered(fluff(left ? 12 : 11), (side, x, y, w, h) {
              if (side != Side.front || y == 0) return null;
              if (y == h - 1) return x == 0 ? null : inside[0];
              if (x == (left ? 2 : 0)) return null;
              return inside[noise(x, y, 3) > 0.75 ? 0 : 1 + y % 5 ~/ 4];
            }),
          ),
        ],
      );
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
              layered(fluff(3), (side, x, y, w, h) {
                if (side == Side.bottom) return clear;
                if (side != Side.front) return null;
                final rim = x == 0 || x == w - 1 || y == 0 || y == h - 1;
                return rim ? null : clear;
              }),
              grow: 0.72,
            ),
          ],
          parts: [ear(-3.9, false), ear(0.9, true)],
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
      final key = {
        'w': c[0],
        'W': mix(c[0], 0xFFFFFFFF, 0.24),
        'v': shade(c[0], 0.84),
        'n': mix(c[0], 0xFF6A3E1C, 0.55),
        'p': mix(c[0], 0xFFC07850, 0.42),
        'k': 0xFF241C1C,
        'b': c[1],
        'B': shade(c[1], 0.7),
        'y': c[2],
        'Y': shade(c[2], 0.8),
        'r': c[3],
        'R': shade(c[3], 0.6),
        'o': mix(c[2], c[4], 0.6),
      };
      // The llama looks out over your eyes, its cheeks down beside them.
      const face = [
        'WwwwwwwW',
        'wwwwwwww',
        'wnnwwnnw',
        'wkwwwwkw',
        'wwwwwwww',
        'w......w',
        'p......p',
        '........',
      ];
      // A blanket for the caravan, from the back of the head to the front.
      const right = [
        'yYboBbob',
        'rRyoBBob',
        'BYyobBBo',
        'yBoYbByo',
        'oywobByo',
        'wpw.BbB.',
        'wwp.yYo.',
        '.w..Rrr.',
      ];
      const top = [
        'ybbyybby',
        'boYrrYob',
        'oooooooo',
        'bBbbbbBb',
        'oyooooyo',
        'bbBbbBbb',
        'oooooooo',
        'bbbbbbbb',
      ];
      const back = [
        'ybYbbYby',
        'rRrrrrRr',
        'YBybbyBY',
        'yoByyBoy',
        'owwyywwo',
        'wpwwwwpw',
        'wwpwwpww',
        '.w.ww.w.',
      ];
      Paint bag() => (side, x, y, w, h) {
        if (side == Side.top) return mix(c[4], c[2], 0.1);
        if (side == Side.front && x == w ~/ 2 && y > 0) {
          return shade(c[4], 0.7);
        }
        return shade(c[4], (x + side.index).isEven ? 0.94 : 0.86);
      };
      return [
        CosmeticPart(
          bone: _head,
          cubes: [
            s.box(-4, 24, -4, 8, 8, 8, (side, x, y, w, h) {
              final (rows, at) = switch (side) {
                Side.right => (right, x),
                Side.left => (right, w - 1 - x),
                Side.top => (top, x),
                Side.back => (back, x),
                _ => (const <String>[], x),
              };
              return drawing(rows, key, at, y) ?? clear;
            }, grow: 0.74),
            s.box(
              -4,
              24,
              3.9,
              8,
              8,
              0.7,
              drawn(const {Side.front: face}, key, (side, x, y, w, h) {
                if (side == Side.bottom || side == Side.front) return clear;
                if (side == Side.back) {
                  return drawing(face, key, w - 1 - x, y) == null
                      ? clear
                      : key['v']!;
                }
                if (y > 6) return clear;
                return side == Side.top ? key['w']! : key['v']!;
              }),
              grow: 0.78,
            ),
            s.box(
              -2,
              27.4,
              5.2,
              4,
              2.6,
              3,
              drawn(
                const {
                  Side.front: ['kWWk', 'WnnW', 'wnnW'],
                },
                key,
                (side, x, y, w, h) => side == Side.top ? key['w']! : key['v']!,
              ),
            ),
          ],
          parts: [
            ...s.pair(
              CosmeticPart(cubes: [s.box(0.7, 32.6, -1.6, 3.4, 3, 3, bag())]),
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
      // Leaves, bark, berries, the light on them.
      'summer': [0xFF5E8F30, 0xFF6A431A, 0xFFF08422, 0xFFFFE46A],
      'autumn': [0xFFC7622A, 0xFF4F3222, 0xFFF7C23A, 0xFFFFF6C0],
      'blossom': [0xFFEC8FBC, 0xFF5B3A3E, 0xFF9AF0D8, 0xFFFFFFFF],
    },
    build: (s, c) {
      final tones = leafTones(c[0]);
      final shadow = [for (final tone in tones) shade(tone, 0.76)];
      // Berries on their stalks, from a place on the wing in texels. Each has
      // how far it is to the side, how long its stalk is and its size.
      CosmeticPart bunch(
        double x,
        double y,
        double at,
        List<(double, double, double)> hanging,
      ) {
        final px = 0.8 + x / 2, py = 24 - y / 2;
        return CosmeticPart(
          pivot: [px, py, -2.9],
          waves: [wave(MotionAxis.rz, 6, 3.1, at)],
          cubes: [
            for (final (aside, stalk, size) in hanging) ...[
              s.box(
                px + aside - 0.25,
                py - stalk,
                -3.15,
                0.5,
                stalk,
                0.5,
                cloth(shade(c[1], 1.1)),
                detail: 2,
              ),
              s.box(
                px + aside - size / 2,
                py - stalk - size,
                -2.9 - size / 2,
                size,
                size,
                size,
                _berry(c[2], c[3], tones),
                detail: 2,
              ),
            ],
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
            bunch(14, 12, 0, const [
              (-1.1, 1, 2),
              (1, 1.5, 1.5),
              (0.1, 3.05, 1.5),
            ]),
            bunch(27, 16, 0.3, const [(-0.8, 1, 1.5), (0.8, 2, 1.5)]),
            bunch(6, 19, 0.6, const [(0, 1, 1.5)]),
            bunch(33, 10, 0.8, const [(0, 1, 1.5)]),
          ],
        ),
      );
    },
  ),
];
