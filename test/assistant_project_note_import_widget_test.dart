import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/chat/data/chat_database.dart';
import 'package:luma/features/chat/data/chat_repository.dart';
import 'package:luma/features/chat/widgets/assistant_projects_view.dart';
import 'package:luma/features/notes/notes_repository.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

void main() {
  testWidgets('a Notes plugin note can be copied into a project and edited', (
    tester,
  ) async {
    final db = ChatDatabase(NativeDatabase.memory());
    final repository = ChatRepository(db);
    final notes = NotesRepository.instance;
    addTearDown(db.close);
    addTearDown(() => notes.importData(<Object?>[]));
    tester.view.physicalSize = const Size(380, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    late int projectId;
    const sourceTitle = 'Launch checklist';
    const sourceBody = 'Review the budget\nConfirm dates';
    await tester.runAsync(() async {
      await notes.importData(<Object?>[]);
      projectId = await repository.createProject('Launch project');
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: LumaTheme.dark,
        locale: const Locale('en'),
        localizationsDelegates: L.localizationsDelegates,
        supportedLocales: L.supportedLocales,
        home: Scaffold(
          body: AssistantProjectsView(
            repository: repository,
            projectId: projectId,
            onOpenProject: (_) {},
            onOpenChat: (_) {},
            onNewChat: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final addFromNotes = find.text('Add from Notes');
    await tester.ensureVisible(addFromNotes);
    await tester.pumpAndSettle();
    await tester.tap(addFromNotes);
    await tester.pumpAndSettle();
    expect(find.text('There are no notes to add.'), findsOneWidget);

    await tester.runAsync(
      () => notes.importData([
        Note(
          id: 'older',
          title: 'Meeting notes',
          content: 'Send a recap',
          updatedAt: DateTime(2026, 1, 1),
        ).toJson(),
        Note(
          id: 'source',
          title: sourceTitle,
          content: sourceBody,
          updatedAt: DateTime(2026, 1, 2),
        ).toJson(),
        Note(
          id: 'blank',
          title: ' ',
          content: ' \n ',
          updatedAt: DateTime(2026, 1, 3),
        ).toJson(),
      ]),
    );
    await tester.pumpAndSettle();
    final source = find.text(sourceTitle);
    final older = find.text('Meeting notes');
    expect(find.text('Untitled note'), findsNothing);
    expect(tester.getTopLeft(source).dy, lessThan(tester.getTopLeft(older).dy));

    await tester.enterText(find.byType(TextField), 'budget');
    await tester.pumpAndSettle();
    expect(older, findsNothing);
    await tester.tap(source);
    await tester.pumpAndSettle();
    final titleField = find.widgetWithText(TextField, 'Title');
    final bodyField = find.widgetWithText(TextField, 'Note');
    expect(tester.widget<TextField>(titleField).controller!.text, sourceTitle);
    expect(tester.widget<TextField>(bodyField).controller!.text, sourceBody);

    const projectBody = 'Confirm dates';
    await tester.enterText(bodyField, projectBody);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final project = await tester.runAsync(
      () => repository.loadProject(projectId),
    );
    expect(project!.notes.single.title, sourceTitle);
    expect(project.notes.single.body, projectBody);
    expect(
      notes.notes.firstWhere((note) => note.id == 'source').content,
      sourceBody,
    );
    expect(addFromNotes, findsOneWidget);
    expect(find.text(projectBody), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
