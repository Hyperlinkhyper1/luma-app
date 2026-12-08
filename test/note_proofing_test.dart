import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/notes/note_document.dart';
import 'package:luma/features/notes/note_editor.dart';
import 'package:luma/features/notes/note_view.dart';
import 'package:luma/features/notes/notes_repository.dart';
import 'package:luma/features/notes/proofing/note_grammar.dart';
import 'package:luma/features/notes/proofing/note_proof_panel.dart';
import 'package:luma/features/notes/proofing/note_proofing.dart';
import 'package:luma/features/notes/proofing/note_spelling.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

/// A spell checker with a fixed list of wrong words.
/// Flags "wrold" without suggestions, like Windows' checker does for a word
/// whose replacements need a separate (slow) lookup.
class _Lazy implements SpellBackend {
  final List<String> asked = [];

  @override
  Future<bool> supports(String language) async => true;

  @override
  Future<List<SpellHit>?> check(String text, String language) async => [
    for (final m in RegExp('wrold').allMatches(text))
      (start: m.start, length: 5, suggestions: null, repeated: false),
  ];

  @override
  Future<List<String>> suggest(String word, String language) async {
    asked.add(word);
    return const ['world'];
  }

  @override
  void dispose() {}
}

/// Like [_Lazy] but each check blocks for a moment, as a real one does.
class _Slow extends _Lazy {
  @override
  Future<List<SpellHit>?> check(String text, String language) {
    final until = DateTime.now().add(const Duration(milliseconds: 3));
    while (DateTime.now().isBefore(until)) {}
    return super.check(text, language);
  }
}

class _Dictionary implements SpellBackend {
  _Dictionary(this.wrong);

  final Map<String, List<String>> wrong;
  final List<String> checked = [];

  @override
  Future<bool> supports(String language) async => language == 'en';

  @override
  Future<List<SpellHit>?> check(String text, String language) async {
    if (language != 'en') return null;
    checked.add(text);
    return [
      for (final m in RegExp(r'\p{L}+', unicode: true).allMatches(text))
        if (wrong[m.group(0)!.toLowerCase()] case final suggestions?)
          (
            start: m.start,
            length: m.end - m.start,
            suggestions: suggestions,
            repeated: false,
          ),
    ];
  }

  @override
  Future<List<String>> suggest(String word, String language) async =>
      wrong[word.toLowerCase()] ?? const [];

  @override
  void dispose() {}
}

List<String> _grammar(String line, [String lang = 'en']) => [
  for (final i in NoteGrammar.check(line, lang))
    _row(i.rule, i.text, i.suggestions),
];

String _row(ProofRule rule, String text, List<String> suggestions) =>
    '${rule.name} "$text" -> ${suggestions.join("|")}';

void main() {
  group('grammar rules', () {
    test('a doubled word is flagged, an allowed one is not', () {
      expect(_grammar('I saw the the cat'), [
        _row(ProofRule.repeatedWord, 'the the', ['the']),
      ]);
      expect(_grammar('She had had enough'), isEmpty);
      expect(_grammar('Hij zei dat dat klopt', 'nl'), isEmpty);
    });

    test('a / an follow the sound of the next word', () {
      expect(_grammar('I ate a apple'), [
        _row(ProofRule.article, 'a', ['an']),
      ]);
      expect(_grammar('It took an day'), [
        _row(ProofRule.article, 'an', ['a']),
      ]);
      expect(
        _grammar('An hour, a university, a European, an FBI agent'),
        isEmpty,
      );
      expect(_grammar('an unidentified object and a user'), isEmpty);
      expect(_grammar('We picked plan A in the end'), isEmpty);
    });

    test('a sentence starts with a capital, abbreviations excepted', () {
      expect(_grammar('It rained. we stayed in.'), [
        _row(ProofRule.capitalization, 'we', ['We']),
      ]);
      expect(
        _grammar('Bring fruit, e.g. apples. Also bread etc. and milk.'),
        isEmpty,
      );
      expect(_grammar('Wait... what happened?'), isEmpty);
    });

    test('a lone lowercase i is capitalised in English only', () {
      expect(_grammar("Yesterday i think i'm fine"), [
        _row(ProofRule.lowercaseI, 'i', ['I']),
        _row(ProofRule.lowercaseI, 'i', ['I']),
      ]);
      expect(_grammar('Ik zei i.p.v. dat', 'nl'), isEmpty);
    });

    test('spacing around punctuation', () {
      expect(_grammar('Hello  world'), [
        _row(ProofRule.doubleSpace, '  ', [' ']),
      ]);
      expect(_grammar('Hello , world'), [
        _row(ProofRule.spaceBeforePunctuation, ' ,', [',']),
      ]);
      expect(_grammar('Bonjour !', 'fr'), isEmpty);
      expect(_grammar('apples,pears'), [
        _row(ProofRule.missingSpace, ',', [', ']),
      ]);
      expect(_grammar('See https://a.example/x,y and 1,5 kg'), isEmpty);
    });

    test('common word mix-ups and agreement, case kept', () {
      expect(_grammar('You could of asked'), [
        _row(ProofRule.wordChoice, 'could of', ['could have']),
      ]);
      expect(_grammar('Better then before'), [
        _row(ProofRule.wordChoice, 'Better then', ['Better than']),
      ]);
      expect(
        _grammar('She would, of course, and he would of course too'),
        isEmpty,
      );
      expect(_grammar("He don't know"), [
        _row(ProofRule.agreement, "He don't", ["He doesn't"]),
      ]);
      expect(_grammar('Does she have time'), isEmpty);
      expect(_grammar('she have time'), [
        _row(ProofRule.agreement, 'she have', ['she has']),
      ]);
    });

    test('languages without spaces between words are left alone', () {
      expect(_grammar('我 我 喜欢', 'zh'), isEmpty);
    });
  });

  group('spelling', () {
    test('the built-in list works with no dictionary, keeping case', () async {
      final issues = await NoteSpelling.check(
        'Teh plan is definately done',
        'en',
        const NoSpellBackend(),
      );
      expect(
        [for (final i in issues) '${i.text}>${i.suggestions.join()}'],
        ['Teh>The', 'definately>definitely'],
      );
    });

    test('addresses, numbers, acronyms and code names are not words', () {
      expect(
        NoteSpelling.maskNonWords('see wrld.com/x NASA fooBar v2 #tag ok'),
        'see${' ' * 32}ok',
      );
    });

    test('the dictionary\'s findings come with suggestions', () async {
      final issues = await NoteSpelling.check(
        'Hello wrold and NASA',
        'en',
        _Dictionary({
          'wrold': ['world', 'wold'],
          'nasa': ['nausea'],
        }),
      );
      expect(issues.single.text, 'wrold');
      expect(issues.single.suggestions, ['world', 'wold']);
      expect(issues.single.kind, ProofKind.spelling);
    });

    test('a long pasted paragraph goes to the checker in pieces', () async {
      final backend = _Dictionary({
        'wrold': ['world'],
      });
      final line = List.filled(200, 'hello wrold').join(' ');
      final issues = await NoteSpelling.check(line, 'en', backend);
      expect(backend.checked.length, greaterThan(1));
      expect(
        backend.checked.every((c) => c.length <= NoteSpelling.chunkLength),
        isTrue,
      );
      expect(issues.length, 200);
      for (final issue in issues) {
        expect(line.substring(issue.start, issue.end), 'wrold');
      }
    });

    test('pieces end on whitespace and cover the whole text', () {
      final text = '${'a' * 390} ${'b' * 30} ${'c' * 900}';
      final chunks = NoteSpelling.chunksOf(text);
      expect(chunks.first.$1, 0);
      expect(chunks.last.$2, text.length);
      for (var i = 1; i < chunks.length; i++) {
        expect(chunks[i].$1, chunks[i - 1].$2);
      }
      expect(chunks[0], (0, 390));
      expect(text.substring(chunks.last.$1).trim(), 'c' * 900);
    });

    test('suggestions left out by the checker are fetched on request', () async {
      final backend = _Lazy();
      final reader = NoteProofreader(spelling: backend);
      final issues = await reader.check('Hello wrold', language: 'en');
      expect(issues.single.suggestionsPending, isTrue);
      expect(issues.single.suggestions, isEmpty);
      expect(backend.asked, isEmpty);
      expect(await reader.suggest('wrold', 'en'), ['world']);
      expect(backend.asked, ['wrold']);
    });
  });

  group('proofreader', () {
    test(
      'whole note: lines, own words, ignored words and skipped code',
      () async {
        final backend = _Dictionary({
          'wrold': ['world'],
          'kubectl': [],
        });
        final reader = NoteProofreader(spelling: backend);
        const text = 'Hello wrold\nrun kubectl now\nthe the end';
        final issues = await reader.check(
          text,
          language: 'en',
          words: {'Kubectl'},
          skip: [(start: 0, end: 0)],
        );
        expect(
          [for (final i in issues) (i.start, i.text)],
          [(6, 'wrold'), (28, 'the the')],
        );
        final ignored = await reader.check(
          text,
          language: 'en',
          words: {'kubectl'},
          ignored: {'WROLD'},
        );
        expect([for (final i in ignored) i.text], ['the the']);
        final skipped = await reader.check(
          text,
          language: 'en',
          words: {'kubectl'},
          skip: [(start: 6, end: 11)],
        );
        expect([for (final i in skipped) i.text], ['the the']);
      },
    );

    test('a long note reports its progress as it goes', () async {
      final backend = _Slow();
      final reader = NoteProofreader(spelling: backend);
      final text = List.generate(30, (i) => 'line $i wrold').join('\n');
      final progress = <int>[];
      final issues = await reader.check(
        text,
        language: 'en',
        onProgress: (found, checkedTo) {
          progress.add(checkedTo);
          for (final issue in found) {
            expect(issue.end, lessThanOrEqualTo(checkedTo));
          }
        },
      );
      expect(progress, isNotEmpty);
      expect(issues.length, 30);
    });

    test('each paragraph is checked once until it changes', () async {
      final backend = _Dictionary({});
      final reader = NoteProofreader(spelling: backend);
      await reader.check('one line\nanother', language: 'en');
      await reader.check('one line\nanother one', language: 'en');
      expect(backend.checked, ['one line', 'another', 'another one']);
    });

    test('a misspelling beats a grammar issue on the same words', () async {
      final reader = NoteProofreader(
        spelling: _Dictionary({
          'teh': ['the'],
        }),
      );
      final issues = await reader.check('It ended. teh end', language: 'en');
      expect(issues.single.rule, ProofRule.spelling);
    });

    test('issues follow edits and drop when their words change', () {
      const issue = ProofIssue(
        start: 6,
        text: 'wrold',
        rule: ProofRule.spelling,
      );
      expect(
        carryProofIssues([issue], 'Oh, hello wrold', (o) => o + 4).single.start,
        10,
      );
      expect(carryProofIssues([issue], 'Hello world', (o) => o), isEmpty);
      expect(carryProofIssues([issue], 'Hello wrolds', (o) => o), isEmpty);
    });
  });

  test('proofing prefs survive a round trip and default to on', () {
    const prefs = NoteViewPrefs(
      proofing: false,
      proofLanguage: 'nl',
      proofWords: ['luma'],
    );
    final back = NoteViewPrefs.fromJson(prefs.toJson());
    expect(back, prefs);
    expect(NoteViewPrefs.fromJson(const {}).proofing, isTrue);
    expect(NoteViewPrefs.fromJson(const {}).proofLanguage, isNull);
    expect(prefs.copyWith(proofLanguage: () => null).proofLanguage, isNull);
  });

  testWidgets('the editor underlines mistakes and fixes them from the pane', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final saved = <List<Map<String, Object?>>>[];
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
              content: 'Hello wrold. this is a apple.',
              updatedAt: DateTime(2026, 12, 1),
            ),
            onSave: (title, rich) => saved.add(rich),
            onClose: () {},
            onDelete: () {},
            proofreader: NoteProofreader(
              spelling: _Dictionary({
                'wrold': ['world', 'would'],
              }),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();

    expect(find.text('3 issues'), findsOneWidget);

    final wavy = <String, Color?>{};
    for (final text in tester.widgetList<RichText>(find.byType(RichText))) {
      text.text.visitChildren((span) {
        if (span is TextSpan &&
            span.style?.decorationStyle == TextDecorationStyle.wavy) {
          wavy[span.text ?? ''] = span.style?.decorationColor;
        }
        return true;
      });
    }
    expect(wavy, {
      'wrold': proofSpellingColor,
      'this': proofGrammarColor,
      'a': proofGrammarColor,
    });

    await tester.tap(find.byKey(const ValueKey('noteProofStatus')));
    await tester.pump();
    expect(find.byType(NoteProofPanel), findsOneWidget);
    expect(find.text('Possible misspelling'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(NoteProofPanel),
        matching: find.text('world'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();

    expect(NoteDocument.plainText(saved.last), 'Hello world. this is a apple.');
    expect(find.text('2 issues'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(NoteProofPanel),
        matching: find.text('an'),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(
      NoteDocument.plainText(saved.last),
      'Hello world. this is an apple.',
    );
  });

  testWidgets('the Review tab turns checking off and on', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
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
        home: Scaffold(
          body: NoteEditor(
            note: Note(
              id: 'n2',
              title: 'Draft',
              content: 'the the end',
              updatedAt: DateTime(2026, 12, 1),
            ),
            onSave: (_, _) {},
            onClose: () {},
            onDelete: () {},
            proofreader: NoteProofreader(spelling: _Dictionary({})),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(find.text('1 issue'), findsOneWidget);

    await tester.tap(find.text('Review'));
    await tester.pump();
    await tester.tap(find.text('Check as you type'));
    await tester.pump();
    await tester.pump();
    expect(find.text('1 issue'), findsNothing);

    await tester.tap(find.text('Check as you type'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    expect(find.text('1 issue'), findsOneWidget);
  });
}
