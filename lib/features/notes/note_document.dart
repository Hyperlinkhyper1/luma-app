/// A note body as Quill delta ops, and the plain-text form of it that every
/// other reader of a note understands: the note cards, the home dashboard
/// tile, the Assistant's note tools, and older app versions on synced devices.
///
/// Each line of the document is one line of plain text. Checklist lines keep
/// the `[ ] ` / `[x] ` markers the rest of the app already parses, bullets read
/// `- ` and numbered items `1. `. Headings, colours, sizes, alignment and the
/// rest only live in the delta, so a plain-text edit made elsewhere is folded
/// back in line by line with [NoteDocument.reconcile] instead of throwing the
/// formatting away.
library;

typedef DeltaOps = List<Map<String, Object?>>;

/// A run of text inside a line with its inline formatting (bold, colour…).
class NoteSpan {
  const NoteSpan(this.text, [this.attributes = const {}]);

  final String text;
  final Map<String, Object?> attributes;
}

/// One line of a note: its text runs plus the block formatting Quill keeps on
/// the line's newline (heading, list, alignment, indent, quote, code block).
class NoteLine {
  const NoteLine(this.spans, [this.attributes = const {}]);

  final List<NoteSpan> spans;
  final Map<String, Object?> attributes;

  String get text => spans.map((s) => s.text).join();
  String? get list => attributes['list'] as String?;
  bool get isChecklist => list == 'checked' || list == 'unchecked';
  bool get isChecked => list == 'checked';
  int get indent => (attributes['indent'] as num?)?.toInt() ?? 0;
  int get header => (attributes['header'] as num?)?.toInt() ?? 0;
  bool get isQuote => attributes['blockquote'] == true;
  bool get isCode => attributes['code-block'] == true;
  String? get align => attributes['align'] as String?;
}

abstract final class NoteDocument {
  static final _checklist = RegExp(r'^(?:- )?\[( |x|X)\] ');
  static final _ordered = RegExp(r'^\d+\. ');

  static const _inlineKeys = {
    'bold',
    'italic',
    'underline',
    'strike',
    'code',
    'font',
    'size',
    'link',
    'color',
    'background',
    'script',
    'small',
  };
  static const _blockKeys = {
    'header',
    'align',
    'list',
    'code-block',
    'blockquote',
    'indent',
    'direction',
    'line-height',
  };
  static const _exclusiveBlockKeys = {
    'header',
    'list',
    'code-block',
    'blockquote',
  };

  /// Splits delta ops into lines. Embeds are dropped (notes have none) and
  /// attribute values the editor could not render are discarded.
  static List<NoteLine> parse(List<Object?> ops) {
    final lines = <NoteLine>[];
    var spans = <NoteSpan>[];
    for (final raw in ops) {
      if (raw is! Map) continue;
      final insert = raw['insert'];
      if (insert is! String) continue;
      final attrs = _clean(raw['attributes']);
      final inline = _pick(attrs, _inlineKeys);
      final parts = insert.split('\n');
      for (var i = 0; i < parts.length; i++) {
        if (parts[i].isNotEmpty) spans.add(NoteSpan(parts[i], inline));
        if (i < parts.length - 1) {
          lines.add(NoteLine(_merge(spans), _pick(attrs, _blockKeys)));
          spans = <NoteSpan>[];
        }
      }
    }
    if (spans.isNotEmpty) lines.add(NoteLine(_merge(spans)));
    if (lines.isEmpty) lines.add(const NoteLine([]));
    return lines;
  }

  /// Turns lines back into normalised delta ops that always end in `\n`.
  static DeltaOps toOps(List<NoteLine> lines) {
    final ops = <Map<String, Object?>>[];
    void push(String text, Map<String, Object?> attrs) {
      if (text.isEmpty) return;
      if (ops.isNotEmpty && _sameAttrs(ops.last['attributes'], attrs)) {
        ops.last['insert'] = '${ops.last['insert']}$text';
        return;
      }
      ops.add({
        'insert': text,
        if (attrs.isNotEmpty) 'attributes': Map<String, Object?>.of(attrs),
      });
    }

    for (final line in lines) {
      for (final span in line.spans) {
        push(span.text, span.attributes);
      }
      push('\n', line.attributes);
    }
    return ops;
  }

  /// [ops] cleaned up into a document the editor can always load.
  static DeltaOps normalize(List<Object?> ops) => toOps(parse(ops));

  /// The same op sequence with embeds removed and unrenderable attribute
  /// values dropped, without re-splitting lines. Used for pasted fragments,
  /// which need not end in a newline.
  static DeltaOps cleanFragment(List<Object?> ops) => [
    for (final raw in ops)
      if (raw is Map && raw['insert'] is String && raw['insert'] != '')
        {
          'insert': raw['insert'],
          if (_clean(raw['attributes']) case final a when a.isNotEmpty)
            'attributes': a,
        },
  ];

  /// One plain-text line per document line, with list markers.
  static List<String> plainLines(List<NoteLine> lines) {
    final out = <String>[];
    final counters = <int, int>{};
    for (final line in lines) {
      final text = line.text;
      if (line.list == 'ordered') {
        final level = line.indent;
        counters.removeWhere((k, _) => k > level);
        final n = (counters[level] ?? 0) + 1;
        counters[level] = n;
        out.add('$n. $text');
        continue;
      }
      counters.clear();
      out.add(switch (line.list) {
        'checked' => '[x] $text',
        'unchecked' => '[ ] $text',
        'bullet' => '- $text',
        _ => text,
      });
    }
    return out;
  }

  static String plainText(List<Object?> ops) => plainLines(parse(ops)).join('\n');

  /// Lines for plain text written without the editor. `[ ]` / `[x]` lines
  /// become checklist items and `- ` lines bullets.
  static List<NoteLine> linesFromPlain(String plain) =>
      [for (final line in plain.split('\n')) _lineFromPlain(line)];

  static DeltaOps fromPlain(String plain) => toOps(linesFromPlain(plain));

  /// The lines a note shows: its formatted body when it has one, otherwise
  /// its plain text read as a document.
  static List<NoteLine> linesOf({List<Object?>? rich, required String content}) =>
      rich == null ? linesFromPlain(content) : parse(rich);

  /// Folds a plain-text edit made outside the editor (a card checkbox, the
  /// dashboard tile, the Assistant, an older app version) into [ops]. Lines
  /// that did not change keep all their formatting; a changed line keeps its
  /// block formatting and whatever inline formatting its unchanged start and
  /// end had; new lines come in plain.
  static DeltaOps reconcile(List<Object?> ops, String plain) {
    final old = parse(ops);
    final next = plain.split('\n');
    final oldPlain = plainLines(old);
    if (_listEquals(oldPlain, next)) return toOps(old);

    final oldKeys = [
      for (var i = 0; i < old.length; i++)
        old[i].list == 'ordered' ? '#. ${old[i].text}' : oldPlain[i],
    ];
    final newKeys = [
      for (final line in next) line.replaceFirst(_ordered, '#. '),
    ];

    final result = <NoteLine>[];
    var oi = 0;
    var ni = 0;
    void flushGap(int oEnd, int nEnd) {
      final paired = (oEnd - oi) < (nEnd - ni) ? oEnd - oi : nEnd - ni;
      for (var k = 0; k < nEnd - ni; k++) {
        final nearOrdered =
            (result.isNotEmpty && result.last.list == 'ordered') ||
            (oEnd < old.length && old[oEnd].list == 'ordered');
        result.add(
          _lineFromPlain(
            next[ni + k],
            old: k < paired ? old[oi + k] : null,
            nearOrdered: nearOrdered,
          ),
        );
      }
      oi = oEnd;
      ni = nEnd;
    }

    for (final (o, n) in _matches(oldKeys, newKeys)) {
      flushGap(o, n);
      result.add(old[o]);
      oi = o + 1;
      ni = n + 1;
    }
    flushGap(old.length, next.length);
    return toOps(result);
  }

  /// A line from plain text. Pairing it with the [old] line it replaces keeps
  /// that line's formatting; a `1. ` prefix only means a numbered item when
  /// the old line was one or a numbered list is right next to it
  /// ([nearOrdered]), since plain notes are full of lines that start with a
  /// number.
  static NoteLine _lineFromPlain(
    String raw, {
    NoteLine? old,
    bool nearOrdered = false,
  }) {
    final attrs = <String, Object?>{...?old?.attributes};
    String? list;
    var body = raw;
    final check = _checklist.firstMatch(raw);
    final ordered = _ordered.firstMatch(raw);
    if (check != null) {
      list = check.group(1) == ' ' ? 'unchecked' : 'checked';
      body = raw.substring(check.end);
    } else if ((old?.list == 'ordered' || nearOrdered) && ordered != null) {
      list = 'ordered';
      body = raw.substring(ordered.end);
    } else if (raw.startsWith('- ')) {
      list = 'bullet';
      body = raw.substring(2);
    }
    if (list != null) {
      attrs.removeWhere((k, _) => _exclusiveBlockKeys.contains(k));
      attrs['list'] = list;
    } else {
      attrs.remove('list');
    }
    final spans = old == null
        ? [if (body.isNotEmpty) NoteSpan(body)]
        : _respan(old.spans, body);
    return NoteLine(spans, attrs);
  }

  /// Re-fits [spans] to [text], keeping the formatting of the unchanged
  /// prefix and suffix. New text in the middle takes the formatting of the
  /// character before it, the way typing does.
  static List<NoteSpan> _respan(List<NoteSpan> spans, String text) {
    final oldText = spans.map((s) => s.text).join();
    if (oldText == text) return spans;
    final maxShared = oldText.length < text.length ? oldText.length : text.length;
    var prefix = 0;
    while (prefix < maxShared && oldText[prefix] == text[prefix]) {
      prefix++;
    }
    var suffix = 0;
    while (suffix < maxShared - prefix &&
        oldText[oldText.length - 1 - suffix] == text[text.length - 1 - suffix]) {
      suffix++;
    }
    final middle = text.substring(prefix, text.length - suffix);
    final at = prefix > 0 ? prefix - 1 : (oldText.isEmpty ? -1 : 0);
    return _merge([
      ..._slice(spans, 0, prefix),
      if (middle.isNotEmpty)
        NoteSpan(middle, at < 0 ? const {} : _attrsAt(spans, at)),
      ..._slice(spans, oldText.length - suffix, oldText.length),
    ]);
  }

  static List<NoteSpan> _slice(List<NoteSpan> spans, int start, int end) {
    final out = <NoteSpan>[];
    var pos = 0;
    for (final span in spans) {
      final s = pos;
      final e = pos + span.text.length;
      pos = e;
      final from = start > s ? start : s;
      final to = end < e ? end : e;
      if (from < to) {
        out.add(NoteSpan(span.text.substring(from - s, to - s), span.attributes));
      }
    }
    return out;
  }

  static Map<String, Object?> _attrsAt(List<NoteSpan> spans, int index) {
    var pos = 0;
    for (final span in spans) {
      pos += span.text.length;
      if (index < pos) return span.attributes;
    }
    return const {};
  }

  /// Index pairs of a longest common subsequence of [a] and [b], after
  /// matching the shared head and tail directly.
  static List<(int, int)> _matches(List<String> a, List<String> b) {
    var head = 0;
    while (head < a.length && head < b.length && a[head] == b[head]) {
      head++;
    }
    var tail = 0;
    while (tail < a.length - head &&
        tail < b.length - head &&
        a[a.length - 1 - tail] == b[b.length - 1 - tail]) {
      tail++;
    }
    final pairs = <(int, int)>[for (var i = 0; i < head; i++) (i, i)];
    final aMid = a.sublist(head, a.length - tail);
    final bMid = b.sublist(head, b.length - tail);
    if (aMid.isNotEmpty &&
        bMid.isNotEmpty &&
        aMid.length * bMid.length <= 1000000) {
      final rows = aMid.length + 1;
      final cols = bMid.length + 1;
      final table = List<int>.filled(rows * cols, 0);
      for (var i = aMid.length - 1; i >= 0; i--) {
        for (var j = bMid.length - 1; j >= 0; j--) {
          table[i * cols + j] = aMid[i] == bMid[j]
              ? table[(i + 1) * cols + j + 1] + 1
              : (table[(i + 1) * cols + j] > table[i * cols + j + 1]
                    ? table[(i + 1) * cols + j]
                    : table[i * cols + j + 1]);
        }
      }
      var i = 0;
      var j = 0;
      while (i < aMid.length && j < bMid.length) {
        if (aMid[i] == bMid[j]) {
          pairs.add((head + i, head + j));
          i++;
          j++;
        } else if (table[(i + 1) * cols + j] >= table[i * cols + j + 1]) {
          i++;
        } else {
          j++;
        }
      }
    }
    for (var k = tail; k > 0; k--) {
      pairs.add((a.length - k, b.length - k));
    }
    return pairs;
  }

  static List<NoteSpan> _merge(List<NoteSpan> spans) {
    final out = <NoteSpan>[];
    for (final span in spans) {
      if (span.text.isEmpty) continue;
      if (out.isNotEmpty && _sameAttrs(out.last.attributes, span.attributes)) {
        out[out.length - 1] = NoteSpan(
          out.last.text + span.text,
          out.last.attributes,
        );
      } else {
        out.add(span);
      }
    }
    return out;
  }

  static Map<String, Object?> _pick(Map<String, Object?> attrs, Set<String> keys) =>
      {
        for (final e in attrs.entries)
          if (keys.contains(e.key)) e.key: e.value,
      };

  static Map<String, Object?> _clean(Object? raw) {
    if (raw is! Map) return const {};
    final out = <String, Object?>{};
    for (final e in raw.entries) {
      final key = e.key;
      final value = e.value;
      if (key is! String || value == null) continue;
      final cleaned = switch (key) {
        'size' => _cleanSize(value),
        'color' || 'background' => _cleanColor(value),
        'header' => value is num && value >= 1 && value <= 6
            ? value.toInt()
            : null,
        'indent' => value is num && value >= 1 && value <= 8
            ? value.toInt()
            : null,
        'list' =>
          const {'bullet', 'ordered', 'checked', 'unchecked'}.contains(value)
              ? value
              : null,
        'align' => const {'left', 'center', 'right', 'justify'}.contains(value)
            ? value
            : null,
        'line-height' => value is num ? value.toDouble() : null,
        'font' || 'link' || 'script' || 'direction' =>
          value is String && value.isNotEmpty ? value : null,
        'bold' ||
        'italic' ||
        'underline' ||
        'strike' ||
        'code' ||
        'small' ||
        'code-block' ||
        'blockquote' => value == true ? true : null,
        _ => null,
      };
      if (cleaned != null) out[key] = cleaned;
    }
    return out;
  }

  static Object? _cleanSize(Object value) {
    if (value is num) return value > 0 ? _sizeString(value.toDouble()) : null;
    if (value is! String) return null;
    if (const {'small', 'large', 'huge'}.contains(value)) return value;
    final trimmed = value.trim().toLowerCase();
    final isPt = trimmed.endsWith('pt');
    final number = double.tryParse(
      trimmed.replaceAll(RegExp(r'(px|pt|em|rem)$'), ''),
    );
    if (number == null || number <= 0) return null;
    if (trimmed.endsWith('em')) return _sizeString(number * 16);
    return _sizeString(isPt ? number * 4 / 3 : number);
  }

  static String _sizeString(double px) {
    final clamped = px.clamp(6.0, 120.0);
    return clamped == clamped.roundToDouble()
        ? clamped.toInt().toString()
        : clamped.toStringAsFixed(1);
  }

  static final _hex = RegExp(r'^#([0-9a-fA-F]{6}|[0-9a-fA-F]{8})$');
  static final _shortHex = RegExp(r'^#([0-9a-fA-F]{3})$');
  static final _rgb = RegExp(
    r'^rgba?\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*(?:,\s*([\d.]+)\s*)?\)$',
  );

  static String? _cleanColor(Object value) {
    if (value is! String) return null;
    final v = value.trim();
    if (_hex.hasMatch(v)) return v.toLowerCase();
    final short = _shortHex.firstMatch(v);
    if (short != null) {
      final s = short.group(1)!;
      return '#${s[0]}${s[0]}${s[1]}${s[1]}${s[2]}${s[2]}'.toLowerCase();
    }
    final rgb = _rgb.firstMatch(v);
    if (rgb == null) return null;
    String hex(int n) => n.clamp(0, 255).toRadixString(16).padLeft(2, '0');
    final alpha = double.tryParse(rgb.group(4) ?? '1') ?? 1;
    if (alpha <= 0) return null;
    final r = int.parse(rgb.group(1)!);
    final g = int.parse(rgb.group(2)!);
    final b = int.parse(rgb.group(3)!);
    final a = alpha >= 1 ? '' : hex((alpha * 255).round());
    return a.isEmpty ? '#${hex(r)}${hex(g)}${hex(b)}' : '#$a${hex(r)}${hex(g)}${hex(b)}';
  }

  static bool _sameAttrs(Object? a, Map<String, Object?> b) {
    final left = a is Map ? a : const {};
    if (left.length != b.length) return false;
    for (final e in b.entries) {
      if (left[e.key] != e.value) return false;
    }
    return true;
  }

  static bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
