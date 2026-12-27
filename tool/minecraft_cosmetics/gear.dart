import 'dart:math' as math;

import 'package:luma/features/plugins/installed/minecraft_launcher/logic/wardrobe/cosmetics.dart';

import 'studio.dart';

const _body = AvatarBone.body;

/// A cape with [outside] on the side the world sees, lined with [lining].
CosmeticPart _cape(Studio s, Paint outside, int lining, {CosmeticPart? over}) {
  const cw = 20, ch = 32;
  return CosmeticPart(
    bone: _body,
    pivot: const [0, 24, -2.4],
    drape: true,
    cubes: [
      s.box(-5, 7.8, -3.4, 10, 16.2, 0.8, (side, x, y, w, h) {
        final seen = switch (side) {
          Side.back => outside(Side.back, x, y, cw, ch),
          Side.front => outside(Side.back, cw - 1 - x, y, cw, ch),
          Side.left => outside(Side.back, 0, y, cw, ch),
          Side.right => outside(Side.back, cw - 1, y, cw, ch),
          Side.top => outside(Side.back, cw - 1 - x, 0, cw, ch),
          Side.bottom => outside(Side.back, cw - 1 - x, ch - 1, cw, ch),
        };
        if (seen >>> 24 == 0) return clear;
        return switch (side) {
          Side.back || Side.left || Side.right => seen,
          Side.front => shade(lining, 1.02 - y / ch * 0.3),
          _ => shade(lining, 0.8),
        };
      }, detail: 2),
    ],
    parts: [?over],
  );
}

final _tailBase = [0.0, 13.0, -2.2];

/// A tail of [widths] segments that hangs from the back and curls up.
/// [paint] is given the segment's number.
CosmeticPart _tail(
  Studio s,
  List<double> widths,
  double length,
  List<double> bends,
  Paint Function(int segment) paint, {
  double sway = 8,
  List<CosmeticCube> Function(int segment, double top, double width)? extra,
}) {
  CosmeticPart segment(int i) {
    final top = _tailBase[1] - length * i;
    final w = widths[i];
    return CosmeticPart(
      bone: i == 0 ? _body : null,
      pivot: [0, top, _tailBase[2]],
      turn: [bends[i], 0, 0],
      waves: [wave(MotionAxis.ry, sway, 2.8, 1 - i * 0.12)],
      cubes: [
        s.box(
          -w / 2,
          top - length - 0.3,
          _tailBase[2] - w / 2, //
          w,
          length + 0.6,
          w,
          paint(i),
          detail: 1.5,
        ),
        ...?extra?.call(i, top, w),
      ],
      parts: [if (i + 1 < widths.length) segment(i + 1)],
    );
  }

  return segment(0);
}

/// A wing drawn as a sheet from the back outwards, 0 at the shoulder.
CosmeticPart _wing(
  Studio s, {
  required double width,
  required double height,
  required double bottom,
  required Paint paint,
  double sweep = 32,
  double flap = 11,
  double every = 2.6,
  bool glow = false,
}) => CosmeticPart(
  bone: _body,
  pivot: const [0.8, 19, -2.9],
  turn: [0, sweep, 0],
  waves: [wave(MotionAxis.ry, flap, every)],
  cubes: [
    s.box(0.8, bottom, -2.9, width, height, 0, paint, detail: 2, glow: glow),
  ],
);

Paint _feathers(int color, int tip) => (side, x, y, w, h) {
  // From the longest feathers at the end to the short ones on top.
  int? hit;
  for (var row = 0; row < 3; row++) {
    final count = 9 - row * 2;
    for (var i = 0; i < count; i++) {
      final t = i / (count - 1);
      final angle = (0.12 + t * 1.32) * math.pi / 2;
      final reach = (34 - row * 9.5) * (1 - t * 0.34);
      final ax = 3 + (1 - t) * 13.0, ay = 11 - (1 - t) * 6.0 + row * 0.4;
      final bx = ax + math.cos(angle) * reach * 0.8;
      final by = ay + math.sin(angle) * reach - (1 - t) * 9;
      final far = toSegment(x + 0.5, y + 0.5, ax, ay, bx, by);
      if (far > 2.5 - row * 0.2) continue;
      final along =
          math.sqrt(math.pow(x - ax, 2) + math.pow(y - ay, 2)) / reach;
      final tone =
          (far > 1.7 ? 0.76 : 1.08) - row * 0.02 + (i.isOdd ? 0.04 : 0);
      hit = shade(mix(color, tip, (along * 1.1 - 0.25).clamp(0, 1)), tone);
    }
  }
  final arm = math.min(
    toSegment(x + 0.5, y + 0.5, 0, 14, 11, 4),
    toSegment(x + 0.5, y + 0.5, 11, 4, 25, 5),
  );
  if (arm < 2.7) return shade(color, arm < 1.4 ? 1.18 : 0.98);
  return hit ?? clear;
};

Paint _membrane(int bone, int skin) {
  const wrist = (15.0, 4.0);
  const tips = [(37.0, 9.0), (33.0, 23.0), (24.0, 33.0), (12.0, 35.0)];
  final outline = <(double, double)>[(0, 14), wrist];
  for (var i = 0; i < tips.length; i++) {
    outline.add(tips[i]);
    final (ax, ay) = tips[i];
    final (bx, by) = i + 1 < tips.length ? tips[i + 1] : (0.0, 26.0);
    // Between two fingers the edge hangs in.
    final mx = (ax + bx) / 2, my = (ay + by) / 2;
    outline.add((mx + (wrist.$1 - mx) * 0.22, my + (wrist.$2 - my) * 0.22));
  }
  outline.add((0, 26));
  return (side, x, y, w, h) {
    final px = x + 0.5, py = y + 0.5;
    var nearest = math.min(
      toSegment(px, py, 0, 14, wrist.$1, wrist.$2) - 0.7,
      toSegment(px, py, wrist.$1, wrist.$2, wrist.$1 + 1, 0) - 0.4,
    );
    for (final (tx, ty) in tips) {
      nearest = math.min(
        nearest,
        toSegment(px, py, wrist.$1, wrist.$2, tx, ty),
      );
    }
    if (nearest < 0.95) return shade(bone, 1.2 - nearest * 0.35);
    if (!inside(outline, px, py)) return clear;
    final tone = nearest < 2 ? 0.78 : 1.02 - y / h * 0.24;
    return shade(skin, tone + (noise(x ~/ 2, y, 3) - 0.5) * 0.12);
  };
}

Paint _butterfly(List<int> c) => (side, x, y, w, h) {
  final px = x + 0.5, py = y + 0.5;
  double lobe(double cx, double cy, double rx, double ry, double lean) {
    final dx = px - cx, dy = py - cy;
    final u = dx * math.cos(lean) + dy * math.sin(lean);
    final v = -dx * math.sin(lean) + dy * math.cos(lean);
    return math.sqrt(u * u / (rx * rx) + v * v / (ry * ry));
  }

  final upper = lobe(14, 11, 16, 9, -0.45);
  final lower = lobe(9, 26, 10.5, 9, 0.7);
  final far = math.min(upper, lower);
  if (far > 1) return clear;
  final spot =
      (upper < 1 && lobe(21, 7, 3.2, 2.6, 0) < 1) ||
      (lower < 1 && lobe(12, 30, 2.4, 2.4, 0) < 1);
  if (far > 0.84) {
    final dotted = far < 0.93 && (x + y) % 5 == 0;
    return dotted ? faded(0xFFFFFF, 245) : faded(c[1], 235);
  }
  if (spot) return faded(c[2], 245);
  final angle = math.atan2(py - 17, px + 2);
  final vein = (angle * 7).abs() % 1 < 0.16;
  if (vein) return faded(c[1], 225);
  return faded(shade(mix(c[0], c[2], (1 - far) * 0.55), 1.05), 205);
};

Paint _batMembrane(int bone, int skin) {
  const wrist = (13.0, 3.5);
  const tips = [(33.0, 7.0), (29.0, 21.0), (20.0, 28.0), (9.0, 29.0)];
  final outline = <(double, double)>[(0, 12), wrist];
  for (var i = 0; i < tips.length; i++) {
    outline.add(tips[i]);
    final (ax, ay) = tips[i];
    final (bx, by) = i + 1 < tips.length ? tips[i + 1] : (0.0, 21.0);
    final mx = (ax + bx) / 2, my = (ay + by) / 2;
    outline.add((mx + (wrist.$1 - mx) * 0.34, my + (wrist.$2 - my) * 0.34));
  }
  outline.add((0, 21));
  return (side, x, y, w, h) {
    final px = x + 0.5, py = y + 0.5;
    var nearest = math.min(
      toSegment(px, py, 0, 12, wrist.$1, wrist.$2) - 0.5,
      // Hooked wing-thumb claw at the wrist.
      toSegment(px, py, wrist.$1, wrist.$2, wrist.$1 + 2.5, 0.5) - 0.35,
    );
    for (final (tx, ty) in tips) {
      nearest = math.min(
        nearest,
        toSegment(px, py, wrist.$1, wrist.$2, tx, ty),
      );
    }
    if (nearest < 0.9) return shade(bone, 1.15 - nearest * 0.3);
    if (!inside(outline, px, py)) return clear;
    final tone = nearest < 1.8 ? 0.76 : 1.02 - y / h * 0.22;
    return shade(skin, tone + (noise(x, y, 5) - 0.5) * 0.1);
  };
}

final gearDesigns = [
  Design(
    'aurora_cape',
    CosmeticSlot.cape,
    names: [
      'Aurora Cape',
      'Noorderlichtcape',
      'Cape aurore',
      'Capa aurora',
      '极光披风',
    ],
    looks: {
      'aurora': [0xFF45E0A8, 0xFF7C5AD9, 0xFF171433],
      'ember': [0xFFFF9A3D, 0xFFD62F5C, 0xFF260F1E],
      'abyss': [0xFF3FC8FF, 0xFF2748C9, 0xFF0B1230],
    },
    build: (s, c) => [
      _cape(s, (side, x, y, w, h) {
        // Curtains of light that hang from the shoulders.
        final fold = math.sin(x * 0.55) * 4 + math.sin(x * 0.21 + 2) * 5;
        final at = (y - 9 - fold) / 15;
        if (at < 0) {
          final star = noise(x, y, 5) > 0.95;
          return star ? 0xFFF6F1FF : shade(c[2], 1.05 + noise(x, y) * 0.05);
        }
        final strength = math.exp(-at * 1.7);
        final hue = mix(c[0], c[1], (at * 1.4).clamp(0, 1));
        final ray = 0.75 + 0.25 * noise(x, 1, 2);
        return mix(c[2], shade(hue, 1.1), strength * ray);
      }, c[2]),
    ],
  ),
  Design(
    'starry_cape',
    CosmeticSlot.cape,
    names: [
      'Starry Cape',
      'Sterrencape',
      'Cape étoilée',
      'Capa estrellada',
      '星空披风',
    ],
    looks: {
      'midnight': [0xFF1B2350, 0xFF3A2C6B, 0xFFFFE9A6],
      'dusk': [0xFF4A2A63, 0xFFE07A6A, 0xFFFFF1D6],
      'dawn': [0xFF6FA8E0, 0xFFF8C7B0, 0xFFFFFFFF],
    },
    build: (s, c) => [
      _cape(s, (side, x, y, w, h) {
        final sky = mix(c[0], c[1], (y / h * 6).floor() / 5);
        final moon = math.sqrt(math.pow(x - 13, 2) + math.pow(y - 7, 2));
        final bite = math.sqrt(math.pow(x - 15.2, 2) + math.pow(y - 5.6, 2));
        if (moon < 4 && bite >= 3.7) return shade(c[2], 1.05);
        // Two constellations, drawn as stars with faint lines.
        const joints = [
          (3, 14),
          (7, 17),
          (6, 22),
          (11, 24),
          (15, 20),
          (17, 27),
        ];
        for (final (sx, sy) in joints) {
          if (x == sx && y == sy) return 0xFFFFFFFF;
        }
        for (var i = 0; i + 1 < joints.length; i++) {
          final (ax, ay) = joints[i];
          final (bx, by) = joints[i + 1];
          final far = toSegment(
            x.toDouble(),
            y.toDouble(),
            ax.toDouble(),
            ay.toDouble(),
            bx.toDouble(),
            by.toDouble(),
          );
          if (far < 0.45) return mix(sky, c[2], 0.35);
        }
        return noise(x, y, 11) > 0.965 ? shade(c[2], 0.95) : sky;
      }, c[0]),
    ],
  ),
  Design(
    'moon_cape',
    CosmeticSlot.cape,
    names: ['Moon Cape', 'Maancape', 'Cape lune', 'Capa luna', '月亮披风'],
    looks: {
      'violet': [0xFF3B3357, 0xFFE3DBFF, 0xFFB49DF5],
      'black': [0xFF24222B, 0xFFF4F1F6, 0xFF6A6778],
      'white': [0xFFEDEAF3, 0xFF7C5AD9, 0xFFC9BDF0],
    },
    build: (s, c) => [
      _cape(s, (side, x, y, w, h) {
        if (x == 0 || x == w - 1 || y == h - 1) return shade(c[2], 0.95);
        final moon = math.sqrt(math.pow(x - 9, 2) + math.pow(y - 14, 2));
        final bite = math.sqrt(math.pow(x - 12, 2) + math.pow(y - 11.5, 2));
        if (moon < 6.4 && bite >= 5.8) return shade(c[1], 1.08 - y * 0.008);
        const stars = [(4, 5), (15, 4), (16, 21), (3, 23), (10, 26), (13, 8)];
        if (stars.contains((x, y))) return c[1];
        return shade(c[0], 1.08 - y / h * 0.24 + (noise(x, y) - 0.5) * 0.05);
      }, shade(c[2], 0.7)),
    ],
  ),
  Design(
    'royal_cape',
    CosmeticSlot.cape,
    names: ['Royal Cape', 'Koningsmantel', 'Cape royale', 'Capa real', '皇家披风'],
    looks: {
      'red': [0xFFA3243A, 0xFFF0B93A],
      'blue': [0xFF2B4AA0, 0xFFF0B93A],
      'purple': [0xFF5E2D8A, 0xFFE8E4F0],
    },
    build: (s, c) {
      final ermine = layered(
        fur(0xFFF4EFE9),
        (side, x, y, w, h) =>
            (x * 3 + y * 5) % 11 == 0 && y > 0 ? 0xFF2B2933 : null,
      );
      return [
        _cape(s, (side, x, y, w, h) {
          if (y >= h - 3) return ermine(side, x, y, w, h);
          if (x < 2 || x >= w - 2) return shade(c[1], x.isEven ? 1.08 : 0.88);
          final lily = (x % 6 - 3).abs() + (y % 8 - 4).abs();
          if (lily < 2) return shade(c[1], lily == 0 ? 1.2 : 0.9);
          return cloth(c[0], grain: 0.05)(Side.back, x, y, w, h);
        }, shade(c[0], 0.75)),
        CosmeticPart(
          bone: _body,
          cubes: [
            s.box(-5.3, 22.2, -3.8, 10.6, 2.3, 7.4, ermine, detail: 1.5),
            s.box(-0.9, 21.4, 3.4, 1.8, 1.8, 0.6, metal(c[1]), detail: 2),
          ],
        ),
      ];
    },
  ),
  Design(
    'tattered_cape',
    CosmeticSlot.cape,
    names: [
      'Tattered Cape',
      'Gescheurde cape',
      'Cape en lambeaux',
      'Capa andrajosa',
      '破旧披风',
    ],
    looks: {
      'black': [0xFF2E2B36, 0xFF54202B],
      'brown': [0xFF6B4A33, 0xFF3A2A1F],
      'green': [0xFF3F5A43, 0xFF26352B],
    },
    build: (s, c) => [
      _cape(s, (side, x, y, w, h) {
        final rag = h - 2 - (noise(x ~/ 2, 1, 7) * 11).round();
        if (y > rag + (x.isEven ? 0 : 1)) return clear;
        final hole = math.sqrt(math.pow(x - 13, 2) + math.pow(y - 17, 2));
        if (hole < 1.8) return clear;
        if (hole < 2.7 || y >= rag - 1) return shade(c[0], 0.6);
        return cloth(c[0], grain: 0.12, seed: 5)(Side.back, x, y, w, h);
      }, c[1]),
    ],
  ),
  Design(
    'flame_cape',
    CosmeticSlot.cape,
    names: [
      'Ember Cape',
      'Gloedcape',
      'Cape de braise',
      'Capa de brasas',
      '烈焰披风',
    ],
    looks: {
      'fire': [0xFF2B1C22, 0xFFFF6E24, 0xFFFFE45E],
      'soul': [0xFF182230, 0xFF2AD8FF, 0xFFC8FAFF],
      'plasma': [0xFF221630, 0xFFB84AFF, 0xFFFFB0F0],
    },
    build: (s, c) => [
      _cape(
        s,
        (side, x, y, w, h) {
          final lick =
              h - 1 - ((math.sin(x * 0.72) + 1) * 3.0 + noise(x, 2, 4) * 3.5);
          if (y > lick) return clear;
          final heat =
              (y - h * 0.32 + math.sin(x * 0.65) * 3.0 + noise(x, y, 7) * 2.5) /
              (h * 0.58);
          if (heat <= 0) {
            return cloth(c[0], grain: 0.08)(Side.back, x, y, w, h);
          }
          if (heat < 0.65) {
            return mix(c[0], c[1], (heat / 0.65).clamp(0, 1));
          }
          return mix(c[1], c[2], ((heat - 0.65) / 0.45).clamp(0, 1));
        },
        c[0],
        over: CosmeticPart(
          cubes: [
            // Glowing fire tongues along the lower back of the cape.
            s.box(
              -5,
              7.8,
              -3.48,
              10,
              9.5,
              0,
              (side, x, y, w, h) {
                final lick =
                    h -
                    1 -
                    ((math.sin(x * 0.72) + 1) * 3.0 + noise(x, 2, 4) * 3.5);
                if (y > lick) return clear;
                final bright =
                    (y - h * 0.15 + math.sin(x * 0.65) * 2.6) / (h * 0.75);
                if (bright < 0.35) return clear;
                return mix(c[1], c[2], ((bright - 0.35) / 0.65).clamp(0, 1));
              },
              detail: 2,
              glow: true,
            ),
          ],
        ),
      ),
      // Forged metallic shoulder mantle clasp.
      CosmeticPart(
        bone: _body,
        cubes: [
          s.box(-4.8, 22.7, -3.5, 9.6, 1.5, 6.7, metal(c[0]), detail: 1.5),
          s.box(-0.9, 22.1, 3.1, 1.8, 1.5, 0.5, light(c[2]), detail: 2, glow: true),
        ],
      ),
    ],
  ),
  Design(
    'greatsword',
    CosmeticSlot.back,
    names: ['Greatsword', 'Slagzwaard', 'Épée longue', 'Mandoble', '巨剑'],
    looks: {
      'steel': [0xFFC4CBDA, 0xFFD9A441, 0xFF6B4226],
      'ember': [0xFFFF8A3D, 0xFF3A3038, 0xFF8E2F38],
      'moon': [0xFFD8C9FF, 0xFF7C5AD9, 0xFF2E2A3C],
    },
    build: (s, c) => [
      CosmeticPart(
        bone: _body,
        pivot: const [0, 17, -3.6],
        turn: const [0, 0, 42],
        cubes: [
          s.box(
            -1.5,
            3,
            -4,
            3,
            18,
            0.9, //
            (side, x, y, w, h) {
              // The tip narrows to a point at the bottom.
              final left = h - 1 - y;
              if ((side == Side.front || side == Side.back) &&
                  (x + 0.5 - w / 2).abs() > left + 0.6) {
                return clear;
              }
              if (side == Side.left || side == Side.right) {
                return left < 2 ? clear : shade(c[0], 1.2);
              }
              if (side == Side.bottom) {
                final middle = (x + 0.5 - w / 2).abs();
                return middle > 0.6 ? clear : shade(c[0], 1.2);
              }
              if (side == Side.top) {
                return shade(c[0], 0.98);
              }
              final middle = (x + 0.5 - w / 2).abs();
              if (middle > w / 2 - 1) return shade(c[0], 1.3);
              return shade(
                c[0],
                middle < 1 ? 0.72 : 0.98 + (y % 9 == x ? .15 : 0),
              );
            },
            detail: 2,
          ),
          s.box(-3.6, 20.8, -4.2, 7.2, 1.3, 1.3, metal(c[1]), detail: 2),
          s.box(-0.9, 20.5, -4.35, 1.8, 1.9, 1.6, light(c[0]), detail: 2),
          s.box(
            -0.6,
            22.1,
            -4.05,
            1.2,
            4.4,
            1, //
            (side, x, y, w, h) => shade(c[2], (x + y) % 3 == 0 ? 0.7 : 1.1),
            detail: 2,
          ),
          s.box(-1, 26.4, -4.2, 2, 1.6, 1.3, metal(c[1]), detail: 2),
        ],
      ),
    ],
  ),
  Design(
    'twin_katanas',
    CosmeticSlot.back,
    names: [
      'Twin Katanas',
      "Dubbele katana's",
      'Katanas jumeaux',
      'Katanas gemelas',
      '双武士刀',
    ],
    looks: {
      'red': [0xFF8E2432, 0xFFE0B65C, 0xFFF3EDE2],
      'black': [0xFF2A2831, 0xFFC6CEDC, 0xFF8A63E0],
      'teal': [0xFF1F5F68, 0xFFE0B65C, 0xFF17222B],
    },
    build: (s, c) {
      CosmeticPart sword(double z, double lean) => CosmeticPart(
        bone: _body,
        pivot: const [0, 17, -3.5],
        turn: [0, 0, lean],
        cubes: [
          s.box(
            -0.75,
            4.5,
            z,
            1.5,
            15.5,
            0.9, //
            layered(
              metal(c[0]),
              (side, x, y, w, h) =>
                  y >= h - 2 || y == 7 || y == 9 ? shade(c[1], 1) : null,
            ),
            detail: 2,
          ),
          s.box(-1.5, 20, z - 0.3, 3, 0.6, 1.5, metal(c[1]), detail: 2),
          s.box(
            -0.6,
            20.6,
            z,
            1.2,
            5.8,
            0.9, //
            (side, x, y, w, h) =>
                shade((x + y) % 4 < 2 ? c[2] : c[0], y.isEven ? 1.05 : 0.86),
            detail: 2,
          ),
          s.box(-0.7, 26.3, z - 0.1, 1.4, 0.6, 1.1, metal(c[1]), detail: 2),
        ],
      );
      return [sword(-3.8, 40), sword(-4.8, -40)];
    },
  ),
  Design(
    'backpack',
    CosmeticSlot.back,
    names: ['Backpack', 'Rugzak', 'Sac à dos', 'Mochila', '背包'],
    looks: {
      'forest': [0xFF4F7A52, 0xFF7A4A2B, 0xFFC9A36B],
      'red': [0xFFB8404A, 0xFF4A3A34, 0xFF6C88B8],
      'blue': [0xFF3F6FA8, 0xFF3A3540, 0xFFE0A84E],
    },
    build: (s, c) {
      final canvas = cloth(c[0]);
      return [
        CosmeticPart(
          bone: _body,
          cubes: [
            s.box(-3.9, 12.2, -7, 7.8, 9, 4.4, canvas),
            s.box(
              -4.2,
              18.2,
              -7.4,
              8.4,
              3.4,
              4.9, //
              layered(
                cloth(shade(c[0], 1.1)),
                (side, x, y, w, h) =>
                    side == Side.back && y == h - 1 ? shade(c[0], 0.7) : null,
              ),
            ),
            for (final x in const [-2.6, 1.6]) ...[
              s.box(x, 16, -7.7, 1, 4.2, 0.4, cloth(c[1]), detail: 2),
              s.box(
                x - 0.1,
                16.8,
                -7.9,
                1.2,
                1,
                0.4, //
                metal(0xFFE0B65C),
                detail: 2,
              ),
            ],
            s.box(-2.8, 12.6, -8.1, 5.6, 3.6, 1.2, cloth(shade(c[0], 0.9))),
            s.box(
              -4.9,
              21.4,
              -6.7,
              9.8,
              2.9,
              2.9, //
              (side, x, y, w, h) {
                if (side == Side.left || side == Side.right) {
                  final ring = math.max(
                    (x - (w - 1) / 2).abs(),
                    (y - (h - 1) / 2).abs(),
                  );
                  return shade(c[2], ring.round().isEven ? 1.1 : 0.72);
                }
                return x == 3 || x == w - 4
                    ? shade(c[1], 1)
                    : cloth(c[2])(side, x, y, w, h);
              },
              detail: 1.5,
            ),
          ],
        ),
        ...s.pair(
          CosmeticPart(
            bone: _body,
            cubes: [
              s.box(
                2,
                13.4,
                -3,
                1.4,
                11,
                6, //
                only({
                  Side.front,
                  Side.back,
                  Side.top,
                  Side.left,
                  Side.right,
                }, cloth(c[1])),
                grow: 0.02,
              ),
              s.box(3.9, 12.6, -6.4, 1.3, 3.8, 3.2, cloth(shade(c[0], 0.85))),
            ],
          ),
        ),
      ];
    },
  ),
  Design(
    'guitar',
    CosmeticSlot.back,
    names: ['Guitar', 'Gitaar', 'Guitare', 'Guitarra', '吉他'],
    looks: {
      'sunburst': [0xFFD9822B, 0xFF5A2A16, 0xFFE8C088],
      'black': [0xFF2A2831, 0xFF17161C, 0xFFC6CEDC],
      'sky': [0xFF5FB3E8, 0xFF2B6FA8, 0xFFF3EDE2],
    },
    build: (s, c) {
      Paint wood({bool hole = false}) => (side, x, y, w, h) {
        if (side != Side.back) return shade(c[1], side == Side.top ? 1.2 : 1);
        final dx = (x + 0.5 - w / 2) / (w / 2),
            dy = (y + 0.5 - h / 2) / (h / 2);
        final far = math.max(dx.abs(), dy.abs());
        final corner = dx.abs() > 0.82 && dy.abs() > 0.78;
        if (corner) return shade(c[1], 0.9);
        if ((x + 0.5 - w / 2).abs() < 2 && (x.isEven)) {
          return shade(0xFFE8E4DC, 0.92);
        }
        final round = math.sqrt(dx * dx + dy * dy * 0.9);
        if (hole && round < 0.42) return shade(c[1], round < 0.32 ? 0.35 : 1.3);
        return mix(shade(c[0], 1.1), c[1], ((far - 0.45) * 1.5).clamp(0, 0.85));
      };
      return [
        CosmeticPart(
          bone: _body,
          pivot: const [0, 15, -3.6],
          turn: const [0, 0, -36],
          cubes: [
            s.box(-3.7, 5, -4.9, 7.4, 6.2, 1.5, wood(), detail: 2),
            s.box(-2.9, 11, -4.86, 5.8, 4.6, 1.42, wood(hole: true), detail: 2),
            s.box(-1.4, 7, -5.2, 2.8, 0.7, 0.4, cloth(c[1]), detail: 2),
            s.box(
              -0.75,
              15.4,
              -4.82,
              1.5,
              9.6,
              0.76, //
              (side, x, y, w, h) => side == Side.back && x == 1
                  ? shade(0xFFE8E4DC, 0.92)
                  : y % 4 == 3
                  ? shade(c[2], 0.95)
                  : shade(c[1], 0.95),
              detail: 2,
            ),
            s.box(-1.15, 24.8, -4.86, 2.3, 2.8, 0.74, cloth(c[1]), detail: 2),
            for (final y in const [25.2, 26.5])
              s.box(-1.7, y, -4.7, 3.4, 0.6, 0.4, metal(c[2]), detail: 2),
          ],
        ),
      ];
    },
  ),
  Design(
    'jetpack',
    CosmeticSlot.back,
    names: ['Jetpack', 'Jetpack', 'Jetpack', 'Mochila propulsora', '喷气背包'],
    looks: {
      'red': [0xFFC4404C, 0xFFD8DCE6, 0xFFFFB347],
      'white': [0xFFE8E6EE, 0xFF4A4757, 0xFF56C8F5],
      'black': [0xFF34323D, 0xFFE0B65C, 0xFFB06BFF],
    },
    build: (s, c) {
      Paint flame(double heat) => (side, x, y, w, h) {
        final middle = (x + 0.5 - w / 2).abs() / (w / 2);
        final reach = h * (1.02 - middle * 0.55) - noise(x, 0, side.index) * 2;
        if (!around.contains(side) || y > reach) return clear;
        return mix(0xFFFFFBE8, c[2], (y / h * 1.3 + heat).clamp(0, 1));
      };
      return [
        CosmeticPart(
          bone: _body,
          cubes: [s.box(-1, 14.5, -4.4, 2, 5, 1.8, metal(shade(c[1], 0.8)))],
        ),
        ...s.pair(
          CosmeticPart(
            bone: _body,
            cubes: [
              s.box(
                0.7,
                13.2,
                -6.2,
                3.4,
                8,
                3.4, //
                layered(
                  metal(c[0]),
                  (side, x, y, w, h) =>
                      around.contains(side) && (y == 2 || y == 10)
                      ? shade(c[1], 1)
                      : null,
                ),
                detail: 1.5,
              ),
              s.box(1.2, 21.2, -5.7, 2.4, 1.1, 2.4, metal(c[1]), detail: 1.5),
              s.box(1.2, 12, -5.7, 2.4, 1.2, 2.4, metal(c[1]), detail: 1.5),
              s.box(1.7, 13.4, -3, 1.3, 10.9, 6, cloth(shade(c[1], 0.55))),
            ],
            parts: [
              CosmeticPart(
                pivot: const [2.4, 12, -4.5],
                waves: [
                  wave(MotionAxis.py, 0.35, 0.21),
                  wave(MotionAxis.px, 0.12, 0.13),
                ],
                cubes: [
                  s.box(
                    1.5,
                    7.6,
                    -5.4,
                    1.8,
                    4.6,
                    1.8, //
                    flame(0.15),
                    detail: 2,
                    glow: true,
                  ),
                  s.box(
                    1.95,
                    9.4,
                    -4.95,
                    0.9,
                    2.8,
                    0.9, //
                    flame(-0.5),
                    detail: 2,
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
    'shield',
    CosmeticSlot.back,
    names: ['Kite Shield', 'Schild', 'Bouclier', 'Escudo', '鸢盾'],
    looks: {
      'steel': [0xFF3E5A8A, 0xFFC8D0DE, 0xFFF4EFE6],
      'royal': [0xFF9C2438, 0xFFE8B946, 0xFFFFF3D6],
      'moon': [0xFF3A315A, 0xFFB49DF5, 0xFFF0E8FF],
    },
    build: (s, c) => [
      // Diagonal leather carrying strap across the chest.
      CosmeticPart(
        bone: _body,
        cubes: [
          s.box(
            -4.2,
            12.6,
            2.42,
            8.4,
            11.4,
            0,
            (side, x, y, w, h) {
              final diag = (x / w * h - y).abs();
              if (diag > 1.7) return clear;
              final buckle =
                  (x - w * 0.45).abs() < 1.5 && (y - h * 0.45).abs() < 1.5;
              return buckle
                  ? metal(c[1])(side, x, y, w, h)
                  : cloth(0xFF5A3924)(side, x, y, w, h);
            },
            detail: 2,
          ),
        ],
      ),
      CosmeticPart(
        bone: _body,
        pivot: const [0, 17.5, -3.7],
        turn: const [0, 0, 14],
        cubes: [
          // Tapered heraldic kite shield body.
          s.box(
            -4.8,
            10.4,
            -4.4,
            9.6,
            12.8,
            0.9,
            (side, x, y, w, h) {
              final nx = (x + 0.5 - w / 2).abs() / (w / 2);
              final taper = y > h * 0.45
                  ? math.pow((y - h * 0.45) / (h * 0.55), 1.35)
                  : 0.0;
              if (side == Side.front || side == Side.back) {
                if (nx > 1.0 - taper) return clear;
                final rim = nx > 0.82 - taper || y < 2;
                if (rim) return metal(c[1])(side, x, y, w, h);
                if (side == Side.back) {
                  // Heraldic moon emblem in the center.
                  final moon = math.sqrt(
                    math.pow(x - w * 0.52, 2) + math.pow(y - h * 0.44, 2),
                  );
                  final bite = math.sqrt(
                    math.pow(x - w * 0.36, 2) + math.pow(y - h * 0.38, 2),
                  );
                  if (moon < 4.8 && bite >= 4.2) {
                    return shade(c[2], 1.08);
                  }
                }
                return cloth(c[0], grain: 0.06)(side, x, y, w, h);
              }
              if (side == Side.bottom) return clear;
              if (side == Side.top) return metal(c[1])(side, x, y, w, h);
              const sw = 19;
              return (sw - 1) / sw > 1.0 - taper
                  ? clear
                  : metal(c[1])(side, x, y, w, h);
            },
            detail: 2,
          ),
          // Raised metallic center boss.
          s.box(-1.1, 16.5, -4.85, 2.2, 2.2, 0.55, metal(c[1]), detail: 2),
        ],
      ),
    ],
  ),
  Design(
    'quiver',
    CosmeticSlot.back,
    names: ["Archer's Quiver", 'Pijlenkoker', 'Carquois', 'Carcaj', '箭袋'],
    looks: {
      'brown': [0xFF7A4A28, 0xFFD8A84E, 0xFFC93842],
      'forest': [0xFF3A6642, 0xFFC49E5A, 0xFFF4F1E6],
      'night': [0xFF2D2B38, 0xFF9B7CF0, 0xFF56D8FF],
    },
    build: (s, c) {
      Paint vane() => (side, px, py, w, h) {
        if (py == 0 && (px == 0 || px == w - 1)) return clear;
        return px == w ~/ 2
            ? shade(0xFFC49E68, 0.9)
            : shade(c[2], 1.05 - py * 0.06);
      };
      CosmeticPart arrow(double x, double z, double lean) => CosmeticPart(
        pivot: [x, 21.8, z],
        turn: [0, 0, lean],
        cubes: [
          // Wooden shaft.
          s.box(
            x - 0.22,
            21.6,
            z - 0.22,
            0.44,
            4.8,
            0.44,
            cloth(0xFFC49E68, grain: 0.04),
            detail: 2,
          ),
          // Feathered fletching vane (front-facing plane).
          s.box(x - 0.85, 24.5, z, 1.7, 2.1, 0, vane(), detail: 2),
        ],
        parts: [
          // Crossed perpendicular fletching vane.
          CosmeticPart(
            pivot: [x, 25.5, z],
            turn: const [0, 90, 0],
            cubes: [
              s.box(x - 0.85, 24.5, z, 1.7, 2.1, 0, vane(), detail: 2),
            ],
          ),
        ],
      );
      return [
        // Diagonal leather shoulder strap.
        CosmeticPart(
          bone: _body,
          cubes: [
            s.box(
              -4.2,
              12.6,
              2.42,
              8.4,
              11.4,
              0,
              (side, x, y, w, h) {
                final diag = ((w - 1 - x) / w * h - y).abs();
                if (diag > 1.6) return clear;
                return cloth(shade(c[0], 0.78))(side, x, y, w, h);
              },
              detail: 2,
            ),
          ],
        ),
        CosmeticPart(
          bone: _body,
          pivot: const [0, 17.4, -4.2],
          turn: const [0, 0, -28],
          cubes: [
            // Leather quiver body with metallic bands.
            s.box(
              -1.9,
              10.2,
              -5.6,
              3.8,
              12.0,
              3.0,
              layered(cloth(c[0], grain: 0.09), (side, x, y, w, h) {
                if (!around.contains(side)) return null;
                if (y == 2 || y == h - 3 || y == h ~/ 2) {
                  return metal(c[1])(side, x, y, w, h);
                }
                return null;
              }),
              detail: 1.5,
            ),
            // Reinforced leather mouth rim.
            s.box(
              -2.2,
              21.4,
              -5.9,
              4.4,
              1.2,
              3.6,
              cloth(shade(c[0], 0.75)),
              detail: 1.5,
            ),
            // Metal bottom cap.
            s.box(-1.6, 9.5, -5.3, 3.2, 0.9, 2.4, metal(c[1]), detail: 1.5),
          ],
          parts: [
            arrow(-0.9, -4.4, 9),
            arrow(0.1, -3.7, 2),
            arrow(0.9, -4.6, -8),
            arrow(-0.2, -5.0, -4),
          ],
        ),
      ];
    },
  ),
  Design(
    'angel_wings',
    CosmeticSlot.wings,
    names: [
      'Angel Wings',
      'Engelenvleugels',
      "Ailes d'ange",
      'Alas de ángel',
      '天使之翼',
    ],
    looks: {
      'white': [0xFFF6F3FA, 0xFFC9D6F2],
      'black': [0xFF3B3846, 0xFF17151D],
      'gold': [0xFFFFF1CF, 0xFFE8AE42],
    },
    build: (s, c) => s.pair(
      _wing(s, width: 19, height: 20, bottom: 5, paint: _feathers(c[0], c[1])),
    ),
  ),
  Design(
    'dragon_wings',
    CosmeticSlot.wings,
    names: [
      'Dragon Wings',
      'Drakenvleugels',
      'Ailes de dragon',
      'Alas de dragón',
      '巨龙之翼',
    ],
    looks: {
      'red': [0xFF7A1F2B, 0xFFD8503F],
      'obsidian': [0xFF2A2433, 0xFF6A4AA8],
      'emerald': [0xFF1F4D3A, 0xFF4FB878],
    },
    build: (s, c) => s.pair(
      _wing(
        s,
        width: 19,
        height: 18,
        bottom: 8,
        flap: 13,
        every: 2.2,
        paint: _membrane(c[0], c[1]),
      ),
    ),
  ),
  Design(
    'butterfly_wings',
    CosmeticSlot.wings,
    names: [
      'Butterfly Wings',
      'Vlindervleugels',
      'Ailes de papillon',
      'Alas de mariposa',
      '蝴蝶之翼',
    ],
    translucent: true,
    looks: {
      'monarch': [0xFFF08A24, 0xFF2A1A14, 0xFFFFD27A],
      'morpho': [0xFF2F8CF0, 0xFF101A33, 0xFF8FE9FF],
      'fairy': [0xFFE59AF0, 0xFF7A4AB8, 0xFFFFE3FF],
    },
    build: (s, c) => s.pair(
      _wing(
        s,
        width: 15,
        height: 18,
        bottom: 6,
        flap: 20,
        every: 1.5,
        paint: _butterfly(c),
      ),
    ),
  ),
  Design(
    'crystal_wings',
    CosmeticSlot.wings,
    names: [
      'Crystal Wings',
      'Kristalvleugels',
      'Ailes de cristal',
      'Alas de cristal',
      '水晶之翼',
    ],
    looks: {
      'ice': [0xFF7FDCFF, 0xFFEAFBFF],
      'amethyst': [0xFFA66BF0, 0xFFF0DDFF],
      'ember': [0xFFFF7A3D, 0xFFFFE9B0],
    },
    build: (s, c) {
      const shards = [
        (16.0, 13.0, 2.2, 72.0),
        (15.0, 14.5, 2.4, 96.0),
        (12.0, 13.0, 2.2, 120.0),
        (8.5, 10.5, 1.9, 144.0),
      ];
      return s.pair(
        CosmeticPart(
          bone: _body,
          pivot: const [0.8, 19, -3.2],
          turn: const [0, 30, 0],
          waves: [wave(MotionAxis.ry, 9, 3)],
          parts: [
            for (final (i, (reach, length, wide, angle)) in shards.indexed)
              CosmeticPart(
                pivot: const [1, 19, -3.2],
                turn: [0, 0, -angle],
                waves: [wave(MotionAxis.py, 0.4, 2.4, i * 0.2)],
                cubes: [
                  s.box(
                    1 - wide / 2,
                    19 + reach - length + 1.5,
                    -3.7 + (i - 1.5) * 0.06, //
                    wide,
                    length,
                    1,
                    (side, x, y, w, h) {
                      final middle = (x + 0.5 - w / 2).abs();
                      final end = math.min(y * 0.6, (h - 1 - y) * 1.6);
                      final flat = side == Side.front || side == Side.back;
                      if (flat && middle > end + 0.6) return clear;
                      if (!flat && end < (side == Side.top || side == Side.bottom ? double.infinity : ((wide * 2).round() - 1) / 2 - 0.6)) {
                        return clear;
                      }
                      final cut = x > w / 2 ? 0.86 : 1.18;
                      return shade(mix(c[1], c[0], y / h * 1.1), cut);
                    },
                    detail: 2,
                    glow: true,
                  ),
                ],
              ),
          ],
        ),
      );
    },
  ),
  Design(
    'mechanical_wings',
    CosmeticSlot.wings,
    names: [
      'Clockwork Wings',
      'Uurwerkvleugels',
      'Ailes mécaniques',
      'Alas mecánicas',
      '发条之翼',
    ],
    looks: {
      'brass': [0xFFD49E42, 0xFF5A422C, 0xFF66E6FF],
      'chrome': [0xFFC8D2E2, 0xFF3E4556, 0xFFFF6E42],
      'cyber': [0xFF2C2A3B, 0xFF504B66, 0xFFB46BFF],
    },
    build: (s, c) {
      const blades = [
        (16.0, 14.5, 2.0, 68.0),
        (15.5, 14.0, 1.9, 88.0),
        (13.5, 12.5, 1.8, 108.0),
        (11.0, 10.5, 1.7, 128.0),
        (8.0, 8.5, 1.6, 148.0),
      ];
      return [
        // Central metallic spine harness with glowing power core.
        CosmeticPart(
          bone: _body,
          cubes: [
            s.box(-2.0, 15.6, -4.1, 4.0, 6.2, 1.8, metal(c[1]), detail: 1.5),
            s.box(
              -1.1,
              17.6,
              -4.4,
              2.2,
              2.2,
              0.5,
              light(c[2]),
              detail: 2,
              glow: true,
            ),
          ],
        ),
        ...s.pair(
          CosmeticPart(
            bone: _body,
            pivot: const [1.4, 19.6, -3.6],
            turn: const [0, 26, 0],
            waves: [wave(MotionAxis.ry, 8, 3.2)],
            cubes: [
              // Compact upper wing strut connecting spine to the gear joint.
              s.box(1.0, 19.0, -4.1, 4.4, 1.5, 1.0, metal(c[0]), detail: 1.5),
            ],
            parts: [
              // Rocking clockwork gear at the wing joint.
              CosmeticPart(
                pivot: const [4.4, 19.6, -4.3],
                waves: [wave(MotionAxis.rz, 45, 3.2)],
                cubes: [
                  s.box(
                    2.6,
                    17.8,
                    -4.55,
                    3.6,
                    3.6,
                    0.5,
                    (side, x, y, w, h) {
                      int? gearAt(int gx, int gy) {
                        const gw = 7, gh = 7;
                        final dx = gx + 0.5 - gw / 2, dy = gy + 0.5 - gh / 2;
                        final r = math.sqrt(dx * dx + dy * dy);
                        if (r < 1.1) return shade(c[2], 1.2);
                        if (r > gw * 0.48) return null;
                        final tooth = (math.atan2(dy, dx) * 4 / math.pi)
                            .round()
                            .isEven;
                        if (r > gw * 0.36 && !tooth) return null;
                        return metal(c[0])(Side.front, gx, gy, gw, gh);
                      }

                      final pixel = switch (side) {
                        Side.front => gearAt(x, y),
                        Side.back => gearAt(w - 1 - x, y),
                        Side.top => gearAt(x, 0),
                        Side.bottom => gearAt(x, 6),
                        Side.right => gearAt(0, y),
                        Side.left => gearAt(6, y),
                      };
                      return pixel ?? clear;
                    },
                    detail: 2,
                  ),
                ],
              ),
              for (final (i, (reach, length, wide, angle)) in blades.indexed)
                CosmeticPart(
                  pivot: const [3.0, 19.4, -3.6],
                  turn: [0, 0, -angle],
                  waves: [wave(MotionAxis.rz, 2.5, 3.2, i * 0.08)],
                  cubes: [
                    // Beveled metallic feather blade.
                    s.box(
                      3.0 - wide / 2,
                      19.4 + reach - length,
                      -4.0 + (i - 2) * 0.07,
                      wide,
                      length,
                      0.7,
                      (side, x, y, w, h) {
                        final mid = (x + 0.5 - w / 2).abs();
                        final bw = (wide * 2).round();
                        if (side == Side.front || side == Side.back) {
                          if (y < 3 && mid > y * 0.6 + 0.5) return clear;
                        } else if (side == Side.top) {
                          if (mid > 0.5) return clear;
                        } else if (side == Side.left || side == Side.right) {
                          if (y < 3 && (bw - 1) / 2 > y * 0.6 + 0.5) {
                            return clear;
                          }
                        }
                        return side == Side.front || side == Side.back
                            ? (mid < 0.7
                                  ? metal(c[1])(side, x, y, w, h)
                                  : metal(c[0])(side, x, y, w, h))
                            : metal(c[0])(side, x, y, w, h);
                      },
                      detail: 2,
                    ),
                    // Glowing energy strip along each pinion.
                    s.box(
                      2.75,
                      19.4 + reach - length * 0.72,
                      -4.11 + (i - 2) * 0.07,
                      0.5,
                      length * 0.52,
                      0.92,
                      light(c[2]),
                      detail: 2,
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
    'bat_wings',
    CosmeticSlot.wings,
    names: [
      'Bat Wings',
      'Vleermuisvleugels',
      'Ailes de chauve-souris',
      'Alas de murciélago',
      '蝙蝠之翼',
    ],
    looks: {
      'black': [0xFF1F1C26, 0xFF3E354D],
      'crimson': [0xFF2B1C24, 0xFF9E263B],
      'violet': [0xFF261E38, 0xFF7B4EC4],
    },
    build: (s, c) => s.pair(
      _wing(
        s,
        width: 17,
        height: 15,
        bottom: 9,
        sweep: 30,
        flap: 16,
        every: 1.7,
        paint: _batMembrane(c[0], c[1]),
      ),
    ),
  ),
  Design(
    'cat_tail',
    CosmeticSlot.tail,
    names: ['Cat Tail', 'Kattenstaart', 'Queue de chat', 'Cola de gato', '猫尾巴'],
    looks: {
      'black': [0xFF35323E, 0xFF35323E],
      'white': [0xFFF1EDF2, 0xFFF1EDF2],
      'orange': [0xFFE08A3C, 0xFFF7E3CE],
      'grey': [0xFF8A8C9B, 0xFFEDEBF0],
    },
    build: (s, c) => [
      _tail(
        s,
        const [1.9, 1.8, 1.7, 1.6, 1.4],
        3.2,
        const [58, 22, 30, 34, 26],
        (i) => layered(
          fur(i == 4 ? c[1] : c[0]),
          (side, x, y, w, h) =>
              c[0] != c[1] && i < 4 && y == 2 ? shade(c[0], 0.72) : null,
        ),
        sway: 9,
      ),
    ],
  ),
  Design(
    'fox_tail',
    CosmeticSlot.tail,
    names: [
      'Fox Tail',
      'Vossenstaart',
      'Queue de renard',
      'Cola de zorro',
      '狐狸尾巴',
    ],
    looks: {
      'red': [0xFFE07A35, 0xFFFBF3EA],
      'arctic': [0xFFE4E8F2, 0xFFFFFFFF],
      'night': [0xFF3D3850, 0xFFB49DF5],
    },
    build: (s, c) => [
      _tail(
        s,
        const [2.2, 3.4, 4.2, 4, 2.6],
        3,
        const [50, 14, 16, 22, 22],
        (i) => layered(
          fur(i >= 3 ? c[1] : c[0], seed: i),
          (side, x, y, w, h) =>
              i == 2 &&
                  around.contains(side) &&
                  y >= h - 1 - (noise(x, i) * 2).round()
              ? shade(c[1], 0.95)
              : null,
        ),
        sway: 7,
      ),
    ],
  ),
  Design(
    'dragon_tail',
    CosmeticSlot.tail,
    names: [
      'Dragon Tail',
      'Drakenstaart',
      'Queue de dragon',
      'Cola de dragón',
      '龙尾巴',
    ],
    looks: {
      'red': [0xFFB5323C, 0xFFF0C08A],
      'obsidian': [0xFF3B3150, 0xFFA66BF0],
      'emerald': [0xFF2F7A56, 0xFFE6E08A],
    },
    build: (s, c) => [
      _tail(
        s,
        const [3.6, 3, 2.4, 1.8, 1.2],
        3.4,
        const [42, 12, 14, 18, 16],
        (i) => (side, x, y, w, h) {
          // Scales on top, a belly of plates below.
          if (side == Side.front) return shade(c[1], y.isOdd ? 0.82 : 1.05);
          final scale = (x + y ~/ 2 % 2 + y) % 3 == 0;
          return shade(c[0], (scale ? 0.8 : 1.06) - y / h * 0.08);
        },
        sway: 6,
        extra: (i, top, w) => [
          s.box(
            -0.35,
            top - 2.6,
            _tailBase[2] - w / 2 - 1.3,
            0.7,
            1.7,
            1.5, //
            cloth(c[1]),
            detail: 2,
          ),
        ],
      ),
    ],
  ),
  Design(
    'demon_tail',
    CosmeticSlot.tail,
    names: [
      'Spade Tail',
      'Schoppenstaart',
      'Queue pointue',
      'Cola en pica',
      '恶魔尾巴',
    ],
    looks: {
      'crimson': [0xFFB82B3A, 0xFF5A1624],
      'obsidian': [0xFF2D273A, 0xFF8A5AE0],
      'violet': [0xFF7B45C4, 0xFFE8A0FF],
    },
    build: (s, c) => [
      _tail(
        s,
        const [1.4, 1.3, 1.2, 1.1, 1.0, 0.9],
        2.7,
        const [52, 24, 28, 32, 26, 20],
        (i) => cloth(mix(c[0], c[1], i / 8), grain: 0.05),
        sway: 11,
        extra: (i, top, w) => [
          if (i == 5)
            // Sculpted 3D spade / arrow tip.
            s.box(
              -2.2,
              top - 5.5,
              _tailBase[2],
              4.4,
              3.5,
              0,
              (side, x, y, w, h) {
                final nx = (x + 0.5 - w / 2).abs() / (w / 2);
                final ny = y / (h - 1);
                // Heart-like lobes at the base (ny ~ 0.25), tapering to a sharp point at ny = 1.
                final width = ny < 0.28
                    ? 0.45 + ny * 2.0
                    : (1.0 - ny) / 0.72;
                if (nx > width) return clear;
                if (ny < 0.16 && nx < 0.22) return clear;
                return shade(
                  mix(c[0], c[1], nx * 0.45),
                  1.16 - ny * 0.24,
                );
              },
              detail: 2.5,
            ),
        ],
      ),
    ],
  ),
  Design(
    'bunny_tail',
    CosmeticSlot.tail,
    names: [
      'Bunny Tail',
      'Konijnenstaart',
      'Queue de lapin',
      'Cola de conejo',
      '兔子尾巴',
    ],
    looks: {
      'white': [0xFFF6F3F8, 0xFFE8DFE8],
      'pink': [0xFFF5B8CE, 0xFFFFE8F2],
      'brown': [0xFFA67B5B, 0xFFF2E2D0],
    },
    build: (s, c) => [
      CosmeticPart(
        bone: _body,
        pivot: const [0, 12.8, -2.2],
        waves: [
          wave(MotionAxis.rz, 6, 1.8),
          wave(MotionAxis.rx, 4, 2.3),
        ],
        cubes: [
          s.box(-2.2, 10.6, -5.5, 4.4, 4.4, 3.5, fur(c[0]), detail: 1.5),
          s.box(
            -2.7,
            11.2,
            -5.0,
            5.4,
            3.2,
            2.5,
            fur(shade(c[0], 1.03)),
            detail: 1.5,
          ),
          s.box(
            -1.6,
            10.1,
            -4.96,
            3.2,
            5.4,
            2.42,
            fur(shade(c[0], 1.02)),
            detail: 1.5,
          ),
          s.box(-1.6, 11.2, -6.1, 3.2, 3.2, 1.1, fur(c[1]), detail: 1.5),
        ],
      ),
    ],
  ),
  Design(
    'owl',
    CosmeticSlot.shoulder,
    names: ['Little Owl', 'Uiltje', 'Petite chouette', 'Búho pequeño', '小猫头鹰'],
    looks: {
      'brown': [0xFF8A5E3C, 0xFFE9D3B0, 0xFFF0A93A],
      'snowy': [0xFFF0EEF4, 0xFFFFFFFF, 0xFFF5C542],
      'midnight': [0xFF4A4670, 0xFFC9BFF2, 0xFF8FE9FF],
    },
    build: (s, c) => [
      CosmeticPart(
        bone: _body,
        waves: [wave(MotionAxis.py, 0.12, 2.6)],
        cubes: [
          s.box(
            4.6,
            24.3,
            -1.5,
            3.2,
            3.4,
            3, //
            layered(
              fur(c[0]),
              (side, x, y, w, h) =>
                  side == Side.front && x > 0 && x < w - 1 && y > 0
                  ? shade(c[1], (x + y).isEven ? 1.02 : 0.84)
                  : null,
            ),
            detail: 2,
          ),
          s.box(
            4.2,
            24.7,
            -1.1,
            0.5,
            2.6,
            2.4,
            fur(shade(c[0], 0.8)),
            detail: 2,
          ),
          s.box(
            7.7,
            24.7,
            -1.1,
            0.5,
            2.6,
            2.4,
            fur(shade(c[0], 0.8)),
            detail: 2,
          ),
          s.box(5.1, 23.9, 0.2, 0.7, 0.5, 1.1, cloth(c[2]), detail: 2),
          s.box(6.6, 23.9, 0.2, 0.7, 0.5, 1.1, cloth(c[2]), detail: 2),
        ],
        parts: [
          CosmeticPart(
            pivot: const [6.2, 27.6, 0],
            waves: [
              wave(MotionAxis.ry, 24, 6.4),
              wave(MotionAxis.rz, 6, 4.3, 0.2),
            ],
            cubes: [
              s.box(
                4.4,
                27.6,
                -1.7,
                3.6,
                3,
                3.4, //
                layered(fur(c[0]), (side, x, y, w, h) {
                  if (side != Side.front) return null;
                  return drawing(
                    const [
                      '.......',
                      '.oo.oo.',
                      'o#o.o#o',
                      'oooboob',
                      '.oo.oo.',
                      '.......',
                    ],
                    {'o': c[1], '#': 0xFF1C1922, 'b': c[1]},
                    x,
                    y,
                  );
                }),
                detail: 2,
              ),
              s.box(5.9, 28.2, 1.6, 0.6, 0.8, 0.7, cloth(c[2]), detail: 2),
              s.box(4.44, 30.5, -0.4, 0.8, 0.9, 0.8, fur(c[0]), detail: 2),
              s.box(7.16, 30.5, -0.4, 0.8, 0.9, 0.8, fur(c[0]), detail: 2),
            ],
          ),
        ],
      ),
    ],
  ),
  Design(
    'jelly',
    CosmeticSlot.shoulder,
    names: [
      'Jelly Buddy',
      'Gelvriendje',
      'Copain gelée',
      'Amigo gelatina',
      '果冻伙伴',
    ],
    translucent: true,
    looks: {
      'mint': [0xFF6FE0A8, 0xFF2C8F64],
      'pink': [0xFFFF9EC8, 0xFFC24A86],
      'blue': [0xFF7FC4FF, 0xFF2F6FC4],
    },
    build: (s, c) => [
      CosmeticPart(
        bone: _body,
        pivot: const [6.2, 24.2, 0],
        waves: [
          wave(MotionAxis.py, 0.35, 1.4),
          wave(MotionAxis.rz, 5, 2.8),
          wave(MotionAxis.ry, 9, 5),
        ],
        cubes: [
          s.box(
            5,
            24.9,
            -1.2,
            2.4,
            2.2,
            2.4, //
            layered((side, x, y, w, h) => shade(c[1], 1.1 - y * 0.06), (
              side,
              x,
              y,
              w,
              h,
            ) {
              if (side != Side.front) return null;
              if (y == 1 && (x == 0 || x == w - 1)) return 0xFF1C1922;
              return y == 3 && x > 0 && x < w - 1 ? 0xFF1C1922 : null;
            }),
            detail: 2,
          ),
          s.box(
            4.3,
            24.2,
            -1.9,
            3.8,
            3.6,
            3.8, //
            (side, x, y, w, h) {
              final rim = x == 0 || y == 0 || x == w - 1 || y == h - 1;
              final shine = side != Side.bottom && x == 2 && (y == 2 || y == 3);
              return shine
                  ? faded(0xFFFFFF, 230)
                  : faded(shade(c[0], rim ? 1.1 : 1), rim ? 190 : 120);
            },
            detail: 2,
          ),
        ],
      ),
    ],
  ),
  Design(
    'pauldrons',
    CosmeticSlot.shoulder,
    names: ['Pauldrons', 'Schouderplaten', 'Épaulières', 'Hombreras', '肩甲'],
    looks: {
      'steel': [0xFFAFB8CA, 0xFFE0B65C],
      'gold': [0xFFE8B23F, 0xFF8E2432],
      'obsidian': [0xFF3A3350, 0xFFB06BFF],
    },
    build: (s, c) => s.pair(
      CosmeticPart(
        bone: AvatarBone.leftArm,
        cubes: [
          s.box(4, 20.4, -2, 4, 2, 4, metal(shade(c[0], 0.85)), grow: 0.85),
          s.box(
            4,
            22,
            -2,
            4,
            2.2,
            4, //
            layered(
              metal(c[0]),
              (side, x, y, w, h) => around.contains(side) && y == h - 1
                  ? shade(c[1], 1.05)
                  : null,
            ),
            grow: 1.15,
          ),
          s.box(5.2, 25.2, -2.2, 1.6, 1, 4.4, metal(c[1])),
        ],
        parts: [
          CosmeticPart(
            pivot: const [8, 24.6, 0],
            turn: const [0, 0, -42],
            cubes: [
              s.box(7.3, 24.6, -0.7, 1.4, 2, 1.4, metal(c[1]), detail: 1.5),
              s.box(
                7.65,
                26.4,
                -0.35,
                0.7,
                1.4,
                0.7, //
                metal(shade(c[1], 1.2)),
                detail: 1.5,
              ),
            ],
          ),
        ],
      ),
    ),
  ),
  Design(
    'parrot',
    CosmeticSlot.shoulder,
    names: ['Little Parrot', 'Papegaaitje', 'Petit perroquet', 'Lorito', '小鹦鹉'],
    looks: {
      'scarlet': [0xFFD9323B, 0xFFF0C238, 0xFF2B6EC9],
      'macaw': [0xFF2B8AD9, 0xFFF5C838, 0xFF244C8A],
      'cockatiel': [0xFFF2E6A0, 0xFFDCD6CC, 0xFFF07A5A],
    },
    build: (s, c) => [
      CosmeticPart(
        bone: _body,
        waves: [wave(MotionAxis.py, 0.14, 2.2)],
        cubes: [
          // Plump colorful torso.
          s.box(
            4.8,
            24.4,
            -1.5,
            2.8,
            3.6,
            2.9,
            layered(
              fur(c[0]),
              (side, x, y, w, h) => side == Side.front && y >= h - 3
                  ? shade(c[1], 1.02)
                  : null,
            ),
            detail: 2,
          ),
          // Folded vibrant wings on both sides.
          s.box(
            4.3,
            24.6,
            -1.2,
            0.6,
            3.1,
            2.5,
            (side, x, y, w, h) =>
                fur(y < 2 ? c[0] : (y < 4 ? c[1] : c[2]))(side, x, y, w, h),
            detail: 2,
          ),
          s.box(
            7.5,
            24.6,
            -1.2,
            0.6,
            3.1,
            2.5,
            (side, x, y, w, h) =>
                fur(y < 2 ? c[0] : (y < 4 ? c[1] : c[2]))(side, x, y, w, h),
            detail: 2,
          ),
          // Little gripping claws.
          s.box(5.2, 23.9, 0.1, 0.6, 0.6, 1.0, cloth(0xFF423C38), detail: 2),
          s.box(6.6, 23.9, 0.1, 0.6, 0.6, 1.0, cloth(0xFF423C38), detail: 2),
        ],
        parts: [
          // Bobbing head with white cheek patches, curved beak & crest feathers.
          CosmeticPart(
            pivot: const [6.2, 27.9, 0.1],
            waves: [
              wave(MotionAxis.ry, 22, 5.2),
              wave(MotionAxis.rx, 7, 2.6, 0.15),
            ],
            cubes: [
              s.box(
                4.9,
                27.9,
                -1.26,
                2.6,
                2.5,
                2.7,
                layered(fur(c[0]), (side, x, y, w, h) {
                  if (side == Side.left || side == Side.right) {
                    if (y >= 1 && y <= 3 && x >= 1 && x <= 3) {
                      return (x == 2 && y == 2) ? 0xFF1A1820 : 0xFFF5F2F0;
                    }
                  }
                  return null;
                }),
                detail: 2,
              ),
              // Curved upper and lower beak.
              s.box(
                5.75,
                28.5,
                1.35,
                0.9,
                0.9,
                1.1,
                cloth(0xFF3E3836),
                detail: 2,
              ),
              s.box(
                5.85,
                27.95,
                1.85,
                0.7,
                0.7,
                0.65,
                cloth(0xFF282424),
                detail: 2,
              ),
              // Head crest feathers.
              s.box(
                5.9,
                30.3,
                -0.8,
                0.6,
                1.5,
                1.8,
                (side, x, y, w, h) =>
                    fur(y == 0 ? c[2] : c[1])(side, x, y, w, h),
                detail: 2,
              ),
            ],
          ),
          // Long wagging tail feathers.
          CosmeticPart(
            pivot: const [6.2, 24.8, -1.5],
            turn: const [22, 0, 0],
            waves: [wave(MotionAxis.rx, 8, 2.3)],
            cubes: [
              s.box(
                5.36,
                19.6,
                -2.0,
                1.56,
                5.2,
                0.6,
                (side, x, y, w, h) =>
                    fur(y > h - 4 ? c[2] : c[0])(side, x, y, w, h),
                detail: 2,
              ),
            ],
          ),
        ],
      ),
    ],
  ),
  Design(
    'ghost',
    CosmeticSlot.pet,
    names: ['Ghost', 'Spookje', 'Fantôme', 'Fantasma', '小幽灵'],
    translucent: true,
    looks: {
      'white': [0xFFF4F2FF, 0xFFF59AB5],
      'mint': [0xFFC6F7DF, 0xFFF59AB5],
      'violet': [0xFFD8C9FF, 0xFFFF9EC8],
    },
    build: (s, c) => [
      CosmeticPart(
        bone: AvatarBone.root,
        pivot: const [-12.5, 25, -1],
        waves: [
          wave(MotionAxis.py, 1.3, 3.4),
          wave(MotionAxis.px, 0.6, 5.1),
          wave(MotionAxis.ry, 14, 6.8),
        ],
        cubes: [
          s.box(
            -15,
            21,
            -3.5,
            5,
            7,
            5, //
            (side, x, y, w, h) {
              if (around.contains(side) && y >= h - 3) {
                final gap = [0, 2, 3, 1, 0, 0, 2, 3, 1, 0][x % 10];
                if (h - 1 - y < gap) return clear;
              }
              if (side == Side.bottom) return clear;
              if (side == Side.front) {
                final eye =
                    (x == 2 || x == 3 || x == 6 || x == 7) && y > 3 && y < 7;
                if (eye) return 0xFF2A2638;
                if ((x == 1 || x == 8) && y == 7) return faded(c[1], 235);
                if ((x == 4 || x == 5) && y == 8) return 0xFF2A2638;
              }
              return faded(shade(c[0], 1.05 - y / h * 0.1), 222);
            },
            detail: 2,
          ),
        ],
        parts: [
          for (final (x, at) in const [(-15.9, 0.0), (-10.1, 0.5)])
            CosmeticPart(
              pivot: [x + 0.5, 25, -0.4],
              waves: [wave(MotionAxis.rx, 18, 1.7, at)],
              cubes: [
                s.box(
                  x,
                  23.2,
                  -0.6,
                  1.1,
                  2,
                  1.4, //
                  (side, x, y, w, h) => faded(shade(c[0], 0.98), 225),
                  detail: 2,
                ),
              ],
            ),
        ],
      ),
    ],
  ),
  Design(
    'drone',
    CosmeticSlot.pet,
    names: [
      'Pocket Drone',
      'Zakdrone',
      'Drone de poche',
      'Dron de bolsillo',
      '口袋无人机',
    ],
    looks: {
      'white': [0xFFE8E6EE, 0xFF56C8F5, 0xFF4A4757],
      'black': [0xFF35333E, 0xFFFF5A6A, 0xFF8A8794],
      'yellow': [0xFFF2C230, 0xFF45E58E, 0xFF3A3540],
    },
    build: (s, c) => [
      CosmeticPart(
        bone: AvatarBone.root,
        pivot: const [-12.5, 27, -1],
        waves: [
          wave(MotionAxis.py, 0.9, 2.3),
          wave(MotionAxis.rz, 4, 3.1),
          wave(MotionAxis.ry, 16, 7.3),
        ],
        cubes: [
          s.box(-15, 25, -3.5, 5, 3.4, 5, metal(c[0]), detail: 2),
          s.box(-14.4, 25.6, 1.4, 3.8, 2.2, 0.4, cloth(0xFF1C1A24), detail: 2),
          s.box(
            -13.3,
            26.1,
            1.7,
            1.6,
            1.2,
            0.3, //
            light(c[1]),
            detail: 2,
            glow: true,
          ),
          s.box(-13.9, 24.4, -2.4, 2.8, 0.7, 2.8, metal(c[2]), detail: 2),
          s.box(-12.7, 28.4, -1.2, 0.4, 1.4, 0.4, metal(c[2]), detail: 2),
          s.box(
            -12.9,
            29.6,
            -1.4,
            0.8,
            0.8,
            0.8, //
            light(c[1]),
            detail: 2,
            glow: true,
          ),
        ],
        parts: [
          for (final x in const [-17.4, -7.6]) ...[
            CosmeticPart(
              cubes: [
                s.box(
                  x < -12 ? -17.6 : -10,
                  27.05,
                  -1.26,
                  2.6,
                  0.56,
                  0.62, //
                  metal(c[2]),
                  detail: 2,
                ),
                s.box(x - 0.4, 27, -1.4, 0.8, 1.4, 0.8, metal(c[0]), detail: 2),
              ],
            ),
            CosmeticPart(
              pivot: [x, 28.6, -1],
              spin: 1100,
              cubes: [s.box(x - 2.4, 28.5, -1.3, 4.8, 0.2, 0.6, metal(c[2]))],
            ),
          ],
        ],
      ),
    ],
  ),
  Design(
    'little_cloud',
    CosmeticSlot.pet,
    names: ['Little Cloud', 'Wolkje', 'Petit nuage', 'Nubecita', '小云朵'],
    looks: {
      'fair': [0xFFF7F8FD, 0xFFFFD95E],
      'storm': [0xFF6A7088, 0xFFFFE45E],
      'sunset': [0xFFFFC2B0, 0xFFFFF0B8],
    },
    build: (s, c) {
      Paint puff({bool round = false}) => (side, x, y, w, h) {
        final corner =
            round && (x == 0 || x == w - 1) && (y == 0 || y == h - 1);
        if (corner) return clear;
        return shade(c[0], side == Side.bottom ? 0.7 : 1.08 - y / h * 0.24);
      };
      return [
        CosmeticPart(
          bone: AvatarBone.root,
          pivot: const [0, 41, 0],
          waves: [wave(MotionAxis.py, 0.6, 3.8), wave(MotionAxis.px, 0.8, 7)],
          cubes: [
            s.box(-6.5, 38.6, -3, 13, 3.2, 6, puff()),
            s.box(-4, 40.6, -3.6, 6.4, 3.6, 6.4, puff(round: true)),
            s.box(1.2, 40.2, -2.4, 4.2, 2.8, 5, puff()),
            s.box(-7.8, 39, -1.8, 3, 2.2, 4, puff()),
          ],
          parts: [
            CosmeticPart(
              pivot: const [2, 38.6, 0],
              waves: [wave(MotionAxis.rz, 9, 1.9)],
              cubes: [
                s.box(
                  0.6,
                  34.4,
                  0,
                  3,
                  4.4,
                  0, //
                  (side, x, y, w, h) =>
                      drawing(
                        const [
                          '...##.',
                          '..##..',
                          '.##...',
                          '.####.',
                          '...##.',
                          '..##..',
                          '..#...',
                          '.#....',
                          '.#....',
                        ],
                        {'#': shade(c[1], 1.2 - y * 0.05)},
                        x,
                        y,
                      ) ??
                      clear,
                  detail: 2,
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
    'baby_dragon',
    CosmeticSlot.pet,
    names: ['Baby Dragon', 'Babydraak', 'Bébé dragon', 'Dragoncito', '小龙宝宝'],
    looks: {
      'red': [0xFFCF4348, 0xFFF7CFA0, 0xFF7A1F2B],
      'green': [0xFF58AE6C, 0xFFEFE9A8, 0xFF2A6340],
      'violet': [0xFF8A63E0, 0xFFE3D2FF, 0xFF4A2F8C],
    },
    build: (s, c) {
      final scales = cloth(c[0], grain: 0.09);
      Paint belly() => layered(
        scales,
        (side, x, y, w, h) => side == Side.front && x > 0 && x < w - 1 && y > 1
            ? shade(c[1], y.isOdd ? 0.85 : 1.02)
            : null,
      );
      return [
        CosmeticPart(
          bone: AvatarBone.root,
          pivot: const [-12.5, 25, -1],
          waves: [wave(MotionAxis.py, 1.1, 0.9), wave(MotionAxis.ry, 12, 6.1)],
          cubes: [
            s.box(-14.1, 23, -2.4, 3.2, 3.8, 3, belly(), detail: 2),
            s.box(-14, 21.9, -1.7, 1, 1.2, 1.4, scales, detail: 2),
            s.box(-12, 21.9, -1.7, 1, 1.2, 1.4, scales, detail: 2),
          ],
          parts: [
            CosmeticPart(
              pivot: const [-12.5, 26.8, -0.6],
              waves: [wave(MotionAxis.rx, 5, 2.4), wave(MotionAxis.rz, 5, 3.7)],
              cubes: [
                s.box(
                  -14.4,
                  26.6,
                  -2,
                  3.8,
                  3.2,
                  3.4, //
                  layered(scales, (side, x, y, w, h) {
                    if (side != Side.front) return null;
                    if ((x == 1 || x == w - 2) && (y == 2 || y == 3)) {
                      return y == 2 ? 0xFFFFFFFF : 0xFF1C1922;
                    }
                    return null;
                  }),
                  detail: 2,
                ),
                s.box(
                  -13.6,
                  26.7,
                  1.3,
                  2.2,
                  1.4,
                  1.3, //
                  layered(
                    cloth(shade(c[0], 1.12)),
                    (side, x, y, w, h) =>
                        side == Side.front && y == 0 && (x == 0 || x == w - 1)
                        ? shade(c[2], 0.8)
                        : null,
                  ),
                  detail: 2,
                ),
                s.box(-14.2, 29.6, -1.7, 0.7, 1.3, 0.7, cloth(c[1]), detail: 2),
                s.box(-11.5, 29.6, -1.7, 0.7, 1.3, 0.7, cloth(c[1]), detail: 2),
              ],
            ),
            for (final right in const [true, false])
              CosmeticPart(
                pivot: [right ? -13.6 : -11.4, 26, -2],
                turn: [0, right ? -24 : 24, 0],
                waves: [wave(MotionAxis.ry, right ? 30 : -30, 0.45)],
                cubes: [
                  s.box(
                    right ? -18.6 : -11.4,
                    23.6,
                    -2,
                    5,
                    4.6,
                    0, //
                    (side, x, y, w, h) {
                      final out = right ? w - 1 - x : x;
                      final edge = 0.6 + out * 0.32;
                      if (y < 2.6 - edge * 0.6) return clear;
                      final low = h - 1 - out * 0.45 - (out % 4 == 1 ? 1.6 : 0);
                      if (y > low) return clear;
                      return y < 4 - edge * 0.6 || out % 4 == 3
                          ? shade(c[2], 1.05)
                          : shade(c[1], 0.95);
                    },
                    detail: 2,
                  ),
                ],
              ),
            CosmeticPart(
              pivot: const [-12.5, 23.6, -2.2],
              turn: const [48, 0, 0],
              waves: [wave(MotionAxis.rz, 16, 1.6)],
              cubes: [
                s.box(-13.1, 20.4, -2.8, 1.2, 3.4, 1.2, scales, detail: 2),
                s.box(-13.4, 19, -2.7, 1.8, 1.5, 0.9, cloth(c[2]), detail: 2),
              ],
            ),
          ],
        ),
      ];
    },
  ),
  Design(
    'lantern',
    CosmeticSlot.pet,
    names: [
      'Floating Lantern',
      'Zwevende lantaarn',
      'Lanterne flottante',
      'Linterna flotante',
      '浮空灯笼',
    ],
    looks: {
      'warm': [0xFFFFC85A, 0xFF3E2F2C, 0xFFC93842],
      'spirit': [0xFF6CE8FF, 0xFF263448, 0xFFB8FAFF],
      'sakura': [0xFFFFB5D0, 0xFF4A2E3D, 0xFFFFE6F0],
    },
    build: (s, c) => [
      CosmeticPart(
        bone: AvatarBone.root,
        pivot: const [-12.5, 25.5, -1],
        waves: [
          wave(MotionAxis.py, 1.2, 3.4),
          wave(MotionAxis.rz, 4, 4.2),
          wave(MotionAxis.ry, 12, 7.1),
        ],
        cubes: [
          // Top hanging loop.
          s.box(
            -13.2,
            29.0,
            -1.35,
            1.4,
            1.3,
            0.7,
            (side, x, y, w, h) =>
                (side == Side.front || side == Side.back) &&
                    x > 0 &&
                    x < w - 1 &&
                    y > 0 &&
                    y < h - 1
                ? clear
                : metal(c[1])(side, x, y, w, h),
            detail: 2,
          ),
          // Top and bottom ornate roof caps.
          s.box(-14.8, 28.0, -3.3, 4.6, 1.0, 4.6, metal(c[1]), detail: 1.5),
          s.box(-14.8, 22.3, -3.3, 4.6, 1.0, 4.6, metal(c[1]), detail: 1.5),
          // Glowing paper lantern core with dark wood lattice frame.
          s.box(
            -14.3,
            23.2,
            -2.8,
            3.6,
            4.9,
            3.6,
            (side, x, y, w, h) {
              final frame =
                  x == 0 || x == w - 1 || y == 0 || y == h - 1 || y == h ~/ 2;
              if (frame) return shade(c[1], 0.9);
              return light(c[0], edge: 0.15)(side, x, y, w, h);
            },
            detail: 2,
            glow: true,
          ),
        ],
        parts: [
          // Swaying silk tassel hanging below.
          CosmeticPart(
            pivot: const [-12.5, 22.3, -1],
            waves: [
              wave(MotionAxis.rz, 10, 2.3),
              wave(MotionAxis.rx, 7, 3.1, 0.2),
            ],
            cubes: [
              s.box(-13.0, 21.3, -1.5, 1.0, 1.0, 1.0, metal(c[0]), detail: 2),
              s.box(
                -13.15,
                18.5,
                -1.65,
                1.3,
                2.9,
                1.3,
                layered(
                  fur(c[2]),
                  (side, x, y, w, h) => switch (side) {
                    Side.bottom => clear,
                    Side.top => null,
                    _ => y == h - 1 && x.isOdd ? clear : null,
                  },
                ),
                detail: 2,
              ),
            ],
          ),
        ],
      ),
    ],
  ),
  Design(
    'mini_planet',
    CosmeticSlot.pet,
    names: [
      'Mini Planet',
      'Miniplaneet',
      'Mini planète',
      'Mini planeta',
      '迷你星球',
    ],
    looks: {
      'saturn': [0xFFE6BE78, 0xFFC4864A, 0xFFFFE8B5],
      'moon': [0xFFD6D8E4, 0xFF989EB4, 0xFFB49DF5],
      'nebula': [0xFF8A5AE0, 0xFFFF6EC4, 0xFF66E6FF],
    },
    build: (s, c) => [
      CosmeticPart(
        bone: AvatarBone.root,
        pivot: const [-12.5, 26.5, -1],
        waves: [wave(MotionAxis.py, 1.0, 3.6)],
        parts: [
          CosmeticPart(
            pivot: const [-12.5, 26.5, -1],
            turn: const [18, 0, -22],
            parts: [
              // Rotating planet globe.
              CosmeticPart(
                pivot: const [-12.5, 26.5, -1],
                spin: 36,
                cubes: [
                  s.box(
                    -14.6,
                    24.4,
                    -3.1,
                    4.2,
                    4.2,
                    4.2,
                    (side, x, y, w, h) {
                      final band =
                          (math.sin(y * 0.9 + noise(x, y, side.index) * 1.2) +
                              1) *
                          0.5;
                      return shade(
                        mix(c[0], c[1], band),
                        1.08 - y / h * 0.22,
                      );
                    },
                    detail: 2,
                  ),
                ],
              ),
              // Glowing planetary ring orbiting around the equator.
              CosmeticPart(
                pivot: const [-12.5, 26.5, -1],
                spin: -52,
                parts: [
                  for (var i = 0; i < 8; i++)
                    CosmeticPart(
                      pivot: const [-12.5, 26.5, -1],
                      turn: [0, i * 45.0, 0],
                      cubes: [
                        s.box(
                          -14.3,
                          i.isEven ? 26.25 : 26.28,
                          2.6,
                          3.6,
                          i.isEven ? 0.5 : 0.44,
                          1.2,
                          light(c[2], edge: 0.1),
                          detail: 2,
                          glow: true,
                        ),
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
    'orbiting_stars',
    CosmeticSlot.aura,
    names: [
      'Orbiting Stars',
      'Draaiende sterren',
      'Étoiles en orbite',
      'Estrellas en órbita',
      '环绕星星',
    ],
    looks: {
      'gold': [0xFFFFD95E],
      'pink': [0xFFFF8FC8],
      'cyan': [0xFF7FE9FF],
    },
    build: (s, c) {
      const star = [
        '...#...',
        '...#...',
        '#######',
        '.#####.',
        '..###..',
        '.##.##.',
        '.#...#.',
      ];
      return [
        CosmeticPart(
          bone: AvatarBone.root,
          spin: 46,
          parts: [
            for (var i = 0; i < 7; i++)
              CosmeticPart(
                pivot: [0, 7.4 + (i * 5 % 7) * 3.2, 0],
                clear: 11,
                turn: [0, i * 360 / 7, 0],
                waves: [wave(MotionAxis.py, 1.4, 2.9, i * 0.3)],
                cubes: [
                  s.box(
                    -1.4 + (i.isOdd ? 0.2 : 0),
                    6 + (i * 5 % 7) * 3.2,
                    11,
                    i.isEven ? 2.8 : 2.2,
                    i.isEven ? 2.8 : 2.2,
                    0,
                    (side, x, y, w, h) {
                      final hit = drawing(
                        star,
                        {'#': shade(c[0], 1.3 - y * 0.06)},
                        x,
                        y,
                      );
                      return hit ?? clear;
                    },
                    detail: i.isEven ? 2.5 : 3.18,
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
    'energy_rings',
    CosmeticSlot.aura,
    names: [
      'Energy Rings',
      'Energieringen',
      "Anneaux d'énergie",
      'Anillos de energía',
      '能量光环',
    ],
    looks: {
      'violet': [0xFFB06BFF, 0xFFFF7AE0],
      'cyan': [0xFF3FE0FF, 0xFF6BFFB0],
      'red': [0xFFFF4A5A, 0xFFFFB347],
    },
    build: (s, c) {
      CosmeticPart ring(
        AvatarBone bone,
        int color,
        double y,
        double r,
        double lean,
        double spin,
      ) => CosmeticPart(
        bone: bone,
        pivot: [0, y, 0],
        clear: r - 0.35,
        ring: true,
        turn: [lean, 0, lean * 0.6],
        waves: [wave(MotionAxis.py, 1, 3.6, spin > 0 ? 0 : 0.5)],
        parts: [
          CosmeticPart(
            pivot: [0, y, 0],
            spin: spin,
            parts: [
              for (var i = 0; i < 16; i++)
                if (i % 8 < 7)
                  CosmeticPart(
                    pivot: [0, y, 0],
                    turn: [0, i * 22.5, 0],
                    cubes: [
                      s.box(
                        -r * 0.2 - 0.05,
                        i.isEven ? y - 0.35 : y - 0.32,
                        r - 0.35, //
                        r * 0.4 + 0.1,
                        i.isEven ? 0.7 : 0.64,
                        0.7,
                        light(shade(color, 0.7 + (i % 8) * 0.09), edge: 0),
                        glow: true,
                      ),
                    ],
                  ),
            ],
          ),
        ],
      );
      return [
        ring(AvatarBone.root, c[0], 9, 11, 14, 90),
        ring(AvatarBone.body, c[1], 19, 10, -16, -70),
      ];
    },
  ),
  Design(
    'fireflies',
    CosmeticSlot.aura,
    names: ['Fireflies', 'Vuurvliegjes', 'Lucioles', 'Luciérnagas', '萤火虫'],
    looks: {
      'lime': [0xFFD9FF6B],
      'amber': [0xFFFFB84A],
      'blue': [0xFF8FD0FF],
    },
    build: (s, c) => [
      for (var group = 0; group < 3; group++)
        CosmeticPart(
          bone: AvatarBone.root,
          spin: [26.0, -18.0, 12.0][group],
          waves: [wave(MotionAxis.py, 1.6, 3.1 + group, group * 0.3)],
          parts: [
            for (var i = 0; i < 5; i++)
              CosmeticPart(
                pivot: [0, 4.4 + noise(i, group, 3) * 28, 0],
                clear: 7.6 + noise(i, group, 8) * 4,
                turn: [0, i * 72.0 + group * 24, 0],
                waves: [
                  wave(MotionAxis.py, 1.1, 1.9 + i * 0.37, i * 0.21),
                  wave(MotionAxis.pz, 0.9, 2.6 + i * 0.23, i * 0.4),
                ],
                cubes: [
                  s.box(
                    -0.4,
                    4 + noise(i, group, 3) * 28,
                    8.5 + noise(i, group, 8) * 4,
                    0.8,
                    0.8,
                    0.8,
                    light(c[0], edge: 0),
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
    'petals',
    CosmeticSlot.aura,
    names: [
      'Drifting Petals',
      'Dwarrelende blaadjes',
      'Pétales',
      'Pétalos',
      '飘落花瓣',
    ],
    looks: {
      'cherry': [0xFFFFB7D0, 0xFFF48AB0],
      'autumn': [0xFFF08A3C, 0xFFC2452D],
      'snow': [0xFFFFFFFF, 0xFFCFE4FA],
    },
    build: (s, c) => [
      for (var group = 0; group < 2; group++)
        CosmeticPart(
          bone: AvatarBone.root,
          spin: [34.0, -22.0][group],
          parts: [
            for (var i = 0; i < 9; i++)
              CosmeticPart(
                pivot: [0, 4.7 + noise(i, group, 21) * 26, 0],
                clear: 7 + noise(i, group, 5) * 5,
                turn: [0, i * 40.0 + group * 20, 0],
                waves: [wave(MotionAxis.py, 2.6, 4.2 + i * 0.3, i * 0.17)],
                parts: [
                  CosmeticPart(
                    pivot: [
                      0,
                      4 + noise(i, group, 21) * 26 + 0.7,
                      8 + noise(i, group, 5) * 5,
                    ],
                    turn: [i * 37 % 60 - 30, i * 53 % 90, i * 71 % 180],
                    waves: [
                      wave(MotionAxis.rx, 50, 2.7 + i * 0.2, i * 0.3),
                      wave(MotionAxis.rz, 40, 3.3, i * 0.2),
                    ],
                    cubes: [
                      s.box(
                        -0.8,
                        4 + noise(i, group, 21) * 26,
                        8 + noise(i, group, 5) * 5,
                        1.6,
                        1.5,
                        0,
                        (side, x, y, w, h) =>
                            drawing(
                              const ['.##.', '####', '####', '.#..'],
                              {
                                '#': i.isEven
                                    ? shade(c[0], 1.05 - y * 0.05)
                                    : shade(c[1], 1.1 - y * 0.05),
                              },
                              x,
                              y,
                            ) ??
                            clear,
                        detail: 2.4,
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
    'snowflakes',
    CosmeticSlot.aura,
    names: [
      'Frost Flurry',
      'Sneeuwvlokken',
      'Flocons de givre',
      'Copos de escarcha',
      '漫天雪花',
    ],
    looks: {
      'ice': [0xFFCCF0FF, 0xFFFFFFFF],
      'aurora': [0xFF7CF5D0, 0xFFB49DF5],
      'starlight': [0xFFFFE8A6, 0xFFFFFFFF],
    },
    build: (s, c) {
      const flake = [
        '...#...',
        '#..#..#',
        '.#.o.#.',
        '##ooo##',
        '.#.o.#.',
        '#..#..#',
        '...#...',
      ];
      return [
        for (var group = 0; group < 2; group++)
          CosmeticPart(
            bone: AvatarBone.root,
            spin: [28.0, -20.0][group],
            parts: [
              for (var i = 0; i < 6; i++)
                CosmeticPart(
                  pivot: [0, 6.2 + noise(i, group, 14) * 24, 0],
                  clear: 9.2 + noise(i, group, 6) * 3.2,
                  turn: [0, i * 60.0 + group * 30, 0],
                  waves: [wave(MotionAxis.py, 2.0, 3.8 + i * 0.25, i * 0.19)],
                  cubes: [
                    s.box(
                      -1.2,
                      5 + noise(i, group, 14) * 24,
                      9.2 + noise(i, group, 6) * 3.2,
                      2.4,
                      2.4,
                      0,
                      (side, x, y, w, h) =>
                          drawing(
                            flake,
                            {'#': shade(c[0], 1.15), 'o': c[1]},
                            x,
                            y,
                          ) ??
                          clear,
                      detail: 2.9,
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
    'orbiting_hearts',
    CosmeticSlot.aura,
    names: [
      'Floating Hearts',
      'Zwevende hartjes',
      'Cœurs flottants',
      'Corazones flotantes',
      '环绕爱心',
    ],
    looks: {
      'rose': [0xFFFF5C8A, 0xFFFFB5CA],
      'gold': [0xFFFFC84A, 0xFFFFF0A8],
      'violet': [0xFFB06BFF, 0xFFE8CCFF],
    },
    build: (s, c) {
      const heart = [
        '.##.##.',
        '#######',
        '#o#####',
        '.#####.',
        '..###..',
        '...#...',
      ];
      return [
        CosmeticPart(
          bone: AvatarBone.root,
          spin: 40,
          parts: [
            for (var i = 0; i < 7; i++)
              CosmeticPart(
                pivot: [0, 8 + (i * 4 % 7) * 3.1, 0],
                clear: 10.8,
                turn: [0, i * 360 / 7, 0],
                waves: [wave(MotionAxis.py, 1.5, 2.6 + i * 0.15, i * 0.24)],
                cubes: [
                  s.box(
                    -1.2,
                    7 + (i * 4 % 7) * 3.1,
                    10.8,
                    2.4,
                    2.1,
                    0.5,
                    (side, x, y, w, h) {
                      if (side == Side.front || side == Side.back) {
                        return drawing(
                              heart,
                              {
                                '#': shade(c[0], 1.15 - y * 0.05),
                                'o': c[1],
                              },
                              x,
                              y,
                            ) ??
                            clear;
                      }
                      if (side == Side.top || side == Side.bottom) return clear;
                      return y == 1 || y == 2 ? shade(c[0], 0.9) : clear;
                    },
                    detail: 2.9,
                    glow: true,
                  ),
                ],
              ),
          ],
        ),
      ];
    },
  ),
];
