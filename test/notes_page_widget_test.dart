import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/notes/note_document.dart';
import 'package:luma/features/notes/note_editor.dart';
import 'package:luma/features/notes/note_embeds.dart';
import 'package:luma/features/notes/note_page_setup.dart';
import 'package:luma/features/notes/notes_page.dart';
import 'package:luma/features/notes/notes_repository.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/storage/storage_guard.dart';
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

/// `create` schedules a real storage refresh, which reaches path_provider.
class _NoScheduleStorageGuard extends StorageGuardService {
  @override
  void scheduleRefresh() {}
}

void main() {
  setUpAll(() => StorageGuardService.instance = _NoScheduleStorageGuard());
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

  testWidgets('the board switches between grid, list and compact tiles', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(
      () => NotesRepository.instance.importData([
        for (var i = 0; i < 8; i++)
          Note(
            id: '$i',
            title: 'Note $i',
            content: List.filled(10, 'line $i').join('\n'),
            updatedAt: DateTime(2026, 1, i + 1),
          ).toJson(),
      ]),
    );
    await tester.pumpWidget(_app(const Size(1280, 800)));
    await tester.pumpAndSettle();

    double widthOf(String title) => tester
        .getSize(
          find
              .ancestor(
                of: find.text(title),
                matching: find.byType(AnimatedContainer),
              )
              .first,
        )
        .width;

    final gridWidth = widthOf('Note 0');
    expect(gridWidth, 240);

    await tester.tap(find.byKey(const ValueKey('notes-view-list')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(widthOf('Note 0'), greaterThan(gridWidth));
    expect(find.text('line 0'), findsNWidgets(6));

    await tester.tap(find.byKey(const ValueKey('notes-view-compact')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(widthOf('Note 0'), lessThan(gridWidth));
    expect(find.text('line 0'), findsNWidgets(4));

    await tester.tap(find.byKey(const ValueKey('notes-view-grid')));
    await tester.pumpAndSettle();
    expect(widthOf('Note 0'), gridWidth);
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

  testWidgets('Insert > Table adds a table that is typed into in place', (
    tester,
  ) async {
    await openNote(tester, 'Tables', 'intro');
    await tester.tap(find.text('Insert'));
    await tester.pump();
    await tester.tap(find.text('Table'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('note-table-size-2-3')));
    await tester.pumpAndSettle();

    final cells = find.descendant(
      of: find.byType(NoteTableBlock),
      matching: find.byType(TextField),
    );
    expect(cells, findsNWidgets(6));
    FocusNode node(int i) => tester.widget<TextField>(cells.at(i)).focusNode!;
    expect(node(0).hasFocus, isTrue);
    expect(
      tester.widget<QuillEditor>(find.byType(QuillEditor)).focusNode.hasFocus,
      isFalse,
    );

    await tester.enterText(cells.at(0), 'Name');
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(node(1).hasFocus, isTrue);
    await tester.enterText(cells.at(1), 'Age');
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();

    await tester.tap(find.byTooltip('Back to notes'));
    await tester.pumpAndSettle();
    final note = NotesRepository.instance.notes.single;
    final lines = NoteDocument.parse(note.rich!);
    expect(lines.first.text, 'intro');
    final table = lines.firstWhere((l) => l.isEmbed).embed!.table!;
    expect(table.rows, [
      ['Name', 'Age', ''],
      ['', '', ''],
    ]);
    expect(note.content.split('\n')[1], '[table: Name | Age | ;  |  | ]');
    expect(find.text('Name'), findsOneWidget);
  });

  testWidgets('a picture shows on the page and its menu resizes it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const pixel =
        'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';
    final rich = NoteDocument.normalize([
      {'insert': 'Photo\n'},
      {
        'insert': {'image': pixel},
      },
      {'insert': '\n'},
    ]);
    await tester.runAsync(
      () => NotesRepository.instance.importData([
        Note(
          id: 'p',
          title: 'Trip',
          content: NoteDocument.plainText(rich),
          updatedAt: DateTime(2026, 1, 1),
          rich: rich,
        ).toJson(),
      ]),
    );
    await tester.pumpWidget(_app(const Size(1280, 800)));
    await tester.pumpAndSettle();
    expect(find.byType(NoteEmbedPreview), findsOneWidget);

    await tester.tap(find.text('Trip'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final picture = find.descendant(
      of: find.byType(QuillEditor),
      matching: find.byType(Image),
    );
    expect(picture, findsOneWidget);
    await tester.runAsync(
      () => precacheImage(
        tester.widget<Image>(picture).image,
        tester.element(picture),
      ),
    );
    await tester.pump();
    expect(tester.getSize(picture).height, greaterThan(0));

    await tester.tap(picture);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Medium'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back to notes'));
    await tester.pumpAndSettle();

    final note = NotesRepository.instance.notes.single;
    expect(note.content, 'Photo\n[image]');
    final embed = NoteDocument.parse(note.rich!)[1].embed!;
    expect(embed.data, pixel);
    expect(embed.widthPercent, 50);
  });

  testWidgets('typing beside a picture moves the text to its own line', (
    tester,
  ) async {
    const pixel =
        'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';
    final controller = await openNote(tester, 'Beside', 'a');
    controller.updateSelection(
      const TextSelection.collapsed(offset: 1),
      ChangeSource.local,
    );
    controller.replaceText(1, 0, BlockEmbed.image(pixel), null);
    await tester.pump();
    await tester.pump();
    final plain = controller.document.toPlainText();
    expect(plain, 'a\n${Embed.kObjectReplacementCharacter}\n');
  });

  testWidgets('a new note asks which paper it goes on', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(const Size(1280, 800)));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('New note'));
    await tester.pumpAndSettle();
    expect(find.text('Choose a page size'), findsOneWidget);
    expect(find.text('21 × 29.7 cm'), findsOneWidget);

    await tester.tap(find.text('A5'));
    await tester.pump();
    await tester.tap(find.text('Create note'));
    await tester.pump();
    // Saving the new note waits on path_provider, which only answers (with
    // a missing-plugin error) outside the fake clock.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NoteEditor), findsOneWidget);
    expect(
      NotesRepository.instance.notes.single.page?.size,
      NotePaperSize.a5,
    );
    final paper = find.byWidgetPredicate(
      (w) =>
          w is DecoratedBox &&
          w.decoration is BoxDecoration &&
          (w.decoration as BoxDecoration).boxShadow != null,
    );
    expect(tester.getSize(paper).width, closeTo(559.4, 0.5));
    expect(find.text('Page 1 of 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cancelling the page size makes no note', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(const Size(1280, 800)));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('New note'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(NoteEditor), findsNothing);
    expect(NotesRepository.instance.notes, isEmpty);
  });

  testWidgets('the Layout tab changes the paper size and orientation', (
    tester,
  ) async {
    await openNote(tester, 'Layout', 'hello');
    await tester.tap(find.text('Layout').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('A4 · 21 × 29.7 cm'), findsOneWidget);

    await tester.tap(find.text('Size'));
    await tester.pump();
    await tester.tap(find.textContaining('A3'));
    await tester.pump();
    await tester.pump();
    expect(find.text('A3 · 29.7 × 42 cm'), findsOneWidget);
    expect(NotesRepository.instance.notes.single.page?.size, NotePaperSize.a3);

    await tester.tap(find.text('Landscape'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('A3 · 42 × 29.7 cm'), findsOneWidget);
    expect(NotesRepository.instance.notes.single.page?.landscape, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Change case upper-cases the selection and keeps its bold', (
    tester,
  ) async {
    final controller = await openNote(tester, 'Case', 'hello world');
    controller.formatText(0, 5, Attribute.bold);
    controller.updateSelection(
      const TextSelection(baseOffset: 0, extentOffset: 5),
      ChangeSource.local,
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Change case'));
    await tester.pump();
    await tester.tap(find.text('UPPERCASE'));
    await tester.pump();
    await tester.pump();
    expect(controller.document.toPlainText(), 'HELLO world\n');
    final ops = controller.document.toDelta().toJson();
    expect(ops.first, {
      'insert': 'HELLO',
      'attributes': {'bold': true},
    });
    expect(controller.selection, const TextSelection(baseOffset: 0, extentOffset: 5));
  });

  testWidgets('the navigation pane lists headings and jumps to them', (
    tester,
  ) async {
    final controller = await openNote(tester, 'Nav', 'Intro\nbody\nEnd');
    await tester.tap(find.text('View'));
    await tester.pump();
    await tester.ensureVisible(find.text('Navigation'));
    await tester.tap(find.text('Navigation'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Headings you add show up here.'), findsOneWidget);

    controller.formatText(0, 1, Attribute.h1);
    controller.formatText(11, 1, Attribute.h2);
    await tester.pump();
    expect(find.text('Intro'), findsOneWidget);
    expect(find.text('End'), findsOneWidget);

    await tester.tap(find.text('End'));
    await tester.pump();
    expect(controller.selection, const TextSelection.collapsed(offset: 11));

    await tester.ensureVisible(find.text('Focus'));
    await tester.tap(find.text('Focus'));
    await tester.pump();
    expect(find.text('Home'), findsNothing);
    await tester.tap(find.text('Exit focus'));
    await tester.pump();
    expect(find.text('Home'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
