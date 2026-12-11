import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'video_project.dart';

/// Holds the open project, what is selected and where the playhead is, and
/// turns every edit into an undo step.
class VideoEditorController extends ChangeNotifier {
  VideoEditorController(this._project);

  static const _maxUndo = 100;
  static const _maxStillSeconds = 600.0;
  static const _mergeWindow = Duration(milliseconds: 1500);

  VideoProject _project;
  VideoProject get project => _project;

  final ValueNotifier<double> playhead = ValueNotifier(0);

  /// The module field the user clicked in the preview, so the panel can jump
  /// to it. The count makes clicking the same field twice count twice.
  final ValueNotifier<(String field, int count)?> focusedField =
      ValueNotifier(null);

  final List<VideoProject> _undo = [];
  final List<VideoProject> _redo = [];
  String? _mergeKey;
  DateTime _mergeAt = DateTime(0);

  String? _selectedId;
  String? get selectedId => _selectedId;

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  double get duration => _project.duration;

  @override
  void dispose() {
    playhead.dispose();
    focusedField.dispose();
    super.dispose();
  }

  // ── Editing ───────────────────────────────────────────────────────────

  /// Replaces the project. Edits sharing a [mergeKey] in quick succession
  /// (typing, dragging) become one undo step.
  void apply(VideoProject next, {String? mergeKey}) {
    final now = DateTime.now();
    final merges = mergeKey != null &&
        mergeKey == _mergeKey &&
        now.difference(_mergeAt) < _mergeWindow;
    if (!merges) {
      _undo.add(_project);
      if (_undo.length > _maxUndo) _undo.removeAt(0);
    }
    _redo.clear();
    _mergeKey = mergeKey;
    _mergeAt = now;
    _set(next);
  }

  void _set(VideoProject next) {
    _project = next.copyWith(updatedAt: DateTime.now());
    if (_selectedId != null && !_exists(_selectedId!)) _selectedId = null;
    if (playhead.value > duration) playhead.value = duration;
    notifyListeners();
  }

  void undo() {
    if (_undo.isEmpty) return;
    _redo.add(_project);
    _mergeKey = null;
    _set(_undo.removeLast());
  }

  void redo() {
    if (_redo.isEmpty) return;
    _undo.add(_project);
    _mergeKey = null;
    _set(_redo.removeLast());
  }

  void select(String? id) {
    if (_selectedId == id) return;
    _selectedId = id;
    notifyListeners();
  }

  /// Selects clip [id] and, when the playhead is elsewhere, brings it on
  /// screen, so what is being edited is what is being looked at.
  void show(String id) {
    select(id);
    final index = _project.clips.indexWhere((c) => c.id == id);
    if (index < 0 || _project.positionAt(playhead.value)?.index == index) {
      return;
    }
    final length = _project.clips[index].duration;
    seek(_project.clipStart(index) + math.min(2.4, length * 0.6));
  }

  void focusField(String field) {
    focusedField.value = (field, (focusedField.value?.$2 ?? 0) + 1);
  }

  void seek(double time) {
    playhead.value = time.clamp(0.0, math.max(0.0, duration)).toDouble();
  }

  // ── Lookups ───────────────────────────────────────────────────────────

  TrackClip? clipById(String? id) {
    for (final c in _project.clips) {
      if (c.id == id) return c;
    }
    return null;
  }

  OverlayItem? overlayById(String? id) {
    for (final o in _project.overlays) {
      if (o.id == id) return o;
    }
    return null;
  }

  AudioItem? audioById(String? id) {
    for (final a in _project.audio) {
      if (a.id == id) return a;
    }
    return null;
  }

  bool _exists(String id) =>
      clipById(id) != null || overlayById(id) != null || audioById(id) != null;

  // ── Adding ────────────────────────────────────────────────────────────

  /// Where a newly added clip goes: after the selected one, or at the end.
  int get insertIndex {
    final i = _project.clips.indexWhere((c) => c.id == _selectedId);
    return i < 0 ? _project.clips.length : i + 1;
  }

  void addClip(TrackClip clip, {int? index}) {
    final at = (index ?? insertIndex).clamp(0, _project.clips.length);
    apply(_project.copyWith(
      clips: [..._project.clips]..insert(at, clip),
    ));
    select(clip.id);
    seek(_project.clipStart(at) + math.min(1.6, clip.duration * 0.5));
  }

  /// Lays [item] over the video. Added at the very end it moves back over
  /// the last clip instead of hanging over nothing, and the playhead steps
  /// past its entrance so it can be seen straight away.
  void addOverlay(OverlayItem item) {
    final track = _project.trackDuration;
    final placed = track > 0 && item.start > track - 1
        ? item.copyWith(start: math.max(0.0, track - item.duration))
        : item;
    apply(_project.copyWith(overlays: [..._project.overlays, placed]));
    select(placed.id);
    seek(placed.start + math.min(0.6, placed.duration * 0.4));
  }

  /// Puts a sound on the timeline. One that outlasts the picture is cut off
  /// where the picture ends.
  void addAudio(MediaFile file, {double? at}) {
    final picture = _project.copyWith(audio: const []).duration;
    var start = math.max(0.0, at ?? 0);
    if (picture > 0 && start > picture - kMinItemSeconds) start = 0;
    var length = file.duration > 0 ? file.duration : 10.0;
    if (picture > 0) length = math.min(length, picture - start);
    final item = AudioItem(
      id: newVideoId('audio'),
      path: file.path,
      name: file.name,
      start: start,
      duration: math.max(kMinItemSeconds, length),
      sourceDuration: math.max(file.duration, length),
    );
    apply(_project.copyWith(audio: [..._project.audio, item]));
    select(item.id);
  }

  void addMedia(List<MediaFile> files) {
    final known = {for (final m in _project.media) m.path};
    final fresh = [
      for (final f in files)
        if (known.add(f.path)) f,
    ];
    if (fresh.isEmpty) return;
    apply(_project.copyWith(media: [..._project.media, ...fresh]));
  }

  /// Takes a file out of the media list. Clips already using it stay.
  void removeMedia(String path) {
    apply(_project.copyWith(media: [
      for (final m in _project.media)
        if (m.path != path) m,
    ]));
  }

  // ── Changing ──────────────────────────────────────────────────────────

  void updateClip(TrackClip next, {String? mergeKey}) => apply(
        _project.copyWith(clips: [
          for (final c in _project.clips) c.id == next.id ? next : c,
        ]),
        mergeKey: mergeKey,
      );

  void updateOverlay(OverlayItem next, {String? mergeKey}) => apply(
        _project.copyWith(overlays: [
          for (final o in _project.overlays) o.id == next.id ? next : o,
        ]),
        mergeKey: mergeKey,
      );

  void updateAudio(AudioItem next, {String? mergeKey}) => apply(
        _project.copyWith(audio: [
          for (final a in _project.audio) a.id == next.id ? next : a,
        ]),
        mergeKey: mergeKey,
      );

  void setModuleValue(String clipId, String field, String value) {
    final clip = clipById(clipId);
    if (clip is! ModuleClip || clip.values[field] == value) return;
    updateClip(
      clip.copyWith(values: {...clip.values, field: value}),
      mergeKey: 'value-$clipId-$field',
    );
  }

  /// Uses the same transition into every clip but the first.
  void setTransitionEverywhere(ClipTransition transition) => apply(
        _project.copyWith(clips: [
          for (var i = 0; i < _project.clips.length; i++)
            i == 0
                ? _project.clips[i]
                : _project.clips[i].rebase(transition: transition),
        ]),
      );

  /// Moves clip [id] so it ends up at [target], counted without it.
  void moveClip(String id, int target) {
    final from = _project.clips.indexWhere((c) => c.id == id);
    if (from < 0) return;
    final clips = [..._project.clips];
    final clip = clips.removeAt(from);
    final at = target.clamp(0, clips.length);
    if (at == from) return;
    clips.insert(at, clip);
    apply(_project.copyWith(clips: clips));
  }

  /// Sets how long clip [id] lasts, within what its file has left.
  void setClipDuration(String id, double seconds, {String? mergeKey}) {
    final clip = clipById(id);
    if (clip == null) return;
    final limit = clip is VideoClip
        ? math.max(kMinItemSeconds, clip.sourceDuration - clip.trimStart)
        : _maxStillSeconds;
    updateClip(
      clip.rebase(duration: seconds.clamp(kMinItemSeconds, limit).toDouble()),
      mergeKey: mergeKey,
    );
  }

  /// Drags the left edge of [original] by [delta] seconds. A video loses its
  /// opening; anything else just gets shorter or longer.
  void trimClipStart(TrackClip original, double delta, {String? mergeKey}) {
    if (original is VideoClip) {
      final d = delta
          .clamp(-original.trimStart, original.duration - kMinItemSeconds)
          .toDouble();
      updateClip(
        original
            .copyWith(trimStart: original.trimStart + d)
            .rebase(duration: original.duration - d),
        mergeKey: mergeKey,
      );
      return;
    }
    final seconds = (original.duration - delta)
        .clamp(kMinItemSeconds, _maxStillSeconds)
        .toDouble();
    updateClip(original.rebase(duration: seconds), mergeKey: mergeKey);
  }

  void trimOverlayStart(
    OverlayItem original,
    double delta, {
    String? mergeKey,
  }) {
    final d = delta
        .clamp(-original.start, original.duration - kMinItemSeconds)
        .toDouble();
    updateOverlay(
      original.copyWith(
        start: original.start + d,
        duration: original.duration - d,
      ),
      mergeKey: mergeKey,
    );
  }

  void trimAudioStart(AudioItem original, double delta, {String? mergeKey}) {
    final d = delta
        .clamp(
          -math.min(original.start, original.trimStart),
          original.duration - kMinItemSeconds,
        )
        .toDouble();
    updateAudio(
      original.copyWith(
        start: original.start + d,
        trimStart: original.trimStart + d,
        duration: original.duration - d,
      ),
      mergeKey: mergeKey,
    );
  }

  void setAudioDuration(
    AudioItem original,
    double seconds, {
    String? mergeKey,
  }) {
    final limit =
        math.max(kMinItemSeconds, original.sourceDuration - original.trimStart);
    updateAudio(
      original.copyWith(
        duration: seconds.clamp(kMinItemSeconds, limit).toDouble(),
      ),
      mergeKey: mergeKey,
    );
  }

  void removeSelected() {
    final id = _selectedId;
    if (id == null) return;
    apply(_project.copyWith(
      clips: [
        for (final c in _project.clips)
          if (c.id != id) c,
      ],
      overlays: [
        for (final o in _project.overlays)
          if (o.id != id) o,
      ],
      audio: [
        for (final a in _project.audio)
          if (a.id != id) a,
      ],
    ));
  }

  void duplicateSelected() {
    final id = _selectedId;
    if (id == null) return;
    final index = _project.clips.indexWhere((c) => c.id == id);
    if (index >= 0) {
      final copy = _project.clips[index].rebase(id: newVideoId('clip'));
      apply(_project.copyWith(
        clips: [..._project.clips]..insert(index + 1, copy),
      ));
      select(copy.id);
      return;
    }
    final overlay = overlayById(id);
    if (overlay != null) {
      addOverlay(overlay.copyWith(
        id: newVideoId('over'),
        x: (overlay.x + 0.04).clamp(0.0, 1.0),
        y: (overlay.y + 0.04).clamp(0.0, 1.0),
      ));
      return;
    }
    final audio = audioById(id);
    if (audio != null) {
      final copy = audio.copyWith(id: newVideoId('audio'), start: audio.end);
      apply(_project.copyWith(audio: [..._project.audio, copy]));
      select(copy.id);
    }
  }

  /// Whether the playhead stands somewhere [split] can cut.
  bool get canSplit => _splitTarget() != null;

  /// What a split would cut: the selected overlay or sound when the playhead
  /// is over it, otherwise the clip under the playhead.
  String? _splitTarget() {
    final t = playhead.value;
    bool inside(double start, double end) =>
        t > start + kMinItemSeconds && t < end - kMinItemSeconds;
    final overlay = overlayById(_selectedId);
    if (overlay != null && inside(overlay.start, overlay.end)) {
      return overlay.id;
    }
    final audio = audioById(_selectedId);
    if (audio != null && inside(audio.start, audio.end)) return audio.id;
    final at = _project.positionAt(t);
    if (at == null) return null;
    final start = _project.clipStart(at.index);
    final clip = _project.clips[at.index];
    return inside(start, start + clip.duration) ? clip.id : null;
  }

  /// Cuts the item under the playhead in two.
  void split() {
    final id = _splitTarget();
    if (id == null) return;
    final t = playhead.value;

    final overlay = overlayById(id);
    if (overlay != null) {
      final left = t - overlay.start;
      final back = overlay.copyWith(
        id: newVideoId('over'),
        start: t,
        duration: overlay.duration - left,
        animation: OverlayAnimation.none,
      );
      apply(_project.copyWith(overlays: [
        for (final o in _project.overlays)
          if (o.id == id) ...[o.copyWith(duration: left), back] else o,
      ]));
      select(back.id);
      return;
    }

    final audio = audioById(id);
    if (audio != null) {
      final left = t - audio.start;
      final back = audio.copyWith(
        id: newVideoId('audio'),
        start: t,
        trimStart: audio.trimStart + left,
        duration: audio.duration - left,
        fadeIn: 0,
      );
      apply(_project.copyWith(audio: [
        for (final a in _project.audio)
          if (a.id == id) ...[
            a.copyWith(duration: left, fadeOut: 0),
            back,
          ] else
            a,
      ]));
      select(back.id);
      return;
    }

    final index = _project.clips.indexWhere((c) => c.id == id);
    final clip = _project.clips[index];
    final left = t - _project.clipStart(index);
    var back = clip.rebase(
      id: newVideoId('clip'),
      duration: clip.duration - left,
      transition: ClipTransition.none,
    );
    if (back is VideoClip) {
      back = back.copyWith(trimStart: back.trimStart + left);
    } else if (back is ModuleClip) {
      back = back.copyWith(offset: back.offset + left);
    }
    apply(_project.copyWith(
      clips: [..._project.clips]
        ..[index] = clip.rebase(duration: left)
        ..insert(index + 1, back),
    ));
    select(back.id);
  }

  // ── Snapping ──────────────────────────────────────────────────────────

  /// Moves [time] onto the nearest edge on the timeline when one lies within
  /// [reach] seconds.
  double snap(double time, double reach, {String? ignore}) {
    var best = time;
    var bestDistance = reach;
    void consider(double edge) {
      final d = (edge - time).abs();
      if (d < bestDistance) {
        best = edge;
        bestDistance = d;
      }
    }

    consider(0);
    consider(playhead.value);
    var at = 0.0;
    for (final c in _project.clips) {
      at += c.duration;
      consider(at);
    }
    for (final o in _project.overlays) {
      if (o.id == ignore) continue;
      consider(o.start);
      consider(o.end);
    }
    for (final a in _project.audio) {
      if (a.id == ignore) continue;
      consider(a.start);
      consider(a.end);
    }
    return best;
  }
}
