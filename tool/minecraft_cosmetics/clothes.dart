import 'package:luma/features/plugins/installed/minecraft_launcher/logic/wardrobe/cosmetics.dart';

import 'studio.dart';

const _body = AvatarBone.body;
const _arm = AvatarBone.leftArm;
const _leg = AvatarBone.leftLeg;

/// Both sleeves, ending above the hand. [paint] sees row 0 at the shoulder.
List<CosmeticPart> _sleeves(
  Studio s,
  Paint paint, {
  double grow = 0.5,
  double length = 10,
}) => s.pair(
  CosmeticPart(
    bone: _arm,
    cubes: [s.box(4, 24 - length, -2, 4, length, 4, paint, grow: grow)],
  ),
);

/// [paint] with its last [rows] rows in [color], like a cuff or a hem.
Paint _hemmed(Paint paint, int color, [int rows = 1]) => layered(
  paint,
  (side, x, y, w, h) => around.contains(side) && y >= h - rows
      ? shade(color, x.isEven ? 1.02 : 0.9)
      : null,
);

final clothesDesigns = [
  Design(
    'scarf',
    CosmeticSlot.neck,
    names: ['Scarf', 'Sjaal', 'Écharpe', 'Bufanda', '围巾'],
    looks: {
      'red': [0xFFC23B48, 0xFFF3E9DC],
      'autumn': [0xFFD98534, 0xFF7A3B22],
      'blue': [0xFF3F6FB5, 0xFFDCE8F5],
      'green': [0xFF3F8460, 0xFFE9DFA8],
    },
    build: (s, c) {
      Paint striped({bool across = false}) => (side, x, y, w, h) {
        final along = across ? y : x;
        final base = along % 6 >= 4 ? c[1] : c[0];
        return knit(base)(side, x, y, w, h);
      };
      Paint tail() => (side, x, y, w, h) {
        if (side == Side.top) return striped(across: true)(side, x, y, w, h);
        if (side == Side.bottom) {
          return x.isEven ? knit(c[1])(side, x, y, w, h) : clear;
        }
        if (y >= h - 2) {
          final even = switch (side) {
            Side.front => x.isEven,
            Side.back => (w - 1 - x).isEven,
            Side.right => true,
            _ => false,
          };
          return even ? knit(c[1])(side, x, y, w, h) : clear;
        }
        return striped(across: true)(side, x, y, w, h);
      };
      return [
        CosmeticPart(
          bone: _body,
          cubes: [s.box(-4.9, 22.1, -4.6, 9.8, 2.8, 9.2, striped(), detail: 1.4)],
          parts: [
            CosmeticPart(
              pivot: const [2.4, 23, 4.2],
              turn: const [-3, 0, 5],
              waves: [wave(MotionAxis.rx, 4, 2.6), wave(MotionAxis.rz, 2, 3.7)],
              cubes: [s.box(1, 13.6, 4.1, 3, 9.4, 0.9, tail(), detail: 1.4)],
            ),
            CosmeticPart(
              pivot: const [1.4, 23, 4],
              turn: const [-1, 0, -7],
              waves: [wave(MotionAxis.rx, 3, 2.9, 0.3)],
              cubes: [s.box(-0.4, 16.4, 3.6, 3, 6.6, 0.8, tail(), detail: 1.4)],
            ),
          ],
        ),
      ];
    },
  ),
  Design(
    'bow_tie',
    CosmeticSlot.neck,
    names: ['Bow Tie', 'Vlinderdas', 'Nœud papillon', 'Pajarita', '蝴蝶领结'],
    looks: {
      'red': [0xFFC23B48],
      'black': [0xFF2B2933],
      'violet': [0xFF8A63E0],
    },
    build: (s, c) => [
      CosmeticPart(
        bone: _body,
        cubes: [
          s.box(
            -0.7,
            21.6,
            2.9,
            1.4,
            1.5,
            1.1, //
            cloth(shade(c[0], 0.85)),
            detail: 2,
          ),
        ],
        parts: s.pair(
          CosmeticPart(
            pivot: const [0.6, 22.3, 3.3],
            turn: const [0, 8, 4],
            cubes: [
              s.box(
                0.6,
                21.1,
                2.9,
                2.4,
                2.5,
                0.8, //
                layered(cloth(c[0]), (side, x, y, w, h) {
                  final edge = y == 0 || y == h - 1;
                  if (side == Side.top || side == Side.bottom) {
                    return x < 2 ? clear : null;
                  }
                  if (side == Side.right) return edge ? clear : null;
                  if (side == Side.left) return null;
                  final inner = side == Side.front ? x < 2 : w - 1 - x < 2;
                  if (inner && edge) return clear;
                  return inner && side == Side.front ? shade(c[0], 0.75) : null;
                }),
                detail: 2,
              ),
            ],
          ),
        ),
      ),
    ],
  ),
  Design(
    'moon_pendant',
    CosmeticSlot.neck,
    names: [
      'Moon Pendant',
      'Maanhanger',
      'Pendentif lune',
      'Colgante de luna',
      '月亮吊坠',
    ],
    looks: {
      'gold': [0xFFF0B93A, 0xFFFFE9A6],
      'silver': [0xFFC6CEDC, 0xFFE8F4FF],
      'violet': [0xFF7C5AD9, 0xFFE3D6FF],
    },
    build: (s, c) {
      // Links that go round the chain, so it looks the same from every side.
      int links(Side side, int x, int y, int w, int h) => shade(
        c[0],
        (y.isEven ? 1.15 : 0.82) - (side == Side.front ? 0 : 0.08),
      );
      // Solid all the way through. It glows, so its sides need their own shade.
      Paint moon(int row) => (side, x, y, w, h) => shade(
        c[1],
        switch (side) {
          Side.top => 1.15,
          Side.front || Side.back => 1.12 - (row + y) * 0.035,
          Side.left || Side.right => 0.84,
          Side.bottom => 0.74,
        },
      );
      const cell = 0.4;
      CosmeticCube piece(int x, int y, int w, int h) => s.box(
        x * cell - 1.6,
        18.4 - (y + h) * cell,
        2.3,
        w * cell,
        h * cell,
        1.05,
        moon(y),
        detail: 2.5,
        glow: true,
      );
      return [
        CosmeticPart(
          bone: _body,
          cubes: [
            piece(2, 0, 4, 1),
            piece(1, 1, 4, 1),
            piece(0, 2, 3, 4),
            piece(6, 5, 2, 1),
            piece(1, 6, 6, 1),
            piece(2, 7, 4, 1),
            s.box(-0.5, 18.08, 2.2, 1, 0.82, 0.9, metal(c[0]), detail: 2),
            s.box(-0.5, 21.95, -2.9, 1, 0.75, 0.75, metal(c[0]), detail: 2),
          ],
          parts: s.pair(
            CosmeticPart(
              cubes: [
                // Over the shoulder, below the head.
                s.box(3.1, 23.4, -2.8, 0.6, 0.55, 5.7, links, detail: 2),
              ],
              parts: [
                CosmeticPart(
                  pivot: const [3.4, 23.7, 2.5],
                  turn: const [0, 0, -31],
                  cubes: [
                    s.box(3.15, 17.7, 2.25, 0.5, 6, 0.8, links, detail: 2),
                  ],
                ),
                CosmeticPart(
                  pivot: const [3.4, 23.6, -2.5],
                  turn: const [0, 0, -69],
                  cubes: [
                    s.box(3.15, 20.3, -2.74, 0.5, 3.3, 0.48, links, detail: 2),
                  ],
                ),
              ],
            ),
          ),
        ),
      ];
    },
  ),
  Design(
    'tie',
    CosmeticSlot.neck,
    names: ['Necktie', 'Stropdas', 'Cravate', 'Corbata', '领带'],
    looks: {
      'red': [0xFFB82E3B, 0xFFF4EFEA, 0xFFE8B946],
      'navy': [0xFF294278, 0xFFF4EFEA, 0xFFE05263],
      'violet': [0xFF724FD0, 0xFFF4EFEA, 0xFFD9C9FF],
      'gold': [0xFFD9A136, 0xFF2B2834, 0xFFFFF0C4],
    },
    build: (s, c) {
      Paint striped() => (side, x, y, w, h) {
        final stripe = (x + y) % 5 == 0;
        return cloth(stripe ? c[2] : c[0], grain: 0.04)(side, x, y, w, h);
      };
      return [
        CosmeticPart(
          bone: _body,
          cubes: [
            // Crisp shirt collar ring.
            s.box(
              -4.3,
              22.8,
              -2.5,
              8.6,
              1.4,
              5.0,
              layered(cloth(c[1], grain: 0.03), (side, x, y, w, h) {
                if (side == Side.front && (x - (w - 1) / 2).abs() < 1.5) {
                  return clear;
                }
                return null;
              }),
              detail: 1.5,
            ),
            // Tie knot.
            s.box(-0.95, 21.5, 2.4, 1.9, 1.6, 0.9, cloth(shade(c[0], 0.92)), detail: 2),
          ],
          parts: [
            CosmeticPart(
              pivot: const [0, 21.8, 2.75],
              waves: [
                wave(MotionAxis.rz, 2.2, 3.2),
                wave(MotionAxis.rx, 1.4, 2.7),
              ],
              cubes: [
                s.box(-0.85, 17.6, 2.53, 1.7, 4.1, 0.44, striped(), detail: 2),
                s.box(
                  -1.2,
                  13.6,
                  2.5,
                  2.4,
                  4.1,
                  0.5,
                  (side, x, y, w, h) {
                    final fromBottom = h - 1 - y;
                    if ((side == Side.front || side == Side.back) &&
                        fromBottom < 2 &&
                        (x + 0.5 - w / 2).abs() > fromBottom + 0.8) {
                      return clear;
                    }
                    if (!{Side.front, Side.back}.contains(side) &&
                        fromBottom < 2) {
                      return clear;
                    }
                    return striped()(side, x, y, w, h);
                  },
                  detail: 2,
                ),
              ],
            ),
          ],
        ),
      ];
    },
  ),
  Design(
    'bandana',
    CosmeticSlot.neck,
    names: ['Bandana', 'Bandana', 'Bandana', 'Pañuelo', '三角巾'],
    looks: {
      'red': [0xFFC43440, 0xFFF5EFEA],
      'blue': [0xFF2F5EA8, 0xFFF0F4FA],
      'black': [0xFF2D2B36, 0xFFDAD6E2],
      'green': [0xFF387F54, 0xFFF0F5E4],
    },
    build: (s, c) => [
      CosmeticPart(
        bone: _body,
        cubes: [
          // Wrapped neck ring.
          s.box(
            -4.7,
            22.2,
            -3.0,
            9.4,
            2.2,
            6.1,
            layered(cloth(c[0]), (side, x, y, w, h) {
              if (!around.contains(side)) return null;
              return y == h - 1 && x.isEven ? shade(c[1], 0.95) : null;
            }),
            detail: 1.5,
          ),
          // Knot at the back of the neck.
          s.box(-0.9, 22.4, -3.7, 1.8, 1.5, 0.9, cloth(shade(c[0], 0.86)), detail: 2),
        ],
        parts: [
          // Draped front triangle with stitched border pattern.
          CosmeticPart(
            pivot: const [0, 22.8, 3.0],
            turn: const [-7, 0, 0],
            waves: [wave(MotionAxis.rx, 2.5, 2.9)],
            cubes: [
              s.box(
                -3.8,
                17.6,
                2.65,
                7.6,
                5.0,
                0.65,
                (side, x, y, w, h) {
                  final cx = (x + 0.5 - w / 2).abs();
                  final span = (1 - y / h) * (w / 2);
                  if (side == Side.front || side == Side.back) {
                    if (cx > span) return clear;
                    final edge = (span - cx).abs();
                    if (edge < 1.3 && (x + y).isEven) return shade(c[1], 0.98);
                    if (y == 3 && (x % 3 == 1)) return shade(c[1], 0.9);
                    return cloth(c[0])(side, x, y, w, h);
                  }
                  if (side == Side.bottom ||
                      side == Side.left ||
                      side == Side.right) {
                    return side == Side.bottom || y > 0
                        ? clear
                        : shade(c[0], 0.92);
                  }
                  return shade(c[0], 0.92);
                },
                detail: 2,
              ),
            ],
          ),
          // Two short fluttering knot tails at the back.
          ...s.pair(
            CosmeticPart(
              pivot: const [0.5, 22.7, -3.5],
              turn: const [18, 0, -24],
              waves: [wave(MotionAxis.rx, 6, 2.3), wave(MotionAxis.rz, 4, 3.1)],
              cubes: [
                s.box(0.2, 19.6, -3.85, 1.3, 3.3, 0.5, cloth(shade(c[0], 0.94)), detail: 2),
              ],
            ),
          ),
        ],
      ),
    ],
  ),
  Design(
    'hoodie',
    CosmeticSlot.top,
    names: [
      'Moon Hoodie',
      'Maanhoodie',
      'Sweat lune',
      'Sudadera luna',
      '月亮连帽衫',
    ],
    looks: {
      'violet': [0xFF6F4FC4, 0xFFE9E1FF],
      'black': [0xFF33313C, 0xFFB49DF5],
      'sand': [0xFFD9C3A0, 0xFF7A5C3E],
      'mint': [0xFF7CC9A8, 0xFFF3FFF8],
    },
    build: (s, c) {
      final fabric = cloth(c[0]);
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
              4, //
              layered(_hemmed(fabric, shade(c[0], 0.8)), (side, x, y, w, h) {
                if (side != Side.back) return null;
                return drawing(moonRows, {'#': c[1]}, x - 1, y - 3);
              }),
              grow: 0.55,
            ),
            // The hood, resting on the shoulders behind the head.
            s.box(
              -4.3,
              21.4,
              -5.6,
              8.6,
              3.8,
              3.6, //
              layered(
                cloth(shade(c[0], 0.94)),
                (side, x, y, w, h) =>
                    side == Side.top && y > 0 && x > 0 && x < w - 1
                    ? shade(c[0], 0.5)
                    : null,
              ),
            ),
            s.box(-4.2, 23.3, 1.6, 8.4, 1.3, 1.9, cloth(shade(c[0], 0.86))),
            s.box(
              -3,
              13.4,
              2.5,
              6,
              3.6,
              0.7, //
              layered(cloth(shade(c[0], 0.95)), (side, x, y, w, h) {
                if (side == Side.top) {
                  return x == 0 || x == w - 1 ? clear : null;
                }
                if (side == Side.left || side == Side.right) {
                  return y == 0 ? clear : null;
                }
                if (side == Side.bottom) return null;
                if (y == 0 && (x == 0 || x == w - 1)) return clear;
                if (side != Side.front) return null;
                return y == 0 || x == 0 || x == w - 1
                    ? shade(c[0], 0.74)
                    : null;
              }),
            ),
            for (final x in const [-1.5, 1.0])
              s.box(
                x,
                x < 0 ? 19.4 : 18.8,
                2.6,
                0.5,
                x < 0 ? 3.8 : 4.4,
                0.4, //
                (side, x, y, w, h) => shade(c[1], y >= h - 2 ? 0.75 : 1),
                detail: 2,
              ),
          ],
        ),
        ..._sleeves(s, _hemmed(fabric, shade(c[0], 0.8))),
      ];
    },
  ),
  Design(
    'puffer_jacket',
    CosmeticSlot.top,
    names: ['Puffer Jacket', 'Pufferjas', 'Doudoune', 'Plumífero', '羽绒服'],
    looks: {
      'orange': [0xFFE8792E, 0xFF3A3340],
      'silver': [0xFFC3C9D8, 0xFF4A5268],
      'navy': [0xFF2F4A86, 0xFFE8C15A],
      'pink': [0xFFF08FB8, 0xFFFFF0F6],
    },
    build: (s, c) {
      Paint puff(int seed) => (side, x, y, w, h) {
        var tone = switch (side) {
          Side.top => 1.12,
          Side.bottom => 0.62,
          _ => 1.16 - 0.3 * y / (h <= 1 ? 1 : h - 1),
        };
        if (noise(x, y, seed) > 0.8) tone += 0.08;
        final zip =
            side == Side.front && w > 6 && (x == w ~/ 2 || x == w ~/ 2 - 1);
        return shade(zip ? c[1] : c[0], tone);
      };
      return [
        CosmeticPart(
          bone: _body,
          cubes: [
            s.box(
              -4,
              12.2,
              -2,
              8,
              11.6,
              4,
              cloth(shade(c[0], 0.55)),
              grow: 0.3,
            ),
            for (var i = 0; i < 4; i++)
              s.box(-4, 13.0 + i * 2.95, -2, 8, 0.9, 4, puff(i), grow: 0.95),
            s.box(-4.1, 23.2, -3.2, 8.2, 1.9, 6.4, puff(9), grow: 0.25),
          ],
        ),
        ...s.pair(
          CosmeticPart(
            bone: _arm,
            cubes: [
              s.box(
                4,
                14.2,
                -2,
                4,
                9.6,
                4, //
                cloth(shade(c[0], 0.55)),
                grow: 0.45,
              ),
              for (var i = 0; i < 3; i++)
                s.box(
                  4,
                  14.9 + i * 3.1,
                  -2,
                  4,
                  1.2,
                  4,
                  puff(i + 4),
                  grow: 0.85,
                ),
              s.box(4, 13.4, -2, 4, 0.8, 4, cloth(c[1]), grow: 0.4),
            ],
          ),
        ),
      ];
    },
  ),
  Design(
    'trench_coat',
    CosmeticSlot.top,
    names: ['Trench Coat', 'Trenchcoat', 'Trench', 'Gabardina', '风衣'],
    looks: {
      'tan': [0xFFC79F6B, 0xFF6E4B2C],
      'black': [0xFF35323D, 0xFF8C2F3F],
      'wine': [0xFF7D2E41, 0xFFE0B65C],
    },
    build: (s, c) {
      final fabric = cloth(c[0]);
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
              4, //
              layered(fabric, (side, x, y, w, h) {
                if (side == Side.bottom) return shade(c[0], 0.6);
                if (!around.contains(side)) return null;
                if (y == 9 || y == 10) {
                  final buckle = side == Side.front && (x == 3 || x == 4);
                  return buckle ? 0xFFE9C46A : shade(c[1], y == 9 ? 1.1 : 0.9);
                }
                if (side == Side.back) return y == 3 ? shade(c[0], 0.78) : null;
                if (side != Side.front) return null;
                final open = (x - 3.5).abs();
                if (y < 4 && open < 2.2 - y * 0.5) return shade(c[1], 0.7);
                if (y < 6 && open < 3.4 - y * 0.5) return shade(c[0], 1.22);
                return (x == 2 || x == 5) && (y == 6 || y == 8 || y == 11)
                    ? shade(c[1], 1.25)
                    : null;
              }),
              grow: 0.55,
            ),
            s.box(-4.2, 23, -3.2, 8.4, 2, 6, cloth(shade(c[0], 1.06))),
          ],
          parts: [
            CosmeticPart(
              pivot: const [0, 12.4, -1.6],
              turn: const [3, 0, 0],
              waves: [wave(MotionAxis.rx, 2, 3.1)],
              cubes: [
                s.box(
                  -4.6,
                  3.4,
                  -2.7,
                  9.2,
                  9,
                  1, //
                  layered(
                    fabric,
                    (side, x, y, w, h) => side == Side.back && x == w ~/ 2
                        ? shade(c[0], y > 2 ? 0.55 : 0.8)
                        : null,
                  ),
                ),
              ],
            ),
            ...s.pair(
              CosmeticPart(
                pivot: const [2.4, 12.4, 1.6],
                turn: const [-3, 0, 4],
                waves: [wave(MotionAxis.rx, 1.6, 2.7, 0.2)],
                cubes: [
                  s.box(
                    0.5,
                    3.4,
                    1.7,
                    4.1,
                    9,
                    0.9, //
                    layered(
                      fabric,
                      (side, x, y, w, h) => side == Side.front && x == 0
                          ? shade(c[0], 0.72)
                          : null,
                    ),
                  ),
                  s.box(3.76, 3.5, -2, 0.8, 8.85, 3.76, fabric),
                ],
              ),
            ),
          ],
        ),
        ..._sleeves(
          s,
          layered(
            _hemmed(fabric, c[1]),
            (side, x, y, w, h) =>
                around.contains(side) && y == h - 3 ? shade(c[0], 0.74) : null,
          ),
        ),
      ];
    },
  ),
  Design(
    'varsity_jacket',
    CosmeticSlot.top,
    names: [
      'Varsity Jacket',
      'Varsityjack',
      'Blouson universitaire',
      'Chaqueta universitaria',
      '校队夹克',
    ],
    looks: {
      'red': [0xFFA92F3F, 0xFFF2E7D5, 0xFFF0B93A],
      'navy': [0xFF2A3E70, 0xFFDDE3EE, 0xFFF0B93A],
      'green': [0xFF2D6A4C, 0xFFF2E7D5, 0xFFFFFFFF],
    },
    build: (s, c) {
      Paint ribbed(Paint under, [int rows = 2]) => layered(
        under,
        (side, x, y, w, h) => around.contains(side) && y >= h - rows
            ? shade(y == h - rows ? c[1] : c[0], x.isEven ? 1.05 : 0.82)
            : null,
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
              4, //
              layered(ribbed(cloth(c[0])), (side, x, y, w, h) {
                if (side == Side.front) {
                  // A shirt between the open sides, and a letter on the chest.
                  if ((x == 3 || x == 4) && y < h - 2) {
                    return shade(0xFFEDEAF0, y < 2 ? 0.86 : 1);
                  }
                  final letter = drawing(
                    const ['#..', '#..', '#..', '###'],
                    {'#': c[1]},
                    x - 5,
                    y - 2,
                  );
                  if (letter != null) return letter;
                  if ((x == 2 || x == 5) && y % 3 == 1) return shade(c[2], 1);
                }
                if (side == Side.back) {
                  return drawing(
                    const ['..##..', '.#....', '.#....', '.#...#', '..###.'],
                    {'#': c[2]},
                    x - 1,
                    y - 3,
                  );
                }
                return null;
              }),
              grow: 0.55,
            ),
            s.box(
              -4.1,
              23.1,
              -2.9,
              8.2,
              1.5,
              5.8, //
              (side, x, y, w, h) =>
                  shade(y == 0 ? c[1] : c[0], x.isEven ? 1.05 : 0.85),
              detail: 1.4,
            ),
          ],
        ),
        ..._sleeves(s, ribbed(cloth(c[1], grain: 0.04))),
      ];
    },
  ),
  Design(
    'holiday_sweater',
    CosmeticSlot.top,
    names: [
      'Winter Sweater',
      'Kersttrui',
      'Pull de Noël',
      'Jersey navideño',
      '圣诞毛衣',
    ],
    looks: {
      'red': [0xFFB22F3C, 0xFFF6F1E8, 0xFF2F7F4E],
      'green': [0xFF2D6E49, 0xFFF6F1E8, 0xFFD94A55],
      'blue': [0xFF36598F, 0xFFF6F1E8, 0xFF9FD4F2],
    },
    build: (s, c) {
      const pattern = [
        '................',
        '................',
        '#.#.#.#.#.#.#.#.',
        '.#.#.#.#.#.#.#.#',
        '................',
        '...o.......o....',
        '..ooo.#...ooo.#.',
        '.ooooo...ooooo..',
        '...o...#...o...#',
        '................',
        '#.#.#.#.#.#.#.#.',
        '................',
      ];
      Paint wool(int shift) => layered(
        knit(c[0]),
        (side, x, y, w, h) => around.contains(side)
            ? drawing(pattern, {'#': c[1], 'o': c[2]}, (x + shift) % 16, y)
            : null,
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
              4, //
              _hemmed(wool(0), c[1]),
              grow: 0.6,
            ),
            s.box(-4.2, 23.3, -2.8, 8.4, 1.5, 5.6, knit(shade(c[0], 0.85))),
          ],
        ),
        ..._sleeves(s, _hemmed(wool(3), c[1]), grow: 0.55),
      ];
    },
  ),
  Design(
    'knight_chestplate',
    CosmeticSlot.top,
    names: [
      'Knight Cuirass',
      'Ridderharnas',
      'Cuirasse de chevalier',
      'Coraza de caballero',
      '骑士胸甲',
    ],
    looks: {
      'steel': [0xFFB4BDCB, 0xFFE4B84A, 0xFF5E3C26],
      'gold': [0xFFE6B642, 0xFF9C293B, 0xFF3E2924],
      'obsidian': [0xFF3A344D, 0xFFA66BF0, 0xFF221F2D],
    },
    build: (s, c) => [
      CosmeticPart(
        bone: _body,
        cubes: [
          // Main steel cuirass torso.
          s.box(
            -4,
            12,
            -2,
            8,
            12,
            4,
            layered(metal(c[0]), (side, x, y, w, h) {
              if (!around.contains(side)) return null;
              if (y >= h - 3 && y < h - 1) {
                return cloth(c[2])(side, x, y, w, h);
              }
              if (y == 0 || y == h - 1) return shade(c[1], 1.05);
              if (side == Side.back && (x == w ~/ 2 || x == w ~/ 2 - 1)) {
                return shade(c[0], 0.72);
              }
              return null;
            }),
            grow: 0.62,
            detail: 1.5,
          ),
          // Raised front breastplate with embossed trim.
          s.box(
            -3.2,
            16.0,
            2.35,
            6.4,
            5.6,
            0.85,
            layered(metal(shade(c[0], 1.08)), (side, x, y, w, h) {
              if (side != Side.front) return null;
              if (x == 0 || x == w - 1 || y == 0 || y == h - 1) {
                return shade(c[1], 1.08);
              }
              if ((x - (w - 1) / 2).abs() < 1 && y > 1 && y < h - 2) {
                return shade(c[1], 1.15);
              }
              return null;
            }),
            detail: 1.5,
          ),
          // Armored gorget collar.
          s.box(-4.3, 23.1, -2.9, 8.6, 1.4, 5.8, metal(c[1]), detail: 1.5),
          // Front waist belt buckle.
          s.box(-1.0, 12.6, 2.55, 2.0, 1.9, 0.55, metal(c[1]), detail: 2),
        ],
      ),
      // Chainmail sleeves with plated vambraces.
      ...s.pair(
        CosmeticPart(
          bone: _arm,
          cubes: [
            s.box(
              4,
              14.2,
              -2,
              4,
              9.8,
              4,
              (side, x, y, w, h) =>
                  shade(c[0], (x + y).isEven ? 0.68 : 0.52),
              grow: 0.45,
              detail: 1.5,
            ),
            s.box(
              4,
              14.2,
              -2,
              4,
              4.6,
              4,
              layered(
                metal(c[0]),
                (side, x, y, w, h) => around.contains(side) && y == 0
                    ? shade(c[1], 1.1)
                    : null,
              ),
              grow: 0.72,
              detail: 1.5,
            ),
            s.box(
              4,
              21.0,
              -2,
              4,
              2.8,
              4,
              layered(
                metal(c[0]),
                (side, x, y, w, h) => around.contains(side) && y == h - 1
                    ? shade(c[1], 1.05)
                    : null,
              ),
              grow: 0.78,
              detail: 1.5,
            ),
          ],
        ),
      ),
    ],
  ),
  Design(
    'kimono',
    CosmeticSlot.top,
    names: ['Haori Coat', 'Haori-jas', 'Haori', 'Haori', '羽织外套'],
    looks: {
      'indigo': [0xFF283D6B, 0xFFE8C164, 0xFFF4EFE6],
      'crimson': [0xFF9E2638, 0xFFF2D68A, 0xFF2B2834],
      'sakura': [0xFFED9BB6, 0xFFFFFFFF, 0xFF5A3B54],
    },
    build: (s, c) {
      Paint haori() => layered(cloth(c[0], grain: 0.04), (side, x, y, w, h) {
        if (side == Side.front) {
          final cx = (x + 0.5 - w / 2).abs();
          if (cx < 1.6) {
            // Braided chest tie cord across the open inner tunic.
            if (y == 7) return shade(c[1], x.isEven ? 1.15 : 0.9);
            return cloth(c[2], grain: 0.03)(side, x, y, w, h);
          }
          if (cx < 2.9) return shade(c[1], 0.96);
        }
        if (side == Side.back) {
          // Moon crest on upper back.
          final moon = drawing(moonRows, {'#': c[1]}, x - 3, y - 3);
          if (moon != null) return moon;
        }
        if (around.contains(side) && y >= h - 4) {
          final waveBand = (x + (y.isOdd ? 1 : 0)) % 4 == 0;
          if (waveBand) return shade(c[1], 0.95);
        }
        return null;
      });
      return [
        CosmeticPart(
          bone: _body,
          cubes: [
            s.box(-4, 12, -2, 8, 12, 4, haori(), grow: 0.58, detail: 1.5),
            s.box(-4.2, 23.0, -2.9, 8.4, 1.4, 5.8, cloth(c[1]), detail: 1.5),
          ],
          parts: [
            // Flowing lower coat hem around the hips, open at front.
            CosmeticPart(
              pivot: const [0, 12.2, -1.5],
              turn: const [3, 0, 0],
              waves: [wave(MotionAxis.rx, 1.8, 3.0)],
              cubes: [
                s.box(
                  -4.65,
                  7.8,
                  -2.7,
                  9.3,
                  4.5,
                  0.9,
                  layered(
                    cloth(c[0], grain: 0.04),
                    (side, x, y, w, h) => y >= h - 2 && (x + y).isEven
                        ? shade(c[1], 0.95)
                        : null,
                  ),
                  detail: 1.5,
                ),
              ],
            ),
            ...s.pair(
              CosmeticPart(
                pivot: const [2.8, 12.2, 0.5],
                turn: const [-2, 0, 3],
                waves: [wave(MotionAxis.rx, 1.5, 2.8, 0.25)],
                cubes: [
                  s.box(
                    1.2,
                    7.8,
                    1.8,
                    3.4,
                    4.5,
                    0.8,
                    layered(
                      cloth(c[0], grain: 0.04),
                      (side, x, y, w, h) => side == Side.front && x == 0
                          ? shade(c[1], 0.98)
                          : null,
                    ),
                    detail: 1.5,
                  ),
                  s.box(3.75, 7.9, -2.1, 0.8, 4.35, 3.95, cloth(c[0], grain: 0.04)),
                ],
              ),
            ),
          ],
        ),
        // Wide draped haori sleeves.
        ...s.pair(
          CosmeticPart(
            bone: _arm,
            cubes: [
              s.box(
                4,
                14.8,
                -2,
                4,
                9.2,
                4,
                _hemmed(cloth(c[0], grain: 0.04), c[1], 1),
                grow: 0.65,
                detail: 1.5,
              ),
              // Hanging square sleeve drape underneath the forearm.
              s.box(
                4.0,
                11.8,
                -2.6,
                4.0,
                3.6,
                2.8,
                _hemmed(cloth(shade(c[0], 0.94), grain: 0.04), c[1], 1),
                grow: 0.45,
                detail: 1.5,
              ),
            ],
          ),
        ),
      ];
    },
  ),
  Design(
    'cargo_trousers',
    CosmeticSlot.bottom,
    names: [
      'Cargo Trousers',
      'Cargobroek',
      'Pantalon cargo',
      'Pantalón cargo',
      '工装裤',
    ],
    looks: {
      'olive': [0xFF69724A, 0xFF3D3428],
      'black': [0xFF34323B, 0xFF8A8794],
      'sand': [0xFFC0A57A, 0xFF6B4A2E],
    },
    build: (s, c) {
      final fabric = cloth(c[0]);
      return [
        CosmeticPart(
          bone: _body,
          cubes: [
            s.box(
              -4,
              12,
              -2,
              8,
              1.5,
              4, //
              layered(
                cloth(c[1]),
                (side, x, y, w, h) => side == Side.front && (x == 3 || x == 4)
                    ? 0xFFD8C27A
                    : null,
              ),
              grow: 0.52,
            ),
          ],
        ),
        ...s.legPair(
          CosmeticPart(
            bone: _leg,
            cubes: [
              s.box(
                0,
                1.6,
                -2,
                4,
                10.4,
                4, //
                layered(_hemmed(fabric, shade(c[0], 0.7)), (side, x, y, w, h) {
                  if (side != Side.front) return null;
                  return y == 5 && x > 0 && x < 3 || y == 6 && x == 0
                      ? shade(c[0], 0.78)
                      : null;
                }),
                grow: 0.45,
              ),
              s.box(4.2, 5, -1.7, 0.9, 3.2, 3.4, cloth(shade(c[0], 0.94))),
              s.box(4.25, 7.8, -1.9, 1.05, 1.1, 3.8, cloth(shade(c[0], 0.8))),
            ],
          ),
        ),
      ];
    },
  ),
  Design(
    'jeans',
    CosmeticSlot.bottom,
    names: [
      'Ripped Jeans',
      'Gescheurde jeans',
      'Jean troué',
      'Vaqueros rotos',
      '破洞牛仔裤',
    ],
    looks: {
      'blue': [0xFF4A6FA5, 0xFFD9A441],
      'black': [0xFF3A3A46, 0xFF9A9AAA],
      'light': [0xFF8FB4D9, 0xFFE8C77A],
    },
    build: (s, c) {
      Paint denim() => (side, x, y, w, h) {
        if (side == Side.left && x == w ~/ 2) return shade(c[1], 0.95);
        final worn = side == Side.front && y > 1 && y < 5 && x > 0 && x < 3;
        final weave = (x + y).isEven ? 0.05 : -0.04;
        final base = cloth(c[0])(side, x, y, w, h);
        if (side == Side.front && (y == 5 && x > 0 || y == 6 && x < 3)) {
          return y == 5 ? shade(c[0], 1.75) : clear;
        }
        if (around.contains(side) && y == h - 1) return shade(c[0], 1.35);
        return shade(base, 1 + weave + (worn ? 0.14 : 0));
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
              4, //
              layered(
                cloth(shade(c[0], 0.9)),
                (side, x, y, w, h) =>
                    side == Side.front && x == 4 ? c[1] : null,
              ),
              grow: 0.48,
            ),
          ],
        ),
        ...s.legPair(
          CosmeticPart(
            bone: _leg,
            cubes: [s.box(0, 1, -2, 4, 11, 4, denim(), grow: 0.4)],
          ),
        ),
      ];
    },
  ),
  Design(
    'pleated_skirt',
    CosmeticSlot.bottom,
    names: [
      'Pleated Skirt',
      'Plooirok',
      'Jupe plissée',
      'Falda plisada',
      '百褶裙',
    ],
    looks: {
      'plaid': [0xFFA93545, 0xFF2E2B38, 0xFFF0D9A8],
      'black': [0xFF312F3A, 0xFF1F1D26, 0xFFB49DF5],
      'lilac': [0xFFB79AE8, 0xFF8E6FCB, 0xFFFFFFFF],
    },
    build: (s, c) {
      Paint pleats(int from, {bool hem = false}) => (side, x, y, w, h) {
        if (side == Side.bottom) return shade(c[1], 0.7);
        if (side == Side.top) return shade(c[0], 0.9);
        final row = y + from;
        final crossed = x % 8 < 2 || row % 8 < 2;
        final thin = x % 8 == 5 || row % 8 == 5;
        var color = crossed ? mix(c[0], c[1], 0.75) : c[0];
        if (thin) color = mix(color, c[2], 0.45);
        if (hem && y == h - 1) color = c[2];
        return shade(color, x % 4 == 0 ? 0.78 : 1.08 - row * 0.02);
      };
      return [
        CosmeticPart(
          bone: _body,
          cubes: [
            s.box(-4, 12, -2, 8, 1.3, 4, cloth(c[1]), grow: 0.62, detail: 1.5),
          ],
          parts: [
            CosmeticPart(
              pivot: const [0, 12, 0],
              waves: [wave(MotionAxis.rx, 1.4, 3), wave(MotionAxis.rz, 1.2, 4)],
              cubes: [
                for (var i = 0; i < 6; i++)
                  s.box(
                    -4.7 - i * 0.3,
                    11.0 - i,
                    -2.7 - i * 0.3,
                    9.4 + i * 0.6,
                    1.02,
                    5.4 + i * 0.6,
                    pleats(i * 2, hem: i == 5),
                    detail: 2,
                  ),
              ],
            ),
          ],
        ),
      ];
    },
  ),
  Design(
    'armored_greaves',
    CosmeticSlot.bottom,
    names: [
      'Knight Greaves',
      'Ridderscheenplaten',
      'Grèves de chevalier',
      'Grebas de caballero',
      '骑士护腿',
    ],
    looks: {
      'steel': [0xFFB4BDCB, 0xFFE4B84A, 0xFF424654],
      'gold': [0xFFE6B642, 0xFF9C293B, 0xFF523C2C],
      'obsidian': [0xFF3A344D, 0xFFA66BF0, 0xFF252132],
    },
    build: (s, c) => [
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
            layered(
              metal(c[0]),
              (side, x, y, w, h) => side == Side.front && (x == 3 || x == 4)
                  ? shade(c[1], 1.15)
                  : null,
            ),
            grow: 0.58,
          ),
        ],
      ),
      ...s.legPair(
        CosmeticPart(
          bone: _leg,
          cubes: [
            // Chainmail under-leggings.
            s.box(
              0,
              1.2,
              -2,
              4,
              10.8,
              4,
              (side, x, y, w, h) =>
                  shade(c[2], (x + y).isEven ? 1.05 : 0.78),
              grow: 0.45,
              detail: 1.5,
            ),
            // Upper thigh tasset plates.
            s.box(
              0,
              8.8,
              -2,
              4,
              3.2,
              4,
              layered(
                metal(c[0]),
                (side, x, y, w, h) => around.contains(side) && y == h - 1
                    ? shade(c[1], 1.08)
                    : null,
              ),
              grow: 0.72,
              detail: 1.5,
            ),
            // Sculpted 3D knee guard (poleyn).
            s.box(
              -0.25,
              5.4,
              2.2,
              4.5,
              2.6,
              1.0,
              layered(
                metal(shade(c[0], 1.08)),
                (side, x, y, w, h) =>
                    side == Side.front && (x - (w - 1) / 2).abs() < 1
                    ? shade(c[1], 1.15)
                    : null,
              ),
              detail: 1.5,
            ),
            // Armored shin greaves.
            s.box(
              0,
              1.5,
              -2,
              4,
              4.1,
              4,
              layered(
                metal(c[0]),
                (side, x, y, w, h) => around.contains(side) && y == 0
                    ? shade(c[1], 1.05)
                    : null,
              ),
              grow: 0.62,
              detail: 1.5,
            ),
          ],
        ),
      ),
    ],
  ),
  Design(
    'shorts',
    CosmeticSlot.bottom,
    names: [
      'Board Shorts',
      'Korte broek',
      'Short',
      'Pantalón corto',
      '沙滩短裤',
    ],
    looks: {
      'coral': [0xFFE8635A, 0xFFFFF2E2, 0xFF2E5E7E],
      'teal': [0xFF2A9D8F, 0xFFF4F1E8, 0xFFE9C46A],
      'navy': [0xFF2A3B6E, 0xFFF4F1F6, 0xFFE63946],
    },
    build: (s, c) => [
      CosmeticPart(
        bone: _body,
        cubes: [
          s.box(-4, 11.7, -2, 8, 1.5, 4, cloth(c[2]), grow: 0.52),
          // Tied drawstring cords in front.
          s.box(-0.7, 10.65, 2.55, 0.45, 2.0, 0.3, cloth(c[1]), detail: 2),
          s.box(0.25, 10.35, 2.55, 0.45, 2.3, 0.3, cloth(c[1]), detail: 2),
        ],
      ),
      ...s.legPair(
        CosmeticPart(
          bone: _leg,
          cubes: [
            s.box(
              0,
              5.6,
              -2,
              4,
              6.4,
              4,
              layered(cloth(c[0], grain: 0.05), (side, x, y, w, h) {
                if (side == Side.left && (x == 2 || x == 3)) {
                  return shade(c[1], 1.02);
                }
                if (around.contains(side) && y >= h - 2) {
                  return y == h - 1 ? shade(c[2], 1.05) : shade(c[1], 0.96);
                }
                return null;
              }),
              grow: 0.56,
              detail: 1.5,
            ),
          ],
        ),
      ),
    ],
  ),
  Design(
    'sneakers',
    CosmeticSlot.boots,
    names: [
      'High-tops',
      'Hoge sneakers',
      'Baskets montantes',
      'Zapatillas altas',
      '高帮鞋',
    ],
    looks: {
      'red': [0xFFCF3F4B, 0xFFF6F3F7],
      'violet': [0xFF7C5AD9, 0xFFF6F3F7],
      'black': [0xFF2C2A34, 0xFFF6F3F7],
      'white': [0xFFE9E6EE, 0xFF56C8F5],
    },
    build: (s, c) => s.legPair(
      CosmeticPart(
        bone: _leg,
        cubes: [
          s.box(
            0,
            1,
            -2,
            4,
            4,
            4, //
            layered(cloth(c[0]), (side, x, y, w, h) {
              if (side == Side.front) {
                if (x > 1 && x < w - 2 && y.isOdd) return shade(c[1], 1);
                if (x > 0 && x < w - 1) return shade(c[0], 0.7);
              }
              if (side == Side.left) {
                final dot = (x - w / 2 + 0.5).abs() + (y - 3).abs();
                return dot < 2 ? c[1] : null;
              }
              return side == Side.top ? shade(c[0], 0.5) : null;
            }),
            grow: 0.6,
            detail: 1.5,
          ),
          s.box(
            -0.3,
            1,
            2.5,
            4.6,
            2.2,
            1.7, //
            cloth(shade(c[1], 0.98), grain: 0.03),
            detail: 1.5,
          ),
          s.box(
            -0.7,
            -0.1,
            -2.8,
            5.4,
            1.2,
            7.2, //
            layered(
              cloth(c[1], grain: 0.02),
              (side, x, y, w, h) =>
                  around.contains(side) && y == 0 && h > 1 ? c[0] : null,
            ),
            detail: 1.5,
          ),
        ],
      ),
    ),
  ),
  Design(
    'leather_boots',
    CosmeticSlot.boots,
    names: [
      'Leather Boots',
      'Leren laarzen',
      'Bottes en cuir',
      'Botas de cuero',
      '皮靴',
    ],
    looks: {
      'brown': [0xFF7A4A2B, 0xFFE0B65C],
      'black': [0xFF2F2C35, 0xFFC6CEDC],
      'red': [0xFF8E2F38, 0xFFE0B65C],
    },
    build: (s, c) => s.legPair(
      CosmeticPart(
        bone: _leg,
        cubes: [
          s.box(0, 0.9, -2, 4, 6, 4, cloth(c[0], grain: 0.1), grow: 0.6),
          s.box(0, 6.6, -2, 4, 1.2, 4, cloth(shade(c[0], 1.25)), grow: 0.9),
          s.box(0, 3.4, -2, 4, 0.7, 4, cloth(shade(c[0], 0.6)), grow: 0.75),
          s.box(4.6, 3, -0.8, 0.5, 1.6, 1.6, metal(c[1]), detail: 2),
          s.box(-0.3, 0.9, 2.5, 4.6, 2.3, 1.6, cloth(shade(c[0], 1.08))),
          s.box(-0.7, -0.1, -2.8, 5.4, 1, 7, cloth(shade(c[0], 0.42))),
        ],
      ),
    ),
  ),
  Design(
    'winged_boots',
    CosmeticSlot.boots,
    names: [
      'Winged Boots',
      'Gevleugelde laarzen',
      'Bottes ailées',
      'Botas aladas',
      '飞翼靴',
    ],
    looks: {
      'gold': [0xFFF3EFE6, 0xFFF0B93A, 0xFFFFFFFF],
      'night': [0xFF34313F, 0xFFC93A56, 0xFF565069],
      'sky': [0xFFCFE6F7, 0xFF4AA8F0, 0xFFFFFFFF],
    },
    build: (s, c) {
      const feathers = [
        '.........##.',
        '......#####.',
        '...########.',
        '.##########.',
        '#########...',
        '.##########.',
        '..######....',
        '...######...',
        '....###.....',
      ];
      return s.legPair(
        CosmeticPart(
          bone: _leg,
          cubes: [
            s.box(
              0,
              0.9,
              -2,
              4,
              5,
              4, //
              layered(
                cloth(c[0], grain: 0.03),
                (side, x, y, w, h) =>
                    around.contains(side) && (y == 0 || y == 3)
                    ? shade(c[1], y == 0 ? 1.1 : 0.95)
                    : null,
              ),
              grow: 0.6,
            ),
            s.box(-0.3, 0.9, 2.5, 4.6, 2, 1.5, metal(c[1])),
            s.box(-0.7, -0.1, -2.8, 5.4, 1, 6.9, cloth(shade(c[1], 0.7))),
          ],
          parts: [
            CosmeticPart(
              pivot: const [4.7, 4, -0.5],
              turn: const [0, 66, 14],
              waves: [wave(MotionAxis.ry, 16, 0.9)],
              cubes: [
                s.box(
                  4.7,
                  2.2,
                  -0.5,
                  6,
                  4.5,
                  0, //
                  (side, x, y, w, h) =>
                      drawing(
                        feathers,
                        {
                          '#': shade(
                            c[2],
                            1.06 - (y.isOdd ? 0.16 : 0) - x * 0.01,
                          ),
                        },
                        x,
                        y,
                      ) ??
                      clear,
                  detail: 2,
                ),
              ],
            ),
          ],
        ),
      );
    },
  ),
  Design(
    'bunny_slippers',
    CosmeticSlot.boots,
    names: [
      'Bunny Slippers',
      'Konijnenpantoffels',
      'Chaussons lapin',
      'Pantuflas de conejo',
      '兔子拖鞋',
    ],
    looks: {
      'pink': [0xFFF3B0C6, 0xFFFFE8EF],
      'white': [0xFFF2EEF3, 0xFFF3B0C6],
      'grey': [0xFF9B9CAB, 0xFFE4E4EC],
    },
    build: (s, c) => s.legPair(
      CosmeticPart(
        bone: _leg,
        cubes: [
          s.box(
            -0.6,
            -0.08,
            -2.7,
            5.2,
            3.08,
            7.4, //
            layered(fur(c[0]), (side, x, y, w, h) {
              if (side == Side.front && h > 3) {
                if ((x == 1 || x == w - 2) && y == 1) return 0xFF2B2630;
                if (x == w ~/ 2 && y == 2) return 0xFFE0708F;
              }
              return side == Side.top && y < 6 ? shade(c[0], 0.62) : null;
            }),
            detail: 1.5,
          ),
        ],
        parts: [
          for (final (x, turn) in const [(0.4, -10.0), (2.4, 12.0)])
            CosmeticPart(
              pivot: [x + 0.6, 2.8, 2.6],
              turn: [-28, 0, turn * -1],
              waves: [wave(MotionAxis.rx, 5, 1.8, turn > 0 ? 0.3 : 0)],
              cubes: [
                s.box(
                  x,
                  2.7,
                  2.1,
                  1.3,
                  3.8,
                  0.8, //
                  layered(
                    fur(c[0]),
                    (side, x, y, w, h) =>
                        side == Side.front && y > 0 && x > 0 && x < w - 1
                        ? c[1]
                        : null,
                  ),
                  detail: 2,
                ),
              ],
            ),
        ],
      ),
    ),
  ),
  Design(
    'roller_skates',
    CosmeticSlot.boots,
    names: [
      'Roller Skates',
      'Rolschaatsen',
      'Patins à roulettes',
      'Patines de ruedas',
      '轮滑鞋',
    ],
    looks: {
      'mint': [0xFF68D6B4, 0xFFFF85B3, 0xFFF6F4FA],
      'pink': [0xFFF27AA8, 0xFFFFD85A, 0xFFF6F4FA],
      'midnight': [0xFF2D2A3A, 0xFF56D8FF, 0xFFB49DF5],
    },
    build: (s, c) {
      Paint wheel() => (side, x, y, w, h) {
        if (side == Side.left || side == Side.right) {
          final dx = (x + 0.5 - w / 2).abs();
          final dy = (y + 0.5 - h / 2).abs();
          if (dx + dy > w * 0.78) return clear;
          if (dx < 0.9 && dy < 0.9) return shade(c[2], 1.05);
        }
        return cloth(c[1], grain: 0.03)(side, x, y, w, h);
      };
      return s.legPair(
        CosmeticPart(
          bone: _leg,
          cubes: [
            // High-top retro laced skate boot.
            s.box(
              0,
              1.6,
              -2,
              4,
              4.6,
              4,
              layered(cloth(c[0], grain: 0.04), (side, x, y, w, h) {
                if (side == Side.front) {
                  if (x > 1 && x < w - 2 && y.isOdd) return c[2];
                  if (x > 0 && x < w - 1) return shade(c[0], 0.75);
                }
                if (side == Side.left && (y == 3 || y == 5)) {
                  return c[2];
                }
                return side == Side.top ? shade(c[0], 0.55) : null;
              }),
              grow: 0.58,
              detail: 1.5,
            ),
            // Rounded front toe box.
            s.box(-0.3, 1.6, 2.4, 4.6, 2.1, 1.5, cloth(shade(c[0], 1.04)), detail: 1.5),
            // Metallic chassis sole plate.
            s.box(-0.64, 0.8, -2.7, 5.28, 0.9, 6.9, metal(0xFFD4DAE4), detail: 1.5),
            // Rubber front toe-stopper.
            s.box(1.1, -0.1, 3.3, 1.8, 1.0, 1.0, cloth(c[1]), detail: 2),
            // 4 chunky skate wheels on axles (front & back pairs).
            for (final z in const [-2.3, 1.2]) ...[
              s.box(-0.7, 0.25, z + 0.45, 5.4, 0.5, 0.5, metal(0xFF7A8090)),
              s.box(-1.1, -0.18, z, 1.0, 1.5, 1.5, wheel(), detail: 2),
              s.box(4.1, -0.18, z, 1.0, 1.5, 1.5, wheel(), detail: 2),
            ],
          ],
        ),
      );
    },
  ),
  Design(
    'boxing_gloves',
    CosmeticSlot.gloves,
    names: [
      'Boxing Gloves',
      'Bokshandschoenen',
      'Gants de boxe',
      'Guantes de boxeo',
      '拳击手套',
    ],
    looks: {
      'red': [0xFFC9303D, 0xFFF4F1F6],
      'blue': [0xFF2F63C4, 0xFFF4F1F6],
      'gold': [0xFFE0A93A, 0xFF2B2933],
    },
    build: (s, c) => s.pair(
      CosmeticPart(
        bone: _arm,
        cubes: [
          s.box(4, 11.4, -2, 4, 4.2, 4, metal(c[0]), grow: 1.1),
          s.box(4, 10.9, -2, 4, 4.8, 4, metal(shade(c[0], 0.95)), grow: 0.75),
          s.box(3.4, 12, 2.6, 2, 3, 1.4, metal(shade(c[0], 1.08))),
          s.box(
            4,
            16.4,
            -2,
            4,
            2,
            4, //
            layered(
              cloth(c[1], grain: 0.03),
              (side, x, y, w, h) =>
                  side == Side.left && x > 0 && x < 3 ? c[0] : null,
            ),
            grow: 0.65,
          ),
        ],
      ),
    ),
  ),
  Design(
    'mittens',
    CosmeticSlot.gloves,
    names: ['Mittens', 'Wanten', 'Moufles', 'Manoplas', '连指手套'],
    looks: {
      'red': [0xFFC23B48, 0xFFF3E9DC],
      'teal': [0xFF2F8F8C, 0xFFF3E9DC],
      'violet': [0xFF7C5AD9, 0xFFEDE6FF],
    },
    build: (s, c) => s.pair(
      CosmeticPart(
        bone: _arm,
        cubes: [
          s.box(
            4,
            11.8,
            -2,
            4,
            4,
            4, //
            layered(
              knit(c[0]),
              (side, x, y, w, h) =>
                  side == Side.left &&
                      (x - w / 2 + 0.5).abs() + (y - h / 2 + 0.5).abs() < 1.6
                  ? c[1]
                  : null,
            ),
            grow: 0.65,
            detail: 1.5,
          ),
          s.box(3.5, 12.4, 2.5, 1.7, 2.6, 1.2, knit(c[0]), detail: 1.5),
          s.box(4, 15.8, -2, 4, 1.4, 4, knit(c[1]), grow: 0.9, detail: 1.5),
        ],
      ),
    ),
  ),
  Design(
    'crystal_gauntlets',
    CosmeticSlot.gloves,
    names: [
      'Crystal Gauntlets',
      'Kristalhandschoenen',
      'Gantelets de cristal',
      'Guanteletes de cristal',
      '水晶护手',
    ],
    looks: {
      'amethyst': [0xFFB06BFF, 0xFF3A3547],
      'ruby': [0xFFFF4A62, 0xFF3D2F35],
      'emerald': [0xFF45E58E, 0xFF2C3A36],
    },
    build: (s, c) {
      CosmeticPart shard(
        double x,
        double y,
        double z,
        double tall,
        double lean,
      ) => CosmeticPart(
        pivot: [x, y, z],
        turn: [z * 14, 0, -lean],
        cubes: [
          s.box(
            x - 0.6,
            y - 0.3,
            z - 0.6,
            1.2,
            tall,
            1.2, //
            (side, px, py, w, h) => shade(
              c[0],
              1.45 - py / h * 0.6 - (side == Side.left ? 0.2 : 0),
            ),
            detail: 2,
            glow: true,
          ),
        ],
      );
      return s.pair(
        CosmeticPart(
          bone: _arm,
          cubes: [
            s.box(4, 11.9, -2, 4, 5.6, 4, metal(c[1]), grow: 0.6),
            s.box(4, 17, -2, 4, 1, 4, metal(shade(c[1], 1.35)), grow: 0.95),
            s.box(4, 13.2, -2, 4, 0.6, 4, light(c[0]), grow: 0.68, glow: true),
          ],
          parts: [
            shard(8.4, 15.4, 0, 3.6, 34),
            shard(8.4, 14.2, 1.3, 2.4, 52),
            shard(8.4, 14.4, -1.3, 2.7, 46),
          ],
        ),
      );
    },
  ),
  Design(
    'claws',
    CosmeticSlot.gloves,
    names: [
      'Shadow Claws',
      'Schaduwklauwen',
      "Griffes d'ombre",
      'Garras sombrías',
      '暗影利爪',
    ],
    looks: {
      'violet': [0xFFB06BFF, 0xFF2D283A],
      'crimson': [0xFFFF4258, 0xFF33262B],
      'ice': [0xFF6CE2FF, 0xFF283546],
    },
    build: (s, c) => s.pair(
      CosmeticPart(
        bone: _arm,
        cubes: [
          // Dark armored forearm bracer with glowing trim.
          s.box(4, 12.2, -2, 4, 5.2, 4, metal(c[1]), grow: 0.55),
          s.box(4, 16.8, -2, 4, 1.1, 4, metal(shade(c[1], 1.28)), grow: 0.82),
          s.box(4, 14.6, -2, 4, 0.6, 4, light(c[0]), grow: 0.62, glow: true),
          // 3 glowing curved claw blades extending from the outer knuckles.
          for (final (z, len) in const [(-1.35, 3.6), (0.0, 4.3), (1.35, 3.6)])
            s.box(
              7.9,
              12.6 - len,
              z - 0.35,
              0.9,
              len,
              0.7,
              (side, x, y, w, h) {
                final tip = h - 1 - y;
                final cut = switch (side) {
                  Side.front => tip < 2 && x == w - 1,
                  Side.back => tip < 2 && x == 0,
                  Side.left => tip < 2,
                  Side.bottom => x == w - 1,
                  _ => false,
                };
                if (cut) return clear;
                return shade(c[0], 0.85 + y / h * 0.6);
              },
              detail: 2,
              glow: true,
            ),
        ],
      ),
    ),
  ),
  Design(
    'fingerless_gloves',
    CosmeticSlot.gloves,
    names: [
      'Fingerless Gloves',
      'Vingerloze handschoenen',
      'Mitaines',
      'Guantes sin dedos',
      '露指手套',
    ],
    looks: {
      'black': [0xFF2C2A34, 0xFFD0D6E2],
      'brown': [0xFF6E4328, 0xFFE4B84A],
      'red': [0xFF9E2B38, 0xFFE8C868],
    },
    build: (s, c) => s.pair(
      CosmeticPart(
        bone: _arm,
        cubes: [
          // Main fingerless hand wrap with metallic knuckle studs.
          s.box(
            4,
            13.0,
            -2,
            4,
            3.3,
            4,
            layered(cloth(c[0], grain: 0.06), (side, x, y, w, h) {
              if (side == Side.left && y == h - 2 && x.isOdd) {
                return shade(c[1], 1.15);
              }
              if (around.contains(side) && y == h - 1) {
                return shade(c[0], 0.72);
              }
              return null;
            }),
            grow: 0.45,
            detail: 1.5,
          ),
          // Wrist strap with buckle.
          s.box(
            4,
            16.2,
            -2,
            4,
            1.2,
            4,
            layered(
              cloth(shade(c[0], 0.86), grain: 0.05),
              (side, x, y, w, h) => side == Side.left && x == w ~/ 2
                  ? shade(c[1], 1.12)
                  : null,
            ),
            grow: 0.62,
            detail: 1.5,
          ),
        ],
      ),
    ),
  ),
];
