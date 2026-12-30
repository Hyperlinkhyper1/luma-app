import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:archive/archive.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:xml/xml.dart';

import '../data/storymaker_database.dart';
import 'book_model.dart';
import 'story_text.dart';

/// Compiles a [StoryBook] and its ordered [StoryChapter]s into `.docx`, `.pdf`,
/// `.md`, or `.txt`.
abstract final class BookCompiler {
  static Uint8List compile({
    required StoryBook book,
    required List<StoryChapter> chapters,
    required BookExportFormat format,
    BookFont? font,
  }) {
    final chosenFont = font ?? BookFont.parse(book.font);
    return switch (format) {
      BookExportFormat.docx => _compileDocx(book, chapters, chosenFont),
      BookExportFormat.pdf => _compilePdf(book, chapters, chosenFont),
      BookExportFormat.markdown => Uint8List.fromList(
        utf8.encode(toMarkdown(book, chapters)),
      ),
      BookExportFormat.txt => Uint8List.fromList(
        utf8.encode(toPlainText(book, chapters)),
      ),
    };
  }

  /// Replaces `[[Entry]]` and `[[Entry|Label]]` with plain readable text.
  static String stripLinks(String text) => text.replaceAllMapped(
    storyLinkPattern,
    (m) => (m[2] ?? m[1]!).trim(),
  );

  static String toMarkdown(StoryBook book, List<StoryChapter> chapters) {
    final out = StringBuffer()..writeln('# ${book.title}');
    if (book.subtitle.trim().isNotEmpty) {
      out
        ..writeln()
        ..writeln('*${book.subtitle.trim()}*');
    }
    for (final ch in chapters) {
      out.writeln();
      if (ch.isPart) {
        out.writeln('## ${ch.title}');
      } else {
        out.writeln('### ${ch.title}');
      }
      final body = stripLinks(ch.body).trim();
      if (body.isNotEmpty) {
        out
          ..writeln()
          ..writeln(body);
      }
    }
    return '${out.toString().trimRight()}\n';
  }

  static String toPlainText(StoryBook book, List<StoryChapter> chapters) {
    final out = StringBuffer()..writeln(book.title.toUpperCase());
    if (book.subtitle.trim().isNotEmpty) {
      out.writeln(book.subtitle.trim());
    }
    for (final ch in chapters) {
      out
        ..writeln()
        ..writeln(ch.isPart ? '=== ${ch.title} ===' : ch.title)
        ..writeln();
      for (final block in StoryText.parse(ch.body)) {
        final line = block.spans.map((s) => s.text).join();
        switch (block.kind) {
          case StoryBlockKind.heading:
            out
              ..writeln(line.toUpperCase())
              ..writeln();
          case StoryBlockKind.bullet:
            out.writeln('  • $line');
          case StoryBlockKind.quote:
            out
              ..writeln('    "$line"')
              ..writeln();
          case StoryBlockKind.paragraph:
            out
              ..writeln(line)
              ..writeln();
        }
      }
    }
    return '${out.toString().trimRight()}\n';
  }

  static Uint8List _compileDocx(
    StoryBook book,
    List<StoryChapter> chapters,
    BookFont font,
  ) {
    final archive = Archive();

    void addXml(String path, String xml) {
      final bytes = utf8.encode(xml);
      archive.addFile(ArchiveFile(path, bytes.length, bytes));
    }

    addXml('[Content_Types].xml', _contentTypesXml);
    addXml('_rels/.rels', _relsXml);
    addXml('word/_rels/document.xml.rels', _documentRelsXml);
    addXml('word/styles.xml', _stylesXml(font.docxName));
    addXml('word/document.xml', _documentXml(book, chapters, font.docxName));

    final encoded = ZipEncoder().encode(archive);
    return Uint8List.fromList(encoded);
  }

  static String _documentXml(
    StoryBook book,
    List<StoryChapter> chapters,
    String fontName,
  ) {
    const wNs = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';
    final builder = XmlBuilder();
    builder.processing('xml', 'version="1.0" encoding="UTF-8" standalone="yes"');
    builder.element(
      'w:document',
      namespaceUris: {'w': wNs},
      nest: () {
        builder.element(
          'w:body',
          nest: () {
            void writeRun(
              String text, {
              bool bold = false,
              bool italic = false,
              int? halfPoints,
              String? color,
            }) {
              builder.element(
                'w:r',
                nest: () {
                  builder.element(
                    'w:rPr',
                    nest: () {
                      builder.element(
                        'w:rFonts',
                        attributes: {
                          'w:ascii': fontName,
                          'w:hAnsi': fontName,
                          'w:cs': fontName,
                        },
                      );
                      if (bold) builder.element('w:b');
                      if (italic) builder.element('w:i');
                      if (halfPoints != null) {
                        builder.element(
                          'w:sz',
                          attributes: {'w:val': '$halfPoints'},
                        );
                        builder.element(
                          'w:szCs',
                          attributes: {'w:val': '$halfPoints'},
                        );
                      }
                      if (color != null) {
                        builder.element(
                          'w:color',
                          attributes: {'w:val': color},
                        );
                      }
                    },
                  );
                  builder.element(
                    'w:t',
                    attributes: {'xml:space': 'preserve'},
                    nest: text,
                  );
                },
              );
            }

            void writeParagraph(
              List<StorySpan> spans, {
              String? style,
              bool pageBreakBefore = false,
              bool quote = false,
              bool bullet = false,
            }) {
              builder.element(
                'w:p',
                nest: () {
                  builder.element(
                    'w:pPr',
                    nest: () {
                      if (style != null) {
                        builder.element(
                          'w:pStyle',
                          attributes: {'w:val': style},
                        );
                      }
                      if (pageBreakBefore) {
                        builder.element('w:pageBreakBefore');
                      }
                      if (quote) {
                        builder.element(
                          'w:ind',
                          attributes: {'w:left': '720', 'w:right': '720'},
                        );
                      } else if (bullet) {
                        builder.element(
                          'w:ind',
                          attributes: {'w:left': '540', 'w:hanging': '260'},
                        );
                      }
                    },
                  );
                  if (bullet) writeRun('•  ');
                  for (final span in spans) {
                    final lines = span.text.split('\n');
                    for (var i = 0; i < lines.length; i++) {
                      if (i > 0) {
                        builder.element(
                          'w:r',
                          nest: () => builder.element('w:br'),
                        );
                      }
                      writeRun(
                        lines[i],
                        bold: span.bold,
                        italic: span.italic || quote,
                      );
                    }
                  }
                },
              );
            }

            // Title & subtitle
            writeParagraph([StorySpan(book.title)], style: 'Title');
            if (book.subtitle.trim().isNotEmpty) {
              writeParagraph([
                StorySpan(book.subtitle.trim(), italic: true),
              ], style: 'Subtitle');
            }

            var wroteFirstSection = false;
            for (final ch in chapters) {
              writeParagraph(
                [StorySpan(ch.title)],
                style: ch.isPart ? 'Heading1' : 'Heading2',
                pageBreakBefore: wroteFirstSection,
              );
              wroteFirstSection = true;
              for (final block in StoryText.parse(ch.body)) {
                switch (block.kind) {
                  case StoryBlockKind.heading:
                    writeParagraph(block.spans, style: 'Heading3');
                  case StoryBlockKind.bullet:
                    writeParagraph(block.spans, bullet: true);
                  case StoryBlockKind.quote:
                    writeParagraph(block.spans, quote: true);
                  case StoryBlockKind.paragraph:
                    writeParagraph(block.spans);
                }
              }
            }

            builder.element(
              'w:sectPr',
              nest: () {
                builder.element(
                  'w:pgSz',
                  attributes: {'w:w': '12240', 'w:h': '15840'},
                );
                builder.element(
                  'w:pgMar',
                  attributes: {
                    'w:top': '1440',
                    'w:right': '1440',
                    'w:bottom': '1440',
                    'w:left': '1440',
                  },
                );
              },
            );
          },
        );
      },
    );
    return builder.buildDocument().toXmlString();
  }

  static Uint8List _compilePdf(
    StoryBook book,
    List<StoryChapter> chapters,
    BookFont font,
  ) {
    final doc = PdfDocument();
    final family = switch (font) {
      BookFont.serif => PdfFontFamily.timesRoman,
      BookFont.sans => PdfFontFamily.helvetica,
      BookFont.mono => PdfFontFamily.courier,
    };
    final titleFont = PdfStandardFont(family, 24, style: PdfFontStyle.bold);
    final subtitleFont = PdfStandardFont(
      family,
      13,
      style: PdfFontStyle.italic,
    );
    final partFont = PdfStandardFont(family, 18, style: PdfFontStyle.bold);
    final chapterFont = PdfStandardFont(family, 16, style: PdfFontStyle.bold);
    final headingFont = PdfStandardFont(family, 13, style: PdfFontStyle.bold);
    final bodyFont = PdfStandardFont(family, 11.5);
    final quoteFont = PdfStandardFont(family, 11.5, style: PdfFontStyle.italic);

    final format = PdfLayoutFormat(layoutType: PdfLayoutType.paginate);

    var page = doc.pages.add();
    var y = 24.0;
    final width = page.getClientSize().width;

    PdfLayoutResult drawText(
      String text,
      PdfFont pdfFont, {
      double left = 0,
      double gapAfter = 10,
      PdfPage? onPage,
      double? startY,
    }) {
      final p = onPage ?? page;
      final top = startY ?? y;
      final element = PdfTextElement(text: text, font: pdfFont);
      final result = element.draw(
        page: p,
        bounds: Rect.fromLTWH(left, top, width - left, 0),
        format: format,
      )!;
      page = result.page;
      y = result.bounds.bottom + gapAfter;
      return result;
    }

    drawText(_pdfSafe(book.title), titleFont, gapAfter: 8);
    if (book.subtitle.trim().isNotEmpty) {
      drawText(_pdfSafe(book.subtitle.trim()), subtitleFont, gapAfter: 20);
    } else {
      y += 12;
    }

    for (var i = 0; i < chapters.length; i++) {
      final ch = chapters[i];
      if (i > 0) {
        page = doc.pages.add();
        y = 12;
      }
      drawText(
        _pdfSafe(ch.title),
        ch.isPart ? partFont : chapterFont,
        gapAfter: 14,
      );
      for (final block in StoryText.parse(ch.body)) {
        final text = _pdfSafe(block.spans.map((s) => s.text).join());
        if (text.trim().isEmpty) continue;
        switch (block.kind) {
          case StoryBlockKind.heading:
            drawText(text, headingFont, gapAfter: 8);
          case StoryBlockKind.bullet:
            drawText('• $text', bodyFont, left: 16, gapAfter: 6);
          case StoryBlockKind.quote:
            drawText(text, quoteFont, left: 22, gapAfter: 10);
          case StoryBlockKind.paragraph:
            drawText(text, bodyFont, gapAfter: 10);
        }
      }
    }

    final bytes = Uint8List.fromList(doc.saveSync());
    doc.dispose();
    return bytes;
  }

  /// Syncfusion's built-in standard PDF fonts use WinAnsi encoding.
  static String _pdfSafe(String text) => text
      .replaceAll('\u2018', "'")
      .replaceAll('\u2019', "'")
      .replaceAll('\u201C', '"')
      .replaceAll('\u201D', '"')
      .replaceAll('\u2014', '--')
      .replaceAll('\u2013', '-')
      .replaceAll('\u2026', '...');

  static const _contentTypesXml =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
      '<Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>'
      '</Types>';

  static const _relsXml =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
      '</Relationships>';

  static const _documentRelsXml =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>'
      '</Relationships>';

  static String _stylesXml(String fontName) =>
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
      '<w:docDefaults>'
      '<w:rPrDefault><w:rPr>'
      '<w:rFonts w:ascii="$fontName" w:hAnsi="$fontName" w:cs="$fontName"/>'
      '<w:sz w:val="24"/><w:szCs w:val="24"/>'
      '</w:rPr></w:rPrDefault>'
      '<w:pPrDefault><w:pPr>'
      '<w:spacing w:after="160" w:line="320" w:lineRule="auto"/>'
      '</w:pPr></w:pPrDefault>'
      '</w:docDefaults>'
      '<w:style w:type="paragraph" w:styleId="Title">'
      '<w:name w:val="Title"/>'
      '<w:pPr><w:spacing w:before="240" w:after="120"/></w:pPr>'
      '<w:rPr><w:b/><w:sz w:val="48"/><w:szCs w:val="48"/></w:rPr>'
      '</w:style>'
      '<w:style w:type="paragraph" w:styleId="Subtitle">'
      '<w:name w:val="Subtitle"/>'
      '<w:pPr><w:spacing w:after="360"/></w:pPr>'
      '<w:rPr><w:i/><w:sz w:val="26"/><w:szCs w:val="26"/><w:color w:val="666666"/></w:rPr>'
      '</w:style>'
      '<w:style w:type="paragraph" w:styleId="Heading1">'
      '<w:name w:val="heading 1"/>'
      '<w:pPr><w:spacing w:before="360" w:after="200"/></w:pPr>'
      '<w:rPr><w:b/><w:sz w:val="36"/><w:szCs w:val="36"/></w:rPr>'
      '</w:style>'
      '<w:style w:type="paragraph" w:styleId="Heading2">'
      '<w:name w:val="heading 2"/>'
      '<w:pPr><w:spacing w:before="280" w:after="180"/></w:pPr>'
      '<w:rPr><w:b/><w:sz w:val="32"/><w:szCs w:val="32"/></w:rPr>'
      '</w:style>'
      '<w:style w:type="paragraph" w:styleId="Heading3">'
      '<w:name w:val="heading 3"/>'
      '<w:pPr><w:spacing w:before="200" w:after="120"/></w:pPr>'
      '<w:rPr><w:b/><w:sz w:val="26"/><w:szCs w:val="26"/></w:rPr>'
      '</w:style>'
      '</w:styles>';
}
