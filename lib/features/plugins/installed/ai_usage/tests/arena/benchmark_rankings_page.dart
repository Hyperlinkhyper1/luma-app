import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../../../../app/widgets.dart';
import '../../../../../../l10n/app_localizations.dart';
import '../../../../../../theme/luma_theme.dart';
import '../ai_benchmark.dart';
import '../ai_benchmark_scope.dart';
import '../engine_test_page.dart' show bundledEngineArenaBenchmarks;
import '../scene_test_page.dart' show sceneTestsOf;
import 'arena_leaderboard.dart';
import 'arena_source.dart';
import 'arena_votes.dart';

/// Every test kind whose arena votes feed into the combined benchmark ranking.
List<String> allArenaTestKinds(L t) => [
  'pagoda',
  'engine',
  'pc',
  'cathedral',
  'keyboard',
  'server_rack',
  'cruise_ship',
  for (final test in sceneTestsOf(t))
    if (!test.scored) test.kind,
];

/// Canonical key for unifying the same model across different benchmark tests.
String canonicalArenaModelKey(String model) =>
    model.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

/// Input for [combineArenaBoards], bundled so it can run through `compute`.
@immutable
class CombinedArenaInput {
  const CombinedArenaInput({
    required this.benchmarksByKind,
    required this.boardsByKind,
    this.bootstrap = 200,
  });

  final Map<String, List<AiBenchmark>> benchmarksByKind;
  final Map<String, ArenaBoard> boardsByKind;
  final int bootstrap;
}

/// Output of [combineArenaBoards]: one unified Bradley–Terry ranking across
/// every benchmark test, with synthetic per-model contestants for
/// [ArenaLeaderboard].
@immutable
class CombinedArenaResult {
  const CombinedArenaResult({
    required this.ranking,
    required this.contestants,
    required this.countedVotes,
    required this.myVotes,
    required this.testsWithVotes,
  });

  final ArenaRanking ranking;
  final Map<String, AiBenchmark> contestants;
  final int countedVotes;
  final int myVotes;
  final int testsWithVotes;
}

class _ModelAccumulator {
  _ModelAccumulator(this.model, this.vendor);

  String model;
  String vendor;
  int tokensSum = 0;
  int durationSum = 0;
  int statsCount = 0;

  void add(AiBenchmark b) {
    if (vendor.isEmpty && b.vendor.isNotEmpty) vendor = b.vendor;
    if (b.hasRunStats) {
      tokensSum += b.tokens;
      durationSum += b.durationSec;
      statsCount++;
    }
  }

  AiBenchmark toBenchmark(String key) => AiBenchmark(
    id: key,
    kind: 'overall',
    model: model,
    description: '',
    sizeBytes: 0,
    sha256: '',
    vendor: vendor,
    tokens: statsCount > 0 ? (tokensSum / statsCount).round() : 0,
    durationSec: statsCount > 0 ? (durationSum / statsCount).round() : 0,
  );
}

/// Pools non-hidden arena head-to-head votes from every benchmark test into a
/// single ranking by model name.
CombinedArenaResult combineArenaBoards(CombinedArenaInput input) {
  final models = <String, _ModelAccumulator>{};
  final combinedVotes = <ArenaVote>[];
  final activeKeys = <String>{};
  var myVotes = 0;
  var testsWithVotes = 0;

  for (final entry in input.boardsByKind.entries) {
    final kind = entry.key;
    final board = entry.value;
    final benchmarks = input.benchmarksByKind[kind] ?? const <AiBenchmark>[];
    final idToKey = <String, String>{};

    for (final b in benchmarks) {
      if (board.hidden.contains(b.id)) continue;
      final key = canonicalArenaModelKey(b.model);
      if (key.isEmpty) continue;
      idToKey[b.id] = key;
      final acc = models.putIfAbsent(
        key,
        () => _ModelAccumulator(b.model.trim(), b.vendor),
      );
      acc.add(b);
    }

    var kindCounted = 0;
    for (final v in board.all) {
      final left = idToKey[v.left];
      final right = idToKey[v.right];
      if (left == null || right == null || left == right) continue;
      combinedVotes.add(
        ArenaVote(left: left, right: right, outcome: v.outcome, at: v.at),
      );
      activeKeys
        ..add(left)
        ..add(right);
      kindCounted++;
    }
    if (kindCounted > 0) testsWithVotes++;

    for (final v in board.mine) {
      final left = idToKey[v.left];
      final right = idToKey[v.right];
      if (left != null && right != null && left != right) myVotes++;
    }
  }

  final activeList = activeKeys.toList();
  final ranking = rankArena(
    activeList,
    combinedVotes,
    bootstrap: input.bootstrap,
  );
  final contestants = <String, AiBenchmark>{
    for (final key in activeList) key: models[key]!.toBenchmark(key),
  };

  return CombinedArenaResult(
    ranking: ranking,
    contestants: contestants,
    countedVotes: ranking.votes,
    myVotes: myVotes,
    testsWithVotes: testsWithVotes,
  );
}

/// Combined leaderboard across all benchmark arenas: every test's votes count
/// towards one total model ranking.
class BenchmarkRankingsPage extends StatefulWidget {
  const BenchmarkRankingsPage({
    super.key,
    this.source,
    this.kinds,
  });

  final ArenaVoteSource? source;
  final List<String>? kinds;

  @override
  State<BenchmarkRankingsPage> createState() => _BenchmarkRankingsPageState();
}

class _BenchmarkRankingsPageState extends State<BenchmarkRankingsPage> {
  late ArenaVoteSource _source;
  bool _started = false;
  bool _loading = true;
  String? _error;
  CombinedArenaResult? _result;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final repo = AiBenchmarkScope.of(context);
    _source =
        widget.source ??
        (repo.canRefresh
            ? ServerArenaVoteSource(repo)
            : LocalArenaVoteSource());
    _load();
  }

  Future<void> _load() async {
    final repo = AiBenchmarkScope.of(context);
    final t = L.of(context);
    final kinds = widget.kinds ?? allArenaTestKinds(t);

    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    final boards = <String, ArenaBoard>{};
    Object? firstError;
    var succeeded = 0;

    await Future.wait([
      for (final kind in kinds)
        () async {
          try {
            boards[kind] = await _source.load(kind);
            succeeded++;
          } catch (e) {
            firstError ??= e;
          }
        }(),
    ]);

    if (!mounted) return;
    if (succeeded == 0 && firstError != null) {
      setState(() {
        _loading = false;
        _error = '$firstError';
      });
      return;
    }

    final benchmarksByKind = <String, List<AiBenchmark>>{};
    for (final kind in kinds) {
      final entries = repo.benchmarksOfKind(kind);
      if (kind == 'engine') {
        final serverIds = {for (final b in entries) b.id};
        benchmarksByKind[kind] = [
          ...entries,
          ...bundledEngineArenaBenchmarks(serverIds),
        ];
      } else {
        benchmarksByKind[kind] = entries;
      }
    }

    final result = await compute(
      combineArenaBoards,
      CombinedArenaInput(
        benchmarksByKind: benchmarksByKind,
        boardsByKind: boards,
      ),
    );

    if (!mounted) return;
    setState(() {
      _result = result;
      _loading = false;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final result = _result;
    return Scaffold(
      backgroundColor: luma.background,
      appBar: AppBar(
        backgroundColor: luma.background,
        elevation: 0,
        title: Text(t.aiTestsRankingsTitle),
        actions: [
          IconButton(
            tooltip: t.commonRefresh,
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      body: _loading && result == null
          ? const Center(child: CircularProgressIndicator())
          : _error != null && result == null
          ? Padding(
              padding: const EdgeInsets.all(24),
              child: LumaEmptyState(
                icon: Icons.cloud_off_rounded,
                title: t.aiArenaLoadFailed,
                subtitle: _error,
                action: LumaGhostButton(
                  label: t.commonRefresh,
                  icon: Icons.refresh_rounded,
                  onTap: _load,
                ),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (result != null && result.countedVotes > 0)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 16,
                      runSpacing: 8,
                      children: [
                        Text(
                          t.aiTestsRankingsAcrossTests(result.testsWithVotes),
                          style: TextStyle(
                            color: luma.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                        _VoteCountSummary(
                          total: result.countedVotes,
                          mine: _source.shared ? result.myVotes : null,
                        ),
                      ],
                    ),
                  ),
                if (!_source.shared)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                    child: Row(
                      children: [
                        Icon(
                          Icons.cloud_off_rounded,
                          size: 16,
                          color: luma.textMuted,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            t.aiArenaLocalOnly,
                            style: TextStyle(
                              color: luma.textMuted,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: result == null || result.contestants.length < 2
                      ? Padding(
                          padding: const EdgeInsets.all(24),
                          child: LumaEmptyState(
                            icon: Icons.leaderboard_outlined,
                            title: t.aiTestsRankingsEmptyTitle,
                            subtitle: t.aiTestsRankingsEmptyBody,
                          ),
                        )
                      : ArenaLeaderboard(
                          ranking: result.ranking,
                          contestants: result.contestants,
                        ),
                ),
              ],
            ),
    );
  }
}

class _VoteCountSummary extends StatelessWidget {
  const _VoteCountSummary({required this.total, this.mine});

  final int total;
  final int? mine;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final count = t.aiArenaVoteCount(total);
    final label = mine == null ? count : '$count · ${t.aiArenaYours(mine!)}';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.bar_chart_rounded, size: 16, color: luma.accent),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(color: luma.textSecondary, fontSize: 12.5),
        ),
      ],
    );
  }
}
