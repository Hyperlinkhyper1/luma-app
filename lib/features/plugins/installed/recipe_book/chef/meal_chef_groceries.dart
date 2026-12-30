import '../../groceries/groceries_api.dart';
import '../../groceries/groceries_repository.dart';
import 'meal_chef_models.dart';

/// What [buildMealChefGroceryList] did: the new list (null when nothing at
/// all could be matched), how many products went on it, and which
/// ingredients had no product in the chosen stores.
class MealChefGroceryResult {
  const MealChefGroceryResult({
    required this.listId,
    required this.added,
    required this.missing,
  });

  final int? listId;
  final int added;
  final List<String> missing;
}

/// The product to buy for one ingredient out of a search's [results]: the
/// best-ranked deal when the household cooks from deals, otherwise the
/// best-ranked product with a known price.
RemoteProduct? pickMealChefProduct(List<RemoteProduct> results,
    {required bool preferDeals}) {
  if (results.isEmpty) return null;
  if (preferDeals) {
    for (final p in results) {
      if (p.isDiscounted && p.price != null) return p;
    }
  }
  for (final p in results) {
    if (p.price != null) return p;
  }
  return results.first;
}

/// Something the meals together need, and how much of it.
class _Wanted {
  _Wanted(this.ingredient);

  final ChefIngredient ingredient;
  final amounts = <(double, String)>[];

  double _total(String unit) => amounts
      .where((a) => a.$2 == unit)
      .fold<double>(0, (sum, a) => sum + a.$1);

  /// How many packs of [product] cover it. One when the amounts and the pack
  /// can't be compared, as with two onions and a net of a kilo.
  int packs(RemoteProduct product) {
    final size = _measure(product.quantity ?? '');
    if (size == null || size.$1 <= 0) return 1;
    final needed = _total(size.$2) / size.$1;
    return (needed - 0.1).ceil().clamp(1, 10);
  }
}

/// Reads "1,5 kg", "500 g" or "per stuk" as an amount in g, ml or pieces.
(double, String)? _measure(String text) {
  final lower = text.toLowerCase().trim();
  if (lower == 'per stuk') return (1, 'piece');
  final m = RegExp(
          r'^(?:ca\.?\s*)?(\d+(?:[.,]\d+)?)\s*(kg|g|gram|ml|cl|l|liter|stuks?|piece)$')
      .firstMatch(lower);
  final amount = double.tryParse((m?.group(1) ?? '').replaceAll(',', '.'));
  if (amount == null) return null;
  return switch (m!.group(2)) {
    'kg' => (amount * 1000, 'g'),
    'g' || 'gram' => (amount, 'g'),
    'l' || 'liter' => (amount * 1000, 'ml'),
    'cl' => (amount * 10, 'ml'),
    'ml' => (amount, 'ml'),
    _ => (amount, 'piece'),
  };
}

/// Puts the ingredients of all [meals] on one new Groceries List list called
/// [name]. What several meals need is put together. Ingredients built around
/// a deal get that exact product; the rest are searched in [stores] (all
/// stores when empty). Pantry staples are skipped.
Future<MealChefGroceryResult> buildMealChefGroceryList({
  required GroceriesRepository repository,
  required GroceriesApi api,
  required String name,
  required List<ChefMeal> meals,
  required List<String> stores,
  required List<RemoteProduct> deals,
  required bool preferDeals,
}) async {
  final dealsById = {for (final d in deals) d.id: d};
  final byKey = <String, _Wanted>{};
  for (final meal in meals) {
    for (final i in meal.ingredients.where((i) => !i.pantry)) {
      final key = dealsById.containsKey(i.dealId)
          ? 'deal ${i.dealId}'
          : i.search.trim().toLowerCase();
      final wanted = byKey.putIfAbsent(key, () => _Wanted(i));
      if (_measure('${i.amount} ${i.unit}') case final amount?) {
        wanted.amounts.add(amount);
      }
    }
  }
  final wanted = byKey.values.toList();
  final picks = List<RemoteProduct?>.filled(wanted.length, null);

  Future<void> match(int index) async {
    final ingredient = wanted[index].ingredient;
    final deal = dealsById[ingredient.dealId];
    if (deal != null) {
      picks[index] = deal;
      return;
    }
    try {
      final results = await api.search(
        query: ingredient.search,
        marketSlugs: stores.isEmpty ? null : stores,
        limit: 8,
      );
      picks[index] = pickMealChefProduct(results, preferDeals: preferDeals);
    } catch (_) {}
  }

  const batch = 4;
  for (var start = 0; start < wanted.length; start += batch) {
    await Future.wait([
      for (var i = start; i < wanted.length && i < start + batch; i++) match(i),
    ]);
  }

  final missing = [
    for (var i = 0; i < wanted.length; i++)
      if (picks[i] == null) wanted[i].ingredient.name,
  ];
  if (picks.every((p) => p == null)) {
    return MealChefGroceryResult(listId: null, added: 0, missing: missing);
  }
  final listId = await repository
      .createList(name.length > 120 ? name.substring(0, 120) : name);
  final seen = <String>{};
  var added = 0;
  for (var i = 0; i < wanted.length; i++) {
    final product = picks[i];
    if (product == null) continue;
    if (!seen.add('${product.market.slug}:${product.id}')) continue;
    await repository.addProduct(listId, product,
        quantity: wanted[i].packs(product));
    added++;
  }
  return MealChefGroceryResult(listId: listId, added: added, missing: missing);
}
