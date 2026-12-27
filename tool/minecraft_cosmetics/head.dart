import 'dart:math' as math;

import 'package:luma/features/plugins/installed/minecraft_launcher/logic/wardrobe/cosmetics.dart';

import 'studio.dart';

const _head = AvatarBone.head;
const _white = 0xFFF4F1F6;

final headDesigns = [
  Design(
    'top_hat',
    CosmeticSlot.hat,
    names: ['Top Hat', 'Hoge hoed', 'Haut-de-forme', 'Sombrero de copa', '高礼帽'],
    looks: {
      'black': [0xFF2B2933, 0xFFB3344A],
      'white': [0xFFE9E4EC, 0xFFD6A441],
      'plum': [0xFF5B2A52, 0xFFE3C15A],
    },
    build: (s, c) => [
      CosmeticPart(
        bone: _head,
        pivot: const [0, 31, 0],
        turn: const [-3, 0, -5],
        cubes: [
          s.box(-6.7, 30.4, -6.7, 13.4, 1, 13.4, cloth(c[0], grain: 0.04)),
          s.box(
            -4.7,
            31.4,
            -4.7,
            9.4,
            7.6,
            9.4, //
            layered(
              cloth(c[0], grain: 0.04),
              (side, x, y, w, h) =>
                  around.contains(side) && y >= h - 3 && y < h - 1
                  ? shade(c[1], y == h - 3 ? 1.08 : 0.92)
                  : null,
            ),
          ),
        ],
      ),
    ],
  ),
  Design(
    'cap',
    CosmeticSlot.hat,
    names: ['Moon Cap', 'Maanpet', 'Casquette lune', 'Gorra luna', '月亮帽'],
    looks: {
      'violet': [0xFF7C5AD9, 0xFFEDE6FF],
      'black': [0xFF2E2C36, 0xFFB49DF5],
      'red': [0xFFC4404C, 0xFFFFF3E6],
      'green': [0xFF3F8F5F, 0xFFF0F7E8],
    },
    build: (s, c) => [
      CosmeticPart(
        bone: _head,
        cubes: [
          s.box(
            -4.7,
            29.3,
            -4.7,
            9.4,
            4,
            9.4, //
            layered(cloth(c[0]), (side, x, y, w, h) {
              if (side == Side.front) {
                final moon = drawing(
                  const ['.##.', '##..', '##.#', '.##.'],
                  {'#': c[1]},
                  x - 5,
                  y,
                );
                if (moon != null) return moon;
              }
              return side == Side.top && (x == w ~/ 2 || y == h ~/ 2)
                  ? shade(c[0], 0.86)
                  : null;
            }),
            detail: 1.35,
          ),
          s.box(-0.8, 33.3, -0.8, 1.6, 0.6, 1.6, cloth(shade(c[0], 0.8))),
        ],
        parts: [
          CosmeticPart(
            pivot: const [0, 29.8, 4.5],
            turn: const [10, 0, 0],
            cubes: [
              s.box(
                -4.3,
                29.4,
                4.5,
                8.6,
                0.8,
                4.8, //
                layered(
                  cloth(shade(c[0], 0.94)),
                  (side, x, y, w, h) =>
                      side == Side.top && y == h - 1 ? shade(c[0], 1.2) : null,
                ),
              ),
            ],
          ),
        ],
      ),
    ],
  ),
  Design(
    'wizard_hat',
    CosmeticSlot.hat,
    names: [
      'Wizard Hat',
      'Tovenaarshoed',
      'Chapeau de sorcier',
      'Sombrero de mago',
      '巫师帽',
    ],
    looks: {
      'midnight': [0xFF33407F, 0xFFF2D266],
      'violet': [0xFF6A3FA0, 0xFFF3C6F0],
      'forest': [0xFF2F6B4C, 0xFFE8D27A],
    },
    build: (s, c) {
      final stars = layered(cloth(c[0]), (side, x, y, w, h) {
        final here = noise(x, y, side.index * 7 + w);
        return around.contains(side) && here > 0.93 ? c[1] : null;
      });
      return [
        CosmeticPart(
          bone: _head,
          cubes: [
            s.box(-7.6, 30.2, -7.6, 15.2, 1, 15.2, cloth(shade(c[0], 0.92))),
            s.box(
              -4.8,
              31.2,
              -4.8,
              9.6,
              3.2,
              9.6, //
              layered(stars, (side, x, y, w, h) {
                if (!around.contains(side) || y < h - 2) return null;
                final buckle =
                    side == Side.front && (x - (w - 1) / 2).abs() < 2;
                return buckle ? c[1] : shade(c[0], y == h - 2 ? 0.6 : 0.5);
              }),
            ),
          ],
          parts: [
            CosmeticPart(
              pivot: const [0, 34.2, 0],
              turn: const [-7, 0, 4],
              cubes: [s.box(-3.6, 34, -3.6, 7.2, 3.3, 7.2, stars)],
              parts: [
                CosmeticPart(
                  pivot: const [0, 37.2, 0],
                  turn: const [-12, 0, 9],
                  cubes: [s.box(-2.5, 37, -2.5, 5, 3.3, 5, stars)],
                  parts: [
                    CosmeticPart(
                      pivot: const [0, 40.2, 0],
                      turn: const [-22, 0, 16],
                      waves: [wave(MotionAxis.rz, 3, 3.4)],
                      cubes: [s.box(-1.4, 40, -1.4, 2.8, 3.4, 2.8, stars)],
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
    'crown',
    CosmeticSlot.hat,
    names: ['Crown', 'Kroon', 'Couronne', 'Corona', '王冠'],
    looks: {
      'gold': [0xFFF0B93A, 0xFFE2415E],
      'silver': [0xFFC9D2E0, 0xFF4AA8F0],
      'rose': [0xFFE8A08E, 0xFF8E5BE8],
    },
    build: (s, c) {
      // Three points on every side, the middle one highest.
      int? points(Side side, int x, int y, int w, int h) {
        if (!around.contains(side)) return clear;
        final across = (x + 0.5) / w * 3;
        final from = (across - across.floor() - 0.5).abs() * 2;
        final tall = across.floor() == 1 ? 0.0 : 1.5;
        return y < tall + from * 6 ? clear : null;
      }

      return [
        CosmeticPart(
          bone: _head,
          turn: const [-4, 0, 3],
          pivot: const [0, 31, 0],
          cubes: [
            s.box(
              -5,
              30.6,
              -5,
              10,
              5.2,
              10, //
              layered(
                metal(c[0]),
                (side, x, y, w, h) =>
                    points(side, x, y, w, h) ??
                    (y == h - 2 && x.isOdd ? shade(c[0], 0.7) : null),
              ),
              detail: 2,
            ),
            s.box(-0.9, 31.8, 4.7, 1.8, 1.8, 0.8, light(c[1]), glow: true),
            for (final x in const [-3.9, 2.5])
              s.box(
                x,
                31.6,
                4.8,
                1.4,
                1.2,
                0.6, //
                light(shade(c[1], 0.85)),
                glow: true,
              ),
          ],
        ),
      ];
    },
  ),
  Design(
    'beanie',
    CosmeticSlot.hat,
    names: ['Beanie', 'Muts', 'Bonnet', 'Gorro de lana', '毛线帽'],
    looks: {
      'teal': [0xFF2F8F8C, 0xFFF3EDE2],
      'mustard': [0xFFD9A13B, 0xFF6B4226],
      'red': [0xFFB83A48, 0xFFF3EDE2],
      'grey': [0xFF6E7080, 0xFFC4C6D2],
    },
    build: (s, c) => [
      CosmeticPart(
        bone: _head,
        cubes: [
          s.box(-4.7, 29.4, -4.7, 9.4, 4.4, 9.4, knit(c[0]), detail: 1.3),
          s.box(
            -5.05,
            28.5,
            -5.05,
            10.1,
            2.3,
            10.1, //
            knit(shade(c[0], 0.86), seed: 4),
            detail: 1.3,
          ),
          s.box(-1.7, 33.5, -1.7, 3.4, 3.1, 3.4, fur(c[1]), detail: 1.6),
        ],
      ),
    ],
  ),
  Design(
    'santa_hat',
    CosmeticSlot.hat,
    names: [
      'Winter Hat',
      'Kerstmuts',
      'Bonnet de Noël',
      'Gorro navideño',
      '圣诞帽',
    ],
    looks: {
      'red': [0xFFC22F3C, _white],
      'green': [0xFF2F7F4E, _white],
      'blue': [0xFF3E6FC4, _white],
    },
    build: (s, c) => [
      CosmeticPart(
        bone: _head,
        cubes: [
          s.box(-5.1, 28.8, -5.1, 10.2, 2.3, 10.2, fur(c[1])),
          s.box(-4.7, 31, -4.7, 9.4, 2.7, 9.4, cloth(c[0])),
        ],
        parts: [
          CosmeticPart(
            pivot: const [0, 33.4, 0],
            turn: const [-4, 0, -14],
            cubes: [s.box(-3.7, 33.2, -3.7, 7.4, 2.7, 7.4, cloth(c[0]))],
            parts: [
              CosmeticPart(
                pivot: const [0, 35.6, 0],
                turn: const [0, 0, -34],
                cubes: [s.box(-2.5, 35.4, -2.5, 5, 3, 5, cloth(c[0]))],
                parts: [
                  CosmeticPart(
                    pivot: const [0, 38.2, 0],
                    turn: const [0, 0, -56],
                    waves: [wave(MotionAxis.rz, 5, 2.4)],
                    cubes: [
                      s.box(-1.6, 38, -1.6, 3.2, 3.6, 3.2, cloth(c[0])),
                      s.box(-1.9, 41.4, -1.9, 3.8, 3.5, 3.8, fur(c[1])),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  ),
  Design(
    'cat_ears',
    CosmeticSlot.hat,
    names: [
      'Cat Ears',
      'Kattenoren',
      'Oreilles de chat',
      'Orejas de gato',
      '猫耳',
    ],
    looks: {
      'black': [0xFF35323E, 0xFFE58FA8],
      'white': [0xFFF1EDF2, 0xFFF2AFC0],
      'orange': [0xFFE08A3C, 0xFFF7D9BE],
      'grey': [0xFF8A8C9B, 0xFFEBB3C2],
    },
    build: (s, c) {
      Paint ear(double from) => layered(
        fur(c[0]),
        (side, x, y, w, h) =>
            side == Side.front && x >= from && x < w - from && y > 0
            ? shade(c[1], 0.95)
            : null,
      );
      return s.pair(
        CosmeticPart(
          bone: _head,
          pivot: const [2.9, 32.3, 0.2],
          turn: const [-6, 12, -12],
          waves: [wave(MotionAxis.rz, 3.5, 2.8), wave(MotionAxis.ry, 4, 4.1)],
          cubes: [
            s.box(0.9, 32, -0.5, 4, 1.5, 1.5, ear(1), detail: 2),
            s.box(1.4, 33.5, -0.5, 3, 1.4, 1.4, ear(1), detail: 2),
            s.box(2, 34.9, -0.5, 1.9, 1.3, 1.3, ear(1), detail: 2),
            s.box(2.5, 36.2, -0.5, 0.9, 0.9, 1.2, fur(c[0]), detail: 2),
          ],
        ),
      );
    },
  ),
  Design(
    'headphones',
    CosmeticSlot.hat,
    names: [
      'Headphones',
      'Koptelefoon',
      'Casque audio',
      'Auriculares',
      '头戴式耳机',
    ],
    looks: {
      'violet': [0xFF3A3547, 0xFFB49DF5],
      'white': [0xFFE8E6EE, 0xFF56C8F5],
      'black': [0xFF26252C, 0xFF6BE58A],
      'red': [0xFFB23A46, 0xFFFFC857],
    },
    build: (s, c) => [
      CosmeticPart(
        bone: _head,
        cubes: [
          s.box(-5.3, 32.6, -1.1, 10.6, 1.2, 2.2, metal(c[0]), detail: 1.5),
          s.box(
            -3.4,
            32.2,
            -0.9,
            6.8,
            0.6,
            1.8, //
            cloth(shade(c[0], 0.7)),
            detail: 1.5,
          ),
        ],
      ),
      ...s.pair(
        CosmeticPart(
          bone: _head,
          cubes: [
            s.box(4.6, 28.8, -0.9, 0.9, 4, 1.8, metal(c[0]), detail: 1.5),
            s.box(
              4.5,
              25.4,
              -2.3,
              0.9,
              4.6,
              4.6, //
              cloth(shade(c[0], 0.6)),
              detail: 1.5,
            ),
            s.box(5.4, 25.8, -1.9, 1.1, 3.8, 3.8, metal(c[0]), detail: 1.5),
            s.box(
              6.5,
              26.5,
              -1.2,
              0.3,
              2.4,
              2.4, //
              light(c[1]),
              detail: 2,
              glow: true,
            ),
          ],
        ),
      ),
    ],
  ),
  Design(
    'halo',
    CosmeticSlot.hat,
    names: ['Halo', 'Aureool', 'Auréole', 'Halo', '光环'],
    looks: {
      'gold': [0xFFFFD95E],
      'ice': [0xFF9FE3FF],
      'rose': [0xFFFF9EC8],
    },
    build: (s, c) => [
      CosmeticPart(
        bone: _head,
        pivot: const [0, 36.4, 0],
        turn: const [-9, 0, 4],
        waves: [wave(MotionAxis.py, 0.5, 3.2)],
        parts: [
          for (var i = 0; i < 8; i++)
            CosmeticPart(
              pivot: const [0, 36.4, 0],
              turn: [0, i * 45.0, 0],
              cubes: [
                s.box(
                  -2.2,
                  i.isEven ? 35.9 : 35.93,
                  4.3,
                  4.4,
                  i.isEven ? 1 : 0.94,
                  1, //
                  light(c[0], edge: 0),
                  glow: true,
                ),
              ],
            ),
        ],
      ),
    ],
  ),
  Design(
    'horns',
    CosmeticSlot.hat,
    names: ['Horns', 'Hoorns', 'Cornes', 'Cuernos', '犄角'],
    looks: {
      'bone': [0xFFE5D8BC, 0xFF8A6B4A],
      'crimson': [0xFFB52F3A, 0xFF4C1420],
      'obsidian': [0xFF3E3454, 0xFFA66BF0],
    },
    build: (s, c) {
      Paint horn(double from, double to) => (side, x, y, w, h) {
        final up = h <= 1 ? from : to + (from - to) * y / (h - 1);
        final ring = y.isOdd ? 0.9 : 1.04;
        return shade(mix(c[1], c[0], up), ring * (side == Side.left ? 0.9 : 1));
      };
      return s.pair(
        CosmeticPart(
          bone: _head,
          pivot: const [4, 30.8, 0.6],
          turn: const [-12, 0, -56],
          cubes: [
            s.box(2.8, 30.2, -0.7, 2.5, 3.2, 2.5, horn(0, 0.35), detail: 1.5),
          ],
          parts: [
            CosmeticPart(
              pivot: const [4.05, 33.2, 0.5],
              turn: const [0, 0, 36],
              cubes: [
                s.box(
                  3.1,
                  33,
                  -0.4,
                  1.9,
                  3.2,
                  1.9, //
                  horn(0.35, 0.7),
                  detail: 1.5,
                ),
              ],
              parts: [
                CosmeticPart(
                  pivot: const [4.05, 36, 0.5],
                  turn: const [-8, 0, 30],
                  cubes: [
                    s.box(
                      3.45,
                      35.8,
                      0,
                      1.2,
                      2.8,
                      1.2, //
                      horn(0.7, 1),
                      detail: 1.5,
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      );
    },
  ),
  Design(
    'flower_crown',
    CosmeticSlot.hat,
    names: [
      'Flower Crown',
      'Bloemenkrans',
      'Couronne de fleurs',
      'Corona de flores',
      '花冠',
    ],
    looks: {
      'spring': [0xFFF59AB5, 0xFFFFE08A, 0xFFF7F2F7],
      'sunset': [0xFFF08A4B, 0xFFE5484D, 0xFFFFD166],
      'lavender': [0xFFA98BEA, 0xFFD9C9FF, 0xFF7FB2F0],
    },
    build: (s, c) {
      Paint flower(int petals) => (side, x, y, w, h) {
        final dx = (x - (w - 1) / 2).abs(), dy = (y - (h - 1) / 2).abs();
        if (side == Side.top || side == Side.bottom) {
          return dx > 1.4 ? clear : shade(petals, 0.8);
        }
        if (side == Side.left || side == Side.right) {
          return dy > 1.4 ? clear : shade(petals, 0.8);
        }
        if (dx > 1.4 && dy > 1.4) return clear;
        if (side != Side.front) return shade(petals, 0.8);
        if (dx < 1 && dy < 1) return 0xFFFFD75E;
        return shade(petals, dx + dy > 2 ? 0.94 : 1.1);
      };
      return [
        CosmeticPart(
          bone: _head,
          cubes: [
            s.box(
              -4.9,
              30.6,
              -4.9,
              9.8,
              1.5,
              9.8, //
              (side, x, y, w, h) =>
                  around.contains(side) && noise(x, y, side.index) > 0.18
                  ? shade(0xFF4F9A55, 0.75 + noise(x, y, 9) * 0.5)
                  : clear,
              detail: 2,
            ),
          ],
          parts: [
            for (var i = 0; i < 12; i++)
              CosmeticPart(
                pivot: const [0, 31.4, 0],
                turn: [0, i * 30.0, 0],
                cubes: [
                  s.box(
                    -1.3 + (i.isOdd ? 0.3 : -0.3),
                    30.2 + (i % 3) * 0.35,
                    i % 3 == 0 ? 4.9 : 5.3,
                    2.5,
                    2.5,
                    0.6,
                    flower(c[i % 3]),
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
    'cowboy_hat',
    CosmeticSlot.hat,
    names: [
      'Cowboy Hat',
      'Cowboyhoed',
      'Chapeau de cowboy',
      'Sombrero vaquero',
      '牛仔帽',
    ],
    looks: {
      'brown': [0xFF7D4E2D, 0xFF3E2616, 0xFFE8BE5A],
      'black': [0xFF2B2832, 0xFF5A2430, 0xFFD2D8E4],
      'sand': [0xFFC8A574, 0xFF6B4226, 0xFFE8BE5A],
    },
    build: (s, c) {
      final felt = cloth(c[0], grain: 0.06);
      return [
        CosmeticPart(
          bone: _head,
          pivot: const [0, 31, 0],
          turn: const [-4, 0, 0],
          cubes: [
            // Main wide brim extending front and back.
            s.box(
              -5.8,
              30.2,
              -7.5,
              11.6,
              0.9,
              15.0,
              layered(
                cloth(shade(c[0], 0.94), grain: 0.05),
                (side, x, y, w, h) =>
                    side == Side.top &&
                        (x == 0 || x == w - 1 || y == 0 || y == h - 1)
                    ? shade(c[0], 1.12)
                    : null,
              ),
            ),
            // Lower crown with braided hatband and front buckle.
            s.box(
              -4.7,
              31.0,
              -4.7,
              9.4,
              3.4,
              9.4,
              layered(felt, (side, x, y, w, h) {
                if (!around.contains(side) || y < h - 2) return null;
                if (side == Side.front && (x - (w - 1) / 2).abs() < 1.8) {
                  return shade(c[2], y == h - 2 ? 1.18 : 0.92);
                }
                return shade(c[1], (x + y).isEven ? 1.06 : 0.84);
              }),
              detail: 1.5,
            ),
            // Recessed center crease of the crown.
            s.box(
              -1.1,
              34.0,
              -4.1,
              2.2,
              1.0,
              8.2,
              cloth(shade(c[0], 0.86), grain: 0.05),
            ),
          ],
          parts: [
            // Raised side domes forming the classic cowboy crown crease.
            ...s.pair(
              CosmeticPart(
                cubes: [
                  s.box(0.8, 34.1, -4.3, 3.6, 1.8, 8.6, felt),
                  s.box(1.1, 35.6, -3.7, 2.8, 0.7, 7.4, cloth(shade(c[0], 1.06))),
                ],
              ),
            ),
            // Curled-up side brims.
            ...s.pair(
              CosmeticPart(
                pivot: const [5.5, 30.6, 0],
                turn: const [0, 0, 32],
                cubes: [
                  s.box(
                    5.4,
                    30.2,
                    -6.6,
                    2.8,
                    0.9,
                    13.2,
                    cloth(shade(c[0], 0.96), grain: 0.05),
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
    'pirate_hat',
    CosmeticSlot.hat,
    names: [
      "Captain's Hat",
      'Kapiteinshoed',
      'Chapeau de capitaine',
      'Sombrero de capitán',
      '船长帽',
    ],
    looks: {
      'black': [0xFF282530, 0xFFE8B946, 0xFFD93B4E],
      'navy': [0xFF253864, 0xFFE8B946, 0xFFF4F1F6],
      'crimson': [0xFF7D2232, 0xFFE8B946, 0xFFFFD875],
    },
    build: (s, c) {
      final felt = cloth(c[0], grain: 0.05);
      Paint crest(bool emblem) => (side, x, y, w, h) {
        if (side == Side.top || side == Side.bottom) return clear;
        if (side == Side.left || side == Side.right) {
          return y < h - 3 ? clear : shade(c[1], 1.0);
        }
        final nx = (x + 0.5 - w / 2) / (w / 2);
        final arch = (1 - nx * nx * 0.78) * h;
        final fromBottom = h - 1 - y;
        if (fromBottom > arch) return clear;
        if (fromBottom >= arch - 1.5 || x == 0 || x == w - 1) {
          return shade(c[1], y.isEven ? 1.15 : 0.9);
        }
        if (emblem && side == Side.front) {
          final cx = (x - (w - 1) / 2).abs();
          final cy = (y - h * 0.56).abs();
          if ((cx < 1.2 && cy < 2.6) ||
              (cy < 1.2 && cx < 2.6) ||
              (cx + cy < 2.4)) {
            return shade(c[1], cx + cy < 1.2 ? 1.25 : 1.0);
          }
        }
        return felt(side, x, y, w, h);
      };
      return [
        CosmeticPart(
          bone: _head,
          pivot: const [0, 31, 0],
          turn: const [-3, 0, -2],
          cubes: [
            s.box(-4.7, 30.2, -4.7, 9.4, 4.0, 9.4, felt),
            s.box(-6.8, 30.0, -5.6, 13.6, 0.9, 11.2, cloth(shade(c[0], 0.88))),
          ],
          parts: [
            // Tall arched front crest with golden trim and star emblem.
            CosmeticPart(
              pivot: const [0, 30.8, 4.9],
              turn: const [10, 0, 0],
              cubes: [
                s.box(-7.0, 30.6, 4.4, 14.0, 5.2, 1.2, crest(true), detail: 2),
              ],
            ),
            // Swept back flap.
            CosmeticPart(
              pivot: const [0, 30.8, -4.9],
              turn: const [-10, 0, 0],
              cubes: [
                s.box(
                  -6.6,
                  30.6,
                  -5.6,
                  13.2,
                  3.8,
                  1.1,
                  crest(false),
                  detail: 2,
                ),
              ],
            ),
            // Upturned side brims.
            ...s.pair(
              CosmeticPart(
                pivot: const [6.2, 30.8, 0],
                turn: const [0, 0, -14],
                cubes: [
                  s.box(
                    5.7,
                    30.6,
                    -4.6,
                    1.1,
                    2.7,
                    9.2,
                    layered(
                      felt,
                      (side, x, y, w, h) => y == 0 || side == Side.top
                          ? shade(c[1], 1.1)
                          : null,
                    ),
                  ),
                ],
              ),
            ),
            // Plume feather waving on the side.
            CosmeticPart(
              pivot: const [5.8, 32.8, 0.6],
              turn: const [-16, 8, -22],
              waves: [wave(MotionAxis.rz, 5, 2.5), wave(MotionAxis.rx, 3, 3.3)],
              cubes: [
                s.box(5.3, 32.6, 0.1, 1.3, 3.4, 1.2, fur(c[2]), detail: 2),
              ],
              parts: [
                CosmeticPart(
                  pivot: const [5.9, 35.8, 0.7],
                  turn: const [-28, 0, -18],
                  waves: [wave(MotionAxis.rz, 6, 2.5, 0.2)],
                  cubes: [
                    s.box(
                      5.1,
                      35.6,
                      0.1,
                      1.7,
                      3.4,
                      1.1,
                      fur(shade(c[2], 1.1)),
                      detail: 2,
                    ),
                  ],
                  parts: [
                    CosmeticPart(
                      pivot: const [5.9, 38.8, 0.6],
                      turn: const [-34, 0, -16],
                      cubes: [
                        s.box(
                          5.3,
                          38.6,
                          0.2,
                          1.2,
                          2.4,
                          0.8,
                          fur(shade(c[2], 1.2)),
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
    'astro_helmet',
    CosmeticSlot.hat,
    names: [
      'Space Helmet',
      'Ruimtehelm',
      'Casque spatial',
      'Casco espacial',
      '宇航头盔',
    ],
    translucent: true,
    looks: {
      'white': [0xFFEEEBF2, 0xFF424757, 0xFF56D8FF],
      'orange': [0xFFE66B2B, 0xFF3A3540, 0xFFFFE066],
      'midnight': [0xFF282B42, 0xFF7C5AD9, 0xFFB49DF5],
    },
    build: (s, c) => [
      CosmeticPart(
        bone: _head,
        cubes: [
          // Metallic collar ring around the base of the helmet.
          s.box(
            -5.3,
            23.6,
            -5.3,
            10.6,
            1.2,
            10.6,
            layered(
              metal(c[1]),
              (side, x, y, w, h) =>
                  side == Side.front && (x == 3 || x == w - 4)
                  ? shade(c[2], 1.15)
                  : null,
            ),
            detail: 1.5,
          ),
          // Outer helmet shell with large curved glass visor across the front.
          s.box(
            -5.4,
            24.6,
            -5.4,
            10.8,
            9.8,
            10.8,
            (side, x, y, w, h) {
              if (side == Side.bottom) return clear;
              if (side == Side.front) {
                final border = x < 2 || x >= w - 2 || y < 2 || y >= h - 2;
                if (border) return cloth(c[0], grain: 0.03)(side, x, y, w, h);
                final rim = x == 2 || x == w - 3 || y == 2 || y == h - 3;
                if (rim) return metal(c[1])(side, x, y, w, h);
                final glint =
                    (x - y == 4 || x - y == 5) && y > 3 && y < h - 6;
                return glint
                    ? faded(0xFFFFFFFF, 195)
                    : faded(c[2], 62);
              }
              if (side == Side.left || side == Side.right) {
                final frontEdge = side == Side.left ? x < 4 : x >= w - 4;
                if (frontEdge && y > 2 && y < h - 3) {
                  return faded(c[2], 62);
                }
                if (y == 3 || y == h - 4) return shade(c[1], 0.95);
              }
              if (side == Side.top) {
                final stripe = (x - (w - 1) / 2).abs() < 2;
                if (stripe) return shade(c[1], 1.05);
              }
              return cloth(c[0], grain: 0.03)(side, x, y, w, h);
            },
            detail: 2,
          ),
          // Top dome cap for a rounder silhouette.
          s.box(
            -4.5,
            34.35,
            -4.5,
            9.0,
            0.85,
            9.0,
            cloth(shade(c[0], 1.04), grain: 0.03),
          ),
        ],
        parts: [
          ...s.pair(
            CosmeticPart(
              cubes: [
                s.box(5.35, 27.0, -1.6, 1.15, 3.2, 3.2, metal(c[1]), detail: 1.5),
                s.box(
                  6.45,
                  27.9,
                  -0.7,
                  0.35,
                  1.4,
                  1.4,
                  light(c[2]),
                  detail: 2,
                  glow: true,
                ),
              ],
            ),
          ),
          // Comms antenna on the right pod.
          CosmeticPart(
            pivot: const [-5.9, 30.2, -0.4],
            waves: [wave(MotionAxis.rz, 4, 2.6)],
            cubes: [
              s.box(-6.15, 30.0, -0.65, 0.5, 4.8, 0.5, metal(c[1]), detail: 2),
              s.box(
                -6.4,
                34.7,
                -0.9,
                1.0,
                1.0,
                1.0,
                light(c[2]),
                detail: 2,
                glow: true,
              ),
            ],
          ),
        ],
      ),
    ],
  ),
  Design(
    'round_glasses',
    CosmeticSlot.face,
    names: [
      'Round Glasses',
      'Ronde bril',
      'Lunettes rondes',
      'Gafas redondas',
      '圆框眼镜',
    ],
    translucent: true,
    shift: (-1.5, 2.5),
    looks: {
      'gold': [0xFFE3B04B, 0xFFBFE3FF],
      'black': [0xFF2A2930, 0xFFC9D4E8],
      'rose': [0xFFD97B8E, 0xFFFFB7C9],
    },
    build: (s, c) => [
      CosmeticPart(
        bone: _head,
        cubes: [
          s.box(
            -4.8,
            25.4,
            4.8,
            9.6,
            4.2,
            0, //
            (side, x, y, w, h) {
              final px = x + 0.5, py = y + 0.5;
              final r = math.min(
                math.sqrt(math.pow(px - w * 0.27, 2) + math.pow(py - h / 2, 2)),
                math.sqrt(math.pow(px - w * 0.73, 2) + math.pow(py - h / 2, 2)),
              );
              final rim = h / 2;
              if (r <= rim && r > rim - 1.7) {
                return shade(c[0], y < 4 ? 1.15 : 0.95);
              }
              if (r <= rim - 1.7) {
                return faded(c[1], (x + y) % 9 < 2 ? 130 : 70);
              }
              final bridge = (px - w / 2).abs() < 3 && y >= 4 && y < 6;
              return bridge ? shade(c[0], 1.05) : clear;
            },
            detail: 3,
          ),
        ],
      ),
      ...s.pair(
        CosmeticPart(
          bone: _head,
          cubes: [
            s.box(4.6, 27.6, -1.4, 0.3, 0.6, 6.2, metal(c[0]), detail: 2),
          ],
        ),
      ),
    ],
  ),
  Design(
    'pixel_shades',
    CosmeticSlot.face,
    names: [
      'Pixel Shades',
      'Pixelzonnebril',
      'Lunettes pixel',
      'Gafas píxel',
      '像素墨镜',
    ],
    shift: (-2.0, 3.0),
    looks: {
      'black': [0xFF17161C, 0xFFF4F1F6],
      'blue': [0xFF1D4E9E, 0xFFBFE3FF],
      'pink': [0xFFC93A86, 0xFFFFD6EC],
    },
    build: (s, c) {
      const rows = [
        '####################',
        '####################',
        '.#o#o####..#o#o####.',
        '.##o#o###..##o#o###.',
        '..#######...#######.',
        '...#####.....#####..',
      ];
      return [
        CosmeticPart(
          bone: _head,
          cubes: [
            s.box(
              -5,
              25.9,
              4.65,
              10,
              3,
              0.8, //
              (side, x, y, w, h) => switch (side) {
                Side.front =>
                  drawing(rows, {'#': c[0], 'o': c[1]}, x, y) ?? clear,
                Side.back =>
                  drawing(rows, {'#': c[0], 'o': c[1]}, w - 1 - x, y) ?? clear,
                Side.top => c[0],
                Side.bottom =>
                  drawing(rows, {'#': c[0], 'o': c[1]}, x, rows.length - 1) ??
                      clear,
                _ => y < 2 ? c[0] : clear,
              },
              detail: 2,
            ),
          ],
        ),
        ...s.pair(
          CosmeticPart(
            bone: _head,
            cubes: [
              s.box(4.6, 27.9, -1.6, 0.35, 0.95, 6.3, cloth(c[0]), detail: 2),
            ],
          ),
        ),
      ];
    },
  ),
  Design(
    'visor',
    CosmeticSlot.face,
    names: [
      'Neon Visor',
      'Neonvizier',
      'Visière néon',
      'Visor de neón',
      '霓虹护目镜',
    ],
    shift: (-2.0, 3.0),
    looks: {
      'cyan': [0xFF3FE0FF, 0xFF24303E],
      'magenta': [0xFFFF5AD0, 0xFF35243C],
      'lime': [0xFFB4FF4A, 0xFF2A3626],
    },
    build: (s, c) => [
      CosmeticPart(
        bone: _head,
        cubes: [
          s.box(
            -4.75,
            26,
            -1,
            9.5,
            3,
            5.9, //
            (side, x, y, w, h) {
              if (side == Side.back) return clear;
              if (side == Side.top) {
                return y >= h - 2 ? shade(c[1], 1.1) : clear;
              }
              if (side == Side.bottom) {
                return y < 2 ? shade(c[1], 1.1) : clear;
              }
              if (y == 0 || y == h - 1) return shade(c[1], y == 0 ? 1.2 : 0.8);
              final sweep = side == Side.front && (x - y * 2) % 11 < 3;
              return shade(c[0], sweep ? 1.6 : 0.95 - y / h * 0.35);
            },
            detail: 2,
            glow: true,
          ),
        ],
      ),
      ...s.pair(
        CosmeticPart(
          bone: _head,
          cubes: [
            s.box(4.6, 26.2, -2.6, 0.8, 2.6, 2.4, metal(c[1]), detail: 2),
          ],
        ),
      ),
    ],
  ),
  Design(
    'moustache',
    CosmeticSlot.face,
    names: ['Moustache', 'Snor', 'Moustache', 'Bigote', '小胡子'],
    shift: (-0.5, 2.5),
    looks: {
      'brown': [0xFF6B4226],
      'black': [0xFF2A2730],
      'white': [0xFFE9E5EA],
    },
    build: (s, c) {
      const rows = [
        '...####..####...',
        '..############..',
        '################',
        '#####..##..#####',
        '##............##',
      ];
      return [
        CosmeticPart(
          bone: _head,
          cubes: [
            s.box(
              -3.2,
              24.4,
              4.5,
              6.4,
              2,
              0.8, //
              (side, x, y, w, h) => switch (side) {
                Side.front || Side.back =>
                  drawing(rows, {'#': shade(c[0], 1.08 - y * 0.08)}, x, y) ??
                      clear,
                Side.top =>
                  drawing(rows, {'#': shade(c[0], 1.08)}, x, 0) ?? clear,
                Side.bottom => clear,
                _ => y < 2 ? clear : shade(c[0], 0.8),
              },
              detail: 2.5,
            ),
          ],
        ),
      ];
    },
  ),
  Design(
    'monocle',
    CosmeticSlot.face,
    names: ['Monocle', 'Monocle', 'Monocle', 'Monóculo', '单片眼镜'],
    translucent: true,
    shift: (-1.5, 2.5),
    looks: {
      'gold': [0xFFF0BE4A, 0xFFC4E8FF],
      'silver': [0xFFD0D8E6, 0xFFE4F4FF],
      'rose': [0xFFE696A8, 0xFFFFD6E4],
    },
    build: (s, c) => [
      CosmeticPart(
        bone: _head,
        cubes: [
          // Circular monocle lens centered cleanly over the eye.
          s.box(
            0.1,
            25.8,
            4.75,
            3.6,
            3.6,
            0,
            (side, x, y, w, h) {
              final dx = x + 0.5 - w / 2, dy = y + 0.5 - h / 2;
              final r = math.sqrt(dx * dx + dy * dy);
              final rim = w / 2;
              if (r <= rim && r > rim - 1.6) {
                return shade(c[0], dy < 0 ? 1.18 : 0.92);
              }
              if (r <= rim - 1.6) {
                final glint = (x + y) % 8 < 2;
                return faded(c[1], glint ? 145 : 70);
              }
              return clear;
            },
            detail: 3,
          ),
          // Small side lug and delicate hanging chain down the cheek.
          s.box(3.65, 27.2, 4.45, 0.5, 0.7, 0.5, metal(c[0]), detail: 2),
          s.box(
            3.1,
            23.7,
            4.6,
            1.4,
            3.7,
            0,
            (side, x, y, w, h) {
              final curve = w - 1.3 - math.sin(y / h * math.pi * 0.7) * 1.1;
              return (x - curve).abs() < 0.7
                  ? shade(c[0], y.isEven ? 1.15 : 0.82)
                  : clear;
            },
            detail: 2.5,
          ),
          // Chain continuing neatly to the side of the head.
          s.box(
            4.45,
            23.7,
            1.0,
            0.2,
            3.7,
            3.6,
            (side, x, y, w, h) {
              if (side != Side.left && side != Side.right) return clear;
              final sag = h - 1 - (x * 0.65);
              return (y - sag).abs() < 0.85
                  ? shade(c[0], (x + y).isEven ? 1.12 : 0.84)
                  : clear;
            },
            detail: 2,
          ),
        ],
      ),
    ],
  ),
  Design(
    'kitsune_mask',
    CosmeticSlot.face,
    names: [
      'Fox Mask',
      'Vossenmasker',
      'Masque de renard',
      'Máscara de zorro',
      '狐狸面具',
    ],
    looks: {
      'white': [0xFFF5F1EC, 0xFFC9323B, 0xFFE8B946],
      'obsidian': [0xFF282532, 0xFFB06BFF, 0xFFE4DCFF],
      'gold': [0xFFE8BD54, 0xFF8E2432, 0xFFFFF3D6],
    },
    build: (s, c) => [
      CosmeticPart(
        bone: _head,
        cubes: [
          // Main tapered painted mask plate.
          s.box(
            -4.4,
            24.0,
            4.35,
            8.8,
            7.8,
            0.8,
            (side, x, y, w, h) {
              final nx = (x + 0.5 - w / 2).abs() / (w / 2);
              // Tapered fox-jaw silhouette at bottom.
              final taper = y > h * 0.55 ? (y - h * 0.55) / (h * 0.45) * 0.55 : 0.0;
              if (side == Side.front || side == Side.back) {
                if (nx > 1.0 - taper) return clear;
                if (side == Side.front) {
                  // Slanted dark eyes.
                  final ex = (x + 0.5 - w / 2).abs();
                  final eyeY = 6.2 - (ex - 4.0) * 0.35;
                  if (ex >= 2.1 && ex <= 6.1 && (y - eyeY).abs() < 0.9) {
                    return 0xFF1A1622;
                  }
                  // Crimson/accent eyeliner & forehead flame mark.
                  if (ex >= 2.0 && ex <= 6.8 && (y - eyeY + 1.1).abs() < 0.7) {
                    return shade(c[1], 1.05);
                  }
                  if (ex < 1.3 && y >= 1 && y <= 4) {
                    return shade(c[1], y == 2 ? 1.15 : 0.95);
                  }
                  if (ex >= 4.2 && ex <= 7.4 && (y == 9 || y == 11)) {
                    return shade(c[1], 0.96);
                  }
                  if (nx > 0.88 - taper) return shade(c[2], 1.05);
                }
                return cloth(c[0], grain: 0.03)(side, x, y, w, h);
              }
              if (side == Side.bottom) return clear;
              if (side == Side.top) return shade(c[0], 1.05);
              const mw = 18;
              return (0.5 - mw / 2).abs() / (mw / 2) > 1.0 - taper
                  ? clear
                  : shade(c[0], 0.85);
            },
            detail: 2,
          ),
          // Sculpted protruding fox muzzle with dark nose tip.
          s.box(
            -1.7,
            24.7,
            5.0,
            3.4,
            2.1,
            1.3,
            layered(cloth(c[0], grain: 0.03), (side, x, y, w, h) {
              if (side == Side.front &&
                  (x - (w - 1) / 2).abs() < 1.2 &&
                  y <= 1) {
                return 0xFF1E1A24;
              }
              if (side == Side.front && y == h - 1 && (x == 1 || x == w - 2)) {
                return shade(c[1], 0.95);
              }
              return null;
            }),
            detail: 2,
          ),
          // Red/accent tie cord wrapping around the head.
          s.box(
            -4.55,
            27.4,
            -4.55,
            9.1,
            0.7,
            9.0,
            only({Side.left, Side.right, Side.back}, cloth(c[1])),
            detail: 1.5,
          ),
        ],
        parts: s.pair(
          CosmeticPart(
            pivot: const [2.6, 31.6, 4.7],
            turn: const [-6, 0, -10],
            cubes: [
              s.box(
                1.2,
                31.4,
                4.35,
                2.8,
                3.4,
                0.8,
                (side, x, y, w, h) {
                  final center = (x + 0.5 - w / 2).abs();
                  final span = (y + 1.2) / h * (w / 2);
                  if (side == Side.front || side == Side.back) {
                    if (center > span) return clear;
                    if (side == Side.front &&
                        y > 1 &&
                        center < span * 0.58) {
                      return shade(c[1], 1.05 - y * 0.04);
                    }
                    return cloth(c[0], grain: 0.03)(side, x, y, w, h);
                  }
                  if (side == Side.top || side == Side.bottom) return clear;
                  const ew = 6;
                  return (0.5 - ew / 2).abs() > span
                      ? clear
                      : shade(c[0], 0.85);
                },
                detail: 2,
              ),
            ],
          ),
        ),
      ),
    ],
  ),
  Design(
    'aviator_goggles',
    CosmeticSlot.face,
    names: [
      'Aviator Goggles',
      'Pilotenbril',
      "Lunettes d'aviateur",
      'Gafas de aviador',
      '飞行员护目镜',
    ],
    translucent: true,
    shift: (-2.0, 2.5),
    looks: {
      'brass': [0xFFD49E46, 0xFF5A3924, 0xFF7FE0FF],
      'silver': [0xFFC4CCD8, 0xFF2D2B35, 0xFFFF9E4A],
      'rose': [0xFFD98896, 0xFF422C36, 0xFFFFE08A],
    },
    build: (s, c) => [
      CosmeticPart(
        bone: _head,
        cubes: [
          // Leather head strap with back buckle.
          s.box(
            -4.6,
            26.8,
            -4.6,
            9.2,
            1.9,
            9.2,
            only(
              around,
              layered(
                cloth(c[1], grain: 0.07),
                (side, x, y, w, h) => side == Side.back &&
                        (x - (w - 1) / 2).abs() < 2
                    ? metal(c[0])(side, x, y, w, h)
                    : null,
              ),
            ),
            detail: 1.5,
          ),
          // Leather bridge between the two goggle cups.
          s.box(-0.8, 27.3, 4.65, 1.6, 0.9, 0.7, cloth(c[1]), detail: 2),
        ],
        parts: s.pair(
          CosmeticPart(
            cubes: [
              // Chunky rounded metallic goggle housing.
              s.box(
                0.55,
                25.9,
                4.4,
                3.7,
                3.7,
                1.2,
                (side, x, y, w, h) {
                  const gw = 7, gh = 7;
                  if (side == Side.front || side == Side.back) {
                    final dx = (x + 0.5 - gw / 2).abs();
                    final dy = (y + 0.5 - gh / 2).abs();
                    if (dx + dy > gw * 0.78) return clear;
                    if (dx < gw * 0.3 && dy < gh * 0.3) {
                      final glint = (x + y) % 6 < 2;
                      return faded(c[2], glint ? 185 : 105);
                    }
                    return metal(c[0])(side, x, y, w, h);
                  }
                  if (side == Side.top || side == Side.bottom) {
                    final dx = (x + 0.5 - gw / 2).abs();
                    if (dx + (0.5 - gh / 2).abs() > gw * 0.78) return clear;
                  } else {
                    final dy = (y + 0.5 - gh / 2).abs();
                    if ((0.5 - gw / 2).abs() + dy > gw * 0.78) return clear;
                  }
                  return metal(shade(c[0], 0.9))(side, x, y, w, h);
                },
                detail: 2,
              ),
              // Outer metallic clasp rivet.
              s.box(4.2, 27.2, 4.1, 0.6, 1.1, 0.9, metal(c[0]), detail: 2),
            ],
          ),
        ),
      ),
    ],
  ),
];
