import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../../../theme/luma_theme.dart';
import '../../game_tools/minecraft/data/skin_model.dart';
import '../logic/mc_textures.dart';
import '../logic/world_season.dart';
import 'pixel_kit.dart';

/// Where everything of a block chart goes: [headroom], then the plot from
/// the highest value down to zero, then [ground] below it.
class McChartLayout {
  const McChartLayout({
    required this.plotHeight,
    required this.headroom,
    required this.ground,
  });

  final double plotHeight;
  final double headroom;
  final double ground;

  double get zero => headroom + plotHeight;
  double get height => zero + ground;
}

/// The axes, tooltips and hover of a chart made of blocks. [scene] draws the
/// blocks; everything that changes under the pointer lies on top of it, so
/// moving the mouse never draws them again.
class McBlockChart extends StatelessWidget {
  const McBlockChart({
    super.key,
    required this.layout,
    required this.values,
    required this.format,
    required this.labels,
    required this.tooltips,
    required this.labelStep,
    required this.hoveredIndex,
    required this.onHover,
    required this.scene,
    this.overlay,
  });

  final McChartLayout layout;
  final List<Duration> values;
  final String Function(Duration value) format;
  final List<String> labels;
  final List<String> tooltips;
  final int labelStep;
  final int? hoveredIndex;
  final ValueChanged<int?> onHover;
  final CustomPainter scene;

  /// Laid over the sky, for a chart with nothing in it.
  final Widget? overlay;

  static const _axisWidth = 54.0;
  static const _labelWidth = 64.0;

  static double heightOf(List<Duration> values, int index, double plotHeight) {
    final max = values.fold(Duration.zero, (a, b) => b > a ? b : a);
    if (max <= Duration.zero || values[index] <= Duration.zero) return 0;
    return math.max(
      5,
      plotHeight * values[index].inSeconds / math.max(1, max.inSeconds),
    );
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final max = values.fold(Duration.zero, (a, b) => b > a ? b : a);
    final tickStyle = TextStyle(color: luma.textMuted, fontSize: 10.5);
    final ticks = max > Duration.zero
        ? [
            (0.0, format(max)),
            (0.5, format(Duration(seconds: max.inSeconds ~/ 2))),
            (1.0, '0m'),
          ]
        : [(1.0, '0m')];
    final count = values.length;
    final hovered = hoveredIndex;

    return SizedBox(
      height: layout.height + 24,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: _axisWidth,
            child: Stack(
              children: [
                for (final (at, label) in ticks)
                  Positioned(
                    top: layout.headroom + layout.plotHeight * at - 7,
                    left: 0,
                    right: 8,
                    child: Text(
                      label,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.fade,
                      textAlign: TextAlign.right,
                      style: tickStyle,
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                if (count == 0) return const SizedBox.shrink();
                final width = constraints.maxWidth;
                final slot = width / count;
                return MouseRegion(
                  onExit: (_) => onHover(null),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 0,
                        height: layout.height,
                        child: RepaintBoundary(
                          child: CustomPaint(painter: scene),
                        ),
                      ),
                      if (hovered != null && hovered < count)
                        Positioned(
                          left: slot * hovered,
                          width: slot,
                          top:
                              layout.zero -
                              heightOf(values, hovered, layout.plotHeight),
                          bottom: 24,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.18),
                              border: Border.all(
                                color: Colors.black.withValues(alpha: 0.75),
                                width: math.min(2, slot / 4),
                              ),
                            ),
                          ),
                        ),
                      if (overlay case final Widget overlay)
                        Positioned(
                          left: 0,
                          right: 0,
                          top: 0,
                          height: layout.zero,
                          child: Center(child: overlay),
                        ),
                      for (var i = 0; i < count; i++)
                        Positioned(
                          left: slot * i,
                          width: slot,
                          top: 0,
                          height: layout.height,
                          child: MouseRegion(
                            onEnter: (_) => onHover(i),
                            child: Tooltip(
                              message: tooltips[i],
                              waitDuration: const Duration(milliseconds: 120),
                              child: const SizedBox.expand(),
                            ),
                          ),
                        ),
                      for (var i = 0; i < count; i++)
                        if (count == 1 || labelStep <= 1 || i % labelStep == 0)
                          Positioned(
                            bottom: 0,
                            left: (slot * (i + 0.5) - _labelWidth / 2).clamp(
                              0.0,
                              math.max(0.0, width - _labelWidth),
                            ),
                            width: _labelWidth,
                            child: Text(
                              labels[i],
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.fade,
                              textAlign: TextAlign.center,
                              style: tickStyle.copyWith(
                                color: hovered == i
                                    ? luma.textPrimary
                                    : luma.textMuted,
                              ),
                            ),
                          ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Playtime per day as a piece of Minecraft: the longer the day, the higher
/// its ground. Each day has the season it was played in, the best one has
/// the diamonds, and the player stands on today.
class PlaytimeLandscapePainter extends CustomPainter {
  PlaytimeLandscapePainter({
    required this.layout,
    required this.days,
    required this.now,
    required this.pixel,
    required this.figure,
    required this.bestIndex,
  }) : super(repaint: McTextures.instance);

  final McChartLayout layout;
  final List<({DateTime day, Duration played})> days;
  final DateTime now;

  /// Logical pixels per pixel of a texture.
  final double pixel;
  final McSkin figure;
  final int? bestIndex;

  McTextures get _textures => McTextures.instance;
  final _paint = Paint()
    ..isAntiAlias = false
    ..filterQuality = FilterQuality.none;

  double _snap(double value) => (value / pixel).round() * pixel;

  static int _dayNumber(DateTime day) =>
      DateTime.utc(day.year, day.month, day.day).millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;

  @override
  void paint(Canvas canvas, Size size) {
    final frame = Offset.zero & size;
    final border = PixelBorder(
      pixel: pixel,
      line: const Color(0xFF0B0A10),
      light: Colors.black.withValues(alpha: 0.28),
      dark: Colors.white.withValues(alpha: 0.12),
    );
    final phase = SkyPhase.at(now);
    canvas
      ..save()
      ..clipPath(border.getOuterPath(frame), doAntiAlias: false);
    _paintSky(canvas, size, phase);
    canvas.saveLayer(
      frame,
      Paint()
        ..colorFilter = ColorFilter.mode(
          Color(phase.light),
          BlendMode.modulate,
        ),
    );
    _paintGround(canvas, size);
    canvas
      ..restore()
      ..restore();
    border.paint(canvas, frame);
  }

  void _box(Canvas canvas, double x, double y, double w, double h, Color c) =>
      canvas.drawRect(Rect.fromLTWH(x, y, w, h), _paint..color = c);

  void _paintSky(Canvas canvas, Size size, SkyPhase phase) {
    final p = pixel;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(0, layout.zero), [
          Color(phase.zenith),
          Color(phase.horizon),
        ]),
    );
    final night = phase == SkyPhase.night;
    if (night) {
      final stars = size.width ~/ 14;
      for (var i = 0; i < stars; i++) {
        final big = worldNoise(i, 4) > 0.85;
        _box(
          canvas,
          _snap(worldNoise(i, 1) * size.width),
          _snap(worldNoise(i, 2) * layout.zero * 0.85),
          big ? p * 2 : p,
          big ? p * 2 : p,
          Colors.white.withValues(alpha: 0.35 + worldNoise(i, 3) * 0.65),
        );
      }
    }

    final hours = now.hour + now.minute / 60;
    final travelled = night ? ((hours + 4) % 24) / 10 : (hours - 6) / 14;
    final disc = p * 18;
    final x = _snap(
      (size.width - disc) * (0.08 + 0.84 * travelled.clamp(0.0, 1.0)),
    );
    final rise = math.sin(travelled.clamp(0.0, 1.0) * math.pi);
    final y = _snap(layout.zero * 0.40 - rise * layout.zero * 0.32);
    for (var ring = 3; ring > 0; ring--) {
      final reach = p * 5 * ring;
      _box(
        canvas,
        x - reach,
        y - reach,
        disc + reach * 2,
        disc + reach * 2,
        (night ? const Color(0xFFBFD0FF) : const Color(0xFFFFF3B0)).withValues(
          alpha: night ? 0.04 : 0.10,
        ),
      );
    }
    if (night) {
      _box(canvas, x, y, disc, disc, const Color(0xFFDDE4F2));
      for (final (cx, cy, s) in const [
        (3, 4, 4),
        (10, 2, 3),
        (11, 9, 4),
        (5, 12, 3),
        (2, 9, 2),
      ]) {
        _box(
          canvas,
          x + cx * p,
          y + cy * p,
          s * p,
          s * p,
          const Color(0xFFB4BED6),
        );
      }
    } else {
      _box(canvas, x, y, disc, disc, const Color(0xFFFFE98A));
      _box(
        canvas,
        x + p * 2,
        y + p * 2,
        disc - p * 4,
        disc - p * 4,
        const Color(0xFFFFFBE0),
      );
    }

    final cloud = Colors.white.withValues(alpha: night ? 0.10 : 0.72);
    final spacing = p * 110;
    for (var i = 0; i * spacing < size.width + spacing; i++) {
      final left = _snap((i + worldNoise(i, 11) * 0.7 - 0.3) * spacing);
      final top = _snap(p * 8 + worldNoise(i, 12) * layout.zero * 0.42);
      final wide = p * 8 * (4 + (worldNoise(i, 13) * 4).floor());
      _box(canvas, left, top, wide, p * 8, cloud);
      _box(canvas, left + p * 8, top - p * 8, wide - p * 24, p * 8, cloud);
      _box(canvas, left - p * 16, top + p * 8, wide - p * 8, p * 8, cloud);
    }

    if (WorldSeason.at(now) == WorldSeason.winter) {
      final flakes = size.width ~/ 9;
      for (var i = 0; i < flakes; i++) {
        _box(
          canvas,
          _snap(worldNoise(i, 21) * size.width),
          _snap(worldNoise(i, 22) * layout.zero),
          p,
          p,
          Colors.white.withValues(alpha: 0.55 + worldNoise(i, 23) * 0.45),
        );
      }
    }

    for (final at in const [0.0, 0.5]) {
      final line = _snap(layout.headroom + layout.plotHeight * at);
      for (var dash = 0.0; dash < size.width; dash += p * 6) {
        _box(
          canvas,
          dash,
          line,
          p * 2,
          1,
          Colors.white.withValues(alpha: 0.30),
        );
      }
    }
  }

  void _block(
    Canvas canvas,
    ui.Image image,
    double x,
    double y,
    double side, {
    int? tint,
  }) {
    final paint = Paint()
      ..isAntiAlias = false
      ..filterQuality = FilterQuality.none;
    if (tint != null) {
      paint.colorFilter = ColorFilter.mode(Color(tint), BlendMode.modulate);
    }
    final frame = math.min(image.width, image.height).toDouble();
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, frame, frame),
      Rect.fromLTWH(x, y, side, side),
      paint,
    );
  }

  static const _commonOres = [
    (0.045, 'coal_ore'),
    (0.075, 'iron_ore'),
    (0.095, 'copper_ore'),
    (0.108, 'redstone_ore'),
    (0.118, 'gold_ore'),
    (0.128, 'lapis_ore'),
  ];

  String _rock(int row, int across, int column, {required bool best}) {
    if (row == 1) return 'dirt';
    if (row == 2 && worldNoise(across, row, 31) < 0.45) return 'dirt';
    final n = worldNoise(across + column * 7, row, 32);
    if (best && row >= 3 && (n < 0.34 || row == 3 && across.isEven)) {
      return 'diamond_ore';
    }
    for (final (below, ore) in _commonOres) {
      if (n < below) return ore;
    }
    return 'stone';
  }

  void _paintGround(Canvas canvas, Size size) {
    final count = days.length;
    if (count == 0) return;
    final slot = size.width / count;
    final full = pixel * 16;
    final small = slot < full;
    final side = small ? full / 2 : full;
    final values = [for (final d in days) d.played];
    final tops = [
      for (var i = 0; i < count; i++)
        _snap(
          layout.zero - McBlockChart.heightOf(values, i, layout.plotHeight),
        ),
    ];
    final floor = size.height - side;
    final today = _dayNumber(now);

    for (var i = 0; i < count; i++) {
      final left = _snap(slot * i);
      final right = i == count - 1 ? size.width : _snap(slot * (i + 1));
      final top = tops[i];
      final season = WorldSeason.at(days[i].day);
      final winter = season == WorldSeason.winter;
      final column = _dayNumber(days[i].day);
      final from = (left / side).floor();
      final to = (right / side).ceil();
      canvas
        ..save()
        ..clipRect(
          Rect.fromLTRB(left, 0, right, size.height),
          doAntiAlias: false,
        );
      for (var across = from; across < to; across++) {
        final x = across * side;
        for (var row = 0; top + row * side < floor; row++) {
          final y = top + row * side;
          if (row > 0) {
            _block(
              canvas,
              _textures.block(_rock(row, across, column, best: i == bestIndex)),
              x,
              y,
              side,
            );
          } else if (winter) {
            _block(canvas, _textures.block('grass_block_snow'), x, y, side);
          } else {
            _block(canvas, _textures.block('grass_block_side'), x, y, side);
            _block(
              canvas,
              _textures.block('grass_block_side_overlay'),
              x,
              y,
              side,
              tint: season.grass,
            );
          }
        }
        _block(canvas, _textures.block('bedrock'), x, floor, side);
        final standing = column == today;
        if (!small && !winter && !standing && x >= left && x + side <= right) {
          _plant(canvas, season, across, column, x, top - side, side);
        }
      }
      canvas
        ..drawRect(
          Rect.fromLTRB(left, top, right, size.height),
          Paint()
            ..shader = ui.Gradient.linear(
              Offset(0, top),
              Offset(0, size.height),
              [Colors.transparent, Colors.black.withValues(alpha: 0.38)],
            ),
        )
        ..restore();

      if (i > 0) {
        final higher = math.min(top, tops[i - 1]);
        final step = math.max(top, tops[i - 1]);
        if (step > higher) {
          final onLeft = top > tops[i - 1];
          _box(
            canvas,
            onLeft ? left - pixel * 2 : left,
            higher,
            pixel * 2,
            step - higher,
            onLeft
                ? Colors.black.withValues(alpha: 0.30)
                : Colors.white.withValues(alpha: 0.16),
          );
        }
        _box(
          canvas,
          left,
          step,
          1,
          floor - step,
          Colors.black.withValues(alpha: 0.28),
        );
      }
    }

    final standing = days.indexWhere((d) => _dayNumber(d.day) == today);
    if (standing >= 0) {
      final unit = small ? pixel / 2 : pixel;
      _paintFigure(
        canvas,
        _snap(
          (slot * (standing + 0.5) - unit * 8).clamp(
            pixel * 2,
            math.max(pixel * 2, size.width - unit * 16 - pixel * 2),
          ),
        ),
        tops[standing] - unit * 32,
        unit,
      );
    }
  }

  void _plant(
    Canvas canvas,
    WorldSeason season,
    int across,
    int column,
    double x,
    double y,
    double side,
  ) {
    final n = worldNoise(across, column, 41);
    if (n > 0.42) return;
    final flowers = switch (season) {
      WorldSeason.spring => const ['poppy', 'dandelion', 'red_tulip'],
      WorldSeason.summer => const ['cornflower', 'dandelion', 'poppy'],
      WorldSeason.autumn => const ['brown_mushroom', 'red_mushroom'],
      WorldSeason.winter => const <String>[],
    };
    if (n < 0.14 && flowers.isNotEmpty) {
      final pick =
          flowers[(n / 0.14 * flowers.length).floor() % flowers.length];
      _block(canvas, _textures.block(pick), x, y, side);
    } else {
      _block(
        canvas,
        _textures.block('short_grass'),
        x,
        y,
        side,
        tint: season.grass,
      );
    }
  }

  /// From the front: where a part goes, how wide it is, and its two layers.
  static const _parts = [
    (4, 20, 4, 12, 4, 20, 4, 36),
    (8, 20, 4, 12, 20, 52, 4, 52),
    (4, 8, 8, 12, 20, 20, 20, 36),
    (0, 8, 4, 12, 44, 20, 44, 36),
    (12, 8, 4, 12, 36, 52, 52, 52),
    (4, 0, 8, 8, 8, 8, 40, 8),
  ];

  void _paintFigure(Canvas canvas, double left, double top, double unit) {
    for (final (x, y, w, h, u, v, u2, v2) in _parts) {
      for (final (su, sv) in [(u, v), (u2, v2)]) {
        for (var dy = 0; dy < h; dy++) {
          for (var dx = 0; dx < w; dx++) {
            final argb = figure.at(su + dx, sv + dy);
            if (argb >>> 24 < 128) continue;
            _box(
              canvas,
              left + (x + dx) * unit,
              top + (y + dy) * unit,
              unit,
              unit,
              Color(argb),
            );
          }
        }
      }
    }
  }

  @override
  bool shouldRepaint(PlaytimeLandscapePainter old) =>
      old.pixel != pixel ||
      old.figure != figure ||
      old.bestIndex != bestIndex ||
      old.layout.height != layout.height ||
      old.now.hour != now.hour ||
      !_sameDays(old.days, days);

  static bool _sameDays(
    List<({DateTime day, Duration played})> a,
    List<({DateTime day, Duration played})> b,
  ) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// Playtime per hour, weekday or month as stacks of blocks in the accent
/// colour, with the highest one in gold.
class BlockStacksPainter extends CustomPainter {
  BlockStacksPainter({
    required this.layout,
    required this.values,
    required this.pixel,
    required this.accent,
    required this.well,
    required this.peakIndex,
  }) : super(repaint: McTextures.instance);

  final McChartLayout layout;
  final List<Duration> values;
  final double pixel;
  final Color accent;

  /// What the empty places behind the stacks are filled with.
  final Color well;
  final int? peakIndex;

  @override
  void paint(Canvas canvas, Size size) {
    final count = values.length;
    if (count == 0) return;
    double snap(double v) => (v / pixel).round() * pixel;
    final slot = size.width / count;
    final gap = math.max(pixel * 2, slot * 0.18);
    var side = pixel * 16;
    if (slot - gap < side) side /= 2;
    final blocks = ((slot - gap) / side).floor().clamp(0, 4);
    final wide = blocks == 0
        ? math.max(pixel, snap(slot - gap))
        : blocks * side;
    final flat = Paint()..isAntiAlias = false;

    for (var i = 0; i < count; i++) {
      final left = snap(slot * (i + 0.5) - wide / 2);
      final hole = Rect.fromLTRB(
        left,
        layout.headroom,
        left + wide,
        layout.zero,
      );
      canvas
        ..drawRect(hole, flat..color = well)
        ..drawRect(
          Rect.fromLTWH(hole.left, hole.top, wide, pixel),
          flat..color = Colors.black.withValues(alpha: 0.22),
        )
        ..drawRect(
          Rect.fromLTWH(hole.left, hole.top, pixel, hole.height),
          flat..color = Colors.black.withValues(alpha: 0.22),
        );

      final tall = McBlockChart.heightOf(values, i, layout.plotHeight);
      if (tall <= 0) continue;
      final top = snap(layout.zero - tall);
      final best = i == peakIndex;
      final image = McTextures.instance.block(
        best ? 'gold_block' : 'white_wool',
      );
      final paint = Paint()
        ..isAntiAlias = false
        ..filterQuality = FilterQuality.none;
      if (!best) {
        paint.colorFilter = ColorFilter.mode(accent, BlendMode.modulate);
      }
      final source = Rect.fromLTWH(
        0,
        0,
        image.width.toDouble(),
        image.width.toDouble(),
      );
      canvas
        ..save()
        ..clipRect(
          Rect.fromLTRB(left, top, left + wide, layout.zero),
          doAntiAlias: false,
        );
      for (var y = top; y < layout.zero; y += side) {
        for (var x = left; x < left + wide; x += side) {
          canvas.drawImageRect(
            image,
            source,
            Rect.fromLTWH(x, y, side, side),
            paint,
          );
        }
        canvas.drawRect(
          Rect.fromLTWH(left, y + side - pixel, wide, pixel),
          flat..color = Colors.black.withValues(alpha: 0.18),
        );
      }
      canvas
        ..drawRect(
          Rect.fromLTWH(left, top, wide, pixel),
          flat..color = Colors.white.withValues(alpha: 0.38),
        )
        ..drawRect(
          Rect.fromLTRB(left + wide - pixel, top, left + wide, layout.zero),
          flat..color = Colors.black.withValues(alpha: 0.25),
        )
        ..restore();
    }

    final stone = McTextures.instance.block('stone');
    final ledge = Paint()
      ..isAntiAlias = false
      ..filterQuality = FilterQuality.none;
    final scale = stone.width / 16;
    canvas.clipRect(Offset.zero & size, doAntiAlias: false);
    for (var x = 0.0; x < size.width; x += pixel * 16) {
      canvas.drawImageRect(
        stone,
        Rect.fromLTWH(0, 0, stone.width.toDouble(), 3 * scale),
        Rect.fromLTWH(x, layout.zero, pixel * 16, pixel * 3),
        ledge,
      );
    }
  }

  @override
  bool shouldRepaint(BlockStacksPainter old) =>
      old.pixel != pixel ||
      old.accent != accent ||
      old.well != well ||
      old.peakIndex != peakIndex ||
      old.layout.height != layout.height ||
      !_same(old.values, values);

  static bool _same(List<Duration> a, List<Duration> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
