import 'dart:async';
import 'dart:math';

import 'benchmark_generate.dart';

/// How "Add benchmark" runs fit a small-quota Azure deployment.
///
/// A deployment in [kAzureDeploymentTokensPerMinute] (Kimi-K2.6 on a trial
/// subscription: 20,000 tokens a minute) can't be asked for a whole page in
/// one request, because Azure counts the prompt plus the full `max_tokens`
/// against that minute up front. So a run there is a chain: the first
/// request writes as much as one minute's allowance holds, and while the
/// reply ends on the output limit with the page still open, a follow-up
/// request carries the brief, the names defined so far and the tail of
/// what was written, and asks the model to carry on from exactly there.
/// The pieces are stitched into one reply, and [AzureTokenWindow] keeps
/// every request (across runs on the same deployment) inside the quota.
///
/// Each deployment family also accepts its own set of `reasoning_effort`
/// values; [azureReasoningEffort] maps the dialog's efforts onto them.

/// The most follow-up requests one attempt makes before giving up and
/// letting the run end truncated (or start a compact retry).
const kBenchmarkMaxContinuations = 5;

/// [kBenchmarkMaxContinuations] for an Azure deployment, whose per-minute
/// quota caps each request well below what a full page needs. Azure usage
/// costs nothing here, so a run keeps going until the page is done; this
/// only stops a chain that never converges, well inside the run's time
/// limit (a request a minute on a 20k quota).
const kAzureMaxContinuations = 60;

/// A follow-up that adds less than this many characters made no progress
/// (it thought its budget away, or repeated itself).
const kAzureMinContinuationProgress = 200;

/// How many follow-ups in a row may make no progress before an Azure chain
/// gives up. A stall there is usually one reply that thought its small cap
/// away, and the next one (carrying the summary of that thinking) moves on.
/// Elsewhere the first stall ends the chain.
const kAzureMaxStalls = 4;

/// How many compact retries an Azure run may make after its chain stalls
/// for good, where any other run makes [kBenchmarkMaxCompactAttempts].
const kAzureMaxCompactAttempts = 5;

/// The page in [reply] when it was already finished before an output limit
/// cut the reply off, or null when it may not be. A model that writes the
/// whole page and then keeps going (an explanation, or the same lines over
/// and over, which DeepSeek-V3.2-Speciale does) reaches the limit with the
/// page done. The page must end with `</html>`, have its `</body>` and close
/// every `<script>` it opens, so a `</html>` inside a cut-off script's
/// string doesn't pass for the end of the page.
String? benchmarkPageClosedBeforeLimit(String reply) {
  final page = extractBenchmarkHtml(reply);
  if (page == null || !benchmarkHtmlComplete(page)) return null;
  final lower = page.toLowerCase();
  if (!lower.contains('</body>')) return null;
  final opens = RegExp(r'<script\b').allMatches(lower).length;
  final closes = '</script>'.allMatches(lower).length;
  return opens == closes ? page : null;
}

/// The most trailing characters of the written page a follow-up carries.
const kAzureContinuationTailChars = 12000;

/// A follow-up is only worth sending when it may write at least this much.
const kAzureMinContinuationTokens = 3000;

/// Tokens kept free under the quota, for the estimate's error.
const kAzureQuotaReserve = 500;

/// Tokens estimated for [chars] characters of prompt, the same three
/// characters a token that [azureRateCappedMaxTokens] uses.
int azurePromptTokens(int chars) => (chars / 3).ceil();

/// The least output a tool-calling turn on a small quota gets. With less room
/// than this the conversation is shortened until [kAzureToolTurnRoom] fits.
/// The tools alone are some 38,000 characters, so there is not much to share.
const kAzureMinToolTurnTokens = 3000;
const kAzureToolTurnRoom = 5000;

/// Characters a token in a tool-calling conversation until the model's own
/// count says better: tool definitions and English run close to four.
const kAzureToolCharsPerToken = 3.5;

/// The ratio a turn of [chars] characters really had, a little on the safe
/// side, or [before] when the model didn't count.
double azureToolCharsPerToken(int chars, int tokens, double before) =>
    tokens <= 0 ? before : (chars / tokens * 0.97).clamp(2.5, 4.5);

/// What one tool-calling turn may ask of a deployment with [tokensPerMinute]:
/// its output [cap] (at most [most]) and the [tokens] it counts for. The whole
/// conversation goes along every turn, so the cap shrinks as that grows. Once
/// too little is left, [shortenTo] is how many characters of messages fit with
/// comfortable room for a reply, and [atMost] how many fit at all.
({int cap, int tokens, int? shortenTo, int atMost}) azureToolTurn(int tokensPerMinute,
    {required int most,
    required int messageChars,
    required int toolChars,
    double charsPerToken = kAzureToolCharsPerToken}) {
  final prompt = ((messageChars + toolChars) / charsPerToken).ceil();
  final room = tokensPerMinute - kAzureQuotaReserve - prompt;
  final cap = min(most, room);
  final least = min(most, kAzureMinToolTurnTokens);
  int charsBeside(int reply) => max(
      0,
      ((tokensPerMinute - kAzureQuotaReserve - reply) * charsPerToken)
              .floor() -
          toolChars);
  return (
    cap: cap,
    tokens: prompt + cap,
    shortenTo: room >= least ? null : charsBeside(kAzureToolTurnRoom),
    atMost: charsBeside(least),
  );
}

/// The `reasoning_effort` values an Azure deployment family is known to
/// accept, by a prefix of the deployment name in lower case. Kimi-K2.6 is
/// served by sglang behind Azure, which lists exactly these.
const kAzureReasoningEfforts = <String, List<String>>{
  'kimi': ['none', 'low', 'medium', 'high', 'max'],
};

/// Every effort name in order of how hard the model thinks.
const _effortLadder = [
  'none',
  'minimal',
  'low',
  'medium',
  'high',
  'xhigh',
  'max',
];

/// The values [deployment] accepts, or null when nothing is known.
List<String>? azureAcceptedEfforts(String deployment) {
  final name = deployment.toLowerCase();
  for (final e in kAzureReasoningEfforts.entries) {
    if (name.startsWith(e.key)) return e.value;
  }
  return null;
}

/// The value in [accepted] closest to [effort] on the effort ladder. A tie
/// goes up, so `xhigh` becomes `max` next to `high`/`max` and `minimal`
/// becomes `low` rather than turning reasoning off. An exact match always
/// wins; null when [accepted] holds nothing on the ladder.
String? nearestReasoningEffort(String effort, List<String> accepted) {
  final wanted = effort.toLowerCase();
  for (final a in accepted) {
    if (a.toLowerCase() == wanted) return a;
  }
  final at = _effortLadder.indexOf(wanted);
  if (at < 0) return null;
  String? best;
  var bestDistance = 1 << 30;
  var bestRank = -1;
  for (final a in accepted) {
    final rank = _effortLadder.indexOf(a.toLowerCase());
    if (rank < 0) continue;
    final distance = (rank - at).abs();
    if (distance < bestDistance ||
        (distance == bestDistance && rank > bestRank)) {
      best = a;
      bestDistance = distance;
      bestRank = rank;
    }
  }
  return best;
}

/// The `reasoning_effort` to send an Azure deployment for the dialog's
/// [effort], or null to leave the field out. [accepted] is what an earlier
/// refusal listed (empty: the field itself is refused); without it the
/// family's known values in [kAzureReasoningEfforts] apply, and a
/// deployment nobody knows gets [effort] unchanged.
String? azureReasoningEffort(String deployment, String? effort,
    {List<String>? accepted}) {
  if (effort == null || effort.isEmpty) return null;
  final values = accepted ?? azureAcceptedEfforts(deployment);
  if (values == null) return effort;
  return nearestReasoningEffort(effort, values);
}

final _effortField = RegExp(r'reasoning[_. ]effort', caseSensitive: false);
final _effortListStart = RegExp(
    r'input should be|supported values (are|include)|must be one of|'
    r'expected( one of)?|valid values (are)?|allowed values (are)?|'
    r'one of',
    caseSensitive: false);
final _effortFieldRefused = RegExp(
    r'extra_forbidden|extra inputs are not permitted|unrecognized|'
    r'unknown (field|parameter|argument)|not supported|unsupported|'
    r'not allowed|not permitted',
    caseSensitive: false);
final _quotedWord = RegExp(r'''\\?['"]([A-Za-z][A-Za-z_-]{0,19})\\?['"]''');

/// What an upstream's refusal of `reasoning_effort` says it accepts: the
/// listed values (`literal_error … Input should be 'none', 'low' … or
/// 'max'`, or OpenAI's `Supported values are: 'low', 'medium' and 'high'`),
/// an empty list when the field itself is refused, or null when [body]
/// isn't about the field at all.
List<String>? reasoningEffortChoicesFromError(String body) {
  final field = _effortField.firstMatch(body);
  if (field == null) return null;
  final start = _effortListStart.firstMatch(body.substring(field.start));
  if (start != null) {
    var segment = body.substring(field.start + start.end);
    final stop = RegExp(r'''\\?['"](input|ctx|url|loc|param)\\?['"]|\n''')
        .firstMatch(segment);
    if (stop != null) segment = segment.substring(0, stop.start);
    if (segment.length > 300) segment = segment.substring(0, 300);
    final values = <String>[];
    for (final m in _quotedWord.allMatches(segment)) {
      final v = m.group(1)!;
      if (!values.contains(v)) values.add(v);
    }
    if (values.isNotEmpty) return values;
  }
  return _effortFieldRefused.hasMatch(body) ? const [] : null;
}

/// Whether [status] is an upstream turning down the request itself (a
/// parameter or value it won't take) rather than failing to answer it.
/// Azure AI Foundry's serverless models report that as 422 `Invalid input`
/// where OpenAI-compatible servers send 400.
bool benchmarkRequestRefused(int status) => status == 400 || status == 422;

/// The `reasoning_effort` values to fall back to after an Azure refusal
/// with [status] and [body]: what the body lists ([reasoningEffortChoicesFromError]),
/// or, for a bare 422 `Invalid input` that names no field while an effort
/// was sent ([effortSent]), an empty list, so the retry leaves the field out
/// (Phi-4-mini-reasoning answers an effort it doesn't take that way). Null
/// when the refusal isn't about the effort.
List<String>? azureEffortFallback(int status, String body,
    {required bool effortSent}) {
  if (!benchmarkRequestRefused(status)) return null;
  final listed = reasoningEffortChoicesFromError(body);
  if (listed != null) return listed;
  if (status == 422 && effortSent) return const [];
  return null;
}

/// The effort a follow-up request runs at. Picking up half-written code
/// needs little thought, and every reasoning token comes out of the same
/// small output budget, so anything above `low` (and the model's default)
/// drops to `low`.
String azureContinuationEffort(String? effort) =>
    const ['none', 'minimal', 'low'].contains(effort) ? effort! : 'low';

/// The effort a follow-up runs at. Once a reply has thought its whole
/// budget away and had its planning handed back ([reasoningOff]), asking
/// again at `low` only plans again (Kimi-K2.6 does, on a 20k-a-minute
/// quota), so that handoff and every follow-up after it run with reasoning
/// off: the design is already settled in the notes they carry. Any other
/// follow-up runs at [azureContinuationEffort].
String azureFollowUpEffort(String? effort, {required bool reasoningOff}) =>
    reasoningOff ? 'none' : azureContinuationEffort(effort);

const _kEffortsLowToHigh = [
  'minimal',
  'low',
  'medium',
  'high',
  'xhigh',
  'max',
];

/// The effort an OpenRouter follow-up runs at, given the efforts the model
/// lists as [supported]. A model left at its default ([effort] null) is
/// asked for less too: SubQ Savant defaults to `high`, can't turn reasoning
/// off, and counts it against a 32,768-token output limit, so a follow-up at
/// its default only thinks that limit away again. Once a reply spent its
/// whole budget thinking ([thoughtAway]) it gets the least the model takes.
/// Null when nothing is known that would justify sending the field.
String? openRouterFollowUpEffort(String? effort, List<String> supported,
    {required bool thoughtAway}) {
  if (effort == 'none') return effort;
  final known = _kEffortsLowToHigh.where(supported.contains).toList();
  if (known.isEmpty) {
    return effort == null && !thoughtAway
        ? null
        : azureContinuationEffort(effort);
  }
  if (thoughtAway) return known.first;
  final wanted = azureContinuationEffort(effort);
  return known.contains(wanted) ? wanted : known.first;
}

/// The most characters of its own planning a model is ever handed back.
const kBenchmarkPlanningMaxChars = 240000;

/// How many characters of its own planning a model with a [contextTokens]
/// window can be handed back as they are, using at most half of what its
/// output cap ([maxTokens]) leaves. 0 when the window is unknown or too
/// small to carry more than the usual short notes.
int benchmarkPlanningChars(int? contextTokens, int maxTokens) {
  if (contextTokens == null) return 0;
  final chars =
      min(kBenchmarkPlanningMaxChars, (contextTokens - maxTokens) ~/ 2 * 3);
  return chars > kAzureHandoffNotesChars ? chars : 0;
}

/// [reasoning] added to the [planning] kept from earlier replies, cut to its
/// last [limit] characters.
String appendBenchmarkPlanning(String planning, String reasoning, int limit) {
  final joined = [planning.trim(), reasoning.trim()]
      .where((s) => s.isNotEmpty)
      .join('\n\n');
  return _tailFrom(joined, limit);
}

/// Whether the reply in [acc] stopped on the output limit with a page
/// begun but not closed, so a follow-up can finish it.
bool benchmarkNeedsContinuation(ChatStreamAccumulator acc) {
  if (acc.error != null || !benchmarkWasTruncated(acc)) return false;
  final page = extractBenchmarkHtml(acc.content);
  return page != null && !benchmarkHtmlComplete(page);
}

/// Whether the reply in [acc] stopped on the output limit before any page
/// began, with the budget spent reasoning: a model that thinks at length
/// whatever effort it is asked for (DeepSeek-V3.2-Speciale) does this on a
/// small quota's cap.
bool benchmarkThoughtWithoutPage(ChatStreamAccumulator acc) {
  if (acc.error != null || !benchmarkWasTruncated(acc)) return false;
  if (extractBenchmarkHtml(acc.content) != null) return false;
  return acc.reasoningChars > 0 || acc.content.trim().isEmpty;
}

/// The most handoffs one attempt sends: a model that plans again instead of
/// writing gets one more chance, then the attempt ends.
const kAzureMaxReasoningHandoffs = 2;

/// The most trailing characters of the model's own reasoning a handoff
/// carries back to it.
const kAzureHandoffNotesChars = 9000;

/// The longest summary of a model's earlier thinking a follow-up carries.
const kBenchmarkThoughtSummaryChars = 4000;

/// The most trailing reasoning characters sent to be summarized at once.
const kBenchmarkThoughtInputChars = 12000;

/// The output cap of the request that writes the summary.
const kBenchmarkThoughtSummaryTokens = 4000;

/// The message that asks a model to compact its own earlier thinking: the
/// summary it already has ([previous]) plus the end of the reasoning since
/// ([reasoning]), folded into one short set of notes. A follow-up request
/// carries those notes instead of the raw reasoning, so the design decisions
/// survive the output limit without spending the next budget on them.
String benchmarkThoughtSummaryPrompt(String previous, String reasoning,
    {int inputChars = kBenchmarkThoughtInputChars}) {
  final earlier = previous.trim().isEmpty
      ? ''
      : '''
Summary of your thinking before that:

<<<EARLIER SUMMARY
${previous.trim()}
EARLIER SUMMARY>>>
''';
  return '''You were writing a single-file HTML page for a benchmark and reached your output limit. Below is the end of your own reasoning so far.
$earlier
<<<YOUR REASONING
${_tailFrom(reasoning.trim(), inputChars)}
YOUR REASONING>>>

Compact this into a short summary (at most 250 words) that you can rely on to finish the page: the design decisions you settled on, the structure (main functions, objects, sections) and what you still meant to build. Use terse bullet points. Write no code, no greeting and no explanation; reply with only the summary.''';
}

/// The summary a model wrote for [benchmarkThoughtSummaryPrompt], with any
/// reasoning tags or code fence dropped and cut to
/// [kBenchmarkThoughtSummaryChars]; empty when nothing usable came back.
String cleanBenchmarkThoughtSummary(String reply) {
  var text = reply.replaceAll(
      RegExp(r'<think>[\s\S]*?</think>', caseSensitive: false), '');
  final thinkEnd = text.toLowerCase().lastIndexOf('</think>');
  if (thinkEnd >= 0) text = text.substring(thinkEnd + '</think>'.length);
  text = text
      .replaceAll(
          RegExp(r'^```[A-Za-z0-9_-]*[ \t]*\r?\n?', multiLine: true), '')
      .trim();
  if (text.length > kBenchmarkThoughtSummaryChars) {
    text = text.substring(0, kBenchmarkThoughtSummaryChars).trimRight();
  }
  return text;
}

/// The notes a follow-up carries when no summary could be written: the
/// earlier summary plus the end of the newer reasoning with its blank runs
/// squeezed out, together at most [kBenchmarkThoughtSummaryChars].
String compactBenchmarkThoughts(String previous, String reasoning) {
  final squeezed = reasoning
      .replaceAll(RegExp(r'[ \t]+'), ' ')
      .replaceAll(RegExp(r'\n\s*\n+'), '\n')
      .trim();
  final head = previous.trim();
  final room = max(0, kBenchmarkThoughtSummaryChars - head.length - 1);
  final tail = squeezed.length > room
      ? squeezed.substring(squeezed.length - room)
      : squeezed;
  return [head, tail].where((s) => s.isNotEmpty).join('\n').trim();
}

/// The extra instruction a follow-up carries on compact attempt [attempt]
/// (0 for the first chain), telling the model to finish shorter instead of
/// starting over, and to think less when [overthought].
String benchmarkContinueGuidance(int attempt, {bool overthought = false}) {
  final lines = <String>[
    if (attempt == 1)
      'You have already run out of output more than once: write the rest '
          'noticeably more compactly than before (reuse functions, loops '
          'and procedural structures; no comments).',
    if (attempt >= 2)
      'This is the last chance to finish: write only what is needed to '
          'complete the page, simplifying the remaining parts while keeping '
          'the core requirements.',
    if (overthought)
      'You spent most of your earlier budget thinking. Keep any planning '
          'brief and start writing code at once.',
  ];
  return lines.join(' ');
}

/// Plans the request after [reasoning], the end of a reply that thought its
/// whole budget away without starting the page. It carries the brief and
/// that reasoning back as notes and asks for the page straight away, so the
/// planning already paid for isn't done again. The notes shrink before the
/// output cap does, down to 1,500 characters; null when even then fewer
/// than [kAzureMinContinuationTokens] would fit.
///
/// With no [tokensPerMinute] (a run that only hit the model's own output
/// limit) nothing is fitted: the notes go as they are, capped at
/// [notesLimit], and the request asks for [maxTokens].
AzureContinuationPlan? planAzureReasoningHandoff({
  required String prompt,
  required String reasoning,
  int? tokensPerMinute,
  int maxTokens = 0,
  int notesLimit = kAzureHandoffNotesChars,
}) {
  final notes = reasoning.trim();
  var notesChars = min(notes.length, notesLimit);
  if (tokensPerMinute == null) {
    return AzureContinuationPlan(
      carried: '',
      prompt: azureReasoningHandoffPrompt(prompt, _tailFrom(notes, notesChars)),
      maxTokens: maxTokens,
      tailChars: notesChars,
      handoff: true,
      prefill: kBenchmarkPagePrefill,
    );
  }
  for (;;) {
    final message =
        azureReasoningHandoffPrompt(prompt, _tailFrom(notes, notesChars));
    final room = tokensPerMinute -
        kAzureQuotaReserve -
        azurePromptTokens(message.length + kBenchmarkPagePrefill.length);
    if (room >= kAzureMinContinuationTokens) {
      return AzureContinuationPlan(
        carried: '',
        prompt: message,
        maxTokens: room,
        tailChars: min(notes.length, notesChars),
        handoff: true,
        prefill: kBenchmarkPagePrefill,
      );
    }
    if (notesChars <= 1500) return null;
    notesChars =
        max(1500, notesChars - (kAzureMinContinuationTokens - room) * 3);
  }
}

/// The message after a reply that only planned: the brief, the end of that
/// planning as notes, and the instruction to write the page now.
String azureReasoningHandoffPrompt(String prompt, String notes) {
  final carried = notes.isEmpty
      ? ''
      : '''
The end of your planning is between the markers below. Treat it as settled design notes:

<<<YOUR NOTES
$notes
YOUR NOTES>>>
''';
  return '''$prompt

---
Your previous reply spent its whole output budget planning and never started the page. The planning is done.
$carried
Do not plan, think out loud or explain again. Start your reply immediately with <!DOCTYPE html> and write the complete page, keeping it compact enough to finish, ending with </html>.''';
}

/// One follow-up request: the text already kept ([carried], the written
/// reply cut back to its last whole line), the message that asks for the
/// rest, and the output cap that keeps message plus cap inside the quota.
class AzureContinuationPlan {
  const AzureContinuationPlan({
    required this.carried,
    required this.prompt,
    required this.maxTokens,
    required this.tailChars,
    this.handoff = false,
    this.prefill = '',
  });

  final String carried;
  final String prompt;
  final int maxTokens;
  final int tailChars;

  /// Whether this request hands a reply's planning back
  /// ([planAzureReasoningHandoff]) rather than continuing a written page.
  final bool handoff;

  /// The start of the model's own reply, sent as an assistant message it
  /// continues ([kBenchmarkPagePrefill]); empty for none.
  final String prefill;

  /// What Azure counts against the minute for this request.
  int get quotaTokens =>
      azurePromptTokens(prompt.length + prefill.length) + maxTokens;
}

/// The reply a handoff starts for the model. A model that thinks whatever
/// effort it is asked for (DeepSeek-V3.2-Speciale has no way to turn
/// reasoning off) spends every request's whole cap planning, and Azure
/// counts that cap against the minute before a single token is written, so
/// no amount of pacing gives one reply more room. Starting the reply as the
/// page instead puts the model past its thinking: the chat template closes
/// the think block of an assistant turn it is handed, and the model carries
/// on writing code. A backend that ignores the prefill simply answers anew.
const kBenchmarkPagePrefill = '<!DOCTYPE html>\n';

/// Joins a handoff's raw reply ([piece]) onto its [prefill]. A reply that
/// continued the prefilled page (it opens on a tag other than the doctype)
/// gets the prefill put back in front; one that started the page itself, or
/// a backend that ignored the prefill, is kept as it came, with reasoning
/// and any code-fence preamble dropped.
BenchmarkStitch stitchBenchmarkHandoff(String prefill, String piece) {
  final clean = _cleanPiece(piece);
  final lead = clean.trimLeft();
  final continued = prefill.isNotEmpty &&
      lead.startsWith('<') &&
      !RegExp(r'^<!doctype', caseSensitive: false).hasMatch(lead);
  final text = continued ? prefill + lead : clean;
  return (text: text, added: text.length, restarted: false);
}

/// Plans the follow-up to [written], the reply so far, for a run whose
/// brief is [prompt] on a deployment allowed [tokensPerMinute]. The tail
/// it carries shrinks before the output cap does, down to 2,000
/// characters; null when even then fewer than [kAzureMinContinuationTokens]
/// would fit.
///
/// A last line cut off mid-way (up to 400 characters) is dropped, so the
/// model starts on a fresh line, which it does far more reliably than
/// finishing a half-written token.
///
/// [notes] is the compacted summary of the model's earlier thinking and
/// [guidance] any extra instruction ([benchmarkContinueGuidance]). With no
/// [tokensPerMinute] (a run that only hit the model's own output limit)
/// nothing is fitted: the tail is [kAzureContinuationTailChars] at most and
/// the request asks for [maxTokens].
AzureContinuationPlan? planAzureContinuation({
  required String prompt,
  required String written,
  int? tokensPerMinute,
  int maxTokens = 0,
  String notes = '',
  String guidance = '',
}) {
  var carried = written;
  final lastBreak = written.lastIndexOf('\n');
  if (lastBreak >= 0 && written.length - lastBreak - 1 <= 400) {
    carried = written.substring(0, lastBreak + 1);
  }
  final midLine = carried.isNotEmpty && !carried.endsWith('\n');
  var tailChars = min(carried.length, kAzureContinuationTailChars);
  for (;;) {
    final tail = _tailFrom(carried, tailChars);
    final outline = benchmarkWrittenOutline(
        carried.substring(0, carried.length - tail.length));
    final message = azureContinuationPrompt(prompt, tail,
        outline: outline, midLine: midLine, notes: notes, guidance: guidance);
    if (tokensPerMinute == null) {
      return AzureContinuationPlan(
        carried: carried,
        prompt: message,
        maxTokens: maxTokens,
        tailChars: tail.length,
      );
    }
    final room = tokensPerMinute -
        kAzureQuotaReserve -
        azurePromptTokens(message.length);
    if (room >= kAzureMinContinuationTokens) {
      return AzureContinuationPlan(
        carried: carried,
        prompt: message,
        maxTokens: room,
        tailChars: tail.length,
      );
    }
    if (tailChars <= 2000) return null;
    tailChars = max(2000, tailChars - (kAzureMinContinuationTokens - room) * 3);
  }
}

/// The last [chars] characters of [text], moved forward to the next line
/// start when one is close, so the excerpt doesn't open mid-line.
String _tailFrom(String text, int chars) {
  if (chars >= text.length) return text;
  var start = text.length - chars;
  final nextLine = text.indexOf('\n', start);
  if (nextLine >= 0 && nextLine - start < 300 && nextLine + 1 < text.length) {
    start = nextLine + 1;
  }
  return text.substring(start);
}

/// The message asking for the rest of a page: the original brief, then
/// the names already defined before the excerpt ([outline]), then the
/// excerpt itself ([tail], the end of what was written).
String azureContinuationPrompt(String prompt, String tail,
    {String outline = '',
    bool midLine = false,
    String notes = '',
    String guidance = ''}) {
  final names = outline.isEmpty
      ? ''
      : '\nAlready defined earlier in the page (reuse them, never redefine '
          'them): $outline\n';
  final plan = notes.trim().isEmpty
      ? ''
      : '''

A summary of your earlier thinking is between the markers below. Follow it rather than planning again:

<<<YOUR PLAN
${notes.trim()}
YOUR PLAN>>>
''';
  final where = midLine
      ? 'starting with the very next character (its last line was cut off '
          'part-way)'
      : 'starting with the next line';
  final extra = guidance.trim().isEmpty ? '' : ' ${guidance.trim()}';
  return '''$prompt

---
Your previous reply reached its output limit before the page was finished. This request continues that same reply; everything you wrote is kept.
$names$plan
The end of what you wrote so far is between the markers below (its last ${tail.length} characters):

<<<WRITTEN SO FAR
$tail
WRITTEN SO FAR>>>

Continue the page from exactly where it stops, $where. Do not repeat anything above, do not start the page over, and add no code fence, greeting or explanation: reply with only the remaining code, ending with </html>.$extra''';
}

/// The top-level names and element ids declared in [written],
/// comma-separated and at most [maxChars] long, so a follow-up that sees
/// only the tail still knows what exists. Functions and classes come
/// first, then ids, then constants and variables, so the ones most likely
/// to be called survive the cut.
String benchmarkWrittenOutline(String written, {int maxChars = 1200}) {
  final names = <String>[];
  void add(String name) {
    if (!names.contains(name)) names.add(name);
  }

  for (final m in RegExp(
          r'^[ \t]{0,4}(?:async\s+)?(?:function\s*\*?\s*|class\s+)([A-Za-z_$][\w$]*)',
          multiLine: true)
      .allMatches(written)) {
    add(m.group(1)!);
  }
  for (final m
      in RegExp(r'''\bid=["']([\w-]{1,40})["']''').allMatches(written)) {
    add('#${m.group(1)}');
  }
  for (final m in RegExp(r'^[ \t]{0,4}(?:const|let|var)\s+([A-Za-z_$][\w$]*)',
          multiLine: true)
      .allMatches(written)) {
    add(m.group(1)!);
  }
  final out = StringBuffer();
  for (final n in names) {
    if (out.length + n.length + 2 > maxChars) break;
    if (out.isNotEmpty) out.write(', ');
    out.write(n);
  }
  return out.toString();
}

/// The result of joining a follow-up's reply onto the text before it.
typedef BenchmarkStitch = ({String text, int added, bool restarted});

/// Joins [piece], a follow-up's raw reply, onto [before], the text kept so
/// far. Reasoning left in the reply and a leading code fence (with any
/// short preamble before it) are dropped; where the reply repeats the end
/// of [before], exactly or re-indented line by line, the repeat is cut.
/// A reply that starts the page over is only used when it is a whole page
/// by itself; otherwise [before] stays and the chain stops.
BenchmarkStitch stitchBenchmarkContinuation(String before, String piece) {
  final clean = _cleanPiece(piece);
  final head = clean.length > 500 ? clean.substring(0, 500) : clean;
  if (RegExp(r'<!doctype html|<html[\s>]', caseSensitive: false)
          .hasMatch(head) &&
      extractBenchmarkHtml(before) != null) {
    final page = extractBenchmarkHtml(clean);
    if (page != null && benchmarkHtmlComplete(page)) {
      return (
        text: clean,
        added: clean.length - before.length,
        restarted: true
      );
    }
    return (text: before, added: 0, restarted: true);
  }
  final exact = _exactOverlap(before, clean);
  if (exact > 0) {
    final text = before + clean.substring(exact);
    return (text: text, added: text.length - before.length, restarted: false);
  }
  final cut = _lineOverlapStart(before, clean);
  final text = cut == null ? before + clean : before.substring(0, cut) + clean;
  return (text: text, added: text.length - before.length, restarted: false);
}

String _cleanPiece(String piece) {
  var text = piece.replaceAll(
      RegExp(r'<think>[\s\S]*?</think>', caseSensitive: false), '');
  final thinkEnd = text.toLowerCase().lastIndexOf('</think>');
  if (thinkEnd >= 0) text = text.substring(thinkEnd + '</think>'.length);
  final fence = RegExp(r'```[A-Za-z0-9_-]*[ \t]*\r?\n').firstMatch(text);
  if (fence != null && fence.start <= 300) {
    final lead = text.substring(0, fence.start);
    if (!RegExp(r'[;{}<>=()]').hasMatch(lead)) {
      text = text.substring(fence.end);
    }
  }
  return text;
}

/// Overlaps shorter than this many non-blank characters are taken to be
/// code that really does repeat (`}` after `}`), not a repeat of the tail.
const _minOverlapChars = 40;

int _nonBlank(String s) => s.replaceAll(RegExp(r'\s'), '').length;

/// The length of the longest start of [piece] that [before] ends with,
/// when it is long enough to be a repeat; 0 otherwise.
int _exactOverlap(String before, String piece) {
  final most = min(min(before.length, piece.length), 4000);
  for (var k = most; k > 0; k--) {
    final offset = before.length - k;
    var same = true;
    for (var i = 0; i < k; i++) {
      if (before.codeUnitAt(offset + i) != piece.codeUnitAt(i)) {
        same = false;
        break;
      }
    }
    if (same) {
      return _nonBlank(piece.substring(0, k)) >= _minOverlapChars ? k : 0;
    }
  }
  return 0;
}

/// Where in [before] the reply [piece] starts repeating it line by line
/// (ignoring indentation), as an index to cut [before] at; null when it
/// doesn't. The last line of [before] may be a cut-off start of the
/// piece's line.
int? _lineOverlapStart(String before, String piece) {
  final pieceLines = piece.split('\n');
  final first = pieceLines.indexWhere((l) => l.trim().isNotEmpty);
  if (first < 0 || pieceLines[first].trim().length < 16) return null;
  final anchor = pieceLines[first].trim();
  final window =
      before.length > 6000 ? before.substring(before.length - 6000) : before;
  final windowStart = before.length - window.length;
  final lines = window.split('\n');
  if (lines.isNotEmpty && lines.last.isEmpty) lines.removeLast();
  for (var i = lines.length - 1; i >= 0; i--) {
    if (lines[i].trim() != anchor) continue;
    var p = first;
    var matched = 0;
    var ok = true;
    for (var j = i; j < lines.length; j++) {
      while (p < pieceLines.length && pieceLines[p].trim().isEmpty) {
        p++;
      }
      final mine = lines[j].trim();
      if (mine.isEmpty) continue;
      if (p >= pieceLines.length) {
        ok = false;
        break;
      }
      final theirs = pieceLines[p].trim();
      final last = j == lines.length - 1;
      if (mine != theirs && !(last && theirs.startsWith(mine))) {
        ok = false;
        break;
      }
      matched += mine.length;
      p++;
    }
    if (!ok || matched < _minOverlapChars) continue;
    var offset = 0;
    for (var j = 0; j < i; j++) {
      offset += lines[j].length + 1;
    }
    return windowStart + offset;
  }
  return null;
}

/// A [ChatStreamAccumulator] whose reply is the text kept from earlier
/// pieces of a continued run plus the piece streaming now, so every reader
/// of [content] (progress, the saved reply, validation) sees the whole
/// page. [reset] starts only the current piece over.
class ContinuedStreamAccumulator extends ChatStreamAccumulator {
  String _carried = '';

  /// Every finished piece's raw reply, once a run has more than one.
  final List<String> pieces = [];

  String get carried => _carried;
  int get carriedChars => _carried.length;

  /// The piece streaming now, as the upstream sent it.
  String get pieceContent => super.content;

  @override
  String get content => _carried + super.content;

  @override
  int get contentChars => _carried.length + super.contentChars;

  /// Makes [text] the kept reply and empties the current piece. The piece's
  /// finish reason, usage and errors stay until the next [reset].
  void carry(String text) {
    _carried = text;
    final finish = finishReason, nativeFinish = nativeFinishReason;
    final kept = usage, wasDone = done;
    final err = error, code = errorCode, status = providerStatus;
    final limit = rateLimit, reasoning = reasoningChars;
    final thoughts = this.reasoning;
    reset();
    this.reasoning = thoughts;
    finishReason = finish;
    nativeFinishReason = nativeFinish;
    usage = kept;
    done = wasDone;
    error = err;
    errorCode = code;
    providerStatus = status;
    rateLimit = limit;
    reasoningChars = reasoning;
  }

  /// Drops everything, earlier pieces included, for a fresh attempt.
  void restartChain() {
    _carried = '';
    pieces.clear();
    reset();
  }
}

/// Runs [request] and, while its reply stops on the output limit with the
/// page still open, sends follow-ups planned by [plan] and stitches each
/// onto [acc]. [beforeContinue] runs before each follow-up (record the
/// finished piece's usage, point the next request at the plan) and may
/// return false to stop. A follow-up that fails or errors leaves [acc] as
/// it was before it, truncated, and is reported to [onFailed]. Returns the
/// last successful result.
///
/// When a reply instead thought its whole budget away before any page
/// began, [handoff] (if given) plans a request from the end of that
/// reasoning, at most [kAzureMaxReasoningHandoffs] times an attempt.
///
/// [resume] starts the attempt from a follow-up instead of a fresh request:
/// a compact retry that keeps the page an earlier attempt already wrote
/// (or, with nothing carried, hands its compacted planning back). It counts
/// as the first continuation.
///
/// A follow-up that adds less than [kAzureMinContinuationProgress]
/// characters, or starts the page over, is a stall; [maxStalls] of them in
/// a row end the chain.
Future<T> runBenchmarkContinuations<T>(
  ContinuedStreamAccumulator acc,
  Future<T> Function() request, {
  required bool Function(T result) succeeded,
  required bool Function() canContinue,
  required FutureOr<AzureContinuationPlan?> Function(String written) plan,
  required Future<bool> Function(AzureContinuationPlan plan, int number)
      beforeContinue,
  FutureOr<AzureContinuationPlan?> Function(String reasoning)? handoff,
  void Function(T result, int number)? onFailed,
  AzureContinuationPlan? resume,
  int maxContinuations = kBenchmarkMaxContinuations,
  int maxStalls = 1,
}) async {
  var first = 1;
  var handoffs = 0;
  var stalls = 0;
  bool stalled(BenchmarkStitch stitched) {
    if (stitched.restarted ||
        stitched.added < kAzureMinContinuationProgress &&
            benchmarkNeedsContinuation(acc)) {
      stalls++;
      return stalls >= maxStalls;
    }
    stalls = 0;
    return false;
  }

  late T result;
  if (resume != null && await beforeContinue(resume, 1)) {
    acc
      ..reset()
      ..carry(resume.carried);
    result = await request();
    acc.pieces.add(acc.pieceContent);
    if (!succeeded(result) || acc.error != null) return result;
    final stitched = _stitchPiece(resume, acc.pieceContent);
    acc.carry(stitched.text);
    if (stalled(stitched)) return result;
    first = 2;
    if (resume.handoff) handoffs = 1;
  } else {
    result = await request();
  }
  var reasoning = acc.reasoning;
  for (var n = first; n <= maxContinuations; n++) {
    if (!succeeded(result) || !canContinue()) break;
    AzureContinuationPlan? next;
    if (benchmarkNeedsContinuation(acc)) {
      next = await plan(acc.content);
    } else if (handoff != null &&
        handoffs < kAzureMaxReasoningHandoffs &&
        benchmarkThoughtWithoutPage(acc)) {
      next = await handoff(reasoning);
      if (next != null) handoffs++;
    } else {
      break;
    }
    if (next == null) break;
    if (acc.pieces.isEmpty) acc.pieces.add(acc.pieceContent);
    if (!await beforeContinue(next, n) || !canContinue()) break;
    final previous = (
      finish: acc.finishReason,
      native: acc.nativeFinishReason,
      done: acc.done,
      reasoning: acc.reasoningChars,
    );
    final written = acc.content;
    acc
      ..reset()
      ..carry(next.carried);
    final attempt = await request();
    acc.pieces.add(acc.pieceContent);
    if (acc.reasoning.isNotEmpty) reasoning = acc.reasoning;
    if (!succeeded(attempt) || acc.error != null) {
      onFailed?.call(attempt, n);
      final usage = acc.usage;
      acc
        ..reset()
        ..carry(written)
        ..finishReason = previous.finish
        ..nativeFinishReason = previous.native
        ..done = previous.done
        ..reasoningChars = previous.reasoning
        ..usage = usage;
      break;
    }
    result = attempt;
    final stitched = _stitchPiece(next, acc.pieceContent);
    acc.carry(stitched.text);
    if (stalled(stitched)) break;
  }
  return result;
}

BenchmarkStitch _stitchPiece(AzureContinuationPlan plan, String piece) =>
    plan.handoff
        ? stitchBenchmarkHandoff(plan.prefill, piece)
        : stitchBenchmarkContinuation(plan.carried, piece);

/// The tokens one deployment's requests counted against its per-minute
/// quota recently. Azure charges a request's prompt plus its whole output
/// cap the moment it arrives, so [waitFor] says how long a new request
/// must wait for the minute to have room. [window] carries two seconds of
/// slack over the minute for clock and counting drift.
class AzureTokenWindow {
  AzureTokenWindow(this.tokensPerMinute,
      {this.window = const Duration(seconds: 62)});

  final int tokensPerMinute;
  final Duration window;
  final List<AzureQuotaCharge> _charges = [];

  void _prune(DateTime now) =>
      _charges.removeWhere((c) => !now.isBefore(c.at.add(window)));

  /// Tokens counted in the window ending at [now].
  int used(DateTime now) {
    _prune(now);
    return _charges.fold(0, (sum, c) => sum + c.tokens);
  }

  /// How long until [tokens] more fit; zero when they fit now. A request
  /// bigger than the whole quota waits for an empty window, then goes.
  Duration waitFor(int tokens, DateTime now) {
    _prune(now);
    var total = _charges.fold(0, (sum, c) => sum + c.tokens);
    if (total + tokens <= tokensPerMinute || _charges.isEmpty) {
      return Duration.zero;
    }
    for (final c in _charges) {
      total -= c.tokens;
      if (total + tokens <= tokensPerMinute || total == 0) {
        return c.at.add(window).difference(now);
      }
    }
    return Duration.zero;
  }

  /// Counts [tokens] sent at [at]; raise the charge's tokens once the real
  /// prompt size is known.
  AzureQuotaCharge charge(int tokens, DateTime at) {
    final c = AzureQuotaCharge(at, tokens);
    _charges.add(c);
    return c;
  }
}

/// One request's share of an [AzureTokenWindow].
class AzureQuotaCharge {
  AzureQuotaCharge(this.at, this.tokens);
  final DateTime at;
  int tokens;
}

final _azureWindows = <String, AzureTokenWindow>{};

/// The shared window for [deployment], or null when it has no small quota.
AzureTokenWindow? azureTokenWindow(String deployment) {
  final key = deployment.toLowerCase();
  final tpm = kAzureDeploymentTokensPerMinute[key];
  if (tpm == null) return null;
  return _azureWindows.putIfAbsent(key, () => AzureTokenWindow(tpm));
}
