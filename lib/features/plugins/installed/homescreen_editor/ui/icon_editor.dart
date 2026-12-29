import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../homescreen_models.dart';
import '../homescreen_repository.dart';
import '../view/icon_view.dart';
import '../view/symbols.dart';
import 'fields.dart';
import 'target_picker.dart';

/// Opens the icon editor. Null when the user cancels.
Future<IconDesign?> editIcon(
  BuildContext context,
  HomescreenRepository repository,
  HomeShortcut shortcut,
) => showDialog<IconDesign>(
  context: context,
  barrierDismissible: false,
  builder: (_) => Dialog(
    insetPadding: const EdgeInsets.all(20),
    clipBehavior: Clip.antiAlias,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 940, maxHeight: 700),
      child: IconEditor(repository: repository, shortcut: shortcut),
    ),
  ),
);

/// Tiles to start from, or to put behind the layers that are there.
const _tiles = [
  IconDesign(),
  IconDesign(color: 0xFFF4F1EA),
  IconDesign(fill: IconFill.gradient, color: 0xFF3E2A6E, color2: 0xFFE93D82),
  IconDesign(fill: IconFill.gradient, color: 0xFF1E90FF, color2: 0xFF12D8C4),
  IconDesign(
    fill: IconFill.gradient,
    color: 0xFFFFC53D,
    color2: 0xFFF7583B,
    angle: 160,
  ),
  IconDesign(
    color: 0x33FFFFFF,
    borderWidth: 0.02,
    borderColor: 0x66FFFFFF,
    shadow: false,
  ),
  IconDesign(color: 0xFF14532D, radius: 0.5),
  IconDesign(fill: IconFill.none, shadow: false),
];

class IconEditor extends StatefulWidget {
  const IconEditor({
    super.key,
    required this.repository,
    required this.shortcut,
  });

  final HomescreenRepository repository;
  final HomeShortcut shortcut;

  @override
  State<IconEditor> createState() => _IconEditorState();
}

class _IconEditorState extends State<IconEditor> {
  late IconDesign _design = widget.shortcut.icon;
  late int? _selected = _design.layers.isEmpty
      ? null
      : _design.layers.length - 1;
  final _undo = <IconDesign>[];
  bool _changing = false;
  bool _drawing = false;
  int _brushColor = 0xFFFFFFFF;
  double _brushWidth = 0.07;
  String _search = '';
  final _text = TextEditingController();

  IconLayer? get _layer {
    final index = _selected;
    return index == null || index >= _design.layers.length
        ? null
        : _design.layers[index];
  }

  @override
  void initState() {
    super.initState();
    _showText();
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _showText() {
    final layer = _layer;
    if (layer?.type == IconLayerType.text) _text.text = layer!.value;
  }

  /// [step] is one of many changes that belong together, such as a drag.
  void _set(IconDesign design, {bool step = false}) => setState(() {
    if (!_changing) _undo.add(_design);
    _changing = step;
    _design = design;
  });

  void _end() => _changing = false;

  void _undoLast() => setState(() {
    _design = _undo.removeLast();
    _changing = false;
    if ((_selected ?? 0) >= _design.layers.length) {
      _selected = _design.layers.isEmpty ? null : _design.layers.length - 1;
    }
    _showText();
  });

  void _select(int? index) => setState(() {
    _selected = index;
    _drawing = false;
    _showText();
  });

  void _add(IconLayer layer) {
    _set(_design.copyWith(layers: [..._design.layers, layer]));
    _select(_design.layers.length - 1);
  }

  void _change(
    IconLayer Function(IconLayer layer) change, {
    bool step = false,
  }) {
    final index = _selected;
    final layer = _layer;
    if (index == null || layer == null) return;
    _set(
      _design.copyWith(layers: [..._design.layers]..[index] = change(layer)),
      step: step,
    );
  }

  void _remove(int index) {
    _set(_design.copyWith(layers: [..._design.layers]..removeAt(index)));
    _select(_design.layers.isEmpty ? null : _design.layers.length - 1);
  }

  void _reorder(int from, int to) {
    final layers = [..._design.layers];
    layers.insert(to, layers.removeAt(from));
    _set(_design.copyWith(layers: layers));
    _select(to);
  }

  Future<void> _addPicture() async {
    final path = await pickPicture(widget.repository);
    if (path != null && mounted) {
      _add(IconLayer(type: IconLayerType.image, value: path, scale: 0.8));
    }
  }

  void _startDrawing() {
    if (_layer?.type != IconLayerType.drawing) {
      final index = _design.layers.indexWhere(
        (layer) => layer.type == IconLayerType.drawing,
      );
      if (index < 0) {
        _add(const IconLayer(type: IconLayerType.drawing, scale: 1));
      } else {
        _select(index);
      }
    }
    setState(() => _drawing = true);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final wide = box.maxWidth >= 720;
      final preview = _Preview(
        design: _design,
        drawing: _drawing,
        size: wide ? 230 : 180,
        onStroke: _stroke,
        onMove: (delta) => _change(
          (layer) => layer.copyWith(
            x: (layer.x + delta.dx).clamp(-0.5, 0.5),
            y: (layer.y + delta.dy).clamp(-0.5, 0.5),
          ),
          step: true,
        ),
        onEnd: _end,
      );
      return Column(
        children: [
          _header(context),
          Expanded(
            child: wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: 380,
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(20, 0, 10, 20),
                          child: Column(children: [preview, _layers(context)]),
                        ),
                      ),
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(10, 0, 20, 20),
                          child: _controls(context),
                        ),
                      ),
                    ],
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Column(
                      children: [preview, _layers(context), _controls(context)],
                    ),
                  ),
          ),
        ],
      );
    },
  );

  Widget _header(BuildContext context) {
    final t = L.of(context);
    final material = MaterialLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 14, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              t.homescreenIconFor(widget.shortcut.name),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: context.luma.textPrimary,
              ),
            ),
          ),
          IconButton(
            tooltip: t.homescreenUndo,
            onPressed: _undo.isEmpty ? null : _undoLast,
            icon: const Icon(Icons.undo_rounded),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(material.cancelButtonLabel),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: () => Navigator.pop(context, _design),
            child: Text(material.saveButtonLabel),
          ),
        ],
      ),
    );
  }

  void _stroke(Offset point, {required bool start}) => _change((layer) {
    final at = point - Offset(layer.x, layer.y);
    if (start) {
      return layer.copyWith(
        strokes: [
          ...layer.strokes,
          IconStroke(color: _brushColor, width: _brushWidth, points: [at]),
        ],
      );
    }
    final last = layer.strokes.last;
    return layer.copyWith(
      strokes: [
        ...layer.strokes.take(layer.strokes.length - 1),
        IconStroke(
          color: last.color,
          width: last.width,
          points: [...last.points, at],
        ),
      ],
    );
  }, step: true);

  Widget _layers(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final own = widget.shortcut.ownIcon;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldTitle(t.homescreenAddToIcon),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _addButton(Icons.star_rounded, t.homescreenSymbol, () {
              _add(const IconLayer(type: IconLayerType.symbol, value: 'star'));
            }),
            _addButton(Icons.title_rounded, t.homescreenText, () {
              _add(const IconLayer(type: IconLayerType.text, value: 'Aa'));
            }),
            _addButton(Icons.category_rounded, t.homescreenShape, () {
              _add(
                const IconLayer(
                  type: IconLayerType.shape,
                  value: 'circle',
                  color: 0xFF1E90FF,
                ),
              );
            }),
            _addButton(Icons.image_rounded, t.homescreenPicture, _addPicture),
            _addButton(Icons.brush_rounded, t.homescreenDraw, _startDrawing),
            if (own != null)
              _addButton(Icons.apps_rounded, t.homescreenOwnIcon, () {
                _add(
                  IconLayer(type: IconLayerType.image, value: own, scale: 0.75),
                );
              }),
          ],
        ),
        if (_design.layers.isNotEmpty) FieldTitle(t.homescreenLayers),
        // The top layer comes first, as in any drawing program.
        for (var i = _design.layers.length - 1; i >= 0; i--)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Material(
              color: i == _selected ? luma.accentSubtle : luma.surfaceHover,
              borderRadius: BorderRadius.circular(10),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => _select(i),
                child: Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Row(
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF55555F),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: IconView(
                          size: 26,
                          design: IconDesign(
                            fill: IconFill.none,
                            layers: [_design.layers[i].copyWith(x: 0, y: 0)],
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _layerName(t, _design.layers[i]),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            color: luma.textPrimary,
                          ),
                        ),
                      ),
                      _small(
                        Icons.arrow_upward_rounded,
                        t.homescreenLayerUp,
                        i == _design.layers.length - 1
                            ? null
                            : () => _reorder(i, i + 1),
                      ),
                      _small(
                        Icons.arrow_downward_rounded,
                        t.homescreenLayerDown,
                        i == 0 ? null : () => _reorder(i, i - 1),
                      ),
                      _small(
                        Icons.close_rounded,
                        t.homescreenRemove,
                        () => _remove(i),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  static String _layerName(L t, IconLayer layer) => switch (layer.type) {
    IconLayerType.symbol => t.homescreenSymbol,
    IconLayerType.text => layer.value.isEmpty ? t.homescreenText : layer.value,
    IconLayerType.shape => t.homescreenShape,
    IconLayerType.image => t.homescreenPicture,
    IconLayerType.drawing => t.homescreenDrawing,
  };

  Widget _small(IconData icon, String name, VoidCallback? onTap) => IconButton(
    tooltip: name,
    iconSize: 16,
    visualDensity: VisualDensity.compact,
    onPressed: onTap,
    icon: Icon(icon),
  );

  Widget _addButton(IconData icon, String name, VoidCallback onTap) =>
      SmallButton(label: name, icon: icon, onTap: onTap);

  Widget _controls(BuildContext context) {
    final t = L.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LumaSegmentedTabs(
          tabs: [t.homescreenLayer, t.homescreenTile],
          selectedIndex: _selected == null ? 1 : 0,
          onSelect: (i) => _select(
            i == 1 || _design.layers.isEmpty ? null : _design.layers.length - 1,
          ),
        ),
        if (_layer case final layer?)
          ..._layerControls(t, layer)
        else
          ..._tileControls(t),
      ],
    );
  }

  List<Widget> _tileControls(L t) => [
    FieldTitle(t.homescreenReadyMade),
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final tile in _tiles)
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _set(tile.copyWith(layers: _design.layers)),
            child: Container(
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: const Color(0xFF6B7280),
                borderRadius: BorderRadius.circular(12),
              ),
              child: IconView(
                size: 38,
                design: tile.copyWith(layers: _design.layers),
              ),
            ),
          ),
      ],
    ),
    FieldTitle(t.homescreenFill),
    LumaSegmentedTabs(
      tabs: [t.homescreenFillNone, t.homescreenFillSolid, t.homescreenGradient],
      selectedIndex: _design.fill.index,
      onSelect: (i) => _set(_design.copyWith(fill: IconFill.values[i])),
    ),
    if (_design.fill != IconFill.none)
      ColorField(
        label: t.homescreenColor,
        value: _design.color,
        onChanged: (color) => _set(_design.copyWith(color: color)),
      ),
    if (_design.fill == IconFill.gradient) ...[
      ColorField(
        label: t.homescreenSecondColor,
        value: _design.color2,
        onChanged: (color) => _set(_design.copyWith(color2: color)),
      ),
      SliderField(
        label: t.homescreenDirection,
        value: _design.angle,
        min: 0,
        max: 360,
        show: _degrees,
        onChanged: (angle) => _set(_design.copyWith(angle: angle), step: true),
        onEnd: _end,
      ),
    ],
    SliderField(
      label: t.homescreenRoundness,
      value: _design.radius,
      min: 0,
      max: 0.5,
      onChanged: (radius) => _set(_design.copyWith(radius: radius), step: true),
      onEnd: _end,
    ),
    SliderField(
      label: t.homescreenBorder,
      value: _design.borderWidth,
      min: 0,
      max: 0.12,
      onChanged: (width) =>
          _set(_design.copyWith(borderWidth: width), step: true),
      onEnd: _end,
    ),
    if (_design.borderWidth > 0)
      ColorField(
        label: t.homescreenBorderColor,
        value: _design.borderColor,
        onChanged: (color) => _set(_design.copyWith(borderColor: color)),
      ),
    SwitchField(
      label: t.homescreenShadow,
      value: _design.shadow,
      onChanged: (shadow) => _set(_design.copyWith(shadow: shadow)),
    ),
  ];

  static String _degrees(double value) => '${value.round()}°';

  List<Widget> _layerControls(L t, IconLayer layer) => [
    ...switch (layer.type) {
      IconLayerType.symbol => _symbols(t, layer),
      IconLayerType.text => [
        FieldTitle(t.homescreenTextOrEmoji),
        TextField(
          controller: _text,
          maxLength: 12,
          onChanged: (text) =>
              _change((layer) => layer.copyWith(value: text), step: true),
        ),
      ],
      IconLayerType.shape => [
        FieldTitle(t.homescreenShape),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final shape in IconShape.values)
              _choice(
                selected: layer.value == shape.name,
                name: null,
                onTap: () =>
                    _change((layer) => layer.copyWith(value: shape.name)),
                child: IconView(
                  size: 28,
                  design: IconDesign(
                    fill: IconFill.none,
                    layers: [
                      IconLayer(
                        type: IconLayerType.shape,
                        value: shape.name,
                        scale: 0.85,
                        color: context.luma.textPrimary.toARGB32(),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
      IconLayerType.drawing => [
        const SizedBox(height: 14),
        Row(
          children: [
            Flexible(
              child: SmallButton(
                icon: _drawing ? Icons.check_rounded : Icons.brush_rounded,
                label: _drawing ? t.homescreenStopDrawing : t.homescreenDraw,
                onTap: () => setState(() => _drawing = !_drawing),
              ),
            ),
            const SizedBox(width: 8),
            SmallButton(
              icon: Icons.layers_clear_rounded,
              label: t.homescreenEraseDrawing,
              onTap: layer.strokes.isEmpty
                  ? null
                  : () => _change((layer) => layer.copyWith(strokes: [])),
            ),
          ],
        ),
        ColorField(
          label: t.homescreenBrushColor,
          value: _brushColor,
          onChanged: (color) => setState(() => _brushColor = color),
        ),
        SliderField(
          label: t.homescreenBrushSize,
          value: _brushWidth,
          min: 0.01,
          max: 0.3,
          onChanged: (width) => setState(() => _brushWidth = width),
          onEnd: () {},
        ),
      ],
      IconLayerType.image => const [],
    },
    if (layer.type != IconLayerType.image &&
        layer.type != IconLayerType.drawing)
      ColorField(
        label: t.homescreenColor,
        value: layer.color,
        onChanged: (color) => _change((layer) => layer.copyWith(color: color)),
      ),
    if (layer.type != IconLayerType.drawing) ...[
      SliderField(
        label: t.homescreenSize,
        value: layer.scale,
        min: 0.05,
        max: 1.5,
        show: (value) => '${(value * 100).round()}%',
        onChanged: (scale) =>
            _change((layer) => layer.copyWith(scale: scale), step: true),
        onEnd: _end,
      ),
      SliderField(
        label: t.homescreenRotation,
        value: layer.rotation,
        min: -180,
        max: 180,
        show: _degrees,
        onChanged: (turn) =>
            _change((layer) => layer.copyWith(rotation: turn), step: true),
        onEnd: _end,
      ),
    ],
    SliderField(
      label: t.homescreenOpacity,
      value: layer.opacity,
      min: 0,
      max: 1,
      onChanged: (opacity) =>
          _change((layer) => layer.copyWith(opacity: opacity), step: true),
      onEnd: _end,
    ),
    const SizedBox(height: 10),
    Align(
      alignment: AlignmentDirectional.centerStart,
      child: SmallButton(
        icon: Icons.filter_center_focus_rounded,
        label: t.homescreenCenter,
        onTap: () => _change((layer) => layer.copyWith(x: 0, y: 0)),
      ),
    ),
  ];

  List<Widget> _symbols(L t, IconLayer layer) => [
    const SizedBox(height: 12),
    TextField(
      decoration: InputDecoration(
        prefixIcon: const Icon(Icons.search_rounded),
        hintText: t.homescreenSearchSymbols,
        isDense: true,
      ),
      onChanged: (text) => setState(() => _search = text.trim().toLowerCase()),
    ),
    const SizedBox(height: 8),
    SizedBox(
      height: 190,
      child: GridView.extent(
        maxCrossAxisExtent: 46,
        mainAxisSpacing: 4,
        crossAxisSpacing: 4,
        children: [
          for (final MapEntry(key: name, value: icon) in kSymbols.entries)
            if (name.contains(_search))
              _choice(
                selected: layer.value == name,
                name: name.replaceAll('_', ' '),
                onTap: () => _change((layer) => layer.copyWith(value: name)),
                child: Icon(icon, size: 22, color: context.luma.textPrimary),
              ),
        ],
      ),
    ),
  ];

  Widget _choice({
    required bool selected,
    required String? name,
    required VoidCallback onTap,
    required Widget child,
  }) {
    final luma = context.luma;
    final button = Material(
      color: selected ? luma.accentSubtle : luma.surfaceHover,
      borderRadius: BorderRadius.circular(9),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox.square(dimension: 42, child: Center(child: child)),
      ),
    );
    return name == null ? button : Tooltip(message: name, child: button);
  }
}

/// The icon at a big size, to drag layers around on or to draw on.
class _Preview extends StatelessWidget {
  const _Preview({
    required this.design,
    required this.drawing,
    required this.size,
    required this.onStroke,
    required this.onMove,
    required this.onEnd,
  });

  final IconDesign design;
  final bool drawing;
  final double size;
  final void Function(Offset point, {required bool start}) onStroke;
  final ValueChanged<Offset> onMove;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(16),
    child: Container(
      height: size + 60,
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF3C5E8C), Color(0xFFC98F86), Color(0xFFF0C394)],
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          MouseRegion(
            cursor: drawing
                ? SystemMouseCursors.precise
                : SystemMouseCursors.move,
            child: GestureDetector(
              onPanDown: (details) {
                if (!drawing) return;
                onStroke(details.localPosition / size, start: true);
              },
              onPanUpdate: (details) => drawing
                  ? onStroke(details.localPosition / size, start: false)
                  : onMove(details.delta / size),
              onPanEnd: (_) => onEnd(),
              onPanCancel: onEnd,
              child: IconView(design: design, size: size),
            ),
          ),
          const SizedBox(width: 24),
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconView(design: design, size: 48),
              const SizedBox(height: 14),
              IconView(design: design, size: 28),
            ],
          ),
        ],
      ),
    ),
  );
}
