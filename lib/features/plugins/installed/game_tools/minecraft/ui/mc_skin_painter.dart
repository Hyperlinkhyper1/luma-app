import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../data/skin_model.dart';

/// A player model wearing [skin], drawn face by face from the texture, every
/// texel a quad. The skin editor and the launcher's skins page share it.
class McSkinModelPainter extends CustomPainter {
  McSkinModelPainter({
    required this.skin,
    required this.revision,
    required this.slim,
    required this.overlay,
    required this.yaw,
    required this.pitch,
    this.background,
  });

  final McSkin skin;
  final int revision;
  final bool slim;
  final bool overlay;
  final double yaw;
  final double pitch;

  /// The panel behind the model; null paints only the model.
  final Color? background;

  @override
  void paint(Canvas canvas, Size size) {
    final backdrop = background;
    if (backdrop != null) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          const Radius.circular(10),
        ),
        Paint()
          ..shader = RadialGradient(
            colors: [Color.lerp(backdrop, Colors.white, 0.08)!, backdrop],
          ).createShader(Offset.zero & size),
      );
    }
    final cam = McSkinCamera(yaw, pitch);
    final scale = size.height / 40;
    final centre = Offset(size.width / 2, size.height / 2);
    Offset project(Vec3 v) {
      final r = cam.apply(v - const Vec3(0, 16, 0));
      return centre + Offset(r.x * scale, -r.y * scale);
    }

    final faces = <(double, McSkinFace)>[];
    for (final box in mcSkinBoxes(slim: slim)) {
      if (box.overlay && !overlay) continue;
      for (final f in mcSkinFaces(box)) {
        if (cam.apply(f.normal).z <= 0) continue;
        final depth = cam.apply(f.origin + f.across * 0.5 + f.down * 0.5).z +
            (box.overlay ? 0.01 : 0);
        faces.add((depth, f));
      }
    }
    faces.sort((a, b) => a.$1.compareTo(b.$1));

    final positions = <Offset>[];
    final colors = <Color>[];
    for (final (_, f) in faces) {
      final light = 0.62 + 0.38 * math.max(0, cam.apply(f.normal).z);
      final o = project(f.origin);
      final a = (project(f.origin + f.across) - o) / f.tw.toDouble();
      final b = (project(f.origin + f.down) - o) / f.th.toDouble();
      for (var j = 0; j < f.th; j++) {
        for (var i = 0; i < f.tw; i++) {
          final argb = skin.at(f.u + i, f.v + j);
          final alpha = argb >> 24 & 0xFF;
          if (f.box.overlay && alpha < 128) continue;
          final r = ((argb >> 16 & 0xFF) * light).round();
          final g = ((argb >> 8 & 0xFF) * light).round();
          final bl = ((argb & 0xFF) * light).round();
          final c = Color.fromARGB(255, r, g, bl);
          final p0 = o + a * i.toDouble() + b * j.toDouble();
          final p1 = p0 + a;
          final p2 = p0 + a + b;
          final p3 = p0 + b;
          positions..add(p0)..add(p1)..add(p2)..add(p0)..add(p2)..add(p3);
          for (var k = 0; k < 6; k++) {
            colors.add(c);
          }
        }
      }
    }
    if (positions.isEmpty) return;
    canvas.drawVertices(
      ui.Vertices(VertexMode.triangles, positions, colors: colors),
      // Modulating against opaque white passes the vertex colours through.
      BlendMode.modulate,
      Paint()
        ..color = Colors.white
        ..isAntiAlias = false,
    );
  }

  @override
  bool shouldRepaint(McSkinModelPainter old) =>
      old.revision != revision ||
      old.yaw != yaw ||
      old.pitch != pitch ||
      old.slim != slim ||
      old.overlay != overlay ||
      !identical(old.skin, skin);
}

/// The flat 64 × 64 texture, with each part's region outlined.
