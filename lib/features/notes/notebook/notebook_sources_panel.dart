import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../l10n/app_localizations.dart';
import '../../../theme/luma_theme.dart';
import 'notebook_models.dart';
import 'notebook_passages.dart';
import 'notebook_widgets.dart';

IconData notebookSourceIcon(NotebookSourceKind kind) => switch (kind) {
  NotebookSourceKind.file => Icons.description_outlined,
  NotebookSourceKind.note => Icons.sticky_note_2_outlined,
  NotebookSourceKind.web => Icons.language_rounded,
  NotebookSourceKind.text => Icons.notes_rounded,
};

/// The list of sources, each with a tick that decides whether the chat and
/// the studio read it. Opening one shows its text in the same pane.
class NotebookSourcesPanel extends StatelessWidget {
  const NotebookSourcesPanel({
    super.key,
    required this.notebook,
    required this.openId,
    required this.highlight,
    required this.onAdd,
    required this.onOpen,
    required this.onClose,
    required this.onSelect,
    required this.onRename,
    required this.onRemove,
  });

  final Notebook notebook;

  /// The source being read, or null for the list.
  final String? openId;

  /// The passage an answer pointed at, shown first and marked.
  final NotebookCitation? highlight;
  final VoidCallback onAdd;
  final ValueChanged<NotebookSource> onOpen;
  final VoidCallback onClose;

  /// Ticks one source, or all of them for a null source.
  final void Function(NotebookSource? source, bool selected) onSelect;
  final void Function(NotebookSource source, String title) onRename;
  final ValueChanged<NotebookSource> onRemove;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final open = notebook.sources.where((s) => s.id == openId).firstOrNull;
    if (open != null) {
      return NotebookPanel(
        title: open.title,
        leading: NotebookIconButton(
          icon: Icons.arrow_back_rounded,
          tooltip: t.notebookSources,
          onPressed: onClose,
        ),
        actions: [if (open.url != null) _openPage(t, open)],
        child: _SourceReader(
          key: ValueKey((open.id, highlight?.start, highlight?.quote)),
          source: open,
          highlight: highlight,
        ),
      );
    }
    return NotebookPanel(
      title: t.notebookSources,
      actions: [
        NotebookIconButton(
          icon: Icons.add_rounded,
          tooltip: t.notebookAddSources,
          size: 20,
          onPressed: onAdd,
        ),
      ],
      child: notebook.sources.isEmpty
          ? NotebookEmpty(
              icon: Icons.library_add_outlined,
              title: t.notebookStart,
              hint: t.notebookSourcesEmpty,
              action: FilledButton.tonal(
                onPressed: onAdd,
                child: Text(t.notebookAddSources),
              ),
            )
          : _list(context, t),
    );
  }

  Widget _openPage(L t, NotebookSource source) => NotebookIconButton(
    icon: Icons.open_in_new_rounded,
    tooltip: t.notebookOpenPage,
    onPressed: () => _launch(source),
  );

  static void _launch(NotebookSource source) {
    final uri = Uri.tryParse(source.url ?? '');
    if (uri == null ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return;
    }
    launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Widget _list(BuildContext context, L t) {
    final luma = context.luma;
    final selected = notebook.selectedSources.length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 12),
      children: [
        if (notebook.sources.length > 1)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    t.commonSelectAll,
                    style: TextStyle(color: luma.textSecondary, fontSize: 12.5),
                  ),
                ),
                Checkbox(
                  tristate: true,
                  value: selected == notebook.sources.length
                      ? true
                      : selected == 0
                      ? false
                      : null,
                  onChanged: (_) =>
                      onSelect(null, selected != notebook.sources.length),
                ),
              ],
            ),
          ),
        for (final source in notebook.sources)
          _SourceRow(
            key: ValueKey(source.id),
            source: source,
            onOpen: () => onOpen(source),
            onSelect: (on) => onSelect(source, on),
            onRename: () => _rename(context, source),
            onRemove: () => onRemove(source),
            onLaunch: source.url == null ? null : () => _launch(source),
          ),
      ],
    );
  }

  Future<void> _rename(BuildContext context, NotebookSource source) async {
    final name = await showDialog<String>(
      context: context,
      builder: (context) => _RenameDialog(title: source.title),
    );
    if (name != null && name.trim().isNotEmpty) onRename(source, name.trim());
  }
}

class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.title});
  final String title;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _name = TextEditingController(text: widget.title);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return AlertDialog(
      title: Text(t.commonRename),
      content: TextField(
        controller: _name,
        autofocus: true,
        onSubmitted: (value) => Navigator.pop(context, value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t.commonCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _name.text),
          child: Text(t.commonSave),
        ),
      ],
    );
  }
}

class _SourceRow extends StatelessWidget {
  const _SourceRow({
    super.key,
    required this.source,
    required this.onOpen,
    required this.onSelect,
    required this.onRename,
    required this.onRemove,
    required this.onLaunch,
  });

  final NotebookSource source;
  final VoidCallback onOpen;
  final ValueChanged<bool> onSelect;
  final VoidCallback onRename;
  final VoidCallback onRemove;
  final VoidCallback? onLaunch;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return InkWell(
      borderRadius: context.lumaDecor.buttonBorderRadius,
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 10),
        child: Row(
          children: [
            Icon(
              notebookSourceIcon(source.kind),
              size: 17,
              color: source.selected ? luma.accent : luma.textMuted,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                source.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: source.selected
                      ? luma.textPrimary
                      : luma.textSecondary,
                  fontSize: 13.5,
                  height: 1.25,
                ),
              ),
            ),
            PopupMenuButton<VoidCallback>(
              tooltip: t.commonMore,
              icon: const Icon(Icons.more_vert_rounded),
              iconSize: 17,
              iconColor: luma.textMuted,
              style: IconButton.styleFrom(
                minimumSize: const Size.square(32),
                padding: EdgeInsets.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onSelected: (action) => action(),
              itemBuilder: (context) => [
                PopupMenuItem(value: onRename, child: Text(t.commonRename)),
                if (onLaunch != null)
                  PopupMenuItem(
                    value: onLaunch,
                    child: Text(t.notebookOpenPage),
                  ),
                PopupMenuItem(
                  value: onRemove,
                  child: Text(
                    t.commonRemove,
                    style: TextStyle(color: luma.danger),
                  ),
                ),
              ],
            ),
            Checkbox(
              value: source.selected,
              semanticLabel: source.title,
              onChanged: (on) => onSelect(on == true),
            ),
          ],
        ),
      ),
    );
  }
}

/// A source's text in passages. The list starts at the highlighted one and
/// grows both ways from there, so a place deep inside a long book opens at
/// once without laying out everything before it.
class _SourceReader extends StatefulWidget {
  const _SourceReader({
    super.key,
    required this.source,
    required this.highlight,
  });

  final NotebookSource source;
  final NotebookCitation? highlight;

  @override
  State<_SourceReader> createState() => _SourceReaderState();
}

class _SourceReaderState extends State<_SourceReader> {
  static const _center = ValueKey('notebook-passage');

  late List<NotebookPassage> _passages;
  int? _marked;

  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void didUpdateWidget(_SourceReader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source.text != widget.source.text) _read();
  }

  void _read() {
    _passages = NotebookPassage.split(widget.source);
    _marked = null;
    final citation = widget.highlight;
    if (citation == null) return;
    // The source may have changed since it was cited: the words decide.
    final text = widget.source.text;
    final at =
        text.startsWith(citation.quote, citation.start.clamp(0, text.length))
        ? citation.start
        : text.indexOf(citation.quote);
    if (at < 0) return;
    final index = _passages.indexWhere((p) => p.end > at);
    if (index >= 0) _marked = index;
  }

  @override
  Widget build(BuildContext context) {
    final first = _marked ?? 0;
    return SelectionArea(
      child: CustomScrollView(
        center: _center,
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            sliver: SliverList.builder(
              itemCount: first,
              itemBuilder: (context, i) => _passage(context, first - 1 - i),
            ),
          ),
          SliverPadding(
            key: _center,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
            sliver: SliverList.builder(
              itemCount: _passages.length - first,
              itemBuilder: (context, i) => _passage(context, first + i),
            ),
          ),
        ],
      ),
    );
  }

  Widget _passage(BuildContext context, int index) {
    final luma = context.luma;
    final marked = index == _marked;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: marked ? const EdgeInsets.fromLTRB(10, 8, 10, 8) : null,
        decoration: marked
            ? BoxDecoration(
                color: luma.accentSubtle,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: luma.accent.withValues(alpha: 0.5)),
              )
            : null,
        child: Text(
          _passages[index].text,
          style: TextStyle(
            color: marked ? luma.textPrimary : luma.textSecondary,
            fontSize: 13.5,
            height: 1.5,
          ),
        ),
      ),
    );
  }
}
