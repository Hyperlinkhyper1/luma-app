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

  test('git blob ids match what GitHub reports', () {
    expect(BenchmarkRepoSync.gitBlobSha(utf8.encode('hello\n')),
        'ce013625030ba8dba906f756967f9e9ca394464a');
  });
}
