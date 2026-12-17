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
          bool preview = false}) async =>
      DocumentBuild(
        file: 'UEsDBA==',
        pages: [
          for (var i = 0; i < calls.length; i++)
            (name: 'Page ${i + 1}', jpeg: base64.encode(utf8.encode('$ext$i$preview'))),
        ],
        dpi: 84,
        report: {'parts': calls.length, 'outline': <Object>[], 'facts': <String, Object>{}, 'text': '', 'colors': <String, int>{}, 'warnings': <Object>[], 'allWarnings': 0},
      );
}

Map<String, Object> _call(String name, Map<String, Object> args) => {'name': name, 'args': args};

final _job = [
  _call('create_file', {'file': 'plan.docx', 'title': 'Plan', 'theme': _theme}),
  _call('edit_document', {'file': 'plan.docx', 'action': 'append', 'blocks': [{'type': 'heading', 'text': 'The idea'}]}),
  _call('create_file', {'file': 'model.xlsx', 'title': 'Model', 'theme': _theme}),
  _call('edit_sheet', {'file': 'model.xlsx', 'sheet': 'Finance', 'cells': <Object>[]}),
  _call('create_file', {'file': 'pitch.pptx', 'title': 'Pitch', 'theme': _theme}),
  _call('edit_slides', {'file': 'pitch.pptx', 'action': 'append', 'slides': [{'title': 'Cover'}]}),
  _call('write_file', {'file': 'map.svg', 'content': '<svg></svg>'}),
  _call('edit_film', {'file': 'film.mp4', 'action': 'append', 'scenes': [{'name': 'Dawn', 'seconds': 8, 'code': 'x'}]}),
  _call('finish', {'summary': 'Done.'}),
];

/// One script for all the clients the server opens.
HttpClient Function(SecurityContext?) _model(List<Object> turns, List<Map<String, dynamic>> requests) => (_) => _Client(turns, requests);

/// Answers the model's requests one after the other from [turns] (a status
/// instead of calls is a refusal), and draws any film.
class _Client implements HttpClient {
  _Client(this.turns, this.requests);
  final List<Object> turns;
  final List<Map<String, dynamic>> requests;

  @override
  Future<HttpClientRequest> postUrl(Uri url) async => _Request((body) {
        if (url.path == '/film') {
          final stills = body['stills'] as List?;
          return _Response(200, jsonEncode(stills == null ? {'mp4': 'AAAA', 'seconds': 8} : {'stills': [for (final _ in stills) ...['YQ==', 'Yg==', 'Yw==']]}));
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
                'usage': {'prompt_tokens': 100, 'completion_tokens': 10, 'total_tokens': 110},
              },
            ].map((e) => 'data: ${jsonEncode(e)}\n\n').join() +
                'data: [DONE]\n\n');
      });

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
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
  late Api api;
  late AiBenchmarkStore scenes;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('luma_tool_resume');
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
      previewRenders: RepairRenderer(dataDir: dir.path, rendererUrl: 'http://renderer.test'),
    );
  });
  tearDown(() => dir.delete(recursive: true));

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
      expect(done['validation'], contains('9 of 9 calls worked'));
      expect(after['unfinished'], isEmpty);
      expect(Directory('${dir.path}/benchmark_runs').listSync().where((f) => f.path.contains('.tool.')), isEmpty);
      expect((requests.last['messages'] as List).length, greaterThan(6), reason: 'the conversation went along');
      expect((await request('POST', '$_path/unfinished/$id/resume'))['httpStatus'], 404);
      await dismissAll();
    }, createHttpClient: _model([_job.sublist(0, 4), 402, _job.sublist(4)], requests));
  });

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
      await dismissAll();
    }, createHttpClient: _model([_job.sublist(0, 6), none, none, none, none, _job.sublist(6)], requests));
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
      expect(done['validation'], contains('9 of 9 calls worked'));
      expect(after['unfinished'], isEmpty);
      await dismissAll();
    }, createHttpClient: _model([_job.sublist(0, 6), none, none, none, none, _job.sublist(6)], requests));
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
    }, createHttpClient: _model([_job.sublist(0, 2), 402], []));
  });
}
