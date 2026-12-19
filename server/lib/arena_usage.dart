import 'ai_usage_store.dart';
import 'arena_older_entries.dart';
import 'benchmark_cost.dart';
import 'benchmark_generate.dart';
import 'benchmark_prompts.dart';

/// What benchmark entries made on arena.ai probably used, for AI Usage.
/// Arena shows no token counts and bills nobody, so every figure here is an
/// estimate, and the rows say so in [kArenaUsageFeature].
const kArenaUsageFeature = 'arena.ai (estimated)';
const kArenaUsageUpstream = 'arena.ai';

/// What an Agent Mode run reads over all its turns. Arena doesn't say, so
/// this is the median of the four benchmark briefs run in Codex on
/// 2026-10-12 (2 to 82 turns each).
const kArenaAgentInput = (fresh: 88000, cached: 1250000);

/// Whether an entry came from arena.ai, going by its [description]. The
/// import writes it there; an older entry counts once it is added by hand.
bool isArenaEntry(String description) =>
    RegExp(r'\barena\.ai\b', caseSensitive: false).hasMatch(description);

/// The model id and time of each of [kArenaOlderEntries], by scene id.
final Map<String, ({String model, int atMs})> arenaOlderEntries = {
  for (final MapEntry(key: model, value: scenes) in kArenaOlderEntries.entries)
    for (final MapEntry(key: id, value: at) in scenes.entries)
      id: (model: model, atMs: DateTime.parse(at).millisecondsSinceEpoch),
};

String arenaUsageId(String sceneId) => 'arena:$sceneId';

final _effortSuffix = RegExp(r'\s*\(([^()]*)\)\s*$');

/// An entry's name without its reasoning level, and that level (or empty).
(String, String) arenaNameAndEffort(String model) {
  final m = _effortSuffix.firstMatch(model);
  final effort = m?.group(1)!.trim().toLowerCase() ?? '';
  return kBenchmarkEffortFactor.containsKey(effort)
      ? (model.substring(0, m!.start).trim(), effort)
      : (model.trim(), '');
}

/// [benchmarkModelKey] with its words sorted: "GPT Astra 6.3" and
/// `openai/gpt-6.3-astra` are one model.
String arenaLooseKey(String name) =>
    (benchmarkModelKey(name).split(' ')..sort()).join(' ');

/// The model id AI Usage prices and groups [name] by: the one among
/// [catalogIds], else one spelled like its maker's others.
String arenaModelId(String name, Iterable<String> catalogIds) {
  final ids = [
    for (final id in catalogIds)
      if (id.contains('/') && !id.contains(':')) id,
  ];
  final key = arenaLooseKey(name);
  for (final id in ids) {
    if (arenaLooseKey(id) == key) return id;
  }
  final words = benchmarkModelKey(name).split(' ');
  // OpenAI puts the version before the variant: gpt-6.3-astra.
  if (words.first == 'gpt') {
    final version = words.indexWhere((w) => RegExp(r'^\d').hasMatch(w));
    if (version > 1) words.insert(1, words.removeAt(version));
  }
  final slug = words.join('-');
  for (final id in ids) {
    if (benchmarkModelKey(id).split(' ').first == words.first) {
      return '${id.split('/').first}/$slug';
    }
  }
  return words.first == 'gpt' ? 'openai/$slug' : slug;
}

/// The estimated usage of one entry, or null for a test without a prompt.
/// [runs] are the server's own billed runs, which tell how much a model
/// writes. [modelId] is the model's id when it is known for sure.
AiCallUsage? arenaUsageEstimate({
  required String kind,
  required String model,
  required bool agent,
  required List<BenchmarkRunUsage> runs,
  required Iterable<String> catalogIds,
  String? modelId,
}) {
  if (!kBenchmarkPrompts.containsKey(kind)) return null;
  final (name, level) = arenaNameAndEffort(model);
  // "Qwen 3.7 (Max)" is the model Qwen3.7 Max, not a reasoning level.
  final effort =
      level == 'max' && (modelId ?? '').contains('-max') ? '' : level;
  final key = arenaLooseKey(modelId ?? name);
  double? factor;
  for (final e in benchmarkModelFactors(runs).entries) {
    if (arenaLooseKey(e.key) == key) factor = e.value;
  }
  final prompt =
      (benchmarkPromptFor(kind).length / kBenchmarkPromptCharsPerToken).round();
  return AiCallUsage(
    inputTokens: agent
        ? prompt + kArenaAgentInput.fresh + kArenaAgentInput.cached
        : prompt,
    cacheReadTokens: agent ? kArenaAgentInput.cached : 0,
    outputTokens: estimateBenchmarkOutputTokens(
        typical: benchmarkTypicalOutput(kind, runs),
        effort: effort,
        factor: factor),
    model: modelId ?? arenaModelId(name, catalogIds),
  );
}
