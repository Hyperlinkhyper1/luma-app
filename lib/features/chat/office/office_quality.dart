import 'dart:math' as math;

import 'office_document.dart';

/// Undoes the two ways weaker models most often mangle edit_office_file
/// content before it is parsed: the whole thing wrapped in a ```markdown
/// fence, which would land as literal backticks in the file, and newlines
/// sent as the two characters `\n`, which would turn a whole section into
/// one paragraph.
String normalizeOfficeContent(String content) {
  var text = content.replaceAll('\r\n', '\n').trim();
  final fence = RegExp(r'^```[\w-]*[ \t]*\n([\s\S]*?)\n?```$').firstMatch(text);
  if (fence != null) text = fence.group(1)!.trim();
  if (!text.contains('\n') && text.contains(r'\n')) {
    text = text.replaceAll(r'\r\n', '\n').replaceAll(r'\n', '\n');
    text = text.replaceAll(r'\t', '  ');
  }
  return text;
}

/// Problems in what an edit just wrote that the model can still fix, said
/// the way the model should fix them. They come back with the edit's result,
/// so a model that would otherwise report success on a broken table or an
/// overcrowded slide sees the problem while it is still working.
List<String> officeQualityWarnings(OfficeDocument document, OfficeFocus focus) {
  if (focus.activity == OfficeActivity.deleting) return const [];
  final warnings = switch (document.kind) {
    OfficeKind.docx => _docWarnings(document, focus),
    OfficeKind.pptx => _slideWarnings(document, focus),
    OfficeKind.xlsx => _sheetWarnings(document, focus),
  };
  return warnings.length > 6 ? warnings.sublist(0, 6) : warnings;
}

List<String> _docWarnings(OfficeDocument document, OfficeFocus focus) {
  final warnings = <String>[];
  final blocks = document.blocks;
  final last = math.min(focus.last, blocks.length - 1);
  var previousHeading = 0;
  for (var i = focus.start - 1; i >= 0; i--) {
    if (blocks[i].type == DocBlockType.heading) {
      previousHeading = blocks[i].level;
      break;
    }
  }
  for (var i = focus.start; i <= last; i++) {
    final block = blocks[i];
    switch (block.type) {
      case DocBlockType.heading:
        if (previousHeading > 0 && block.level > previousHeading + 1) {
          warnings.add(
            'Block $i jumps from a level-$previousHeading heading to level '
            '${block.level}; use ${'#' * (previousHeading + 1)} instead.',
          );
        }
        previousHeading = block.level;
      case DocBlockType.table:
        final widths = {for (final row in block.rows) row.length};
        if (widths.length > 1) {
          warnings.add(
            'The table at block $i has rows with different numbers of '
            'columns (${(widths.toList()..sort()).join(', ')}); give every row '
            'the same columns.',
          );
        }
        if (block.rows.length < 2) {
          warnings.add(
            'The table at block $i has only a header row; add its data rows.',
          );
        }
      case DocBlockType.paragraph:
        if (block.text.contains('```')) {
          warnings.add(
            'Block $i contains ``` code fences, which Word shows as literal '
            'backticks; write the text without them.',
          );
        } else if (block.text.length > 1500) {
          warnings.add(
            'Block $i is one very long paragraph; split it into shorter '
            'paragraphs separated by blank lines.',
          );
        }
      default:
        break;
    }
    if (block.text.contains(r'\n')) {
      warnings.add(
        'Block $i contains a literal "\\n"; send real line breaks instead.',
      );
    }
  }
  return warnings;
}

List<String> _slideWarnings(OfficeDocument document, OfficeFocus focus) {
  final warnings = <String>[];
  final slides = document.slides;
  final last = math.min(focus.last, slides.length - 1);
  for (var i = focus.start; i <= last; i++) {
    final slide = slides[i];
    if (slide.title.isEmpty && slide.bullets.isNotEmpty) {
      warnings.add('Slide $i has no "# Title"; give it one.');
    }
    if (slide.title.length > 90) {
      warnings.add(
        'The title of slide $i is ${slide.title.length} characters and will '
        'wrap badly; keep titles under about 70.',
      );
    }
    if (slide.bullets.length > 7) {
      warnings.add(
        'Slide $i has ${slide.bullets.length} bullets and will overflow; keep '
        'it to about five or split it into two slides.',
      );
    }
    final long = slide.bullets.where((b) => b.text.length > 180).length;
    if (long > 0) {
      warnings.add(
        'Slide $i has $long bullet${long == 1 ? '' : 's'} over 180 characters; '
        'shorten them to a line or two each.',
      );
    }
    if (slide.bullets.any((b) => b.level > 1) &&
        slide.bullets.where((b) => b.level > 1).length * 2 >
            slide.bullets.length) {
      warnings.add('Slide $i is mostly deeply nested bullets; flatten it.');
    }
  }
  return warnings;
}

final _numberLikeText = RegExp(
  r'^[-+]?[$€£¥]?\s?\d{1,3}(?:[,\s]\d{3})+(?:\.\d+)?$|'
  r'^[-+]?[$€£¥]\s?\d+(?:[.,]\d+)?$|'
  r'^[-+]?\d+(?:\.\d+)?\s?[$€£¥]$',
);

final _formulaRef = RegExp(
  r"(?<![A-Za-z0-9_!'.])\$?([A-Za-z]{1,3})\$?(\d{1,6})(?::\$?([A-Za-z]{1,3})\$?(\d{1,6}))?(?![A-Za-z0-9_(!])",
);

List<String> _sheetWarnings(OfficeDocument document, OfficeFocus focus) {
  final from = focus.cellStart;
  if (from == null || focus.start >= document.sheets.length) return const [];
  final to = focus.cellEnd ?? from;
  final sheet = document.sheets[focus.start];
  final warnings = <String>[];
  final textNumbers = <String>[];
  final percents = <String>[];
  for (var r = from.$1; r <= to.$1; r++) {
    for (var c = from.$2; c <= to.$2; c++) {
      final raw = sheet.cell(r, c).trim();
      if (raw.isEmpty) continue;
      final name = cellName(r, c);
      if (raw.startsWith('=')) {
        final problem = _formulaProblem(sheet, raw);
        if (problem != null) warnings.add('$name: $problem');
      } else if (_numberLikeText.hasMatch(raw)) {
        textNumbers.add(name);
      } else if (RegExp(r'^[-+]?\d+(?:\.\d+)?\s?%$').hasMatch(raw)) {
        percents.add(name);
      }
    }
  }
  if (textNumbers.isNotEmpty) {
    warnings.add(
      '${_cellList(textNumbers)} hold numbers written with currency signs or '
      'thousands separators, which Excel keeps as text that formulas skip. '
      'Write plain numbers such as 1250.5 and put the unit in the header.',
    );
  }
  if (percents.isNotEmpty) {
    warnings.add(
      '${_cellList(percents)} hold percentages as text; write them as '
      'fractions such as 0.12 and say % in the header.',
    );
  }
  return warnings;
}

String _cellList(List<String> cells) => cells.length <= 4
    ? cells.join(', ')
    : '${cells.take(3).join(', ')} and ${cells.length - 3} more cells';

/// A formula mistake worth flagging, or null. Only mistakes that are
/// mistakes in Excel too: unbalanced parentheses, and references that
/// point only at empty cells on this sheet, which almost always means the
/// range is off by a row or column.
String? _formulaProblem(OfficeSheet sheet, String formula) {
  var depth = 0;
  var quoted = false;
  for (final unit in formula.codeUnits) {
    if (unit == 0x22) quoted = !quoted;
    if (quoted) continue;
    if (unit == 0x28) depth++;
    if (unit == 0x29 && --depth < 0) break;
  }
  if (depth != 0) return 'the parentheses in $formula do not balance.';
  if (formula.contains('!')) return null;
  final body = formula.replaceAll(RegExp(r'"[^"]*"'), '');
  final refs = _formulaRef.allMatches(body).toList();
  if (refs.isEmpty) return null;
  for (final match in refs) {
    final a = parseCellName('${match.group(1)}${match.group(2)}');
    if (a == null) return null;
    final b = match.group(3) == null
        ? a
        : parseCellName('${match.group(3)}${match.group(4)}');
    if (b == null) return null;
    final cells =
        (math.max(a.$1, b.$1) - math.min(a.$1, b.$1) + 1) *
        (math.max(a.$2, b.$2) - math.min(a.$2, b.$2) + 1);
    if (cells > 20000) return null;
    for (var r = math.min(a.$1, b.$1); r <= math.max(a.$1, b.$1); r++) {
      for (var c = math.min(a.$2, b.$2); c <= math.max(a.$2, b.$2); c++) {
        if (sheet.cell(r, c).trim().isNotEmpty) return null;
      }
    }
  }
  return '$formula only refers to empty cells; check the range, unless you '
      'fill those cells next.';
}
