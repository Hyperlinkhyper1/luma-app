import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../theme/luma_theme.dart';
import '../model/video_editor_controller.dart';
import '../model/video_project.dart';
import '../render/frame_renderer.dart';

/// The video at the playhead. Clicking a text or picture in a module opens
/// its field; overlays can be dragged and resized in place.
class PreviewStage extends StatefulWidget {
  const PreviewStage({
    super.key,
    required this.controller,
    required this.renderer,
    required this.repaint,
  });

  final VideoEditorController controller;
  final FrameRenderer renderer;

  /// Fires whenever the picture changes: the playhead, the project or a file
  /// that finished loading.
  final Listenable repaint;

  @override
  State<PreviewStage> createState() => _PreviewStageState();
}

class _PreviewStageState extends State<PreviewStage> {
  final Map<String, Rect> _hotspots = {};
  OverlayItem? _dragged;
  bool _resizing = false;
  Offset _grab = Offset.zero;
  int _gesture = 0;

  VideoEditorController get _c => widget.controller;

  OverlayItem? get _selectedOverlay {
    final o = _c.overlayById(_c.selectedId);
    return o != null && _onScreen(o) ? o : null;
  }

  bool _onScreen(OverlayItem o) {
    final t = _c.playhead.value;
    return t >= o.start - 1e-6 && t <= o.end + 1e-6;
  }

  /// [p] as seen by [o] before it was turned.
  Offset _into(OverlayItem o, Offset p, Size size) {
    final c = Offset(o.x * size.width, o.y * size.height);
    final a = -o.rotation * math.pi / 180;
    final d = p - c;
    return c +
        Offset(d.dx * math.cos(a) - d.dy * math.sin(a),
            d.dx * math.sin(a) + d.dy * math.cos(a));
  }

  OverlayItem? _overlayAt(Offset p, Size size) {
    for (final o in _c.project.overlays.reversed) {
      if (!_onScreen(o)) continue;
      final r = widget.renderer.overlayBounds(o, size).inflate(6);
      if (r.contains(_into(o, p, size))) return o;
    }
    return null;
  }

  void _tap(Offset p, Size size) {
    final overlay = _overlayAt(p, size);
    if (overlay != null) {
      _c.select(overlay.id);
      return;
    }
    final at = _c.project.positionAt(_c.playhead.value);
    if (at == null) {
      _c.select(null);
      return;
    }
    final clip = _c.project.clips[at.index];
    _c.select(clip.id);
    if (clip is! ModuleClip) return;
    String? field;
    var smallest = double.infinity;
    _hotspots.forEach((id, r) {
      final area = r.width * r.height;
      if (r.contains(p) && area < smallest) {
        smallest = area;
        field = id;
      }
    });
    if (field != null) _c.focusField(field!);
  }

  void _panStart(Offset p, Size size) {
    _gesture++;
    _dragged = null;
    final selected = _selectedOverlay;
    if (selected != null) {
      final r = widget.renderer.overlayBounds(selected, size).inflate(8);
      if ((_into(selected, p, size) - r.bottomRight).distance < 20) {
        _dragged = selected;
        _resizing = true;
        _grab = p;
        return;
      }
    }
    final hit = _overlayAt(p, size);
    if (hit == null) return;
    _c.select(hit.id);
    _dragged = hit;
    _resizing = false;
    _grab = p;
  }

  void _panUpdate(Offset p, Size size) {
    final o = _dragged;
    if (o == null) return;
    final key = 'stage-$_gesture';
    if (_resizing) {
      final c = Offset(o.x * size.width, o.y * size.height);
      final before = math.max(8.0, (_grab - c).distance);
      final k = (p - c).distance / before;
      final next = (o.size * k).clamp(0.02, 2.5).toDouble();
      _c.updateOverlay(o.copyWith(size: next), mergeKey: key);
      return;
    }
    final d = p - _grab;
    double settle(double v) => (v - 0.5).abs() < 0.015 ? 0.5 : v;
    _c.updateOverlay(
      o.copyWith(
        x: settle((o.x + d.dx / size.width).clamp(0.0, 1.0)),
        y: settle((o.y + d.dy / size.height).clamp(0.0, 1.0)),
      ),
      mergeKey: key,
    );
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return ListenableBuilder(
      listenable: _c,
      builder: (context, _) {
        final project = _c.project;
        return Center(
          child: AspectRatio(
            aspectRatio: project.aspect.ratio,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final size = constraints.biggest;
                return DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    border: Border.all(color: luma.border),
                  ),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (d) => _tap(d.localPosition, size),
                    onPanStart: (d) => _panStart(d.localPosition, size),
                    onPanUpdate: (d) => _panUpdate(d.localPosition, size),
                    onPanEnd: (_) => _dragged = null,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        RepaintBoundary(
                          child: CustomPaint(
                            painter: _StagePainter(
                              controller: _c,
                              renderer: widget.renderer,
                              hotspots: _hotspots,
                              repaint: widget.repaint,
                            ),
                          ),
                        ),
                        IgnorePointer(
                          child: CustomPaint(
                            painter: _SelectionPainter(
                              overlay: () => _selectedOverlay,
                              renderer: widget.renderer,
                              color: luma.accent,
                              repaint: widget.repaint,
                            ),
                          ),
                        ),
                        if (project.isEmpty) const _EmptyHint(),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint();

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Text(
            L.of(context).videoMakerEmptyHint,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFFB9B4C6), fontSize: 13.5),
          ),
        ),
      );
}

class _StagePainter extends CustomPainter {
  _StagePainter({
    required this.controller,
    required this.renderer,
    required this.hotspots,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final VideoEditorController controller;
  final FrameRenderer renderer;
  final Map<String, Rect> hotspots;

  @override
  void paint(Canvas canvas, Size size) {
    hotspots.clear();
    renderer.paint(
      canvas,
      size,
      controller.project,
      controller.playhead.value,
      hotspots: hotspots,
    );
  }

  @override
  bool shouldRepaint(_StagePainter old) => true;
}

class _SelectionPainter extends CustomPainter {
  _SelectionPainter({
    required this.overlay,
    required this.renderer,
    required this.color,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final OverlayItem? Function() overlay;
  final FrameRenderer renderer;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final o = overlay();
    if (o == null) return;
    final c = Offset(o.x * size.width, o.y * size.height);
    canvas.translate(c.dx, c.dy);
    canvas.rotate(o.rotation * math.pi / 180);
    canvas.translate(-c.dx, -c.dy);
    final r = renderer.overlayBounds(o, size).inflate(8);
    canvas.drawRect(
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = color,
    );
    canvas.drawCircle(r.bottomRight, 8, Paint()..color = color);
    canvas.drawCircle(
      r.bottomRight,
      8,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFFFFFFFF),
    );
  }

  @override
  bool shouldRepaint(_SelectionPainter old) => true;
}
