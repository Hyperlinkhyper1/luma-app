import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../theme/luma_theme.dart';
import '../../chat/widgets/assistant_drop_zone.dart';
import '../notes_repository.dart';
import 'notebook_add_sources.dart';
import 'notebook_ai.dart';
import 'notebook_chat_panel.dart';
import 'notebook_models.dart';
import 'notebook_sources_panel.dart';
import 'notebook_studio_panel.dart';
import 'notebook_widgets.dart';
import 'notebooks_repository.dart';

enum _Pane { sources, chat, studio }

/// An open notebook: its sources on the left, a chat that answers from them
/// in the middle, and the studio on the right. Where three panes don't fit,
/// they take turns. Shown in place of the notes board, like the note editor.
class NotebookPage extends StatefulWidget {
  const NotebookPage({
    super.key,
    required this.notebookId,
    required this.repository,
    required this.ai,
    required this.onClose,
    this.addSources = false,
  });

  final String notebookId;
  final NotebooksRepository repository;

  /// Null when AI is switched off in Settings.
  final NotebookAi? ai;
  final VoidCallback onClose;

  /// Opens the source picker straight away, for a new notebook.
  final bool addSources;

  @override
  State<NotebookPage> createState() => _NotebookPageState();
}

class _NotebookPageState extends State<NotebookPage>
    with WidgetsBindingObserver {
  static const _gap = 12.0;

  /// Keeps a pane's state, like a quiz under way, when the layout changes.
  final _studioKey = GlobalKey();
  final _chatKey = GlobalKey();
  final _input = TextEditingController();
  late final _title = TextEditingController(text: _notebook?.title ?? '');
  final _titleFocus = FocusNode();
  Timer? _titleSave;

  _Pane _pane = _Pane.chat;
  String? _sourceId;
  NotebookCitation? _highlight;
  String? _outputId;
  bool _studioExpanded = false;

  NotebooksRepository get _repo => widget.repository;
  Notebook? get _notebook => _repo.byId(widget.notebookId);
  NotebookSession get _session => NotebookSession.of(widget.notebookId);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _repo.addListener(_onRepository);
    _titleFocus.addListener(_onTitleFocus);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _repo.refreshNoteSources(widget.notebookId, NotesRepository().notes);
      if (widget.addSources) _addSources();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _repo.removeListener(_onRepository);
    _saveTitle();
    _titleFocus.dispose();
    _title.dispose();
    _input.dispose();
    super.dispose();
  }

  @override
  Future<bool> didPopRoute() async {
    if (ModalRoute.of(context)?.isCurrent == false) return false;
    if (!Visibility.of(context)) return false;
    if (_outputId != null && (_studioExpanded || _pane == _Pane.studio)) {
      _closeOutput();
    } else if (_sourceId != null && _pane == _Pane.sources) {
      _closeSource();
    } else {
      _leave();
    }
    return true;
  }

  void _onRepository() {
    if (!mounted) return;
    final title = _notebook?.title;
    // The overview may have named the notebook.
    if (title != null && !_titleFocus.hasFocus && title != _title.text) {
      _title.text = title;
    }
    setState(() {});
  }

  void _onTitleFocus() {
    if (!_titleFocus.hasFocus) _saveTitle();
  }

  void _titleChanged(String _) {
    _titleSave?.cancel();
    _titleSave = Timer(const Duration(milliseconds: 600), _saveTitle);
  }

  /// Saves the title first: a notebook with only a title is not empty.
  void _leave() {
    _saveTitle();
    widget.onClose();
  }

  void _saveTitle() {
    _titleSave?.cancel();
    _titleSave = null;
    final notebook = _notebook;
    final title = _title.text.trim();
    if (notebook == null || notebook.title == title) return;
    _repo.edit(notebook.id, (n) => n.copyWith(title: title));
  }

  Future<void> _addSources() => showDialog<void>(
    context: context,
    builder: (_) => NotebookAddSourcesDialog(
      notebookId: widget.notebookId,
      repository: _repo,
      filesAllowed: _filesAllowed,
    ),
  );

  bool get _filesAllowed => widget.ai?.service.filesAllowed ?? true;

  Future<void> _dropped(List<File> files) async {
    final t = L.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final problems = await addNotebookFiles(t, _repo, widget.notebookId, files);
    if (problems.isNotEmpty) {
      messenger.showSnackBar(SnackBar(content: Text(problems.join('\n'))));
    }
  }

  void _openSource(NotebookSource source) => setState(() {
    _sourceId = source.id;
    _highlight = null;
  });

  void _closeSource() => setState(() {
    _sourceId = null;
    _highlight = null;
  });

  void _closeOutput() => setState(() {
    _outputId = null;
    _studioExpanded = false;
  });

  void _openCitation(NotebookCitation citation) {
    final known = _notebook?.sources.any((s) => s.id == citation.sourceId);
    if (known != true) {
      final t = L.of(context);
      showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(citation.sourceTitle),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText(citation.quote),
                  const SizedBox(height: 12),
                  Text(
                    t.notebookSourceGone,
                    style: TextStyle(color: context.luma.textMuted),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(t.commonClose),
            ),
          ],
        ),
      );
      return;
    }
    setState(() {
      _sourceId = citation.sourceId;
      _highlight = citation;
      _studioExpanded = false;
      _pane = _Pane.sources;
    });
  }

  Future<void> _delete() async {
    final notebook = _notebook;
    if (notebook == null) return;
    if (!await confirmNotebookDelete(context, notebook) || !mounted) return;
    widget.onClose();
    _repo.delete(notebook.id);
  }

  @override
  Widget build(BuildContext context) {
    final notebook = _notebook;
    if (notebook == null) return const SizedBox.shrink();
    final t = L.of(context);
    return AssistantDropZone(
      enabled: _filesAllowed && Visibility.of(context),
      title: t.notebookDropTitle,
      hint: t.notebookUploadHint,
      onFiles: _dropped,
      child: ColoredBox(
        color: context.luma.background,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 980;
            final pad = constraints.maxWidth < 600 ? 10.0 : 16.0;
            return Padding(
              padding: EdgeInsets.fromLTRB(pad, 10, pad, pad),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _header(notebook, t),
                  const SizedBox(height: 10),
                  if (!wide) ...[_paneSwitch(t), const SizedBox(height: 10)],
                  Expanded(
                    child: wide
                        ? _panes(notebook, constraints.maxWidth - 2 * pad)
                        : switch (_pane) {
                            _Pane.sources => _sources(notebook),
                            _Pane.chat => _chat(notebook),
                            _Pane.studio => _studio(notebook, wide: false),
                          },
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _panes(Notebook notebook, double width) {
    if (_studioExpanded && _outputId != null) {
      return _studio(notebook, wide: true);
    }
    // The chat keeps a readable width; what is being read gets more room
    // than a plain list.
    final spare = width - 2 * _gap - 380;
    var left = _sourceId == null ? 280.0 : 400.0;
    var right = _outputId == null ? 300.0 : 460.0;
    if (left + right > spare) {
      final most = math.max(0.0, spare - 270);
      if (_outputId != null && _sourceId == null) {
        left = 250;
        right = math.min(right, math.max(270, spare - left));
      } else {
        right = 270;
        left = math.min(left, math.max(250, most));
      }
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Sized(width: left, child: _sources(notebook)),
        const SizedBox(width: _gap),
        Expanded(child: _chat(notebook)),
        const SizedBox(width: _gap),
        _Sized(width: right, child: _studio(notebook, wide: true)),
      ],
    );
  }

  Widget _header(Notebook notebook, L t) {
    final luma = context.luma;
    return Row(
      children: [
        NotebookIconButton(
          icon: Icons.arrow_back_rounded,
          tooltip: t.notesBackTooltip,
          size: 20,
          onPressed: _leave,
        ),
        const SizedBox(width: 4),
        Tooltip(
          message: t.notebookCover,
          child: InkWell(
            borderRadius: context.lumaDecor.buttonBorderRadius,
            onTap: () => showNotebookCoverDialog(
              context,
              notebook: notebook,
              onChanged: (icon, color) => _repo.edit(
                notebook.id,
                (n) => n.copyWith(icon: icon, color: color),
              ),
            ),
            child: NotebookBadge(notebook: notebook),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: TextField(
            controller: _title,
            focusNode: _titleFocus,
            onChanged: _titleChanged,
            onSubmitted: (_) => _saveTitle(),
            maxLines: 1,
            style: Theme.of(context).textTheme.titleLarge,
            decoration: InputDecoration(
              hintText: t.notebookUntitled,
              hintStyle: TextStyle(color: luma.textSecondary),
              border: InputBorder.none,
              filled: false,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 8),
            ),
          ),
        ),
        NotebookIconButton(
          icon: Icons.delete_outline_rounded,
          tooltip: t.notebookDelete,
          size: 19,
          onPressed: _delete,
        ),
      ],
    );
  }

  Widget _paneSwitch(L t) => SegmentedButton<_Pane>(
    showSelectedIcon: false,
    style: const ButtonStyle(
      visualDensity: VisualDensity.compact,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
    segments: [
      ButtonSegment(value: _Pane.sources, label: Text(t.notebookSources)),
      ButtonSegment(value: _Pane.chat, label: Text(t.notebookChat)),
      ButtonSegment(value: _Pane.studio, label: Text(t.notebookStudio)),
    ],
    selected: {_pane},
    onSelectionChanged: (picked) => setState(() => _pane = picked.single),
  );

  Widget _sources(Notebook notebook) => NotebookSourcesPanel(
    notebook: notebook,
    openId: _sourceId,
    highlight: _highlight,
    onAdd: _addSources,
    onOpen: _openSource,
    onClose: _closeSource,
    onSelect: (source, selected) => _repo.edit(
      notebook.id,
      (n) => n.copyWith(
        sources: [
          for (final s in n.sources)
            source == null || s.id == source.id
                ? s.copyWith(selected: selected)
                : s,
        ],
      ),
    ),
    onRename: (source, title) => _repo.editSource(
      notebook.id,
      source.id,
      (s) => s.copyWith(title: title),
    ),
    onRemove: (source) => _repo.removeSource(notebook.id, source.id),
  );

  Widget _chat(Notebook notebook) => NotebookChatPanel(
    key: _chatKey,
    notebook: notebook,
    session: _session,
    ai: widget.ai,
    input: _input,
    onAddSources: _addSources,
    onCitation: _openCitation,
  );

  Widget _studio(Notebook notebook, {required bool wide}) =>
      NotebookStudioPanel(
        key: _studioKey,
        notebook: notebook,
        session: _session,
        ai: widget.ai,
        openId: _outputId,
        expanded: _studioExpanded,
        onExpand: wide
            ? () => setState(() => _studioExpanded = !_studioExpanded)
            : null,
        onOpen: (output) => setState(() => _outputId = output.id),
        onClose: _closeOutput,
        onDelete: (output) => _repo.edit(
          notebook.id,
          (n) => n.copyWith(
            outputs: [
              for (final o in n.outputs)
                if (o.id != output.id) o,
            ],
          ),
        ),
        onCitation: _openCitation,
      );
}

class _Sized extends StatelessWidget {
  const _Sized({required this.width, required this.child});

  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180),
    curve: Curves.easeOutCubic,
    width: width,
    child: child,
  );
}
