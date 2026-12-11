import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import '../../media/ffmpeg_service.dart';
import '../model/video_project.dart';
import 'frame_renderer.dart';

/// Decodes a picture file, scaled down to what a video can show.
Future<ui.Image> decodePicture(String path, {int longest = 2400}) async {
  final bytes = await File(path).readAsBytes();
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  final codec = await ui.instantiateImageCodecWithSize(
    buffer,
    getTargetSize: (w, h) {
      final big = math.max(w, h);
      if (big <= longest) return const ui.TargetImageSize();
      return ui.TargetImageSize(
        width: (w * longest / big).round(),
        height: (h * longest / big).round(),
      );
    },
  );
  final frame = await codec.getNextFrame();
  codec.dispose();
  return frame.image;
}

/// The editor's pictures and video frames. Anything not loaded yet comes
/// back null, starts loading, and tells listeners once it is there.
///
/// Video files are previewed from small stills ffmpeg pulls out of them: the
/// app has no video player, and stills can be scrubbed to the frame.
class MediaCache extends ChangeNotifier implements FrameSource {
  static const _maxFrames = 90;

  final Map<String, ui.Image> _pictures = {};
  final Set<String> _loading = {};
  final Set<String> _missing = {};
  final Map<String, _VideoStills> _videos = {};
  final LinkedHashMap<(String, int), ui.Image> _frames = LinkedHashMap();
  final Map<String, ui.Image> _lastShown = {};
  final Set<(String, int)> _loadingFrames = {};
  bool _disposed = false;

  /// Files that could not be read.
  Set<String> get missing => Set.unmodifiable(_missing);

  /// How far the stills of [path] are along, or null when they are done (or
  /// were never asked for).
  double? progressOf(String path) {
    final v = _videos[path];
    return v == null || v.done ? null : v.progress;
  }

  @override
  ui.Image? picture(String path) {
    final image = _pictures[path];
    if (image == null && !_missing.contains(path)) unawaited(load(path));
    return image;
  }

  /// Loads the picture at [path], if it is not there already.
  Future<void> load(String path) async {
    if (_pictures.containsKey(path) || !_loading.add(path)) return;
    try {
      final image = await decodePicture(path);
      if (_disposed) {
        image.dispose();
        return;
      }
      _pictures[path] = image;
      _missing.remove(path);
    } catch (_) {
      _missing.add(path);
    } finally {
      _loading.remove(path);
    }
    if (!_disposed) notifyListeners();
  }

  @override
  ui.Image? videoFrame(VideoClip clip, double seconds) {
    final video = _videos.putIfAbsent(clip.path, () {
      final v = _VideoStills(clip.path, clip.sourceDuration);
      unawaited(_extract(v));
      return v;
    });
    if (video.failed) {
      _missing.add(clip.path);
      return null;
    }
    final index = video.indexAt(seconds);
    _wantFrame(video, index + 1);
    _wantFrame(video, index + 2);
    final image = _wantFrame(video, index);
    if (image != null) _lastShown[clip.path] = image;
    return image ?? _lastShown[clip.path];
  }

  ui.Image? _wantFrame(_VideoStills video, int index) {
    final key = (video.path, index);
    final hit = _frames.remove(key);
    if (hit != null) {
      _frames[key] = hit;
      return hit;
    }
    if (index < video.ready && _loadingFrames.add(key)) {
      unawaited(_loadFrame(video, key));
    }
    return null;
  }

  Future<void> _loadFrame(_VideoStills video, (String, int) key) async {
    try {
      final image = await decodePicture(video.file(key.$2));
      if (_disposed) {
        image.dispose();
        return;
      }
      _frames[key] = image;
      while (_frames.length > _maxFrames) {
        final oldest = _frames.keys.first;
        final evicted = _frames.remove(oldest)!;
        if (!_lastShown.containsValue(evicted)) evicted.dispose();
      }
      notifyListeners();
    } catch (_) {
    } finally {
      _loadingFrames.remove(key);
    }
  }

  Future<void> _extract(_VideoStills v) async {
    try {
      final exe = await Ffmpeg.resolve();
      if (exe == null || _disposed) throw const FfmpegException('');
      final dir = await Directory.systemTemp.createTemp('luma_vstills_');
      v.dir = dir.path;
      final process = await Process.start(exe, [
        '-nostdin', '-y', '-hide_banner', '-loglevel', 'error', //
        '-i', v.path,
        '-an', '-sn',
        '-vf', "fps=${v.fps.toStringAsFixed(3)},scale=w='min(640,iw)':h=-2",
        '-q:v', '4', '-atomic_writing', '1', '-start_number', '0',
        '${dir.path}${Platform.pathSeparator}%06d.jpg',
      ]);
      v.process = process;
      if (_disposed) process.kill();
      unawaited(process.stdout.drain<void>());
      unawaited(process.stderr.drain<void>());
      final poll = Timer.periodic(const Duration(milliseconds: 350), (_) {
        if (v.count() && !_disposed) notifyListeners();
      });
      final code = await process.exitCode;
      poll.cancel();
      v.process = null;
      v.count();
      v.done = true;
      v.failed = code != 0 && v.ready == 0;
      if (_disposed) v.clean();
    } catch (_) {
      v.done = true;
      v.failed = true;
    }
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final i in _pictures.values) {
      i.dispose();
    }
    for (final i in {..._frames.values, ..._lastShown.values}) {
      i.dispose();
    }
    for (final v in _videos.values) {
      v.process?.kill();
      if (v.done) v.clean();
    }
    super.dispose();
  }
}

/// The stills of one video file, in a scratch folder.
class _VideoStills {
  _VideoStills(this.path, this.seconds)
      : fps = seconds <= 120 ? 15 : math.max(2, 1800 / seconds);

  final String path;
  final double seconds;

  /// Short files get a smooth preview; long ones fewer stills, so an hour of
  /// video does not fill the disk.
  final double fps;

  String? dir;
  Process? process;
  int ready = 0;
  bool done = false;
  bool failed = false;

  double get progress =>
      seconds <= 0 ? 0 : (ready / (seconds * fps)).clamp(0.0, 1.0);

  int indexAt(double at) {
    final i = (at * fps).floor();
    return done && ready > 0 ? i.clamp(0, ready - 1) : math.max(0, i);
  }

  String file(int index) =>
      '$dir${Platform.pathSeparator}${'$index'.padLeft(6, '0')}.jpg';

  /// Counts the stills on disk. True when there are more than before.
  bool count() {
    final before = ready;
    while (File(file(ready)).existsSync()) {
      ready++;
    }
    return ready > before;
  }

  void clean() {
    final d = dir;
    if (d == null) return;
    Directory(d).delete(recursive: true).ignore();
  }
}
