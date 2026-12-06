import 'dart:convert';
import 'dart:typed_data';

import '../chat/office/office_document.dart';
import '../chat/office/office_export.dart';
import 'note_document.dart';
import 'note_embeds.dart';
import 'note_markdown.dart';
import 'note_page_setup.dart';

/// The formats a note can be saved out of luma as.
enum NoteExportFormat {
  word(
    'docx',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  ),
  markdown('md', 'text/markdown'),
  text('txt', 'text/plain');

  const NoteExportFormat(this.extension, this.mimeType);

  final String extension;
  final String mimeType;
}

/// Writes a note to a file of [format]. Word documents keep the note's paper
/// size, orientation and margins, headings, lists, quotes, tables, pictures,
/// page breaks, page numbers and bold/italic. Markdown and plain text use
/// their respective text representations of the note.
abstract final class NoteExport {
  static Uint8List encode(
    NoteExportFormat format, {
    required String title,
    required List<NoteLine> lines,
    required NotePageSetup page,
  }) => switch (format) {
    NoteExportFormat.word => docx(title: title, lines: lines, page: page),
    NoteExportFormat.markdown => utf8.encode(
      [
        if (title.trim().isNotEmpty) '# ${title.trim()}\n',
        NoteMarkdown.fromLines(lines),
      ].join('\n'),
    ),
    NoteExportFormat.text => utf8.encode(
      [
        if (title.trim().isNotEmpty) '${title.trim()}\n',
        NoteDocument.plainText(NoteDocument.toOps(lines)),
      ].join('\n'),
    ),
  };

  /// A file name for the note: its title with the characters file systems
  /// refuse taken out, or `note` when it has none.
  static String fileName(String title, NoteExportFormat format) {
    final clean = title
        .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final base = clean.isEmpty
        ? 'note'
        : clean.length > 80
        ? clean.substring(0, 80).trim()
        : clean;
    return '$base.${format.extension}';
  }

  static Uint8List docx({
    required String title,
    required List<NoteLine> lines,
    required NotePageSetup page,
  }) {
    final blocks = <DocBlock>[
      if (title.trim().isNotEmpty)
        DocBlock(DocBlockType.heading, text: _escape(title.trim()), level: 1),
    ];
    final images = <String, Uint8List>{};
    for (final line in lines) {
      final embed = line.embed;
      if (embed != null) {
        if (embed.isPageBreak) {
          blocks.add(const DocBlock(DocBlockType.pageBreak));
        } else if (embed.isTable) {
          final table = embed.table;
          if (table != null) {
            blocks.add(DocBlock(DocBlockType.table, rows: table.rows));
          }
        } else if (embed.isImage) {
          final ext = _pictureExtension(embed.data);
          final bytes = NoteImages.bytesOf(embed.data);
          if (ext != null && bytes != null) {
            final name = 'picture${images.length + 1}.$ext';
            images[name] = bytes;
            blocks.add(DocBlock(DocBlockType.image, src: name));
          }
        }
        continue;
      }
      final text = _runs(line.spans);
      final level = line.indent.clamp(0, 2);
      if (line.header > 0) {
        blocks.add(
          DocBlock(
            DocBlockType.heading,
            text: text,
            level: line.header.clamp(1, 3),
          ),
        );
      } else if (line.list == 'bullet') {
        blocks.add(DocBlock(DocBlockType.bullet, text: text, level: level));
      } else if (line.list == 'ordered') {
        blocks.add(DocBlock(DocBlockType.numbered, text: text, level: level));
      } else if (line.isChecklist) {
        blocks.add(
          DocBlock(
            DocBlockType.paragraph,
            text: '${line.isChecked ? '☑' : '☐'} $text',
          ),
        );
      } else if (line.isQuote) {
        blocks.add(DocBlock(DocBlockType.quote, text: text));
      } else {
        blocks.add(DocBlock(DocBlockType.paragraph, text: text));
      }
    }
    final margins = page.marginTwips;
    return exportOfficeDocument(
      OfficeDocument(OfficeKind.docx, title: title.trim(), blocks: blocks),
      images: images,
      page: DocxPage(
        width: page.widthTwips,
        height: page.heightTwips,
        top: margins.top,
        right: margins.right,
        bottom: margins.bottom,
        left: margins.left,
        showPageNumbers: page.showPageNumbers,
      ),
    );
  }

  static String? _pictureExtension(String uri) {
    if (uri.startsWith('data:image/png')) return 'png';
    if (uri.startsWith('data:image/jpeg') || uri.startsWith('data:image/jpg')) {
      return 'jpg';
    }
    return null;
  }

  /// Asterisks in the text would read as emphasis markers to the exporter,
  /// so they become a look-alike that it leaves alone.
  static String _escape(String text) => text.replaceAll('*', '∗');

  /// A line's runs with `**bold**` and `*italic*` markers, the emphasis the
  /// Word exporter understands.
  static String _runs(List<NoteSpan> spans) {
    final out = StringBuffer();
    for (final span in spans) {
      final text = _escape(span.text);
      final core = text.trim();
      final a = span.attributes;
      final bold = a['bold'] == true;
      final italic = a['italic'] == true;
      if (core.isEmpty || (!bold && !italic)) {
        out.write(text);
        continue;
      }
      final lead = text.substring(0, text.length - text.trimLeft().length);
      final trail = text.substring(text.trimRight().length);
      out
        ..write(lead)
        ..write(bold ? '**$core**' : '*$core*')
        ..write(trail);
    }
    return out.toString();
  }
}
