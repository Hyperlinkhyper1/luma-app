import 'dart:math' as math;
import 'dart:ui' show Size;

/// The shortest a clip, overlay or piece of music may be trimmed to.
const double kMinItemSeconds = 0.4;

int _idCounter = 0;

/// A fresh id, unique across everything in a project.
String newVideoId(String prefix) {
  _idCounter++;
  final stamp = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  return '${prefix}_${stamp}_${_idCounter.toRadixString(36)}';
}

/// The shape of the finished video.
enum VideoAspect {
  portrait(9, 16),
  landscape(16, 9),
  square(1, 1),
  social(4, 5);

  const VideoAspect(this.w, this.h);
  final int w;
  final int h;

  String get label => '$w:$h';
  double get ratio => w / h;

  /// Pixel size with the short side at [shortSide]. Both sides come out even,
  /// which H.264 needs.
  Size pixels(int shortSide) {
    double even(double v) => ((v / 2).round() * 2).toDouble();
    final s = shortSide.toDouble();
    return w <= h
        ? Size(even(s), even(s * h / w))
        : Size(even(s * w / h), even(s));
  }
}

/// How a clip on the main track comes on screen.
enum ClipTransition { none, fade, push, rise, zoom, circle, stripes }

/// The slow move over a still picture.
enum ImageMotion { none, zoomIn, zoomOut, panLeft, panRight }

/// How an overlay appears and leaves.
enum OverlayAnimation { none, fade, pop, slide, typewriter }

/// How a text overlay is dressed.
enum TextLook { plain, box, outline }

T _enum<T extends Enum>(List<T> values, Object? name, T fallback) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  return fallback;
}

double _d(Object? v, double fallback) {
  if (v is num && v.isFinite) return v.toDouble();
  return fallback;
}

/// Something on the main track. The main track has no gaps: a clip starts
/// where the one before it ends.
sealed class TrackClip {
  const TrackClip({
    required this.id,
    required this.duration,
    this.transition = ClipTransition.none,
  });

  final String id;
  final double duration;
  final ClipTransition transition;

  TrackClip rebase({String? id, double? duration, ClipTransition? transition});

  Map<String, Object?> toJson();

  Map<String, Object?> _base(String kind) => {
        'kind': kind,
        'id': id,
        'duration': duration,
        'transition': transition.name,
      };

  static TrackClip? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    if (id is! String) return null;
    final duration = math.max(kMinItemSeconds, _d(raw['duration'], 4));
    final transition =
        _enum(ClipTransition.values, raw['transition'], ClipTransition.none);
    switch (raw['kind']) {
      case 'module':
        final module = raw['module'];
        if (module is! String) return null;
        final values = raw['values'];
        return ModuleClip(
          id: id,
          duration: duration,
          transition: transition,
          moduleId: module,
          paletteId: raw['palette'] is String ? raw['palette'] as String : '',
          offset: math.max(0, _d(raw['offset'], 0)),
          values: {
            if (values is Map)
              for (final e in values.entries)
                if (e.key is String && e.value is String)
                  e.key as String: e.value as String,
          },
        );
      case 'image':
        final path = raw['path'];
        if (path is! String) return null;
        return ImageClip(
          id: id,
          duration: duration,
          transition: transition,
          path: path,
          fill: raw['fill'] != false,
          motion: _enum(ImageMotion.values, raw['motion'], ImageMotion.zoomIn),
        );
      case 'video':
        final path = raw['path'];
        if (path is! String) return null;
        return VideoClip(
          id: id,
          duration: duration,
          transition: transition,
          path: path,
          trimStart: math.max(0, _d(raw['trimStart'], 0)),
          sourceDuration:
              math.max(duration, _d(raw['sourceDuration'], duration)),
          hasAudio: raw['hasAudio'] == true,
          volume: _d(raw['volume'], 1).clamp(0.0, 2.0),
          fill: raw['fill'] != false,
        );
    }
    return null;
  }
}

/// A module out of a preset: an animated scene the user fills in.
class ModuleClip extends TrackClip {
  const ModuleClip({
    required super.id,
    required super.duration,
    super.transition,
    required this.moduleId,
    required this.paletteId,
    required this.values,
    this.offset = 0,
  });

  final String moduleId;
  final String paletteId;

  /// How far into the module's animation this clip starts. Only the back
  /// half of a split module has one.
  final double offset;

  /// What the user filled in, by field id. Pictures hold a file path.
  final Map<String, String> values;

  ModuleClip copyWith({
    String? paletteId,
    Map<String, String>? values,
    double? offset,
  }) =>
      ModuleClip(
        id: id,
        duration: duration,
        transition: transition,
        moduleId: moduleId,
        paletteId: paletteId ?? this.paletteId,
        values: values ?? this.values,
        offset: offset ?? this.offset,
      );

  @override
  ModuleClip rebase({
    String? id,
    double? duration,
    ClipTransition? transition,
  }) =>
      ModuleClip(
        id: id ?? this.id,
        duration: duration ?? this.duration,
        transition: transition ?? this.transition,
        moduleId: moduleId,
        paletteId: paletteId,
        values: values,
        offset: offset,
      );

  @override
  Map<String, Object?> toJson() => {
        ..._base('module'),
        'module': moduleId,
        'palette': paletteId,
        'values': values,
        if (offset > 0) 'offset': offset,
      };
}

/// A still picture.
class ImageClip extends TrackClip {
  const ImageClip({
    required super.id,
    required super.duration,
    super.transition,
    required this.path,
    this.fill = true,
    this.motion = ImageMotion.zoomIn,
  });

  final String path;

  /// Fills the whole frame, cropping what does not fit.
  final bool fill;
  final ImageMotion motion;

  ImageClip copyWith({String? path, bool? fill, ImageMotion? motion}) =>
      ImageClip(
        id: id,
        duration: duration,
        transition: transition,
        path: path ?? this.path,
        fill: fill ?? this.fill,
        motion: motion ?? this.motion,
      );

  @override
  ImageClip rebase({
    String? id,
    double? duration,
    ClipTransition? transition,
  }) =>
      ImageClip(
        id: id ?? this.id,
        duration: duration ?? this.duration,
        transition: transition ?? this.transition,
        path: path,
        fill: fill,
        motion: motion,
      );

  @override
  Map<String, Object?> toJson() => {
        ..._base('image'),
        'path': path,
        'fill': fill,
        'motion': motion.name,
      };
}

/// A piece of a video file.
class VideoClip extends TrackClip {
  const VideoClip({
    required super.id,
    required super.duration,
    super.transition,
    required this.path,
    required this.sourceDuration,
    this.trimStart = 0,
    this.hasAudio = false,
    this.volume = 1,
    this.fill = true,
  });

  final String path;

  /// Where in the file this clip starts, in seconds.
  final double trimStart;
  final double sourceDuration;
  final bool hasAudio;
  final double volume;
  final bool fill;

  VideoClip copyWith({double? trimStart, double? volume, bool? fill}) =>
      VideoClip(
        id: id,
        duration: duration,
        transition: transition,
        path: path,
        sourceDuration: sourceDuration,
        trimStart: trimStart ?? this.trimStart,
        hasAudio: hasAudio,
        volume: volume ?? this.volume,
        fill: fill ?? this.fill,
      );

  @override
  VideoClip rebase({
    String? id,
    double? duration,
    ClipTransition? transition,
  }) =>
      VideoClip(
        id: id ?? this.id,
        duration: duration ?? this.duration,
        transition: transition ?? this.transition,
        path: path,
        sourceDuration: sourceDuration,
        trimStart: trimStart,
        hasAudio: hasAudio,
        volume: volume,
        fill: fill,
      );

  @override
  Map<String, Object?> toJson() => {
        ..._base('video'),
        'path': path,
        'trimStart': trimStart,
        'sourceDuration': sourceDuration,
        'hasAudio': hasAudio,
        'volume': volume,
        'fill': fill,
      };
}

/// Text or a picture lying over the main track.
class OverlayItem {
  const OverlayItem({
    required this.id,
    required this.start,
    required this.duration,
    this.x = 0.5,
    this.y = 0.5,
    this.size = 0.1,
    this.rotation = 0,
    this.animation = OverlayAnimation.pop,
    this.path,
    this.text = '',
    this.font = 'heavy',
    this.color = 0xFFFFFFFF,
    this.look = TextLook.plain,
  });

  final String id;
  final double start;
  final double duration;

  /// Where the middle sits, as a fraction of the frame.
  final double x;
  final double y;

  /// Letter height (text) or width (pictures), as a fraction of the frame's
  /// short side.
  final double size;

  /// Degrees, clockwise.
  final double rotation;
  final OverlayAnimation animation;

  /// The picture file, or null for text.
  final String? path;
  final String text;
  final String font;
  final int color;
  final TextLook look;

  bool get isText => path == null;
  double get end => start + duration;

  OverlayItem copyWith({
    String? id,
    double? start,
    double? duration,
    double? x,
    double? y,
    double? size,
    double? rotation,
    OverlayAnimation? animation,
    String? path,
    String? text,
    String? font,
    int? color,
    TextLook? look,
  }) =>
      OverlayItem(
        id: id ?? this.id,
        start: start ?? this.start,
        duration: duration ?? this.duration,
        x: x ?? this.x,
        y: y ?? this.y,
        size: size ?? this.size,
        rotation: rotation ?? this.rotation,
        animation: animation ?? this.animation,
        path: path ?? this.path,
        text: text ?? this.text,
        font: font ?? this.font,
        color: color ?? this.color,
        look: look ?? this.look,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'start': start,
        'duration': duration,
        'x': x,
        'y': y,
        'size': size,
        'rotation': rotation,
        'animation': animation.name,
        if (path != null) 'path': path,
        'text': text,
        'font': font,
        'color': color,
        'look': look.name,
      };

  static OverlayItem? fromJson(Object? raw) {
    if (raw is! Map || raw['id'] is! String) return null;
    return OverlayItem(
      id: raw['id'] as String,
      start: math.max(0, _d(raw['start'], 0)),
      duration: math.max(kMinItemSeconds, _d(raw['duration'], 3)),
      x: _d(raw['x'], 0.5),
      y: _d(raw['y'], 0.5),
      size: _d(raw['size'], 0.1).clamp(0.01, 3.0),
      rotation: _d(raw['rotation'], 0),
      animation:
          _enum(OverlayAnimation.values, raw['animation'], OverlayAnimation.pop),
      path: raw['path'] is String ? raw['path'] as String : null,
      text: raw['text'] is String ? raw['text'] as String : '',
      font: raw['font'] is String ? raw['font'] as String : 'heavy',
      color: raw['color'] is int ? raw['color'] as int : 0xFFFFFFFF,
      look: _enum(TextLook.values, raw['look'], TextLook.plain),
    );
  }
}

/// A piece of music or sound under the video.
class AudioItem {
  const AudioItem({
    required this.id,
    required this.path,
    required this.name,
    required this.start,
    required this.duration,
    required this.sourceDuration,
    this.trimStart = 0,
    this.volume = 0.8,
    this.fadeIn = 0,
    this.fadeOut = 1,
  });

  final String id;
  final String path;
  final String name;
  final double start;
  final double duration;
  final double sourceDuration;
  final double trimStart;
  final double volume;
  final double fadeIn;
  final double fadeOut;

  double get end => start + duration;

  AudioItem copyWith({
    String? id,
    double? start,
    double? duration,
    double? trimStart,
    double? volume,
    double? fadeIn,
    double? fadeOut,
  }) =>
      AudioItem(
        id: id ?? this.id,
        path: path,
        name: name,
        start: start ?? this.start,
        duration: duration ?? this.duration,
        sourceDuration: sourceDuration,
        trimStart: trimStart ?? this.trimStart,
        volume: volume ?? this.volume,
        fadeIn: fadeIn ?? this.fadeIn,
        fadeOut: fadeOut ?? this.fadeOut,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'path': path,
        'name': name,
        'start': start,
        'duration': duration,
        'sourceDuration': sourceDuration,
        'trimStart': trimStart,
        'volume': volume,
        'fadeIn': fadeIn,
        'fadeOut': fadeOut,
      };

  static AudioItem? fromJson(Object? raw) {
    if (raw is! Map || raw['id'] is! String || raw['path'] is! String) {
      return null;
    }
    final duration = math.max(kMinItemSeconds, _d(raw['duration'], 4));
    return AudioItem(
      id: raw['id'] as String,
      path: raw['path'] as String,
      name: raw['name'] is String ? raw['name'] as String : '',
      start: math.max(0, _d(raw['start'], 0)),
      duration: duration,
      sourceDuration: math.max(duration, _d(raw['sourceDuration'], duration)),
      trimStart: math.max(0, _d(raw['trimStart'], 0)),
      volume: _d(raw['volume'], 0.8).clamp(0.0, 2.0),
      fadeIn: math.max(0, _d(raw['fadeIn'], 0)),
      fadeOut: math.max(0, _d(raw['fadeOut'], 0)),
    );
  }
}

enum MediaKind { image, video, audio }

/// A file the user brought into the project.
class MediaFile {
  const MediaFile({
    required this.path,
    required this.kind,
    this.duration = 0,
    this.hasAudio = false,
  });

  final String path;
  final MediaKind kind;
  final double duration;
  final bool hasAudio;

  String get name => path.split(RegExp(r'[\\/]')).last;

  static const imageExtensions = ['png', 'jpg', 'jpeg', 'webp', 'bmp', 'gif'];
  static const videoExtensions = [
    'mp4', 'mov', 'webm', 'mkv', 'avi', 'm4v', 'mpg', 'mpeg', 'ogv', 'wmv', //
  ];
  static const audioExtensions = [
    'mp3', 'wav', 'm4a', 'ogg', 'flac', 'aac', 'opus', 'wma', 'aiff', //
  ];

  static MediaKind? kindOf(String path) {
    final dot = path.lastIndexOf('.');
    if (dot < 0) return null;
    final ext = path.substring(dot + 1).toLowerCase();
    if (imageExtensions.contains(ext)) return MediaKind.image;
    if (videoExtensions.contains(ext)) return MediaKind.video;
    if (audioExtensions.contains(ext)) return MediaKind.audio;
    return null;
  }

  Map<String, Object?> toJson() => {
        'path': path,
        'kind': kind.name,
        'duration': duration,
        'hasAudio': hasAudio,
      };

  static MediaFile? fromJson(Object? raw) {
    if (raw is! Map || raw['path'] is! String) return null;
    return MediaFile(
      path: raw['path'] as String,
      kind: _enum(MediaKind.values, raw['kind'], MediaKind.image),
      duration: _d(raw['duration'], 0),
      hasAudio: raw['hasAudio'] == true,
    );
  }
}

/// Where a moment of the video lands on the main track.
class TrackPosition {
  const TrackPosition(this.index, this.local);
  final int index;
  final double local;
}

/// A whole video: what is on the timeline and the files it draws from.
/// Immutable, so an undo step is simply an older copy.
class VideoProject {
  const VideoProject({
    required this.id,
    required this.name,
    required this.aspect,
    this.clips = const [],
    this.overlays = const [],
    this.audio = const [],
    this.media = const [],
    required this.updatedAt,
  });

  factory VideoProject.create({
    required String name,
    required VideoAspect aspect,
    List<TrackClip> clips = const [],
  }) =>
      VideoProject(
        id: newVideoId('video'),
        name: name,
        aspect: aspect,
        clips: clips,
        updatedAt: DateTime.now(),
      );

  final String id;
  final String name;
  final VideoAspect aspect;
  final List<TrackClip> clips;
  final List<OverlayItem> overlays;
  final List<AudioItem> audio;
  final List<MediaFile> media;
  final DateTime updatedAt;

  VideoProject copyWith({
    String? id,
    String? name,
    VideoAspect? aspect,
    List<TrackClip>? clips,
    List<OverlayItem>? overlays,
    List<AudioItem>? audio,
    List<MediaFile>? media,
    DateTime? updatedAt,
  }) =>
      VideoProject(
        id: id ?? this.id,
        name: name ?? this.name,
        aspect: aspect ?? this.aspect,
        clips: clips ?? this.clips,
        overlays: overlays ?? this.overlays,
        audio: audio ?? this.audio,
        media: media ?? this.media,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  double get trackDuration => clips.fold(0.0, (sum, c) => sum + c.duration);

  /// How long the video runs. Music never stretches it: a three-minute song
  /// under a thirty-second video is cut off with the picture.
  double get duration {
    var total = trackDuration;
    for (final o in overlays) {
      if (o.end > total) total = o.end;
    }
    if (total > 0) return total;
    for (final a in audio) {
      if (a.end > total) total = a.end;
    }
    return total;
  }

  bool get isEmpty => clips.isEmpty && overlays.isEmpty && audio.isEmpty;

  /// When clip [index] starts.
  double clipStart(int index) {
    var start = 0.0;
    for (var i = 0; i < index && i < clips.length; i++) {
      start += clips[i].duration;
    }
    return start;
  }

  /// The clip on screen at [time], or null past the end of the main track.
  /// The very last moment still belongs to the last clip.
  TrackPosition? positionAt(double time) {
    if (clips.isEmpty || time < 0) return null;
    var start = 0.0;
    for (var i = 0; i < clips.length; i++) {
      final end = start + clips[i].duration;
      if (time < end - 1e-9) return TrackPosition(i, time - start);
      start = end;
    }
    if (time <= start + 1e-6) {
      return TrackPosition(clips.length - 1, clips.last.duration);
    }
    return null;
  }

  Map<String, Object?> toJson() => {
        'version': 1,
        'id': id,
        'name': name,
        'aspect': aspect.name,
        'updatedAt': updatedAt.toIso8601String(),
        'clips': [for (final c in clips) c.toJson()],
        'overlays': [for (final o in overlays) o.toJson()],
        'audio': [for (final a in audio) a.toJson()],
        'media': [for (final m in media) m.toJson()],
      };

  static VideoProject? fromJson(Object? raw) {
    if (raw is! Map || raw['id'] is! String) return null;
    List<T> list<T extends Object>(Object? v, T? Function(Object?) read) => [
          if (v is List)
            for (final e in v)
              if (read(e) case final T item) item,
        ];
    return VideoProject(
      id: raw['id'] as String,
      name: raw['name'] is String ? raw['name'] as String : '',
      aspect: _enum(VideoAspect.values, raw['aspect'], VideoAspect.portrait),
      updatedAt: DateTime.tryParse('${raw['updatedAt']}') ?? DateTime(2026),
      clips: list(raw['clips'], TrackClip.fromJson),
      overlays: list(raw['overlays'], OverlayItem.fromJson),
      audio: list(raw['audio'], AudioItem.fromJson),
      media: list(raw['media'], MediaFile.fromJson),
    );
  }
}

/// Sorts timed items into as few rows as possible without two overlapping in
/// one row. Returns the row of each item, in the order given.
List<int> packLanes(List<(double start, double end)> items) {
  final order = [for (var i = 0; i < items.length; i++) i]
    ..sort((a, b) => items[a].$1.compareTo(items[b].$1));
  final laneEnds = <double>[];
  final lanes = List.filled(items.length, 0);
  for (final i in order) {
    final (start, end) = items[i];
    var lane = laneEnds.indexWhere((e) => e <= start + 1e-6);
    if (lane < 0) {
      lane = laneEnds.length;
      laneEnds.add(end);
    } else {
      laneEnds[lane] = end;
    }
    lanes[i] = lane;
  }
  return lanes;
}
