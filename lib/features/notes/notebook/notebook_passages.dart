/// Cutting sources into numbered passages and choosing which of them go to
/// the model. An answer cites passage numbers, and those lead back to an
/// exact place in a source.
library;

import 'dart:convert';
import 'dart:math' as math;

import 'notebook_models.dart';

class NotebookPassage {
  const NotebookPassage({
    required this.source,
    required this.start,
    required this.end,
  });

  final NotebookSource source;

  /// The passage is `source.text.substring(start, end)`.
  final int start;
  final int end;

  String get text => source.text.substring(start, end);

  static const _target = 700;
  static const _least = 250;
  static final _blankLine = RegExp(r'\n[ \t]*\n');
  static final _sentence = RegExp('[.!?…]["”’)\\]]*\\s|[。！？]');
  static final _space = RegExp(r'\s');

  /// [source] in passages of a few hundred characters, cut where the text
  /// itself breaks: after a paragraph if one ends in reach, else after a
  /// line, a sentence or a word.
  static List<NotebookPassage> split(NotebookSource source) {
    final text = source.text;
    final out = <NotebookPassage>[];
    var start = 0;
    while (true) {
      while (start < text.length && _space.matchAsPrefix(text, start) != null) {
        start++;
      }
      if (start >= text.length) return out;
      var next = text.length;
      if (text.length - start > _target * 1.3) {
        final window = text.substring(start, start + _target);
        int after(Pattern pattern) {
          var found = -1;
          for (final m in pattern.allMatches(window)) {
            if (m.end >= _least) found = m.end;
          }
          return found;
        }

        var cut = after(_blankLine);
        if (cut < 0) cut = after('\n');
        if (cut < 0) cut = after(_sentence);
        if (cut < 0) cut = after(_space);
        if (cut < 0) {
          cut = window.length;
          final unit = window.codeUnitAt(cut - 1);
          if (unit >= 0xD800 && unit <= 0xDBFF) cut--;
        }
        next = start + cut;
      }
      var end = next;
      while (end > start && _space.matchAsPrefix(text, end - 1) != null) {
        end--;
      }
      out.add(NotebookPassage(source: source, start: start, end: end));
      start = next;
    }
  }
}

/// The passages that go along with one request, numbered from 1.
class NotebookExcerpt {
  const NotebookExcerpt(this.passages, {required this.partial});

  final List<NotebookPassage> passages;

  /// Some passages of the sources were left out to fit the budget.
  final bool partial;

  /// Picks at most [maxBytes] (UTF-8) worth of passages from [sources].
  ///
  /// Everything goes along when it fits. Otherwise [query] decides: the
  /// passages that match it best are kept. Without a query, or when nothing
  /// matches, passages are taken evenly through every source, so a study
  /// guide covers the end of a book as well as its first chapter.
  static NotebookExcerpt pick(
    List<NotebookSource> sources, {
    required int maxBytes,
    String query = '',
  }) {
    final all = [for (final s in sources) ...NotebookPassage.split(s)];
    final sizes = [for (final p in all) utf8.encode(p.text).length + 8];
    final total = sizes.fold(0, (a, b) => a + b);
    if (total <= maxBytes) return NotebookExcerpt(all, partial: false);

    final ranked = _rank(all, query);
    final keep = <int>{};
    var used = 0;
    void take(int i) {
      if (keep.contains(i) || used + sizes[i] > maxBytes) return;
      keep.add(i);
      used += sizes[i];
    }

    if (ranked.isEmpty) {
      final step = total / maxBytes;
      for (var at = 0.0; at < all.length; at += step) {
        take(at.floor());
      }
    } else {
      // The opening of each source says what it is, which the best matches
      // on their own often don't.
      if (sources.length <= 12) {
        for (var i = 0; i < all.length; i++) {
          if (i == 0 || all[i].source.id != all[i - 1].source.id) take(i);
        }
      }
      for (final i in ranked) {
        take(i);
        // A match is easier to read with what follows it.
        if (i + 1 < all.length && all[i + 1].source.id == all[i].source.id) {
          take(i + 1);
        }
        if (used > maxBytes * 0.97) break;
      }
    }
    return NotebookExcerpt([
      for (var i = 0; i < all.length; i++)
        if (keep.contains(i)) all[i],
    ], partial: true);
  }

  /// Indexes of the passages sharing words with [query], best first (BM25).
  static List<int> _rank(List<NotebookPassage> passages, String query) {
    final terms = words(query).toSet();
    if (terms.isEmpty) return const [];
    final counts = <Map<String, int>>[];
    final lengths = <int>[];
    final containing = <String, int>{};
    for (final p in passages) {
      final found = <String, int>{};
      var length = 0;
      for (final w in words('${p.source.title} ${p.text}')) {
        length++;
        if (terms.contains(w)) found[w] = (found[w] ?? 0) + 1;
      }
      for (final w in found.keys) {
        containing[w] = (containing[w] ?? 0) + 1;
      }
      counts.add(found);
      lengths.add(length);
    }
    final average =
        lengths.fold(0, (a, b) => a + b) / math.max(1, passages.length);
    final scores = <int, double>{};
    for (var i = 0; i < passages.length; i++) {
      var score = 0.0;
      for (final MapEntry(key: word, value: n) in counts[i].entries) {
        final df = containing[word]!;
        final idf = math.log(1 + (passages.length - df + 0.5) / (df + 0.5));
        score +=
            idf * n * 2.2 / (n + 1.2 * (0.25 + 0.75 * lengths[i] / average));
      }
      if (score > 0) scores[i] = score;
    }
    return scores.keys.toList()..sort((a, b) {
      final byScore = scores[b]!.compareTo(scores[a]!);
      return byScore != 0 ? byScore : a.compareTo(b);
    });
  }

  static final _word = RegExp(r'[\p{L}\p{N}]+', unicode: true);
  static final _cjk = RegExp(r'[぀-ヿ㐀-鿿]');

  /// Lower-case words of [text]; Chinese and Japanese, which write no
  /// spaces, as pairs of characters.
  static Iterable<String> words(String text) sync* {
    for (final m in _word.allMatches(text.toLowerCase())) {
      final word = m[0]!;
      if (_cjk.hasMatch(word)) {
        if (word.length == 1) yield word;
        for (var i = 0; i + 1 < word.length; i++) {
          yield word.substring(i, i + 2);
        }
      } else if (word.length > 2 || int.tryParse(word) != null) {
        yield word;
      }
    }
  }

  /// The passages as the model reads them, grouped under their sources.
  String toPrompt() {
    final out = StringBuffer();
    String? current;
    for (final (i, p) in passages.indexed) {
      if (p.source.id != current) {
        if (current != null) out.writeln('</source>\n');
        current = p.source.id;
        out.writeln('<source title="${p.source.title.replaceAll('"', "'")}">');
      }
      out.writeln('[${i + 1}] ${p.text}');
    }
    if (current != null) out.write('</source>');
    return out.toString();
  }
}

/// Reading and rewriting the `[12]` references in a model's text.
abstract final class NotebookReferences {
  static final _group = RegExp(
    r'([ \t]?)[\[【]\s*\^?(\d{1,4}(?:\s*[,;、，–-]\s*\^?\d{1,4})*)\s*[\]】](?!\()',
  );
  static final _unfinished = RegExp(r'[ \t]?[\[【][\d\s,;^–-]*$');
  static final _shown = RegExp(r'[ \t]?\[\d{1,4}\]');
  static final _code = RegExp(r'```[\s\S]*?(?:```|$)|`[^`\n]*`');

  /// Applies [change] to everything but code, where `list[0]` is no
  /// reference.
  static String _outsideCode(String text, String Function(String) change) {
    final out = StringBuffer();
    var at = 0;
    for (final m in _code.allMatches(text)) {
      out
        ..write(change(text.substring(at, m.start)))
        ..write(m[0]);
      at = m.end;
    }
    out.write(change(text.substring(at)));
    return out.toString();
  }

  /// Turns the passage numbers in [raw] into references numbered 1, 2, 3 in
  /// reading order, each with the passage it points at. A number that was
  /// never sent is dropped: it cannot be checked.
  static (String, List<NotebookCitation>) resolve(
    String raw,
    List<NotebookPassage> passages,
  ) {
    final numbers = <int, int>{};
    final citations = <NotebookCitation>[];
    String renumber(Match m) {
      final cited = _expand(m[2]!);
      // "[2024]" quoted from a source is text, not a reference.
      if (cited.every((n) => n > passages.length && n >= 1000)) return m[0]!;
      final shown = <int>{};
      for (final n in cited) {
        if (n < 1 || n > passages.length) continue;
        shown.add(
          numbers.putIfAbsent(n, () {
            final p = passages[n - 1];
            citations.add(
              NotebookCitation(
                number: citations.length + 1,
                sourceId: p.source.id,
                sourceTitle: p.source.title,
                start: p.start,
                quote: p.text,
              ),
            );
            return citations.length;
          }),
        );
      }
      if (shown.isEmpty) return '';
      return '${m[1]}${shown.map((n) => '[$n]').join()}';
    }

    final text = _outsideCode(
      raw,
      (part) => part.replaceAllMapped(_group, renumber),
    );
    return (text.trim(), citations);
  }

  static List<int> _expand(String group) {
    final out = <int>[];
    for (final part in group.split(RegExp(r'[,;、，]'))) {
      final ends = [
        for (final n in RegExp(r'\d+').allMatches(part)) int.parse(n[0]!),
      ];
      if (ends.length == 2 && ends[1] > ends[0] && ends[1] - ends[0] < 6) {
        for (var n = ends[0]; n <= ends[1]; n++) {
          out.add(n);
        }
      } else {
        out.addAll(ends);
      }
    }
    return out;
  }

  /// [raw] while it is still being written: references only mean something
  /// once the reply is complete, so they stay hidden until then.
  static String hidden(String raw) => _outsideCode(
    raw,
    (part) => part.replaceAll(_group, ''),
  ).replaceFirst(_unfinished, '');

  /// An answer's text without its references, for copying and for the
  /// model's view of earlier turns.
  static String strip(String text) =>
      _outsideCode(text, (part) => part.replaceAll(_shown, ''));
}
