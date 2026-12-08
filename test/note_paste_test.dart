// ignore_for_file: implementation_imports
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_quill/src/editor_toolbar_controller_shared/clipboard/clipboard_service.dart';
import 'package:flutter_quill/src/editor_toolbar_controller_shared/clipboard/clipboard_service_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/notes/note_editor.dart';
import 'package:luma/features/notes/notes_repository.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

/// A clipboard holding [html] as rich text and [plain] as text, as a browser
/// or Word leaves it.
class _Clipboard extends ClipboardService {
  _Clipboard(this.html);

  final String? html;

  @override
  Future<String?> getHtmlText() async => html;
  @override
  Future<String?> getHtmlFile() async => null;
  @override
  Future<String?> getMarkdownFile() async => null;
  @override
  Future<Uint8List?> getImageFile() async => null;
  @override
  Future<Uint8List?> getGifFile() async => null;
  @override
  Future<void> copyImage(Uint8List imageBytes) async {}
}

const _pageBreak = {'note-page-break': 'page'};

Future<QuillController> _pasteInto(
  WidgetTester tester, {
  required List<Map<String, Object?>> rich,
  required int caret,
  String? html,
  required String plain,
}) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  ClipboardServiceProvider.setInstance(_Clipboard(html));
  addTearDown(ClipboardServiceProvider.setInstanceToDefault);
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async => switch (call.method) {
      'Clipboard.getData' => {'text': plain},
      'Clipboard.hasStrings' => {'value': true},
      _ => null,
    },
  );
  await tester.pumpWidget(
    MaterialApp(
      theme: LumaTheme.dark,
      localizationsDelegates: [
        ...L.localizationsDelegates,
        FlutterQuillLocalizations.delegate,
      ],
      supportedLocales: L.supportedLocales,
      home: Scaffold(
        body: NoteEditor(
          note: Note(
            id: 'n1',
            title: 'Draft',
            content: '',
            rich: rich,
            updatedAt: DateTime(2026, 12, 1),
          ),
          onSave: (title, rich) {},
          onClose: () {},
          onDelete: () {},
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 400));
  final controller = tester
      .widget<QuillEditor>(find.byType(QuillEditor))
      .controller;
  controller.updateSelection(
    TextSelection.collapsed(offset: caret),
    ChangeSource.local,
  );
  await tester.pump();
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  return controller;
}

/// Every embed in the document is alone on its line.
void _expectEmbedsAlone(QuillController controller) {
  final ops = controller.document.toDelta().toJson();
  for (var i = 0; i < ops.length; i++) {
    if (ops[i]['insert'] is! Map) continue;
    final before = i == 0 ? '\n' : ops[i - 1]['insert'];
    final after = i == ops.length - 1 ? null : ops[i + 1]['insert'];
    expect(
      before is String && before.endsWith('\n'),
      isTrue,
      reason: 'text before embed $i in $ops',
    );
    expect(
      after is String && after.startsWith('\n'),
      isTrue,
      reason: 'text after embed $i in $ops',
    );
  }
}

void main() {
  const rich = [
    {'insert': 'abc\n'},
    {'insert': _pageBreak},
    {'insert': '\ndef\n'},
  ];

  testWidgets('rich text pasted right after a page break', (tester) async {
    final controller = await _pasteInto(
      tester,
      rich: rich,
      caret: 5,
      html:
          '<html><body><p>Hello <b>world</b></p><p>Second</p></body></html>',
      plain: 'Hello world\nSecond',
    );
    _expectEmbedsAlone(controller);
    expect(
      controller.document.toPlainText(),
      contains('Hello world\nSecond'),
    );
  });

  testWidgets('plain text pasted right after a page break', (tester) async {
    final controller = await _pasteInto(
      tester,
      rich: rich,
      caret: 5,
      plain: 'hello\nworld',
    );
    _expectEmbedsAlone(controller);
    expect(controller.document.toPlainText(), contains('hello\nworld'));
  });

  testWidgets('text pasted right before a page break', (tester) async {
    final controller = await _pasteInto(
      tester,
      rich: rich,
      caret: 4,
      plain: 'one\ntwo',
    );
    _expectEmbedsAlone(controller);
    expect(controller.document.toPlainText(), contains('one\ntwo'));
  });
}
