import 'package:flutter/material.dart';

import '../../../../l10n/app_localizations.dart';
import 'data/plant_care_models.dart';
import 'data/plant_care_repository.dart';

String plantDate(BuildContext context, DateTime date) =>
    MaterialLocalizations.of(context).formatShortDate(date);

String plantDueLabel(BuildContext context, PlantOverview plant, DateTime due) {
  final t = L.of(context);
  final date = plantDate(context, due);
  return plant.species.reviewed
      ? t.plantCareNextWatering(date)
      : t.plantCareEstimatedWatering(date);
}

String plantLocationLabel(L t, PlantLocation location) => switch (location) {
  PlantLocation.indoor => t.plantCareIndoor,
  PlantLocation.outdoorPot => t.plantCareOutdoorPot,
  PlantLocation.inGround => t.plantCareInGround,
};

String plantPotLabel(L t, PlantPotSize size) => switch (size) {
  PlantPotSize.small => t.plantCareSmallPot,
  PlantPotSize.medium => t.plantCareMediumPot,
  PlantPotSize.large => t.plantCareLargePot,
};

String plantCategoryLabel(L t, PlantCategory category) => switch (category) {
  PlantCategory.houseplant => t.plantCareHouseplant,
  PlantCategory.herb => t.plantCareHerb,
  PlantCategory.vegetable => t.plantCareVegetable,
  PlantCategory.shrub => t.plantCareShrub,
  PlantCategory.perennial => t.plantCarePerennial,
  PlantCategory.succulent => t.plantCareSucculent,
  PlantCategory.cactus => t.plantCareCactus,
  PlantCategory.tree => t.plantCareTree,
};

String plantLightLabel(L t, PlantLight light) => switch (light) {
  PlantLight.directSun => t.plantCareDirectSun,
  PlantLight.brightIndirect => t.plantCareBrightIndirect,
  PlantLight.partialShade => t.plantCarePartialShade,
  PlantLight.shade => t.plantCareShade,
};

String plantWateringHint(L t, PlantWateringHint hint) => switch (hint) {
  PlantWateringHint.letTopDry => t.plantCareLetTopDry,
  PlantWateringHint.keepEvenlyMoist => t.plantCareKeepEvenlyMoist,
  PlantWateringHint.letDryBetween => t.plantCareLetDryBetween,
  PlantWateringHint.waterDeeply => t.plantCareWaterDeeply,
  PlantWateringHint.sparinglyInWinter => t.plantCareSparinglyInWinter,
  PlantWateringHint.checkAfterRain => t.plantCareCheckAfterRain,
};

String plantEventLabel(L t, PlantEventType type) => switch (type) {
  PlantEventType.water => t.plantCareWatered,
  PlantEventType.fertilise => t.plantCareFertilize,
  PlantEventType.repot => t.plantCareRepot,
  PlantEventType.prune => t.plantCarePrune,
  PlantEventType.note => t.plantCareNote,
};

String plantSoilLabel(L t, PlantSoilFeedback? soil) => switch (soil) {
  PlantSoilFeedback.moist => t.plantCareSoilMoist,
  PlantSoilFeedback.dry => t.plantCareSoilDry,
  null => t.plantCareSoilNone,
};

void showPlantMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}
