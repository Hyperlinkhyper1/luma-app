part of 'api.dart';

/// The benchmark arena's shared leaderboard: the app's blind head-to-head
/// votes on the Tests tab's scenes. See `benchmark_votes.dart`.
extension BenchmarkVotesApi on Api {
  /// The test kind from the path, or a 404 for one the roster doesn't know.
  (String?, Response?) _voteKind(Request request) {
    final kind = request.params['kind'] ?? '';
    if (!AiBenchmarkStore.kinds.contains(kind)) {
      return (null, errorResponse(404, 'unknown_test', 'No such test.'));
    }
    return (kind, null);
  }

  Response _voteBoard(String kind, StoredUser user) =>
      jsonResponse(200, benchmarkVotes.board(kind, user.id));

  Future<Response> _benchmarkVotesGet(Request request, StoredUser user) async {
    final (kind, refused) = _voteKind(request);
    if (refused != null) return refused;
    return _voteBoard(kind!, user);
  }

  Future<Response> _benchmarkVoteCast(Request request, StoredUser user) async {
    final (kind, refused) = _voteKind(request);
    if (refused != null) return refused;
    if (!_arenaVoteLimiter.allow(user.id)) {
      return errorResponse(429, 'rate_limited', 'Slow down a little.');
    }
    final Map<String, dynamic> body;
    try {
      body = await Api._readJson(request, maxBytes: 4096);
    } on FormatException {
      return errorResponse(400, 'bad_json', 'Expected a JSON body.');
    }
    final left = body['left'];
    final right = body['right'];
    final outcome = body['outcome'];
    if (left is! String ||
        right is! String ||
        left == right ||
        !BenchmarkVoteStore.contestantPattern.hasMatch(left) ||
        !BenchmarkVoteStore.contestantPattern.hasMatch(right)) {
      return errorResponse(400, 'bad_contestants', 'Two different models.');
    }
    if (outcome is! String || !BenchmarkVoteStore.outcomes.contains(outcome)) {
      return errorResponse(400, 'bad_outcome', 'Outcome is left, right or tie.');
    }
    final rejection = await benchmarkVotes.add(
      kind!,
      BenchmarkVote(
        userId: user.id,
        left: left,
        right: right,
        outcome: outcome,
        atMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    switch (rejection) {
      case BenchmarkVoteRejection.pairLimit:
        return errorResponse(409, 'pair_vote_limit',
            'You have already judged this pair enough times.');
      case BenchmarkVoteRejection.kindLimit:
        return errorResponse(409, 'kind_vote_limit',
            'You have cast the most votes allowed in this test.');
      case null:
        return _voteBoard(kind, user);
    }
  }

  Future<Response> _benchmarkVoteUndo(Request request, StoredUser user) async {
    final (kind, refused) = _voteKind(request);
    if (refused != null) return refused;
    await benchmarkVotes.undoLast(user.id, kind!);
    return _voteBoard(kind, user);
  }

  Future<Response> _benchmarkVotesReset(
      Request request, StoredUser user) async {
    final (kind, refused) = _voteKind(request);
    if (refused != null) return refused;
    await benchmarkVotes.resetUser(user.id, kind!);
    return _voteBoard(kind, user);
  }
}
