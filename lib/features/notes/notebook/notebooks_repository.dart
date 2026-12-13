import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../../storage/storage_guard.dart';
import '../note_colors.dart';
import '../note_document.dart';
import '../note_markdown.dart';
import '../notes_repository.dart';
import 'notebook_models.dart';

/// The user's notebooks, in one JSON file next to the notes.
class NotebooksRepository extends ChangeNotifier {
  NotebooksRepository({Future<File> Function()? file})
    : _locate = file ?? _defaultFile {
    ready = _load();
  }

  /// Shared instance: the notes page and the sync engine must see the same
  /// in-memory list.
  static final NotebooksRepository instance = NotebooksRepository();

  static Future<File> _defaultFile() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/luma_notebooks.json');
  }

  final Future<File> Function() _locate;

  /// Completes once the stored notebooks are in memory.
  late final Future<void> ready;

  List<Notebook> _notebooks = const [];

  /// When a notebook was deleted, so a synced copy does not bring it back.
  Map<String, DateTime> _deleted = {};
  Future<void> _writing = Future.value();
  int _lastId = 0;

  /// Last edited first.
  List<Notebook> get notebooks => List.unmodifiable(_notebooks);

  Notebook? byId(String? id) => _notebooks.where((n) => n.id == id).firstOrNull;

  /// An id no other notebook, source or output of this run has.
  String newId() {
    final now = DateTime.now().microsecondsSinceEpoch;
    _lastId = now > _lastId ? now : _lastId + 1;
    return '$_lastId';
  }

  Future<void> _load() async {
    File? file;
    try {
      file = await _locate();
      if (!await file.exists()) return;
      _merge(jsonDecode(await file.readAsString()));
      notifyListeners();
    } catch (_) {
      // A file that cannot be read is set aside rather than written over.
      try {
        if (file != null) await file.copy('${file.path}.unreadable');
      } catch (_) {}
    }
  }

  /// Writes to a second file first, so a crash halfway never costs the
  /// notebooks. Saves run one after another, each with the latest state.
  Future<void> _persist() => _writing = _writing.then((_) async {
    try {
      await ready;
      final file = await _locate();
      final next = File('${file.path}.tmp');
      await next.writeAsString(jsonEncode(_snapshot()), flush: true);
      await next.rename(file.path);
    } catch (_) {}
  });

  static List<Notebook> _sorted(Iterable<Notebook> notebooks) =>
      notebooks.toList()..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

  Notebook create() {
    final now = DateTime.now();
    final colors = kNoteColors.keys.toList();
    final notebook = Notebook(
      id: newId(),
      createdAt: now,
      updatedAt: now,
      color: colors[now.millisecondsSinceEpoch % colors.length],
    );
    _notebooks = [notebook, ..._notebooks];
    notifyListeners();
    unawaited(_persist());
    return notebook;
  }

  /// Applies [change] to a notebook and moves it to the front. Does nothing
  /// when the notebook is gone, so a reply that arrives late is harmless.
  Future<void> edit(String id, Notebook Function(Notebook) change) async {
    if (byId(id) == null) return;
    _notebooks = _sorted([
      for (final n in _notebooks)
        n.id == id ? change(n).copyWith(updatedAt: DateTime.now()) : n,
    ]);
    notifyListeners();
    await _persist();
  }

  Future<void> addSources(String id, List<NotebookSource> sources) async {
    if (sources.isEmpty) return;
    await edit(id, (n) => n.copyWith(sources: [...n.sources, ...sources]));
    StorageGuard.instance.scheduleRefresh();
  }

  Future<void> editSource(
    String id,
    String sourceId,
    NotebookSource Function(NotebookSource) change,
  ) => edit(
    id,
    (n) => n.copyWith(
      sources: [for (final s in n.sources) s.id == sourceId ? change(s) : s],
    ),
  );

  Future<void> removeSource(String id, String sourceId) => edit(
    id,
    (n) => n.copyWith(
      sources: [
        for (final s in n.sources)
          if (s.id != sourceId) s,
      ],
    ),
  );

  /// Brings sources that follow a note up to date with what it says now.
  Future<void> refreshNoteSources(String id, List<Note> notes) async {
    final notebook = byId(id);
    if (notebook == null) return;
    final texts = {
      for (final source in notebook.sources)
        for (final note in notes)
          if (note.id == source.noteId) source.id: notebookTextOfNote(note),
    }..removeWhere((_, text) => text.isEmpty);
    if (!notebook.sources.any((s) => (texts[s.id] ?? s.text) != s.text)) return;
    await edit(
      id,
      (n) => n.copyWith(
        sources: [for (final s in n.sources) s.copyWith(text: texts[s.id])],
      ),
    );
  }

  Future<void> delete(String id) async {
    if (byId(id) == null) return;
    _notebooks = [
      for (final n in _notebooks)
        if (n.id != id) n,
    ];
    _deleted[id] = DateTime.now();
    notifyListeners();
    await _persist();
  }

  /// Removes notebooks nothing was ever put in.
  Future<void> purgeEmpty() async {
    for (final n in _notebooks) {
      if (n.isBlank) await delete(n.id);
    }
  }

  // ---- Sync support ---------------------------------------------------------

  /// Ordered by id, so two devices holding the same notebooks export the
  /// same bytes.
  Map<String, Object?> _snapshot() {
    final ordered = [..._notebooks]..sort((a, b) => a.id.compareTo(b.id));
    final gone = _deleted.keys.toList()..sort();
    return {
      'notebooks': [for (final n in ordered) n.toJson()],
      'deleted': {for (final id in gone) id: _deleted[id]!.toIso8601String()},
    };
  }

  Future<Object?> exportData() async {
    await ready;
    return _snapshot();
  }

  /// Merges a snapshot notebook by notebook: the newest edit of each wins,
  /// and one deleted after its last edit stays deleted.
  Future<void> importData(Object? data) async {
    await ready;
    _merge(data);
    notifyListeners();
    await _persist();
  }

  void _merge(Object? data) {
    if (data is! Map || data['notebooks'] is! List) {
      throw const FormatException('Invalid notebooks snapshot.');
    }
    final merged = {for (final n in _notebooks) n.id: n};
    for (final raw in data['notebooks'] as List) {
      final n = Notebook.fromJson((raw as Map).cast());
      final local = merged[n.id];
      if (local == null || n.updatedAt.isAfter(local.updatedAt)) {
        merged[n.id] = n;
      }
    }
    final deleted = {..._deleted};
    if (data['deleted'] case final Map<Object?, Object?> raw) {
      for (final MapEntry(:key, :value) in raw.entries) {
        final at = DateTime.tryParse('$value');
        final known = deleted['$key'];
        if (at != null && (known == null || at.isAfter(known))) {
          deleted['$key'] = at;
        }
      }
    }
    merged.removeWhere((id, n) {
      final at = deleted[id];
      return at != null && !n.updatedAt.isAfter(at);
    });
    deleted.removeWhere((id, _) => merged.containsKey(id));
    _deleted = deleted;
    _notebooks = _sorted(merged.values);
  }
}

/// A note as source text: its Markdown, so headings, lists and tables keep
/// their shape. Pictures read `[image]`.
String notebookTextOfNote(Note note) => NoteMarkdown.fromLines(
  NoteDocument.linesOf(rich: note.rich, content: note.content),
).trim();
