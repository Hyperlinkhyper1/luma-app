import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../../../../../converter/schematic/legacy_blocks.dart';
import '../nbt_bytes.dart';
import 'map_colors.dart';
import 'region_painter.dart';

/// Draws one region that Xaero's World Map saved (`x_z.zip`, or `x_z.xaero`
/// from its first versions) from above, one pixel per block, as RGBA. Those
/// files hold blocks and biomes rather than colours, so the result looks the
/// same as luma's own map of a world.
///
/// It reads every version of the format up to 8.8, which Xaero's World Map
/// has used since Minecraft 26.1.
class XaeroRegionPainter {
  XaeroRegionPainter(this.colors);

  final MapColors colors;

  final _color = Uint32List(kRegionSize * kRegionSize);
  final _height = Int32List(kRegionSize * kRegionSize);

  static const _newest = 8;

  Uint8List paint(File region) {
    final bytes = region.readAsBytesSync();
    return paintBytes(
      region.path.endsWith('.zip')
          ? ZipDecoder().decodeBytes(bytes).files.first.readBytes()!
          : bytes,
    );
  }

  Uint8List paintBytes(Uint8List bytes) {
    _color.fillRange(0, _color.length, 0);
    _height.fillRange(0, _height.length, kNoHeight);
    final reader = _Reader(bytes, colors);
    if (reader.major > _newest || reader.minor > _newest) {
      throw const FormatException('Saved by a newer Xaero\'s World Map');
    }
    try {
      while (reader.nbt.pos < bytes.length) {
        _paintChunks(reader);
      }
    } on RangeError {
      // Cut off: what came before it is still good.
    } on FormatException {
      // The same goes for a part that makes no sense.
    }
    return shadeTerrain(_color, _height);
  }

  /// Four by four chunks, the unit the file is written in.
  void _paintChunks(_Reader reader) {
    final nbt = reader.nbt;
    final spot = nbt.u8();
    final left = (spot >> 4) * 64, top = (spot & 15) * 64;
    if (left >= kRegionSize || top >= kRegionSize) {
      throw const FormatException('Outside the region');
    }
    for (var chunk = 0; chunk < 16; chunk++) {
      final first = nbt.i32();
      if (first == -1) continue;
      final x = left + (chunk >> 2) * 16, z = top + (chunk & 3) * 16;
      for (var column = 0; column < 256; column++) {
        reader.pixel(column == 0 ? first : nbt.i32());
        if (reader.color == 0) continue;
        final at = (z + (column & 15)) * kRegionSize + x + (column >> 4);
        _color[at] = reader.color;
        _height[at] = reader.height;
      }
      if (reader.minor >= 4) nbt.pos += 1;
      if (reader.minor >= 6) nbt.pos += 4;
      if (reader.minor >= 7) nbt.pos += 1;
    }
  }
}

/// A block as the map draws it, worked out once per kind in a file.
class _Look {
  _Look(this.color, this.tint, {this.nothing = false});
  final int color;
  final MapTint tint;
  final bool nothing;
}

class _Reader {
  _Reader(Uint8List bytes, this.colors) : nbt = NbtCursor(bytes) {
    if (bytes.isEmpty || bytes[0] != 255) return;
    nbt.pos = 1;
    final version = nbt.i32();
    minor = version & 0xFFFF;
    major = version >> 16 & 0xFFFF;
    if (major == 2 && minor >= 5) _plainColors = nbt.u8() == 1;
  }

  final NbtCursor nbt;
  final MapColors colors;

  /// The first files had no version at all.
  int minor = -1;
  int major = 0;

  /// Whether pixels leave out the colour that older files carry.
  bool _plainColors = false;
  late final bool _savedColors = minor < 5 || (major <= 2 && !_plainColors);

  final _blocks = <_Look>[];
  final _biomes = <BiomeTint>[];
  final _numbered = <int, _Look>{};

  late final _grass = _look('minecraft:grass_block');
  late final _water = _look('minecraft:water');
  static final _plains = BiomeTint.of('plains');

  /// What the last [pixel] looks like, 0 when there is nothing there.
  int color = 0;
  int height = 0;

  final _overlays = <_Look>[];
  final _depths = <int>[];

  _Look _look(String name) {
    final (color, tint) = colors.of(name);
    return _Look(
      color,
      tint,
      nothing: const {
        'air',
        'cave_air',
        'void_air',
        'barrier',
        'light',
        'structure_void',
      }.contains(name.substring(name.indexOf(':') + 1)),
    );
  }

  _Look _block(bool isNew) {
    if (major == 0) {
      final id = nbt.i32();
      return _numbered[id] ??= _look(
        LegacyBlocks.fromLegacy(id & 0xFFF, id >> 12 & 15)?.name ??
            LegacyBlocks.fromLegacy(id & 0xFFF, 0)?.name ??
            'minecraft:stone',
      );
    }
    if (!isNew) return _blocks[nbt.i32()];
    var name = 'minecraft:air';
    nbt.enterRoot();
    nbt.compound((key, type) {
      if (key == 'Name' && type == 8) name = nbt.string();
    });
    final look = _look(name);
    _blocks.add(look);
    return look;
  }

  BiomeTint _biome(int flags) {
    if (major < 4) {
      var id = nbt.u8();
      if (minor >= 3 && id == 255) id = nbt.i32();
      return BiomeTint.ofNumber(id);
    }
    if (flags & 0x400000 == 0) return _biomes[nbt.i32()];
    final biome = flags & 0x800000 != 0
        ? BiomeTint.ofNumber(nbt.i32())
        : BiomeTint.of(nbt.string());
    _biomes.add(biome);
    return biome;
  }

  void pixel(int flags) {
    final base = flags & 1 != 0 ? _block(flags & 0x200000 != 0) : _grass;
    if (flags & 64 != 0) {
      height = nbt.u8();
    } else {
      final high = flags >> (minor >= 4 ? 25 : 24) & 15;
      height = (flags >> 12 & 0xFF | high << 8).toSigned(12);
    }
    // Only the low byte of a height is kept, so the rest is the block's own.
    var top = height;
    if (minor >= 4 && flags & 0x1000000 != 0) {
      top = height & ~0xFF | nbt.u8();
      if (top < height) top += 256;
    }
    _overlays.clear();
    _depths.clear();
    if (flags & 2 != 0) {
      for (var left = nbt.u8(); left > 0; left--) {
        _overlay();
      }
    }
    final kind = _savedColors ? flags >> 2 & 3 : 0;
    if (kind == 3) nbt.pos += 4;
    final biome = (kind != 0 && kind != 3) || flags & 0x100000 != 0
        ? _biome(flags)
        : _plains;
    if (minor == 2 && flags & 16 != 0) nbt.pos += 1;
    _mix(base, biome, top);
  }

  void _overlay() {
    final flags = nbt.i32();
    _overlays.add(flags & 1 != 0 ? _block(flags & 1024 != 0) : _water);
    if (minor < 1 && flags & 2 != 0) nbt.pos += 4;
    if ((_savedColors && flags >> 8 & 3 == 2) || flags & 4 != 0) nbt.pos += 4;
    var depth = 1;
    if (minor >= 8) {
      depth = flags >> 11 & 15;
    } else if (flags & 8 != 0) {
      depth = nbt.i32();
    }
    _depths.add(depth);
  }

  void _mix(_Look base, BiomeTint biome, int top) {
    int tinted(_Look look) => switch (look.tint) {
      MapTint.grass => multiplyColor(look.color, biome.grass),
      MapTint.foliage => multiplyColor(look.color, biome.foliage),
      MapTint.water => multiplyColor(0xD0D0D0, biome.water),
      // A plant that Xaero drew as the ground itself.
      MapTint.seeThrough => multiplyColor(0xA0A0A0, biome.grass),
      MapTint.none => look.color & 0xFFFFFF,
    };

    var known = !base.nothing;
    var mixed = known ? tinted(base) : 0;
    // They are saved from the top down.
    for (var i = _overlays.length - 1; i >= 0; i--) {
      final look = _overlays[i];
      if (look.tint == MapTint.seeThrough) continue;
      final depth = _depths[i].clamp(1, 15);
      final cover = !known
          ? 1.0
          : look.tint == MapTint.water
          ? 0.5 + depth * 0.03
          : 0.45;
      mixed = mixColor(mixed, tinted(look), cover);
      known = true;
      height = top;
    }
    color = known ? 0xFF000000 | mixed : 0;
  }
}
