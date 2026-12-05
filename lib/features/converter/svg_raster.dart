import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_svg/flutter_svg.dart';

/// Rasterizes an SVG to PNG bytes, scaling so the longest side is at least
/// 512px (and at most 4096px) for crisp output.
///
/// Runs on the calling isolate: it needs `dart:ui`. Throws a
/// [FormatException] carrying [failedMessage] when the engine returns no
/// pixels.
Future<Uint8List> rasterizeSvg(
  Uint8List svgBytes, {
  required String failedMessage,
}) async {
  final info = await vg.loadPicture(SvgBytesLoader(svgBytes), null);
  try {
    final size = info.size;
    final longest = math.max(size.width, size.height);
    final scale = longest <= 0 ? 1.0 : longest.clamp(512.0, 4096.0) / longest;
    final w = (size.width * scale).round().clamp(1, 8192);
    final h = (size.height * scale).round().clamp(1, 8192);

    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder)
      ..scale(scale)
      ..drawPicture(info.picture);
    final raster = recorder.endRecording();
    try {
      final image = await raster.toImage(w, h);
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        if (data == null) throw FormatException(failedMessage);
        return data.buffer.asUint8List();
      } finally {
        image.dispose();
      }
    } finally {
      raster.dispose();
    }
  } finally {
    info.picture.dispose();
  }
}
