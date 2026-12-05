import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../converter/file_conversion.dart';
import '../converter/media/ffmpeg_service.dart';
import 'assistant_files.dart';
import 'providers/ai_client.dart';

typedef FileConverterFn =
    Future<ConversionResult> Function({
      required String sourceName,
      required String target,
      required String outputPath,
      String? inputPath,
      Uint8List? bytes,
      int quality,
    });

/// The Assistant's `convert_file` tool: turns a file the user attached into
/// another format with the converter, on this device.
///
/// The model never reads the file. It only sees the attachment's name, its
/// format and the formats it can become, then names a target; the bytes go
/// from disk to the converter to the Artifacts folder without touching a
/// provider or the luma server.
class AssistantFileConverter {
  AssistantFileConverter(this._store, {this.convert = FileConversion.convert});

  final AssistantArtifactStore _store;

  /// Swappable so tests need no ffmpeg.
  final FileConverterFn convert;

  static const toolName = 'convert_file';

  static const schema = AiToolDefinition(
    name: toolName,
    description:
        'Convert a file the user attached into another format. Luma does the '
        'conversion locally on the user\'s device: you do not read or need the '
        'file\'s contents, only its name and the target format listed for it '
        'in its <luma_attachment>. Works for pictures, audio, video (including '
        'pulling the audio out of a video) and Minecraft schematics. Call it '
        'once per file and format. The converted file appears in the chat; do '
        'not claim it exists until this tool succeeds.',
    parameters: {
      'type': 'object',
      'properties': {
        'file_name': {
          'type': 'string',
          'description': 'The attachment\'s name exactly as attached.',
        },
        'target_format': {
          'type': 'string',
          'description':
              'The extension to convert to, without a dot, e.g. mp3 or png.',
        },
        'quality': {
          'type': 'string',
          'enum': ['smaller', 'balanced', 'high'],
          'description':
              'Only for lossy audio (mp3, ogg, m4a, aac). Defaults to balanced.',
        },
      },
      'required': ['file_name', 'target_format'],
    },
  );

  /// Whether this turn should offer the tool at all.
  static bool offeredFor(Iterable<AssistantAttachment> attachments) =>
      attachments.any((a) => a.isConvertible);

  /// Runs the tool against the conversation's [attachments], newest last.
  /// The returned map is for the model and never holds a local path; a
  /// successful result also carries the full artifact under `artifact` for
  /// the chat to show, which the caller removes before replying.
  Future<Map<String, dynamic>> execute(
    int conversationId,
    Map<String, dynamic> input,
    List<AssistantAttachment> attachments,
  ) async {
    final fileName = (input['file_name'] as String? ?? '').trim();
    final target = (input['target_format'] as String? ?? '')
        .trim()
        .toLowerCase()
        .replaceFirst('.', '');
    final convertible = attachments.where((a) => a.isConvertible).toList();
    if (fileName.isEmpty || target.isEmpty) {
      return {
        'status': 'needs_info',
        'message': 'Name the attached file and the format to convert it to.',
      };
    }
    final attachment =
        _lastWhere(convertible, (a) => a.name == fileName) ??
        _lastWhere(
          convertible,
          (a) => a.name.toLowerCase() == fileName.toLowerCase(),
        );
    if (attachment == null) {
      return {
        'status': 'needs_info',
        'message': convertible.isEmpty
            ? 'No convertible file is attached to this chat.'
            : 'No attached file is called "$fileName". Attached: '
                  '${convertible.map((a) => a.name).toSet().join(', ')}.',
      };
    }
    final targets = FileConversion.targetsFor(attachment.name);
    final canonical = switch (target) {
      'jpeg' => 'jpg',
      'tif' => 'tiff',
      _ => target,
    };
    if (!targets.contains(canonical)) {
      return {
        'status': 'invalid',
        'message':
            '${attachment.name} cannot be converted to $target. '
            'Choose one of: ${targets.join(', ')}.',
      };
    }

    final path = attachment.localPath;
    final onDisk = path != null && await File(path).exists();
    final bytes = !onDisk && attachment.base64Data != null
        ? base64Decode(attachment.base64Data!)
        : null;
    if (!onDisk && bytes == null) {
      return {
        'status': 'unavailable',
        'message':
            '${attachment.name} is no longer where it was attached from on '
            'this device (moved, deleted, or attached on another device). Ask '
            'the user to attach it again.',
      };
    }

    final stem = p
        .basenameWithoutExtension(attachment.name)
        .replaceAll(RegExp(r'[^\p{L}\p{N} _.-]', unicode: true), '_');
    final outName =
        '${stem.isEmpty ? 'converted' : stem.substring(0, stem.length.clamp(0, 80))}.$canonical';
    final out = await _store.newFile(outName);
    final ConversionResult result;
    try {
      result = await convert(
        sourceName: attachment.name,
        target: canonical,
        outputPath: out.path,
        inputPath: onDisk ? path : null,
        bytes: bytes,
        quality: switch (input['quality']) {
          'smaller' => 0,
          'high' => 2,
          _ => 1,
        },
      );
    } on FfmpegException catch (e) {
      await _deleteQuietly(out);
      return {
        'status': 'unavailable',
        'message':
            '${e.message} Audio and video need ffmpeg; the user can set it up '
            'from the Converter page.',
      };
    } on FormatException catch (e) {
      await _deleteQuietly(out);
      return {'status': 'invalid', 'message': e.message};
    } catch (e) {
      await _deleteQuietly(out);
      return {'status': 'error', 'message': 'The conversion failed: $e'};
    }

    final artifact = await _store.registerFile(
      conversationId,
      out,
      name: outName,
      mimeType: result.mimeType,
    );
    final size = await out.length();
    return {
      'status': 'created',
      'name': outName,
      'from': attachment.name,
      'format': result.extension,
      'size': AssistantAttachment.formatBytes(size),
      if (result.notes.isNotEmpty) 'notes': result.notes,
      'artifact': artifact,
    };
  }

  static T? _lastWhere<T>(List<T> items, bool Function(T) test) {
    for (final item in items.reversed) {
      if (test(item)) return item;
    }
    return null;
  }

  static Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }
}
