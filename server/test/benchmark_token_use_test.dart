import 'dart:convert';
import 'dart:io';

import 'package:luma_sync_server/ai_benchmark_store.dart';
import 'package:luma_sync_server/benchmark_token_use.dart';
import 'package:test/test.dart';

void main() {
  const minute = 60 * 1000;
  const start = 1000 * minute;

  SavedBenchmarkRun run(String id, int at,
          {String model = 'openai/gpt-5.5', String tail = '.'}) =>
      (
        id: id,
        description: 'API · Generated from the admin dashboard: '
            'OpenRouter · $model$tail',
        savedAtMs: start + at * minute,
      );
  Map<String, Object?> call(int at, int input, int output, int cached,
          {String model = 'openai/gpt-5.5', String feature = 'Add benchmark'}) =>
      {
        'feature': feature,
        'upstream': 'OpenRouter',
        'model': model,
        'atMs': start + at * minute + 5000,
        'inputTokens': input,
        'outputTokens': output,
        'cacheReadTokens': cached,
      };

  test('input leaves out what came from the cache', () {
    expect(
        BenchmarkTokenUse.counted(input: 1000, output: 300, cached: 400)!
            .toJson(),
        {'input': 600, 'output': 300, 'cached': 400});
    expect(BenchmarkTokenUse.counted(input: 0, output: 0, cached: 0), isNull);
  });

  group('matchBenchmarkTokenUse', () {
    test('pairs each entry with the call logged right after it', () {
      final found = matchBenchmarkTokenUse([
        run('a', 0, tail: ' · high reasoning.'),
        run('b', 10),
        run('c', 10, model: 'z-ai/glm-5.2'),
      ], [
        call(10, 20, 2, 0),
        call(0, 10, 1, 4, model: 'openai/gpt-5.5-2026-04-23'),
        call(10, 30, 3, 0, model: 'z-ai/glm-5.2'),
        call(0, 999, 999, 0, feature: 'Assistant'),
      ]);
      expect(found.map((id, u) => MapEntry(id, (u.input, u.output, u.cached))),
          {'a': (6, 1, 4), 'b': (20, 2, 0), 'c': (30, 3, 0)});
    });

    test('leaves out what could be another run or only part of one', () {
      expect(matchBenchmarkTokenUse([run('a', 0), run('b', 1)], [call(1, 9, 9, 0)]),
          isEmpty);
      expect(matchBenchmarkTokenUse([run('a', 0)], [call(30, 9, 9, 0)]), isEmpty);
      expect(
          matchBenchmarkTokenUse([run('a', 5)], [call(0, 9, 9, 0), call(5, 9, 9, 0)]),
          isEmpty);
      expect(
          matchBenchmarkTokenUse(
              [run('a', 0, tail: ' · script fixed after an error.')],
              [call(0, 9, 9, 0)]),
          isEmpty);
    });
  });

  test('the store serves an entry\'s tokens and drops them with its scene',
      () async {
    final dir = await Directory.systemTemp.createTemp('token_use');
    addTearDown(() => dir.delete(recursive: true));
    final store = await AiBenchmarkStore.open(dir.path);
    const use = BenchmarkTokenUse(input: 5, output: 7, cached: 2);
    Future<void> save({
      bool scene = true,
      BenchmarkTokenUse? tokens,
      bool keep = false,
    }) =>
        store.saveUpload(
          kind: 'pagoda',
          id: 'pagoda_x',
          model: 'X',
          vendor: '',
          description: 'A test',
          bytes: scene
              ? utf8.encode('<!doctype html><html><body><canvas></canvas>'
                  '<script>1</script></body></html>')
              : null,
          tokenUse: tokens,
          keepTokenUse: keep,
        );
    Future<Object?> served() async =>
        ((await store.manifest()).json['benchmarks'] as List)
            .cast<Map>()
            .singleWhere((e) => e['id'] == 'pagoda_x')['tokenUse'];

    await save(tokens: use);
    expect(await served(), use.toJson());
    await save(scene: false);
    await save(keep: true);
    expect(await served(), use.toJson());
    await store.addTokenUses(
        {'pagoda_x': const BenchmarkTokenUse(input: 1, output: 1, cached: 0)});
    expect(await served(), use.toJson());
    await save();
    expect(await served(), isNull);
  });
}
