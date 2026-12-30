import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../../../l10n/current_l.dart';
import 'mc_api.dart';
import 'mc_credentials.dart';
import 'mc_history.dart';
import 'mc_models.dart';
import 'pmc_extract.dart';

/// Loads a member's Planet Minecraft pages through an embedded browser.
///
/// Supplied by the UI (see `PmcWebViewFetcher`) because only a widget can own
/// a browser engine; the repository just awaits it like any other request.
typedef PmcPageFetcher =
    Future<List<PmcPage>> Function(String member, {int maxPages});

/// Owns the MC Content state: the three platforms, their combined library,
/// and the locally-grown download history behind the trend graphs.
///
/// A separate repository from [AccountOverviewRepository] rather than a
/// bigger one — the two services refresh independently, fail independently
/// and are credentialed independently, exactly like Steam Tools keeps its
/// price tracker and CS2 market apart.
class McContentRepository extends ChangeNotifier {
  McContentRepository({
    ModrinthApi? modrinth,
    CurseForgeApi? curseforge,
    bool? pmcBrowserSupported,
    this.pmcFetcherWait = const Duration(seconds: 15),
  }) : _modrinth = modrinth ?? ModrinthApi(),
       _curseforge = curseforge ?? CurseForgeApi(),
       _pmcBrowserSupported = pmcBrowserSupported ?? _defaultPmcBrowserSupported;

  static bool get _defaultPmcBrowserSupported =>
      !kIsWeb && (Platform.isWindows || Platform.isAndroid || Platform.isMacOS);

  final ModrinthApi _modrinth;
  final CurseForgeApi _curseforge;
  final bool _pmcBrowserSupported;
  final Duration pmcFetcherWait;

  McCredentials _credentials = const McCredentials();
  McCredentials get credentials => _credentials;

  McSnapshot _snapshot = McSnapshot.empty;
  McSnapshot get snapshot => _snapshot;

  McHistoryStore _history = McHistoryStore.inMemory();
  McHistoryStore get history => _history;

  PmcPageFetcher? _pmcFetcher;
  bool _pmcHostMounted = false;
  bool _pmcPendingRefresh = false;
  Completer<void>? _pmcFetcherArrived;

  /// True once a browser engine has offered itself for PMC scraping.
  bool get pmcFetcherReady => _pmcFetcher != null;

  bool _loadStarted = false;
  bool _loaded = false;
  bool get loaded => _loaded;

  bool _refreshing = false;
  bool get refreshing => _refreshing;

  McPlatform? _stage;

  /// Which platform is being fetched right now, for the progress strip.
  McPlatform? get stage => _stage;

  String? _error;
  String? get error => _error;

  bool _disposed = false;
  File? _cacheFile;

  /// True when nothing at all has been configured yet.
  bool get configured => _credentials.hasAny;

  Future<File> _cache() async {
    if (_cacheFile != null) return _cacheFile!;
    final dir = await getApplicationSupportDirectory();
    return _cacheFile = File(
      '${dir.path}${Platform.pathSeparator}luma_mc_snapshot.json',
    );
  }

  /// Tracks whether the widget that hosts the embedded browser is in the tree.
  ///
  /// Called from the host widget's `initState` and `dispose`, so it must not
  /// notify listeners synchronously.
  void setPmcHostMounted(bool mounted) {
    _pmcHostMounted = mounted;
  }

  /// Registers (or clears) the browser-backed PMC fetcher.
  void attachPmcFetcher(PmcPageFetcher? fetcher) {
    _pmcFetcher = fetcher;
    if (fetcher == null) return;
    final arrived = _pmcFetcherArrived;
    _pmcFetcherArrived = null;
    if (arrived != null && !arrived.isCompleted) arrived.complete();
    _notify();
    if (!_refreshing && _shouldRetryPmcOnAttach) {
      _pmcPendingRefresh = false;
      unawaited(_refreshPmc());
    }
  }

  bool get _shouldRetryPmcOnAttach {
    if (!_credentials.hasPmc) return false;
    if (_pmcPendingRefresh) return true;
    final current = _snapshot.resultFor(McPlatform.planetMinecraft);
    if (current.state != McPlatformState.ok) return true;
    return _isStale;
  }

  Future<PmcPageFetcher?> _waitForPmcFetcher() async {
    final ready = _pmcFetcher;
    if (ready != null) return ready;
    final arrived = _pmcFetcherArrived ??= Completer<void>();
    try {
      await arrived.future.timeout(pmcFetcherWait);
    } on TimeoutException {
      return null;
    }
    return _pmcFetcher;
  }

  Future<Map<String, dynamic>?> exportConnection() async {
    final store = await McCredentialStore.load();
    return (await store.read())?.toJson();
  }

  static const _connectionFields = {
    'curseforge': [
      'curseforgeApiKey',
      'curseforgeAuthorId',
      'curseforgeProjectIds',
    ],
    'modrinth': ['modrinthUsername', 'modrinthToken'],
    'planet_minecraft': ['pmcUsername'],
  };

  Future<Map<String, dynamic>?> exportPlatformConnection(
    String platform,
  ) async {
    final all = await exportConnection();
    final data = <String, dynamic>{
      for (final field in _connectionFields[platform]!)
        if (all?.containsKey(field) ?? false) field: all![field],
    };
    return data.isEmpty ? null : data;
  }

  Future<void> importPlatformConnection(
    String platform,
    Map<String, dynamic>? data,
  ) async {
    final merged = await exportConnection() ?? <String, dynamic>{};
    for (final field in _connectionFields[platform]!) {
      merged.remove(field);
      if (data?.containsKey(field) ?? false) merged[field] = data![field];
    }
    await importConnection(merged.isEmpty ? null : merged);
  }

  Future<void> importConnection(Map<String, dynamic>? data) async {
    final credential = data == null
        ? const McCredentials()
        : McCredentials.fromJson(data);
    await load();
    await _connectionBusy?.future;
    final store = await McCredentialStore.load();
    if (data == null) {
      await store.clear();
    } else {
      await store.save(credential);
    }
    final previous = _credentials;
    _credentials = credential;
    _snapshot = McSnapshot.empty;
    _error = null;
    for (final platform in McPlatform.values) {
      Object? identity(McCredentials c) => switch (platform) {
        McPlatform.curseforge => (
          c.curseforgeAuthorId,
          c.curseforgeProjectIds.join(','),
        ),
        McPlatform.modrinth => c.modrinthUsername,
        McPlatform.planetMinecraft => c.pmcUsername,
      };
      if (identity(previous) != identity(credential)) {
        _history.forget(platform.id);
        _history.forgetWithPrefix('project:${platform.id}:');
      }
    }
    await _history.persist();
    await _persist();
    _notify();
    if (configured) unawaitedRefresh();
  }

  Future<void>? _loadTask;
  Completer<void>? _connectionBusy;

  Future<void> load() => _loadTask ??= _load();

  Future<void> _load() async {
    if (_loadStarted) return;
    _loadStarted = true;

    try {
      final store = await McCredentialStore.load();
      _credentials = await store.read() ?? const McCredentials();
    } catch (_) {
      _credentials = const McCredentials();
    }

    _history = await McHistoryStore.load();

    try {
      final file = await _cache();
      if (await file.exists()) {
        final raw = await file.readAsString();
        if (raw.trim().isNotEmpty) {
          _snapshot = McSnapshot.fromJson(
            jsonDecode(raw) as Map<String, dynamic>,
          );
        }
      }
    } catch (_) {
      _snapshot = McSnapshot.empty;
    }

    _loaded = true;
    _notify();

    if (configured && _isStale) unawaitedRefresh();
  }

  /// Download counters move slowly; an hour-old snapshot is fine to open
  /// with, and refreshing more often would only add rate-limit pressure.
  bool get _isStale =>
      DateTime.now().difference(_snapshot.fetchedAt) > const Duration(hours: 1);

  void unawaitedRefresh() {
    refresh().catchError((_) {});
  }

  Future<void> saveCredentials(McCredentials credentials) async {
    final store = await McCredentialStore.load();
    await store.save(credentials);
    final previous = _credentials;
    _credentials = credentials;

    // Dropping a platform must drop its history too, or a later combined
    // chart would silently include an account that is no longer connected.
    for (final platform in McPlatform.values) {
      if (_configuredFor(previous, platform) &&
          !_configuredFor(credentials, platform)) {
        _history.forget(platform.id);
        _history.forgetWithPrefix('project:${platform.id}:');
        _snapshot = _snapshot.withResult(
          McPlatformResult(
            platform: platform,
            state: McPlatformState.notConfigured,
          ),
        );
      }
    }
    await _history.persist();

    _notify();
    await refresh();
  }

  static bool _configuredFor(McCredentials c, McPlatform platform) =>
      switch (platform) {
        McPlatform.curseforge => c.hasCurseforge,
        McPlatform.modrinth => c.hasModrinth,
        McPlatform.planetMinecraft => c.hasPmc,
      };

  /// Adds a CurseForge project to the hand-picked list, resolving a URL or
  /// slug to its numeric id first.
  Future<McProject> trackCurseforgeProject(String input) async {
    final apiKey = _credentials.curseforgeApiKey;
    if (apiKey == null || apiKey.isEmpty) {
      throw McApiException(currentL.accountOverviewCurseforgeNeedKey);
    }
    final slug = CurseForgeApi.slugFromInput(input);
    if (slug == null) {
      throw McApiException(currentL.accountOverviewCurseforgeBadSlug);
    }
    final project = await _curseforge.findBySlug(apiKey, slug);
    if (project == null) {
      throw McApiException(currentL.accountOverviewCurseforgeNoProject(slug));
    }
    if (_credentials.curseforgeProjectIds.contains(project.id)) {
      return project;
    }
    await saveCredentials(
      _credentials.copyWith(
        curseforgeProjectIds: [
          ..._credentials.curseforgeProjectIds,
          project.id,
        ],
      ),
    );
    return project;
  }

  Future<McKeyTestResult> testCurseforgeKey(String apiKey) =>
      _curseforge.testKey(apiKey);

  Future<void> untrackCurseforgeProject(String id) async {
    if (!_credentials.curseforgeProjectIds.contains(id)) return;
    _history.forget('project:${McPlatform.curseforge.id}:$id');
    await saveCredentials(
      _credentials.copyWith(
        curseforgeProjectIds: [
          for (final existing in _credentials.curseforgeProjectIds)
            if (existing != id) existing,
        ],
      ),
    );
  }

  Future<void> disconnect() async {
    try {
      final store = await McCredentialStore.load();
      await store.clear();
    } catch (_) {}
    try {
      final file = await _cache();
      if (await file.exists()) await file.delete();
    } catch (_) {}
    for (final platform in McPlatform.values) {
      _history.forget(platform.id);
      _history.forgetWithPrefix('project:${platform.id}:');
    }
    await _history.persist();
    _credentials = const McCredentials();
    _snapshot = McSnapshot.empty;
    _error = null;
    _notify();
  }

  void clearError() {
    if (_error == null) return;
    _error = null;
    _notify();
  }

  // ---- refreshing -----------------------------------------------------------

  /// Refreshes every configured platform.
  ///
  /// Each one is independent: a bad CurseForge key must not cost the user
  /// their Modrinth numbers, so a failure is recorded against that platform
  /// and the others carry on.
  Future<void> refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    _connectionBusy = Completer<void>();
    _error = null;
    _notify();

    try {
      for (final platform in McPlatform.values) {
        _stage = platform;
        _notify();
        final result = await _fetchPlatform(platform);
        _snapshot = _snapshot.withResult(result);
        _recordHistory(result);
        _notify();
      }

      await _backfillModrinth();

      // If the PMC browser finished starting while the other platforms were
      // being fetched, run the deferred PMC read before ending the refresh.
      if (_pmcPendingRefresh && _pmcFetcher != null && _credentials.hasPmc) {
        _stage = McPlatform.planetMinecraft;
        _notify();
        final result = await _fetchPlatform(McPlatform.planetMinecraft);
        _snapshot = _snapshot.withResult(result);
        _recordHistory(result);
        _notify();
      }

      _snapshot = _snapshot.withFetchedAt(DateTime.now());
      await _history.persist();
      await _persist();
    } catch (e) {
      _error = e.toString();
    } finally {
      _refreshing = false;
      _connectionBusy?.complete();
      _connectionBusy = null;
      _stage = null;
      _notify();
    }
  }

  Future<void> _refreshPmc() async {
    if (_disposed || _refreshing || !_credentials.hasPmc) return;
    _refreshing = true;
    _connectionBusy = Completer<void>();
    _stage = McPlatform.planetMinecraft;
    _error = null;
    _notify();

    try {
      final result = await _fetchPlatform(McPlatform.planetMinecraft);
      _snapshot = _snapshot.withResult(result);
      if (_snapshot.fetchedAt.millisecondsSinceEpoch == 0) {
        _snapshot = _snapshot.withFetchedAt(DateTime.now());
      }
      _recordHistory(result);
      await _history.persist();
      await _persist();
    } catch (e) {
      _error = e.toString();
    } finally {
      _refreshing = false;
      _connectionBusy?.complete();
      _connectionBusy = null;
      _stage = null;
      _notify();
    }
  }

  Future<McPlatformResult> _fetchPlatform(McPlatform platform) async {
    if (!_configuredFor(_credentials, platform)) {
      return McPlatformResult(
        platform: platform,
        state: McPlatformState.notConfigured,
        message: switch (platform) {
          McPlatform.curseforge =>
            _credentials.curseforgeNeedsTarget
                ? currentL.accountOverviewCurseforgeNeedAuthor
                : currentL.accountOverviewCurseforgeNeedKeyToInclude,
          McPlatform.modrinth => currentL.accountOverviewModrinthNeedUsername,
          McPlatform.planetMinecraft => currentL.accountOverviewPmcNeedUsername,
        },
      );
    }

    try {
      return switch (platform) {
        McPlatform.modrinth => await _fetchModrinth(),
        McPlatform.curseforge => await _fetchCurseforge(),
        McPlatform.planetMinecraft => await _fetchPmc(),
      };
    } catch (e) {
      // Keep whatever was last known rather than blanking the platform: a
      // stale number with a warning beats an empty card.
      final previous = _snapshot.resultFor(platform);
      return previous.copyWith(
        state: McPlatformState.failed,
        message: e is McApiException ? e.message : e.toString(),
      );
    }
  }

  Future<McPlatformResult> _fetchModrinth() async {
    final username = _credentials.modrinthUsername!;
    final result = await _modrinth.fetchCreator(
      username,
      token: _credentials.modrinthToken,
    );
    return McPlatformResult(
      platform: McPlatform.modrinth,
      state: McPlatformState.ok,
      creator: result.creator,
      projects: result.projects,
      fetchedAt: DateTime.now(),
    );
  }

  Future<McPlatformResult> _fetchCurseforge() async {
    final apiKey = _credentials.curseforgeApiKey!;
    final projects = <McProject>[];

    final authorId = _credentials.curseforgeAuthorId;
    if (authorId != null && authorId.isNotEmpty) {
      projects.addAll(await _curseforge.fetchAuthorProjects(apiKey, authorId));
    }
    if (_credentials.curseforgeProjectIds.isNotEmpty) {
      final seen = projects.map((p) => p.id).toSet();
      final extra = await _curseforge.fetchProjectsByIds(apiKey, [
        for (final id in _credentials.curseforgeProjectIds)
          if (!seen.contains(id)) id,
      ]);
      projects.addAll(extra);
    }
    projects.sort((a, b) => b.downloads.compareTo(a.downloads));

    return McPlatformResult(
      platform: McPlatform.curseforge,
      state: McPlatformState.ok,
      creator: McCreator(
        platform: McPlatform.curseforge,
        handle: authorId ?? currentL.accountOverviewCurseforgeTrackedProjects,
        url: authorId == null
            ? null
            : 'https://www.curseforge.com/members/$authorId/projects',
      ),
      projects: projects,
      fetchedAt: DateTime.now(),
    );
  }

  Future<McPlatformResult> _fetchPmc() async {
    final member = _credentials.pmcUsername!;
    if (!_pmcBrowserSupported) {
      throw McApiException(currentL.accountOverviewPmcNeedsBrowser);
    }

    var fetcher = _pmcFetcher;
    if (fetcher == null && _pmcHostMounted) {
      fetcher = await _waitForPmcFetcher();
    }
    if (fetcher == null) {
      if (!_pmcHostMounted) {
        // Account Overview preloads MC Content before its tab is opened, and
        // saving a PMC username triggers refresh before the next frame mounts
        // the WebView. Defer until the browser attaches rather than recording
        // a false "not available on this platform" error.
        _pmcPendingRefresh = true;
        return _snapshot.resultFor(McPlatform.planetMinecraft);
      }
      throw McApiException(currentL.pmcBrowserNotReady);
    }

    _pmcPendingRefresh = false;
    final pages = await fetcher(member, maxPages: 4);
    final projects = [for (final page in pages) ...page.projects];
    projects.sort((a, b) => b.views.compareTo(a.views));

    final menu = pages.isEmpty ? const <String, int>{} : pages.first.menuCounts;

    return McPlatformResult(
      platform: McPlatform.planetMinecraft,
      state: McPlatformState.ok,
      creator: McCreator(
        platform: McPlatform.planetMinecraft,
        handle: member,
        url: 'https://www.planetminecraft.com/member/$member/',
        followers: menu['subscribers'] ?? 0,
      ),
      projects: projects,
      fetchedAt: DateTime.now(),
    );
  }

  /// Writes today's totals into the trend store.
  void _recordHistory(McPlatformResult result) {
    if (result.state != McPlatformState.ok) return;

    _history.record(
      result.platform.id,
      downloads: result.downloads,
      followers: result.followers,
      views: result.views,
    );
    for (final project in result.projects) {
      _history.record(
        project.historyKey,
        downloads: project.downloads,
        followers: project.followers,
        views: project.views,
      );
    }
  }

  /// Seeds the Modrinth series with real history from its analytics endpoint.
  ///
  /// Everything else has to grow its own graph day by day, because no API on
  /// CurseForge or PMC will say what yesterday's total was. Modrinth is the
  /// one platform that can answer, so when a token is present its chart
  /// starts full instead of empty.
  Future<void> _backfillModrinth() async {
    final token = _credentials.modrinthToken;
    if (token == null || token.isEmpty) return;

    final result = _snapshot.resultFor(McPlatform.modrinth);
    if (result.state != McPlatformState.ok || result.projects.isEmpty) return;

    final byId = {for (final p in result.projects) p.id: p};
    final gains = await _modrinth.fetchDownloadHistory(
      byId.keys.toList(),
      token: token,
    );
    if (gains.isEmpty) return;

    final combined = <DateTime, int>{};
    for (final entry in gains.entries) {
      final project = byId[entry.key];
      if (project == null) continue;
      _history.backfillFromGains(
        project.historyKey,
        entry.value,
        currentTotal: project.downloads,
      );
      for (final day in entry.value.entries) {
        combined[day.key] = (combined[day.key] ?? 0) + day.value;
      }
    }
    _history.backfillFromGains(
      McPlatform.modrinth.id,
      combined,
      currentTotal: result.downloads,
    );
  }

  Future<void> _persist() async {
    try {
      final file = await _cache();
      await file.writeAsString(jsonEncode(_snapshot.toJson()), flush: true);
    } catch (_) {}
  }

  void _notify() {
    if (_disposed) return;
    notifyListeners();
  }

  /// Puts the repository into a populated state without touching disk or the
  /// network, for widget tests. Nothing in the app calls it.
  @visibleForTesting
  void seedForTest(
    McSnapshot snapshot, {
    McCredentials? credentials,
    McHistoryStore? history,
  }) {
    _credentials = credentials ?? const McCredentials(modrinthUsername: 'octo');
    _snapshot = snapshot;
    if (history != null) _history = history;
    _loadStarted = true;
    _loaded = true;
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    final arrived = _pmcFetcherArrived;
    _pmcFetcherArrived = null;
    if (arrived != null && !arrived.isCompleted) arrived.complete();
    _modrinth.dispose();
    _curseforge.dispose();
    super.dispose();
  }
}
