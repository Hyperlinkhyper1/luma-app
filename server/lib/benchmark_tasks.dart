import 'dart:convert';

part 'benchmark_tasks/bug_fixing.dart';
part 'benchmark_tasks/bug_fixing_hard.dart';
part 'benchmark_tasks/data_analysis.dart';
part 'benchmark_tasks/data_analysis_hard.dart';
part 'benchmark_tasks/document_understanding.dart';
part 'benchmark_tasks/document_understanding_hard.dart';
part 'benchmark_tasks/planning_optimization.dart';
part 'benchmark_tasks/planning_optimization_hard.dart';
part 'benchmark_tasks/security_review.dart';
part 'benchmark_tasks/security_review_hard.dart';

/// The text-answer tests a program scores. Each prompt is a set of many
/// small, hard tasks; every task is checked on its own, so a result reads as
/// "how many of these did the model get right" rather than pass or fail.
///
/// Every test has two parts. Part one is task set 2 word for word, so results
/// from before part two existed still count for it; part two is much harder.
const benchmarkTasks = <String, ({String label, String prompt})>{
  'bug_fixing': (
    label: 'Bug Fixing',
    prompt: '$_bugFixingPrompt\n$_bugFixingHardPrompt'
  ),
  'data_analysis': (
    label: 'Data Analysis',
    prompt: '$_dataAnalysisPrompt\n$_dataAnalysisHardPrompt'
  ),
  'document_understanding': (
    label: 'Document Understanding',
    prompt: '$_documentUnderstandingPrompt\n$_documentUnderstandingHardPrompt'
  ),
  'planning_optimization': (
    label: 'Planning and Optimization',
    prompt: '$_planningOptimizationPrompt\n$_planningOptimizationHardPrompt'
  ),
  'security_review': (
    label: 'Security Review',
    prompt: '$_securityReviewPrompt\n$_securityReviewHardPrompt'
  ),
};

/// Which edition of the task sets a stored report was scored against.
/// Reports from an older edition answered fewer or easier questions, so
/// [benchmarkTaskScore] ignores them instead of ranking them side by side.
/// Bump this whenever a prompt or answer key changes.
const benchmarkTaskSet = 3;

/// The edition that was part one alone. Its reports keep their score under
/// [benchmarkTaskPartOneScore], and a new run of the same model only has to
/// answer part two. That holds for as long as part one stays as it is.
const benchmarkTaskPartOneSet = 2;

const benchmarkTaskOutputContract = '''

Return one complete HTML document in this exact envelope, with your JSON
object in place of {}. Include no other markup, code or surrounding text.

<!DOCTYPE html><html><body><script type="application/json" id="benchmark-answer">{}</script></body></html>

Use strict JSON. Write any literal < within a JSON string as \\u003c.
''';

final _answerEnvelope = RegExp(
  r'^<!doctype html>\s*<html>\s*<body>\s*<script type="application/json" id="benchmark-answer">\s*([^<]*)</script>\s*</body>\s*</html>$',
  caseSensitive: false,
);

Map<String, dynamic> parseBenchmarkTaskAnswer(String page) {
  // Room for both parts with a justified note on every security excerpt.
  if (page.length > 96000) throw ArgumentError('Benchmark answer is too long.');
  final payload = _answerEnvelope.firstMatch(page.trim())?.group(1);
  try {
    final answer = payload == null ? null : jsonDecode(payload);
    if (answer is Map<String, dynamic>) return answer;
  } on FormatException {
    // Report the same format error for malformed JSON and a missing envelope.
  }
  throw ArgumentError(
      'Expected one JSON object in the benchmark answer envelope.');
}

/// [answer] as the page a model would have returned.
String benchmarkTaskAnswerPage(Map<String, dynamic> answer) =>
    '<!DOCTYPE html><html><body>'
    '<script type="application/json" id="benchmark-answer">'
    '${jsonEncode(answer).replaceAll('<', r'\u003c')}'
    '</script></body></html>';

/// The prompt for a model whose answer to part one is already stored.
String benchmarkTaskPartTwoPrompt(String kind) {
  final hard = switch (kind) {
    'bug_fixing' => _bugFixingHardPrompt,
    'data_analysis' => _dataAnalysisHardPrompt,
    'document_understanding' => _documentUnderstandingHardPrompt,
    'planning_optimization' => _planningOptimizationHardPrompt,
    // Part two leans on the categories and facts that open part one.
    'security_review' =>
      '${_securityReviewPrompt.substring(0, _securityReviewPrompt.indexOf('\nR01\n')).replaceFirst('Review 33 code excerpts', 'Review code excerpts')}'
          '\n$_securityReviewHardPrompt',
    _ => throw ArgumentError.value(kind, 'kind'),
  };
  return 'You answered part one of this test earlier. Only part two is left: '
      'answer that, and nothing from part one.\n\n'
      '${hard.trim()}\n$benchmarkTaskOutputContract';
}

/// One answer out of a stored [partOne] and a new [partTwo]. Part one stays
/// what it was, even when the new answer touches one of its keys.
Map<String, dynamic> joinBenchmarkTaskAnswers(
        Map<String, dynamic> partOne, Map<String, dynamic> partTwo) =>
    {
      ...partTwo,
      ...partOne,
      if (partTwo['notes'] case final notes?) 'notesPartTwo': notes,
    };

/// One entry per scored check, keyed "<task> <check>" (or just "<task>"),
/// true when the answer got it right.
Map<String, bool> scoreBenchmarkTask(String kind, Map<String, dynamic> answer) {
  switch (kind) {
    case 'bug_fixing':
      return {..._scoreBugFixing(answer), ..._scoreBugFixingHard(answer)};
    case 'data_analysis':
      return {
        ..._scoreDataAnalysis(answer),
        ..._scoreDataAnalysisHard(answer),
      };
    case 'document_understanding':
      return {
        ..._scoreDocumentUnderstanding(answer),
        ..._scoreDocumentUnderstandingHard(answer),
      };
    case 'planning_optimization':
      return {
        ..._scorePlanningOptimization(answer),
        ..._scorePlanningOptimizationHard(answer),
      };
    case 'security_review':
      return {
        ..._scoreSecurityReview(answer),
        ..._scoreSecurityReviewHard(answer),
      };
  }
  throw ArgumentError.value(kind, 'kind');
}

/// A trimmed, lower-cased string answer, or '' for anything else.
String _label(Object? value) =>
    value is String ? value.trim().toLowerCase() : '';

/// Whether [value] lists exactly [wanted], in any order.
bool _sameLabels(Object? value, List<String> wanted) =>
    value is List &&
    value.length == wanted.length &&
    value.map(_label).toSet().containsAll(wanted.map(_label));

int? _wholeNumber(Object? value) {
  if (value is int) return value;
  if (value is double && value.isFinite && value == value.roundToDouble()) {
    return value.toInt();
  }
  return null;
}

/// Deep JSON equality where 3 and 3.0 are the same number.
bool _sameJson(Object? a, Object? b) {
  if (a is num && b is num) return a == b;
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_sameJson(a[i], b[i])) return false;
    }
    return true;
  }
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final key in a.keys) {
      if (!b.containsKey(key) || !_sameJson(a[key], b[key])) return false;
    }
    return true;
  }
  return a == b;
}

const _scoreMetaName = 'luma-benchmark-score';

/// The score a stored report carries, or null for a report scored against
/// another [benchmarkTaskSet] (or a page that is not a report at all).
({int passed, int total})? benchmarkTaskScore(String page) =>
    _storedScore(page, benchmarkTaskSet);

/// The score of a report that only answered part one, or null for any other.
({int passed, int total})? benchmarkTaskPartOneScore(String page) =>
    _storedScore(page, benchmarkTaskPartOneSet);

({int passed, int total})? _storedScore(String page, int set) {
  final match = RegExp('<meta name="$_scoreMetaName" content="([^"]*)">')
      .firstMatch(page);
  if (match == null) return null;
  try {
    final data = jsonDecode(match[1]!.replaceAll('&quot;', '"'));
    if (data is! Map || data['set'] != set) return null;
    final passed = data['passed'], total = data['total'];
    if (passed is! int || total is! int || total <= 0) return null;
    if (passed < 0 || passed > total) return null;
    return (passed: passed, total: total);
  } on FormatException {
    return null;
  }
}

final _storedAnswer =
    RegExp(r'<h2>Model answer</h2>\s*<pre>([^<]*)</pre>', multiLine: true);

/// The answer inside a report that only did part one, or null for any other.
Map<String, dynamic>? benchmarkTaskPartOneAnswer(String page) {
  if (benchmarkTaskPartOneScore(page) == null) return null;
  final escaped = _storedAnswer.firstMatch(page)?[1];
  if (escaped == null) return null;
  final text = escaped
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&#47;', '/')
      .replaceAll('&amp;', '&');
  try {
    final answer = jsonDecode(text);
    return answer is Map<String, dynamic> ? answer : null;
  } on FormatException {
    return null;
  }
}

String renderBenchmarkTask(String kind, Map<String, dynamic> answer) {
  const escape = HtmlEscape();
  final label = benchmarkTasks[kind]!.label;
  final checks = scoreBenchmarkTask(kind, answer);
  final passed = checks.values.where((value) => value).length;
  final percent = (passed * 100 / checks.length).round();
  // "P1 feasible" files under P1; a bare key like "R07" under Answers.
  final groups = <String, List<(String, bool)>>{};
  for (final entry in checks.entries) {
    final space = entry.key.indexOf(' ');
    final group = space < 0 ? 'Answers' : entry.key.substring(0, space);
    final name = space < 0 ? entry.key : entry.key.substring(space + 1);
    (groups[group] ??= []).add((name, entry.value));
  }
  final sections = StringBuffer();
  for (final group in groups.entries) {
    final ok = group.value.where((e) => e.$2).length;
    sections.write('<details${ok < group.value.length ? ' open' : ''}>'
        '<summary><b>${escape.convert(group.key)}</b>'
        '<span class="n ${ok == group.value.length ? 'ok' : 'bad'}">'
        '$ok/${group.value.length}</span></summary><ul>');
    for (final (name, correct) in group.value) {
      sections.write('<li class="${correct ? 'ok' : 'bad'}">'
          '${correct ? '✓' : '✗'} ${escape.convert(name)}</li>');
    }
    sections.write('</ul></details>');
  }
  final chart = StringBuffer();
  if (kind == 'data_analysis') {
    chart.write('<h2>Reported net revenue</h2>');
    final values = [answer['jan'], answer['feb'], answer['mar']];
    final max = values
        .whereType<num>()
        .where((v) => v.isFinite)
        .fold<num>(1, (a, v) => v.abs() > a ? v.abs() : a);
    for (final (index, month) in ['Jan', 'Feb', 'Mar'].indexed) {
      final value = values[index];
      if (value is! num || !value.isFinite) continue;
      chart.write('<p>$month: $value cents<br><meter min="0" max="100" '
          'value="${(value.abs() / max * 100).round()}"></meter></p>');
    }
  }
  final meta = escape.convert(jsonEncode(
      {'set': benchmarkTaskSet, 'passed': passed, 'total': checks.length}));
  return '''<!DOCTYPE html><html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'">
<meta name="$_scoreMetaName" content="$meta">
<title>$label</title>
<style>body{background:#121621;color:#eef2fb;font:16px/1.5 system-ui;margin:0;padding:24px}main{max-width:760px;margin:auto}pre{white-space:pre-wrap;overflow-wrap:anywhere;background:#222a3c;padding:16px;border-radius:8px}meter{width:100%}.score{font-size:40px;font-weight:700;margin:0}.bar{height:10px;border-radius:5px;background:#222a3c;overflow:hidden;margin:8px 0 24px}.bar i{display:block;height:100%;background:#8b7cf6}details{background:#1a2030;border-radius:8px;margin:8px 0;padding:8px 14px}summary{cursor:pointer;display:flex;gap:12px;align-items:center}.n{margin-left:auto;font-variant-numeric:tabular-nums}ul{list-style:none;padding:0;margin:8px 0 4px}li{padding:2px 0}.ok{color:#6fd79a}.bad{color:#ff8a8a}</style>
</head><body><main><h1>$label</h1>
<p class="score">$percent%</p><p>$passed of ${checks.length} scored checks passed</p>
<div class="bar"><i style="width:$percent%"></i></div>
$sections$chart<h2>Model answer</h2>
<pre>${escape.convert(const JsonEncoder.withIndent('  ').convert(answer))}</pre>
</main></body></html>''';
}
