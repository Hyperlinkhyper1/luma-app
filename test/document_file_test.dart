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
}
