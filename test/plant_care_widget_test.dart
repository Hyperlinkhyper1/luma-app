import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/app/widgets.dart';
import 'package:luma/features/plugins/installed/plant_care/data/plant_care_database.dart';
import 'package:luma/features/plugins/installed/plant_care/data/plant_care_models.dart';
import 'package:luma/features/plugins/installed/plant_care/data/plant_care_repository.dart';
import 'package:luma/features/plugins/installed/plant_care/plant_care_page.dart';
import 'package:luma/features/plugins/installed/plant_care/plant_care_scope.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

void main() {
  late PlantCareDatabase database;
  late PlantCareRepository repository;
  final today = DateTime.utc(2026, 6, 15);
  const species = PlantSpecies(
    id: 'monstera-deliciosa',
    latinName: 'Monstera deliciosa',
    commonNames: {'en': 'Swiss cheese plant', 'nl': 'Gatenplant'},
    category: PlantCategory.houseplant,
    light: PlantLight.brightIndirect,
    summer: PlantWateringRange(6, 6),
    winter: PlantWateringRange(12, 12),
    wateringHint: PlantWateringHint.letTopDry,
    reviewed: false,
  );

  setUp(() {
    database = PlantCareDatabase(NativeDatabase.memory());
    repository = PlantCareRepository(
      database,
      loadCatalog: () async => PlantCatalog([species]),
      clock: () => today,
    );
  });
  tearDown(() => database.close());

  Future<void> openPage(WidgetTester tester) async {
    await tester.pumpWidget(
      PlantCareScope(
        repository: repository,
        child: MaterialApp(
          theme: LumaTheme.from(Brightness.light),
          localizationsDelegates: L.localizationsDelegates,
          supportedLocales: L.supportedLocales,
          home: const Scaffold(body: PlantCarePage()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<int> addPlant(String name, DateTime date) => repository.addPlant(
    nickname: name,
    speciesId: species.id,
    location: PlantLocation.indoor,
    potSize: PlantPotSize.medium,
    acquiredOn: date,
  );

  testWidgets('Due and overdue rows both water a plant in one tap', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await addPlant('Window plant', DateTime.utc(2026, 6, 9));
    await addPlant('Desk plant', DateTime.utc(2026, 6, 8));
    await addPlant('Kitchen plant', DateTime.utc(2026, 6, 12));
    await openPage(tester);

    expect(find.text('Due today'), findsOneWidget);
    expect(find.text('Overdue'), findsOneWidget);
    expect(find.textContaining('Estimated next watering'), findsWidgets);

    final waterButton = find.widgetWithText(LumaPrimaryButton, 'Water');
    expect(waterButton, findsNWidgets(2));
    await tester.tap(waterButton.first);
    await tester.pumpAndSettle();
    expect(find.text('Overdue'), findsNothing);
    expect(find.text('Due today'), findsOneWidget);
    await tester.tap(waterButton);
    await tester.pumpAndSettle();
    expect(find.text('No plants are due for watering.'), findsOneWidget);
    expect(waterButton, findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
  });

  testWidgets(
    'Windows typed barcode falls back to Dutch name search and is remembered',
    (tester) async {
      await openPage(tester);
      await tester.tap(find.text('Add plant'));
      await tester.pumpAndSettle();

      expect(find.text('Scan barcode'), findsNothing);
      await tester.enterText(find.byType(TextField), ' 0012345678901 ');
      await tester.pump();
      await tester.tap(find.byTooltip('Look up barcode'));
      await tester.pumpAndSettle();
      expect(find.text('Choose a species'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'gatenplant');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Swiss cheese plant'));
      await tester.pumpAndSettle();
      expect(
        find.text('Estimate · check the soil before watering.'),
        findsOneWidget,
      );

      final save = find.widgetWithText(LumaPrimaryButton, 'Save');
      await tester.drag(find.byType(ListView), const Offset(0, -400));
      await tester.pumpAndSettle();
      await tester.tap(save.hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('Plants'), findsOneWidget);
      expect(find.textContaining('Estimated next watering'), findsWidgets);

      await tester.tap(find.text('Add plant'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '012345678901');
      await tester.pump();
      await tester.tap(find.byTooltip('Look up barcode'));
      await tester.pumpAndSettle();
      expect(find.text('Monstera deliciosa'), findsOneWidget);
      expect(find.text('Search common or Latin names'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    },
    variant: const TargetPlatformVariant({TargetPlatform.windows}),
  );
}
