import 'dart:typed_data';

import 'downscaler_service.dart';

/// A picture already shrunk to a working size, so every later render in the
/// compress dialog decodes a small PNG instead of the original.
class PreparedIcon {
  const PreparedIcon(this.png, this.width, this.height);
  final Uint8List png;
  final int width;
  final int height;

  int get longSide => width > height ? width : height;
}

/// One render of the compress dialog: the settings and what they produced.
class IconFit {
  const IconFit(this.params, this.png);
  final DownscaleParams params;
  final Uint8List png;
}

/// Shrinks a picture into a small PNG icon (profile photo, project icon) on
/// this device, through the converter's downscaler pipeline.
class IconCompressor {
  const IconCompressor._();

  /// The largest side the dialog works with. Icons show at well under this.
  static const workingSide = 1024;

  /// The smallest side the size slider offers.
  static const minSide = 64;

  /// Settings every attempt starts from: square, no metadata, max deflate.
  static const base = DownscaleParams(
    cropSquare: true,
    stripMetadata: true,
    pngRecompress: true,
  );

  /// Null when [bytes] isn't a picture the downscaler can read.
  static Future<PreparedIcon?> prepare(Uint8List bytes) async {
    final Uint8List png;
    try {
      png = await DownscalerService.renderPng(
        bytes,
        const DownscaleParams(maxSide: workingSide),
      );
    } on FormatException {
      return null;
    }
    final size = pngSize(png);
    if (size == null) return null;
    return PreparedIcon(png, size.$1, size.$2);
  }

  /// [bytes] (a JPEG, say) re-encoded as a PNG at full size, or null when
  /// the downscaler can't read it.
  static Future<Uint8List?> toPng(Uint8List bytes) async {
    try {
      return await DownscalerService.renderPng(
        bytes,
        const DownscaleParams(stripMetadata: true, pngRecompress: true),
      );
    } on FormatException {
      return null;
    }
  }

  static Future<Uint8List> render(PreparedIcon icon, DownscaleParams params) =>
      DownscalerService.renderPng(icon.png, params);

  /// Settings to try, gentlest first: smaller sizes in full colour, then
  /// fewer colours at 256 px, then a tiny palette at 128 px.
  static List<DownscaleParams> candidates(int longSide) {
    final out = <DownscaleParams>[];
    final top = longSide < 512 ? longSide : 512;
    for (final side in [top, 384, 320, 256]) {
      if (side > top || out.any((p) => p.maxSide == side)) continue;
      out.add(base.copyWith(maxSide: side));
    }
    final small = top < 256 ? top : 256;
    for (final colors in [256, 128, 64]) {
      out.add(
        base.copyWith(maxSide: small, reduceColors: true, colors: colors),
      );
    }
    final tiny = top < 128 ? top : 128;
    out.add(base.copyWith(maxSide: tiny, reduceColors: true, colors: 64));
    return out;
  }

  /// The first of [candidates] whose PNG fits in [maxBytes], or the last one
  /// tried when none does, so the user can take it from there.
  static Future<IconFit> autoFit(PreparedIcon icon, int maxBytes) async {
    IconFit? last;
    for (final params in candidates(icon.longSide)) {
      last = IconFit(params, await render(icon, params));
      if (last.png.length <= maxBytes) return last;
    }
    return last!;
  }

  /// Width and height from a PNG's IHDR chunk.
  static (int, int)? pngSize(Uint8List png) {
    if (png.length < 24) return null;
    final data = ByteData.sublistView(png);
    return (data.getUint32(16), data.getUint32(20));
  }
}
