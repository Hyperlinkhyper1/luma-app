import 'arena_browser.dart';
import 'arena_usage.dart';
import 'benchmark_prompts.dart';

/// One test on the arena.ai screen's list of what a model still needs.
/// [levels] are the reasoning levels it has an entry at, '' for an entry that
/// shows none; [done] is whether the level asked about is one of them.
typedef ArenaTodo = ({
  String kind,
  String label,
  bool done,
  Set<String> levels,
});

/// Every test arena.ai can produce, and whether [model] has it at [effort].
/// Any entry counts, however it was made, and names match loosely:
/// `gpt-6.3-astra` is "GPT Astra 6.3". A level in [model]'s own name is used
/// when [effort] is empty.
List<ArenaTodo> arenaTodo({
  required String model,
  required String effort,
  required Iterable<({String kind, String model})> entries,
}) {
  final (name, ownEffort) = arenaNameAndEffort(model);
  final level = _level(effort.isEmpty ? ownEffort : effort);
  final key = arenaLooseKey(name);
  final levels = <String, Set<String>>{};
  for (final e in entries) {
    final (entryName, entryEffort) = arenaNameAndEffort(e.model);
    if (arenaLooseKey(entryName) != key) continue;
    (levels[e.kind] ??= {}).add(_level(entryEffort));
  }
  return [
    for (final e in kBenchmarkPrompts.entries)
      if (arenaTakesKind(e.key))
        (
          kind: e.key,
          label: e.value.label,
          done: levels[e.key]?.contains(level) ?? false,
          levels: levels[e.key] ?? const {},
        ),
  ];
}

String _level(String effort) => effort == 'none' ? '' : effort;

/// The models that have entries, once each and without a reasoning level,
/// for the screen's suggestions.
List<({String name, String vendor})> arenaKnownModels(
    Iterable<({String model, String vendor})> entries) {
  final byKey = <String, ({String name, String vendor})>{};
  for (final e in entries) {
    final (name, _) = arenaNameAndEffort(e.model);
    final key = arenaLooseKey(name);
    final known = byKey[key];
    if (known == null || (known.vendor.isEmpty && e.vendor.isNotEmpty)) {
      byKey[key] = (name: known?.name ?? name, vendor: e.vendor);
    }
  }
  return byKey.values.toList()
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
}
