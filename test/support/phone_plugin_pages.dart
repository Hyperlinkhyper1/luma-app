import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:luma/features/converter/tools/audio_editor_view.dart';
import 'package:luma/features/converter/tools/collage_maker_view.dart';
import 'package:luma/features/converter/tools/downscaler_view.dart';
import 'package:luma/features/converter/tools/file_corruptor_view.dart';
import 'package:luma/features/converter/tools/file_fixer_view.dart';
import 'package:luma/features/converter/tools/image_editor_view.dart';
import 'package:luma/features/converter/tools/picture_converter_view.dart';
import 'package:luma/features/converter/tools/schematic_converter_view.dart';
import 'package:luma/features/converter/tools/video_downscaler_view.dart';
import 'package:luma/features/plugins/installed/calendar/calendar_page.dart';
import 'package:luma/features/plugins/installed/calendar/calendar_repository.dart';
import 'package:luma/features/plugins/installed/calendar/calendar_scope.dart';
import 'package:luma/features/plugins/installed/calendar/data/calendar_database.dart';
import 'package:luma/features/plugins/installed/card_wallet/card_formats.dart';
import 'package:luma/features/plugins/installed/card_wallet/card_wallet_page.dart';
import 'package:luma/features/plugins/installed/card_wallet/card_wallet_repository.dart';
import 'package:luma/features/plugins/installed/card_wallet/card_wallet_scope.dart';
import 'package:luma/features/plugins/installed/card_wallet/data/card_wallet_database.dart';
import 'package:luma/features/plugins/installed/data_management/data/data_management_database.dart';
import 'package:luma/features/plugins/installed/data_management/data_management_page.dart';
import 'package:luma/features/plugins/installed/data_management/data_management_repository.dart';
import 'package:luma/features/plugins/installed/data_management/data_management_scope.dart';
import 'package:luma/features/plugins/installed/errands/data/errands_database.dart';
import 'package:luma/features/plugins/installed/errands/errands_page.dart';
import 'package:luma/features/plugins/installed/errands/errands_repository.dart';
import 'package:luma/features/plugins/installed/errands/errands_scope.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/data/minecraft_launcher_database.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_repository.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_scope.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/accounts_tab.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/servers_tab.dart';
import 'package:luma/features/plugins/installed/mood_journal/data/mood_journal_database.dart';
import 'package:luma/features/plugins/installed/mood_journal/mood_journal_page.dart';
import 'package:luma/features/plugins/installed/mood_journal/mood_journal_repository.dart';
import 'package:luma/features/plugins/installed/mood_journal/mood_journal_scope.dart';
import 'package:luma/features/plugins/installed/price_tracker/price_tracker_page.dart';
import 'package:luma/features/plugins/installed/price_tracker/price_tracker_repository.dart';
import 'package:luma/features/plugins/installed/price_tracker/price_tracker_scope.dart';
import 'package:luma/features/plugins/installed/recipe_book/data/recipe_book_database.dart';
import 'package:luma/features/plugins/installed/recipe_book/recipe_book_controller.dart';
import 'package:luma/features/plugins/installed/recipe_book/recipe_book_page.dart';
import 'package:luma/features/plugins/installed/recipe_book/recipe_book_scope.dart';
import 'package:luma/features/plugins/installed/recipe_book/recipe_models.dart';
import 'package:luma/features/plugins/installed/school/data/school_database.dart';
import 'package:luma/features/plugins/installed/school/school_page.dart';
import 'package:luma/features/plugins/installed/school/school_repository.dart';
import 'package:luma/features/plugins/installed/school/school_scope.dart';
import 'package:luma/security/secure_secret_store.dart';
import 'package:luma/sync/sync_service.dart';

class _Secrets extends SecureSecretStore {
  final _values = <String, String>{};
  @override
  Future<String?> read(String name) async => _values[name];
  @override
  Future<void> write(String name, String value) async => _values[name] = value;
  @override
  Future<void> delete(String name) async => _values.remove(name);
}

/// Pages that keep their data in a database, filled with names as long as
/// people really type them.
Future<Map<String, Widget Function()>> phonePluginPages(
  WidgetTester tester,
  SyncService sync,
) async {
  final now = DateTime.now();
  final calendarDb = CalendarDatabase(NativeDatabase.memory());
  final calendar = CalendarRepository(calendarDb);
  final errandsDb = ErrandsDatabase(NativeDatabase.memory());
  final errands = ErrandsRepository(errandsDb);
  final dataDb = DataManagementDatabase(NativeDatabase.memory());
  final data = DataManagementRepository(dataDb);
  final cardsDb = CardWalletDatabase(NativeDatabase.memory());
  final cards = CardWalletRepository(cardsDb);
  final moodDb = MoodJournalDatabase(NativeDatabase.memory());
  final mood = MoodJournalRepository(moodDb);
  final schoolDb = SchoolDatabase(NativeDatabase.memory());
  final school = SchoolRepository(schoolDb);
  final minecraftDb = MinecraftLauncherDatabase(NativeDatabase.memory());
  late final MinecraftLauncherRepository minecraft;
  final recipesDb = RecipeBookDatabase(NativeDatabase.memory());
  late final RecipeBookController recipes;
  late final PriceTrackerRepository prices;
  for (final close in [
    calendarDb.close,
    errandsDb.close,
    dataDb.close,
    cardsDb.close,
    moodDb.close,
    schoolDb.close,
    minecraftDb.close,
    recipesDb.close,
  ]) {
    addTearDown(close);
  }

  await tester.runAsync(() async {
    minecraft = MinecraftLauncherRepository(
      minecraftDb,
      secretStore: _Secrets(),
    );
    recipes = RecipeBookController(sync, recipesDb);
    prices = PriceTrackerRepository();
    await calendar.add(
      title: 'Parent-teacher conference with the mathematics department',
      location: 'Gemeenschappelijke vergaderruimte',
      start: now,
      end: now.add(const Duration(hours: 1)),
    );
    await errands.addCategory(name: 'Huishoudelijk', color: 0xFF7C5AD9);
    await errands.addErrand(
      name: 'Vacuum the downstairs living room',
      repeatUnit: RepeatUnit.weeks,
      repeatEvery: 2,
      firstDue: now.subtract(const Duration(days: 3)),
      notes: 'Including underneath the sofa',
    );
    final set = await data.createDataset('Electricity consumption 2026');
    await data.updateColumns(set, const [
      DataColumnDef(name: 'Month', type: 'text'),
      DataColumnDef(name: 'Kilowatt-hours', type: 'number'),
    ]);
    await data.addRow(set, {'Month': 'September', 'Kilowatt-hours': '231'});
    await cards.add(
      name: 'Gemeentebibliotheek Amsterdam',
      code: '2912345678901',
      format: CardFormat.code128,
      color: 0xFF7C5AD9,
      category: 'Library',
      notes: 'Membership until December',
    );
    await mood.save(
      date: now.toIso8601String().substring(0, 10),
      mood: 4,
      note: 'A productive afternoon',
      tags: ['exercise', 'friendship'],
    );
    final subject = await school.createSubject('Maatschappijwetenschappen');
    await school.createAssignment(
      subjectId: subject,
      title: 'Presentation about international organisations',
      dueDate: now.add(const Duration(days: 2)),
    );
    await school.createTimetableEntry(
      subjectId: subject,
      dayOfWeek: now.weekday,
      startMinutes: 540,
      endMinutes: 600,
      location: 'Aardrijkskundelokaal',
    );
    await school.createDeck('Vocabulary chapter four', subjectId: subject);
    await minecraft.addOrUpdateMicrosoftAccount(
      username: 'ExamplePlayerName',
      uuid: '00000000000000000000000000000001',
      accessToken: 'a',
      refreshToken: 'r',
      accessTokenExpiresAt: now.add(const Duration(hours: 1)),
    );
    await recipes.addLocalRecipe(
      LocalRecipe(
        id: 'r1',
        title: 'Ovenschotel met zoete aardappel en kikkererwten',
        category: 'dinner',
        servings: 4,
        prepMinutes: 20,
        cookMinutes: 45,
        ingredients: const [
          RecipeIngredient(name: 'Sweet potatoes', amount: '500', unit: 'g'),
        ],
        steps: const ['Preheat the oven to 200 degrees.'],
        createdAt: now,
        updatedAt: now,
      ),
    );
    await recipes.addLocalToPlan(now, recipes.privateRecipes.first);
    final item = await prices.add(
      name: 'Noise-cancelling headphones',
      url: 'https://example.com/headphones',
    );
    await prices.addSnapshot(item.id, 249.95);
    await prices.addSnapshot(item.id, 229.95);
  });

  Widget launcher(Widget page) =>
      MinecraftLauncherScope(repository: minecraft, child: page);
  return {
    'Calendar': () =>
        CalendarScope(repository: calendar, child: const CalendarPage()),
    'Errands': () =>
        ErrandsScope(repository: errands, child: const ErrandsPage()),
    'Data': () => DataManagementScope(
      repository: data,
      child: const DataManagementPage(),
    ),
    'Cards': () =>
        CardWalletScope(repository: cards, child: const CardWalletPage()),
    'Mood': () =>
        MoodJournalScope(repository: mood, child: const MoodJournalPage()),
    'School': () => SchoolScope(repository: school, child: const SchoolPage()),
    'Recipes': () =>
        RecipeBookScope(controller: recipes, child: const RecipeBookPage()),
    'Prices': () =>
        PriceTrackerScope(repository: prices, child: const PriceTrackerPage()),
    'Minecraft accounts': () => launcher(const AccountsTab()),
    'Minecraft servers': () => launcher(const ServersTab()),
    'Audio editor': () => AudioEditorView(onBack: () {}),
    'Collage': () => CollageMakerView(onBack: () {}),
    'Downscaler': () => DownscalerView(onBack: () {}),
    'Corruptor': () => FileCorruptorView(onBack: () {}),
    'Fixer': () => FileFixerView(onBack: () {}),
    'Image editor': () => ImageEditorView(onBack: () {}),
    'Picture converter': () => PictureConverterView(onBack: () {}),
    'Schematics': () => SchematicConverterView(onBack: () {}),
    'Video downscaler': () => VideoDownscalerView(onBack: () {}),
  };
}
