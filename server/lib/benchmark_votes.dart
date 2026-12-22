import 'dart:convert';
import 'dart:io';

import 'util.dart';

/// One account's blind head-to-head verdict between two scenes of the same
/// benchmark test, cast from the app's arena screen.
class BenchmarkVote {
  BenchmarkVote({
    required this.userId,
    required this.left,
    required this.right,
    required this.outcome,
    required this.atMs,
  });

  final String userId;
  final String left;
  final String right;

  /// `left`, `right` or `tie`.
  final String outcome;
  final int atMs;

  Map<String, Object> toJson() =>
      {'u': userId, 'l': left, 'r': right, 'o': outcome, 't': atMs};

  /// The voter's own copy, without the account id.
  Map<String, Object> toClientJson() => {'l': left, 'r': right, 'o': outcome};

  static BenchmarkVote? fromJson(Object? json) {
    if (json is! Map) return null;
    final userId = json['u'];
    final left = json['l'];
    final right = json['r'];
    final outcome = json['o'];
    if (userId is! String ||
        left is! String ||
        right is! String ||
        outcome is! String ||
        !BenchmarkVoteStore.outcomes.contains(outcome)) {
      return null;
    }
    final at = json['t'];
    return BenchmarkVote(
      userId: userId,
      left: left,
      right: right,
      outcome: outcome,
      atMs: at is num ? at.toInt() : 0,
    );
  }
}

/// Why [BenchmarkVoteStore.add] turned a vote away.
enum BenchmarkVoteRejection { pairLimit, kindLimit }

/// Every account's arena votes, one list per benchmark kind, in
/// `<data>/benchmark_votes.json`.
///
/// What leaves the server is a tally per pair of contestants, never who
/// voted which way: the app turns those tallies into the shared ranking.
/// The one exception is an account's own votes, which it gets back so its
/// arena can pick pairs it hasn't judged and undo its last vote.
///
/// Each account can judge the same pair at most [maxPerPair] times and
/// cast at most [maxPerKind] votes in a test, so no single account can
/// carry the leaderboard.
class BenchmarkVoteStore {
  BenchmarkVoteStore(String dataDir) : _path = '$dataDir/benchmark_votes.json' {
    _load();
  }

  static const outcomes = {'left', 'right', 'tie'};

  /// Contestant ids as the app sends them: server roster ids, plus the ids
  /// of scenes bundled with the app (`bundled:gpt-6-1-sol-low`).
  static final RegExp contestantPattern = RegExp(r'^[A-Za-z0-9:_.-]{1,96}$');

  static const maxPerPair = 3;
  static const maxPerKind = 3000;

  final String _path;
  final Map<String, List<BenchmarkVote>> _byKind = {};

  /// The write in flight, if any, and whether a change landed after it took
  /// its snapshot. Votes come in bursts, so instead of rewriting the whole
  /// file once per vote, every change made while a write is running is
  /// folded into one more write right after it.
  Future<void>? _writing;
  bool _dirty = false;

  void _load() {
    final file = File(_path);
    if (!file.existsSync()) return;
    try {
      final data = jsonDecode(file.readAsStringSync());
      final kinds = data is Map ? data['kinds'] : null;
      if (kinds is! Map) return;
      for (final entry in kinds.entries) {
        if (entry.key is! String || entry.value is! List) continue;
        _byKind[entry.key as String] = [
          for (final v in entry.value as List)
            if (BenchmarkVote.fromJson(v) case final vote?) vote,
        ];
      }
    } catch (e) {
      stderr.writeln('benchmark_votes.json unreadable, starting empty: $e');
    }
  }

  /// Resolves once the current state is on disk.
  Future<void> _save() {
    _dirty = true;
    return _writing ??= _flush();
  }

  Future<void> _flush() async {
    try {
      await Directory(File(_path).parent.path).create(recursive: true);
      while (_dirty) {
        _dirty = false;
        final snapshot = jsonEncode({
          'version': 1,
          'kinds': {
            for (final e in _byKind.entries)
              e.key: [for (final v in e.value) v.toJson()],
          },
        });
        await atomicWriteString(_path, snapshot);
      }
    } catch (_) {
      _dirty = true;
      rethrow;
    } finally {
      _writing = null;
    }
  }

  static String _pairKey(String a, String b) =>
      a.compareTo(b) < 0 ? '$a|$b' : '$b|$a';

  /// Records [vote] under [kind], or says why it was refused.
  Future<BenchmarkVoteRejection?> add(String kind, BenchmarkVote vote) async {
    final list = _byKind[kind] ??= [];
    final key = _pairKey(vote.left, vote.right);
    var mine = 0;
    var minePair = 0;
    for (final v in list) {
      if (v.userId != vote.userId) continue;
      mine++;
      if (_pairKey(v.left, v.right) == key) minePair++;
    }
    if (minePair >= maxPerPair) return BenchmarkVoteRejection.pairLimit;
    if (mine >= maxPerKind) return BenchmarkVoteRejection.kindLimit;
    list.add(vote);
    await _save();
    return null;
  }

  /// Removes [userId]'s most recent vote in [kind]. False when there was
  /// none.
  Future<bool> undoLast(String userId, String kind) async {
    final list = _byKind[kind];
    if (list == null) return false;
    final at = list.lastIndexWhere((v) => v.userId == userId);
    if (at < 0) return false;
    list.removeAt(at);
    await _save();
    return true;
  }

  /// Removes the vote [userId] cast on [left] against [right] at [atMs].
  Future<bool> remove(String kind,
      {required String userId,
      required String left,
      required String right,
      required int atMs}) async {
    final list = _byKind[kind];
    final at = list?.indexWhere((v) =>
            v.userId == userId &&
            v.left == left &&
            v.right == right &&
            v.atMs == atMs) ??
        -1;
    if (at < 0) return false;
    list!.removeAt(at);
    await _save();
    return true;
  }

  /// How often each contestant of [kind] was judged, across all accounts.
  Map<String, int> appearances(String kind) {
    final out = <String, int>{};
    for (final v in _byKind[kind] ?? const <BenchmarkVote>[]) {
      out.update(v.left, (n) => n + 1, ifAbsent: () => 1);
      out.update(v.right, (n) => n + 1, ifAbsent: () => 1);
    }
    return out;
  }

  /// Removes every vote [userId] cast in [kind]; other accounts' stay.
  Future<int> resetUser(String userId, String kind) async {
    final list = _byKind[kind];
    if (list == null) return 0;
    final before = list.length;
    list.removeWhere((v) => v.userId == userId);
    final removed = before - list.length;
    if (removed > 0) await _save();
    return removed;
  }

  /// Removes every vote [contestant] took part in, from every account —
  /// what the dashboard does to a reported scene it hides and clears.
  Future<int> clearContestant(String kind, String contestant) async {
    final list = _byKind[kind];
    if (list == null) return 0;
    final before = list.length;
    list.removeWhere((v) => v.left == contestant || v.right == contestant);
    final removed = before - list.length;
    if (removed > 0 || _dirty) await _save();
    return removed;
  }

  /// Drops a deleted account's votes from every test.
  Future<void> forgetUser(String userId) async {
    var changed = false;
    for (final list in _byKind.values) {
      final before = list.length;
      list.removeWhere((v) => v.userId == userId);
      changed |= list.length != before;
    }
    if (changed) await _save();
  }

  /// Every vote [contestant] took part in, across accounts.
  int votesFor(String kind, String contestant) => (_byKind[kind] ?? const [])
      .where((v) => v.left == contestant || v.right == contestant)
      .length;

  /// What the app gets for [kind]: the tally per pair across all accounts,
  /// and [userId]'s own votes in the order they were cast.
  ///
  /// Votes involving a [hidden] scene stay stored but are left out of the
  /// tallies and the total; `hidden` and `reported` (the scenes [userId] has
  /// an open report on) tell the app which scenes to stop showing.
  Map<String, Object> board(
    String kind,
    String userId, {
    Set<String> hidden = const {},
    Set<String> reported = const {},
  }) {
    final list = _byKind[kind] ?? const <BenchmarkVote>[];
    final tallies = <String, Map<String, Object>>{};
    var total = 0;
    for (final v in list) {
      if (hidden.contains(v.left) || hidden.contains(v.right)) continue;
      total++;
      final key = _pairKey(v.left, v.right);
      final leftIsA = v.left.compareTo(v.right) < 0;
      final tally = tallies.putIfAbsent(
        key,
        () => {
          'a': leftIsA ? v.left : v.right,
          'b': leftIsA ? v.right : v.left,
          'aw': 0,
          'bw': 0,
          't': 0,
        },
      );
      final field = switch (v.outcome) {
        'tie' => 't',
        'left' => leftIsA ? 'aw' : 'bw',
        _ => leftIsA ? 'bw' : 'aw',
      };
      tally[field] = (tally[field] as int) + 1;
    }
    return {
      'kind': kind,
      'total': total,
      'pairs': tallies.values.toList(),
      'mine': [
        for (final v in list)
          if (v.userId == userId) v.toClientJson(),
      ],
      'maxPerPair': maxPerPair,
      'hidden': hidden.toList()..sort(),
      'reported': reported.toList()..sort(),
    };
  }
}
