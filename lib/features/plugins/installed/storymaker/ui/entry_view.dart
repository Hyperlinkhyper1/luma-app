import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';

import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/storymaker_database.dart';
import '../model/story_data.dart';
import '../model/story_text.dart';
import 'entry_details.dart';
import 'saved_text.dart';
import 'story_desk.dart';
import 'story_labels.dart';
import 'story_parts.dart';

enum _Mode { read, write, details }

/// The page of one entry: its writing, with its details next to it when
/// there is room and behind a tab when there isn't.
class EntryView extends StatefulWidget {
  const EntryView({super.key, required this.entry});

  final StoryEntry entry;

  @override
  State<EntryView> createState() => _EntryViewState();
}

class _EntryViewState extends State<EntryView> {
  late _Mode _mode = widget.entry.body.isEmpty ? _Mode.write : _Mode.read;
  late final _repository = StoryDesk.read(context).repository;
  late final _body = SavedText(
    widget.entry.body,
    (text) => _repository.updateEntry(
      widget.entry,
      StoryEntriesCompanion(body: Value(text)),
    ),
  );
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _repository;
  }

  @override
  void didUpdateWidget(EntryView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.entry.body != widget.entry.body) {
      _body.sync(widget.entry.body);
    }
  }

  @override
  void dispose() {
    _body.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _setMode(_Mode mode) {
    _body.flush();
    setState(() => _mode = mode);
  }

  // ─── Toolbar ─────────────────────────────────────────────────────────────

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

  /// Puts [mark] in front of the line the cursor is on, or takes it away.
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
    final id = await pickEntry(context, where: (e) => e.id != widget.entry.id);
    if (id == null) return;
    final fresh = await _repository.load(widget.entry.storyId);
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

  // ─── Header actions ──────────────────────────────────────────────────────

  Future<void> _portrait() async {
    final bytes = await pickStoryPicture(context, maxSide: 640);
    if (bytes != null) await _repository.setPortrait(widget.entry, bytes);
  }

  Future<void> _delete() async {
    final t = L.of(context);
    final sure = await confirmStoryDelete(
      context,
      title: t.storyDeleteTitle(widget.entry.name),
      message: t.storyDeleteEntryMessage,
    );
    if (sure) await _repository.deleteEntry(widget.entry);
  }

  Future<void> _changeKind() async {
    final kind = await pickKind(context);
    if (kind == null) return;
    await _repository.updateEntry(
      widget.entry,
      StoryEntriesCompanion(kind: Value(kind.name)),
    );
  }

  // ─── Building ────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final luma = context.luma;
      final beside = box.maxWidth >= 860;
      final mode = beside && _mode == _Mode.details ? _Mode.read : _mode;
      final page = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(context),
          _toolbar(context, mode, beside),
          Divider(height: 1, color: luma.border),
          Expanded(
            child: switch (mode) {
              _Mode.write => _writer(context),
              _Mode.read => _reader(context, beside),
              _Mode.details => EntryDetails(entry: widget.entry),
            },
          ),
        ],
      );
      if (!beside) return page;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: page),
          VerticalDivider(width: 1, color: luma.border),
          SizedBox(width: 300, child: EntryDetails(entry: widget.entry)),
        ],
      );
    },
  );

  Widget _header(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final entry = widget.entry;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 8, 8),
      child: Row(
        children: [
          Tooltip(
            message: t.storyChangePicture,
            child: InkWell(
              onTap: _portrait,
              borderRadius: BorderRadius.circular(13),
              child: EntryPortrait(entry: entry, size: 64),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SavedTextField(
                  text: entry.name,
                  plain: true,
                  whileTyping: false,
                  required: true,
                  hint: t.commonName,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                  onSave: (name) =>
                      unawaited(_repository.renameEntry(widget.entry, name)),
                ),
                SavedTextField(
                  text: entry.tagline,
                  plain: true,
                  hint: t.storyTaglineHint,
                  style: TextStyle(color: luma.textSecondary, fontSize: 13.5),
                  onSave: (text) => _repository.updateEntry(
                    widget.entry,
                    StoryEntriesCompanion(tagline: Value(text)),
                  ),
                ),
              ],
            ),
          ),
          PopupMenuButton<VoidCallback>(
            tooltip: t.commonMore,
            iconColor: luma.textSecondary,
            onSelected: (action) => action(),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: _portrait,
                child: Text(t.storyChangePicture),
              ),
              if (entry.imageId != null)
                PopupMenuItem(
                  value: () => _repository.setPortrait(widget.entry, null),
                  child: Text(t.storyRemovePicture),
                ),
              PopupMenuItem(
                value: _changeKind,
                child: Text(t.storyChangeKind(storyKindLabel(t, entry.type))),
              ),
              PopupMenuItem(value: _delete, child: Text(t.commonDelete)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _toolbar(BuildContext context, _Mode mode, bool beside) {
    final luma = context.luma;
    final t = L.of(context);
    final writing = mode == _Mode.write;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 4,
        children: [
          if (writing)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (icon, label, action) in [
                  (Icons.format_bold_rounded, t.storyBold, () => _wrap('**')),
                  (
                    Icons.format_italic_rounded,
                    t.storyItalic,
                    () => _wrap('*'),
                  ),
                  (Icons.title_rounded, t.storyHeading, () => _prefix('## ')),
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
                ])
                  QuietIcon(icon: icon, tooltip: label, onTap: action),
              ],
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                t.storyWords(StoryText.wordCount(widget.entry.body)),
                style: TextStyle(color: luma.textMuted, fontSize: 12.5),
              ),
            ),
          SegmentedButton<_Mode>(
            showSelectedIcon: false,
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
            segments: [
              ButtonSegment(value: _Mode.write, label: Text(t.storyWrite)),
              ButtonSegment(value: _Mode.read, label: Text(t.storyRead)),
              if (!beside)
                ButtonSegment(
                  value: _Mode.details,
                  label: Text(t.commonDetails),
                ),
            ],
            selected: {mode},
            onSelectionChanged: (s) => _setMode(s.single),
          ),
        ],
      ),
    );
  }

  Widget _writer(BuildContext context) {
    final luma = context.luma;
    return TextField(
      controller: _body.controller,
      focusNode: _focus,
      expands: true,
      maxLines: null,
      textAlignVertical: TextAlignVertical.top,
      style: TextStyle(color: luma.textPrimary, fontSize: 15, height: 1.6),
      decoration: InputDecoration(
        filled: false,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        contentPadding: const EdgeInsets.fromLTRB(24, 18, 24, 18),
        hintText: L.of(context).storyBodyHint,
        hintMaxLines: 3,
      ),
    );
  }

  Widget _reader(BuildContext context, bool beside) {
    final luma = context.luma;
    final t = L.of(context);
    final data = StoryDesk.of(context).data;
    final entry = widget.entry;
    final mentions = data.mentionsOf(entry.id);
    final here = data.locatedIn(entry.id);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
      child: Align(
        alignment: AlignmentDirectional.topStart,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (entry.imageId != null) ...[
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxHeight: 300,
                      maxWidth: 480,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: StoryPicture(
                        imageId: entry.imageId,
                        fit: BoxFit.contain,
                        fallback: const SizedBox(height: 120),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
              ],
              if (entry.body.trim().isEmpty)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: () => _setMode(_Mode.write),
                    icon: const Icon(Icons.edit_rounded, size: 18),
                    label: Text(t.storyStartWriting),
                  ),
                )
              else
                StoryTextView(entry.body),
              if (here.isNotEmpty) ...[
                const SizedBox(height: 12),
                PanelTitle(t.storyFoundHere),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [for (final e in here) EntryChip(entry: e)],
                ),
              ],
              if (mentions.isNotEmpty) ...[
                const SizedBox(height: 12),
                PanelTitle(t.storyMentionedIn),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [for (final e in mentions) EntryChip(entry: e)],
                ),
              ],
              if (here.isEmpty && mentions.isEmpty && entry.body.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8, left: 12),
                  child: Text(
                    t.storyLinkTip,
                    style: TextStyle(color: luma.textMuted, fontSize: 12.5),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
