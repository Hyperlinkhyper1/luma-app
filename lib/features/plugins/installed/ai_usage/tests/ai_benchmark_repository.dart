import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../../../../l10n/current_l.dart';
import '../../../../../sync/server_access.dart';
import '../../../../../sync/sync_service.dart';
import 'ai_benchmark.dart';
import 'ai_benchmark_api.dart';
import 'decider_results.dart';
import 'tts_results.dart';

/// Directory under the app-support root the roster and downloaded scenes live
/// in.
///
/// Listed in `StorageGuard._excludedDirNames`: scenes are a few megabytes of
/// derived, re-fetchable data that is byte-identical for every user, and
/// counting them would blow a Core plan's 5 MB cap the first time someone
/// opens a benchmark.
const String kAiBenchmarkCacheDir = 'ai_benchmarks_cache';

/// Owns the AI benchmark scenes on the client.
///
/// The scenes used to ship inside the app bundle; they live on the luma
/// server now. This repository holds the roster (which scenes exist), downloads
/// each scene's HTML the first time it is opened, and caches everything on
/// disk so benchmarks keep working offline once fetched.
///
/// Nothing here sends anything: the only requests made are GETs, and they are
/// only attempted once [SyncService.serverReady] is true — without an approved
/// account there is no roster at all, and the Tests tab says so.
class AiBenchmarkRepository extends ChangeNotifier {
  AiBenchmarkRepository(
    this._sync, {
    AiBenchmarkApi Function(String, String?)? apiFactory,
    Future<Directory> Function()? cacheDirProvider,
  }) : _apiFactory =
           apiFactory ??
           ((baseUrl, token) => AiBenchmarkApi(baseUrl, token: token)),
       _cacheDirProvider = cacheDirProvider ?? getApplicationSupportDirectory;

  /// A repository over a roster that is already in hand, with no sync service
  /// behind it — nothing it does can reach the network. Used by tests, and the
  /// honest shape for any caller that has no account to fetch from.
  @visibleForTesting
  AiBenchmarkRepository.withManifest(
    AiBenchmarkManifest manifest, {
    Directory? cacheDir,
  }) : _sync = null,
       _apiFactory = ((baseUrl, token) => AiBenchmarkApi(baseUrl)),
       _cacheDirProvider = cacheDir == null
           ? (() async => Directory.systemTemp.createTemp('luma_bench_test'))
           : (() async => cacheDir),
       _manifest = manifest,
       _loaded = true {
    if (cacheDir != null) {
      _rootPath =
          '${cacheDir.path}${Platform.pathSeparator}$kAiBenchmarkCacheDir';
    }
  }

  final SyncService? _sync;
  final AiBenchmarkApi Function(String baseUrl, String? token) _apiFactory;
  final Future<Directory> Function() _cacheDirProvider;

  /// Resolved by [_cacheRoot] on first use. The preview getters below are
  /// synchronous (cards read them during build) and simply report "not cached
  /// yet" until the first load has resolved it.
  String? _rootPath;

  AiBenchmarkManifest _manifest = AiBenchmarkManifest.empty;
  bool _loading = false;
  bool _refreshing = false;
  bool _loaded = false;
  String? _etag;
  String? _error;
  DateTime? _lastRefreshAt;

  AiBenchmarkApi? _sharedApi;
  String? _sharedApiKey;

  /// In-memory index of cached previews/fallbacks so [previewFile] and
  /// [fallbackFile] never hammer synchronous `existsSync()` inside `build()`.
  final Map<String, File> _previewFiles = {};
  final Map<String, File> _fallbackFiles = {};
  bool _diskIndexReady = false;

  /// Maps `id -> manifest previewSha256` for locally cached WebP thumbnails
  /// (whose bytes differ from the source PNG hash advertised by the manifest).
  final Map<String, String> _previewMeta = {};
  Timer? _metaSaveTimer;

  /// Priority queue of preview ids requested by visible cards / open tests.
  final ListQueue<String> _previewQueue = ListQueue<String>();
  final Set<String> _previewQueued = {};
  final Set<String> _previewInFlight = {};
  final Set<String> _previewFailed = {};
  int _activePreviewWorkers = 0;
  static const int _maxPreviewConcurrency = 8;

  Timer? _notifyTimer;
  bool _disposed = false;

  AiBenchmarkApi _apiFor(String baseUrl, String? token) {
    final key = '$baseUrl\u0000${token ?? ''}';
    if (_sharedApi != null && _sharedApiKey == key) return _sharedApi!;
    _sharedApi?.close();
    final api = _apiFactory(baseUrl, token);
    _sharedApi = api;
    _sharedApiKey = key;
    return api;
  }

  void _scheduleNotify() {
    if (_disposed) return;
    _notifyTimer ??= Timer(const Duration(milliseconds: 80), () {
      _notifyTimer = null;
      if (!_disposed) notifyListeners();
    });
  }

  void _flushNotify() {
    _notifyTimer?.cancel();
    _notifyTimer = null;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _notifyTimer?.cancel();
    _metaSaveTimer?.cancel();
    _sharedApi?.close();
    _sharedApi = null;
    super.dispose();
  }

  AiBenchmarkManifest get manifest => _manifest;

  /// True while the first load (cache, then server) is in flight — the tab
  /// shows a spinner rather than an empty roster.
  bool get loading => _loading;

  /// True while a server refresh runs behind an already-shown roster. Never
  /// blocks the UI.
  bool get refreshing => _refreshing;

  /// The last failure, or null. Only ever a footnote in the UI: a cached
  /// roster is still a roster.
  String? get error => _error;

  /// Whether a server fetch is even possible on this device right now.
  bool get canRefresh => _sync?.serverReady ?? false;

  List<AiBenchmark> benchmarksOfKind(String kind) => _manifest.ofKind(kind);

  AiBenchmark? byId(String id) => _manifest.byId(id);

  /// Loads the cached roster without touching the network, then — if this
  /// device has an approved account — refreshes from the server in the
  /// background. Safe to call repeatedly; only the first call does the local
  /// load.
  Future<void> load() async {
    if (_loaded) {
      final last = _lastRefreshAt;
      if (last == null ||
          DateTime.now().difference(last) > const Duration(seconds: 15)) {
        unawaited(refreshFromServer());
      }
      return;
    }
    _loaded = true;
    _loading = true;
    notifyListeners();

    try {
      await _initDiskIndex();
      final cached = await _readCache();
      if (cached != null) {
        _manifest = cached.manifest;
        _etag = cached.etag;
      }
    } catch (e) {
      _error = '$e';
    } finally {
      _loading = false;
      notifyListeners();
    }

    unawaited(refreshFromServer());
  }

  /// Asks the server for a newer roster. Does nothing at all unless this
  /// device holds an approved account.
  Future<void> refreshFromServer({bool force = false}) async {
    if (_refreshing) return;
    final sync = _sync;
    final baseUrl = sync?.serverUrl;
    if (sync == null || !sync.serverReady || baseUrl == null) return;

    _refreshing = true;
    _error = null;
    notifyListeners();

    final api = _apiFor(baseUrl, sync.authToken);
    try {
      await _initDiskIndex();
      final result = await api.fetchManifest(knownEtag: force ? null : _etag);
      _lastRefreshAt = DateTime.now();
      if (!result.unchanged && result.manifest != null) {
        _manifest = result.manifest!;
        _etag = result.etag;
        _previewFailed.clear();
        await _writeCache(result.manifest!, result.etag);
      }
      unawaited(_warmFallbacksAndPrune());
    } on ServerAccessDeniedException {
      // The gate shut between the check above and the request. Nothing to
      // report: the cached roster is already on screen.
    } catch (e) {
      _error = '$e';
    } finally {
      _refreshing = false;
      if (!_disposed) notifyListeners();
    }
  }

  final _decider = <DeciderTest, DeciderBoard>{};
  final _deciderLoading = <DeciderTest>{};
  final _deciderError = <DeciderTest, String>{};

  /// A Decider test's results, once fetched this session.
  DeciderBoard? decider(DeciderTest test) => _decider[test];
  bool deciderLoading(DeciderTest test) => _deciderLoading.contains(test);
  String? deciderError(DeciderTest test) => _deciderError[test];

  /// Fetches a Decider test's results. Like the roster, it does nothing
  /// at all unless this device holds an approved account.
  Future<void> loadDecider(DeciderTest test) async {
    if (_deciderLoading.contains(test)) return;
    final sync = _sync;
    final baseUrl = sync?.serverUrl;
    if (sync == null || !sync.serverReady || baseUrl == null) return;
    _deciderLoading.add(test);
    _deciderError.remove(test);
    notifyListeners();
    final api = _apiFactory(baseUrl, sync.authToken);
    try {
      _decider[test] = DeciderBoard.fromJson(await api.fetchDecider(test));
    } on ServerAccessDeniedException {
      // The gate shut mid-request; the page already says to sign in.
    } catch (e) {
      _deciderError[test] = '$e';
    } finally {
      _deciderLoading.remove(test);
      api.close();
      notifyListeners();
    }
  }

  /// Runs one call against the arena's shared vote board. Like every other
  /// call here it refuses outright, without touching the network, unless
  /// this device holds an approved account.
  Future<T> arenaBoard<T>(
    Future<T> Function(AiBenchmarkApi api) call,
  ) async {
    final sync = _sync;
    final baseUrl = sync?.serverUrl;
    if (sync == null || !sync.serverReady || baseUrl == null) {
      throw const ServerAccessDeniedException();
    }
    final api = _apiFor(baseUrl, sync.authToken);
    return call(api);
  }

  Map<String, dynamic>? wikiSearch;
  bool wikiSearchLoading = false;
  String? wikiSearchError;

  Future<void> loadWikiSearch() async {
    if (wikiSearchLoading) return;
    final sync = _sync;
    final baseUrl = sync?.serverUrl;
    if (sync == null || !sync.serverReady || baseUrl == null) return;
    wikiSearchLoading = true;
    wikiSearchError = null;
    notifyListeners();
    final api = _apiFactory(baseUrl, sync.authToken);
    try {
      wikiSearch = await api.fetchWikiSearch();
    } on ServerAccessDeniedException {
      // The account gate closed while loading.
    } catch (e) {
      wikiSearchError = '$e';
    } finally {
      wikiSearchLoading = false;
      api.close();
      notifyListeners();
    }
  }

  TtsBoard? _tts;
  bool _ttsLoading = false;
  String? _ttsError;

  /// The Text to Speech test's results, once fetched this session.
  TtsBoard? get tts => _tts;
  bool get ttsLoading => _ttsLoading;
  String? get ttsError => _ttsError;

  /// Fetches the Text to Speech results. Does nothing at all unless this
  /// device holds an approved account.
  Future<void> loadTts() async {
    if (_ttsLoading) return;
    final sync = _sync;
    final baseUrl = sync?.serverUrl;
    if (sync == null || !sync.serverReady || baseUrl == null) return;
    _ttsLoading = true;
    _ttsError = null;
    notifyListeners();
    final api = _apiFactory(baseUrl, sync.authToken);
    try {
      _tts = TtsBoard.fromJson(await api.fetchTts());
    } on ServerAccessDeniedException {
      // The gate shut mid-request; the page already says to sign in.
    } catch (e) {
      _ttsError = '$e';
    } finally {
      _ttsLoading = false;
      api.close();
      notifyListeners();
    }
  }

  /// Clip downloads in flight or done. A run's clips never change, so the
  /// run id and test name are the whole key.
  final Map<String, Future<File>> _ttsClips = {};

  /// One clip on disk, downloaded the first time it is played. A failed
  /// download is forgotten so the next tap retries.
  Future<File> ttsClipFile(String runId, String test, String format) {
    final key = '${runId}_$test.$format';
    return _ttsClips[key] ??= _loadTtsClip(runId, test, key).catchError((
      Object e,
      StackTrace s,
    ) {
      _ttsClips.remove(key);
      return Future<File>.error(e, s);
    });
  }

  Future<File> _loadTtsClip(String runId, String test, String name) async {
    if (!RegExp(r'^[a-z0-9_]+\.(mp3|wav)$').hasMatch(name)) {
      throw StateError(currentL.aiBenchmarkUnknownId(name));
    }
    final root = await _cacheRoot();
    final file = File('${root.path}/tts/$name');
    if (await file.exists() && await file.length() > 0) return file;
    final sync = _sync;
    final baseUrl = sync?.serverUrl;
    if (sync == null || !sync.serverReady || baseUrl == null) {
      throw StateError(currentL.aiBenchmarkSignInToDownload);
    }
    final api = _apiFactory(baseUrl, sync.authToken);
    try {
      final bytes = await api.fetchTtsClip(runId, test);
      await file.parent.create(recursive: true);
      await file.writeAsBytes(bytes, flush: true);
      return file;
    } finally {
      api.close();
    }
  }

  /// Requests that [id]'s preview banner be downloaded (or refreshed if the
  /// server re-rendered it) at high priority. Safe to call during `build()`:
  /// deduplicated and runs asynchronously across a small concurrent pool.
  void ensurePreview(String id) {
    if (_disposed || !canRefresh) return;
    final b = byId(id);
    if (b != null && !b.hasPreview) return;
    if (_previewInFlight.contains(id) ||
        _previewQueued.contains(id) ||
        _previewFailed.contains(id)) {
      return;
    }
    final expected = _expectedPreviewHash(id);
    final existing = _previewFiles[id];
    if (existing != null && _isUpToDateSync(id, existing, expected)) return;
    _previewQueued.add(id);
    _previewQueue.addLast(id);
    _pumpPreviewWorkers();
  }

  /// Enqueues up to [limit] uncached previews of [kind] so opening a test's
  /// Banners view starts fetching immediately in parallel.
  void prioritizeKind(String kind, {int limit = 24}) {
    if (_disposed || !canRefresh) return;
    var added = 0;
    for (final b in benchmarksOfKind(kind)) {
      if (!b.hasPreview) continue;
      if (added >= limit) break;
      final existing = _previewFiles[b.id];
      final expected = _expectedPreviewHash(b.id);
      if (existing != null && _isUpToDateSync(b.id, existing, expected)) {
        continue;
      }
      if (_previewInFlight.contains(b.id) ||
          _previewQueued.contains(b.id) ||
          _previewFailed.contains(b.id)) {
        continue;
      }
      _previewQueued.add(b.id);
      _previewQueue.addLast(b.id);
      added++;
    }
    if (added > 0) _pumpPreviewWorkers();
  }

  String _expectedPreviewHash(String id) =>
      _manifest.previewHashes[id] ?? byId(id)?.previewSha256 ?? '';

  bool _isUpToDateSync(String id, File file, String expected) {
    if (expected.isEmpty) return true;
    if (_previewMeta[id] == expected) return true;
    final verified = _verifiedHashes[file.path];
    return verified != null && verified.hash == expected;
  }

  void _pumpPreviewWorkers() {
    while (_activePreviewWorkers < _maxPreviewConcurrency &&
        _previewQueue.isNotEmpty &&
        !_disposed) {
      final id = _previewQueue.removeFirst();
      _previewQueued.remove(id);
      if (_previewInFlight.contains(id)) continue;
      _previewInFlight.add(id);
      _activePreviewWorkers++;
      unawaited(
        _fetchOnePreview(id).whenComplete(() {
          _previewInFlight.remove(id);
          _activePreviewWorkers--;
          _pumpPreviewWorkers();
          if (_activePreviewWorkers == 0 && _previewQueue.isEmpty) {
            _flushNotify();
          }
        }),
      );
    }
  }

  Future<void> _fetchOnePreview(String id) async {
    final sync = _sync;
    final baseUrl = sync?.serverUrl;
    if (sync == null || !sync.serverReady || baseUrl == null) return;
    final root = await _cacheRoot();
    final expected = _expectedPreviewHash(id);
    final pngFile = File('${root.path}/previews/$id.png');
    final webpFile = File('${root.path}/previews/$id.webp');

    if (expected.isNotEmpty && _previewMeta[id] == expected) {
      if (await webpFile.exists()) {
        _previewFiles[id] = webpFile;
        _scheduleNotify();
        return;
      }
    }
    if (await pngFile.exists() && await _matchesHash(pngFile, expected)) {
      _previewFiles[id] = pngFile;
      if (expected.isNotEmpty) _recordPreviewMeta(id, expected);
      _scheduleNotify();
      return;
    }

    final api = _apiFor(baseUrl, sync.authToken);
    try {
      final webpBytes = await api.fetchPreviewWebp(id);
      if (webpBytes != null && webpBytes.isNotEmpty) {
        await webpFile.parent.create(recursive: true);
        await webpFile.writeAsBytes(webpBytes, flush: true);
        _previewFiles[id] = webpFile;
        if (expected.isNotEmpty) _recordPreviewMeta(id, expected);
        _scheduleNotify();
        return;
      }
      final pngBytes = await api.fetchPreview(id);
      if (pngBytes == null) {
        _previewFailed.add(id);
        return;
      }
      await pngFile.parent.create(recursive: true);
      await pngFile.writeAsBytes(pngBytes, flush: true);
      _previewFiles[id] = pngFile;
      if (expected.isNotEmpty) {
        _recordPreviewMeta(id, expected);
      }
      _scheduleNotify();
    } catch (_) {
      _previewFailed.add(id);
    }
  }

  Future<void>? _fallbacksFuture;

  Future<void> _warmFallbacksAndPrune() =>
      _fallbacksFuture ??= _warmFallbacksAndPruneImpl().whenComplete(
        () => _fallbacksFuture = null,
      );

  Future<void> _warmFallbacksAndPruneImpl() async {
    final sync = _sync;
    final baseUrl = sync?.serverUrl;
    if (sync == null || !sync.serverReady || baseUrl == null) return;
    try {
      final root = await _cacheRoot();
      final api = _apiFor(baseUrl, sync.authToken);
      var changed = false;

      // Remove cached previews the server dropped (e.g. broken render cleared)
      // and invalidate any cached preview whose manifest hash changed.
      for (final b in _manifest.benchmarks) {
        if (!b.hasPreview) {
          final had = _previewFiles.remove(b.id);
          if (had != null) {
            changed = true;
            if (await had.exists()) {
              await had.delete().catchError((_) => had);
            }
          }
          final png = File('${root.path}/previews/${b.id}.png');
          if (await png.exists()) await png.delete().catchError((_) => png);
          final webp = File('${root.path}/previews/${b.id}.webp');
          if (await webp.exists()) await webp.delete().catchError((_) => webp);
          _previewMeta.remove(b.id);
        } else {
          final expected = _expectedPreviewHash(b.id);
          if (expected.isNotEmpty &&
              _previewMeta[b.id] != null &&
              _previewMeta[b.id] != expected) {
            // Re-rendered on server: drop stale entry so visible cards refetch.
            _previewMeta.remove(b.id);
            _previewFiles.remove(b.id);
            changed = true;
          }
        }
      }

      // Generic fallback artwork is only a handful of files; warm them now.
      for (final fallback in _manifest.fallbackPreviews.values.toSet()) {
        final file = File('${root.path}/fallbacks/$fallback');
        if (await file.exists() &&
            await _matchesHash(
              file,
              _manifest.fallbackHashes[fallback] ?? '',
            )) {
          _fallbackFiles[fallback] = file;
          continue;
        }
        try {
          final bytes = await api.fetchFallback(fallback);
          if (bytes == null) continue;
          await file.parent.create(recursive: true);
          await file.writeAsBytes(bytes, flush: true);
          _fallbackFiles[fallback] = file;
          changed = true;
        } catch (_) {
          // Best effort only.
        }
      }
      if (changed) _scheduleNotify();
    } catch (_) {
      // Cosmetic; stay silent.
    }
  }

  /// The in-flight preview warm, if any. Concurrent callers share it instead
  /// of starting a second pass — and, just as importantly, awaiting
  /// [warmPreviews] always waits for the work to finish rather than silently
  /// skipping it because a background pass is still running.
  Future<void>? _warmingFuture;

  /// Downloads previews for the whole roster concurrently (up to 8 in flight).
  /// Normal UI navigation uses [ensurePreview] / [prioritizeKind] instead so
  /// only visible banners are fetched; this remains available for explicit
  /// full-roster prefetching and tests.
  Future<void> warmPreviews() {
    if (_manifest.isEmpty) return Future.value();
    _warmingFuture ??= _warmPreviewsImpl().whenComplete(
      () => _warmingFuture = null,
    );
    return _warmingFuture!;
  }

  Future<void> _warmPreviewsImpl() async {
    final sync = _sync;
    final baseUrl = sync?.serverUrl;
    if (sync == null || !sync.serverReady || baseUrl == null) return;
    try {
      await _initDiskIndex();
      await _warmFallbacksAndPrune();
      final ids = [
        for (final b in _manifest.benchmarks)
          if (b.hasPreview) b.id,
      ];
      var cursor = 0;
      Future<void> worker() async {
        while (cursor < ids.length && !_disposed) {
          final id = ids[cursor++];
          await _fetchOnePreview(id);
        }
      }

      await Future.wait([
        for (var i = 0; i < _maxPreviewConcurrency; i++) worker(),
      ]);
    } catch (_) {
      // Preview warming is cosmetic; failures stay silent.
    } finally {
      _flushNotify();
    }
  }

  /// Whether the cached [file] still matches the manifest's [expected]
  /// SHA-256. An empty expectation means an old server that sends no hashes —
  /// trust the file, as before.
  ///
  /// Every test page opened refreshes the roster, which re-checks a few
  /// hundred previews. A file that passed and hasn't changed on disk since is
  /// not read and hashed again.
  Future<bool> _matchesHash(File file, String expected) async {
    if (expected.isEmpty) return true;
    try {
      final stat = await file.stat();
      final verified = _verifiedHashes[file.path];
      if (verified != null &&
          verified.hash == expected &&
          verified.size == stat.size &&
          verified.modified == stat.modified) {
        return true;
      }
      final matches =
          sha256.convert(await file.readAsBytes()).toString() == expected;
      if (matches) {
        _verifiedHashes[file.path] = (
          hash: expected,
          size: stat.size,
          modified: stat.modified,
        );
      }
      return matches;
    } catch (_) {
      return false;
    }
  }

  final Map<String, ({String hash, int size, DateTime modified})>
  _verifiedHashes = {};

  /// The scene's HTML on disk, downloading and verifying it first when needed.
  ///
  /// Throws [StateError] when there is no approved account to fetch from, and
  /// [AiBenchmarkApiException] when the download fails or the bytes don't
  /// match the manifest's hash — the caller shows a retry, never a WebView
  /// pointed at half a file.
  ///
  /// Pages call this from `build`, and this repository notifies on every
  /// roster refresh and preview warm, so repeat calls return the same future:
  /// a fresh one per rebuild would put the page back on its spinner, tear
  /// down the WebView and start the download over each time. A failed load
  /// is forgotten so Retry really retries.
  Future<File> sceneFile(String id, {String extension = 'html'}) {
    final key = '$id.$extension:${byId(id)?.sha256}';
    return _scenes[key] ??= _loadScene(id, extension).catchError((
      Object e,
      StackTrace s,
    ) {
      _scenes.remove(key);
      return Future<File>.error(e, s);
    });
  }

  /// Scene loads in flight or done, keyed by id, extension and hash.
  final Map<String, Future<File>> _scenes = {};

  Future<File> _loadScene(String id, String extension) async {
    final benchmark = byId(id);
    if (benchmark == null) {
      throw StateError(currentL.aiBenchmarkUnknownId(id));
    }
    final root = await _cacheRoot();
    final file = File('${root.path}/scenes/$id.$extension');
    if (await _validScene(file, benchmark)) return file;

    final sync = _sync;
    final baseUrl = sync?.serverUrl;
    if (sync == null || !sync.serverReady || baseUrl == null) {
      throw StateError(currentL.aiBenchmarkSignInToDownload);
    }
    final api = _apiFor(baseUrl, sync.authToken);
    final bytes = await api.fetchScene(id);
    if (bytes.length != benchmark.sizeBytes ||
        sha256.convert(bytes).toString() != benchmark.sha256) {
      // Usually the roster is older than the scene (repaired or re-uploaded
      // since), so fetch a fresh one for the retry.
      await refreshFromServer(force: true);
      throw AiBenchmarkApiException(200, currentL.aiBenchmarkIntegrityFailed);
    }
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  /// A scene's cached preview, or null when it hasn't downloaded yet.
  /// Synchronous and backed by an in-memory index so cards never block
  /// `build()` on disk `existsSync()` checks.
  File? previewFile(String id) {
    final cached = _previewFiles[id];
    if (cached != null) return cached;
    if (_diskIndexReady) return null;
    final root = _rootPath;
    if (root == null) return null;
    final webp = File('$root/previews/$id.webp');
    if (webp.existsSync()) {
      _previewFiles[id] = webp;
      return webp;
    }
    final png = File('$root/previews/$id.png');
    if (png.existsSync()) {
      _previewFiles[id] = png;
      return png;
    }
    return null;
  }

  /// Generic tile artwork for a test kind, or null when not cached yet.
  File? fallbackFile(String kind) {
    final name = _manifest.fallbackPreviews[kind];
    if (name == null) return null;
    final cached = _fallbackFiles[name];
    if (cached != null) return cached;
    if (_diskIndexReady) return null;
    final root = _rootPath;
    if (root == null) return null;
    final file = File('$root/fallbacks/$name');
    if (file.existsSync()) {
      _fallbackFiles[name] = file;
      return file;
    }
    return null;
  }

  Future<void>? _diskIndexFuture;

  Future<void> _initDiskIndex() => _diskIndexFuture ??= () async {
    try {
      final root = await _cacheRoot();
      final previewsDir = Directory('${root.path}/previews');
      if (await previewsDir.exists()) {
        final metaFile = File('${previewsDir.path}/meta.json');
        if (await metaFile.exists()) {
          try {
            final decoded = jsonDecode(await metaFile.readAsString());
            if (decoded is Map) {
              for (final entry in decoded.entries) {
                if (entry.key is String && entry.value is String) {
                  _previewMeta[entry.key as String] = entry.value as String;
                }
              }
            }
          } catch (_) {}
        }
        await for (final entity in previewsDir.list()) {
          if (entity is! File) continue;
          final name = entity.uri.pathSegments.last;
          if (name.endsWith('.webp')) {
            final id = name.substring(0, name.length - 5);
            _previewFiles[id] = entity;
          } else if (name.endsWith('.png')) {
            final id = name.substring(0, name.length - 4);
            _previewFiles.putIfAbsent(id, () => entity);
          }
        }
      }
      final fallbacksDir = Directory('${root.path}/fallbacks');
      if (await fallbacksDir.exists()) {
        await for (final entity in fallbacksDir.list()) {
          if (entity is! File) continue;
          final name = entity.uri.pathSegments.last;
          _fallbackFiles[name] = entity;
        }
      }
    } catch (_) {
      // Fall back cleanly if cache dir is unreadable.
    } finally {
      _diskIndexReady = true;
    }
  }();

  void _recordPreviewMeta(String id, String hash) {
    if (_previewMeta[id] == hash) return;
    _previewMeta[id] = hash;
    _metaSaveTimer?.cancel();
    _metaSaveTimer = Timer(const Duration(milliseconds: 400), () async {
      if (_disposed) return;
      try {
        final root = await _cacheRoot();
        final file = File('${root.path}/previews/meta.json');
        await file.parent.create(recursive: true);
        await file.writeAsString(jsonEncode(_previewMeta));
      } catch (_) {}
    });
  }

  /// Each test's best-voted scene ids, best first, as the Tests board last
  /// worked them out from the arena. Kept on disk so the board can pick its
  /// artwork straight away on the next visit instead of waiting for votes.
  Map<String, List<String>> _topVoted = {};
  Future<void>? _topVotedRead;

  // The earlier arena_top.json also included contestants with zero battles.
  static const _topVotedFile = 'arena_rated_top.json';

  /// Null when this test has never been ranked; empty when it had no votes.
  List<String>? topVoted(String kind) => _topVoted[kind];

  Future<void> readTopVoted() => _topVotedRead ??= () async {
    try {
      final root = await _cacheRoot();
      final file = File('${root.path}/$_topVotedFile');
      if (!await file.exists()) return;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return;
      _topVoted = {
        for (final MapEntry(:key, :value) in decoded.entries)
          if (key is String && value is List)
            key: [for (final id in value) ?(id is String ? id : null)],
        ..._topVoted,
      };
    } catch (_) {
      // A lost cache only means waiting for the votes once more.
    }
  }();

  Future<void> saveTopVoted(Map<String, List<String>> fresh) async {
    if (fresh.isEmpty) return;
    _topVoted = {..._topVoted, ...fresh};
    try {
      final root = await _cacheRoot();
      await File(
        '${root.path}/$_topVotedFile',
      ).writeAsString(jsonEncode(_topVoted));
    } catch (_) {
      // Same: an optimisation only.
    }
  }

  // ---- Local storage ------------------------------------------------------

  Future<Directory> _cacheRoot() async {
    final support = await _cacheDirProvider();
    final root = Directory(
      '${support.path}${Platform.pathSeparator}$kAiBenchmarkCacheDir',
    );
    await root.create(recursive: true);
    _rootPath = root.path;
    return root;
  }

  Future<bool> _validScene(File file, AiBenchmark benchmark) async {
    try {
      if (!await file.exists()) return false;
      if (await file.length() != benchmark.sizeBytes) return false;
      if (benchmark.sha256.isEmpty) return true;
      final bytes = await file.readAsBytes();
      return sha256.convert(bytes).toString() == benchmark.sha256;
    } catch (_) {
      return false;
    }
  }

  Future<({AiBenchmarkManifest manifest, String? etag})?> _readCache() async {
    try {
      final root = await _cacheRoot();
      final file = File('${root.path}/manifest.json');
      if (!await file.exists()) return null;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic>) return null;
      final body = decoded['manifest'];
      if (body is! Map<String, dynamic>) return null;
      return (
        manifest: AiBenchmarkManifest.fromJson(body),
        etag: decoded['etag'] as String?,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeCache(AiBenchmarkManifest manifest, String? etag) async {
    try {
      final root = await _cacheRoot();
      await File('${root.path}/manifest.json').writeAsString(
        jsonEncode({
          'etag': etag,
          'manifest': {
            'refreshedAtMs': manifest.refreshedAt?.millisecondsSinceEpoch,
            'fallbackPreviews': manifest.fallbackPreviews,
            'previewHashes': manifest.previewHashes,
            'fallbackHashes': manifest.fallbackHashes,
            'benchmarks': [
              for (final b in manifest.benchmarks)
                {
                  'id': b.id,
                  'kind': b.kind,
                  'model': b.model,
                  'description': b.description,
                  'sizeBytes': b.sizeBytes,
                  'sha256': b.sha256,
                  'updatedAtMs': b.updatedAt?.millisecondsSinceEpoch,
                  'hasPreview': b.hasPreview,
                  'previewSha256': b.previewSha256,
                  'tokenUse': ?b.tokenUse?.toJson(),
                },
            ],
          },
        }),
      );
    } catch (_) {
      // Cache is an optimisation. Failing to write it costs one download on
      // the next launch and nothing else.
    }
  }
}
