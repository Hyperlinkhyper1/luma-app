import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
    expect(NoteDocument.parse(toggled.rich!)[2].spans.single.attributes, {
      'bold': true,
    });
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
    final lines = NoteDocument.parse(
      NotesRepository.instance.notes.single.rich!,
    );
    expect(lines.first.header, 1);
    expect(lines.last.header, 0);
    expect(NotesRepository.instance.notes.single.content, 'Intro\nbody');
  });
  Future<QuillController> openNote(
    WidgetTester tester,
    String title,
    String content,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(
      () => NotesRepository.instance.importData([
        Note(
          id: title,
          title: title,
          content: content,
          updatedAt: DateTime(2026, 1, 1),
        ).toJson(),
      ]),
    );
    await tester.pumpWidget(_app(const Size(1280, 800)));
    await tester.pumpAndSettle();
    await tester.tap(find.text(title));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    return tester.widget<QuillEditor>(find.byType(QuillEditor)).controller;
  }

  testWidgets('the View tab puts the text on a white page', (tester) async {
    await openNote(tester, 'Paper', 'hello');
    Color? ink() => tester
        .widget<QuillEditor>(find.byType(QuillEditor))
        .config
        .customStyles
        ?.paragraph
        ?.style
        .color;
    final themeInk = ink();

    await tester.tap(find.text('View'));
    await tester.pump();
    await tester.tap(find.text('White'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(ink(), const Color(0xFF1F1F23));
    expect(ink(), isNot(themeInk));
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is DecoratedBox &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).color == const Color(0xFFFFFFFF) &&
            (w.decoration as BoxDecoration).boxShadow != null,
      ),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('Zoom in').first);
    await tester.pump();
    expect(find.text('110%'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('find and replace swaps every match', (tester) async {
    await openNote(tester, 'Search me', 'alpha beta Alpha\nalpha');

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    await tester.pump();
    await tester.enterText(find.widgetWithText(TextField, 'Find'), 'alpha');
    await tester.pump();
    expect(find.text('1 of 3'), findsOneWidget);

    await tester.tap(find.text('Aa'));
    await tester.pump();
    expect(find.text('1 of 2'), findsOneWidget);

    await tester.tap(find.byTooltip('Show replace'));
    await tester.pump();
    await tester.enterText(
      find.widgetWithText(TextField, 'Replace with'),
      'omega',
    );
    await tester.tap(find.text('Replace all'));
    await tester.pump();
    expect(find.text('2 replaced'), findsOneWidget);

    await tester.tap(find.byTooltip('Back to notes'));
    await tester.pumpAndSettle();
    expect(
      NotesRepository.instance.notes.single.content,
      'omega beta Alpha\nomega',
    );
  });

  testWidgets('Insert > Link turns the selection into a link', (tester) async {
    final controller = await openNote(tester, 'Links', 'see docs here');
    controller.updateSelection(
      const TextSelection(baseOffset: 4, extentOffset: 8),
      ChangeSource.local,
    );
    await tester.pump();

    await tester.tap(find.text('Insert'));
    await tester.pump();
    await tester.tap(find.text('Link'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Address'),
      'example.com/docs',
    );
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Back to notes'));
    await tester.pumpAndSettle();
    final note = NotesRepository.instance.notes.single;
    expect(note.content, 'see docs here');
    final spans = NoteDocument.parse(note.rich!).single.spans;
    final link = spans.firstWhere((s) => s.text == 'docs');
    expect(link.attributes['link'], 'https://example.com/docs');
  });

  test('typed link addresses are made safe', () {
    expect(normalizeNoteLink('example.com'), 'https://example.com');
    expect(normalizeNoteLink('http://a.b/c'), 'http://a.b/c');
    expect(normalizeNoteLink('me@example.com'), 'mailto:me@example.com');
    expect(normalizeNoteLink('javascript:alert(1)'), isNull);
    expect(normalizeNoteLink('file:///C:/x'), isNull);
    expect(normalizeNoteLink('   '), isNull);
  });
}
