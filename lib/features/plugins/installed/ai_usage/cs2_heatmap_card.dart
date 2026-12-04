import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cs2_dataset/cs2_dataset.dart';
import 'package:flutter/material.dart';

import '../../../../app/widgets.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../theme/luma_theme.dart';
import 'cs2_radar.dart';

enum Cs2HeatSide { both, t, ct }

/// The colours CS2 itself gives the two sides, used for movement lines and
/// the side split so they read the same as in game.
const cs2TColor = Color(0xFFF2A65A);
const cs2CtColor = Color(0xFF6EA8FE);

/// How far from a bombsite's radar label a player still counts as being on
/// that site, in world units.
const _siteRadius = 700.0;

/// Where players stood and walked on a map, painted over the map's radar
/// when the player has CS2 installed, or on its own otherwise.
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
  var _showHeat = true;
  var _showPaths = false;
  var _radarLoading = true;
  ui.Image? _radarImage;

  /// The part of the radar that has map on it, so the view can zoom past
  /// the empty margins every radar image carries.
  Rect? _radarCrop;
  Cs2Radar? _radar;
  ui.Image? _heatImage;
  _HeatGrid? _grid;
  _PathLayer? _paths;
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
      _radarCrop = null;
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
      _radarCrop = radar == null ? null : _cropOf(radar);
      _radarLoading = false;
    });
  }

  Future<void> _buildHeat() async {
    final token = ++_token;
    final grid = _HeatGrid.build(widget.heatmap, _side);
    final paths = _PathLayer.build(widget.heatmap, _side);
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
      _paths = paths;
    });
  }

  /// A square around the radar's visible pixels, with a little room left
  /// for the bombsite labels at the edges.
  static Rect? _cropOf(Cs2Radar radar) {
    var minX = radar.width, minY = radar.height, maxX = -1, maxY = -1;
    final rgba = radar.rgba;
    for (var y = 0; y < radar.height; y += 2) {
      for (var x = 0; x < radar.width; x += 2) {
        if (rgba[(y * radar.width + x) * 4 + 3] < 24) continue;
        if (x < minX) minX = x;
        if (x > maxX) maxX = x;
        if (y < minY) minY = y;
        if (y > maxY) maxY = y;
      }
    }
    if (maxX < 0) return null;
    final side = math.max(maxX - minX, maxY - minY) * 1.06 + 8;
    return Rect.fromCenter(
      center: Offset((minX + maxX) / 2, (minY + maxY) / 2),
      width: side,
      height: side,
    );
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
    final luma = context.luma;
    final heatmap = widget.heatmap;
    final grid = _grid;
    final hasData = heatmap != null && heatmap.samples > 0;
    final hasPaths = heatmap != null && heatmap.paths.isNotEmpty;

    final mapView = AspectRatio(
      aspectRatio: 1,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: LumaPalette.dark.rail,
            border: Border.all(color: luma.border),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(
                painter: _HeatmapPainter(
                  radar: _radar,
                  radarImage: _radarImage,
                  radarCrop: _radarCrop,
                  heat: _radarLoading || !_showHeat ? null : _heatImage,
                  grid: grid,
                  paths: _radarLoading || !_showPaths ? null : _paths,
                  side: _side,
                  mixedColor: luma.accent,
                  siteA: _percent(Cs2Outcome.a),
                  siteB: _percent(Cs2Outcome.b),
                  markerColor: luma.accent,
                  textStyle: Theme.of(context).textTheme.labelMedium!,
                ),
              ),
              if (widget.loading)
                Center(child: CircularProgressIndicator(color: luma.accent))
              else if (_radarLoading)
                const SizedBox.shrink()
              else if (!hasData || grid == null)
                Center(
                  child: Container(
                    margin: const EdgeInsets.all(24),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: LumaPalette.dark.surface.withValues(alpha: 0.9),
                      border: Border.all(color: LumaPalette.dark.border),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      hasData ? l.cs2DatasetHeatNoSide : l.cs2DatasetHeatNone,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: LumaPalette.dark.textPrimary),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    final panel = _SidePanel(
      side: _side,
      onSide: (side) {
        setState(() => _side = side);
        _buildHeat();
      },
      showHeat: _showHeat,
      showPaths: _showPaths,
      onHeat: (value) => setState(() => _showHeat = value),
      onPaths: (value) => setState(() => _showPaths = value),
      heatmap: hasData ? heatmap : null,
      grid: grid,
      paths: _paths,
      hasPaths: hasPaths,
      presence: hasData && _radar != null
          ? _Presence.of(heatmap, _radar!, _side)
          : null,
      noRadar: !_radarLoading && _radar == null,
    );

    return LumaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CardTitle(
            icon: Icons.map_outlined,
            title: l.cs2DatasetHeatmap,
            subtitle: l.cs2DatasetHeatmapHelp,
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 760) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [mapView, const SizedBox(height: 16), panel],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: mapView),
                  const SizedBox(width: 20),
                  SizedBox(width: 300, child: panel),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Icon badge, title and one line of help: the head every CS2 card shares.
class _CardTitle extends StatelessWidget {
  const _CardTitle({required this.icon, required this.title, this.subtitle});

  final IconData icon;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LumaIconBadge(icon: icon, color: luma.accent, size: 34),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (subtitle case final subtitle?) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(color: luma.textSecondary, fontSize: 12.5),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _SidePanel extends StatelessWidget {
  const _SidePanel({
    required this.side,
    required this.onSide,
    required this.showHeat,
    required this.showPaths,
    required this.onHeat,
    required this.onPaths,
    required this.heatmap,
    required this.grid,
    required this.paths,
    required this.hasPaths,
    required this.presence,
    required this.noRadar,
  });

  final Cs2HeatSide side;
  final ValueChanged<Cs2HeatSide> onSide;
  final bool showHeat;
  final bool showPaths;
  final ValueChanged<bool> onHeat;
  final ValueChanged<bool> onPaths;
  final Cs2Heatmap? heatmap;
  final _HeatGrid? grid;
  final _PathLayer? paths;
  final bool hasPaths;
  final _Presence? presence;
  final bool noRadar;

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final luma = context.luma;
    final number = MaterialLocalizations.of(context).formatDecimal;
    final small = TextStyle(color: luma.textMuted, fontSize: 12);
    final heatmap = this.heatmap;
    final grid = this.grid;
    final split = heatmap == null ? null : _sideSplit(heatmap);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LumaSegmentedTabs(
          tabs: [l.cs2DatasetHeatBoth, l.cs2DatasetHeatT, l.cs2DatasetHeatCt],
          selectedIndex: side.index,
          onSelect: (index) => onSide(Cs2HeatSide.values[index]),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _LayerToggle(
              icon: Icons.blur_on,
              label: l.cs2DatasetLayerHeat,
              selected: showHeat,
              onTap: () => onHeat(!showHeat),
            ),
            _LayerToggle(
              icon: Icons.timeline,
              label: l.cs2DatasetLayerPaths,
              selected: showPaths,
              onTap: () => onPaths(!showPaths),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          hasPaths ? l.cs2DatasetPathsHelp : l.cs2DatasetPathsNone,
          style: small,
        ),
        const SizedBox(height: 16),
        _PanelSection(
          children: [
            Text(
              heatmap != null && grid != null
                  ? l.cs2DatasetHeatSamples(number(grid.total), heatmap.replays)
                  : '',
              style: TextStyle(color: luma.textSecondary, fontSize: 12.5),
            ),
            if (paths case final paths? when paths.total > 0) ...[
              const SizedBox(height: 4),
              Text(
                l.cs2DatasetPathsMoves(number(paths.total)),
                style: TextStyle(color: luma.textSecondary, fontSize: 12.5),
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                Text(l.cs2DatasetHeatFewer, style: small),
                const SizedBox(width: 8),
                Expanded(
                  child: Container(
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
                ),
                const SizedBox(width: 8),
                Text(l.cs2DatasetHeatMore, style: small),
              ],
            ),
            if (showPaths && hasPaths) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 14,
                runSpacing: 6,
                children: [
                  if (side != Cs2HeatSide.ct)
                    _LegendLine(color: cs2TColor, label: l.cs2DatasetHeatT),
                  if (side == Cs2HeatSide.both)
                    _LegendLine(
                      color: luma.accent,
                      label: l.cs2DatasetPathsShared,
                    ),
                  if (side != Cs2HeatSide.t)
                    _LegendLine(color: cs2CtColor, label: l.cs2DatasetHeatCt),
                ],
              ),
            ],
          ],
        ),
        if (split != null && side == Cs2HeatSide.both) ...[
          const SizedBox(height: 12),
          _PanelSection(
            title: l.cs2DatasetSideSplit,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: SizedBox(
                  height: 8,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        flex: math.max(1, (split * 1000).round()),
                        child: const ColoredBox(color: cs2TColor),
                      ),
                      Expanded(
                        flex: math.max(1, ((1 - split) * 1000).round()),
                        child: const ColoredBox(color: cs2CtColor),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${l.cs2DatasetHeatT} ${(split * 100).round()}%',
                      style: small,
                    ),
                  ),
                  Text(
                    '${l.cs2DatasetHeatCt} ${((1 - split) * 100).round()}%',
                    style: small,
                  ),
                ],
              ),
            ],
          ),
        ],
        if (presence case final presence?) ...[
          const SizedBox(height: 12),
          _PanelSection(
            title: l.cs2DatasetPresence,
            children: [
              if (presence.a != null)
                _ShareBar(
                  label: l.cs2DatasetSiteA,
                  share: presence.a!,
                  color: luma.accent,
                ),
              if (presence.b != null)
                _ShareBar(
                  label: l.cs2DatasetSiteB,
                  share: presence.b!,
                  color: luma.warning,
                ),
              _ShareBar(
                label: l.cs2DatasetPresenceElsewhere,
                share: presence.elsewhere,
                color: luma.textMuted,
              ),
            ],
          ),
        ],
        if (noRadar) ...[
          const SizedBox(height: 12),
          Text(l.cs2DatasetHeatNoRadar, style: small),
        ],
      ],
    );
  }

  /// The T share of every position sample, for the side split bar.
  static double? _sideSplit(Cs2Heatmap heatmap) {
    var t = 0, ct = 0;
    for (final (_, _, ts, cts) in heatmap.entries) {
      t += ts;
      ct += cts;
    }
    return t + ct == 0 ? null : t / (t + ct);
  }
}

class _PanelSection extends StatelessWidget {
  const _PanelSection({this.title, required this.children});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: luma.background.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: luma.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title case final title?) ...[
            Text(
              title,
              style: TextStyle(
                color: luma.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
          ],
          ...children,
        ],
      ),
    );
  }
}

class _LayerToggle extends StatelessWidget {
  const _LayerToggle({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final color = selected ? luma.accent : luma.textSecondary;
    return Semantics(
      toggled: selected,
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? luma.accentSubtle : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: selected ? luma.accent : luma.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                selected ? Icons.check_rounded : icon,
                size: 16,
                color: color,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LegendLine extends StatelessWidget {
  const _LegendLine({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 18,
        height: 3,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
      const SizedBox(width: 6),
      Text(
        label,
        style: TextStyle(color: context.luma.textMuted, fontSize: 12),
      ),
    ],
  );
}

/// A labelled share bar, `share` from 0 to 1.
class _ShareBar extends StatelessWidget {
  const _ShareBar({
    required this.label,
    required this.share,
    required this.color,
  });

  final String label;
  final double share;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(color: luma.textSecondary, fontSize: 12.5),
                ),
              ),
              Text(
                '${(share * 100).round()}%',
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [ui.FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: share.clamp(0.0, 1.0),
              minHeight: 6,
              color: color,
              backgroundColor: luma.border,
            ),
          ),
        ],
      ),
    );
  }
}

/// How the chosen side's position samples split between the bombsites and
/// the rest of the map. Needs the radar, which is where the sites are.
class _Presence {
  const _Presence(this.a, this.b, this.elsewhere);

  final double? a;
  final double? b;
  final double elsewhere;

  static _Presence? of(Cs2Heatmap heatmap, Cs2Radar radar, Cs2HeatSide side) {
    final o = radar.overview;
    (double, double)? world((double, double)? at) => at == null
        ? null
        : (
            o.posX + at.$1 * radar.width * o.scale,
            o.posY - at.$2 * radar.height * o.scale,
          );
    final siteA = world(o.bombA);
    final siteB = world(o.bombB);
    if (siteA == null && siteB == null) return null;
    var a = 0, b = 0, total = 0;
    bool near((double, double)? site, double x, double y) =>
        site != null &&
        math.pow(site.$1 - x, 2) + math.pow(site.$2 - y, 2) <
            _siteRadius * _siteRadius;
    for (final (cx, cy, t, ct) in heatmap.entries) {
      final value = switch (side) {
        Cs2HeatSide.both => t + ct,
        Cs2HeatSide.t => t,
        Cs2HeatSide.ct => ct,
      };
      if (value == 0) continue;
      final x = (cx + 0.5) * cs2HeatCellSize;
      final y = (cy + 0.5) * cs2HeatCellSize;
      total += value;
      if (near(siteA, x, y)) {
        a += value;
      } else if (near(siteB, x, y)) {
        b += value;
      }
    }
    if (total == 0) return null;
    return _Presence(
      siteA == null ? null : a / total,
      siteB == null ? null : b / total,
      (total - a - b) / total,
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
      final alpha = (255 * (0.3 + 0.7 * level)).round();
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

/// Which side walked a path most: picks its line colour.
enum _Tone { t, shared, ct }

/// Every walked cell pair as world-space line segments between cell
/// centres, bucketed by how busy the path is and which side walked it, so
/// the painter draws a handful of [Path]s instead of thousands of lines.
class _PathLayer {
  _PathLayer(this.buckets, this.total);

  static const levels = 6;

  /// Keyed by `(tone, level)`, level 0 the quietest.
  final Map<(_Tone, int), Path> buckets;
  final int total;

  static _PathLayer? build(Cs2Heatmap? heatmap, Cs2HeatSide side) {
    if (heatmap == null || heatmap.paths.isEmpty) return null;
    final edges = <(int, int, int, int, int, _Tone)>[];
    var peak = 0;
    var total = 0;
    for (final (ax, ay, bx, by, t, ct) in heatmap.pathEntries) {
      final value = switch (side) {
        Cs2HeatSide.both => t + ct,
        Cs2HeatSide.t => t,
        Cs2HeatSide.ct => ct,
      };
      if (value <= 0) continue;
      final tone = switch (side) {
        Cs2HeatSide.t => _Tone.t,
        Cs2HeatSide.ct => _Tone.ct,
        Cs2HeatSide.both =>
          t / value > 0.7
              ? _Tone.t
              : t / value < 0.3
              ? _Tone.ct
              : _Tone.shared,
      };
      edges.add((ax, ay, bx, by, value, tone));
      peak = math.max(peak, value);
      total += value;
    }
    if (edges.isEmpty) return null;
    final scale = math.log(1 + peak);
    final buckets = <(_Tone, int), Path>{};
    const half = cs2HeatCellSize / 2;
    for (final (ax, ay, bx, by, value, tone) in edges) {
      final level = scale == 0 ? 1.0 : math.log(1 + value) / scale;
      final bucket = math.min(levels - 1, (level * levels).floor());
      (buckets[(tone, bucket)] ??= Path())
        ..moveTo(ax * cs2HeatCellSize + half, ay * cs2HeatCellSize + half)
        ..lineTo(bx * cs2HeatCellSize + half, by * cs2HeatCellSize + half);
    }
    return _PathLayer(buckets, total);
  }
}

class _HeatmapPainter extends CustomPainter {
  _HeatmapPainter({
    required this.radar,
    required this.radarCrop,
    required this.radarImage,
    required this.heat,
    required this.grid,
    required this.paths,
    required this.side,
    required this.mixedColor,
    required this.siteA,
    required this.siteB,
    required this.markerColor,
    required this.textStyle,
  });

  final Cs2Radar? radar;
  final Rect? radarCrop;
  final ui.Image? radarImage;
  final ui.Image? heat;
  final _HeatGrid? grid;
  final _PathLayer? paths;
  final Cs2HeatSide side;
  final Color mixedColor;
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
    final paths = this.paths;
    // Kept see-through so the radar's callouts and walls stay readable
    // under the heat; fainter still when the movement lines are on top.
    final heatOpacity = paths == null ? 0.62 : 0.42;
    canvas.clipRect(Offset.zero & size);
    if (radar != null && radarImage != null) {
      final crop =
          radarCrop ??
          Offset.zero & Size(radar.width.toDouble(), radar.height.toDouble());
      final fit = math.min(size.width / crop.width, size.height / crop.height);
      final center = size.center(Offset.zero);
      final dst = Rect.fromLTWH(
        center.dx - crop.center.dx * fit,
        center.dy - crop.center.dy * fit,
        radar.width * fit,
        radar.height * fit,
      );
      canvas.drawImageRect(
        radarImage,
        Offset.zero & Size(radar.width.toDouble(), radar.height.toDouble()),
        dst,
        Paint()..filterQuality = FilterQuality.medium,
      );
      canvas.drawRect(dst, Paint()..color = const Color(0x26000000));
      final o = radar.overview;
      final unit = fit / o.scale;
      if (heat != null && grid != null) {
        Offset toImage(double x, double y) => Offset(
          dst.left + (x - o.posX) * unit,
          dst.top + (o.posY - y) * unit,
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
          cs2HeatCellSize * unit,
          heatOpacity,
        );
      }
      if (paths != null) {
        _drawPaths(
          canvas,
          paths,
          dst,
          Offset(dst.left - o.posX * unit, dst.top + o.posY * unit),
          unit,
        );
      }
      _marker(canvas, dst, radar.overview.bombA, 'A', siteA);
      _marker(canvas, dst, radar.overview.bombB, 'B', siteB);
    } else if (grid != null) {
      final fit = math.min(size.width / grid.cols, size.height / grid.rows);
      final dst = Rect.fromCenter(
        center: size.center(Offset.zero),
        width: grid.cols * fit,
        height: grid.rows * fit,
      );
      if (heat != null) _drawHeat(canvas, heat, dst, fit, heatOpacity);
      if (paths != null) {
        final unit = fit / cs2HeatCellSize;
        _drawPaths(
          canvas,
          paths,
          dst,
          Offset(dst.left - grid.minX * fit, dst.top + (grid.maxY + 1) * fit),
          unit,
        );
      }
    }
  }

  /// [cellPixels] is how wide one heatmap cell is on screen.
  void _drawHeat(
    Canvas canvas,
    ui.Image heat,
    Rect dst,
    double cellPixels,
    double opacity,
  ) {
    final blur = (cellPixels * 0.75).clamp(0.8, 14.0);
    canvas.saveLayer(
      null,
      Paint()
        ..color = Color.fromRGBO(0, 0, 0, opacity)
        ..imageFilter = ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
    );
    canvas.drawImageRect(
      heat,
      Offset.zero & Size(heat.width.toDouble(), heat.height.toDouble()),
      dst,
      Paint()..filterQuality = FilterQuality.medium,
    );
    canvas.restore();
  }

  /// Draws the world-space [paths] with world point `(x, y)` landing on
  /// screen at `origin + (x, -y) * unit`. Line widths are in world units
  /// too, so they scale with the map.
  void _drawPaths(
    Canvas canvas,
    _PathLayer paths,
    Rect clip,
    Offset origin,
    double unit,
  ) {
    canvas.save();
    canvas.clipRect(clip);
    canvas.translate(origin.dx, origin.dy);
    canvas.scale(unit, -unit);
    final minWidth = 0.8 / unit;
    final ordered = paths.buckets.entries.toList()
      ..sort((a, b) => a.key.$2.compareTo(b.key.$2));
    for (final MapEntry(key: (tone, level), value: path) in ordered) {
      final strength = (level + 1) / _PathLayer.levels;
      final weight = strength * strength;
      final color = switch (tone) {
        _Tone.t => cs2TColor,
        _Tone.ct => cs2CtColor,
        _Tone.shared => mixedColor,
      };
      final width = math.max(
        minWidth,
        cs2HeatCellSize * (0.05 + 0.25 * weight),
      );
      if (level >= _PathLayer.levels - 2) {
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = width * 3
            ..color = color.withValues(alpha: 0.10 + 0.14 * weight)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, width * 0.9),
        );
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = width
          ..color = color.withValues(alpha: 0.07 + 0.83 * weight),
      );
    }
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
          color: LumaPalette.dark.textPrimary,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final box = Rect.fromCenter(
      center: center,
      width: label.width + 18,
      height: label.height + 10,
    );
    final shape = RRect.fromRectAndRadius(box, Radius.circular(box.height / 2));
    canvas.drawRRect(
      shape.shift(const Offset(0, 2)),
      Paint()
        ..color = const Color(0x66000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawRRect(
      shape,
      Paint()..color = LumaPalette.dark.rail.withValues(alpha: 0.88),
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
      old.radarCrop != radarCrop ||
      old.heat != heat ||
      old.paths != paths ||
      old.side != side ||
      old.mixedColor != mixedColor ||
      old.siteA != siteA ||
      old.siteB != siteB ||
      old.markerColor != markerColor;
}
