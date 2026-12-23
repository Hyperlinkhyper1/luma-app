import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/featured_listing.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/modrinth_api_client.dart';

ModrinthSearchHit _hit(String slug, String author) =>
    ModrinthSearchHit.fromJson({'project_id': slug, 'slug': slug, 'author': author});

FeaturedListing _listing({
  required List<String> own,
  required int others,
  bool ownFails = false,
}) => FeaturedListing(
  pageSize: 24,
  search: ({required facets, required limit, required offset}) async {
    if (facets.any((f) => f.contains('author:Hyperlinkhyper'))) {
      if (ownFails) throw ModrinthApiException('down');
      return ModrinthSearchResult(
        hits: [for (final slug in own) _hit(slug, 'Hyperlinkhyper')],
        totalHits: own.length,
      );
    }
    return ModrinthSearchResult(
      hits: [
        for (var i = offset; i < offset + limit && i < others; i++) _hit('p$i', 'someone'),
      ],
      totalHits: others,
    );
  },
);

Future<List<String>> _all(FeaturedListing listing) async {
  final slugs = <String>[];
  while (true) {
    final page = await listing.next();
    slugs.addAll(page.hits.map((h) => h.slug));
    if (slugs.length >= page.totalHits) return slugs;
  }
}

void main() {
  test('Simply Cozy comes first and the others are in the top 150', () async {
    for (final count in [1, 7, 13, 15, 16, 40, 99]) {
      final own = [for (var i = 0; i < count; i++) 'own$i', 'simply-cozy'];
      final slugs = await _all(_listing(own: own, others: 400));
      expect(slugs.first, 'simply-cozy');
      expect(slugs, hasLength(401 + count));
      expect(slugs.toSet(), hasLength(slugs.length));
      expect(slugs.where((s) => s.startsWith('p')), [for (var i = 0; i < 400; i++) 'p$i']);
      for (final slug in own) {
        expect(slugs.indexOf(slug), lessThan(150), reason: '$slug of $count');
      }
    }
  });

  test('a short list still holds every project once', () async {
    for (final others in [0, 3, 24, 48]) {
      final slugs = await _all(
        _listing(own: ['a', 'b', 'c', 'd', 'e', 'f', 'simply-cozy'], others: others),
      );
      expect(slugs.first, 'simply-cozy');
      expect(slugs.toSet(), hasLength(others + 7));
      expect(slugs, hasLength(others + 7));
    }
  });

  test('the list is just Modrinth\'s when the projects can\'t be fetched', () async {
    final slugs = await _all(_listing(own: const [], others: 60, ownFails: true));
    expect(slugs, [for (var i = 0; i < 60; i++) 'p$i']);
  });

  test('a search and another sort order are left alone', () {
    expect(FeaturedListing.appliesTo(query: '', sort: 'relevance'), isTrue);
    expect(FeaturedListing.appliesTo(query: 'sodium', sort: 'relevance'), isFalse);
    expect(FeaturedListing.appliesTo(query: '', sort: 'downloads'), isFalse);
  });
}
