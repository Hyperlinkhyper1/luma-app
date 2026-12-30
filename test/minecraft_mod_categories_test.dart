import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/data/minecraft_launcher_database.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/auto_categories.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/modrinth_api_client.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/content_categories.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_repository.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/content_section.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/security/secure_secret_store.dart';
import 'package:luma/storage/storage_guard.dart';
import 'package:luma/theme/luma_theme.dart';

McInstalledMod _mod(int id, String name, {String? category}) => McInstalledMod(
  id: id,
  instanceId: 'pack',
  projectName: name,
  fileName: '${name.toLowerCase()}.jar',
  enabled: true,
  kind: 'mod',
  installedAt: DateTime(2026),
  category: category,
);

class _Repository extends Fake implements MinecraftLauncherRepository {
  _Repository(this.items);
  List<McInstalledMod> items;
  final _changes = StreamController<void>.broadcast();

  @override
  Stream<List<McInstalledMod>> watchInstalledContent(
    String instanceId, {
    String? kind,
  }) async* {
    yield items;
    yield* _changes.stream.map((_) => items);
  }

  @override
  Future<List<McInstalledMod>> installedContent(String instanceId) async =>
      items;

  @override
  Future<void> setContentCategory(Iterable<int> ids, String? category) async {
    items = [
      for (final item in items)
        ids.contains(item.id)
            ? item.copyWith(category: Value(category))
            : item,
    ];
    _changes.add(null);
  }

  Map<String, String?> get categories => {
    for (final item in items) item.projectName!: item.category,
  };
}

class _Source extends AutoCategorySource {
  ModrinthProject _project(String id, List<String> categories) =>
      ModrinthProject.fromJson({
        'id': id,
        'slug': id,
        'title': id,
        'categories': categories,
      });

  @override
  Future<List<ModrinthProject>> modrinthProjects(List<String> ids) async => [
    for (final id in ids)
      _project(id, [id == 'sodium' ? 'optimization' : 'library']),
  ];

  @override
  Future<List<ModrinthProject>> curseForgeProjects(List<String> ids) async => [
    for (final id in ids) _project(id, ['technology']),
  ];

  @override
  Future<Map<String, ModrinthVersion>> modrinthBySha1(
    List<String> hashes,
  ) async => {
    for (final hash in hashes)
      hash: ModrinthVersion.fromJson({'id': 'v', 'project_id': 'lib'}),
  };
}

final _instance = McInstance(
  id: 'pack',
  name: 'Pack',
  versionId: '26.2',
  loader: 'fabric',
  minMemoryMb: 1024,
  maxMemoryMb: 4096,
  resolutionWidth: 854,
  resolutionHeight: 480,
  fullscreen: false,
  createdAt: DateTime(2026),
  totalPlayTimeSeconds: 0,
  pinned: false,
);

void main() {
  test('categories are sorted, with the rest last', () {
    final groups = groupByCategory([
      _mod(1, 'AppleSkin'),
      _mod(2, 'Continuity', category: 'visuals'),
      _mod(3, 'FerriteCore', category: 'Performance'),
      _mod(4, 'Iris', category: 'visuals'),
    ]);
    expect(groups.map((g) => g.category), ['Performance', 'visuals', null]);
    expect(groups[1].items.map((i) => i.projectName), ['Continuity', 'Iris']);
    expect(groupByCategory([_mod(1, 'A')]).single.category, isNull);
    expect(groupByCategory(const []), isEmpty);
  });

  test('a typed name joins the category that is already there', () {
    expect(categoryNameFor(' performance ', ['Performance']), 'Performance');
    expect(categoryNameFor(' Maps ', ['Performance']), 'Maps');
    expect(categoryNameFor('  ', ['Performance']), isNull);
  });

  test('a category is kept with the item and goes along to a copy', () async {
    StorageGuard.instance = StorageGuardService();
    addTearDown(StorageGuard.instance.dispose);
    FlutterSecureStorage.setMockInitialValues({});
    final temp = await Directory.systemTemp.createTemp('luma-mc-categories-');
    addTearDown(() => temp.delete(recursive: true));
    final db = MinecraftLauncherDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repository = MinecraftLauncherRepository(
      db,
      secretStore: SecureSecretStore(storageDir: temp),
    );
    final id = await repository.createInstance(name: 'A', versionId: '26.2');
    final a = await repository.recordInstalledContent(
      instanceId: id,
      fileName: 'a.jar',
    );
    await repository.recordInstalledContent(
      instanceId: id,
      fileName: 'b.jar',
      category: 'Maps',
    );
    await repository.setContentCategory([a], 'Performance');
    await repository.insertInstanceCopy(
      source: (await repository.watchInstance(id).first)!,
      id: 'copy',
      name: 'B',
    );
    await repository.setContentCategory([a], null);
    Future<Map<String, String?>> of(String id) async => {
      for (final item in await repository.installedContent(id))
        item.fileName: item.category,
    };
    expect(await of(id), {'a.jar': null, 'b.jar': 'Maps'});
    expect(await of('copy'), {'a.jar': 'Performance', 'b.jar': 'Maps'});
  });

  Future<void> open(WidgetTester tester, _Repository repository) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: LumaTheme.dark,
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: ContentSection(
              instance: _instance,
              repository: repository,
              fixedKind: 'mod',
              categorySource: _Source(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  test('mods are sorted by what their catalogue files them under', () async {
    final found = await suggestCategories([
      _mod(1, 'Sodium').copyWith(projectId: const Value('sodium')),
      _mod(2, 'Create').copyWith(projectId: const Value('cf:328085')),
      _mod(3, 'Dropped').copyWith(sha1: const Value('abc')),
      _mod(4, 'Mine', category: 'Own').copyWith(
        projectId: const Value('sodium'),
      ),
      _mod(5, 'Unknown'),
    ], source: _Source());
    expect(found, {
      1: AutoCategory.performance,
      2: AutoCategory.technology,
      3: AutoCategory.libraries,
    });
  });

  testWidgets('auto-categorize leaves own categories and can be undone', (
    tester,
  ) async {
    final repository = _Repository([
      _mod(1, 'Sodium').copyWith(projectId: const Value('sodium')),
      _mod(2, 'Lithium', category: 'Mine'),
      _mod(3, 'Unknown'),
    ]);
    await open(tester, repository);
    await tester.tap(find.text('Auto-categorize'));
    await tester.pumpAndSettle();
    expect(repository.categories, {
      'Sodium': 'Performance',
      'Lithium': 'Mine',
      'Unknown': null,
    });
    expect(find.text('Sorted 1 mod. 1 had no match.'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(repository.categories['Sodium'], isNull);
    expect(repository.categories['Lithium'], 'Mine');
  });

  testWidgets('several mods go into a new category at once', (tester) async {
    final repository = _Repository([
      _mod(1, 'AppleSkin'),
      _mod(2, 'FerriteCore'),
      _mod(3, 'Lithium'),
    ]);
    await open(tester, repository);
    expect(find.text('No category'), findsNothing);

    await tester.tap(find.text('New category'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Name'),
      'Performance',
    );
    await tester.tap(find.widgetWithText(CheckboxListTile, 'FerriteCore'));
    await tester.tap(find.widgetWithText(CheckboxListTile, 'Lithium'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(repository.categories, {
      'AppleSkin': null,
      'FerriteCore': 'Performance',
      'Lithium': 'Performance',
    });
    expect(find.text('Performance'), findsOneWidget);
    expect(find.text('No category'), findsOneWidget);
  });

  testWidgets('a mod moves to a category from its own row', (tester) async {
    final repository = _Repository([
      _mod(1, 'AppleSkin'),
      _mod(2, 'Lithium', category: 'Performance'),
    ]);
    await open(tester, repository);
    await tester.tap(find.byTooltip('Move to category').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Performance').last);
    await tester.pumpAndSettle();
    expect(repository.categories['AppleSkin'], 'Performance');
    expect(find.text('No category'), findsNothing);
  });

  testWidgets('a folded category opens for a search', (tester) async {
    final repository = _Repository([
      _mod(1, 'AppleSkin'),
      _mod(2, 'Lithium', category: 'Performance'),
    ]);
    await open(tester, repository);
    await tester.tap(find.text('Performance'));
    await tester.pumpAndSettle();
    expect(find.text('Lithium'), findsNothing);
    expect(find.text('AppleSkin'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'lith');
    await tester.pumpAndSettle();
    expect(find.text('Lithium'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Performance'));
    await tester.pumpAndSettle();
    expect(find.text('Lithium'), findsOneWidget);
  });

  testWidgets('a category is renamed, and removed without its mods', (
    tester,
  ) async {
    final repository = _Repository([
      _mod(1, 'AppleSkin'),
      _mod(2, 'Lithium', category: 'Performance'),
      _mod(3, 'Iris', category: 'Performance'),
    ]);
    await open(tester, repository);

    Future<void> choose(String action) async {
      await tester.tap(find.byTooltip('More').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
    }

    await choose('Edit category');
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Speed');
    await tester.tap(find.widgetWithText(CheckboxListTile, 'Iris'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(repository.categories, {
      'AppleSkin': null,
      'Lithium': 'Speed',
      'Iris': null,
    });

    await choose('Remove category');
    expect(repository.categories['Lithium'], isNull);
    expect(find.text('Lithium'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(repository.categories['Lithium'], 'Speed');
  });
}
