import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:luma/features/plugins/installed/game_tools/minecraft/data/skin_model.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/wardrobe/avatar_model.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/wardrobe/cosmetics.dart';

/// Looks for what a contact sheet hides: see-through texels with cosmetic all
/// round them, and pieces that touch neither the player nor anything that
/// does. Pets and auras are meant to float, so only their holes count.
///
///     dart run tool/minecraft_cosmetics/audit.dart [ids]
void main(List<String> wanted) {
  final json =
      jsonDecode(
            File(
              'assets/minecraft_cosmetics/catalogue.json',
            ).readAsStringSync(),
          )
          as Map<String, dynamic>;
  for (final entry in json['cosmetics'] as List) {
    final cosmetic = Cosmetic.fromJson(entry as Map<String, dynamic>);
    if (wanted.isNotEmpty && !wanted.contains(cosmetic.id)) continue;
    final texture = AvatarTexture.fromPng(
      File(
        Cosmetic.texturePath(cosmetic.id, cosmetic.variants.first.id),
      ).readAsBytesSync(),
    )!;
    final faces = AvatarModel(
      skin: McSkin(),
      slim: false,
      worn: [WornCosmetic(cosmetic, texture)],
    ).faces(AvatarPose(const {})).where((f) => f.texture == texture).toList();
    final notes = [..._holes(faces)];
    if (cosmetic.slot != CosmeticSlot.pet &&
        cosmetic.slot != CosmeticSlot.aura) {
      notes.addAll(_loose(faces));
    }
    for (final note in notes) {
      stdout.writeln('${cosmetic.id}: $note');
    }
  }
}

double _long(Vec3 v) => math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z);

bool _solid(AvatarFace f, int x, int y) =>
    f.texture.pixels[(f.v + y) * f.texture.width + f.u + x] >>> 24 > 0;

Iterable<String> _holes(List<AvatarFace> faces) sync* {
  for (final f in faces) {
    final open = <(int, int)>{
      for (var y = 0; y < f.th; y++)
        for (var x = 0; x < f.tw; x++)
          if (!_solid(f, x, y)) (x, y),
    };
    final todo = [
      for (final (x, y) in open)
        if (x == 0 || y == 0 || x == f.tw - 1 || y == f.th - 1) (x, y),
    ];
    while (todo.isNotEmpty) {
      final (x, y) = todo.removeLast();
      if (!open.remove((x, y))) continue;
      todo.addAll([(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)]);
    }
    if (open.isNotEmpty) {
      yield 'hole of ${open.length} in a ${f.tw}x${f.th} side facing '
          '${_way(f.normal)}, at ${open.first}';
    }
  }
}

String _way(Vec3 n) =>
    '${n.x.toStringAsFixed(1)} ${n.y.toStringAsFixed(1)} '
    '${n.z.toStringAsFixed(1)}';

Iterable<String> _loose(List<AvatarFace> faces) sync* {
  const near = 0.4, step = 0.34;
  final points = [
    for (final f in faces)
      [
        for (var y = 0; y < f.th; y++)
          for (var x = 0; x < f.tw; x++)
            if (_solid(f, x, y))
              for (final (u, v) in _within(
                (_long(f.across) / f.tw / step).ceil(),
                (_long(f.down) / f.th / step).ceil(),
              ))
                f.origin +
                    f.across * ((x + u) / f.tw) +
                    f.down * ((y + v) / f.th),
      ],
  ];
  double toPlayer(Vec3 p) {
    var least = double.infinity;
    for (final b in mcSkinBoxes(slim: false).where((b) => !b.overlay)) {
      double out(double at, num from, num size) =>
          math.max(0.0, math.max(from - at, at - from - size).toDouble());
      final x = out(p.x, b.x, b.w),
          y = out(p.y, b.y, b.h),
          z = out(p.z, b.z, b.d);
      least = math.min(least, math.sqrt(x * x + y * y + z * z));
    }
    return least;
  }

  final held = {
    for (final (i, own) in points.indexed)
      if (own.any((p) => toPlayer(p) < 1)) i,
  };
  final cells = <(int, int, int), List<(int, Vec3)>>{};
  (int, int, int) cell(Vec3 p) =>
      ((p.x / near).floor(), (p.y / near).floor(), (p.z / near).floor());
  for (final (i, own) in points.indexed) {
    for (final p in own) {
      cells.putIfAbsent(cell(p), () => []).add((i, p));
    }
  }
  final todo = [...held];
  while (todo.isNotEmpty) {
    for (final p in points[todo.removeLast()]) {
      final (cx, cy, cz) = cell(p);
      for (var i = 0; i < 27; i++) {
        final there =
            cells[(cx + i % 3 - 1, cy + i ~/ 3 % 3 - 1, cz + i ~/ 9 - 1)];
        for (final (other, q) in there ?? const <(int, Vec3)>[]) {
          if (!held.contains(other) && _long(p - q) < near) {
            held.add(other);
            todo.add(other);
          }
        }
      }
    }
  }
  for (final (i, own) in points.indexed) {
    if (own.isEmpty || held.contains(i)) continue;
    final p = own.first;
    yield 'loose side near ${p.x.toStringAsFixed(1)} '
        '${p.y.toStringAsFixed(1)} ${p.z.toStringAsFixed(1)}';
  }
}

Iterable<(double, double)> _within(int across, int down) sync* {
  for (var j = 0; j <= down; j++) {
    for (var i = 0; i <= across; i++) {
      yield (i / across, j / down);
    }
  }
}
