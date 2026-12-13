import 'dart:ui' show PointMode;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/app_localizations.dart';
import '../../settings/settings_controller.dart';
import '../../settings/settings_scope.dart';
import '../../theme/luma_theme.dart';
import 'note_ai.dart';
import 'note_colors.dart';
import 'note_document.dart';
import 'note_editor.dart';
import 'note_embeds.dart';
import 'note_page_dialog.dart';
import 'note_page_setup.dart';
import 'note_view.dart';
import 'notebook/notebook_ai.dart';
import 'notebook/notebook_models.dart';
import 'notebook/notebook_page.dart';
import 'notebook/notebook_shelf.dart';
import 'notebook/notebook_widgets.dart';
import 'notebook/notebooks_repository.dart';
import 'notes_repository.dart';

final _checklistRegex = RegExp(r'^\[( |x|X)\] (.*)$');

const double _cardWidth = 240;
const double _compactCardWidth = 180;
const double _listMaxWidth = 760;
const double _gap = 16;
const int _maxGridColumns = 6;
const double _boardMaxWidth =
    _maxGridColumns * _cardWidth + (_maxGridColumns - 1) * _gap;

/// Notes laid out like a sticky-note board: a "take a note" composer on top
/// and a masonry grid of cards below. Opening a card swaps the board for a
/// full document editor ([NoteEditor]) in the same place. Notebooks, which
/// answer questions from sources ([NotebookPage]), sit on a shelf above the
/// cards and open the same way.
class NotesPage extends StatefulWidget {
  const NotesPage({super.key});

  @override
  State<NotesPage> createState() => _NotesPageState();
}

class _NotesPageState extends State<NotesPage> {
  late final NotesRepository _repo = NotesRepository();
  final NotebooksRepository _notebooks = NotebooksRepository.instance;
  String? _openId;
  String? _openNotebookId;
  bool _newNotebookOpen = false;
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
        NoteViewPrefs.fromJson(
          settings.noteView,
        ).copyWith(newPage: page).toJson(),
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
        NoteViewPrefs.fromJson(
          settings.noteView,
        ).copyWith(board: view).toJson(),
      );
    }
  }

  @override
  void initState() {
    super.initState();
    _repo.addListener(_onRepoChanged);
    _notebooks.addListener(_onRepoChanged);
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
    _notebooks.removeListener(_onRepoChanged);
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

  void _openNotebook(Notebook notebook, {bool created = false}) =>
      setState(() {
        _openNotebookId = notebook.id;
        _newNotebookOpen = created;
      });

  void _newNotebook() => _openNotebook(_notebooks.create(), created: true);

  void _closeNotebook(String id) {
    setState(() => _openNotebookId = null);
    // The page saves a title typed last while it goes away.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_notebooks.byId(id)?.isBlank == true) _notebooks.delete(id);
    });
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
    final notebook = _notebooks.byId(_openNotebookId);
    final ai = NoteAiService.maybeFrom(context);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 160),
      child: notebook != null
          ? NotebookPage(
              key: ValueKey('notebook-${notebook.id}'),
              notebookId: notebook.id,
              repository: _notebooks,
              ai: ai == null ? null : NotebookAi(ai),
              addSources: _newNotebookOpen,
              onClose: () => _closeNotebook(notebook.id),
            )
          : open == null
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
              ai: ai,
            ),
    );
  }

  Widget _board() {
    final notes = _repo.notes;
    final notebooks = _notebooks.notebooks;
    // A notebook is of little use without AI.
    final offerNotebooks = !(_settings?.noAi ?? false);
    final view = _boardView;
    final compact = view == NoteBoardView.compact;
    final maxLines = switch (view) {
      NoteBoardView.grid => _NoteCard.maxPreviewLines,
      NoteBoardView.list => _NoteCard.listPreviewLines,
      NoteBoardView.compact => _NoteCard.compactPreviewLines,
    };
    return LayoutBuilder(
      builder: (context, constraints) {
        final luma = context.luma;
        final t = L.of(context);
        final width = constraints.maxWidth;
        final narrow = width < 600;
        final sidePad = narrow ? 16.0 : 24.0;
        final available = (width - sidePad * 2)
            .clamp(0, _boardMaxWidth)
            .toDouble();
        final gridColumns = ((available + _gap) / (_cardWidth + _gap))
            .floor()
            .clamp(1, _maxGridColumns);
        final boardWidth = narrow
            ? available
            : gridColumns * _cardWidth + (gridColumns - 1) * _gap;

        final int columns;
        final double cardWidth;
        final double gap = narrow ? 12 : _gap;
        if (view == NoteBoardView.list) {
          columns = 1;
          cardWidth = boardWidth.clamp(0, _listMaxWidth).toDouble();
        } else if (narrow) {
          final minWidth = compact ? 136 : 166;
          columns = ((boardWidth + gap) / (minWidth + gap)).floor().clamp(1, 3);
          cardWidth = (boardWidth - gap * (columns - 1)) / columns;
        } else {
          cardWidth = compact ? _compactCardWidth : _cardWidth;
          columns = ((boardWidth + gap) / (cardWidth + gap)).floor();
        }

        final composer = _Composer(onCreate: _createFromComposer);
        final viewSwitch = _BoardViewSwitch(
          value: view,
          onChanged: _setBoardView,
        );
        final newNoteIcon = const Icon(Icons.note_add_outlined, size: 19);
        const newNotebookIcon = Icon(Icons.auto_stories_outlined, size: 19);

        final dotted = CustomPaint(
          painter: _BoardBackdropPainter(
            dot: luma.textMuted.withValues(alpha: 0.13),
            glow: luma.accent.withValues(alpha: 0.09),
          ),
          child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                sidePad,
                narrow ? 20 : 32,
                sidePad,
                20,
              ),
              sliver: SliverToBoxAdapter(
                child: Center(
                  child: SizedBox(
                    width: boardWidth,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Semantics(
                                    header: true,
                                    child: Text(
                                      t.navNotes,
                                      style: Theme.of(context)
                                          .textTheme
                                          .headlineSmall
                                          ?.copyWith(
                                            color: luma.textPrimary,
                                            fontSize: narrow ? 24 : 30,
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ),
                                  if (notes.isNotEmpty ||
                                      notebooks.isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    _BoardSummary(
                                      notes: notes,
                                      notebooks: narrow ? 0 : notebooks.length,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            if (offerNotebooks) ...[
                              if (width < 640)
                                IconButton.filledTonal(
                                  tooltip: t.notebookNew,
                                  onPressed: _newNotebook,
                                  icon: newNotebookIcon,
                                )
                              else
                                Tooltip(
                                  message: t.notebookNewTooltip,
                                  child: OutlinedButton.icon(
                                    onPressed: _newNotebook,
                                    icon: newNotebookIcon,
                                    label: Text(t.notebookNew),
                                  ),
                                ),
                              SizedBox(width: narrow ? 8 : 10),
                            ],
                            Tooltip(
                              message: t.notesNewNoteTooltip,
                              child: width < 360
                                  ? IconButton.filled(
                                      onPressed: _newNote,
                                      icon: newNoteIcon,
                                    )
                                  : ConstrainedBox(
                                      constraints: BoxConstraints(
                                        maxWidth: boardWidth * 0.6,
                                      ),
                                      child: FilledButton.icon(
                                        onPressed: _newNote,
                                        icon: newNoteIcon,
                                        label: Text(
                                          t.notesNewNoteTooltip,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        if (narrow) ...[
                          composer,
                          if (notes.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: viewSwitch,
                            ),
                          ],
                        ] else
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 560,
                                    ),
                                    child: composer,
                                  ),
                                ),
                              ),
                              if (notes.isNotEmpty) ...[
                                const SizedBox(width: 16),
                                Padding(
                                  padding: const EdgeInsets.only(top: 5),
                                  child: viewSwitch,
                                ),
                              ],
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (notebooks.isNotEmpty)
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  sidePad,
                  0,
                  sidePad,
                  notes.isEmpty ? 22 : 10,
                ),
                sliver: SliverToBoxAdapter(
                  child: Center(
                    child: SizedBox(
                      width: boardWidth,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          NotebookShelf(
                            notebooks: notebooks,
                            columns: narrow ? 2 : gridColumns,
                            cardWidth: narrow
                                ? (boardWidth - gap) / 2
                                : _cardWidth,
                            gap: gap,
                            onOpen: _openNotebook,
                            onCover: (n) => showNotebookCoverDialog(
                              context,
                              notebook: n,
                              onChanged: (icon, color) => _notebooks.edit(
                                n.id,
                                (n) => n.copyWith(icon: icon, color: color),
                              ),
                            ),
                            onDelete: (n) => deleteNotebookFromShelf(
                              context,
                              n,
                              () => _notebooks.delete(n.id),
                            ),
                          ),
                          if (notes.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 22),
                              child: BoardHeading(t.navNotes),
                            ),
                        ],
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
            else
              SliverPadding(
                padding: EdgeInsets.fromLTRB(sidePad, 0, sidePad, 32),
                sliver: SliverToBoxAdapter(
                  child: Center(
                    child: SizedBox(
                      width: boardWidth,
                      child: Align(
                        alignment: view == NoteBoardView.list
                            ? Alignment.topCenter
                            : AlignmentDirectional.topStart,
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
                            onColor: (c) => _repo.setColor(note.id, c),
                            onToggleLine: (i) => _toggleChecklistLine(note, i),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
          ),
        );
        return dotted;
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
    final charsPerLine = ((cardWidth - 28) / 7.5).clamp(10, 120);
    final lines = note.content.trimRight().split('\n');
    var height = compact ? 44.0 : 56.0;
    for (final line in lines.take(maxLines)) {
      final wrapped = (line.length / charsPerLine).ceil().clamp(1, 2);
      height += line.isEmpty ? 6 : wrapped * (compact ? 17 : 20);
    }
    if (lines.length > maxLines) height += 16;
    if (!compact) {
      height += 22;
    } else if (lines.any(_checklistRegex.hasMatch)) {
      height += 18;
    }
    return height;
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
  const _Composer({required this.onCreate});

  final Future<void> Function(String title, String content) onCreate;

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
    final decor = context.lumaDecor;
    final t = L.of(context);
    final shape = decor.cardShape(
      side: BorderSide(
        color: Color.lerp(luma.border, luma.accent, _expanded ? 0.55 : 0.22)!,
        width: decor.borderWidth,
      ),
    );

    if (!_expanded) {
      return Material(
        color: luma.surface,
        surfaceTintColor: Colors.transparent,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: Row(
          children: [
            Expanded(
              child: InkWell(
                mouseCursor: SystemMouseCursors.text,
                onTap: _expand,
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(16, 15, 8, 15),
                  child: Row(
                    children: [
                      Icon(Icons.edit_outlined, size: 19, color: luma.accent),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Text(
                          t.notesTakeANote,
                          style: TextStyle(
                            color: luma.textSecondary,
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Container(width: 1, height: 22, color: luma.border),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: IconButton(
                icon: const Icon(Icons.check_box_outlined),
                iconSize: 19,
                color: luma.textSecondary,
                tooltip: t.notesNewListTooltip,
                onPressed: () => _expand(checklist: true),
              ),
            ),
          ],
        ),
      );
    }

    return TapRegion(
      onTapOutside: (_) => _close(),
      child: CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): _close},
        child: Material(
          color: luma.surface,
          surfaceTintColor: Colors.transparent,
          shape: shape,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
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
                  minLines: 2,
                  maxLines: 14,
                  keyboardType: TextInputType.multiline,
                ),
                Divider(height: 12, color: luma.border),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.check_box_outlined),
                      iconSize: 19,
                      color: luma.textSecondary,
                      tooltip: t.notesAddChecklistTooltip,
                      onPressed: () => _insertChecklistItem(_content),
                    ),
                    FilledButton.tonal(
                      onPressed: _close,
                      child: Text(t.commonClose),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

InputDecoration _bareDecoration(String hint, LumaPalette luma) =>
    InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(
        color: luma.textSecondary,
        fontWeight: FontWeight.w500,
      ),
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
    required this.onColor,
    required this.onToggleLine,
    this.maxLines = maxPreviewLines,
    this.compact = false,
  });

  static const int maxPreviewLines = 8;
  static const int listPreviewLines = 6;
  static const int compactPreviewLines = 4;

  final Note note;
  final int maxLines;
  final bool compact;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final ValueChanged<String?> onColor;
  final ValueChanged<int> onToggleLine;

  @override
  State<_NoteCard> createState() => _NoteCardState();
}

class _NoteCardState extends State<_NoteCard> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final decor = context.lumaDecor;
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
    final hasChecklist = lines.any((line) => line.isChecklist);
    final bigText =
        !hasTitle &&
        content.length <= (compact ? 24 : 40) &&
        lines.length == 1 &&
        !lines.single.isEmbed &&
        lines.single.attributes.isEmpty &&
        !_checklistRegex.hasMatch(content);

    final hue = noteHue(note.color);
    final tone = hue == null ? luma.accent : noteInk(luma, hue);
    final tasks = lines.where((line) => line.isChecklist).length;
    final tasksDone = lines.where((line) => line.isChecked).length;
    final showFooter = !compact || tasks > 0;

    final shape = decor.cardShape();
    final fill = hue != null
        ? noteTint(luma, hue, hover: _hovering)
        : _hovering
        ? Color.lerp(luma.surface, luma.surfaceHover, 0.6)!
        : luma.surface;
    final edge = hue != null
        ? Color.lerp(luma.border, hue, _hovering ? 0.7 : 0.4)!
        : _hovering
        ? Color.lerp(luma.border, luma.accent, 0.38)!
        : luma.border;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOutCubic,
      transform: Matrix4.translationValues(0, _hovering ? -3 : 0, 0),
      decoration: ShapeDecoration(
        color: fill,
        shape: decor.cardShape(
          side: BorderSide(color: edge, width: decor.borderWidth),
        ),
        shadows: [
          BoxShadow(
            color: (hue ?? Colors.black).withValues(
              alpha: _hovering ? 0.22 : 0.0,
            ),
            blurRadius: 22,
            spreadRadius: -6,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          customBorder: shape,
          hoverColor: Colors.transparent,
          onHover: (value) => setState(() => _hovering = value),
          onTap: widget.onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (hue != null) Container(height: 3, color: hue),
              Padding(
                padding: compact
                    ? const EdgeInsetsDirectional.fromSTEB(10, 5, 4, 0)
                    : const EdgeInsetsDirectional.fromSTEB(14, 7, 6, 0),
                child: Row(
                  children: [
                    Container(
                      width: compact ? 25 : 28,
                      height: compact ? 25 : 28,
                      decoration: ShapeDecoration(
                        color: hue != null || hasChecklist
                            ? tone.withValues(alpha: 0.2)
                            : luma.background,
                        shape: decor.buttonShape(),
                      ),
                      child: Icon(
                        hasChecklist
                            ? Icons.checklist_rounded
                            : Icons.notes_rounded,
                        size: compact ? 15 : 17,
                        color: hue != null || hasChecklist
                            ? tone
                            : luma.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: hasTitle || content.isEmpty
                          ? Text(
                              hasTitle ? note.title : t.commonUntitled,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: hasTitle
                                    ? luma.textPrimary
                                    : luma.textSecondary,
                                fontSize: compact ? 13.5 : 15,
                                fontWeight: FontWeight.w600,
                                height: 1.25,
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                    PopupMenuButton<VoidCallback>(
                      icon: const Icon(Icons.more_horiz_rounded),
                      iconColor: luma.textSecondary,
                      iconSize: 18,
                      style: IconButton.styleFrom(
                        minimumSize: const Size.square(36),
                        padding: EdgeInsets.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onSelected: (action) => action(),
                      itemBuilder: (context) => [
                        _ColorMenuEntry(
                          selected: hue == null ? null : note.color,
                          onPick: widget.onColor,
                        ),
                        const PopupMenuDivider(),
                        PopupMenuItem(
                          value: widget.onDelete,
                          child: Row(
                            children: [
                              Icon(
                                Icons.delete_outline_rounded,
                                color: luma.danger,
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                t.commonDelete,
                                style: TextStyle(color: luma.danger),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (content.isNotEmpty)
                Padding(
                  padding: compact
                      ? EdgeInsets.fromLTRB(10, 3, 10, showFooter ? 6 : 10)
                      : const EdgeInsets.fromLTRB(14, 5, 14, 10),
                  child: _NotePreview(
                    lines: lines,
                    big: bigText,
                    small: compact,
                    tone: tone,
                    maxLines: widget.maxLines,
                    onToggleLine: widget.onToggleLine,
                  ),
                )
              else
                SizedBox(height: compact ? 4 : 6),
              if (showFooter)
                _CardFooter(
                  updatedAt: compact ? null : note.updatedAt,
                  tasks: tasks,
                  tasksDone: tasksDone,
                  tone: tone,
                  compact: compact,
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
    required this.tone,
    this.maxLines,
    this.big = false,
    this.small = false,
  });

  final List<NoteLine> lines;
  final ValueChanged<int> onToggleLine;

  /// Colour for ticked boxes and quote bars: the card's colour, or the
  /// theme accent on an uncoloured card.
  final Color tone;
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
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              '…',
              style: TextStyle(color: luma.textSecondary, fontSize: 14),
            ),
          ),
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
    if (line.text.isEmpty && line.list == null) {
      return SizedBox(height: small ? 5 : 8);
    }
    final checked = line.isChecked;
    final base = TextStyle(
      color: checked ? luma.textSecondary : luma.textPrimary,
      fontSize:
          (big ? 22 : (_headingSizes[line.header] ?? 14.5)) *
          (small ? 0.85 : 1),
      fontWeight: line.header > 0 ? FontWeight.w700 : FontWeight.w400,
      fontStyle: line.isQuote ? FontStyle.italic : null,
      fontFamily: line.isCode ? 'Consolas' : null,
      fontFamilyFallback: line.isCode ? const ['Menlo', 'monospace'] : null,
      height: big ? 1.25 : 1.4,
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
      maxLines: big ? 3 : 2,
      overflow: TextOverflow.ellipsis,
      textAlign: switch (line.align) {
        'center' => TextAlign.center,
        'right' => TextAlign.right,
        'justify' => TextAlign.justify,
        _ => TextAlign.start,
      },
    );

    final leading = switch (line.list) {
      'checked' || 'unchecked' => Semantics(
        checked: checked,
        label: line.text,
        child: InkWell(
          onTap: () => onToggleLine(index),
          borderRadius: BorderRadius.circular(4),
          child: SizedBox(
            width: small ? 21 : 24,
            height: small ? 20 : 22,
            child: Icon(
              checked
                  ? Icons.check_box_rounded
                  : Icons.check_box_outline_blank_rounded,
              size: small ? 15 : 17,
              color: checked ? tone : luma.textSecondary,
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
        children: [
          leading,
          Expanded(child: text),
        ],
      );
    }
    if (line.isQuote) {
      text = Container(
        padding: const EdgeInsets.only(left: 8),
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: tone, width: 2)),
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

/// "12 notes · 3 of 9 tasks done" under the board's title.
class _BoardSummary extends StatelessWidget {
  const _BoardSummary({required this.notes, required this.notebooks});

  final List<Note> notes;
  final int notebooks;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    var tasks = 0;
    var done = 0;
    for (final note in notes) {
      for (final line in note.content.split('\n')) {
        final match = _checklistRegex.firstMatch(line);
        if (match == null) continue;
        tasks++;
        if (match.group(1)!.toLowerCase() == 'x') done++;
      }
    }
    final style = TextStyle(color: luma.textSecondary, fontSize: 13.5);
    return Wrap(
      spacing: 14,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _SummaryChip(
          icon: Icons.sticky_note_2_outlined,
          label: t.notesSummaryCount(notes.length),
          style: style,
          color: luma.accent,
        ),
        if (notebooks > 0)
          _SummaryChip(
            icon: Icons.auto_stories_outlined,
            label: t.notebookCount(notebooks),
            style: style,
            color: luma.accent,
          ),
        if (tasks > 0)
          _SummaryChip(
            icon: Icons.task_alt_rounded,
            label: t.notesSummaryTasks(done, tasks),
            style: style,
            color: luma.success,
          ),
      ],
    );
  }
}

class _SummaryChip extends StatelessWidget {
  const _SummaryChip({
    required this.icon,
    required this.label,
    required this.style,
    required this.color,
  });

  final IconData icon;
  final String label;
  final TextStyle style;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 15, color: color),
      const SizedBox(width: 6),
      Flexible(child: Text(label, style: style)),
    ],
  );
}

/// The bottom strip of a card: when it was last edited, and how far along
/// its checklist is.
class _CardFooter extends StatelessWidget {
  const _CardFooter({
    required this.updatedAt,
    required this.tasks,
    required this.tasksDone,
    required this.tone,
    required this.compact,
  });

  final DateTime? updatedAt;
  final int tasks;
  final int tasksDone;
  final Color tone;
  final bool compact;

  static String ago(BuildContext context, DateTime time) {
    final t = L.of(context);
    final diff = DateTime.now().difference(time);
    if (diff.inMinutes < 1) return t.commonJustNow;
    if (diff.inHours < 1) return t.commonMinutesAgo(diff.inMinutes);
    if (diff.inDays < 1) return t.commonHoursAgo(diff.inHours);
    if (diff.inDays < 7) return t.commonDaysAgo(diff.inDays);
    return MaterialLocalizations.of(context).formatShortMonthDay(time);
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final muted = TextStyle(
      color: luma.textMuted,
      fontSize: compact ? 10.5 : 11.5,
      fontWeight: FontWeight.w500,
    );
    final time = updatedAt;
    final allDone = tasks > 0 && tasksDone == tasks;
    return Padding(
      padding: compact
          ? const EdgeInsets.fromLTRB(10, 0, 10, 8)
          : const EdgeInsets.fromLTRB(14, 0, 14, 10),
      child: Row(
        children: [
          if (time != null) ...[
            Icon(Icons.schedule_rounded, size: 12, color: luma.textMuted),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                ago(context, time),
                style: muted,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ] else
            const Spacer(),
          if (tasks > 0) ...[
            SizedBox(
              width: compact ? 30 : 38,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: tasksDone / tasks,
                  minHeight: 4,
                  color: allDone ? luma.success : tone,
                  backgroundColor: tone.withValues(alpha: 0.16),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '$tasksDone/$tasks',
              style: muted.copyWith(
                color: allDone ? luma.success : luma.textSecondary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A row of colour swatches at the top of a card's menu.
class _ColorMenuEntry extends PopupMenuEntry<VoidCallback> {
  const _ColorMenuEntry({required this.selected, required this.onPick});

  final String? selected;
  final ValueChanged<String?> onPick;

  @override
  double get height => 48;

  @override
  bool represents(VoidCallback? value) => false;

  @override
  State<_ColorMenuEntry> createState() => _ColorMenuEntryState();
}

class _ColorMenuEntryState extends State<_ColorMenuEntry> {
  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    Widget swatch(String? key) {
      final hue = noteHue(key);
      final active = widget.selected == key;
      return Tooltip(
        message: noteColorName(t, key ?? 'none'),
        child: Semantics(
          button: true,
          selected: active,
          label: noteColorName(t, key ?? 'none'),
          child: InkResponse(
            key: ValueKey('note-color-${key ?? 'none'}'),
            radius: 16,
            onTap: () => Navigator.of(context).pop<VoidCallback>(
              () => widget.onPick(key),
            ),
            child: Container(
              width: 22,
              height: 22,
              margin: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: hue ?? luma.surface,
                shape: BoxShape.circle,
                border: Border.all(
                  color: active ? luma.textPrimary : luma.border,
                  width: active ? 2 : 1,
                ),
              ),
              child: hue == null
                  ? Icon(
                      Icons.format_color_reset_outlined,
                      size: 13,
                      color: luma.textSecondary,
                    )
                  : active
                  ? const Icon(Icons.check_rounded, size: 14, color: Colors.black87)
                  : null,
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: (kNoteColors.length + 1) * 28),
        child: Wrap(
          children: [swatch(null), for (final key in kNoteColors.keys) swatch(key)],
        ),
      ),
    );
  }
}

/// Faint dot-grid paper behind the board, with a soft accent glow under
/// the header so the page has some depth.
class _BoardBackdropPainter extends CustomPainter {
  _BoardBackdropPainter({required this.dot, required this.glow});

  final Color dot;
  final Color glow;

  static const double _spacing = 22;

  @override
  void paint(Canvas canvas, Size size) {
    final glowRect = Rect.fromCenter(
      center: Offset(size.width / 2, 0),
      width: size.width * 1.2,
      height: 520,
    );
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = RadialGradient(
          colors: [glow, glow.withValues(alpha: 0)],
        ).createShader(glowRect),
    );
    final points = <Offset>[
      for (var y = _spacing / 2; y < size.height; y += _spacing)
        for (var x = _spacing / 2; x < size.width; x += _spacing) Offset(x, y),
    ];
    canvas.drawPoints(
      PointMode.points,
      points,
      Paint()
        ..color = dot
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_BoardBackdropPainter old) =>
      old.dot != dot || old.glow != glow;
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 80),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: ShapeDecoration(
                color: luma.accentSubtle,
                shape: context.lumaDecor.cardShape(),
              ),
              child: Icon(
                Icons.note_alt_outlined,
                size: 28,
                color: luma.accent,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              t.notesNoNotesYet,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              t.notesEmptyHint,
              textAlign: TextAlign.center,
              style: TextStyle(color: luma.textSecondary, fontSize: 14),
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
    final decor = context.lumaDecor;
    final t = L.of(context);
    final options = [
      (NoteBoardView.grid, Icons.grid_view_rounded, t.notesViewGrid),
      (NoteBoardView.list, Icons.view_agenda_outlined, t.notesViewList),
      (NoteBoardView.compact, Icons.apps_rounded, t.notesViewCompact),
    ];
    return Material(
      color: luma.surface,
      shape: decor.cardShape(
        side: BorderSide(color: luma.border, width: decor.borderWidth),
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (view, icon, label) in options)
              IconButton(
                key: ValueKey('notes-view-${view.name}'),
                isSelected: view == value,
                tooltip: label,
                icon: Icon(icon),
                onPressed: () => onChanged(view),
                style: IconButton.styleFrom(
                  shape: decor.buttonShape(),
                  iconSize: 17,
                  minimumSize: const Size(38, 34),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  foregroundColor: view == value
                      ? luma.accent
                      : luma.textSecondary,
                  backgroundColor: view == value ? luma.accentSubtle : null,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
