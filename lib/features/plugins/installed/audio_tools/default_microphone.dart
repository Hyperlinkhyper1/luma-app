import 'package:flutter/services.dart';

/// Which microphone was the Windows default before luma's own took its
/// place. Kept on disk while it lasts, so a luma that crashed can still put
/// everything back the next time it starts.
class HeldMicrophone {
  const HeldMicrophone({required this.id, required this.previous});

  final String id;

  /// One id per Windows role: console, multimedia, communications.
  final List<String> previous;

  Map<String, Object?> toJson() => {'id': id, 'previous': previous};

  static HeldMicrophone? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final previous = json['previous'];
    if (id is! String || previous is! List || previous.length != 3) return null;
    return HeldMicrophone(
      id: id,
      previous: [for (final p in previous) p is String ? p : ''],
    );
  }
}

/// The runner's side (`windows/runner/default_microphone.cpp`) does the work
/// and gives the microphone back by itself when luma quits.
class DefaultMicrophone {
  const DefaultMicrophone();

  static const _channel = MethodChannel('luma/microphone');

  Future<List<String>> read() async =>
      await _channel.invokeListMethod<String>('defaults') ?? const [];

  Future<bool> take(HeldMicrophone held) async =>
      await _channel.invokeMethod<bool>('take', held.toJson()) ?? false;

  Future<void> recover(HeldMicrophone held) =>
      _channel.invokeMethod<void>('recover', held.toJson());

  Future<void> giveBack() => _channel.invokeMethod<void>('giveBack');
}

/// Call before `exit`, which skips the clean-up in the runner: without luma
/// running, its microphone is silent.
Future<void> giveDefaultMicrophoneBack() async {
  try {
    await const DefaultMicrophone().giveBack().timeout(
      const Duration(seconds: 2),
    );
  } catch (_) {
    // The next start puts it back.
  }
}
