import 'dart:math' as math;

import 'package:luma/features/plugins/installed/minecraft_launcher/logic/wardrobe/cosmetics.dart';

import 'studio.dart';

const _body = AvatarBone.body;
const _arm = AvatarBone.leftArm;
const _leg = AvatarBone.leftLeg;

/// A vest or shirt around the body, open in front where [open] is above 0:
/// how many texels are left out on each side of the middle in row [y].
Paint _open(Paint paint, double Function(int y, int h) open, int edge) =>
    layered(paint, (side, x, y, w, h) {
      if (side == Side.bottom) return clear;
      if (side != Side.front) return null;
      final from = (x + 0.5 - w / 2).abs();
      final gap = open(y, h);
      if (from < gap) return clear;
      return from < gap + 1 ? edge : null;
    });

/// A box around one leg. It stops at the other leg, so the two are never in
/// the same spot.
CosmeticCube _legging(
  Studio s,
  bool left,
  double y,
  double h,
  Paint paint, {
  double grow = 0.44,
  double detail = 2,
  bool glow = false,
}) => s.box(
  left ? grow - 0.04 : -4,
  y,
  -2,
  4.04 - grow,
  h,
  4,
  paint,
  grow: grow,
  detail: detail,
  glow: glow,
);

/// Both legs, each with a look of its own.
List<CosmeticPart> _legs(
  CosmeticPart Function(AvatarBone bone, bool left) leg,
) => [leg(_leg, true), leg(AvatarBone.rightLeg, false)];

final wildClothes = [
  Design(
    'voidfire_sweater',
    CosmeticSlot.top,
    names: [
      'Voidfire Sweater',
      'Leegtevuurtrui',
      'Pull de feu du néant',
      'Suéter de fuego del vacío',
      '虚空之火毛衣',
    ],
    looks: {
      // Flame, its heart, its tips, its edge, wool, wool at the hem.
      'magenta': [
        0xFFF02BEF,
        0xFFFF85F4,
        0xFFFFCDFA,
        0xFF9A1BD6,
        0xFF474E82,
        0xFF2A1149,
      ],
      'soul': [
        0xFF16B4DE,
        0xFF74E6F6,
        0xFFD6FBFF,
        0xFF1C66B4,
        0xFF46546A,
        0xFF10243A,
      ],
      'ember': [
        0xFFF26A1B,
        0xFFFFAF3C,
        0xFFFFEDA0,
        0xFFB52B14,
        0xFF564852,
        0xFF25121C,
      ],
    },
    build: (s, c) {
      const night = 0xFF130A20;
      Paint wool(double from, double to) => (side, x, y, w, h) {
        final down = h <= 1 ? 0.0 : y / (h - 1);
        final step = ((from + (to - from) * down) * 6).round() / 6;
        final base = side == Side.top ? c[4] : mix(c[4], c[5], step);
        return knit(base, seed: 4)(side, x, y, w, h);
      };
      // Tongues of fire that stand on the bottom row.
      Paint fire(List<int> tongues) => (side, x, y, w, h) {
        if (!around.contains(side)) return clear;
        final a = girth(side, x, w, w);
        final tall = tongues[a % tongues.length];
        final up = h - 1 - y;
        if (up >= tall) return clear;
        if (up == 0) return a % 3 == 0 ? c[1] : c[0];
        if (up == tall - 1) return tall > 4 ? c[1] : c[0];
        return noise(a, y, 2) > 0.45 ? c[2] : c[1];
      };
      const ring = [
        '....b..........b....',
        '....a...........a...',
        '...ba..b.......ab...',
        '...aa..a......baa.b.',
        '.b.aab.ab....baam.a.',
        '.a.maab......aamm.a.',
        '.aammab..*...bamaab.',
        '.maamm........mmaam.',
        '.mbam....*.....mabm.',
        '.mbmd..........dmbm.',
        '.mamd.......*..dmam.',
        '.dmmd...*......dmmd.',
        '..dmmd........dmmd..',
        '..ddmmdd....ddmmdd..',
        '....ddmmmmmmmmdd....',
        '......dddddddd......',
      ];
      final key = {'a': c[1], 'b': c[2], 'm': c[0], 'd': c[3], '*': c[2]};
      int? burning(int x, int y) => drawing(ring, key, x, y - 6);
      return [
        CosmeticPart(
          bone: _body,
          cubes: [
            s.box(
              -4,
              12,
              -2,
              8,
              12,
              4,
              layered(wool(0, 1), (side, x, y, w, h) {
                if (side == Side.bottom) return shade(c[5], 0.6);
                if (side != Side.front && side != Side.back) return null;
                // Inside the ring of fire there is nothing at all.
                final row = y - 6;
                if (row < 0 || row >= ring.length) return null;
                final dx = (x + 0.5 - w / 2) / 6.6, dy = (row - 8.0) / 6.4;
                return dx * dx + dy * dy < 1 && row > 3 ? night : null;
              }),
              grow: 0.55,
              detail: 2.5,
            ),
            s.box(
              -4,
              12,
              -2,
              8,
              12,
              4,
              (side, x, y, w, h) => side == Side.front || side == Side.back
                  ? burning(x, y) ?? clear
                  : clear,
              grow: 0.62,
              detail: 2.5,
              glow: true,
            ),
            // A collar with a spark at the throat.
            s.box(-3.4, 23.2, -2.9, 6.8, 1.6, 5.8, knit(shade(c[4], 0.8))),
            s.box(
              -0.8,
              22.2,
              2.7,
              1.6,
              1.6,
              0.5,
              light(c[0]),
              detail: 2,
              glow: true,
            ),
          ],
        ),
        ...s.pair(
          CosmeticPart(
            bone: _arm,
            cubes: [
              s.box(
                4,
                13.6,
                -2,
                4,
                10.4,
                4,
                layered(
                  wool(0, 0.7),
                  (side, x, y, w, h) =>
                      around.contains(side) && y > h * 0.56 && y < h - 1
                      ? shade(mix(c[5], night, 0.55), 1.05 - (y % 3) * 0.12)
                      : null,
                ),
                grow: 0.5,
                detail: 1.5,
              ),
              s.box(
                4,
                17.4,
                -2,
                4,
                4.6,
                4,
                fire(const [3, 6, 8, 5, 2, 4, 7, 9, 5, 3, 2, 5]),
                grow: 0.62,
                detail: 2,
                glow: true,
              ),
            ],
          ),
        ),
      ];
    },
  ),
  Design(
    'grotto_top',
    CosmeticSlot.top,
    names: [
      'Hidden Grotto Top',
      'Verborgen-grottop',
      'Haut grotte secrète',
      'Top de gruta secreta',
      '秘境洞窟上衣',
    ],
    looks: {
      // Leaves, berries, rock, water, foam, the one who lives there, its gills.
      'lush': [
        0xFF4C8A33,
        0xFFF9B233,
        0xFF565B58,
        0xFF3B8DEB,
        0xFFA9E4FF,
        0xFFFBC3E2,
        0xFFD13C83,
      ],
      'azalea': [
        0xFFDE6FA8,
        0xFFFFE27A,
        0xFF6A5F68,
        0xFF36B8C4,
        0xFFC4FBF4,
        0xFFF7EBD2,
        0xFFE8864A,
      ],
      'moonlit': [
        0xFF2F8C86,
        0xFF7CF4E0,
        0xFF3C3F58,
        0xFF5A55D6,
        0xFFC7C2FF,
        0xFFF5D35E,
        0xFFD9862B,
      ],
    },
    build: (s, c) {
      final leaves = leafTones(c[0]);
      final rock = [
        for (final t in const [0.6, 0.78, 0.92, 1.08]) shade(c[2], t),
      ];
      const w = 16, h = 24, d = 8;
      int water(int a, int y) => oneOf([
        shade(c[3], 0.8),
        c[3],
        shade(c[3], 1.18),
        c[4],
      ], noise(a, y ~/ 3, 8) * 0.8 + (a.isEven ? 0.1 : 0));
      final wall = whole(w, h, d, (side, x, y, z) {
        if (side == Side.bottom) return clear;
        if (side == Side.top) return oneOf(leaves, noise(x, z, 3));
        final front = side == Side.front;
        // The stream comes down on the left, fills the pool and runs over on
        // the right.
        if (front && y < 14 && x >= 10 && x <= 12) {
          return shade(water(x, y), 0.72 + y * 0.02);
        }
        final hem = 20 + noise((front ? x : x + z + 40) ~/ 2, 1, 6) * 5;
        if (front && y >= 13) {
          if (y == 13) return c[4];
          if (y < 16) return water(x, y + 3);
          if (x <= 6) return x == 0 ? shade(c[3], 0.8) : water(x, y);
        }
        if (y > hem - (x.isOdd ? 1 : 0)) return clear;
        if (y >= 16) return oneOf(leaves, noise(x + z * 3, y, 12) * 0.86);
        return shade(
          oneOf(rock, noise((x + z) ~/ 2, y ~/ 2, 4)),
          0.94 + noise(x + z, y, 9) * 0.12,
        );
      });
      return [
        CosmeticPart(
          bone: _body,
          cubes: [
            s.box(-4, 12, -2, 8, 12, 4, wall, grow: 0.5, detail: 2),
            s.box(
              -4,
              12,
              -2,
              8,
              12,
              4,
              layered(
                vines(leaves, w, d, least: 3, most: 12, seed: 2),
                (side, x, y, w, h) =>
                    side == Side.front && x >= 10 && x <= 12 && y > 1
                    ? clear
                    : null,
              ),
              grow: 0.6,
              detail: 2,
            ),
            s.box(
              -4,
              12,
              -2,
              8,
              12,
              4,
              berries(c[1], w, d, least: 3, most: 12, seed: 2),
              grow: 0.68,
              detail: 2,
              glow: true,
            ),
            // The edge of the pool.
            s.box(
              -4.3,
              16.6,
              2.5,
              8.6,
              1,
              0.8,
              (side, x, y, w, h) =>
                  shade(c[4], side == Side.top ? 1 : 0.86 + (x % 3) * 0.06),
              detail: 1.5,
            ),
          ],
          parts: [
            // Someone looks over it.
            CosmeticPart(
              pivot: const [-0.9, 17, 2.8],
              waves: [
                wave(MotionAxis.py, 0.3, 2.8),
                wave(MotionAxis.rz, 5, 4.6),
              ],
              cubes: [
                s.box(-2.7, 17.1, 2.6, 3.6, 2.2, 1.4, (side, x, y, w, h) {
                  if (side == Side.front) {
                    if (y == 2 && (x == 1 || x == w - 2)) return 0xFF2A1B2C;
                    if (y == 3 && x > 2 && x < w - 3) return shade(c[6], 0.9);
                    if (y == 3 && (x == 0 || x == w - 1)) {
                      return mix(c[5], c[6], 0.4);
                    }
                  }
                  return shade(c[5], side == Side.top ? 1.08 : 1.02 - y * 0.03);
                }, detail: 2.2),
                for (final x in const [-3.3, 0.9])
                  for (var i = 0; i < 2; i++)
                    s.box(
                      x + (x > 0 ? 0.0 : -0.1),
                      17.5 + i * 1.1,
                      3,
                      0.7,
                      0.6,
                      0.5,
                      (side, x, y, w, h) => shade(c[6], i == 0 ? 0.92 : 1.12),
                    ),
                s.box(-1.3, 19.3, 3, 0.7, 0.7, 0.5, (side, x, y, w, h) => c[6]),
              ],
            ),
          ],
        ),
        ...s.pair(
          CosmeticPart(
            bone: _arm,
            cubes: [
              s.box(
                4,
                14,
                -2,
                4,
                10,
                4,
                vines(leaves, 8, 8, least: 6, most: 17, seed: 7),
                grow: 0.45,
                detail: 2,
              ),
              s.box(
                4,
                14,
                -2,
                4,
                10,
                4,
                berries(c[1], 8, 8, least: 6, most: 17, seed: 7),
                grow: 0.55,
                detail: 2,
                glow: true,
              ),
            ],
          ),
        ),
      ];
    },
  ),
  Design(
    'little_world_sweater',
    CosmeticSlot.top,
    names: [
      'Little World Sweater',
      'Kleine-wereldtrui',
      'Pull petit monde',
      'Suéter pequeño mundo',
      '小小世界毛衣',
    ],
    looks: {
      // Sky, sky at the horizon, clouds, sea, sand, grass, earth, stone, lava.
      'day': [
        0xFF8FC4FB,
        0xFFCBE8FF,
        0xFFFFFFFF,
        0xFF2C48C9,
        0xFFE5D59A,
        0xFF63B53B,
        0xFF8A5A3A,
        0xFF77777C,
        0xFFF8761B,
      ],
      'sunset': [
        0xFF7B5BA8,
        0xFFF9A267,
        0xFFFFD9C2,
        0xFF6A3B8C,
        0xFFEBC08A,
        0xFF6E8E3C,
        0xFF6E4038,
        0xFF5F5468,
        0xFFFF5A2A,
      ],
      'night': [
        0xFF141B45,
        0xFF36539A,
        0xFF8494C8,
        0xFF15246E,
        0xFFA59C82,
        0xFF2F6A46,
        0xFF4D3A3E,
        0xFF44485C,
        0xFFFFA031,
      ],
    },
    build: (s, c) {
      const sea = 17.6;
      final starry = c[0] & 0xFF < 0x80;

      /// The ground's height, [x] from the wearer's right hand to their left.
      double ground(double x, double z) {
        final rough = blotches(x * 2 + 40, z * 2, 3, 5) * 1.6;
        if (x < -0.5) return 14.2 + rough * 0.6;
        final terrace = ((x + 0.5) / 1.6).floor() * 1.45;
        return 16.4 + terrace + rough;
      }

      bool molten(double x, double y) =>
          x > 4 &&
          (y < 15 && y < 14.2 + noise((x * 2).floor(), 1, 3) * 1.4 ||
              x > 5.4 && x < 6.6 && y < 18.5);

      int world(Side side, double x, double y, double z, int grain) {
        final n = noise((x * 2).floor() + 60, (y * 2).floor(), grain);
        final land = ground(x, z);
        if (y < land) {
          final deep = land - y;
          final ledge = deep % 3.2;
          if (molten(x, y)) return shade(c[8], n > 0.5 ? 1.35 : 1);
          if (y < sea + 0.9 && x < 1.8) {
            return shade(y < 15 ? c[7] : c[4], 0.88 + n * 0.2);
          }
          if (ledge < 1.05) {
            return shade(c[5], ledge < 0.55 ? 1.12 + n * 0.2 : 0.82 + n * 0.1);
          }
          if (y < 15.4) return shade(c[7], 0.7 + n * 0.32);
          return shade(n > 0.72 ? c[7] : c[6], 0.82 + n * 0.3);
        }
        if (y < sea) {
          final light = y > sea - 0.55 ? 1.35 : 1.0 - (sea - y) * 0.09;
          return shade(c[3], light + (n - 0.5) * 0.14);
        }
        // Far away hills, then the sky.
        final hills = sea + 0.5 + blotches(x * 2 + z + 30, 2, 5, 3) * 2.2;
        if (y < hills) return mix(mix(c[5], c[1], 0.55), c[0], 0.12 + n * 0.1);
        final up = ((y - sea) / 7).clamp(0.0, 1.0);
        final sky = mix(c[1], c[0], (up * 5).round() / 5);
        final cloud = blotches(x * 1.5 + 9, y * 2.6 + z, 4, 11);
        if (cloud > 0.66) return shade(c[2], cloud > 0.74 ? 1 : 0.93);
        if (starry && n > 0.94 && up > 0.3) return 0xFFFFF7D8;
        return shade(sky, 0.98 + n * 0.05);
      }

      // The same world on every box, from where that box is on the player.
      Paint piece(double x0, double y0, double z0, int w, int h, int d) =>
          whole(w, h, d, (side, x, y, z) {
            final at = (
              x0 + (x + 0.5) / 2,
              y0 + (h - y - 0.5) / 2,
              z0 + (z + 0.5) / 2,
            );
            if (side == Side.bottom) return shade(c[7], 0.6);
            return world(side, at.$1, at.$2, at.$3, side.index + 1);
          });
      Paint hot(double x0, double y0, int w, int h, int d) =>
          whole(w, h, d, (side, x, y, z) {
            if (side == Side.bottom || side == Side.top) return clear;
            final px = x0 + (x + 0.5) / 2, py = y0 + (h - y - 0.5) / 2;
            if (!molten(px, py) || py >= ground(px, -2 + (z + 0.5) / 2)) {
              return clear;
            }
            return shade(c[8], noise(x + z, y, 6) > 0.55 ? 1.45 : 1.02);
          });
      CosmeticPart cloud(double x, double y, double z, double w, double at) =>
          CosmeticPart(
            waves: [wave(MotionAxis.px, 0.5, 6.5, at)],
            cubes: [
              s.box(
                x,
                y,
                z,
                w,
                1,
                0.9,
                (side, x, y, w, h) =>
                    shade(c[2], side == Side.bottom || y == h - 1 ? 0.9 : 1),
                detail: 1.5,
              ),
              s.box(
                x + w * 0.25,
                y + 0.9,
                z,
                w * 0.45,
                0.7,
                0.8,
                (side, x, y, w, h) => c[2],
              ),
            ],
          );
      List<CosmeticCube> tree(double x, double z, double tall) => [
        s.box(
          x - 0.25,
          24.3,
          z - 0.25,
          0.5,
          tall,
          0.5,
          cloth(shade(c[6], 0.8)),
        ),
        s.box(
          x - 0.9,
          24.1 + tall,
          z - 0.9,
          1.8,
          1.5,
          1.8,
          (side, x, y, w, h) =>
              shade(c[5], 0.75 + noise(x, y, side.index) * 0.5),
          detail: 2,
        ),
      ];
      return [
        CosmeticPart(
          bone: _body,
          cubes: [
            s.box(
              -4,
              12,
              -2,
              8,
              12,
              4,
              piece(-4, 12, -2, 16, 24, 8),
              grow: 0.55,
              detail: 2,
            ),
          ],
          parts: [
            cloud(-3.4, 20.8, 2.3, 2.6, 0),
            cloud(0.2, 22, 2.3, 2, 0.4),
            cloud(-2.6, 20.4, -3.2, 3, 0.7),
          ],
        ),
        CosmeticPart(
          bone: AvatarBone.rightArm,
          cubes: [
            s.box(
              -8,
              13.6,
              -2,
              4,
              10.4,
              4,
              piece(-8, 13.6, -2, 8, 21, 8),
              grow: 0.5,
              detail: 2,
            ),
          ],
          parts: [cloud(-7.6, 20.2, 2.2, 2.4, 0.25)],
        ),
        CosmeticPart(
          bone: _arm,
          cubes: [
            s.box(
              4,
              13.6,
              -2,
              4,
              10.4,
              4,
              piece(4, 13.6, -2, 8, 21, 8),
              grow: 0.5,
              detail: 2,
            ),
            s.box(
              4,
              13.6,
              -2,
              4,
              10.4,
              4,
              hot(4, 13.6, 8, 21, 8),
              grow: 0.56,
              detail: 2,
              glow: true,
            ),
            ...tree(5.2, 0.9, 0.9),
            ...tree(7.2, -0.8, 1.5),
          ],
        ),
      ];
    },
  ),
  Design(
    'gem_belt',
    CosmeticSlot.belt,
    names: [
      'Royal Gem Belt',
      'Koninklijke edelsteenriem',
      'Ceinture royale à gemme',
      'Cinturón real con gema',
      '皇家宝石腰带',
    ],
    looks: {
      // Gem, metal, sash.
      'amethyst': [0xFFC04BF0, 0xFFE9A93C, 0xFF4B1789],
      'emerald': [0xFF2FCB78, 0xFFE3B64A, 0xFF14523A],
      'ruby': [0xFFE8344C, 0xFFCFD6E2, 0xFF6A1424],
    },
    build: (s, c) {
      Paint gem({double bright = 1}) => (side, x, y, w, h) {
        final cut = (x + y) / (w + h - 2);
        final tone = cut < 0.3 ? 1.6 : (cut < 0.62 ? 1.05 : 0.66);
        return shade(c[0], tone * bright);
      };
      Paint band() => (side, x, y, w, h) {
        if (!around.contains(side)) return shade(c[1], 0.6);
        if (y == 0) return shade(c[1], x % 4 == 0 ? 0.86 : 1.28);
        if (y == h - 1) return shade(c[1], x % 4 == 2 ? 0.86 : 0.66);
        // Set with stones, two texels each.
        final place = x % 6;
        if (place < 2) return shade(c[1], y == 1 ? 1.1 : 0.84);
        final light = (place - 2) * 0.16 + (y - 1) * 0.24;
        return shade(c[0], 1.5 - light);
      };
      Paint silk() => (side, x, y, w, h) {
        final up = h - 1 - y;
        final from = (x + 0.5 - w / 2).abs();
        if ((side == Side.front || side == Side.back) && up < from) {
          return clear;
        }
        if (side == Side.bottom) return clear;
        if (up - from < 1.6) return shade(c[1], 1.1 - x * 0.05);
        final fold = (x + y ~/ 4) % 3 == 0 ? mix(c[2], c[0], 0.5) : c[2];
        return shade(fold, 1.12 - y / h * 0.3);
      };
      return [
        CosmeticPart(
          bone: _body,
          cubes: [
            s.box(-4, 11.5, -2, 8, 2.1, 4, band(), grow: 0.85, detail: 2),
          ],
          parts: [
            for (final (x, tilt, every, at) in const [
              (-1.5, 5.0, 2.9, 0.0),
              (0.1, -7.0, 3.3, 0.35),
            ])
              CosmeticPart(
                pivot: const [0, 12.4, 3],
                turn: [-4, 0, tilt],
                waves: [
                  wave(MotionAxis.rx, 4, every, at),
                  wave(MotionAxis.rz, 2, every * 1.4, at),
                ],
                cubes: [
                  s.box(
                    x,
                    x < 0 ? 4.4 : 6,
                    2.9,
                    1.8,
                    x < 0 ? 7.8 : 6.2,
                    0.3,
                    silk(),
                    detail: 2.3,
                  ),
                ],
              ),
            // The buckle, on its corner.
            CosmeticPart(
              pivot: const [0, 12.55, 3],
              turn: const [0, 0, 38],
              cubes: [
                s.box(-1.9, 10.65, 2.7, 3.8, 3.8, 1, (side, x, y, w, h) {
                  if (side != Side.front) return shade(c[1], 0.7);
                  if (x == 0 || y == 0) return shade(c[1], 1.42);
                  if (x == w - 1 || y == h - 1) return shade(c[1], 0.62);
                  return shade(c[1], 0.98);
                }, detail: 2),
                s.box(
                  -1.1,
                  11.45,
                  3.2,
                  2.2,
                  2.2,
                  0.8,
                  gem(),
                  detail: 2,
                  glow: true,
                ),
                for (final (x, y) in const [
                  (-2.2, 10.35),
                  (1.4, 10.35),
                  (-2.2, 13.95),
                  (1.4, 13.95),
                ])
                  s.box(x, y, 2.9, 0.8, 0.8, 0.9, metal(shade(c[1], 0.86))),
              ],
            ),
          ],
        ),
      ];
    },
  ),
  Design(
    'blossom_hoodie',
    CosmeticSlot.top,
    names: [
      'Cherry Blossom Hoodie',
      'Kersenbloesemhoodie',
      'Sweat à capuche cerisier en fleurs',
      'Sudadera de cerezos en flor',
      '樱花连帽衫',
    ],
    looks: {
      // Blossom, sky, trunks, grass, earth.
      'cherry': [0xFFEE7DAE, 0xFF9C8CDC, 0xFF3A2230, 0xFF5E9E35, 0xFF7A5236],
      'maple': [0xFFEB6A2C, 0xFFF0C48A, 0xFF3B2620, 0xFF9A8A35, 0xFF6B4630],
      'wisteria': [0xFFA982F0, 0xFF86B9EE, 0xFF35293F, 0xFF3E8F62, 0xFF5B4A44],
    },
    build: (s, c) {
      final blossom = [
        shade(c[0], 0.86),
        c[0],
        shade(c[0], 1.22),
        shade(c[0], 1.5),
        shade(c[0], 0.92),
      ];
      int sky(int a, int y) =>
          shade(c[1], 0.92 + (blotches(a, y * 2, 5, 3) * 4).floor() / 3 * 0.34);
      // An orchard all the way round, [a] texels along and [y] down.
      int orchard(int a, int y, int seed) {
        final n = noise(a, y, seed);
        final step = blotches(a, 0, 5, seed + 2) > 0.5 ? 1 : 0;
        final lawn = 14 + step;
        if (y >= lawn + 5) return blossom[n > 0.5 ? 1 : 0];
        if (y >= lawn + 3) return shade(c[4], 0.8 + n * 0.35);
        if (y >= lawn) {
          return y == lawn + 2 && n > 0.6
              ? blossom[3]
              : shade(c[3], (y == lawn ? 1.16 : 0.88) + n * 0.14);
        }
        final tree = (a + 1) % 7;
        final crown = 11.2 - (tree - 1).abs() * 0.5 + n * 1.5;
        if (y >= crown) {
          if (tree == 0 || tree == 1) return shade(c[2], tree == 0 ? 1.3 : 1);
          return n > 0.86 ? blossom[2] : sky(a, y);
        }
        if (y < 2 + blotches(a, 2, 3, seed + 4) * 3.4) {
          return n > 0.93 ? blossom[2] : sky(a, y);
        }
        return oneOf(blossom, n);
      }

      Paint planted(int w, int d, int seed) => (side, x, y, _, h) {
        if (side == Side.bottom) return clear;
        final a = girth(side, x, w, d);
        if (side == Side.top) {
          return noise(a, y, 8) > 0.88 ? blossom[2] : sky(a, y);
        }
        // Petals fall off the hem.
        if (y > h - 1 - (noise(a, 4, seed) * 3).floor()) return clear;
        return orchard(a, y, seed);
      };
      Paint petal() =>
          (side, x, y, w, h) => shade(c[0], side == Side.front ? 1.45 : 1.15);
      // Strips of petals that swing below the hem.
      CosmeticPart fringe(double z, double at) => CosmeticPart(
        pivot: [0, 12.6, z],
        waves: [wave(MotionAxis.rx, 5, 2.7, at)],
        cubes: [
          s.box(-4.5, 9.9, z, 9, 2.7, 0, (side, x, y, w, h) {
            final strand = x ~/ 2;
            if (x.isOdd && strand % 3 != 1) return clear;
            if (y > 2 + noise(strand, 5, z.round()) * 4) return clear;
            return blossom[y == 0 ? 1 : 2 + strand % 2];
          }, detail: 2),
        ],
      );
      return [
        CosmeticPart(
          bone: _body,
          cubes: [
            s.box(
              -4,
              12,
              -2,
              8,
              12,
              4,
              planted(16, 8, 1),
              grow: 0.55,
              detail: 2,
            ),
          ],
          parts: [
            fringe(2.7, 0),
            fringe(-2.7, 0.4),
            // A few petals that never quite land.
            for (final (x, y, z, turn) in const [
              (-3.2, 18.4, 2.9, 20.0),
              (0.6, 16.6, 3.0, -35.0),
              (2.5, 19.6, 2.9, 50.0),
              (-1.2, 14.4, 3.0, 10.0),
              (1.8, 17.5, -3.1, 30.0),
              (-2.4, 15.6, -3.1, -20.0),
            ])
              CosmeticPart(
                pivot: [x + 0.4, y + 0.4, z],
                turn: [0, turn * 0.5, turn],
                waves: [
                  wave(MotionAxis.py, 0.35, 3.1, turn / 60),
                  wave(MotionAxis.rz, 14, 4.2, turn / 90),
                ],
                cubes: [s.box(x, y, z - 0.1, 0.9, 0.9, 0.25, petal())],
              ),
          ],
        ),
        ...s.pair(
          CosmeticPart(
            bone: _arm,
            cubes: [
              s.box(
                4,
                13.4,
                -2,
                4,
                10.6,
                4,
                planted(8, 8, 5),
                grow: 0.5,
                detail: 2,
              ),
            ],
            parts: [
              CosmeticPart(
                pivot: const [6, 17.4, 2.6],
                turn: const [0, 10, 25],
                waves: [wave(MotionAxis.rz, 12, 3.7, 0.2)],
                cubes: [s.box(5.6, 17, 2.5, 0.9, 0.9, 0.25, petal())],
              ),
            ],
          ),
        ),
        // The hood is up, with grass along its edge.
        CosmeticPart(
          bone: AvatarBone.head,
          cubes: [
            s.box(
              -4,
              24,
              -4,
              8,
              8,
              8,
              (side, x, y, w, h) {
                if (side == Side.bottom) return clear;
                final rim = shade(c[3], 0.85 + noise(x, y, 4) * 0.4);
                if (side == Side.front) {
                  return y == 0 || x == 0 || x == w - 1 ? rim : clear;
                }
                final edge = switch (side) {
                  Side.right => w - 1 - x,
                  Side.left => x,
                  Side.top => h - 1 - y,
                  _ => 9,
                };
                if (edge < 2) return rim;
                final n = noise(x, y, side.index + 20);
                if (n > 0.86) return blossom[(n * 50).floor() % 4];
                return sky(x + side.index * 9, y);
              },
              grow: 0.66,
              detail: 1.5,
            ),
          ],
        ),
      ];
    },
  ),
  Design(
    'lamplight_coat',
    CosmeticSlot.top,
    names: [
      'Lamplight Coat',
      'Lantaarnjas',
      'Manteau aux lanternes',
      'Abrigo de faroles',
      '灯火大衣',
    ],
    looks: {
      // Trim, cloth, wood, brass, the light in the lamps.
      'red': [0xFFE8141C, 0xFF2C2A2E, 0xFF4A2E1C, 0xFFB98339, 0xFFF7A24A],
      'frost': [0xFF35C3F0, 0xFF263042, 0xFF2F3A4C, 0xFFA9B8CC, 0xFF8FE6FF],
      'royal': [0xFFE2B33C, 0xFF35214E, 0xFF45291F, 0xFFD9A648, 0xFFE58BFF],
    },
    build: (s, c) {
      Paint pinstripe([double tone = 1]) =>
          (side, x, y, w, h) => cloth(
            shade(c[1], (x % 3 == 0 ? 1.12 : 0.98) * tone),
            grain: 0.04,
          )(side, x, y, w, h);
      Paint lamp() => (side, x, y, w, h) {
        final rim = math.min(math.min(x, w - 1 - x), math.min(y, h - 1 - y));
        final corner = (x < 2 || x >= w - 2) && (y < 2 || y >= h - 2);
        if (corner) return shade(c[3], x + y < w ? 1.12 : 0.86);
        if (rim < 1) return shade(c[2], y == 0 ? 1.15 : 0.85);
        if (rim < 2) return shade(c[2], 0.66);
        return clear;
      };
      Paint flame() => (side, x, y, w, h) {
        final dx = (x + 0.5 - w / 2).abs(), dy = (y + 0.5 - h / 2).abs();
        final near = 1 - math.max(dx, dy) / (w / 2);
        if (x < w / 2 && y < h / 2 && near > 0.3) return shade(c[4], 1.62);
        return shade(c[4], 0.92 + near * 0.5);
      };
      Paint tail(bool inner) => (side, x, y, w, h) {
        if (side == Side.bottom) return clear;
        final slant = h - 1 - y - x * 0.7;
        if (slant < 0) return clear;
        if (side == Side.front && (x == 0 || slant < 1.3)) {
          return shade(c[0], 0.95 - y / h * 0.3);
        }
        return pinstripe(0.94)(side, x, y, w, h);
      };
      return [
        CosmeticPart(
          bone: _body,
          cubes: [
            s.box(
              -4,
              12,
              -2,
              8,
              12,
              4,
              _open(
                layered(pinstripe(), (side, x, y, w, h) {
                  final from = (x + 0.5 - w / 2).abs();
                  if (side == Side.front) {
                    // The lapels fold out to a point and back.
                    final lapel = y < 11 ? 5.6 - (y - 7).abs() * 0.18 : 0.0;
                    if ((from - lapel).abs() < 0.6 && y < 10) return c[0];
                    if (y == 10 && from < 5.6) return shade(c[0], 0.82);
                    if (from < lapel) return shade(c[2], 0.72 + y * 0.03);
                  }
                  if (side == Side.back) {
                    if (from < 0.6 && y > 5) return shade(c[0], 0.8);
                    if (y == 5 && from < 6) return shade(c[0], 0.9);
                  }
                  return null;
                }),
                (y, h) => y < 8 ? 2.4 - y * 0.12 : 1.4 + (y - 8) * 0.06,
                shade(c[0], 0.86),
              ),
              grow: 0.58,
              detail: 2,
            ),
            // The collar stands up around the neck.
            s.box(
              -4.3,
              23,
              -3,
              8.6,
              2,
              5.4,
              layered(pinstripe(0.9), (side, x, y, w, h) {
                if (side == Side.front) return clear;
                return y == 0 && side != Side.bottom ? c[0] : null;
              }),
              detail: 1.5,
            ),
          ],
          parts: [
            ...s.pair(
              CosmeticPart(
                pivot: const [2.4, 12.2, 2.2],
                turn: const [-3, 0, 5],
                waves: [wave(MotionAxis.rx, 2.2, 2.9, 0.2)],
                cubes: [
                  s.box(1.1, 5.4, 2.2, 3.6, 7, 0.7, tail(false), detail: 2),
                ],
              ),
            ),
            CosmeticPart(
              pivot: const [0, 12.2, -2.2],
              turn: const [4, 0, 0],
              waves: [wave(MotionAxis.rx, 2.6, 3.3)],
              cubes: [
                s.box(-4.6, 4.6, -3.1, 9.2, 7.8, 0.8, (side, x, y, w, h) {
                  final from = (x + 0.5 - w / 2).abs();
                  final slit = y > 2 ? (y - 2) * 0.24 : 0.0;
                  if (side == Side.back || side == Side.front) {
                    if (from < slit) return clear;
                    if (from < slit + 1 || y == h - 1) return shade(c[0], 0.82);
                  }
                  if (side == Side.bottom) return shade(c[0], 0.6);
                  return pinstripe(0.92)(side, x, y, w, h);
                }, detail: 2),
              ],
            ),
          ],
        ),
        ...s.pair(
          CosmeticPart(
            bone: _arm,
            cubes: [
              s.box(
                4,
                13.6,
                -2,
                4,
                10.4,
                4,
                layered(pinstripe(), (side, x, y, w, h) {
                  if (!around.contains(side)) return null;
                  if (y >= h - 2) return shade(c[0], y == h - 1 ? 0.8 : 1.05);
                  return side == Side.left && (x == 3 || x == 4)
                      ? shade(c[0], 0.84)
                      : null;
                }),
                grow: 0.52,
                detail: 2,
              ),
            ],
            parts: [
              CosmeticPart(
                pivot: const [6.2, 22, 0],
                turn: const [0, 0, -2],
                cubes: [
                  s.box(3.4, 19.2, -3, 6, 6, 6, lamp(), detail: 1.7),
                  s.box(
                    3.65,
                    19.45,
                    -2.75,
                    5.5,
                    5.5,
                    5.5,
                    flame(),
                    detail: 1.6,
                    glow: true,
                  ),
                ],
              ),
            ],
          ),
        ),
      ];
    },
  ),
  Design(
    'puff_jacket',
    CosmeticSlot.top,
    names: [
      'Off-Shoulder Jacket',
      'Jasje van de schouder',
      'Veste épaules tombantes',
      'Chaqueta caída de hombros',
      '落肩夹克',
    ],
    looks: {
      // Jacket, straps, neckerchief.
      'peach': [0xFFF9C6B2, 0xFF14324A, 0xFFF79A1E],
      'mint': [0xFFA5DCC2, 0xFF3A2B4E, 0xFFF26D85],
      'lilac': [0xFFC9B4EE, 0xFF2B2A3C, 0xFFFFD24A],
    },
    build: (s, c) {
      Paint puffed({bool badge = false}) => (side, x, y, w, h) {
        if (badge && side == Side.top) {
          final from = math.max(
            (x + 0.5 - w / 2).abs(),
            (y + 0.5 - h / 2).abs(),
          );
          if (from < 1.6) return shade(c[2], 1.08);
        }
        final fold = blotches(x, y, 2.6, side.index + 3);
        return cloth(
          shade(c[0], 0.86 + (fold * 4).floor() / 3 * 0.26),
          grain: 0.02,
        )(side, x, y, w, h);
      };
      Paint strap() =>
          (side, x, y, w, h) =>
              shade(c[1], y == 0 ? 1.3 : (y == h - 1 ? 0.8 : 1.04));
      return [
        CosmeticPart(
          bone: _body,
          cubes: [
            s.box(
              -4,
              12,
              -2,
              8,
              12,
              4,
              _open(
                layered(puffed(), (side, x, y, w, h) {
                  final from = (x + 0.5 - w / 2).abs();
                  if (side == Side.front) {
                    // A dark collar that runs down to the chest.
                    if (y < 13 && from < 6.6 - math.max(0, y - 8) * 0.5) {
                      return shade(c[1], from > 5.4 ? 1.24 : 0.98);
                    }
                    if (from < 5.4 && (y == 17 || y == 21)) return c[1];
                  }
                  if (side == Side.back && y < 7 - from * 0.5) {
                    return shade(c[1], 1.06 - y * 0.04);
                  }
                  if (side == Side.top) return shade(c[1], 0.94);
                  return null;
                }),
                (y, h) => 3.3 + (y > 10 ? (y - 10) * 0.05 : 0),
                shade(c[0], 0.82),
              ),
              grow: 0.56,
              detail: 2,
            ),
          ],
          parts: [
            // It hangs open below the waist.
            ...s.pair(
              CosmeticPart(
                pivot: const [3, 12.4, 2],
                turn: const [-2, 0, 3],
                waves: [wave(MotionAxis.rx, 2, 3, 0.1)],
                cubes: [
                  s.box(1.9, 9.6, -2.55, 2.75, 3, 5.2, (side, x, y, w, h) {
                    if (side == Side.right || side == Side.bottom) return clear;
                    return puffed()(side, x, y, w, h);
                  }, detail: 2),
                ],
              ),
            ),
            CosmeticPart(
              pivot: const [0, 22.4, 2.8],
              cubes: [
                s.box(
                  -3,
                  22.6,
                  -2.7,
                  6,
                  1.7,
                  5.5,
                  layered(
                    cloth(c[2]),
                    (side, x, y, w, h) =>
                        (x + y) % 4 == 0 ? shade(c[2], 0.82) : null,
                  ),
                  detail: 1.5,
                ),
                s.box(
                  -1.1,
                  21.2,
                  2.5,
                  2.2,
                  1.9,
                  1,
                  cloth(shade(c[2], 0.86)),
                  detail: 2,
                ),
              ],
              parts: [
                for (final (x, long, tilt, at) in const [
                  (-1.6, 5.6, -8.0, 0.0),
                  (-0.3, 4.2, 12.0, 0.3),
                ])
                  CosmeticPart(
                    pivot: const [0, 21.6, 2.9],
                    turn: [-3, 0, tilt],
                    waves: [
                      wave(MotionAxis.rx, 3.4, 2.6, at),
                      wave(MotionAxis.rz, 2, 3.4, at),
                    ],
                    cubes: [
                      s.box(x, 21.8 - long, 2.7, 1.9, long, 0.5, (
                        side,
                        x,
                        y,
                        w,
                        h,
                      ) {
                        final up = h - 1 - y;
                        if (side == Side.bottom) return clear;
                        if (side == Side.front && up < (x - 1).abs() - 0.5) {
                          return clear;
                        }
                        return shade(c[2], (x == 0 ? 1.24 : 0.96) - y * 0.015);
                      }, detail: 2),
                    ],
                  ),
              ],
            ),
          ],
        ),
        ...s.pair(
          CosmeticPart(
            bone: _arm,
            cubes: [
              s.box(
                3.95,
                18.6,
                -2.35,
                4.7,
                5.6,
                4.7,
                puffed(badge: true),
                grow: 0.2,
                detail: 1.7,
              ),
            ],
            parts: [
              // It slid down and bunches up at the elbow.
              CosmeticPart(
                pivot: const [6, 17.6, 0],
                turn: const [3, 0, -7],
                cubes: [
                  s.box(
                    3.6,
                    17.4,
                    -2.9,
                    5.6,
                    1.7,
                    5.8,
                    strap(),
                    grow: 0.2,
                    detail: 1.7,
                  ),
                  s.box(
                    3.9,
                    13.9,
                    -2.7,
                    5.1,
                    3.6,
                    5.4,
                    puffed(),
                    grow: 0.1,
                    detail: 1.7,
                  ),
                  s.box(
                    8.75,
                    15.2,
                    -0.6,
                    0.5,
                    1.2,
                    1.2,
                    metal(c[2]),
                    detail: 2,
                  ),
                ],
              ),
            ],
          ),
        ),
      ];
    },
  ),
  Design(
    'flannel_jeans',
    CosmeticSlot.bottom,
    names: [
      'Jeans with Tied Flannel',
      'Jeans met omgeknoopt overhemd',
      'Jean et chemise nouée',
      'Vaqueros con camisa atada',
      '系衬衫牛仔裤',
    ],
    looks: {
      // Denim, flannel, its dark checks, patch.
      'blue': [0xFF3D6494, 0xFF8C4526, 0xFF2C1A12, 0xFFD8D6D2],
      'black': [0xFF35363F, 0xFFB5293A, 0xFF1C1518, 0xFF9FA3B0],
      'light': [0xFF86ABCF, 0xFF3E7A4C, 0xFF15291E, 0xFFF1E6CC],
    },
    build: (s, c) {
      Paint flannel([int from = 0]) => (side, x, y, w, h) {
        final across = x % 5 < 2, down = (y + from) % 5 < 2;
        final color = across && down
            ? c[2]
            : across || down
            ? mix(c[1], c[2], 0.5)
            : c[1];
        final line = x % 5 == 3 || (y + from) % 5 == 3;
        return cloth(line ? shade(color, 1.22) : color, grain: 0.03)(
          side,
          x,
          y,
          w,
          h,
        );
      };
      Paint denim(bool patched) => (side, x, y, w, h) {
        if (side == Side.front && patched) {
          final px = x - 1, py = y - 11;
          if (px >= 0 && px < 5 && py >= 0 && py < 5) {
            final edge = px == 0 || px == 4 || py == 0 || py == 4;
            return shade(
              c[3],
              edge && (px + py).isOdd ? 0.66 : 0.88 + noise(px, py, 3) * 0.16,
            );
          }
        }
        if (side == Side.left && (x == 3 || x == 4) && y > 1) {
          return shade(c[3], 0.92 - y * 0.012 + (y % 4 == 0 ? -0.12 : 0));
        }
        final worn = side == Side.front && y > 3 && y < 12
            ? blotches(x, y, 3, patched ? 4 : 9) * 0.26
            : 0.0;
        return shade(
          cloth(c[0], grain: 0.05)(side, x, y, w, h),
          0.97 + ((x + y).isEven ? 0.05 : 0) + worn,
        );
      };
      Paint outside(bool left, Paint paint) => left
          ? paint
          : (side, x, y, w, h) => paint(
              switch (side) {
                Side.left => Side.right,
                Side.right => Side.left,
                _ => side,
              },
              x,
              y,
              w,
              h,
            );
      Paint sleeve() => layered(flannel(2), (side, x, y, w, h) {
        if (y < h - 2) return null;
        return shade(c[2], y == h - 1 ? 1 : 1.5);
      });
      return [
        CosmeticPart(
          bone: _body,
          cubes: [
            s.box(-4, 11.2, -2, 8, 2.4, 4, flannel(), grow: 0.72, detail: 2),
            s.box(-1.1, 11.1, 2.5, 2.2, 2, 1.2, flannel(1), detail: 2),
          ],
          parts: [
            // The sleeves, knotted in front.
            for (final (x, long, tilt, at) in const [
              (-1.9, 6.2, -14.0, 0.0),
              (0.1, 5.4, 16.0, 0.3),
            ])
              CosmeticPart(
                pivot: const [0, 11.9, 3.2],
                turn: [-5, 0, tilt],
                waves: [
                  wave(MotionAxis.rx, 3.2, 2.7, at),
                  wave(MotionAxis.rz, 1.6, 3.6, at),
                ],
                cubes: [
                  s.box(
                    x,
                    11.9 - long,
                    2.9,
                    1.8,
                    long,
                    0.8,
                    sleeve(),
                    detail: 2,
                  ),
                ],
              ),
            // The rest of the shirt hangs behind.
            CosmeticPart(
              pivot: const [0, 12, -2.6],
              turn: const [5, 0, 0],
              waves: [wave(MotionAxis.rx, 3, 3.2)],
              cubes: [
                s.box(-4.7, 4.8, -3.4, 9.4, 7.4, 0.7, (side, x, y, w, h) {
                  final from = (x + 0.5 - w / 2).abs() / (w / 2);
                  if ((side == Side.back || side == Side.front) &&
                      y > h - 1 - (1 - from) * 3) {
                    return from < 0.66 ? flannel()(side, x, y, w, h) : clear;
                  }
                  return flannel()(side, x, y, w, h);
                }, detail: 2),
              ],
            ),
          ],
        ),
        ..._legs(
          (bone, left) => CosmeticPart(
            bone: bone,
            cubes: [
              _legging(s, left, 1.4, 10.6, outside(left, denim(!left))),
              // Turned up at the ankle.
              _legging(
                s,
                left,
                1.5,
                1.3,
                (side, x, y, w, h) =>
                    shade(c[0], (y == 0 ? 1.34 : 1.16) - (x.isEven ? 0.06 : 0)),
                grow: 0.62,
              ),
            ],
          ),
        ),
      ];
    },
  ),
  Design(
    'mottled_trousers',
    CosmeticSlot.bottom,
    names: [
      'Mottled Trousers',
      'Gevlekte broek',
      'Pantalon moucheté',
      'Pantalón moteado',
      '斑驳长裤',
    ],
    looks: {
      'crimson': [0xFF7C1509, 0xFFC03A1E],
      'teal': [0xFF14666A, 0xFF35B3A4],
      'moss': [0xFF3E5A22, 0xFF83A03C],
    },
    build: (s, c) {
      Paint warts(int seed) => (side, x, y, w, h) {
        if (side == Side.bottom) return shade(c[0], 0.5);
        final n = blotches(x, y, 1.9, seed + side.index);
        final fine = noise(x, y, seed + side.index);
        if (y >= h - 2) return shade(c[0], 0.5 + fine * 0.1);
        final thigh = side == Side.front ? 1 - (y - 5).abs() / 7 : 0.0;
        if (n + thigh * 0.16 > 0.86) return shade(c[1], 0.82 + fine * 0.34);
        final tone = n < 0.32 ? 0.6 : (n < 0.6 ? 0.8 : 1.0);
        return shade(c[0], tone + fine * 0.14 - y / h * 0.1);
      };
      return [
        CosmeticPart(
          bone: _body,
          cubes: [
            s.box(
              -4,
              12,
              -2,
              8,
              1.4,
              4,
              (side, x, y, w, h) =>
                  shade(c[0], 0.58 + noise(x, y, side.index) * 0.16),
              grow: 0.5,
              detail: 1.5,
            ),
          ],
        ),
        ..._legs(
          (bone, left) => CosmeticPart(
            bone: bone,
            cubes: [_legging(s, left, 1.6, 10.4, warts(left ? 3 : 41))],
          ),
        ),
      ];
    },
  ),
  Design(
    'lava_trousers',
    CosmeticSlot.bottom,
    names: [
      'Lava Trousers',
      'Lavabroek',
      'Pantalon de lave',
      'Pantalón de lava',
      '熔岩长裤',
    ],
    looks: {
      // Molten, hottest, cooling.
      'lava': [0xFFF36A12, 0xFFFFD65A, 0xFFC9290B],
      'soul': [0xFF1FA5DB, 0xFFB5F7FF, 0xFF145A9C],
      'acid': [0xFF6CC41C, 0xFFEBFF7A, 0xFF2C7F22],
    },
    build: (s, c) {
      Paint molten(int seed) => (side, x, y, w, h) {
        final n = blotches(x, y, 3.4, seed + side.index);
        final m = blotches(x + n * 5, y * 1.6, 2.1, seed + 9 + side.index);
        final heat = n * 0.6 + m * 0.4;
        if (heat > 0.66) return shade(c[1], heat > 0.76 ? 1.25 : 0.98);
        if (heat > 0.54) return mix(c[0], c[1], 0.5);
        if (heat > 0.38) return shade(c[0], 1.04);
        return heat > 0.27 ? mix(c[0], c[2], 0.6) : c[2];
      };
      // It runs down and drips off.
      Paint running(int seed) => (side, x, y, w, h) {
        if (side == Side.bottom) return clear;
        final a = girth(side, x, w, w);
        if (y > h - 1 - (noise(a ~/ 2, 2, seed) * 5).floor()) return clear;
        return molten(seed)(side, x, y, w, h);
      };
      CosmeticPart drip(double x, double y, double z, double long, double at) =>
          CosmeticPart(
            waves: [wave(MotionAxis.py, 0.5, 2.6, at)],
            cubes: [
              s.box(
                x,
                y,
                z,
                1,
                long,
                0.8,
                (side, x, y, w, h) => y == h - 1
                    ? shade(c[1], 1.1)
                    : mix(c[0], c[1], noise(x, y, 5) * 0.6),
                detail: 2,
                glow: true,
              ),
            ],
          );
      return [
        CosmeticPart(
          bone: _body,
          cubes: [
            s.box(
              -4,
              12,
              -2,
              8,
              1.6,
              4,
              molten(1),
              grow: 0.55,
              detail: 2,
              glow: true,
            ),
          ],
        ),
        ..._legs((bone, left) {
          double at(double x, double wide) => left ? x : -x - wide;
          final seed = left ? 4 : 57;
          return CosmeticPart(
            bone: bone,
            cubes: [
              _legging(
                s,
                left,
                0.8,
                11.2,
                running(seed),
                grow: 0.5,
                glow: true,
              ),
              s.box(
                at(3.6, 1.3),
                left ? 6.6 : 4.8,
                -1.4,
                1.3,
                2.4,
                2.2,
                molten(seed + 3),
                detail: 2,
                glow: true,
              ),
              s.box(
                at(0.8, 2),
                left ? 8 : 6.8,
                2,
                2,
                1.6,
                0.9,
                molten(seed + 4),
                detail: 2,
                glow: true,
              ),
            ],
            parts: [
              drip(at(0.5, 1), left ? 4.2 : 3, 2.1, 2.4, left ? 0 : 0.5),
              drip(at(2.7, 1), 2.4, 2.1, 2, left ? 0.4 : 0.8),
              drip(at(1.6, 1), left ? 5.4 : 3.6, -2.9, 2.6, 0.7),
            ],
          );
        }),
      ];
    },
  ),
  Design(
    'obsidian_trousers',
    CosmeticSlot.bottom,
    names: [
      'Cracked Obsidian Trousers',
      'Gebarsten obsidiaanbroek',
      "Pantalon d'obsidienne fissurée",
      'Pantalón de obsidiana agrietada',
      '裂纹黑曜石长裤',
    ],
    looks: {
      // Glow in the cracks, stone, moss on it, gem.
      'amber': [0xFFF08A12, 0xFF231529, 0xFF1F4A42, 0xFF9D4DFF],
      'frost': [0xFF3FC4F5, 0xFF1B2036, 0xFF34466E, 0xFFFF6FC4],
      'crimson': [0xFFF0373F, 0xFF1F1A22, 0xFF4A2A3E, 0xFFFFC93C],
    },
    build: (s, c) {
      // Two cracks that wander down the leg.
      bool cracked(Side side, int x, int y, int seed) {
        if (!around.contains(side)) return false;
        final sway = (blotches(y, side.index * 9, 3, seed) * 4).round();
        if (side == Side.front && (x - 4 - sway).abs() < 1) return true;
        if (side == Side.front && y > 6 && y < 12 && x - 4 - sway == 12 - y) {
          return true;
        }
        return (x - 1 - sway).abs() < 1 && side != Side.front;
      }

      Paint stone(int seed) => (side, x, y, w, h) {
        final n = blotches(x, y, 2.6, seed + side.index);
        final fine = noise(x, y, seed + side.index);
        if (n > 0.64) return shade(c[2], 0.8 + fine * 0.5);
        if (n < 0.3) return shade(c[1], 0.45 + fine * 0.2);
        return fine > 0.9 ? shade(c[1], 1.3) : shade(c[1], 0.85 + fine * 0.2);
      };
      Paint glowing(int seed) => (side, x, y, w, h) {
        if (!cracked(side, x, y, seed)) return clear;
        return shade(c[0], 0.86 + noise(x, y, seed + 6) * 0.72);
      };
      Paint gilded() =>
          (side, x, y, w, h) => shade(
            c[0],
            (y == 0 ? 1.22 : 0.84) + noise(x, y, side.index) * 0.24,
          );
      return [
        CosmeticPart(
          bone: _body,
          cubes: [
            s.box(-4, 12, -2, 8, 1.3, 4, gilded(), grow: 0.56, detail: 2),
            // The clasp, with something alive inside.
            s.box(-1.7, 10.6, 2.4, 3.4, 4, 1.1, (side, x, y, w, h) {
              final rim = x == 0 || y == 0 || x == w - 1 || y == h - 1;
              return shade(c[1], rim ? 0.95 + noise(x, y, 2) * 0.35 : 0.5);
            }, detail: 2),
            s.box(
              -0.9,
              11.4,
              3,
              1.8,
              2.4,
              0.8,
              light(c[3]),
              detail: 2,
              glow: true,
            ),
          ],
        ),
        ..._legs(
          (bone, left) => CosmeticPart(
            bone: bone,
            cubes: [
              _legging(s, left, 1.6, 10.4, stone(left ? 3 : 33)),
              _legging(
                s,
                left,
                1.6,
                10.4,
                glowing(left ? 5 : 26),
                grow: 0.5,
                glow: true,
              ),
              _legging(s, left, 1.2, 1.4, gilded(), grow: 0.68),
              // A splinter that sticks out at the knee.
              s.box(
                left ? 1.2 : -2.6,
                left ? 5.6 : 6.8,
                2.2,
                1.7,
                2.1,
                0.8,
                stone(8),
                detail: 2,
              ),
            ],
          ),
        ),
      ];
    },
  ),
  Design(
    'kitten_pyjamas',
    CosmeticSlot.bottom,
    names: [
      'Kitten Pyjamas',
      'Kittenpyjama',
      'Pyjama chaton',
      'Pijama de gatito',
      '小猫睡裤',
    ],
    looks: {
      // Checks, lighter checks, kitten, hearts, inside of the ears.
      'pink': [0xFFF59DBD, 0xFFFFC8DB, 0xFFFFF3F7, 0xFFFF7497, 0xFFF9AFC6],
      'blue': [0xFF8DB4EC, 0xFFC4DBFA, 0xFFE3E3EA, 0xFF5C8DF0, 0xFFF3B3C4],
      'midnight': [0xFF5C4C8E, 0xFF8472BC, 0xFF3A3642, 0xFFFFC850, 0xFFE58CA8],
    },
    build: (s, c) {
      Paint gingham() => (side, x, y, w, h) {
        final a = x ~/ 2, b = y ~/ 2;
        final color = a.isEven && b.isEven
            ? c[0]
            : a.isOdd && b.isOdd
            ? c[1]
            : mix(c[0], c[1], 0.55);
        return cloth(color, grain: 0.02)(side, x, y, w, h);
      };
      const heart = [
        '.##.##.',
        '#######',
        '#######',
        '.#####.',
        '..###..',
        '...#...',
      ];
      CosmeticPart floating(double y, double z, double at) => CosmeticPart(
        pivot: [4.9, y + 1.4, z + 1.5],
        turn: const [0, 90, 0],
        waves: [
          wave(MotionAxis.py, 0.4, 2.8, at),
          wave(MotionAxis.rz, 7, 3.6, at),
        ],
        cubes: [
          s.box(3.3, y, z + 1.2, 3.2, 2.8, 0.7, (side, x, y, w, h) {
            if (side == Side.front || side == Side.back) {
              return drawing(
                    heart,
                    {'#': shade(c[3], x < 3 && y < 2 ? 1.5 : 1.06 - y * 0.05)},
                    x,
                    y,
                  ) ??
                  clear;
            }
            return clear;
          }, detail: 2.2),
          s.box(3.75, y + 0.9, z + 1.25, 2.3, 1.4, 0.6, (side, x, y, w, h) {
            return shade(c[3], 0.86);
          }),
        ],
      );
      final coat = fur(c[2], seed: 3);
      final eyes = c[2] & 0xFF < 0x60 ? 0xFFFFD95A : 0xFF3A2430;
      return [
        CosmeticPart(
          bone: _body,
          cubes: [
            s.box(-4, 12, -2, 8, 1.4, 4, gingham(), grow: 0.55, detail: 2),
          ],
          parts: [
            // Drawstrings.
            for (final (x, long, tilt) in const [
              (-1.7, 3.8, -5.0),
              (0.9, 3.2, 6.0),
            ])
              CosmeticPart(
                pivot: [x + 0.4, 12.8, 2.7],
                turn: [0, 0, tilt],
                waves: [wave(MotionAxis.rx, 3, 2.5, x)],
                cubes: [
                  s.box(
                    x,
                    13 - long,
                    2.65,
                    0.8,
                    long,
                    0.45,
                    (side, x, y, w, h) =>
                        shade(0xFFFFF6F9, y > h - 3 ? 0.88 : 1),
                    detail: 1.5,
                  ),
                ],
              ),
          ],
        ),
        ...s.pair(
          CosmeticPart(
            bone: _leg,
            cubes: [
              _legging(s, true, 2.4, 9.6, gingham(), grow: 0.5),
              // A kitten on each foot.
              s.box(
                -0.04,
                0,
                -2.75,
                4.7,
                3,
                6.4,
                layered(coat, (side, x, y, w, h) {
                  if (side == Side.top) return shade(c[2], 0.95);
                  if (side != Side.front) return null;
                  if (y == 2 || y == 3) {
                    if (x == 2 || x == w - 3) return eyes;
                  }
                  if (y == 3 && (x == w ~/ 2)) return shade(c[3], 1);
                  if (y == 4 && (x == 1 || x == w - 2)) return c[4];
                  return null;
                }),
                detail: 2,
              ),
              for (final x in const [0.6, 2.8])
                s.box(
                  x,
                  0,
                  3.4,
                  1.2,
                  0.9,
                  0.8,
                  fur(shade(c[2], 1.05)),
                  detail: 1.5,
                ),
            ],
            parts: [
              for (final (x, tilt) in const [(0.1, 9.0), (2.9, -9.0)])
                CosmeticPart(
                  pivot: [x + 0.8, 2.8, 2.6],
                  turn: [-6, 0, tilt],
                  waves: [wave(MotionAxis.rx, 5, 2.1, tilt / 40)],
                  cubes: [
                    s.box(x, 2.8, 2.3, 1.6, 1.7, 0.7, (side, x, y, w, h) {
                      final from = (x + 0.5 - w / 2).abs();
                      if (side == Side.top) return clear;
                      if (side == Side.front || side == Side.back) {
                        if (from > (y + 1) * 0.6) return clear;
                        if (side == Side.front && y > 1 && from < 1) {
                          return c[4];
                        }
                      }
                      return coat(side, x, y, w, h);
                    }, detail: 2.5),
                  ],
                ),
              floating(8, -1.6, 0),
              floating(3.8, -2.4, 0.5),
            ],
          ),
        ),
      ];
    },
  ),
  Design(
    'axolotl_slippers',
    CosmeticSlot.boots,
    names: [
      'Axolotl Slippers',
      'Axolotlpantoffels',
      'Chaussons axolotl',
      'Pantuflas de ajolote',
      '美西螈拖鞋',
    ],
    looks: {
      // Skin, freckles, gills.
      'pink': [0xFFFBA9CF, 0xFFA978B4, 0xFFF0608A],
      'gold': [0xFFF7D264, 0xFFD69A35, 0xFFF08A3C],
      'blue': [0xFF8FA6F2, 0xFF5B62C4, 0xFFF79BD0],
    },
    build: (s, c) => s.pair(
      CosmeticPart(
        bone: _leg,
        cubes: [
          s.box(-0.04, 0, -2.8, 4.8, 2.7, 7.4, (side, x, y, w, h) {
            if (side == Side.front) {
              if ((x == 1 || x == w - 2) && (y == 1 || y == 2)) {
                return y == 1 ? 0xFF33203A : 0xFF4D3458;
              }
              if (y == 3 && x > 2 && x < w - 3) return shade(c[2], 0.86);
              if (y == 3 && (x == 1 || x == w - 2)) return mix(c[0], c[2], 0.5);
              if (y == 0 && x == w ~/ 2) return shade(c[0], 1.4);
            }
            final n = noise(x, y, side.index + 4);
            if (n > 0.9 && side != Side.front) return mix(c[0], c[1], 0.8);
            if (side == Side.bottom) return shade(c[0], 0.6);
            return shade(
              c[0],
              (side == Side.top ? 1.1 : 1.04 - y * 0.04) + n * 0.06,
            );
          }, detail: 1.7),
          // Where the foot goes in.
          s.box(
            -0.04,
            2.3,
            -2.6,
            4.6,
            1,
            5,
            knit(shade(c[0], 1.25)),
            detail: 1.5,
          ),
          // Toes.
          for (final x in const [0.3, 3.4])
            s.box(x, 0, 4.4, 1, 0.7, 0.7, (side, x, y, w, h) => c[2]),
        ],
        parts: [
          // Gills, on the side where there is room for them.
          for (final (i, tilt) in const [(0, -34.0), (1, -4.0), (2, 26.0)])
            CosmeticPart(
              pivot: [4.6, 0.8 + i * 0.7, 2.8],
              turn: [0, -20, tilt],
              waves: [wave(MotionAxis.rz, 9, 2.3, i * 0.18)],
              cubes: [
                s.box(4.5, 0.4 + i * 0.7, 2.8, 2.5, 0.9, 0.4, (
                  side,
                  x,
                  y,
                  w,
                  h,
                ) {
                  if ((side == Side.front || side == Side.back) &&
                      y == h - 1 &&
                      x.isEven) {
                    return clear;
                  }
                  return shade(c[2], 0.9 + x * 0.1);
                }, detail: 2.5),
              ],
            ),
          // The tail, up behind the heel.
          CosmeticPart(
            pivot: const [2, 1.4, -2.7],
            turn: const [-16, 0, 0],
            waves: [wave(MotionAxis.ry, 16, 2.2)],
            cubes: [
              s.box(1.8, 0.5, -5.4, 0.5, 2.6, 2.8, (side, x, y, w, h) {
                if (side != Side.left && side != Side.right) return c[2];
                final back = side == Side.right ? w - 1 - x : x;
                final edge = y == 0 || y == h - 1 || back == w - 1;
                if (edge && back > 3) return clear;
                return edge ? c[2] : shade(c[0], 1.08);
              }, detail: 2),
            ],
          ),
        ],
      ),
    ),
  ),
  Design(
    'bee_slippers',
    CosmeticSlot.boots,
    names: [
      'Bee Slippers',
      'Bijenpantoffels',
      'Chaussons abeille',
      'Pantuflas de abeja',
      '蜜蜂拖鞋',
    ],
    looks: {
      // Fur, stripes, eyes, the leaf they sit on.
      'honey': [0xFFF6BE3B, 0xFF5A2E18, 0xFF86D6E6, 0xFF4F9A34],
      'strawberry': [0xFFFFA6B8, 0xFFB03A52, 0xFFFFF0D8, 0xFF63A84A],
      'moonbee': [0xFFB9B4F2, 0xFF3B3370, 0xFFFFE27A, 0xFF3C8C86],
    },
    build: (s, c) {
      final leaves = leafTones(c[3]);
      return s.pair(
        CosmeticPart(
          bone: _leg,
          cubes: [
            s.box(-0.04, 0, -2.9, 4.85, 3, 7.4, (side, x, y, w, h) {
              final n = noise(x, y, side.index + 2);
              if (side == Side.front) {
                if (y >= 1 && y <= 3 && (x <= 1 || x >= w - 2)) {
                  final glint = y == 1 && (x == 0 || x == w - 2);
                  return glint ? c[2] : 0xFF251B2B;
                }
                if (y == h - 2 && x > 3 && x < w - 4) return shade(c[1], 0.9);
                return shade(c[0], 1.12 - y * 0.04 + n * 0.08);
              }
              final back = switch (side) {
                Side.right => w - 1 - x,
                Side.left => x,
                Side.top => h - 1 - y,
                Side.bottom => y,
                _ => 12,
              };
              final dark = side == Side.back || back ~/ 3 % 2 == 1;
              return shade(
                dark ? c[1] : c[0],
                (side == Side.top ? 1.1 : 1.05 - y * 0.05) + n * 0.12,
              );
            }, detail: 1.8),
            // A cuff of leaves around the ankle.
            s.box(-0.04, 2.5, -2.6, 4.64, 1.9, 5.2, (side, x, y, w, h) {
              if (side == Side.bottom) return clear;
              final a = girth(side, x, w, w);
              if (y == 0 && noise(a, 1, 4) > 0.5) return clear;
              if (y == h - 1 && a % 3 == 0) return clear;
              return oneOf(leaves, noise(a, y, 6));
            }, detail: 2),
            // The sting.
            s.box(2, 1.1, -3.9, 0.7, 0.7, 1.1, metal(0xFF2B2230), detail: 1.5),
            for (final x in const [0.5, 3.2])
              s.box(x, 0, 4.3, 1, 0.7, 0.7, cloth(shade(c[1], 0.8))),
          ],
          parts: [
            for (final (x, tilt) in const [(0.9, 16.0), (2.7, -16.0)])
              CosmeticPart(
                pivot: [x + 0.2, 2.9, 4],
                turn: [30, 0, tilt],
                waves: [wave(MotionAxis.rx, 9, 1.3, tilt / 60)],
                cubes: [
                  s.box(
                    x,
                    2.8,
                    3.8,
                    0.4,
                    2,
                    0.4,
                    cloth(0xFF231A28),
                    detail: 1.5,
                  ),
                  s.box(
                    x - 0.2,
                    4.6,
                    3.6,
                    0.8,
                    0.8,
                    0.8,
                    cloth(0xFF231A28),
                    detail: 1.5,
                  ),
                ],
              ),
            // One wing on each side of the pair.
            for (final (z, tilt, at) in const [
              (-2.8, 14.0, 0.0),
              (-0.6, -8.0, 0.3),
            ])
              CosmeticPart(
                pivot: [4.4, 2.9, z + 1.2],
                turn: [22, 18, tilt],
                waves: [wave(MotionAxis.rz, 16, 0.4, at)],
                cubes: [
                  s.box(4.3, 2.8, z, 3.8, 0.25, 2.4, (side, x, y, w, h) {
                    if (side != Side.top && side != Side.bottom) return clear;
                    final corner = x >= w - 1 && (y == 0 || y == h - 1);
                    if (corner) return clear;
                    return (x + y) % 4 == 0 ? 0xFFC9DEEE : 0xFFF6FBFF;
                  }, detail: 2),
                ],
              ),
          ],
        ),
      );
    },
  ),
];
