import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../storage/storage_guard.dart';
import 'note_document.dart';
import 'note_page_setup.dart';

class Note {
  Note({
    required this.id,
    required this.title,
    required this.content,
    required this.updatedAt,
    this.rich,
    this.page,
    this.color,
  });

  final String id;
  String title;

  /// The note as plain text: what cards, the dashboard tile, the Assistant
  /// and older app versions read. When [rich] is set this is always its
  /// [NoteDocument.plainText].
  String content;

  /// The formatted body as Quill delta ops, or null for a note that was
  /// never opened in the editor.
  List<Map<String, Object?>>? rich;

  /// The paper the note is laid out on, or null for one made before notes
  /// had a page size (shown as [NotePageSetup]'s default, A4).
  NotePageSetup? page;

  /// The card's colour key from [kNoteColors], `none` once a colour was
  /// taken off again (so the removal syncs), or null if never coloured.
  String? color;
  DateTime updatedAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'content': content,
        'updatedAt': updatedAt.toIso8601String(),
        if (rich != null) 'rich': rich,
        if (page != null) 'page': page!.toJson(),
        if (color != null) 'color': color,
      };

  /// Reads a stored or synced note. If its plain text was edited somewhere
  /// that does not know about formatting, the edit is folded into [rich].
  factory Note.fromJson(Map<String, dynamic> json) {
    final content = json['content'] as String;
    final raw = json['rich'];
    final rich = raw is List ? _richFor(raw, content) : null;
    return Note(
      id: json['id'] as String,
      title: json['title'] as String,
      content: rich == null ? content : NoteDocument.plainText(rich),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
      rich: rich,
      page: json['page'] is Map ? NotePageSetup.fromJson(json['page']) : null,
      color: json['color'] is String ? json['color'] as String : null,
    );
  }

  static List<Map<String, Object?>> _richFor(
    List<Object?> raw,
    String content,
  ) => NoteDocument.plainText(raw) == content
      ? NoteDocument.normalize(raw)
      : NoteDocument.reconcile(raw, content);
}

class NotesRepository extends ChangeNotifier {
  /// Shared instance: the notes page and the sync engine must see the same
  /// in-memory list, so this is a singleton.
  factory NotesRepository() => instance;

  static final NotesRepository instance = NotesRepository._();

  NotesRepository._() {
    _load();
  }

  List<Note> _notes = [];
  List<Note> get notes => List.unmodifiable(_notes);

  File? _file;

  Future<File> _getFile() async {
    if (_file != null) return _file!;
    final dir = await getApplicationSupportDirectory();
    _file = File('${dir.path}/luma_notes.json');
    return _file!;
  }

  Future<void> _load() async {
    try {
      final file = await _getFile();
      if (await file.exists()) {
        final raw = await file.readAsString();
        final list = jsonDecode(raw) as List<dynamic>;
        _notes = list
            .map((e) => Note.fromJson(e as Map<String, dynamic>))
            .toList();
        _notes.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> _persist() async {
    try {
      final file = await _getFile();
      await file.writeAsString(jsonEncode(_notes.map((n) => n.toJson()).toList()));
    } catch (_) {}
  }

  Future<Note> create({
    String title = '',
    String content = '',
    NotePageSetup? page,
  }) async {
    final note = Note(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      title: title,
      content: content,
      updatedAt: DateTime.now(),
      page: page,
    );
    _notes.insert(0, note);
    notifyListeners();
    await _persist();
    StorageGuard.instance.scheduleRefresh();
    return note;
  }

  /// Updates a note and moves it to the top. Passing [rich] replaces the
  /// formatted body, and [content] follows from it. Passing only [content]
  /// to a formatted note keeps the formatting of every line that survived.
  Future<void> update(
    String id, {
    String? title,
    String? content,
    List<Map<String, Object?>>? rich,
    NotePageSetup? page,
  }) async {
    final idx = _notes.indexWhere((n) => n.id == id);
    if (idx == -1) return;
    final current = _notes[idx];
    var nextRich = current.rich;
    var nextContent = content ?? current.content;
    if (rich != null) {
      nextRich = NoteDocument.normalize(rich);
      nextContent = NoteDocument.plainText(nextRich);
    } else if (content != null && nextRich != null) {
      nextRich = NoteDocument.reconcile(nextRich, content);
      nextContent = NoteDocument.plainText(nextRich);
    }
    final updated = Note(
      id: id,
      title: title ?? current.title,
      content: nextContent,
      updatedAt: DateTime.now(),
      rich: nextRich,
      page: page ?? current.page,
      color: current.color,
    );
    _notes.removeAt(idx);
    _notes.insert(0, updated);
    notifyListeners();
    await _persist();
  }

  /// Adds notes brought over from another app and returns how many were new.
  /// One that is already here keeps any change made to it in luma.
  Future<int> addImported(List<Note> imported) async {
    final known = {for (final note in _notes) note.id};
    final added = [
      for (final note in imported)
        if (known.add(note.id)) note,
    ];
    if (added.isEmpty) return 0;
    _notes = [..._notes, ...added]
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    notifyListeners();
    await _persist();
    StorageGuard.instance.scheduleRefresh();
    return added.length;
  }

  /// Colours a note's card ([color] null takes the colour off) without
  /// moving it to the top: a colour is not an edit.
  Future<void> setColor(String id, String? color) async {
    final idx = _notes.indexWhere((n) => n.id == id);
    if (idx == -1) return;
    _notes[idx].color = color ?? 'none';
    notifyListeners();
    await _persist();
  }

  Future<void> delete(String id) async {
    _notes.removeWhere((n) => n.id == id);
    notifyListeners();
    await _persist();
  }

  /// Removes every note whose title and content are both blank (or only
  /// whitespace). Called on app close so abandoned empty notes don't linger.
  Future<void> purgeEmpty() async {
    final before = _notes.length;
    _notes.removeWhere(
      (n) => n.title.trim().isEmpty && n.content.trim().isEmpty,
    );
    if (_notes.length == before) return;
    notifyListeners();
    await _persist();
  }

  // ---- Sync support ---------------------------------------------------------

  /// Snapshots all notes as a JSON-encodable list.
  Future<Object?> exportData() async =>
      _notes.map((n) => n.toJson()).toList();

  /// Replaces all notes with a previously exported snapshot. A note that
  /// arrives without formatting or a page size (an older app version
  /// re-exported it) keeps what this device already had for it.
  Future<void> importData(Object? data) async {
    if (data is! List) throw const FormatException('Invalid notes snapshot.');
    final local = {for (final n in _notes) n.id: n};
    _notes = data.map((e) {
      final json = e as Map<String, dynamic>;
      final known = local[json['id']];
      return Note.fromJson({
        ...json,
        if (json['rich'] == null && known?.rich != null) 'rich': known!.rich,
        if (json['page'] == null && known?.page != null)
          'page': known!.page!.toJson(),
        if (json['color'] == null && known?.color != null)
          'color': known!.color,
      });
    }).toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    notifyListeners();
    await _persist();
  }
}
