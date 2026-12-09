enum PlantCategory {
  houseplant,
  herb,
  vegetable,
  shrub,
  perennial,
  succulent,
  cactus,
  tree,
}

enum PlantLight { directSun, brightIndirect, partialShade, shade }

enum PlantWateringHint {
  letTopDry,
  keepEvenlyMoist,
  letDryBetween,
  waterDeeply,
  sparinglyInWinter,
  checkAfterRain,
}

enum PlantLocation { indoor, outdoorPot, inGround }

enum PlantPotSize { small, medium, large }

enum PlantSeason { summer, winter }

enum PlantEventType { water, fertilise, repot, prune, note }

enum PlantSoilFeedback { moist, dry }

class PlantWateringRange {
  const PlantWateringRange(this.min, this.max);

  factory PlantWateringRange.fromJson(Map<String, Object?> json) {
    final min = json['min'] as int;
    final max = json['max'] as int;
    if (min < 1 || min > max) {
      throw const FormatException('Invalid plant watering range');
    }
    return PlantWateringRange(min, max);
  }

  final int min;
  final int max;

  int get midpoint => ((min + max) / 2).round();
}

class PlantSpecies {
  const PlantSpecies({
    required this.id,
    required this.latinName,
    required this.commonNames,
    required this.category,
    required this.light,
    required this.summer,
    required this.winter,
    required this.wateringHint,
    required this.reviewed,
    this.aliases = const [],
  });

  factory PlantSpecies.fromJson(Map<String, Object?> json) {
    return PlantSpecies(
      id: json['id'] as String,
      latinName: json['latinName'] as String,
      commonNames: Map.unmodifiable(
        (json['commonNames'] as Map<String, Object?>).cast<String, String>(),
      ),
      category: PlantCategory.values.byName(json['category'] as String),
      light: PlantLight.values.byName(json['light'] as String),
      summer: PlantWateringRange.fromJson(
        json['summer'] as Map<String, Object?>,
      ),
      winter: PlantWateringRange.fromJson(
        json['winter'] as Map<String, Object?>,
      ),
      wateringHint: PlantWateringHint.values.byName(
        json['wateringHint'] as String,
      ),
      reviewed: json['reviewed'] as bool,
      aliases: List.unmodifiable(
        (json['aliases'] as List<Object?>? ?? []).cast<String>(),
      ),
    );
  }

  final String id;
  final String latinName;
  final Map<String, String> commonNames;
  final PlantCategory category;
  final PlantLight light;
  final PlantWateringRange summer;
  final PlantWateringRange winter;
  final PlantWateringHint wateringHint;
  final bool reviewed;
  final List<String> aliases;

  String nameFor(String languageCode) =>
      commonNames[languageCode] ?? commonNames['en'] ?? latinName;
}

enum PlantIdentificationSource { savedBarcode, catalogBarcode, labelText }

class PlantIdentification {
  const PlantIdentification(this.species, this.source);

  final PlantSpecies species;
  final PlantIdentificationSource source;
}
