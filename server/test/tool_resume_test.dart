import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:luma_sync_server/ai_benchmark_store.dart';
import 'package:luma_sync_server/ai_model_catalog.dart';
import 'package:luma_sync_server/ai_usage_store.dart';
import 'package:luma_sync_server/api.dart';
import 'package:luma_sync_server/benchmark_repair.dart';
import 'package:luma_sync_server/chat_store.dart';
import 'package:luma_sync_server/document_benchmarks.dart';
import 'package:luma_sync_server/family_store.dart';
import 'package:luma_sync_server/mail.dart';
import 'package:luma_sync_server/recipe_store.dart';
import 'package:luma_sync_server/subway_store.dart';
import 'package:luma_sync_server/tool_benchmarks.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

import 'benchmark_repair_test.dart' show RepairAccounts, RepairRenderer;

const _path = '/admin/benchmarks/generate';
const _theme = {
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

class _Documents extends DocumentRunner {
  _Documents() : super('');
  @override
  Future<String?> refusal() async => null;
  @override
  Future<DocumentBuild> buildWithTools(
      {required String ext,
      required Map<String, dynamic> theme,
      required List<Map<String, dynamic>> calls,
      bool preview = false}) async {
    final shortDoc = ext == 'docx' &&
        calls.length == 1 &&
        '${calls.first}'.contains('Short');
    final pageCount = ext == 'docx' ? (shortDoc ? 4 : 10) : calls.length;
    return DocumentBuild(
      file: 'UEsDBA==',
      pages: [
        for (var i = 0; i < pageCount; i++)
          (name: 'Page ${i + 1}', jpeg: base64.encode(utf8.encode('$ext$i$preview'))),
      ],
      dpi: 84,
      report: {
        'parts': calls.length,
        'outline': <Object>[],
        'facts': switch (ext) {
          'docx' => {'charts': 2, 'drawings': 2},
          'xlsx' => {'sheets': 5, 'charts': 3, 'formulas': 25},
          'pptx' => {'slides': 12, 'notes': 12, 'charts': 3},
          _ => <String, Object>{},
        },
        'errors': <Object>[],
        'text': 'One ticket. Every horizon. EUR 3,420 million. Asking EUR 2,800 million.',
        'colors': <String, int>{'0B1D3A': 3},
        'warnings': <Object>[],
        'allWarnings': 0,
      },
    );
  }
}

Map<String, Object> _call(String name, Map<String, Object> args) => {'name': name, 'args': args};

final _readSources = [
  for (final name in toolBenchmarkSources.keys) _call('read_source', {'name': name}),
];

final _deliverables = [
  _call('create_file', {'file': 'plan.docx', 'title': 'Plan', 'theme': _theme}),
  _call('edit_document', {'file': 'plan.docx', 'action': 'append', 'blocks': [{'type': 'heading', 'text': 'The idea'}]}),
  _call('create_file', {'file': 'model.xlsx', 'title': 'Model', 'theme': _theme}),
  _call('edit_sheet', {'file': 'model.xlsx', 'sheet': 'Finance', 'cells': <Object>[]}),
  _call('create_file', {'file': 'pitch.pptx', 'title': 'Pitch', 'theme': _theme}),
  _call('edit_slides', {'file': 'pitch.pptx', 'action': 'append', 'slides': [{'title': 'Cover'}]}),
  for (var i = 1; i <= 4; i++) ...[
    _call('create_file', {'file': 'map$i.png', 'title': 'Map $i', 'theme': _theme}),
    _call('draw_image', {'file': 'map$i.png', 'code': 'ctx.fillRect(0,0,10,10);'}),
  ],
  for (var i = 1; i <= 2; i++) ...[
    _call('create_file', {'file': 'ship$i.glb', 'title': 'Ship $i', 'theme': _theme}),
    _call('build_model', {'file': 'ship$i.glb', 'script': 'import bpy'}),
  ],
  _call('create_file', {'file': 'map.svg', 'title': 'Map', 'theme': _theme}),
  _call('write_file', {'file': 'map.svg', 'content': '<svg>One ticket. Every horizon.</svg>'}),
  _call('create_file', {'file': 'film.mp4', 'title': 'Film', 'theme': _theme}),
  _call('edit_film', {'file': 'film.mp4', 'action': 'append', 'scenes': [{'name': 'Dawn', 'seconds': 15, 'code': 'One ticket. Every horizon.'}]}),
  _call('finish', {'summary': 'Done.'}),
];

final _job = [..._readSources, ..._deliverables];

/// One script for all the clients the server opens.
HttpClient Function(SecurityContext?) _model(List<Object> turns, List<Map<String, dynamic>> requests) => (_) => _Client(turns, requests);

/// Answers the model's requests one after the other from [turns] (a status
/// instead of calls is a refusal), and draws any film or PNG image.
class _Client implements HttpClient {
  _Client(this.turns, this.requests);
  final List<Object> turns;
  final List<Map<String, dynamic>> requests;

  @override
  Future<HttpClientRequest> postUrl(Uri url) async => _Request((body) {
        if (url.path == '/film') {
          final stills = body['stills'] as List?;
          return _Response(
              200,
              jsonEncode(stills == null
                  ? {'mp4': 'AAAA', 'seconds': 30, 'stillSeconds': 0}
                  : {'stills': [for (final _ in stills) ...['YQ==', 'Yg==', 'Yw==']]}));
        }
        if (url.path == '/image') {
          return _Response(200, jsonEncode({'png': 'iVBORw0KGgo=', 'jpeg': 'YQ==', 'width': 1920, 'height': 1080}));
        }
        requests.add(body);
        final turn = turns.isEmpty ? <Map<String, Object>>[] : turns.removeAt(0);
        if (turn is int) return _Response(turn, '{"error":{"message":"No credits left"}}');
        return _Response(
            200,
            [
              {
                'choices': [
                  {
                    'delta': {
                      'content': '',
                      'tool_calls': [
                        for (final (i, c) in (turn as List<Map<String, Object>>).indexed)
                          {'index': i, 'id': 'r${requests.length}c$i', 'function': {'name': c['name'], 'arguments': jsonEncode(c['args'])}},
                      ],
                    },
                    'finish_reason': 'stop',
                  }
                ],
                'usage': {'prompt_tokens': 100, 'completion_tokens': 10, 'total_tokens': 110, 'prompt_tokens_details': {'cached_tokens': 30}},
              },
            ].map((e) => 'data: ${jsonEncode(e)}\n\n').join() +
                'data: [DONE]\n\n');
      });

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

/// A model that writes one step a turn, two times, before its credits run out,
/// with ScaleDown's own API answering [broken] and OpenRouter's working.
class _ScaleDownClient extends _Client {
  _ScaleDownClient(this.asked, this.broken) : super([], []);
  final List<(String, String)> asked;
  final _Response Function() broken;
  var _turns = 0;

  @override
  Future<HttpClientRequest> postUrl(Uri url) async => _Request((body) {
        final model = '${body['model']}';
        if (model.contains('toolcall')) {
          asked.add((url.host, model));
          if (url.host == 'api.scaledown.ai') return broken();
          return _Response(200, jsonEncode({
            'choices': [
              {
                'message': {
                  'tool_calls': [
                    {'function': {'name': 'read_source', 'arguments': jsonEncode({'name': toolBenchmarkSources.keys.elementAt(_turns - 1)})}},
                  ],
                },
              },
            ],
          }));
        }
        if (_turns == 2) return _Response(402, '{"error":{"message":"No credits left"}}');
        final source = toolBenchmarkSources.keys.elementAt(_turns++);
        return _Response(200, 'data: ${jsonEncode({
          'choices': [
            {'delta': {'content': '### Step\nUse read_source to read the source $source.\n'}, 'finish_reason': 'stop'},
          ],
        })}\n\ndata: [DONE]\n\n');
      });
}

class _Request implements HttpClientRequest {
  _Request(this.answer);
  final _Response Function(Map<String, dynamic>) answer;
  Map<String, dynamic> _body = const {};
  @override
  final HttpHeaders headers = _Headers();
  @override
  void add(List<int> data) => _body = jsonDecode(utf8.decode(data)) as Map<String, dynamic>;
  @override
  Future<HttpClientResponse> close() async => answer(_body);
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _Headers implements HttpHeaders {
  @override
  String? value(String name) => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _Response extends Stream<List<int>> implements HttpClientResponse {
  _Response(this.statusCode, this.body);
  @override
  final int statusCode;
  final String body;
  @override
  final HttpHeaders headers = _Headers();
  @override
  StreamSubscription<List<int>> listen(void Function(List<int>)? onData, {Function? onError, void Function()? onDone, bool? cancelOnError}) =>
      Stream<List<int>>.value(utf8.encode(body)).listen(onData, onError: onError, onDone: onDone, cancelOnError: cancelOnError);
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  late Directory dir;
  late Directory blenderDir;
  late Timer blenderWorker;
  late Api api;
  late AiBenchmarkStore scenes;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('luma_tool_resume');
    blenderDir = await Directory('${dir.path}/blender_jobs').create(recursive: true);
    await File('${blenderDir.path}/status.json')
        .writeAsString(jsonEncode({'updatedAtMs': DateTime.now().millisecondsSinceEpoch}));
    blenderWorker = Timer.periodic(const Duration(milliseconds: 50), (_) {
      if (!blenderDir.existsSync()) return;
      for (final f in blenderDir.listSync().whereType<File>()) {
        if (!f.path.endsWith('.job.py')) continue;
        final glb = File(f.path.replaceFirst('.job.py', '.glb'));
        if (!glb.existsSync()) glb.writeAsBytesSync(const [0x67, 0x6C, 0x54, 0x46]);
      }
    });
    final usage = await AiUsageStore.open(dir.path);
    scenes = await AiBenchmarkStore.open(dir.path, documents: _Documents());
    api = Api(
      RepairAccounts()..userIdByEmail[benchmarkRepairOwner] = 'owner',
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
        mistralApiKey: null,
        googleApiKey: null,
        openRouterApiKey: 'fake-test-key',
        scaleDownApiKey: 'fake-scaledown-key',
        itadApiKey: null,
        groceriesUrl: '',
        groceriesAdminKey: null,
        artificialAnalysisKey: null,
        repoPath: null,
        wikiDir: null,
        publicUrl: 'http://localhost',
        oauthProviders: const {},
        blenderJobsDir: blenderDir.path,
      ),
      Mailer(MailConfig.fromEnvironment(const {})),
      await FamilyStore.open(dir.path),
      await ChatStore.open(dir.path),
      usage,
      await SubwayStore.open(dir.path),
      await RecipeStore.open(dir.path),
      await AiModelCatalogStore.open(dir.path),
      scenes,
      previewRenders: RepairRenderer(dataDir: dir.path, rendererUrl: 'http://renderer.test'),
    );
  });
  tearDown(() async {
    blenderWorker.cancel();
    await dir.delete(recursive: true);
  });

  Future<Map<String, dynamic>> request(String method, String path, {Object? body}) async {
    final response = await api.handler(Request(method, Uri.parse('http://localhost$path'),
        headers: {'x-admin-key': 'test-admin-key', 'content-type': 'application/json', 'origin': 'http://localhost', 'host': 'localhost'}, body: body == null ? null : jsonEncode(body)));
    return {...jsonDecode(await response.readAsString()) as Map<String, dynamic>, 'httpStatus': response.statusCode};
  }

  Future<(Map<String, dynamic>, Map<String, dynamic>)> finished(String id) async {
    for (var i = 0; i < 400; i++) {
      final state = await request('GET', _path);
      final job = (state['jobs'] as List).cast<Map<String, dynamic>>().firstWhere((j) => j['id'] == id);
      if (job['status'] != 'running' && job['hasResult'] == true) return (job, state);
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    fail('The run never ended.');
  }

  Future<String> start(String name) async {
    final run = await request('POST', _path, body: {'upstream': 'openrouter', 'model': 'demo/model', 'kind': kTransitLaunch, 'name': name, 'vendor': ''});
    expect(run['httpStatus'], 200, reason: '$run');
    return run['id'] as String;
  }

  Future<void> dismissAll() async {
    final state = await request('GET', _path);
    for (final j in state['jobs'] as List) {
      await request('POST', '$_path/${(j as Map)['id']}/dismiss');
    }
  }

  final split = _readSources.length + 4;

  test('a run the provider refused halfway goes on where it stopped', () async {
    final requests = <Map<String, dynamic>>[];
    await HttpOverrides.runZoned(() async {
      final id = await start('Broke');
      final (job, _) = await finished(id);
      expect(job['status'], 'failed', reason: '$job');
      expect(job['resumable'], isTrue);
      await request('POST', '$_path/$id/dismiss');

      final state = await request('GET', _path);
      final kept = (state['unfinished'] as List).single as Map;
      expect(kept['id'], id);
      expect(kept['files'], ['plan.docx', 'model.xlsx']);
      expect(kept['why'], contains('No credits left'));

      final resumed = await request('POST', '$_path/unfinished/$id/resume');
      expect(resumed['httpStatus'], 200, reason: '$resumed');
      expect(resumed['sceneId'], job['sceneId']);
      final (done, after) = await finished(resumed['id'] as String);
      expect((done['status'], done['resultStatus']), ('done', 'PASS'), reason: '$done');
      expect(done['validation'], contains('${_job.length} of ${_job.length} calls worked'));
      expect(after['unfinished'], isEmpty);
      expect(Directory('${dir.path}/benchmark_runs').listSync().where((f) => f.path.contains('.tool.')), isEmpty);
      expect((requests.last['messages'] as List).length, greaterThan(6), reason: 'the conversation went along');
      expect((await request('POST', '$_path/unfinished/$id/resume'))['httpStatus'], 404);
      await dismissAll();
    }, createHttpClient: _model([_job.sublist(0, split), 402, _job.sublist(split)], requests));
  });

  for (final (what, broken) in <(String, _Response Function())>[
    ('a 502', () => _Response(502, '{"error":{"message":"Tool call failed"}}')),
    ('a refused key', () => _Response(401, '{"error":{"message":"Bad key"}}')),
    ('no tool call', () => _Response(200, '{"choices":[{"message":{"content":"Hm."}}]}')),
    ('a dropped connection', () => throw const SocketException('gone')),
  ]) {
    test('ScaleDown failing with $what goes on through OpenRouter', () async {
      final asked = <(String, String)>[];
      final client = _ScaleDownClient(asked, broken);
      await HttpOverrides.runZoned(() async {
        final run = await request('POST', _path, body: {'upstream': 'openrouter', 'model': 'demo/model', 'kind': kScaleDownTransit, 'name': 'Steps', 'vendor': ''});
        expect(run['httpStatus'], 200, reason: '$run');
        for (var i = 0; i < 400 && asked.length < 3; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        await finished(run['id'] as String);
      }, createHttpClient: (_) => client);
      expect(asked, [
        ('api.scaledown.ai', 'toolcall-fast'),
        ('openrouter.ai', kToolcallFast),
        ('openrouter.ai', kToolcallFast),
      ]);
    });
  }

  test('an entry saved without all its files says so, and its resumed run replaces it', () async {
    final requests = <Map<String, dynamic>>[];
    final none = <Map<String, Object>>[];
    await HttpOverrides.runZoned(() async {
      final id = await start('Early');
      final (job, _) = await finished(id);
      expect((job['status'], job['resultStatus']), ('done', 'INCOMPLETE'), reason: '$job');
      expect(job['resultReason'], contains('Still missing'));
      expect(toolReplayUnfinished((await scenes.storedScene('${job['sceneId']}'))!.bytes), isTrue);

      final resumed = await request('POST', '$_path/unfinished/$id/resume');
      final (done, after) = await finished(resumed['id'] as String);
      expect(done['resultStatus'], 'PASS', reason: '$done');
      expect(after['unfinished'], isEmpty);
      expect(toolReplayUnfinished((await scenes.storedScene('${job['sceneId']}'))!.bytes), isFalse);
      final used = {'input': 70 * requests.length, 'output': 10 * requests.length, 'cached': 30 * requests.length};
      expect((await scenes.tokenUses())['${job['sceneId']}']!.toJson(), used, reason: 'both halves count');
      final catalog = await request('GET', '/admin/benchmarks/edit/catalog');
      expect((catalog['entries'] as List).cast<Map>().firstWhere((e) => e['id'] == job['sceneId'])['tokenUse'], used);
      File('${dir.path}/ai_benchmarks/token_use.json').deleteSync();
      await api.findBenchmarkTokenUse();
      expect((await scenes.tokenUses())['${job['sceneId']}']!.toJson(), used, reason: 'read back from the replay');
      await dismissAll();
    }, createHttpClient: _model([_job.sublist(0, split + 2), for (var i = 0; i < ToolBenchmarkRun.maxIdle; i++) none, _job.sublist(split + 2)], requests));
  });

  test('a finished run that missed a requirement stays resumable, and passes once fixed', () async {
    final requests = <Map<String, dynamic>>[];
    final shortJob = [
      ..._readSources,
      _call('create_file', {'file': 'plan.docx', 'title': 'Plan', 'theme': _theme}),
      _call('edit_document', {'file': 'plan.docx', 'action': 'append', 'blocks': [{'type': 'heading', 'text': 'Short'}]}),
      ..._deliverables.skip(2),
    ];
    // It hears what is left three times before it may stop anyway.
    final insists = [for (var i = 0; i < 3; i++) [_deliverables.last]];
    final fix = [
      _call('edit_document', {'file': 'plan.docx', 'action': 'append', 'blocks': [{'type': 'heading', 'text': 'Full plan'}]}),
      _call('finish', {'summary': 'Fixed and complete.'}),
    ];
    await HttpOverrides.runZoned(() async {
      final id = await start('MissedCheck');
      final (job, state) = await finished(id);
      expect((job['status'], job['resultStatus']), ('done', 'INCOMPLETE'), reason: '$job');
      expect(job['resumable'], isTrue);
      expect(job['resultReason'], contains('checks passed'));
      expect(job['resultReason'], contains('Word plan of 8 to 16 pages'));
      expect((state['unfinished'] as List).map((u) => (u as Map)['id']), contains(id));
      expect(toolReplayUnfinished((await scenes.storedScene('${job['sceneId']}'))!.bytes), isTrue);

      final resumed = await request('POST', '$_path/unfinished/$id/resume');
      expect(resumed['httpStatus'], 200, reason: '$resumed');
      final (done, after) = await finished(resumed['id'] as String);
      expect((done['status'], done['resultStatus']), ('done', 'PASS'), reason: '$done');
      expect(after['unfinished'], isEmpty);
      expect(toolReplayUnfinished((await scenes.storedScene('${job['sceneId']}'))!.bytes), isFalse);
      final resumeMsg = (requests.last['messages'] as List)
          .cast<Map<String, dynamic>>()
          .lastWhere((m) => m['role'] == 'user')['content'] as String;
      expect(resumeMsg, contains('not every requirement from the brief has been met'));
      expect(resumeMsg, isNot(contains('Word plan of 8 to 16 pages')));
      await dismissAll();
    }, createHttpClient: _model([shortJob, ...insists, fix], requests));
  });

  test('an older finished run that missed a requirement is rebuilt and resumed from its replay', () async {
    final requests = <Map<String, dynamic>>[];
    final shortJob = [
      ..._readSources,
      _call('create_file', {'file': 'plan.docx', 'title': 'Plan', 'theme': _theme}),
      _call('edit_document', {'file': 'plan.docx', 'action': 'append', 'blocks': [{'type': 'heading', 'text': 'Short'}]}),
      ..._deliverables.skip(2),
    ];
    // It hears what is left three times before it may stop anyway.
    final insists = [for (var i = 0; i < 3; i++) [_deliverables.last]];
    final fix = [
      _call('edit_document', {'file': 'plan.docx', 'action': 'append', 'blocks': [{'type': 'heading', 'text': 'Full plan'}]}),
      _call('finish', {'summary': 'Fixed and complete.'}),
    ];
    await HttpOverrides.runZoned(() async {
      final id = await start('OldMissed');
      await finished(id);
      for (final f in Directory('${dir.path}/benchmark_runs').listSync()) {
        if (f.path.contains('.tool.')) f.deleteSync();
      }
      final state = await request('GET', _path);
      final kept = (state['unfinished'] as List).single as Map;
      expect(kept['id'], id);
      expect(kept['why'], contains('checks passed'));
      final resumed = await request('POST', '$_path/unfinished/$id/resume');
      expect(resumed['httpStatus'], 200, reason: '$resumed');
      final (done, after) = await finished(resumed['id'] as String);
      expect(done['resultStatus'], 'PASS', reason: '$done');
      expect(after['unfinished'], isEmpty);
      await dismissAll();
    }, createHttpClient: _model([shortJob, ...insists, fix], requests));
  });

  test('an early ending from before checkpoints is found and finished', () async {
    final requests = <Map<String, dynamic>>[];
    final none = <Map<String, Object>>[];
    await HttpOverrides.runZoned(() async {
      final id = await start('Old');
      await finished(id);
      for (final f in Directory('${dir.path}/benchmark_runs').listSync()) {
        if (f.path.contains('.tool.')) f.deleteSync();
      }
      final state = await request('GET', _path);
      expect(((state['unfinished'] as List).single as Map)['id'], id);
      final resumed = await request('POST', '$_path/unfinished/$id/resume');
      expect(resumed['httpStatus'], 200, reason: '$resumed');
      final (done, after) = await finished(resumed['id'] as String);
      expect(done['resultStatus'], 'PASS', reason: '$done');
      expect(done['validation'], contains('${_job.length} of ${_job.length} calls worked'));
      expect(after['unfinished'], isEmpty);
      await dismissAll();
    }, createHttpClient: _model([_job.sublist(0, split + 2), for (var i = 0; i < ToolBenchmarkRun.maxIdle; i++) none, _job.sublist(split + 2)], requests));
  });

  test('discarding forgets a run, and needs the admin', () async {
    await HttpOverrides.runZoned(() async {
      final id = await start('Gone');
      await finished(id);
      final response = await api.handler(Request('POST', Uri.parse('http://localhost$_path/unfinished/$id/discard')));
      expect(response.statusCode, isNot(200));
      expect((await request('POST', '$_path/unfinished/$id/discard'))['httpStatus'], 200);
      final state = await request('GET', _path);
      expect(state['unfinished'], isEmpty);
      expect((state['jobs'] as List).where((j) => (j as Map)['id'] == id), isEmpty);
    }, createHttpClient: _model([_job.sublist(0, split), 402], []));
  });
}
