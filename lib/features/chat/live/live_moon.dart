import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show PointMode;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../../theme/luma_theme.dart';
import 'live_agenda.dart';

/// What the live assistant is doing, which is also what the moon shows.
enum LiveMood { idle, listening, thinking, speaking }

/// How far the moon is through its cycle at [time]: 0 new, 0.5 full.
double moonAge(DateTime time) {
  const cycle = 29.530588853;
  final newMoon = DateTime.utc(2000, 1, 6, 18, 14);
  final days = time.toUtc().difference(newMoon).inMinutes / (60 * 24);
  return (days / cycle) % 1;
}

/// The live assistant's face: a moon drawn in points of light, inside a ring
/// that is today from midnight (bottom) over noon (top) back to midnight,
/// with the day's events on it.
///
/// At rest the moon is in tonight's real phase. It turns full to listen,
/// with the microphone running down both sides of the ring; its light
/// circles while a reply is being worked out; and its surface ripples while
/// the reply is spoken.
class LiveMoon extends StatefulWidget {
  const LiveMoon({
    super.key,
    required this.size,
    required this.mood,
    required this.agenda,
    this.level,
  });

  /// The moon's diameter comes out at a bit over half of this; the rest is
  /// the ring and its hour labels.
  final double size;
  final LiveMood mood;
  final LiveAgenda agenda;

  /// The microphone level, 0–1, read while [LiveMood.listening].
  final ValueListenable<double>? level;

  @override
  State<LiveMoon> createState() => _LiveMoonState();
}

class _LiveMoonState extends State<LiveMoon>
    with SingleTickerProviderStateMixin {
  /// At rest the surface only drifts, so it redraws at this pace instead of
  /// on every frame the screen can show.
  static const _idleFrame = Duration(milliseconds: 90);

  late final Ticker _ticker = createTicker(_onTick);
  late final AppLifecycleListener _lifecycle;
  final _MoonFrame _frame = _MoonFrame();
  Timer? _idleTimer;
  Duration _lastTick = Duration.zero;
  bool _animated = true;
  bool _focused = true;

  @override
  void initState() {
    super.initState();
    _frame.light = _restingLight;
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        _focused = state == AppLifecycleState.resumed;
        _schedule();
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _animated =
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context);
    if (!_animated) _frame.settle(widget.mood, _restingLight);
    _schedule();
  }

  @override
  void didUpdateWidget(LiveMoon old) {
    super.didUpdateWidget(old);
    if (!_animated) _frame.settle(widget.mood, _restingLight);
    if (old.mood != widget.mood) {
      _frame.enter(widget.mood);
      _schedule();
    }
  }

  /// The angle of the sunlight for tonight's phase: 0 is full, ±π is new.
  /// Held short of new, so there is always a sliver to see.
  double get _restingLight =>
      (math.pi - 2 * math.pi * moonAge(widget.agenda.now)).clamp(-2.3, 2.3);

  bool get _resting =>
      widget.mood == LiveMood.idle && _frame.atRest(_restingLight);

  void _schedule() {
    final animate = _animated && !_resting;
    if (animate && !_ticker.isActive) {
      _lastTick = Duration.zero;
      _ticker.start();
    } else if (!animate && _ticker.isActive) {
      _ticker.stop();
    }
    final drift = _animated && _focused && !animate;
    if (drift) {
      _idleTimer ??= Timer.periodic(
        _idleFrame,
        (_) => _advance(_idleFrame.inMilliseconds / 1000),
      );
    } else {
      _idleTimer?.cancel();
      _idleTimer = null;
    }
  }

  void _onTick(Duration elapsed) {
    final dt = (elapsed - _lastTick).inMicroseconds / 1e6;
    _lastTick = elapsed;
    _advance(math.min(dt, 0.1));
    if (_resting) _schedule();
  }

  void _advance(double dt) =>
      _frame.advance(dt, widget.mood, _restingLight, widget.level?.value ?? 0);

  @override
  void dispose() {
    _idleTimer?.cancel();
    _lifecycle.dispose();
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.square(widget.size),
        painter: _MoonPainter(
          frame: _frame,
          luma: luma,
          agenda: widget.agenda,
          labelStyle: DefaultTextStyle.of(context).style.copyWith(
            color: luma.textMuted,
            fontSize: 11,
            height: 1,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}

/// Everything about the moon that changes between frames.
class _MoonFrame extends ChangeNotifier {
  static const historyLength = 49;

  double time = 0;
  double spin = 0;
  double light = 0;

  /// How much the ring follows the microphone, how much it sweeps, and how
  /// much the surface ripples; each 0–1 and eased between moods.
  double listening = 0;
  double thinking = 0;
  double speaking = 0;

  /// The microphone over the last seconds, newest first.
  final history = List<double>.filled(historyLength, 0);
  double _sinceSample = 0;
  double level = 0;

  static double _wrap(double a) =>
      a - 2 * math.pi * ((a + math.pi) / (2 * math.pi)).floor();

  void enter(LiveMood mood) {
    light = _wrap(light);
    if (mood == LiveMood.listening) {
      history.fillRange(0, history.length, 0);
      level = 0;
    }
  }

  bool atRest(double restingLight) =>
      listening < 0.01 &&
      thinking < 0.01 &&
      speaking < 0.01 &&
      (light - restingLight).abs() < 0.01;

  /// Jumps straight to how [mood] ends up looking, for when nothing may move.
  void settle(LiveMood mood, double restingLight) {
    listening = mood == LiveMood.listening ? 1 : 0;
    thinking = mood == LiveMood.thinking ? 1 : 0;
    speaking = mood == LiveMood.speaking ? 1 : 0;
    light = mood == LiveMood.idle ? restingLight : 0;
    notifyListeners();
  }

  void advance(double dt, LiveMood mood, double restingLight, double mic) {
    time += dt;
    spin += dt * (0.05 + 0.3 * thinking);
    double ease(double from, double to, double speed) =>
        from + (to - from) * (1 - math.exp(-dt * speed));
    listening = ease(listening, mood == LiveMood.listening ? 1 : 0, 7);
    thinking = ease(thinking, mood == LiveMood.thinking ? 1 : 0, 5);
    speaking = ease(speaking, mood == LiveMood.speaking ? 1 : 0, 5);
    if (mood == LiveMood.thinking) {
      light += dt * 2.1 * thinking;
    } else {
      light = ease(light, mood == LiveMood.idle ? restingLight : 0, 3.5);
    }
    level = ease(level, mood == LiveMood.listening ? mic : 0, 14);
    _sinceSample += dt;
    if (_sinceSample >= 0.045) {
      _sinceSample = 0;
      history.setRange(1, history.length, List.of(history));
      history[0] = level;
    }
    notifyListeners();
  }
}

/// The points of the moon's surface, spread evenly over a unit sphere, each
/// with how bright the ground is there.
class _MoonSurface {
  _MoonSurface(this.count) : points = Float32List(count * 4) {
    final golden = math.pi * (3 - math.sqrt(5));
    for (var i = 0; i < count; i++) {
      final y = 1 - 2 * (i + 0.5) / count;
      final r = math.sqrt(1 - y * y);
      final a = golden * i;
      final x = math.cos(a) * r;
      final z = math.sin(a) * r;
      points[i * 4] = x;
      points[i * 4 + 1] = y;
      points[i * 4 + 2] = z;
      points[i * 4 + 3] = _ground(x, y, z);
    }
  }

  final int count;
  final Float32List points;

  /// Latitude, longitude, size and depth of the dark plains, then of the
  /// bright young craters (negative depth).
  static const _features = [
    (0.55, -0.45, 0.46, 0.62),
    (0.42, 0.35, 0.34, 0.66),
    (0.12, 0.62, 0.34, 0.6),
    (0.28, 1.05, 0.2, 0.62),
    (-0.08, -0.85, 0.5, 0.52),
    (-0.35, -0.3, 0.3, 0.5),
    (-0.12, 0.95, 0.24, 0.45),
    (0.2, 2.6, 0.42, 0.5),
    (-0.4, 3.4, 0.36, 0.55),
    (0.5, 4.2, 0.28, 0.42),
    (-0.75, -0.1, 0.14, -0.5),
    (0.16, -0.36, 0.1, -0.5),
    (-0.2, 2.0, 0.12, -0.45),
    (0.65, 3.2, 0.12, -0.45),
  ];

  static double _ground(double x, double y, double z) {
    var bright = 0.86;
    for (final (lat, lon, size, depth) in _features) {
      final fx = math.cos(lat) * math.sin(lon);
      final fy = -math.sin(lat);
      final fz = math.cos(lat) * math.cos(lon);
      final d = math.acos((x * fx + y * fy + z * fz).clamp(-1.0, 1.0));
      final edge = ((size - d) / (size * 0.75)).clamp(0.0, 1.0);
      bright -= depth * 0.72 * edge * edge * (3 - 2 * edge);
    }
    return bright.clamp(0.34, 1.25);
  }

  static _MoonSurface? _cached;

  static _MoonSurface forRadius(double radius) {
    const spacing = 5.6;
    final count = (4 * math.pi * radius * radius / (spacing * spacing))
        .round()
        .clamp(600, 7600);
    final cached = _cached;
    // The moon resizes smoothly, so only a real change is worth new points.
    if (cached != null && (cached.count - count).abs() < cached.count * 0.2) {
      return cached;
    }
    return _cached = _MoonSurface(count);
  }
}

class _MoonPainter extends CustomPainter {
  _MoonPainter({
    required this.frame,
    required this.luma,
    required this.agenda,
    required this.labelStyle,
  }) : super(repaint: frame);

  final _MoonFrame frame;
  final LumaPalette luma;
  final LiveAgenda agenda;
  final TextStyle labelStyle;

  static const _shades = 9;
  static const _ticks = 96;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final outer = size.shortestSide / 2;
    _paintMoon(canvas, center, outer * 0.58);
    _paintRing(canvas, center, outer * 0.84, outer);
  }

  void _paintMoon(Canvas canvas, Offset center, double radius) {
    final surface = _MoonSurface.forRadius(radius);
    final points = surface.points;
    final dark = luma.background.computeLuminance() < 0.2;
    final buckets = List.generate(
      _shades,
      (_) => Float32List(surface.count * 2),
    );
    final used = List<int>.filled(_shades, 0);

    final lx = math.sin(frame.light) * 0.97;
    final lz = math.cos(frame.light) * 0.97;
    const ly = -0.24;
    final cosSpin = math.cos(frame.spin);
    final sinSpin = math.sin(frame.spin);
    // The moon's axis leans a little, as it does from mid-northern latitudes.
    const cosTilt = 0.97;
    const sinTilt = 0.243;
    final ripple =
        0.03 * frame.speaking * (0.6 + 0.4 * math.sin(frame.time * 3.1)) +
        0.03 * frame.listening * frame.level;
    final swell = radius * (1 + 0.04 * frame.listening * frame.level);

    for (var i = 0; i < surface.count; i++) {
      final px = points[i * 4];
      final py = points[i * 4 + 1];
      final pz = points[i * 4 + 2];
      final z = pz * cosSpin - px * sinSpin;
      if (z < 0.04) continue;
      final x0 = px * cosSpin + pz * sinSpin;
      final x = x0 * cosTilt - py * sinTilt;
      final y = x0 * sinTilt + py * cosTilt;
      final lit = math.max(0.0, x * lx + y * ly + z * lz);
      final glow = (0.07 + 0.93 * math.pow(lit, 0.62) * points[i * 4 + 3])
          .clamp(0.0, 1.0);
      final shade = (glow * (_shades - 1)).round();
      final reach = ripple == 0
          ? swell
          : swell * (1 + ripple * math.sin(z * 11 - frame.time * 7));
      final slot = used[shade]++;
      buckets[shade][slot * 2] = center.dx + x * reach;
      buckets[shade][slot * 2 + 1] = center.dy + y * reach;
    }

    final dot = radius < 90 ? 1.0 : 1.25;
    final faint = luma.textMuted.withValues(alpha: dark ? 0.34 : 0.3);
    final brightest = dark
        ? Color.lerp(luma.accentHover, luma.textPrimary, 0.7)!
        : luma.accentHover;
    for (var s = 0; s < _shades; s++) {
      if (used[s] == 0) continue;
      final v = s / (_shades - 1);
      final color = v < 0.5
          ? Color.lerp(faint, luma.accent, v * 2)!
          : Color.lerp(luma.accent, brightest, v * 2 - 1)!;
      canvas.drawRawPoints(
        PointMode.points,
        Float32List.sublistView(buckets[s], 0, used[s] * 2),
        Paint()
          ..color = color
          ..strokeCap = StrokeCap.round
          ..strokeWidth = dot * (1 + 2.1 * v),
      );
    }
  }

  /// Where [hours] into the day sits on the ring, from the positive x axis.
  static double _angle(double hours) => hours / 24 * 2 * math.pi + math.pi / 2;

  static Offset _direction(double hours) => Offset.fromDirection(_angle(hours));

  void _paintRing(Canvas canvas, Offset center, double ring, double outer) {
    final now = agenda.now;
    final nowHours = now.hour + now.minute / 60;
    final room = outer - ring;
    final tick = Paint()..strokeCap = StrokeCap.round;
    for (var i = 0; i < _ticks; i++) {
      final hours = i / 4;
      final dir = _direction(hours);
      final hour = i % 4 == 0;
      final rest = i % 24 == 0 ? 9.0 : (hour ? 6.0 : 3.0);

      // 0 at the top of the ring, down both sides to the bottom.
      final fromTop = (i - _ticks ~/ 2).abs();
      final heard = frame.history[fromTop] * (1 - fromTop / 64);
      final talk =
          0.5 +
          0.5 *
              math.sin(frame.time * 9 - fromTop * 0.55) *
              math.sin(frame.time * 2.3 + fromTop * 0.21);
      final sweep = math.pow(
        0.5 + 0.5 * math.cos(_angle(hours) - frame.time * 3.2),
        10,
      );
      final energy =
          (frame.listening * heard +
                  frame.speaking * talk * 0.5 +
                  frame.thinking * sweep * 0.45)
              .clamp(0.0, 1.0);

      final past = hours < nowHours;
      final base = hour
          ? luma.textSecondary.withValues(alpha: past ? 0.35 : 0.85)
          : luma.textMuted.withValues(alpha: past ? 0.3 : 0.7);
      canvas.drawLine(
        center + dir * (ring - rest - energy * room * 1.25),
        center + dir * ring,
        tick
          ..strokeWidth = hour ? 1.5 : 1.1
          ..color = Color.lerp(base, luma.accent, math.min(1, energy * 1.8))!,
      );
    }

    final midnight = DateTime(now.year, now.month, now.day);
    final arc = Rect.fromCircle(center: center, radius: ring + room * 0.24);
    for (final event in agenda.today) {
      if (event.allDay) continue;
      final from = event.start.difference(midnight).inMinutes / 60;
      final to = event.end.difference(midnight).inMinutes / 60;
      final start = from.clamp(0.0, 23.75);
      final length = math.max(0.25, to.clamp(0.0, 24.0) - start);
      canvas.drawArc(
        arc,
        _angle(start),
        length / 24 * 2 * math.pi,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 3.5
          ..color = Color(
            event.color,
          ).withValues(alpha: event.end.isBefore(now) ? 0.35 : 1),
      );
    }

    final nowAt = center + _direction(nowHours) * ring;
    canvas.drawCircle(nowAt, 7, Paint()..color = luma.background);
    canvas.drawCircle(nowAt, 4, Paint()..color = luma.accent);

    for (final hour in const [0, 6, 12, 18]) {
      final label = TextPainter(
        text: TextSpan(text: '$hour', style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout();
      final at = center + _direction(hour.toDouble()) * (ring + room * 0.66);
      label.paint(canvas, at - Offset(label.width / 2, label.height / 2));
      label.dispose();
    }
  }

  @override
  bool shouldRepaint(_MoonPainter old) =>
      old.luma != luma || old.agenda != agenda || old.labelStyle != labelStyle;
}
