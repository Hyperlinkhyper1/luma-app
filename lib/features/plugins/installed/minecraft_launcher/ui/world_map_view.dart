import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/minecraft_launcher_database.dart';
import '../logic/world_level.dart';
import '../logic/world_map/map_colors.dart';
import '../logic/world_map/region_painter.dart';
import '../logic/world_map/world_map.dart';
import '../logic/world_reader.dart';
import 'instance_actions.dart';
import 'launcher_kit.dart';

String dimensionLabel(L t, String id) => switch (id) {
  WorldDimension.overworld => t.mcWorldOverworld,
  WorldDimension.nether => t.mcOreNether,
  WorldDimension.end => t.mcWorldTheEnd,
  _ => () {
    final name = id.split(RegExp('[:/]')).last.replaceAll('_', ' ').trim();
    return name.isEmpty ? id : name[0].toUpperCase() + name.substring(1);
  }(),
};

/// A world from above: drag to look around, scroll to zoom. Only the pieces in
/// view are read, nearest to the middle first.
class WorldMapView extends StatefulWidget {
  const WorldMapView({
    super.key,
    required this.instance,
    required this.world,
    this.level,
  });

  final McInstance instance;
  final McWorldInfo world;

  /// Where the spawn and the player are, null while that is still being read.
  final WorldLevel? level;

  @override
  State<WorldMapView> createState() => _WorldMapViewState();
}

/// The pictures of one region by how much smaller they are.
class _Tile {
  final images = <int, ui.Image>{};
  final failed = <int>{};
  int used = 0;

  void dispose() {
    for (final image in images.values) {
      image.dispose();
    }
  }
}

class _WorldMapViewState extends State<WorldMapView> {
  static const _minScale = 1 / 32;
  static const _maxScale = 12.0;
  static const _maxBytes = 192 * 1024 * 1024;

  List<WorldDimension>? _dimensions;
  WorldDimension? _dimension;
  MapColors? _colors;
  String? _cache;
  String? _error;

  final _tiles = <(int, int), _Tile>{};
  final _busy = <(int, int)>{};
  int _generation = 0;
  int _clock = 0;

  Offset _centre = Offset.zero;
  double _scale = 1;
  double _scaleAtStart = 1;
  Size _size = Size.zero;
  double _pixelRatio = 1;
  final _pointer = ValueNotifier<Offset?>(null);
  bool _waiting = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(WorldMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.level == null && widget.level != null) _goHome();
  }

  @override
  void dispose() {
    _generation++;
    _clearTiles();
    _pointer.dispose();
    super.dispose();
  }

  void _clearTiles() {
    for (final tile in _tiles.values) {
      tile.dispose();
    }
    _tiles.clear();
    _busy.clear();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    try {
      final file = await WorldLevelFile.of(
        widget.instance.id,
        widget.world.folderName,
      );
      final cache = await WorldReader.mapFolder(
        widget.instance.id,
        widget.world.folderName,
      );
      final (dimensions, colors) = await (
        WorldMap.dimensions(file.world.path),
        MapColors.load(),
      ).wait;
      if (!mounted || generation != _generation) return;
      final before = _dimension;
      setState(() {
        _clearTiles();
        _error = null;
        _dimensions = dimensions;
        _colors = colors;
        _cache = cache.path;
        _dimension =
            dimensions.where((d) => d.id == before?.id).firstOrNull ??
            dimensions.firstOrNull;
      });
      if (before == null) _goHome();
    } catch (e) {
      if (mounted && generation == _generation) setState(() => _error = '$e');
    }
  }

  /// Opens where the player is, or at the spawn.
  void _goHome() {
    final level = widget.level;
    for (final spot in [level?.player, level?.spawn]) {
      if (spot != null && _goTo(spot)) return;
    }
    _goToTerrain();
  }

  bool _goTo(WorldSpot spot) {
    final dimension = _dimensions
        ?.where((d) => d.id == spot.dimension)
        .firstOrNull;
    if (dimension == null) return false;
    setState(() {
      _show(dimension);
      _centre = Offset(spot.x + 0.5, spot.z + 0.5);
      if (_scale < 0.5) _scale = 1;
    });
    return true;
  }

  void _goToTerrain() {
    final dimension = _dimension;
    if (dimension == null) return;
    // The fullest piece is most likely where something was built.
    final region = dimension.regions.values.reduce(
      (a, b) => b.size > a.size ? b : a,
    );
    setState(
      () => _centre =
          Offset(region.x + 0.5, region.z + 0.5) * kRegionSize.toDouble(),
    );
  }

  void _show(WorldDimension dimension) {
    if (identical(dimension, _dimension)) return;
    _generation++;
    _clearTiles();
    _dimension = dimension;
  }

  void _pick(WorldDimension dimension) {
    if (identical(dimension, _dimension)) return;
    setState(() => _show(dimension));
    final level = widget.level;
    for (final spot in [level?.player, level?.spawn]) {
      if (spot?.dimension == dimension.id && _goTo(spot!)) return;
    }
    _goToTerrain();
  }

  Offset _toBlock(Offset at) =>
      _centre + (at - _size.center(Offset.zero)) / _scale;

  void _zoom(double factor, [Offset? around]) {
    final at = around ?? _size.center(Offset.zero);
    final block = _toBlock(at);
    setState(() {
      _scale = (_scale * factor).clamp(_minScale, _maxScale);
      _centre = block - (at - _size.center(Offset.zero)) / _scale;
    });
  }

  int get _shrink {
    final perBlock = _scale * _pixelRatio;
    return perBlock > 0.3
        ? 1
        : perBlock > 0.075
        ? 4
        : 16;
  }

  List<MapRegion> _inView() {
    final dimension = _dimension;
    if (dimension == null || _size.isEmpty) return const [];
    final a = _toBlock(Offset.zero) / kRegionSize.toDouble();
    final b = _toBlock(_size.bottomRight(Offset.zero)) / kRegionSize.toDouble();
    final middle = _centre / kRegionSize.toDouble();
    double away(MapRegion r) =>
        (Offset(r.x + 0.5, r.z + 0.5) - middle).distanceSquared;
    return [
      for (final r in dimension.regions.values)
        if (r.x >= a.dx.floor() &&
            r.x <= b.dx.floor() &&
            r.z >= a.dy.floor() &&
            r.z <= b.dy.floor())
          r,
    ]..sort((a, b) => away(a).compareTo(away(b)));
  }

  /// Starts on the nearest pieces that are missing. Called after each frame, so
  /// whatever was moved out of view in the meantime is never begun.
  void _fill() {
    if (!mounted) return;
    final dimension = _dimension, colors = _colors, cache = _cache;
    if (dimension == null || colors == null || cache == null) return;
    final shrink = _shrink;
    var waiting = false;
    _clock++;
    for (final region in _inView()) {
      final key = (region.x, region.z);
      final tile = _tiles[key] ??= _Tile();
      tile.used = _clock;
      if (tile.images.containsKey(shrink) || tile.failed.contains(shrink)) {
        continue;
      }
      waiting = true;
      if (_busy.length >= WorldMap.workers) break;
      if (_busy.add(key)) {
        unawaited(_draw(dimension, region, colors, cache, shrink));
      }
    }
    if (waiting != _waiting) setState(() => _waiting = waiting);
    _forget();
  }

  Future<void> _draw(
    WorldDimension dimension,
    MapRegion region,
    MapColors colors,
    String cache,
    int shrink,
  ) async {
    final generation = _generation;
    final key = (region.x, region.z);
    ui.Image? image;
    try {
      final pixels = await WorldMap.tile(
        dimension: dimension,
        region: region,
        colors: colors,
        cache:
            '$cache${Platform.pathSeparator}'
            '${dimension.id.replaceAll(RegExp('[^a-z0-9_.-]'), '+')}',
        shrink: shrink,
      );
      image = await _picture(pixels, kRegionSize ~/ shrink);
    } catch (e) {
      debugPrint('World map piece ${region.x}, ${region.z} failed: $e');
    }
    if (!mounted || generation != _generation) {
      image?.dispose();
      return;
    }
    setState(() {
      _busy.remove(key);
      final tile = _tiles[key] ??= _Tile();
      if (image == null) {
        tile.failed.add(shrink);
      } else {
        tile.images[shrink]?.dispose();
        tile.images[shrink] = image;
      }
    });
  }

  static Future<ui.Image> _picture(Uint8List pixels, int side) {
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      pixels,
      side,
      side,
      ui.PixelFormat.rgba8888,
      done.complete,
    );
    return done.future;
  }

  /// Lets go of the pieces seen longest ago once they take too much memory.
  void _forget() {
    int size(_Tile tile) => tile.images.values.fold(
      0,
      (sum, image) => sum + image.width * image.height * 4,
    );
    var total = _tiles.values.fold(0, (sum, tile) => sum + size(tile));
    if (total <= _maxBytes) return;
    final old = [
      for (final entry in _tiles.entries)
        if (entry.value.used != _clock) entry,
    ]..sort((a, b) => a.value.used.compareTo(b.value.used));
    for (final entry in old) {
      if (total <= _maxBytes) return;
      total -= size(entry.value);
      _tiles.remove(entry.key);
      entry.value.dispose();
    }
  }

  void _onSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent && event is! PointerScaleEvent) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (event) {
      if (event is PointerScrollEvent) {
        _zoom(math.exp(-event.scrollDelta.dy / 400), event.localPosition);
      } else if (event is PointerScaleEvent) {
        _zoom(event.scale, event.localPosition);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final dimensions = _dimensions;
    if (_error != null) {
      return LumaEmptyState(
        icon: Icons.error_outline_rounded,
        title: t.mcLauncherCouldNotReadWorlds,
        subtitle: _error,
      );
    }
    if (dimensions == null) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2.4));
    }
    final dimension = _dimension;
    if (dimension == null) {
      return LumaEmptyState(
        icon: Icons.map_outlined,
        title: t.mcWorldMapEmpty,
        subtitle: t.mcWorldMapEmptyHint,
      );
    }
    _pixelRatio = MediaQuery.devicePixelRatioOf(context);
    WidgetsBinding.instance.addPostFrameCallback((_) => _fill());
    final level = widget.level;
    final here = [
      if (level?.spawn case final spot? when spot.dimension == dimension.id)
        _Marker(spot, t.mcWorldMapSpawn, Icons.flag_rounded, luma.danger),
      if (level?.player case final spot? when spot.dimension == dimension.id)
        _Marker(spot, t.mcWorldMapYou, Icons.person_rounded, luma.accent),
    ];
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: ColoredBox(
        color: luma.surface,
        child: LayoutBuilder(
          builder: (context, constraints) {
            _size = constraints.biggest;
            return Stack(
              children: [
                Positioned.fill(child: _canvas()),
                for (final marker in here) _pin(marker, luma),
                Positioned(
                  left: 12,
                  top: 12,
                  right: 64,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (dimensions.length > 1 ||
                          dimension.id != WorldDimension.overworld)
                        for (final each in dimensions)
                          _Plate(
                            padding: EdgeInsets.zero,
                            child: McChip(
                              label: dimensionLabel(t, each.id),
                              selected: identical(each, dimension),
                              onTap: () => _pick(each),
                            ),
                          ),
                    ],
                  ),
                ),
                Positioned(right: 12, top: 12, child: _buttons(t, level)),
                Positioned(left: 12, bottom: 12, child: _footer(t, luma)),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _canvas() => Listener(
    onPointerSignal: _onSignal,
    child: MouseRegion(
      cursor: SystemMouseCursors.grab,
      onHover: (event) => _pointer.value = event.localPosition,
      onExit: (_) => _pointer.value = null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onScaleStart: (_) => _scaleAtStart = _scale,
        onScaleUpdate: (details) {
          setState(() => _centre -= details.focalPointDelta / _scale);
          if (details.scale != 1) {
            _zoom(
              _scaleAtStart * details.scale / _scale,
              details.localFocalPoint,
            );
          }
        },
        child: CustomPaint(
          size: Size.infinite,
          painter: _MapPainter(
            tiles: {
              for (final region in _inView())
                if (_tiles[(region.x, region.z)] case final tile?)
                  if (tile.images.isNotEmpty)
                    (region.x, region.z):
                        tile.images[_shrink] ??
                        tile.images[tile.images.keys.reduce(math.min)]!,
            },
            centre: _centre,
            scale: _scale,
          ),
        ),
      ),
    ),
  );

  Widget _pin(_Marker marker, LumaPalette luma) {
    final at =
        (Offset(marker.spot.x + 0.5, marker.spot.z + 0.5) - _centre) * _scale +
        _size.center(Offset.zero);
    return Positioned(
      left: at.dx - 14,
      top: at.dy - 14,
      child: Tooltip(
        message:
            '${marker.label} · ${marker.spot.x} ${marker.spot.y} ${marker.spot.z}',
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: marker.color,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2),
            boxShadow: const [
              BoxShadow(color: Color(0x66000000), blurRadius: 6),
            ],
          ),
          child: Icon(marker.icon, size: 16, color: Colors.white),
        ),
      ),
    );
  }

  Widget _buttons(L t, WorldLevel? level) {
    final player = level?.player;
    final spawn = level?.spawn;
    bool known(WorldSpot spot) =>
        _dimensions!.any((d) => d.id == spot.dimension);
    return Column(
      children: [
        for (final (icon, label, action) in [
          (Icons.add_rounded, t.schemViewerZoomIn, () => _zoom(1.6)),
          (Icons.remove_rounded, t.schemViewerZoomOut, () => _zoom(1 / 1.6)),
          if (player != null && known(player))
            (
              Icons.person_pin_circle_rounded,
              t.mcWorldMapGoYou,
              () => _goTo(player),
            ),
          if (spawn != null && known(spawn))
            (Icons.flag_rounded, t.mcWorldMapGoSpawn, () => _goTo(spawn)),
          (Icons.refresh_rounded, t.commonRefresh, () => _load()),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: McRoundIconButton(icon: icon, tooltip: label, onTap: action),
          ),
      ],
    );
  }

  Widget _footer(L t, LumaPalette luma) {
    final style = TextStyle(color: luma.textSecondary, fontSize: 12.5);
    return _Plate(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ValueListenableBuilder(
            valueListenable: _pointer,
            builder: (context, at, _) {
              final block = at == null ? _centre : _toBlock(at);
              return Text(
                'X ${block.dx.floor()}  Z ${block.dy.floor()}',
                style: style,
              );
            },
          ),
          if (_waiting) ...[
            const SizedBox(width: 12),
            const SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(strokeWidth: 1.8),
            ),
            const SizedBox(width: 8),
            Text(t.mcWorldMapDrawing, style: style),
          ],
        ],
      ),
    );
  }
}

class _Marker {
  const _Marker(this.spot, this.label, this.icon, this.color);
  final WorldSpot spot;
  final String label;
  final IconData icon;
  final Color color;
}

/// Keeps text readable on top of the map.
class _Plate extends StatelessWidget {
  const _Plate({
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
  });
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: context.luma.surface.withValues(alpha: 0.92),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Padding(padding: padding, child: child),
  );
}

class _MapPainter extends CustomPainter {
  _MapPainter({required this.tiles, required this.centre, required this.scale});

  final Map<(int, int), ui.Image> tiles;
  final Offset centre;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final middle = size.center(Offset.zero);
    final side = kRegionSize * scale;
    final paint = Paint()..isAntiAlias = false;
    for (final MapEntry(key: (x, z), value: image) in tiles.entries) {
      final shown = side / image.width;
      paint.filterQuality = shown >= 1
          ? FilterQuality.none
          : FilterQuality.medium;
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        Rect.fromLTWH(
          (x * kRegionSize - centre.dx) * scale + middle.dx,
          (z * kRegionSize - centre.dy) * scale + middle.dy,
          side,
          side,
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_MapPainter old) =>
      old.centre != centre ||
      old.scale != scale ||
      old.tiles.length != tiles.length ||
      tiles.entries.any((e) => !identical(old.tiles[e.key], e.value));
}
