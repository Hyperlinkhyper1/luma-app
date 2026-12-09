import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../../../../l10n/current_l.dart';
import '../../../../settings/settings_controller.dart';
import '../../../../storage/storage_guard.dart';
import '../../../../sync/server_access.dart';
import '../../../../sync/sync_service.dart';
import 'data/steam_database.dart';
import 'itad_api.dart';
import 'steam_api.dart';
import 'steam_credentials.dart';
import 'steam_models.dart';
import 'steam_requirements.dart';

/// Owns the Steam library, the store details fetched for it, and the price
/// history read (through the luma server) from IsThereAnyDeal.
class SteamRepository extends ChangeNotifier {
  SteamRepository(
    this._db, {
    this.sync,
    this.settings,
    SteamApi? api,
    ItadApi Function(String baseUrl, String? token)? itadApiFactory,
    SteamCredentialStore? credentialStore,
  }) : _api = api ?? SteamApi(),
       _itadApiFactory =
           itadApiFactory ??
           ((baseUrl, token) => ItadApi(baseUrl: baseUrl, authToken: token)),
       _store = credentialStore {
    _activeCurrencyCode = preferredCurrencyCode;
    settings?.addListener(_onPricingChanged);
  }

  final SteamDatabase _db;
  final SteamApi _api;
  final SettingsController? settings;
  String? _activeCurrencyCode;
  bool _disposed = false;
  final ItadApi Function(String baseUrl, String? token) _itadApiFactory;

  /// Null in tests that never touch the network. Price history needs this â€”
  /// it is read through the luma server's IsThereAnyDeal proxy, using an
  /// operator-configured key, so nobody has to register for one of their
  /// own. The library and store details never touch it at all.
  final SyncService? sync;
  SteamCredentialStore? _store;

  SteamCredentials? _credentials;
  bool _loaded = false;
  bool _connecting = false;
  bool _syncing = false;
  String? _error;
  DateTime? _lastSyncAt;

  /// Games whose store page is being fetched right now, so each detail page
  /// can show its own spinner without a rebuild storm across the grid.
  final Set<(int, String)> _fetching = {};

  /// Games whose ITAD history is in flight, tracked separately: the store
  /// page and the history arrive independently and each has its own spinner.
  final Set<(int, String)> _fetchingHistory = {};

  /// How far through a full price refresh we are, for the progress line.
  int _priceChecked = 0;
  int _priceTotal = 0;
  bool _cancelPriceRefresh = false;
  Future<void>? _priceRefresh;

  SteamDatabase get db => _db;

  /// False until [load] has run â€” the UI shows nothing rather than flashing
  /// the connect form at someone who is already connected.
  bool get loaded => _loaded;
  bool get connected => _credentials?.isComplete ?? false;
  SteamCredentials? get credentials => _credentials;
  bool get connecting => _connecting;
  bool get syncing => _syncing;
  String? get error => _error;
  DateTime? get lastSyncAt => _lastSyncAt;
  int get priceChecked => _priceChecked;
  int get priceTotal => _priceTotal;
  bool get refreshingPrices => _priceTotal > 0;

  bool isFetchingDetails(int appId) => _fetching.contains((appId, countryCode));
  bool isFetchingHistory(int appId) =>
      _fetchingHistory.contains((appId, countryCode));

  /// Whether this device can even attempt to fetch price history: it needs
  /// a signed-in, approved luma account, because that is what the server's
  /// IsThereAnyDeal proxy is gated behind. The library and store details
  /// need none of this.
  bool get canFetchHistory => sync?.serverReady ?? false;

  Stream<List<SteamGame>> watchTrackedGames() => _db.watchTrackedGames();
  Stream<SteamGame?> watchGame(int appId) => _db.watchGame(appId);
  Stream<List<SteamPricePoint>> watchPriceHistory(int appId) =>
      _db.watchPriceHistory(appId);

  bool _matchesCountry(String? cached, String country) =>
      cached == country ||
      (cached == null && settings?.pricingCurrency == null);

  bool hasCurrentHistory(SteamGame game) =>
      _matchesCountry(game.historyCountry, countryCode);

  String? get preferredCurrencyCode => settings?.pricingCurrency?.code;

  SteamGame currentStorePrices(SteamGame game) =>
      _matchesCountry(game.detailsCountry, countryCode)
      ? game
      : game.copyWith(
          isFree: false,
          lastPriceCents: const Value(null),
          lastInitialCents: const Value(null),
          lastDiscountPercent: const Value(null),
          currency: const Value(null),
          detailsFetchedAt: const Value(null),
        );

  Future<SteamCredentialStore> _credentialStore() async =>
      _store ??= await SteamCredentialStore.load();

  /// Reads the saved credentials. Safe to call more than once.
  Future<void> load() async {
    if (_loaded) return;
    try {
      _credentials = await (await _credentialStore()).read();
    } catch (_) {
      _credentials = null;
    }
    _loaded = true;
    notifyListeners();
    if (settings != null) unawaited(_refreshCachedPrices());
  }

  void clearError() {
    if (_error == null) return;
    _error = null;
    notifyListeners();
  }

  /// Verifies the key and id by actually reading the library with them, then
  /// saves both.
  ///
  /// Storing credentials that turn out not to work would leave the plugin
  /// looking connected and failing on every screen, so nothing is written
  /// until Steam has answered.
  Future<bool> connect({
    required String apiKey,
    required String steamIdOrUrl,
  }) async {
    if (_connecting) return false;
    _connecting = true;
    _error = null;
    notifyListeners();

    try {
      final key = apiKey.trim();
      if (key.isEmpty) {
        throw SteamApiException(currentL.steamRepoEnterApiKey);
      }
      final steamId = await _api.resolveSteamId(steamIdOrUrl, apiKey: key);
      final games = await _api.ownedGames(apiKey: key, steamId: steamId);

      final credentials = SteamCredentials(apiKey: key, steamId: steamId);
      await (await _credentialStore()).save(credentials);
      _credentials = credentials;

      await _syncLibrary(games);
      _lastSyncAt = DateTime.now();
      return true;
    } on SteamApiException catch (e) {
      _error = e.message;
      return false;
    } catch (e) {
      _error = currentL.steamRepoConnectFailed(e.toString());
      return false;
    } finally {
      _connecting = false;
      notifyListeners();
    }
  }

  /// Forgets the Steam account. Everything already tracked â€” whether it
  /// came from this account's library or from a search â€” stays tracked;
  /// connecting Steam was only ever a bulk way to add to that list, so
  /// losing the connection is not a reason to lose what was added with it.
  Future<void> disconnect() async {
    await (await _credentialStore()).clear();
    _credentials = null;
    _lastSyncAt = null;
    _error = null;
    notifyListeners();
  }

  /// Reads the account's Steam library and folds it into the tracked list.
  Future<void> refreshLibrary() async {
    final credentials = _credentials;
    if (credentials == null || _syncing) return;
    _syncing = true;
    _error = null;
    notifyListeners();

    try {
      final games = await _api.ownedGames(
        apiKey: credentials.apiKey,
        steamId: credentials.steamId,
      );
      await _syncLibrary(games);
      _lastSyncAt = DateTime.now();
    } on SteamApiException catch (e) {
      _error = e.message;
    } catch (e) {
      _error = currentL.steamRepoRefreshFailed(e.toString());
    } finally {
      _syncing = false;
      notifyListeners();
    }
  }

  Future<void> _syncLibrary(List<SteamLibraryGame> games) async {
    await _db.syncOwnedLibrary([
      for (final g in games)
        (appId: g.appId, name: g.name, playtimeMinutes: g.playtimeMinutes),
    ]);
    StorageGuard.instance.scheduleRefresh();
  }

  /// Steam's public store search â€” no key or connected account needed. This
  /// is the plugin's main way to start tracking a game.
  Future<List<SteamSearchResult>> search(String term) =>
      _api.search(term, countryCode: countryCode);

  /// Starts tracking [appId], then fetches its store page right away so the
  /// new tile has a price instead of sitting blank until the next open.
  Future<void> trackGame({required int appId, required String name}) async {
    await _db.addTrackedGame(appId: appId, name: name);
    StorageGuard.instance.scheduleRefresh();
    unawaited(ensureDetails(appId, force: true));
    if (canFetchHistory) unawaited(ensureHistory(appId));
  }

  /// Stops tracking a game entirely, including its price history.
  Future<void> untrackGame(int appId) async {
    await _db.removeTrackedGame(appId);
    StorageGuard.instance.scheduleRefresh();
  }

  /// How long a store page is considered current. Descriptions and system
  /// requirements almost never change; the price is the part worth
  /// re-reading, and [refreshAllPrices] does that on demand.
  static const _detailsFreshness = Duration(hours: 12);

  /// Fetches the store page for [appId] if it has never been read or has
  /// gone stale, and records the price if it moved.
  Future<void> ensureDetails(int appId, {bool force = false}) async {
    final country = countryCode;
    final request = (appId, country);
    if (!_fetching.add(request)) return;

    var started = false;
    try {
      if (!force) {
        final existing = await (_db.select(
          _db.steamGames,
        )..where((g) => g.appId.equals(appId))).getSingleOrNull();
        final fetchedAt = existing?.detailsFetchedAt;
        if (fetchedAt != null &&
            _matchesCountry(existing?.detailsCountry, country) &&
            DateTime.now().difference(fetchedAt) < _detailsFreshness) {
          return;
        }
      }
      if (_disposed || country != countryCode) return;
      started = true;
      notifyListeners();
      await _fetchDetails(appId, country);
    } on SteamApiException catch (e) {
      _error = e.message;
    } catch (_) {
      // A single unreadable store page is not worth an error banner; the
      // page falls back to what the library already knows.
    } finally {
      _fetching.remove(request);
      if (started && !_disposed) notifyListeners();
    }
  }

  Future<void> _fetchDetails(int appId, String country) async {
    final details = await _api.appDetails(appId, countryCode: country);
    if (details == null || _disposed || country != countryCode) return;
    final price = details.price;

    await (_db.update(
      _db.steamGames,
    )..where((g) => g.appId.equals(details.appId))).write(
      SteamGamesCompanion(
        name: Value(details.name),
        shortDescription: Value(details.shortDescription),
        headerImage: Value(details.headerImage),
        backgroundImage: Value(details.backgroundImage),
        tags: Value(details.tags.join('\n')),
        requirements: Value(encodeSteamRequirements(details.requirements)),
        developers: Value(details.developers.join(', ')),
        publishers: Value(details.publishers.join(', ')),
        releaseDate: Value(details.releaseDate),
        metacritic: Value(details.metacritic),
        isFree: Value(details.isFree),
        onWindows: Value(details.windows),
        onMac: Value(details.mac),
        onLinux: Value(details.linux),
        lastPriceCents: Value(price?.finalCents),
        lastInitialCents: Value(price?.initialCents),
        lastDiscountPercent: Value(price?.discountPercent),
        currency: Value(price?.currency),
        detailsFetchedAt: Value(DateTime.now()),
        detailsCountry: Value(country),
      ),
    );
  }

  /// How long a cached ITAD history stays good before it is refetched.
  static const _historyFreshness = Duration(hours: 12);

  /// Pulls the game's Steam price history from IsThereAnyDeal, through the
  /// luma server, unless a recent copy is already cached.
  ///
  /// Does nothing without a signed-in, approved account â€” the chart shows a
  /// sign-in prompt rather than an error, since the rest of the plugin works
  /// fine without one. If the account is fine but the operator simply hasn't
  /// configured a server-side ITAD key, that surfaces as an ordinary error
  /// message instead (see ItadApi's 404 handling).
  Future<void> ensureHistory(int appId, {bool force = false}) async {
    final syncService = sync;
    final baseUrl = syncService?.serverUrl;
    if (syncService == null || !syncService.serverReady || baseUrl == null) {
      return;
    }
    final country = countryCode;
    final request = (appId, country);
    if (_fetchingHistory.contains(request)) return;

    final row = await (_db.select(_db.steamGames)
          ..where((g) => g.appId.equals(appId)))
        .getSingleOrNull();
    if (row == null) return;
    if (_disposed || country != countryCode) return;

    if (!force) {
      // ITAD has already said it does not carry this game; asking again on
      // every open would spend a round trip to be told the same thing.
      if (row.itadUnknown) return;
      final fetchedAt = row.historyFetchedAt;
      if (fetchedAt != null &&
          _matchesCountry(row.historyCountry, country) &&
          DateTime.now().difference(fetchedAt) < _historyFreshness) {
        return;
      }
    }

    if (!_fetchingHistory.add(request)) return;
    notifyListeners();
    final itad = _itadApiFactory(baseUrl, syncService.authToken);

    try {
      var gameId = row.itadId;
      if (gameId == null || force) {
        gameId = await itad.lookupGameId(appId);
        if (_disposed || country != countryCode) return;
        if (gameId == null) {
          await (_db.update(_db.steamGames)
                ..where((g) => g.appId.equals(appId)))
              .write(SteamGamesCompanion(
            itadUnknown: const Value(true),
            historyFetchedAt: Value(DateTime.now()),
          ));
          return;
        }
      }

      final (history, overview) = await (
        itad.steamPriceHistory(gameId, country: country),
        itad.overview(gameId, country: country),
      ).wait;
      if (_disposed || country != countryCode) return;
      final currency = preferredCurrencyCode;
      final lowest = currency == null || overview?.currency == currency
          ? overview
          : null;

      await _db.transaction(() async {
        await _db.replacePriceHistory(appId, [
          for (final point in history)
            if (currency == null || point.currency == currency)
              SteamPricePointsCompanion.insert(
                appId: appId,
                observedAt: point.timestamp,
                finalCents: point.finalCents,
                initialCents: point.regularCents,
                discountPercent: Value(point.cut),
                currency: point.currency,
              ),
        ]);
        await (_db.update(
          _db.steamGames,
        )..where((g) => g.appId.equals(appId))).write(
          SteamGamesCompanion(
            itadId: Value(gameId),
            itadUnknown: const Value(false),
            lowestEverCents: Value(lowest?.lowestCents),
            lowestEverAt: Value(lowest?.lowestAt),
            historyFetchedAt: Value(DateTime.now()),
            historyCountry: Value(country),
          ),
        );
      });
      StorageGuard.instance.scheduleRefresh();
    } on ServerAccessDeniedException {
      // The gate shut between the check above and the request. Nothing to
      // report â€” the UI already reflects "not signed in".
    } on ItadApiException catch (e) {
      _error = e.message;
    } catch (_) {
      // One unreadable history is not worth an error banner.
    } finally {
      itad.close();
      _fetchingHistory.remove(request);
      if (!_disposed) notifyListeners();
    }
  }

  /// Steam's store API allows roughly 200 requests per five minutes per
  /// address. A full refresh spaces its calls to stay well inside that, so a
  /// large library takes a while rather than getting the device throttled.
  static const _storeCallSpacing = Duration(milliseconds: 1600);

  /// Re-reads every tracked game's current Steam price, one at a time.
  /// Needs no Steam connection at all â€” the store API behind it is keyless.
  ///
  /// This is the price on the tracked-games tiles, which comes from Steam
  /// itself rather than ITAD â€” Steam is authoritative for what a game costs
  /// on Steam right now. The chart's history is a separate concern; see
  /// [ensureHistory].
  Future<void> refreshAllPrices() => _startPriceRefresh();

  Future<void> _startPriceRefresh({bool cachedOnly = false}) =>
      _priceRefresh ??= _refreshPrices(
        countryCode,
        cachedOnly: cachedOnly,
      ).whenComplete(() => _priceRefresh = null);

  void _onPricingChanged() {
    final currency = preferredCurrencyCode;
    if (currency == _activeCurrencyCode) return;
    _activeCurrencyCode = currency;
    notifyListeners();
    unawaited(_refreshCachedPrices());
  }

  Future<void> _refreshCachedPrices() async {
    try {
      await _priceRefresh;
      if (!_disposed) await _startPriceRefresh(cachedOnly: true);
    } catch (_) {
      // The manual refresh is still available if the cache cannot be read.
    }
  }

  Future<void> _refreshPrices(
    String country, {
    required bool cachedOnly,
  }) async {
    final stored = await _db.watchTrackedGames().first;
    final games = cachedOnly
        ? stored
              .where(
                (game) =>
                    game.detailsFetchedAt != null &&
                    !_matchesCountry(game.detailsCountry, country),
              )
              .toList()
        : stored;
    if (_disposed || games.isEmpty || country != countryCode) return;

    _cancelPriceRefresh = false;
    _priceChecked = 0;
    _priceTotal = games.length;
    _error = null;
    notifyListeners();

    try {
      for (final game in games) {
        if (_cancelPriceRefresh || country != countryCode) break;
        final request = (game.appId, country);
        if (!_fetching.add(request)) continue;
        try {
          await _fetchDetails(game.appId, country);
        } on SteamApiException catch (e) {
          // Rate limiting is the one failure worth stopping for: every
          // remaining call would fail the same way.
          if (e.status == 429) {
            _error = e.message;
            break;
          }
        } catch (_) {
          // Skip this game and keep going.
        } finally {
          _fetching.remove(request);
        }
        if (_disposed) break;
        _priceChecked++;
        notifyListeners();
        if (!_cancelPriceRefresh) await Future.delayed(_storeCallSpacing);
      }
    } finally {
      _priceChecked = 0;
      _priceTotal = 0;
      if (!_disposed) notifyListeners();
    }
  }

  void cancelPriceRefresh() {
    if (_priceTotal == 0) return;
    _cancelPriceRefresh = true;
    notifyListeners();
  }

  /// The store region to price in, taken from the device locale â€” a user in
  /// Amsterdam wants euros, not dollars.
  String get countryCode {
    final selected = settings?.pricingCurrency;
    if (selected != null) return selected.steamCountry;
    try {
      final match = RegExp(r'[_-]([A-Za-z]{2})').firstMatch(Platform.localeName);
      if (match != null) return match.group(1)!.toLowerCase();
    } catch (_) {
      // Some platforms have no locale to report.
    }
    return 'us';
  }

  @override
  void dispose() {
    _disposed = true;
    settings?.removeListener(_onPricingChanged);
    _cancelPriceRefresh = true;
    _api.close();
    super.dispose();
  }
}

/// Serialises parsed requirements for the `requirements` column.
String encodeSteamRequirements(SteamRequirements requirements) => jsonEncode({
      'minimum': [
        for (final line in requirements.minimum)
          {'label': line.label, 'value': line.value},
      ],
      'recommended': [
        for (final line in requirements.recommended)
          {'label': line.label, 'value': line.value},
      ],
    });

/// Reads back what [encodeSteamRequirements] wrote.
SteamRequirements decodeSteamRequirements(String? raw) {
  if (raw == null || raw.isEmpty) return const SteamRequirements();
  try {
    final json = jsonDecode(raw);
    if (json is! Map) return const SteamRequirements();
    return SteamRequirements(
      minimum: _decodeLines(json['minimum']),
      recommended: _decodeLines(json['recommended']),
    );
  } catch (_) {
    return const SteamRequirements();
  }
}

List<SteamRequirementLine> _decodeLines(Object? raw) {
  if (raw is! List) return const [];
  return [
    for (final entry in raw)
      if (entry is Map && entry['value'] is String)
        SteamRequirementLine(
          label: entry['label'] is String ? entry['label'] as String : null,
          value: entry['value'] as String,
        ),
  ];
}
