import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/chat/voice/voice_input.dart';
import 'package:luma/features/chat/widgets/chat_input_bar.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

class _FakeRecorder implements VoiceRecorder {
  bool allow = true;
  bool recording = false;
  int cancels = 0;
  final levels = StreamController<double>.broadcast();

  @override
  Future<bool> start() async {
    if (!allow) return false;
    recording = true;
    return true;
  }

  @override
  Future<VoiceClip?> stop() async {
    recording = false;
    return VoiceClip(Uint8List.fromList(List.filled(64, 1)));
  }

  @override
  Future<void> cancel() async {
    recording = false;
    cancels++;
  }

  @override
  Stream<double> get level => levels.stream;

  @override
  void dispose() => levels.close();
}

void main() {
  late _FakeRecorder recorder;
  late TextEditingController text;
  late List<String> sent;
  late Completer<String> transcript;

  setUp(() {
    recorder = _FakeRecorder();
    text = TextEditingController();
    sent = [];
  });

  tearDown(() {
    recorder.dispose();
    text.dispose();
  });

  Widget host({bool voice = true, bool toolbarInside = false}) {
    // Made here, inside the test's fake-async zone: one made in setUp
    // completes in a zone pump() never drains.
    transcript = Completer<String>();
    return MaterialApp(
      theme: LumaTheme.dark,
      localizationsDelegates: L.localizationsDelegates,
      supportedLocales: L.supportedLocales,
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: ChatInputBar(
            onSend: sent.add,
            sending: false,
            enabled: true,
            caption: '',
            modelSelector: const SizedBox(),
            controller: text,
            toolbarInside: toolbarInside,
            voiceInput: voice
                ? VoiceInput(
                    recorder: recorder,
                    transcribe: (_) => transcript.future,
                  )
                : null,
          ),
        ),
      ),
    );
  }

  final mic = find.byIcon(Icons.mic_rounded);
  final stop = find.byIcon(Icons.stop_rounded);
  final send = find.byIcon(Icons.arrow_upward_rounded);

  for (final inside in [false, true]) {
    testWidgets('records, transcribes and fills the field '
        '(toolbarInside: $inside)', (tester) async {
      await tester.pumpWidget(host(toolbarInside: inside));
      expect(mic, findsOneWidget);
      expect(send, findsNothing);

      await tester.tap(mic);
      await tester.pump();
      expect(recorder.recording, isTrue);
      expect(stop, findsOneWidget);
      expect(find.byKey(const ValueKey('voice-cancel')), findsOneWidget);
      expect(find.textContaining('0:00'), findsOneWidget);

      await tester.tap(stop);
      await tester.pump();
      expect(recorder.recording, isFalse);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      transcript.complete('hello there');
      await tester.pump();
      await tester.pump();
      expect(text.text, 'hello there');
      expect(send, findsOneWidget);
      expect(mic, findsNothing);
      expect(sent, isEmpty);
    });
  }

  testWidgets('a transcript joins what is already typed with a space', (
    tester,
  ) async {
    await tester.pumpWidget(host());
    await tester.tap(mic);
    await tester.pump();
    text.value = const TextEditingValue(
      text: 'so',
      selection: TextSelection.collapsed(offset: 2),
    );
    await tester.pump();
    expect(stop, findsOneWidget);
    await tester.tap(stop);
    transcript.complete('yes');
    await tester.pump();
    await tester.pump();
    expect(text.text, 'so yes');
  });

  testWidgets('discarding throws the recording away', (tester) async {
    await tester.pumpWidget(host());
    await tester.tap(mic);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('voice-cancel')));
    await tester.pump();
    expect(recorder.cancels, 1);
    expect(mic, findsOneWidget);
    expect(text.text, isEmpty);
  });

  testWidgets('a refused microphone says so and stays idle', (tester) async {
    recorder.allow = false;
    await tester.pumpWidget(host());
    await tester.tap(mic);
    await tester.pump();
    await tester.pump();
    expect(mic, findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('a failed transcription shows its message', (tester) async {
    await tester.pumpWidget(host());
    await tester.tap(mic);
    await tester.pump();
    await tester.tap(stop);
    transcript.completeError(const VoiceInputException('server busy'));
    await tester.pump();
    await tester.pump();
    expect(find.text('server busy'), findsOneWidget);
    expect(mic, findsOneWidget);
  });

  testWidgets('without voice input the empty field keeps a disabled send', (
    tester,
  ) async {
    await tester.pumpWidget(host(voice: false));
    expect(mic, findsNothing);
    expect(send, findsOneWidget);
  });
}
