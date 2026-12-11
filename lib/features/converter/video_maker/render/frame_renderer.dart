import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../model/video_project.dart';
import '../modules/video_module.dart';
import 'scene_kit.dart';

/// Hands the renderer the pictures it draws.
abstract class FrameSource {
  /// The picture at [path], or null while it is loading or missing.
  ui.Image? picture(String path);

  /// What [clip] shows [seconds] into its file.
  ui.Image? videoFrame(VideoClip clip, double seconds);
}

/// For drawing things that have no pictures in them.
class NoPictures implements FrameSource {
  const NoPictures();

  @override
  ui.Image? picture(String path) => null;

  @override
  ui.Image? videoFrame(VideoClip clip, double seconds) => null;
}

/// How long a transition takes, at most.
const double kTransitionSeconds = 0.6;

/// Draws any moment of a project. The preview, the timeline's thumbnails and
/// the export all come through here, so what you see is what you get.
class FrameRenderer {
  const FrameRenderer({required this.source, this.locale = 'en'});

  final FrameSource source;
  final String locale;

  /// Draws the project at [time], filling [size]. [hotspots] is filled with
  /// where the current module's fields are.
  void paint(
    Canvas canvas,
    Size size,
    VideoProject project,
    double time, {
    Map<String, Rect>? hotspots,
  }) {
    final frame = Offset.zero & size;
    canvas.save();
    canvas.clipRect(frame);
    canvas.drawRect(frame, Paint()..color = const Color(0xFF000000));
    final at = project.positionAt(time);
    if (at != null) _paintTrack(canvas, size, project, at, hotspots);
    for (final o in project.overlays) {
      final last = o.end >= project.duration - 1e-6;
      if (time >= o.start && (time < o.end || (last && time <= o.end))) {
        paintOverlay(canvas, size, o, time - o.start);
      }
    }
    canvas.restore();
  }

  void _paintTrack(
    Canvas canvas,
    Size size,
    VideoProject project,
    TrackPosition at,
    Map<String, Rect>? hotspots,
  ) {
    final clip = project.clips[at.index];
    final length = transitionSeconds(project, at.index);
    if (length == 0 || at.local >= length) {
      paintClip(canvas, size, clip, at.local, hotspots: hotspots);
      return;
    }
    final before = project.clips[at.index - 1];
    _transition(
      canvas,
      size,
      clip.transition,
      at.local / length,
      () => paintClip(canvas, size, before, before.duration + at.local),
      () => paintClip(canvas, size, clip, at.local, hotspots: hotspots),
    );
  }

  /// How long clip [index] takes to come in. Zero for the first one, which
  /// has nothing to come in over.
  static double transitionSeconds(VideoProject project, int index) {
    if (index == 0 ||
        project.clips[index].transition == ClipTransition.none) {
      return 0;
    }
    return math.min(kTransitionSeconds, project.clips[index].duration / 2);
  }

  void _transition(
    Canvas canvas,
    Size size,
    ClipTransition kind,
    double p,
    void Function() before,
    void Function() after,
  ) {
    final frame = Offset.zero & size;
    final e = p * p * (3 - 2 * p);
    void shifted(Offset by, void Function() draw) {
      canvas.save();
      canvas.translate(by.dx, by.dy);
      canvas.clipRect(frame);
      draw();
      canvas.restore();
    }

    void faded(double alpha, void Function() draw) {
      canvas.saveLayer(
          frame, Paint()..color = Color.fromRGBO(0, 0, 0, alpha.clamp(0, 1)));
      draw();
      canvas.restore();
    }

    void zoomed(double k, void Function() draw) {
      canvas.save();
      canvas.translate(size.width / 2, size.height / 2);
      canvas.scale(k);
      canvas.translate(-size.width / 2, -size.height / 2);
      draw();
      canvas.restore();
    }

    switch (kind) {
      case ClipTransition.none:
        after();
      case ClipTransition.fade:
        before();
        faded(e, after);
      case ClipTransition.push:
        shifted(Offset(-size.width * e, 0), before);
        shifted(Offset(size.width * (1 - e), 0), after);
      case ClipTransition.rise:
        shifted(Offset(0, -size.height * e), before);
        shifted(Offset(0, size.height * (1 - e)), after);
      case ClipTransition.zoom:
        zoomed(1 + e * 0.6, before);
        faded(e, () => zoomed(1.35 - 0.35 * e, after));
      case ClipTransition.circle:
        before();
        canvas.save();
        canvas.clipPath(Path()
          ..addOval(Rect.fromCircle(
            center: frame.center,
            radius: size.bottomRight(Offset.zero).distance / 2 * e,
          )));
        after();
        canvas.restore();
      case ClipTransition.stripes:
        before();
        const bars = 6;
        final path = Path();
        final w = size.width / bars;
        for (var i = 0; i < bars; i++) {
          final q = ((p * 1.6) - i * 0.6 / (bars - 1)).clamp(0.0, 1.0);
          final h = size.height * q * q * (3 - 2 * q);
          path.addRect(Rect.fromLTWH(
              i * w - 0.5, i.isEven ? 0 : size.height - h, w + 1, h));
        }
        canvas.save();
        canvas.clipPath(path);
        after();
        canvas.restore();
    }
  }

  /// Draws [clip] on its own, [local] seconds in.
  void paintClip(
    Canvas canvas,
    Size size,
    TrackClip clip,
    double local, {
    Map<String, Rect>? hotspots,
  }) {
    final frame = Offset.zero & size;
    switch (clip) {
      case ModuleClip():
        paintModule(
          canvas,
          size,
          moduleById(clip.moduleId),
          paletteId: clip.paletteId,
          values: clip.values,
          t: clip.offset + local,
          duration: clip.offset + clip.duration,
          hotspots: hotspots,
        );
      case ImageClip():
        canvas.drawRect(frame, Paint()..color = const Color(0xFF000000));
        final image = source.picture(clip.path);
        if (image == null) {
          _missing(canvas, frame);
          return;
        }
        _paintStill(canvas, frame, image, clip,
            (local / clip.duration).clamp(0.0, 1.15));
      case VideoClip():
        canvas.drawRect(frame, Paint()..color = const Color(0xFF000000));
        final at = clip.trimStart + math.min(local, clip.duration);
        final image = source.videoFrame(clip, at);
        if (image == null) {
          _missing(canvas, frame);
        } else if (clip.fill) {
          drawCover(canvas, image, frame);
        } else {
          drawContain(canvas, image, frame);
        }
    }
  }

  /// Draws a module straight from its parts, which is how the library shows
  /// one that is not in the video yet.
  void paintModule(
    Canvas canvas,
    Size size,
    VideoModule? module, {
    required String paletteId,
    required Map<String, String> values,
    required double t,
    required double duration,
    Map<String, Rect>? hotspots,
  }) {
    if (module == null) {
      _missing(canvas, Offset.zero & size);
      return;
    }
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    module.paint(Scene(
      canvas: canvas,
      size: size,
      t: t,
      duration: duration,
      palette: paletteById(paletteId),
      values: values,
      picture: source.picture,
      locale: locale,
      hotspots: hotspots,
    ));
    canvas.restore();
  }

  void _paintStill(
    Canvas canvas,
    Rect frame,
    ui.Image image,
    ImageClip clip,
    double p,
  ) {
    var zoom = 1.0;
    var shift = Offset.zero;
    switch (clip.motion) {
      case ImageMotion.none:
        break;
      case ImageMotion.zoomIn:
        zoom = 1 + 0.12 * p;
      case ImageMotion.zoomOut:
        zoom = 1.12 - 0.12 * p;
      case ImageMotion.panLeft:
        zoom = 1.14;
        shift = Offset(frame.width * 0.06 * (1 - 2 * p), 0);
      case ImageMotion.panRight:
        zoom = 1.14;
        shift = Offset(-frame.width * 0.06 * (1 - 2 * p), 0);
    }
    canvas.save();
    canvas.clipRect(frame);
    canvas.translate(frame.center.dx + shift.dx, frame.center.dy + shift.dy);
    canvas.scale(zoom);
    canvas.translate(-frame.center.dx, -frame.center.dy);
    clip.fill
        ? drawCover(canvas, image, frame)
        : drawContain(canvas, image, frame);
    canvas.restore();
  }

  /// Stands in for a file that is still loading or has gone missing.
  void _missing(Canvas canvas, Rect frame) {
    canvas.drawRect(frame, Paint()..color = const Color(0xFF17141F));
    final r = frame.shortestSide * 0.1;
    final box = Rect.fromCenter(
        center: frame.center, width: r * 2.2, height: r * 1.6);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.5, r * 0.09)
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xFF6F6981);
    canvas.drawRRect(
        RRect.fromRectAndRadius(box, Radius.circular(r * 0.2)), line);
    canvas.drawCircle(
        box.topLeft + Offset(r * 0.6, r * 0.5), r * 0.16, line);
    canvas.drawPath(
      Path()
        ..moveTo(box.left + r * 0.2, box.bottom - r * 0.2)
        ..lineTo(box.left + r * 0.95, box.center.dy)
        ..lineTo(box.left + r * 1.35, box.bottom - r * 0.45)
        ..lineTo(box.left + r * 1.6, box.bottom - r * 0.7)
        ..lineTo(box.right - r * 0.2, box.bottom - r * 0.2),
      line,
    );
  }

  // ── Overlays ──────────────────────────────────────────────────────────

  /// The box [o] fills before it is turned, in frame pixels.
  Rect overlayBounds(OverlayItem o, Size size) {
    final c = Offset(o.x * size.width, o.y * size.height);
    final short = size.shortestSide;
    if (o.isText) {
      final tp = _overlayText(o, size);
      final pad = _overlayPad(o, short);
      return Rect.fromCenter(
        center: c,
        width: tp.width + pad.horizontal,
        height: tp.height + pad.vertical,
      );
    }
    final image = source.picture(o.path!);
    final width = short * o.size;
    final ratio = image == null ? 1.0 : image.width / image.height;
    return Rect.fromCenter(center: c, width: width, height: width / ratio);
  }

  EdgeInsets _overlayPad(OverlayItem o, double short) {
    final em = o.size * short;
    return o.look == TextLook.box
        ? EdgeInsets.symmetric(horizontal: em * 0.42, vertical: em * 0.22)
        : EdgeInsets.symmetric(horizontal: em * 0.06, vertical: em * 0.04);
  }

  TextPainter _overlayText(OverlayItem o, Size size) => sceneText(
        o.text.isEmpty ? ' ' : o.text,
        SceneFont.byId(o.font),
        o.size * size.shortestSide,
        o.look == TextLook.box ? onColor(Color(o.color)) : Color(o.color),
        maxWidth: size.width * 0.92,
        lines: 12,
        align: TextAlign.center,
      );

  /// Draws [o] over whatever is there, [local] seconds after it appeared.
  void paintOverlay(Canvas canvas, Size size, OverlayItem o, double local) {
    final c = Offset(o.x * size.width, o.y * size.height);
    final bounds = overlayBounds(o, size);
    const inSeconds = 0.45;
    const outSeconds = 0.25;
    final into = (local / inSeconds).clamp(0.0, 1.0);
    final away = ((o.duration - local) / outSeconds).clamp(0.0, 1.0);
    final settle = 1 - math.pow(1 - into, 4).toDouble();

    var alpha = 1.0;
    var scale = 1.0;
    var shift = Offset.zero;
    var letters = 1.0;
    switch (o.animation) {
      case OverlayAnimation.none:
        break;
      case OverlayAnimation.fade:
        alpha = into * away;
      case OverlayAnimation.pop:
        scale = into >= 1
            ? 1
            : 1 - math.exp(-6 * into) * math.cos(8.5 * into);
        alpha = math.min(1.0, into * 4) * away;
      case OverlayAnimation.slide:
        shift = Offset(0, size.height * 0.12 * (1 - settle));
        alpha = into * away;
      case OverlayAnimation.typewriter:
        final span =
            math.min(o.duration * 0.6, math.max(0.4, o.text.length * 0.05));
        letters = (local / span).clamp(0.0, 1.0);
        alpha = away;
    }
    if (alpha <= 0 || scale <= 0) return;

    canvas.save();
    canvas.translate(c.dx + shift.dx, c.dy + shift.dy);
    canvas.rotate(o.rotation * math.pi / 180);
    canvas.scale(scale);
    canvas.translate(-c.dx, -c.dy);
    if (alpha < 1) {
      canvas.saveLayer(
        bounds.inflate(size.shortestSide * 0.05),
        Paint()..color = Color.fromRGBO(0, 0, 0, alpha),
      );
    }
    if (o.isText) {
      _paintOverlayText(canvas, size, o, bounds, letters);
    } else {
      final image = source.picture(o.path!);
      if (image == null) {
        _missing(canvas, bounds);
      } else {
        drawContain(canvas, image, bounds);
      }
    }
    if (alpha < 1) canvas.restore();
    canvas.restore();
  }

  void _paintOverlayText(
    Canvas canvas,
    Size size,
    OverlayItem o,
    Rect bounds,
    double letters,
  ) {
    final short = size.shortestSide;
    final em = o.size * short;
    final pad = _overlayPad(o, short);
    final at = bounds.topLeft + Offset(pad.left, pad.top);
    if (o.look == TextLook.box) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(bounds, Radius.circular(em * 0.28)),
        Paint()..color = Color(o.color),
      );
    }
    final full = _overlayText(o, size);
    if (letters < 1) {
      final units = o.text.characters.toList();
      final shown = units.take((units.length * letters).floor()).join();
      if (shown.isEmpty) return;
      final clip = TextSelection(baseOffset: 0, extentOffset: shown.length);
      final path = Path();
      for (final b in full.getBoxesForSelection(clip)) {
        path.addRect(b.toRect().shift(at).inflate(em * 0.06));
      }
      canvas.clipPath(path);
    }
    if (o.look == TextLook.outline) {
      final dark = onColor(Color(o.color));
      final reach = em * 0.045;
      final shadow = _outlineText(o, size, dark);
      for (var i = 0; i < 12; i++) {
        final a = i / 12 * math.pi * 2;
        shadow.paint(
            canvas, at + Offset(math.cos(a) * reach, math.sin(a) * reach));
      }
    }
    full.paint(canvas, at);
  }

  TextPainter _outlineText(OverlayItem o, Size size, Color color) => sceneText(
        o.text.isEmpty ? ' ' : o.text,
        SceneFont.byId(o.font),
        o.size * size.shortestSide,
        color,
        maxWidth: size.width * 0.92,
        lines: 12,
        align: TextAlign.center,
      );
}
