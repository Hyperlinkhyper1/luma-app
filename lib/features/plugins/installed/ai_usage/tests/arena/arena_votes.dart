import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Which side of a head-to-head the voter preferred.
enum ArenaOutcome { left, right, tie }

/// One blind head-to-head between two scenes of the same test, as the voter
/// judged it. Contestants are stored by benchmark id, so a model's votes
/// survive a roster refresh as long as its id does.
@immutable
class ArenaVote {
  const ArenaVote({
    required this.left,
    required this.right,
    required this.outcome,
    required this.at,
  });

  final String left;
  final String right;
  final ArenaOutcome outcome;
  final DateTime at;

  /// The winning id, or null for a tie.
  String? get winner => switch (outcome) {
    ArenaOutcome.left => left,
    ArenaOutcome.right => right,
    ArenaOutcome.tie => null,
  };

  Map<String, Object> toJson() => {
    'l': left,
    'r': right,
    'o': outcome.name,
    't': at.millisecondsSinceEpoch,
  };

  static ArenaVote? fromJson(Object? json) {
    if (json is! Map) return null;
    final left = json['l'];
    final right = json['r'];
    final outcome = ArenaOutcome.values
        .where((o) => o.name == json['o'])
        .firstOrNull;
    if (left is! String || right is! String || outcome == null) return null;
    if (left.isEmpty || right.isEmpty || left == right) return null;
    final ms = json['t'];
    return ArenaVote(
      left: left,
      right: right,
      outcome: outcome,
      at: DateTime.fromMillisecondsSinceEpoch(ms is num ? ms.toInt() : 0),
    );
  }
}

/// The votes cast on this device, one list per test kind, kept in a small
/// JSON file in the app support directory like the tests' other prefs.
///
/// Votes never leave the device: the leaderboard is this voter's own
/// ranking of the scenes they have judged.
class ArenaVoteStore {
  ArenaVoteStore({Future<Directory> Function()? directory})
    : _directory = directory ?? getApplicationSupportDirectory;

  static final ArenaVoteStore instance = ArenaVoteStore();

  static const _fileName = 'luma_benchmark_arena.json';

  final Future<Directory> Function() _directory;
  Map<String, List<ArenaVote>>? _cache;
  Future<void> _writing = Future.value();

  Future<File> _file() async => File('${(await _directory()).path}/$_fileName');

  Future<Map<String, List<ArenaVote>>> _read() async {
    final cached = _cache;
    if (cached != null) return cached;
    final kinds = <String, List<ArenaVote>>{};
    try {
      final file = await _file();
      if (await file.exists()) {
        final data = jsonDecode(await file.readAsString());
        final node = data is Map ? data['kinds'] : null;
        if (node is Map) {
          for (final entry in node.entries) {
            if (entry.key is! String || entry.value is! List) continue;
            kinds[entry.key as String] = [
              for (final v in entry.value as List) ?ArenaVote.fromJson(v),
            ];
          }
        }
      }
    } catch (_) {
      // A damaged file starts the arena over rather than blocking it.
    }
    return _cache = kinds;
  }

  Future<void> _save() {
    final snapshot = {
      'version': 1,
      'kinds': {
        for (final e in (_cache ?? const {}).entries)
          e.key: [for (final v in e.value) v.toJson()],
      },
    };
    return _writing = _writing.then((_) async {
      try {
        final file = await _file();
        await file.parent.create(recursive: true);
        final temp = File('${file.path}.tmp');
        await temp.writeAsString(jsonEncode(snapshot), flush: true);
        await temp.rename(file.path);
      } catch (_) {
        // Best effort, like the other test prefs.
      }
    });
  }

  Future<List<ArenaVote>> votes(String kind) async =>
      List.unmodifiable((await _read())[kind] ?? const <ArenaVote>[]);

  Future<void> add(String kind, ArenaVote vote) async {
    final kinds = await _read();
    (kinds[kind] ??= []).add(vote);
    await _save();
  }

  /// Removes and returns the most recent vote in [kind], if any.
  Future<ArenaVote?> undo(String kind) async {
    final list = (await _read())[kind];
    if (list == null || list.isEmpty) return null;
    final removed = list.removeLast();
    await _save();
    return removed;
  }

  Future<void> reset(String kind) async {
    (await _read()).remove(kind);
    await _save();
  }
}

/// How many votes a test needs before its leaderboard is shown: two
/// head-to-heads per contestant, never fewer than 10 or more than 60.
int arenaVotesNeeded(int contestants) => (contestants * 2).clamp(10, 60);

/// A contestant with fewer head-to-heads than this is flagged preliminary
/// on the leaderboard: its rating still leans mostly on the prior.
const int arenaPreliminaryBattles = 5;

/// Virtual drawn games every contestant plays against an average model
/// before its real votes count. A model has to win clearly more votes than
/// this before it can pull far from 50, so two lucky wins cannot top the
/// board.
const int arenaPriorGames = 4;

/// How far apart on the ranking two contestants may be for a "close rivals"
/// pick from [nextArenaPair].
const int arenaNearbyPlaces = 10;

/// The next head-to-head to show, as `(left, right)`, or null when there are
/// fewer than two contestants or every pair has had [maxPerPair] of [votes].
///
/// The pick is random every time: a pair is drawn uniformly from the pairs
/// this voter has judged least, so every pairing comes up once before any
/// comes up again, but in no fixed order. [avoid] is the pair just shown and
/// [recent] the ones before it; those are only drawn again when nothing
/// else is left, and a pair sharing no model with [avoid] is preferred, so
/// consecutive rounds look different. Sides are random too, so a model is
/// not recognisable by always sitting on the left.
///
/// With a [ranking] (ids, best first), half the picks are drawn only from
/// pairs at most [arenaNearbyPlaces] places apart on it, so close rivals
/// meet often enough to settle their order; the other half stay fully
/// random. When no open pair is that close, the pick is random as well.
(String, String)? nextArenaPair(
  List<String> ids,
  List<ArenaVote> votes,
  math.Random rng, {
  (String, String)? avoid,
  Iterable<(String, String)> recent = const [],
  int? maxPerPair,
  List<String>? ranking,
}) {
  final pool = ids.toSet().toList();
  if (pool.length < 2) return null;
  final roster = pool.toSet();
  String key(String a, String b) => a.compareTo(b) < 0 ? '$a|$b' : '$b|$a';
  final met = <String, int>{};
  for (final v in votes) {
    if (!roster.contains(v.left) || !roster.contains(v.right)) continue;
    met.update(key(v.left, v.right), (n) => n + 1, ifAbsent: () => 1);
  }

  final open = <(String, String, int)>[];
  for (var i = 0; i < pool.length; i++) {
    for (var j = i + 1; j < pool.length; j++) {
      final count = met[key(pool[i], pool[j])] ?? 0;
      if (maxPerPair == null || count < maxPerPair) {
        open.add((pool[i], pool[j], count));
      }
    }
  }
  if (open.isEmpty) return null;

  if (ranking != null && ranking.isNotEmpty && rng.nextBool()) {
    final place = <String, int>{};
    for (var i = 0; i < ranking.length; i++) {
      place.putIfAbsent(ranking[i], () => i);
    }
    bool close((String, String, int) p) {
      final a = place[p.$1];
      final b = place[p.$2];
      return a != null && b != null && (a - b).abs() <= arenaNearbyPlaces;
    }

    final nearby = open.where(close).toList();
    if (nearby.isNotEmpty) {
      open
        ..clear()
        ..addAll(nearby);
    }
  }

  final avoidKey = avoid == null ? null : key(avoid.$1, avoid.$2);
  final stale = {
    ?avoidKey,
    for (final (a, b) in recent) key(a, b),
  };
  final lastShown = avoid == null ? const <String>{} : {avoid.$1, avoid.$2};
  bool fresh((String, String, int) p) => !stale.contains(key(p.$1, p.$2));
  bool apart((String, String, int) p) =>
      !lastShown.contains(p.$1) && !lastShown.contains(p.$2);
  bool notLast((String, String, int) p) => key(p.$1, p.$2) != avoidKey;

  List<(String, String, int)> leastJudged(
    Iterable<(String, String, int)> pairs,
  ) {
    final list = pairs.toList();
    if (list.isEmpty) return list;
    final least = list.map((p) => p.$3).reduce(math.min);
    return [
      for (final p in list)
        if (p.$3 == least) p,
    ];
  }

  final tier = leastJudged(open);
  for (final candidates in [
    () => tier.where((p) => fresh(p) && apart(p)).toList(),
    () => tier.where(fresh).toList(),
    () => leastJudged(open.where(fresh)),
    () => leastJudged(open.where(notLast)),
    () => open,
  ]) {
    final list = candidates();
    if (list.isEmpty) continue;
    final (a, b, _) = list[rng.nextInt(list.length)];
    return rng.nextBool() ? (a, b) : (b, a);
  }
  return null;
}

/// One contestant's place on the leaderboard.
@immutable
class ArenaStanding {
  const ArenaStanding({
    required this.id,
    required this.rating,
    required this.low,
    required this.high,
    required this.battles,
    required this.wins,
    required this.ties,
  });

  final String id;

  /// Expected share of head-to-heads won against the rest of the field,
  /// 0–100, from the Bradley–Terry fit. 50 is an average model.
  final double rating;

  /// 95% bootstrap confidence range around [rating].
  final double low;
  final double high;

  final int battles;
  final int wins;
  final int ties;

  /// Share of head-to-heads won, a tie counting as half.
  double get winRate => battles == 0 ? 0 : (wins + ties / 2) / battles;

  bool get preliminary => battles < arenaPreliminaryBattles;
}

@immutable
class ArenaRanking {
  const ArenaRanking({required this.standings, required this.votes});

  /// Best first.
  final List<ArenaStanding> standings;

  /// Votes that counted (both contestants still on the roster).
  final int votes;
}

/// Input for [rankArena], bundled so it can run through `compute`.
@immutable
class ArenaRankingRequest {
  const ArenaRankingRequest(this.ids, this.votes, {this.bootstrap = 200});

  final List<String> ids;
  final List<ArenaVote> votes;
  final int bootstrap;
}

ArenaRanking rankArenaRequest(ArenaRankingRequest request) =>
    rankArena(request.ids, request.votes, bootstrap: request.bootstrap);

/// Ranks [ids] from [votes] with a Bradley–Terry model, the method behind
/// public model arenas.
///
/// Every contestant also plays [arenaPriorGames] virtual drawn games against
/// a fixed average anchor. That keeps a model that has won (or lost)
/// everything at a finite strength and holds thinly-voted models near the
/// middle until the votes say otherwise.
///
/// The fitted strengths are reported as each model's expected win rate
/// against every other contestant, so the index is bounded to 0–100.
///
/// The confidence range is a percentile bootstrap: the votes are resampled
/// [bootstrap] times and refitted. The resampling is seeded from the vote
/// count, so the same votes always draw the same whiskers.
ArenaRanking rankArena(
  List<String> ids,
  List<ArenaVote> votes, {
  int bootstrap = 200,
}) {
  final roster = ids.toSet().toList();
  final index = {for (var i = 0; i < roster.length; i++) roster[i]: i};
  final games = <_Game>[];
  final battles = List.filled(roster.length, 0);
  final wins = List.filled(roster.length, 0);
  final ties = List.filled(roster.length, 0);
  for (final v in votes) {
    final a = index[v.left];
    final b = index[v.right];
    if (a == null || b == null || a == b) continue;
    final score = switch (v.outcome) {
      ArenaOutcome.left => 1.0,
      ArenaOutcome.right => 0.0,
      ArenaOutcome.tie => 0.5,
    };
    games.add(_Game(a, b, score));
    battles[a]++;
    battles[b]++;
    switch (v.outcome) {
      case ArenaOutcome.left:
        wins[a]++;
      case ArenaOutcome.right:
        wins[b]++;
      case ArenaOutcome.tie:
        ties[a]++;
        ties[b]++;
    }
  }

  final point = _fitRatings(roster.length, games);
  final samples = List.generate(roster.length, (_) => <double>[]);
  if (games.isNotEmpty && bootstrap > 0) {
    final rng = math.Random(games.length * 7919 + roster.length);
    for (var round = 0; round < bootstrap; round++) {
      final resample = [
        for (var i = 0; i < games.length; i++) games[rng.nextInt(games.length)],
      ];
      final fit = _fitRatings(roster.length, resample);
      for (var i = 0; i < roster.length; i++) {
        samples[i].add(fit[i]);
      }
    }
  }

  double percentile(List<double> sorted, double q) {
    if (sorted.isEmpty) return double.nan;
    final at = (sorted.length - 1) * q;
    final lo = at.floor();
    final hi = at.ceil();
    return sorted[lo] + (sorted[hi] - sorted[lo]) * (at - lo);
  }

  final standings =
      [
        for (var i = 0; i < roster.length; i++)
          () {
            final sorted = samples[i]..sort();
            final low = percentile(sorted, 0.025);
            final high = percentile(sorted, 0.975);
            return ArenaStanding(
              id: roster[i],
              rating: point[i],
              low: low.isNaN ? point[i] : math.min(low, point[i]),
              high: high.isNaN ? point[i] : math.max(high, point[i]),
              battles: battles[i],
              wins: wins[i],
              ties: ties[i],
            );
          }(),
      ]..sort((a, b) {
        final byRating = b.rating.compareTo(a.rating);
        return byRating != 0 ? byRating : b.battles.compareTo(a.battles);
      });
  return ArenaRanking(standings: standings, votes: games.length);
}

/// The [count] best-ranked contestants of one test, best first, for the
/// Tests board's tile artwork.
///
/// Ranks every id on [roster] or in [votes], minus [hidden], so a bundled
/// contestant that is not on the server roster still takes its place. Empty
/// when no vote counted yet: there is no ranking to cut, and the caller
/// falls back to the whole roster.
List<String> arenaTopIds(
  Iterable<String> roster,
  List<ArenaVote> votes, {
  Set<String> hidden = const {},
  int count = 15,
}) {
  final ids = {
    ...roster,
    for (final v in votes) ...[v.left, v.right],
  }.where((id) => !hidden.contains(id)).toList();
  final ranking = rankArena(ids, votes, bootstrap: 0);
  if (ranking.votes == 0) return const [];
  return [for (final s in ranking.standings.take(count)) s.id];
}

class _Game {
  const _Game(this.a, this.b, this.scoreA);
  final int a;
  final int b;
  final double scoreA;
}

/// Hunter's MM iteration for Bradley–Terry strengths, with the anchor games
/// from [rankArena] folded in. Returns each contestant's expected win rate
/// against the others, 0–100.
List<double> _fitRatings(int n, List<_Game> games) {
  if (n == 0) return const [];
  const prior = arenaPriorGames;
  final won = List.filled(n, prior / 2);
  final pairCount = <int, double>{};
  for (final g in games) {
    won[g.a] += g.scoreA;
    won[g.b] += 1 - g.scoreA;
    final lo = math.min(g.a, g.b);
    final hi = math.max(g.a, g.b);
    pairCount.update(lo * n + hi, (c) => c + 1, ifAbsent: () => 1);
  }
  final pairs = [
    for (final e in pairCount.entries) (e.key ~/ n, e.key % n, e.value),
  ];
  var p = List.filled(n, 1.0);
  for (var iter = 0; iter < 500; iter++) {
    final denom = [for (var i = 0; i < n; i++) prior / (p[i] + 1)];
    for (final (i, j, count) in pairs) {
      final share = count / (p[i] + p[j]);
      denom[i] += share;
      denom[j] += share;
    }
    var change = 0.0;
    final next = List<double>.generate(n, (i) {
      final v = won[i] / denom[i];
      change = math.max(change, (v - p[i]).abs() / p[i]);
      return v;
    });
    p = next;
    if (change < 1e-7) break;
  }
  return fieldWinRates(p);
}

/// Each strength in [p] as its expected win rate, 0–100, against every
/// other contestant: the mean of `p[i] / (p[i] + p[j])` over all `j ≠ i`.
List<double> fieldWinRates(List<double> p) {
  final n = p.length;
  if (n < 2) return List.filled(n, 50.0);
  return [
    for (var i = 0; i < n; i++)
      () {
        var sum = 0.0;
        for (var j = 0; j < n; j++) {
          if (j != i) sum += p[i] / (p[i] + p[j]);
        }
        return 100 * sum / (n - 1);
      }(),
  ];
}
