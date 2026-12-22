import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/chat/chat_turn_activity.dart';
import 'package:luma/features/chat/data/chat_repository.dart';
import 'package:luma/features/chat/live/live_agenda.dart';
import 'package:luma/features/chat/live/live_assistant_view.dart';
import 'package:luma/features/chat/live/live_moon.dart';
import 'package:luma/features/chat/live/reply_speaker.dart';
import 'package:luma/features/chat/live/silence_detector.dart';
import 'package:luma/features/chat/voice/voice_input.dart';
import 'package:luma/features/plugins/installed/calendar/calendar_repository.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

class _Recorder implements VoiceRecorder {
  final levels = StreamController<double>.broadcast();
  bool allowed = true;
  int cancelled = 0;

  @override
  Future<bool> start() async => allowed;

  @override
  Future<VoiceClip?> stop() async => VoiceClip(Uint8List(4));

  @override
  Future<void> cancel() async => cancelled++;

  @override
  Stream<double> get level => levels.stream;

  @override
  void dispose() {}
}

class _Speaker implements ReplySpeaker {
  final said = <(String, String)>[];

  @override
  bool get available => true;

  @override
  final ValueNotifier<bool> speaking = ValueNotifier(false);

  @override
  void speak(String text, {required String language}) {
    said.add((text, language));
    speaking.value = true;
  }

  @override
  void stop() => speaking.value = false;

  @override
  void dispose() => speaking.dispose();
}

EventRecord _event(String title, DateTime start, {bool allDay = false}) =>
    EventRecord(
      id: title.hashCode,
      title: title,
      description: null,
      location: null,
      start: start,
      end: start.add(const Duration(hours: 1)),
      allDay: allDay,
      color: 0xFF57D9A3,
      recurrence: Recurrence.none,
      recurrenceEnd: null,
      reminderMinutes: null,
      createdAt: start,
    );

ChatMessageRecord _message(int id, String role, String text) =>
    ChatMessageRecord(
      id: id,
      conversationId: 1,
      role: role,
      content: text,
      createdAt: DateTime(2026),
    );

void main() {
  group('SilenceDetector', () {
    SilenceVerdict run(List<double> levels) {
      final detector = SilenceDetector();
      var verdict = SilenceVerdict.keepListening;
      for (final (i, level) in levels.indexed) {
        verdict = detector.add(level, Duration(milliseconds: 120 * (i + 1)));
        if (verdict != SilenceVerdict.keepListening) break;
      }
      return verdict;
    }

    test('ends after a pause, not between words', () {
      expect(
        run([
          0.1, ...List.filled(8, 0.6), ...List.filled(8, 0.1), 0.6, 0.1, //
        ]),
        SilenceVerdict.keepListening,
      );
      expect(
        run([0.1, ...List.filled(8, 0.6), ...List.filled(20, 0.1)]),
        SilenceVerdict.finished,
      );
    });

    test('a noisy room does not count as talking', () {
      expect(
        run([for (var i = 0; i < 80; i++) 0.4 + (i.isEven ? 0.03 : 0)]),
        SilenceVerdict.nothingSaid,
      );
    });
  });

  test('spokenText leaves out what nobody wants to hear', () {
    expect(
      spokenText(
        '## Plan\n\n- **Buy** milk\n- See [the wiki](https://a.b/c)\n\n'
        '```dart\nvoid main() {}\n```\nDone at https://x.y now',
      ),
      'Plan. Buy milk. See the wiki. Done at now',
    );
    final long = 'This is one sentence. ' * 60;
    final spoken = spokenText(long);
    expect(spoken.length, lessThanOrEqualTo(700));
    expect(spoken, endsWith('sentence.'));
  });

  test('moonAge matches known moons', () {
    expect(
      moonAge(DateTime.utc(2024, 4, 8, 18)),
      anyOf(lessThan(.03), greaterThan(.97)),
    );
    expect(moonAge(DateTime.utc(2025, 3, 14, 7)), closeTo(0.5, 0.03));
  });

  group('LiveAssistantView', () {
    late _Recorder recorder;
    late _Speaker speaker;
    late StreamController<List<ChatMessageRecord>> messages;
    late ValueNotifier<({bool thinking, bool speaks})> state;
    late ValueNotifier<String> draft;
    late ValueNotifier<List<ChatTurnActivity>> activity;
    late List<String> sent;
    late DateTime now;
    var transcript = '';

    setUp(() {
      recorder = _Recorder();
      speaker = _Speaker();
      messages = StreamController.broadcast();
      state = ValueNotifier((thinking: false, speaks: true));
      draft = ValueNotifier('');
      activity = ValueNotifier(const []);
      sent = [];
      now = DateTime(2026, 12, 15, 13);
      transcript = 'What is on today?';
    });

    Future<void> pump(
      WidgetTester tester, {
      bool voice = true,
      List<EventRecord> events = const [],
      Size size = const Size(1000, 800),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final stream = messages.stream;
      final calendar = Stream.value(events).asBroadcastStream();
      final input = VoiceInput(
        recorder: recorder,
        transcribe: (_) async => transcript,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: LumaTheme.dark,
          localizationsDelegates: L.localizationsDelegates,
          supportedLocales: L.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(disableAnimations: true, alwaysUse24HourFormat: true),
            child: child!,
          ),
          home: Scaffold(
            body: ValueListenableBuilder(
              valueListenable: state,
              builder: (context, value, _) => LiveAssistantView(
                name: 'Ayden',
                messages: stream,
                events: calendar,
                thinking: value.thinking,
                busy: value.thinking,
                draft: draft,
                turnActivity: activity,
                voice: voice ? input : null,
                speaker: speaker,
                speakReplies: value.speaks,
                onSpeakRepliesChanged: (on) =>
                    state.value = (thinking: value.thinking, speaks: on),
                language: 'nl',
                onSend: sent.add,
                onNew: () {},
                onOpenChat: () {},
                onOpenQrPlugin: () {},
                clock: () => now,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    LiveMood mood(WidgetTester tester) =>
        tester.widget<LiveMoon>(find.byType(LiveMoon)).mood;

    testWidgets('says what is next today', (tester) async {
      await pump(
        tester,
        events: [
          _event('Breakfast', DateTime(2026, 12, 15, 8)),
          _event('Dentist', DateTime(2026, 12, 15, 14, 30)),
          _event('Training', DateTime(2026, 12, 15, 19)),
          _event('Tomorrow', DateTime(2026, 12, 16, 9)),
        ],
      );
      expect(
        find.text('Next up is Dentist at 14:30, then 1 more today.'),
        findsOneWidget,
      );
      final agenda = tester.widget<LiveMoon>(find.byType(LiveMoon)).agenda;
      expect(agenda.today.map((e) => e.title), [
        'Breakfast',
        'Dentist',
        'Training',
      ]);
    });

    testWidgets('opens with its question, which can be put off', (tester) async {
      final taps = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: LumaTheme.dark,
          localizationsDelegates: L.localizationsDelegates,
          supportedLocales: L.supportedLocales,
          home: Scaffold(
            body: LiveAssistantView(
              name: 'Sam',
              messages: null,
              events: null,
              thinking: false,
              busy: false,
              draft: ValueNotifier(''),
              turnActivity: ValueNotifier(const []),
              voice: null,
              speaker: speaker,
              speakReplies: false,
              onSpeakRepliesChanged: (_) {},
              language: 'en',
              opener: 'What are you looking forward to?',
              onSkipOpener: () => taps.add('skip'),
              onNotNow: () => taps.add('later'),
              privacy: 'Encrypted on this device.',
              onSend: sent.add,
              onNew: () {},
              onOpenChat: () {},
              onOpenQrPlugin: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('What are you looking forward to?'), findsOneWidget);
      expect(find.textContaining('calendar this week'), findsNothing);
      await tester.tap(find.text('Ask me something else'));
      await tester.tap(find.text('Not now'));
      expect(taps, ['skip', 'later']);

      await tester.ensureVisible(find.text('Private conversation'));
      await tester.tap(find.text('Private conversation'));
      await tester.pumpAndSettle();
      expect(find.text('Encrypted on this device.'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'The holidays');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      expect(sent, ['The holidays']);
    });

    testWidgets('sends what was said once the talking stops', (tester) async {
      await pump(tester);
      await tester.tap(find.byType(LiveMoon));
      await tester.pumpAndSettle();
      expect(mood(tester), LiveMood.listening);
      expect(find.text('Listening…'), findsOneWidget);

      for (final level in [0.1, 0.7, 0.7]) {
        now = now.add(const Duration(milliseconds: 120));
        recorder.levels.add(level);
        await tester.pump();
      }
      expect(sent, isEmpty);
      now = now.add(SilenceDetector.pause);
      recorder.levels.add(0.1);
      await tester.pumpAndSettle();
      expect(sent, ['What is on today?']);
      expect(mood(tester), LiveMood.idle);
    });

    testWidgets('gives up on silence, refusal and Escape', (tester) async {
      await pump(tester);
      await tester.tap(find.byType(LiveMoon));
      await tester.pumpAndSettle();
      now = now.add(SilenceDetector.patience);
      recorder.levels.add(0.05);
      await tester.pumpAndSettle();
      expect(recorder.cancelled, 1);
      expect(find.textContaining("Didn't catch anything"), findsOneWidget);

      await tester.tap(find.byType(LiveMoon));
      await tester.pumpAndSettle();
      expect(mood(tester), LiveMood.listening);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(mood(tester), LiveMood.idle);
      expect(recorder.cancelled, 2);

      recorder.allowed = false;
      await tester.tap(find.byType(LiveMoon));
      await tester.pumpAndSettle();
      expect(find.textContaining('microphone access'), findsOneWidget);
      expect(sent, isEmpty);
    });

    testWidgets('reads only a reply that arrives while open', (tester) async {
      await pump(tester);
      final earlier = [
        _message(1, 'user', 'Hi'),
        _message(2, 'assistant', 'Old'),
      ];
      messages.add(earlier);
      await tester.pumpAndSettle();
      expect(speaker.said, isEmpty);

      state.value = (thinking: true, speaks: true);
      messages.add([...earlier, _message(3, 'user', 'And now?')]);
      await tester.pumpAndSettle();
      expect(mood(tester), LiveMood.thinking);
      expect(find.text('Old'), findsNothing);
      activity.value = const [
        ChatToolActivity('web_search', ChatToolState.running, detail: 'news'),
      ];
      await tester.pump();
      expect(find.textContaining('· news'), findsOneWidget);

      messages.add([
        ...earlier,
        _message(3, 'user', 'And now?'),
        _message(4, 'assistant', 'All **done**.'),
      ]);
      await tester.pump();
      state.value = (thinking: false, speaks: true);
      await tester.pumpAndSettle();
      expect(speaker.said, [('All done.', 'nl')]);
      expect(mood(tester), LiveMood.speaking);

      await tester.tap(find.byType(LiveMoon));
      await tester.pumpAndSettle();
      expect(speaker.speaking.value, isFalse);
      expect(mood(tester), LiveMood.idle);
    });

    testWidgets('stays quiet when muted or when the turn failed', (
      tester,
    ) async {
      await pump(tester);
      state.value = (thinking: true, speaks: false);
      await tester.pump();
      state.value = (thinking: false, speaks: false);
      messages.add([_message(1, 'user', 'Hi'), _message(2, 'assistant', 'Yo')]);
      await tester.pumpAndSettle();
      state.value = (thinking: true, speaks: true);
      await tester.pump();
      messages.add([_message(3, 'user', 'Hi'), _message(4, 'error', 'Oops')]);
      await tester.pump();
      state.value = (thinking: false, speaks: true);
      await tester.pumpAndSettle();
      expect(speaker.said, isEmpty);
    });

    testWidgets('typing works without a microphone, down to a phone', (
      tester,
    ) async {
      await pump(tester, voice: false, size: const Size(320, 560));
      expect(tester.takeException(), isNull);
      await tester.enterText(find.byType(TextField), 'Plan my day');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      expect(sent, ['Plan my day']);
      messages.add([
        _message(1, 'user', 'Plan my day'),
        _message(2, 'assistant', 'Sure. ' * 200),
      ]);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('the moon only keeps drawing while it is on screen', (
    tester,
  ) async {
    Widget moon({required bool shown, LiveMood mood = LiveMood.idle}) =>
        MaterialApp(
          theme: LumaTheme.dark,
          home: TickerMode(
            enabled: shown,
            child: LiveMoon(
              size: 200,
              mood: mood,
              agenda: LiveAgenda(DateTime(2026, 12, 15, 13), const []),
            ),
          ),
        );
    await tester.pumpWidget(moon(shown: true));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(moon(shown: true, mood: LiveMood.thinking));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpWidget(moon(shown: false, mood: LiveMood.thinking));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.hasRunningAnimations, isFalse);
  });
}
