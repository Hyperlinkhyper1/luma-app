import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'map_colors.dart';
import 'region_painter.dart';

/// One 512×512 piece of a dimension, as it was on disk when it was listed.
class MapRegion {
  const MapRegion(this.x, this.z, this.modified, this.size);
  final int x;
  final int z;
  final int modified;
  final int size;
}

/// A dimension of a world that has terrain in it.
class WorldDimension {
  WorldDimension(this.id, this.folder, this.regions);

  static const overworld = 'minecraft:overworld';
  static const nether = 'minecraft:the_nether';
  static const end = 'minecraft:the_end';

  final String id;

  /// The folder with its `r.x.z.mca` files.
  final String folder;
  final Map<(int, int), MapRegion> regions;
}

/// Reads what the map shows out of a world's own files. It never writes in the
/// world: finished pieces are kept in luma's own folder for the instance.
class WorldMap {
  const WorldMap._();

  static final _regionName = RegExp(r'^r\.(-?\d+)\.(-?\d+)\.mca$');

  /// The dimensions with terrain: the game's three first, then those of mods
  /// and data packs.
  static Future<List<WorldDimension>> dimensions(String world) =>
      Isolate.run(() => readDimensions(world));

  /// [dimensions] for code that already runs in an isolate.
  static List<WorldDimension> readDimensions(String world) {
    final sep = Platform.pathSeparator;
    final folders = <String, List<String>>{
      // Minecraft 26.1 gave every dimension a folder in `dimensions`. A world
      // from before it can still have the old ones lying around.
      WorldDimension.overworld: ['$world${sep}region'],
      WorldDimension.nether: ['$world${sep}DIM-1${sep}region'],
      WorldDimension.end: ['$world${sep}DIM1${sep}region'],
    };
    void look(Directory dir, String space, String path) {
      for (final child in dir.listSync(followLinks: false)) {
        if (child is! Directory) continue;
        final name = child.path.split(sep).last;
        if (name == 'region') {
          (folders['$space:$path'] ??= []).insert(0, child.path);
        } else if (name != 'entities' && name != 'poi' && name != 'data') {
          look(child, space, path.isEmpty ? name : '$path/$name');
        }
      }
    }

    final root = Directory('$world${sep}dimensions');
    if (root.existsSync()) {
      for (final space in root.listSync(followLinks: false)) {
        if (space is Directory) look(space, space.path.split(sep).last, '');
      }
    }
    final found = <WorldDimension>[];
    for (final MapEntry(key: id, value: options) in folders.entries) {
      for (final folder in options) {
        final regions = _regions(Directory(folder));
        if (regions.isEmpty) continue;
        found.add(WorldDimension(id, folder, regions));
        break;
      }
    }
    return found;
  }

  static Map<(int, int), MapRegion> _regions(Directory folder) {
    final regions = <(int, int), MapRegion>{};
    if (!folder.existsSync()) return regions;
    for (final file in folder.listSync(followLinks: false)) {
      final match = _regionName.firstMatch(
        file.path.split(Platform.pathSeparator).last,
      );
      if (file is! File || match == null) continue;
      final stat = file.statSync();
      if (stat.size <= 8192) continue;
      final x = int.parse(match[1]!), z = int.parse(match[2]!);
      regions[(x, z)] = MapRegion(
        x,
        z,
        stat.modified.millisecondsSinceEpoch,
        stat.size,
      );
    }
    return regions;
  }

  /// One region as RGBA, [kRegionSize] pixels wide divided by [shrink].
  /// [cache] is the folder where finished pieces of this dimension are kept.
  static Future<Uint8List> tile({
    required WorldDimension dimension,
    required MapRegion region,
    required MapColors colors,
    required String cache,
    int shrink = 1,
  }) {
    final folder = dimension.folder;
    final underRoof = dimension.id == WorldDimension.nether;
    final textures = colors.textures;
    final stamp = [region.modified, region.size, colors.fingerprint];
    final (x, z) = (region.x, region.z);
    return Isolate.run(
      () => _tile(folder, x, z, stamp, textures, cache, underRoof, shrink),
    );
  }

  static Uint8List _tile(
    String folder,
    int x,
    int z,
    List<int> stamp,
    Map<String, int> textures,
    String cache,
    bool underRoof,
    int shrink,
  ) {
    final sep = Platform.pathSeparator;
    final kept = File('$cache$sep$x.$z.tile');
    final head = Uint8List.sublistView(Int64List.fromList(stamp));
    var pixels = _kept(kept, head);
    if (pixels == null) {
      pixels = RegionPainter(
        MapColors(textures),
        underRoof: underRoof,
      ).paint(File('$folder${sep}r.$x.$z.mca'));
      try {
        kept.parent.createSync(recursive: true);
        kept.writeAsBytesSync([...head, ...ZLibCodec(level: 3).encode(pixels)]);
      } catch (_) {
        // A full disk only means this piece is drawn again next time.
      }
    }
    return shrink == 1 ? pixels : shrunk(pixels, shrink);
  }

  static Uint8List? _kept(File file, Uint8List head) {
    try {
      final bytes = file.readAsBytesSync();
      for (var i = 0; i < head.length; i++) {
        if (bytes[i] != head[i]) return null;
      }
      final pixels = zlib.decode(Uint8List.sublistView(bytes, head.length));
      if (pixels.length != kRegionSize * kRegionSize * 4) return null;
      return pixels is Uint8List ? pixels : Uint8List.fromList(pixels);
    } catch (_) {
      return null;
    }
  }

  /// Averages every [by]×[by] pixels of a region into one.
  static Uint8List shrunk(Uint8List pixels, int by) {
    final side = kRegionSize ~/ by;
    final out = Uint8List(side * side * 4);
    for (var y = 0; y < side; y++) {
      for (var x = 0; x < side; x++) {
        for (var channel = 0; channel < 4; channel++) {
          var sum = 0;
          for (var dy = 0; dy < by; dy++) {
            var at = ((y * by + dy) * kRegionSize + x * by) * 4 + channel;
            for (var dx = 0; dx < by; dx++, at += 4) {
              sum += pixels[at];
            }
          }
          out[(y * side + x) * 4 + channel] = sum ~/ (by * by);
        }
      }
    }
    return out;
  }

  /// How many pieces are drawn at the same time, leaving most of the computer
  /// to whatever else is running.
  static final workers = math.max(
    1,
    math.min(4, Platform.numberOfProcessors ~/ 3),
  );
}
