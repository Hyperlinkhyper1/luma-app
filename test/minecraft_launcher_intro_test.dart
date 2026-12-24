import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/launcher_intro.dart';
import 'package:luma/l10n/app_localizations.dart';

void main() {
  final cover = find.byKey(const ValueKey('minecraft-launcher-intro'));
  late Animation<double> reveal;
  late int taps;

  Widget app({
    bool inView = true,
    bool still = false,
    ValueListenable<bool>? ready,
  }) => MaterialApp(
    localizationsDelegates: L.localizationsDelegates,
    supportedLocales: L.supportedLocales,
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: still),
        child: TickerMode(
          enabled: inView,
          child: LauncherIntro(
            ready: ready,
            builder: (context, animation) {
              reveal = animation;
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => taps++,
                child: const Text('launcher'),
              );
            },
          ),
        ),
      ),
    ),
  );

  setUp(() => taps = 0);

  testWidgets('covers the launcher, breaks up and is gone', (tester) async {
    await tester.pumpWidget(app());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(cover, findsOneWidget);
    expect(find.text('launcher'), findsOneWidget);
    expect(reveal.value, 0);

    await tester.pump(const Duration(milliseconds: 800));
    expect(cover, findsOneWidget);
    expect(reveal.value, inExclusiveRange(0, 1));
    await tester.tapAt(const Offset(400, 300));
    expect(taps, 1, reason: 'a cover that is breaking up lets clicks through');

    await tester.pumpAndSettle();
    expect(cover, findsNothing);
    expect(reveal.value, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a click skips to the break-up without reaching the launcher', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tapAt(const Offset(400, 300));
    expect(taps, 0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(reveal.value, greaterThan(0));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump();
    expect(cover, findsNothing);
  });

  testWidgets('starts once the launcher has loaded, or after a while', (
    tester,
  ) async {
    Future<bool> playing() async {
      for (var frame = 0; frame < 5; frame++) {
        await tester.pump();
      }
      await tester.pump(LauncherIntro.duration * 0.8);
      return reveal.value > 0;
    }

    final ready = ValueNotifier(false);
    addTearDown(ready.dispose);
    await tester.pumpWidget(app(ready: ready));
    await tester.pump(LauncherIntro.longestWait * 0.8);
    expect(tester.hasRunningAnimations, isFalse);
    ready.value = true;
    expect(await playing(), isTrue);
    await tester.pumpWidget(const SizedBox());

    ready.value = false;
    await tester.pumpWidget(app(ready: ready));
    await tester.pump(LauncherIntro.longestWait);
    expect(await playing(), isTrue);
    await tester.pumpAndSettle();
    expect(cover, findsNothing);
  });

  testWidgets('its first frame is rehearsed under the cover only until it '
      'moves', (tester) async {
    final title = find.descendant(of: cover, matching: find.byType(Text));
    final ready = ValueNotifier(false);
    addTearDown(ready.dispose);
    await tester.pumpWidget(app(ready: ready));
    expect(title, findsNWidgets(2));
    await tester.tapAt(const Offset(400, 300));
    await tester.pump();
    expect(title, findsOneWidget);
    await tester.pumpAndSettle();
    expect(cover, findsNothing);
  });

  testWidgets('waits until its tab is in view, then plays once', (
    tester,
  ) async {
    await tester.pumpWidget(app(inView: false));
    await tester.pump(const Duration(seconds: 5));
    expect(cover, findsOneWidget);

    await tester.pumpWidget(app());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(cover, findsOneWidget);
    expect(reveal.value, 0);
    await tester.pumpAndSettle();
    expect(cover, findsNothing);

    await tester.pumpWidget(app(inView: false));
    await tester.pumpWidget(app());
    await tester.pump(const Duration(milliseconds: 100));
    expect(cover, findsNothing);
  });

  testWidgets('does not play when animations are off', (tester) async {
    await tester.pumpWidget(app(still: true));
    expect(cover, findsNothing);
    expect(reveal.value, 1);
    await tester.tapAt(const Offset(400, 300));
    expect(taps, 1);
  });
}
