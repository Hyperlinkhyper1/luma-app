import 'dart:async';

import 'package:flutter/foundation.dart';

import 'note_grammar.dart';
import 'note_spelling.dart';

/// What kind of problem a [ProofIssue] is. Spelling is underlined red,
/// everything else blue, like a word processor.
enum ProofKind { spelling, grammar }

/// The check that raised an issue; the editor shows a sentence per rule.
enum ProofRule {
  spelling,
  repeatedWord,
  capitalization,
  lowercaseI,
  article,
  doubleSpace,
  spaceBeforePunctuation,
  missingSpace,
  wordChoice,
  agreement;

  ProofKind get kind =>
      this == ProofRule.spelling ? ProofKind.spelling : ProofKind.grammar;
}

/// One flagged stretch of a note: where it is, what it says, and what could
/// go there instead. Offsets are into the document's plain text, which
/// matches the editor's own offsets (an embed counts as one character).
@immutable
class ProofIssue {
  const ProofIssue({
    required this.start,
    required this.text,
    required this.rule,
    this.suggestions = const [],
    this.suggestionsPending = false,
  });

  final int start;

  /// The flagged text exactly as it is in the note.
  final String text;
  final ProofRule rule;

  /// Replacements, best first. An empty string means "delete it".
  final List<String> suggestions;

  /// The checker has replacements that were not looked up yet; see
  /// [NoteProofreader.suggest].
  final bool suggestionsPending;

  int get length => text.length;
  int get end => start + text.length;
  ProofKind get kind => rule.kind;

  bool contains(int offset) => offset >= start && offset <= end;

  ProofIssue moved(int start) => ProofIssue(
    start: start,
    text: text,
    rule: rule,
    suggestions: suggestions,
    suggestionsPending: suggestionsPending,
  );

  ProofIssue withSuggestions(List<String> found) => ProofIssue(
    start: start,
    text: text,
    rule: rule,
    suggestions: found,
  );

  @override
  bool operator ==(Object other) =>
      other is ProofIssue &&
      other.start == start &&
      other.text == text &&
      other.rule == rule &&
      other.suggestionsPending == suggestionsPending &&
      listEquals(other.suggestions, suggestions);

  @override
  int get hashCode => Object.hash(
    start,
    text,
    rule,
    suggestionsPending,
    Object.hashAll(suggestions),
  );

  @override
  String toString() => 'ProofIssue($rule @$start "$text" → $suggestions)';
}

/// A range of the note that is never checked: code, links, embeds.
typedef ProofSkip = ({int start, int end});

/// Checks a note's text for spelling and grammar, all on this device.
///
/// Spelling comes from the operating system's own spell checker where there
/// is one (Windows, Android, iOS) plus a short list of common misspellings
/// that works everywhere; grammar comes from [NoteGrammar]'s rules. Each
/// paragraph's result is cached by its text, so while someone types only the
/// paragraph they are in is checked again.
class NoteProofreader {
  NoteProofreader({SpellBackend? spelling})
    : _spelling = spelling ?? SpellBackend.platform();

  final SpellBackend _spelling;
  final Map<String, List<ProofIssue>> _cache = {};

  static const _cacheLimit = 4000;

  /// Whether the device has a real spell checker for [language]; without one
  /// only the built-in list of common misspellings is used.
  Future<bool> hasDictionary(String language) => _spelling.supports(language);

  /// Every issue in [text], sorted by where it starts. [words] are the
  /// user's own dictionary and [ignored] what they chose to skip for now;
  /// both match regardless of case. Nothing inside [skip] is checked.
  ///
  /// A long note is checked a little at a time with frames in between;
  /// [onProgress] is told what was found so far and how far into [text] the
  /// check has got, so underlines can appear while the rest is still read.
  Future<List<ProofIssue>> check(
    String text, {
    required String language,
    Set<String> words = const {},
    Set<String> ignored = const {},
    List<ProofSkip> skip = const [],
    void Function(List<ProofIssue> found, int checkedTo)? onProgress,
  }) async {
    final masked = mask(text, skip);
    final known = {for (final w in words) w.toLowerCase()};
    final skipped = {for (final w in ignored) w.toLowerCase()};
    final issues = <ProofIssue>[];
    final clock = Stopwatch()..start();
    var lineStart = 0;
    while (lineStart <= masked.length) {
      var lineEnd = masked.indexOf('\n', lineStart);
      if (lineEnd < 0) lineEnd = masked.length;
      final line = masked.substring(lineStart, lineEnd);
      if (line.trim().isNotEmpty) {
        for (final issue in await _checkLine(line, language)) {
          final key = issue.text.toLowerCase();
          if (skipped.contains(key)) continue;
          if (issue.kind == ProofKind.spelling && known.contains(key)) {
            continue;
          }
          issues.add(issue.moved(issue.start + lineStart));
        }
      }
      lineStart = lineEnd + 1;
      if (clock.elapsedMilliseconds > 8) {
        // A long note checked for the first time: let a frame through.
        onProgress?.call(List.unmodifiable(issues), lineStart);
        await Future<void>.delayed(Duration.zero);
        clock.reset();
      }
    }
    issues.sort((a, b) => a.start.compareTo(b.start));
    return issues;
  }

  Future<List<ProofIssue>> _checkLine(String line, String language) async {
    final key = '$language\u0000$line';
    final cached = _cache[key];
    if (cached != null) return cached;
    final issues = <ProofIssue>[
      ...NoteGrammar.check(line, language),
      ...await NoteSpelling.check(line, language, _spelling),
    ];
    final kept = _dropOverlaps(issues);
    if (_cache.length >= _cacheLimit) _cache.clear();
    _cache[key] = kept;
    return kept;
  }

  /// When two checks flag the same words, the spelling one wins: a
  /// misspelled word is the thing to fix first.
  static List<ProofIssue> _dropOverlaps(List<ProofIssue> issues) {
    issues.sort((a, b) {
      final byStart = a.start.compareTo(b.start);
      if (byStart != 0) return byStart;
      return a.kind.index.compareTo(b.kind.index);
    });
    final kept = <ProofIssue>[];
    for (final issue in issues) {
      final clash = kept.indexWhere(
        (k) => issue.start < k.end && k.start < issue.end,
      );
      if (clash < 0) {
        kept.add(issue);
      } else if (issue.kind == ProofKind.spelling &&
          kept[clash].kind != ProofKind.spelling) {
        kept[clash] = issue;
      }
    }
    return kept;
  }

  /// [text] with everything in [skip] and every embed turned into spaces, so
  /// offsets stay put but nothing there is read.
  static String mask(String text, List<ProofSkip> skip) {
    final units = text.codeUnits.toList();
    for (var i = 0; i < units.length; i++) {
      if (units[i] == 0xFFFC) units[i] = 0x20;
    }
    for (final range in skip) {
      final end = range.end.clamp(0, units.length);
      for (var i = range.start.clamp(0, end); i < end; i++) {
        if (units[i] != 0x0A) units[i] = 0x20;
      }
    }
    return String.fromCharCodes(units);
  }

  /// Replacements for a misspelled [word], fetched only when someone looks
  /// at it: in the right-click menu or the proofing pane.
  Future<List<String>> suggest(String word, String language) async {
    final List<String> found;
    try {
      found = await _spelling.suggest(word, NoteGrammar.baseLanguage(language));
    } catch (_) {
      return const [];
    }
    return [
      for (final s in found.take(5))
        if (s != word) s,
    ];
  }

  void dispose() => _spelling.dispose();
}

final _wordChar = RegExp(r"[\p{L}\p{M}\p{N}'’]", unicode: true);

/// Moves [issues] found in an older copy of the note into [text]: each is
/// carried by [move] (an edit's position transform) and kept only if the
/// same words are still there.
List<ProofIssue> carryProofIssues(
  List<ProofIssue> issues,
  String text,
  int Function(int offset) move,
) {
  final carried = <ProofIssue>[];
  for (final issue in issues) {
    final start = move(issue.start);
    final end = start + issue.length;
    if (start < 0 || end > text.length) continue;
    if (text.substring(start, end) != issue.text) continue;
    if (issue.kind == ProofKind.spelling &&
        ((start > 0 && _wordChar.hasMatch(text[start - 1])) ||
            (end < text.length && _wordChar.hasMatch(text[end])))) {
      // Typed onto: it is a different word now, wait for the next check.
      continue;
    }
    carried.add(issue.start == start ? issue : issue.moved(start));
  }
  return carried;
}
