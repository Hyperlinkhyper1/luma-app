import 'plant_care_models.dart';

/// A date as shown on the user's calendar, independent of clock changes.
DateTime plantCalendarDate(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day);

DateTime addPlantCalendarDays(DateTime date, int days) =>
    DateTime.utc(date.year, date.month, date.day + days);

const plantLocationFactors = {
  PlantLocation.indoor: 1.0,
  PlantLocation.outdoorPot: 0.8,
  PlantLocation.inGround: 1.2,
};

const plantPotSizeFactors = {
  PlantPotSize.small: 0.8,
  PlantPotSize.medium: 1.0,
  PlantPotSize.large: 1.2,
};

class PlantSchedule {
  const PlantSchedule._({
    required this.season,
    required this.baseDays,
    required this.locationFactor,
    required this.potSizeFactor,
    required this.adjustment,
    required this.intervalDays,
    required this.dueOn,
    required this.range,
  });

  final PlantSeason season;
  final int baseDays;
  final double locationFactor;
  final double potSizeFactor;
  final int adjustment;
  final int intervalDays;
  final DateTime dueOn;
  final PlantWateringRange range;

  /// The adjustment the plant should retain after a soil observation.
  int withFeedback(PlantSoilFeedback feedback, DateTime date) {
    final adjustmentChange = switch (feedback) {
      PlantSoilFeedback.moist => 1,
      PlantSoilFeedback.dry when plantCalendarDate(date).isBefore(dueOn) => -1,
      PlantSoilFeedback.dry => 0,
    };
    final adjustedInterval = (intervalDays + adjustmentChange).clamp(
      range.min,
      range.max,
    );
    return adjustment + adjustedInterval - intervalDays;
  }
}

PlantSchedule calculatePlantSchedule({
  required PlantSpecies species,
  required PlantLocation location,
  required PlantPotSize potSize,
  required DateTime anchor,
  required DateTime today,
  required int adjustment,
}) {
  final season =
      today.month >= DateTime.april && today.month <= DateTime.september
      ? PlantSeason.summer
      : PlantSeason.winter;
  final range = season == PlantSeason.summer ? species.summer : species.winter;
  final baseDays = range.midpoint;
  final locationFactor = plantLocationFactors[location]!;
  final potSizeFactor = location == PlantLocation.inGround
      ? 1.0
      : plantPotSizeFactors[potSize]!;
  final seasonalBaseline = (baseDays * locationFactor * potSizeFactor)
      .round()
      .clamp(range.min, range.max);
  final interval = (seasonalBaseline + adjustment).clamp(range.min, range.max);
  return PlantSchedule._(
    season: season,
    baseDays: baseDays,
    locationFactor: locationFactor,
    potSizeFactor: potSizeFactor,
    adjustment: interval - seasonalBaseline,
    intervalDays: interval,
    dueOn: addPlantCalendarDays(anchor, interval),
    range: range,
  );
}
