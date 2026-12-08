import 'note_grammar.dart';
import 'note_proofing.dart';
import 'spell_backend_stub.dart'
    if (dart.library.io) 'spell_backend_io.dart'
    as platform;

/// A misspelling an operating system's spell checker found: where it is in
/// the text it was given and what it proposes. [repeated] marks a doubled
/// word the checker wants deleted. [suggestions] is null when the checker
/// has replacements but they were not looked up yet: asking for them costs
/// far more than the check itself, so [SpellBackend.suggest] fetches them
/// for the one word someone is looking at.
typedef SpellHit = ({
  int start,
  int length,
  List<String>? suggestions,
  bool repeated,
});

/// The device's own spell checker. Text never leaves the device: Windows
/// checks through its built-in spelling API, Android and iOS through the
/// system spell-check service.
abstract class SpellBackend {
  /// The checker for this platform, or one that finds nothing where there
  /// is none (Linux, macOS, web, and under `flutter test`).
  factory SpellBackend.platform() => platform.createPlatformSpellBackend();

  /// Whether a dictionary for [language] (`en`, `nl`, …) is installed.
  Future<bool> supports(String language);

  /// The misspellings in [text], or null when [language] can't be checked.
  Future<List<SpellHit>?> check(String text, String language);

  /// Replacements for one misspelled [word], best first.
  Future<List<String>> suggest(String word, String language);

  void dispose();
}

/// Finds nothing: the platform has no spell checker luma can use.
class NoSpellBackend implements SpellBackend {
  const NoSpellBackend();

  @override
  Future<bool> supports(String language) async => false;

  @override
  Future<List<SpellHit>?> check(String text, String language) async => null;

  @override
  Future<List<String>> suggest(String word, String language) async => const [];

  @override
  void dispose() {}
}

/// Spelling for one paragraph: the platform checker's findings plus a short
/// built-in list of common misspellings, which also covers platforms that
/// have no checker at all.
abstract final class NoteSpelling {
  static final _word = RegExp(r"[\p{L}\p{M}][\p{L}\p{M}'’]*", unicode: true);
  static final _token = RegExp(r'\S+');
  static final _digit = RegExp(r'\d');
  static final _innerCapital = RegExp(r'\p{Ll}\p{Lu}', unicode: true);
  static final _dotted = RegExp(r'\p{L}\.\p{L}', unicode: true);

  /// The most text handed to the platform checker at once. Its call blocks
  /// the UI thread, so a long pasted paragraph goes in pieces with a frame
  /// in between.
  static const chunkLength = 400;

  static Future<List<ProofIssue>> check(
    String line,
    String language,
    SpellBackend backend,
  ) async {
    final lang = NoteGrammar.baseLanguage(language);
    final prose = maskNonWords(line);
    final issues = <ProofIssue>[];
    final common = commonMisspellings[lang] ?? const <String, String>{};
    for (final m in _word.allMatches(prose)) {
      final word = m.group(0)!;
      final fix = common[word.toLowerCase()];
      if (fix == null) continue;
      issues.add(
        ProofIssue(
          start: m.start,
          text: word,
          rule: ProofRule.spelling,
          suggestions: [matchWordCase(word, fix)],
        ),
      );
    }
    final hits = <SpellHit>[];
    final chunks = chunksOf(prose);
    for (var c = 0; c < chunks.length; c++) {
      final (from, to) = chunks[c];
      if (c > 0) await Future<void>.delayed(Duration.zero);
      List<SpellHit>? found;
      try {
        found = await backend.check(prose.substring(from, to), lang);
      } catch (_) {
        found = null;
      }
      if (found == null) break;
      for (final hit in found) {
        hits.add((
          start: hit.start + from,
          length: hit.length,
          suggestions: hit.suggestions,
          repeated: hit.repeated,
        ));
      }
    }
    for (final hit in hits) {
      final end = hit.start + hit.length;
      if (hit.start < 0 || end > line.length || hit.length < 1) continue;
      final text = line.substring(hit.start, end);
      if (!hit.repeated && !_worthFlagging(text)) continue;
      if (issues.any((i) => hit.start < i.end && i.start < end)) continue;
      issues.add(
        ProofIssue(
          start: hit.start,
          text: text,
          rule: hit.repeated ? ProofRule.repeatedWord : ProofRule.spelling,
          suggestions: hit.repeated
              ? const ['']
              : [
                  for (final s in (hit.suggestions ?? const []).take(5))
                    if (s != text) s,
                ],
          suggestionsPending: !hit.repeated && hit.suggestions == null,
        ),
      );
    }
    return issues;
  }

  /// [text] cut into pieces of at most [chunkLength] code units, each ending
  /// on whitespace so no word is split; a single longer word is its own
  /// piece.
  static List<(int, int)> chunksOf(String text) {
    if (text.length <= chunkLength) return [(0, text.length)];
    final out = <(int, int)>[];
    var from = 0;
    while (from < text.length) {
      var to = from + chunkLength;
      if (to >= text.length) {
        to = text.length;
      } else {
        var cut = to;
        while (cut > from && !_isSpace(text.codeUnitAt(cut))) {
          cut--;
        }
        if (cut > from) {
          to = cut;
        } else {
          while (to < text.length && !_isSpace(text.codeUnitAt(to))) {
            to++;
          }
        }
      }
      out.add((from, to));
      from = to;
    }
    return out;
  }

  static bool _isSpace(int unit) =>
      unit == 0x20 || unit == 0x09 || unit == 0xA0 || unit == 0x3000;

  static bool _worthFlagging(String word) {
    if (word.length < 2) return false;
    if (_digit.hasMatch(word)) return false;
    final letters = word.replaceAll(RegExp("['’]"), '');
    if (letters == letters.toUpperCase()) return false;
    return !_innerCapital.hasMatch(word);
  }

  /// [line] with every token that is not a plain word blanked out: web and
  /// email addresses, paths, file names, numbers, acronyms, camelCase
  /// names, #tags. Offsets stay the same.
  static String maskNonWords(String line) {
    final units = line.codeUnits.toList();
    for (final m in _token.allMatches(line)) {
      final token = m.group(0)!;
      final skip =
          token.contains('/') ||
          token.contains('\\') ||
          token.contains('@') ||
          token.contains('_') ||
          token.startsWith('#') ||
          _digit.hasMatch(token) ||
          _innerCapital.hasMatch(token) ||
          _dotted.hasMatch(token) ||
          _isAcronym(token);
      if (!skip) continue;
      for (var i = m.start; i < m.end; i++) {
        units[i] = 0x20;
      }
    }
    return String.fromCharCodes(units);
  }

  static bool _isAcronym(String token) {
    final letters = token.replaceAll(RegExp(r'[^\p{L}]', unicode: true), '');
    return letters.length >= 2 && letters == letters.toUpperCase();
  }

  /// [fix] cased like [word]: `Teh` → `The`, `TEH` → `THE`.
  static String matchWordCase(String word, String fix) {
    if (word.isEmpty || fix.isEmpty) return fix;
    if (word.length > 1 && word == word.toUpperCase()) return fix.toUpperCase();
    if (word[0] != word[0].toLowerCase()) {
      return fix[0].toUpperCase() + fix.substring(1);
    }
    return fix;
  }

  /// Misspellings common enough to catch even with no dictionary installed.
  static const Map<String, Map<String, String>> commonMisspellings = {
    'en': {
      'teh': 'the',
      'adn': 'and',
      'taht': 'that',
      'thier': 'their',
      'recieve': 'receive',
      'recieved': 'received',
      'reciept': 'receipt',
      'beleive': 'believe',
      'belive': 'believe',
      'acheive': 'achieve',
      'wierd': 'weird',
      'freind': 'friend',
      'freinds': 'friends',
      'definately': 'definitely',
      'definatly': 'definitely',
      'seperate': 'separate',
      'seperately': 'separately',
      'occured': 'occurred',
      'occuring': 'occurring',
      'occurence': 'occurrence',
      'untill': 'until',
      'wich': 'which',
      'becuase': 'because',
      'beacuse': 'because',
      'becasue': 'because',
      'alot': 'a lot',
      'aswell': 'as well',
      'atleast': 'at least',
      'eachother': 'each other',
      'infact': 'in fact',
      'incase': 'in case',
      'goverment': 'government',
      'enviroment': 'environment',
      'tommorow': 'tomorrow',
      'tomorow': 'tomorrow',
      'tommorrow': 'tomorrow',
      'accomodate': 'accommodate',
      'adress': 'address',
      'begining': 'beginning',
      'calender': 'calendar',
      'commited': 'committed',
      'concious': 'conscious',
      'embarass': 'embarrass',
      'existance': 'existence',
      'foriegn': 'foreign',
      'grammer': 'grammar',
      'guage': 'gauge',
      'happend': 'happened',
      'immediatly': 'immediately',
      'independant': 'independent',
      'knowlege': 'knowledge',
      'libary': 'library',
      'neccessary': 'necessary',
      'necesary': 'necessary',
      'noticable': 'noticeable',
      'occassion': 'occasion',
      'persistant': 'persistent',
      'posession': 'possession',
      'prefered': 'preferred',
      'publically': 'publicly',
      'realy': 'really',
      'recomend': 'recommend',
      'refered': 'referred',
      'relevent': 'relevant',
      'rember': 'remember',
      'remeber': 'remember',
      'resturant': 'restaurant',
      'sentance': 'sentence',
      'succesful': 'successful',
      'sucessful': 'successful',
      'suprise': 'surprise',
      'tounge': 'tongue',
      'truely': 'truly',
      'wether': 'whether',
      'writting': 'writing',
      'youre': "you're",
      'dont': "don't",
      'doesnt': "doesn't",
      'didnt': "didn't",
      'isnt': "isn't",
      'wasnt': "wasn't",
      'shouldnt': "shouldn't",
      'couldnt': "couldn't",
      'wouldnt': "wouldn't",
      'thats': "that's",
      'theyre': "they're",
      'im': "I'm",
      'ive': "I've",
      'probaly': 'probably',
      'probly': 'probably',
      'basicly': 'basically',
      'finaly': 'finally',
      'usualy': 'usually',
      'actualy': 'actually',
      'completly': 'completely',
      'diffrent': 'different',
      'intresting': 'interesting',
      'buisness': 'business',
      'bussiness': 'business',
      'arguement': 'argument',
      'mispell': 'misspell',
      'mispelled': 'misspelled',
      'peice': 'piece',
      'wiht': 'with',
      'whith': 'with',
      'hte': 'the',
      'yuo': 'you',
      'jsut': 'just',
      'konw': 'know',
      'waht': 'what',
      'abotu': 'about',
    },
    'nl': {
      'eigelijk': 'eigenlijk',
      'eingelijk': 'eigenlijk',
      'zowieso': 'sowieso',
      'zowiezo': 'sowieso',
      'perse': 'per se',
      'opzich': 'op zich',
      'misschein': 'misschien',
      'mischien': 'misschien',
      'alsjeblief': 'alsjeblieft',
      'alstublief': 'alstublieft',
      'interresant': 'interessant',
      'interresante': 'interessante',
      'intressant': 'interessant',
      'vanavont': 'vanavond',
      'tog': 'toch',
      'nogsteeds': 'nog steeds',
      'zometeen': 'zo meteen',
    },
    'fr': {
      'language': 'langage',
      'connection': 'connexion',
      'developpement': 'développement',
      'malgres': 'malgré',
      'apeller': 'appeler',
      'parmis': 'parmi',
    },
    'es': {
      'haci': 'así',
      'aver': 'a ver',
      'nose': 'no sé',
      'enserio': 'en serio',
      'osea': 'o sea',
    },
  };
}
