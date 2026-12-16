import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';

import '../../../notes/notes_repository.dart';

/// Reads Google Keep notes out of a Google Takeout export: the `.zip` as
/// Google sends it, or single notes from its Keep folder (`.json`).
///
/// Google has no Keep API for personal accounts, so an export is the only
/// way its notes can come over. Notes in the bin are left there.
Future<List<Note>> readKeepExport(List<String> paths) => Isolate.run(() {
  final notes = <String, Note>{};
  void add(List<int> bytes) {
    final note = keepNoteOf(bytes);
    if (note != null) notes[note.id] = note;
  }

  for (final path in paths) {
    if (path.toLowerCase().endsWith('.zip')) {
      final input = InputFileStream(path);
      try {
        for (final file in ZipDecoder().decodeStream(input)) {
          if (file.isFile &&
              file.name.toLowerCase().endsWith('.json') &&
              file.size < _maxNoteBytes) {
            add(file.content);
          }
        }
      } finally {
        input.closeSync();
      }
    } else {
      final file = File(path);
      if (file.lengthSync() < _maxNoteBytes) add(file.readAsBytesSync());
    }
  }
  return notes.values.toList()
    ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
});

const _maxNoteBytes = 5 * 1024 * 1024;

/// One Keep note, or null when [bytes] hold something else. Takeout's other
/// products have JSON files too, so the shape decides, not the folder, whose
/// name Google translates.
Note? keepNoteOf(List<int> bytes) {
  final Object? json;
  try {
    json = jsonDecode(utf8.decode(bytes));
  } on FormatException {
    return null;
  }
  if (json is! Map || json['isTrashed'] == true) return null;
  final edited = json['userEditedTimestampUsec'];
  final text = json['textContent'];
  final list = json['listContent'];
  if (edited is! num || (text is! String && list is! List)) return null;
  final content = [
    if (text is String && text.trim().isNotEmpty) text.trim(),
    if (list is List)
      for (final item in list.whereType<Map<dynamic, dynamic>>())
        '${item['isChecked'] == true ? '☑' : '☐'} ${item['text'] ?? ''}',
  ].join('\n');
  final title = json['title'];
  if (content.isEmpty && (title is! String || title.trim().isEmpty)) {
    return null;
  }
  final created = json['createdTimestampUsec'];
  return Note(
    id: 'keep-${(created is num ? created : edited).toInt()}',
    title: title is String ? title.trim() : '',
    content: content,
    updatedAt: DateTime.fromMicrosecondsSinceEpoch(edited.toInt()),
  );
}
