import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:luma_sync_server/ai_benchmark_store.dart';
import 'package:luma_sync_server/ai_model_catalog.dart';
import 'package:luma_sync_server/ai_usage_store.dart';
import 'package:luma_sync_server/api.dart';
import 'package:luma_sync_server/benchmark_reports.dart';
import 'package:luma_sync_server/benchmark_votes.dart';
import 'package:luma_sync_server/chat_store.dart';
import 'package:luma_sync_server/family_store.dart';
import 'package:luma_sync_server/mail.dart';
import 'package:luma_sync_server/recipe_store.dart';
import 'package:luma_sync_server/store.dart';
import 'package:luma_sync_server/subway_store.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

BenchmarkVote _vote(String user, String left, String right, String outcome) =>
    BenchmarkVote(
        userId: user, left: left, right: right, outcome: outcome, atMs: 1);

void main() {
  group('BenchmarkVoteStore', () {
    late Directory dir;
    setUp(() async => dir = await Directory.systemTemp.createTemp('votes'));
    tearDown(() async => dir.delete(recursive: true));

    test('tallies pairs without saying who voted, and persists', () async {
      final store = BenchmarkVoteStore(dir.path);
      await store.add('pagoda', _vote('u1', 'b', 'a', 'left'));
      await store.add('pagoda', _vote('u2', 'a', 'b', 'left'));
      await store.add('pagoda', _vote('u2', 'a', 'b', 'tie'));
      await store.add('engine', _vote('u1', 'x', 'y', 'right'));

      final board = BenchmarkVoteStore(dir.path).board('pagoda', 'u1');
      expect(board['total'], 3);
      expect(board['pairs'], [
        {'a': 'a', 'b': 'b', 'aw': 1, 'bw': 1, 't': 1},
      ]);
      expect(board['mine'], [
        {'l': 'b', 'r': 'a', 'o': 'left'},
      ]);
      expect(jsonEncode(board), isNot(contains('u2')));
    });

    test('caps one account per pair', () async {
      final store = BenchmarkVoteStore(dir.path);
      for (var i = 0; i < BenchmarkVoteStore.maxPerPair; i++) {
        expect(await store.add('pagoda', _vote('u1', 'a', 'b', 'left')),
            isNull);
      }
      expect(await store.add('pagoda', _vote('u1', 'b', 'a', 'right')),
          BenchmarkVoteRejection.pairLimit);
      expect(await store.add('pagoda', _vote('u2', 'a', 'b', 'left')), isNull);
    });

    test('undo, reset and forget only touch that account', () async {
      final store = BenchmarkVoteStore(dir.path);
      await store.add('pagoda', _vote('u1', 'a', 'b', 'left'));
      await store.add('pagoda', _vote('u2', 'a', 'c', 'left'));
      await store.add('pagoda', _vote('u1', 'b', 'c', 'tie'));

      expect(await store.undoLast('u1', 'pagoda'), isTrue);
      expect(store.board('pagoda', 'u1')['mine'], [
        {'l': 'a', 'r': 'b', 'o': 'left'},
      ]);
      expect(await store.resetUser('u1', 'pagoda'), 1);
      expect(store.board('pagoda', 'u2')['total'], 1);

      await store.add('engine', _vote('u2', 'x', 'y', 'left'));
      await store.forgetUser('u2');
      final reread = BenchmarkVoteStore(dir.path);
      expect(reread.board('pagoda', 'u2')['total'], 0);
      expect(reread.board('engine', 'u2')['total'], 0);
    });

    test('a hidden scene drops out of the tallies but its votes stay',
        () async {
      final store = BenchmarkVoteStore(dir.path);
      await store.add('pagoda', _vote('u1', 'a', 'b', 'left'));
      await store.add('pagoda', _vote('u1', 'a', 'c', 'left'));
      await store.add('pagoda', _vote('u2', 'b', 'c', 'tie'));

      final board = store.board('pagoda', 'u1', hidden: {'a'});
      expect(board['total'], 1);
      expect(board['pairs'], [
        {'a': 'b', 'b': 'c', 'aw': 0, 'bw': 0, 't': 1},
      ]);
      expect(board['hidden'], ['a']);
      expect(store.board('pagoda', 'u1')['total'], 3);

      expect(await store.clearContestant('pagoda', 'a'), 2);
      expect(BenchmarkVoteStore(dir.path).board('pagoda', 'u1')['total'], 1);
    });

    test('bursts of votes all reach the file', () async {
      final store = BenchmarkVoteStore(dir.path);
      await Future.wait([
        for (var i = 0; i < 20; i++)
          store.add('pagoda', _vote('u$i', 'a', 'b', 'left')),
      ]);
      expect(BenchmarkVoteStore(dir.path).board('pagoda', 'u0')['total'], 20);
    });
  });

  group('BenchmarkReportStore', () {
    late Directory dir;
    setUp(() async => dir = await Directory.systemTemp.createTemp('reports'));
    tearDown(() async => dir.delete(recursive: true));

    Future<(BenchmarkReport?, BenchmarkReportRejection?)> file(
            BenchmarkReportStore store, String user, String contestant) =>
        store.file(
          userId: user,
          email: '$user@example.com',
          kind: 'pagoda',
          contestant: contestant,
          model: 'Model $contestant',
          reason: 'broken',
          note: '',
        );

    test('one open report per account and scene', () async {
      final store = BenchmarkReportStore(dir.path);
      expect((await file(store, 'u1', 'a')).$2, isNull);
      expect((await file(store, 'u1', 'a')).$2,
          BenchmarkReportRejection.duplicate);
      expect((await file(store, 'u2', 'a')).$2, isNull);
      expect(store.reportedBy('u1', 'pagoda'), {'a'});
      expect(store.reportedBy('u1', 'engine'), isEmpty);
      expect(store.openReportsOn(store.pending.first), 2);
    });

    test('hiding closes every open report on that scene and persists',
        () async {
      final store = BenchmarkReportStore(dir.path);
      final (first, _) = await file(store, 'u1', 'a');
      await file(store, 'u2', 'a');
      await file(store, 'u2', 'b');

      await store.decide(first!.id, BenchmarkReportDecision.hide,
          note: 'blank canvas');
      final reread = BenchmarkReportStore(dir.path);
      expect(reread.hiddenIn('pagoda'), {'a'});
      expect(reread.pending.map((r) => r.contestant), ['b']);
      expect(reread.byId(first.id)!.adminNote, 'blank canvas');
      expect(await reread.decide(first.id, BenchmarkReportDecision.dismiss),
          isNull, reason: 'already decided');

      expect(await reread.unhide('pagoda', 'a'), isTrue);
      expect(BenchmarkReportStore(dir.path).hiddenIn('pagoda'), isEmpty);
    });

    test('dismissing leaves the scene in play', () async {
      final store = BenchmarkReportStore(dir.path);
      final (report, _) = await file(store, 'u1', 'a');
      await store.decide(report!.id, BenchmarkReportDecision.dismiss);
      expect(store.hiddenIn('pagoda'), isEmpty);
      expect(store.byId(report.id)!.status, BenchmarkReport.statusDismissed);
      expect(store.reportedBy('u1', 'pagoda'), isEmpty);
    });

    test('dismissing all leaves later reports open', () async {
      final store = BenchmarkReportStore(dir.path);
      await file(store, 'u1', 'a');
      final (second, _) = await file(store, 'u2', 'b');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await file(store, 'u1', 'c');

      expect(await store.dismissAll(upToMs: second!.createdAtMs), 2);
      final reread = BenchmarkReportStore(dir.path);
      expect(reread.pending.map((r) => r.contestant), ['c']);
      expect(reread.byId(second.id)!.status, BenchmarkReport.statusDismissed);
      expect(reread.hidden, isEmpty);
      expect(await store.dismissAll(upToMs: second.createdAtMs), 0);
    });
  });

  group('vote endpoints', () {
    late Directory dir;
    late Store store;
    late Handler handler;
    late Api api;

    Future<String> seedUser(String id) async {
      final token = 'test-bearer-token-$id-0123456789';
      final filler = base64Encode(List.filled(32, 1));
      final user = StoredUser(
        id: id,
        email: '$id@example.com',
        authHash: filler,
        authSalt: filler,
        kdfSalt: base64Encode(List.filled(16, 2)),
        kdfIterations: 200000,
        quotaBytes: 1024,
        createdAtMs: DateTime.now().millisecondsSinceEpoch,
      );
      store.usersById[user.id] = user;
      store.userIdByEmail[user.email] = user.id;
      await store.saveUsers();
      final tokenHash = sha256.convert(utf8.encode(token)).toString();
      store.sessionsByTokenHash[tokenHash] = StoredSession(
        tokenHash: tokenHash,
        userId: user.id,
        createdAtMs: DateTime.now().millisecondsSinceEpoch,
        expiresAtMs:
            DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch,
      );
      return token;
    }

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('vote_api');
      store = await Store.open(dir.path);
      final config = ServerConfig(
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
        itadApiKey: null,
        groceriesUrl: '',
        groceriesAdminKey: null,
        artificialAnalysisKey: null,
        repoPath: null,
        wikiDir: null,
        publicUrl: 'https://sync.example.com',
        oauthProviders: const {},
      );
      api = Api(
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
      );
      handler = api.handler;
    });

    tearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    Future<(int, Map<String, dynamic>)> call(String method, String path,
        {String? token, Object? json}) async {
      final response = await handler(Request(
        method,
        Uri.parse('http://localhost$path'),
        headers: {
          if (token != null) 'Authorization': 'Bearer $token',
          if (json != null) 'Content-Type': 'application/json',
        },
        body: json == null ? null : jsonEncode(json),
      ));
      final raw = await response.readAsString();
      return (
        response.statusCode,
        raw.startsWith('{')
            ? jsonDecode(raw) as Map<String, dynamic>
            : <String, dynamic>{},
      );
    }

    test('needs a signed-in account', () async {
      expect((await call('GET', '/api/v1/ai-benchmarks/votes/pagoda')).$1, 401);
      expect(
          (await call('POST', '/api/v1/ai-benchmarks/votes/pagoda',
                  json: {'left': 'a', 'right': 'b', 'outcome': 'left'}))
              .$1,
          401);
    });

    test('a vote lands on the shared board for everyone', () async {
      final alice = await seedUser('alice');
      final bob = await seedUser('bob');
      final (status, board) = await call(
          'POST', '/api/v1/ai-benchmarks/votes/pagoda',
          token: alice,
          json: {
            'left': 'pagoda_step5',
            'right': 'bundled:x',
            'outcome': 'right'
          });
      expect(status, 200, reason: '$board');
      expect(board['mine'], hasLength(1));

      final (_, seen) =
          await call('GET', '/api/v1/ai-benchmarks/votes/pagoda', token: bob);
      expect(seen['total'], 1);
      expect(seen['mine'], isEmpty);
      expect(seen['pairs'], [
        {'a': 'bundled:x', 'b': 'pagoda_step5', 'aw': 1, 'bw': 0, 't': 0},
      ]);

      final (_, undone) = await call(
          'DELETE', '/api/v1/ai-benchmarks/votes/pagoda/last',
          token: bob);
      expect(undone['total'], 1, reason: "bob can't undo alice's vote");
      final (_, reset) = await call(
          'DELETE', '/api/v1/ai-benchmarks/votes/pagoda',
          token: alice);
      expect(reset['total'], 0);
    });

    test('rejects unknown tests and malformed votes', () async {
      final token = await seedUser('carol');
      expect(
          (await call('GET', '/api/v1/ai-benchmarks/votes/nope', token: token))
              .$1,
          404);
      for (final body in [
        {'left': 'a', 'right': 'a', 'outcome': 'left'},
        {'left': 'a', 'right': 'b', 'outcome': 'both'},
        {'left': 'a b', 'right': 'c', 'outcome': 'tie'},
        {'left': 'a'},
      ]) {
        final (status, _) = await call(
            'POST', '/api/v1/ai-benchmarks/votes/pagoda',
            token: token, json: body);
        expect(status, 400, reason: '$body');
      }
    });

    test('a pair over the limit answers 409', () async {
      final token = await seedUser('dave');
      for (var i = 0; i < BenchmarkVoteStore.maxPerPair; i++) {
        await call('POST', '/api/v1/ai-benchmarks/votes/engine',
            token: token, json: {'left': 'a', 'right': 'b', 'outcome': 'tie'});
      }
      final (status, body) = await call(
          'POST', '/api/v1/ai-benchmarks/votes/engine',
          token: token, json: {'left': 'b', 'right': 'a', 'outcome': 'tie'});
      expect(status, 409);
      expect(body['error'], 'pair_vote_limit');
    });

    test('a quick voter is not rate limited, a flood is told when to retry',
        () async {
      final token = await seedUser('erin');
      Future<Response> vote(int i) async => handler(Request(
            'POST',
            Uri.parse('http://localhost/api/v1/ai-benchmarks/votes/engine'),
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode(
                {'left': 'a', 'right': 'scene$i', 'outcome': 'left'}),
          ));
      for (var i = 0; i < 120; i++) {
        final response = await vote(i);
        expect(response.statusCode, 200,
            reason: 'vote $i: ${await response.readAsString()}');
      }
      final flooded = await vote(120);
      expect(flooded.statusCode, 429);
      expect(int.parse(flooded.headers['retry-after']!), greaterThan(0));
    });

    test('a report reaches the dashboard and hiding takes the scene out',
        () async {
      final erin = await seedUser('erin');
      final frank = await seedUser('frank');
      await call('POST', '/api/v1/ai-benchmarks/votes/pagoda',
          token: frank,
          json: {'left': 'pagoda_a', 'right': 'pagoda_b', 'outcome': 'left'});

      final (status, body) = await call(
          'POST', '/api/v1/ai-benchmarks/reports/pagoda',
          token: erin,
          json: {
            'contestant': 'pagoda_a',
            'model': 'Model A',
            'reason': 'blank',
            'note': 'just a grey screen',
          });
      expect(status, 200, reason: '$body');
      final (again, dup) = await call(
          'POST', '/api/v1/ai-benchmarks/reports/pagoda',
          token: erin, json: {'contestant': 'pagoda_a', 'reason': 'blank'});
      expect(again, 409);
      expect(dup['error'], 'already_reported');

      final (_, mine) =
          await call('GET', '/api/v1/ai-benchmarks/votes/pagoda', token: erin);
      expect(mine['reported'], ['pagoda_a']);
      expect(mine['total'], 1);

      final report = api.benchmarkReports.pending.single;
      expect(report.email, 'erin@example.com');
      expect(report.note, 'just a grey screen');
      const formHeaders = {
        'content-type': 'application/x-www-form-urlencoded',
        'origin': 'http://localhost',
      };
      final login = await handler(Request(
        'POST',
        Uri.parse('http://localhost/admin/login'),
        headers: formHeaders,
        body: 'key=test-admin-key',
      ));
      expect(login.statusCode, 302);
      final cookie = login.headers['set-cookie']!.split(';').first;
      final dashboard = await handler(Request(
          'GET', Uri.parse('http://localhost/admin'),
          headers: {'cookie': cookie}));
      expect(dashboard.statusCode, 200);
      final html = await dashboard.readAsString();
      expect(html,
          contains('href="#benchmark-reports">Benchmark reports (1)</a>'));
      expect(html, contains('id="benchmark-reports"'));
      expect(html, contains('just a grey screen'));

      final decision = await handler(Request(
        'POST',
        Uri.parse('http://localhost/admin/benchmark-reports/decide'),
        headers: {...formHeaders, 'cookie': cookie},
        body: Uri(queryParameters: {'id': report.id, 'decision': 'hide'}).query,
      ));
      expect(decision.statusCode, 302);
      expect(decision.headers['location'], '/admin#benchmark-reports');

      final (_, after) =
          await call('GET', '/api/v1/ai-benchmarks/votes/pagoda', token: frank);
      expect(after['hidden'], ['pagoda_a']);
      expect(after['total'], 0);
      final (refused, why) = await call(
          'POST', '/api/v1/ai-benchmarks/votes/pagoda',
          token: frank,
          json: {'left': 'pagoda_b', 'right': 'pagoda_a', 'outcome': 'tie'});
      expect(refused, 409);
      expect(why['error'], 'contestant_hidden');

      final unhide = await handler(Request(
        'POST',
        Uri.parse('http://localhost/admin/benchmark-reports/unhide'),
        headers: {...formHeaders, 'cookie': cookie, 'accept': 'application/json'},
        body: Uri(queryParameters: {'kind': 'pagoda', 'contestant': 'pagoda_a'})
            .query,
      ));
      expect(unhide.statusCode, 200);
      expect(jsonDecode(await unhide.readAsString()), {'ok': true});
      expect(api.benchmarkReports.hidden['pagoda'], isNull);
    });

    test('a stale report can clear votes while its scene is still hidden',
        () async {
      final token = await seedUser('gina');
      const scene = 'pagoda_mercury_25_2';
      final (reported, body) = await call(
        'POST',
        '/api/v1/ai-benchmarks/reports/pagoda',
        token: token,
        json: {'contestant': scene, 'reason': 'broken'},
      );
      expect(reported, 200);
      for (final (left, right) in [
        (scene, 'pagoda_a'),
        ('pagoda_b', scene),
        ('pagoda_a', 'pagoda_b'),
      ]) {
        final (voted, _) = await call(
          'POST',
          '/api/v1/ai-benchmarks/votes/pagoda',
          token: token,
          json: {'left': left, 'right': right, 'outcome': 'left'},
        );
        expect(voted, 200);
      }

      Future<Response> decide(String decision) async => handler(Request(
            'POST',
            Uri.parse('http://localhost/admin/benchmark-reports/decide'),
            headers: {
              'x-admin-key': 'test-admin-key',
              'content-type': 'application/x-www-form-urlencoded',
            },
            body: Uri(
              queryParameters: {'id': body['id'] as String, 'decision': decision},
            ).query,
          ));

      expect((await decide('hide')).statusCode, 200);
      expect(api.benchmarkReports.pending, isEmpty);
      expect(api.benchmarkVotes.votesFor('pagoda', scene), 2);

      final cleared = await decide('hide_clear');
      expect(cleared.statusCode, 200);
      expect(jsonDecode(await cleared.readAsString())['clearedVotes'], 2);
      final persisted = BenchmarkVoteStore(dir.path);
      expect(persisted.votesFor('pagoda', scene), 0);
      expect(persisted.votesFor('pagoda', 'pagoda_a'), 1);

      final repeated = await decide('hide_clear');
      expect(repeated.statusCode, 200);
      expect(jsonDecode(await repeated.readAsString())['clearedVotes'], 0);
      await api.benchmarkReports.unhide('pagoda', scene);
      expect((await decide('hide_clear')).statusCode, 404);
    });

    test('the dashboard dismisses all reports at once', () async {
      final token = await seedUser('hana');
      for (final scene in ['pagoda_a', 'pagoda_b']) {
        final (status, _) = await call(
            'POST', '/api/v1/ai-benchmarks/reports/pagoda',
            token: token, json: {'contestant': scene, 'reason': 'broken'});
        expect(status, 200);
      }
      Future<Response> dismissAll(Map<String, String> form,
              {String key = 'test-admin-key'}) async =>
          handler(Request(
            'POST',
            Uri.parse('http://localhost/admin/benchmark-reports/dismiss-all'),
            headers: {
              'x-admin-key': key,
              'content-type': 'application/x-www-form-urlencoded',
            },
            body: Uri(queryParameters: form).query,
          ));
      Future<String> page() async => (await handler(Request(
              'GET', Uri.parse('http://localhost/admin'),
              headers: {'x-admin-key': 'test-admin-key'})))
          .readAsString();

      const button = 'action="/admin/benchmark-reports/dismiss-all"';
      final newest = api.benchmarkReports.pending.first.createdAtMs;
      final html = await page();
      expect(html, contains(button));
      expect(html, contains('name="upTo" value="$newest"'));

      expect((await dismissAll({'x': ''})).statusCode, 400);
      expect(api.benchmarkReports.pending, hasLength(2));

      final done = await dismissAll({'upTo': '$newest'});
      expect(done.statusCode, 200);
      expect(jsonDecode(await done.readAsString())['dismissed'], 2);
      expect(api.benchmarkReports.pending, isEmpty);
      expect(await page(), isNot(contains(button)));
      final refused = await dismissAll({'upTo': '$newest'}, key: 'wrong');
      expect(refused.statusCode, isNot(200));
    });

    test('reports are validated', () async {
      final token = await seedUser('gina');
      for (final body in [
        {'contestant': 'a b', 'reason': 'broken'},
        {'contestant': 'pagoda_a', 'reason': 'boring'},
        {'reason': 'broken'},
      ]) {
        final (status, _) = await call(
            'POST', '/api/v1/ai-benchmarks/reports/pagoda',
            token: token, json: body);
        expect(status, 400, reason: '$body');
      }
      expect(
          (await call('POST', '/api/v1/ai-benchmarks/reports/pagoda',
                  json: {'contestant': 'pagoda_a', 'reason': 'broken'}))
              .$1,
          401);
    });
  });
}
