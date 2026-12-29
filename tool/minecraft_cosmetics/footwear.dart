import 'package:luma/features/plugins/installed/minecraft_launcher/logic/wardrobe/cosmetics.dart';

import 'studio.dart';

const _leg = AvatarBone.leftLeg;

final footwear = [
  Design(
    'wooden_clogs',
    CosmeticSlot.boots,
    names: [
      'Wooden Clogs',
      'Klompen',
      'Sabots en bois',
      'Zuecos de madera',
      '荷兰木鞋',
    ],
    looks: {
      // Paint, flower, leaf, sock.
      'yellow': [0xFFF4C534, 0xFFD5392F, 0xFF3F8F48, 0xFFF1EBDD],
      'delft': [0xFFF3F1EC, 0xFF2F62B8, 0xFF6C93D6, 0xFF35589C],
      'bare': [0xFFD6A263, 0xFF9C5A2C, 0xFFB57A40, 0xFF8C3B3B],
      'orange': [0xFFF08A2C, 0xFFFFF3DC, 0xFF2F7A4C, 0xFF35589C],
    },
    build: (s, c) {
      Paint wood(int seed) => (side, x, y, w, h) {
        final grain = noise(side == Side.top ? x : x ~/ 4, y, seed) - 0.5;
        final tone = side == Side.top
            ? 1.12
            : side == Side.bottom
            ? 0.66
            : 1.06 - y / h * 0.24;
        return shade(c[0], tone + grain * 0.08);
      };
      const tulip = ['#.#.#', '#####', '.###.', 'o.o.o', '.ooo.'];
      return s.legPair(
        CosmeticPart(
          bone: _leg,
          cubes: [
            s.box(
              -0.055,
              -0.075,
              -2.95,
              4.95,
              3.06,
              6.9,
              layered(wood(1), (side, x, y, w, h) {
                if (side == Side.left) {
                  return drawing(tulip, {'#': c[1], 'o': c[2]}, x - 5, y);
                }
                return around.contains(side) && y == h - 1
                    ? shade(c[0], 0.62)
                    : null;
              }),
              detail: 2,
            ),
            // The high instep, and the nose that points up.
            s.box(
              0.25,
              2.9,
              2.35,
              4.35,
              0.87,
              1.75,
              layered(
                wood(2),
                (side, x, y, w, h) =>
                    side == Side.front && y == 0 ? c[1] : null,
              ),
              detail: 2,
            ),
            s.box(0.45, 0.35, 3.85, 3.95, 2.45, 1.05, wood(3), detail: 2),
            // A thick sock.
            s.box(-0.02, 2.5, -2.58, 4.66, 3.1, 5.16, (side, x, y, w, h) {
              if (side == Side.top) return shade(c[3], 0.7);
              final band = y == 1 ? mix(c[3], c[1], 0.75) : c[3];
              return knit(band)(side, x, y, w, h);
            }, detail: 1.6),
            s.box(
              -0.095,
              5.3,
              -2.74,
              4.86,
              1.1,
              5.48,
              knit(shade(c[3], 1.12), seed: 3),
              detail: 1.6,
            ),
          ],
          parts: [
            CosmeticPart(
              pivot: const [2.4, 1.4, 4.7],
              turn: const [-32, 0, 0],
              cubes: [
                s.box(1.15, 0.85, 4.4, 2.5, 1.5, 1.7, wood(4), detail: 2),
              ],
            ),
          ],
        ),
      );
    },
  ),
  Design(
    'cowboy_boots',
    CosmeticSlot.boots,
    names: [
      'Cowboy Boots',
      'Cowboylaarzen',
      'Bottes de cow-boy',
      'Botas vaqueras',
      '牛仔靴',
    ],
    looks: {
      // Leather, stitching, spur.
      'tan': [0xFFA9693A, 0xFFF3D9A0, 0xFFD9DEE8],
      'black': [0xFF302C36, 0xFFE4E1EC, 0xFFE8B84A],
      'crimson': [0xFF92303A, 0xFFF6CF7A, 0xFFE8B84A],
      'turquoise': [0xFF2E8C8E, 0xFFFBE9C6, 0xFFD9DEE8],
    },
    build: (s, c) {
      const stitches = [
        '........',
        '........',
        '...##...',
        '..#..#..',
        '.#.##.#.',
        '.#.##.#.',
        '..#..#..',
        '...##...',
        '.#....#.',
        '..#..#..',
        '...##...',
      ];
      return s.legPair(
        CosmeticPart(
          bone: _leg,
          cubes: [
            // The shaft dips at the front and the back.
            s.box(-0.055, 1, -2.66, 4.78, 7.4, 5.32, (side, x, y, w, h) {
              if (side == Side.top || side == Side.bottom) return clear;
              final middle = (x + 0.5 - w / 2).abs();
              final rim = side == Side.front || side == Side.back
                  ? (middle < 1.6 ? 2 : (middle < 3 ? 1 : 0))
                  : (middle > w / 2 - 1 ? 1 : 0);
              if (y < rim) return clear;
              if (y == rim) return shade(c[1], 0.95);
              if (drawing(stitches, {'#': c[1]}, x, y - 1) case final thread?) {
                return shade(thread, 0.96);
              }
              return cloth(c[0], grain: 0.05)(side, x, y, w, h);
            }, detail: 1.7),
            // The foot runs to a point, with a cap on it.
            s.box(
              -0.095,
              0.7,
              -2.82,
              4.9,
              2.3,
              5.9,
              cloth(shade(c[0], 1.06), grain: 0.05, seed: 2),
              detail: 1.7,
            ),
            s.box(
              0.35,
              0.72,
              2.9,
              4.05,
              1.9,
              1.6,
              cloth(shade(c[0], 1.08), grain: 0.05, seed: 3),
              detail: 1.7,
            ),
            s.box(1.05, 0.74, 4.3, 2.65, 1.4, 1.2, metal(c[2]), detail: 1.7),
            // Sole and heel.
            s.box(
              -0.135,
              -0.075,
              -3,
              5,
              0.86,
              2.2,
              cloth(shade(c[0], 0.36)),
              detail: 1.7,
            ),
            s.box(
              -0.1,
              -0.045,
              -0.9,
              4.96,
              0.8,
              5.3,
              cloth(shade(c[0], 0.45)),
              detail: 1.7,
            ),
            // The strap the spur hangs on.
            s.box(
              -0.14,
              2.3,
              -3.04,
              5.06,
              0.75,
              6.3,
              cloth(shade(c[0], 0.55)),
              detail: 1.7,
            ),
            s.box(4.8, 2.05, -0.4, 0.4, 1.25, 1.25, metal(c[2]), detail: 2.4),
            s.box(2, 2.35, -4.1, 0.8, 0.65, 1.2, metal(c[2]), detail: 2),
          ],
          parts: [
            // Its wheel lies on its side, because things only spin about y.
            CosmeticPart(
              pivot: const [2.4, 2.65, -4.6],
              turn: const [0, 0, 90],
              parts: [
                CosmeticPart(
                  pivot: const [2.4, 2.65, -4.6],
                  spin: 150,
                  cubes: [
                    s.box(1.1, 2.5, -4.85, 2.6, 0.3, 0.5, metal(c[2])),
                    s.box(2.15, 2.48, -5.9, 0.5, 0.34, 2.6, metal(c[2])),
                    s.box(
                      1.75,
                      2.44,
                      -5.25,
                      1.3,
                      0.42,
                      1.3,
                      metal(shade(c[2], 0.86)),
                      detail: 2,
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
    'dino_feet',
    CosmeticSlot.boots,
    names: [
      'Dino Feet',
      'Dinopoten',
      'Pattes de dinosaure',
      'Patas de dinosaurio',
      '恐龙脚',
    ],
    looks: {
      // Hide, patches, spikes, claws.
      'green': [0xFF63A94B, 0xFF3C7A3E, 0xFFF2A53A, 0xFFF7EED6],
      'purple': [0xFF8A63C9, 0xFF5B3D9A, 0xFF6FE0C2, 0xFFF7EED6],
      'ember': [0xFFC4513A, 0xFF7E2A2E, 0xFFFFCB52, 0xFF3A3038],
    },
    build: (s, c) {
      Paint hide(int seed) => (side, x, y, w, h) {
        final spot = blotches(x, y, 2.4, seed + side.index * 5) > 0.62;
        final tone = switch (side) {
          Side.top => 1.12,
          Side.bottom => 0.68,
          _ => 1.06 - y / h * 0.2,
        };
        return shade(
          spot ? c[1] : c[0],
          tone + (noise(x, y, seed) - 0.5) * 0.08,
        );
      };
      Paint claw() =>
          (side, x, y, w, h) =>
              shade(c[3], side == Side.top ? 1.1 : 1 - y / h * 0.22);
      return s.legPair(
        CosmeticPart(
          bone: _leg,
          cubes: [
            s.box(-0.055, 2.6, -2.55, 4.72, 4.1, 5.1, hide(1), detail: 1.6),
            // A rolled edge, like a costume.
            s.box(
              -0.1,
              6.3,
              -2.84,
              5,
              1.1,
              5.68,
              cloth(shade(c[1], 1.05)),
              detail: 1.6,
            ),
            s.box(-0.095, -0.075, -2.9, 5.2, 3.16, 6.2, hide(2), detail: 1.6),
            // Three toes, the middle one in front.
            for (final (i, (x, z)) in const [
              (0.0, 4.3),
              (1.8, 4.9),
              (3.6, 4.3),
            ].indexed) ...[
              s.box(
                x,
                -0.02 - i * 0.01,
                3.1,
                1.6,
                2.1 + (i == 1 ? 0.3 : 0),
                z - 3.1,
                hide(3 + i),
                detail: 1.6,
              ),
              s.box(x + 0.3, 0.04, z - 0.1, 1, 1.1, 0.9, claw(), detail: 2),
              s.box(x + 0.5, 0.02, z + 0.7, 0.6, 0.6, 0.6, claw(), detail: 2),
            ],
          ],
          parts: [
            // Spikes down the back, smaller towards the heel.
            for (final (y, size) in const [(5.0, 1.7), (3.3, 1.4), (1.5, 1.1)])
              CosmeticPart(
                pivot: [2.35, y, -2.8],
                turn: const [45, 0, 0],
                cubes: [
                  s.box(
                    1.8,
                    y - size / 2,
                    -2.8 - size / 2,
                    1.1,
                    size,
                    size,
                    (side, x, y, w, h) =>
                        shade(c[2], side == Side.top ? 1.15 : 0.95),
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
    'frost_boots',
    CosmeticSlot.boots,
    names: [
      'Frostbite Boots',
      'Vrieskoulaarzen',
      'Bottes de givre',
      'Botas de escarcha',
      '霜寒靴',
    ],
    looks: {
      // Boot, ice, fur.
      'ice': [0xFF4F7FB8, 0xFF9FE8FF, 0xFFF4F8FC],
      'midnight': [0xFF2B2E4A, 0xFF7FA6FF, 0xFFC9CCE4],
      'aurora': [0xFF2F6E6B, 0xFF9DFFD0, 0xFFF1F6EE],
      'rose': [0xFF8E4F7C, 0xFFFFB8E4, 0xFFFFF2F8],
    },
    build: (s, c) {
      Paint ice(int seed) => (side, x, y, w, h) {
        if (side == Side.top) return shade(c[1], 1.6);
        final edge = x == 0 || y == 0;
        return shade(
          c[1],
          (edge ? 1.45 : 1.05 - y / h * 0.2) + (noise(x, y, seed) - 0.5) * 0.16,
        );
      };
      CosmeticPart shard(
        double x,
        double y,
        double z,
        double long,
        double thick,
        List<double> turn,
        int seed,
      ) => CosmeticPart(
        pivot: [x, y, z],
        turn: turn,
        cubes: [
          s.box(
            x - thick / 2,
            y - 0.4,
            z - thick / 2,
            thick,
            long,
            thick,
            ice(seed),
            detail: 2,
            glow: true,
          ),
          s.box(
            x - thick / 4,
            y - 0.4 + long,
            z - thick / 4,
            thick / 2,
            long * 0.35,
            thick / 2,
            ice(seed + 1),
            detail: 2,
            glow: true,
          ),
        ],
      );
      return s.legPair(
        CosmeticPart(
          bone: _leg,
          cubes: [
            s.box(
              -0.055,
              0.8,
              -2.64,
              4.74,
              5.6,
              5.28,
              layered(cloth(c[0], grain: 0.05), (side, x, y, w, h) {
                if (!around.contains(side)) return null;
                // Frost creeps up from the sole.
                final high = 2 + noise(girth(side, x, 8, 8), 2, 7) * 3.5;
                if (h - 1 - y > high) return null;
                return mix(c[0], c[1], 0.45 + noise(x, y, side.index) * 0.4);
              }),
              detail: 1.7,
            ),
            s.box(
              -0.095,
              0.7,
              2.4,
              4.86,
              2.4,
              1.8,
              layered(
                cloth(c[0], grain: 0.05, seed: 2),
                (side, x, y, w, h) => side == Side.top || y == 0 ? c[2] : null,
              ),
              detail: 1.7,
            ),
            s.box(
              -0.135,
              -0.075,
              -2.86,
              5,
              0.96,
              7.3,
              cloth(shade(c[0], 0.5)),
              detail: 1.7,
            ),
            // The fur cuff, with icicles under it.
            s.box(
              -0.1,
              5.9,
              -3.06,
              5.22,
              2,
              6.12,
              fur(c[2], seed: 5),
              detail: 1.7,
            ),
            s.box(-0.06, 4.1, -2.92, 5.04, 1.9, 5.84, (side, x, y, w, h) {
              if (!around.contains(side)) return clear;
              final a = girth(side, x, w, w);
              final long = a % 3 == 1 ? 0 : 1 + noise(a, 4, 3) * 3;
              return y < long ? shade(c[1], 1.45 - y * 0.12) : clear;
            }, detail: 1.7),
          ],
          parts: [
            // Ice grows out of the heel and the outside.
            shard(3.2, 1.6, -2.7, 3.1, 1.3, const [-34, 0, -14], 11),
            shard(1.5, 1.3, -2.8, 2.1, 1.0, const [-52, 0, 10], 13),
            shard(4.6, 1.4, -0.9, 2.3, 1.1, const [-12, 0, -34], 15),
            shard(4.5, 1.1, 1.3, 1.5, 0.9, const [10, 0, -48], 17),
          ],
        ),
      );
    },
  ),
  Design(
    'cloud_hoppers',
    CosmeticSlot.boots,
    names: [
      'Cloud Hoppers',
      'Wolkenspringers',
      'Bottes de nuages',
      'Botas de nubes',
      '踏云靴',
    ],
    looks: {
      // Cloud, its shadow, boot, star.
      'day': [0xFFFFFFFF, 0xFFBBD7F2, 0xFF6DB7F2, 0xFFFFD84F],
      'sunset': [0xFFFFE3D3, 0xFFF29BAE, 0xFFF0785E, 0xFFFFE58A],
      'storm': [0xFF8B90A6, 0xFF555A74, 0xFF343750, 0xFF7FE3FF],
      'candy': [0xFFFFD3EC, 0xFFD9A2E8, 0xFF9C7BE8, 0xFFB6FFF0],
    },
    build: (s, c) {
      Paint puff(int seed) => (side, x, y, w, h) {
        if (side == Side.top) return c[0];
        if (side == Side.bottom) return c[1];
        final low = (y + 0.5) / h + (blotches(x, y, 2, seed) - 0.5) * 0.35;
        return mix(c[0], c[1], low < 0.45 ? 0 : (low < 0.75 ? 0.4 : 0.85));
      };
      const star = [
        '...#...',
        '...#...',
        '..###..',
        '#######',
        '..###..',
        '...#...',
        '...#...',
      ];
      return s.legPair(
        CosmeticPart(
          bone: _leg,
          cubes: [
            s.box(
              -0.055,
              1.6,
              -2.55,
              4.7,
              4.9,
              5.1,
              layered(
                cloth(c[2], grain: 0.03),
                (side, x, y, w, h) => side == Side.left
                    ? drawing(star, {'#': c[3]}, x - 2, y - 1)
                    : null,
              ),
              detail: 2,
            ),
            s.box(-0.1, 6.1, -2.8, 4.96, 1, 5.6, cloth(c[0]), detail: 1.6),
            // The cloud underfoot, one puff over another.
            s.box(-0.095, -0.075, -3.2, 5.3, 2.5, 7.4, puff(1), detail: 1.5),
            s.box(0.5, 0.2, 3.9, 3.6, 1.9, 1.2, puff(2), detail: 1.5),
            s.box(0.3, 1.2, 2.3, 3.2, 2.2, 2.3, puff(3), detail: 1.5),
            s.box(2.9, 1, 1, 2.9, 2, 2.6, puff(4), detail: 1.5),
            s.box(3.3, 0.3, -2.33, 2.6, 2.7, 2.9, puff(5), detail: 1.5),
            s.box(0.4, 0.4, -4.1, 3.4, 2.4, 2, puff(6), detail: 1.5),
          ],
          parts: [
            // Wisps left behind, and stars that hang around it.
            CosmeticPart(
              pivot: const [2, 1.2, -4.6],
              waves: [
                wave(MotionAxis.pz, 0.4, 2.4),
                wave(MotionAxis.py, 0.2, 1.7),
              ],
              cubes: [
                s.box(1.2, 0.5, -5.5, 1.8, 1.4, 1.1, puff(7), detail: 1.5),
              ],
            ),
            for (final (i, (x, y, z)) in const [
              (6.1, 4.4, 1.8),
              (5.6, 6.2, -2.2),
              (2.2, 5.0, 4.4),
            ].indexed)
              CosmeticPart(
                pivot: [x, y, z],
                turn: const [45, 0, 45],
                waves: [
                  wave(MotionAxis.py, 0.45, 2.1 + i * 0.4, i * 0.33),
                  wave(MotionAxis.ry, 30, 3.1 + i * 0.5, i * 0.2),
                ],
                cubes: [
                  s.box(
                    x - 0.4,
                    y - 0.4,
                    z - 0.4,
                    0.8,
                    0.8,
                    0.8,
                    light(c[3]),
                    detail: 2.5,
                    glow: true,
                  ),
                ],
              ),
          ],
        ),
      );
    },
  ),
];
