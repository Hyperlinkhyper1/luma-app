import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

/// Where a map's radar image sits in world space, from the game's
/// `resource/overviews/<map>.txt`. A world point lands on image pixel
/// `((x - posX) / scale, (posY - y) / scale)`.
class Cs2Overview {
  const Cs2Overview({
    required this.posX,
    required this.posY,
    required this.scale,
    this.bombA,
    this.bombB,
  });

  final double posX;
  final double posY;
  final double scale;

  /// Bombsite label positions as fractions of the image, when the overview
  /// gives them.
  final (double, double)? bombA;
  final (double, double)? bombB;

  static Cs2Overview? parse(String text) {
    final values = <String, String>{};
    for (final match in RegExp(
      r'"([A-Za-z_]+)"\s+"([^"]*)"',
    ).allMatches(text)) {
      values.putIfAbsent(match.group(1)!.toLowerCase(), () => match.group(2)!);
    }
    double? read(String key) => double.tryParse(values[key] ?? '');
    final posX = read('pos_x');
    final posY = read('pos_y');
    final scale = read('scale');
    if (posX == null || posY == null || scale == null || scale <= 0) {
      return null;
    }
    (double, double)? point(String prefix) {
      final x = read('${prefix}_x');
      final y = read('${prefix}_y');
      return x == null || y == null ? null : (x, y);
    }

    return Cs2Overview(
      posX: posX,
      posY: posY,
      scale: scale,
      bombA: point('bomba'),
      bombB: point('bombb'),
    );
  }
}

/// A decoded radar image in premultiplied RGBA, the form
/// `decodeImageFromPixels` takes, plus its world transform.
class Cs2Radar {
  const Cs2Radar(this.width, this.height, this.rgba, this.overview);

  final int width;
  final int height;
  final Uint8List rgba;
  final Cs2Overview overview;
}

/// Reads radar images out of the player's own CS2 install at runtime. luma
/// ships none of Valve's files: with no install, the heatmap is drawn on its
/// own.
class Cs2RadarSource {
  static final _cache = <String, Future<Cs2Radar?>>{};
  static Future<String?>? _gameDir;

  static Future<Cs2Radar?> load(String map) =>
      _cache.putIfAbsent(map, () async {
        try {
          final dir = await (_gameDir ??= _findGameDir());
          if (dir == null) return null;
          return await Isolate.run(() => readRadar(dir, map));
        } catch (_) {
          return null;
        }
      });

  /// Reads [map]'s overview and radar from the VPK archives in [csgoDir]
  /// (`.../game/csgo`). Returns null when the map has no radar there.
  static Cs2Radar? readRadar(String csgoDir, String map) {
    final vpk = Cs2Vpk.open(File('$csgoDir/pak01_dir.vpk'));
    final text = vpk.read('resource/overviews/$map.txt');
    final texture =
        vpk.read('panorama/images/overheadmaps/${map}_radar_psd.vtex_c') ??
        vpk.read('panorama/images/overheadmaps/${map}_radar_tga.vtex_c');
    if (text == null || texture == null) return null;
    final overview = Cs2Overview.parse(latin1.decode(text));
    if (overview == null) return null;
    final image = decodeVtex(texture);
    if (image == null) return null;
    final rgba = image.$3;
    for (var i = 0; i + 3 < rgba.length; i += 4) {
      final alpha = rgba[i + 3];
      if (alpha == 255) continue;
      rgba[i] = rgba[i] * alpha ~/ 255;
      rgba[i + 1] = rgba[i + 1] * alpha ~/ 255;
      rgba[i + 2] = rgba[i + 2] * alpha ~/ 255;
    }
    return Cs2Radar(image.$1, image.$2, rgba, overview);
  }

  static Future<String?> _findGameDir() async {
    final roots = <String>{};
    if (Platform.isWindows) {
      try {
        final reg = await Process.run('reg', [
          'query',
          r'HKCU\Software\Valve\Steam',
          '/v',
          'SteamPath',
        ]);
        final match = RegExp(
          r'SteamPath\s+REG_SZ\s+(.+)',
        ).firstMatch('${reg.stdout}');
        if (match != null) roots.add(match.group(1)!.trim());
      } catch (_) {}
      roots.add(r'C:\Program Files (x86)\Steam');
    } else if (Platform.isLinux) {
      final home = Platform.environment['HOME'];
      if (home != null) {
        roots.addAll([
          '$home/.steam/steam',
          '$home/.local/share/Steam',
          '$home/.var/app/com.valvesoftware.Steam/.local/share/Steam',
        ]);
      }
    } else {
      return null;
    }
    final libraries = <String>{};
    for (final root in roots) {
      libraries.add(root);
      try {
        final vdf = File('$root/steamapps/libraryfolders.vdf');
        if (vdf.existsSync()) {
          for (final match in RegExp(
            r'"path"\s+"([^"]+)"',
          ).allMatches(vdf.readAsStringSync())) {
            libraries.add(match.group(1)!.replaceAll(r'\\', r'\'));
          }
        }
      } catch (_) {}
    }
    for (final library in libraries) {
      final dir =
          '$library/steamapps/common/Counter-Strike Global Offensive/game/csgo';
      if (File('$dir/pak01_dir.vpk').existsSync()) return dir;
    }
    return null;
  }
}

/// A Valve VPK (v1/v2) directory, read just far enough to pull single files.
class Cs2Vpk {
  Cs2Vpk._(this._dir, this._entries, this._dataStart);

  factory Cs2Vpk.open(File dir) {
    final bytes = dir.readAsBytesSync();
    final data = ByteData.sublistView(bytes);
    if (data.getUint32(0, Endian.little) != 0x55aa1234) {
      throw const FormatException('Not a VPK directory.');
    }
    final version = data.getUint32(4, Endian.little);
    final treeSize = data.getUint32(8, Endian.little);
    final header = version == 2 ? 28 : 12;
    final entries = <String, (int, int, int, int, int)>{};
    var at = header;
    String read() {
      final start = at;
      while (bytes[at] != 0) {
        at++;
      }
      return latin1.decode(Uint8List.sublistView(bytes, start, at++));
    }

    while (true) {
      final ext = read();
      if (ext.isEmpty) break;
      while (true) {
        final path = read();
        if (path.isEmpty) break;
        while (true) {
          final name = read();
          if (name.isEmpty) break;
          final preload = data.getUint16(at + 4, Endian.little);
          final archive = data.getUint16(at + 6, Endian.little);
          final offset = data.getUint32(at + 8, Endian.little);
          final length = data.getUint32(at + 12, Endian.little);
          at += 18;
          final folder = path == ' ' ? '' : '$path/';
          entries['$folder$name.$ext'] = (archive, offset, length, at, preload);
          at += preload;
        }
      }
    }
    return Cs2Vpk._(dir, entries, (bytes, header + treeSize));
  }

  final File _dir;
  final Map<String, (int, int, int, int, int)> _entries;
  final (Uint8List, int) _dataStart;

  Uint8List? read(String path) {
    final entry = _entries[path];
    if (entry == null) return null;
    final (archive, offset, length, preloadAt, preload) = entry;
    final (dirBytes, dataStart) = _dataStart;
    final out = Uint8List(preload + length);
    out.setRange(0, preload, dirBytes, preloadAt);
    if (length == 0) return out;
    if (archive == 0x7fff) {
      out.setRange(preload, out.length, dirBytes, dataStart + offset);
      return out;
    }
    final base = _dir.path.substring(0, _dir.path.length - 'dir.vpk'.length);
    final file = File('$base${archive.toString().padLeft(3, '0')}.vpk');
    final handle = file.openSync();
    try {
      handle.setPositionSync(offset);
      final body = handle.readSync(length);
      if (body.length != length) return null;
      out.setRange(preload, out.length, body);
    } finally {
      handle.closeSync();
    }
    return out;
  }
}

/// Decodes the top mip of a Source 2 `.vtex_c` texture into RGBA. Handles
/// the formats CS2 radars use (BGRA8888, RGBA8888, DXT1, DXT5), raw or LZ4
/// compressed. Returns null for anything else.
(int, int, Uint8List)? decodeVtex(Uint8List file) {
  final data = ByteData.sublistView(file);
  final headerSize = data.getUint32(0, Endian.little);
  final blockOffset = 8 + data.getUint32(8, Endian.little);
  final blockCount = data.getUint32(12, Endian.little);
  int? texture;
  for (var i = 0; i < blockCount; i++) {
    final at = blockOffset + i * 12;
    if (latin1.decode(Uint8List.sublistView(file, at, at + 4)) == 'DATA') {
      texture = at + 4 + data.getUint32(at + 4, Endian.little);
    }
  }
  if (texture == null) return null;
  final width = data.getUint16(texture + 20, Endian.little);
  final height = data.getUint16(texture + 22, Endian.little);
  final format = file[texture + 26];
  final mips = file[texture + 27];
  final extraAt = texture + 32;
  final extraOffset = extraAt + data.getUint32(extraAt, Endian.little);
  final extraCount = data.getUint32(extraAt + 4, Endian.little);
  List<int>? compressed;
  for (var i = 0; i < extraCount; i++) {
    final at = extraOffset + i * 12;
    if (data.getUint32(at, Endian.little) != 4) continue;
    final body = at + 4 + data.getUint32(at + 4, Endian.little);
    if (data.getUint32(body, Endian.little) == 0) continue;
    final count = data.getUint32(body + 8, Endian.little);
    compressed = [
      for (var m = 0; m < count; m++)
        data.getUint32(body + 12 + m * 4, Endian.little),
    ];
  }

  int mipBytes(int level) {
    final w = (width >> level).clamp(1, width);
    final h = (height >> level).clamp(1, height);
    return switch (format) {
      1 => ((w + 3) ~/ 4) * ((h + 3) ~/ 4) * 8,
      2 => ((w + 3) ~/ 4) * ((h + 3) ~/ 4) * 16,
      _ => w * h * 4,
    };
  }

  if (format != 1 && format != 2 && format != 4 && format != 28) return null;
  var start = headerSize;
  Uint8List top;
  if (compressed != null && compressed.length == mips) {
    for (var level = mips - 1; level > 0; level--) {
      start += compressed[level];
    }
    top = lz4Block(
      Uint8List.sublistView(file, start, start + compressed[0]),
      mipBytes(0),
    );
  } else {
    for (var level = mips - 1; level > 0; level--) {
      start += mipBytes(level);
    }
    top = Uint8List.sublistView(file, start, start + mipBytes(0));
  }
  final rgba = switch (format) {
    1 => _decodeDxt(top, width, height, alpha: false),
    2 => _decodeDxt(top, width, height, alpha: true),
    4 => Uint8List.fromList(top),
    _ => _swapRedBlue(top),
  };
  return (width, height, rgba);
}

Uint8List _swapRedBlue(Uint8List bgra) {
  final out = Uint8List.fromList(bgra);
  for (var i = 0; i + 3 < out.length; i += 4) {
    out[i] = bgra[i + 2];
    out[i + 2] = bgra[i];
  }
  return out;
}

/// Decodes one LZ4 block (no frame header) of known output size.
Uint8List lz4Block(Uint8List input, int outputSize) {
  final out = Uint8List(outputSize);
  var i = 0;
  var o = 0;
  while (i < input.length) {
    final token = input[i++];
    var literals = token >> 4;
    if (literals == 15) {
      int extra;
      do {
        extra = input[i++];
        literals += extra;
      } while (extra == 255);
    }
    out.setRange(o, o + literals, input, i);
    i += literals;
    o += literals;
    if (i >= input.length) break;
    final offset = input[i] | input[i + 1] << 8;
    i += 2;
    if (offset == 0 || offset > o) {
      throw const FormatException('Corrupt LZ4 block.');
    }
    var length = (token & 15) + 4;
    if ((token & 15) == 15) {
      int extra;
      do {
        extra = input[i++];
        length += extra;
      } while (extra == 255);
    }
    for (var k = 0; k < length; k++, o++) {
      out[o] = out[o - offset];
    }
  }
  if (o != outputSize) throw const FormatException('Short LZ4 block.');
  return out;
}

Uint8List _decodeDxt(
  Uint8List src,
  int width,
  int height, {
  required bool alpha,
}) {
  final out = Uint8List(width * height * 4);
  final blocksX = (width + 3) ~/ 4;
  final blocksY = (height + 3) ~/ 4;
  final stride = alpha ? 16 : 8;
  final colors = List<int>.filled(16, 0);
  final alphas = List<int>.filled(8, 255);
  for (var by = 0; by < blocksY; by++) {
    for (var bx = 0; bx < blocksX; bx++) {
      var at = (by * blocksX + bx) * stride;
      var alphaBits = 0;
      if (alpha) {
        final a0 = src[at];
        final a1 = src[at + 1];
        alphas[0] = a0;
        alphas[1] = a1;
        for (var k = 2; k < 8; k++) {
          alphas[k] = a0 > a1
              ? ((8 - k) * a0 + (k - 1) * a1) ~/ 7
              : k < 6
              ? ((6 - k) * a0 + (k - 1) * a1) ~/ 5
              : (k == 6 ? 0 : 255);
        }
        for (var k = 0; k < 6; k++) {
          alphaBits |= src[at + 2 + k] << (8 * k);
        }
        at += 8;
      }
      final c0 = src[at] | src[at + 1] << 8;
      final c1 = src[at + 2] | src[at + 3] << 8;
      void unpack(int slot, int c) {
        colors[slot * 4] = ((c >> 11) & 31) * 255 ~/ 31;
        colors[slot * 4 + 1] = ((c >> 5) & 63) * 255 ~/ 63;
        colors[slot * 4 + 2] = (c & 31) * 255 ~/ 31;
        colors[slot * 4 + 3] = 255;
      }

      unpack(0, c0);
      unpack(1, c1);
      for (var ch = 0; ch < 3; ch++) {
        final a = colors[ch];
        final b = colors[4 + ch];
        if (c0 > c1 || alpha) {
          colors[8 + ch] = (2 * a + b) ~/ 3;
          colors[12 + ch] = (a + 2 * b) ~/ 3;
        } else {
          colors[8 + ch] = (a + b) ~/ 2;
          colors[12 + ch] = 0;
        }
      }
      colors[11] = 255;
      colors[15] = c0 > c1 || alpha ? 255 : 0;
      final bits =
          src[at + 4] |
          src[at + 5] << 8 |
          src[at + 6] << 16 |
          src[at + 7] << 24;
      for (var py = 0; py < 4; py++) {
        final y = by * 4 + py;
        if (y >= height) break;
        for (var px = 0; px < 4; px++) {
          final x = bx * 4 + px;
          if (x >= width) continue;
          final index = py * 4 + px;
          final slot = (bits >> (2 * index)) & 3;
          final o = (y * width + x) * 4;
          out[o] = colors[slot * 4];
          out[o + 1] = colors[slot * 4 + 1];
          out[o + 2] = colors[slot * 4 + 2];
          out[o + 3] = alpha
              ? alphas[(alphaBits >> (3 * index)) & 7]
              : colors[slot * 4 + 3];
        }
      }
    }
  }
  return out;
}
