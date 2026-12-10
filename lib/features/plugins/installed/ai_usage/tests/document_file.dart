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
