part of '../tool_benchmarks.dart';

/// What Toolcall may send a part back for, and what the model is told then.
/// Toolcall can't write its own words, so it picks from these.
const _reviewProblems = <String, String>{
  'missing_content': 'something the brief asks for is not in it',
  'wrong_or_outdated_fact':
      'a fact or figure does not match the sources after the late changes',
  'missing_chart': 'numbers are told in words where a chart belongs',
  'missing_drawing': 'it has no drawing or decoration and looks bare',
  'too_much_text': 'there is too much text for the space',
  'too_empty': 'it is close to empty',
  'same_layout_as_neighbour': 'it has the same composition as the part next to it',
  'motif_missing': 'the Meridian line does not run through it',
  'off_brand_colour': 'it uses colours that are not the brand\'s',
  'weak_contrast': 'text is hard to read on its background',
  'tagline_wrong': 'the tagline is missing or not word for word',
  'formula_missing': 'a total or share is typed in instead of calculated',
  'no_motion': 'nothing moves in part of it',
  'unclear_message': 'it does not say what its point is',
  'layout_warning': 'the tool still warns about its layout',
};

/// Problems that only exist in some kinds of file. Toolcall can only answer
/// with what its tool offers, so the rest is never on offer.
const _reviewOnlyFor = <String, Set<String>>{
  'missing_chart': {'docx', 'pptx', 'xlsx'},
  'same_layout_as_neighbour': {'pptx', 'mp4'},
  'formula_missing': {'xlsx'},
  'no_motion': {'mp4'},
  'too_much_text': {'docx', 'pptx', 'svg', 'html'},
  'layout_warning': {'docx', 'pptx', 'xlsx'},
};

const reviewInstruction =
    'You review one file of a launch package before it goes out. Compare the '
    'file with the brief and the sources. Call send_back with the parts that '
    'clearly fall short, at most five, the worst first. Call approve when '
    'nothing clearly does. Copy quote and evidence character for character: '
    'a problem whose quote or evidence can\'t be found is thrown away.';

List<Map<String, Object>> reviewTools(ToolFile file) => [
  {
    'type': 'function',
    'function': {
      'name': 'approve',
      'description': 'The file does everything the brief asks, and well.',
      'parameters': {'type': 'object', 'properties': <String, Object>{}},
    },
  },
  {
    'type': 'function',
    'function': {
      'name': 'send_back',
      'description': 'Parts of the file have to be better.',
      'parameters': _object({
        'problems': _list(
            _object({
              'part': _whole('Index of the part, as in the outline.'),
              'problem': _oneOf([
                for (final e in _reviewProblems.keys)
                  if (_reviewOnlyFor[e]?.contains(file.ext) ?? true) e,
              ], [
                for (final e in _reviewProblems.entries)
                  if (_reviewOnlyFor[e.key]?.contains(file.ext) ?? true)
                    '${e.key}: ${e.value}.',
              ].join(' ')),
              'quote': _text('The words in the file that are wrong, copied '
                  'exactly. Always for wrong_or_outdated_fact.'),
              'evidence': _text('The sentence that shows it, copied exactly: '
                  'from a source for wrong_or_outdated_fact, from the brief '
                  'for missing_content, from the open layout warnings for '
                  'layout_warning.'),
            }, required: [
              'part',
              'problem'
            ]),
            'One to five, the worst first.'),
      }, required: [
        'problems'
      ]),
    },
  },
];

/// What [file] consists of now, by part. The calls on an Office file also
/// hold everything that has been replaced since, which isn't the file's fault
/// any more.
String _currentContent(ToolFile file) {
  if (file.page || file.image || file.model) return file.content;
  if (file.ext == 'mp4') {
    return [for (final (i, s) in file.scenes.indexed) 'PART $i\n${jsonEncode(s)}'].join('\n');
  }
  if (file.ext == 'xlsx') {
    final calls = <Map<String, dynamic>>[];
    String sheet(Map<String, dynamic> c) => '${c['sheet']}'.trim().toLowerCase();
    for (final call in file.calls) {
      if (call['action'] == 'replace' || call['action'] == 'delete') {
        calls.removeWhere((c) => sheet(c) == sheet(call));
      }
      if (call['action'] != 'delete') calls.add(call);
    }
    return 'Later calls on a sheet are laid over earlier ones.\n${calls.map(jsonEncode).join('\n')}';
  }
  // The same as `splice` in luma_tools.py, which has accepted these calls.
  final name = file.ext == 'pptx' ? 'slides' : 'blocks';
  final parts = <Object?>[];
  final page = <String, dynamic>{};
  for (final call in file.calls) {
    if (call['page'] case final Map<String, dynamic> set) page.addAll(set);
    final sent = call[name] as List? ?? const [];
    final action = call['action'] ?? 'append';
    if (action != 'delete' && sent.isEmpty) continue;
    final at = action == 'append'
        ? parts.length
        : (ToolWorkspace._int(call['at']) ?? 0).clamp(0, parts.length);
    final count = switch (action) {
      'replace' => ToolWorkspace._int(call['count']) ?? sent.length,
      'delete' => ToolWorkspace._int(call['count']) ?? 1,
      _ => 0,
    };
    parts.replaceRange(at, math.min(parts.length, at + count), action == 'delete' ? const [] : sent);
  }
  return [
    if (page.isNotEmpty) 'PAGE SETTINGS\n${jsonEncode(page)}',
    for (final (i, p) in parts.indexed) 'PART $i\n${jsonEncode(p)}',
  ].join('\n');
}

List<String> _openWarnings(ToolFile file) =>
    (file.report['openWarnings'] as List? ?? const []).cast<String>();

/// What the reviewer reads: the brief, the sources, and the file as it is
/// now. It can't see pictures, but every colour, size and position is there.
/// [before] is what it sent back the last time.
String reviewText(ToolWorkspace desk, ToolFile file, String prompt, {List<String> before = const []}) {
  final content = _currentContent(file);
  const most = 400000;
  return [
    'THE BRIEF\n${prompt.trim()}',
    for (final e in toolBenchmarkSources.entries)
      'SOURCE ${e.key}\n${e.value.text.trim()}',
    'THE FILE TO REVIEW\n${desk._describe(file)}',
    if ((file.report['errors'] as List? ?? const []).isNotEmpty)
      'FORMULA ERRORS\n${(file.report['errors'] as List).join('\n')}',
    if (_openWarnings(file).isNotEmpty)
      'OPEN LAYOUT WARNINGS\n${_openWarnings(file).join('\n')}',
    if (before.isNotEmpty)
      'SENT BACK LAST TIME, AND CHANGED SINCE. CHECK WHETHER THESE ARE SOLVED\n${before.join('\n')}',
    'WHAT IS IN IT NOW\n${content.length > most ? content.substring(0, most) : content}',
  ].join('\n\n');
}

/// Words to look one text up in another by: quotes and dashes come back from
/// a model in other shapes than they went in.
String _findable(String text) => _flat(text.replaceAll('*', ''))
    .replaceAll(RegExp('[‘’“”"\']'), '')
    .replaceAll(RegExp('[‐-―]'), '-')
    .trim();

/// The figures the late changes replaced: every "not …" in them.
final _replaced = [
  for (final m in RegExp(r'\bnot (?:(Q\d) )?(\d[\d,]*\d|\d)').allMatches(toolBenchmarkSources['late-changes']!.text))
    if (m[1] case final quarter?)
      RegExp('$quarter ${m[2]}|${m[2]} $quarter', caseSensitive: false)
    else
      RegExp('(?<!\\d)${m[2]!.replaceAll(',', ',?')}(?!\\d)'),
];

/// Whether [evidence] shows that [quote] is wrong. It has to be in a source.
/// A line the late changes replaced proves nothing, and neither does one that
/// says the same as the file: both would bring an old figure back.
bool _contradicts(String evidence, String quote) {
  final shown = _findable(evidence), said = _findable(quote);
  if (said.isEmpty || shown.length < 6) return false;
  final late = _findable(toolBenchmarkSources['late-changes']!.text);
  bool current(String text) => text.replaceAll('not $said', '').contains(said);
  if (current(shown) || current(late)) return false;
  if (late.contains(shown)) return true;
  return toolBenchmarkSources.values.any((s) => _findable(s.text).contains(shown)) && !_replaced.any((r) => r.hasMatch(evidence));
}

/// Every colour written in [file].
Iterable<String> _colorsOf(ToolFile file) => file.office
    ? (file.report['colors'] as Map? ?? const {}).keys.cast<String>()
    : [
        for (final m in RegExp(r'#([0-9a-fA-F]{6})\b').allMatches(_currentContent(file))) m[1]!.toUpperCase(),
      ];

/// The lines [answer] gives the model about [file]. Toolcall only picks and
/// copies, so whatever can be looked up is: a part that doesn't exist, words
/// that aren't in the file, or evidence that isn't in the sources is dropped
/// rather than letting the model break something that was right.
List<String> reviewNotes(ToolFile file, ToolcallAnswer answer, String prompt) {
  final problems = answer.args['problems'];
  if (answer.name != 'send_back' || problems is! List) return const [];
  final parts = (file.page || file.image || file.model)
      ? 1
      : file.ext == 'mp4'
          ? file.scenes.length
          : file.report['parts'] as int? ?? 0;
  final text = _findable(file.office
      ? '${file.report['text'] ?? ''}'
      : file.page
          ? file.content
          : file.scenes.map((s) => s['code']).join('\n'));
  final lines = <String>{};
  for (final p in problems.take(5)) {
    if (p is! Map) continue;
    final at = ToolWorkspace._int(p['part']) ?? 0;
    final name = '${p['problem']}';
    final why = _reviewProblems[name];
    if (why == null || at < 0 || at >= parts) continue;
    if (!(_reviewOnlyFor[name]?.contains(file.ext) ?? true)) continue;
    final quote = '${p['quote'] ?? ''}'.trim(), evidence = '${p['evidence'] ?? ''}'.trim();
    final said = _findable(quote), shown = _findable(evidence);
    if (said.isNotEmpty && !text.contains(said)) continue;
    final holds = switch (name) {
      'wrong_or_outdated_fact' => _contradicts(evidence, quote),
      'missing_content' => shown.isNotEmpty && _findable(prompt).contains(shown),
      'layout_warning' => shown.isNotEmpty && _openWarnings(file).any((w) => _findable(w).contains(shown)),
      'tagline_wrong' => !text.contains('one ticket. every horizon.'),
      'off_brand_colour' => _colorsOf(file).any((c) => !isBrandTint(c)),
      _ => true,
    };
    if (!holds) continue;
    final from = switch (name) {
      'wrong_or_outdated_fact' => ' The source says: “$evidence”',
      'missing_content' => ' The brief says: “$evidence”',
      'layout_warning' => ' $evidence',
      _ => '',
    };
    lines.add('- ${file.name}${file.page ? '' : ', part $at'}: $why.'
        '${quote.isEmpty ? '' : ' It says: “$quote”.'}$from');
  }
  return [...lines];
}
