import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/storymaker_database.dart';
import '../model/map_mark.dart';
import '../model/story_data.dart';
import '../model/story_kind.dart';
import '../model/story_terrain.dart';
import 'map_art.dart';
import 'story_desk.dart';
import 'story_labels.dart';
import 'story_parts.dart';

enum _Tool {
  move,
  pin,
  area,
  coast,
  land,
  sea,
  ground,
  pen,
  line,
  text,
  erase;

  /// Whether it changes the drawing instead of what is pinned on it.
  bool get draws => index >= coast.index;
}

/// How small and large each tool goes, as a part of the map's width.
const _sizes = {
  _Tool.land: (.004, .1),
  _Tool.sea: (.004, .1),
  _Tool.ground: (.008, .1),
  _Tool.pen: (.001, .03),
  _Tool.line: (.0015, .012),
  _Tool.text: (.012, .07),
};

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
  final _size = {
    _Tool.land: .035,
    _Tool.sea: .03,
    _Tool.ground: .035,
    _Tool.pen: .003,
    _Tool.line: .004,
    _Tool.text: .026,
  };
  MapPen _pen = MapPen.ink;
  MapLine _lineKind = MapLine.river;
  MapGround _ground = MapGround.grass;

  /// The stroke or outline being drawn, from 0 to 1 over the map.
  List<Offset> _drawing = const [];

  /// Coasts that were drawn but aren't on the picture yet.
  List<TerrainStroke> _fresh = const [];

  /// The drawing as it is on screen, which can be ahead of the database.
  int? _mapId;
  StoryTerrain? _terrain;
  String? _seen;
  final _sent = <String>[];
  final _undo = <StoryTerrain>[];
  final _redo = <StoryTerrain>[];

  /// The mark being dragged, and the drawing before that or before erasing.
  int? _held;
  Offset _heldFrom = Offset.zero;
  StoryTerrain? _before;
  final _fingers = <int>{};
  final _pointer = ValueNotifier<Offset?>(null);
  (int, Offset)? _dragged;

  /// Takes over what the database has, unless it is only now catching up
  /// with what was drawn here.
  void _read(StoryMap map) {
    if (_mapId != map.id) {
      _mapId = map.id;
      _seen = map.terrain;
      _terrain = map.imageId == null ? StoryTerrain.decode(map.terrain) : null;
      _sent.clear();
      _undo.clear();
      _redo.clear();
      _fresh = const [];
      _drawing = const [];
      _held = _before = null;
      if (map.imageId != null && _tool.draws) _tool = _Tool.move;
    } else if (_seen != map.terrain) {
      _seen = map.terrain;
      final own = _sent.indexOf(map.terrain);
      if (own >= 0) {
        _sent.removeRange(0, own + 1);
      } else if (map.imageId == null) {
        _terrain = StoryTerrain.decode(map.terrain);
      }
    }
  }

  @override
  void dispose() {
    _view.dispose();
    _pointer.dispose();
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
    // An empty sheet begins with a coast.
    if (mounted && made.terrain != null) setState(() => _tool = _Tool.coast);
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

  void _save(StoryMap map, StoryTerrain terrain) {
    setState(() => _terrain = terrain);
    final code = terrain.encode();
    if (code != _seen || _sent.isNotEmpty) _sent.add(code);
    unawaited(
      StoryDesk.read(context).repository.updateMap(map, terrain: terrain),
    );
  }

  /// Keeps a change that undo can take back.
  void _commit(StoryMap map, StoryTerrain terrain, {StoryTerrain? before}) {
    _undo.add(before ?? _terrain!);
    if (_undo.length > 200) _undo.removeAt(0);
    _redo.clear();
    _save(map, terrain);
  }

  void _step(StoryMap map, List<StoryTerrain> from, List<StoryTerrain> to) {
    if (from.isEmpty) return;
    to.add(_terrain!);
    _fresh = const [];
    _save(map, from.removeLast());
  }

  /// Lengths across and down a map differ, so distances need its shape.
  double _apart(Offset a, Offset b) =>
      Offset(a.dx - b.dx, (a.dy - b.dy) / StoryTerrain.aspectRatio).distance;

  int _markAt(Offset at, bool Function(MapMark) which) =>
      _terrain!.marks.lastIndexWhere(
        (m) => which(m) && m.touches(at, StoryTerrain.aspectRatio),
      );

  void _erase(Offset at, {bool first = false}) {
    var hit = _markAt(at, (m) => m.kind != MapMarkKind.ground);
    // Ground lies under everything, so it only goes when it was aimed at.
    if (hit < 0 && first) hit = _markAt(at, (_) => true);
    if (hit < 0) return;
    setState(
      () => _terrain = _terrain!.copyWith(
        marks: [..._terrain!.marks]..removeAt(hit),
      ),
    );
  }

  void _down(StoryMap map, PointerDownEvent event, Offset at) {
    if (event.buttons != kPrimaryButton) return;
    _fingers.add(event.pointer);
    if (_fingers.length > 1) return _letGo();
    switch (_tool) {
      case _Tool.move:
        break;
      case _Tool.pin:
        unawaited(_place(map, at));
      case _Tool.erase:
        _before = _terrain;
        _erase(at, first: true);
      case _Tool.text:
        final hit = _markAt(at, (m) => m.kind == MapMarkKind.text);
        setState(() {
          if (hit < 0) {
            _drawing = [at];
          } else {
            _held = hit;
            _heldFrom = at;
          }
        });
      default:
        setState(() => _drawing = [at]);
    }
  }

  /// A second finger zooms, so what the first one began doesn't count.
  void _letGo() => setState(() {
    if (_before != null) _terrain = _before;
    _held = _before = null;
    _drawing = const [];
  });

  void _drag(Offset at) {
    if (_fingers.length != 1) return;
    if (_held case final held?) {
      if (_before == null && _apart(at, _heldFrom) < .006) return;
      final before = _before ??= _terrain!;
      final mark = before.marks[held];
      final to = mark.points.first + at - _heldFrom;
      setState(
        () => _terrain = before.copyWith(
          marks: [...before.marks]
            ..[held] = mark.movedTo(
              Offset(to.dx.clamp(0.0, 1.0), to.dy.clamp(0.0, 1.0)),
            ),
        ),
      );
      return;
    }
    if (_tool == _Tool.erase && _before != null) return _erase(at);
    if (_drawing.isEmpty || _tool == _Tool.text) return;
    final size = _size[_tool] ?? 0;
    final gap = switch (_tool) {
      _Tool.area => .006,
      _Tool.pen => .0015,
      _Tool.land || _Tool.sea || _Tool.ground => math.min(size / 3, .01),
      _ => .004,
    };
    if (_apart(at, _drawing.last) < gap) return;
    setState(() => _drawing = [..._drawing, at]);
  }

  /// What the tool in hand has drawn so far.
  List<MapMark> get _begun {
    if (_drawing.isEmpty) return const [];
    final size = _size[_tool] ?? 0;
    return switch (_tool) {
      _Tool.pen => [MapMark.pen(_pen, _drawing, size)],
      _Tool.line when _drawing.length > 1 => [
        MapMark.line(_lineKind, _drawing, size),
      ],
      _Tool.ground => [MapMark.ground(_ground, _drawing, size)],
      _ => const [],
    };
  }

  Future<void> _write(StoryMap map, Offset at, {int? mark}) async {
    final t = L.of(context);
    final before = _terrain!;
    final text = await askStoryName(
      context,
      title: t.storyToolText,
      initial: mark == null ? '' : before.marks[mark].what,
      action: mark == null ? t.commonAdd : t.commonSave,
    );
    if (!mounted || _mapId != map.id) return;
    setState(() => _drawing = const []);
    if (text == null || !identical(before, _terrain)) return;
    final written = MapMark.text(
      text,
      mark == null ? at : before.marks[mark].points.first,
      mark == null ? _size[_Tool.text]! : before.marks[mark].size,
    );
    _commit(
      map,
      before.copyWith(
        marks: mark == null
            ? [...before.marks, written]
            : ([...before.marks]..[mark] = written),
      ),
    );
  }

  void _up(StoryMap map, PointerUpEvent event) {
    final alone = _fingers.length == 1;
    if (!_fingers.remove(event.pointer) || !alone) return;
    if (_held != null || _tool == _Tool.erase) {
      final held = _held, before = _before, terrain = _terrain!;
      _held = _before = null;
      if (before != null) {
        if (!identical(before, terrain)) _commit(map, terrain, before: before);
      } else if (held != null) {
        unawaited(_write(map, _heldFrom, mark: held));
      }
      return;
    }
    if (_drawing.isNotEmpty) _finish(map);
  }

  void _finish(StoryMap map) {
    if (_tool == _Tool.text) {
      unawaited(_write(map, _drawing.single));
      return;
    }
    if (_tool == _Tool.area || _tool == _Tool.coast) {
      if (_drawing.length < 4) {
        setState(() => _drawing = const []);
        return;
      }
    }
    if (_tool == _Tool.area) {
      final middle =
          _drawing.reduce((a, b) => a + b) / _drawing.length.toDouble();
      unawaited(_place(map, middle, outline: _drawing));
      return;
    }
    final terrain = _terrain!;
    if (_tool == _Tool.coast || _tool == _Tool.land || _tool == _Tool.sea) {
      final stroke = TerrainStroke(
        land: _tool != _Tool.sea,
        radius: _size[_tool] ?? 0,
        points: _drawing,
        filled: _tool == _Tool.coast,
      );
      _drawing = const [];
      _fresh = [..._fresh, stroke];
      _commit(map, terrain.copyWith(strokes: [...terrain.strokes, stroke]));
      return;
    }
    final marks = _begun;
    _drawing = const [];
    if (marks.isEmpty) {
      setState(() {});
    } else {
      _commit(map, terrain.copyWith(marks: [...terrain.marks, ...marks]));
    }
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
    _read(map);
    final terrain = _terrain;
    final begun = _begun;
    final pirate = terrain?.style == MapStyle.pirate;
    final tools = [
      (_Tool.move, Icons.pan_tool_alt_rounded, t.storyToolMove),
      (_Tool.pin, Icons.add_location_alt_rounded, t.storyToolPin),
      (_Tool.area, Icons.gesture_rounded, t.storyToolArea),
      if (terrain != null) ...[
        (_Tool.pen, Icons.draw_rounded, t.storyToolPen),
        (_Tool.coast, Icons.polyline_rounded, t.storyToolCoast),
        (_Tool.land, Icons.landscape_rounded, t.storyToolLand),
        (_Tool.sea, Icons.water_rounded, t.storyToolSea),
        (_Tool.ground, Icons.grass_rounded, t.storyToolGround),
        (_Tool.line, Icons.route_rounded, t.storyToolLine),
        (_Tool.text, Icons.title_rounded, t.storyToolText),
        (_Tool.erase, Icons.auto_fix_normal_rounded, t.storyToolErase),
      ],
    ];
    final hint = switch (_tool) {
      _Tool.move => t.storyMoveHint,
      _Tool.pin => t.storyPinHint,
      _Tool.area => t.storyAreaHint,
      _Tool.coast => t.storyCoastHint,
      _Tool.pen => t.storyPenHint,
      _Tool.text => t.storyTextHint,
      _Tool.erase => t.storyEraseHint,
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
              if (terrain != null) ...[
                QuietIcon(
                  icon: Icons.undo_rounded,
                  tooltip: t.commonUndo,
                  size: 20,
                  onTap: _undo.isEmpty ? null : () => _step(map, _undo, _redo),
                ),
                QuietIcon(
                  icon: Icons.redo_rounded,
                  tooltip: t.commonRedo,
                  size: 20,
                  onTap: _redo.isEmpty ? null : () => _step(map, _redo, _undo),
                ),
                PopupMenuButton<MapStyle>(
                  tooltip: t.storyMapStyle,
                  icon: const Icon(Icons.palette_rounded, size: 20),
                  iconColor: luma.textSecondary,
                  initialValue: terrain.style,
                  onSelected: (style) {
                    if (style != _terrain!.style) {
                      _commit(map, _terrain!.copyWith(style: style));
                    }
                  },
                  itemBuilder: (_) => [
                    for (final style in MapStyle.values)
                      // Only a map with land of luma's own has that look.
                      if (style != MapStyle.atlas || terrain.land > 0)
                        PopupMenuItem(
                          value: style,
                          child: Text(style.label(t)),
                        ),
                  ],
                ),
              ],
              ..._options(t, terrain),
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
                    MapPicture(
                      key: ValueKey(map.id),
                      terrain: begun.isEmpty
                          ? terrain
                          : terrain.copyWith(
                              marks: [...terrain.marks, ...begun],
                            ),
                      onLandReady: (shown) {
                        if (_fresh.isNotEmpty && shown.sameLand(_terrain!)) {
                          setState(() => _fresh = const []);
                        }
                      },
                    ),
                    pirate: pirate,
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

  /// What the tool in hand can be set to.
  List<Widget> _options(L t, StoryTerrain? terrain) {
    final range = _sizes[_tool];
    if (terrain == null || range == null) return const [];
    final luma = context.luma;
    final pirate = terrain.style == MapStyle.pirate;
    ChoiceChip chip(String label, bool selected, VoidCallback pick) =>
        ChoiceChip(
          label: Text(label),
          selected: selected,
          showCheckmark: false,
          visualDensity: VisualDensity.compact,
          onSelected: (_) => setState(pick),
        );
    return [
      if (_tool == _Tool.pen)
        for (final pen in MapPen.values)
          Tooltip(
            message: pen.label(t),
            child: Semantics(
              button: true,
              selected: _pen == pen,
              label: pen.label(t),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => setState(() => _pen = pen),
                child: Container(
                  width: 30,
                  height: 30,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      width: 2,
                      color: _pen == pen ? luma.accent : Colors.transparent,
                    ),
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: mapPenColor(pen, pirate: pirate),
                      border: Border.all(color: luma.textMuted),
                    ),
                  ),
                ),
              ),
            ),
          ),
      if (_tool == _Tool.line)
        for (final line in MapLine.values)
          chip(line.label(t), _lineKind == line, () => _lineKind = line),
      if (_tool == _Tool.ground)
        for (final ground in MapGround.values)
          chip(ground.label(t), _ground == ground, () => _ground = ground),
      SizedBox(
        width: 130,
        child: Slider(
          value: _size[_tool]!,
          min: range.$1,
          max: range.$2,
          semanticFormatterCallback: (_) => t.storyBrushSize,
          onChanged: (v) => setState(() => _size[_tool] = v),
        ),
      ),
    ];
  }

  Widget _canvas(
    StoryMap map,
    double ratio,
    Widget picture, {
    bool pirate = false,
  }) => LayoutBuilder(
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
                onExit: (_) => _pointer.value = null,
                cursor: _tool == _Tool.move
                    ? SystemMouseCursors.grab
                    : SystemMouseCursors.precise,
                // A Listener, because the viewer around it would win a drag.
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (e) => _down(map, e, part(e.localPosition)),
                  onPointerMove: (e) {
                    _pointer.value = part(e.localPosition);
                    _drag(part(e.localPosition));
                  },
                  onPointerHover: (e) => _pointer.value = part(e.localPosition),
                  onPointerUp: (e) => _up(map, e),
                  onPointerCancel: (e) {
                    _fingers.remove(e.pointer);
                    _letGo();
                  },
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
                                drawing: _tool == _Tool.area
                                    ? _drawing
                                    : const [],
                                strokes: [
                                  ..._fresh,
                                  if (_drawing.isNotEmpty &&
                                      const {
                                        _Tool.coast,
                                        _Tool.land,
                                        _Tool.sea,
                                      }.contains(_tool))
                                    TerrainStroke(
                                      land: _tool != _Tool.sea,
                                      radius: _size[_tool] ?? 0,
                                      points: _drawing,
                                      filled: _tool == _Tool.coast,
                                    ),
                                ],
                                pirate: pirate,
                                color: luma.accent,
                              ),
                            ),
                            CustomPaint(
                              painter: _BrushRing(_pointer, switch (_tool) {
                                _Tool.land ||
                                _Tool.sea ||
                                _Tool.ground => _size[_tool],
                                _Tool.pen => _size[_tool]! / 2,
                                _ => null,
                              }),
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
                          child: _pin(
                            p.pin,
                            p.entry,
                            p.outline,
                            at,
                            fitted,
                            pirate,
                          ),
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
    bool pirate,
  ) {
    final t = L.of(context);
    final desk = StoryDesk.read(context);
    final area = outline.isNotEmpty;
    final label = Text(
      entry.name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: (pirate ? pirateLettering : const TextStyle()).copyWith(
        color: const Color(0xFF241C14),
        fontSize: (area ? 15 : 12) + (pirate ? 2 : 0),
        fontWeight: FontWeight.w700,
        // Dark ink with a pale edge reads on land, sea and any import.
        shadows: [
          for (final o in const [
            Offset(1, 1),
            Offset(-1, -1),
            Offset(1, -1),
            Offset(-1, 1),
          ])
            Shadow(
              color: pirate ? const Color(0xE6F3E3BC) : const Color(0xD9FFFFFF),
              offset: o,
              blurRadius: 1.5,
            ),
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
                          color: pirate
                              ? Color.lerp(entry.type.color, mapInk, .35)
                              : entry.type.color,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: pirate ? mapInk : Colors.white,
                            width: 2,
                          ),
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

/// Shows under the pointer how large the brush is.
class _BrushRing extends CustomPainter {
  const _BrushRing(this.at, this.radius) : super(repaint: at);

  final ValueNotifier<Offset?> at;
  final double? radius;

  @override
  void paint(Canvas canvas, Size size) {
    final at = this.at.value, radius = this.radius;
    if (at == null || radius == null) return;
    final middle = Offset(at.dx * size.width, at.dy * size.height);
    for (final (color, grow) in const [
      (Color(0x99FFFFFF), 1.0),
      (Color(0xCC241C14), 0.0),
    ]) {
      canvas.drawCircle(
        middle,
        radius * size.width + grow,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    }
  }

  @override
  bool shouldRepaint(_BrushRing old) => old.radius != radius;
}

class _Areas extends CustomPainter {
  const _Areas({
    required this.areas,
    required this.drawing,
    required this.strokes,
    required this.pirate,
    required this.color,
  });

  final List<(List<Offset>, Color)> areas;

  /// The border being drawn.
  final List<Offset> drawing;

  /// Land and sea that isn't on the picture yet.
  final List<TerrainStroke> strokes;
  final bool pirate;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    Path path(List<Offset> points, {bool close = false}) => Path()
      ..addPolygon([
        for (final p in points) Offset(p.dx * size.width, p.dy * size.height),
      ], close);
    Paint pen(Color color, double width) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = width;

    for (final stroke in strokes) {
      final fill = switch ((stroke.land, pirate)) {
        (true, true) => const Color(0xE6EFDDB2),
        (true, false) => const Color(0xE6F6F2E8),
        (false, true) => const Color(0xE6DCC492),
        (false, false) => const Color(0xE6B4DAE8),
      };
      if (stroke.filled) {
        canvas
          ..drawPath(path(stroke.points, close: true), Paint()..color = fill)
          ..drawPath(
            path(stroke.points),
            pen(pirate ? mapInk : const Color(0xFF5C93A8), 2),
          );
      } else if (stroke.points.length == 1) {
        canvas.drawCircle(
          Offset(
            stroke.points.single.dx * size.width,
            stroke.points.single.dy * size.height,
          ),
          stroke.radius * size.width,
          Paint()..color = fill,
        );
      } else {
        canvas.drawPath(
          path(stroke.points),
          pen(fill, stroke.radius * size.width * 2),
        );
      }
    }
    for (final (points, color) in areas) {
      final shape = path(points, close: true);
      canvas
        ..drawPath(shape, Paint()..color = color.withValues(alpha: .26))
        ..drawPath(shape, pen(Color.lerp(color, Colors.black, .25)!, 2));
    }
    if (drawing.isNotEmpty) canvas.drawPath(path(drawing), pen(color, 2.5));
  }

  @override
  bool shouldRepaint(_Areas old) => true;
}

const _sampleLines = [
  // Mountains.
  (MapPen.ink, [Offset(.27, .38), Offset(.33, .24)]),
  (MapPen.ink, [Offset(.33, .24), Offset(.39, .38)]),
  (MapPen.ink, [Offset(.33, .24), Offset(.34, .33)]),
  (MapPen.ink, [Offset(.38, .35), Offset(.43, .27)]),
  (MapPen.ink, [Offset(.43, .27), Offset(.49, .4)]),
  // A house.
  (MapPen.ink, [Offset(.54, .38), Offset(.54, .31)]),
  (MapPen.ink, [Offset(.62, .38), Offset(.62, .31)]),
  (MapPen.ink, [Offset(.54, .38), Offset(.62, .38)]),
  (MapPen.brown, [Offset(.525, .32), Offset(.58, .24)]),
  (MapPen.brown, [Offset(.58, .24), Offset(.635, .32)]),
  // Two trees.
  (MapPen.brown, [Offset(.29, .7), Offset(.295, .6)]),
  (MapPen.green, [Offset(.26, .62), Offset(.28, .55), Offset(.33, .6)]),
  (MapPen.brown, [Offset(.36, .68), Offset(.36, .6)]),
  (MapPen.green, [Offset(.33, .61), Offset(.36, .54), Offset(.4, .61)]),
  // Where the treasure is.
  (MapPen.red, [Offset(.57, .62), Offset(.62, .7)]),
  (MapPen.red, [Offset(.62, .62), Offset(.57, .7)]),
  // A boat.
  (
    MapPen.ink,
    [
      Offset(.76, .5),
      Offset(.78, .56),
      Offset(.83, .57),
      Offset(.88, .55),
      Offset(.89, .5),
    ],
  ),
  (MapPen.ink, [Offset(.76, .5), Offset(.89, .5)]),
  (MapPen.ink, [Offset(.82, .5), Offset(.82, .34)]),
  (MapPen.ink, [Offset(.82, .34), Offset(.88, .46)]),
  (MapPen.ink, [Offset(.88, .46), Offset(.82, .46)]),
  // Waves.
  (
    MapPen.blue,
    [Offset(.75, .24), Offset(.77, .2), Offset(.79, .24), Offset(.81, .2)],
  ),
  (
    MapPen.blue,
    [Offset(.08, .84), Offset(.1, .8), Offset(.12, .84), Offset(.14, .8)],
  ),
];

/// A small island that shows what a style looks like.
StoryTerrain _sample(MapStyle style) => StoryTerrain(
  seed: 3,
  land: 0,
  style: style,
  strokes: const [
    TerrainStroke(
      land: true,
      radius: 0,
      filled: true,
      points: [
        Offset(.2, .3),
        Offset(.34, .17),
        Offset(.5, .24),
        Offset(.63, .2),
        Offset(.7, .36),
        Offset(.62, .5),
        Offset(.7, .66),
        Offset(.56, .8),
        Offset(.42, .7),
        Offset(.3, .76),
        Offset(.17, .6),
        Offset(.24, .46),
      ],
    ),
    TerrainStroke(land: true, radius: .035, points: [Offset(.84, .76)]),
  ],
  marks: [
    MapMark.ground(MapGround.grass, const [
      Offset(.24, .62),
      Offset(.4, .58),
      Offset(.55, .7),
    ], .06),
    MapMark.line(MapLine.river, const [
      Offset(.42, .36),
      Offset(.44, .48),
      Offset(.38, .56),
      Offset(.42, .72),
    ], .009),
    MapMark.line(MapLine.route, const [
      Offset(.3, .5),
      Offset(.36, .47),
      Offset(.5, .53),
      Offset(.56, .6),
    ], .007),
    for (final (pen, points) in _sampleLines)
      MapMark.pen(pen, points, pen == MapPen.red ? .01 : .006),
  ],
);

final _samples = {
  for (final style in const [MapStyle.modern, MapStyle.pirate])
    style: _sample(style),
};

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
  MapStyle _style = MapStyle.modern;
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
            ? StoryTerrain(
                seed: math.Random().nextInt(1 << 30),
                land: 0,
                style: _style,
              )
            : null,
        picture: _picture,
      ),
    );
  }

  Widget _styleCard(MapStyle style, StoryTerrain sample) {
    final luma = context.luma;
    final selected = _style == style;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() => _style = style),
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              width: 2,
              color: selected ? luma.accent : luma.border,
            ),
          ),
          child: Column(
            children: [
              AspectRatio(
                aspectRatio: StoryTerrain.aspectRatio,
                child: MapPicture(terrain: sample),
              ),
              const SizedBox(height: 6),
              Text(
                style.label(L.of(context)),
                style: TextStyle(
                  color: selected ? luma.textPrimary : luma.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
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
              if (picture == null) ...[
                Row(
                  children: [
                    for (final (i, MapEntry(key: style, value: sample))
                        in _samples.entries.indexed) ...[
                      if (i > 0) const SizedBox(width: 12),
                      Expanded(child: _styleCard(style, sample)),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  t.storyBlankMap,
                  style: TextStyle(color: luma.textMuted, fontSize: 12.5),
                ),
              ] else
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: AspectRatio(
                    aspectRatio: StoryTerrain.aspectRatio,
                    child: Image.memory(picture, fit: BoxFit.contain),
                  ),
                ),
              const SizedBox(height: 6),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: _choosing
                      ? null
                      : picture == null
                      ? _import
                      : () => setState(() => _picture = null),
                  icon: Icon(
                    picture == null ? Icons.image_rounded : Icons.draw_rounded,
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
