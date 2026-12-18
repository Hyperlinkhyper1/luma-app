import 'dart:math' as math;
import 'dart:typed_data';

import '../../../../../converter/schematic/block_colors.dart';
import '../../../../../converter/schematic/schematic_model.dart';
import 'map_art.dart';
import 'pixel_blocks_data.dart';

/// A block the pixel art editor can place, with its average face colour.
class McPixelBlock {
  const McPixelBlock(
    this.id,
    this.rgb, {
    this.creative = false,
    this.falls = false,
    this.seeThrough = false,
    this.glows = false,
  });

  final String id;
  final int rgb;

  /// Cannot be obtained in survival.
  final bool creative;

  /// Drops when nothing holds it up.
  final bool falls;
  final bool seeThrough;
  final bool glows;

  BlockState get state => BlockState('minecraft:$id');
}

final Map<String, int> _blockIndex = {
  for (var i = 0; i < kMcPixelBlocks.length; i++) kMcPixelBlocks[i].id: i,
};

/// The place of block [id] in [kMcPixelBlocks], or -1.
int mcPixelBlockIndex(String id) => _blockIndex[id] ?? -1;

/// The largest canvas side.
const kMcPixelMaxSide = 512;

/// What a fresh world is tall, bottom to top.
const kMcWorldHeight = 384;

/// A picture made of blocks: one [kMcPixelBlocks] index per cell, -1 where
/// there is nothing.
class McPixelArt {
  McPixelArt(this.width, this.height, [Int16List? cells])
    : cells = cells ?? (Int16List(width * height)..fillRange(0, width * height, -1));

  final int width;
  final int height;
  final Int16List cells;

  McPixelArt copy() => McPixelArt(width, height, Int16List.fromList(cells));

  bool contains(int x, int y) => x >= 0 && y >= 0 && x < width && y < height;

  int at(int x, int y) => contains(x, y) ? cells[y * width + x] : -1;

  bool get isEmpty => cells.every((c) => c < 0);

  /// Stamps a square of [size] cells centred on (x, y).
  void stamp(int x, int y, int block, {int size = 1}) {
    final left = x - (size - 1) ~/ 2, top = y - (size - 1) ~/ 2;
    for (var cy = top; cy < top + size; cy++) {
      for (var cx = left; cx < left + size; cx++) {
        if (contains(cx, cy)) cells[cy * width + cx] = block;
      }
    }
  }

  /// Stamps every cell on the straight line between two points, so a fast
  /// stroke leaves no gaps.
  void line(int x0, int y0, int x1, int y1, int block, {int size = 1}) {
    final dx = (x1 - x0).abs(), dy = -(y1 - y0).abs();
    final sx = x0 < x1 ? 1 : -1, sy = y0 < y1 ? 1 : -1;
    var error = dx + dy;
    var x = x0, y = y0;
    while (true) {
      stamp(x, y, block, size: size);
      if (x == x1 && y == y1) return;
      final twice = 2 * error;
      if (twice >= dy) {
        error += dy;
        x += sx;
      }
      if (twice <= dx) {
        error += dx;
        y += sy;
      }
    }
  }

  /// Fills the area of one block that (x, y) is in.
  void flood(int x, int y, int block) {
    if (!contains(x, y)) return;
    final from = at(x, y);
    if (from == block) return;
    final stack = [y * width + x];
    cells[stack.first] = block;
    void visit(int i) {
      if (cells[i] != from) return;
      cells[i] = block;
      stack.add(i);
    }

    while (stack.isNotEmpty) {
      final i = stack.removeLast();
      final cx = i % width;
      if (cx > 0) visit(i - 1);
      if (cx < width - 1) visit(i + 1);
      if (i >= width) visit(i - width);
      if (i + width < cells.length) visit(i + width);
    }
  }

  void replace(int from, int to) {
    for (var i = 0; i < cells.length; i++) {
      if (cells[i] == from) cells[i] = to;
    }
  }

  McPixelArt flipped() {
    final out = McPixelArt(width, height);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        out.cells[y * width + x] = cells[y * width + width - 1 - x];
      }
    }
    return out;
  }

  /// The same picture on another canvas size, held at the top left.
  McPixelArt resized(int w, int h) {
    final out = McPixelArt(w, h);
    for (var y = 0; y < math.min(h, height); y++) {
      for (var x = 0; x < math.min(w, width); x++) {
        out.cells[y * w + x] = cells[y * width + x];
      }
    }
    return out;
  }

  /// How often each block is used, most used first.
  List<(int, int)> counts() {
    final n = <int, int>{};
    for (final c in cells) {
      if (c >= 0) n[c] = (n[c] ?? 0) + 1;
    }
    return [for (final e in n.entries) (e.key, e.value)]
      ..sort((a, b) => b.$2.compareTo(a.$2));
  }

  /// RGBA of the flat block colours, one pixel a block.
  Uint8List toRgba() {
    final out = Uint8List(cells.length * 4);
    for (var i = 0; i < cells.length; i++) {
      if (cells[i] < 0) continue;
      final rgb = kMcPixelBlocks[cells[i]].rgb;
      out[i * 4] = (rgb >> 16) & 0xFF;
      out[i * 4 + 1] = (rgb >> 8) & 0xFF;
      out[i * 4 + 2] = rgb & 0xFF;
      out[i * 4 + 3] = 255;
    }
    return out;
  }
}

/// Which blocks a conversion may pick from.
class McPixelPalette {
  const McPixelPalette({
    this.creative = true,
    this.falling = false,
    this.seeThrough = false,
    this.glowing = true,
  });

  final bool creative;
  final bool falling;
  final bool seeThrough;
  final bool glowing;

  bool allows(McPixelBlock b) =>
      (creative || !b.creative) &&
      (falling || !b.falls) &&
      (seeThrough || !b.seeThrough) &&
      (glowing || !b.glows);

  List<int> get indices => [
    for (var i = 0; i < kMcPixelBlocks.length; i++)
      if (allows(kMcPixelBlocks[i])) i,
  ];
}

/// Finds the block closest in colour to an RGB value, remembering answers.
class McPixelMatcher {
  McPixelMatcher(this.blocks)
    : _labs = [
        for (final i in blocks)
          mcLab(
            (kMcPixelBlocks[i].rgb >> 16) & 0xFF,
            (kMcPixelBlocks[i].rgb >> 8) & 0xFF,
            kMcPixelBlocks[i].rgb & 0xFF,
          ),
      ];

  final List<int> blocks;
  final List<(double, double, double)> _labs;
  final Map<int, int> _seen = {};

  int nearest(int r, int g, int b) => _seen.putIfAbsent((r << 16) | (g << 8) | b, () {
    final (l, a, bb) = mcLab(r, g, b);
    var found = -1;
    var least = double.infinity;
    for (var k = 0; k < blocks.length; k++) {
      final c = _labs[k];
      final dl = l - c.$1, da = a - c.$2, db = bb - c.$3;
      final d = dl * dl + da * da + db * db;
      if (d < least) {
        least = d;
        found = blocks[k];
      }
    }
    return found;
  });
}

/// Turns RGBA pixels into blocks, one block a pixel. Pixels that are mostly
/// see-through stay empty.
McPixelArt mcPixelsToBlocks(
  Uint8List rgba,
  int width,
  int height,
  List<int> blocks, {
  bool dither = false,
}) {
  final art = McPixelArt(width, height);
  if (blocks.isEmpty) return art;
  final matcher = McPixelMatcher(blocks);
  final work = Float32List(width * height * 3);
  for (var i = 0; i < width * height; i++) {
    for (var c = 0; c < 3; c++) {
      work[i * 3 + c] = rgba[i * 4 + c].toDouble();
    }
  }
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final i = y * width + x;
      if (rgba[i * 4 + 3] < 128) continue;
      final r = work[i * 3], g = work[i * 3 + 1], b = work[i * 3 + 2];
      final block = matcher.nearest(
        r.round().clamp(0, 255),
        g.round().clamp(0, 255),
        b.round().clamp(0, 255),
      );
      art.cells[i] = block;
      if (!dither) continue;
      final rgb = kMcPixelBlocks[block].rgb;
      final er = r - ((rgb >> 16) & 0xFF), eg = g - ((rgb >> 8) & 0xFF), eb = b - (rgb & 0xFF);
      void spread(int dx, int dy, double share) {
        final nx = x + dx, ny = y + dy;
        if (nx < 0 || nx >= width || ny >= height) return;
        final j = (ny * width + nx) * 3;
        work[j] += er * share;
        work[j + 1] += eg * share;
        work[j + 2] += eb * share;
      }

      spread(1, 0, 7 / 16);
      spread(-1, 1, 3 / 16);
      spread(0, 1, 5 / 16);
      spread(1, 1, 1 / 16);
    }
  }
  return art;
}

/// How a picture stands in the world. The compass directions are the side
/// the front of an upright picture is seen from.
enum McPixelPlacement {
  north,
  east,
  south,
  west,
  flat;

  /// Where cell (x, y) goes, relative to the player who runs the commands:
  /// three blocks in front of them, or on the ground to their south-east.
  (int, int, int) position(int x, int y, int width, int height) {
    final up = height - 1 - y;
    final half = width ~/ 2;
    return switch (this) {
      south => (x - half, up, -3),
      north => (half - x, up, 3),
      east => (-3, up, half - x),
      west => (3, up, x - half),
      flat => (x + 1, 0, y + 1),
    };
  }
}

/// The build as a schematic.
Schematic mcPixelSchematic(McPixelArt art, McPixelPlacement placement, {String name = 'pixel_art'}) {
  final (ax, ay, az) = placement.position(0, 0, art.width, art.height);
  final (bx, by, bz) = placement.position(art.width - 1, art.height - 1, art.width, art.height);
  final minX = math.min(ax, bx), minY = math.min(ay, by), minZ = math.min(az, bz);
  final w = (ax - bx).abs() + 1, h = (ay - by).abs() + 1, l = (az - bz).abs() + 1;
  final palette = PaletteBuilder();
  final ids = <int, int>{};
  final blocks = Uint16List(w * h * l);
  for (var y = 0; y < art.height; y++) {
    for (var x = 0; x < art.width; x++) {
      final c = art.cells[y * art.width + x];
      if (c < 0) continue;
      final (px, py, pz) = placement.position(x, y, art.width, art.height);
      blocks[(px - minX) + (pz - minZ) * w + (py - minY) * w * l] = ids.putIfAbsent(
        c,
        () => palette.add(kMcPixelBlocks[c].state),
      );
    }
  }
  return Schematic(
    width: w,
    height: h,
    length: l,
    palette: palette.build(),
    blocks: blocks,
    name: name,
    author: 'luma',
    dataVersion: 5023,
  );
}

/// The most blocks one `/fill` may change by default.
const _fillLimit = 32768;

/// `fill` and `setblock` commands that build [art] around the player, without
/// a leading slash. Neighbouring cells of one block share a command. With
/// [remove] they clear the same cells to air instead.
List<String> mcPixelCommands(McPixelArt art, McPixelPlacement placement, {bool remove = false}) {
  final w = art.width, h = art.height;
  final done = Uint8List(w * h);
  int kind(int i) => remove && art.cells[i] >= 0 ? 0 : art.cells[i];
  bool free(int i, int block) => done[i] == 0 && kind(i) == block;
  String at((int, int, int) p) => [p.$1, p.$2, p.$3].map((v) => v == 0 ? '~' : '~$v').join(' ');

  final out = <String>[];
  for (var y = h - 1; y >= 0; y--) {
    for (var x = 0; x < w; x++) {
      final i = y * w + x;
      final block = kind(i);
      if (block < 0 || done[i] != 0) continue;
      var across = 1;
      while (x + across < w && free(i + across, block)) {
        across++;
      }
      var up = 1;
      while (y - up >= 0 && (up + 1) * across <= _fillLimit) {
        final row = (y - up) * w + x;
        var whole = true;
        for (var k = 0; k < across && whole; k++) {
          whole = free(row + k, block);
        }
        if (!whole) break;
        up++;
      }
      for (var dy = 0; dy < up; dy++) {
        done.fillRange((y - dy) * w + x, (y - dy) * w + x + across, 1);
      }
      final id = remove ? 'air' : kMcPixelBlocks[block].id;
      final from = at(placement.position(x, y, w, h));
      out.add(
        across * up == 1
            ? 'setblock $from minecraft:$id'
            : 'fill $from ${at(placement.position(x + across - 1, y - up + 1, w, h))} minecraft:$id',
      );
    }
  }
  return out;
}

/// Reads a schematic back as a picture: a one-layer build from above, any
/// other from its wider side. The second value is how many blocks the editor
/// does not have, replaced by the closest colour. Null when it is too large.
(McPixelArt, int)? mcPixelArtFromSchematic(Schematic s) {
  final flat = s.height == 1 && s.length > 1;
  final alongX = flat || s.width >= s.length;
  final w = alongX ? s.width : s.length;
  final h = flat ? s.length : s.height;
  final depth = flat ? 1 : (alongX ? s.length : s.width);
  if (w > kMcPixelMaxSide || h > kMcPixelMaxSide) return null;

  final matcher = McPixelMatcher(const McPixelPalette(falling: true, seeThrough: true).indices);
  final ids = <int, int>{};
  final known = <int, bool>{};
  int blockFor(int paletteIndex) => ids.putIfAbsent(paletteIndex, () {
    final state = s.palette[paletteIndex];
    var index = mcPixelBlockIndex(state.shortName);
    if (index < 0) index = mcPixelBlockIndex('waxed_${state.shortName}');
    known[paletteIndex] = index >= 0;
    if (index >= 0) return index;
    final c = BlockColors.of(state).toARGB32();
    return matcher.nearest((c >> 16) & 0xFF, (c >> 8) & 0xFF, c & 0xFF);
  });

  final art = McPixelArt(w, h);
  var replaced = 0;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      for (var d = 0; d < depth; d++) {
        final index = flat
            ? s.indexOf(x, 0, y)
            : alongX
            ? s.indexOf(x, h - 1 - y, s.length - 1 - d)
            : s.indexOf(d, h - 1 - y, x);
        final p = s.blocks[index];
        if (s.palette[p].isAir) continue;
        art.cells[y * w + x] = blockFor(p);
        if (known[p] == false) replaced++;
        break;
      }
    }
  }
  return (art, replaced);
}
