import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../l10n/current_l.dart';
import '../voice/voice_input.dart';
import 'silence_detector.dart';

enum LiveMic { off, starting, recording, transcribing }

/// One turn of talking to luma: record until the talking stops, then hand
/// the words to [onText]. Shared by the live view and the always-on island.
class LiveTalk extends ChangeNotifier {
  LiveTalk({required this.onText, this.clock = DateTime.now});

  final ValueChanged<String> onText;
  final DateTime Function() clock;

  /// The microphone level, 0–1, while recording.
  final level = ValueNotifier<double>(0);

  LiveMic get mic => _mic;
  LiveMic _mic = LiveMic.off;

  /// Why the last attempt to talk came to nothing, until the next.
  String? get problem => _problem;
  String? _problem;

  VoiceInput? _voice;
  VoiceRecorder? _recorder;
  Timer? _maxTimer;
  StreamSubscription<double>? _levelSub;
  bool _disposed = false;

  Future<void> start(VoiceInput voice) async {
    if (_mic != LiveMic.off) return;
    _voice = voice;
    _problem = null;
    _set(LiveMic.starting);
    final bool allowed;
    try {
      allowed = await voice.recorder.start();
    } catch (_) {
      _end(currentL.assistantVoiceRecordFailed);
      return;
    }
    if (_disposed || _mic != LiveMic.starting) {
      unawaited(voice.recorder.cancel());
      return;
    }
    if (!allowed) {
      _end(currentL.assistantVoiceNoPermission);
      return;
    }
    _recorder = voice.recorder;
    final silence = SilenceDetector();
    final started = clock();
    _set(LiveMic.recording);
    _maxTimer = Timer(VoiceInput.maxDuration, () => unawaited(finish()));
    _levelSub = voice.recorder.level.listen((value) {
      if (_mic != LiveMic.recording) return;
      level.value = value;
      switch (silence.add(value, clock().difference(started))) {
        case SilenceVerdict.keepListening:
          break;
        case SilenceVerdict.finished:
          unawaited(finish());
        case SilenceVerdict.nothingSaid:
          cancel();
          _end(currentL.assistantVoiceNothingHeard);
      }
    }, onError: (_) {});
  }

  Future<void> finish() async {
    final voice = _voice;
    if (voice == null || _mic != LiveMic.recording) return;
    _stopMeters();
    _set(LiveMic.transcribing);
    try {
      final clip = await voice.recorder.stop();
      final text = clip == null ? '' : await voice.transcribe(clip);
      if (_disposed) return;
      if (text.isEmpty) {
        _end(currentL.assistantVoiceNothingHeard);
        return;
      }
      _end();
      onText(text);
    } on VoiceInputException catch (e) {
      _end(e.message);
    } catch (_) {
      _end(currentL.assistantVoiceRecordFailed);
    }
  }

  /// Drops the recording. One that is still starting is dropped by [start]
  /// once it has started.
  void cancel() {
    if (_mic == LiveMic.transcribing) return;
    final recorder = _recorder;
    if (recorder != null) {
      _stopMeters();
      unawaited(recorder.cancel());
    }
    _set(LiveMic.off);
  }

  void clearProblem() {
    if (_problem == null) return;
    _problem = null;
    _set(_mic);
  }

  void _stopMeters() {
    _maxTimer?.cancel();
    unawaited(_levelSub?.cancel());
    _levelSub = null;
    _recorder = null;
    level.value = 0;
  }

  void _end([String? problem]) {
    _problem = problem;
    _set(LiveMic.off);
  }

  void _set(LiveMic mic) {
    _mic = mic;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    cancel();
    level.dispose();
    super.dispose();
  }
}
