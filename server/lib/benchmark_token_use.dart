import 'ai_usage_store.dart';

/// What making one benchmark entry used, retries included. [input] leaves out
/// [cached], the part of the prompts the provider read back from its cache, so
/// the three add up to everything the run was sent and wrote.
class BenchmarkTokenUse {
  const BenchmarkTokenUse({
    required this.input,
    required this.output,
    required this.cached,
    this.estimated = false,
  });

  /// From a total [input] that still counts the cached part, as providers
  /// report it. Null when nothing was reported.
  static BenchmarkTokenUse? counted({
    required int input,
    required int output,
    required int cached,
    bool estimated = false,
  }) {
    if (input <= 0 && output <= 0) return null;
    final read = cached.clamp(0, input < 0 ? 0 : input);
    return BenchmarkTokenUse(
      input: input - read,
      output: output,
      cached: read,
      estimated: estimated,
    );
  }

  static BenchmarkTokenUse? of(AiCallUsage usage, {bool estimated = false}) =>
      counted(
        input: usage.inputTokens,
        output: usage.outputTokens,
        cached: usage.cacheReadTokens,
        estimated: estimated,
      );

  BenchmarkTokenUse operator +(BenchmarkTokenUse other) => BenchmarkTokenUse(
        input: input + other.input,
        output: output + other.output,
        cached: cached + other.cached,
        estimated: estimated || other.estimated,
      );

  final int input;
  final int output;
  final int cached;

  /// Whether nobody reported the figures, as for an arena.ai entry.
  final bool estimated;

  Map<String, Object> toJson() => {
        'input': input,
        'output': output,
        'cached': cached,
        if (estimated) 'estimated': true,
      };

  static BenchmarkTokenUse? parse(Object? raw) {
    if (raw is! Map) return null;
    if ((raw['input'], raw['output'], raw['cached'])
        case (final int input, final int output, final int cached)) {
      return BenchmarkTokenUse(
        input: input,
        output: output,
        cached: cached,
        estimated: raw['estimated'] == true,
      );
    }
    return null;
  }
}

/// A saved entry to find the tokens of: its description and when it was saved.
typedef SavedBenchmarkRun = ({String id, String description, int savedAtMs});

final _generatedBy = RegExp(
    r'^(?:API · )?(?:Generated|Regenerated) from the admin dashboard: '
    r'(.+?) · (\S+?)(?: · .*| \(.*|\.)$');
final _severalRequests =
    RegExp(r'compact retry|script fixed after|written in \d+ requests');

String _modelKey(String upstream, String model) => '$upstream\n'
    '${model.toLowerCase().split('/').last.replaceFirst(RegExp(r':[a-z]+$'), '').replaceFirst(RegExp(r'-\d{4}-?\d{2}-?\d{2}$'), '')}';

/// Finds what entries from before token counts were kept with them used, in
/// the [calls] of AI Usage (`AiUsageStore.usageCalls`). A run logs its last
/// call right after saving its entry, and one model's runs wait for each
/// other. Anything that could belong to another run, or that is only part of
/// one, is left out: no figure is better than a wrong one.
Map<String, BenchmarkTokenUse> matchBenchmarkTokenUse(
    Iterable<SavedBenchmarkRun> runs, Iterable<Map<String, Object?>> calls) {
  const logsWithin = 5 * 60 * 1000;
  const longestRun = 2 * 60 * 60 * 1000;
  final runsOf = <String, List<SavedBenchmarkRun>>{};
  for (final run in runs) {
    final by = _generatedBy.firstMatch(run.description);
    if (by != null) (runsOf[_modelKey(by[1]!, by[2]!)] ??= []).add(run);
  }
  final callsOf = <String, List<Map<String, Object?>>>{};
  for (final call in calls) {
    if (call['feature'] != 'Add benchmark') continue;
    final key = _modelKey('${call['upstream']}', '${call['model']}');
    if (runsOf.containsKey(key)) (callsOf[key] ??= []).add(call);
  }
  final found = <String, BenchmarkTokenUse>{};
  for (final MapEntry(:key, value: own) in callsOf.entries) {
    own.sort((a, b) => (a['atMs'] as int).compareTo(b['atMs'] as int));
    var before = 0;
    var beforeSavedAnEntry = true;
    for (final call in own) {
      final at = call['atMs'] as int;
      final saved = [
        for (final run in runsOf[key]!)
          if (run.savedAtMs > before && run.savedAtMs <= at) run,
      ];
      final whole = beforeSavedAnEntry || at - before > longestRun;
      if (saved.length == 1 &&
          whole &&
          at - saved.single.savedAtMs <= logsWithin &&
          !_severalRequests.hasMatch(saved.single.description)) {
        int count(String name) => (call[name] as num?)?.toInt() ?? 0;
        final use = BenchmarkTokenUse.counted(
          input: count('inputTokens'),
          output: count('outputTokens'),
          cached: count('cacheReadTokens'),
        );
        if (use != null) found[saved.single.id] = use;
      }
      beforeSavedAnEntry = saved.isNotEmpty;
      before = at;
    }
  }
  return found;
}
