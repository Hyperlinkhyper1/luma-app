import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../../../../../converter/schematic/block_colors.dart';
import '../../../../../converter/schematic/schematic_model.dart';
import '../../../../../converter/schematic/textures/texture_pack_source.dart';
import '../mc_paths.dart';

/// How a block looks from above. [tint] says which of the biome's colours it
/// takes on.
enum MapTint { none, grass, foliage, water, seeThrough }

/// The colours of the world map. They are the average of each block's own
/// texture, worked out on this device from the player's copy of the game, with
/// the schematic viewer's hand-picked colours when there is no copy.
class MapColors {
  MapColors(this.textures);

  /// Average colour by texture name, such as `oak_log_top`.
  final Map<String, int> textures;

  /// Changes when the same terrain would be drawn differently.
  late final int fingerprint = () {
    var hash = _look;
    for (final name in textures.keys.toList()..sort()) {
      for (final unit in name.codeUnits) {
        hash = (hash * 31 + unit) & 0x3FFFFFFF;
      }
      hash = (hash * 31 + textures[name]!) & 0x3FFFFFFF;
    }
    return hash;
  }();

  /// Raise when the drawing itself changes, so kept tiles are drawn again.
  static const _look = 1;

  static Future<MapColors>? _loading;
  static Future<MapColors> load() => _loading ??= _load();

  static Future<MapColors> _load() async {
    try {
      final saved = await loadSavedTextureSourcePath();
      final jar = saved != null && saved.toLowerCase().endsWith('.jar')
          ? saved
          : (await findTextureSources())
                .where((s) => !s.isResourcePack)
                .firstOrNull
                ?.path;
      if (jar == null) {
        // Asked again next time: the first launch downloads a jar.
        _loading = null;
        return MapColors(const {});
      }
      final stat = await File(jar).stat();
      final key = '$jar|${stat.size}|${stat.modified.millisecondsSinceEpoch}';
      final root = await McPaths.root();
      final cache = File(
        '${root.path}${Platform.pathSeparator}map_colors.json',
      );
      try {
        final json = jsonDecode(await cache.readAsString());
        if (json['key'] == key) {
          return MapColors((json['colors'] as Map).cast<String, int>());
        }
      } catch (_) {
        // Not made yet, or unreadable: worked out below.
      }
      final colors = await Isolate.run(() => averages(jar));
      await cache.writeAsString(jsonEncode({'key': key, 'colors': colors}));
      return MapColors(colors);
    } catch (e) {
      debugPrint('World map colours unavailable: $e');
      _loading = null;
      return MapColors(const {});
    }
  }

  @visibleForTesting
  static Map<String, int> averages(String jar) {
    const folder = 'assets/minecraft/textures/block/';
    final input = InputFileStream(jar);
    try {
      final colors = <String, int>{};
      for (final entry in ZipDecoder().decodeStream(input)) {
        final path = entry.name;
        if (!path.startsWith(folder) || !path.endsWith('.png')) continue;
        try {
          final picture = img.decodePng(entry.content);
          if (picture == null) continue;
          num r = 0, g = 0, b = 0, a = 0;
          for (final pixel in picture.convert(
            format: img.Format.uint8,
            numChannels: 4,
          )) {
            r += pixel.r * pixel.a;
            g += pixel.g * pixel.a;
            b += pixel.b * pixel.a;
            a += pixel.a;
          }
          if (a == 0) continue;
          colors[path.substring(folder.length, path.length - 4)] =
              0xFF000000 |
              (r / a).round() << 16 |
              (g / a).round() << 8 |
              (b / a).round();
        } catch (_) {
          // One unreadable picture leaves that block its hand-picked colour.
        }
      }
      return colors;
    } finally {
      input.closeSync();
    }
  }

  final _looks = <String, (int, MapTint)>{};

  /// The colour of a block and what its biome does to it. Small plants and
  /// other things that barely cover the ground are seen through.
  (int, MapTint) of(String id) => _looks[id] ??= _of(id);

  (int, MapTint) _of(String id) {
    final colon = id.indexOf(':');
    var name = id.substring(colon + 1);
    if (_seeThrough.contains(name) || _seeThroughName.hasMatch(name)) {
      return (0, MapTint.seeThrough);
    }
    if (_water.contains(name)) return (0, MapTint.water);
    if (name == 'grass_block') return (0xFFA0A0A0, MapTint.grass);
    if (_ownLeaves[name] case final int color?) return (color, MapTint.none);
    if (_tintedLeaves.contains(name)) return (0xFF909090, MapTint.foliage);
    if (_crops[name] case final int color?) return (color, MapTint.none);

    for (final prefix in const ['waxed_', 'infested_']) {
      if (name.startsWith(prefix)) name = name.substring(prefix.length);
    }
    if (_texture(name) case final int color?) return (color, MapTint.none);
    return (
      BlockColors.of(BlockState('minecraft:$name')).toARGB32() | 0xFF000000,
      MapTint.none,
    );
  }

  int? _texture(String name) {
    int? direct(String n) =>
        textures[_sameTexture[n]] ?? textures['${n}_top'] ?? textures[n];
    if (direct(name) case final int color?) return color;
    for (final (suffix, instead) in _families) {
      if (!name.endsWith(suffix)) continue;
      final base = name.substring(0, name.length - suffix.length);
      for (final guess
          in instead.isEmpty
              ? [base, '${base}s', '${base}_planks', '${base}_block']
              : ['$base$instead']) {
        if (direct(guess) case final int color?) return color;
      }
    }
    return null;
  }

  static const _families = [
    ('_stairs', ''),
    ('_slab', ''),
    ('_wall', ''),
    ('_fence_gate', ''),
    ('_fence', ''),
    ('_pressure_plate', ''),
    ('_shelf', ''),
    ('_wood', '_log'),
    ('_hyphae', '_stem'),
    ('_carpet', '_wool'),
    ('_bed', '_wool'),
    ('_stained_glass_pane', '_stained_glass'),
    ('_door', '_door_top'),
  ];

  static const _sameTexture = {
    'snow_block': 'snow',
    'powder_snow': 'powder_snow',
    'magma_block': 'magma',
    'smooth_quartz': 'quartz_block_bottom',
    'smooth_sandstone': 'sandstone_top',
    'smooth_red_sandstone': 'red_sandstone_top',
    'moss_carpet': 'moss_block',
    'pale_moss_carpet': 'pale_moss_block',
    'water_cauldron': 'cauldron_top',
    'lava': 'lava_still',
    'dirt_path': 'dirt_path_top',
    'grass_path': 'dirt_path_top',
    'farmland': 'farmland',
    'crimson_nylium': 'crimson_nylium',
    'warped_nylium': 'warped_nylium',
  };

  static const _water = {
    'water',
    'flowing_water',
    'bubble_column',
    'kelp',
    'kelp_plant',
    'seagrass',
    'tall_seagrass',
  };

  static const _ownLeaves = {
    'spruce_leaves': 0xFF3B5E3B,
    'birch_leaves': 0xFF5A7A3C,
  };

  static const _tintedLeaves = {
    'oak_leaves',
    'jungle_leaves',
    'acacia_leaves',
    'dark_oak_leaves',
    'mangrove_leaves',
    'vine',
  };

  static const _crops = {
    'wheat': 0xFFA8943F,
    'carrots': 0xFF4E7D28,
    'potatoes': 0xFF4E7D28,
    'beetroots': 0xFF55752E,
    'lily_pad': 0xFF20821F,
  };

  static const _seeThrough = {
    'air',
    'cave_air',
    'void_air',
    'barrier',
    'light',
    'structure_void',
    'moving_piston',
    'grass',
    'short_grass',
    'tall_grass',
    'fern',
    'large_fern',
    'bush',
    'firefly_bush',
    'dead_bush',
    'short_dry_grass',
    'tall_dry_grass',
    'leaf_litter',
    'dandelion',
    'golden_dandelion',
    'poppy',
    'blue_orchid',
    'allium',
    'azure_bluet',
    'oxeye_daisy',
    'cornflower',
    'lily_of_the_valley',
    'wither_rose',
    'sunflower',
    'lilac',
    'rose_bush',
    'peony',
    'pink_petals',
    'wildflowers',
    'torchflower',
    'pitcher_plant',
    'open_eyeblossom',
    'closed_eyeblossom',
    'brown_mushroom',
    'red_mushroom',
    'crimson_roots',
    'warped_roots',
    'nether_sprouts',
    'crimson_fungus',
    'warped_fungus',
    'hanging_roots',
    'glow_lichen',
    'sculk_vein',
    'redstone_wire',
    'tripwire',
    'tripwire_hook',
    'lever',
    'ladder',
    'torch',
    'wall_torch',
    'fire',
    'soul_fire',
    'end_rod',
    'flower_pot',
    'chain',
    'iron_chain',
  };

  static final _seeThroughName = RegExp(
    r'^potted_|_(torch|button|sign|tulip|sapling|propagule|banner|skull|head|fan|candle)$',
  );
}

/// The grass, leaf and water colours of a biome.
class BiomeTint {
  const BiomeTint(this.grass, this.foliage, [this.water = 0x3F76E4]);
  final int grass;
  final int foliage;
  final int water;

  static BiomeTint of(String id) =>
      _byName[id.substring(id.indexOf(':') + 1)] ?? _plains;

  /// Biomes were numbers until Minecraft 1.18.
  static BiomeTint ofNumber(int id) =>
      of(_numbers[id] ?? _numbers[id - 128] ?? 'plains');

  static const _plains = BiomeTint(0x91BD59, 0x77AB2F);
  static const _ocean = BiomeTint(0x8EB971, 0x71A74D);
  static const _dry = BiomeTint(0xBFB755, 0xAEA42A);
  static const _badlands = BiomeTint(0x90814D, 0x9E814D);
  static const _forest = BiomeTint(0x79C05A, 0x59AE30);
  static const _birch = BiomeTint(0x88BB67, 0x6BA941);
  static const _taiga = BiomeTint(0x86B783, 0x68A464);
  static const _snowy = BiomeTint(0x80B497, 0x60A17B, 0x3D57D6);
  static const _jungle = BiomeTint(0x59C93C, 0x30BB0B);
  static const _windy = BiomeTint(0x8AB689, 0x6DA36B);

  static const _byName = {
    'desert': _dry,
    'savanna': _dry,
    'savanna_plateau': _dry,
    'windswept_savanna': _dry,
    'nether_wastes': _dry,
    'badlands': _badlands,
    'wooded_badlands': _badlands,
    'eroded_badlands': _badlands,
    'forest': _forest,
    'flower_forest': _forest,
    'birch_forest': _birch,
    'old_growth_birch_forest': _birch,
    'dark_forest': BiomeTint(0x507A32, 0x59AE30),
    'pale_garden': BiomeTint(0x778272, 0x878D76, 0x76889D),
    'taiga': _taiga,
    'old_growth_spruce_taiga': _taiga,
    'old_growth_pine_taiga': BiomeTint(0x86B87F, 0x68A55F),
    'snowy_taiga': _snowy,
    'snowy_plains': BiomeTint(0x80B497, 0x60A17B),
    'ice_spikes': BiomeTint(0x80B497, 0x60A17B),
    'snowy_slopes': BiomeTint(0x80B497, 0x60A17B),
    'grove': BiomeTint(0x80B497, 0x60A17B),
    'jagged_peaks': BiomeTint(0x80B497, 0x60A17B),
    'frozen_peaks': BiomeTint(0x80B497, 0x60A17B),
    'snowy_beach': BiomeTint(0x83B593, 0x64A278, 0x3D57D6),
    'jungle': _jungle,
    'bamboo_jungle': _jungle,
    'sparse_jungle': BiomeTint(0x64C73F, 0x3EB80F),
    'mushroom_fields': BiomeTint(0x55C93F, 0x2BBB0F),
    'swamp': BiomeTint(0x6A7039, 0x6A7039, 0x617B64),
    'mangrove_swamp': BiomeTint(0x6A7039, 0x8DB127, 0x3A7A6A),
    'cherry_grove': BiomeTint(0xB6DB61, 0xB6DB61, 0x5DB7EF),
    'meadow': BiomeTint(0x83BB6D, 0x63A948, 0x0E4ECF),
    'windswept_hills': _windy,
    'windswept_gravelly_hills': _windy,
    'windswept_forest': _windy,
    'stony_shore': _windy,
    'river': _ocean,
    'ocean': _ocean,
    'deep_ocean': _ocean,
    'warm_ocean': BiomeTint(0x8EB971, 0x71A74D, 0x43D5EE),
    'lukewarm_ocean': BiomeTint(0x8EB971, 0x71A74D, 0x45ADF2),
    'deep_lukewarm_ocean': BiomeTint(0x8EB971, 0x71A74D, 0x45ADF2),
    'cold_ocean': BiomeTint(0x8EB971, 0x71A74D, 0x3D57D6),
    'deep_cold_ocean': BiomeTint(0x8EB971, 0x71A74D, 0x3D57D6),
    'frozen_ocean': BiomeTint(0x80B497, 0x60A17B, 0x3938C9),
    'deep_frozen_ocean': BiomeTint(0x80B497, 0x60A17B, 0x3938C9),
    'frozen_river': BiomeTint(0x80B497, 0x60A17B, 0x3938C9),
  };

  static const _numbers = {
    0: 'ocean',
    1: 'plains',
    2: 'desert',
    3: 'windswept_hills',
    4: 'forest',
    5: 'taiga',
    6: 'swamp',
    7: 'river',
    10: 'frozen_ocean',
    11: 'frozen_river',
    12: 'snowy_plains',
    13: 'snowy_plains',
    14: 'mushroom_fields',
    15: 'mushroom_fields',
    17: 'desert',
    18: 'forest',
    19: 'taiga',
    20: 'windswept_hills',
    21: 'jungle',
    22: 'jungle',
    23: 'sparse_jungle',
    24: 'deep_ocean',
    25: 'stony_shore',
    26: 'snowy_beach',
    27: 'birch_forest',
    28: 'birch_forest',
    29: 'dark_forest',
    30: 'snowy_taiga',
    31: 'snowy_taiga',
    32: 'old_growth_pine_taiga',
    33: 'old_growth_pine_taiga',
    34: 'windswept_forest',
    35: 'savanna',
    36: 'savanna_plateau',
    37: 'badlands',
    38: 'wooded_badlands',
    39: 'badlands',
    44: 'warm_ocean',
    45: 'lukewarm_ocean',
    46: 'cold_ocean',
    47: 'warm_ocean',
    48: 'deep_lukewarm_ocean',
    49: 'deep_cold_ocean',
    50: 'deep_frozen_ocean',
    168: 'bamboo_jungle',
    169: 'bamboo_jungle',
  };
}
