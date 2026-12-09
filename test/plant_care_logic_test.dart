import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/card_wallet/card_formats.dart';
import 'package:luma/features/plugins/installed/card_wallet/card_wallet_scanner.dart';
import 'package:luma/features/plugins/installed/plant_care/data/plant_care_database.dart';
import 'package:luma/features/plugins/installed/plant_care/data/plant_care_models.dart';
import 'package:luma/features/plugins/installed/plant_care/data/plant_care_repository.dart';
import 'package:luma/features/plugins/installed/plant_care/data/plant_catalog.dart';
import 'package:luma/features/plugins/installed/plant_care/data/plant_watering_schedule.dart';

const _monstera = PlantSpecies(
  id: 'monstera',
  latinName: 'Monstera deliciosa',
  commonNames: {'en': 'Swiss cheese plant', 'nl': 'Gatenplant'},
  category: PlantCategory.houseplant,
  light: PlantLight.brightIndirect,
  summer: PlantWateringRange(4, 8),
  winter: PlantWateringRange(8, 16),
  wateringHint: PlantWateringHint.letTopDry,
  reviewed: false,
);

const _basil = PlantSpecies(
  id: 'basil',
  latinName: 'Ocimum basilicum',
  commonNames: {'en': 'Basil', 'nl': 'Basilicum'},
  category: PlantCategory.herb,
  light: PlantLight.directSun,
  summer: PlantWateringRange(2, 4),
  winter: PlantWateringRange(5, 9),
  wateringHint: PlantWateringHint.keepEvenlyMoist,
  reviewed: false,
);

const _ean = BarcodeScanResult(
  value: ' 0012345678905\n',
  format: CardFormat.ean13,
);
const _upc = BarcodeScanResult(value: '012345678905', format: CardFormat.upcA);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('normalizes whitespace, leading zeros, and equivalent EAN and UPC', () {
    expect(normalizePlantBarcode(_ean.value), '12345678905');
    expect(
      normalizePlantBarcode(_upc.value),
      normalizePlantBarcode(_ean.value),
    );
    expect(normalizePlantBarcode(' 000  '), '0');
    expect(normalizePlantBarcode('\n\t  '), isNull);
    expect(normalizePlantBarcode('AB-12'), 'AB-12');
  });

  test(
    'bundled catalog has unique IDs, every locale, and valid ranges',
    () async {
      final catalog = await PlantCatalog.load();
      expect(catalog.species.length, greaterThanOrEqualTo(150));
      expect(
        catalog.species.map((species) => species.id).toSet().length,
        catalog.species.length,
      );
      for (final species in catalog.species) {
        expect(species.id, isNotEmpty);
        expect(species.latinName, isNotEmpty);
        expect(
          species.commonNames.keys,
          containsAll(['en', 'nl', 'fr', 'es', 'zh']),
        );
        expect(species.commonNames.values, everyElement(isNotEmpty));
        expect(species.summer.min, lessThanOrEqualTo(species.summer.max));
        expect(species.winter.min, lessThanOrEqualTo(species.winter.max));
        expect(species.summer.min, isPositive);
        expect(species.winter.min, isPositive);
      }
    },
  );

  test(
    'label matching accepts Dutch, English, Latin, aliases, and OCR typos',
    () async {
      final catalog = await PlantCatalog.load();
      for (final label in [
        'Kamerplanten\nGATENPLANT • 17 cm',
        'Swiss-cheese plant\nC12',
        'Monstera delicosa 12 cm',
        'Gatneplant 17 cm',
        '龟背竹盆栽',
      ]) {
        expect(
          catalog.matchLabelText(label)?.id,
          'monstera-deliciosa',
          reason: label,
        );
      }
      expect(
        catalog.matchLabelText('Sansevieria trifasciata')?.id,
        'dracaena-trifasciata',
      );
      expect(catalog.matchLabelText('01020111\n14 cm'), isNull);
      expect(catalog.search('Gatneplant').first.id, 'monstera-deliciosa');
    },
  );

  test('uses the seasonal base, location, and pot-size factors', () {
    final anchor = DateTime(2026, 4, 1, 21, 15);
    PlantSchedule schedule(
      int month,
      PlantLocation location,
      PlantPotSize size,
    ) => calculatePlantSchedule(
      species: _monstera,
      location: location,
      potSize: size,
      anchor: anchor,
      today: DateTime(2026, month, 1),
      adjustment: 0,
    );

    final summer = schedule(4, PlantLocation.indoor, PlantPotSize.medium);
    expect(summer.season, PlantSeason.summer);
    expect(summer.baseDays, 6);
    expect(summer.intervalDays, 6);
    expect(summer.dueOn, DateTime.utc(2026, 4, 7));

    final smallOutdoor = schedule(
      9,
      PlantLocation.outdoorPot,
      PlantPotSize.small,
    );
    expect(smallOutdoor.locationFactor, .8);
    expect(smallOutdoor.potSizeFactor, .8);
    expect(smallOutdoor.intervalDays, 4);

    final largeGround = schedule(
      10,
      PlantLocation.inGround,
      PlantPotSize.large,
    );
    expect(largeGround.season, PlantSeason.winter);
    expect(largeGround.baseDays, 12);
    expect(largeGround.locationFactor, 1.2);
    expect(largeGround.potSizeFactor, 1);
    expect(largeGround.intervalDays, 14);
    expect(
      schedule(10, PlantLocation.inGround, PlantPotSize.small).intervalDays,
      largeGround.intervalDays,
    );
    final largeIndoor = schedule(10, PlantLocation.indoor, PlantPotSize.large);
    expect(largeIndoor.potSizeFactor, 1.2);
    expect(largeIndoor.intervalDays, 14);
  });

  test('soil feedback stays within bounds and dry feedback must be early', () {
    final anchor = DateTime(2026, 6, 1);
    PlantSchedule schedule(int adjustment) => calculatePlantSchedule(
      species: _monstera,
      location: PlantLocation.indoor,
      potSize: PlantPotSize.medium,
      anchor: anchor,
      today: anchor,
      adjustment: adjustment,
    );

    final base = schedule(0);
    expect(base.withFeedback(PlantSoilFeedback.moist, anchor), 1);
    expect(base.withFeedback(PlantSoilFeedback.dry, anchor), -1);
    expect(base.withFeedback(PlantSoilFeedback.dry, base.dueOn), 0);
    expect(base.withFeedback(PlantSoilFeedback.dry, DateTime(2026, 6, 9)), 0);
    expect(schedule(2).withFeedback(PlantSoilFeedback.moist, anchor), 2);
    expect(schedule(-2).withFeedback(PlantSoilFeedback.dry, anchor), -2);
  });

  test('keeps calendar dates across the March and October clock changes', () {
    expect(
      addPlantCalendarDays(DateTime(2026, 3, 28, 23, 45), 2),
      DateTime.utc(2026, 3, 30),
    );
    expect(
      addPlantCalendarDays(DateTime(2026, 10, 24, 0, 15), 2),
      DateTime.utc(2026, 10, 26),
    );
    const converter = PlantCalendarDateConverter();
    final leapDay = DateTime(2028, 2, 29, 23, 45);
    expect(
      converter.fromSql(converter.toSql(leapDay)),
      DateTime.utc(2028, 2, 29),
    );
  });

  group('local Plant Care repository', () {
    late PlantCareDatabase database;
    late PlantCareRepository repository;

    setUp(() {
      database = PlantCareDatabase(NativeDatabase.memory());
      repository = PlantCareRepository(
        database,
        loadCatalog: () async => PlantCatalog(
          [_monstera, _basil],
          barcodes: {_ean.value: _monstera.id},
        ),
        clock: () => DateTime(2026, 6, 5, 20, 45),
      );
    });

    tearDown(() => database.close());

    test(
      'identifies saved barcode before bundled barcode before OCR text',
      () async {
        final bundled = await repository.identify(
          barcode: _upc,
          labelText: 'Basil',
        );
        expect(bundled?.species.id, _monstera.id);
        expect(bundled?.source, PlantIdentificationSource.catalogBarcode);

        await repository.confirmBarcode(_ean, _basil.id);
        final saved = await repository.identify(
          barcode: _upc,
          labelText: 'Gatenplant',
        );
        expect(saved?.species.id, _basil.id);
        expect(saved?.source, PlantIdentificationSource.savedBarcode);

        const unknown = BarcodeScanResult(value: 'another-code');
        final ocr = await repository.identify(
          barcode: unknown,
          labelText: 'Gatenplant',
        );
        expect(ocr?.species.id, _monstera.id);
        expect(ocr?.source, PlantIdentificationSource.labelText);
        expect(await repository.identify(barcode: unknown), isNull);
      },
    );

    test(
      'creating a plant saves its confirmed typed barcode and photo path',
      () async {
        const typed = BarcodeScanResult(value: '  000042  ');
        const photo = 'C:/Pictures/original.jpg';
        final id = await repository.addPlant(
          nickname: '  Kitchen basil  ',
          speciesId: _basil.id,
          location: PlantLocation.outdoorPot,
          potSize: PlantPotSize.small,
          acquiredOn: DateTime(2026, 6, 3, 13, 30),
          barcode: typed,
          photoPath: photo,
        );

        final plant = (await repository.watchPlants().first).single.plant;
        expect(plant.id, id);
        expect(plant.nickname, 'Kitchen basil');
        expect(plant.barcode, '42');
        expect(plant.photoPath, photo);
        expect(plant.acquiredOn, DateTime.utc(2026, 6, 3));
        final saved = await repository.identify(
          barcode: const BarcodeScanResult(value: '42'),
        );
        expect(saved?.species.id, _basil.id);
        expect(saved?.source, PlantIdentificationSource.savedBarcode);
      },
    );

    test(
      'tracks timeline and soil feedback while only water moves the anchor',
      () async {
        final id = await repository.addPlant(
          nickname: 'Hall monstera',
          speciesId: _monstera.id,
          location: PlantLocation.indoor,
          potSize: PlantPotSize.medium,
          acquiredOn: DateTime(2026, 6, 1),
        );
        Future<PlantOverview> overview() async =>
            (await repository.watchPlants().first).single;

        final initial = await overview();
        expect(initial.lastWateredOn, isNull);
        expect(repository.scheduleFor(initial).dueOn, DateTime.utc(2026, 6, 7));
        await repository.logEvent(
          plantId: id,
          type: PlantEventType.note,
          soilFeedback: PlantSoilFeedback.dry,
        );
        await repository.logEvent(plantId: id, type: PlantEventType.fertilise);
        final observed = await overview();
        expect(observed.lastWateredOn, isNull);
        expect(observed.plant.adjustment, -1);
        expect(
          repository.scheduleFor(observed).dueOn,
          DateTime.utc(2026, 6, 6),
        );

        await repository.logEvent(plantId: id, type: PlantEventType.water);
        await repository.logEvent(
          plantId: id,
          type: PlantEventType.water,
          date: DateTime(2026, 6, 2),
        );
        final watered = await overview();
        expect(watered.lastWateredOn, DateTime.utc(2026, 6, 5));
        expect(
          repository.scheduleFor(watered).dueOn,
          DateTime.utc(2026, 6, 10),
        );
        final events = await repository.watchEvents(id).first;
        expect(events.map((event) => event.type), [
          PlantEventType.water,
          PlantEventType.fertilise,
          PlantEventType.note,
          PlantEventType.water,
        ]);
        expect(events[2].soilFeedback, PlantSoilFeedback.dry);
        expect(events.first.date, DateTime.utc(2026, 6, 5));
      },
    );
  });
}
