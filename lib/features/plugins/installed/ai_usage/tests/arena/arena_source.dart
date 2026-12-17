import 'package:flutter/foundation.dart';

import '../ai_benchmark_repository.dart';
import 'arena_votes.dart';

/// What the arena knows about one test's votes: every vote that counts
/// towards the leaderboard, and the subset this voter cast.
@immutable
class ArenaBoard {
  const ArenaBoard({
    required this.all,
    required this.mine,
    this.maxPerPair,
    this.hidden = const {},
    this.reported = const {},
  });

  static const empty = ArenaBoard(all: [], mine: []);

  /// Every counted vote. On the shared board these are rebuilt from the
  /// server's per-pair tallies, so their order and timestamps mean nothing.
  final List<ArenaVote> all;

  /// This voter's own votes, oldest first.
  final List<ArenaVote> mine;

  /// How often the server lets one account judge the same pair; null when
  /// nothing limits it (votes kept on this device).
  final int? maxPerPair;

  /// Scenes the luma team took out of the arena after a report: never
  /// shown, and their votes don't count.
  final Set<String> hidden;

  /// Scenes this voter has an open report on. They are not shown to this
  /// voter while the report waits, but still count on the leaderboard.
  final Set<String> reported;

  ArenaBoard withVote(ArenaVote vote) => ArenaBoard(
    all: [...all, vote],
    mine: [...mine, vote],
    maxPerPair: maxPerPair,
    hidden: hidden,
    reported: reported,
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
    Set<String> ids(Object? list) => {
      for (final id in (list is List ? list : const []))
        if (id is String) id,
    };
    return ArenaBoard(
      all: all,
      mine: [
        for (final v in (json['mine'] as List? ?? const []))
          ?ArenaVote.fromJson({...?(v as Map?), 't': 0}),
      ],
      maxPerPair: maxPerPair is num ? maxPerPair.toInt() : null,
      hidden: ids(json['hidden']),
      reported: ids(json['reported']),
    );
  }
}

/// Why a voter reports a scene; [code] is what the server stores.
enum ArenaReportReason {
  broken('broken'),
  blank('blank'),
  offensive('offensive'),
  offPrompt('off_prompt'),
  other('other');

  const ArenaReportReason(this.code);

  final String code;
}

/// Reporting needs the luma server, so it is refused while votes stay on
/// this device.
class ArenaReportUnavailableException implements Exception {
  const ArenaReportUnavailableException();
}

/// Where the arena reads and writes votes.
abstract class ArenaVoteSource {
  /// True when votes go to the luma server and the leaderboard is everyone's.
  bool get shared;

  Future<ArenaBoard> load(String kind);
  Future<ArenaBoard> vote(String kind, ArenaVote vote);
  Future<ArenaBoard> undo(String kind);
  Future<ArenaBoard> reset(String kind);

  /// Sends a report on [contestant] to the luma team.
  Future<void> report(
    String kind, {
    required String contestant,
    required String model,
    required ArenaReportReason reason,
    String note = '',
  });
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

  Future<Map<String, ArenaBoard>?> _tryLoadAll(List<String> kinds) async {
    final batched = await _repo.arenaBoard((api) => api.fetchAllArenaVotes());
    if (batched == null) return null;
    return {
      for (final kind in kinds)
        if (batched[kind] case final json?)
          kind: ArenaBoard.fromServerJson(json),
    };
  }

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

  @override
  Future<void> report(
    String kind, {
    required String contestant,
    required String model,
    required ArenaReportReason reason,
    String note = '',
  }) => _repo.arenaBoard(
    (api) => api.reportArenaScene(
      kind,
      contestant: contestant,
      model: model,
      reason: reason.code,
      note: note,
    ),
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

  @override
  Future<void> report(
    String kind, {
    required String contestant,
    required String model,
    required ArenaReportReason reason,
    String note = '',
  }) async => throw const ArenaReportUnavailableException();
}

/// Batched board loading across every test kind, falling back cleanly to
/// per-kind reads for local/fake sources or older servers.
extension ArenaVoteSourceBatch on ArenaVoteSource {
  Future<Map<String, ArenaBoard>> loadAll(List<String> kinds) async {
    final self = this;
    if (self is ServerArenaVoteSource) {
      final batched = await self._tryLoadAll(kinds);
      if (batched != null) return batched;
    }
    final out = <String, ArenaBoard>{};
    Object? firstError;
    await Future.wait([
      for (final kind in kinds)
        () async {
          try {
            out[kind] = await load(kind);
          } catch (e) {
            firstError ??= e;
          }
        }(),
    ]);
    if (out.isEmpty && firstError != null) throw firstError!;
    return out;
  }
}
