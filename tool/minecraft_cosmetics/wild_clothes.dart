import 'package:luma/features/plugins/installed/minecraft_launcher/logic/wardrobe/cosmetics.dart';

import 'studio.dart';

const _body = AvatarBone.body;
const _arm = AvatarBone.leftArm;
const _leg = AvatarBone.leftLeg;

/// Around the body, a texel for every pixel of it.
CosmeticCube _torso(
  Studio s,
  Paint paint, {
  double grow = 0.568,
  bool glow = false,
}) => s.box(-4, 12, -2, 8, 12, 4, paint, grow: grow, glow: glow);

/// A sleeve around the left arm, [long] pixels from the shoulder down.
CosmeticCube _sleeve(
  Studio s,
  double long,
  Paint paint, {
  double grow = 0.5,
  bool glow = false,
}) => s.box(4, 24 - long, -2, 4, long, 4, paint, grow: grow, glow: glow);

/// A box around one leg. It runs a hair past the inside of the leg, so it is
/// never in the same place as the skin, and the left one is a hair thicker, so
/// the two are not in the same place either where they meet.
CosmeticCube _legging(
  Studio s,
  bool left,
  double y,
  double h,
  Paint paint, {
  double grow = 0.42,
  bool glow = false,
}) {
  final out = left ? grow + 0.03 : grow;
  final inner = grow <= 0.42 ? 0.04 : 0.04 + (grow - 0.42) * 0.6;
  return s.box(
    left ? out - inner : -4,
    y,
    -2,
    4 + inner - out,
    h,
    4,
    paint,
    grow: out,
    glow: glow,
  );
}

/// Both legs, each with a look of its own.
List<CosmeticPart> _legs(
  CosmeticPart Function(AvatarBone bone, bool left) leg,
) => [leg(_leg, true), leg(AvatarBone.rightLeg, false)];

/// One drawing over both legs: eight texels wide in front, and four for the
/// outside of each leg.
Paint _overLegs(
  bool left, {
  required List<String> front,
  required List<String> right,
  required List<String> outer,
  required Map<String, int> key,
  required Paint under,
}) => (side, x, y, w, h) {
  final all = {...key, '_': clear};
  final found = switch (side) {
    Side.front => drawing(front, all, left ? x + 4 : x, y),
    Side.back => drawing(front, all, left ? 3 - x : 7 - x, y),
    Side.left when left => drawing(outer, all, x, y),
    Side.right when !left => drawing(right, all, x, y),
    _ => null,
  };
  return found ?? under(side, x, y, w, h);
};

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
      const night = 0xFF120820;
      final key = {
        'l': c[2],
        'p': c[1],
        'm': c[0],
        'd': c[3],
        'k': night,
        'n': mix(night, c[5], 0.6),
      };
      // Wool that gets darker step by step on its way to the hem.
      Paint wool(double to) => (side, x, y, w, h) {
        if (side == Side.top) return shade(c[4], 0.96 + noise(x, y, 2) * 0.12);
        final down = side == Side.bottom ? 1.0 : y / (h - 1) * to;
        final n = blotches(x, y, 1.7, side.index + 3) * 0.4 - 0.2;
        final step = ((down + n) * 5).round().clamp(0, 5) / 5;
        return mix(c[4], c[5], step);
      };
      const ring = [
        '........',
        '........',
        '........',
        '.l....l.',
        '.pp..lp.',
        'mp.kk.pl',
        'pmkkkkmp',
        '.pkkkkp.',
        '.mmkkkm.',
        '.dmkkmp.',
        '..mmdm..',
        '...d....',
      ];
      const spark = ['..mkkp..', '...pm...', '...m....'];
      final burning = drawn(
        {
          Side.front: [
            for (var y = 0; y < ring.length; y++)
              y < spark.length ? spark[y] : ring[y],
          ],
          Side.back: ring,
        },
        key,
        (side, x, y, w, h) => clear,
      );
      // How high the fire stands around the sleeve.
      const tongues = [2, 3, 3, 1, 3, 2, 4, 2, 1, 3, 2, 2, 3, 1, 2, 3];
      return [
        CosmeticPart(
          bone: _body,
          cubes: [
            _torso(s, wool(1)),
            _torso(
              s,
              (side, x, y, w, h) {
                final color = burning(side, x, y, w, h);
                return color == night ? clear : color;
              },
              grow: 0.645,
              glow: true,
            ),
            // What is inside the ring does not give any light at all.
            _torso(s, (side, x, y, w, h) {
              final color = burning(side, x, y, w, h);
              return color == night ? night : clear;
            }, grow: 0.61),
          ],
        ),
        ...s.pair(
          CosmeticPart(
            bone: _arm,
            cubes: [
              _sleeve(
                s,
                9,
                layered(wool(0.7), (side, x, y, w, h) {
                  if (side == Side.bottom) return night;
                  if (side == Side.top || y < 5) return null;
                  if (y == 5) return night;
                  return mix(night, c[5], y == 8 ? 1 : 0.45 + (x % 3) * 0.1);
                }),
              ),
              s.box(
                4,
                19,
                -2,
                4,
                4,
                4,
                (side, x, y, w, h) {
                  if (!around.contains(side)) return clear;
                  final a = girth(side, x, w, w);
                  final up = h - 1 - y, tall = tongues[a];
                  if (up >= tall) return clear;
                  if (up == 0) return a % 3 == 1 ? c[1] : c[0];
                  if (up == tall - 1) return a.isEven ? c[1] : c[0];
                  return noise(a, y, 2) > 0.5 ? c[2] : c[1];
                },
                grow: 0.78,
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
      final leaves = [
        shade(c[0], 0.56),
        shade(c[0], 0.78),
        c[0],
        mix(c[0], c[1], 0.32),
      ];
      final key = {
        'l': leaves[0],
        'g': leaves[1],
        'G': leaves[2],
        'L': leaves[3],
        'y': mix(c[1], 0xFFFFFFFF, 0.34),
        'o': shade(mix(c[1], 0xFFE04A00, 0.45), 1),
        'k': shade(c[2], 0.48),
        'r': shade(c[2], 0.82),
        'B': shade(c[3], 0.56),
        'v': shade(c[3], 0.72),
        'b': shade(c[3], 0.95),
        'f': mix(c[3], c[4], 0.45),
        'F': c[4],
        'P': c[5],
        'a': c[6],
        'A': mix(c[6], c[5], 0.25),
        'e': 0xFF43105E,
      };
      // A stream falls into a pool, and someone looks over the edge of it.
      const front = [
        'gGLLgvvg',
        'GLyrkBvG',
        'gGrokvBg',
        'LgLkrBvG',
        'grGrkvBl',
        'kLokrkBo',
        'rkakkkak',
        'yrAePPeA',
        'FfaPPPPa',
        'fFffFfff',
        'bfFfgGlG',
        'vFfblLgg',
      ];
      const back = [
        'gGlgLGgl',
        'LgGrgkGg',
        'gkrGkrLg',
        'GrkgrkgG',
        'ykrLkrrg',
        'rkrokkrL',
        'krrkrrko',
        'rGkrkrGk',
        'GgLrkGgl',
        'gLgGrgLg',
        'lgGLgGlG',
        'GlgLglgG',
      ];
      // What hangs below the hem, in front and behind.
      const falls = ['bFfbgLgG', 'vfFblg.g', '.bfv.G.l', '..f..g..'];
      const roots = ['gLlgGgLg', 'G.gl.gGl', 'g..g..l.', '.......g'];
      CosmeticPart hem(double z, List<String> rows, double at) => CosmeticPart(
        pivot: [0, 12, z],
        waves: [wave(MotionAxis.rx, 2.4, 3.1, at)],
        cubes: [
          s.box(
            -4.5,
            7.6,
            z,
            9,
            4,
            0,
            (side, x, y, w, h) => drawing(rows, key, x, y) ?? clear,
            detail: 8 / 9,
          ),
        ],
      );
      // How far the vines hang down the arm; they start below the shoulder.
      const vines = [3, 1, 5, 2, 3, 1, 4, 2, 2, 5, 1, 3, 2, 4, 1, 3];
      return [
        CosmeticPart(
          bone: _body,
          cubes: [
            _torso(
              s,
              drawn(
                const {Side.front: front, Side.back: back},
                key,
                (side, x, y, w, h) => switch (side) {
                  Side.bottom => clear,
                  Side.top => specks(leaves, seed: 3)(side, x, y, w, h),
                  _ =>
                    y < 4 || y > 8
                        ? specks(leaves, seed: 5)(side, x, y, w, h)
                        : (x + y).isEven
                        ? key['k']!
                        : key['r']!,
                },
              ),
            ),
          ],
          parts: [hem(2.74, falls, 0), hem(-2.74, roots, 0.4)],
        ),
        ...s.pair(
          CosmeticPart(
            bone: _arm,
            cubes: [
              s.box(4, 13, -2, 4, 9, 4, (side, x, y, w, h) {
                if (!around.contains(side)) return clear;
                final a = girth(side, x, w, w);
                final end = vines[a];
                if (y > end + 1) return clear;
                if (y == end + 1) {
                  return a % 3 == 0
                      ? key['y']!
                      : a % 3 == 1 && end > 3
                      ? key['o']!
                      : clear;
                }
                final n = noise(a, y, 7);
                return y < 2 && n < 0.8 ? leaves[1 + a % 2] : oneOf(leaves, n);
              }, grow: 0.45),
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
      final hills = mix(c[5], c[1], 0.62);
      final key = {
        'S': c[0],
        's': mix(c[0], c[1], 0.55),
        'i': c[1],
        'w': c[2],
        'W': mix(c[2], c[1], 0.45),
        't': hills,
        'T': mix(hills, c[2], 0.3),
        'e': c[6],
        'E': shade(c[6], 0.72),
        'b': shade(c[3], 0.94),
        'B': shade(c[3], 0.72),
        'y': c[4],
        'g': c[5],
        'G': mix(c[5], 0xFFB8FF5A, 0.4),
        'd': shade(c[7], 0.78),
        'D': shade(c[7], 0.94),
        'o': mix(c[8], 0xFFFFC22E, 0.45),
        'O': shade(c[8], 0.9),
      };
      // The land from the right hand to the left one: sea and clouds on one
      // side, hills in steps up to the lava on the other.
      const land = [
        'SSss'
            'siwissiw'
            'GgGG',
        'SsSs'
            'ssWiwwsi'
            'gGeg',
        'iwwW'
            'iwisiiWG'
            'GEed',
        'wwww'
            'isisiwGg'
            'egGe',
        'wwwi'
            'iisiiGgG'
            'gGeE',
        'TtTT'
            'TiTTGgee'
            'GgeG',
        'tTtt'
            'teetgeGg'
            'eegG',
        'eeee'
            'eebyeEge'
            'gEoe',
        'bbbb'
            'bbbyyeed'
            'eOoO',
        'bBbB'
            'bBbyDedD'
            'oOoO',
        'BbBB'
            'BbyDdDDd'
            'dDdd',
        'dDdd'
            'DdDdDdDD'
            'DdDd',
      ];
      // The same land for a box [from] columns along; behind the player it
      // is seen from the other side.
      Paint piece(int from, int w) => (side, x, y, _, h) {
        if (side == Side.bottom) return key['d']!;
        final row = side == Side.top ? 0 : y;
        final column = switch (side) {
          Side.front || Side.top => from + x,
          Side.back => from + w - 1 - x,
          Side.right => from + (noise(x, y, 3) * 3.9).floor(),
          Side.left => from + w - 1 - (noise(x, y, 4) * 3.9).floor(),
          Side.bottom => from,
        };
        return drawing(land, key, column, row) ?? clear;
      };
      Paint only(String letters, Paint paint) => (side, x, y, w, h) {
        final color = paint(side, x, y, w, h);
        return letters.split('').any((l) => key[l] == color) ? color : clear;
      };
      CosmeticCube arm(double x, Paint paint, {double grow = 0.5}) =>
          s.box(x, 14, -2, 4, 10, 4, paint, grow: grow, glow: grow > 0.5);
      return [
        CosmeticPart(
          bone: _body,
          cubes: [
            _torso(s, piece(4, 8)),
            // The clouds stand out a little.
            _torso(s, (side, x, y, w, h) {
              if (side != Side.front && side != Side.back) return clear;
              return only('w', piece(4, 8))(side, x, y, w, h);
            }, grow: 0.7),
          ],
        ),
        CosmeticPart(bone: AvatarBone.rightArm, cubes: [arm(-8, piece(0, 4))]),
        CosmeticPart(
          bone: _arm,
          cubes: [
            arm(4, piece(12, 4)),
            arm(4, only('oO', piece(12, 4)), grow: 0.6),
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
      final gold = [
        shade(c[1], 0.52),
        shade(c[1], 0.76),
        c[1],
        mix(c[1], 0xFFFFE9A0, 0.62),
      ];
      final gem = [
        mix(c[2], c[0], 0.45),
        shade(c[0], 0.9),
        c[0],
        mix(c[0], 0xFFFFFFFF, 0.6),
      ];
      return [
        CosmeticPart(
          bone: _body,
          cubes: [
            s.box(-4, 11.63, -2, 8, 2.74, 4, (side, x, y, w, h) {
              if (!around.contains(side)) return gold[0];
              final a = girth(side, x, 8, 4);
              if (y == 0) return a % 4 == 1 ? gold[2] : gold[3];
              if (y == 2) return a % 3 == 0 ? gold[1] : gold[2];
              // Two stones and a bit of gold, all the way round.
              return switch (a % 4) {
                0 => gem[1],
                1 => gem[3],
                2 => gem[2],
                _ => gold[1],
              };
            }, grow: 0.913),
          ],
          parts: [
            for (final (x, long, every, at) in const [
              (-1.5, 6.0, 2.9, 0.0),
              (0.3, 5.0, 3.3, 0.35),
            ])
              CosmeticPart(
                pivot: const [0, 12, 3.13],
                turn: const [-6, 0, 0],
                waves: [
                  wave(MotionAxis.rx, 2.4, every, at),
                  wave(MotionAxis.rz, 1.6, every * 1.4, at),
                ],
                cubes: [
                  s.box(
                    x,
                    (x > 0 ? 11.95 : 12) - long,
                    3.03 + x * 0.04,
                    2,
                    long,
                    0.3,
                    (side, x, y, w, h) => (x + y ~/ 2).isEven
                        ? shade(c[2], 0.72)
                        : mix(c[2], c[0], 0.22),
                  ),
                ],
              ),
            // The buckle, on its corner.
            CosmeticPart(
              pivot: const [0.2, 12.9, 3],
              turn: const [0, 0, -36],
              cubes: [
                s.box(-1.8, 10.9, 2.83, 4, 4, 1.4, (side, x, y, w, h) {
                  if (side == Side.top || side == Side.left) return gold[1];
                  if (side != Side.front) return gold[0];
                  if (y == 0 || x == 0) return x + y < 3 ? gold[3] : gold[2];
                  return x == 3 || y == 3 ? gold[1] : gold[2];
                }),
                s.box(
                  -0.8,
                  11.9,
                  3.43,
                  2,
                  2,
                  1,
                  (side, x, y, w, h) => side == Side.front
                      ? gem[const [3, 2, 2, 0][y * 2 + x]]
                      : gem[1],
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
      final pale = mix(c[1], 0xFFFFFFFF, 0.5);
      final blossom = [
        mix(c[0], 0xFFD0306A, 0.55),
        c[0],
        mix(c[0], 0xFFFFFFFF, 0.24),
        mix(c[0], 0xFFFFFFFF, 0.5),
        mix(c[0], 0xFFD0306A, 0.25),
      ];
      final sky = [shade(c[1], 0.84), c[1], mix(c[1], pale, 0.5)];
      // An orchard all the way round: [a] texels along and [y] down.
      int orchard(int a, int y, int lawn, int seed) {
        final n = noise(a, y, seed);
        final step = (a ~/ 3).isEven ? 0 : 1;
        final down = y - lawn - step;
        if (down >= 2) return blossom[n > 0.6 ? 0 : 1];
        if (down == 1) return shade(c[4], n > 0.6 ? 1.12 : 0.92);
        if (down >= 0) return shade(c[3], n > 0.5 ? 1.1 : 0.82);
        if (y == 0 || y == 1 && n > 0.45) return oneOf(sky, n);
        if (down >= -4) {
          if (a % 4 == 1) return down > -4 || n > 0.5 ? c[2] : blossom[0];
          return n > 0.5 ? oneOf(blossom, n * 2 - 1) : pale;
        }
        return n > 0.94 ? pale : oneOf(blossom, n / 0.94);
      }

      Paint planted(int w, int d, int lawn, int seed) => (side, x, y, _, h) {
        if (side == Side.bottom) return clear;
        final a = girth(side, x, w, d);
        if (side == Side.top) return oneOf(sky, noise(x, y, 8));
        // Petals fall off the hem.
        if (y == h - 1 && a.isOdd) return clear;
        return orchard(a, y, lawn, seed);
      };
      // Petals that came loose, a little off the cloth.
      Paint loose(int w, int d, int seed) => (side, x, y, _, h) {
        if (!around.contains(side) || y < 2) return clear;
        final n = noise(girth(side, x, w, d), y, seed);
        return n > 0.9 ? blossom[2 + (n * 100).floor() % 2] : clear;
      };
      CosmeticPart fringe(double z, double at) => CosmeticPart(
        pivot: [0, 12, z],
        waves: [wave(MotionAxis.rx, 4, 2.7, at)],
        cubes: [
          s.box(-4.5, 8.6, z, 9, 3, 0, (side, x, y, w, h) {
            final long = const [3, 1, 2, 3, 1, 3, 2, 3, 1][x];
            return y < long ? blossom[1 + (x + y) % 3] : clear;
          }),
        ],
      );
      return [
        CosmeticPart(
          bone: _body,
          cubes: [
            _torso(s, planted(8, 4, 8, 1)),
            _torso(s, loose(8, 4, 31), grow: 0.783),
          ],
          parts: [fringe(2.74, 0), fringe(-2.74, 0.4)],
        ),
        ...s.pair(
          CosmeticPart(
            bone: _arm,
            cubes: [
              _sleeve(s, 11, planted(4, 4, 7, 5)),
              _sleeve(s, 11, loose(4, 4, 37), grow: 0.783),
            ],
          ),
        ),
        // The hood is up, with grass along its edge.
        CosmeticPart(
          bone: AvatarBone.head,
          cubes: [
            s.box(-4, 24, -4, 8, 8, 8, (side, x, y, w, h) {
              if (side == Side.bottom || side == Side.front) return clear;
              final edge = switch (side) {
                Side.right => w - 1 - x,
                Side.left => x,
                Side.top => h - 1 - y,
                _ => 9,
              };
              final n = noise(x, y, side.index + 20);
              if (edge == 0) return shade(c[3], n > 0.5 ? 1 : 0.82);
              if (edge == 1 && n > 0.4) return pale;
              if (n > 0.9) return blossom[1];
              return oneOf(sky, blotches(x, y, 1.6, side.index + 2));
            }, grow: 0.835),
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
      'red': [0xFFFF1014, 0xFF2C2A2E, 0xFF4A2E1C, 0xFFB98339, 0xFFF7A24A],
      'frost': [0xFF35C3F0, 0xFF263042, 0xFF2F3A4C, 0xFFA9B8CC, 0xFF8FE6FF],
      'royal': [0xFFE2B33C, 0xFF35214E, 0xFF45291F, 0xFFD9A648, 0xFFE58BFF],
    },
    build: (s, c) {
      final key = {
        'r': c[0],
        'R': shade(c[0], 0.62),
        'k': shade(c[1], 0.62),
        'n': c[1],
        'h': mix(c[1], 0xFF808080, 0.14),
        'b': shade(c[2], 0.66),
      };
      // The left half, from the outside to the opening in the middle.
      const lapel = [
        'krr_',
        'krb_',
        'nrb_',
        'nrk_',
        'nrn_',
        'rrr_',
        'rkr_',
        'Rkn_',
        'nRk_',
        'nkR_',
        'knR_',
        'hnR_',
      ];
      const tail = ['nkR_', 'RnR_', 'Rkn_', '.Rk_', '.RR_', '..R_'];
      Paint half(List<String> rows) => (side, x, y, w, h) {
        final from = x < w ~/ 2 ? x : w - 1 - x;
        return drawing(rows, {...key, '_': clear}, from, y) ?? clear;
      };
      Paint striped([int seed = 0]) => (side, x, y, w, h) {
        final n = noise(x, y ~/ 3, seed + side.index);
        return x.isEven
            ? (n > 0.5 ? key['h']! : c[1])
            : (n > 0.6 ? c[1] : key['k']!);
      };
      Paint lamp() => (side, x, y, w, h) {
        final edgeX = x == 0 || x == w - 1, edgeY = y == 0 || y == h - 1;
        if (edgeX && edgeY) return shade(c[3], (x + y) == 0 ? 1.06 : 0.78);
        if (edgeX || edgeY) return shade(c[2], (x + y).isEven ? 0.72 : 1);
        if (x == 1 && y == 1) return mix(c[4], 0xFFFFF0B0, 0.55);
        return x == 1 || y == 1 ? c[4] : shade(c[4], 0.86);
      };
      Paint flame() =>
          (side, x, y, w, h) => x > 0 && x < w - 1 && y > 0 && y < h - 1
          ? lamp()(side, x, y, w, h)
          : clear;
      return [
        CosmeticPart(
          bone: _body,
          cubes: [
            _torso(s, (side, x, y, w, h) {
              if (side == Side.bottom) return clear;
              if (side == Side.front) return half(lapel)(side, x, y, w, h);
              if (side == Side.back) {
                if (y == 0 || y == 3 && x > 1 && x < 6) return c[0];
                if (y > 6 && (x == 3 || x == 4)) return key['R']!;
              }
              return striped(3)(side, x, y, w, h);
            }),
          ],
          parts: [
            // The tails hang down in front and behind.
            for (final (z, rows, at) in const [
              (2.72, tail, 0.2),
              (-2.72, tail, 0.0),
            ])
              CosmeticPart(
                pivot: [0, 12, z],
                waves: [wave(MotionAxis.rx, 2.2, 3, at)],
                cubes: [
                  s.box(-4.5, 5, z, 9, 6.6, 0, half(rows), detail: 8 / 9),
                ],
              ),
          ],
        ),
        ...s.pair(
          CosmeticPart(
            bone: _arm,
            cubes: [
              _sleeve(
                s,
                10,
                layered(striped(9), (side, x, y, w, h) {
                  if (!around.contains(side)) return null;
                  if (y == h - 1) return c[0];
                  if (y == 5) return key['b'];
                  return side == Side.left && x == 1 && y > 5 ? c[0] : null;
                }),
              ),
              s.box(3.5, 19.6, -2.5, 5, 5, 5, lamp(), grow: 0.3),
              s.box(3.5, 19.6, -2.5, 5, 5, 5, flame(), grow: 0.34, glow: true),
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
      final puff = [
        mix(c[0], 0xFFC87848, 0.42),
        mix(c[0], 0xFFC87848, 0.2),
        c[0],
        mix(c[0], 0xFFFFFFFF, 0.24),
      ];
      final key = {
        'q': puff[0],
        'p': puff[1],
        'P': puff[2],
        'n': c[1],
        'N': shade(c[1], 0.6),
        'y': c[2],
        'Y': mix(c[2], 0xFFFFD84A, 0.45),
        'O': mix(c[2], 0xFFD06000, 0.6),
      };
      Paint puffed(int seed) => (side, x, y, w, h) {
        if (side == Side.bottom) return puff[0];
        final n = blotches(x, y, 1.8, seed + side.index);
        return puff[(3.4 - y / h * 1.4 - n * 1.5).round().clamp(0, 3)];
      };
      const front = [
        'NnyYYynN',
        'nnYYyynn',
        'nnyYYynn',
        'nnOyyOnn',
        'nn_OO_nn',
        'pn_Oy_np',
        'pn__yynq',
        'Pp__yy_p',
        'pq__O__P',
        'qp____np',
        'pP____pq',
        'np____pp',
      ];
      const back = ['NnnNnnnN', 'nnnnNnnn', 'nNnnnnNn', 'pnnnnnnp', 'PpnnnnpP'];
      return [
        CosmeticPart(
          bone: _body,
          cubes: [
            _torso(
              s,
              drawn(
                const {Side.front: front, Side.back: back},
                key,
                (side, x, y, w, h) => switch (side) {
                  Side.bottom => clear,
                  Side.top => c[1],
                  _ => puffed(4)(side, x, y, w, h),
                },
              ),
            ),
          ],
          parts: [
            // It hangs open below the waist.
            ...s.pair(
              CosmeticPart(
                pivot: const [3, 12, 0],
                waves: [wave(MotionAxis.rx, 1.6, 3, 0.1)],
                cubes: [
                  s.box(2.6, 8.9, -2.68, 2.08, 3, 5.36, (side, x, y, w, h) {
                    if (side == Side.right || side == Side.bottom) return clear;
                    if (side == Side.top) return clear;
                    return puffed(8)(side, x, y + 3, w, h + 3);
                  }),
                ],
              ),
            ),
          ],
        ),
        ...s.pair(
          CosmeticPart(
            bone: _arm,
            cubes: [
              s.box(
                4,
                19,
                -2,
                4,
                5,
                4,
                layered(
                  puffed(1),
                  (side, x, y, w, h) =>
                      side == Side.top && x > 0 && x < 3 && y > 0 && y < 3
                      ? key[x == 1 ? 'y' : 'Y']
                      : null,
                ),
                grow: 0.5,
              ),
            ],
            parts: [
              // It slid down and bunches up at the elbow.
              CosmeticPart(
                pivot: const [6, 18, 0],
                turn: const [0, 0, 4],
                cubes: [
                  s.box(
                    3.8,
                    17.5,
                    -2.5,
                    5,
                    1.4,
                    5,
                    (side, x, y, w, h) => side == Side.top
                        ? shade(c[1], 0.6)
                        : (x + side.index) % 3 == 0
                        ? mix(c[1], 0xFFFFFFFF, 0.09)
                        : c[1],
                    grow: 0.5,
                  ),
                  s.box(
                    3.8,
                    13.6,
                    -2.5,
                    5,
                    4,
                    5,
                    layered(
                      puffed(2),
                      (side, x, y, w, h) =>
                          side == Side.left && x == 2 && y == 1 ? c[2] : null,
                    ),
                    grow: 0.35,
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
      final check = [
        c[2],
        mix(c[1], c[2], 0.45),
        c[1],
        mix(c[1], 0xFFE08850, 0.2),
      ];
      int flannel(int x, int y) => x % 4 == 1
          ? (y.isEven ? check[0] : check[1])
          : y % 3 == 2
          ? check[1]
          : x % 4 == 3
          ? check[2]
          : check[3];
      final denim = [
        shade(c[0], 0.66),
        shade(c[0], 0.8),
        c[0],
        mix(c[0], 0xFFFFFFFF, 0.12),
      ];
      final key = {
        'w': shade(c[3], 0.82),
        'W': c[3],
        'v': shade(c[3], 0.66),
        'D': denim[0],
        'd': denim[1],
      };
      const front = [
        'dddddddd',
        'dddddddd',
        '........',
        '........',
        '.wWW...D',
        '.vwW....',
        '....D...',
        '...DD...',
        '...D....',
        '...D....',
      ];
      const stripe = ['....', '....', '....', '.WW.', '.wW.', '.Ww.', '..W.'];
      // The shirt: around the hips, and its sleeves in front.
      const F = 1, K = 2;
      const shirt = [
        [0, 0, F, F, 0, F, F, F],
        [F, F, F, 0, 0, K, F, F],
        [F, F, K, 0, 0, 0, F, F],
        [K, K, 0, 0, 0, 0, K, K],
      ];
      Paint tied(bool left) => (side, x, y, w, h) {
        if (side == Side.front) {
          if (y >= shirt.length) return clear;
          final at = left ? x + 4 : x;
          return switch (shirt[y][at]) {
            F => flannel(at + y ~/ 3, y),
            K => check[0],
            _ => clear,
          };
        }
        if (side == Side.back) {
          final at = left ? 3 - x : 7 - x;
          final long = 5 - (at - 3.5).abs() * 0.6;
          return y < long ? flannel(at, y) : clear;
        }
        final outer = left ? Side.left : Side.right;
        if (side != outer || y < 1 || y > 3) return clear;
        return y == 3 ? check[0] : flannel(x + 2, y);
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
              2,
              4,
              (side, x, y, w, h) => flannel(girth(side, x, 8, 4), y),
              grow: 0.69,
            ),
          ],
        ),
        ..._legs(
          (bone, left) => CosmeticPart(
            bone: bone,
            cubes: [
              _legging(
                s,
                left,
                2,
                10,
                _overLegs(
                  left,
                  front: front,
                  right: stripe,
                  outer: stripe,
                  key: key,
                  under: patches(denim, seed: left ? 3 : 12),
                ),
              ),
              _legging(s, left, 4, 8, tied(left), grow: 0.625),
              // Turned up at the ankle.
              _legging(s, left, 1.2, 2, (side, x, y, w, h) {
                final outer = left ? Side.left : Side.right;
                if (side == outer && x == 2) return c[3];
                return y == 0
                    ? mix(c[0], 0xFFFFFFFF, x.isEven ? 0.14 : 0.08)
                    : c[0];
              }, grow: 0.555),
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
      final key = {
        'k': mix(c[0], 0xFF1C0200, 0.52),
        'd': mix(c[0], 0xFF1C0200, 0.32),
        'm': mix(c[0], 0xFF1C0200, 0.12),
        'r': mix(c[0], c[1], 0.16),
        'R': mix(c[0], c[1], 0.56),
      };
      // Folds down the middle, and worn on the thighs.
      const front = [
        'kddkkdkk',
        'dmmmmmmd',
        'mdmkdmdm',
        'dmdkkmmd',
        'mrmdkrdm',
        'mRrdkRrm',
        'mrRkkrmd',
        'dmrdkmrm',
        'dmmkddmd',
        'mdmdkmmd',
        'kdkkkkdk',
      ];
      const side = [
        'kkdk',
        'dmkd',
        'mddk',
        'kdmd',
        'dkdm',
        'mddd',
        'ddkm',
        'dmdd',
        'kddm',
        'dmdk',
        'kkdk',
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
              1,
              4,
              (side, x, y, w, h) =>
                  key[noise(x, 1, side.index) > 0.6 ? 'd' : 'k']!,
              grow: 0.5,
            ),
          ],
        ),
        ..._legs(
          (bone, left) => CosmeticPart(
            bone: bone,
            cubes: [
              _legging(
                s,
                left,
                2,
                10,
                _overLegs(
                  left,
                  front: front,
                  right: side,
                  outer: side,
                  key: key,
                  under: specks([key['k']!, key['d']!, key['m']!], seed: 3),
                ),
              ),
            ],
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
      final heat = [
        c[2],
        mix(c[2], c[0], 0.55),
        c[0],
        mix(c[0], c[1], 0.32),
        mix(c[0], c[1], 0.68),
      ];
      // Streams that cross each other, hottest where they meet.
      double hot(Side side, int x, int y, int seed) {
        final slow = blotches(x + y * 0.5, y, 2.4, seed + side.index);
        final fine = noise(x, y, seed + side.index + 3);
        return slow * 0.85 + fine * 0.3 - 0.2;
      }

      Paint molten(int seed) =>
          (side, x, y, w, h) => oneOf(heat, hot(side, x, y, seed));
      // Lumps of it stand off the leg.
      Paint lumps(int seed) => (side, x, y, w, h) {
        if (!around.contains(side)) return clear;
        final band = noise(side.index, y ~/ 3, seed + 5);
        if (band < 0.42 || noise(x ~/ 2, y ~/ 3, seed + 6) < 0.4) return clear;
        return oneOf(heat, hot(side, x, y, seed));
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
              1,
              4,
              (side, x, y, w, h) => heat[noise(x, 2, side.index) > 0.5 ? 1 : 0],
              grow: 0.5,
              glow: true,
            ),
          ],
        ),
        ..._legs((bone, left) {
          final seed = left ? 4 : 57;
          return CosmeticPart(
            bone: bone,
            cubes: [
              _legging(s, left, 2, 10, molten(seed), glow: true),
              _legging(s, left, 2, 10, lumps(seed), grow: 0.745, glow: true),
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
      // Glow in the cracks, stone, moss on it, gem, and the glow from its
      // darkest to its hottest.
      'amber': [
        0xFFF08A12,
        0xFF231529,
        0xFF1F4A42,
        0xFF9D4DFF,
        0xFFD65009,
        0xFFE66F0B,
        0xFFF7A20A,
      ],
      'frost': [
        0xFF3FC4F5,
        0xFF1B2036,
        0xFF34466E,
        0xFFFF6FC4,
        0xFF1C6FC0,
        0xFF2FA0E6,
        0xFF96E8FF,
      ],
      'crimson': [
        0xFFF0373F,
        0xFF1F1A22,
        0xFF4A2A3E,
        0xFFFFC93C,
        0xFFA81222,
        0xFFDC2A30,
        0xFFFF8648,
      ],
    },
    build: (s, c) {
      final key = {
        'k': shade(c[1], 0.62),
        'n': c[1],
        'b': mix(shade(c[1], 0.7), shade(c[0], 0.4), 0.45),
        't': shade(c[2], 0.74),
        'T': mix(c[2], 0xFF30A890, 0.14),
        'O': c[4],
        'o': c[5],
        'y': c[6],
      };
      // One thin crack on the right leg, a broad one on the left.
      const front = [
        'bOknbbOk',
        'kybbTooO',
        'nObkTnoo',
        'bobTtkyo',
        'kObTtnoy',
        'noknTkyo',
        'boktnnOo',
        'kybTnkoO',
        'ToktnTOk',
        'nyTknkbT',
      ];
      const right = [
        'bkbb',
        'ktTk',
        'bTtk',
        'ntTb',
        'bktk',
        'knbk',
        'knkn',
        'tkbk',
        'Ttkt',
        'kTtk',
      ];
      const left = [
        'kbkb',
        'bktT',
        'yktT',
        'obkt',
        'Okbk',
        'obnk',
        'ykbn',
        'kbtk',
        'ktTb',
        'TkbT',
      ];
      Paint lit(Paint paint) => (side, x, y, w, h) {
        final color = paint(side, x, y, w, h);
        return color == key['O'] || color == key['o'] || color == key['y']
            ? color
            : clear;
      };
      Paint gilded(int seed) => (side, x, y, w, h) {
        final n = noise(x, y, side.index + seed);
        if (side == Side.top || y == 0) return key[n > 0.8 ? 'y' : 'o']!;
        return key[n > 0.75 ? 'o' : 'O']!;
      };
      return [
        CosmeticPart(
          bone: _body,
          cubes: [
            s.box(-4, 12, -2, 8, 1, 4, gilded(1), grow: 0.55),
            // The clasp, with something alive inside.
            s.box(
              -2,
              10.6,
              2.3,
              4,
              5,
              1,
              drawn(
                const {
                  Side.front: ['nnkk', 'nkkk', 'nkkn', 'kkkk', 'kknk'],
                },
                key,
                (side, x, y, w, h) => shade(c[1], 0.5),
              ),
            ),
            s.box(
              -1,
              12.4,
              2.7,
              2,
              2,
              0.8,
              (side, x, y, w, h) =>
                  x == 0 ? mix(c[3], 0xFFFFFFFF, 0.08) : shade(c[3], 0.86),
              glow: true,
            ),
          ],
        ),
        ..._legs((bone, onLeft) {
          final stone = _overLegs(
            onLeft,
            front: front,
            right: right,
            outer: left,
            key: key,
            under: specks([
              key['k']!,
              key['n']!,
              key['b']!,
              key['t']!,
            ], seed: 6),
          );
          return CosmeticPart(
            bone: bone,
            cubes: [
              _legging(s, onLeft, 2, 10, stone),
              _legging(s, onLeft, 2, 10, lit(stone), grow: 0.48, glow: true),
              _legging(s, onLeft, 1, 2, gilded(4), grow: 0.75),
            ],
          );
        }),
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
        if (side == Side.bottom) return shade(c[0], 0.8);
        return x.isEven && y.isEven
            ? c[1]
            : x.isOdd && y.isOdd
            ? shade(c[0], 0.96)
            : mix(c[0], c[1], 0.5);
      };
      final snow = [shade(c[2], 0.93), shade(c[2], 0.97), c[2], c[2]];
      final eyes = c[2] & 0xFF < 0x60 ? 0xFFFFD95A : 0xFF45262E;
      const heart = ['#.#', '###', '.#.'];
      CosmeticPart floating(double y, double z, double at) => CosmeticPart(
        pivot: [5.2, y + 1.5, z],
        turn: const [0, 48, 0],
        waves: [
          wave(MotionAxis.py, 0.3, 2.8, at),
          wave(MotionAxis.rz, 6, 3.6, at),
        ],
        cubes: [
          s.box(4, y, z, 3, 3, 0.8, (side, x, y, w, h) {
            bool full(int x, int y) => drawing(heart, {'#': 1}, x, y) != null;
            final light = mix(c[3], 0xFFFFFFFF, 0.42);
            return switch (side) {
              Side.front || Side.back => full(x, y) ? c[3] : clear,
              Side.top => full(x, 0) ? light : clear,
              Side.bottom => full(x, 2) ? shade(c[3], 0.7) : clear,
              _ => y < 2 ? light : clear,
            };
          }),
        ],
      );
      return [
        CosmeticPart(
          bone: _body,
          cubes: [s.box(-4, 12, -2, 8, 1, 4, gingham(), grow: 0.5)],
          parts: [
            // Drawstrings.
            for (final (x, long, at) in const [
              (-1.9, 4.0, 0.0),
              (0.9, 4.0, 0.3),
            ])
              CosmeticPart(
                pivot: [x + 0.5, 12.6, 2.7],
                waves: [wave(MotionAxis.rx, 3, 2.5, at)],
                cubes: [
                  s.box(
                    x,
                    12.8 - long,
                    2.62,
                    1,
                    long,
                    0.3,
                    (side, x, y, w, h) => y == h - 1 ? 0xFFFFD9E4 : 0xFFFFF1F5,
                  ),
                ],
              ),
          ],
        ),
        ...s.legPair(
          CosmeticPart(
            bone: _leg,
            cubes: [
              _legging(s, true, 2, 10, gingham(), grow: 0.395),
              // A kitten on each foot.
              s.box(-0.08, -0.06, -2.65, 4.66, 3.0, 6.3, (side, x, y, w, h) {
                if (side == Side.front && y == 1 && (x == 1 || x == 4)) {
                  return eyes;
                }
                if (side == Side.front && y == 2 && x == 3) return c[4];
                return oneOf(snow, noise(x, y, side.index + 4));
              }),
              s.box(
                2.2,
                0.08,
                3.4,
                1,
                1,
                0.9,
                (side, x, y, w, h) => mix(c[4], c[3], 0.25),
              ),
            ],
            parts: [
              for (final (x, tilt) in const [(0.2, 8.0), (2.9, -8.0)])
                CosmeticPart(
                  pivot: [x + 0.8, 3, 2.8],
                  turn: [-14, 0, tilt],
                  waves: [wave(MotionAxis.rx, 5, 2.1, tilt / 40)],
                  cubes: [
                    s.box(
                      x - 0.1,
                      2.8,
                      2.3,
                      1.8,
                      2,
                      1,
                      (side, x, y, w, h) =>
                          side == Side.front && y == 1 && x == 0 ? c[4] : c[2],
                    ),
                  ],
                ),
              floating(8, 0.2, 0),
              floating(3.4, -0.4, 0.5),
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
    build: (s, c) => s.legPair(
      CosmeticPart(
        bone: _leg,
        cubes: [
          s.box(-0.04, -0.06, -2.8, 4.8, 3.06, 7.2, (side, x, y, w, h) {
            final rosy = mix(c[0], c[2], 0.28);
            if (side == Side.front) {
              if (y == 1 && (x == 1 || x == w - 1)) {
                return mix(c[1], 0xFF5060A8, 0.4);
              }
              if (y == 1 && x == 3) return rosy;
              return x + y == 0 ? mix(c[0], 0xFFFFFFFF, 0.16) : c[0];
            }
            if (side == Side.bottom) return shade(c[0], 0.7);
            if (side == Side.left && y == 1 && x > 1 && x < 5) {
              return mix(c[0], c[2], 0.7);
            }
            if (side == Side.left && y == 2 && x == 1) return c[2];
            final n = noise(x, y, side.index + 4);
            return n > 0.84 ? rosy : mix(c[0], 0xFFFFFFFF, n < 0.3 ? 0.1 : 0);
          }),
        ],
        parts: [
          // Gills, on the side where there is room for them.
          for (final (i, tilt) in const [(0, -14.0), (1, 12.0)])
            CosmeticPart(
              pivot: [4.6, 0.7 + i * 0.8, 2.6],
              turn: [0, -14, tilt],
              waves: [wave(MotionAxis.rz, 9, 2.3, i * 0.18)],
              cubes: [
                s.box(
                  4.5,
                  0.3 + i * 0.9,
                  1.6,
                  1.5,
                  0.6,
                  1,
                  (side, x, y, w, h) => x == 0 ? c[2] : mix(c[2], c[0], 0.35),
                ),
              ],
            ),
          // The tail, up behind the heel.
          CosmeticPart(
            pivot: const [2, 1.4, -2.7],
            turn: const [-16, 0, 0],
            waves: [wave(MotionAxis.ry, 16, 2.2)],
            cubes: [
              s.box(1.9, 0.6, -5.2, 0.4, 2, 3, (side, x, y, w, h) {
                final edge =
                    y == 0 && (side == Side.left || side == Side.right);
                return edge || side == Side.top ? c[2] : c[0];
              }),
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
      const night = 0xFF1C1824;
      final leaves = leafTones(c[3]);
      final light = mix(c[0], 0xFFFFF0A0, 0.35);
      final amber = mix(c[0], c[1], 0.35);
      final key = {
        'y': c[0],
        'Y': light,
        'a': amber,
        'k': night,
        'K': 0xFF342E3E,
        'c': c[2],
      };
      return s.legPair(
        CosmeticPart(
          bone: _leg,
          cubes: [
            s.box(
              -0.04,
              -0.06,
              -2.9,
              4.85,
              4.06,
              7.2,
              drawn(
                const {
                  Side.front: ['yYyYa', 'YaYyY', 'KcYck', 'kKykK'],
                },
                key,
                (side, x, y, w, h) {
                  if (side == Side.bottom) return shade(c[1], 0.7);
                  final back = switch (side) {
                    Side.right => w - 1 - x,
                    Side.left => x,
                    Side.top => h - 1 - y,
                    _ => 6,
                  };
                  final n = noise(x, y, side.index + 2);
                  if (back < 2) return n > 0.6 ? light : c[0];
                  if (back == 2 || back == 4) return n > 0.5 ? amber : c[0];
                  return shade(c[1], n > 0.6 ? 1.12 : 0.92);
                },
              ),
            ),
            // A cuff of leaves around the ankle.
            s.box(-0.04, 3.4, -2.6, 4.64, 2, 5.2, (side, x, y, w, h) {
              if (!around.contains(side)) return clear;
              final a = girth(side, x, w, w);
              if (y == 0 && noise(a, 1, 4) > 0.55) return clear;
              return leaves[1 + (noise(a, y, 6) * 2.99).floor()];
            }, grow: 0.12),
            // The sting.
            s.box(1.9, 1, -3.9, 1, 1, 1, (side, x, y, w, h) => night),
          ],
          parts: [
            // Feelers, in steps.
            for (final (x, at) in const [(0.5, 0.0), (3.0, 0.3)])
              CosmeticPart(
                pivot: [x + 0.5, 3.8, 4.2],
                waves: [wave(MotionAxis.rx, 7, 1.3, at)],
                cubes: [
                  s.box(x, 3.6, 4.2, 0.8, 1, 0.3, (side, x, y, w, h) => night),
                  s.box(
                    x + 0.2,
                    4.5,
                    4.6,
                    0.8,
                    1,
                    0.3,
                    (side, x, y, w, h) => 0xFF0C0A10,
                  ),
                ],
              ),
            // One wing on each side of the pair.
            for (final (z, tilt, at) in const [
              (-2.4, 8.0, 0.0),
              (-0.2, -6.0, 0.3),
            ])
              CosmeticPart(
                pivot: [4.6, 2.4, z + 0.7],
                turn: [0, 12, tilt],
                waves: [wave(MotionAxis.rz, 14, 0.4, at)],
                cubes: [
                  s.box(
                    4.6,
                    2.2,
                    z,
                    3,
                    0.5,
                    1.5,
                    (side, x, y, w, h) => x == 0 ? 0xFFE9E7D6 : 0xFFFFFFFF,
                  ),
                ],
              ),
          ],
        ),
      );
    },
  ),
];
