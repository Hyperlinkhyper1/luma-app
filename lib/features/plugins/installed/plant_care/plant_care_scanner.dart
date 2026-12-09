import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../card_wallet/card_wallet_scanner.dart';
import 'plant_care_scanner_stub.dart'
    if (dart.library.io) 'plant_care_scanner_io.dart';

class PlantCareScanner {
  const PlantCareScanner._();

  static const _android = MethodChannel('luma/plant_care');

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static bool get _isWindows =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  static bool get cameraSupported => _isAndroid;
  static bool get barcodeImageSupported => _isAndroid;
  static bool get textImageSupported => _isAndroid || _isWindows;
  static bool get photoSupported =>
      _isAndroid ||
      _isWindows ||
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.linux);

  static Future<BarcodeScanResult?> scanCamera(
    BuildContext context, {
    required String title,
    required String errorText,
  }) async {
    if (!cameraSupported) return null;
    var handled = false;
    return Navigator.of(context).push<BarcodeScanResult>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (context) => Scaffold(
          appBar: AppBar(title: Text(title)),
          body: SafeArea(
            child: MobileScanner(
              tapToFocus: true,
              errorBuilder: (context, error) => Center(child: Text(errorText)),
              onDetect: (capture) {
                if (handled || ModalRoute.of(context)?.isCurrent != true) {
                  return;
                }
                for (final barcode in capture.barcodes) {
                  final value = barcode.rawValue;
                  if (value == null || value.trim().isEmpty) continue;
                  handled = true;
                  Navigator.of(context).pop(
                    BarcodeScanResult(
                      value: value,
                      format: CardWalletScanner.mapFormat(barcode.format),
                    ),
                  );
                  return;
                }
              },
            ),
          ),
        ),
      ),
    );
  }

  /// Desktop paths and Android document URIs refer to the original image.
  static Future<String?> pickLabelImage({bool persistAccess = false}) async {
    if (!photoSupported) return null;
    if (_isAndroid) {
      return _android.invokeMethod<String>('pickImage', persistAccess);
    }
    final selected = await FilePicker.pickFiles(type: FileType.image);
    return selected?.files.single.path;
  }

  static Future<String?> captureLabelImage() async {
    if (!_isAndroid) return null;
    return _android.invokeMethod<String>('captureImage');
  }

  static Future<void> discardCapturedLabelImage(String path) async {
    if (_isAndroid) await _android.invokeMethod<void>('discardCapture', path);
  }

  static Future<BarcodeScanResult?> scanImageBarcode(String path) async {
    if (!barcodeImageSupported) return null;
    final result = await _android.invokeMapMethod<String, Object?>(
      'scanBarcode',
      path,
    );
    final value = result?['value'];
    if (value is! String || value.trim().isEmpty) return null;
    final format = BarcodeFormat.values.firstWhere(
      (format) => format.rawValue == result?['format'],
      orElse: () => BarcodeFormat.unknown,
    );
    return BarcodeScanResult(
      value: value,
      format: CardWalletScanner.mapFormat(format),
    );
  }

  static Future<String?> readLabelText(
    String path, {
    required String languageCode,
  }) async {
    if (_isAndroid) return _android.invokeMethod<String>('readText', path);
    if (!_isWindows) return null;
    return readWindowsLabelText(path, languageCode);
  }

  static Future<Uint8List?> readPhotoThumbnail(String path) async {
    try {
      if (_isAndroid) {
        return await _android.invokeMethod<Uint8List>('readThumbnail', path);
      }
      if (!photoSupported) return null;
      return await readLocalPhotoThumbnail(path);
    } on Exception {
      return null;
    }
  }
}
