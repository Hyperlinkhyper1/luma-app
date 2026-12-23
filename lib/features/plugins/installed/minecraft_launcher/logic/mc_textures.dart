import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import '../../text_library/minecraft/vanilla_assets.dart';

/// Minecraft's own block and item pictures for the launcher's pages, read at
/// runtime from a game jar on this device. None of them ship with luma.
///
/// Until they are in, and when there is no jar, [block] answers with a
/// look-alike luma paints itself and [item] with nothing.
class McTextures extends ChangeNotifier {
  McTextures._();
  static final instance = McTextures._();

  static const _blocks = {
    'grass_block_side',
    'grass_block_side_overlay',
    'grass_block_snow',
    'dirt',
    'stone',
    'bedrock',
    'coal_ore',
    'iron_ore',
    'copper_ore',
    'gold_ore',
    'redstone_ore',
    'lapis_ore',
    'diamond_ore',
    'gold_block',
    'white_wool',
    'oak_planks',
    'oak_log',
    'short_grass',
    'poppy',
    'dandelion',
    'cornflower',
    'red_tulip',
    'brown_mushroom',
    'red_mushroom',
  };

  static const _items = {
    'experience_bottle',
    'oak_door',
    'clock_00',
    'diamond_pickaxe',
    'blaze_powder',
    'nether_star',
    'writable_book',
  };

  final _loaded = <String, ui.Image>{};
  final _painted = <String, ui.Image>{};
  Future<void>? _loading;

  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    if (kIsWeb) return;
    try {
      final assets = await loadVanillaAssets([
        for (final name in _blocks) 'textures/block/$name.png',
        for (final name in _items) 'textures/item/$name.png',
      ]);
      if (assets == null) return;
      for (final MapEntry(key: path, value: data) in assets.files.entries) {
        try {
          final codec = await ui.instantiateImageCodec(base64Decode(data));
          _loaded[path.substring('textures/'.length, path.length - 4)] =
              (await codec.getNextFrame()).image;
          codec.dispose();
        } catch (_) {
          // The painted one stays for a picture that can't be read.
        }
      }
      notifyListeners();
    } catch (e) {
      debugPrint('Minecraft textures unavailable: $e');
    }
  }

  ui.Image block(String name) =>
      _loaded['block/$name'] ?? (_painted[name] ??= _paint(name));

  ui.Image? item(String name) => _loaded['item/$name'];
}

/// A repeatable number from 0 to 1 for a spot in the world, so the same day
/// always has the same ores and flowers.
double worldNoise(int x, int y, [int salt = 0]) {
  var h = (x * 374761393 + y * 668265263 + salt * 1274126177) & 0x7fffffff;
  h = ((h ^ (h >> 13)) * 1103515245) & 0x7fffffff;
  return ((h ^ (h >> 16)) & 0xffff) / 0xffff;
}

const _dirt = [0xFF866043, 0xFF79553A, 0xFF966C4A, 0xFF593D29];
const _stone = [0xFF7F7F7F, 0xFF747474, 0xFF8B8B8B, 0xFF686868];
const _bedrock = [0xFF565656, 0xFF333333, 0xFF7A7A7A, 0xFF1F1F1F];
const _wool = [0xFFEDEDED, 0xFFE2E2E2, 0xFFF6F6F6, 0xFFD3D3D3];
const _gold = [0xFFF8D64A, 0xFFF1C531, 0xFFFFE878, 0xFFDDA91F];
const _planks = [0xFFA98552, 0xFF9C7847, 0xFFB8945F, 0xFF7A5B33];
const _log = [0xFF6B5130, 0xFF5B4426, 0xFF7A5E3A, 0xFF43311B];
const _grass = [0xFF7DBB4E, 0xFF6BA63F, 0xFF90CC60, 0xFF5B9236];
const _snow = [0xFFF4FAFF, 0xFFE6F0FA, 0xFFFFFFFF, 0xFFD6E4F2];

const _ores = {
  'coal_ore': 0xFF2B2B2B,
  'iron_ore': 0xFFD8AF93,
  'copper_ore': 0xFFE0734D,
  'gold_ore': 0xFFFCDC4B,
  'redstone_ore': 0xFFE01B1B,
  'lapis_ore': 0xFF2A5BC4,
  'diamond_ore': 0xFF5DECF5,
};

const _flowers = {
  'poppy': 0xFFE03A30,
  'dandelion': 0xFFFFD93B,
  'cornflower': 0xFF5C87E8,
  'red_tulip': 0xFFD8402C,
  'brown_mushroom': 0xFF99745C,
  'red_mushroom': 0xFFD83A33,
};

ui.Image _paint(String name) {
  final salt = name.codeUnits.fold(7, (a, b) => (a * 31 + b) & 0xffff);
  int grain(List<int> shades, int x, int y) {
    final n = worldNoise(x, y, salt);
    return shades[n < 0.45
        ? 0
        : n < 0.72
        ? 1
        : n < 0.92
        ? 2
        : 3];
  }

  int fringe(int x) => 3 + (worldNoise(x, 0, 5) * 2.6).floor();

  int? pixel(int x, int y) {
    if (_ores[name] case final int ore?) {
      final vein = worldNoise(x ~/ 3, y ~/ 3, salt) > 0.68;
      final edge = x < 2 || y < 2 || x > 13 || y > 13;
      return vein && !edge && worldNoise(x, y, 3) > 0.25
          ? ore
          : grain(_stone, x, y);
    }
    if (_flowers[name] case final int petal?) {
      if (y >= 6 && y <= 9 && x >= 6 && x <= 9) {
        final corner = (x == 6 || x == 9) && (y == 6 || y == 9);
        return corner ? null : petal;
      }
      return y > 9 && x == 8 ? 0xFF3E7A2B : null;
    }
    return switch (name) {
      'dirt' => grain(_dirt, x, y),
      'stone' => grain(_stone, x, y),
      'bedrock' => grain(_bedrock, x ~/ 2, y ~/ 2),
      'white_wool' => grain(_wool, x, y),
      'gold_block' =>
        x == 0 || y == 0
            ? _gold[2]
            : x == 15 || y == 15
            ? _gold[3]
            : grain(_gold, x ~/ 3, y),
      'oak_planks' =>
        y % 4 == 3 || x == (y ~/ 4) % 2 * 8 + 3
            ? _planks[3]
            : grain(_planks, x ~/ 4, y),
      'oak_log' => grain(_log, x, y ~/ 4),
      'grass_block_side' =>
        y < fringe(x) ? grain(_grass, x, y) : grain(_dirt, x, y),
      'grass_block_snow' =>
        y < fringe(x) ? grain(_snow, x, y) : grain(_dirt, x, y),
      'grass_block_side_overlay' => null,
      'short_grass' =>
        y > 15 - (worldNoise(x, 1, 9) * 11).floor() && x.isOdd
            ? 0xFFB4B4B4
            : null,
      _ => null,
    };
  }

  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  final paint = ui.Paint()..isAntiAlias = false;
  for (var y = 0; y < 16; y++) {
    for (var x = 0; x < 16; x++) {
      final color = pixel(x, y);
      if (color == null) continue;
      canvas.drawRect(
        ui.Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1),
        paint..color = ui.Color(color),
      );
    }
  }
  final picture = recorder.endRecording();
  try {
    return picture.toImageSync(16, 16);
  } finally {
    picture.dispose();
  }
}
