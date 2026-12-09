import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:luma_sync_server/ai_benchmark_store.dart';
import 'package:luma_sync_server/ai_model_catalog.dart';
import 'package:luma_sync_server/ai_price_guard.dart';
import 'package:luma_sync_server/ai_usage_store.dart';
import 'package:luma_sync_server/api.dart';
import 'package:luma_sync_server/chat_store.dart';
import 'package:luma_sync_server/family_store.dart';
import 'package:luma_sync_server/mail.dart';
import 'package:luma_sync_server/recipe_store.dart';
import 'package:luma_sync_server/subway_store.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

import 'benchmark_repair_test.dart' show RepairAccounts, RepairRenderer;

const _editPath = '/admin/benchmarks/edit';
const _sceneId = 'pagoda_reported';
const _otherId = 'pagoda_other';
const _adminKey = 'test-admin-key';
const _model = 'google/gemini-2.5-flash';
const _prompt = 'Fix the capitalization in the scene title.';
const _oldTitle = 'Mist GARDEN';
const _newTitle = 'Mist Garden';
const _original = '''<!doctype html>
<html><head><title>$_oldTitle</title></head>
<body><main><canvas aria-label="A small garden above the clouds"></canvas></main>
<script>const scene = document.querySelector('canvas').getContext('2d');</script>
</body></html>''';

void main() {
  late Directory dir;
  late Api api;
  late AiBenchmarkStore scenes;
  late RepairRenderer renderer;
  late List<Map<String, dynamic>> calls;
  late String reply;
  String? firstReply;
  Completer<void>? releaseModel;
  final edited = _original.replaceFirst(_oldTitle, _newTitle);

  Future<Response> send(String method, String path,
          {Object? body,
          bool admin = true,
          String origin = 'http://localhost'}) async =>
      api.handler(Request(method, Uri.parse('http://localhost$path'),
          headers: {
            'host': 'localhost',
            'origin': origin,
            if (admin) 'x-admin-key': _adminKey,
            if (body != null) 'content-type': 'application/json',
          },
          body: body == null ? null : jsonEncode(body)));

  Future<Map<String, dynamic>> json(String method, String path,
      {Object? body,
      int expected = 200,
      String origin = 'http://localhost'}) async {
    final response = await send(method, path, body: body, origin: origin);
    final raw = await response.readAsString();
    expect(response.statusCode, expected, reason: raw);
    return jsonDecode(raw) as Map<String, dynamic>;
  }

  Future<void> putScene(String id, String html,
          {String model = 'Original model'}) =>
      scenes.saveUpload(
          kind: 'pagoda',
          id: id,
          model: model,
          vendor: 'openai',
          description: 'Original description',
          bytes: utf8.encode(html));

  Future<String> storedScene([AiBenchmarkStore? store]) async =>
      utf8.decode((await (store ?? scenes).storedScene(_sceneId))!.bytes);

  Future<Map<String, dynamic>> startEdit() async =>
      (await json('POST', _editPath,
          body: {
            'sceneId': _sceneId,
            'upstream': 'openrouter',
            'model': _model,
            'effort': 'low',
            'prompt': _prompt,
          },
          expected: 202))['job'] as Map<String, dynamic>;

  Future<Map<String, dynamic>> waitForResult(String id) async {
    for (var n = 0; n < 100; n++) {
      final listing = await json('GET', _editPath);
      final jobs = (listing['jobs'] as List).cast<Map<String, dynamic>>();
      final job = jobs.singleWhere((job) => job['id'] == id);
      if (job['state'] != 'running') return job;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    fail('The edit job did not finish.');
  }

  Future<String> preview(String path) async {
    final response = await send('GET', path);
    expect(response.statusCode, 200);
    expect(response.headers['content-type'], startsWith('text/html'));
    expect(response.headers['content-security-policy'], contains('sandbox'));
    expect(response.headers['content-security-policy'],
        isNot(contains('allow-same-origin')));
    return response.readAsString();
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('luma_benchmark_edit_test');
    scenes = await AiBenchmarkStore.open(dir.path);
    await putScene(_sceneId, _original, model: 'Zeta original');
    await putScene(_otherId, _original, model: 'Alpha unreported');
    renderer = RepairRenderer(dataDir: dir.path);
    calls = [];
    firstReply = null;
    releaseModel = null;
    reply = jsonEncode({
      'edits': [
        {'before': _oldTitle, 'after': _newTitle},
      ],
    });
    final catalog = await AiModelCatalogStore.open(dir.path);
    await catalog.updatePrices([
      for (final (id, modality) in [
        (_model, 'text'),
        ('google/image', 'image')
      ])
        AiModel(
          id: id,
          slug: id,
          name: id,
          vendor: 'google',
          vendorName: 'Google',
          updatedAtMs: 1,
          outputModalities: [modality],
        ),
    ]);
    api = Api(
      RepairAccounts(),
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
        adminKey: _adminKey,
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
      catalog,
      scenes,
      previewRenders: renderer,
      benchmarkRepairPrice: (_) async => const AiPrice(1, 2),
      benchmarkRepairCall: (route, body, stream) async {
        calls.add(body);
        if (releaseModel case final release?) await release.future;
        stream.addLine('data: ${jsonEncode({
              'model': route.model,
              'choices': [
                {
                  'delta': {
                    'content': calls.length == 1 ? firstReply ?? reply : reply,
                  },
                  'finish_reason': 'stop',
                },
              ],
            })}');
        stream.addLine('data: [DONE]');
      },
    );
  });

  tearDown(() async {
    if (releaseModel case final release? when !release.isCompleted) {
      release.complete();
    }
    await dir.delete(recursive: true);
  });

  test('catalog places distinct reported scenes ahead of other scenes',
      () async {
    for (final (user, reason, note) in [
      ('user-1', 'broken', 'The title is mis-capitalized.'),
      ('user-2', 'other', 'Small typo.'),
    ]) {
      final (report, rejection) = await api.benchmarkReports.file(
        userId: user,
        email: '$user@example.com',
        kind: 'pagoda',
        contestant: _sceneId,
        model: 'Untrusted snapshot of model name',
        reason: reason,
        note: note,
      );
      expect(report, isNotNull);
      expect(rejection, isNull);
    }

    final catalog = await json('GET', '$_editPath/catalog');
    final entries = (catalog['entries'] as List).cast<Map<String, dynamic>>();
    expect(entries.map((entry) => entry['id']), [_sceneId, _otherId]);
    expect(entries.first, containsPair('model', 'Zeta original'));
    expect(entries.first, containsPair('editable', true));
    final reports =
        (entries.first['reports'] as List).cast<Map<String, dynamic>>();
    expect(reports.map((report) => report['reason']),
        unorderedEquals(['broken', 'other']));
    expect(reports.map((report) => report['note']),
        unorderedEquals(['The title is mis-capitalized.', 'Small typo.']));
    expect(entries.last['reports'], isEmpty);
    expect(catalog['keys'], [containsPair('upstream', 'openrouter')]);
    expect(catalog['efforts'], contains(containsPair('value', 'low')));
  });

  test('model picker lists text models on a configured key', () async {
    final response = await json('GET', '$_editPath/models?upstream=openrouter');
    expect(response['models'], contains(_model));
    expect(response['models'], isNot(contains('google/image')));
    await json('GET', '$_editPath/models?upstream=google', expected: 400);
  });

  test('candidate stays private until the operator explicitly keeps it',
      () async {
    final originalMetadata = await scenes.rosterEntry(_sceneId);
    expect(await preview('$_editPath/current/$_sceneId'), _original);

    releaseModel = Completer<void>();
    final started = await startEdit();
    final id = started['id'] as String;
    expect(started, containsPair('state', 'running'));
    expect(started, containsPair('sceneId', _sceneId));
    expect(await storedScene(), _original);
    releaseModel!.complete();

    final job = await waitForResult(id);
    expect(job['state'], 'ready', reason: '${job['detail']}');
    expect(calls, hasLength(1));
    expect(calls.single, containsPair('model', _model));
    expect(calls.single['max_tokens'], 65536);
    expect(calls.single['reasoning'], containsPair('effort', 'low'));
    final messages =
        (calls.single['messages'] as List).cast<Map<String, dynamic>>();
    final userMessage = messages.last['content'] as String;
    expect(userMessage, contains(_prompt));
    expect(userMessage, contains(_original));

    expect(await storedScene(), _original);
    expect(renderer.rendered, isEmpty);
    expect(await preview('$_editPath/$id/preview/original'), _original);
    expect(await preview('$_editPath/$id/preview/edited'), edited);
    final outsider =
        await send('GET', '$_editPath/$id/preview/edited', admin: false);
    expect(outsider.statusCode, 302);
    expect(outsider.headers['location'], '/admin/login');
    await json('POST', '$_editPath/$id/decide',
        body: {'keep': 'edited'},
        expected: 403,
        origin: 'https://other.example');
    expect(await storedScene(), _original);

    final decision =
        await json('POST', '$_editPath/$id/decide', body: {'keep': 'edited'});
    expect(decision['job']['state'], 'kept_edited');
    expect(await storedScene(await AiBenchmarkStore.open(dir.path)), edited);
    expect(await scenes.rosterEntry(_sceneId), originalMetadata);
    expect(renderer.rendered, [_sceneId]);
  });

  test('keeping the original leaves the live file and banner alone', () async {
    final id = (await startEdit())['id'] as String;
    final job = await waitForResult(id);
    expect(job['state'], 'ready', reason: '${job['detail']}');
    final before = await scenes.storedScene(_sceneId);

    final decision =
        await json('POST', '$_editPath/$id/decide', body: {'keep': 'original'});
    expect(decision['job']['state'], 'kept_original');
    expect(await storedScene(), _original);
    expect((await scenes.storedScene(_sceneId))!.modified, before!.modified);
    expect(renderer.rendered, isEmpty);
    expect(await json('POST', '$_editPath/$id/dismiss'),
        containsPair('dismissed', true));
    expect((await json('GET', _editPath))['jobs'], isEmpty);
  });

  test('an edit based on an older scene cannot overwrite the current version',
      () async {
    final id = (await startEdit())['id'] as String;
    final job = await waitForResult(id);
    expect(job['state'], 'ready', reason: '${job['detail']}');
    final newer = _original.replaceFirst(_oldTitle, 'Updated separately');
    await putScene(_sceneId, newer);

    await json('POST', '$_editPath/$id/decide',
        body: {'keep': 'edited'}, expected: 409);
    expect(await storedScene(), newer);
    expect(renderer.rendered, isEmpty);
  });

  test('still not fixed discards the edit and keeps the report open', () async {
    final (report, _) = await api.benchmarkReports.file(
      userId: 'user-1',
      email: 'user-1@example.com',
      kind: 'pagoda',
      contestant: _sceneId,
      model: 'Zeta original',
      reason: 'broken',
      note: 'The scene will not load.',
    );
    final id = (await startEdit())['id'] as String;
    final job = await waitForResult(id);
    expect(job['state'], 'ready', reason: '${job['detail']}');

    Future<Map<String, dynamic>> markUnfixed() =>
        json('POST', '$_editPath/$id/decide',
            body: {'keep': 'still_not_fixed'});

    final decision = await markUnfixed();
    expect(decision['job']['state'], 'still_not_fixed');
    expect(await markUnfixed(), decision);
    await json('POST', '$_editPath/$id/decide',
        body: {'keep': 'edited'}, expected: 409);
    expect(await storedScene(), _original);
    expect(renderer.rendered, isEmpty);
    expect(api.benchmarkReports.pending, [report]);

    final retryId = (await startEdit())['id'] as String;
    expect((await waitForResult(retryId))['state'], 'ready');
  });

  for (final (anchor, problem) in [
    ('Mist GARDEn', 'was not found'),
    ('canvas', 'matches more than once'),
  ]) {
    test('retries when the edit anchor $problem', () async {
      firstReply = jsonEncode({
        'edits': [
          {'before': anchor, 'after': _newTitle},
        ],
      });

      final id = (await startEdit())['id'] as String;
      final job = await waitForResult(id);
      expect(job['state'], 'ready', reason: '${job['detail']}');
      expect(calls, hasLength(2));
      expect(calls.last, containsPair('model', _model));
      expect(calls.last['reasoning'], containsPair('effort', 'low'));
      final messages = calls.last['messages'] as List;
      final retry = messages.last['content'] as String;
      final facts = jsonDecode(retry.split('\n').first);
      expect(facts['requestedEdit'], _prompt);
      expect(facts['previousPatchError'], contains(problem));
      expect(facts['rejectedBefore'], anchor);
      expect(retry, endsWith(_original));
      expect(await preview('$_editPath/$id/preview/edited'), edited);
      expect(await storedScene(), _original);
      expect(renderer.rendered, isEmpty);
    });
  }

  test('stops after one retry if the edit anchor still cannot be matched',
      () async {
    reply = jsonEncode({
      'edits': [
        {'before': 'canvas', 'after': 'garden'},
      ],
    });

    final id = (await startEdit())['id'] as String;
    final job = await waitForResult(id);
    expect(job['state'], 'failed');
    expect(job['detail'], contains('matches more than once'));
    expect(calls, hasLength(2));
    expect(await storedScene(), _original);
    expect(renderer.rendered, isEmpty);
  });

  test('a model reply that rewrites the scene cannot be applied', () async {
    reply = jsonEncode({
      'edits': [
        {'before': _original, 'after': '<html>Completely new scene</html>'},
      ],
    });
    final id = (await startEdit())['id'] as String;
    final job = await waitForResult(id);
    expect(job['state'], 'failed');
    expect(job['detail'], isNotEmpty);
    expect(await storedScene(), _original);
    expect(renderer.rendered, isEmpty);
  });
}
