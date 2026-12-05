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
const kAzureMaxContinuations = 5;

/// A follow-up that adds less than this many characters made no progress
/// (it thought its budget away, or repeated itself), so the chain stops.
const kAzureMinContinuationProgress = 200;

/// The most trailing characters of the written page a follow-up carries.
const kAzureContinuationTailChars = 12000;

/// A follow-up is only worth sending when it may write at least this much.
const kAzureMinContinuationTokens = 3000;

/// Tokens kept free under the quota, for the estimate's error.
const kAzureQuotaReserve = 500;

/// Tokens estimated for [chars] characters of prompt, the same three
/// characters a token that [azureRateCappedMaxTokens] uses.
int azurePromptTokens(int chars) => (chars / 3).ceil();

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

final _effortField =
    RegExp(r'reasoning[_. ]effort', caseSensitive: false);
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

/// The effort a follow-up request runs at. Picking up half-written code
/// needs little thought, and every reasoning token comes out of the same
/// small output budget, so anything above `low` (and the model's default)
/// drops to `low`.
String azureContinuationEffort(String? effort) =>
    const ['none', 'minimal', 'low'].contains(effort) ? effort! : 'low';

/// Whether the reply in [acc] stopped on the output limit with a page
/// begun but not closed, so a follow-up can finish it.
bool benchmarkNeedsContinuation(ChatStreamAccumulator acc) {
  if (acc.error != null || !benchmarkWasTruncated(acc)) return false;
  final page = extractBenchmarkHtml(acc.content);
  return page != null && !benchmarkHtmlComplete(page);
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
  });

  final String carried;
  final String prompt;
  final int maxTokens;
  final int tailChars;

  /// What Azure counts against the minute for this request.
  int get quotaTokens => azurePromptTokens(prompt.length) + maxTokens;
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
AzureContinuationPlan? planAzureContinuation({
  required String prompt,
  required String written,
  required int tokensPerMinute,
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
        outline: outline, midLine: midLine);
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
    {String outline = '', bool midLine = false}) {
  final names = outline.isEmpty
      ? ''
      : '\nAlready defined earlier in the page (reuse them, never redefine '
          'them): $outline\n';
  final where = midLine
      ? 'starting with the very next character (its last line was cut off '
          'part-way)'
      : 'starting with the next line';
  return '''$prompt

---
Your previous reply reached its output limit before the page was finished. This request continues that same reply; everything you wrote is kept.
$names
The end of what you wrote so far is between the markers below (its last ${tail.length} characters):

<<<WRITTEN SO FAR
$tail
WRITTEN SO FAR>>>

Continue the page from exactly where it stops, $where. Do not repeat anything above, do not start the page over, and add no code fence, greeting or explanation: reply with only the remaining code, ending with </html>.''';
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
  for (final m in RegExp(r'''\bid=["']([\w-]{1,40})["']''').allMatches(written)) {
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
      return (text: clean, added: clean.length - before.length, restarted: true);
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
  final window = before.length > 6000
      ? before.substring(before.length - 6000)
      : before;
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
    reset();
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
Future<T> runBenchmarkContinuations<T>(
  ContinuedStreamAccumulator acc,
  Future<T> Function() request, {
  required bool Function(T result) succeeded,
  required bool Function() canContinue,
  required AzureContinuationPlan? Function(String written) plan,
  required Future<bool> Function(AzureContinuationPlan plan, int number)
      beforeContinue,
  void Function(T result, int number)? onFailed,
  int maxContinuations = kAzureMaxContinuations,
}) async {
  var result = await request();
  for (var n = 1; n <= maxContinuations; n++) {
    if (!succeeded(result) ||
        !canContinue() ||
        !benchmarkNeedsContinuation(acc)) {
      break;
    }
    final next = plan(acc.content);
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
    final stitched = stitchBenchmarkContinuation(next.carried, acc.pieceContent);
    acc.carry(stitched.text);
    if (stitched.restarted ||
        stitched.added < kAzureMinContinuationProgress &&
            benchmarkNeedsContinuation(acc)) {
      break;
    }
  }
  return result;
}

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
