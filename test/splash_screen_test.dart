import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/app/splash_screen.dart';
import 'package:luma/l10n/app_localizations.dart';

void main() {
  Widget splash(Future<void> bootstrap, VoidCallback onDone) => MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: L.localizationsDelegates,
    supportedLocales: L.supportedLocales,
    home: SplashScreen(
      bootstrap: bootstrap,
      onDone: onDone,
      version: '1.0.0',
      edition: 'Free edition',
    ),
  );

  double barFill(WidgetTester tester) {
    final fill = tester.widget<FractionallySizedBox>(
      find.byType(FractionallySizedBox),
    );
    return fill.widthFactor!;
  }

  Future<void> settleOut(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets(
    'keeps the splash visible for five seconds when startup is ready',
    (tester) async {
      var completed = 0;
      await tester.pumpWidget(splash(Future<void>.value(), () => completed++));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 4999));

      expect(completed, 0);

      await tester.pump(const Duration(milliseconds: 1));
      await settleOut(tester);

      expect(completed, 1);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('waiting for startup does not continuously draw frames', (
    tester,
  ) async {
    final bootstrap = Completer<void>();
    var completed = 0;
    await tester.pumpWidget(splash(bootstrap.future, () => completed++));
    await tester.pump();
    await tester.pump(const Duration(seconds: 6));

    expect(completed, 0);
    expect(tester.binding.hasScheduledFrame, isFalse);

    bootstrap.complete();
    await tester.pump();
    await settleOut(tester);
    expect(completed, 1);
    await tester.pump(const Duration(seconds: 1));
    expect(completed, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('startup errors release the splash without an unhandled error', (
    tester,
  ) async {
    final bootstrap = Completer<void>();
    var completed = 0;
    await tester.pumpWidget(splash(bootstrap.future, () => completed++));
    bootstrap.completeError(StateError('Storage unavailable'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 4999));

    expect(tester.takeException(), isNull);
    expect(completed, 0);

    await tester.pump(const Duration(milliseconds: 1));
    await settleOut(tester);

    expect(tester.takeException(), isNull);
    expect(completed, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the loading bar fills over startup and holds until it is done', (
    tester,
  ) async {
    final bootstrap = Completer<void>();
    var completed = 0;
    await tester.pumpWidget(splash(bootstrap.future, () => completed++));
    await tester.pump();

    expect(barFill(tester), 0);

    await tester.pump(const Duration(milliseconds: 2500));
    final midway = barFill(tester);
    expect(midway, greaterThan(0.3));
    expect(midway, lessThan(0.9));

    await tester.pump(const Duration(milliseconds: 2600));
    expect(barFill(tester), closeTo(0.9, 0.001));
    expect(completed, 0);

    bootstrap.complete();
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(barFill(tester), 1);

    await settleOut(tester);
    expect(completed, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('completion after disposal cannot call onDone', (tester) async {
    final bootstrap = Completer<void>();
    var completed = 0;
    await tester.pumpWidget(splash(bootstrap.future, () => completed++));
    await tester.pumpWidget(const SizedBox.shrink());
    bootstrap.complete();
    await tester.pump();

    expect(completed, 0);
    expect(tester.takeException(), isNull);
  });
}
