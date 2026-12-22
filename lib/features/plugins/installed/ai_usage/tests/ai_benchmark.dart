import 'package:flutter/foundation.dart';

/// What making one benchmark used, retries included. [input] leaves out
/// [cached], the prompt tokens the provider read from its cache.
@immutable
class AiBenchmarkTokenUse {
  const AiBenchmarkTokenUse({
    required this.input,
    required this.output,
    required this.cached,
    this.estimated = false,
  });

  final int input;
  final int output;
  final int cached;

  /// Whether the server worked the figures out because nobody reported them.
  final bool estimated;

  Map<String, Object> toJson() => {
    'input': input,
    'output': output,
    'cached': cached,
    'estimated': estimated,
  };

  static AiBenchmarkTokenUse? fromJson(Object? raw) {
    if (raw is! Map) return null;
    int count(String key) => (raw[key] as num?)?.toInt() ?? 0;
    return AiBenchmarkTokenUse(
      input: count('input'),
      output: count('output'),
      cached: count('cached'),
      estimated: raw['estimated'] == true,
    );
  }
}

/// One interactive benchmark scene, as the luma server publishes it.
///
/// Mirrors `server/lib/ai_benchmark_store.dart` — the server decides what a
/// field means. Scenes used to ship inside the app bundle, where ~6 MB of
/// self-contained HTML made every install bigger; they live on the server now
/// and the app downloads each one on demand, caching it on disk.
@immutable
class AiBenchmark {
  const AiBenchmark({
    required this.id,
    required this.kind,
    required this.model,
    required this.description,
    required this.sizeBytes,
    required this.sha256,
    this.updatedAt,
    this.hasPreview = false,
    this.previewSha256 = '',
    this.vendor = '',
    this.tokens = 0,
    this.durationSec = 0,
    this.harness = 'api',
    this.scorePassed = 0,
    this.scoreTotal = 0,
    this.partOnePassed = 0,
    this.partOneTotal = 0,
    this.tokenUse,
  });

  /// File stem of the scene, e.g. `pagoda_haiku45`. Also the cache key the
  /// download is stored under.
  final String id;

  /// `pagoda` or `engine` — which test this scene implements.
  final String kind;

  /// Display name of the benchmarked model, e.g. `Haiku 4.5`.
  final String model;
  final String description;

  /// Expected size and SHA-256 of the scene file. The repository verifies a
  /// download against both before pointing a WebView at it.
  final int sizeBytes;
  final String sha256;
  final DateTime? updatedAt;

  /// Whether the server holds a PNG preview for the model cards. Without one
  /// the UI falls back to the test's generic artwork, then to a plain icon.
  final bool hasPreview;

  /// SHA-256 of the preview PNG as the manifest reported it. The repository
  /// re-downloads a cached preview when this changes, so a re-rendered banner
  /// replaces the stale file instead of sitting behind it forever.
  final String previewSha256;

  /// Vendor key of the company behind [model] when the roster names one
  /// (`anthropic`, `openai`, …); '' means work it out from the model name.
  final String vendor;

  /// Tokens the model spent writing the scene and how long it took, in
  /// seconds. 0 when an older server doesn't send them.
  final int tokens;
  final int durationSec;

  bool get hasRunStats => tokens > 0 && durationSec > 0;

  /// Input, output and cache tokens of the run, or null when the server has
  /// no record of them.
  final AiBenchmarkTokenUse? tokenUse;

  /// How the scene was written: `api` (one model call) or `agent` (a
  /// coding-agent CLI that could test and revise its page). Scenes from
  /// before the server tagged runs count as `api`.
  final String harness;

  bool get isAgentRun => harness == 'agent';

  /// For a scored text test: how many of the report's checks the model got
  /// right, out of [scoreTotal]. Both stay 0 for scene tests and for reports
  /// the server scored against an older, easier task set.
  final int scorePassed;
  final int scoreTotal;

  bool get hasScore => scoreTotal > 0;

  /// The same for a report from before the test got its harder second part:
  /// a fair score on part one, but not one to rank next to [scorePassed].
  final int partOnePassed;
  final int partOneTotal;

  bool get hasPartOneScore => partOneTotal > 0;

  /// [scorePassed] as a share of [scoreTotal], 0 to 1.
  double get scoreFraction => hasScore ? scorePassed / scoreTotal : 0;

  /// Whether ScaleDown's models made the tool calls in this run, next to
  /// [model] (`kScaleDownTransit` in `server/lib/tool_benchmarks.dart`).
  bool get usesScaleDown => kind == 'scaledown_transit';

  bool get isPagoda => kind == 'pagoda';
  bool get isEngine => kind == 'engine';
  bool get isPc => kind == 'pc';

  static (int, int) _score(Object? raw) => switch (raw) {
    {'passed': final int passed, 'total': final int total}
        when total > 0 && passed >= 0 && passed <= total =>
      (passed, total),
    _ => (0, 0),
  };

  factory AiBenchmark.fromJson(Map<String, dynamic> j) {
    final updatedAtMs = (j['updatedAtMs'] as num?)?.toInt();
    final (passed, total) = _score(j['score']);
    final (partOnePassed, partOneTotal) = _score(j['partOneScore']);
    return AiBenchmark(
      id: j['id'] as String? ?? '',
      kind: j['kind'] as String? ?? 'pagoda',
      model: j['model'] as String? ?? '',
      description: j['description'] as String? ?? '',
      sizeBytes: (j['sizeBytes'] as num?)?.toInt() ?? 0,
      sha256: j['sha256'] as String? ?? '',
      updatedAt: (updatedAtMs == null || updatedAtMs == 0)
          ? null
          : DateTime.fromMillisecondsSinceEpoch(updatedAtMs),
      hasPreview: j['hasPreview'] as bool? ?? false,
      previewSha256: j['previewSha256'] as String? ?? '',
      vendor: j['vendor'] as String? ?? '',
      tokens: (j['tokens'] as num?)?.toInt() ?? 0,
      durationSec: (j['durationSec'] as num?)?.toInt() ?? 0,
      harness: j['harness'] == 'agent' ? 'agent' : 'api',
      scorePassed: passed,
      scoreTotal: total,
      partOnePassed: partOnePassed,
      partOneTotal: partOneTotal,
      tokenUse: AiBenchmarkTokenUse.fromJson(j['tokenUse']),
    );
  }
}

/// `812`, `8.4k`, `48k`, `1.2M` — a token count short enough for a card.
String formatBenchmarkTokens(int tokens) {
  if (tokens < 1000) return '$tokens';
  if (tokens < 10000) return '${(tokens / 1000).toStringAsFixed(1)}k';
  if (tokens < 1000000) return '${(tokens / 1000).round()}k';
  return '${(tokens / 1000000).toStringAsFixed(1)}M';
}

/// `45s`, `6m 12s`, `1h 05m`.
String formatBenchmarkDuration(int seconds) {
  if (seconds < 60) return '${seconds}s';
  if (seconds < 3600) return '${seconds ~/ 60}m ${seconds % 60}s';
  final minutes = (seconds % 3600) ~/ 60;
  return '${seconds ~/ 3600}h ${minutes.toString().padLeft(2, '0')}m';
}

/// The roster of downloadable scenes plus the generic tile artwork per test.
@immutable
class AiBenchmarkManifest {
  const AiBenchmarkManifest({
    required this.benchmarks,
    required this.fallbackPreviews,
    required this.refreshedAt,
    this.previewHashes = const {},
    this.fallbackHashes = const {},
  });

  static const AiBenchmarkManifest empty = AiBenchmarkManifest(
    benchmarks: [],
    fallbackPreviews: {},
    refreshedAt: null,
  );

  final List<AiBenchmark> benchmarks;

  /// Generic artwork file per test kind, e.g. `{pagoda: pagoda-preview.png}`.
  final Map<String, String> fallbackPreviews;

  /// SHA-256 per scene preview, keyed by benchmark id. Absent (or mismatched)
  /// means the cached file is stale and must be re-downloaded.
  final Map<String, String> previewHashes;

  /// SHA-256 per generic artwork file, keyed by file name.
  final Map<String, String> fallbackHashes;
  final DateTime? refreshedAt;

  bool get isEmpty => benchmarks.isEmpty;

  List<AiBenchmark> ofKind(String kind) => [
    for (final b in benchmarks)
      if (b.kind == kind) b,
  ];

  AiBenchmark? byId(String id) {
    for (final b in benchmarks) {
      if (b.id == id) return b;
    }
    return null;
  }

  factory AiBenchmarkManifest.fromJson(Map<String, dynamic> j) {
    final ms = (j['refreshedAtMs'] as num?)?.toInt();
    final fallbacks = <String, String>{};
    for (final e in (j['fallbackPreviews'] as Map? ?? const {}).entries) {
      if (e.key is String && e.value is String) {
        fallbacks[e.key as String] = e.value as String;
      }
    }
    Map<String, String> hashes(Object? node) {
      final out = <String, String>{};
      for (final e in (node as Map? ?? const {}).entries) {
        if (e.key is String && e.value is String) {
          out[e.key as String] = e.value as String;
        }
      }
      return out;
    }

    // Older servers send no hashes at all; newer ones may also send the
    // per-entry hash inline. The inline value wins when both are present.
    final previewHashes = hashes(j['previewHashes']);
    return AiBenchmarkManifest(
      benchmarks: [
        for (final b in (j['benchmarks'] as List? ?? const []))
          if (b is Map<String, dynamic>)
            AiBenchmark.fromJson({
              ...b,
              if ((b['previewSha256'] as String?)?.isNotEmpty != true &&
                  previewHashes[b['id']] is String)
                'previewSha256': previewHashes[b['id']],
            }),
      ],
      fallbackPreviews: fallbacks,
      previewHashes: previewHashes,
      fallbackHashes: hashes(j['fallbackHashes']),
      refreshedAt: (ms == null || ms == 0)
          ? null
          : DateTime.fromMillisecondsSinceEpoch(ms),
    );
  }
}
