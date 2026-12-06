import 'dart:convert';
import 'dart:io';

import 'package:luma_sync_server/ai_benchmark_store.dart';
import 'package:luma_sync_server/benchmark_github.dart';
import 'package:luma_sync_server/benchmark_repo_sync.dart';
import 'package:test/test.dart';

/// An in-memory benchmarks repository behind the GitHub API calls the sync
/// makes.
class _FakeRepo {
  var head = 'c1';
  final files = <String, List<int>>{};
  var manifest = <Map<String, dynamic>>[];
  String? manifestText;
  final calls = <String>[];
  final _written = <String, String>{};
  List<dynamic> _tree = const [];
  final commitMessages = <String>[];

  String sha(String path) => BenchmarkRepoSync.gitBlobSha(files[path]!);

  /// A commit: [path] now holds [text], on a new head.
  void push(String path, String text) {
    files[path] = utf8.encode(text);
    head = 'c${calls.length}-${files.length}-${text.hashCode}';
  }

  BenchmarkGithubPublisher publisher() => BenchmarkGithubPublisher(
        environment: const {'LUMA_BENCHMARK_GITHUB_TOKEN': 'tok'},
        transport: (method, url, headers, body) async {
          final path = url.path
              .replaceFirst('/repos/Hyperlinkhyper1/Luma-App-Benchmarks', '');
          calls.add('$method $path');
          if (path == '/git/ref/heads/main') {
            return (
              status: 200,
              body: jsonEncode({
                'object': {'sha': head}
              })
            );
          }
          if (path == '/git/commits/$head') {
            return (
              status: 200,
              body: jsonEncode({
                'tree': {'sha': 'tree-$head'}
              })
            );
          }
          if (path == '/git/trees/tree-$head') {
            return (
              status: 200,
              body: jsonEncode({
                'truncated': false,
                'tree': [
                  for (final p in files.keys)
                    {'path': p, 'type': 'blob', 'sha': sha(p)},
                ],
              })
            );
          }
          if (path == '/contents/manifest.json') {
            return (
              status: 200,
              body: manifestText ?? jsonEncode({'benchmarks': manifest})
            );
          }
          if (path.startsWith('/git/blobs/')) {
            final want = path.substring('/git/blobs/'.length);
            final file = files.keys.firstWhere((p) => sha(p) == want);
            return (
              status: 200,
              body: jsonEncode(
                  {'content': base64Encode(files[file]!), 'encoding': 'base64'})
            );
          }
          final sent = body == null ? null : jsonDecode(body) as Map;
          if (method == 'POST' && path == '/git/blobs') {
            final sha = 'w${_written.length}';
            _written[sha] = sent!['encoding'] == 'base64'
                ? utf8.decode(base64Decode(sent['content'] as String))
                : sent['content'] as String;
            return (status: 201, body: jsonEncode({'sha': sha}));
          }
          if (method == 'POST' && path == '/git/trees') {
            _tree = sent!['tree'] as List;
            return (status: 201, body: jsonEncode({'sha': 't-new'}));
          }
          if (method == 'POST' && path == '/git/commits') {
            commitMessages.add(sent!['message'] as String);
            return (status: 201, body: jsonEncode({'sha': 'c-new'}));
          }
          if (method == 'PATCH' && path == '/git/refs/heads/main') {
            for (final e in _tree) {
              final text = _written[(e as Map)['sha']]!;
              if (e['path'] == 'manifest.json') {
                manifestText = text;
              } else {
                files[e['path'] as String] = utf8.encode(text);
              }
            }
            head = 'c${calls.length}-committed';
            return (status: 200, body: '{}');
          }
          return (status: 404, body: '{"message":"Not Found"}');
        },
      );
}

String page(String marker) =>
    '<!DOCTYPE html><html><body><canvas></canvas><script>$marker</script>'
    '</body></html>\n';

void main() {
  late Directory tmp;
  late String dataDir;
  late AiBenchmarkStore store;
  late _FakeRepo repo;
  late BenchmarkRepoSync sync;

  Future<void> upload(String id, String text) => store.saveUpload(
        kind: AiBenchmarkStore.kindOfId(id)!,
        id: id,
        model: 'Model $id',
        vendor: '',
        description: 'server stanza',
        bytes: utf8.encode(text),
      );

  Future<String?> served(String id) async {
    final scene = await store.storedScene(id);
    return scene == null ? null : utf8.decode(scene.bytes);
  }

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('repo_sync_test');
    dataDir = '${tmp.path}/data';
    final seedDir = '${tmp.path}/seed';
    await Directory('$seedDir/scenes').create(recursive: true);
    await File('$seedDir/manifest.json').writeAsString('{"benchmarks":[]}');
    store = await AiBenchmarkStore.open(dataDir, seedDir: seedDir);
    repo = _FakeRepo();
    sync = BenchmarkRepoSync(store, repo.publisher(), dataDir);
  });

  tearDown(() => tmp.delete(recursive: true));

  test('the first pull imports new scenes and keeps existing copies', () async {
    await upload('pagoda_server', page('server copy'));
    repo
      ..push('scenes/pagoda_server.html', page('repo copy'))
      ..push('scenes/pagoda_new.html', page('listed, not on the server'))
      ..manifest = [
        {'id': 'pagoda_new', 'kind': 'pagoda', 'model': 'New'}
      ];

    final result = await sync.pull();

    expect(result.error, isNull);
    expect(result.kept, ['pagoda_server']);
    expect(result.pulled, ['pagoda_new']);
    expect(await served('pagoda_server'), page('server copy'));
    expect(await served('pagoda_new'), page('listed, not on the server'));
  });

  test('a fix pushed after the baseline replaces the server copy', () async {
    await upload('pagoda_fixed', page('broken'));
    repo.push('scenes/pagoda_fixed.html', page('broken'));
    await sync.pull();

    repo.push('scenes/pagoda_fixed.html', page('fixed'));
    final result = await sync.pull();

    expect(result.error, isNull);
    expect(result.pulled, ['pagoda_fixed']);
    expect(await served('pagoda_fixed'), page('fixed'));
    final entry = await store.rosterEntry('pagoda_fixed');
    expect(entry?.model, 'Model pagoda_fixed');
    expect(entry?.description, 'server stanza');
  });

  test('a fix wins even when the server copy differed at the baseline',
      () async {
    await upload('pagoda_a', page('server'));
    repo.push('scenes/pagoda_a.html', page('v1'));
    await sync.pull();
    expect(await served('pagoda_a'), page('server'));

    repo.push('scenes/pagoda_a.html', page('v2'));
    final result = await sync.pull();

    expect(result.pulled, ['pagoda_a']);
    expect(await served('pagoda_a'), page('v2'));
  });

  test('a server edit is kept while the repository copy stays the same',
      () async {
    repo
      ..push('scenes/pagoda_a.html', page('v1'))
      ..push('scenes/pagoda_b.html', page('b1'));
    await upload('pagoda_a', page('v1'));
    await upload('pagoda_b', page('b1'));
    await sync.pull();

    await upload('pagoda_a', page('server edit, github commit failed'));
    repo.push('scenes/pagoda_b.html', page('b2'));
    final result = await sync.pull();

    expect(result.pulled, ['pagoda_b']);
    expect(await served('pagoda_a'), page('server edit, github commit failed'));
  });

  test('new scenes come over only once the manifest lists them', () async {
    repo.push('scenes/engine_new.html', page('new'));

    var result = await sync.pull();
    expect(result.pulled, isEmpty);
    expect(await served('engine_new'), isNull);
    expect(result.toJson()['unlisted'], ['engine_new']);

    final restarted = BenchmarkRepoSync(store, repo.publisher(), dataDir);
    result = await restarted.pull();
    expect(result.upToDate, isTrue);
    expect(result.toJson()['unlisted'], ['engine_new']);

    repo
      ..manifest = [
        {
          'id': 'engine_new',
          'kind': 'engine',
          'model': 'New Model (Low)',
          'vendor': 'anthropic',
          'description': 'From the repo.',
        }
      ]
      ..head = 'manifest-commit';
    result = await restarted.pull();

    expect(result.pulled, ['engine_new']);
    expect(result.toJson()['unlisted'], isEmpty);
    expect(await served('engine_new'), page('new'));
    expect((await store.editableEntries()).single['id'], 'engine_new');
    final entry = await store.rosterEntry('engine_new');
    expect(entry?.model, 'New Model (Low)');
    expect(entry?.vendor, 'anthropic');
  });

  test('an unchanged head costs one request', () async {
    repo.push('scenes/pagoda_a.html', page('v1'));
    await sync.pull();
    repo.calls.clear();

    final result = await sync.pull();

    expect(result.upToDate, isTrue);
    expect(repo.calls, ['GET /git/ref/heads/main']);
  });

  test('a malformed manifest fails the pull and leaves the head retryable',
      () async {
    repo
      ..push('scenes/engine_new.html', page('new'))
      ..manifestText = '{';

    final failed = await sync.pull();
    expect(failed.error, contains('manifest.json'));
    expect(await store.editableEntries(), isEmpty);

    repo
      ..manifestText = null
      ..manifest = [
        {'id': 'engine_new', 'kind': 'engine', 'model': 'New Model'}
      ];
    final retried = await sync.pull();
    expect(retried.pulled, ['engine_new']);
    expect((await store.editableEntries()).single['model'], 'New Model');
  });

  test('the baseline survives a restart', () async {
    await upload('pagoda_a', page('server'));
    repo.push('scenes/pagoda_a.html', page('v1'));
    await sync.pull();

    repo.push('scenes/pagoda_a.html', page('v2'));
    final restarted = BenchmarkRepoSync(store, repo.publisher(), dataDir);
    final result = await restarted.pull();

    expect(result.pulled, ['pagoda_a']);
  });

  test('the same page wrapped in prose is not rewritten', () async {
    await upload('pagoda_a', page('same'));
    repo.push('scenes/pagoda_a.html', page('same'));
    await sync.pull();
    final before = (await store.storedScene('pagoda_a'))!.modified;

    repo.push('scenes/pagoda_a.html', 'Here is the page:\n${page('same')}');
    final result = await sync.pull();

    expect(result.pulled, isEmpty);
    expect((await store.storedScene('pagoda_a'))!.modified, before);
  });

  test('an operator file is never replaced', () async {
    await File('$dataDir/${AiBenchmarkStore.dirName}/pagoda_hand.html')
        .writeAsString(page('operator'));
    repo.push('scenes/pagoda_hand.html', page('repo'));
    await sync.pull();

    repo.push('scenes/pagoda_hand.html', page('repo 2'));
    final result = await sync.pull();

    expect(result.kept, ['pagoda_hand']);
    expect(await served('pagoda_hand'), page('operator'));
  });

  test('a refused scene is reported and not retried', () async {
    await upload('pagoda_a', page('ok'));
    repo.push('scenes/pagoda_a.html', page('ok'));
    await sync.pull();

    repo.push('scenes/pagoda_a.html', '<html>no drawing at all</html>');
    var result = await sync.pull();
    expect(result.failed.keys, ['pagoda_a']);
    expect(await served('pagoda_a'), page('ok'));

    repo.push('scenes/pagoda_b.html', page('b'));
    result = await sync.pull();
    expect(result.failed, isEmpty);
  });

  test('a GitHub failure is reported, not thrown', () async {
    final broken = BenchmarkRepoSync(
      store,
      BenchmarkGithubPublisher(
        environment: const {'LUMA_BENCHMARK_GITHUB_TOKEN': 'tok'},
        transport: (method, url, headers, body) async =>
            (status: 401, body: '{"message":"Bad credentials"}'),
      ),
      dataDir,
    );

    final result = await broken.pull();

    expect(result.error, contains('401'));
  });

  group('add to manifest', () {
    List<dynamic> listed() =>
        (jsonDecode(repo.manifestText!) as Map)['benchmarks'] as List;

    test('lists waiting scenes in one commit and the next pull brings them',
        () async {
      repo
        ..push('scenes/lego_scene_gpt_61_terra_low.html', page('lego'))
        ..push('scenes/engine_gpt_61_terra_low.html', page('engine'))
        ..manifest = [
          {
            'id': 'pagoda_gpt_61_terra_ultra',
            'kind': 'pagoda',
            'model': 'GPT 6.1 Terra (Ultra)',
            'vendor': 'openai',
          }
        ];
      final before = await sync.pull();
      expect(before.unlisted, hasLength(2));

      final result = await sync.addToManifest(before.unlisted);

      expect(result.added, unorderedEquals(before.unlisted));
      expect(result.commitUrl, contains('/commit/c-new'));
      expect(repo.commitMessages, [
        'benchmarks: list 2 scenes in manifest.json from the admin '
            'dashboard [skip ci]'
      ]);
      final lego = listed()
          .firstWhere((e) => e['id'] == 'lego_scene_gpt_61_terra_low') as Map;
      expect(lego['model'], 'GPT 6.1 Terra (Low)');
      expect(lego['vendor'], 'openai');
      expect(lego['kind'], 'lego_scene');
      expect(lego['description'], contains('at low reasoning effort'));

      final after = await sync.pullFresh();
      expect(after.pulled, unorderedEquals(before.unlisted));
      expect(after.unlisted, isEmpty);
      expect(await served('lego_scene_gpt_61_terra_low'), page('lego'));
      expect((await store.rosterEntry('lego_scene_gpt_61_terra_low'))?.model,
          'GPT 6.1 Terra (Low)');
    });

    test('prefers the Claude run entry, else names the model from the id',
        () async {
      repo
        ..push('scenes/keyboard_opus_55_ultra.html', page('kb'))
        ..push(
            '_claude_runs/entries/keyboard_opus_55_ultra.json',
            jsonEncode({
              'id': 'keyboard_opus_55_ultra',
              'kind': 'keyboard',
              'model': 'Opus 5.5 (Ultra)',
              'vendor': 'anthropic',
              'description': 'From a Claude thread.',
            }))
        ..push('scenes/galaxy_mystery_9_xhigh.html', page('g'));

      final result = await sync
          .addToManifest(['keyboard_opus_55_ultra', 'galaxy_mystery_9_xhigh']);

      expect(result.added, hasLength(2));
      final byId = {for (final e in listed().cast<Map>()) e['id']: e};
      expect(byId['keyboard_opus_55_ultra']!['model'], 'Opus 5.5 (Ultra)');
      expect(byId['keyboard_opus_55_ultra']!['vendor'], 'anthropic');
      expect(byId['keyboard_opus_55_ultra']!['description'],
          'From a Claude thread.');
      expect(byId['galaxy_mystery_9_xhigh']!['model'], 'Mystery 9 (Xhigh)');
    });

    test('skips listed ids, missing files and non-benchmark ids', () async {
      repo
        ..push('scenes/pagoda_done.html', page('p'))
        ..manifest = [
          {'id': 'pagoda_done', 'kind': 'pagoda', 'model': 'Done'}
        ];

      final result =
          await sync.addToManifest(['pagoda_done', 'pagoda_gone', 'nonsense']);

      expect(result.added, isEmpty);
      expect(result.commitUrl, isNull);
      expect(result.skipped.keys,
          unorderedEquals(['pagoda_done', 'pagoda_gone', 'nonsense']));
      expect(repo.commitMessages, isEmpty);
    });
  });

  test('git blob ids match what GitHub reports', () {
    expect(BenchmarkRepoSync.gitBlobSha(utf8.encode('hello\n')),
        'ce013625030ba8dba906f756967f9e9ca394464a');
  });
}
