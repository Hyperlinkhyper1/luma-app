import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../features/converter/icon_compressor.dart';
import '../features/converter/tools/icon_compress_dialog.dart';
import '../l10n/app_localizations.dart';
import 'png_icon.dart';

export 'png_icon.dart';

/// Lets the user pick a PNG of at most [kMaxIconPngBytes] and returns its
/// bytes. A JPEG is converted to PNG on this device first. A bigger PNG opens the converter's compress dialog, which shrinks
/// it on this device and returns the result once the user takes it. Anything
/// else is refused through [onRefused] (a snackbar when it is null) and null
/// comes back, as it does when the picker or the dialog is cancelled.
Future<Uint8List?> pickPngIcon(
  BuildContext context, {
  ValueChanged<String>? onRefused,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final l = L.of(context);
  final result = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: const ['png', 'jpg', 'jpeg'],
    withData: true,
  );
  final file = result?.files.singleOrNull;
  if (file == null) return null;
  void refuse(String message) => onRefused != null
      ? onRefused(message)
      : messenger?.showSnackBar(SnackBar(content: Text(message)));
  Uint8List? bytes = file.bytes;
  if (bytes == null && file.path != null) {
    try {
      bytes = await File(file.path!).readAsBytes();
    } on FileSystemException {
      bytes = null;
    }
  }
  if (bytes == null) {
    refuse(l.iconPngUnreadable);
    return null;
  }
  if (isJpeg(bytes)) {
    bytes = await IconCompressor.toPng(bytes);
    if (bytes == null) {
      refuse(l.iconPngUnreadable);
      return null;
    }
  }
  switch (checkPngIcon(bytes)) {
    case PngIconProblem.notPng:
      refuse(l.iconPngNotPng);
      return null;
    case PngIconProblem.tooLarge:
      if (!context.mounted) return null;
      return showIconCompressDialog(
        context,
        source: bytes,
        maxBytes: kMaxIconPngBytes,
      );
    case null:
      return bytes;
  }
}
