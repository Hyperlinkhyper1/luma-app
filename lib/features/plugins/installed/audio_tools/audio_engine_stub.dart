import 'dart:typed_data';

import 'audio_types.dart';
import 'eq.dart';

/// Web/stub: there is no microphone routing outside the desktop app.
class AudioEngine implements SoundOutput {
  AudioEngine._();

  static bool get supported => false;

  static Future<AudioDevices> listDevices() async => AudioDevices.empty;

  static Future<MicrophoneApps> listMicrophoneApps() async => const {};

  static Future<AudioEngine> start({
    required String? inputId,
    required String? outputId,
    required String? steamMicrophoneId,
    required bool hearVoice,
    required bool hearSounds,
    required EqSettings eq,
    required bool bypass,
    required void Function(AudioLevels levels) onLevels,
    required void Function(AudioEngineError error) onError,
    required void Function(String id) onSoundEnded,
  }) async => throw const AudioEngineException(AudioEngineError.failed);

  void updateEq(EqSettings eq) {}

  void setBypass(bool bypass) {}

  void setHearing({required bool voice, required bool sounds}) {}

  @override
  void playSound(String id, Float32List samples, double volume) {}

  @override
  void setSoundVolume(String id, double volume) {}

  @override
  void stopSound(String id) {}

  Future<void> stop() async {}
}
