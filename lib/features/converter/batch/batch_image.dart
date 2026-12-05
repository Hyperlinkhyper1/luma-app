import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../image_convert.dart';
import '../svg_raster.dart';

/// The batch converter's picture step: SVGs are rasterized here (that needs
/// `dart:ui`), then decoding and encoding run on a worker isolate so a folder
/// of large photos never stalls the window.
///
/// [svgFailedMessage] and [unreadableMessage] are passed in already
/// translated because the worker isolate has no locale.
Future<Uint8List> encodeBatchImage(
  Uint8List bytes,
  PictureFormat source,
  PictureFormat target,
  int jpgQuality, {
  required String svgFailedMessage,
  required String unreadableMessage,
}) async {
  final raster = source == PictureFormat.svg
      ? await rasterizeSvg(bytes, failedMessage: svgFailedMessage)
      : bytes;
  final out = await compute(
    _encode,
    _EncodeJob(raster, target, jpgQuality),
  );
  if (out == null) throw FormatException(unreadableMessage);
  return out;
}

class _EncodeJob {
  const _EncodeJob(this.bytes, this.target, this.jpgQuality);
  final Uint8List bytes;
  final PictureFormat target;
  final int jpgQuality;
}

Uint8List? _encode(_EncodeJob job) {
  final image = img.decodeImage(job.bytes);
  if (image == null) return null;
  return ImageConvert.encode(image, job.target, jpgQuality: job.jpgQuality);
}
