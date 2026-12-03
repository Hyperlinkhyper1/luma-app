import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:luma/features/plugins/installed/bulletin_board/bulletin_board_page.dart';
import 'package:luma/features/plugins/installed/bulletin_board/bulletin_board_repository.dart';
import 'package:luma/features/plugins/installed/bulletin_board/bulletin_board_scope.dart';
import 'package:luma/features/plugins/installed/bulletin_board/data/bulletin_board_database.dart';
import 'package:luma/features/plugins/installed/calculator/calculator_page.dart';
import 'package:luma/features/plugins/installed/calculator/calculator_store.dart';
import 'package:luma/features/plugins/installed/card_wallet/card_formats.dart';
import 'package:luma/features/plugins/installed/card_wallet/card_wallet_page.dart';
import 'package:luma/features/plugins/installed/card_wallet/card_wallet_repository.dart';
import 'package:luma/features/plugins/installed/card_wallet/card_wallet_scope.dart';
import 'package:luma/features/plugins/installed/card_wallet/data/card_wallet_database.dart';
import 'package:luma/features/plugins/installed/errands/data/errands_database.dart';
import 'package:luma/features/plugins/installed/errands/errands_page.dart';
import 'package:luma/features/plugins/installed/errands/errands_repository.dart';
import 'package:luma/features/plugins/installed/errands/errands_scope.dart';
import 'package:luma/features/plugins/installed/price_tracker/price_tracker_page.dart';
import 'package:luma/features/plugins/installed/price_tracker/price_tracker_repository.dart';
import 'package:luma/features/plugins/installed/price_tracker/price_tracker_scope.dart';
import 'package:luma/features/plugins/installed/qr_code_generator/data/qr_code_database.dart';
import 'package:luma/features/plugins/installed/qr_code_generator/qr_code_generator_page.dart';
import 'package:luma/features/plugins/installed/qr_code_generator/qr_code_repository.dart';
import 'package:luma/features/plugins/installed/qr_code_generator/qr_code_scope.dart';
import 'package:luma/features/plugins/installed/worth_counter/worth_counter_page.dart';
import 'package:luma/features/plugins/installed/worth_counter/worth_counter_store.dart';
import 'package:luma/features/plugins/installed/calendar/calendar_page.dart';
import 'package:luma/features/plugins/installed/calendar/calendar_repository.dart';
import 'package:luma/features/plugins/installed/calendar/calendar_scope.dart';
import 'package:luma/features/plugins/installed/calendar/data/calendar_database.dart';
import 'package:luma/features/plugins/installed/mood_journal/mood_journal_page.dart';
import 'package:luma/features/plugins/installed/mood_journal/mood_journal_repository.dart';
import 'package:luma/features/plugins/installed/mood_journal/mood_journal_scope.dart';
import 'package:luma/features/plugins/installed/mood_journal/data/mood_journal_database.dart';
import 'package:luma/features/plugins/installed/wifi_speed_test/wifi_speed_test_page.dart';
import 'package:luma/features/plugins/installed/wifi_speed_test/wifi_speed_test_repository.dart';
import 'package:luma/features/plugins/installed/wifi_speed_test/wifi_speed_test_scope.dart';
import 'package:luma/features/plugins/installed/data_management/data_management_page.dart';
import 'package:luma/features/plugins/installed/data_management/data_management_repository.dart';
import 'package:luma/features/plugins/installed/data_management/data_management_scope.dart';
import 'package:luma/features/plugins/installed/data_management/data/data_management_database.dart';
import 'package:luma/features/plugins/installed/usage/usage_page.dart';
import 'package:luma/features/plugins/installed/usage/usage_repository.dart';
import 'package:luma/features/plugins/installed/usage/usage_scope.dart';
import 'package:luma/features/plugins/installed/usage/data/usage_database.dart';
import 'package:luma/features/plugins/installed/mind_map/mind_map_page.dart';
import 'package:luma/features/plugins/installed/mind_map/mind_map_repository.dart';
import 'package:luma/features/plugins/installed/mind_map/mind_map_scope.dart';
import 'package:luma/features/plugins/installed/mind_map/data/mind_map_database.dart';
import 'package:luma/features/plugins/installed/whiteboard/whiteboard_page.dart';
import 'package:luma/features/plugins/installed/whiteboard/whiteboard_repository.dart';
import 'package:luma/features/plugins/installed/whiteboard/whiteboard_scope.dart';
import 'package:luma/features/plugins/installed/whiteboard/data/whiteboard_database.dart';
import 'package:luma/features/plugins/installed/whiteboard/model/whiteboard_element.dart';
import 'package:luma/features/plugins/installed/groceries/groceries_page.dart';
import 'package:luma/features/plugins/installed/groceries/groceries_repository.dart';
import 'package:luma/features/plugins/installed/groceries/groceries_scope.dart';
import 'package:luma/features/plugins/installed/groceries/groceries_api.dart';
import 'package:luma/features/plugins/installed/groceries/data/groceries_database.dart';
import 'package:luma/features/plugins/installed/server_tycoon/server_tycoon_page.dart';
import 'package:luma/features/plugins/installed/server_tycoon/server_tycoon_repository.dart';
import 'package:luma/features/plugins/installed/server_tycoon/server_tycoon_scope.dart';
import 'package:luma/features/plugins/installed/school/school_page.dart';
import 'package:luma/features/plugins/installed/school/school_repository.dart';
import 'package:luma/features/plugins/installed/school/school_scope.dart';
import 'package:luma/features/plugins/installed/school/data/school_database.dart';
import 'package:luma/features/plugins/installed/command_dashboard/command_dashboard_page.dart';
import 'package:luma/features/plugins/installed/command_dashboard/command_dashboard_repository.dart';
import 'package:luma/features/plugins/installed/command_dashboard/command_dashboard_scope.dart';
import 'package:luma/features/plugins/installed/command_dashboard/command_models.dart';
import 'package:luma/features/plugins/installed/small_games/small_games_page.dart';
import 'package:luma/features/plugins/installed/machine_learning/machine_learning_page.dart';
import 'package:luma/features/plugins/installed/game_tools/game_tools_page.dart';
import 'package:luma/features/plugins/installed/map_maker/map_maker_page.dart';
import 'package:luma/features/plugins/installed/nfc_tag_editor/nfc_tag_editor_page.dart';
import 'package:luma/features/plugins/installed/media_downloader/media_downloader_page.dart';
import 'package:luma/features/plugins/installed/file_viewer/file_viewer_page.dart';
import 'package:luma/features/plugins/installed/smart_home/smart_home_page.dart';
import 'package:luma/features/plugins/installed/smart_home/smart_home_repository.dart';
import 'package:luma/features/plugins/installed/smart_home/smart_home_scope.dart';
import 'package:luma/features/plugins/installed/smart_home/smart_light.dart';
import 'package:luma/features/plugins/installed/smart_home/dirigera_api.dart';
import 'package:luma/features/plugins/installed/audio_tools/audio_tools_page.dart';
import 'package:luma/features/plugins/installed/audio_tools/audio_tools_repository.dart';
import 'package:luma/features/plugins/installed/audio_tools/audio_tools_scope.dart';
import 'package:luma/features/plugins/installed/audio_tools/audio_types.dart';
import 'package:luma/features/plugins/installed/auto_clicker/auto_clicker_page.dart';
import 'package:luma/features/plugins/installed/auto_clicker/auto_clicker_repository.dart';
import 'package:luma/features/plugins/installed/auto_clicker/auto_clicker_scope.dart';
import 'package:luma/features/plugins/installed/free_sketch/free_sketch_page.dart';
import 'package:luma/features/plugins/installed/free_sketch/free_sketch_repository.dart';
import 'package:luma/features/plugins/installed/free_sketch/free_sketch_scope.dart';
import 'package:luma/features/plugins/installed/free_sketch/model/brush.dart';
import 'package:luma/features/plugins/installed/free_sketch/ui/sketch_studio.dart';
import 'package:luma/features/plugins/installed/free_sketch/ui/sketch_canvas.dart';
import 'package:luma/features/plugins/installed/ai_detector/ai_detector_page.dart';
import 'package:luma/features/plugins/installed/recipe_book/recipe_book_controller.dart';
import 'package:luma/features/plugins/installed/recipe_book/recipe_book_page.dart';
import 'package:luma/features/plugins/installed/recipe_book/recipe_book_scope.dart';
import 'package:luma/features/plugins/installed/recipe_book/recipe_models.dart';
import 'package:luma/features/plugins/installed/recipe_book/data/recipe_book_database.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_page.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_repository.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_scope.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/data/minecraft_launcher_database.dart';
import 'package:luma/features/plugins/installed/sftp/sftp_page.dart';
import 'package:luma/features/plugins/installed/account_overview/account_overview_shell.dart';
import 'package:luma/features/plugins/installed/account_overview/account_overview_repository.dart';
import 'package:luma/features/plugins/installed/account_overview/account_overview_scope.dart';
import 'package:luma/features/plugins/installed/account_overview/mc_content_repository.dart';
import 'package:luma/features/plugins/installed/account_overview/mc_content_scope.dart';
import 'package:luma/features/plugins/installed/account_overview/youtube_repository.dart';
import 'package:luma/features/plugins/installed/account_overview/youtube_scope.dart';
import 'package:luma/features/plugins/installed/account_overview/spotify_repository.dart';
import 'package:luma/features/plugins/installed/account_overview/spotify_scope.dart';
import 'package:luma/features/plugins/installed/file_tree/file_tree_page.dart';
// ignore: implementation_imports
import 'package:file_picker/src/platform/file_picker_platform_interface.dart';
import 'package:luma/features/plugins/installed/device_health/device_health_page.dart';
import 'package:luma/features/plugins/installed/device_health/device_health_repository.dart';
import 'package:luma/features/plugins/installed/device_health/device_health_scope.dart';
import 'package:luma/features/plugins/installed/device_health/device_health_models.dart';
import 'package:luma/features/plugins/installed/device_health/services/system_stats_service.dart';
import 'package:luma/features/plugins/installed/device_health/services/battery_report_service.dart';
import 'package:luma/family/family_repository.dart';
import 'package:luma/family/family_scope.dart';
import 'package:luma/settings/settings_controller.dart';
import 'package:luma/settings/settings_scope.dart';
import 'package:luma/sync/sync_scope.dart';
import 'package:luma/sync/sync_service.dart';

import 'harness.dart';

typedef ShotBuilder = Future<Widget> Function(WidgetTester tester);
typedef ShotStep = Future<void> Function(WidgetTester tester);

class Shot {
  const Shot(
    this.pluginId,
    this.name,
    this.build, {
    this.after,
    this.size = const Size(1280, 800),
    this.wait = const Duration(milliseconds: 1200),
  });

  final String pluginId;
  final String name;
  final ShotBuilder build;
  final ShotStep? after;
  final Size size;
  final Duration wait;
}

Future<void> tapText(WidgetTester t, String text, {int index = 0}) async {
  await t.tap(find.text(text).at(index), warnIfMissed: false);
  await t.pump(const Duration(milliseconds: 400));
}

Future<void> tapIcon(WidgetTester t, IconData icon, {int index = 0}) async {
  await t.tap(find.byIcon(icon).at(index), warnIfMissed: false);
  await t.pump(const Duration(milliseconds: 400));
}

Future<void> enter(WidgetTester t, Finder field, String text) async {
  await t.enterText(field, text);
  await t.pump(const Duration(milliseconds: 200));
}

Future<void> io([int ms = 300]) =>
    Future<void>.delayed(Duration(milliseconds: ms));

final _day = DateTime.now();
DateTime _d(int offset) => DateTime(_day.year, _day.month, _day.day + offset);

// ---------------------------------------------------------------------------

Future<Widget> _calculator(WidgetTester t, {bool basic = false}) async {
  final store = CalculatorStore.instance;
  await io();
  for (final f in List.of(store.functions)) {
    store.removeFunction(f.id);
  }
  if (!basic) {
    store.addFunction('3*sin(30*x)', 0xFFB69CF5);
    store.addFunction('x^2/4-2', 0xFF5EEAD4);
    store.addFunction('x^3/40-x', 0xFFF59E9C);
  }
  return const CalculatorPage();
}

Future<Widget> _worth(WidgetTester t) async {
  final store = WorthCounterStore.instance;
  await io();
  for (final p in List.of(store.products)) {
    await store.delete(p.id);
  }
  await store.add(name: 'Oat flat white', price: 3.80, color: 0xFFB69CF5, count: 14);
  await store.add(name: 'Lunch out', price: 11.50, color: 0xFF5EEAD4, count: 6);
  await store.add(name: 'Train ticket', price: 7.20, color: 0xFFF5C26B, count: 9);
  await store.add(name: 'Energy drink', price: 2.10, color: 0xFFF59E9C, count: 11);
  await store.add(name: 'Cinema', price: 13.00, color: 0xFF7DD3FC, count: 2);
  return const WorthCounterPage();
}

Future<Widget> _qr(WidgetTester t) async {
  final repo = QrCodeRepository(QrCodeDatabase(NativeDatabase.memory()));
  for (final url in [
    'https://wifi.home/guest',
    'https://github.com/luma-app',
    'https://maps.example/route/office',
    'https://luma-app.cc',
  ]) {
    await repo.add(url);
  }
  return QrCodeScope(repository: repo, child: const QrCodeGeneratorPage());
}

Future<Widget> _cards(WidgetTester t) async {
  final repo = CardWalletRepository(
    CardWalletDatabase(NativeDatabase.memory()),
  );
  final cards = [
    ('Fresh Market Rewards', '8712345678906', CardFormat.ean13, 0xFF2E7D5B, 'Groceries'),
    ('City Library', 'LIB-0042-7781', CardFormat.code128, 0xFF3B5BA9, 'Membership'),
    ('Gym Pass', 'GYM:44817:PLUS', CardFormat.qr, 0xFFB4462E, 'Sport'),
    ('Bookshop Stamp Card', '5901234123457', CardFormat.ean13, 0xFF7A4BC2, 'Shopping'),
    ('Coffee Club', 'CC-99812', CardFormat.code128, 0xFF6B4A2E, 'Food & drink'),
    ('Cinema Unlimited', 'CINE-UNL-2207', CardFormat.qr, 0xFF1E1E2A, 'Leisure'),
  ];
  for (final c in cards) {
    await repo.add(name: c.$1, code: c.$2, format: c.$3, color: c.$4, category: c.$5);
  }
  return CardWalletScope(repository: repo, child: const CardWalletPage());
}

Future<Widget> _errands(WidgetTester t) async {
  final repo = ErrandsRepository(ErrandsDatabase(NativeDatabase.memory()));
  await repo.addCategory(name: 'Home', color: 0xFFB69CF5);
  await repo.addCategory(name: 'Car', color: 0xFF5EEAD4);
  await repo.addCategory(name: 'Health', color: 0xFFF59E9C);
  final cats = await repo.watchCategories().first;
  int cat(String n) => cats.firstWhere((c) => c.name == n).id;
  final errands = [
    ('Water the plants', RepeatUnit.days, 3, -1, 'Home'),
    ('Change bed sheets', RepeatUnit.weeks, 2, 0, 'Home'),
    ('Replace water filter', RepeatUnit.months, 2, 4, 'Home'),
    ('Check tyre pressure', RepeatUnit.months, 1, 2, 'Car'),
    ('Car service', RepeatUnit.months, 12, 38, 'Car'),
    ('Dentist check-up', RepeatUnit.months, 6, 21, 'Health'),
    ('Refill vitamins', RepeatUnit.months, 1, 6, 'Health'),
    ('Clean the oven', RepeatUnit.months, 3, -3, 'Home'),
  ];
  for (final e in errands) {
    await repo.addErrand(
      name: e.$1,
      repeatUnit: e.$2,
      repeatEvery: e.$3,
      firstDue: _d(e.$4),
      categoryId: cat(e.$5),
    );
  }
  return ErrandsScope(repository: repo, child: const ErrandsPage());
}

Future<Widget> _board(WidgetTester t) async {
  final repo = BulletinBoardRepository(
    BulletinBoardDatabase(NativeDatabase.memory()),
  );
  await repo.add(
    type: 'note',
    title: 'Weekend trip',
    content: 'Book the cabin by Thursday.\nPack the hiking boots and the camera.\nAsk Sam about the car.',
    posX: 80,
    posY: 70,
    width: 300,
    height: 220,
    color: 0xFFF1ECFB,
    pinned: true,
  );
  await repo.add(
    type: 'checklist',
    title: 'Groceries',
    content: jsonEncode([
      {'text': 'Oat milk', 'done': true},
      {'text': 'Basil + tomatoes', 'done': true},
      {'text': 'Sourdough', 'done': false},
      {'text': 'Coffee beans', 'done': false},
    ]),
    posX: 430,
    posY: 60,
    width: 300,
    height: 260,
    color: 0xFFE3F6EF,
  );
  await repo.add(
    type: 'idea',
    content: 'Turn the spare room into a little studio',
    posX: 790,
    posY: 90,
    width: 260,
    height: 130,
    color: 0xFFFFF3D6,
  );
  await repo.add(
    type: 'note',
    title: 'Birthday ideas',
    content: 'Pottery class voucher\nThat vinyl from the market\nDinner at the Greek place',
    posX: 160,
    posY: 360,
    width: 300,
    height: 210,
    color: 0xFFFDE7E7,
  );
  await repo.add(
    type: 'checklist',
    title: 'This week',
    content: jsonEncode([
      {'text': 'Renew passport', 'done': false},
      {'text': 'Return library books', 'done': true},
      {'text': 'Call the plumber', 'done': false},
    ]),
    posX: 540,
    posY: 380,
    width: 300,
    height: 220,
    color: 0xFFE6EEFC,
  );
  await repo.add(
    type: 'idea',
    content: 'Learn to bake croissants',
    posX: 900,
    posY: 300,
    width: 250,
    height: 120,
    color: 0xFFF1ECFB,
  );
  return BulletinBoardScope(repository: repo, child: const BulletinBoardPage());
}

Future<Widget> _prices(WidgetTester t) async {
  final repo = PriceTrackerRepository();
  await io();
  final items = [
    ('Noise-cancelling headphones', 'https://shop.example/headphones', [349.0, 339.0, 329.0, 329.0, 299.0, 279.0, 289.0, 269.0]),
    ('Espresso machine', 'https://shop.example/espresso', [499.0, 499.0, 479.0, 459.0, 469.0, 449.0]),
    ('Mechanical keyboard', 'https://shop.example/keyboard', [129.0, 119.0, 124.0, 109.0, 99.0]),
    ('Running shoes', 'https://shop.example/shoes', [159.0, 149.0, 139.0, 145.0, 119.0, 109.0]),
  ];
  for (final i in items) {
    final item = await repo.add(name: i.$1, url: i.$2);
    for (final p in i.$3) {
      await repo.addSnapshot(item.id, p);
    }
  }
  return PriceTrackerScope(repository: repo, child: const PriceTrackerPage());
}


// ---------------------------------------------------------------------------
//  Shared scopes most pages read (settings, signed-out sync, family).

Future<Widget> base(Widget child) async {
  final settings = await SettingsController.load();
  settings.setAdminPlan('nova');
  final sync = SyncService(collections: const []);
  return SettingsScope(
    controller: settings,
    child: SyncScope(
      service: sync,
      child: FamilyScope(repository: FamilyRepository(sync), child: child),
    ),
  );
}

Future<Widget> _calendar(WidgetTester t) async {
  final repo = CalendarRepository(CalendarDatabase(NativeDatabase.memory()));
  final first = DateTime(_day.year, _day.month, 1);
  DateTime at(int day, int h, [int m = 0]) =>
      DateTime(first.year, first.month, day, h, m);
  final events = [
    ('Team stand-up', 3, 9, 1, 0xFF7C5AD9),
    ('Dentist', 5, 14, 1, 0xFFE05D5D),
    ('Climbing with Sam', 7, 18, 2, 0xFF2BAE8E),
    ('Quarterly review', 11, 10, 2, 0xFFE0A030),
    ('Mum\'s birthday', 14, 12, 4, 0xFFE05DA8),
    ('Design workshop', 16, 13, 3, 0xFF4F7BE0),
    ('Flight to Lisbon', 19, 7, 3, 0xFF2BAE8E),
    ('Lisbon trip', 20, 10, 6, 0xFF2BAE8E),
    ('Book club', 23, 19, 2, 0xFF7C5AD9),
    ('Car service', 25, 8, 1, 0xFFE0A030),
    ('Concert', 27, 20, 3, 0xFFE05DA8),
    ('Sprint planning', 17, 9, 1, 0xFF4F7BE0),
    ('Yoga', 10, 7, 1, 0xFF2BAE8E),
    ('Yoga', 24, 7, 1, 0xFF2BAE8E),
  ];
  for (final e in events) {
    await repo.add(
      title: e.$1,
      start: at(e.$2, e.$3),
      end: at(e.$2, e.$3 + e.$4),
      color: e.$5,
    );
  }
  await repo.add(
    title: 'Gym',
    start: at(2, 18),
    end: at(2, 19),
    color: 0xFFE05D5D,
    recurrence: Recurrence.weekly,
  );
  return base(CalendarScope(repository: repo, child: const CalendarPage()));
}

Future<Widget> _mood(WidgetTester t) async {
  final repo = MoodJournalRepository(
    MoodJournalDatabase(NativeDatabase.memory()),
  );
  final notes = [
    'Long walk by the river, felt great.',
    'Busy day, but got the big task done.',
    'Slept badly. Coffee helped.',
    'Dinner with friends!',
    'Rainy and slow. Read a lot.',
    'Finished the puzzle we started last month.',
  ];
  const pattern = [4, 5, 3, 4, 2, 4, 5, 5, 3, 4, 4, 2, 3, 5, 4, 4, 3, 5, 4, 1, 3, 4, 5, 4, 3, 4, 5];
  for (var i = 0; i < pattern.length; i++) {
    final date = _d(-i);
    await repo.save(
      date: '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
      mood: pattern[i],
      note: i < notes.length ? notes[i] : null,
      tags: [if (i % 3 == 0) 'sport', if (i % 4 == 1) 'work', if (i % 5 == 2) 'friends'],
    );
  }
  return MoodJournalScope(repository: repo, child: const MoodJournalPage());
}

Future<Widget> _speed(WidgetTester t) async {
  final repo = WifiSpeedTestRepository();
  await io();
  await repo.clearHistory();
  const runs = [
    (412.0, 38.0, 9), (388.0, 36.5, 11), (455.0, 41.2, 8), (301.0, 33.0, 14),
    (472.0, 40.8, 7), (436.0, 39.1, 9), (498.0, 42.7, 6), (467.0, 41.0, 8),
  ];
  for (var i = 0; i < runs.length; i++) {
    final r = runs[i];
    await repo.add(
      SpeedTestResult(
        id: 'demo$i',
        testedAt: DateTime.now().subtract(Duration(hours: (runs.length - i) * 19)),
        downloadMbps: r.$1,
        uploadMbps: r.$2,
        latencyMs: r.$3,
        networkKind: 'wifi',
        networkName: 'Home 5G',
        networkGeneration: 'Wi-Fi 6',
      ),
    );
  }
  return WifiSpeedTestScope(repository: repo, child: const WifiSpeedTestPage());
}

Future<Widget> _datasets(WidgetTester t) async {
  final repo = DataManagementRepository(
    DataManagementDatabase(NativeDatabase.memory()),
  );
  final id = await repo.createDataset('Running log');
  await repo.updateColumns(id, const [
    DataColumnDef(name: 'Date', type: 'date'),
    DataColumnDef(name: 'Route'),
    DataColumnDef(name: 'Km', type: 'number'),
    DataColumnDef(name: 'Min', type: 'number'),
    DataColumnDef(name: 'HR', type: 'number'),
  ]);
  await repo.updateTags(id, const [
    DataTagDef(name: 'Long run', colorValue: 0xFF7C5AD9),
    DataTagDef(name: 'Intervals', colorValue: 0xFFE05D5D),
    DataTagDef(name: 'Easy', colorValue: 0xFF2BAE8E),
  ]);
  const routes = ['Park loop', 'River path', 'Track', 'Hill circuit', 'Canal'];
  for (var i = 0; i < 14; i++) {
    final date = _d(-40 + i * 3);
    final km = [5.2, 8.4, 6.0, 12.5, 5.0, 7.3, 10.1, 6.4, 15.2, 5.5, 8.8, 6.1, 18.0, 7.0][i];
    await repo.addRow(id, {
      '0': '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
      '1': routes[i % routes.length],
      '2': '$km',
      '3': '${(km * (5.1 + (i % 3) * 0.3)).round()}',
      '4': '${142 + (i * 7) % 20}',
    }, tags: [km >= 12 ? 'Long run' : (i % 3 == 2 ? 'Intervals' : 'Easy')]);
  }
  await repo.createDataset('Plant watering');
  await repo.createDataset('Book list');
  return DataManagementScope(repository: repo, child: const DataManagementPage());
}

Future<Widget> _usage(WidgetTester t) async {
  final repo = UsageRepository(UsageDatabase(NativeDatabase.memory()));
  final support = await getApplicationSupportDirectory();
  File('${support.path}/luma_usage_settings.json')
      .writeAsStringSync(jsonEncode({'paused': true, 'intervalSeconds': 5}));
  await repo.init();
  final apps = [
    ('Visual Studio Code', 'Code.exe', 140),
    ('Firefox', 'firefox.exe', 95),
    ('luma', 'luma.exe', 60),
    ('Spotify', 'Spotify.exe', 45),
    ('Discord', 'Discord.exe', 38),
    ('Figma', 'Figma.exe', 30),
    ('Windows Terminal', 'WindowsTerminal.exe', 22),
  ];
  final data = <Map<String, Object?>>[];
  for (var day = 0; day < 7; day++) {
    var cursor = DateTime(_day.year, _day.month, _day.day - day, 9);
    for (var a = 0; a < apps.length; a++) {
      final minutes = (apps[a].$3 * (0.6 + ((day * 7 + a * 3) % 9) / 10)).round();
      final end = cursor.add(Duration(minutes: minutes));
      data.add({
        'appName': apps[a].$1,
        'processName': apps[a].$2,
        'startedAt': cursor.toUtc().millisecondsSinceEpoch,
        'endedAt': end.toUtc().millisecondsSinceEpoch,
        'durationSeconds': minutes * 60,
      });
      cursor = end.add(const Duration(minutes: 5));
    }
  }
  await repo.importData(data);
  return UsageScope(repository: repo, child: const UsagePage());
}

Future<Widget> _mindMap(WidgetTester t) async {
  final repo = MindMapRepository(MindMapDatabase(NativeDatabase.memory()));
  final mapId = await repo.createMap('Launch plan');
  final root = (await repo.nodes(mapId)).single.id;
  final tree = {
    'Product': ['Beta feedback', 'Pricing page', 'Onboarding flow'],
    'Marketing': ['Launch video', 'Blog post', 'Newsletter'],
    'Engineering': ['Load testing', 'Crash reporting', 'Release build'],
    'Support': ['FAQ', 'Help desk rota'],
  };
  for (final branch in tree.entries) {
    final id = await repo.addChild(mapId: mapId, parentId: root, label: branch.key);
    for (final leaf in branch.value) {
      await repo.addChild(mapId: mapId, parentId: id, label: leaf);
    }
  }
  await repo.createMap('Thesis outline');
  await repo.createMap('Garden ideas');
  return base(MindMapScope(repository: repo, child: const MindMapPage()));
}

Future<Widget> _whiteboard(WidgetTester t) async {
  final repo = WhiteboardRepository(WhiteboardDatabase(NativeDatabase.memory()));
  final id = await repo.createBoard('Sprint retro');
  WhiteboardElement note(double x, double y, String text, int color) =>
      WhiteboardElement(
        kind: WhiteboardKind.note,
        points: [Offset(x, y)],
        size: const Size(200, 130),
        color: color,
        text: text,
      );
  List<Offset> wave(double x, double y, double w) => [
    for (var i = 0; i <= 40; i++)
      Offset(x + w * i / 40, y + 14 * math.sin(i / 3)),
  ];
  // The board opens centred on its middle, so the retro sits there.
  await repo.addElements(id, [for (final e in <WhiteboardElement>[
    WhiteboardElement(kind: WhiteboardKind.text, points: const [Offset(80, 50)], size: const Size(400, 34), color: 0xFF1F1B2E, text: 'Sprint 14 retro'),
    WhiteboardElement(kind: WhiteboardKind.rect, points: const [Offset(60, 120), Offset(380, 560)], color: 0xFF2BAE8E, strokeWidth: 3),
    WhiteboardElement(kind: WhiteboardKind.rect, points: const [Offset(420, 120), Offset(740, 560)], color: 0xFFE05D5D, strokeWidth: 3),
    WhiteboardElement(kind: WhiteboardKind.rect, points: const [Offset(780, 120), Offset(1100, 560)], color: 0xFF7C5AD9, strokeWidth: 3),
    WhiteboardElement(kind: WhiteboardKind.text, points: const [Offset(80, 135)], size: const Size(260, 24), color: 0xFF2BAE8E, text: 'Went well'),
    WhiteboardElement(kind: WhiteboardKind.text, points: const [Offset(440, 135)], size: const Size(260, 24), color: 0xFFE05D5D, text: 'To improve'),
    WhiteboardElement(kind: WhiteboardKind.text, points: const [Offset(800, 135)], size: const Size(260, 24), color: 0xFF7C5AD9, text: 'Actions'),
    note(110, 190, 'Shipped the new onboarding on time', 0xFFFFF3B0),
    note(130, 360, 'Pairing sessions helped a lot', 0xFFC8F0DD),
    note(470, 190, 'Too many meetings on Tuesday', 0xFFFFD6D6),
    note(490, 360, 'Flaky CI tests', 0xFFFFF3B0),
    note(830, 190, 'Fix the flaky tests first', 0xFFDCD3FA),
    note(850, 360, 'No-meeting mornings', 0xFFC8F0DD),
    WhiteboardElement(kind: WhiteboardKind.arrow, points: const [Offset(690, 430), Offset(840, 260)], color: 0xFF1F1B2E, strokeWidth: 3),
    WhiteboardElement(kind: WhiteboardKind.pen, points: wave(120, 600, 260), color: 0xFF7C5AD9, strokeWidth: 4),
    WhiteboardElement(kind: WhiteboardKind.ellipse, points: const [Offset(820, 580), Offset(1060, 680)], color: 0xFFE0A030, strokeWidth: 3),
    WhiteboardElement(kind: WhiteboardKind.text, points: const [Offset(860, 615)], size: const Size(200, 22), color: 0xFFE0A030, text: 'Demo on Friday!'),
  ]) e.translated(const Offset(1420, 1035))]);
  await repo.createBoard('Wireframes');
  await repo.createBoard('Trip planning');
  return WhiteboardScope(repository: repo, child: const WhiteboardPage());
}

Future<Widget> _groceries(WidgetTester t) async {
  final repo = GroceriesRepository(GroceriesDatabase(NativeDatabase.memory()));
  const ah = RemoteMarket(id: 1, slug: 'ah', name: 'Albert Heijn');
  const jumbo = RemoteMarket(id: 2, slug: 'jumbo', name: 'Jumbo');
  const lidl = RemoteMarket(id: 3, slug: 'lidl', name: 'Lidl');
  RemoteProduct p(String id, String name, String brand, String cat, RemoteMarket m, double price, String qty, {double? old}) =>
      RemoteProduct(
        id: id,
        name: name,
        brand: brand,
        category: cat,
        imageUrl: null,
        market: m,
        price: price,
        oldPrice: old,
        isDiscounted: old != null,
        quantity: qty,
        discountPercentage: old == null ? null : ((1 - price / old) * 100).roundToDouble(),
        discountText: old == null ? null : '2nd half price',
      );
  final list = await repo.createList('Weekly shop');
  final items = [
    p('1', 'Semi-skimmed milk', 'Campina', 'Dairy', ah, 1.29, '1 l'),
    p('2', 'Free-range eggs', 'Rondeel', 'Dairy', ah, 3.49, '10 pcs'),
    p('3', 'Sourdough bread', 'Bakery', 'Bread', jumbo, 2.79, '800 g'),
    p('4', 'Bananas', 'Chiquita', 'Fruit', lidl, 1.19, '1 kg'),
    p('5', 'Cherry tomatoes', 'Lidl', 'Vegetables', lidl, 1.49, '250 g', old: 1.99),
    p('6', 'Spaghetti', 'De Cecco', 'Pasta', jumbo, 1.89, '500 g'),
    p('7', 'Greek yoghurt', 'Fage', 'Dairy', ah, 2.99, '500 g', old: 3.79),
    p('8', 'Coffee beans', 'Lavazza', 'Coffee', jumbo, 9.99, '1 kg'),
  ];
  for (var i = 0; i < items.length; i++) {
    await repo.addProduct(list, items[i], quantity: i % 3 == 0 ? 2 : 1);
  }
  await repo.createList('BBQ Saturday');
  await repo.createList('Office snacks');
  return base(
    GroceriesScope(
      repository: repo,
      child: GroceriesApiScope(api: GroceriesApi(), child: const GroceriesPage()),
    ),
  );
}

Future<Widget> _serverTycoon(WidgetTester t) async {
  final repo = ServerTycoonRepository();
  await io();
  repo.pause();
  repo.state.money = 250000;
  repo.addRouter();
  for (var i = 0; i < 2; i++) {
    repo.addRig();
  }
  for (var i = 0; i < 2; i++) {
    repo.addRig(server: true);
  }
  const services = ['STATIC_WEBSITE', 'CDN_HOSTING', 'CI_CD_RUNNER', 'STATIC_WEBSITE', 'AI_INFERENCE'];
  final rigs = repo.state.rigs.keys.toList();
  for (var i = 0; i < rigs.length; i++) {
    repo.installService(rigs[i], services[i % services.length], 4);
    repo.installService(rigs[i], 'STATIC_WEBSITE', 2);
  }
  for (var i = 0; i < 12; i++) {
    repo.processDay();
  }
  repo.clearDayReport();
  for (final id in repo.pendingAchievementUnlocks) {
    repo.clearAchievementUnlock(id);
  }
  repo.pause();
  return ServerTycoonScope(repository: repo, child: const ServerTycoonPage());
}

Future<Widget> _school(WidgetTester t) async {
  final repo = SchoolRepository(SchoolDatabase(NativeDatabase.memory()));
  final subjects = <String, int>{};
  for (final s in [
    ('Mathematics', 0xFF7C5AD9),
    ('Biology', 0xFF2BAE8E),
    ('History', 0xFFE0A030),
    ('English', 0xFF4F7BE0),
    ('Physics', 0xFFE05D5D),
    ('Art', 0xFFE05DA8),
  ]) {
    subjects[s.$1] = await repo.createSubject(s.$1, color: s.$2);
  }
  final slots = [
    (1, 'Mathematics', 510, 560, 'B1.12'), (1, 'English', 570, 620, 'A0.04'), (1, 'Biology', 640, 690, 'Lab 2'),
    (2, 'Physics', 510, 560, 'Lab 1'), (2, 'History', 570, 620, 'C2.01'), (2, 'Art', 700, 790, 'Studio'),
    (3, 'Mathematics', 510, 560, 'B1.12'), (3, 'Biology', 570, 620, 'Lab 2'), (3, 'English', 640, 690, 'A0.04'),
    (4, 'History', 510, 560, 'C2.01'), (4, 'Physics', 570, 620, 'Lab 1'), (4, 'Mathematics', 700, 750, 'B1.12'),
    (5, 'English', 510, 560, 'A0.04'), (5, 'Art', 570, 660, 'Studio'), (5, 'Biology', 700, 750, 'Lab 2'),
  ];
  for (final s in slots) {
    await repo.createTimetableEntry(
      subjectId: subjects[s.$2]!,
      dayOfWeek: s.$1,
      startMinutes: s.$3,
      endMinutes: s.$4,
      location: s.$5,
    );
  }
  final work = [
    ('Mathematics', 'Exercise set 4.3', 1, 2),
    ('Biology', 'Cell structure report', 3, 3),
    ('History', 'Essay: the industrial revolution', 6, 2),
    ('English', 'Read chapters 5-7', 2, 1),
    ('Physics', 'Lab write-up: pendulums', 4, 2),
  ];
  for (final w in work) {
    await repo.createAssignment(
      subjectId: subjects[w.$1],
      title: w.$2,
      dueDate: _d(w.$3),
      priority: w.$4,
    );
  }
  final deck = await repo.createDeck('Biology terms', subjectId: subjects['Biology']);
  for (final c in [
    ('Mitochondria', 'Powerhouse of the cell'),
    ('Osmosis', 'Diffusion of water across a membrane'),
    ('Ribosome', 'Builds proteins'),
  ]) {
    await repo.createCard(deck, c.$1, c.$2);
  }
  return base(SchoolScope(repository: repo, child: const SchoolPage()));
}

Future<Widget> _dashboard(WidgetTester t) async {
  final repo = CommandDashboardRepository();
  await repo.load();
  final commands = [
    DashCommand(id: 'a', name: 'Start dev server', kind: CommandKind.shell, command: 'npm run dev', keepsRunning: true, port: 5173, icon: 'rocket_launch'),
    DashCommand(id: 'b', name: 'Run tests', kind: CommandKind.shell, command: 'flutter test', icon: 'science'),
    DashCommand(id: 'c', name: 'Backup photos', kind: CommandKind.script, command: 'robocopy D:\\Photos E:\\Backup /MIR', icon: 'backup'),
    DashCommand(id: 'd', name: 'Docker up', kind: CommandKind.shell, command: 'docker compose up -d', icon: 'dns'),
    DashCommand(id: 'e', name: 'Flush DNS', kind: CommandKind.shell, command: 'ipconfig /flushdns', runAsAdmin: true, icon: 'wifi'),
    DashCommand(id: 'f', name: 'Open notes', kind: CommandKind.shell, command: 'code C:\\notes', icon: 'edit_note'),
  ];
  for (final c in commands) {
    await repo.upsert(c);
  }
  return CommandDashboardScope(repository: repo, child: const CommandDashboardPage());
}

class _DemoHub implements DirigeraApi {
  final lights = <SmartLight>[
    const SmartLight(id: '1', name: 'Ceiling', room: 'Living room', isOn: true, isReachable: true, canReceive: {'isOn', 'lightLevel', 'colorTemperature'}, lightLevel: 80, colorTemperature: 2700, colorTemperatureMin: 4000, colorTemperatureMax: 2200),
    const SmartLight(id: '2', name: 'Floor lamp', room: 'Living room', isOn: true, isReachable: true, canReceive: {'isOn', 'lightLevel', 'colorHue', 'colorSaturation'}, lightLevel: 55, colorHue: 28, colorSaturation: 0.8),
    const SmartLight(id: '3', name: 'TV strip', room: 'Living room', isOn: true, isReachable: true, canReceive: {'isOn', 'lightLevel', 'colorHue', 'colorSaturation'}, lightLevel: 40, colorHue: 265, colorSaturation: 0.9),
    const SmartLight(id: '4', name: 'Pendant', room: 'Kitchen', isOn: true, isReachable: true, canReceive: {'isOn', 'lightLevel'}, lightLevel: 100),
    const SmartLight(id: '5', name: 'Counter spots', room: 'Kitchen', isOn: false, isReachable: true, canReceive: {'isOn', 'lightLevel'}, lightLevel: 70),
    const SmartLight(id: '6', name: 'Bedside', room: 'Bedroom', isOn: false, isReachable: true, canReceive: {'isOn', 'lightLevel', 'colorTemperature'}, lightLevel: 30, colorTemperature: 2400, colorTemperatureMin: 4000, colorTemperatureMax: 2200),
    const SmartLight(id: '7', name: 'Desk lamp', room: 'Office', isOn: true, isReachable: true, canReceive: {'isOn', 'lightLevel', 'colorTemperature'}, lightLevel: 90, colorTemperature: 3800, colorTemperatureMin: 4000, colorTemperatureMax: 2200),
    const SmartLight(id: '8', name: 'Balcony', room: 'Outside', isOn: false, isReachable: false, canReceive: {'isOn'}),
  ];

  @override
  Future<HubPairingChallenge> beginPairing(String host) => throw UnimplementedError();
  @override
  Future<HubConnection> completePairing(HubPairingChallenge challenge) => throw UnimplementedError();
  @override
  Future<List<SmartLight>> listLights(HubConnection connection) async => lights;
  @override
  Future<void> setAttributes(HubConnection connection, String lightId, Map<String, Object> attributes) async {}
}

class _DemoCredentials implements SmartHomeCredentialStore {
  @override
  Future<String?> read() async => jsonEncode(
    const HubConnection('192.168.1.40', 'demo', 'demo').toJson(),
  );
  @override
  Future<void> write(String value) async {}
  @override
  Future<void> delete() async {}
}

Future<Widget> _smartHome(WidgetTester t) async {
  final repo = SmartHomeRepository(api: _DemoHub(), credentials: _DemoCredentials());
  await io(500);
  await repo.refresh();
  return SmartHomeScope(repository: repo, child: const SmartHomePage());
}

Future<Widget> _audio(WidgetTester t) async {
  final repo = AudioToolsRepository(
    // ignore: invalid_use_of_visible_for_testing_member
    devices: const AudioDevices(
      inputs: [
        AudioDevice(id: 'mic', name: 'Microphone (USB Headset)'),
        AudioDevice(id: 'cable-out', name: 'CABLE Output (VB-Audio Virtual Cable)'),
      ],
      outputs: [
        AudioDevice(id: 'spk', name: 'Speakers (Realtek(R) Audio)'),
        AudioDevice(id: 'cable-in', name: 'CABLE Input (VB-Audio Virtual Cable)'),
      ],
      defaultInputId: 'mic',
      defaultOutputId: 'spk',
    ),
  );
  return AudioToolsScope(repository: repo, child: const AudioToolsPage());
}

Future<Widget> _clicker(WidgetTester t) async {
  final repo = AutoClickerRepository();
  await repo.init();
  return AutoClickerScope(repository: repo, child: const AutoClickerPage());
}

Future<Widget> _sketch(WidgetTester t) async {
  final dir = await Directory.systemTemp.createTemp('luma_shot_sketch');
  final repo = FreeSketchRepository(root: () async => dir);
  return FreeSketchScope(repository: repo, child: const FreeSketchPage());
}

Future<void> _drawSketch(WidgetTester t) async {
  await settle(t, 600);
  await tapText(t, 'New artwork');
  await settle(t);
  await t.enterText(find.widgetWithText(TextField, 'Title'), 'Harbour at dusk');
  await tapText(t, 'Create');
  await settle(t, 1500);
  final controller = t.widget<SketchStudio>(find.byType(SketchStudio)).controller;
  final canvas = t.getRect(find.byType(SketchCanvas));
  Future<void> stroke(Color color, double size, List<Offset> pts) async {
    controller.setColor(color);
    controller.setBrushParam(BrushParam.size, size);
    final g = await t.startGesture(canvas.topLeft + pts.first);
    for (final p in pts.skip(1)) {
      await g.moveTo(canvas.topLeft + p);
      await t.pump(const Duration(milliseconds: 8));
    }
    await g.up();
    await t.pump();
  }
  final w = canvas.width, h = canvas.height;
  List<Offset> band(double y, double amp, double phase) => [
    for (var i = 0; i <= 30; i++)
      Offset(w * 0.05 + w * 0.9 * i / 30, y + amp * math.sin(i / 4 + phase)),
  ];
  const sky = [Color(0xFF2B2D6E), Color(0xFF5B3F8F), Color(0xFFB0558E), Color(0xFFEE8A6A), Color(0xFFF7C27A)];
  for (var i = 0; i < sky.length; i++) {
    for (var k = 0; k < 3; k++) {
      await stroke(sky[i], 60, band(h * (0.12 + i * 0.09) + k * 14, 6, k.toDouble()));
    }
  }
  await stroke(const Color(0xFFFFE3A3), 90, [
    for (var a = 0; a <= 24; a++)
      Offset(w * 0.62 + 30 * math.cos(a / 24 * 2 * math.pi), h * 0.56 + 30 * math.sin(a / 24 * 2 * math.pi)),
  ]);
  const sea = [Color(0xFF203A6B), Color(0xFF2B4F86), Color(0xFF1B2D55)];
  for (var i = 0; i < 9; i++) {
    await stroke(sea[i % 3], 40, band(h * 0.62 + i * 26, 5, i * 0.7));
  }
  await stroke(const Color(0xFF120F1F), 24, [
    for (var i = 0; i <= 12; i++) Offset(w * 0.15 + i * 18, h * 0.6 - (i < 6 ? i * 22 : (12 - i) * 22)),
  ]);
  await stroke(const Color(0xFF120F1F), 18, [for (var i = 0; i <= 10; i++) Offset(w * 0.2, h * 0.32 + i * 26)]);
}

Future<Widget> _recipes(WidgetTester t) async {
  final sync = SyncService(collections: const []);
  final controller = RecipeBookController(
    sync,
    RecipeBookDatabase(NativeDatabase.memory()),
  );
  await controller.init();
  final now = DateTime.now();
  RecipeIngredient ing(String n, String a, String u) =>
      RecipeIngredient(name: n, amount: a, unit: u);
  final recipes = [
    ('Creamy tomato pasta', 'Dinner', 4, 10, 20, [ing('Spaghetti', '400', 'g'), ing('Cherry tomatoes', '250', 'g'), ing('Cream', '200', 'ml'), ing('Garlic', '2', 'cloves')]),
    ('Overnight oats', 'Breakfast', 2, 5, 0, [ing('Rolled oats', '100', 'g'), ing('Milk', '250', 'ml'), ing('Berries', '1', 'cup')]),
    ('Thai green curry', 'Dinner', 4, 15, 25, [ing('Chicken thighs', '500', 'g'), ing('Green curry paste', '3', 'tbsp'), ing('Coconut milk', '400', 'ml')]),
    ('Banana bread', 'Baking', 8, 15, 55, [ing('Ripe bananas', '3', ''), ing('Flour', '250', 'g'), ing('Brown sugar', '120', 'g')]),
    ('Shakshuka', 'Brunch', 2, 10, 20, [ing('Eggs', '4', ''), ing('Chopped tomatoes', '400', 'g'), ing('Paprika', '1', 'tsp')]),
    ('Lemon herb salmon', 'Dinner', 2, 10, 15, [ing('Salmon fillets', '2', ''), ing('Lemon', '1', ''), ing('Dill', '1', 'bunch')]),
  ];
  for (var i = 0; i < recipes.length; i++) {
    final r = recipes[i];
    await controller.addLocalRecipe(
      LocalRecipe(
        id: 'demo$i',
        title: r.$1,
        category: r.$2,
        servings: r.$3,
        prepMinutes: r.$4,
        cookMinutes: r.$5,
        ingredients: r.$6,
        steps: const ['Prepare the ingredients.', 'Cook everything together.', 'Serve warm.'],
        isFavorite: i.isEven,
        createdAt: now,
        updatedAt: now,
      ),
    );
  }
  return base(RecipeBookScope(controller: controller, child: const RecipeBookPage()));
}

Future<Widget> _launcher(WidgetTester t) async {
  final repo = MinecraftLauncherRepository(
    MinecraftLauncherDatabase(NativeDatabase.memory()),
  );
  return base(MinecraftLauncherScope(repository: repo, child: const MinecraftLauncherPage()));
}

Future<Widget> _accounts(WidgetTester t) async {
  return AccountOverviewScope(
    repository: AccountOverviewRepository(),
    child: McContentScope(
      repository: McContentRepository(),
      child: YoutubeScope(
        repository: YoutubeRepository(),
        child: SpotifyScope(
          repository: SpotifyRepository(),
          child: const AccountOverviewPage(),
        ),
      ),
    ),
  );
}

class _DemoFolderPicker extends FilePickerPlatform {
  _DemoFolderPicker(this.path);
  final String path;

  @override
  Future<String?> getDirectoryPath({
    String? dialogTitle,
    bool lockParentWindow = false,
    String? initialDirectory,
  }) async => path;
}

Future<Widget> _fileTree(WidgetTester t) async {
  // A neutral path: the page prints it, and a temp folder would show the
  // account name of whoever renders the shots.
  final root = Directory('C:/Users/Public/luma-shot/Documents');
  if (root.existsSync()) root.deleteSync(recursive: true);
  addTearDown(() => root.parent.deleteSync(recursive: true));
  const mb = 1024 * 1024;
  final files = <String, int>{
    'Videos/Holiday 2026/beach.mp4': 38 * mb,
    'Videos/Holiday 2026/sunset.mp4': 22 * mb,
    'Videos/screen-recording.mp4': 14 * mb,
    'Photos/2026/IMG_0412.jpg': 6 * mb,
    'Photos/2026/IMG_0413.jpg': 5 * mb,
    'Photos/2025/IMG_9921.jpg': 7 * mb,
    'Photos/2025/panorama.jpg': 11 * mb,
    'Projects/website/node_modules/react/index.js': 9 * mb,
    'Projects/website/dist/bundle.js': 3 * mb,
    'Projects/game/assets/textures.pak': 16 * mb,
    'Projects/game/build/game.exe': 8 * mb,
    'Music/album/track01.flac': 9 * mb,
    'Music/album/track02.flac': 8 * mb,
    'Work/report.pdf': 2 * mb,
    'Work/budget.xlsx': mb,
    'Downloads/installer.msi': 12 * mb,
  };
  for (final e in files.entries) {
    final f = File('${root.path}/${e.key}')..createSync(recursive: true);
    final raf = f.openSync(mode: FileMode.write)..setPositionSync(e.value - 1);
    raf.writeByteSync(0);
    raf.closeSync();
  }
  FilePickerPlatform.instance = _DemoFolderPicker(root.path);
  return const FileTreePage();
}

class _DemoStats extends SystemStatsService {
  const _DemoStats();

  @override
  Future<AmbientSnapshot?> fetch() async {
    final now = DateTime.now();
    return AmbientSnapshot(
      usage: const SystemUsage(cpuPercent: 23, ramUsedGb: 11.4, ramTotalGb: 32),
      gpus: [
        GpuInfo(
          name: 'NVIDIA GeForce RTX 4070',
          driverVersion: '32.0.15.6614',
          driverDate: now.subtract(const Duration(days: 40)),
          vramBytes: 12 * 1024 * 1024 * 1024,
        ),
      ],
      battery: const BatteryInfo(present: true, chargePercent: 86, statusLabel: 'Charging'),
      defender: DefenderStatus(
        antivirusEnabled: true,
        realTimeProtectionEnabled: true,
        signatureLastUpdated: now.subtract(const Duration(hours: 5)),
        lastQuickScan: now.subtract(const Duration(days: 1)),
        lastFullScan: now.subtract(const Duration(days: 12)),
      ),
    );
  }
}

class _DemoBattery extends BatteryReportService {
  const _DemoBattery();

  @override
  Future<BatteryWear?> fetchWear() async => const BatteryWear(
    present: true,
    designCapacity: 72000,
    fullChargeCapacity: 65100,
  );
}

Future<Widget> _deviceHealth(WidgetTester t) async {
  final repo = DeviceHealthRepository(
    statsService: const _DemoStats(),
    batteryReportService: const _DemoBattery(),
  );
  return DeviceHealthScope(repository: repo, child: const DeviceHealthPage());
}

// ---------------------------------------------------------------------------

final kShots = <Shot>[
  Shot('calculator', 'graph', _calculator, after: (t) async {
    await tapText(t, 'Advanced');
  }),
  Shot('calculator', 'keypad', (t) => _calculator(t, basic: true), after: (t) async {
    for (final k in ['1', '2', '8', '×', '3', '+', '4', '7']) {
      await tapText(t, k);
    }
  }),
  Shot('worth-counter', 'counter', _worth),
  Shot('qr-code-generator', 'generator', _qr),
  Shot('card-wallet', 'wallet', _cards),
  Shot('errand-manager', 'errands', _errands),
  Shot('bulletin-board', 'board', _board),
  Shot('price-tracker', 'tracker', _prices),
  Shot('calendar', 'month', _calendar),
  Shot('mood-journal', 'journal', _mood),
  Shot('wifi-speed-test', 'history', _speed),
  Shot('data-management', 'table', _datasets, size: const Size(1440, 900), after: (t) async {
    await tapText(t, 'Running log');
  }),
  Shot('data-management', 'chart', _datasets, size: const Size(1440, 900), after: (t) async {
    await tapText(t, 'Running log');
    await settle(t);
    await tapText(t, 'Charts');
  }),
  Shot('usage', 'usage', _usage),
  Shot('mind-map', 'map', _mindMap, after: (t) async {
    await tapText(t, 'Launch plan');
  }),
  Shot('mind-map', 'shelf', _mindMap),
  Shot('whiteboard', 'board', _whiteboard, wait: const Duration(seconds: 3), after: (t) async {
    await tapText(t, 'Sprint retro');
  }),
  Shot('groceries-list', 'list', _groceries, after: (t) async {
    await tapText(t, 'Weekly shop');
  }),
  Shot('groceries-list', 'lists', _groceries),
  Shot('server-tycoon', 'datacenter', _serverTycoon),
  Shot('school', 'dashboard', _school),
  Shot('school', 'timetable', _school, after: (t) async {
    await tapText(t, 'Timetable');
  }),
  Shot('command-dashboard', 'commands', _dashboard),
  Shot('small-games', 'hub', (t) async => const SmallGamesPage()),
  Shot('small-games', 'blackjack', (t) async => const SmallGamesPage(), after: (t) async {
    await t.tap(find.byTooltip('Open Card Games'));
    await settle(t);
    await t.ensureVisible(find.byKey(const ValueKey('open_blackjack')));
    await t.tap(find.byKey(const ValueKey('open_blackjack')));
    await settle(t);
  }),
  Shot('machine-learning', 'lab', (t) async => const MachineLearningPage(), wait: const Duration(seconds: 12), after: (t) async {
    await tapText(t, 'Dog');
  }),
  Shot('game-tools', 'minecraft', (t) async => const GameToolsPage(initialSection: GameToolsSection.minecraft)),
  Shot('map-maker', 'map', (t) async => const MapMakerPage()),
  Shot('nfc-tag-editor', 'editor', (t) async => const NfcTagEditorPage()),
  Shot('youtube-downloader', 'downloader', (t) async => const MediaDownloaderPage()),
  Shot('file-viewer', 'viewer', (t) async => const FileViewerPage()),
  Shot('smart-home', 'lights', _smartHome),
  Shot('audio-tools', 'mixer', _audio),
  Shot('auto-clicker', 'clicker', _clicker),
  Shot('free-sketch', 'canvas', _sketch, after: _drawSketch, wait: const Duration(milliseconds: 1500)),
  Shot('ai-detector', 'detector', (t) async => base(const AiDetectorPage())),
  Shot('recipe-book', 'recipes', _recipes),
  Shot('minecraft-launcher', 'launcher', _launcher, wait: const Duration(seconds: 4)),
  Shot('sftp', 'transfer', (t) async => base(const SftpPage())),
  Shot('account-overview', 'accounts', _accounts),
  Shot('device-health', 'health', _deviceHealth, wait: const Duration(seconds: 2)),
  Shot('file-tree', 'tree', _fileTree, wait: const Duration(seconds: 4), after: (t) async {
    await tapIcon(t, Icons.create_new_folder_rounded);
  }),
];
