import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/chat/ai_key_store.dart';
import 'package:luma/features/chat/providers/ai_client.dart';
import 'package:luma/features/notes/note_ai.dart';
import 'package:luma/features/notes/note_ai_panel.dart';
import 'package:luma/features/notes/note_document.dart';
import 'package:luma/features/notes/note_editor.dart';
import 'package:luma/features/notes/note_markdown.dart';
import 'package:luma/features/notes/notes_repository.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/settings/settings_controller.dart';
import 'package:luma/sync/sync_service.dart';
import 'package:luma/theme/luma_theme.dart';

class _Keys implements AiKeyStore {
  @override
  Future<String?> readKey(String providerId) async => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Sync extends ChangeNotifier implements SyncService {
  _Sync({this.isReady = true});
  final bool isReady;
  @override
  bool get serverReady => isReady;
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
  final prompts = <String>[];
  final histories = <List<AiTurn>>[];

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
  }) async {
    prompts.add(systemPrompt);
    histories.add(history);
    return AiChatResult(text: reply);
  }
}

void main() {
  group('NoteMarkdown.toLines', () {
    test('reads headings, inline styles, lists, quotes and code', () {
      final lines = NoteMarkdown.toLines('''
# Trip plan

Pack **light** and *early*, see [the map](example.com).

- tickets
  - passport
1. Monday
2. Tuesday
- [ ] book hotel
- [x] ask for leave
> remember the charger

```
npm run build
```
''');
      expect(lines.first.header, 1);
      expect(lines.first.text, 'Trip plan');
      final para = lines.firstWhere((l) => l.text.startsWith('Pack'));
      expect(para.text, 'Pack light and early, see the map.');
      expect(
        para.spans.firstWhere((s) => s.text == 'light').attributes['bold'],
        isTrue,
      );
      expect(
        para.spans.firstWhere((s) => s.text == 'early').attributes['italic'],
        isTrue,
      );
      expect(
        para.spans.firstWhere((s) => s.text == 'the map').attributes['link'],
        'https://example.com',
      );
      final passport = lines.firstWhere((l) => l.text == 'passport');
      expect(passport.list, 'bullet');
      expect(passport.indent, 1);
      expect(lines.firstWhere((l) => l.text == 'Tuesday').list, 'ordered');
      expect(lines.firstWhere((l) => l.text == 'book hotel').list, 'unchecked');
      expect(
        lines.firstWhere((l) => l.text == 'ask for leave').list,
        'checked',
      );
      expect(
        lines.firstWhere((l) => l.text.contains('charger')).isQuote,
        isTrue,
      );
      expect(lines.firstWhere((l) => l.text == 'npm run build').isCode, isTrue);
      expect(lines.last.text, 'npm run build');
    });

    test('turns a pipe table into a table embed', () {
      final lines = NoteMarkdown.toLines('''
| Day | Plan |
|-----|:----:|
| Mon | **Gym** |
| Tue | Read a\\|b |
''');
      expect(lines, hasLength(1));
      final embed = lines.single.embed!;
      expect(embed.type, NoteEmbed.tableType);
      final table = NoteTable.tryParse(embed.data)!;
      expect(table.header, isTrue);
      expect(table.rows, [
        ['Day', 'Plan'],
        ['Mon', 'Gym'],
        ['Tue', 'Read a|b'],
      ]);
    });

    test('drops loose-list blank lines and collapses blank runs', () {
      final lines = NoteMarkdown.toLines('\n\n- a\n\n- b\n\n\n\nend\n\n');
      expect(lines.map((l) => l.text), ['a', 'b', '', 'end']);
    });

    test('result loads as a normal document', () {
      final ops = NoteDocument.toOps(
        NoteMarkdown.toLines(
          '## Title\n- [ ] one\n| a | b |\n|---|---|\n| 1 | 2 |',
        ),
      );
      expect(NoteDocument.normalize(ops), ops);
      expect(
        NoteDocument.plainText(ops),
        'Title\n[ ] one\n[table: a | b; 1 | 2]',
      );
    });
  });

  group('NoteMarkdown.fromLines', () {
    test('writes layout as Markdown and keeps pictures on the device', () {
      final lines = [
        const NoteLine([NoteSpan('Plan')], {'header': 2}),
        const NoteLine(
          [
            NoteSpan('Buy '),
            NoteSpan('milk', {'bold': true}),
          ],
          {'list': 'unchecked'},
        ),
        const NoteLine([NoteSpan('first')], {'list': 'ordered'}),
        const NoteLine([NoteSpan('second')], {'list': 'ordered'}),
        NoteLine.embed(
          NoteEmbed(
            NoteEmbed.tableType,
            NoteTable([
              ['a', 'b'],
              ['1', '2'],
            ]).encode(),
          ),
        ),
        const NoteLine.embed(
          NoteEmbed(NoteEmbed.imageType, 'data:image/png;base64,AAAA'),
        ),
      ];
      final md = NoteMarkdown.fromLines(lines);
      expect(md, contains('## Plan'));
      expect(md, contains('- [ ] Buy **milk**'));
      expect(md, contains('1. first\n2. second'));
      expect(md, contains('| a | b |'));
      expect(md, contains('[image]'));
      expect(md, isNot(contains('base64')));
      final back = NoteMarkdown.toLines(md);
      expect(back.first.header, 2);
      expect(back[1].list, 'unchecked');
      expect(back[1].spans.last.attributes['bold'], isTrue);
    });
  });

  group('NoteAiReply.parse', () {
    test('splits the note block from the remark', () {
      final reply = NoteAiReply.parse(
        'Here you go.\n<note>\n# Hi\n- a\n</note>\nWant more?',
      );
      expect(reply.content, '# Hi\n- a');
      expect(reply.remark, 'Here you go.\n\nWant more?');
    });

    test('treats an untagged reply as content and unwraps a fence', () {
      expect(NoteAiReply.parse('```markdown\n# A\n```').content, '# A');
      expect(NoteAiReply.parse('Plain text').content, 'Plain text');
    });

    test('reads a block that is still streaming', () {
      expect(NoteAiReply.parse('<note>\n# Draft').content, '# Draft');
      expect(NoteAiReply.parse('Some text <no').content, 'Some text');
    });
  });

  group('NoteAiService', () {
    test('sends the note and selection, and keeps the turns', () async {
      final settings = await SettingsController.load();
      settings.setAiProviderId('google');
      final client = _Client('<note>\nShort.\n</note>');
      final service = NoteAiService(
        settings: settings,
        syncService: _Sync(),
        keyStore: () async => _Keys(),
        clientOverride: client,
      );
      final reply = await service.ask(
        request: 'Shorten it',
        note: const NoteAiContext(
          title: 'Draft',
          markdown: '# Draft\nLong text here.',
          selection: 'Long text here.',
        ),
        history: const [
          NoteAiTurn(fromUser: true, text: 'Hi'),
          NoteAiTurn(fromUser: false, text: 'Hello'),
        ],
      );
      expect(reply.content, 'Short.');
      expect(client.prompts.single, contains('# Draft\nLong text here.'));
      expect(client.prompts.single, contains('Selected text:'));
      expect(client.histories.single.map((t) => t.text), [
        'Hi',
        'Hello',
        'Shorten it',
      ]);
    });

    test('refuses without a key or an approved account', () async {
      final settings = await SettingsController.load();
      settings.setAiProviderId('google');
      final service = NoteAiService(
        settings: settings,
        syncService: _Sync(isReady: false),
        keyStore: () async => _Keys(),
        clientOverride: _Client('never'),
      );
      expect(
        () => service.ask(
          request: 'x',
          note: const NoteAiContext(title: '', markdown: ''),
        ),
        throwsA(isA<NoteAiUnavailable>()),
      );
    });
  });

  testWidgets('the side panel writes formatted text into the note', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final settings = (await tester.runAsync(SettingsController.load))!;
    settings.setAiProviderId('google');
    final client = _Client(
      'Done.\n<note>\n## Summary\n- [ ] call **Sam**\n</note>',
    );
    final saved = <List<Map<String, Object?>>>[];
    final note = Note(
      id: 'n1',
      title: 'Meeting',
      content: 'Talked to Sam',
      updatedAt: DateTime(2026, 12, 1),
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
            note: note,
            onSave: (title, rich) => saved.add(rich),
            onClose: () {},
            onDelete: () {},
            ai: NoteAiService(
              settings: settings,
              syncService: _Sync(),
              keyStore: () async => _Keys(),
              clientOverride: client,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byIcon(Icons.auto_awesome_rounded));
    await tester.pump();
    expect(find.text('AI assistant'), findsOneWidget);

    await tester.tap(find.text('Summarize'));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    await tester.pump();

    expect(client.prompts.single, contains('Talked to Sam'));
    expect(find.text('Done.'), findsOneWidget);
    expect(find.text('Summary'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(NoteAiPanel),
        matching: find.text('Insert'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Added to the note'), findsOneWidget);
    final rich = saved.last;
    final plain = NoteDocument.plainText(rich);
    expect(plain, 'Talked to Sam\nSummary\n[ ] call Sam');
    final lines = NoteDocument.parse(rich);
    expect(lines[1].header, 2);
    expect(lines[2].isChecklist, isTrue);
    expect(lines[2].spans.last.attributes['bold'], isTrue);

    await tester.tap(find.text('Replace note'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(NoteDocument.plainText(saved.last), 'Summary\n[ ] call Sam');
  });

  testWidgets("the panel covers the page at phone width", (tester) async {
    tester.view.physicalSize = const Size(380, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final settings = (await tester.runAsync(SettingsController.load))!;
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
              id: "n2",
              title: "",
              content: "",
              updatedAt: DateTime(2026),
            ),
            onSave: (_, _) {},
            onClose: () {},
            onDelete: () {},
            ai: NoteAiService(
              settings: settings,
              syncService: _Sync(),
              keyStore: () async => _Keys(),
              clientOverride: _Client("x"),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.byIcon(Icons.auto_awesome_rounded));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(NoteAiPanel)).width, 380);
    expect(find.byType(QuillEditor, skipOffstage: true), findsNothing);
    await tester.tap(find.byTooltip("Close").last);
    await tester.pump();
    expect(find.byType(NoteAiPanel), findsNothing);
    expect(find.byType(QuillEditor), findsOneWidget);
  });
}
