import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:xml/xml.dart';

/// Pure-Dart extraction helpers for the File Viewer plugin. Every function is
/// top-level and takes/returns sendable values so it can run via [compute].

/// Identifiers carried as the message of the [FormatException]s thrown here.
/// They run in a background isolate with no UI language, so the page maps each
/// one to a localised sentence.
abstract final class DocumentErrorCode {
  static const notWordDocument = 'not-word-document';
  static const noDocumentBody = 'no-document-body';
  static const noWorksheets = 'no-worksheets';
  static const fileTooLarge = 'file-too-large';
}

const int _maxZipEntries = 4096;
const int _maxZipPartBytes = 32 * 1024 * 1024;
const int _maxZipTotalBytes = 128 * 1024 * 1024;
const int _maxXlsxCols = 2048;
const int _maxXlsxCells = 500000;

Archive _decodeBoundedArchive(Uint8List bytes) {
  final archive = ZipDecoder().decodeBytes(bytes);
  if (archive.files.length > _maxZipEntries) {
    throw const FormatException(DocumentErrorCode.fileTooLarge);
  }
  var total = 0;
  for (final file in archive.files) {
    if (file.isSymbolicLink) continue;
    if (file.size < 0 || file.size > _maxZipPartBytes) {
      throw const FormatException(DocumentErrorCode.fileTooLarge);
    }
    total += file.size;
    if (total > _maxZipTotalBytes) {
      throw const FormatException(DocumentErrorCode.fileTooLarge);
    }
  }
  return archive;
}

Uint8List _readArchiveFileBytes(ArchiveFile file) {
  if (file.isSymbolicLink) {
    throw const FormatException(DocumentErrorCode.fileTooLarge);
  }
  final raw = file.content as List<int>;
  if (raw.length > _maxZipPartBytes) {
    throw const FormatException(DocumentErrorCode.fileTooLarge);
  }
  return Uint8List.fromList(raw);
}

// ---- PDF --------------------------------------------------------------------

/// Extracts the text of every page of a PDF. Pages with no extractable text
/// (scanned pages, pure images) come back as empty strings.
List<String> extractPdfPages(Uint8List bytes) {
  final document = PdfDocument(inputBytes: bytes);
  try {
    final extractor = PdfTextExtractor(document);
    return [
      for (var i = 0; i < document.pages.count; i++)
        extractor.extractText(startPageIndex: i, endPageIndex: i).trim(),
    ];
  } finally {
    document.dispose();
  }
}

// ---- DOCX -------------------------------------------------------------------

/// One paragraph of a Word document with just enough styling to render a
/// readable approximation: heading level (0 = body), bold, list bullets, and
/// any pictures embedded in the paragraph.
class DocxParagraph {
  const DocxParagraph({
    required this.text,
    this.headingLevel = 0,
    this.bold = false,
    this.bullet = false,
    this.images = const [],
  });

  final String text;
  final int headingLevel;
  final bool bold;
  final bool bullet;

  /// Decoded-format image bytes (png/jpg/...) embedded in this paragraph.
  final List<Uint8List> images;
}

/// Resolves `r:embed` relationship ids to image bytes inside the docx zip.
class _DocxMedia {
  _DocxMedia(this._relTargets, this._files);

  /// Relationship id -> target path (e.g. "media/image1.png").
  final Map<String, String> _relTargets;

  /// Archive path -> file, for every entry in the zip.
  final Map<String, ArchiveFile> _files;

  static const _renderableExts = {'.png', '.jpg', '.jpeg', '.gif', '.bmp', '.webp'};

  Uint8List? resolve(String relId) {
    final target = _relTargets[relId];
    if (target == null) return null;
    final path =
        target.startsWith('/') ? target.substring(1) : 'word/$target';
    final dot = path.lastIndexOf('.');
    final ext = dot < 0 ? '' : path.substring(dot).toLowerCase();
    // Flutter can't decode Office vector formats like .emf/.wmf — skip them.
    if (!_renderableExts.contains(ext)) return null;
    final file = _files[path];
    if (file == null || file.isSymbolicLink) return null;
    if (file.size < 0 || file.size > _maxZipPartBytes) return null;
    final bytes = _readArchiveFileBytes(file);
    return bytes;
  }
}

/// Reads `word/document.xml` out of the docx zip and flattens it into styled
/// paragraphs. Tables are included row by row with cells joined by tabs, and
/// embedded pictures are attached to the paragraph they appear in.
List<DocxParagraph> extractDocxParagraphs(Uint8List bytes) {
  final archive = _decodeBoundedArchive(bytes);
  final files = {
    for (final f in archive.files)
      if (!f.isSymbolicLink) f.name: f,
  };

  final entry = files['word/document.xml'];
  if (entry == null) {
    throw const FormatException(DocumentErrorCode.notWordDocument);
  }

  // Relationships map image ids used in the body to files under word/media/.
  final relTargets = <String, String>{};
  final rels = files['word/_rels/document.xml.rels'];
  if (rels != null) {
    final relDoc = XmlDocument.parse(utf8.decode(_readArchiveFileBytes(rels)));
    for (final rel in relDoc.findAllElements('Relationship')) {
      final id = rel.getAttribute('Id');
      final target = rel.getAttribute('Target');
      if (id != null && target != null) relTargets[id] = target;
    }
  }
  final media = _DocxMedia(relTargets, files);

  final doc = XmlDocument.parse(utf8.decode(_readArchiveFileBytes(entry)));
  final body = doc.findAllElements('w:body').firstOrNull;
  if (body == null) {
    throw const FormatException(DocumentErrorCode.noDocumentBody);
  }

  final paragraphs = <DocxParagraph>[];
  for (final el in body.childElements) {
    if (el.name.qualified == 'w:p') {
      paragraphs.add(_parseParagraph(el, media));
    } else if (el.name.qualified == 'w:tbl') {
      for (final row in el.findAllElements('w:tr')) {
        final cells = [
          for (final cell in row.findElements('w:tc'))
            cell.findAllElements('w:p').map(_paragraphText).join(' ').trim(),
        ];
        paragraphs.add(DocxParagraph(text: cells.join('\t')));
      }
    }
  }
  return paragraphs;
}

DocxParagraph _parseParagraph(XmlElement p, _DocxMedia media) {
  final props = p.getElement('w:pPr');
  final styleId = props?.getElement('w:pStyle')?.getAttribute('w:val') ?? '';

  var headingLevel = 0;
  final match = RegExp(r'^(?:Heading|Kop|Titre|berschrift)(\d)$',
          caseSensitive: false)
      .firstMatch(styleId);
  if (match != null) {
    headingLevel = int.parse(match.group(1)!).clamp(1, 6);
  } else if (styleId.toLowerCase() == 'title') {
    headingLevel = 1;
  }

  final bullet = props?.getElement('w:numPr') != null;

  // Treat the paragraph as bold when every non-empty run is bold.
  final runs = p.findAllElements('w:r').toList();
  var bold = runs.isNotEmpty;
  for (final r in runs) {
    final text = r.findElements('w:t').map((t) => t.innerText).join();
    if (text.trim().isEmpty) continue;
    final b = r.getElement('w:rPr')?.getElement('w:b');
    if (b == null || b.getAttribute('w:val') == '0') {
      bold = false;
      break;
    }
  }

  // Pictures live in <w:drawing> as <a:blip r:embed="rIdN"/> references.
  final images = <Uint8List>[];
  for (final blip in p.findAllElements('a:blip')) {
    final relId =
        blip.getAttribute('r:embed') ?? blip.getAttribute('r:link');
    if (relId == null) continue;
    final data = media.resolve(relId);
    if (data != null) images.add(data);
  }

  return DocxParagraph(
    text: _paragraphText(p),
    headingLevel: headingLevel,
    bold: bold,
    bullet: bullet,
    images: images,
  );
}

String _paragraphText(XmlElement p) {
  final buf = StringBuffer();
  for (final node in p.descendantElements) {
    switch (node.name.qualified) {
      case 'w:t':
        buf.write(node.innerText);
      case 'w:tab':
        buf.write('\t');
      case 'w:br':
        buf.write('\n');
    }
  }
  return buf.toString();
}

// ---- XLSX -------------------------------------------------------------------

/// Reads the first worksheet of an xlsx into a rectangular grid of strings.
/// An xlsx is a zip of XML parts: shared strings + per-sheet cell data.
List<List<String>> extractXlsxGrid(Uint8List bytes) {
  final archive = _decodeBoundedArchive(bytes);

  ArchiveFile? find(String name) {
    for (final f in archive.files) {
      if (!f.isSymbolicLink && f.name == name) return f;
    }
    return null;
  }

  String content(ArchiveFile f) => utf8.decode(_readArchiveFileBytes(f));

  final sharedStrings = <String>[];
  final sst = find('xl/sharedStrings.xml');
  if (sst != null) {
    final doc = XmlDocument.parse(content(sst));
    for (final si in doc.findAllElements('si')) {
      // A string item may be split across multiple <t> runs.
      sharedStrings
          .add(si.findAllElements('t').map((t) => t.innerText).join());
    }
  }

  final sheetFiles = archive.files
      .where((f) =>
          !f.isSymbolicLink &&
          f.name.startsWith('xl/worksheets/') &&
          f.name.endsWith('.xml'))
      .toList()
    ..sort((a, b) => a.name.compareTo(b.name));
  if (sheetFiles.isEmpty) {
    throw const FormatException(DocumentErrorCode.noWorksheets);
  }

  final doc = XmlDocument.parse(content(sheetFiles.first));
  final rows = <List<String>>[];
  var maxCols = 0;

  for (final rowEl in doc.findAllElements('row')) {
    final cells = <String>[];
    for (final c in rowEl.findElements('c')) {
      final ref = c.getAttribute('r');
      final colIdx = ref == null ? cells.length : _colIndex(ref);
      if (colIdx < 0 || colIdx >= _maxXlsxCols) {
        throw const FormatException(DocumentErrorCode.fileTooLarge);
      }
      while (cells.length < colIdx) {
        cells.add('');
      }

      final type = c.getAttribute('t');
      String value;
      if (type == 'inlineStr') {
        value = c.findAllElements('t').map((e) => e.innerText).join();
      } else {
        final v = c.findElements('v').firstOrNull?.innerText ?? '';
        if (type == 's') {
          final idx = int.tryParse(v);
          value = (idx != null && idx < sharedStrings.length)
              ? sharedStrings[idx]
              : '';
        } else {
          value = v;
        }
      }
      cells.add(value);
    }
    if (cells.length > maxCols) maxCols = cells.length;
    rows.add(cells);
    if (rows.length * maxCols > _maxXlsxCells) {
      throw const FormatException(DocumentErrorCode.fileTooLarge);
    }
  }

  // Pad rows so the grid is rectangular.
  for (final row in rows) {
    while (row.length < maxCols) {
      row.add('');
    }
  }
  return rows;
}

/// Converts a cell reference like "AB12" to a zero-based column index.
int _colIndex(String ref) {
  var idx = 0;
  for (final code in ref.codeUnits) {
    if (code >= 65 && code <= 90) {
      idx = idx * 26 + (code - 64);
    } else if (code >= 97 && code <= 122) {
      idx = idx * 26 + (code - 96);
    } else {
      break; // hit the row digits
    }
  }
  return idx - 1;
}
