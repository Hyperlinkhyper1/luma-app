import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;

import '../../../../../../../app/widgets.dart';
import '../../../../../../../l10n/app_localizations.dart';
import '../../../../../../../theme/luma_theme.dart';
import '../../../../../../converter/schematic/schematic_model.dart';
import '../../../../../../converter/schematic/schematic_service.dart';
import '../../../../../../converter/schematic/textures/block_atlas.dart';
import '../../../../../../converter/tools/schematic_viewer.dart';
import '../../data/pixel_art.dart';
import '../../data/pixel_blocks_data.dart';
import '../../mc_tool_host.dart';
import '../../ui/mc_files.dart';
import '../../ui/mc_pixel_canvas.dart';
import '../../ui/mc_schematic_panel.dart';
import '../../ui/mc_style.dart';
import '../../ui/mc_textures.dart';

enum _Tool {
  pencil(Icons.edit_rounded, LogicalKeyboardKey.keyP),
  brush(Icons.brush_rounded, LogicalKeyboardKey.keyB),
  eraser(Icons.auto_fix_normal_rounded, LogicalKeyboardKey.keyX),
  fill(Icons.format_color_fill_rounded, LogicalKeyboardKey.keyU),
  picker(Icons.colorize_rounded, LogicalKeyboardKey.keyE),
  move(Icons.pan_tool_rounded, LogicalKeyboardKey.keyG);

  const _Tool(this.icon, this.key);
  final IconData icon;
  final LogicalKeyboardKey key;

  String label(L t) => switch (this) {
    pencil => t.mcSkinPencil,
    brush => t.mcPixBrush,
    eraser => t.mcSkinEraser,
    fill => t.mcSkinFill,
    picker => t.mcSkinPicker,
    move => t.mcPixMove,
  };
}

enum _View { draw, build }

enum _Blocks { all, survival, custom }

const _formats = [
  SchematicFormat.sponge,
  SchematicFormat.mcedit,
  SchematicFormat.litematic,
  SchematicFormat.axiom,
  SchematicFormat.structure,
  SchematicFormat.mcstructure,
];

/// How many commands the game runs from one function by default.
const _functionLimit = 65536;

McPixelArt _convert(
  Uint8List bytes,
  int width,
  int height,
  List<int> blocks, {
  required bool crop,
  required bool dither,
}) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) throw const FormatException('not an image');
  var source = decoded;
  if (crop) {
    final scale = math.min(decoded.width / width, decoded.height / height);
    final w = (width * scale).round().clamp(1, decoded.width);
    final h = (height * scale).round().clamp(1, decoded.height);
    source = img.copyCrop(
      decoded,
      x: (decoded.width - w) ~/ 2,
      y: (decoded.height - h) ~/ 2,
      width: w,
      height: h,
    );
  }
  final scaled = img
      .copyResize(
        source.convert(numChannels: 4, format: img.Format.uint8),
        width: width,
        height: height,
        interpolation: img.Interpolation.average,
      );
  return mcPixelsToBlocks(
    scaled.getBytes(order: img.ChannelOrder.rgba),
    width,
    height,
    blocks,
    dither: dither,
  );
}

/// Top-level so the isolate is sent only these values, not the State.
Future<McPixelArt> _convertInIsolate(
  Uint8List bytes,
  int width,
  int height,
  List<int> blocks,
  bool crop,
  bool dither,
) => Isolate.run(
  () => _convert(bytes, width, height, blocks, crop: crop, dither: dither),
);

/// Draws pixel art out of real blocks, from scratch or from a picture, and
/// exports it as a schematic or as commands.
class PixelArtTool extends StatefulWidget {
  const PixelArtTool({super.key, required this.host, this.initialArt});

  final McToolHost host;

  /// Opens on this drawing, for tests and the hub's screenshots.
  final McPixelArt? initialArt;

  /// The last drawing, so leaving the tool and coming back keeps it.
  static McPixelArt? _kept;

  @visibleForTesting
  static void forgetDrawing() => _kept = null;

  @override
  State<PixelArtTool> createState() => _PixelArtToolState();
}

class _PixelArtToolState extends State<PixelArtTool> {
  late McPixelArt _art = widget.initialArt ?? PixelArtTool._kept ?? McPixelArt(32, 32);
  final List<McPixelArt> _undo = [];
  final List<McPixelArt> _redo = [];
  final ValueNotifier<int> _changes = ValueNotifier(0);
  final GlobalKey<McPixelCanvasState> _canvas = GlobalKey();
  final FocusNode _focus = FocusNode(debugLabel: 'pixel art');

  /// The drawing before the stroke in progress.
  McPixelArt? _before;
  (int, int)? _lastPoint;

  _Tool _tool = _Tool.pencil;
  int _brush = 3;
  int _block = mcPixelBlockIndex('red_concrete');
  bool _grid = true;
  bool _rulers = true;
  _View _view = _View.draw;
  Schematic? _schematic;

  late final TextEditingController _width = TextEditingController(text: '${_art.width}');
  late final TextEditingController _height = TextEditingController(text: '${_art.height}');

  Uint8List? _picture;
  ui.Image? _original;
  bool _showOriginal = false;
  String _name = 'pixel_art';
  bool _keepShape = true;
  bool _crop = true;
  bool _dither = false;
  bool _busy = false;

  String _search = '';
  _Blocks _blocks = _Blocks.survival;
  bool _falling = false;
  bool _seeThrough = false;
  bool _glowing = true;
  late final Set<int> _custom = const McPixelPalette().indices.toSet();

  int? _replaceFrom;
  McPixelPlacement _placement = McPixelPlacement.south;
  SchematicFormat _format = SchematicFormat.sponge;

  @override
  void dispose() {
    PixelArtTool._kept = _art;
    _changes.dispose();
    _focus.dispose();
    _width.dispose();
    _height.dispose();
    _original?.dispose();
    super.dispose();
  }

  List<int> get _allowed => _blocks == _Blocks.custom
      ? (_custom.toList()..sort())
      : McPixelPalette(
          creative: _blocks == _Blocks.all,
          falling: _falling,
          seeThrough: _seeThrough,
          glowing: _glowing,
        ).indices;

  // --------------------------------------------------------------- drawing

  void _remember(McPixelArt before) {
    _undo.add(before);
    if (_undo.length > 60) _undo.removeAt(0);
    _redo.clear();
    _schematic = null;
  }

  int get _strokeSize => switch (_tool) {
    _Tool.brush || _Tool.eraser => _brush,
    _ => 1,
  };

  void _draw(int x0, int y0, int x1, int y1) => _art.line(
    x0,
    y0,
    x1,
    y1,
    _tool == _Tool.eraser ? -1 : _block,
    size: _strokeSize,
  );

  void _strokeStart(int x, int y, {required bool fromLast}) {
    if (_tool == _Tool.picker) return _pick(x, y);
    _before = _art.copy();
    if (_tool == _Tool.fill) {
      _art.flood(x, y, _block);
    } else {
      final from = fromLast ? _lastPoint : null;
      _draw(from?.$1 ?? x, from?.$2 ?? y, x, y);
      _lastPoint = (x, y);
    }
    _changes.value++;
  }

  void _stroke(int x0, int y0, int x1, int y1) {
    if (_before == null || _tool == _Tool.fill) return;
    _draw(x0, y0, x1, y1);
    _lastPoint = (x1, y1);
    _changes.value++;
  }

  void _strokeEnd() {
    final before = _before;
    _before = null;
    if (before == null) return;
    setState(() => _remember(before));
  }

  void _strokeCancel() {
    final before = _before;
    _before = null;
    if (before == null) return;
    setState(() => _art = before);
  }

  void _pick(int x, int y) {
    final block = _art.at(x, y);
    if (block < 0) return;
    setState(() {
      _block = block;
      if (_tool == _Tool.picker) _tool = _Tool.pencil;
    });
  }

  /// Puts [art] in place of the drawing, as one step that can be undone.
  void _swap(McPixelArt art) => setState(() {
    _remember(_art);
    _show(art);
  });

  void _show(McPixelArt art) {
    _art = art;
    _schematic = null;
    _lastPoint = null;
    _width.text = '${art.width}';
    _height.text = '${art.height}';
  }

  void _undoOnce() {
    if (_undo.isEmpty || _before != null) return;
    setState(() {
      _redo.add(_art);
      _show(_undo.removeLast());
    });
  }

  void _redoOnce() {
    if (_redo.isEmpty || _before != null) return;
    setState(() {
      _undo.add(_art);
      _show(_redo.removeLast());
    });
  }

  KeyEventResult _key(KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final keys = HardwareKeyboard.instance;
    if (keys.isControlPressed || keys.isMetaPressed) {
      if (key == LogicalKeyboardKey.keyZ) {
        keys.isShiftPressed ? _redoOnce() : _undoOnce();
      } else if (key == LogicalKeyboardKey.keyY) {
        _redoOnce();
      } else {
        return KeyEventResult.ignored;
      }
      return KeyEventResult.handled;
    }
    const step = 48.0;
    final pan = switch (key) {
      LogicalKeyboardKey.arrowLeft => const Offset(step, 0),
      LogicalKeyboardKey.arrowRight => const Offset(-step, 0),
      LogicalKeyboardKey.arrowUp => const Offset(0, step),
      LogicalKeyboardKey.arrowDown => const Offset(0, -step),
      _ => null,
    };
    if (pan != null) {
      _canvas.currentState?.pan(pan);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.bracketLeft || key == LogicalKeyboardKey.bracketRight) {
      final by = key == LogicalKeyboardKey.bracketLeft ? -1 : 1;
      setState(() => _brush = (_brush + by).clamp(1, 32));
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyO && _original != null) {
      setState(() => _showOriginal = !_showOriginal);
      return KeyEventResult.handled;
    }
    for (final tool in _Tool.values) {
      if (tool.key != key) continue;
      setState(() => _tool = tool);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  // ----------------------------------------------------------------- files

  static String _baseName(String file) {
    final dot = file.lastIndexOf('.');
    return dot <= 0 ? file : file.substring(0, dot);
  }

  Future<void> _choosePicture() async {
    final picked = await FilePicker.pickFiles(type: FileType.image, withData: true);
    final file = picked?.files.firstOrNull;
    final bytes = file?.bytes;
    if (bytes == null || !mounted) return;
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      codec.dispose();
      if (!mounted) return frame.image.dispose();
      setState(() {
        _original?.dispose();
        _original = frame.image;
        _picture = bytes;
        _name = _baseName(file!.name);
        if (_keepShape) _matchHeight();
      });
    } on Object {
      if (mounted) mcToast(context, L.of(context).mcMapNotImage);
      return;
    }
    await _convertPicture();
  }

  /// Sets the height that keeps the picture's shape at the typed width.
  void _matchHeight() {
    final original = _original;
    if (original == null) return;
    var w = _side(_width);
    var h = (w * original.height / original.width).round();
    if (h > kMcPixelMaxSide) {
      w = math.max(1, w * kMcPixelMaxSide ~/ h);
      h = kMcPixelMaxSide;
      _width.text = '$w';
    }
    _height.text = '${math.max(1, h)}';
  }

  int _side(TextEditingController field) =>
      (int.tryParse(field.text) ?? 32).clamp(1, kMcPixelMaxSide);

  Future<void> _convertPicture() async {
    final bytes = _picture;
    if (bytes == null || _busy) return;
    final allowed = _allowed;
    if (allowed.isEmpty) return mcToast(context, L.of(context).mcPixNoBlocks);
    setState(() => _busy = true);
    try {
      final art = await _convertInIsolate(
        bytes,
        _side(_width),
        _side(_height),
        allowed,
        !_keepShape && _crop,
        _dither,
      );
      if (mounted) _swap(art);
    } on Object catch (e) {
      if (!mounted) return;
      final t = L.of(context);
      mcToast(
        context,
        e is FormatException ? t.mcMapNotImage : t.mcMapCouldNotConvert('$e'),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openSchematic() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: SchematicFormat.allExtensions,
      withData: true,
    );
    final file = picked?.files.firstOrNull;
    final bytes = file?.bytes;
    if (bytes == null || !mounted) return;
    final t = L.of(context);
    try {
      final read = mcPixelArtFromSchematic(SchematicService.load(bytes, file!.name));
      if (read == null) return mcToast(context, t.mcPixTooBig(kMcPixelMaxSide));
      _name = _baseName(file.name);
      _swap(read.$1);
      if (read.$2 > 0) mcToast(context, t.mcPixSubstituted(read.$2));
    } on Object catch (e) {
      mcToast(
        context,
        t.mcMapCouldNotConvert(e is FormatException ? e.message : '$e'),
      );
    }
  }

  Future<void> _savePng() => mcSaveBytes(
    context,
    Uint8List.fromList(
      img.encodePng(
        img.Image.fromBytes(
          width: _art.width,
          height: _art.height,
          bytes: _art.toRgba().buffer,
          numChannels: 4,
        ),
      ),
    ),
    fileName: '$_name.png',
    mimeType: 'image/png',
  );

  void _saveFunction() {
    final lines = mcPixelCommands(_art, _placement);
    if (lines.length > _functionLimit) {
      mcToast(context, L.of(context).mcPixManyCommands(lines.length));
    }
    mcSaveText(
      context,
      lines.join('\n'),
      fileName: '${mcSlug(_name).replaceAll('/', '_')}.mcfunction',
      mimeType: 'text/plain',
    );
  }

  void _copyCommands({bool remove = false}) => mcCopy(
    context,
    mcPixelCommands(_art, _placement, remove: remove).map((l) => '/$l').join('\n'),
  );

  // ---------------------------------------------------------------- layout

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final wide = MediaQuery.sizeOf(context).width >= 1100;
    return McTextureBuilder(
      builder: (context, atlas, status) {
        final editor = _editor(context, atlas);
        final panel = McFormColumn(
          children: [
            _palettePanel(atlas, status),
            _canvasPanel(),
            _pictureBlocksPanel(atlas),
            if (!_art.isEmpty) _replacePanel(),
            _exportPanel(),
            if (!_art.isEmpty) _materialsPanel(),
          ],
        );
        return widget.host.frame(
          context,
          scroll: !wide,
          actions: [
            McButton(
              label: t.mcPixOpenBuild,
              icon: Icons.folder_open_rounded,
              primary: false,
              onTap: _openSchematic,
            ),
            McButton(
              label: t.mcMapChooseImage,
              icon: Icons.image_rounded,
              busy: _busy,
              onTap: _choosePicture,
            ),
          ],
          child: wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: editor),
                    const SizedBox(width: 20),
                    SizedBox(width: 340, child: SingleChildScrollView(child: panel)),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(height: context.isPhoneWidth ? 620 : 640, child: editor),
                    const SizedBox(height: 16),
                    panel,
                  ],
                ),
        );
      },
    );
  }

  Widget _toolbar() {
    final t = L.of(context);
    return McPanel(
      padding: const EdgeInsets.all(10),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          McChoice<_View>(
            values: _View.values,
            selected: _view,
            label: (v) => v == _View.draw ? t.mcPixTabDraw : t.mcMapTab3d,
            onSelect: (v) => setState(() => _view = v),
          ),
          if (_view == _View.draw) ...[
            for (final tool in _Tool.values)
              Tooltip(
                message: '${tool.label(t)} (${tool.key.keyLabel})',
                child: IconButton.filledTonal(
                  isSelected: _tool == tool,
                  style: _tool == tool
                      ? IconButton.styleFrom(
                          backgroundColor: context.luma.accent,
                          foregroundColor: Colors.white,
                        )
                      : null,
                  onPressed: () => setState(() => _tool = tool),
                  icon: Icon(tool.icon, size: 18),
                ),
              ),
            if (_tool == _Tool.brush || _tool == _Tool.eraser)
              McStepper(
                value: _brush,
                min: 1,
                max: 32,
                onChanged: (v) => setState(() => _brush = v),
              ),
            McIconButton(
              icon: Icons.undo_rounded,
              tooltip: t.mcSkinUndo,
              onTap: _undo.isEmpty ? null : _undoOnce,
            ),
            McIconButton(
              icon: Icons.redo_rounded,
              tooltip: t.mcSkinRedo,
              onTap: _redo.isEmpty ? null : _redoOnce,
            ),
            McIconButton(
              icon: Icons.fit_screen_rounded,
              tooltip: t.mcPixFit,
              onTap: () => _canvas.currentState?.fit(),
            ),
            McIconButton(
              icon: Icons.flip_rounded,
              tooltip: t.mcPixFlip,
              onTap: () => _swap(_art.flipped()),
            ),
            FilterChip(
              label: Text(t.mcPixGrid),
              selected: _grid,
              onSelected: (v) => setState(() => _grid = v),
            ),
            FilterChip(
              label: Text(t.mcPixRulers),
              selected: _rulers,
              onSelected: (v) => setState(() => _rulers = v),
            ),
            if (_original != null)
              FilterChip(
                label: Text(t.mcPixOriginal),
                selected: _showOriginal,
                onSelected: (v) => setState(() => _showOriginal = v),
              ),
          ],
        ],
      ),
    );
  }

  Widget _editor(BuildContext context, BlockAtlas? atlas) {
    final luma = context.luma;
    final t = L.of(context);
    final Widget content;
    if (_view == _View.draw) {
      content = McPixelCanvas(
        key: _canvas,
        art: _art,
        atlas: atlas,
        changes: _changes,
        focusNode: _focus,
        brush: _strokeSize,
        panning: _tool == _Tool.move,
        grid: _grid,
        rulers: _rulers,
        original: _showOriginal ? _original : null,
        onStrokeStart: _strokeStart,
        onStroke: _stroke,
        onStrokeEnd: _strokeEnd,
        onStrokeCancel: _strokeCancel,
        onPick: _pick,
        onKey: _key,
      );
    } else if (_art.isEmpty) {
      content = Center(
        child: McHint(
          icon: Icons.grid_on_rounded,
          title: t.mcPixEmpty,
          body: t.mcPixEmptyBody,
        ),
      );
    } else {
      final schematic = _schematic ??= mcPixelSchematic(_art, _placement);
      content = SchematicViewer(
        key: ObjectKey(schematic),
        schematic: schematic,
        immersive: true,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _toolbar(),
        const SizedBox(height: 12),
        Expanded(
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: Color.alphaBlend(
                luma.textPrimary.withValues(alpha: 0.035),
                luma.surface,
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: luma.border),
            ),
            child: content,
          ),
        ),
        const SizedBox(height: 8),
        _note(t.mcPixHelp),
      ],
    );
  }

  Widget _note(String text, {bool warning = false}) => Text(
    text,
    style: TextStyle(
      color: warning ? context.luma.warning : context.luma.textMuted,
      fontSize: 12,
      height: 1.35,
    ),
  );

  Widget _tile(
    int block,
    BlockAtlas? atlas, {
    bool selected = false,
    double? size,
    VoidCallback? onTap,
  }) {
    final luma = context.luma;
    final entry = kMcPixelBlocks[block];
    final name = mcPretty(entry.id);
    final textured = atlas != null && atlas.texturesFor(entry.state).hasAny;
    return Tooltip(
      message: name,
      child: Semantics(
        button: onTap != null,
        selected: selected,
        label: name,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: Color(0xFF000000 | entry.rgb),
              border: Border.all(
                color: selected ? luma.accent : luma.border,
                width: selected ? 3 : 1,
              ),
            ),
            child: textured ? McBlockFace(block: entry.state, atlas: atlas) : null,
          ),
        ),
      ),
    );
  }

  Widget _palettePanel(BlockAtlas? atlas, Widget status) {
    final t = L.of(context);
    final q = _search.trim().toLowerCase();
    final shown = [
      for (var i = 0; i < kMcPixelBlocks.length; i++)
        if (q.isEmpty || mcPretty(kMcPixelBlocks[i].id).toLowerCase().contains(q)) i,
    ];
    return McPanel(
      title: t.mcMapSectionBlocks,
      icon: Icons.palette_rounded,
      child: McFormColumn(
        gap: 10,
        children: [
          Row(
            children: [
              _tile(_block, atlas, size: 36),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  mcPretty(kMcPixelBlocks[_block].id),
                  style: TextStyle(
                    color: context.luma.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          McTextField(
            hint: t.mcPixSearch,
            prefixIcon: Icons.search_rounded,
            onChanged: (v) => setState(() => _search = v),
          ),
          SizedBox(
            height: 210,
            child: GridView.builder(
              primary: false,
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 34,
                mainAxisSpacing: 4,
                crossAxisSpacing: 4,
              ),
              itemCount: shown.length,
              itemBuilder: (context, i) => _tile(
                shown[i],
                atlas,
                selected: shown[i] == _block,
                onTap: () => setState(() {
                  _block = shown[i];
                  if (const {_Tool.eraser, _Tool.picker, _Tool.move}.contains(_tool)) {
                    _tool = _Tool.pencil;
                  }
                }),
              ),
            ),
          ),
          status,
        ],
      ),
    );
  }

  Widget _canvasPanel() {
    final t = L.of(context);
    final hasPicture = _picture != null;
    Widget side(String label, TextEditingController field, {bool enabled = true}) =>
        Expanded(
          child: McField(
            label: label,
            child: IgnorePointer(
              ignoring: !enabled,
              child: Opacity(
                opacity: enabled ? 1 : 0.55,
                child: McTextField(
                  controller: field,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(3),
                  ],
                  onChanged: (_) {
                    if (hasPicture && _keepShape) _matchHeight();
                  },
                ),
              ),
            ),
          ),
        );
    return McPanel(
      title: t.mcPixCanvas,
      icon: Icons.aspect_ratio_rounded,
      child: McFormColumn(
        gap: 10,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              side(t.mcMapWidth, _width),
              const SizedBox(width: 10),
              side(t.mcMapHeight, _height, enabled: !hasPicture || !_keepShape),
            ],
          ),
          if (hasPicture) ...[
            McSwitch(
              label: t.mcPixKeepShape,
              value: _keepShape,
              onChanged: (v) => setState(() {
                _keepShape = v;
                if (v) _matchHeight();
              }),
            ),
            if (!_keepShape)
              McChoice<bool>(
                values: const [true, false],
                selected: _crop,
                label: (v) => v ? t.mcMapCrop : t.mcMapStretch,
                onSelect: (v) => setState(() => _crop = v),
              ),
            McSwitch(
              label: t.mcMapDithering,
              value: _dither,
              onChanged: (v) => setState(() => _dither = v),
            ),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (hasPicture)
                McButton(
                  label: t.mcPixConvert,
                  icon: Icons.auto_awesome_mosaic_rounded,
                  busy: _busy,
                  onTap: _convertPicture,
                ),
              McButton(
                label: t.mcPixResize,
                icon: Icons.crop_rounded,
                primary: false,
                onTap: () => _swap(_art.resized(_side(_width), _side(_height))),
              ),
              McButton(
                label: t.mcCmdClear,
                icon: Icons.delete_outline_rounded,
                primary: false,
                onTap: _art.isEmpty
                    ? null
                    : () => _swap(McPixelArt(_art.width, _art.height)),
              ),
            ],
          ),
          _note(t.mcPixSizeNote(kMcPixelMaxSide)),
        ],
      ),
    );
  }

  Widget _pictureBlocksPanel(BlockAtlas? atlas) {
    final t = L.of(context);
    return McPanel(
      title: t.mcPixPictureBlocks,
      icon: Icons.tune_rounded,
      child: McFormColumn(
        gap: 10,
        children: [
          McChoice<_Blocks>(
            values: _Blocks.values,
            selected: _blocks,
            label: (v) => switch (v) {
              _Blocks.all => t.mcPixAllBlocks,
              _Blocks.survival => t.mcPixSurvival,
              _Blocks.custom => t.mcPixCustom,
            },
            onSelect: (v) => setState(() => _blocks = v),
          ),
          if (_blocks == _Blocks.custom)
            Align(
              alignment: Alignment.centerLeft,
              child: McButton(
                label: t.mcMapBlocksToUse(_custom.length),
                icon: Icons.checklist_rounded,
                primary: false,
                onTap: () => _chooseBlocks(atlas),
              ),
            )
          else ...[
            McSwitch(
              label: t.mcPixFalling,
              value: _falling,
              onChanged: (v) => setState(() => _falling = v),
            ),
            McSwitch(
              label: t.mcPixSeeThrough,
              value: _seeThrough,
              onChanged: (v) => setState(() => _seeThrough = v),
            ),
            McSwitch(
              label: t.mcPixGlowing,
              value: _glowing,
              onChanged: (v) => setState(() => _glowing = v),
            ),
          ],
          _note(t.mcPixPictureBlocksNote),
        ],
      ),
    );
  }

  Widget _replacePanel() {
    final t = L.of(context);
    final used = [for (final u in _art.counts()) u.$1];
    final from = used.contains(_replaceFrom) ? _replaceFrom! : used.first;
    return McPanel(
      title: t.mcPixReplace,
      icon: Icons.find_replace_rounded,
      child: McFormColumn(
        gap: 10,
        children: [
          McDropdown<int>(
            values: used,
            value: from,
            label: (v) => mcPretty(kMcPixelBlocks[v].id),
            onChanged: (v) => setState(() => _replaceFrom = v),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: McButton(
              label: t.mcPixReplaceWith(mcPretty(kMcPixelBlocks[_block].id)),
              primary: false,
              onTap: from == _block
                  ? null
                  : () => _swap(_art.copy()..replace(from, _block)),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _chooseBlocks(BlockAtlas? atlas) async {
    final t = L.of(context);
    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text(t.mcMapBlocksToUse(_custom.length)),
          content: SizedBox(
            width: 520,
            height: 420,
            child: GridView.builder(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 44,
                mainAxisSpacing: 5,
                crossAxisSpacing: 5,
              ),
              itemCount: kMcPixelBlocks.length,
              itemBuilder: (context, i) => Opacity(
                opacity: _custom.contains(i) ? 1 : 0.3,
                child: _tile(
                  i,
                  atlas,
                  selected: _custom.contains(i),
                  onTap: () => update(() {
                    if (!_custom.remove(i)) _custom.add(i);
                  }),
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => update(_custom.clear),
              child: Text(t.mcPixNone),
            ),
            TextButton(
              onPressed: () => update(
                () => _custom.addAll(List.generate(kMcPixelBlocks.length, (i) => i)),
              ),
              child: Text(t.mcPixAllBlocks),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: Text(t.mcPixDone),
            ),
          ],
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Widget _exportPanel() {
    final t = L.of(context);
    final empty = _art.isEmpty;
    final upright = _placement != McPixelPlacement.flat;
    void place(McPixelPlacement p) => setState(() {
      _placement = p;
      _schematic = null;
    });

    return McPanel(
      title: t.mcExport,
      icon: Icons.download_rounded,
      child: McFormColumn(
        gap: 10,
        children: [
          McChoice<bool>(
            values: const [true, false],
            selected: upright,
            label: (v) => v ? t.mcPixUpright : t.mcPixLying,
            onSelect: (v) => place(v ? McPixelPlacement.south : McPixelPlacement.flat),
          ),
          if (upright)
            McField(
              label: t.mcPixSeenFrom,
              child: McChoice<McPixelPlacement>(
                values: const [
                  McPixelPlacement.north,
                  McPixelPlacement.east,
                  McPixelPlacement.south,
                  McPixelPlacement.west,
                ],
                selected: _placement,
                label: (p) => switch (p) {
                  McPixelPlacement.north => t.mcPixNorth,
                  McPixelPlacement.east => t.mcPixEast,
                  McPixelPlacement.west => t.mcPixWest,
                  _ => t.mcPixSouth,
                },
                onSelect: place,
              ),
            ),
          if (upright && _art.height > kMcWorldHeight)
            _note(t.mcPixTooTall(kMcWorldHeight), warning: true),
          McChoice<SchematicFormat>(
            values: _formats,
            selected: _format,
            label: (f) => '.${f.extension}',
            onSelect: (f) => setState(() => _format = f),
          ),
          _note(_format.description),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              McButton(
                label: t.mcSaveExtension(_format.extension),
                icon: Icons.save_alt_rounded,
                onTap: empty
                    ? null
                    : () => mcSaveSchematic(
                        context,
                        mcPixelSchematic(_art, _placement, name: _name),
                        _format,
                        _name,
                      ),
              ),
              McButton(
                label: t.mcMapSavePng,
                icon: Icons.image_rounded,
                primary: false,
                onTap: empty ? null : _savePng,
              ),
            ],
          ),
          const SizedBox(height: 2),
          McLabel(t.mcPixCommands),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              McButton(
                label: t.mcSaveExtension('mcfunction'),
                icon: Icons.terminal_rounded,
                primary: false,
                onTap: empty ? null : _saveFunction,
              ),
              McButton(
                label: t.mcPixCopyCommands,
                icon: Icons.copy_rounded,
                primary: false,
                onTap: empty ? null : _copyCommands,
              ),
              McButton(
                label: t.mcPixCopyRemove,
                icon: Icons.layers_clear_rounded,
                primary: false,
                onTap: empty ? null : () => _copyCommands(remove: true),
              ),
            ],
          ),
          _note(upright ? t.mcPixUprightNote : t.mcPixLyingNote),
        ],
      ),
    );
  }

  Widget _materialsPanel() {
    final t = L.of(context);
    final used = _art.counts();
    return McPanel(
      title: t.mcMaterials,
      icon: Icons.inventory_2_rounded,
      trailing: IconButton(
        tooltip: t.mcCopyList,
        icon: Icon(Icons.copy_rounded, size: 17, color: context.luma.textMuted),
        onPressed: () => mcCopy(
          context,
          used.map((u) => '${u.$2}× ${mcPretty(kMcPixelBlocks[u.$1].id)}').join('\n'),
          what: t.mcMaterialListCopied,
        ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 280),
        child: ListView(
          primary: false,
          shrinkWrap: true,
          children: [
            for (final u in used)
              McMaterialRow(material: MaterialCount(kMcPixelBlocks[u.$1].state, u.$2)),
          ],
        ),
      ),
    );
  }
}
