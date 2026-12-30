import 'dart:io';

import 'package:luma_sync_server/benchmark_cost.dart';
import 'package:luma_sync_server/benchmark_cost_seed.dart';
import 'package:luma_sync_server/benchmark_generate.dart';
import 'package:luma_sync_server/benchmark_prompts.dart';
import 'package:luma_sync_server/benchmark_run_log.dart';
import 'package:test/test.dart';

BenchmarkRunUsage run(String model, int output,
        {String kind = 'pagoda', String effort = 'low'}) =>
    (kind: kind, model: model, effort: effort, output: output);

void main() {
  final pagoda = benchmarkTypicalOutput('pagoda');

  test('every test has a measured output, bar the ones nobody has run', () {
    final missing = kBenchmarkPrompts.keys
        .where((k) => !kBenchmarkTypicalOutput.containsKey(k));
    expect(missing, [
      'transport_hub', 'night_drive_film', 'ascii_animations', 'robot_battles', //
      'airline_algorithm',
    ]);
    expect(kBenchmarkPrompts.keys, containsAll(kBenchmarkTypicalOutput.keys));
    expect(kBenchmarkPrompts.keys, containsAll(kBenchmarkExtraInput.keys));
    expect(kBenchmarkPrompts.keys, containsAll(kBenchmarkLoopInput.keys));
  });

  test('a higher level never reads cheaper, and never several times dearer',
      () {
    var last = 0;
    for (final e in ['none', 'minimal', 'low', 'medium', 'high', 'xhigh']) {
      final out = estimateBenchmarkOutputTokens(typical: pagoda, effort: e);
      expect(out, greaterThan(last), reason: e);
      last = out;
    }
    expect(
        last,
        lessThan(1.6 *
            estimateBenchmarkOutputTokens(typical: pagoda, effort: 'low')));
  });

  test("the model's default level is used, else medium", () {
    int out(String e, [String? byDefault]) => estimateBenchmarkOutputTokens(
        typical: pagoda, effort: e, defaultEffort: byDefault);
    expect(out(''), out('medium'));
    expect(out('', 'high'), out('high'));
  });

  test('a model that does not reason ignores the level', () {
    int out(String e, [double? factor]) => estimateBenchmarkOutputTokens(
        typical: pagoda, effort: e, reasons: false, factor: factor);
    expect(out('xhigh'), out('low'));
    expect(out('low'), lessThan(pagoda / 2));
    expect(out('low', 2), pagoda * 2);
  });

  test('the seed is keyed the way runs are looked up', () {
    for (final key in kBenchmarkModelSeed.keys) {
      expect(benchmarkModelKey(key), key);
    }
  });

  group('benchmarkModelFactors', () {
    test('one odd run does not set a model, a run of them does', () {
      double factor(int n) => benchmarkModelFactors(
          [for (var i = 0; i < n; i++) run('m', pagoda * 4)],
          seed: const {})['m']!;
      expect(factor(1), closeTo(2, .01));
      expect(factor(40), greaterThan(3.7));
    });

    test('new runs move a model off its seed', () {
      const seed = {'m': (0.5, 50)};
      expect(benchmarkModelFactors(const [], seed: seed)['m'],
          inInclusiveRange(0.5, 0.6));
      expect(
          benchmarkModelFactors([
            for (var i = 0; i < 40; i++) run('m', pagoda * 2),
          ], seed: seed)['m'],
          greaterThan(1.5));
    });

    test('a run counts against its own test and level', () {
      final f = benchmarkModelFactors([
        run('a', benchmarkTypicalOutput('weapon_skin'), kind: 'weapon_skin'),
        run('b', (pagoda * 1.4).round(), effort: 'xhigh'),
      ], seed: const {});
      expect(f['a'], closeTo(1, .01));
      expect(f['b'], closeTo(1, .01));
    });
  });

  test('a test outside the table learns from its own runs', () {
    expect(benchmarkTypicalOutput('robot_battles'),
        kBenchmarkDefaultOutputTokens);
    expect(
        benchmarkTypicalOutput('robot_battles', [
          for (final o in [4000, 5000, 90000])
            run('m', o, kind: 'robot_battles'),
        ]),
        5000);
  });

  test('the run log survives a restart and a broken file', () async {
    final dir = await Directory.systemTemp.createTemp('run_log');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/log.json';
    final log = BenchmarkRunLog(path);
    expect(await log.runs(), isEmpty);
    await Future.wait([for (var i = 1; i <= 5; i++) log.add(run('m$i', i))]);
    expect(await BenchmarkRunLog(path).runs(),
        [for (var i = 1; i <= 5; i++) run('m$i', i)]);
    await File(path).writeAsString('{oops');
    expect(await BenchmarkRunLog(path).runs(), isEmpty);
  });
}
