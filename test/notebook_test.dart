import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:luma/features/chat/ai_key_store.dart';
import 'package:luma/features/chat/providers/ai_client.dart';
import 'package:luma/features/notes/note_ai.dart';
import 'package:luma/features/notes/notebook/notebook_ai.dart';
import 'package:luma/features/notes/notebook/notebook_import.dart';
import 'package:luma/features/notes/notebook/notebook_mind_map.dart';
import 'package:luma/features/notes/notebook/notebook_models.dart';
import 'package:luma/features/notes/notebook/notebook_passages.dart';
import 'package:luma/features/notes/notebook/notebooks_repository.dart';
import 'package:luma/features/notes/notes_repository.dart';
import 'package:luma/settings/settings_controller.dart';
import 'package:luma/storage/storage_guard.dart';
import 'package:luma/sync/sync_service.dart';
import 'package:flutter/foundation.dart';

NotebookSource _source(
  String id,
  String text, {
  String title = 'Source',
  bool selected = true,
  String? noteId,
}) => NotebookSource(
  id: id,
  kind: noteId == null ? NotebookSourceKind.text : NotebookSourceKind.note,
  title: title,
  text: text,
  addedAt: DateTime(2026, 12, 1),
  selected: selected,
  noteId: noteId,
);

Notebook _notebook(List<NotebookSource> sources) => Notebook(
  id: 'nb',
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
  sources: sources,
);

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
  _Client(this.replies);
  final List<Object> replies;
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
    final reply = replies.removeAt(0);
    if (reply is Exception) throw reply;
    return AiChatResult(text: reply as String);
  }
}

class _NoScheduleStorageGuard extends StorageGuardService {
  @override
  void scheduleRefresh() {}
}

Future<(NotebookAi, _Client)> _ai(List<Object> replies, {String? plan}) async {
  final settings = await SettingsController.load();
  settings.setAiProviderId('google');
  if (plan != null) settings.setSelectedPlanId(plan);
  final client = _Client(replies);
  return (
    NotebookAi(
      NoteAiService(
        settings: settings,
        syncService: _Sync(),
        keyStore: () async => _Keys(),
        clientOverride: client,
      ),
      random: Random(1),
    ),
    client,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory folder;

  setUpAll(() => StorageGuardService.instance = _NoScheduleStorageGuard());
  setUp(() => folder = Directory.systemTemp.createTempSync('luma_notebook'));
  tearDown(() async {
    // The last save may still be on its way to disk.
    await Future<void>.delayed(const Duration(milliseconds: 100));
    folder.deleteSync(recursive: true);
  });

  NotebooksRepository repository([String name = 'a']) =>
      NotebooksRepository(file: () async => File('${folder.path}/$name.json'));

  group('passages', () {
    test('cover the whole source in order and keep their place', () {
      final text = [
        for (var i = 0; i < 40; i++)
          'Paragraph $i. ${'Some words about topic $i. ' * 6}'.trim(),
      ].join('\n\n');
      final passages = NotebookPassage.split(_source('s', text));
      expect(passages.length, greaterThan(5));
      expect(
        passages.map((p) => p.text).join().replaceAll(RegExp(r'\s'), ''),
        text.replaceAll(RegExp(r'\s'), ''),
      );
      for (final p in passages) {
        expect(text.substring(p.start, p.end), p.text);
        expect(p.text, startsWith('Paragraph'));
        expect(p.text.length, lessThan(920));
      }
    });

    test('cut text without any breaks, and none from nothing', () {
      final passages = NotebookPassage.split(_source('s', '😀' * 1500));
      expect(passages.map((p) => p.text).join(), '😀' * 1500);
      for (final p in passages) {
        expect(p.text.length.isEven, isTrue);
      }
      expect(NotebookPassage.split(_source('s', ' \n ')), isEmpty);
    });
  });

  group('excerpt', () {
    final long = _source(
      'long',
      [
        for (var i = 0; i < 80; i++)
          i == 61
              ? 'The mitochondria release energy from glucose. ${'More on cells. ' * 30}'
              : 'Filler section $i. ${'Nothing to see here at all. ' * 18}',
      ].join('\n\n'),
      title: 'Biology',
    );

    test('sends everything that fits', () {
      final excerpt = NotebookExcerpt.pick([
        _source('a', 'One.'),
        _source('b', 'Two.'),
      ], maxBytes: 1000);
      expect(excerpt.partial, isFalse);
      expect(
        excerpt.toPrompt(),
        '<source title="Source">\n[1] One.\n</source>\n\n'
        '<source title="Source">\n[2] Two.\n</source>',
      );
    });

    test('finds the passages a question is about', () {
      final excerpt = NotebookExcerpt.pick(
        [long],
        maxBytes: 5000,
        query: 'What do mitochondria do with glucose?',
      );
      expect(excerpt.partial, isTrue);
      expect(excerpt.toPrompt(), contains('release energy from glucose'));
      expect(utf8.encode(excerpt.toPrompt()).length, lessThan(5400));
      expect(excerpt.passages.first.start, 0);
    });

    test('spreads out when nothing decides', () {
      final excerpt = NotebookExcerpt.pick([long], maxBytes: 8000);
      expect(excerpt.partial, isTrue);
      expect(excerpt.passages.first.start, lessThan(1000));
      expect(excerpt.passages.last.start, greaterThan(long.text.length * 0.8));
    });

    test('matches Chinese without spaces', () {
      expect(NotebookExcerpt.words('光合作用'), ['光合', '合作', '作用']);
    });
  });

  group('references', () {
    final passages =
        NotebookPassage.split(_source('a', 'A fact.')) +
        NotebookPassage.split(_source('b', 'B fact.', title: 'Book')) +
        NotebookPassage.split(_source('c', 'C fact.'));

    test('are renumbered in reading order and point at their passage', () {
      final (text, citations) = NotebookReferences.resolve(
        'First [3]. Then [1, 3] and **more** [2][9]. Gone [12].',
        passages,
      );
      expect(text, 'First [1]. Then [2][1] and **more** [3]. Gone.');
      expect(citations.map((c) => c.sourceId), ['c', 'a', 'b']);
      expect(citations.last.sourceTitle, 'Book');
      expect(citations.last.quote, 'B fact.');
    });

    test('leave years, links and code alone', () {
      const text = 'In [2024] see [1](https://a.b) and `list[0]` is 0.';
      final (read, citations) = NotebookReferences.resolve(text, passages);
      expect(read, text);
      expect(citations, isEmpty);
    });

    test('read ranges', () {
      final (text, _) = NotebookReferences.resolve('All [1-3].', passages);
      expect(text, 'All [1][2][3].');
    });

    test('stay hidden while the reply streams', () {
      expect(NotebookReferences.hidden('One [12] two [3'), 'One two');
      expect(NotebookReferences.strip('One [1][2] two.'), 'One two.');
    });
  });

  group('reading the model\'s JSON', () {
    test('keeps the complete cards of a reply that was cut off', () {
      final cards = NotebookJson.flashcards(
        'Here:\n```json\n[{"q":"A {b}?","a":"Yes \\"c\\" [3]"},{"q":"B","a":"Two"},{"q":"C","a":"Th',
      );
      expect(cards.map((c) => c.front), ['A {b}?', 'B']);
      expect(cards.first.back, 'Yes "c"');
    });

    test('unwraps an object around the list', () {
      expect(
        NotebookJson.flashcards('{"cards": [{"q": "A", "a": "B"}]}'),
        hasLength(1),
      );
    });

    test('keeps the right answer through the shuffle', () {
      final questions = NotebookJson.quiz(
        jsonEncode([
          for (var i = 0; i < 6; i++)
            {
              'q': 'Q$i',
              'options': ['right', 'b', 'c', 'd'],
              'answer': 0,
            },
          {
            'q': 'two the same',
            'options': ['a', 'a'],
            'answer': 0,
          },
          {
            'q': 'no such option',
            'options': ['a', 'b'],
            'answer': 5,
          },
        ]),
        Random(3),
      );
      expect(questions, hasLength(6));
      for (final q in questions) {
        expect(q.options[q.answer], 'right');
      }
      expect(questions.map((q) => q.answer).toSet().length, greaterThan(1));
    });

    test('reads a mind map from bullets and headings', () {
      final bullets = NotebookMindMapNode.parse(
        'Cell',
        '- Parts\n  - **Nucleus** [2]\n  - Membrane\n- Energy',
      );
      expect(bullets.children.map((c) => c.label), ['Parts', 'Energy']);
      expect(bullets.children.first.children.map((c) => c.label), [
        'Nucleus',
        'Membrane',
      ]);
      final headings = NotebookMindMapNode.parse(
        'Cell',
        '## Parts\n- Nucleus\n  - DNA\n## Energy\n- ATP',
      );
      expect(headings.children.map((c) => c.label), ['Parts', 'Energy']);
      expect(
        headings.children.first.children.single.children.single.label,
        'DNA',
      );
    });
  });

  group('import', () {
    test('reads the article of a page without its menus', () {
      final read = NotebookImporter.readHtml('''
<html><head><title>The  Cell</title><style>p{}</style></head><body>
<nav>Home | About</nav>
<main><h1>The Cell</h1>
  <p>Cells are <b>small</b>
     units of life. ${'They divide. ' * 20}</p>
  <ul><li>Plant</li><li>Animal</li></ul>
  <script>alert(1)</script></main>
<footer>Copyright</footer></body></html>''');
      expect(read.title, 'The Cell');
      final text = NotebookImporter.tidy(read.text);
      expect(text, startsWith('# The Cell\n\nCells are small units of life.'));
      expect(text, endsWith('- Plant\n- Animal'));
      expect(text, isNot(contains('About')));
      expect(text, isNot(contains('alert')));
    });

    test('fetches a page, and says when it cannot', () async {
      final page = await NotebookImporter.page(
        Uri.parse('https://example.org/cell'),
        client: MockClient(
          (r) async => http.Response(
            '<body><p>${'Cells divide. ' * 30}</p></body>',
            200,
            headers: {'content-type': 'text/html; charset=utf-8'},
          ),
        ),
      );
      expect(page.title, 'example.org');
      expect(page.text, startsWith('Cells divide.'));

      Future<NotebookImportProblem?> problem(http.Response response) async {
        try {
          await NotebookImporter.page(
            Uri.parse('https://example.org'),
            client: MockClient((r) async => response),
          );
        } on NotebookImportException catch (e) {
          return e.problem;
        }
        return null;
      }

      expect(
        await problem(http.Response('no', 403)),
        NotebookImportProblem.unreachable,
      );
      expect(
        await problem(
          http.Response('x', 200, headers: {'content-type': 'image/png'}),
        ),
        NotebookImportProblem.unsupported,
      );
      expect(
        await problem(
          http.Response('', 200, headers: {'content-type': 'text/html'}),
        ),
        NotebookImportProblem.empty,
      );
    });

    test('takes web addresses only', () {
      expect(
        '${NotebookImporter.parseAddress(' example.org/a ')}',
        'https://example.org/a',
      );
      for (final bad in [
        '',
        'cells',
        'file:///c:/secret.txt',
        'javascript:alert(1)',
        'https://user:pass@example.org',
      ]) {
        expect(NotebookImporter.parseAddress(bad), isNull, reason: bad);
      }
    });

    test('reads text and Word files', () async {
      final txt = File('${folder.path}/My notes.txt')
        ..writeAsBytesSync(latin1.encode('Café\r\n\r\n\r\n\r\nthé  \r\n'));
      final read = await NotebookImporter.file(txt);
      expect(read.title, 'My notes');
      expect(read.text, 'Café\n\nthé');

      const w =
          'xmlns:w="http://schemas.openxmlformats.org/'
          'wordprocessingml/2006/main"';
      final body = utf8.encode(
        '<w:document $w><w:body>'
        '<w:p><w:r><w:t>Cells divide.</w:t></w:r></w:p>'
        '<w:p><w:r><w:t>Then they grow.</w:t></w:r></w:p>'
        '</w:body></w:document>',
      );
      final zip = Archive()
        ..addFile(ArchiveFile('word/document.xml', body.length, body));
      final docx = File('${folder.path}/cells.docx')
        ..writeAsBytesSync(ZipEncoder().encode(zip));
      expect(
        (await NotebookImporter.file(docx)).text,
        'Cells divide.\n\nThen they grow.',
      );

      final broken = File('${folder.path}/broken.docx')
        ..writeAsStringSync('not a zip');
      expect(
        () => NotebookImporter.file(broken),
        throwsA(
          isA<NotebookImportException>().having(
            (e) => e.problem,
            'problem',
            NotebookImportProblem.unreadable,
          ),
        ),
      );
    });
  });

  group('repository', () {
    test('stores notebooks and reads them back', () async {
      final repo = repository();
      final notebook = repo.create();
      await repo.addSources(notebook.id, [_source('s', 'Text.')]);
      await repo.edit(
        notebook.id,
        (n) => n.copyWith(
          title: 'Cells',
          messages: const [
            NotebookMessage(fromUser: true, text: 'Q'),
            NotebookMessage(
              fromUser: false,
              text: 'A [1]',
              citations: [
                NotebookCitation(
                  number: 1,
                  sourceId: 's',
                  sourceTitle: 'Source',
                  start: 0,
                  quote: 'Text.',
                ),
              ],
            ),
          ],
          outputs: [
            NotebookOutput(
              id: 'o',
              kind: NotebookOutputKind.quiz,
              title: 'Quiz',
              createdAt: DateTime(2026),
              sourceCount: 1,
              questions: const [
                NotebookQuestion(question: 'Q', options: ['a', 'b'], answer: 1),
              ],
            ),
          ],
        ),
      );

      final again = repository();
      await again.ready;
      expect(
        jsonEncode(again.notebooks.single.toJson()),
        jsonEncode(repo.notebooks.single.toJson()),
      );
    });

    test('sets an unreadable file aside instead of writing over it', () async {
      final file = File('${folder.path}/a.json')..writeAsStringSync('{oops');
      final repo = repository();
      await repo.ready;
      repo.create();
      await repo.exportData();
      await repo.edit(repo.notebooks.single.id, (n) => n.copyWith(title: 'x'));
      expect(file.readAsStringSync(), contains('"title":"x"'));
      expect(File('${file.path}.unreadable').readAsStringSync(), '{oops');
    });

    test('merges devices notebook by notebook', () async {
      final a = repository('a');
      final b = repository('b');
      final one = a.create();
      final two = a.create();
      await a.edit(one.id, (n) => n.copyWith(title: 'One'));
      await a.edit(two.id, (n) => n.copyWith(title: 'Two'));
      await b.importData(jsonDecode(jsonEncode(await a.exportData())));
      expect(await b.exportData(), await a.exportData());

      await a.edit(one.id, (n) => n.copyWith(title: 'One on a'));
      await b.edit(two.id, (n) => n.copyWith(title: 'Two on b'));
      await b.importData(jsonDecode(jsonEncode(await a.exportData())));
      await a.importData(jsonDecode(jsonEncode(await b.exportData())));
      expect(a.byId(one.id)!.title, 'One on a');
      expect(a.byId(two.id)!.title, 'Two on b');
      expect(
        jsonEncode(await a.exportData()),
        jsonEncode(await b.exportData()),
      );

      await Future<void>.delayed(const Duration(milliseconds: 2));
      await a.delete(one.id);
      await a.importData(jsonDecode(jsonEncode(await b.exportData())));
      expect(a.byId(one.id), isNull);
      await b.importData(jsonDecode(jsonEncode(await a.exportData())));
      expect(b.notebooks.single.title, 'Two on b');
    });

    test('follows an edited note and survives its deletion', () async {
      final repo = repository();
      final notebook = repo.create();
      await repo.addSources(notebook.id, [
        _source('s', 'Old text', noteId: 'n1'),
      ]);
      final edited = repo.byId(notebook.id)!.updatedAt;
      await repo.refreshNoteSources(notebook.id, const []);
      expect(repo.byId(notebook.id)!.updatedAt, edited);
      await repo.refreshNoteSources(notebook.id, [
        Note(
          id: 'n1',
          title: 'N',
          content: 'New text',
          updatedAt: DateTime(2026),
        ),
      ]);
      expect(repo.byId(notebook.id)!.sources.single.text, 'New text');
    });

    test('purges only notebooks nothing was put in', () async {
      final repo = repository();
      repo.create();
      final kept = repo.create();
      await repo.edit(kept.id, (n) => n.copyWith(title: 'Kept'));
      await repo.purgeEmpty();
      expect(repo.notebooks.map((n) => n.title), ['Kept']);
    });
  });

  group('asking', () {
    test('sends only ticked sources and cites them', () async {
      final (ai, client) = await _ai(['Cells divide [1].']);
      final reply = await ai.answer(
        _notebook([
          _source('a', 'Cells divide to grow.', title: 'Cells'),
          _source('b', 'Secret text.', selected: false),
        ]),
        question: 'How do cells grow?',
      );
      expect(reply.text, 'Cells divide [1].');
      expect(reply.citations.single.sourceTitle, 'Cells');
      expect(client.prompts.single, contains('[1] Cells divide to grow.'));
      expect(client.prompts.single, isNot(contains('Secret')));
    });

    test('keeps requests small enough for plans without files', () async {
      final big = _notebook([
        _source('a', 'Cells "divide" and grow.\n' * 20000),
      ]);
      final (ai, client) = await _ai(['Ok [1].'], plan: 'core');
      final reply = await ai.answer(
        big,
        question: 'How do cells divide?',
        history: [
          for (var i = 0; i < 20; i++)
            NotebookMessage(fromUser: i.isEven, text: 'x' * 5000),
        ],
      );
      expect(reply.partial, isTrue);
      final body = jsonEncode({
        'system': client.prompts.single,
        'messages': [for (final t in client.histories.single) t.text],
      });
      expect(utf8.encode(body).length, lessThan(60 * 1024));
    });

    test('a failed question can be asked again', () async {
      final repo = repository();
      final notebook = repo.create();
      await repo.addSources(notebook.id, [_source('a', 'Cells divide.')]);
      final session = NotebookSession(notebook.id, repository: repo);
      final (ai, client) = await _ai([Exception('busy'), 'They divide [1].']);

      await session.ask(ai, 'What do cells do?');
      expect(session.chatError, contains('busy'));
      expect(repo.byId(notebook.id)!.messages, hasLength(1));

      await session.retry(ai);
      expect(session.chatError, isNull);
      final messages = repo.byId(notebook.id)!.messages;
      expect(messages.map((m) => m.text), [
        'What do cells do?',
        'They divide [1].',
      ]);
      expect(client.histories.last.map((t) => t.text), ['What do cells do?']);
    });

    test('the overview names the notebook but keeps a chosen title', () async {
      const reply =
          '{"title": "How cells work", "icon": "biology", '
          '"summary": "About **cells**.", "questions": ["Why?", "How?"]}';
      final repo = repository();
      final (ai, _) = await _ai([reply, reply]);
      for (final title in ['', 'Mine']) {
        final notebook = repo.create();
        await repo.addSources(notebook.id, [_source('a', 'Cells.')]);
        await repo.edit(notebook.id, (n) => n.copyWith(title: title));
        await NotebookSession(notebook.id, repository: repo).describe(ai);
        final now = repo.byId(notebook.id)!;
        expect(now.title, title.isEmpty ? 'How cells work' : 'Mine');
        expect(now.icon, 'biology');
        expect(now.suggestions, ['Why?', 'How?']);
      }
    });

    test('the studio titles a document and keeps failures apart', () async {
      final repo = repository();
      final notebook = repo.create();
      await repo.addSources(notebook.id, [_source('a', 'Cells divide.')]);
      final session = NotebookSession(notebook.id, repository: repo);
      final (ai, _) = await _ai([
        '# Cells\n\n## Ideas\n- They divide [1]',
        'Sorry, no.',
      ]);
      await session.make(ai, NotebookOutputKind.studyGuide);
      await session.make(ai, NotebookOutputKind.quiz);
      final output = repo.byId(notebook.id)!.outputs.single;
      expect(output.title, 'Cells');
      expect(output.text, '## Ideas\n- They divide [1]');
      expect(output.citations.single.quote, 'Cells divide.');
      expect(session.failed.keys, [NotebookOutputKind.quiz]);
      expect(session.making, isEmpty);
    });
  });
}
