import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../../../theme/luma_theme.dart';
import '../../../../../converter/schematic/textures/block_atlas.dart';
import '../../../../../converter/schematic/textures/block_model_resolver.dart';
import '../data/pixel_art.dart';
import '../data/pixel_blocks_data.dart';

/// Below this many pixels a cell, the picture is drawn as one image of flat
/// colours instead of block by block.
const _blockDetail = 8.0;

/// The space the rulers take along the top and the left.
const _ruler = 22.0;

/// The drawing surface of the pixel art editor: shows [art] with its block
/// textures, zooms and pans, and reports strokes in cells.
class McPixelCanvas extends StatefulWidget {
  const McPixelCanvas({
    super.key,
    required this.art,
    required this.atlas,
    required this.changes,
    required this.focusNode,
    required this.brush,
    required this.panning,
    required this.grid,
    required this.rulers,
    required this.onStrokeStart,
    required this.onStroke,
    required this.onStrokeEnd,
    required this.onStrokeCancel,
    required this.onPick,
    required this.onKey,
    this.original,
  });

  final McPixelArt art;
  final BlockAtlas? atlas;

  /// Ticks whenever the cells of [art] change in place.
  final ValueListenable<int> changes;
  final FocusNode focusNode;

  /// The side of the square under the pointer, in cells.
  final int brush;

  /// Dragging moves the picture instead of drawing.
  final bool panning;
  final bool grid;
  final bool rulers;

  /// Drawn over the blocks, to compare with the picture they came from.
  final ui.Image? original;
  final void Function(int x, int y, {required bool fromLast}) onStrokeStart;
  final void Function(int x0, int y0, int x1, int y1) onStroke;
  final VoidCallback onStrokeEnd;

  /// A second finger came down: what was drawn was the start of a pinch.
  final VoidCallback onStrokeCancel;
  final void Function(int x, int y) onPick;
  final KeyEventResult Function(KeyEvent event) onKey;

  @override
  State<McPixelCanvas> createState() => McPixelCanvasState();
}

class McPixelCanvasState extends State<McPixelCanvas> {
  static const _minScale = 0.25;
  static const _maxScale = 64.0;

  double _scale = 0;
  Offset _origin = Offset.zero;
  Size _size = Size.zero;

  final Map<int, Offset> _pointers = {};
  (int, int)? _last;
  bool _drawing = false;
  bool _moving = false;
  (int, int)? _hover;

  ui.Image? _flat;
  bool _flatBusy = false;
  bool _flatStale = false;

  @override
  void initState() {
    super.initState();
    widget.changes.addListener(_refreshFlat);
    _refreshFlat();
  }

  @override
  void didUpdateWidget(McPixelCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(oldWidget.art, widget.art)) return;
    if (oldWidget.art.width != widget.art.width || oldWidget.art.height != widget.art.height) {
      _scale = 0;
      _flat?.dispose();
      _flat = null;
    }
    _refreshFlat();
  }

  @override
  void dispose() {
    widget.changes.removeListener(_refreshFlat);
    _flat?.dispose();
    super.dispose();
  }

  /// Redraws the zoomed-out image, one at a time and always ending on the
  /// newest state.
  Future<void> _refreshFlat() async {
    _flatStale = true;
    if (_flatBusy) return;
    _flatBusy = true;
    while (_flatStale && mounted) {
      _flatStale = false;
      final art = widget.art;
      final done = Completer<ui.Image>();
      ui.decodeImageFromPixels(
        art.toRgba(),
        art.width,
        art.height,
        ui.PixelFormat.rgba8888,
        done.complete,
      );
      final image = await done.future;
      if (!mounted || art.width != widget.art.width || art.height != widget.art.height) {
        image.dispose();
        continue;
      }
      setState(() {
        _flat?.dispose();
        _flat = image;
      });
    }
    _flatBusy = false;
  }

  /// Centres the whole picture in view.
  void fit() => setState(() => _fitTo(_size));

  void _fitTo(Size size) {
    if (size.isEmpty) return;
    final edge = widget.rulers ? _ruler : 0.0;
    final w = math.max(40.0, size.width - edge - 24);
    final h = math.max(40.0, size.height - edge - 24);
    _scale = math
        .min(w / widget.art.width, h / widget.art.height)
        .clamp(_minScale, _maxScale);
    _origin = Offset(
      edge + (size.width - edge - widget.art.width * _scale) / 2,
      edge + (size.height - edge - widget.art.height * _scale) / 2,
    );
  }

  void zoom(double factor, [Offset? around]) {
    final at = around ?? _size.center(Offset.zero);
    final next = (_scale * factor).clamp(_minScale, _maxScale);
    setState(() {
      _origin = at - (at - _origin) * (next / _scale);
      _scale = next;
    });
  }

  void pan(Offset by) => setState(() => _origin += by);

  (int, int) _cell(Offset p) {
    final at = (p - _origin) / _scale;
    return (at.dx.floor(), at.dy.floor());
  }

  void _down(PointerDownEvent e) {
    widget.focusNode.requestFocus();
    _pointers[e.pointer] = e.localPosition;
    if (_pointers.length == 2) {
      if (_drawing) widget.onStrokeCancel();
      _drawing = false;
      _moving = true;
      return;
    }
    if (_pointers.length > 2) return;
    final (x, y) = _cell(e.localPosition);
    final keys = HardwareKeyboard.instance;
    if (widget.panning ||
        e.buttons == kMiddleMouseButton ||
        e.buttons == kSecondaryMouseButton) {
      _moving = true;
    } else if (keys.isControlPressed || keys.isMetaPressed) {
      widget.onPick(x, y);
    } else {
      _drawing = true;
      _last = (x, y);
      widget.onStrokeStart(x, y, fromLast: keys.isShiftPressed);
    }
  }

  void _move(PointerMoveEvent e) {
    final before = _pointers[e.pointer];
    if (before == null) return;
    _pointers[e.pointer] = e.localPosition;
    if (_pointers.length == 2) {
      final other = _pointers.entries.firstWhere((p) => p.key != e.pointer).value;
      final was = (before - other).distance, now = (e.localPosition - other).distance;
      pan((e.localPosition - before) / 2);
      if (was > 8 && now > 8) zoom(now / was, (e.localPosition + other) / 2);
      return;
    }
    if (_moving) {
      pan(e.localPosition - before);
      return;
    }
    if (!_drawing) return;
    final (x, y) = _cell(e.localPosition);
    final last = _last;
    if (last == null || last == (x, y)) return;
    widget.onStroke(last.$1, last.$2, x, y);
    _last = (x, y);
    if (_hover != null) setState(() => _hover = (x, y));
  }

  void _up(PointerEvent e) {
    _pointers.remove(e.pointer);
    if (_drawing) widget.onStrokeEnd();
    _drawing = false;
    if (_pointers.isEmpty) _moving = false;
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return LayoutBuilder(
      builder: (context, constraints) {
        _size = constraints.biggest;
        if (_scale == 0) _fitTo(_size);
        return Focus(
          focusNode: widget.focusNode,
          autofocus: true,
          onKeyEvent: (_, event) => widget.onKey(event),
          // Takes every drag, so a page around the canvas doesn't scroll
          // while somebody draws with a finger.
          child: RawGestureDetector(
            gestures: {
              EagerGestureRecognizer:
                  GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
                    EagerGestureRecognizer.new,
                    (_) {},
                  ),
            },
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _down,
              onPointerMove: _move,
              onPointerUp: _up,
              onPointerCancel: _up,
              onPointerPanZoomUpdate: (e) => pan(e.localPanDelta),
              onPointerSignal: (e) {
                if (e is! PointerScrollEvent) return;
                GestureBinding.instance.pointerSignalResolver.register(
                  e,
                  (_) => zoom(
                    e.scrollDelta.dy < 0 ? 1.18 : 1 / 1.18,
                    e.localPosition,
                  ),
                );
              },
              child: MouseRegion(
                cursor: widget.panning
                    ? SystemMouseCursors.grab
                    : SystemMouseCursors.precise,
                onHover: (e) {
                  final cell = _cell(e.localPosition);
                  if (cell != _hover) setState(() => _hover = cell);
                },
                onExit: (_) => setState(() => _hover = null),
                child: ClipRect(
                  child: CustomPaint(
                    size: Size.infinite,
                    painter: _CanvasPainter(
                      art: widget.art,
                      atlas: widget.atlas,
                      changes: widget.changes,
                      flat: _flat,
                      original: widget.original,
                      scale: _scale,
                      origin: _origin,
                      hover: widget.panning ? null : _hover,
                      brush: widget.brush,
                      grid: widget.grid,
                      rulers: widget.rulers,
                      paper: luma.surface,
                      checker: luma.surfaceHover,
                      border: luma.border,
                      accent: luma.accent,
                      label: DefaultTextStyle.of(context).style.copyWith(
                        color: luma.textMuted,
                        fontSize: 10,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _CanvasPainter extends CustomPainter {
  _CanvasPainter({
    required this.art,
    required this.atlas,
    required Listenable changes,
    required this.flat,
    required this.original,
    required this.scale,
    required this.origin,
    required this.hover,
    required this.brush,
    required this.grid,
    required this.rulers,
    required this.paper,
    required this.checker,
    required this.border,
    required this.accent,
    required this.label,
  }) : super(repaint: changes);

  final McPixelArt art;
  final BlockAtlas? atlas;
  final ui.Image? flat;
  final ui.Image? original;
  final double scale;
  final Offset origin;
  final (int, int)? hover;
  final int brush;
  final bool grid;
  final bool rulers;
  final Color paper;
  final Color checker;
  final Color border;
  final Color accent;
  final TextStyle label;

  @override
  void paint(Canvas canvas, Size size) {
    final board = origin & Size(art.width * scale, art.height * scale);
    canvas.drawRect(board, Paint()..color = paper);
    final x0 = math.max(0, (-origin.dx / scale).floor());
    final y0 = math.max(0, (-origin.dy / scale).floor());
    final x1 = math.min(art.width, ((size.width - origin.dx) / scale).ceil());
    final y1 = math.min(art.height, ((size.height - origin.dy) / scale).ceil());

    if (x1 > x0 && y1 > y0) {
      if (scale >= 4) _checker(canvas, x0, y0, x1, y1);
      final overlay = original;
      final small = flat;
      if (overlay != null) {
        _stretch(canvas, overlay, board, FilterQuality.medium);
      } else if (scale < _blockDetail && small != null) {
        _stretch(canvas, small, board, FilterQuality.none);
      } else {
        _blocks(canvas, x0, y0, x1, y1);
      }
      if (grid && scale >= 5) _grid(canvas, x0, y0, x1, y1);
    }
    canvas.drawRect(
      board,
      Paint()
        ..color = border
        ..style = PaintingStyle.stroke,
    );
    _cursor(canvas, board);
    if (rulers) _rulers(canvas, size);
  }

  void _stretch(Canvas canvas, ui.Image image, Rect to, FilterQuality quality) =>
      canvas.drawImageRect(
        image,
        Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
        to,
        Paint()..filterQuality = quality,
      );

  void _cursor(Canvas canvas, Rect board) {
    final at = hover;
    if (at == null) return;
    final left = at.$1 - (brush - 1) ~/ 2, top = at.$2 - (brush - 1) ~/ 2;
    final rect = origin + Offset(left * scale, top * scale) & Size.square(brush * scale);
    if (!rect.overlaps(board)) return;
    for (final (color, width) in const [(Colors.black54, 3.0), (Colors.white, 1.4)]) {
      canvas.drawRect(
        rect.inflate(1),
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = width,
      );
    }
  }

  void _checker(Canvas canvas, int x0, int y0, int x1, int y1) {
    final paint = Paint()..color = checker;
    for (var y = y0; y < y1; y++) {
      for (var x = x0 + ((x0 + y).isEven ? 0 : 1); x < x1; x += 2) {
        if (art.cells[y * art.width + x] >= 0) continue;
        canvas.drawRect(
          origin + Offset(x * scale, y * scale) & Size.square(scale),
          paint,
        );
      }
    }
  }

  void _blocks(Canvas canvas, int x0, int y0, int x1, int y1) {
    final atlas = this.atlas;
    final uvs = <int, Rect?>{};
    Rect? uvOf(int block) => uvs.putIfAbsent(block, () {
      final uv = atlas?.texturesFor(kMcPixelBlocks[block].state).rects[CubeFace.south.index];
      return uv == null ? null : Rect.fromLTRB(uv.left, uv.top, uv.right, uv.bottom);
    });

    final transforms = <double>[];
    final rects = <double>[];
    final plain = Paint()..isAntiAlias = false;
    for (var y = y0; y < y1; y++) {
      for (var x = x0; x < x1; x++) {
        final block = art.cells[y * art.width + x];
        if (block < 0) continue;
        final left = origin.dx + x * scale, top = origin.dy + y * scale;
        final uv = uvOf(block);
        if (uv == null) {
          plain.color = Color(0xFF000000 | kMcPixelBlocks[block].rgb);
          canvas.drawRect(Rect.fromLTWH(left, top, scale, scale), plain);
          continue;
        }
        transforms.addAll([scale / uv.width, 0, left, top]);
        rects.addAll([uv.left, uv.top, uv.right, uv.bottom]);
      }
    }
    if (atlas == null || rects.isEmpty) return;
    canvas.drawRawAtlas(
      atlas.image,
      Float32List.fromList(transforms),
      Float32List.fromList(rects),
      null,
      null,
      null,
      Paint()
        ..filterQuality = FilterQuality.none
        ..isAntiAlias = false,
    );
  }

  void _grid(Canvas canvas, int x0, int y0, int x1, int y1) {
    final thin = Paint()
      ..color = Colors.black.withValues(alpha: 0.22)
      ..strokeWidth = 1;
    // Every sixteenth line is a chunk's width, easy to count in game.
    final heavy = Paint()
      ..color = accent.withValues(alpha: 0.75)
      ..strokeWidth = 1.4;
    for (var x = x0; x <= x1; x++) {
      final px = origin.dx + x * scale;
      canvas.drawLine(
        Offset(px, origin.dy + y0 * scale),
        Offset(px, origin.dy + y1 * scale),
        x % 16 == 0 ? heavy : thin,
      );
    }
    for (var y = y0; y <= y1; y++) {
      final py = origin.dy + y * scale;
      canvas.drawLine(
        Offset(origin.dx + x0 * scale, py),
        Offset(origin.dx + x1 * scale, py),
        y % 16 == 0 ? heavy : thin,
      );
    }
  }

  void _rulers(Canvas canvas, Size size) {
    final back = Paint()..color = paper;
    final line = Paint()..color = border;
    var step = 1;
    while (step * scale < 30) {
      step *= 2;
    }

    void number(int value, Offset at) {
      final text = TextPainter(
        text: TextSpan(text: '$value', style: label),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, at);
      text.dispose();
    }

    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, _ruler), back);
    canvas.drawRect(Rect.fromLTWH(0, 0, _ruler, size.height), back);
    for (var x = 0; x <= art.width; x += step) {
      final px = origin.dx + x * scale;
      if (px < _ruler || px > size.width) continue;
      canvas.drawLine(Offset(px, _ruler - 6), Offset(px, _ruler), line);
      number(x, Offset(px + 3, 3));
    }
    for (var y = 0; y <= art.height; y += step) {
      final py = origin.dy + y * scale;
      if (py < _ruler || py > size.height) continue;
      canvas.drawLine(Offset(_ruler - 6, py), Offset(_ruler, py), line);
      number(y, Offset(2, py + 2));
    }
    canvas.drawRect(Rect.fromLTWH(0, 0, _ruler, _ruler), back);
    canvas.drawLine(const Offset(0, _ruler), Offset(size.width, _ruler), line);
    canvas.drawLine(const Offset(_ruler, 0), Offset(_ruler, size.height), line);
  }

  @override
  bool shouldRepaint(_CanvasPainter old) => true;
}
