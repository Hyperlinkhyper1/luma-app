import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'map_colors.dart';
import 'region_painter.dart';
import 'world_map.dart';
import 'xaero_maps.dart';
import 'xaero_region.dart';

/// A part of a map, in regions of 512 blocks. [right] and [bottom] are in it.
typedef MapPart = ({int left, int top, int right, int bottom});

/// Draws a whole map as one picture.
class MapPictureJob {
  MapPictureJob({
    required this.layer,
    required this.part,
    required this.colors,
    this.maxSide = 4096,
  });

  final XaeroLayer layer;
  final MapPart part;
  final MapColors colors;
  final int maxSide;

  final _workers = <Isolate>[];
  final _stop = Completer<Uint8List?>();

  /// What was never explored.
  static const _empty = [0x16, 0x16, 0x1B];

  static MapPart partOf(Iterable<(int, int)> regions) => (
    left: regions.map((r) => r.$1).reduce(math.min),
    top: regions.map((r) => r.$2).reduce(math.min),
    right: regions.map((r) => r.$1).reduce(math.max),
    bottom: regions.map((r) => r.$2).reduce(math.max),
  );

  /// The part with the most explored land in one piece. A single visit far
  /// away would otherwise leave next to nothing of the rest.
  static MapPart mainPart(Iterable<(int, int)> regions) {
    const gap = 3;
    final left = regions.toSet();
    var best = const <(int, int)>[];
    while (left.length > best.length) {
      final group = [left.first];
      left.remove(group.first);
      for (var i = 0; i < group.length; i++) {
        final (x, z) = group[i];
        for (var dx = -gap; dx <= gap; dx++) {
          for (var dz = -gap; dz <= gap; dz++) {
            final near = (x + dx, z + dz);
            if (left.remove(near)) group.add(near);
          }
        }
      }
      if (group.length > best.length) best = group;
    }
    return partOf(best);
  }

  static bool holds(MapPart part, (int, int) region) =>
      region.$1 >= part.left &&
      region.$1 <= part.right &&
      region.$2 >= part.top &&
      region.$2 <= part.bottom;

  /// How many blocks one pixel stands for along each side.
  static int blocksPerPixel(MapPart part, int maxSide) {
    final side = math.max(
      part.right - part.left + 1,
      part.bottom - part.top + 1,
    );
    var step = 1;
    while (step < kRegionSize && side * (kRegionSize ~/ step) > maxSide) {
      step *= 2;
    }
    return step;
  }

  /// Ends [draw], which then gives null.
  void cancel() {
    if (!_stop.isCompleted) _stop.complete(null);
    for (final worker in _workers) {
      worker.kill(priority: Isolate.immediate);
    }
  }

  /// The picture as a JPG, or null when there was nothing to see or it was
  /// cancelled. [onProgress] goes from 0 to 1.
  Future<Uint8List?> draw({void Function(double)? onProgress}) =>
      Future.any([_draw(onProgress), _stop.future]);

  Future<Uint8List?> _draw(void Function(double)? onProgress) async {
    final step = blocksPerPixel(part, maxSide);
    final side = kRegionSize ~/ step;
    final files = [
      for (final MapEntry(key: spot, value: path) in layer.files.entries)
        if (holds(part, spot)) (spot.$1, spot.$2, path),
    ];
    if (files.isEmpty) return null;
    final width = (part.right - part.left + 1) * side;
    final height = (part.bottom - part.top + 1) * side;
    // A region is at least one pixel, so a map can be too far apart to draw.
    if (width * height > maxSide * maxSide) return null;
    final canvas = Uint8List(width * height * 3);
    for (var at = 0; at < canvas.length; at += 3) {
      canvas.setAll(at, _empty);
    }

    var done = 0;
    var left = width, top = height, right = -1, bottom = -1;
    final port = ReceivePort();
    final count = math.min(WorldMap.workers, files.length);
    var working = count;
    try {
      final underRoof =
          layer.fromSave && layer.dimension == WorldDimension.nether;
      for (var i = 0; i < count; i++) {
        final worker = await Isolate.spawn(_work, (
          port.sendPort,
          [for (var j = i; j < files.length; j += count) files[j]],
          colors.textures,
          layer.fromSave,
          underRoof,
          step,
        ), onExit: port.sendPort);
        _workers.add(worker);
        if (_stop.isCompleted) worker.kill(priority: Isolate.immediate);
      }
      await for (final message in port) {
        if (message == null) {
          if (--working == 0) break;
          continue;
        }
        onProgress?.call(++done / files.length);
        if (message is! _Tile) continue;
        final tile = message.pixels.materialize().asUint8List();
        final x = (message.x - part.left) * side;
        final y = (message.z - part.top) * side;
        for (var row = 0; row < side; row++) {
          final at = ((y + row) * width + x) * 3;
          canvas.setRange(at, at + side * 3, tile, row * side * 3);
        }
        left = math.min(left, x + message.left);
        top = math.min(top, y + message.top);
        right = math.max(right, x + message.right);
        bottom = math.max(bottom, y + message.bottom);
      }
    } finally {
      port.close();
    }
    if (right < left || _stop.isCompleted) return null;
    return _encoded(canvas, width, height, left, top, right, bottom);
  }

  static Future<Uint8List> _encoded(
    Uint8List canvas,
    int width,
    int height,
    int left,
    int top,
    int right,
    int bottom,
  ) => Isolate.run(() {
    var picture = img.Image.fromBytes(
      width: width,
      height: height,
      bytes: canvas.buffer,
      numChannels: 3,
    );
    final across = right - left + 1, down = bottom - top + 1;
    if (across < width || down < height) {
      picture = img.copyCrop(
        picture,
        x: left,
        y: top,
        width: across,
        height: down,
      );
    }
    return img.encodeJpg(picture, quality: 86);
  });

  static void _work(
    (
      SendPort,
      List<(int, int, String)>,
      Map<String, int>,
      bool fromSave,
      bool underRoof,
      int step,
    )
    job,
  ) {
    final (port, files, textures, fromSave, underRoof, step) = job;
    final colors = MapColors(textures);
    final Uint8List Function(File) paint = fromSave
        ? RegionPainter(colors, underRoof: underRoof).paint
        : XaeroRegionPainter(colors).paint;
    for (final (x, z, path) in files) {
      _Tile? tile;
      try {
        final pixels = paint(File(path));
        tile = _tile(x, z, step == 1 ? pixels : WorldMap.shrunk(pixels, step));
      } catch (_) {
        // One file that can't be read leaves a hole.
      }
      port.send(tile ?? false);
    }
  }

  /// Lays a region over the empty colour, null when nothing is on it.
  static _Tile? _tile(int x, int z, Uint8List pixels) {
    final side = math.sqrt(pixels.length ~/ 4).round();
    final out = Uint8List(side * side * 3);
    var left = side, top = side, right = -1, bottom = -1;
    for (var at = 0; at < side * side; at++) {
      final cover = pixels[at * 4 + 3];
      if (cover > 0) {
        final column = at % side, row = at ~/ side;
        if (column < left) left = column;
        if (column > right) right = column;
        if (row < top) top = row;
        if (row > bottom) bottom = row;
      }
      for (var c = 0; c < 3; c++) {
        out[at * 3 + c] = pixels[at * 4 + c] + _empty[c] * (255 - cover) ~/ 255;
      }
    }
    if (right < 0) return null;
    return _Tile(
      x,
      z,
      TransferableTypedData.fromList([out]),
      left,
      top,
      right,
      bottom,
    );
  }
}

class _Tile {
  const _Tile(
    this.x,
    this.z,
    this.pixels,
    this.left,
    this.top,
    this.right,
    this.bottom,
  );
  final int x;
  final int z;
  final TransferableTypedData pixels;
  final int left;
  final int top;
  final int right;
  final int bottom;
}
