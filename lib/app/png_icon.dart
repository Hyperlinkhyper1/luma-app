import 'dart:typed_data';

/// The largest PNG accepted as a project or profile icon.
const kMaxIconPngBytes = 350 * 1024;

const _pngSignature = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];

const _jpegSignature = [0xFF, 0xD8, 0xFF];

/// Whether [bytes] start like a JPEG. The icon picker converts those to PNG.
bool isJpeg(Uint8List bytes) {
  if (bytes.length < _jpegSignature.length) return false;
  for (var i = 0; i < _jpegSignature.length; i++) {
    if (bytes[i] != _jpegSignature[i]) return false;
  }
  return true;
}

/// Why a file can't be used as an icon.
enum PngIconProblem { notPng, tooLarge }

/// Null when [bytes] is a PNG of at most [kMaxIconPngBytes].
PngIconProblem? checkPngIcon(Uint8List bytes) {
  if (bytes.length < _pngSignature.length) return PngIconProblem.notPng;
  for (var i = 0; i < _pngSignature.length; i++) {
    if (bytes[i] != _pngSignature[i]) return PngIconProblem.notPng;
  }
  if (bytes.length > kMaxIconPngBytes) return PngIconProblem.tooLarge;
  return null;
}
