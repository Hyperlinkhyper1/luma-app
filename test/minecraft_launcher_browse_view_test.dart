import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/data/minecraft_launcher_database.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/launcher_prefs.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/modrinth_api_client.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_repository.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/browse_content_tab.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/modrinth_ui.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/project_card.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

class _Repository extends Fake implements MinecraftLauncherRepository {
  @override
  Stream<List<McInstance>> watchInstances() => Stream.value(const []);
}

http.Client _modrinth(List<int> offsets) => MockClient((request) async {
  final offset = int.parse(request.url.queryParameters['offset']!);
  final limit = int.parse(request.url.queryParameters['limit']!);
  offsets.add(offset);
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
      home: BrowseContentPage(instance: null, repository: _Repository()),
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
