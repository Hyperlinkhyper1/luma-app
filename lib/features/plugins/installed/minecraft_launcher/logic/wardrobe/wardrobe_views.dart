import 'dart:math' as math;

import '../../../game_tools/minecraft/data/skin_model.dart';
import 'avatar_rasterizer.dart';
import 'cosmetics.dart';
import 'emotes.dart';

/// The angle that shows [cosmetic] best: hats up close, wings from behind.
AvatarCamera cameraOn(Cosmetic cosmetic) => switch (cosmetic.slot) {
  CosmeticSlot.hat => const AvatarCamera(
    yaw: 0.5,
    pitch: 0.2,
    lookAt: Vec3(0, 31.8, 0),
    span: 26,
  ),
  CosmeticSlot.face => const AvatarCamera(
    yaw: 0.42,
    pitch: 0.08,
    lookAt: Vec3(0, 27.4, 0),
    span: 16,
  ),
  CosmeticSlot.neck => const AvatarCamera(
    yaw: 0.4,
    pitch: 0.12,
    lookAt: Vec3(0, 22, 0),
    span: 22,
  ),
  CosmeticSlot.top => const AvatarCamera(
    yaw: 0.5,
    pitch: 0.14,
    lookAt: Vec3(0, 18.6, 0),
    span: 26,
  ),
  CosmeticSlot.belt => const AvatarCamera(
    yaw: 0.5,
    pitch: 0.14,
    lookAt: Vec3(0, 11, 0),
    span: 19,
  ),
  CosmeticSlot.bottom => const AvatarCamera(
    yaw: 0.5,
    pitch: 0.12,
    lookAt: Vec3(0, 8, 0),
    span: 23,
  ),
  CosmeticSlot.boots => const AvatarCamera(
    yaw: 0.75,
    pitch: 0.28,
    lookAt: Vec3(0, 4.5, 0),
    span: 18,
  ),
  CosmeticSlot.gloves => const AvatarCamera(
    yaw: -0.7,
    pitch: 0.16,
    lookAt: Vec3(0, 15.4, 0),
    span: 20,
  ),
  CosmeticSlot.cape => const AvatarCamera(
    yaw: math.pi - 0.42,
    pitch: 0.12,
    lookAt: Vec3(0, 16, 0),
    span: 30,
  ),
  CosmeticSlot.back => const AvatarCamera(
    yaw: math.pi - 0.42,
    pitch: 0.12,
    lookAt: Vec3(0, 17, 0),
    span: 31,
  ),
  CosmeticSlot.wings => const AvatarCamera(
    yaw: math.pi - 0.3,
    pitch: 0.1,
    lookAt: Vec3(0, 16.5, 0),
    span: 43,
  ),
  CosmeticSlot.tail => const AvatarCamera(
    yaw: math.pi - 0.85,
    pitch: 0.16,
    lookAt: Vec3(0, 11.5, -4),
    span: 25,
  ),
  CosmeticSlot.shoulder => const AvatarCamera(
    yaw: -0.35,
    pitch: 0.16,
    lookAt: Vec3(1, 24.6, 0),
    span: 23,
  ),
  CosmeticSlot.pet => _besideHead(cosmetic),
  CosmeticSlot.aura => const AvatarCamera(yaw: 0.4, pitch: 0.2, span: 42),
};

/// Raised arms and a jump still fit.
const emoteCamera = AvatarCamera(
  yaw: 0.5,
  pitch: 0.1,
  lookAt: Vec3(0, 17.5, 0),
  span: 50,
);

/// The moment that shows best what [emote] is, in seconds.
double tellingMoment(Emote emote) => emote.length * 0.4;

/// Close enough for the pet and the head it floats around to fill the picture.
AvatarCamera _besideHead(Cosmetic pet) {
  var from = const Vec3(double.infinity, double.infinity, 0);
  var to = const Vec3(double.negativeInfinity, double.negativeInfinity, 0);
  void measure(CosmeticPart part) {
    for (final cube in part.cubes) {
      from = Vec3(
        math.min(from.x, cube.at[0]),
        math.min(from.y, cube.at[1]),
        0,
      );
      to = Vec3(
        math.max(to.x, cube.at[0] + cube.size[0]),
        math.max(to.y, cube.at[1] + cube.size[1]),
        0,
      );
    }
    part.parts.forEach(measure);
  }

  pet.parts.forEach(measure);
  const head = Vec3(0, 27, 0);
  final away = (from + to) * 0.5 - head;
  return AvatarCamera(
    yaw: 0.3,
    pitch: 0.12,
    lookAt: head + away * 0.5,
    span: math.max(away.x.abs(), away.y.abs()) + 17,
  );
}

/// A Steve-styled figure to try things on, drawn here pixel by pixel so no
/// game skin is ever bundled. At runtime the launcher swaps in Steve from the
/// user's own Minecraft jar when one is on the machine.
McSkin mannequinSkin() {
  final skin = McSkin();

  int grained(int x, int y, int base, int alt) =>
      (x * 7 + y * 13 + x * y) % 5 == 0 ? alt : base;

  void rect(int x, int y, int w, int h, int base, [int? alt]) {
    for (var j = y; j < y + h; j++) {
      for (var i = x; i < x + w; i++) {
        skin.put(i, j, alt == null ? base : grained(i, j, base, alt));
      }
    }
  }

  void box(McSkinBox b, int base, int alt) {
    rect(b.u + b.d, b.v, b.w * 2, b.d, base, alt);
    rect(b.u, b.v + b.d, 2 * (b.w + b.d), b.h, base, alt);
  }

  const tone = 0xFFC69672, toneAlt = 0xFFBC8B67, toneShade = 0xFFA87654;
  const hair = 0xFF2F2014, hairAlt = 0xFF3A281A;
  const beard = 0xFF5A3B26, mouth = 0xFF8B5A42;
  const eyeWhite = 0xFFF2F2F2, eyeIris = 0xFF493B9E;
  const shirt = 0xFF00A8A8, shirtAlt = 0xFF009B9B, shirtShade = 0xFF008686;
  const jeans = 0xFF3E3C9E, jeansAlt = 0xFF35338E;
  const shoe = 0xFF6B6B6B, shoeShade = 0xFF555555;

  final boxes = mcSkinBoxes(slim: false);

  // Head
  box(boxes[0], tone, toneAlt);
  rect(8, 0, 8, 8, hair, hairAlt);
  rect(0, 8, 32, 2, hair, hairAlt);
  // Front sideburns
  skin.put(8, 10, hair);
  skin.put(15, 10, hair);
  // Right side hairline (x=0 back .. x=7 front)
  rect(0, 10, 4, 1, hair, hairAlt);
  skin.put(7, 10, hair);
  rect(0, 11, 2, 1, hair, hairAlt);
  skin.put(0, 12, hair);
  // Left side hairline (x=16 front .. x=23 back)
  skin.put(16, 10, hair);
  rect(20, 10, 4, 1, hair, hairAlt);
  rect(22, 11, 2, 1, hair, hairAlt);
  skin.put(23, 12, hair);
  // Back hairline
  rect(24, 10, 8, 3, hair, hairAlt);
  // Eyes, nose and classic goatee on the front (8..15, 8..15)
  skin.put(9, 12, eyeWhite);
  skin.put(10, 12, eyeIris);
  skin.put(13, 12, eyeIris);
  skin.put(14, 12, eyeWhite);
  rect(11, 13, 2, 1, toneShade);
  skin.put(10, 14, beard);
  rect(11, 14, 2, 1, mouth);
  skin.put(13, 14, beard);
  rect(10, 15, 4, 1, beard);

  // Body (cyan shirt with skin neckline and shaded hem)
  box(boxes[1], shirt, shirtAlt);
  rect(16, 30, 24, 2, shirtShade);
  rect(22, 20, 4, 1, tone, toneAlt);
  rect(23, 21, 2, 1, toneShade);

  // Right arm (short cyan sleeve, tan forearm)
  box(boxes[2], tone, toneAlt);
  rect(44, 16, 4, 4, shirt, shirtAlt);
  rect(40, 20, 16, 3, shirt, shirtAlt);
  rect(40, 23, 16, 1, shirtShade);

  // Left arm (short cyan sleeve, tan forearm)
  box(boxes[3], tone, toneAlt);
  rect(36, 48, 4, 4, shirt, shirtAlt);
  rect(32, 52, 16, 3, shirt, shirtAlt);
  rect(32, 55, 16, 1, shirtShade);

  // Right leg (indigo jeans, grey shoe)
  box(boxes[4], jeans, jeansAlt);
  rect(0, 30, 16, 2, shoe, shoeShade);
  rect(8, 16, 4, 4, shoeShade);

  // Left leg (indigo jeans, grey shoe)
  box(boxes[5], jeans, jeansAlt);
  rect(16, 62, 16, 2, shoe, shoeShade);
  rect(24, 48, 4, 4, shoeShade);

  return skin;
}
