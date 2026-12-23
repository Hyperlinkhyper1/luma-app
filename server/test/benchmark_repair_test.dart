import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:luma_sync_server/benchmark_run_log.dart';
import 'package:luma_sync_server/ai_benchmark_store.dart';
import 'package:luma_sync_server/ai_model_catalog.dart';
import 'package:luma_sync_server/ai_price_guard.dart';
import 'package:luma_sync_server/ai_usage_store.dart';
import 'package:luma_sync_server/api.dart';
import 'package:luma_sync_server/asset_models.dart';
import 'package:luma_sync_server/benchmark_generate.dart';
import 'package:luma_sync_server/benchmark_prompts.dart';
import 'package:luma_sync_server/benchmark_repair.dart';
import 'package:luma_sync_server/benchmark_tasks.dart';
import 'package:luma_sync_server/chat_store.dart';
import 'package:luma_sync_server/document_benchmarks.dart';
import 'package:luma_sync_server/family_store.dart';
import 'package:luma_sync_server/mail.dart';
import 'package:luma_sync_server/preview_render.dart';
import 'package:luma_sync_server/recipe_store.dart';
import 'package:luma_sync_server/store.dart';
import 'package:luma_sync_server/subway_store.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

import 'benchmark_task_answers.dart';
import 'benchmark_task_hard_answers.dart';
import 'preview_render_test.dart' show FakeRenderProcess;

class RepairRenderer extends PreviewRenderService {
  RepairRenderer({required super.dataDir, super.rendererUrl}) : super(environment: const {});
  String? validationError;
  int validations = 0;
  SourceProblem? Function(List<int> bytes)? syntax;
  @override
  Future<SourceProblem?> findSyntaxError(List<int> bytes) async =>
      syntax?.call(bytes);

  List<int>? candidate;
  final rendered = <String>[];
  @override
  Future<String?> validateRepair(String id, List<int> bytes,
      {void Function()? onSlot}) async {
    onSlot?.call();
    validations++;
    candidate = bytes;
    return validationError;
  }

  @override
  Future<String?> enqueue(List<String> ids) async {
    rendered.addAll(ids);
    return null;
  }
}

/// Only the owner lookup is used by these admin routes. Account database ACLs
/// are covered elsewhere; scene persistence and usage recording stay real.
class RepairAccounts implements Store {
  @override
  final Map<String, String> userIdByEmail = {};
  @override
  Future<void> logActivity(String kind, String detail) async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Refuses every script that still says `broken`.
class _PickyRunner extends DocumentRunner {
  _PickyRunner() : super('');
  @override
  Future<String?> refusal() async => null;
  @override
  Future<DocumentBuild> build(
      {required String ext, String? script, List<int>? file}) async {
    if (script!.contains('broken')) {
      throw ArgumentError('The script failed at line 1: NameError: broken');
    }
    return DocumentBuild.parse({
      'file': base64.encode([0x50, 0x4b, 3, 4, 9]),
      'pages': [
        {'name': 'One', 'jpeg': base64.encode([0xff, 0xd8])}
      ],
    })!;
  }
}

void main() {
  const original =
      '<html><head></head><body><script>const value = broken();</script><canvas></canvas></body></html>';
  final reply = jsonEncode({
    'edits': [
      {'before': 'broken()', 'after': 'fixed()'}
    ]
  });
  test(
      'exact patches keep the scene and reject broad, ambiguous or overlapping edits',
      () {
    expect(applyBenchmarkRepair(original, reply),
        original.replaceFirst('broken()', 'fixed()'));
    expect(
        () => applyBenchmarkRepair(
            original,
            jsonEncode({
              'edits': [
                {'before': original, 'after': '<html>new</html>'}
              ]
            })),
        throwsFormatException);
    expect(() => applyBenchmarkRepair('$original broken()', reply),
        throwsFormatException);
    expect(
        () => applyBenchmarkRepair(
            original,
            jsonEncode({
              'edits': [
                {'before': 'broken()', 'after': 'fixed()'},
                {'before': 'value = broken()', 'after': 'value = other()'},
              ]
            })),
        throwsFormatException);
  });
  test('a repair job adds up each phase per try', () {
    final job = BenchmarkRepairJob('scene');
    job.enterPhase('model', nowMs: 0);
    expect(job.phase, isNull, reason: 'no try has begun');
    job.beginTry('Attempt 1');
    job.enterPhase('model', nowMs: 1000);
    job.enterPhase('busy', nowMs: 4000);
    job.enterPhase('model', nowMs: 24000);
    job.enterPhase('queue', nowMs: 30000);
    job.enterPhase('render', nowMs: 90000);
    expect(job.toJson()['phase'], 'render');
    expect(job.toJson()['phaseStartedAtMs'], 90000);
    job.enterPhase(null, nowMs: 450000);
    expect(job.toJson()['timings'], [
      {
        'label': 'Attempt 1',
        'model': 9000,
        'busy': 20000,
        'queue': 60000,
        'render': 360000,
      }
    ]);
    expect(job.phase, isNull);
    job.beginTry('Attempt 2');
    job.enterPhase('model');
    job.finish('failed', 'gave up');
    expect(job.phase, isNull);
    expect((job.toJson()['timings'] as List).last,
        containsPair('label', 'Attempt 2'));
  });

  test('a reply wrapped in prose or a fence still applies', () {
    final fixed = original.replaceFirst('broken()', 'fixed()');
    expect(applyBenchmarkRepair(original, 'Here is the fix:\n$reply\nDone.'),
        fixed);
    expect(
        applyBenchmarkRepair(
            original, 'The bug is X.\n```json\n$reply\n```\nThat fixes it.'),
        fixed);
  });
  test('bracket problems point at where the imbalance starts', () {
    final cut = bracketProblem('<html>\n<script>\nfunction a() {\n'
        '  if (x) {\n    y();\n</script>\n</html>')!;
    expect(cut.line, 4);
    expect(cut.message, contains('2 brackets are never closed'));
    expect(cut.message, contains("'{' at line 4: if (x) {"));
    final extra = bracketProblem(
        '<script>\nfunction a() {\n  b();\n}\n}\nc();\n</script>')!;
    expect(extra.line, 5);
    expect(extra.message, contains("Line 5 has a '}' that closes nothing"));
    expect(
        bracketProblem('<script type="importmap">{"imports":{</script>'
            '<script>const s = "{"; const r = /[}(]/g; '
            'const t = `a\${b + `{`}{`; // }\n/* { */ f(s, [r, t]);</script>'),
        isNull);
    expect(
        repairFocusLine('<script>\nfunction a() {\n  b();\n\n\n</script>',
            'Syntax error at line 6:1: Unexpected end of input.'),
        2);
  });
  test('replies in other shapes are understood', () {
    final fixed = original.replaceFirst('broken()', 'fixed()');
    const edit = {'before': 'broken()', 'after': 'fixed()'};
    for (final shape in [
      [edit],
      edit,
      {
        'changes': [edit]
      },
      {'edit': edit},
      {'html': fixed},
    ]) {
      expect(applyBenchmarkRepair(original, jsonEncode(shape)), fixed,
          reason: '$shape');
      expect(repairReplyIsEmpty(jsonEncode(shape), original), isFalse,
          reason: '$shape');
    }
    for (final nothing in [
      {'edits': []},
      {},
      {'reason': 'The page looks correct.'},
      {'html': '\n$original\n'},
    ]) {
      expect(repairReplyIsEmpty(jsonEncode(nothing), original), isTrue,
          reason: '$nothing');
    }
    expect(
        () => applyBenchmarkRepair(
            original, jsonEncode({'html': '<html>something else</html>'})),
        throwsA(isA<FormatException>().having(
            (e) => e.message, 'message', contains('changes too much'))));
  });
  test('an edit running a line past the end means to the end', () {
    expect(
        applyBenchmarkRepair(
            'a\nb\nc',
            jsonEncode({
              'edits': [
                {'startLine': 2, 'endLine': 4, 'after': 'B'}
              ]
            })),
        'a\nB');
  });
  test('code pasted into JSON strings unescaped is mended', () {
    const page = '<script>\nconst re = /broken()/;\n</script>';
    expect(
        applyBenchmarkRepair(page,
            '{"edits":[{"before":"const re = /broken()/;","after":"const re = /\\d+/;\n\tlet x = 1;"}]}'),
        '<script>\nconst re = /\\d+/;\n\tlet x = 1;\n</script>');
  });
  test('line numbers may come as strings, and bad ones say why', () {
    const page = 'a\nb\nc';
    expect(
        applyBenchmarkRepair(
            page,
            jsonEncode({
              'edits': [
                {'startLine': '2', 'endLine': 2.0, 'after': 'B'}
              ]
            })),
        'a\nB\nc');
    expect(
        () => applyBenchmarkRepair(
            page,
            jsonEncode({
              'edits': [
                {'startLine': 9, 'endLine': 9, 'after': 'x'}
              ]
            })),
        throwsA(isA<FormatException>().having(
            (e) => e.message, 'message', contains('the source has 3 lines'))));
  });
  test('a reply that is not JSON says so, not that before was wrong', () {
    expect(
        () => applyBenchmarkRepair(
            original, r'{"edits":[{"before":"a" "after":"b"}]}'),
        throwsA(isA<FormatException>().having((e) => e.message, 'message',
            startsWith('Your reply was not valid JSON'))));
  });
  test('edit blocks carry code with quotes and backslashes unescaped', () {
    final page = 'one\n'
        'const re = /broken()/;\n'
        'const s = "x";\n'
        'four\n'
        '${'// unchanged\n' * 20}';
    final fixed = applyBenchmarkRepair(page, '''Here is the fix.
<<<<<<< SEARCH
const re = /broken()/;
=======
const re = /\\d+"'`/;
>>>>>>> REPLACE

<<<<<<< LINES 3-3
const s = "y";
>>>>>>> END
''');
    expect(fixed,
        startsWith('one\nconst re = /\\d+"\'`/;\nconst s = "y";\nfour\n'));
    expect(repairReplyIsEmpty('NO_FIX', page), isTrue);
    expect(
        repairReplyIsEmpty(
            '<<<<<<< SEARCH\none\n=======\ntwo\n>>>>>>> REPLACE', page),
        isFalse);
    expect(
        () => applyBenchmarkRepair(page, 'I think line 2 is wrong.'),
        throwsA(isA<FormatException>()
            .having((e) => e.message, 'message', contains('no edit blocks'))));
    expect(
        () => applyBenchmarkRepair(page, '<<<<<<< SEARCH\none\n=======\ntwo'),
        throwsA(isA<FormatException>()
            .having((e) => e.message, 'message', startsWith('Your reply'))));
  });
  test('a reply of many small edits is applied, not refused', () {
    final page = [for (var i = 0; i < 100; i++) 'let v$i = $i;'].join('\n');
    final reply = [
      for (var i = 0; i < 60; i++)
        '<<<<<<< SEARCH\nlet v$i = $i;\n=======\nlet v$i = ${i + 1};\n>>>>>>> REPLACE'
    ].join('\n');
    expect(applyBenchmarkRepair(page, reply), contains('let v59 = 60;'));
  });
  test('bad edits are refused with what to change, and no-ops are skipped', () {
    final page = 'one\nconst s = "x";\nthree\n${'// unchanged\n' * 20}';
    Matcher says(String text) => throwsA(isA<FormatException>()
        .having((e) => e.message, 'message', contains(text)));
    expect(
        () => applyBenchmarkRepair(
            page, '<<<<<<< SEARCH\n=======\nadded\n>>>>>>> REPLACE'),
        says('SEARCH block is empty'));
    expect(
        () => applyBenchmarkRepair(
            page, '<<<<<<< SEARCH\nthree\n=======\nthree\n>>>>>>> REPLACE'),
        says('identical to its SEARCH text'));
    expect(
        applyBenchmarkRepair(
            page,
            '<<<<<<< SEARCH\nthree\n=======\nthree\n>>>>>>> REPLACE\n'
            '<<<<<<< SEARCH\none\n=======\nuno\n>>>>>>> REPLACE'),
        startsWith('uno\nconst s = "x";\nthree\n'));
    expect(() => applyBenchmarkRepair(page, '{"edits":[{"search":"one"}]}'),
        says('no replacement text'));
  });
  test('JSON edits under other key names and JSON-escaped SEARCH text apply',
      () {
    final page = 'one\nconst s = "x";\nthree\n${'// unchanged\n' * 20}';
    expect(
        applyBenchmarkRepair(page,
            '{"edits":[{"search":"one","replace":"uno"},{"old_string":"three","new_string":"tres"}]}'),
        startsWith('uno\nconst s = "x";\ntres\n'));
    expect(
        applyBenchmarkRepair(page,
            '<<<<<<< SEARCH\nconst s = \\"x\\";\n=======\nconst s = "y";\n>>>>>>> REPLACE'),
        startsWith('one\nconst s = "y";\nthree\n'));
  });
  test('the html reaches the model verbatim after one line of facts', () {
    final message = repairUserMessage({'renderError': 'x'}, 'a "q" \\ b\nc');
    expect(jsonDecode(message.split('\n').first), {'renderError': 'x'});
    expect(message, endsWith('html:\na "q" \\ b\nc'));
  });
  test('errors about a declaration are told where the name is declared', () {
    const page = 'const A = 1;\n'
        'function run() {\n'
        '  return G + A;\n'
        '}\n'
        'const G = 2;\n'
        'const { X, Y } = obj;\n'
        'let Y = 3;\n';
    expect(
        explainRenderError(
            page, "Cannot access 'G' before initialization (at line 3:10)"),
        allOf(
            startsWith("Cannot access 'G' before initialization"),
            contains("Hint: 'G' is declared at line 5;"),
            contains('move the declaration earlier')));
    expect(explainRenderError(page, "Identifier 'Y' has already been declared"),
        contains("'Y' is declared at lines 6, 7;"));
    expect(explainRenderError(page, 'ReferenceError: nope'),
        'ReferenceError: nope');
    expect(explainRenderError(page, "Cannot access 'Z' before initialization"),
        "Cannot access 'Z' before initialization");
  });

  test('a reply whose text does not match is pointed at the nearest line', () {
    const page =
        'one\n  const material = new THREE.MeshStandardMaterial();\ntwo\n';
    String reply(String before) => jsonEncode({
          'edits': [
            {'before': before, 'after': 'x'}
          ]
        });
    expect(
        nearestLineOf(
            page,
            reply(
                'const  material = new THREE.MeshStandardMaterial({ color: 1 });')),
        isNull);
    expect(
        nearestLineOf(
            page,
            reply(
                '// setup\nconst material = new THREE.MeshStandardMaterial();')),
        2);
    expect(nearestLineOf(page, 'not json at all'), isNull);
    expect(nearestLineOf(page, reply('tiny')), isNull);
  });

  test('a missing import map for three is a known fix, and only that', () {
    const error =
        'Failed to resolve module specifier "three". Relative references must start with either "/", "./", or "../".';
    const page =
        '<html><head><title>x</title></head><body><script type="module">\n'
        "import * as THREE from 'https://cdn.jsdelivr.net/npm/three@0.152.0/build/three.module.js';\n"
        "import { OrbitControls } from 'https://cdn.jsdelivr.net/npm/three@0.152.0/examples/jsm/controls/OrbitControls.js';\n"
        '</script></body></html>';
    final fix = knownRepair(page, error)!;
    expect(fix.what, contains('import map'));
    expect(
        fix.source,
        contains('<script type="importmap">{"imports":{"three":'
            '"https://cdn.jsdelivr.net/npm/three@0.152.0/build/three.module.js",'
            '"three/addons/":"https://cdn.jsdelivr.net/npm/three@0.152.0/examples/jsm/"}}</script>'));
    expect(fix.source.indexOf('importmap'),
        lessThan(fix.source.indexOf('type="module"')));
    expect(
        fix.source.replaceFirst(
            RegExp(r'<script type="importmap">.*?</script>\n'), ''),
        page);
    expect(knownRepair(fix.source, error), isNull);
    expect(knownRepair(page, 'ReferenceError: x is not defined'), isNull);
    expect(
        knownRepair('<script type="module">import "three"</script>', error)!
            .source,
        contains('unpkg.com/three@0.160.0'));
    expect(knownRepair('plain text, no head or module script', error), isNull);
  });

  test('typographic quotes in code are straightened without a model', () {
    const page =
        '<html><head><style>body{font:13px system-ui,”Segoe UI”,sans-serif}</style>\n'
        '<script type="importmap">{“imports”:{“three”:”https://unpkg.com/three@0.160.0/build/three.module.js"}}</script>\n'
        '</head><body><p>“Prose” stays</p><script type="module">\n'
        'import * as THREE from ‘three’;\n'
        'const el = document.getElementById(‘gl’);\n'
        'say(‘don’t stop’, ‘x’);\n'
        '</script></body></html>';
    final fix = knownRepair(page, 'Failed to parse import map')!;
    expect(fix.what, contains('typographic quotes'));
    expect(fix.source, contains('{"imports":{"three":"https://'));
    expect(fix.source, contains("import * as THREE from 'three';"));
    expect(fix.source, contains("say('don’t stop', 'x');"));
    expect(fix.source, contains('system-ui,"Segoe UI",sans-serif'));
    expect(fix.source, contains('<p>“Prose” stays</p>'));
    expect(knownRepair(fix.source, 'x'), isNull);
    // Quotes inside an ordinary string are prose, not broken code.
    const fine = '<script>const s = "She said “hi” to me";</script>';
    expect(straightenCodeQuotes(fine), isNull);
  });

  test('a fallback screen whose CSS beats its hidden attribute is hidden', () {
    const page = '<style>#nogl{display:grid}</style>'
        '<div id="nogl" hidden>WebGL is unavailable</div>';
    const error = 'the scene showed an error screen: "WebGL is unavailable"';
    expect(knownRepair(page, error)!.source,
        contains('[hidden]{display:none!important}\n</style>'));
    expect(knownRepair(page, 'ReferenceError: x'), isNull);
    expect(
        knownRepair(
            '<style>#nogl{color:red}</style><div id="nogl" hidden></div>',
            error),
        isNull);
  });

  test('SEARCH text matches when the model retyped its quotes', () {
    final page = "a\nconst el = \$(‘gl’);\nb\n${'// unchanged\n' * 20}";
    expect(
        applyBenchmarkRepair(page,
            "<<<<<<< SEARCH\nconst el = \$('gl');\n=======\nconst el = \$('gl2');\n>>>>>>> REPLACE"),
        contains("const el = \$('gl2');"));
  });

  test('a malformed block is skipped when the reply has good ones', () {
    final page = 'one\ntwo\nthree\n${'// unchanged\n' * 20}';
    const reply = '<<<<<<< SEARCH\none\n=======\nuno\n>>>>>>> REPLACE\n'
        '<<<<<<< SEARCH\ntwo\n>>>>>>> REPLACE\n'
        '<<<<<<< SEARCH\nthree\n=======\ntres\n>>>>>>> REPLACE';
    expect(applyBenchmarkRepair(page, reply), startsWith('uno\ntwo\ntres\n'));
    expect(
        () =>
            applyBenchmarkRepair(page, '<<<<<<< SEARCH\ntwo\n>>>>>>> REPLACE'),
        throwsA(isA<FormatException>()
            .having((e) => e.message, 'message', contains('without its'))));
  });

  test('a block of lines can be rewritten, and the page cannot be replaced',
      () {
    final lines = [for (var n = 1; n <= 10; n++) 'line $n of the page'];
    String edit(Object edits, {String eol = '\n'}) =>
        applyBenchmarkRepair(lines.join(eol), jsonEncode({'edits': edits}));
    expect(
        edit([
          {'startLine': 3, 'endLine': 4, 'after': 'new three\nnew four\nextra'}
        ]),
        [...lines.take(2), 'new three', 'new four', 'extra', ...lines.skip(4)]
            .join('\n'));
    expect(
        edit([
          {'startLine': 2, 'endLine': 2, 'after': 'two!'}
        ], eol: '\r\n'),
        [lines[0], 'two!', ...lines.skip(2)].join('\r\n'));
    expect(
        edit([
          {'startLine': 10, 'endLine': 10, 'after': 'last'},
          {'before': 'line 1 of', 'after': 'first of'},
        ]),
        ['first of the page', ...lines.sublist(1, 9), 'last'].join('\n'));
    for (final bad in [
      [
        {'startLine': 9, 'endLine': 13, 'after': 'x'}
      ],
      [
        {'startLine': 0, 'endLine': 1, 'after': 'x'}
      ],
      [
        {'startLine': 5, 'endLine': 4, 'after': 'x'}
      ],
      [
        {'startLine': 1, 'endLine': 10, 'after': 'all new'}
      ],
      [
        {'startLine': 3, 'endLine': 5, 'after': 'x'},
        {'before': 'line 4 of the page', 'after': 'y'},
      ],
    ]) {
      expect(() => edit(bad), throwsFormatException, reason: '$bad');
    }
  });

  test('an edit that differs only in whitespace still lands, once', () {
    final pad = '<!-- ${'x' * 400} -->\r\n';
    final source =
        '$pad<script>\r\n  function go() {\r\n    broken();\r\n  }\r\n</script>';
    String fixed(String before) => applyBenchmarkRepair(
        source,
        jsonEncode({
          'edits': [
            {'before': before, 'after': 'fixed();'}
          ]
        }));
    expect(fixed('broken();'), contains('fixed();'));
    expect(fixed('function go() {\n    broken();\n  }'),
        '$pad<script>\r\n  fixed();\r\n</script>');
    expect(() => fixed('function stop() {\n broken();'), throwsFormatException);
    expect(
        () => applyBenchmarkRepair(
            '<p>a  b</p><p>a b</p>',
            jsonEncode({
              'edits': [
                {'before': 'a\nb', 'after': 'c'}
              ]
            })),
        throwsFormatException);
  });

  test('candidate renders run up to the check limit, the rest take turns',
      () async {
    final dir = await Directory.systemTemp.createTemp('repair_render_turns');
    const ids = [
      'pagoda_one',
      'pagoda_two',
      'pagoda_three',
      'pagoda_four',
      'pagoda_five'
    ];
    try {
      final store = await AiBenchmarkStore.open(dir.path);
      for (final id in ids) {
        await store.saveUpload(
            kind: 'pagoda',
            id: id,
            model: id,
            vendor: '',
            description: '',
            bytes: utf8.encode(original));
      }
      var active = 0;
      var most = 0;
      final service = PreviewRenderService(
          dataDir: dir.path,
          fileExists: (_) async => true,
          runProcess: (_, __) async => ProcessResult(1, 0, 'v20', ''),
          startProcess: (_, args) async {
            final id = args[args.indexOf('--ids') + 1];
            active++;
            most = active > most ? active : most;
            final process = FakeRenderProcess();
            unawaited(Future<void>.delayed(const Duration(milliseconds: 60),
                () async {
              process.line('START $id');
              process.line('OK   $id');
              active--;
              await process.exit(0);
            }));
            return process;
          });
      final bytes = utf8.encode(original.replaceFirst('broken()', 'fixed()'));
      Future<List<String?>> checkAll() => Future.wait([
            for (final id in ids) service.validateRepair(id, bytes),
          ]);

      expect(service.checks, kDefaultRepairChecks);
      expect(await checkAll(), everyElement(isNull));
      expect(most, kDefaultRepairChecks);

      most = 0;
      await service.setChecks(1);
      expect(await checkAll(), everyElement(isNull));
      expect(most, 1);

      most = 0;
      await service.setChecks(3);
      expect(await checkAll(), everyElement(isNull));
      expect(most, 3);

      await service.setWorkers(4);
      final reread = PreviewRenderService(dataDir: dir.path);
      expect((reread.workers, reread.checks), (4, 3));
      expect(() => service.setChecks(kMaxRepairChecks + 1), throwsArgumentError);
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test(
      'a model that reasons without answering is cut off, one that answers is not',
      () {
    String line(Map<String, dynamic> delta) => 'data: ${jsonEncode({
              'choices': [
                {'delta': delta}
              ]
            })}';
    final thinking = ChatStreamAccumulator()
      ..addLine(line({'reasoning': 'x' * (kRepairReasoningCharBudget - 10)}));
    expect(repairStreamProblem(thinking), isNull);
    thinking.addLine(line({'reasoning': 'x' * 20}));
    expect(repairStreamProblem(thinking), contains('stopped early'));
    expect(repairStreamProblem(thinking), contains('reasoning effort'));
    final answering = ChatStreamAccumulator()
      ..addLine(line({'reasoning': 'x' * (kRepairReasoningCharBudget * 2)}))
      ..addLine(line({'content': '{"edits":'}));
    expect(repairStreamProblem(answering), isNull);
    final huge = ChatStreamAccumulator()
      ..addLine(line({'content': 'y' * 100001}));
    expect(repairStreamProblem(huge), contains('too large'));
  });

  test('a render error that names a line is turned into the code around it',
      () {
    expect(errorLineOf('Unexpected token (at line 801:22)'), 801);
    expect(errorLineOf('Syntax error at line 12:3: nope'), 12);
    expect(errorLineOf('TimeoutError: no canvas'), isNull);
    final source = [for (var n = 1; n <= 40; n++) 'line $n  '].join('\n');
    final lines = errorLinesOf(source, 20);
    expect(lines.first, {'line': 12, 'text': 'line 12'});
    expect(lines.last, {'line': 28, 'text': 'line 28'});
    expect(errorLinesOf(source, 2).first['line'], 1);
    expect(errorLinesOf(source, 40).last['line'], 40);
    expect(errorLinesOf(source, 41), isEmpty);
    expect(errorLinesOf(source, 0), isEmpty);
  });

  test('a provider rejection names the upstream reason, not just the wrapper',
      () {
    expect(
        providerErrorMessage(jsonEncode({
          'error': {
            'message': 'Provider returned error',
            'code': 400,
            'metadata': {
              'provider_name': 'Novita',
              'raw': jsonEncode({
                'error': {'message': 'response_format is not supported'}
              }),
            },
          }
        })),
        'Provider returned error (Novita): response_format is not supported');
    expect(
        providerErrorMessage(jsonEncode({
          'error': {
            'message': 'Provider returned error',
            'metadata': {'raw': 'context length exceeded'},
          }
        })),
        'Provider returned error: context length exceeded');
    expect(providerErrorMessage('{"error":{"message":"Bad request"}}'),
        'Bad request');
    expect(providerErrorMessage('<html>502</html>'), isNull);
    expect(
        providerErrorMessage(
            '{"title":"Bad Request","status":400,"detail":"Too long"}'),
        'Too long');
    expect(providerErrorMessage('{"title":"Bad Request","status":400}'),
        'Bad Request');
    expect(
        providerErrorMessage(
            '{"detail":[{"loc":["body","messages"],"msg":"required"}]}'),
        'body.messages: required');
  });

  test('price guard handles unknown, free and expensive prices', () {
    expect(() => repairOutputLimit('source', const AiPrice(null, 1), .25),
        throwsArgumentError);
    expect(() => repairOutputLimit('source', const AiPrice(100, 100), .001),
        throwsArgumentError);
    expect(repairOutputLimit('source', const AiPrice(0, 0), .001),
        kRepairMaxOutputTokens);
    expect(repairOutputLimit('source', const AiPrice(1, 2), .25),
        kRepairMaxOutputTokens);
    final tokens = repairOutputLimit('source', const AiPrice(1, 100), .1);
    expect(tokens, lessThan(1000));
    expect((4102 + tokens * 100) / 1000000, lessThanOrEqualTo(.1));
    expect(BenchmarkRepairSettings.validLimit(double.nan), isFalse);
  });

  test(
      'candidate renders use isolated source and preserve live files on success and failure',
      () async {
    final dir = await Directory.systemTemp.createTemp('repair_render_check');
    try {
      final store = await AiBenchmarkStore.open(dir.path);
      await store.saveUpload(
          kind: 'pagoda',
          id: 'pagoda_demo',
          model: 'Original',
          vendor: '',
          description: '',
          bytes: utf8.encode(original));
      var fail = false;
      final service = PreviewRenderService(
          dataDir: dir.path,
          fileExists: (_) async => true,
          runProcess: (_, __) async => ProcessResult(1, 0, 'v20', ''),
          startProcess: (_, args) async {
            final override = args[args.indexOf('--override') + 1];
            expect(override, contains('candidate_'));
            expect(
                await File('$override/uploads/pagoda_demo.html').readAsString(),
                contains('fixed()'));
            final process = FakeRenderProcess();
            scheduleMicrotask(() {
              process.line('START pagoda_demo');
              process.line(
                  fail ? 'FAIL pagoda_demo: Cannot render' : 'OK pagoda_demo');
              unawaited(process.exit(fail ? 1 : 0));
            });
            return process;
          });
      final repaired =
          utf8.encode(original.replaceFirst('broken()', 'fixed()'));
      expect(await service.validateRepair('pagoda_demo', repaired), isNull);
      expect(
          utf8.decode((await store.readScene('pagoda_demo'))!.bytes), original);
      fail = true;
      expect(await service.validateRepair('pagoda_demo', repaired), isNotNull);
      expect(
          utf8.decode((await store.readScene('pagoda_demo'))!.bytes), original);
      expect(
          await Directory('${dir.path}/benchmark_repair_checks')
              .list()
              .toList(),
          isEmpty);
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('saves from parallel repairs all land in the roster', () async {
    final dir = await Directory.systemTemp.createTemp('repair_roster_race');
    try {
      final ids = [for (var n = 0; n < 8; n++) 'pagoda_race_$n'];
      await Future.wait([
        for (final id in ids)
          (await AiBenchmarkStore.open(dir.path)).saveUpload(
              kind: 'pagoda',
              id: id,
              model: 'Model $id',
              vendor: '',
              description: '',
              bytes: utf8.encode(original)),
      ]);
      final roster =
          await (await AiBenchmarkStore.open(dir.path)).editableEntries();
      expect(roster.map((e) => e['id']).toSet(), ids.toSet());
    } finally {
      await dir.delete(recursive: true);
    }
  });

  group('on-demand repair endpoints', () {
    late Directory dir;
    late Api api;
    late Store accounts;
    late AiUsageStore usage;
    late AiBenchmarkStore scenes;
    late RepairRenderer renderer;
    late AiPrice? price;
    late int calls;
    late bool failCall;
    late List<Object> busy;
    late List<String> callModels;
    late Set<String> busyModels;
    late String finish;
    late List<String> replies;
    late double callCost;
    late Map<String, dynamic> sent;
    String htmlSent() => ((sent['messages'] as List).last['content'] as String)
        .split('\nhtml:\n')
        .last;
    Completer<void>? hold;
    Completer<void>? holdFirst;

    Future<Map<String, dynamic>> request(String method, String path,
        {Object? body, bool admin = true, String? origin}) async {
      final response =
          await api.handler(Request(method, Uri.parse('http://localhost$path'),
              headers: {
                'host': 'localhost',
                if (admin) 'x-admin-key': 'test-admin-key',
                if (body != null) 'content-type': 'application/json',
                'origin': origin ?? 'http://localhost',
              },
              body: body == null ? null : jsonEncode(body)));
      final raw = await response.readAsString();
      return {
        ...(raw.isEmpty
            ? <String, dynamic>{}
            : jsonDecode(raw) as Map<String, dynamic>),
        'httpStatus': response.statusCode
      };
    }

    Future<void> save(
        {double limit = .25,
        String? effort,
        String model = 'test/model',
        String upstream = 'openrouter'}) async {
      final response = await request(
          'PUT', '/admin/benchmark-banners/repair/settings',
          body: {
            'route': {
              'upstream': upstream,
              'model': model,
              if (effort != null) 'reasoningEffort': effort,
            },
            'maxCostUsd': limit,
          });
      expect(response['httpStatus'], 200, reason: '$response');
    }

    Future<void> finished() async {
      for (var n = 0;
          n < 100 &&
              api.benchmarkRepairJobs.values.any((j) => j.state == 'running');
          n++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(api.benchmarkRepairJobs.values.any((j) => j.state == 'running'),
          isFalse);
    }

    Future<void> saveModulePage() async {
      await scenes.saveUpload(
          kind: 'pagoda',
          id: 'pagoda_demo',
          model: 'Original model',
          vendor: 'openai',
          description: 'Original description',
          bytes: utf8.encode(
              '<html><head></head><body><canvas></canvas><script type="module">'
              "import * as THREE from 'https://cdn.jsdelivr.net/npm/three@0.152.0/build/three.module.js';"
              '</script></body></html>'));
      renderer.recordFailure('pagoda_demo',
          'Failed to resolve module specifier "three". Relative references must start with either "/", "./", or "../".');
    }

    Future<Api> createApi(
        {bool directProviders = false,
        String? blenderJobsDir,
        String? scaleDownApiKey}) async {
      return Api(
          accounts,
          ServerConfig(
            port: 0,
            dataDir: dir.path,
            allowRegistration: true,
            maxBlobBytes: 1024 * 1024,
            tokenTtl: const Duration(days: 30),
            corsOrigin: '*',
            trustProxy: false,
            verificationTtl: const Duration(hours: 24),
            maxVerificationEmailsPerHour: 50,
            approvalMode: ApprovalMode.open,
            adminKey: 'test-admin-key',
            blenderJobsDir: blenderJobsDir,
            scaleDownApiKey: scaleDownApiKey,
            mistralApiKey: null,
            googleApiKey: null,
            openRouterApiKey: 'fake-test-key',
            openAiApiKey: directProviders ? 'test-openai-key' : null,
            ollamaApiKey: directProviders ? 'test-ollama-key' : null,
            azureFoundryApiKey: directProviders ? 'test-azure-key' : null,
            azureFoundryEndpoint: directProviders
                ? 'https://repair-foundry.example/openai/v1'
                : null,
            itadApiKey: null,
            groceriesUrl: '',
            groceriesAdminKey: null,
            artificialAnalysisKey: null,
            repoPath: null,
            wikiDir: null,
            publicUrl: 'http://localhost',
            oauthProviders: const {},
          ),
          Mailer(MailConfig.fromEnvironment(const {})),
          await FamilyStore.open(dir.path),
          await ChatStore.open(dir.path),
          usage,
          await SubwayStore.open(dir.path),
          await RecipeStore.open(dir.path),
          await AiModelCatalogStore.open(dir.path),
          scenes,
          previewRenders: renderer,
          benchmarkRepairPrice: directProviders ? null : (_) async => price,
          benchmarkRepairCall: directProviders
              ? null
              : (route, body, acc) async {
                  calls++;
                  sent = body;
                  callModels.add(route.model);
                  if (hold != null) await hold!.future;
                  if (calls == 1 && holdFirst != null) {
                    await holdFirst!.future;
                  }
                  if (busyModels.contains(route.model)) {
                    throw RepairHttpStatus(429, 'Rate limited');
                  }
                  if (busy.isNotEmpty) {
                    final next = busy.removeAt(0);
                    if (next is String) {
                      acc.addLine('data: ${jsonEncode({
                            'error': {'message': next, 'code': 502}
                          })}');
                      return;
                    }
                    throw next;
                  }
                  acc.addLine('data: ${jsonEncode({
                        'model': 'actual/model',
                        'usage': {
                          'prompt_tokens': 120,
                          'completion_tokens': 80,
                          'cost': callCost
                        },
                        'choices': [
                          {
                            'delta': {
                              'content': replies.isNotEmpty
                                  ? replies.removeAt(0)
                                  : reply
                            },
                            'finish_reason': finish
                          }
                        ]
                      })}');
                  if (failCall) throw const HttpException('Connection failed');
                  acc.addLine('data: [DONE]');
                });
    }

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('luma_repair_test');
      accounts = RepairAccounts();
      accounts.userIdByEmail[benchmarkRepairOwner] = 'owner';
      usage = await AiUsageStore.open(dir.path);
      scenes = await AiBenchmarkStore.open(dir.path);
      await scenes.saveUpload(
          kind: 'pagoda',
          id: 'pagoda_demo',
          model: 'Original model',
          vendor: 'openai',
          description: 'Original description',
          bytes: utf8.encode(original));
      renderer = RepairRenderer(dataDir: dir.path);
      renderer.recordFailure(
          'pagoda_demo', 'ReferenceError: broken is not defined');
      price = const AiPrice(1, 2);
      calls = 0;
      failCall = false;
      busy = [];
      callModels = [];
      busyModels = {};
      finish = 'stop';
      replies = [];
      callCost = .001;
      hold = null;
      holdFirst = null;
      api = await createApi();
      api.benchmarkRepairBusyBackoff = (_) => Duration.zero;
      api.benchmarkRepairBusyCooldown = const Duration(milliseconds: 20);
    });
    tearDown(() async {
      await finished();
      await dir.delete(recursive: true);
    });

    for (final (provider, model, deployedModel, host, header, auth) in [
      (
        'openai',
        'gpt-4.1',
        'gpt-4.1',
        'api.openai.com',
        'authorization',
        'Bearer test-openai-key'
      ),
      (
        'azure',
        'scene-repair',
        'gpt-5.2',
        'repair-foundry.example',
        'api-key',
        'test-azure-key'
      ),
    ]) {
      test('$provider settings and repairs use the server key and catalogue',
          () async {
        api = await createApi(directProviders: true);
        await api.aiCatalog.updatePrices([
          AiModel(
            id: 'openai/$deployedModel',
            slug: deployedModel,
            name: deployedModel,
            vendor: 'openai',
            vendorName: 'OpenAI',
            updatedAtMs: 0,
            inputPricePerM: 1,
            outputPricePerM: 2,
            maxOutputTokens: 4096,
            supportedEfforts: [
              if (provider == 'azure') ...['none', 'low', 'high'],
            ],
          ),
        ]);
        final upstream = _BenchmarkPromptRequest(
          respond: (_) => _BenchmarkPromptResponse(
            HttpStatus.ok,
            'data: ${jsonEncode({
                  'model': deployedModel,
                  'choices': [
                    {
                      'delta': {'content': reply},
                      'finish_reason': 'stop'
                    }
                  ],
                })}\n\n'
            'data: ${jsonEncode({
                  'model': deployedModel,
                  'choices': [],
                  'usage': {'prompt_tokens': 120, 'completion_tokens': 80},
                })}\n\n'
            'data: [DONE]\n\n',
          ),
        );
        await HttpOverrides.runZoned(() async {
          const settingsUrl = '/admin/benchmark-banners/repair/settings';
          final settings = await request('GET', settingsUrl);
          expect((settings['keys'] as List).map((key) => key['upstream']),
              ['openrouter', 'openai', 'ollama', 'azure']);
          expect(settings['models'][provider], [model]);
          await save(upstream: provider, model: model, effort: 'high');
          expect(upstream.body.isCompleted, isFalse);
          final saved = await request('GET', settingsUrl);
          expect(saved['route']['model'], model);
          expect(saved['acceptedPrice'], {'input': 1.0, 'output': 2.0});

          final started = await request(
              'POST', '/admin/benchmark-banners/repair/pagoda_demo');
          expect(started['httpStatus'], 202);
          await finished();
          final job = api.benchmarkRepairJobs['pagoda_demo']!;
          expect(job.state, 'done', reason: job.detail);
          expect(job.costUsd, closeTo(.00028, 1e-10));
          expect(upstream.postedTo?.host, host);
          expect(
              upstream.postedTo?.path,
              provider == 'azure'
                  ? '/openai/v1/chat/completions'
                  : '/v1/chat/completions');
          expect(upstream.headers.value(header), auth);
          final body = await upstream.body.future;
          expect(body['model'], model);
          expect(body['max_completion_tokens'], 4096);
          expect(body, isNot(contains('max_tokens')));
          expect(body['reasoning_effort'], provider == 'azure' ? 'high' : null);
        },
            createHttpClient: (_) => _BenchmarkPromptClient(upstream,
                read: (uri) => uri.host == 'api.openai.com'
                    ? '{"data":[{"id":"gpt-4.1"}]}'
                    : uri.host == 'ollama.com'
                        ? '{"data":[]}'
                        : '{"data":[{"id":"scene-repair","model":"gpt-5.2"}]}'));
      });
    }

    test('all other providers can be selected, saved, and used for repairs',
        () async {
      final agentDir = Directory('${dir.path}/agents')..createSync();
      await File('${agentDir.path}/harnesses.json').writeAsString(jsonEncode({
        'updatedAtMs': DateTime.now().millisecondsSinceEpoch,
        'network': 'locked',
        'accepting': true,
        'harnesses': [
          {
            'id': 'opencode',
            'name': 'OpenCode',
            'installed': true,
            'needsLogin': false,
            'defaultModel': 'opencode/big-pickle',
            'models': ['opencode/big-pickle', 'opencode/free-coder'],
            'efforts': [
              {'value': 'low', 'label': 'Low'},
              {'value': 'high', 'label': 'High'},
            ],
          },
          {
            'id': 'gemini',
            'name': 'Gemini CLI',
            'installed': true,
            'signedIn': true,
            'needsLogin': true,
            'models': [],
            'efforts': [],
          },
        ],
      }));
      final fullApi = Api(
        accounts,
        ServerConfig(
          port: 0,
          dataDir: dir.path,
          allowRegistration: true,
          maxBlobBytes: 1024 * 1024,
          tokenTtl: const Duration(days: 30),
          corsOrigin: '*',
          trustProxy: false,
          verificationTtl: const Duration(hours: 24),
          maxVerificationEmailsPerHour: 50,
          approvalMode: ApprovalMode.open,
          adminKey: 'test-admin-key',
          mistralApiKey: 'test-mistral-key',
          googleApiKey: 'test-google-key',
          openRouterApiKey: 'test-openrouter-key',
          openAiApiKey: 'test-openai-key',
          ollamaApiKey: 'test-ollama-key',
          azureFoundryApiKey: 'test-azure-key',
          azureFoundryEndpoint: 'https://repair-foundry.example/openai/v1',
          kadoApiKey: 'test-kado-key',
          zaiApiKey: 'test-zai-key',
          cloudflareApiToken: 'test-cf-token',
          cloudflareAccountId: '0123456789abcdef0123456789abcdef',
          groqApiKey: 'test-groq-key',
          cohereApiKey: 'test-cohere-key',
          huggingfaceApiKey: 'test-hf-key',
          nvidiaApiKey: 'test-nvidia-key',
          commandCodeApiKey: 'test-cc-key',
          agentJobsDir: agentDir.path,
          itadApiKey: null,
          groceriesUrl: '',
          groceriesAdminKey: null,
          artificialAnalysisKey: null,
          repoPath: null,
          wikiDir: null,
          publicUrl: 'http://localhost',
          oauthProviders: const {},
        ),
        Mailer(MailConfig.fromEnvironment(const {})),
        await FamilyStore.open(dir.path),
        await ChatStore.open(dir.path),
        usage,
        await SubwayStore.open(dir.path),
        await RecipeStore.open(dir.path),
        await AiModelCatalogStore.open(dir.path),
        scenes,
        previewRenders: renderer,
      );
      api = fullApi;

      _BenchmarkPromptRequest? currentReq;
      await HttpOverrides.runZoned(() async {
        final settings =
            await request('GET', '/admin/benchmark-banners/repair/settings');
        expect((settings['keys'] as List).map((k) => k['upstream']), [
          'google',
          'openrouter',
          'openai',
          'ollama',
          'azure',
          'kado',
          'zai',
          'cloudflare',
          'groq',
          'cohere',
          'huggingface',
          'nvidia',
          'commandcode',
          'agent',
        ]);
        expect(settings['models']['groq'], ['llama-3.3-70b-versatile']);
        expect(settings['models']['ollama'], ['qwen3-coder:480b-cloud']);
        expect(settings['models']['agent'],
            ['opencode', 'opencode:opencode/free-coder', 'gemini']);
        expect(settings['agentOnline'], isTrue);
        expect((settings['agentHarnesses'] as List), hasLength(2));

        // Free providers (groq, kado) save with $0/$0; unpriced ones (ollama) save without price guard blocking.
        await save(upstream: 'ollama', model: 'qwen3-coder:480b-cloud');
        final ollamaSaved =
            await request('GET', '/admin/benchmark-banners/repair/settings');
        expect(ollamaSaved['route']['upstream'], 'ollama');
        expect(ollamaSaved['acceptedPrice'], isNull);

        currentReq = _BenchmarkPromptRequest(
          respond: (_) => _BenchmarkPromptResponse(
            HttpStatus.ok,
            'data: ${jsonEncode({
                  'choices': [
                    {
                      'delta': {'content': reply},
                      'finish_reason': 'stop',
                    }
                  ],
                  'usage': {'prompt_tokens': 50, 'completion_tokens': 25},
                })}\n\ndata: [DONE]\n\n',
          ),
        );
        expect(
            (await request(
                'POST', '/admin/benchmark-banners/repair/pagoda_demo'))['httpStatus'],
            202);
        await finished();
        expect(api.benchmarkRepairJobs['pagoda_demo']!.state, 'done',
            reason: api.benchmarkRepairJobs['pagoda_demo']!.detail);
        final ollamaBody = await currentReq!.body.future;
        expect(currentReq!.postedTo?.host, 'ollama.com');
        expect(ollamaBody, isNot(contains('reasoning_effort')));

        // Kado sends its safety_identifier extra and saves as free.
        await scenes.saveUpload(
            kind: 'pagoda',
            id: 'pagoda_demo',
            model: 'Original model',
            vendor: 'openai',
            description: 'Original description',
            bytes: utf8.encode(original));
        renderer.recordFailure(
            'pagoda_demo', 'ReferenceError: broken is not defined');
        await save(upstream: 'kado', model: 'kado');
        final kadoSaved =
            await request('GET', '/admin/benchmark-banners/repair/settings');
        expect(kadoSaved['acceptedPrice'], {'input': 0.0, 'output': 0.0});
        currentReq = _BenchmarkPromptRequest(
          respond: (_) => _BenchmarkPromptResponse(
            HttpStatus.ok,
            'data: ${jsonEncode({
                  'choices': [
                    {
                      'delta': {'content': reply},
                      'finish_reason': 'stop',
                    }
                  ],
                })}\n\ndata: [DONE]\n\n',
          ),
        );
        expect(
            (await request(
                'POST', '/admin/benchmark-banners/repair/pagoda_demo'))['httpStatus'],
            202);
        await finished();
        expect(api.benchmarkRepairJobs['pagoda_demo']!.state, 'done');
        final kadoBody = await currentReq!.body.future;
        expect(kadoBody['safety_identifier'], 'luma-benchmark');

        // Agent harnesses validate model & effort, and run repair jobs through AgentJobFolder.
        expect(
            (await request('PUT', '/admin/benchmark-banners/repair/settings',
                body: {
                  'route': {'upstream': 'agent', 'model': 'bash:ls'},
                  'maxCostUsd': 0.25,
                }))['httpStatus'],
            400);
        expect(
            (await request('PUT', '/admin/benchmark-banners/repair/settings',
                body: {
                  'route': {
                    'upstream': 'agent',
                    'model': 'gemini',
                    'reasoningEffort': 'low',
                  },
                  'maxCostUsd': 0.25,
                }))['httpStatus'],
            400);
        await save(
            upstream: 'agent',
            model: 'opencode:opencode/big-pickle',
            effort: 'high');
        final agentSaved =
            await request('GET', '/admin/benchmark-banners/repair/settings');
        expect(agentSaved['route'], {
          'upstream': 'agent',
          'model': 'opencode:opencode/big-pickle',
          'reasoningEffort': 'high',
        });
        expect(agentSaved['acceptedPrice'], isNull);

        await scenes.saveUpload(
            kind: 'pagoda',
            id: 'pagoda_demo',
            model: 'Original model',
            vendor: 'openai',
            description: 'Original description',
            bytes: utf8.encode(original));
        renderer.recordFailure(
            'pagoda_demo', 'ReferenceError: broken is not defined');

        // Simulate agent-runner claiming the repair job and returning fixed HTML.
        late Map<String, dynamic> submittedJob;
        final agentWorker = Timer.periodic(const Duration(milliseconds: 20), (t) {
          for (final entity in agentDir.listSync().whereType<File>()) {
            final name = entity.uri.pathSegments.last;
            if (!name.endsWith('.job.json')) continue;
            t.cancel();
            submittedJob = jsonDecode(entity.readAsStringSync()) as Map<String, dynamic>;
            final jobId = submittedJob['id'] as String;
            entity.renameSync('${agentDir.path}/$jobId.claimed.json');
            File('${agentDir.path}/$jobId.result.json').writeAsStringSync(jsonEncode({
              'state': 'done',
              'html': original.replaceFirst('broken()', 'fixed()'),
              'durationSec': 12,
              'tokens': {'input': 300, 'output': 100, 'total': 400, 'cost': 0},
              'logTail': 'Fixed broken() in index.html',
            }));
          }
        });
        try {
          expect(
              (await request(
                  'POST', '/admin/benchmark-banners/repair/pagoda_demo'))['httpStatus'],
              202);
          await finished();
        } finally {
          agentWorker.cancel();
        }
        expect(submittedJob['mode'], 'repair');
        expect(submittedJob['model'], 'opencode:opencode/big-pickle');
        expect(submittedJob['effort'], 'high');
        expect(submittedJob['html'], original);
        final agentJob = api.benchmarkRepairJobs['pagoda_demo']!;
        expect(agentJob.state, 'done', reason: agentJob.detail);
        expect(agentJob.replies.single, contains('Fixed broken() in index.html'));
        expect(utf8.decode((await scenes.readScene('pagoda_demo'))!.bytes),
            contains('fixed()'));

        // An offline agent runner refuses before starting a repair.
        await File('${agentDir.path}/harnesses.json').writeAsString(jsonEncode({
          'updatedAtMs': 1,
          'network': 'locked',
          'accepting': false,
          'harnesses': [],
        }));
        renderer.recordFailure(
            'pagoda_demo', 'ReferenceError: broken is not defined');
        final offline = await request(
            'POST', '/admin/benchmark-banners/repair/pagoda_demo');
        expect(offline['httpStatus'], 409);
        expect(offline['error'], 'agent_unavailable');
      },
          createHttpClient: (_) => _BenchmarkPromptClient(
              currentReq ?? _BenchmarkPromptRequest(),
              read: (uri) => switch (uri.host) {
                    'api.groq.com' => '{"data":[{"id":"llama-3.3-70b-versatile"}]}',
                    'ollama.com' => '{"data":[{"id":"qwen3-coder:480b-cloud"}]}',
                    'api.kado.so' => '{"data":[{"id":"kado"}]}',
                    'api.openai.com' => '{"data":[{"id":"gpt-4.1"}]}',
                    _ => '{"data":[]}',
                  }));
    });

    test(
        'settings persist without calls and price increases stop before spending',
        () async {
      await save();
      expect(calls, 0);
      final settings = BenchmarkRepairSettings(dir.path);
      expect(settings.route!.model, 'test/model');
      expect(settings.acceptedPrice!.output, 2);
      price = const AiPrice(1, 3);
      expect(
          (await request('POST',
              '/admin/benchmark-banners/repair/pagoda_demo'))['httpStatus'],
          202);
      await finished();
      expect(calls, 0);
      expect(api.benchmarkRepairJobs['pagoda_demo']!.detail,
          contains('price increased'));
      expect(utf8.decode((await scenes.readScene('pagoda_demo'))!.bytes),
          original);
    });
    test('one repair runs during a render; a second waits for it', () async {
      await save();
      await scenes.saveUpload(
          kind: 'pagoda',
          id: 'pagoda_other',
          model: 'Other model',
          vendor: 'openai',
          description: '',
          bytes: utf8.encode(original));
      renderer.recordFailure('pagoda_other', 'ReferenceError: x');
      renderer.status.running = true;
      hold = Completer<void>();
      expect(
          (await request('POST',
              '/admin/benchmark-banners/repair/pagoda_demo'))['httpStatus'],
          202);
      final second =
          await request('POST', '/admin/benchmark-banners/repair/pagoda_other');
      expect(second['httpStatus'], 409);
      expect(second['message'], contains('One repair at a time'));
      expect(
          (await request(
              'POST', '/admin/benchmark-banners/repair-all'))['httpStatus'],
          409);
      hold!.complete();
      await finished();
      renderer.status.running = false;
    });
    test(
        'successful explicit repair credits only owner, backs up and preserves metadata',
        () async {
      await save();
      expect(
          (await request('POST',
              '/admin/benchmark-banners/repair/pagoda_demo'))['httpStatus'],
          202);
      await finished();
      expect(calls, 1);
      expect(sent, isNot(contains('tools')));
      expect(sent, isNot(contains('response_format')));
      expect(sent['messages'], hasLength(2));
      expect((sent['provider'] as Map)['max_price'],
          {'prompt': 1.0, 'completion': 2.0});
      expect(api.benchmarkRepairJobs['pagoda_demo']!.state, 'done');
      expect(utf8.decode((await scenes.readScene('pagoda_demo'))!.bytes),
          contains('fixed()'));
      expect(
          (await scenes.editableEntries()).single['model'], 'Original model');
      final backups =
          await Directory('${dir.path}/benchmark_repairs/pagoda_demo')
              .list()
              .toList();
      expect(await File(backups.single.path).readAsString(), original);
      expect(renderer.rendered, ['pagoda_demo']);
      final call = usage.usageCalls('owner').single;
      expect(call['feature'], 'Benchmark render repair');
      expect(call['model'], 'actual/model');
      expect(call['costUsd'], .001);
      expect(usage.usageCalls('other'), isEmpty);
      expect(usage.tokensUsed('owner', const Duration(days: 7)), 0);
    });
    test('a recorded error outlives the render job that hit it', () async {
      await save();
      renderer.status.items = [
        PreviewRenderItem('pagoda_other')..state = 'ok',
      ];
      final started =
          await request('POST', '/admin/benchmark-banners/repair/pagoda_demo');
      expect(started['httpStatus'], 202, reason: '$started');
      await finished();
      expect(calls, 1);
      expect(api.benchmarkRepairJobs['pagoda_demo']!.state, 'done');
    });
    test('the model is shown the line a syntax error is on', () async {
      await save();
      renderer.syntax = (bytes) => utf8.decode(bytes).contains('broken()')
          ? (line: 1, column: 40, message: "Unexpected token '.'")
          : null;
      await request('POST', '/admin/benchmark-banners/repair/pagoda_demo');
      await finished();
      final user = jsonDecode(
          ((sent['messages'] as List).last['content'] as String)
              .split('\n')
              .first) as Map;
      expect(user['renderError'], startsWith('Syntax error at line 1:40'));
      expect(user['renderError'], contains('ReferenceError: broken'));
      expect(user['errorLine'], 1);
      final shown = (user['errorLines'] as List).cast<Map>();
      expect(shown.map((l) => l['line']).contains(1), isTrue);
      expect(shown.firstWhere((l) => l['line'] == 1)['text'],
          utf8.decode(utf8.encode(original)).split('\n')[0].trimRight());
      expect(api.benchmarkRepairJobs['pagoda_demo']!.state, 'done');
    });
    Future<void> saveBigScene(int scriptBytes) => scenes.saveUpload(
        kind: 'pagoda',
        id: 'pagoda_demo',
        model: 'Original model',
        vendor: 'openai',
        description: 'Original description',
        bytes: utf8.encode('<html><body><canvas></canvas><script>'
            'broken();${'a' * scriptBytes}</script></body></html>'));
    Future<void> listModel(int contextTokens) => api.aiCatalog.updatePrices([
          AiModel(
              id: 'test/model',
              slug: 'model',
              name: 'Test model',
              vendor: 'test',
              vendorName: 'Test',
              updatedAtMs: 1,
              contextTokens: contextTokens),
        ]);
    test('a source too big for the model\'s context says how big it is',
        () async {
      await save();
      await listModel(128000);
      await saveBigScene(377000);
      final result =
          await request('POST', '/admin/benchmark-banners/repair/pagoda_demo');
      expect(result['httpStatus'], 409);
      expect(result['error'], 'source_size');
      expect(result['message'], contains('377 kB'));
      expect(result['message'], contains('128k-token context of test/model'));
      expect(calls, 0);
    });
    test('a source over 200 kB is repaired when the model\'s context fits it',
        () async {
      await save(limit: 5);
      await listModel(1000000);
      await saveBigScene(377000);
      final result =
          await request('POST', '/admin/benchmark-banners/repair/pagoda_demo');
      expect(result['httpStatus'], 202, reason: '$result');
      await finished();
      expect(calls, greaterThan(0));
    });
    test('an unlisted model still has an outer size limit', () async {
      await save();
      await saveBigScene(kRepairMaxSourceBytes + 1000);
      final result =
          await request('POST', '/admin/benchmark-banners/repair/pagoda_demo');
      expect(result['httpStatus'], 409);
      expect(result['error'], 'source_size');
      expect(result['message'], contains('1000 kB limit'));
      expect(calls, 0);
    });
    test('a source that costs more than the limit to send says so', () async {
      await save();
      await listModel(1000000);
      await saveBigScene(377000);
      final result =
          await request('POST', '/admin/benchmark-banners/repair/pagoda_demo');
      expect(result['httpStatus'], 202, reason: '$result');
      await finished();
      final job = api.benchmarkRepairJobs['pagoda_demo']!;
      expect(job.state, 'failed');
      expect(job.detail, contains(r'over the $0.25 repair limit'));
      expect(job.detail, isNot(contains('Invalid argument')));
      expect(calls, 0);
    });
    test('a missing import map is added without asking the model', () async {
      await save();
      await saveModulePage();
      final started =
          await request('POST', '/admin/benchmark-banners/repair/pagoda_demo');
      expect(started['httpStatus'], 202, reason: '$started');
      await finished();
      final job = api.benchmarkRepairJobs['pagoda_demo']!;
      expect(job.state, 'done', reason: job.detail);
      expect(job.detail, contains('automatically'));
      expect(calls, 0);
      expect(usage.usageCalls('owner'), isEmpty);
      final live = utf8.decode((await scenes.readScene('pagoda_demo'))!.bytes);
      expect(
          live,
          contains(
              '"three":"https://cdn.jsdelivr.net/npm/three@0.152.0/build/three.module.js"'));
      expect(renderer.rendered, ['pagoda_demo']);
    });
    test('when the known fix is not enough the model carries on from there',
        () async {
      await save();
      await saveModulePage();
      renderer.validationError = 'initThree.js is not a function';
      await request('POST', '/admin/benchmark-banners/repair/pagoda_demo');
      await finished();
      expect(calls, kRepairMaxAttempts);
      final user = jsonDecode(
          ((sent['messages'] as List).last['content'] as String)
              .split('\n')
              .first) as Map;
      expect(
          (user['previousAttempts'] as List).first, contains('Automatic fix'));
      expect(htmlSent(), contains('importmap'));
    });
    test('a fix that trades one error for another gets another attempt',
        () async {
      await save();
      String edit(String before, String after) => jsonEncode({
            'edits': [
              {'before': before, 'after': after}
            ]
          });
      replies = [edit('broken()', 'oops()'), edit('oops()', 'fixed()')];
      renderer.syntax = (bytes) => utf8.decode(bytes).contains('oops()')
          ? (
              line: 1,
              column: 30,
              message: "Identifier 'x' has already been declared"
            )
          : null;
      await request('POST', '/admin/benchmark-banners/repair/pagoda_demo');
      await finished();
      final job = api.benchmarkRepairJobs['pagoda_demo']!;
      expect(job.state, 'done', reason: job.detail);
      expect(job.detail, contains('attempt 2'));
      expect(calls, 2);
      final user = jsonDecode(
          ((sent['messages'] as List).last['content'] as String)
              .split('\n')
              .first) as Map;
      expect(user['renderError'], startsWith('Syntax error at line 1:30'));
      expect(user['originalError'], 'ReferenceError: broken is not defined');
      expect(user['previousAttempts'], hasLength(1));
      final timings = job.toJson()['timings'] as List;
      expect(timings.map((t) => t['label']), ['Attempt 1', 'Attempt 2']);
      expect((timings.first as Map).keys, containsAll(['model', 'render']));
      expect((timings.first as Map).containsKey('queue'), isFalse,
          reason: 'attempt 1 failed the syntax check, so it never queued');
      expect((timings.last as Map).keys,
          containsAll(['model', 'render', 'queue']));
      expect(job.toJson().containsKey('phase'), isFalse);
      expect(htmlSent(), contains('oops()'));
      expect(utf8.decode((await scenes.readScene('pagoda_demo'))!.bytes),
          contains('fixed()'));
      final backups =
          await Directory('${dir.path}/benchmark_repairs/pagoda_demo')
              .list()
              .toList();
      expect(await File(backups.single.path).readAsString(), original);
      expect(usage.usageCalls('owner'), hasLength(2));
    });
    test('nothing to fix and it renders: the stale failure is cleared',
        () async {
      await save();
      replies = [
        jsonEncode({'edits': []})
      ];
      await request('POST', '/admin/benchmark-banners/repair/pagoda_demo');
      await finished();
      final job = api.benchmarkRepairJobs['pagoda_demo']!;
      expect(job.state, 'done', reason: job.detail);
      expect(job.detail, contains('Renders as it is'));
      expect(calls, 1);
      expect(renderer.failureFor('pagoda_demo'), isNull);
      expect(renderer.rendered, ['pagoda_demo']);
      expect(utf8.decode((await scenes.readScene('pagoda_demo'))!.bytes),
          original);
      expect(
          await Directory('${dir.path}/benchmark_repairs/pagoda_demo').exists(),
          isFalse);
    });
    test('a failed repair keeps what the model answered, to read', () async {
      await save();
      renderer.validationError = 'Still cannot render';
      await request('POST', '/admin/benchmark-banners/repair/pagoda_demo');
      await finished();
      final job = api.benchmarkRepairJobs['pagoda_demo']!;
      expect(job.state, 'failed');
      expect(job.toJson()['hasReplies'], isTrue);
      expect(job.replies, hasLength(kRepairMaxAttempts));
      expect(job.replies.first, startsWith('--- Attempt 1 ---'));
      expect(job.replies.first, contains('fixed()'));
    });
    test('nothing to fix and it still fails: stops after one call', () async {
      await save();
      replies = [
        jsonEncode({'edits': []})
      ];
      renderer.validationError = 'blank frame (solid colour)';
      await request('POST', '/admin/benchmark-banners/repair/pagoda_demo');
      await finished();
      final job = api.benchmarkRepairJobs['pagoda_demo']!;
      expect(job.state, 'failed');
      expect(job.detail, contains('found nothing it could fix'));
      expect(job.detail, contains('blank frame'));
      expect(calls, 1);
      expect(renderer.failureFor('pagoda_demo'), isNotNull);
    });
    test('adding a pagoda with an API key sends the expanded default prompt',
        () async {
      const path = '/admin/benchmarks/generate';
      final completion = jsonEncode({
        'choices': [
          {
            'delta': {'content': original},
            'finish_reason': 'stop',
          },
        ],
        'usage': {'prompt_tokens': 3000, 'completion_tokens': 45000},
      });
      final upstream = _BenchmarkPromptRequest(
        respond: (_) => _BenchmarkPromptResponse(
            HttpStatus.ok, 'data: $completion\n\ndata: [DONE]\n\n'),
      );
      await HttpOverrides.runZoned(() async {
        final state = await request('GET', path);
        final pagoda = (state['tests'] as List)
            .cast<Map>()
            .singleWhere((test) => test['kind'] == 'pagoda');
        final run = await request('POST', path, body: {
          'upstream': 'openrouter',
          'model': 'mistralai/mistral-nemo',
          'kind': 'pagoda',
          'name': 'Nemo',
          'vendor': 'mistralai',
          'prompt': '',
        });
        expect(run['httpStatus'], 200, reason: '$run');

        Map job;
        final deadline = DateTime.now().add(const Duration(seconds: 5));
        do {
          final status = await request('GET', path);
          job = (status['jobs'] as List)
              .cast<Map>()
              .singleWhere((job) => job['id'] == run['id']);
          if (job['hasResult'] == true) break;
          await Future<void>.delayed(const Duration(milliseconds: 20));
        } while (DateTime.now().isBefore(deadline));
        expect(job['hasResult'], isTrue, reason: '$job');
        // Dismiss waits for the queued state writes before teardown deletes
        // the directory.
        final dismissed = await request('POST', '$path/${run['id']}/dismiss');
        expect(dismissed['httpStatus'], 200, reason: '$dismissed');
        expect(job['resultStatus'], 'PASS', reason: '$job');
        // What it was billed feeds the next estimate.
        expect(await BenchmarkRunLog('${dir.path}/benchmark_run_log.json').runs(), [
          (
            kind: 'pagoda',
            model: benchmarkModelKey('mistralai/mistral-nemo'),
            effort: '',
            output: 45000,
          ),
        ]);
        double factor(Map state) => (((state['costModel'] as Map)['models']
            as Map)[benchmarkModelKey('mistralai/mistral-nemo')] as num)
            .toDouble();
        expect(factor(await request('GET', path)), greaterThan(factor(state)));

        final body =
            await upstream.body.future.timeout(const Duration(seconds: 5));
        final message = (body['messages'] as List).single as Map;
        expect(message['content'], benchmarkPromptFor('pagoda'));
        expect(message['content'], pagoda['prompt']);
        expect(message['content'], contains('160×130 voxels'));
        expect(message['content'], contains('sea of clouds'));
        expect(message['content'], contains('five-story pagoda'));
        expect(
            message['content'], contains('Spring / Summer / Autumn / Winter'));
      }, createHttpClient: (_) => _BenchmarkPromptClient(upstream));
    });
    test('multi-test reruns replace only the matching model and effort',
        () async {
      const path = '/admin/benchmarks/generate';
      const existingId = 'pagoda_v1_nemo_high';
      await scenes.saveUpload(
        kind: 'pagoda',
        id: existingId,
        model: 'Nemo (High)',
        vendor: 'mistralai',
        description: 'Existing high-effort entry',
        bytes: utf8.encode(original),
      );

      Future<Map> run(String effort, String page,
          {String model = 'mistralai/mistral-nemo',
          Completer<void>? started,
          Future<void>? holdReply}) async {
        final completion = jsonEncode({
          'choices': [
            {
              'delta': {'content': page},
              'finish_reason': 'stop',
            },
          ],
        });
        return HttpOverrides.runZoned(() async {
          final queued = await request('POST', path, body: {
            'multi': true,
            'upstream': 'openrouter',
            'model': model,
            'name': 'Nemo',
            'vendor': 'mistralai',
            'kinds': ['pagoda'],
            'efforts': [effort],
            'skipTested': false,
            'maxTokens': 8000,
          });
          expect(queued['httpStatus'], 200, reason: '$queued');
          final job = (queued['jobs'] as List).single as Map;
          final resultPath = '$path/${job['id']}';
          final deadline = DateTime.now().add(const Duration(seconds: 5));
          Map result;
          do {
            result = await request('GET', '$resultPath/result');
            if (result['httpStatus'] == 200) break;
            await Future<void>.delayed(const Duration(milliseconds: 20));
          } while (DateTime.now().isBefore(deadline));
          expect(result['httpStatus'], 200, reason: '$result');
          await request('POST', '$resultPath/dismiss');
          return result;
        }, createHttpClient: (_) {
          return _BenchmarkPromptClient(_BenchmarkPromptRequest(
            respond: (_) async {
              started?.complete();
              await holdReply;
              return _BenchmarkPromptResponse(
                  HttpStatus.ok, 'data: $completion\n\ndata: [DONE]\n\n');
            },
          ));
        });
      }

      final newest = original.replaceFirst('broken()', 'newest()');
      final high = await run('high', newest);
      expect(high['resultStatus'], 'PASS');
      expect(high['sceneId'], existingId);
      expect((await scenes.list()).map((e) => e.id), ['pagoda_demo', existingId]);

      final invalid = await run('high', 'No scene');
      expect(invalid['resultStatus'], 'INVALID_OUTPUT');
      expect((await scenes.readScene(existingId))?.bytes, utf8.encode(newest));

      final defaultEffort = await run('', original);
      final off = await run('none', original);
      expect(off['sceneId'], isNot(defaultEffort['sceneId']));
      final newOff = await run('none', newest);
      expect(newOff['resultStatus'], 'PASS');
      expect(newOff['sceneId'], off['sceneId']);
      expect((await scenes.readScene(defaultEffort['sceneId'] as String))?.bytes,
          utf8.encode(original));
      expect((await scenes.readScene(off['sceneId'] as String))?.bytes,
          utf8.encode(newest));

      final olderStarted = Completer<void>();
      final releaseOlder = Completer<void>();
      final older = run('medium', original,
          started: olderStarted, holdReply: releaseOlder.future);
      Map newer;
      Map superseded;
      try {
        await olderStarted.future.timeout(const Duration(seconds: 5));
        newer = await run('medium', newest, model: 'mistralai/mistral-nemo:free');
      } finally {
        releaseOlder.complete();
        superseded = await older;
      }
      expect(superseded['sceneId'], newer['sceneId']);
      expect(superseded['resultStatus'], 'SUPERSEDED');
      expect(newer['resultStatus'], 'PASS');
      expect((await scenes.readScene(newer['sceneId'] as String))?.bytes,
          utf8.encode(newest));
    });
    test('Azure Phi retries a stopped partial page and saves the valid scene',
        () async {
      api = await createApi(directProviders: true);
      const path = '/admin/benchmarks/generate';
      final prompts = <String>[];
      HttpClientResponse respond(Map<String, dynamic> body) {
        final message = (body['messages'] as List).single as Map;
        prompts.add(message['content'] as String);
        final completion = jsonEncode({
          'choices': [
            {
              'delta': {
                'content': prompts.length == 1 ? '<html><body>' : original,
              },
              'finish_reason': 'stop',
            },
          ],
        });
        return _BenchmarkPromptResponse(
            HttpStatus.ok, 'data: $completion\n\ndata: [DONE]\n\n');
      }

      await HttpOverrides.runZoned(() async {
        final run = await request('POST', path, body: {
          'upstream': 'azure',
          'model': 'Phi-4-mini-instruct',
          'kind': 'pagoda',
          'name': 'Phi-4-mini-instruct (Low)',
          'vendor': 'microsoft',
          'effort': 'low',
          'maxTokens': 2000,
        });
        expect(run['httpStatus'], 200, reason: '$run');
        Map result = {};
        final deadline = DateTime.now().add(const Duration(seconds: 5));
        do {
          result = await request('GET', '$path/${run['id']}/result');
          if (result['httpStatus'] == 200) break;
          await Future<void>.delayed(const Duration(milliseconds: 20));
        } while (DateTime.now().isBefore(deadline));

        expect(result['httpStatus'], 200, reason: '$result');
        expect(result['resultStatus'], 'PASS');
        expect(result['finishReason'], 'stop');
        expect(result['compactAttempt'], 1);
        expect(result['continuations'], 0);
        expect(prompts, hasLength(2));
        expect(prompts.first, benchmarkPromptFor('pagoda'));
        expect(prompts.last, contains('Missing closing </html>'));
        final scene = await scenes.readScene(run['sceneId'] as String);
        expect(scene?.bytes, utf8.encode(original));
      },
          createHttpClient: (_) => _BenchmarkPromptClient(
              _BenchmarkPromptRequest(respond: respond)));
    });
    group('a failed run tries again', () {
      String script(String code) => '<!DOCTYPE html><html><body>'
          '<script type="text/x-python" id="benchmark-document">\n$code\n'
          '</script></body></html>';

      /// Runs the Word test against a model that sends [replies] in turn
      /// (the last one forever); returns its result and the prompts sent.
      Future<(Map, List<String>)> run(
          List<({String text, String finish})> replies,
          {String kind = 'word_document', String? blenderJobsDir}) async {
        scenes =
            await AiBenchmarkStore.open(dir.path, documents: _PickyRunner());
        api = await createApi(
            directProviders: true, blenderJobsDir: blenderJobsDir);
        const path = '/admin/benchmarks/generate';
        final prompts = <String>[];
        HttpClientResponse respond(Map<String, dynamic> body) {
          prompts.add(((body['messages'] as List).single as Map)['content']
              as String);
          final reply = replies[prompts.length <= replies.length
              ? prompts.length - 1
              : replies.length - 1];
          final completion = jsonEncode({
            'choices': [
              {
                'delta': {'content': reply.text},
                'finish_reason': reply.finish,
              },
            ],
            'usage': {
              'prompt_tokens': 10,
              'completion_tokens': 5,
              'total_tokens': 15,
            },
          });
          return _BenchmarkPromptResponse(
              HttpStatus.ok, 'data: $completion\n\ndata: [DONE]\n\n');
        }

        return HttpOverrides.runZoned(() async {
          final run = await request('POST', path, body: {
            'upstream': 'openrouter',
            'model': 'mistralai/mistral-nemo',
            'kind': kind,
            'name': 'Nemo',
            'vendor': 'mistralai',
            'prompt': '',
          });
          if (run['httpStatus'] == 409) return (run, prompts);
          expect(run['httpStatus'], 200, reason: '$run');
          Map result = {};
          final deadline = DateTime.now().add(const Duration(seconds: 15));
          do {
            result = await request('GET', '$path/${run['id']}/result');
            if (result['httpStatus'] == 200) break;
            await Future<void>.delayed(const Duration(milliseconds: 20));
          } while (DateTime.now().isBefore(deadline));
          await request('POST', '$path/${run['id']}/dismiss');
          return (result, prompts);
        },
            createHttpClient: (_) => _BenchmarkPromptClient(
                _BenchmarkPromptRequest(respond: respond)));
      }

      test('a script that failed goes back with its error', () async {
        final (result, prompts) = await run([
          (text: script('broken()'), finish: 'stop'),
          (text: script('works()'), finish: 'stop'),
        ]);
        expect(result['resultStatus'], 'PASS', reason: '$result');
        expect(result['buildFixes'], 1);
        expect(result['tokens'], 30);
        expect(prompts, hasLength(2));
        expect(prompts.first, benchmarkPromptFor('word_document'));
        expect(prompts.last, startsWith(prompts.first));
        expect(prompts.last, contains('NameError: broken'));
        expect(prompts.last, contains('> 1: broken()'));
        final entry = (await scenes.editableEntries())
            .singleWhere((e) => e['kind'] == 'word_document');
        expect(entry['description'], contains('script fixed after an error'));
      });

      test('a model that thinks its output limit away gets its planning back',
          () async {
        api = await createApi(directProviders: true);
        await api.aiCatalog.updatePrices([
          AiModel(
            id: 'subquadratic/subq-savant-1.5',
            slug: 'subq-savant-1.5',
            name: 'SubQ Savant 1.5',
            vendor: 'subquadratic',
            vendorName: 'Subquadratic',
            updatedAtMs: 1,
            contextTokens: 4194304,
            maxOutputTokens: 32768,
            supportedEfforts: const [
              'max', 'xhigh', 'high', 'medium', 'low', 'minimal',
            ],
          ),
        ]);
        const path = '/admin/benchmarks/generate';
        final efforts = <String?>[];
        final prompts = <String>[];
        final page = '<!DOCTYPE html>\n<html><body><canvas></canvas><script>\n'
            '${[for (var i = 0; i < 40; i++) 'const part$i = $i;'].join('\n')}\n';
        HttpClientResponse respond(Map<String, dynamic> body) {
          final reasoning = body['reasoning'] as Map?;
          if (reasoning?['enabled'] == false) {
            return _BenchmarkPromptResponse(
                HttpStatus.badRequest,
                jsonEncode({
                  'error': {'message': 'Reasoning is mandatory'}
                }));
          }
          final prompt =
              ((body['messages'] as List).last as Map)['content'] as String;
          if (body['stream'] != true) {
            return _BenchmarkPromptResponse(
                HttpStatus.ok,
                jsonEncode({
                  'choices': [
                    {
                      'message': {'content': '- a short summary'},
                      'finish_reason': 'stop'
                    }
                  ],
                }));
          }
          prompts.add(prompt);
          efforts.add(reasoning?['effort'] as String?);
          final writes = reasoning?['effort'] == 'minimal';
          final (String thought, String text, String finish) = !writes
              ? ('FIRST DECISION\n${'plan more\n' * 5000}', '', 'length')
              : prompt.contains('WRITTEN SO FAR')
                  ? ('', 'draw();\n</script></body></html>', 'stop')
                  : ('', page, 'length');
          return _BenchmarkPromptResponse(
              HttpStatus.ok,
              'data: ${jsonEncode({
                    'choices': [
                      {
                        'delta': {'reasoning': thought, 'content': text},
                        'finish_reason': finish,
                      },
                    ],
                    'usage': {
                      'prompt_tokens': 3169,
                      'completion_tokens': 32768,
                      'total_tokens': 35937,
                    },
                  })}\n\ndata: [DONE]\n\n');
        }

        final result = await HttpOverrides.runZoned(() async {
          final run = await request('POST', path, body: {
            'upstream': 'openrouter',
            'model': 'subquadratic/subq-savant-1.5',
            'kind': 'pagoda',
            'name': 'SubQ Savant 1.5',
            'vendor': 'openai',
            'prompt': '',
          });
          expect(run['httpStatus'], 200, reason: '$run');
          Map result = {};
          final deadline = DateTime.now().add(const Duration(seconds: 15));
          do {
            result = await request('GET', '$path/${run['id']}/result');
            if (result['httpStatus'] == 200) break;
            await Future<void>.delayed(const Duration(milliseconds: 20));
          } while (DateTime.now().isBefore(deadline));
          await request('POST', '$path/${run['id']}/dismiss');
          return result;
        },
            createHttpClient: (_) => _BenchmarkPromptClient(
                _BenchmarkPromptRequest(respond: respond)));
        expect(efforts, [null, 'minimal', 'minimal']);
        expect(prompts[1], contains('FIRST DECISION'));
        expect(prompts[2], contains('- a short summary'));
        expect(prompts[2], contains('part39'));
        expect(result['resultStatus'], 'PASS', reason: '$result');
      });

      for (final (ownKey, gone) in [(false, false), (true, false), (true, true)]) {
      test('a tool test asks the model for steps and ScaleDown for the calls'
          '${ownKey ? ', on its own API with a ScaleDown key' : ''}'
          '${gone ? ', until that has lost its model' : ''}',
          () async {
        scenes =
            await AiBenchmarkStore.open(dir.path, documents: _PickyRunner());
        renderer =
            RepairRenderer(dataDir: dir.path, rendererUrl: 'http://renderer');
        final blenderDir = await Directory('${dir.path}/blender_tools').create();
        await File('${blenderDir.path}/status.json').writeAsString(jsonEncode(
            {'updatedAtMs': DateTime.now().millisecondsSinceEpoch}));
        api = await createApi(
            blenderJobsDir: blenderDir.path,
            scaleDownApiKey: ownKey ? 'test-scaledown-key' : null);
        const path = '/admin/benchmarks/generate';
        final requests = <_BenchmarkPromptRequest>[];
        final sent = <Map<String, dynamic>>[];
        // ScaleDown's own API has to answer at once here: the first time it
        // doesn't, the rest of the run goes to OpenRouter.
        var turns = 0, busy = !ownKey || gone;
        HttpClientResponse respond(Map<String, dynamic> body) {
          sent.add(body);
          if (body['model'] == 'mistralai/mistral-nemo') {
            final text = turns++ == 0
                ? 'Starting.\n### Step\nCreate map.svg.\n```json\n'
                    '{"colors":[{"name":"navy","value":"#0B1D3A"}],'
                    '"heading_font":"Cambria","body_font":"Calibri"}\n```\n'
                    '### Step\nWrite map.svg.\n```svg\n<svg></svg>\n```\n'
                : '### Step\nFinish.\n';
            return _BenchmarkPromptResponse(
                HttpStatus.ok,
                'data: ${jsonEncode({
                      'choices': [
                        {
                          'delta': {'reasoning': 'Hm.', 'content': text},
                          'finish_reason': 'stop',
                        },
                      ],
                      'usage': {
                        'prompt_tokens': 100,
                        'completion_tokens': 20,
                        'total_tokens': 120,
                      },
                    })}\n\ndata: [DONE]\n\n');
          }
          if (gone && body['model'] == 'toolcall-fast') {
            return _BenchmarkPromptResponse(HttpStatus.notFound,
                '{"error":{"message":"The model \'toolcall-fast\' does not exist"}}');
          }
          // The free models are busy now and then.
          if (busy) {
            busy = false;
            return _BenchmarkPromptResponse(
                HttpStatus.ok, '{"choices":[{"message":{}}]}');
          }
          final step = '${((body['messages'] as List).last as Map)['content']}';
          final (name, args) = step.startsWith('STEP 1')
              ? (
                  'make_calls',
                  {
                    'calls': [
                      {
                        'step': 1,
                        'tool': 'create_file',
                        'file': 'map.svg',
                        'title': 'Map',
                      },
                      {'step': 2, 'tool': 'write_file', 'file': 'map.svg'},
                    ],
                  }
                )
              : ('finish', {'summary': 'Done.'});
          return _BenchmarkPromptResponse(
              HttpStatus.ok,
              jsonEncode({
                'choices': [
                  {
                    'message': {
                      'tool_calls': [
                        {
                          'function': {
                            'name': name,
                            'arguments': jsonEncode(args),
                          },
                        },
                      ],
                    },
                  },
                ],
              }));
        }

        final result = await HttpOverrides.runZoned(() async {
          final refused = await request('POST', path, body: {
            'upstream': 'openrouter',
            'model': 'mistralai/mistral-nemo:batch',
            'kind': 'scaledown_transit',
            'name': 'Nemo',
            'vendor': 'mistralai',
          });
          expect(refused['httpStatus'], 409, reason: '$refused');
          final run = await request('POST', path, body: {
            'upstream': 'openrouter',
            'model': 'mistralai/mistral-nemo',
            'kind': 'scaledown_transit',
            'name': 'Nemo',
            'vendor': 'mistralai',
          });
          expect(run['httpStatus'], 200, reason: '$run');
          Map result = {};
          final deadline = DateTime.now().add(const Duration(seconds: 40));
          do {
            result = await request('GET', '$path/${run['id']}/result');
            if (result['httpStatus'] == 200) break;
            await Future<void>.delayed(const Duration(milliseconds: 50));
          } while (DateTime.now().isBefore(deadline));
          await request('POST', '$path/${run['id']}/dismiss');
          return result;
        },
            createHttpClient: (_) {
              final request = _BenchmarkPromptRequest(respond: respond);
              requests.add(request);
              return _BenchmarkPromptClient(request);
            });
        expect(result['resultStatus'], 'INCOMPLETE', reason: '$result');
        expect(result['upstreamRetries'], gone ? 2 : (ownKey ? 0 : 1));
        final main = sent.where((b) => b['stream'] == true).toList();
        expect(main.first.containsKey('tools'), isFalse);
        expect((main.first['messages'] as List).last['content'],
            benchmarkPromptFor('scaledown_transit'));
        expect(result['tokens'], 120 * main.length);
        final helper = sent.where((b) => b['stream'] != true).toList();
        expect(helper.first['model'],
            ownKey ? 'toolcall-fast' : 'scaledown/toolcall-fast:free');
        if (gone) {
          expect(helper.where((b) => b['model'] == 'toolcall-fast'),
              hasLength(1));
          expect(helper[1]['model'], 'scaledown/toolcall-fast:free');
        }
        for (final r in requests.where((r) => r.postedTo != null)) {
          final asked = await r.body.future;
          final toScaleDown = ownKey &&
              asked['stream'] != true &&
              (!gone || asked['model'] == 'toolcall-fast');
          expect(r.postedTo!.host,
              toScaleDown ? 'api.scaledown.ai' : 'openrouter.ai');
          expect(r.headers.value('x-api-key'),
              toScaleDown ? 'test-scaledown-key' : null);
          expect(r.headers.value('authorization'),
              toScaleDown ? null : 'Bearer fake-test-key');
        }
        expect(helper.first['tool_choice'], 'required');
        expect('${helper.first['messages']}', isNot(contains('#0B1D3A')));
        final entry = (await scenes.editableEntries())
            .singleWhere((e) => e['kind'] == 'scaledown_transit');
        expect(entry['description'], contains('tool calls by ScaleDown'));
        final page = utf8.decode(
            (await scenes.readScene(entry['id'] as String))!.bytes);
        expect(page, contains('id="luma-replay"'));
      }, timeout: const Timeout(Duration(minutes: 2)));
      }

      group('the cathedral', () {
        String blender(String code) => '<!DOCTYPE html><html><body>'
            '<script type="text/x-blender-python">\nimport bpy\n$code\n'
            '</script></body></html>';
        final glb = [...ascii.encode('glTF'), ...List.filled(16, 0)];
        late Directory jobs;
        late Timer runner;
        late List<String> built;

        /// Stands in for blender-runner: a script with `broken` fails.
        setUp(() async {
          jobs = await Directory('${dir.path}/blender').create();
          built = [];
          await File('${jobs.path}/status.json').writeAsString(jsonEncode(
              {'updatedAtMs': DateTime.now().millisecondsSinceEpoch}));
          runner = Timer.periodic(const Duration(milliseconds: 20), (_) {
            for (final f in jobs.listSync().whereType<File>()) {
              final name = f.uri.pathSegments.last;
              if (!name.endsWith('.job.py')) continue;
              final source = f.readAsStringSync();
              f.deleteSync();
              built.add(source);
              final out = '${jobs.path}/${name.split('.').first}';
              final tmp = File('$out.part');
              if (source.contains('broken')) {
                tmp.writeAsStringSync('NameError: broken');
                tmp.renameSync('$out.error.txt');
              } else {
                tmp.writeAsBytesSync(glb);
                tmp.renameSync('$out.glb');
              }
            }
          });
        });
        tearDown(() => runner.cancel());

        test('is built in Blender, with a failed script sent back', () async {
          final (result, prompts) = await run([
            (text: blender('broken()'), finish: 'stop'),
            (text: blender('works()'), finish: 'stop'),
          ], kind: 'cathedral', blenderJobsDir: jobs.path);
          expect(result['resultStatus'], 'PASS', reason: '$result');
          expect(result['buildFixes'], 1);
          expect(prompts, hasLength(2));
          expect(prompts.first, benchmarkPromptFor('cathedral'));
          expect(prompts.last, startsWith(prompts.first));
          expect(prompts.last, contains('NameError: broken'));
          expect(built.last, contains('works()'));
          expect(built.last.trimRight(), endsWith(kBlenderSceneMarker));
          final entry = (await scenes.editableEntries())
              .singleWhere((e) => e['kind'] == 'cathedral');
          expect(entry['model'], 'Nemo');
          expect(entry['description'], contains('script fixed after an error'));
          final scene = await scenes.readScene(entry['id'] as String);
          expect(scene!.bytes, glb);
        });

        test('that never builds fails after the last fix', () async {
          final (result, prompts) = await run(
              [(text: blender('broken()'), finish: 'stop')],
              kind: 'cathedral', blenderJobsDir: jobs.path);
          expect(result['resultStatus'], 'BLENDER_ERROR', reason: '$result');
          expect(prompts, hasLength(1 + kDocumentMaxFixes));
        });

        test('is refused before any model call without a runner', () async {
          await File('${jobs.path}/status.json').delete();
          final (result, prompts) = await run(
              [(text: blender('works()'), finish: 'stop')],
              kind: 'cathedral', blenderJobsDir: jobs.path);
          expect(result['httpStatus'], 409);
          expect('$result', contains('blender-runner'));
          expect(prompts, isEmpty);
        });
      });

      test('a script that never works fails after the last fix', () async {
        final (result, prompts) =
            await run([(text: script('broken()'), finish: 'stop')]);
        expect(result['resultStatus'], 'INVALID_OUTPUT', reason: '$result');
        expect(result['error'], contains('NameError: broken'));
        expect(prompts, hasLength(1 + kDocumentMaxFixes));
      });

      test('a filtered reply is asked for again, twice at most', () async {
        final filtered = (text: '<!DOCTYPE html>', finish: 'content_filter');
        final (result, prompts) =
            await run([filtered, (text: script('works()'), finish: 'stop')]);
        expect(result['resultStatus'], 'PASS', reason: '$result');
        expect(result['filterRetries'], 1);
        expect(prompts.toSet(), {benchmarkPromptFor('word_document')});
        final (failed, tries) = await run([filtered]);
        expect(failed['resultStatus'], 'CONTENT_FILTERED', reason: '$failed');
        expect(tries, hasLength(1 + kBenchmarkMaxFilterRetries));
      });
    });
    test('Ling Pagoda efforts wait for the same free route and its reset',
        () async {
      final efforts = <String>[];
      final started = <DateTime>[];
      late DateTime reset;
      HttpClientResponse respond(Map<String, dynamic> body) {
        efforts.add(body['reasoning']['effort'] as String);
        started.add(DateTime.now());
        if (efforts.length == 1) {
          reset = DateTime.now().add(const Duration(seconds: 1));
          return _BenchmarkPromptResponse(
              HttpStatus.tooManyRequests,
              jsonEncode({
                'error': {
                  'message': 'Rate limit exceeded: free-models-per-min.',
                  'code': 429,
                  'metadata': {
                    'limit_source': 'openrouter_free_tier_per_minute',
                    'headers': {
                      'X-RateLimit-Reset': '${reset.millisecondsSinceEpoch}'
                    },
                  },
                },
              }));
        }
        final completion = jsonEncode({
          'choices': [
            {
              'delta': {'content': original},
              'finish_reason': 'stop'
            },
          ],
        });
        return _BenchmarkPromptResponse(
            HttpStatus.ok, 'data: $completion\n\ndata: [DONE]\n\n');
      }

      final ids = <String>{};
      const path = '/admin/benchmarks/generate';
      Future<List<Map>> jobs() async => [
            for (final job in (await request('GET', path))['jobs'] as List)
              if (ids.contains(job['id'])) job as Map,
          ];

      await HttpOverrides.runZoned(() async {
        final response = await request('POST', path, body: {
          'upstream': 'openrouter',
          'model': 'inclusionai/ling-3.2-flash:free',
          'name': 'Ling 3.2 Flash (free)',
          'multi': true,
          'efforts': ['xhigh', 'low'],
          'kinds': ['pagoda'],
        });
        expect(response['httpStatus'], 200, reason: '$response');
        final runs = (response['jobs'] as List).cast<Map>();
        ids.addAll(runs.map((job) => job['id'] as String));
        try {
          expect(runs.map((job) => job['waiting']), [false, true]);
          final deadline = DateTime.now().add(const Duration(seconds: 8));
          var sawCooldown = false;
          List<Map> state;
          do {
            state = await jobs();
            final rateLimited =
                state.where((j) => j['phase'] == 'rate_limited');
            if (rateLimited.isNotEmpty) {
              final retry = rateLimited.single;
              expect(retry['effort'], 'xhigh');
              expect(retry['retryReason'], contains('free-models-per-min'));
              expect(retry['retryAtMs'],
                  greaterThanOrEqualTo(reset.millisecondsSinceEpoch));
              expect(state.singleWhere((j) => j['effort'] == 'low')['waiting'],
                  isTrue);
              sawCooldown = true;
            }
            if (state.every((job) => job['status'] != 'running')) break;
            await Future<void>.delayed(const Duration(milliseconds: 20));
          } while (DateTime.now().isBefore(deadline));
          expect(sawCooldown, isTrue);
          expect(efforts, ['xhigh', 'xhigh', 'low']);
          expect(started[1].isBefore(reset), isFalse);
          expect(state.map((job) => job['resultStatus']), everyElement('PASS'));
        } finally {
          for (final job in await jobs()) {
            if (job['status'] == 'running') {
              await request('POST', '$path/${job['id']}/stop');
            }
          }
          for (var n = 0; n < 100; n++) {
            final remaining = await jobs();
            if (remaining.every((job) => job['status'] != 'running')) break;
            await Future<void>.delayed(const Duration(milliseconds: 20));
          }
          for (final job in await jobs()) {
            await request('POST', '$path/${job['id']}/dismiss');
          }
        }
      },
          createHttpClient: (_) => _BenchmarkPromptClient(
              _BenchmarkPromptRequest(respond: respond)));
    });
    test('a scored test already done in part one is only asked part two',
        () async {
      const kind = 'security_review';
      Future<void> partOneReport(String id, String model) =>
          scenes.saveUpload(
              kind: kind,
              id: id,
              model: model,
              vendor: '',
              description: 'API · Generated from the admin dashboard: '
                  'OpenRouter · mistralai/mistral-nemo.',
              bytes: utf8.encode(renderBenchmarkTask(
                      kind, benchmarkTaskPartOneAnswers[kind]!)
                  .replaceFirst('&quot;set&quot;:$benchmarkTaskSet,',
                      '&quot;set&quot;:$benchmarkTaskPartOneSet,')));
      await partOneReport('security_review_nemo', 'Nemo');
      await partOneReport('security_review_other', 'Other');
      final prompts = <String>[];
      HttpClientResponse respond(Map<String, dynamic> body) {
        final prompt =
            ((body['messages'] as List).last as Map)['content'] as String;
        prompts.add(prompt);
        final completion = jsonEncode({
          'choices': [
            {
              'delta': {
                'content': benchmarkTaskAnswerPage(
                    benchmarkTaskHardReferenceAnswers[kind]!)
              },
              'finish_reason': 'stop'
            },
          ],
        });
        return _BenchmarkPromptResponse(
            HttpStatus.ok, 'data: $completion\n\ndata: [DONE]\n\n');
      }

      const path = '/admin/benchmarks/generate';
      Future<Map> run(String model, String name) async {
        final started = await request('POST', path, body: {
          'upstream': 'openrouter',
          'model': model,
          'name': name,
          'multi': true,
          'efforts': [''],
          'kinds': [kind],
          'skipTested': false,
        });
        expect(started['httpStatus'], 200, reason: '$started');
        final id = ((started['jobs'] as List).single as Map)['id'];
        for (var n = 0;; n++) {
          final job = ((await request('GET', path))['jobs'] as List)
              .cast<Map>()
              .singleWhere((j) => j['id'] == id);
          if (job['status'] != 'running' || n == 400) {
            await request('POST', '$path/$id/dismiss');
            return job;
          }
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      }

      await HttpOverrides.runZoned(() async {
        final same = await run('mistralai/mistral-nemo', 'Nemo');
        expect(same['resultStatus'], 'PASS', reason: '$same');
        expect(same['partTwoOnly'], isTrue);
        expect(same['sceneId'], 'security_review_nemo');
        expect(same['validation'], '71 of 71 scored checks passed');
        expect(prompts.single, benchmarkTaskPartTwoPrompt(kind));
        final page = await scenes.readScene('security_review_nemo');
        expect(benchmarkTaskScore(utf8.decode(page!.bytes)),
            (passed: 71, total: 71));

        // Another model behind the same name has to do the whole test.
        final other = await run('mistralai/mistral-large', 'Other');
        expect(other['partTwoOnly'], isFalse);
        expect(prompts.last, benchmarkPromptFor(kind));
        expect(other['validation'], '38 of 71 scored checks passed');
      },
          createHttpClient: (_) => _BenchmarkPromptClient(
              _BenchmarkPromptRequest(respond: respond)));
    });
    test('regenerating checks the test exists, matches and is not busy',
        () async {
      await save();
      Future<Map> regen(String id, String kind) =>
          request('POST', '/admin/benchmarks/generate', body: {
            'upstream': 'openrouter',
            'model': 'mistralai/mistral-nemo',
            'effort': '',
            'kind': kind,
            'replaceId': id,
          });
      final missing = await regen('pagoda_nobody', 'pagoda');
      expect(missing['httpStatus'], 404, reason: '$missing');
      final wrongKind = await regen('pagoda_demo', 'galaxy');
      expect(wrongKind['httpStatus'], 400, reason: '$wrongKind');
      expect(wrongKind['message'], contains('is a pagoda test'));
      hold = Completer<void>();
      await request('POST', '/admin/benchmark-banners/repair/pagoda_demo');
      final busy = await regen('pagoda_demo', 'pagoda');
      expect(busy['httpStatus'], 409, reason: '$busy');
      hold!.complete();
      await finished();
    });
    test('multi-test queues every test at every effort, one run per model',
        () async {
      final previous = HttpOverrides.current;
      HttpOverrides.global = _OfflineHttp();
      final ids = <String>{};
      List<Map> ours(Map state) => [
            for (final j in (state['jobs'] as List).cast<Map>())
              if (ids.contains(j['id'])) j
          ];
      try {
        Future<Map> multi(Map<String, Object?> extra) =>
            request('POST', '/admin/benchmarks/generate', body: {
              'multi': true,
              'upstream': 'openrouter',
              'model': 'mistralai/mistral-nemo',
              'name': 'Nemo',
              'vendor': 'mistralai',
              ...extra,
            });
        final noEffort = await multi({
          'efforts': [],
          'kinds': ['pagoda']
        });
        expect(noEffort['httpStatus'], 400, reason: '$noEffort');
        final regen = await multi({
          'efforts': ['low'],
          'kinds': ['pagoda'],
          'replaceId': 'pagoda_demo',
        });
        expect(regen['httpStatus'], 400, reason: '$regen');

        final queued = await multi({
          'efforts': ['low', 'high', ''],
          'kinds': ['pagoda', 'galaxy'],
        });
        expect(queued['httpStatus'], 200, reason: '$queued');
        expect(queued['count'], 6);
        final jobs = (queued['jobs'] as List).cast<Map>();
        ids.addAll([for (final j in jobs) j['id'] as String]);
        expect(ids, hasLength(6));
        expect([
          for (final j in jobs) '${j['name']} · ${j['kind']}'
        ], [
          'Nemo (Low) · pagoda',
          'Nemo (Low) · galaxy',
          'Nemo (High) · pagoda',
          'Nemo (High) · galaxy',
          'Nemo · pagoda',
          'Nemo · galaxy',
        ]);
        expect({for (final j in jobs) j['sceneId']}, hasLength(6));
        // No max output given: no cap is sent, and compact retries are on.
        expect([for (final j in jobs) j['outputCapSent']], everyElement(false));
        expect([for (final j in jobs) j['autoCompact']], everyElement(true));
        // One worker per model: all six share one, so only the first runs.
        expect([for (final j in jobs) j['waiting']],
            [false, true, true, true, true, true]);

        final cancelled =
            await request('POST', '/admin/benchmarks/generate/cancel-queued');
        expect(cancelled['httpStatus'], 200, reason: '$cancelled');
        final after = ours(await request('GET', '/admin/benchmarks/generate'));
        expect(after.where((j) => j['waiting'] == true), isEmpty);

        // Skipping what is already tested: the roster has a pagoda test
        // for "Original model" at the model's default effort.
        final state = await request('GET', '/admin/benchmarks/generate');
        expect(state['tested'], contains('pagoda|original model'));
        final allTested = await multi({
          'name': 'Original model',
          'efforts': [''],
          'kinds': ['pagoda'],
          'skipTested': true,
        });
        expect(allTested['httpStatus'], 409, reason: '$allTested');
        final rest = await multi({
          'name': 'Original model',
          'efforts': [''],
          'kinds': ['pagoda', 'galaxy'],
          'skipTested': true,
        });
        expect(rest['httpStatus'], 200, reason: '$rest');
        expect(rest['count'], 1);
        expect(rest['skipped'], 1);
        final restJobs = (rest['jobs'] as List).cast<Map>();
        ids.addAll([for (final j in restJobs) j['id'] as String]);
        expect(restJobs.single['kind'], 'galaxy');
      } finally {
        var state = await request('GET', '/admin/benchmarks/generate');
        for (final j in ours(state)) {
          if (j['status'] == 'running') {
            await request('POST', '/admin/benchmarks/generate/${j['id']}/stop');
          }
        }
        for (var n = 0;
            n < 300 && ours(state).any((j) => j['status'] == 'running');
            n++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          state = await request('GET', '/admin/benchmarks/generate');
        }
        for (final j in ours(state)) {
          await request(
              'POST', '/admin/benchmarks/generate/${j['id']}/dismiss');
        }
        HttpOverrides.global = previous;
      }
      expect(ours(await request('GET', '/admin/benchmarks/generate')), isEmpty);
    });
    test('currently running benchmarks are pinned at the top of the list',
        () async {
      const path = '/admin/benchmarks/generate';
      final completion = jsonEncode({
        'choices': [
          {
            'delta': {'content': original},
            'finish_reason': 'stop',
          },
        ],
      });
      final started = Completer<void>();
      final holdReply = Completer<void>();
      final ids = <String>{};
      List<Map> ours(Map state) => [
            for (final j in (state['jobs'] as List).cast<Map>())
              if (ids.contains(j['id'])) j
          ];

      await HttpOverrides.runZoned(() async {
        try {
          final queued = await request('POST', path, body: {
            'multi': true,
            'upstream': 'openrouter',
            'model': 'mistralai/mistral-nemo',
            'name': 'Nemo',
            'vendor': 'mistralai',
            'kinds': ['pagoda'],
            'efforts': ['low', 'high', ''],
            'skipTested': false,
          });
          expect(queued['httpStatus'], 200, reason: '$queued');
          final queuedJobs = (queued['jobs'] as List).cast<Map>();
          ids.addAll([for (final j in queuedJobs) j['id'] as String]);
          await started.future.timeout(const Duration(seconds: 5));

          // Start a second model after the multi-test and let it finish so
          // both queued and newer finished runs exist alongside the running one.
          final quick = await request('POST', path, body: {
            'upstream': 'openrouter',
            'model': 'openai/gpt-4o-mini',
            'kind': 'pagoda',
            'name': 'Quick Model',
            'vendor': 'openai',
            'prompt': '',
          });
          expect(quick['httpStatus'], 200, reason: '$quick');
          ids.add(quick['id'] as String);

          final deadline = DateTime.now().add(const Duration(seconds: 5));
          while (DateTime.now().isBefore(deadline)) {
            final state = ours(await request('GET', path));
            final done = state.firstWhere((j) => j['id'] == quick['id']);
            if (done['status'] != 'running') break;
            await Future<void>.delayed(const Duration(milliseconds: 20));
          }

          final listed = ours(await request('GET', path));
          expect(listed, hasLength(4));
          expect(listed.first['id'], queuedJobs.first['id']);
          expect(listed.first['status'], 'running');
          expect(listed.first['waiting'], isFalse);
          expect(
            listed.skip(1).map((j) => j['id']).toList(),
            [quick['id'], queuedJobs[2]['id'], queuedJobs[1]['id']],
          );
        } finally {
          if (!holdReply.isCompleted) holdReply.complete();
          await request('POST', '$path/cancel-queued');
          var state = await request('GET', path);
          for (final j in ours(state)) {
            if (j['status'] == 'running') {
              await request('POST', '$path/${j['id']}/stop');
            }
          }
          for (var n = 0;
              n < 300 && ours(state).any((j) => j['status'] == 'running');
              n++) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
            state = await request('GET', path);
          }
          for (final j in ours(state)) {
            await request('POST', '$path/${j['id']}/dismiss');
          }
        }
      },
          createHttpClient: (_) =>
              _BenchmarkPromptClient(_BenchmarkPromptRequest(
                respond: (body) async {
                  if (body['model'] == 'mistralai/mistral-nemo') {
                    if (!started.isCompleted) started.complete();
                    await holdReply.future;
                  }
                  return _BenchmarkPromptResponse(
                      HttpStatus.ok, 'data: $completion\n\ndata: [DONE]\n\n');
                },
              )));
      expect(ours(await request('GET', path)), isEmpty);
    });
    test('an edit that unbalances the brackets is dropped, not built on',
        () async {
      await save();
      String edit(String before, String after) => jsonEncode({
            'edits': [
              {'before': before, 'after': after}
            ]
          });
      replies = [
        edit('broken();', 'fixed(); function f() {'),
        edit('broken()', 'fixed()'),
      ];
      renderer.syntax = (bytes) => utf8.decode(bytes).contains('function f')
          ? (line: 1, column: 99, message: 'Unexpected end of input')
          : null;
      await request('POST', '/admin/benchmark-banners/repair/pagoda_demo');
      await finished();
      final job = api.benchmarkRepairJobs['pagoda_demo']!;
      expect(job.state, 'done', reason: job.detail);
      expect(calls, 2);
      final user = jsonDecode(
          ((sent['messages'] as List).last['content'] as String)
              .split('\n')
              .first) as Map;
      expect(htmlSent(), original);
      expect(user['renderError'], 'ReferenceError: broken is not defined');
      expect((user['previousAttempts'] as List).single,
          contains('unbalanced the brackets'));
    });
    test('a reply that cannot be applied is retried with the real error shown',
        () async {
      await save();
      replies = [
        jsonEncode({
          'edits': [
            {'before': 'not in the page', 'after': 'x'}
          ]
        }),
      ];
      await request('POST', '/admin/benchmark-banners/repair/pagoda_demo');
      await finished();
      expect(api.benchmarkRepairJobs['pagoda_demo']!.state, 'done');
      expect(calls, 2);
      final user = jsonDecode(
          ((sent['messages'] as List).last['content'] as String)
              .split('\n')
              .first) as Map;
      expect(user['renderError'], 'ReferenceError: broken is not defined');
      expect((user['previousAttempts'] as List).single,
          contains('could not be applied'));
    });
    test('the cost limit covers all attempts together', () async {
      await save();
      callCost = .2;
      renderer.validationError = 'Still cannot render';
      await request('POST', '/admin/benchmark-banners/repair/pagoda_demo');
      await finished();
      final job = api.benchmarkRepairJobs['pagoda_demo']!;
      expect(job.state, 'failed');
      expect(calls, 2);
      expect(job.detail, contains('repair limit'));
      expect(job.costUsd, closeTo(.4, 1e-9));
      expect(utf8.decode((await scenes.readScene('pagoda_demo'))!.bytes),
          original);
    });
    test('a repair that still does not parse fails without opening a browser',
        () async {
      await save();
      renderer.syntax = (bytes) => utf8.decode(bytes).contains('fixed()')
          ? (line: 4, column: 9, message: "Unexpected token '>'")
          : null;
      await request('POST', '/admin/benchmark-banners/repair/pagoda_demo');
      await finished();
      final job = api.benchmarkRepairJobs['pagoda_demo']!;
      expect(job.state, 'failed');
      expect(
          job.detail, contains('Gave up after $kRepairMaxAttempts attempts'));
      expect(renderer.validations, 0);
      expect(calls, kRepairMaxAttempts);
      expect(utf8.decode((await scenes.readScene('pagoda_demo'))!.bytes),
          original);
      expect(renderer.rendered, isEmpty);
    });
    test('a :batch model can be chosen and is not sent a max price', () async {
      await save(model: 'test/model:batch');
      final saved =
          await request('GET', '/admin/benchmark-banners/repair/settings');
      expect(saved['route']['model'], 'test/model:batch');
      await request('POST', '/admin/benchmark-banners/repair/pagoda_demo');
      await finished();
      expect(sent, isNot(contains('provider')));
    });

    test('repairs ask for low reasoning unless the settings say otherwise',
        () async {
      await save();
      await request('POST', '/admin/benchmark-banners/repair/pagoda_demo');
      await finished();
      expect(sent['reasoning'], {'effort': 'low'});
      expect(sent['provider'], isNot(contains('require_parameters')));
      expect((sent['provider'] as Map)['max_price'],
          {'prompt': 1.0, 'completion': 2.0});
      for (final (effort, expected) in [
        ('none', {'enabled': false}),
        ('high', {'effort': 'high'}),
      ]) {
        await save(effort: effort);
        final saved =
            await request('GET', '/admin/benchmark-banners/repair/settings');
        expect(saved['route']['reasoningEffort'], effort);
        renderer.recordFailure(
            'pagoda_demo', 'ReferenceError: broken is not defined');
        await scenes.saveUpload(
            kind: 'pagoda',
            id: 'pagoda_demo',
            model: 'Original model',
            vendor: 'openai',
            description: 'Original description',
            bytes: utf8.encode(original));
        await request('POST', '/admin/benchmark-banners/repair/pagoda_demo');
        await finished();
        expect(sent['reasoning'], expected, reason: effort);
      }
    });
    test('a model that runs out of tokens is told so, with the room it had',
        () async {
      await save();
      finish = 'length';
      await request('POST', '/admin/benchmark-banners/repair/pagoda_demo');
      await finished();
      expect(sent['max_tokens'], kRepairMaxOutputTokens);
      final job = api.benchmarkRepairJobs['pagoda_demo']!;
      expect(job.state, 'failed');
      expect(job.detail, contains('ran out of its $kRepairMaxOutputTokens'));
      expect(job.detail, isNot(contains('Bad state')));
      expect(utf8.decode((await scenes.readScene('pagoda_demo'))!.bytes),
          original);
    });
    test('a failed candidate keeps the live file and still records paid usage',
        () async {
      await save();
      renderer.validationError = 'Still cannot render';
      await request('POST', '/admin/benchmark-banners/repair/pagoda_demo');
      await finished();
      expect(api.benchmarkRepairJobs['pagoda_demo']!.state, 'failed');
      expect(utf8.decode((await scenes.readScene('pagoda_demo'))!.bytes),
          original);
      expect(renderer.rendered, isEmpty);
      expect(calls, kRepairMaxAttempts);
      expect(usage.usageCalls('owner'), hasLength(kRepairMaxAttempts));
    });
    test('provider failure is not retried and reported usage is retained',
        () async {
      await save();
      failCall = true;
      await request('POST', '/admin/benchmark-banners/repair/pagoda_demo');
      await finished();
      expect(calls, 1);
      expect(renderer.validations, 0);
      expect(usage.usageCalls('owner'), hasLength(1));
    });
    test('a busy provider is asked again without using up an attempt',
        () async {
      await save();
      busy = [
        'Upstream error from Nvidia: Service temporarily overloaded',
        RepairHttpStatus(429, 'Rate limited'),
        const HttpException('Connection closed while receiving data'),
      ];
      await request('POST', '/admin/benchmark-banners/repair/pagoda_demo');
      await finished();
      final job = api.benchmarkRepairJobs['pagoda_demo']!;
      expect(job.state, 'done', reason: job.detail);
      expect(job.detail, contains('attempt 1'));
      expect(calls, 4);
    });
    test('a provider that stays busy fails with what it last said', () async {
      await save();
      busy = List<Object>.filled(
          kRepairBusyRetries + 1, 'Service temporarily overloaded',
          growable: true);
      await request('POST', '/admin/benchmark-banners/repair/pagoda_demo');
      await finished();
      final job = api.benchmarkRepairJobs['pagoda_demo']!;
      expect(job.state, 'failed');
      expect(job.detail,
          contains('stayed busy through ${kRepairBusyRetries + 1} tries'));
      expect(job.detail, contains('temporarily overloaded'));
      expect(calls, kRepairBusyRetries + 1);
      expect(utf8.decode((await scenes.readScene('pagoda_demo'))!.bytes),
          original);
    });
    test('a request the provider rejects is not sent again', () async {
      await save();
      busy = [RepairHttpStatus(400, 'Bad request')];
      await request('POST', '/admin/benchmark-banners/repair/pagoda_demo');
      await finished();
      final job = api.benchmarkRepairJobs['pagoda_demo']!;
      expect(job.state, 'failed');
      expect(job.detail, contains('HTTP 400: Bad request'));
      expect(calls, 1);
    });
    test(
        'unknown prices and insufficient budget block the model before any call',
        () async {
      await save(limit: .001);
      await request('POST', '/admin/benchmark-banners/repair/pagoda_demo');
      await finished();
      expect(calls, 0);
      expect(api.benchmarkRepairJobs['pagoda_demo']!.detail,
          contains('price guard'));
      await save();
      price = null;
      await request('POST', '/admin/benchmark-banners/repair/pagoda_demo');
      await finished();
      expect(calls, 0);
      expect(api.benchmarkRepairJobs['pagoda_demo']!.detail,
          contains('pricing is unavailable'));
    });
    test(
        'authorization, origin, diagnostic and owner are enforced before calls',
        () async {
      await save();
      expect(
          (await request('POST', '/admin/benchmark-banners/repair/pagoda_demo',
              admin: false))['httpStatus'],
          302);
      expect(
          (await request('POST', '/admin/benchmark-banners/repair/pagoda_demo',
              origin: 'https://evil.example'))['httpStatus'],
          403);
      renderer.recordFailure('pagoda_demo', null);
      expect(
          (await request('POST',
              '/admin/benchmark-banners/repair/pagoda_demo'))['httpStatus'],
          409);
      accounts.userIdByEmail.clear();
      expect(
          (await request('POST',
              '/admin/benchmark-banners/repair/pagoda_demo'))['httpStatus'],
          409);
      expect(calls, 0);
    });
    test('parallel repair, settings and render requests are blocked', () async {
      await save();
      hold = Completer<void>();
      final results = await Future.wait([
        request('POST', '/admin/benchmark-banners/repair/pagoda_demo'),
        request('POST', '/admin/benchmark-banners/repair/pagoda_demo'),
      ]);
      expect(results.map((r) => r['httpStatus']).toSet(), {202, 409});
      expect(
          (await request(
              'POST', '/admin/benchmark-banners/render'))['httpStatus'],
          409);
      expect(
          (await request('PUT', '/admin/benchmark-banners/repair/settings',
              body: {}))['httpStatus'],
          409);
      hold!.complete();
      await finished();
      expect(calls, 1);
    });

    group('repair all', () {
      Future<List<String>> failScenes(int extra) async {
        final ids = ['pagoda_demo'];
        for (var n = 1; n <= extra; n++) {
          final id = 'pagoda_extra_$n';
          await scenes.saveUpload(
              kind: 'pagoda',
              id: id,
              model: 'Extra model $n',
              vendor: 'openai',
              description: '',
              bytes: utf8.encode(original));
          ids.add(id);
        }
        for (final id in ids) {
          renderer.recordFailure(id, 'ReferenceError: broken is not defined');
        }
        renderer.recordFailure('cathedral_glb', 'invalid GLB');
        return ids;
      }

      Future<void> allDone() async {
        for (var n = 0; n < 300 && api.benchmarkRepairAll.running; n++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        expect(api.benchmarkRepairAll.running, isFalse);
      }

      Future<void> until(bool Function() ready) async {
        for (var n = 0; n < 300 && !ready(); n++) {
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        expect(ready(), isTrue);
      }

      test('repairs three at a time and starts the next as each one finishes',
          () async {
        await save();
        final ids = await failScenes(4);
        hold = Completer<void>();
        final started =
            await request('POST', '/admin/benchmark-banners/repair-all');
        expect(started['httpStatus'], 202);
        expect(started['count'], 5);
        expect(started['workers'], 3);
        await until(() => calls == 3);
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(calls, 3);
        expect(api.benchmarkRepairAll.queue, hasLength(2));
        final status = await request('GET', '/admin/benchmark-banners/status');
        expect(status['repairAll']['running'], isTrue);
        expect(status['repairAll']['queued'], hasLength(2));
        expect(status['repairModel']['model'], 'test/model');
        // Derived from the same failure list the status returns, counted
        // the way _repairableFailures counted them (all five, GLB included).
        expect(status['failures'], hasLength(5));
        expect(status['repairable'], 5);
        expect(
            (status['repairs'] as List).where((j) => j['state'] == 'running'),
            hasLength(3));
        hold!.complete();
        await allDone();
        expect(calls, 5);
        expect([
          for (final j in api.benchmarkRepairJobs.values)
            if (j.state != 'done') '${j.id}: ${j.state} ${j.detail}'
        ], isEmpty);
        expect(api.benchmarkRepairJobs.keys.toSet(), ids.toSet());
        expect(
            api.benchmarkRepairJobs['pagoda_extra_2']!.name, 'Extra model 2');
        expect(api.benchmarkRepairJobs['pagoda_demo']!.finishedAtMs, isNotNull);
        expect(renderer.rendered.toSet(), ids.toSet());
        expect(usage.usageCalls('owner'), hasLength(5));
      });

      test('a slow repair does not keep the other workers idle', () async {
        await save();
        await failScenes(6);
        holdFirst = Completer<void>();
        await request('POST', '/admin/benchmark-banners/repair-all');
        await until(() =>
            api.benchmarkRepairAll.queue.isEmpty &&
            api.benchmarkRepairJobs.values
                    .where((j) => j.state == 'done')
                    .length ==
                6);
        expect(api.benchmarkRepairAll.running, isTrue);
        holdFirst!.complete();
        await allDone();
        expect(calls, 7);
      });

      Future<Map<String, dynamic>> saveModels(List<Map<String, dynamic>> routes,
              {double limit = .25}) =>
          request('PUT', '/admin/benchmark-banners/repair/settings',
              body: {'routes': routes, 'maxCostUsd': limit});

      test('several repair models are saved, each with its own workers',
          () async {
        final saved = await saveModels([
          {'upstream': 'openrouter', 'model': 'test/model', 'workers': 2},
          {
            'upstream': 'openrouter',
            'model': 'other/model',
            'reasoningEffort': 'high',
            'workers': 5
          },
        ]);
        expect(saved['httpStatus'], 200, reason: '$saved');
        expect([for (final r in saved['routes']) r['workers']], [2, 5]);
        final settings =
            await request('GET', '/admin/benchmark-banners/repair/settings');
        expect([for (final r in settings['routes']) r['model']],
            ['test/model', 'other/model']);
        expect(settings['routes'][1]['reasoningEffort'], 'high');
        expect(
            settings['routes'][1]['acceptedPrice'], {'input': 1, 'output': 2});
        expect(settings['route']['model'], 'test/model');
        expect(settings['maxModels'], kMaxRepairModels);
        final status = await request('GET', '/admin/benchmark-banners/status');
        expect(status['repairModel']['workers'], 7);
        expect(status['repairModels'], hasLength(2));

        // The settings survive a restart.
        final reread = BenchmarkRepairSettings(dir.path);
        expect(reread.routes.map((r) => (r.route.model, r.workers)),
            [('test/model', 2), ('other/model', 5)]);

        // The older one-route form keeps that model's worker count.
        await save();
        expect(api.benchmarkRepairSettings.routes.single.workers, 2);

        for (final (bad, why) in [
          (<Map<String, dynamic>>[], 'none'),
          (
            [
              {'upstream': 'openrouter', 'model': 'test/model'},
              {'upstream': 'openrouter', 'model': 'test/model'},
            ],
            'twice'
          ),
          (
            [
              {'upstream': 'openrouter', 'model': 'test/model', 'workers': 0}
            ],
            'workers'
          ),
          (
            [
              {'upstream': 'openrouter', 'model': 'test/model', 'workers': 2.5}
            ],
            'fraction'
          ),
          (
            [
              {'upstream': 'google', 'model': 'gemini-pro'}
            ],
            'no key'
          ),
          (
            [
              for (var n = 0; n <= kMaxRepairModels; n++)
                {'upstream': 'openrouter', 'model': 'test/model$n'}
            ],
            'too many'
          ),
        ]) {
          expect((await saveModels(bad))['httpStatus'], 400, reason: why);
        }
        expect(api.benchmarkRepairSettings.routes.single.route.model,
            'test/model');
      });

      test('a run spreads its scenes over every model and its workers',
          () async {
        await saveModels([
          {'upstream': 'openrouter', 'model': 'test/model', 'workers': 2},
          {'upstream': 'openrouter', 'model': 'other/model', 'workers': 1},
        ]);
        await failScenes(4);
        hold = Completer<void>();
        final started =
            await request('POST', '/admin/benchmark-banners/repair-all');
        expect(started['workers'], 3);
        expect(started['models'], 2);
        await until(() => calls == 3);
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(calls, 3);
        expect(callModels.where((m) => m == 'test/model'), hasLength(2));
        expect(callModels.where((m) => m == 'other/model'), hasLength(1));
        final status = await request('GET', '/admin/benchmark-banners/status');
        expect([for (final m in status['repairAll']['models']) m['workers']],
            [2, 1]);
        expect({
          for (final j in status['repairs'] as List)
            if (j['state'] == 'running') j['model']['model']
        }, {
          'test/model',
          'other/model'
        });
        hold!.complete();
        await allDone();
        expect(calls, 5);
        expect(api.benchmarkRepairJobs.values.map((j) => j.state).toSet(),
            {'done'});
      });

      test('a rate-limited model hands its scene to another and sits out',
          () async {
        await saveModels([
          {'upstream': 'openrouter', 'model': 'test/model', 'workers': 1},
          {'upstream': 'openrouter', 'model': 'other/model', 'workers': 1},
        ]);
        final ids = await failScenes(2);
        busyModels = {'test/model'};
        await request('POST', '/admin/benchmark-banners/repair-all');
        await allDone();
        expect([
          for (final j in api.benchmarkRepairJobs.values)
            if (j.state != 'done') '${j.id}: ${j.state} ${j.detail}'
        ], isEmpty);
        expect(api.benchmarkRepairJobs.keys.toSet(), ids.toSet());
        expect(
            {for (final j in api.benchmarkRepairJobs.values) j.model!['model']},
            {'other/model'});
        // Handed off at the first refusal rather than retried: no scene
        // waited out test/model's rate limit.
        expect(callModels.where((m) => m == 'test/model').length,
            lessThanOrEqualTo(ids.length));
        expect(renderer.rendered.toSet(), ids.toSet());
      });

      test('when every model is rate-limited the scene fails as before',
          () async {
        await saveModels([
          {'upstream': 'openrouter', 'model': 'test/model', 'workers': 1},
          {'upstream': 'openrouter', 'model': 'other/model', 'workers': 1},
        ]);
        renderer.recordFailure('cathedral_glb', 'invalid GLB');
        busyModels = {'test/model', 'other/model'};
        await request('POST', '/admin/benchmark-banners/repair-all');
        await allDone();
        final job = api.benchmarkRepairJobs['pagoda_demo']!;
        expect(job.state, 'failed');
        expect(job.detail,
            contains('stayed busy through ${kRepairBusyRetries + 1} tries'));
        expect(callModels.where((m) => m == 'test/model'), hasLength(1));
        expect(callModels.where((m) => m == 'other/model'),
            hasLength(kRepairBusyRetries + 1));
        expect(utf8.decode((await scenes.readScene('pagoda_demo'))!.bytes),
            original);
      });

      test(
          'a scene that never renders gets all its attempts, then the run moves on',
          () async {
        await save();
        await failScenes(3);
        renderer.validationError = 'Still cannot render';
        await request('POST', '/admin/benchmark-banners/repair-all');
        await allDone();
        expect(calls, 4 * kRepairMaxAttempts);
        expect(api.benchmarkRepairJobs.values.map((j) => j.state).toSet(),
            {'failed'});
        expect(renderer.rendered, isEmpty);
        expect(api.benchmarkRepairAll.finishedAtMs, isNotNull);
      });

      test('stop lets the repairs under way finish and drops the rest',
          () async {
        await save();
        await failScenes(4);
        hold = Completer<void>();
        await request('POST', '/admin/benchmark-banners/repair-all');
        await until(() => calls == 3);
        final stopped =
            await request('POST', '/admin/benchmark-banners/repair-all/stop');
        expect(stopped['stopped'], isTrue);
        hold!.complete();
        await allDone();
        expect(calls, 3);
        expect(api.benchmarkRepairAll.stopped, isTrue);
        expect(api.benchmarkRepairJobs, hasLength(3));
        final dismissed = await request(
            'POST', '/admin/benchmark-banners/repair-all/dismiss');
        expect(dismissed['httpStatus'], 200);
        expect(api.benchmarkRepairJobs, isEmpty);
        expect(api.benchmarkRepairAll.startedAtMs, isNull);
      });

      test(
          'needs a chosen model, failed scenes, an idle service and the origin',
          () async {
        expect(
            (await request(
                'POST', '/admin/benchmark-banners/repair-all'))['error'],
            'no_model');
        await save();
        renderer.recordFailure('pagoda_demo', null);
        expect(
            (await request(
                'POST', '/admin/benchmark-banners/repair-all'))['error'],
            'no_failures');
        await failScenes(1);
        expect(
            (await request('POST', '/admin/benchmark-banners/repair-all',
                origin: 'http://evil.example'))['httpStatus'],
            403);
        expect(
            (await request('POST', '/admin/benchmark-banners/repair-all',
                admin: false))['httpStatus'],
            302);
        hold = Completer<void>();
        expect(
            (await request(
                'POST', '/admin/benchmark-banners/repair-all'))['httpStatus'],
            202);
        await until(() => calls >= 1);
        for (final path in [
          '/admin/benchmark-banners/repair-all',
          '/admin/benchmark-banners/repair/pagoda_demo',
          '/admin/benchmark-banners/render',
        ]) {
          expect((await request('POST', path))['httpStatus'], 409,
              reason: path);
        }
        expect(
            (await request('PUT', '/admin/benchmark-banners/repair/settings',
                body: {}))['httpStatus'],
            409);
        hold!.complete();
        await allDone();
        expect(calls, 2);
      });
    });
  });
}

/// Refuses every outgoing connection, so a run started by a test fails at
/// once instead of reaching a real upstream.
class _OfflineHttp extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)
        ..connectionFactory = (uri, proxyHost, proxyPort) =>
            Future.error(const SocketException('offline in tests'));
}

class _BenchmarkPromptClient implements HttpClient {
  _BenchmarkPromptClient(this.request, {this.read});

  final _BenchmarkPromptRequest request;
  final String Function(Uri)? read;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async => _BenchmarkPromptRequest(
      respond: (_) => _BenchmarkPromptResponse(HttpStatus.ok, read!(url)));

  @override
  Future<HttpClientRequest> postUrl(Uri url) async => request..postedTo = url;

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _BenchmarkPromptRequest implements HttpClientRequest {
  _BenchmarkPromptRequest({this.respond});

  final FutureOr<HttpClientResponse> Function(Map<String, dynamic>)? respond;
  final body = Completer<Map<String, dynamic>>();
  Uri? postedTo;

  @override
  final HttpHeaders headers = _BenchmarkPromptHeaders();

  @override
  void add(List<int> bytes) {
    body.complete(jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>);
  }

  @override
  Future<HttpClientResponse> close() async =>
      respond?.call(body.isCompleted ? await body.future : {}) ??
      _BenchmarkPromptResponse();

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _BenchmarkPromptHeaders implements HttpHeaders {
  final _values = <String, String>{};

  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    _values[name.toLowerCase()] = value.toString();
  }

  @override
  String? value(String name) => _values[name.toLowerCase()];

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _BenchmarkPromptResponse extends Stream<List<int>>
    implements HttpClientResponse {
  _BenchmarkPromptResponse(
      [this.statusCode = HttpStatus.badRequest, this.body = '']);

  @override
  final int statusCode;
  final String body;

  @override
  final HttpHeaders headers = _BenchmarkPromptHeaders();

  @override
  StreamSubscription<List<int>> listen(void Function(List<int>)? onData,
          {Function? onError, void Function()? onDone, bool? cancelOnError}) =>
      Stream<List<int>>.value(utf8.encode(body)).listen(onData,
          onError: onError, onDone: onDone, cancelOnError: cancelOnError);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
