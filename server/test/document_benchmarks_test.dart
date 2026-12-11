import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:luma_sync_server/ai_benchmark_store.dart';
import 'package:luma_sync_server/benchmark_generate.dart';
import 'package:luma_sync_server/benchmark_prompts.dart';
import 'package:luma_sync_server/document_benchmarks.dart';
import 'package:test/test.dart';

String _reply(String script) =>
    '<!DOCTYPE html>\n<html><body><script type="text/x-python" '
    'id="benchmark-document">\n$script\n</script></body></html>';

Map<String, Object> _result([List<String> names = const ['Dashboard', 'Data']]) =>
    {
      'state': 'done',
      'dpi': 144,
      'file': base64.encode([0x50, 0x4b, 3, 4, 9]),
      'facts': {'sheets': 2, 'charts': 1, 'formulas': 7, 'evil<b>': 3},
      'pages': [
        for (final n in names) {'name': n, 'jpeg': base64.encode([0xff, 0xd8])},
      ],
    };

/// Plays the runner: answers the first job with [answer] and completes with
/// that job.
Future<Map<String, dynamic>> _serve(Directory dir, Map<String, Object> answer) {
  final done = Completer<Map<String, dynamic>>();
  File('${dir.path}/status.json').writeAsStringSync(
      jsonEncode({'updatedAtMs': DateTime.now().millisecondsSinceEpoch}));
  Timer.periodic(const Duration(milliseconds: 10), (timer) {
    for (final f in dir.listSync().whereType<File>()) {
      final name = f.uri.pathSegments.last;
      if (!name.endsWith('.job.json')) continue;
      timer.cancel();
      final job = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      f.deleteSync();
      File('${dir.path}/${name.replaceFirst('.job.', '.result.')}')
          .writeAsStringSync(jsonEncode(answer));
      done.complete(job);
      return;
    }
  });
  return done.future;
}

void main() {
  late Directory dir;
  late Directory data;
  late DocumentRunner runner;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('luma_documents');
    data = Directory.systemTemp.createTempSync('luma_documents_data');
    runner = DocumentRunner(dir.path, pollEvery: const Duration(milliseconds: 5));
  });
  tearDown(() {
    dir.deleteSync(recursive: true);
    data.deleteSync(recursive: true);
  });

  test('every document test is a kind with a prompt naming its file', () {
    for (final e in documentBenchmarks.entries) {
      expect(AiBenchmarkStore.kinds, contains(e.key));
      expect(AiBenchmarkStore.kindOfId('${e.key}_demo'), e.key);
      expect(AiBenchmarkStore.rewritable(e.key), isFalse);
      expect(benchmarkPromptFor(e.key), contains('output.${e.value.ext}'));
    }
    expect(AiBenchmarkStore.rewritable('pagoda'), isTrue);
    expect(AiBenchmarkStore.rewritable('cathedral'), isFalse);
  });

  test('a reply passes only with a script in it', () {
    String status(String reply) => benchmarkGenerationResult(
            reply: reply, kind: 'excel_workbook', finishReason: 'stop')
        .status;
    expect(status(_reply('if 1 < 2: pass')), 'PASS');
    expect(status(_reply('  ')), 'INVALID_OUTPUT');
    expect(status('<!DOCTYPE html><html><body>Hi</body></html>'),
        'INVALID_OUTPUT');
    expect(parseDocumentScript(_reply('if 1 < 2 and "&lt;":\n    pass')),
        'if 1 < 2 and "&lt;":\n    pass\n');
  });

  test('a failed script goes back with its error and the lines around it', () {
    final fix = documentFixPrompt('THE BRIEF', 'a = 1\nb = 2\nc = oops\nd = 4\n',
        'The script failed at line 3: NameError');
    expect(fix, startsWith('THE BRIEF'));
    expect(fix, contains('The script failed at line 3: NameError'));
    expect(fix, contains('  2: b = 2\n> 3: c = oops\n  4: d = 4'));
    expect(fix, contains('a = 1\nb = 2\nc = oops\nd = 4\n'));
    final traced = documentFixPrompt('THE BRIEF', 'a = 1\n', 'X',
        trace: 'Traceback (most recent call last):\nIndexError: boom');
    expect(traced, contains('The traceback:\n\nTraceback'));
    expect(fix, isNot(contains('The traceback:')));
    for (final error in ['No pages.', 'The script failed at line 99: X']) {
      expect(documentFixPrompt('THE BRIEF', 'a = 1\n', error),
          allOf(contains(error), isNot(contains('> '))));
    }
  });

  test('a script becomes a viewer page that carries its file', () async {
    final store = await AiBenchmarkStore.open(data.path, documents: runner);
    final job = _serve(dir, _result(['A <b>', 'Data']));
    final page = utf8.decode(await store.prepareScene(
        'excel_workbook', utf8.encode(_reply('print(1)'))));
    expect(await job, {'ext': 'xlsx', 'script': 'print(1)\n'});
    expect(page, contains('data-ext="xlsx">UEsDBAk=</script>'));
    expect(page, contains('2 sheets · 1 chart · 7 formulas'));
    expect(page, contains('>A &lt;b&gt;</button>'));
    expect(page, isNot(contains('evil')));
    await store.saveUpload(
        kind: 'excel_workbook',
        id: 'excel_workbook_demo',
        model: 'Demo',
        vendor: '',
        description: '',
        bytes: utf8.encode(page));
    expect(utf8.decode((await store.readScene('excel_workbook_demo'))!.bytes),
        page);
    expect(dir.listSync().map((f) => f.uri.pathSegments.last), ['status.json']);
  });

  test('a finished Office file can be uploaded as it is', () async {
    final store = await AiBenchmarkStore.open(data.path, documents: runner);
    final job = _serve(dir, _result(['Page 1']));
    await store.prepareScene('word_document', [0x50, 0x4b, 3, 4, 5]);
    expect(await job,
        {'ext': 'docx', 'file': base64.encode([0x50, 0x4b, 3, 4, 5])});
  });

  test('a script that fails is the model\'s fault, with the reason', () async {
    unawaited(_serve(dir, {
      'state': 'failed',
      'error': 'The script failed at line 3: NameError',
      'trace': 'Traceback (most recent call last):\nNameError',
    }));
    await expectLater(
        runner.build(ext: 'pptx', script: 'x'),
        throwsA(isA<DocumentScriptError>()
            .having((e) => e.message, 'message', contains('line 3'))
            .having((e) => e.trace, 'trace', contains('Traceback'))));
  });

  test('a runner that is down, broken or silent is not the model\'s fault',
      () async {
    final unavailable = throwsA(isA<DocumentRunnerUnavailable>());
    await expectLater(runner.build(ext: 'pptx', script: 'x'), unavailable);
    File('${dir.path}/status.json')
        .writeAsStringSync(jsonEncode({'updatedAtMs': 1000}));
    expect(await runner.refusal(), contains('isn\'t running'));
    unawaited(_serve(dir, {'state': 'error', 'error': 'Broke'}));
    await expectLater(runner.build(ext: 'pptx', script: 'x'), unavailable);
    unawaited(_serve(dir, {..._result(), 'file': '"><script>'}));
    await expectLater(runner.build(ext: 'pptx', script: 'x'), unavailable);
    final impatient = DocumentRunner(dir.path,
        timeout: const Duration(milliseconds: 30),
        pollEvery: const Duration(milliseconds: 5));
    await expectLater(impatient.build(ext: 'pptx', script: 'x'), unavailable);
    final store = await AiBenchmarkStore.open(data.path);
    await expectLater(
        store.prepareScene('word_document', utf8.encode(_reply('x'))),
        unavailable);
  });
}
