import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../theme/luma_theme.dart';
import '../model/video_editor_controller.dart';
import '../model/video_project.dart';
import '../modules/video_module.dart';
import '../render/frame_renderer.dart';
import '../render/media_cache.dart';
import 'inspector_panel.dart' show clipName;
import 'library_panel.dart';

/// The timeline: overlays on top, the main track below them, sound at the
/// bottom, and the playhead across all of it.
class VideoTimeline extends StatefulWidget {
  const VideoTimeline({
    super.key,
    required this.controller,
    required this.cache,
    required this.renderer,
    required this.zoom,
    required this.onZoom,
    required this.onSeek,
  });

  final VideoEditorController controller;
  final MediaCache cache;
  final FrameRenderer renderer;

  /// Pixels per second.
  final double zoom;
  final ValueChanged<double> onZoom;

  /// The user moved the playhead themself.
  final ValueChanged<double> onSeek;

  static const minZoom = 12.0;
  static const maxZoom = 220.0;

  @override
  State<VideoTimeline> createState() => _VideoTimelineState();
}

const _pad = 18.0;
const _rulerH = 26.0;
const _overlayH = 30.0;
const _clipH = 62.0;
const _audioH = 34.0;
const _gap = 6.0;

class _VideoTimelineState extends State<VideoTimeline> {
  final ScrollController _scroll = ScrollController();
  final GlobalKey _bodyKey = GlobalKey();

  /// The clip being moved, and how far it has been pulled.
  String? _movingId;
  double _movingBy = 0;

  /// Where a clip would land: the gap before this index.
  int? _dropIndex;

  int _gesture = 0;
  TrackClip? _clipBefore;
  OverlayItem? _overlayBefore;
  AudioItem? _audioBefore;
  double _dragX = 0;

  VideoEditorController get _c => widget.controller;
  double get _pps => widget.zoom;

  @override
  void initState() {
    super.initState();
    _c.playhead.addListener(_follow);
  }

  @override
  void dispose() {
    _c.playhead.removeListener(_follow);
    _scroll.dispose();
    super.dispose();
  }

  double _x(double time) => _pad + time * _pps;
  double _time(double x) => math.max(0, (x - _pad) / _pps);

  /// Keeps the playhead in view.
  void _follow() {
    if (!_scroll.hasClients || !_scroll.position.hasContentDimensions) return;
    final x = _x(_c.playhead.value);
    final position = _scroll.position;
    final left = position.pixels;
    final right = left + position.viewportDimension;
    if (x > right - 24) {
      _scroll.jumpTo(
          (x - position.viewportDimension * 0.25).clamp(0.0, position.maxScrollExtent));
    } else if (x < left + 4) {
      _scroll.jumpTo((x - 60).clamp(0.0, position.maxScrollExtent));
    }
  }

  void _wheel(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (e) {
      final scroll = (e as PointerScrollEvent).scrollDelta;
      final keys = HardwareKeyboard.instance;
      if (keys.isControlPressed || keys.isMetaPressed) {
        final next = (_pps * (scroll.dy > 0 ? 0.87 : 1.15))
            .clamp(VideoTimeline.minZoom, VideoTimeline.maxZoom)
            .toDouble();
        widget.onZoom(next);
        return;
      }
      if (!_scroll.hasClients) return;
      final by = scroll.dx.abs() > scroll.dy.abs() ? scroll.dx : scroll.dy;
      _scroll.jumpTo((_scroll.offset + by)
          .clamp(0.0, _scroll.position.maxScrollExtent));
    });
  }

  double _localX(Offset global) {
    final box = _bodyKey.currentContext?.findRenderObject() as RenderBox?;
    return box == null ? 0 : box.globalToLocal(global).dx;
  }

  // ── Dragging clips on the main track ────────────────────────────────

  /// The gap nearest to [x], leaving out clip [skip].
  int _gapAt(double x, {String? skip}) {
    var index = 0;
    var start = 0.0;
    for (final c in _c.project.clips) {
      if (c.id == skip) {
        start += c.duration;
        continue;
      }
      if (x < _x(start + c.duration / 2)) return index;
      start += c.duration;
      index++;
    }
    return index;
  }

  void _moveStart(String id, DragStartDetails d) {
    _c.select(id);
    setState(() {
      _movingId = id;
      _movingBy = 0;
      _dragX = d.globalPosition.dx;
    });
  }

  void _moveUpdate(DragUpdateDetails d) {
    final id = _movingId;
    if (id == null) return;
    final index = _c.project.clips.indexWhere((c) => c.id == id);
    if (index < 0) return;
    final by = d.globalPosition.dx - _dragX;
    final clip = _c.project.clips[index];
    final centre =
        _x(_c.project.clipStart(index) + clip.duration / 2) + by;
    setState(() {
      _movingBy = by;
      _dropIndex = by.abs() < 6 ? null : _gapAt(centre, skip: id);
    });
  }

  void _moveEnd() {
    final id = _movingId;
    final target = _dropIndex;
    setState(() {
      _movingId = null;
      _movingBy = 0;
      _dropIndex = null;
    });
    if (id != null && target != null) _c.moveClip(id, target);
  }

  /// Where the line marking [gap] goes. [skip] is the clip being moved, which
  /// the gaps are counted without.
  double _gapX(int gap, {String? skip}) {
    var seen = 0;
    var start = 0.0;
    for (final c in _c.project.clips) {
      if (c.id != skip) {
        if (seen == gap) return _x(start);
        seen++;
      }
      start += c.duration;
    }
    return _x(start);
  }

  // ── Building ────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _c,
      builder: (context, _) => LayoutBuilder(builder: _body),
    );
  }

  Widget _body(BuildContext context, BoxConstraints constraints) {
    final luma = context.luma;
    final t = L.of(context);
    final project = _c.project;
    final overlayLanes =
        packLanes([for (final o in project.overlays) (o.start, o.end)]);
    final audioLanes =
        packLanes([for (final a in project.audio) (a.start, a.end)]);
    final overlayRows = overlayLanes.fold(0, (m, l) => math.max(m, l + 1));
    final audioRows = audioLanes.fold(0, (m, l) => math.max(m, l + 1));

    final clipTop = _rulerH + _gap + overlayRows * (_overlayH + _gap);
    final audioTop = clipTop + _clipH + _gap;
    final height = audioTop + audioRows * (_audioH + _gap) + 10;
    var end = project.duration;
    for (final a in project.audio) {
      end = math.max(end, a.end);
    }
    final width = math.max(constraints.maxWidth, _x(end) + 220);
    final dropIndex = _dropIndex;

    final stack = Stack(
      key: _bodyKey,
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) {
              _c.select(null);
              widget.onSeek(_time(d.localPosition.dx));
            },
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: _rulerH,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => widget.onSeek(_time(d.localPosition.dx)),
              onHorizontalDragUpdate: (d) =>
                  widget.onSeek(_time(_localX(d.globalPosition))),
              child: CustomPaint(
                painter: _RulerPainter(
                  pps: _pps,
                  line: luma.border,
                  text: luma.textMuted,
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: clipTop - 3,
          height: _clipH + 6,
          child: IgnorePointer(
            child: ColoredBox(color: luma.surface.withValues(alpha: 0.6)),
          ),
        ),
        for (var i = 0; i < project.overlays.length; i++)
          _overlayItem(
            project.overlays[i],
            _rulerH + _gap + overlayLanes[i] * (_overlayH + _gap),
          ),
        ..._clipItems(t, clipTop),
        for (var i = 0; i < project.audio.length; i++)
          _audioItem(
            project.audio[i],
            audioTop + audioLanes[i] * (_audioH + _gap),
          ),
        if (project.clips.isEmpty)
          Positioned(
            left: _pad,
            top: clipTop,
            height: _clipH,
            child: IgnorePointer(
              child: Center(
                child: Text(
                  t.videoMakerTimelineEmpty,
                  style: TextStyle(color: luma.textMuted, fontSize: 13),
                ),
              ),
            ),
          ),
        if (dropIndex != null)
          Positioned(
            left: _gapX(dropIndex, skip: _movingId) - 2,
            top: clipTop - 5,
            width: 4,
            height: _clipH + 10,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: luma.accent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),
        ValueListenableBuilder<double>(
          valueListenable: _c.playhead,
          builder: (context, time, child) => Positioned(
            left: _x(time) - 7,
            top: 0,
            bottom: 0,
            width: 14,
            child: child!,
          ),
          child: IgnorePointer(
            child: CustomPaint(painter: _PlayheadPainter(luma.textPrimary)),
          ),
        ),
      ],
    );

    return Listener(
      onPointerSignal: _wheel,
      child: DragTarget<LibraryItem>(
        onWillAcceptWithDetails: (_) => true,
        onMove: (d) {
          final item = d.data;
          final audio =
              item is LibraryMedia && item.file.kind == MediaKind.audio;
          final gap = audio ? null : _gapAt(_localX(d.offset));
          if (gap != _dropIndex) setState(() => _dropIndex = gap);
        },
        onLeave: (_) => setState(() => _dropIndex = null),
        onAcceptWithDetails: (d) {
          final x = _localX(d.offset);
          final gap = _gapAt(x);
          setState(() => _dropIndex = null);
          addLibraryItem(_c, t, d.data, index: gap, time: _time(x));
        },
        builder: (context, candidates, _) => ColoredBox(
          color: candidates.isEmpty
              ? luma.background
              : Color.lerp(luma.background, luma.accent, 0.06)!,
          child: SingleChildScrollView(
            child: Scrollbar(
              controller: _scroll,
              child: SingleChildScrollView(
                controller: _scroll,
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: width,
                  height: math.max(height, constraints.maxHeight),
                  child: stack,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _clipItems(L t, double top) {
    final project = _c.project;
    final out = <Widget>[];
    Widget? moving;
    var start = 0.0;
    for (var i = 0; i < project.clips.length; i++) {
      final clip = project.clips[i];
      final isMoving = clip.id == _movingId;
      final tile = Positioned(
        key: ValueKey(clip.id),
        left: _x(start) + (isMoving ? _movingBy : 0),
        top: top - (isMoving ? 4 : 0),
        width: math.max(14, clip.duration * _pps - 2),
        height: _clipH,
        child: _TimelineItem(
          label: clipName(t, clip),
          selected: clip.id == _c.selectedId,
          lifted: isMoving,
          color: context.luma.accent,
          thumb: CustomPaint(
            painter: _ThumbPainter(
              clip: clip,
              aspect: project.aspect,
              renderer: widget.renderer,
              cache: widget.cache,
            ),
          ),
          thumbWidth: _clipH * project.aspect.ratio.clamp(0.5, 1.8),
          icon: i > 0 && clip.transition != ClipTransition.none
              ? Icons.auto_awesome_motion_rounded
              : null,
          onTap: () => _c.show(clip.id),
          onMoveStart: (d) => _moveStart(clip.id, d),
          onMove: _moveUpdate,
          onMoveEnd: _moveEnd,
          onTrim: (edge, d) {
            final before = _clipBefore;
            if (before == null) return;
            final by = (d.globalPosition.dx - _dragX) / _pps;
            final key = 'trim-$_gesture';
            edge == _Edge.end
                ? _c.setClipDuration(before.id, before.duration + by,
                    mergeKey: key)
                : _c.trimClipStart(before, by, mergeKey: key);
          },
          onTrimStart: (d) {
            _gesture++;
            _clipBefore = clip;
            _dragX = d.globalPosition.dx;
            _c.select(clip.id);
          },
        ),
      );
      isMoving ? moving = tile : out.add(tile);
      start += clip.duration;
    }
    if (moving != null) out.add(moving);
    return out;
  }

  Widget _overlayItem(OverlayItem o, double top) {
    final luma = context.luma;
    return Positioned(
      key: ValueKey(o.id),
      left: _x(o.start),
      top: top,
      width: math.max(14, o.duration * _pps),
      height: _overlayH,
      child: _TimelineItem(
        label: o.isText
            ? o.text.replaceAll('\n', ' ')
            : o.path!.split(RegExp(r'[\\/]')).last,
        leading: o.isText ? Icons.title_rounded : Icons.image_outlined,
        selected: o.id == _c.selectedId,
        color: luma.warning,
        onTap: () => _c.select(o.id),
        onMoveStart: (d) {
          _gesture++;
          _overlayBefore = o;
          _dragX = d.globalPosition.dx;
          _c.select(o.id);
        },
        onMove: (d) {
          final before = _overlayBefore;
          if (before == null) return;
          final by = (d.globalPosition.dx - _dragX) / _pps;
          _c.updateOverlay(
            before.copyWith(
                start: _snapSpan(
                    before.start + by, before.duration, before.id)),
            mergeKey: 'move-$_gesture',
          );
        },
        onMoveEnd: () => _overlayBefore = null,
        onTrimStart: (d) {
          _gesture++;
          _overlayBefore = o;
          _dragX = d.globalPosition.dx;
          _c.select(o.id);
        },
        onTrim: (edge, d) {
          final before = _overlayBefore;
          if (before == null) return;
          final by = (d.globalPosition.dx - _dragX) / _pps;
          final key = 'trim-$_gesture';
          if (edge == _Edge.start) {
            final to = _c.snap(before.start + by, 8 / _pps, ignore: before.id);
            _c.trimOverlayStart(before, to - before.start, mergeKey: key);
          } else {
            final to = _c.snap(before.end + by, 8 / _pps, ignore: before.id);
            _c.updateOverlay(
              before.copyWith(
                  duration: math.max(kMinItemSeconds, to - before.start)),
              mergeKey: key,
            );
          }
        },
      ),
    );
  }

  Widget _audioItem(AudioItem a, double top) {
    final luma = context.luma;
    return Positioned(
      key: ValueKey(a.id),
      left: _x(a.start),
      top: top,
      width: math.max(14, a.duration * _pps),
      height: _audioH,
      child: _TimelineItem(
        label: a.name,
        leading: Icons.music_note_rounded,
        selected: a.id == _c.selectedId,
        color: luma.success,
        onTap: () => _c.select(a.id),
        onMoveStart: (d) {
          _gesture++;
          _audioBefore = a;
          _dragX = d.globalPosition.dx;
          _c.select(a.id);
        },
        onMove: (d) {
          final before = _audioBefore;
          if (before == null) return;
          final by = (d.globalPosition.dx - _dragX) / _pps;
          _c.updateAudio(
            before.copyWith(
                start: _snapSpan(
                    before.start + by, before.duration, before.id)),
            mergeKey: 'move-$_gesture',
          );
        },
        onMoveEnd: () => _audioBefore = null,
        onTrimStart: (d) {
          _gesture++;
          _audioBefore = a;
          _dragX = d.globalPosition.dx;
          _c.select(a.id);
        },
        onTrim: (edge, d) {
          final before = _audioBefore;
          if (before == null) return;
          final by = (d.globalPosition.dx - _dragX) / _pps;
          final key = 'trim-$_gesture';
          if (edge == _Edge.start) {
            final to = _c.snap(before.start + by, 8 / _pps, ignore: before.id);
            _c.trimAudioStart(before, to - before.start, mergeKey: key);
          } else {
            final to = _c.snap(before.end + by, 8 / _pps, ignore: before.id);
            _c.setAudioDuration(before, to - before.start, mergeKey: key);
          }
        },
      ),
    );
  }

  /// Where something [length] long starts when dropped near [start], with
  /// either of its ends catching on nearby edges.
  double _snapSpan(double start, double length, String id) {
    final reach = 8 / _pps;
    final left = _c.snap(start, reach, ignore: id);
    if (left != start) return math.max(0, left);
    return math.max(0, _c.snap(start + length, reach, ignore: id) - length);
  }
}

enum _Edge { start, end }

/// One bar on the timeline, with a grip at either end.
class _TimelineItem extends StatefulWidget {
  const _TimelineItem({
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
    required this.onMoveStart,
    required this.onMove,
    required this.onMoveEnd,
    required this.onTrimStart,
    required this.onTrim,
    this.thumb,
    this.thumbWidth = 0,
    this.leading,
    this.icon,
    this.lifted = false,
  });

  final String label;
  final bool selected;
  final bool lifted;
  final Color color;
  final Widget? thumb;
  final double thumbWidth;
  final IconData? leading;
  final IconData? icon;
  final VoidCallback onTap;
  final ValueChanged<DragStartDetails> onMoveStart;
  final ValueChanged<DragUpdateDetails> onMove;
  final VoidCallback onMoveEnd;
  final ValueChanged<DragStartDetails> onTrimStart;
  final void Function(_Edge edge, DragUpdateDetails d) onTrim;

  @override
  State<_TimelineItem> createState() => _TimelineItemState();
}

class _TimelineItemState extends State<_TimelineItem> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final w = widget;
    final thumb = w.thumb;
    final grips = _hovering || w.selected;
    return LayoutBuilder(
      builder: (context, box) {
        final roomy = box.maxWidth > w.thumbWidth + 44;
        return MouseRegion(
          onEnter: (_) => setState(() => _hovering = true),
          onExit: (_) => setState(() => _hovering = false),
          child: Semantics(
            button: true,
            selected: w.selected,
            label: w.label,
            excludeSemantics: true,
            child: Stack(
              fit: StackFit.expand,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (_) => w.onTap(),
                  onHorizontalDragStart: w.onMoveStart,
                  onHorizontalDragUpdate: w.onMove,
                  onHorizontalDragEnd: (_) => w.onMoveEnd(),
                  onHorizontalDragCancel: w.onMoveEnd,
                  child: Container(
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: Color.lerp(
                          luma.surface, w.color, _hovering ? 0.34 : 0.26),
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: w.lifted
                          ? const [
                              BoxShadow(
                                color: Color(0x66000000),
                                blurRadius: 14,
                                offset: Offset(0, 5),
                              ),
                            ]
                          : null,
                    ),
                    foregroundDecoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: w.selected
                            ? luma.textPrimary
                            : w.color.withValues(alpha: 0.55),
                        width: w.selected ? 2 : 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        if (thumb != null)
                          SizedBox(
                            width: math.min(w.thumbWidth, box.maxWidth),
                            height: double.infinity,
                            child: RepaintBoundary(child: thumb),
                          )
                        else if (w.leading != null && box.maxWidth > 30)
                          Padding(
                            padding: const EdgeInsets.only(left: 12),
                            child: Icon(w.leading, size: 14, color: w.color),
                          ),
                        if (roomy)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 2),
                              child: Text(
                                w.label,
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: luma.textPrimary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if (w.icon != null)
                  Positioned(
                    left: 4,
                    top: 4,
                    child: IgnorePointer(
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: const Color(0xB3000000),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Icon(w.icon, size: 11, color: Colors.white),
                      ),
                    ),
                  ),
                if (grips && box.maxWidth > 26) ...[
                  _grip(_Edge.start),
                  _grip(_Edge.end),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _grip(_Edge edge) {
    final left = edge == _Edge.start;
    return Align(
      alignment: left ? Alignment.centerLeft : Alignment.centerRight,
      child: MouseRegion(
        cursor: SystemMouseCursors.resizeColumn,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: widget.onTrimStart,
          onHorizontalDragUpdate: (d) => widget.onTrim(edge, d),
          child: SizedBox(
            width: 11,
            height: double.infinity,
            child: Center(
              child: Container(
                width: 4,
                height: 18,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(2),
                  boxShadow: const [
                    BoxShadow(color: Color(0x99000000), blurRadius: 3),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One still of a clip, at the start of its bar.
class _ThumbPainter extends CustomPainter {
  _ThumbPainter({
    required this.clip,
    required this.aspect,
    required this.renderer,
    required MediaCache cache,
  }) : super(repaint: clip is ModuleClip && !_hasPictures(clip) ? null : cache);

  final TrackClip clip;
  final VideoAspect aspect;
  final FrameRenderer renderer;

  static bool _hasPictures(ModuleClip clip) {
    final module = moduleById(clip.moduleId);
    return clip.values.entries.any(
      (e) => e.value.isNotEmpty && (module?.isPicture(e.key) ?? false),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = clip;
    final at = c is ModuleClip
        ? math.min(
            moduleById(c.moduleId)?.poster ?? c.duration, c.duration * 0.8)
        : 0.0;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final full = Size(size.height * aspect.ratio, size.height);
    canvas.translate((size.width - full.width) / 2, 0);
    renderer.paintClip(canvas, full, c, at);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ThumbPainter old) =>
      !identical(old.clip, clip) ||
      old.aspect != aspect ||
      old.renderer != renderer;
}

class _RulerPainter extends CustomPainter {
  _RulerPainter({required this.pps, required this.line, required this.text});

  final double pps;
  final Color line;
  final Color text;

  @override
  void paint(Canvas canvas, Size size) {
    const steps = [0.5, 1.0, 2.0, 5.0, 10.0, 30.0, 60.0];
    final step = steps.firstWhere((s) => s * pps >= 56, orElse: () => 60);
    final paint = Paint()
      ..color = line
      ..strokeWidth = 1;
    for (var i = 0; _pad + i * step * pps < size.width; i++) {
      final x = _pad + i * step * pps;
      canvas.drawLine(Offset(x, size.height - 8), Offset(x, size.height), paint);
      for (var k = 1; k < 5; k++) {
        final sx = x + k * step * pps / 5;
        canvas.drawLine(
            Offset(sx, size.height - 4), Offset(sx, size.height), paint);
      }
      final seconds = i * step;
      final m = seconds ~/ 60;
      final s = seconds - m * 60;
      final label = step < 1 && s != s.roundToDouble()
          ? '$m:${s.toStringAsFixed(1).padLeft(4, '0')}'
          : '$m:${'${s.round()}'.padLeft(2, '0')}';
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(color: text, fontSize: 10.5),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(x + 4, 3));
      tp.dispose();
    }
  }

  @override
  bool shouldRepaint(_RulerPainter old) =>
      old.pps != pps || old.line != line || old.text != text;
}

class _PlayheadPainter extends CustomPainter {
  _PlayheadPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width / 2;
    canvas.drawLine(
      Offset(x, 8),
      Offset(x, size.height),
      Paint()
        ..color = color
        ..strokeWidth = 2,
    );
    canvas.drawPath(
      Path()
        ..moveTo(x - 6, 2)
        ..lineTo(x + 6, 2)
        ..lineTo(x + 6, 10)
        ..lineTo(x, 17)
        ..lineTo(x - 6, 10)
        ..close(),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_PlayheadPainter old) => old.color != color;
}
