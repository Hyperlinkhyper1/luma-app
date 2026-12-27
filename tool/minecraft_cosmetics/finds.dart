import 'dart:math' as math;

import 'package:luma/features/plugins/installed/minecraft_launcher/logic/wardrobe/cosmetics.dart';

import 'studio.dart';

const _head = AvatarBone.head;
const _body = AvatarBone.body;
const _arm = AvatarBone.leftArm;
const _leg = AvatarBone.leftLeg;
const _dark = 0xFF231C2B;

/// Lit up and see-through, stronger towards the edges, like a soap bubble.
Paint _film(int color, int shine) => (side, x, y, w, h) {
  if ((x == 1 && y == 1) || (x == 2 && y == 1)) return faded(shine, 240);
  final rim = x == 0 || y == 0 || x == w - 1 || y == h - 1;
  return rim ? faded(shade(color, 1.15), 190) : faded(color, 70);
};

final finds = [
  Design(
    'toadstool_hat',
    CosmeticSlot.hat,
    names: [
      'Toadstool Hat',
      'Paddenstoelhoed',
      'Chapeau champignon',
      'Sombrero de seta',
      '蘑菇帽',
    ],
    looks: {
      // Cap, spots, gills.
      'red': [0xFFD13A3A, 0xFFFFF4E4, 0xFFEBD6B4],
      'violet': [0xFF7B4FC9, 0xFFD8FFF0, 0xFFC9B8E8],
      'brown': [0xFFA8703F, 0xFFF3DDB0, 0xFFE2CDA6],
    },
    build: (s, c) {
      Paint cap(int seed) => (side, x, y, w, h) {
        if (side == Side.bottom) {
          // Gills run from the middle outwards.
          final angle = math.atan2(y + 0.5 - h / 2, x + 0.5 - w / 2);
          return shade(c[2], (angle * 9 / math.pi).floor().isEven ? 1.05 : 0.8);
        }
        final n = blotches(x, y, 3, seed + side.index);
        final tone = side == Side.top ? 1.14 : 1.1 - y / h * 0.3;
        return shade(c[0], tone + (n - 0.5) * 0.16);
      };
      Paint spot() => (side, x, y, w, h) {
        final corner = (x == 0 || x == w - 1) && (y == 0 || y == h - 1);
        return shade(c[1], corner ? 0.84 : 1.04);
      };
      return [
        CosmeticPart(
          bone: _head,
          pivot: const [0, 31, 0],
          turn: const [-4, 0, 4],
          waves: [wave(MotionAxis.rz, 1.2, 4.1)],
          cubes: [
            s.box(-4.6, 30.4, -4.6, 9.2, 1.4, 9.2, cloth(c[2]), detail: 1.5),
            s.box(-7.2, 31.6, -5.6, 14.4, 2.6, 11.2, cap(1), detail: 1.5),
            s.box(-5.6, 31.65, -7.2, 11.2, 2.5, 14.4, cap(2), detail: 1.5),
            s.box(-5.7, 34, -5.7, 11.4, 2.2, 11.4, cap(3), detail: 1.5),
            s.box(-3.7, 36, -3.7, 7.4, 1.5, 7.4, cap(4), detail: 1.5),
            // Spots lie on top of the skin.
            s.box(-1.4, 37.3, -1.2, 2.8, 0.5, 2.6, spot(), detail: 1.6),
            s.box(-4.2, 34.4, 5.4, 2.4, 1.6, 0.6, spot(), detail: 1.6),
            s.box(1.6, 32, 6.9, 2.8, 1.8, 0.6, spot(), detail: 1.6),
            s.box(-3.6, 32, 6.9, 1.6, 1.4, 0.6, spot(), detail: 1.6),
            s.box(2.4, 34.7, 5.4, 1.4, 1.2, 0.6, spot(), detail: 1.6),
            s.box(5.4, 34.3, -1.8, 0.6, 1.6, 2.6, spot(), detail: 1.6),
            s.box(6.9, 32, -3.8, 0.6, 1.8, 2.4, spot(), detail: 1.6),
            s.box(6.9, 32.2, 2.2, 0.6, 1.3, 1.6, spot(), detail: 1.6),
            s.box(-6, 34.4, 0.6, 0.6, 1.5, 2.4, spot(), detail: 1.6),
            s.box(-7.5, 32, -2.6, 0.6, 1.8, 2.8, spot(), detail: 1.6),
            s.box(-3, 34.4, -6, 2.6, 1.6, 0.6, spot(), detail: 1.6),
            s.box(0.8, 32, -7.5, 2.8, 1.8, 0.6, spot(), detail: 1.6),
          ],
        ),
      ];
    },
  ),
  Design(
    'chef_hat',
    CosmeticSlot.hat,
    names: ['Chef\'s Hat', 'Koksmuts', 'Toque', 'Gorro de chef', '厨师帽'],
    looks: {
      'white': [0xFFF6F3F0, 0xFFE9E3E0],
      'mint': [0xFFCDEFE0, 0xFF3E8A72],
      'black': [0xFF3A3742, 0xFFC94A52],
    },
    build: (s, c) {
      Paint puff(int seed) => (side, x, y, w, h) {
        final fold = math.sin(x * 1.3 + seed) * 0.07;
        final tone = side == Side.top
            ? 1.06
            : (side == Side.bottom ? 0.7 : 1.04 - y / h * 0.2);
        return shade(c[0], tone + fold);
      };
      return [
        CosmeticPart(
          bone: _head,
          pivot: const [0, 31, 0],
          turn: const [-5, 0, -4],
          cubes: [
            s.box(-4.6, 30, -4.6, 9.2, 4, 9.2, (side, x, y, w, h) {
              if (around.contains(side) && y >= h - 2) {
                return shade(c[1], y == h - 1 ? 0.88 : 1.02);
              }
              return shade(c[0], x % 3 == 0 ? 0.88 : 1.02);
            }, detail: 1.6),
          ],
          parts: [
            CosmeticPart(
              pivot: const [0, 34, 0],
              waves: [
                wave(MotionAxis.rz, 2, 3.2),
                wave(MotionAxis.rx, 1.5, 2.7),
              ],
              cubes: [
                s.box(-5.6, 33.8, -4.4, 11.2, 4.4, 8.8, puff(1), detail: 1.5),
                s.box(-4.4, 33.7, -5.6, 8.8, 4.2, 11.2, puff(2), detail: 1.5),
                s.box(-4.2, 37.6, -3.9, 5, 1.6, 5.4, puff(3), detail: 1.5),
                s.box(-0.4, 37.5, -2.2, 4.6, 1.3, 5.6, puff(4), detail: 1.5),
              ],
            ),
          ],
        ),
      ];
    },
  ),
  Design(
    'raven_mask',
    CosmeticSlot.face,
    names: [
      'Raven Mask',
      'Ravenmasker',
      'Masque de corbeau',
      'Máscara de cuervo',
      '渡鸦面具',
    ],
    looks: {
      // Leather, metal, eyes.
      'black': [0xFF38343F, 0xFFC79A4B, 0xFFFFC14A],
      'bone': [0xFFE6DAC4, 0xFF7A6A58, 0xFFE0483E],
      'plum': [0xFF5A3157, 0xFFC9D2E0, 0xFF7FF0D0],
    },
    build: (s, c) {
      Paint hide(int seed) => (side, x, y, w, h) {
        final tone = side == Side.top
            ? 1.16
            : (side == Side.bottom ? 0.66 : 1.04 - y / h * 0.18);
        // Stitches along the ridge.
        if (side == Side.top && x == w ~/ 2) {
          return shade(c[1], y.isEven ? 1.05 : 0.7);
        }
        return shade(c[0], tone + (noise(x, y, seed) - 0.5) * 0.1);
      };
      return [
        CosmeticPart(
          bone: _head,
          cubes: [
            // The straps that hold it.
            s.box(
              -4,
              27.6,
              -4,
              8,
              1,
              8,
              only(around, cloth(shade(c[0], 0.6))),
              grow: 0.35,
            ),
            s.box(-4.2, 24.4, 3.9, 8.4, 6.8, 0.9, (side, x, y, w, h) {
              final from = x < w / 2 ? x : w - 1 - x;
              if (side == Side.top) {
                return from == 0 ? clear : hide(3)(side, x, y, w, h);
              }
              if (side == Side.bottom) {
                return from <= 1 ? clear : hide(3)(side, x, y, w, h);
              }
              if (from == 0 && (y == 0 || y >= h - 3)) return clear;
              if (from == 1 && y == h - 1) return clear;
              return hide(3)(side, x, y, w, h);
            }, detail: 2),
            for (final x in const [-3.5, 0.9]) ...[
              s.box(x, 27, 4.6, 2.6, 2.6, 0.7, (side, x, y, w, h) {
                final corner = (x == 0 || x == w - 1) && (y == 0 || y == h - 1);
                return corner ? clear : metal(c[1])(side, x, y, w, h);
              }, detail: 2),
              s.box(
                x + 0.6,
                27.6,
                5,
                1.4,
                1.4,
                0.5,
                light(c[2]),
                detail: 2,
                glow: true,
              ),
            ],
          ],
          parts: [
            CosmeticPart(
              pivot: const [0, 26.6, 4.6],
              turn: const [10, 0, 0],
              cubes: [s.box(-1.7, 25, 4.6, 3.4, 2.8, 2.8, hide(5), detail: 2)],
              parts: [
                CosmeticPart(
                  pivot: const [0, 26.8, 7.2],
                  turn: const [12, 0, 0],
                  cubes: [
                    s.box(-1.25, 25.4, 7, 2.5, 2.1, 2.6, hide(6), detail: 2),
                    s.box(-1.4, 25.3, 7.4, 2.8, 2.3, 0.6, metal(c[1])),
                  ],
                  parts: [
                    CosmeticPart(
                      pivot: const [0, 26.8, 9.4],
                      turn: const [16, 0, 0],
                      cubes: [
                        s.box(
                          -0.75,
                          25.9,
                          9.2,
                          1.5,
                          1.4,
                          2.6,
                          hide(7),
                          detail: 2,
                        ),
                      ],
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
    'bell_collar',
    CosmeticSlot.neck,
    names: [
      'Bell Collar',
      'Belhalsband',
      'Collier à grelot',
      'Collar con cascabel',
      '铃铛项圈',
    ],
    looks: {
      'red': [0xFFC9374A, 0xFFF2BE3E],
      'blue': [0xFF3D6CC0, 0xFFDDE4EF],
      'pink': [0xFFF08DB4, 0xFFF2BE3E],
    },
    build: (s, c) => [
      CosmeticPart(
        bone: _body,
        cubes: [
          s.box(-4.4, 22.7, -2.6, 8.8, 1.5, 5.4, (side, x, y, w, h) {
            if (y == 1 && x % 3 == 1 && around.contains(side)) {
              return shade(c[1], 1.1);
            }
            return cloth(c[0], grain: 0.03)(side, x, y, w, h);
          }, detail: 2),
        ],
        parts: [
          // A bow behind the bell.
          ...s.pair(
            CosmeticPart(
              pivot: const [0.4, 22.8, 3],
              turn: const [0, 10, -10],
              cubes: [
                s.box(0.4, 21.5, 2.7, 3, 2.6, 0.7, (side, x, y, w, h) {
                  final edge = y == 0 || y == h - 1;
                  if (side == Side.top || side == Side.bottom) {
                    if (x < 2) return clear;
                  } else if (side == Side.right) {
                    if (edge) return clear;
                  } else if (side == Side.front || side == Side.back) {
                    final inner = side == Side.front ? x < 2 : w - 1 - x < 2;
                    if (inner && edge) return clear;
                  }
                  return shade(c[0], x < 2 && side != Side.back ? 0.8 : 1.12 - y * 0.04);
                }, detail: 2),
              ],
            ),
          ),
          CosmeticPart(
            pivot: const [0, 22.6, 3.6],
            waves: [wave(MotionAxis.rz, 13, 1.7), wave(MotionAxis.rx, 5, 2.3)],
            cubes: [
              s.box(-0.5, 22, 3.2, 1, 0.9, 0.7, metal(shade(c[1], 0.8))),
              s.box(-1.4, 19.4, 2.9, 2.8, 2.8, 2.4, (side, x, y, w, h) {
                final slit =
                    side == Side.front &&
                    (y == h - 2 && x > 0 && x < w - 1 ||
                        y == h - 1 && (x - (w - 1) / 2).abs() < 1);
                if (slit) return _dark;
                if (around.contains(side) && y == 2) return shade(c[1], 0.7);
                return metal(c[1])(side, x, y, w, h);
              }, detail: 2),
            ],
          ),
        ],
      ),
    ],
  ),
  Design(
    'raincoat',
    CosmeticSlot.top,
    names: ['Raincoat', 'Regenjas', 'Ciré', 'Impermeable', '雨衣'],
    looks: {
      // Coat, buttons, lining.
      'yellow': [0xFFF2C12E, 0xFF5A4630, 0xFF8A5F18],
      'red': [0xFFD2454A, 0xFFF6EBDD, 0xFF6E1F2C],
      'frog': [0xFF62AE4C, 0xFFF5F0D0, 0xFF2E5A2C],
    },
    build: (s, c) {
      // Wet and smooth, with drops running down.
      Paint wax(int seed) => (side, x, y, w, h) {
        final tone = switch (side) {
          Side.top => 1.12,
          Side.bottom => 0.7,
          _ => 1.06 - y / h * 0.18,
        };
        final drop = noise(x, y ~/ 2, seed + side.index * 9) > 0.93;
        return shade(c[0], tone + (drop ? (y.isEven ? 0.3 : 0.16) : 0));
      };
      return [
        CosmeticPart(
          bone: _body,
          cubes: [
            s.box(
              -4,
              12.4,
              -2,
              8,
              11.6,
              4,
              layered(wax(1), (side, x, y, w, h) {
                if (side != Side.front) return null;
                final middle = w ~/ 2;
                if (x == middle) return shade(c[0], 0.7);
                final button = x == middle + 2 || x == middle - 2;
                return button && y % 6 == 4 ? c[1] : null;
              }),
              grow: 0.6,
              detail: 2,
            ),
            // Pockets with a flap.
            for (final x in const [-3.9, 1.3])
              s.box(x, 13.2, 2.5, 2.6, 2.6, 0.5, (side, x, y, w, h) {
                if (y == 2) return shade(c[0], 0.62);
                return shade(c[0], y < 2 ? 1.16 : 0.96);
              }, detail: 2),
            // The hood, down.
            s.box(-4.2, 21, -5, 8.4, 3.4, 2.6, (side, x, y, w, h) {
              if (side == Side.top) {
                final rim = x == 0 || x == w - 1 || y == 0;
                return rim ? shade(c[0], 1.18) : shade(c[2], 0.95);
              }
              return wax(8)(side, x, y, w, h);
            }, detail: 1.6),
            s.box(-4.4, 23.2, -2.5, 1.5, 1.5, 5.3, wax(9), detail: 1.6),
            s.box(2.9, 23.2, -2.5, 1.5, 1.5, 5.3, wax(10), detail: 1.6),
          ],
          parts: [
            for (final front in const [true, false])
              CosmeticPart(
                pivot: [0, 12.6, front ? 2.5 : -2.5],
                turn: [front ? -7 : 7, 0, 0],
                waves: [
                  wave(MotionAxis.rx, front ? -1.6 : 1.6, 3.2, front ? 0 : 0.4),
                ],
                cubes: [
                  s.box(-4.7, 7.8, front ? 2 : -2.7, 9.4, 5, 0.7, (
                    side,
                    x,
                    y,
                    w,
                    h,
                  ) {
                    final seam = front && x == w ~/ 2;
                    final flat = side == Side.front || side == Side.back;
                    if (flat && seam) return shade(c[0], 0.7);
                    if (y == h - 1) return shade(c[0], 0.72);
                    final inner = side == (front ? Side.back : Side.front);
                    return inner
                        ? shade(c[2], 0.9)
                        : shade(c[0], 0.98 - y / h * 0.14);
                  }, detail: 2),
                ],
              ),
          ],
        ),
        ...s.pair(
          CosmeticPart(
            bone: _arm,
            cubes: [
              s.box(4, 14, -2, 4, 10, 4, wax(12), grow: 0.55, detail: 2),
              s.box(4, 13.6, -2, 4, 1.8, 4, wax(14), grow: 0.85, detail: 1.6),
            ],
          ),
        ),
      ];
    },
  ),
  Design(
    'tool_belt',
    CosmeticSlot.belt,
    names: [
      'Builder\'s Belt',
      'Bouwersriem',
      'Ceinture de bricoleur',
      'Cinturón de constructor',
      '工匠腰带',
    ],
    looks: {
      // Leather, metal, grips.
      'tan': [0xFFB4783F, 0xFFC9D2DE, 0xFFD3433D],
      'black': [0xFF3B3742, 0xFFE3B64A, 0xFF3FA0D8],
      'green': [0xFF5B7148, 0xFFC9D2DE, 0xFFF0A83A],
    },
    build: (s, c) {
      Paint leather([double tone = 1]) => (side, x, y, w, h) {
        final seam = around.contains(side) && (y == 0 || y == h - 1);
        if (seam && x.isEven) return shade(c[0], 1.35);
        return cloth(shade(c[0], tone), grain: 0.05)(side, x, y, w, h);
      };
      return [
        CosmeticPart(
          bone: _body,
          cubes: [
            s.box(-4, 11.72, -2, 8, 1.7, 4, leather(), grow: 0.893, detail: 2),
            s.box(-1.2, 11.2, 2.57, 2.4, 2.6, 0.77, (side, x, y, w, h) {
              final hole = x > 0 && x < w - 1 && y > 0 && y < h - 1;
              if (side == Side.front && hole) {
                return x == w ~/ 2 ? shade(c[1], 0.8) : shade(c[0], 0.6);
              }
              return metal(c[1])(side, x, y, w, h);
            }, detail: 2),
            // A pouch with nails sticking out.
            s.box(-4.5, 8.8, 2.4, 2.9, 3.2, 1.6, leather(0.92), detail: 2),
            for (final (x, up) in const [(-4.1, 0.9), (-3.3, 1.4), (-2.5, 0.7)])
              s.box(x, 11.8, 3.4, 0.4, up, 0.4, metal(c[1]), detail: 2),
            // A bigger one behind, closed.
            s.box(-3.4, 8.9, -4.3, 4.2, 3.6, 1.6, leather(0.95), detail: 2),
            s.box(-3.6, 11, -4.6, 4.6, 1.8, 2, leather(1.1), detail: 2),
            s.box(-1.7, 10.6, -4.8, 0.9, 0.9, 0.4, metal(c[1]), detail: 2),
          ],
          parts: [
            // The hammer, hanging by its head.
            CosmeticPart(
              pivot: const [3, 12, 3.2],
              waves: [
                wave(MotionAxis.rz, 5, 2.1),
                wave(MotionAxis.rx, 3, 2.7, 0.3),
              ],
              cubes: [
                s.box(1.8, 11, 2.9, 2.8, 1.3, 1.3, metal(c[1]), detail: 2),
                s.box(2.7, 9, 3.2, 0.8, 2.2, 0.7, cloth(0xFFB98A54), detail: 2),
                s.box(2.55, 6.2, 3.05, 1.1, 3, 1, cloth(c[2]), detail: 2),
              ],
            ),
            // A screwdriver behind.
            CosmeticPart(
              pivot: const [2.8, 12, -3.4],
              waves: [wave(MotionAxis.rz, 4, 2.4, 0.5)],
              cubes: [
                s.box(2.1, 11.2, -4, 1.3, 2.6, 1.2, cloth(c[2]), detail: 2),
                s.box(2.5, 8, -3.6, 0.5, 3.4, 0.5, metal(c[1]), detail: 2),
              ],
            ),
          ],
        ),
      ];
    },
  ),
  Design(
    'potion_belt',
    CosmeticSlot.belt,
    names: [
      'Potion Belt',
      'Drankjesriem',
      'Ceinture à potions',
      'Cinturón de pociones',
      '药水腰带',
    ],
    looks: {
      // Leather, then the three brews.
      'brown': [0xFF6B4530, 0xFFF0466A, 0xFF46D6F0, 0xFFA6EC4A],
      'black': [0xFF35313D, 0xFFB65CFF, 0xFFFF7AD0, 0xFF6A8CFF],
      'white': [0xFFDCD3C6, 0xFFFFB13C, 0xFFFFE66A, 0xFFFF6A3C],
    },
    build: (s, c) {
      const glass = 0xFFDDF0F4;
      CosmeticPart bottle(
        double x,
        double z,
        double size,
        double high,
        int brew,
        double at,
      ) => CosmeticPart(
        pivot: [x, 11.8, z],
        waves: [
          wave(MotionAxis.rz, 5, 2.3 + at, at),
          wave(MotionAxis.rx, 3, 2.9, at),
        ],
        cubes: [
          s.box(
            x - size / 2,
            10.4 - high,
            z - 0.8,
            size,
            high,
            1.6,
            (side, x, y, w, h) {
              if (y == 0 && around.contains(side)) return glass;
              if (x == 0 && y < h - 1) return mix(brew, glass, 0.55);
              final foam = noise(x, y, brew & 0xFF) > 0.86;
              return shade(brew, foam ? 1.5 : 1.16 - y / h * 0.32);
            },
            detail: 2,
            glow: true,
          ),
          s.box(x - 0.5, 10.3, z - 0.5, 1, 1, 1, cloth(glass), detail: 2),
          s.box(x - 0.6, 11.1, z - 0.6, 1.2, 0.8, 1.2, cloth(0xFFB08255)),
        ],
      );
      return [
        CosmeticPart(
          bone: _body,
          cubes: [
            s.box(
              -4,
              11.8,
              -2,
              8,
              1.6,
              4,
              (side, x, y, w, h) {
                if (around.contains(side) && y == 1 && x % 4 == 1) {
                  return 0xFFE6BC52;
                }
                return cloth(c[0], grain: 0.05)(side, x, y, w, h);
              },
              grow: 0.887,
              detail: 2,
            ),
            s.box(-4.4, 9.2, -4.2, 3.4, 3.2, 1.5, cloth(c[0]), detail: 2),
            s.box(-4.6, 11, -4.5, 3.8, 1.7, 1.9, cloth(shade(c[0], 1.2))),
          ],
          parts: [
            bottle(-3, 3.7, 2.4, 2.8, c[1], 0),
            bottle(0, 3.7, 1.7, 3.6, c[2], 0.3),
            bottle(3, 3.7, 2.4, 2.4, c[3], 0.6),
            bottle(2, -3.8, 2, 3, c[1], 0.45),
          ],
        ),
      ];
    },
  ),
  Design(
    'koi_trousers',
    CosmeticSlot.bottom,
    names: [
      'Koi Pond Trousers',
      'Koivijverbroek',
      'Pantalon bassin de koïs',
      'Pantalón estanque koi',
      '锦鲤池长裤',
    ],
    looks: {
      // Water, foam, fish, their spots.
      'pond': [0xFF2A5C8C, 0xFF8FD0E4, 0xFFFAF0E4, 0xFFF0602E],
      'night': [0xFF25234A, 0xFF7F78D0, 0xFFF6D36A, 0xFFFFFFFF],
      'jade': [0xFF1F7466, 0xFFA2E8C4, 0xFFFAF0E4, 0xFF2E2A36],
    },
    build: (s, c) {
      // One koi, swimming up.
      const koi = [
        '..oo..',
        '.oxxo.',
        '.oxxo.',
        'ooooxo',
        '.oooo.',
        '.oxx..',
        '..xo..',
        '..oo..',
        '.oo.o.',
        '.o..o.',
      ];
      int water(int a, int y) {
        final ripple = math.sin(a * 0.7 + math.sin(y * 0.55) * 2.2 + y * 0.3);
        if (ripple > 0.93) return shade(c[1], 0.9);
        return shade(c[0], 1.08 - y * 0.012 + ripple * 0.08);
      }

      Paint leg({required bool other}) => (side, x, y, w, h) {
        if (!around.contains(side)) return shade(c[0], 0.8);
        final a = girth(side, x, 9, 10);
        final fish = {'o': c[2], 'x': c[3]};
        final at = switch (side) {
          Side.front => (x - 1, y - (other ? 3 : 8)),
          Side.back => (x - 1, y - (other ? 9 : 4)),
          Side.left => (x - 2, y - 6),
          _ => (-1, -1),
        };
        final hit = drawing(koi, fish, at.$1, at.$2);
        if (hit != null) return hit;
        if (y >= h - 2) return shade(c[1], y == h - 1 ? 0.8 : 1.05);
        return water(a, y);
      };
      CosmeticPart legging({required bool other}) => CosmeticPart(
        bone: _leg,
        cubes: [
          s.box(
            -0.04,
            1.4,
            -2.45,
            4.49,
            10.8,
            4.9,
            leg(other: other),
            grow: other ? 0 : 0.03,
            detail: 2,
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
              1.5,
              4,
              (side, x, y, w, h) {
                if (y == 0) return shade(c[1], 1.02);
                return water(girth(side, x, w, 8), y);
              },
              grow: 0.52,
              detail: 2,
            ),
            // The cord it is tied with.
            s.box(-1.1, 12.4, 2.4, 0.9, 0.9, 0.5, cloth(c[2]), detail: 2),
            s.box(0.2, 12.4, 2.4, 0.9, 0.9, 0.5, cloth(c[2]), detail: 2),
            s.box(-0.65, 10.8, 2.5, 0.4, 1.8, 0.3, cloth(c[2]), detail: 2),
            s.box(0.3, 11.3, 2.5, 0.4, 1.3, 0.3, cloth(c[2]), detail: 2),
          ],
        ),
        legging(other: false),
        s.mirrored(legging(other: true)),
      ];
    },
  ),
  Design(
    'duck_slippers',
    CosmeticSlot.boots,
    names: [
      'Duckling Slippers',
      'Eendjespantoffels',
      'Chaussons caneton',
      'Pantuflas de patito',
      '小鸭拖鞋',
    ],
    looks: {
      'yellow': [0xFFF9D648, 0xFFF08A2C],
      'white': [0xFFF6F3EE, 0xFFF2A73A],
      'mallard': [0xFF2F7D5B, 0xFFE8C04A],
    },
    build: (s, c) {
      final down = fur(c[0], seed: 4);
      return s.legPair(
        CosmeticPart(
          bone: _leg,
          cubes: [
            s.box(
              -0.04,
              -0.06,
              -2.9,
              4.85,
              2.96,
              6.9,
              layered(down, (side, x, y, w, h) {
                if (side == Side.bottom) return shade(c[1], 0.8);
                if (side != Side.front || y < 1 || y > 2) return null;
                if (x != 1 && x != w - 2) return null;
                return y == 1 ? 0xFFFFFFFF : _dark;
              }),
              detail: 1.8,
            ),
            // Fluff around the ankle.
            s.box(
              -0.09,
              2.6,
              -2.6,
              4.69,
              1.6,
              5.2,
              (side, x, y, w, h) {
                const cw = 8, cd = 9;
                bool notchAt(Side s, int tx) => girth(s, tx, cw, cd) % 3 == 0;
                final notch = switch (side) {
                  Side.top =>
                    (y == h - 1 && notchAt(Side.front, x)) ||
                        (y == 0 && notchAt(Side.back, w - 1 - x)) ||
                        (x == 0 && notchAt(Side.right, y)) ||
                        (x == w - 1 && notchAt(Side.left, h - 1 - y)),
                  Side.bottom => false,
                  _ => y == 0 && notchAt(side, x),
                };
                return notch
                    ? clear
                    : fur(shade(c[0], 1.16), seed: 8)(side, x, y, w, h);
              },
              detail: 1.8,
            ),
            // The bill, a little open.
            s.box(1, 1, 3.9, 2.8, 0.6, 1.7, metal(c[1]), detail: 2),
            s.box(
              1.3,
              0.4,
              3.9,
              2.2,
              0.5,
              1.2,
              cloth(shade(c[1], 0.8)),
              detail: 2,
            ),
          ],
          parts: [
            // A tuft on its head and a tail behind.
            CosmeticPart(
              pivot: const [2.4, 2.8, 3],
              turn: const [-24, 0, 0],
              waves: [wave(MotionAxis.rz, 12, 1.4)],
              cubes: [
                s.box(2.1, 2.7, 2.8, 0.6, 1.5, 0.5, down, detail: 2),
                s.box(1.5, 2.7, 2.8, 0.5, 0.9, 0.5, down, detail: 2),
              ],
            ),
            CosmeticPart(
              pivot: const [2.4, 1.6, -2.8],
              turn: const [34, 0, 0],
              waves: [wave(MotionAxis.ry, 16, 0.9)],
              cubes: [s.box(1.5, 1.2, -4.6, 1.8, 0.9, 2, down, detail: 2)],
            ),
            // Its wing.
            CosmeticPart(
              pivot: const [4.8, 2.2, 1],
              waves: [wave(MotionAxis.rz, 10, 1.1)],
              cubes: [
                s.box(
                  4.7,
                  0.8,
                  -1.8,
                  0.6,
                  1.5,
                  3,
                  fur(shade(c[0], 0.86), seed: 6),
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
    'rocket_boots',
    CosmeticSlot.boots,
    names: [
      'Rocket Boots',
      'Raketlaarzen',
      'Bottes fusée',
      'Botas cohete',
      '火箭靴',
    ],
    looks: {
      // Shell, trim, flame.
      'red': [0xFFD8423E, 0xFFDCE2EA, 0xFFFFA52E],
      'white': [0xFFE9EBF2, 0xFF4A74D8, 0xFF56D8FF],
      'black': [0xFF35323E, 0xFFE3B64A, 0xFFC45CFF],
    },
    build: (s, c) => s.legPair(
      CosmeticPart(
        bone: _leg,
        cubes: [
          s.box(-0.04, 0.8, -2.6, 4.64, 5.2, 5.2, (side, x, y, w, h) {
            if (around.contains(side) && y == 4) return shade(c[1], 0.95);
            return metal(c[0])(side, x, y, w, h);
          }, detail: 1.6),
          s.box(-0.1, 5.7, -2.8, 4.9, 1.2, 5.6, metal(c[1]), detail: 1.6),
          s.box(-0.08, 0.7, 2.4, 4.72, 2.3, 1.8, metal(c[0]), detail: 1.6),
          s.box(-0.14, -0.06, -2.8, 4.94, 0.96, 7.2, metal(0xFF4A4656)),
          // A lamp on the instep.
          s.box(
            1.6,
            3.2,
            2.4,
            1.3,
            1.3,
            0.6,
            light(c[2]),
            detail: 2,
            glow: true,
          ),
        ],
        parts: [
          // The engine at the heel, and what comes out of it.
          CosmeticPart(
            pivot: const [2.3, 4, -3],
            turn: const [24, 0, 0],
            cubes: [
              s.box(1, 2.2, -4.6, 2.6, 3.4, 2, metal(c[1]), detail: 2),
              s.box(1.4, 5.5, -4.2, 1.8, 0.7, 1.2, metal(c[0]), detail: 2),
              s.box(0.8, 1.6, -4.8, 3, 0.8, 2.4, metal(0xFF4A4656), detail: 2),
            ],
            parts: [
              CosmeticPart(
                pivot: const [2.3, 1.7, -3.6],
                waves: [
                  wave(MotionAxis.py, 0.35, 0.31),
                  wave(MotionAxis.rz, 5, 0.43),
                ],
                cubes: [
                  s.box(
                    1.4,
                    0.2,
                    -4.4,
                    1.8,
                    1.8,
                    1.6,
                    (side, x, y, w, h) => shade(c[2], 1.2 - y / h * 0.3),
                    detail: 2,
                    glow: true,
                  ),
                  s.box(
                    1.8,
                    -0.7,
                    -4,
                    1,
                    2,
                    0.8,
                    (side, x, y, w, h) => shade(c[2], 1.6),
                    detail: 2,
                    glow: true,
                  ),
                ],
              ),
            ],
          ),
          // A fin on the outside.
          CosmeticPart(
            cubes: [
              s.box(4.9, 1.2, -3.4, 0.5, 4.2, 3.4, (side, x, y, w, h) {
                if (side == Side.left || side == Side.right) {
                  final back = side == Side.right ? x : w - 1 - x;
                  if (y < back * 0.9) return clear;
                  return shade(c[1], y == h - 1 ? 0.75 : 1.05);
                }
                return side == Side.back ? shade(c[1], 0.9) : clear;
              }, detail: 2),
            ],
          ),
        ],
      ),
    ),
  ),
  Design(
    'star_bracers',
    CosmeticSlot.gloves,
    names: [
      'Star Bracers',
      'Sterrenarmbanden',
      'Brassards étoilés',
      'Brazales estelares',
      '星辰护腕',
    ],
    looks: {
      'gold': [0xFFE8B23C, 0xFF2C2A54, 0xFFFFF0A8],
      'silver': [0xFFC9D2E0, 0xFF3A2C5C, 0xFFA8F0FF],
      'rose': [0xFFE59A8C, 0xFF5A2444, 0xFFFFD0EC],
    },
    build: (s, c) => s.pair(
      CosmeticPart(
        bone: _arm,
        cubes: [
          s.box(
            4,
            13.4,
            -2,
            4,
            4.6,
            4,
            (side, x, y, w, h) {
              final star = noise(x, y, side.index + 3);
              if (star > 0.93) return c[2];
              return shade(c[1], 1.12 - y / h * 0.24 + star * 0.1);
            },
            grow: 0.4,
            detail: 2,
          ),
          s.box(4, 17.6, -2, 4, 0.9, 4, metal(c[0]), grow: 0.65, detail: 2),
          s.box(4, 13, -2, 4, 0.9, 4, metal(c[0]), grow: 0.65, detail: 2),
        ],
        parts: [
          CosmeticPart(
            pivot: const [8.7, 15.8, 0],
            waves: [wave(MotionAxis.rx, 12, 3.4)],
            cubes: [
              s.box(
                8.4,
                14.05,
                -1.75,
                0.6,
                3.5,
                3.5,
                (side, x, y, w, h) {
                  if (side != Side.left && side != Side.right) return clear;
                  return drawing(
                        const [
                          '...#...',
                          '...#...',
                          '#######',
                          '.#####.',
                          '..###..',
                          '.##.##.',
                          '.#...#.',
                        ],
                        {'#': shade(c[2], 1.12 - y * 0.05)},
                        x,
                        y,
                      ) ??
                      clear;
                },
                detail: 2,
                glow: true,
              ),
            ],
          ),
        ],
      ),
    ),
  ),
  Design(
    'waterfall_cape',
    CosmeticSlot.cape,
    names: [
      'Waterfall Cape',
      'Watervalcape',
      'Cape cascade',
      'Capa cascada',
      '瀑布披风',
    ],
    frames: 16,
    frameTime: 0.08,
    looks: {
      // Deep water, light water, foam, moss.
      'spring': [0xFF2C7FC2, 0xFF6FC8EC, 0xFFF2FDFF, 0xFF5E9A3C],
      'dusk': [0xFF5A3FA8, 0xFFE58CC8, 0xFFFFF0F6, 0xFF3E6A6A],
      'lava': [0xFFC8321C, 0xFFFF8A2A, 0xFFFFF0A0, 0xFF3C3440],
    },
    build: (s, c) {
      int falling(int x, int y, int w, int h) {
        final t = s.moment * 2 * math.pi;
        // Moss and stones that the water comes out from under.
        final edge = 2 + noise(x ~/ 2, 1, 4) * 3.4;
        if (y < edge) {
          return oneOf(leafTones(c[3]), noise(x, y, 6) * 0.8 + 0.1);
        }
        if (y < edge + 1) return shade(c[0], 0.7);
        // Foam where it lands, going up and down.
        final foam =
            h - 4 - noise(x, 2, 8) * 3 - math.sin(t + noise(x, 3) * 9) * 1.4;
        if (y > foam) {
          final n = noise(x, (y + (s.moment * 16).round()) % 16, 5);
          return n > 0.4 ? c[2] : shade(c[1], 1.15);
        }
        // Each stream falls a whole number of times, so the pictures loop.
        final speed = noise(x ~/ 2, 7, 2) > 0.5 ? 2 : 1;
        final from = (y - (s.moment * 32 * speed).round()) % 32;
        final streak = noise(x, from ~/ 4, 11);
        final deep = blotches(x, 3, 3, 9);
        if (streak > 0.86) return c[2];
        if (streak > 0.6) return shade(c[1], 1.04);
        return mix(c[0], c[1], deep * 0.6 + streak * 0.2);
      }

      return [
        CosmeticPart(
          bone: _body,
          pivot: const [0, 24, -2.4],
          drape: true,
          cubes: [
            s.box(
              -5,
              7.8,
              -3.4,
              10,
              16.2,
              0.8,
              (side, x, y, w, h) => switch (side) {
                Side.back => falling(x, y, w, h),
                Side.front => shade(c[0], 0.8 - y / h * 0.2),
                Side.left => falling(0, y, w, h),
                Side.right => falling(19, y, w, h),
                Side.top => shade(c[3], 0.9),
                Side.bottom => c[2],
              },
              detail: 2,
            ),
          ],
        ),
      ];
    },
  ),
  Design(
    'snail_shell',
    CosmeticSlot.back,
    names: [
      'Snail Shell',
      'Slakkenhuis',
      'Coquille d\'escargot',
      'Concha de caracol',
      '蜗牛壳',
    ],
    looks: {
      // Shell, its line, straps.
      'amber': [0xFFD99A4E, 0xFF7A3F22, 0xFF5E4632],
      'pearl': [0xFFEFE2E8, 0xFFB57FC0, 0xFF6E5A78],
      'moss': [0xFF8FA85A, 0xFF3E5A34, 0xFF4A3A2C],
    },
    build: (s, c) {
      // One spiral over all layers, so it keeps running where they step up.
      Paint layer(double size, double wide, double high) => (side, x, y, w, h) {
        if (side == Side.front) return shade(c[0], 0.7);
        if (side != Side.back) {
          final rib = (side == Side.top || side == Side.bottom ? x : y) % 4;
          final tone = switch (side) {
            Side.top => 1.14,
            Side.bottom => 0.66,
            _ => 0.94,
          };
          return shade(c[0], tone - (rib == 0 ? 0.2 : 0));
        }
        final px = ((x + 0.5) / w - 0.5) * wide;
        final py = ((y + 0.5) / h - 0.5) * high;
        final far = math.sqrt(px * px + py * py);
        final turns = math.atan2(py, px) / (2 * math.pi);
        final at = (far / 1.75 - turns) % 1;
        if (at < 0.27) return shade(c[1], 1.05);
        return shade(c[0], 1.24 - at * 0.32 - (py / size) * 0.2);
      };
      // Two boxes across each other for each step, so its corners are cut off.
      List<CosmeticCube> step(double size, double z, double deep) => [
        for (final (wide, high, back) in [
          (size, size * 0.6, 0.0),
          (size * 0.6, size, 0.06),
          (size * 0.84, size * 0.84, 0.03),
        ])
          s.box(
            -wide / 2,
            17.2 - high / 2,
            z + back,
            wide,
            high,
            deep - 2 * back,
            layer(size, wide, high),
            detail: 2,
          ),
      ];
      return [
        CosmeticPart(
          bone: _body,
          cubes: [
            ...step(10, -5, 2.4),
            ...step(8, -6.4, 1.5),
            ...step(5, -7.6, 1.3),
            s.box(-1, 16.2, -8.4, 2, 2, 0.9, layer(2, 2, 2), detail: 2),
            // The lip of the shell and the straps.
            s.box(-5.4, 12, -4.6, 3.4, 2.6, 2.2, (side, x, y, w, h) {
              return shade(c[0], side == Side.bottom ? 0.6 : 1.12 - y * 0.05);
            }, detail: 1.6),
            for (final x in const [-3.5, 2.1])
              s.box(
                x,
                13.4,
                -2,
                1.4,
                10.6,
                4,
                only(const {...around, Side.top}, cloth(c[2])),
                grow: 0.35,
                detail: 1.5,
              ),
          ],
        ),
      ];
    },
  ),
  Design(
    'umbrella',
    CosmeticSlot.back,
    names: ['Umbrella', 'Paraplu', 'Parapluie', 'Paraguas', '雨伞'],
    looks: {
      // Two panels, handle.
      'candy': [0xFFE2475C, 0xFFFBF3EA, 0xFF8A5530],
      'night': [0xFF2B2F5C, 0xFFF2D266, 0xFFC9D2E0],
      'melon': [0xFF3E9A5C, 0xFFF77C86, 0xFF6B4630],
    },
    build: (s, c) {
      Paint folds() => (side, x, y, w, h) {
        if (!around.contains(side)) return shade(c[0], 0.7);
        final a = girth(side, x, w, w) + y ~/ 5;
        final panel = a ~/ 2 % 2 == 0 ? c[0] : c[1];
        return shade(panel, (a.isEven ? 1.1 : 0.88) - y / h * 0.1);
      };
      return [
        CosmeticPart(
          bone: _body,
          pivot: const [0, 17, -3.8],
          turn: const [0, 0, 34],
          cubes: [
            // Folded, its point down.
            s.box(-1.7, 14.6, -5.5, 3.4, 5.6, 3.4, folds(), detail: 2),
            s.box(-1.3, 10.2, -5.1, 2.6, 4.6, 2.6, folds(), detail: 2),
            s.box(-0.8, 7, -4.6, 1.6, 3.4, 1.6, folds(), detail: 2),
            s.box(-0.3, 5.4, -4.1, 0.6, 1.8, 0.6, metal(0xFFC9D2E0), detail: 2),
            s.box(
              -1.8,
              16.4,
              -5.6,
              3.6,
              0.8,
              3.6,
              cloth(shade(c[1], 0.94)),
              detail: 2,
            ),
            s.box(-0.35, 20, -4.15, 0.7, 4, 0.7, metal(0xFFC9D2E0), detail: 2),
            // The crook.
            s.box(-0.56, 23.6, -4.36, 1.12, 3.1, 1.12, cloth(c[2]), detail: 2),
            s.box(-0.6, 26.6, -4.4, 3.4, 1.2, 1.2, cloth(c[2]), detail: 2),
            s.box(1.74, 25, -4.36, 1.02, 1.7, 1.12, cloth(c[2]), detail: 2),
          ],
        ),
        CosmeticPart(
          bone: _body,
          pivot: const [0, 18, 0],
          turn: const [0, 0, 34],
          cubes: [s.box(-5, 17.2, -2.7, 10, 1.4, 0.5, cloth(shade(c[2], 0.8)))],
        ),
      ];
    },
  ),
  Design(
    'stained_glass_wings',
    CosmeticSlot.wings,
    names: [
      'Stained Glass Wings',
      'Glas-in-loodvleugels',
      'Ailes en vitrail',
      'Alas de vidriera',
      '彩绘玻璃之翼',
    ],
    translucent: true,
    looks: {
      'rose': [0xFFFF5C8A, 0xFFFFB03C, 0xFF9C5CFF, 0xFF4CC8FF],
      'forest': [0xFF52D46C, 0xFFD8EC4A, 0xFF2AA8A0, 0xFFFFC94A],
      'dawn': [0xFFFF8A5C, 0xFFFFE07A, 0xFFFF6FB0, 0xFFB48CFF],
    },
    build: (s, c) {
      const lead = 0xFF2A2632;
      const upper = [
        (0.0, 16.0),
        (6.0, 6.0),
        (18.0, 0.5),
        (31.0, 1.5),
        (37.5, 8.0),
        (34.0, 17.0),
        (22.0, 22.0),
        (6.0, 21.0),
      ];
      const lower = [
        (1.0, 20.0),
        (12.0, 21.0),
        (24.0, 23.0),
        (27.0, 29.0),
        (20.0, 35.5),
        (11.0, 34.0),
        (4.0, 28.0),
      ];
      // The middle of every pane.
      const panes = [
        (8.0, 11.0),
        (15.0, 5.0),
        (24.0, 4.0),
        (32.0, 6.0),
        (33.0, 13.0),
        (25.0, 11.0),
        (17.0, 12.0),
        (26.0, 18.0),
        (15.0, 19.0),
        (6.0, 18.0),
        (8.0, 25.0),
        (16.0, 25.0),
        (23.0, 27.0),
        (18.0, 32.0),
        (11.0, 31.0),
      ];
      double edge(List<(double, double)> shape, double x, double y) {
        var nearest = double.infinity;
        for (var i = 0; i < shape.length; i++) {
          final (ax, ay) = shape[i];
          final (bx, by) = shape[(i + 1) % shape.length];
          nearest = math.min(nearest, toSegment(x, y, ax, ay, bx, by));
        }
        return nearest;
      }

      int glass(Side side, int x, int y, int w, int h) {
        final px = x + 0.5, py = y + 0.5;
        final top = inside(upper, px, py), low = inside(lower, px, py);
        if (!top && !low) return clear;
        if (edge(top ? upper : lower, px, py) < 0.95) return lead;
        var first = double.infinity, second = double.infinity, pane = 0;
        for (final (i, (cx, cy)) in panes.indexed) {
          final far = math.sqrt(math.pow(px - cx, 2) + math.pow(py - cy, 2));
          if (far < first) {
            second = first;
            first = far;
            pane = i;
          } else if (far < second) {
            second = far;
          }
        }
        if (second - first < 1.05) return lead;
        final streak = (x + y) % 9 == 0 ? 1.4 : 1.12;
        final color = c[(pane * 3 + pane ~/ 4) % 4];
        return faded(shade(color, streak - first * 0.03), 205);
      }

      return s.pair(
        CosmeticPart(
          bone: _body,
          pivot: const [0.8, 19, -2.9],
          turn: const [0, 28, 4],
          waves: [wave(MotionAxis.ry, 13, 2.8)],
          cubes: [s.box(0.8, 7, -2.9, 19, 18, 0, glass, detail: 2, glow: true)],
        ),
      );
    },
  ),
  Design(
    'squirrel_tail',
    CosmeticSlot.tail,
    names: [
      'Squirrel Tail',
      'Eekhoornstaart',
      'Queue d\'écureuil',
      'Cola de ardilla',
      '松鼠尾巴',
    ],
    looks: {
      'red': [0xFFC4622E, 0xFFF0B27A],
      'grey': [0xFF8B8A94, 0xFFE4E2E8],
      'black': [0xFF38323E, 0xFF7E6C86],
    },
    build: (s, c) {
      // A lighter edge all round, as when the light comes from behind.
      Paint brush(int seed) => (side, x, y, w, h) {
        final rim = side == Side.left || side == Side.right;
        final n = noise(x, y ~/ 2, seed + side.index);
        final near = math.min(x, w - 1 - x);
        final pale = rim || near == 0 || (near == 1 && n > 0.5);
        return shade(pale ? c[1] : c[0], 0.86 + n * 0.3);
      };
      return [
        CosmeticPart(
          bone: _body,
          pivot: const [0, 12.6, -2.2],
          turn: const [-58, 0, 0],
          waves: [wave(MotionAxis.rz, 5, 3)],
          cubes: [
            s.box(-1.3, 12.4, -3.4, 2.6, 4.4, 2.6, brush(1), detail: 1.7),
          ],
          parts: [
            CosmeticPart(
              pivot: const [0, 16.4, -2.2],
              turn: const [44, 0, 0],
              waves: [wave(MotionAxis.rz, 5, 3, 0.9)],
              cubes: [
                s.box(-2.1, 15.8, -4, 4.2, 5.2, 3.8, brush(2), detail: 1.7),
              ],
              parts: [
                CosmeticPart(
                  pivot: const [0, 20.4, -2.2],
                  turn: const [10, 0, 0],
                  waves: [
                    wave(MotionAxis.rz, 4, 3, 0.8),
                    wave(MotionAxis.rx, 3, 2.2),
                  ],
                  cubes: [
                    s.box(
                      -2.6,
                      19.8,
                      -4.6,
                      5.2,
                      5.4,
                      4.6,
                      brush(3),
                      detail: 1.7,
                    ),
                  ],
                  parts: [
                    // The curl at the top goes back out.
                    CosmeticPart(
                      pivot: const [0, 24.6, -2.6],
                      turn: const [-52, 0, 0],
                      waves: [wave(MotionAxis.rx, 5, 2.2, 0.85)],
                      cubes: [
                        s.box(
                          -2.2,
                          23.6,
                          -4.4,
                          4.4,
                          4,
                          3.8,
                          brush(4),
                          detail: 1.7,
                        ),
                        s.box(
                          -1.4,
                          27.4,
                          -3.8,
                          2.8,
                          1.5,
                          2.6,
                          fur(c[1], seed: 5),
                          detail: 1.7,
                        ),
                      ],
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
    'little_frog',
    CosmeticSlot.shoulder,
    names: ['Little Frog', 'Kikkertje', 'Petite grenouille', 'Ranita', '小青蛙'],
    looks: {
      // Skin, belly, eyes.
      'green': [0xFF63B548, 0xFFE8F2B4, 0xFFF6C63C],
      'blue': [0xFF2F7FE0, 0xFFBFE9FF, 0xFFFF9A3C],
      'orange': [0xFFEE8434, 0xFFFFE9C0, 0xFF6FE0C8],
    },
    build: (s, c) {
      Paint skin(int seed) => (side, x, y, w, h) {
        final spot = blotches(x, y, 1.8, seed + side.index) < 0.27;
        final tone = side == Side.top ? 1.14 : 1.06 - y / h * 0.18;
        return shade(c[0], tone - (spot ? 0.24 : 0));
      };
      return [
        CosmeticPart(
          bone: _body,
          cubes: [
            s.box(
              4.5,
              24.5,
              -1.9,
              3.4,
              2.1,
              3.6,
              layered(skin(1), (side, x, y, w, h) {
                if (side != Side.front) return null;
                // A wide mouth over a light belly.
                if (y == 1) return shade(c[0], 0.5);
                return y > 1 ? shade(c[1], 1.04 - y * 0.03) : null;
              }),
              detail: 2,
            ),
            // Folded legs and front feet.
            s.box(3.9, 24.3, -2.1, 1, 1.5, 2.6, skin(4), detail: 2),
            s.box(7.5, 24.3, -2.1, 1, 1.5, 2.6, skin(5), detail: 2),
            s.box(4.4, 24.2, 1.2, 1, 0.5, 1.2, skin(6), detail: 2),
            s.box(7, 24.2, 1.2, 1, 0.5, 1.2, skin(7), detail: 2),
            for (final x in const [4.4, 6.7])
              s.box(
                x,
                26.3,
                0.2,
                1.3,
                1.3,
                1.3,
                layered(skin(8), (side, x, y, w, h) {
                  if (side != Side.front) return null;
                  return y == 1 ? (x == 1 ? _dark : c[2]) : shade(c[2], 1.2);
                }),
                detail: 2,
              ),
          ],
          parts: [
            // It breathes with its throat.
            CosmeticPart(
              pivot: const [6.2, 25, 1.5],
              waves: [wave(MotionAxis.pz, 0.32, 0.8)],
              cubes: [
                s.box(
                  5.2,
                  24.6,
                  1.05,
                  2,
                  1,
                  0.7,
                  cloth(shade(c[1], 1.06), grain: 0.02),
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
    'little_ufo',
    CosmeticSlot.pet,
    names: ['Little UFO', 'Kleine ufo', 'Petit ovni', 'Pequeño ovni', '小飞碟'],
    translucent: true,
    looks: {
      // Hull, lamps, pilot.
      'silver': [0xFFC3CBDA, 0xFF6CF0B0, 0xFF7ED860],
      'gold': [0xFFE8B850, 0xFFFF7AC0, 0xFFB48CFF],
      'midnight': [0xFF4B4A74, 0xFF5CD8FF, 0xFFFFA65C],
    },
    build: (s, c) {
      final hull = metal(c[0]);
      return [
        CosmeticPart(
          bone: AvatarBone.root,
          pivot: const [-13, 27, -1],
          waves: [
            wave(MotionAxis.py, 1, 3.1),
            wave(MotionAxis.rz, 7, 2.6),
            wave(MotionAxis.px, 0.6, 4.7),
          ],
          cubes: [
            // The pilot looks where you look.
            s.box(-14.1, 27.55, -1.9, 2.2, 2.45, 1.8, (side, x, y, w, h) {
              if (side == Side.front && y >= 1 && y <= 2 && x != 2) {
                return x == 0 || x == w - 1 ? shade(c[2], 1.1) : _dark;
              }
              return shade(c[2], 1.12 - y * 0.06);
            }, detail: 2.3),
          ],
          parts: [
            CosmeticPart(
              pivot: const [-13, 26.6, -1],
              spin: 70,
              cubes: [
                s.box(-17, 26, -3.4, 8, 1.2, 4.8, hull, detail: 1.6),
                s.box(-15.4, 26.04, -5, 4.8, 1.12, 8, hull, detail: 1.6),
                s.box(-16.3, 26.08, -4.3, 6.6, 1.04, 6.6, hull, detail: 1.6),
                s.box(-15.35, 27.1, -3.35, 4.7, 0.5, 4.7, hull, detail: 1.6),
                s.box(
                  -15.2,
                  25.2,
                  -3.2,
                  4.4,
                  0.9,
                  4.4,
                  metal(shade(c[0], 0.7)),
                  detail: 1.6,
                ),
                for (final (x, z) in const [
                  (-17.3, -1.4),
                  (-9.5, -1.4),
                  (-13.4, -5.3),
                  (-13.4, 2.5),
                  (-16.15, -4.15),
                  (-10.65, -4.15),
                  (-16.15, 1.35),
                  (-10.65, 1.35),
                ])
                  s.box(
                    x,
                    26.25,
                    z,
                    0.8,
                    0.7,
                    0.8,
                    light(c[1]),
                    detail: 2,
                    glow: true,
                  ),
              ],
            ),
            // Its light, looking for something on the ground.
            CosmeticPart(
              pivot: const [-13, 25.2, -1],
              waves: [
                wave(MotionAxis.rx, 7, 3.7),
                wave(MotionAxis.rz, 7, 2.9, 0.25),
              ],
              cubes: [
                s.box(
                  -14.3,
                  19.6,
                  -2.3,
                  2.6,
                  5.6,
                  2.6,
                  (side, x, y, w, h) => around.contains(side)
                      ? faded(shade(c[1], 1.2), (130 * (1 - y / h)).round() + 8)
                      : clear,
                  detail: 2,
                  glow: true,
                ),
              ],
            ),
            // The dome is last, so the pilot shows through it.
            CosmeticPart(
              cubes: [
                s.box(
                  -14.9,
                  27.5,
                  -2.9,
                  3.8,
                  3,
                  3.8,
                  (side, x, y, w, h) => side == Side.bottom
                      ? clear
                      : _film(0xFFBFE6F5, 0xFFFFFFFF)(side, x, y, w, h),
                  detail: 1.8,
                ),
              ],
            ),
          ],
        ),
      ];
    },
  ),
  Design(
    'moon_jellyfish',
    CosmeticSlot.pet,
    names: ['Moon Jellyfish', 'Oorkwal', 'Méduse lune', 'Medusa luna', '月亮水母'],
    translucent: true,
    looks: {
      // Bell, light inside.
      'blue': [0xFF7FB8FF, 0xFFE8F6FF],
      'pink': [0xFFFF9AD2, 0xFFFFF0B8],
      'green': [0xFF74F0C0, 0xFFF2FFD0],
    },
    build: (s, c) {
      Paint bell(int alpha) => (side, x, y, w, h) {
        if (side == Side.bottom) return clear;
        if (around.contains(side) && y == h - 1) {
          return x.isEven ? faded(c[1], 235) : faded(c[0], alpha);
        }
        final spot = noise(x, y, side.index + 5) > 0.9;
        return faded(
          spot ? c[1] : shade(c[0], 1.16 - y / h * 0.2),
          spot ? 235 : alpha,
        );
      };
      CosmeticPart arm(double x, double z, double long, double at) {
        Paint ribbon() =>
            (side, u, v, w, h) =>
                faded(shade(c[0], v.isEven ? 1.25 : 0.98), 215 - v * 9);
        final half = long / 2;
        return CosmeticPart(
          pivot: [x, 24.6, z],
          waves: [
            wave(MotionAxis.rx, 11, 2.7, at),
            wave(MotionAxis.rz, 9, 3.3, at),
          ],
          cubes: [
            s.box(
              x - 0.4,
              24.6 - half,
              z - 0.25,
              0.8,
              half,
              0.5,
              ribbon(),
              detail: 2,
              glow: true,
            ),
          ],
          parts: [
            CosmeticPart(
              pivot: [x, 24.6 - half, z],
              waves: [
                wave(MotionAxis.rx, 17, 2.7, at - 0.2),
                wave(MotionAxis.rz, 13, 3.3, at - 0.2),
              ],
              cubes: [
                s.box(
                  x - 0.3,
                  24.6 - long,
                  z - 0.2,
                  0.6,
                  half,
                  0.4,
                  ribbon(),
                  detail: 2,
                  glow: true,
                ),
              ],
            ),
          ],
        );
      }

      return [
        CosmeticPart(
          bone: AvatarBone.root,
          pivot: const [-12.8, 26, -1],
          waves: [
            wave(MotionAxis.py, 1.6, 2.7),
            wave(MotionAxis.rz, 5, 4.4),
            wave(MotionAxis.ry, 18, 7.1),
          ],
          cubes: [
            s.box(
              -13.7,
              25.4,
              -1.9,
              1.8,
              1.8,
              1.8,
              light(c[1]),
              detail: 2,
              glow: true,
            ),
          ],
          parts: [
            arm(-14.6, -2.4, 6, 0),
            arm(-11, -2.4, 7, 0.25),
            arm(-14.6, 0.4, 7.4, 0.5),
            arm(-11, 0.4, 5.6, 0.75),
            arm(-12.8, -1, 8, 0.35),
            CosmeticPart(
              cubes: [
                s.box(
                  -15.6,
                  24.4,
                  -3.8,
                  5.6,
                  2.6,
                  5.6,
                  bell(150),
                  detail: 1.8,
                  glow: true,
                ),
                s.box(
                  -14.8,
                  27,
                  -3,
                  4,
                  1.2,
                  4,
                  bell(170),
                  detail: 1.8,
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
    'bubbles',
    CosmeticSlot.aura,
    names: ['Bubbles', 'Bellen', 'Bulles', 'Burbujas', '泡泡'],
    translucent: true,
    looks: {
      'soap': [0xFF9FE4FF, 0xFFFFFFFF],
      'candy': [0xFFFF9FDC, 0xFFFFF6C8],
      'slime': [0xFF9BEA6A, 0xFFF4FFE0],
    },
    build: (s, c) => [
      for (var group = 0; group < 2; group++)
        CosmeticPart(
          bone: AvatarBone.root,
          spin: [20.0, -14.0][group],
          parts: [
            for (var i = 0; i < 7; i++)
              () {
                final size = 1 + noise(i, group, 31) * 1.3;
                final y = 3 + noise(i, group, 32) * 27;
                final z = 8.5 + noise(i, group, 33) * 4.5;
                return CosmeticPart(
                  pivot: [0, y + size / 2, 0],
                  clear: z - 0.5,
                  turn: [0, i * 51.4 + group * 25, 0],
                  waves: [
                    wave(MotionAxis.py, 1.8, 3.6 + i * 0.4, i * 0.19),
                    wave(MotionAxis.ry, 5, 5 + i * 0.3, i * 0.3),
                  ],
                  cubes: [
                    s.box(
                      -size / 2,
                      y,
                      z,
                      size,
                      size,
                      size,
                      _film(i.isEven ? c[0] : mix(c[0], c[1], 0.4), c[1]),
                      detail: 5 / size,
                      glow: true,
                    ),
                  ],
                );
              }(),
          ],
        ),
    ],
  ),
  Design(
    'music_notes',
    CosmeticSlot.aura,
    names: [
      'Music Notes',
      'Muzieknoten',
      'Notes de musique',
      'Notas musicales',
      '音符',
    ],
    looks: {
      'neon': [0xFFFF5CB8, 0xFF5CE0FF, 0xFFFFE45C],
      'gold': [0xFFF5C24A, 0xFFFFE9A6, 0xFFE09030],
      'ink': [0xFF3A3548, 0xFF7C5AD9, 0xFFB49DF5],
    },
    build: (s, c) {
      const single = [
        '..##...',
        '..###..',
        '..#.##.',
        '..#..#.',
        '..#....',
        '###....',
        '###....',
        '.#.....',
      ];
      const beamed = [
        '..#####',
        '..#####',
        '..#...#',
        '..#...#',
        '..#...#',
        '###.###',
        '###.###',
        '.#...#.',
      ];
      return [
        CosmeticPart(
          bone: AvatarBone.root,
          spin: 26,
          parts: [
            for (var i = 0; i < 9; i++)
              () {
                final y = 4 + (i * 4 % 9) * 2.9;
                final z = 9 + noise(i, 1, 41) * 3;
                return CosmeticPart(
                  pivot: [0, y + 1.6, 0],
                  clear: z - 1.2,
                  turn: [0, i * 40.0, 0],
                  waves: [wave(MotionAxis.py, 1.5, 2.2, i * 0.23)],
                  parts: [
                    CosmeticPart(
                      pivot: [0, y + 1.6, z],
                      waves: [
                        wave(MotionAxis.rz, 16, 1.1, i * 0.31),
                        wave(MotionAxis.ry, 22, 2.9, i * 0.2),
                      ],
                      cubes: [
                        s.box(
                          -1.4,
                          y,
                          z,
                          2.8,
                          3.2,
                          0,
                          (side, x, row, w, h) =>
                              drawing(
                                i % 3 == 0 ? beamed : single,
                                {'#': shade(c[i % 3], 1.14 - row * 0.03)},
                                x,
                                row,
                              ) ??
                              clear,
                          detail: 2.5,
                          glow: true,
                        ),
                      ],
                    ),
                  ],
                );
              }(),
          ],
        ),
      ];
    },
  ),
];
