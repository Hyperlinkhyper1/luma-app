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

  Response _voteBoard(String kind, StoredUser user) => jsonResponse(
      200,
      benchmarkVotes.board(
        kind,
        user.id,
        hidden: benchmarkReports.hiddenIn(kind),
        reported: benchmarkReports.reportedBy(user.id, kind),
      ));

  Future<Response> _benchmarkVotesGet(Request request, StoredUser user) async {
    final (kind, refused) = _voteKind(request);
    if (refused != null) return refused;
    return _voteBoard(kind!, user);
  }

  /// Every test's arena board in a single round-trip, so the app's Tests tab
  /// and Rankings screen don't open ~35 separate requests on load.
  Future<Response> _benchmarkVotesAll(Request request, StoredUser user) async {
    final boards = <String, Map<String, Object>>{};
    for (final kind in AiBenchmarkStore.kinds) {
      boards[kind] = benchmarkVotes.board(
        kind,
        user.id,
        hidden: benchmarkReports.hiddenIn(kind),
        reported: benchmarkReports.reportedBy(user.id, kind),
      );
    }
    return jsonResponse(200, {'boards': boards});
  }

  Future<Response> _benchmarkVoteCast(Request request, StoredUser user) async {
    final (kind, refused) = _voteKind(request);
    if (refused != null) return refused;
    if (!_arenaVoteLimiter.allow(user.id)) {
      return _tooManyRequests(_arenaVoteLimiter, user.id,
          message: 'Slow down a little.');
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
    final hidden = benchmarkReports.hiddenIn(kind!);
    if (hidden.contains(left) || hidden.contains(right)) {
      return errorResponse(409, 'contestant_hidden',
          'That scene was taken out of the arena.');
    }
    final rejection = await benchmarkVotes.add(
      kind,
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

  /// Files a report about one scene the account was shown in a test's
  /// arena. Body: `contestant`, `reason` (one of
  /// [BenchmarkReportStore.reasons]), and optionally `model` (the name the
  /// app showed) and `note`.
  Future<Response> _benchmarkReportFile(
      Request request, StoredUser user) async {
    final (kind, refused) = _voteKind(request);
    if (refused != null) return refused;
    if (!_arenaReportLimiter.allow(user.id)) {
      return errorResponse(429, 'rate_limited', 'Slow down a little.');
    }
    final Map<String, dynamic> body;
    try {
      body = await Api._readJson(request, maxBytes: 4096);
    } on FormatException {
      return errorResponse(400, 'bad_json', 'Expected a JSON body.');
    }
    final contestant = body['contestant'];
    final reason = body['reason'];
    if (contestant is! String ||
        !BenchmarkVoteStore.contestantPattern.hasMatch(contestant)) {
      return errorResponse(400, 'bad_contestant', 'Which scene?');
    }
    if (reason is! String || !BenchmarkReportStore.reasons.contains(reason)) {
      return errorResponse(400, 'bad_reason',
          'Reason is one of: ${BenchmarkReportStore.reasons.join(', ')}.');
    }
    String clip(Object? value, int max) {
      final text = value is String ? value.trim() : '';
      return text.length > max ? text.substring(0, max) : text;
    }

    final (report, rejection) = await benchmarkReports.file(
      userId: user.id,
      email: user.email,
      kind: kind!,
      contestant: contestant,
      model: clip(body['model'], 120),
      reason: reason,
      note: clip(body['note'], BenchmarkReportStore.maxNoteLength),
    );
    switch (rejection) {
      case BenchmarkReportRejection.duplicate:
        return errorResponse(409, 'already_reported',
            'You already reported this scene; it is waiting for review.');
      case BenchmarkReportRejection.tooMany:
        return errorResponse(429, 'too_many_reports',
            'You have a lot of reports waiting for review already.');
      case null:
        await store.logActivity('benchmark_report',
            '${user.email} reported $contestant in the $kind arena');
        return jsonResponse(200, {'ok': true, 'id': report!.id});
    }
  }

  /// Every report and hidden scene, for script callers of the dashboard.
  Response _adminBenchmarkReports(Request request) => jsonResponse(200, {
        'reports': [for (final r in benchmarkReports.all) r.toJson()],
        'hidden': {
          for (final e in benchmarkReports.hidden.entries)
            e.key: e.value.toList()..sort(),
        },
      });

  /// The Inbox tab's buttons on one report: `id`, `decision` (`dismiss`,
  /// `hide` or `hide_clear`) and an optional `note`.
  Future<Response> _adminBenchmarkReportDecide(Request request) async {
    Map<String, String> form = const {};
    try {
      form = Uri.splitQueryString(
          await Api._readCappedString(request, 64 * 1024) ?? '');
    } catch (_) {}
    final id = form['id']?.trim() ?? '';
    final decision = switch (form['decision']) {
      'dismiss' => BenchmarkReportDecision.dismiss,
      'hide' => BenchmarkReportDecision.hide,
      'hide_clear' => BenchmarkReportDecision.hideAndClear,
      _ => null,
    };
    if (id.isEmpty) {
      return errorResponse(400, 'bad_request', 'id is required.');
    }
    if (decision == null) {
      return errorResponse(400, 'bad_decision',
          "decision must be 'dismiss', 'hide' or 'hide_clear'.");
    }
    var note = (form['note'] ?? '').trim();
    if (note.length > BenchmarkReportStore.maxNoteLength) {
      note = note.substring(0, BenchmarkReportStore.maxNoteLength);
    }
    var cleared = 0;
    final report = await benchmarkReports.decide(
      id,
      decision,
      note: note.isEmpty ? null : note,
      clearVotes: (report) async {
        cleared =
            await benchmarkVotes.clearContestant(report.kind, report.contestant);
      },
    );
    if (report == null) {
      return errorResponse(
          404, 'not_found', 'This benchmark report is no longer open.');
    }
    await store.logActivity(
        'benchmark_report_decided',
        switch (decision) {
          BenchmarkReportDecision.dismiss =>
            'Report on ${report.contestant} (${report.kind}) dismissed',
          BenchmarkReportDecision.hide =>
            '${report.contestant} hidden from the ${report.kind} arena',
          BenchmarkReportDecision.hideAndClear =>
            '${report.contestant} hidden from the ${report.kind} arena, '
                '$cleared votes cleared',
        });
    return _adminFormResponse(request, '/admin',
        fragment: 'benchmark-reports',
        json: {'ok': true, 'report': report.toJson(), 'clearedVotes': cleared});
  }

  /// The Inbox tab's Dismiss all button: form `upTo`, when the newest report
  /// on the page was filed.
  Future<Response> _adminBenchmarkReportDismissAll(Request request) async {
    Map<String, String> form = const {};
    try {
      form = Uri.splitQueryString(
          await Api._readCappedString(request, 64 * 1024) ?? '');
    } catch (_) {}
    final upTo = int.tryParse(form['upTo'] ?? '');
    if (upTo == null) {
      return errorResponse(400, 'bad_request', 'upTo is required.');
    }
    final dismissed = await benchmarkReports.dismissAll(upToMs: upTo);
    if (dismissed > 0) {
      await store.logActivity('benchmark_report_decided',
          '$dismissed benchmark report${dismissed == 1 ? '' : 's'} dismissed at once');
    }
    return _adminFormResponse(request, '/admin',
        fragment: 'benchmark-reports',
        json: {'ok': true, 'dismissed': dismissed});
  }

  /// Puts a hidden scene back into the arena: form `kind` and `contestant`.
  Future<Response> _adminBenchmarkUnhide(Request request) async {
    Map<String, String> form = const {};
    try {
      form = Uri.splitQueryString(
          await Api._readCappedString(request, 64 * 1024) ?? '');
    } catch (_) {}
    final kind = form['kind'] ?? '';
    final contestant = form['contestant'] ?? '';
    if (!await benchmarkReports.unhide(kind, contestant)) {
      return errorResponse(404, 'not_found', 'That scene is not hidden.');
    }
    await store.logActivity(
        'benchmark_unhidden', '$contestant is back in the $kind arena');
    return _adminFormResponse(request, '/admin', fragment: 'benchmark-reports');
  }

  /// A reported scene on its own, for the operator to look at before
  /// deciding. Sandboxed like the banner editor's copy: scripts run, but the
  /// page gets an opaque origin and can't touch the dashboard.
  Future<Response> _adminBenchmarkReportScene(Request request) async {
    final id = request.params['id'] ?? '';
    final scene = AiBenchmarkStore.idPattern.hasMatch(id)
        ? await aiBenchmarks.readScene(id)
        : null;
    if (scene == null || id.startsWith('cathedral_')) {
      return errorResponse(404, 'not_found', 'No viewable scene with that id.');
    }
    return Response(200, body: scene.bytes, headers: {
      'Content-Type': 'text/html; charset=utf-8',
      'Content-Security-Policy': 'sandbox allow-scripts allow-pointer-lock; '
          "default-src * data: blob: 'unsafe-inline' 'unsafe-eval'; "
          "frame-ancestors 'self'",
    });
  }
}
