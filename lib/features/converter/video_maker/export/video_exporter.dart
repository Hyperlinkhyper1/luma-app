import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../../media/ffmpeg_service.dart';
import '../../../../l10n/current_l.dart';
import '../model/video_project.dart';
import '../modules/video_module.dart';
import '../render/frame_renderer.dart';
import '../render/media_cache.dart';
import 'audio_mix.dart';

/// How good the exported picture looks, and how big its file gets.
enum ExportQuality {
  small(26),
  good(20),
  best(16);

  const ExportQuality(this.crf);
  final int crf;
}

class ExportSettings {
  const ExportSettings({
    this.shortSide = 1080,
    this.fps = 30,
    this.quality = ExportQuality.good,
  });

  final int shortSide;
  final int fps;
  final ExportQuality quality;
}

class ExportCancelled implements Exception {
  const ExportCancelled();
}

/// Lets the user stop an export that is running.
class ExportCancelToken {
  bool _cancelled = false;
  bool get cancelled => _cancelled;
  void cancel() => _cancelled = true;
  void check() {
    if (_cancelled) throw const ExportCancelled();
  }
}

/// Renders a project's sound to a WAV at [outputPath].
Future<void> renderAudioMix(AudioMix mix, String outputPath) async {
  final exe = await Ffmpeg.resolve();
  if (exe == null) throw FfmpegException(currentL.ffmpegNotFound);
  final result = await Process.run(exe, [
    '-nostdin', '-y', '-hide_banner', '-loglevel', 'error', //
    ...mix.args,
    outputPath,
  ]);
  if (result.exitCode != 0) {
    throw FfmpegException(_why('${result.stderr}', result.exitCode));
  }
}

String _why(String stderr, int code) {
  final text = stderr.trim();
  return text.isEmpty
      ? currentL.ffmpegFailedExitCode(code)
      : currentL.ffmpegFailedWithDetail(text.split('\n').first.trim());
}

/// Turns a project into an MP4: draws every frame, hands them to ffmpeg one
/// by one, and lays the sound under them.
class VideoExporter {
  VideoExporter({required this.locale});

  final String locale;

  Future<void> export(
    VideoProject project, {
    required String outputPath,
    required ExportSettings settings,
    required ExportCancelToken token,
    void Function(double progress)? onProgress,
  }) async {
    final exe = await Ffmpeg.resolve();
    if (exe == null) throw FfmpegException(currentL.ffmpegNotFound);

    final scratch = await Directory.systemTemp.createTemp('luma_vmaker_');
    final sep = Platform.pathSeparator;
    final movie = '${scratch.path}${sep}out.mp4';
    final size = project.aspect.pixels(settings.shortSide);
    final source = _ExportSource(exe, size, settings.fps);
    Process? encoder;
    try {
      String? sound;
      final mix = AudioMix.of(project);
      if (mix != null) {
        sound = '${scratch.path}${sep}sound.wav';
        await renderAudioMix(mix, sound);
      }
      token.check();
      for (final path in projectPictures(project)) {
        await source.loadPicture(path);
      }
      token.check();

      final w = size.width.round();
      final h = size.height.round();
      encoder = await Process.start(exe, [
        '-y', '-hide_banner', '-loglevel', 'error', //
        '-f', 'rawvideo', '-pix_fmt', 'rgba', '-s', '${w}x$h',
        '-r', '${settings.fps}', '-i', 'pipe:0',
        if (sound != null) ...['-i', sound],
        '-vf', 'scale=out_color_matrix=bt709:out_range=tv,format=yuv420p',
        '-c:v', 'libx264', '-preset', 'veryfast',
        '-crf', '${settings.quality.crf}',
        '-colorspace', 'bt709', '-color_primaries', 'bt709',
        '-color_trc', 'bt709',
        if (sound != null) ...['-c:a', 'aac', '-b:a', '192k'],
        '-movflags', '+faststart',
        movie,
      ]);
      final errors = encoder.stderr
          .transform(const Utf8Decoder(allowMalformed: true))
          .join();
      unawaited(encoder.stdout.drain<void>());
      encoder.stdin.done.ignore();

      final renderer = FrameRenderer(source: source, locale: locale);
      final frames = math.max(1, (project.duration * settings.fps).round());
      try {
        for (var f = 0; f < frames; f++) {
          token.check();
          final time = f / settings.fps;
          await source.prepare(project, time);
          final bytes = await _draw(renderer, project, time, size);
          encoder.stdin.add(bytes);
          await encoder.stdin.flush();
          onProgress?.call((f + 1) / frames);
        }
        await encoder.stdin.close();
      } on ExportCancelled {
        rethrow;
      } catch (e) {
        // A broken pipe means ffmpeg gave up; what it printed says why.
        encoder.kill();
        final said = (await errors).trim();
        if (said.isEmpty) rethrow;
        throw FfmpegException(_why(said, await encoder.exitCode));
      }
      final code = await encoder.exitCode;
      final said = await errors;
      encoder = null;
      if (code != 0 || !File(movie).existsSync()) {
        throw FfmpegException(_why(said, code));
      }
      token.check();
      try {
        await File(movie).rename(outputPath);
      } on FileSystemException {
        await File(movie).copy(outputPath);
      }
    } finally {
      encoder?.kill();
      await encoder?.exitCode;
      await source.dispose();
      try {
        await scratch.delete(recursive: true);
      } catch (_) {}
    }
  }

  Future<Uint8List> _draw(
    FrameRenderer renderer,
    VideoProject project,
    double time,
    ui.Size size,
  ) async {
    final recorder = ui.PictureRecorder();
    renderer.paint(ui.Canvas(recorder), size, project, time);
    final picture = recorder.endRecording();
    final image =
        await picture.toImage(size.width.round(), size.height.round());
    picture.dispose();
    final data = await image.toByteData();
    image.dispose();
    return data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }
}

/// Feeds the export full-size pictures and video frames.
class _ExportSource implements FrameSource {
  _ExportSource(this.exe, this.size, this.fps);

  final String exe;
  final ui.Size size;
  final int fps;
  final Map<String, ui.Image> _pictures = {};
  final Map<String, _ClipReader> _readers = {};

  Future<void> loadPicture(String path) async {
    if (_pictures.containsKey(path)) return;
    try {
      _pictures[path] = await decodePicture(path, longest: 3000);
    } catch (_) {
      // A picture that went missing shows its stand-in, as in the editor.
    }
  }

  /// Gets the video frames [time] needs, including those of a clip on its way
  /// out, and lets go of clips already over.
  Future<void> prepare(VideoProject project, double time) async {
    final at = project.positionAt(time);
    final wanted = <(VideoClip, double)>[];
    if (at != null) {
      final clip = project.clips[at.index];
      if (clip is VideoClip) wanted.add((clip, at.local));
      if (at.local < FrameRenderer.transitionSeconds(project, at.index)) {
        final before = project.clips[at.index - 1];
        if (before is VideoClip) wanted.add((before, before.duration));
      }
    }
    final ids = {for (final (c, _) in wanted) c.id};
    for (final id in [..._readers.keys]) {
      if (!ids.contains(id)) await _readers.remove(id)!.close();
    }
    for (final (clip, local) in wanted) {
      final reader = _readers[clip.id] ??=
          await _ClipReader.open(exe, clip, size, fps);
      await reader.advance((math.min(local, clip.duration) * fps).round());
    }
  }

  @override
  ui.Image? picture(String path) => _pictures[path];

  @override
  ui.Image? videoFrame(VideoClip clip, double seconds) =>
      _readers[clip.id]?.image;

  Future<void> dispose() async {
    for (final r in _readers.values) {
      await r.close();
    }
    _readers.clear();
    for (final i in _pictures.values) {
      i.dispose();
    }
  }
}

/// Reads one clip's frames out of ffmpeg, in order, already cut to the size
/// of the finished video. Letting ffmpeg do the fitting means a phone video
/// that is only marked as turned comes out upright.
class _ClipReader {
  _ClipReader._(this._process, this._width, this._height)
      : _stream = StreamIterator(_process.stdout);

  static Future<_ClipReader> open(
    String exe,
    VideoClip clip,
    ui.Size size,
    int fps,
  ) async {
    final w = size.width.round();
    final h = size.height.round();
    final fit = clip.fill
        ? 'scale=$w:$h:force_original_aspect_ratio=increase,crop=$w:$h'
        : 'scale=$w:$h:force_original_aspect_ratio=decrease,'
            'pad=$w:$h:(ow-iw)/2:(oh-ih)/2:color=black';
    final process = await Process.start(exe, [
      '-nostdin', '-hide_banner', '-loglevel', 'error', //
      '-ss', clip.trimStart.toStringAsFixed(3),
      '-i', clip.path,
      '-t', (clip.duration + 0.5).toStringAsFixed(3),
      '-an', '-sn',
      '-vf', 'fps=$fps,$fit,setsar=1',
      '-f', 'rawvideo', '-pix_fmt', 'rgba', 'pipe:1',
    ]);
    unawaited(process.stderr.drain<void>());
    return _ClipReader._(process, w, h);
  }

  final Process _process;
  final int _width;
  final int _height;
  final StreamIterator<List<int>> _stream;
  final ListQueue<Uint8List> _chunks = ListQueue();
  int _buffered = 0;
  int _index = -1;
  bool _ended = false;

  /// The newest frame read. A clip that runs out keeps its last one.
  ui.Image? image;

  Future<void> advance(int target) async {
    Uint8List? latest;
    while (_index < target && !_ended) {
      final frame = await _read(_width * _height * 4);
      if (frame == null) {
        _ended = true;
        break;
      }
      _index++;
      latest = frame;
    }
    if (latest == null) return;
    final decoded = Completer<ui.Image>();
    ui.decodeImageFromPixels(
        latest, _width, _height, ui.PixelFormat.rgba8888, decoded.complete);
    final next = await decoded.future;
    image?.dispose();
    image = next;
  }

  Future<Uint8List?> _read(int length) async {
    while (_buffered < length) {
      if (!await _stream.moveNext()) return null;
      final chunk = _stream.current;
      _chunks.add(chunk is Uint8List ? chunk : Uint8List.fromList(chunk));
      _buffered += chunk.length;
    }
    final out = Uint8List(length);
    var at = 0;
    while (at < length) {
      final chunk = _chunks.removeFirst();
      final take = math.min(chunk.length, length - at);
      out.setRange(at, at + take, chunk);
      at += take;
      if (take < chunk.length) {
        _chunks.addFirst(Uint8List.sublistView(chunk, take));
      }
    }
    _buffered -= length;
    return out;
  }

  Future<void> close() async {
    _process.kill();
    await _stream.cancel();
    image?.dispose();
    image = null;
  }
}
