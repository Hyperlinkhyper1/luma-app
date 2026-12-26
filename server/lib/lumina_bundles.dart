import 'lumina_prices.dart';

/// One cosmetic or emote included in a [LuminaBundle], with the colour variant
/// showcased on the bundle preview and equipped when wearing the bundle.
class LuminaBundleItem {
  const LuminaBundleItem(this.id, {this.variant = ''});

  final String id;
  final String variant;
}

/// A curated set of cosmetics sold together at a discount in the Featured tab.
/// Items can also be bought separately on the side of the bundle card; owning
/// any item lowers the remaining bundle price proportionally.
///
/// The server and the app each have a copy of this file: change both.
/// `test/lumina_test.dart` checks that they match and that every item exists
/// in the catalogue and costs less as a bundle than separately.
class LuminaBundle {
  const LuminaBundle({
    required this.id,
    required this.items,
    required this.price,
    required this.accentHex,
    this.featured = false,
  });

  final String id;
  final List<LuminaBundleItem> items;

  /// Discounted price when none of [items] are owned yet.
  final int price;

  /// Accent colour (ARGB hex) used for the card's glow and save badge.
  final int accentHex;

  /// Whether this bundle sits in the top hero row.
  final bool featured;
}

/// Computed pricing for a [LuminaBundle] given what an account already owns.
class LuminaBundlePricing {
  const LuminaBundlePricing({
    required this.fullOriginalPrice,
    required this.remainingOriginalPrice,
    required this.bundlePrice,
    required this.ownedCount,
    required this.totalCount,
  });

  final int fullOriginalPrice;
  final int remainingOriginalPrice;
  final int bundlePrice;
  final int ownedCount;
  final int totalCount;

  int get savings => remainingOriginalPrice - bundlePrice;
  bool get allOwned => ownedCount >= totalCount;
  bool get partiallyOwned => ownedCount > 0 && !allOwned;
}

/// Computes what [bundle] costs for an account that already owns [ownedIds].
LuminaBundlePricing luminaBundlePricing(
  LuminaBundle bundle,
  Iterable<String> ownedIds, {
  Map<String, int> prices = kLuminaPrices,
}) {
  final owned = ownedIds is Set<String> ? ownedIds : ownedIds.toSet();
  var fullOriginal = 0;
  var remainingOriginal = 0;
  var ownedCount = 0;
  for (final item in bundle.items) {
    final itemPrice = prices[item.id] ?? 0;
    fullOriginal += itemPrice;
    if (owned.contains(item.id)) {
      ownedCount++;
    } else {
      remainingOriginal += itemPrice;
    }
  }
  int bundlePrice;
  if (remainingOriginal <= 0 || ownedCount >= bundle.items.length) {
    bundlePrice = 0;
  } else if (ownedCount == 0) {
    bundlePrice = bundle.price.clamp(0, remainingOriginal);
  } else {
    bundlePrice = fullOriginal <= 0
        ? 0
        : (remainingOriginal * bundle.price / fullOriginal).round().clamp(
            0,
            remainingOriginal,
          );
  }
  return LuminaBundlePricing(
    fullOriginalPrice: fullOriginal,
    remainingOriginalPrice: remainingOriginal,
    bundlePrice: bundlePrice,
    ownedCount: ownedCount,
    totalCount: bundle.items.length,
  );
}

LuminaBundle? luminaBundleById(String id) {
  for (final bundle in kLuminaBundles) {
    if (bundle.id == id) return bundle;
  }
  return null;
}

const kLuminaBundles = <LuminaBundle>[
  LuminaBundle(
    id: 'frost_warden',
    featured: true,
    accentHex: 0xFF38BDF8,
    price: 1950,
    items: [
      LuminaBundleItem('crystal_wings', variant: 'ice'),
      LuminaBundleItem('lamplight_coat', variant: 'frost'),
      LuminaBundleItem('obsidian_trousers', variant: 'frost'),
      LuminaBundleItem('claws', variant: 'ice'),
      LuminaBundleItem('snowflakes', variant: 'ice'),
    ],
  ),
  LuminaBundle(
    id: 'crimson_knight',
    featured: true,
    accentHex: 0xFFF59E0B,
    price: 1850,
    items: [
      LuminaBundleItem('horns', variant: 'crimson'),
      LuminaBundleItem('knight_chestplate', variant: 'obsidian'),
      LuminaBundleItem('armored_greaves', variant: 'obsidian'),
      LuminaBundleItem('flame_cape', variant: 'fire'),
      LuminaBundleItem('greatsword', variant: 'ember'),
      LuminaBundleItem('energy_rings', variant: 'red'),
    ],
  ),
  LuminaBundle(
    id: 'starlight',
    accentHex: 0xFFA78BFA,
    price: 2100,
    items: [
      LuminaBundleItem('halo', variant: 'gold'),
      LuminaBundleItem('angel_wings', variant: 'gold'),
      LuminaBundleItem('moon_cape', variant: 'violet'),
      LuminaBundleItem('star_bracers', variant: 'gold'),
      LuminaBundleItem('orbiting_stars', variant: 'gold'),
    ],
  ),
  LuminaBundle(
    id: 'woodland_spirit',
    accentHex: 0xFF4ADE80,
    price: 1700,
    items: [
      LuminaBundleItem('leaf_hat', variant: 'blossom'),
      LuminaBundleItem('grotto_top', variant: 'azalea'),
      LuminaBundleItem('canopy_wings', variant: 'blossom'),
      LuminaBundleItem('little_frog', variant: 'green'),
      LuminaBundleItem('petals', variant: 'cherry'),
    ],
  ),
];
