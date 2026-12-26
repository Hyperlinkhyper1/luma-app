import 'dart:math' as math;

import '../../../game_tools/minecraft/data/skin_model.dart';
import 'cosmetics.dart';
import 'emotes.dart';

/// A rotation with a shift: three rows of four.
class AvatarMatrix {
  const AvatarMatrix(
    this.a,
    this.b,
    this.c,
    this.x, //
    this.d,
    this.e,
    this.f,
    this.y,
    this.g,
    this.h,
    this.i,
    this.z,
  );

  static const identity = AvatarMatrix(1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0);

  /// Turns by [rx], [ry] and [rz] degrees, in that order, around [pivot] and
  /// then shifts.
  factory AvatarMatrix.around(
    List<double> pivot, {
    double rx = 0,
    double ry = 0,
    double rz = 0,
    double px = 0,
    double py = 0,
    double pz = 0,
  }) {
    const rad = math.pi / 180;
    final sx = math.sin(rx * rad), cx = math.cos(rx * rad);
    final sy = math.sin(ry * rad), cy = math.cos(ry * rad);
    final sz = math.sin(rz * rad), cz = math.cos(rz * rad);
    final a = cz * cy, b = cz * sy * sx - sz * cx, c = cz * sy * cx + sz * sx;
    final d = sz * cy, e = sz * sy * sx + cz * cx, f = sz * sy * cx - cz * sx;
    final g = -sy, h = cy * sx, i = cy * cx;
    final [ox, oy, oz] = pivot;
    return AvatarMatrix(
      a,
      b,
      c,
      ox + px - (a * ox + b * oy + c * oz), //
      d,
      e,
      f,
      oy + py - (d * ox + e * oy + f * oz),
      g,
      h,
      i,
      oz + pz - (g * ox + h * oy + i * oz),
    );
  }

  factory AvatarMatrix.posed(List<double> pivot, BonePose pose) =>
      AvatarMatrix.around(
        pivot,
        rx: pose.rx,
        ry: pose.ry,
        rz: pose.rz,
        px: pose.px,
        py: pose.py,
        pz: pose.pz,
      );

  /// Makes everything [by] times as wide around the upright line through
  /// [pivot].
  factory AvatarMatrix.widened(List<double> pivot, double by) => AvatarMatrix(
    by,
    0,
    0,
    pivot[0] * (1 - by), //
    0,
    1,
    0,
    0,
    0,
    0,
    by,
    pivot[2] * (1 - by),
  );

  final double a, b, c, x, d, e, f, y, g, h, i, z;

  /// The way back, for a matrix that only turns and shifts.
  AvatarMatrix get back => AvatarMatrix(
    a,
    d,
    g,
    -(a * x + d * y + g * z), //
    b,
    e,
    h,
    -(b * x + e * y + h * z),
    c,
    f,
    i,
    -(c * x + f * y + i * z),
  );

  AvatarMatrix operator *(AvatarMatrix o) => AvatarMatrix(
    a * o.a + b * o.d + c * o.g,
    a * o.b + b * o.e + c * o.h,
    a * o.c + b * o.f + c * o.i,
    a * o.x + b * o.y + c * o.z + x,
    d * o.a + e * o.d + f * o.g,
    d * o.b + e * o.e + f * o.h,
    d * o.c + e * o.f + f * o.i,
    d * o.x + e * o.y + f * o.z + y,
    g * o.a + h * o.d + i * o.g,
    g * o.b + h * o.e + i * o.h,
    g * o.c + h * o.f + i * o.i,
    g * o.x + h * o.y + i * o.z + z,
  );

  Vec3 point(Vec3 p) => Vec3(
    a * p.x + b * p.y + c * p.z + x,
    d * p.x + e * p.y + f * p.z + y,
    g * p.x + h * p.y + i * p.z + z,
  );

  Vec3 direction(Vec3 p) => Vec3(
    a * p.x + b * p.y + c * p.z,
    d * p.x + e * p.y + f * p.z,
    g * p.x + h * p.y + i * p.z,
  );
}

const _pivots = {
  AvatarBone.root: [0.0, 12.0, 0.0],
  AvatarBone.head: [0.0, 24.0, 0.0],
  AvatarBone.body: [0.0, 24.0, 0.0],
  AvatarBone.rightArm: [-5.0, 22.0, 0.0],
  AvatarBone.leftArm: [5.0, 22.0, 0.0],
  AvatarBone.rightLeg: [-2.0, 12.0, 0.0],
  AvatarBone.leftLeg: [2.0, 12.0, 0.0],
};
const _hips = [0.0, 12.0, 0.0];

/// Where every bone is at one moment.
class AvatarPose {
  AvatarPose(this._bones);

  /// Standing still, with the arms swaying a little like the game's.
  factory AvatarPose.idle([double seconds = 0]) {
    final swing = math.sin(seconds * 1.34) * 2.9;
    final lift = math.cos(seconds * 1.8) * 2.9 + 2.9;
    return AvatarPose({
      AvatarBone.rightArm: BonePose(rx: swing, rz: -lift),
      AvatarBone.leftArm: BonePose(rx: -swing, rz: lift),
    });
  }

  final Map<AvatarBone, BonePose> _bones;
  BonePose _torso = BonePose.rest;

  /// This pose with [emote] laid over it, [weight] of the way.
  AvatarPose playing(Emote emote, double seconds, [double weight = 1]) {
    BonePose mixed(EmoteBone bone, BonePose from) {
      final to = emote.pose(bone, seconds);
      return to == null ? from : BonePose.lerp(from, to, weight);
    }

    return AvatarPose({
      for (final bone in AvatarBone.values)
        bone: mixed(
          EmoteBone.values.byName(bone.name),
          _bones[bone] ?? BonePose.rest,
        ),
    }).._torso = mixed(EmoteBone.torso, _torso);
  }

  Map<AvatarBone, AvatarMatrix> matrices() {
    AvatarMatrix of(AvatarBone bone) =>
        AvatarMatrix.posed(_pivots[bone]!, _bones[bone] ?? BonePose.rest);
    final root = of(AvatarBone.root);
    final torso = root * AvatarMatrix.posed(_hips, _torso);
    return {
      AvatarBone.root: root,
      AvatarBone.head: torso * of(AvatarBone.head),
      AvatarBone.body: torso * of(AvatarBone.body),
      AvatarBone.rightArm: torso * of(AvatarBone.rightArm),
      AvatarBone.leftArm: torso * of(AvatarBone.leftArm),
      AvatarBone.rightLeg: root * of(AvatarBone.rightLeg),
      AvatarBone.leftLeg: root * of(AvatarBone.leftLeg),
    };
  }
}

/// One side of a box with the patch of texture on it.
class AvatarFace {
  const AvatarFace({
    required this.origin,
    required this.across,
    required this.down,
    required this.normal,
    required this.texture,
    required this.u,
    required this.v,
    required this.tw,
    required this.th,
    this.glow = false,
    this.translucent = false,
    this.bothSides = true,
  });

  final Vec3 origin;
  final Vec3 across;
  final Vec3 down;
  final Vec3 normal;
  final AvatarTexture texture;
  final int u, v, tw, th;
  final bool glow;
  final bool translucent;

  /// False for the skin itself, whose insides are never seen.
  final bool bothSides;

  /// This side in its place, with the patch [below] further down.
  AvatarFace moved(AvatarMatrix m, [int below = 0]) => AvatarFace(
    origin: m.point(origin),
    across: m.direction(across),
    down: m.direction(down),
    normal: m.direction(normal),
    texture: texture,
    u: u,
    v: v + below,
    tw: tw,
    th: th,
    glow: glow,
    translucent: translucent,
    bothSides: bothSides,
  );
}

/// A cosmetic with the texture of the chosen variant.
class WornCosmetic {
  const WornCosmetic(this.cosmetic, this.texture, {this.hand, this.offset = 0});
  final Cosmetic cosmetic;
  final AvatarTexture texture;

  /// The only hand it is on. Null for both, and for all but gloves.
  final GloveHand? hand;

  /// Vertical offset in head pixels for a simple face item.
  final double offset;

  Iterable<CosmeticPart> get parts => hand == null
      ? cosmetic.parts
      : cosmetic.parts.where((part) => part.bone == hand!.arm);
}

/// A player with everything they wear, ready to be posed and drawn.
class AvatarModel {
  AvatarModel({
    required McSkin skin,
    required this.slim,
    List<WornCosmetic> worn = const [],
  }) : _worn = worn {
    final slots = {for (final w in worn) w.cosmetic.slot};
    final texture = AvatarTexture(64, 64, skin.pixels);
    for (final box in mcSkinBoxes(slim: slim)) {
      if (!box.overlay) _limbs.add((_boneOf(box.name), box));
      if (box.overlay && _covered(box.name, slots)) continue;
      final faces = _skin.putIfAbsent(_boneOf(box.name), () => []);
      for (final face in mcSkinFaces(box)) {
        faces.add(
          AvatarFace(
            origin: face.origin,
            across: face.across,
            down: face.down,
            normal: face.normal,
            texture: texture,
            u: face.u,
            v: face.v,
            tw: face.tw,
            th: face.th,
            bothSides: box.overlay,
          ),
        );
      }
    }
    for (final w in worn) {
      for (final part in w.parts) {
        _cache(part, part.bone ?? AvatarBone.root, w);
      }
    }
  }

  final bool slim;
  final List<WornCosmetic> _worn;
  final _limbs = <(AvatarBone, McSkinBox)>[];
  final _skin = <AvatarBone, List<AvatarFace>>{};
  final _faces = <(CosmeticPart, AvatarTexture), List<AvatarFace>>{};

  bool get animated => _worn.any((w) => w.cosmetic.animated);

  /// The skin's own jacket and trousers would stick out of what is worn over
  /// them, so they go. The game does the same.
  static bool _covered(String box, Set<CosmeticSlot> slots) => switch (box) {
    'Jacket' ||
    'Right sleeve' ||
    'Left sleeve' => slots.contains(CosmeticSlot.top),
    'Right pants' || 'Left pants' => slots.contains(CosmeticSlot.bottom),
    _ => false,
  };

  static AvatarBone _boneOf(String box) => switch (box) {
    'Head' || 'Hat' => AvatarBone.head,
    'Body' || 'Jacket' => AvatarBone.body,
    'Right arm' || 'Right sleeve' => AvatarBone.rightArm,
    'Left arm' || 'Left sleeve' => AvatarBone.leftArm,
    'Right leg' || 'Right pants' => AvatarBone.rightLeg,
    _ => AvatarBone.leftLeg,
  };

  void _cache(CosmeticPart part, AvatarBone bone, WornCosmetic worn) {
    _faces[(part, worn.texture)] = [
      for (final cube in part.cubes)
        ...cubeFaces(
          cube,
          worn.texture,
          translucent: worn.cosmetic.translucent,
          arm: slim ? bone : null,
        ),
    ];
    for (final child in part.parts) {
      _cache(child, bone, worn);
    }
  }

  /// Every face in place, [seconds] into whatever the cosmetics are doing.
  List<AvatarFace> faces(AvatarPose pose, [double seconds = 0]) {
    final bones = pose.matrices();
    final placed = <AvatarFace>[
      for (final MapEntry(key: bone, value: faces) in _skin.entries)
        for (final face in faces) face.moved(bones[bone]!),
    ];
    for (final worn in _worn) {
      final shift = worn.cosmetic.clampOffset(worn.offset);
      for (final part in worn.parts) {
        final base = bones[part.bone ?? AvatarBone.root]!;
        _place(
          part,
          shift == 0
              ? base
              : base * AvatarMatrix.around(const [0, 0, 0], py: shift),
          bones,
          worn,
          seconds,
          placed,
        );
      }
    }
    return placed;
  }

  void _place(
    CosmeticPart part,
    AvatarMatrix parent,
    Map<AvatarBone, AvatarMatrix> bones,
    WornCosmetic worn,
    double seconds,
    List<AvatarFace> into,
  ) {
    var at = parent * _partMatrix(part, seconds);
    if (part.clear > 0) {
      final out = _reach(at, part.pivot, bones) - part.clear;
      if (out > 0) {
        at *= part.ring
            ? AvatarMatrix.widened(part.pivot, 1 + out / part.clear)
            : AvatarMatrix.around(part.pivot, pz: out);
      }
    }
    final below = worn.cosmetic.frameTop(seconds, worn.texture.height);
    for (final face in _faces[(part, worn.texture)]!) {
      into.add(face.moved(at, below));
    }
    for (final child in part.parts) {
      _place(child, at, bones, worn, seconds, into);
    }
  }

  /// Room for clothes between the player and what circles them.
  static const _gap = 0.75;

  /// What is this much higher or lower still counts as being at its height.
  static const _level = 1.5;

  /// How far something has to stay from [pivot], in the space of [at], to be
  /// outside the player. Limbs that are higher or lower count for less the
  /// further they are, so an arm that comes down is made room for in time.
  /// The game does the same in `Limbs.java`.
  double _reach(
    AvatarMatrix at,
    List<double> pivot,
    Map<AvatarBone, AvatarMatrix> bones,
  ) {
    final middle = Vec3(pivot[0], pivot[1], pivot[2]);
    final back = at.back;
    var most = 0.0;
    void consider(Vec3 p) => most = math.max(
      most,
      math.sqrt(p.x * p.x + p.z * p.z) - math.max(0, p.y.abs() - _level),
    );
    for (final (bone, box) in _limbs) {
      final m = back * bones[bone]!;
      final corners = [
        for (var i = 0; i < 8; i++)
          m.point(
                Vec3(
                  box.x + (i & 1) * box.w,
                  box.y + (i >> 1 & 1) * box.h,
                  box.z + (i >> 2) * box.d,
                ),
              ) -
              middle,
      ];
      for (var i = 0; i < 8; i++) {
        final from = corners[i];
        consider(from);
        for (final side in const [1, 2, 4]) {
          if (i & side != 0) continue;
          final along = corners[i | side] - from;
          for (final height in const [-_level, _level]) {
            final part = (height - from.y) / along.y;
            if (part > 0 && part < 1) consider(from + along * part);
          }
        }
      }
    }
    return most + _gap;
  }

  /// How far a cape hangs back from someone who stands still, in degrees.
  static double drapeAt(double seconds) => 7 + 1.6 * math.sin(seconds * 1.5);

  static AvatarMatrix _partMatrix(CosmeticPart part, double seconds) {
    final move = List<double>.filled(MotionAxis.values.length, 0);
    for (final wave in part.waves) {
      move[wave.on.index] +=
          wave.by * math.sin(2 * math.pi * (seconds / wave.every + wave.at));
    }
    if (part.drape) {
      move[MotionAxis.rx.index] += drapeAt(seconds);
    }
    return AvatarMatrix.around(
      part.pivot,
      rx: part.turn[0] + move[0],
      ry: part.turn[1] + move[1] + part.spin * seconds % 360,
      rz: part.turn[2] + move[2],
      px: move[3],
      py: move[4],
      pz: move[5],
    );
  }
}

/// The six sides of [cube], laid out on the texture the way skins are. On the
/// narrow [arm] of a slim skin it is made three quarters as wide.
List<AvatarFace> cubeFaces(
  CosmeticCube cube,
  AvatarTexture texture, {
  bool translucent = false,
  AvatarBone? arm,
}) {
  var [x0, y0, z0] = cube.at;
  var x1 = x0 + cube.size[0];
  final shoulder = switch (arm) {
    AvatarBone.rightArm => -4.0,
    AvatarBone.leftArm => 4.0,
    _ => null,
  };
  if (shoulder != null) {
    x0 = shoulder + (x0 - shoulder) * 0.75;
    x1 = shoulder + (x1 - shoulder) * 0.75;
  }
  x0 -= cube.grow;
  x1 += cube.grow;
  final y1 = y0 + cube.size[1] + cube.grow;
  final z1 = z0 + cube.size[2] + cube.grow;
  y0 -= cube.grow;
  z0 -= cube.grow;
  final w = x1 - x0, h = y1 - y0, d = z1 - z0;
  final [u, v] = cube.uv;
  final [tw, th, td] = cube.tex;

  AvatarFace face(
    Vec3 origin,
    Vec3 across,
    Vec3 down,
    Vec3 normal,
    int u,
    int v,
    int w,
    int h,
  ) => AvatarFace(
    origin: origin,
    across: across,
    down: down,
    normal: normal,
    texture: texture,
    u: u,
    v: v,
    tw: w,
    th: h,
    glow: cube.glow,
    translucent: translucent,
  );

  final fall = Vec3(0, -h, 0);
  return [
    if (w > 0 && h > 0)
      face(
        Vec3(x0, y1, z1),
        Vec3(w, 0, 0),
        fall,
        const Vec3(0, 0, 1), //
        u + td,
        v + td,
        tw,
        th,
      ),
    // A box without depth is a sheet: its front shows from behind as well.
    if (w > 0 && h > 0 && d > 0)
      face(
        Vec3(x1, y1, z0),
        Vec3(-w, 0, 0),
        fall,
        const Vec3(0, 0, -1), //
        u + 2 * td + tw,
        v + td,
        tw,
        th,
      ),
    if (d > 0 && h > 0 && td > 0) ...[
      face(
        Vec3(x0, y1, z0),
        Vec3(0, 0, d),
        fall,
        const Vec3(-1, 0, 0), //
        u,
        v + td,
        td,
        th,
      ),
      face(
        Vec3(x1, y1, z1),
        Vec3(0, 0, -d),
        fall,
        const Vec3(1, 0, 0), //
        u + td + tw,
        v + td,
        td,
        th,
      ),
    ],
    if (w > 0 && d > 0 && td > 0) ...[
      face(
        Vec3(x0, y1, z0),
        Vec3(w, 0, 0),
        Vec3(0, 0, d),
        const Vec3(0, 1, 0), //
        u + td,
        v,
        tw,
        td,
      ),
      face(
        Vec3(x0, y0, z1),
        Vec3(w, 0, 0),
        Vec3(0, 0, -d),
        const Vec3(0, -1, 0), //
        u + td + tw,
        v,
        tw,
        td,
      ),
    ],
  ];
}
