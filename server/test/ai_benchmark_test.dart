import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:luma_sync_server/ai_benchmark_store.dart';
import 'package:luma_sync_server/ai_model_catalog.dart';
import 'package:luma_sync_server/ai_usage_store.dart';
import 'package:luma_sync_server/api.dart';
import 'package:luma_sync_server/chat_store.dart';
import 'package:luma_sync_server/decider_test.dart';
import 'package:luma_sync_server/family_store.dart';
import 'package:luma_sync_server/mail.dart';
import 'package:luma_sync_server/recipe_store.dart';
import 'package:luma_sync_server/store.dart';
import 'package:luma_sync_server/subway_store.dart';
import 'package:luma_sync_server/tts_test.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

/// Covers the benchmark scenes that used to ship inside the app bundle
/// (`assets/tests/`, ~6 MB of HTML): the store that serves them from disk and
/// the `/api/v1/ai-benchmarks/*` endpoints the app downloads them through.
void main() {
  group('AiBenchmarkStore', () {
    late Directory dir;
    late Directory seed;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('luma_bench_test');
      seed = await Directory.systemTemp.createTemp('luma_bench_seed');
      await Directory('${seed.path}/scenes').create(recursive: true);
      await Directory('${seed.path}/previews').create(recursive: true);
      await File('${seed.path}/manifest.json').writeAsString(jsonEncode({
        'fallbackPreviews': {'pagoda': 'pagoda-preview.png'},
        'benchmarks': [
          {
            'id': 'pagoda_demo',
            'kind': 'pagoda',
            'model': 'Demo 1.0',
            'description': 'A demo scene',
          },
          {
            'id': 'engine_demo',
            'kind': 'engine',
            'model': 'Demo Engine',
            'description': 'A demo engine',
          },
          {
            // No scene file for this one: listed in the roster but skipped.
            'id': 'pagoda_missing',
            'kind': 'pagoda',
            'model': 'Missing',
            'description': 'Has no file',
          },
        ],
      }));
      await File('${seed.path}/scenes/pagoda_demo.html')
          .writeAsString('<html>demo</html>');
      await File('${seed.path}/scenes/engine_demo.html')
          .writeAsString('<html>engine</html>');
      await File('${seed.path}/previews/pagoda_demo.png')
          .writeAsBytes([1, 2, 3, 4]);
      await File('${seed.path}/previews/pagoda-preview.png')
          .writeAsBytes([9, 9, 9]);
    });

    tearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
      if (await seed.exists()) await seed.delete(recursive: true);
    });

    test('the manifest follows a scene that changes on disk', () async {
      final store =
          await AiBenchmarkStore.open(dir.path, seedDir: seed.path);
      final first = (await store.list()).first;
      expect((await store.list()).first.sha256, first.sha256);
      await File('${seed.path}/scenes/pagoda_demo.html')
          .writeAsString('<html>a longer demo</html>');
      final second = (await store.list()).first;
      expect(second.sizeBytes, greaterThan(first.sizeBytes));
      expect(second.sha256, isNot(first.sha256));
    });

    test('authoredScenes is kept between polls but sees a save', () async {
      final store =
          await AiBenchmarkStore.open(dir.path, seedDir: seed.path);
      final first = store.authoredScenes();
      expect(identical(store.authoredScenes(), first), isTrue);
      expect([for (final s in await first) (s.kind, s.model, s.bytes)], [
        ('pagoda', 'Demo 1.0', 17),
        ('engine', 'Demo Engine', 19),
      ]);
      await store.saveUpload(
          kind: 'pagoda',
          id: 'pagoda_new',
          model: 'New',
          vendor: '',
          description: '',
          bytes: utf8.encode('<html><canvas></canvas></html>'));
      expect([for (final s in await store.authoredScenes()) s.model],
          contains('New'));
      await store.deleteUpload('pagoda_new');
      expect([for (final s in await store.authoredScenes()) s.model],
          isNot(contains('New')));
    });

    test('lists roster entries that have a scene file', () async {
      final store =
          await AiBenchmarkStore.open(dir.path, seedDir: seed.path);
      final entries = await store.list();
      expect([for (final e in entries) e.id], ['pagoda_demo', 'engine_demo']);
      final pagoda = entries.firstWhere((e) => e.id == 'pagoda_demo');
      expect(pagoda.kind, 'pagoda');
      expect(pagoda.model, 'Demo 1.0');
      expect(pagoda.description, 'A demo scene');
      expect(pagoda.sizeBytes, '<html>demo</html>'.length);
      expect(pagoda.sha256, isNotEmpty);
      expect(pagoda.hasPreview, isTrue);
      expect(entries.firstWhere((e) => e.id == 'engine_demo').hasPreview,
          isFalse);
    });

    test('never lists a blank or "-" description', () async {
      await File('${seed.path}/manifest.json').writeAsString(jsonEncode({
        'benchmarks': [
          {
            'id': 'pagoda_demo',
            'kind': 'pagoda',
            'model': 'Demo 1.0 (Xhigh)',
            'description': '-',
          },
          {
            'id': 'engine_demo',
            'kind': 'engine',
            'model': 'Demo Engine',
            'description': '',
          },
        ],
      }));
      final store =
          await AiBenchmarkStore.open(dir.path, seedDir: seed.path);
      final byId = {for (final e in await store.list()) e.id: e.description};
      expect(byId['pagoda_demo'],
          'Interactive 3D voxel pagoda garden above the clouds, built by '
          'Demo 1.0 at extra-high reasoning effort.');
      expect(byId['engine_demo'],
          'Real-time cutaway V8 engine with moving pistons, cams and valves, '
          'built by Demo Engine.');

      final saved = await store.saveUpload(
        kind: 'keyboard',
        id: 'keyboard_demo',
        model: 'Demo Keys (Low)',
        vendor: '',
        description: ' — ',
        bytes: utf8.encode('<html><canvas></canvas></html>'),
      );
      expect(saved['description'],
          'Interactive 3D mechanical keyboard with assembly animation and '
          'sound, built by Demo Keys at low reasoning effort.');
      expect(AiBenchmarkStore.describe('pagoda', 'X', 'Hand-written'),
          'Hand-written');
    });

    test('advertises the generic tile artwork', () async {
      final store =
          await AiBenchmarkStore.open(dir.path, seedDir: seed.path);
      expect(await store.fallbackPreviews(), {'pagoda': 'pagoda-preview.png'});
    });

    test('reads scenes, previews and fallbacks', () async {
      final store =
          await AiBenchmarkStore.open(dir.path, seedDir: seed.path);
      final scene = (await store.readScene('pagoda_demo'))!;
      expect(utf8.decode(scene.bytes), '<html>demo</html>');
      expect(scene.etag, isNotEmpty);

      final preview = (await store.readPreview('pagoda_demo'))!;
      expect(preview.bytes, [1, 2, 3, 4]);

      expect(await store.readPreview('engine_demo'), isNull);
      expect(await store.readScene('pagoda_missing'), isNull);
      expect(await store.readScene('../ai_models'), isNull);
      expect(await store.readScene('pagoda_demo;rm'), isNull);

      final fallback = (await store.readFallback('pagoda-preview.png'))!;
      expect(fallback.bytes, [9, 9, 9]);
      expect(await store.readFallback('pagoda_demo.png'), isNotNull);
      expect(await store.readFallback('../../secret.txt'), isNull);
      expect(await store.readFallback('absent.png'), isNull);
    });

    test('a data-directory file overrides the seed', () async {
      final store =
          await AiBenchmarkStore.open(dir.path, seedDir: seed.path);
      await File('${dir.path}/ai_benchmarks/engine_demo.html')
          .writeAsString('<html>override</html>');
      final scene = (await store.readScene('engine_demo'))!;
      expect(utf8.decode(scene.bytes), '<html>override</html>');
    });

    test('a scene missing from the roster still shows up', () async {
      await File('${seed.path}/scenes/pagoda_extra.html')
          .writeAsString('<html>extra</html>');
      final store =
          await AiBenchmarkStore.open(dir.path, seedDir: seed.path);
      final ids = [for (final e in await store.list()) e.id];
      expect(ids, contains('pagoda_extra'));
    });

    test('the template file is never a benchmark', () async {
      await File('${seed.path}/scenes/pagoda.html')
          .writeAsString('<html>template</html>');
      final store =
          await AiBenchmarkStore.open(dir.path, seedDir: seed.path);
      final ids = [for (final e in await store.list()) e.id];
      expect(ids, isNot(contains('pagoda')));
      expect(await store.readScene('pagoda'), isNull);
    });

    test('manifest carries hashes and a stable etag', () async {
      final store =
          await AiBenchmarkStore.open(dir.path, seedDir: seed.path);
      final first = await store.manifest();
      final second = await store.manifest();
      expect(first.etag, second.etag);
      final decoded = first.json;
      expect(decoded['fallbackPreviews'], {'pagoda': 'pagoda-preview.png'});
      final benchmarks = decoded['benchmarks'] as List;
      expect(benchmarks.length, 2);
      expect(benchmarks.first['sha256'], isNotEmpty);
      expect(benchmarks.first['sizeBytes'], greaterThan(0));
      expect(benchmarks.first['previewSha256'], isNotEmpty);
      final previewHashes = decoded['previewHashes'] as Map;
      expect(previewHashes['pagoda_demo'],
          (decoded['benchmarks'] as List).first['previewSha256']);
      expect(previewHashes, isNot(contains('engine_demo')));
      final fallbackHashes = decoded['fallbackHashes'] as Map;
      expect(fallbackHashes['pagoda-preview.png'], isNotEmpty);
    });

    test('works with no seed at all', () async {
      final store = await AiBenchmarkStore.open(dir.path);
      expect(await store.list(), isEmpty);
      expect((await store.manifest()).json['benchmarks'], isEmpty);
    });
  });

  group('ai-benchmarks endpoints', () {
    late Directory dir;
    late Directory seed;
    late Store store;
    late Handler handler;

    Future<Handler> buildHandler() async {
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
        await AiBenchmarkStore.open(dir.path, seedDir: seed.path),
      ).handler;
    }

    Future<String> seedApprovedUser() async {
      const token = 'test-bearer-token-0123456789';
      final filler = base64Encode(List.filled(32, 1));
      final user = StoredUser(
        id: 'u1',
        email: 'alice@example.com',
        authHash: filler,
        authSalt: filler,
        kdfSalt: base64Encode(List.filled(16, 2)),
        kdfIterations: 200000,
        quotaBytes: 1024,
        createdAtMs: DateTime.now().millisecondsSinceEpoch,
      );
      store.usersById[user.id] = user;
      store.userIdByEmail[user.email] = user.id;
      // Sessions persist to sqlite with a foreign key onto the users table, so
      // the user row has to exist there too — not just in the in-memory maps.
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
      dir = await Directory.systemTemp.createTemp('luma_bench_api_test');
      seed = await Directory.systemTemp.createTemp('luma_bench_api_seed');
      await Directory('${seed.path}/scenes').create(recursive: true);
      await Directory('${seed.path}/previews').create(recursive: true);
      await File('${seed.path}/manifest.json').writeAsString(jsonEncode({
        'fallbackPreviews': {'pagoda': 'pagoda-preview.png'},
        'benchmarks': [
          {
            'id': 'pagoda_demo',
            'kind': 'pagoda',
            'model': 'Demo 1.0',
            'description': 'A demo scene',
          },
        ],
      }));
      await File('${seed.path}/scenes/pagoda_demo.html')
          .writeAsString('<html>demo</html>');
      await File('${seed.path}/previews/pagoda_demo.png')
          .writeAsBytes([1, 2, 3, 4]);
      await File('${seed.path}/previews/pagoda-preview.png')
          .writeAsBytes([9, 9, 9]);
      store = await Store.open(dir.path);
      handler = await buildHandler();
    });

    tearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
      if (await seed.exists()) await seed.delete(recursive: true);
    });

    Future<Response> get(String path,
        {String? token, Map<String, String>? headers}) async {
      return handler(Request(
        'GET',
        Uri.parse('http://localhost$path'),
        headers: {
          if (token != null) 'Authorization': 'Bearer $token',
          ...?headers,
        },
      ));
    }

    test('refuses every route without a bearer token', () async {
      for (final path in [
        '/api/v1/ai-benchmarks',
        '/api/v1/ai-benchmarks/decider',
        '/api/v1/ai-benchmarks/decider-support',
        '/api/v1/ai-benchmarks/airline-matches',
        '/api/v1/ai-benchmarks/airline-matches/x/report',
        '/api/v1/ai-benchmarks/tts',
        '/api/v1/ai-benchmarks/tts/audio/a/poem_male',
        '/api/v1/ai-benchmarks/scene/pagoda_demo',
        '/api/v1/ai-benchmarks/preview/pagoda_demo',
        '/api/v1/ai-benchmarks/fallback/pagoda-preview.png',
      ]) {
        expect((await get(path)).statusCode, 401, reason: path);
      }
    });

    test('decider results: latest current-suite run per model, no keys',
        () async {
      final token = await seedApprovedUser();
      final current = deciderSuiteHash(kStarterDeciderSuite);
      DeciderRun run(String id, String model, bool right,
              {String? suite, String status = 'done'}) =>
          DeciderRun(
            id: id,
            provider: DeciderProvider.openrouter,
            model: model,
            ownKey: true,
            keyHint: 'sk-or-v1-…abcd',
            startedAtMs: 1,
            total: 1,
            chance: 20,
            suite: suite ?? current,
            status: status,
            results: [
              DeciderCaseResult(
                  id: 'c',
                  skill: 'dates',
                  policy: 'harbor',
                  right: right,
                  pTrue: right ? 0.9 : 0.1,
                  expected: 'BAN',
                  got: 'BAN',
                  ms: 10,
                  inputTokens: 1000,
                  costUsd: 0.00002),
            ],
          );
      // Oldest first, as the store keeps them: "b" is the newer run.
      await File('${dir.path}/decider_tests.json').writeAsString(jsonEncode({
        'runs': [
          run('a', 'perplexity/pplx-decider-v1.2', false).toJson(),
          run('b', 'perplexity/pplx-decider-v1.2', true).toJson(),
          run('c', 'respan/span-02', true, suite: 'oldsuite').toJson(),
          run('d', 'typesafe/jev-1.14', true, status: 'stopped').toJson(),
        ],
      }));
      final response =
          await get('/api/v1/ai-benchmarks/decider', token: token);
      expect(response.statusCode, 200);
      final body = await response.readAsString();
      expect(body, isNot(contains('sk-or')));
      final decoded = jsonDecode(body) as Map<String, dynamic>;
      final models = decoded['models'] as List;
      expect(models, hasLength(1));
      expect(models.single['model'], 'perplexity/pplx-decider-v1.2');
      expect(models.single['accuracy'], 100);
      expect(models.single['costPer1k'], closeTo(0.02, 1e-9));
      expect(decoded['cases'], greaterThan(0));
      expect(decoded['hidden'], {'otherSuite': 1, 'unfinished': 1});
    });

    test('tts results: latest current-scripts run per model, clips play',
        () async {
      final token = await seedApprovedUser();
      TtsRun run(String id, String model,
              {String? scripts, String status = 'done'}) =>
          TtsRun(
            id: id,
            model: model,
            femaleVoice: 'Kore',
            maleVoice: 'Charon',
            startedAtMs: 1,
            scripts: scripts ?? kTtsScriptHash,
            ownKey: true,
            keyHint: 'sk-or-v1-…abcd',
            status: status,
            clips: [
              TtsClip(
                  test: 'poem_male',
                  voice: 'Charon',
                  format: 'mp3',
                  bytes: 3,
                  ms: 1200,
                  costUsd: 0.004),
            ],
          );
      await File('${dir.path}/tts_tests.json').writeAsString(jsonEncode({
        'runs': [
          run('a', 'google/gemini-3.1-flash-tts-preview').toJson(),
          run('b', 'google/gemini-3.1-flash-tts-preview').toJson(),
          run('c', 'elevenlabs/eleven-v3', scripts: 'oldtext').toJson(),
          run('d', 'x-ai/grok-voice-tts-1.0', status: 'failed').toJson(),
        ],
      }));
      await Directory('${dir.path}/tts_runs/b').create(recursive: true);
      await File('${dir.path}/tts_runs/b/poem_male.mp3')
          .writeAsBytes([1, 2, 3]);

      final response = await get('/api/v1/ai-benchmarks/tts', token: token);
      expect(response.statusCode, 200);
      final body = await response.readAsString();
      expect(body, isNot(contains('sk-or')));
      final decoded = jsonDecode(body) as Map<String, dynamic>;
      final models = decoded['models'] as List;
      expect(models, hasLength(1));
      expect(models.single['runId'], 'b');
      expect(models.single['costUsd'], closeTo(0.004, 1e-9));
      expect(models.single['totalMs'], 1200);
      expect((decoded['tests'] as List), hasLength(kTtsTests.length));
      expect(decoded['hidden'], {'otherScripts': 1});

      final audio = await get('/api/v1/ai-benchmarks/tts/audio/b/poem_male',
          token: token);
      expect(audio.statusCode, 200);
      expect(audio.headers['content-type'], 'audio/mpeg');
      expect(await audio.read().expand((c) => c).toList(), [1, 2, 3]);
      expect(
          (await get('/api/v1/ai-benchmarks/tts/audio/b/speech_male',
                  token: token))
              .statusCode,
          404);
    });

    test('manifest lists scenes with hashes', () async {
      final token = await seedApprovedUser();
      final response = await get('/api/v1/ai-benchmarks', token: token);
      expect(response.statusCode, 200);
      expect(response.headers['content-type'], contains('application/json'));
      final etag = response.headers['etag'];
      expect(etag, isNotNull);
      final decoded =
          jsonDecode(await response.readAsString()) as Map<String, dynamic>;
      expect((decoded['benchmarks'] as List).length, 1);
      expect((decoded['benchmarks'] as List).first['id'], 'pagoda_demo');

      final notModified = await get('/api/v1/ai-benchmarks',
          token: token, headers: {'If-None-Match': etag!});
      expect(notModified.statusCode, 304);
    });

    test('serves archived Weapon Skin recipes in the current CS2 viewer',
        () async {
      final token = await seedApprovedUser();
      final assets = await Directory('${seed.path}/weapon_skin').create();
      await Directory('${assets.path}/weapons').create();
      for (final name in [
        'viewer.html',
        'awp.glb',
        'workshop_mesh.js',
        'weapons/awp.js',
      ]) {
        await File('benchmarks/weapon_skin/$name').copy('${assets.path}/$name');
      }
      const id = 'weapon_skin_archived';
      const path = '/api/v1/ai-benchmarks/scene/$id';
      final stored = File('${seed.path}/scenes/$id.html');
      const archived = '''
<!doctype html><html><body><canvas></canvas>
<script type="application/json" id="weapon-skin">
{"name":"Archived skin","materials":{"stock":{"color":"#283456"}}}
</script><script>window.archivedViewer = true;</script>
</body></html>
''';
      await stored.writeAsString(archived);
      final stat = await stored.stat();
      final originalEtag = '"${stat.size}-${stat.modified.millisecondsSinceEpoch}"';
      final response = await get(path,
          token: token, headers: {'If-None-Match': originalEtag});
      expect(response.statusCode, 200);
      final html = await response.readAsString();
      expect(html, contains('id="workshop-file"'));
      expect(html, contains('Archived skin'));
      expect(html, contains('#283456'));
      expect(html, isNot(contains('archivedViewer')));
      expect(await stored.readAsString(), archived);

      final manifest = await get('/api/v1/ai-benchmarks', token: token);
      final roster = jsonDecode(await manifest.readAsString())['benchmarks']
          as List<dynamic>;
      final entry = roster.singleWhere((entry) => entry['id'] == id);
      final bytes = utf8.encode(html);
      expect(entry['sizeBytes'], bytes.length);
      expect(entry['sha256'], sha256.convert(bytes).toString());
      expect(
          (await get(path,
                  token: token,
                  headers: {'If-None-Match': response.headers['etag']!}))
              .statusCode,
          304);
    });

    test('serves scenes, previews and fallback art', () async {
      final token = await seedApprovedUser();

      final scene =
          await get('/api/v1/ai-benchmarks/scene/pagoda_demo', token: token);
      expect(scene.statusCode, 200);
      expect(scene.headers['content-type'], contains('text/html'));
      expect(await scene.readAsString(), '<html>demo</html>');

      final preview =
          await get('/api/v1/ai-benchmarks/preview/pagoda_demo', token: token);
      expect(preview.statusCode, 200);
      expect(preview.headers['content-type'], 'image/png');

      final fallback = await get(
          '/api/v1/ai-benchmarks/fallback/pagoda-preview.png',
          token: token);
      expect(fallback.statusCode, 200);
      expect(fallback.headers['content-type'], 'image/png');
    });

    test('unknown scenes, previews and art 404', () async {
      final token = await seedApprovedUser();
      expect(
          (await get('/api/v1/ai-benchmarks/scene/pagoda_nope', token: token))
              .statusCode,
          404);
      expect(
          (await get('/api/v1/ai-benchmarks/scene/pagoda_demo!',
                  token: token))
              .statusCode,
          400);
      expect(
          (await get('/api/v1/ai-benchmarks/preview/pagoda_nope', token: token))
              .statusCode,
          404);
      expect(
          (await get('/api/v1/ai-benchmarks/fallback/nope.png', token: token))
              .statusCode,
          404);
      expect(
          (await get('/api/v1/ai-benchmarks/fallback/../x.png', token: token))
              .statusCode,
          404);
    });
  });
}
