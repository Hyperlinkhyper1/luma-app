import 'dart:math' as math;

import '../../groceries/groceries_api.dart';

/// Deals passed to the chef per chosen store. Four stores at this size stay
/// within the server's cap on deals per request.
const kMealChefDealsPerStore = 40;

/// The departments people cook from, most important first, with how many of a
/// store's deals each may take. Matched on the stores' own Dutch names, since
/// every store cuts its shelves up differently.
final _departments = <(RegExp, int)>[
  (RegExp(r'\bvlees\b'), 12),
  (RegExp(r'\bvis\b'), 8),
  (RegExp(r'groente|aardappel|^f\+v$'), 14),
  (RegExp(r'^vega|vegetarisch'), 5),
  (RegExp(r'^food$'), 30),
  (RegExp(r'pasta|rijst'), 7),
  (RegExp(r'zuivel|eieren'), 6),
  (RegExp(r'kaas'), 5),
  (RegExp(r'conserven|sauzen'), 5),
  (RegExp(r'diepvries'), 5),
];

/// "2% volume voordeel" is a bigger pack rather than a deal, and nobody can
/// cook tonight with something that is only sold online or is out of stock.
final _noDeal =
    RegExp(r'volume voordeel|niet leverbaar|alleen online|pakketkorting');
final _bulk = RegExp(r'\b([3-9]|\d{2,})\s?-?\s?(pack|pck|pk)\b|\d+ flessen');
final _noIngredient = RegExp(
    r'chocomel|fristi|frisdrank|limonade|drinkontbijt|drinkyoghurt|smoothie|'
    r'groentesap|vruchtensap|fruitdrink|cola\b|champagne|\bwijn|\bbier|koffie|'
    r'cup-a-soup|toetje|trifle|dessert|chips|partymix|hond|kat(ten)?\b|'
    r'whiskas|pedigree|deodorant|toiletpapier');

/// Whether [p] is on sale and something to cook with.
bool isCookingDeal(RemoteProduct p) {
  if (!p.isDiscounted) return false;
  final name = p.name.toLowerCase();
  return !_noDeal.hasMatch((p.discountText ?? '').toLowerCase()) &&
      !_bulk.hasMatch(name) &&
      !_noIngredient.hasMatch(name);
}

/// The deals in [stores] that are worth cooking with, for the chef to build
/// meals around. Asked for per department: the plain list of a store's deals
/// starts with games, wine and toilet blocks. Never throws: without deals the
/// chef simply plans ordinary meals.
Future<List<RemoteProduct>> fetchMealChefDeals(
    GroceriesApi api, List<String> stores) async {
  final perStore =
      await Future.wait([for (final store in stores) _storeDeals(api, store)]);
  return [for (final deals in perStore) ...deals];
}

Future<List<RemoteProduct>> _storeDeals(GroceriesApi api, String store) async {
  var categories = const <String>[];
  try {
    categories = [
      for (final c in await api.fetchCategories(marketSlugs: [store])) c.name,
    ];
  } catch (_) {}
  final wanted = <(String, int)>[];
  for (final (pattern, room) in _departments) {
    for (final name in categories) {
      if (!pattern.hasMatch(name.toLowerCase())) continue;
      if (wanted.any((w) => w.$1 == name)) continue;
      wanted.add((name, room));
    }
  }
  final found = wanted.isEmpty
      ? [await _departmentDeals(api, store, null, kMealChefDealsPerStore)]
      : await Future.wait([
          for (final (name, room) in wanted)
            _departmentDeals(api, store, name, room),
        ]);
  final seen = <String>{};
  return [
    for (final deals in found)
      for (final d in deals)
        if (seen.add(d.id)) d,
  ].take(kMealChefDealsPerStore).toList();
}

/// Up to [room] deals out of one department, spread over all of it: a store
/// lists by name, so the first ones alone would be ten kinds of one thing.
Future<List<RemoteProduct>> _departmentDeals(
    GroceriesApi api, String store, String? category, int room) async {
  const page = 100;
  const pages = 5;
  final good = <RemoteProduct>[];
  for (var i = 0; i < pages; i++) {
    try {
      final results = await api.search(
        marketSlugs: [store],
        category: category,
        onlyDeals: true,
        limit: page,
        offset: i * page,
      );
      good.addAll(results.where(isCookingDeal));
      if (results.length < page) break;
    } catch (_) {
      break;
    }
  }
  if (good.length <= room) return good;
  final step = good.length / room;
  return [
    for (var i = 0; i < room; i++)
      good[math.min((i * step).floor(), good.length - 1)],
  ];
}
