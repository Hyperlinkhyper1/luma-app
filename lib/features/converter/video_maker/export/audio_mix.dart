import 'dart:math' as math;

import '../model/video_project.dart';

/// The ffmpeg command that mixes a project's sound: the inputs, then the
/// filter that trims, fades, places and adds them up.
class AudioMix {
  const AudioMix(this.args);

  final List<String> args;

  /// Same text, same sound. Tells the editor when its mix is out of date.
  String get signature => args.join('\u0001');

  /// Null when the project makes no sound.
  static AudioMix? of(VideoProject project) {
    final total = project.duration;
    if (total <= 0) return null;
    final inputs = <String>[];
    final filters = <String>[];
    final labels = <String>[];

    void add({
      required String path,
      required double from,
      required double seconds,
      required double at,
      required double volume,
      double fadeIn = 0,
      double fadeOut = 0,
    }) {
      final length = math.min(seconds, total - at);
      if (length <= 0.02 || volume <= 0.001) return;
      final n = labels.length;
      inputs.addAll(['-i', path]);
      final chain = [
        'atrim=start=${_s(from)}:duration=${_s(length)}',
        'asetpts=PTS-STARTPTS',
        'aresample=48000',
        'aformat=sample_fmts=fltp:channel_layouts=stereo',
        if ((volume - 1).abs() > 0.001) 'volume=${_s(volume)}',
        if (fadeIn > 0.01)
          'afade=t=in:st=0:d=${_s(math.min(fadeIn, length))}',
        if (fadeOut > 0.01)
          'afade=t=out:st=${_s(math.max(0, length - fadeOut))}'
              ':d=${_s(math.min(fadeOut, length))}',
        if (at > 0.001) 'adelay=${(at * 1000).round()}:all=1',
      ];
      filters.add('[$n:a]${chain.join(',')}[a$n]');
      labels.add('[a$n]');
    }

    var start = 0.0;
    for (final c in project.clips) {
      if (c is VideoClip && c.hasAudio) {
        add(
          path: c.path,
          from: c.trimStart,
          seconds: c.duration,
          at: start,
          volume: c.volume,
        );
      }
      start += c.duration;
    }
    for (final a in project.audio) {
      add(
        path: a.path,
        from: a.trimStart,
        seconds: a.duration,
        at: a.start,
        volume: a.volume,
        fadeIn: a.fadeIn,
        fadeOut: a.fadeOut,
      );
    }
    if (labels.isEmpty) return null;

    final sum = labels.length == 1
        ? '${labels.single}anull'
        : '${labels.join()}amix=inputs=${labels.length}'
            ':duration=longest:normalize=0';
    filters.add('$sum,alimiter=limit=0.97:level=disabled,apad,'
        'atrim=end=${_s(total)}[out]');
    return AudioMix([
      ...inputs,
      '-filter_complex',
      filters.join(';'),
      '-map',
      '[out]',
      '-c:a',
      'pcm_s16le',
      '-ar',
      '48000',
    ]);
  }

  static String _s(double v) => v.toStringAsFixed(3);
}
