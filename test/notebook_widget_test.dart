import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/chat/ai_key_store.dart';
import 'package:luma/features/chat/providers/ai_client.dart';
import 'package:luma/features/notes/note_ai.dart';
import 'package:luma/features/notes/notebook/notebook_add_sources.dart';
import 'package:luma/features/notes/notebook/notebook_ai.dart';
import 'package:luma/features/notes/notebook/notebook_models.dart';
import 'package:luma/features/notes/notebook/notebook_page.dart';
import 'package:luma/features/notes/notebook/notebook_passages.dart';
import 'package:luma/features/notes/notebook/notebook_practice.dart';
import 'package:luma/features/notes/notebook/notebooks_repository.dart';
import 'package:luma/features/notes/notes_page.dart';
import 'package:luma/features/notes/notes_repository.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/settings/settings_controller.dart';
import 'package:luma/storage/storage_guard.dart';
import 'package:luma/sync/sync_service.dart';
import 'package:luma/theme/luma_theme.dart';

class _Keys implements AiKeyStore {
  @override
  Future<String?> readKey(String providerId) async => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Sync extends ChangeNotifier implements SyncService {
  @override
  bool get serverReady => true;
  @override
  String? get serverUrl => 'https://luma.example';
  @override
  String? get authToken => 'token';
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Client extends AiClient {
  _Client(this.reply);
  final String reply;

  @override
  Future<AiChatResult> chat({
    required String apiKey,
    required List<AiTurn> history,
    required String systemPrompt,
    required List<AiToolDefinition> tools,
    required AiToolExecutor executeTool,
    required AiToolMetadata metadataFor,
    AiTextProgress? onText,
    AiTextProgress? onCommentary,
  }) async => AiChatResult(text: reply);
}

class _NoScheduleStorageGuard extends StorageGuardService {
  @override
  void scheduleRefresh() {}
}

final _repo = NotebooksRepository.instance;

Future<NotebookAi> _ai(WidgetTester tester, String reply) async {
  final settings = (await tester.runAsync(SettingsController.load))!;
  settings.setAiProviderId('google');
  return NotebookAi(
    NoteAiService(
      settings: settings,
      syncService: _Sync(),
      keyStore: () async => _Keys(),
      clientOverride: _Client(reply),
    ),
  );
}

Future<void> _pump(WidgetTester tester, Size size, Widget child) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: LumaTheme.dark,
      localizationsDelegates: [
        ...L.localizationsDelegates,
        FlutterQuillLocalizations.delegate,
      ],
      supportedLocales: L.supportedLocales,
      home: Scaffold(body: child),
    ),
  );
  await tester.pump();
}

/// A notebook with two sources, the second longer than its pane.
Notebook _cells() {
  final notebook = _repo.create();
  _repo.addSources(notebook.id, [
    NotebookSource(
      id: '${notebook.id}-a',
      kind: NotebookSourceKind.text,
      title: 'Cells',
      text: 'Cells divide to grow.',
      addedAt: DateTime(2026),
    ),
    NotebookSource(
      id: '${notebook.id}-b',
      kind: NotebookSourceKind.web,
      title: 'Energy',
      text: [
        for (var i = 0; i < 60; i++)
          i == 45
              ? 'Mitochondria release energy. ${'They are small. ' * 20}'
              : 'Section $i. ${'Words about section $i. ' * 14}',
      ].join('\n\n'),
      url: 'https://example.org',
      addedAt: DateTime(2026),
    ),
  ]);
  return _repo.byId(notebook.id)!;
}

void main() {
  setUpAll(() => StorageGuardService.instance = _NoScheduleStorageGuard());
  setUp(() {
    for (final n in _repo.notebooks) {
      _repo.delete(n.id);
    }
  });

  testWidgets('New notebook opens one with the source picker', (tester) async {
    await _pump(tester, const Size(1280, 800), const NotesPage());
    await tester.tap(find.text('New notebook'));
    await tester.pumpAndSettle();
    expect(find.byType(NotebookPage), findsOneWidget);
    expect(find.byType(NotebookAddSourcesDialog), findsOneWidget);

    await tester.tap(find.text('Pasted text'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).last,
      'Cells divide to grow.',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.runAsync(() => Future<void>.delayed(Durations.short4));
    await tester.pumpAndSettle();
    expect(find.byType(NotebookAddSourcesDialog), findsNothing);
    final source = _repo.notebooks.single.sources.single;
    expect(source.title, 'Cells divide to grow.');

    await tester.tap(find.byTooltip('Back to notes'));
    await tester.pumpAndSettle();
    expect(find.text('Untitled notebook'), findsOneWidget);
    expect(find.textContaining('1 source'), findsOneWidget);
  });

  testWidgets('a notebook left empty is not kept', (tester) async {
    await _pump(tester, const Size(1280, 800), const NotesPage());
    await tester.tap(find.text('New notebook'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back to notes'));
    await tester.pumpAndSettle();
    expect(_repo.notebooks, isEmpty);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('New notebook'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Only a title');
    await tester.tap(find.byTooltip('Back to notes'));
    await tester.pumpAndSettle();
    expect(_repo.notebooks.single.title, 'Only a title');
  });

  testWidgets('an answer\'s reference opens the passage it rests on', (
    tester,
  ) async {
    final notebook = _cells();
    final passages = [
      for (final s in notebook.sources) ...NotebookPassage.split(s),
    ];
    final energy =
        passages.indexWhere((p) => p.text.contains('Mitochondria')) + 1;
    final ai = await _ai(
      tester,
      'Cells divide [1]. They need energy [$energy].',
    );
    await _pump(
      tester,
      const Size(1400, 800),
      NotebookPage(
        notebookId: notebook.id,
        repository: _repo,
        ai: ai,
        onClose: () {},
      ),
    );
    await tester.tap(find.text('What are the main points?'));
    await tester.runAsync(() => Future<void>.delayed(Durations.short4));
    await tester.pumpAndSettle();
    final answer = _repo.byId(notebook.id)!.messages.last;
    expect(answer.citations, hasLength(2));
    expect(answer.citations.last.quote, contains('Mitochondria'));

    await tester.tap(find.text('2'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final passage = find.textContaining('Mitochondria release energy');
    expect(passage, findsOneWidget);
    expect(tester.getTopLeft(passage).dy, lessThan(300));
  });

  testWidgets('the studio makes flashcards that turn over', (tester) async {
    final notebook = _cells();
    final ai = await _ai(
      tester,
      '[{"q":"What do cells do?","a":"They divide"},{"q":"Two","a":"B"}]',
    );
    await _pump(
      tester,
      const Size(1400, 800),
      NotebookPage(
        notebookId: notebook.id,
        repository: _repo,
        ai: ai,
        onClose: () {},
      ),
    );
    await tester.tap(find.byKey(const ValueKey('notebook-make-flashcards')));
    await tester.runAsync(() => Future<void>.delayed(Durations.short4));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Flashcards ·'));
    await tester.pumpAndSettle();
    expect(find.text('1 of 2'), findsOneWidget);
    await tester.tap(find.text('What do cells do?'));
    await tester.pumpAndSettle();
    expect(find.text('They divide'), findsOneWidget);
    await tester.tap(find.byTooltip('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Two'), findsOneWidget);
    expect(find.text('2 of 2'), findsOneWidget);
  });

  testWidgets('the quiz marks an answer and keeps score', (tester) async {
    await _pump(
      tester,
      const Size(480, 700),
      const NotebookQuizView(
        questions: [
          NotebookQuestion(
            question: 'One?',
            options: ['yes', 'no'],
            answer: 0,
            why: 'Because.',
          ),
          NotebookQuestion(question: 'Two?', options: ['a', 'b'], answer: 1),
        ],
      ),
    );
    await tester.tap(find.text('yes'));
    await tester.pumpAndSettle();
    expect(find.text('Right'), findsOneWidget);
    expect(find.text('Because.'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('a'));
    await tester.pumpAndSettle();
    expect(find.text('Not quite'), findsOneWidget);
    await tester.tap(find.text('See result'));
    await tester.pumpAndSettle();
    expect(find.text('1 of 2 right'), findsOneWidget);
  });

  testWidgets('saving an answer puts a note on the board', (tester) async {
    await tester.runAsync(
      () => NotesRepository.instance.importData(<Object?>[]),
    );
    final notebook = _cells();
    _repo.edit(
      notebook.id,
      (n) => n.copyWith(
        messages: const [
          NotebookMessage(fromUser: true, text: 'Q'),
          NotebookMessage(
            fromUser: false,
            text: 'They **divide** [1].',
            citations: [
              NotebookCitation(
                number: 1,
                sourceId: 'x',
                sourceTitle: 'Cells',
                start: 0,
                quote: 'Cells divide to grow.',
              ),
            ],
          ),
        ],
      ),
    );
    final ai = await _ai(tester, '');
    await _pump(
      tester,
      const Size(1400, 800),
      NotebookPage(
        notebookId: notebook.id,
        repository: _repo,
        ai: ai,
        onClose: () {},
      ),
    );
    await tester.tap(find.byTooltip('Save as note'));
    await tester.pump();
    expect(
      NotesRepository.instance.notes.single.content,
      'They divide.\n\nSources\n- Cells',
    );
    await tester.pumpAndSettle();

    // Its source was removed since: the quote still shows.
    await tester.tap(find.text('1'));
    await tester.pumpAndSettle();
    expect(find.text('Cells divide to grow.'), findsOneWidget);
    expect(
      find.text('This source is no longer in the notebook.'),
      findsOneWidget,
    );
  });

  testWidgets('works at phone width, one pane at a time', (tester) async {
    final notebook = _cells();
    final ai = await _ai(tester, 'x');
    await _pump(
      tester,
      const Size(360, 700),
      NotebookPage(
        notebookId: notebook.id,
        repository: _repo,
        ai: ai,
        onClose: () {},
      ),
    );
    expect(find.text('Create overview'), findsOneWidget);
    for (final pane in ['Sources', 'Studio', 'Chat']) {
      await tester.tap(find.text(pane).first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: pane);
    }
    await _pump(tester, const Size(360, 700), const NotesPage());
    expect(find.byTooltip('New notebook'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
