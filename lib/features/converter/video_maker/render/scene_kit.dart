import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

/// The five colors a module is drawn in.
class ScenePalette {
  const ScenePalette(this.id, this.bg, this.ink, this.a, this.b, this.c);

  final String id;
  final Color bg;

  /// Text on [bg].
  final Color ink;
  final Color a;
  final Color b;
  final Color c;

  List<Color> get swatch => [bg, a, b, c];
}

const kScenePalettes = [
  ScenePalette('night', Color(0xFF121212), Color(0xFFF5F2EB), Color(0xFF1ED760),
      Color(0xFFF4FF3E), Color(0xFFFF3124)),
  ScenePalette('acid', Color(0xFFF4FF3E), Color(0xFF101010), Color(0xFF101010),
      Color(0xFF1ED760), Color(0xFFFF2E4D)),
  ScenePalette('cream', Color(0xFFF3EFE6), Color(0xFF111111), Color(0xFFFF3124),
      Color(0xFF1ED760), Color(0xFF173BFF)),
  ScenePalette('flame', Color(0xFFFF3124), Color(0xFF101010), Color(0xFFF4FF3E),
      Color(0xFFF5F2EB), Color(0xFF121212)),
  ScenePalette('violet', Color(0xFF140E26), Color(0xFFF5F2EB), Color(0xFF9D5CFF),
      Color(0xFF1ED760), Color(0xFFF4FF3E)),
  ScenePalette('bubble', Color(0xFF121212), Color(0xFFF5F2EB), Color(0xFFFF47B5),
      Color(0xFFF4FF3E), Color(0xFF8A4BFF)),
  ScenePalette('ocean', Color(0xFF173BFF), Color(0xFFF5F2EB), Color(0xFFE8FF30),
      Color(0xFFFF47B5), Color(0xFF101010)),
  ScenePalette('forest', Color(0xFF09261C), Color(0xFFF5F2EB), Color(0xFF1ED760),
      Color(0xFFF4FF3E), Color(0xFFFF5733)),
  ScenePalette('zine', Color(0xFFF5F2EB), Color(0xFF111111), Color(0xFF7B3DFF),
      Color(0xFFFF3124), Color(0xFF1ED760)),
  ScenePalette('noir', Color(0xFF101010), Color(0xFFF5F2EB), Color(0xFFF5F2EB),
      Color(0xFFFF3124), Color(0xFF1ED760)),
];

ScenePalette paletteById(String id) => kScenePalettes.firstWhere(
      (p) => p.id == id,
      orElse: () => kScenePalettes.first,
    );

double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return la > lb ? (la + 0.05) / (lb + 0.05) : (lb + 0.05) / (la + 0.05);
}

/// Black or white, whichever reads better on [c].
Color onColor(Color c) {
  const dark = Color(0xFF141014);
  const light = Color(0xFFFFFFFF);
  return contrast(c, dark) >= contrast(c, light) ? dark : light;
}

/// The first of [options] that reads well on [bg], or the one that reads
/// best when none does.
Color readable(Color bg, List<Color> options) {
  var best = onColor(bg);
  var bestRatio = 0.0;
  for (final o in options) {
    final ratio = contrast(bg, o);
    if (ratio >= 4.5) return o;
    if (ratio > bestRatio) {
      best = o;
      bestRatio = ratio;
    }
  }
  return bestRatio >= 3 ? best : onColor(bg);
}

/// A typeface, named rather than bundled: every one of these ships with the
/// operating system and falls back to something close where it does not.
class SceneFont {
  const SceneFont(
    this.id,
    this.family,
    this.fallback, {
    this.weight = FontWeight.w700,
    this.height = 1.1,
    this.tracking = 0,
  });

  final String id;
  final String family;
  final List<String> fallback;
  final FontWeight weight;
  final double height;

  /// Letter spacing as a fraction of the letter size.
  final double tracking;

  static const heavy = SceneFont(
    'heavy',
    'Segoe UI Black',
    ['Arial Black', 'Helvetica Neue', 'Noto Sans', 'Roboto', 'sans-serif'],
    weight: FontWeight.w900,
    height: 1,
    tracking: -0.025,
  );
  static const label = SceneFont(
    'sans',
    'Segoe UI',
    ['Helvetica Neue', 'Noto Sans', 'Roboto', 'sans-serif'],
    weight: FontWeight.w700,
    height: 1.16,
  );
  static const condensed = SceneFont(
    'impact',
    'Impact',
    ['Haettenschweiler', 'Arial Narrow', 'Noto Sans', 'sans-serif'],
    weight: FontWeight.w400,
    height: 1.02,
    tracking: 0.005,
  );
  static const serif = SceneFont(
    'serif',
    'Georgia',
    ['Times New Roman', 'Noto Serif', 'serif'],
    height: 1.1,
  );
  static const pixel = SceneFont(
    'pixel',
    'LumaPixel',
    ['Bahnschrift', 'Roboto', 'sans-serif'],
    height: 1.1,
  );

  static const all = [heavy, label, condensed, serif, pixel];

  static SceneFont byId(String id) =>
      all.firstWhere((f) => f.id == id, orElse: () => heavy);

  TextStyle style(double size, Color color) => TextStyle(
        fontFamily: family,
        fontFamilyFallback: fallback,
        fontWeight: weight,
        fontSize: size,
        height: height,
        letterSpacing: size * tracking,
        color: color,
        leadingDistribution: TextLeadingDistribution.even,
      );
}

class _Lru<K, V> {
  _Lru(this.limit, {this.onEvict});
  final int limit;
  final void Function(V)? onEvict;
  final LinkedHashMap<K, V> _map = LinkedHashMap();

  V get(K key, V Function() create) {
    final hit = _map.remove(key);
    if (hit != null) {
      _map[key] = hit;
      return hit;
    }
    final made = create();
    _map[key] = made;
    if (_map.length > limit) {
      final evicted = _map.remove(_map.keys.first);
      if (evicted != null) onEvict?.call(evicted);
    }
    return made;
  }

  void clear() => _map.clear();
}

typedef _TextKey = (String, String, double, int, double, int, TextAlign);

final _painters = _Lru<_TextKey, TextPainter>(400, onEvict: (p) => p.dispose());
final _fits = _Lru<(String, String, int, int, int, int), double>(400);

/// Forgets measured text. Needed when fonts load after the first frame, as
/// they do in tests.
void clearSceneTextCache() {
  _painters.clear();
  _fits.clear();
}

TextPainter sceneText(
  String text,
  SceneFont font,
  double size,
  Color color, {
  double maxWidth = double.infinity,
  int lines = 1,
  TextAlign align = TextAlign.left,
}) {
  final key =
      (text, font.id, size, color.toARGB32(), maxWidth, lines, align);
  return _painters.get(key, () {
    return TextPainter(
      text: TextSpan(text: text, style: font.style(size, color)),
      textDirection: ui.TextDirection.ltr,
      textAlign: align,
      maxLines: lines,
      ellipsis: '…',
      textWidthBasis: TextWidthBasis.longestLine,
    )..layout(maxWidth: maxWidth);
  });
}

/// The biggest size up to [max] at which [text] fits a [width] × [height]
/// box in [lines] lines without breaking a word.
double fitText(
  String text,
  SceneFont font,
  double width,
  double height, {
  required double max,
  int lines = 1,
}) {
  final key =
      (text, font.id, width.round(), height.round(), max.round(), lines);
  return _fits.get(key, () {
    bool fits(double size) {
      final p = TextPainter(
        text: TextSpan(
            text: text, style: font.style(size, const Color(0xFF000000))),
        textDirection: ui.TextDirection.ltr,
        maxLines: lines,
      )..layout(maxWidth: width);
      final ok = !p.didExceedMaxLines &&
          p.height <= height + 0.5 &&
          p.minIntrinsicWidth <= width + 0.5;
      p.dispose();
      return ok;
    }

    if (fits(max)) return max;
    var lo = 4.0;
    var hi = max;
    for (var i = 0; i < 9; i++) {
      final mid = (lo + hi) / 2;
      if (fits(mid)) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return lo;
  });
}

/// A number a user typed, however they grouped it.
class SceneNumber {
  const SceneNumber(this.value, this.decimals);
  final double value;
  final int decimals;

  /// Reads "48213", "48,213", "48.213", "0.5" and "0,5". Null for anything
  /// that is not a number, which then shows up as plain text.
  static SceneNumber? parse(String raw) {
    var s = raw.replaceAll(RegExp(r"[\s  '_]"), '');
    if (s.isEmpty || !RegExp(r'^-?[\d.,]+$').hasMatch(s)) return null;
    final grouped = RegExp(r'^-?[1-9]\d{0,2}([.,]\d{3})+$').hasMatch(s);
    if (grouped && !(s.contains(',') && s.contains('.'))) {
      s = s.replaceAll(RegExp(r'[.,]'), '');
    } else {
      final cut = math.max(s.lastIndexOf('.'), s.lastIndexOf(','));
      if (cut >= 0) {
        final whole = s.substring(0, cut).replaceAll(RegExp(r'[.,]'), '');
        s = '$whole.${s.substring(cut + 1)}';
      }
    }
    final value = double.tryParse(s);
    if (value == null || !value.isFinite) return null;
    final dot = s.indexOf('.');
    return SceneNumber(value, dot < 0 ? 0 : s.length - dot - 1);
  }

  String format(String locale, [double? at]) {
    final v = at ?? value;
    final pattern = decimals == 0 ? '#,##0' : '#,##0.${'0' * decimals}';
    try {
      return NumberFormat(pattern, locale).format(v);
    } catch (_) {
      return NumberFormat(pattern, 'en').format(v);
    }
  }
}

/// How a line of text comes in.
enum TextEnter { none, rise, stretch, pop, slide }

/// One module being drawn at one moment.
///
/// Modules draw in their own units, with the frame's short side always 1080,
/// so the same numbers work for the preview, a thumbnail and the export.
class Scene {
  Scene({
    required this.canvas,
    required Size size,
    required this.t,
    required this.duration,
    required this.palette,
    required this.values,
    required this.picture,
    this.locale = 'en',
    this.hotspots,
  })  : scale = size.shortestSide / 1080,
        w = size.width / (size.shortestSide / 1080),
        h = size.height / (size.shortestSide / 1080) {
    _base = Matrix4.tryInvert(Matrix4.fromFloat64List(canvas.getTransform()));
    canvas.scale(scale);
  }

  final ui.Canvas canvas;

  /// Seconds into the module.
  final double t;
  final double duration;
  final ScenePalette palette;
  final Map<String, String> values;
  final ui.Image? Function(String path) picture;
  final String locale;

  /// Filled with where each field ended up, in the caller's units.
  final Map<String, Rect>? hotspots;

  final double scale;

  /// The frame, in module units.
  final double w;
  final double h;
  Matrix4? _base;

  Color get bg => palette.bg;
  Color get ink => palette.ink;

  /// Taller than wide: pictures go above text instead of beside it.
  bool get stacked => h > w * 1.15;
  Rect get frame => Rect.fromLTWH(0, 0, w, h);
  Offset get center => Offset(w / 2, h / 2);

  Rect box(double l, double top, double r, double b) =>
      Rect.fromLTRB(l * w, top * h, r * w, b * h);

  String value(String id) => values[id]?.trim() ?? '';

  // ── Timing ────────────────────────────────────────────────────────────

  double linear(double delay, [double length = 0.6]) =>
      ((t - delay) / length).clamp(0.0, 1.0).toDouble();

  /// Arrives fast and settles.
  double out(double delay, [double length = 0.7]) {
    final p = 1 - linear(delay, length);
    return 1 - p * p * p * p;
  }

  /// Overshoots a little, then settles.
  double spring(double delay, [double length = 0.8]) {
    final p = linear(delay, length);
    if (p <= 0) return 0;
    if (p >= 1) return 1;
    return 1 - math.exp(-6.5 * p) * math.cos(9 * p);
  }

  /// Eases in and out.
  double ease(double delay, [double length = 1]) {
    final p = linear(delay, length);
    return p * p * (3 - 2 * p);
  }

  // ── Plain shapes ──────────────────────────────────────────────────────

  Paint fill(Color c) => Paint()..color = c;

  Paint stroke(Color c, double width) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.square;

  void background(Color c) => canvas.drawRect(frame, fill(c));

  void roundRect(Rect r, double radius, Color c) => canvas.drawRRect(
      RRect.fromRectAndRadius(r, Radius.circular(radius)), fill(c));

  /// A bold Wrapped editorial card with a crisp border and hard offset shadow.
  void offsetCard(
    Rect r, {
    required Color fillColor,
    required Color borderColor,
    Color? shadowColor,
    double radius = 22,
    double borderWidth = 5,
    Offset shadow = const Offset(14, 14),
  }) {
    final rad = Radius.circular(radius);
    if (shadow != Offset.zero) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(r.shift(shadow), rad),
        fill(shadowColor ?? borderColor),
      );
    }
    final rr = RRect.fromRectAndRadius(r, rad);
    canvas.drawRRect(rr, fill(fillColor));
    if (borderWidth > 0) {
      canvas.drawRRect(rr, stroke(borderColor, borderWidth));
    }
  }

  /// Fine architectural/zine grid lines across the frame.
  void editorialGrid(Color color, {double step = 96, double strokeWidth = 1.5}) {
    final p = stroke(color, strokeWidth);
    for (var x = step; x < w; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, h), p);
    }
    for (var y = step; y < h; y += step) {
      canvas.drawLine(Offset(0, y), Offset(w, y), p);
    }
  }

  /// Print-style corner registration marks around [r].
  void cropMarks(Rect r, Color color,
      {double len = 24, double strokeWidth = 4}) {
    final p = stroke(color, strokeWidth);
    void corner(Offset c, double dx, double dy) {
      canvas.drawLine(c, c + Offset(dx * len, 0), p);
      canvas.drawLine(c, c + Offset(0, dy * len), p);
    }

    corner(r.topLeft, 1, 1);
    corner(r.topRight, -1, 1);
    corner(r.bottomLeft, 1, -1);
    corner(r.bottomRight, -1, -1);
  }

  /// A scrolling zine checkerboard strip.
  void checker(Rect area, Color a, Color b,
      {double cell = 34, double speed = 64}) {
    canvas.save();
    canvas.clipRect(area);
    canvas.drawRect(area, fill(a));
    final paintB = fill(b);
    final rows = (area.height / cell).ceil() + 1;
    final shift = (t * speed) % (cell * 2);
    final cols = (area.width / cell).ceil() + 3;
    for (var r = 0; r < rows; r++) {
      for (var c = -2; c < cols; c++) {
        if ((r + c).isOdd) {
          canvas.drawRect(
            Rect.fromLTWH(
                area.left + c * cell + shift, area.top + r * cell, cell, cell),
            paintB,
          );
        }
      }
    }
    canvas.restore();
  }

  /// Flowing kinetic Wrapped ribbons sweeping across the canvas.
  void ribbon(
    List<Color> colors, {
    double yFrac = 0.5,
    double thickness = 110,
    double amp = 110,
    double speed = 1.1,
    int layers = 3,
    double angle = -10,
  }) {
    rotated(center, angle, () {
      const steps = 44;
      final startX = -w * 0.35;
      final endX = w * 1.35;
      final baseY = h * yFrac;
      for (var l = 0; l < layers; l++) {
        final offset = (l - (layers - 1) / 2) * thickness * 0.92;
        final path = Path();
        for (var i = 0; i <= steps; i++) {
          final f = i / steps;
          final x = startX + (endX - startX) * f;
          final y = baseY +
              offset +
              amp * math.sin(f * math.pi * 2.4 + t * speed + l * 0.55) +
              amp * 0.35 * math.cos(f * math.pi * 4.2 - t * speed * 0.7);
          i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
        }
        canvas.drawPath(
          path,
          Paint()
            ..color = colors[l % colors.length]
            ..style = PaintingStyle.stroke
            ..strokeWidth = thickness
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      }
    });
  }

  /// Sleek vertical audio waveform bars.
  void waveform(
    Rect area,
    Color color, {
    int bars = 28,
    double seed = 1,
    double grow = 1,
  }) {
    final step = area.width / bars;
    final barW = math.max(4.0, step * 0.56);
    final paint = fill(color);
    for (var i = 0; i < bars; i++) {
      final f = i / math.max(1, bars - 1);
      final env = math.sin(f * math.pi);
      final wave = 0.35 +
          0.35 * math.sin(t * 5.0 + i * 0.85 + seed) +
          0.3 * math.cos(t * 7.8 - i * 1.3 + seed * 2);
      final bh = math.max(barW, area.height * (0.14 + 0.86 * env * wave.abs().clamp(0, 1)) * grow);
      final x = area.left + i * step + (step - barW) / 2;
      roundRect(
        Rect.fromCenter(center: Offset(x + barW / 2, area.center.dy), width: barW, height: bh),
        barW / 2,
        paint.color,
      );
    }
  }

  /// Soft luminous radial glow for Audio Aura / Club scenes.
  void auraGlow(Offset c, double radius, Color color, {double alpha = 0.85}) {
    if (radius <= 0) return;
    canvas.drawCircle(
      c,
      radius,
      Paint()
        ..shader = ui.Gradient.radial(
          c,
          radius,
          [
            color.withValues(alpha: alpha),
            color.withValues(alpha: alpha * 0.45),
            color.withValues(alpha: 0),
          ],
          const [0.0, 0.52, 1.0],
        ),
    );
  }

  /// Subtle Wrapped editorial chrome bar at the top edge.
  void wrappedBar(String left, String right, Color color, {double y = 34}) {
    final pad = w * 0.06;
    final size = stacked ? 26.0 : 24.0;
    final lp = sceneText(left, SceneFont.label, size, color.withValues(alpha: 0.72));
    lp.paint(canvas, Offset(pad, y));
    final rp = sceneText(right, SceneFont.heavy, size, color.withValues(alpha: 0.85));
    rp.paint(canvas, Offset(w - pad - rp.width, y));
    canvas.drawLine(
      Offset(pad, y + size + 12),
      Offset(w - pad, y + size + 12),
      stroke(color.withValues(alpha: 0.22), 2),
    );
  }

  /// Runs [draw] scaled about [origin].
  void scaled(Offset origin, double sx, double sy, void Function() draw) {
    if (sx == 0 || sy == 0) return;
    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    canvas.scale(sx, sy);
    canvas.translate(-origin.dx, -origin.dy);
    draw();
    canvas.restore();
  }

  void rotated(Offset origin, double degrees, void Function() draw) {
    canvas.save();
    canvas.translate(origin.dx, origin.dy);
    canvas.rotate(degrees * math.pi / 180);
    canvas.translate(-origin.dx, -origin.dy);
    draw();
    canvas.restore();
  }

  /// A flower with soft petals, or a scalloped badge when [depth] is small.
  static Path flower(
    Offset c,
    double r, {
    int petals = 8,
    double depth = 0.12,
    double turn = 0,
  }) {
    final path = Path();
    const steps = 180;
    for (var i = 0; i <= steps; i++) {
      final a = i / steps * math.pi * 2;
      final rr = r * (1 - depth + depth * math.cos(petals * a));
      final p = c + Offset(math.cos(a + turn), math.sin(a + turn)) * rr;
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    return path..close();
  }

  static Path star(
    Offset c,
    double r, {
    int points = 12,
    double inner = 0.72,
    double turn = 0,
  }) {
    final path = Path();
    for (var i = 0; i < points * 2; i++) {
      final a = i / (points * 2) * math.pi * 2 + turn;
      final rr = i.isEven ? r : r * inner;
      final p = c + Offset(math.cos(a), math.sin(a)) * rr;
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    return path..close();
  }

  // ── Moving backdrops ──────────────────────────────────────────────────

  /// Rounded frames rushing out of [c], one color after another.
  void tunnel(Offset c, List<Color> colors, {double speed = 0.9, double turn = 6}) {
    final reach = math.sqrt(w * w + h * h);
    final k = t * speed;
    final whole = k.floor();
    final part = k - whole;
    const growth = 1.36;
    const start = 120.0;
    final rings = (math.log(reach * 1.5 / start) / math.log(growth)).ceil() + 1;
    for (var i = rings; i >= 0; i--) {
      final side = start * math.pow(growth, i + part);
      final color = colors[(i - whole) % colors.length];
      rotated(c, math.sin((i + part) * 0.35) * turn, () {
        roundRect(
          Rect.fromCenter(
            center: c,
            width: side * (w > h ? 1.25 : 1),
            height: side * (w > h ? 1 : 1.25),
          ),
          side * 0.26,
          color,
        );
      });
    }
  }

  /// Rays turning around [c].
  void sunburst(Offset c, Color color, {int rays = 14, double speed = 0.16}) {
    final reach = w + h;
    final path = Path();
    for (var i = 0; i < rays; i++) {
      final a0 = i / rays * math.pi * 2 + t * speed;
      final a1 = a0 + math.pi / rays;
      path
        ..moveTo(c.dx, c.dy)
        ..lineTo(c.dx + math.cos(a0) * reach, c.dy + math.sin(a0) * reach)
        ..lineTo(c.dx + math.cos(a1) * reach, c.dy + math.sin(a1) * reach)
        ..close();
    }
    canvas.drawPath(path, fill(color));
  }

  /// Bars bouncing like an equalizer, growing from the bottom edge, or from
  /// the top when [fromTop] is set.
  void equalizer(
    double tallest,
    List<Color> colors, {
    bool fromTop = false,
    double grow = 1,
  }) {
    final count = (w / 96).round();
    final step = w / count;
    for (var i = 0; i < count; i++) {
      final wobble = 0.5 +
          0.28 * math.sin(t * 5.2 + i * 1.7 + (fromTop ? 2 : 0)) +
          0.22 * math.sin(t * 8.1 + i * 0.9);
      final height = tallest * (0.25 + 0.75 * wobble.clamp(0, 1)) * grow;
      final x = i * step;
      final r = fromTop
          ? Rect.fromLTRB(x + 8, -60, x + step - 8, height)
          : Rect.fromLTRB(x + 8, h - height, x + step - 8, h + 60);
      roundRect(r, (step - 16) / 2, colors[i % colors.length]);
    }
  }

  /// Dots swelling in a wave.
  void halftone(Rect area, Color color, {double step = 64}) {
    final p = fill(color);
    for (var y = area.top; y <= area.bottom; y += step) {
      for (var x = area.left; x <= area.right; x += step) {
        final wave = 0.5 + 0.5 * math.sin(x * 0.006 + y * 0.008 - t * 2.4);
        canvas.drawCircle(Offset(x, y), step * 0.42 * wave, p);
      }
    }
  }

  /// Everything below a moving wave at [top].
  void wave(double top, Color color, {double swing = 26, double phase = 0}) {
    final path = Path()..moveTo(0, h + 10);
    const steps = 48;
    for (var i = 0; i <= steps; i++) {
      final x = w * i / steps;
      path.lineTo(
        x,
        top +
            swing * math.sin(x * 0.0058 + t * 1.5 + phase) +
            swing * 0.4 * math.sin(x * 0.013 - t * 1.1 + phase),
      );
    }
    path
      ..lineTo(w, h + 10)
      ..close();
    canvas.drawPath(path, fill(color));
  }

  void confetti(List<Color> colors, {int count = 70}) {
    final random = math.Random(7);
    for (var i = 0; i < count; i++) {
      final x0 = random.nextDouble() * w;
      final speed = 190 + random.nextDouble() * 260;
      final phase = random.nextDouble() * (h + 300);
      final spin = random.nextDouble() * 4 - 2;
      final big = 16 + random.nextDouble() * 24;
      final sway = random.nextDouble() * 6;
      final y = (phase + t * speed) % (h + 300) - 150;
      final x = x0 + math.sin(t * 1.6 + sway) * 46;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(t * spin + sway);
      canvas.scale(1, math.cos(t * 3 + sway).abs() * 0.8 + 0.2);
      final paint = fill(colors[i % colors.length]);
      if (i % 3 == 0) {
        canvas.drawCircle(Offset.zero, big * 0.6, paint);
      } else {
        canvas.drawRect(
          Rect.fromCenter(center: Offset.zero, width: big, height: big * 1.5),
          paint,
        );
      }
      canvas.restore();
    }
  }

  /// [text] repeated across the frame and scrolling sideways.
  void marquee(
    String text,
    double top,
    double height,
    Color color, {
    double speed = 120,
    SceneFont font = SceneFont.heavy,
    double left = 0,
    double? right,
  }) {
    if (text.isEmpty) return;
    final end = right ?? w;
    final tp = sceneText(text, font, height / font.height, color);
    final gap = height * 0.62;
    final unit = math.max(tp.width + gap, 40.0);
    final dot = fill(color);
    var x = left - ((t * speed) % unit) - (speed < 0 ? unit : 0);
    while (x < end) {
      tp.paint(canvas, Offset(x, top + (height - tp.height) / 2));
      canvas.drawCircle(
        Offset(x + tp.width + gap / 2, top + height * 0.54),
        height * 0.11,
        dot,
      );
      x += unit;
    }
  }

  // ── Text ──────────────────────────────────────────────────────────────

  /// Draws [text] as big as it fits in [box]. [field] makes it clickable in
  /// the editor. Returns where it landed.
  Rect text(
    String text,
    Rect box, {
    SceneFont font = SceneFont.heavy,
    required Color color,
    double max = 160,
    int lines = 1,
    double alignX = 0,
    double alignY = 0,
    double stretch = 1,
    TextEnter enter = TextEnter.rise,
    double p = 1,
    String? field,
    String? fitAs,
  }) {
    if (field != null && text.isEmpty) mark(field, box);
    if (text.isEmpty || box.width <= 0 || box.height <= 0) {
      return Rect.fromCenter(center: box.center, width: 0, height: 0);
    }
    final size = fitText(
      fitAs ?? text,
      font,
      box.width,
      box.height / stretch,
      max: max,
      lines: lines,
    );
    final tp = sceneText(
      text,
      font,
      size,
      color,
      maxWidth: box.width + 1,
      lines: lines,
      align: alignX < -0.3
          ? TextAlign.left
          : (alignX > 0.3 ? TextAlign.right : TextAlign.center),
    );
    final width = tp.width;
    final height = tp.height * stretch;
    final rect = Rect.fromLTWH(
      box.left + (box.width - width) * (alignX + 1) / 2,
      box.top + (box.height - height) * (alignY + 1) / 2,
      width,
      height,
    );
    if (field != null) mark(field, rect.inflate(14));
    if (enter != TextEnter.none && p <= 0) return rect;

    canvas.save();
    switch (enter) {
      case TextEnter.none:
        break;
      case TextEnter.rise:
        if (p < 1) {
          canvas.clipRect(Rect.fromLTRB(rect.left - 40, rect.top - height * 0.08,
              rect.right + 40, rect.bottom + height * 0.1));
          canvas.translate(0, height * 1.2 * (1 - p));
        }
      case TextEnter.stretch:
        canvas.translate(0, rect.bottom);
        canvas.scale(1, math.max(0.001, p));
        canvas.translate(0, -rect.bottom);
      case TextEnter.pop:
        canvas.translate(rect.center.dx, rect.center.dy);
        canvas.scale(math.max(0.001, p));
        canvas.translate(-rect.center.dx, -rect.center.dy);
      case TextEnter.slide:
        canvas.translate(-(rect.right + 40) * (1 - p), 0);
    }
    canvas.translate(rect.left, rect.top);
    if (stretch != 1) canvas.scale(1, stretch);
    tp.paint(canvas, Offset.zero);
    canvas.restore();
    return rect;
  }

  /// A number field counting up to its value.
  Rect number(
    String field,
    Rect box, {
    required Color color,
    double max = 420,
    double stretch = 1,
    double delay = 0.3,
    double length = 1.8,
    double alignX = 0,
    double alignY = 0,
    double from = 0,
    String suffix = '',
    TextEnter enter = TextEnter.stretch,
    double? p,
  }) {
    final raw = value(field);
    final n = SceneNumber.parse(raw);
    final done = n == null ? '$raw$suffix' : '${n.format(locale)}$suffix';
    final shown = n == null
        ? done
        : '${n.format(locale, from + (n.value - from) * out(delay, length))}'
            '$suffix';
    return text(
      shown,
      box,
      color: color,
      max: max,
      stretch: stretch,
      alignX: alignX,
      alignY: alignY,
      enter: enter,
      p: p ?? spring(delay - 0.1, 0.9),
      field: field,
      fitAs: done.length >= shown.length ? done : shown,
    );
  }

  /// Text on a rounded color, sized to the text. [box] caps how big it gets.
  Rect pill(
    String text,
    Rect box, {
    required Color color,
    Color? on,
    SceneFont font = SceneFont.label,
    double max = 46,
    double alignX = 0,
    double p = 1,
    String? field,
    double padX = 38,
    double padY = 18,
    int lines = 1,
  }) {
    if (text.isEmpty) {
      if (field != null) mark(field, box);
      return Rect.fromCenter(center: box.center, width: 0, height: 0);
    }
    final inner = Rect.fromLTRB(box.left + padX, box.top + padY,
        box.right - padX, box.bottom - padY);
    final size =
        fitText(text, font, inner.width, inner.height, max: max, lines: lines);
    final tp = sceneText(text, font, size, on ?? onColor(color),
        maxWidth: inner.width + 1, lines: lines, align: TextAlign.center);
    final bw = tp.width + padX * 2;
    final bh = tp.height + padY * 2;
    final r = Rect.fromLTWH(
      box.left + (box.width - bw) * (alignX + 1) / 2,
      box.center.dy - bh / 2,
      bw,
      bh,
    );
    if (field != null) mark(field, r);
    if (p <= 0) return r;
    scaled(r.center, p, p, () {
      roundRect(r, math.min(bh / 2, 60), color);
      tp.paint(canvas, Offset(r.left + padX, r.top + padY));
    });
    return r;
  }

  // ── Pictures ──────────────────────────────────────────────────────────

  /// Fills [r] with the picture in [field], cut to [clip] or to rounded
  /// corners. Until the user picks one, a drawn cover stands in.
  void photo(String field, Rect r, {Path? clip, double radius = 0}) {
    mark(field, r);
    canvas.save();
    if (clip != null) {
      canvas.clipPath(clip);
    } else {
      canvas.clipRRect(RRect.fromRectAndRadius(r, Radius.circular(radius)));
    }
    final path = value(field);
    final image = path.isEmpty ? null : picture(path);
    if (image != null) {
      drawCover(canvas, image, r);
    } else {
      _standIn(field, r);
    }
    canvas.restore();
  }

  bool hasPhoto(String field) => value(field).isNotEmpty;

  void _standIn(String field, Rect r) {
    var seed = 7;
    for (final u in field.codeUnits) {
      seed = (seed * 31 + u) & 0x7fffffff;
    }
    final colors = [palette.a, palette.b, palette.c, palette.ink];
    final shift = seed % colors.length;
    Color at(int i) => colors[(i + shift) % colors.length];
    final base = at(0);
    final accent = readable(base, [at(1), at(2), at(3)]);
    final third = readable(accent, [at(2), at(3), base]);
    canvas.drawRect(r, fill(base));
    final side = r.shortestSide;
    switch (seed % 4) {
      case 0:
        canvas.drawCircle(r.center, side * 0.42, fill(const Color(0xFF101010)));
        canvas.drawCircle(r.center, side * 0.32, stroke(accent.withValues(alpha: 0.35), side * 0.02));
        canvas.drawCircle(r.center, side * 0.18, fill(accent));
        canvas.drawCircle(r.center, side * 0.05, fill(base));
      case 1:
        canvas.drawRect(
          Rect.fromLTWH(r.left, r.top, r.width * 0.5, r.height),
          fill(accent),
        );
        canvas.drawCircle(
          Offset(r.center.dx, r.center.dy),
          side * 0.28,
          fill(third),
        );
        canvas.drawRect(
          Rect.fromLTWH(r.left, r.bottom - r.height * 0.16, r.width, r.height * 0.16),
          fill(const Color(0xFF101010)),
        );
      case 2:
        for (var i = 0; i < 6; i++) {
          if (i.isEven) continue;
          canvas.drawRect(
            Rect.fromLTWH(r.left, r.top + r.height * i / 6, r.width, r.height / 6),
            fill(accent),
          );
        }
        canvas.drawRect(
          Rect.fromCenter(center: r.center, width: side * 0.46, height: side * 0.46),
          fill(third),
        );
      default:
        auraGlow(r.topLeft + Offset(side * 0.25, side * 0.25), side * 0.7, accent, alpha: 0.9);
        auraGlow(r.bottomRight - Offset(side * 0.2, side * 0.2), side * 0.65, third, alpha: 0.85);
        canvas.drawRect(r.deflate(side * 0.12), stroke(onColor(base).withValues(alpha: 0.45), side * 0.025));
    }
  }

  /// Notes where [field] is on screen.
  void mark(String field, Rect r) {
    final out = hotspots;
    final base = _base;
    if (out == null || base == null) return;
    final m = base.multiplied(Matrix4.fromFloat64List(canvas.getTransform()));
    out[field] = MatrixUtils.transformRect(m, r);
  }
}

/// Draws [image] so it fills [r], cropping what hangs over.
void drawCover(ui.Canvas canvas, ui.Image image, Rect r, {Paint? paint}) {
  final iw = image.width.toDouble();
  final ih = image.height.toDouble();
  final k = math.max(r.width / iw, r.height / ih);
  final src = Rect.fromCenter(
    center: Offset(iw / 2, ih / 2),
    width: r.width / k,
    height: r.height / k,
  );
  canvas.drawImageRect(
      image, src, r, paint ?? (Paint()..filterQuality = FilterQuality.medium));
}

/// Draws [image] whole inside [r].
void drawContain(ui.Canvas canvas, ui.Image image, Rect r, {Paint? paint}) {
  final iw = image.width.toDouble();
  final ih = image.height.toDouble();
  final k = math.min(r.width / iw, r.height / ih);
  canvas.drawImageRect(
    image,
    Rect.fromLTWH(0, 0, iw, ih),
    Rect.fromCenter(center: r.center, width: iw * k, height: ih * k),
    paint ?? (Paint()..filterQuality = FilterQuality.medium),
  );
}
