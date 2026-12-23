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

/// A plain figure to try things on: greys with a hint of a face, so the
/// colours of what it wears stand out.
McSkin mannequinSkin() {
  final skin = McSkin();
  const base = 0xFF9A9BB2, soft = 0xFF9394AC, dark = 0xFF82839B;
  for (final box in mcSkinBoxes(slim: false)) {
    if (box.overlay) continue;
    for (var y = 0; y < box.h + box.d; y++) {
      for (var x = 0; x < 2 * (box.w + box.d); x++) {
        final side = y >= box.d;
        if (!side && (x < box.d || x >= box.d + 2 * box.w)) continue;
        final low = side && y - box.d >= box.h - 2;
        final grain = (x * 7 + y * 13 + x * y) % 5 == 0;
        skin.put(box.u + x, box.v + y, low ? dark : (grain ? soft : base));
      }
    }
  }
  // The face is the front of the head: 8 by 8 from (8, 8).
  for (final (x, color) in const [
    (9, 0xFFE6E7F0),
    (10, 0xFF4B4C63),
    (13, 0xFF4B4C63),
    (14, 0xFFE6E7F0),
  ]) {
    skin.put(x, 12, color);
  }
  for (final x in const [11, 12]) {
    skin.put(x, 14, dark);
  }
  return skin;
}
