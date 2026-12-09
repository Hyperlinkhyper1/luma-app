import 'dart:ffi';
import 'dart:isolate';
import 'dart:ui' as ui;

import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart';

import '../gallery/gallery_cloud_files.dart';

typedef _RecognizeLabel =
    Pointer<Utf16> Function(Pointer<Utf16> path, Pointer<Utf16> language);

Future<String> readWindowsLabelText(String path, String languageCode) {
  if (CloudFiles.isCloudOnly(path)) {
    throw PlatformException(code: 'plant_care_photo_not_local');
  }
  return Isolate.run(() {
    final recognize = DynamicLibrary.executable()
        .lookupFunction<_RecognizeLabel, _RecognizeLabel>(
          'PlantCareRecognizeLabel',
        );
    final nativePath = path.toNativeUtf16();
    final nativeLanguage = languageCode.toNativeUtf16();
    try {
      final result = recognize(nativePath, nativeLanguage);
      if (result == nullptr) {
        throw PlatformException(code: 'plant_care_windows_ocr_failed');
      }
      try {
        return result.toDartString();
      } finally {
        calloc.free(result);
      }
    } finally {
      calloc.free(nativePath);
      calloc.free(nativeLanguage);
    }
  });
}

Future<Uint8List?> readLocalPhotoThumbnail(String path) async {
  if (CloudFiles.isCloudOnly(path)) return null;
  final buffer = await ui.ImmutableBuffer.fromFilePath(path);
  try {
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    try {
      final decoder = await descriptor.instantiateCodec(
        targetWidth:
            descriptor.width >= descriptor.height && descriptor.width > 600
            ? 600
            : null,
        targetHeight:
            descriptor.height > descriptor.width && descriptor.height > 600
            ? 600
            : null,
      );
      try {
        final frame = await decoder.getNextFrame();
        try {
          final bytes = await frame.image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          return bytes?.buffer.asUint8List(
            bytes.offsetInBytes,
            bytes.lengthInBytes,
          );
        } finally {
          frame.image.dispose();
        }
      } finally {
        decoder.dispose();
      }
    } finally {
      descriptor.dispose();
    }
  } finally {
    buffer.dispose();
  }
}
