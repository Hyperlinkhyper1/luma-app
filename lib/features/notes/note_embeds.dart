import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_quill/quill_delta.dart';
import 'package:image/image.dart' as img;

import '../../l10n/app_localizations.dart';
import '../../theme/luma_theme.dart';
import 'note_document.dart';
import 'note_view.dart';

/// Pictures in notes: turning picked or pasted files into the data URIs a
/// note stores, and decoding them again for display.
abstract final class NoteImages {
  /// Longest side a stored picture keeps. Notes sync as one document, so a
  /// phone photo is scaled down rather than carried at full size.
  static const maxEdge = 1600;

  /// Size a stored picture is squeezed under before it is accepted.
  static const maxBytes = 1536 * 1024;

  static const extensions = ['png', 'jpg', 'jpeg'];

  static final _cache = <String, Uint8List?>{};

  /// The image bytes inside a `data:` URI, cached because a large picture
  /// would otherwise be base64-decoded on every rebuild.
  static Uint8List? bytesOf(String uri) {
    if (_cache.containsKey(uri)) {
      final bytes = _cache.remove(uri);
      _cache[uri] = bytes;
      return bytes;
    }
    Uint8List? bytes;
    final comma = uri.indexOf(',');
    if (uri.startsWith('data:image/') && comma > 0) {
      try {
        bytes = base64Decode(
          uri.substring(comma + 1).replaceAll(RegExp(r'\s'), ''),
        );
      } on FormatException {
        bytes = null;
      }
    }
    _cache[uri] = bytes;
    while (_cache.length > 24) {
      _cache.remove(_cache.keys.first);
    }
    return bytes;
  }

  /// [bytes] of a PNG or JPEG as a data URI ready to store, off the UI
  /// isolate. Null when the file is not a picture that can be read.
  static Future<String?> prepare(Uint8List bytes) =>
      compute(encodeForNote, bytes);

  /// The synchronous body of [prepare]. A small, upright JPEG or PNG is kept
  /// byte for byte; anything else is decoded, turned upright, scaled down to
  /// [maxEdge] and re-encoded (PNG when it has transparency, JPEG otherwise)
  /// until it fits in [maxBytes].
  static String? encodeForNote(Uint8List bytes) {
    final isPng =
        bytes.length > 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47;
    final isJpeg = bytes.length > 3 && bytes[0] == 0xFF && bytes[1] == 0xD8;
    if (!isPng && !isJpeg) return null;
    final img.Image? decoded;
    try {
      decoded = img.decodeImage(bytes);
    } catch (_) {
      return null;
    }
    if (decoded == null || decoded.width == 0 || decoded.height == 0) {
      return null;
    }
    final rotated = isJpeg && decoded.exif.imageIfd.hasOrientation
        ? decoded.exif.imageIfd.orientation != 1
        : false;
    final longest = math.max(decoded.width, decoded.height);
    if (!rotated && longest <= maxEdge && bytes.length <= maxBytes) {
      return _uri(isPng ? 'png' : 'jpeg', bytes);
    }

    final upright = img.bakeOrientation(decoded);
    final keepPng = isPng && upright.hasAlpha;
    var edge = math.min(maxEdge, math.max(upright.width, upright.height));
    while (true) {
      final scaled = math.max(upright.width, upright.height) > edge
          ? img.copyResize(
              upright,
              width: upright.width >= upright.height ? edge : null,
              height: upright.height > upright.width ? edge : null,
              interpolation: img.Interpolation.average,
            )
          : upright;
      final encoded = keepPng
          ? img.encodePng(scaled, level: 6)
          : img.encodeJpg(scaled, quality: edge < maxEdge ? 80 : 85);
      if (encoded.length <= maxBytes || edge <= 480) {
        return _uri(keepPng ? 'png' : 'jpeg', encoded);
      }
      edge = (edge * 0.75).round();
    }
  }

  static String _uri(String type, List<int> bytes) =>
      'data:image/$type;base64,${base64Encode(bytes)}';
}

/// What the picture and table embeds need from the editor around them.
class NoteEmbedHost {
  NoteEmbedHost({
    required this.palette,
    required this.focusParent,
    required this.flushers,
    required this.onLeave,
    required this.onWrite,
    required this.onDisposedPending,
  });

  final NotePagePalette palette;

  /// Table cells take focus under this node rather than under the editor's,
  /// so the editor sees itself lose focus while a cell is being typed in and
  /// its own key handling (Tab to indent, Space to start a list) stays out
  /// of the cells.
  final FocusNode focusParent;

  /// Table edits are written to the document after a short pause; the editor
  /// runs these before it saves so a save never misses the last keystrokes.
  final Set<VoidCallback> flushers;

  /// Puts the caret on the line after the embed at the given offset, or
  /// just hands focus back to the page when the offset is null.
  final void Function(int? offset) onLeave;

  /// Called right after an embed writes itself into the document, so the
  /// editor counts the note as changed without waiting for the change event.
  final VoidCallback onWrite;

  /// A table torn down with edits it had not written yet (the page closed
  /// mid-pause) hands them here: the embed holding `from` should hold `to`.
  final void Function(String from, String to) onDisposedPending;

  /// Data of a table just inserted from the ribbon; that table focuses its
  /// first cell when it is built.
  String? autofocus;
}

/// The document offset of [node], or of the embed holding [data] when the
/// node has since been replaced (a table writes itself back as a new embed).
int? noteEmbedOffset(QuillController controller, Embed node, String data) {
  if (node.parent != null) {
    final offset = node.documentOffset;
    final leaf = controller.document.querySegmentLeafNode(offset).leaf;
    if (identical(leaf, node)) return offset;
  }
  int? found;
  void walk(Node parent) {
    if (found != null) return;
    if (parent is Embed) {
      if (parent.value.type == node.value.type && parent.value.data == data) {
        found = parent.documentOffset;
      }
      return;
    }
    final Iterable<Node> children = switch (parent) {
      Line line => line.children,
      Block block => block.children,
      _ => const [],
    };
    for (final child in children) {
      walk(child);
    }
  }

  for (final node in controller.document.root.children) {
    walk(node);
  }
  return found;
}

/// Removes the embed at [offset] together with its line.
void removeNoteEmbed(QuillController controller, int offset) {
  final plain = controller.document.toPlainText();
  final ownLine =
      offset + 1 < plain.length - 1 &&
      plain[offset + 1] == '\n' &&
      (offset == 0 || plain[offset - 1] == '\n');
  controller.compose(
    Delta()
      ..retain(offset)
      ..delete(ownLine ? 2 : 1),
    controller.selection,
    ChangeSource.local,
  );
  controller.updateSelection(
    TextSelection.collapsed(offset: offset),
    ChangeSource.local,
  );
}

class NoteImageEmbedBuilder extends EmbedBuilder {
  const NoteImageEmbedBuilder(this.host);

  final NoteEmbedHost host;

  @override
  String get key => NoteEmbed.imageType;

  @override
  bool get expanded => true;

  @override
  Widget build(BuildContext context, EmbedContext embedContext) =>
      _NoteImageBlock(
        controller: embedContext.controller,
        node: embedContext.node,
        readOnly: embedContext.readOnly,
        host: host,
      );
}

class NoteTableEmbedBuilder extends EmbedBuilder {
  const NoteTableEmbedBuilder(this.host);

  final NoteEmbedHost host;

  @override
  String get key => NoteEmbed.tableType;

  @override
  bool get expanded => true;

  @override
  Widget build(BuildContext context, EmbedContext embedContext) =>
      NoteTableBlock(
        controller: embedContext.controller,
        node: embedContext.node,
        readOnly: embedContext.readOnly,
        host: host,
      );
}

Alignment _alignmentOf(Object? align) => switch (align) {
  'center' => Alignment.center,
  'right' => Alignment.centerRight,
  _ => Alignment.centerLeft,
};

enum _ImageAction {
  size25,
  size50,
  size75,
  size100,
  left,
  center,
  right,
  remove,
}

/// A picture on the page. Clicking it opens its size, alignment and remove
/// options.
class _NoteImageBlock extends StatefulWidget {
  const _NoteImageBlock({
    required this.controller,
    required this.node,
    required this.readOnly,
    required this.host,
  });

  final QuillController controller;
  final Embed node;
  final bool readOnly;
  final NoteEmbedHost host;

  @override
  State<_NoteImageBlock> createState() => _NoteImageBlockState();
}

class _NoteImageBlockState extends State<_NoteImageBlock> {
  bool _menuOpen = false;
  bool _hovering = false;

  String get _data => widget.node.value.data as String;

  Future<void> _openMenu(Offset globalPosition) async {
    if (widget.readOnly) return;
    final t = L.of(context);
    final luma = context.luma;
    final width = NoteEmbed.widthOf(
      widget.node.style.attributes['width']?.value,
    );
    final align = widget.node.parent?.style.attributes['align']?.value;
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final local = overlay.globalToLocal(globalPosition);
    PopupMenuEntry<_ImageAction> item(
      _ImageAction action,
      String label, {
      bool checked = false,
      IconData? icon,
    }) => PopupMenuItem<_ImageAction>(
      value: action,
      height: 38,
      child: Row(
        children: [
          SizedBox(
            width: 26,
            child: checked
                ? Icon(Icons.check_rounded, size: 17, color: luma.accent)
                : icon == null
                ? null
                : Icon(icon, size: 17, color: luma.textSecondary),
          ),
          Text(
            label,
            style: TextStyle(color: luma.textPrimary, fontSize: 13.5),
          ),
        ],
      ),
    );
    setState(() => _menuOpen = true);
    final action = await showMenu<_ImageAction>(
      context: context,
      color: luma.surface,
      position: RelativeRect.fromRect(
        Rect.fromLTWH(local.dx, local.dy, 1, 1),
        Offset.zero & overlay.size,
      ),
      items: [
        item(
          _ImageAction.size25,
          t.notesEditorPictureSmall,
          checked: width == 25,
        ),
        item(
          _ImageAction.size50,
          t.notesEditorPictureMedium,
          checked: width == 50,
        ),
        item(
          _ImageAction.size75,
          t.notesEditorPictureLarge,
          checked: width == 75,
        ),
        item(
          _ImageAction.size100,
          t.notesEditorPictureFullWidth,
          checked: width == 100,
        ),
        const PopupMenuDivider(),
        item(
          _ImageAction.left,
          t.notesEditorAlignLeft,
          checked: align == null || align == 'left',
        ),
        item(
          _ImageAction.center,
          t.notesEditorAlignCenter,
          checked: align == 'center',
        ),
        item(
          _ImageAction.right,
          t.notesEditorAlignRight,
          checked: align == 'right',
        ),
        const PopupMenuDivider(),
        item(
          _ImageAction.remove,
          t.notesEditorRemovePicture,
          icon: Icons.delete_outline_rounded,
        ),
      ],
    );
    if (!mounted) return;
    setState(() => _menuOpen = false);
    if (action == null) return;
    final controller = widget.controller;
    final offset = noteEmbedOffset(controller, widget.node, _data);
    if (offset == null) return;
    void resize(int percent) => controller.compose(
      Delta()
        ..retain(offset)
        ..retain(1, {'width': percent >= 100 ? null : '$percent%'}),
      controller.selection,
      ChangeSource.local,
    );
    widget.host.onWrite();
    switch (action) {
      case _ImageAction.size25:
        resize(25);
      case _ImageAction.size50:
        resize(50);
      case _ImageAction.size75:
        resize(75);
      case _ImageAction.size100:
        resize(100);
      case _ImageAction.left:
        controller.formatText(
          offset,
          1,
          Attribute.clone(Attribute.leftAlignment, null),
        );
      case _ImageAction.center:
        controller.formatText(offset, 1, Attribute.centerAlignment);
      case _ImageAction.right:
        controller.formatText(offset, 1, Attribute.rightAlignment);
      case _ImageAction.remove:
        removeNoteEmbed(controller, offset);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.host.palette;
    final bytes = NoteImages.bytesOf(_data);
    final width = NoteEmbed.widthOf(
      widget.node.style.attributes['width']?.value,
    );
    final align = widget.node.parent?.style.attributes['align']?.value;
    final picture = bytes == null
        ? Container(
            height: 80,
            alignment: Alignment.center,
            color: palette.codeBackground,
            child: Icon(Icons.broken_image_outlined, color: palette.muted),
          )
        : Image.memory(
            bytes,
            fit: BoxFit.contain,
            gaplessPlayback: true,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, _, _) => Container(
              height: 80,
              alignment: Alignment.center,
              color: palette.codeBackground,
              child: Icon(Icons.broken_image_outlined, color: palette.muted),
            ),
          );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Align(
        alignment: _alignmentOf(align),
        child: FractionallySizedBox(
          widthFactor: width / 100,
          child: MouseRegion(
            cursor: widget.readOnly
                ? MouseCursor.defer
                : SystemMouseCursors.click,
            onEnter: (_) => setState(() => _hovering = true),
            onExit: (_) => setState(() => _hovering = false),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) => _openMenu(d.globalPosition),
              onSecondaryTapUp: (d) => _openMenu(d.globalPosition),
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    width: 2,
                    color: _menuOpen
                        ? palette.accent
                        : _hovering && !widget.readOnly
                        ? palette.accent.withValues(alpha: 0.45)
                        : Colors.transparent,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: picture,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum _TableAction {
  rowAbove,
  rowBelow,
  columnLeft,
  columnRight,
  deleteRow,
  deleteColumn,
  header,
  deleteTable,
}

/// A table on the page, typed into in place. Cell edits are written back to
/// the document after a short pause or when focus leaves the table; Tab and
/// Shift+Tab move between cells (Tab in the last cell adds a row) and Escape
/// returns to the text after the table.
class NoteTableBlock extends StatefulWidget {
  const NoteTableBlock({
    super.key,
    required this.controller,
    required this.node,
    required this.readOnly,
    required this.host,
  });

  final QuillController controller;
  final Embed node;
  final bool readOnly;
  final NoteEmbedHost host;

  @override
  State<NoteTableBlock> createState() => _NoteTableBlockState();
}

class _NoteTableBlockState extends State<NoteTableBlock> {
  late String _data;
  late NoteTable _table;
  final List<List<TextEditingController>> _cells = [];
  final List<List<FocusNode>> _nodes = [];
  (int, int) _active = (0, 0);
  bool _dirty = false;
  bool _hovering = false;
  bool _focused = false;
  Timer? _commitTimer;

  @override
  void initState() {
    super.initState();
    _data = widget.node.value.data as String;
    _table = NoteTable.tryParse(_data) ?? NoteTable.empty(2, 2);
    _syncCells();
    widget.host.flushers.add(_commit);
    if (widget.host.autofocus == _data) {
      widget.host.autofocus = null;
      _focusCell((0, 0));
    }
  }

  @override
  void didUpdateWidget(NoteTableBlock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.host.flushers != widget.host.flushers) {
      oldWidget.host.flushers.remove(_commit);
      widget.host.flushers.add(_commit);
    }
    final data = widget.node.value.data as String;
    if (data == _data) return;
    _data = data;
    final next = NoteTable.tryParse(data);
    if (next == null || next.encode() == _table.encode()) return;
    _table = next;
    _dirty = false;
    _syncCells();
  }

  @override
  void dispose() {
    _commitTimer?.cancel();
    widget.host.flushers.remove(_commit);
    if (_dirty) widget.host.onDisposedPending(_data, _table.encode());
    for (final row in _cells) {
      for (final cell in row) {
        cell.dispose();
      }
    }
    for (final row in _nodes) {
      for (final node in row) {
        node.dispose();
      }
    }
    super.dispose();
  }

  /// Makes the controllers match [_table], reusing the ones that are already
  /// there so a cell being typed in keeps its focus and caret.
  void _syncCells() {
    while (_cells.length > _table.rowCount) {
      for (final c in _cells.removeLast()) {
        c.dispose();
      }
      for (final n in _nodes.removeLast()) {
        n.dispose();
      }
    }
    for (var r = 0; r < _table.rowCount; r++) {
      if (r == _cells.length) {
        _cells.add([]);
        _nodes.add([]);
      }
      final row = _cells[r];
      final nodes = _nodes[r];
      while (row.length > _table.columnCount) {
        row.removeLast().dispose();
        nodes.removeLast().dispose();
      }
      for (var c = 0; c < _table.columnCount; c++) {
        final text = _table.rows[r][c];
        if (c == row.length) {
          row.add(TextEditingController(text: text));
          nodes.add(FocusNode(debugLabel: 'note table cell'));
        } else if (row[c].text != text) {
          row[c].text = text;
        }
      }
    }
    final (ar, ac) = _active;
    _active = (
      ar.clamp(0, _table.rowCount - 1),
      ac.clamp(0, _table.columnCount - 1),
    );
  }

  void _edited(int row, int column, String text) {
    if (_table.rows[row][column] == text) return;
    _table = _table.withCell(row, column, text);
    _dirty = true;
    _commitTimer?.cancel();
    _commitTimer = Timer(const Duration(milliseconds: 500), _commit);
  }

  void _commit() {
    _commitTimer?.cancel();
    if (!_dirty) return;
    _dirty = false;
    _write(_table);
  }

  void _write(NoteTable table) {
    final encoded = table.encode();
    final controller = widget.controller;
    final offset = noteEmbedOffset(controller, widget.node, _data);
    if (offset == null || encoded == _data) return;
    controller.compose(
      Delta()
        ..retain(offset)
        ..delete(1)
        ..insert({NoteEmbed.tableType: encoded}),
      controller.selection,
      ChangeSource.local,
    );
    _data = encoded;
    widget.host.onWrite();
  }

  void _restructure(NoteTable next, (int, int) focus) {
    _commitTimer?.cancel();
    _dirty = false;
    setState(() {
      _table = next;
      _active = focus;
      _syncCells();
    });
    _write(next);
    _focusCell(_active);
  }

  void _focusCell((int, int) cell) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final (r, c) = cell;
      if (r >= _nodes.length || c >= _nodes[r].length) return;
      _nodes[r][c].requestFocus();
      final controller = _cells[r][c];
      controller.selection = TextSelection(
        baseOffset: 0,
        extentOffset: controller.text.length,
      );
    });
  }

  void _move(int step) {
    final (r, c) = _active;
    final columns = _table.columnCount;
    final index = r * columns + c + step;
    if (index < 0) return;
    if (index >= _table.rowCount * columns) {
      _restructure(_table.insertRow(_table.rowCount), (_table.rowCount, 0));
      return;
    }
    _active = (index ~/ columns, index % columns);
    _focusCell(_active);
  }

  void _leave() {
    _commit();
    final offset = noteEmbedOffset(widget.controller, widget.node, _data);
    if (offset != null) widget.host.onLeave(offset);
  }

  void _act(_TableAction action) {
    _commit();
    final (r, c) = _active;
    switch (action) {
      case _TableAction.rowAbove:
        _restructure(_table.insertRow(r), (r, c));
      case _TableAction.rowBelow:
        _restructure(_table.insertRow(r + 1), (r + 1, c));
      case _TableAction.columnLeft:
        _restructure(_table.insertColumn(c), (r, c));
      case _TableAction.columnRight:
        _restructure(_table.insertColumn(c + 1), (r, c + 1));
      case _TableAction.deleteRow:
        _restructure(_table.removeRow(r), (math.max(0, r - 1), c));
      case _TableAction.deleteColumn:
        _restructure(_table.removeColumn(c), (r, math.max(0, c - 1)));
      case _TableAction.header:
        _restructure(_table.withHeader(!_table.header), (r, c));
      case _TableAction.deleteTable:
        final offset = noteEmbedOffset(widget.controller, widget.node, _data);
        if (offset == null) return;
        removeNoteEmbed(widget.controller, offset);
        widget.host.onWrite();
        widget.host.onLeave(null);
    }
  }

  Widget _menu(BuildContext context, L t, LumaPalette luma) {
    final palette = widget.host.palette;
    PopupMenuEntry<_TableAction> item(
      _TableAction action,
      String label,
      IconData icon, {
      bool enabled = true,
      bool checked = false,
    }) => PopupMenuItem<_TableAction>(
      value: action,
      enabled: enabled,
      height: 38,
      child: Row(
        children: [
          Icon(
            checked ? Icons.check_rounded : icon,
            size: 17,
            color: checked ? luma.accent : luma.textSecondary,
          ),
          const SizedBox(width: 10),
          Text(
            label,
            style: TextStyle(
              fontSize: 13.5,
              color: enabled ? luma.textPrimary : luma.textMuted,
            ),
          ),
        ],
      ),
    );
    final visible = _hovering || _focused || _isTouch(context);
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 120),
      opacity: visible ? 1 : 0,
      child: PopupMenuButton<_TableAction>(
        tooltip: t.notesEditorTableOptions,
        color: luma.surface,
        padding: EdgeInsets.zero,
        iconSize: 18,
        icon: Icon(Icons.more_vert_rounded, color: palette.muted),
        onSelected: _act,
        itemBuilder: (_) => [
          item(
            _TableAction.rowAbove,
            t.notesEditorTableRowAbove,
            Icons.keyboard_arrow_up_rounded,
            enabled: _table.rowCount < NoteTable.maxRows,
          ),
          item(
            _TableAction.rowBelow,
            t.notesEditorTableRowBelow,
            Icons.keyboard_arrow_down_rounded,
            enabled: _table.rowCount < NoteTable.maxRows,
          ),
          item(
            _TableAction.columnLeft,
            t.notesEditorTableColumnLeft,
            Icons.keyboard_arrow_left_rounded,
            enabled: _table.columnCount < NoteTable.maxColumns,
          ),
          item(
            _TableAction.columnRight,
            t.notesEditorTableColumnRight,
            Icons.keyboard_arrow_right_rounded,
            enabled: _table.columnCount < NoteTable.maxColumns,
          ),
          const PopupMenuDivider(),
          item(
            _TableAction.deleteRow,
            t.notesEditorTableDeleteRow,
            Icons.remove_rounded,
            enabled: _table.rowCount > 1,
          ),
          item(
            _TableAction.deleteColumn,
            t.notesEditorTableDeleteColumn,
            Icons.remove_rounded,
            enabled: _table.columnCount > 1,
          ),
          const PopupMenuDivider(),
          item(
            _TableAction.header,
            t.notesEditorTableHeaderRow,
            Icons.title_rounded,
            checked: _table.header,
          ),
          item(
            _TableAction.deleteTable,
            t.notesEditorTableDelete,
            Icons.delete_outline_rounded,
          ),
        ],
      ),
    );
  }

  static bool _isTouch(BuildContext context) =>
      switch (Theme.of(context).platform) {
        TargetPlatform.android || TargetPlatform.iOS => true,
        _ => false,
      };

  Widget _cell(int r, int c, NotePagePalette palette, TextStyle base) {
    final header = _table.header && r == 0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: TextField(
        controller: _cells[r][c],
        focusNode: _nodes[r][c],
        readOnly: widget.readOnly,
        maxLines: null,
        keyboardType: TextInputType.text,
        textInputAction: TextInputAction.next,
        cursorColor: palette.accent,
        style: base.copyWith(
          fontWeight: header ? FontWeight.w600 : FontWeight.w400,
        ),
        decoration: const InputDecoration(
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          filled: false,
          isDense: true,
          contentPadding: EdgeInsets.zero,
        ),
        onTap: () => _active = (r, c),
        onChanged: (text) => _edited(r, c, text),
        onSubmitted: (_) => _move(_table.columnCount),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final palette = widget.host.palette;
    final base = TextStyle(color: palette.text, fontSize: 15, height: 1.4);
    final table = Table(
      border: TableBorder.all(color: palette.border),
      defaultVerticalAlignment: TableCellVerticalAlignment.top,
      children: [
        for (var r = 0; r < _table.rowCount; r++)
          TableRow(
            decoration: _table.header && r == 0
                ? BoxDecoration(color: palette.codeBackground)
                : null,
            children: [
              for (var c = 0; c < _table.columnCount; c++)
                Focus(
                  skipTraversal: true,
                  canRequestFocus: false,
                  onFocusChange: (focused) {
                    if (focused) _active = (r, c);
                  },
                  child: _cell(r, c, palette, base),
                ),
            ],
          ),
      ],
    );
    return Focus(
      parentNode: widget.host.focusParent,
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (focused) {
        setState(() => _focused = focused);
        if (!focused) _commit();
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.tab): () => _move(1),
          const SingleActivator(LogicalKeyboardKey.tab, shift: true): () =>
              _move(-1),
          const SingleActivator(LogicalKeyboardKey.escape): _leave,
        },
        child: MouseRegion(
          onEnter: (_) => setState(() => _hovering = true),
          onExit: (_) => setState(() => _hovering = false),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: table),
                SizedBox(
                  width: 30,
                  child: widget.readOnly ? null : _menu(context, t, luma),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The Insert tab's table button: a grid to sweep out the size, as in Word.
class NoteTableSizePicker extends StatefulWidget {
  const NoteTableSizePicker({
    super.key,
    required this.onPick,
    this.rows = 8,
    this.columns = 10,
  });

  final void Function(int rows, int columns) onPick;
  final int rows;
  final int columns;

  @override
  State<NoteTableSizePicker> createState() => _NoteTableSizePickerState();
}

class _NoteTableSizePickerState extends State<NoteTableSizePicker> {
  int _rows = 0;
  int _columns = 0;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    const cell = 20.0;
    return Padding(
      padding: const EdgeInsets.all(10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _rows == 0
                ? t.notesEditorInsertTable
                : t.notesEditorTableSize(_rows, _columns),
            style: TextStyle(color: luma.textSecondary, fontSize: 12.5),
          ),
          const SizedBox(height: 8),
          MouseRegion(
            onExit: (_) => setState(() {
              _rows = 0;
              _columns = 0;
            }),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var r = 1; r <= widget.rows; r++)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var c = 1; c <= widget.columns; c++)
                        MouseRegion(
                          cursor: SystemMouseCursors.click,
                          onEnter: (_) => setState(() {
                            _rows = r;
                            _columns = c;
                          }),
                          child: GestureDetector(
                            key: ValueKey('note-table-size-$r-$c'),
                            onTap: () => widget.onPick(r, c),
                            child: Container(
                              width: cell,
                              height: cell,
                              margin: const EdgeInsets.all(1.5),
                              decoration: BoxDecoration(
                                color: r <= _rows && c <= _columns
                                    ? luma.accentSubtle
                                    : luma.background,
                                borderRadius: BorderRadius.circular(3),
                                border: Border.all(
                                  color: r <= _rows && c <= _columns
                                      ? luma.accent
                                      : luma.border,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A picture or table as a note card shows it: a thumbnail, or the first
/// rows of the table.
class NoteEmbedPreview extends StatelessWidget {
  const NoteEmbedPreview({super.key, required this.embed, this.align});

  final NoteEmbed embed;
  final String? align;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    if (embed.isPageBreak) {
      return Text(
        L.of(context).notesEditorPageBreak,
        style: TextStyle(color: luma.textMuted, fontSize: 11),
      );
    }
    if (embed.isImage) {
      final bytes = NoteImages.bytesOf(embed.data);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Align(
          alignment: _alignmentOf(align),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 140),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: bytes == null
                  ? Icon(Icons.broken_image_outlined, color: luma.textMuted)
                  : Image.memory(
                      bytes,
                      fit: BoxFit.contain,
                      gaplessPlayback: true,
                      cacheHeight: 280,
                      errorBuilder: (_, _, _) => Icon(
                        Icons.broken_image_outlined,
                        color: luma.textMuted,
                      ),
                    ),
            ),
          ),
        ),
      );
    }
    final table = embed.table;
    if (table == null) return const SizedBox.shrink();
    const shownRows = 4;
    final style = TextStyle(color: luma.textPrimary, fontSize: 12.5);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Table(
        border: TableBorder.all(color: luma.border),
        children: [
          for (var r = 0; r < math.min(shownRows, table.rowCount); r++)
            TableRow(
              decoration: table.header && r == 0
                  ? BoxDecoration(color: luma.background)
                  : null,
              children: [
                for (final cell in table.rows[r])
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 3,
                    ),
                    child: Text(
                      cell,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: table.header && r == 0
                          ? style.copyWith(fontWeight: FontWeight.w600)
                          : style,
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
