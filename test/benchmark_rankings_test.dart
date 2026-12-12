import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/ai_benchmark.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/ai_benchmark_repository.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/ai_benchmark_scope.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/arena/arena_leaderboard.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/arena/arena_source.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/arena/arena_votes.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/arena/benchmark_rankings_page.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/tests_tab.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

class _MapArenaVoteSource implements ArenaVoteSource {
  _MapArenaVoteSource(this.boards);

  final Map<String, ArenaBoard> boards;

  @override
  bool get shared => true;

  @override
  Future<ArenaBoard> load(String kind) async =>
      boards[kind] ?? ArenaBoard.empty;

  @override
  Future<ArenaBoard> vote(String kind, ArenaVote vote) async =>
      boards[kind] ?? ArenaBoard.empty;

  @override
  Future<ArenaBoard> undo(String kind) async =>
      boards[kind] ?? ArenaBoard.empty;

  @override
  Future<ArenaBoard> reset(String kind) async =>
      boards[kind] ?? ArenaBoard.empty;

  @override
  Future<void> report(
    String kind, {
    required String contestant,
    required String model,
    required ArenaReportReason reason,
    String note = '',
  }) async {}
}

AiBenchmark _bench(
  String id,
  String kind,
  String model, {
  String vendor = '',
  int tokens = 0,
  int durationSec = 0,
}) => AiBenchmark(
  id: id,
  kind: kind,
  model: model,
  description: '',
  sizeBytes: 100,
  sha256: 'abc',
  vendor: vendor,
  tokens: tokens,
  durationSec: durationSec,
);

ArenaVote _vote(String left, String right, ArenaOutcome outcome) =>
    ArenaVote(left: left, right: right, outcome: outcome, at: DateTime(2026));

Widget _wrap(AiBenchmarkRepository repo, Widget child) => AiBenchmarkScope(
  repository: repo,
  child: MaterialApp(
    theme: LumaTheme.dark,
    localizationsDelegates: L.localizationsDelegates,
    supportedLocales: L.supportedLocales,
    locale: const Locale('en'),
    home: child,
  ),
);

Future<void> _waitForLoad(WidgetTester tester) async {
  for (var i = 0; i < 40; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    if (find.byType(CircularProgressIndicator).evaluate().isEmpty) break;
  }
}

void main() {
  group('combineArenaBoards', () {
    test('pools votes across benchmark kinds by canonical model name', () {
      final result = combineArenaBoards(
        CombinedArenaInput(
          bootstrap: 20,
          benchmarksByKind: {
            'pagoda': [
              _bench(
                'pagoda_a',
                'pagoda',
                'GPT 6.2 Sol (Ultra)',
                vendor: 'openai',
                tokens: 1000,
                durationSec: 20,
              ),
              _bench(
                'pagoda_b',
                'pagoda',
                'Opus 5.5 (Xhigh)',
                vendor: 'anthropic',
                tokens: 2000,
                durationSec: 40,
              ),
              _bench(
                'pagoda_hidden',
                'pagoda',
                'Hidden Model',
                vendor: 'openai',
              ),
            ],
            'engine': [
              _bench(
                'engine_a',
                'engine',
                'gpt 6.2 sol (ultra)',
                tokens: 3000,
                durationSec: 60,
              ),
              _bench(
                'engine_c',
                'engine',
                'Gemini 4 Neon (Xhigh)',
                vendor: 'google',
              ),
            ],
          },
          boardsByKind: {
            'pagoda': ArenaBoard(
              all: [
                _vote('pagoda_a', 'pagoda_b', ArenaOutcome.left),
                _vote('pagoda_a', 'pagoda_b', ArenaOutcome.left),
                // Should be ignored because pagoda_hidden is hidden.
                _vote('pagoda_hidden', 'pagoda_a', ArenaOutcome.left),
              ],
              mine: [_vote('pagoda_a', 'pagoda_b', ArenaOutcome.left)],
              hidden: {'pagoda_hidden'},
            ),
            'engine': ArenaBoard(
              all: [
                _vote('engine_a', 'engine_c', ArenaOutcome.left),
                _vote('engine_a', 'engine_c', ArenaOutcome.left),
              ],
              mine: [_vote('engine_a', 'engine_c', ArenaOutcome.left)],
            ),
          },
        ),
      );

      expect(result.countedVotes, 4);
      expect(result.myVotes, 2);
      expect(result.testsWithVotes, 2);
      expect(result.contestants.length, 3);
      expect(result.ranking.standings.first.id, 'gpt 6.2 sol (ultra)');
      expect(result.ranking.standings.first.battles, 4);
      expect(result.ranking.standings.first.wins, 4);

      final topContestant = result.contestants['gpt 6.2 sol (ultra)']!;
      expect(topContestant.model, 'GPT 6.2 Sol (Ultra)');
      expect(topContestant.vendor, 'openai');
      expect(topContestant.tokens, 2000);
      expect(topContestant.durationSec, 40);
    });
  });

  group('BenchmarkRankingsPage', () {
    testWidgets('renders combined ArenaLeaderboard from multiple tests', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = AiBenchmarkRepository.withManifest(
        AiBenchmarkManifest(
          benchmarks: [
            _bench('pagoda_a', 'pagoda', 'Model Alpha', vendor: 'openai'),
            _bench('pagoda_b', 'pagoda', 'Model Beta', vendor: 'anthropic'),
            _bench('pc_a', 'pc', 'Model Alpha', vendor: 'openai'),
            _bench('pc_b', 'pc', 'Model Beta', vendor: 'anthropic'),
          ],
          fallbackPreviews: const {},
          refreshedAt: DateTime(2026),
        ),
      );

      final source = _MapArenaVoteSource({
        'pagoda': ArenaBoard(
          all: [
            _vote('pagoda_a', 'pagoda_b', ArenaOutcome.left),
            _vote('pagoda_a', 'pagoda_b', ArenaOutcome.left),
          ],
          mine: [_vote('pagoda_a', 'pagoda_b', ArenaOutcome.left)],
        ),
        'pc': ArenaBoard(
          all: [_vote('pc_a', 'pc_b', ArenaOutcome.left)],
          mine: [_vote('pc_a', 'pc_b', ArenaOutcome.left)],
        ),
      });

      await tester.pumpWidget(
        _wrap(
          repo,
          BenchmarkRankingsPage(
            source: source,
            kinds: const ['pagoda', 'pc'],
          ),
        ),
      );
      await _waitForLoad(tester);

      expect(find.text('Benchmark rankings'), findsOneWidget);
      expect(find.byType(ArenaLeaderboard), findsOneWidget);
      expect(find.text('Combined across 2 benchmarks'), findsOneWidget);
      expect(find.text('3 votes · 2 yours'), findsOneWidget);
      expect(find.textContaining('Model Alpha'), findsWidgets);
    });

    testWidgets('shows empty state when no votes exist', (tester) async {
      final repo = AiBenchmarkRepository.withManifest(
        AiBenchmarkManifest.empty,
      );
      final source = _MapArenaVoteSource(const {});

      await tester.pumpWidget(
        _wrap(
          repo,
          BenchmarkRankingsPage(source: source, kinds: const ['pagoda']),
        ),
      );
      await _waitForLoad(tester);

      expect(find.text('No benchmark votes yet'), findsOneWidget);
      expect(find.byType(ArenaLeaderboard), findsNothing);
    });

    testWidgets('TestsTab shows Rankings button that opens rankings page', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = AiBenchmarkRepository.withManifest(
        AiBenchmarkManifest.empty,
      );

      await tester.pumpWidget(
        _wrap(repo, const Scaffold(body: TestsTab())),
      );
      await tester.pump();

      final rankingsButton = find.text('Rankings');
      expect(rankingsButton, findsOneWidget);

      await tester.tap(rankingsButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(BenchmarkRankingsPage), findsOneWidget);
    });
  });
}
