import 'dart:math' as math;

import 'package:luma/features/plugins/installed/minecraft_launcher/logic/wardrobe/cosmetics.dart';

import 'studio.dart';

const _head = AvatarBone.head;

bool _filled(List<String> rows, int x, int y) =>
    y >= 0 &&
    y < rows.length &&
    x >= 0 &&
    x < rows[y].length &&
    rows[y][x] == '#';

/// Whether [x], [y] is on the outside of the shape in [rows].
bool _onRim(List<String> rows, int x, int y) =>
    !_filled(rows, x - 1, y) ||
    !_filled(rows, x + 1, y) ||
    !_filled(rows, x, y - 1) ||
    !_filled(rows, x, y + 1);

final faces = [
  Design(
    'heart_glasses',
    CosmeticSlot.face,
    names: [
      'Heart Glasses',
      'Hartjesbril',
      'Lunettes cœur',
      'Gafas de corazón',
      '爱心眼镜',
    ],
    translucent: true,
    shift: (-1.5, 2.5),
    looks: {
      // Frame, glass.
      'red': [0xFFE0364C, 0xFFFF7F93],
      'pink': [0xFFFF8FC4, 0xFFFFC9E6],
      'gold': [0xFFE9B949, 0xFFB5662E],
      'violet': [0xFF7B52D6, 0xFF9FE4FF],
    },
    build: (s, c) {
      int pixel(int x, int y) {
        // The left heart, and the same one again on the right.
        const heart = ['##.##', '#oO##', '.#O#.', '..#..'];
        return drawing(
              heart,
              {
                '#': shade(c[0], 1.16 - y * 0.07),
                'o': faded(0xFFFFFFFF, 190),
                'O': faded(c[1], 150),
              },
              x % 5,
              y,
            ) ??
            clear;
      }

      return [
        CosmeticPart(
          bone: _head,
          cubes: s.relief(10, 4, -5, 25, 4.1, 0.7, pixel),
        ),
        ...s.pair(
          CosmeticPart(
            bone: _head,
            cubes: [s.box(4.02, 27, -1, 0.5, 1, 5.6, cloth(c[0]))],
          ),
        ),
      ];
    },
  ),
  Design(
    'bubblegum',
    CosmeticSlot.face,
    names: ['Bubblegum', 'Kauwgombel', 'Bubble-gum', 'Chicle', '泡泡糖'],
    translucent: true,
    shift: (-1.0, 2.0),
    frames: 32,
    frameTime: 0.12,
    looks: {
      'pink': [0xFFFF7DB8, 0xFFFFE3F1],
      'mint': [0xFF5FDDB4, 0xFFE4FFF5],
      'blueberry': [0xFF6C8CFF, 0xFFE2E9FF],
    },
    build: (s, c) {
      const sizes = [1.2, 1.9, 2.6, 3.3, 4.0];

      /// Which of [sizes] shows now, or -1 while the bubble has just burst. It
      /// starts full, so a still picture has the whole bubble.
      int blown() {
        final t = s.moment;
        if (t < 0.32) return 4;
        if (t < 0.42) return -1;
        if (t < 0.56) return 0;
        return ((t - 0.56) / 0.11).floor().clamp(0, 3);
      }

      Paint bubble(int stage) => (side, x, y, w, h) {
        if (blown() != stage) return clear;
        final rim = x == 0 || y == 0 || x == w - 1 || y == h - 1;
        if (stage > 0) {
          if (side == Side.front && (x == 1 || x == 2) && y == 1 ||
              side == Side.front && x == 1 && y == 2 ||
              side == Side.top && y == h - 2 && x == 1) {
            return faded(c[1], 245);
          }
        }
        // It gets thinner as it grows.
        final thin = 235 - stage * 22;
        final tone = side == Side.top
            ? 1.16
            : (side == Side.bottom ? 0.8 : 1.08 - y / h * 0.22);
        return faded(
          shade(c[0], rim ? tone * 0.93 : tone),
          rim ? math.min(255, thin + 45) : thin,
        );
      };
      const burst = [
        '..#....#..',
        '.##.##.##.',
        '..######..',
        '#########.',
        '.#########',
        '..######..',
        '.##.###.#.',
        '.#...#....',
      ];
      return [
        CosmeticPart(
          bone: _head,
          pivot: const [0, 25.4, 4],
          waves: [wave(MotionAxis.rz, 2, 1.92), wave(MotionAxis.rx, 1.5, 1.28)],
          cubes: [
            for (final (i, size) in sizes.indexed)
              s.box(
                -size / 2,
                25.4 - size / 2,
                4.12 + i * 0.03,
                size,
                size,
                size * 0.92,
                bubble(i),
                detail: 2,
              ),
            s.box(-2.5, 23.7, 4.3, 5, 4, 0, (side, x, y, w, h) {
              if (blown() != -1 || !_filled(burst, x, y)) return clear;
              return faded(shade(c[0], _onRim(burst, x, y) ? 0.92 : 1.12), 240);
            }, detail: 2),
          ],
        ),
      ];
    },
  ),
  Design(
    'braided_beard',
    CosmeticSlot.face,
    names: [
      'Braided Beard',
      'Gevlochten baard',
      'Barbe tressée',
      'Barba trenzada',
      '编织胡须',
    ],
    looks: {
      // Hair, rings.
      'ginger': [0xFFC4622B, 0xFFE8B84A],
      'brown': [0xFF694328, 0xFFD0D8E6],
      'snow': [0xFFEDE8EA, 0xFF6FA8E8],
      'black': [0xFF35313C, 0xFFE8B84A],
    },
    build: (s, c) {
      /// Two strands that cross over each other.
      Paint plait(int seed) => (side, x, y, w, h) {
        if (side == Side.top || side == Side.bottom) return shade(c[0], 0.8);
        final fold = (x < w / 2 ? x : w - 1 - x) + y;
        final tone = fold % 3 == 0 ? 0.72 : (fold % 3 == 1 ? 1.12 : 0.98);
        return shade(c[0], tone + (noise(x, y, seed) - 0.5) * 0.08);
      };
      CosmeticPart braid(
        double x,
        double top,
        double long,
        double wide,
        double every,
      ) => CosmeticPart(
        pivot: [x, top, 4.2],
        waves: [
          wave(MotionAxis.rz, 2.5, every),
          wave(MotionAxis.rx, 2, every * 1.3),
        ],
        cubes: [
          s.box(
            x - wide / 2,
            top - long,
            4.2 - wide / 2,
            wide,
            long,
            wide,
            plait(3),
            detail: 2,
          ),
          s.box(
            x - wide / 2 - 0.2,
            top - long - 0.3,
            4 - wide / 2,
            wide + 0.4,
            0.8,
            wide + 0.4,
            metal(c[1]),
            detail: 2,
          ),
          s.box(
            x - wide / 2 + 0.1,
            top - long - 1.4,
            4.3 - wide / 2,
            wide - 0.2,
            1.2,
            wide - 0.2,
            fur(shade(c[0], 1.08)),
            detail: 2,
          ),
        ],
      );
      return [
        CosmeticPart(
          bone: _head,
          cubes: [
            // Along the jaw, up to the ears.
            s.box(-4, 24, 0, 8, 4, 4, (side, x, y, w, h) {
              if (side == Side.back || side == Side.top) return clear;
              if (side == Side.front) {
                const rows = ['#......#', '#......#', '###..###', '########'];
                if (rows[y][x] == '.') return clear;
              }
              if (side == Side.left || side == Side.right) {
                // It runs up towards the ears.
                final back = side == Side.right ? x : w - 1 - x;
                if (y > 1 + back) return clear;
              }
              return fur(c[0], seed: 1)(side, x, y, w, h);
            }, grow: 0.45),
            // The full part below the mouth.
            s.box(-4, 22, 3.1, 8, 2.6, 2.1, fur(c[0], seed: 4), detail: 2),
            s.box(
              -3,
              20.9,
              3.25,
              6,
              1.7,
              1.75,
              fur(shade(c[0], 0.94), seed: 6),
              detail: 2,
            ),
          ],
          parts: [
            // The moustache hangs over it.
            ...s.pair(
              CosmeticPart(
                pivot: const [0, 26.4, 4.6],
                turn: const [0, 0, -14],
                cubes: [
                  s.box(
                    0.05,
                    25.7,
                    4.35,
                    3.3,
                    1.1,
                    1.15,
                    fur(shade(c[0], 1.14), seed: 8),
                    detail: 2,
                  ),
                  s.box(
                    3.1,
                    25.3,
                    4.4,
                    0.9,
                    1.1,
                    1,
                    fur(shade(c[0], 1.06), seed: 9),
                    detail: 2,
                  ),
                ],
              ),
            ),
            braid(0, 21.2, 4.2, 1.7, 3.4),
            ...s.pair(braid(2.5, 22.6, 3, 1.2, 2.8)),
          ],
        ),
      ];
    },
  ),
  Design(
    'masquerade_mask',
    CosmeticSlot.face,
    names: [
      'Masquerade Mask',
      'Balmasker',
      'Masque de bal',
      'Máscara de baile',
      '假面舞会面具',
    ],
    shift: (-1.5, 2.0),
    looks: {
      // Velvet, trim, feathers, stone.
      'violet': [0xFF5B2A8C, 0xFFF0C45A, 0xFFB68CFF, 0xFF6FF0E0],
      'crimson': [0xFF9E1F35, 0xFFF0C45A, 0xFF2D2630, 0xFFFFD36A],
      'midnight': [0xFF232845, 0xFFD5DDEC, 0xFF4F7FE0, 0xFF8FD0FF],
      'ivory': [0xFFF2EADD, 0xFFD9A441, 0xFFFFFFFF, 0xFFFF6F9C],
    },
    build: (s, c) {
      const rows = ['gg..vv..gg', 'gvvvvvvvvg', 'gv__vv__vg', '.ggg..ggg.'];
      const plume = ['.f.', 'fqf', 'Fqf', 'fqF', 'Fqf', '.q.'];
      return [
        CosmeticPart(
          bone: _head,
          cubes: [
            ...s.relief(
              10,
              4,
              -5,
              26,
              4.1,
              0.7,
              letters(rows, {'g': c[1], 'v': c[0]}),
            ),
            s.box(-1, 28, 4.5, 2, 1.2, 0.7, light(c[3]), glow: true),
            // The ribbon it is tied with.
            s.box(
              -4.3,
              27.3,
              -4.3,
              8.6,
              0.8,
              8.7,
              only(const {Side.left, Side.right, Side.back}, cloth(c[1])),
              detail: 2,
            ),
          ],
          parts: [
            for (final (i, (turn, long, tint)) in const [
              (-34.0, 4.6, 0.8),
              (-14.0, 6.0, 1.0),
              (6.0, 5.0, 1.15),
            ].indexed)
              CosmeticPart(
                pivot: const [3.6, 29, 4.6],
                turn: [5, 0, turn],
                waves: [wave(MotionAxis.rz, 2, 2.6, i * 0.2)],
                cubes: s.relief(
                  3,
                  6,
                  2.1,
                  28.6 + long - 6,
                  4.6 - i * 0.22,
                  0.5,
                  letters(plume, {
                    'f': shade(c[2], tint),
                    'F': shade(c[2], tint * 0.82),
                    'q': c[1],
                  }),
                ),
              ),
            CosmeticPart(
              cubes: [
                s.box(2.9, 28.4, 4.45, 1.4, 1.4, 0.65, metal(c[1]), detail: 2),
                s.box(
                  3.25,
                  28.75,
                  4.7,
                  0.7,
                  0.7,
                  0.6,
                  light(c[3]),
                  detail: 3,
                  glow: true,
                ),
              ],
            ),
            // Two bows and their ends at the back.
            ...s.pair(
              CosmeticPart(
                pivot: const [0, 27.7, -4.5],
                turn: const [0, 0, -18],
                waves: [wave(MotionAxis.rx, 3, 3)],
                cubes: [
                  s.box(0.3, 27.1, -4.9, 1.8, 1.2, 0.5, cloth(c[1]), detail: 2),
                  s.box(
                    0.2,
                    24.4,
                    -4.75,
                    0.8,
                    2.9,
                    0.2,
                    cloth(c[1]),
                    detail: 2,
                  ),
                ],
              ),
            ),
          ],
        ),
      ];
    },
  ),
  Design(
    'oni_mask',
    CosmeticSlot.face,
    names: ['Oni Mask', 'Onimasker', "Masque d'oni", 'Máscara de oni', '鬼面具'],
    looks: {
      // Lacquer, trim, tusks, cord.
      'red': [0xFFC22F2F, 0xFFE8B84A, 0xFFF7EEDC, 0xFF2B2430],
      'indigo': [0xFF343A78, 0xFFC9D2E0, 0xFFF7EEDC, 0xFF8E2B3C],
      'jade': [0xFF2F8A68, 0xFFE8B84A, 0xFFF7EEDC, 0xFF4A2A22],
      'charcoal': [0xFF37323D, 0xFFD8473C, 0xFFE9DCC2, 0xFFD8473C],
    },
    build: (s, c) {
      const grin = ['o......o', '.tktktt.', '.ttktkt.', 'o.oooo.o'];
      Paint lacquer(double tone, {int seed = 0}) => (side, x, y, w, h) {
        final lit = side == Side.top
            ? 1.18
            : (side == Side.bottom ? 0.62 : 1.06 - y / h * 0.22);
        final shine = side == Side.front && y == 0 && x < w / 2 ? 0.18 : 0.0;
        return shade(
          c[0],
          tone * lit + shine + (noise(x, y, seed) - 0.5) * 0.05,
        );
      };
      return [
        CosmeticPart(
          bone: _head,
          cubes: [
            s.box(-4, 23, 0, 8, 4, 4, (side, x, y, w, h) {
              if (side == Side.back || side == Side.top) return clear;
              if (side == Side.front) {
                final mark = drawing(
                  grin,
                  {'o': shade(c[1], 1.05), 't': c[2], 'k': 0xFF1B1118},
                  x,
                  y,
                );
                if (mark != null) return mark;
              }
              if (side == Side.left || side == Side.right) {
                // It narrows towards the ears, with a line along its edge.
                final back = side == Side.right ? x : w - 1 - x;
                final lowest = 1 + back;
                if (y > lowest) return clear;
                if (back == 0 || y == lowest || y == 0) return c[1];
              }
              return lacquer(1)(side, x, y, w, h);
            }, grow: 0.55),
            // A broad nose with its nostrils, and a chin.
            s.box(-1.1, 26, 4.5, 2.2, 1.5, 1.2, (side, x, y, w, h) {
              if (side == Side.front && y == h - 1 && (x == 0 || x == w - 1)) {
                return 0xFF1B1118;
              }
              return lacquer(1.1, seed: 2)(side, x, y, w, h);
            }, detail: 2),
            s.box(-0.65, 27.4, 4.4, 1.3, 0.9, 0.7, lacquer(1.04), detail: 2),
            s.box(-1.5, 23.1, 4.3, 3, 1.2, 0.9, lacquer(0.94), detail: 2),
            // The cord round the head.
            s.box(
              -4.3,
              26,
              -4.35,
              8.6,
              0.8,
              6,
              only(const {Side.left, Side.right, Side.back}, cloth(c[3])),
              detail: 2,
            ),
          ],
          parts: [
            ...s.pair(
              CosmeticPart(
                cubes: [
                  // A round cheek and the tusk in front of it.
                  s.box(
                    2,
                    26,
                    4.4,
                    2.2,
                    1.4,
                    0.85,
                    lacquer(1.12, seed: 4),
                    detail: 2,
                  ),
                  s.box(
                    2.45,
                    24.4,
                    4.5,
                    1,
                    1.3,
                    1.1,
                    cloth(c[2], grain: 0.02),
                    detail: 2,
                  ),
                ],
                parts: [
                  CosmeticPart(
                    pivot: const [2.95, 25.5, 5.1],
                    turn: const [8, 0, -10],
                    cubes: [
                      s.box(
                        2.6,
                        25.4,
                        4.75,
                        0.75,
                        1.5,
                        0.75,
                        cloth(shade(c[2], 1.05), grain: 0.02),
                        detail: 2,
                      ),
                      s.box(
                        2.8,
                        26.8,
                        4.95,
                        0.4,
                        0.9,
                        0.4,
                        cloth(shade(c[2], 1.15), grain: 0.02),
                        detail: 2,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            // The knot at the back, with two loose ends.
            CosmeticPart(
              cubes: [
                s.box(-0.7, 25.7, -4.9, 1.4, 1.3, 0.7, cloth(c[3]), detail: 2),
              ],
            ),
            ...s.pair(
              CosmeticPart(
                pivot: const [0.3, 26, -4.7],
                turn: const [0, 0, 14],
                waves: [wave(MotionAxis.rx, 3, 3.1)],
                cubes: [
                  s.box(0, 22.8, -4.8, 0.6, 3.1, 0.3, cloth(c[3]), detail: 2),
                ],
              ),
            ),
          ],
        ),
      ];
    },
  ),
];
