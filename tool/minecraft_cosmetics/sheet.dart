import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:image/image.dart' as img;
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/wardrobe/avatar_model.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/wardrobe/avatar_rasterizer.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/wardrobe/cosmetics.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/wardrobe/emotes.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/wardrobe/wardrobe_views.dart';

const _size = 220;
const _across = 7;

/// Draws everything in the catalogue on contact sheets, to look at a design
/// without opening luma:
///
///     dart run tool/minecraft_cosmetics/sheet.dart <folder> [ids or slots]
/// `--turn=<degrees>` and `--tip=<degrees>` look from another side: a hole or
/// a loose part often only shows from behind, above or below.
///
/// With ids or slots, every colouring of those; `emotes` for the emotes, one
/// row of moments each.
void main(List<String> args) {
  double option(String name) {
    final given = args.where((a) => a.startsWith('--$name=')).firstOrNull;
    return given == null
        ? 0
        : double.parse(given.split('=').last) * math.pi / 180;
  }

  final turn = option('turn'), tip = option('tip');
  final [folder, ...wanted] = [
    for (final a in args)
      if (!a.startsWith('--')) a,
  ];
  final json =
      jsonDecode(
            File(
              'assets/minecraft_cosmetics/catalogue.json',
            ).readAsStringSync(),
          )
          as Map<String, dynamic>;
  final cosmetics = [
    for (final c in json['cosmetics'] as List)
      Cosmetic.fromJson(c as Map<String, dynamic>),
  ];
  Directory(folder).createSync(recursive: true);
  if (wanted.contains('emotes')) {
    _emotes(folder, [
      for (final e in json['emotes'] as List)
        Emote.fromJson(e as Map<String, dynamic>),
    ]);
    return;
  }
  final tiles = <(String, img.Image)>[
    for (final c in cosmetics)
      for (final v
          in wanted.isEmpty
              ? [c.variants.first]
              : wanted.contains(c.id) || wanted.contains(c.slot.name)
              ? c.variants
              : const <CosmeticVariant>[])
        (
          '${c.id} ${v.id}',
          _draw(
            AvatarModel(
              skin: mannequinSkin(),
              slim: false,
              worn: [
                WornCosmetic(
                  c,
                  AvatarTexture.fromPng(
                    File(Cosmetic.texturePath(c.id, v.id)).readAsBytesSync(),
                  )!,
                ),
              ],
            ),
            AvatarPose.idle(),
            _from(cameraOn(c), turn, tip),
            0.4,
          ),
        ),
  ];
  for (var page = 0; page * 28 < tiles.length; page++) {
    _save('$folder/sheet_$page.png', tiles.skip(page * 28).take(28).toList());
  }
}

AvatarCamera _from(AvatarCamera camera, double turn, double tip) =>
    AvatarCamera(
      yaw: camera.yaw + turn,
      pitch: camera.pitch + tip,
      lookAt: camera.lookAt,
      span: camera.span,
    );

void _emotes(String folder, List<Emote> emotes) {
  final model = AvatarModel(skin: mannequinSkin(), slim: false);
  final tiles = [
    for (final emote in emotes)
      for (var i = 0; i < _across; i++)
        (
          '${emote.id} ${(emote.length * i / _across).toStringAsFixed(2)}',
          _draw(
            model,
            AvatarPose.idle().playing(emote, emote.length * i / _across),
            const AvatarCamera(yaw: 0.5, pitch: 0.1, span: 48),
            0,
          ),
        ),
  ];
  for (var page = 0; page * 35 < tiles.length; page++) {
    _save('$folder/emotes_$page.png', tiles.skip(page * 35).take(35).toList());
  }
}

img.Image _draw(
  AvatarModel model,
  AvatarPose pose,
  AvatarCamera camera,
  double seconds,
) {
  final raster = AvatarRasterizer(_size, _size)
    ..draw(model.faces(pose, seconds), camera);
  final image = img.Image(width: _size, height: _size, numChannels: 4)
    ..clear(img.ColorRgba8(23, 28, 34, 255));
  for (var i = 0; i < raster.rgba.length; i++) {
    final c = raster.rgba[i];
    final alpha = c >>> 24;
    if (alpha == 0) continue;
    final rest = 255 - alpha;
    image.setPixelRgba(
      i % _size,
      i ~/ _size,
      (c & 0xFF) + 23 * rest ~/ 255,
      (c >> 8 & 0xFF) + 28 * rest ~/ 255,
      (c >> 16 & 0xFF) + 34 * rest ~/ 255,
      255,
    );
  }
  return image;
}

void _save(String path, List<(String, img.Image)> tiles) {
  final rows = (tiles.length / _across).ceil();
  final sheet = img.Image(
    width: _across * (_size + 6),
    height: rows * (_size + 24),
  );
  for (final (i, (label, tile)) in tiles.indexed) {
    final x = i % _across * (_size + 6), y = i ~/ _across * (_size + 24);
    img.compositeImage(sheet, tile, dstX: x, dstY: y);
    img.drawString(sheet, label, font: img.arial14, x: x + 4, y: y + _size + 3);
  }
  File(path).writeAsBytesSync(img.encodePng(sheet));
  stdout.writeln(path);
}
