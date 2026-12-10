import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:luma/features/plugins/installed/ai_usage/assets/assets_tab.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/ai_benchmark.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/ai_benchmark_repository.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/ai_benchmark_scope.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

AiBenchmark _scene(String id, String kind, String name, String description) =>
    AiBenchmark(
      id: id,
      kind: kind,
      model: name,
      description: description,
      sizeBytes: 1,
      sha256: '',
    );

/// The models made with the dashboard's "Add models", in the Assets section.
void main() {
  testWidgets('AI-made models are listed, filtered and searched', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final cache = Directory.systemTemp.createTempSync('luma_generated_assets');
    addTearDown(() => cache.deleteSync(recursive: true));

    for (final size in [const Size(1400, 1000), const Size(420, 900)]) {
      tester.view.physicalSize = size;
      final repo = AiBenchmarkRepository.withManifest(
        AiBenchmarkManifest(
          benchmarks: [
            _scene(
              'asset_threejs_lighthouse',
              'asset_threejs',
              'Old lighthouse',
              'an old lighthouse · a/b',
            ),
            _scene(
              'asset_blender_dragon',
              'asset_blender',
              'Red dragon',
              'a red dragon · a/b',
            ),
            _scene('pagoda_demo', 'pagoda', 'Some benchmark', ''),
          ],
          fallbackPreviews: const {},
          refreshedAt: null,
        ),
        cacheDir: cache,
      );
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          locale: const Locale('en'),
          localizationsDelegates: L.localizationsDelegates,
          supportedLocales: L.supportedLocales,
          theme: LumaTheme.dark,
          home: AiBenchmarkScope(
            repository: repo,
            child: const Scaffold(body: AssetsTab()),
          ),
        ),
      );
      for (
        var i = 0;
        i < 40 && find.text('Old lighthouse').evaluate().isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }

      expect(find.text('Old lighthouse'), findsOneWidget);
      expect(find.text('All  26'), findsOneWidget);
      expect(find.text('Some benchmark'), findsNothing);

      await tester.tap(find.text('Blender  1'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Red dragon'), findsOneWidget);
      expect(find.text('Old lighthouse'), findsNothing);

      await tester.enterText(find.byType(TextField), 'lighthouse');
      await tester.pump();
      expect(find.text('Red dragon'), findsNothing);
      await tester.tap(find.text('All  26'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Old lighthouse'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
