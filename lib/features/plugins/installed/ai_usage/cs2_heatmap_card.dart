import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cs2_dataset/cs2_dataset.dart';
import 'package:flutter/material.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../theme/luma_theme.dart';
import 'cs2_radar.dart';

enum Cs2HeatSide { both, t, ct }

/// Where players stood on a map, painted over the map's radar when the
/// player has CS2 installed, or on its own otherwise.
class Cs2HeatmapCard extends StatefulWidget {
  const Cs2HeatmapCard({
    super.key,
    required this.map,
    required this.heatmap,
    required this.loading,
    this.prediction,
    this.loadRadar = Cs2RadarSource.load,
  });

  final String map;
  final Cs2Heatmap? heatmap;
  final bool loading;

  /// When given, the bombsite markers carry this round's A and B odds.
  final Cs2Prediction? prediction;
  final Future<Cs2Radar?> Function(String map) loadRadar;

  @override
  State<Cs2HeatmapCard> createState() => _Cs2HeatmapCardState();
}

class _Cs2HeatmapCardState extends State<Cs2HeatmapCard> {
  var _side = Cs2HeatSide.both;
  var _radarLoading = true;
  ui.Image? _radarImage;
  Cs2Radar? _radar;
  ui.Image? _heatImage;
  _HeatGrid? _grid;
  var _token = 0;

  @override
  void initState() {
    super.initState();
    _loadRadar();
    _buildHeat();
  }

  @override
  void didUpdateWidget(Cs2HeatmapCard old) {
    super.didUpdateWidget(old);
    if (old.map != widget.map) _loadRadar();
    if (old.heatmap != widget.heatmap) _buildHeat();
  }

  @override
  void dispose() {
    _token++;
    _radarImage?.dispose();
    _heatImage?.dispose();
    super.dispose();
  }

  Future<void> _loadRadar() async {
    final map = widget.map;
    setState(() {
      _radarLoading = true;
      _radar = null;
      _radarImage?.dispose();
      _radarImage = null;
    });
    final radar = await widget.loadRadar(map);
    final image = radar == null
        ? null
        : await _imageFromPixels(radar.rgba, radar.width, radar.height);
    if (!mounted || widget.map != map) {
      image?.dispose();
      return;
    }
    setState(() {
      _radar = radar;
      _radarImage = image;
      _radarLoading = false;
    });
  }

  Future<void> _buildHeat() async {
    final token = ++_token;
    final grid = _HeatGrid.build(widget.heatmap, _side);
    final image = grid == null
        ? null
        : await _imageFromPixels(grid.rgba, grid.cols, grid.rows);
    if (!mounted || token != _token) {
      image?.dispose();
      return;
    }
    setState(() {
      _heatImage?.dispose();
      _heatImage = image;
      _grid = grid;
    });
  }

  static Future<ui.Image> _imageFromPixels(Uint8List rgba, int w, int h) {
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      rgba,
      w,
      h,
      ui.PixelFormat.rgba8888,
      completer.complete,
    );
    return completer.future;
  }

  String _percent(Cs2Outcome outcome) {
    final prediction = widget.prediction;
    if (prediction == null || prediction.sampleSize == 0) return '';
    final chance = prediction.counts[outcome.index] / prediction.sampleSize;
    return '${(chance * 100).round()}%';
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final theme = Theme.of(context);
    final heatmap = widget.heatmap;
    final grid = _grid;
    final hasData = heatmap != null && heatmap.samples > 0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                Text(l.cs2DatasetHeatmap, style: theme.textTheme.titleMedium),
                SegmentedButton<Cs2HeatSide>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(
                      value: Cs2HeatSide.both,
                      label: Text(l.cs2DatasetHeatBoth),
                    ),
                    ButtonSegment(
                      value: Cs2HeatSide.t,
                      label: Text(l.cs2DatasetHeatT),
                    ),
                    ButtonSegment(
                      value: Cs2HeatSide.ct,
                      label: Text(l.cs2DatasetHeatCt),
                    ),
                  ],
                  selected: {_side},
                  onSelectionChanged: (selection) {
                    setState(() => _side = selection.first);
                    _buildHeat();
                  },
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(l.cs2DatasetHeatmapHelp, style: theme.textTheme.bodySmall),
            const SizedBox(height: 12),
            AspectRatio(
              aspectRatio: 1,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: ColoredBox(
                  color: LumaPalette.dark.rail,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CustomPaint(
                        painter: _HeatmapPainter(
                          radar: _radar,
                          radarImage: _radarImage,
                          heat: _radarLoading ? null : _heatImage,
                          grid: grid,
                          siteA: _percent(Cs2Outcome.a),
                          siteB: _percent(Cs2Outcome.b),
                          markerColor: theme.colorScheme.primary,
                          textStyle: theme.textTheme.labelMedium!,
                        ),
                      ),
                      if (widget.loading)
                        const Center(child: CircularProgressIndicator())
                      else if (_radarLoading)
                        const SizedBox.shrink()
                      else if (!hasData || grid == null)
                        Center(
                          child: Container(
                            margin: const EdgeInsets.all(24),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.6),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              hasData
                                  ? l.cs2DatasetHeatNoSide
                                  : l.cs2DatasetHeatNone,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    hasData && grid != null
                        ? l.cs2DatasetHeatSamples(
                            MaterialLocalizations.of(
                              context,
                            ).formatDecimal(grid.total),
                            heatmap.replays,
                          )
                        : '',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                Text(l.cs2DatasetHeatFewer, style: theme.textTheme.bodySmall),
                const SizedBox(width: 6),
                Container(
                  width: 72,
                  height: 8,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(4),
                    gradient: LinearGradient(
                      colors: [
                        for (final c in _ramp)
                          Color.fromARGB(255, c[0], c[1], c[2]),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Text(l.cs2DatasetHeatMore, style: theme.textTheme.bodySmall),
              ],
            ),
            if (!_radarLoading && _radar == null) ...[
              const SizedBox(height: 6),
              Text(l.cs2DatasetHeatNoRadar, style: theme.textTheme.bodySmall),
            ],
          ],
        ),
      ),
    );
  }
}

const _ramp = [
  [59, 47, 115],
  [138, 126, 224],
  [240, 138, 93],
  [255, 227, 138],
];

/// The heatmap as one pixel per cell, two empty cells of padding around it
/// so the smoothed edges fade out instead of stopping hard.
class _HeatGrid {
  _HeatGrid(this.minX, this.maxY, this.cols, this.rows, this.rgba, this.total);

  static const pad = 2;

  final int minX;
  final int maxY;
  final int cols;
  final int rows;
  final Uint8List rgba;
  final int total;

  static _HeatGrid? build(Cs2Heatmap? heatmap, Cs2HeatSide side) {
    if (heatmap == null) return null;
    final cells = <(int, int, int)>[];
    var minX = 1 << 30, maxX = -(1 << 30), minY = 1 << 30, maxY = -(1 << 30);
    var peak = 0;
    var total = 0;
    for (final (cx, cy, t, ct) in heatmap.entries) {
      final value = switch (side) {
        Cs2HeatSide.both => t + ct,
        Cs2HeatSide.t => t,
        Cs2HeatSide.ct => ct,
      };
      if (value <= 0) continue;
      cells.add((cx, cy, value));
      minX = math.min(minX, cx);
      maxX = math.max(maxX, cx);
      minY = math.min(minY, cy);
      maxY = math.max(maxY, cy);
      peak = math.max(peak, value);
      total += value;
    }
    if (cells.isEmpty) return null;
    final cols = maxX - minX + 1 + pad * 2;
    final rows = maxY - minY + 1 + pad * 2;
    final rgba = Uint8List(cols * rows * 4);
    final scale = math.log(1 + peak);
    for (final (cx, cy, value) in cells) {
      final level = scale == 0 ? 1.0 : math.log(1 + value) / scale;
      final color = _heatColor(level);
      final x = cx - minX + pad;
      final y = maxY - cy + pad;
      final at = (y * cols + x) * 4;
      final alpha = (255 * (0.45 + 0.55 * level)).round();
      rgba[at] = color[0] * alpha ~/ 255;
      rgba[at + 1] = color[1] * alpha ~/ 255;
      rgba[at + 2] = color[2] * alpha ~/ 255;
      rgba[at + 3] = alpha;
    }
    return _HeatGrid(minX - pad, maxY + pad, cols, rows, rgba, total);
  }

  static List<int> _heatColor(double level) {
    final scaled = level.clamp(0.0, 0.9999) * (_ramp.length - 1);
    final index = scaled.floor();
    final mix = scaled - index;
    final from = _ramp[index];
    final to = _ramp[index + 1];
    return [
      for (var i = 0; i < 3; i++) (from[i] + (to[i] - from[i]) * mix).round(),
    ];
  }
}

class _HeatmapPainter extends CustomPainter {
  _HeatmapPainter({
    required this.radar,
    required this.radarImage,
    required this.heat,
    required this.grid,
    required this.siteA,
    required this.siteB,
    required this.markerColor,
    required this.textStyle,
  });

  final Cs2Radar? radar;
  final ui.Image? radarImage;
  final ui.Image? heat;
  final _HeatGrid? grid;
  final String siteA;
  final String siteB;
  final Color markerColor;
  final TextStyle textStyle;

  @override
  void paint(Canvas canvas, Size size) {
    final radar = this.radar;
    final radarImage = this.radarImage;
    final heat = this.heat;
    final grid = this.grid;
    if (radar != null && radarImage != null) {
      final fit = math.min(
        size.width / radar.width,
        size.height / radar.height,
      );
      final dst = Rect.fromCenter(
        center: size.center(Offset.zero),
        width: radar.width * fit,
        height: radar.height * fit,
      );
      canvas.drawImageRect(
        radarImage,
        Offset.zero & Size(radar.width.toDouble(), radar.height.toDouble()),
        dst,
        Paint()..filterQuality = FilterQuality.medium,
      );
      canvas.drawRect(dst, Paint()..color = const Color(0x55000000));
      if (heat != null && grid != null) {
        final o = radar.overview;
        Offset toImage(double x, double y) => Offset(
          dst.left + (x - o.posX) / o.scale * fit,
          dst.top + (o.posY - y) / o.scale * fit,
        );
        final topLeft = toImage(
          (grid.minX * cs2HeatCellSize).toDouble(),
          ((grid.maxY + 1) * cs2HeatCellSize).toDouble(),
        );
        final bottomRight = toImage(
          ((grid.minX + grid.cols) * cs2HeatCellSize).toDouble(),
          ((grid.maxY + 1 - grid.rows) * cs2HeatCellSize).toDouble(),
        );
        _drawHeat(
          canvas,
          heat,
          Rect.fromPoints(topLeft, bottomRight),
          cs2HeatCellSize / o.scale * fit,
        );
      }
      _marker(canvas, dst, radar.overview.bombA, 'A', siteA);
      _marker(canvas, dst, radar.overview.bombB, 'B', siteB);
    } else if (heat != null && grid != null) {
      final fit = math.min(size.width / grid.cols, size.height / grid.rows);
      final dst = Rect.fromCenter(
        center: size.center(Offset.zero),
        width: grid.cols * fit,
        height: grid.rows * fit,
      );
      _drawHeat(canvas, heat, dst, fit);
    }
  }

  /// [cellPixels] is how wide one heatmap cell is on screen.
  void _drawHeat(Canvas canvas, ui.Image heat, Rect dst, double cellPixels) {
    final blur = (cellPixels * 0.45).clamp(0.5, 8.0);
    canvas.saveLayer(
      null,
      Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
    );
    canvas.drawImageRect(
      heat,
      Offset.zero & Size(heat.width.toDouble(), heat.height.toDouble()),
      dst,
      Paint()..filterQuality = FilterQuality.medium,
    );
    canvas.restore();
  }

  void _marker(
    Canvas canvas,
    Rect dst,
    (double, double)? at,
    String site,
    String percent,
  ) {
    if (at == null) return;
    final center = Offset(
      dst.left + at.$1 * dst.width,
      dst.top + at.$2 * dst.height,
    );
    final label = TextPainter(
      text: TextSpan(
        text: percent.isEmpty ? site : '$site  $percent',
        style: textStyle.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final box = Rect.fromCenter(
      center: center,
      width: label.width + 16,
      height: label.height + 8,
    );
    final shape = RRect.fromRectAndRadius(box, Radius.circular(box.height / 2));
    canvas.drawRRect(
      shape,
      Paint()..color = LumaPalette.dark.rail.withValues(alpha: 0.8),
    );
    canvas.drawRRect(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = markerColor,
    );
    label.paint(canvas, box.center - Offset(label.width / 2, label.height / 2));
    label.dispose();
  }

  @override
  bool shouldRepaint(_HeatmapPainter old) =>
      old.radarImage != radarImage ||
      old.heat != heat ||
      old.siteA != siteA ||
      old.siteB != siteB ||
      old.markerColor != markerColor;
}
