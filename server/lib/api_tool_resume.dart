part of 'api.dart';

/// Picking up a tool-calling run that stopped: the runs with a checkpoint
/// ([ToolRunFolder]), and the ones saved before checkpoints were kept, which
/// are rebuilt from their replay and transcript.
extension ToolResumeApi on Api {
  ToolRunFolder get _toolRuns => ToolRunFolder(_genOutputDir);

  /// Keeps what [run] has so far, so it can go on from there later. [why] is
  /// what the dashboard says about it.
  Future<bool> _keepToolRun(
      BenchmarkGenJob job, ToolBenchmarkRun run, String why) async {
    try {
      await _toolRuns.save(job.id, state: run.save(), meta: {
        ...job.toState(),
        'responsesApi': job.responsesApi,
        'encryptedReasoning': job.encryptedReasoning,
        'calls': run.recorder.calls.length,
        'files': [for (final f in run.workspace.files.values) if (!f.empty) f.name],
        'why': why,
        'savedAtMs': DateTime.now().millisecondsSinceEpoch,
      });
    } on FileSystemException catch (e) {
      stderr.writeln('[luma] could not keep tool run ${job.id}: $e');
      return false;
    }
    if (job.resumeRun case final source?) await _dropToolRun(source);
    return true;
  }

  /// Forgets the kept run [id] and, unless its card is still there, its reply.
  Future<void> _dropToolRun(String id) async {
    await _toolRuns.drop(id);
    if (_benchmarkGenJobs.any((j) => j.id == id)) return;
    for (final extension in ['txt', 'json']) {
      try {
        await File('$_genOutputDir/$id.$extension').delete();
      } on FileSystemException {
        // Never saved, or already gone.
      }
    }
  }

  /// The scene is finished: earlier attempts at it have nothing left to do.
  Future<void> _dropToolRunsOf(BenchmarkGenJob job) async {
    final order = int.parse(job.id, radix: 36);
    await _dropToolRun(job.resumeRun ?? job.id);
    for (final kept in await _toolRuns.list()) {
      final id = '${kept['id']}';
      if (kept['sceneId'] == job.sceneId && int.parse(id, radix: 36) <= order) {
        await _toolRuns.drop(id);
      }
    }
  }

  /// Puts [run] back where the run [BenchmarkGenJob.resumeRun] stopped.
  Future<void> _resumeToolRun(BenchmarkGenJob job, ToolBenchmarkRun run) async {
    final id = job.resumeRun!;
    job.phase = 'resuming';
    if (await _toolRuns.state(id) case final saved?) {
      run.restore(saved);
      return;
    }
    final page = await aiBenchmarks.storedScene(job.sceneId);
    final transcript = File('$_genOutputDir/$id.txt');
    if (page == null || !await transcript.exists()) {
      throw StateError('What this run had made so far is gone, so it can only be started over.');
    }
    await run.rebuild(page.bytes, await transcript.readAsString());
  }

  /// Runs that stopped early and can go on, newest first. One that is
  /// going again is left out; the dashboard leaves out those with a card.
  Future<List<Map<String, Object?>>> _unfinishedToolRuns() async {
    final running = [
      for (final j in _benchmarkGenJobs)
        if (j.status == 'running' || j.active) j,
    ];
    final busy = {for (final j in running) j.sceneId};
    final kept = await _toolRuns.list();
    final out = <Map<String, Object?>>[];
    for (final m in [...kept, ...await _olderUnfinished({for (final k in kept) '${k['sceneId']}'})]) {
      if (busy.contains(m['sceneId'])) continue;
      final upstream = AiUpstream.parseAny('${m['upstream']}');
      if (upstream == null) continue;
      out.add({
        'id': m['id'],
        'sceneId': m['sceneId'],
        'name': m['name'],
        'kindLabel': kBenchmarkPrompts[m['kind']]?.label ?? m['kind'],
        'upstreamLabel': upstream.label,
        'model': m['model'],
        'effort': m['effort'],
        'calls': m['calls'],
        'files': m['files'],
        'why': m['why'],
        'savedAtMs': m['savedAtMs'],
      });
    }
    return out;
  }

  /// The saved runs from before checkpoints that ended early: the model's
  /// conversation is still in the output folder, its files can be rebuilt
  /// from that. Only for a model that made its own calls; through ScaleDown
  /// the conversation doesn't hold them.
  Future<List<Map<String, dynamic>>> _olderUnfinished(Set<String> kept) async {
    final out = <Map<String, dynamic>>[];
    for (final e in (await aiBenchmarks.generationOrders()).entries) {
      if (!e.key.startsWith('${kTransitLaunch}_') || kept.contains(e.key)) continue;
      final id = e.value.toRadixString(36);
      final result = File('$_genOutputDir/$id.json');
      if (!await File('$_genOutputDir/$id.txt').exists() || !await result.exists()) continue;
      final why = await _endedEarly(e.key, e.value);
      if (why == null) continue;
      try {
        final j = jsonDecode(await result.readAsString()) as Map<String, dynamic>;
        if (j['sceneId'] != e.key) continue;
        out.add({
          ...j,
          'id': id,
          'why': why,
          'savedAtMs': j['finishedAtMs'],
        });
      } on FormatException {
        continue;
      }
    }
    return out;
  }

  /// Why the saved replay of [sceneId] is unfinished or didn't pass every
  /// check, or null when every check passed. Reading a replay takes a while,
  /// so each generation is only looked at once.
  Future<String?> _endedEarly(String sceneId, int generation) async {
    final known = _endedEarlyCache[sceneId];
    if (known != null && known.$1 == generation) return known.$2;
    final page = await aiBenchmarks.storedScene(sceneId);
    String? why;
    if (page != null && toolReplayUnfinished(page.bytes)) {
      final checks = toolReplayChecks(page.bytes);
      if (checks != null) {
        final all = [for (final c in checks) if (c['pass'] != true) '${c['label']}'];
        final failed = [...all.where(toolCheckMendable), ...all.where((c) => !toolCheckMendable(c))];
        final passed = checks.length - failed.length;
        final labels = failed.take(3).join(', ');
        final more = failed.length > 3 ? ' (+${failed.length - 3} more)' : '';
        why = '$passed of ${checks.length} checks passed · Failed: $labels$more';
      } else {
        why = 'Ended before everything was finished';
      }
    }
    _endedEarlyCache[sceneId] = (generation, why);
    return why;
  }

  /// Queues a run that goes on where `<id>` stopped.
  Future<Response> _adminToolRunResume(Request request) async {
    final id = request.params['id'] ?? '';
    final saved = await _toolRuns.meta(id) ??
        (await _olderUnfinished(const {})).where((m) => m['id'] == id).firstOrNull;
    if (saved == null) {
      return errorResponse(404, 'not_found', 'There is nothing left of that run to go on from.');
    }
    final sceneId = '${saved['sceneId']}', kind = '${saved['kind']}';
    final upstream = AiUpstream.parseAny('${saved['upstream']}');
    if (upstream == null || !config.benchmarkAiUpstreams.contains(upstream)) {
      return errorResponse(409, 'no_key',
          'The server has no ${upstream?.label ?? saved['upstream']} key any more. Set it in the server\'s environment first.');
    }
    final refusal = await _toolBenchmarkRefusal([kind], agent: false, batch: false);
    if (refusal != null) return errorResponse(409, 'tools', refusal);
    final exists = await aiBenchmarks.storedScene(sceneId);
    if (_benchmarkGenJobs.any((j) => (j.status == 'running' || j.active) && j.sceneId == sceneId)) {
      return errorResponse(409, 'busy', '$sceneId is already running.');
    }
    final prompt = saved['prompt'] as String? ??
        (exists == null ? null : toolReplayData(exists.bytes)?['prompt'] as String?) ??
        benchmarkPromptFor(kind);
    final now = DateTime.now();
    final number = math.max(now.microsecondsSinceEpoch, _nextBenchmarkRunNumber);
    _nextBenchmarkRunNumber = number + 1;
    final effort = saved['effort'] as String? ?? '';
    final job = BenchmarkGenJob(
      id: number.toRadixString(36),
      kind: kind,
      sceneId: sceneId,
      replaces: exists != null,
      resumeRun: id,
      name: '${saved['name']}',
      vendor: '${saved['vendor'] ?? ''}',
      route: AiModeRoute(upstream, '${saved['model']}',
          reasoningEffort: effort.isEmpty ? null : effort),
      prompt: prompt,
      maxTokens: (saved['maxTokens'] as num).toInt(),
      autoCompact: saved['autoCompact'] == true,
      startedAtMs: now.millisecondsSinceEpoch,
      provider: saved['provider'] as String?,
      providerName: saved['providerName'] as String?,
      providerInput: (saved['providerInput'] as num?)?.toDouble(),
      providerOutput: (saved['providerOutput'] as num?)?.toDouble(),
    )
      ..outputCapSent = saved['outputCapSent'] as bool? ?? true
      ..encryptedReasoning = saved['encryptedReasoning'] as bool? ?? true;
    if (saved['responsesApi'] == true) job.responsesApi = true;
    // The new card takes over from the one that stopped.
    _benchmarkGenJobs
      ..removeWhere((j) => j.id == id)
      ..add(job);
    await _pruneBenchmarkGenJobs();
    await _saveBenchmarkBatches();
    _scheduleBenchmarkGen();
    return jsonResponse(200, job.toJson());
  }

  /// Gives up on an unfinished run. An entry it already saved stays.
  Future<Response> _adminToolRunDiscard(Request request) async {
    final id = request.params['id'] ?? '';
    if (!ToolRunFolder.isRunId(id)) {
      return errorResponse(404, 'not_found', 'No unfinished run with that id.');
    }
    if (_benchmarkGenJobs.any((j) => (j.status == 'running' || j.active) && (j.id == id || j.resumeRun == id))) {
      return errorResponse(409, 'busy', 'That run is going again. Stop it first.');
    }
    _benchmarkGenJobs.removeWhere((j) => j.id == id);
    await _dropToolRun(id);
    return jsonResponse(200, {'ok': true});
  }
}

final _endedEarlyCache = <String, (int, String?)>{};
