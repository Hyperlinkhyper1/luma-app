import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/notes/note_document.dart';
import 'package:luma/features/notes/note_editor.dart';
import 'package:luma/features/notes/notes_page.dart';
import 'package:luma/features/notes/notes_repository.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

Widget _app(Size size) => MediaQuery(
  data: MediaQueryData(size: size),
  child: MaterialApp(
    theme: LumaTheme.dark,
    localizationsDelegates: [
      ...L.localizationsDelegates,
      FlutterQuillLocalizations.delegate,
    ],
    supportedLocales: L.supportedLocales,
    home: const Scaffold(body: NotesPage()),
  ),
);

void main() {
  setUp(() async {
    await NotesRepository.instance.importData(<Object?>[]);
  });

  testWidgets('composer creates a card on close', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(const Size(1280, 800)));

    expect(find.text('Notes you add appear here'), findsOneWidget);

    await tester.tap(find.text('Take a note…'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'Groceries');
    await tester.enterText(find.byType(TextField).at(1), '[ ] milk\n[x] eggs');
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    expect(NotesRepository.instance.notes, hasLength(1));
    expect(find.text('Groceries'), findsOneWidget);
    expect(find.text('milk'), findsOneWidget);
    expect(find.byIcon(Icons.check_box_rounded), findsOneWidget);
  });

  testWidgets('many notes lay out without overflow at phone width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(380, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(
      () => NotesRepository.instance.importData([
        for (var i = 0; i < 12; i++)
          Note(
            id: '$i',
            title: i.isEven ? 'Note $i' : '',
            content: List.filled(i + 1, 'line $i').join('\n'),
            updatedAt: DateTime(2026, 1, i + 1),
          ).toJson(),
      ]),
    );
    await tester.pumpWidget(_app(const Size(380, 800)));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Note 10'), findsOneWidget);

    await tester.tap(find.text('Note 10'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(NoteEditor), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('opening a note shows the document editor with real checkboxes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(
      () => NotesRepository.instance.importData([
        Note(
          id: 'list',
          title: 'Skins',
          content: '[ ] R8 - Crazy 8\n[ ] Mac-10 - Light Box\nsome text',
          updatedAt: DateTime(2026, 1, 1),
        ).toJson(),
      ]),
    );
    await tester.pumpWidget(_app(const Size(1280, 800)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Skins'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(NoteEditor), findsOneWidget);
    expect(find.byType(QuillCheckboxPoint), findsNWidgets(2));
    expect(find.textContaining('[ ]'), findsNothing);
    expect(tester.takeException(), isNull);

    final controller = tester
        .widget<QuillEditor>(find.byType(QuillEditor))
        .controller;
    final start = controller.document.toPlainText().indexOf('some text');
    controller.updateSelection(
      TextSelection(baseOffset: start, extentOffset: start + 9),
      ChangeSource.local,
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Bold (Ctrl+B)'));
    await tester.pump();
    await tester.tap(find.byType(QuillCheckboxPoint).first);
    await tester.pump();

    await tester.tap(find.byTooltip('Back to notes'));
    await tester.pumpAndSettle();

    expect(find.byType(NoteEditor), findsNothing);
    final saved = NotesRepository.instance.notes.single;
    expect(
      saved.content,
      '[x] R8 - Crazy 8\n[ ] Mac-10 - Light Box\nsome text',
    );
    final lines = NoteDocument.parse(saved.rich!);
    expect(lines[2].spans.single.attributes, {'bold': true});

    await tester.tap(find.byIcon(Icons.check_box_outline_blank_rounded).first);
    await tester.pumpAndSettle();
    final toggled = NotesRepository.instance.notes.single;
    expect(toggled.content, startsWith('[x] R8 - Crazy 8\n[x] Mac-10'));
    expect(
      NoteDocument.parse(toggled.rich!)[2].spans.single.attributes,
      {'bold': true},
    );
  });

  testWidgets('the ribbon turns a line into a heading', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(
      () => NotesRepository.instance.importData([
        Note(
          id: 'doc',
          title: 'Doc',
          content: 'Intro\nbody',
          updatedAt: DateTime(2026, 1, 1),
        ).toJson(),
      ]),
    );
    await tester.pumpWidget(_app(const Size(1280, 800)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Doc'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final controller = tester
        .widget<QuillEditor>(find.byType(QuillEditor))
        .controller;
    controller.updateSelection(
      const TextSelection.collapsed(offset: 2),
      ChangeSource.local,
    );
    await tester.pump();
    await tester.tap(find.text('Normal text'));
    await tester.pump();
    await tester.tap(find.text('Heading 1').last);
    await tester.pump();
    await tester.pump();
    expect(find.text('Heading 1'), findsOneWidget);

    await tester.tap(find.byTooltip('Back to notes'));
    await tester.pumpAndSettle();
    final lines = NoteDocument.parse(NotesRepository.instance.notes.single.rich!);
    expect(lines.first.header, 1);
    expect(lines.last.header, 0);
    expect(NotesRepository.instance.notes.single.content, 'Intro\nbody');
  });
}
