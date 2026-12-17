part of 'api.dart';

/// The website's Benchmarks page (wiki.luma-app.cc/benchmarks): the same
/// scenes, previews and arena leaderboard the app's Tests tab shows, open to
/// anyone without an account.
///
/// Everything here is read-only except the vote. A website visitor has no
/// account, so their votes are cast under an anonymous voter id derived from
/// their IP bucket with the server secret (`web:<hmac prefix>`), never the
/// raw address. They land in the same [BenchmarkVoteStore] as the app's
/// votes, so there is one leaderboard, and the same per-voter pair and test
/// limits apply. Scenes hidden from the arena by a report stay hidden here.
extension PublicBenchmarksApi on Api {
  /// Scenes the website can show: HTML ones only (the cathedral's .glb has no
  /// viewer on the site), no "Add models" assets, and nothing the dashboard took out of the arena.
  bool _publicSceneAllowed(String id, String kind) =>
      kind != 'cathedral' &&
      !isAssetKind(kind) &&
      !benchmarkReports.hiddenIn(kind).contains(id);

  /// Origins allowed to frame a public scene: the website, plus a local
  /// `astro dev` for working on the page.
  static const _publicSceneFrameAncestors =
      'https://wiki.luma-app.cc http://localhost:* http://127.0.0.1:*';

  bool _isAllowedPublicVoteOrigin(String origin) =>
      _arenaBotGuard.isAllowedOrigin(origin) ||
      (config.corsOrigin != '*' && origin == config.corsOrigin);

  String _webVoterId(Request request) {
    final mac = c.Hmac(c.sha256, store.serverSecret)
        .convert(utf8.encode('arena-web:${_clientKey(request)}'));
    return 'web:${mac.toString().substring(0, 20)}';
  }

  /// The roster, walked from disk at most once a minute however many
  /// visitors ask (or sooner if a benchmark or preview was saved).
  Future<List<PublicBenchmark>> _publicCatalog() async {
    final cached = _publicCatalogCache;
    final now = DateTime.now().millisecondsSinceEpoch;
    final rev = AiBenchmarkStore.revision;
    if (cached != null && cached.revision == rev && now - cached.atMs < 60000) {
      return cached.entries;
    }
    final entries = await aiBenchmarks.publicCatalog();
    _publicCatalogCache = (atMs: now, revision: rev, entries: entries);
    return entries;
  }

  Future<Response> _publicBenchmarkList(Request request) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final rev = AiBenchmarkStore.revision;
    final hiddenKey = [
      for (final e in benchmarkReports.hidden.entries)
        if (e.value.isNotEmpty) '${e.key}:${(e.value.toList()..sort()).join(',')}',
    ].join('|');
    final cached = _publicListCache;
    final String body;
    final String etag;
    if (cached != null &&
        cached.revision == rev &&
        cached.hiddenKey == hiddenKey &&
        now - cached.atMs < 60000) {
      body = cached.body;
      etag = cached.etag;
    } else {
      final entries = await _publicCatalog();
      final kinds = <String>{};
      final benchmarks = <Map<String, Object>>[];
      for (final b in entries) {
        if (!_publicSceneAllowed(b.id, b.kind)) continue;
        kinds.add(b.kind);
        benchmarks.add({
          'id': b.id,
          'kind': b.kind,
          'model': b.model,
          'description': b.description,
          'hasPreview': b.hasPreview,
          if (b.hasPreview && b.previewAtMs > 0) 'pv': b.previewAtMs,
          if (b.vendor.isNotEmpty) 'vendor': b.vendor,
        });
      }
      body = jsonEncode({
        'kinds': [
          for (final k in AiBenchmarkStore.kinds)
            if (kinds.contains(k)) k,
        ],
        'benchmarks': benchmarks,
      });
      etag = '"${c.sha256.convert(utf8.encode(body))}"';
      _publicListCache = (
        atMs: now,
        revision: rev,
        hiddenKey: hiddenKey,
        body: body,
        etag: etag,
      );
    }
    if (request.headers['if-none-match'] == etag) {
      return Response.notModified(headers: {
        'ETag': etag,
        'Cache-Control': 'public, max-age=60',
      });
    }
    return Response(200,
        body: body,
        headers: {
          'Content-Type': 'application/json',
          'ETag': etag,
          'Cache-Control': 'public, max-age=60',
        });
  }

  static (String id, bool webp) _parsePreviewParam(String raw) {
    if (raw.endsWith('.webp')) {
      return (raw.substring(0, raw.length - 5), true);
    }
    if (raw.endsWith('.png')) {
      return (raw.substring(0, raw.length - 4), false);
    }
    return (raw, false);
  }

  Future<Response> _publicBenchmarkPreview(Request request) async {
    final raw = request.params['id'] ?? '';
    final (id, wantWebp) = _parsePreviewParam(raw);
    if (!AiBenchmarkStore.idPattern.hasMatch(id)) {
      return errorResponse(400, 'bad_benchmark_id', 'Invalid benchmark id.');
    }
    final kind = AiBenchmarkStore.kinds
        .where((k) => id.startsWith('${k}_'))
        .fold<String>('', (best, k) => k.length > best.length ? k : best);
    if (kind.isEmpty || !_publicSceneAllowed(id, kind)) {
      return errorResponse(404, 'not_found', 'No preview for this benchmark.');
    }
    final preview =
        await aiBenchmarks.readPreviewImage(id, webp: wantWebp);
    if (preview == null) {
      return errorResponse(404, 'not_found', 'No preview for this benchmark.');
    }
    final versioned = (request.url.queryParameters['v'] ?? '').isNotEmpty;
    final cacheControl = versioned
        ? 'public, max-age=31536000, immutable'
        : 'public, max-age=86400';
    if (request.headers['if-none-match'] == preview.etag) {
      return Response.notModified(headers: {
        'ETag': preview.etag,
        'Cache-Control': cacheControl,
      });
    }
    return Response(200, body: preview.bytes, headers: {
      'Content-Type': preview.contentType,
      'ETag': preview.etag,
      'Cache-Control': cacheControl,
    });
  }

  /// One scene, to run in an iframe on the website. Sandboxed without
  /// `allow-same-origin`, so the page gets an opaque origin and can reach
  /// neither this server's cookies nor the website around it.
  Future<Response> _publicBenchmarkScene(Request request) async {
    final id = request.params['id'] ?? '';
    if (!AiBenchmarkStore.idPattern.hasMatch(id)) {
      return errorResponse(400, 'bad_benchmark_id', 'Invalid benchmark id.');
    }
    final kind = AiBenchmarkStore.kinds
        .where((k) => id.startsWith('${k}_'))
        .fold<String>('', (best, k) => k.length > best.length ? k : best);
    if (kind.isEmpty || !_publicSceneAllowed(id, kind)) {
      return errorResponse(404, 'not_found', 'No viewable scene with that id.');
    }
    final scene = await aiBenchmarks.readScene(id);
    if (scene == null) {
      return errorResponse(404, 'not_found', 'No viewable scene with that id.');
    }
    if (request.headers['if-none-match'] == scene.etag) {
      return Response.notModified(headers: {
        'ETag': scene.etag,
        'Cache-Control': 'public, max-age=600',
      });
    }
    return Response(200, body: scene.bytes, headers: {
      'Content-Type': 'text/html; charset=utf-8',
      'ETag': scene.etag,
      'Cache-Control': 'public, max-age=600',
      'Content-Security-Policy': 'sandbox allow-scripts allow-pointer-lock; '
          "default-src * data: blob: 'unsafe-inline' 'unsafe-eval'; "
          'frame-ancestors $_publicSceneFrameAncestors',
    });
  }

  Response _publicVoteBoard(String kind, String voter) {
    final board = benchmarkVotes.board(
      kind,
      voter,
      hidden: benchmarkReports.hiddenIn(kind),
    );
    board.remove('reported');
    return jsonResponse(200, board);
  }

  /// Every public test's arena board in a single round-trip, so the website's
  /// Benchmarks page doesn't have to fire ~40 separate requests on load.
  Future<Response> _publicBenchmarkVotesAll(Request request) async {
    final voter = _webVoterId(request);
    final boards = <String, Map<String, Object>>{};
    for (final kind in AiBenchmarkStore.kinds) {
      if (kind == 'cathedral' || isAssetKind(kind)) continue;
      final board = benchmarkVotes.board(
        kind,
        voter,
        hidden: benchmarkReports.hiddenIn(kind),
      );
      board.remove('reported');
      boards[kind] = board;
    }
    return jsonResponse(200, {'boards': boards});
  }

  Future<Response> _publicBenchmarkVotesGet(Request request) async {
    final (kind, refused) = _voteKind(request);
    if (refused != null) return refused;
    return _publicVoteBoard(kind!, _webVoterId(request));
  }

  Future<Response> _publicBenchmarkVoteCast(Request request) async {
    final (kind, refused) = _voteKind(request);
    if (refused != null) return refused;
    final origin = request.headers['origin']?.trim() ?? '';
    if (origin.isNotEmpty &&
        !_isAllowedPublicVoteOrigin(origin) &&
        (config.turnstileSiteKey == null || _captchaVerifier == null)) {
      return errorResponse(403, 'bad_origin', 'Origin not allowed.');
    }
    final ipKey = _clientKey(request);
    if (!_publicVoteLimiter.allow(ipKey)) {
      return _tooManyRequests(_publicVoteLimiter, ipKey,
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
        !AiBenchmarkStore.idPattern.hasMatch(left) ||
        !AiBenchmarkStore.idPattern.hasMatch(right) ||
        !left.startsWith('${kind}_') ||
        !right.startsWith('${kind}_')) {
      return errorResponse(400, 'bad_contestants', 'Two different models.');
    }
    if (outcome is! String || !BenchmarkVoteStore.outcomes.contains(outcome)) {
      return errorResponse(
          400, 'bad_outcome', 'Outcome is left, right or tie.');
    }
    if (!_publicSceneAllowed(left, kind!) ||
        !_publicSceneAllowed(right, kind)) {
      return errorResponse(
          409, 'contestant_hidden', 'That scene was taken out of the arena.');
    }
    final roster = {for (final b in await _publicCatalog()) b.id};
    if (!roster.contains(left) || !roster.contains(right)) {
      return errorResponse(404, 'unknown_contestant', 'No such scene.');
    }
    final voter = _webVoterId(request);
    final captchaRefusal = await _publicVoteCaptcha(request, voter, body);
    if (captchaRefusal != null) return captchaRefusal;
    final rejection = await benchmarkVotes.add(
      kind,
      BenchmarkVote(
        userId: voter,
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
        _arenaBotGuard.recordVote(voter);
        return _publicVoteBoard(kind, voter);
    }
  }

  /// The captcha step of a website vote: null to let it through, or the
  /// `428 captcha_required` answer (with the widget's site key) that makes
  /// the page show a Turnstile challenge and resend the vote with its token
  /// in `captcha`. Only votes [ArenaBotGuard] finds suspect are asked, and
  /// only while a Turnstile key is configured.
  Future<Response?> _publicVoteCaptcha(
      Request request, String voter, Map<String, dynamic> body) async {
    final siteKey = config.turnstileSiteKey;
    final verify = _captchaVerifier;
    if (siteKey == null || verify == null) return null;
    final reason = _arenaBotGuard.suspicion(
      voter,
      userAgent: request.headers['user-agent'],
      origin: request.headers['origin'],
    );
    if (reason == null) return null;
    final token = body['captcha'];
    if (token is String &&
        token.isNotEmpty &&
        token.length <= 4096 &&
        await verify(token, '')) {
      _arenaBotGuard.trust(voter);
      return null;
    }
    return errorResponse(
      428,
      'captcha_required',
      token == null
          ? 'Please confirm you are not a bot.'
          : 'That check did not go through. Please try again.',
      extra: {'siteKey': siteKey, 'reason': reason},
    );
  }

  Future<Response> _publicBenchmarkVoteUndo(Request request) async {
    final (kind, refused) = _voteKind(request);
    if (refused != null) return refused;
    final origin = request.headers['origin']?.trim() ?? '';
    if (origin.isNotEmpty && !_isAllowedPublicVoteOrigin(origin)) {
      return errorResponse(403, 'bad_origin', 'Origin not allowed.');
    }
    final voter = _webVoterId(request);
    await benchmarkVotes.undoLast(voter, kind!);
    return _publicVoteBoard(kind, voter);
  }
}
