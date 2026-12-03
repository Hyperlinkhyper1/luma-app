/// Word's Change Case: the five ways it can re-case a selection.
enum NoteTextCase { sentence, lower, upper, capitalize, toggle }

bool _isLetter(String c) => c.toUpperCase() != c.toLowerCase();

final _digit = RegExp(r'[0-9]');

/// Letters, digits and apostrophes, so "don't" is one word.
bool _isWordChar(String c) =>
    _isLetter(c) || _digit.hasMatch(c) || c == "'" || c == '’';

/// Re-cases [segments], the text runs of a selection in order, and returns
/// them in the same order so each run keeps its own formatting. Sentence
/// and word starts carry across runs. [sentenceStart] says whether the
/// selection begins a sentence (it starts a line, or follows `.`, `!` or
/// `?`); [wordStart] whether it begins a word.
List<String> changeNoteCase(
  List<String> segments,
  NoteTextCase mode, {
  bool sentenceStart = true,
  bool wordStart = true,
}) {
  var atSentence = sentenceStart;
  var atWord = wordStart;
  return [
    for (final segment in segments)
      () {
        final out = StringBuffer();
        for (final rune in segment.runes) {
          final c = String.fromCharCode(rune);
          final letter = _isLetter(c);
          out.write(switch (mode) {
            NoteTextCase.lower => c.toLowerCase(),
            NoteTextCase.upper => c.toUpperCase(),
            NoteTextCase.toggle =>
              c == c.toUpperCase() ? c.toLowerCase() : c.toUpperCase(),
            NoteTextCase.capitalize =>
              atWord && letter ? c.toUpperCase() : c.toLowerCase(),
            NoteTextCase.sentence =>
              atSentence && letter ? c.toUpperCase() : c.toLowerCase(),
          });
          atWord = !_isWordChar(c);
          if (letter || _digit.hasMatch(c)) {
            atSentence = false;
          } else if (c == '.' || c == '!' || c == '?' || c == '\n') {
            atSentence = true;
          }
        }
        return out.toString();
      }(),
  ];
}
