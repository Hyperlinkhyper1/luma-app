import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/storymaker_database.dart';
import '../model/story_data.dart';
import '../model/story_kind.dart';
import '../model/story_terrain.dart';
import 'story_desk.dart';
import 'story_parts.dart';

enum _Tool { move, pin, area, land, sea }

Uint8List _paintTerrain(String terrain) => StoryTerrain.decode(terrain).paint();

/// Land luma draws itself. The last picture stays up while a new one is
/// being worked out.
class TerrainPicture extends StatefulWidget {
  const TerrainPicture({super.key, required this.terrain});

  /// The encoded [StoryTerrain].
  final String terrain;

  @override
  State<TerrainPicture> createState() => _TerrainPictureState();
}

class _TerrainPictureState extends State<TerrainPicture> {
  ui.Image? _picture;
  String? _working;

  @override
  void initState() {
    super.initState();
    unawaited(_paint());
  }

  @override
  void didUpdateWidget(TerrainPicture oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.terrain != widget.terrain) unawaited(_paint());
  }

  @override
  void dispose() {
    _picture?.dispose();
    super.dispose();
  }

  /// One at a time: whatever changed meanwhile is painted right after.
  Future<void> _paint() async {
    if (_working != null) return;
    while (mounted && _working != widget.terrain) {
      final terrain = _working = widget.terrain;
      final pixels = await compute(_paintTerrain, terrain);
      final done = Completer<ui.Image>();
      ui.decodeImageFromPixels(
        pixels,
        StoryTerrain.width,
        StoryTerrain.height,
        ui.PixelFormat.rgba8888,
        done.complete,
      );
      final picture = await done.future;
      if (!mounted) return picture.dispose();
      setState(() {
        _picture?.dispose();
        _picture = picture;
      });
    }
    _working = null;
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xFF78AFC4),
    child: _picture == null
        ? const SizedBox.expand()
        : RawImage(
            image: _picture,
            fit: BoxFit.fill,
            filterQuality: FilterQuality.medium,
          ),
  );
}

class StoryMapView extends StatefulWidget {
  const StoryMapView({super.key, this.mapId});

  /// Null shows the first map.
  final int? mapId;

  @override
  State<StoryMapView> createState() => _StoryMapViewState();
}

class _StoryMapViewState extends State<StoryMapView> {
  final _view = TransformationController();
  _Tool _tool = _Tool.move;
  double _brush = .035;

  /// The stroke or outline being drawn, from 0 to 1 over the map.
  List<Offset> _drawing = const [];

  /// Strokes that were drawn but aren't back from the database yet.
  StoryTerrain? _ahead;
  (int, Offset)? _dragged;

  @override
  void didUpdateWidget(StoryMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _ahead = null;
  }

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  Future<void> _newMap() async {
    final desk = StoryDesk.read(context);
    final made = await showDialog<_NewMap>(
      context: context,
      builder: (_) => const _NewMapDialog(),
    );
    if (made == null) return;
    final id = await desk.repository.createMap(
      desk.data.story.id,
      made.name,
      terrain: made.terrain,
      picture: made.picture,
    );
    desk.go(StoryPlaceRef(StorySection.map, id));
  }

  Future<void> _rename(StoryMap map) async {
    final t = L.of(context);
    final repository = StoryDesk.read(context).repository;
    final name = await askStoryName(
      context,
      title: t.storyMap,
      initial: map.name,
      action: t.commonRename,
    );
    if (name != null) await repository.updateMap(map, name: name);
  }

  Future<void> _delete(StoryMap map) async {
    final t = L.of(context);
    final repository = StoryDesk.read(context).repository;
    final sure = await confirmStoryDelete(
      context,
      title: t.storyDeleteTitle(map.name),
      message: t.storyDeleteMapMessage,
    );
    if (sure) await repository.deleteMap(map);
  }

  Future<void> _place(
    StoryMap map,
    Offset at, {
    List<Offset> outline = const [],
  }) async {
    final repository = StoryDesk.read(context).repository;
    final id = await pickEntry(
      context,
      kinds: outline.isEmpty
          ? StoryKind.values
          : const [
              StoryKind.country,
              StoryKind.place,
              StoryKind.faction,
              StoryKind.species,
              StoryKind.event,
            ],
    );
    if (id != null) await repository.addPin(map, id, at, outline: outline);
    if (mounted) setState(() => _drawing = const []);
  }

  void _saveTerrain(StoryMap map, StoryTerrain terrain) {
    setState(() {
      _ahead = terrain;
      _drawing = const [];
    });
    unawaited(
      StoryDesk.read(context).repository.updateMap(map, terrain: terrain),
    );
  }

  void _down(StoryMap map, Offset at) {
    if (_tool == _Tool.move) return;
    if (_tool == _Tool.pin) {
      unawaited(_place(map, at));
      return;
    }
    setState(() => _drawing = [at]);
  }

  void _drag(Offset at) {
    if (_drawing.isEmpty) return;
    final gap = _tool == _Tool.area ? .006 : _brush / 3;
    if ((at - _drawing.last).distance < gap) return;
    setState(() => _drawing = [..._drawing, at]);
  }

  void _up(StoryMap map) {
    if (_drawing.isEmpty) return;
    if (_tool == _Tool.area) {
      if (_drawing.length < 4) {
        setState(() => _drawing = const []);
        return;
      }
      final middle =
          _drawing.reduce((a, b) => a + b) / _drawing.length.toDouble();
      unawaited(_place(map, middle, outline: _drawing));
      return;
    }
    final terrain = _ahead ?? StoryTerrain.decode(map.terrain);
    _saveTerrain(
      map,
      terrain.withStrokes([
        ...terrain.strokes,
        TerrainStroke(
          land: _tool == _Tool.land,
          radius: _brush,
          points: _drawing,
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final desk = StoryDesk.of(context);
    final data = desk.data;
    if (data.maps.isEmpty) {
      return LumaEmptyState(
        icon: Icons.map_rounded,
        title: t.storyNoMaps,
        subtitle: t.storyNoMapsHint,
        action: IntrinsicWidth(
          child: LumaPrimaryButton(
            label: t.storyNewMap,
            icon: Icons.add_rounded,
            onTap: _newMap,
          ),
        ),
      );
    }
    final map =
        data.maps.where((m) => m.id == widget.mapId).firstOrNull ??
        data.maps.first;
    final drawn = map.imageId == null;
    final terrain = drawn ? _ahead ?? StoryTerrain.decode(map.terrain) : null;
    final tools = [
      (_Tool.move, Icons.pan_tool_alt_rounded, t.storyToolMove),
      (_Tool.pin, Icons.add_location_alt_rounded, t.storyToolPin),
      (_Tool.area, Icons.gesture_rounded, t.storyToolArea),
      if (drawn) ...[
        (_Tool.land, Icons.landscape_rounded, t.storyToolLand),
        (_Tool.sea, Icons.water_rounded, t.storyToolSea),
      ],
    ];
    final hint = switch (_tool) {
      _Tool.move => t.storyMoveHint,
      _Tool.pin => t.storyPinHint,
      _Tool.area => t.storyAreaHint,
      _ => null,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 12, 8),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  value: map.id,
                  borderRadius: BorderRadius.circular(10),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: luma.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                  items: [
                    for (final m in data.maps)
                      DropdownMenuItem(value: m.id, child: Text(m.name)),
                  ],
                  onChanged: (id) =>
                      desk.go(StoryPlaceRef(StorySection.map, id)),
                ),
              ),
              PopupMenuButton<VoidCallback>(
                tooltip: t.commonMore,
                iconColor: luma.textSecondary,
                onSelected: (action) => action(),
                itemBuilder: (_) => [
                  PopupMenuItem(value: _newMap, child: Text(t.storyNewMap)),
                  PopupMenuItem(
                    value: () => _rename(map),
                    child: Text(t.commonRename),
                  ),
                  PopupMenuItem(
                    value: () => _delete(map),
                    child: Text(t.commonDelete),
                  ),
                ],
              ),
              for (final (tool, icon, label) in tools)
                QuietIcon(
                  icon: icon,
                  tooltip: label,
                  size: 20,
                  selected: _tool == tool,
                  onTap: () => setState(() => _tool = tool),
                ),
              if (_tool == _Tool.land || _tool == _Tool.sea) ...[
                SizedBox(
                  width: 130,
                  child: Slider(
                    value: _brush,
                    min: .008,
                    max: .1,
                    semanticFormatterCallback: (_) => t.storyBrushSize,
                    onChanged: (v) => setState(() => _brush = v),
                  ),
                ),
                QuietIcon(
                  icon: Icons.undo_rounded,
                  tooltip: t.commonUndo,
                  onTap: terrain == null || terrain.strokes.isEmpty
                      ? null
                      : () => _saveTerrain(
                          map,
                          terrain.withStrokes(
                            terrain.strokes.sublist(
                              0,
                              terrain.strokes.length - 1,
                            ),
                          ),
                        ),
                ),
              ],
              if (hint != null)
                Text(
                  hint,
                  style: TextStyle(color: luma.textMuted, fontSize: 12.5),
                ),
            ],
          ),
        ),
        Expanded(
          child: ClipRect(
            child: terrain != null
                ? _canvas(
                    map,
                    StoryTerrain.aspectRatio,
                    TerrainPicture(terrain: terrain.encode()),
                  )
                : _ImportedMap(
                    key: ValueKey(map.imageId),
                    imageId: map.imageId!,
                    builder: (ratio, picture) => _canvas(map, ratio, picture),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _canvas(StoryMap map, double ratio, Widget picture) => LayoutBuilder(
    builder: (context, box) {
      final luma = context.luma;
      final data = StoryDesk.of(context).data;
      final fitted = applyBoxFit(
        BoxFit.contain,
        Size(ratio, 1),
        Size(math.max(box.maxWidth - 24, 1), math.max(box.maxHeight - 24, 1)),
      ).destination;
      final corner = Offset(
        (box.maxWidth - fitted.width) / 2,
        (box.maxHeight - fitted.height) / 2,
      );
      final pins = [
        for (final p in data.pins)
          if (p.mapId == map.id && data.entry(p.entryId) != null)
            (
              pin: p,
              entry: data.entry(p.entryId)!,
              outline: decodeOutline(p.outline),
            ),
      ];

      Offset part(Offset local) => Offset(
        ((local.dx - corner.dx) / fitted.width).clamp(0.0, 1.0),
        ((local.dy - corner.dy) / fitted.height).clamp(0.0, 1.0),
      );

      return Stack(
        children: [
          Positioned.fill(
            child: InteractiveViewer(
              transformationController: _view,
              panEnabled: _tool == _Tool.move,
              maxScale: 12,
              child: MouseRegion(
                cursor: _tool == _Tool.move
                    ? SystemMouseCursors.grab
                    : SystemMouseCursors.precise,
                // A Listener, because the viewer around it would win a drag.
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (e) => _down(map, part(e.localPosition)),
                  onPointerMove: (e) => _drag(part(e.localPosition)),
                  onPointerUp: (_) => _up(map),
                  onPointerCancel: (_) => setState(() => _drawing = const []),
                  child: Stack(
                    children: [
                      Positioned.fromRect(
                        rect: corner & fitted,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            picture,
                            CustomPaint(
                              painter: _Areas(
                                areas: [
                                  for (final p in pins)
                                    if (p.outline.isNotEmpty)
                                      (p.outline, p.entry.type.color),
                                ],
                                drawing: _drawing,
                                brush: switch (_tool) {
                                  _Tool.land || _Tool.sea => _brush,
                                  _ => null,
                                },
                                color: switch (_tool) {
                                  _Tool.land => const Color(0xFF6F9A5C),
                                  _Tool.sea => const Color(0xFF477C9F),
                                  _ => luma.accent,
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // Outside the viewer, so pins and names keep their size.
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _view,
              builder: (context, _) => Stack(
                children: [
                  for (final p in pins)
                    () {
                      final dragged = _dragged;
                      final at = dragged != null && dragged.$1 == p.pin.id
                          ? dragged.$2
                          : Offset(p.pin.x, p.pin.y);
                      final on = MatrixUtils.transformPoint(
                        _view.value,
                        corner +
                            Offset(at.dx * fitted.width, at.dy * fitted.height),
                      );
                      return Positioned(
                        key: ValueKey(p.pin.id),
                        left: on.dx - 90,
                        top: on.dy - 15,
                        width: 180,
                        child: IgnorePointer(
                          ignoring: _tool != _Tool.move,
                          child: _pin(p.pin, p.entry, p.outline, at, fitted),
                        ),
                      );
                    }(),
                ],
              ),
            ),
          ),
        ],
      );
    },
  );

  Widget _pin(
    StoryPin pin,
    StoryEntry entry,
    List<Offset> outline,
    Offset at,
    Size fitted,
  ) {
    final t = L.of(context);
    final desk = StoryDesk.read(context);
    final area = outline.isNotEmpty;
    final label = Text(
      entry.name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: TextStyle(
        color: const Color(0xFF241C14),
        fontSize: area ? 15 : 12,
        fontWeight: FontWeight.w700,
        // Dark ink with a pale edge reads on land, sea and any import.
        shadows: [
          for (final o in const [
            Offset(1, 1),
            Offset(-1, -1),
            Offset(1, -1),
            Offset(-1, 1),
          ])
            Shadow(color: const Color(0xD9FFFFFF), offset: o, blurRadius: 1.5),
        ],
      ),
    );

    Future<void> menu(Offset global) async {
      final overlay =
          Overlay.of(context).context.findRenderObject()! as RenderBox;
      final where = overlay.globalToLocal(global);
      final action = await showMenu<VoidCallback>(
        context: context,
        position: RelativeRect.fromLTRB(
          where.dx,
          where.dy,
          overlay.size.width - where.dx,
          overlay.size.height - where.dy,
        ),
        items: [
          PopupMenuItem(
            value: () => desk.openEntry(entry.id),
            child: Text(t.commonOpen),
          ),
          PopupMenuItem(
            value: () => unawaited(desk.repository.deletePin(pin)),
            child: Text(t.storyRemoveFromMap),
          ),
        ],
      );
      action?.call();
    }

    return Center(
      child: Tooltip(
        message: entry.tagline.isEmpty ? entry.name : entry.tagline,
        child: GestureDetector(
          onTap: () => desk.openEntry(entry.id),
          onSecondaryTapUp: (d) => menu(d.globalPosition),
          onLongPressStart: (d) => menu(d.globalPosition),
          // Dragging the name of an area would leave its border behind.
          onPanUpdate: area
              ? null
              : (d) {
                  final scale = _view.value.getMaxScaleOnAxis();
                  final from = _dragged?.$1 == pin.id ? _dragged!.$2 : at;
                  setState(
                    () => _dragged = (
                      pin.id,
                      Offset(
                        (from.dx + d.delta.dx / scale / fitted.width).clamp(
                          0.0,
                          1.0,
                        ),
                        (from.dy + d.delta.dy / scale / fitted.height).clamp(
                          0.0,
                          1.0,
                        ),
                      ),
                    ),
                  );
                },
          onPanEnd: area
              ? null
              : (_) async {
                  final to = _dragged?.$2;
                  if (to == null) return;
                  await desk.repository.movePin(pin, to);
                  // Held until the story has been read again, or the pin
                  // would jump back for a moment.
                  await Future<void>.delayed(const Duration(milliseconds: 250));
                  if (mounted && _dragged?.$2 == to) {
                    setState(() => _dragged = null);
                  }
                },
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: area
                ? Padding(padding: const EdgeInsets.only(top: 4), child: label)
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: entry.type.color,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x55000000),
                              blurRadius: 4,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Icon(
                          entry.type.icon,
                          size: 15,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 2),
                      label,
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// Reads how wide an imported picture is before the map is laid out.
class _ImportedMap extends StatefulWidget {
  const _ImportedMap({super.key, required this.imageId, required this.builder});

  final int imageId;
  final Widget Function(double ratio, Widget picture) builder;

  @override
  State<_ImportedMap> createState() => _ImportedMapState();
}

class _ImportedMapState extends State<_ImportedMap> {
  StreamSubscription<Uint8List?>? _bytes;
  ui.Image? _picture;

  @override
  void initState() {
    super.initState();
    _bytes = StoryDesk.read(
      context,
    ).repository.watchImage(widget.imageId).listen(_read);
  }

  Future<void> _read(Uint8List? bytes) async {
    if (bytes == null) return;
    final ui.Image picture;
    try {
      picture = await decodeImageFromList(bytes);
    } on Exception {
      return;
    }
    if (!mounted) return picture.dispose();
    setState(() {
      _picture?.dispose();
      _picture = picture;
    });
  }

  @override
  void dispose() {
    unawaited(_bytes?.cancel());
    _picture?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final picture = _picture;
    if (picture == null) return const SizedBox.expand();
    return widget.builder(
      picture.width / picture.height,
      RawImage(
        image: picture,
        fit: BoxFit.fill,
        filterQuality: FilterQuality.medium,
      ),
    );
  }
}

class _Areas extends CustomPainter {
  const _Areas({
    required this.areas,
    required this.drawing,
    required this.brush,
    required this.color,
  });

  final List<(List<Offset>, Color)> areas;
  final List<Offset> drawing;

  /// The radius of the brush, or null while an area is drawn.
  final double? brush;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    Path path(List<Offset> points, {bool close = false}) => Path()
      ..addPolygon([
        for (final p in points) Offset(p.dx * size.width, p.dy * size.height),
      ], close);

    for (final (points, color) in areas) {
      final shape = path(points, close: true);
      canvas.drawPath(shape, Paint()..color = color.withValues(alpha: .26));
      canvas.drawPath(
        shape,
        Paint()
          ..color = Color.lerp(color, Colors.black, .25)!
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 2,
      );
    }
    if (drawing.isEmpty) return;
    final brush = this.brush;
    if (brush != null && drawing.length == 1) {
      canvas.drawCircle(
        Offset(drawing.first.dx * size.width, drawing.first.dy * size.height),
        brush * size.width,
        Paint()..color = color.withValues(alpha: .6),
      );
      return;
    }
    canvas.drawPath(
      path(drawing),
      Paint()
        ..color = color.withValues(alpha: brush == null ? 1 : .6)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = brush == null ? 2.5 : brush * size.width * 2,
    );
  }

  @override
  bool shouldRepaint(_Areas old) => true;
}

class _NewMap {
  const _NewMap(this.name, {this.terrain, this.picture});
  final String name;
  final StoryTerrain? terrain;
  final Uint8List? picture;
}

class _NewMapDialog extends StatefulWidget {
  const _NewMapDialog();

  @override
  State<_NewMapDialog> createState() => _NewMapDialogState();
}

class _NewMapDialogState extends State<_NewMapDialog> {
  final _name = TextEditingController();
  int _seed = math.Random().nextInt(1 << 30);
  double _land = .42;
  double _settled = .42;
  Uint8List? _picture;
  bool _choosing = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _import() async {
    setState(() => _choosing = true);
    final bytes = await pickStoryPicture(context, maxSide: 2400);
    if (!mounted) return;
    setState(() {
      _choosing = false;
      _picture = bytes ?? _picture;
    });
  }

  void _done() {
    final t = L.of(context);
    final name = _name.text.trim();
    Navigator.pop(
      context,
      _NewMap(
        name.isEmpty ? t.storyWorldMap : name,
        terrain: _picture == null
            ? StoryTerrain(seed: _seed, land: _settled)
            : null,
        picture: _picture,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final picture = _picture;
    return AlertDialog(
      title: Text(t.storyNewMap),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 6),
              TextField(
                controller: _name,
                autofocus: true,
                decoration: InputDecoration(
                  isDense: true,
                  labelText: t.commonName,
                  hintText: t.storyWorldMap,
                ),
                onSubmitted: (_) => _done(),
              ),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: AspectRatio(
                  aspectRatio: StoryTerrain.aspectRatio,
                  child: picture == null
                      ? TerrainPicture(
                          terrain: StoryTerrain(
                            seed: _seed,
                            land: _settled,
                          ).encode(),
                        )
                      : Image.memory(picture, fit: BoxFit.contain),
                ),
              ),
              const SizedBox(height: 10),
              if (picture == null) ...[
                Row(
                  children: [
                    Text(
                      t.storyLandAmount,
                      style: TextStyle(color: luma.textSecondary, fontSize: 13),
                    ),
                    Expanded(
                      child: Slider(
                        value: _land,
                        max: .8,
                        onChanged: (v) => setState(() => _land = v),
                        onChangeEnd: (v) => setState(() => _settled = v),
                      ),
                    ),
                    QuietIcon(
                      icon: Icons.casino_rounded,
                      tooltip: t.storyOtherWorld,
                      size: 22,
                      onTap: () => setState(
                        () => _seed = math.Random().nextInt(1 << 30),
                      ),
                    ),
                  ],
                ),
                Text(
                  t.storyDrawLater,
                  style: TextStyle(color: luma.textMuted, fontSize: 12.5),
                ),
              ],
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: _choosing
                      ? null
                      : picture == null
                      ? _import
                      : () => setState(() => _picture = null),
                  icon: Icon(
                    picture == null
                        ? Icons.image_rounded
                        : Icons.landscape_rounded,
                    size: 18,
                  ),
                  label: Text(
                    picture == null ? t.storyUsePicture : t.storyDrawInstead,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t.commonCancel),
        ),
        FilledButton(onPressed: _done, child: Text(t.commonCreate)),
      ],
    );
  }
}
