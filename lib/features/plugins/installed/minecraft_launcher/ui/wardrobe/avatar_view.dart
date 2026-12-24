import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../../game_tools/minecraft/data/skin_model.dart' show Vec3;
import '../../logic/wardrobe/avatar_model.dart';
import '../../logic/wardrobe/avatar_rasterizer.dart';
import '../../logic/wardrobe/emotes.dart';

/// An emote to play from its start. A new one starts over, also when it is
/// the same emote again.
class EmotePlay {
  EmotePlay(this.emote);
  final Emote emote;
}

/// Asks a turnable model to face a new way. A new one turns it again, also
/// to an angle it was asked to face before.
class AvatarTurn {
  AvatarTurn(this.yaw);
  final double yaw;
}

/// How close a turnable model is looked at: 1 is all of it, [closest] the
/// nearest. The mouse wheel and a pinch change it as well.
class AvatarZoom extends ValueNotifier<double> {
  AvatarZoom() : super(1);

  static const closest = 5.0;
  static const _step = 1.4;

  bool get canZoomIn => value < closest;
  bool get canZoomOut => value > 1;

  void zoomIn() => _to(value * _step);
  void zoomOut() => _to(value / _step);

  void _to(double zoom) {
    final next = zoom.clamp(1.0, closest);
    // Turning the wheel back can end a hair short of the whole model.
    value = next < 1.02 ? 1 : next;
  }
}

/// A player model in 3D.
///
/// It only draws again when something changed. [moving] lets wings flap and
/// pets float; an emote always plays. With [turnable] it can be dragged
/// round, and it stands on a shadow. With a [zoom] it can be seen up close.
class AvatarView extends StatefulWidget {
  const AvatarView({
    super.key,
    required this.model,
    required this.camera,
    this.moving = false,
    this.play,
    this.poseAt,
    this.onPlayed,
    this.turnable = false,
    this.turn,
    this.zoom,
  });

  final AvatarModel model;
  final AvatarCamera camera;
  final bool moving;
  final EmotePlay? play;

  /// Holds still in the middle of an emote while nothing plays.
  final (Emote, double)? poseAt;
  final VoidCallback? onPlayed;
  final bool turnable;
  final AvatarTurn? turn;
  final AvatarZoom? zoom;

  @override
  State<AvatarView> createState() => _AvatarViewState();
}

class _AvatarViewState extends State<AvatarView>
    with SingleTickerProviderStateMixin {
  /// Idle movement is slow; half the frames are plenty for it.
  static const _idleStep = 0.032;
  static const _easing = 0.16;

  late final Ticker _ticker = createTicker(_tick);
  final _picture = ValueNotifier<ui.Image?>(null);
  Size _pixels = Size.zero;
  AvatarRasterizer? _raster;
  bool _drawing = false;
  bool _stale = false;

  double _clock = 0;
  double _startedAt = 0;
  double _drawnAt = -1;
  late double _yaw = widget.camera.yaw;
  late double _pitch = widget.camera.pitch;
  double? _yawTarget;

  /// How much of the whole view is shown, and how far its middle is from the
  /// camera's: across the screen and up, in pixels of the model. Moved evenly
  /// together, what is under the pointer stays there.
  late double _part = 1 / (widget.zoom?.value ?? 1);
  Offset _aside = Offset.zero;
  late double _partTarget = _part;
  Offset _asideTarget = Offset.zero;
  Size _size = Size.zero;

  /// Where the next zoom goes to, from the middle of the view.
  Offset _focus = Offset.zero;
  double _pinchedFrom = 1;

  EmotePlay? _play;
  double _playedFrom = 0;
  (Emote, double, double)? _leaving;

  bool _still = false;

  @override
  void initState() {
    super.initState();
    widget.zoom?.addListener(_zoomed);
    if (widget.play case final EmotePlay play) _begin(play);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    _keepTicking();
  }

  @override
  void didUpdateWidget(AvatarView old) {
    super.didUpdateWidget(old);
    if (!identical(widget.zoom, old.zoom)) {
      old.zoom?.removeListener(_zoomed);
      widget.zoom?.addListener(_zoomed);
      _zoomed();
    }
    if (!identical(widget.play, old.play)) {
      final play = widget.play;
      play == null ? _stop() : _begin(play);
    }
    if (!identical(widget.turn, old.turn) && widget.turn != null) {
      _yawTarget = widget.turn!.yaw;
      if (_still) _yaw = _yawTarget!;
    }
    if (!widget.turnable) {
      _yaw = widget.camera.yaw;
      _pitch = widget.camera.pitch;
    }
    _keepTicking();
    _draw();
  }

  @override
  void dispose() {
    widget.zoom?.removeListener(_zoomed);
    _ticker.dispose();
    _picture.value?.dispose();
    _picture.dispose();
    super.dispose();
  }

  void _begin(EmotePlay play) {
    _play = play;
    _playedFrom = _clock;
    _leaving = null;
  }

  void _stop() {
    final play = _play;
    if (play == null) return;
    _leaving = (play.emote, _clock - _playedFrom, _clock);
    _play = null;
  }

  bool get _busy =>
      _play != null ||
      _leaving != null ||
      _yawTarget != null ||
      _zooming ||
      widget.moving && widget.model.animated && !_still;

  bool get _zooming => _part != _partTarget || _aside != _asideTarget;

  void _keepTicking() {
    if (_busy && !_ticker.isActive) {
      _startedAt = _clock;
      _ticker.start();
    } else if (!_busy && _ticker.isActive) {
      _ticker.stop();
    }
  }

  void _tick(Duration elapsed) {
    final before = _clock;
    final moved = _zooming;
    _clock = _startedAt + elapsed.inMicroseconds / 1e6;
    if (_yawTarget case final double target) {
      final left = (target - _yaw + math.pi) % (2 * math.pi) - math.pi;
      _yaw += left * (1 - math.exp(-(_clock - before) * 9));
      if (left.abs() < 0.004) _yawTarget = null;
    }
    if (_zooming) {
      final by = 1 - math.exp(-(_clock - before) * 16);
      _part += (_partTarget - _part) * by;
      _aside += (_asideTarget - _aside) * by;
      if ((_partTarget - _part).abs() < 0.0005 &&
          (_asideTarget - _aside).distance < 0.01) {
        _part = _partTarget;
        _aside = _asideTarget;
      }
    }
    final play = _play;
    if (play != null &&
        !play.emote.loops &&
        _clock - _playedFrom >= play.emote.length) {
      _play = null;
      widget.onPlayed?.call();
    }
    if (_leaving case (
      _,
      _,
      final double since,
    ) when _clock - since > _easing) {
      _leaving = null;
    }
    final fast =
        _play != null || _leaving != null || _yawTarget != null || moved;
    if (fast || _clock - _drawnAt >= _idleStep) _draw();
    _keepTicking();
  }

  AvatarPose _pose() {
    final idle = AvatarPose.idle(widget.moving && !_still ? _clock : 0);
    if (_play case final EmotePlay play) {
      final at = _clock - _playedFrom;
      return idle.playing(play.emote, at, math.min(1, at / _easing));
    }
    if (_leaving case (final emote, final at, final since)) {
      final left = 1 - (_clock - since) / _easing;
      return idle.playing(emote, at, left.clamp(0, 1));
    }
    if (widget.poseAt case (final emote, final at)) {
      return idle.playing(emote, at);
    }
    return idle;
  }

  void _resized(Size size, double ratio) {
    // Drawn larger than shown, which smooths the edges.
    const sharpness = 1.5;
    var scale = ratio * sharpness;
    if (size.height * scale > 1500) scale = 1500 / size.height;
    final pixels = Size(
      (size.width * scale).roundToDouble(),
      (size.height * scale).roundToDouble(),
    );
    if (pixels == _pixels || pixels.isEmpty) return;
    _pixels = pixels;
    _raster = null;
    scheduleMicrotask(_draw);
  }

  void _draw() {
    if (!mounted || _pixels.isEmpty) return;
    if (_drawing) {
      _stale = true;
      return;
    }
    _drawing = true;
    _stale = false;
    unawaited(_paint());
  }

  Future<void> _paint() async {
    if (_ticker.isActive || widget.turnable) {
      await _render(
        _raster ??= AvatarRasterizer(
          _pixels.width.toInt(),
          _pixels.height.toInt(),
        ),
      );
    } else {
      // Still pictures in a grid take turns, so opening a page stays smooth.
      _raster = null;
      await _Turns.take(() async {
        if (!mounted) return;
        await _render(
          _Turns.raster(_pixels.width.toInt(), _pixels.height.toInt()),
        );
      });
    }
    _drawing = false;
    if (_stale) _draw();
  }

  AvatarCamera _camera() => AvatarCamera(
    yaw: _yaw,
    pitch: _pitch,
    lookAt:
        widget.camera.lookAt +
        Vec3(
          _aside.dx * math.cos(_yaw),
          _aside.dy,
          _aside.dx * math.sin(_yaw),
        ),
    span: widget.camera.span * _part,
  );

  Future<void> _render(AvatarRasterizer raster) async {
    _drawnAt = _clock;
    raster.draw(
      widget.model.faces(_pose(), _clock),
      _camera(),
    );
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      Uint8List.sublistView(raster.rgba),
      raster.width,
      raster.height,
      ui.PixelFormat.rgba8888,
      done.complete,
    );
    final image = await done.future;
    if (!mounted) {
      image.dispose();
      return;
    }
    final old = _picture.value;
    _picture.value = image;
    old?.dispose();
  }

  void _drag(ScaleUpdateDetails details) {
    final delta = details.focalPointDelta;
    if (delta != Offset.zero) {
      _yawTarget = null;
      _yaw += delta.dx * 0.012;
      _pitch = (_pitch + delta.dy * 0.008).clamp(-0.35, 1.1);
      _draw();
    }
    if (details.scale != 1) {
      _zoomAt(details.localFocalPoint, _pinchedFrom * details.scale);
    }
  }

  void _wheel(PointerSignalEvent event) {
    final zoom = widget.zoom;
    if (zoom == null) return;
    final by = switch (event) {
      PointerScrollEvent(:final scrollDelta) => math.exp(
        -scrollDelta.dy.clamp(-200, 200) * 0.0025,
      ),
      PointerScaleEvent(:final scale) => scale,
      _ => 1.0,
    };
    if (by == 1) return;
    GestureBinding.instance.pointerSignalResolver.register(
      event,
      (_) => _zoomAt(event.localPosition, zoom.value * by),
    );
  }

  void _zoomAt(Offset point, double zoom) {
    _focus = point - _size.center(Offset.zero);
    widget.zoom?._to(zoom);
    _focus = Offset.zero;
  }

  void _zoomed() {
    final part = 1 / (widget.zoom?.value ?? 1);
    if (!_size.isEmpty) {
      final span = widget.camera.span;
      final by = (_partTarget - part) * span / _size.height;
      final aside =
          _asideTarget +
          Offset(_focus.dx * by, -_focus.dy * by / math.cos(_pitch));
      // Never past the edge of the whole view.
      final up = (1 - part) * span / 2;
      final across = up * _size.width / _size.height;
      _asideTarget = Offset(
        aside.dx.clamp(-across, across),
        aside.dy.clamp(-up, up),
      );
    }
    _partTarget = part;
    if (_still) {
      _part = _partTarget;
      _aside = _asideTarget;
    }
    _keepTicking();
    _draw();
  }

  @override
  Widget build(BuildContext context) {
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final view = LayoutBuilder(
      builder: (context, constraints) {
        _size = constraints.biggest;
        _resized(_size, ratio);
        return RepaintBoundary(
          child: CustomPaint(
            size: Size.infinite,
            painter: _AvatarPainter(
              _picture,
              shadow: widget.turnable
                  ? (camera: _camera, aside: () => _aside.dx)
                  : null,
            ),
          ),
        );
      },
    );
    if (!widget.turnable) return view;
    return MouseRegion(
      cursor: SystemMouseCursors.grab,
      child: Listener(
        onPointerSignal: _wheel,
        child: GestureDetector(
          onScaleStart: (_) => _pinchedFrom = widget.zoom?.value ?? 1,
          onScaleUpdate: _drag,
          child: view,
        ),
      ),
    );
  }
}

class _AvatarPainter extends CustomPainter {
  _AvatarPainter(this.picture, {this.shadow}) : super(repaint: picture);

  final ValueNotifier<ui.Image?> picture;
  final ({AvatarCamera Function() camera, double Function() aside})? shadow;

  @override
  void paint(Canvas canvas, Size size) {
    final image = picture.value;
    if (image == null) return;
    if (shadow case (camera: final cameraNow, :final aside)) {
      final camera = cameraNow();
      final scale = size.height / camera.span;
      final tilt = camera.pitch;
      if (tilt > -0.05) {
        final Vec3(:y) = camera.lookAt;
        final centre = Offset(
          size.width / 2 - aside() * scale,
          size.height / 2 + y * scale * math.cos(tilt),
        );
        final spot = Rect.fromCenter(
          center: centre,
          width: 26 * scale,
          height: 26 * scale * math.max(0.2, math.sin(tilt)),
        );
        canvas.drawOval(
          spot,
          Paint()
            ..shader = const RadialGradient(
              colors: [Color(0x66000000), Color(0x00000000)],
            ).createShader(spot),
        );
      }
    }
    canvas.drawImageRect(
      image,
      Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(_AvatarPainter old) =>
      !identical(old.picture, picture) ||
      (old.shadow == null) != (shadow == null);
}

/// Lets still pictures be drawn one after the other, sharing one canvas.
abstract final class _Turns {
  static final _waiting = Queue<(Future<void> Function(), Completer<void>)>();
  static bool _going = false;
  static AvatarRasterizer? _raster;

  static AvatarRasterizer raster(int width, int height) {
    final last = _raster;
    return last != null && last.width == width && last.height == height
        ? last
        : _raster = AvatarRasterizer(width, height);
  }

  static Future<void> take(Future<void> Function() turn) {
    final done = Completer<void>();
    _waiting.add((turn, done));
    if (!_going) unawaited(_go());
    return done.future;
  }

  static Future<void> _go() async {
    _going = true;
    while (_waiting.isNotEmpty) {
      final (turn, done) = _waiting.removeFirst();
      try {
        await turn();
      } finally {
        done.complete();
      }
    }
    _going = false;
  }
}
