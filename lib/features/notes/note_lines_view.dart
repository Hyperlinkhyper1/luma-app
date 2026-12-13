import 'package:flutter/material.dart';

import '../../theme/luma_theme.dart';
import 'note_document.dart';

/// Note lines as plain widgets, for showing formatted text outside the
/// editor: what the AI panel wrote, and a notebook's answers and documents.
class NoteLinesView extends StatelessWidget {
  const NoteLinesView({
    super.key,
    required this.lines,
    this.fontSize = 13,
    this.lineHeight = 1.35,
    this.blankHeight,
    this.reference,
  });

  final List<NoteLine> lines;

  /// Size of body text; headings follow from it.
  final double fontSize;
  final double lineHeight;

  /// Height of an empty line, when it should be less than a line of text.
  final double? blankHeight;

  /// Draws the `[2]` in running text, or returns null to leave it as text.
  final Widget? Function(int number)? reference;

  static final _reference = RegExp(r'\[(\d{1,4})\]');

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final counters = <int, int>{};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [for (final line in lines) _line(luma, line, counters)],
    );
  }

  /// [text] with its references drawn by [reference].
  InlineSpan _span(String text, TextStyle? style) {
    final draw = reference;
    if (draw == null || !text.contains('[')) {
      return TextSpan(text: text, style: style);
    }
    final parts = <InlineSpan>[];
    var at = 0;
    for (final m in _reference.allMatches(text)) {
      final widget = draw(int.parse(m[1]!));
      if (widget == null) continue;
      if (m.start > at) parts.add(TextSpan(text: text.substring(at, m.start)));
      parts.add(
        WidgetSpan(alignment: PlaceholderAlignment.middle, child: widget),
      );
      at = m.end;
    }
    if (parts.isEmpty) return TextSpan(text: text, style: style);
    if (at < text.length) parts.add(TextSpan(text: text.substring(at)));
    return TextSpan(style: style, children: parts);
  }

  Widget _line(LumaPalette luma, NoteLine line, Map<int, int> counters) {
    if (line.list != 'ordered') counters.clear();
    final embed = line.embed;
    if (embed != null) {
      final table = embed.type == NoteEmbed.tableType
          ? NoteTable.tryParse(embed.data)
          : null;
      if (table == null) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Table(
            defaultColumnWidth: const _CellWidth(),
            border: TableBorder.all(color: luma.border),
            children: [
              for (var r = 0; r < table.rows.length; r++)
                TableRow(
                  decoration: table.header && r == 0
                      ? BoxDecoration(color: luma.surfaceHover)
                      : null,
                  children: [
                    for (final cell in table.rows[r])
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 3,
                        ),
                        child: Text.rich(
                          _span(
                            cell,
                            TextStyle(
                              color: luma.textPrimary,
                              fontSize: fontSize - 1,
                              fontWeight: table.header && r == 0
                                  ? FontWeight.w600
                                  : FontWeight.normal,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      );
    }
    if (blankHeight != null && line.text.isEmpty && line.attributes.isEmpty) {
      return SizedBox(height: blankHeight);
    }
    final base = TextStyle(
      color: luma.textPrimary,
      fontSize:
          fontSize +
          switch (line.header) {
            1 => 5,
            2 => 3,
            3 => 1.5,
            _ => 0,
          },
      height: lineHeight,
      fontWeight: line.header > 0 ? FontWeight.w700 : FontWeight.normal,
      fontFamily: line.isCode ? 'monospace' : null,
    );
    final text = Text.rich(
      TextSpan(
        style: base,
        children: [
          for (final span in line.spans)
            if (line.isCode || span.attributes['code'] == true)
              TextSpan(text: span.text, style: _style(luma, span))
            else
              _span(span.text, _style(luma, span)),
        ],
      ),
    );
    Widget? marker;
    if (line.list == 'ordered') {
      counters.removeWhere((k, _) => k > line.indent);
      final n = (counters[line.indent] ?? 0) + 1;
      counters[line.indent] = n;
      marker = Text('$n.', style: base);
    } else if (line.list == 'bullet') {
      marker = Text('•', style: base);
    } else if (line.isChecklist) {
      marker = Icon(
        line.isChecked
            ? Icons.check_box_rounded
            : Icons.check_box_outline_blank_rounded,
        size: fontSize + 2,
        color: line.isChecked ? luma.accent : luma.textMuted,
      );
    }
    Widget row = marker == null
        ? text
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: fontSize + 7, child: marker),
              Expanded(child: text),
            ],
          );
    if (line.isQuote) {
      row = Container(
        padding: const EdgeInsets.only(left: 8),
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: luma.border, width: 3)),
        ),
        child: row,
      );
    } else if (line.isCode) {
      row = Container(
        color: luma.surfaceHover,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: row,
      );
    }
    return Padding(
      padding: EdgeInsets.only(
        left: 14.0 * line.indent,
        top: line.header > 0 ? 6 : 1,
        bottom: line.header > 0 ? 3 : 1,
      ),
      child: row,
    );
  }

  static TextStyle _style(LumaPalette luma, NoteSpan span) {
    final a = span.attributes;
    final code = a['code'] == true;
    return TextStyle(
      fontWeight: a['bold'] == true ? FontWeight.w700 : null,
      fontStyle: a['italic'] == true ? FontStyle.italic : null,
      decoration: a['strike'] == true
          ? TextDecoration.lineThrough
          : a['link'] != null
          ? TextDecoration.underline
          : null,
      color: a['link'] != null ? luma.accent : null,
      fontFamily: code ? 'monospace' : null,
      backgroundColor: code ? luma.surfaceHover : null,
    );
  }
}

/// As wide as its text, up to a limit where the cell wraps instead.
class _CellWidth extends IntrinsicColumnWidth {
  const _CellWidth();

  static const _max = 260.0;

  @override
  double maxIntrinsicWidth(Iterable<RenderBox> cells, double containerWidth) =>
      super.maxIntrinsicWidth(cells, containerWidth).clamp(0, _max);

  @override
  double minIntrinsicWidth(Iterable<RenderBox> cells, double containerWidth) =>
      super.minIntrinsicWidth(cells, containerWidth).clamp(0, _max);
}
