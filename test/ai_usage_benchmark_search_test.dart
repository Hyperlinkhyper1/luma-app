import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:luma/features/plugins/installed/ai_usage/tests/ai_benchmark.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/ai_benchmark_repository.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/ai_benchmark_scope.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/keyboard_test_page.dart';
import 'package:luma/features/plugins/installed/ai_usage/tests/tests_tab.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

void main() {
  testWidgets('search finds a model across tests, opens it and comes back', (
    tester,
  ) async {
    final repository = AiBenchmarkRepository.withManifest(
      AiBenchmarkManifest.fromJson({
        'benchmarks': [
          {'id': 'engine_x', 'kind': 'engine', 'model': 'Zeta One'},
          {'id': 'keyboard_x', 'kind': 'keyboard', 'model': 'Zeta One'},
          {'id': 'keyboard_y', 'kind': 'keyboard', 'model': 'Other'},
        ],
      }),
    );
    addTearDown(repository.dispose);
    await tester.pumpWidget(
      AiBenchmarkScope(
        repository: repository,
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: L.localizationsDelegates,
          supportedLocales: L.supportedLocales,
          theme: LumaTheme.dark,
          home: const Scaffold(body: TestsTab()),
        ),
      ),
    );

    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'zeta');
    await tester.pumpAndSettle();
    expect(find.text('Zeta One'), findsNWidgets(2));
    expect(find.text('Other'), findsNothing);

    await tester.enterText(find.byType(TextField), 'other keyboard');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Other'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(KeyboardTestPage), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pumpAndSettle();
    expect(find.byType(KeyboardTestPage), findsNothing);
    expect(find.byType(TextField), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'nothing like this');
    await tester.pumpAndSettle();
    expect(find.text('No models match "nothing like this"'), findsOneWidget);
  });
}
