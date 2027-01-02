import 'dart:typed_data';

/// Everything luma mixes is mono at this rate.
const kAudioSampleRate = 48000;

/// How much of a file the soundboard plays at most.
const kLongestSound = Duration(minutes: 10);

/// An audio endpoint as Windows lists it.
class AudioDevice {
  const AudioDevice({required this.id, required this.name});

  final String id;
  final String name;

  /// Virtual cables are the bridge into Discord and friends: whatever luma
  /// plays into one shows up as a microphone on the other side.
  bool get isVirtualCable {
    final n = name.toLowerCase();
    return n.contains('cable') ||
        n.contains('voicemeeter') ||
        n.contains('vb-audio') ||
        n.contains('virtual') ||
        isSteamMicrophone;
  }

  /// The microphone Steam installs for Remote Play. Both of its halves are
  /// ordinary devices, so it does what a virtual cable does.
  bool get isSteamMicrophone =>
      name.toLowerCase().contains('steam streaming microphone');

  /// The part Windows puts in brackets, which both halves of a cable share:
  /// "CABLE Input (VB-Audio Virtual Cable)".
  String? get adapterName {
    final open = name.indexOf('(');
    final close = name.lastIndexOf(')');
    return open < 0 || close <= open ? null : name.substring(open + 1, close);
  }

  /// Certain to pass on what is played into it. Other devices that call
  /// themselves virtual, such as a VR headset's, may not.
  bool get _passesSoundOn {
    final n = name.toLowerCase();
    return isSteamMicrophone ||
        n.contains('virtual cable') ||
        n.contains('hi-fi cable');
  }
}

/// A microphone other apps can choose, and the output that feeds it.
class VirtualMicrophone {
  const VirtualMicrophone({required this.output, required this.input});

  final AudioDevice output;
  final AudioDevice input;
}

class AudioDevices {
  const AudioDevices({
    this.inputs = const [],
    this.outputs = const [],
    this.defaultInputId,
    this.defaultOutputId,
  });

  static const empty = AudioDevices();

  final List<AudioDevice> inputs;
  final List<AudioDevice> outputs;
  final String? defaultInputId;
  final String? defaultOutputId;

  AudioDevice? input(String? id) {
    for (final d in inputs) {
      if (d.id == id) return d;
    }
    return null;
  }

  /// The microphone that hears what is played into [outputId].
  VirtualMicrophone? microphoneFedBy(String? outputId) {
    for (final out in outputs) {
      if (out.id != outputId || !out._passesSoundOn) continue;
      for (final mic in inputs) {
        if (mic.adapterName != null && mic.adapterName == out.adapterName) {
          return VirtualMicrophone(output: out, input: mic);
        }
      }
    }
    return null;
  }

  /// The one to use without asking: a cable the user installed for this,
  /// else Steam's.
  VirtualMicrophone? get virtualMicrophone {
    VirtualMicrophone? steam;
    for (final out in outputs) {
      final mic = microphoneFedBy(out.id);
      if (mic == null) continue;
      if (!out.isSteamMicrophone) return mic;
      steam ??= mic;
    }
    return steam;
  }

  /// The playback side of a virtual cable (e.g. "CABLE Input"), if one is
  /// installed.
  AudioDevice? get virtualCableOutput {
    for (final d in outputs) {
      if (d.isVirtualCable) return d;
    }
    return null;
  }
}

/// The apps that listen to a microphone, by the id of that microphone.
typedef MicrophoneApps = Map<String, Set<String>>;

/// The apps that don't hear luma because they listen to another microphone
/// than [ownId]. One that listens to both hears luma too.
List<String> appsMissingLuma(MicrophoneApps apps, String ownId) {
  final hears = apps[ownId] ?? const <String>{};
  final missing = {
    for (final MapEntry(:key, :value) in apps.entries)
      if (key != ownId) ...value,
  }.difference(hears);
  return missing.toList()
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
}

/// Where a soundboard sound goes while the engine runs.
abstract interface class SoundOutput {
  void playSound(String id, Float32List samples, double volume);
  void setSoundVolume(String id, double volume);
  void stopSound(String id);
}

/// Peak levels (0..1) of the last block, before and after the EQ.
class AudioLevels {
  const AudioLevels(this.input, this.output);

  static const silent = AudioLevels(0, 0);

  final double input;
  final double output;
}

/// Why the audio engine could not start or stopped on its own.
enum AudioEngineError {
  deviceMissing,
  deviceInUse,
  deviceLost,
  micBlocked,
  failed,
}

class AudioEngineException implements Exception {
  const AudioEngineException(this.error, [this.detail]);

  final AudioEngineError error;
  final String? detail;

  @override
  String toString() => 'AudioEngineException($error, $detail)';
}
