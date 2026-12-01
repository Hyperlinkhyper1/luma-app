import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:luma_sync_server/ai_benchmark_store.dart';
import 'package:luma_sync_server/ai_model_catalog.dart';
import 'package:luma_sync_server/ai_usage_store.dart';
import 'package:luma_sync_server/api.dart';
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
  });

  group('vote endpoints', () {
    late Directory dir;
    late Store store;
    late Handler handler;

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
        adminKey: null,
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
  });
}
