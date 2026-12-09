import 'macro_models.dart';

/// Web/stub recorder: global hooks are unavailable.
class MacroRecorder {
  const MacroRecorder._();

  static bool get supported => false;
  static bool get isRecording => false;

  static void start({required bool recordKeyboard}) {
    throw UnsupportedError('Macro recording is not supported on this platform.');
  }

  /// Drains the buffered events, stopping the hooks.
  static List<MacroEvent> stop() => const [];

  static void dispose() {}
}
