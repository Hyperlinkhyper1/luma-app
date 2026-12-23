import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/data/minecraft_launcher_database.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/browse_filters.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/curseforge_api_client.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/launcher_prefs.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/modrinth_api_client.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_repository.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/browse_content_tab.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/modrinth_ui.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/project_card.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

class _Repository extends Fake implements MinecraftLauncherRepository {
  _Repository([this.instances = const []]);
  final List<McInstance> instances;

  @override
  Stream<List<McInstance>> watchInstances() => Stream.value(instances);

  @override
  Stream<List<McInstalledMod>> watchInstalledContent(String instanceId, {String? kind}) =>
      Stream.value(const []);
}

final _cozy = McInstance(
  id: 'cozy',
  name: 'Cozy server',
  versionId: '26.4.1',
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

/// The facets of the last search that was sent, without the one that leaves out
/// the projects Browse places itself.
List<List<String>> _facets(Uri url) => [
  for (final group in jsonDecode(url.queryParameters['facets']!) as List)
    if (!'$group'.contains('author!=')) (group as List).cast<String>(),
];

http.Client _modrinth(List<int> offsets, {List<Uri>? urls}) => MockClient((request) async {
  if (request.url.queryParameters['facets']!.contains('author:')) {
    return http.Response(jsonEncode({'total_hits': 0, 'hits': []}), 200);
  }
  final offset = int.parse(request.url.queryParameters['offset']!);
  final limit = int.parse(request.url.queryParameters['limit']!);
  offsets.add(offset);
  urls?.add(request.url);
  return http.Response(
    jsonEncode({
      'total_hits': 60,
      'hits': [
        for (var i = offset; i < offset + limit && i < 60; i++)
          {
            'project_id': 'p$i',
            'title': 'Project $i with quite a long name for a tile',
            'description': 'What project $i does, in more words than fit. ' * 4,
            'author': 'author$i',
            'downloads': 306100000,
            'project_type': 'mod',
          },
      ],
    }),
    200,
  );
});

Future<void> _open(
  WidgetTester tester, {
  required Size size,
  double textScale = 1,
  List<McInstance> instances = const [],
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: LumaTheme.dark,
      locale: const Locale('en'),
      localizationsDelegates: L.localizationsDelegates,
      supportedLocales: L.supportedLocales,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: BrowseContentPage(instance: null, repository: _Repository(instances)),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));
}

void main() {
  late Directory folder;
  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');

  // The store writes one change after another, and a write that a widget test
  // starts never finishes, so only the first save may be awaited.
  setUpAll(() async {
    folder = Directory.systemTemp.createTempSync('luma-mc-browse-');
    TestWidgetsFlutterBinding.ensureInitialized()
        .defaultBinaryMessenger
        .setMockMethodCallHandler(pathProvider, (_) async => folder.path);
    await LauncherPrefsStore.instance.save(const LauncherPrefs());
  });

  setUp(() {
    LauncherPrefsStore.instance.save(const LauncherPrefs()).ignore();
  });

  tearDownAll(() {
    TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProvider, null);
    folder.deleteSync(recursive: true);
  });

  test('the chosen layout is saved, and nonsense falls back to the list', () {
    final saved = const LauncherPrefs(browseView: BrowseView.tiles).toJson();
    expect(LauncherPrefs.fromJson(saved).browseView, BrowseView.tiles);
    expect(LauncherPrefs.fromJson(const {}).browseView, BrowseView.list);
    expect(
      LauncherPrefs.fromJson(const {'browseView': 'pile'}).browseView,
      BrowseView.list,
    );
  });

  testWidgets('switches between rows and tiles, and loads more of both', (
    tester,
  ) async {
    final offsets = <int>[];
    await http.runWithClient(() async {
      await _open(tester, size: const Size(1500, 850));
      expect(find.byType(ModrinthProjectTile), findsWidgets);
      expect(find.byType(ModrinthProjectCard), findsNothing);

      await tester.tap(find.byTooltip('Tiles'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(ModrinthProjectTile), findsNothing);
      expect(LauncherPrefsStore.instance.value.browseView, BrowseView.tiles);

      final first = tester.getTopLeft(find.byType(ModrinthProjectCard).at(0));
      final second = tester.getTopLeft(find.byType(ModrinthProjectCard).at(1));
      expect(second.dy, first.dy);
      expect(second.dx, greaterThan(first.dx));

      expect(offsets, [0]);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(offsets, [0, 24]);

      await tester.tap(find.byTooltip('List'));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();
      expect(find.byType(ModrinthProjectCard), findsNothing);
      expect(find.byType(ModrinthProjectTile), findsWidgets);
      expect(find.textContaining('Project 0 '), findsNothing);
    }, () => _modrinth(offsets));
  });

  testWidgets('the wheel glides, and the next page is fetched well before '
      'the end', (tester) async {
    final offsets = <int>[];
    await http.runWithClient(() async {
      await _open(tester, size: const Size(1500, 850));
      final position = tester
          .widget<CustomScrollView>(find.byType(CustomScrollView))
          .controller!
          .position;
      final pointer = TestPointer(1, PointerDeviceKind.mouse);
      final list = tester.getCenter(find.byType(CustomScrollView));
      await tester.sendEventToBinding(pointer.hover(list));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 100)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(position.pixels, greaterThan(0));
      expect(position.pixels, lessThan(100));
      await tester.pump(const Duration(milliseconds: 300));
      expect(position.pixels, 100);

      expect(offsets, [0]);
      position.jumpTo(position.maxScrollExtent - 1200);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(offsets, [0, 24]);
    }, () => _modrinth(offsets));
  });

  for (final (name, size, scale) in [
    ('a phone', const Size(360, 780), 1.0),
    ('a wide window with large text', const Size(1500, 850), 1.5),
  ]) {
    testWidgets('tiles fit on $name', (tester) async {
      LauncherPrefsStore.instance
          .save(const LauncherPrefs(browseView: BrowseView.tiles))
          .ignore();
      await http.runWithClient(() async {
        await _open(tester, size: size, textScale: scale);
        expect(find.byType(ModrinthProjectCard), findsWidgets);
        expect(tester.takeException(), isNull);
      }, () => _modrinth([]));
    });
  }

  testWidgets('categories, loader and side narrow the search', (tester) async {
    final urls = <Uri>[];
    await http.runWithClient(() async {
      await _open(tester, size: const Size(1500, 1000));
      expect(_facets(urls.last), [
        ['project_type:mod'],
      ]);

      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
      }

      final before = tester.getTopLeft(find.text('Magic'));
      await tester.tap(find.text('Fabric'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Clear all'), findsOneWidget);
      expect(tester.getTopLeft(find.text('Magic')), before);
      await tap(find.text('Quilt'));
      await tap(find.text('Client'));
      await tap(find.text('Magic'));
      await tap(find.byTooltip('Hide Library'));
      expect(_facets(urls.last), [
        ['project_type:mod'],
        ['categories:fabric', 'categories:quilt'],
        ['categories:magic'],
        ['categories!=library'],
        ['client_side:required', 'client_side:optional'],
        ['server_side:optional', 'server_side:unsupported'],
      ]);
      expect(find.text('Not Library'), findsOneWidget);

      await tap(find.text('Shader Packs'));
      expect(_facets(urls.last), [
        ['project_type:shader'],
      ]);
      await tap(find.text('Mods'));
      expect(_facets(urls.last), hasLength(6));

      await tap(find.text('Clear all'));
      expect(_facets(urls.last), hasLength(1));
      expect(find.text('Clear all'), findsNothing);
    }, () => _modrinth([], urls: urls));
  });

  testWidgets('a picked instance decides the version and the loader', (
    tester,
  ) async {
    final urls = <Uri>[];
    await http.runWithClient(() async {
      await _open(
        tester,
        size: const Size(1500, 1000),
        instances: [_cozy],
      );
      await tester.tap(find.text('Quilt'));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.text('Any instance'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cozy server'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(_facets(urls.last), [
        ['project_type:mod'],
        ['versions:26.4.1'],
        ['categories:fabric'],
      ]);
      expect(find.text('Quilt'), findsNothing);

      await tester.tap(find.text('Shader Packs'));
      await tester.pumpAndSettle();
      expect(_facets(urls.last), [
        ['project_type:shader'],
        ['versions:26.4.1'],
      ]);
    }, () => _modrinth([], urls: urls));
  });

  testWidgets('a phone has the filters in a sheet', (tester) async {
    final urls = <Uri>[];
    await http.runWithClient(() async {
      await _open(tester, size: const Size(360, 780), instances: [_cozy]);
      expect(find.text('Adventure'), findsNothing);
      await tester.tap(find.byTooltip('Filters'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Adventure'));
      await tester.pumpAndSettle();
      expect(_facets(urls.last), contains(equals(['categories:adventure'])));
      expect(tester.takeException(), isNull);
    }, () => _modrinth([], urls: urls));
  });

  test('CurseForge takes one category, with sub-categories under theirs', () {
    final options = CurseForgeApiClient.categoriesFromJson(const [
      {'id': 6, 'name': 'Mods', 'isClass': true},
      {'id': 409, 'name': 'Structures', 'parentCategoryId': 406},
      {'id': 406, 'name': 'World Gen', 'parentCategoryId': 6},
      {'id': 419, 'name': 'Magic', 'parentCategoryId': 6},
    ], 6);
    expect(options.map((o) => o.label), ['Magic', 'World Gen', 'Structures']);
    expect(options.last.parentId, '406');

    final groups = curseForgeFilterGroups('mod', options);
    final filters = const BrowseFilters()
        .toggle(groups.last, '419')
        .toggle(groups.first, 'fabric')
        .toggle(groups.last, '409');
    expect(filters.chosen(groups, BrowseSection.categories), '409');
    expect(filters.chosen(groups, BrowseSection.loaders), 'fabric');
  });

  testWidgets('a tile on a phone has room for text at twice the size', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(312, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final hit = ModrinthSearchHit.fromJson({
      'project_id': 'p',
      'title': 'A project with quite a long name for a tile',
      'description': 'What it does, in more words than fit. ' * 4,
      'author': 'author',
      'downloads': 306100000,
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: LumaTheme.dark,
        locale: const Locale('en'),
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => GridView(
              gridDelegate: ModrinthProjectCard.gridDelegate(context, 312),
              children: [
                for (final installed in [false, true])
                  ModrinthProjectCard(
                    hit: hit,
                    onOpen: () {},
                    onInstall: () async {},
                    installed: installed,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.byType(ModrinthProjectCard), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });
}
