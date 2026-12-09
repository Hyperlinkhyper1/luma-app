import 'package:drift/drift.dart';

import '../../card_wallet/card_wallet_scanner.dart';
import 'plant_care_database.dart';
import 'plant_care_models.dart';
import 'plant_catalog.dart';
import 'plant_watering_schedule.dart';

export 'plant_catalog.dart' show PlantCatalog;
export 'plant_watering_schedule.dart' show PlantSchedule;

class PlantOverview {
  const PlantOverview({
    required this.plant,
    required this.species,
    required this.lastWateredOn,
  });

  final PlantCarePlant plant;
  final PlantSpecies species;
  final DateTime? lastWateredOn;
}

class PlantCareRepository {
  PlantCareRepository(
    this._db, {
    Future<PlantCatalog> Function()? loadCatalog,
    DateTime Function()? clock,
    this._onStorageChanged,
  }) : _loadCatalog = loadCatalog ?? PlantCatalog.load,
       _clock = clock ?? DateTime.now;

  final PlantCareDatabase _db;
  final Future<PlantCatalog> Function() _loadCatalog;
  final DateTime Function() _clock;
  final void Function()? _onStorageChanged;
  late final Future<PlantCatalog> catalog = _loadCatalog();

  DateTime get today => plantCalendarDate(_clock());

  Future<PlantIdentification?> identify({
    BarcodeScanResult? barcode,
    String? labelText,
  }) async {
    final plantCatalog = await catalog;
    final key = normalizePlantBarcode(barcode?.value);
    if (key != null) {
      final saved = await (_db.select(
        _db.plantBarcodeMappings,
      )..where((row) => row.barcode.equals(key))).getSingleOrNull();
      final savedSpecies = saved == null
          ? null
          : plantCatalog.byId(saved.speciesId);
      if (savedSpecies != null) {
        return PlantIdentification(
          savedSpecies,
          PlantIdentificationSource.savedBarcode,
        );
      }
      final bundled = plantCatalog.findBarcode(key);
      if (bundled != null) {
        return PlantIdentification(
          bundled,
          PlantIdentificationSource.catalogBarcode,
        );
      }
    }

    if (labelText == null) return null;
    final matched = plantCatalog.matchLabelText(labelText);
    return matched == null
        ? null
        : PlantIdentification(matched, PlantIdentificationSource.labelText);
  }

  Future<void> confirmBarcode(
    BarcodeScanResult barcode,
    String speciesId,
  ) async {
    final key = normalizePlantBarcode(barcode.value);
    if (key == null) return;
    await _requireSpecies(speciesId);
    await _saveBarcode(key, barcode, speciesId);
    _onStorageChanged?.call();
  }

  Future<int> addPlant({
    required String nickname,
    required String speciesId,
    required PlantLocation location,
    required PlantPotSize potSize,
    required DateTime acquiredOn,
    BarcodeScanResult? barcode,
    String? photoPath,
  }) async {
    await _requireSpecies(speciesId);
    final key = normalizePlantBarcode(barcode?.value);
    final id = await _db.transaction(() async {
      final id = await _db
          .into(_db.plantCarePlants)
          .insert(
            PlantCarePlantsCompanion.insert(
              nickname: nickname.trim(),
              speciesId: speciesId,
              barcode: Value(key),
              location: location,
              potSize: potSize,
              acquiredOn: acquiredOn,
              photoPath: Value(photoPath),
            ),
          );
      if (key != null && barcode != null) {
        await _saveBarcode(key, barcode, speciesId);
      }
      return id;
    });
    _onStorageChanged?.call();
    return id;
  }

  Stream<List<PlantOverview>> watchPlants() async* {
    final plantCatalog = await catalog;
    final plants = _db.plantCarePlants;
    final events = _db.plantCareEvents;
    final latestWater = events.date.max();
    final query =
        _db.select(plants).join([
            leftOuterJoin(
              events,
              events.plantId.equalsExp(plants.id) &
                  events.type.equalsValue(PlantEventType.water),
              useColumns: false,
            ),
          ])
          ..addColumns([latestWater])
          ..groupBy([plants.id])
          ..orderBy([
            OrderingTerm.asc(plants.nickname),
            OrderingTerm.asc(plants.id),
          ]);

    yield* query.watch().map((rows) {
      return [
        for (final row in rows)
          if (plantCatalog.byId(row.readTable(plants).speciesId)
              case final PlantSpecies species)
            PlantOverview(
              plant: row.readTable(plants),
              species: species,
              lastWateredOn: switch (row.read(latestWater)) {
                final int day => const PlantCalendarDateConverter().fromSql(
                  day,
                ),
                null => null,
              },
            ),
      ];
    });
  }

  Stream<List<PlantCareEvent>> watchEvents(int plantId) =>
      (_db.select(_db.plantCareEvents)
            ..where((row) => row.plantId.equals(plantId))
            ..orderBy([
              (row) => OrderingTerm.desc(row.date),
              (row) => OrderingTerm.desc(row.id),
            ]))
          .watch();

  PlantSchedule scheduleFor(PlantOverview plant, {DateTime? today}) =>
      _calculateSchedule(
        plant.plant,
        plant.species,
        plant.lastWateredOn,
        today ?? this.today,
      );

  Future<void> logEvent({
    required int plantId,
    required PlantEventType type,
    DateTime? date,
    String? note,
    PlantSoilFeedback? soilFeedback,
  }) async {
    final eventDate = plantCalendarDate(date ?? today);
    await _db.transaction(() async {
      if (soilFeedback != null) {
        final plant = await (_db.select(
          _db.plantCarePlants,
        )..where((row) => row.id.equals(plantId))).getSingle();
        final species = await _requireSpecies(plant.speciesId);
        final lastWatered = await _lastWateredOnOrBefore(plantId, eventDate);
        final schedule = _calculateSchedule(
          plant,
          species,
          lastWatered,
          eventDate,
        );
        final adjustment = schedule.withFeedback(soilFeedback, eventDate);
        if (adjustment != plant.adjustment) {
          await (_db.update(_db.plantCarePlants)
                ..where((row) => row.id.equals(plantId)))
              .write(PlantCarePlantsCompanion(adjustment: Value(adjustment)));
        }
      }
      await _db
          .into(_db.plantCareEvents)
          .insert(
            PlantCareEventsCompanion.insert(
              plantId: plantId,
              type: type,
              date: eventDate,
              note: Value(note?.trim()),
              soilFeedback: Value(soilFeedback),
            ),
          );
    });
    _onStorageChanged?.call();
  }

  Future<PlantSpecies> _requireSpecies(String speciesId) async =>
      (await catalog).byId(speciesId) ??
      (throw ArgumentError.value(
        speciesId,
        'speciesId',
        'Unknown plant species',
      ));

  Future<void> _saveBarcode(
    String key,
    BarcodeScanResult barcode,
    String speciesId,
  ) => _db
      .into(_db.plantBarcodeMappings)
      .insertOnConflictUpdate(
        PlantBarcodeMappingsCompanion.insert(
          barcode: key,
          speciesId: speciesId,
          format: barcode.format == null
              ? const Value.absent()
              : Value(barcode.format),
        ),
      );

  Future<DateTime?> _lastWateredOnOrBefore(int plantId, DateTime date) async {
    const converter = PlantCalendarDateConverter();
    final query = _db.select(_db.plantCareEvents)
      ..where(
        (row) =>
            row.plantId.equals(plantId) &
            row.type.equalsValue(PlantEventType.water) &
            row.date.isSmallerOrEqualValue(converter.toSql(date)),
      )
      ..orderBy([(row) => OrderingTerm.desc(row.date)])
      ..limit(1);
    return (await query.getSingleOrNull())?.date;
  }

  PlantSchedule _calculateSchedule(
    PlantCarePlant plant,
    PlantSpecies species,
    DateTime? lastWatered,
    DateTime date,
  ) => calculatePlantSchedule(
    species: species,
    location: plant.location,
    potSize: plant.potSize,
    anchor: lastWatered ?? plant.acquiredOn,
    today: date,
    adjustment: plant.adjustment,
  );
}
