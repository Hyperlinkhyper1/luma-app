import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

/// The Office file inside a document test's page. The server stores the file
/// as base64 in `<script id="luma-document">` (`renderDocumentPage` in
/// `server/lib/document_benchmarks.dart`).
///
/// Returns null when [page] carries no [extension] file.
Uint8List? documentInPage(String page, String extension) {
  final start = page.indexOf(
    'id="luma-document" data-ext="$extension">',
  );
  if (start < 0) return null;
  final from = page.indexOf('>', start) + 1;
  final to = page.indexOf('</script>', from);
  if (to < 0) return null;
  try {
    final bytes = base64.decode(page.substring(from, to).trim());
    final zip = bytes.length > 4 && bytes[0] == 0x50 && bytes[1] == 0x4b;
    return zip ? bytes : null;
  } on FormatException {
    return null;
  }
}

/// Writes the Office file inside the downloaded [scene] next to it, so
/// another app can open it. Null when the scene carries none.
Future<File?> extractDocument(File scene, String extension) async {
  final path = scene.path.replaceFirst(RegExp(r'\.html$'), '.$extension');
  final bytes = await compute(_read, (path: scene.path, ext: extension));
  if (bytes == null) return null;
  final file = File(path);
  // Office locks a file it has open; the copy it shows is already this one.
  if (await file.exists() &&
      listEquals(await file.readAsBytes(), bytes)) {
    return file;
  }
  return file.writeAsBytes(bytes, flush: true);
}

Uint8List? _read(({String path, String ext}) from) => documentInPage(
  utf8.decode(File(from.path).readAsBytesSync(), allowMalformed: true),
  from.ext,
);

/// The finished files a tool-calling test's replay carries, by name
/// (`renderToolReplay` in `server/lib/tool_benchmarks/replay_page.dart`).
/// The model chose the names, so only plain ones of these four types count.
List<String> replayFileNames(String page) => [
  for (final m in _replayFile.allMatches(page)) m[1]!,
];

final _replayFile = RegExp(
  r'class="luma-file" data-name="([A-Za-z0-9][A-Za-z0-9 ._()-]{0,60}\.(?:docx|xlsx|pptx|mp4))">',
);

/// The bytes of [name] in a replay [page], or null when it isn't there or
/// isn't the kind of file its name says.
Uint8List? replayFileInPage(String page, String name) {
  for (final m in _replayFile.allMatches(page)) {
    if (m[1] != name) continue;
    final to = page.indexOf('</script>', m.end);
    if (to < 0) return null;
    try {
      final bytes = base64.decode(page.substring(m.end, to).trim());
      if (bytes.length < 12) return null;
      final right = name.endsWith('.mp4')
          ? String.fromCharCodes(bytes.sublist(4, 8)) == 'ftyp'
          : bytes[0] == 0x50 && bytes[1] == 0x4b;
      return right ? bytes : null;
    } on FormatException {
      return null;
    }
  }
  return null;
}

/// Reads the file names out of the downloaded [scene].
Future<List<String>> loadReplayFileNames(File scene) =>
    compute(_replayNames, scene.path);

List<String> _replayNames(String path) => replayFileNames(
  utf8.decode(File(path).readAsBytesSync(), allowMalformed: true),
);

/// Writes [name] from the downloaded [scene] into a folder of its own next
/// to it, so another app can open it. Null when the scene doesn't carry it.
Future<File?> extractReplayFile(File scene, String name) async {
  final bytes = await compute(_readReplay, (path: scene.path, ext: name));
  if (bytes == null) return null;
  final folder = Directory(
    scene.path.replaceFirst(RegExp(r'(\.html)?$'), '_files'),
  );
  await folder.create(recursive: true);
  final file = File('${folder.path}${Platform.pathSeparator}$name');
  // Office locks a file it has open; the copy it shows is already this one.
  if (await file.exists() && listEquals(await file.readAsBytes(), bytes)) {
    return file;
  }
  return file.writeAsBytes(bytes, flush: true);
}

Uint8List? _readReplay(({String path, String ext}) from) => replayFileInPage(
  utf8.decode(File(from.path).readAsBytesSync(), allowMalformed: true),
  from.ext,
);
