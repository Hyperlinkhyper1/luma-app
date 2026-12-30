import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../../../../l10n/current_l.dart';
import '../../../../../sync/server_access.dart';
import 'ai_benchmark.dart';
import 'decider_results.dart';

/// Raised for every non-successful response from the benchmark endpoints.
class AiBenchmarkApiException implements Exception {
  const AiBenchmarkApiException(this.status, this.message, {this.retryAfter});

  final int status;
  final String message;

  /// How long a 429 asked us to wait, from its `Retry-After` header.
  final Duration? retryAfter;

  @override
  String toString() => message;
}

/// What a manifest fetch produced: either a fresh roster, or nothing because
/// the server confirmed the copy we already hold is current.
class AiBenchmarkFetchResult {
  const AiBenchmarkFetchResult({
    this.manifest,
    this.etag,
    this.unchanged = false,
  });

  final AiBenchmarkManifest? manifest;
  final String? etag;

  /// True when the server answered 304 — the cached roster is still good and
  /// no payload came down the wire.
  final bool unchanged;
}

/// Reads the AI benchmark scenes from the luma server.
///
/// Everything here goes through [GatedServerClient], because nothing in this
/// app may reach a luma server before the account is approved. Scenes only
/// ever download on demand — opening a model — never up front, so the Tests
/// tab stays cheap to visit.
class AiBenchmarkApi {
  AiBenchmarkApi(String baseUrl, {this.token, http.Client? client})
    : baseUrl = _normalizeBaseUrl(baseUrl),
      _client = GatedServerClient(inner: client);

  final String baseUrl;
  String? token;
  final http.Client _client;

  static const _timeout = Duration(seconds: 60);

  static String _normalizeBaseUrl(String raw) {
    var url = raw.trim();
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    return url;
  }

  Future<AiBenchmarkFetchResult> fetchManifest({String? knownEtag}) async {
    final response = await _client
        .get(
          Uri.parse('$baseUrl/api/v1/ai-benchmarks'),
          headers: {
            if (token case final value?) 'Authorization': 'Bearer $value',
            'If-None-Match': ?knownEtag,
          },
        )
        .timeout(_timeout);

    if (response.statusCode == 304) {
      return AiBenchmarkFetchResult(etag: knownEtag, unchanged: true);
    }
    if (response.statusCode != 200) {
      throw AiBenchmarkApiException(
        response.statusCode,
        currentL.aiBenchmarkServerFailed(
          currentL.aiBenchmarkWhatList,
          response.statusCode,
        ),
      );
    }

    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map<String, dynamic>) {
      throw AiBenchmarkApiException(200, currentL.aiBenchmarkMalformed);
    }
    return AiBenchmarkFetchResult(
      manifest: AiBenchmarkManifest.fromJson(decoded),
      etag: response.headers['etag'],
    );
  }

  /// A Decider test's results: each decision model's latest run on its
  /// suite, with its accuracy and cost.
  Future<Map<String, dynamic>> fetchDecider(
      [DeciderTest test = DeciderTest.moderation]) async {
    final response = await _client
        .get(
          Uri.parse('$baseUrl/api/v1/ai-benchmarks/${test.path}'),
          headers: {
            if (token case final value?) 'Authorization': 'Bearer $value',
          },
        )
        .timeout(_timeout);
    if (response.statusCode != 200) {
      throw AiBenchmarkApiException(
        response.statusCode,
        currentL.aiBenchmarkServerFailed(
          currentL.aiBenchmarkWhatDecider,
          response.statusCode,
        ),
      );
    }
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map<String, dynamic>) {
      throw AiBenchmarkApiException(200, currentL.aiBenchmarkMalformed);
    }
    return decoded;
  }

  Future<Map<String, dynamic>> fetchWikiSearch() async {
    final response = await _client
        .get(
          Uri.parse('$baseUrl/api/v1/ai-benchmarks/wiki-search'),
          headers: {
            if (token case final value?) 'Authorization': 'Bearer $value',
          },
        )
        .timeout(_timeout);
    if (response.statusCode != 200) {
      throw AiBenchmarkApiException(
        response.statusCode,
        'Could not load wiki search results.',
      );
    }
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map<String, dynamic>) {
      throw AiBenchmarkApiException(200, currentL.aiBenchmarkMalformed);
    }
    return decoded;
  }

  /// The airline game's finished live matches, and every model over all of them.
  Future<Map<String, dynamic>> fetchAirlineMatches() async {
    final decoded = jsonDecode(await _airline('', currentL.airlineLiveTitle));
    if (decoded is! Map<String, dynamic>) {
      throw AiBenchmarkApiException(200, currentL.aiBenchmarkMalformed);
    }
    return decoded;
  }

  /// One match's report, a page of its own.
  Future<String> fetchAirlineReport(String id) => _airline(
    '/${Uri.encodeComponent(id)}/report',
    currentL.airlineReportTitle,
  );

  Future<String> _airline(String path, String what) async {
    final response = await _client
        .get(
          Uri.parse('$baseUrl/api/v1/ai-benchmarks/airline-matches$path'),
          headers: {
            if (token case final value?) 'Authorization': 'Bearer $value',
          },
        )
        .timeout(_timeout);
    if (response.statusCode != 200) {
      throw AiBenchmarkApiException(
        response.statusCode,
        currentL.aiBenchmarkServerFailed(what, response.statusCode),
      );
    }
    return utf8.decode(response.bodyBytes);
  }

  /// The Text to Speech test's results: the scripts and each speech model's
  /// latest clips with what they cost and took.
  Future<Map<String, dynamic>> fetchTts() async {
    final response = await _client
        .get(
          Uri.parse('$baseUrl/api/v1/ai-benchmarks/tts'),
          headers: {
            if (token case final value?) 'Authorization': 'Bearer $value',
          },
        )
        .timeout(_timeout);
    if (response.statusCode != 200) {
      throw AiBenchmarkApiException(
        response.statusCode,
        currentL.aiBenchmarkServerFailed(
          currentL.aiBenchmarkWhatTts,
          response.statusCode,
        ),
      );
    }
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map<String, dynamic>) {
      throw AiBenchmarkApiException(200, currentL.aiBenchmarkMalformed);
    }
    return decoded;
  }

  /// Downloads one Text to Speech clip.
  Future<Uint8List> fetchTtsClip(String runId, String test) => _fetchBytes(
    'tts/audio',
    '${Uri.encodeComponent(runId)}/${Uri.encodeComponent(test)}',
    currentL.aiBenchmarkWhatClip,
  );

  /// Downloads one scene's HTML. The caller verifies the bytes against the
  /// manifest's hash before trusting them.
  Future<Uint8List> fetchScene(String id) =>
      _fetchBytes('scene', id, currentL.aiBenchmarkWhatScene);

  /// Downloads one scene's PNG preview, or null when it has none (404).
  Future<Uint8List?> fetchPreview(String id) async {
    try {
      return await _fetchBytes('preview', id, currentL.aiBenchmarkWhatPreview);
    } on AiBenchmarkApiException catch (e) {
      if (e.status == 404) return null;
      rethrow;
    }
  }

  /// Downloads one scene's compact WebP preview when the server supports it,
  /// or returns null to let the caller fall back to [fetchPreview].
  Future<Uint8List?> fetchPreviewWebp(String id) async {
    try {
      final response = await _client
          .get(
            Uri.parse('$baseUrl/api/v1/ai-benchmarks/preview/$id.webp'),
            headers: {
              if (token case final value?) 'Authorization': 'Bearer $value',
            },
          )
          .timeout(_timeout);
      if (response.statusCode == 200) {
        final contentType = response.headers['content-type'] ?? '';
        if (contentType.contains('webp')) return response.bodyBytes;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Downloads generic tile artwork, e.g. `pagoda-preview.png`.
  Future<Uint8List?> fetchFallback(String file) async {
    try {
      return await _fetchBytes(
        'fallback',
        file,
        currentL.aiBenchmarkWhatArtwork,
      );
    } on AiBenchmarkApiException catch (e) {
      if (e.status == 404) return null;
      rethrow;
    }
  }

  Future<Uint8List> _fetchBytes(String route, String id, String what) async {
    final response = await _client
        .get(
          Uri.parse('$baseUrl/api/v1/ai-benchmarks/$route/$id'),
          headers: {
            if (token case final value?) 'Authorization': 'Bearer $value',
          },
        )
        .timeout(_timeout);

    if (response.statusCode != 200) {
      throw AiBenchmarkApiException(
        response.statusCode,
        currentL.aiBenchmarkServerFailed(what, response.statusCode),
      );
    }
    return response.bodyBytes;
  }

  /// The shared arena board for test [kind]: a tally per pair of
  /// contestants across every account, plus this account's own votes.
  Future<Map<String, dynamic>> fetchArenaVotes(String kind) =>
      _arena('GET', kind);

  /// Every test's arena board in a single round-trip, keyed by test kind.
  /// Returns null when an older server does not expose the batched endpoint.
  Future<Map<String, Map<String, dynamic>>?> fetchAllArenaVotes() async {
    final response = await _client
        .get(
          Uri.parse('$baseUrl/api/v1/ai-benchmarks/votes'),
          headers: {
            if (token case final value?) 'Authorization': 'Bearer $value',
          },
        )
        .timeout(_timeout);
    if (response.statusCode == 404) return null;
    if (response.statusCode != 200) {
      throw AiBenchmarkApiException(
        response.statusCode,
        currentL.aiArenaServerFailed(response.statusCode),
      );
    }
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map<String, dynamic>) return null;
    final boards = decoded['boards'];
    if (boards is! Map) return null;
    return {
      for (final entry in boards.entries)
        if (entry.key is String && entry.value is Map<String, dynamic>)
          entry.key as String: entry.value as Map<String, dynamic>,
    };
  }

  /// Casts this account's vote and returns the board with it counted.
  /// Throws [ArenaVoteLimitException] once this pair (or the test) has had
  /// as many of this account's votes as the server allows. A vote the
  /// server asks to slow down on is sent again once the wait it named is
  /// over, so a quick voter doesn't lose it.
  Future<Map<String, dynamic>> castArenaVote(
    String kind, {
    required String left,
    required String right,
    required String outcome,
  }) async {
    final body = {'left': left, 'right': right, 'outcome': outcome};
    for (var attempt = 0; ; attempt++) {
      try {
        return await _arena('POST', kind, body: body);
      } on AiBenchmarkApiException catch (e) {
        final wait = e.retryAfter;
        if (e.status != 429 ||
            attempt >= _voteRetries ||
            wait == null ||
            wait > _maxVoteRetryWait) {
          rethrow;
        }
        await Future<void>.delayed(wait);
      }
    }
  }

  static const _voteRetries = 2;
  static const _maxVoteRetryWait = Duration(seconds: 30);

  /// Takes back this account's most recent vote in [kind].
  Future<Map<String, dynamic>> undoArenaVote(String kind) =>
      _arena('DELETE', kind, suffix: '/last');

  /// Clears every vote this account cast in [kind]; nobody else's.
  Future<Map<String, dynamic>> resetArenaVotes(String kind) =>
      _arena('DELETE', kind);

  /// Reports one scene of test [kind] to the luma team, who see it on the
  /// admin dashboard. [reason] is one of the server's reason codes
  /// (`broken`, `blank`, `offensive`, `off_prompt`, `other`). Throws
  /// [ArenaReportDuplicateException] when this account already has an open
  /// report on the scene.
  Future<Map<String, dynamic>> reportArenaScene(
    String kind, {
    required String contestant,
    required String model,
    required String reason,
    String note = '',
  }) => _arena(
    'POST',
    kind,
    route: 'reports',
    body: {
      'contestant': contestant,
      'model': model,
      'reason': reason,
      if (note.isNotEmpty) 'note': note,
    },
  );

  Future<Map<String, dynamic>> _arena(
    String method,
    String kind, {
    String route = 'votes',
    String suffix = '',
    Map<String, String>? body,
  }) async {
    final request =
        http.Request(
            method,
            Uri.parse(
              '$baseUrl/api/v1/ai-benchmarks/$route/'
              '${Uri.encodeComponent(kind)}$suffix',
            ),
          )
          ..headers.addAll({
            if (token case final value?) 'Authorization': 'Bearer $value',
            if (body != null) 'Content-Type': 'application/json',
          });
    if (body != null) request.body = jsonEncode(body);
    final response = await http.Response.fromStream(
      await _client.send(request).timeout(_timeout),
    );
    Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      decoded = null;
    }
    if (response.statusCode == 409 && decoded is Map) {
      final code = '${decoded['error'] ?? ''}';
      throw switch (code) {
        'already_reported' => const ArenaReportDuplicateException(),
        'contestant_hidden' => const ArenaSceneHiddenException(),
        _ => ArenaVoteLimitException(code),
      };
    }
    if (response.statusCode == 429) {
      final seconds = int.tryParse(response.headers['retry-after'] ?? '');
      throw AiBenchmarkApiException(
        429,
        currentL.aiArenaSlowDown,
        retryAfter: seconds == null || seconds < 0
            ? null
            : Duration(seconds: seconds == 0 ? 1 : seconds),
      );
    }
    if (response.statusCode != 200) {
      throw AiBenchmarkApiException(
        response.statusCode,
        currentL.aiArenaServerFailed(response.statusCode),
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw AiBenchmarkApiException(200, currentL.aiBenchmarkMalformed);
    }
    return decoded;
  }

  void close() => _client.close();
}

/// The server refused an arena vote because this account has judged the
/// pair (or the test) as often as allowed. [code] is `pair_vote_limit` or
/// `kind_vote_limit`.
class ArenaVoteLimitException implements Exception {
  const ArenaVoteLimitException(this.code);

  final String code;

  @override
  String toString() => code;
}

/// The server refused an arena vote because one of the two scenes was
/// taken out of the arena after a report.
class ArenaSceneHiddenException implements Exception {
  const ArenaSceneHiddenException();

  @override
  String toString() => 'contestant_hidden';
}

/// This account already has an open report on that scene.
class ArenaReportDuplicateException implements Exception {
  const ArenaReportDuplicateException();

  @override
  String toString() => 'already_reported';
}
