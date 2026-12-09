import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/app/widgets.dart';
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
  final List<(String, ArenaReportReason, String)> reports = [];

  ArenaBoard get _board => ArenaBoard(
    all: [...others, ...mine],
    mine: List.of(mine),
    maxPerPair: 3,
    reported: {for (final r in reports) r.$1},
  );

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

  @override
  Future<void> report(
    String kind, {
    required String contestant,
    required String model,
    required ArenaReportReason reason,
    String note = '',
  }) async => reports.add((contestant, reason, note));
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
      expect(ranking.standings.first.rating, greaterThan(50));
      expect(ranking.standings.last.rating, lessThan(50));
    });

    test('a couple of lucky wins do not outrank a long winning record', () {
      final fillers = [for (var i = 0; i < 10; i++) 'f$i'];
      final votes = [
        _vote('lucky', 'f0', ArenaOutcome.left),
        _vote('lucky', 'f1', ArenaOutcome.left),
        for (var i = 0; i < 9; i++)
          _vote('steady', fillers[i], ArenaOutcome.left),
        _vote('steady', 'f9', ArenaOutcome.right),
      ];
      final ranking = rankArena(
        ['lucky', 'steady', ...fillers],
        votes,
        bootstrap: 0,
      );
      expect(ranking.standings.first.id, 'steady');
      final lucky = ranking.standings.firstWhere((s) => s.id == 'lucky');
      expect(lucky.winRate, 1);
      expect(lucky.preliminary, isTrue);
    });

    test('a clean sweep stays finite thanks to the anchor game', () {
      final votes = [
        for (var i = 0; i < 10; i++) _vote('a', 'b', ArenaOutcome.left),
      ];
      final ranking = rankArena(['a', 'b'], votes, bootstrap: 20);
      final top = ranking.standings.first;
      expect(top.id, 'a');
      expect(top.rating, inExclusiveRange(50, 100));
      expect(top.high, lessThanOrEqualTo(100));
      expect(top.winRate, 1);
      expect(ranking.standings.last.rating, inExclusiveRange(0, 50));
      expect(ranking.standings.last.low, greaterThanOrEqualTo(0));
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
        expect(s.rating, closeTo(50, 1e-6));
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

    test('the order is random, not the same run every time', () {
      final ids = ['a', 'b', 'c', 'd', 'e', 'f'];
      final firsts = {
        for (var seed = 0; seed < 40; seed++)
          () {
            final pair = nextArenaPair(ids, const [], Random(seed))!;
            return ([pair.$1, pair.$2]..sort()).join('|');
          }(),
      };
      expect(firsts.length, greaterThan(8));
    });

    test('prefers a pair with neither model from the last round', () {
      final ids = ['a', 'b', 'c', 'd', 'e'];
      for (var seed = 0; seed < 30; seed++) {
        final pair = nextArenaPair(
          ids,
          const [],
          Random(seed),
          avoid: ('a', 'b'),
        )!;
        expect({pair.$1, pair.$2}.intersection({'a', 'b'}), isEmpty);
      }
    });

    test('recent pairs only come back when nothing else is left', () {
      final ids = ['a', 'b', 'c'];
      for (var seed = 0; seed < 30; seed++) {
        final pair = nextArenaPair(
          ids,
          const [],
          Random(seed),
          avoid: ('a', 'b'),
          recent: const [('b', 'c')],
        )!;
        expect({pair.$1, pair.$2}, {'a', 'c'});
      }
    });

    test('with a ranking, about half the picks are close rivals', () {
      final ids = [for (var i = 0; i < 40; i++) 'm$i'];
      final rng = Random(11);
      var close = 0;
      const rounds = 2000;
      for (var i = 0; i < rounds; i++) {
        final pair = nextArenaPair(ids, const [], rng, ranking: ids)!;
        final a = ids.indexOf(pair.$1);
        final b = ids.indexOf(pair.$2);
        if ((a - b).abs() <= arenaNearbyPlaces) close++;
      }
      // Half are forced close; of the random half, pairs within 10 places
      // are 345 of the 780 pairings.
      const expected = 0.5 + 0.5 * 345 / 780;
      expect(close / rounds, closeTo(expected, 0.04));
    });

    test('falls back to a random pair when no rival is close enough', () {
      final ids = [for (var i = 0; i < 30; i++) 'm$i'];
      final votes = [
        for (var i = 0; i < 30; i++)
          for (var j = i + 1; j < 30; j++)
            if (j - i <= arenaNearbyPlaces)
              _vote(ids[i], ids[j], ArenaOutcome.left),
      ];
      for (var seed = 0; seed < 30; seed++) {
        final pair = nextArenaPair(
          ids,
          votes,
          Random(seed),
          maxPerPair: 1,
          ranking: ids,
        )!;
        final gap = (ids.indexOf(pair.$1) - ids.indexOf(pair.$2)).abs();
        expect(gap, greaterThan(arenaNearbyPlaces));
      }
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
      'hidden': ['z'],
      'reported': ['x', 7],
    });
    expect(board.hidden, {'z'});
    expect(board.reported, {'x'});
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

  group('arena page', () {
    final contestants = [
      for (final id in ['a', 'b', 'c', 'd'])
        AiBenchmark(
          id: id,
          kind: 'pagoda',
          model: 'Model $id',
          description: '',
          sizeBytes: 0,
          sha256: '',
        ),
    ];

    Future<_FakeSharedSource> pumpArena(
      WidgetTester tester, {
      Widget Function(Widget arena)? wrap,
    }) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      tester.view.physicalSize = const Size(1600, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final source = _FakeSharedSource([]);
      final arena = BenchmarkArenaPage(
        kind: 'pagoda',
        title: 'Pagoda',
        contestants: contestants,
        loadScene: (_) => Completer<ArenaScene>().future,
        source: source,
        random: Random(4),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: LumaTheme.dark,
          localizationsDelegates: L.localizationsDelegates,
          supportedLocales: L.supportedLocales,
          home: wrap?.call(arena) ?? arena,
        ),
      );
      await tester.pump();
      await tester.pump();
      return source;
    }

    String shownPair(WidgetTester tester) {
      final names = tester
          .widgetList<Text>(find.textContaining('Model '))
          .map((t) => t.data!)
          .toList();
      return names.join(',');
    }

    testWidgets('vote buttons share one row', (tester) async {
      await pumpArena(tester);
      final rows = {
        for (final label in [
          'Left is better',
          'Tie',
          'Right is better',
          'Skip',
        ])
          tester.getCenter(find.text(label)).dy.round(),
      };
      expect(rows, hasLength(1));
      expect(tester.takeException(), isNull);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('a sideways phone puts the buttons in a column on the right', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      tester.view.physicalSize = const Size(860, 400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: LumaTheme.dark,
          localizationsDelegates: L.localizationsDelegates,
          supportedLocales: L.supportedLocales,
          home: BenchmarkArenaPage(
            kind: 'pagoda',
            title: 'Pagoda',
            contestants: contestants,
            loadScene: (_) => Completer<ArenaScene>().future,
            source: _FakeSharedSource([]),
            random: Random(4),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      final labels = ['Left is better', 'Right is better', 'Tie', 'Skip'];
      final centers = [
        for (final l in labels)
          tester.getCenter(
            find.ancestor(
              of: find.text(l),
              matching: find.byWidgetPredicate(
                (w) => w is LumaPrimaryButton || w is LumaGhostButton,
              ),
            ),
          ),
      ];
      expect({for (final c in centers) c.dx.round()}, hasLength(1));
      for (var i = 1; i < centers.length; i++) {
        expect(centers[i].dy, greaterThan(centers[i - 1].dy));
      }

      final scenes = [
        for (final element in find.byType(FutureBuilder<ArenaScene>).evaluate())
          tester.getRect(find.byWidget(element.widget)),
      ];
      expect(scenes, hasLength(2));
      expect(scenes[0].top, scenes[1].top);
      expect(scenes[0].size, scenes[1].size);
      expect(centers.first.dx, greaterThan(scenes[1].right));

      await tester.tap(find.text('Left is better'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Next pair'), findsOneWidget);
      expect(tester.takeException(), isNull);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('voting keeps both scenes the same size', (tester) async {
      await pumpArena(tester);
      final scenes = find.byType(FutureBuilder<ArenaScene>);
      List<Rect> rects() => [
        for (final element in scenes.evaluate())
          tester.getRect(find.byWidget(element.widget)),
      ];
      final before = rects();
      expect(before, hasLength(2));

      await tester.tap(find.text('Left is better'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Next pair'), findsOneWidget);
      expect(rects(), before);
      expect(tester.takeException(), isNull);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('Enter before voting does not open the menu', (tester) async {
      await pumpArena(tester);
      Focus.of(tester.element(find.byIcon(Icons.more_vert_rounded)))
          .requestFocus();
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Undo last vote'), findsNothing);
      expect(find.text('Next pair'), findsNothing);

      await tester.tap(find.text('Left is better'));
      await tester.pump(const Duration(milliseconds: 400));
      final voted = shownPair(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Undo last vote'), findsNothing);
      expect(shownPair(tester), isNot(voted));
      expect(tester.takeException(), isNull);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('vote keys never reach a button outside the arena', (
      tester,
    ) async {
      final outside = FocusNode();
      addTearDown(outside.dispose);
      var presses = 0;
      await pumpArena(
        tester,
        wrap: (arena) => Row(
          children: [
            TextButton(
              focusNode: outside,
              onPressed: () => presses++,
              child: const Text('outside'),
            ),
            Expanded(child: arena),
          ],
        ),
      );
      outside.requestFocus();
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(milliseconds: 400));
      expect(presses, 0);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Next pair'), findsOneWidget);
      expect(outside.hasFocus, isFalse);
      final before = shownPair(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(milliseconds: 400));
      expect(presses, 0);
      expect(shownPair(tester), isNot(before));
      expect(tester.takeException(), isNull);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('reporting a scene sends it and moves on without it', (
      tester,
    ) async {
      final source = await pumpArena(tester);
      expect(find.text('Report'), findsNWidgets(2));

      await tester.tap(find.text('Report').first);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Report this scene'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Model A'),
        ),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Send report'),
            )
            .onPressed,
        isNull,
        reason: 'a reason must be picked first',
      );
      await tester.tap(find.text('Blank or unfinished'));
      await tester.enterText(find.byType(TextField), 'grey screen');
      await tester.pump();
      await tester.tap(find.text('Send report'));
      await tester.pump(const Duration(milliseconds: 400));

      expect(source.reports, hasLength(1));
      final (reported, reason, note) = source.reports.single;
      expect(reason, ArenaReportReason.blank);
      expect(note, 'grey screen');
      expect(find.textContaining('Report sent'), findsOneWidget);

      for (var round = 0; round < 6; round++) {
        await tester.tap(find.text('Left is better'));
        await tester.pump();
        final shown = shownPair(tester);
        expect(shown, contains('Model '), reason: 'names show after a vote');
        expect(shown, isNot(contains('Model $reported')));
        await tester.tap(find.text('Next pair'));
        await tester.pump();
      }
      expect(source.mine, hasLength(6));
      expect(tester.takeException(), isNull);
      debugDefaultTargetPlatformOverride = null;
    });
  });

  test('arenaTopIds keeps the best-voted contestants for the tile art', () {
    final order = [for (var i = 0; i < 20; i++) 'm$i'];
    final top = arenaTopIds(
      [...order.reversed, 'unvoted'],
      _tournament(order),
      hidden: {'m1'},
    );
    expect(top, ['m0', for (var i = 2; i <= 10; i++) 'm$i']);
    expect(arenaTopIds([...order, 'unvoted'], _tournament(['m0', 'm1'])), [
      'm0',
      'm1',
    ]);
    expect(arenaTopIds(order, const []), isEmpty);
  });
}
