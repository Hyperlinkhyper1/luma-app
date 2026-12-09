import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';

import '../../card_wallet/card_formats.dart';
import 'plant_care_models.dart';
import 'plant_watering_schedule.dart';

part 'plant_care_database.g.dart';

/// Encodes a calendar day without a time zone or time of day.
class PlantCalendarDateConverter extends TypeConverter<DateTime, int> {
  const PlantCalendarDateConverter();

  static const _millisecondsPerDay = Duration.millisecondsPerDay;

  @override
  DateTime fromSql(int fromDb) => DateTime.fromMillisecondsSinceEpoch(
    fromDb * _millisecondsPerDay,
    isUtc: true,
  );

  @override
  int toSql(DateTime value) =>
      plantCalendarDate(value).millisecondsSinceEpoch ~/ _millisecondsPerDay;
}

class PlantCarePlants extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get nickname => text().withLength(min: 1, max: 120)();
  TextColumn get speciesId => text()();
  TextColumn get barcode => text().nullable()();
  TextColumn get location => textEnum<PlantLocation>()();
  TextColumn get potSize => textEnum<PlantPotSize>()();
  IntColumn get acquiredOn =>
      integer().map(const PlantCalendarDateConverter())();
  IntColumn get adjustment => integer().withDefault(const Constant(0))();
  TextColumn get photoPath => text().nullable()();
}

@TableIndex(name: 'plant_care_event_timeline', columns: {#plantId, #date})
class PlantCareEvents extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get plantId =>
      integer().references(PlantCarePlants, #id, onDelete: KeyAction.cascade)();
  TextColumn get type => textEnum<PlantEventType>()();
  IntColumn get date => integer().map(const PlantCalendarDateConverter())();
  TextColumn get note => text().nullable()();
  TextColumn get soilFeedback => textEnum<PlantSoilFeedback>().nullable()();
}

class PlantBarcodeMappings extends Table {
  TextColumn get barcode => text()();
  TextColumn get speciesId => text()();
  TextColumn get format => textEnum<CardFormat>().nullable()();

  @override
  Set<Column> get primaryKey => {barcode};
}

@DriftDatabase(tables: [PlantCarePlants, PlantCareEvents, PlantBarcodeMappings])
class PlantCareDatabase extends _$PlantCareDatabase {
  PlantCareDatabase([QueryExecutor? executor])
    : super(
        executor ??
            driftDatabase(
              name: 'luma_plant_care',
              native: DriftNativeOptions(
                databaseDirectory: getApplicationSupportDirectory,
              ),
            ),
      );

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    beforeOpen: (_) => customStatement('PRAGMA foreign_keys = ON'),
  );
}
