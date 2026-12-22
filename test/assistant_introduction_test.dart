import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/chat/assistant_introduction.dart';
import 'package:luma/features/chat/data/chat_database.dart';
import 'package:luma/features/chat/data/chat_repository.dart';
import 'package:luma/features/chat/memory/assistant_memory_repository.dart';
import 'package:luma/features/chat/widgets/assistant_introduction_dialog.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

import 'test_vault.dart';

const _reply = '''
```json
[
  {"question":"How detailed should my replies be?","options":["Concise","Detailed","It depends"]},
  {"question":"What are you working on?","options":[]},
  {"question":"Which kind of help do you use most?","options":["Writing","Planning","Learning"]},
  {"question":"What do you enjoy learning about?","options":[]}
]
```
''';

void main() {
  test('the interview requires a mix of choice and free-text questions', () {
    final questions = AssistantIntroductionQuestion.parse(_reply);
    expect(questions.map((question) => question.options.length), [3, 0, 3, 0]);
    expect(
      () => AssistantIntroductionQuestion.parse(
        _reply.replaceFirst('["Concise","Detailed","It depends"]', '[]'),
      ),
      throwsFormatException,
    );
  });

  test(
    'only sent user messages count toward the interview threshold',
    () async {
      final db = ChatDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repository = ChatRepository(db);
      final usage = StreamIterator(repository.watchHasFewerUserMessages(5));
      addTearDown(usage.cancel);
      expect(await usage.moveNext(), isTrue);
      expect(usage.current, isTrue);

      final id = await repository.createConversation();
      final next = usage.moveNext();
      for (var i = 0; i < 4; i++) {
        await repository.addMessage(id, 'user', 'Hello');
        await repository.addMessage(id, 'assistant', 'Hi');
      }
      expect(await repository.watchHasFewerUserMessages(5).first, isTrue);
      await repository.addMessage(id, 'user', 'One more question');
      expect(await next, isTrue);
      expect(usage.current, isFalse);
    },
  );

  testWidgets('saves chosen and written answers before moving on', (
    tester,
  ) async {
    final directory = Directory.systemTemp.createTempSync('luma_intro_test_');
    Future<AssistantMemoryRepository> openMemory() async {
      final memory = AssistantMemoryRepository(
        vault: testVault(),
        supportDirectoryProvider: () async => directory,
      );
      await memory.ready;
      return memory;
    }

    final memory = (await tester.runAsync(openMemory))!;
    addTearDown(() async {
      memory.dispose();
      await directory.delete(recursive: true);
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: LumaTheme.dark,
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        home: AssistantIntroductionDialog(
          loadQuestions: () async =>
              AssistantIntroductionQuestion.parse(_reply),
          memory: memory,
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> saveAnswer() async {
      await tester.runAsync(() async {
        final saved = Completer<void>();
        void onSave() => saved.complete();
        memory.addListener(onSave);
        try {
          await tester.tap(find.text('Save answer'));
          await saved.future.timeout(const Duration(seconds: 5));
        } finally {
          memory.removeListener(onSave);
        }
      });
      await tester.pumpAndSettle();
    }

    await tester.tap(find.text('Concise'));
    await tester.pump();
    final blockedFile = Directory(
      '${directory.path}${Platform.pathSeparator}luma_assistant_memory.json.tmp',
    )..createSync();
    await tester.runAsync(() async {
      await tester.tap(find.text('Save answer'));
      // Wait behind the failed UI save in the repository's write queue.
      await expectLater(
        memory.remember(
          section: MemorySection.you,
          title: 'Probe',
          fact: 'The write should fail',
        ),
        throwsA(isA<FileSystemException>()),
      );
    });
    await tester.pumpAndSettle();
    expect(
      find.text('Luma couldn’t save your answer. Try again.'),
      findsOneWidget,
    );
    expect(find.text('How detailed should my replies be?'), findsOneWidget);
    expect(memory.entries, isEmpty);
    blockedFile.deleteSync();

    await saveAnswer();
    expect(find.text('What are you working on?'), findsOneWidget);
    expect(
      memory.entries.single.body,
      'How detailed should my replies be? Concise',
    );

    await tester.enterText(find.byType(TextField), 'A Flutter app');
    await tester.pump();
    await saveAnswer();
    expect(find.text('Which kind of help do you use most?'), findsOneWidget);

    final reloaded = (await tester.runAsync(openMemory))!;
    addTearDown(reloaded.dispose);
    expect(reloaded.entries.single.section, MemorySection.you);
    expect(
      reloaded.entries.single.body,
      'How detailed should my replies be? Concise\n'
      'What are you working on? A Flutter app',
    );
  });
}
