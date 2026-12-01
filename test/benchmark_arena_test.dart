import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/ai_benchmark.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/ai_benchmark_repository.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/arena/arena_leaderboard.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/arena/arena_page.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/arena/arena_source.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/arena/arena_votes.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/sync/server_access.dart';
import 'package:luma/theme/luma_theme.dart';

/// A stand-in for the server board: keeps votes in memory and answers like
/// the shared source would.
class _FakeSharedSource implements ArenaVoteSource {
  _FakeSharedSource(this.others);

  final List<ArenaVote> others;
  final List<ArenaVote> mine = [];

  ArenaBoard get _board =>
      ArenaBoard(all: [...others, ...mine], mine: List.of(mine), maxPerPair: 3);

  @override
  bool get shared => true;

  @override
  Future<ArenaBoard> load(String kind) async => _board;

  @override
  Future<ArenaBoard> vote(String kind, ArenaVote vote) async {
    mine.add(vote);
    return _board;
  }

  @override
  Future<ArenaBoard> undo(String kind) async {
    if (mine.isNotEmpty) mine.removeLast();
    return _board;
  }

  @override
  Future<ArenaBoard> reset(String kind) async {
    mine.clear();
    return _board;
  }
}

ArenaVote _vote(String left, String right, ArenaOutcome outcome) =>
    ArenaVote(left: left, right: right, outcome: outcome, at: DateTime(2026));

/// Votes where [order] is the true ranking: the better model wins
/// [strongWins] of every [rounds] meetings.
List<ArenaVote> _tournament(
  List<String> order, {
  int rounds = 6,
  int strongWins = 5,
}) {
  final votes = <ArenaVote>[];
  for (var i = 0; i < order.length; i++) {
    for (var j = i + 1; j < order.length; j++) {
      for (var r = 0; r < rounds; r++) {
        final strongerWins = r < strongWins;
        final swap = r.isOdd;
        final left = swap ? order[j] : order[i];
        final right = swap ? order[i] : order[j];
        final leftIsStronger = left == order[i];
        votes.add(
          _vote(
            left,
            right,
            strongerWins == leftIsStronger
                ? ArenaOutcome.left
                : ArenaOutcome.right,
          ),
        );
      }
    }
  }
  return votes;
}

void main() {
  group('rankArena', () {
    test('recovers the true order with sensible whiskers', () {
      final order = ['a', 'b', 'c', 'd'];
      final ranking = rankArena(
        ['d', 'b', 'a', 'c'],
        _tournament(order),
        bootstrap: 60,
      );
      expect(ranking.standings.map((s) => s.id), order);
      expect(ranking.votes, 36);
      for (final s in ranking.standings) {
        expect(s.low, lessThanOrEqualTo(s.rating));
        expect(s.high, greaterThanOrEqualTo(s.rating));
        expect(s.battles, 18);
      }
      expect(ranking.standings.first.rating, greaterThan(1200));
      expect(ranking.standings.last.rating, lessThan(1200));
    });

    test('a clean sweep stays finite thanks to the anchor game', () {
      final votes = [
        for (var i = 0; i < 10; i++) _vote('a', 'b', ArenaOutcome.left),
      ];
      final ranking = rankArena(['a', 'b'], votes, bootstrap: 20);
      final top = ranking.standings.first;
      expect(top.id, 'a');
      expect(top.rating.isFinite, isTrue);
      expect(top.winRate, 1);
      expect(ranking.standings.last.rating.isFinite, isTrue);
    });

    test('ties count half and votes for unknown ids are ignored', () {
      final ranking = rankArena(
        ['a', 'b'],
        [
          _vote('a', 'b', ArenaOutcome.tie),
          _vote('a', 'gone', ArenaOutcome.left),
        ],
        bootstrap: 0,
      );
      expect(ranking.votes, 1);
      for (final s in ranking.standings) {
        expect(s.winRate, 0.5);
        expect(s.rating, closeTo(1200, 1e-6));
        expect(s.preliminary, isTrue);
      }
    });

    test('same votes draw the same whiskers', () {
      final votes = _tournament(['x', 'y', 'z'], strongWins: 4);
      final a = rankArena(['x', 'y', 'z'], votes, bootstrap: 40);
      final b = rankArena(['x', 'y', 'z'], votes, bootstrap: 40);
      for (var i = 0; i < 3; i++) {
        expect(a.standings[i].low, b.standings[i].low);
        expect(a.standings[i].high, b.standings[i].high);
      }
    });
  });

  group('nextArenaPair', () {
    test('needs two contestants', () {
      expect(nextArenaPair(['a'], const [], Random(1)), isNull);
      expect(nextArenaPair(const [], const [], Random(1)), isNull);
    });

    test('covers every pairing before repeating one', () {
      final ids = ['a', 'b', 'c', 'd', 'e'];
      final rng = Random(7);
      final votes = <ArenaVote>[];
      final seen = <String>{};
      (String, String)? last;
      for (var i = 0; i < 10; i++) {
        final pair = nextArenaPair(ids, votes, rng, avoid: last)!;
        expect(pair.$1, isNot(pair.$2));
        final key = ([pair.$1, pair.$2]..sort()).join('|');
        expect(seen.add(key), isTrue, reason: 'repeated $key early');
        votes.add(_vote(pair.$1, pair.$2, ArenaOutcome.left));
        last = pair;
      }
      expect(seen, hasLength(10));
    });

    test('does not show the same pair twice in a row', () {
      final ids = ['a', 'b', 'c'];
      final rng = Random(3);
      (String, String)? last;
      for (var i = 0; i < 30; i++) {
        final pair = nextArenaPair(ids, const [], rng, avoid: last)!;
        if (last != null) {
          expect({pair.$1, pair.$2}, isNot({last.$1, last.$2}));
        }
        last = pair;
      }
    });
  });

  test('nextArenaPair stops once every pair has hit the cap', () {
    final votes = [
      for (var i = 0; i < 3; i++) _vote('a', 'b', ArenaOutcome.left),
      for (var i = 0; i < 3; i++) _vote('c', 'a', ArenaOutcome.tie),
    ];
    final pair = nextArenaPair(
      ['a', 'b', 'c'],
      votes,
      Random(2),
      maxPerPair: 3,
    )!;
    expect({pair.$1, pair.$2}, {'b', 'c'});
    final all = [
      ...votes,
      for (var i = 0; i < 3; i++) _vote('b', 'c', ArenaOutcome.right),
    ];
    expect(
      nextArenaPair(['a', 'b', 'c'], all, Random(2), maxPerPair: 3),
      isNull,
    );
    expect(nextArenaPair(['a', 'b', 'c'], all, Random(2)), isNotNull);
  });

  test('ArenaBoard reads the server tallies and own votes', () {
    final board = ArenaBoard.fromServerJson({
      'total': 6,
      'pairs': [
        {'a': 'x', 'b': 'y', 'aw': 3, 'bw': 1, 't': 2},
        {'a': 'bad'},
      ],
      'mine': [
        {'l': 'y', 'r': 'x', 'o': 'tie'},
        {'l': 'y', 'r': 'y', 'o': 'left'},
      ],
      'maxPerPair': 3,
    });
    expect(board.all, hasLength(6));
    expect(board.all.where((v) => v.winner == 'x'), hasLength(3));
    expect(board.all.where((v) => v.winner == 'y'), hasLength(1));
    expect(board.all.where((v) => v.winner == null), hasLength(2));
    expect(board.mine.single.outcome, ArenaOutcome.tie);
    expect(board.maxPerPair, 3);
  });

  test('the shared source never reaches a server without an account', () async {
    final repo = AiBenchmarkRepository.withManifest(AiBenchmarkManifest.empty);
    final source = ServerArenaVoteSource(repo);
    await expectLater(
      source.load('pagoda'),
      throwsA(isA<ServerAccessDeniedException>()),
    );
    await expectLater(
      source.vote('pagoda', _vote('a', 'b', ArenaOutcome.left)),
      throwsA(isA<ServerAccessDeniedException>()),
    );
  });

  test('arenaVotesNeeded scales with the roster within bounds', () {
    expect(arenaVotesNeeded(2), 10);
    expect(arenaVotesNeeded(12), 24);
    expect(arenaVotesNeeded(80), 60);
  });

  test('ArenaVoteStore keeps votes per kind across instances', () async {
    final dir = await Directory.systemTemp.createTemp('arena_store_test');
    addTearDown(() => dir.delete(recursive: true));
    final store = ArenaVoteStore(directory: () async => dir);
    await store.add('pagoda', _vote('a', 'b', ArenaOutcome.left));
    await store.add('pagoda', _vote('b', 'c', ArenaOutcome.tie));
    await store.add('engine', _vote('x', 'y', ArenaOutcome.right));

    final reread = ArenaVoteStore(directory: () async => dir);
    final pagoda = await reread.votes('pagoda');
    expect(pagoda, hasLength(2));
    expect(pagoda.last.outcome, ArenaOutcome.tie);
    expect((await reread.votes('engine')).single.winner, 'y');

    final undone = await reread.undo('pagoda');
    expect(undone?.right, 'c');
    await reread.reset('engine');

    final third = ArenaVoteStore(directory: () async => dir);
    expect(await third.votes('pagoda'), hasLength(1));
    expect(await third.votes('engine'), isEmpty);
  });

  testWidgets('leaderboard draws the index chart and table', (tester) async {
    tester.view.physicalSize = const Size(1400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final models = {
      for (final (id, name, tokens, secs) in [
        ('a', 'Claude Fable 5.2', 48000, 2142),
        ('b', 'GPT-6.2 Sol', 30000, 900),
        ('c', 'Gemini 4 Neon', 61000, 1500),
      ])
        id: AiBenchmark(
          id: id,
          kind: 'pagoda',
          model: name,
          description: '',
          sizeBytes: 0,
          sha256: '',
          tokens: tokens,
          durationSec: secs,
        ),
    };
    final ranking = rankArena(
      models.keys.toList(),
      _tournament(['a', 'b', 'c']),
      bootstrap: 30,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: LumaTheme.dark,
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        home: Scaffold(
          body: ArenaLeaderboard(ranking: ranking, contestants: models),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ArenaBarChart), findsOneWidget);
    expect(find.text('Arena Index'), findsOneWidget);
    expect(find.text('TOP RATED'), findsOneWidget);
    expect(find.text('Claude Fable 5.2'), findsWidgets);
    expect(find.text('Gemini 4 Neon'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('arena opens on the shared leaderboard once unlocked', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    tester.view.physicalSize = const Size(1400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final contestants = [
      for (final id in ['a', 'b', 'c'])
        AiBenchmark(
          id: id,
          kind: 'pagoda',
          model: 'Model $id',
          description: '',
          sizeBytes: 0,
          sha256: '',
        ),
    ];
    final source = _FakeSharedSource(_tournament(['a', 'b', 'c'], rounds: 4));

    await tester.pumpWidget(
      MaterialApp(
        theme: LumaTheme.dark,
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        home: BenchmarkArenaPage(
          kind: 'pagoda',
          title: 'Pagoda',
          contestants: contestants,
          loadScene: (_) async => const ArenaScene.asset('unused.html'),
          source: source,
          random: Random(1),
        ),
      ),
    );
    for (
      var i = 0;
      i < 20 && find.byType(ArenaBarChart).evaluate().isEmpty;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
    }

    expect(find.byType(ArenaBarChart), findsOneWidget);
    expect(find.textContaining('0 yours'), findsOneWidget);
    expect(find.textContaining('Sign in to an approved'), findsNothing);
    expect(tester.takeException(), isNull);
    debugDefaultTargetPlatformOverride = null;
  });
}
