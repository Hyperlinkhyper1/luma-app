import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:luma/features/plugins/installed/game_tools/minecraft/data/skin_model.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/wardrobe/avatar_model.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/wardrobe/avatar_rasterizer.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/wardrobe/cosmetics.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/wardrobe/emotes.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/wardrobe/wardrobe_views.dart';

import 'clothes.dart';
import 'faces.dart';
import 'finds.dart';
import 'footwear.dart';
import 'gear.dart';
import 'head.dart';
import 'moves.dart';
import 'studio.dart';
import 'wild_clothes.dart';
import 'wild_gear.dart';

const _languages = ['en', 'nl', 'fr', 'es', 'zh'];
const _pictures =
    'minecraft_client/src/client/resources/assets/luma_client/textures/emotes';
const _reference = 'minecraft_client/src/gametest/resources/wardrobe.json';

/// Writes `assets/minecraft_cosmetics/`: every cosmetic's model, its textures
/// and the emotes. For the emote wheel in the game it also draws a picture of
/// each emote, in the Luma Client's own resources, and for its game test it
/// writes down where everything has to end up. Run from the project's root after changing a design:
///
///     dart run tool/minecraft_cosmetics/generate.dart
///
/// The Luma Client carries the same files in its jars, so build those again
/// as well: `./gradlew installAsset` in `minecraft_client/`.
void main() {
  final out = Directory('assets/minecraft_cosmetics');
  final textures = Directory('${out.path}/textures')
    ..createSync(recursive: true);
  final written = <String>{};
  final cosmetics = <Cosmetic>[];
  final layers = Layers();
  for (final design in [
    ...headDesigns,
    ...clothesDesigns,
    ...gearDesigns,
    ...wildGear,
    ...wildClothes,
    ...finds,
    ...footwear,
    ...faces,
  ]) {
    if (cosmetics.any((c) => c.id == design.id)) {
      throw StateError('Two designs are called ${design.id}');
    }
    final plain = Studio(design.texelsPerPixel);
    final floats =
        design.slot == CosmeticSlot.pet || design.slot == CosmeticSlot.aura;
    final hair = floats
        ? 0.0
        : layers.hairFor(
            design.slot,
            plain.settle(design.build(plain, design.looks.values.first)),
          );
    String? first;
    Cosmetic? cosmetic;
    for (final MapEntry(key: look, value: colors) in design.looks.entries) {
      final studio = Studio(design.texelsPerPixel, hair);
      cosmetic = Cosmetic(
        id: design.id,
        slot: design.slot,
        names: Map.fromIterables(_languages, design.names),
        variants: [
          for (final MapEntry(:key, :value) in design.looks.entries)
            CosmeticVariant(id: key, swatch: value.first),
        ],
        parts: studio.settle(design.build(studio, colors)),
        translucent: design.translucent,
        frames: design.frames,
        frameTime: design.frameTime,
        shift: design.shift,
      );
      final model = jsonEncode(cosmetic.toJson());
      if (model != (first ??= model)) {
        throw StateError('${design.id} has another shape as $look');
      }
      final name = '${design.id}_$look.png';
      written.add(name);
      File('${textures.path}/$name').writeAsBytesSync(
        img.encodePng(studio.texture(design.frames), level: 9),
      );
    }
    cosmetics.add(cosmetic!);
  }
  for (final file in textures.listSync()) {
    if (!written.contains(file.uri.pathSegments.last)) file.deleteSync();
  }
  // One line for each, so a change shows up as one line.
  File('${out.path}/catalogue.json').writeAsStringSync(
    '{"cosmetics":[\n'
    '${cosmetics.map((c) => jsonEncode(c.toJson())).join(',\n')}\n'
    '],"emotes":[\n'
    '${moves.map((m) => jsonEncode(m.toJson())).join(',\n')}\n'
    ']}\n',
  );
  _drawEmotes();
  _writeReference(cosmetics);
  stdout.writeln(
    '${cosmetics.length} cosmetics, ${written.length} textures, '
    '${moves.length} emotes',
  );
}

void _drawEmotes() {
  const size = 128, sharpness = 3;
  final model = AvatarModel(skin: mannequinSkin(), slim: false);
  final raster = AvatarRasterizer(size * sharpness, size * sharpness);
  final folder = Directory(_pictures)..createSync(recursive: true);
  for (final old in folder.listSync()) {
    old.deleteSync();
  }
  for (final Emote emote in moves) {
    raster.draw(
      model.faces(AvatarPose.idle().playing(emote, tellingMoment(emote))),
      emoteCamera,
    );
    final picture = img.Image(width: size, height: size, numChannels: 4);
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        var r = 0, g = 0, b = 0, covered = 0;
        for (var i = 0; i < sharpness * sharpness; i++) {
          final at =
              (y * sharpness + i ~/ sharpness) * raster.width +
              x * sharpness +
              i % sharpness;
          final c = raster.rgba[at];
          if (c == 0) continue;
          covered++;
          r += c & 0xFF;
          g += c >> 8 & 0xFF;
          b += c >> 16 & 0xFF;
        }
        if (covered == 0) continue;
        picture.setPixelRgba(
          x,
          y,
          r ~/ covered,
          g ~/ covered,
          b ~/ covered,
          covered * 255 ~/ (sharpness * sharpness),
        );
      }
    }
    File(
      '${folder.path}/${emote.id}.png',
    ).writeAsBytesSync(img.encodePng(picture, level: 9));
  }
}

/// The same poses and shapes worked out here, for the game to compare its own
/// with: where a point on each bone goes in every emote, what the corners of
/// every cosmetic add up to, and where every aura goes to stay out of the way
/// of an emote.
void _writeReference(List<Cosmetic> cosmetics) {
  List<double> rounded(Iterable<double> values) => [
    for (final value in values) (value * 1000).roundToDouble() / 1000,
  ];
  final poses = [
    for (final Emote emote in moves)
      for (final (part, weight) in const [
        (0.07, 0.4),
        (0.3, 1.0),
        (0.55, 1.0),
        (0.85, 1.0),
      ])
        {
          'emote': emote.id,
          'seconds': emote.length * part,
          'weight': weight,
          'points': {
            for (final MapEntry(key: bone, value: matrix) in AvatarPose(
              const {},
            ).playing(emote, emote.length * part, weight).matrices().entries)
              bone.name: () {
                final at = matrix.point(const Vec3(3, 15, 2));
                return rounded([at.x, at.y, at.z]);
              }(),
          },
        },
  ];
  const seconds = 1.5;
  Map<String, Object> shape(Cosmetic cosmetic, bool slim, [Emote? emote]) {
    // As high as it has pictures, so which one is shown counts as well.
    final blank = AvatarTexture(
      1,
      cosmetic.frames,
      Uint32List(cosmetic.frames),
    );
    final sum = List<double>.filled(8, 0);
    var corner = 0;
    final at = emote == null ? null : tellingMoment(emote);
    final still = AvatarPose(const {});
    final faces = AvatarModel(
      skin: McSkin(),
      slim: slim,
      worn: [WornCosmetic(cosmetic, blank)],
    ).faces(emote == null ? still : still.playing(emote, at!), seconds);
    for (final face in faces.where((f) => f.texture == blank)) {
      for (final (x, y) in const [(0, 0), (0, 1), (1, 1), (1, 0)]) {
        final at =
            face.origin + face.across * x.toDouble() + face.down * y.toDouble();
        final weight = 1 + corner++ % 13;
        for (final (i, value) in [
          at.x,
          at.y,
          at.z,
          face.normal.x,
          face.normal.y,
          face.normal.z,
          (face.u + face.tw * x).toDouble(),
          (face.v + face.th * y).toDouble(),
        ].indexed) {
          sum[i] += value * weight;
        }
      }
    }
    return {
      'cosmetic': cosmetic.id,
      'slim': slim,
      if (emote != null) ...{'emote': emote.id, 'at': at!},
      'corners': corner,
      'means': rounded(sum.take(emote == null ? 8 : 3).map((s) => s / corner)),
    };
  }

  final shapes = [
    for (final cosmetic in cosmetics)
      for (final slim in const [false, true]) shape(cosmetic, slim),
  ];
  final auras = [
    for (final cosmetic in cosmetics)
      if (cosmetic.slot == CosmeticSlot.aura)
        for (final (i, Emote emote) in moves.indexed)
          shape(cosmetic, i.isOdd, emote),
  ];
  File(_reference).writeAsStringSync(
    '{"seconds":$seconds,"drape":${AvatarModel.drapeAt(seconds)},"poses":[\n'
    '${poses.map(jsonEncode).join(',\n')}\n'
    '],"shapes":[\n'
    '${shapes.map(jsonEncode).join(',\n')}\n'
    '],"auras":[\n'
    '${auras.map(jsonEncode).join(',\n')}\n'
    ']}\n',
  );
}
