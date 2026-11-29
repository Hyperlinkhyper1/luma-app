import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/notes/note_document.dart';
import 'package:luma/features/notes/notes_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final formatted = <Map<String, Object?>>[
    {'insert': 'Groceries'},
    {
      'insert': '\n',
      'attributes': {'header': 1},
    },
    {
      'insert': 'milk',
      'attributes': {'bold': true},
    },
    {
      'insert': '\n',
      'attributes': {'list': 'unchecked'},
    },
    {'insert': 'eggs'},
    {
      'insert': '\n',
      'attributes': {'list': 'checked'},
    },
    {'insert': 'first'},
    {
      'insert': '\n',
      'attributes': {'list': 'ordered'},
    },
    {'insert': 'second'},
    {
      'insert': '\n',
      'attributes': {'list': 'ordered'},
    },
    {'insert': 'dot'},
    {
      'insert': '\n',
      'attributes': {'list': 'bullet'},
    },
    {
      'insert': 'red',
      'attributes': {'color': '#e53935'},
    },
    {'insert': ' tail\n'},
  ];

  test('plain text keeps the markers the rest of the app reads', () {
    expect(
      NoteDocument.plainText(formatted),
      'Groceries\n[ ] milk\n[x] eggs\n1. first\n2. second\n- dot\nred tail',
    );
  });

  test('plain text becomes checklist and bullet lines', () {
    final lines = NoteDocument.linesFromPlain('[ ] a\n[x] b\n- c\nplain');
    expect(lines.map((l) => l.list), ['unchecked', 'checked', 'bullet', null]);
    expect(lines.map((l) => l.text), ['a', 'b', 'c', 'plain']);
    expect(
      NoteDocument.plainText(NoteDocument.fromPlain('[ ] a\n[x] b\n- c\nplain')),
      '[ ] a\n[x] b\n- c\nplain',
    );
  });

  test('ticking a checkbox elsewhere keeps the line formatting', () {
    final plain = NoteDocument.plainText(formatted).replaceFirst(
      '[ ] milk',
      '[x] milk',
    );
    final merged = NoteDocument.reconcile(formatted, plain);
    final lines = NoteDocument.parse(merged);
    expect(lines[1].list, 'checked');
    expect(lines[1].spans.single.attributes, {'bold': true});
    expect(lines[0].header, 1);
    expect(lines[6].spans.first.attributes, {'color': '#e53935'});
    expect(NoteDocument.plainText(merged), plain);
  });

  test('inserted and edited lines leave the other lines alone', () {
    final plain = NoteDocument.plainText(formatted)
        .replaceFirst('[x] eggs', '[x] eggs\n[ ] bread')
        .replaceFirst('red tail', 'red tail end');
    final lines = NoteDocument.parse(
      NoteDocument.reconcile(formatted, plain),
    );
    expect(lines.map((l) => l.text), [
      'Groceries',
      'milk',
      'eggs',
      'bread',
      'first',
      'second',
      'dot',
      'red tail end',
    ]);
    expect(lines[0].header, 1);
    expect(lines[3].list, 'unchecked');
    expect(lines[4].list, 'ordered');
    expect(lines[7].spans.first.text, 'red');
    expect(lines[7].spans.first.attributes, {'color': '#e53935'});
  });

  test('renumbered list items still match their formatted lines', () {
    final plain = NoteDocument.plainText(formatted)
        .replaceFirst('1. first', '1. zero\n2. first')
        .replaceFirst('2. second', '3. second');
    final lines = NoteDocument.parse(
      NoteDocument.reconcile(formatted, plain),
    );
    expect(lines.where((l) => l.list == 'ordered').map((l) => l.text), [
      'zero',
      'first',
      'second',
    ]);
  });

  test('pasted fragments lose embeds and unrenderable values', () {
    final cleaned = NoteDocument.cleanFragment([
      {
        'insert': {'image': 'https://example.com/cat.png'},
      },
      {
        'insert': 'Hello',
        'attributes': {
          'size': '12pt',
          'color': 'rgb(255, 0, 0)',
          'background': 'mauve',
          'width': '200',
        },
      },
    ]);
    expect(cleaned, [
      {
        'insert': 'Hello',
        'attributes': {'size': '16', 'color': '#ff0000'},
      },
    ]);
  });

  test('a formatted note edited as plain text keeps its formatting', () async {
    final repo = NotesRepository.instance;
    await repo.importData([
      Note(
        id: 'plain',
        title: '',
        content: '',
        updatedAt: DateTime(2026, 1, 1),
      ).toJson(),
    ]);
    await repo.update('plain', title: 'List', rich: formatted);
    await repo.update(
      'plain',
      content: repo.notes.single.content.replaceFirst('[ ] milk', '[x] milk'),
    );
    final saved = repo.notes.single;
    expect(saved.content, startsWith('Groceries\n[x] milk\n'));
    final lines = NoteDocument.parse(saved.rich!);
    expect(lines[1].isChecked, isTrue);
    expect(lines[1].spans.single.attributes, {'bold': true});
  });

  test('a note synced back without formatting keeps the local formatting', () async {
    final repo = NotesRepository.instance;
    await repo.importData([
      Note(
        id: 'n',
        title: 'List',
        content: NoteDocument.plainText(formatted),
        updatedAt: DateTime(2026, 1, 1),
        rich: NoteDocument.normalize(formatted),
      ).toJson(),
    ]);
    await repo.importData([
      {
        'id': 'n',
        'title': 'List',
        'content': NoteDocument.plainText(formatted).replaceFirst('[x] eggs', '[ ] eggs'),
        'updatedAt': DateTime(2026, 1, 2).toIso8601String(),
      },
    ]);
    final lines = NoteDocument.parse(repo.notes.single.rich!);
    expect(lines[0].header, 1);
    expect(lines[2].list, 'unchecked');
    expect(lines[1].spans.single.attributes, {'bold': true});
  });
}
