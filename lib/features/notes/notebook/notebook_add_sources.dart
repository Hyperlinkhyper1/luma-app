import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../../../l10n/app_localizations.dart';
import '../../../theme/luma_theme.dart';
import '../notes_repository.dart';
import 'notebook_import.dart';
import 'notebook_models.dart';
import 'notebook_widgets.dart';
import 'notebooks_repository.dart';

const kMaxNotebookSources = 50;

String notebookProblemText(L t, NotebookImportProblem problem) =>
    switch (problem) {
      NotebookImportProblem.unsupported => t.notebookProblemUnsupported,
      NotebookImportProblem.tooLarge => t.notebookProblemTooLarge,
      NotebookImportProblem.empty => t.notebookProblemEmpty,
      NotebookImportProblem.unreadable => t.notebookProblemUnreadable,
      NotebookImportProblem.badAddress => t.notebookProblemBadAddress,
      NotebookImportProblem.unreachable => t.notebookProblemUnreachable,
    };

/// Reads [files] into a notebook and returns what there is to say about the
/// ones that did not make it, or not completely.
Future<List<String>> addNotebookFiles(
  L t,
  NotebooksRepository repository,
  String notebookId,
  List<File> files,
) async {
  final problems = <String>[];
  for (final file in files) {
    final name = p.basename(file.path);
    final count = repository.byId(notebookId)?.sources.length ?? 0;
    if (count >= kMaxNotebookSources) {
      problems.add(t.notebookSourceLimit(kMaxNotebookSources));
      break;
    }
    try {
      final read = await NotebookImporter.file(file);
      if (read.text.length >= NotebookImporter.maxChars) {
        problems.add(t.notebookSourceCut(name));
      }
      repository.addSources(notebookId, [
        NotebookSource(
          id: repository.newId(),
          kind: NotebookSourceKind.file,
          title: read.title.isEmpty ? name : read.title,
          text: read.text,
          addedAt: DateTime.now(),
        ),
      ]);
    } on NotebookImportException catch (e) {
      problems.add('$name: ${notebookProblemText(t, e.problem)}');
    }
  }
  return problems;
}

enum _Step { choose, notes, website, paste }

/// Where a notebook's sources come from: files, the user's own notes, a web
/// page, or pasted text.
class NotebookAddSourcesDialog extends StatefulWidget {
  const NotebookAddSourcesDialog({
    super.key,
    required this.notebookId,
    required this.repository,
    required this.filesAllowed,
  });

  final String notebookId;
  final NotebooksRepository repository;

  /// Reading files is part of the plans whose Assistant takes files.
  final bool filesAllowed;

  @override
  State<NotebookAddSourcesDialog> createState() =>
      _NotebookAddSourcesDialogState();
}

class _NotebookAddSourcesDialogState extends State<NotebookAddSourcesDialog> {
  final _address = TextEditingController();
  final _title = TextEditingController();
  final _text = TextEditingController();
  final _picked = <String>{};
  _Step _step = _Step.choose;
  bool _busy = false;
  List<String> _problems = const [];

  @override
  void dispose() {
    _address.dispose();
    _title.dispose();
    _text.dispose();
    super.dispose();
  }

  Set<String?> get _usedNotes => {
    for (final s
        in widget.repository.byId(widget.notebookId)?.sources ??
            const <NotebookSource>[])
      s.noteId,
  };

  int get _room =>
      kMaxNotebookSources -
      (widget.repository.byId(widget.notebookId)?.sources.length ?? 0);

  void _go(_Step step) => setState(() {
    _step = step;
    _problems = const [];
  });

  /// Runs [work], which returns the problems to show, and closes the dialog
  /// when there are none.
  Future<void> _run(Future<List<String>> Function() work) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _problems = const [];
    });
    final problems = await work();
    if (!mounted) return;
    if (problems.isEmpty) {
      Navigator.pop(context);
    } else {
      setState(() {
        _busy = false;
        _problems = problems;
      });
    }
  }

  Future<void> _upload() async {
    final t = L.of(context);
    final picked = await FilePicker.pickFiles(
      allowMultiple: true,
      type: FileType.custom,
      allowedExtensions: NotebookImporter.extensions,
    );
    if (picked == null || !mounted) return;
    await _run(
      () => addNotebookFiles(t, widget.repository, widget.notebookId, [
        for (final file in picked.files)
          if (file.path != null) File(file.path!),
      ]),
    );
  }

  Future<void> _addPage() async {
    final t = L.of(context);
    final address = NotebookImporter.parseAddress(_address.text);
    if (address == null) {
      setState(() => _problems = [t.notebookProblemBadAddress]);
      return;
    }
    await _run(() async {
      if (_room <= 0) return [t.notebookSourceLimit(kMaxNotebookSources)];
      try {
        final read = await NotebookImporter.page(address);
        widget.repository.addSources(widget.notebookId, [
          NotebookSource(
            id: widget.repository.newId(),
            kind: NotebookSourceKind.web,
            title: read.title,
            text: read.text,
            addedAt: DateTime.now(),
            url: '$address',
          ),
        ]);
        return const [];
      } on NotebookImportException catch (e) {
        return [notebookProblemText(t, e.problem)];
      }
    });
  }

  Future<void> _addText() async {
    final t = L.of(context);
    final text = NotebookImporter.tidy(_text.text);
    if (text.isEmpty) return;
    final firstLine = text.split('\n').first.replaceFirst(RegExp(r'^#+ '), '');
    final title = _title.text.trim();
    await _run(() async {
      if (_room <= 0) return [t.notebookSourceLimit(kMaxNotebookSources)];
      widget.repository.addSources(widget.notebookId, [
        NotebookSource(
          id: widget.repository.newId(),
          kind: NotebookSourceKind.text,
          title: title.isNotEmpty
              ? title
              : firstLine.length > 60
              ? '${firstLine.substring(0, 60)}…'
              : firstLine,
          text: text,
          addedAt: DateTime.now(),
        ),
      ]);
      return const [];
    });
  }

  Future<void> _addNotes() async {
    final t = L.of(context);
    final notes = [
      for (final note in NotesRepository().notes)
        if (_picked.contains(note.id)) note,
    ];
    await _run(() async {
      if (notes.length > _room) {
        return [t.notebookSourceLimit(kMaxNotebookSources)];
      }
      widget.repository.addSources(widget.notebookId, [
        for (final note in notes)
          NotebookSource(
            id: widget.repository.newId(),
            kind: NotebookSourceKind.note,
            title: _noteTitle(t, note),
            text: notebookTextOfNote(note),
            addedAt: DateTime.now(),
            noteId: note.id,
          ),
      ]);
      return const [];
    });
  }

  static String _noteTitle(L t, Note note) {
    if (note.title.trim().isNotEmpty) return note.title.trim();
    final line = note.content
        .split('\n')
        .map((l) => l.trim())
        .firstWhere((l) => l.isNotEmpty, orElse: () => t.commonUntitled);
    return line.length > 60 ? '${line.substring(0, 60)}…' : line;
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final submit = switch (_step) {
      _Step.choose => null,
      _Step.notes => _picked.isEmpty ? null : _addNotes,
      _Step.website => _addPage,
      _Step.paste => _addText,
    };
    return AlertDialog(
      title: Row(
        children: [
          if (_step != _Step.choose)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 6),
              child: NotebookIconButton(
                icon: Icons.arrow_back_rounded,
                tooltip: t.commonBack,
                onPressed: _busy ? null : () => _go(_Step.choose),
              ),
            ),
          Expanded(
            child: Text(switch (_step) {
              _Step.choose => t.notebookAddSources,
              _Step.notes => t.notebookFromNotes,
              _Step.website => t.notebookWebsite,
              _Step.paste => t.notebookPaste,
            }),
          ),
        ],
      ),
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: switch (_step) {
                _Step.choose => _choices(luma, t),
                _Step.notes => _notes(luma, t),
                _Step.website => TextField(
                  controller: _address,
                  autofocus: true,
                  enabled: !_busy,
                  keyboardType: TextInputType.url,
                  decoration: InputDecoration(
                    labelText: t.notebookWebsiteAddress,
                    hintText: 'https://',
                  ),
                  onSubmitted: (_) => _addPage(),
                ),
                _Step.paste => SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: _title,
                        enabled: !_busy,
                        decoration: InputDecoration(
                          labelText: '${t.commonTitle} (${t.commonOptional})',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _text,
                        autofocus: true,
                        enabled: !_busy,
                        minLines: 8,
                        maxLines: 14,
                        decoration: InputDecoration(
                          hintText: t.notebookPasteHint,
                        ),
                      ),
                    ],
                  ),
                ),
              },
            ),
            for (final problem in _problems)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: NotebookProblem(message: problem),
              ),
            if (_busy)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Row(
                  children: [
                    const SizedBox.square(
                      dimension: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      t.notebookReading,
                      style: TextStyle(color: luma.textSecondary, fontSize: 13),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            _step == _Step.choose || _busy ? t.commonClose : t.commonCancel,
          ),
        ),
        if (_step != _Step.choose)
          FilledButton(
            onPressed: _busy ? null : submit,
            child: Text(t.commonAdd),
          ),
      ],
    );
  }

  Widget _choices(LumaPalette luma, L t) {
    final choices = [
      (
        Icons.upload_file_outlined,
        'blue',
        t.notebookUpload,
        widget.filesAllowed ? t.notebookUploadHint : t.notebookFilesPlan,
        widget.filesAllowed ? _upload : null,
      ),
      (
        Icons.sticky_note_2_outlined,
        'purple',
        t.notebookFromNotes,
        t.notebookFromNotesHint,
        () => _go(_Step.notes),
      ),
      (
        Icons.language_rounded,
        'green',
        t.notebookWebsite,
        t.notebookWebsiteHint,
        () => _go(_Step.website),
      ),
      (
        Icons.content_paste_rounded,
        'orange',
        t.notebookPaste,
        t.notebookPasteChoiceHint,
        () => _go(_Step.paste),
      ),
    ];
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(t.notebookAddSourcesHint),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth < 420 ? 1 : 2;
              final width =
                  (constraints.maxWidth - 10 * (columns - 1)) / columns;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final (icon, color, title, hint, onTap) in choices)
                    SizedBox(
                      width: width,
                      child: _Choice(
                        icon: icon,
                        color: color,
                        title: title,
                        hint: hint,
                        onTap: _busy ? null : onTap,
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _notes(LumaPalette luma, L t) {
    final used = _usedNotes;
    final notes = [
      for (final note in NotesRepository().notes)
        if (note.content.trim().isNotEmpty && !used.contains(note.id)) note,
    ];
    if (notes.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Text(t.notebookNoNotes, textAlign: TextAlign.center),
      );
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 380),
      child: Material(
        type: MaterialType.transparency,
        child: ListView.builder(
          shrinkWrap: true,
          itemCount: notes.length,
          itemBuilder: (context, i) {
            final note = notes[i];
            return CheckboxListTile(
              value: _picked.contains(note.id),
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 6),
              controlAffinity: ListTileControlAffinity.leading,
              onChanged: _busy
                  ? null
                  : (on) => setState(
                      () => on == true
                          ? _picked.add(note.id)
                          : _picked.remove(note.id),
                    ),
              title: Text(
                _noteTitle(t, note),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                note.content.trim().replaceAll(RegExp(r'\s+'), ' '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: luma.textMuted, fontSize: 12),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.icon,
    required this.color,
    required this.title,
    required this.hint,
    required this.onTap,
  });

  final IconData icon;
  final String color;
  final String title;
  final String hint;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final decor = context.lumaDecor;
    return Opacity(
      opacity: onTap == null ? 0.55 : 1,
      child: Material(
        color: luma.background,
        shape: decor.cardShape(
          side: BorderSide(color: luma.border, width: decor.borderWidth),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 78),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  NotebookTile(icon: icon, color: color),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            color: luma.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          hint,
                          style: TextStyle(
                            color: luma.textSecondary,
                            fontSize: 12,
                            height: 1.3,
                          ),
                        ),
                      ],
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
