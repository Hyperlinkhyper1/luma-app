import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../../../l10n/app_localizations.dart';
import 'key_art_view.dart';

/// Plays once when the launcher is opened: eight blocks drop into one, then
/// the cover breaks up into pixels with the launcher already behind it.
///
/// A click skips to the break-up, and from there on clicks reach the
/// launcher. It waits for its tab to be in view, and does not play at all
/// when the system asks for no animations.
class LauncherIntro extends StatefulWidget {
  const LauncherIntro({super.key, required this.builder});

  static const duration = Duration(milliseconds: 1750);

  /// Where in [duration] the cover starts to break up.
  static const revealAt = 0.6;

  /// Builds the launcher. The animation goes from 0 to 1 while the cover
  /// breaks up, for the parts that move into place along with it.
  final Widget Function(BuildContext context, Animation<double> reveal) builder;

  @override
  State<LauncherIntro> createState() => _LauncherIntroState();
}

class _LauncherIntroState extends State<LauncherIntro>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: LauncherIntro.duration)
        ..addListener(_onTick)
        ..addStatusListener(_onStatus);
  late final CurvedAnimation _reveal = CurvedAnimation(
    parent: _controller,
    curve: const Interval(LauncherIntro.revealAt, 1),
  );
  late final CurvedAnimation _settle = CurvedAnimation(
    parent: _controller,
    curve: const Interval(
      LauncherIntro.revealAt,
      1,
      curve: Curves.easeOutCubic,
    ),
  );
  _BlockArt? _art;
  bool _started = false;
  bool _revealing = false;
  bool _done = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _started = true;
      _done = true;
      _controller.value = 1;
      return;
    }
    _art ??= _BlockArt();
    if (!TickerMode.valuesOf(context).enabled) return;
    _started = true;
    // The first frame builds the whole launcher. Starting after it keeps
    // that from eating the first blocks.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _controller.forward();
    });
  }

  void _onTick() {
    if (_revealing || _controller.value < LauncherIntro.revealAt) return;
    _revealing = true;
    if (!_done) setState(() {});
  }

  void _onStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || _done) return;
    setState(() => _done = true);
    _art?.dispose();
    _art = null;
  }

  void _skip() {
    if (_controller.value < LauncherIntro.revealAt) {
      _controller.forward(from: LauncherIntro.revealAt);
    }
  }

  @override
  void dispose() {
    _reveal.dispose();
    _settle.dispose();
    _controller.dispose();
    _art?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final art = _art;
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.builder(context, _settle),
          if (!_done && art != null)
            IgnorePointer(
              key: const ValueKey('minecraft-launcher-intro'),
              ignoring: _revealing,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _skip,
                child: ExcludeSemantics(
                  child: RepaintBoundary(
                    child: _Cover(time: _controller, reveal: _reveal, art: art),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Cover extends StatelessWidget {
  const _Cover({required this.time, required this.reveal, required this.art});
  final Animation<double> time;
  final Animation<double> reveal;
  final _BlockArt art;

  static final _wordIn = CurveTween(
    curve: const Interval(0.36, 0.52, curve: Curves.easeOut),
  );
  static final _wordOut = Tween(
    begin: 1.0,
    end: 0.0,
  ).chain(CurveTween(curve: const Interval(0, 0.3)));
  static final _wordRise = Tween(
    begin: const Offset(0, 0.5),
    end: Offset.zero,
  ).chain(_wordIn);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = constraints.biggest;
      final block = (size.shortestSide * 0.11).clamp(30.0, 84.0);
      return CustomPaint(
        painter: _CoverPainter(reveal),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CustomPaint(
                size: Size.square(block * 2),
                painter: _BlocksPainter(
                  time: time,
                  reveal: reveal,
                  art: art,
                  fall: size.height / 2 + block * 2,
                ),
              ),
              SizedBox(height: block * 0.5),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: FadeTransition(
                  opacity: reveal.drive(_wordOut),
                  child: FadeTransition(
                    opacity: time.drive(_wordIn),
                    child: SlideTransition(
                      position: time.drive(_wordRise),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          L
                              .of(context)
                              .pluginNameMinecraftLauncher
                              .toUpperCase(),
                          maxLines: 1,
                          style: TextStyle(
                            color: kOnArt,
                            decoration: TextDecoration.none,
                            fontFamily: 'LumaPixel',
                            fontSize: block * 0.42,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 2,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// A repeatable number from 0 to 1 for a square on a grid.
double _noise(int x, int y) {
  var n = (x * 374761393 + y * 668265263) & 0x7fffffff;
  n = ((n ^ (n >> 13)) * 1274126177) & 0x7fffffff;
  return ((n ^ (n >> 16)) & 0xffff) / 0xffff;
}

/// The dark cover, which shrinks away square by square from the middle out.
class _CoverPainter extends CustomPainter {
  _CoverPainter(this.reveal) : super(repaint: reveal);
  final Animation<double> reveal;

  static const _squareTime = 0.3;

  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    final paint = Paint()
      ..isAntiAlias = false
      ..shader = const RadialGradient(
        radius: 0.9,
        colors: [Color(0xFF22262B), Color(0xFF101015)],
      ).createShader(area);
    final t = reveal.value;
    if (t == 0) {
      canvas.drawRect(area, paint);
      return;
    }
    final side = (size.shortestSide / 13).clamp(24.0, 72.0);
    final columns = (size.width / side).ceil();
    final rows = (size.height / side).ceil();
    final middle = area.center;
    final reach = middle.distance;
    final left = Path();
    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < columns; x++) {
        final centre = Offset((x + 0.5) * side, (y + 0.5) * side);
        final distance = math.min(1.0, (centre - middle).distance / reach);
        final start = (distance * 0.7 + _noise(x, y) * 0.3) * (1 - _squareTime);
        final gone = ((t - start) / _squareTime).clamp(0.0, 1.0);
        if (gone == 1) continue;
        final width = side * (1 - gone * gone);
        left.addRect(
          Rect.fromCenter(center: centre, width: width, height: width),
        );
      }
    }
    canvas.drawPath(left, paint);
  }

  @override
  bool shouldRepaint(_CoverPainter oldDelegate) => oldDelegate.reveal != reveal;
}

/// Eight blocks falling into a two by two by two, which fly apart again when
/// the cover goes. Its size is the finished stack; blocks paint outside it.
class _BlocksPainter extends CustomPainter {
  _BlocksPainter({
    required this.time,
    required this.reveal,
    required this.art,
    required this.fall,
  }) : super(repaint: time);

  final Animation<double> time;
  final Animation<double> reveal;
  final _BlockArt art;

  /// How far above its place a block starts.
  final double fall;

  static const _fallTime = 0.2;
  static const _stagger = 0.038;
  static const _hopTime = 0.07;
  static const _lastLanding = _stagger * 7 + _fallTime;

  /// Back to front and bottom to top, so that each block covers the ones
  /// behind and under it.
  static const _places = [
    (0, 0, 0),
    (1, 0, 0),
    (0, 1, 0),
    (1, 1, 0),
    (0, 0, 1),
    (1, 0, 1),
    (0, 1, 1),
    (1, 1, 1),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final block = size.width / 2;
    final t = time.value;
    final apart = Curves.easeIn.transform((reveal.value / 0.5).clamp(0.0, 1.0));
    if (apart == 1) return;
    final middle = size.center(Offset.zero);

    for (final (i, (x, y, z)) in _places.indexed) {
      final since = t - i * _stagger;
      if (since <= 0) continue;
      final falling = math.min(1.0, since / _fallTime);
      final hop = ((since - _fallTime) / _hopTime).clamp(0.0, 1.0);
      final lift =
          fall * (1 - falling * falling) +
          block * 0.07 * math.sin(math.pi * hop);
      // From the middle of the stack to the middle of this block.
      final place = Offset((x - y) * 0.5, (x + y) * 0.25 - z * 0.5) * block;
      final centre =
          middle + place * (1 + apart * 2.4) - Offset(0, lift + apart * block);
      final scale = block * (1 - apart);
      canvas
        ..save()
        ..translate(centre.dx, centre.dy)
        ..scale(scale)
        ..translate(0, -0.5)
        ..drawPicture(z == 1 ? art.grass : art.dirt)
        ..restore();
    }
    _paintDust(canvas, middle + Offset(0, block * 0.75), block, t);
  }

  /// Crumbs from under the stack when the last block lands.
  void _paintDust(Canvas canvas, Offset from, double block, double t) {
    final age = (t - _lastLanding) / 0.2;
    if (age <= 0 || age >= 1) return;
    final paint = Paint()..color = const Color(0xFF9B7653);
    for (var i = 0; i < 14; i++) {
      final side = i.isEven ? 1 : -1;
      final speed = 0.6 + _noise(i, 1);
      final centre =
          from +
          Offset(
                side * (0.35 + speed * age),
                _noise(i, 2) * 0.2 - math.sin(math.pi * age) * 0.35 * speed,
              ) *
              block;
      final width = block * 0.1 * (0.6 + _noise(i, 3)) * (1 - age);
      canvas.drawRect(
        Rect.fromCenter(center: centre, width: width, height: width),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_BlocksPainter oldDelegate) =>
      oldDelegate.fall != fall || oldDelegate.art != art;
}

/// The two kinds of block, recorded once. Each is one wide and one high with
/// the middle of its top edge at the origin, in the shape of the launcher's
/// other block glyphs. The pixels are luma's own, none are Mojang's.
class _BlockArt {
  _BlockArt() : grass = _record(true), dirt = _record(false);

  final ui.Picture grass;
  final ui.Picture dirt;

  static const _pixels = 8;
  static const _green = Color(0xFF6FB243);
  static const _brown = Color(0xFF8A6242);

  static ui.Picture _record(bool grassy) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    void face(int seed, Offset corner, Offset across, Offset down, double lit) {
      Path square(double x, double y, double size) => Path()
        ..addPolygon([
          corner + across * x + down * y,
          corner + across * (x + size) + down * y,
          corner + across * (x + size) + down * (y + size),
          corner + across * x + down * (y + size),
        ], true);
      Color shade(Color colour, double light) => Color.from(
        alpha: 1,
        red: math.min(1, colour.r * light),
        green: math.min(1, colour.g * light),
        blue: math.min(1, colour.b * light),
      );

      final top = seed == 0;
      final base = top && grassy ? _green : _brown;
      canvas.drawPath(square(0, 0, 1), Paint()..color = shade(base, lit));
      const pixel = 1 / _pixels;
      for (var y = 0; y < _pixels; y++) {
        for (var x = 0; x < _pixels; x++) {
          final grain = _noise(x + seed * 31, y + seed * 17);
          final fringe = 1 + (_noise(x + seed * 13, 99) * 2.4).floor();
          final colour = grassy && (top || y < fringe) ? _green : _brown;
          canvas.drawPath(
            square(x * pixel, y * pixel, pixel),
            Paint()..color = shade(colour, lit * (0.86 + grain * 0.28)),
          );
        }
      }
    }

    const right = Offset(0.5, 0.25);
    const left = Offset(-0.5, 0.25);
    const down = Offset(0, 0.5);
    face(0, Offset.zero, right, left, 1.12);
    face(1, left, right, down, 0.86);
    face(2, right + left, const Offset(0.5, -0.25), down, 0.62);
    return recorder.endRecording();
  }

  void dispose() {
    grass.dispose();
    dirt.dispose();
  }
}
