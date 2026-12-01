/// The AI Detector's brain: a set of statistical writing-style checks that
/// estimate how machine-generated a piece of text reads.
///
/// There is deliberately no neural network here — no network calls, no
/// embeddings, nothing that leaves the device. Every signal is arithmetic on
/// the words themselves, weighed by a small fitted formula, in the same
/// spirit as stylometry: LLM output tends to be *uniform* (steady sentence
/// lengths, tidy paragraphs, formal register) and leans on a recognisable
/// vocabulary. Humans are burstier and sloppier.
///
/// The one exception is the signature scan, which does not measure style at
/// all. It looks for a self-reference ("I'm Claude", a Claude model id),
/// which names an author outright where no statistic can, and for invisible
/// characters. Those are reported as what they are, hidden characters: a
/// keyboard does not type them, so they were pasted in from somewhere, but
/// AI tools, "humanizers", web pages and word processors all leave them, so
/// they never name an author.
///
/// Each check produces an [AiTrigger] with a 0..1 strength, and the score
/// is built in two layers.
///
/// *The style model* is a logistic regression over rhythm and register
/// measurements: sentence-length spread and average, vocabulary variety,
/// word length, contractions, parentheses, semicolons, ellipses, digits,
/// lowercase slips, plus the strengths of the stock-phrase, voice,
/// sentence-extremes and repeated-opener checks. Its weights were fitted on
/// a labelled corpus of human and AI texts rather than picked by hand, and
/// it was scored on a held-out half it never saw. See [_styleModel].
///
/// *One-way* checks (see [AiTrigger.oneWay]) look for things only generated
/// text tends to carry: chat formatting, a corrective contrast, an em-dash
/// storm, a watermark. Finding one is evidence; finding none is not
/// evidence of a human hand, since most generated text carries none of
/// them. These therefore only ever add to the score.
///
/// The two are combined the way independent suspicions combine, so either
/// can carry a verdict alone. Checks whose sample is too small to mean
/// anything stay out entirely rather than defaulting to "human". Every check
/// also reports the exact stretches of text it matched as [AiHighlight]s, so
/// the report can paint its evidence onto the source.
///
/// None of this is proof. On held-out data the engine ranks a random AI
/// text above a random human one about nine times in ten, and around one
/// human text in ten still lands in "Likely AI" — more for formal writing
/// such as school essays. The report should be read as a reason to look
/// closer, never as a conviction.
library;

import 'dart:math' as math;

import '../../../../l10n/current_l.dart';

/// One measured signal in the report.
class AiTrigger {
  const AiTrigger({
    required this.id,
    required this.title,
    required this.detail,
    required this.strength,
    this.evidence = const [],
    this.oneWay = false,
    this.measured = true,
  });

  /// Stable identifier, e.g. `burstiness`.
  final String id;

  /// Short headline shown in the report list.
  final String title;

  /// One or two sentences explaining what was measured and why it matters.
  final String detail;

  /// 0..1 — how strongly this check fired. Below ~0.15 it counts as quiet.
  final double strength;

  /// Concrete proof pulled from the text: matched phrases, measured ranges,
  /// rates. Shown as chips under the trigger so the verdict can be checked.
  final List<String> evidence;

  /// True when this check can only ever *incriminate*.
  ///
  /// Finding a stock phrase, an em-dash storm or a watermark is evidence the
  /// text was generated. Finding none of them is not evidence it was not —
  /// plenty of generated text carries no stock phrase at all. A one-way
  /// check therefore adds to the score when it fires and abstains when it
  /// does not, instead of voting the score down the way a genuinely
  /// two-sided measurement can.
  final bool oneWay;

  /// False when the text was too short for this check to measure anything.
  /// Such a check stays out of the score entirely instead of voting
  /// "human" by default. This used to be inferred from the English wording
  /// of [detail], which silently broke in every other language.
  final bool measured;

  bool get fired => strength >= 0.15;
}

/// Where a highlight came from. Each kind carries its own [severity] so the
/// renderer can paint a conclusive signature differently from a mild
/// stylistic tell, and so overlapping flags resolve to the stronger one.
enum AiHighlightKind {
  emDash,
  passive,
  opener,
  phrase,
  assistant,
  claudeName,
  watermark;

  /// Short name used in the highlight legend.
  String get label => switch (this) {
    AiHighlightKind.emDash => currentL.aiDetectorHighlightEmDash,
    AiHighlightKind.passive => currentL.aiDetectorHighlightPassiveVoice,
    AiHighlightKind.opener => currentL.aiDetectorHighlightTransitionOpener,
    AiHighlightKind.phrase => currentL.aiDetectorHighlightAiFavoritePhrase,
    AiHighlightKind.assistant => currentL.aiDetectorHighlightAssistantBoilerplate,
    AiHighlightKind.claudeName => currentL.aiDetectorHighlightClaudeSignature,
    AiHighlightKind.watermark => currentL.aiDetectorHighlightClaudeWatermark,
  };

  /// 0 = mild stylistic tell, 1 = strong, 2 = conclusive.
  int get severity => switch (this) {
        AiHighlightKind.emDash ||
        AiHighlightKind.passive ||
        AiHighlightKind.opener =>
          0,
        AiHighlightKind.phrase || AiHighlightKind.assistant => 1,
        AiHighlightKind.claudeName || AiHighlightKind.watermark => 2,
      };
}

/// One stretch of the analysed text that a check flagged, so the report can
/// paint it in place instead of only describing it in a list.
class AiHighlight {
  const AiHighlight({
    required this.start,
    required this.end,
    required this.kind,
    required this.note,
  });

  /// UTF-16 offsets into the analysed text; [end] is exclusive.
  final int start;
  final int end;
  final AiHighlightKind kind;

  /// Why this stretch was flagged, shown in the legend and on hover.
  final String note;
}

/// Who the text is attributed to. Attribution only ever comes from a
/// self-reference the text carries itself. Hidden characters do not count:
/// Claude does not watermark its output that way, and plenty of other tools
/// leave the same characters behind. Style statistics alone can never name a model, so they
/// leave this at [AiAuthor.unknown].
enum AiAuthor { unknown, claude }

/// Everything the report page needs for one analysed text.
class AiDetectorReport {
  const AiDetectorReport({
    required this.score,
    required this.wordCount,
    required this.sentenceCount,
    required this.avgSentenceWords,
    required this.triggers,
    this.highlights = const [],
    this.author = AiAuthor.unknown,
    this.hiddenCharacters = false,
  });

  /// 0..100 — higher reads more machine-like.
  final double score;
  final int wordCount;
  final int sentenceCount;
  final double avgSentenceWords;
  final List<AiTrigger> triggers;

  /// Every flagged stretch of the original text, merged and sorted by
  /// position, ready to paint straight onto the source.
  final List<AiHighlight> highlights;

  /// Set when the text signs itself — see [claudeSigned].
  final AiAuthor author;

  /// True when the text carries a run of invisible characters. Worth a
  /// closer look, and it raises the score, but it names no author.
  final bool hiddenCharacters;

  /// Short texts make every statistic meaningless; the UI shows a caution
  /// banner when this is false.
  bool get reliable => wordCount >= 60 && sentenceCount >= 4;

  /// True when the text names Claude as its author. That
  /// turns the verdict from a hedged "AI-generated" into a named
  /// attribution, because a signature identifies its writer where style
  /// statistics only ever describe one.
  bool get claudeSigned => author == AiAuthor.claude;

  /// Flagged stretches grouped by kind, for the highlight legend.
  Map<AiHighlightKind, int> get highlightCounts {
    final counts = <AiHighlightKind, int>{};
    for (final h in highlights) {
      counts[h.kind] = (counts[h.kind] ?? 0) + 1;
    }
    return counts;
  }

  String get verdict {
    if (claudeSigned) return currentL.aiDetectorVerdictGeneratedClaude;
    if (hiddenCharacters) return currentL.aiDetectorVerdictHiddenCharacters;
    if (score < 18) return currentL.aiDetectorVerdictVeryLikelyHuman;
    if (score < 38) return currentL.aiDetectorVerdictLikelyHuman;
    if (score < 58) return currentL.aiDetectorVerdictMixed;
    if (score < 78) return currentL.aiDetectorVerdictLikelyAi;
    return currentL.aiDetectorVerdictVeryLikelyAi;
  }
}

class AiDetectorEngine {
  AiDetectorEngine._();

  /// The style model's coefficients, as (feature, mean, spread, weight).
  ///
  /// Fitted with logistic regression on the dev half of a labelled corpus of
  /// 5,181 texts — student essays, short stories, Reddit answers, WikiHow
  /// guides, Wikipedia intros and arXiv abstracts, written by people and by
  /// ChatGPT, GPT-3.5, Claude, Cohere, Davinci and Dolly (the Ghostbuster
  /// and M4 research datasets) — and scored on the other half, which it
  /// never saw. Each feature is standardised with its mean and spread
  /// before the weight applies, so the weights are directly comparable: a
  /// negative weight means more of it reads human.
  ///
  /// Text formatting was flattened before fitting, because the source
  /// corpora strip paragraph breaks from one class and not the other; a
  /// model fitted on that would learn the datasets, not the writers.
  static const _styleModel = <(String, double, double, double)>[
    ('paren', 1.0313, 1.1749, -0.8563),
    ('sentMean', 2.9728, 0.3280, -0.7329),
    ('phrases', 0.1489, 0.2756, 0.6879),
    ('semicolon', 0.2676, 0.6050, -0.6639),
    ('burstiness', 0.5398, 0.3808, 0.5733),
    ('mattr', 0.7880, 0.0530, -0.4848),
    ('ellipsis', 0.1318, 0.4653, -0.3176),
    ('digits', 1.7525, 1.5479, -0.2729),
    ('contractions', 1.7054, 1.2486, -0.2404),
    ('voice', 0.3460, 0.4336, 0.2194),
    ('repeated-openers', 0.0219, 0.1003, 0.1918),
    ('wordLen', 4.8776, 0.5523, 0.1364),
    ('wordLenCv', 0.5393, 0.0459, 0.1356),
    ('lowerI', 0.0060, 0.1306, -0.1345),
    ('extremes', 0.1136, 0.2628, 0.1034),
    ('lowerStart', 0.0094, 0.0418, -0.0729),
    ('sentCv', 0.4497, 0.2074, -0.0640),
  ];

  static const _styleIntercept = 0.1081;

  /// Moves the style model's 50/50 point so that "Likely AI" (58) is only
  /// reached by about one human text in twelve on the held-out set. A false
  /// accusation costs more than a miss, so the bar sits above even odds.
  static const _styleShift = 0.4698;

  /// Weighted one-way evidence needed to max the evidence layer. Set so
  /// that roughly two firing signals saturate it.
  static const _boostSaturation = 45.0;

  /// The raw measurements the style model reads. Exposed for the
  /// calibration tooling and tests; a null value means the text was too
  /// short to measure it, and the model treats that as average.
  static Map<String, double?> styleFeatures(
    String text, [
    List<AiTrigger>? triggers,
  ]) {
    final words = _wordRe.allMatches(text).map((m) => m.group(0)!).toList();
    final n = math.max(words.length, 1);
    final sentences = _splitSentences(text);
    final lengths = sentences.map(_countWords).where((c) => c > 0).toList();
    if (lengths.isEmpty) lengths.add(n);
    double perK(int c) => math.log(1 + c * 1000 / n);
    int count(Pattern p) => p.allMatches(text).length;

    // Moving-average type-token ratio: vocabulary variety measured over a
    // sliding 50-word window, so it does not fall just because a text is
    // long. Models recycle the same comfortable words; people range wider.
    const window = 50;
    final lower = [for (final w in words) w.toLowerCase()];
    double mattr;
    if (n > window) {
      var sum = 0.0;
      var k = 0;
      for (var i = 0; i + window <= n; i += 10) {
        sum += lower.sublist(i, i + window).toSet().length / window;
        k++;
      }
      mattr = sum / k;
    } else {
      mattr = lower.toSet().length / n;
    }

    final wordLengths = [for (final w in words) w.length];
    final lowerStarts = sentences.where((s) {
      final c = s.codeUnitAt(0);
      return c >= 0x61 && c <= 0x7A;
    }).length;

    double? strength(String id) {
      if (triggers == null) return null;
      for (final t in triggers) {
        if (t.id == id) return t.measured ? t.strength : null;
      }
      return null;
    }

    return {
      'sentCv': _coefficientOfVariation(lengths),
      'sentMean': math.log(lengths.fold<int>(0, (a, b) => a + b) / lengths.length),
      'mattr': mattr,
      'wordLen': wordLengths.isEmpty
          ? 0
          : wordLengths.fold<int>(0, (a, b) => a + b) / n,
      'wordLenCv': _coefficientOfVariation(wordLengths),
      'semicolon': perK(count(';')),
      'paren': perK(count('(')),
      'ellipsis': perK(count('...') + count('…')),
      'digits': perK(count(RegExp(r'\d+'))),
      'contractions': perK(count(_contractionRe)),
      'lowerI': perK(count(RegExp(r"(?:^|\s)i(?=\s|['’]|$)"))),
      'lowerStart': sentences.isEmpty ? 0 : lowerStarts / sentences.length,
      'phrases': strength('phrases'),
      'burstiness': strength('burstiness'),
      'voice': strength('voice'),
      'extremes': strength('extremes'),
      'repeated-openers': strength('repeated-openers'),
    };
  }

  /// 0..1 — the style model's probability that [text] was generated.
  static double _styleProbability(String text, List<AiTrigger> triggers) {
    final features = styleFeatures(text, triggers);
    var z = _styleIntercept;
    for (final (name, mean, spread, weight) in _styleModel) {
      final value = features[name];
      if (value == null) continue;
      z += weight * (value - mean) / spread;
    }
    // The model never saw a text under 80 words, and on a couple of
    // sentences its averages are mostly noise. Below that length its
    // opinion fades out towards "can't tell" instead of extrapolating.
    final words = _wordRe.allMatches(text).length;
    final confidence = ((words - 20) / 60).clamp(0.0, 1.0);
    return 1 / (1 + math.exp(-(confidence * z - _styleShift)));
  }

  /// Phrases near-exclusive to model prose. One of these in an ordinary
  /// paragraph already means something. Matched case-insensitively on word
  /// boundaries.
  static const _strongPhrases = [
    'delve into', 'delves into', 'delving into',
    'a testament to', 'stands as a testament', 'serves as a testament',
    'tapestry', 'rich tapestry',
    "in today's fast-paced world", "in today's digital age",
    'ever-evolving landscape', 'ever-evolving', 'ever-changing landscape',
    'in the realm of',
    "it's important to note", 'it is important to note',
    "it's worth noting", 'it is worth noting',
    'it is essential to', 'it is crucial to',
    'navigate the complexities', 'navigating the complexities',
    'plays a crucial role', 'play a crucial role',
    'plays a vital role', 'play a vital role',
    'plays a significant role', 'pivotal role',
    'myriad of', 'plethora of',
    'multifaceted',
    'holistic approach',
    'harness the power', 'harnessing the power',
    'unlock the potential', 'unlocking the potential',
    'game-changer', 'game changer',
    'paradigm shift',
    'beacon of',
    'sheds light on', 'shedding light on',
    'paves the way', 'paving the way',
    'intricacies',
    'interplay between',
    'double-edged sword',
    'cannot be overstated',
    'treasure trove',
    'embark on a journey',
    'underscores the importance', 'underscoring the importance',
    'in conclusion', 'in summary', 'to summarize', 'to summarise',
  ];

  /// Vocabulary models lean on heavily but that humans writing in a corporate
  /// or academic register use too. Counted at a discount, so a couple of them
  /// mean little while a dense cluster still registers.
  static const _softPhrases = [
    'seamless', 'seamlessly',
    'unleash', 'unleashing',
    'deep dive', 'dive into',
    'embark on',
    'underscores', 'underscoring',
    'meticulous', 'meticulously',
    'not only', 'but also',
    'leverage', 'leveraging',
    'streamline', 'streamlining',
    'foster', 'fostering',
    'robust',
    'utilize', 'utilizing',
    'facilitate', 'facilitating',
    'nuanced',
    'comprehensive',
    'the realm of', 'landscape of',
    'when it comes to',
    'the world of',
    'moving forward',
    'key takeaway', 'key takeaways',
    'at the end of the day',
  ];

  static final _phraseRes = <String, RegExp>{
    for (final p in [..._strongPhrases, ..._softPhrases])
      p: RegExp('\\b${RegExp.escape(p)}\\b', caseSensitive: false),
  };

  static final _strongPhraseSet = _strongPhrases.toSet();

  /// The rhetorical shapes current models reach for when they want to sound
  /// insightful: the corrective contrast, the staged reveal, the pivot to
  /// "what's really going on". Humans write these too, just nowhere near as
  /// reliably, so they are counted as one more incriminating signal rather
  /// than treated as proof.
  static final _contrastRes = <String, RegExp>{
    '"not just X, but Y"': RegExp(
      r"\bnot (?:just|only|merely|simply)\b[^.!?\n]{0,90}?"
      r"\b(?:but|it(?:'s|’s| is))\b",
      caseSensitive: false,
    ),
    '"it’s not X. It’s Y."': RegExp(
      r"\b(?:it|this|that)(?:'s|’s| is)\s+not\s+"
      r'(?:about|that|a|the)\b[^.!?\n]{0,70}[.!?]\s+'
      r"(?:it|this|that)(?:'s|’s| is)\b",
      caseSensitive: false,
    ),
    '"isn’t just" construction': RegExp(
      r"\b(?:isn|aren|wasn|weren|doesn|don)(?:'|’)t\s+"
      r'(?:just|only|merely|simply|about)\b',
      caseSensitive: false,
    ),
    'staged reveal': RegExp(
      r'\bthe (?:real|actual|hard|interesting|important|key) '
      r'(?:question|problem|answer|issue|part|insight|point|reason)\b',
      caseSensitive: false,
    ),
    '"that’s the point" close': RegExp(
      r"\bthat(?:'s|’s| is) (?:the|exactly the|precisely the) "
      r'(?:point|whole point|key|catch|trick|difference)\b',
      caseSensitive: false,
    ),
    '"here’s the thing" pivot': RegExp(
      r"\bhere(?:'s|’s| is) (?:the thing|the catch|where|why|what)\b",
      caseSensitive: false,
    ),
  };

  /// Scaffolding that survives a copy-paste out of a chat window: markdown
  /// headings, bullet runs, numbered steps, and the bolded "Label: text"
  /// list item that chat models format almost every answer with.
  static final _headingRe = RegExp(r'^\s{0,3}#{1,6}\s+\S', multiLine: true);
  static final _bulletRe =
      RegExp(r'^\s{0,6}(?:[-*•‣◦]|\d{1,2}[.)])\s+\S',
          multiLine: true);
  static final _boldLeadRe = RegExp(
    r'^\s{0,6}(?:[-*•]\s+)?\*\*[^*\n]{2,60}\*\*\s*[:—-]',
    multiLine: true,
  );
  static final _labelLeadRe = RegExp(
    r'^\s{0,6}(?:[-*•]\s+)?[A-Z][A-Za-z0-9 /&’\x27-]{2,40}:\s+\S',
    multiLine: true,
  );

  /// Pronouns that put a person on the page. Expository human writing uses
  /// fewer of them, which is why this check carries a modest weight.
  static const _personalPronouns = {
    'i', 'me', 'my', 'mine', 'myself',
    'we', 'us', 'our', 'ours',
    'you', 'your', 'yours',
  };

  /// Casual register markers. Models write these far more rarely than people
  /// do outside of a deliberately breezy prompt.
  static const _informalWords = {
    'honestly', 'anyway', 'anyhow', 'kinda', 'sorta', 'gonna', 'wanna',
    'stuff', 'thing', 'things', 'weird', 'okay', 'yeah', 'yep', 'nope',
    'huh', 'oops', 'messy', 'mess', 'guess', 'maybe', 'probably', 'dunno',
    'basically', 'actually', 'really', 'pretty', 'bit', 'lot', 'whatever',
    'anyways', 'ugh', 'wow', 'damn', 'sucks', 'stupid', 'silly', 'nice',
  };

  /// Sentence openers that suggest formulaic paragraph-by-paragraph flow.
  static const _connectives = [
    'however', 'moreover', 'furthermore', 'additionally', 'consequently',
    'nevertheless', 'ultimately', 'overall', 'indeed', 'thus', 'therefore',
    'hence', 'meanwhile', 'subsequently',
  ];

  /// First words too common to count as stylistic repetition when several
  /// sentences share them.
  static const _openerStopwords = {
    'the', 'a', 'an', 'i', 'it', 'this', 'that', 'these', 'those', 'there',
    'here', 'if', 'in', 'on', 'at', 'to', 'for', 'of', 'with', 'as', 'but',
    'and', 'or', 'so', 'he', 'she', 'we', 'they', 'you', 'my', 'his', 'her',
    'their', 'our', 'its', 'when', 'while', 'what', 'why', 'how', 'not',
  };

  /// Code points that occupy no visual space at all. Nothing a person types
  /// produces a run of these; they are the carrier any text watermark has to
  /// use, because the payload must survive copy-paste while staying invisible.
  static const _invisible = <int, String>{
    0x00AD: 'soft hyphen',
    0x034F: 'combining grapheme joiner',
    0x180E: 'Mongolian vowel separator',
    0x200B: 'zero-width space',
    0x200C: 'zero-width non-joiner',
    0x200D: 'zero-width joiner',
    0x2060: 'word joiner',
    0x2061: 'function application',
    0x2062: 'invisible times',
    0x2063: 'invisible separator',
    0x2064: 'invisible plus',
    0xFEFF: 'zero-width no-break space',
  };

  /// Signatures that name Claude outright. Deliberately narrow: a bare
  /// "Claude" is a person's name far more often than a model's, so every
  /// pattern needs the surrounding product context before it counts.
  /// A bare "Anthropic" does not count either: an essay about AI companies
  /// names it without having been written by Claude.
  static final _claudeRes = <String, RegExp>{
    'claude.ai referenced':
        RegExp(r'\bclaude\.ai\b', caseSensitive: false),
    'Claude model id': RegExp(
      r'\bclaude[-\s](?:instant|opus|sonnet|haiku|fable|'
      r'[1-9](?:\.[0-9])?)\b',
      caseSensitive: false,
    ),
    'Claude self-reference': RegExp(
      r"\b(?:i(?:'m|’m| am)|this is|you(?:'re|’re| are) "
      r'(?:talking to|chatting with|speaking with))\s+claude\b',
      caseSensitive: false,
    ),
  };

  /// Stock assistant phrasing. It proves the text came out of a chat model
  /// but not *which* one, so it raises the score without naming an author.
  static final _assistantRes = <String, RegExp>{
    '"As an AI" disclaimer': RegExp(
      r'\bas an ai(?:\s+(?:language\s+model|assistant|model))?\b|'
      r"\bi(?:'m|’m| am) an ai\b",
      caseSensitive: false,
    ),
    'capability disclaimer': RegExp(
      r'\bi (?:do not|don’t|don\x27t) have (?:personal|access to '
      r'real-time|the ability)\b|\bi cannot browse\b|'
      r'\bmy (?:knowledge|training) (?:cutoff|data)\b',
      caseSensitive: false,
    ),
    'chat sign-off': RegExp(
      r'\bi hope (?:this|that) helps\b|'
      r'\bis there anything else (?:i can help|you)\b|'
      r'\blet me know if you (?:have|need|’d|\x27d)\b',
      caseSensitive: false,
    ),
  };

  static final _wordRe =
      RegExp(r"[A-Za-z0-9\u00C0-\u024F]+(?:['\u2019][A-Za-z]+)?");
  static final _sentenceSplitRe = RegExp(r'[.!?\u2026]+(?:\s|$)');
  static final _contractionRe = RegExp(r"\w+'(?:[A-Za-z]+)|\w+\u2019[A-Za-z]+");
  static final _passiveRe = RegExp(
    r'\b(is|are|was|were|be|been|being)\s+(?:\w+ly\s+)?'
    r'(\w+ed|made|given|taken|done|seen|held|known|shown|found|built|written|'
    r'driven|kept|used|based|designed|intended|considered|associated|involved|'
    r'created|developed|provided|required|allowed|caused|limited|prepared|'
    r'published|recognised|recognized|described|defined|established|drawn|grown)\b',
    caseSensitive: false,
  );

  /// Analyses [text] and returns the full report. Never throws; empty input
  /// yields a zero-score report with no triggers.
  static AiDetectorReport analyze(String text) {
    final wordCount = _wordRe.allMatches(text).length;
    if (wordCount == 0) {
      return const AiDetectorReport(
        score: 0,
        wordCount: 0,
        sentenceCount: 0,
        avgSentenceWords: 0,
        triggers: [],
      );
    }

    final sentences = _splitSentences(text);
    final sentenceWords =
        sentences.map(_countWords).where((n) => n > 0).toList();
    final lower = text.toLowerCase();
    final per1k = 1000 / wordCount;

    final claude = _claudeCheck(text);
    final triggers = <AiTrigger>[
      claude.trigger,
      _burstiness(sentenceWords),
      _phraseCheck(lower, per1k),
      _sentenceExtremes(sentenceWords),
      _contractions(text, per1k),
      _personalVoice(text, wordCount, per1k),
      _paragraphUniformity(text),
      _chatFormatting(text),
      _contrastConstructions(text, per1k),
      _openers(sentences),
      _emDashes(text, wordCount),
      _passiveVoice(text, wordCount),
      _repeatedOpeners(sentences),
    ];

    // The score comes from two layers, combined the way independent
    // suspicions combine, so either can carry the verdict alone.
    //
    // 1. A style model: a logistic regression over rhythm and register
    //    measurements, fitted on ~2,600 labelled human and AI texts and
    //    checked on a held-out set of the same size (see [_styleModel]).
    //    Its weights are what the data said, not hand-picked: it learned,
    //    for instance, that parentheses, semicolons and a varied vocabulary
    //    are some of the clearest signs of a human hand.
    //
    // 2. Hard evidence: one-way checks for things only generated text
    //    tends to carry — a watermark, chat formatting, the corrective
    //    contrast, an em-dash storm. Finding none of them is not evidence of
    //    a human hand, so they never vote downwards; they only ever add.
    //    These stay hand-weighted on purpose: the labelled data predates
    //    the habits most of them catch, so fitting them to it would teach
    //    the model that they mean nothing.
    final style = _styleProbability(text, triggers);

    const oneWayWeights = <String, double>{
      'claude': 22,
      'formatting': 15,
      'contrast': 16,
      'paragraphs': 10,
      'openers': 6,
      'em-dash': 8,
      'passive': 6,
    };
    var boostSum = 0.0;
    for (final t in triggers) {
      final w = oneWayWeights[t.id];
      if (w != null && t.measured) boostSum += w * t.strength;
    }
    final evidence = (boostSum / _boostSaturation).clamp(0.0, 1.0);
    var score = 100 * (1 - (1 - style) * (1 - evidence));
    // A signature outranks every style statistic beneath it: no amount of
    // human-looking rhythm changes what the text says about itself.
    if (claude.signed) score = math.max(score, 90);

    return AiDetectorReport(
      score: score.clamp(0, 100),
      wordCount: wordCount,
      sentenceCount: sentenceWords.length,
      avgSentenceWords:
          sentenceWords.isEmpty ? 0 : wordCount / sentenceWords.length,
      triggers: triggers,
      highlights: _collectHighlights(text),
      author: claude.signed ? AiAuthor.claude : AiAuthor.unknown,
      hiddenCharacters: claude.hidden,
    );
  }

  // ---- individual checks ----------------------------------------------------

  /// The one check that can name a model instead of describing a style.
  ///
  /// Two kinds of evidence count, and both live in the text itself rather
  /// than in its statistics:
  ///
  /// * **Invisible characters.** Zero-width joiners, word joiners, soft
  ///   hyphens and Unicode tag characters render as nothing, survive copy and
  ///   paste. A keyboard does not emit them, so a run of them means the
  ///   text was pasted from somewhere, but AI tools, "humanizers", web pages
  ///   and word processors all leave them. They raise the score and are
  ///   reported as hidden characters; they never name an author.
  /// * **A self-reference.** The text names Claude in a product context
  ///   (claude.ai, a model id, "I'm Claude"), or carries a chat model's
  ///   giveaway boilerplate.
  ///
  /// Only a self-reference names an author. Their absence proves
  /// nothing - see the note in [analyze] on why a quiet scan does not vote
  /// the score down.
  static ({AiTrigger trigger, bool signed, bool hidden}) _claudeCheck(
    String text,
  ) {
    final hidden = <String, int>{};
    final it = text.runes.iterator;
    while (it.moveNext()) {
      final name = _invisibleName(it.current);
      if (name != null) hidden[name] = (hidden[name] ?? 0) + 1;
    }
    final hiddenTotal = hidden.values.fold(0, (a, b) => a + b);
    final tags = hidden['Unicode tag character'] ?? 0;

    // One tag character is conclusive on its own - that block exists for
    // nothing but hiding data. The ordinary zero-width marks do turn up as
    // stray artefacts in copied web text, so they need either a run of them
    // or two different kinds before they mean anything.
    final watermarked = tags > 0 || hiddenTotal >= 3 || hidden.length >= 2;

    final named = <String, int>{};
    _claudeRes.forEach((label, re) {
      final n = re.allMatches(text).length;
      if (n > 0) named[label] = n;
    });

    final boilerplate = <String, int>{};
    _assistantRes.forEach((label, re) {
      final n = re.allMatches(text).length;
      if (n > 0) boilerplate[label] = n;
    });

    final signed = named.isNotEmpty;
    // One stock disclaimer is suggestive; several distinct ones are what a
    // chat transcript looks like and little else does.
    final strength = signed || watermarked
        ? 1.0
        : switch (boilerplate.length) {
            0 => 0.0,
            1 => 0.5,
            2 => 0.75,
            _ => 1.0,
          };

    final String title;
    final String detail;
    if (named.isNotEmpty) {
      title = currentL.aiDetectorTriggerClaudeSignature;
      detail = currentL.aiDetectorSignatureExplanation;
    } else if (watermarked) {
      title = currentL.aiDetectorTriggerWatermarkFound;
      detail = currentL.aiDetectorWatermarkExplanation(hiddenTotal);
    } else if (boilerplate.isNotEmpty) {
      title = currentL.aiDetectorTriggerAssistantBoilerplate;
      detail = currentL.aiDetectorAssistantExplanation;
    } else {
      title = currentL.aiDetectorTriggerNoWatermark;
      detail = currentL.aiDetectorNoWatermarkExplanation;
    }

    return (
      trigger: AiTrigger(
        id: 'claude',
        title: title,
        detail: detail,
        strength: strength,
        oneWay: true,
        evidence: [
          for (final e in hidden.entries)
            currentL.aiDetectorHiddenCharacterEvidence(
              _invisibleLabel(e.key),
              e.value,
            ),
          for (final e in named.entries)
            currentL.aiDetectorSignatureEvidence(
              _signatureLabel(e.key),
              e.value,
            ),
          for (final e in boilerplate.entries)
            currentL.aiDetectorAssistantEvidence(
              _assistantLabel(e.key),
              e.value,
            ),
          if (hidden.isEmpty && named.isEmpty && boilerplate.isEmpty)
            currentL.aiDetectorEvidenceNoHiddenSignature,
        ],
      ),
      signed: signed,
      hidden: watermarked,
    );
  }

  /// Names the invisible code point at [cp], or null if it renders normally.
  static String? _invisibleName(int cp) {
    final named = _invisible[cp];
    if (named != null) return named;
    if (cp >= 0xE0000 && cp <= 0xE007F) return 'Unicode tag character';
    if ((cp >= 0xFE00 && cp <= 0xFE0F) || (cp >= 0xE0100 && cp <= 0xE01EF)) {
      return 'variation selector';
    }
    return null;
  }

  static String _invisibleLabel(String value) => switch (value) {
    'soft hyphen' => currentL.aiDetectorInvisibleSoftHyphen,
    'combining grapheme joiner' => currentL.aiDetectorInvisibleGraphemeJoiner,
    'Mongolian vowel separator' => currentL.aiDetectorInvisibleMongolianSeparator,
    'zero-width space' => currentL.aiDetectorInvisibleZeroWidthSpace,
    'zero-width non-joiner' => currentL.aiDetectorInvisibleZeroWidthNonJoiner,
    'zero-width joiner' => currentL.aiDetectorInvisibleZeroWidthJoiner,
    'word joiner' => currentL.aiDetectorInvisibleWordJoiner,
    'function application' => currentL.aiDetectorInvisibleFunctionApplication,
    'invisible times' => currentL.aiDetectorInvisibleTimes,
    'invisible separator' => currentL.aiDetectorInvisibleSeparator,
    'invisible plus' => currentL.aiDetectorInvisiblePlus,
    'zero-width no-break space' => currentL.aiDetectorInvisibleNoBreakSpace,
    'Unicode tag character' => currentL.aiDetectorInvisibleUnicodeTag,
    'variation selector' => currentL.aiDetectorInvisibleVariationSelector,
    _ => value,
  };

  static String _signatureLabel(String value) => switch (value) {
    'claude.ai referenced' => currentL.aiDetectorEvidenceClaudeAi,
    'Anthropic named' => currentL.aiDetectorEvidenceAnthropic,
    'Claude model id' => currentL.aiDetectorEvidenceClaudeModel,
    'Claude self-reference' => currentL.aiDetectorEvidenceClaudeSelfReference,
    _ => value,
  };

  static String _assistantLabel(String value) => switch (value) {
    '"As an AI" disclaimer' => currentL.aiDetectorEvidenceAsAnAi,
    'capability disclaimer' => currentL.aiDetectorEvidenceCapabilityDisclaimer,
    'chat sign-off' => currentL.aiDetectorEvidenceChatSignOff,
    _ => value,
  };

  static String _contrastLabel(String value) => switch (value) {
    '"not just X, but Y"' => currentL.aiDetectorEvidenceContrastNotJust,
    '"it’s not X. It’s Y."' => currentL.aiDetectorEvidenceContrastNotAbout,
    '"isn’t just" construction' => currentL.aiDetectorEvidenceContrastIsntJust,
    'staged reveal' => currentL.aiDetectorEvidenceContrastStagedReveal,
    '"that’s the point" close' => currentL.aiDetectorEvidenceContrastThatsPoint,
    '"here’s the thing" pivot' => currentL.aiDetectorEvidenceContrastHeresThing,
    _ => value,
  };


  /// Humans write in bursts — a five-word jab after a forty-word ramble.
  /// Models settle into a comfortable middle and stay there, so a low
  /// coefficient of variation in sentence length is the strongest style tell.
  static AiTrigger _burstiness(List<int> sentenceWords) {
    if (sentenceWords.length < 6) {
      return AiTrigger(
        id: 'burstiness',
        title: currentL.aiDetectorTriggerBurstiness,
        detail: currentL.aiDetectorNeedsSentences(6),
        measured: false,
        strength: 0,
      );
    }
    // Measured on real samples: generated prose clusters around 0.25-0.35,
    // human prose around 0.45-0.75. The old 0.55/0.40 window put a textbook
    // machine-uniform 0.29 at two thirds strength instead of the top.
    final cv = _coefficientOfVariation(sentenceWords);
    final strength = ((0.60 - cv) / 0.32).clamp(0.0, 1.0);
    final min = sentenceWords.reduce((a, b) => a < b ? a : b);
    final max = sentenceWords.reduce((a, b) => a > b ? a : b);
    return AiTrigger(
      id: 'burstiness',
      title: strength >= 0.5
          ? currentL.aiDetectorTriggerBurstinessStrong
          : currentL.aiDetectorTriggerBurstiness,
      detail: strength >= 0.15
          ? currentL.aiDetectorBurstinessExplanationHigh
          : currentL.aiDetectorBurstinessExplanationLow,
      strength: strength,
      evidence: [
        currentL.aiDetectorEvidenceSentenceRange(min, max),
        currentL.aiDetectorEvidenceVariationIndex(cv.toStringAsFixed(2)),
      ],
    );
  }

  /// Raw buzzword counting. One hit proves nothing — "not only" is perfectly
  /// human — but dense clusters of these are where generated text gives
  /// itself away most visibly.
  /// Weighted by how exclusive each phrase is: a "delve into" counts as a
  /// whole hit, a "comprehensive" as a fraction, because people write that
  /// too. Requiring ten hits per thousand words to max out \u2014 the old rate \u2014
  /// meant a real essay carrying one "in conclusion" registered almost
  /// nothing, so the bar is now six weighted hits.
  static AiTrigger _phraseCheck(String lower, double per1k) {
    final found = <String, int>{};
    var weighted = 0.0;
    _phraseRes.forEach((phrase, re) {
      final count = re.allMatches(lower).length;
      if (count == 0) return;
      found[phrase] = count;
      weighted += count * (_strongPhraseSet.contains(phrase) ? 1.0 : 0.4);
    });
    final hits = found.values.fold(0, (a, b) => a + b);
    final rate = weighted * per1k;
    final strength = (rate / 6).clamp(0.0, 1.0);
    final ranked = found.keys.toList()
      ..sort((a, b) {
        final strong = (_strongPhraseSet.contains(b) ? 1 : 0)
            .compareTo(_strongPhraseSet.contains(a) ? 1 : 0);
        return strong != 0 ? strong : found[b]!.compareTo(found[a]!);
      });
    return AiTrigger(
      id: 'phrases',
      title: strength >= 0.15
          ? currentL.aiDetectorTriggerPhraseFound
          : currentL.aiDetectorTriggerPhraseNone,
      detail: strength >= 0.15
          ? currentL.aiDetectorPhraseExplanationHigh
          : currentL.aiDetectorPhraseExplanationLow,
      strength: strength,
      oneWay: true,
      evidence: [
        for (final p in ranked.take(8))
          currentL.aiDetectorPhraseEvidence(p, found[p]!,
              (!_strongPhraseSet.contains(p)).toString()),
        if (found.isEmpty) currentL.aiDetectorPhraseNoMatches,
        if (found.isNotEmpty)
          '${currentL.aiDetectorPhraseMatchCount(hits)}, '
              '${currentL.aiDetectorPhraseWeightedRate(rate.toStringAsFixed(1))}',
      ],
    );
  }

  /// Human sentence length has outliers at both ends: the four-word aside,
  /// the thirty-five-word run-on. Generated prose lives in the comfortable
  /// middle and produces neither. This catches what [_burstiness] misses \u2014
  /// a text can show a respectable spread and still contain no genuinely
  /// short or long sentence anywhere in it.
  static AiTrigger _sentenceExtremes(List<int> sentenceWords) {
    if (sentenceWords.length < 8) {
      return AiTrigger(
        id: 'extremes',
        title: currentL.aiDetectorTriggerExtremesNone,
        detail: currentL.aiDetectorNeedsSentences(8),
        measured: false,
        strength: 0,
      );
    }
    final short = sentenceWords.where((n) => n <= 5).length;
    final long = sentenceWords.where((n) => n >= 28).length;
    final n = sentenceWords.length;
    // Either extreme on its own clears the check: a clipped, chatty voice
    // with no long sentences is every bit as human as a rambling one with
    // no short ones. Only a text with neither is suspicious.
    final variety = math.min(1.0, (short / n) / 0.12 + (long / n) / 0.10);
    final strength = (1 - variety).clamp(0.0, 1.0);
    return AiTrigger(
      id: 'extremes',
      title: strength >= 0.15
          ? currentL.aiDetectorTriggerExtremesFound
          : currentL.aiDetectorTriggerExtremesNone,
      detail: strength >= 0.15
          ? currentL.aiDetectorExtremesExplanationHigh
          : currentL.aiDetectorExtremesExplanationLow,
      strength: strength,
      evidence: [
        currentL.aiDetectorEvidenceShortSentences(short, n),
        currentL.aiDetectorEvidenceLongSentences(long, n),
      ],
    );
  }

  /// Whether a person is visibly on the page: first- and second-person
  /// pronouns, casual register, direct questions. Their absence is real
  /// evidence but noisy \u2014 encyclopaedic and academic humans write
  /// impersonally too \u2014 hence the modest weight.
  static AiTrigger _personalVoice(String text, int wordCount, double per1k) {
    if (wordCount < 120) {
      return AiTrigger(
        id: 'voice',
        title: currentL.aiDetectorTriggerImpersonal,
        detail: currentL.aiDetectorNeedsWords(120),
        measured: false,
        strength: 0,
      );
    }
    var pronouns = 0;
    var informal = 0;
    for (final m in _wordRe.allMatches(text)) {
      final w = m.group(0)!.toLowerCase();
      if (_personalPronouns.contains(w)) pronouns++;
      if (_informalWords.contains(w)) informal++;
    }
    final questions = '?'.allMatches(text).length;
    final rate = (pronouns + 1.5 * informal + 2.0 * questions) * per1k;
    final strength = ((14 - rate) / 14).clamp(0.0, 1.0);
    return AiTrigger(
      id: 'voice',
      title: strength >= 0.15
          ? currentL.aiDetectorTriggerImpersonal
          : currentL.aiDetectorTriggerPersonal,
      detail: strength >= 0.15
          ? currentL.aiDetectorVoiceExplanationHigh
          : currentL.aiDetectorVoiceExplanationLow,
      strength: strength,
      evidence: [
        currentL.aiDetectorEvidenceVoiceCounts(pronouns, informal, questions),
        currentL.aiDetectorEvidenceVoiceRate(rate.toStringAsFixed(1)),
      ],
    );
  }

  /// Chat models format almost every answer the same way: a heading, a run
  /// of bullets, bolded labels followed by a colon. Pasted into a document
  /// that scaffolding travels with the text, and it is very hard to produce
  /// by accident.
  static AiTrigger _chatFormatting(String text) {
    final lines = text.split('\n').where((l) => l.trim().isNotEmpty).toList();
    if (lines.length < 6) {
      return AiTrigger(
        id: 'formatting',
        title: currentL.aiDetectorTriggerChatFound,
        detail: currentL.aiDetectorNeedsLines(6),
        measured: false,
        strength: 0,
        oneWay: true,
      );
    }
    final headings = _headingRe.allMatches(text).length;
    final bullets = _bulletRe.allMatches(text).length;
    final boldLeads = _boldLeadRe.allMatches(text).length;
    final labelLeads = _labelLeadRe.allMatches(text).length;
    final scaffold = math.min(
      lines.length,
      headings + bullets + boldLeads + labelLeads,
    );
    var strength = 0.0;
    if (scaffold >= 3) {
      strength = (scaffold / lines.length / 0.45).clamp(0.0, 1.0);
    }
    // Bolded labels and markdown headings are the chat-window tell in
    // particular, so a couple of them carry weight on their own.
    if (boldLeads >= 2 || headings >= 2) {
      strength = math.max(strength, 0.65);
    }
    return AiTrigger(
      id: 'formatting',
      title: strength >= 0.15
          ? currentL.aiDetectorTriggerChatFound
          : currentL.aiDetectorTriggerChatNone,
      detail: strength >= 0.15
          ? currentL.aiDetectorFormattingExplanationHigh
          : currentL.aiDetectorFormattingExplanationLow,
      strength: strength,
      oneWay: true,
      evidence: [
        if (headings > 0)
          currentL.aiDetectorEvidenceMarkdownHeadings(headings),
        if (bullets > 0)
          currentL.aiDetectorEvidenceBulletLines(bullets),
        if (boldLeads > 0)
          currentL.aiDetectorEvidenceBoldLeads(boldLeads),
        if (labelLeads > 0)
          currentL.aiDetectorEvidenceLabelLines(labelLeads),
        if (scaffold == 0) currentL.aiDetectorEvidencePlainProse,
        if (scaffold > 0) currentL.aiDetectorEvidenceScaffoldLines(scaffold, lines.length),
      ],
    );
  }

  /// The corrective-contrast habit: "not just X, but Y", "it's not about
  /// this. It's about that", the staged reveal of the "real" question.
  /// Current models reach for these constantly when asked to sound
  /// insightful, and they survive the paraphrasing that defeats the
  /// vocabulary checks.
  static AiTrigger _contrastConstructions(String text, double per1k) {
    final found = <String, int>{};
    _contrastRes.forEach((label, re) {
      final n = re.allMatches(text).length;
      if (n > 0) found[label] = n;
    });
    final hits = found.values.fold(0, (a, b) => a + b);
    final rate = hits * per1k;
    final strength = (rate / 4).clamp(0.0, 1.0);
    return AiTrigger(
      id: 'contrast',
      title: strength >= 0.15
          ? currentL.aiDetectorTriggerContrastFound
          : currentL.aiDetectorTriggerContrastNone,
      detail: strength >= 0.15
          ? currentL.aiDetectorContrastExplanationHigh
          : currentL.aiDetectorContrastExplanationLow,
      strength: strength,
      oneWay: true,
      evidence: [
        for (final e in found.entries)
          currentL.aiDetectorEvidenceContrast(_contrastLabel(e.key), e.value),
        if (found.isEmpty) currentL.aiDetectorEvidenceNoneFound,
        if (found.isNotEmpty)
          currentL.aiDetectorEvidencePerThousand(rate.toStringAsFixed(1)),
      ],
    );
  }

  /// Models open paragraph after paragraph with a tidy connective. Humans do
  /// it too, just nowhere near as consistently.
  static AiTrigger _openers(List<String> sentences) {
    if (sentences.length < 6) {
      return AiTrigger(
        id: 'openers',
        title: currentL.aiDetectorTriggerOpeners,
        detail: currentL.aiDetectorNeedsSentences(6),
        measured: false,
        strength: 0,
        oneWay: true,
      );
    }
    final counts = <String, int>{};
    var used = 0;
    for (final s in sentences) {
      final firstWord = _wordRe.firstMatch(s.toLowerCase())?.group(0);
      if (firstWord != null && _connectives.contains(firstWord)) {
        used++;
        counts[firstWord] = (counts[firstWord] ?? 0) + 1;
      }
    }
    final ratio = used / sentences.length;
    final strength = ((ratio - 0.05) / 0.18).clamp(0.0, 1.0);
    final ranked = counts.keys.toList()
      ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
    return AiTrigger(
      id: 'openers',
      title: currentL.aiDetectorTriggerOpeners,
      detail: strength >= 0.15
          ? currentL.aiDetectorOpenersExplanationHigh(used, sentences.length)
          : currentL.aiDetectorOpenersExplanationLow,
      strength: strength,
      oneWay: true,
      evidence: [
        for (final w in ranked.take(6))
          currentL.aiDetectorEvidenceOpener(w, counts[w]!),
        if (ranked.isEmpty) currentL.aiDetectorEvidenceNoneUsed,
      ],
    );
  }

  /// People contract. Models mostly don't — training rewards the spelled-out
  /// formal form. A long text without a single "don't" or "it's" is quietly
  /// suspicious (though formal human writing looks the same, hence the low
  /// weight).
  static AiTrigger _contractions(String text, double per1k) {
    final wordCount = _wordRe.allMatches(text).length;
    if (wordCount < 120) {
      return AiTrigger(
        id: 'contractions',
        title: currentL.aiDetectorTriggerContractionsMissing,
        detail: currentL.aiDetectorNeedsWords(120),
        measured: false,
        strength: 0,
      );
    }
    final contractions = _contractionRe.allMatches(text).length;
    final rate = contractions * per1k;
    final strength = ((1.5 - rate) / 1.5).clamp(0.0, 1.0);
    return AiTrigger(
      id: 'contractions',
      title: rate < 1.5
          ? currentL.aiDetectorTriggerContractionsMissing
          : currentL.aiDetectorTriggerContractionsNatural,
      detail: rate < 1.5
          ? currentL.aiDetectorContractionsExplanationHigh
          : currentL.aiDetectorContractionsExplanationLow,
      strength: strength,
      evidence: [
        currentL.aiDetectorEvidenceContractions(contractions, wordCount),
      ],
    );
  }

  /// The em dash is the punctuation mark models reached for so often it
  /// became a meme. Rate matters more than presence, and the text has to be
  /// long enough that one dash doesn't inflate into a "rate".
  static AiTrigger _emDashes(String text, int wordCount) {
    final dashes = '\u2014'.allMatches(text).length + '--'.allMatches(text).length;
    if (wordCount < 150) {
      return AiTrigger(
        id: 'em-dash',
        title: currentL.aiDetectorTriggerEmDash,
        detail: currentL.aiDetectorNeedsWords(150),
        measured: false,
        strength: 0,
        oneWay: true,
      );
    }
    if (dashes == 0) {
      return AiTrigger(
        id: 'em-dash',
        title: currentL.aiDetectorTriggerEmDash,
        detail: currentL.aiDetectorDashExplanationNone,
        strength: 0,
        oneWay: true,
      );
    }
    final rate = dashes * (1000 / wordCount);
    final strength = ((rate - 2.0) / 6.0).clamp(0.0, 1.0);
    return AiTrigger(
      id: 'em-dash',
      title: currentL.aiDetectorTriggerEmDash,
      detail: strength >= 0.15
          ? currentL.aiDetectorDashExplanationHigh
          : currentL.aiDetectorDashExplanationLow,
      strength: strength,
      oneWay: true,
      evidence: [
        currentL.aiDetectorEvidenceEmDashes(dashes, rate.toStringAsFixed(1)),
      ],
    );
  }

  /// Formal, passive-heavy register is another trained-in habit. Weak signal
  /// on its own \u2014 legal and academic humans write this way too \u2014 but it
  /// corroborates the other checks.
  static AiTrigger _passiveVoice(String text, int wordCount) {
    if (wordCount < 100) {
      return AiTrigger(
        id: 'passive',
        title: currentL.aiDetectorTriggerPassive,
        detail: currentL.aiDetectorNeedsWords(100),
        measured: false,
        strength: 0,
        oneWay: true,
      );
    }
    final matches = _passiveRe.allMatches(text).length;
    final rate = 100 * matches / wordCount;
    final strength = ((rate - 6) / 14).clamp(0.0, 1.0);
    return AiTrigger(
      id: 'passive',
      title: currentL.aiDetectorTriggerPassive,
      detail: strength >= 0.15
          ? currentL.aiDetectorPassiveExplanationHigh
          : currentL.aiDetectorPassiveExplanationLow,
      strength: strength,
      oneWay: true,
      evidence: [
        currentL.aiDetectorEvidencePassive(matches, rate.toStringAsFixed(1)),
      ],
    );
  }

  /// Generated essays come in near-equal blocks. Humans produce a two-line
  /// paragraph followed by a ten-line monster.
  static AiTrigger _paragraphUniformity(String text) {
    final paragraphs = text
        .split(RegExp(r'\r?\n\s*\r?\n'))
        .map(_countWords)
        .where((n) => n > 0)
        .toList();
    if (paragraphs.length < 3) {
      return AiTrigger(
        id: 'paragraphs',
        title: currentL.aiDetectorTriggerParagraphsUniform,
        detail: currentL.aiDetectorNeedsParagraphs(3),
        measured: false,
        strength: 0,
        oneWay: true,
      );
    }
    final cv = _coefficientOfVariation(paragraphs);
    final strength = ((0.50 - cv) / 0.35).clamp(0.0, 1.0);
    return AiTrigger(
      id: 'paragraphs',
      title: strength >= 0.15
          ? currentL.aiDetectorTriggerParagraphsUniform
          : currentL.aiDetectorTriggerParagraphsVaried,
      detail: strength >= 0.15
          ? currentL.aiDetectorParagraphExplanationHigh
          : currentL.aiDetectorParagraphExplanationLow,
      strength: strength,
      oneWay: true,
      evidence: [
        currentL.aiDetectorEvidenceParagraphSizes(
          paragraphs.length,
          paragraphs.map((p) => '${p}w').join(', '),
        ),
      ],
    );
  }

  /// Same opening word again and again (beyond ordinary stopwords) points at
  /// templated generation rather than a person reaching for variety.
  static AiTrigger _repeatedOpeners(List<String> sentences) {
    if (sentences.length < 8) {
      return AiTrigger(
        id: 'repeated-openers',
        title: currentL.aiDetectorTriggerRepeatedOpeners,
        detail: currentL.aiDetectorNeedsSentences(8),
        measured: false,
        strength: 0,
        oneWay: true,
      );
    }
    final counts = <String, int>{};
    for (final s in sentences) {
      final first = _wordRe.firstMatch(s.toLowerCase())?.group(0);
      if (first == null || _openerStopwords.contains(first)) continue;
      counts[first] = (counts[first] ?? 0) + 1;
    }
    String best = '';
    var bestCount = 0;
    for (final entry in counts.entries) {
      if (entry.value > bestCount) {
        best = entry.key;
        bestCount = entry.value;
      }
    }
    if (best.isEmpty) {
      return AiTrigger(
        id: 'repeated-openers',
        title: currentL.aiDetectorTriggerRepeatedOpeners,
        detail: currentL.aiDetectorRepeatedOpenersNotEnough,
        strength: 0,
        oneWay: true,
      );
    }
    final share = bestCount / sentences.length;
    final strength = ((share - 0.18) / 0.27).clamp(0.0, 1.0);
    return AiTrigger(
      id: 'repeated-openers',
      title: currentL.aiDetectorTriggerRepeatedOpeners,
      detail: strength >= 0.15
          ? currentL.aiDetectorRepeatedOpenersExplanationHigh(best, bestCount)
          : currentL.aiDetectorRepeatedOpenersExplanationLow,
      strength: strength,
      oneWay: true,
      evidence: [currentL.aiDetectorEvidenceRepeatedOpener(best, bestCount, sentences.length)],
    );
  }

  // ---- highlighting ---------------------------------------------------------

  /// Walks the text once per signal and records the exact stretch each one
  /// matched, so the report can paint the evidence in place instead of only
  /// describing it. Overlapping flags merge, with the more conclusive kind
  /// winning the merged span.
  static List<AiHighlight> _collectHighlights(String text) {
    final raw = <AiHighlight>[];

    _phraseRes.forEach((phrase, re) {
      for (final m in re.allMatches(text)) {
        raw.add(AiHighlight(
          start: m.start,
          end: m.end,
          kind: AiHighlightKind.phrase,
          note: currentL.aiDetectorHighlightPhraseNote(phrase),
        ));
      }
    });

    _contrastRes.forEach((label, re) {
      for (final m in re.allMatches(text)) {
        raw.add(AiHighlight(
          start: m.start,
          end: m.end,
          kind: AiHighlightKind.phrase,
          note: currentL.aiDetectorHighlightContrastNote(_contrastLabel(label)),
        ));
      }
    });

    _claudeRes.forEach((label, re) {
      for (final m in re.allMatches(text)) {
        raw.add(AiHighlight(
          start: m.start,
          end: m.end,
          kind: AiHighlightKind.claudeName,
          note: currentL.aiDetectorHighlightSignatureNote(_signatureLabel(label)),
        ));
      }
    });

    _assistantRes.forEach((label, re) {
      for (final m in re.allMatches(text)) {
        raw.add(AiHighlight(
          start: m.start,
          end: m.end,
          kind: AiHighlightKind.assistant,
          note: currentL.aiDetectorHighlightAssistantNote(_assistantLabel(label)),
        ));
      }
    });

    for (final m in _passiveRe.allMatches(text)) {
      raw.add(AiHighlight(
        start: m.start,
        end: m.end,
        kind: AiHighlightKind.passive,
        note: currentL.aiDetectorHighlightPassiveNote,
      ));
    }

    for (final sentence in _sentenceSpans(text)) {
      final m = _wordRe.firstMatch(sentence.text);
      if (m == null) continue;
      final word = m.group(0)!.toLowerCase();
      if (!_connectives.contains(word)) continue;
      raw.add(AiHighlight(
        start: sentence.start + m.start,
        end: sentence.start + m.end,
        kind: AiHighlightKind.opener,
        note: currentL.aiDetectorHighlightOpenerNote(word),
      ));
    }

    for (var i = 0; i < text.length; i++) {
      if (text.codeUnitAt(i) == 0x2014) {
        raw.add(AiHighlight(
          start: i,
          end: i + 1,
          kind: AiHighlightKind.emDash,
          note: currentL.aiDetectorHighlightEmDashNote,
        ));
      }
    }

    final runes = text.runes.iterator;
    while (runes.moveNext()) {
      final name = _invisibleName(runes.current);
      if (name == null) continue;
      final start = runes.rawIndex;
      final span = _paintable(text, start, start + runes.currentSize);
      raw.add(AiHighlight(
        start: span.$1,
        end: span.$2,
        kind: AiHighlightKind.watermark,
        note: currentL.aiDetectorHighlightHiddenNote(_invisibleLabel(name)),
      ));
    }

    return _mergeHighlights(raw);
  }

  /// An invisible character has no width of its own, so its highlight is
  /// stretched over the word it hides inside. When it sits alone between
  /// spaces one neighbouring character is borrowed instead, so the reader
  /// still gets a mark to look at.
  static (int, int) _paintable(String text, int start, int end) {
    var s = start;
    var e = end;
    while (s > 0 && !_isSpace(text.codeUnitAt(s - 1)) && start - s < 24) {
      s--;
    }
    while (e < text.length && !_isSpace(text.codeUnitAt(e)) && e - end < 24) {
      e++;
    }
    if (s == start && e == end) {
      s = math.max(0, s - 1);
      e = math.min(text.length, e + 1);
    }
    return (s, e);
  }

  static bool _isSpace(int unit) =>
      unit == 0x20 || unit == 0x0A || unit == 0x0D || unit == 0x09;

  /// Sorts, merges and caps the raw flags, so the reader never sees one
  /// highlight split mid-word by a weaker signal sitting underneath it.
  static List<AiHighlight> _mergeHighlights(List<AiHighlight> raw) {
    if (raw.isEmpty) return const [];
    raw.sort((a, b) => a.start != b.start
        ? a.start.compareTo(b.start)
        : b.end.compareTo(a.end));
    final out = <AiHighlight>[];
    for (final h in raw) {
      if (out.isEmpty || h.start >= out.last.end) {
        out.add(h);
        continue;
      }
      final last = out.last;
      final stronger = h.kind.severity > last.kind.severity ? h : last;
      out[out.length - 1] = AiHighlight(
        start: last.start,
        end: math.max(last.end, h.end),
        kind: stronger.kind,
        note: stronger.note,
      );
    }
    // A pathological paste should not become tens of thousands of spans.
    return out.length > _maxHighlights ? out.sublist(0, _maxHighlights) : out;
  }

  static const _maxHighlights = 400;

  // ---- helpers --------------------------------------------------------------

  static List<String> _splitSentences(String text) => text
      .split(_sentenceSplitRe)
      .map((s) => s.trim())
      .where((s) => _countWords(s) > 0)
      .toList();

  /// The same split as [_splitSentences], but keeping each sentence's offset
  /// in the original text so a highlight can point back at it.
  static List<({int start, String text})> _sentenceSpans(String text) {
    final out = <({int start, String text})>[];
    var cursor = 0;
    void add(int start, String chunk) {
      if (_countWords(chunk) > 0) out.add((start: start, text: chunk));
    }

    for (final m in _sentenceSplitRe.allMatches(text)) {
      add(cursor, text.substring(cursor, m.end));
      cursor = m.end;
    }
    if (cursor < text.length) add(cursor, text.substring(cursor));
    return out;
  }

  static int _countWords(String text) => _wordRe.allMatches(text).length;

  static double _coefficientOfVariation(List<int> values) {
    final n = values.length;
    final mean = values.fold<int>(0, (a, b) => a + b) / n;
    if (mean == 0) return 0;
    final variance =
        values.fold<double>(0, (a, b) => a + (b - mean) * (b - mean)) / n;
    return variance <= 0 ? 0 : math.sqrt(variance) / mean;
  }
}
