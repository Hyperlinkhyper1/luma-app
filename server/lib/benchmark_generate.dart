import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'agent_jobs.dart';
import 'ai_mode_routing.dart';
import 'ai_usage_store.dart';
import 'azure_foundry_models.dart';
import 'benchmark_tasks.dart';
import 'asset_models.dart';
import 'document_benchmarks.dart';
import 'free_models.dart';
import 'airline_game.dart';
import 'robot_battles.dart';
import 'weapon_skin_scene.dart';

/// How many compact retries an automatically sized run makes.
const kBenchmarkMaxCompactAttempts = 2;

/// How many times a streamed run starts over after a content filter cut its
/// reply off.
const kBenchmarkMaxFilterRetries = 2;

/// Retries an automatically sized generation after an output limit or a
/// validation failure in a page whose generation ended with `stop`, at most
/// [maxAttempts] times. The caller records each attempt and resets [acc]
/// in [beforeRetry].
Future<T> retryBenchmarkCompacted<T>(
  ChatStreamAccumulator acc,
  Future<T> Function() request, {
  required String kind,
  required int Function() attempt,
  required bool autoCompact,
  required bool Function() canRetry,
  required bool Function(T) isSuccess,
  required Future<bool> Function(BenchmarkGenerationResult failure) beforeRetry,
  int maxAttempts = kBenchmarkMaxCompactAttempts,
}) async {
  while (true) {
    final result = await request();
    if (!autoCompact ||
        attempt() >= maxAttempts ||
        !canRetry() ||
        !isSuccess(result)) {
      return result;
    }
    final failure = benchmarkCompactRetryFailure(acc, kind: kind);
    if (failure == null || !await beforeRetry(failure) || !canRetry()) {
      return result;
    }
  }
}

/// How long to wait before each automatic restart of a run whose upstream
/// failed on its own end; its length is the number of restarts.
const kBenchmarkRetryBackoff = [Duration(seconds: 20), Duration(seconds: 60)];

/// The waits used instead when the upstream answered 429 without saying how
/// long to wait: free endpoints rate-limit for minutes, not seconds, so the
/// regular backoff only spends the restart on another 429.
const kBenchmarkRateLimitBackoff = [Duration(minutes: 2), Duration(minutes: 5)];

/// A longer upstream cooldown ends the run with its rate-limit error.
const kBenchmarkMaxRetryWait = Duration(minutes: 10);

class BenchmarkRateLimit {
  const BenchmarkRateLimit({
    this.retryAfter,
    this.reset,
    this.dailyQuotaExhausted = false,
  });

  factory BenchmarkRateLimit.fromError(Object? error,
      {String? retryAfter, String? reset}) {
    final metadata = error is Map ? error['metadata'] : null;
    final headers = metadata is Map ? metadata['headers'] : null;
    String? header(String name) {
      if (headers is! Map) return null;
      for (final entry in headers.entries) {
        if (entry.key.toString().toLowerCase() == name) {
          return entry.value?.toString();
        }
      }
      return null;
    }

    return BenchmarkRateLimit(
      retryAfter: retryAfter ?? header(HttpHeaders.retryAfterHeader),
      reset: reset ?? header('x-ratelimit-reset'),
      dailyQuotaExhausted: metadata is Map &&
          metadata['limit_source'] == 'openrouter_free_tier_daily',
    );
  }

  factory BenchmarkRateLimit.fromResponse(String body, HttpHeaders headers) {
    Object? error;
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map) error = decoded['error'];
    } on FormatException {
      // Some providers return plain text. The response headers still apply.
    }
    return BenchmarkRateLimit.fromError(error,
        retryAfter: headers.value(HttpHeaders.retryAfterHeader),
        reset: headers.value('x-ratelimit-reset'));
  }

  final String? retryAfter;
  final String? reset;
  final bool dailyQuotaExhausted;
}

/// How long to wait before restart [attempt] (0-based) of a run whose last
/// request failed. A rate limit uses Retry-After, the OpenRouter reset time,
/// or the fallback delay. Null means the run should end with the error.
Duration? benchmarkRetryWait({
  required int attempt,
  required Duration planned,
  required bool rateLimited,
  BenchmarkRateLimit? rateLimit,
  DateTime? now,
}) {
  if (!rateLimited) return planned;
  if (rateLimit?.dailyQuotaExhausted ?? false) return null;
  final time = now ?? DateTime.now();
  Duration? asked;
  final value = rateLimit?.retryAfter?.trim();
  if (value != null && value.isNotEmpty) {
    final seconds = int.tryParse(value);
    if (seconds != null) {
      if (seconds > kBenchmarkMaxRetryWait.inSeconds) return null;
      asked =
          Duration(seconds: seconds.clamp(0, kBenchmarkMaxRetryWait.inSeconds));
    } else {
      try {
        asked = HttpDate.parse(value).difference(time);
      } on HttpException {
        // Try the reset time when Retry-After is malformed.
      }
    }
  }
  final reset = int.tryParse(rateLimit?.reset?.trim() ?? '');
  if (asked == null && reset != null && reset > 0) {
    final ms = reset - time.millisecondsSinceEpoch;
    if (ms > kBenchmarkMaxRetryWait.inMilliseconds) return null;
    asked = Duration(
        milliseconds: ms.clamp(0, kBenchmarkMaxRetryWait.inMilliseconds));
  }
  if (asked == null) {
    return kBenchmarkRateLimitBackoff[
        attempt.clamp(0, kBenchmarkRateLimitBackoff.length - 1)];
  }
  if (asked > kBenchmarkMaxRetryWait) return null;
  const minimum = Duration(seconds: 1);
  return asked < minimum ? minimum : asked;
}

/// The result of a streamed run that ended in a timeout. [total] is the
/// run's overall deadline, otherwise the upstream sent nothing for [idle].
/// Neither is the model's fault, so neither is a MODEL_ERROR; [failures]
/// are the upstream failures that made the run start over first.
({String status, String reason}) benchmarkTimeoutResult({
  required bool total,
  required Duration idle,
  required Duration limit,
  List<String> failures = const [],
}) {
  final history = failures.isEmpty
      ? ''
      : ' after ${failures.length} restart${failures.length == 1 ? '' : 's'} '
          '(${failures.join('; ')})';
  return total
      ? (
          status: 'TIMED_OUT',
          reason: 'The run passed its ${limit.inMinutes}-minute limit before '
              'the page was finished$history.'
        )
      : (
          status: 'PROVIDER_ERROR',
          reason: 'The upstream sent nothing for ${idle.inMinutes} '
              'minutes$history.'
        );
}

/// The message of the [TimeoutException] a run throws once it passes its
/// overall deadline. Unlike an idle timeout, it is never retried.
const kBenchmarkTotalTimeout = 'total';

const _transientStatuses = {
  408,
  429,
  500,
  502,
  503,
  504,
  520,
  521,
  522,
  523,
  524,
  529
};
const _permanentStatuses = {400, 401, 402, 403, 404, 405, 413, 422};
final _transientMessage = RegExp(
    r'time ?out|timed out|server error|try again|temporarily|overloaded|'
    r'unavailable|bad gateway|gateway|internal error|connection (reset|closed|error)',
    caseSensitive: false);

/// Whether a provider failure is the upstream's own trouble (overloaded,
/// timed out, a 5xx) rather than anything about the request, so the same
/// request is worth sending again.
bool benchmarkFailureIsTransient({int? httpStatus, String? error}) {
  if (httpStatus != null && _permanentStatuses.contains(httpStatus)) {
    return false;
  }
  if (httpStatus != null && _transientStatuses.contains(httpStatus)) {
    return true;
  }
  return error != null && _transientMessage.hasMatch(error);
}

/// Whether [acc] holds an error the upstream reported mid-stream that is
/// worth retrying.
bool benchmarkStreamFailedTransiently(ChatStreamAccumulator acc) =>
    acc.error != null &&
    benchmarkFailureIsTransient(
        httpStatus: acc.errorCode ?? acc.providerStatus, error: acc.error);

/// Restarts a request whose upstream failed on its own end: a dropped
/// connection, an idle timeout, or a 5xx/timeout error (in the response or
/// mid-stream). Each restart starts over, never joining two generated pages,
/// and waits out [backoff] first. [waitFor] may override a delay or return
/// null to give up. Request errors and completed model
/// responses are never retried. [failedTransiently] says whether a returned
/// result (an HTTP error status, say) is such a failure.
Future<T> retryBenchmarkStream<T>(
  ChatStreamAccumulator acc,
  Future<T> Function() request, {
  required bool Function() canRetry,
  required Future<void> Function() beforeRetry,
  bool Function(T result)? failedTransiently,
  void Function(int retry, Duration wait)? onRetry,
  Duration? Function(int attempt, Duration planned)? waitFor,
  List<Duration> backoff = kBenchmarkRetryBackoff,
}) async {
  bool interrupted() =>
      !acc.done &&
      (acc.error == null
          ? acc.finishReason == null ||
              acc.finishReason!.toLowerCase() == 'error'
          : benchmarkStreamFailedTransiently(acc));

  for (var attempt = 0;; attempt++) {
    Object? thrown;
    StackTrace? trace;
    late T result;
    try {
      result = await request();
      if (!(failedTransiently?.call(result) ?? false) &&
          !benchmarkStreamFailedTransiently(acc) &&
          !benchmarkEndedInProviderError(acc)) {
        return result;
      }
    } on IOException catch (e, s) {
      if (!interrupted()) rethrow;
      thrown = e;
      trace = s;
    } on TimeoutException catch (e, s) {
      if (e.message == kBenchmarkTotalTimeout || !interrupted()) rethrow;
      thrown = e;
      trace = s;
    }
    T giveUp() {
      if (thrown != null) Error.throwWithStackTrace(thrown, trace!);
      return result;
    }

    if (attempt >= backoff.length || !canRetry()) return giveUp();
    final planned = backoff[attempt];
    final wait = waitFor == null ? planned : waitFor(attempt, planned);
    if (wait == null) return giveUp();
    onRetry?.call(attempt + 1, wait);
    final until = DateTime.now().add(wait);
    while (canRetry() && DateTime.now().isBefore(until)) {
      final left = until.difference(DateTime.now());
      await Future<void>.delayed(left < const Duration(seconds: 1)
          ? left
          : const Duration(seconds: 1));
    }
    if (!canRetry()) return giveUp();
    await beforeRetry();
    if (!canRetry()) return giveUp();
    acc.reset();
  }
}

/// Whether the provider closed the stream with finish reason `error` but no
/// error message, before a complete page arrived. That is the provider's own
/// failure (free endpoints do it under load, often mid-reasoning), so the
/// run is worth starting over like a dropped connection.
bool benchmarkEndedInProviderError(ChatStreamAccumulator acc) {
  if (acc.error != null || acc.finishReason?.toLowerCase() != 'error') {
    return false;
  }
  final page = extractBenchmarkHtml(acc.content);
  return page == null || !benchmarkHtmlComplete(page);
}

/// EOF without a terminal event is a broken stream, even if HTTP was 200.
void checkBenchmarkStreamEnd(ChatStreamAccumulator acc) {
  if (!acc.done && acc.finishReason == null && acc.error == null) {
    throw const HttpException('Connection closed before generation finished');
  }
}

Future<void> recordBenchmarkGenerationUsage(
  AiUsageStore store,
  Map<String, String> userIdsByEmail,
  AiModeRoute route,
  AiCallUsage usage, {
  String feature = 'Add benchmark',
}) async {
  final ownerId = userIdsByEmail['aydenjue@outlook.com'];
  if (ownerId == null || usage.totalTokens <= 0) return;
  await store.recordCall(ownerId,
      feature: feature,
      upstream: route.upstream.label,
      model: route.model,
      usage: usage,
      includeInUsage: true);
}

/// Helpers for the dashboard's "Add benchmark": reading a streamed
/// chat completion, pulling the page out of the reply and naming the new
/// roster entry the way hand uploads are named. The job itself (HTTP,
/// storage, GitHub) lives in `api_benchmark_generate.dart`.

/// Reasoning efforts "Add benchmark" offers, and how each reads in the
/// entry's name: `Sonnet 5.5 (High)`. Empty leaves the model's default;
/// `none` turns reasoning off, and neither adds a suffix.
const kBenchmarkEfforts = <String, String>{
  '': '',
  'none': '',
  'minimal': 'Minimal',
  'low': 'Low',
  'medium': 'Medium',
  'high': 'High',
  'xhigh': 'Xhigh',
};

/// [kBenchmarkEfforts], plus the levels only an agent's CLI can ask for.
const _benchmarkEffortNames = <String, String>{
  ...kBenchmarkEfforts,
  'max': 'Max',
  'ultra': 'Ultra',
};

/// What makes two runs the same contestant's test: the test and the entry's
/// name, ignoring case and anything that is not a letter, digit or dot, so
/// `GPT-4.1 Mini`, `gpt-4.1-mini` and `GPT 4.1 mini` are one model and
/// `(XHigh)` matches `Xhigh`. The dashboard builds the same key to tell which
/// tests a model still lacks.
///
/// The name goes through [benchmarkModelKey] first, so the same model run
/// on two keys is one contestant: `GLM 4.5` from OpenRouter and `glm-4.5`
/// from Z.ai, or `gpt-oss-20b` and Workers AI's `@cf/openai/gpt-oss-20b`.
String benchmarkTestedKey(String kind, String name) =>
    '$kind|${benchmarkModelKey(name)}';

final _testedKeyGaps = RegExp(r'[^\p{L}\p{N}.]+', unicode: true);

/// Which model [nameOrId] is, whatever key serves it: an entry name
/// (`Z.ai: GLM 4.5 (High)`), an OpenRouter id (`z-ai/glm-4.5`) or a hosted
/// one (`@cf/zai-org/glm-4.5-fp8`) all come down to `glm 4.5`, plus any
/// effort in the name. Dropped: the company prefix, the publisher path of
/// an id, release dates, `4-5` written for `4.5`, the `v` of `v1.1`, and the words hosts add
/// to the same weights (`instruct`, `it`, `fp8`, `fast`, `versatile`,
/// `:free`, `-cloud`, …), and `Claude`, which entries often leave off. An agent run's harness (`mimo-v2.6-flash-free
/// (OpenCode)`) goes too, so it is the same model as its API run; only a
/// name with no model in it (`Default (Kimi CLI)`) keeps it. The
/// dashboard's `modelKey` keeps the same rules.
String benchmarkModelKey(String nameOrId) {
  var s = nameOrId.toLowerCase().trim();
  final colon = s.indexOf(': ');
  if (colon > 0 && colon < 30) s = s.substring(colon + 2);
  final plain = s.replaceAll(_modelKeyHarness, ' ').trim();
  if (!_modelKeyNoModel.hasMatch(plain)) s = plain;
  if (!s.contains(RegExp(r'\s'))) s = s.substring(s.lastIndexOf('/') + 1);
  s = s
      .replaceAll(_modelKeyDate, ' ')
      .replaceAllMapped(_modelKeyDashVersion, (m) => '${m[1]}.${m[2]}');
  return s
      .split(_testedKeyGaps)
      .where((w) => w.isNotEmpty && !_modelKeyNoise.contains(w))
      .map((w) => w.replaceFirst(_modelKeyVersionV, ''))
      .join(' ');
}

final _modelKeyHarness = RegExp(
    '\\((?:${kAgentHarnessNames.values.map((n) => n.toLowerCase()).join('|')})\\)');
final _modelKeyNoModel = RegExp(r'^(?:default|free|auto)?\s*(?:\(|$)');
final _modelKeyDate =
    RegExp(r'(?<![\d.])(?:20\d\d-?[01]\d-?[0-3]\d|[01]\d-20\d\d)(?![\d.])');
final _modelKeyDashVersion = RegExp(r'(?<![\d.])(\d{1,2})-(\d)(?![\w.])');
final _modelKeyVersionV = RegExp(r'^v(?=\d)');
const _modelKeyNoise = {
  'instruct', 'it', 'hf', 'fp8', 'fp16', 'bf16', 'int4', 'int8', 'awq',
  'gguf', 'fast', 'lora', 'versatile', 'cloud', 'free', 'batch', 'latest',
  'tee', 'claude',
};

/// A readable card title for a hosted model listed only by its id:
/// `@cf/meta/llama-3.2-11b-vision-instruct` → `Llama 3.2 11B Vision
/// Instruct`. Used when OpenRouter lists no model with the same
/// [benchmarkModelKey] to borrow a name from.
String benchmarkModelDisplayName(String id) {
  var s = id.trim();
  if (!s.contains(RegExp(r'\s'))) s = s.substring(s.lastIndexOf('/') + 1);
  final words = s.split(RegExp(r'[-_:\s]+')).where((w) => w.isNotEmpty);
  return words.map((w) {
    final lower = w.toLowerCase();
    final special = _displayWords[lower];
    if (special != null) return special;
    if (RegExp(r'^a?\d+(\.\d+)?[bmke]$').hasMatch(lower)) {
      return lower.toUpperCase();
    }
    if (RegExp(r'^v\d').hasMatch(lower)) return w;
    return w[0].toUpperCase() + w.substring(1);
  }).join(' ');
}

const _displayWords = {
  'gpt': 'GPT', 'glm': 'GLM', 'oss': 'OSS', 'qwq': 'QwQ', 'vl': 'VL',
  'deepseek': 'DeepSeek', 'minimax': 'MiniMax', 'moe': 'MoE', 'it': 'IT',
  'fp8': 'FP8', 'fp16': 'FP16', 'bf16': 'BF16', 'awq': 'AWQ', 'hf': 'HF',
  'llm': 'LLM', 'eurollm': 'EuroLLM', 'sea': 'SEA', 'lora': 'LoRA',
};

/// The most runs one multi-test request may queue.
const kBenchmarkMultiMaxRuns = 120;

/// The page in a model's [reply], or null when there is none. Prefers the
/// longest fenced block that holds a page (models fence despite being told
/// not to), else the span from `<!doctype`/`<html` to the last `</html>`,
/// or to the end of the reply when the closing tag never came.
String? extractBenchmarkHtml(String reply) {
  var text = reply.replaceAll(
      RegExp(r'<think>[\s\S]*?</think>', caseSensitive: false), '');
  // Some providers drop the opening tag, so a draft page in the reasoning
  // ends at a bare </think> and the real answer follows it.
  final thinkEnd = text.toLowerCase().lastIndexOf('</think>');
  if (thinkEnd >= 0) text = text.substring(thinkEnd + '</think>'.length);
  String? best;
  for (final m in RegExp(r'```[A-Za-z0-9_-]*[ \t]*\r?\n([\s\S]*?)```')
      .allMatches(text)) {
    final body = m.group(1)!.trim();
    if (_pageStart(body) != null &&
        (best == null || body.length > best.length)) {
      best = body;
    }
  }
  if (best != null) return best;
  final start = _pageStart(text);
  if (start == null) return null;
  final end = text.toLowerCase().lastIndexOf('</html>');
  final page =
      end > start ? text.substring(start, end + 7) : text.substring(start);
  return page.trim();
}

int? _pageStart(String s) {
  final m =
      RegExp(r'<!doctype html|<html[\s>]', caseSensitive: false).firstMatch(s);
  return m?.start;
}

/// Whether [page] ends with its closing tag. This validation alone cannot
/// establish why an incomplete response ended.
bool benchmarkHtmlComplete(String page) =>
    page.toLowerCase().trimRight().endsWith('</html>');

/// Instructions for a fresh attempt after a limit or a validation failure.
/// [overthought] says the cut-off attempt spent its budget reasoning.
String benchmarkAutoCompactPrompt(String prompt, int attempt,
    {bool overthought = false, String? validationFeedback}) {
  if (attempt <= 0) return prompt;
  final guidance = attempt == 1
      ? 'Make the implementation substantially shorter than usual.'
      : 'Make the implementation as compact as necessary to finish, '
          'simplifying details while retaining the core requirements.';
  if (validationFeedback != null) {
    return '''$prompt

The previous attempt failed validation. Correct this issue: $validationFeedback
$guidance Return a complete HTML document ending with </html>.''';
  }
  final thinking = overthought
      ? '\nIt spent nearly all of that budget thinking and never finished '
          'the page. Keep your planning brief and start writing the HTML '
          'early; the page itself is what counts.'
      : '';
  return '''$prompt

The previous attempt reached the model's output limit before completing.$thinking
$guidance Use concise code, reuse functions and procedural structures, and
avoid comments, repeated markup and unnecessary explanation. Prioritize a
working, complete page ending with </html> within your output budget.''';
}

/// Whether a cut-off attempt spent most of its output reasoning instead of
/// writing the page. Hidden reasoning shows only as output tokens the
/// visible reply cannot account for (about 3.4 characters per token).
bool benchmarkReasoningAteBudget({
  required int contentChars,
  required int reasoningChars,
  required int outputTokens,
}) {
  if (contentChars == 0) return reasoningChars > 0 || outputTokens > 0;
  if (reasoningChars > contentChars) return true;
  return outputTokens > 0 && contentChars / 3.4 < outputTokens * 0.5;
}

const _kBenchmarkEffortLadder = ['minimal', 'low', 'medium', 'high', 'xhigh'];

/// The reasoning effort for compact retry [attempt] when the previous one
/// thought its whole budget away: at most medium on the first retry and low
/// on the second, always at least one step below [effort]. Null keeps
/// [effort] (the model's default, reasoning off, or already minimal).
String? benchmarkCompactRetryEffort(String? effort, int attempt) {
  final i = _kBenchmarkEffortLadder.indexOf(effort ?? '');
  if (i <= 0 || attempt <= 0) return null;
  final cap = attempt == 1 ? 2 : 1;
  return _kBenchmarkEffortLadder[i - 1 < cap ? i - 1 : cap];
}

/// Whether the provider reported an output limit.
bool benchmarkWasTruncated(ChatStreamAccumulator acc) =>
    benchmarkGenerationResult(
      reply: acc.content,
      finishReason: acc.finishReason,
      nativeFinishReason: acc.nativeFinishReason,
      httpStatus: acc.errorCode ?? acc.providerStatus,
      error: acc.error,
    ).status ==
    'TRUNCATED';

typedef BenchmarkGenerationResult = ({
  String status,
  String reason,
  String validation
});

BenchmarkGenerationResult? benchmarkCompactRetryFailure(
  ChatStreamAccumulator acc, {
  required String kind,
}) {
  final httpStatus = acc.errorCode ?? acc.providerStatus;
  if (acc.error != null ||
      (httpStatus != null && httpStatus != HttpStatus.ok)) {
    return null;
  }
  final result = benchmarkGenerationResult(
    reply: acc.content,
    kind: kind,
    finishReason: acc.finishReason,
    nativeFinishReason: acc.nativeFinishReason,
  );
  if (result.status == 'TRUNCATED' ||
      result.status == 'INVALID_OUTPUT' &&
          acc.finishReason?.trim().toUpperCase() == 'STOP' &&
          result.validation != 'No HTML page') {
    return result;
  }
  return null;
}

BenchmarkGenerationResult benchmarkGenerationResult({
  required String reply,
  String? kind,
  String? finishReason,
  String? nativeFinishReason,
  int? httpStatus,
  String? error,
}) {
  final page = extractBenchmarkHtml(reply);
  final validation = page == null
      ? 'No HTML page'
      : benchmarkHtmlComplete(page)
          ? 'Closing </html> present'
          : 'Missing closing </html>';
  final finish = finishReason?.trim().toUpperCase();
  const limits = {'LENGTH', 'MAX_TOKENS', 'MAX_OUTPUT_TOKENS'};
  if (limits.contains(finish) ||
      limits.contains(nativeFinishReason?.trim().toUpperCase())) {
    return (
      status: 'TRUNCATED',
      reason: 'Output limit reached',
      validation: validation
    );
  }
  if (httpStatus == 429) {
    return (
      status: 'RATE_LIMITED',
      reason: error ?? 'Provider rate limit reached',
      validation: validation
    );
  }
  if (httpStatus == 503 || httpStatus == 502 || httpStatus == 529) {
    return (
      status: 'PROVIDER_BUSY',
      reason: error ?? 'Provider temporarily unavailable',
      validation: validation
    );
  }
  if ((error != null || (httpStatus != null && httpStatus != 200)) &&
      benchmarkFailureIsTransient(httpStatus: httpStatus, error: error)) {
    return (
      status: 'PROVIDER_ERROR',
      reason: error ?? 'Provider returned HTTP $httpStatus',
      validation: validation
    );
  }
  if (error != null || (httpStatus != null && httpStatus != 200)) {
    return (
      status: 'MODEL_ERROR',
      reason: error ?? 'Provider returned HTTP $httpStatus',
      validation: validation
    );
  }
  // A filtered reply is cut off or replaced by the provider, so the page
  // cannot be trusted even when it happens to close.
  const filters = {
    'CONTENT_FILTER',
    'SAFETY',
    'PROHIBITED_CONTENT',
    'BLOCKLIST',
    'SPII',
    'RECITATION',
    'REFUSAL',
  };
  final nativeFinish = nativeFinishReason?.trim().toUpperCase();
  if (filters.contains(finish) || filters.contains(nativeFinish)) {
    return (
      status: 'CONTENT_FILTERED',
      reason: 'Blocked by the provider\'s content filter '
          '(${nativeFinishReason ?? finishReason}); the prompt was not '
          'answered, so retry or pick another provider',
      validation: validation
    );
  }
  if (page == null || !benchmarkHtmlComplete(page)) {
    return (
      status: 'INVALID_OUTPUT',
      reason: finishReason == null
          ? 'Incomplete or invalid HTML; termination cause unknown'
          : 'Incomplete or invalid HTML',
      validation: validation,
    );
  }
  if (finish != null && finish != 'STOP') {
    return (
      status: 'MODEL_ERROR',
      reason: 'Provider ended generation: $finishReason',
      validation: validation
    );
  }
  if (benchmarkTasks.containsKey(kind)) {
    try {
      parseBenchmarkTaskAnswer(page);
    } on ArgumentError catch (e) {
      return (
        status: 'INVALID_OUTPUT',
        reason: '${e.message}',
        validation: validation
      );
    }
  }
  if (kind != null && isBlenderKind(kind) && blenderScriptFrom(page) == null) {
    return (
      status: 'INVALID_OUTPUT',
      reason: 'The reply has no Blender script in a '
          '<script type="text/x-blender-python"> element',
      validation: 'No Blender script'
    );
  }
  if (documentBenchmarks.containsKey(kind)) {
    try {
      parseDocumentScript(page);
    } on ArgumentError catch (e) {
      return (
        status: 'INVALID_OUTPUT',
        reason: '${e.message}',
        validation: validation
      );
    }
  }
  if (kind == kRobotBattlesKind &&
      !isRobotBattlesSubmission(utf8.encode(page))) {
    return (
      status: 'INVALID_OUTPUT',
      reason: 'The reply has no <script id="robot-battles-bundle"> JSON bundle',
      validation: 'Missing robot-battles-bundle'
    );
  }
  if (kind == kAirlineAlgorithmKind && !isAirlineSubmission(page)) {
    return (
      status: 'INVALID_OUTPUT',
      reason: 'The reply has no algorithm in a '
          '<script type="text/plain" id="airline-strategy"> element',
      validation: 'Missing airline-strategy'
    );
  }
  if (kWeaponSkinGuns[kind] case final gun?) {
    try {
      parseWeaponSkinRecipe(utf8.encode(page), gun: gun);
    } on ArgumentError catch (e) {
      return (
        status: 'INVALID_OUTPUT',
        reason: '${e.message}',
        validation: validation
      );
    }
  }
  return (
    status: 'PASS',
    reason: 'HTML completion checks passed',
    validation: validation
  );
}

/// The roster name for [modelName] at [effort]: OpenRouter's
/// "Anthropic: Claude Sonnet 5.5" loses its company prefix (the vendor badge
/// shows that) and gains the effort, "Claude Sonnet 5.5 (High)".
String benchmarkDisplayName(String modelName, String effort) {
  var name = modelName.trim();
  final colon = name.indexOf(': ');
  if (colon > 0 && colon < 30) name = name.substring(colon + 2).trim();
  name = name.replaceFirst(RegExp(r'\s*\(batch\)$', caseSensitive: false), '');
  final label = _benchmarkEffortNames[effort] ?? '';
  final full = label.isEmpty ? name : '$name ($label)';
  return full.length > 80 ? full.substring(0, 80).trim() : full;
}

/// The app's vendor key for [modelId] on [upstream], or '' to let the app
/// work it out from the name. OpenRouter ids carry it as their first
/// segment (`x-ai/grok-5`); it only counts when the app knows the company.
/// Ollama serves open models from many companies under names like
/// `qwen3-coder:480b`, so the company comes from the name's family.
///
/// Cloudflare, Groq, Hugging Face and NVIDIA ids name the publisher as
/// their first segment (`@cf/meta/llama-3.3-70b`, `openai/gpt-oss-120b`,
/// `deepseek-ai/DeepSeek-V4`), under that publisher's own spelling, which
/// [_orgVendorOf] maps to the app's key; an id without one falls back to
/// its family. Kado serves DeepSeek, Z.ai its own GLM, Cohere its Command.
String benchmarkVendorFor(
    AiUpstream upstream, String modelId, Set<String> known) {
  if (const {
    AiUpstream.cloudflare,
    AiUpstream.groq,
    AiUpstream.huggingface,
    AiUpstream.nvidia,
  }.contains(upstream)) {
    final org = _orgVendorOf(modelId);
    if (known.contains(org)) return org;
    final family = _ollamaVendorOf(modelId.substring(modelId.lastIndexOf('/') + 1));
    return known.contains(family) ? family : '';
  }
  final String key = switch (upstream) {
    AiUpstream.google => 'google',
    AiUpstream.mistral => 'mistralai',
    AiUpstream.openai => 'openai',
    AiUpstream.ollama => _ollamaVendorOf(modelId),
    AiUpstream.azure => isOpenAiModelName(modelId)
        ? 'openai'
        : modelId.toLowerCase().startsWith('grok')
            ? 'x-ai'
            : _ollamaVendorOf(modelId),
    AiUpstream.openrouter =>
      modelId.contains('/') ? modelId.substring(0, modelId.indexOf('/')) : '',
    AiUpstream.kado => 'deepseek',
    AiUpstream.zai => 'z-ai',
    AiUpstream.cohere => 'cohere',
    AiUpstream.commandcode => _commandCodeVendorOf(modelId),
    AiUpstream.cloudflare ||
    AiUpstream.groq ||
    AiUpstream.huggingface ||
    AiUpstream.nvidia ||
    AiUpstream.agent =>
      '',
  };
  return known.contains(key) ? key : '';
}

/// Publisher spellings the hosted-model providers use, as the app's keys.
const _orgAliases = {
  'meta': 'meta-llama',
  'deepseek-ai': 'deepseek',
  'zai-org': 'z-ai',
  'thudm': 'z-ai',
  'zhipuai': 'z-ai',
  'minimaxai': 'minimax',
  'mistral': 'mistralai',
  'moonshot': 'moonshotai',
  'ibm-granite': 'ibm',
  'cohereforai': 'cohere',
  'coherelabs': 'cohere',
  'tencent-hunyuan': 'tencent',
  'baidu': 'baidu',
  'xai': 'x-ai',
};

/// Command Code names most models `vendor/model` like the hosted-model
/// keys (`zai-org/GLM-5.2`, `moonshotai/Kimi-K3`), but the big labs' and
/// its own models go bare (`gpt-5.5`, `claude-sonnet-5-5`, `grok-4.7`).
String _commandCodeVendorOf(String modelId) {
  final id = modelId.toLowerCase();
  if (!id.contains('/')) {
    if (isOpenAiModelName(id)) return 'openai';
    if (id.startsWith('claude')) return 'anthropic';
    if (id.startsWith('grok')) return 'x-ai';
    return _ollamaVendorOf(id);
  }
  return _orgVendorOf(id);
}

String _orgVendorOf(String modelId) {
  final id = modelId.toLowerCase().replaceFirst(RegExp(r'^@(cf|hf)/'), '');
  final slash = id.indexOf('/');
  if (slash <= 0) return '';
  final org = id.substring(0, slash);
  return _orgAliases[org] ?? org;
}

const _ollamaFamilies = {
  'gpt-oss': 'openai',
  'qwen': 'qwen',
  'deepseek': 'deepseek',
  'kimi': 'moonshotai',
  'glm': 'z-ai',
  'minimax': 'minimax',
  'gemma': 'google',
  'gemini': 'google',
  'llama': 'meta-llama',
  'mistral': 'mistralai',
  'ministral': 'mistralai',
  'devstral': 'mistralai',
  'magistral': 'mistralai',
  'phi': 'microsoft',
  'cogito': 'deepcogito',
  'nemotron': 'nvidia',
  'cohere-': 'cohere',
  'command-': 'cohere',
};

String _ollamaVendorOf(String modelId) {
  final name = modelId.toLowerCase();
  for (final e in _ollamaFamilies.entries) {
    if (name.startsWith(e.key)) return e.value;
  }
  return '';
}

/// The id slug the upload dialog derives from a model name, matching its
/// JavaScript `slug()`: "Sonnet 5.5 (High)" → `sonnet_55`.
String benchmarkSlug(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'\([^)]*\)'), ' ')
    .replaceAll('.', '')
    .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
    .replaceAll(RegExp(r'^_+|_+$'), '');

/// A fresh scene id for [kind]: `pagoda_sonnet_55_high`, or with `_2`,
/// `_3`… when [taken] already has it, so a new run never overwrites an
/// existing contestant.
String benchmarkSceneId(
    String kind, String displayName, String effort, Set<String> taken) {
  final effortPart = (_benchmarkEffortNames[effort] ?? '').isEmpty ? '' : effort;
  var base = [kind, benchmarkSlug(displayName), effortPart]
      .where((p) => p.isNotEmpty)
      .join('_');
  if (base == kind) base = '${kind}_model';
  if (base.length > 74)
    base = base.substring(0, 74).replaceAll(RegExp(r'_+$'), '');
  if (!taken.contains(base)) return base;
  for (var n = 2;; n++) {
    final id = '${base}_$n';
    if (!taken.contains(id)) return id;
  }
}

/// Collects a streamed OpenAI-style chat completion (server-sent events,
/// one `data: {…}` line per chunk) as it arrives. All three upstreams
/// speak this shape; reasoning shows up as `reasoning` (OpenRouter) or
/// `reasoning_content` (Google, Mistral) and only counts toward progress.
class ChatStreamAccumulator {
  final StringBuffer _content = StringBuffer();
  int reasoningChars = 0;
  String? finishReason;
  String? nativeFinishReason;
  AiCallUsage usage = const AiCallUsage();
  String? _servingProvider;
  int get tokens => usage.totalTokens;
  String? error;
  int? errorCode;
  int? providerStatus;
  BenchmarkRateLimit? rateLimit;
  bool done = false;

  String get content => _content.toString();
  int get contentChars => _content.length;

  /// The most recent reasoning characters kept as text, so a follow-up can
  /// hand a model's own planning back to it. [reasoningChars] counts all.
  static const reasoningTailChars = 16000;

  /// How many of them this accumulator keeps; raised for a model whose
  /// context has room to be handed all of its planning back.
  int reasoningLimit = reasoningTailChars;
  final StringBuffer _reasoningTail = StringBuffer();

  /// The end of the reasoning streamed so far (at most [reasoningLimit]).
  String get reasoning => _lastReasoning(_reasoningTail.toString());

  String _lastReasoning(String text) => text.length > reasoningLimit
      ? text.substring(text.length - reasoningLimit)
      : text;

  /// Puts back a reasoning tail [reset] cleared, for an accumulator that
  /// carries a finished piece's state forward.
  set reasoning(String text) => _reasoningTail
    ..clear()
    ..write(_lastReasoning(text));

  /// Set for a request whose reply was started as the page: a backend whose
  /// reasoning parser expects every reply to open thinking can file the
  /// rest of that page as reasoning. When the "reasoning" of such a reply
  /// opens on a tag, it is taken as the page instead.
  bool reasoningMayBePage = false;
  bool? _reasoningIsPage;

  void _addStreamedReasoning(String text) {
    if (reasoningMayBePage && _reasoningIsPage == null) {
      final lead = text.trimLeft();
      if (lead.isNotEmpty) _reasoningIsPage = lead.startsWith('<');
    }
    if (_reasoningIsPage == true) {
      _content.write(text);
    } else {
      _addReasoning(text);
    }
  }

  void _addReasoning(String text) {
    reasoningChars += text.length;
    _reasoningTail.write(text);
    if (_reasoningTail.length > reasoningLimit * 2) reasoning = reasoning;
  }

  void reset() {
    _content.clear();
    reasoningChars = 0;
    _reasoningTail.clear();
    _reasoningIsPage = null;
    finishReason = null;
    nativeFinishReason = null;
    usage = const AiCallUsage();
    _servingProvider = null;
    error = null;
    errorCode = null;
    providerStatus = null;
    rateLimit = null;
    done = false;
  }

  void addLine(String line) {
    if (!line.startsWith('data:')) return;
    final data = line.substring(5).trim();
    if (data.isEmpty) return;
    if (data == '[DONE]') {
      done = true;
      return;
    }
    Object? chunk;
    try {
      chunk = jsonDecode(data);
    } on FormatException {
      return;
    }
    if (chunk is! Map) return;
    final err = chunk['error'];
    if (err is Map) {
      error = '${err['message'] ?? err['code'] ?? 'Upstream error'}';
      errorCode = int.tryParse('${err['code']}');
      rateLimit = errorCode == HttpStatus.tooManyRequests
          ? BenchmarkRateLimit.fromError(err)
          : null;
    } else if (err is String) {
      error = err;
    }
    if (chunk['provider'] case final String name when name.trim().isNotEmpty) {
      _servingProvider = name.trim();
    }
    if (chunk['usage'] is Map || chunk['usageMetadata'] is Map) {
      usage = AiCallUsage.parse(data, fallbackProvider: _servingProvider);
    }
    _addGoogleCandidates(chunk);
    final choices = chunk['choices'];
    if (choices is! List || choices.isEmpty || choices.first is! Map) return;
    final choice = choices.first as Map;
    final delta = choice['delta'];
    if (delta is Map) {
      final c = delta['content'];
      if (c is String) _content.write(c);
      for (final k in const ['reasoning', 'reasoning_content']) {
        final r = delta[k];
        if (r is String) _addStreamedReasoning(r);
      }
    }
    if (choice['native_finish_reason'] is String)
      nativeFinishReason = choice['native_finish_reason'] as String;
    final reason = choice['finish_reason'] ??
        choice['finishReason'] ??
        choice['native_finish_reason'];
    if (reason is String && reason.isNotEmpty) finishReason = reason;
  }

  /// Takes a whole, non-streamed chat completion body at once, the shape a
  /// batch result carries.
  void addCompletion(Map body) {
    final err = body['error'];
    if (err is Map) {
      error = '${err['message'] ?? err['code'] ?? 'Upstream error'}';
      errorCode = int.tryParse('${err['code']}');
    } else if (err is String) {
      error = err;
    }
    if (body['usage'] is Map || body['usageMetadata'] is Map)
      usage = AiCallUsage.parse(jsonEncode(body));
    _addGoogleCandidates(body);
    final choices = body['choices'];
    if (choices is List && choices.isNotEmpty && choices.first is Map) {
      final choice = choices.first as Map;
      final message = choice['message'];
      if (message is Map) {
        final c = message['content'];
        if (c is String) _content.write(c);
        for (final k in const ['reasoning', 'reasoning_content']) {
          final r = message[k];
          if (r is String) _addReasoning(r);
        }
      }
      if (choice['native_finish_reason'] is String)
        nativeFinishReason = choice['native_finish_reason'] as String;
      final reason = choice['finish_reason'] ??
          choice['finishReason'] ??
          choice['native_finish_reason'];
      if (reason is String && reason.isNotEmpty) finishReason = reason;
    }
    done = true;
  }

  void _addGoogleCandidates(Map body) {
    if (body['choices'] is List && (body['choices'] as List).isNotEmpty) return;
    final candidates = body['candidates'];
    if (candidates is! List || candidates.isEmpty || candidates.first is! Map)
      return;
    final candidate = candidates.first as Map;
    final reason = candidate['finishReason'];
    if (reason is String && reason.isNotEmpty) finishReason = reason;
    final content = candidate['content'];
    final parts = content is Map ? content['parts'] : null;
    if (parts is! List) return;
    for (final part in parts) {
      if (part is! Map || part['text'] is! String) continue;
      final text = part['text'] as String;
      if (part['thought'] == true) {
        _addReasoning(text);
      } else {
        _content.write(text);
      }
    }
  }
}

/// OpenRouter's suffix for a model's half-price batch variant
/// (`anthropic/claude-sonnet-5.5:batch`). Those only run through its async
/// Batch API, never the streamed chat endpoint.
const kBenchmarkBatchSuffix = ':batch';

/// Whether [modelId] on [upstream] has to go through OpenRouter's Batch API.
bool isBenchmarkBatchModel(AiUpstream upstream, String modelId) =>
    upstream == AiUpstream.openrouter &&
    modelId.endsWith(kBenchmarkBatchSuffix) &&
    modelId.length > kBenchmarkBatchSuffix.length;

/// The model slug a batch is submitted under: the batch variant's base
/// model, which OpenRouter then routes to one of its `:batch` endpoints.
String benchmarkBatchBaseModel(String modelId) =>
    modelId.endsWith(kBenchmarkBatchSuffix)
        ? modelId.substring(0, modelId.length - kBenchmarkBatchSuffix.length)
        : modelId;

/// An OpenRouter provider slug as its endpoints list tags it
/// (`deepinfra/fp8`, `sail-research`).
final kOpenRouterProviderPattern =
    RegExp(r'^[a-z0-9][a-z0-9._-]{0,60}(/[a-z0-9._-]{1,30})?$');

/// The providers OpenRouter serves [modelId] through, read from its
/// `GET /models/{id}/endpoints` reply: one row each, prices per million
/// tokens with any discount already applied, cheapest output first.
List<Map<String, Object?>> benchmarkProvidersFrom(Object? decoded) {
  final data = decoded is Map ? decoded['data'] : null;
  final endpoints = data is Map ? data['endpoints'] : null;
  if (endpoints is! List) return const [];
  double? perM(Object? v) {
    final d = v is num ? v.toDouble() : double.tryParse('$v');
    return d == null || d < 0 ? null : d * 1e6;
  }

  double? stat(Object? v) {
    if (v is num) return v.toDouble();
    if (v is Map && v['p50'] is num) return (v['p50'] as num).toDouble();
    return null;
  }

  final rows = <Map<String, Object?>>[];
  for (final e in endpoints) {
    if (e is! Map) continue;
    final tag = e['tag'];
    final pricing = e['pricing'];
    if (tag is! String || !kOpenRouterProviderPattern.hasMatch(tag)) continue;
    if (pricing is! Map) continue;
    final input = perM(pricing['prompt']), output = perM(pricing['completion']);
    if (input == null || output == null) continue;
    final discount = pricing['discount'] is num
        ? (pricing['discount'] as num).toDouble()
        : 0.0;
    final params = e['supported_parameters'];
    rows.add({
      'tag': tag,
      'name': e['provider_name'] is String ? e['provider_name'] : tag,
      'quantization':
          e['quantization'] is String && e['quantization'] != 'unknown'
              ? e['quantization']
              : null,
      'tier': e['service_tier'] is String ? e['service_tier'] : null,
      'input': input,
      'output': output,
      'cacheRead': perM(pricing['input_cache_read']),
      'discount': discount > 0 && discount < 1 ? discount : 0.0,
      'maxOutput': (e['max_completion_tokens'] as num?)?.toInt(),
      'context': (e['context_length'] as num?)?.toInt(),
      'uptime': stat(e['uptime_last_1d']) ?? stat(e['uptime_last_30m']),
      'latencyMs': stat(e['latency_last_30m']),
      'throughput': stat(e['throughput_last_30m']),
      'reasoning': params is List && params.contains('reasoning'),
      'down': e['status'] is num && (e['status'] as num) < 0,
    });
  }
  rows.sort((a, b) =>
      (a['output'] as double).compareTo(b['output'] as double) != 0
          ? (a['output'] as double).compareTo(b['output'] as double)
          : (a['input'] as double).compareTo(b['input'] as double));
  return rows;
}

/// OpenRouter's routing block pinning a request to [provider] alone, so a
/// run is never quietly served (and billed) by a different one.
Map<String, Object> benchmarkProviderRouting(String provider) => {
      'order': [provider],
      'allow_fallbacks': false,
    };

/// Batch statuses OpenRouter never moves on from.
const kBenchmarkBatchTerminal = {'completed', 'failed', 'expired', 'cancelled'};

/// Reads a finished OpenRouter batch object (`GET /batches/{id}`) holding
/// the one scene request into [acc], as if it had been streamed. Returns
/// why it produced nothing usable, or null when [acc] now holds the reply.
String? readBenchmarkBatch(Map batch, ChatStreamAccumulator acc) {
  String? message(Object? err) {
    if (err is Map) {
      acc.errorCode ??= int.tryParse('${err['code']}');
      final m = err['message'] ?? err['code'];
      return m == null ? null : '$m';
    }
    return err is String && err.isNotEmpty ? err : null;
  }

  // The batch's own usage carries what OpenRouter actually charged.
  void batchUsage() {
    final usage = batch['usage'];
    if (usage is Map && usage.isNotEmpty) {
      acc.usage = AiCallUsage.parse(jsonEncode({'usage': usage}));
    }
  }

  batchUsage();
  final status = batch['status'];
  if (status != 'completed') {
    final why = message(batch['error']);
    final label = status is String ? status : 'unknown';
    return 'The batch ended $label${why == null ? '' : ': $why'}.';
  }
  final results = batch['results'];
  final result = results is List && results.isNotEmpty && results.first is Map
      ? results.first as Map
      : null;
  if (result == null) return 'The batch finished with no result.';
  final failed = message(result['error']);
  if (failed != null) return failed;
  final response = result['response'];
  final body = response is Map ? response['body'] : null;
  if (body is! Map) return 'The batch result holds no response.';
  final code = response is Map ? response['status_code'] : null;
  acc.providerStatus = code is num ? code.toInt() : null;
  if (code is num && code != 200) {
    return 'HTTP ${code.toInt()}${message(body['error']) == null ? '' : ': ${message(body['error'])}'}';
  }
  acc.addCompletion(body);
  batchUsage();
  return null;
}

/// The chat models in a `/v1/models` (OpenAI, Ollama, Kado, Z.ai, Groq,
/// Hugging Face, NVIDIA, Command Code), `/api/tags` (Ollama's own shape), Cohere
/// `/v1/models` (`models`, each with a `name`) or Workers AI
/// `/models/search` (`result`, where `id` is a UUID and `name` is the model)
/// reply, sorted, for the Add benchmark dialog. Deprecated models and the
/// speech, embedding, reranking and guard models some of these list
/// alongside chat models are dropped.
///
/// OpenAI lists every model the key can see, most of which can't answer a
/// chat completion: speech, images, embeddings, moderation, and the ones
/// only its Responses API serves (`-pro`, codex, deep research). Those are
/// dropped, and so is a dated snapshot when its undated alias is listed.
List<String> benchmarkUpstreamModelIds(AiUpstream upstream, Object? decoded) {
  final ids = <String>{};
  if (decoded is Map) {
    for (final m in [
      if (decoded['data'] is List) ...decoded['data'] as List,
      if (decoded['models'] is List) ...decoded['models'] as List,
      if (decoded['result'] is List) ...decoded['result'] as List,
    ]) {
      if (m is! Map) continue;
      if (m['is_deprecated'] == true || m['deprecated'] == true) continue;
      if (upstream == AiUpstream.commandcode &&
          !_servesChatCompletions(m['supported_endpoints'])) {
        continue;
      }
      final id = upstream == AiUpstream.cloudflare
          ? m['name']
          : m['id'] ?? m['model'] ?? m['name'];
      if (id is String && isValidAiModelId(id)) ids.add(id);
    }
  }
  if (const {
    AiUpstream.groq,
    AiUpstream.huggingface,
    AiUpstream.nvidia,
    AiUpstream.cloudflare,
  }.contains(upstream)) {
    ids.removeWhere((id) => _notChatModel.hasMatch(id.toLowerCase()));
  }
  if (upstream == AiUpstream.commandcode) {
    ids.removeWhere((id) =>
        id.toLowerCase().startsWith('claude') ||
        _notChatModel.hasMatch(id.toLowerCase()));
  }
  if (upstream == AiUpstream.openai) {
    ids.retainWhere(_isOpenAiChatModel);
    final dated = RegExp(r'-\d{4}-\d{2}-\d{2}$');
    ids.removeWhere(
        (id) => dated.hasMatch(id) && ids.contains(id.replaceFirst(dated, '')));
  }
  return ids.toList()..sort();
}

/// The chat-capable deployments in an Azure resource's
/// `/openai/deployments` reply, as deployment name → the model behind it
/// (null when Azure didn't say). [extra] are deployment names the operator
/// listed in the environment, kept even when Azure lists nothing. Failed or
/// still-provisioning deployments, and any model that doesn't answer in text
/// (see [azureModelOutputsText]), can't serve a run and are left out.
List<(String, String?)> azureFoundryDeploymentsFrom(Object? decoded,
    {List<String> extra = const []}) {
  final out = <String, String?>{};
  final data = decoded is Map ? decoded['data'] ?? decoded['value'] : null;
  if (data is List) {
    for (final d in data) {
      if (d is! Map) continue;
      final id = d['id'] ?? d['name'];
      if (id is! String || !isValidAiModelId(id)) continue;
      final status = d['status'] ?? d['provisioningState'];
      if (status is String &&
          !const ['succeeded', 'Succeeded'].contains(status)) {
        continue;
      }
      final model = d['model'] is Map ? d['model']['name'] : d['model'];
      final name = model is String && model.isNotEmpty ? model : null;
      if (!azureModelOutputsText(name ?? id)) continue;
      out[id] = name;
    }
  }
  for (final id in extra) {
    out.putIfAbsent(id, () => null);
  }
  return [for (final e in out.entries) (e.key, e.value)]
    ..sort((a, b) => a.$1.compareTo(b.$1));
}

/// Azure deployments with a small tokens-per-minute quota, by deployment
/// name in lower case. Azure counts a request's prompt plus its whole
/// `max_tokens` against that quota up front and refuses one that doesn't
/// fit, so a run on these is capped to fit within one minute's allowance.
const kAzureDeploymentTokensPerMinute = {
  'kimi-k2.6': 20000,
  'kimi-k2.5': 20000,
  'deepseek-v3.2-speciale': 20000,
  'cohere-command-a': 20000,
  'phi-4-reasoning': 20000,
  'phi-4-mini-reasoning': 20000,
  'phi-4-mini-instruct': 20000,
};

/// Azure deployments whose model refuses a `max_tokens` above its own output
/// maximum (rather than clamping it), by deployment name in lower case.
const kAzureDeploymentMaxOutputTokens = {
  'cohere-command-a': 8192,
};

/// [requested] lowered to [deployment]'s output maximum on Azure, if it has
/// one listed in [kAzureDeploymentMaxOutputTokens].
int azureOutputCapped(String deployment, int requested) {
  final most = kAzureDeploymentMaxOutputTokens[deployment.toLowerCase()];
  return most == null ? requested : min(requested, most);
}

/// The output cap a run of [deployment] on Azure may ask for: [requested],
/// lowered so the prompt (estimated at three characters a token) plus the
/// cap stays under the deployment's per-minute quota, and never above the
/// model's own output maximum. Null when the deployment has no such limit
/// here.
int? azureRateCappedMaxTokens(
    String deployment, int requested, int promptChars) {
  final tpm = kAzureDeploymentTokensPerMinute[deployment.toLowerCase()];
  if (tpm == null) return null;
  final room = tpm - (promptChars / 3).ceil() - 500;
  return azureOutputCapped(deployment, min(requested, max(1000, room)));
}

/// Whether a Command Code model entry's `supported_endpoints` takes a chat
/// completion. Its docs name the field but not its shape, so any entry
/// mentioning chat counts, and an entry without the field is kept (the
/// Claude ids, which never do, are dropped by name).
bool _servesChatCompletions(Object? endpoints) {
  if (endpoints == null) return true;
  final values = switch (endpoints) {
    List l => l,
    Map m => [
        for (final e in m.entries)
          if (e.value != false) e.key,
      ],
    _ => [endpoints],
  };
  return values.any((e) => '$e'.toLowerCase().contains('chat'));
}

/// Ids the hosted-model providers list that can't answer a chat
/// completion: speech, embeddings, rerankers, retrievers, guard and reward
/// models, OCR and parsers.
final _notChatModel = RegExp(
    r'whisper|orpheus|playai|tts|embed|rerank|retriev|prompt-guard|guard-|'
    r'-guard|safeguard|safety|reward|ocr|parse|clip|-pii|stable-diffusion|'
    r'flux|melotts|nova-3|aura-|bge-|m2m100|resnet|detr|llava-hf|deepgram');

bool _isOpenAiChatModel(String id) {
  if (!RegExp(r'^(gpt-|o\d|chatgpt-)').hasMatch(id)) return false;
  const notChat = [
    'audio',
    'realtime',
    'tts',
    'transcribe',
    'image',
    'search',
    'embedding',
    'moderation',
    'instruct',
    'codex',
    'deep-research',
    'computer-use',
  ];
  if (notChat.any(id.contains)) return false;
  return !RegExp(r'-pro($|-)').hasMatch(id);
}

/// Whether a run of [modelId] on [upstream]'s key costs nothing, for the
/// Add benchmark dialog, which lists only free models on these keys until
/// "Show paid models" is on. Null means the key has no free/paid split in
/// the dialog: OpenRouter shows its own prices, Ollama Cloud lists every
/// model (its free plan covers starter models it doesn't name), and Azure
/// lists only what the operator deployed, which the subscription's credit
/// pays for when Microsoft sells the model itself.
///
/// None of these providers marks free models in its model list. [offer] is
/// what Google, Z.ai and Cloudflare publish today ([FreeModelStore],
/// read daily) and wins where it covers the model; the rules below are for
/// the other keys, and for those three until their page has been read:
/// - Google AI Studio: the models its pricing page gives a free tier
///   (ai.google.dev/gemini-api/docs/pricing, December 2026). An allowlist,
///   because paid models now carry codenames (gemini-4-carbon, -neon,
///   -argon) no pattern can tell apart; an unknown new model counts as paid.
/// - Mistral: the free Experiment plan leaves out the frontier models, the
///   Large and Medium lines.
/// - OpenAI: no free tier; these are the models in the daily pools of
///   complimentary tokens for traffic shared with OpenAI (2.5M a day on the
///   mini/nano models, 250K on the larger ones), as the organization's own
///   Sharing page lists them. The public help article names more models than
///   that page offers, so it is not used.
/// - Kado: its two managed models (`kado`, `kado-overflow`, DeepSeek Flash
///   on Azure) are its permanent ad-funded $0 tier (kado.so/docs, December
///   2026); any other id goes through a BYOK key and bills that upstream.
/// - Z.ai: the pricing page's free models, GLM-4.7-Flash, GLM-4.5-Flash and
///   GLM-4.6V-Flash (docs.z.ai/guides/overview/pricing, December 2026). An
///   allowlist: GLM-5.x Flash and every FlashX are paid.
/// - Cloudflare Workers AI: the 10,000 free Neurons a day cover every model
///   except the ones its pricing page says need a paid plan (the Kimi K2.6+,
///   GLM-5 family, DeepSeek V4 and Inkling models), matched by family so a
///   new release in one of those stays paid.
/// - Groq: the free plan serves every model it lists, rate-limited.
/// - Cohere: a trial key is free on every chat model, 1,000 calls a month.
/// - NVIDIA: build.nvidia.com's API catalogue is free for prototyping with
///   a developer account, rate-limited, on every hosted model.
/// - Command Code: its `:free` models (`flint-v1.1:free`, …) cost nothing,
///   with a daily request cap; everything else bills credits at the model's
///   own API rate (commandcode.ai/docs/resources/pricing-limits, December
///   2026). Its pricing page says a free model still needs $1 of credits on
///   the account.
/// - Hugging Face: no free model. Inference Providers bills every call
///   against credits (none on the free plan, $2 a month on PRO), so its key
///   has no split and nothing is tagged free.
bool? benchmarkModelIsFree(AiUpstream upstream, String modelId,
    {FreeModelOffer? offer}) {
  final id = modelId.toLowerCase();
  if (offer != null) {
    final says = freeModelOfferSays(upstream, offer, id);
    if (says != null) return says;
  }
  switch (upstream) {
    case AiUpstream.openrouter:
    case AiUpstream.ollama:
    case AiUpstream.azure:
    case AiUpstream.huggingface:
      return null;
    case AiUpstream.kado:
      return id == 'kado' || id == 'kado-overflow';
    case AiUpstream.zai:
      return _zaiFreeModels.contains(id);
    case AiUpstream.cloudflare:
      return !RegExp(r'^@cf/(moonshotai/kimi-k(2\.[6-9]|[3-9])|zai-org/glm-[5-9]|'
              r'deepseek-ai/deepseek-v[4-9]|thinkingmachines/)')
          .hasMatch(id);
    case AiUpstream.groq:
    case AiUpstream.cohere:
    case AiUpstream.nvidia:
      return true;
    // Whether a harness is free depends on how it is signed in.
    case AiUpstream.agent:
      return null;
    case AiUpstream.commandcode:
      return id.endsWith(':free');
    case AiUpstream.google:
      if (id.startsWith('gemma')) return true;
      if (RegExp(r'image|omni|banana|lyria|genie|veo|imagen').hasMatch(id)) {
        return false;
      }
      return _googleFreeTier.contains(id) ||
          RegExp(r'^gemini-[\d.]+-flash(-lite)?(-preview)?(-\d\d-\d{4})?$')
              .hasMatch(id) ||
          id == 'gemini-flash-latest' ||
          id == 'gemini-flash-lite-latest';
    case AiUpstream.mistral:
      return !RegExp(r'(^|-)(large|medium)(-|$)').hasMatch(id);
    case AiUpstream.openai:
      final base = id.replaceFirst(RegExp(r'-\d{4}-\d{2}-\d{2}$'), '');
      return _openAiComplimentary.contains(base);
  }
}

/// Z.ai's free models, as its API names them.
const _zaiFreeModels = {'glm-4.7-flash', 'glm-4.5-flash', 'glm-4.6v-flash'};

/// The models to list on a benchmark-only key, given what its provider
/// [listed]. Z.ai's list leaves its free GLM-4.x Flash models out, so the
/// ones its pricing page offers today are added; Kado's two managed models
/// stand in only while its list can't be read.
List<String> benchmarkModelsWithSeeds(
    AiUpstream upstream, List<String> listed, {FreeModelOffer? offer}) {
  final seeds = switch (upstream) {
    AiUpstream.zai => offer?.free ?? _zaiFreeModels,
    AiUpstream.kado when listed.isEmpty => const {'kado', 'kado-overflow'},
    _ => const <String>{},
  };
  return seeds.isEmpty ? listed : ({...seeds, ...listed}.toList()..sort());
}

/// The Gemini API models with a free tier that the plain flash pattern in
/// [benchmarkModelIsFree] doesn't already cover.
const _googleFreeTier = {
  'gemini-helium',
  'gemini-4-hydrogen',
  'gemini-3.8-flash-tts',
  'gemini-3.8-flash-lite-tts',
  'gemini-3.1-flash-tts-preview',
  'gemini-2.5-flash-preview-tts',
  'gemini-decision-1',
  'gemini-robotics-er-2-preview',
};

/// The models in either of OpenAI's complimentary-token pools for traffic
/// shared with OpenAI, by model without its date, as the organization's
/// Data controls → Sharing page lists them (December 2026).
const _openAiComplimentary = {
  'gpt-5.4-mini',
  'gpt-5.4-nano',
  'gpt-5-mini',
  'gpt-5-nano',
  'gpt-4.1-mini',
  'gpt-4.1-nano',
  'gpt-4o-mini',
  'o3-mini',
  'o4-mini',
  'o1-mini',
  'gpt-5.4',
  'gpt-5.2',
  'gpt-5.1',
  'gpt-5',
  'gpt-4.1',
  'gpt-4o',
  'o1',
  'o3',
};

/// The worker a run belongs to: one per model, so multiple runs of one model
/// go one after another while every different model runs side by side.
String benchmarkWorkerKey(AiUpstream upstream, String model) =>
    upstream == AiUpstream.agent
        // One run per harness at a time: the runner ends every process of a
        // harness's user when a run finishes, whatever its model.
        ? 'agent|${model.split(':').first.trim().toLowerCase()}'
        : '${upstream.name}|${model.trim().toLowerCase()}';

/// Which of [runs] to start now, as indexes into it, oldest first.
///
/// [runs] are in queue order; `active` ones already hold a worker. Each
/// distinct model gets one worker, so a waiting run starts as soon as no other
/// run of its worker is active.
List<int> benchmarkRunsToStart(
  List<({String worker, bool active})> runs,
) {
  final busy = {
    for (final r in runs)
      if (r.active) r.worker
  };
  final start = <int>[];
  for (var i = 0; i < runs.length; i++) {
    final run = runs[i];
    if (run.active || !busy.add(run.worker)) continue;
    start.add(i);
  }
  return start;
}
