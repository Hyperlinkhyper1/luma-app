import 'cosmetics.dart';

/// What an emote can move: every [AvatarBone], and the torso, which bends
/// the body, head and arms together from the hips.
enum EmoteBone { root, torso, head, body, rightArm, leftArm, rightLeg, leftLeg }

/// How far a bone has turned (degrees) and shifted (pixels) from standing
/// still. The turns are about x, then y, then z.
class BonePose {
  const BonePose({
    this.rx = 0,
    this.ry = 0,
    this.rz = 0,
    this.px = 0,
    this.py = 0,
    this.pz = 0,
  });

  static const rest = BonePose();

  final double rx, ry, rz, px, py, pz;

  /// Turns go the short way round, so easing out of a spin does not unwind it.
  static BonePose lerp(BonePose a, BonePose b, double t) => BonePose(
    rx: a.rx + _shortest(b.rx - a.rx) * t,
    ry: a.ry + _shortest(b.ry - a.ry) * t,
    rz: a.rz + _shortest(b.rz - a.rz) * t,
    px: a.px + (b.px - a.px) * t,
    py: a.py + (b.py - a.py) * t,
    pz: a.pz + (b.pz - a.pz) * t,
  );
}

double _shortest(double degrees) => (degrees + 180) % 360 - 180;

/// Values of one axis over time, with a smooth line through them that never
/// goes past a key: it flattens out at every turning point.
class EmoteTrack {
  const EmoteTrack(this.times, this.values);

  factory EmoteTrack.fromJson(List<dynamic> json) => EmoteTrack(
    [for (final key in json) ((key as List)[0] as num).toDouble()],
    [for (final key in json) ((key as List)[1] as num).toDouble()],
  );

  final List<double> times;
  final List<double> values;

  /// The line's steepness at key [i]: nothing at a peak, and gentle enough
  /// in between that it cannot overshoot. In a loop, the end runs on into the
  /// start.
  double _slope(int i, bool loops) {
    final last = times.length - 1;
    if (!loops && (i == 0 || i == last)) return 0;
    double step(int from) =>
        (values[from + 1] - values[from]) / (times[from + 1] - times[from]);
    final before = step(i == 0 ? last - 1 : i - 1);
    final after = step(i == last ? 0 : i);
    if (before * after <= 0) return 0;
    return 2 * before * after / (before + after);
  }

  double at(double t, {bool loops = false}) {
    if (t <= times.first) return values.first;
    if (t >= times.last) return values.last;
    var i = 0;
    while (times[i + 1] < t) {
      i++;
    }
    final span = times[i + 1] - times[i];
    final s = (t - times[i]) / span;
    final s2 = s * s;
    final s3 = s2 * s;
    return (2 * s3 - 3 * s2 + 1) * values[i] +
        (s3 - 2 * s2 + s) * span * _slope(i, loops) +
        (3 * s2 - 2 * s3) * values[i + 1] +
        (s3 - s2) * span * _slope(i + 1, loops);
  }

  List<Object> toJson() => [
    for (var i = 0; i < times.length; i++) [times[i], values[i]],
  ];
}

/// A movement the player can make. The game plays the same one from the same
/// file, in `Emote.java`: a change to how it is read belongs in both.
class Emote {
  const Emote({
    required this.id,
    required this.names,
    required this.length,
    required this.loops,
    required this.bones,
  });

  factory Emote.fromJson(Map<String, dynamic> json) => Emote(
    id: json['id'] as String,
    names: (json['name'] as Map).cast<String, String>(),
    length: (json['length'] as num).toDouble(),
    loops: json['loops'] == true,
    bones: {
      for (final MapEntry(:key, :value) in (json['bones'] as Map).entries)
        EmoteBone.values.byName(key as String): {
          for (final MapEntry(:key, :value) in (value as Map).entries)
            MotionAxis.values.byName(key as String): EmoteTrack.fromJson(
              value as List,
            ),
        },
    },
  );

  final String id;
  final Map<String, String> names;

  /// Seconds for one round.
  final double length;

  /// Goes on until it is stopped.
  final bool loops;
  final Map<EmoteBone, Map<MotionAxis, EmoteTrack>> bones;

  String nameIn(String language) => names[language] ?? names['en']!;

  BonePose? pose(EmoteBone bone, double seconds) {
    final tracks = bones[bone];
    if (tracks == null) return null;
    final t = loops ? seconds % length : seconds;
    double at(MotionAxis axis) => tracks[axis]?.at(t, loops: loops) ?? 0;
    return BonePose(
      rx: at(MotionAxis.rx),
      ry: at(MotionAxis.ry),
      rz: at(MotionAxis.rz),
      px: at(MotionAxis.px),
      py: at(MotionAxis.py),
      pz: at(MotionAxis.pz),
    );
  }

  Map<String, Object> toJson() => {
    'id': id,
    'name': names,
    'length': length,
    if (loops) 'loops': true,
    'bones': {
      for (final MapEntry(key: bone, value: tracks) in bones.entries)
        bone.name: {
          for (final MapEntry(key: axis, value: track) in tracks.entries)
            axis.name: track.toJson(),
        },
    },
  };
}
