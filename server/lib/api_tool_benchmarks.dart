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
    if (batch) {
      return 'The Longitude tests call luma\'s tools while they run, so they '
          'can\'t run as a :batch model.';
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
        !config.scaleDownKeyConfigured &&
        !config.benchmarkAiUpstreams.contains(AiUpstream.openrouter)) {
      return 'ScaleDown\'s models need a ScaleDown key '
          '(LUMA_SCALEDOWN_API_KEY) or an OpenRouter key on the server.';
    }
    return null;
  }

  Future<void> _runToolBenchmark(
      BenchmarkGenJob job, ContinuedStreamAccumulator acc) async {
    final agent = job.route.upstream == AiUpstream.agent;
    final refusal =
        await _toolBenchmarkRefusal([job.kind], agent: agent, batch: job.batch);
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
          .count(acc.usage);
      },
      onTurn: agent
          ? null
          : () async {
              final now = DateTime.now();
              if (kept != null && now.difference(kept!) < _keepEvery) return;
              kept = now;
              await _keepToolRun(job, run,
                  'Was interrupted, for example by a restart of the server');
            },
      onProgress: (phase, detail) {
        job.phase = switch (phase) { 'tool' => 'tools', _ => phase };
        if (phase == 'retrying') {
          if (detail.contains('HTTP 429')) job.phase = 'rate_limited';
          job
            ..upstreamRetries += 1
            ..retryReason = detail
            ..retryReasons = [...job.retryReasons, detail];
        }
      },
    );
    if (!agent) {
      if (await _toolRuns.state(job.id) case final saved?) {
        job.phase = 'resuming';
        run.restore(saved);
      } else if (job.resumeRun != null) {
        await _resumeToolRun(job, run);
      }
    }
    try {
      await _finishToolBenchmark(job, run, acc: acc, agent: agent);
    } catch (e) {
      if (!agent) {
        await _keepStoppedRun(
            job,
            run,
            job.stopRequested
                ? 'Stopped from the dashboard'
                : _toolRunError(e));
      }
      rethrow;
    }
  }

  /// Runs a Longitude test through `agent-runner`: submits `mode: 'tools'` and
  /// answers each bridged `luma-tool` call through [run] until the harness exits.
  Future<AgentRunResult?> _runAgentToolBenchmark(BenchmarkGenJob job,
      ToolBenchmarkRun run, ContinuedStreamAccumulator acc) async {
    final refusal = await _agentRunRefusal(job.route.model);
    if (refusal != null) {
      job.resultStatus = 'AGENT_UNAVAILABLE';
      throw AgentRunnerException(refusal);
    }
    final folder = AgentJobFolder(config.agentJobsDir!);
    if (await folder.hasJob(job.id)) {
      // A previous server process submitted this tool-bridged run before
      // restarting; stop and clear it before starting fresh with a clean
      // workspace.
      await folder.stop(job.id);
      final waitUntil = DateTime.now().add(const Duration(seconds: 15));
      while (DateTime.now().isBefore(waitUntil) &&
          await folder.result(job.id) == null &&
          await folder.hasJob(job.id)) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
      await folder.clear(job.id);
    }
    job.phase = 'submitting';
    await folder.submit(
      id: job.id,
      model: job.route.model,
      prompt: agentToolPrompt(job.prompt, scaleDown: run.scaleDown),
      effort: job.route.reasoningEffort ?? '',
      mode: 'tools',
      timeout: _limit,
    );
    final deadline = DateTime.now().add(_limit + kAgentQueueGrace);
    DateTime? stopSentAt;
    var lastStateAt = DateTime.fromMillisecondsSinceEpoch(0);
    AgentRunResult? result;
    try {
      while (true) {
        if (job.stopRequested && stopSentAt == null) {
          stopSentAt = DateTime.now();
          await folder.stop(job.id);
        }
        final pending = await folder.pendingToolCalls(job.id);
        for (final call in pending) {
          final seq = call.seq;
          final body = call.body;
          if (job.stopRequested) {
            await folder.replyToolCall(job.id, seq, {
              'ok': false,
              'answer': 'The run was stopped.',
              'finished': false,
            });
            continue;
          }
          final type = '${body['type'] ?? 'tool'}';
          final ({bool ok, String answer, bool finished}) res;
          if (type == 'step') {
            if (!run.scaleDown) {
              res = (
                ok: false,
                answer:
                    'This run calls tools directly. Use `luma-tool <tool_name> ...`, not `luma-tool step`.',
                finished: false,
              );
            } else {
              res = await run.runAgentStep('${body['text'] ?? ''}');
            }
          } else {
            if (run.scaleDown) {
              res = (
                ok: false,
                answer:
                    'This is a ScaleDown run. Send `### Step` blocks with `luma-tool step --file step.md`.',
                finished: false,
              );
            } else {
              res = await run.runAgentToolCall(
                '${body['name'] ?? ''}',
                '${body['argsRaw'] ?? '{}'}',
              );
            }
          }
          await folder.replyToolCall(job.id, seq, {
            'ok': res.ok,
            'answer': res.answer,
            'finished': res.finished,
          });
        }
        result = await folder.result(job.id);
        if (result != null) break;
        if (stopSentAt != null &&
            DateTime.now().difference(stopSentAt) >
                const Duration(seconds: 90)) {
          break;
        }
        if (DateTime.now().isAfter(deadline)) {
          await folder.stop(job.id);
          job.error = 'The agent runner sent no result within '
              '${(_limit + kAgentQueueGrace).inMinutes} minutes.';
          throw TimeoutException(job.error);
        }
        final now = DateTime.now();
        if (now.difference(lastStateAt) >= const Duration(seconds: 2)) {
          lastStateAt = now;
          final state = await folder.state(job.id);
          if (state != null) {
            job.phase =
                'agent_${state['phase'] is String ? state['phase'] : 'working'}';
            final tail = state['logTail'];
            if (tail is String) job.agentLog = BenchmarkGenerateApi._agentTail(tail);
          } else {
            job.phase = await folder.claimed(job.id)
                ? 'agent_preparing'
                : 'agent_queued';
          }
        }
        final wake = job.wake = Completer<void>();
        await Future.any([
          wake.future,
          Future<void>.delayed(const Duration(milliseconds: 200)),
        ]);
        if (identical(job.wake, wake)) job.wake = null;
      }
    } finally {
      await folder.clear(job.id);
    }
    if (result != null) {
      job.agentLog = BenchmarkGenerateApi._agentTail(result.logTail);
      final usage = AiCallUsage(
        inputTokens: result.inputTokens,
        outputTokens: result.outputTokens,
        totalTokens: result.totalTokens > 0 ? result.totalTokens : null,
        costUsd: result.costUsd > 0 ? result.costUsd : null,
        cacheReadTokens: result.cachedTokens,
      );
      run.main.add(usage);
      acc.usage = usage;
      job
        .count(usage);
    }
    return result;
  }

  static const _keepEvery = Duration(minutes: 1);

  static String _toolRunError(Object error) {
    if (error is TimeoutException && error.message == kBenchmarkTotalTimeout) {
      return 'Used the ${_limit.inHours} hours one go may take; resuming gives it as many again';
    }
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
    BenchmarkGenJob job,
    ToolBenchmarkRun run, {
    ContinuedStreamAccumulator? acc,
    bool agent = false,
  }) async {
    AgentRunResult? agentResult;
    try {
      if (agent) {
        agentResult = await _runAgentToolBenchmark(job, run, acc!);
      } else {
        await run.run();
      }
    } finally {
      final out = agentResult == null
          ? run.transcript
          : [
              agentResult.report(job.route.model),
              if (run.transcript.isNotEmpty) '--- tool calls ---\n${run.transcript}',
            ].join('\n\n');
      await _saveBenchmarkGenOutput(job, out);
    }
    if (job.stopRequested || agentResult?.state == 'stopped') {
      job.status = 'stopped';
      if (!agent) await _keepStoppedRun(job, run, 'Stopped from the dashboard');
      return;
    }
    if (run.workspace.files.values.every((f) => f.empty)) {
      job
        ..status = 'failed'
        ..resultStatus =
            agentResult?.timedOut == true ? 'TIMEOUT' : 'INVALID_OUTPUT'
        ..error = agentResult?.error ??
            'The model made no files. ${run.stalled ?? ''}'.trim();
      if (!agent) await _keepStoppedRun(
            job, run, 'Made no files.${run.stalled == null ? run.lastFailure : ' ${run.stalled}'}');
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
    final description = agent
        ? 'Agent · ${agentRunLabel(job.route.model)}'
            '${effort == null ? '' : ' · $effort reasoning'}'
            '${run.scaleDown ? ' · tool calls by ScaleDown' : ''}'
            ' · ${result.passed} of ${result.checks.length} checks, '
            '${result.calls} tool calls.'
        : 'API · ${job.route.upstream.label} · $model'
            '${effort == null ? '' : ' · $effort reasoning'}'
            '${run.scaleDown ? ' · tool calls by ScaleDown' : ''}'
            ' · ${result.passed} of ${result.checks.length} checks, '
            '${result.calls} tool calls.';
    final Map<String, dynamic> entry;
    try {
      entry = await aiBenchmarks.saveUpload(
        kind: job.kind,
        id: job.sceneId,
        model: job.name,
        vendor: job.vendor,
        description: description,
        bytes: bytes,
        harness: agent ? 'agent' : 'api',
        generationOrder: int.parse(job.id, radix: 36),
        // A resumed run's own counts start over; these go back to its start.
        tokenUse: BenchmarkTokenUse.counted(
            input: run.main.input + run.helper.input,
            output: run.main.output + run.helper.output,
            cached: run.main.cached + run.helper.cached),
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
    final failed = [for (final c in result.checks) if (!c.pass) c];
    final open = [for (final c in failed) if (toolCheckMendable(c.label)) c];
    // What is left then is a mistake in the facts or something that already
    // happened: the model's result, and nothing to go on with.
    if (result.finished && missing.isEmpty && open.isEmpty) {
      await _dropToolRunsOf(job);
      return;
    }
    final String why;
    if (missing.isNotEmpty) {
      why = 'Still missing: ${missing.join(', ')}';
    } else if (!result.finished) {
      why = 'Never called finish';
    } else {
      final labels = open.take(3).map((c) => c.label).join(', ');
      final more = failed.length > math.min(3, open.length) ? ' (+${failed.length - math.min(3, open.length)} more)' : '';
      why = '${result.passed} of ${result.checks.length} checks passed · Failed: $labels$more';
    }
    job
      ..resultStatus = 'INCOMPLETE'
      ..resultReason = why;
    if (!agent) await _keepStoppedRun(job, run, why);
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
    if (job.toolOutputLimit case final most?) {
      for (final key in ['max_tokens', 'max_completion_tokens']) {
        if (chat[key] case final int cap when cap > most) chat[key] = most;
      }
    }
    final window = route.upstream == AiUpstream.azure
        ? azureTokenWindow(route.model)
        : null;
    // The tools alone could take most of a small quota.
    if (tools != null &&
        toolBenchmarks.containsKey(job.kind) &&
        window != null &&
        jsonEncode(tools).length / job.toolCharsPerToken >
            window.tokensPerMinute * .4) {
      chat['tools'] = tools = compactToolDefinitions();
    }
    final charge = window == null
        ? null
        : await _awaitToolTurn(job, window, chat, turn.recorder, deadline);
    if (job.stopRequested) return;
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
        _toolModelRefused(job, res, text, messages);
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
        if (toolContextFull(HttpStatus.badRequest, turn.error!, chars: 0)) {
          throw ToolContextFull(turn.error!);
        }
        final limited = turn.errorCode == HttpStatus.tooManyRequests;
        throw ToolTurnRetry(turn.error!,
            garbled: toolCallGarbled(turn.error!),
            rateLimited: limited,
            wait: limited ? kBenchmarkRateLimitBackoff.first : null);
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
      if (charge != null && turn.usage.inputTokens > 0) {
        final cap = (chat['max_tokens'] ?? chat['max_completion_tokens']) as int;
        charge.tokens = math.max(charge.tokens, turn.usage.inputTokens + cap);
        job.toolCharsPerToken = azureToolCharsPerToken(
            toolConversationChars(messages) +
                (tools == null ? 0 : jsonEncode(tools).length),
            turn.usage.inputTokens,
            job.toolCharsPerToken);
      }
      client.close(force: true);
      if (identical(job.client, client)) job.client = null;
    }
  }

  /// Fits [chat] into a small-quota deployment's minute: lowers its output cap
  /// to what the conversation leaves, then waits for room. Azure refuses a
  /// request bigger than the whole quota however long it waits, so a
  /// conversation that leaves too little is shortened first. The wait is the
  /// quota's and not the model's, so the replay's clock stands still.
  Future<AzureQuotaCharge?> _awaitToolTurn(
      BenchmarkGenJob job,
      AzureTokenWindow window,
      Map<String, dynamic> chat,
      ReplayRecorder recorder,
      DateTime deadline) async {
    final key = chat.containsKey('max_completion_tokens')
        ? 'max_completion_tokens'
        : 'max_tokens';
    final tools = chat['tools'];
    final fit = azureToolTurn(
      window.tokensPerMinute,
      most: chat[key] as int,
      messageChars: toolConversationChars(
          (chat['messages'] as List).cast<Map<String, dynamic>>()),
      toolChars: tools == null ? 0 : jsonEncode(tools).length,
      charsPerToken: job.toolCharsPerToken,
    );
    if (fit.shortenTo case final most?) {
      throw ToolContextFull(
          'The conversation outgrew the ${window.tokensPerMinute} tokens a '
          'minute ${job.route.model} gets',
          shortenTo: most,
          atMost: fit.atMost);
    }
    chat[key] = fit.cap;
    recorder.pause();
    final charge = await _awaitAzureRoom(job, window, fit.tokens,
        () => !job.stopRequested && DateTime.now().isBefore(deadline));
    if (charge == null && !job.stopRequested) {
      throw TimeoutException(kBenchmarkTotalTimeout, _limit);
    }
    job.phase = 'thinking';
    recorder.resume();
    return charge;
  }

  /// Turns a refusal into another try where one can help: without the output
  /// cap, at an effort the deployment takes, or after a wait.
  Never _toolModelRefused(
      BenchmarkGenJob job,
      HttpClientResponse res,
      String text,
      List<Map<String, dynamic>> messages) {
    final status = res.statusCode;
    const soon = Duration(seconds: 1);
    if (benchmarkRequestRefused(status)) {
      if (toolCallGarbled(text)) {
        throw ToolTurnRetry(_benchmarkUpstreamError(job, status, text),
            garbled: true);
      }
      final most = toolOutputLimit(text);
      if (most != null && most < (job.toolOutputLimit ?? job.maxTokens)) {
        job.toolOutputLimit = most;
        throw ToolTurnRetry('The model gives at most $most tokens in one reply',
            wait: soon);
      }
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
    stderr.writeln('[luma] benchmark ${job.sceneId}: $message');
    if (toolContextFull(status, providerErrorMessage(text) ?? text,
        chars: toolConversationChars(messages))) {
      throw ToolContextFull(message);
    }
    if (benchmarkFailureIsTransient(
        httpStatus: status, error: providerErrorMessage(text) ?? text)) {
      throw ToolTurnRetry(message,
          wait: _toolRetryWait(res, text),
          rateLimited: status == HttpStatus.tooManyRequests);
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

  /// One call from a ScaleDown model: on ScaleDown's own API when the server
  /// has a key for it, else on OpenRouter. The first time its own API fails,
  /// however it does, the rest of the run asks OpenRouter. It answers with
  /// exactly one tool call and no text, so there is nothing to stream.
  Future<ToolcallAnswer> _askToolcall(BenchmarkGenJob job, String model,
      String instruction, String text, List<Map<String, Object>> tools) async {
    final client = config.benchmarkHttpClient()
      ..connectionTimeout = const Duration(seconds: 30);
    job.client = client;
    final direct = config.scaleDownKeyConfigured && !job.scaleDownElsewhere;
    final canSwitch =
        direct && config.benchmarkAiUpstreams.contains(AiUpstream.openrouter);
    final name = direct ? 'ScaleDown' : 'ScaleDown on OpenRouter';
    Exception failure(String message, Exception otherwise) {
      stderr.writeln('[luma] benchmark ${job.sceneId}: $message');
      if (!canSwitch) return otherwise;
      job.scaleDownElsewhere = true;
      return ToolTurnRetry('$message (going on through OpenRouter)',
          wait: const Duration(seconds: 1));
    }

    try {
      final req = await client.postUrl(Uri.parse(direct
          ? kScaleDownEndpoint
          : config.aiUpstreamEndpoint(AiUpstream.openrouter)));
      req.headers.contentType = ContentType.json;
      if (direct) {
        req.headers.set('x-api-key', config.scaleDownApiKey!);
      } else {
        final auth = config.aiUpstreamAuthHeader(AiUpstream.openrouter);
        req.headers.set(auth.key, auth.value);
        openRouterAttributionHeaders().forEach(req.headers.set);
      }
      req.add(utf8.encode(jsonEncode({
        'model': direct ? scaleDownModelId(model) : model,
        'messages': [
          {'role': 'system', 'content': instruction},
          {'role': 'user', 'content': text},
        ],
        'tools': tools,
        'tool_choice': 'required',
      })));
      const patience = Duration(minutes: 8);
      final res = await req.close().timeout(patience);
      final answer = await res.transform(utf8.decoder).join().timeout(patience);
      if (res.statusCode != HttpStatus.ok) {
        final message = '$name: HTTP ${res.statusCode} '
            '${providerErrorMessage(answer) ?? ''}'.trim();
        // A refused request counts toward the day's limit as well, so there
        // is no use in asking again before it starts over.
        if (res.statusCode == HttpStatus.tooManyRequests &&
            (BenchmarkRateLimit.fromResponse(answer, res.headers)
                    .dailyQuotaExhausted ||
                answer.contains('free-models-per-day'))) {
          throw failure(
              message,
              ToolModelRefused('$message (the free requests for today are '
                  'used up; go on with this run once they are back)'));
        }
        if (direct && res.statusCode == HttpStatus.notFound) {
          // ScaleDown has renamed or withdrawn it before. Without OpenRouter
          // the next tries ask for its other model.
          throw failure(message,
              ToolTurnRetry(message, wait: const Duration(seconds: 1)));
        }
        if (benchmarkFailureIsTransient(
            httpStatus: res.statusCode,
            error: providerErrorMessage(answer) ?? answer)) {
          throw failure(message,
              ToolTurnRetry(message, wait: _toolRetryWait(res, answer)));
        }
        throw failure(message, ToolModelRefused(message));
      }
      final parsed = parseToolcallAnswer(answer);
      if (parsed == null) {
        final message = '$name answered without a tool call';
        throw failure(message,
            ToolTurnRetry(message, wait: const Duration(seconds: 4)));
      }
      return parsed;
    } on IOException catch (e) {
      throw failure('$name: $e', ToolTurnRetry('$name: $e'));
    } on TimeoutException {
      final message = '$name did not answer in time';
      throw failure(message, ToolTurnRetry(message));
    } finally {
      client.close(force: true);
      if (identical(job.client, client)) job.client = null;
    }
  }
}
