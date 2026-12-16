import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/chat/agent/island/island_protocol.dart';
import 'package:luma/features/chat/agent/island/island_view.dart';
import 'package:luma/features/chat/live/live_moon.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

class _Actions implements IslandActions {
  final log = <String>[];
  @override
  void ask(String text, {required bool look}) =>
      log.add('ask $text${look ? ' +screen' : ''}');
  @override
  void talk() => log.add('talk');
  @override
  void watch() => log.add('watch');
  @override
  void snooze() => log.add('snooze');
  @override
  void openLuma() => log.add('luma');
  @override
  void openChat() => log.add('chat');
  @override
  void startOver() => log.add('new');
  @override
  void dismissNotice() => log.add('dismiss');
}

void main() {
  final t = lookupL(const Locale('en'));
  late _Actions actions;
  late Size size;

  Future<void> show(
    WidgetTester tester,
    IslandState state, {
    Locale locale = const Locale('en'),
  }) async {
    tester.view.physicalSize = kIslandWindowSize;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: LumaTheme.dark,
        locale: locale,
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        home: IslandView(
          state: state,
          level: const AlwaysStoppedAnimation(0),
          actions: actions,
          onSize: (value) => size = value,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
  }

  setUp(() => actions = _Actions());

  const watching = IslandState(
    canLook: true,
    canTalk: true,
    eye: IslandEye.watching,
    status: 'Watching Chrome',
  );

  testWidgets('a pill that opens, asks and folds up again', (tester) async {
    await show(tester, watching);
    expect(size, const Size(132, 34));
    expect(find.byType(TextField), findsNothing);
    expect(find.byIcon(Icons.visibility_rounded), findsOneWidget);

    await tester.tap(find.bySemanticsLabel(RegExp(t.islandOpen)));
    await tester.pumpAndSettle();
    expect(size.width, 440);
    expect(size.height, lessThan(kIslandWindowSize.height - kIslandTop));

    await tester.enterText(find.byType(TextField), 'Is this right?');
    await tester.pump();
    await tester.tap(find.byTooltip(t.liveSend));
    expect(actions.log.removeLast(), 'ask Is this right? +screen');

    await tester.tap(find.byTooltip(t.islandScreenGoes));
    await tester.enterText(find.byType(TextField), 'Just asking');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    expect(actions.log.removeLast(), 'ask Just asking');

    await tester.tap(find.text(t.islandAskSummarise));
    expect(actions.log.removeLast(), 'ask ${t.islandAskSummarise} +screen');

    for (final (label, action) in [
      (t.islandTalk, 'talk'),
      (t.islandWatching, 'watch'),
      (t.islandSnooze, 'snooze'),
      (t.islandChat, 'chat'),
      ('luma', 'luma'),
      (t.islandLook, 'ask ${t.islandAskScreen} +screen'),
    ]) {
      await tester.tap(find.bySemanticsLabel(label));
      expect(actions.log.removeLast(), action);
    }

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('an update peeks out, then folds away but stays marked', (
    tester,
  ) async {
    await show(tester, watching);
    await show(
      tester,
      const IslandState(
        notice: IslandNotice(id: '1', title: 'Dentist', text: 'In 9 minutes.'),
      ),
    );
    expect(find.text('In 9 minutes.'), findsOneWidget);
    expect(size.height, lessThan(120));
    expect(find.byType(TextField), findsNothing, reason: 'takes no focus');

    await tester.pump(const Duration(seconds: 15));
    await tester.pumpAndSettle();
    expect(find.text('In 9 minutes.'), findsNothing);

    await tester.tap(find.bySemanticsLabel(RegExp(t.islandOpen)));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(t.commonClose));
    expect(actions.log, ['dismiss']);
  });

  testWidgets('without a screen or microphone only asking is left', (
    tester,
  ) async {
    await show(tester, const IslandState(status: 'Always on'));
    await tester.tap(find.bySemanticsLabel(RegExp(t.islandOpen)));
    await tester.pumpAndSettle();
    expect(find.text(t.islandLook), findsNothing);
    expect(find.text(t.islandTalk), findsNothing);
    await tester.tap(find.text(t.liveTryCalendar));
    expect(actions.log, ['ask ${t.liveTryCalendar}']);
  });

  for (final locale in L.supportedLocales) {
    testWidgets('the fullest panel fits its window in $locale', (tester) async {
      final state = IslandState(
        locale: locale.languageCode,
        canLook: true,
        canTalk: true,
        eye: IslandEye.watching,
        status: 'x' * 200,
        question: 'q ' * 100,
        reply: 'A long answer. ' * 80,
        notice: IslandNotice(id: '1', title: 'T' * 90, text: 'word ' * 80),
        suggestions: ['s' * 80, 's' * 80],
      );
      await show(tester, state, locale: locale);
      await tester.tap(find.textContaining('word '));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      expect(size.height, lessThan(kIslandWindowSize.height - kIslandTop));
    });
  }

  test('its state survives the trip between windows', () {
    const state = IslandState(
      visible: false,
      mood: LiveMood.thinking,
      eye: IslandEye.paused,
      canLook: true,
      question: 'q',
      draft: 'd',
      notice: IslandNotice(id: 'n', text: 'x'),
      suggestions: ['s'],
    );
    final json = jsonEncode(state.toJson());
    expect(
      jsonEncode(
        IslandState.fromJson(
          jsonDecode(json) as Map<String, dynamic>,
        ).toJson(),
      ),
      json,
    );
  });
}
