/// Markdown in and out of a note, for the editor's AI panel.
///
/// Models read and write layout best as Markdown, so the note goes to the
/// model as Markdown ([NoteMarkdown.fromLines]) and the model's answer comes
/// back into the note through [NoteMarkdown.toLines]: headings, bold,
/// italic, strikethrough, inline code, links, bullets, numbered items,
/// checklists, quotes, code blocks and pipe tables. Anything else stays
/// plain text. Pictures never leave the device: they read `[image]`.
library;

import 'note_document.dart';
import 'note_editor.dart' show normalizeNoteLink;

abstract final class NoteMarkdown {
  static final _fence = RegExp(r'^\s*(```|~~~)');
  static final _heading = RegExp(r'^\s{0,3}(#{1,6})\s+(.*?)\s*#*\s*$');
  static final _check = RegExp(r'^(\s*)[-*+]\s+\[( |x|X)\]\s?(.*)$');
  static final _bullet = RegExp(r'^(\s*)[-*+]\s+(.*)$');
  static final _ordered = RegExp(r'^(\s*)\d{1,9}[.)]\s+(.*)$');
  static final _quote = RegExp(r'^\s{0,3}>\s?(.*)$');
  static final _rule = RegExp(r'^\s{0,3}([-*_])(\s*\1){2,}\s*$');
  static final _tableSeparator = RegExp(
    r'^\s*\|?\s*:?-{1,}:?\s*(\|\s*:?-{1,}:?\s*)*\|?\s*$',
  );
  static final _inline = RegExp(
    r'`([^`]+)`'
    r'|\[([^\]]+)\]\(([^)\s]+)\)'
    r'|\*\*\*(?!\s)(.+?)(?<!\s)\*\*\*'
    r'|\*\*(?!\s)(.+?)(?<!\s)\*\*'
    r'|(?<![A-Za-z0-9_])__(?!\s)(.+?)(?<!\s)__(?![A-Za-z0-9_])'
    r'|~~(?!\s)(.+?)(?<!\s)~~'
    r'|\*(?![\s*])(.+?)(?<![\s*])\*'
    r'|(?<![A-Za-z0-9_])_(?![\s_])(.+?)(?<![\s_])_(?![A-Za-z0-9_])',
  );

  /// The note's [lines] written as Markdown.
  static String fromLines(List<NoteLine> lines) {
    final out = <String>[];
    final counters = <int, int>{};
    var inCode = false;
    for (final line in lines) {
      if (line.isCode != inCode) {
        out.add('```');
        inCode = line.isCode;
      }
      if (inCode) {
        out.add(line.text);
        continue;
      }
      final embed = line.embed;
      if (embed != null) {
        counters.clear();
        if (embed.type == NoteEmbed.tableType) {
          final table = NoteTable.tryParse(embed.data);
          if (table != null) {
            out.addAll(_tableMarkdown(table));
            continue;
          }
        }
        out.add('[image]');
        continue;
      }
      final text = _spansMarkdown(line.spans);
      final pad = '  ' * line.indent;
      if (line.list != 'ordered') counters.clear();
      if (line.header > 0) {
        out.add('${'#' * line.header} $text');
      } else if (line.list == 'ordered') {
        counters.removeWhere((k, _) => k > line.indent);
        final n = (counters[line.indent] ?? 0) + 1;
        counters[line.indent] = n;
        out.add('$pad$n. $text');
      } else if (line.list == 'bullet') {
        out.add('$pad- $text');
      } else if (line.isChecklist) {
        out.add('$pad- [${line.isChecked ? 'x' : ' '}] $text');
      } else if (line.isQuote) {
        out.add('> $text');
      } else {
        out.add(text);
      }
    }
    if (inCode) out.add('```');
    return out.join('\n');
  }

  static List<String> _tableMarkdown(NoteTable table) {
    String row(List<String> cells) =>
        '| ${cells.map((c) => c.replaceAll('|', r'\|')).join(' | ')} |';
    final rows = table.rows;
    return [
      if (table.header) ...[
        row(rows.first),
        '|${List.filled(table.columnCount, ' --- ').join('|')}|',
        for (final r in rows.skip(1)) row(r),
      ] else ...[
        row(List.filled(table.columnCount, '')),
        '|${List.filled(table.columnCount, ' --- ').join('|')}|',
        for (final r in rows) row(r),
      ],
    ];
  }

  static String _spansMarkdown(List<NoteSpan> spans) {
    final out = StringBuffer();
    for (final span in spans) {
      var text = span.text;
      if (text.isEmpty) continue;
      final a = span.attributes;
      if (a['code'] == true) {
        out.write('`$text`');
        continue;
      }
      final lead = text.length - text.trimLeft().length;
      final trail = text.length - text.trimRight().length;
      final core = text.trim();
      if (core.isEmpty) {
        out.write(text);
        continue;
      }
      var wrapped = core;
      if (a['strike'] == true) wrapped = '~~$wrapped~~';
      if (a['italic'] == true) wrapped = '*$wrapped*';
      if (a['bold'] == true) wrapped = '**$wrapped**';
      final link = a['link'];
      if (link is String) wrapped = '[$wrapped]($link)';
      out
        ..write(text.substring(0, lead))
        ..write(wrapped)
        ..write(text.substring(text.length - trail));
    }
    return out.toString();
  }

  /// [markdown] as note lines, ready for [NoteDocument.toOps].
  static List<NoteLine> toLines(String markdown) {
    final source = markdown.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final input = source.split('\n');
    final lines = <NoteLine>[];
    var i = 0;
    while (i < input.length) {
      final raw = input[i];
      if (_fence.hasMatch(raw)) {
        final marker = _fence.firstMatch(raw)![1]!;
        i++;
        final code = <String>[];
        while (i < input.length && !input[i].trimLeft().startsWith(marker)) {
          code.add(input[i]);
          i++;
        }
        i++;
        if (code.isEmpty) code.add('');
        for (final c in code) {
          lines.add(
            NoteLine(c.isEmpty ? const [] : [NoteSpan(c)], const {
              'code-block': true,
            }),
          );
        }
        continue;
      }
      if (raw.contains('|') &&
          i + 1 < input.length &&
          _tableSeparator.hasMatch(input[i + 1]) &&
          input[i + 1].contains('-')) {
        final header = _cells(raw);
        final rows = <List<String>>[header];
        i += 2;
        while (i < input.length &&
            input[i].contains('|') &&
            input[i].trim().isNotEmpty) {
          rows.add(_cells(input[i]));
          i++;
        }
        final hasHeader = header.any((c) => c.isNotEmpty);
        final table = NoteTable(
          hasHeader ? rows : rows.skip(1).toList(),
          header: hasHeader,
        );
        lines.add(
          NoteLine.embed(NoteEmbed(NoteEmbed.tableType, table.encode())),
        );
        continue;
      }
      i++;
      if (raw.trim().isEmpty) {
        lines.add(const NoteLine([]));
        continue;
      }
      if (_rule.hasMatch(raw)) continue;
      if (_heading.firstMatch(raw) case final m?) {
        final level = m[1]!.length.clamp(1, 3);
        lines.add(NoteLine(_spans(m[2]!), {'header': level}));
        continue;
      }
      if (_check.firstMatch(raw) case final m?) {
        lines.add(
          NoteLine(_spans(m[3]!), {
            'list': m[2] == ' ' ? 'unchecked' : 'checked',
            ..._indent(m[1]!),
          }),
        );
        continue;
      }
      if (_bullet.firstMatch(raw) case final m?) {
        lines.add(
          NoteLine(_spans(m[2]!), {'list': 'bullet', ..._indent(m[1]!)}),
        );
        continue;
      }
      if (_ordered.firstMatch(raw) case final m?) {
        lines.add(
          NoteLine(_spans(m[2]!), {'list': 'ordered', ..._indent(m[1]!)}),
        );
        continue;
      }
      if (_quote.firstMatch(raw) case final m?) {
        lines.add(NoteLine(_spans(m[1]!), const {'blockquote': true}));
        continue;
      }
      lines.add(NoteLine(_spans(raw.trim())));
    }
    return _tidy(lines);
  }

  /// Drops blank lines at either end, collapses runs of them, and removes
  /// the blank lines a "loose" Markdown list puts between its items.
  static List<NoteLine> _tidy(List<NoteLine> lines) {
    bool blank(NoteLine l) =>
        !l.isEmbed && l.text.isEmpty && l.attributes.isEmpty;
    final out = <NoteLine>[];
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (blank(line)) {
        if (out.isEmpty || blank(out.last)) continue;
        final next = lines.skip(i + 1).where((l) => !blank(l)).firstOrNull;
        if (next == null) continue;
        if (out.last.list != null && next.list == out.last.list) continue;
      }
      out.add(line);
    }
    if (out.isEmpty) out.add(const NoteLine([]));
    return out;
  }

  static Map<String, Object?> _indent(String lead) {
    final width = lead.replaceAll('\t', '    ').length;
    final level = (width ~/ 2).clamp(0, 8);
    return level == 0 ? const {} : {'indent': level};
  }

  static List<String> _cells(String row) {
    var text = row.trim();
    if (text.startsWith('|')) text = text.substring(1);
    if (text.endsWith('|') && !text.endsWith(r'\|')) {
      text = text.substring(0, text.length - 1);
    }
    return [
      for (final cell in text.split(RegExp(r'(?<!\\)\|')))
        _plain(cell.replaceAll(r'\|', '|').trim()),
    ];
  }

  /// Inline Markdown stripped to its text, for table cells.
  static String _plain(String text) => _spans(text).map((s) => s.text).join();

  static List<NoteSpan> _spans(
    String text, [
    Map<String, Object?> attrs = const {},
  ]) {
    final out = <NoteSpan>[];
    var pos = 0;
    for (final m in _inline.allMatches(text)) {
      if (m.start > pos) out.add(NoteSpan(text.substring(pos, m.start), attrs));
      if (m[1] != null) {
        out.add(NoteSpan(m[1]!, {...attrs, 'code': true}));
      } else if (m[2] != null) {
        final link = normalizeNoteLink(m[3]!);
        out.addAll(
          _spans(m[2]!, link == null ? attrs : {...attrs, 'link': link}),
        );
      } else if (m[4] != null) {
        out.addAll(_spans(m[4]!, {...attrs, 'bold': true, 'italic': true}));
      } else if ((m[5] ?? m[6]) case final bold?) {
        out.addAll(_spans(bold, {...attrs, 'bold': true}));
      } else if (m[7] != null) {
        out.addAll(_spans(m[7]!, {...attrs, 'strike': true}));
      } else if ((m[8] ?? m[9]) case final italic?) {
        out.addAll(_spans(italic, {...attrs, 'italic': true}));
      }
      pos = m.end;
    }
    if (pos < text.length) out.add(NoteSpan(text.substring(pos), attrs));
    return out;
  }
}
