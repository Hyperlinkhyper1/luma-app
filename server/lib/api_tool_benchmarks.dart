part of 'api.dart';

/// The tool-calling tests on the server's side: the model's and ScaleDown's
/// requests, and storing the replay. What the tools do and how the run goes
/// is in `tool_benchmarks.dart`.
extension ToolBenchmarkApi on Api {
  static const _limit = Duration(hours: 4);
  static const _idle = Duration(minutes: 10);

  Uri? get _filmEndpoint {
    final url = (previewRenders.rendererUrl ??
            Platform.environment['LUMA_RENDERER_URL'] ??
            '')
        .trim();
    return url.isEmpty ? null : Uri.parse(url).resolve('/film');
  }

  /// Why a tool test can't run now with this key and model, or null.
  Future<String?> _toolBenchmarkRefusal(Iterable<String> kinds,
      {required bool agent, required bool batch}) async {
    if (agent || batch) {
      return 'The Longitude tests call luma\'s tools while they run, so they '
          'need a normal model: no agent harness and no :batch model.';
    }
    final documents = aiBenchmarks.documents;
    if (documents == null) {
      return 'The document runner isn\'t set up (LUMA_DOCUMENT_JOBS_DIR).';
    }
    if (await documents.refusal() case final refusal?) return refusal;
    if (_filmEndpoint == null) {
      return 'The film and PNG maps need the isolated renderer (LUMA_RENDERER_URL).';
    }
    if (await _blenderProblem() case final refusal?) return refusal;
    if (kinds.any((k) => toolBenchmarks[k]?.scaleDown ?? false) &&
        !config.benchmarkAiUpstreams.contains(AiUpstream.openrouter)) {
      return 'ScaleDown\'s models run on OpenRouter, and the server has no '
          'OpenRouter key.';
    }
    return null;
  }

  Future<void> _runToolBenchmark(
      BenchmarkGenJob job, ContinuedStreamAccumulator acc) async {
    final refusal = await _toolBenchmarkRefusal([job.kind], agent: false, batch: job.batch);
    if (refusal != null) throw StateError(refusal);
    final deadline = DateTime.now().add(_limit);
    DateTime? kept;
    late final ToolBenchmarkRun run;
    run = ToolBenchmarkRun(
      kind: job.kind,
      prompt: job.prompt,
      workspace: ToolWorkspace(
        documents: aiBenchmarks.documents!,
        film: FilmRenderer(_filmEndpoint!),
        models: ModelRenderer(BlenderJobFolder(config.blenderJobsDir!)),
        recorder: ReplayRecorder(),
        stopped: () => job.stopRequested,
      ),
      stopped: () => job.stopRequested,
      ask: (messages, tools, turn) =>
          _askToolModel(job, messages, tools, turn, deadline),
      toolcall: (model, instruction, text, tools) =>
          _askToolcall(job, model, instruction, text, tools),
      onUsage: (usage) async {
        final before = acc.usage;
        acc.usage = AiCallUsage(
          inputTokens: before.inputTokens + usage.inputTokens,
          outputTokens: before.outputTokens + usage.outputTokens,
          cacheReadTokens: before.cacheReadTokens + usage.cacheReadTokens,
          totalTokens: before.totalTokens + usage.totalTokens,
          costUsd: before.costUsd == null && usage.costUsd == null
              ? null
              : (before.costUsd ?? 0) + (usage.costUsd ?? 0),
          model: usage.model ?? before.model,
          servingProvider: usage.servingProvider ?? before.servingProvider,
        );
        job
          ..tokens = acc.usage.totalTokens
          ..outputTokens = acc.usage.outputTokens;
      },
      onTurn: () async {
        final now = DateTime.now();
        if (kept != null && now.difference(kept!) < _keepEvery) return;
        kept = now;
        await _keepToolRun(job, run, 'Was interrupted, for example by a restart of the server');
      },
      onProgress: (phase, detail) {
        job.phase = switch (phase) { 'tool' => 'tools', _ => phase };
        if (phase == 'retrying') {
          job
            ..upstreamRetries += 1
            ..retryReason = detail
            ..retryReasons = [...job.retryReasons, detail];
        }
      },
    );
    if (job.resumeRun != null) await _resumeToolRun(job, run);
    try {
      await _finishToolBenchmark(job, run);
    } catch (e) {
      await _keepStoppedRun(job, run, job.stopRequested ? 'Stopped from the dashboard' : _toolRunError(e));
      rethrow;
    }
  }

  static const _keepEvery = Duration(minutes: 1);

  static String _toolRunError(Object error) {
    final text = '$error';
    return text.length > 300 ? '${text.substring(0, 300)}…' : text;
  }

  Future<void> _keepStoppedRun(
      BenchmarkGenJob job, ToolBenchmarkRun run, String why) async {
    if (run.recorder.calls.isEmpty && run.messages.length <= 2) return;
    job.resumable = await _keepToolRun(job, run, why);
  }

  /// Runs to the end and stores the replay. A run that stopped short of that
  /// is kept to be resumed, also when what it made is already worth an entry.
  Future<void> _finishToolBenchmark(
      BenchmarkGenJob job, ToolBenchmarkRun run) async {
    try {
      await run.run();
    } finally {
      await _saveBenchmarkGenOutput(job, run.transcript);
    }
    if (job.stopRequested) {
      job.status = 'stopped';
      await _keepStoppedRun(job, run, 'Stopped from the dashboard');
      return;
    }
    if (run.workspace.files.values.every((f) => f.empty)) {
      job
        ..status = 'failed'
        ..resultStatus = 'INVALID_OUTPUT'
        ..error = 'The model made no files.';
      await _keepStoppedRun(job, run, 'Made no files');
      return;
    }
    final effort = job.route.reasoningEffort;
    final result = await run.result({
      'model': job.name.replaceFirst(RegExp(r'\s*\([^()]*\)$'), ''),
      'effort': effort == null ? '' : '$effort reasoning',
    });
    job.phase = 'saving';
    job.validation = '${result.passed} of ${result.checks.length} checks passed, '
        '${result.calls - result.failedCalls} of ${result.calls} calls worked'
        '${result.finished ? '' : ', stopped without calling finish'}';
    var model = job.route.model;
    if (model.length > 110) model = '${model.substring(0, 110)}…';
    final bytes = utf8.encode(result.page);
    final Map<String, dynamic> entry;
    try {
      entry = await aiBenchmarks.saveUpload(
        kind: job.kind,
        id: job.sceneId,
        model: job.name,
        vendor: job.vendor,
        description: 'API · ${job.route.upstream.label} · $model'
            '${effort == null ? '' : ' · $effort reasoning'}'
            '${run.scaleDown ? ' · tool calls by ScaleDown' : ''}'
            ' · ${result.passed} of ${result.checks.length} checks, '
            '${result.calls} tool calls.',
        bytes: bytes,
        harness: 'api',
        generationOrder: int.parse(job.id, radix: 36),
      );
    } on BenchmarkGenerationSuperseded {
      job
        ..status = 'done'
        ..resultStatus = 'SUPERSEDED'
        ..resultReason = 'A newer generation already saved this benchmark.';
      await _dropToolRun(job.id);
      return;
    }
    job.publish = await _publishBenchmarkScene(entry,
        kind: job.kind, id: job.sceneId, bytes: bytes);
    job.status = 'done';
    final missing = run.workspace.missing;
    if (result.finished && missing.isEmpty) {
      await _dropToolRunsOf(job);
      return;
    }
    final why = missing.isEmpty
        ? 'Never called finish'
        : 'Still missing: ${missing.join(', ')}';
    job
      ..resultStatus = 'INCOMPLETE'
      ..resultReason = why;
    await _keepStoppedRun(job, run, why);
  }

  /// One streamed turn of the model under test.
  Future<void> _askToolModel(
      BenchmarkGenJob job,
      List<Map<String, dynamic>> messages,
      List<Map<String, Object>>? tools,
      ToolTurnAccumulator turn,
      DateTime deadline) async {
    if (DateTime.now().isAfter(deadline)) {
      throw TimeoutException(kBenchmarkTotalTimeout, _limit);
    }
    final route = job.route;
    final responses = tools != null && job.responsesApi;
    final chat = {
      ..._benchmarkRequestBody(job, stream: true, withMaxTokens: job.outputCapSent),
      'messages': messages,
      if (tools != null) 'tools': tools,
      // Every turn sends the whole conversation again. Claude only reads the
      // unchanged part from its cache when asked to.
      if (route.upstream == AiUpstream.openrouter &&
          route.model.startsWith('anthropic/'))
        'cache_control': {'type': 'ephemeral'},
    };
    final body = responses
        ? responsesRequestBody(chat, encryptedReasoning: job.encryptedReasoning)
        : chat;
    final chatEndpoint = config.aiUpstreamEndpoint(route.upstream);
    final endpoint = Uri.parse(responses
        ? chatEndpoint.replaceFirst('/chat/completions', '/responses')
        : chatEndpoint);
    job.client?.close(force: true);
    final client = config.benchmarkHttpClient()
      ..connectionTimeout = const Duration(seconds: 30);
    job.client = client;
    try {
      final req = await client.postUrl(endpoint);
      final auth = config.aiUpstreamAuthHeader(route.upstream);
      req.headers
        ..set(auth.key, auth.value)
        ..set(HttpHeaders.acceptHeader, 'text/event-stream')
        ..contentType = ContentType.json;
      if (route.upstream == AiUpstream.openrouter) {
        openRouterAttributionHeaders().forEach(req.headers.set);
      }
      req.add(utf8.encode(jsonEncode(body)));
      final res = await req.close().timeout(_idle);
      job.httpStatus = res.statusCode;
      if (res.statusCode != HttpStatus.ok) {
        final text = await res
            .transform(utf8.decoder)
            .join()
            .timeout(const Duration(seconds: 30), onTimeout: () => '');
        _toolModelRefused(job, res, text);
      }
      await for (final line in res
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .timeout(_idle)) {
        turn.addLine(line);
        if (turn.done || job.stopRequested) break;
        if (DateTime.now().isAfter(deadline)) {
          throw TimeoutException(kBenchmarkTotalTimeout, _limit);
        }
      }
      if (job.stopRequested) return;
      final ended = turn.turn.finishReason;
      if (turn.error != null && (ended == null || ended == 'error')) {
        throw ToolTurnRetry(turn.error!);
      }
      if (ended == null && !turn.done) {
        throw const ToolTurnRetry('The stream stopped before the reply finished');
      }
    } on IOException catch (e) {
      if (job.stopRequested) return;
      throw ToolTurnRetry('$e');
    } on TimeoutException catch (e) {
      if (e.message == kBenchmarkTotalTimeout) rethrow;
      throw const ToolTurnRetry('The model sent nothing for ten minutes');
    } finally {
      client.close(force: true);
      if (identical(job.client, client)) job.client = null;
    }
  }

  /// Turns a refusal into another try where one can help: without the output
  /// cap, at an effort the deployment takes, or after a wait.
  Never _toolModelRefused(
      BenchmarkGenJob job, HttpClientResponse res, String text) {
    final status = res.statusCode;
    const soon = Duration(seconds: 1);
    if (benchmarkRequestRefused(status)) {
      if (!job.responsesApi &&
          job.route.upstream == AiUpstream.azure &&
          wantsResponsesApi(text)) {
        job.responsesApi = true;
        throw const ToolTurnRetry(
            'The model only takes tools on the Responses API', wait: soon);
      }
      if (job.responsesApi &&
          job.encryptedReasoning &&
          RegExp(r'encrypted[ _]content', caseSensitive: false).hasMatch(text)) {
        job.encryptedReasoning = false;
        throw const ToolTurnRetry('The model has no reasoning to hand back',
            wait: soon);
      }
      if (job.outputCapSent &&
          RegExp(r'max[_ ]?(output[_ ]?)?tokens|max_completion',
                  caseSensitive: false)
              .hasMatch(text)) {
        job.outputCapSent = false;
        throw const ToolTurnRetry('The model refused the output cap', wait: soon);
      }
      if (job.route.upstream == AiUpstream.azure && job.acceptedEfforts == null) {
        final sent = _benchmarkWireEffort(job);
        final choices =
            azureEffortFallback(status, text, effortSent: sent != null);
        if (choices != null) {
          job.acceptedEfforts = choices;
          throw const ToolTurnRetry('The model refused the reasoning effort',
              wait: soon);
        }
      }
    }
    final message = _benchmarkUpstreamError(job, status, text);
    if (benchmarkFailureIsTransient(
        httpStatus: status, error: providerErrorMessage(text) ?? text)) {
      throw ToolTurnRetry(message, wait: _toolRetryWait(res, text));
    }
    throw ToolModelRefused(message);
  }

  Duration? _toolRetryWait(HttpClientResponse res, String text) =>
      res.statusCode != HttpStatus.tooManyRequests
          ? null
          : benchmarkRetryWait(
              attempt: 1,
              planned: const Duration(seconds: 20),
              rateLimited: true,
              rateLimit: BenchmarkRateLimit.fromResponse(text, res.headers),
            );

  /// One call from a ScaleDown model on OpenRouter. It answers with exactly
  /// one tool call and no text, so there is nothing to stream.
  Future<ToolcallAnswer> _askToolcall(BenchmarkGenJob job, String model,
      String instruction, String text, List<Map<String, Object>> tools) async {
    final client = config.benchmarkHttpClient()
      ..connectionTimeout = const Duration(seconds: 30);
    job.client = client;
    try {
      final req = await client
          .postUrl(Uri.parse(config.aiUpstreamEndpoint(AiUpstream.openrouter)));
      final auth = config.aiUpstreamAuthHeader(AiUpstream.openrouter);
      req.headers
        ..set(auth.key, auth.value)
        ..contentType = ContentType.json;
      openRouterAttributionHeaders().forEach(req.headers.set);
      req.add(utf8.encode(jsonEncode({
        'model': model,
        'messages': [
          {'role': 'system', 'content': instruction},
          {'role': 'user', 'content': text},
        ],
        'tools': tools,
        'tool_choice': 'required',
      })));
      const patience = Duration(minutes: 4);
      final res = await req.close().timeout(patience);
      final answer = await res.transform(utf8.decoder).join().timeout(patience);
      if (res.statusCode != HttpStatus.ok) {
        final message = 'ScaleDown: HTTP ${res.statusCode} '
            '${providerErrorMessage(answer) ?? ''}'.trim();
        if (benchmarkFailureIsTransient(
            httpStatus: res.statusCode,
            error: providerErrorMessage(answer) ?? answer)) {
          throw ToolTurnRetry(message, wait: _toolRetryWait(res, answer));
        }
        throw ToolModelRefused(message);
      }
      final parsed = parseToolcallAnswer(answer);
      if (parsed == null) {
        throw const ToolTurnRetry('ScaleDown answered without a tool call');
      }
      return parsed;
    } on IOException catch (e) {
      throw ToolTurnRetry('ScaleDown: $e');
    } on TimeoutException {
      throw const ToolTurnRetry('ScaleDown did not answer in time');
    } finally {
      client.close(force: true);
      if (identical(job.client, client)) job.client = null;
    }
  }
}
