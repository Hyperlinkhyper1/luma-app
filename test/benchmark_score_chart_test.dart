import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:luma/features/plugins/installed/ai_usage/tests/ai_benchmark.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/ai_benchmark_repository.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/ai_benchmark_scope.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/benchmark_score_chart.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/scene_test_page.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/test_view_prefs.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

Map<String, dynamic> _entry(String id, String model, [Object? score]) => {
  'id': 'security_review_$id',
  'kind': 'security_review',
  'model': model,
  'vendor': 'anthropic',
  'score': ?score,
};

void main() {
  test('a roster score is read only when it is a sane fraction', () {
    AiBenchmark parse(Object? score) =>
        AiBenchmark.fromJson(_entry('a', 'A', score));
    final ok = parse({'passed': 30, 'total': 33});
    expect(ok.hasScore, isTrue);
    expect(ok.scoreFraction, closeTo(30 / 33, 1e-9));
    for (final bad in [
      null,
      {'passed': 34, 'total': 33},
      {'passed': 1, 'total': 0},
      {'passed': '3', 'total': 4},
      'nine',
    ]) {
      expect(parse(bad).hasScore, isFalse, reason: '$bad');
    }
  });

  test('ranking puts the best score first and drops unscored entries', () {
    final ranked = rankByScore([
      AiBenchmark.fromJson(_entry('b', 'beta', {'passed': 10, 'total': 33})),
      AiBenchmark.fromJson(_entry('old', 'Old')),
      AiBenchmark.fromJson(_entry('a', 'Alpha', {'passed': 10, 'total': 33})),
      AiBenchmark.fromJson(_entry('c', 'Gamma', {'passed': 30, 'total': 33})),
    ]);
    expect([for (final b in ranked) b.model], ['Gamma', 'Alpha', 'beta']);
  });

  test('part one results are ranked apart from full ones', () {
    final entries = [
      AiBenchmark.fromJson(_entry('new', 'New', {'passed': 20, 'total': 71})),
      for (final (model, passed) in [('Weak', 9), ('Strong', 33)])
        AiBenchmark.fromJson({
          ..._entry(model.toLowerCase(), model),
          'partOneScore': {'passed': passed, 'total': 33},
        }),
      AiBenchmark.fromJson(_entry('older', 'Older')),
    ];
    expect([for (final b in rankByScore(entries)) b.model], ['New']);
    expect(
      [for (final b in rankByPartOne(entries)) b.model],
      ['Strong', 'Weak'],
    );
  });

  testWidgets('a scored test charts each model and counts older results', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(
      () => TestViewPrefs.saveBannerView('security_review', false),
    );
    final repository = AiBenchmarkRepository.withManifest(
      AiBenchmarkManifest.fromJson({
        'benchmarks': [
          _entry('weak', 'Tiny 3B', {'passed': 8, 'total': 33}),
          _entry('strong', 'Frontier', {'passed': 30, 'total': 33}),
          _entry('old', 'Easy-set model'),
          {
            ..._entry('part_one', 'Earlier model'),
            'partOneScore': {'passed': 33, 'total': 33},
          },
        ],
      }),
    );
    addTearDown(repository.dispose);
    final t = lookupL(const Locale('en'));
    await tester.pumpWidget(
      AiBenchmarkScope(
        repository: repository,
        child: MaterialApp(
          localizationsDelegates: L.localizationsDelegates,
          supportedLocales: L.supportedLocales,
          theme: LumaTheme.dark,
          home: SceneTestPage(
            test: sceneTestsOf(
              t,
            ).firstWhere((s) => s.kind == 'security_review'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(t.aiTestScoreChartTitle), findsOneWidget);
    expect(find.text(t.aiTestScoreChartSubtitle(33)), findsOneWidget);
    expect(find.text('91%'), findsOneWidget);
    expect(find.text('24%'), findsOneWidget);
    expect(find.text(t.aiTestScoreOlderSet(1)), findsOneWidget);
    expect(find.text(t.aiTestScorePartOneTitle), findsOneWidget);
    final chart = find.byType(BenchmarkScoreChart);
    final strong = find.descendant(of: chart, matching: find.text('Frontier'));
    final weak = find.descendant(of: chart, matching: find.text('Tiny 3B'));
    expect(tester.getTopLeft(strong).dy, lessThan(tester.getTopLeft(weak).dy));
    // A perfect part one still comes after the full results.
    final earlier = find.descendant(
      of: chart,
      matching: find.text('Earlier model'),
    );
    expect(tester.getTopLeft(weak).dy, lessThan(tester.getTopLeft(earlier).dy));
    expect(
      find.descendant(of: chart, matching: find.text('Easy-set model')),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('the chart fits a phone-width screen', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        theme: LumaTheme.dark,
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(24),
            child: BenchmarkScoreChart(
              entries: [
                AiBenchmark.fromJson(
                  _entry(
                    'long',
                    'A model with a very long display name (Max)',
                    {'passed': 117, 'total': 117},
                  ),
                ),
              ],
              onPick: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('100%'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });
}
