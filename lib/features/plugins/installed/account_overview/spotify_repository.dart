import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../../l10n/current_l.dart';
import '../../../../security/secure_secret_store.dart';
import 'spotify_api.dart';
import 'spotify_artwork.dart';
import 'spotify_history.dart';
import 'spotify_models.dart';
import 'spotify_oauth.dart';
import 'spotify_stats.dart';
import 'spotify_store.dart';

class SpotifyCredentials {
  const SpotifyCredentials({
    required this.clientId,
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
    required this.displayName,
    this.accountId,
  });

  final String clientId;
  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;
  final String displayName;
  final String? accountId;

  bool get expired =>
      DateTime.now().isAfter(expiresAt.subtract(const Duration(minutes: 1)));

  Map<String, dynamic> toJson() => {
    'clientId': clientId,
    'accessToken': accessToken,
    'refreshToken': refreshToken,
    'expiresAt': expiresAt.toIso8601String(),
    'displayName': displayName,
    'accountId': accountId,
  };

  factory SpotifyCredentials.fromJson(Map<String, dynamic> json) =>
      SpotifyCredentials(
        clientId: json['clientId'] as String,
        accessToken: json['accessToken'] as String,
        refreshToken: json['refreshToken'] as String,
        expiresAt: DateTime.parse(json['expiresAt'] as String),
        displayName: json['displayName'] as String? ?? '',
        accountId: json['accountId'] as String?,
      );
}

class SpotifyRepository extends ChangeNotifier {
  SpotifyRepository({
    SpotifyApi? api,
    SpotifyOAuth? oauth,
    SecureSecretStore? secrets,
    SpotifyStore? store,
    SpotifyArtwork? artwork,
  }) : _api = api ?? SpotifyApi(),
       _oauth = oauth ?? SpotifyOAuth(),
       _secrets = secrets ?? SecureSecretStore.instance {
    _store = store ?? SpotifyStore(secrets: _secrets);
    this.artwork =
        artwork ??
        SpotifyArtwork(
          store: _store,
          findArtist: (name) async => (await _withToken(
            (token) => _api.findArtist(token, name),
          ))?.imageUrl,
          findTrack: (name, artist) async => (await _withToken(
            (token) => _api.findTrack(token, name, artist),
          ))?.imageUrl,
        );
  }

  static const _storageKey = 'account_overview.spotify';
  static const _legacyHistoryKey = 'account_overview.spotify.local_history';
  static const _historyFile = 'spotify_history';

  /// Up to this many plays are added up on the spot; more go to an isolate.
  static const _quickPlays = 4000;
  static String _minutesKey(String accountId) =>
      'account_overview.spotify.minutes.$accountId';
  final SpotifyApi _api;
  final SpotifyOAuth _oauth;
  final SecureSecretStore _secrets;
  late final SpotifyStore _store;
  late final SpotifyArtwork artwork;

  SpotifyCredentials? _credentials;
  SpotifyCredentials? get credentials => _credentials;
  bool get connected => _credentials != null;
  SpotifySnapshot? _snapshot;
  SpotifySnapshot? get snapshot => _snapshot;
  SpotifyHistory? _history;
  SpotifyHistory? get history => _history;
  SpotifyLegacyHistory? _legacyHistory;

  bool get hasHistory => _history != null || _legacyHistory != null;

  /// The import predates covers and charts, and holds too little to make
  /// them from.
  bool get historyIsOutdated => _history == null && _legacyHistory != null;

  final _stats = <(String, SpotifySort), SpotifyStats>{};
  final _pendingStats = <(String, SpotifySort)>{};

  /// The stats over [period] of the history. Null while they are still being
  /// worked out, with a notification to follow, or without any history.
  SpotifyStats? statsFor(String period, SpotifySort sort) {
    final history = _history;
    if (history == null) return _legacyHistory?.stats(period);
    final key = (period, sort);
    final known = _stats[key];
    if (known != null) return known;
    if (history.length <= _quickPlays) {
      return _stats[key] = history.stats(period, sort: sort);
    }
    if (_pendingStats.add(key)) unawaited(_computeStats(history, key));
    return null;
  }

  Future<void> _computeStats(
    SpotifyHistory history,
    (String, SpotifySort) key,
  ) async {
    try {
      final stats = await compute(_statsOf, (history, key.$1, key.$2));
      if (identical(history, _history)) _stats[key] = stats;
    } finally {
      _pendingStats.remove(key);
      _notify();
    }
  }

  void _setHistory(SpotifyHistory? history) {
    _history = history;
    _legacyHistory = null;
    _stats.clear();
  }

  bool _updatingHistory = false;
  bool get updatingHistory => _updatingHistory;
  bool _loaded = false;
  bool get loaded => _loaded;
  bool _loading = false;
  bool get loading => _loading;
  String? _error;
  String? get error => _error;
  final List<String> _warnings = [];
  List<String> get warnings => List.unmodifiable(_warnings);
  String _timeRange = 'medium_term';
  String get timeRange => _timeRange;
  SpotifyListeningTotal _listeningTotal = SpotifyListeningTotal.empty;
  SpotifyListeningTotal get listeningTotal => _listeningTotal;
  String? _listeningAccountId;
  bool _disposed = false;
  int _generation = 0;
  int _connectGeneration = 0;
  Future<void> _storageQueue = Future.value();

  Future<void> _enqueue(Future<void> Function() operation) {
    final next = _storageQueue.then((_) => operation());
    _storageQueue = next.catchError((Object _) {});
    return next;
  }

  Future<Map<String, dynamic>?> exportConnection() async {
    await _storageQueue;
    final raw = await _secrets.read(_storageKey);
    return raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
  }

  Future<void> importConnection(Map<String, dynamic>? data) async {
    final credential = data == null ? null : SpotifyCredentials.fromJson(data);
    await load();
    await cancelConnect();
    _generation++;
    await _enqueue(
      () => data == null
          ? _secrets.delete(_storageKey)
          : _secrets.write(_storageKey, jsonEncode(credential!.toJson())),
    );
    _credentials = credential;
    _snapshot = null;
    _listeningAccountId = null;
    _listeningTotal = SpotifyListeningTotal.empty;
    _loading = false;
    _error = null;
    _warnings.clear();
    _notify();
    if (connected) unawaitedRefresh();
  }

  Future<void>? _loadTask;
  Future<void> load() => _loadTask ??= _load();

  Future<void> _load() async {
    if (_loaded) return;
    try {
      final raw = await _secrets.read(_storageKey);
      if (raw != null) {
        _credentials = SpotifyCredentials.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
      }
    } catch (e) {
      _error = currentL.accountOverviewSpotifyReadSavedFailed('$e');
    }
    try {
      final saved = await _store.read(_historyFile);
      if (saved != null) {
        _setHistory(await compute(SpotifyHistory.decode, saved));
      } else if (await _secrets.read(_legacyHistoryKey) case final raw?) {
        _legacyHistory = SpotifyLegacyHistory.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
      }
    } catch (_) {
      _error ??= currentL.spotifyHistoryReadFailed;
    }
    artwork.searchable = connected;
    unawaited(artwork.load());
    _loaded = true;
    _notify();
    if (connected) unawaitedRefresh();
  }

  Future<void> importHistory(
    Uint8List bytes, {
    required bool zip,
    bool replace = true,
  }) => importHistoryFiles([(bytes: bytes, zip: zip)], replace: replace);

  Future<void> importHistoryFiles(
    List<({Uint8List bytes, bool zip})> files, {
    bool replace = true,
  }) async {
    if (files.isEmpty) return;
    await _updateHistory(
      () => compute(_importHistoryFiles, (files, _history, replace)),
    );
    if (connected) unawaitedRefresh();
  }

  Future<void> clearHistory() async {
    await _updateHistory(() async => null);
    await artwork.clear();
  }

  Future<void> _updateHistory(Future<SpotifyHistory?> Function() update) async {
    if (_updatingHistory) return;
    _updatingHistory = true;
    _notify();
    try {
      await load();
      final history = await update();
      await _saveHistory(history);
      await _enqueue(() => _secrets.delete(_legacyHistoryKey));
      _setHistory(history);
    } finally {
      _updatingHistory = false;
      _notify();
    }
  }

  Future<void> _saveHistory(SpotifyHistory? history) => _enqueue(
    () async => history == null
        ? await _store.delete(_historyFile)
        : await _store.write(
            _historyFile,
            await compute(_encodeHistory, history),
          ),
  );

  /// Carries on the imported history with what the account played since.
  Future<void> _addLivePlays(Iterable<SpotifyPlay> plays) async {
    final history = _history;
    if (history == null || _updatingHistory) return;
    final updated = history.withLive(plays);
    if (identical(updated, history)) return;
    _setHistory(updated);
    _notify();
    await _saveHistory(updated);
  }

  Future<void> connect(String clientId) async {
    final id = clientId.trim();
    if (id.isEmpty) {
      throw SpotifyOAuthException(currentL.accountOverviewSpotifyEnterClientId);
    }
    final generation = ++_connectGeneration;
    final tokens = await _oauth.authorize(id);
    _checkConnect(generation);
    final profile = await _api.profile(tokens.accessToken);
    _checkConnect(generation);
    final refreshToken = tokens.refreshToken;
    if (refreshToken == null || refreshToken.isEmpty) {
      throw SpotifyOAuthException(
        currentL.accountOverviewSpotifyNoRefreshToken,
      );
    }
    final credentials = SpotifyCredentials(
      clientId: id,
      accessToken: tokens.accessToken,
      refreshToken: refreshToken,
      expiresAt: tokens.expiresAt,
      displayName:
          profile['display_name'] as String? ??
          profile['id'] as String? ??
          currentL.accountOverviewSpotifyAccountDefault,
      accountId: profile['id'] as String?,
    );
    final oldAccountId = _credentials?.accountId;
    await _enqueue(() async {
      _checkConnect(generation);
      final previous = _credentials;
      await _secrets.write(_storageKey, jsonEncode(credentials.toJson()));
      if (_disposed || generation != _connectGeneration) {
        if (previous == null) {
          await _secrets.delete(_storageKey);
        } else {
          await _secrets.write(_storageKey, jsonEncode(previous.toJson()));
        }
        _checkConnect(generation);
      }
      _generation++;
      _loading = false;
      _credentials = credentials;
      _listeningAccountId = null;
      _listeningTotal = SpotifyListeningTotal.empty;
      _snapshot = null;
      _error = null;
    });
    if (oldAccountId != null && oldAccountId != credentials.accountId) {
      await _enqueue(() => _secrets.delete(_minutesKey(oldAccountId)));
    }
    _notify();
    await refresh();
  }

  Future<void> cancelConnect() async {
    _connectGeneration++;
    await _oauth.cancelAuthorization();
  }

  void _checkConnect(int generation) {
    if (_disposed || generation != _connectGeneration) {
      throw SpotifyOAuthException(currentL.syncOAuthSignInCancelled);
    }
  }

  Future<void> disconnect() async {
    await cancelConnect();
    _generation++;
    final accountId = _credentials?.accountId ?? _listeningAccountId;
    if (accountId != null) {
      await _enqueue(() => _secrets.delete(_minutesKey(accountId)));
    }
    await _enqueue(() => _secrets.delete(_storageKey));
    _loading = false;
    _credentials = null;
    _snapshot = null;
    _listeningAccountId = null;
    _listeningTotal = SpotifyListeningTotal.empty;
    _error = null;
    _warnings.clear();
    _notify();
  }

  void setTimeRange(String range) {
    if (!const ['short_term', 'medium_term', 'long_term'].contains(range) ||
        range == _timeRange) {
      return;
    }
    _timeRange = range;
    _notify();
    unawaitedRefresh();
  }

  void clearError() {
    _error = null;
    _notify();
  }

  void unawaitedRefresh() => refresh().catchError((Object _) {});

  Future<String> _token({bool force = false}) async {
    final credentials = _credentials;
    final generation = _generation;
    if (credentials == null) {
      throw SpotifyOAuthException(currentL.accountOverviewSpotifyNotConnected);
    }
    if (!force && !credentials.expired) return credentials.accessToken;
    final tokens = await _oauth.refresh(
      credentials.clientId,
      credentials.refreshToken,
    );
    if (generation != _generation || !identical(_credentials, credentials)) {
      throw SpotifyOAuthException(
        currentL.accountOverviewSpotifyConnectionChanged,
      );
    }
    final updated = SpotifyCredentials(
      clientId: credentials.clientId,
      accessToken: tokens.accessToken,
      refreshToken: tokens.refreshToken ?? credentials.refreshToken,
      expiresAt: tokens.expiresAt,
      displayName: credentials.displayName,
      accountId: credentials.accountId,
    );
    await _enqueue(() async {
      if (generation != _generation) {
        throw SpotifyOAuthException(
          currentL.accountOverviewSpotifyConnectionChanged,
        );
      }
      await _secrets.write(_storageKey, jsonEncode(updated.toJson()));
    });
    if (generation != _generation) {
      throw SpotifyOAuthException(
        currentL.accountOverviewSpotifyConnectionChanged,
      );
    }
    _credentials = updated;
    _notify();
    return updated.accessToken;
  }

  Future<T> _withToken<T>(Future<T> Function(String) read) async {
    final token = await _token();
    try {
      return await read(token);
    } on SpotifyApiException catch (e) {
      if (e.statusCode != 401) rethrow;
      return read(await _token(force: true));
    }
  }

  Future<void> _loadListeningTotal(String accountId) async {
    if (_listeningAccountId == accountId) return;
    final raw = await _secrets.read(_minutesKey(accountId));
    _listeningTotal = raw == null
        ? SpotifyListeningTotal.empty
        : SpotifyListeningTotal.fromJson(
            jsonDecode(raw) as Map<String, dynamic>,
          );
    _listeningAccountId = accountId;
  }

  Future<void> _countRecentPlays(
    String accountId,
    SpotifyRecentPage firstPage,
    int generation,
  ) async {
    final previous = _listeningTotal;
    final plays = <SpotifyPlay>[];
    var page = firstPage;
    DateTime? before;
    while (true) {
      plays.addAll(page.plays);
      if (page.plays.isEmpty) break;
      final oldest = page.plays
          .map((play) => play.playedAt)
          .reduce((a, b) => a.isBefore(b) ? a : b);
      if (before != null && !oldest.isBefore(before)) {
        throw SpotifyApiException(
          currentL.accountOverviewSpotifyPaginationStalled,
          200,
        );
      }
      if (previous.lastPlayedAt != null &&
          !oldest.isAfter(previous.lastPlayedAt!)) {
        break;
      }
      if (!page.hasMore) {
        if (previous.lastPlayedAt != null) {
          _warnings.add(currentL.accountOverviewSpotifyHistoryGap);
        }
        break;
      }
      before = oldest;
      page = await _withToken(
        (token) => _api.recentPage(token, before: before),
      );
    }
    if (generation != _generation) return;
    try {
      await _addLivePlays(plays);
    } catch (e) {
      _warnings.add(currentL.accountOverviewSpotifyWarningRecentPlays('$e'));
    }
    if (generation != _generation) return;
    final unique = <int, SpotifyPlay>{
      for (final play in plays) play.playedAt.millisecondsSinceEpoch: play,
    };
    final updated = previous.add(unique.values);
    if (identical(updated, previous)) return;
    await _enqueue(
      () =>
          _secrets.write(_minutesKey(accountId), jsonEncode(updated.toJson())),
    );
    if (generation != _generation) return;
    _listeningTotal = updated;
    _notify();
  }

  Future<void> refresh() async {
    if (!connected || _loading) return;
    _loading = true;
    _error = null;
    _warnings.clear();
    _notify();
    final range = _timeRange;
    final generation = _generation;
    try {
      final profile = await _withToken(_api.profile);
      final accountId = profile['id'] as String?;
      if (accountId != null) {
        try {
          await _loadListeningTotal(accountId);
        } catch (e) {
          _warnings.add(
            currentL.accountOverviewSpotifyWarningListeningTotal('$e'),
          );
        }
      }
      Future<T> optional<T>(
        String label,
        Future<T> Function(String) read,
        T fallback,
      ) async {
        try {
          return await _withToken(read);
        } catch (e) {
          _warnings.add(
            currentL.accountOverviewSpotifyWarningLabeled(label, '$e'),
          );
          return fallback;
        }
      }

      final artists = await optional(
        currentL.accountOverviewSpotifyTopArtists,
        (token) => _api.top(token, 'artists', range),
        <SpotifyItem>[],
      );
      final tracks = await optional(
        currentL.accountOverviewSpotifyTopTracks,
        (token) => _api.top(token, 'tracks', range),
        <SpotifyItem>[],
      );
      var recent = <SpotifyItem>[];
      try {
        final page = await _withToken((token) => _api.recentPage(token));
        recent = page.plays.take(20).map((play) => play.item).toList();
        if (accountId != null && _listeningAccountId == accountId) {
          try {
            await _countRecentPlays(accountId, page, generation);
          } catch (e) {
            _warnings.add(
              currentL.accountOverviewSpotifyWarningListeningTotal('$e'),
            );
          }
        }
      } catch (e) {
        _warnings.add(currentL.accountOverviewSpotifyWarningRecentPlays('$e'));
      }
      final saved = await optional<int?>(
        currentL.accountOverviewSpotifySavedTracks,
        (token) => _api.total(token, '/me/tracks'),
        null,
      );
      final playlists = await optional<int?>(
        currentL.accountOverviewSpotifyPlaylists,
        (token) => _api.total(token, '/me/playlists'),
        null,
      );
      if (generation != _generation) return;
      _snapshot = SpotifySnapshot(
        displayName:
            profile['display_name'] as String? ??
            profile['id'] as String? ??
            currentL.accountOverviewSpotifyAccountDefault,
        profileUrl: (profile['external_urls'] as Map?)?['spotify'] as String?,
        imageUrl: SpotifyItem.firstImage(profile['images']),
        followers: ((profile['followers'] as Map?)?['total'] as num?)?.toInt(),
        topArtists: artists,
        topTracks: tracks,
        recentTracks: recent,
        savedTracks: saved,
        playlists: playlists,
        fetchedAt: DateTime.now(),
        timeRange: range,
      );
    } catch (e) {
      if (generation == _generation) {
        _error = currentL.accountOverviewSpotifyRefreshFailed('$e');
      }
    } finally {
      if (generation == _generation) {
        _loading = false;
        _notify();
        if (range != _timeRange) unawaitedRefresh();
      }
    }
  }

  void seedForTest(SpotifySnapshot snapshot) {
    _credentials = SpotifyCredentials(
      clientId: 'test',
      accessToken: 'test',
      refreshToken: 'test',
      expiresAt: DateTime.now().add(const Duration(hours: 1)),
      displayName: snapshot.displayName,
    );
    _snapshot = snapshot;
    _timeRange = snapshot.timeRange;
    _loaded = true;
    _notify();
  }

  @visibleForTesting
  void seedHistoryForTest(SpotifyHistory history) {
    _setHistory(history);
    _loaded = true;
    _notify();
  }

  void _notify() {
    if (_disposed) return;
    artwork.searchable = connected;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _connectGeneration++;
    artwork.dispose();
    _api.dispose();
    _oauth.dispose();
    super.dispose();
  }
}

SpotifyHistory _importHistoryFiles(
  (List<({Uint8List bytes, bool zip})>, SpotifyHistory?, bool) input,
) {
  final (files, current, replace) = input;
  final imported = SpotifyHistory.parseFiles(files);
  if (current == null) return imported;
  return replace ? imported.withLiveFrom(current) : current.merge(imported);
}

Uint8List _encodeHistory(SpotifyHistory history) => history.encode();

SpotifyStats _statsOf((SpotifyHistory, String, SpotifySort) input) =>
    input.$1.stats(input.$2, sort: input.$3);
