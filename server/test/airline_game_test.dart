import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:luma_sync_server/ai_benchmark_store.dart';
import 'package:luma_sync_server/ai_model_catalog.dart';
import 'package:luma_sync_server/ai_usage_store.dart';
import 'package:luma_sync_server/airline_game.dart';
import 'package:luma_sync_server/api.dart';
import 'package:luma_sync_server/benchmark_prompts.dart';
import 'package:luma_sync_server/benchmark_repair.dart';
import 'package:luma_sync_server/chat_store.dart';
import 'package:luma_sync_server/family_store.dart';
import 'package:luma_sync_server/mail.dart';
import 'package:luma_sync_server/recipe_store.dart';
import 'package:luma_sync_server/subway_store.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

import 'benchmark_repair_test.dart' show RepairAccounts, RepairRenderer;

const _hold = '{"note":"Nothing changes."}';
const _submission = '<!doctype html><html><body>'
    '<script type="text/plain" id="airline-strategy" data-name="Still">'
    'function decide(state) { return { note: "Nothing changes." }; }'
    '</script></body></html>';

/// Stands in for OpenRouter and the renderer. The renderer's part is the real
/// engine in Node; [reply] is what a model answers to its messages.
class _Client implements HttpClient {
  _Client(this.reply);
  final FutureOr<Object> Function(String model, List<Object?> messages) reply;

  @override
  Future<HttpClientRequest> postUrl(Uri url) async => _Request((body) async {
        if (url.path == '/airline-game') {
          try {
            final result = await airlineEngine(body, rendererUrl: '');
            return _Response(200, jsonEncode({'result': result}));
          } on ArgumentError catch (e) {
            return _Response(200, jsonEncode({'error': '${e.message}'}));
          }
        }
        if (url.path == '/airline-pdf') return _Response(200, '%PDF-fake');
        final answer = await reply('${body['model']}', body['messages'] as List);
        if (answer is int) {
          return _Response(answer, '{"error":{"message":"No credits left"}}');
        }
        return _Response(
            200,
            'data: ${jsonEncode({
                  'choices': [
                    {
                      'delta': {'content': answer},
                      'finish_reason': 'stop',
                    }
                  ],
                  'usage': {'prompt_tokens': 100, 'completion_tokens': 10},
                })}\n\ndata: [DONE]\n\n');
      });

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _Request implements HttpClientRequest {
  _Request(this.answer);
  final Future<_Response> Function(Map<String, dynamic>) answer;
  Map<String, dynamic> _body = const {};
  @override
  final HttpHeaders headers = _Headers();
  @override
  void add(List<int> data) =>
      _body = jsonDecode(utf8.decode(data)) as Map<String, dynamic>;
  @override
  Future<HttpClientResponse> close() => answer(_body);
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
  StreamSubscription<List<int>> listen(void Function(List<int>)? onData,
          {Function? onError, void Function()? onDone, bool? cancelOnError}) =>
      Stream<List<int>>.value(utf8.encode(body)).listen(onData,
          onError: onError, onDone: onDone, cancelOnError: cancelOnError);
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  late Directory dir;
  late Api api;

  Future<Api> open() async => Api(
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
        await AiUsageStore.open(dir.path),
        await SubwayStore.open(dir.path),
        await RecipeStore.open(dir.path),
        await AiModelCatalogStore.open(dir.path),
        await AiBenchmarkStore.open(dir.path),
        previewRenders: RepairRenderer(
            dataDir: dir.path, rendererUrl: 'http://renderer.test'),
      );

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('luma_airline');
    api = await open();
  });
  tearDown(() => dir.delete(recursive: true));

  Future<Response> send(String method, String path, {Object? body}) async =>
      api.handler(Request(method, Uri.parse('http://localhost$path'),
          headers: {
            'x-admin-key': 'test-admin-key',
            'content-type': 'application/json',
            'origin': 'http://localhost',
            'host': 'localhost',
          },
          body: body == null ? null : jsonEncode(body)));

  Future<(int, Map<String, dynamic>)> ask(String method, String path,
      {Object? body}) async {
    final r = await send(method, path, body: body);
    return (
      r.statusCode,
      jsonDecode(await r.readAsString()) as Map<String, dynamic>
    );
  }

  Map<String, Object> setup({int players = 4, Object luck = 7}) => {
        'ruleset': 'standard',
        'luck': luck,
        'players': [
          for (var i = 0; i < players; i++)
            {'upstream': 'openrouter', 'model': 'demo/m$i', 'effort': ''},
        ],
      };

  Future<Map<String, dynamic>> ended() async {
    // The admin routes take 240 requests a minute, so stay under that however
    // long a slow machine needs.
    for (var i = 0; i < 400; i++) {
      final (_, state) = await ask('GET', '/admin/airline-matches');
      final m = (state['matches'] as List).first as Map<String, dynamic>;
      if (m['status'] != 'running') return m;
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
    fail('The match never ended.');
  }

  Future<void> withModels(
          FutureOr<Object> Function(String, List<Object?>) reply,
          Future<void> Function() body) =>
      HttpOverrides.runZoned(body, createHttpClient: (_) => _Client(reply));

  test('it is a benchmark kind with a brief', () {
    expect(AiBenchmarkStore.kinds, contains(kAirlineAlgorithmKind));
    expect(benchmarkPromptFor(kAirlineAlgorithmKind),
        contains('airline-strategy'));
  });

  test('a match that ran out of credits goes on, and ends in a report',
      () async {
    var broke = true;
    final perModel = <String, int>{};
    final corrections = <String>[];
    await withModels((model, messages) {
      final n = perModel[model] = (perModel[model] ?? 0) + 1;
      if (messages.length > 1) corrections.add(model);
      if (model == 'demo/m1' && n == 1) return 'I would rather not.';
      if (model == 'demo/m3' && n == 3 && broke) return 402;
      return _hold;
    }, () async {
      final (status, started) =
          await ask('POST', '/admin/airline-matches/run', body: setup());
      expect(status, 200, reason: '$started');
      final id = (started['match'] as Map)['id'];
      expect(
          (await ask('POST', '/admin/airline-matches/run', body: setup())).$1,
          409);

      final failed = await ended();
      expect(failed['status'], 'failed', reason: '$failed');
      expect(failed['note'], allOf(contains('m3'), contains('No credits left')));
      expect(failed['quarter'], 2);
      expect(corrections, ['demo/m1']);
      final before = {...perModel};

      // As after a restart: the answers of the open quarter were kept too.
      api = await open();
      broke = false;
      expect((await ask('POST', '/admin/airline-matches/$id/resume')).$1, 200);
      final done = await ended();
      expect(done['status'], 'done', reason: '$done');
      expect(done['standing'], hasLength(5));
      expect((done['values'] as List).first, hasLength(kAirlineQuarters));
      expect(perModel['demo/m0']! - before['demo/m0']!, kAirlineQuarters - 3);
      expect(done['outputTokens'], greaterThan(700));

      final report = await send('GET', '/admin/airline-matches/$id/report');
      expect(report.headers['content-security-policy'], contains('sandbox'));
      final html = await report.readAsString();
      expect(html, contains('m0'));
      expect(html, contains('<svg'));
      final pdf = await send('GET', '/admin/airline-matches/$id/report.pdf');
      expect(await pdf.readAsString(), startsWith('%PDF'));
      expect((await ask('GET', '/admin/airline-matches/$id/log.json')).$1, 200);
      expect((await send('GET', '/admin/airline-matches/$id/other')).statusCode,
          404);

      final (_, state) = await ask('GET', '/admin/airline-matches');
      expect(state['board'], hasLength(4));
      expect((await ask('POST', '/admin/airline-matches/$id/resume')).$1, 404);
      expect((await ask('POST', '/admin/airline-matches/$id/delete')).$1, 200);
      expect(Directory('${dir.path}/airline_matches').listSync(), isEmpty);
    });
  }, timeout: const Timeout(Duration(minutes: 4)));

  test('a stopped match keeps its quarters', () async {
    final asked = Completer<void>();
    final hold = Completer<void>();
    await withModels((model, _) async {
      if (!asked.isCompleted) asked.complete();
      await hold.future;
      return _hold;
    }, () async {
      final (_, started) =
          await ask('POST', '/admin/airline-matches/run', body: setup());
      final id = (started['match'] as Map)['id'];
      await asked.future;
      expect((await ask('POST', '/admin/airline-matches/$id/delete')).$1, 409);
      expect((await ask('POST', '/admin/airline-matches/$id/stop')).$1, 200);
      hold.complete();
      expect((await ended())['status'], 'stopped');
    });
  });

  test('refuses a match that can\'t be played', () async {
    for (final body in [
      setup(players: 3),
      setup(luck: 0),
      {...setup(), 'ruleset': 'none'},
      {
        ...setup(),
        'players': [
          for (var i = 0; i < 4; i++)
            {'upstream': 'mistral', 'model': 'demo/m$i', 'effort': ''},
        ],
      },
    ]) {
      expect((await ask('POST', '/admin/airline-matches/run', body: body)).$1,
          400);
    }
  });

  test('an algorithm becomes a report that still holds it', () async {
    final page =
        await prepareAirlineScene(utf8.encode(_submission), rendererUrl: '');
    final html = utf8.decode(page);
    expect(isAirlineReport(html), isTrue);
    expect(html, contains('function decide(state)'));
    expect(airlineValidationSummary(html), contains('Average value'));
    expect(await prepareAirlineScene(page, rendererUrl: ''), same(page));
    expect(
        () => prepareAirlineScene(utf8.encode('<html></html>'),
            rendererUrl: ''),
        throwsArgumentError);
    expect(
        () => prepareAirlineScene(
            utf8.encode(_submission.replaceFirst('decide', 'other')),
            rendererUrl: ''),
        throwsArgumentError);
  }, timeout: const Timeout(Duration(minutes: 2)));
}
