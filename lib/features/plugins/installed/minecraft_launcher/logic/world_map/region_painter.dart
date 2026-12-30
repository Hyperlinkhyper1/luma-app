import 'dart:io';
import 'dart:typed_data';

import '../../../../../converter/schematic/legacy_blocks.dart';
import '../nbt_bytes.dart';
import 'map_colors.dart';

/// Blocks along one side of a region file.
const kRegionSize = 512;

/// The height of a column that isn't drawn.
const kNoHeight = -0x80000000;

/// Draws one `r.x.z.mca` file from above, one pixel per block, as RGBA. Parts
/// of it the game has not made yet stay see-through. [underRoof] is for the
/// Nether: it looks below the bedrock ceiling instead of at it.
class RegionPainter {
  RegionPainter(this.colors, {this.underRoof = false});

  final MapColors colors;
  final bool underRoof;

  final _color = Uint32List(kRegionSize * kRegionSize);
  final _height = Int32List(kRegionSize * kRegionSize);

  Uint8List paint(File region) {
    _color.fillRange(0, _color.length, 0);
    _height.fillRange(0, _height.length, kNoHeight);
    final file = region.openSync();
    try {
      final length = file.lengthSync();
      if (length >= 8192) {
        final header = ByteData.sublistView(file.readSync(4096));
        for (var i = 0; i < 1024; i++) {
          final entry = header.getUint32(i * 4);
          if (entry == 0) continue;
          try {
            final chunk = _read(file, length, region, i, (entry >> 8) * 4096);
            if (chunk != null) _paintChunk(_Chunk(chunk), i % 32, i ~/ 32);
          } catch (_) {
            // A broken chunk, or one the game is writing, leaves a hole.
          }
        }
      }
    } finally {
      file.closeSync();
    }
    return shadeTerrain(_color, _height);
  }

  static Uint8List? _read(
    RandomAccessFile file,
    int length,
    File region,
    int index,
    int offset,
  ) {
    if (offset < 8192 || offset + 5 > length) return null;
    file.setPositionSync(offset);
    final head = ByteData.sublistView(file.readSync(5));
    final size = head.getUint32(0) - 1;
    var compression = head.getUint8(4);
    final Uint8List packed;
    if (compression & 128 != 0) {
      // Too big for the region file, so it has a file of its own.
      compression &= 127;
      final name = region.uri.pathSegments.last.split('.');
      final x = int.parse(name[1]) * 32 + index % 32;
      final z = int.parse(name[2]) * 32 + index ~/ 32;
      packed = File(
        '${region.parent.path}${Platform.pathSeparator}c.$x.$z.mcc',
      ).readAsBytesSync();
    } else {
      if (size <= 0 || offset + 5 + size > length) return null;
      packed = file.readSync(size);
    }
    final plain = switch (compression) {
      1 => gzip.decode(packed),
      2 => zlib.decode(packed),
      3 => packed,
      _ => null,
    };
    return plain == null || plain is Uint8List
        ? plain as Uint8List?
        : Uint8List.fromList(plain);
  }

  void _paintChunk(_Chunk chunk, int chunkX, int chunkZ) {
    if (!chunk.finished) return;
    final sections = chunk.sections..sort((a, b) => b.y.compareTo(a.y));
    final origin = chunkZ * 16 * kRegionSize + chunkX * 16;

    // Per column: the water found on the way down, and whether it is done.
    final waterTop = Int32List(256)..fillRange(0, 256, kNoHeight);
    final waterTint = Int32List(256);
    final done = Uint8List(256);
    final open = Uint8List(256);
    if (!underRoof) open.fillRange(0, 256, 1);
    var left = 256;

    for (final section in sections) {
      if (left == 0) break;
      if (underRoof && section.y > 7) continue;
      final looks = [for (final name in section.palette) colors.of(name)];
      final wet = section.wet;
      if (!looks.any((l) => l.$2 != MapTint.seeThrough)) {
        open.fillRange(0, 256, 1);
        continue;
      }
      for (var column = 0; column < 256; column++) {
        if (done[column] != 0) continue;
        for (var y = 15; y >= 0; y--) {
          final block = section.block(y << 8 | column);
          if (block >= looks.length) continue;
          var (color, tint) = looks[block];
          if (tint == MapTint.seeThrough) {
            open[column] = 1;
            if (!wet[block]) continue;
            tint = MapTint.water;
          }
          if (open[column] == 0) continue;
          final height = section.y * 16 + y;
          if (tint == MapTint.water) {
            if (waterTop[column] == kNoHeight) {
              waterTop[column] = height;
              waterTint[column] = chunk.biome(section, column, y).water;
            }
            continue;
          }
          color = switch (tint) {
            MapTint.grass => multiplyColor(
              color,
              chunk.biome(section, column, y).grass,
            ),
            MapTint.foliage => multiplyColor(
              color,
              chunk.biome(section, column, y).foliage,
            ),
            _ => color,
          };
          var top = height;
          if (waterTop[column] != kNoHeight) {
            top = waterTop[column];
            final depth = top - height;
            final cover = depth > 14 ? 0.92 : 0.5 + depth * 0.03;
            color = mixColor(color, multiplyColor(0xD0D0D0, waterTint[column]), cover);
          }
          _put(origin, column, color, top);
          done[column] = 1;
          left--;
          break;
        }
      }
    }
    for (var column = 0; column < 256; column++) {
      if (done[column] != 0) continue;
      if (waterTop[column] != kNoHeight) {
        _put(
          origin,
          column,
          multiplyColor(0xD0D0D0, waterTint[column]),
          waterTop[column],
        );
      } else if (open[column] == 0 && sections.isNotEmpty) {
        // Solid from the floor to the roof.
        _put(origin, column, 0x2A1414, 127);
      }
    }
  }

  void _put(int origin, int column, int color, int height) {
    final at = origin + (column >> 4) * kRegionSize + (column & 15);
    _color[at] = 0xFF000000 | color;
    _height[at] = height;
  }
}

/// Slopes facing north-west catch the light, the others fall into shade.
///
/// [colors] and [heights] cover a whole region; a colour of 0 stays
/// see-through and a height of [kNoHeight] gives no slope.
Uint8List shadeTerrain(Uint32List colors, Int32List heights) {
  final out = Uint8List(colors.length * 4);
  for (var z = 0; z < kRegionSize; z++) {
    for (var x = 0; x < kRegionSize; x++) {
      final at = z * kRegionSize + x;
      final color = colors[at];
      if (color == 0) continue;
      final here = heights[at];
      // The first row and column take their slope from the next one, so the
      // edges of two regions don't show as a line.
      final north = z > 0 ? at - kRegionSize : at;
      final west = x > 0 ? at - 1 : at;
      int rise(int low, int step) {
        final a = heights[low], b = low == at ? heights[at + step] : here;
        return a == kNoHeight || b == kNoHeight ? 0 : b - a;
      }

      final slope = rise(north, kRegionSize) + rise(west, 1) * 0.6;
      final light = 1 + (slope * 0.07).clamp(-0.3, 0.2);
      out[at * 4] = _lit(color >> 16 & 0xFF, light);
      out[at * 4 + 1] = _lit(color >> 8 & 0xFF, light);
      out[at * 4 + 2] = _lit(color & 0xFF, light);
      out[at * 4 + 3] = 255;
    }
  }
  return out;
}

int _lit(int channel, double light) {
  final v = (channel * light).round();
  return v > 255 ? 255 : v;
}

/// [a] tinted with [b].
int multiplyColor(int a, int b) =>
    ((a >> 16 & 0xFF) * (b >> 16 & 0xFF) ~/ 255) << 16 |
    ((a >> 8 & 0xFF) * (b >> 8 & 0xFF) ~/ 255) << 8 |
    (a & 0xFF) * (b & 0xFF) ~/ 255;

/// From [a] at 0 to [b] at 1.
int mixColor(int a, int b, double t) {
  int channel(int shift) {
    final from = a >> shift & 0xFF;
    return (from + ((b >> shift & 0xFF) - from) * t).round() << shift;
  }

  return channel(16) | channel(8) | channel(0);
}

class _Section {
  int y = 0;
  List<String> palette = const [];

  /// Which palette entries stand in water.
  List<bool> wet = const [];
  List<String> biomes = const [];
  _Packed? biomeData;
  _Packed? blockData;

  /// Before 1.13: numbers instead of names.
  Uint8List? _blocks;
  Uint8List? _add;
  Uint8List? _meta;
  Uint16List? _numbered;

  int block(int index) => _numbered?[index] ?? blockData?.at(index) ?? 0;

  static int _nibble(Uint8List? data, int index) => data == null
      ? 0
      : index.isEven
      ? data[index >> 1] & 15
      : data[index >> 1] >> 4;

  static final _names = <int, String>{};

  void nameNumbers() {
    final blocks = _blocks;
    if (blocks == null) return;
    final seen = <int, int>{};
    final names = <String>[];
    final numbered = Uint16List(4096);
    for (var i = 0; i < 4096; i++) {
      final key = (blocks[i] | _nibble(_add, i) << 8) << 4 | _nibble(_meta, i);
      numbered[i] = seen[key] ??= () {
        names.add(
          _names[key] ??=
              LegacyBlocks.fromLegacy(key >> 4, key & 15)?.name ??
              LegacyBlocks.fromLegacy(key >> 4, 0)?.name ??
              'minecraft:unknown_${key >> 4}',
        );
        return names.length - 1;
      }();
    }
    _numbered = numbered;
    palette = names;
    wet = List.filled(names.length, false);
  }
}

/// Numbers packed into longs. Until 1.16 one could be split over two of them.
class _Packed {
  _Packed(this.data, this.start, this.length);
  final ByteData data;
  final int start;
  final int length;
  int bits = 4;
  bool split = false;

  int at(int index) {
    final mask = (1 << bits) - 1;
    if (split) {
      final bit = index * bits;
      final long = bit >> 6, offset = bit & 63;
      if (long >= length) return 0;
      var value = data.getInt64(start + long * 8) >>> offset;
      if (offset + bits > 64 && long + 1 < length) {
        value |= data.getInt64(start + long * 8 + 8) << (64 - offset);
      }
      return value & mask;
    }
    final perLong = 64 ~/ bits;
    final long = index ~/ perLong;
    if (long >= length) return 0;
    return data.getInt64(start + long * 8) >>> (index % perLong * bits) & mask;
  }
}

/// The parts of a chunk a map needs, from every version since region files.
class _Chunk {
  _Chunk(Uint8List bytes) : _nbt = NbtCursor(bytes) {
    _nbt.enterRoot();
    _nbt.compound((name, type) {
      if (name == 'Level' && type == 10) {
        _nbt.compound(_field);
      } else {
        _field(name, type);
      }
    });
    for (final section in sections) {
      section.nameNumbers();
      section.blockData
        ?..bits = _bitsFor(section.palette.length, 4)
        ..split = _version < 2529;
      section.biomeData?.bits = _bitsFor(section.biomes.length, 1);
    }
  }

  final NbtCursor _nbt;
  final sections = <_Section>[];
  int _version = 0;
  String? _status;
  List<int>? _biomeNumbers;

  bool get finished => const {
    null,
    'minecraft:full',
    'full',
    'fullchunk',
    'postprocessed',
  }.contains(_status);

  static int _bitsFor(int count, int least) {
    final bits = (count - 1).bitLength;
    return bits < least ? least : bits;
  }

  BiomeTint biome(_Section section, int column, int y) {
    final quarter = (column >> 6) << 2 | (column & 15) >> 2;
    if (section.biomes.isNotEmpty) {
      final index = section.biomeData?.at((y >> 2) << 4 | quarter) ?? 0;
      return BiomeTint.of(
        section.biomes[index < section.biomes.length ? index : 0],
      );
    }
    final numbers = _biomeNumbers;
    if (numbers == null || numbers.isEmpty) return BiomeTint.of('plains');
    final at = numbers.length == 256
        ? column
        : (section.y * 4 + (y >> 2)) << 4 | quarter;
    return BiomeTint.ofNumber(at >= 0 && at < numbers.length ? numbers[at] : 1);
  }

  void _field(String name, int type) {
    switch (name) {
      case 'DataVersion':
        _version = _nbt.integer(type) ?? 0;
      case 'Status' when type == 8:
        _status = _nbt.string();
      case 'Biomes' when type == 11:
        _biomeNumbers = [for (var i = _nbt.i32(); i > 0; i--) _nbt.i32()];
      case 'Biomes' when type == 7:
        _biomeNumbers = _byteArray();
      case 'sections' || 'Sections' when type == 9:
        _nbt.compounds((_) {
          final section = _Section();
          _nbt.compound((name, type) => _sectionField(section, name, type));
          sections.add(section);
        });
    }
  }

  void _sectionField(_Section section, String name, int type) {
    switch (name) {
      case 'Y':
        section.y = _nbt.integer(type) ?? 0;
      case 'Palette' when type == 9:
        _palette(section);
      case 'BlockStates' when type == 12:
        section.blockData = _longs();
      case 'block_states' when type == 10:
        _nbt.compound((name, type) {
          if (name == 'palette' && type == 9) _palette(section);
          if (name == 'data' && type == 12) section.blockData = _longs();
        });
      case 'biomes' when type == 10:
        _nbt.compound((name, type) {
          if (name == 'palette' && type == 9) {
            final element = _nbt.u8();
            final count = _nbt.i32();
            section.biomes = [
              for (var i = 0; i < count; i++)
                if (element == 8) _nbt.string(),
            ];
          }
          if (name == 'data' && type == 12) section.biomeData = _longs();
        });
      case 'Blocks' when type == 7:
        section._blocks = _byteArray();
      case 'Add' when type == 7:
        section._add = _byteArray();
      case 'Data' when type == 7:
        section._meta = _byteArray();
    }
  }

  void _palette(_Section section) {
    final names = <String>[];
    final wet = <bool>[];
    _nbt.compounds((_) {
      var block = 'minecraft:air';
      var inWater = false;
      _nbt.compound((name, type) {
        if (name == 'Name' && type == 8) block = _nbt.string();
        if (name == 'Properties' && type == 10) {
          _nbt.compound((name, type) {
            if (name == 'waterlogged' && type == 8) {
              inWater = _nbt.string() == 'true';
            }
          });
        }
      });
      names.add(block);
      wet.add(inWater);
    });
    section
      ..palette = names
      ..wet = wet;
  }

  _Packed _longs() {
    final length = _nbt.i32();
    final start = _nbt.pos;
    _nbt.pos += length * 8;
    return _Packed(_nbt.data, start, length);
  }

  Uint8List _byteArray() {
    final length = _nbt.i32();
    _nbt.pos += length;
    return Uint8List.sublistView(_nbt.bytes, _nbt.pos - length, _nbt.pos);
  }
}
