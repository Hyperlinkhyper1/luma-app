import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:luma/app/png_icon.dart';
import 'package:luma/features/converter/downscaler_service.dart';
import 'package:luma/features/converter/icon_compressor.dart';

Uint8List _noisyPng(int width, int height) {
  final rnd = Random(7);
  final image = img.Image(width: width, height: height, numChannels: 4);
  for (final px in image) {
    px
      ..r = rnd.nextInt(256)
      ..g = rnd.nextInt(256)
      ..b = rnd.nextInt(256)
      ..a = 255;
  }
  return img.encodePng(image, level: 1);
}

void main() {
  test('an oversized PNG comes back as a square icon under the limit', () async {
    final source = _noisyPng(1600, 1200);
    expect(source.length, greaterThan(kMaxIconPngBytes));
    expect(checkPngIcon(source), PngIconProblem.tooLarge);

    final icon = await IconCompressor.prepare(source);
    expect(icon, isNotNull);
    expect(icon!.longSide, IconCompressor.workingSide);

    final fit = await IconCompressor.autoFit(icon, kMaxIconPngBytes);
    expect(fit.png.length, lessThanOrEqualTo(kMaxIconPngBytes));
    expect(checkPngIcon(fit.png), isNull);
    final size = IconCompressor.pngSize(fit.png)!;
    expect(size.$1, size.$2);
    expect(size.$1, fit.params.maxSide);
  });

  test('crop and max side are applied by the downscaler', () async {
    final source = _noisyPng(300, 200);
    final out = await DownscalerService.renderPng(
      source,
      const DownscaleParams(cropSquare: true, maxSide: 120),
    );
    expect(IconCompressor.pngSize(out), (120, 120));

    final wide = await DownscalerService.renderPng(
      source,
      const DownscaleParams(maxSide: 150),
    );
    expect(IconCompressor.pngSize(wide), (150, 100));

    final untouched = await DownscalerService.renderPng(
      source,
      const DownscaleParams(maxSide: 1000),
    );
    expect(IconCompressor.pngSize(untouched), (300, 200));
  });

  test('candidates never ask for a side bigger than the picture', () {
    final small = IconCompressor.candidates(200);
    expect(small.every((p) => p.maxSide <= 200), isTrue);
    expect(small.first.maxSide, 200);

    final big = IconCompressor.candidates(1024);
    expect(big.map((p) => p.maxSide).take(4), [512, 384, 320, 256]);
    expect(big.last.reduceColors, isTrue);
  });

  test('a JPEG converts to a PNG icon', () async {
    final jpeg = Uint8List.fromList(
      img.encodeJpg(img.Image(width: 64, height: 48), quality: 90),
    );
    expect(isJpeg(jpeg), isTrue);
    expect(checkPngIcon(jpeg), PngIconProblem.notPng);
    final png = await IconCompressor.toPng(jpeg);
    expect(png, isNotNull);
    expect(isJpeg(png!), isFalse);
    expect(checkPngIcon(png), isNull);
    expect(IconCompressor.pngSize(png), (64, 48));
  });

  test('something that is not a picture is refused', () async {
    expect(await IconCompressor.prepare(Uint8List.fromList([1, 2, 3])), isNull);
  });
}
