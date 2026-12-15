import 'dart:math' as math;

/// What the live assistant should do with its recording right now.
enum SilenceVerdict { keepListening, finished, nothingSaid }

/// Decides from the microphone level when someone is done talking, so the
/// live assistant needs no stop button. The room's own noise is measured
/// along the way: a fan or a hot microphone raises the bar instead of
/// keeping the recording open forever.
class SilenceDetector {
  static const pause = Duration(milliseconds: 1600);
  static const patience = Duration(seconds: 8);
  static const _aboveNoise = 0.16;
  static const _minSpeech = 0.22;

  double _noise = 1;
  Duration? _lastSpeech;

  /// Takes the [level] (0–1) measured [at] this far into the recording.
  SilenceVerdict add(double level, Duration at) {
    _noise = level < _noise ? level : math.min(1, _noise + 0.002);
    if (level > math.max(_minSpeech, _noise + _aboveNoise)) _lastSpeech = at;
    final last = _lastSpeech;
    if (last == null) {
      return at >= patience
          ? SilenceVerdict.nothingSaid
          : SilenceVerdict.keepListening;
    }
    return at - last >= pause
        ? SilenceVerdict.finished
        : SilenceVerdict.keepListening;
  }
}
