import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:luma/features/plugins/installed/ai_usage/tests/document_file.dart';

void main() {
  final zip = [0x50, 0x4b, 3, 4, 7, 7];
  String page(String ext, List<int> bytes) =>
      '<html><script type="application/octet-stream" id="luma-document" '
      'data-ext="$ext">${base64.encode(bytes)}</script></html>';

  test('finds the file of the expected type and nothing else', () {
    expect(documentInPage(page('xlsx', zip), 'xlsx'), zip);
    expect(documentInPage(page('xlsm', zip), 'xlsx'), isNull);
    expect(documentInPage(page('xlsx', [1, 2, 3, 4, 5]), 'xlsx'), isNull);
    expect(documentInPage('<html></html>', 'xlsx'), isNull);
    expect(
      documentInPage('id="luma-document" data-ext="xlsx">%%%</script>', 'xlsx'),
      isNull,
    );
  });

  test('writes the file next to its scene', () async {
    final dir = Directory.systemTemp.createTempSync('luma_document');
    addTearDown(() => dir.deleteSync(recursive: true));
    final scene = File('${dir.path}/word_document_demo.html')
      ..writeAsStringSync(page('docx', zip));
    final file = await extractDocument(scene, 'docx');
    expect(file!.path, '${dir.path}/word_document_demo.docx');
    expect(file.readAsBytesSync(), zip);
    expect((await extractDocument(scene, 'docx'))!.path, file.path);
    expect(await extractDocument(scene, 'pptx'), isNull);
  });

  test('the server writes the marker this looks for', () {
    final server = File(
      'server/lib/document_benchmarks.dart',
    ).readAsStringSync();
    expect(server, contains(r'id="luma-document" data-ext="${test.ext}">'));
  });

  group('a replay', () {
    final film = [0, 0, 0, 24, ...'ftypisom'.codeUnits, 1];
    String replay(Map<String, List<int>> files) => [
      for (final e in files.entries)
        '<script type="application/octet-stream" class="luma-file" '
            'data-name="${e.key}">${base64.encode(e.value)}</script>',
    ].join('\n');
    final office = [...zip, 1, 2, 3, 4, 5, 6, 7, 8];

    test('lists the files it carries, but no name that could go elsewhere', () {
      final page = replay({
        'plan.docx': office,
        'film.mp4': film,
        '../evil.docx': office,
        'run.exe': office,
        r'a\b.xlsx': office,
      });
      expect(replayFileNames(page), ['plan.docx', 'film.mp4']);
      expect(replayFileInPage(page, 'plan.docx'), office);
      expect(replayFileInPage(page, 'film.mp4'), film);
      expect(replayFileInPage(page, '../evil.docx'), isNull);
      expect(
        replayFileInPage(replay({'film.mp4': office}), 'film.mp4'),
        isNull,
        reason: 'not what its name says',
      );
    });

    test('writes a file into a folder next to its scene', () async {
      final dir = Directory.systemTemp.createTempSync('luma_replay');
      addTearDown(() => dir.deleteSync(recursive: true));
      final scene = File('${dir.path}/transit_launch_demo.html')
        ..writeAsStringSync(replay({'plan.docx': office}));
      expect(await loadReplayFileNames(scene), ['plan.docx']);
      final file = await extractReplayFile(scene, 'plan.docx');
      expect(file!.path, contains('transit_launch_demo_files'));
      expect(await file.readAsBytes(), office);
      expect(await extractReplayFile(scene, 'other.docx'), isNull);
    });
  });
}
