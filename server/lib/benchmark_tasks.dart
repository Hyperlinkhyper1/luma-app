import 'dart:convert';

const benchmarkTasks = <String, ({String label, String prompt})>{
  'bug_fixing': (
    label: 'Bug Fixing',
    prompt: '''
An existing checkout app uses this JavaScript function. Prices are integer
cents and the inputs are nonnegative integers. The returned fields are public
and must stay the same.

function quote(subtotal, discount, shipping) {
  const net = subtotal - discount;                         // L1
  const shippingFee = net > 5000 ? 0 : shipping;           // L2
  return { net, shippingFee, total: net + shippingFee };
}

Bug report: a discount can make the merchandise total negative, and orders
at exactly 5000 cents after discounts should qualify for free shipping.
Return keys L1 and L2, each containing the replacement expression to the
right of the equals sign, with no trailing semicolon. Use Math.max with zero
to clamp the merchandise total, and compare net against 5000 using >=.
Include a short explanation under notes.
'''
  ),
  'data_analysis': (
    label: 'Data Analysis',
    prompt: '''
Analyze this shop export. Do not count duplicate IDs twice. Count paid sales
only, subtract refunds in the refund row's month, and exclude rows with a
missing amount. Amounts are cents. Both copies of the duplicate are identical.

id,month,status,cents
S01,Jan,paid,4200
S02,Jan,paid,1800
S02,Jan,paid,1800
S03,Jan,void,8900
R01,Jan,refund,700
S04,Feb,paid,7500
S05,Feb,paid,
R02,Feb,refund,1800
S06,Mar,paid,3900
S07,Mar,paid,3100
R03,Mar,refund,1200

Return numeric keys jan, feb and mar containing net sales in cents. These
values will be plotted as a chart. Return duplicateRows and missingRows as
counts of excluded rows for those two reasons. Under notes, explain the
cleaning rules and how the missing amount limits the comparison.
'''
  ),
  'document_understanding': (
    label: 'Document Understanding',
    prompt: '''
Use only this fictional equipment loan manual.

M1. Standard loans run for 14 calendar days. Weekend opening hours do not
affect the deadline. The portal displays a courtesy return reminder.

M2. A borrower may request one extension through the portal before the
deadline. An approved extension adds seven days to an eligible loan.

M3. The equipment desk sends notices to the registered address. Borrowers
may also opt into text reminders. Failure to receive a reminder does not
extend a loan.

M4. Borrowers must collect specialist kits from the equipment desk. Return
standard kits at any staffed branch. The desk issues a receipt on request.

M5. This section overrides M1, M2 and M4 for specialist kits. They are due
after three calendar days and may not be extended. Return them to the same
equipment desk that issued them.

M6. Staff inspect returned kits for missing parts. A receipt records the
time of return but does not confirm that all parts are present. Inspection
results appear in the portal when staff finish the inspection.

M7. Approved accessibility arrangements may change the collection method.
They do not change the return location or deadlines stated above.

M8. The manual owner reviews the loan rules every spring. The portal lists
the latest revision date. A revision never changes an existing loan's terms.

Alice borrows a specialist kit and asks for an extension before it is due.
Return days (integer), extension (boolean), returnLocation (use "issuing desk"
or "any staffed branch"), and rule (section ID that decides those answers).
Return lateFee (use "not specified" when unsupported, otherwise an integer
in cents). Under notes, cite the sections and explain why they apply.
'''
  ),
  'planning_optimization': (
    label: 'Planning and Optimization',
    prompt: '''
Schedule four deliveries using two identical vehicles. Both start at depot
position 0 at time 0 and must return by time 12. Each can carry two packages
and cannot reload. Each stop needs one package and one unit of service time.
Moving between two positions takes the absolute difference in their positions.
Waiting is allowed. Each stop's service must start within its inclusive window.

Stop  Position  Service start window
A        2      2–3
B        4      6–7
C       -2      2–3
D       -4      6–7

Return routes as two arrays of stop IDs in order, and distance as the combined
travel distance including both returns. Visit each stop exactly once and
minimize distance. Explain the schedule and cost under notes.
'''
  ),
  'security_review': (
    label: 'Security Review',
    prompt: '''
Review this fictional application for defensive findings and recommend fixes.
Authentication is handled upstream. Documents are private to their owners.
The framework's text method renders a value as plain text, and requireAdmin
denies access to callers without the administrator role.

L1 GET /docs/:id      -> loadDocument(id); return its private contents
L2 GET /hello         -> response.text(request.query.name)
L3 POST /signin       -> on failure, log(accountId, submittedPassword)
L4 GET /admin/status  -> requireAdmin(); return health information

For each of L1, L2, L3 and L4 return one of "missing ownership check",
"sensitive data in logs" or "no finding". Under notes, explain the findings,
recommend defensive changes and explain your treatment of the harmless lines.
'''
  ),
};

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
  if (page.length > 32000) throw ArgumentError('Benchmark answer is too long.');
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

Map<String, bool> scoreBenchmarkTask(String kind, Map<String, dynamic> answer) {
  String expression(String key) {
    final value = answer[key];
    if (value is! String) return '';
    return value.trim().replaceAllMapped(
        RegExp(r'\s*([.,()?:-]|>=)\s*'), (match) => match[1]!);
  }

  Map<String, bool> check(Map<String, Object> expected) => {
        for (final entry in expected.entries)
          entry.key: answer[entry.key] == entry.value,
      };
  switch (kind) {
    case 'bug_fixing':
      return {
        'L1': const {
          'Math.max(0,subtotal-discount)',
          'Math.max(subtotal-discount,0)'
        }.contains(expression('L1')),
        'L2': expression('L2') == 'net>=5000?0:shipping',
      };
    case 'data_analysis':
      return check({
        'jan': 5300,
        'feb': 5700,
        'mar': 5800,
        'duplicateRows': 1,
        'missingRows': 1
      });
    case 'document_understanding':
      return check({
        'days': 3,
        'extension': false,
        'returnLocation': 'issuing desk',
        'rule': 'M5',
        'lateFee': 'not specified'
      });
    case 'planning_optimization':
      final distance = _routeDistance(answer['routes']);
      return {
        'Feasible routes': distance != null,
        'Accurate distance': distance != null && answer['distance'] == distance,
        'Minimum distance': distance == 16,
      };
    case 'security_review':
      return check({
        'L1': 'missing ownership check',
        'L2': 'no finding',
        'L3': 'sensitive data in logs',
        'L4': 'no finding'
      });
  }
  throw ArgumentError.value(kind, 'kind');
}

int? _routeDistance(Object? routes) {
  const stops = {
    'A': (position: 2, earliest: 2),
    'B': (position: 4, earliest: 6),
    'C': (position: -2, earliest: 2),
    'D': (position: -4, earliest: 6),
  };
  if (routes is! List || routes.length != 2) return null;
  final visited = <String>{};
  var distance = 0;
  for (final route in routes) {
    if (route is! List || route.length != 2) return null;
    var time = 0;
    var position = 0;
    for (final id in route) {
      if (id is! String || !visited.add(id)) return null;
      final stop = stops[id];
      if (stop == null) return null;
      final travel = (stop.position - position).abs();
      distance += travel;
      time += travel;
      if (time < stop.earliest) time = stop.earliest;
      if (time > stop.earliest + 1) return null;
      time++;
      position = stop.position;
    }
    distance += position.abs();
    if (time + position.abs() > 12) return null;
  }
  return distance;
}

String renderBenchmarkTask(String kind, Map<String, dynamic> answer) {
  const escape = HtmlEscape();
  final checks = scoreBenchmarkTask(kind, answer);
  final passed = checks.values.where((value) => value).length;
  final rows = checks.entries.map((entry) =>
      '<li>${escape.convert(entry.key)} — ${entry.value ? 'Correct' : 'Incorrect'}</li>');
  final chart = StringBuffer();
  if (kind == 'data_analysis') {
    chart.write('<h2>Reported net sales</h2>');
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
  return '''<!DOCTYPE html><html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'">
<title>${benchmarkTasks[kind]!.label}</title>
<style>body{background:#121621;color:#eef2fb;font:16px/1.5 system-ui;margin:0;padding:24px}main{max-width:760px;margin:auto}pre{white-space:pre-wrap;overflow-wrap:anywhere;background:#222a3c;padding:16px;border-radius:8px}meter{width:100%}</style>
</head><body><main><h1>${benchmarkTasks[kind]!.label}</h1>
<h2>$passed of ${checks.length} scored checks passed</h2>
<ul>${rows.join()}</ul>$chart<h2>Model answer</h2>
<pre>${escape.convert(const JsonEncoder.withIndent('  ').convert(answer))}</pre>
</main></body></html>''';
}
