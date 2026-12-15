import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:luma_sync_server/ai_benchmark_store.dart';
import 'package:luma_sync_server/ai_usage_store.dart';
import 'package:luma_sync_server/benchmark_prompts.dart';
import 'package:luma_sync_server/document_benchmarks.dart';
import 'package:luma_sync_server/tool_benchmarks.dart';
import 'package:test/test.dart';

const _theme = {
  'colors': [
    {'name': 'midnight', 'value': '#0B1D3A'},
    {'name': 'signal', 'value': '#FF5A36'},
  ],
  'heading_font': 'Cambria',
  'body_font': 'Calibri',
};

/// The document runner without Python: a file's parts are the slides, blocks
/// or sheets its calls add, one page each. A slide titled "bad" is refused.
class _Documents implements DocumentRunner {
  final built = <(String, int, bool)>[];

  @override
  Future<DocumentBuild> buildWithTools(
      {required String ext,
      required Map<String, dynamic> theme,
      required List<Map<String, dynamic>> calls,
      bool preview = false}) async {
    built.add((ext, calls.length, preview));
    final parts = [
      for (final c in calls)
        ...(c['slides'] ?? c['blocks'] ?? [c['sheet']]) as List,
    ];
    if (parts.any((p) => p is Map && p['title'] == 'bad')) {
      throw ArgumentError('slides[0]: bad');
    }
    return DocumentBuild(
      file: 'UEsDBA==',
      pages: [
        for (final (i, p) in parts.indexed)
          (name: 'Part ${i + 1}', jpeg: base64.encode(utf8.encode('$ext$p$preview'))),
      ],
      dpi: 84,
      report: {
        'parts': parts.length,
        'outline': [for (final (i, p) in parts.indexed) '$i: $p'],
        'facts': {'slides': ext == 'pptx' ? parts.length : 0},
        'text': 'One ticket. Every horizon. EUR 3,420 million',
        'colors': {'0B1D3A': 3},
        'warnings': const [],
        'allWarnings': 0,
      },
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Film implements FilmRenderer {
  @override
  Uri get endpoint => Uri();

  @override
  Future<FilmRender> render(
      {required Map<String, Object?> theme,
      required List<Map<String, dynamic>> scenes,
      List<int>? only}) async {
    for (final (i, s) in scenes.indexed) {
      if (s['code'] == 'boom') {
        return FilmRender(errors: [(scene: i, message: 'boom is not defined')]);
      }
    }
    return only == null
        ? const FilmRender(mp4: 'AAAA', seconds: 30)
        : FilmRender(stills: [for (final i in only) for (final k in 'abc'.split('')) base64.encode(utf8.encode('$i$k'))]);
  }
}

Map<String, dynamic> _call(String name, Map<String, dynamic> args) => {'name': name, 'args': args};

/// Every file once, then `finish`.
final _wholeJob = [
  _call('create_file', {'file': 'plan.docx', 'title': 'Plan', 'theme': _theme}),
  _call('edit_document', {'file': 'plan.docx', 'action': 'append', 'blocks': [{'type': 'heading', 'text': 'The idea'}]}),
  _call('create_file', {'file': 'model.xlsx', 'title': 'Model', 'theme': _theme}),
  _call('edit_sheet', {'file': 'model.xlsx', 'sheet': 'Finance', 'cells': <Object>[]}),
  _call('create_file', {'file': 'pitch.pptx', 'title': 'Pitch', 'theme': _theme}),
  _call('edit_slides', {'file': 'pitch.pptx', 'action': 'append', 'slides': [{'title': 'Cover'}]}),
  _call('create_file', {'file': 'map.svg', 'title': 'Map', 'theme': _theme}),
  _call('write_file', {'file': 'map.svg', 'content': '<svg>a < b</svg>'}),
  _call('create_file', {'file': 'film.mp4', 'title': 'Film', 'theme': _theme}),
  _call('edit_film', {'file': 'film.mp4', 'action': 'append', 'scenes': [{'name': 'Dawn', 'seconds': 8, 'code': 'x'}]}),
  _call('finish', {'summary': 'Done.'}),
];

void main() {
  late int now;
  late _Documents documents;
  late ToolWorkspace desk;
  setUp(() {
    now = 0;
    documents = _Documents();
    desk = ToolWorkspace(documents: documents, film: _Film(), recorder: ReplayRecorder(milliseconds: () => now));
  });

  void feed(ToolTurnAccumulator acc, Map<String, Object?> delta, [int ms = 100]) {
    now += ms;
    acc.addLine('data: ${jsonEncode({'choices': [{'delta': delta}]})}');
  }

  void end(ToolTurnAccumulator acc) => acc.addLine('data: ${jsonEncode({
        'choices': [{'delta': <String, Object>{}, 'finish_reason': 'stop'}],
        'usage': {'prompt_tokens': 1000, 'completion_tokens': 50, 'total_tokens': 1050},
      })}');

  ToolBenchmarkRun direct(List<List<Map<String, dynamic>>> turns, {List<int>? failAt}) {
    var n = 0, asked = 0;
    return ToolBenchmarkRun(
      kind: kTransitLaunch,
      prompt: 'Make it.',
      workspace: desk,
      stopped: () => false,
      wait: (_) async => now += 60000,
      ask: (messages, tools, acc) async {
        feed(acc, {'reasoning': 'Hmm. '});
        if (failAt?.contains(asked++) ?? false) throw const ToolTurnRetry('503');
        final calls = n < turns.length ? turns[n++] : const <Map<String, dynamic>>[];
        for (final (i, c) in calls.indexed) {
          final args = jsonEncode(c['args']);
          feed(acc, {'tool_calls': [{'index': i, 'id': 'c$n$i', 'function': {'name': c['name'], 'arguments': args.substring(0, 1)}}]});
          feed(acc, {'tool_calls': [{'index': i, 'function': {'arguments': args.substring(1)}}]});
        }
        end(acc);
      },
    );
  }

  Map<String, dynamic> dataOf(String page) {
    final from = page.indexOf('>', page.indexOf('id="luma-replay"')) + 1;
    return jsonDecode(page.substring(from, page.indexOf('</script>', from))) as Map<String, dynamic>;
  }

  test('both tests are registered, and only take a replay', () async {
    final dir = Directory.systemTemp.createTempSync('luma_tools');
    addTearDown(() => dir.deleteSync(recursive: true));
    final store = await AiBenchmarkStore.open(dir.path);
    for (final kind in toolBenchmarks.keys) {
      expect(AiBenchmarkStore.kinds, contains(kind));
      expect(AiBenchmarkStore.kindOfId('${kind}_demo'), kind);
      expect(AiBenchmarkStore.rewritable(kind), isFalse);
      expect(benchmarkPromptFor(kind), transitLaunchPrompt.trim());
      await expectLater(store.prepareScene(kind, utf8.encode('<!DOCTYPE html><html></html>')), throwsArgumentError);
    }
  });

  test('a whole run makes five files and a replay that can be stored', () async {
    final run = direct([_wholeJob.sublist(0, 4), _wholeJob.sublist(4)]);
    await run.run();
    final result = await run.result({'model': 'Demo', 'effort': 'high'});
    expect(result.finished, isTrue);
    expect((result.calls, result.failedCalls), (11, 0));
    expect(result.page, contains('class="luma-file" data-name="plan.docx">UEsDBA==</script>'));
    expect(result.page, contains('data-name="film.mp4">AAAA</script>'));
    final data = dataOf(result.page);
    expect(data['versions']['map.svg'].last['src'], '<svg>a < b</svg>');
    expect((data['files'] as List).map((f) => f['ext']), ['docx', 'xlsx', 'pptx', 'svg', 'mp4']);
    expect(data['mainTokens'], containsPair('total', 2100));
    expect(data['mainTokens']['tps'], greaterThan(0));
    expect(data.containsKey('helperTokens'), isFalse);
    // Finals are drawn again at full size.
    expect(documents.built.where((b) => !b.$3).map((b) => b.$1), ['docx', 'xlsx', 'pptx']);

    final dir = Directory.systemTemp.createTempSync('luma_tools');
    addTearDown(() => dir.deleteSync(recursive: true));
    final store = await AiBenchmarkStore.open(dir.path);
    final bytes = await store.prepareScene(kTransitLaunch, utf8.encode(result.page));
    await store.saveUpload(kind: kTransitLaunch, id: 'transit_launch_demo', model: 'Demo', vendor: '', description: '', bytes: bytes);
    expect(utf8.decode((await store.readScene('transit_launch_demo'))!.bytes).trim(), result.page.trim());
  });

  test('a change shows up when its own call was complete, not the whole turn', () async {
    final run = direct([_wholeJob.sublist(0, 2), _wholeJob.sublist(2)]);
    await run.run();
    final events = run.recorder.timeline;
    final effects = [for (final e in events) if (e[0] == 'e') e[1] as int];
    expect(effects.toSet(), hasLength(effects.length));
    expect(effects, [...effects]..sort());
    expect(events.map((e) => e[1] as int), [...events.map((e) => e[1] as int)]..sort());
  });

  test('a failed call changes nothing and the reason goes back', () async {
    final run = direct([
      [_wholeJob[4], _wholeJob[5]],
      [
        _call('edit_slides', {'file': 'pitch.pptx', 'action': 'append', 'slides': [{'title': 'bad'}]}),
        _call('edit_slides', {'file': 'nope.pptx', 'action': 'append', 'slides': <Object>[]}),
        _call('finish', {'summary': 'Done.'}),
      ],
    ]);
    await run.run();
    expect(run.failedCalls, greaterThanOrEqualTo(3));
    final answers = [for (final m in run.messages) if (m['role'] == 'tool') '${m['content']}'];
    expect(answers[2], contains('changed nothing: slides[0]: bad'));
    expect(answers[3], contains('There is no file "nope.pptx"'));
    expect(answers[4], contains('Still missing: the .docx plan'));
    expect(desk.files['pitch.pptx']!.calls, hasLength(1));
    expect(desk.summary, isNull);
  });

  test('a scene that doesn\'t run is refused', () async {
    await desk.run('create_file', _wholeJob[8]['args'] as Map<String, dynamic>);
    await expectLater(
        desk.run('edit_film', {'file': 'film.mp4', 'action': 'append', 'scenes': [{'name': 'A', 'seconds': 5, 'code': 'boom'}]}),
        throwsA(isA<ToolCallError>().having((e) => e.message, 'message', contains('boom is not defined'))));
    expect(desk.files['film.mp4']!.empty, isTrue);
  });

  test('retries and waiting leave no trace on the clock', () async {
    final run = direct([_wholeJob], failAt: [0, 1]);
    await run.run();
    expect(desk.summary, 'Done.');
    expect(run.recorder.events.where((e) => e[0] == 't'), hasLength(1));
    expect(run.recorder.now, lessThan(10000));
  });

  test('the checks know the late changes from the old figures', () async {
    await direct([_wholeJob]).run();
    final checks = {for (final c in toolBenchmarkChecks(desk, calls: 10, failed: 2)) c.label: c.pass};
    expect(checks['All five files made'], isTrue);
    expect(checks['Worked out the corrected 2032 revenue'], isTrue);
    expect(checks['Asks for the corrected amount'], isFalse);
    expect(checks['Every file uses the exact brand colours'], isFalse);
    expect(checks['At least 90% of calls worked'], isFalse);
    expect(isBrandTint('FF5A36'), isTrue);
    expect(isBrandTint('FFAD9B'), isTrue, reason: 'signal mixed with white');
    expect(isBrandTint('00AA00'), isFalse);
  });

  group('ScaleDown', () {
    test('steps are read, and a heading inside a block is not one', () {
      final steps = parseScaleDownSteps('Hello.\n\n### Step\nWrite map.svg.\n```svg\n<svg>\n### Step\n</svg>\n```\n### Step 2\nFinish.\n');
      expect(steps.map((s) => s.sentences), ['Write map.svg.', 'Finish.']);
      expect(steps.first.block, '<svg>\n### Step\n</svg>');
      expect(steps.last.block, isNull);
    });

    test('a block goes straight to the tool', () {
      BenchmarkTool tool(String name) => benchmarkTools.firstWhere((t) => t.name == name);
      expect(mergeScaleDownBlock(tool('edit_slides'), {'file': 'a.pptx', 'slides': 'made up'}, '{"title":"One"}'),
          {'file': 'a.pptx', 'slides': [{'title': 'One'}]});
      expect(mergeScaleDownBlock(tool('edit_sheet'), {'sheet': 'A'}, '{"cells":[]}'), {'sheet': 'A', 'cells': <Object>[]});
      expect(mergeScaleDownBlock(tool('write_file'), {'file': 'a.svg'}, '<svg/>')['content'], '<svg/>');
      expect(() => mergeScaleDownBlock(tool('edit_slides'), {}, '{oops'), throwsA(isA<ToolCallError>()));
      expect(() => mergeScaleDownBlock(tool('edit_slides'), {}, null), throwsA(isA<ToolCallError>()));
      for (final d in benchmarkToolDefinitions(scaleDown: true)) {
        final function = d['function'] as Map;
        expect((function['parameters'] as Map)['properties'], isNot(anyOf(contains('slides'), contains('content'), contains('scenes'))));
      }
    });

    test('both models work on the run: one calls, one corrects and reviews', () async {
      final asked = <String>[];
      var turn = 0, misrouted = false, sentBack = false;
      final queue = <Map<String, dynamic>>[];
      final run = ToolBenchmarkRun(
        kind: kScaleDownTransit,
        prompt: 'Make it.',
        workspace: desk,
        stopped: () => false,
        wait: (_) async {},
        ask: (messages, tools, acc) async {
          expect(tools, isNull);
          final calls = turn++ == 0 ? _wholeJob : [_wholeJob.last];
          final text = StringBuffer();
          for (final c in calls) {
            final tool = benchmarkTools.firstWhere((t) => t.name == c['name']);
            final args = {...c['args'] as Map<String, dynamic>};
            final block = {for (final b in tool.block) if (args.containsKey(b)) b: args.remove(b)};
            queue.add({'name': c['name'], 'args': args});
            text.write('### Step\nUse ${c['name']}.\n');
            if (block.isNotEmpty) text.write('```\n${block['content'] ?? jsonEncode(block)}\n```\n');
          }
          feed(acc, {'content': '$text'});
          end(acc);
        },
        toolcall: (model, instruction, text, tools) async {
          now += 2000;
          asked.add(model);
          const usage = AiCallUsage(inputTokens: 400, outputTokens: 40);
          if (instruction == reviewInstruction) {
            if (text.contains('THE FILE TO REVIEW\npitch.pptx') && !sentBack) {
              sentBack = true;
              return const ToolcallAnswer('send_back', {'problems': [{'part': 0, 'problem': 'motif_missing'}, {'part': 7, 'problem': 'too_empty'}, {'part': 0, 'problem': 'invented'}]}, usage);
            }
            return const ToolcallAnswer('approve', {}, usage);
          }
          if (model == kToolcallFast && queue.first['name'] == 'edit_slides' && !misrouted) {
            misrouted = true;
            return const ToolcallAnswer('edit_slides', {'file': 'wrong.pptx', 'action': 'append'}, usage);
          }
          if (model == kToolcall) expect(text, contains('pitch.pptx is still empty'));
          final c = queue.removeAt(0);
          return ToolcallAnswer(c['name'] as String, c['args'] as Map<String, dynamic>, usage);
        },
      );
      await run.run();
      expect(desk.summary, 'Done.');
      expect(misrouted && sentBack, isTrue);
      expect(asked.toSet(), {kToolcallFast, kToolcall});
      expect(run.reviews, 2);
      expect(run.sentBack, 1);
      expect(run.messages.any((m) => '${m['content']}'.contains('pitch.pptx, part 0: the Meridian line does not run through it')), isTrue);
      final data = dataOf((await run.result({'model': 'Demo'})).page);
      expect(data['helperTokens']['total'], 440 * asked.length);
      expect(data['helperTokens']['tps'], 20);
      expect(data['mainTokens']['total'], 2100);
      expect((data['calls'] as List).where((c) => c['review'] == true), hasLength(10));
    });

    test('an answer without a call is no answer', () {
      expect(parseToolcallAnswer('{"choices":[{"message":{"content":"hi"}}]}'), isNull);
      expect(parseToolcallAnswer('<html>'), isNull);
      final a = parseToolcallAnswer(jsonEncode({
        'choices': [{'message': {'tool_calls': [{'function': {'name': 'finish', 'arguments': '{"summary":"x"}'}}]}}],
        'usage': {'prompt_tokens': 5, 'completion_tokens': 2},
      }))!;
      expect((a.name, a.args['summary'], a.usage.totalTokens), ('finish', 'x', 7));
    });
  });
}
