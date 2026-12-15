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
};

const reviewInstruction =
    'You review one file of a launch package before it goes out. Compare the '
    'file with the brief and the sources. Call send_back with the parts that '
    'clearly fall short, at most five, the worst first. Call approve when '
    'nothing clearly does.';

final List<Map<String, Object>> reviewTools = [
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
              'problem': _oneOf([..._reviewProblems.keys],
                  [for (final e in _reviewProblems.entries) '${e.key}: ${e.value}.'].join(' ')),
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

/// What the reviewer reads: the brief, the sources, and the file as it was
/// built. It can't see pictures, but every colour, size and position is there.
String reviewText(ToolWorkspace desk, ToolFile file, String prompt) {
  final content = file.office
      ? jsonEncode(file.calls)
      : file.page
          ? file.content
          : jsonEncode(file.scenes);
  const most = 400000;
  return [
    'THE BRIEF\n${prompt.trim()}',
    for (final e in toolBenchmarkSources.entries)
      'SOURCE ${e.key}\n${e.value.text.trim()}',
    'THE FILE TO REVIEW\n${desk._describe(file)}',
    if ((file.report['errors'] as List? ?? const []).isNotEmpty)
      'FORMULA ERRORS\n${(file.report['errors'] as List).join('\n')}',
    'HOW IT WAS MADE\n${content.length > most ? content.substring(content.length - most) : content}',
  ].join('\n\n');
}

/// The lines [answer] gives the model about [file]. Parts that don't exist
/// and problems that aren't on the list are dropped.
List<String> reviewNotes(ToolFile file, ToolcallAnswer answer) {
  final problems = answer.args['problems'];
  if (answer.name != 'send_back' || problems is! List) return const [];
  final parts = file.page
      ? 1
      : file.ext == 'mp4'
          ? file.scenes.length
          : file.report['parts'] as int? ?? 0;
  final lines = <String>{};
  for (final p in problems.take(5)) {
    if (p is! Map) continue;
    final at = ToolWorkspace._int(p['part']) ?? 0;
    final why = _reviewProblems['${p['problem']}'];
    if (why == null || at < 0 || at >= parts) continue;
    lines.add('- ${file.name}${file.page ? '' : ', part $at'}: $why.');
  }
  return [...lines];
}
