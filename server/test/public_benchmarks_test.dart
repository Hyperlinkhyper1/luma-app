import 'dart:convert';
import 'dart:io';

import 'package:luma_sync_server/ai_benchmark_store.dart';
import 'package:luma_sync_server/ai_model_catalog.dart';
import 'package:luma_sync_server/ai_usage_store.dart';
import 'package:luma_sync_server/api.dart';
import 'package:luma_sync_server/chat_store.dart';
import 'package:luma_sync_server/family_store.dart';
import 'package:luma_sync_server/mail.dart';
import 'package:luma_sync_server/recipe_store.dart';
import 'package:luma_sync_server/store.dart';
import 'package:luma_sync_server/subway_store.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

/// The website's Benchmarks page: public read-only scenes and leaderboard,
/// and anonymous votes that land on the app's shared board.
void main() {
  late Directory dir;
  late Handler handler;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('public_benchmarks');
    final scenes = Directory('${dir.path}/ai_benchmarks')..createSync();
    File('${scenes.path}/pagoda_alpha_low.html').writeAsStringSync('<p>a</p>');
    File('${scenes.path}/pagoda_beta_low.html').writeAsStringSync('<p>b</p>');
    File('${scenes.path}/engine_gamma_low.html').writeAsStringSync('<p>c</p>');
    final store = await Store.open(dir.path);
    final config = ServerConfig(
      port: 0,
      dataDir: dir.path,
      allowRegistration: true,
      maxBlobBytes: 1024 * 1024,
      tokenTtl: const Duration(days: 30),
      corsOrigin: '*',
      trustProxy: true,
      clientIpHeader: 'x-luma-client-ip',
      verificationTtl: const Duration(hours: 24),
      maxVerificationEmailsPerHour: 50,
      approvalMode: ApprovalMode.open,
      adminKey: 'test-admin-key',
      mistralApiKey: null,
      googleApiKey: null,
      itadApiKey: null,
      groceriesUrl: '',
      groceriesAdminKey: null,
      artificialAnalysisKey: null,
      repoPath: null,
      wikiDir: null,
      publicUrl: 'https://sync.example.com',
      oauthProviders: const {},
    );
    handler = Api(
      store,
      config,
      Mailer(MailConfig.fromEnvironment(const {})),
      await FamilyStore.open(dir.path),
      await ChatStore.open(dir.path),
      await AiUsageStore.open(dir.path),
      await SubwayStore.open(dir.path),
      await RecipeStore.open(dir.path),
      await AiModelCatalogStore.open(dir.path),
      await AiBenchmarkStore.open(dir.path),
    ).handler;
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  Future<Response> raw(String method, String path,
          {Object? json, String ip = '203.0.113.7'}) =>
      Future.value(handler(Request(
        method,
        Uri.parse('http://localhost$path'),
        headers: {
          'x-luma-client-ip': ip,
          if (json != null) 'Content-Type': 'application/json',
        },
        body: json == null ? null : jsonEncode(json),
      )));

  Future<(int, Map<String, dynamic>)> call(String method, String path,
      {Object? json, String ip = '203.0.113.7'}) async {
    final response = await raw(method, path, json: json, ip: ip);
    final body = await response.readAsString();
    return (
      response.statusCode,
      body.startsWith('{')
          ? jsonDecode(body) as Map<String, dynamic>
          : <String, dynamic>{},
    );
  }

  test('lists every scene without an account', () async {
    final (status, body) = await call('GET', '/api/v1/public/benchmarks');
    expect(status, 200);
    expect(body['kinds'], ['pagoda', 'engine']);
    final ids = [for (final b in body['benchmarks'] as List) b['id']];
    expect(ids, containsAll(['pagoda_alpha_low', 'engine_gamma_low']));
    expect((body['benchmarks'] as List).first, isNot(contains('sha256')));
  });

  test('serves a scene sandboxed and frameable by the website only', () async {
    final response =
        await raw('GET', '/api/v1/public/benchmarks/scene/pagoda_alpha_low');
    expect(response.statusCode, 200);
    expect(await response.readAsString(), '<p>a</p>');
    final csp = response.headers['content-security-policy']!;
    expect(csp, startsWith('sandbox allow-scripts'));
    expect(csp, isNot(contains('allow-same-origin')));
    expect(csp, contains('frame-ancestors https://wiki.luma-app.cc'));
    expect(response.headers['x-frame-options'], isNull);

    final other = await raw('GET', '/api/v1/public/benchmarks');
    expect(other.headers['x-frame-options'], 'SAMEORIGIN');
    expect(
        (await call('GET', '/api/v1/public/benchmarks/scene/nope_x')).$1, 404);
  });

  test('anonymous votes reach the shared board, keyed per address', () async {
    final (status, board) =
        await call('POST', '/api/v1/public/benchmarks/votes/pagoda', json: {
      'left': 'pagoda_alpha_low',
      'right': 'pagoda_beta_low',
      'outcome': 'left',
    });
    expect(status, 200);
    expect(board['total'], 1);
    expect(board['mine'], hasLength(1));
    expect(board, isNot(contains('reported')));

    final (_, fromElsewhere) = await call(
        'GET', '/api/v1/public/benchmarks/votes/pagoda',
        ip: '198.51.100.9');
    expect(fromElsewhere['total'], 1);
    expect(fromElsewhere['mine'], isEmpty);

    final (_, afterUndo) =
        await call('DELETE', '/api/v1/public/benchmarks/votes/pagoda/last');
    expect(afterUndo['total'], 0);
  });

  test('refuses scenes from another test or not on the roster', () async {
    expect(
        (await call('POST', '/api/v1/public/benchmarks/votes/pagoda', json: {
          'left': 'pagoda_alpha_low',
          'right': 'engine_gamma_low',
          'outcome': 'tie',
        }))
            .$1,
        400);
    expect(
        (await call('POST', '/api/v1/public/benchmarks/votes/pagoda', json: {
          'left': 'pagoda_alpha_low',
          'right': 'pagoda_ghost',
          'outcome': 'tie',
        }))
            .$1,
        404);
  });

  test('one address judges a pair at most three times', () async {
    for (var i = 0; i < 3; i++) {
      expect(
          (await call('POST', '/api/v1/public/benchmarks/votes/pagoda', json: {
            'left': 'pagoda_alpha_low',
            'right': 'pagoda_beta_low',
            'outcome': 'right',
          }))
              .$1,
          200);
    }
    expect(
        (await call('POST', '/api/v1/public/benchmarks/votes/pagoda', json: {
          'left': 'pagoda_beta_low',
          'right': 'pagoda_alpha_low',
          'outcome': 'left',
        }))
            .$1,
        409);
  });
}
