import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/notes/note_document.dart';
import 'package:luma/features/notes/note_export.dart';
import 'package:luma/features/notes/note_page_setup.dart';
import 'package:luma/features/notes/note_text_case.dart';
import 'package:luma/features/notes/note_view.dart';
import 'package:luma/features/notes/notes_repository.dart';

void main() {
  group('NotePageSetup', () {
    test('A4 portrait is 210 × 297 mm at 96 px per inch', () {
      const a4 = NotePageSetup();
      expect(a4.widthPx, closeTo(793.7, 0.1));
      expect(a4.heightPx, closeTo(1122.5, 0.1));
      expect(a4.dimensions, '21 × 29.7 cm');
      expect(a4.marginsPx.left, 96);
    });

    test('landscape swaps the sides and US paper reads in inches', () {
      const letter = NotePageSetup(size: NotePaperSize.letter, landscape: true);
      expect(letter.widthPx, closeTo(1056, 0.1));
      expect(letter.heightPx, closeTo(816, 0.1));
      expect(letter.dimensions, '11 × 8.5 in');
      expect(letter.widthTwips, 15840);
    });

    test('A3 is twice A5 and the margins presets differ', () {
      const a3 = NotePageSetup(size: NotePaperSize.a3);
      const a5 = NotePageSetup(size: NotePaperSize.a5);
      expect(
        a3.widthMm * a3.heightMm,
        closeTo(4 * a5.widthMm * a5.heightMm, 600),
      );
      const wide = NotePageSetup(margins: NoteMargins.wide);
      expect(wide.marginsPx.left, 192);
      expect(wide.marginsPx.top, 96);
    });

    test('round-trips through JSON and falls back on junk', () {
      const setup = NotePageSetup(
        size: NotePaperSize.b5,
        landscape: true,
        margins: NoteMargins.narrow,
        showPageNumbers: true,
      );
      expect(NotePageSetup.fromJson(setup.toJson()), setup);
      expect(setup.copyWith(landscape: false).showPageNumbers, isTrue);
      final unnumbered = setup.copyWith(showPageNumbers: false);
      expect(NotePageSetup.fromJson(unnumbered.toJson()), unnumbered);
      expect(unnumbered, isNot(setup));
      expect(
        NotePageSetup.fromJson({'size': 'a9', 'margins': 7}),
        const NotePageSetup(),
      );
      expect(NotePageSetup.fromJson(null), const NotePageSetup());
    });

    test('the last new-note size is a view preference', () {
      const prefs = NoteViewPrefs(
        newPage: NotePageSetup(size: NotePaperSize.a3),
        showRuler: true,
        showNavigation: true,
      );
      final back = NoteViewPrefs.fromJson(
        jsonDecode(jsonEncode(prefs.toJson())) as Map<String, Object?>,
      );
      expect(back, prefs);
      expect(NoteViewPrefs.fromJson(const {}).newPage, const NotePageSetup());
    });
  });

  group('Note page', () {
    setUp(() => NotesRepository.instance.importData(<Object?>[]));

    test('is saved with the note and kept across older re-exports', () async {
      final repo = NotesRepository.instance;
      await repo.importData([
        Note(
          id: 'essay',
          title: 'Essay',
          content: '',
          updatedAt: DateTime(2026),
          page: const NotePageSetup(size: NotePaperSize.a5),
        ).toJson(),
      ]);
      final note = repo.notes.single;
      expect(repo.notes.single.page?.size, NotePaperSize.a5);
      expect(note.toJson()['page'], {
        'size': 'a5',
        'landscape': false,
        'margins': 'normal',
      });

      await repo.update(note.id, title: 'Essay 2');
      expect(repo.notes.single.page?.size, NotePaperSize.a5);

      final old = repo.notes.single.toJson()..remove('page');
      await repo.importData([old]);
      expect(repo.notes.single.page?.size, NotePaperSize.a5);

      await repo.update(
        note.id,
        page: const NotePageSetup(
          size: NotePaperSize.legal,
          landscape: true,
          showPageNumbers: true,
        ),
      );
      expect(repo.notes.single.page?.landscape, isTrue);
      final synced = Note.fromJson(repo.notes.single.toJson());
      expect(synced.page?.showPageNumbers, isTrue);
    });

    test('a note from before page sizes has none', () {
      final note = Note.fromJson({
        'id': '1',
        'title': '',
        'content': 'hi',
        'updatedAt': DateTime(2026).toIso8601String(),
      });
      expect(note.page, isNull);
      expect(note.toJson().containsKey('page'), isFalse);
    });
  });

  group('changeNoteCase', () {
    test('upper, lower and toggle', () {
      expect(changeNoteCase(['Hello ', 'World'], NoteTextCase.upper), [
        'HELLO ',
        'WORLD',
      ]);
      expect(changeNoteCase(['Hello World'], NoteTextCase.lower), [
        'hello world',
      ]);
      expect(changeNoteCase(['Hello World'], NoteTextCase.toggle), [
        'hELLO wORLD',
      ]);
    });

    test('capitalize carries word starts across runs', () {
      expect(
        changeNoteCase([
          'the qu',
          'ick fox don',
          "'t stop",
        ], NoteTextCase.capitalize),
        ['The Qu', 'ick Fox Don', "'t Stop"],
      );
    });

    test('sentence case capitalises after . ! ? and new lines', () {
      expect(
        changeNoteCase([
          'HELLO THERE. HOW ARE YOU?\nFINE',
        ], NoteTextCase.sentence),
        ['Hello there. How are you?\nFine'],
      );
      expect(
        changeNoteCase(['WORLD'], NoteTextCase.sentence, sentenceStart: false),
        ['world'],
      );
    });
  });

  group('NoteExport', () {
    final lines = NoteDocument.parse([
      {'insert': 'Intro'},
      {
        'insert': '\n',
        'attributes': {'header': 1},
      },
      {'insert': 'Some '},
      {
        'insert': 'bold',
        'attributes': {'bold': true},
      },
      {'insert': ' 2*3\nitem'},
      {
        'insert': '\n',
        'attributes': {'list': 'bullet'},
      },
    ]);

    test('a Word file carries the paper size, orientation and margins', () {
      final bytes = NoteExport.docx(
        title: 'My note',
        lines: lines,
        page: const NotePageSetup(
          size: NotePaperSize.a5,
          landscape: true,
          margins: NoteMargins.narrow,
        ),
      );
      final archive = ZipDecoder().decodeBytes(bytes);
      final xml = utf8.decode(
        archive.findFile('word/document.xml')!.content as List<int>,
      );
      expect(
        xml,
        contains('<w:pgSz w:w="11906" w:h="8391" w:orient="landscape"/>'),
      );
      expect(xml, contains('w:top="720" w:right="720"'));
      expect(xml, contains('Heading1'));
      expect(xml, contains('<w:b/>'));
      expect(xml, contains('2∗3'));
      expect(xml, contains('<w:numId w:val="1"/>'));
      expect(xml, isNot(contains('footerReference')));
      expect(archive.findFile('word/footer1.xml'), isNull);
    });

    test('Word page numbers are native fields in a centered footer', () {
      final bytes = NoteExport.docx(
        title: '',
        lines: lines,
        page: const NotePageSetup(
          showPageNumbers: true,
          margins: NoteMargins.narrow,
        ),
      );
      final archive = ZipDecoder().decodeBytes(bytes);
      String xml(String path) =>
          utf8.decode(archive.findFile(path)!.content as List<int>);

      expect(
        xml('word/document.xml'),
        contains('<w:footerReference w:type="default" r:id="rIdPageNumbers"/>'),
      );
      expect(xml('word/document.xml'), contains('w:footer="360"'));
      expect(
        xml('word/_rels/document.xml.rels'),
        contains('/relationships/footer" Target="footer1.xml"'),
      );
      expect(
        xml('[Content_Types].xml'),
        contains('word/footer1.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.footer+xml"'),
      );
      final footer = xml('word/footer1.xml');
      expect(footer, contains('<w:jc w:val="center"/>'));
      expect(footer, contains('<w:fldSimple w:instr="PAGE"'));
    });

    test('manual page breaks survive normalization and export in order', () {
      const page = NotePageSetup();
      final ops = NoteDocument.normalize([
        {'insert': 'First page\n'},
        {
          'insert': {NoteEmbed.pageBreakType: NoteEmbed.pageBreakData},
        },
        {'insert': '\n'},
        {
          'insert': {NoteEmbed.pageBreakType: NoteEmbed.pageBreakData},
        },
        {'insert': '\nThird page\n'},
      ]);
      final lines = NoteDocument.parse(ops);
      expect(
        lines.where((line) => line.embed?.isPageBreak ?? false),
        hasLength(2),
      );

      final bytes = NoteExport.docx(title: '', lines: lines, page: page);
      final archive = ZipDecoder().decodeBytes(bytes);
      final xml = utf8.decode(
        archive.findFile('word/document.xml')!.content as List<int>,
      );
      const breakParagraph = '<w:p><w:r><w:br w:type="page"/></w:r></w:p>';
      expect(
        xml,
        contains(
          'First page</w:t></w:r></w:p>'
          '$breakParagraph$breakParagraph'
          '<w:p><w:r><w:t xml:space="preserve">Third page',
        ),
      );

      for (final format in [NoteExportFormat.text, NoteExportFormat.markdown]) {
        final output = utf8.decode(
          NoteExport.encode(format, title: '', lines: lines, page: page),
        );
        expect(output, 'First page\n[page break]\n[page break]\nThird page');
      }
    });

    test('Markdown and text start with the title', () {
      final md = utf8.decode(
        NoteExport.encode(
          NoteExportFormat.markdown,
          title: 'My note',
          lines: lines,
          page: const NotePageSetup(),
        ),
      );
      expect(md, startsWith('# My note\n\n# Intro\nSome **bold** 2*3\n- item'));
      final txt = utf8.decode(
        NoteExport.encode(
          NoteExportFormat.text,
          title: '',
          lines: lines,
          page: const NotePageSetup(),
        ),
      );
      expect(txt, 'Intro\nSome bold 2*3\n- item');
    });

    test('file names drop characters file systems refuse', () {
      expect(
        NoteExport.fileName('Plan: Q1/Q2 <draft>?', NoteExportFormat.word),
        'Plan Q1 Q2 draft.docx',
      );
      expect(NoteExport.fileName('   ', NoteExportFormat.text), 'note.txt');
    });
  });
}
