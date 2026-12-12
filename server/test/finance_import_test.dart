import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:luma_sync_server/ai_benchmark_store.dart';
import 'package:luma_sync_server/ai_model_catalog.dart';
import 'package:luma_sync_server/ai_usage_store.dart';
import 'package:luma_sync_server/api.dart';
import 'package:luma_sync_server/chat_store.dart';
import 'package:luma_sync_server/family_store.dart';
import 'package:luma_sync_server/finance_import.dart';
import 'package:luma_sync_server/mail.dart';
import 'package:luma_sync_server/recipe_store.dart';
import 'package:luma_sync_server/store.dart';
import 'package:luma_sync_server/subway_store.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

void main() {
  const token = 'finance-import-test-token';
  const adminPath = '/admin/ai-finance-import';
  const importPath = '/api/v1/finance/import-model';
  const safe = 'test/strict';
  const retaining = 'test/retaining';
  const unknown = 'test/unknown';
  Map<String, Object> endpoint(String id, String tag, bool? retention) => {
        'model_id': id,
        'model_name': 'Model $id',
        'tag': tag,
        'supported_parameters': ['structured_outputs'],
        if (retention != null) 'safety_retention': retention,
      };

  test('only strict routes are selectable and usable for bank import',
      () async {
    final (dir, request) = await _openApi(token);
    var listed = [
      endpoint(safe, 'provider', false),
      endpoint(safe, 'provider/strict', false),
      endpoint(safe, 'provider/safety', true),
      endpoint(retaining, 'provider', true),
      endpoint(unknown, 'provider', null),
    ];
    var completions = 0;
    final upstream = _Upstream((method, url, body) {
      expect(url.host, 'openrouter.ai');
      if (method == 'GET') {
        expect(url.path, '/api/v1/endpoints/zdr');
        return {'data': listed};
      }

      completions++;
      expect(url.path, '/api/v1/chat/completions');
      expect(body['model'], safe);
      expect(body['provider'], {
        'only': ['provider/strict'],
        'zdr': true,
        'data_collection': 'deny',
        'require_parameters': true,
        'allow_fallbacks': false,
        'sort': 'throughput',
      });
      expect(body.containsKey('reasoning'), isFalse);
      final messages = body['messages'] as List;
      final input = jsonDecode(messages.last['content'] as String) as Map;
      expect(input['pots'], ['Travel']);
      if (completions > 1) {
        expect((input['rows'] as List).map((row) => row['row']), [0, 1]);
        return _answer([]);
      }
      expect((input['rows'] as List).first, {
        'row': 0,
        'note': 'Travel refund [account number]',
        'direction': 'income',
      });
      expect(jsonEncode(input), isNot(contains('12345')));
      final decisions = [
        {'row': 0, 'pot': 0, 'confidence': 75},
        {'row': 1, 'pot': 0, 'confidence': 74},
        {'row': 2, 'pot': 9, 'confidence': 100},
        {'row': 3, 'pot': 0, 'confidence': 90},
        {'row': 3, 'pot': 0, 'confidence': 100},
      ];
      return _answer(decisions);
    });

    await HttpOverrides.runZoned(() async {
      expect((await request('GET', importPath, signedIn: false)).$1, 401);
      expect((await request('GET', importPath)).$2, {'enabled': false});
      expect((await request('GET', '$adminPath/models')).$1, 302);
      final catalog = await request('GET', '$adminPath/models', admin: true);
      expect(catalog.$2['models'], [
        {'id': safe, 'name': 'Model $safe'}
      ]);
      for (final id in [retaining, unknown, 'openrouter/auto']) {
        final selection =
            await request('PUT', adminPath, admin: true, body: {'model': id});
        expect(selection.$1, 400);
        expect(selection.$2['error'], 'model_not_eligible');
      }
      final selected =
          await request('PUT', adminPath, admin: true, body: {'model': safe});
      expect(selected.$2, {'model': safe});
      expect(FinanceImportService(dir.path).configuredModel, safe);
      expect((await request('GET', importPath)).$2, {'enabled': true});
      final batch = {
        'pots': ['Travel'],
        'rows': [
          {
            'note': 'Travel refund NL91 ABNA 0417 1643 00',
            'income': true,
            'amount': 12345,
          },
          for (var i = 0; i < 3; i++) {'note': 'Undefined', 'income': false},
        ],
      };
      final answer = await request('POST', importPath, body: batch);
      expect(answer.$1, 200, reason: '${answer.$2}');
      expect(answer.$2['decisions'], [
        {'row': 0, 'pot': 0, 'confidence': 75}
      ]);
      expect(answer.$2['complete'], isFalse);

      listed = [endpoint(safe, 'provider/strict', true)];
      expect(
          (await request('PUT', adminPath, admin: true, body: {'model': safe}))
              .$1,
          400);
      expect((await request('POST', importPath, body: batch)).$1, 503);
      expect(completions, 2);
      expect(
          (await request('PUT', adminPath, admin: true, body: {'model': null}))
              .$2,
          {'model': null});
    }, createHttpClient: (_) => upstream);
  });

  test('a reasoning model is asked to think as little as it accepts',
      () async {
    final (_, request) = await _openApi(token);
    final efforts = <Object?>[];
    final upstream = _Upstream((method, url, body) {
      if (method == 'GET') {
        return {
          'data': [
            {
              'model_id': 'test/thinker',
              'model_name': 'Thinker',
              'tag': 'provider',
              'supported_parameters': ['structured_outputs', 'reasoning'],
              'safety_retention': false,
            },
          ],
        };
      }
      final reasoning = body['reasoning'] as Map?;
      efforts.add(reasoning?['effort']);
      if (reasoning?['effort'] == 'none') {
        return (400, <String, Object>{'error': 'reasoning is mandatory'});
      }
      return {
        'choices': [
          {
            'finish_reason': 'stop',
            'message': {
              'content': jsonEncode({
                'decisions': [
                  {'row': 0, 'pot': 0, 'confidence': 90}
                ]
              })
            },
          }
        ],
      };
    });

    await HttpOverrides.runZoned(() async {
      final selected = await request('PUT', adminPath,
          admin: true, body: {'model': 'test/thinker'});
      expect(selected.$1, 200, reason: '${selected.$2}');
      final batch = {
        'pots': ['Groceries'],
        'rows': [
          {'note': 'Supermarket', 'income': false}
        ],
      };
      for (var i = 0; i < 2; i++) {
        final answer = await request('POST', importPath, body: batch);
        expect(answer.$1, 200, reason: '${answer.$2}');
        expect(answer.$2['decisions'], [
          {'row': 0, 'pot': 0, 'confidence': 90}
        ]);
      }
      expect(efforts, ['none', 'minimal', 'minimal']);
    }, createHttpClient: (_) => upstream);
  });

  test('a transaction no pot is meant for is an answer, not a review',
      () async {
    final (answer, calls) = await _classify(token, 3, (call, rows) => _answer([
          {'row': 0, 'pot': null, 'confidence': 95},
          {'row': 1, 'pot': null, 'confidence': 60},
          {'row': 2, 'pot': 0, 'confidence': 0.9},
        ]));
    expect(answer.$2, {
      'decisions': [
        {'row': 0, 'pot': null, 'confidence': 95},
        {'row': 2, 'pot': 0, 'confidence': 90},
      ],
      'complete': true,
    });
    expect(calls, 1);
  });

  test('rows the model left out are asked once more', () async {
    final (answer, calls) = await _classify(token, 17, (call, rows) {
      if (call == 1) {
        return _answer([
          {'row': 4, 'pot': 0, 'confidence': 90}
        ]);
      }
      expect(rows.map((row) => row['row']), [for (var i = 0; i < 16; i++) i]);
      expect(rows[4]['note'], 'Payee 5');
      return _answer([
        for (var i = 0; i < rows.length; i++)
          {'row': i, 'pot': null, 'confidence': 90},
      ]);
    });
    expect(calls, 2);
    final decisions = (answer.$2['decisions'] as List).cast<Map>();
    expect({for (final d in decisions) d['row']},
        {for (var i = 0; i < 17; i++) i});
    expect(decisions.singleWhere((d) => d['pot'] == 0)['row'], 4);
    expect(answer.$2['complete'], isTrue);
  });

  test('a throttled or cut-off answer is asked once more', () async {
    for (final first in [
      (429, <String, Object>{}),
      (502, <String, Object>{}),
      _answer([], finish: 'length'),
    ]) {
      final (answer, calls) = await _classify(
          token,
          1,
          (call, rows) => call == 1
              ? first
              : _answer([
                  {'row': 0, 'pot': 0, 'confidence': 90}
                ]));
      expect(calls, 2);
      expect(answer.$2['decisions'], hasLength(1));
    }
    final (failed, calls) = await _classify(
        token, 1, (call, rows) => (429, <String, Object>{}));
    expect(failed.$1, 503);
    expect(calls, 2);
  });
}

Map<String, Object> _answer(List<Map<String, Object?>> decisions,
        {String finish = 'stop'}) =>
    {
      'choices': [
        {
          'finish_reason': finish,
          'message': {
            'content': jsonEncode({'decisions': decisions})
          },
        }
      ],
      'usage': {'prompt_tokens': 100, 'completion_tokens': 30},
    };

/// Sends one batch of [count] rows with a single pot and answers each model
/// call with [respond]. Returns the response and how many calls it took.
Future<((int, Map), int)> _classify(String token, int count,
    Object Function(int call, List rows) respond) async {
  final (_, request) = await _openApi(token);
  var calls = 0;
  final upstream = _Upstream((method, url, body) {
    if (method == 'GET') {
      return {
        'data': [
          {
            'model_id': 'test/strict',
            'model_name': 'Strict',
            'tag': 'provider',
            'supported_parameters': ['structured_outputs'],
            'safety_retention': false,
          },
        ],
      };
    }
    final messages = body['messages'] as List;
    final input = jsonDecode(messages.last['content'] as String) as Map;
    return respond(++calls, input['rows'] as List);
  });
  return HttpOverrides.runZoned(() async {
    await request('PUT', '/admin/ai-finance-import',
        admin: true, body: {'model': 'test/strict'});
    final answer =
        await request('POST', '/api/v1/finance/import-model', body: {
      'pots': ['Travel'],
      'rows': [
        for (var i = 0; i < count; i++) {'note': 'Payee $i', 'income': false},
      ],
    });
    return (answer, calls);
  }, createHttpClient: (_) => upstream);
}

typedef _Request = Future<(int, Map)> Function(String method, String path,
    {bool admin, bool signedIn, Object? body});

Future<(Directory, _Request)> _openApi(String token) async {
  final dir = await Directory.systemTemp.createTemp('finance-import');
  addTearDown(() => dir.delete(recursive: true));
  final store = await Store.open(dir.path);
  final user = StoredUser(
    id: 'importer',
    email: 'importer@example.com',
    authHash: base64Encode(List.filled(32, 1)),
    authSalt: base64Encode(List.filled(16, 2)),
    kdfSalt: base64Encode(List.filled(16, 3)),
    kdfIterations: 200000,
    quotaBytes: 1024,
    createdAtMs: DateTime.now().millisecondsSinceEpoch,
    planId: 'orbit',
  );
  store.usersById[user.id] = user;
  store.userIdByEmail[user.email] = user.id;
  await store.saveUsers();
  final hash = sha256.convert(utf8.encode(token)).toString();
  store.sessionsByTokenHash[hash] = StoredSession(
    tokenHash: hash,
    userId: user.id,
    createdAtMs: DateTime.now().millisecondsSinceEpoch,
    expiresAtMs:
        DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch,
  );
  await store.saveSessions();
  final api = Api(
    store,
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
      openRouterApiKey: 'fake-openrouter-key',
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
  );

  Future<(int, Map)> request(String method, String path,
      {bool admin = false, bool signedIn = true, Object? body}) async {
    final response =
        await api.handler(Request(method, Uri.parse('http://localhost$path'),
            headers: {
              'origin': 'http://localhost',
              'host': 'localhost',
              'content-type': 'application/json',
              if (admin) 'x-admin-key': 'test-admin-key',
              if (signedIn) 'authorization': 'Bearer $token',
            },
            body: body == null ? null : jsonEncode(body)));
    final text = await response.readAsString();
    return (response.statusCode, text.isEmpty ? {} : jsonDecode(text) as Map);
  }

  return (dir, request);
}

class _Upstream implements HttpClient {
  _Upstream(this.respond);

  /// A map is a 200 answer; `(status, map)` answers with that status.
  final Object Function(String, Uri, Map) respond;

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async =>
      _UpstreamRequest((body) => respond(method, url, body));

  @override
  void close({bool force = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _UpstreamRequest implements HttpClientRequest {
  _UpstreamRequest(this.respond);

  final Object Function(Map) respond;
  final bytes = <int>[];

  @override
  final HttpHeaders headers = _Headers();
  @override
  bool followRedirects = true;
  @override
  void add(List<int> data) => bytes.addAll(data);
  @override
  Future<HttpClientResponse> close() async {
    final answer =
        respond(bytes.isEmpty ? {} : jsonDecode(utf8.decode(bytes)) as Map);
    return answer is (int, Map<String, Object>)
        ? _UpstreamResponse(answer.$2, answer.$1)
        : _UpstreamResponse(answer as Map<String, Object>);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Headers implements HttpHeaders {
  @override
  ContentType? contentType;
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _UpstreamResponse extends Stream<List<int>>
    implements HttpClientResponse {
  _UpstreamResponse(this.data, [this.statusCode = 200]);

  final Map<String, Object> data;
  @override
  final int statusCode;
  @override
  StreamSubscription<List<int>> listen(void Function(List<int>)? onData,
          {Function? onError, void Function()? onDone, bool? cancelOnError}) =>
      Stream.value(utf8.encode(jsonEncode(data))).listen(onData,
          onError: onError, onDone: onDone, cancelOnError: cancelOnError);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
