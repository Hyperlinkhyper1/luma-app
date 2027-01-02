// Paints the skins of the mannequins and the shopkeepers in the Luma Client's
// shops: `dart run tool/minecraft_cosmetics/shop_skins.dart [folder]`.
// All of it is luma's own; what they wear comes from the catalogue.
import 'dart:io';
import 'dart:math';

import 'package:image/image.dart' as img;

enum _Side { right, front, left, back, top, bottom }

/// The colour of a pixel on one side of a limb, or null to leave it empty.
typedef _Paint = int? Function(_Side side, int x, int y);

class _Skin {
  _Skin(int seed) : _grain = Random(seed);

  final img.Image picture = img.Image(width: 64, height: 64, numChannels: 4);
  final Random _grain;

  /// Paints a box of [w] by [h] by [d] pixels the way skins are laid out.
  void box(int u, int v, int w, int h, int d, _Paint paint) {
    void side(_Side side, int left, int top, int width, int height) {
      for (var y = 0; y < height; y++) {
        for (var x = 0; x < width; x++) {
          final color = paint(side, x, y);
          if (color == null) continue;
          final by = _grain.nextInt(13) - 6;
          int channel(int shift) =>
              ((color >> shift & 0xFF) + by).clamp(0, 255).toInt();
          picture.setPixelRgba(
            left + x,
            top + y,
            channel(16),
            channel(8),
            channel(0),
            255,
          );
        }
      }
    }

    side(_Side.top, u + d, v, w, d);
    side(_Side.bottom, u + d + w, v, w, d);
    side(_Side.right, u, v + d, d, h);
    side(_Side.front, u + d, v + d, w, h);
    side(_Side.left, u + d + w, v + d, d, h);
    side(_Side.back, u + 2 * d + w, v + d, w, h);
  }

  void limbs({required _Paint body, required _Paint arm, required _Paint leg}) {
    box(16, 16, 8, 12, 4, body);
    for (final (u, v) in [(40, 16), (32, 48)]) {
      box(u, v, 4, 12, 4, arm);
    }
    for (final (u, v) in [(0, 16), (16, 48)]) {
      box(u, v, 4, 12, 4, leg);
    }
  }
}

img.Image _mannequin() {
  const linen = 0xE6DAC6;
  const seam = 0xC9B89C;
  const wood = 0x9A7048;
  final skin = _Skin(7);
  skin.box(0, 0, 8, 8, 8, (side, x, y) {
    if (side == _Side.bottom) return wood;
    return side != _Side.top && x == (side == _Side.front ? 4 : 3) && y.isEven
        ? seam
        : linen;
  });
  skin.limbs(
    body: (side, x, y) {
      if (side == _Side.top || side == _Side.bottom) return wood;
      if (y == 11) return wood;
      return (side == _Side.front || side == _Side.back) && x == 4 && y.isEven
          ? seam
          : linen;
    },
    arm: (side, x, y) {
      if (side == _Side.top || side == _Side.bottom) return wood;
      return y == 0 || y == 6 || y == 11 ? wood : linen;
    },
    leg: (side, x, y) {
      if (side == _Side.top || side == _Side.bottom) return wood;
      return y == 0 || y == 6 || y == 11 ? wood : linen;
    },
  );
  return skin.picture;
}

/// [fringe] is how far the hair hangs over each column of the face.
img.Image _keeper({
  required int seed,
  required int tone,
  required int hair,
  required int streak,
  required int eyes,
  required List<int> fringe,
  required int length,
  required int shirt,
  required int trousers,
}) {
  int mix(int a, int b, double t) {
    int channel(int shift) =>
        ((a >> shift & 0xFF) * (1 - t) + (b >> shift & 0xFF) * t).round();
    return channel(16) << 16 | channel(8) << 8 | channel(0);
  }

  final skin = _Skin(seed);
  skin.box(0, 0, 8, 8, 8, (side, x, y) {
    final strand = (x * 3 + seed) % 5 == 0 ? streak : hair;
    return switch (side) {
      _Side.top => strand,
      _Side.bottom => tone,
      _Side.back => y < length ? strand : tone,
      // The hair runs further down behind the ears.
      _Side.right => y < (x < 5 ? length : 4) ? strand : tone,
      _Side.left => y < (x > 2 ? length : 4) ? strand : tone,
      _Side.front => switch ((x, y)) {
        _ when y < fringe[x] => strand,
        (1, 4) || (6, 4) => 0xF6F3FA,
        (2, 4) || (5, 4) => eyes,
        (1, 3) || (2, 3) || (5, 3) || (6, 3) => mix(hair, 0x000000, 0.35),
        (1, 5) || (6, 5) => mix(tone, 0xE8697F, 0.35),
        (3, 6) || (4, 6) => mix(tone, 0x8C3A48, 0.55),
        _ => tone,
      },
    };
  });
  skin.limbs(
    body: (side, x, y) => y > 9 && side.index < 4 ? trousers : shirt,
    arm: (side, x, y) => side == _Side.bottom || y > 8 ? tone : shirt,
    leg: (side, x, y) =>
        side == _Side.bottom || y > 9 ? mix(trousers, 0, 0.5) : trousers,
  );
  return skin.picture;
}

void main(List<String> args) {
  final folder = Directory(
    args.isNotEmpty
        ? args.first
        : 'minecraft_client/src/client/resources/assets/luma_client/textures/shop',
  )..createSync(recursive: true);
  final skins = {
    'mannequin': _mannequin(),
    'keeper_hats': _keeper(
      seed: 11,
      tone: 0x9C6A4A,
      hair: 0x2E2230,
      streak: 0x4A3550,
      eyes: 0x3FA88C,
      fringe: const [4, 3, 2, 2, 2, 2, 3, 4],
      length: 8,
      shirt: 0x3E8C8A,
      trousers: 0x3B3350,
    ),
    'keeper_clothes': _keeper(
      seed: 23,
      tone: 0xF0CDB8,
      hair: 0xD9D2EE,
      streak: 0xB9ACDF,
      eyes: 0x7A5BD0,
      fringe: const [4, 2, 3, 2, 1, 1, 2, 4],
      length: 8,
      shirt: 0x6B4FA8,
      trousers: 0x2E2747,
    ),
    'keeper_wonders': _keeper(
      seed: 37,
      tone: 0xC98F66,
      hair: 0xC9572E,
      streak: 0xE88A3C,
      eyes: 0x3E7BD6,
      fringe: const [3, 2, 1, 2, 1, 2, 2, 3],
      length: 6,
      shirt: 0x2F4F8F,
      trousers: 0x2A2A3A,
    ),
  };
  skins.forEach((name, skin) {
    File(
      '${folder.path}/$name.png',
    ).writeAsBytesSync(img.encodePng(skin, level: 9));
  });
}
