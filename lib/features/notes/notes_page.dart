import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/app_localizations.dart';
import '../../settings/settings_controller.dart';
import '../../settings/settings_scope.dart';
import '../../theme/luma_theme.dart';
import 'note_ai.dart';
import 'note_document.dart';
import 'note_editor.dart';
import 'note_embeds.dart';
import 'note_page_dialog.dart';
import 'note_page_setup.dart';
import 'note_view.dart';
import 'notes_repository.dart';

final _checklistRegex = RegExp(r'^\[( |x|X)\] (.*)$');

const double _cardWidth = 240;
const double _compactCardWidth = 180;
const double _listMaxWidth = 760;
const double _gap = 16;
const double _cardRadius = 8;

/// Notes laid out like a sticky-note board: a "take a note" composer on top
/// and a masonry grid of cards below. Opening a card swaps the board for a
/// full document editor ([NoteEditor]) in the same place.
class NotesPage extends StatefulWidget {
  const NotesPage({super.key});

  @override
  State<NotesPage> createState() => _NotesPageState();
}

class _NotesPageState extends State<NotesPage> {
  late final NotesRepository _repo = NotesRepository();
  String? _openId;
  int _openCount = 0;
  SettingsController? _settings;
  NoteBoardView _localBoard = NoteBoardView.grid;
  NotePageSetup _localNewPage = const NotePageSetup();

  NotePageSetup get _newPage {
    final settings = _settings;
    return settings == null
        ? _localNewPage
        : NoteViewPrefs.fromJson(settings.noteView).newPage;
  }

  void _rememberNewPage(NotePageSetup page) {
    final settings = _settings;
    if (settings == null) {
      _localNewPage = page;
    } else {
      settings.setNoteView(
        NoteViewPrefs.fromJson(settings.noteView).copyWith(newPage: page).toJson(),
      );
    }
  }

  NoteBoardView get _boardView {
    final settings = _settings;
    return settings == null
        ? _localBoard
        : NoteViewPrefs.fromJson(settings.noteView).board;
  }

  void _setBoardView(NoteBoardView view) {
    final settings = _settings;
    if (settings == null) {
      setState(() => _localBoard = view);
    } else {
      settings.setNoteView(
        NoteViewPrefs.fromJson(settings.noteView).copyWith(board: view).toJson(),
      );
    }
  }

  @override
  void initState() {
    super.initState();
    _repo.addListener(_onRepoChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _settings = context
        .dependOnInheritedWidgetOfExactType<SettingsScope>()
        ?.notifier;
  }

  @override
  void dispose() {
    // NotesRepository is a shared singleton (also used by the sync engine),
    // so the page must NOT dispose it — only detach its own listener.
    _repo.removeListener(_onRepoChanged);
    super.dispose();
  }

  void _onRepoChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _createFromComposer(String title, String content) async {
    if (title.trim().isEmpty && content.trim().isEmpty) return;
    await _repo.create(title: title, content: content, page: _newPage);
  }

  Future<void> _toggleChecklistLine(Note note, int lineIndex) async {
    final content = _toggledContent(note.content, lineIndex);
    if (content != null) await _repo.update(note.id, content: content);
  }

  void _openNote(Note note) => setState(() {
    _openId = note.id;
    _openCount++;
  });

  /// Asks which paper the note goes on, then opens it in the editor.
  Future<void> _newNote() async {
    final page = await showNotePageDialog(context, initial: _newPage);
    if (page == null || !mounted) return;
    _rememberNewPage(page);
    final note = await _repo.create(page: page);
    if (mounted) _openNote(note);
  }

  void _closeEditor(String id) {
    final note = _repo.notes.where((n) => n.id == id).firstOrNull;
    if (note != null &&
        note.title.trim().isEmpty &&
        note.content.trim().isEmpty) {
      _repo.delete(id);
    }
    setState(() => _openId = null);
  }

  @override
  Widget build(BuildContext context) {
    final open = _repo.notes.where((n) => n.id == _openId).firstOrNull;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 160),
      child: open == null
          ? KeyedSubtree(key: const ValueKey('board'), child: _board())
          : NoteEditor(
              key: ValueKey('${open.id}#$_openCount'),
              note: open,
              onSave: (title, rich) =>
                  _repo.update(open.id, title: title, rich: rich),
              onPageSetup: (page) => _repo.update(open.id, page: page),
              onClose: () => _closeEditor(open.id),
              onDelete: () {
                _repo.delete(open.id);
                setState(() => _openId = null);
              },
              ai: NoteAiService.maybeFrom(context),
            ),
    );
  }

  Widget _board() {
    final notes = _repo.notes;
    final view = _boardView;
    final compact = view == NoteBoardView.compact;
    final maxLines = switch (view) {
      NoteBoardView.grid => _NoteCard.maxPreviewLines,
      NoteBoardView.list => _NoteCard.listPreviewLines,
      NoteBoardView.compact => _NoteCard.compactPreviewLines,
    };
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final narrow = width < 600;
        final sidePad = narrow ? 12.0 : 24.0;
        final available = width - sidePad * 2;

        final int columns;
        final double cardWidth;
        final double gap = narrow || compact ? 10 : _gap;
        if (view == NoteBoardView.list) {
          columns = 1;
          cardWidth = available.clamp(0, _listMaxWidth).toDouble();
        } else if (narrow) {
          final minWidth = compact ? 140 : 300;
          columns = compact
              ? ((available + gap) / (minWidth + gap)).floor().clamp(1, 100)
              : (available >= minWidth ? 2 : 1);
          cardWidth = (available - gap * (columns - 1)) / columns;
        } else {
          final tile = compact ? _compactCardWidth : _cardWidth;
          columns = ((available + gap) / (tile + gap)).floor().clamp(1, 100);
          cardWidth = tile;
        }

        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(sidePad, 24, sidePad, 28),
              sliver: SliverToBoxAdapter(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 600),
                    child: _Composer(
                      onCreate: _createFromComposer,
                      onOpenEditor: _newNote,
                    ),
                  ),
                ),
              ),
            ),
            if (notes.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: _EmptyState(),
              )
            else ...[
              SliverPadding(
                padding: EdgeInsets.fromLTRB(sidePad, 0, sidePad, 12),
                sliver: SliverToBoxAdapter(
                  child: Center(
                    child: SizedBox(
                      width: columns * cardWidth + (columns - 1) * gap,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: _BoardViewSwitch(
                          value: view,
                          onChanged: _setBoardView,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(sidePad, 0, sidePad, 32),
                sliver: SliverToBoxAdapter(
                  child: Center(
                    child: _MasonryGrid(
                      columns: columns,
                      cardWidth: cardWidth,
                      gap: gap,
                      maxLines: maxLines,
                      compact: compact,
                      notes: notes,
                      itemBuilder: (note) => _NoteCard(
                        key: ValueKey(note.id),
                        note: note,
                        maxLines: maxLines,
                        compact: compact,
                        onTap: () => _openNote(note),
                        onDelete: () => _repo.delete(note.id),
                        onToggleLine: (i) => _toggleChecklistLine(note, i),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

String? _toggledContent(String content, int lineIndex) {
  final lines = content.split('\n');
  if (lineIndex < 0 || lineIndex >= lines.length) return null;
  final match = _checklistRegex.firstMatch(lines[lineIndex]);
  if (match == null) return null;
  final checked = match.group(1)!.toLowerCase() == 'x';
  lines[lineIndex] = '[${checked ? ' ' : 'x'}] ${match.group(2)!}';
  return lines.join('\n');
}

void _insertChecklistItem(TextEditingController controller) {
  final text = controller.text;
  final selection = controller.selection;
  final insertAt = selection.isValid ? selection.start : text.length;
  final needsNewline = insertAt > 0 && text[insertAt - 1] != '\n';
  final insertion = '${needsNewline ? '\n' : ''}[ ] ';
  controller.value = TextEditingValue(
    text: text.replaceRange(insertAt, insertAt, insertion),
    selection: TextSelection.collapsed(offset: insertAt + insertion.length),
  );
}

/// Places notes into columns left to right, each going under whichever
/// column is currently shortest, so the board fills evenly like masonry.
class _MasonryGrid extends StatelessWidget {
  const _MasonryGrid({
    required this.columns,
    required this.cardWidth,
    required this.gap,
    required this.maxLines,
    required this.compact,
    required this.notes,
    required this.itemBuilder,
  });

  final int columns;
  final double cardWidth;
  final double gap;
  final int maxLines;
  final bool compact;
  final List<Note> notes;
  final Widget Function(Note note) itemBuilder;

  double _estimateHeight(Note note) {
    final charsPerLine = (cardWidth / (compact ? 7.5 : 8.5)).clamp(10, 120);
    double lines = 0;
    if (note.title.trim().isNotEmpty) {
      lines += (note.title.length / charsPerLine).ceil() * 1.3;
    }
    final contentLines = note.content.split('\n');
    var counted = 0.0;
    for (final l in contentLines) {
      counted += (l.length / charsPerLine).ceil().clamp(1, 100);
      if (counted >= maxLines) break;
    }
    lines += counted.clamp(0, maxLines.toDouble());
    return compact ? 52 + lines * 19 : 72 + lines * 22;
  }

  @override
  Widget build(BuildContext context) {
    final buckets = List.generate(columns, (_) => <Note>[]);
    final heights = List.filled(columns, 0.0);
    for (final note in notes) {
      var target = 0;
      for (var c = 1; c < columns; c++) {
        if (heights[c] < heights[target] - 1) target = c;
      }
      buckets[target].add(note);
      heights[target] += _estimateHeight(note) + gap;
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var c = 0; c < columns; c++) ...[
          if (c > 0) SizedBox(width: gap),
          SizedBox(
            width: cardWidth,
            child: Column(
              children: [
                for (var i = 0; i < buckets[c].length; i++) ...[
                  if (i > 0) SizedBox(height: gap),
                  itemBuilder(buckets[c][i]),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// The collapsed "Take a note…" bar that expands into an inline title +
/// body editor. Closing it (button, Esc, or clicking elsewhere) saves the
/// note if anything was typed.
class _Composer extends StatefulWidget {
  const _Composer({required this.onCreate, required this.onOpenEditor});

  final Future<void> Function(String title, String content) onCreate;
  final VoidCallback onOpenEditor;

  @override
  State<_Composer> createState() => _ComposerState();
}

class _ComposerState extends State<_Composer> {
  final _title = TextEditingController();
  final _content = TextEditingController();
  final _contentFocus = FocusNode();
  bool _expanded = false;

  @override
  void dispose() {
    _title.dispose();
    _content.dispose();
    _contentFocus.dispose();
    super.dispose();
  }

  void _expand({bool checklist = false}) {
    setState(() => _expanded = true);
    if (checklist && _content.text.isEmpty) {
      _insertChecklistItem(_content);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _contentFocus.requestFocus();
    });
  }

  void _close() {
    if (!_expanded) return;
    final title = _title.text;
    final content = _content.text.trimRight();
    _title.clear();
    _content.clear();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _expanded = false);
    widget.onCreate(title, content == '[ ]' ? '' : content);
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);

    final decoration = BoxDecoration(
      color: luma.surface,
      borderRadius: BorderRadius.circular(_cardRadius),
      border: Border.all(color: luma.border),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.14),
          blurRadius: 6,
          offset: const Offset(0, 2),
        ),
      ],
    );

    if (!_expanded) {
      return MouseRegion(
        cursor: SystemMouseCursors.text,
        child: GestureDetector(
          onTap: _expand,
          child: Container(
            height: 48,
            padding: const EdgeInsets.only(left: 16, right: 8),
            decoration: decoration,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    t.notesTakeANote,
                    style: TextStyle(
                      color: luma.textMuted,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                _IconBtn(
                  icon: Icons.check_box_outlined,
                  tooltip: t.notesNewListTooltip,
                  onTap: () => _expand(checklist: true),
                ),
                _IconBtn(
                  icon: Icons.description_outlined,
                  tooltip: t.notesNewNoteTooltip,
                  onTap: widget.onOpenEditor,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return TapRegion(
      onTapOutside: (_) => _close(),
      child: CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): _close},
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
          decoration: decoration,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _title,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
                decoration: _bareDecoration(t.commonTitle, luma),
                textInputAction: TextInputAction.next,
                onSubmitted: (_) => _contentFocus.requestFocus(),
              ),
              TextField(
                controller: _content,
                focusNode: _contentFocus,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 14.5,
                  height: 1.45,
                ),
                decoration: _bareDecoration(t.notesTakeANote, luma),
                minLines: 1,
                maxLines: 14,
                keyboardType: TextInputType.multiline,
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  _IconBtn(
                    icon: Icons.check_box_outlined,
                    tooltip: t.notesAddChecklistTooltip,
                    onTap: () => _insertChecklistItem(_content),
                  ),
                  const Spacer(),
                  _TextBtn(label: t.commonClose, onTap: _close),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

InputDecoration _bareDecoration(String hint, LumaPalette luma) =>
    InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: luma.textMuted, fontWeight: FontWeight.w500),
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      filled: false,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(vertical: 10),
    );

class _NoteCard extends StatefulWidget {
  const _NoteCard({
    super.key,
    required this.note,
    required this.onTap,
    required this.onDelete,
    required this.onToggleLine,
    this.maxLines = maxPreviewLines,
    this.compact = false,
  });

  static const int maxPreviewLines = 14;
  static const int listPreviewLines = 6;
  static const int compactPreviewLines = 4;

  final Note note;
  final int maxLines;
  final bool compact;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final ValueChanged<int> onToggleLine;

  @override
  State<_NoteCard> createState() => _NoteCardState();
}

class _NoteCardState extends State<_NoteCard> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final note = widget.note;
    final hasTitle = note.title.trim().isNotEmpty;
    final content = note.content.trimRight();
    final lines = NoteDocument.linesOf(rich: note.rich, content: note.content);
    while (lines.length > 1 &&
        !lines.last.isEmbed &&
        lines.last.text.trim().isEmpty) {
      lines.removeLast();
    }

    // A short note with no title reads as a big sticky line, like the
    // one-liners on a real board.
    final compact = widget.compact;
    final bigText =
        !hasTitle &&
        content.length <= (compact ? 24 : 40) &&
        lines.length == 1 &&
        !lines.single.isEmbed &&
        lines.single.attributes.isEmpty &&
        !_checklistRegex.hasMatch(content);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          decoration: BoxDecoration(
            color: luma.surface,
            borderRadius: BorderRadius.circular(_cardRadius),
            border: Border.all(
              color: _hovering ? luma.textMuted.withValues(alpha: 0.5) : luma.border,
            ),
            boxShadow: _hovering
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.18),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : const [],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: compact
                    ? const EdgeInsets.fromLTRB(12, 10, 12, 0)
                    : const EdgeInsets.fromLTRB(16, 14, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (hasTitle) ...[
                      Text(
                        note.title,
                        maxLines: compact ? 2 : null,
                        overflow: compact ? TextOverflow.ellipsis : null,
                        style: TextStyle(
                          color: luma.textPrimary,
                          fontSize: compact ? 14 : 16,
                          fontWeight: FontWeight.w600,
                          height: 1.35,
                        ),
                      ),
                      if (content.isNotEmpty)
                        SizedBox(height: compact ? 4 : 8),
                    ],
                    if (content.isNotEmpty)
                      _NotePreview(
                        lines: lines,
                        big: bigText,
                        small: compact,
                        maxLines: widget.maxLines,
                        onToggleLine: widget.onToggleLine,
                      ),
                    if (!hasTitle && content.isEmpty)
                      Text(
                        t.commonUntitled,
                        style: TextStyle(
                          color: luma.textMuted,
                          fontSize: compact ? 13 : 14.5,
                        ),
                      ),
                  ],
                ),
              ),
              SizedBox(
                height: compact ? 34 : 40,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 140),
                  opacity: _hovering ? 1 : 0,
                  child: IgnorePointer(
                    ignoring: !_hovering,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Row(
                        children: [
                          const Spacer(),
                          _IconBtn(
                            icon: Icons.delete_outline_rounded,
                            tooltip: t.commonDelete,
                            onTap: widget.onDelete,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A card's read-only view of a note: headings, lists, quotes, code and
/// inline formatting as the editor shows them, with live checkboxes.
class _NotePreview extends StatelessWidget {
  const _NotePreview({
    required this.lines,
    required this.onToggleLine,
    this.maxLines,
    this.big = false,
    this.small = false,
  });

  final List<NoteLine> lines;
  final ValueChanged<int> onToggleLine;
  final int? maxLines;
  final bool big;
  final bool small;

  static const _headingSizes = {1: 19.0, 2: 17.0, 3: 15.5};

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final truncated = maxLines != null && lines.length > maxLines!;
    final shown = truncated ? lines.sublist(0, maxLines) : lines;
    final numbers = _orderedNumbers(shown);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < shown.length; i++)
          _line(context, luma, shown[i], i, numbers[i]),
        if (truncated)
          Text('…', style: TextStyle(color: luma.textMuted, fontSize: 14.5)),
      ],
    );
  }

  static List<int?> _orderedNumbers(List<NoteLine> lines) {
    final counters = <int, int>{};
    return [
      for (final line in lines)
        if (line.list == 'ordered')
          () {
            counters.removeWhere((k, _) => k > line.indent);
            return counters[line.indent] = (counters[line.indent] ?? 0) + 1;
          }()
        else
          () {
            counters.clear();
            return null;
          }(),
    ];
  }

  Widget _line(
    BuildContext context,
    LumaPalette luma,
    NoteLine line,
    int index,
    int? number,
  ) {
    final embed = line.embed;
    if (embed != null) return NoteEmbedPreview(embed: embed, align: line.align);
    final checked = line.isChecked;
    final base = TextStyle(
      color: checked ? luma.textMuted : luma.textPrimary,
      fontSize:
          (big ? 22 : (_headingSizes[line.header] ?? 14.5)) *
          (small ? 0.85 : 1),
      fontWeight: line.header > 0 ? FontWeight.w700 : FontWeight.w400,
      fontStyle: line.isQuote ? FontStyle.italic : null,
      fontFamily: line.isCode ? 'Consolas' : null,
      fontFamilyFallback: line.isCode ? const ['Menlo', 'monospace'] : null,
      height: big ? 1.3 : 1.45,
      decoration: checked ? TextDecoration.lineThrough : null,
    );
    Widget text = Text.rich(
      TextSpan(
        style: base,
        children: [
          for (final span in line.spans)
            TextSpan(text: span.text, style: _spanStyle(luma, span.attributes)),
        ],
      ),
      textAlign: switch (line.align) {
        'center' => TextAlign.center,
        'right' => TextAlign.right,
        'justify' => TextAlign.justify,
        _ => TextAlign.start,
      },
    );

    final leading = switch (line.list) {
      'checked' || 'unchecked' => MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onToggleLine(index),
          child: Padding(
            padding: const EdgeInsets.only(top: 2, right: 8),
            child: Icon(
              checked
                  ? Icons.check_box_rounded
                  : Icons.check_box_outline_blank_rounded,
              size: 18,
              color: checked ? luma.textMuted : luma.textSecondary,
            ),
          ),
        ),
      ),
      'bullet' => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Text('•', style: base.copyWith(color: luma.textSecondary)),
      ),
      'ordered' => Padding(
        padding: const EdgeInsets.only(right: 6),
        child: Text(
          '$number.',
          style: base.copyWith(color: luma.textSecondary),
        ),
      ),
      _ => null,
    };
    if (leading != null) {
      text = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [leading, Expanded(child: text)],
      );
    }
    if (line.isQuote) {
      text = Container(
        padding: const EdgeInsets.only(left: 8),
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: luma.accent, width: 2)),
        ),
        child: text,
      );
    }
    final indent = line.indent * 14.0;
    return Padding(
      padding: EdgeInsets.only(
        left: indent,
        top: line.header > 0 ? 2 : (line.list != null ? 1 : 0),
        bottom: line.list != null ? 1 : 0,
      ),
      child: text,
    );
  }

  static TextStyle? _spanStyle(LumaPalette luma, Map<String, Object?> a) {
    if (a.isEmpty) return null;
    final decorations = [
      if (a['underline'] == true) TextDecoration.underline,
      if (a['strike'] == true) TextDecoration.lineThrough,
      if (a['link'] != null) TextDecoration.underline,
    ];
    return TextStyle(
      fontWeight: a['bold'] == true ? FontWeight.w700 : null,
      fontStyle: a['italic'] == true ? FontStyle.italic : null,
      decoration: decorations.isEmpty
          ? null
          : TextDecoration.combine(decorations),
      color: a['link'] != null ? luma.accent : noteColor(a['color']),
      backgroundColor: noteColor(a['background']),
      fontFamily: a['code'] == true ? 'Consolas' : null,
      fontFamilyFallback: a['code'] == true
          ? const ['Menlo', 'monospace']
          : null,
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 80),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.lightbulb_outline_rounded,
              size: 96,
              color: luma.textMuted.withValues(alpha: 0.35),
            ),
            const SizedBox(height: 18),
            Text(
              t.notesEmptyHint,
              style: TextStyle(
                color: luma.textSecondary,
                fontSize: 20,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Grid / list / compact toggle above the board's cards.
class _BoardViewSwitch extends StatelessWidget {
  const _BoardViewSwitch({required this.value, required this.onChanged});

  final NoteBoardView value;
  final ValueChanged<NoteBoardView> onChanged;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final options = [
      (NoteBoardView.grid, Icons.grid_view_rounded, t.notesViewGrid),
      (NoteBoardView.list, Icons.view_agenda_outlined, t.notesViewList),
      (NoteBoardView.compact, Icons.apps_rounded, t.notesViewCompact),
    ];
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: luma.surface,
        borderRadius: BorderRadius.circular(_cardRadius),
        border: Border.all(color: luma.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (view, icon, label) in options)
            Tooltip(
              message: label,
              child: Semantics(
                button: true,
                selected: view == value,
                label: label,
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    key: ValueKey('notes-view-${view.name}'),
                    onTap: () => onChanged(view),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 120),
                      width: 32,
                      height: 28,
                      decoration: BoxDecoration(
                        color: view == value
                            ? luma.accent.withValues(alpha: 0.16)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(_cardRadius - 2),
                      ),
                      child: Icon(
                        icon,
                        size: 17,
                        color: view == value ? luma.accent : luma.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _IconBtn extends StatefulWidget {
  const _IconBtn({
    required this.icon,
    required this.onTap,
    this.tooltip = '',
  });

  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;

  @override
  State<_IconBtn> createState() => _IconBtnState();
}

class _IconBtnState extends State<_IconBtn> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovering = true),
        onExit: (_) => setState(() => _hovering = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: _hovering ? luma.surfaceHover : Colors.transparent,
              shape: BoxShape.circle,
            ),
            child: Icon(widget.icon, size: 19, color: luma.textSecondary),
          ),
        ),
      ),
    );
  }
}

class _TextBtn extends StatefulWidget {
  const _TextBtn({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  State<_TextBtn> createState() => _TextBtnState();
}

class _TextBtnState extends State<_TextBtn> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          decoration: BoxDecoration(
            color: _hovering ? luma.surfaceHover : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              color: luma.textPrimary,
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}
