import 'dart:async';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../../minecraft_launcher/logic/world_map/map_colors.dart';
import '../../minecraft_launcher/logic/world_map/map_picture.dart';
import '../../minecraft_launcher/logic/world_map/region_painter.dart';
import '../../minecraft_launcher/logic/world_map/world_map.dart';
import '../../minecraft_launcher/logic/world_map/xaero_maps.dart';
import '../../minecraft_launcher/minecraft_launcher_scope.dart';
import '../../minecraft_launcher/ui/world_map_view.dart' show dimensionLabel;

/// Minecraft's folders can only be read on a computer.
bool get canImportXaero => switch (defaultTargetPlatform) {
  TargetPlatform.windows ||
  TargetPlatform.linux ||
  TargetPlatform.macOS => true,
  _ => false,
};

/// Picks a world or server that was mapped with Xaero's World Map, and the
/// part of it to draw. Closes with its name and the picture.
class XaeroImportDialog extends StatefulWidget {
  const XaeroImportDialog({super.key, this.find});

  /// Looks in every launcher when left out.
  final Future<List<XaeroMap>> Function()? find;

  @override
  State<XaeroImportDialog> createState() => _XaeroImportDialogState();
}

class _XaeroImportDialogState extends State<XaeroImportDialog> {
  static const _maxSide = 4096;

  List<XaeroMap>? _maps;
  String _query = '';
  XaeroMap? _map;
  late XaeroLayer _layer;
  late MapPart _whole;
  late MapPart _part;
  MapPictureJob? _job;
  bool _drawing = false;
  double _progress = 0;
  String? _problem;

  @override
  void initState() {
    super.initState();
    final launcher = context
        .getInheritedWidgetOfExactType<MinecraftLauncherScope>()
        ?.repository;
    unawaited(_load(widget.find ?? () => XaeroMaps.findAll(launcher)));
  }

  @override
  void dispose() {
    _job?.cancel();
    super.dispose();
  }

  Future<void> _load(Future<List<XaeroMap>> Function() find) async {
    setState(() {
      _maps = null;
      _problem = null;
    });
    List<XaeroMap> maps;
    try {
      maps = await find();
    } on Exception catch (e) {
      debugPrint('Looking for Xaero\'s maps failed: $e');
      maps = const [];
    }
    if (mounted) setState(() => _maps = maps);
  }

  Future<void> _chooseFolder() async {
    final path = await FilePicker.getDirectoryPath();
    if (path == null || !mounted) return;
    _query = '';
    await _load(() => XaeroMaps.findIn(path));
  }

  void _open(XaeroMap map) => setState(() {
    _map = map;
    _show(_firstLayer(map));
  });

  /// The Nether's surface is only its bedrock roof, so caves go before it.
  static XaeroLayer _firstLayer(XaeroMap map) {
    final first = map.layers.first;
    if (first.dimension != WorldDimension.nether || first.fromSave) {
      return first;
    }
    final caves = map.layers.where(
      (l) => l.dimension == first.dimension && l.cave != null,
    );
    return caves.isEmpty
        ? first
        : caves.reduce((a, b) => b.files.length > a.files.length ? b : a);
  }

  void _show(XaeroLayer layer) {
    _layer = layer;
    _whole = MapPictureJob.partOf(layer.files.keys);
    _part = MapPictureJob.mainPart(layer.files.keys);
    _problem = null;
  }

  String _layerName(L t, XaeroLayer layer) => [
    dimensionLabel(t, layer.dimension),
    ?layer.name,
    if (layer.cave case final cave?) t.storyXaeroCave(cave * 16),
  ].join(' · ');

  Future<void> _draw() async {
    final t = L.of(context);
    final map = _map!;
    setState(() {
      _drawing = true;
      _progress = 0;
      _problem = null;
    });
    Uint8List? picture;
    try {
      final colors = await MapColors.load();
      if (!mounted || !_drawing) return;
      final job = _job = MapPictureJob(
        layer: _layer,
        part: _part,
        colors: colors,
        maxSide: _maxSide,
      );
      picture = await job.draw(
        onProgress: (part) {
          if (mounted) setState(() => _progress = part);
        },
      );
      // Cancelled, and perhaps already started again.
      if (_job != job) return;
    } on Object catch (e) {
      debugPrint('Drawing a Xaero map failed: $e');
    }
    if (!mounted) return;
    _job = null;
    if (picture == null) {
      setState(() {
        _drawing = false;
        _problem = t.storyXaeroFailed;
      });
      return;
    }
    Navigator.pop(context, (
      name: _layer.dimension == WorldDimension.overworld
          ? map.world
          : '${map.world} · ${dimensionLabel(t, _layer.dimension)}',
      picture: picture,
    ));
  }

  void _cancelDrawing() {
    final job = _job;
    setState(() {
      _job = null;
      _drawing = false;
    });
    job?.cancel();
  }

  Widget _list(L t) {
    final luma = context.luma;
    final maps = _maps;
    if (maps == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (maps.isEmpty) {
      return Center(
        child: Text(
          t.storyXaeroNone,
          textAlign: TextAlign.center,
          style: TextStyle(color: luma.textSecondary),
        ),
      );
    }
    final query = _query.trim().toLowerCase();
    final shown = [
      for (final map in maps)
        if (map.world.toLowerCase().contains(query) ||
            map.source.toLowerCase().contains(query))
          map,
    ];
    final date = DateFormat.yMMMd(t.localeName);
    return Column(
      children: [
        TextField(
          decoration: InputDecoration(
            isDense: true,
            hintText: t.commonSearchHint,
            prefixIcon: const Icon(Icons.search_rounded, size: 18),
          ),
          onChanged: (text) => setState(() => _query = text),
        ),
        const SizedBox(height: 8),
        Expanded(
          // Ink needs a surface of its own to stay inside the list.
          child: Material(
            type: MaterialType.transparency,
            child: ListView.builder(
              itemCount: shown.length,
              itemBuilder: (_, i) {
                final map = shown[i];
                return ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  leading: Icon(
                    map.server ? Icons.dns_rounded : Icons.public_rounded,
                    size: 20,
                    color: luma.textSecondary,
                  ),
                  title: Text(
                    map.world,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    [
                      if (map.source.isNotEmpty) map.source,
                      date.format(map.used),
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: luma.textMuted),
                  ),
                  onTap: () => _open(map),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _area(L t, XaeroMap map) {
    final luma = context.luma;
    final small = TextStyle(color: luma.textMuted, fontSize: 12.5);
    final number = NumberFormat.decimalPattern(t.localeName);
    final step = MapPictureJob.blocksPerPixel(_part, _maxSide);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (map.layers.length > 1) ...[
          DropdownButton<XaeroLayer>(
            value: _layer,
            isExpanded: true,
            borderRadius: BorderRadius.circular(10),
            items: [
              for (final layer in map.layers)
                DropdownMenuItem(
                  value: layer,
                  child: Text(
                    _layerName(t, layer),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: _drawing
                ? null
                : (layer) => setState(() => _show(layer!)),
          ),
          const SizedBox(height: 10),
        ],
        Expanded(
          child: IgnorePointer(
            ignoring: _drawing,
            child: XaeroAreaPicker(
              regions: _layer.files.keys,
              whole: _whole,
              part: _part,
              onChanged: (part) => setState(() {
                _part = part;
                _problem = null;
              }),
            ),
          ),
        ),
        const SizedBox(height: 10),
        if (_drawing)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: LinearProgressIndicator(
              value: _progress == 0 || _progress == 1 ? null : _progress,
              semanticsLabel: t.storyXaeroTitle,
            ),
          )
        else
          Row(
            children: [
              Expanded(
                child: Text(
                  _problem ??
                      '${t.storyXaeroAreaHint}\n'
                          '${t.storyXaeroSize(number.format((_part.right - _part.left + 1) * kRegionSize), number.format((_part.bottom - _part.top + 1) * kRegionSize), step)}',
                  style: _problem == null
                      ? small
                      : small.copyWith(
                          color: Theme.of(context).colorScheme.error,
                        ),
                ),
              ),
              TextButton(
                onPressed: _part == _whole
                    ? null
                    : () => setState(() => _part = _whole),
                child: Text(t.storyXaeroWhole),
              ),
            ],
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final map = _map;
    return AlertDialog(
      title: Text(
        map?.world ?? t.storyXaeroTitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      content: SizedBox(
        width: 520,
        height: 420,
        child: map == null ? _list(t) : _area(t, map),
      ),
      actions: [
        if (map == null)
          TextButton(
            onPressed: _maps == null ? null : _chooseFolder,
            child: Text(t.storyXaeroFolder),
          )
        else
          TextButton(
            onPressed: _drawing ? null : () => setState(() => _map = null),
            child: Text(t.commonBack),
          ),
        TextButton(
          onPressed: _drawing ? _cancelDrawing : () => Navigator.pop(context),
          child: Text(t.commonCancel),
        ),
        if (map != null)
          FilledButton(
            onPressed: _drawing ? null : _draw,
            child: Text(t.commonImport),
          ),
      ],
    );
  }
}

/// Shows which regions were explored and lets the user drag over the ones to
/// keep.
class XaeroAreaPicker extends StatefulWidget {
  const XaeroAreaPicker({
    super.key,
    required this.regions,
    required this.whole,
    required this.part,
    required this.onChanged,
  });

  final Iterable<(int, int)> regions;
  final MapPart whole;
  final MapPart part;
  final ValueChanged<MapPart> onChanged;

  @override
  State<XaeroAreaPicker> createState() => _XaeroAreaPickerState();
}

class _XaeroAreaPickerState extends State<XaeroAreaPicker> {
  (int, int)? _from;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final whole = widget.whole;
    final across = whole.right - whole.left + 1;
    final down = whole.bottom - whole.top + 1;
    return LayoutBuilder(
      builder: (context, box) {
        final cell = math.min(
          math.min(box.maxWidth / across, box.maxHeight / down),
          48.0,
        );
        (int, int) at(Offset spot) => (
          whole.left + (spot.dx / cell).floor().clamp(0, across - 1),
          whole.top + (spot.dy / cell).floor().clamp(0, down - 1),
        );
        void to(Offset spot) {
          final from = _from;
          if (from == null) return;
          final end = at(spot);
          final part = MapPictureJob.partOf([from, end]);
          if (part != widget.part) widget.onChanged(part);
        }

        return Center(
          child: MouseRegion(
            cursor: SystemMouseCursors.precise,
            child: Listener(
              onPointerDown: (e) => _from = at(e.localPosition),
              onPointerMove: (e) => to(e.localPosition),
              onPointerUp: (_) => _from = null,
              onPointerCancel: (_) => _from = null,
              child: CustomPaint(
                size: Size(across * cell, down * cell),
                painter: _Explored(
                  regions: widget.regions,
                  whole: whole,
                  part: widget.part,
                  cell: cell,
                  back: luma.surfaceHover,
                  land: luma.textMuted,
                  accent: luma.accent,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Explored extends CustomPainter {
  const _Explored({
    required this.regions,
    required this.whole,
    required this.part,
    required this.cell,
    required this.back,
    required this.land,
    required this.accent,
  });

  final Iterable<(int, int)> regions;
  final MapPart whole;
  final MapPart part;
  final double cell;
  final Color back;
  final Color land;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = back);
    final outside = Paint()..color = land.withValues(alpha: .5);
    final inside = Paint()..color = accent;
    // Lone regions of a huge map would be too small to see.
    final side = math.max(cell - (cell > 6 ? 1 : 0), 1.5);
    for (final region in regions) {
      canvas.drawRect(
        Rect.fromLTWH(
          (region.$1 - whole.left) * cell,
          (region.$2 - whole.top) * cell,
          side,
          side,
        ),
        MapPictureJob.holds(part, region) ? inside : outside,
      );
    }
    final frame = Rect.fromLTRB(
      (part.left - whole.left) * cell,
      (part.top - whole.top) * cell,
      (part.right - whole.left + 1) * cell,
      (part.bottom - whole.top + 1) * cell,
    );
    canvas.drawRect(frame, Paint()..color = accent.withValues(alpha: .12));
    canvas.drawRect(
      frame,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = accent,
    );
  }

  @override
  bool shouldRepaint(_Explored old) =>
      old.part != part ||
      old.cell != cell ||
      old.whole != whole ||
      old.regions != regions ||
      old.accent != accent;
}
