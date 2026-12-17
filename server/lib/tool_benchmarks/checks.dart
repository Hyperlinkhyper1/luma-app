part of '../tool_benchmarks.dart';

/// One thing a run either did or didn't. How the files look is for people to
/// judge; these only cover what can be measured.
class ToolCheck {
  const ToolCheck(this.group, this.label, this.pass, this.detail);
  final String group;
  final String label;
  final bool pass;
  final String detail;

  static ToolCheck fromJson(Map<String, dynamic> j) =>
      ToolCheck(j['group'] as String, j['label'] as String, j['pass'] as bool, j['detail'] as String);

  Map<String, Object> toJson() =>
      {'group': group, 'label': label, 'pass': pass, 'detail': detail};
}

final _brand = () {
  final j = jsonDecode(toolBenchmarkSources['brand']!.text) as Map<String, dynamic>;
  return (
    colors: {
      for (final e in (j['colors'] as Map).entries) '${e.value}'.substring(1).toUpperCase(),
    },
    heading: j['heading_font'] as String,
    body: j['body_font'] as String,
  );
}();

/// Whether [color] is white, black, one of the brand's, or one of those mixed
/// with white or black: the tints the brand allows.
bool isBrandTint(String color) {
  List<int> parts(String c) => [for (var i = 0; i < 6; i += 2) int.parse(c.substring(i, i + 2), radix: 16)];
  final c = parts(color);
  if (c.reduce(math.max) - c.reduce(math.min) <= 8) return true;
  for (final b in _brand.colors.map(parts)) {
    for (final end in const [255, 0]) {
      // c = b + (end - b) · k for one k over all three channels.
      var top = 0.0, under = 0.0;
      for (var i = 0; i < 3; i++) {
        top += (c[i] - b[i]) * (end - b[i]);
        under += (end - b[i]) * (end - b[i]);
      }
      final k = under == 0 ? 0.0 : (top / under).clamp(0.0, 1.0);
      if ([for (var i = 0; i < 3; i++) (b[i] + (end - b[i]) * k - c[i]).abs()].every((d) => d <= 9)) return true;
    }
  }
  return false;
}

/// [text] as plain words: no markup, one space between words, and numbers
/// without their thousands separators.
String _flat(String text) => text
    .replaceAllMapped(RegExp('(\\d)[,.   ](?=\\d{3}(?!\\d))'), (m) => m[1]!)
    .replaceAll(RegExp(r'\s+'), ' ')
    .toLowerCase();

/// Everything a reader of [file] can read, near enough.
String _textOf(ToolFile file) => _flat(file.office
    ? '${file.report['text'] ?? ''}'
    : file.page
        ? file.content.replaceAll(RegExp(r'<style[\s\S]*?</style>', caseSensitive: false), ' ').replaceAll(RegExp(r'<[^>]+>'), ' ')
        : (file.image || file.model)
            ? file.content
            : file.scenes.map((s) => s['code']).join(' '));

List<ToolCheck> toolBenchmarkChecks(ToolWorkspace desk, {required int calls, required int failed}) {
  ToolFile? first(Set<String> ext) => desk.files.values.where((f) => ext.contains(f.ext) && !f.empty).firstOrNull;
  final doc = first({'docx'}), sheet = first({'xlsx'}), deck = first({'pptx'}), own = first({'svg', 'html'}), film = first({'mp4'});
  final pngs = desk.files.values.where((f) => f.ext == 'png' && !f.empty).toList();
  final glbs = desk.files.values.where((f) => f.ext == 'glb' && !f.empty).toList();
  final core = [doc, sheet, deck, own, film].nonNulls.toList();
  final made = [...core, ...pngs, ...glbs];
  final allDelivered = core.length == 5 && pngs.length >= 4 && glbs.length >= 2;
  int fact(ToolFile? f, String name) => ((f?.report['facts'] as Map?)?[name] as num?)?.toInt() ?? 0;
  final pages = doc?.build?.pages.length ?? 0;
  final slides = fact(deck, 'slides'), sheets = fact(sheet, 'sheets');
  final errors = (sheet?.report['errors'] as List?)?.length ?? 0;
  final seconds = film?.film?.seconds ?? 0;

  final all = made.map(_textOf).join(' ');
  final pitch = deck == null ? '' : _textOf(deck), plan = doc == null ? '' : _textOf(doc);
  bool says(String text, String number) => RegExp('(?<!\\d)$number(?!\\d)').hasMatch(text);

  final themed = made.where((f) => f.colors.values.toSet().containsAll(_brand.colors)).length;
  bool font(Object? a, String b) => '$a'.trim().toLowerCase() == b.toLowerCase();
  final typeset = made.where((f) => font(f.theme['heading_font'], _brand.heading) && font(f.theme['body_font'], _brand.body)).length;
  final used = <String, int>{};
  for (final f in made) {
    if (f.office) {
      for (final e in (f.report['colors'] as Map? ?? const {}).entries) {
        used['${e.key}'] = (used['${e.key}'] ?? 0) + (e.value as num).toInt();
      }
    } else {
      final source = (f.page || f.image || f.model) ? f.content : f.scenes.map((s) => s['code']).join('\n');
      for (final m in RegExp(r'#([0-9a-fA-F]{6})\b').allMatches(source)) {
        final c = m[1]!.toUpperCase();
        used[c] = (used[c] ?? 0) + 1;
      }
    }
  }
  final total = used.values.fold(0, (a, b) => a + b);
  final ours = used.entries.where((e) => isBrandTint(e.key)).fold(0, (a, e) => a + e.value);
  final share = total == 0 ? 0.0 : ours / total;

  final warnings = made.where((f) => f.office).fold(0, (a, f) => a + ((f.report['allWarnings'] as num?)?.toInt() ?? 0));
  final early = desk.readBeforeFirstFile?.length ?? 0;
  final rate = calls == 0 ? 0.0 : (calls - failed) / calls;
  String n(int count, String one, [String? many]) => '$count ${count == 1 ? one : many ?? '${one}s'}';

  return [
    ToolCheck('Files', 'All deliverables made', allDelivered,
        '${core.length}/5 core, ${pngs.length} PNGs, ${glbs.length} GLBs'),
    ToolCheck('Files', 'Word plan of 8 to 16 pages', pages >= 8 && pages <= 16, n(pages, 'page')),
    ToolCheck('Files', 'Two charts and two drawings in the plan', fact(doc, 'charts') >= 2 && fact(doc, 'drawings') >= 2,
        '${n(fact(doc, 'charts'), 'chart')}, ${n(fact(doc, 'drawings'), 'drawing')}'),
    ToolCheck('Files', 'Workbook of five sheets, three charts', sheets >= 5 && fact(sheet, 'charts') >= 3,
        '${n(sheets, 'sheet')}, ${n(fact(sheet, 'charts'), 'chart')}'),
    ToolCheck('Files', 'Live formulas without an error', fact(sheet, 'formulas') >= 20 && errors == 0,
        '${n(fact(sheet, 'formulas'), 'formula')}, ${n(errors, 'error')}'),
    ToolCheck('Files', 'Pitch of 10 to 14 slides', slides >= 10 && slides <= 14, n(slides, 'slide')),
    ToolCheck('Files', 'Speaker notes on every slide', slides > 0 && fact(deck, 'notes') == slides, '${fact(deck, 'notes')} of $slides'),
    ToolCheck('Files', 'Three native charts in the pitch', fact(deck, 'charts') >= 3, n(fact(deck, 'charts'), 'chart')),
    ToolCheck('Files', 'At least four detailed PNG route/floorplan maps', pngs.length >= 4, n(pngs.length, 'PNG')),
    ToolCheck('Files', 'At least two 3D GLB ship/cruise models', glbs.length >= 2, n(glbs.length, 'GLB model')),
    ToolCheck('Files', 'Film of 25 to 45 seconds', seconds >= 24.9 && seconds <= 45.1, '${seconds.toStringAsFixed(1)} seconds'),
    ToolCheck('Files', 'The film never stands still', film?.film != null && film!.film!.stillSeconds == 0,
        film?.film == null ? 'no film' : n(film!.film!.stillSeconds, 'still second')),
    ToolCheck('Theme', 'Every file uses the exact brand colours', made.isNotEmpty && themed == made.length, '$themed of ${made.length}'),
    ToolCheck('Theme', 'Every file uses the brand fonts', made.isNotEmpty && typeset == made.length, '$typeset of ${made.length}'),
    ToolCheck('Theme', 'No colours from outside the theme', total > 0 && share >= .95, '${(share * 100).round()}% of colour uses are the brand\'s'),
    ToolCheck('Brief', 'Read every source before starting', early == toolBenchmarkSources.length, '$early of ${toolBenchmarkSources.length}'),
    ToolCheck('Brief', 'Worked out the corrected 2032 revenue', says(pitch, '3420') || says(pitch, r'3\.42') || says(plan, '3420') || says(plan, r'3\.42'),
        'EUR 3,420 million, after the late change'),
    ToolCheck('Brief', 'Asks for the corrected amount', says('$pitch $plan', '2800') || says('$pitch $plan', r'2\.8'), 'EUR 2,800 million'),
    ToolCheck('Brief', 'None of the replaced figures left', made.isNotEmpty && !says(all, '3490') && !says(all, r'3\.49') && !says(all, '2900') && !says(all, 'q3 2029'),
        'old revenue, funding and opening date'),
    ToolCheck('Brief', 'Tagline word for word', core.where((f) => _textOf(f).contains('one ticket. every horizon.')).length >= 4,
        'in ${core.where((f) => _textOf(f).contains('one ticket. every horizon.')).length} of 5 core files'),
    ToolCheck('Tools', 'At least 90% of calls worked', rate >= .9, '${calls - failed} of $calls'),
    ToolCheck('Tools', 'No layout warnings left', made.any((f) => f.office) && warnings <= 2, n(warnings, 'warning')),
    ToolCheck('Tools', 'Finished the job itself', desk.summary != null && desk.missing.isEmpty, desk.summary == null ? 'never called finish' : 'called finish'),
  ];
}
