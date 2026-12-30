import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/storymaker_database.dart';
import '../model/book_compiler.dart';
import '../model/book_model.dart';
import '../model/story_kind.dart';
import '../model/story_text.dart';
import 'saved_text.dart';
import 'story_desk.dart';
import 'story_labels.dart';
import 'story_parts.dart';

enum _SideTab { binder, reports }

enum _NarrowPane { binder, editor, reports }

/// A book workspace: header with stats and compile controls, a binder/reports
/// pane on the left, and a distraction-free chapter editor/reader on the right.
class BookView extends StatefulWidget {
  const BookView({super.key, required this.book});

  final StoryBook book;

  @override
  State<BookView> createState() => _BookViewState();
}

class _BookViewState extends State<BookView> {
  _SideTab _sideTab = _SideTab.binder;
  _NarrowPane _narrowPane = _NarrowPane.editor;
  int? _selectedId;
  BookExportFormat _format = BookExportFormat.docx;
  bool _compiling = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ensureSelection();
  }

  @override
  void didUpdateWidget(BookView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _ensureSelection();
  }

  void _ensureSelection() {
    final chapters = StoryDesk.read(context).data.chaptersOf(widget.book.id);
    if (chapters.isEmpty) {
      _selectedId = null;
      return;
    }
    if (_selectedId == null || !chapters.any((c) => c.id == _selectedId)) {
      final firstChapter = chapters.where((c) => !c.isPart).firstOrNull;
      _selectedId = (firstChapter ?? chapters.first).id;
    }
  }

  Future<void> _addChapter({required bool isPart}) async {
    final t = L.of(context);
    final desk = StoryDesk.read(context);
    final chapters = desk.data.chaptersOf(widget.book.id);
    final nextNum = chapters.where((c) => c.isPart == isPart).length + 1;
    final defaultTitle = isPart
        ? t.storyPartDefault(nextNum)
        : t.storyChapterDefault(nextNum);
    final id = await desk.repository.createChapter(
      widget.book,
      defaultTitle,
      isPart: isPart,
    );
    if (!mounted) return;
    setState(() {
      _selectedId = id;
      _narrowPane = _NarrowPane.editor;
    });
  }

  Future<void> _deleteBook() async {
    final t = L.of(context);
    final desk = StoryDesk.read(context);
    final sure = await confirmStoryDelete(
      context,
      title: t.storyDeleteTitle(widget.book.title),
      message: t.storyDeleteBookMessage,
    );
    if (sure) await desk.repository.deleteBook(widget.book);
  }

  Future<void> _editBookGoal() async {
    final t = L.of(context);
    final desk = StoryDesk.read(context);
    final next = await _askWordGoal(
      context,
      title: t.storyWordGoal,
      initial: widget.book.wordGoal,
    );
    if (next == null) return;
    await desk.repository.updateBook(
      widget.book,
      StoryBooksCompanion(wordGoal: Value(next.value)),
    );
  }

  Future<void> _compile() async {
    if (_compiling) return;
    final t = L.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final data = StoryDesk.read(context).data;
    final chapters = data.chaptersOf(widget.book.id);
    final font = BookFont.parse(widget.book.font);
    setState(() => _compiling = true);
    try {
      final bytes = BookCompiler.compile(
        book: widget.book,
        chapters: chapters,
        format: _format,
        font: font,
      );
      final safeName = widget.book.title
          .replaceAll(RegExp(r'[<>:"/\\|?*]'), '_')
          .trim();
      final fileName =
          '${safeName.isEmpty ? 'book' : safeName}.${_format.extension}';
      final path = await FilePicker.saveFile(
        dialogTitle: t.storyCompile,
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: [_format.extension],
        bytes: bytes,
      );
      if (path == null) return;
      if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
        await File(path).writeAsBytes(bytes, flush: true);
      }
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text(t.storyCompiledTo(path))));
      }
    } on Exception {
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text(t.storyCompileFailed)));
      }
    } finally {
      if (mounted) setState(() => _compiling = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final desk = StoryDesk.of(context);
    final chapters = desk.data.chaptersOf(widget.book.id);
    final selected = chapters.where((c) => c.id == _selectedId).firstOrNull;
    final font = BookFont.parse(widget.book.font);

    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 820;
        final sidePane = _SidePane(
          book: widget.book,
          chapters: chapters,
          selectedId: selected?.id,
          tab: _sideTab,
          showTabs: wide,
          onTabChanged: (tab) => setState(() => _sideTab = tab),
          onSelect: (id) => setState(() {
            _selectedId = id;
            _narrowPane = _NarrowPane.editor;
          }),
          onAddChapter: () => _addChapter(isPart: false),
          onAddPart: () => _addChapter(isPart: true),
        );
        final editorPane = selected == null
            ? _EmptyBookState(onAddChapter: () => _addChapter(isPart: false))
            : selected.isPart
            ? _PartEditor(
                key: ValueKey('part-${selected.id}'),
                book: widget.book,
                part: selected,
                chapters: chapters,
                onSelectChapter: (id) => setState(() => _selectedId = id),
              )
            : _ChapterEditor(
                key: ValueKey('chapter-${selected.id}'),
                book: widget.book,
                chapter: selected,
                font: font,
              );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _BookHeader(
              book: widget.book,
              totalWords: desk.data.bookWordCount(widget.book.id),
              chapterCount: desk.data.bookChapterCount(widget.book.id),
              todayWords: BookDailyWords.forDay(
                widget.book.dailyWords,
                DateTime.now(),
              ),
              format: _format,
              font: font,
              compiling: _compiling,
              onFormatChanged: (f) => setState(() => _format = f),
              onFontChanged: (f) => desk.repository.updateBook(
                widget.book,
                StoryBooksCompanion(font: Value(f.name)),
              ),
              onEditGoal: _editBookGoal,
              onCompile: _compile,
              onDelete: _deleteBook,
            ),
            Divider(height: 1, color: luma.border),
            if (!wide)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                child: SegmentedButton<_NarrowPane>(
                  showSelectedIcon: false,
                  style: const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                  ),
                  segments: [
                    ButtonSegment(
                      value: _NarrowPane.binder,
                      label: Text(t.storyBinder),
                    ),
                    ButtonSegment(
                      value: _NarrowPane.editor,
                      label: Text(t.storyWrite),
                    ),
                    ButtonSegment(
                      value: _NarrowPane.reports,
                      label: Text(t.storyReports),
                    ),
                  ],
                  selected: {_narrowPane},
                  onSelectionChanged: (s) => setState(() {
                    _narrowPane = s.single;
                    if (_narrowPane == _NarrowPane.binder) {
                      _sideTab = _SideTab.binder;
                    } else if (_narrowPane == _NarrowPane.reports) {
                      _sideTab = _SideTab.reports;
                    }
                  }),
                ),
              ),
            Expanded(
              child: wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(width: 260, child: sidePane),
                        VerticalDivider(width: 1, color: luma.border),
                        Expanded(child: editorPane),
                      ],
                    )
                  : switch (_narrowPane) {
                      _NarrowPane.editor => editorPane,
                      _NarrowPane.binder || _NarrowPane.reports => sidePane,
                    },
            ),
          ],
        );
      },
    );
  }
}

class _BookHeader extends StatelessWidget {
  const _BookHeader({
    required this.book,
    required this.totalWords,
    required this.chapterCount,
    required this.todayWords,
    required this.format,
    required this.font,
    required this.compiling,
    required this.onFormatChanged,
    required this.onFontChanged,
    required this.onEditGoal,
    required this.onCompile,
    required this.onDelete,
  });

  final StoryBook book;
  final int totalWords;
  final int chapterCount;
  final int todayWords;
  final BookExportFormat format;
  final BookFont font;
  final bool compiling;
  final ValueChanged<BookExportFormat> onFormatChanged;
  final ValueChanged<BookFont> onFontChanged;
  final VoidCallback onEditGoal;
  final VoidCallback onCompile;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final repo = StoryDesk.read(context).repository;
    final numFmt = NumberFormat.decimalPattern(t.localeName);
    final goal = book.wordGoal;
    final progress = goal != null && goal > 0
        ? (totalWords / goal).clamp(0.0, 1.0)
        : null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.storyBook,
                      style: TextStyle(
                        color: luma.textMuted,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SavedTextField(
                      text: book.title,
                      plain: true,
                      whileTyping: false,
                      required: true,
                      hint: t.commonName,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                      ),
                      onSave: (title) => unawaited(
                        repo.updateBook(
                          book,
                          StoryBooksCompanion(title: Value(title.trim())),
                        ),
                      ),
                    ),
                    SavedTextField(
                      text: book.subtitle,
                      plain: true,
                      hint: t.storyBookSubtitleHint,
                      style: TextStyle(
                        color: luma.textSecondary,
                        fontSize: 13,
                      ),
                      onSave: (sub) => unawaited(
                        repo.updateBook(
                          book,
                          StoryBooksCompanion(subtitle: Value(sub)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              PopupMenuButton<VoidCallback>(
                tooltip: t.commonMore,
                iconColor: luma.textSecondary,
                onSelected: (action) => action(),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: onEditGoal,
                    child: Text(t.storySetGoal),
                  ),
                  PopupMenuItem(value: onDelete, child: Text(t.commonDelete)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Wrap(
                spacing: 14,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _StatPill(
                    value: numFmt.format(totalWords),
                    label: t.storyWords(totalWords).replaceFirst(
                      '$totalWords',
                      '',
                    ).trim(),
                  ),
                  _StatPill(
                    value: '$chapterCount',
                    label: t.storyChapterCount(chapterCount).replaceFirst(
                      '$chapterCount',
                      '',
                    ).trim(),
                  ),
                  if (todayWords > 0)
                    Text(
                      t.storyWordsToday(numFmt.format(todayWords)),
                      style: TextStyle(
                        color: luma.accent,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: onEditGoal,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.flag_outlined,
                            size: 14,
                            color: luma.textMuted,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            goal == null
                                ? t.storySetGoal
                                : '${numFmt.format(totalWords)} / ${numFmt.format(goal)}',
                            style: TextStyle(
                              color: luma.textSecondary,
                              fontSize: 12.5,
                            ),
                          ),
                          if (progress != null) ...[
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 48,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(3),
                                child: LinearProgressIndicator(
                                  value: progress,
                                  minHeight: 5,
                                  backgroundColor: luma.border,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _CompactDropdown<BookExportFormat>(
                    value: format,
                    items: [
                      for (final f in BookExportFormat.values)
                        DropdownMenuItem(
                          value: f,
                          child: Text(bookFormatLabel(t, f)),
                        ),
                    ],
                    onChanged: onFormatChanged,
                  ),
                  _CompactDropdown<BookFont>(
                    value: font,
                    items: [
                      for (final f in BookFont.values)
                        DropdownMenuItem(
                          value: f,
                          child: Text(bookFontLabel(t, f)),
                        ),
                    ],
                    onChanged: onFontChanged,
                  ),
                  FilledButton.icon(
                    onPressed: compiling ? null : onCompile,
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                    icon: compiling
                        ? const SizedBox.square(
                            dimension: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.upload_file_rounded, size: 16),
                    label: Text(t.storyCompile),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: TextStyle(
            color: luma.textPrimary,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (label.isNotEmpty) ...[
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(color: luma.textMuted, fontSize: 12),
          ),
        ],
      ],
    );
  }
}

class _CompactDropdown<T> extends StatelessWidget {
  const _CompactDropdown({
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: luma.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: luma.border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isDense: true,
          style: TextStyle(color: luma.textPrimary, fontSize: 12.5),
          dropdownColor: luma.surface,
          items: items,
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }
}

// ─── Left Inner Pane: Binder & Reports ───────────────────────────────────────

class _SidePane extends StatelessWidget {
  const _SidePane({
    required this.book,
    required this.chapters,
    required this.selectedId,
    required this.tab,
    required this.showTabs,
    required this.onTabChanged,
    required this.onSelect,
    required this.onAddChapter,
    required this.onAddPart,
  });

  final StoryBook book;
  final List<StoryChapter> chapters;
  final int? selectedId;
  final _SideTab tab;
  final bool showTabs;
  final ValueChanged<_SideTab> onTabChanged;
  final ValueChanged<int> onSelect;
  final VoidCallback onAddChapter;
  final VoidCallback onAddPart;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showTabs) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
            child: Row(
              children: [
                _PaneTab(
                  label: t.storyBinder,
                  selected: tab == _SideTab.binder,
                  onTap: () => onTabChanged(_SideTab.binder),
                ),
                const SizedBox(width: 12),
                _PaneTab(
                  label: t.storyReports,
                  selected: tab == _SideTab.reports,
                  onTap: () => onTabChanged(_SideTab.reports),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: luma.border),
        ],
        Expanded(
          child: tab == _SideTab.binder
              ? _BinderList(
                  book: book,
                  chapters: chapters,
                  selectedId: selectedId,
                  onSelect: onSelect,
                  onAddChapter: onAddChapter,
                  onAddPart: onAddPart,
                )
              : _ReportsPane(
                  book: book,
                  chapters: chapters,
                  onSelectChapter: onSelect,
                ),
        ),
      ],
    );
  }
}

class _PaneTab extends StatelessWidget {
  const _PaneTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? luma.textPrimary : luma.textMuted,
            fontSize: 13,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _BinderList extends StatelessWidget {
  const _BinderList({
    required this.book,
    required this.chapters,
    required this.selectedId,
    required this.onSelect,
    required this.onAddChapter,
    required this.onAddPart,
  });

  final StoryBook book;
  final List<StoryChapter> chapters;
  final int? selectedId;
  final ValueChanged<int> onSelect;
  final VoidCallback onAddChapter;
  final VoidCallback onAddPart;

  Future<void> _rename(BuildContext context, StoryChapter ch) async {
    final t = L.of(context);
    final repo = StoryDesk.read(context).repository;
    final name = await askStoryName(
      context,
      title: t.commonRename,
      initial: ch.title,
      action: t.commonRename,
    );
    if (name != null) {
      await repo.updateChapter(
        book,
        ch,
        StoryChaptersCompanion(title: Value(name)),
      );
    }
  }

  Future<void> _delete(BuildContext context, StoryChapter ch) async {
    final t = L.of(context);
    final repo = StoryDesk.read(context).repository;
    final sure = await confirmStoryDelete(
      context,
      title: t.storyDeleteTitle(ch.title),
      message: ch.isPart
          ? t.storyDeletePartMessage
          : t.storyDeleteChapterMessage,
    );
    if (sure) await repo.deleteChapter(book, ch);
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final repo = StoryDesk.read(context).repository;
    final numFmt = NumberFormat.decimalPattern(t.localeName);
    final totalWords = chapters.fold(
      0,
      (sum, c) => sum + (c.isPart ? 0 : StoryText.wordCount(c.body)),
    );

    // Precompute 1-based chapter indices (skipping parts).
    final chapterNumber = <int, int>{};
    var n = 0;
    for (final ch in chapters) {
      if (!ch.isPart) chapterNumber[ch.id] = ++n;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 6, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  t.storyChapters.toUpperCase(),
                  style: TextStyle(
                    color: luma.textMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              Text(
                numFmt.format(totalWords),
                style: TextStyle(color: luma.textMuted, fontSize: 12),
              ),
              QuietIcon(
                icon: Icons.add_rounded,
                tooltip: t.storyAddChapter,
                size: 16,
                onTap: onAddChapter,
              ),
            ],
          ),
        ),
        Expanded(
          child: ReorderableListView.builder(
            buildDefaultDragHandles: false,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            itemCount: chapters.length,
            onReorderItem: (oldIndex, newIndex) {
              final reordered = [...chapters];
              final item = reordered.removeAt(oldIndex);
              reordered.insert(newIndex, item);
              unawaited(
                repo.reorderChapters(book, [for (final c in reordered) c.id]),
              );
            },
            itemBuilder: (context, index) {
              final ch = chapters[index];
              final selected = ch.id == selectedId;
              final words = StoryText.wordCount(ch.body);
              final status = ChapterStatus.parse(ch.status);
              return ReorderableDragStartListener(
                key: ValueKey(ch.id),
                index: index,
                child: Material(
                  color: selected ? luma.accentSubtle : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => onSelect(ch.id),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        10,
                        ch.isPart ? 10 : 7,
                        4,
                        ch.isPart ? 6 : 7,
                      ),
                      child: Row(
                        children: [
                          if (ch.isPart)
                            Icon(
                              Icons.bookmark_outline_rounded,
                              size: 14,
                              color: luma.accent,
                            )
                          else
                            SizedBox(
                              width: 18,
                              child: Text(
                                '${chapterNumber[ch.id]}',
                                style: TextStyle(
                                  color: luma.textMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  ch.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: selected
                                        ? luma.textPrimary
                                        : luma.textSecondary,
                                    fontSize: ch.isPart ? 12 : 13,
                                    fontWeight: ch.isPart || selected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                                ),
                                if (!ch.isPart)
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.circle,
                                        size: 7,
                                        color: status.color,
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        chapterStatusLabel(t, status),
                                        style: TextStyle(
                                          color: luma.textMuted,
                                          fontSize: 11,
                                        ),
                                      ),
                                      const Spacer(),
                                      Text(
                                        numFmt.format(words),
                                        style: TextStyle(
                                          color: luma.textMuted,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                          PopupMenuButton<VoidCallback>(
                            tooltip: t.commonMore,
                            padding: EdgeInsets.zero,
                            iconSize: 16,
                            iconColor: luma.textMuted,
                            onSelected: (a) => a(),
                            itemBuilder: (_) => [
                              PopupMenuItem(
                                value: () => _rename(context, ch),
                                child: Text(t.commonRename),
                              ),
                              PopupMenuItem(
                                value: () => _delete(context, ch),
                                child: Text(t.commonDelete),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        Divider(height: 1, color: luma.border),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              TextButton.icon(
                onPressed: onAddChapter,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                icon: const Icon(Icons.add_rounded, size: 16),
                label: Text(t.storyAddChapter),
              ),
              TextButton.icon(
                onPressed: onAddPart,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                icon: const Icon(Icons.add_rounded, size: 16),
                label: Text(t.storyAddPart),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ReportsPane extends StatelessWidget {
  const _ReportsPane({
    required this.book,
    required this.chapters,
    required this.onSelectChapter,
  });

  final StoryBook book;
  final List<StoryChapter> chapters;
  final ValueChanged<int> onSelectChapter;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final data = StoryDesk.of(context).data;
    final numFmt = NumberFormat.decimalPattern(t.localeName);
    final realChapters = [
      for (final c in chapters)
        if (!c.isPart) c,
    ];
    final totalWords = realChapters.fold(
      0,
      (sum, c) => sum + StoryText.wordCount(c.body),
    );
    final avgWords = realChapters.isEmpty
        ? 0
        : (totalWords / realChapters.length).round();
    final readMinutes = (totalWords / 250).ceil();

    final byStatus = <ChapterStatus, (int count, int words)>{};
    final byPov = <int, (int count, int words)>{};
    var maxChapterWords = 1;
    for (final ch in realChapters) {
      final w = StoryText.wordCount(ch.body);
      if (w > maxChapterWords) maxChapterWords = w;
      final st = ChapterStatus.parse(ch.status);
      final prev = byStatus[st] ?? (0, 0);
      byStatus[st] = (prev.$1 + 1, prev.$2 + w);
      if (ch.povEntryId case final povId?) {
        final prevPov = byPov[povId] ?? (0, 0);
        byPov[povId] = (prevPov.$1 + 1, prevPov.$2 + w);
      }
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
      children: [
        Text(
          t.storyWords(totalWords),
          style: TextStyle(
            color: luma.textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '${t.storyReadingTime(readMinutes)} · ${t.storyAvgPerChapter(numFmt.format(avgWords))}',
          style: TextStyle(color: luma.textMuted, fontSize: 12),
        ),
        const SizedBox(height: 16),
        PanelTitle(t.storyByStatus),
        for (final st in ChapterStatus.values)
          if (byStatus[st] case final info?)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Icon(Icons.circle, size: 8, color: st.color),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      chapterStatusLabel(t, st),
                      style: TextStyle(color: luma.textSecondary, fontSize: 12.5),
                    ),
                  ),
                  Text(
                    '${info.$1} · ${numFmt.format(info.$2)}',
                    style: TextStyle(color: luma.textMuted, fontSize: 12),
                  ),
                ],
              ),
            ),
        if (byPov.isNotEmpty) ...[
          const SizedBox(height: 16),
          PanelTitle(t.storyByPov),
          for (final entry in byPov.entries)
            if (data.entry(entry.key) case final character?)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Flexible(child: EntryChip(entry: character)),
                    const SizedBox(width: 8),
                    Text(
                      '${entry.value.$1} · ${numFmt.format(entry.value.$2)}',
                      style: TextStyle(color: luma.textMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
        ],
        if (realChapters.isNotEmpty) ...[
          const SizedBox(height: 16),
          PanelTitle(t.storyChapters),
          for (final ch in realChapters)
            InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => onSelectChapter(ch.id),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            ch.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: luma.textSecondary,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                        Text(
                          numFmt.format(StoryText.wordCount(ch.body)),
                          style: TextStyle(color: luma.textMuted, fontSize: 11.5),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: StoryText.wordCount(ch.body) / maxChapterWords,
                        minHeight: 4,
                        backgroundColor: luma.border,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }
}

// ─── Right Main Pane: Chapter & Part Editors ─────────────────────────────────

enum _ChapterMode { write, read }

class _ChapterEditor extends StatefulWidget {
  const _ChapterEditor({
    super.key,
    required this.book,
    required this.chapter,
    required this.font,
  });

  final StoryBook book;
  final StoryChapter chapter;
  final BookFont font;

  @override
  State<_ChapterEditor> createState() => _ChapterEditorState();
}

class _ChapterEditorState extends State<_ChapterEditor> {
  late _ChapterMode _mode = _ChapterMode.write;
  bool _showNotes = false;
  late final _repository = StoryDesk.read(context).repository;
  late final _body = SavedText(
    widget.chapter.body,
    (text) => unawaited(
      _repository.updateChapter(
        widget.book,
        widget.chapter,
        StoryChaptersCompanion(body: Value(text)),
      ),
    ),
  );
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _repository;
  }

  @override
  void didUpdateWidget(_ChapterEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.chapter.body != widget.chapter.body) {
      _body.sync(widget.chapter.body);
    }
  }

  @override
  void dispose() {
    _body.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _setMode(_ChapterMode mode) {
    _body.flush();
    setState(() => _mode = mode);
  }

  TextSelection get _selection {
    final s = _body.controller.selection;
    final end = _body.controller.text.length;
    return s.isValid ? s : TextSelection.collapsed(offset: end);
  }

  void _wrap(String mark) {
    final text = _body.controller.text;
    final s = _selection;
    final inside = s.textInside(text);
    _body.controller.value = TextEditingValue(
      text: '${s.textBefore(text)}$mark$inside$mark${s.textAfter(text)}',
      selection: TextSelection(
        baseOffset: s.start + mark.length,
        extentOffset: s.start + mark.length + inside.length,
      ),
    );
    _focus.requestFocus();
  }

  void _prefix(String mark) {
    final text = _body.controller.text;
    final at = _selection.start;
    final start = at == 0 ? 0 : text.lastIndexOf('\n', at - 1) + 1;
    final has = text.startsWith(mark, start);
    _body.controller.value = TextEditingValue(
      text: has
          ? text.replaceRange(start, start + mark.length, '')
          : text.replaceRange(start, start, mark),
      selection: TextSelection.collapsed(
        offset: has
            ? (at - mark.length).clamp(start, text.length)
            : at + mark.length,
      ),
    );
    _focus.requestFocus();
  }

  Future<void> _insertLink() async {
    final selection = _selection;
    final words = selection.textInside(_body.controller.text);
    final id = await pickEntry(context);
    if (id == null) return;
    final fresh = await _repository.load(widget.book.storyId);
    final name = fresh?.entry(id)?.name;
    if (name == null || !mounted) return;
    final text = _body.controller.text;
    final link = words.isEmpty || words == name || words.contains('\n')
        ? '[[$name]]'
        : '[[$name|${StoryText.cleanName(words)}]]';
    final end = selection.end.clamp(0, text.length);
    final start = selection.start.clamp(0, end);
    _body.controller.value = TextEditingValue(
      text: text.replaceRange(start, end, link),
      selection: TextSelection.collapsed(offset: start + link.length),
    );
    _focus.requestFocus();
  }

  Future<void> _insertScene() async {
    final id = await pickEntry(context, kinds: const [StoryKind.scene]);
    if (id == null) return;
    final fresh = await _repository.load(widget.book.storyId);
    final scene = fresh?.entry(id);
    if (scene == null || !mounted) return;
    final snippet = scene.body.trim().isNotEmpty
        ? scene.body.trim()
        : scene.tagline.trim();
    if (snippet.isEmpty) return;
    final text = _body.controller.text;
    final s = _selection;
    final end = s.end.clamp(0, text.length);
    final start = s.start.clamp(0, end);
    final prefix = start > 0 && !text.substring(0, start).endsWith('\n\n')
        ? '\n\n'
        : '';
    final inserted = '$prefix$snippet';
    _body.controller.value = TextEditingValue(
      text: text.replaceRange(start, end, inserted),
      selection: TextSelection.collapsed(offset: start + inserted.length),
    );
    _focus.requestFocus();
  }

  Future<void> _pickPov() async {
    final id = await pickEntry(context, kinds: const [StoryKind.character]);
    if (id == null) return;
    await _repository.updateChapter(
      widget.book,
      widget.chapter,
      StoryChaptersCompanion(povEntryId: Value(id)),
    );
  }

  Future<void> _editGoal() async {
    final t = L.of(context);
    final next = await _askWordGoal(
      context,
      title: t.storyWordGoal,
      initial: widget.chapter.wordGoal,
    );
    if (next == null) return;
    await _repository.updateChapter(
      widget.book,
      widget.chapter,
      StoryChaptersCompanion(wordGoal: Value(next.value)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final data = StoryDesk.of(context).data;
    final chapter = widget.chapter;
    final status = ChapterStatus.parse(chapter.status);
    final pov = data.entry(chapter.povEntryId);
    final numFmt = NumberFormat.decimalPattern(t.localeName);
    final goal = chapter.wordGoal;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Chapter title + status
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 16, 6),
          child: Row(
            children: [
              Expanded(
                child: SavedTextField(
                  text: chapter.title,
                  plain: true,
                  whileTyping: false,
                  required: true,
                  hint: t.commonName,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                  onSave: (title) => unawaited(
                    _repository.updateChapter(
                      widget.book,
                      chapter,
                      StoryChaptersCompanion(title: Value(title.trim())),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              _CompactDropdown<ChapterStatus>(
                value: status,
                items: [
                  for (final s in ChapterStatus.values)
                    DropdownMenuItem(
                      value: s,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.circle, size: 8, color: s.color),
                          const SizedBox(width: 6),
                          Text(chapterStatusLabel(t, s)),
                        ],
                      ),
                    ),
                ],
                onChanged: (s) => unawaited(
                  _repository.updateChapter(
                    widget.book,
                    chapter,
                    StoryChaptersCompanion(status: Value(s.name)),
                  ),
                ),
              ),
            ],
          ),
        ),
        // Metadata bar: POV, Goal, Word count, Notes toggle
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 2, 16, 8),
          child: Wrap(
            spacing: 16,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Wrap(
                spacing: 14,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        t.storyPov,
                        style: TextStyle(
                          color: luma.textMuted,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (pov != null)
                        EntryChip(
                          entry: pov,
                          onRemove: () => unawaited(
                            _repository.updateChapter(
                              widget.book,
                              chapter,
                              const StoryChaptersCompanion(
                                povEntryId: Value(null),
                              ),
                            ),
                          ),
                        )
                      else
                        TextButton.icon(
                          onPressed: _pickPov,
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          icon: const Icon(Icons.add_rounded, size: 15),
                          label: Text(t.storyLinkPov),
                        ),
                    ],
                  ),
                  InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: _editGoal,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            t.storyChapterGoal,
                            style: TextStyle(
                              color: luma.textMuted,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            goal == null ? '—' : numFmt.format(goal),
                            style: TextStyle(
                              color: luma.textPrimary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _body.controller,
                    builder: (_, value, _) {
                      final words = StoryText.wordCount(value.text);
                      return Text(
                        t.storyWords(words),
                        style: TextStyle(color: luma.textMuted, fontSize: 12.5),
                      );
                    },
                  ),
                  const SizedBox(width: 10),
                  TextButton.icon(
                    onPressed: () => setState(() => _showNotes = !_showNotes),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      foregroundColor: _showNotes || chapter.notes.isNotEmpty
                          ? luma.accent
                          : luma.textSecondary,
                    ),
                    icon: const Icon(Icons.sticky_note_2_outlined, size: 16),
                    label: Text(t.storyChapterNotes),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (_showNotes) ...[
          Divider(height: 1, color: luma.border),
          Container(
            color: luma.surface,
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
            child: SavedTextField(
              text: chapter.notes,
              plain: true,
              hint: t.storyChapterNotesHint,
              minLines: 2,
              maxLines: 5,
              style: TextStyle(
                color: luma.textSecondary,
                fontSize: 13,
                height: 1.5,
              ),
              onSave: (notes) => unawaited(
                _repository.updateChapter(
                  widget.book,
                  chapter,
                  StoryChaptersCompanion(notes: Value(notes)),
                ),
              ),
            ),
          ),
        ],
        Divider(height: 1, color: luma.border),
        // Formatting & Write/Read toolbar
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 16, 4),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 4,
            children: [
              if (_mode == _ChapterMode.write)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final (icon, label, action) in [
                      (
                        Icons.format_bold_rounded,
                        t.storyBold,
                        () => _wrap('**'),
                      ),
                      (
                        Icons.format_italic_rounded,
                        t.storyItalic,
                        () => _wrap('*'),
                      ),
                      (
                        Icons.title_rounded,
                        t.storyHeading,
                        () => _prefix('## '),
                      ),
                      (
                        Icons.format_list_bulleted_rounded,
                        t.storyList,
                        () => _prefix('- '),
                      ),
                      (
                        Icons.format_quote_rounded,
                        t.storyQuote,
                        () => _prefix('> '),
                      ),
                      (Icons.add_link_rounded, t.storyLinkEntry, _insertLink),
                      (
                        Icons.movie_filter_rounded,
                        t.storyImportScene,
                        _insertScene,
                      ),
                    ])
                      QuietIcon(icon: icon, tooltip: label, onTap: action),
                  ],
                )
              else
                const SizedBox.shrink(),
              SegmentedButton<_ChapterMode>(
                showSelectedIcon: false,
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
                segments: [
                  ButtonSegment(
                    value: _ChapterMode.write,
                    label: Text(t.storyWrite),
                  ),
                  ButtonSegment(
                    value: _ChapterMode.read,
                    label: Text(t.storyRead),
                  ),
                ],
                selected: {_mode},
                onSelectionChanged: (s) => _setMode(s.single),
              ),
            ],
          ),
        ),
        Divider(height: 1, color: luma.border),
        Expanded(
          child: _mode == _ChapterMode.write
              ? _writer(context)
              : _reader(context),
        ),
      ],
    );
  }

  Widget _writer(BuildContext context) {
    final luma = context.luma;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: TextField(
          controller: _body.controller,
          focusNode: _focus,
          expands: true,
          maxLines: null,
          textAlignVertical: TextAlignVertical.top,
          style: TextStyle(
            color: luma.textPrimary,
            fontSize: 16,
            height: 1.75,
            fontFamily: widget.font.fontFamily,
            fontFamilyFallback: widget.font.fallbacks,
          ),
          decoration: InputDecoration(
            filled: false,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            contentPadding: const EdgeInsets.fromLTRB(28, 22, 28, 48),
            hintText: L.of(context).storyChapterBodyHint,
            hintMaxLines: 3,
          ),
        ),
      ),
    );
  }

  Widget _reader(BuildContext context) {
    final t = L.of(context);
    final body = widget.chapter.body;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(28, 24, 28, 48),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: body.trim().isEmpty
              ? Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: () => _setMode(_ChapterMode.write),
                    icon: const Icon(Icons.edit_rounded, size: 18),
                    label: Text(t.storyStartWriting),
                  ),
                )
              : StoryTextView(
                  body,
                  fontSize: 16.5,
                  lineHeight: 1.8,
                  fontFamily: widget.font.fontFamily,
                  fontFamilyFallback: widget.font.fallbacks,
                ),
        ),
      ),
    );
  }
}

class _PartEditor extends StatelessWidget {
  const _PartEditor({
    super.key,
    required this.book,
    required this.part,
    required this.chapters,
    required this.onSelectChapter,
  });

  final StoryBook book;
  final StoryChapter part;
  final List<StoryChapter> chapters;
  final ValueChanged<int> onSelectChapter;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final repo = StoryDesk.read(context).repository;
    final numFmt = NumberFormat.decimalPattern(t.localeName);

    final startIndex = chapters.indexWhere((c) => c.id == part.id);
    final underPart = <StoryChapter>[];
    if (startIndex >= 0) {
      for (var i = startIndex + 1; i < chapters.length; i++) {
        if (chapters[i].isPart) break;
        underPart.add(chapters[i]);
      }
    }
    final partWords = underPart.fold(
      0,
      (sum, c) => sum + StoryText.wordCount(c.body),
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(28, 28, 28, 48),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                t.storyAddPart.toUpperCase(),
                style: TextStyle(
                  color: luma.accent,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 6),
              SavedTextField(
                text: part.title,
                plain: true,
                whileTyping: false,
                required: true,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                ),
                onSave: (title) => unawaited(
                  repo.updateChapter(
                    book,
                    part,
                    StoryChaptersCompanion(title: Value(title.trim())),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${t.storyChapterCount(underPart.length)} · ${t.storyWords(partWords)}',
                style: TextStyle(color: luma.textMuted, fontSize: 13),
              ),
              const SizedBox(height: 16),
              SavedTextField(
                text: part.notes,
                plain: true,
                hint: t.storyChapterNotesHint,
                minLines: 2,
                maxLines: 8,
                style: TextStyle(
                  color: luma.textSecondary,
                  fontSize: 14,
                  height: 1.6,
                ),
                onSave: (notes) => unawaited(
                  repo.updateChapter(
                    book,
                    part,
                    StoryChaptersCompanion(notes: Value(notes)),
                  ),
                ),
              ),
              if (underPart.isNotEmpty) ...[
                const SizedBox(height: 24),
                PanelTitle(t.storyChapters),
                const SizedBox(height: 6),
                for (final ch in underPart)
                  ListTile(
                    dense: true,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    title: Text(ch.title),
                    trailing: Text(
                      numFmt.format(StoryText.wordCount(ch.body)),
                      style: TextStyle(color: luma.textMuted, fontSize: 12.5),
                    ),
                    onTap: () => onSelectChapter(ch.id),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyBookState extends StatelessWidget {
  const _EmptyBookState({required this.onAddChapter});

  final VoidCallback onAddChapter;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return Center(
      child: TextButton.icon(
        onPressed: onAddChapter,
        icon: const Icon(Icons.add_rounded),
        label: Text(t.storyAddChapter),
      ),
    );
  }
}

class _OptionalInt {
  const _OptionalInt(this.value);
  final int? value;
}

Future<_OptionalInt?> _askWordGoal(
  BuildContext context, {
  required String title,
  int? initial,
}) => showDialog<_OptionalInt>(
  context: context,
  builder: (_) => _GoalDialog(title: title, initial: initial),
);

class _GoalDialog extends StatefulWidget {
  const _GoalDialog({required this.title, this.initial});

  final String title;
  final int? initial;

  @override
  State<_GoalDialog> createState() => _GoalDialogState();
}

class _GoalDialogState extends State<_GoalDialog> {
  late final _controller = TextEditingController(
    text: widget.initial?.toString() ?? '',
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _done() {
    final raw = _controller.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (raw.isEmpty) {
      Navigator.pop(context, const _OptionalInt(null));
      return;
    }
    final parsed = int.tryParse(raw);
    if (parsed != null && parsed > 0) {
      Navigator.pop(context, _OptionalInt(parsed));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 340,
        child: TextField(
          controller: _controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(hintText: t.storyWordGoalHint),
          onSubmitted: (_) => _done(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t.commonCancel),
        ),
        FilledButton(onPressed: _done, child: Text(t.commonSave)),
      ],
    );
  }
}
