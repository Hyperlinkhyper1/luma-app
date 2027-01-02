import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show NumberFormat;

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/storymaker_database.dart';
import '../model/map_mark.dart';
import '../model/story_data.dart';
import '../model/story_kind.dart';
import '../model/story_terrain.dart';
import 'map_art.dart';
import 'map_globe.dart';
import 'map_symbols.dart';
import 'story_desk.dart';
import 'story_labels.dart';
import 'story_parts.dart';
import 'xaero_import.dart';

enum _Tool {
  move,
  pin,
  area,
  measure,
  coast,
  land,
  sea,
  ground,
  fill,
  pick,
  scatter,
  symbol,
  pen,
  line,
  text,
  erase;

  /// Whether it changes the drawing instead of what is pinned on it.
  bool get draws => index >= coast.index;
}

enum _View { flat, split, globe }

typedef _Placed = ({StoryPin pin, StoryEntry entry, List<Offset> outline});

/// How small and large each tool goes, as a part of the map's width.
const _sizes = {
  _Tool.land: (.004, .1),
  _Tool.sea: (.004, .1),
  _Tool.ground: (.008, .1),
  _Tool.scatter: (.008, .12),
  _Tool.symbol: (.015, .14),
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
    _Tool.scatter: .035,
    _Tool.symbol: .045,
    _Tool.pen: .003,
    _Tool.line: .004,
    _Tool.text: .026,
  };
  MapPen _pen = MapPen.ink;
  MapLine _lineKind = MapLine.river;
  MapGround _ground = MapGround.forest;
  MapScatter _scatter = MapScatter.mountains;
  MapSymbol _symbol = MapSymbol.city;

  /// How large scattered mountains and trees are.
  double _scale = 1;

  /// Whether a new text gets a plate around it.
  bool _plate = false;

  _View _shape = _View.flat;
  MapLook _look = const MapLook();
  bool _names = true;
  bool _pins = true;
  bool _areas = true;
  final _focus = FocusNode(debugLabel: 'story map');

  /// The coasts and grounds that are on screen.
  MapInkLand? _land;

  /// Doubles each time the map is drawn too coarsely for how close it is.
  double _zoom = 1;

  /// The map as the globe wears it, and what that was made from.
  ui.Picture? _surface;
  List<Object?> _surfaceOf = const [];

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
      _land = null;
      _surface = null;
      _surfaceOf = const [];
      if (map.imageId != null && (_tool.draws || _tool == _Tool.measure)) {
        _tool = _Tool.move;
      }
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
    _focus.dispose();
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
    var hit = _markAt(at, (m) => !m.kind.spread);
    // What covers a stretch only goes when it was aimed at.
    if (hit < 0 && first) {
      hit = _markAt(
        at,
        (m) => m.scatter != null && m.scatter != MapScatter.clear,
      );
      if (hit < 0) {
        final ground = _land?.groundAt(at);
        hit = _terrain!.marks.lastIndexWhere(
          (m) =>
              m.ground != null &&
              m.ground == ground &&
              (m.kind == MapMarkKind.fill ||
                  m.touches(at, StoryTerrain.aspectRatio)),
        );
      }
    }
    if (hit < 0) return;
    setState(
      () => _terrain = _terrain!.copyWith(
        marks: [..._terrain!.marks]..removeAt(hit),
      ),
    );
  }

  void _down(StoryMap map, PointerDownEvent event, Offset at) {
    if (event.buttons != kPrimaryButton) return;
    _focus.requestFocus();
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
      case _Tool.text || _Tool.symbol:
        final symbols = _tool == _Tool.symbol;
        final hit = _markAt(
          at,
          (m) => m.kind.single && (m.kind == MapMarkKind.symbol) == symbols,
        );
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
      _Tool.land ||
      _Tool.sea ||
      _Tool.ground ||
      _Tool.scatter => math.min(size / 3, .01),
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
      _Tool.scatter => [
        MapMark.scatter(_scatter, _drawing, size, scale: _scale),
      ],
      _Tool.symbol => [MapMark.symbol(_symbol, _drawing.last, size)],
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
    final written = mark == null
        ? MapMark.text(text, at, _size[_Tool.text]!, plate: _plate)
        : before.marks[mark].written(text);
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
      } else if (held != null && _tool == _Tool.text) {
        unawaited(_write(map, _heldFrom, mark: held));
      }
      return;
    }
    if (_drawing.isNotEmpty) _finish(map);
  }

  void _finish(StoryMap map) {
    // What was measured stays up until something else is done.
    if (_tool == _Tool.measure) return;
    if (_tool == _Tool.fill || _tool == _Tool.pick) {
      final at = _drawing.first, land = _land;
      setState(() => _drawing = const []);
      if (land == null) return;
      final here = land.groundAt(at), dry = land.coast.isLand(at);
      if (_tool == _Tool.pick) {
        setState(() {
          _ground = here ?? (dry ? MapGround.grass : MapGround.deep);
          _tool = _Tool.ground;
        });
      } else if (here != _ground && dry != _ground.wet) {
        _commit(
          map,
          _terrain!.copyWith(
            marks: [..._terrain!.marks, MapMark.fill(_ground, at)],
          ),
        );
      }
      return;
    }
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
  void initState() {
    super.initState();
    _view.addListener(() {
      final close = _view.value.getMaxScaleOnAxis();
      var zoom = 1.0;
      while (zoom < close * .8) {
        zoom *= 2;
      }
      if (zoom != _zoom) setState(() => _zoom = zoom);
    });
  }

  void _take(_Tool tool) => setState(() {
    _tool = tool;
    _drawing = const [];
    if (tool != _Tool.move && _shape == _View.globe) _shape = _View.split;
  });

  void _resize(double by) {
    final range = _sizes[_tool];
    if (range == null) return;
    setState(
      () => _size[_tool] = (_size[_tool]! * by).clamp(range.$1, range.$2),
    );
  }

  Future<void> _askSpan(StoryMap map) async {
    final t = L.of(context);
    final text = await askStoryName(
      context,
      title: t.storyMapSpanTitle,
      initial: _terrain!.span.round().toString(),
      action: t.commonSave,
    );
    final span = double.tryParse(text?.replaceAll(',', '.') ?? '');
    if (!mounted || _mapId != map.id || span == null) return;
    if (!span.isFinite || span <= 0) return;
    _commit(map, _terrain!.copyWith(span: span));
  }

  List<_Placed> _placed(StoryData data, StoryMap map) => [
    for (final p in data.pins)
      if (p.mapId == map.id)
        if (data.entry(p.entryId) case final entry?)
          (pin: p, entry: entry, outline: decodeOutline(p.outline)),
  ];

  bool _shows(_Placed p) => p.outline.isEmpty ? _pins : _areas;

  void _paintAreas(Canvas canvas, Size size, List<_Placed> placed) => _Areas(
    areas: [
      for (final p in placed)
        if (_areas && p.outline.isNotEmpty) (p.outline, p.entry.type.color),
    ],
    drawing: const [],
    strokes: const [],
    style: _terrain!.style,
    color: Colors.black,
    thick: size.width / 1000,
  ).paint(canvas, size);

  /// Draws the map for the globe again when something on it has changed.
  ui.Picture? _dress(StoryData data, List<_Placed> placed) {
    final land = _land, terrain = _terrain;
    if (land == null || terrain == null) return null;
    final from = [land, terrain.marks, data.pins, _look, _areas];
    var same = from.length == _surfaceOf.length;
    for (var i = 0; same && i < from.length; i++) {
      same = i == 3
          ? from[i] == _surfaceOf[i]
          : identical(from[i], _surfaceOf[i]);
    }
    if (same || _held != null) return _surface;
    _surfaceOf = from;
    return _surface = recordMap(
      land,
      terrain.marks,
      _look,
      MapGlobe.surfaceSize,
      (canvas) => _paintAreas(canvas, MapGlobe.surfaceSize, placed),
    );
  }

  Future<void> _export(StoryMap map, List<_Placed> placed) async {
    final t = L.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final land = _land, terrain = _terrain;
    if (land == null || terrain == null) return;
    const size = Size(2880, 2880 / StoryTerrain.aspectRatio);
    try {
      final picture = recordMap(land, terrain.marks, _look, size, (canvas) {
        _paintAreas(canvas, size, placed);
        for (final p in placed) {
          if (_shows(p)) _paintPin(canvas, size, p, terrain.style);
        }
      });
      final image = await picture.toImage(
        size.width.round(),
        size.height.round(),
      );
      picture.dispose();
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final bytes = png!.buffer.asUint8List();
      final mobile = Platform.isAndroid;
      final name = map.name.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1f]'), '_');
      final path = await FilePicker.saveFile(
        dialogTitle: t.storySaveMapPicture,
        fileName: '$name.png',
        type: FileType.custom,
        allowedExtensions: const ['png'],
        bytes: mobile ? bytes : null,
      );
      if (path == null) return;
      if (!mobile) await File(path).writeAsBytes(bytes, flush: true);
      messenger.showSnackBar(SnackBar(content: Text(t.commonSaved)));
    } on Exception {
      messenger.showSnackBar(SnackBar(content: Text(t.storySaveMapFailed)));
    }
  }

  void _paintPin(Canvas canvas, Size size, _Placed p, MapStyle style) {
    final at = Offset(p.pin.x * size.width, p.pin.y * size.height);
    final area = p.outline.isNotEmpty;
    if (!area) {
      canvas
        ..drawCircle(at, 17, Paint()..color = mapHalo(style))
        ..drawCircle(at, 13, Paint()..color = p.entry.type.color);
    }
    if (!_names) return;
    final text = TextPainter(
      text: TextSpan(
        text: p.entry.name,
        style: _nameStyle(style, area: area, grow: 2.2),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    text
      ..paint(
        canvas,
        at + Offset(-text.width / 2, area ? -text.height / 2 : 20),
      )
      ..dispose();
  }

  TextStyle _nameStyle(MapStyle style, {required bool area, double grow = 1}) =>
      (style.inked ? pirateLettering : const TextStyle()).copyWith(
        color: mapLineColor(style),
        fontSize: ((area ? 15 : 12) + (style.inked ? 2 : 0)) * grow,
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
              color: mapHalo(style),
              offset: o * grow,
              blurRadius: 1.5 * grow,
            ),
        ],
      );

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
    final placed = _placed(data, map);
    // Only a printed map can be wrapped around a ball.
    final round = terrain != null && !terrain.style.inked;
    final shape = round ? _shape : _View.flat;
    final surface = shape == _View.flat ? null : _dress(data, placed);
    final tools = [
      (_Tool.move, Icons.pan_tool_alt_rounded, t.storyToolMove),
      (_Tool.pin, Icons.add_location_alt_rounded, t.storyToolPin),
      (_Tool.area, Icons.gesture_rounded, t.storyToolArea),
      if (terrain != null) ...[
        (_Tool.measure, Icons.straighten_rounded, t.storyToolMeasure),
        (_Tool.pen, Icons.draw_rounded, t.storyToolPen),
        (_Tool.coast, Icons.polyline_rounded, t.storyToolCoast),
        (_Tool.land, Icons.landscape_rounded, t.storyToolLand),
        (_Tool.sea, Icons.water_rounded, t.storyToolSea),
        (_Tool.ground, Icons.grass_rounded, t.storyToolGround),
        (_Tool.fill, Icons.format_color_fill_rounded, t.storyToolFill),
        (_Tool.pick, Icons.colorize_rounded, t.storyToolPick),
        (_Tool.scatter, Icons.forest_rounded, t.storyToolScatter),
        (_Tool.symbol, Icons.castle_rounded, t.storyToolSymbol),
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
      _Tool.measure => t.storyMeasureHint,
      _Tool.fill => t.storyFillHint,
      _Tool.pick => t.storyPickHint,
      _Tool.scatter => t.storyScatterHint,
      _Tool.symbol => t.storySymbolHint,
      _ => null,
    };

    Widget hintText(String hint) =>
        Text(hint, style: TextStyle(color: luma.textMuted, fontSize: 12.5));

    Widget page({required bool wide}) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _MapBar(
          wide: wide,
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
                onChanged: (id) => desk.go(StoryPlaceRef(StorySection.map, id)),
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
                onTap: () => _take(tool),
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
                      PopupMenuItem(value: style, child: Text(style.label(t))),
                ],
              ),
            ],
            _showMenu(t, map, terrain),
            if (round)
              for (final (view, icon, label) in [
                (_View.flat, Icons.map_outlined, t.storyViewFlat),
                (_View.split, Icons.vertical_split_outlined, t.storyViewSplit),
                (_View.globe, Icons.public_rounded, t.storyViewGlobe),
              ])
                QuietIcon(
                  icon: icon,
                  tooltip: label,
                  size: 20,
                  selected: shape == view,
                  onTap: () => setState(() {
                    _shape = view;
                    if (view == _View.globe) {
                      _tool = _Tool.move;
                      _drawing = const [];
                    }
                  }),
                ),
            QuietIcon(
              icon: Icons.center_focus_strong_rounded,
              tooltip: t.storyResetView,
              size: 20,
              onTap: () => _view.value = Matrix4.identity(),
            ),
            if (terrain != null)
              QuietIcon(
                icon: Icons.save_alt_rounded,
                tooltip: t.storySaveMapPicture,
                size: 20,
                onTap: _land == null ? null : () => _export(map, placed),
              ),
          ],
        ),
        if (!wide) ...[
          if (_options(t, map, terrain, wide: false) case final options
              when options.isNotEmpty)
            _MapBar(wide: false, children: options),
          if (hint != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: hintText(hint),
            ),
        ],
        Expanded(
          child: _beside(
            shape,
            surface,
            placed,
            desk.openEntry,
            panel: !wide
                ? null
                : ListView(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
                    children: [
                      if (hint != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: hintText(hint),
                        ),
                      ..._options(t, map, terrain, wide: true),
                    ],
                  ),
            map: terrain != null
                ? _canvas(
                    map,
                    StoryTerrain.aspectRatio,
                    MapPicture(
                      key: ValueKey(map.id),
                      terrain: terrain,
                      begun: begun,
                      look: _look,
                      zoom: _zoom,
                      onLandReady: (shown, land) => setState(() {
                        _land = land;
                        if (shown.sameLand(_terrain!)) _fresh = const [];
                      }),
                    ),
                    style: terrain.style,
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

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyZ, control: true): () =>
            _step(map, _undo, _redo),
        const SingleActivator(LogicalKeyboardKey.keyY, control: true): () =>
            _step(map, _redo, _undo),
        const SingleActivator(
          LogicalKeyboardKey.keyZ,
          control: true,
          shift: true,
        ): () =>
            _step(map, _redo, _undo),
        const CharacterActivator('['): () => _resize(1 / 1.15),
        const CharacterActivator(']'): () => _resize(1.15),
      },
      child: Focus(
        focusNode: _focus,
        child: LayoutBuilder(
          builder: (_, box) =>
              page(wide: terrain != null && box.maxWidth >= 820),
        ),
      ),
    );
  }

  /// The flat map, the globe or both, with the settings on the side.
  Widget _beside(
    _View shape,
    ui.Picture? surface,
    List<_Placed> placed,
    ValueChanged<int> open, {
    required Widget? panel,
    required Widget map,
  }) => Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(
        child: LayoutBuilder(
          builder: (_, box) {
            final all = Offset.zero & box.biggest;
            final beside = all.width >= all.height;
            final split = shape == _View.split;
            final flat = !split
                ? all
                : beside
                ? Rect.fromLTWH(0, 0, all.width / 2, all.height)
                : Rect.fromLTWH(0, 0, all.width, all.height / 2);
            final globe = !split
                ? all
                : beside
                ? flat.shift(Offset(flat.width, 0))
                : flat.shift(Offset(0, flat.height));
            return Stack(
              children: [
                // Kept while only the globe shows, because it makes the map.
                Positioned.fromRect(
                  key: const ValueKey('flat'),
                  rect: flat,
                  child: Offstage(
                    offstage: shape == _View.globe,
                    child: ClipRect(child: map),
                  ),
                ),
                if (shape != _View.flat)
                  Positioned.fromRect(
                    key: const ValueKey('globe'),
                    rect: globe,
                    child: MapGlobe(
                      surface: surface,
                      onOpen: open,
                      pins: [
                        for (final p in placed)
                          if (_shows(p) && (_names || p.outline.isEmpty))
                            GlobePin(
                              p.entry.id,
                              _names ? p.entry.name : '',
                              Offset(p.pin.x, p.pin.y),
                              p.entry.type.color,
                              dot: p.outline.isEmpty,
                            ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
      if (panel != null)
        Container(
          width: 212,
          decoration: BoxDecoration(
            border: BorderDirectional(
              start: BorderSide(color: context.luma.border),
            ),
          ),
          child: panel,
        ),
    ],
  );

  /// What is shown of the map.
  Widget _showMenu(L t, StoryMap map, StoryTerrain? terrain) {
    CheckedPopupMenuItem<VoidCallback> item(
      String label,
      bool on,
      VoidCallback turn,
    ) => CheckedPopupMenuItem(value: turn, checked: on, child: Text(label));
    MapLook look({bool? relief, bool? grid, bool? lines}) => MapLook(
      relief: relief ?? _look.relief,
      grid: grid ?? _look.grid,
      lines: lines ?? _look.lines,
    );
    return PopupMenuButton<VoidCallback>(
      tooltip: t.storyShow,
      icon: const Icon(Icons.layers_rounded, size: 20),
      iconColor: context.luma.textSecondary,
      onSelected: (turn) => setState(turn),
      itemBuilder: (_) => [
        item(t.storyShowNames, _names, () => _names = !_names),
        item(t.storyShowPins, _pins, () => _pins = !_pins),
        item(t.storyShowAreas, _areas, () => _areas = !_areas),
        if (terrain != null) ...[
          item(
            t.storyShowLines,
            _look.lines,
            () => _look = look(lines: !_look.lines),
          ),
          item(
            t.storyShowGrid,
            _look.grid,
            () => _look = look(grid: !_look.grid),
          ),
          if (terrain.style == MapStyle.modern)
            item(
              t.storyShowRelief,
              _look.relief,
              () => _look = look(relief: !_look.relief),
            ),
          const PopupMenuDivider(),
          item(
            t.storyRuggedCoasts,
            terrain.rugged,
            () => _commit(map, _terrain!.copyWith(rugged: !_terrain!.rugged)),
          ),
        ],
      ],
    );
  }

  /// What the tool in hand can be set to.
  List<Widget> _options(
    L t,
    StoryMap map,
    StoryTerrain? terrain, {
    required bool wide,
  }) {
    final range = _sizes[_tool];
    if (terrain == null) return const [];
    final luma = context.luma;
    final style = terrain.style;
    final sheet = style == MapStyle.pirate
        ? const Color(0xFFF1DDB0)
        : style == MapStyle.ink
        ? Colors.white
        : mapGroundColor(MapGround.grass, style);
    String km(double part) => NumberFormat.decimalPattern(t.localeName).format(
      part * terrain.span >= 10
          ? (part * terrain.span).round()
          : double.parse((part * terrain.span).toStringAsFixed(1)),
    );
    if (_tool == _Tool.measure) {
      var far = 0.0;
      for (var i = 1; i < _drawing.length; i++) {
        far += _apart(_drawing[i - 1], _drawing[i]);
      }
      return [
        Text(
          t.storyDistance(km(far)),
          style: TextStyle(
            color: luma.textPrimary,
            fontSize: wide ? 22 : 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        TextButton(
          onPressed: () => _askSpan(map),
          child: Text(t.storyMapSpan(km(1))),
        ),
      ];
    }

    /// A row with an example in the panel, a chip above a small map.
    Widget choice(
      String label,
      Widget example,
      bool selected,
      VoidCallback pick,
    ) => wide
        ? Semantics(
            button: true,
            selected: selected,
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => setState(pick),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  color: selected ? luma.accentSubtle : null,
                ),
                child: Row(
                  children: [
                    example,
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        label,
                        style: TextStyle(
                          color: selected
                              ? luma.textPrimary
                              : luma.textSecondary,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          )
        : ChoiceChip(
            avatar: example,
            label: Text(label),
            selected: selected,
            showCheckmark: false,
            visualDensity: VisualDensity.compact,
            onSelected: (_) => setState(pick),
          );
    Widget swatch(Color color) => Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: luma.border),
      ),
    );
    Widget sample(MapScatter kind) => Container(
      width: wide ? 34 : 20,
      height: wide ? 30 : 20,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: kind == MapScatter.waves && !style.inked
            ? mapGroundColor(MapGround.shallow, style)
            : sheet,
        borderRadius: BorderRadius.circular(6),
      ),
      child: kind == MapScatter.clear
          ? Icon(
              Icons.close_rounded,
              size: wide ? 20 : 14,
              color: mapLineColor(style),
            )
          : MapSample.scatter(kind, style: style),
    );
    Widget slider(
      String label,
      double value,
      (double, double) range,
      ValueChanged<double> set,
    ) {
      final slider = SizedBox(
        width: wide ? null : 130,
        child: Slider(
          value: value,
          min: range.$1,
          max: range.$2,
          semanticFormatterCallback: (_) => label,
          onChanged: (v) => setState(() => set(v)),
        ),
      );
      if (!wide) return Tooltip(message: label, child: slider);
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(color: luma.textMuted, fontSize: 12)),
            slider,
          ],
        ),
      );
    }

    List<Widget> together(List<Widget> children) =>
        wide ? [Wrap(spacing: 6, runSpacing: 6, children: children)] : children;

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
        ...together([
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
                        color: mapPenColor(pen, style),
                        border: Border.all(color: luma.textMuted),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      if (_tool == _Tool.line)
        ...together([
          for (final line in MapLine.values)
            chip(line.label(t), _lineKind == line, () => _lineKind = line),
        ]),
      if (_tool == _Tool.text)
        ...together([
          chip(t.storyTextPlain, !_plate, () => _plate = false),
          chip(t.storyTextPlate, _plate, () => _plate = true),
        ]),
      if (_tool == _Tool.ground || _tool == _Tool.fill)
        for (final ground in const [
          MapGround.deep,
          MapGround.shallow,
          MapGround.sand,
          MapGround.grass,
          MapGround.forest,
          MapGround.jungle,
          MapGround.desert,
          MapGround.swamp,
          MapGround.tundra,
          MapGround.rock,
          MapGround.snow,
          MapGround.lake,
        ])
          choice(
            ground.label(t),
            swatch(mapGroundColor(ground, style)),
            _ground == ground,
            () => _ground = ground,
          ),
      if (_tool == _Tool.scatter)
        for (final kind in MapScatter.values)
          choice(
            kind.label(t),
            sample(kind),
            _scatter == kind,
            () => _scatter = kind,
          ),
      if (_tool == _Tool.symbol)
        ...together([
          for (final symbol in MapSymbol.values)
            Tooltip(
              message: symbol.label(t),
              child: Semantics(
                button: true,
                selected: _symbol == symbol,
                label: symbol.label(t),
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => setState(() => _symbol = symbol),
                  child: Container(
                    width: wide ? 56 : 40,
                    height: wide ? 56 : 40,
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: sheet,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        width: 2.5,
                        color: _symbol == symbol
                            ? luma.accent
                            : Colors.transparent,
                      ),
                    ),
                    child: MapSample.symbol(symbol, style: style),
                  ),
                ),
              ),
            ),
        ]),
      if (range != null)
        slider(
          _tool == _Tool.symbol || _tool == _Tool.text
              ? t.storySymbolSize
              : t.storyBrushSize,
          _size[_tool]!,
          range,
          (v) => _size[_tool] = v,
        ),
      if (_tool == _Tool.scatter && _scatter != MapScatter.clear)
        slider(t.storySymbolSize, _scale, (.5, 2.2), (v) => _scale = v),
    ];
  }

  Widget _canvas(
    StoryMap map,
    double ratio,
    Widget picture, {
    MapStyle style = MapStyle.atlas,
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
      final pins = _placed(data, map).where(_shows).toList();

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
                                drawing:
                                    _tool == _Tool.area ||
                                        _tool == _Tool.measure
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
                                style: style,
                                color: luma.accent,
                              ),
                            ),
                            CustomPaint(
                              painter: _BrushRing(_pointer, switch (_tool) {
                                _Tool.land ||
                                _Tool.sea ||
                                _Tool.ground ||
                                _Tool.scatter => _size[_tool],
                                _Tool.pen || _Tool.symbol => _size[_tool]! / 2,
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
                            style,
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
    MapStyle style,
  ) {
    final t = L.of(context);
    final desk = StoryDesk.read(context);
    final area = outline.isNotEmpty;
    if (area && !_names) return const SizedBox.shrink();
    final label = !_names
        ? const SizedBox.shrink()
        : Text(
            entry.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: _nameStyle(style, area: area),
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
                          color: style == MapStyle.pirate
                              ? Color.lerp(entry.type.color, mapInk, .35)
                              : entry.type.color,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: style.inked
                                ? mapLineColor(style)
                                : Colors.white,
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

/// The buttons above a map. Without room for them all they move sideways, so
/// the map keeps its height.
class _MapBar extends StatelessWidget {
  const _MapBar({required this.wide, required this.children});

  final bool wide;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => wide
      ? Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 12, 8),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: children,
          ),
        )
      : SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 8, 12, 6),
          child: Row(spacing: 6, children: children),
        );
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
    required this.style,
    required this.color,
    this.thick = 1,
  });

  final List<(List<Offset>, Color)> areas;

  /// The border being drawn.
  final List<Offset> drawing;

  /// Land and sea that isn't on the picture yet.
  final List<TerrainStroke> strokes;
  final MapStyle style;
  final Color color;

  /// Makes lines thicker on a larger picture.
  final double thick;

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
      final fill =
          (stroke.land
                  ? switch (style) {
                      MapStyle.pirate => const Color(0xFFEFDDB2),
                      MapStyle.ink => Colors.white,
                      _ => mapGroundColor(MapGround.grass, style),
                    }
                  : switch (style) {
                      MapStyle.pirate => const Color(0xFFDCC492),
                      MapStyle.ink => const Color(0xFFEDF0F2),
                      _ => mapGroundColor(MapGround.shallow, style),
                    })
              .withValues(alpha: .9);
      if (stroke.filled) {
        canvas
          ..drawPath(path(stroke.points, close: true), Paint()..color = fill)
          ..drawPath(path(stroke.points), pen(mapLineColor(style), 2));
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
        ..drawPath(
          shape,
          pen(Color.lerp(color, Colors.black, .25)!, 2 * thick),
        );
    }
    if (drawing.isNotEmpty) canvas.drawPath(path(drawing), pen(color, 2.5));
  }

  @override
  bool shouldRepaint(_Areas old) => true;
}

/// A small world that shows what a style looks like.
StoryTerrain _sample(MapStyle style) => StoryTerrain(
  seed: 3,
  land: 0,
  style: style,
  rugged: true,
  strokes: const [
    TerrainStroke(
      land: true,
      radius: 0,
      filled: true,
      points: [
        Offset(.14, .3),
        Offset(.3, .13),
        Offset(.5, .2),
        Offset(.66, .16),
        Offset(.74, .36),
        Offset(.64, .5),
        Offset(.72, .68),
        Offset(.56, .84),
        Offset(.42, .74),
        Offset(.28, .82),
        Offset(.13, .62),
        Offset(.2, .46),
      ],
    ),
    TerrainStroke(land: true, radius: .045, points: [Offset(.86, .74)]),
  ],
  marks: [
    if (!style.inked) ...[
      MapMark.ground(MapGround.forest, const [
        Offset(.2, .6),
        Offset(.32, .62),
        Offset(.36, .72),
      ], .07),
      MapMark.ground(MapGround.desert, const [
        Offset(.58, .58),
        Offset(.6, .74),
      ], .07),
      MapMark.ground(MapGround.rock, const [
        Offset(.26, .32),
        Offset(.44, .34),
        Offset(.54, .4),
      ], .055),
      MapMark.ground(MapGround.snow, const [
        Offset(.32, .32),
        Offset(.42, .34),
      ], .022),
    ] else ...[
      MapMark.scatter(
        MapScatter.mountains,
        const [Offset(.28, .34), Offset(.42, .36), Offset(.56, .32)],
        .035,
        scale: 1.7,
      ),
      MapMark.scatter(
        MapScatter.forest,
        const [Offset(.22, .62), Offset(.32, .68)],
        .05,
        scale: 1.6,
      ),
      MapMark.scatter(
        MapScatter.waves,
        const [Offset(.8, .2), Offset(.92, .42)],
        .05,
        scale: 1.8,
      ),
      MapMark.symbol(MapSymbol.city, const Offset(.58, .56), .1),
      MapMark.symbol(MapSymbol.ship, const Offset(.85, .5), .1),
    ],
    MapMark.line(MapLine.river, const [
      Offset(.42, .42),
      Offset(.46, .52),
      Offset(.42, .62),
      Offset(.46, .8),
    ], .008),
  ],
);

final _samples = {
  for (final style in const [MapStyle.modern, MapStyle.pirate, MapStyle.ink])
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

  Future<void> _importXaero() async {
    final made = await showDialog<({String name, Uint8List picture})>(
      context: context,
      builder: (_) => const XaeroImportDialog(),
    );
    if (made == null || !mounted) return;
    setState(() => _picture = made.picture);
    if (_name.text.trim().isEmpty) _name.text = made.name;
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
                rugged: true,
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
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  style.label(L.of(context)),
                  maxLines: 1,
                  style: TextStyle(
                    color: selected ? luma.textPrimary : luma.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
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
        width: 560,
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
              Wrap(
                children: [
                  TextButton.icon(
                    onPressed: _choosing
                        ? null
                        : picture == null
                        ? _import
                        : () => setState(() => _picture = null),
                    icon: Icon(
                      picture == null
                          ? Icons.image_rounded
                          : Icons.draw_rounded,
                      size: 18,
                    ),
                    label: Text(
                      picture == null ? t.storyUsePicture : t.storyDrawInstead,
                    ),
                  ),
                  if (picture == null && canImportXaero)
                    TextButton.icon(
                      onPressed: _choosing ? null : _importXaero,
                      icon: const Icon(Icons.travel_explore_rounded, size: 18),
                      label: Text(t.storyXaeroImport),
                    ),
                ],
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
