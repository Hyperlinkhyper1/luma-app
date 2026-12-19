import 'dart:io';

import 'package:luma_sync_server/ai_usage_store.dart';
import 'package:luma_sync_server/arena_usage.dart';
import 'package:test/test.dart';

void main() {
  test('a name becomes the id AI Usage prices', () {
    const ids = ['openai/gpt-6-astra', 'z-ai/glm-5.3:free', 'z-ai/glm-5.3'];
    expect(arenaModelId('GPT Astra 6', ids), 'openai/gpt-6-astra');
    expect(arenaModelId('GPT Astra 6.3', ids), 'openai/gpt-6.3-astra');
    expect(arenaModelId('GPT 6.3 Astra', const []), 'openai/gpt-6.3-astra');
    expect(arenaModelId('GLM 5.3', ids), 'z-ai/glm-5.3');
    expect(arenaModelId('GLM 6', ids), 'z-ai/glm-6');
    expect(arenaModelId('Mystery 1', ids), 'mystery-1');
  });

  test('effort and the model set the output, Agent Mode the input', () {
    AiCallUsage estimate(String model, {bool agent = false}) =>
        arenaUsageEstimate(
            kind: 'pagoda',
            model: model,
            agent: agent,
            runs: const [],
            catalogIds: const [])!;
    final low = estimate('GPT 6.3 Astra (Low)');
    expect(low.outputTokens, 22500);
    expect(low.cacheReadTokens, 0);
    expect(estimate('GPT 6.3 Astra (Max)').outputTokens, greaterThan(22500));
    expect(estimate('GPT Luna 6 (Low)').outputTokens, lessThan(22500));
    final agent = estimate('GPT 6.3 Astra (Low)', agent: true);
    expect(agent.outputTokens, low.outputTokens);
    expect(agent.inputTokens - agent.cacheReadTokens,
        low.inputTokens + kArenaAgentInput.fresh);
    expect(
        arenaUsageEstimate(
            kind: 'nope',
            model: 'x',
            agent: false,
            runs: const [],
            catalogIds: const []),
        isNull);
  });

  test('the older entries have a maker, a test and a past date', () {
    expect(arenaOlderEntries, hasLength(67));
    expect(arenaOlderEntries, isNot(contains('pagoda_gpt_62_astra_low')));
    for (final e in arenaOlderEntries.values) {
      expect(e.model, contains('/'));
      expect(e.atMs, lessThan(DateTime.utc(2026, 12, 19).millisecondsSinceEpoch));
    }
    AiCallUsage max(String modelId) => arenaUsageEstimate(
        kind: 'pagoda',
        model: 'Any (Max)',
        agent: false,
        runs: const [],
        catalogIds: const [],
        modelId: modelId)!;
    expect(max('qwen/qwen3.7-max').model, 'qwen/qwen3.7-max');
    expect(max('qwen/qwen3.7-max').outputTokens,
        lessThan(max('x-ai/grok-4.7').outputTokens));
  });

  test('a row with an id is kept once, in order, past the row limit', () async {
    final dir = await Directory.systemTemp.createTemp('arena_usage');
    addTearDown(() => dir.delete(recursive: true));
    final now = DateTime.now().millisecondsSinceEpoch;
    File('${dir.path}/ai_calls.json').writeAsStringSync('{"u":[${[
      for (var i = 0; i < 5000; i++)
        '[${now - 5000 + i},"f","u","m",1,1,2,null,true,"r$i",0,null]',
    ].join(',')}]}');
    final usage = await AiUsageStore.open(dir.path);
    Future<void> add(int at) => usage.recordCall('u',
        feature: kArenaUsageFeature,
        upstream: kArenaUsageUpstream,
        model: 'm',
        usage: const AiCallUsage(outputTokens: 5),
        includeInUsage: true,
        atMs: at,
        id: 'arena:x');
    await add(now - 86400000);
    await add(now);
    await add(now - const Duration(days: 200).inMilliseconds);
    final calls = usage.usageCalls('u');
    expect(calls, hasLength(5000));
    expect(calls.first['id'], 'arena:x');
    expect(calls.first['atMs'], now - 86400000);
    expect(calls[1]['id'], 'r1');
  });
}
