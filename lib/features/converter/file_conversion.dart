import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import '../../l10n/current_l.dart';
import 'image_convert.dart';
import 'media/ffmpeg_service.dart';
import 'media/media_formats.dart';
import 'schematic/schematic_model.dart';
import 'schematic/schematic_service.dart';
import 'svg_raster.dart';

/// Which converter tool a file belongs to.
enum ConversionKind { picture, audio, video, schematic }

/// What a finished conversion produced.
class ConversionResult {
  const ConversionResult({
    required this.extension,
    required this.mimeType,
    this.notes = const [],
  });

  final String extension;
  final String mimeType;

  /// Anything lossy about the conversion, phrased for the user.
  final List<String> notes;
}

/// The converter's tools behind one call, so something other than the
/// converter page (the Assistant's `convert_file` tool) can turn a file into
/// another format on this device. Nothing here leaves the machine: pictures
/// and schematics are converted in Dart, audio and video by the local ffmpeg.
class FileConversion {
  const FileConversion._();

  static const pictureInputExtensions = [
    'png',
    'jpg',
    'jpeg',
    'webp',
    'gif',
    'bmp',
    'tif',
    'tiff',
    'ico',
    'svg',
  ];

  /// Pictures and schematics are read whole into memory; audio and video are
  /// streamed by ffmpeg from their path and have no cap.
  static const maxInMemoryBytes = 256 * 1024 * 1024;

  /// Every extension some converter tool reads.
  static List<String> get inputExtensions => [
    ...pictureInputExtensions,
    ...kAudioInputExtensions,
    ...kVideoInputExtensions,
    for (final format in SchematicFormat.values) format.extension,
  ];

  static String extensionOf(String fileName) {
    final dot = fileName.lastIndexOf('.');
    if (dot < 0 || dot == fileName.length - 1) return '';
    return _canonical(fileName.substring(dot + 1));
  }

  static String _canonical(String extension) {
    final lower = extension.trim().toLowerCase().replaceFirst('.', '');
    return switch (lower) {
      'jpeg' => 'jpg',
      'tif' => 'tiff',
      _ => lower,
    };
  }

  static ConversionKind? kindOf(String fileName) {
    final dot = fileName.lastIndexOf('.');
    if (dot < 0) return null;
    final extension = fileName.substring(dot + 1).toLowerCase();
    if (pictureInputExtensions.contains(extension)) {
      return ConversionKind.picture;
    }
    if (kAudioInputExtensions.contains(extension)) return ConversionKind.audio;
    if (kVideoInputExtensions.contains(extension)) return ConversionKind.video;
    if (SchematicFormat.values.any((f) => f.extension == extension)) {
      return ConversionKind.schematic;
    }
    return null;
  }

  /// Every format [fileName] can be converted to, as extensions without a
  /// dot, never including its own format.
  static List<String> targetsFor(String fileName) {
    final kind = kindOf(fileName);
    if (kind == null) return const [];
    final own = extensionOf(fileName);
    return [
      for (final format in _targets(kind).keys)
        if (format != own) format,
    ];
  }

  /// Whether [target] has Smaller / Balanced / High presets for [fileName].
  static bool hasQualityChoice(String fileName, String target) {
    final kind = kindOf(fileName);
    if (kind != ConversionKind.audio && kind != ConversionKind.video) {
      return false;
    }
    final format = _targets(kind!)[_canonical(target)];
    return format is MediaFormat && format.hasQuality;
  }

  static Map<String, Object> _targets(ConversionKind kind) => switch (kind) {
    ConversionKind.picture => {
      for (final format in ImageConvert.targets) format.extension: format,
    },
    ConversionKind.audio => {
      for (final format in kAudioTargets) format.extension: format,
    },
    ConversionKind.video => {
      for (final format in kVideoTargets) format.extension: format,
      for (final format in kAudioTargets)
        if (!kVideoTargets.any((v) => v.extension == format.extension))
          format.extension: _audioOnly(format),
    },
    ConversionKind.schematic => {
      for (final format in SchematicFormat.values) format.extension: format,
    },
  };

  static MediaFormat _audioOnly(MediaFormat format) => MediaFormat(
    label: format.label,
    extension: format.extension,
    mimeType: format.mimeType,
    qualityArgs: [
      for (final args in format.qualityArgs) ['-vn', ...args],
    ],
  );

  /// Converts [sourceName] into [target] and writes it to [outputPath].
  ///
  /// The source is read from [inputPath], or from [bytes] when there is no
  /// file (a picture that only survives as the chat attachment's bytes).
  /// [quality] is 0 Smaller, 1 Balanced or 2 High, and only matters for
  /// formats with presets. Throws [FormatException] for a file or target the
  /// converter cannot handle and [FfmpegException] when ffmpeg is missing or
  /// fails.
  static Future<ConversionResult> convert({
    required String sourceName,
    required String target,
    required String outputPath,
    String? inputPath,
    Uint8List? bytes,
    int quality = 1,
  }) async {
    final kind = kindOf(sourceName);
    if (kind == null) {
      throw FormatException('$sourceName is not a file the converter reads.');
    }
    final wanted = _canonical(target);
    final format = _targets(kind)[wanted];
    if (format == null || wanted == extensionOf(sourceName)) {
      throw FormatException(
        '$sourceName cannot be converted to $wanted. '
        'Choose one of: ${targetsFor(sourceName).join(', ')}.',
      );
    }
    if (inputPath == null && bytes == null) {
      throw ArgumentError('Give inputPath or bytes.');
    }

    switch (kind) {
      case ConversionKind.audio || ConversionKind.video:
        final media = format as MediaFormat;
        final input = inputPath ?? await _scratchCopy(bytes!, sourceName);
        try {
          await Ffmpeg.transcodeToFile(
            inputPath: input,
            args: media.argsFor(quality),
            outputPath: outputPath,
          );
        } finally {
          if (inputPath == null) await _deleteQuietly(File(input).parent);
        }
        return ConversionResult(
          extension: media.extension,
          mimeType: media.mimeType,
        );
      case ConversionKind.picture:
        final picture = format as PictureFormat;
        final source = bytes ?? await _readCapped(inputPath!);
        final raster = extensionOf(sourceName) == 'svg'
            ? await rasterizeSvg(
                source,
                failedMessage: currentL.converterImageCouldNotRead,
              )
            : source;
        final image = img.decodeImage(raster);
        if (image == null) {
          throw FormatException(currentL.converterImageCouldNotRead);
        }
        await File(
          outputPath,
        ).writeAsBytes(ImageConvert.encode(image, picture), flush: true);
        return ConversionResult(
          extension: picture.extension,
          mimeType: picture.mimeType,
        );
      case ConversionKind.schematic:
        final schematicFormat = format as SchematicFormat;
        final source = bytes ?? await _readCapped(inputPath!);
        final export = SchematicService.save(
          SchematicService.load(source, sourceName),
          schematicFormat,
        );
        await File(outputPath).writeAsBytes(export.bytes, flush: true);
        return ConversionResult(
          extension: schematicFormat.extension,
          mimeType: 'application/octet-stream',
          notes: export.notes,
        );
    }
  }

  static Future<Uint8List> _readCapped(String path) async {
    final file = File(path);
    if (await file.length() > maxInMemoryBytes) {
      throw const FormatException(
        'This file is too large to convert here (maximum 256 MB).',
      );
    }
    return file.readAsBytes();
  }

  static Future<String> _scratchCopy(Uint8List bytes, String sourceName) async {
    final dir = await Directory.systemTemp.createTemp('luma_convert_');
    final path =
        '${dir.path}${Platform.pathSeparator}in.${extensionOf(sourceName)}';
    await File(path).writeAsBytes(bytes, flush: true);
    return path;
  }

  static Future<void> _deleteQuietly(Directory dir) async {
    try {
      await dir.delete(recursive: true);
    } catch (_) {}
  }
}
