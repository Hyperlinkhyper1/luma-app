import 'dart:math' as math;
import 'dart:typed_data';

import '../../../game_tools/minecraft/data/skin_model.dart' show Vec3;
import 'avatar_model.dart';

/// Where the model is looked at from. [span] is how many pixels of the model
/// fit in the height of the picture.
class AvatarCamera {
  const AvatarCamera({
    this.yaw = 0,
    this.pitch = 0,
    this.lookAt = const Vec3(0, 16, 0),
    this.span = 40,
  });

  final double yaw;
  final double pitch;
  final Vec3 lookAt;
  final double span;

  /// In pixels of the model; far enough that feet and head look the same size.
  static const distance = 130.0;
}

/// Draws a posed model into memory with a depth for every pixel, so clothes
/// that lie almost against the skin, and wings that go through each other,
/// still come out right. Flutter's canvas can only paint back to front.
class AvatarRasterizer {
  AvatarRasterizer(this.width, this.height)
    : rgba = Uint32List(width * height),
      _depth = Float32List(width * height);

  final int width;
  final int height;

  /// Premultiplied, red in the lowest byte: what `PixelFormat.rgba8888` reads
  /// on every machine luma runs on.
  final Uint32List rgba;
  final Float32List _depth;

  static const _lights = [
    (Vec3(-0.36, 0.72, 0.59), 0.42),
    (Vec3(0.62, 0.28, 0.73), 0.16),
  ];
  static const _ambient = 0.56;

  void draw(List<AvatarFace> faces, AvatarCamera camera) {
    rgba.fillRange(0, rgba.length, 0);
    _depth.fillRange(0, _depth.length, 0);
    final view =
        AvatarMatrix.around(const [0, 0, 0], rx: camera.pitch * 180 / math.pi) *
        AvatarMatrix.around(const [0, 0, 0], ry: camera.yaw * 180 / math.pi);
    final seen = <_Seen>[];
    for (final face in faces) {
      final origin = view.point(face.origin - camera.lookAt);
      final across = view.direction(face.across);
      final down = view.direction(face.down);
      var normal = view.direction(face.normal);
      final centre = origin + across * 0.5 + down * 0.5;
      final towards =
          -normal.x * centre.x -
          normal.y * centre.y +
          normal.z * (AvatarCamera.distance - centre.z);
      if (towards <= 0) {
        if (!face.bothSides) continue;
        normal = normal * -1;
      }
      seen.add(_Seen(face, origin, across, down, normal, centre.z));
    }
    for (final s in seen) {
      if (!s.face.translucent) _paint(s, camera.span);
    }
    final clear = seen.where((s) => s.face.translucent).toList()
      ..sort((a, b) => a.depth.compareTo(b.depth));
    for (final s in clear) {
      _paint(s, camera.span);
    }
  }

  static int _light(_Seen s) {
    if (s.face.glow) return 256;
    var light = _ambient;
    for (final (from, strength) in _lights) {
      final n = s.normal;
      final facing = n.x * from.x + n.y * from.y + n.z * from.z;
      if (facing > 0) light += facing * strength;
    }
    return (math.min(light, 1.06) * 256).round();
  }

  void _paint(_Seen s, double span) {
    final scale = height / span;
    const far = AvatarCamera.distance;
    (double, double, double) project(Vec3 p) {
      final q = far / (far - p.z);
      return (width / 2 + p.x * scale * q, height / 2 - p.y * scale * q, q);
    }

    final (x0, y0, q0) = project(s.origin);
    final (x1, y1, q1) = project(s.origin + s.across);
    final (x2, y2, _) = project(s.origin + s.across + s.down);
    final (x3, y3, q3) = project(s.origin + s.down);
    final ax = x1 - x0, ay = y1 - y0, bx = x3 - x0, by = y3 - y0;
    final area = ax * by - bx * ay;
    if (area.abs() < 1e-3) return;

    // Divided by depth, everything changes evenly across the screen.
    double perX(double a, double b) => (a * by - b * ay) / area;
    double perY(double a, double b) => (b * ax - a * bx) / area;
    final face = s.face;
    final du = face.tw * q1, dv = face.th * q3;
    final qX = perX(q1 - q0, q3 - q0), qY = perY(q1 - q0, q3 - q0);
    final uX = perX(du, 0), uY = perY(du, 0);
    final vX = perX(0, dv), vY = perY(0, dv);

    final top = math.max(0, _min4(y0, y1, y2, y3).floor());
    final bottom = math.min(height - 1, _max4(y0, y1, y2, y3).ceil());
    final light = _light(s);
    final pixels = face.texture.pixels;
    final stride = face.texture.width;
    final uLast = face.tw - 1, vLast = face.th - 1;
    final xs = [x0, x1, x2, x3], ys = [y0, y1, y2, y3];

    for (var y = top; y <= bottom; y++) {
      final cy = y + 0.5;
      var from = double.infinity, to = double.negativeInfinity;
      for (var i = 0; i < 4; i++) {
        final j = (i + 1) & 3;
        final ya = ys[i], yb = ys[j];
        if ((ya <= cy) == (yb <= cy)) continue;
        final x = xs[i] + (cy - ya) / (yb - ya) * (xs[j] - xs[i]);
        if (x < from) from = x;
        if (x > to) to = x;
      }
      if (from >= to) continue;
      final left = math.max(0, (from - 0.5).ceil());
      final right = math.min(width - 1, (to - 0.5).ceil() - 1);
      if (left > right) continue;
      final dx = left + 0.5 - x0, dy = cy - y0;
      var q = q0 + qX * dx + qY * dy;
      var u = uX * dx + uY * dy;
      var v = vX * dx + vY * dy;
      var at = y * width + left;
      for (var x = left; x <= right; x++, at++, q += qX, u += uX, v += vX) {
        if (q <= _depth[at]) continue;
        var tu = u ~/ q, tv = v ~/ q;
        if (tu < 0) tu = 0;
        if (tv < 0) tv = 0;
        if (tu > uLast) tu = uLast;
        if (tv > vLast) tv = vLast;
        final argb = pixels[(face.v + tv) * stride + face.u + tu];
        final alpha = argb >>> 24;
        if (alpha < (face.translucent ? 4 : 26)) continue;
        var r = (argb >> 16 & 0xFF) * light >> 8;
        var g = (argb >> 8 & 0xFF) * light >> 8;
        var b = (argb & 0xFF) * light >> 8;
        if (r > 255) r = 255;
        if (g > 255) g = 255;
        if (b > 255) b = 255;
        if (face.translucent && alpha < 250) {
          final under = rgba[at];
          final rest = 255 - alpha;
          r = (r * alpha + (under & 0xFF) * rest) ~/ 255;
          g = (g * alpha + (under >> 8 & 0xFF) * rest) ~/ 255;
          b = (b * alpha + (under >> 16 & 0xFF) * rest) ~/ 255;
          final cover = alpha + (under >>> 24) * rest ~/ 255;
          rgba[at] = cover << 24 | b << 16 | g << 8 | r;
          continue;
        }
        _depth[at] = q;
        rgba[at] = 0xFF000000 | b << 16 | g << 8 | r;
      }
    }
  }

  static double _min4(double a, double b, double c, double d) =>
      math.min(math.min(a, b), math.min(c, d));
  static double _max4(double a, double b, double c, double d) =>
      math.max(math.max(a, b), math.max(c, d));
}

class _Seen {
  const _Seen(
    this.face,
    this.origin,
    this.across,
    this.down,
    this.normal,
    this.depth,
  );
  final AvatarFace face;
  final Vec3 origin;
  final Vec3 across;
  final Vec3 down;
  final Vec3 normal;
  final double depth;
}
