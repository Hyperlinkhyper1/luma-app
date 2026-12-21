import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/ai_benchmark.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/benchmark_token_bar.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

void main() {
  Future<void> pump(WidgetTester tester, AiBenchmark benchmark) =>
      tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: L.localizationsDelegates,
          supportedLocales: L.supportedLocales,
          theme: LumaTheme.dark,
          home: Scaffold(
            appBar: AppBar(bottom: BenchmarkTokenBar(benchmark.tokenUse)),
          ),
        ),
      );

  testWidgets('shows input, output and cache tokens on a narrow phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pump(
      tester,
      AiBenchmark.fromJson(const {
        'id': 'pagoda_x',
        'tokenUse': {
          'input': 2400,
          'output': 31000,
          'cached': 1250000,
          'estimated': true,
        },
      }),
    );
    expect(find.text('Input 2.4k', findRichText: true), findsOneWidget);
    expect(find.text('Output 31k', findRichText: true), findsOneWidget);
    expect(find.text('Cache 1.3M', findRichText: true), findsOneWidget);
    expect(find.text('estimated'), findsOneWidget);
    expect(find.byTooltip('1,250,000 tokens'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('says so when the server has no record', (tester) async {
    await pump(tester, AiBenchmark.fromJson(const {'id': 'pagoda_x'}));
    expect(find.text('Token use not recorded'), findsOneWidget);
  });
}
