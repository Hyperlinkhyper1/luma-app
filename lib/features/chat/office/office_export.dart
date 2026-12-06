import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../stock_images.dart' show imageSizeOf;
import 'office_document.dart';

/// Serialises an [OfficeDocument] as a real .docx, .pptx or .xlsx file:
/// a zip of the smallest set of Open XML parts Word, PowerPoint, Excel and
/// LibreOffice open without a repair prompt.
///
/// [images] holds the bytes of the Word document's pictures by their
/// [DocBlock.src]; a picture without bytes keeps only its caption. [page]
/// sets the Word document's paper, margins and page numbering.
Uint8List exportOfficeDocument(
  OfficeDocument document, {
  Map<String, Uint8List> images = const {},
  DocxPage page = const DocxPage(),
}) {
  final media = <String, Uint8List>{};
  final parts = switch (document.kind) {
    OfficeKind.docx => _docxParts(document, images, media, page),
    OfficeKind.pptx => _pptxParts(document),
    OfficeKind.xlsx => _xlsxParts(document),
  };
  parts['docProps/core.xml'] = _coreProps(document.title);
  final archive = Archive();
  for (final entry in parts.entries) {
    final bytes = utf8.encode(entry.value);
    archive.addFile(ArchiveFile(entry.key, bytes.length, bytes));
  }
  for (final entry in media.entries) {
    archive.addFile(ArchiveFile(entry.key, entry.value.length, entry.value));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

/// A Word document's paper and margins in twentieths of a point. The
/// default is A4 with 2.5 cm margins.
class DocxPage {
  const DocxPage({
    this.width = 11906,
    this.height = 16838,
    this.top = 1417,
    this.right = 1417,
    this.bottom = 1417,
    this.left = 1417,
    this.showPageNumbers = false,
  });

  final int width;
  final int height;
  final int top;
  final int right;
  final int bottom;
  final int left;
  final bool showPageNumbers;

  int get textWidth => math.max(1440, width - left - right);

  String get sectionXml {
    final footerOffset = showPageNumbers ? (bottom ~/ 2).clamp(0, 708) : 708;
    return '<w:sectPr>'
        '${showPageNumbers ? '<w:footerReference w:type="default" r:id="$_pageFooterId"/>' : ''}'
        '<w:pgSz w:w="$width" w:h="$height"'
        '${width > height ? ' w:orient="landscape"' : ''}/>'
        '<w:pgMar w:top="$top" w:right="$right" w:bottom="$bottom" w:left="$left" '
        'w:header="708" w:footer="$footerOffset" w:gutter="0"/></w:sectPr>';
  }
}

const _xmlHeader = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n';
const _relsNs = 'http://schemas.openxmlformats.org/package/2006/relationships';
const _officeRel =
    'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
const _drawingNs = 'http://schemas.openxmlformats.org/drawingml/2006/main';

final _invalidXmlChars = RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]');

String _esc(String value) => value
    .replaceAll(_invalidXmlChars, '')
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

String _contentTypes(
  Map<String, String> overrides, {
  Map<String, String> defaults = const {},
}) =>
    '$_xmlHeader<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
    '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
    '<Default Extension="xml" ContentType="application/xml"/>'
    '${defaults.entries.map((e) => '<Default Extension="${e.key}" ContentType="${e.value}"/>').join()}'
    '${overrides.entries.map((e) => '<Override PartName="/${e.key}" ContentType="${e.value}"/>').join()}'
    '<Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>'
    '</Types>';

String _rels(List<(String id, String type, String target)> rels) =>
    '$_xmlHeader<Relationships xmlns="$_relsNs">'
    '${rels.map((r) => '<Relationship Id="${r.$1}" Type="${r.$2}" Target="${r.$3}"/>').join()}'
    '</Relationships>';

String _rootRels(String mainPart) => _rels([
  ('rId1', '$_officeRel/officeDocument', mainPart),
  (
    'rId2',
    'http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties',
    'docProps/core.xml',
  ),
]);

String _coreProps(String title) {
  final now = '${DateTime.now().toUtc().toIso8601String().split('.').first}Z';
  return '$_xmlHeader<cp:coreProperties '
      'xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" '
      'xmlns:dc="http://purl.org/dc/elements/1.1/" '
      'xmlns:dcterms="http://purl.org/dc/terms/" '
      'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">'
      '<dc:title>${_esc(title)}</dc:title><dc:creator>luma</dc:creator>'
      '<dcterms:created xsi:type="dcterms:W3CDTF">$now</dcterms:created>'
      '<dcterms:modified xsi:type="dcterms:W3CDTF">$now</dcterms:modified>'
      '</cp:coreProperties>';
}

// ---------------------------------------------------------------- Word

const _wNs = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';
const _pageFooterId = 'rIdPageNumbers';
const _pageFooterFile = 'footer1.xml';
const _pageFooterXml =
    '$_xmlHeader<w:ftr xmlns:w="$_wNs">'
    '<w:p><w:pPr><w:spacing w:before="0" w:after="0"/>'
    '<w:jc w:val="center"/></w:pPr>'
    '<w:fldSimple w:instr="PAGE" w:dirty="true">'
    '<w:r><w:rPr><w:sz w:val="20"/></w:rPr><w:t>1</w:t></w:r>'
    '</w:fldSimple></w:p></w:ftr>';

Map<String, String> _docxParts(
  OfficeDocument document,
  Map<String, Uint8List> images,
  Map<String, Uint8List> media,
  DocxPage page,
) {
  final numbered = <int>[];
  final body = StringBuffer();
  final pictureRels = <(String, String, String)>[];
  var pictureCount = 0;
  var numberedListOpen = false;
  for (final block in document.blocks) {
    if (block.type == DocBlockType.numbered) {
      if (!numberedListOpen) numbered.add(numbered.length + 2);
      numberedListOpen = true;
    } else if (block.type != DocBlockType.bullet) {
      numberedListOpen = false;
    }
    if (block.type == DocBlockType.image) {
      final bytes = images[block.src];
      String? relId;
      if (bytes != null) {
        final target = 'media/${block.src}';
        relId = pictureRels.where((r) => r.$3 == target).firstOrNull?.$1;
        if (relId == null) {
          relId = 'rId${pictureRels.length + 3}';
          pictureRels.add((relId, '$_officeRel/image', target));
          media['word/$target'] = bytes;
        }
      }
      body.write(
        _docPicture(
          block,
          relId: relId,
          size: bytes == null ? null : imageSizeOf(bytes),
          id: ++pictureCount,
          maxWidth: page.textWidth * 635,
        ),
      );
      continue;
    }
    body.write(
      _docBlock(block, numbered.isEmpty ? 2 : numbered.last, page.textWidth),
    );
  }
  body.write(page.sectionXml);
  return {
    '[Content_Types].xml': _contentTypes(
      {
        'word/document.xml':
            'application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml',
        'word/styles.xml':
            'application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml',
        'word/numbering.xml':
            'application/vnd.openxmlformats-officedocument.wordprocessingml.numbering+xml',
        if (page.showPageNumbers)
          'word/$_pageFooterFile':
              'application/vnd.openxmlformats-officedocument.wordprocessingml.footer+xml',
      },
      defaults: {
        if (media.keys.any((k) => k.endsWith('.jpg'))) 'jpg': 'image/jpeg',
        if (media.keys.any((k) => k.endsWith('.png'))) 'png': 'image/png',
      },
    ),
    '_rels/.rels': _rootRels('word/document.xml'),
    'word/_rels/document.xml.rels': _rels([
      ('rId1', '$_officeRel/styles', 'styles.xml'),
      ('rId2', '$_officeRel/numbering', 'numbering.xml'),
      if (page.showPageNumbers)
        (_pageFooterId, '$_officeRel/footer', _pageFooterFile),
      ...pictureRels,
    ]),
    'word/document.xml':
        '$_xmlHeader<w:document xmlns:w="$_wNs" xmlns:r="$_officeRel" '
        'xmlns:wp="$_wpNs" xmlns:a="$_drawingNs" xmlns:pic="$_picNs">'
        '<w:body>$body</w:body></w:document>',
    'word/styles.xml': _docxStyles,
    'word/numbering.xml': _docxNumbering(numbered),
    if (page.showPageNumbers) 'word/$_pageFooterFile': _pageFooterXml,
  };
}

String _runs(String text, {bool bold = false}) => [
  for (final run in parseInline(text))
    '<w:r>${run.bold || run.italic || bold ? '<w:rPr>${run.bold || bold ? '<w:b/>' : ''}${run.italic ? '<w:i/>' : ''}</w:rPr>' : ''}'
        '<w:t xml:space="preserve">${_esc(run.text)}</w:t></w:r>',
].join();

String _docBlock(
  DocBlock block,
  int numberedId,
  int textWidth,
) => switch (block.type) {
  DocBlockType.heading =>
    '<w:p><w:pPr><w:pStyle w:val="Heading${block.level.clamp(1, 3)}"/></w:pPr>${_runs(block.text)}</w:p>',
  DocBlockType.paragraph => '<w:p>${_runs(block.text)}</w:p>',
  DocBlockType.bullet =>
    '<w:p><w:pPr><w:pStyle w:val="ListParagraph"/><w:numPr><w:ilvl w:val="${block.level}"/><w:numId w:val="1"/></w:numPr></w:pPr>${_runs(block.text)}</w:p>',
  DocBlockType.numbered =>
    '<w:p><w:pPr><w:pStyle w:val="ListParagraph"/><w:numPr><w:ilvl w:val="${block.level}"/><w:numId w:val="$numberedId"/></w:numPr></w:pPr>${_runs(block.text)}</w:p>',
  DocBlockType.quote =>
    '<w:p><w:pPr><w:pStyle w:val="Quote"/></w:pPr>${_runs(block.text)}</w:p>',
  DocBlockType.pageBreak => '<w:p><w:r><w:br w:type="page"/></w:r></w:p>',
  DocBlockType.table => _docTable(block.rows, textWidth),
  DocBlockType.image => _docPicture(block, relId: null, size: null, id: 1),
};

const _wpNs =
    'http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing';
const _picNs = 'http://schemas.openxmlformats.org/drawingml/2006/picture';

/// The tallest a picture may be, in EMU.
const _pictureMaxHeight = 3240000;

/// A picture centred on its own line, kept with the caption under it that
/// carries its credit. Without [relId] only the caption is written.
String _docPicture(
  DocBlock block, {
  required String? relId,
  required (int, int)? size,
  required int id,
  int maxWidth = 9072 * 635,
}) {
  final buffer = StringBuffer();
  if (relId != null) {
    final (pw, ph) = size ?? (4, 3);
    var cx = maxWidth;
    var cy = (cx * ph / math.max(1, pw)).round();
    if (cy > _pictureMaxHeight) {
      cy = _pictureMaxHeight;
      cx = (cy * pw / math.max(1, ph)).round();
    }
    final descr = _esc(block.text.isEmpty ? block.src : block.text);
    buffer.write(
      '<w:p><w:pPr><w:keepNext/><w:spacing w:after="60"/><w:jc w:val="center"/></w:pPr>'
      '<w:r><w:drawing><wp:inline distT="0" distB="0" distL="0" distR="0">'
      '<wp:extent cx="$cx" cy="$cy"/><wp:effectExtent l="0" t="0" r="0" b="0"/>'
      '<wp:docPr id="$id" name="Picture $id" descr="$descr"/>'
      '<wp:cNvGraphicFramePr><a:graphicFrameLocks noChangeAspect="1"/></wp:cNvGraphicFramePr>'
      '<a:graphic><a:graphicData uri="$_picNs"><pic:pic>'
      '<pic:nvPicPr><pic:cNvPr id="$id" name="${_esc(block.src)}" descr="$descr"/><pic:cNvPicPr/></pic:nvPicPr>'
      '<pic:blipFill><a:blip r:embed="$relId"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>'
      '<pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="$cx" cy="$cy"/></a:xfrm>'
      '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr>'
      '</pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p>',
    );
  }
  if (block.text.isNotEmpty || block.credit.isNotEmpty) {
    final credit = block.credit.isEmpty
        ? ''
        : '<w:r><w:rPr><w:i w:val="0"/><w:color w:val="7A8494"/><w:sz w:val="16"/><w:szCs w:val="16"/></w:rPr>'
              '<w:t xml:space="preserve">${block.text.isEmpty ? '' : ' · '}${_esc(block.credit)}</w:t></w:r>';
    buffer.write(
      '<w:p><w:pPr><w:pStyle w:val="Caption"/></w:pPr>'
      '${block.text.isEmpty ? '' : _runs(block.text)}$credit</w:p>',
    );
  }
  return buffer.toString();
}

String _docTable(List<List<String>> rows, [int textWidth = 9072]) {
  final columns = rows.fold(1, (m, r) => math.max(m, r.length));
  final width = textWidth ~/ columns;
  const border = 'w:val="single" w:sz="4" w:space="0" w:color="BFC7D5"';
  final buffer = StringBuffer(
    '<w:tbl><w:tblPr><w:tblW w:w="5000" w:type="pct"/>'
    '<w:tblBorders><w:top $border/><w:left $border/><w:bottom $border/>'
    '<w:right $border/><w:insideH $border/><w:insideV $border/></w:tblBorders>'
    '<w:tblCellMar><w:left w:w="108" w:type="dxa"/><w:right w:w="108" w:type="dxa"/></w:tblCellMar>'
    '</w:tblPr><w:tblGrid>${'<w:gridCol w:w="$width"/>' * columns}</w:tblGrid>',
  );
  for (final (i, row) in rows.indexed) {
    buffer.write('<w:tr>');
    for (var c = 0; c < columns; c++) {
      final text = c < row.length ? row[c] : '';
      buffer.write(
        '<w:tc><w:tcPr><w:tcW w:w="$width" w:type="dxa"/>'
        '${i == 0 ? '<w:shd w:val="clear" w:color="auto" w:fill="E7EEF8"/>' : ''}'
        '</w:tcPr><w:p><w:pPr><w:spacing w:after="0"/></w:pPr>${_runs(text, bold: i == 0)}</w:p></w:tc>',
      );
    }
    buffer.write('</w:tr>');
  }
  buffer.write('</w:tbl><w:p/>');
  return buffer.toString();
}

const _docxStyles =
    '$_xmlHeader<w:styles xmlns:w="$_wNs">'
    '<w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii="Calibri" w:hAnsi="Calibri" w:eastAsia="Calibri" w:cs="Calibri"/>'
    '<w:sz w:val="22"/><w:szCs w:val="22"/><w:lang w:val="en-US"/></w:rPr></w:rPrDefault>'
    '<w:pPrDefault><w:pPr><w:spacing w:after="160" w:line="276" w:lineRule="auto"/></w:pPr></w:pPrDefault></w:docDefaults>'
    '<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/><w:qFormat/></w:style>'
    '<w:style w:type="paragraph" w:styleId="Heading1"><w:name w:val="heading 1"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:qFormat/>'
    '<w:pPr><w:keepNext/><w:spacing w:before="360" w:after="120"/><w:outlineLvl w:val="0"/></w:pPr>'
    '<w:rPr><w:b/><w:color w:val="1F3A5F"/><w:sz w:val="36"/><w:szCs w:val="36"/></w:rPr></w:style>'
    '<w:style w:type="paragraph" w:styleId="Heading2"><w:name w:val="heading 2"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:qFormat/>'
    '<w:pPr><w:keepNext/><w:spacing w:before="280" w:after="100"/><w:outlineLvl w:val="1"/></w:pPr>'
    '<w:rPr><w:b/><w:color w:val="1F3A5F"/><w:sz w:val="28"/><w:szCs w:val="28"/></w:rPr></w:style>'
    '<w:style w:type="paragraph" w:styleId="Heading3"><w:name w:val="heading 3"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:qFormat/>'
    '<w:pPr><w:keepNext/><w:spacing w:before="200" w:after="80"/><w:outlineLvl w:val="2"/></w:pPr>'
    '<w:rPr><w:b/><w:color w:val="2E4B73"/><w:sz w:val="24"/><w:szCs w:val="24"/></w:rPr></w:style>'
    '<w:style w:type="paragraph" w:styleId="ListParagraph"><w:name w:val="List Paragraph"/><w:basedOn w:val="Normal"/>'
    '<w:pPr><w:spacing w:after="60"/><w:ind w:left="720"/><w:contextualSpacing/></w:pPr></w:style>'
    '<w:style w:type="paragraph" w:styleId="Quote"><w:name w:val="Quote"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/>'
    '<w:pPr><w:ind w:left="567" w:right="567"/></w:pPr><w:rPr><w:i/><w:color w:val="555F6D"/></w:rPr></w:style>'
    '<w:style w:type="paragraph" w:styleId="Caption"><w:name w:val="caption"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:qFormat/>'
    '<w:pPr><w:spacing w:after="240"/><w:jc w:val="center"/></w:pPr>'
    '<w:rPr><w:i/><w:color w:val="555F6D"/><w:sz w:val="18"/><w:szCs w:val="18"/></w:rPr></w:style>'
    '</w:styles>';

String _docxNumbering(List<int> numberedIds) {
  String level(int i, String format, String text, String font) =>
      '<w:lvl w:ilvl="$i"><w:start w:val="1"/><w:numFmt w:val="$format"/>'
      '<w:lvlText w:val="$text"/><w:lvlJc w:val="left"/>'
      '<w:pPr><w:ind w:left="${720 + 360 * i}" w:hanging="360"/></w:pPr>'
      '${font.isEmpty ? '' : '<w:rPr><w:rFonts w:ascii="$font" w:hAnsi="$font" w:hint="default"/></w:rPr>'}</w:lvl>';
  final bullets = [
    level(0, 'bullet', '•', ''),
    level(1, 'bullet', 'o', 'Courier New'),
    level(2, 'bullet', '▪', ''),
  ].join();
  final decimals = [
    level(0, 'decimal', '%1.', ''),
    level(1, 'lowerLetter', '%2.', ''),
    level(2, 'lowerRoman', '%3.', ''),
  ].join();
  return '$_xmlHeader<w:numbering xmlns:w="$_wNs">'
      '<w:abstractNum w:abstractNumId="0"><w:multiLevelType w:val="hybridMultilevel"/>$bullets</w:abstractNum>'
      '<w:abstractNum w:abstractNumId="1"><w:multiLevelType w:val="hybridMultilevel"/>$decimals</w:abstractNum>'
      '<w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num>'
      '${[
        for (final id in {2, ...numberedIds}) '<w:num w:numId="$id"><w:abstractNumId w:val="1"/>'
              '<w:lvlOverride w:ilvl="0"><w:startOverride w:val="1"/></w:lvlOverride></w:num>',
      ].join()}'
      '</w:numbering>';
}

// ---------------------------------------------------------- PowerPoint

const _pNs = 'http://schemas.openxmlformats.org/presentationml/2006/main';
const _pptNs = 'xmlns:a="$_drawingNs" xmlns:r="$_officeRel" xmlns:p="$_pNs"';
const _slideWidth = 12192000;
const _slideHeight = 6858000;

Map<String, String> _pptxParts(OfficeDocument document) {
  final slides = document.slides.isEmpty
      ? [OfficeSlide(title: document.title)]
      : document.slides;
  final hasNotes = slides.any((slide) => slide.notes.isNotEmpty);
  final notesMasterId = 'rId${slides.length + 6}';
  const pres = 'application/vnd.openxmlformats-officedocument.presentationml';
  final parts = <String, String>{
    '[Content_Types].xml': _contentTypes({
      'ppt/presentation.xml': '$pres.presentation.main+xml',
      'ppt/presProps.xml': '$pres.presProps+xml',
      'ppt/viewProps.xml': '$pres.viewProps+xml',
      'ppt/tableStyles.xml': '$pres.tableStyles+xml',
      'ppt/slideMasters/slideMaster1.xml': '$pres.slideMaster+xml',
      'ppt/slideLayouts/slideLayout1.xml': '$pres.slideLayout+xml',
      'ppt/theme/theme1.xml':
          'application/vnd.openxmlformats-officedocument.theme+xml',
      for (var i = 1; i <= slides.length; i++)
        'ppt/slides/slide$i.xml': '$pres.slide+xml',
      if (hasNotes)
        'ppt/notesMasters/notesMaster1.xml': '$pres.notesMaster+xml',
      for (final (i, slide) in slides.indexed)
        if (slide.notes.isNotEmpty)
          'ppt/notesSlides/notesSlide${i + 1}.xml': '$pres.notesSlide+xml',
    }),
    '_rels/.rels': _rootRels('ppt/presentation.xml'),
    'ppt/_rels/presentation.xml.rels': _rels([
      ('rId1', '$_officeRel/slideMaster', 'slideMasters/slideMaster1.xml'),
      for (var i = 1; i <= slides.length; i++)
        ('rId${i + 1}', '$_officeRel/slide', 'slides/slide$i.xml'),
      ('rId${slides.length + 2}', '$_officeRel/presProps', 'presProps.xml'),
      ('rId${slides.length + 3}', '$_officeRel/viewProps', 'viewProps.xml'),
      ('rId${slides.length + 4}', '$_officeRel/theme', 'theme/theme1.xml'),
      ('rId${slides.length + 5}', '$_officeRel/tableStyles', 'tableStyles.xml'),
      if (hasNotes)
        (
          notesMasterId,
          '$_officeRel/notesMaster',
          'notesMasters/notesMaster1.xml',
        ),
    ]),
    'ppt/presentation.xml':
        '$_xmlHeader<p:presentation $_pptNs saveSubsetFonts="1">'
        '<p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rId1"/></p:sldMasterIdLst>'
        '${hasNotes ? '<p:notesMasterIdLst><p:notesMasterId r:id="$notesMasterId"/></p:notesMasterIdLst>' : ''}'
        '<p:sldIdLst>${[for (var i = 1; i <= slides.length; i++) '<p:sldId id="${255 + i}" r:id="rId${i + 1}"/>'].join()}</p:sldIdLst>'
        '<p:sldSz cx="$_slideWidth" cy="$_slideHeight"/><p:notesSz cx="6858000" cy="9144000"/>'
        '</p:presentation>',
    'ppt/presProps.xml': '$_xmlHeader<p:presentationPr $_pptNs/>',
    'ppt/viewProps.xml':
        '$_xmlHeader<p:viewPr $_pptNs><p:slideViewPr><p:cSldViewPr><p:cViewPr>'
        '<p:scale><a:sx n="100" d="100"/><a:sy n="100" d="100"/></p:scale><p:origin x="0" y="0"/>'
        '</p:cViewPr><p:guideLst/></p:cSldViewPr></p:slideViewPr><p:gridSpacing cx="76200" cy="76200"/></p:viewPr>',
    'ppt/tableStyles.xml':
        '$_xmlHeader<a:tblStyleLst xmlns:a="$_drawingNs" def="{5C22544A-7EE6-4342-B048-85BDC9FD1C3A}"/>',
    'ppt/slideMasters/slideMaster1.xml':
        '$_xmlHeader<p:sldMaster $_pptNs><p:cSld><p:bg><p:bgRef idx="1001"><a:schemeClr val="bg1"/></p:bgRef></p:bg>'
        '$_emptyTree</p:cSld>$_presentationColorMap'
        '<p:sldLayoutIdLst><p:sldLayoutId id="2147483649" r:id="rId1"/></p:sldLayoutIdLst></p:sldMaster>',
    'ppt/slideMasters/_rels/slideMaster1.xml.rels': _rels([
      ('rId1', '$_officeRel/slideLayout', '../slideLayouts/slideLayout1.xml'),
      ('rId2', '$_officeRel/theme', '../theme/theme1.xml'),
    ]),
    'ppt/slideLayouts/slideLayout1.xml':
        '$_xmlHeader<p:sldLayout $_pptNs type="blank" preserve="1"><p:cSld name="Blank">$_emptyTree</p:cSld>'
        '<p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sldLayout>',
    'ppt/slideLayouts/_rels/slideLayout1.xml.rels': _rels([
      ('rId1', '$_officeRel/slideMaster', '../slideMasters/slideMaster1.xml'),
    ]),
    'ppt/theme/theme1.xml': _theme,
    if (hasNotes) ...{
      'ppt/notesMasters/notesMaster1.xml': _notesMasterXml,
      'ppt/notesMasters/_rels/notesMaster1.xml.rels': _rels([
        ('rId1', '$_officeRel/theme', '../theme/theme1.xml'),
      ]),
    },
  };
  for (final (i, slide) in slides.indexed) {
    final number = i + 1;
    parts['ppt/slides/slide$number.xml'] = _slideXml(slide, first: i == 0);
    parts['ppt/slides/_rels/slide$number.xml.rels'] = _rels([
      ('rId1', '$_officeRel/slideLayout', '../slideLayouts/slideLayout1.xml'),
      if (slide.notes.isNotEmpty)
        (
          'rId2',
          '$_officeRel/notesSlide',
          '../notesSlides/notesSlide$number.xml',
        ),
    ]);
    if (slide.notes.isNotEmpty) {
      parts['ppt/notesSlides/notesSlide$number.xml'] = _notesSlideXml(
        slide.notes,
      );
      parts['ppt/notesSlides/_rels/notesSlide$number.xml.rels'] = _rels([
        ('rId1', '$_officeRel/notesMaster', '../notesMasters/notesMaster1.xml'),
        ('rId2', '$_officeRel/slide', '../slides/slide$number.xml'),
      ]);
    }
  }
  return parts;
}

const _shapeTreeStart =
    '<p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
    '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>';
const _emptyTree = '$_shapeTreeStart</p:spTree>';
const _presentationColorMap =
    '<p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" accent3="accent3" '
    'accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"/>';

const _notesImagePlaceholder =
    '<p:nvSpPr><p:cNvPr id="2" name="Slide Image"/><p:cNvSpPr/>'
    '<p:nvPr><p:ph type="sldImg"/></p:nvPr></p:nvSpPr>';
const _notesBodyPlaceholder =
    '<p:nvSpPr><p:cNvPr id="3" name="Notes"/><p:cNvSpPr/>'
    '<p:nvPr><p:ph type="body" idx="1"/></p:nvPr></p:nvSpPr>';

const _notesMasterXml =
    '$_xmlHeader<p:notesMaster $_pptNs><p:cSld>$_shapeTreeStart'
    '<p:sp>$_notesImagePlaceholder<p:spPr><a:xfrm><a:off x="685800" y="685800"/>'
    '<a:ext cx="5486400" cy="3086100"/></a:xfrm></p:spPr></p:sp>'
    '<p:sp>$_notesBodyPlaceholder<p:spPr><a:xfrm><a:off x="685800" y="4114800"/>'
    '<a:ext cx="5486400" cy="4343400"/></a:xfrm></p:spPr>'
    '<p:txBody><a:bodyPr/><a:lstStyle/><a:p/></p:txBody></p:sp>'
    '</p:spTree></p:cSld>$_presentationColorMap</p:notesMaster>';

String _notesSlideXml(List<String> notes) {
  final paragraphs = notes
      .map(
        (note) =>
            '<a:p><a:r><a:rPr sz="1200"/><a:t>${_esc(note)}</a:t></a:r></a:p>',
      )
      .join();
  return '$_xmlHeader<p:notes $_pptNs><p:cSld>$_shapeTreeStart'
      '<p:sp>$_notesImagePlaceholder<p:spPr/></p:sp>'
      '<p:sp>$_notesBodyPlaceholder<p:spPr/>'
      '<p:txBody><a:bodyPr/><a:lstStyle/>$paragraphs</p:txBody></p:sp>'
      '</p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:notes>';
}

/// Every shape is a plain text box with explicit geometry, so the deck does
/// not depend on layout placeholders.
String _slideXml(OfficeSlide slide, {required bool first}) {
  final layout = slide.effectiveLayout(first: first);
  final isCover = layout == OfficeSlideLayout.cover;
  final isStatement = layout == OfficeSlideLayout.statement;
  var shapeId = 2;
  String box(
    int x,
    int y,
    int w,
    int h,
    String paragraphs, {
    required String name,
    String anchor = 't',
  }) =>
      '<p:sp><p:nvSpPr><p:cNvPr id="${shapeId++}" name="!!$name"/><p:cNvSpPr txBox="1"/><p:nvPr/></p:nvSpPr>'
      '<p:spPr><a:xfrm><a:off x="$x" y="$y"/><a:ext cx="$w" cy="$h"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom><a:noFill/></p:spPr>'
      '<p:txBody><a:bodyPr wrap="square" lIns="0" rIns="0" anchor="$anchor"><a:normAutofit/></a:bodyPr><a:lstStyle/>$paragraphs</p:txBody></p:sp>';
  String para(
    String text, {
    required int size,
    bool bold = false,
    String color = '1F2937',
    int level = 0,
    bool bullet = false,
  }) {
    final runs = parseInline(text)
        .map(
          (run) =>
              '<a:r><a:rPr lang="en-US" sz="$size" b="${bold || run.bold ? 1 : 0}" i="${run.italic ? 1 : 0}" dirty="0">'
              '<a:solidFill><a:srgbClr val="$color"/></a:solidFill></a:rPr><a:t>${_esc(run.text)}</a:t></a:r>',
        )
        .join();
    final indent = 342900 + level * 342900;
    final pPr = bullet
        ? '<a:pPr marL="$indent" lvl="$level" indent="-285750"><a:spcBef><a:spcPts val="900"/></a:spcBef>'
              '<a:buClr><a:srgbClr val="2563EB"/></a:buClr><a:buFont typeface="Arial"/><a:buChar char="${level == 0 ? '•' : '–'}"/></a:pPr>'
        : '<a:pPr><a:buNone/></a:pPr>';
    return '<a:p>$pPr${runs.isEmpty ? '' : runs}<a:endParaRPr lang="en-US" sz="$size" dirty="0"/></a:p>';
  }

  String rule(int x, int y) =>
      '<p:cxnSp><p:nvCxnSpPr><p:cNvPr id="${shapeId++}" name="!!Rule"/><p:cNvCxnSpPr/><p:nvPr/></p:nvCxnSpPr>'
      '<p:spPr><a:xfrm><a:off x="$x" y="$y"/><a:ext cx="1371600" cy="0"/></a:xfrm><a:prstGeom prst="line"><a:avLst/></a:prstGeom>'
      '<a:ln w="38100"><a:solidFill><a:srgbClr val="2563EB"/></a:solidFill></a:ln></p:spPr></p:cxnSp>';

  final shapes = StringBuffer();
  if (isCover || isStatement) {
    if (isStatement) shapes.write(rule(838200, 1905000));
    shapes
      ..write(
        box(
          838200,
          2286000,
          10515600,
          1371600,
          para(
            slide.title,
            size: isCover ? 4400 : 4200,
            bold: true,
            color: isCover ? 'FFFFFF' : '1F3A5F',
          ),
          name: 'Title',
          anchor: 'b',
        ),
      )
      ..write(
        box(
          838200,
          3810000,
          10515600,
          1143000,
          para(
            slide.subtitle,
            size: 2200,
            color: isCover ? 'DBEAFE' : '4B5563',
          ),
          name: 'Subtitle',
        ),
      );
  } else {
    shapes
      ..write(
        box(
          685800,
          457200,
          10820400,
          914400,
          para(slide.title, size: 3200, bold: true, color: '1F3A5F'),
          name: 'Title',
          anchor: 'b',
        ),
      )
      ..write(rule(685800, 1417320));
    final hasSubtitle = slide.subtitle.isNotEmpty;
    if (hasSubtitle) {
      shapes.write(
        box(
          685800,
          1600200,
          10820400,
          502920,
          para(slide.subtitle, size: 2000, color: '4B5563'),
          name: 'Subtitle',
        ),
      );
    }
    final bodyY = hasSubtitle ? 2148840 : 1645920;
    final bodyHeight = hasSubtitle ? 4069080 : 4572000;
    final columns = layout == OfficeSlideLayout.columns ? slide.columns : null;
    if (columns != null) {
      for (final (i, group) in columns.indexed) {
        final body = [
          para(group.first.text, size: 2200, bold: true, color: '1F3A5F'),
          for (final b in group.skip(1))
            para(
              b.text,
              size: b.level == 1 ? 1800 : 1600,
              level: b.level - 1,
              bullet: true,
            ),
        ].join();
        shapes.write(
          box(
            i == 0 ? 685800 : 6400800,
            bodyY,
            5105400,
            bodyHeight,
            body,
            name: 'Column ${i + 1}',
          ),
        );
      }
    } else {
      final body = [
        for (final b in slide.bullets)
          para(
            b.text,
            size: b.level == 0 ? 2000 : 1700,
            level: b.level,
            bullet: true,
          ),
      ];
      shapes.write(
        box(
          685800,
          bodyY,
          10820400,
          bodyHeight,
          body.isEmpty ? para('', size: 2000) : body.join(),
          name: 'Content',
        ),
      );
    }
  }
  final color = isCover
      ? '1F3A5F'
      : isStatement
      ? 'EFF6FF'
      : null;
  final background = color == null
      ? ''
      : '<p:bg><p:bgPr><a:solidFill><a:srgbClr val="$color"/></a:solidFill><a:effectLst/></p:bgPr></p:bg>';
  final name = slide.layout == OfficeSlideLayout.auto
      ? ''
      : ' name="Luma:${slide.layout.name}"';
  return '$_xmlHeader<p:sld $_pptNs><p:cSld$name>$background$_shapeTreeStart'
      '$shapes</p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr>'
      '${slideTransitionXml(slide.transition)}</p:sld>';
}

const _mcNs = 'http://schemas.openxmlformats.org/markup-compatibility/2006';
const _p14Ns = 'http://schemas.microsoft.com/office/powerpoint/2010/main';
const _p159Ns = 'http://schemas.microsoft.com/office/powerpoint/2015/09/main';

/// The `<p:transition>` for [transition], written the way PowerPoint writes
/// it: an exact duration (`p14:dur`) and, for Morph, the 2015 `p159:morph`
/// element, each behind a fallback that older PowerPoint and LibreOffice
/// play instead (Morph falls back to a fade).
String slideTransitionXml(DeckTransition? transition) {
  if (transition == null) return '';
  final option = transition.effectiveOption;
  if (transition.type == 'cut') {
    return '<p:transition><p:cut${option == 'black' ? ' thruBlk="1"' : ''}/></p:transition>';
  }
  final ms = transition.effectiveDurationMs;
  final speed = ms <= 500 ? 'fast' : (ms <= 750 ? 'med' : 'slow');
  const sides = {'left': 'l', 'right': 'r', 'up': 'u', 'down': 'd'};
  final effect = switch (transition.type) {
    'fade' => option == 'black' ? '<p:fade thruBlk="1"/>' : '<p:fade/>',
    'push' => '<p:push dir="${sides[option]}"/>',
    'wipe' => '<p:wipe dir="${sides[option]}"/>',
    'cover' => '<p:cover dir="${sides[option]}"/>',
    'uncover' => '<p:pull dir="${sides[option]}"/>',
    'split' => '<p:split orient="vert" dir="$option"/>',
    'zoom' => '<p:zoom dir="$option"/>',
    _ => '<p:fade/>',
  };
  final choice = transition.type == 'morph'
      ? '<mc:Choice xmlns:p159="$_p159Ns" xmlns:p14="$_p14Ns" Requires="p159">'
            '<p:transition spd="$speed" p14:dur="$ms">'
            '<p159:morph option="by${option[0].toUpperCase()}${option.substring(1)}"/>'
            '</p:transition></mc:Choice>'
      : '<mc:Choice xmlns:p14="$_p14Ns" Requires="p14">'
            '<p:transition spd="$speed" p14:dur="$ms">$effect</p:transition></mc:Choice>';
  return '<mc:AlternateContent xmlns:mc="$_mcNs">$choice'
      '<mc:Fallback><p:transition spd="$speed">$effect</p:transition></mc:Fallback>'
      '</mc:AlternateContent>';
}

const _theme =
    '$_xmlHeader<a:theme xmlns:a="$_drawingNs" name="luma"><a:themeElements>'
    '<a:clrScheme name="luma"><a:dk1><a:srgbClr val="1F2937"/></a:dk1><a:lt1><a:srgbClr val="FFFFFF"/></a:lt1>'
    '<a:dk2><a:srgbClr val="1F3A5F"/></a:dk2><a:lt2><a:srgbClr val="EEF2F7"/></a:lt2>'
    '<a:accent1><a:srgbClr val="2563EB"/></a:accent1><a:accent2><a:srgbClr val="0EA5E9"/></a:accent2>'
    '<a:accent3><a:srgbClr val="10B981"/></a:accent3><a:accent4><a:srgbClr val="F59E0B"/></a:accent4>'
    '<a:accent5><a:srgbClr val="EF4444"/></a:accent5><a:accent6><a:srgbClr val="8B5CF6"/></a:accent6>'
    '<a:hlink><a:srgbClr val="2563EB"/></a:hlink><a:folHlink><a:srgbClr val="7C3AED"/></a:folHlink></a:clrScheme>'
    '<a:fontScheme name="luma"><a:majorFont><a:latin typeface="Calibri"/><a:ea typeface=""/><a:cs typeface=""/></a:majorFont>'
    '<a:minorFont><a:latin typeface="Calibri"/><a:ea typeface=""/><a:cs typeface=""/></a:minorFont></a:fontScheme>'
    '<a:fmtScheme name="luma"><a:fillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill>'
    '<a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:fillStyleLst>'
    '<a:lnStyleLst><a:ln w="6350"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln>'
    '<a:ln w="12700"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln>'
    '<a:ln w="19050"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln></a:lnStyleLst>'
    '<a:effectStyleLst><a:effectStyle><a:effectLst/></a:effectStyle><a:effectStyle><a:effectLst/></a:effectStyle>'
    '<a:effectStyle><a:effectLst/></a:effectStyle></a:effectStyleLst>'
    '<a:bgFillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill>'
    '<a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:bgFillStyleLst></a:fmtScheme>'
    '</a:themeElements></a:theme>';

// --------------------------------------------------------------- Excel

const _sNs = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';

Map<String, String> _xlsxParts(OfficeDocument document) {
  final sheets = document.sheets.isEmpty
      ? [OfficeSheet('Sheet1')]
      : document.sheets;
  const sml = 'application/vnd.openxmlformats-officedocument.spreadsheetml';
  final parts = <String, String>{
    '[Content_Types].xml': _contentTypes({
      'xl/workbook.xml': '$sml.sheet.main+xml',
      'xl/styles.xml': '$sml.styles+xml',
      for (var i = 1; i <= sheets.length; i++)
        'xl/worksheets/sheet$i.xml': '$sml.worksheet+xml',
    }),
    '_rels/.rels': _rootRels('xl/workbook.xml'),
    'xl/_rels/workbook.xml.rels': _rels([
      for (var i = 1; i <= sheets.length; i++)
        ('rId$i', '$_officeRel/worksheet', 'worksheets/sheet$i.xml'),
      ('rId${sheets.length + 1}', '$_officeRel/styles', 'styles.xml'),
    ]),
    'xl/workbook.xml':
        '$_xmlHeader<workbook xmlns="$_sNs" xmlns:r="$_officeRel"><sheets>'
        '${[for (final (i, s) in sheets.indexed) '<sheet name="${_esc(s.name)}" sheetId="${i + 1}" r:id="rId${i + 1}"/>'].join()}'
        '</sheets><calcPr calcId="191029" fullCalcOnLoad="1"/></workbook>',
    'xl/styles.xml':
        '$_xmlHeader<styleSheet xmlns="$_sNs">'
        '<fonts count="2"><font><sz val="11"/><name val="Calibri"/><family val="2"/></font>'
        '<font><b/><sz val="11"/><color rgb="FF1F3A5F"/><name val="Calibri"/><family val="2"/></font></fonts>'
        '<fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>'
        '<fill><patternFill patternType="solid"><fgColor rgb="FFE7EEF8"/><bgColor indexed="64"/></patternFill></fill></fills>'
        '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
        '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
        '<cellXfs count="2"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
        '<xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1"/></cellXfs>'
        '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>'
        '</styleSheet>',
  };
  for (final (i, sheet) in sheets.indexed) {
    parts['xl/worksheets/sheet${i + 1}.xml'] = _sheetXml(sheet);
  }
  return parts;
}

/// Whether the first row reads as column headers: all text, more rows below.
bool sheetHasHeaderRow(OfficeSheet sheet) =>
    sheet.rows.length > 1 &&
    sheet.rows.first.isNotEmpty &&
    sheet.rows.first.every(
      (v) => v.isNotEmpty && parseSheetNumber(v) == null && !v.startsWith('='),
    );

String _sheetXml(OfficeSheet sheet) {
  final header = sheetHasHeaderRow(sheet);
  final columns = sheet.columnCount;
  final cols = [
    for (var c = 0; c < columns; c++)
      () {
        var widest = 6;
        for (final row in sheet.rows.take(300)) {
          if (c < row.length) {
            widest = math.max(widest, displayCellValue(sheet, row[c]).length);
          }
        }
        return '<col min="${c + 1}" max="${c + 1}" width="${math.min(60, widest + 2)}" customWidth="1"/>';
      }(),
  ].join();
  final rows = StringBuffer();
  for (final (r, row) in sheet.rows.indexed) {
    if (row.every((v) => v.isEmpty)) continue;
    rows.write('<row r="${r + 1}">');
    for (final (c, value) in row.indexed) {
      if (value.isEmpty) continue;
      final ref = cellName(r, c);
      final style = header && r == 0 ? ' s="1"' : '';
      if (value.startsWith('=')) {
        final cached = evaluateSheetFormula(sheet, value);
        rows.write(
          '<c r="$ref"$style><f>${_esc(value.substring(1))}</f>'
          '${cached == null ? '' : '<v>${formatSheetNumber(cached)}</v>'}</c>',
        );
      } else if (parseSheetNumber(value) != null) {
        rows.write('<c r="$ref"$style><v>${value.trim()}</v></c>');
      } else {
        rows.write(
          '<c r="$ref"$style t="inlineStr"><is><t xml:space="preserve">${_esc(value)}</t></is></c>',
        );
      }
    }
    rows.write('</row>');
  }
  final pane = header
      ? '<sheetViews><sheetView workbookViewId="0"><pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews>'
      : '<sheetViews><sheetView workbookViewId="0"/></sheetViews>';
  return '$_xmlHeader<worksheet xmlns="$_sNs" xmlns:r="$_officeRel">$pane'
      '<sheetFormatPr defaultRowHeight="15"/>'
      '${cols.isEmpty ? '' : '<cols>$cols</cols>'}'
      '<sheetData>$rows</sheetData></worksheet>';
}
