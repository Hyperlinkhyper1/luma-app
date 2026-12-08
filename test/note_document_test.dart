import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:luma/features/notes/note_document.dart';
import 'package:luma/features/notes/note_embeds.dart';
import 'package:luma/features/notes/notes_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('pasted HTML line breaks', () {
    test('paragraphs run together get their breaks back', () {
      expect(
        NoteDocument.restoreBreaks(
          [
            {'insert': 'Hello '},
            {
              'insert': 'world',
              'attributes': {'bold': true},
            },
            {'insert': 'Second\n'},
          ],
          'Hello world\r\n\r\nSecond',
        ),
        [
          {'insert': 'Hello '},
          {
            'insert': 'world',
            'attributes': {'bold': true},
          },
          {'insert': '\n'},
          {'insert': 'Second\n'},
        ],
      );
    });

    test('a break inside one op splits it, a space becomes the break', () {
      expect(
        NoteDocument.restoreBreaks(
          [
            {'insert': 'One Two'},
            {'insert': 'Three\n'},
          ],
          'One\nTwo\n\nThree',
        ),
        [
          {'insert': 'One'},
          {'insert': '\n'},
          {'insert': 'Two'},
          {'insert': '\n'},
          {'insert': 'Three\n'},
        ],
      );
    });

    test('breaks the conversion kept are left alone', () {
      const ops = [
        {'insert': 'Title'},
        {
          'insert': '\n',
          'attributes': {'header': 1},
        },
        {'insert': 'a\tb\n'},
      ];
      expect(NoteDocument.restoreBreaks(ops, 'Title\na\tb'), same(ops));
    });

    test('texts that do not line up are not touched', () {
      const ops = [
        {'insert': 'Item oneItem two\n'},
      ];
      expect(
        NoteDocument.restoreBreaks(ops, '•\tItem one\n•\tItem two'),
        same(ops),
      );
    });
  });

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

  group('pictures and tables', () {
    const pixel =
        'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';
    final table = NoteTable([
      ['Name', 'Age'],
      ['Bob', '32'],
    ]).encode();
    final ops = <Map<String, Object?>>[
      {'insert': 'Before\n'},
      {
        'insert': {'image': pixel},
        'attributes': {'width': '50%'},
      },
      {
        'insert': '\n',
        'attributes': {'align': 'center'},
      },
      {
        'insert': {'note-table': table},
      },
      {'insert': '\nAfter\n'},
    ];

    test('each embed is one plain line the rest of the app can read', () {
      expect(
        NoteDocument.plainText(ops),
        'Before\n[image]\n[table: Name | Age; Bob | 32]\nAfter',
      );
    });

    test('normalising keeps the embeds, their width and alignment', () {
      final lines = NoteDocument.parse(NoteDocument.normalize(ops));
      expect(lines.map((l) => l.isEmbed), [false, true, true, false]);
      expect(lines[1].embed!.data, pixel);
      expect(lines[1].embed!.widthPercent, 50);
      expect(lines[1].align, 'center');
      expect(lines[2].embed!.table!.rows[1], ['Bob', '32']);
      expect(
        NoteDocument.normalize(NoteDocument.normalize(ops)),
        NoteDocument.normalize(ops),
      );
    });

    test('an embed beside text is moved onto its own line', () {
      final lines = NoteDocument.parse([
        {'insert': 'ab'},
        {
          'insert': {'image': pixel},
        },
        {'insert': 'cd\n'},
      ]);
      expect(lines.map((l) => l.isEmbed ? '<img>' : l.text), [
        'ab',
        '<img>',
        'cd',
      ]);
    });

    test('remote pictures, unknown embeds and bad tables are dropped', () {
      final lines = NoteDocument.parse([
        {
          'insert': {'image': 'https://tracker.example/pixel.png'},
        },
        {'insert': '\n'},
        {
          'insert': {'video': 'https://example.com/v.mp4'},
        },
        {'insert': '\n'},
        {
          'insert': {'note-table': 'not json'},
        },
        {'insert': 'text\n'},
      ]);
      expect(lines.any((l) => l.isEmbed), isFalse);
      expect(NoteDocument.plainText(NoteDocument.toOps(lines)), '\n\ntext');
    });

    test('a plain edit elsewhere keeps the embeds', () {
      final rich = NoteDocument.normalize(ops);
      final next = NoteDocument.reconcile(
        rich,
        'Before!\n[image]\n[table: Name | Age; Bob | 32]\nAfter\nmore',
      );
      final lines = NoteDocument.parse(next);
      expect(lines.map((l) => l.isEmbed), [false, true, true, false, false]);
      expect(lines.first.text, 'Before!');
      expect(lines.last.text, 'more');
    });

    test('rewriting an embed line in plain text makes it text', () {
      final rich = NoteDocument.normalize(ops);
      final next = NoteDocument.reconcile(
        rich,
        'Before\n[image]\nName is Bob\nAfter',
      );
      final lines = NoteDocument.parse(next);
      expect(lines[2].isEmbed, isFalse);
      expect(lines[2].text, 'Name is Bob');
      expect(lines[1].isEmbed, isTrue);
    });

    test('pasted fragments keep pictures but not remote ones', () {
      final cleaned = NoteDocument.cleanFragment([
        {'insert': 'x'},
        {
          'insert': {'image': pixel},
        },
        {
          'insert': {'image': 'http://example.com/a.png'},
        },
      ]);
      expect(cleaned, [
        {'insert': 'x'},
        {
          'insert': {'image': pixel},
        },
      ]);
    });

    test('tables stay rectangular as rows and columns change', () {
      var t = NoteTable.empty(2, 2);
      t = t.withCell(0, 1, 'b').insertColumn(1).insertRow(2);
      expect(t.rows, [
        ['', '', 'b'],
        ['', '', ''],
        ['', '', ''],
      ]);
      t = t.removeColumn(0).removeRow(0);
      expect(t.rowCount, 2);
      expect(t.columnCount, 2);
      expect(t.removeRow(0).removeRow(0).rowCount, 1);
      final ragged = NoteTable([
        ['a'],
        ['b', 'c\nd'],
      ]);
      expect(ragged.rows, [
        ['a', ''],
        ['b', 'c d'],
      ]);
      expect(
        NoteTable.tryParse(ragged.withHeader(false).encode())!.header,
        isFalse,
      );
    });
  });

  group('picture encoding', () {
    test('a small PNG is stored byte for byte', () {
      final png = img.encodePng(img.Image(width: 20, height: 10));
      final uri = NoteImages.encodeForNote(png)!;
      expect(uri, startsWith('data:image/png;base64,'));
      expect(base64Decode(uri.split(',').last), png);
      expect(NoteImages.bytesOf(uri), png);
    });

    test('a large photo is scaled down to fit', () {
      final photo = img.Image(width: 3200, height: 1800);
      for (final p in photo) {
        p
          ..r = p.x % 256
          ..g = p.y % 256
          ..b = (p.x * p.y) % 256;
      }
      final uri = NoteImages.encodeForNote(img.encodeJpg(photo))!;
      expect(uri, startsWith('data:image/jpeg;base64,'));
      final bytes = base64Decode(uri.split(',').last);
      expect(bytes.length, lessThanOrEqualTo(NoteImages.maxBytes));
      final decoded = img.decodeImage(bytes)!;
      expect(decoded.width, NoteImages.maxEdge);
      expect(decoded.height, 900);
    });

    test('anything that is not a PNG or JPEG is refused', () {
      expect(
        NoteImages.encodeForNote(Uint8List.fromList(utf8.encode('hi'))),
        isNull,
      );
      expect(
        NoteImages.encodeForNote(
          Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0, 0, 0, 0, 0]),
        ),
        isNull,
      );
    });
  });
}
