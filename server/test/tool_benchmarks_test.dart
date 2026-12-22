import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:luma_sync_server/ai_benchmark_store.dart';
import 'package:luma_sync_server/ai_usage_store.dart';
import 'package:luma_sync_server/azure_continuation.dart';
import 'package:luma_sync_server/benchmark_prompts.dart';
import 'package:luma_sync_server/document_benchmarks.dart';
import 'package:luma_sync_server/tool_benchmarks.dart';
import 'package:luma_sync_server/tool_run_folder.dart';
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

class _Images implements ImageRenderer {
  @override
  Uri get endpoint => Uri();

  @override
  Future<ImageRender> render({
    required Map<String, Object?> theme,
    required int width,
    required int height,
    required String code,
  }) async =>
      ImageRender(
        png: base64.encode(utf8.encode('png:$width:$height:$code')),
        jpeg: base64.encode(utf8.encode('jpg:$code')),
        width: width,
        height: height,
      );
}

class _Models implements ModelRenderer {
  @override
  Future<ModelRender> build({
    required String script,
    required bool Function() stopped,
  }) async =>
      ModelRender(
        glb: base64.encode(utf8.encode('glTF:$script')),
        bytes: 2048,
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> _call(String name, Map<String, dynamic> args) => {'name': name, 'args': args};

/// Every required deliverable once, then `finish`.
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
  _call('create_file', {'file': 'route-mondial.png', 'title': 'Mondial Map', 'theme': _theme}),
  _call('draw_image', {'file': 'route-mondial.png', 'width': 1920, 'height': 1080, 'code': 'ctx.fillRect(0,0,10,10);'}),
  _call('create_file', {'file': 'route-maritime-ports.png', 'title': 'Maritime Chart', 'theme': _theme}),
  _call('draw_image', {'file': 'route-maritime-ports.png', 'width': 1920, 'height': 1080, 'code': 'ctx.fillRect(0,0,10,10);'}),
  _call('create_file', {'file': 'route-city-local.png', 'title': 'City Transit', 'theme': _theme}),
  _call('draw_image', {'file': 'route-city-local.png', 'width': 1920, 'height': 1080, 'code': 'ctx.fillRect(0,0,10,10);'}),
  _call('create_file', {'file': 'vessel-floorplans.png', 'title': 'Vessel Floorplans', 'theme': _theme}),
  _call('draw_image', {'file': 'vessel-floorplans.png', 'width': 1920, 'height': 1080, 'code': 'ctx.fillRect(0,0,10,10);'}),
  _call('create_file', {'file': 'meridian-900.glb', 'title': 'Meridian-900', 'theme': _theme}),
  _call('build_model', {'file': 'meridian-900.glb', 'script': 'import bpy\nbpy.ops.mesh.primitive_cube_add()'}),
  _call('create_file', {'file': 'delta-260.glb', 'title': 'Delta-260', 'theme': _theme}),
  _call('build_model', {'file': 'delta-260.glb', 'script': 'import bpy\nbpy.ops.mesh.primitive_cube_add()'}),
  _call('finish', {'summary': 'Done.'}),
];

void main() {
  late int now;
  late _Documents documents;
  late ToolWorkspace desk;
  setUp(() {
    now = 0;
    documents = _Documents();
    desk = ToolWorkspace(
      documents: documents,
      film: _Film(),
      images: _Images(),
      models: _Models(),
      recorder: ReplayRecorder(milliseconds: () => now),
      holdsToBrief: false,
    );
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
    expect((result.calls, result.failedCalls), (_wholeJob.length, 0));
    expect(result.page, contains('class="luma-file" data-name="plan.docx">UEsDBA==</script>'));
    expect(result.page, contains('data-name="film.mp4">AAAA</script>'));
    final data = dataOf(result.page);
    expect(data['versions']['map.svg'].last['src'], '<svg>a < b</svg>');
    expect((data['files'] as List).map((f) => f['ext']),
        ['docx', 'xlsx', 'pptx', 'svg', 'mp4', 'png', 'png', 'png', 'png', 'glb', 'glb']);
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
    expect(checks['All deliverables made'], isTrue);
    expect(checks['Worked out the corrected 2032 revenue'], isTrue);
    expect(checks['Asks for the corrected amount'], isFalse);
    expect(checks['Every file uses the exact brand colours'], isFalse);
    expect(checks['At least 90% of calls worked'], isFalse);
    expect(isBrandTint('FF5A36'), isTrue);
    expect(isBrandTint('FFAD9B'), isTrue, reason: 'signal mixed with white');
    expect(isBrandTint('00AA00'), isFalse);
  });

  group('A model that calls the tools clumsily', () {
    test('a file it forgot to create starts with the edit that fills it', () async {
      final run = direct([
        _wholeJob.sublist(0, 6),
        [_wholeJob[7], _wholeJob[9], ..._wholeJob.sublist(10, _wholeJob.length - 1)],
        [_wholeJob.last],
      ]);
      await run.run();
      expect(run.failedCalls, 0);
      expect(desk.files.keys, [
        'plan.docx',
        'model.xlsx',
        'pitch.pptx',
        'map.svg',
        'film.mp4',
        'route-mondial.png',
        'route-maritime-ports.png',
        'route-city-local.png',
        'vessel-floorplans.png',
        'meridian-900.glb',
        'delta-260.glb',
      ]);
      expect(desk.files['film.mp4']!.theme, desk.files['plan.docx']!.theme);
      expect(desk.summary, 'Done.');
      final answers = [for (final m in run.messages) if (m['role'] == 'tool') '${m['content']}'];
      expect(answers[6], contains('map.svg didn\'t exist yet'));
    });

    test('a new file whose first edit fails is not there', () async {
      await desk.run('create_file', _wholeJob.first['args'] as Map<String, dynamic>);
      await expectLater(
          desk.run('edit_film', {'file': 'film.mp4', 'action': 'append', 'scenes': [{'name': 'A', 'seconds': 5, 'code': 'boom'}]}), throwsA(isA<ToolCallError>()));
      expect(desk.files.keys, ['plan.docx']);
    });

    test('a misspelt name of a file that is there is not a new one', () async {
      await desk.run('create_file', _wholeJob[4]['args'] as Map<String, dynamic>);
      await expectLater(desk.run('edit_slides', {'file': 'pich.pptx', 'action': 'append', 'slides': [{'title': 'A'}]}), throwsA(isA<ToolCallError>()));
    });

    test('a scene written beside the file name, or as a string, still counts', () async {
      await desk.run('create_file', _wholeJob[8]['args'] as Map<String, dynamic>);
      await desk.run('edit_film', {'file': 'film.mp4', 'action': 'append', 'name': 'A', 'seconds': 5, 'code': 'x'});
      await desk.run('edit_film', {'file': 'film.mp4', 'action': 'append', 'scenes': '[{"name": "B", "seconds": 6, "code": "y"}]'});
      expect(desk.files['film.mp4']!.scenes.map((s) => s['name']), ['A', 'B']);
    });

    test('a failing call sent over and over leaves the conversation, and the run ends', () async {
      final bad = _call('edit_slides', {'file': 'pitch.pptx', 'action': 'append', 'slides': [{'title': 'bad'}]});
      final run = direct([
        [_wholeJob[4]],
        for (var i = 0; i < 100; i++) [bad],
      ]);
      await run.run();
      expect(run.recorder.calls.length, lessThan(40));
      expect(run.messages.length, lessThan(30));
      expect(run.messages.map((m) => '${m['content']}').join('\n'), contains('nearly the same edit_slides call'));
    });
  });

  test('a renderer that is busy for a moment is asked again', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    var asked = 0;
    server.listen((request) async {
      await request.drain<void>();
      request.response.statusCode = asked++ == 0 ? 503 : 200;
      request.response.write(jsonEncode({'png': 'YQ==', 'width': 800, 'height': 600}));
      await request.response.close();
    });
    final drawn = await ImageRenderer(Uri.parse('http://127.0.0.1:${server.port}/image'))
        .render(theme: const {}, width: 800, height: 600, code: 'x');
    expect(drawn.png, 'YQ==');
    expect(asked, 2);
  });

  group('A conversation too long for the model', () {
    const limit = 60000;
    ToolBenchmarkRun long(List<int> sizes, {int max = limit, int? shortenTo}) {
      var n = 0;
      return ToolBenchmarkRun(
        kind: kTransitLaunch,
        prompt: 'Make it.',
        workspace: desk,
        stopped: () => false,
        wait: (_) async {},
        ask: (messages, tools, acc) async {
          final size = toolConversationChars(messages);
          sizes.add(size);
          feed(acc, {'reasoning_content': 'Hmm. ' * 100});
          if (size > max) throw ToolContextFull('HTTP 400', shortenTo: shortenTo);
          for (final (i, m) in messages.indexed) {
            for (final (k, c) in (m['tool_calls'] as List? ?? const []).indexed) {
              expect(jsonDecode((c as Map)['function']['arguments'] as String), isA<Map<String, dynamic>>());
              expect(messages[i + 1 + k]['tool_call_id'], c['id']);
            }
          }
          final job = [
            _wholeJob[6],
            for (var i = 0; i < 30; i++)
              _call('write_file', {'file': 'map.svg', 'content': '<svg>$i${'x' * 5000}</svg>'}),
            ..._wholeJob.sublist(0, 6),
            ..._wholeJob.sublist(8),
          ];
          final c = job[n++];
          feed(acc, {'tool_calls': [{'index': 0, 'id': 'c$n', 'function': {'name': c['name'], 'arguments': jsonEncode(c['args'])}}]});
          end(acc);
        },
      );
    }

    test('is shortened and goes on, with the files as they were', () async {
      final sizes = <int>[];
      final run = long(sizes);
      await run.run();
      expect(desk.summary, 'Done.');
      expect(sizes.where((s) => s > limit), isNotEmpty);
      expect(desk.files['map.svg']!.content, contains('29${'x' * 5000}'));
      expect(run.messages[1]['content'], 'Make it.');
      expect(run.failedCalls, 0);
    });

    test('a known limit is met, even when the newest messages fill it', () async {
      final sizes = <int>[];
      await long(sizes, max: 16000, shortenTo: 12000).run();
      expect(desk.summary, 'Done.');
      for (final (i, size) in sizes.indexed) {
        if (size > 16000) expect(sizes[i + 1], lessThanOrEqualTo(16000));
      }
      expect(sizes.where((s) => s > 16000), isNotEmpty);
    });

    test('time spent waiting for a quota is not on the clock', () {
      final recorder = ReplayRecorder(milliseconds: () => now)..start();
      now += 100;
      recorder.pause();
      now += 60000;
      recorder.resume();
      now += 50;
      expect(recorder.now, 150);
    });

    test('the opening of every tool test fits a 20000 token minute', () {
      for (final scaleDown in [false, true]) {
        final turn = azureToolTurn(20000,
            most: 17700,
            messageChars: toolSystemPrompt(scaleDown: scaleDown).length +
                kBenchmarkPrompts[scaleDown ? kScaleDownTransit : kTransitLaunch]!.prompt.length,
            toolChars: scaleDown ? 0 : jsonEncode(benchmarkToolDefinitions()).length);
        expect(turn.shortenTo, isNull);
      }
    });

    test('a reply that reads every source at once still fits a 20000 token minute', () async {
      var turn = 0;
      final sizes = <int>[];
      final names = toolBenchmarkSources.keys.toList();
      final run = ToolBenchmarkRun(
        kind: kScaleDownTransit,
        prompt: transitLaunchPrompt,
        workspace: desk,
        stopped: () => turn > 8,
        wait: (_) async {},
        ask: (messages, tools, acc) async {
          final size = toolConversationChars(messages);
          sizes.add(size);
          final fit = azureToolTurn(20000, most: 17700, messageChars: size, toolChars: 0);
          if (fit.shortenTo case final most?) throw ToolContextFull('Too long', shortenTo: most, atMost: fit.atMost);
          if (turn > 0) {
            final newest = '${messages.last['content']}';
            for (var i = 1; i <= names.length; i++) {
              expect(newest, contains('Step $i became read_source'), reason: 'every answer keeps its start');
            }
            expect(newest, contains('left out'));
            expect('The job so far:'.allMatches(newest), hasLength(1));
          }
          turn++;
          feed(acc, {'content': [for (final n in names) '### Step\nUse read_source to read the source $n.\n'].join('\n')});
          end(acc);
        },
        toolcall: (model, instruction, text, tools) async => ToolcallAnswer('make_calls', {
          'calls': [for (final (i, n) in names.indexed) {'step': i + 1, 'tool': 'read_source', 'name': n}],
        }),
      );
      await run.run();
      expect(turn, 9);
      expect(run.messages[1]['content'], transitLaunchPrompt);
      printOnFailure('$sizes');
    });

    test('a source read on its own arrives whole in a 20000 token minute', () async {
      final names = toolBenchmarkSources.keys.toList();
      var turn = 0;
      final run = ToolBenchmarkRun(
        kind: kScaleDownTransit,
        prompt: transitLaunchPrompt,
        workspace: desk,
        stopped: () => turn > names.length,
        wait: (_) async {},
        ask: (messages, tools, acc) async {
          final fit = azureToolTurn(20000, most: 17700, messageChars: toolConversationChars(messages), toolChars: 0);
          if (fit.shortenTo case final most?) throw ToolContextFull('Too long', shortenTo: most, atMost: fit.atMost);
          if (turn > 0) {
            expect('${messages.last['content']}', contains(toolBenchmarkSources[names[turn - 1]]!.text.trim()), reason: names[turn - 1]);
          }
          if (turn++ < names.length) {
            feed(acc, {'content': '### Step\nUse read_source to read the source ${names[turn - 1]}.\n'});
          }
          end(acc);
        },
        toolcall: (model, instruction, text, tools) async => ToolcallAnswer('read_source', {'name': names[turn - 1]}),
      );
      await run.run();
      expect(turn, names.length + 1);
    });

    test('ends as a refusal when there is nothing left to shorten', () async {
      await expectLater(long([], max: 10).run(), throwsA(isA<ToolModelRefused>()));
    });

    test('is recognised by the reason, or by its length when none is given', () {
      expect(toolContextFull(400, "This model's maximum context length is 262144 tokens.", chars: 10), isTrue);
      expect(toolContextFull(400, '', chars: 560000), isTrue);
      expect(toolContextFull(400, 'Bad Request', chars: 560000), isTrue);
      expect(toolContextFull(400, '{"status":400}', chars: 560000), isTrue);
      expect(toolContextFull(400, '', chars: 5000), isFalse);
      expect(toolContextFull(400, 'Unknown field reasoning_effort', chars: 560000), isFalse);
      expect(toolContextFull(401, '', chars: 560000), isFalse);
    });
  });

  group('Help to finish', () {
    const brand = {
      'colors': [
        {'name': 'midnight', 'value': '#0B1D3A'},
        {'name': 'signal', 'value': '#FF5A36'},
        {'name': 'tide', 'value': '#17A2A2'},
        {'name': 'brass', 'value': '#D9A441'},
        {'name': 'sand', 'value': '#F5EFE3'},
        {'name': 'ink', 'value': '#1B2430'},
      ],
      'heading_font': 'Cambria',
      'body_font': 'Calibri',
    };
    setUp(() => desk = ToolWorkspace(
          documents: documents,
          film: _Film(),
          images: _Images(),
          models: _Models(),
          recorder: ReplayRecorder(milliseconds: () => now),
        ));

    test('finish says what the brief still asks for, never what the facts should be', () async {
      final run = direct([_wholeJob, for (var i = 0; i < 3; i++) [_wholeJob.last]]);
      await run.run();
      final told = '${run.messages.firstWhere((m) => '${m['content']}'.startsWith('Not finished yet: every'))['content']}';
      expect(told, allOf(contains('plan.docx has 1 pages; the brief asks for 8 to 16'), contains('it lacks tide, brass, sand, ink'), contains('set_theme')));
      for (final secret in ['3420', '3,420', '3490', '2800', '2,800', 'late', 'tagline', 'Tagline', '90%']) {
        expect(told, isNot(contains(secret)));
      }
      expect(desk.summary, 'Done.', reason: 'a model that can\'t do better may still stop');
      expect(run.failedCalls, 0);

      final saved = jsonDecode(jsonEncode(run.save())) as Map<String, dynamic>;
      saved['messages'][0]['content'] = 'old tools';
      desk = ToolWorkspace(documents: documents, film: _Film(), images: _Images(), models: _Models(), recorder: ReplayRecorder(milliseconds: () => now));
      final again = direct([])..restore(saved);
      expect('${again.messages.last['content']}', allOf(contains('What the files still lack'), contains('plan.docx has 1 pages')));
      expect(again.messages.first['content'], toolSystemPrompt(scaleDown: false));
    });

    test('a file can get the right theme later, and keeps its content and old names', () async {
      for (final c in _wholeJob.take(_wholeJob.length - 1)) {
        await desk.run(c['name'] as String, {...c['args'] as Map<String, dynamic>});
      }
      desk.files['plan.docx']!.theme = {
        'colors': [{'name': 'primary', 'value': '#0B1D3A'}],
        'heading_font': 'Arial',
        'body_font': 'Arial',
      };
      final calls = jsonEncode(desk.files['plan.docx']!.calls);
      for (final name in [...desk.files.keys]) {
        await desk.run('set_theme', {'file': name, 'theme': brand});
      }
      expect(desk.shortfalls.where((s) => s.contains('theme of')), isEmpty);
      expect(jsonEncode(desk.files['plan.docx']!.calls), calls);
      expect(desk.files['plan.docx']!.colors, containsPair('primary', '0B1D3A'));
      final checks = {for (final c in toolBenchmarkChecks(desk, calls: 1, failed: 0)) c.label: c.pass};
      expect(checks['Every file uses the exact brand colours'], isTrue);
      expect(checks['Every file uses the brand fonts'], isTrue);
    });

    test('create_file gets by without a title, and later files without a theme', () async {
      await expectLater(desk.run('create_file', {'file': 'plan.docx'}),
          throwsA(isA<ToolCallError>().having((e) => e.message, 'message', contains('"heading_font"'))));
      await desk.run('create_file', {'file': 'longitude-plan.docx', 'theme': brand});
      await desk.run('create_file', {'file': 'pitch.pptx'});
      expect(desk.files['longitude-plan.docx']!.title, 'Longitude plan');
      expect(desk.files['pitch.pptx']!.theme, brand);
    });

    test('replies that change nothing are answered with how to make a file', () async {
      final look = [_call('list_sources', {})];
      final run = direct([look, look, look, look]);
      await run.run();
      expect(run.messages.where((m) => m['role'] == 'user' && '${m['content']}'.contains('did not change any file')), isNotEmpty);
    });

    test('a broken call is asked again, and the model hears about it', () async {
      var asked = 0;
      final run = ToolBenchmarkRun(
        kind: kTransitLaunch,
        prompt: 'Make it.',
        workspace: desk,
        stopped: () => asked > 2,
        wait: (_) async {},
        ask: (messages, tools, acc) async {
          if (++asked < 3) throw const ToolTurnRetry('invalid tool generation', garbled: true);
          expect('${messages.last['content']}', contains('came out broken'));
          end(acc);
        },
      );
      await run.run();
      expect(asked, 3);
      expect(toolCallGarbled('your request resulted in an invalid tool generation. Try updating the messages or tool definitions'), isTrue);
      expect(toolCallGarbled('invalid tool definition: name is missing'), isFalse);
    });

    test('a conversation that can\'t be shortened enough starts from the files', () async {
      var asked = 0;
      final run = ToolBenchmarkRun(
        kind: kTransitLaunch,
        prompt: 'Make it.',
        workspace: desk,
        stopped: () => false,
        wait: (_) async {},
        ask: (messages, tools, acc) async {
          if (++asked > 1 && messages.length > 2) throw const ToolContextFull('Too long');
          final job = asked == 1 ? _wholeJob.sublist(0, 2) : const <Map<String, dynamic>>[];
          for (final (i, c) in job.indexed) {
            feed(acc, {'tool_calls': [{'index': i, 'id': 'c$i', 'function': {'name': c['name'], 'arguments': jsonEncode(c['args'])}}]});
          }
          if (asked > 1) expect('${messages.last['content']}', allOf(startsWith('Make it.'), contains('plan.docx: 1 blocks')));
          if (asked > 1) throw StateError('seen');
          end(acc);
        },
      );
      await expectLater(run.run(), throwsStateError);
      expect(desk.files['plan.docx']!.calls, hasLength(1));
    });

    test('a refusal that names the most output is understood', () {
      expect(toolOutputLimit('max_tokens=4733 cannot be greater than max_model_len=max_total_tokens=4096. Please request fewer output tokens. (parameter=max_tokens, value=4733)'), 4096);
      expect(toolOutputLimit('max_tokens must be less than or equal to 8192'), 8192);
      expect(toolOutputLimit('Unsupported parameter: max_tokens'), isNull);
    });

    test('the tools for a small quota are much shorter and still whole', () {
      final all = benchmarkToolDefinitions(), small = compactToolDefinitions();
      expect(jsonEncode(small).length, lessThan(jsonEncode(all).length * .75));
      expect([for (final t in small) (t['function'] as Map)['name']], [for (final t in all) (t['function'] as Map)['name']]);
      expect(jsonEncode(small), contains('Takes the same as'));
    });

    test('a run that only got facts wrong has nothing left to go on with', () {
      expect(toolCheckMendable('Word plan of 8 to 16 pages'), isTrue);
      expect(toolCheckMendable('Read every source before starting'), isFalse);
      final labels = {for (final c in toolBenchmarkChecks(desk, calls: 0, failed: 0)) c.label};
      expect(labels.where((l) => !toolCheckMendable(l)), hasLength(6));
    });
  });

  group('Picking up a run', () {
    ToolWorkspace fresh() => ToolWorkspace(
          documents: documents,
          film: _Film(),
          images: _Images(),
          models: _Models(),
          recorder: ReplayRecorder(milliseconds: () => now),
      holdsToBrief: false,
        );

    test('it goes on where it was kept, through JSON, with the same replay', () async {
      Map<String, dynamic>? saved;
      final broken = direct([_wholeJob.sublist(0, 4), _wholeJob.sublist(4, 6)], failAt: [for (var i = 2; i < 30; i++) i]);
      await expectLater(broken.run(), throwsA(isA<ToolTurnRetry>()));
      saved = jsonDecode(jsonEncode(broken.save())) as Map<String, dynamic>;
      final before = desk.recorder.now, builds = documents.built.length;

      desk = fresh();
      final run = direct([_wholeJob.sublist(6)])..restore(saved);
      expect(desk.files.keys, ['plan.docx', 'model.xlsx', 'pitch.pptx']);
      expect(documents.built.length, builds, reason: 'nothing is made twice');
      await run.run();
      expect(desk.summary, 'Done.');
      final result = await run.result({'model': 'Demo', 'effort': ''});
      expect((result.calls, result.failedCalls, result.finished), (_wholeJob.length, 0, true));
      final data = dataOf(result.page);
      expect(data['total'], greaterThan(before));
      expect(data['mainTokens'], containsPair('total', 3 * 1050));
      expect((data['versions'] as Map)['plan.docx'].last['pages'], isNotEmpty);
      final times = [for (final e in data['events'] as List) e[1] as int];
      expect(times, [...times]..sort());
    });

    test('calls cut off halfway are answered, so the conversation stays valid', () async {
      var stop = false;
      final run = ToolBenchmarkRun(
        kind: kTransitLaunch,
        prompt: 'Make it.',
        workspace: desk,
        stopped: () => stop,
        onProgress: (phase, detail) => stop = detail == 'edit_document',
        ask: (messages, tools, acc) async {
          for (final (i, c) in _wholeJob.take(4).indexed) {
            feed(acc, {'tool_calls': [{'index': i, 'id': 'c$i', 'function': {'name': c['name'], 'arguments': jsonEncode(c['args'])}}]});
          }
          end(acc);
        },
      );
      await run.run();
      expect(desk.files.keys, ['plan.docx']);
      final saved = jsonDecode(jsonEncode(run.save())) as Map<String, dynamic>;

      desk = fresh();
      final next = direct([_wholeJob.sublist(2)])..restore(saved);
      final asked = [for (final m in next.messages) if (m['role'] == 'assistant') for (final c in m['tool_calls'] as List) c['id']];
      expect([for (final m in next.messages) if (m['role'] == 'tool') m['tool_call_id']], asked);
      expect('${next.messages.lastWhere((m) => m['role'] == 'tool')['content']}', contains('interrupted before this call'));
      await next.run();
      final result = await next.result({'model': 'Demo', 'effort': ''});
      expect((result.calls, result.failedCalls, result.finished), (_wholeJob.length, 0, true));
    });

    test('a run from before checkpoints is rebuilt from its replay and transcript', () async {
      final old = direct([_wholeJob.sublist(0, 4), _wholeJob.sublist(4, 8)]);
      await old.run();
      expect(desk.summary, isNull);
      final page = utf8.encode((await old.result({'model': 'Demo', 'effort': ''})).page);
      expect(toolReplayUnfinished(page), isTrue);

      desk = fresh();
      final run = direct([_wholeJob.sublist(8)]);
      await run.rebuild(page, old.transcript);
      expect(desk.files.keys, ['plan.docx', 'model.xlsx', 'pitch.pptx', 'map.svg']);
      expect(desk.files['map.svg']!.content, '<svg>a < b</svg>');
      expect(desk.files['pitch.pptx']!.calls, hasLength(1));
      await run.run();
      final result = await run.result({'model': 'Demo', 'effort': ''});
      expect((result.calls, result.finished), (_wholeJob.length, true));
      final storedChecks = {
        for (final c in toolReplayChecks(utf8.encode(result.page))!)
          c['label'] as String: c['pass'] as bool,
      };
      expect(storedChecks['All deliverables made'], isTrue);
      expect(storedChecks['Finished the job itself'], isTrue);
      expect(result.checks.firstWhere((c) => c.label == 'All deliverables made').pass, isTrue);
    });
  });

  test('a page with </script> in a file stays whole, also in a stored replay', () async {
    final web = [..._wholeJob]
      ..[6] = _call('create_file', {'file': 'map.html', 'title': 'Map', 'theme': _theme})
      ..[7] = _call('write_file', {'file': 'map.html', 'content': '<html><script>go()</script></html>'});
    final run = direct([web]);
    await run.run();
    final page = (await run.result({'model': 'Demo', 'effort': ''})).page;
    expect(dataOf(page)['versions']['map.html'].last['src'], contains('</script>'));

    final old = page.replaceAll(r'<', '<').replaceFirst('Play film', 'An older player');
    final now = utf8.decode(currentToolReplay(utf8.encode(old)));
    expect(now, page);
    expect(currentToolReplay(utf8.encode(now)), utf8.encode(now));
    expect(currentToolReplay(utf8.encode('<html></html>')), utf8.encode('<html></html>'));
  });

  test('kept runs are listed newest first, and the oldest make room', () async {
    final dir = Directory.systemTemp.createTempSync('luma_kept');
    addTearDown(() => dir.deleteSync(recursive: true));
    final folder = ToolRunFolder(dir.path, keep: 2);
    for (final (i, id) in ['a1', 'a2', 'a3'].indexed) {
      await folder.save(id, meta: {'savedAtMs': i, 'name': id}, state: {'n': i});
    }
    expect((await folder.list()).map((m) => m['id']), ['a3', 'a2']);
    expect(await folder.state('a1'), isNull);
    expect(await folder.state('../a2'), isNull);
    expect((await folder.state('a2'))!['n'], 1);
    await folder.drop('a2');
    expect(await folder.meta('a2'), isNull);
  });

  group('Responses API', () {
    void send(ToolTurnAccumulator acc, Map<String, Object?> event) {
      now += 100;
      acc.addLine('event: ${event['type']}');
      acc.addLine('data: ${jsonEncode(event)}');
    }

    void item(ToolTurnAccumulator acc, int index, Map<String, Object?> item, {bool done = true}) =>
        send(acc, {'type': 'response.output_item.${done ? 'done' : 'added'}', 'output_index': index, 'item': item});

    Map<String, Object?> call(int i, String name, String args) =>
        {'type': 'function_call', 'id': 'fc_$i', 'status': 'completed', 'call_id': 'call_$i', 'name': name, 'arguments': args};

    test('a run goes through, and each request hands the last reply back', () async {
      final requests = <Map<String, dynamic>>[];
      final run = ToolBenchmarkRun(
        kind: kTransitLaunch,
        prompt: 'Make it.',
        workspace: desk,
        stopped: () => false,
        ask: (messages, tools, acc) async {
          requests.add(jsonDecode(jsonEncode(responsesRequestBody({
            'model': 'gpt-6-astra',
            'messages': messages,
            'tools': tools,
            'reasoning_effort': 'xhigh',
            'max_completion_tokens': 9000,
          }))) as Map<String, dynamic>);
          final calls = requests.length == 1 ? _wholeJob.sublist(0, 2) : _wholeJob.sublist(2);
          item(acc, 0, {'type': 'reasoning', 'id': 'rs_1', 'summary': <Object>[], 'encrypted_content': 'secret${requests.length}'});
          for (final (i, c) in calls.indexed) {
            final args = jsonEncode(c['args']);
            item(acc, i + 1, call(i, c['name'] as String, ''), done: false);
            send(acc, {'type': 'response.function_call_arguments.delta', 'output_index': i + 1, 'delta': args.substring(0, 1)});
            send(acc, {'type': 'response.function_call_arguments.delta', 'output_index': i + 1, 'delta': args.substring(1)});
            item(acc, i + 1, call(i, c['name'] as String, args));
          }
          expect(acc.done, isFalse);
          send(acc, {
            'type': 'response.completed',
            'response': {
              'model': 'gpt-6-astra',
              'error': null,
              'usage': {'input_tokens': 1000, 'input_tokens_details': {'cached_tokens': 400}, 'output_tokens': 50, 'total_tokens': 1050},
            },
          });
          expect(acc.done, isTrue);
          expect(acc.usage.cacheReadTokens, 400);
        },
      );
      await run.run();
      expect(desk.summary, 'Done.');
      expect(run.failedCalls, 0);
      expect(run.main.toJson(), containsPair('total', 2100));

      final first = requests.first;
      expect(first['reasoning'], {'effort': 'xhigh'});
      expect(first['max_output_tokens'], 9000);
      expect(first['store'], isFalse);
      expect(first.keys, isNot(contains('messages')));
      expect(first.keys, isNot(contains('reasoning_effort')));
      expect(first['tools'].first, allOf(containsPair('name', benchmarkTools.first.name), containsPair('strict', false), contains('parameters')));
      expect((first['input'] as List).map((m) => m['role']), ['system', 'user']);

      final handed = (requests[1]['input'] as List).sublist(2);
      expect(handed.map((m) => m['type']), ['reasoning', 'function_call', 'function_call', 'function_call_output', 'function_call_output']);
      expect(handed.first['encrypted_content'], 'secret1');
      expect(handed[1]['arguments'], jsonEncode(_wholeJob.first['args']));
      expect(handed.map((m) => m['call_id']).skip(1), ['call_0', 'call_1', 'call_0', 'call_1']);
      expect(handed.any((m) => m.containsKey('id') || m.containsKey('status')), isFalse);
    });

    test('a reply cut off keeps its half call, and drops thinking that led nowhere', () {
      final acc = ToolTurnAccumulator(desk.recorder);
      item(acc, 0, call(0, 'write_file', ''), done: false);
      send(acc, {'type': 'response.function_call_arguments.delta', 'output_index': 0, 'delta': '{"file"'});
      item(acc, 1, {'type': 'reasoning', 'summary': <Object>[], 'encrypted_content': 'x'});
      send(acc, {'type': 'response.incomplete', 'response': {'incomplete_details': {'reason': 'max_output_tokens'}}});
      expect(acc.turn.finishReason, 'length');
      expect((acc.turn.calls.single['function'] as Map)['arguments'], '{"file"');
      expect(acc.turn.responseItems, [
        {'type': 'function_call', 'call_id': 'call_0', 'name': 'write_file', 'arguments': '{"file"'},
      ]);
    });

    test('text and failures are read', () {
      final acc = ToolTurnAccumulator(desk.recorder);
      send(acc, {'type': 'response.output_text.delta', 'output_index': 0, 'delta': 'Hello'});
      expect(acc.turn.content, 'Hello');
      send(acc, {'type': 'response.failed', 'response': {'error': {'code': 'server_error', 'message': 'Broke'}}});
      expect((acc.error, acc.turn.finishReason, acc.done), ('Broke', 'error', true));
    });

    test('a model without reasoning is not asked for it', () {
      final body = responsesRequestBody({
        'model': 'gpt-4o',
        'messages': [
          {'role': 'assistant', 'response_items': [{'type': 'reasoning', 'encrypted_content': 'x'}, {'type': 'message', 'role': 'assistant', 'content': <Object>[]}]},
        ],
      }, encryptedReasoning: false);
      expect(body.keys, isNot(anyOf(contains('include'), contains('reasoning'))));
      expect((body['input'] as List).map((i) => i['type']), ['message']);
    });

    test('the refusal that names it is recognised', () {
      expect(wantsResponsesApi('To use function tools, use /v1/responses or set reasoning_effort to \'none\'.'), isTrue);
      expect(wantsResponsesApi('Unsupported value: \'reasoning_effort\' does not support \'none\''), isFalse);
    });
  });

  group('ScaleDown', () {
    test('steps are read, and a heading inside a block is not one', () {
      final steps = parseScaleDownSteps('Hello.\n\n### Step\nWrite map.svg.\n```svg\n<svg>\n### Step\n</svg>\n```\n### Step 2\nFinish.\n');
      expect(steps.map((s) => s.sentences), ['Write map.svg.', 'Finish.']);
      expect(steps.first.blocks, ['<svg>\n### Step\n</svg>']);
      expect(steps.last.blocks, isEmpty);
      expect(steps.first.cut, isFalse);
      expect(parseScaleDownSteps('### Step\nA\n```\n{"title":').single.cut, isTrue);
    });

    test('a block goes straight to the tool', () {
      BenchmarkTool tool(String name) => benchmarkTools.firstWhere((t) => t.name == name);
      Map<String, dynamic> merge(String name, Map<String, dynamic> args, [List<String> blocks = const [], bool cut = false]) =>
          mergeScaleDownBlock(tool(name), args, ScaleDownStep('', blocks, cut: cut));
      Matcher refused(String why, {bool misrouted = false}) =>
          throwsA(isA<ToolCallError>().having((e) => e.message, 'message', contains(why)).having((e) => e.misrouted, 'misrouted', misrouted));
      expect(merge('edit_slides', {'file': 'a.pptx', 'slides': 'made up'}, ['{"title":"One"}']),
          {'file': 'a.pptx', 'slides': [{'title': 'One'}]});
      expect(merge('edit_sheet', {'sheet': 'A'}, ['{"cells":[]}']), {'sheet': 'A', 'cells': <Object>[]});
      expect(merge('write_file', {'file': 'a.svg'}, ['<svg/>'])['content'], '<svg/>');
      expect(merge('replace_in_file', {'file': 'a.svg'}, ['fill="red"', 'fill="#FF5A36"']), {'file': 'a.svg', 'find': 'fill="red"', 'replace': 'fill="#FF5A36"'});
      expect(merge('replace_in_file', {'file': 'a.svg'}, ['{"find":"a","replace":"b"}'])['replace'], 'b');
      const code = 'const s = "a\\n";\nctx.fillText(s, 1, 2);';
      expect(merge('edit_film', {'file': 'f.mp4', 'action': 'append', 'name': 'Dawn', 'seconds': 6}, [code]),
          {'file': 'f.mp4', 'action': 'append', 'scenes': [{'name': 'Dawn', 'seconds': 6, 'code': code}]});
      expect(merge('edit_film', {'seconds': 6}, ['[{"name":"A","seconds":5,"code":"x"}]'])['scenes'], [{'name': 'A', 'seconds': 5, 'code': 'x'}]);
      expect(() => merge('edit_film', {}, [code]), refused('how many seconds', misrouted: true));
      expect(() => merge('edit_slides', {}, ['{oops']), refused('not valid JSON'));
      expect(() => merge('edit_slides', {}, ['{"title":'], true), refused('cut off'));
      expect(() => merge('edit_slides', {}, ['{}', '{}']), refused('2 blocks'));
      expect(() => merge('edit_slides', {}), refused('no block', misrouted: true));
      expect(() => merge('finish', {'summary': 'x'}, ['{"title":"Closing"}']), refused('takes no block', misrouted: true));
      for (final d in benchmarkToolDefinitions(scaleDown: true)) {
        final function = d['function'] as Map;
        expect((function['parameters'] as Map)['properties'], isNot(anyOf(contains('slides'), contains('content'), contains('scenes'))));
      }
    });

    test('JSON written by hand is put right, and broken JSON is not guessed at', () {
      expect(looseJson('{"a": "one\ntwo", "b": [1, 2,], }'), {'a': 'one\ntwo', 'b': [1, 2]});
      expect(looseJson(r'''{"code": "/\d+/.test(x), \'a\', \"b\", \n\u0041,]"}'''), {'code': '/\\d+/.test(x), \'a\', "b", \nA,]'});
      expect(() => looseJson('{"a": 1 "b": 2}'), throwsFormatException);
    });

    test('a call that says something the step does not is refused', () {
      String? wrong(String name, Map<String, dynamic> call, String said, {bool strict = true}) =>
          scaleDownMismatch(benchmarkTools.firstWhere((t) => t.name == name), call, said, ['plan.docx', 'pitch4.pptx', 'model.xlsx'], strict: strict);
      Map<String, dynamic> slide(String action, [int? at, int? count]) => {'file': 'pitch4.pptx', 'action': action, if (at != null) 'at': at, if (count != null) 'count': count, 'slides': [1, 2]};
      expect(wrong('edit_slides', slide('replace', 3), 'Replace the slides at index 3 of pitch4.pptx.'), isNull);
      expect(wrong('edit_slides', slide('replace', 4), 'Replace the slides at index 3 of pitch4.pptx.'), contains('index 4'));
      expect(wrong('edit_slides', slide('replace'), 'Replace a slide of pitch4.pptx.'), contains('index'));
      expect(wrong('edit_slides', slide('replace', 3), 'Append to pitch4.pptx after slide 3.'), contains('append'));
      expect(wrong('edit_slides', slide('append'), 'Use edit_slides on pitch4.pptx to append.'), isNull);
      expect(wrong('edit_slides', slide('append'), 'Append to plan.docx.'), contains('pitch4.pptx'));
      expect(wrong('edit_slides', slide('append'), 'Append to the pitch.'), isNull);
      expect(wrong('edit_slides', slide('replace', 3, 2), 'Replace index 3 in pitch4.pptx.'), isNull);
      expect(wrong('edit_slides', slide('replace', 3, 1), 'Replace index 3 in pitch4.pptx.'), contains('how many'));
      expect(wrong('edit_slides', slide('delete', 3, 3), 'Delete slides 3 to 5 of pitch4.pptx.', strict: false), isNull);
      expect(wrong('edit_sheet', {'file': 'model.xlsx', 'sheet': 'Fleet'}, 'Update the fleet sheet of model.xlsx.'), isNull);
      expect(wrong('edit_sheet', {'file': 'model.xlsx', 'sheet': 'Fleets'}, 'Update the Fleet sheet of model.xlsx.'), contains('Fleets'));
      expect(wrong('edit_sheet', {'file': 'model.xlsx', 'sheet': 'Fleet', 'action': 'replace'}, 'Update the Fleet sheet of model.xlsx.'), contains('replace'));
      expect(wrong('finish', {'summary': 'x'}, 'Look at the deck.'), isNotNull);
      expect(wrong('create_file', {'file': 'film.mp4'}, 'Create film.mp4, titled Film.'), isNull);
      expect(wrong('create_file', {'file': 'movie.mp4'}, 'Create film.mp4, titled Film.'), isNotNull);
    });

    /// A run whose replies are [replies], with ScaleDown played by [toolcall].
    ToolBenchmarkRun scripted(List<String> replies, AskToolcall toolcall) {
      var n = 0;
      return ToolBenchmarkRun(
        kind: kScaleDownTransit,
        prompt: transitLaunchPrompt,
        workspace: desk,
        stopped: () => false,
        wait: (_) async {},
        ask: (messages, tools, acc) async {
          feed(acc, {'content': n < replies.length ? replies[n++] : 'Nothing left.'});
          end(acc);
        },
        toolcall: toolcall,
      );
    }

    const finish = '### Step\nUse finish. Everything is done.\n';
    Future<ToolcallAnswer> finisher(String model, String instruction, String text, List<Map<String, Object>> tools) async =>
        const ToolcallAnswer('finish', {'summary': 'Done.'});

    test('a job without a file is never finished, and says why it ended', () async {
      final run = scripted([for (var i = 0; i < 20; i++) finish], finisher);
      await run.run();
      expect(desk.summary, isNull);
      expect(run.stalled, 'It asked to finish 6 times without making anything.');
      expect(run.messages, hasLength(4), reason: 'its earlier finishes are not read back');
      expect('${run.messages.last['content']}', contains('No file has been made'));

      final again = scripted([finish], finisher)..restore(jsonDecode(jsonEncode(run.save())) as Map<String, dynamic>);
      expect(again.messages.where((m) => m['role'] == 'assistant'), isEmpty);
      expect('${again.messages.last['content']}', allOf(contains(transitLaunchPrompt), contains('Still missing')));
    });

    test('a job whose files were all refused says what was wrong with them', () async {
      const reply = '### Step\nUse create_file to create plan.xyz.\n\n$finish';
      final run = scripted([for (var i = 0; i < 20; i++) reply], (model, instruction, text, tools) async {
        final steps = [for (final m in RegExp(r'^STEP (\d+)$', multiLine: true).allMatches(text)) int.parse(m[1]!)];
        final calls = [
          {'step': 1, 'tool': 'create_file', 'file': 'plan.xyz', 'title': 'Plan'},
          {'step': 2, 'tool': 'finish', 'summary': 'Done.'},
        ];
        if (steps.isEmpty) return const ToolcallAnswer('finish', {'summary': 'Done.'});
        return ToolcallAnswer('make_calls', {'calls': [for (final c in calls) if (steps.contains(c['step'])) c]});
      });
      await run.run();
      expect(desk.summary, isNull);
      expect(run.stalled, allOf(contains('without making anything'), contains('(create_file): ')));
    });

    test('getting further earns new tries to finish, standing still does not', () async {
      Future<void> refused() => expectLater(desk.run('finish', {'summary': 'x'}), throwsA(isA<ToolCallError>()));
      await desk.run('create_file', {'file': 'pitch.pptx', 'title': 'P', 'theme': _theme});
      await desk.run('edit_slides', {'file': 'pitch.pptx', 'action': 'append', 'slides': [{'title': 'A'}]});
      for (var i = 0; i < 3; i++) {
        await refused();
      }
      await desk.run('read_source', {'name': 'company'});
      for (var i = 0; i < 3; i++) {
        await refused();
      }
      await desk.run('finish', {'summary': 'x'});
      expect(desk.summary, 'x');
    });

    test('a wrong call never damages a file, whatever ScaleDown answers', () async {
      await desk.run('create_file', {'file': 'pitch.pptx', 'title': 'P', 'theme': _theme});
      await desk.run('edit_slides', {'file': 'pitch.pptx', 'action': 'append', 'slides': [for (var i = 0; i < 6; i++) {'title': 'Slide $i'}]});
      final before = jsonEncode(desk.files['pitch.pptx']!.calls);
      const step = '### Step\nUse edit_slides on pitch.pptx to replace the slide at index 2.\n```\n{"title":"New"}\n```\n';
      final bad = <ToolcallAnswer>[
        const ToolcallAnswer('edit_slides', {'file': 'pitch.pptx', 'action': 'replace', 'at': 3}),
        const ToolcallAnswer('edit_slides', {'file': 'pitch.pptx', 'action': 'delete', 'at': 2}),
        const ToolcallAnswer('edit_slides', {'file': 'pitch.pptx', 'action': 'append'}),
        const ToolcallAnswer('finish', {'summary': 'Done.'}),
        const ToolcallAnswer('look_at_file', {'file': 'pitch.pptx'}),
        const ToolcallAnswer('made_up', {}),
      ];
      for (final b in bad) {
        await scripted([step], (model, instruction, text, tools) async => b).run();
        expect(jsonEncode(desk.files['pitch.pptx']!.calls), before, reason: '${b.name} ${b.args}');
        expect(desk.summary, isNull);
        // The larger model getting it right is all it takes.
        desk.files['pitch.pptx']!.calls.length = 1;
        await scripted([step], (model, instruction, text, tools) async => model == kToolcallFast
            ? b
            : const ToolcallAnswer('edit_slides', {'file': 'pitch.pptx', 'action': 'replace', 'at': 2})).run();
        expect(desk.files['pitch.pptx']!.calls, hasLength(2));
        expect(desk.files['pitch.pptx']!.calls.last, {'action': 'replace', 'at': 2, 'slides': [{'title': 'New'}]});
        desk.files['pitch.pptx']!.calls.length = 1;
      }
    });

    test('a review only says what can be found, and never brings an old figure back', () async {
      await desk.run('create_file', {'file': 'pitch.pptx', 'title': 'P', 'theme': _theme});
      await desk.run('edit_slides', {'file': 'pitch.pptx', 'action': 'append', 'slides': [{'title': 'A'}, {'title': 'B'}]});
      final file = desk.files['pitch.pptx']!;
      file.report = {
        ...file.report,
        'text': 'EUR 2,900 million\nAsia-Pacific, Q3 2029\nEUR 2,800 million\nFunicular 99 million',
        'openWarnings': ['slides[1].elements[2]: the text is taller than its box.'],
      };
      List<String> notes(Map<String, Object> problem) =>
          reviewNotes(file, ToolcallAnswer('send_back', {'problems': [{'part': 1, ...problem}]}), transitLaunchPrompt);
      Map<String, Object> fact(String quote, String evidence) => {'problem': 'wrong_or_outdated_fact', 'quote': quote, 'evidence': evidence};
      expect(notes(fact('EUR 2,900 million', 'We now ask for EUR 2,800 million, not 2,900.')).single, allOf(contains('EUR 2,900 million'), contains('We now ask for')));
      expect(notes(fact('Q3 2029', 'Asia-Pacific opens in Q1 2030, not Q3 2029.')), hasLength(1));
      expect(notes(fact('EUR 2,800 million', 'Funding asked for: EUR 2,900 million.')), isEmpty, reason: 'the old figure');
      expect(notes(fact('Funicular 99 million', 'Funding asked for: EUR 2,900 million.')), isEmpty, reason: 'replaced evidence');
      expect(notes(fact('EUR 3,100 million', 'We now ask for EUR 2,800 million')), isEmpty, reason: 'not in the file');
      expect(notes(fact('EUR 2,900 million', 'We ask for a billion')), isEmpty, reason: 'not in a source');
      expect(notes({'problem': 'wrong_or_outdated_fact'}), isEmpty);
      expect(notes({'problem': 'missing_content', 'evidence': 'with speaker notes on every slide'}), hasLength(1));
      expect(notes({'problem': 'missing_content'}), isEmpty);
      expect(notes({'problem': 'layout_warning', 'evidence': 'the text is taller than its box'}), hasLength(1));
      expect(notes({'problem': 'no_motion'}), isEmpty);
      expect(notes({'problem': 'off_brand_colour'}), isEmpty);
      expect(jsonEncode(reviewTools([file])), allOf(contains('missing_chart'), isNot(contains('no_motion'))));
    });

    test('the reviewer reads what is there now, not what was replaced', () async {
      await desk.run('create_file', {'file': 'pitch.pptx', 'title': 'P', 'theme': _theme});
      Future<void> slides(Map<String, Object> args) => desk.run('edit_slides', {'file': 'pitch.pptx', ...args});
      await slides({'action': 'append', 'slides': [{'title': 'OldOne'}, {'title': 'Gone'}, {'title': 'Last'}]});
      await slides({'action': 'replace', 'at': 0, 'slides': [{'title': 'NewOne'}]});
      await slides({'action': 'delete', 'at': 1});
      await desk.run('create_file', {'file': 'model.xlsx', 'title': 'M', 'theme': _theme});
      for (final (action, at) in [('update', 'A1'), ('replace', 'B7')]) {
        await desk.run('edit_sheet', {'file': 'model.xlsx', 'sheet': 'Fleet', 'action': action, 'cells': [{'at': at, 'rows': <Object>[]}]});
      }
      String now(String name) => reviewText(desk, [desk.files[name]!], '').split('WHAT IS IN IT NOW').last;
      expect(now('pitch.pptx').trim(), 'PART 0\n{"title":"NewOne"}\nPART 1\n{"title":"Last"}');
      expect(now('model.xlsx'), allOf(contains('B7'), isNot(contains('A1'))));
    });

    test('without a reviewer the job still finishes', () async {
      for (final c in _wholeJob.take(_wholeJob.length - 1)) {
        await desk.run(c['name'] as String, {...c['args'] as Map<String, dynamic>});
      }
      final run = scripted(['### Step\nUse finish. Done.\n'], (model, instruction, text, tools) async {
        if (instruction == reviewInstruction) throw const ToolTurnRetry('503');
        return const ToolcallAnswer('finish', {'summary': 'Done.'});
      });
      await run.run();
      expect(desk.summary, 'Done.');
      expect(run.recorder.calls.where((c) => c['review'] == true), isEmpty);
      expect(run.beforeReview, isNull);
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
            text.write('### Step\nUse ${c['name']} to ${args['action'] ?? 'work'} on ${args['file']} ${args['sheet'] ?? ''}.\n');
            if (block.isNotEmpty) {
              text.write('```\n${block['content'] ?? block['code'] ?? block['script'] ?? jsonEncode(block)}\n```\n');
            }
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
              return const ToolcallAnswer('send_back', {'problems': [
                {'file': 'pitch.pptx', 'part': 0, 'problem': 'motif_missing'},
                {'file': 'pitch.pptx', 'part': 7, 'problem': 'too_empty'},
                {'file': 'pitch.pptx', 'part': 0, 'problem': 'invented'},
                {'part': 0, 'problem': 'motif_missing'},
              ]}, usage);
            }
            return const ToolcallAnswer('approve', {}, usage);
          }
          if (model == kToolcall) expect(text, contains('pitch.pptx is still empty'));
          final numbers = [for (final m in RegExp(r'^STEP (\d+)$', multiLine: true).allMatches(text)) int.parse(m[1]!)];
          if (numbers.isEmpty) return ToolcallAnswer('finish', queue.last['args'] as Map<String, dynamic>, usage);
          final calls = <Map<String, dynamic>>[];
          for (final n in numbers) {
            final c = queue[n - 1];
            if (model == kToolcallFast && c['name'] == 'edit_slides' && !misrouted) {
              misrouted = true;
              calls.add({'step': n, 'tool': 'edit_slides', 'file': 'wrong.pptx', 'action': 'append'});
            } else {
              calls.add({'made_up': 1, 'seconds': '', ...c['args'] as Map<String, dynamic>, 'step': n, 'tool': c['name']});
            }
          }
          return ToolcallAnswer('make_calls', {'calls': calls}, usage);
        },
      );
      await run.run();
      expect(desk.summary, 'Done.');
      expect(misrouted && sentBack, isTrue);
      // The whole job, one correction for the rest of it, the review of every
      // file, the second finish and the review of nothing new.
      expect(asked, [kToolcallFast, kToolcall, kToolcall, kToolcallFast]);
      expect(run.reviews, 2);
      expect(run.sentBack, 1);
      expect(run.messages.any((m) => '${m['content']}'.contains('pitch.pptx, part 0: the Meridian line does not run through it')), isTrue);
      final data = dataOf((await run.result({'model': 'Demo'})).page);
      expect(data['helperTokens']['total'], 440 * asked.length);
      expect(data['helperTokens']['tps'], 20);
      expect(data['mainTokens']['total'], 2100);
      // Nothing changed after the first review, so nothing is read twice.
      expect((data['calls'] as List).where((c) => c['review'] == true), hasLength(11));
      expect(data['review'], containsPair('broken', isEmpty));
      expect(data['review']['before'], data['review']['after']);
    });

    test('several steps go in one request, and only what is left is asked again', () async {
      final asked = <(String, String)>[];
      const reply = '### Step\nUse list_sources.\n### Step\nUse read_source to read late-changes.\n### Step\nUse read_source to read company.\n';
      final run = scripted([reply], (model, instruction, text, tools) async {
        asked.add((model, text));
        if (!text.contains('STEP 1')) return const ToolcallAnswer('made_up', {});
        expect(jsonEncode(tools), contains('make_calls'));
        return const ToolcallAnswer('make_calls', {'calls': [
          {'step': 1, 'tool': 'list_sources', 'file': ''},
          {'step': 2, 'tool': 'read_source', 'name': 'late-changes'},
        ]});
      });
      await run.run();
      expect([for (final a in asked) a.$1], [kToolcallFast, kToolcall]);
      expect(asked.last.$2, allOf(contains('read company'), isNot(contains('late-changes'))));
      expect([for (final c in run.recorder.calls) c['ok']], [true, true, false, false]);
    });

    test('a step written a little differently is still one', () {
      for (final head in ['# Step', '**Step 1**', '**Step 1:**', '### 1. Step', 'Step 1:', ' ### Step 1', '###### Step']) {
        expect([for (final s in parseScaleDownSteps('Sure.\n$head\nUse list_sources.\n')) s.sentences], ['Use list_sources.'], reason: head);
      }
      for (final head in ['### Step 1: Use list_sources.', '**Step 1:** Use list_sources.', 'Step 1: Use list_sources.', '### Step - Use list_sources.']) {
        expect(parseScaleDownSteps(head).single.sentences, 'Use list_sources.', reason: head);
      }
      final fenced = parseScaleDownSteps('```markdown\n### Step\nUse list_sources.\n```').single;
      expect((fenced.sentences, fenced.blocks.length, fenced.cut), ('Use list_sources.', 0, false));
      final inner = parseScaleDownSteps('```\n### Step\nWrite a.svg.\n```\n<svg/>\n```\n### Step\nUse finish.\n```\n');
      expect([for (final s in inner) (s.sentences, s.blocks.join())], [('Write a.svg.', '<svg/>'), ('Use finish.', '')]);
      expect(parseScaleDownSteps('My first step is reading the sources.\nStep by step, I will start.'), isEmpty);
      expect(parseScaleDownSteps('### Step\nUse finish.\nStep 2: nothing.'), hasLength(1));
    });

    test('a step made from a call carries all of it', () {
      for (final c in _wholeJob) {
        final tool = benchmarkTools.firstWhere((t) => t.name == c['name']);
        final args = c['args'] as Map<String, dynamic>;
        final step = parseScaleDownSteps(scaleDownStepFor(tool.name, args)).single;
        final small = {for (final e in args.entries) if (!tool.block.contains(e.key)) e.key: e.value};
        expect(mergeScaleDownBlock(tool, small, step), args, reason: tool.name);
        expect(scaleDownMismatch(tool, args, step.sentences, ['${args['file']}']), isNull, reason: tool.name);
      }
    });

    for (final native in [true, false]) {
      test('a model that calls the tools itself gets steps of it (${native ? 'real' : 'written'} calls)', () async {
        var turn = 0;
        final run = ToolBenchmarkRun(
          kind: kScaleDownTransit,
          prompt: 'Make it.',
          workspace: desk,
          stopped: () => false,
          wait: (_) async {},
          ask: (messages, tools, acc) async {
            if (turn++ == 0) {
              feed(acc, native
                  ? {'tool_calls': [{'index': 0, 'id': 'a', 'function': {'name': 'read_source', 'arguments': '{"name":"company"}'}}]}
                  : {'content': 'First this.\n<tool_call>\n{"name": "read_source", "arguments": {"name": "company"}}\n</tool_call>'});
            }
            end(acc);
          },
          toolcall: (model, instruction, text, tools) async {
            expect(text, contains('Use read_source with name: company.'));
            return const ToolcallAnswer('read_source', {'name': 'company'});
          },
        );
        await run.run();
        expect(desk.read, {'company'});
        expect([for (final c in run.recorder.calls) (c['by'], c['ok'])], [('Toolcall Fast', true)]);
        expect('${run.messages[2]['content']}', contains('### Step\nUse read_source'));
      });
    }

    test('a model that writes no steps is shown how, and starts clean when resumed', () async {
      final seen = <String>[];
      var replies = 0;
      ToolBenchmarkRun silent() => ToolBenchmarkRun(
            kind: kScaleDownTransit,
            prompt: 'Make it.',
            workspace: desk,
            stopped: () => false,
            wait: (_) async {},
            ask: (messages, tools, acc) async {
              seen.add('${messages.last['content']}');
              expect(messages.length, lessThan(6), reason: 'its empty replies do not pile up');
              feed(acc, {'content': 'I will start with the sources ${replies++}.'});
              end(acc);
            },
            toolcall: (model, instruction, text, tools) async => fail('nothing to call'),
          );
      final run = silent();
      await run.run();
      expect(seen, hasLength(ToolBenchmarkRun.maxIdle));
      expect(seen.skip(1), everyElement(contains('### Step\nUse list_sources')));
      expect(run.stalled, allOf(contains('had no step'), contains('sources 5')));
      expect(run.transcript, contains('sources 5'));

      final next = silent()..restore(jsonDecode(jsonEncode(run.save())) as Map<String, dynamic>);
      expect(next.messages.where((m) => m['role'] == 'assistant'), isEmpty);
      expect('${next.messages.last['content']}', allOf(startsWith('Make it.'), contains('### Step')));
    });

    test('a step that is wrong itself costs no second request', () async {
      await desk.run('create_file', {'file': 'film.mp4', 'title': 'F', 'theme': _theme});
      var asked = 0;
      final run = scripted(['### Step\nUse edit_film on film.mp4 to delete the scene at index 9.\n'], (model, instruction, text, tools) async {
        asked++;
        return const ToolcallAnswer('edit_film', {'file': 'film.mp4', 'action': 'delete', 'at': 9});
      });
      await run.run();
      expect(asked, 1);
      expect(run.failedCalls, 1);
    });

    test('values that tools share by name are of one type', () {
      final types = <String, Object?>{};
      for (final t in benchmarkTools) {
        for (final e in t.small.entries) {
          expect(types.putIfAbsent(e.key, () => e.value['type']), e.value['type'], reason: '${t.name}.${e.key}');
          expect(e.key, isNot(anyOf('step', 'tool')));
        }
      }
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
