import 'dart:convert';
import 'dart:io';

import 'package:luma_sync_server/ai_benchmark_store.dart';
import 'package:luma_sync_server/ai_model_catalog.dart';
import 'package:luma_sync_server/ai_usage_store.dart';
import 'package:luma_sync_server/api.dart';
import 'package:luma_sync_server/arena_bot_guard.dart';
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

  Future<Handler> build(
      {String? siteKey,
      CaptchaVerifier? verifier,
      ArenaBotGuard? guard}) async {
    final store = await Store.open(dir.path);
    final config = ServerConfig(
      turnstileSiteKey: siteKey,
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
    return Api(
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
      captchaVerifier: verifier,
      arenaBotGuard: guard,
    ).handler;
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('public_benchmarks');
    final scenes = Directory('${dir.path}/ai_benchmarks')..createSync();
    File('${scenes.path}/pagoda_alpha_low.html').writeAsStringSync('<p>a</p>');
    File('${scenes.path}/pagoda_beta_low.html').writeAsStringSync('<p>b</p>');
    File('${scenes.path}/engine_gamma_low.html').writeAsStringSync('<p>c</p>');
    handler = await build();
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  Future<Response> raw(String method, String path,
          {Object? json,
          String ip = '203.0.113.7',
          Map<String, String> headers = const {}}) =>
      Future.value(handler(Request(
        method,
        Uri.parse('http://localhost$path'),
        headers: {
          'x-luma-client-ip': ip,
          ...headers,
          if (json != null) 'Content-Type': 'application/json',
        },
        body: json == null ? null : jsonEncode(json),
      )));

  Future<(int, Map<String, dynamic>)> call(String method, String path,
      {Object? json,
      String ip = '203.0.113.7',
      Map<String, String> headers = const {}}) async {
    final response =
        await raw(method, path, json: json, ip: ip, headers: headers);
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

  test('scrolling the gallery leaves the arena and the app reachable',
      () async {
    const preview = '/api/v1/public/benchmarks/preview/pagoda_alpha_low';
    for (var i = 0; i < 600; i++) {
      expect((await raw('GET', preview)).statusCode, isNot(429));
    }
    expect((await raw('GET', preview)).statusCode, 429);

    expect((await call('GET', '/api/v1/public/benchmarks')).$1, 200);
    for (var i = 0; i < 299; i++) {
      final (status, _) =
          await call('GET', '/api/v1/public/benchmarks/votes/pagoda');
      expect(status, 200);
    }
    final (limited, _) =
        await call('GET', '/api/v1/public/benchmarks/votes/pagoda');
    expect(limited, 429);

    expect((await raw('GET', '/api/v1/me')).statusCode, isNot(429));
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

  group('captcha', () {
    const browser = {
      'user-agent':
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
              '(KHTML, like Gecko) Chrome/140.0 Safari/537.36',
      'origin': 'https://wiki.luma-app.cc',
    };
    final tokens = <String>[];
    late DateTime now;
    const vote = {
      'left': 'pagoda_alpha_low',
      'right': 'pagoda_beta_low',
      'outcome': 'left',
    };

    setUp(() async {
      tokens.clear();
      now = DateTime(2026, 12, 2, 12);
      handler = await build(
        siteKey: 'site-key',
        verifier: (token, _) async {
          tokens.add(token);
          return token == 'good-token';
        },
        guard: ArenaBotGuard(clock: () => now),
      );
    });

    Future<(int, Map<String, dynamic>)> cast(
            {Map<String, String> headers = browser, String? captcha}) =>
        call('POST', '/api/v1/public/benchmarks/votes/pagoda',
            json: {...vote, if (captcha != null) 'captcha': captcha},
            headers: headers);

    test('a browser vote from the website goes straight through', () async {
      expect((await cast()).$1, 200);
      expect(tokens, isEmpty);
    });

    test('a script is asked for a captcha, with the site key', () async {
      final (status, body) = await cast(headers: {
        'user-agent': 'python-requests/2.32',
        'origin': 'https://wiki.luma-app.cc',
      });
      expect(status, 428);
      expect(body['error'], 'captcha_required');
      expect(body['siteKey'], 'site-key');
      expect(body['reason'], 'agent');
    });

    test('a vote from another site is asked for a captcha', () async {
      final (status, body) =
          await cast(headers: {...browser, 'origin': 'https://evil.example'});
      expect(status, 428);
      expect(body['reason'], 'origin');
    });

    test('votes faster than a person can judge are asked', () async {
      expect((await cast()).$1, 200);
      now = now.add(const Duration(milliseconds: 400));
      final (status, body) = await cast();
      expect(status, 428);
      expect(body['reason'], 'too_fast');
    });

    test('a wrong token is refused, a solved one counts and trusts', () async {
      const bot = {'user-agent': 'curl/8.4', 'origin': ''};
      expect((await cast(headers: bot, captcha: 'forged')).$1, 428);
      expect((await cast(headers: bot, captcha: 'good-token')).$1, 200);
      now = now.add(const Duration(seconds: 3));
      expect(
          (await call('POST', '/api/v1/public/benchmarks/votes/pagoda',
                  json: {...vote, 'outcome': 'tie'}, headers: bot))
              .$1,
          200,
          reason: 'trusted after solving');
      expect(tokens, ['forged', 'good-token']);
    });

    test('no captcha without a configured key', () async {
      handler = await build();
      expect((await cast(headers: {'user-agent': 'curl/8.4'})).$1, 200);
    });
  });

  test('batched votes endpoint returns all public boards in one call',
      () async {
    expect(
        (await call('POST', '/api/v1/public/benchmarks/votes/pagoda', json: {
          'left': 'pagoda_alpha_low',
          'right': 'pagoda_beta_low',
          'outcome': 'left',
        }))
            .$1,
        200);
    final (status, body) = await call('GET', '/api/v1/public/benchmarks/votes');
    expect(status, 200);
    final boards = body['boards'] as Map<String, dynamic>;
    expect((boards['pagoda'] as Map)['total'], 1);
    expect(boards, contains('engine'));
    expect(boards, isNot(contains('cathedral')));
  });

  test('public list and previews support ETag 304, .webp suffix, and immutable',
      () async {
    final previews = Directory('${dir.path}/ai_benchmarks/previews')
      ..createSync(recursive: true);
    File('${previews.path}/pagoda_alpha_low.png').writeAsBytesSync([1, 2, 3]);
    AiBenchmarkStore.notifyPreviewChanged();

    final listRes = await raw('GET', '/api/v1/public/benchmarks');
    expect(listRes.statusCode, 200);
    final listEtag = listRes.headers['etag']!;
    final listJson = jsonDecode(await listRes.readAsString()) as Map;
    final alpha = (listJson['benchmarks'] as List)
        .cast<Map>()
        .firstWhere((b) => b['id'] == 'pagoda_alpha_low');
    expect(alpha['pv'], greaterThan(0));

    final list304 = await raw('GET', '/api/v1/public/benchmarks',
        headers: {'if-none-match': listEtag});
    expect(list304.statusCode, 304);

    final prevRes = await raw(
        'GET', '/api/v1/public/benchmarks/preview/pagoda_alpha_low.webp?v=123');
    expect(prevRes.statusCode, 200);
    expect(prevRes.headers['cache-control'], contains('immutable'));
    final prevEtag = prevRes.headers['etag']!;

    final prev304 = await raw(
        'GET', '/api/v1/public/benchmarks/preview/pagoda_alpha_low.webp?v=123',
        headers: {'if-none-match': prevEtag});
    expect(prev304.statusCode, 304);
  });

  group('ArenaBotGuard', () {
    test('bursts and expiring trust', () {
      var now = DateTime(2026, 12, 2, 12);
      final guard = ArenaBotGuard(clock: () => now);
      const ua = 'Mozilla/5.0 (X11; Linux x86_64) Firefox/140.0';
      const origin = 'https://wiki.luma-app.cc';
      for (var i = 0; i < ArenaBotGuard.perMinute; i++) {
        expect(guard.suspicion('v', userAgent: ua, origin: origin), isNull);
        guard.recordVote('v');
        now = now.add(const Duration(seconds: 2));
      }
      expect(guard.suspicion('v', userAgent: ua, origin: origin), 'burst');
      guard.trust('v');
      expect(guard.suspicion('v', userAgent: ua, origin: origin), isNull);
      now = now.add(ArenaBotGuard.trustFor);
      expect(guard.suspicion('v', userAgent: 'HeadlessChrome', origin: origin),
          'agent');
      expect(
          guard.suspicion('w', userAgent: ua, origin: 'http://localhost:4321'),
          isNull);
      expect(
          guard.suspicion('w',
              userAgent: 'Mozilla/5.0 HeadlessChrome/140.0', origin: origin),
          'agent');
    });
  });

  group('public vote CORS and Origin enforcement', () {
    test('does not emit wildcard ACAO and blocks foreign Origin votes/undos',
        () async {
      final goodPreflight = await raw(
        'OPTIONS',
        '/api/v1/public/benchmarks/votes/pagoda',
        headers: {'origin': 'https://wiki.luma-app.cc'},
      );
      expect(goodPreflight.statusCode, 204);
      expect(goodPreflight.headers['access-control-allow-origin'],
          'https://wiki.luma-app.cc');
      expect(goodPreflight.headers['vary'], contains('Origin'));

      final badPreflight = await raw(
        'OPTIONS',
        '/api/v1/public/benchmarks/votes/pagoda',
        headers: {'origin': 'https://evil.example'},
      );
      expect(badPreflight.statusCode, 204);
      expect(badPreflight.headers['access-control-allow-origin'], isNull);

      final (postStatus, postBody) = await call(
        'POST',
        '/api/v1/public/benchmarks/votes/pagoda',
        json: {
          'left': 'pagoda_alpha_low',
          'right': 'pagoda_beta_low',
          'outcome': 'left',
        },
        headers: {'origin': 'https://evil.example'},
      );
      expect(postStatus, 403);
      expect(postBody['error'], 'bad_origin');

      final (delStatus, delBody) = await call(
        'DELETE',
        '/api/v1/public/benchmarks/votes/pagoda/last',
        headers: {'origin': 'https://evil.example'},
      );
      expect(delStatus, 403);
      expect(delBody['error'], 'bad_origin');

      final (okStatus, _) = await call(
        'POST',
        '/api/v1/public/benchmarks/votes/pagoda',
        json: {
          'left': 'pagoda_alpha_low',
          'right': 'pagoda_beta_low',
          'outcome': 'left',
        },
        headers: {'origin': 'https://wiki.luma-app.cc'},
      );
      expect(okStatus, 200);
    });
  });
}
