import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

/// A finished recording, ready to send for transcription.
class VoiceClip {
  const VoiceClip(this.bytes, {this.format = 'wav'});

  final Uint8List bytes;

  /// The container the server is told about: `wav`, `flac` or `m4a`.
  final String format;
}

/// Why voice typing could not start or finish, with a message ready for a
/// snackbar.
class VoiceInputException implements Exception {
  const VoiceInputException(this.message, {this.code});

  final String message;
  final String? code;

  @override
  String toString() => message;
}

/// Records the user's voice for the Assistant's composer. An interface so
/// widget tests can stand in for the microphone.
abstract class VoiceRecorder {
  /// Starts recording. False when the user refused the microphone.
  Future<bool> start();

  /// Stops and returns the clip, or null when nothing was recorded.
  Future<VoiceClip?> stop();

  /// Stops and throws the recording away.
  Future<void> cancel();

  /// The microphone level, 0 (silence) to 1, while recording.
  Stream<double> get level;

  void dispose();
}

/// Everything the composer needs to offer its mic: how to record, and how
/// to turn a recording into text.
class VoiceInput {
  const VoiceInput({required this.recorder, required this.transcribe});

  final VoiceRecorder recorder;
  final Future<String> Function(VoiceClip clip) transcribe;

  /// The composer stops recording on its own here. The server refuses
  /// anything longer.
  static const maxDuration = Duration(minutes: 5);
}

/// [VoiceRecorder] on the `record` package: 16 kHz mono WAV, which Whisper
/// wants anyway and every platform luma runs on can write, into a temporary
/// file that is deleted as soon as it is read.
class MicVoiceRecorder implements VoiceRecorder {
  AudioRecorder? _recorder;
  String? _path;
  String _format = 'wav';

  AudioRecorder get _rec => _recorder ??= AudioRecorder();

  @override
  Future<bool> start() async {
    final rec = _rec;
    if (!await rec.hasPermission()) return false;
    final (encoder, format) = await _pickEncoder(rec);
    _format = format;
    final dir = await getTemporaryDirectory();
    final path = p.join(
      dir.path,
      'luma_voice_${DateTime.now().microsecondsSinceEpoch}.$format',
    );
    await rec.start(
      RecordConfig(
        encoder: encoder,
        sampleRate: 16000,
        numChannels: 1,
        noiseSuppress: true,
        echoCancel: true,
      ),
      path: path,
    );
    _path = path;
    return true;
  }

  static Future<(AudioEncoder, String)> _pickEncoder(AudioRecorder rec) async {
    for (final (encoder, format) in const [
      (AudioEncoder.wav, 'wav'),
      (AudioEncoder.flac, 'flac'),
      (AudioEncoder.aacLc, 'm4a'),
    ]) {
      if (await rec.isEncoderSupported(encoder)) return (encoder, format);
    }
    return (AudioEncoder.wav, 'wav');
  }

  @override
  Future<VoiceClip?> stop() async {
    final rec = _recorder;
    if (rec == null) return null;
    final path = await rec.stop() ?? _path;
    _path = null;
    if (path == null) return null;
    final file = File(path);
    try {
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      return bytes.isEmpty ? null : VoiceClip(bytes, format: _format);
    } finally {
      unawaited(_delete(file));
    }
  }

  @override
  Future<void> cancel() async {
    final path = _path;
    _path = null;
    try {
      await _recorder?.cancel();
    } catch (_) {}
    if (path != null) await _delete(File(path));
  }

  static Future<void> _delete(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }

  @override
  Stream<double> get level => _rec
      .onAmplitudeChanged(const Duration(milliseconds: 120))
      .map((a) => ((a.current + 50) / 50).clamp(0.0, 1.0));

  @override
  void dispose() {
    final path = _path;
    _path = null;
    final rec = _recorder;
    _recorder = null;
    if (rec != null) {
      unawaited(() async {
        try {
          await rec.cancel();
        } catch (_) {}
        await rec.dispose();
        if (path != null) await _delete(File(path));
      }());
    }
  }
}
