import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:luma/features/plugins/installed/ai_usage/ai_usage_shell.dart';
import 'package:luma/features/plugins/installed/ai_usage/cs2_dataset_view.dart';
import 'package:luma/features/plugins/installed/ai_usage/datasets_tab.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/ai_benchmark.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/ai_benchmark_repository.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/ai_benchmark_scope.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/hero_tile.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/pagoda_test_page.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/tests_tab.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _DatasetPaths extends PathProviderPlatform {
  _DatasetPaths(this.path);

  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}

class _TileArtRepository extends AiBenchmarkRepository {
  _TileArtRepository(super.manifest) : super.withManifest();

  List<String>? _pagodaRanking;
  final previewRequests = <String>{};

  void updatePagodaRanking(List<String> ids) {
    _pagodaRanking = ids;
    notifyListeners();
  }

  @override
  List<String>? topVoted(String kind) =>
      kind == 'pagoda' ? _pagodaRanking : null;

  @override
  Future<void> readTopVoted() async {}

  @override
  Future<void> saveTopVoted(Map<String, List<String>> fresh) async {}

  @override
  File? previewFile(String id) {
    previewRequests.add(id);
    return null;
  }
}

/// Benchmark tile art downloads from the luma server now — nothing ships in
/// the bundle — so the tab starts with no roster and both tiles render their
/// gradient stand-in.
///
/// The scope sits above [MaterialApp] (as in `main.dart`) so pages pushed by
/// the tiles still see the repository.
Widget _app({
  AiBenchmarkManifest manifest = AiBenchmarkManifest.empty,
  AiBenchmarkRepository? repository,
}) => AiBenchmarkScope(
  repository: repository ?? AiBenchmarkRepository.withManifest(manifest),
  child: MaterialApp(
    localizationsDelegates: L.localizationsDelegates,
    supportedLocales: L.supportedLocales,
    theme: LumaTheme.dark,
    home: const Scaffold(body: TestsTab()),
  ),
);

void main() {
  // The shell drives its IndexedStack off the enum's index, so keep the
  // navigation order and stack order in lockstep.
  test('rail sections keep their stack order', () {
    expect(AiUsageSection.values.length, 8);
    expect(AiUsageSection.openSource.index, 2);
    expect(AiUsageSection.library.index, 3);
    expect(AiUsageSection.agents.index, 4);
    expect(AiUsageSection.tests.index, 5);
    expect(AiUsageSection.tests.label, 'Tests');
    expect(AiUsageSection.assets.index, 6);
    expect(AiUsageSection.assets.label, 'Assets');
    expect(AiUsageSection.datasets.index, 7);
    expect(AiUsageSection.datasets.label, 'Datasets');
  });

  testWidgets(
    'CS2 saves private rounds and recalculates after a previous site',
    (tester) async {
      final directory = Directory.systemTemp.createTempSync('luma-cs2-widget');
      final previous = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _DatasetPaths(directory.path);
      addTearDown(() {
        PathProviderPlatform.instance = previous;
        directory.deleteSync(recursive: true);
      });

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: L.localizationsDelegates,
          supportedLocales: L.supportedLocales,
          theme: LumaTheme.dark,
          home: const Scaffold(body: DatasetsTab()),
        ),
      );

      await tester.tap(find.widgetWithText(OutlinedButton, 'CS2'));
      await tester.pumpAndSettle();
      expect(find.byType(Cs2DatasetView), findsOneWidget);
      await tester.tap(find.text('My private database'));
      await tester.pumpAndSettle();
      expect(find.text('No recorded rounds for this map yet.'), findsOneWidget);
      final add = find.text('Add rounds');
      await tester.ensureVisible(add);
      await tester.pumpAndSettle();
      await tester.tap(add);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).last, 'A, B, A');
      await tester.tap(find.text('Save rounds'));
      await tester.pumpAndSettle();
      expect(find.text('Based on 3 recorded rounds'), findsOneWidget);
      final previousField = find.byType(DropdownButtonFormField<int>);
      await tester.ensureVisible(previousField);
      await tester.pumpAndSettle();
      await tester.tap(previousField);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bombsite A').last);
      await tester.pumpAndSettle();
      expect(find.text('100.0%'), findsOneWidget);
      expect(find.text('Based on 1 recorded round'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.widgetWithText(OutlinedButton, 'CS2'), findsOneWidget);
      await tester.tap(find.widgetWithText(OutlinedButton, 'CS2'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('My private database'));
      await tester.pumpAndSettle();
      expect(find.text('Based on 3 recorded rounds'), findsOneWidget);
    },
  );

  testWidgets('the tile names itself in the purple band', (tester) async {
    await tester.pumpWidget(_app());

    expect(find.text('Pagoda Test'), findsOneWidget);
    expect(find.text('Engine Test'), findsOneWidget);
    expect(find.text('PC Test'), findsOneWidget);
    expect(find.text('Wiki search test'), findsOneWidget);
    // The four established tiles share the same subtitle.
    expect(find.text('Open the test screen'), findsNWidgets(4));
  });

  testWidgets('the whole tile is one button that opens the test screen', (
    tester,
  ) async {
    await tester.pumpWidget(_app());

    expect(find.byType(PagodaTestPage), findsNothing);
    await tester.tap(find.widgetWithText(LumaHeroTile, 'Pagoda Test'));
    await tester.pumpAndSettle();

    expect(find.byType(PagodaTestPage), findsOneWidget);
  });

  // With no roster the tiles show their gradient stand-in rather than
  // throwing: the tab must look deliberate with no account at all.
  testWidgets('tiles with no downloaded artwork yet still render', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byIcon(Icons.precision_manufacturing_rounded), findsOneWidget);
    expect(find.byIcon(Icons.temple_buddhist_rounded), findsOneWidget);
    expect(find.byIcon(Icons.computer_rounded), findsOneWidget);
    expect(find.text('Pagoda Test'), findsOneWidget);
    expect(find.text('Engine Test'), findsOneWidget);
    expect(find.text('PC Test'), findsOneWidget);
  });

  testWidgets('tile artwork requires a current top-ten ranking', (
    tester,
  ) async {
    final ids = [for (var rank = 1; rank <= 12; rank++) 'pagoda_$rank'];
    final repo = _TileArtRepository(
      AiBenchmarkManifest.fromJson({
        'benchmarks': [
          for (final (index, id) in ids.indexed)
            {
              'id': id,
              'kind': 'pagoda',
              'hasPreview': index == 9 || index == 10,
            },
        ],
      }),
    );
    addTearDown(repo.dispose);

    await tester.pumpWidget(_app(repository: repo));
    await tester.pumpAndSettle();
    expect(repo.previewRequests, isEmpty);

    repo.updatePagodaRanking(ids);
    await tester.pump();
    expect(repo.previewRequests, {'pagoda_10'});

    repo.previewRequests.clear();
    repo.updatePagodaRanking([
      ...ids.take(9),
      ids.last,
      ...ids.skip(9).take(2),
    ]);
    await tester.pump();
    expect(repo.previewRequests, isEmpty);
  });

  testWidgets('Office tiles use any preview while nothing is voted on', (
    tester,
  ) async {
    final repo = _TileArtRepository(
      AiBenchmarkManifest.fromJson({
        'benchmarks': [
          for (final kind in [
            'excel_workbook',
            'powerpoint_deck',
            'word_document',
            'weather_sim',
          ])
            for (final hasPreview in [true, false])
              {
                'id': '${kind}_$hasPreview',
                'kind': kind,
                'hasPreview': hasPreview,
              },
        ],
      }),
    );
    addTearDown(repo.dispose);

    await tester.pumpWidget(_app(repository: repo));
    await tester.pumpAndSettle();
    expect(repo.previewRequests, {
      'excel_workbook_true',
      'powerpoint_deck_true',
      'word_document_true',
    });
  });

  testWidgets('local Step 5 benchmark is available without a roster', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.tap(find.widgetWithText(LumaHeroTile, 'Pagoda Test'));
    await tester.pumpAndSettle();

    expect(find.text('Step 5'), findsOneWidget);
    expect(find.text('GPT 6 Luna (Low)'), findsOneWidget);
    expect(find.text('No benchmarks yet'), findsNothing);
  });

  testWidgets('GPT 6.1 Sol engine is bundled and listed without a server', (
    tester,
  ) async {
    final scene = await rootBundle.loadString(
      'assets/ai_usage/engine_tests/gpt_6_1_sol_low.html',
    );
    expect(scene, contains('GPT 6.1 Sol (Low)'));
    expect(scene, contains('window.engineDebug'));

    await tester.pumpWidget(_app());
    await tester.tap(find.widgetWithText(LumaHeroTile, 'Engine Test'));
    await tester.pumpAndSettle();
    expect(find.text('GPT 6.1 Sol (Low)'), findsOneWidget);
  });

  testWidgets('GPT 6.1 Sol Xhigh loads its canonical bundled engine file', (
    tester,
  ) async {
    final scene = await rootBundle.loadString(
      'server/benchmarks/scenes/engine_gpt61_sol_xhigh/index.html',
    );
    expect(scene, contains('GPT 6.1 Sol (Xhigh)'));
    expect(scene, contains('window.engineDebug'));

    await tester.pumpWidget(_app());
    await tester.tap(find.widgetWithText(LumaHeroTile, 'Engine Test'));
    await tester.pumpAndSettle();
    expect(find.text('GPT 6.1 Sol (Low)'), findsOneWidget);
    expect(find.text('GPT 6.1 Sol (Xhigh)'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'GPT 6.1 Sol (Xhigh)');
    await tester.pumpAndSettle();
    expect(
      find.widgetWithText(ModelButton, 'GPT 6.1 Sol (Xhigh)'),
      findsOneWidget,
    );
    expect(find.text('GPT 6.1 Sol (Low)'), findsNothing);

    await tester.enterText(find.byType(TextField), 'GPT 6.1 Sol');
    await tester.pumpAndSettle();
    expect(find.text('GPT 6.1 Sol (Low)'), findsOneWidget);
    expect(find.text('GPT 6.1 Sol (Xhigh)'), findsOneWidget);
  });

  testWidgets('GPT 6.1 Sol Xhigh stays discoverable on a 320px screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_app());
    final engineTile = find.widgetWithText(LumaHeroTile, 'Engine Test');
    await tester.ensureVisible(engineTile);
    await tester.tap(engineTile);
    await tester.pumpAndSettle();
    expect(find.text('GPT 6.1 Sol (Low)'), findsOneWidget);
    expect(find.text('GPT 6.1 Sol (Xhigh)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('server GPT 6.1 Sol engine replaces its bundled fallback', (
    tester,
  ) async {
    final manifest = AiBenchmarkManifest.fromJson({
      'benchmarks': [
        {
          'id': 'engine_gpt61_sol_low',
          'kind': 'engine',
          'model': 'GPT 6.1 Sol (Low)',
          'description': 'Server engine scene',
        },
      ],
    });
    await tester.pumpWidget(_app(manifest: manifest));
    await tester.tap(find.widgetWithText(LumaHeroTile, 'Engine Test'));
    await tester.pumpAndSettle();
    expect(find.text('GPT 6.1 Sol (Low)'), findsOneWidget);
    expect(find.text('Server engine scene'), findsOneWidget);
  });

  testWidgets('server Xhigh replaces only its matching bundled fallback', (
    tester,
  ) async {
    final manifest = AiBenchmarkManifest.fromJson({
      'benchmarks': [
        {
          'id': 'engine_gpt61_sol_xhigh',
          'kind': 'engine',
          'model': 'GPT 6.1 Sol (Xhigh)',
          'description': 'Server Xhigh engine scene',
        },
      ],
    });
    await tester.pumpWidget(_app(manifest: manifest));
    await tester.tap(find.widgetWithText(LumaHeroTile, 'Engine Test'));
    await tester.pumpAndSettle();
    expect(find.text('GPT 6.1 Sol (Low)'), findsOneWidget);
    expect(find.text('GPT 6.1 Sol (Xhigh)'), findsOneWidget);
    expect(find.text('Server Xhigh engine scene'), findsOneWidget);
    expect(
      find.text('Procedural cross-plane V8 generated by GPT 6.1 Sol Xhigh.'),
      findsNothing,
    );
  });

  test('the wash goes opaque exactly at the bottom third', () {
    expect(HeroTileWash.solidStart, closeTo(2 / 3, 1e-9));

    final stops = HeroTileWash.gradient.stops!;
    final colors = HeroTileWash.gradient.colors;
    expect(stops.length, colors.length);

    // Transparent above the ramp, fully opaque from the bottom third down.
    expect(colors.first.a, 0);
    final solidIndex = stops.indexOf(HeroTileWash.solidStart);
    expect(solidIndex, isNonNegative);
    for (var i = solidIndex; i < colors.length; i++) {
      expect(colors[i].a, 1);
    }

    // The ramp only ever gets more opaque on the way down.
    for (var i = 1; i < colors.length; i++) {
      expect(stops[i], greaterThan(stops[i - 1]));
      expect(colors[i].a, greaterThanOrEqualTo(colors[i - 1].a));
    }
  });
}
