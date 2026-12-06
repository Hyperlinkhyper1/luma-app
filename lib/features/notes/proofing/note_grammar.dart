import 'note_proofing.dart';

/// Grammar and punctuation checks for one paragraph of a note.
///
/// These are rules, not a language model: each looks for a pattern that is
/// almost always a mistake (a doubled word, "could of", "a apple") and
/// proposes the fix. Spacing, doubled words and sentence capitals are
/// checked in every language that separates words with spaces; the word
/// rules are English only.
abstract final class NoteGrammar {
  static List<ProofIssue> check(String line, String language) {
    final lang = baseLanguage(language);
    if (const {'zh', 'ja', 'ko', 'th'}.contains(lang)) return const [];
    final issues = <ProofIssue>[];
    final words = [for (final m in _word.allMatches(line)) m];
    _repeatedWords(line, lang, words, issues);
    _doubleSpaces(line, issues);
    _spaceBeforePunctuation(line, lang, issues);
    _missingSpace(line, issues);
    _sentenceCapitals(line, issues);
    if (lang == 'en') {
      _lowercaseI(line, issues);
      _articles(line, words, issues);
      _phrases(line, issues);
    }
    return issues;
  }

  /// `en-GB` → `en`.
  static String baseLanguage(String language) =>
      language.toLowerCase().split(RegExp('[-_]')).first;

  static final _word = RegExp(r"[\p{L}\p{M}][\p{L}\p{M}'’]*", unicode: true);
  static final _onlySpaces = RegExp(r'^ +$');

  /// Doubled words a sentence can really need ("I had had enough").
  static const Map<String, Set<String>> _doubleOk = {
    'en': {'had', 'that'},
    'nl': {'die', 'dat'},
    'fr': {'nous', 'vous'},
    'es': {},
  };

  static void _repeatedWords(
    String line,
    String lang,
    List<RegExpMatch> words,
    List<ProofIssue> out,
  ) {
    final ok = _doubleOk[lang] ?? const <String>{};
    for (var i = 1; i < words.length; i++) {
      final a = words[i - 1];
      final b = words[i];
      final first = a.group(0)!;
      final lower = first.toLowerCase();
      if (lower != b.group(0)!.toLowerCase() || ok.contains(lower)) continue;
      if (!_onlySpaces.hasMatch(line.substring(a.end, b.start))) continue;
      out.add(
        ProofIssue(
          start: a.start,
          text: line.substring(a.start, b.end),
          rule: ProofRule.repeatedWord,
          suggestions: [first],
        ),
      );
    }
  }

  static final _doubleSpace = RegExp(r'(?<=\S) {2,}(?=\S)');

  static void _doubleSpaces(String line, List<ProofIssue> out) {
    for (final m in _doubleSpace.allMatches(line)) {
      out.add(
        ProofIssue(
          start: m.start,
          text: m.group(0)!,
          rule: ProofRule.doubleSpace,
          suggestions: const [' '],
        ),
      );
    }
  }

  static final _spaceBefore = RegExp(
    r'''(?<=[\p{L}\p{N})\]"'’”]) +([,.;:!?])(?=\s|$)''',
    unicode: true,
  );

  static void _spaceBeforePunctuation(
    String line,
    String lang,
    List<ProofIssue> out,
  ) {
    for (final m in _spaceBefore.allMatches(line)) {
      final mark = m.group(1)!;
      // French sets a space before ; : ! and ? on purpose.
      if (lang == 'fr' && ';:!?'.contains(mark)) continue;
      out.add(
        ProofIssue(
          start: m.start,
          text: m.group(0)!,
          rule: ProofRule.spaceBeforePunctuation,
          suggestions: [mark],
        ),
      );
    }
  }

  static final _commaNoSpace = RegExp(r'(?<=\p{L}),(?=\p{L})', unicode: true);
  static final _stopNoSpace = RegExp(
    r'(?<=\p{Ll}\p{Ll})([.!?])(?=\p{Lu}\p{Ll})',
    unicode: true,
  );

  static void _missingSpace(String line, List<ProofIssue> out) {
    for (final pattern in [_commaNoSpace, _stopNoSpace]) {
      for (final m in pattern.allMatches(line)) {
        if (_inAddress(line, m.start)) continue;
        out.add(
          ProofIssue(
            start: m.start,
            text: m.group(0)!,
            rule: ProofRule.missingSpace,
            suggestions: ['${m.group(0)!} '],
          ),
        );
      }
    }
  }

  /// Whether [offset] sits in something that is not prose: a web address,
  /// a file name, an email.
  static bool _inAddress(String line, int offset) {
    var start = offset;
    while (start > 0 && line[start - 1] != ' ') {
      start--;
    }
    var end = offset;
    while (end < line.length && line[end] != ' ') {
      end++;
    }
    final token = line.substring(start, end);
    return token.contains('/') ||
        token.contains('@') ||
        token.contains('://') ||
        token.contains('_') ||
        RegExp(r'\d').hasMatch(token);
  }

  /// Words that end in a full stop without ending the sentence.
  static const Set<String> _abbreviations = {
    'e.g',
    'eg',
    'i.e',
    'ie',
    'etc',
    'vs',
    'mr',
    'mrs',
    'ms',
    'dr',
    'st',
    'no',
    'nr',
    'approx',
    'incl',
    'inc',
    'ltd',
    'jr',
    'sr',
    'cf',
    'a.m',
    'p.m',
    'fig',
    'prof',
    'dept',
    'est',
    'misc',
    'resp',
    'bijv',
    'bv',
    'o.a',
    'd.w.z',
    'm.a.w',
    'enz',
    'ca',
    'blz',
    'evt',
    'i.p.v',
    'm.b.t',
    't.o.v',
    'a.u.b',
    'dhr',
    'mevr',
    'jl',
    'vnl',
    'z.s.m',
    'p',
    'pp',
    'ex',
    'c.-à-d',
    'mme',
    'env',
    'ej',
    'sra',
    'ud',
    'uds',
    'pág',
    'aprox',
  };

  static final _sentenceEnd = RegExp(
    r'''([.!?])["'”’)\]]* +([\p{Ll}][\p{L}\p{M}'’]*)''',
    unicode: true,
  );

  static void _sentenceCapitals(String line, List<ProofIssue> out) {
    for (final m in _sentenceEnd.allMatches(line)) {
      final mark = m.group(1)!;
      final markAt = m.start;
      if (mark == '.') {
        if (markAt > 0 &&
            (line[markAt - 1] == '.' || line[markAt - 1] == '…')) {
          continue;
        }
        var start = markAt;
        while (start > 0 && !' (["\'“‘'.contains(line[start - 1])) {
          start--;
        }
        final before = line.substring(start, markAt).toLowerCase();
        if (before.isEmpty ||
            before.length == 1 ||
            _abbreviations.contains(before) ||
            RegExp(r'\d').hasMatch(before)) {
          continue;
        }
      }
      final word = m.group(2)!;
      final wordAt = m.end - word.length;
      if (m.end < line.length && '.@/_'.contains(line[m.end])) continue;
      out.add(
        ProofIssue(
          start: wordAt,
          text: word,
          rule: ProofRule.capitalization,
          suggestions: [_capitalize(word)],
        ),
      );
    }
  }

  static final _lowerI = RegExp(
    r"(?<![\p{L}\p{N}'’.\-])i(?=['’](?:m|ve|ll|d)(?![\p{L}])|(?![\p{L}\p{N}'’.\-]))",
    unicode: true,
  );

  static void _lowercaseI(String line, List<ProofIssue> out) {
    for (final m in _lowerI.allMatches(line)) {
      out.add(
        ProofIssue(
          start: m.start,
          text: 'i',
          rule: ProofRule.lowercaseI,
          suggestions: const ['I'],
        ),
      );
    }
  }

  /// After these, "a" is a letter or a label rather than an article
  /// ("plan a is fine", "option a or b").
  static const Set<String> _notAfterArticle = {
    'is',
    'are',
    'was',
    'were',
    'will',
    'and',
    'or',
    'of',
    'in',
    'on',
    'at',
    'as',
    'if',
    'it',
    'to',
    'by',
    'for',
  };

  static void _articles(
    String line,
    List<RegExpMatch> words,
    List<ProofIssue> out,
  ) {
    for (var i = 0; i + 1 < words.length; i++) {
      final article = words[i].group(0)!;
      final lower = article.toLowerCase();
      if (lower != 'a' && lower != 'an') continue;
      final next = words[i + 1];
      if (!_onlySpaces.hasMatch(line.substring(words[i].end, next.start))) {
        continue;
      }
      final word = next.group(0)!;
      if (_notAfterArticle.contains(word.toLowerCase())) continue;
      // A capital A mid-sentence is a label ("Plan A"), not an article.
      if (article == 'A' && !_atSentenceStart(line, words[i].start)) continue;
      final vowel = _startsWithVowelSound(word, line, next.end);
      if (vowel == null) continue;
      final String fix;
      if (lower == 'a' && vowel) {
        fix = article == 'A' ? 'An' : (article == 'a' ? 'an' : 'AN');
      } else if (lower == 'an' && !vowel) {
        fix = article[0] == 'A' ? 'A' : 'a';
      } else {
        continue;
      }
      out.add(
        ProofIssue(
          start: words[i].start,
          text: article,
          rule: ProofRule.article,
          suggestions: [fix],
        ),
      );
    }
  }

  static bool _atSentenceStart(String line, int offset) {
    var i = offset - 1;
    while (i >= 0 && line[i] == ' ') {
      i--;
    }
    return i < 0 || '.!?:"“'.contains(line[i]);
  }

  static const _consonantU = [
    'uni',
    'use',
    'usa',
    'usu',
    'uti',
    'ure',
    'uri',
    'uro',
    'ura',
    'uru',
    'ufo',
    'ubi',
    'uku',
    'ute',
    'uto',
    'uvu',
  ];
  static const _vowelUni = ['unin', 'unim', 'unid'];
  static const _silentH = ['hour', 'honest', 'honor', 'honour', 'heir'];

  /// Whether [word] is said starting with a vowel sound, or null when that
  /// can't be told from its spelling.
  static bool? _startsWithVowelSound(String word, String line, int end) {
    if (RegExp(r'\d').hasMatch(word)) return null;
    // "an x-ray", "a T-shirt": a letter on its own is said by name.
    if (end < line.length && line[end] == '-' && word.length == 1) {
      return 'aefhilmnorsx'.contains(word.toLowerCase());
    }
    final letters = word.replaceAll(RegExp("['’]"), '');
    if (letters.length >= 2 && letters == letters.toUpperCase()) {
      return 'AEFHILMNORSX'.contains(letters[0]);
    }
    final lower = word.toLowerCase();
    if (lower.startsWith('herb')) return null;
    if (_silentH.any(lower.startsWith)) return true;
    if (lower.startsWith('u')) {
      if (_vowelUni.any(lower.startsWith)) return true;
      return !_consonantU.any(lower.startsWith);
    }
    if (lower.startsWith('eu') ||
        lower.startsWith('ewe') ||
        lower.startsWith('oui') ||
        lower == 'one' ||
        lower == 'once') {
      return false;
    }
    return 'aeio'.contains(lower[0]);
  }

  static const _aux = {
    'do',
    'does',
    'did',
    'will',
    'would',
    'can',
    'could',
    'should',
    'may',
    'might',
    'must',
    'shall',
    'to',
    'let',
    'make',
    'made',
    'help',
    "doesn't",
    "didn't",
    "won't",
    "can't",
    "couldn't",
    "wouldn't",
    "shouldn't",
    "mustn't",
    'doesn’t',
    'didn’t',
    'won’t',
    'can’t',
    'couldn’t',
    'wouldn’t',
    'shouldn’t',
    'mustn’t',
  };

  static bool _afterAux(String line, Match m) {
    final before = line.substring(0, m.start).trimRight();
    final last = RegExp(r"[\p{L}'’]+$", unicode: true).firstMatch(before);
    return last != null && _aux.contains(last.group(0)!.toLowerCase());
  }

  static final List<_Phrase> _englishPhrases = [
    _Phrase(
      r'(could|should|would|must|might|may)( +)of(?! +course)',
      (m) => '${m[1]}${m[2]}have',
    ),
    _Phrase(r'your( +)welcome', (m) => "you're${m[1]}welcome"),
    _Phrase(r"it['’]s( +)own", (m) => 'its${m[1]}own'),
    _Phrase(
      r'(more|less|better|worse|bigger|smaller|greater|rather|other|larger|'
      r'faster|slower|higher|lower|older|younger|easier|harder|longer|'
      r'shorter|stronger|cheaper)( +)then',
      (m) => '${m[1]}${m[2]}than',
    ),
    _Phrase(r'their( +)(is|are|was|were)', (m) => 'there${m[1]}${m[2]}'),
    _Phrase(r'an( +)other', (_) => 'another'),
    _Phrase(r'irregardless', (_) => 'regardless'),
    _Phrase(
      r'for( +)all( +)intensive( +)purposes',
      (_) => 'for all intents and purposes',
    ),
    _Phrase(r'every( +)since', (m) => 'ever${m[1]}since'),
    _Phrase(r'never( +)the( +)less', (_) => 'nevertheless'),
    _Phrase(r'none( +)the( +)less', (_) => 'nonetheless'),
    _Phrase(
      r"(he|she|it)( +)don['’]t",
      (m) => "${m[1]}${m[2]}doesn't",
      rule: ProofRule.agreement,
    ),
    _Phrase(
      r'(they|we|you)( +)was',
      (m) => '${m[1]}${m[2]}were',
      rule: ProofRule.agreement,
    ),
    _Phrase(
      r'(he|she|it)( +)have',
      (m) => '${m[1]}${m[2]}has',
      rule: ProofRule.agreement,
      unless: _afterAux,
    ),
    _Phrase(
      r'I( +)has',
      (m) => 'I${m[1]}have',
      rule: ProofRule.agreement,
      caseSensitive: true,
    ),
  ];

  static void _phrases(String line, List<ProofIssue> out) {
    for (final phrase in _englishPhrases) {
      for (final m in phrase.pattern.allMatches(line)) {
        if (phrase.unless?.call(line, m) ?? false) continue;
        final found = m.group(0)!;
        out.add(
          ProofIssue(
            start: m.start,
            text: found,
            rule: phrase.rule,
            suggestions: [_matchCase(found, phrase.fix(m))],
          ),
        );
      }
    }
  }

  static String _capitalize(String word) =>
      word.isEmpty ? word : word[0].toUpperCase() + word.substring(1);

  /// The [fix] with [found]'s first-letter case.
  static String _matchCase(String found, String fix) {
    if (found.isEmpty || fix.isEmpty) return fix;
    final upper = found[0] != found[0].toLowerCase();
    return upper ? _capitalize(fix) : fix[0].toLowerCase() + fix.substring(1);
  }
}

class _Phrase {
  _Phrase(
    String pattern,
    this.fix, {
    this.rule = ProofRule.wordChoice,
    this.unless,
    bool caseSensitive = false,
  }) : pattern = RegExp(
         "(?<![\\p{L}\\p{N}'’])(?:$pattern)(?![\\p{L}\\p{N}'’])",
         caseSensitive: caseSensitive,
         unicode: true,
       );

  final RegExp pattern;
  final String Function(Match m) fix;
  final ProofRule rule;
  final bool Function(String line, Match m)? unless;
}
