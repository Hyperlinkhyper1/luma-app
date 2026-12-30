part of 'api.dart';

/// One "Add benchmark" run: a model writing one test's scene on one of the
/// server's keys, from the request to the saved roster entry. Running, queued,
/// and submitted batch runs are persisted so they survive a server restart.
class BenchmarkGenJob {
  BenchmarkGenJob({
    required this.id,
    required this.kind,
    required this.sceneId,
    required this.name,
    required this.vendor,
    required this.route,
    required this.prompt,
    required this.maxTokens,
    required this.startedAtMs,
    this.batchId,
    this.replaces = false,
    this.resumeRun,
    this.provider,
    this.providerName,
    this.providerInput,
    this.providerOutput,
    this.autoCompact = false,
    this.compactAttempt = 0,
    this.batchStartedAtMs,
    this.priorInputTokens = 0,
    this.priorOutputTokens = 0,
    this.priorTotalTokens = 0,
    this.priorCachedTokens = 0,
    this.partOneAnswer,
  });

  /// Rebuilds a run saved by [toState] after a restart.
  static BenchmarkGenJob? fromState(Map<String, dynamic> j) {
    final upstream = AiUpstream.parseAny(j['upstream'] as String?);
    final batchId = j['batchId'];
    final attempt = (j['compactAttempt'] as num?)?.toInt() ?? 0;
    final prompt = j['prompt'] as String? ?? '';
    final status = j['status'] == 'failed' || j['status'] == 'stopped'
        ? j['status'] as String
        : 'running';
    final running = status == 'running';
    if (upstream == null ||
        (batchId is! String &&
            !(running && (j['waiting'] == true || prompt.isNotEmpty)) &&
            !((attempt > 0 || j['outputCapSent'] == false) &&
                prompt.isNotEmpty)) ||
        (batchId is String && batchId.isEmpty)) return null;
    final effort = j['effort'] as String? ?? '';
    final priorInputTokens = (j['priorInputTokens'] as num?)?.toInt() ?? 0;
    final priorOutputTokens = (j['priorOutputTokens'] as num?)?.toInt() ?? 0;
    final priorTotalTokens = (j['priorTotalTokens'] as num?)?.toInt() ?? 0;
    final priorCachedTokens = (j['priorCachedTokens'] as num?)?.toInt() ?? 0;
    final resetInFlight = running && batchId == null;
    final job = BenchmarkGenJob(
      id: j['id'] as String,
      kind: j['kind'] as String,
      sceneId: j['sceneId'] as String,
      name: j['name'] as String,
      vendor: j['vendor'] as String? ?? '',
      route: AiModeRoute(upstream, j['model'] as String,
          reasoningEffort: effort.isEmpty ? null : effort),
      prompt: prompt,
      autoCompact: j['autoCompact'] == true && prompt.isNotEmpty,
      compactAttempt: attempt.clamp(0, benchmarkCompactAttemptLimit(upstream)),
      batchStartedAtMs: (j['batchStartedAtMs'] as num?)?.toInt(),
      priorInputTokens: priorInputTokens,
      priorOutputTokens: priorOutputTokens,
      priorTotalTokens: priorTotalTokens,
      priorCachedTokens: priorCachedTokens,
      maxTokens: (j['maxTokens'] as num?)?.toInt() ?? 0,
      startedAtMs: (j['startedAtMs'] as num).toInt(),
      batchId: batchId is String ? batchId : null,
      replaces: j['replaces'] == true,
      resumeRun: j['resumeRun'] as String?,
      provider: j['provider'] as String?,
      providerName: j['providerName'] as String?,
      providerInput: (j['providerInput'] as num?)?.toDouble(),
      providerOutput: (j['providerOutput'] as num?)?.toDouble(),
      partOneAnswer: j['partOneAnswer'] as Map<String, dynamic>?,
    )
      ..retryEffort = j['retryEffort'] as String?
      ..overthought = j['overthought'] == true
      ..compactFeedback = j['compactFeedback'] as String?
      ..resumeFrom = j['resumeFrom'] as String?
      ..keptChars = (j['keptChars'] as num?)?.toInt() ?? 0
      ..thoughtSummary = j['thoughtSummary'] as String? ?? ''
      ..thoughtSummaries = (j['thoughtSummaries'] as num?)?.toInt() ?? 0
      ..encryptedReasoning = j['encryptedReasoning'] as bool? ?? true
      ..idea = j['idea'] as String? ?? ''
      ..buildFixes = (j['buildFixes'] as num?)?.toInt() ?? 0
      ..fixPrompt = j['fixPrompt'] as String?
      ..status = status
      ..error = resetInFlight ? null : j['error'] as String?
      ..resultStatus = resetInFlight ? null : j['resultStatus'] as String?
      ..resultReason = resetInFlight ? null : j['resultReason'] as String?
      ..validation = resetInFlight ? null : j['validation'] as String?
      ..finishReason = resetInFlight ? null : j['finishReason'] as String?
      ..nativeFinishReason =
          resetInFlight ? null : j['nativeFinishReason'] as String?
      ..httpStatus = resetInFlight ? null : (j['httpStatus'] as num?)?.toInt()
      ..chars = resetInFlight ? 0 : (j['chars'] as num?)?.toInt() ?? 0
      ..tokens = resetInFlight
          ? priorTotalTokens
          : (j['tokens'] as num?)?.toInt() ?? 0
      ..outputTokens = resetInFlight
          ? priorOutputTokens
          : (j['outputTokens'] as num?)?.toInt() ?? 0
      ..inputTokens = resetInFlight
          ? priorInputTokens
          : (j['inputTokens'] as num?)?.toInt() ?? 0
      ..cachedTokens = resetInFlight
          ? priorCachedTokens
          : (j['cachedTokens'] as num?)?.toInt() ?? 0
      ..outputCapSent = j['outputCapSent'] as bool? ?? true
      ..hasOutput = resetInFlight ? false : j['hasOutput'] == true
      ..finishedAtMs =
          resetInFlight ? null : (j['finishedAtMs'] as num?)?.toInt()
      ..batchStatus = j['batchStatus'] as String?;
    if (j['responsesApi'] case final bool v) job.responsesApi = v;
    return job;
  }

  final String id;
  final String kind;
  final String sceneId;
  final String name;
  final String vendor;
  final AiModeRoute route;
  final String prompt;

  /// For a scored text test the same model already did part one of: that
  /// answer. This run then only asks part two and joins the two.
  final Map<String, dynamic>? partOneAnswer;
  final int maxTokens;
  int startedAtMs;
  final bool autoCompact;
  int compactAttempt;

  /// How many compact retries this run may make.
  int get compactAttemptLimit => benchmarkCompactAttemptLimit(route.upstream);

  /// The lower reasoning effort a compact retry runs at after the previous
  /// attempt thought its whole output budget away, and whether it did.
  String? retryEffort;
  bool overthought = false;
  String? compactFeedback;

  /// For an "Add models" run: the description it makes.
  String idea = '';

  /// How many times the model was already asked to fix a script that failed
  /// in Blender or in the document runner.
  int buildFixes = 0;

  /// For a document or Blender test: why its script failed, and the prompt
  /// that asks the model to fix it, which then replaces [prompt].
  String? scriptError;
  String scriptTrace = '';
  String? fixPrompt;
  String get requestPrompt => fixPrompt ?? prompt;

  /// How many times the run started over after a content filter cut it off.
  int filterRetries = 0;

  /// Set once a reply thought its whole budget away and its planning was
  /// handed back: every Azure follow-up after that runs with reasoning off.
  bool planningHandedBack = false;

  /// Set when the deployment refused a handoff's prefilled reply
  /// ([kBenchmarkPagePrefill]); later handoffs go without one.
  bool prefillRefused = false;

  /// Whether the next request starts the model's reply for it.
  bool get sendsPrefill =>
      route.upstream == AiUpstream.azure &&
      !prefillRefused &&
      (continuation?.prefill.isNotEmpty ?? false);

  /// The effort the next request asks for.
  String? get effort => retryEffort ?? route.reasoningEffort;
  int? batchStartedAtMs;
  int priorInputTokens;
  int priorOutputTokens;
  int priorTotalTokens;
  int priorCachedTokens;

  /// True when this run writes a new page for an existing entry (same id,
  /// name and company) instead of adding one. The old page is backed up.
  final bool replaces;

  /// The stopped tool-calling run this one goes on from, and whether what
  /// this run made is kept to go on from in turn.
  final String? resumeRun;
  bool resumable = false;

  /// The one OpenRouter provider the run is pinned to (`deepinfra/fp8`),
  /// with its name and the per-million prices it listed when the run
  /// started. Null lets OpenRouter route as it likes.
  final String? provider;
  final String? providerName;
  final double? providerInput;
  final double? providerOutput;

  /// Runs through OpenRouter's Batch API: half price, no stream, done
  /// within 24 hours.
  bool get batch => isBenchmarkBatchModel(route.upstream, route.model);

  /// OpenRouter's id once the batch is submitted, and its last status.
  String? batchId;
  String? batchStatus;

  /// running · done · failed · stopped
  String status = 'running';

  /// connecting · thinking · writing · retrying · saving while streaming;
  /// compacting before a shorter retry; a batch is
  /// submitting · queued · generating · saving.
  String phase = 'queued';
  bool active = false;
  int? finishedAtMs;
  int chars = 0;
  int reasoningChars = 0;
  int tokens = 0;
  String? finishReason;
  String? nativeFinishReason;
  String? resultStatus;
  String? resultReason;
  String? validation;
  int? httpStatus;
  int outputTokens = 0;

  /// Every prompt token, of which [cachedTokens] came out of a cache.
  int inputTokens = 0;
  int cachedTokens = 0;

  /// Sets the run's counts to every earlier request plus [current].
  void count(AiCallUsage current) {
    tokens = priorTotalTokens + current.totalTokens;
    outputTokens = priorOutputTokens + current.outputTokens;
    inputTokens = priorInputTokens + current.inputTokens;
    cachedTokens = priorCachedTokens + current.cacheReadTokens;
  }

  BenchmarkTokenUse? get tokenUse => BenchmarkTokenUse.counted(
      input: inputTokens, output: outputTokens, cached: cachedTokens);

  /// Adds a finished request's [usage], before the next one starts.
  void carry(AiCallUsage usage) {
    priorInputTokens += usage.inputTokens;
    priorOutputTokens += usage.outputTokens;
    priorTotalTokens += usage.totalTokens;
    priorCachedTokens += usage.cacheReadTokens;
    count(const AiCallUsage());
  }

  bool outputCapSent = true;
  bool hasResult = false;

  /// How many times the upstream failed on its own end (a 5xx, a timeout,
  /// a dropped stream) and the run started over, and the last such failure.
  int upstreamRetries = 0;
  String? retryReason;
  int? retryAtMs;

  /// Failures that triggered recovery attempts, oldest first.
  List<String> retryReasons = [];

  /// The follow-up request the next stream sends on a small-quota Azure
  /// deployment, or null for an attempt's first request; how many
  /// follow-ups this attempt has sent; and the last one's output cap.
  AzureContinuationPlan? continuation;
  int continuations = 0;
  int? continuationCap;

  /// The model's earlier thinking compacted into short notes, which every
  /// follow-up carries instead of the raw reasoning; how many times it was
  /// written; and the reasoning it last summarized, so the same text is
  /// never summarized twice.
  String thoughtSummary = '';
  int thoughtSummaries = 0;
  String _summarizedReasoning = '';

  /// The model's own planning from replies that never started the page, as it
  /// was written, for a handoff to a model whose context has room for it
  /// ([benchmarkPlanningChars]); empty on any other run.
  String planning = '';

  /// The page a compact retry continues from instead of starting over, set
  /// when the previous attempt ran out with a page begun; and how many
  /// characters of written page compact retries kept in all.
  String? resumeFrom;
  int keptChars = 0;

  /// The `reasoning_effort` values the upstream listed when it refused the
  /// one sent (empty: it refuses the field), or null before any refusal.
  List<String>? acceptedEfforts;

  /// Whether a tool-calling run's model only takes tools on the Responses API,
  /// and whether that can hand its reasoning back encrypted.
  late bool responsesApi = route.upstream == AiUpstream.openai;
  bool encryptedReasoning = true;

  /// Characters a token in this run's conversation, for a small quota.
  double toolCharsPerToken = kAzureToolCharsPerToken;

  /// The most output a refusal said this run's model gives in one reply.
  int? toolOutputLimit;


  BenchmarkRateLimit? rateLimit;
  String? error;

  /// An agent-harness run's last lines of output, as the runner reports
  /// them while it works and when it ends.
  String? agentLog;
  Map<String, Object> publish = const {};
  bool hasOutput = false;
  bool stopRequested = false;
  HttpClient? client;

  /// Cuts a batch's wait between polls short, so Stop lands at once.
  Completer<void>? wake;

  Map<String, Object?> toJson() => {
        'id': id,
        'kind': kind,
        'kindLabel': kBenchmarkPrompts[kind]?.label ?? kAssetKinds[kind] ?? kind,
        'sceneId': sceneId,
        'name': name,
        'vendor': vendor,
        'upstream': route.upstream.name,
        'upstreamLabel': route.upstream.label,
        'model': route.model,
        'effort': route.reasoningEffort ?? '',
        'maxTokens': maxTokens,
        'autoCompact': autoCompact,
        'compactAttempt': compactAttempt,
        'compactAttemptLimit': compactAttemptLimit,
        'retryEffort': retryEffort,
        'status': status,
        'waiting': status == 'running' && !active,
        'phase': phase,
        'startedAtMs': startedAtMs,
        'finishedAtMs': finishedAtMs,
        'chars': chars,
        'reasoningChars': reasoningChars,
        'tokens': tokens,
        'finishReason': finishReason,
        'nativeFinishReason': nativeFinishReason,
        'resultStatus': resultStatus,
        'resultReason': resultReason,
        'validation': validation,
        'httpStatus': httpStatus,
        'outputTokens': outputTokens,
        'inputTokens': inputTokens,
        'cachedTokens': cachedTokens,
        'outputCapSent': outputCapSent,
        'hasResult': hasResult,
        'upstreamRetries': upstreamRetries,
        'upstreamRetryLimit': kBenchmarkRetryBackoff.length,
        'retryReason': retryReason,
        'retryAtMs': retryAtMs,
        'retryReasons': retryReasons,
        'continuations': continuations,
        'continuationLimit': route.upstream == AiUpstream.azure
            ? kAzureMaxContinuations
            : kBenchmarkMaxContinuations,
        'continuationCap': continuationCap,
        'buildFixes': buildFixes,
        'buildFixLimit': kDocumentMaxFixes,
        'filterRetries': filterRetries,
        'filterRetryLimit': kBenchmarkMaxFilterRetries,
        'thoughtSummaries': thoughtSummaries,
        if (thoughtSummary.isNotEmpty) 'thoughtSummary': thoughtSummary,
        'keptChars': keptChars,
        'error': error,
        'hasOutput': hasOutput,
        'batch': batch,
        'batchStatus': batchStatus,
        'batchId': batchId,
        'replaces': replaces,
        'partTwoOnly': partOneAnswer != null,
        'resumed': resumeRun != null,
        if (toolBenchmarks.containsKey(kind)) 'tools': true,
        'resumable': resumable,
        'provider': provider,
        'providerName': providerName,
        'providerInput': providerInput,
        'providerOutput': providerOutput,
        'agent': route.upstream == AiUpstream.agent,
        if (agentLog != null) 'agentLog': agentLog,
        ...publish,
      };

  Map<String, Object?> toState() => {
        'id': id,
        'kind': kind,
        'sceneId': sceneId,
        'name': name,
        'vendor': vendor,
        'upstream': route.upstream.name,
        'model': route.model,
        'effort': route.reasoningEffort ?? '',
        'maxTokens': maxTokens,
        'autoCompact': autoCompact,
        'compactAttempt': compactAttempt,
        'retryEffort': retryEffort,
        'overthought': overthought,
        'compactFeedback': compactFeedback,
        if (resumeFrom != null) 'resumeFrom': resumeFrom,
        if (keptChars > 0) 'keptChars': keptChars,
        if (thoughtSummary.isNotEmpty) 'thoughtSummary': thoughtSummary,
        if (thoughtSummaries > 0) 'thoughtSummaries': thoughtSummaries,
        'responsesApi': responsesApi,
        'encryptedReasoning': encryptedReasoning,
        if (idea.isNotEmpty) 'idea': idea,
        if (buildFixes > 0) 'buildFixes': buildFixes,
        if (fixPrompt != null) 'fixPrompt': fixPrompt,
        'prompt': prompt,
        'batchStartedAtMs': batchStartedAtMs,
        'priorInputTokens': priorInputTokens,
        'priorOutputTokens': priorOutputTokens,
        'priorTotalTokens': priorTotalTokens,
        'priorCachedTokens': priorCachedTokens,
        'startedAtMs': startedAtMs,
        'batchId': batchId,
        'batchStatus': batchStatus,
        'status': status,
        'waiting': status == 'running' && !active,
        'resultStatus': resultStatus,
        'resultReason': resultReason,
        'validation': validation,
        'finishReason': finishReason,
        'nativeFinishReason': nativeFinishReason,
        'httpStatus': httpStatus,
        'chars': chars,
        'tokens': tokens,
        'outputTokens': outputTokens,
        'inputTokens': inputTokens,
        'cachedTokens': cachedTokens,
        'outputCapSent': outputCapSent,
        'hasOutput': hasOutput,
        'error': error,
        'finishedAtMs': finishedAtMs,
        'replaces': replaces,
        if (partOneAnswer != null) 'partOneAnswer': partOneAnswer,
        if (resumeRun != null) 'resumeRun': resumeRun,
        'provider': provider,
        'providerName': providerName,
        'providerInput': providerInput,
        'providerOutput': providerOutput,
      };
}

/// How many compact retries a run on [upstream] may make: more on Azure,
/// whose usage costs nothing here, so a run there keeps trying to finish.
int benchmarkCompactAttemptLimit(AiUpstream upstream) =>
    upstream == AiUpstream.azure
        ? kAzureMaxCompactAttempts
        : kBenchmarkMaxCompactAttempts;

final _benchmarkGenJobs = <BenchmarkGenJob>[];

/// The run log of each data directory.
final _benchmarkRunLogs = <String, BenchmarkRunLog>{};
Future<void> _benchmarkStateWrite = Future.value();
var _nextBenchmarkRunNumber = 0;

final _generatedBenchmarkDescription = RegExp(
    r'^(?:(?:API|Agent) · )?(?:Generated|Regenerated) from the admin dashboard: ');
final _generatedBenchmarkEffort =
    RegExp(r' · (none|minimal|low|medium|high|xhigh|max|ultra) reasoning\b');

bool _matchesSavedBenchmarkEffort(String description, String effort) {
  if (!_generatedBenchmarkDescription.hasMatch(description)) {
    // Older entries identify their reasoning level in the display name.
    // An unsuffixed legacy name counts as the model's default.
    return effort != 'none';
  }
  return (_generatedBenchmarkEffort.firstMatch(description)?[1] ?? '') ==
      effort;
}

/// Whether a saved entry's [description] says [model] made it at [effort].
bool benchmarkMadeBy(String description, String model, String effort) =>
    _generatedBenchmarkDescription.hasMatch(description) &&
    _matchesSavedBenchmarkEffort(description, effort) &&
    RegExp(' · ${RegExp.escape(model)}(?= · | \\(|\\.\$)').hasMatch(description);

/// OpenRouter's provider list per model, kept a few minutes so opening the
/// list and then starting the run read the same prices.
final _benchmarkProviderCache =
    <String, (DateTime, List<Map<String, Object?>>)>{};

/// The benchmark-only upstreams' model lists (OpenAI, Ollama Cloud, and the
/// other keys in [kBenchmarkListedUpstreams]), kept 15 minutes so opening
/// the dashboard doesn't ask every time.
final _benchmarkUpstreamModelCache = <AiUpstream, (DateTime, List<String>)>{};

/// The benchmark-only upstreams whose models [benchmarkUpstreamModels]
/// lists for the Add benchmark dialog. Azure lists deployments its own way.
const kBenchmarkListedUpstreams = [
  AiUpstream.openai,
  AiUpstream.ollama,
  AiUpstream.kado,
  AiUpstream.zai,
  AiUpstream.cloudflare,
  AiUpstream.groq,
  AiUpstream.cohere,
  AiUpstream.huggingface,
  AiUpstream.nvidia,
  AiUpstream.commandcode,
  AiUpstream.agent,
];

/// Where each benchmark-only upstream lists its models, tried in order.
/// Ollama's OpenAI-compatible `/v1/models` comes first, its own `/api/tags`
/// second. Cohere lists on its `.com` host, chat models only; Workers AI
/// under the account, text generation only.
List<String> _benchmarkUpstreamModelUrls(
        ServerConfig config, AiUpstream upstream) =>
    switch (upstream) {
      AiUpstream.openai => ['https://api.openai.com/v1/models'],
      AiUpstream.ollama => [
          'https://ollama.com/v1/models',
          'https://ollama.com/api/tags',
        ],
      AiUpstream.kado => ['https://api.kado.so/v1/models'],
      AiUpstream.zai => ['https://api.z.ai/api/paas/v4/models'],
      AiUpstream.cloudflare => [
          if (config.cloudflareAiBase case final base?)
            '$base/models/search?task=Text%20Generation&per_page=1000',
        ],
      AiUpstream.groq => ['https://api.groq.com/openai/v1/models'],
      AiUpstream.cohere => [
          'https://api.cohere.com/v1/models?endpoint=chat&page_size=1000',
        ],
      AiUpstream.huggingface => ['https://router.huggingface.co/v1/models'],
      AiUpstream.nvidia => ['https://integrate.api.nvidia.com/v1/models'],
      AiUpstream.commandcode => [
          'https://api.commandcode.ai/provider/v1/models',
        ],
      _ => const [],
    };

/// The chat models [upstream]'s key can use, for the Add benchmark dialog,
/// plus the ones [benchmarkModelsWithSeeds] adds. Empty without a key;
/// a failed fetch keeps the last good list.
Future<List<String>> benchmarkUpstreamModels(
    ServerConfig config, AiUpstream upstream,
    {FreeModelOffer? offer}) async {
  final key = config.aiUpstreamKey(upstream);
  if (key == null || key.isEmpty) return const [];
  if (upstream == AiUpstream.agent) {
    // Read from the runner's heartbeat: each harness lists its own models.
    return agentModelIds(await AgentJobFolder(config.agentJobsDir!).status());
  }
  final listed = await _fetchBenchmarkUpstreamModels(config, upstream, key);
  return benchmarkModelsWithSeeds(upstream, listed, offer: offer);
}

Future<List<String>> _fetchBenchmarkUpstreamModels(
    ServerConfig config, AiUpstream upstream, String key) async {
  final urls = _benchmarkUpstreamModelUrls(config, upstream);
  if (urls.isEmpty) return const [];
  final cached = _benchmarkUpstreamModelCache[upstream];
  if (cached != null &&
      DateTime.now().difference(cached.$1) < const Duration(minutes: 15)) {
    return cached.$2;
  }
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
  try {
    for (final url in urls) {
      try {
        final req = await client.getUrl(Uri.parse(url));
        req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $key');
        req.headers.set(HttpHeaders.acceptHeader, 'application/json');
        final res = await req.close().timeout(const Duration(seconds: 8));
        final body = await res
            .transform(utf8.decoder)
            .join()
            .timeout(const Duration(seconds: 8));
        if (res.statusCode != HttpStatus.ok) continue;
        final ids = benchmarkUpstreamModelIds(upstream, jsonDecode(body));
        if (ids.isEmpty) continue;
        _benchmarkUpstreamModelCache[upstream] = (DateTime.now(), ids);
        return ids;
      } catch (_) {
        continue;
      }
    }
    return cached?.$2 ?? const [];
  } finally {
    client.close(force: true);
  }
}

(DateTime, List<(String, String?)>)? _azureDeploymentCache;

/// The deployments on the server's Azure AI Foundry resource, as deployment
/// name → model, for the Add benchmark dialog. A run's `model` is the
/// deployment name. Azure lists them through the classic data-plane route;
/// where that answers nothing, the names in LUMA_AZURE_FOUNDRY_DEPLOYMENTS
/// are listed, and any other one can still be typed into the dialog.
Future<List<(String, String?)>> azureFoundryDeployments(
    ServerConfig config) async {
  final base = config.azureFoundryEndpoint;
  final key = config.aiUpstreamKey(AiUpstream.azure);
  final extra = config.azureFoundryDeployments;
  if (base == null || key == null || key.isEmpty) return const [];
  final cached = _azureDeploymentCache;
  if (cached != null &&
      DateTime.now().difference(cached.$1) < const Duration(minutes: 15)) {
    return cached.$2;
  }
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
  try {
    final origin = base.substring(0, base.length - '/openai/v1'.length);
    final req = await client
        .getUrl(Uri.parse('$origin/openai/deployments?api-version=2022-12-01'));
    final auth = config.aiUpstreamAuthHeader(AiUpstream.azure);
    req.headers.set(auth.key, auth.value);
    final res = await req.close().timeout(const Duration(seconds: 8));
    final body = await res
        .transform(utf8.decoder)
        .join()
        .timeout(const Duration(seconds: 8));
    final list = azureFoundryDeploymentsFrom(
        res.statusCode == HttpStatus.ok ? jsonDecode(body) : null,
        extra: extra);
    if (res.statusCode == HttpStatus.ok) {
      _azureDeploymentCache = (DateTime.now(), list);
      return list;
    }
    return cached?.$2 ?? list;
  } catch (_) {
    return cached?.$2 ?? azureFoundryDeploymentsFrom(null, extra: extra);
  } finally {
    client.close(force: true);
  }
}

/// Every text-output model the server's Azure AI Foundry resource offers,
/// for the Add benchmark dialog: its deployments first, which a run can use
/// by name, then the rest of its model catalogue, which has to be deployed
/// in the Foundry portal before a run on it can answer.
Future<List<AzureFoundryModel>> azureFoundryModels(ServerConfig config) async {
  final base = config.azureFoundryEndpoint;
  final key = config.aiUpstreamKey(AiUpstream.azure);
  final deployments = azureFoundryDeployments(config);
  final catalog = base == null || key == null || key.isEmpty
      ? Future.value(const <String>[])
      : fetchAzureFoundryCatalog(
          base, config.aiUpstreamAuthHeader(AiUpstream.azure));
  return azureFoundryPickerModels(await deployments, await catalog);
}

extension BenchmarkGenerateApi on Api {
  static const _keepJobs = 20;
  static const _defaultMaxTokens = 64000;
  static const _maxPromptChars = 200000;

  /// No bytes for this long and the upstream is taken to have hung. Thinking
  /// models stay quiet a while before the first token, but streaming
  /// upstreams send keep-alives or reasoning chunks well inside this.
  static const _idleTimeout = Duration(minutes: 8);
  static const _totalTimeout = Duration(minutes: 90);

  /// OpenRouter's completion window is 24 h; a little slack before giving up.
  static const _batchTimeout = Duration(hours: 26);
  static const _batchPollEvery = Duration(seconds: 30);
  static const _openRouterApi = 'https://openrouter.ai/api/v1';

  String get _genOutputDir => '${config.dataDir}/benchmark_runs';
  File get _batchStateFile => File('$_genOutputDir/batches.json');
  BenchmarkRunLog get _benchmarkRunLog {
    final path = '${config.dataDir}/benchmark_run_log.json';
    return _benchmarkRunLogs.putIfAbsent(path, () => BenchmarkRunLog(path));
  }

  /// Keeps what a finished [job] used, retries included, for the estimates.
  /// An agent's CLI works for as long as it likes, and a resumed run only
  /// counted its second half, like one that only did a test's part two; none
  /// of them says what a normal run uses.
  Future<void> _logBenchmarkRun(BenchmarkGenJob job) async {
    if (job.status != 'done' ||
        job.outputTokens <= 0 ||
        job.resumeRun != null ||
        job.partOneAnswer != null ||
        job.route.upstream == AiUpstream.agent ||
        !kBenchmarkPrompts.containsKey(job.kind)) {
      return;
    }
    await _benchmarkRunLog.add((
      kind: job.kind,
      model: benchmarkModelKey(job.route.model),
      effort: job.route.reasoningEffort ?? '',
      output: job.outputTokens,
    ));
  }

  /// Looks up what entries from before token counts were kept used: a
  /// tool-calling run's replay says it, and AI Usage has the other runs.
  Future<void> findBenchmarkTokenUse() async {
    try {
      final known = await aiBenchmarks.tokenUses();
      final times = await aiBenchmarks.sceneTimes();
      final found = <String, BenchmarkTokenUse>{};
      final runs = <SavedBenchmarkRun>[];
      for (final e in await aiBenchmarks.editableEntries()) {
        final id = e['id'] as String;
        if (toolBenchmarks.containsKey(e['kind'])) {
          if (known.containsKey(id)) continue;
          final page = await aiBenchmarks.storedScene(id);
          final replay = page == null ? null : toolReplayData(page.bytes);
          int sum(String name) => [
                for (final side in ['mainTokens', 'helperTokens'])
                  if (replay?[side] case final Map used)
                    (used[name] as num?)?.toInt() ?? 0,
              ].fold(0, (a, b) => a + b);
          final use = BenchmarkTokenUse.counted(
              input: sum('input'),
              output: sum('output'),
              cached: sum('cached'));
          if (use != null) found[id] = use;
        } else if (times[id] case final at?) {
          runs.add((
            id: id,
            description: e['description'] as String,
            savedAtMs: at,
          ));
        }
      }
      final owner = store.userIdByEmail[benchmarkRepairOwner];
      if (owner != null) {
        found.addAll(matchBenchmarkTokenUse(runs, aiUsage.usageCalls(owner)));
      }
      await aiBenchmarks.addTokenUses(found);
    } catch (e) {
      stderr.writeln('[luma] could not look up benchmark token use: $e');
    }
  }

  /// Picks back up the runs and batches that were active or queued when the
  /// server last stopped so they keep going after a restart.
  Future<void> resumeBenchmarkBatches() async {
    List<dynamic> saved;
    try {
      if (!await _batchStateFile.exists()) return;
      saved = jsonDecode(await _batchStateFile.readAsString()) as List;
    } catch (e) {
      stderr.writeln('[luma] could not read pending benchmark batches: $e');
      return;
    }
    for (final raw in saved) {
      if (raw is! Map<String, dynamic>) continue;
      final BenchmarkGenJob? job;
      try {
        job = BenchmarkGenJob.fromState(raw);
      } catch (_) {
        continue;
      }
      if (job == null || _benchmarkGenJobs.any((j) => j.id == job!.id)) {
        continue;
      }
      job.phase = 'queued';
      job.hasResult = await File('$_genOutputDir/${job.id}.json').exists();
      _benchmarkGenJobs.add(job);
      // Failed and stopped ones come back as cards that can be checked again.
    }
    _scheduleBenchmarkGen();
  }

  /// Saves active and queued runs, plus submitted batches that may still
  /// finish at OpenRouter. Dismissing a card drops it.
  Future<void> _saveBenchmarkBatches() async {
    final pending = [
      for (final j in _benchmarkGenJobs)
        if (j.status == 'running' ||
            (j.batch &&
                (j.batchId != null ||
                    j.compactAttempt > 0 ||
                    !j.outputCapSent) &&
                j.status != 'done'))
          j.toState(),
    ];
    final encoded = jsonEncode(pending);
    _benchmarkStateWrite = _benchmarkStateWrite.then((_) async {
      try {
        await Directory(_genOutputDir).create(recursive: true);
        await _batchStateFile.writeAsString(encoded, flush: true);
      } on FileSystemException catch (e) {
        stderr.writeln('[luma] could not save pending benchmark batches: $e');
      }
    });
    await _benchmarkStateWrite;
  }

  /// One worker per model: runs of one model wait for each other, while every
  /// different model runs side by side. That also keeps a free OpenRouter route
  /// or a small-quota Azure deployment to one request at a time, as their
  /// limits need.
  void _scheduleBenchmarkGen() {
    final queue = [
      for (final j in _benchmarkGenJobs)
        if (j.status == 'running' || j.active) j,
    ];
    final start = benchmarkRunsToStart([
      for (final j in queue)
        (worker: benchmarkWorkerKey(j.route.upstream, j.route.model), active: j.active),
    ]);
    for (final i in start) {
      final job = queue[i];
      job.active = true;
      if (job.batchId == null) {
        job.startedAtMs = DateTime.now().millisecondsSinceEpoch;
      }
      unawaited(_runBenchmarkGen(job));
    }
    unawaited(_saveBenchmarkBatches());
  }

  /// Everything the dialog needs: the tests with their default prompts, the
  /// server's keys, the efforts, and every recent run.
  Future<Response> _adminBenchmarkGenState(Request request) async {
    final configured = config.benchmarkAiUpstreams;
    final tested = <String>{
      for (final entry in await aiBenchmarks.authoredScenes())
        benchmarkTestedKey(entry.kind, entry.model),
    };
    final runs = await _benchmarkRunLog.runs();
    final agentDir = config.agentJobsDir;
    final agentStatus =
        agentDir == null ? null : await AgentJobFolder(agentDir).status();
    if (agentDir != null) {
      // Results a restarted server lost track of would sit there forever.
      unawaited(AgentJobFolder(agentDir).sweep({
        for (final j in _benchmarkGenJobs)
          if (j.status == 'running') j.id,
      }));
    }
    final agentHost = agentDir == null ? null : await _power.agentsState();
    return jsonResponse(200, {
      if (agentDir != null)
        'agentRunner': {
          ...agentStatus?.toJson(DateTime.now()) ??
              {'online': false, 'harnesses': const []},
          // What the host watcher, which starts it, says about it.
          'host': agentHost,
          if (agentHost == 'failed') 'hostLog': await _power.agentsLog(),
        },
      'tests': [
        for (final e in kBenchmarkPrompts.entries)
          {
            'kind': e.key,
            'label': e.value.label,
            'prompt': benchmarkPromptFor(e.key),
            'scored': benchmarkTasks.containsKey(e.key),
            'lot': benchmarkDealsLot(e.key),
            'typicalOutput': benchmarkTypicalOutput(e.key, runs),
            'extraInput': kBenchmarkExtraInput[e.key] ?? 0,
            // A tool test is dozens of requests, each with the whole
            // conversation so far.
            if (kBenchmarkLoopInput[e.key] case final loop?)
              'loopInput': {'fresh': loop.fresh, 'cached': loop.cached},
            // Calls luma's tools while running: no batch.
            if (toolBenchmarks.containsKey(e.key)) 'tools': true,
          },
      ],
      'costModel': benchmarkCostModelJson(runs),
      'keys': [
        for (final u in AiUpstream.values)
          if (u != AiUpstream.mistral) {
            'upstream': u.name,
            'label': u.label,
            'configured': configured.contains(u),
          },
      ],
      'efforts': [
        for (final e in kBenchmarkEfforts.entries)
          {'value': e.key, 'label': e.key.isEmpty ? "Model's default" : e.key},
      ],
      'defaultMaxTokens': _defaultMaxTokens,
      'tested': [...tested],
      'github': benchmarkGithub.enabled,
      'jobs': [
        for (final j in _benchmarkGenJobs.reversed)
          if (j.status == 'running' && j.active) j.toJson(),
        for (final j in _benchmarkGenJobs.reversed)
          if (!(j.status == 'running' && j.active)) j.toJson(),
      ],
      'unfinished': await _unfinishedToolRuns(),
    });
  }

  Future<Response> _adminBenchmarkAgentLogin(Request request) async {
    final dir = config.agentJobsDir;
    if (dir == null || !Platform.isLinux) {
      return errorResponse(503, 'unavailable', 'Agent sign-in is unavailable.');
    }
    if (request.mimeType != 'application/json') {
      return errorResponse(415, 'bad_request', 'Send a JSON sign-in request.');
    }
    final Map<String, dynamic> body;
    try {
      body = await Api._readJson(request, maxBytes: 4096);
    } on FormatException {
      return errorResponse(400, 'bad_request', 'Invalid sign-in request.');
    }
    if (!kAgentHarnessIds.contains(body['harness']) ||
        !const ['start', 'configure', 'status', 'input', 'cancel']
            .contains(body['action'])) {
      return errorResponse(
          400, 'bad_request', 'Pick an agent and sign-in action.');
    }
    final credential = _hasValidAdminSession(request)
        ? _adminSessionToken(request)!
        : request.headers['x-admin-key']!;
    final owner = c.Hmac(c.sha256, store.serverSecret)
        .convert(utf8.encode('agent-login:$credential'))
        .toString();
    try {
      final result = await AgentJobFolder(dir).login({...body, 'owner': owner});
      return jsonResponse(result['state'] != null ? 200 : 409, result)
          .change(headers: {'Cache-Control': 'no-store'});
    } catch (_) {
      return errorResponse(503, 'unavailable',
          'The agent runner did not respond. Check its status and try again.');
    }
  }

  Future<Response> _adminBenchmarkAgentRefresh(Request request) async {
    final dir = config.agentJobsDir;
    if (dir == null) {
      return errorResponse(503, 'unavailable', 'Agent runner is unavailable.');
    }
    String? harness;
    if (request.mimeType == 'application/json') {
      try {
        final body = await Api._readJson(request, maxBytes: 1024);
        final raw = body['harness'];
        if (raw is String && raw.isNotEmpty) {
          if (!kAgentHarnessIds.contains(raw)) {
            return errorResponse(400, 'bad_request', 'Unknown agent harness.');
          }
          harness = raw;
        }
      } on FormatException {
        return errorResponse(400, 'bad_request', 'Invalid refresh request.');
      }
    }
    final folder = AgentJobFolder(dir);
    final before = await folder.status();
    if (before == null || !before.onlineAt(DateTime.now())) {
      return errorResponse(503, 'unavailable', 'Agent runner is offline.');
    }
    final requestedAtMs = await folder.requestRefresh(harness: harness);
    final deadline = DateTime.now().add(const Duration(seconds: 25));
    var latest = before;
    var completed = false;
    while (DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      final next = await folder.status();
      if (next != null) {
        latest = next;
        if (next.refreshAckMs >= requestedAtMs) {
          completed = true;
          break;
        }
      }
    }
    final agentHost = await _power.agentsState();
    return jsonResponse(200, {
      'ok': true,
      'pending': !completed,
      'agentRunner': {
        ...latest.toJson(DateTime.now()),
        'host': agentHost,
        if (agentHost == 'failed') 'hostLog': await _power.agentsLog(),
      },
    }).change(headers: {'Cache-Control': 'no-store'});
  }

  /// The providers OpenRouter serves one model through, with their prices,
  /// for the dialog's provider list.
  Future<Response> _adminBenchmarkGenProviders(Request request) async {
    final model = benchmarkBatchBaseModel(
        (request.url.queryParameters['model'] ?? '').trim());
    if (!isValidAiModelId(model) || !model.contains('/')) {
      return errorResponse(400, 'bad_request', 'Pick an OpenRouter model.');
    }
    final providers = await _benchmarkProviders(model);
    if (providers == null) {
      return errorResponse(
          502, 'upstream', 'OpenRouter did not list the providers for $model.');
    }
    return jsonResponse(200, {'model': model, 'providers': providers});
  }

  /// [model]'s providers from OpenRouter, or null when it couldn't say.
  Future<List<Map<String, Object?>>?> _benchmarkProviders(String model) async {
    final cached = _benchmarkProviderCache[model];
    if (cached != null &&
        DateTime.now().difference(cached.$1) < const Duration(minutes: 10)) {
      return cached.$2;
    }
    final path = model.split('/').map(Uri.encodeComponent).join('/');
    final (status, body) =
        await _openRouterBatchCall('GET', '/models/$path/endpoints');
    if (status == HttpStatus.notFound) return const [];
    if (status != HttpStatus.ok) return null;
    final providers = benchmarkProvidersFrom(body);
    _benchmarkProviderCache[model] = (DateTime.now(), providers);
    if (_benchmarkProviderCache.length > 200) {
      _benchmarkProviderCache.remove(_benchmarkProviderCache.keys.first);
    }
    return providers;
  }

  /// Starts a run with a server-selected scene id. Explicit regenerations
  /// and multi-test reruns with skipping off reuse the matching scene id.
  Future<Response> _adminBenchmarkGenStart(Request request) async {
    if (!_sameOrigin(request)) {
      return errorResponse(403, 'bad_origin', 'Cross-origin request rejected.');
    }
    Map<String, dynamic> body;
    try {
      body = await Api._readJson(request);
    } on FormatException {
      return errorResponse(400, 'bad_request', 'Malformed request.');
    }
    String str(String k) => body[k] is String ? (body[k] as String).trim() : '';

    final upstream = AiUpstream.parseAny(str('upstream'));
    if (upstream == null) {
      return errorResponse(
          400, 'bad_request', 'Pick one of the server\'s keys.');
    }
    if (!config.benchmarkAiUpstreams.contains(upstream)) {
      return errorResponse(409, 'no_key',
          'The server has no ${upstream.label} key. Set it in the server\'s environment first.');
    }
    final model = str('model');
    if (!isValidAiModelId(model)) {
      return errorResponse(400, 'bad_request', 'Pick a model.');
    }
    final agent = upstream == AiUpstream.agent;
    if (agent) {
      final refusal = await _agentRunRefusal(model);
      if (refusal != null) return errorResponse(409, 'agent', refusal);
    }
    // Multi-test queues every picked test at every picked effort, each as a
    // run of its own on the shared queue. Each run gets its test's default
    // prompt and a name from the base name plus its effort.
    final multi = body['multi'] == true;
    List<String> strings(String k) => body[k] is List
        ? [
            for (final v in body[k] as List)
              if (v is String) v.trim()
          ].toSet().toList()
        : const [];
    // An agent run's level must be one its harness's CLI takes a flag for
    // (the runner reports them); none means the CLI's own default.
    final efforts = multi ? strings('efforts') : [str('effort')];
    final agentEfforts = agent
        ? {
            '',
            for (final e in await _agentEffortsFor(model)) e.value,
          }
        : null;
    if (efforts.isEmpty ||
        efforts.any((e) => agentEfforts != null
            ? !agentEfforts.contains(e)
            : !kBenchmarkEfforts.containsKey(e))) {
      return errorResponse(
          400,
          'bad_request',
          multi
              ? 'Pick at least one valid reasoning level.'
              : 'Pick a valid reasoning effort.');
    }
    final kinds = multi ? strings('kinds') : [str('kind')];
    if (kinds.isEmpty || kinds.any((k) => !kBenchmarkPrompts.containsKey(k))) {
      return errorResponse(400, 'bad_request',
          multi ? 'Pick at least one test.' : 'Pick a test.');
    }
    if (kinds.any(documentBenchmarks.containsKey)) {
      final refusal = await aiBenchmarks.documents?.refusal();
      if (aiBenchmarks.documents == null || refusal != null) {
        return errorResponse(409, 'documents',
            refusal ?? 'The document runner isn\'t set up (LUMA_DOCUMENT_JOBS_DIR).');
      }
    }
    if (kinds.any(toolBenchmarks.containsKey)) {
      final refusal = await _toolBenchmarkRefusal(kinds,
          agent: agent, batch: isBenchmarkBatchModel(upstream, model));
      if (refusal != null) return errorResponse(409, 'tools', refusal);
    }
    if (kinds.any(isBlenderKind)) {
      final problem = await _blenderProblem();
      if (problem != null) {
        return errorResponse(409, 'no_blender',
            'The Cathedral test is built in Blender. $problem');
      }
    }
    if (multi) {
      if (str('replaceId').isNotEmpty || str('batchId').isNotEmpty) {
        return errorResponse(400, 'bad_request',
            'A multi-test run can\'t regenerate a test or attach a batch.');
      }
      final runs = efforts.length * kinds.length;
      if (runs > kBenchmarkMultiMaxRuns) {
        return errorResponse(400, 'bad_request',
            'That is $runs runs; queue at most $kBenchmarkMultiMaxRuns at once.');
      }
    }
    final kind = kinds.first;
    // Regenerating keeps the entry's id, name and company: it is the same
    // contestant's test, written again.
    final replaceId = str('replaceId');
    Map<String, dynamic>? replacing;
    if (replaceId.isNotEmpty) {
      if (!AiBenchmarkStore.idPattern.hasMatch(replaceId)) {
        return errorResponse(400, 'bad_request', 'Invalid scene id.');
      }
      replacing = (await aiBenchmarks.editableEntries())
          .where((e) => e['id'] == replaceId)
          .firstOrNull;
      if (replacing == null) {
        return errorResponse(
            404, 'not_found', 'There is no test $replaceId to regenerate.');
      }
      if (replacing['kind'] != kind) {
        return errorResponse(400, 'bad_request',
            '$replaceId is a ${replacing['kind']} test, not $kind.');
      }
      if (_benchmarkGenJobs
              .any((j) => j.status == 'running' && j.sceneId == replaceId) ||
          benchmarkRepairJobs[replaceId]?.state == 'running') {
        return errorResponse(
            409, 'busy', '$replaceId is already being repaired or rewritten.');
      }
    }
    final name = replacing?['model'] as String? ?? str('name');
    if (name.isEmpty || name.length > 80) {
      return errorResponse(
          400, 'bad_request', 'Give the entry a name (up to 80 characters).');
    }
    final vendor = replacing?['vendor'] as String? ?? str('vendor');
    if (!AiBenchmarkStore.vendorPattern.hasMatch(vendor)) {
      return errorResponse(400, 'bad_request', 'Unknown company "$vendor".');
    }
    var prompt =
        !multi && body['prompt'] is String ? body['prompt'] as String : '';
    if (prompt.trim().isEmpty || benchmarkTasks.containsKey(kind)) {
      prompt = benchmarkPromptFor(kind);
    }
    if (prompt.length > _maxPromptChars) {
      return errorResponse(400, 'bad_request',
          'Keep the prompt under ${_maxPromptChars ~/ 1000}k characters.');
    }
    final rawMax = body['maxTokens'];
    final maxTokens =
        rawMax is num ? rawMax.toInt().clamp(1000, 256000) : _defaultMaxTokens;
    final batch = isBenchmarkBatchModel(upstream, model);
    // An already-submitted batch to wait on instead of paying for a new one,
    // e.g. one this server lost track of.
    final existingBatch = str('batchId');
    if (existingBatch.isNotEmpty) {
      if (!batch) {
        return errorResponse(400, 'bad_request',
            'A batch id only goes with an OpenRouter :batch model.');
      }
      if (!RegExp(r'^[A-Za-z0-9_-]{1,160}$').hasMatch(existingBatch)) {
        return errorResponse(400, 'bad_request', 'That isn\'t a batch id.');
      }
      if (_benchmarkGenJobs
          .any((j) => j.batchId == existingBatch && j.status == 'running')) {
        return errorResponse(
            409, 'busy', 'A run is already waiting on that batch.');
      }
    }
    // A provider pins the run to that one OpenRouter endpoint. Its prices
    // are looked up here, never taken from the client.
    final providerTag = str('provider');
    Map<String, Object?>? provider;
    if (providerTag.isNotEmpty) {
      if (upstream != AiUpstream.openrouter || batch) {
        return errorResponse(400, 'bad_request',
            'A provider can only be picked for a streamed OpenRouter run.');
      }
      if (!kOpenRouterProviderPattern.hasMatch(providerTag)) {
        return errorResponse(400, 'bad_request', 'That isn\'t a provider.');
      }
      final providers = await _benchmarkProviders(model);
      if (providers == null) {
        return errorResponse(502, 'upstream',
            'OpenRouter did not list the providers for $model. Try again, or let OpenRouter pick.');
      }
      provider = providers.where((p) => p['tag'] == providerTag).firstOrNull;
      if (provider == null) {
        return errorResponse(400, 'bad_request',
            'OpenRouter does not serve $model through $providerTag.');
      }
    }
    final entries = await aiBenchmarks.editableEntries();
    final replaceMatches = multi && body['skipTested'] == false;
    final matchingEntries = <String, List<Map<String, dynamic>>>{};
    if (replaceMatches) {
      for (final entry in entries) {
        final key = benchmarkTestedKey(
            entry['kind'] as String, entry['model'] as String);
        (matchingEntries[key] ??= []).add(entry);
      }
    }
    final taken = {
      for (final e in entries) e['id'] as String,
      for (final j in _benchmarkGenJobs)
        if (j.status == 'running') j.sceneId,
    };
    // "Only untested" leaves out every pairing the roster already has a test
    // for under the same name, or that a run is already writing.
    final tested = multi && body['skipTested'] == true
        ? {
            for (final e in entries)
              benchmarkTestedKey(e['kind'] as String, e['model'] as String),
            for (final j in _benchmarkGenJobs)
              if (j.status == 'running') benchmarkTestedKey(j.kind, j.name),
          }
        : const <String>{};
    var skipped = 0;
    // An empty max output uses the model's own maximum and allows retries.
    final auto = rawMax is! num && existingBatch.isEmpty;
    final now = DateTime.now().microsecondsSinceEpoch;
    final idBase = now < _nextBenchmarkRunNumber ? _nextBenchmarkRunNumber : now;
    final jobs = <BenchmarkGenJob>[];
    for (final effort in efforts) {
      for (final k in kinds) {
        final entryName = multi ? benchmarkDisplayName(name, effort) : name;
        final key = benchmarkTestedKey(k, entryName);
        if (tested.contains(key)) {
          skipped++;
          continue;
        }
        String? matchedId;
        var saved = replacing;
        if (replaceMatches) {
          final matches = _benchmarkGenJobs.reversed.where((j) =>
              (j.route.reasoningEffort ?? '') == effort &&
              benchmarkTestedKey(j.kind, j.name) == key);
          final pending =
              matches.where((j) => j.status == 'running' || j.active).firstOrNull;
          saved = matchingEntries[key]
              ?.where((e) => _matchesSavedBenchmarkEffort(
                  e['description'] as String, effort))
              .firstOrNull;
          final recheckable = matches
              .where((j) => j.batchId != null && j.status != 'done')
              .firstOrNull;
          matchedId =
              pending?.sceneId ?? (saved?['id'] as String?) ?? recheckable?.sceneId;
        }
        final sceneId = (replacing != null ? replaceId : matchedId) ??
            benchmarkSceneId(k, entryName, effort, taken);
        taken.add(sceneId);
        final partOne = benchmarkTasks.containsKey(k) &&
                existingBatch.isEmpty &&
                saved?['id'] == sceneId &&
                benchmarkMadeBy(saved!['description'] as String, model, effort)
            ? benchmarkTaskPartOneAnswer(utf8.decode(
                (await aiBenchmarks.storedScene(sceneId))?.bytes ?? const [],
                allowMalformed: true))
            : null;
        final runPrompt = partOne != null
            ? benchmarkTaskPartTwoPrompt(k)
            : multi
                ? benchmarkPromptFor(k)
                : prompt;
        final fullPrompt = benchmarkPromptWithLot(k, runPrompt, sceneId);
        // A small-quota Azure deployment always gets a cap that fits its
        // per-minute allowance, whatever the dialog asked for.
        final rateCap = upstream == AiUpstream.azure
            ? azureRateCappedMaxTokens(model, maxTokens, fullPrompt.length)
            : null;
        final jobAuto = auto && rateCap == null;
        // Every streamed run continues past its cap first. When the
        // continuations run out, an automatically sized one (or one on a
        // small quota) gets a compact retry that keeps the page written so
        // far and continues it more compactly; one with a typed-in cap ends
        // there, its page kept.
        jobs.add(BenchmarkGenJob(
          id: (idBase + jobs.length).toRadixString(36),
          kind: k,
          sceneId: sceneId,
          replaces: replacing != null || matchedId != null,
          name: entryName,
          vendor: vendor,
          route: AiModeRoute(upstream, model,
              reasoningEffort: effort.isEmpty ? null : effort),
          prompt: fullPrompt,
          maxTokens: rateCap ?? maxTokens,
          autoCompact: jobAuto || rateCap != null,
          startedAtMs: DateTime.now().millisecondsSinceEpoch,
          batchId: existingBatch.isEmpty ? null : existingBatch,
          provider: provider == null ? null : providerTag,
          providerName: provider?['name'] as String?,
          providerInput: provider?['input'] as double?,
          providerOutput: provider?['output'] as double?,
          partOneAnswer: partOne,
        )..outputCapSent = !jobAuto);
      }
    }
    if (jobs.isEmpty) {
      return errorResponse(409, 'already_tested',
          'Every picked test already has a run for $name at those reasoning levels.');
    }
    _nextBenchmarkRunNumber = idBase + jobs.length;
    _benchmarkGenJobs.addAll(jobs);
    await _pruneBenchmarkGenJobs();
    await _saveBenchmarkBatches();
    _scheduleBenchmarkGen();
    if (multi) {
      return jsonResponse(200, {
        'multi': true,
        'count': jobs.length,
        'skipped': skipped,
        'jobs': [for (final j in jobs) j.toJson()],
      });
    }
    return jsonResponse(200, jobs.single.toJson());
  }

  Future<Response> _adminBenchmarkGenStop(Request request) async {
    final job = _findBenchmarkGenJob(request);
    if (job == null || job.status != 'running') {
      return errorResponse(404, 'not_found', 'No running run with that id.');
    }
    job.stopRequested = true;
    if (!job.active) {
      job.status = 'stopped';
      job.finishedAtMs = DateTime.now().millisecondsSinceEpoch;
      job.resultStatus = 'STOPPED';
      job.resultReason = 'Stopped by administrator';
      await _saveBenchmarkBatches();
      return jsonResponse(200, {'ok': true});
    }
    job.client?.close(force: true);
    job.wake?.complete();
    job.wake = null;
    return jsonResponse(200, {'ok': true});
  }

  /// Cancels every run still waiting its turn in the queue, e.g. the rest of
  /// a multi-test. Runs already going carry on, and a submitted batch is
  /// left alone since it is still running at OpenRouter.
  Future<Response> _adminBenchmarkGenCancelQueued(Request request) async {
    if (!_sameOrigin(request)) {
      return errorResponse(403, 'bad_origin', 'Cross-origin request rejected.');
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    var cancelled = 0;
    for (final job in _benchmarkGenJobs) {
      if (job.status != 'running' || job.active || job.batchId != null) {
        continue;
      }
      job
        ..stopRequested = true
        ..status = 'stopped'
        ..finishedAtMs = now
        ..resultStatus = 'STOPPED'
        ..resultReason = 'Cancelled while queued';
      cancelled++;
    }
    await _saveBenchmarkBatches();
    return jsonResponse(200, {'ok': true, 'cancelled': cancelled});
  }

  Future<Response> _adminBenchmarkGenDismiss(Request request) async {
    final job = _findBenchmarkGenJob(request);
    if (job == null || job.status == 'running') {
      return errorResponse(404, 'not_found', 'No finished run with that id.');
    }
    _benchmarkGenJobs.remove(job);
    await _deleteBenchmarkGenOutput(job);
    await _saveBenchmarkBatches();
    return jsonResponse(200, {'ok': true});
  }

  /// Goes back to waiting on a batch that failed or was stopped here. The
  /// batch itself kept running at OpenRouter, so its scene can still come.
  Future<Response> _adminBenchmarkGenRecheck(Request request) async {
    final job = _findBenchmarkGenJob(request);
    if (job == null ||
        !job.batch ||
        job.batchId == null ||
        job.status == 'running' ||
        job.status == 'done') {
      return errorResponse(
          404, 'not_found', 'No submitted batch to check again with that id.');
    }
    job
      ..status = 'running'
      ..phase = 'queued'
      ..error = null
      ..resultStatus = null
      ..resultReason = null
      ..validation = null
      ..httpStatus = null
      ..hasResult = false
      ..finishedAtMs = null
      ..stopRequested = false;
    _benchmarkGenJobs.remove(job);
    _benchmarkGenJobs.add(job);
    await _saveBenchmarkBatches();
    _scheduleBenchmarkGen();
    return jsonResponse(200, job.toJson());
  }

  /// The model's raw reply, for working out why a run failed. Plain text,
  /// so a reply that is a page is shown, never run.
  Future<Response> _adminBenchmarkGenOutput(Request request) async {
    final job = _findBenchmarkGenJob(request);
    final file = job == null ? null : File('$_genOutputDir/${job.id}.txt');
    if (file == null || !await file.exists()) {
      return errorResponse(404, 'not_found', 'No saved reply for that run.');
    }
    return Response(200, body: file.openRead(), headers: {
      'Content-Type': 'text/plain; charset=utf-8',
      'Content-Security-Policy': 'sandbox',
      'X-Content-Type-Options': 'nosniff',
      'Cache-Control': 'no-store',
    });
  }

  Future<Response> _adminBenchmarkGenResult(Request request) async {
    final job = _findBenchmarkGenJob(request);
    final file = job == null ? null : File('$_genOutputDir/${job.id}.json');
    if (file == null || !await file.exists()) {
      return errorResponse(404, 'not_found', 'No saved result for that run.');
    }
    return Response(200, body: file.openRead(), headers: {
      'Content-Type': 'application/json; charset=utf-8',
      'X-Content-Type-Options': 'nosniff',
      'Cache-Control': 'no-store',
    });
  }

  BenchmarkGenJob? _findBenchmarkGenJob(Request request) {
    final id = request.params['id'];
    for (final j in _benchmarkGenJobs) {
      if (j.id == id) return j;
    }
    return null;
  }

  Future<void> _pruneBenchmarkGenJobs() async {
    while (_benchmarkGenJobs.length > _keepJobs) {
      final old = _benchmarkGenJobs.firstWhere(
          (j) => j.status != 'running' && !j.active,
          orElse: () => _benchmarkGenJobs.first);
      if (old.status == 'running' || old.active) break;
      _benchmarkGenJobs.remove(old);
      await _deleteBenchmarkGenOutput(old);
      if (old.batchId != null) await _saveBenchmarkBatches();
    }
  }

  Future<void> _deleteBenchmarkGenOutput(BenchmarkGenJob job) async {
    for (final extension in ['txt', 'json']) {
      try {
        await File('$_genOutputDir/${job.id}.$extension').delete();
      } on FileSystemException {
        // Never saved, or already gone.
      }
    }
  }

  /// What to do about an offline agent runner, given the host watcher's
  /// [state] for it (see [PowerConsole.agentsState]).
  static String _agentHostHint(String state) => switch (state) {
        'starting' || 'running' =>
          'It is starting up; its first start builds the image, which takes a few minutes.',
        'stopped' =>
          'It was shut down from the dashboard; start it with the Start button at the top right.',
        'failed' =>
          'The server could not start it and tries again every 30 minutes; '
              'the Start button at the top right tries now.',
        _ => 'Start it with `docker compose up -d --build agent-runner` in server/.',
      };

  /// The reasoning levels the agent model id [model] can run at, as the
  /// runner last reported them.
  Future<List<AgentEffort>> _agentEffortsFor(String model) async {
    final dir = config.agentJobsDir;
    final parsed = parseAgentModelId(model);
    if (dir == null || parsed == null) return const [];
    final harness = (await AgentJobFolder(dir).status())?.harness(parsed.harness);
    return harness?.effortsFor(parsed.model) ?? const [];
  }

  /// Why an agent-harness run on [model] can't start now, or null when it
  /// can: the runner is down, the harness isn't installed or signed in.
  Future<String?> _agentRunRefusal(String model) async {
    final dir = config.agentJobsDir;
    if (dir == null) return 'The agent runner isn\'t set up (LUMA_AGENT_JOBS_DIR).';
    final parsed = parseAgentModelId(model);
    if (parsed == null) {
      return 'Agent models look like harness:model, e.g. '
          'opencode:opencode/big-pickle. Harnesses: ${kAgentHarnessIds.join(', ')}.';
    }
    final status = await AgentJobFolder(dir).status();
    if (status == null || !status.onlineAt(DateTime.now())) {
      if (status != null && status.network.startsWith('error')) {
        return 'The agent runner isn\'t running. Its firewall didn\'t come up, '
            'so it refuses jobs: ${status.network}';
      }
      return 'The agent runner isn\'t running. '
          '${_agentHostHint(await _power.agentsState())}';
    }
    final harness = status.harness(parsed.harness);
    if (harness == null || !harness.installed) {
      return '${agentHarnessName(parsed.harness)} isn\'t installed in the agent runner.';
    }
    if (!harness.ready) {
      return '${harness.name} isn\'t signed in yet. On the server, run: '
          '${harness.login}';
    }
    if (harness.id == 'freebuff' &&
        parsed.model.isNotEmpty &&
        !(harness.freebuff?.models.containsKey(parsed.model) ?? false)) {
      return 'Freebuff does not currently list that model for the runner account.';
    }
    return null;
  }

  /// An agent-harness run: handed to the agent-runner container through the
  /// shared job folder (agent_jobs.dart), waited on, and its page published
  /// like any other run's. The runner keeps the agent in an empty folder of
  /// its own; nothing here reaches it but the prompt.
  Future<void> _runBenchmarkAgent(
      BenchmarkGenJob job, ContinuedStreamAccumulator acc) async {
    final dir = config.agentJobsDir;
    if (dir == null) {
      job.resultStatus = 'AGENT_UNAVAILABLE';
      throw const AgentRunnerException(
          'The agent runner isn\'t set up (LUMA_AGENT_JOBS_DIR).');
    }
    final folder = AgentJobFolder(dir);
    var alreadyDone = await folder.result(job.id);
    if (alreadyDone != null &&
        alreadyDone.state == 'failed' &&
        alreadyDone.error == 'The agent runner restarted during this run.') {
      await folder.clear(job.id);
      alreadyDone = null;
    }
    final alreadySubmitted =
        alreadyDone != null || await folder.hasJob(job.id);
    if (alreadyDone == null) {
      final refusal = await _agentRunRefusal(job.route.model);
      if (refusal != null) {
        job.resultStatus = 'AGENT_UNAVAILABLE';
        throw AgentRunnerException(refusal);
      }
      if (!alreadySubmitted) {
        job.phase = 'submitting';
        await folder.submit(
            id: job.id,
            model: job.route.model,
            prompt: job.prompt,
            effort: job.route.reasoningEffort ?? '');
      }
    }
    final deadline = DateTime.now().add(kAgentRunTimeout + kAgentQueueGrace);
    DateTime? stopSentAt;
    AgentRunResult? result;
    try {
      while (true) {
        if (job.stopRequested && stopSentAt == null) {
          stopSentAt = DateTime.now();
          await folder.stop(job.id);
        }
        result = await folder.result(job.id);
        if (result != null) break;
        // A stopped run that the runner never confirms (it went down) ends
        // here after a minute and a half.
        if (stopSentAt != null &&
            DateTime.now().difference(stopSentAt) > const Duration(seconds: 90)) {
          break;
        }
        if (DateTime.now().isAfter(deadline)) {
          await folder.stop(job.id);
          job.error = 'The agent runner sent no result within '
              '${(kAgentRunTimeout + kAgentQueueGrace).inMinutes} minutes.';
          throw TimeoutException(job.error);
        }
        final state = await folder.state(job.id);
        if (state != null) {
          job.phase = 'agent_${state['phase'] is String ? state['phase'] : 'working'}';
          final tail = state['logTail'];
          if (tail is String) job.agentLog = _agentTail(tail);
        } else {
          job.phase =
              await folder.claimed(job.id) ? 'agent_preparing' : 'agent_queued';
        }
        final wake = job.wake = Completer<void>();
        await Future.any(
            [wake.future, Future<void>.delayed(const Duration(seconds: 3))]);
        if (identical(job.wake, wake)) job.wake = null;
      }
    } finally {
      await folder.clear(job.id);
    }
    if (result == null) {
      job.status = 'stopped';
      return;
    }
    job.agentLog = _agentTail(result.logTail);
    acc.usage = AiCallUsage(
      inputTokens: result.inputTokens,
      outputTokens: result.outputTokens,
      totalTokens: result.totalTokens > 0 ? result.totalTokens : null,
      costUsd: result.costUsd > 0 ? result.costUsd : null,
      cacheReadTokens: result.cachedTokens,
    );
    await _saveBenchmarkGenOutput(job, result.report(job.route.model));
    if (result.state == 'stopped' || job.stopRequested) {
      job.status = 'stopped';
      return;
    }
    final html = result.html;
    if (html == null) {
      job.status = 'failed';
      job.error = result.error ?? 'The agent wrote no page.';
      job.resultStatus = result.timedOut ? 'TIMEOUT' : 'NO_PAGE';
      job.resultReason = job.error;
      return;
    }
    acc.carry(html);
    acc.finishReason = 'stop';
    acc.done = true;
    await _finishBenchmarkGen(job, acc);
  }

  static String _agentTail(String text) =>
      text.length > 3000 ? text.substring(text.length - 3000) : text;

  Future<void> _runBenchmarkGen(BenchmarkGenJob job) async {
    final acc = ContinuedStreamAccumulator();
    try {
      if (toolBenchmarks.containsKey(job.kind)) {
        await _runToolBenchmark(job, acc);
      } else if (job.route.upstream == AiUpstream.agent) {
        await _runBenchmarkAgent(job, acc);
      } else {
        do {
          if (job.batch) {
            await _runBenchmarkBatch(job, acc);
          } else {
            await _runBenchmarkStream(job, acc);
          }
        } while (await _prepareSecondTry(job, acc));
      }
    } on TimeoutException catch (e) {
      await _saveBenchmarkGenOutput(job, acc.content);
      job.status = job.stopRequested ? 'stopped' : 'failed';
      if (!job.stopRequested && job.batch) {
        job.error ??= 'The batch still wasn\'t done after '
            '${_batchTimeout.inHours} hours.';
      } else if (!job.stopRequested && job.error == null) {
        final timeout = benchmarkTimeoutResult(
          total: e.message == kBenchmarkTotalTimeout,
          idle: _idleTimeout,
          limit: toolBenchmarks.containsKey(job.kind)
              ? ToolBenchmarkApi._limit
              : _totalTimeout,
          failures: job.retryReasons,
        );
        job.error = timeout.reason;
        job.resultStatus = timeout.status;
      }
    } catch (e) {
      await _saveBenchmarkGenOutput(job, acc.content);
      job.status = job.stopRequested ? 'stopped' : 'failed';
      if (!job.stopRequested) job.error = '$e';
    } finally {
      job.client?.close(force: true);
      job.client = null;
      job.finishedAtMs = DateTime.now().millisecondsSinceEpoch;
      job.chars = acc.contentChars;
      job.reasoningChars = acc.reasoningChars;
      job.count(acc.usage);
      job.finishReason = acc.finishReason;
      job.nativeFinishReason = acc.nativeFinishReason;
      final result = benchmarkGenerationResult(
        reply: acc.content,
        finishReason: acc.finishReason,
        nativeFinishReason: acc.nativeFinishReason,
        httpStatus: acc.errorCode ?? acc.providerStatus ?? job.httpStatus,
        error: job.error ?? acc.error,
      );
      job.validation ??= result.validation;
      job.resultStatus ??= job.status == 'stopped'
          ? 'STOPPED'
          : job.status == 'done'
              ? 'PASS'
              : result.status == 'PASS'
                  ? 'MODEL_ERROR'
                  : result.status;
      job.resultReason ??= job.status == 'stopped'
          ? 'Stopped by administrator'
          : job.error ?? result.reason;
      try {
        await recordBenchmarkGenerationUsage(
            aiUsage, store.userIdByEmail, job.route, acc.usage);
      } catch (error) {
        stderr.writeln('[luma] benchmark usage recording failed: $error');
      }
      await _logBenchmarkRun(job);
      await _saveBenchmarkGenResult(job, acc);
      await _saveBenchmarkBatches();
      job.active = false;
      _scheduleBenchmarkGen();
    }
    final mins =
        ((job.finishedAtMs! - job.startedAtMs) / 60000).toStringAsFixed(1);
    await store.logActivity(
        'benchmark_generate',
        '${job.route.upstream.label} · ${job.route.model}'
            '${job.batchId == null ? '' : ' (batch ${job.batchId})'} '
            '→ ${job.sceneId}: '
            '${job.status}${job.error == null ? '' : ' (${job.error})'}, '
            '$mins min, ${job.tokens} tokens');
  }

  /// Whether a run that just failed goes again: a document or Blender
  /// script that failed goes back to the model with its error, and a streamed reply cut
  /// off by a content filter, which often lets the next one through, is
  /// asked for once more. Leaves [job] and [acc] ready for that attempt.
  Future<bool> _prepareSecondTry(
      BenchmarkGenJob job, ContinuedStreamAccumulator acc) async {
    if (job.status != 'failed' || job.stopRequested || job.prompt.isEmpty) {
      return false;
    }
    if (!job.batch &&
        DateTime.now().isAfter(
            DateTime.fromMillisecondsSinceEpoch(job.startedAtMs)
                .add(_totalTimeout))) {
      return false;
    }
    final failure = job.scriptError;
    job.scriptError = null;
    if (failure != null && job.buildFixes < kDocumentMaxFixes) {
      final page = extractBenchmarkHtml(acc.content)!;
      job.fixPrompt = isBlenderKind(job.kind)
          ? blenderFixPrompt(job.prompt, blenderScriptFrom(page)!, failure)
          : documentFixPrompt(job.prompt, parseDocumentScript(page), failure,
              trace: job.scriptTrace);
      job.scriptTrace = '';
      job.buildFixes++;
      job.retryReasons = [...job.retryReasons, failure];
      job.phase = 'fixing';
    } else if (!job.batch &&
        job.resultStatus == 'CONTENT_FILTERED' &&
        job.filterRetries < kBenchmarkMaxFilterRetries) {
      job.filterRetries++;
      job.retryReasons = [...job.retryReasons, job.resultReason!];
      job.phase = 'retrying';
    } else {
      return false;
    }
    job
      ..status = 'running'
      ..error = null
      ..resultStatus = null
      ..resultReason = null
      ..validation = null
      ..httpStatus = null
      ..compactAttempt = 0
      ..compactFeedback = null
      ..overthought = false
      ..resumeFrom = null
      ..continuation = null
      ..planningHandedBack = false
      ..thoughtSummary = ''
      ..planning = ''
      .._summarizedReasoning = '';
    try {
      await recordBenchmarkGenerationUsage(
          aiUsage, store.userIdByEmail, job.route, acc.usage);
    } catch (error) {
      stderr.writeln('[luma] benchmark usage recording failed: $error');
    }
    job.carry(acc.usage);
    job.chars = 0;
    job.reasoningChars = 0;
    acc.restartChain();
    if (job.batch) {
      job
        ..batchId = null
        ..batchStatus = null
        ..batchStartedAtMs = null;
    }
    await _saveBenchmarkBatches();
    if (job.stopRequested) {
      job.status = 'stopped';
      return false;
    }
    stderr.writeln('[luma] benchmark ${job.sceneId}: trying again after: '
        '${job.retryReasons.last}');
    return true;
  }

  Future<void> _runBenchmarkStream(
      BenchmarkGenJob job, ContinuedStreamAccumulator acc) async {
    final deadline =
        DateTime.fromMillisecondsSinceEpoch(job.startedAtMs).add(_totalTimeout);
    String? httpFailure;
    bool rateLimited() =>
        job.httpStatus == HttpStatus.tooManyRequests ||
        acc.errorCode == HttpStatus.tooManyRequests ||
        acc.providerStatus == HttpStatus.tooManyRequests;
    bool canGo() => !job.stopRequested && DateTime.now().isBefore(deadline);
    final quota = job.route.upstream == AiUpstream.azure
        ? azureTokenWindow(job.route.model)
        : null;
    // A model with room in its context gets its planning back whole when it
    // thought its output limit away; a short summary loses the design, and
    // the model then plans it all again.
    final planningChars =
        quota != null ? 0 : _benchmarkPlanningRoom(job);
    acc.reasoningLimit =
        math.max(ChatStreamAccumulator.reasoningTailChars, planningChars);
    // On a small-quota deployment every request first waits for room in
    // the minute; one whose prompt turns out bigger than estimated is
    // charged its real size.
    Future<(int, String)> send({required bool withMaxTokens}) async {
      AzureQuotaCharge? charge;
      if (quota != null) {
        charge = await _awaitAzureQuota(job, quota, canGo);
        if (charge == null) {
          if (job.stopRequested) return (HttpStatus.ok, '');
          throw TimeoutException(kBenchmarkTotalTimeout);
        }
      }
      try {
        return await _streamBenchmarkGen(job, acc,
            withMaxTokens: withMaxTokens);
      } finally {
        if (charge != null) {
          final real = acc.usage.inputTokens +
              (job.continuation?.maxTokens ?? job.maxTokens);
          if (real > charge.tokens) charge.tokens = real;
        }
      }
    }

    Future<(int, String)> stream() => retryBenchmarkStream(
          acc,
          () async {
            httpFailure = null;
            var result = await send(withMaxTokens: job.outputCapSent);
            // An Azure model that refuses the reasoning effort lists what it
            // takes; the nearest of those (or none) gets one more try. A bare
            // 422 `Invalid input` lists nothing, so the field is left out.
            if (benchmarkRequestRefused(result.$1) &&
                job.route.upstream == AiUpstream.azure &&
                job.acceptedEfforts == null &&
                !job.stopRequested) {
              final sent = _benchmarkWireEffort(job);
              final choices = azureEffortFallback(result.$1, result.$2,
                  effortSent: sent != null);
              if (choices != null) {
                final guessed =
                    reasoningEffortChoicesFromError(result.$2) == null;
                job.acceptedEfforts = choices;
                final next = _benchmarkWireEffort(job);
                if (next != sent) {
                  stderr.writeln('[luma] benchmark ${job.sceneId}: '
                      'reasoning_effort $sent refused (HTTP ${result.$1}), '
                      'retrying with ${next ?? 'none sent'}');
                  result = await send(withMaxTokens: job.outputCapSent);
                  if (guessed && benchmarkRequestRefused(result.$1)) {
                    job.acceptedEfforts = null;
                  }
                }
              }
            }
            // A deployment that won't take a prefilled reply gets the plain
            // handoff, here and for the rest of the run.
            if (benchmarkRequestRefused(result.$1) &&
                job.sendsPrefill &&
                !job.stopRequested) {
              job.prefillRefused = true;
              stderr.writeln('[luma] benchmark ${job.sceneId}: prefilled '
                  'reply refused (${providerErrorMessage(result.$2) ?? result.$2}); '
                  'handing the planning back without it');
              result = await send(withMaxTokens: job.outputCapSent);
            }
            // Some models cap output below what was asked and refuse the request
            // outright; their own maximum is the next best thing.
            if (benchmarkRequestRefused(result.$1) &&
                acc.contentChars == acc.carriedChars &&
                RegExp(r'max[_ ]?(output[_ ]?)?tokens|max_completion',
                        caseSensitive: false)
                    .hasMatch(result.$2) &&
                !job.stopRequested) {
              result = await send(withMaxTokens: false);
            }
            if (result.$1 != HttpStatus.ok) {
              httpFailure = _benchmarkUpstreamError(job, result.$1, result.$2);
            }
            return result;
          },
          canRetry: () =>
              !job.stopRequested && DateTime.now().isBefore(deadline),
          failedTransiently: (result) =>
              result.$1 != HttpStatus.ok &&
              benchmarkFailureIsTransient(
                  httpStatus: result.$1,
                  error: providerErrorMessage(result.$2) ?? result.$2),
          waitFor: (attempt, planned) => benchmarkRetryWait(
            attempt: attempt,
            planned: planned,
            rateLimited: rateLimited(),
            rateLimit: job.rateLimit ?? acc.rateLimit,
          ),
          onRetry: (retry, wait) {
            job.client?.close(force: true);
            job.client = null;
            job.upstreamRetries = retry;
            job.retryReason = acc.error ??
                httpFailure ??
                'The stream stopped before the reply finished';
            job.retryReasons = [...job.retryReasons, job.retryReason!];
            job.retryAtMs = DateTime.now().add(wait).millisecondsSinceEpoch;
            job.phase = rateLimited() ? 'rate_limited' : 'retrying';
            stderr.writeln('[luma] benchmark ${job.sceneId}: upstream failed '
                '(${job.retryReason}); retry $retry in ${wait.inSeconds}s');
          },
          beforeRetry: () async {
            job.client?.close(force: true);
            job.client = null;
            await _saveBenchmarkGenOutput(job, acc.content);
            try {
              await recordBenchmarkGenerationUsage(
                  aiUsage, store.userIdByEmail, job.route, acc.usage);
            } catch (error) {
              stderr.writeln('[luma] benchmark usage recording failed: $error');
            }
            job.carry(acc.usage);
            job.chars = acc.carriedChars;
            job.reasoningChars = 0;
            job.httpStatus = null;
          },
        );

    // Past the output limit (a small quota's cap, the cap typed in the
    // dialog, which each follow-up asks for again, or the model's own
    // maximum on an automatically sized run) the reply is continued in
    // follow-up requests rather than started over. Each follow-up carries
    // what was written plus the model's earlier thinking compacted into a
    // short summary. A model that only planned gets that summary handed
    // back once or twice; if the chain still never started a page, a
    // compact retry would only plan again on the same budget, so none is
    // made. A compact retry after a chain that did start a page keeps it
    // and continues from there instead of starting over.
    var onlyPlanned = false;
    AzureContinuationPlan? planNext(String written) => planAzureContinuation(
          prompt: job.requestPrompt,
          written: written,
          tokensPerMinute: quota?.tokensPerMinute,
          maxTokens: job.maxTokens,
          notes: job.thoughtSummary,
          guidance: benchmarkContinueGuidance(job.compactAttempt,
              overthought: job.overthought),
        );
    AzureContinuationPlan? planHandoff() => planAzureReasoningHandoff(
          prompt: job.requestPrompt,
          reasoning:
              job.planning.isEmpty ? job.thoughtSummary : job.planning,
          tokensPerMinute: quota?.tokensPerMinute,
          maxTokens: job.maxTokens,
          notesLimit: math.max(kAzureHandoffNotesChars, planningChars),
        );
    Future<(int, String)> attempt() async {
      job.continuation = null;
      job.continuations = 0;
      job.continuationCap = null;
      final keep = job.resumeFrom;
      job.resumeFrom = null;
      acc.restartChain();
      AzureContinuationPlan? resume;
      if (keep != null) {
        resume = planNext(keep);
        if (resume != null) {
          job.keptChars += resume.carried.length;
          stderr.writeln('[luma] benchmark ${job.sceneId}: compact retry '
              '${job.compactAttempt} keeps ${resume.carried.length} chars of '
              'page and continues from there');
        }
      } else if (job.compactAttempt > 0 && job.thoughtSummary.isNotEmpty) {
        resume = planHandoff();
      }
      var handedOff = resume != null && resume.handoff;
      final result = await runBenchmarkContinuations(
        acc,
        stream,
        succeeded: (result) => result.$1 == HttpStatus.ok,
        canContinue: canGo,
        resume: resume,
        maxContinuations: job.route.upstream == AiUpstream.azure
            ? kAzureMaxContinuations
            : kBenchmarkMaxContinuations,
        maxStalls: job.route.upstream == AiUpstream.azure ? kAzureMaxStalls : 1,
        plan: (written) async {
          await _compactBenchmarkThoughts(job, acc.reasoning, canGo);
          return planNext(written);
        },
        handoff: (reasoning) async {
          handedOff = true;
          if (planningChars > 0) {
            job.planning =
                appendBenchmarkPlanning(job.planning, reasoning, planningChars);
          }
          await _compactBenchmarkThoughts(job, reasoning, canGo);
          if (job.thoughtSummary.isEmpty && job.planning.isEmpty) {
            return planAzureReasoningHandoff(
              prompt: job.requestPrompt,
              reasoning: reasoning,
              tokensPerMinute: quota?.tokensPerMinute,
              maxTokens: job.maxTokens,
            );
          }
          return planHandoff();
        },
        beforeContinue: (plan, number) async {
          job.client?.close(force: true);
          job.client = null;
          await _saveBenchmarkGenOutput(job, acc.content);
          try {
            await recordBenchmarkGenerationUsage(
                aiUsage, store.userIdByEmail, job.route, acc.usage);
          } catch (error) {
            stderr.writeln('[luma] benchmark usage recording failed: $error');
          }
          job.carry(acc.usage);
          job.continuation = plan;
          if (plan.handoff) job.planningHandedBack = true;
          job.continuations = number;
          job.continuationCap =
              quota != null || job.outputCapSent ? plan.maxTokens : null;
          job.chars = plan.carried.length;
          job.reasoningChars = 0;
          job.httpStatus = null;
          stderr.writeln('[luma] benchmark ${job.sceneId}: output limit '
              '${plan.handoff ? 'before any page; planning handed back${job.sendsPrefill ? ' with the reply started as the page' : ''}' : 'with the page open'}'
              '; continuation $number with '
              '${job.continuationCap == null ? 'no cap' : 'a ${plan.maxTokens}-token cap'}, '
              '${plan.tailChars} chars of context, '
              '${_benchmarkRequestEffort(job) ?? 'default'} reasoning and a '
              '${job.thoughtSummary.length}-char summary of its thinking');
          return true;
        },
        onFailed: (result, number) {
          job.retryReasons = [
            ...job.retryReasons,
            'Continuation $number failed: '
                '${acc.error ?? httpFailure ?? 'HTTP ${result.$1}'}',
          ];
        },
      );
      onlyPlanned = handedOff &&
          result.$1 == HttpStatus.ok &&
          benchmarkThoughtWithoutPage(acc);
      if (onlyPlanned) {
        job.retryReasons = [
          ...job.retryReasons,
          'Spent every request planning and never started the page, even '
              'with its planning handed back. ${job.route.model} thinks '
              'longer than '
              '${quota == null ? 'its output limit' : '${quota.tokensPerMinute} tokens a minute'} '
              'allows, so no compact retry was made.',
        ];
      }
      // On Azure a reply that finished the page and then ran on into the
      // limit (an explanation, or repeating itself) keeps the page and ends
      // there, instead of compact retries rewriting a page that was done.
      if (job.route.upstream == AiUpstream.azure &&
          result.$1 == HttpStatus.ok &&
          acc.error == null &&
          benchmarkWasTruncated(acc)) {
        final page = benchmarkPageClosedBeforeLimit(acc.content);
        if (page != null) {
          final dropped = acc.content.length - page.length;
          acc
            ..carry(page)
            ..finishReason = 'stop'
            ..nativeFinishReason = null;
          job.chars = page.length;
          stderr.writeln('[luma] benchmark ${job.sceneId}: page closed '
              'before the output limit; kept it and dropped the $dropped '
              'chars after it');
        }
      }
      return result;
    }

    final (status, errorBody) = await retryBenchmarkCompacted(
      acc,
      attempt,
      kind: job.kind,
      autoCompact: job.autoCompact,
      attempt: () => job.compactAttempt,
      canRetry: () => !onlyPlanned && canGo(),
      maxAttempts: job.compactAttemptLimit,
      isSuccess: (result) => result.$1 == HttpStatus.ok,
      beforeRetry: (failure) => _prepareCompactRetry(job, acc, failure),
    );
    await _saveBenchmarkGenOutput(job, acc.content);
    job.httpStatus = status;
    if (job.stopRequested) {
      job.status = 'stopped';
    } else if (status != HttpStatus.ok) {
      job.status = 'failed';
      job.error =
          httpFailure ?? _benchmarkUpstreamError(job, status, errorBody);
    } else if (acc.error != null) {
      job.status = 'failed';
      job.error = acc.error;
    } else {
      await _finishBenchmarkGen(job, acc);
    }
  }

  /// Records each attempt's usage. Streamed replies that reach an output
  /// limit can keep their page and planning. Validation retries start fresh
  /// with the validator's feedback.
  Future<bool> _prepareCompactRetry(BenchmarkGenJob job,
      ChatStreamAccumulator acc, BenchmarkGenerationResult failure) async {
    if (!job.autoCompact ||
        job.compactAttempt >= job.compactAttemptLimit ||
        job.prompt.isEmpty ||
        job.stopRequested) return false;
    await _saveBenchmarkGenOutput(job, acc.content);
    final limited = failure.status == 'TRUNCATED';
    final written = !job.batch && limited && benchmarkNeedsContinuation(acc)
        ? acc.content
        : null;
    if (!limited) {
      final feedback = failure.validation == 'Missing closing </html>'
          ? failure.validation
          : failure.reason;
      final shortFeedback = feedback.substring(0, math.min(320, feedback.length));
      job.compactFeedback = shortFeedback;
      job.retryReasons = [...job.retryReasons, shortFeedback];
      job.thoughtSummary = '';
      job.planning = '';
      job._summarizedReasoning = '';
      job.planningHandedBack = false;
    } else if (!job.batch) {
      final deadline = DateTime.fromMillisecondsSinceEpoch(job.startedAtMs)
          .add(_totalTimeout);
      await _compactBenchmarkThoughts(job, acc.reasoning,
          () => !job.stopRequested && DateTime.now().isBefore(deadline));
    }
    try {
      await recordBenchmarkGenerationUsage(
          aiUsage, store.userIdByEmail, job.route, acc.usage);
    } catch (error) {
      stderr.writeln('[luma] benchmark usage recording failed: $error');
    }
    job.carry(acc.usage);
    job.compactAttempt++;
    // A model that reasons through its whole output budget does the same on
    // a shorter brief; only thinking less leaves room for the page.
    if (limited) job.compactFeedback = null;
    job.overthought = limited && benchmarkReasoningAteBudget(
      contentChars: acc.contentChars,
      reasoningChars: acc.reasoningChars,
      outputTokens: acc.usage.outputTokens,
    );
    if (job.overthought) {
      final lower = benchmarkCompactRetryEffort(job.effort, job.compactAttempt);
      if (lower != null) job.retryEffort = lower;
      stderr.writeln('[luma] benchmark ${job.sceneId}: reasoning used the '
          'output budget; compact retry ${job.compactAttempt} at '
          '${job.effort ?? 'default'} reasoning');
    }
    job.phase = 'compacting';
    job.resumeFrom = written;
    job.chars = written?.length ?? 0;
    job.reasoningChars = 0;
    job.httpStatus = null;
    acc.reset();
    await _saveBenchmarkBatches();
    return true;
  }

  /// Folds [reasoning], the end of the thinking the model just did, into
  /// [BenchmarkGenJob.thoughtSummary]: the same model, thinking as little as
  /// it allows, rewrites its earlier summary plus that reasoning as short
  /// notes. When that request fails or comes back empty, the notes are the
  /// earlier summary plus the squeezed end of the reasoning instead. Its
  /// tokens are recorded like any other request's.
  Future<void> _compactBenchmarkThoughts(
      BenchmarkGenJob job, String reasoning, bool Function() canGo) async {
    final input = reasoning.trim();
    if (input.isEmpty || input == job._summarizedReasoning || !canGo()) return;
    job._summarizedReasoning = input;
    final previous = job.thoughtSummary;
    final phase = job.phase;
    job.phase = 'summarizing';
    String summary = '';
    try {
      summary = await _requestThoughtSummary(
          job,
          benchmarkThoughtSummaryPrompt(previous, input,
              inputChars: math.max(
                  kBenchmarkThoughtInputChars, _benchmarkPlanningRoom(job))),
          canGo);
    } catch (error) {
      stderr.writeln('[luma] benchmark ${job.sceneId}: thought summary '
          'failed ($error); keeping the squeezed reasoning instead');
    }
    job.phase = phase;
    job.thoughtSummary =
        summary.isEmpty ? compactBenchmarkThoughts(previous, input) : summary;
    job.thoughtSummaries++;
  }

  /// One non-streamed request asking [job]'s model to summarize its own
  /// thinking ([message]); the cleaned summary, or empty. On a small-quota
  /// Azure deployment it waits for room in the minute like any request.
  Future<String> _requestThoughtSummary(
      BenchmarkGenJob job, String message, bool Function() canGo) async {
    final route = job.route;
    final quota = route.upstream == AiUpstream.azure
        ? azureTokenWindow(route.model)
        : null;
    final cap = route.upstream == AiUpstream.azure
        ? azureOutputCapped(route.model, kBenchmarkThoughtSummaryTokens)
        : kBenchmarkThoughtSummaryTokens;
    if (quota != null) {
      final tokens = azurePromptTokens(message.length) + cap;
      var wait = quota.waitFor(tokens, DateTime.now());
      while (canGo() && wait > Duration.zero) {
        await Future<void>.delayed(wait < const Duration(seconds: 1)
            ? wait
            : const Duration(seconds: 1));
        wait = quota.waitFor(tokens, DateTime.now());
      }
      if (!canGo()) return '';
      quota.charge(tokens, DateTime.now());
    }
    final openAiCap = route.upstream == AiUpstream.openai ||
        route.upstream == AiUpstream.azure && isOpenAiModelName(route.model);
    final leastEffort = route.upstream == AiUpstream.openrouter
        ? openRouterFollowUpEffort(null, _benchmarkSupportedEfforts(job),
            thoughtAway: _benchmarkSupportedEfforts(job).isNotEmpty)
        : null;
    Map<String, dynamic> body({required bool withEffort}) {
      final String? effort = !withEffort
          ? null
          : route.upstream == AiUpstream.azure
              ? azureReasoningEffort(route.model, 'none',
                  accepted: job.acceptedEfforts)
              : route.upstream == AiUpstream.openrouter
                  ? 'none'
                  : job.effort == null
                      ? null
                      : azureContinuationEffort(job.effort);
      return {
        'model': route.model,
        'messages': [
          {'role': 'user', 'content': message},
        ],
        openAiCap ? 'max_completion_tokens' : 'max_tokens': cap,
        if (effort != null && route.upstream == AiUpstream.openrouter)
          'reasoning': {'enabled': false},
        if (!withEffort && leastEffort != null)
          'reasoning': {'effort': leastEffort},
        if (effort != null && route.upstream != AiUpstream.openrouter)
          'reasoning_effort': effort,
        if (job.provider != null)
          'provider': benchmarkProviderRouting(job.provider!),
        ...benchmarkUpstreamBodyExtras(route.upstream),
      };
    }

    Future<(int, String)> send(Map<String, dynamic> payload) async {
      final client = config.benchmarkHttpClient()
        ..connectionTimeout = const Duration(seconds: 30);
      try {
        final req = await client
            .postUrl(Uri.parse(config.aiUpstreamEndpoint(route.upstream)));
        final auth = config.aiUpstreamAuthHeader(route.upstream);
        req.headers.set(auth.key, auth.value);
        if (route.upstream == AiUpstream.openrouter) {
          openRouterAttributionHeaders().forEach(req.headers.set);
        }
        req.headers.contentType = ContentType.json;
        req.add(utf8.encode(jsonEncode(payload)));
        final res = await req.close().timeout(const Duration(minutes: 3));
        final text = await res
            .transform(utf8.decoder)
            .join()
            .timeout(const Duration(minutes: 3));
        return (res.statusCode, text);
      } finally {
        client.close(force: true);
      }
    }

    // A model that can't turn reasoning off refuses that; asking again with
    // the least it takes, or without the field, costs one short request.
    var (status, text) = await send(body(withEffort: true));
    if (benchmarkRequestRefused(status) && canGo()) {
      (status, text) = await send(body(withEffort: false));
    }
    if (status != HttpStatus.ok) {
      throw HttpException('HTTP $status');
    }
    final decoded = jsonDecode(text);
    if (decoded is! Map) return '';
    final reply = ChatStreamAccumulator()..addCompletion(decoded);
    try {
      await recordBenchmarkGenerationUsage(
          aiUsage, store.userIdByEmail, route, reply.usage);
    } catch (error) {
      stderr.writeln('[luma] benchmark usage recording failed: $error');
    }
    job.carry(reply.usage);
    return cleanBenchmarkThoughtSummary(reply.content);
  }

  /// The chat completion body for [job]'s one request, streamed or, for a
  /// batch, not.
  Map<String, dynamic> _benchmarkRequestBody(BenchmarkGenJob job,
      {required bool stream, required bool withMaxTokens}) {
    final route = job.route;
    final effort = _benchmarkRequestEffort(job);
    final piece = job.continuation;
    return {
      if (stream) 'model': route.model,
      'messages': [
        {
          'role': 'user',
          'content': piece?.prompt ??
              benchmarkAutoCompactPrompt(job.requestPrompt, job.compactAttempt,
                  overthought: job.overthought,
                  validationFeedback: job.compactFeedback)
        },
        if (job.sendsPrefill) {'role': 'assistant', 'content': piece!.prefill},
      ],
      // vLLM and sglang's names for "continue the last assistant message";
      // Azure forwards them with the `extra-parameters` header.
      if (job.sendsPrefill) 'continue_final_message': true,
      if (job.sendsPrefill) 'add_generation_prompt': false,
      if (stream) 'stream': true,
      if (stream) 'stream_options': {'include_usage': true},
      // OpenAI's reasoning models refuse `max_tokens` outright, on Azure too.
      // A small-quota Azure deployment always gets its cap: without one,
      // Azure reserves the model's whole output maximum and refuses.
      if (withMaxTokens ||
          route.upstream == AiUpstream.azure &&
              kAzureDeploymentTokensPerMinute
                  .containsKey(route.model.toLowerCase()))
        route.upstream == AiUpstream.openai ||
                route.upstream == AiUpstream.azure &&
                    isOpenAiModelName(route.model)
            ? 'max_completion_tokens'
            : 'max_tokens': route.upstream ==
                AiUpstream.azure
            ? azureOutputCapped(route.model, piece?.maxTokens ?? job.maxTokens)
            : piece?.maxTokens ?? job.maxTokens,
      if (effort != null && route.upstream == AiUpstream.openrouter)
        'reasoning': effort == 'none' ? {'enabled': false} : {'effort': effort},
      if (effort != null && route.upstream != AiUpstream.openrouter)
        'reasoning_effort': effort,
      if (job.provider != null)
        'provider': benchmarkProviderRouting(job.provider!),
      ...benchmarkUpstreamBodyExtras(route.upstream),
    };
  }

  /// The efforts OpenRouter's catalog says [job]'s model takes; empty when it
  /// doesn't say.
  List<String> _benchmarkSupportedEfforts(BenchmarkGenJob job) =>
      _repairCatalogModel(job.route, job.route.model)?.supportedEfforts ??
      const [];

  /// How much of its own planning [job]'s model can be handed back whole, in
  /// characters; 0 on a small-quota deployment or an unknown context.
  int _benchmarkPlanningRoom(BenchmarkGenJob job) {
    final route = job.route;
    if (route.upstream == AiUpstream.azure &&
        azureTokenWindow(route.model) != null) return 0;
    return benchmarkPlanningChars(
        _repairContextTokens(route, route.model), job.maxTokens);
  }

  /// The effort [job]'s next request asks for, on any key; null to leave the
  /// field out.
  String? _benchmarkRequestEffort(BenchmarkGenJob job) {
    if (job.route.upstream != AiUpstream.openrouter) {
      return _benchmarkWireEffort(job);
    }
    if (job.continuation == null) return job.effort;
    return openRouterFollowUpEffort(job.effort, _benchmarkSupportedEfforts(job),
        thoughtAway: job.planningHandedBack);
  }

  /// The `reasoning_effort` [job]'s next request sends on a key other than
  /// OpenRouter's, or null to leave it out. An Azure deployment gets the
  /// nearest value it accepts, a follow-up request thinks at low (on other
  /// keys only when an effort was picked, since a model left at its default
  /// may not take the field at all), and an Azure handoff of planning runs
  /// with reasoning off ([azureFollowUpEffort]).
  String? _benchmarkWireEffort(BenchmarkGenJob job) {
    final route = job.route;
    if (route.upstream != AiUpstream.azure) {
      return job.continuation == null || job.effort == null
          ? job.effort
          : azureContinuationEffort(job.effort);
    }
    final piece = job.continuation;
    final effort = piece == null
        ? job.effort
        : azureFollowUpEffort(job.effort,
            reasoningOff: piece.handoff || job.planningHandedBack);
    return azureReasoningEffort(route.model, effort,
        accepted: job.acceptedEfforts);
  }

  /// Waits until [window] has room for [job]'s next request (its prompt
  /// estimate plus its output cap), then charges it. Null when the run was
  /// stopped or passed its deadline while waiting.
  Future<AzureQuotaCharge?> _awaitAzureQuota(BenchmarkGenJob job,
      AzureTokenWindow window, bool Function() canGo) async {
    final body = _benchmarkRequestBody(job, stream: true, withMaxTokens: true);
    final content =
        ((body['messages'] as List).first as Map)['content'] as String;
    final tokens = azurePromptTokens(content.length) +
        (job.continuation?.maxTokens ?? job.maxTokens);
    return _awaitAzureRoom(job, window, tokens, canGo);
  }

  /// Waits until [tokens] fit in [window], then charges them. Null when
  /// [canGo] ended the wait.
  Future<AzureQuotaCharge?> _awaitAzureRoom(BenchmarkGenJob job,
      AzureTokenWindow window, int tokens, bool Function() canGo) async {
    var wait = window.waitFor(tokens, DateTime.now());
    if (wait > Duration.zero) {
      job.phase = 'pacing';
      job.retryAtMs = DateTime.now().add(wait).millisecondsSinceEpoch;
      stderr.writeln('[luma] benchmark ${job.sceneId}: waiting '
          '${wait.inSeconds}s for room in ${job.route.model}\'s '
          '${window.tokensPerMinute} tokens a minute');
      while (canGo() && wait > Duration.zero) {
        await Future<void>.delayed(wait < const Duration(seconds: 1)
            ? wait
            : const Duration(seconds: 1));
        wait = window.waitFor(tokens, DateTime.now());
      }
      job.retryAtMs = null;
    }
    if (!canGo()) return null;
    return window.charge(tokens, DateTime.now());
  }

  /// Submits [job] as a one-request OpenRouter batch, or picks up the one
  /// it already has, then polls until it ends and reads the reply out of
  /// it. Nothing streams, so progress is only ever the batch's status.
  Future<void> _runBenchmarkBatch(
      BenchmarkGenJob job, ChatStreamAccumulator acc) async {
    if (job.stopRequested) {
      job.status = 'stopped';
      return;
    }
    if (job.batchId == null) {
      job.phase = 'submitting';
      // OpenRouter stream-parses the submit and wants `requests` last.
      Future<(int, Object?)> submit() =>
          _openRouterBatchCall('POST', '/batches', body: {
            'endpoint': '/v1/chat/completions',
            'model': benchmarkBatchBaseModel(job.route.model),
            'requests': [
              {
                'custom_id': job.sceneId,
                'body': _benchmarkRequestBody(job,
                    stream: false, withMaxTokens: job.outputCapSent),
              },
            ],
          });
      var (status, body) = await submit();
      if (job.autoCompact &&
          job.outputCapSent &&
          !job.stopRequested &&
          benchmarkRequestRefused(status) &&
          RegExp(r'max[_ ]?(output[_ ]?)?tokens|max_completion',
                  caseSensitive: false)
              .hasMatch(body is String ? body : jsonEncode(body))) {
        job.outputCapSent = false;
        await _saveBenchmarkBatches();
        (status, body) = await submit();
      }
      final id = body is Map ? body['id'] : null;
      if ((status != HttpStatus.ok && status != HttpStatus.accepted) ||
          id is! String ||
          id.isEmpty) {
        job.status = 'failed';
        job.httpStatus = status;
        job.error = _benchmarkUpstreamError(
            job, status, body is String ? body : jsonEncode(body));
        return;
      }
      job.batchId = id;
      job.batchStartedAtMs = DateTime.now().millisecondsSinceEpoch;
      job.batchStatus = (body as Map)['status'] as String?;
      await _saveBenchmarkBatches();
    }
    final deadline = DateTime.fromMillisecondsSinceEpoch(
            job.batchStartedAtMs ?? job.startedAtMs)
        .add(_batchTimeout);
    job.phase = 'queued';
    var misses = 0;
    // OpenRouter persists a new batch asynchronously, so a GET straight
    // after the submit can 404 for a while. Only a batch that was seen and
    // then vanished, or one never seen for half an hour, is really gone.
    var seen = false;
    final graceUntil = DateTime.now().add(const Duration(minutes: 30));
    var wait = const Duration(seconds: 5);
    while (!job.stopRequested) {
      final wake = job.wake = Completer<void>();
      await Future.any([wake.future, Future<void>.delayed(wait)]);
      job.wake = null;
      wait = _batchPollEvery;
      if (job.stopRequested) break;
      if (DateTime.now().isAfter(deadline)) throw TimeoutException('batch');
      final (status, body) =
          await _openRouterBatchCall('GET', '/batches/${job.batchId}');
      if (job.stopRequested) break;
      final missing =
          status == HttpStatus.notFound || status == HttpStatus.gone;
      if (missing && !seen && DateTime.now().isBefore(graceUntil)) continue;
      if (status == HttpStatus.ok && body is Map) {
        seen = true;
        misses = 0;
        final s = body['status'];
        if (s is String) job.batchStatus = s;
        job.phase = s == 'validating' ? 'queued' : 'generating';
        if (kBenchmarkBatchTerminal.contains(s)) {
          final why = readBenchmarkBatch(body, acc) ??
              (acc.contentChars == 0 ? acc.error : null);
          job.chars = acc.contentChars;
          job.reasoningChars = acc.reasoningChars;
          job.count(acc.usage);
          await _saveBenchmarkGenOutput(job, acc.content);
          final completedBatchId = job.batchId;
          // A batch can accept submission and only report the provider's
          // rejected output cap in its result many hours later.
          final rejectedCap = job.autoCompact &&
              job.outputCapSent &&
              !job.stopRequested &&
              acc.contentChars == 0 &&
              (acc.providerStatus == 400 || acc.errorCode == 400) &&
              RegExp(r'max[_ ]?(output[_ ]?)?tokens|max_completion',
                      caseSensitive: false)
                  .hasMatch(why ?? acc.error ?? '');
          if (rejectedCap) {
            try {
              await recordBenchmarkGenerationUsage(
                  aiUsage, store.userIdByEmail, job.route, acc.usage);
            } catch (error) {
              stderr.writeln('[luma] benchmark usage recording failed: $error');
            }
            job.carry(acc.usage);
            acc.reset();
            job.batchId = null;
            job.batchStatus = null;
            job.batchStartedAtMs = null;
            job.outputCapSent = false;
            await _saveBenchmarkBatches();
            await _runBenchmarkBatch(job, acc);
            return;
          }
          final retry = why == null && job.autoCompact &&
                  job.compactAttempt < job.compactAttemptLimit
              ? benchmarkCompactRetryFailure(acc, kind: job.kind)
              : null;
          if (retry != null && await _prepareCompactRetry(job, acc, retry)) {
            job.batchId = null;
            job.batchStatus = null;
            job.batchStartedAtMs = null;
            await _saveBenchmarkBatches();
            await _runBenchmarkBatch(job, acc);
            return;
          }
          if (why != null || acc.error != null) {
            job.status = 'failed';
            job.error = why ?? acc.error;
          } else {
            await _finishBenchmarkGen(job, acc);
          }
          // The reply is saved here now; OpenRouter needn't keep a copy.
          unawaited(_openRouterBatchCall('DELETE', '/batches/$completedBatchId')
              .then((_) {}, onError: (_) {}));
          return;
        }
      } else if (missing ||
          status == HttpStatus.unauthorized ||
          status == HttpStatus.forbidden) {
        job.status = 'failed';
        job.httpStatus = status;
        job.error = _benchmarkUpstreamError(
            job, status, body is String ? body : jsonEncode(body));
        return;
      } else if (++misses >= 20) {
        // Ten minutes of OpenRouter not answering: say so, keep waiting.
        stderr.writeln('[luma] benchmark batch ${job.batchId}: '
            '$misses polls failed (last HTTP $status)');
        misses = 0;
      }
    }
    job.status = 'stopped';
  }

  /// One call to OpenRouter's REST API (batches, model endpoints) on the
  /// server's key. Returns the status and the decoded JSON, or the raw text
  /// when it isn't JSON; a network failure comes back as status 0.
  Future<(int, Object?)> _openRouterBatchCall(String method, String path,
      {Map<String, dynamic>? body}) async {
    final client = config.benchmarkHttpClient()
      ..connectionTimeout = const Duration(seconds: 30);
    try {
      final req = await client
          .openUrl(method, Uri.parse('$_openRouterApi$path'))
          .timeout(const Duration(seconds: 30));
      req.headers.set(HttpHeaders.authorizationHeader,
          'Bearer ${config.aiUpstreamKey(AiUpstream.openrouter)}');
      openRouterAttributionHeaders().forEach(req.headers.set);
      if (body != null) {
        req.headers.contentType = ContentType.json;
        req.add(utf8.encode(jsonEncode(body)));
      }
      final res = await req.close().timeout(const Duration(seconds: 60));
      final text = await res
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(minutes: 2));
      try {
        return (res.statusCode, jsonDecode(text));
      } on FormatException {
        return (
          res.statusCode,
          text.length > 4000 ? text.substring(0, 4000) : text
        );
      }
    } on TimeoutException {
      return (0, 'OpenRouter did not answer in time.');
    } on IOException catch (e) {
      return (0, '$e');
    } finally {
      client.close(force: true);
    }
  }

  /// One streamed request. Returns the HTTP status and, when it isn't 200,
  /// the error body. Chunks land in [acc] as they arrive.
  Future<(int, String)> _streamBenchmarkGen(
      BenchmarkGenJob job, ChatStreamAccumulator acc,
      {required bool withMaxTokens}) async {
    final route = job.route;
    final body =
        _benchmarkRequestBody(job, stream: true, withMaxTokens: withMaxTokens);
    job.client?.close(force: true);
    final client = config.benchmarkHttpClient()
      ..connectionTimeout = const Duration(seconds: 30);
    job.client = client;
    job.phase = 'connecting';
    job.retryAtMs = null;
    job.rateLimit = null;
    job.outputCapSent = withMaxTokens;
    final deadline =
        DateTime.fromMillisecondsSinceEpoch(job.startedAtMs).add(_totalTimeout);
    final req = await client
        .postUrl(Uri.parse(config.aiUpstreamEndpoint(route.upstream)));
    final auth = config.aiUpstreamAuthHeader(route.upstream);
    req.headers
      ..set(auth.key, auth.value)
      ..set(HttpHeaders.acceptHeader, 'text/event-stream');
    if (route.upstream == AiUpstream.openrouter) {
      openRouterAttributionHeaders().forEach(req.headers.set);
    }
    if (job.sendsPrefill) req.headers.set('extra-parameters', 'pass-through');
    acc.reasoningMayBePage = job.sendsPrefill;
    req.headers.contentType = ContentType.json;
    req.add(utf8.encode(jsonEncode(body)));
    final res = await req.close().timeout(_idleTimeout);
    job.httpStatus = res.statusCode;
    if (res.statusCode != HttpStatus.ok) {
      final text = await res
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 30), onTimeout: () => '');
      if (res.statusCode == HttpStatus.tooManyRequests) {
        job.rateLimit = BenchmarkRateLimit.fromResponse(text, res.headers);
      }
      return (
        res.statusCode,
        text.length > 4000 ? text.substring(0, 4000) : text
      );
    }
    job.phase = 'thinking';
    await for (final line in res
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .timeout(_idleTimeout)) {
      acc.addLine(line);
      job.chars = acc.contentChars;
      job.reasoningChars = acc.reasoningChars;
      job.count(acc.usage);
      if (acc.contentChars > 0) job.phase = 'writing';
      if (acc.done || job.stopRequested) break;
      if (DateTime.now().isAfter(deadline)) {
        throw TimeoutException(kBenchmarkTotalTimeout);
      }
    }
    if (!job.stopRequested) checkBenchmarkStreamEnd(acc);
    return (HttpStatus.ok, '');
  }

  String _benchmarkUpstreamError(BenchmarkGenJob job, int status, String body) {
    final undeployed = job.route.upstream == AiUpstream.azure
        ? azureDeploymentNotFoundReason(job.route.model, status, body)
        : null;
    if (undeployed != null) return undeployed;
    // OpenRouter's "Provider returned error" is only the wrapper; the
    // provider's own reason is in error.metadata.raw.
    String? message = providerErrorMessage(body);
    if (message == null) {
      try {
        final decoded = jsonDecode(body);
        final err =
            decoded is List && decoded.isNotEmpty ? decoded.first : decoded;
        final e = err is Map ? err['error'] ?? err['message'] : null;
        message = e is Map ? '${e['message'] ?? e}' : e?.toString() ?? body;
      } catch (_) {
        message = body.trim().isEmpty ? null : body.trim();
      }
    }
    final flat = (message ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
    final short = flat.length > 500 ? '${flat.substring(0, 500)}…' : flat;
    final refused =
        status == HttpStatus.unauthorized || status == HttpStatus.forbidden;
    final regionBlocked = refused &&
        RegExp(r'\b(region|country|countries|location|geo\w*)\b',
                caseSensitive: false)
            .hasMatch(flat);
    final hint = regionBlocked
        ? config.benchmarkProxy == null
            ? ' — the model\'s provider blocks the server\'s region; the key '
                'is fine. Set LUMA_BENCHMARK_PROXY to run it from elsewhere'
            : ' — the model\'s provider blocks the region of '
                'LUMA_BENCHMARK_PROXY\'s exit too; the key is fine'
        : refused
            ? ' — ${job.route.upstream.label} refused the server\'s key'
            : '';
    return 'HTTP $status${short.isEmpty ? '' : ': $short'}$hint';
  }

  /// Pulls the page out of the reply and adds it to the roster exactly like
  /// an upload: stored, committed to GitHub when configured, banner queued.
  Future<void> _finishBenchmarkGen(
      BenchmarkGenJob job, ChatStreamAccumulator acc) async {
    job.phase = 'saving';
    var page = extractBenchmarkHtml(acc.content);
    final result = benchmarkGenerationResult(
      reply: acc.content,
      kind: job.kind,
      finishReason: acc.finishReason,
      nativeFinishReason: acc.nativeFinishReason,
      error: acc.error,
      httpStatus: acc.errorCode ?? acc.providerStatus ?? job.httpStatus,
    );
    job.validation = result.validation;
    if (result.status != 'PASS') {
      job.status = 'failed';
      job.resultStatus = result.status;
      job.resultReason = result.reason;
      return;
    }
    if (benchmarkTasks.containsKey(job.kind)) {
      if (job.partOneAnswer case final partOne?) {
        page = benchmarkTaskAnswerPage(
            joinBenchmarkTaskAnswers(partOne, parseBenchmarkTaskAnswer(page!)));
      }
      final checks =
          scoreBenchmarkTask(job.kind, parseBenchmarkTaskAnswer(page!));
      final passed = checks.values.where((value) => value).length;
      job.validation = '$passed of ${checks.length} scored checks passed';
    }
    final asset = isAssetKind(job.kind);
    final effort = job.route.reasoningEffort;
    var model = job.route.model;
    if (model.length > 120) model = '${model.substring(0, 120)}…';
    // Every generated entry is tagged: "API" for one model call, "Agent" for
    // a coding-agent CLI that could test and revise its page.
    final agent = job.route.upstream == AiUpstream.agent;
    final description = asset
        ? assetDescription(
            job.idea, agent ? agentRunLabel(job.route.model) : model)
        : '${agent ? 'Agent' : 'API'} · '
        '${job.replaces ? 'Regenerated' : 'Generated'} '
        'from the admin dashboard: '
        '${agent ? agentRunLabel(job.route.model) : '${job.route.upstream.label} · $model'}'
        '${effort == null ? '' : ' · $effort reasoning'}'
        '${job.retryEffort == null ? '' : ' (finished on a compact retry at ${job.retryEffort})'}'
        '${job.buildFixes == 0 ? '' : ' · script fixed after ${job.buildFixes == 1 ? 'an error' : '${job.buildFixes} errors'}'}'
        '${job.continuations == 0 ? '' : ' · written in ${job.continuations + 1} requests to fit Azure\'s per-minute quota'}'
        '${job.providerName == null ? '' : ' · via ${job.providerName}'}'
        '${job.partOneAnswer == null ? '' : ' · part one kept from an earlier run'}'
        '${job.batch ? ' · batch' : ''}.';
    job.count(acc.usage);
    var tokenUse = job.tokenUse;
    if (job.partOneAnswer != null) {
      final before = (await aiBenchmarks.tokenUses())[job.sceneId];
      // Half a count would read as the whole test's.
      tokenUse = tokenUse == null || before == null ? null : before + tokenUse;
    }
    final List<int> bytes;
    final Map<String, dynamic> entry;
    try {
      if (isBlenderKind(job.kind)) {
        final glb = await _buildAssetModel(job, page!);
        if (glb == null) return;
        bytes = glb;
        job.phase = 'saving';
        if (job.kind == kRobotBattlesKind) {
          final summary = robotBattlesValidationSummary(
              utf8.decode(bytes, allowMalformed: true));
          if (summary != null) job.validation = summary;
        }
      } else {
        final document = documentBenchmarks.containsKey(job.kind);
        if (document) job.phase = 'document';
        try {
          bytes = await aiBenchmarks.prepareScene(job.kind, utf8.encode(page!));
        } on ArgumentError catch (e) {
          if (document) {
            job.scriptError = '${e.message}';
            job.scriptTrace = e is DocumentScriptError ? e.trace : '';
          }
          rethrow;
        }
        job.phase = 'saving';
        if (job.kind == kRobotBattlesKind) {
          final summary = robotBattlesValidationSummary(
              utf8.decode(bytes, allowMalformed: true));
          if (summary != null) job.validation = summary;
        }
        if (job.kind == kAirlineAlgorithmKind) {
          final summary = airlineValidationSummary(
              utf8.decode(bytes, allowMalformed: true));
          if (summary != null) job.validation = summary;
        }
      }
      entry = await aiBenchmarks.saveUpload(
        kind: job.kind,
        id: job.sceneId,
        model: job.name,
        vendor: job.vendor,
        description: description,
        bytes: bytes,
        harness: agent ? 'agent' : 'api',
        generationOrder: int.parse(job.id, radix: 36),
        tokenUse: tokenUse,
      );
    } on BenchmarkGenerationSuperseded {
      job.status = 'done';
      job.resultStatus = 'SUPERSEDED';
      job.resultReason = 'A newer generation already saved this benchmark.';
      return;
    } on ArgumentError catch (e) {
      job.status = 'failed';
      job.resultStatus = 'INVALID_OUTPUT';
      job.error = '${e.message}';
      return;
    }
    job.publish = asset
        ? await _publishAssetModel(job.sceneId)
        : await _publishBenchmarkScene(entry,
            kind: job.kind, id: job.sceneId, bytes: bytes);
    job.status = 'done';
  }

  Future<void> _saveBenchmarkGenOutput(BenchmarkGenJob job, String text) async {
    if (text.isEmpty) return;
    try {
      final dir = Directory(_genOutputDir);
      await dir.create(recursive: true);
      await File('${dir.path}/${job.id}.txt').writeAsString(text, flush: true);
      job.hasOutput = true;
    } on FileSystemException catch (e) {
      stderr.writeln('[luma] could not save benchmark reply ${job.id}: $e');
    }
  }

  Future<void> _saveBenchmarkGenResult(
      BenchmarkGenJob job, ChatStreamAccumulator acc) async {
    try {
      await Directory(_genOutputDir).create(recursive: true);
      await File('$_genOutputDir/${job.id}.json').writeAsString(
        const JsonEncoder.withIndent('  ').convert({
          ...job.toJson(),
          'hasResult': true,
          'reply': acc.content,
          'inputTokens': job.priorInputTokens + acc.usage.inputTokens,
          'providerError': acc.error,
          'providerErrorCode': acc.errorCode,
          'providerHttpStatus': acc.providerStatus ?? job.httpStatus,
          'configuredOutputCap': job.outputCapSent ? job.maxTokens : null,
          if (acc is ContinuedStreamAccumulator && acc.pieces.isNotEmpty)
            'continuationPieces': acc.pieces,
        }),
        flush: true,
      );
      job.hasResult = true;
    } on FileSystemException catch (e) {
      stderr.writeln('[luma] could not save benchmark result ${job.id}: $e');
    }
  }
}

/// The "Add benchmark" dialog: key → model → test → entry, top to bottom.
/// The script fills the key, model and test lists from
/// `/admin/benchmarks/generate` and the Assistant tab's model data.
///
/// A switch in the header flips the dialog to [deciderView], the two
/// Decider tests (see `api_decider_tests.dart`). It sits outside the scene form and
/// has its own endpoints and runs; the two only share the dialog. The
/// [ttsView], the Text to Speech test (`api_tts_tests.dart`), is a third.
String _bgDialogHtml(
        {String deciderView = '', String ttsView = '', String wikiView = ''}) =>
    '<dialog id="bgDialog" class="bn-dialog bg-dialog" '
    'aria-labelledby="bgTitle">'
    '<form id="bgForm" novalidate>'
    '<div class="bn-dlg-head"><div><h2 id="bgTitle">Add a benchmark</h2>'
    '<div id="bgSub" class="bn-dlg-sub">A model on one of the server\'s keys writes the '
    'scene from the test\'s prompt.</div>'
    '${deciderView.isEmpty ? '' : '<div class="bg-mode" role="tablist" '
        'aria-label="Benchmark kind">'
        '<button type="button" role="tab" data-mode="scene" '
        'aria-selected="true">Scene benchmark</button>'
        '<button type="button" role="tab" data-mode="decider" '
        'aria-selected="false">Decider test (Moderation)</button>'
        '<button type="button" role="tab" data-mode="support" '
        'aria-selected="false">Decider test (Support emails)</button>'
        '<button type="button" role="tab" data-mode="medical" '
        'aria-selected="false">Decider test (Medical triage)</button>'
        '${ttsView.isEmpty ? '' : '<button type="button" role="tab" '
            'data-mode="tts" aria-selected="false">Text to speech</button>'}'
        '${wikiView.isEmpty ? '' : '<button type="button" role="tab" data-mode="wiki" aria-selected="false">Embedding models</button>'}'
        '</div>'}'
    '</div>'
    '<button type="button" class="bn-icon-btn" data-close aria-label="Close">'
    '${Api._bnCloseIcon}</button></div>'
    '<div class="bg-body">'
    '<div id="bgRunModeField" class="bg-runmode-field">'
    '<div id="bgRunMode" class="bg-runmode" role="radiogroup" '
    'aria-label="Run mode">'
    '<button type="button" role="radio" data-value="single" '
    'aria-checked="true" tabindex="0">Single run</button>'
    '<button type="button" role="radio" data-value="multi" '
    'aria-checked="false" tabindex="-1">Multi-test</button></div>'
    '<span id="bgRunModeHint" class="bg-step-hint">One model, one test, one '
    'reasoning level</span></div>'
    '<section class="bg-step" aria-labelledby="bgStep1">'
    '<div class="bg-step-head"><span class="bg-num" aria-hidden="true">1</span>'
    '<h3 id="bgStep1">API key</h3>'
    '<span class="bg-step-hint">The server\'s own keys</span></div>'
    '<div id="bgKeys" class="bg-keys" role="radiogroup" '
    'aria-labelledby="bgStep1"><div class="muted">Loading keys…</div></div>'
    '</section>'
    '<section class="bg-step" aria-labelledby="bgStep2">'
    '<div class="bg-step-head"><span class="bg-num" aria-hidden="true">2</span>'
    '<h3 id="bgStep2">Model</h3>'
    '<span id="bgModelCount" class="bg-step-hint"></span></div>'
    '<div class="bg-model-tools">'
    '<label id="bgHarnessWrap" class="bg-inline" hidden><span>Harness</span>'
    '<select id="bgHarness" class="bn-input"></select></label>'
    '<input id="bgSearch" class="bn-input" type="search" '
    'placeholder="Search name or model ID" aria-label="Search models" '
    'autocomplete="off">'
    '<label id="bgEffortWrap" class="bg-inline"><span>Reasoning</span>'
    '<select id="bgEffort" class="bn-input"></select></label>'
    '<label id="bgPaidWrap" class="bg-inline bg-paid" hidden '
    'title="Only free models are listed on this key. Turn this on to list '
    'the paid ones too."><input id="bgShowPaid" type="checkbox">'
    '<span>Show paid models</span></label>'
    '</div>'
    '<div id="bgEffortsField" class="bg-efforts-field" hidden>'
    '<div class="bg-prov-head"><span id="bgEffortsLabel">Reasoning levels'
    '</span><span class="muted">Every picked test runs at each</span></div>'
    '<div id="bgEfforts" class="bg-efforts" role="group" '
    'aria-labelledby="bgEffortsLabel"></div></div>'
    '<div id="bgAgentPanel" class="bg-agent" aria-live="polite" hidden></div>'
    '<div id="bgModels" class="bg-models" role="listbox" '
    'aria-labelledby="bgStep2"></div>'
    '<label class="bm-field" style="margin-top:10px"><span>Model ID '
    '<span class="muted">(pick above, or type one the list doesn\'t have)'
    '</span></span>'
    '<input id="bgModelId" class="bn-input" maxlength="200" '
    'spellcheck="false" autocomplete="off" placeholder="vendor/model-name">'
    '</label>'
    '<div id="bgModelNote" class="bg-model-note" role="note" hidden></div>'
    '<div id="bgProviderField" class="bg-provider" hidden>'
    '<div class="bg-prov-head"><span id="bgProvLabel">Provider</span>'
    '<span id="bgProvNote" class="muted"></span></div>'
    '<div id="bgProviders" class="bg-providers" role="radiogroup" '
    'aria-labelledby="bgProvLabel"></div></div>'
    '<label id="bgBatchIdField" class="bm-field" style="margin-top:10px" '
    'hidden><span>Existing batch id <span class="muted">(optional: wait on '
    'a batch that was already submitted instead of paying for a new one)'
    '</span></span>'
    '<input id="bgBatchId" class="bn-input" maxlength="160" '
    'spellcheck="false" autocomplete="off" placeholder="batch-…"></label>'
    '</section>'
    '<section class="bg-step" aria-labelledby="bgStep3">'
    '<div class="bg-step-head"><span class="bg-num" aria-hidden="true">3</span>'
    '<h3 id="bgStep3">Test</h3>'
    '<span id="bgTestHint" class="bg-step-hint">Picks the prompt</span></div>'
    '<div id="bgTests" class="bg-tests" role="radiogroup" '
    'aria-labelledby="bgStep3"></div>'
    '<div id="bgTestTools" class="bg-test-tools" hidden>'
    '<button type="button" class="btn btn-ghost btn-sm" data-tests="all">'
    'Select all</button><button type="button" class="btn btn-ghost btn-sm" '
    'data-tests="none">Clear</button>'
    '<label class="bg-skip" title="When off, a successful run replaces the '
    'matching test at the same reasoning level.">'
    '<input id="bgSkipTested" type="checkbox" checked>'
    'Skip tests this model already has</label></div>'
    '<details id="bgPromptBox" class="bg-prompt"><summary>Prompt '
    '<span id="bgPromptNote" class="muted"></span></summary>'
    '<textarea id="bgPrompt" class="bn-input bm-paste" spellcheck="false" '
    'aria-label="Prompt sent to the model"></textarea>'
    '<div id="bgPromptEdits" class="bg-prompt-foot"><span class="muted">Edits apply to this '
    'run only.</span><button id="bgPromptReset" type="button" '
    'class="btn btn-ghost btn-sm">Restore default</button></div>'
    '</details>'
    '</section>'
    '<section class="bg-step" aria-labelledby="bgStep4">'
    '<div class="bg-step-head"><span class="bg-num" aria-hidden="true">4</span>'
    '<h3 id="bgStep4">Entry</h3>'
    '<span class="bg-step-hint">Filled in for you</span></div>'
    '<div class="bm-grid bg-entry">'
    '<label class="bm-field bm-wide"><span>Shows up as</span>'
    '<input id="bgName" class="bn-input" maxlength="80" autocomplete="off" '
    'placeholder="Sonnet 5.5 (High)"></label>'
    '<label class="bm-field"><span>Company</span>'
    '<select id="bgVendor" class="bn-input">'
    '${Api._bmOptions(Api._bmVendors)}</select></label>'
    '<label class="bm-field"><span>Max output tokens</span>'
    '<input id="bgMaxTokens" class="bn-input" type="number" min="1000" '
    'max="256000" step="1000" inputmode="numeric" placeholder="Automatic">'
    '<span class="muted">The cap applies to each request: a page that runs '
    'past it is continued in follow-ups, keeping what was written. Leave '
    'blank for automatic sizing and compact retries on output limits or '
    'validation failures. Extra requests can add cost.</span></label>'
    '</div>'
    '<div class="bg-preview" aria-live="polite"><span id="bgPreviewLabel" '
    'class="muted">New entry</span> <strong id="bgPreviewName">—</strong> <span id="bgPreviewVendor" '
    'class="muted"></span><code id="bgPreviewId"></code></div>'
    '<div class="bg-cost"><div id="bgCost" class="bg-cost-line" '
    'aria-live="polite"></div>'
    '<details class="bg-prompt bg-cost-all"><summary>Every test and effort '
    '<span class="muted">· estimated cost per run on this model</span>'
    '</summary><div id="bgCostTable" class="bg-cost-table"></div>'
    '</details></div>'
    '</section>'
    '</div>'
    '<div class="bn-dlg-foot">'
    '<span id="bgStatus" class="bn-foot-note" aria-live="polite"></span>'
    '<button type="button" class="btn btn-ghost" data-close>Cancel</button>'
    '<button id="bgStart" type="submit" class="btn btn-primary">Start run'
    '</button></div>'
    '</form>$deciderView$ttsView$wikiView</dialog>'
    '<dialog id="bgLoginDialog" class="bn-dialog bg-login-dialog" '
    'aria-labelledby="bgLoginTitle">'
    '<div class="bn-dlg-head"><h2 id="bgLoginTitle"></h2>'
    '<button type="button" class="bn-icon-btn" id="bgLoginClose" aria-label="Close">'
    '${Api._bnCloseIcon}</button></div>'
    '<div class="bg-login-body">'
    '<div id="bgLoginTerminal" hidden>'
    '<pre id="bgLoginOutput" tabindex="0" aria-label="Sign-in terminal output"></pre>'
    '<div id="bgLoginLinks" class="bg-login-actions"></div>'
    '<form id="bgLoginInput" class="bg-login-actions" hidden>'
    '<input id="bgLoginText" class="bn-input" type="password" maxlength="2048" '
    'autocomplete="off" placeholder="Code or key from the prompt" aria-label="Code or key from the prompt">'
    '<button class="btn btn-ghost" type="submit">Send</button></form>'
    '<div id="bgLoginKeys" class="bg-login-actions" aria-label="Terminal keys" hidden>'
    '<button type="button" class="btn btn-ghost btn-sm" data-key="ArrowUp" aria-label="Up">↑</button>'
    '<button type="button" class="btn btn-ghost btn-sm" data-key="ArrowDown" aria-label="Down">↓</button>'
    '<button type="button" class="btn btn-ghost btn-sm" data-key="ArrowLeft" aria-label="Left">←</button>'
    '<button type="button" class="btn btn-ghost btn-sm" data-key="ArrowRight" aria-label="Right">→</button>'
    '<button type="button" class="btn btn-ghost btn-sm" data-key="Tab">Tab</button>'
    '<button type="button" class="btn btn-ghost btn-sm" data-key="Enter">Enter</button>'
    '<button type="button" class="btn btn-ghost btn-sm" data-key="Escape">Esc</button>'
    '</div></div>'
    '<form id="bgLoginConfig" class="bg-login-config" hidden>'
    '<label class="bm-field"><span>API key</span><input id="bgLoginKey" class="bn-input" '
    'type="password" autocomplete="off" required maxlength="2048"></label>'
    '<div id="bgLoginEndpoint" class="bg-login-config" hidden>'
    '<label class="bm-field"><span>OpenAI-compatible base URL</span><input id="bgLoginBase" '
    'class="bn-input" type="url" placeholder="https://openrouter.ai/api/v1" maxlength="512"></label>'
    '<label class="bm-field"><span>Default model ID</span><input id="bgLoginModel" '
    'class="bn-input" autocomplete="off" spellcheck="false" maxlength="200"></label></div>'
    '<button class="btn btn-primary" type="submit" id="bgLoginSave">Save API key</button></form>'
    '</div><div class="bn-dlg-foot"><span class="bn-foot-note" '
    'id="bgLoginStatus" role="status"></span>'
    '<button type="button" class="btn btn-ghost" id="bgLoginDone">Close</button></div></dialog>';

const _bgCss = r'''
.bg-dialog{width:min(820px,calc(100vw - 32px))}
.bg-dialog form{display:flex;flex-direction:column;min-height:0;flex:1}
.bg-body{overflow:auto;padding:4px 22px 18px;display:flex;flex-direction:column;gap:22px;min-height:0}
.bg-step-head{display:flex;align-items:center;gap:10px;margin-bottom:10px}
.bg-step-head h3{margin:0;font-size:14px;font-weight:650;color:#ece8f7}
.bg-step-hint{margin-left:auto;font-size:12px;color:#8d86a8}
.bg-num{width:24px;height:24px;border-radius:50%;display:inline-flex;align-items:center;justify-content:center;font-size:12px;font-weight:700;background:#241d3d;color:#b9b0f5;border:1px solid #352c55;flex:none;font-variant-numeric:tabular-nums;transition:background .2s,color .2s}
.bg-step.is-done .bg-num{background:#8a7ee0;color:#14111f;border-color:#8a7ee0}
.bg-keys,.bg-tests{display:grid;grid-template-columns:repeat(auto-fit,minmax(170px,1fr));gap:10px}
.bg-opt{position:relative;display:flex;flex-direction:column;gap:3px;text-align:left;padding:12px 14px;min-height:56px;border-radius:12px;background:#12101e;border:1px solid #241e36;color:#ece8f7;font:inherit;cursor:pointer;transition:border-color .15s,background .15s}
.bg-opt:hover:not(:disabled){border-color:#3a3160;background:#161228}
.bg-opt:focus-visible{outline:2px solid #8a7ee0;outline-offset:2px}
.bg-opt[aria-checked=true],.bg-opt[aria-selected=true]{border-color:#8a7ee0;background:#1a1530;box-shadow:inset 0 0 0 1px #8a7ee0}
.bg-opt:disabled{opacity:.5;cursor:not-allowed}
.bg-opt-title{font-weight:600;font-size:13.5px;display:flex;align-items:center;gap:8px}
.bg-opt-sub{font-size:12px;color:#9b94b3}
.bg-dot{width:7px;height:7px;border-radius:50%;background:#e07e7e;flex:none}
.bg-dot.ok{background:#7ee08a}
.bg-model-tools{display:flex;gap:10px;flex-wrap:wrap;align-items:center;margin-bottom:10px}
.bg-model-tools .bn-input[type=search]{flex:1 1 240px}
.bg-inline{display:inline-flex;align-items:center;gap:8px;font-size:12.5px;color:#9b94b3}
.bg-inline .bn-input{min-width:150px;flex:none}
.bg-paid{cursor:pointer;user-select:none}
.bg-paid input{accent-color:#8a7ee0;width:15px;height:15px;margin:0}
.bg-tag.bg-free{background:#173826;color:#8fe0b0;border-color:#24543a}
.bg-tag.bg-done{background:#7ee08a;color:#0f1f14;border-color:#7ee08a}
.bg-model-stats .bg-tested,.bg-model-stats .bg-tested b{color:#7ee08a}
.bg-tag.bg-undeployed{background:#2a2418;color:#e2c48a;border-color:#4a3d22}
.bg-model-note{margin-top:8px;padding:8px 11px;border-radius:9px;background:#221d14;border:1px solid #4a3d22;color:#e2c48a;font-size:12.5px;line-height:1.45}
.bg-tag{flex:none;font-size:10.5px;font-weight:650;letter-spacing:.02em;padding:1px 7px;border-radius:99px;background:#241d3d;color:#b9b0f5;border:1px solid #352c55}
.bg-models{display:grid;grid-template-columns:repeat(auto-fill,minmax(220px,1fr));grid-auto-rows:max-content;gap:8px;max-height:260px;overflow:auto;padding:2px}
.bg-models .bg-opt{min-height:0;padding:10px 12px}
.bg-model-id{font:11px ui-monospace,Consolas,monospace;color:#a9a0c3;overflow-wrap:anywhere}
.bg-model-stats{display:flex;flex-wrap:wrap;gap:4px 10px;font-size:11.5px;color:#c5bed9;margin-top:3px;font-variant-numeric:tabular-nums}
.bg-model-stats b{color:#ece8f7;font-weight:600}
.bg-empty{grid-column:1/-1;color:#8d86a8;font-size:12.5px;padding:14px 4px}
.bg-provider{margin-top:12px}
.bg-prov-head{display:flex;align-items:baseline;gap:10px;margin-bottom:6px;font-size:12.5px;color:#c5bed9;font-weight:600}
.bg-prov-head .muted{margin-left:auto;font-weight:400;font-size:12px}
.bg-providers{max-height:300px;overflow:auto;border:1px solid #241e36;border-radius:10px;background:#12101e}
.bg-prov-row{display:grid;grid-template-columns:minmax(0,2fr) repeat(4,minmax(64px,.8fr)) minmax(58px,.7fr) minmax(74px,.9fr);gap:8px;align-items:center;width:100%;padding:8px 12px;text-align:right;font:inherit;font-size:12.5px;color:#c5bed9;font-variant-numeric:tabular-nums;background:none;border:0;border-bottom:1px solid #1d1830}
.bg-prov-row:last-child{border-bottom:0}
.bg-prov-row>:first-child{text-align:left;min-width:0}
.bg-prov-cols{position:sticky;top:0;z-index:1;background:#16132a;color:#8d86a8;font-size:11.5px;font-weight:600;padding-top:7px;padding-bottom:7px}
button.bg-prov-row{cursor:pointer}
button.bg-prov-row:hover{background:#161228}
button.bg-prov-row:focus-visible{outline:2px solid #8a7ee0;outline-offset:-2px}
button.bg-prov-row[aria-checked=true]{background:#1a1530;box-shadow:inset 3px 0 0 #8a7ee0;color:#ece8f7}
.bg-prov-name{display:flex;flex-wrap:wrap;align-items:center;gap:4px 6px;color:#ece8f7;font-weight:600}
.bg-prov-sub{display:block;font-size:11px;color:#8d86a8;font-weight:400;margin-top:2px}
.bg-prov-row s{color:#6f6889;margin-right:4px;font-size:11px}
.bg-prov-row .is-off{color:#7ee08a}
.bg-prov-row .bg-prov-est b{color:#d9d2ff;font-weight:650}
.bg-prov-row .bg-tag.is-off{background:#17301f;border-color:#24502f;color:#8ee59a}
.bg-prov-row .bg-tag.is-down{background:#3a2430;border-color:#5a3040;color:#ec9a9a}
.bg-prov-row .is-warn{color:#e8c37a}
.bg-providers .bg-empty{padding:12px}
.bg-prompt{margin-top:10px;background:#12101e;border:1px solid #241e36;border-radius:10px}
.bg-prompt>summary{cursor:pointer;padding:10px 12px;font-size:12.5px;color:#c5bed9;font-weight:600;list-style:none;display:flex;gap:8px;align-items:center}
.bg-prompt>summary::-webkit-details-marker{display:none}
.bg-prompt>summary::before{content:"\25B8";color:#8d86a8;transition:transform .15s}
.bg-prompt[open]>summary::before{transform:rotate(90deg)}
.bg-prompt>summary:focus-visible{outline:2px solid #8a7ee0;outline-offset:-2px;border-radius:10px}
.bg-prompt textarea{display:block;width:calc(100% - 24px);margin:0 12px;min-height:220px;max-height:46vh;white-space:pre-wrap}
.bg-prompt-foot{display:flex;justify-content:space-between;align-items:center;gap:8px;padding:8px 12px 10px;font-size:12px}
.bg-entry{padding:0}
.bg-preview{margin-top:12px;background:#12101e;border:1px solid #241e36;border-radius:9px;padding:10px 12px;font-size:13.5px;display:flex;flex-wrap:wrap;gap:6px;align-items:baseline}
.bg-preview code{margin-left:auto;font-size:11.5px;color:#8d86a8}
.bg-cost{margin-top:10px}
.bg-cost-line{font-size:13px;color:#c5bed9;font-variant-numeric:tabular-nums;display:flex;flex-wrap:wrap;gap:4px 12px;align-items:baseline}
.bg-cost-line:empty{display:none}
.bg-cost-line b{color:#ece8f7;font-size:15px;font-weight:650}
.bg-cost-line .bg-cost-warn{color:#e8c37a}
.bg-model-stats .bg-cost-chip{color:#b9b0f5}
.bg-model-stats .bg-cost-chip b{color:#d9d2ff}
.bg-cost-all{margin-top:10px}
.bg-cost-table{overflow-x:auto;padding:0 12px 4px}
.bg-cost-table table{width:100%;border-collapse:collapse;font-size:12.5px;font-variant-numeric:tabular-nums}
.bg-cost-table th,.bg-cost-table td{padding:6px 8px;text-align:right;border-bottom:1px solid #241e36;white-space:nowrap}
.bg-cost-table th:first-child,.bg-cost-table td:first-child{text-align:left}
.bg-cost-table thead th{color:#9b94b3;font-weight:600}
.bg-cost-table tbody tr:last-child td{border-bottom:0}
.bg-cost-table td.is-current{background:#1a1530;color:#ece8f7;font-weight:650;box-shadow:inset 0 0 0 1px #8a7ee0}
.bg-cost-table td.is-capped{color:#e8c37a}
.bg-cost-note{font-size:11.5px;color:#8d86a8;padding:6px 12px 10px}
.bg-runmode-field{display:flex;align-items:center;gap:12px;flex-wrap:wrap;padding-top:6px}
.bg-runmode-field[hidden]{display:none}
.bg-runmode{display:inline-flex;padding:3px;border-radius:10px;background:#12101e;border:1px solid #241e36}
.bg-runmode button{font:inherit;font-size:12.5px;font-weight:600;color:#9b94b3;background:none;border:0;border-radius:7px;padding:6px 14px;cursor:pointer}
.bg-runmode button:hover{color:#ece8f7}
.bg-runmode button[aria-checked=true]{background:#8a7ee0;color:#14111f}
.bg-runmode button:focus-visible{outline:2px solid #8a7ee0;outline-offset:2px}
.bg-inline[hidden]{display:none}
.bg-efforts-field{margin-bottom:10px}
.bg-efforts-field[hidden]{display:none}
.bg-efforts{display:flex;flex-wrap:wrap;gap:6px}
.bg-chip{font:inherit;font-size:12.5px;padding:6px 12px;border-radius:99px;background:#12101e;border:1px solid #241e36;color:#c5bed9;cursor:pointer;transition:border-color .15s,background .15s}
.bg-chip:hover{border-color:#3a3160}
.bg-chip[aria-checked=true]{border-color:#8a7ee0;background:#1a1530;color:#ece8f7;box-shadow:inset 0 0 0 1px #8a7ee0}
.bg-chip:focus-visible{outline:2px solid #8a7ee0;outline-offset:2px}
.bg-chip .bg-chip-note{color:#8d86a8;font-size:11px;margin-left:4px}
.bg-tests .bg-opt[role=checkbox] .bg-opt-title::before{content:"";width:14px;height:14px;border-radius:4px;border:1.5px solid #4a4170;flex:none}
.bg-tests .bg-opt[role=checkbox][aria-checked=true] .bg-opt-title::before{background:#8a7ee0;border-color:#8a7ee0;box-shadow:inset 0 0 0 2px #1a1530}
.bg-test-tools{display:flex;flex-wrap:wrap;align-items:center;gap:6px;margin-top:8px}
.bg-skip{display:inline-flex;align-items:center;gap:7px;margin-left:auto;font-size:12.5px;color:#c5bed9;cursor:pointer}
.bg-skip input{accent-color:#8a7ee0;width:15px;height:15px;margin:0}
.bg-tests .bg-opt.is-tested .bg-opt-sub,.bg-tests .bg-opt.is-tested-other .bg-opt-sub{color:#7ee08a}
.bg-test-tools[hidden]{display:none}
.bg-queue{display:flex;align-items:center;gap:10px;flex-wrap:wrap;font-size:12.5px;color:#c5bed9;padding:8px 12px;border-radius:10px;background:#16132a;border:1px solid #2a2346;font-variant-numeric:tabular-nums}
.bg-queue b{color:#ece8f7}
.bg-queue .btn{margin-left:auto}
.bg-runs{display:flex;flex-direction:column;gap:8px;margin-top:12px}
.bg-runs:empty{display:none}
.bg-run{background:#12101e;border:1px solid #241e36;border-radius:12px;padding:12px 14px;display:grid;grid-template-columns:minmax(0,1fr) auto;gap:6px 12px;align-items:start}
.bg-run.is-failed{border-color:#3a2430}
.bg-run.is-truncated{border-color:#655025}
.bg-run.is-done{border-color:#24382b}
.bg-run-name{font-weight:600;font-size:13.5px;display:flex;flex-wrap:wrap;align-items:center;gap:6px}
.bg-run-name .badge:not(.ok):not(.warn):not(.err){background:#1f1a33;color:#b4addc}
.bg-run-meta{font-size:12px;color:#9b94b3;overflow-wrap:anywhere}
.bg-run-meta code{font-size:11.5px}
.bg-run-actions{display:flex;gap:6px;flex-wrap:wrap;justify-content:flex-end}
.bg-run-actions a.btn{text-decoration:none}
.bg-run-line{grid-column:1/-1;font-size:12.5px;color:#c5bed9;font-variant-numeric:tabular-nums}
.bg-run-err{grid-column:1/-1;font-size:12.5px;color:#ec9a9a;overflow-wrap:anywhere}
.bg-agent{margin:0 0 10px;padding:10px 12px;border-radius:10px;background:#16131f;border:1px solid #2c2640;display:flex;flex-direction:column;gap:8px}
.bg-agent[hidden]{display:none}
.bg-agent-head{font-size:12.5px;color:#b7b0cc;display:flex;align-items:center;justify-content:space-between;gap:10px;flex-wrap:wrap}
.bg-agent-head code,code.bg-agent-login{font-size:11.5px;background:#0f0d16;border:1px solid #2c2640;border-radius:6px;padding:1px 6px;color:#d9d3f0;overflow-wrap:anywhere}
.bg-agent-bad{color:#ec9a9a}
.bg-agent-warn{color:#e0c87e}
.bg-agent-log{margin:8px 0 0;max-height:140px;overflow:auto;white-space:pre-wrap;font-size:11px;background:#0f0d16;border:1px solid #2c2640;border-radius:6px;padding:6px 8px;color:#b7b0cc}
.bg-agent-row{display:grid;grid-template-columns:1fr auto;gap:2px 10px;padding-top:8px;border-top:1px solid #241f34}
.bg-agent-name{font-size:13px;font-weight:600;color:#ece8f7;display:flex;gap:6px;align-items:center;flex-wrap:wrap}
.bg-agent-st{font-size:11.5px;font-weight:650;align-self:center}
.bg-agent-st.is-ok{color:#8fd4a4}.bg-agent-st.is-warn{color:#e2c48a}.bg-agent-st.is-bad{color:#ec9a9a}.bg-agent-st.is-busy{color:#b9b0f5}
.bg-agent-free{grid-column:1/-1;font-size:12px;color:#9a93b0;line-height:1.45}
.bg-agent-login{grid-column:1/-1;justify-self:start;margin-top:3px}
.bg-login-dialog{width:min(720px,calc(100vw - 32px))}
.bg-login-body{padding:0 22px 16px;min-height:0;overflow:auto}
.bg-login-dialog .bn-dlg-foot{flex-shrink:0}
.bg-login-config{display:grid;gap:12px}
.bg-login-config button{justify-self:start}
.bg-login-actions{display:flex;flex-wrap:wrap;gap:6px;margin-top:8px;align-items:center}
.bg-login-actions input{flex:1;min-width:175px}
#bgLoginOutput{margin:0;min-height:5em;max-height:42vh;overflow:auto;padding:10px 12px;border:1px solid #2c2640;border-radius:8px;background:#0f0d16;color:#ece8f7;white-space:pre-wrap;overflow-wrap:anywhere;line-height:1.55}
.bg-agent-log{grid-column:1/-1;font-size:12px}
.bg-agent-log summary{cursor:pointer;color:#b7b0cc}
.bg-agent-log pre{margin:6px 0 0;max-height:220px;overflow:auto;padding:8px 10px;border-radius:8px;background:#0f0d16;border:1px solid #241f34;color:#cfc8e6;white-space:pre-wrap;overflow-wrap:anywhere;font-size:11.5px}
.bg-bar{grid-column:1/-1;position:relative;height:4px;border-radius:99px;background:#241f38;overflow:hidden}
.bg-bar::after{content:"";position:absolute;inset:0;width:35%;border-radius:99px;background:linear-gradient(90deg,#8a7ee0,#a89bf0);animation:bg-slide 1.4s ease-in-out infinite}
@keyframes bg-slide{from{transform:translateX(-100%)}to{transform:translateX(290%)}}
@media (prefers-reduced-motion:reduce){.bg-bar::after{animation:none;width:100%;opacity:.5}}
@media (max-width:700px){.bg-prov-row{grid-template-columns:minmax(0,1.6fr) repeat(2,minmax(56px,.8fr)) minmax(68px,.9fr)}.bg-prov-row>.bg-prov-wide{display:none}.bg-body{padding-left:14px;padding-right:14px}.bg-run{grid-template-columns:1fr}.bg-run-actions{justify-content:flex-start}.bg-preview code{margin-left:0}}
''';

/// Drives the dialog and the runs list under the scenes card. Polls the
/// run list every 2 s while a run is going; a reload picks it back up.
const _bgScript = r'''
(function () {
  const $ = (id) => document.getElementById(id);
  const openBtn = $('bgOpenBtn'), dlg = $('bgDialog');
  if (!openBtn || !dlg || typeof dlg.showModal !== 'function') return;
  const keysBox = $('bgKeys'), modelsBox = $('bgModels'), testsBox = $('bgTests');
  const search = $('bgSearch'), effort = $('bgEffort'), modelId = $('bgModelId');
  const prompt = $('bgPrompt'), promptNote = $('bgPromptNote');
  const nameBox = $('bgName'), vendor = $('bgVendor'), maxTokens = $('bgMaxTokens');
  const status = $('bgStatus'), start = $('bgStart'), runsBox = $('bgRuns');
  const BATCH = ':batch';
  const pickerData = $('aiPickerData');
  const allModels = pickerData ? JSON.parse(pickerData.textContent) : [];
  const EFFORT_LABEL = { '': "Model's default", none: 'Off', minimal: 'Minimal', low: 'Low',
    medium: 'Medium', high: 'High', xhigh: 'Xhigh', max: 'Max', ultra: 'Ultra' };
  const ENTRY_EFFORT = { minimal: 'Minimal', low: 'Low', medium: 'Medium', high: 'High', xhigh: 'Xhigh', max: 'Max', ultra: 'Ultra' };
  let state = null, key = '', model = null, kind = '';
  let nameEdited = false, vendorEdited = false, maxEdited = false;
  // Set while regenerating an existing test: { id, kind, name }.
  let replace = null;
  // Set when the coverage grid opened the dialog: the model's name as the
  // roster spells it, which the entry keeps so the run lands on its row.
  let baseName = '', baseModel = '';
  let timer = null;
  // Multi-test: every test in pickedKinds at every effort in pickedEfforts,
  // each queued as a run of its own (the server runs one worker per model).
  let multi = false;
  const pickedKinds = new Set(), pickedEfforts = new Set();
  const runModeBox = $('bgRunMode'), effortsBox = $('bgEfforts');
  let lastJobs = [], unfinished = [], testedSeen = '';
  // Cards dismissed here stay hidden while the server catches up; busy
  // holds runs with a Stop or Check again in flight, so their button stays
  // disabled across re-renders. A poll that lands while a button is held
  // down waits in deferredJobs, since swapping the card out mid-press
  // swallows the click.
  const dismissed = new Set(), busy = new Set();
  let pressing = false, deferredJobs = null;
  const skipTested = $('bgSkipTested');
  // On these keys only free models are listed until "Show paid models" is
  // on, and each free one carries a Free tag; the server sets m.free
  // (benchmarkModelIsFree). OpenRouter lists its own prices, Ollama lists
  // every model, and Hugging Face has no free model to tell apart.
  const FREE_SPLIT = new Set(['google', 'mistral', 'openai', 'kado', 'zai',
    'cloudflare', 'groq', 'cohere', 'nvidia', 'commandcode']);
  const showPaid = $('bgShowPaid'), paidWrap = $('bgPaidWrap');
  // OpenRouter's providers for the model in provFor; provTag is the one
  // picked, '' for letting OpenRouter route.
  let providers = null, provFor = '', provPending = '', provErr = '', provTag = '', provReq = 0, provTimer = null;
  const providersBox = $('bgProviders');
  const agentPanel = $('bgAgentPanel'), harnessFilter = $('bgHarness');
  const AGENT = 'agent';
  let agentRefreshing = false;

  // The agent runner's harnesses as model cards, rebuilt from every state
  // load so a harness signed in since the page loaded shows up at once.
  // `kimi` alone runs the harness's own default model.
  function syncAgentModels(s) {
    const harnesses = s.agentRunner?.harnesses || [];
    const selected = harnessFilter.value;
    harnessFilter.innerHTML = '<option value="">All harnesses</option>' + harnesses.map((h) =>
      '<option value="' + esc(h.id) + '">' + esc(h.name) + '</option>').join('');
    harnessFilter.value = harnesses.some((h) => h.id === selected) ? selected : '';
    for (let i = allModels.length - 1; i >= 0; i--) if (allModels[i].upstream === AGENT) allModels.splice(i, 1);
    harnesses.forEach((h) => {
      if (!h.installed) return;
      const card = (id, m, info) => ({ upstream: AGENT, id, name: h.name + ' · ' + (info?.name || m), agentReady: h.ready,
        experimental: h.experimental, harnessId: h.id, freebuffPrice: info?.freebucks });
      allModels.push(card(h.id, h.defaultModel || 'default model', { name: h.modelNames?.[h.defaultModel] }));
      (h.models || []).forEach((m) => {
        if (m !== h.defaultModel) allModels.push(card(h.id + ':' + m, m, h.freebuff?.models?.[m] || { name: h.modelNames?.[m] }));
      });
    });
  }
  const allowanceHours = (freebucks) => (freebucks / 5).toLocaleString(undefined, { maximumFractionDigits: 2 });
  function freebuffBalance(h) {
    if (h.id !== 'freebuff' || !h.ready) return '';
    const b = h.freebuff;
    if (b?.dailyRemaining == null) return 'Freebuff account allowance unavailable.';
    const daily = 'Daily allowance ' + allowanceHours(b.dailyRemaining)
      + (b.dailyLimit == null ? '' : ' / ' + allowanceHours(b.dailyLimit)) + ' h';
    const wallet = b.wallet == null ? '' : ' · Wallet ' + allowanceHours(b.wallet) + ' h';
    const reset = b.resetsAt ? ' · Resets ' + new Date(b.resetsAt).toLocaleString() : '';
    return daily + wallet + reset;
  }
  function renderAgentPanel() {
    const r = state?.agentRunner;
    const harnesses = r?.harnesses || [];
    const selected = harnessFilter.value;
    agentPanel.hidden = key !== AGENT || !r;
    $('bgHarnessWrap').hidden = agentPanel.hidden || !harnesses.length;
    if (agentPanel.hidden) return;
    modelId.placeholder = selected ? selected + ':model-name' : MODEL_PLACEHOLDER[AGENT];
    const offline = {
      starting: '<b class="bg-agent-warn">Agent runner starting…</b> The server is bringing it up; its first start builds the image, which takes a few minutes.',
      running: '<b class="bg-agent-warn">Agent runner starting…</b> Its container is up and checking its CLIs.',
      stopped: '<b class="bg-agent-bad">Agent runner shut down.</b> It was switched off from the dashboard; turn it back on with <b>Start</b> at the top right.',
      failed: '<b class="bg-agent-bad">Agent runner failed to start.</b> The server tries again every 30 minutes; <b>Start</b> at the top right tries now.'
        + (r.hostLog ? '<pre class="bg-agent-log">' + esc(r.hostLog) + '</pre>' : ''),
      unknown: '<b class="bg-agent-bad">Agent runner offline.</b> The deploy watcher, which starts it on its own, isn\'t running on the host. Start the runner by hand: <code>docker compose up -d --build agent-runner</code> (in server/).',
    }[r.host] || '<b class="bg-agent-bad">Agent runner offline.</b> Start it on the server: <code>docker compose up -d --build agent-runner</code> (in server/).';
    const net = !r.online
      ? offline
      : r.network === 'locked' ? 'Agent runner online · firewall up: agents reach the internet, never this host or the LAN.'
      : 'Agent runner online · <b class="bg-agent-bad">firewall: ' + esc(r.network) + '</b>';
    const reloadBtn = r.online
      ? '<button type="button" class="btn btn-ghost btn-sm" data-agent-refresh'
        + (agentRefreshing ? ' disabled' : '') + '>'
        + (agentRefreshing ? 'Reloading…' : 'Reload now') + '</button>'
      : '';
    agentPanel.innerHTML = '<div class="bg-agent-head"><span>' + net + '</span>' + reloadBtn + '</div>' + harnesses.filter((h) => !selected || h.id === selected).map((h) => {
      const st = !h.installed ? ['Not installed', 'bad'] : h.busy ? ['Running a test', 'busy']
        : h.ready ? ['Ready', 'ok'] : ['Sign in first', 'warn'];
      return '<div class="bg-agent-row"><div class="bg-agent-name">' + esc(h.name)
        + (h.experimental ? '<span class="bg-tag">Experimental</span>' : '')
        + (h.version ? ' <span class="muted">' + esc(h.version) + '</span>' : '') + '</div>'
        + '<span class="bg-agent-st is-' + st[1] + '">' + st[0] + (h.queued ? ' · ' + h.queued + ' queued' : '') + '</span>'
        + '<div class="bg-agent-free">' + esc(h.free) + '</div>'
        + (h.modelsUpdatedAtMs > 0
          ? '<div class="bg-agent-free">Models updated ' + esc(new Date(h.modelsUpdatedAtMs).toLocaleString())
            + (h.id === 'opencode' || h.id === 'kilo' ? ' · refreshes every 12 h' : '') + '</div>'
          : '')
        + (h.id === 'freebuff' && h.ready ? '<div class="bg-agent-free">' + esc(freebuffBalance(h)) + '</div>' : '')
        + (h.installed && r.online && r.loginAvailable
          ? '<button type="button" class="btn btn-ghost btn-sm bg-agent-login" data-login="' + esc(h.id) + '"'
            + (h.busy || h.queued ? ' disabled' : '') + '>'
            + (h.id === 'gemini' || h.id === 'qwen' ? 'Configure API key' : h.signedIn ? 'Sign in again' : 'Sign in') + '</button>'
          : h.installed && !h.signedIn ? '<code class="bg-agent-login">' + esc(h.login) + '</code>' : '')
        + '</div>';
    }).join('');
  }

  function esc(v) {
    return String(v == null ? '' : v).replace(/[&<>"']/g, (c) => ({
      '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);
  }
  function json(r) {
    return r.text().then((t) => {
      if (r.redirected && /\/admin\/login/.test(r.url)) return { signedOut: true, message: 'Your admin session expired. Reload and sign in again.' };
      try { return JSON.parse(t); } catch (_) { return { message: 'The server answered with HTTP ' + r.status + '.' }; }
    });
  }
  function post(url, body) {
    return fetch(url, { method: 'POST', credentials: 'same-origin',
      headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body || {}) }).then(json);
  }
  const loginDialog = $('bgLoginDialog'), loginStatus = $('bgLoginStatus');
  const loginOutput = $('bgLoginOutput'), loginLinks = $('bgLoginLinks');
  const loginConfig = $('bgLoginConfig'), loginInput = $('bgLoginInput');
  let login = null;

  const loginPost = (flow, action, fields) => post('/admin/benchmarks/agent-login', {
    harness: flow.harness, session: flow.session, action, ...fields,
  });
  function refreshAgentPanel() {
    fetch('/admin/benchmarks/generate', { credentials: 'same-origin' }).then(json).then((s) => {
      if (!state || !s.agentRunner) return;
      state.agentRunner = s.agentRunner;
      syncAgentModels(state);
      model = modelsFor(key).find((m) => m.id === modelId.value.trim()) || null;
      renderAgentPanel();
      renderModels();
      syncStart();
    }).catch(() => {});
  }
  function showLoginOutput(output) {
    if (loginOutput.textContent === output) return;
    const atBottom = loginOutput.scrollTop + loginOutput.clientHeight >= loginOutput.scrollHeight - 4;
    loginOutput.textContent = output;
    if (atBottom) loginOutput.scrollTop = loginOutput.scrollHeight;
    loginLinks.replaceChildren();
    const urls = new Set((output.match(/https:\/\/[^\s<>"']+/g) || [])
      .map((url) => url.replace(/[.,;)\]│]+$/, '')));
    for (const url of [...urls].slice(-5)) {
      const parsed = URL.parse(url);
      if (!parsed || parsed.protocol !== 'https:' || parsed.username || parsed.password) continue;
      const link = document.createElement('a');
      link.className = 'btn btn-ghost btn-sm';
      link.href = parsed.href;
      link.target = '_blank';
      link.rel = 'noopener noreferrer';
      link.textContent = 'Open ' + parsed.hostname;
      loginLinks.append(link);
    }
  }
  async function loginRequest(flow, action, fields) {
    clearTimeout(flow.timer);
    if (action !== 'status') flow.pending = true;
    const revision = flow.revision = (flow.revision || 0) + 1;
    try {
      const r = await loginPost(flow, action, fields);
      if (flow !== login || !loginDialog.open) {
        if (action === 'start' && r.session) {
          flow.session = r.session;
          loginPost(flow, 'cancel').catch(() => {});
        }
        if (r.state === 'done') refreshAgentPanel();
        return;
      }
      if (revision !== flow.revision) return;
      flow.session = r.session || flow.session;
      flow.running = r.state === 'running' || r.state === 'finishing';
      loginInput.hidden = $('bgLoginKeys').hidden = r.state !== 'running';
      showLoginOutput(r.output || '');
      loginStatus.textContent = r.message || (r.state === 'finishing' ? 'Refreshing the harness…'
        : flow.running ? 'Follow the prompt above to sign in.' : 'The runner did not complete sign-in.');
      $('bgLoginDone').textContent = flow.running ? 'End session' : 'Close';
      if (flow.running) flow.timer = setTimeout(() => loginRequest(flow, 'status'), 800);
      else if (r.state === 'done') {
        loginConfig.hidden = true;
        refreshAgentPanel();
      }
    } catch (e) {
      if (flow !== login || !loginDialog.open || revision !== flow.revision) return;
      loginStatus.textContent = 'Could not reach the runner.';
      if (flow.running) flow.timer = setTimeout(() => loginRequest(flow, 'status'), 2000);
    } finally {
      if (action !== 'status') flow.pending = false;
    }
  }
  agentPanel.addEventListener('click', (e) => {
    const reload = e.target.closest('button[data-agent-refresh]');
    if (reload) {
      if (agentRefreshing || reload.disabled) return;
      agentRefreshing = true;
      renderAgentPanel();
      const target = harnessFilter.value || '';
      post('/admin/benchmarks/agent-refresh', target ? { harness: target } : {})
        .then((r) => {
          if (state && r.agentRunner) {
            state.agentRunner = r.agentRunner;
            syncAgentModels(state);
            model = modelsFor(key).find((m) => m.id === modelId.value.trim()) || null;
            renderModels();
            syncStart();
          } else {
            refreshAgentPanel();
          }
        })
        .catch(() => {})
        .finally(() => {
          agentRefreshing = false;
          renderAgentPanel();
        });
      return;
    }
    const button = e.target.closest('button[data-login]');
    const h = state?.agentRunner?.harnesses.find((item) => item.id === button?.dataset.login);
    if (!h || button.disabled || loginDialog.open) return;
    const configure = h.id === 'gemini' || h.id === 'qwen';
    login = { harness: h.id };
    $('bgLoginTitle').textContent = (configure ? 'Configure ' : 'Sign in to ') + h.name;
    $('bgLoginTerminal').hidden = configure;
    $('bgLoginEndpoint').hidden = h.id !== 'qwen';
    $('bgLoginBase').required = $('bgLoginModel').required = h.id === 'qwen';
    loginConfig.hidden = !configure;
    loginInput.hidden = $('bgLoginKeys').hidden = true;
    $('bgLoginSave').disabled = false;
    showLoginOutput('');
    loginStatus.textContent = configure ? '' : 'Starting sign-in…';
    $('bgLoginDone').textContent = 'Close';
    loginDialog.showModal();
    if (configure) $('bgLoginKey').focus();
    else {
      loginOutput.focus();
      loginRequest(login, 'start');
    }
  });
  $('bgLoginClose').onclick = $('bgLoginDone').onclick = () => loginDialog.close();
  loginDialog.addEventListener('close', () => {
    const flow = login;
    login = null;
    clearTimeout(flow?.timer);
    if (flow?.running) loginPost(flow, 'cancel').catch(() => {});
    loginInput.reset();
    loginConfig.reset();
    showLoginOutput('');
    if (flow) agentPanel.querySelector('[data-login="' + CSS.escape(flow.harness) + '"]')?.focus();
  });
  loginConfig.addEventListener('submit', async (e) => {
    e.preventDefault();
    if (!login || login.pending || loginConfig.hidden) return;
    $('bgLoginSave').disabled = true;
    loginStatus.textContent = 'Saving API key…';
    const fields = { apiKey: $('bgLoginKey').value.trim(), baseUrl: $('bgLoginBase').value.trim(),
      model: $('bgLoginModel').value.trim() };
    $('bgLoginKey').value = '';
    await loginRequest(login, 'configure', fields);
    $('bgLoginSave').disabled = false;
  });
  loginInput.addEventListener('submit', (e) => {
    e.preventDefault();
    if (!login?.running || login.pending) return;
    const input = $('bgLoginText');
    loginRequest(login, 'input', { text: input.value });
    input.value = '';
  });
  function sendLoginKey(key) {
    if (login?.running && !login.pending) loginRequest(login, 'input', { key });
  }
  $('bgLoginKeys').addEventListener('click', (e) => {
    const button = e.target.closest('button[data-key]');
    if (button) sendLoginKey(button.dataset.key);
  });
  loginOutput.addEventListener('keydown', (e) => {
    if (!login?.running || !['ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight', 'Enter', 'Backspace', ' '].includes(e.key)) return;
    e.preventDefault();
    sendLoginKey(e.key);
  });
  function kfmt(n) { return n >= 1000 ? (n / 1000).toFixed(n >= 100000 ? 0 : 1).replace(/\.0$/, '') + 'k' : String(n); }
  function price(p) { return p == null ? null : '$' + (p < 1 ? +p.toFixed(3) : p.toFixed(2)); }
  function usd(c) { return c == null ? null : '$' + (c >= 1 ? c.toFixed(2) : c > 0 ? String(+c.toPrecision(3)) : '0'); }

  // What one run is likely to cost: the test's prompt in, and out what runs
  // of that test were billed, times how much this model writes. The figures
  // live in benchmark_cost.dart. A :batch card thinks like its base model.
  const EFFORT_COLS = ['none', 'minimal', 'low', 'medium', 'high', 'xhigh'];
  function baseOf(m) {
    if (!m || !m.id.endsWith(BATCH)) return m;
    return allModels.find((x) => x.upstream === m.upstream && x.id === m.id.slice(0, -BATCH.length)) || m;
  }
  function thinks(m) { const b = baseOf(m); return !b || !Array.isArray(b.efforts) || b.efforts.length > 0; }
  function priceOf(m) {
    if (!m || m.free === true) return null;
    const o = m.output != null ? m.output : m.refOutput;
    if (o == null) return null;
    const i = m.input != null ? m.input : m.refInput;
    // Without a cache price, what is read again is billed like the rest.
    const c = m.output != null ? m.cacheRead : m.refCacheRead;
    return { input: i || 0, output: o, cached: c != null ? c : i || 0, ref: m.output == null };
  }
  function resolvedEffort(m, eff) {
    if (!thinks(m)) return '';
    const b = baseOf(m);
    return eff || (b && b.defaultEffort) || 'medium';
  }
  // [scale] lifts the typical run to the average one, for a sum of runs.
  function estimate(m, eff, t, scale = 1) {
    const cm = state.costModel, p = priceOf(m);
    const r = resolvedEffort(m, eff), b = baseOf(m);
    const known = b ? cm.models[modelKey(b.id)] : undefined;
    let out = t.typicalOutput * scale
      * (r ? (cm.efforts[r] != null ? cm.efforts[r] : cm.efforts.medium) : 1)
      * (known != null ? known : r ? 1 : cm.plainScale);
    out = Math.round(out / 100) * 100;
    const chars = !multi && t.kind === kind ? prompt.value.length : t.prompt.length;
    const loop = t.loopInput;
    const fresh = loop ? loop.fresh : Math.round(chars / cm.promptCharsPerToken) + (t.extraInput || 0);
    const cached = loop ? loop.cached : 0;
    const cap = Number(maxTokens.value) || 0;
    const over = !loop && cap > 0 && out > cap;
    // A streamed run carries on past its cap in follow-up requests, each
    // resending the brief; only a batch really stops at the cap.
    const capped = over && isBatch(m.id);
    if (capped) out = cap;
    const inCost = p ? (fresh * p.input + cached * p.cached) / 1e6 : null;
    const outCost = p ? out * p.output / 1e6 : null;
    const spread = known != null ? cm.known : cm.unknown;
    return { input: fresh + cached, out, capped, continued: over && !capped, ref: !!(p && p.ref),
      known: known != null, cost: p ? inCost + outCost : null,
      low: p ? inCost + outCost * spread[0] : null,
      high: p ? inCost + (capped ? outCost : outCost * spread[1]) : null };
  }
  function currentTest() { return state && state.costModel ? state.tests.find((x) => x.kind === kind) : null; }
  // The Longitude tests call luma's tools while they run, so a batch
  // can't take them; the server refuses those runs too.
  function cantRun(t) { return !!t?.tools && isBatch(modelId.value.trim()); }
  function multiTests() { return state ? state.tests.filter((t) => pickedKinds.has(t.kind) && !cantRun(t)) : []; }
  function effortsInOrder() {
    if (key === AGENT) {
      if (!agentEfforts().length) return [''];
      return effortChoices().map((e) => e.value).filter((v) => pickedEfforts.has(v));
    }
    return state ? state.efforts.map((e) => e.value).filter((v) => pickedEfforts.has(v)) : [...pickedEfforts];
  }
  // The levels the picked agent model can run at, as [{ value, label }]:
  // its own on Freebuff, else whatever its harness's CLI takes a flag for.
  // Empty when there are none to pick.
  function agentEfforts() {
    const id = modelId.value.trim() || harnessFilter.value, at = id.indexOf(':');
    const h = (state?.agentRunner?.harnesses || []).find((x) => x.id === (at < 0 ? id : id.slice(0, at)));
    return (at >= 0 && h?.freebuff?.models?.[id.slice(at + 1)]?.efforts) || h?.efforts || [];
  }
  function effortChoices() {
    if (key === AGENT) return [{ value: '', label: 'CLI default' }, ...agentEfforts()];
    return state ? state.efforts.map((e) => ({ value: e.value, label: EFFORT_LABEL[e.value] || e.label })) : [];
  }
  function fillEffortSelect() {
    const was = effort.value;
    const choices = effortChoices();
    effort.innerHTML = choices.map((e) => '<option value="' + esc(e.value) + '">' + esc(e.label) + '</option>').join('');
    effort.value = choices.some((e) => e.value === was) ? was : '';
  }
  // An agent model with no reasoning levels to pick hides the controls.
  function syncEffortUi() {
    if (state) fillEffortSelect();
    const none = key === AGENT && !agentEfforts().length;
    $('bgEffortWrap').hidden = multi || none;
    $('bgEffortsField').hidden = !multi || none;
  }
  // Tests the roster or a run already has, keyed like benchmarkTestedKey on
  // the server: "kind|model", the model as benchmarkModelKey has it, so a
  // model already run on another key (GLM 4.5 on OpenRouter, glm-4.5 on
  // Z.ai) counts as tested. Keep the two in step.
  const MODEL_KEY_NOISE = new Set(['instruct', 'it', 'hf', 'fp8', 'fp16', 'bf16', 'int4', 'int8', 'awq',
    'gguf', 'fast', 'lora', 'versatile', 'cloud', 'free', 'batch', 'latest',
    'tee', 'claude']);
  const MODEL_KEY_HARNESS = /\((?:opencode|kilo|cline|gemini cli|qwen code|kimi cli|freebuff|mistral vibe)\)/g;
  function modelKey(name) {
    let s = String(name || '').toLowerCase().trim();
    const colon = s.indexOf(': ');
    if (colon > 0 && colon < 30) s = s.slice(colon + 2);
    // An agent run counts as its model, unless the harness is all it names.
    const plain = s.replace(MODEL_KEY_HARNESS, ' ').trim();
    if (!/^(?:default|free|auto)?\s*(?:\(|$)/.test(plain)) s = plain;
    if (!/\s/.test(s)) s = s.slice(s.lastIndexOf('/') + 1);
    s = s.replace(/(?<![\d.])(?:20\d\d-?[01]\d-?[0-3]\d|[01]\d-20\d\d)(?![\d.])/g, ' ')
      .replace(/(?<![\d.])(\d{1,2})-(\d)(?![\w.])/g, '$1.$2');
    return s.split(/[^\p{L}\p{N}.]+/u).filter((w) => w && !MODEL_KEY_NOISE.has(w))
      .map((w) => w.replace(/^v(?=\d)/, '')).join(' ');
  }
  function testedKey(k, name) { return k + '|' + modelKey(name); }
  function testedKeys() {
    const keys = new Set(state && Array.isArray(state.tested) ? state.tested : []);
    lastJobs.forEach((j) => {
      if (j.status === 'running' || j.status === 'done') keys.add(testedKey(j.kind, j.name));
    });
    return keys;
  }
  function entryNameAt(eff) {
    const n = nameBox.value.trim();
    return (ENTRY_EFFORT[eff] ? n + ' (' + ENTRY_EFFORT[eff] + ')' : n).slice(0, 80).trim();
  }
  function isTested(keys, k, eff) { return keys.has(testedKey(k, entryNameAt(eff))); }
  // What each model card says about the roster: which tests the model has a
  // run for, whatever key or free route it ran on, and how many of the runs
  // picked right now are among them. Built once per list render.
  function testedIndex() {
    const byModel = new Map(), runnable = new Set(state.tests.map((t) => t.kind));
    testedKeys().forEach((k) => {
      const at = k.indexOf('|'), kindOf = k.slice(0, at), name = k.slice(at + 1);
      if (!runnable.has(kindOf)) return;
      if (!byModel.has(name)) byModel.set(name, new Set());
      byModel.get(name).add(kindOf);
    });
    return { byModel, total: runnable.size, models: new Set(allModels.map((m) => modelKey(cardName(m)))) };
  }
  // The reasoning levels the model keyed [base] has runs at, each with the
  // tests it ran there.
  function testedLevels(index, base) {
    return ['', ...Object.keys(ENTRY_EFFORT), 'ultracode']
      // "Qwen 3.7 Max" is a model of its own, not Qwen 3.7 at Max.
      .filter((eff) => !eff || !index.models.has(base + ' ' + eff))
      .map((eff) => ({ label: ENTRY_EFFORT[eff] || (eff ? 'Ultracode' : 'Default'),
        kinds: index.byModel.get(eff ? base + ' ' + eff : base) }))
      .filter((l) => l.kinds);
  }
  // The key of the model being entered, without the level a single run's
  // name ends in.
  function enteredModelKey(index) {
    const name = modelKey(nameBox.value);
    if (multi || index.models.has(name)) return name;
    const eff = [...Object.keys(ENTRY_EFFORT), 'ultracode'].find((e) => name.endsWith(' ' + e));
    return eff ? name.slice(0, -eff.length - 1) : name;
  }
  function cardTested(index, m) {
    const base = modelKey(cardName(m));
    if (!base) return null;
    const at = (eff) => index.byModel.get(eff && eff !== 'none' ? base + ' ' + eff : base);
    const any = new Set(), levels = [];
    testedLevels(index, base).forEach((l) => {
      l.kinds.forEach((k) => any.add(k));
      levels.push(l.label + ': ' + l.kinds.size);
    });
    const t = currentTest();
    const kinds = multi ? multiTests().map((x) => x.kind) : t ? [kind] : [];
    const effs = multi ? effortsInOrder() : [effort.value];
    let done = 0;
    effs.forEach((eff) => kinds.forEach((k) => { if (at(eff)?.has(k)) done++; }));
    return { count: any.size, total: index.total, levels: levels.join(', '), done, picked: effs.length * kinds.length };
  }
  // Every test × reasoning level pairing Start would queue, less the ones
  // already tested while "Skip tests this model already has" is on.
  function multiPairs() {
    const keys = skipTested.checked ? testedKeys() : null;
    const out = [];
    effortsInOrder().forEach((eff) => multiTests().forEach((t) => {
      if (!keys || !isTested(keys, t.kind, eff)) out.push({ t: t, eff: eff });
    }));
    return out;
  }
  function multiCount() { return multiPairs().length; }
  // Says on each test card how much of the picked levels it already has, or
  // which other levels it was run at when it has none of them.
  function markTested() {
    if (!state) return;
    const keys = testedKeys(), effs = multi ? effortsInOrder() : [effort.value];
    // A single run's name already ends in its level.
    const has = (k, eff) => multi ? isTested(keys, k, eff) : keys.has(testedKey(k, nameBox.value));
    const index = testedIndex(), levels = testedLevels(index, enteredModelKey(index));
    testsBox.querySelectorAll('[data-value]').forEach((b) => {
      const t = state.tests.find((x) => x.kind === b.dataset.value);
      if (!t) return;
      const blocked = cantRun(t);
      b.disabled = blocked || !!(replace && replace.kind !== t.kind);
      if (multi) b.setAttribute('aria-checked', pickedKinds.has(t.kind) && !blocked ? 'true' : 'false');
      if (blocked) {
        b.classList.remove('is-tested', 'is-tested-other');
        b.querySelector('.bg-opt-sub').textContent = 'Can’t run as a batch';
        return;
      }
      const done = effs.filter((eff) => has(t.kind, eff)).length;
      const others = done ? [] : levels.filter((l) => l.kinds.has(t.kind)).map((l) => l.label);
      b.classList.toggle('is-tested', done > 0 && done === effs.length);
      b.classList.toggle('is-tested-other', others.length > 0);
      b.querySelector('.bg-opt-sub').textContent = others.length ? 'Only tested at ' + others.join(', ')
        : !done ? kfmt(t.prompt.length) + ' character prompt'
        : done === effs.length ? 'Already tested' + (effs.length > 1 ? ' at every picked level' : '')
        : 'Tested at ' + done + ' of ' + effs.length + ' picked levels';
    });
    $('bgTestTools').querySelector('[data-tests=all]').textContent = skipTested.checked ? 'Select all untested' : 'Select all';
  }
  // The estimate for what Start would queue on [m]: one run, or every
  // multi-test pairing summed. Null when there is nothing to estimate.
  function selectionCost(m) {
    if (!state || !state.costModel) return null;
    if (!multi) {
      const t = currentTest();
      return t ? estimate(m, effort.value, t) : null;
    }
    const pairs = multiPairs();
    if (!pairs.length) return null;
    const sum = { input: 0, out: 0, cost: 0, capped: false, continued: false, ref: false };
    pairs.forEach((p) => {
      const e = estimate(m, p.eff, p.t, pairs.length > 1 ? state.costModel.meanOverTypical : 1);
      sum.input += e.input;
      sum.out += e.out;
      sum.cost = sum.cost == null || e.cost == null ? null : sum.cost + e.cost;
      sum.capped = sum.capped || e.capped;
      sum.continued = sum.continued || e.continued;
      sum.ref = sum.ref || e.ref;
    });
    return sum;
  }

  // The provider list only applies to a streamed OpenRouter model.
  function providerApplies(id) { return key === 'openrouter' && id.includes('/') && !isBatch(id); }
  function pickedProvider() {
    const id = modelId.value.trim();
    return provTag && providers && provFor === id ? providers.find((p) => p.tag === provTag) || null : null;
  }
  // [m] priced like [p]: the provider's own rates instead of the catalog's.
  function withProvider(m, p) {
    if (!p) return m;
    return Object.assign({}, m || { id: modelId.value.trim(), upstream: key }, { input: p.input, output: p.output, cacheRead: p.cacheRead });
  }
  function loadProviders() {
    const id = modelId.value.trim();
    if (providerApplies(id) && (id === provFor || id === provPending)) { renderProviders(); return; }
    clearTimeout(provTimer);
    const n = ++provReq;
    providers = null; provFor = ''; provTag = ''; provErr = '';
    provPending = providerApplies(id) ? id : '';
    renderProviders();
    if (!provPending) return;
    // Typing an ID waits for a pause before asking.
    provTimer = setTimeout(() => {
      fetch('/admin/benchmarks/generate/providers?model=' + encodeURIComponent(id), { credentials: 'same-origin' })
        .then(json).then((r) => {
          if (n !== provReq) return;
          provPending = '';
          provFor = id;
          providers = Array.isArray(r.providers) ? r.providers : null;
          provErr = providers ? '' : r.message || 'Could not list the providers.';
          autofill();
        }).catch(() => {
          if (n !== provReq) return;
          provPending = '';
          provFor = id; providers = null; provErr = 'Could not list the providers (network error).';
          renderProviders();
        });
    }, 300);
  }
  function renderProviders() {
    const id = modelId.value.trim();
    const show = providerApplies(id);
    $('bgProviderField').hidden = !show;
    if (!show) return;
    const note = $('bgProvNote');
    if (provFor !== id) { note.textContent = ''; providersBox.innerHTML = '<div class="bg-empty">Loading OpenRouter’s providers…</div>'; return; }
    if (!providers) { note.textContent = ''; providersBox.innerHTML = '<div class="bg-empty">' + esc(provErr) + ' The run can still let OpenRouter pick.</div>'; return; }
    note.textContent = providers.length ? providers.length + ' serve' + (providers.length === 1 ? 's' : '') + ' this model · per million tokens' : '';
    const cap = Number(maxTokens.value) || 0;
    function est(m) {
      const e = priceOf(m) ? selectionCost(m) : null;
      return !e || e.cost == null ? '–' : '≈ <b>' + esc(usd(e.cost)) + '</b>';
    }
    function was(p, v) { return p.discount ? '<s>' + esc(price(v / (1 - p.discount))) + '</s>' : ''; }
    function cell(v, cls) { return '<span' + (cls ? ' class="' + cls + '"' : '') + '>' + v + '</span>'; }
    const head = '<div class="bg-prov-row bg-prov-cols" aria-hidden="true"><span>Provider</span><span>Input</span><span>Output</span>'
      + '<span class="bg-prov-wide">Cache read</span><span class="bg-prov-wide">Max out</span><span class="bg-prov-wide">Uptime</span><span>' + (multi ? 'Est. total' : 'Est. / run') + '</span></div>';
    const auto = '<button type="button" role="radio" class="bg-prov-row" data-value="" aria-checked="false">'
      + '<span><span class="bg-prov-name">Auto</span><span class="bg-prov-sub">OpenRouter picks, and falls back on errors</span></span>'
      + cell(esc(model && price(model.input) || '–')) + cell(esc(model && price(model.output) || '–'))
      + cell('–', 'bg-prov-wide') + cell(model && model.maxOutput ? kfmt(model.maxOutput) : '–', 'bg-prov-wide') + cell('–', 'bg-prov-wide')
      + cell(est(model), 'bg-prov-est') + '</button>';
    const rows = providers.map((p) => {
      const tags = [];
      if (p.quantization) tags.push('<span class="bg-tag">' + esc(p.quantization) + '</span>');
      if (p.tier) tags.push('<span class="bg-tag">' + esc(p.tier.charAt(0).toUpperCase() + p.tier.slice(1)) + '</span>');
      if (p.discount) tags.push('<span class="bg-tag is-off">' + Math.round(p.discount * 100) + '% off</span>');
      if (p.down) tags.push('<span class="bg-tag is-down">Down</span>');
      const sub = [];
      if (p.latencyMs != null) sub.push((p.latencyMs / 1000).toFixed(2) + 's latency');
      if (p.throughput != null) sub.push(Math.round(p.throughput) + ' tps');
      if (!p.reasoning) sub.push('no reasoning control');
      const short = p.maxOutput && cap > p.maxOutput;
      return '<button type="button" role="radio" class="bg-prov-row" data-value="' + esc(p.tag) + '" aria-checked="false"'
        + ' title="' + esc(p.name + ' · ' + p.tag + (short ? ' · writes at most ' + kfmt(p.maxOutput) + ' tokens' : '')) + '">'
        + '<span><span class="bg-prov-name">' + esc(p.name) + tags.join('') + '</span>'
        + (sub.length ? '<span class="bg-prov-sub">' + esc(sub.join(' · ')) + '</span>' : '') + '</span>'
        + cell(was(p, p.input) + esc(price(p.input)), p.discount ? 'is-off' : '')
        + cell(was(p, p.output) + esc(price(p.output)), p.discount ? 'is-off' : '')
        + cell(p.cacheRead == null ? '–' : esc(price(p.cacheRead)), 'bg-prov-wide')
        + cell(p.maxOutput ? kfmt(p.maxOutput) : '–', 'bg-prov-wide' + (short ? ' is-warn' : ''))
        + cell(p.uptime == null ? '–' : p.uptime.toFixed(1) + '%', 'bg-prov-wide')
        + cell(est(withProvider(model, p)), 'bg-prov-est') + '</button>';
    });
    const focused = providersBox.contains(document.activeElement) ? document.activeElement.dataset.value : null;
    providersBox.innerHTML = head + auto + (providers.length ? rows.join('')
      : '<div class="bg-empty">OpenRouter lists no providers for this model.</div>');
    radio(providersBox, provTag);
    if (focused != null) {
      const b = [...providersBox.querySelectorAll('[role=radio]')].find((x) => x.dataset.value === focused);
      if (b) b.focus();
    }
  }
  function pickProvider(tag) {
    provTag = tag;
    radio(providersBox, tag);
    autofill();
  }
  function effortCols(m) {
    if (!thinks(m)) return [''];
    const b = baseOf(m);
    const listed = b && Array.isArray(b.efforts) ? b.efforts : [];
    return EFFORT_COLS.filter((e) => e === 'none' || e === effort.value || (multi && pickedEfforts.has(e)) || !listed.length || listed.includes(e));
  }
  function renderCost() {
    const line = $('bgCost'), table = $('bgCostTable');
    const t = currentTest(), id = modelId.value.trim();
    const n = multi ? multiCount() : 1;
    if (multi ? !n || !id : !t || !id) {
      line.innerHTML = multi
        ? '<span class="muted">' + (id ? 'Pick at least one test and reasoning level' : 'Pick a model') + ' to see what the runs cost.</span>'
        : t ? '<span class="muted">Pick a model to see what a run costs.</span>' : '';
      table.innerHTML = '';
      return;
    }
    const prov = pickedProvider();
    const pm = withProvider(model, prov);
    const e = selectionCost(pm);
    const parts = [e.cost == null
      ? '<span>Estimated cost: no price listed for this model</span>'
      : multi ? '<span>Estimated total <b>≈ ' + usd(e.cost) + '</b> for ' + n + ' run' + (n === 1 ? '' : 's') + '</span>'
      : '<span>Estimated cost <b>≈ ' + usd(e.cost) + '</b> per run</span>'
        + '<span class="muted">8 in 10 runs: ' + usd(e.low) + ' to ' + usd(e.high)
        + (e.known ? '' : ' (no runs of this model yet)') + '</span>'];
    parts.push('<span>' + kfmt(e.input) + ' in · ' + kfmt(e.out) + ' out' + (multi ? ' in all' : '') + '</span>');
    if (!maxTokens.value.trim()) parts.push('<span class="muted">Automatic: compact retries may add cost</span>');
    if (!thinks(model)) parts.push('<span class="muted">Lists no reasoning, so effort changes nothing</span>');
    if (e.capped) parts.push('<span class="bg-cost-warn">' + (multi ? 'Some runs reach the output cap; their pages may be cut off'
      : 'Reaches the ' + kfmt(e.out) + ' output cap; the page may be cut off') + '</span>');
    if (e.continued) parts.push('<span class="muted">' + (multi ? 'Some runs go' : 'Goes')
      + ' past the output cap and continue in follow-up requests, which resend the brief</span>');
    if (e.ref) parts.push('<span class="muted">OpenRouter price for the same model</span>');
    if (prov) parts.push('<span class="muted">on ' + esc(prov.name) + '’s prices</span>');
    if (prov && prov.maxOutput && (Number(maxTokens.value) || 0) > prov.maxOutput) {
      parts.push('<span class="bg-cost-warn">' + esc(prov.name) + ' writes at most ' + kfmt(prov.maxOutput) + ' tokens, below the output cap</span>');
    }
    line.innerHTML = parts.join('');

    const cols = effortCols(model);
    const curs = new Set(multi ? [...pickedEfforts].map((x) => resolvedEffort(model, x)) : [resolvedEffort(model, effort.value)]);
    const tests = state.tests;
    table.innerHTML = '<table><thead><tr><th>Test</th>'
      + cols.map((c) => '<th>' + esc(c ? EFFORT_LABEL[c] : 'Any effort') + '</th>').join('')
      + '</tr></thead><tbody>'
      + tests.map((x) => '<tr><td>' + esc(x.label) + '</td>' + cols.map((c) => {
        const r = estimate(pm, c, x);
        const cls = [(multi ? pickedKinds.has(x.kind) : x.kind === kind) && curs.has(c) ? 'is-current' : '', r.capped ? 'is-capped' : ''].filter(Boolean).join(' ');
        return '<td' + (cls ? ' class="' + cls + '"' : '')
          + ' title="' + esc(kfmt(r.input) + ' in · ' + kfmt(r.out) + ' out' + (r.capped ? ', at the output cap' : '')) + '">'
          + esc(r.cost == null ? '–' : usd(r.cost)) + '</td>';
      }).join('') + '</tr>').join('')
      + '</tbody></table>'
      + '<div class="bg-cost-note">Per run, from what earlier runs were billed: the usual output of each test, '
      + 'times how much this model writes. Most runs land within half to double this.</div>';
  }
  function elapsed(ms) {
    const s = Math.max(0, Math.round(ms / 1000));
    return s < 60 ? s + 's' : Math.floor(s / 60) + 'm ' + String(s % 60).padStart(2, '0') + 's';
  }
  function slug(s) {
    return s.toLowerCase().replace(/\([^)]*\)/g, ' ').replace(/\./g, '')
      .replace(/[^a-z0-9]+/g, '_').replace(/^_+|_+$/g, '');
  }

  function radio(box, value) {
    const items = [...box.querySelectorAll('[role=radio]')];
    const focusable = items.find((b) => b.dataset.value === value) || items.find((b) => !b.disabled);
    items.forEach((b) => {
      b.setAttribute('aria-checked', b.dataset.value === value ? 'true' : 'false');
      b.tabIndex = b === focusable ? 0 : -1;
    });
  }
  function radioKeys(box, pick) {
    box.addEventListener('keydown', (e) => {
      if (!/^Arrow(Left|Right|Up|Down)$/.test(e.key)) return;
      const items = [...box.querySelectorAll('[role=radio]:not(:disabled)')];
      const at = items.indexOf(document.activeElement);
      if (at < 0) return;
      e.preventDefault();
      const next = items[(at + (/Right|Down/.test(e.key) ? 1 : items.length - 1)) % items.length];
      next.focus();
      pick(next.dataset.value);
    });
    box.addEventListener('click', (e) => {
      const b = e.target.closest('[role=radio]');
      if (b && !b.disabled) pick(b.dataset.value);
    });
  }

  function modelsFor(upstream) { return allModels.filter((m) => m.upstream === upstream); }
  function norm(s) { return String(s || '').toLowerCase().replace(/[^a-z0-9]/g, ''); }
  function shortName(m) {
    let n = m.name || m.id.split('/').pop();
    const colon = n.indexOf(': ');
    if (colon > 0 && colon < 30) n = n.slice(colon + 2);
    return n.replace(/\s*\(batch\)$/i, '');
  }
  // The listed model a roster name means: the same letters and digits as
  // its display name or the last part of its ID. Streamed variants only;
  // the company's own prefix, then the key already picked, break ties.
  function findModel(name, vendorId) {
    const want = norm(name);
    if (!want || !state) return null;
    const ownKey = { google: 'google' }[vendorId];
    const harness = key === AGENT && harnessFilter.value;
    const score = (m) => (vendorId && (m.id.startsWith(vendorId + '/') || m.upstream === ownKey) ? 2 : 0) + (m.upstream === key ? 1 : 0);
    const hits = [];
    state.keys.filter((k) => k.configured).forEach((k) => modelsFor(k.upstream).forEach((m) => {
      if (m.id.endsWith(BATCH)) return;
      if (norm(shortName(m)) === want || norm(m.id.split('/').pop()) === want) hits.push(m);
    }));
    hits.sort((a, b) => score(b) - score(a) || (b.harnessId === harness) - (a.harnessId === harness));
    return hits[0] || null;
  }
  // OpenRouter's `:batch` variants are models of their own that run
  // through its Batch API: half price, finished within 24 hours.
  function isBatch(id) { return key === 'openrouter' && id.endsWith(BATCH); }
  function syncStart() {
    const batch = isBatch(modelId.value.trim());
    $('bgBatchIdField').hidden = !batch || multi;
    if (multi) {
      const n = multiCount();
      start.textContent = n ? 'Queue ' + n + ' run' + (n === 1 ? '' : 's') : 'Queue runs';
    } else {
      start.textContent = !batch ? (replace ? 'Regenerate' : 'Start run')
        : $('bgBatchId').value.trim() ? 'Attach batch' : 'Submit batch';
    }
    start.disabled = !!(state && !state.keys.some((k) => k.configured));
  }
  function keyCount(u) {
    const all = modelsFor(u);
    if (u === AGENT) {
      const r = state && state.agentRunner;
      if (!r || !r.online) return 'Runner offline';
      const hs = r.harnesses || [];
      return hs.filter((h) => h.ready).length + ' of ' + hs.length + ' harnesses ready';
    }
    if (u === 'azure') {
      const deployed = all.filter((m) => m.deployed !== false).length;
      return deployed + ' deployed of ' + all.length + ' listed';
    }
    if (!FREE_SPLIT.has(u)) return all.length + ' models listed';
    const free = all.filter((m) => m.free === true).length;
    return free === all.length && free ? 'All ' + free + ' free'
      : free + ' free of ' + all.length + ' listed';
  }
  function labelOf(u) { const k = state && state.keys.find((x) => x.upstream === u); return k ? k.label : u; }
  function renderKeys() {
    keysBox.innerHTML = state.keys.map((k) => '<button type="button" role="radio" class="bg-opt" data-value="' + esc(k.upstream) + '"'
      + (k.configured ? '' : ' disabled') + ' aria-checked="false">'
      + '<span class="bg-opt-title"><span class="bg-dot' + (k.configured ? ' ok' : '') + '"></span>' + esc(k.label) + '</span>'
      + '<span class="bg-opt-sub">' + (k.configured ? keyCount(k.upstream)
        : k.upstream === AGENT ? 'Agent runner not set up' : 'No key on the server') + '</span>'
      + '</button>').join('');
    radio(keysBox, key);
  }
  // Radios in a single run; checkboxes in a multi-test.
  function renderTests() {
    testsBox.setAttribute('role', multi ? 'group' : 'radiogroup');
    testsBox.innerHTML = state.tests.map((t) => '<button type="button" role="' + (multi ? 'checkbox' : 'radio') + '" class="bg-opt" data-value="' + esc(t.kind) + '"'
      + ' aria-checked="' + (multi && pickedKinds.has(t.kind) ? 'true' : 'false') + '"'
      + (replace && replace.kind !== t.kind ? ' disabled' : '') + '>'
      + '<span class="bg-opt-title">' + esc(t.label) + '</span>'
      + '<span class="bg-opt-sub">' + kfmt(t.prompt.length) + ' character prompt' + '</span></button>').join('');
    if (!multi) radio(testsBox, kind);
  }
  // The multi-test's reasoning levels. One the model doesn't list is still
  // offered (lists go stale), just marked.
  function renderEfforts() {
    if (!state) return;
    if (key === AGENT) {
      effortsBox.innerHTML = effortChoices().map((e) => '<button type="button" role="checkbox" class="bg-chip" data-value="'
        + esc(e.value) + '" aria-checked="' + (pickedEfforts.has(e.value) ? 'true' : 'false') + '">' + esc(e.label) + '</button>').join('');
      return;
    }
    const b = baseOf(model);
    const listed = b && Array.isArray(b.efforts) ? b.efforts : [];
    effortsBox.innerHTML = state.efforts.map((e) => {
      const off = !!e.value && e.value !== 'none' && (!thinks(model) || (listed.length > 0 && !listed.includes(e.value)));
      return '<button type="button" role="checkbox" class="bg-chip" data-value="' + esc(e.value) + '" aria-checked="'
        + (pickedEfforts.has(e.value) ? 'true' : 'false') + '"'
        + (off ? ' title="This model doesn’t list this reasoning level"' : '') + '>'
        + esc(EFFORT_LABEL[e.value] || e.label) + (off ? '<span class="bg-chip-note">not listed</span>' : '') + '</button>';
    }).join('');
  }
  function toggle(set, value, b) {
    if (set.has(value)) set.delete(value); else set.add(value);
    b.setAttribute('aria-checked', set.has(value) ? 'true' : 'false');
    renderModels();
    autofill();
  }
  function setMulti(v) {
    multi = (v === true || v === 'multi') && !replace;
    radio(runModeBox, multi ? 'multi' : 'single');
    $('bgRunModeHint').textContent = multi
      ? 'Every picked test at every picked reasoning level, queued and run one after another'
      : 'One model, one test, one reasoning level';
    if (multi) {
      if (!pickedEfforts.size) pickedEfforts.add(effort.value);
      const t = state && state.tests.find((x) => x.kind === kind);
      if (!pickedKinds.size && t) pickedKinds.add(kind);
    }
    syncEffortUi();
    $('bgPromptBox').hidden = multi;
    $('bgTestTools').hidden = !multi;
    $('bgStep3').textContent = multi ? 'Tests' : 'Test';
    $('bgTestHint').textContent = multi ? 'Pick any number; each uses its default prompt' : 'Picks the prompt';
    nameBox.placeholder = multi ? 'Sonnet 5.5' : 'Sonnet 5.5 (High)';
    if (state) { renderTests(); renderEfforts(); renderModels(); }
    autofill();
  }
  function hidesPaid() { return FREE_SPLIT.has(key) && !showPaid.checked; }
  function renderModels() {
    const q = search.value.trim().toLowerCase(), nq = norm(q);
    paidWrap.hidden = !FREE_SPLIT.has(key);
    const selected = key === AGENT && harnessFilter.value;
    const harness = selected && state?.agentRunner?.harnesses?.find((h) => h.id === selected);
    const all = modelsFor(key).filter((m) => !harness || m.harnessId === harness.id);
    const hidden = hidesPaid() ? all.filter((m) => m.free === false).length : 0;
    const list = all
      .filter((m) => !(hidesPaid() && m.free === false))
      .filter((m) => {
        if (!q) return true;
        const hay = (m.id + ' ' + (m.name || '') + (isBatch(m.id) ? ' batch' : '')).toLowerCase();
        return hay.includes(q) || (!!nq && norm(hay).includes(nq));
      })
      .sort((a, b) => (a.deployed === false) - (b.deployed === false)
        || (b.intelligence || 0) - (a.intelligence || 0) || (a.name || a.id).localeCompare(b.name || b.id));
    $('bgModelCount').textContent = !key ? ''
      : list.length + (hidesPaid() ? ' free' : '') + ' on ' + (harness ? harness.name : labelOf(key))
        + (hidden ? ' · ' + hidden + ' paid hidden' : '');
    if (!key) { modelsBox.innerHTML = '<div class="bg-empty">Pick a key first.</div>'; return; }
    if (!list.length) {
      modelsBox.innerHTML = '<div class="bg-empty">' + (q ? 'No ' + (hidden ? 'free ' : '') + 'model matches “' + esc(q) + '”. '
          + (hidden ? 'Turn on “Show paid models”, or type' : 'Type') + ' its ID below instead.'
        : hidden ? 'No free models on this key. Turn on “Show paid models” to see the other ' + hidden + '.'
        : harness ? 'No models listed for ' + esc(harness.name) + '.'
        : key === 'azure' ? 'Azure listed no models. Check the key and endpoint, or deploy a model in the Foundry portal and type its deployment name below.'
        : 'No models listed for this key. Refresh model data on the Maintenance tab, or type an ID below.') + '</div>';
      return;
    }
    const index = state ? testedIndex() : null;
    modelsBox.innerHTML = list.slice(0, 240).map((m) => {
      const stats = [];
      const has = index && cardTested(index, m);
      if (has && has.count) stats.push('<span class="bg-tested" title="' + esc('Tests this model has a run for, by reasoning level. ' + has.levels)
        + '">Tested <b>' + has.count + '/' + has.total + '</b></span>');
      if (m.freebuffPrice != null) stats.push(m.freebuffPrice === 0
        ? '<span>Unmetered</span>'
        : '<span><b>' + esc(allowanceHours(m.freebuffPrice)) + ' h</b> per 1-hour session</span>');
      if (m.intelligence != null) stats.push('<span>Intel <b>' + Math.round(m.intelligence) + '</b></span>');
      if (m.maxOutput) stats.push('<span>Out <b>' + kfmt(m.maxOutput) + '</b></span>');
      if (price(m.output)) stats.push('<span><b>' + price(m.input) + '</b> / <b>' + price(m.output) + '</b> per M</span>');
      const batch = isBatch(m.id);
      if (batch) stats.push('<span>Up to <b>24 h</b></span>');
      const t = currentTest();
      const e = priceOf(m) ? selectionCost(m) : null;
      if (e && multi) {
        const n = multiCount();
        stats.push('<span class="bg-cost-chip" title="' + esc('Estimated cost of all ' + n + ' runs: '
          + kfmt(e.input) + ' in · ' + kfmt(e.out) + ' out') + '">≈ <b>' + usd(e.cost) + '</b> total</span>');
      } else if (e && t) {
        stats.push('<span class="bg-cost-chip" title="' + esc('Estimated cost of one ' + t.label + ' run: '
          + kfmt(e.input) + ' in · ' + kfmt(e.out) + ' out') + '">≈ <b>' + usd(e.cost) + '</b> / run</span>');
      }
      const title = batch ? (m.name || m.id).replace(/\s*\(batch\)$/i, '') : (m.name || m.id);
      return '<button type="button" role="option" class="bg-opt" data-id="' + esc(m.id) + '" aria-selected="'
        + (model && model.id === m.id ? 'true' : 'false') + '"'
        + (batch ? ' title="Batch variant: half price, runs asynchronously and can take up to 24 hours."' : '')
        + (m.deployed === false ? ' title="Offered by the Azure resource but not deployed yet."' : '') + '>'
        + '<span class="bg-opt-title">' + esc(title) + (batch ? '<span class="bg-tag">Batch</span>' : '')
        + (has && has.done ? '<span class="bg-tag bg-done" title="Of the tests and reasoning levels picked now">'
          + (has.done === has.picked ? 'Done' : has.done + '/' + has.picked + ' done') + '</span>' : '')
        + (m.free === true ? '<span class="bg-tag bg-free">Free</span>' : '')
        + (m.upstream === AGENT ? '<span class="bg-tag">Agent</span>' : '')
        + (m.experimental ? '<span class="bg-tag">Experimental</span>' : '')
        + (m.agentReady === false ? '<span class="bg-tag bg-undeployed">Sign in first</span>' : '')
        + (m.deployed === false ? '<span class="bg-tag bg-undeployed">Not deployed</span>' : '') + '</span>'
        + '<span class="bg-model-id">' + esc(m.id) + '</span>'
        + (stats.length ? '<span class="bg-model-stats">' + stats.join('') + '</span>' : '') + '</button>';
    }).join('');
  }

  const MODEL_PLACEHOLDER = { azure: 'deployment-name', ollama: 'model:tag', kado: 'kado',
    zai: 'glm-4.7-flash', cloudflare: '@cf/vendor/model-name', cohere: 'command-a-03-2025',
    groq: 'llama-3.3-70b-versatile', commandcode: 'deepseek/deepseek-v4.1-flash',
    openai: 'gpt-5-mini', google: 'gemini-flash-latest',
    mistral: 'mistral-small-latest', agent: 'opencode:opencode/big-pickle' };
  function pickKey(u) {
    if (key === u) return;
    key = u;
    radio(keysBox, u);
    if (baseModel) dropOldName('');
    model = null;
    modelId.value = '';
    modelId.placeholder = MODEL_PLACEHOLDER[u] || 'vendor/model-name';
    search.value = '';
    syncEffortUi();
    renderAgentPanel();
    renderModels();
    if (multi) renderEfforts();
    autofill();
  }
  // A name typed or filled in for one model doesn't go with another: left in
  // place it would say which tests the old one has. The coverage grid's name
  // stays for the first model picked when the grid's own isn't listed.
  function dropOldName(id) {
    if (replace || id === modelId.value.trim()) return;
    if (baseName && !baseModel) { baseModel = id; return; }
    baseName = baseModel = '';
    nameEdited = vendorEdited = false;
  }
  function pickModel(id) {
    dropOldName(id);
    model = modelsFor(key).find((m) => m.id === id) || null;
    modelId.value = id;
    modelsBox.querySelectorAll('[role=option]').forEach((b) =>
      b.setAttribute('aria-selected', b.dataset.id === id ? 'true' : 'false'));
    if (key === AGENT) syncEffortUi();
    if (multi) renderEfforts();
    autofill();
  }
  function pickTest(k) {
    kind = k;
    radio(testsBox, k);
    const t = state.tests.find((x) => x.kind === k);
    prompt.value = t ? t.prompt : '';
    prompt.readOnly = !!t?.scored;
    $('bgPromptEdits').hidden = prompt.readOnly;
    promptNote.textContent = t
      ? '· ' + (t.scored ? 'fixed scoring task for ' : 'default for ') + t.label + (t.lot ? ' · design lot dealt per run' : '')
      : '';
    renderModels();
    autofill();
  }

  // An agent run is named after the model and the harness that drove it:
  // "big-pickle (OpenCode)", plus a single run's reasoning level. The
  // roster's Agent tag says the rest.
  function agentRunName(id) {
    const at = id.indexOf(':');
    const h = (state && state.agentRunner && state.agentRunner.harnesses || []).find((x) => x.id === (at < 0 ? id : id.slice(0, at)));
    if (!h) return '';
    const m = at < 0 ? h.defaultModel : id.slice(at + 1);
    const name = m ? h.freebuff?.models?.[m]?.name || m.split('/').pop() : 'Default';
    return name + ' (' + h.name + ')';
  }
  function plainName(base) {
    const colon = base.indexOf(': ');
    if (colon > 0 && colon < 30) base = base.slice(colon + 2).trim();
    return base.replace(/\s*\(batch\)$/i, '').replace(/:batch$/, '');
  }
  // The name a run of [m] is entered under, before its reasoning level.
  function cardName(m) { return m.upstream === AGENT ? agentRunName(m.id) : plainName(m.name || m.id.split('/').pop()); }
  function entryName() {
    const id = modelId.value.trim();
    const base = baseName ? plainName(baseName) : key === AGENT ? agentRunName(id)
      : plainName(model && model.name ? model.name : id.split('/').pop());
    if (!base) return '';
    // A multi-test's runs each add their own effort to this base name.
    const e = !multi && ENTRY_EFFORT[effort.value];
    return (e ? base + ' (' + e + ')' : base).slice(0, 80);
  }
  // Ollama names models by family (qwen3-coder:480b); benchmarkVendorFor
  // on the server keeps the same table.
  const OLLAMA_FAMILIES = [['gpt-oss', 'openai'], ['qwen', 'qwen'], ['deepseek', 'deepseek'],
    ['kimi', 'moonshotai'], ['glm', 'z-ai'], ['minimax', 'minimax'], ['gemma', 'google'],
    ['gemini', 'google'], ['llama', 'meta-llama'], ['mistral', 'mistralai'], ['ministral', 'mistralai'],
    ['devstral', 'mistralai'], ['magistral', 'mistralai'], ['phi', 'microsoft'],
    ['cogito', 'deepcogito'], ['nemotron', 'nvidia'], ['cohere-', 'cohere'],
    ['command-', 'cohere']];
  function ollamaVendor(id) {
    const f = OLLAMA_FAMILIES.find(([p]) => id.toLowerCase().startsWith(p));
    return f ? f[1] : '';
  }
  // Azure deployments: the picked list entry's name carries the model
  // behind the deployment, "name (model)"; a typed one only its own name.
  function azureVendor(id) {
    const m = allModels.find((x) => x.upstream === 'azure' && x.id === id);
    const inner = m && m.name ? (m.name.match(/\(([^)]+)\)$/) || [])[1] || id : id;
    if (/^(gpt-|o\d|chatgpt-)/i.test(inner)) return 'openai';
    if (/^grok/i.test(inner)) return 'x-ai';
    return ollamaVendor(inner);
  }
  // Cloudflare, Groq, Hugging Face and NVIDIA ids lead with the publisher
  // in its own spelling (@cf/meta/…, deepseek-ai/…); benchmarkVendorFor on
  // the server keeps the same table. An id without one goes by family.
  const ORG_ALIASES = { 'meta': 'meta-llama', 'deepseek-ai': 'deepseek', 'zai-org': 'z-ai',
    'thudm': 'z-ai', 'zhipuai': 'z-ai', 'minimaxai': 'minimax', 'mistral': 'mistralai',
    'moonshot': 'moonshotai', 'ibm-granite': 'ibm', 'cohereforai': 'cohere',
    'coherelabs': 'cohere', 'tencent-hunyuan': 'tencent', 'xai': 'x-ai' };
  function orgVendor(id) {
    const s = id.toLowerCase().replace(/^@(cf|hf)\//, ''), i = s.indexOf('/');
    const org = i > 0 ? ORG_ALIASES[s.slice(0, i)] || s.slice(0, i) : '';
    if (org && [...vendor.options].some((o) => o.value === org)) return org;
    return ollamaVendor(s.slice(s.lastIndexOf('/') + 1));
  }
  const HOSTED = new Set(['cloudflare', 'groq', 'huggingface', 'nvidia']);
  // Command Code names most models vendor/model like the hosted keys, but
  // its own and the big labs' models go bare (gpt-5.5, claude-…, grok-…).
  function commandCodeVendor(id) {
    const s = id.toLowerCase();
    if (!s.includes('/')) {
      if (/^(gpt-|o\d|chatgpt-)/.test(s)) return 'openai';
      if (s.startsWith('claude')) return 'anthropic';
      if (s.startsWith('grok')) return 'x-ai';
    }
    return orgVendor(id);
  }
  function entryVendor() {
    const id = modelId.value.trim();
    const author = key === 'google' ? 'google' : key === 'mistral' ? 'mistralai'
      : key === 'openai' ? 'openai' : key === 'ollama' ? ollamaVendor(id)
      : key === 'azure' ? azureVendor(id)
      : key === 'kado' ? 'deepseek' : key === 'zai' ? 'z-ai' : key === 'cohere' ? 'cohere'
      : key === 'commandcode' ? commandCodeVendor(id)
      : HOSTED.has(key) ? orgVendor(id)
      : id.includes('/') ? id.slice(0, id.indexOf('/')) : '';
    const v = author === 'tencent' ? 'hy4' : author === 'poolside' ? 'laguna' : author;
    return [...vendor.options].some((o) => o.value === v) ? v : '';
  }
  function autofill() {
    if (replace) nameBox.value = replace.name;
    else if (!nameEdited) nameBox.value = entryName();
    if (!vendorEdited && !replace) vendor.value = entryVendor();
    if (!maxEdited) {
      const def = state ? state.defaultMaxTokens : 64000;
      const prov = pickedProvider();
      maxTokens.value = Math.min(def, model && model.maxOutput || def, prov && prov.maxOutput || def);
    }
    renderModelNote();
    loadProviders();
    preview();
  }
  // An Azure catalogue model the resource hasn't deployed: a run on it
  // fails until it is, but the deployment list can be incomplete, so
  // starting one stays allowed.
  function renderModelNote() {
    const note = $('bgModelNote');
    const undeployed = key === 'azure' && model && model.deployed === false;
    note.hidden = !undeployed;
    note.textContent = undeployed
      ? '“' + model.id + '” isn\'t deployed on this Azure resource yet. Deploy it in the Foundry portal first '
        + '(Models → Deploy, deployment name “' + model.id + '”). A trial subscription may have no quota for it.'
      : '';
  }
  function preview() {
    syncStart();
    renderCost();
    const n = nameBox.value.trim();
    const by = !replace && vendor.value ? 'by ' + vendor.options[vendor.selectedIndex].text : '';
    if (multi) {
      const count = multiCount();
      const skipped = multiTests().length * effortsInOrder().length - count;
      const names = effortsInOrder().map((x) => ENTRY_EFFORT[x] ? n + ' (' + ENTRY_EFFORT[x] + ')' : n)
        .filter((x, i, all) => x && all.indexOf(x) === i);
      $('bgPreviewLabel').textContent = 'Queues';
      $('bgPreviewName').textContent = count + ' run' + (count === 1 ? '' : 's');
      $('bgPreviewVendor').textContent = [names.length ? 'as ' + names.join(', ') : '', by,
        skipped ? skipped + ' already tested, skipped' : '',
        count > 1 ? 'one at a time, the rest wait in the queue' : ''].filter(Boolean).join(' · ');
      $('bgPreviewId').textContent = '';
    } else {
      $('bgPreviewName').textContent = n || '—';
      $('bgPreviewVendor').textContent = by;
      const e = ENTRY_EFFORT[effort.value] ? effort.value : '';
      const s = slug(n);
      $('bgPreviewLabel').textContent = replace ? 'Rewrites the test of' : 'New entry';
      $('bgPreviewId').textContent = replace ? replace.id
        : kind && s ? [kind, s, e].filter(Boolean).join('_') : '';
    }
    markTested();
    $('bgStep1').closest('.bg-step').classList.toggle('is-done', !!key);
    $('bgStep2').closest('.bg-step').classList.toggle('is-done', !!modelId.value.trim() && (!multi || effortsInOrder().length > 0));
    $('bgStep3').closest('.bg-step').classList.toggle('is-done', multi ? multiTests().length > 0 : !!kind);
    $('bgStep4').closest('.bg-step').classList.toggle('is-done', !!n);
  }

  radioKeys(keysBox, pickKey);
  radioKeys(testsBox, pickTest);
  radioKeys(providersBox, pickProvider);
  radioKeys(runModeBox, setMulti);
  testsBox.addEventListener('click', (e) => {
    const b = e.target.closest('[role=checkbox]');
    if (b && !b.disabled) toggle(pickedKinds, b.dataset.value, b);
  });
  effortsBox.addEventListener('click', (e) => {
    const b = e.target.closest('[role=checkbox]');
    if (b) toggle(pickedEfforts, b.dataset.value, b);
  });
  $('bgTestTools').addEventListener('click', (e) => {
    const b = e.target.closest('[data-tests]');
    if (!b || !state) return;
    pickedKinds.clear();
    // With skipping on, "all" means every test still missing one of the
    // picked levels for this model.
    const keys = skipTested.checked ? testedKeys() : null;
    const effs = effortsInOrder();
    if (b.dataset.tests === 'all') state.tests.forEach((t) => {
      if (!cantRun(t) && (!keys || !effs.length || effs.some((eff) => !isTested(keys, t.kind, eff)))) pickedKinds.add(t.kind);
    });
    renderTests();
    renderModels();
    autofill();
  });
  modelsBox.addEventListener('click', (e) => {
    const b = e.target.closest('[role=option]');
    if (b) pickModel(b.dataset.id);
  });
  harnessFilter.addEventListener('change', () => {
    const selected = harnessFilter.value;
    const id = modelId.value.trim();
    if (selected && id && id.split(':', 1)[0] !== selected) pickModel('');
    renderAgentPanel();
    syncEffortUi();
    if (multi) renderEfforts();
    renderModels();
  });
  search.addEventListener('input', renderModels);
  showPaid.addEventListener('change', renderModels);
  effort.addEventListener('change', () => { renderModels(); autofill(); });
  $('bgBatchId').addEventListener('input', syncStart);
  modelId.addEventListener('input', () => {
    const id = modelId.value.trim();
    if (baseModel && id !== baseModel) baseName = baseModel = '';
    model = modelsFor(key).find((m) => m.id === id) || null;
    modelsBox.querySelectorAll('[role=option]').forEach((b) =>
      b.setAttribute('aria-selected', model && b.dataset.id === id ? 'true' : 'false'));
    if (key === AGENT) syncEffortUi();
    if (multi) renderEfforts();
    autofill();
  });
  skipTested.addEventListener('change', () => { renderModels(); autofill(); });
  nameBox.addEventListener('input', () => { nameEdited = nameBox.value.trim() !== ''; preview(); });
  vendor.addEventListener('change', () => { vendorEdited = true; preview(); });
  maxTokens.addEventListener('input', () => { maxEdited = true; renderCost(); renderModels(); renderProviders(); });
  prompt.addEventListener('input', () => { renderCost(); renderProviders(); });
  $('bgPromptReset').addEventListener('click', () => { if (kind) pickTest(kind); });
  dlg.addEventListener('click', (e) => {
    if (e.target.closest('[data-close]') || e.target === dlg) dlg.close();
  });

  // Regenerating keeps the entry's name and company, so those fields are
  // locked; the model list is pre-searched for the entry's name and the
  // effort read from its "(High)"-style suffix, as a starting guess.
  // [pre] comes from the coverage grid's empty cells: { kind, model,
  // effort, effortLabel, vendor }. It picks that test, the reasoning level,
  // and the listed model of the same name on whichever key has it.
  function openDialog(rep, pre) {
    replace = rep || null;
    pre = !replace && pre ? pre : null;
    baseName = pre && pre.model ? pre.model : '';
    baseModel = '';
    if ((replace || pre) && window.lumaBenchmarkMode) window.lumaBenchmarkMode('scene');
    // Regenerating rewrites one existing test, so it is always a single run.
    $('bgRunModeField').hidden = !!replace;
    if ((replace || pre) && multi) setMulti(false);
    if (pre) {
      nameEdited = false;
      vendorEdited = !!pre.vendor && [...vendor.options].some((o) => o.value === pre.vendor);
      if (vendorEdited) vendor.value = pre.vendor;
    }
    nameBox.readOnly = !!replace;
    vendor.disabled = !!replace;
    if (replace) {
      const m = /\(([A-Za-z]+)\)\s*$/.exec(replace.name);
      const guess = m && m[1].toLowerCase();
      if (guess && [...effort.options].some((o) => o.value === guess)) effort.value = guess;
      search.value = replace.name.replace(/\([^)]*\)/g, ' ').replace(/\s+/g, ' ').trim();
    }
    status.textContent = '';
    start.disabled = false;
    dlg.showModal();
    fetch('/admin/benchmarks/generate', { credentials: 'same-origin' }).then(json).then((s) => {
      if (!s.tests) throw new Error(s.message || 'Could not load the keys and tests.');
      state = s;
      syncAgentModels(s);
      showRuns(s.jobs);
      syncEffortUi();
      renderKeys();
      renderTests();
      const usable = s.keys.filter((k) => k.configured);
      if (!usable.some((k) => k.upstream === key)) key = '';
      if (!key && usable.length) pickKey(usable[0].upstream);
      else {
        renderAgentPanel();
        renderModels();
      }
      if (!usable.length) {
        status.textContent = 'The server has no AI keys set. Add one to its environment first.';
        start.disabled = true;
      } else if (!s.github) {
        status.textContent = 'GitHub is not set up, so the scene only goes live on this server.';
      }
      if (replace) {
        if (!s.tests.some((t) => t.kind === replace.kind)) {
          status.textContent = replace.id + ' is not a test a model can write as a page.';
          start.disabled = true;
          return;
        }
        pickTest(replace.kind);
        renderModels();
        if (!status.textContent) status.textContent = 'Pick the model that should write ' + replace.name + '’s test again. The current page is backed up first.';
      } else if (pre) {
        applyPrefill(pre, s);
      } else if (!kind || !s.tests.some((t) => t.kind === kind)) pickTest(s.tests[0].kind);
      if (multi) setMulti(true);
      search.focus();
    }).catch((e) => { status.textContent = e.message || 'Could not load the keys and tests.'; });
  }
  function applyPrefill(pre, s) {
    const notes = [];
    const eff = pre.effort || '';
    const has = (v) => [...effort.options].some((o) => o.value === v);
    if (has(eff)) effort.value = eff;
    else {
      const top = [...effort.options].map((o) => o.value).filter(Boolean).pop() || '';
      effort.value = top;
      notes.push((pre.effortLabel || eff) + ' isn’t a reasoning level the server can ask for, so this runs at '
        + (EFFORT_LABEL[top] || top || 'the model’s default') + ' and is named after it.');
    }
    if (s.tests.some((t) => t.kind === pre.kind)) pickTest(pre.kind);
    else {
      if (!kind || !s.tests.some((t) => t.kind === kind)) pickTest(s.tests[0].kind);
      notes.push('That test can’t be written by a model here. Upload it by hand instead.');
    }
    const m = findModel(pre.model, pre.vendor);
    if (m) pickKey(m.upstream);
    if (m?.harnessId && harnessFilter.value && m.harnessId !== harnessFilter.value) {
      harnessFilter.value = m.harnessId;
      renderAgentPanel();
    }
    if (m && m.free === false) showPaid.checked = true;
    search.value = pre.model || '';
    renderModels();
    if (m) pickModel(m.id);
    else {
      autofill();
      notes.push('No model on the server’s keys is called ' + pre.model + '. Pick it from the list, or type its ID.');
    }
    if (notes.length) status.textContent = notes.join(' ');
  }
  openBtn.addEventListener('click', () => openDialog(null));
  window.lumaRegenerate = (rep) => openDialog(rep);
  window.lumaBgAdd = (pre) => openDialog(null, pre);

  $('bgForm').addEventListener('submit', (e) => {
    e.preventDefault();
    const id = modelId.value.trim();
    if (!key) { status.textContent = 'Pick an API key.'; return; }
    if (!id) { status.textContent = 'Pick a model.'; search.focus(); return; }
    if (multi) {
      const kinds = multiTests().map((x) => x.kind);
      if (!effortsInOrder().length) { status.textContent = 'Pick at least one reasoning level.'; return; }
      if (!kinds.length) { status.textContent = 'Pick at least one test.'; return; }
      if (!nameBox.value.trim()) { status.textContent = 'Give the entries a name.'; nameBox.focus(); return; }
      if (!multiCount()) { status.textContent = 'Every picked test already has a run for ' + nameBox.value.trim() + ' at those levels.'; return; }
      start.disabled = true;
      status.textContent = 'Queueing…';
      post('/admin/benchmarks/generate', {
        multi: true, upstream: key, model: id, efforts: effortsInOrder(), kinds: kinds,
        name: nameBox.value.trim(), vendor: vendor.value,
        maxTokens: Number(maxTokens.value) || undefined,
        provider: pickedProvider() ? provTag : '',
        skipTested: !!skipTested.checked,
      }).then((j) => {
        start.disabled = false;
        if (!j.count) { status.textContent = j.message || 'Could not queue the runs.'; return; }
        nameEdited = vendorEdited = maxEdited = false;
        dlg.close();
        poll();
      }).catch(() => { start.disabled = false; status.textContent = 'Could not queue the runs (network error).'; });
      return;
    }
    if (!kind) { status.textContent = 'Pick a test.'; return; }
    if (cantRun(state.tests.find((x) => x.kind === kind))) {
      status.textContent = 'This test calls luma’s tools while it runs: it can’t run as a batch.';
      return;
    }
    if (!nameBox.value.trim()) { status.textContent = 'Give the entry a name.'; nameBox.focus(); return; }
    const t = state.tests.find((x) => x.kind === kind);
    start.disabled = true;
    status.textContent = 'Starting…';
    post('/admin/benchmarks/generate', {
      upstream: key, model: id, effort: effort.value, kind: kind,
      name: nameBox.value.trim(), vendor: vendor.value,
      maxTokens: Number(maxTokens.value) || undefined,
      batchId: isBatch(id) ? $('bgBatchId').value.trim() : '',
      provider: pickedProvider() ? provTag : '',
      prompt: t && prompt.value === t.prompt ? '' : prompt.value,
      replaceId: replace ? replace.id : '',
    }).then((j) => {
      start.disabled = false;
      if (!j.id) { status.textContent = j.message || 'Could not start the run.'; return; }
      nameEdited = vendorEdited = maxEdited = false;
      replace = null;
      $('bgBatchId').value = '';
      dlg.close();
      poll();
    }).catch(() => { start.disabled = false; status.textContent = 'Could not start the run (network error).'; });
  });

  const PHASE = { connecting: 'Connecting', thinking: 'Thinking', writing: 'Writing', saving: 'Saving', building: 'Building in Blender', document: 'Building the file', tools: 'Using tools', resuming: 'Picking up where it stopped', finals: 'Building the final files', compacting: 'Preparing compact retry', fixing: 'Sending its error back', summarizing: 'Summarizing its thinking',
    retrying: 'Upstream failed, retrying', rate_limited: 'Rate limited, waiting to retry',
    pacing: 'Waiting for the per-minute quota',
    submitting: 'Submitting', queued: 'Queued', generating: 'In batch',
    agent_queued: 'Waiting in the agent runner', agent_preparing: 'Agent starting',
    agent_working: 'Agent working', agent_collecting: 'Collecting the page' };
  function showRuns(jobs) {
    jobs = jobs || [];
    for (const id of [...dismissed]) if (!jobs.some((j) => j.id === id)) dismissed.delete(id);
    if (pressing) { deferredJobs = jobs; return jobs.some((j) => j.status === 'running'); }
    return renderRuns(jobs);
  }
  function releasePress() {
    if (!pressing) return;
    pressing = false;
    if (!deferredJobs) return;
    const jobs = deferredJobs;
    deferredJobs = null;
    setTimeout(() => { if (!pressing) renderRuns(jobs); }, 0);
  }
  runsBox.addEventListener('pointerdown', (e) => { if (e.target.closest('button, a')) pressing = true; });
  window.addEventListener('pointerup', releasePress);
  window.addEventListener('pointercancel', releasePress);
  // Longitude runs that stopped early, also from before a restart. The ones
  // with a card above have their button there.
  function unfinishedHtml() {
    const list = unfinished.filter((u) => !lastJobs.some((j) => j.id === u.id));
    if (!list.length) return '';
    return '<div class="bg-queue"><span><b>' + list.length + '</b> unfinished Longitude run' + (list.length === 1 ? '' : 's') + ' · resume goes on from where it stopped</span></div>'
      + list.map((u) => {
        const off = busy.has(u.id) ? ' disabled' : '';
        const made = (u.files || []).length;
        const bits = [u.why, made ? made + (made === 1 ? ' file started' : ' files started') : '', u.calls ? u.calls + ' calls made' : '',
          u.savedAtMs ? elapsed(Math.max(0, Date.now() - u.savedAtMs)) + ' ago' : ''].filter(Boolean);
        return '<div class="bg-run is-stopped" data-id="' + esc(u.id) + '">'
          + '<div><div class="bg-run-name">' + esc(u.name) + ' <span class="badge">' + esc(u.kindLabel) + '</span><span class="badge warn">Unfinished</span></div>'
          + '<div class="bg-run-meta">' + esc(u.upstreamLabel) + ' · <code>' + esc(u.model) + '</code>'
          + (u.effort ? ' · ' + esc(EFFORT_LABEL[u.effort] || u.effort) + ' reasoning' : '') + ' → <code>' + esc(u.sceneId) + '</code></div></div>'
          + '<div class="bg-run-actions"><button type="button" class="btn btn-primary btn-sm" data-act="resume"' + off + '>Resume</button>'
          + '<button type="button" class="btn btn-ghost btn-sm" data-act="discard"' + off + '>Discard</button></div>'
          + '<div class="bg-run-line">' + esc(bits.join(' · ')) + '</div></div>';
      }).join('');
  }
  function renderRuns(jobs) {
    const visible = (jobs || []).filter((j) => !dismissed.has(j.id));
    const runningNow = (j) => j.status === 'running' && !j.waiting;
    lastJobs = visible.filter(runningNow).concat(visible.filter((j) => !runningNow(j)));
    const queued = lastJobs.filter((j) => j.waiting && !j.batchId).length;
    const going = lastJobs.filter((j) => j.status === 'running' && !j.waiting).length;
    const head = queued ? '<div class="bg-queue"><span><b>' + going + '</b> running · <b>' + queued + '</b> queued'
      + ' · one worker per model</span><button type="button" class="btn btn-ghost btn-sm" data-queue="cancel">Cancel queued</button></div>' : '';
    runsBox.innerHTML = head + lastJobs.map((j) => {
      const running = j.status === 'running';
      const took = elapsed((j.finishedAtMs || Date.now()) - j.startedAtMs);
      const badge = running ? '<span class="badge warn">' + esc(PHASE[j.phase] || 'Running') + '</span>'
        : j.resultStatus === 'SUPERSEDED' ? '<span class="badge">Superseded</span>'
        : j.resultStatus === 'INCOMPLETE' ? '<span class="badge warn">INCOMPLETE</span>'
        : j.status === 'done' ? '<span class="badge ok">PASS</span>'
        : j.status === 'stopped' ? '<span class="badge">Stopped</span>'
        : '<span class="badge ' + (j.resultStatus === 'TRUNCATED' ? 'warn' : 'err') + '">'
          + esc(j.resultStatus || 'MODEL_ERROR') + '</span>';
      const bits = [];
      if (j.chars) bits.push('Generated: ' + kfmt(j.chars) + ' chars');
      else if (j.reasoningChars) bits.push(kfmt(j.reasoningChars) + ' characters of reasoning');
      if (j.tokens) bits.push('Tokens: ' + kfmt(Math.max(0, (j.inputTokens || 0) - (j.cachedTokens || 0))) + ' input / ' + kfmt(j.outputTokens || 0) + ' output / ' + kfmt(j.cachedTokens || 0) + ' cache');
      const jp = j.providerOutput != null ? { input: j.providerInput || 0, output: j.providerOutput }
        : priceOf(allModels.find((m) => m.upstream === j.upstream && m.id === j.model));
      if (j.tokens && jp) {
        const out = Math.min(j.outputTokens || 0, j.tokens);
        bits.push('Cost ≈ ' + usd(((j.tokens - out) * jp.input + out * jp.output) / 1e6));
      }
      if (j.autoCompact) bits.push('Automatic compact retry: ' + j.compactAttempt + ' / ' + (j.compactAttemptLimit || 2)
        + (j.keptChars ? ' (kept ' + kfmt(j.keptChars) + ' chars written)' : ''));
      if (j.buildFixes) bits.push('Script fixes: ' + j.buildFixes + ' / ' + (j.buildFixLimit || 2));
      if (j.filterRetries) bits.push('Content filter retries: ' + j.filterRetries + ' / ' + (j.filterRetryLimit || 2));
      if (j.thoughtSummaries) bits.push('Thinking summarized: ' + j.thoughtSummaries + '×');
      if (j.upstreamRetries) bits.push('Upstream retries: ' + j.upstreamRetries + (j.tools ? '' : ' / ' + (j.upstreamRetryLimit || 2)));
      if (running && j.retryAtMs) bits.push((j.phase === 'pacing' ? 'Next request in ' : 'Retry in ') + elapsed(Math.max(0, j.retryAtMs - Date.now())));
      if (!j.agent) bits.push('Output cap: ' + (j.outputCapSent === false ? (j.autoCompact ? 'none (model maximum)' : 'provider default (requested ' + kfmt(j.maxTokens) + ')') : kfmt(j.maxTokens))
        + (j.continuations ? ' (continuations: ' + kfmt(j.continuationCap || 0) + ')' : ''));
      if (j.continuations) bits.push('Continuations: ' + j.continuations + ' / ' + (j.continuationLimit || 5));
      if (j.batch && running) bits.push('OpenRouter batch ' + (j.batchStatus || 'not submitted yet').replace(/_/g, ' '));
      bits.push(took);
      let pub = '';
      if (j.status === 'done' && j.resultStatus !== 'SUPERSEDED') {
        pub = j.github === 'asset' ? ' · in the app under AI Tools, Assets'
          : j.github === 'committed' ? ' · committed to GitHub'
          : j.github === 'failed' ? ' · GitHub commit failed: ' + (j.githubError || '')
          : ' · not pushed (no GitHub token)';
        if (j.render === 'started') pub += ' · banner rendering';
        else if (j.render === 'queued') pub += ' · banner queued';
      }
      const actions = [];
      const off = busy.has(j.id) ? ' disabled' : '';
      if (running) actions.push('<button type="button" class="btn btn-ghost btn-sm" data-act="stop" title="Shift+click to stop without confirmation"' + (j.batchId ? ' data-batch="1"' : '') + off + '>Stop</button>');
      if (j.commitUrl) actions.push('<a class="btn btn-ghost btn-sm" href="' + esc(j.commitUrl) + '" target="_blank" rel="noopener">Commit</a>');
      if (j.hasOutput) actions.push('<a class="btn btn-ghost btn-sm" href="/admin/benchmarks/generate/' + encodeURIComponent(j.id) + '/output" target="_blank" rel="noopener">Reply</a>');
      if (j.hasResult) actions.push('<a class="btn btn-ghost btn-sm" href="/admin/benchmarks/generate/' + encodeURIComponent(j.id) + '/result" target="_blank" rel="noopener">Raw result</a>');
      if (j.batch && j.batchId && (j.status === 'failed' || j.status === 'stopped')) {
        actions.push('<button type="button" class="btn btn-ghost btn-sm" data-act="recheck" title="The batch may still be running at OpenRouter: wait for it again"' + off + '>Check again</button>');
      }
      if (!running && j.resumable) actions.push('<button type="button" class="btn btn-primary btn-sm" data-act="resume"' + off + '>Resume</button>');
      if (!running) actions.push('<button type="button" class="btn btn-ghost btn-sm" data-act="dismiss" aria-label="Dismiss this run"' + off + '>Dismiss</button>');
      return '<div class="bg-run is-' + esc(j.resultStatus === 'TRUNCATED' ? 'truncated' : j.status) + '" data-id="' + esc(j.id) + '">'
        + '<div><div class="bg-run-name">' + esc(j.name) + ' <span class="badge">' + esc(j.kindLabel) + '</span>'
        + (j.batch ? '<span class="badge">Batch</span>' : '')
        + (j.resumed ? '<span class="badge">Resumed</span>' : j.partTwoOnly ? '<span class="badge" title="Part one is kept from the earlier result">Part two only</span>' : j.replaces ? '<span class="badge">Regenerate</span>' : '') + badge + '</div>'
        + '<div class="bg-run-meta">' + esc(j.upstreamLabel) + ' · <code>' + esc(j.model) + '</code>'
        + (j.effort ? ' · ' + esc(EFFORT_LABEL[j.effort] || j.effort) + ' reasoning' : '')
        + (j.retryEffort ? ' (retried at ' + esc(EFFORT_LABEL[j.retryEffort] || j.retryEffort) + ': it thought its whole budget away)' : '')
        + (j.providerName ? ' · via ' + esc(j.providerName) : '')
        + ' → <code>' + esc(j.sceneId) + '</code></div></div>'
        + '<div class="bg-run-actions">' + actions.join('') + '</div>'
        + (running ? '<div class="bg-bar" role="progressbar" aria-label="' + esc(j.name) + ' is running"></div>' : '')
        + '<div class="bg-run-line">' + esc(bits.join(' · ') + pub) + '</div>'
        + (j.resultReason ? '<div class="bg-run-line">Reason: ' + esc(j.resultReason) + '</div>' : '')
        + (running && j.retryReason ? '<div class="bg-run-line">Last upstream failure: ' + esc(j.retryReason) + '</div>' : '')
        + (!running && j.status !== 'done' && j.retryReasons && j.retryReasons.length ? '<div class="bg-run-line">Before restarting: ' + esc(j.retryReasons.join(' · ')) + '</div>' : '')
        + (j.validation ? '<div class="bg-run-line">Validation: ' + esc(j.validation) + '</div>' : '')
        + (!running ? '<div class="bg-run-line">Finish reason: ' + esc(j.finishReason || 'Unknown')
          + (j.nativeFinishReason ? ' · Provider finish reason: ' + esc(j.nativeFinishReason) : '') + '</div>' : '')
        + (j.error ? '<div class="bg-run-err">' + esc(j.error) + '</div>' : '')
        + (j.agent && j.agentLog ? '<details class="bg-agent-log"' + (running ? ' open' : '') + '><summary>Agent output</summary><pre>'
          + esc(j.agentLog) + '</pre></details>' : '')
        + '</div>';
    }).join('') + unfinishedHtml();
    return (jobs || []).some((j) => j.status === 'running');
  }
  runsBox.addEventListener('click', (e) => {
    const q = e.target.closest('button[data-queue]');
    if (q) {
      const n = lastJobs.filter((j) => j.waiting && !j.batchId).length;
      if (!n || !confirm('Cancel the ' + n + ' queued run' + (n === 1 ? '' : 's') + '? Runs already going carry on.')) return;
      q.disabled = true;
      post('/admin/benchmarks/generate/cancel-queued').then(poll, poll);
      return;
    }
    const b = e.target.closest('button[data-act]');
    if (!b) return;
    const card = b.closest('.bg-run');
    const id = card.dataset.id;
    const act = b.dataset.act;
    const url = '/admin/benchmarks/generate/' + (act === 'resume' || act === 'discard' ? 'unfinished/' : '') + encodeURIComponent(id) + '/' + act;
    if (act === 'discard' && !confirm('Discard this run? It can only be started over after that.')) return;
    if (act === 'resume') {
      b.disabled = true;
      busy.add(id);
      post(url).then((r) => {
        busy.delete(id);
        if (!r || !r.id) alert((r && r.message) || 'Could not resume the run.');
        poll();
      }, () => { busy.delete(id); alert('Could not resume the run (network error).'); poll(); });
      return;
    }
    if (act === 'dismiss') {
      dismissed.add(id);
      lastJobs = lastJobs.filter((j) => j.id !== id);
      card.remove();
      const undo = () => { dismissed.delete(id); poll(); };
      post(url).then((r) => { if (r && r.ok) poll(); else undo(); }, undo);
      return;
    }
    if (act === 'stop' && !e.shiftKey && !confirm(b.dataset.batch
      ? 'Stop waiting for this batch? OpenRouter can\'t cancel a submitted batch, so it still runs and is billed; luma just won\'t add its scene.'
      : 'Stop this run? What the model wrote so far is kept as its reply, but no entry is added.'
        + (lastJobs.some((j) => j.id === id && j.tools && !j.agent) ? ' It can be resumed later.' : ''))) return;
    b.disabled = true;
    busy.add(id);
    const done = () => { busy.delete(id); poll(); };
    post(url).then(done, done);
  });
  function poll() {
    clearTimeout(timer);
    fetch('/admin/benchmarks/generate', { credentials: 'same-origin' }).then(json).then((s) => {
      // An error page (a timeout, a deploy) is not the end of the runs.
      if (!s.jobs) { if (!s.signedOut) timer = setTimeout(poll, 8000); return; }
      unfinished = s.unfinished || [];
      const again = showRuns(s.jobs);
      if (state && s.tested) {
        const before = testedSeen;
        state.tested = s.tested;
        testedSeen = [...testedKeys()].sort().join('\n');
        if (dlg.open && key && before !== testedSeen) { renderModels(); preview(); }
      }
      if (again) timer = setTimeout(poll, 2000);
    }).catch(() => { timer = setTimeout(poll, 8000); });
  }
  window.lumaBgPoll = poll;
  poll();
})();
''';
