import 'package:flutter/foundation.dart';

import '../ai_benchmark_repository.dart';
import 'arena_votes.dart';

/// What the arena knows about one test's votes: every vote that counts
/// towards the leaderboard, and the subset this voter cast.
@immutable
class ArenaBoard {
  const ArenaBoard({required this.all, required this.mine, this.maxPerPair});

  static const empty = ArenaBoard(all: [], mine: []);

  /// Every counted vote. On the shared board these are rebuilt from the
  /// server's per-pair tallies, so their order and timestamps mean nothing.
  final List<ArenaVote> all;

  /// This voter's own votes, oldest first.
  final List<ArenaVote> mine;

  /// How often the server lets one account judge the same pair; null when
  /// nothing limits it (votes kept on this device).
  final int? maxPerPair;

  ArenaBoard withVote(ArenaVote vote) => ArenaBoard(
    all: [...all, vote],
    mine: [...mine, vote],
    maxPerPair: maxPerPair,
  );

  /// Reads the server's board: `pairs` tallies (`a`, `b`, `aw`, `bw`, `t`)
  /// and the account's own votes under `mine` (`l`, `r`, `o`).
  factory ArenaBoard.fromServerJson(Map<String, dynamic> json) {
    final epoch = DateTime.fromMillisecondsSinceEpoch(0);
    int count(Object? v) => v is num ? v.toInt().clamp(0, 1 << 20) : 0;
    final all = <ArenaVote>[];
    for (final pair in (json['pairs'] as List? ?? const [])) {
      if (pair is! Map) continue;
      final a = pair['a'];
      final b = pair['b'];
      if (a is! String || b is! String || a == b) continue;
      for (final (field, outcome) in [
        ('aw', ArenaOutcome.left),
        ('bw', ArenaOutcome.right),
        ('t', ArenaOutcome.tie),
      ]) {
        for (var i = 0; i < count(pair[field]); i++) {
          all.add(ArenaVote(left: a, right: b, outcome: outcome, at: epoch));
        }
      }
    }
    final maxPerPair = json['maxPerPair'];
    return ArenaBoard(
      all: all,
      mine: [
        for (final v in (json['mine'] as List? ?? const []))
          ?ArenaVote.fromJson({...?(v as Map?), 't': 0}),
      ],
      maxPerPair: maxPerPair is num ? maxPerPair.toInt() : null,
    );
  }
}

/// Where the arena reads and writes votes.
abstract class ArenaVoteSource {
  /// True when votes go to the luma server and the leaderboard is everyone's.
  bool get shared;

  Future<ArenaBoard> load(String kind);
  Future<ArenaBoard> vote(String kind, ArenaVote vote);
  Future<ArenaBoard> undo(String kind);
  Future<ArenaBoard> reset(String kind);
}

/// The shared leaderboard: every approved account's votes, kept by the luma
/// server. All traffic goes through [AiBenchmarkRepository.arenaBoard], so it
/// stops at the server-access gate like the rest of the Tests tab.
class ServerArenaVoteSource implements ArenaVoteSource {
  ServerArenaVoteSource(this._repo);

  final AiBenchmarkRepository _repo;

  @override
  bool get shared => true;

  @override
  Future<ArenaBoard> load(String kind) async => ArenaBoard.fromServerJson(
    await _repo.arenaBoard((api) => api.fetchArenaVotes(kind)),
  );

  @override
  Future<ArenaBoard> vote(String kind, ArenaVote vote) async =>
      ArenaBoard.fromServerJson(
        await _repo.arenaBoard(
          (api) => api.castArenaVote(
            kind,
            left: vote.left,
            right: vote.right,
            outcome: vote.outcome.name,
          ),
        ),
      );

  @override
  Future<ArenaBoard> undo(String kind) async => ArenaBoard.fromServerJson(
    await _repo.arenaBoard((api) => api.undoArenaVote(kind)),
  );

  @override
  Future<ArenaBoard> reset(String kind) async => ArenaBoard.fromServerJson(
    await _repo.arenaBoard((api) => api.resetArenaVotes(kind)),
  );
}

/// Votes kept on this device only, for when there is no approved account to
/// share them through.
class LocalArenaVoteSource implements ArenaVoteSource {
  LocalArenaVoteSource([ArenaVoteStore? store])
    : _store = store ?? ArenaVoteStore.instance;

  final ArenaVoteStore _store;

  @override
  bool get shared => false;

  Future<ArenaBoard> _board(String kind) async {
    final votes = await _store.votes(kind);
    return ArenaBoard(all: votes, mine: votes);
  }

  @override
  Future<ArenaBoard> load(String kind) => _board(kind);

  @override
  Future<ArenaBoard> vote(String kind, ArenaVote vote) async {
    await _store.add(kind, vote);
    return _board(kind);
  }

  @override
  Future<ArenaBoard> undo(String kind) async {
    await _store.undo(kind);
    return _board(kind);
  }

  @override
  Future<ArenaBoard> reset(String kind) async {
    await _store.reset(kind);
    return _board(kind);
  }
}
