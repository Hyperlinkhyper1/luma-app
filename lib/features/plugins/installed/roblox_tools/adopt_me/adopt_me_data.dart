import '../../../../../l10n/app_localizations.dart';

/// Adopt Me rarity tiers, in hatch order (most common first).
enum AdoptMeRarity {
  common,
  uncommon,
  rare,
  ultraRare,
  epic,
  legendary;

  String label(L t) => switch (this) {
    AdoptMeRarity.common => t.adoptMeRarityCommon,
    AdoptMeRarity.uncommon => t.adoptMeRarityUncommon,
    AdoptMeRarity.rare => t.adoptMeRarityRare,
    AdoptMeRarity.ultraRare => t.adoptMeRarityUltraRare,
    AdoptMeRarity.epic => t.adoptMeRarityEpic,
    AdoptMeRarity.legendary => t.adoptMeRarityLegendary,
  };

  /// Position in the rarity ladder, 0 (common) .. 5 (legendary).
  int get rank => index;

  bool get isTop => this == AdoptMeRarity.legendary;
}

/// How a pet is evolved; neon/mega are built from 4 / 16 of the same pet.
enum AdoptMeForm {
  normal(1),
  neon(4),
  mega(16);

  const AdoptMeForm(this.multiplier);

  /// Rough trade-value multiplier over a normal copy.
  final int multiplier;

  String label(L t) => switch (this) {
    AdoptMeForm.normal => t.adoptMeFormNormal,
    AdoptMeForm.neon => t.adoptMeFormNeon,
    AdoptMeForm.mega => t.adoptMeFormMega,
  };
}

/// One pet in the bundled catalogue. [value] is a relative community-style
/// trade value (a normal, no-potion copy); [egg] names the egg it hatches
/// from, or `null` when it does not come from one.
class AdoptMePet {
  const AdoptMePet(
    this.name,
    this.rarity,
    this.value, {
    this.egg,
    this.tradeable = true,
    this.flyable = false,
    this.rideable = false,
    this.year = 2019,
  });

  final String name;
  final AdoptMeRarity rarity;
  final int value;
  final String? egg;
  final bool tradeable;
  final bool flyable;
  final bool rideable;
  final int year;
}

enum AdoptMeSort {
  valueDesc,
  valueAsc,
  nameAsc;

  String label(L t) => switch (this) {
    AdoptMeSort.valueDesc => t.adoptMeSortValueDesc,
    AdoptMeSort.valueAsc => t.adoptMeSortValueAsc,
    AdoptMeSort.nameAsc => t.adoptMeSortName,
  };
}

/// One hatch outcome: [pet] at [chancePercent] percent.
class AdoptMeEggOutcome {
  const AdoptMeEggOutcome(this.pet, this.chancePercent);

  final AdoptMePet pet;
  final double chancePercent;
}

/// One egg: its cost and what can hatch from it. Chances sum to 100.
class AdoptMeEgg {
  const AdoptMeEgg(
    this.name,
    this.costBucks, {
    required this.outcomes,
    this.robuxCost,
    this.hatchMinutes = 10,
  });

  final String name;
  final int costBucks;
  final int? robuxCost;
  final int hatchMinutes;
  final List<AdoptMeEggOutcome> outcomes;

  double get totalChance =>
      outcomes.fold(0, (sum, o) => sum + o.chancePercent);

  /// Chance share per rarity, in rarity order (0 for absent rarities).
  Map<AdoptMeRarity, double> get rarityShares {
    final shares = <AdoptMeRarity, double>{
      for (final r in AdoptMeRarity.values) r: 0,
    };
    for (final o in outcomes) {
      shares[o.pet.rarity] = shares[o.pet.rarity]! + o.chancePercent;
    }
    return shares;
  }

  /// Value-weighted expectation of one hatch, in the same relative units
  /// as [AdoptMePet.value].
  double get expectedValue => outcomes.fold(
    0.0,
    (sum, o) => sum + o.pet.value * o.chancePercent / 100,
  );
}

AdoptMePet _p(
  String name,
  AdoptMeRarity rarity,
  int value, {
  String? egg,
  bool tradeable = true,
  bool flyable = false,
  bool rideable = false,
  int year = 2019,
}) => AdoptMePet(
  name,
  rarity,
  value,
  egg: egg,
  tradeable: tradeable,
  flyable: flyable,
  rideable: rideable,
  year: year,
);

/// The bundled catalogue: a representative slice of Adopt Me pets across
/// rarities and eggs. Values are approximate relative trade values for a
/// normal copy — a compass for comparing pets, not an official price list.
const List<AdoptMePet> kAdoptMePets = [
  _p('Dog', AdoptMeRarity.common, 3, egg: 'Starter Egg', flyable: true),
  _p('Cat', AdoptMeRarity.common, 3, egg: 'Starter Egg', rideable: true),
  _p('Puma', AdoptMeRarity.common, 2, egg: 'Garden Egg'),
  _p('Ox', AdoptMeRarity.common, 2, egg: 'Farm Egg', year: 2021),
  _p('Pig', AdoptMeRarity.common, 3, egg: 'Farm Egg', year: 2021),
  _p('Robin', AdoptMeRarity.common, 2, egg: 'Garden Egg'),
  _p('Frog', AdoptMeRarity.uncommon, 6, egg: 'Garden Egg', year: 2020),
  _p('Bee', AdoptMeRarity.uncommon, 10, egg: 'Garden Egg', flyable: true),
  _p('Panda', AdoptMeRarity.uncommon, 8, egg: 'Pet Egg',
      rideable: true, year: 2020),
  _p('Clownfish', AdoptMeRarity.uncommon, 5, egg: 'Ocean Egg', year: 2020),
  _p('Crab', AdoptMeRarity.uncommon, 5, egg: 'Ocean Egg', year: 2020),
  _p('Siberian Husky', AdoptMeRarity.rare, 22, egg: 'Pet Egg',
      flyable: true, year: 2020),
  _p('Koala', AdoptMeRarity.rare, 18, egg: 'Aussie Egg', year: 2020),
  _p('Dolphin', AdoptMeRarity.rare, 30, egg: 'Ocean Egg',
      rideable: true, year: 2020),
  _p('Fossil Egg Ankylosaurus', AdoptMeRarity.rare, 20, egg: 'Fossil Egg',
      year: 2020),
  _p('Shiba Inu', AdoptMeRarity.rare, 25, egg: 'Pet Egg', year: 2021),
  _p('Business Monkey', AdoptMeRarity.ultraRare, 70, egg: 'Pet Egg',
      year: 2020),
  _p('Arctic Fox', AdoptMeRarity.ultraRare, 85, egg: 'Pet Egg',
      rideable: true, year: 2020),
  _p('Meerkat', AdoptMeRarity.ultraRare, 55, egg: 'Aussie Egg', year: 2020),
  _p('Axolotl', AdoptMeRarity.ultraRare, 95, egg: 'Ocean Egg', year: 2021),
  _p('Crocodile', AdoptMeRarity.ultraRare, 65, egg: 'Jungle Egg', year: 2021),
  _p('Magical Elk', AdoptMeRarity.epic, 240, egg: 'Winter Egg',
      flyable: true, rideable: true, year: 2020),
  _p('Turtle', AdoptMeRarity.epic, 320, egg: 'Aussie Egg', rideable: true,
      year: 2020),
  _p('Kangaroo', AdoptMeRarity.epic, 260, egg: 'Aussie Egg', rideable: true,
      year: 2020),
  _p('Peacock', AdoptMeRarity.epic, 180, egg: 'Jungle Egg', flyable: true,
      year: 2021),
  _p('Poison Dart Frog', AdoptMeRarity.epic, 150, egg: 'Jungle Egg',
      year: 2021),
  _p('Shadow Dragon', AdoptMeRarity.legendary, 1450, flyable: true,
      rideable: true, year: 2019),
  _p('Frost Dragon', AdoptMeRarity.legendary, 1250, flyable: true,
      rideable: true, year: 2019),
  _p('Owl', AdoptMeRarity.legendary, 980, egg: 'Farm Egg', flyable: true,
      year: 2021),
  _p('Parrot', AdoptMeRarity.legendary, 900, egg: 'Jungle Egg',
      flyable: true, year: 2021),
  _p('Unicorn', AdoptMeRarity.legendary, 850, egg: 'Royal Egg',
      rideable: true, flyable: true, year: 2019),
  _p('King Bee', AdoptMeRarity.legendary, 700, egg: 'Royal Egg',
      flyable: true, year: 2019),
  _p('Golden Dragon', AdoptMeRarity.legendary, 1100, egg: 'Royal Egg',
      flyable: true, rideable: true, year: 2020),
  _p('Cerberus', AdoptMeRarity.legendary, 620, egg: 'Halloween Egg',
      rideable: true, year: 2020),
  _p('T-Rex', AdoptMeRarity.legendary, 780, egg: 'Fossil Egg',
      rideable: true, year: 2020),
  _p('Mummy Cat', AdoptMeRarity.epic, 210, egg: 'Halloween Egg', year: 2020),
  _p('Armored Rhino', AdoptMeRarity.epic, 190, egg: 'Fossil Egg',
      rideable: true, year: 2020),
  _p('Seahorse', AdoptMeRarity.rare, 28, egg: 'Ocean Egg', rideable: true,
      year: 2020),
  _p('Bunny', AdoptMeRarity.uncommon, 7, egg: 'Garden Egg', year: 2020),
  _p('Emu', AdoptMeRarity.rare, 16, egg: 'Aussie Egg', year: 2020),
  _p('Pterodactyl', AdoptMeRarity.epic, 170, egg: 'Fossil Egg',
      flyable: true, year: 2020),
  _p('Dodo', AdoptMeRarity.legendary, 640, egg: 'Fossil Egg', year: 2020),
  _p('Snow Owl', AdoptMeRarity.epic, 230, egg: 'Winter Egg', flyable: true,
      year: 2020),
  _p('Penguin', AdoptMeRarity.uncommon, 9, egg: 'Winter Egg', year: 2019),
  _p('Walrus', AdoptMeRarity.rare, 24, egg: 'Winter Egg', year: 2020),
  _p('Corn Doggo', AdoptMeRarity.rare, 20, egg: 'Farm Egg', year: 2021),
  _p('Cow', AdoptMeRarity.uncommon, 8, egg: 'Farm Egg', year: 2021),
  _p('Dragonfly', AdoptMeRarity.epic, 200, egg: 'Garden Egg', flyable: true,
      year: 2021),
  _p('Sugar Glider', AdoptMeRarity.epic, 165, egg: 'Aussie Egg',
      flyable: true, year: 2021),
  _p('Ghost Dragon', AdoptMeRarity.legendary, 1050, flyable: true,
      rideable: true, year: 2021),
  _p('Candy Hare', AdoptMeRarity.epic, 175, egg: 'Halloween Egg', year: 2021),
  _p('Red Panda', AdoptMeRarity.ultraRare, 75, egg: 'Pet Egg', year: 2021),
  _p('Bunny Carriage Pet', AdoptMeRarity.rare, 26, egg: 'Garden Egg',
      year: 2021),
  _p('Turkey', AdoptMeRarity.rare, 15, egg: 'Farm Egg', year: 2021),
  _p('Capricorn', AdoptMeRarity.legendary, 590, egg: 'Royal Egg', year: 2022),
];

AdoptMePet _byName(String name) =>
    kAdoptMePets.firstWhere((p) => p.name == name);

List<AdoptMeEggOutcome> _outcomes(Map<String, double> chances) => [
  for (final e in chances.entries) AdoptMeEggOutcome(_byName(e.key), e.value),
];

/// Eight representative eggs with hatch tables summing to 100%.
List<AdoptMeEgg> get kAdoptMeEggs => [
  AdoptMeEgg(
    'Garden Egg',
    750,
    hatchMinutes: 15,
    outcomes: _outcomes({
      'Puma': 34,
      'Robin': 30,
      'Bunny': 18,
      'Frog': 9,
      'Bee': 5,
      'Bunny Carriage Pet': 2.5,
      'Dragonfly': 1.5,
    }),
  ),
  AdoptMeEgg(
    'Pet Egg',
    600,
    hatchMinutes: 10,
    outcomes: _outcomes({
      'Dog': 30,
      'Cat': 25,
      'Panda': 16,
      'Siberian Husky': 11,
      'Shiba Inu': 8,
      'Red Panda': 5,
      'Business Monkey': 2.5,
      'Arctic Fox': 2.5,
    }),
  ),
  AdoptMeEgg(
    'Aussie Egg',
    750,
    hatchMinutes: 20,
    outcomes: _outcomes({
      'Emu': 26,
      'Koala': 22,
      'Meerkat': 20,
      'Sugar Glider': 12,
      'Kangaroo': 9,
      'Turtle': 8,
      'Unicorn': 3,
    }),
  ),
  AdoptMeEgg(
    'Ocean Egg',
    750,
    hatchMinutes: 20,
    outcomes: _outcomes({
      'Clownfish': 30,
      'Crab': 26,
      'Seahorse': 20,
      'Dolphin': 13,
      'Axolotl': 11,
    }),
  ),
  AdoptMeEgg(
    'Farm Egg',
    750,
    hatchMinutes: 15,
    outcomes: _outcomes({
      'Ox': 28,
      'Pig': 24,
      'Cow': 18,
      'Corn Doggo': 13,
      'Turkey': 9,
      'Owl': 8,
    }),
  ),
  AdoptMeEgg(
    'Jungle Egg',
    750,
    hatchMinutes: 25,
    outcomes: _outcomes({
      'Poison Dart Frog': 26,
      'Peacock': 20,
      'Crocodile': 18,
      'Parrot': 14,
      'Magical Elk': 12,
      'Turtle': 10,
    }),
  ),
  AdoptMeEgg(
    'Fossil Egg',
    750,
    hatchMinutes: 20,
    outcomes: _outcomes({
      'Fossil Egg Ankylosaurus': 30,
      'Armored Rhino': 24,
      'Pterodactyl': 20,
      'T-Rex': 16,
      'Dodo': 10,
    }),
  ),
  AdoptMeEgg(
    'Royal Egg',
    1450,
    robuxCost: 287,
    hatchMinutes: 30,
    outcomes: _outcomes({
      'Unicorn': 30,
      'King Bee': 25,
      'Golden Dragon': 20,
      'Capricorn': 15,
      'Shadow Dragon': 10,
    }),
  ),
];

/// Pets matching [query] / [rarity] / the tradeable toggle, in [sort] order.
List<AdoptMePet> filterAdoptMePets({
  String query = '',
  AdoptMeRarity? rarity,
  bool tradeableOnly = false,
  AdoptMeSort sort = AdoptMeSort.valueDesc,
}) {
  final q = query.trim().toLowerCase();
  final result = [
    for (final pet in kAdoptMePets)
      if ((rarity == null || pet.rarity == rarity) &&
          (!tradeableOnly || pet.tradeable) &&
          (q.isEmpty ||
              pet.name.toLowerCase().contains(q) ||
              pet.rarity.name.toLowerCase().contains(q) ||
              (pet.egg ?? '').toLowerCase().contains(q)))
        pet,
  ];
  switch (sort) {
    case AdoptMeSort.valueDesc:
      result.sort((a, b) => b.value.compareTo(a.value));
    case AdoptMeSort.valueAsc:
      result.sort((a, b) => a.value.compareTo(b.value));
    case AdoptMeSort.nameAsc:
      result.sort((a, b) => a.name.compareTo(b.name));
  }
  return result;
}

/// Pet count per rarity, in rarity order (zeros included).
Map<AdoptMeRarity, int> adoptMeCountByRarity(Iterable<AdoptMePet> pets) {
  final counts = <AdoptMeRarity, int>{
    for (final r in AdoptMeRarity.values) r: 0,
  };
  for (final pet in pets) {
    counts[pet.rarity] = counts[pet.rarity]! + 1;
  }
  return counts;
}

/// Summed trade value per rarity, in rarity order (zeros included).
Map<AdoptMeRarity, int> adoptMeValueByRarity(Iterable<AdoptMePet> pets) {
  final totals = <AdoptMeRarity, int>{
    for (final r in AdoptMeRarity.values) r: 0,
  };
  for (final pet in pets) {
    totals[pet.rarity] = totals[pet.rarity]! + pet.value;
  }
  return totals;
}

/// The [count] most valuable pets in the catalogue.
List<AdoptMePet> adoptMeTopPets(int count) =>
    filterAdoptMePets(sort: AdoptMeSort.valueDesc).take(count).toList();

/// Rarities present in [catalogue], in rarity order.
List<AdoptMeRarity> adoptMeRaritiesPresent(Iterable<AdoptMePet> catalogue) => [
  for (final r in AdoptMeRarity.values)
    if (catalogue.any((p) => p.rarity == r)) r,
];

/// One owned pet in the collection builder: a pet, how many copies, its
/// form, and whether fly/ride potions are counted on.
class AdoptMeCollectionEntry {
  AdoptMeCollectionEntry({
    required this.pet,
    this.count = 1,
    this.form = AdoptMeForm.normal,
    this.flyable = false,
    this.rideable = false,
  });

  final AdoptMePet pet;
  int count;
  AdoptMeForm form;
  bool flyable;
  bool rideable;

  /// Estimated value of this entry: form multiplier, plus 25% while a
  /// potion bonus is counted on. A flying pet with the fly toggle on (or a
  /// riding pet with the ride toggle on) takes that bonus; a toggle on a
  /// pet that cannot take it changes nothing.
  int get value {
    var v = pet.value * form.multiplier * count;
    var bonus = 0.0;
    if (flyable && pet.flyable) bonus += 0.25;
    if (rideable && pet.rideable) bonus += 0.25;
    return (v * (1 + bonus)).round();
  }

  String summaryLine(L t) =>
      '${pet.name} (${form.label(t)}) x$count — $value';
}
