import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';

import '../../../../../converter/schematic/textures/texture_pack_source.dart';
import '../../../game_tools/minecraft/data/skin_model.dart';
import 'wardrobe_views.dart';

const _stevePaths = [
  'assets/minecraft/textures/entity/player/wide/steve.png',
  'assets/minecraft/textures/entity/steve.png',
];

/// Who the wardrobe cards show things on: the player's own skin.
typedef Mannequin = ({McSkin skin, bool slim});

/// The figure on wardrobe cards while the player's own skin isn't known.
/// Starts as luma's procedural Steve look-alike so it paints immediately and
/// never bundles Mojang art, then swaps in Steve from the user's own Minecraft
/// jar when one is on disk.
final ValueNotifier<McSkin> wardrobeMannequin = ValueNotifier<McSkin>(
  mannequinSkin(),
);

Future<void>? _loadingMannequin;

/// Looks once for a local Minecraft client jar and borrows its Steve texture
/// for [wardrobeMannequin]. Silently keeps the procedural fallback if none is
/// available.
Future<void> loadWardrobeMannequin() => _loadingMannequin ??= _load();

Future<void> _load() async {
  if (kIsWeb) return;
  try {
    final saved = await loadSavedTextureSourcePath();
    final sources = await findTextureSources();
    final jarPaths = <String>[
      if (saved != null && saved.toLowerCase().endsWith('.jar')) saved,
      for (final s in sources)
        if (!s.isResourcePack && s.path != saved) s.path,
    ];
    for (final path in jarPaths) {
      final bytes = await Isolate.run(() => _readStevePng(path));
      if (bytes == null) continue;
      final skin = McSkin.fromPng(bytes);
      if (skin != null) {
        wardrobeMannequin.value = skin;
        return;
      }
    }
  } catch (_) {
    // Keep the procedural Steve fallback.
  }
}

Uint8List? _readStevePng(String jarPath) {
  final input = InputFileStream(jarPath);
  try {
    final archive = ZipDecoder().decodeStream(input);
    for (final path in _stevePaths) {
      final entry = archive.findFile(path);
      if (entry != null && entry.isFile) {
        return Uint8List.fromList(entry.content as List<int>);
      }
    }
    return null;
  } catch (_) {
    return null;
  } finally {
    input.closeSync();
  }
}
