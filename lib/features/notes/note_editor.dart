import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_quill/quill_delta.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/luma_theme.dart';
import 'note_document.dart';
import 'notes_repository.dart';

const double _pageWidth = 816;
const double _baseFontSize = 16;
const List<int> _fontSizes = [8, 9, 10, 11, 12, 14, 16, 18, 20, 24, 28, 32, 36, 48, 72];

const List<String> _textColors = [
  '#e53935', '#fb8c00', '#fdd835', '#43a047', '#00acc1', '#1e88e5', '#5e35b1', '#d81b60',
  '#b71c1c', '#e65100', '#f9a825', '#1b5e20', '#006064', '#0d47a1', '#311b92', '#880e4f',
  '#ffffff', '#e0e0e0', '#bdbdbd', '#9e9e9e', '#757575', '#616161', '#424242', '#000000',
];

const List<String> _highlightColors = [
  '#66ffeb3b', '#664caf50', '#6600bcd4', '#662196f3',
  '#669c27b0', '#66e91e63', '#66f44336', '#66ff9800',
];

/// Parses the `#rrggbb` / `#aarrggbb` strings the editor stores.
Color? noteColor(Object? value) {
  if (value is! String || !value.startsWith('#')) return null;
  final hex = value.substring(1);
  final parsed = int.tryParse(hex.length == 6 ? 'ff$hex' : hex, radix: 16);
  return parsed == null ? null : Color(parsed);
}

String formatNoteTime(L t, DateTime dt) {
  final diff = DateTime.now().difference(dt);
  if (diff.inSeconds < 60) return t.commonJustNow;
  if (diff.inMinutes < 60) return t.commonMinutesAgo(diff.inMinutes);
  if (diff.inHours < 24) return t.commonHoursAgo(diff.inHours);
  if (diff.inDays < 7) return t.commonDaysAgo(diff.inDays);
  return '${dt.day}/${dt.month}/${dt.year}';
}

/// A note opened as a document: a ribbon of formatting tools over a page,
/// with a word count underneath. Edits save on their own shortly after
/// typing stops, on Ctrl+S, and when the editor closes.
class NoteEditor extends StatefulWidget {
  const NoteEditor({
    super.key,
    required this.note,
    required this.onSave,
    required this.onClose,
    required this.onDelete,
  });

  final Note note;
  final void Function(String title, List<Map<String, Object?>> rich) onSave;
  final VoidCallback onClose;
  final VoidCallback onDelete;

  @override
  State<NoteEditor> createState() => _NoteEditorState();
}

enum _SaveState { untouched, pending, saved }

class _NoteEditorState extends State<NoteEditor> with WidgetsBindingObserver {
  late final TextEditingController _title = TextEditingController(
    text: widget.note.title,
  );
  late final QuillController _controller = QuillController(
    document: Document.fromJson(
      NoteDocument.normalize(
        widget.note.rich ?? NoteDocument.fromPlain(widget.note.content),
      ),
    ),
    selection: const TextSelection.collapsed(offset: 0),
    config: QuillControllerConfig(
      // Pasted HTML can carry images and size or colour values the editor
      // cannot render; both would break the page, so they are dropped.
      // ignore: experimental_member_use
      clipboardConfig: QuillClipboardConfig(
        // ignore: experimental_member_use
        onRichTextPaste: (delta, isExternal) async =>
            Delta.fromJson(NoteDocument.cleanFragment(delta.toJson())),
      ),
    ),
  );
  final FocusNode _focus = FocusNode();
  final ScrollController _scroll = ScrollController();
  final ValueNotifier<_SaveState> _saveState = ValueNotifier(
    _SaveState.untouched,
  );
  final ValueNotifier<(int, int)> _counts = ValueNotifier((0, 0));
  late final StreamSubscription<DocChange> _changes;
  Timer? _saveTimer;
  bool _dirty = false;
  bool _closed = false;
  late String _savedTitle = widget.note.title;

  /// Built once per theme/locale and handed back unchanged on every rebuild.
  /// A new QuillEditor makes flutter_quill re-merge its styles, which
  /// re-lays out every line; each autosave rebuilds this widget.
  Widget? _editor;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _changes = _controller.document.changes.listen((_) => _markDirty());
    _title.addListener(() {
      if (_title.text != _savedTitle) _markDirty();
    });
    _updateCounts();
    if (widget.note.title.isNotEmpty || widget.note.content.isNotEmpty) {
      _controller.moveCursorToEnd();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _editor = QuillEditor(
      controller: _controller,
      focusNode: _focus,
      scrollController: _scroll,
      config: QuillEditorConfig(
        scrollable: false,
        placeholder: L.of(context).notesJotHint,
        customStyles: _editorStyles(context, context.luma),
        showCodeBlockLineNumbers: false,
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _saveTimer?.cancel();
    if (_dirty && !_closed) {
      final title = _title.text;
      final rich = _currentRich();
      final onSave = widget.onSave;
      WidgetsBinding.instance.addPostFrameCallback((_) => onSave(title, rich));
    }
    _changes.cancel();
    _controller.dispose();
    _title.dispose();
    _focus.dispose();
    _scroll.dispose();
    _saveState.dispose();
    _counts.dispose();
    super.dispose();
  }

  @override
  Future<bool> didPopRoute() async {
    if (ModalRoute.of(context)?.isCurrent == false) return false;
    _close();
    return true;
  }

  List<Map<String, Object?>> _currentRich() =>
      NoteDocument.normalize(_controller.document.toDelta().toJson());

  void _markDirty() {
    _dirty = true;
    _saveState.value = _SaveState.pending;
    _updateCounts();
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 700), _save);
  }

  void _updateCounts() {
    final text = _controller.document.toPlainText();
    _counts.value = (
      RegExp(r'\S+').allMatches(text).length,
      text.replaceAll('\n', '').length,
    );
  }

  void _save() {
    _saveTimer?.cancel();
    if (!_dirty) return;
    _dirty = false;
    _savedTitle = _title.text;
    widget.onSave(_title.text, _currentRich());
    if (mounted) _saveState.value = _SaveState.saved;
  }

  void _close() {
    if (_closed) return;
    _save();
    _closed = true;
    widget.onClose();
  }

  void _delete() {
    _saveTimer?.cancel();
    _dirty = false;
    _closed = true;
    widget.onDelete();
  }

  void _focusEnd() {
    _focus.requestFocus();
    _controller.moveCursorToEnd();
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): _save,
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            decoration: BoxDecoration(
              color: luma.surface,
              border: Border(bottom: BorderSide(color: luma.border)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _header(luma, t),
                Divider(height: 1, thickness: 1, color: luma.border),
                TextFieldTapRegion(
                  child: _Ribbon(controller: _controller, editorFocus: _focus),
                ),
              ],
            ),
          ),
          Expanded(child: _page(luma)),
          _statusBar(luma, t),
        ],
      ),
    );
  }

  Widget _header(LumaPalette luma, L t) => Padding(
    padding: const EdgeInsets.fromLTRB(6, 6, 10, 6),
    child: Row(
      children: [
        _RibbonButton(
          icon: Icons.arrow_back_rounded,
          tooltip: t.notesBackTooltip,
          onTap: _close,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: TextField(
            controller: _title,
            style: TextStyle(
              color: luma.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
            decoration: InputDecoration(
              hintText: t.commonTitle,
              hintStyle: TextStyle(color: luma.textMuted),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 8),
            ),
            textInputAction: TextInputAction.next,
            onSubmitted: (_) => _focus.requestFocus(),
          ),
        ),
        const SizedBox(width: 12),
        ValueListenableBuilder<_SaveState>(
          valueListenable: _saveState,
          builder: (context, state, _) => Text(
            switch (state) {
              _SaveState.untouched => formatNoteTime(t, widget.note.updatedAt),
              _SaveState.pending => t.notesEditorSaving,
              _SaveState.saved => t.commonSaved,
            },
            style: TextStyle(color: luma.textMuted, fontSize: 12),
          ),
        ),
        const SizedBox(width: 8),
        _RibbonButton(
          icon: Icons.delete_outline_rounded,
          tooltip: t.commonDelete,
          onTap: _delete,
        ),
      ],
    ),
  );

  Widget _page(LumaPalette luma) => LayoutBuilder(
    builder: (context, constraints) {
      final narrow = constraints.maxWidth < 600;
      final margin = narrow ? 0.0 : 28.0;
      final width = narrow
          ? constraints.maxWidth
          : (constraints.maxWidth - margin * 2).clamp(0.0, _pageWidth);
      final padding = narrow
          ? const EdgeInsets.fromLTRB(18, 16, 18, 40)
          : EdgeInsets.symmetric(
              horizontal: width < 700 ? 44 : 72,
              vertical: 56,
            );
      final minHeight = (constraints.maxHeight - margin * 2).clamp(
        0.0,
        double.infinity,
      );
      return SingleChildScrollView(
        controller: _scroll,
        padding: EdgeInsets.all(margin),
        child: Center(
          child: SizedBox(
            width: width,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: minHeight),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _focusEnd,
                      child: DecoratedBox(
                        decoration: narrow
                            ? const BoxDecoration()
                            : BoxDecoration(
                                color: luma.surface,
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: luma.border),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.18),
                                    blurRadius: 18,
                                    offset: const Offset(0, 6),
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ),
                  Padding(padding: padding, child: _editor),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _statusBar(LumaPalette luma, L t) => Container(
    height: 28,
    padding: const EdgeInsets.symmetric(horizontal: 14),
    decoration: BoxDecoration(
      color: luma.surface,
      border: Border(top: BorderSide(color: luma.border)),
    ),
    alignment: Alignment.centerLeft,
    child: ValueListenableBuilder<(int, int)>(
      valueListenable: _counts,
      builder: (context, counts, _) => Text(
        '${t.notesEditorWordCount(counts.$1)}  ·  '
        '${t.notesEditorCharacterCount(counts.$2)}',
        style: TextStyle(color: luma.textMuted, fontSize: 11.5),
      ),
    ),
  );
}

DefaultStyles _editorStyles(BuildContext context, LumaPalette luma) {
  final base = DefaultTextStyle.of(context).style.copyWith(
    color: luma.textPrimary,
    fontSize: _baseFontSize,
    height: 1.55,
    decoration: TextDecoration.none,
  );
  const mono = TextStyle(
    fontFamily: 'Consolas',
    fontFamilyFallback: ['Menlo', 'Roboto Mono', 'monospace'],
  );
  const flush = HorizontalSpacing(0, 0);
  DefaultTextBlockStyle block(
    TextStyle style,
    VerticalSpacing spacing, {
    VerticalSpacing lineSpacing = VerticalSpacing.zero,
    BoxDecoration? decoration,
  }) => DefaultTextBlockStyle(style, flush, spacing, lineSpacing, decoration);

  return DefaultStyles(
    h1: block(
      base.copyWith(
        fontSize: _headingSizes[1],
        height: 1.25,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
      ),
      const VerticalSpacing(18, 6),
    ),
    h2: block(
      base.copyWith(
        fontSize: _headingSizes[2],
        height: 1.3,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
      ),
      const VerticalSpacing(14, 4),
    ),
    h3: block(
      base.copyWith(
        fontSize: _headingSizes[3],
        height: 1.35,
        fontWeight: FontWeight.w600,
      ),
      const VerticalSpacing(10, 2),
    ),
    paragraph: block(base, const VerticalSpacing(2, 2)),
    lists: DefaultListBlockStyle(
      base,
      flush,
      const VerticalSpacing(4, 4),
      const VerticalSpacing(1, 1),
      null,
      null,
    ),
    quote: block(
      base.copyWith(color: luma.textSecondary, fontStyle: FontStyle.italic),
      const VerticalSpacing(6, 6),
      lineSpacing: const VerticalSpacing(2, 2),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(width: 3, color: luma.accent)),
      ),
    ),
    code: block(
      mono.copyWith(fontSize: 13.5, height: 1.5, color: luma.textPrimary),
      const VerticalSpacing(6, 6),
      decoration: BoxDecoration(
        color: luma.background,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: luma.border),
      ),
    ),
    inlineCode: InlineCodeStyle(
      style: mono.copyWith(fontSize: 14, color: luma.accent),
      backgroundColor: luma.background,
      radius: const Radius.circular(4),
    ),
    link: TextStyle(color: luma.accent, decoration: TextDecoration.underline),
    placeHolder: block(
      base.copyWith(color: luma.textMuted),
      VerticalSpacing.zero,
    ),
    indent: block(base, VerticalSpacing.zero),
    align: block(base, VerticalSpacing.zero),
    leading: block(base, VerticalSpacing.zero),
  );
}

const Map<int, double> _headingSizes = {1: 30, 2: 24, 3: 20};

/// The Word-style toolbar. Every control reads its state from the current
/// selection, applies to it, and hands focus straight back to the page.
class _Ribbon extends StatefulWidget {
  const _Ribbon({required this.controller, required this.editorFocus});

  final QuillController controller;
  final FocusNode editorFocus;

  @override
  State<_Ribbon> createState() => _RibbonState();
}

/// The controller notifies on every keystroke, but the ribbon only shows the
/// formatting at the caret and whether undo/redo are possible. Rebuilding its
/// buttons (each with a Tooltip, which sits on an OverlayPortal) per keystroke
/// made typing lag, so it rebuilds only when that shown state changes, and
/// otherwise hands back the same widget so nothing under it rebuilds either.
class _RibbonState extends State<_Ribbon> {
  late Style _style;
  late bool _hasUndo;
  late bool _hasRedo;
  Widget? _built;

  QuillController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _read();
    controller.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(_Ribbon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      controller.addListener(_onControllerChanged);
      _read();
      _built = null;
    } else if (oldWidget.editorFocus != widget.editorFocus) {
      _built = null;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _built = null;
  }

  @override
  void dispose() {
    controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _read() {
    _style = controller.getSelectionStyle();
    _hasUndo = controller.hasUndo;
    _hasRedo = controller.hasRedo;
  }

  void _onControllerChanged() {
    final style = controller.getSelectionStyle();
    if (controller.hasUndo == _hasUndo &&
        controller.hasRedo == _hasRedo &&
        mapEquals(style.attributes, _style.attributes)) {
      return;
    }
    setState(() {
      _read();
      _built = null;
    });
  }

  void _apply(Attribute<dynamic> attribute) {
    controller.formatSelection(attribute);
    widget.editorFocus.requestFocus();
  }

  void _toggle(Style style, Attribute<dynamic> attribute) => _apply(
    style.attributes.containsKey(attribute.key)
        ? Attribute.clone(attribute, null)
        : attribute,
  );

  void _toggleList(Style style, Attribute<String?> attribute) {
    final current = style.attributes[Attribute.list.key]?.value;
    final isChecklist = attribute.value == Attribute.unchecked.value;
    final on = isChecklist
        ? current == Attribute.checked.value ||
              current == Attribute.unchecked.value
        : current == attribute.value;
    _apply(on ? Attribute.clone(Attribute.list, null) : attribute);
  }

  void _clearFormatting() {
    final keys = <String>{};
    for (final style in controller.getAllSelectionStyles()) {
      keys.addAll(style.attributes.keys);
    }
    keys.addAll(controller.getSelectionStyle().attributes.keys);
    for (final key in keys) {
      final attribute = Attribute.fromKeyValue(key, null);
      if (attribute != null) controller.formatSelection(attribute);
    }
    widget.editorFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) => _built ??= _buildRibbon(context);

  Widget _buildRibbon(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final editorFocus = widget.editorFocus;
    final style = _style;
    final attrs = style.attributes;
    final header = attrs[Attribute.header.key]?.value as int?;
    final list = attrs[Attribute.list.key]?.value;
    final align = attrs[Attribute.align.key]?.value;
    final size = attrs[Attribute.size.key]?.value;
    final shownSize =
        double.tryParse('$size')?.round() ??
        (_headingSizes[header] ?? _baseFontSize).round();
    final color = noteColor(attrs[Attribute.color.key]?.value);
    final highlight = noteColor(attrs[Attribute.background.key]?.value);

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      child: Row(
        children: [
          _RibbonButton(
            icon: Icons.undo_rounded,
            tooltip: t.commonUndo,
            enabled: _hasUndo,
            onTap: () {
              controller.undo();
              editorFocus.requestFocus();
            },
          ),
          _RibbonButton(
            icon: Icons.redo_rounded,
            tooltip: t.commonRedo,
            enabled: _hasRedo,
            onTap: () {
              controller.redo();
              editorFocus.requestFocus();
            },
          ),
          const _RibbonDivider(),
          _RibbonMenu(
            tooltip: t.notesEditorTextStyle,
            width: 132,
            label: header == null || header > 3
                ? t.notesEditorNormalText
                : t.notesEditorHeading(header),
            items: [
              _MenuEntry(
                label: t.notesEditorNormalText,
                selected: header == null,
                style: const TextStyle(fontSize: 14),
                onTap: () => _apply(Attribute.header),
              ),
              for (final level in const [1, 2, 3])
                _MenuEntry(
                  label: t.notesEditorHeading(level),
                  selected: header == level,
                  style: TextStyle(
                    fontSize: 14 + (4 - level) * 3.0,
                    fontWeight: FontWeight.w700,
                  ),
                  onTap: () => _apply(
                    switch (level) {
                      1 => Attribute.h1,
                      2 => Attribute.h2,
                      _ => Attribute.h3,
                    },
                  ),
                ),
            ],
          ),
          const SizedBox(width: 6),
          _RibbonMenu(
            tooltip: t.notesEditorFontSize,
            width: 64,
            label: '$shownSize',
            items: [
              for (final s in _fontSizes)
                _MenuEntry(
                  label: '$s',
                  selected: shownSize == s,
                  onTap: () => _apply(
                    SizeAttribute(
                      s == _baseFontSize && header == null ? null : '$s',
                    ),
                  ),
                ),
            ],
          ),
          const _RibbonDivider(),
          _RibbonButton(
            icon: Icons.format_bold_rounded,
            tooltip: t.notesEditorBold,
            active: attrs.containsKey(Attribute.bold.key),
            onTap: () => _toggle(style, Attribute.bold),
          ),
          _RibbonButton(
            icon: Icons.format_italic_rounded,
            tooltip: t.notesEditorItalic,
            active: attrs.containsKey(Attribute.italic.key),
            onTap: () => _toggle(style, Attribute.italic),
          ),
          _RibbonButton(
            icon: Icons.format_underlined_rounded,
            tooltip: t.notesEditorUnderline,
            active: attrs.containsKey(Attribute.underline.key),
            onTap: () => _toggle(style, Attribute.underline),
          ),
          _RibbonButton(
            icon: Icons.strikethrough_s_rounded,
            tooltip: t.notesEditorStrikethrough,
            active: attrs.containsKey(Attribute.strikeThrough.key),
            onTap: () => _toggle(style, Attribute.strikeThrough),
          ),
          const SizedBox(width: 4),
          _ColorMenu(
            icon: Icons.format_color_text_rounded,
            tooltip: t.notesEditorTextColor,
            bar: color ?? luma.textPrimary,
            colors: _textColors,
            resetLabel: t.notesEditorAutomaticColor,
            onPick: (hex) => _apply(ColorAttribute(hex)),
          ),
          _ColorMenu(
            icon: Icons.border_color_rounded,
            tooltip: t.notesEditorHighlight,
            bar: highlight ?? const Color(0xFFFFEB3B),
            colors: _highlightColors,
            resetLabel: t.notesEditorNoHighlight,
            onPick: (hex) => _apply(BackgroundAttribute(hex)),
          ),
          const _RibbonDivider(),
          _RibbonButton(
            icon: Icons.format_list_bulleted_rounded,
            tooltip: t.notesEditorBulletList,
            active: list == Attribute.ul.value,
            onTap: () => _toggleList(style, Attribute.ul),
          ),
          _RibbonButton(
            icon: Icons.format_list_numbered_rounded,
            tooltip: t.notesEditorNumberedList,
            active: list == Attribute.ol.value,
            onTap: () => _toggleList(style, Attribute.ol),
          ),
          _RibbonButton(
            icon: Icons.checklist_rounded,
            tooltip: t.notesEditorChecklist,
            active:
                list == Attribute.checked.value ||
                list == Attribute.unchecked.value,
            onTap: () => _toggleList(style, Attribute.unchecked),
          ),
          const _RibbonDivider(),
          _RibbonButton(
            icon: Icons.format_align_left_rounded,
            tooltip: t.notesEditorAlignLeft,
            active: align == null || align == 'left',
            onTap: () => _apply(Attribute.clone(Attribute.leftAlignment, null)),
          ),
          _RibbonButton(
            icon: Icons.format_align_center_rounded,
            tooltip: t.notesEditorAlignCenter,
            active: align == 'center',
            onTap: () => _apply(Attribute.centerAlignment),
          ),
          _RibbonButton(
            icon: Icons.format_align_right_rounded,
            tooltip: t.notesEditorAlignRight,
            active: align == 'right',
            onTap: () => _apply(Attribute.rightAlignment),
          ),
          _RibbonButton(
            icon: Icons.format_align_justify_rounded,
            tooltip: t.notesEditorJustify,
            active: align == 'justify',
            onTap: () => _apply(Attribute.justifyAlignment),
          ),
          const _RibbonDivider(),
          _RibbonButton(
            icon: Icons.format_indent_decrease_rounded,
            tooltip: t.notesEditorIndentLess,
            onTap: () {
              controller.indentSelection(false);
              editorFocus.requestFocus();
            },
          ),
          _RibbonButton(
            icon: Icons.format_indent_increase_rounded,
            tooltip: t.notesEditorIndentMore,
            onTap: () {
              controller.indentSelection(true);
              editorFocus.requestFocus();
            },
          ),
          const _RibbonDivider(),
          _RibbonButton(
            icon: Icons.format_quote_rounded,
            tooltip: t.notesEditorQuote,
            active: attrs.containsKey(Attribute.blockQuote.key),
            onTap: () => _toggle(style, Attribute.blockQuote),
          ),
          _RibbonButton(
            icon: Icons.code_rounded,
            tooltip: t.notesEditorCodeBlock,
            active: attrs.containsKey(Attribute.codeBlock.key),
            onTap: () => _toggle(style, Attribute.codeBlock),
          ),
          const _RibbonDivider(),
          _RibbonButton(
            icon: Icons.format_clear_rounded,
            tooltip: t.notesEditorClearFormatting,
            onTap: _clearFormatting,
          ),
        ],
      ),
    );
  }
}

class _RibbonDivider extends StatelessWidget {
  const _RibbonDivider();

  @override
  Widget build(BuildContext context) => Container(
    width: 1,
    height: 22,
    margin: const EdgeInsets.symmetric(horizontal: 7),
    color: context.luma.border,
  );
}

class _RibbonButton extends StatelessWidget {
  const _RibbonButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.active = false,
    this.enabled = true,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    waitDuration: const Duration(milliseconds: 400),
    child: _RibbonButtonFace(
      icon: icon,
      onTap: onTap,
      active: active,
      enabled: enabled,
    ),
  );
}

/// The hoverable part of a [_RibbonButton], kept under its Tooltip so that
/// hovering rebuilds only this and not the Tooltip.
class _RibbonButtonFace extends StatefulWidget {
  const _RibbonButtonFace({
    required this.icon,
    required this.onTap,
    required this.active,
    required this.enabled,
  });

  final IconData icon;
  final VoidCallback onTap;
  final bool active;
  final bool enabled;

  @override
  State<_RibbonButtonFace> createState() => _RibbonButtonFaceState();
}

class _RibbonButtonFaceState extends State<_RibbonButtonFace> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final color = !widget.enabled
        ? luma.textMuted.withValues(alpha: 0.45)
        : widget.active
        ? luma.accent
        : luma.textSecondary;
    return MouseRegion(
      cursor: widget.enabled
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.enabled ? widget.onTap : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          width: 34,
          height: 34,
          margin: const EdgeInsets.symmetric(horizontal: 1),
          decoration: BoxDecoration(
            color: widget.active
                ? luma.accentSubtle
                : (_hovering && widget.enabled
                      ? luma.surfaceHover
                      : Colors.transparent),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Icon(widget.icon, size: 20, color: color),
        ),
      ),
    );
  }
}

class _MenuEntry {
  const _MenuEntry({
    required this.label,
    required this.onTap,
    this.selected = false,
    this.style,
  });

  final String label;
  final VoidCallback onTap;
  final bool selected;
  final TextStyle? style;
}

/// A dropdown field in the ribbon (text style, font size).
class _RibbonMenu extends StatelessWidget {
  const _RibbonMenu({
    required this.tooltip,
    required this.label,
    required this.width,
    required this.items,
  });

  final String tooltip;
  final String label;
  final double width;
  final List<_MenuEntry> items;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return MenuAnchor(
      style: _menuStyle(luma),
      menuChildren: [
        for (final item in items)
          MenuItemButton(
            onPressed: item.onTap,
            style: MenuItemButton.styleFrom(
              backgroundColor: item.selected ? luma.accentSubtle : null,
              minimumSize: Size(width + 40, 36),
            ),
            child: Text(
              item.label,
              style: (item.style ?? const TextStyle(fontSize: 14)).copyWith(
                color: item.selected ? luma.accent : luma.textPrimary,
              ),
            ),
          ),
      ],
      builder: (context, menu, _) => Tooltip(
        message: tooltip,
        waitDuration: const Duration(milliseconds: 400),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => menu.isOpen ? menu.close() : menu.open(),
            child: Container(
              width: width,
              height: 32,
              padding: const EdgeInsets.only(left: 10, right: 4),
              decoration: BoxDecoration(
                color: luma.background,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: luma.border),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: luma.textPrimary, fontSize: 13),
                    ),
                  ),
                  Icon(
                    Icons.arrow_drop_down_rounded,
                    size: 20,
                    color: luma.textSecondary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A colour button with the current colour as a bar under its icon, opening
/// a swatch grid.
class _ColorMenu extends StatefulWidget {
  const _ColorMenu({
    required this.icon,
    required this.tooltip,
    required this.bar,
    required this.colors,
    required this.resetLabel,
    required this.onPick,
  });

  final IconData icon;
  final String tooltip;
  final Color bar;
  final List<String> colors;
  final String resetLabel;
  final void Function(String? hex) onPick;

  @override
  State<_ColorMenu> createState() => _ColorMenuState();
}

class _ColorMenuState extends State<_ColorMenu> {
  final MenuController _menu = MenuController();

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return MenuAnchor(
      controller: _menu,
      style: _menuStyle(luma),
      menuChildren: [
        Padding(
          padding: const EdgeInsets.all(10),
          child: SizedBox(
            width: 8 * 26.0,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                MenuItemButton(
                  onPressed: () => widget.onPick(null),
                  leadingIcon: Icon(
                    Icons.format_color_reset_rounded,
                    size: 18,
                    color: luma.textSecondary,
                  ),
                  child: Text(
                    widget.resetLabel,
                    style: TextStyle(color: luma.textPrimary, fontSize: 13),
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  children: [
                    for (final hex in widget.colors)
                      _Swatch(
                        color: noteColor(hex)!,
                        onTap: () {
                          _menu.close();
                          widget.onPick(hex);
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
      builder: (context, menu, _) => Tooltip(
        message: widget.tooltip,
        waitDuration: const Duration(milliseconds: 400),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => menu.isOpen ? menu.close() : menu.open(),
            child: SizedBox(
              width: 38,
              height: 34,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(widget.icon, size: 18, color: luma.textSecondary),
                  const SizedBox(height: 2),
                  Container(
                    width: 18,
                    height: 4,
                    decoration: BoxDecoration(
                      color: widget.bar,
                      borderRadius: BorderRadius.circular(1),
                      border: Border.all(
                        color: luma.border.withValues(alpha: 0.6),
                        width: 0.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.color, required this.onTap});

  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.click,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        width: 22,
        height: 22,
        margin: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: context.luma.border),
        ),
      ),
    ),
  );
}

MenuStyle _menuStyle(LumaPalette luma) => MenuStyle(
  backgroundColor: WidgetStatePropertyAll(luma.surface),
  surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
  side: WidgetStatePropertyAll(BorderSide(color: luma.border)),
  shape: WidgetStatePropertyAll(
    RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
  ),
);
