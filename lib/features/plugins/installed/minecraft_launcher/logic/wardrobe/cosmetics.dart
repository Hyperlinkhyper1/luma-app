import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Where a cosmetic is worn. An outfit has at most one for each place.
enum CosmeticSlot {
  hat,
  face,
  neck,
  top,
  belt,
  bottom,
  boots,
  gloves,
  cape,
  back,
  wings,
  tail,
  shoulder,
  pet,
  aura,
}

/// The one hand gloves are worn on, when it is not both.
enum GloveHand {
  right(AvatarBone.rightArm),
  left(AvatarBone.leftArm);

  const GloveHand(this.arm);
  final AvatarBone arm;
}

/// What a part hangs on. [root] carries the whole player, so a pet follows a
/// jump but not a nod.
enum AvatarBone { root, head, body, rightArm, leftArm, rightLeg, leftLeg }

/// One axis a [CosmeticWave] or an emote moves: turning about it, or going
/// along it.
enum MotionAxis {
  rx,
  ry,
  rz,
  px,
  py,
  pz;

  bool get turns => index < 3;
}

/// Small movement a part keeps making by itself: `by * sin(2π(t / every + at))`
/// in degrees or pixels, on top of how the part rests.
class CosmeticWave {
  const CosmeticWave({
    required this.on,
    required this.by,
    required this.every,
    this.at = 0,
  });

  factory CosmeticWave.fromJson(Map<String, dynamic> json) => CosmeticWave(
    on: MotionAxis.values.byName(json['on'] as String),
    by: (json['by'] as num).toDouble(),
    every: (json['every'] as num).toDouble(),
    at: (json['at'] as num? ?? 0).toDouble(),
  );

  final MotionAxis on;
  final double by;

  /// Seconds for one swing there and back.
  final double every;

  /// Where in the swing it starts, 0 to 1.
  final double at;

  Map<String, Object> toJson() => {
    'on': on.name,
    'by': by,
    'every': every,
    if (at != 0) 'at': at,
  };
}

/// A textured box. Lengths are in pixels, 16 to a block, with y up, the feet
/// at 0 and the player facing +z, the same space as `McSkinBox`.
class CosmeticCube {
  const CosmeticCube({
    required this.at,
    required this.size,
    required this.uv,
    required this.tex,
    this.grow = 0,
    this.glow = false,
  });

  factory CosmeticCube.fromJson(Map<String, dynamic> json) => CosmeticCube(
    at: _numbers(json['at']),
    size: _numbers(json['size']),
    uv: _whole(json['uv']),
    tex: _whole(json['tex']),
    grow: (json['grow'] as num? ?? 0).toDouble(),
    glow: json['glow'] == true,
  );

  /// The corner with the lowest x, y and z.
  final List<double> at;
  final List<double> size;

  /// The top left of its patch on the texture, laid out like a skin's.
  final List<int> uv;

  /// Its width, height and depth in texels.
  final List<int> tex;

  /// How far every side is pushed out, after arms are narrowed for a slim
  /// skin.
  final double grow;

  /// Lit up whatever the light around it.
  final bool glow;

  Map<String, Object> toJson() => {
    'at': at,
    'size': size,
    'uv': uv,
    'tex': tex,
    if (grow != 0) 'grow': grow,
    if (glow) 'glow': true,
  };
}

/// Boxes that move together, around [pivot]. Parts inside it move along.
class CosmeticPart {
  const CosmeticPart({
    this.bone,
    this.pivot = const [0, 0, 0],
    this.turn = const [0, 0, 0],
    this.waves = const [],
    this.spin = 0,
    this.drape = false,
    this.clear = 0,
    this.ring = false,
    this.cubes = const [],
    this.parts = const [],
  });

  factory CosmeticPart.fromJson(Map<String, dynamic> json) => CosmeticPart(
    bone: switch (json['bone']) {
      final String name => AvatarBone.values.byName(name),
      _ => null,
    },
    pivot: json['pivot'] == null ? const [0, 0, 0] : _numbers(json['pivot']),
    turn: json['turn'] == null ? const [0, 0, 0] : _numbers(json['turn']),
    waves: [
      for (final wave in json['waves'] as List? ?? const [])
        CosmeticWave.fromJson(wave as Map<String, dynamic>),
    ],
    spin: (json['spin'] as num? ?? 0).toDouble(),
    drape: json['drape'] == true,
    clear: (json['clear'] as num? ?? 0).toDouble(),
    ring: json['ring'] == true,
    cubes: [
      for (final cube in json['cubes'] as List? ?? const [])
        CosmeticCube.fromJson(cube as Map<String, dynamic>),
    ],
    parts: [
      for (final part in json['parts'] as List? ?? const [])
        CosmeticPart.fromJson(part as Map<String, dynamic>),
    ],
  );

  /// Only on an outermost part.
  final AvatarBone? bone;
  final List<double> pivot;

  /// Degrees about x, then y, then z.
  final List<double> turn;
  final List<CosmeticWave> waves;

  /// Degrees a second about y, without end.
  final double spin;

  /// Swings back like a cape when the player walks.
  final bool drape;

  /// For what circles the player: how far from [pivot] its near side is. It
  /// moves out along z while an arm, a leg or the head reaches that far at
  /// its height, so an emote never goes through it. 0 for everything else.
  final double clear;

  /// All the way round, so it gets wider instead of moving out.
  final bool ring;
  final List<CosmeticCube> cubes;
  final List<CosmeticPart> parts;

  bool get moves => waves.isNotEmpty || spin != 0 || parts.any((p) => p.moves);

  Map<String, Object> toJson() => {
    if (bone case final AvatarBone bone) 'bone': bone.name,
    if (pivot.any((v) => v != 0)) 'pivot': pivot,
    if (turn.any((v) => v != 0)) 'turn': turn,
    if (waves.isNotEmpty) 'waves': [for (final wave in waves) wave.toJson()],
    if (spin != 0) 'spin': spin,
    if (drape) 'drape': true,
    if (clear != 0) 'clear': clear,
    if (ring) 'ring': true,
    if (cubes.isNotEmpty) 'cubes': [for (final cube in cubes) cube.toJson()],
    if (parts.isNotEmpty) 'parts': [for (final part in parts) part.toJson()],
  };
}

/// One colouring of a cosmetic. [swatch] is what its dot looks like.
class CosmeticVariant {
  const CosmeticVariant({required this.id, required this.swatch});

  factory CosmeticVariant.fromJson(Map<String, dynamic> json) =>
      CosmeticVariant(
        id: json['id'] as String,
        swatch: int.parse(json['swatch'] as String, radix: 16) | 0xFF000000,
      );

  final String id;
  final int swatch;

  Map<String, Object> toJson() => {
    'id': id,
    'swatch': (swatch & 0xFFFFFF).toRadixString(16).padLeft(6, '0'),
  };
}

/// Something to wear, drawn in 3D over the player's skin.
class Cosmetic {
  const Cosmetic({
    required this.id,
    required this.slot,
    required this.names,
    required this.variants,
    required this.parts,
    this.translucent = false,
    this.frames = 1,
    this.frameTime = 0,
    this.shift,
  });

  factory Cosmetic.fromJson(Map<String, dynamic> json) => Cosmetic(
    id: json['id'] as String,
    slot: CosmeticSlot.values.byName(json['slot'] as String),
    names: (json['name'] as Map).cast<String, String>(),
    variants: [
      for (final variant in json['variants'] as List)
        CosmeticVariant.fromJson(variant as Map<String, dynamic>),
    ],
    parts: [
      for (final part in json['parts'] as List)
        CosmeticPart.fromJson(part as Map<String, dynamic>),
    ],
    translucent: json['translucent'] == true,
    frames: (json['frames'] as num? ?? 1).toInt(),
    frameTime: (json['frameTime'] as num? ?? 0).toDouble(),
    shift: switch (json['shift']) {
      [final num min, final num max] => (min.toDouble(), max.toDouble()),
      _ => null,
    },
  );

  final String id;
  final CosmeticSlot slot;

  /// By language code. The game shows these too, so they are not in the ARBs.
  final Map<String, String> names;
  final List<CosmeticVariant> variants;
  final List<CosmeticPart> parts;

  /// Lets what is behind it show through.
  final bool translucent;

  /// How many pictures its textures hold, one below the other. They are shown
  /// in turn, [frameTime] seconds each. The boxes are laid out on the first.
  final int frames;
  final double frameTime;

  /// How far down and up a simple face item can move, in head pixels.
  final (double, double)? shift;

  bool get movable => shift != null;

  double clampOffset(double offset) {
    final range = shift;
    if (range == null || !offset.isFinite) return 0;
    final clamped = offset.clamp(range.$1, range.$2).toDouble();
    return clamped == 0 ? 0 : clamped;
  }

  bool get animated => frames > 1 || parts.any((p) => p.moves);

  /// How far down a texture of [height] the picture for this moment starts.
  int frameTop(double seconds, int height) => frames == 1
      ? 0
      : (seconds / frameTime).floor() % frames * (height ~/ frames);

  String nameIn(String language) => names[language] ?? names['en']!;

  /// [id] when this cosmetic has such a variant, else its first.
  String variantOr(String? id) =>
      variants.any((v) => v.id == id) ? id! : variants.first.id;

  static String texturePath(String cosmetic, String variant) =>
      'assets/minecraft_cosmetics/textures/${cosmetic}_$variant.png';

  Map<String, Object> toJson() => {
    'id': id,
    'slot': slot.name,
    'name': names,
    if (translucent) 'translucent': true,
    if (frames > 1) ...{'frames': frames, 'frameTime': frameTime},
    if (shift case (final min, final max)) 'shift': [min, max],
    'variants': [for (final variant in variants) variant.toJson()],
    'parts': [for (final part in parts) part.toJson()],
  };
}

/// Pixels as ARGB, for the model drawing to read from.
class AvatarTexture {
  AvatarTexture(this.width, this.height, this.pixels);

  static AvatarTexture? fromPng(Uint8List bytes) {
    final decoded = img.decodePng(bytes);
    if (decoded == null) return null;
    final pixels = Uint32List(decoded.width * decoded.height);
    var i = 0;
    for (var y = 0; y < decoded.height; y++) {
      for (var x = 0; x < decoded.width; x++) {
        final p = decoded.getPixel(x, y);
        pixels[i++] =
            p.a.toInt() << 24 |
            p.r.toInt() << 16 |
            p.g.toInt() << 8 |
            p.b.toInt();
      }
    }
    return AvatarTexture(decoded.width, decoded.height, pixels);
  }

  final int width;
  final int height;
  final Uint32List pixels;
}

List<double> _numbers(Object? json) => [
  for (final value in json as List) (value as num).toDouble(),
];

List<int> _whole(Object? json) => [
  for (final value in json as List) (value as num).toInt(),
];
