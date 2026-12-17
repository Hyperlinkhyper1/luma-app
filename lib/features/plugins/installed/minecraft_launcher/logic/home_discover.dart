import 'content_api.dart';
import 'modrinth_api_client.dart';

/// Content kinds offered in the Home page's Discover shelf, modpacks first
/// since each installs as a ready-to-play instance in one click.
const kHomeDiscoverKinds = <String>[
  'modpack',
  'mod',
  'shader',
  'resourcepack',
];

typedef HomeDiscoverFetcher =
    Future<List<ModrinthSearchHit>> Function(String kind);

class _CacheEntry {
  const _CacheEntry(this.hits, this.fetchedAt);
  final List<ModrinthSearchHit> hits;
  final DateTime fetchedAt;
}

/// Fetches and briefly caches trending Modrinth projects per content kind
/// for the launcher's Home page, so switching tabs does not hammer the API
/// while a manual refresh still pulls fresh picks.
class HomeDiscoverFeed {
  HomeDiscoverFeed({
    this.fetcher,
    DateTime Function()? clock,
    this.ttl = const Duration(minutes: 10),
    this.limit = 6,
  }) : _clock = clock ?? DateTime.now;

  static final HomeDiscoverFeed instance = HomeDiscoverFeed();

  final HomeDiscoverFetcher? fetcher;
  final DateTime Function() _clock;
  final Duration ttl;
  final int limit;

  final Map<String, _CacheEntry> _cache = {};
  final Map<String, Future<List<ModrinthSearchHit>>> _inFlight = {};

  /// Returns cached hits synchronously if they are still within [ttl].
  List<ModrinthSearchHit>? peek(String kind) {
    final entry = _cache[kind];
    if (entry == null) return null;
    if (_clock().difference(entry.fetchedAt) >= ttl) return null;
    return entry.hits;
  }

  Future<List<ModrinthSearchHit>> load(
    String kind, {
    bool forceRefresh = false,
  }) {
    if (!forceRefresh) {
      final cached = peek(kind);
      if (cached != null) return Future.value(cached);
      final pending = _inFlight[kind];
      if (pending != null) return pending;
    }

    late final Future<List<ModrinthSearchHit>> future;
    future = _run(kind, () => future);
    _inFlight[kind] = future;
    return future;
  }

  Future<List<ModrinthSearchHit>> _run(
    String kind,
    Future<List<ModrinthSearchHit>> Function() self,
  ) async {
    try {
      final hits = await _fetch(kind);
      _cache[kind] = _CacheEntry(hits, _clock());
      return hits;
    } finally {
      if (identical(_inFlight[kind], self())) {
        _inFlight.remove(kind);
      }
    }
  }

  Future<List<ModrinthSearchHit>> _fetch(String kind) async {
    final custom = fetcher;
    if (custom != null) return custom(kind);
    final result = await ContentApi.search(
      source: ContentSource.modrinth,
      projectType: kind,
      index: 'relevance',
      limit: limit,
    );
    return result.hits;
  }

  void clear() {
    _cache.clear();
    _inFlight.clear();
  }
}
