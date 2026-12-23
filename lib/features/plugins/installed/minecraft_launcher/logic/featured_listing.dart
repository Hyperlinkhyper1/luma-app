import 'dart:async';

import 'modrinth_api_client.dart';

/// Searches Modrinth with [facets] on top of what the user filters by.
typedef FeaturedSearch =
    Future<ModrinthSearchResult> Function({
      required List<List<String>> facets,
      required int limit,
      required int offset,
    });

/// Modrinth's list as Browse opens it, with the projects of luma's own maker
/// moved up: Simply Cozy first and the others spread over the first
/// [reach] results.
///
/// Only for the unsearched list sorted by relevance: a search or another sort
/// order shows exactly what Modrinth answers. The filters apply to the moved
/// projects too, so one that doesn't fit the picked instance isn't shown.
class FeaturedListing {
  FeaturedListing({required this.search, required this.pageSize});

  static const author = 'Hyperlinkhyper';
  static const firstSlug = 'simply-cozy';

  /// Every moved project is within this many results.
  static const reach = 150;

  /// The usual distance between two moved projects.
  static const _spacing = 10;
  static const _patience = Duration(seconds: 5);

  final FeaturedSearch search;
  final int pageSize;

  /// Still to be placed, with the position each one gets.
  List<(int, ModrinthSearchHit)>? _waiting;
  bool _plain = false;
  int _othersOffset = 0;
  int _shown = 0;

  static bool appliesTo({required String query, required String sort}) =>
      query.isEmpty && sort == 'relevance';

  /// The next page. A page that failed can be asked for again.
  Future<ModrinthSearchResult> next() async {
    if (_waiting == null && !_plain) {
      final others = _others();
      others.ignore();
      final own = await _own();
      if (own != null) {
        _waiting = _placed(own);
        return _merge(await others);
      }
      _plain = true;
    }
    return _merge(await _others());
  }

  Future<ModrinthSearchResult> _others() => search(
    facets: _plain
        ? const []
        : const [
            ['author!=$author'],
          ],
    limit: pageSize,
    offset: _othersOffset,
  );

  /// Null when they can't be fetched; the list then stays Modrinth's own.
  Future<List<ModrinthSearchHit>?> _own() async {
    try {
      final result = await search(
        facets: const [
          ['author:$author'],
        ],
        limit: 100,
        offset: 0,
      ).timeout(_patience);
      return [
        for (final hit in result.hits)
          if (hit.author?.toLowerCase() == author.toLowerCase()) hit,
      ];
    } on ModrinthApiException {
      return null;
    } on TimeoutException {
      return null;
    }
  }

  static List<(int, ModrinthSearchHit)> _placed(List<ModrinthSearchHit> own) {
    final first = own.where((hit) => hit.slug == firstSlug);
    final rest = [
      for (final hit in own)
        if (hit.slug != firstSlug) hit,
    ];
    final spacing = rest.length * _spacing <= reach
        ? _spacing
        : reach / rest.length;
    return [
      for (final hit in first) (0, hit),
      for (final (i, hit) in rest.indexed)
        (((i + 1) * spacing).floor() - 1, hit),
    ];
  }

  ModrinthSearchResult _merge(ModrinthSearchResult others) {
    final waiting = _waiting ??= [];
    final hits = <ModrinthSearchHit>[];
    void placeDue() {
      while (waiting.isNotEmpty && waiting.first.$1 <= _shown + hits.length) {
        hits.add(waiting.removeAt(0).$2);
      }
    }

    for (final hit in others.hits) {
      placeDue();
      hits.add(hit);
    }
    _othersOffset += others.hits.length;
    if (others.hits.isEmpty || _othersOffset >= others.totalHits) {
      hits.addAll(waiting.map((entry) => entry.$2));
      waiting.clear();
    }
    _shown += hits.length;
    final left = others.totalHits - _othersOffset;
    return ModrinthSearchResult(
      hits: hits,
      totalHits: _shown + waiting.length + (left > 0 ? left : 0),
    );
  }
}
