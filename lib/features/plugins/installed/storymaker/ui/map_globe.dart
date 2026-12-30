import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/material.dart';

/// Something with a name on the globe. [at] runs from 0 to 1 over the map.
class GlobePin {
  const GlobePin(this.id, this.name, this.at, this.color, {this.dot = true});

  final int id;
  final String name;
  final Offset at;
  final Color color;

  /// Areas only show their name.
  final bool dot;
}

/// Where a globe is turned to and how close it is.
class GlobeView {
  const GlobeView({this.east = 0, this.north = .35, this.zoom = 1});

  final double east;
  final double north;
  final double zoom;

  /// The point from 0 to 1 over the map, on a ball with a radius of 1. The
  /// last number is how much it faces the viewer.
  (double, double, double) project(Offset at) {
    final lon = (at.dx - .5) * 2 * math.pi - east;
    final lat = (.5 - at.dy) * math.pi;
    final x = math.cos(lat) * math.sin(lon);
    final y =
        math.sin(lat) * math.cos(north) -
        math.cos(lat) * math.sin(north) * math.cos(lon);
    final z =
        math.sin(lat) * math.sin(north) +
        math.cos(lat) * math.cos(north) * math.cos(lon);
    return (x, -y, z);
  }
}

/// A flat map wrapped around a ball that can be turned.
class MapGlobe extends StatefulWidget {
  const MapGlobe({
    super.key,
    required this.surface,
    required this.pins,
    required this.onOpen,
  });

  /// Draws the map. A new one means the map has changed.
  final ui.Picture? surface;
  final List<GlobePin> pins;
  final ValueChanged<int> onOpen;

  static const surfaceSize = Size(2048, 1280);

  @override
  State<MapGlobe> createState() => _MapGlobeState();
}

class _MapGlobeState extends State<MapGlobe> {
  GlobeView _view = const GlobeView();
  double _zoomFrom = 1;
  ui.Image? _image;
  ui.Picture? _shown;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_wrap());
  }

  @override
  void didUpdateWidget(MapGlobe oldWidget) {
    super.didUpdateWidget(oldWidget);
    unawaited(_wrap());
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  Future<void> _wrap() async {
    if (_busy) return;
    _busy = true;
    while (mounted && widget.surface != null && widget.surface != _shown) {
      final surface = _shown = widget.surface!;
      final image = await surface.toImage(
        MapGlobe.surfaceSize.width.round(),
        MapGlobe.surfaceSize.height.round(),
      );
      if (!mounted) {
        image.dispose();
        return;
      }
      setState(() {
        _image?.dispose();
        _image = image;
      });
    }
    _busy = false;
  }

  void _zoom(double to) => setState(
    () => _view = GlobeView(
      east: _view.east,
      north: _view.north,
      zoom: to.clamp(.6, 6.0),
    ),
  );

  void _tap(Offset at, Size size) {
    final radius = _GlobePainter.radiusOf(size, _view);
    int? hit;
    var least = 22.0;
    for (final pin in widget.pins) {
      final (x, y, z) = _view.project(pin.at);
      if (z <= .05) continue;
      final away = (size.center(Offset(x, y) * radius) - at).distance;
      if (away < least) {
        least = away;
        hit = pin.id;
      }
    }
    if (hit != null) widget.onOpen(hit);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final size = box.biggest;
      return Listener(
        onPointerSignal: (event) {
          if (event is PointerScrollEvent) {
            _zoom(_view.zoom * math.exp(-event.scrollDelta.dy / 500));
          }
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) => _tap(d.localPosition, size),
          onScaleStart: (_) => _zoomFrom = _view.zoom,
          onScaleUpdate: (d) {
            final radius = _GlobePainter.radiusOf(size, _view);
            setState(
              () => _view = GlobeView(
                east: _view.east - d.focalPointDelta.dx / radius,
                north: (_view.north + d.focalPointDelta.dy / radius).clamp(
                  -math.pi / 2,
                  math.pi / 2,
                ),
                zoom: (_zoomFrom * d.scale).clamp(.6, 6.0),
              ),
            );
          },
          child: MouseRegion(
            cursor: SystemMouseCursors.grab,
            child: ClipRect(
              child: CustomPaint(
                size: Size.infinite,
                painter: _GlobePainter(_image, _view, widget.pins),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _GlobePainter extends CustomPainter {
  const _GlobePainter(this.image, this.view, this.pins);

  final ui.Image? image;
  final GlobeView view;
  final List<GlobePin> pins;

  static const _across = 120, _down = 60;

  static double radiusOf(Size size, GlobeView view) =>
      math.max(size.shortestSide * .43 * view.zoom, 1);

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.center(Offset.zero);
    final radius = radiusOf(size, view);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.radial(middle, size.longestSide * .7, const [
          Color(0xFF16233A),
          Color(0xFF070B14),
        ]),
    );
    final ball = Rect.fromCircle(center: middle, radius: radius);
    canvas.drawCircle(
      middle,
      radius * 1.015,
      Paint()
        ..color = const Color(0x665FA8E0)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius * .035),
    );
    final image = this.image;
    if (image == null) return;
    canvas
      ..save()
      ..clipPath(Path()..addOval(ball))
      ..drawCircle(middle, radius, Paint()..color = const Color(0xFF14293F));
    _surface(canvas, middle, radius, image);
    // The side away from the light, and the edge where it falls away.
    canvas
      ..drawCircle(
        middle,
        radius,
        Paint()
          ..shader = ui.Gradient.radial(
            middle + Offset(-radius * .35, -radius * .4),
            radius * 1.6,
            const [Color(0x14FFFFFF), Color(0x00000000), Color(0x99030812)],
            const [0, .45, 1],
          ),
      )
      ..restore();
    _names(canvas, middle, radius);
  }

  void _surface(Canvas canvas, Offset middle, double radius, ui.Image image) {
    const row = _across + 1;
    final spots = Float32List(row * (_down + 1) * 2);
    final sources = Float32List(row * (_down + 1) * 2);
    final facing = Float32List(row * (_down + 1));
    for (var y = 0; y <= _down; y++) {
      for (var x = 0; x <= _across; x++) {
        final i = y * row + x;
        var (px, py, z) = view.project(Offset(x / _across, y / _down));
        facing[i] = z;
        if (z < 0) {
          // Just over the edge: on the edge, so nothing folds back.
          final far = math.sqrt(px * px + py * py);
          if (far > 0) {
            px /= far;
            py /= far;
          }
        }
        spots[i * 2] = middle.dx + px * radius;
        spots[i * 2 + 1] = middle.dy + py * radius;
        sources[i * 2] = x / _across * image.width;
        sources[i * 2 + 1] = y / _down * image.height;
      }
    }
    final corners = <int>[];
    for (var y = 0; y < _down; y++) {
      for (var x = 0; x < _across; x++) {
        final a = y * row + x, b = a + 1, c = a + row, d = c + 1;
        if (facing[a] < 0 && facing[b] < 0 && facing[c] < 0 && facing[d] < 0) {
          continue;
        }
        corners.addAll([a, b, c, b, d, c]);
      }
    }
    final ball = ui.Vertices.raw(
      VertexMode.triangles,
      spots,
      textureCoordinates: sources,
      indices: Uint16List.fromList(corners),
    );
    canvas.drawVertices(
      ball,
      BlendMode.srcOver,
      Paint()
        ..shader = ImageShader(
          image,
          TileMode.clamp,
          TileMode.clamp,
          Matrix4.identity().storage,
          filterQuality: FilterQuality.medium,
        ),
    );
    ball.dispose();
  }

  void _names(Canvas canvas, Offset middle, double radius) {
    for (final pin in pins) {
      final (x, y, z) = view.project(pin.at);
      if (z <= .05) continue;
      final at = middle + Offset(x, y) * radius;
      final seen = (z * 4).clamp(0.0, 1.0);
      if (pin.dot) {
        canvas
          ..drawCircle(
            at,
            6,
            Paint()..color = Colors.white.withValues(alpha: seen),
          )
          ..drawCircle(
            at,
            4.4,
            Paint()..color = pin.color.withValues(alpha: seen),
          );
      }
      if (pin.name.isEmpty) continue;
      final text = TextPainter(
        text: TextSpan(
          text: pin.name,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: Colors.white.withValues(alpha: seen),
            shadows: [
              Shadow(
                color: Colors.black.withValues(alpha: seen),
                blurRadius: 4,
              ),
            ],
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: 180);
      text
        ..paint(canvas, at + Offset(-text.width / 2, pin.dot ? 8 : -8))
        ..dispose();
    }
  }

  @override
  bool shouldRepaint(_GlobePainter old) =>
      old.image != image || old.view != view || old.pins != pins;
}
