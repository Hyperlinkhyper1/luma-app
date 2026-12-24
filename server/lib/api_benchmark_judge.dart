part of 'api.dart';

/// The AI judge on the server's side: the model's requests, the looks in the
/// isolated renderer, and storing each vote with its reasons. How a
/// conversation goes is in `benchmark_judge.dart`.
extension BenchmarkJudgeApi on Api {
  static const _limit = Duration(hours: 3);
  static const _maxOutput = 64000;

  Uri? get _lookEndpoint {
    final url = (previewRenders.rendererUrl ??
            Platform.environment['LUMA_RENDERER_URL'] ??
            '')
        .trim();
    return url.isEmpty ? null : Uri.parse(url).resolve('/look');
  }

  /// The entries the judge can compare: what the arena shows, per test. Tests
  /// graded by code have nothing to look at.
  Future<Map<String, List<JudgeEntry>>> _judgeEntries() async {
    final out = <String, List<JudgeEntry>>{};
    for (final b in await aiBenchmarks.publicCatalog()) {
      if (isAssetKind(b.kind) ||
          benchmarkTasks.containsKey(b.kind) ||
          benchmarkReports.hiddenIn(b.kind).contains(b.id)) {
        continue;
      }
      (out[b.kind] ??= []).add((id: b.id, model: b.model));
    }
    return out..removeWhere((_, entries) => entries.length < 2);
  }

  Future<Response> _adminJudgeState(Request request) async {
    final entries = await _judgeEntries();
    final going = _judging?.run;
    return jsonResponse(200, {
      'maxVotes': kJudgeMaxVotes,
      'maxPerCall': kJudgeMaxVotesPerCall,
      if (_lookEndpoint == null)
        'problem': 'The judge looks at scenes in the isolated renderer, which '
            'isn\'t set up (LUMA_RENDERER_URL).',
      'kinds': [
        for (final kind in AiBenchmarkStore.kinds)
          if (entries[kind] case final list?)
            {
              'kind': kind,
              'label': kBenchmarkPrompts[kind]?.label ?? kind,
              'entries': list.length,
            },
      ],
      'runs': [
        for (final r in benchmarkJudge.runs())
          {
            ...(going?.id == r.id ? going! : r).toJson(),
            'votes': r.votes,
            'upstreamLabel':
                AiUpstream.parseAny(r.upstream)?.label ?? r.upstream,
          },
      ],
    });
  }

  /// Votes with their reasons: query `run`, `kind`, `q` and `offset`.
  Response _adminJudgeVotes(Request request) {
    final q = request.url.queryParameters;
    final text = (q['q'] ?? '').trim();
    final found = benchmarkJudge.votes(
      run: q['run'] ?? '',
      kind: q['kind'] ?? '',
      text: text.length > 100 ? text.substring(0, 100) : text,
      offset: math.max(0, int.tryParse(q['offset'] ?? '') ?? 0),
    );
    return jsonResponse(200, {
      'total': found.total,
      'votes': [
        for (final v in found.votes)
          {
            ...v,
            'kindLabel': kBenchmarkPrompts[v['kind']]?.label ?? v['kind'],
          },
      ],
    });
  }

  Future<Response> _adminJudgeStart(Request request) async {
    final Map<String, dynamic> body;
    try {
      body = await Api._readJson(request);
    } on FormatException {
      return errorResponse(400, 'bad_request', 'Malformed request.');
    }
    String str(String k) => body[k] is String ? (body[k] as String).trim() : '';
    final upstream = AiUpstream.parseAny(str('upstream'));
    if (upstream == null || !config.benchmarkApiUpstreams.contains(upstream)) {
      return errorResponse(
          400, 'bad_request', 'Pick one of the server\'s keys.');
    }
    final model = str('model');
    if (!isValidAiModelId(model)) {
      return errorResponse(400, 'bad_request', 'Pick an AI model.');
    }
    if (isBenchmarkBatchModel(upstream, model)) {
      return errorResponse(400, 'bad_request',
          'The judge looks around while it works, so it can\'t run as a :batch model.');
    }
    final effort = str('effort');
    if (!kBenchmarkEfforts.containsKey(effort)) {
      return errorResponse(400, 'bad_request', 'Pick a valid reasoning level.');
    }
    final votes = body['votes'];
    if (votes is! int || votes < 1 || votes > kJudgeMaxVotes) {
      return errorResponse(400, 'bad_request',
          'Pick between 1 and $kJudgeMaxVotes votes.');
    }
    final perCall = body['perCall'] ?? kJudgeMaxVotesPerCall;
    if (perCall is! int || perCall < 1 || perCall > kJudgeMaxVotesPerCall) {
      return errorResponse(400, 'bad_request',
          'One conversation holds 1 to $kJudgeMaxVotesPerCall votes.');
    }
    final entries = await _judgeEntries();
    final kinds = <String>{
      if (body['kinds'] case final List list)
        for (final k in list)
          if (k is String) k,
    }.toList();
    if (kinds.any((k) => !entries.containsKey(k))) {
      return errorResponse(400, 'bad_request',
          'One of those tests has no two entries to compare.');
    }
    final route = AiModeRoute(upstream, model,
        reasoningEffort: effort.isEmpty ? null : effort);
    final listed = _repairCatalogModel(route, model);
    if (listed != null &&
        listed.inputModalities.isNotEmpty &&
        !listed.inputModalities.contains('image')) {
      return errorResponse(400, 'no_vision',
          '${listed.name} can\'t look at pictures, so it can\'t judge scenes.');
    }
    if (_lookEndpoint == null) {
      return errorResponse(409, 'no_renderer',
          'The judge needs the isolated renderer (LUMA_RENDERER_URL).');
    }
    if (_judging != null) {
      return errorResponse(409, 'busy',
          'The judge is already voting. Stop it or wait for it.');
    }
    final now = DateTime.now();
    final id = now.microsecondsSinceEpoch.toRadixString(36);
    final context = _repairContextTokens(route, model);
    var maxTokens = _maxOutput;
    if (listed?.maxOutputTokens case final most? when most > 0) {
      maxTokens = math.min(maxTokens, most);
    }
    if (context != null) maxTokens = math.min(maxTokens, context ~/ 4);
    final asked = math.min(perCall, votes);
    final fits = judgeVotesPerCall(asked,
        contextTokens: context, maxTokens: maxTokens);
    final run = JudgeRun(
      id: id,
      upstream: upstream.name,
      model: model,
      effort: effort,
      voter: 'ai:${benchmarkModelKey(model).replaceAll(' ', '-')}',
      kinds: kinds,
      wanted: votes,
      askedPerCall: asked,
      perCall: fits,
      counted: body['counted'] != false,
      startedAtMs: now.millisecondsSinceEpoch,
    );
    if (fits < asked) {
      run.perCallNote = 'Its context of $context tokens holds $fits votes.';
    }
    final job = BenchmarkGenJob(
      id: id,
      kind: 'judge',
      sceneId: 'judge',
      name: model,
      vendor: '',
      route: route,
      prompt: '',
      maxTokens: maxTokens,
      startedAtMs: run.startedAtMs,
    );
    benchmarkJudge.saveRun(run);
    _judging = (run: run, job: job);
    unawaited(_runJudge(run, job, {
      for (final e in entries.entries)
        if (kinds.isEmpty || kinds.contains(e.key)) e.key: e.value,
    }));
    return jsonResponse(200, {'ok': true, 'run': run.toJson()});
  }

  Response _adminJudgeStop(Request request) {
    final going = _judging;
    if (going == null) return jsonResponse(200, {'ok': true, 'running': false});
    going.run
      ..stopRequested = true
      ..phase = 'stopping';
    going.job
      ..stopRequested = true
      ..client?.close(force: true);
    for (final client in _judgeLookClients.toList()) {
      client.close(force: true);
    }
    return jsonResponse(200, {'ok': true, 'running': true});
  }

  /// Forgets a run, its reasons, and its votes in the arena.
  Future<Response> _adminJudgeDelete(Request request) async {
    final id = request.params['id'] ?? '';
    if (_judging?.run.id == id) {
      return errorResponse(409, 'busy', 'Stop this run first.');
    }
    final runs = benchmarkJudge.runs(limit: -1).where((r) => r.id == id);
    if (runs.isEmpty) {
      return errorResponse(404, 'not_found', 'No run with that id.');
    }
    for (final v in benchmarkJudge.deleteRun(id)) {
      await benchmarkVotes.remove(
        v['kind'] as String,
        userId: runs.first.voter,
        left: v['leftId'] as String,
        right: v['rightId'] as String,
        atMs: v['atMs'] as int,
      );
    }
    return jsonResponse(200, {'ok': true});
  }

  Future<void> _runJudge(JudgeRun run, BenchmarkGenJob job,
      Map<String, List<JudgeEntry>> entries) async {
    final deadline = DateTime.now().add(_limit);
    try {
      final queue = pickJudgeMatches(
        entries: entries,
        count: run.wanted,
        done: benchmarkJudge.judgedPairs(run.voter),
        seen: {
          for (final kind in entries.keys) ...benchmarkVotes.appearances(kind),
        },
      );
      if (queue.length < run.wanted) {
        run.note = queue.isEmpty
            ? 'This model has already judged every pair in these tests.'
            : 'Only ${queue.length} pairs were left that this model hasn\'t judged.';
      }
      final views = <String, SceneLook>{};
      final unopened = <String, String>{};
      var fruitless = 0;
      while (queue.isNotEmpty && !run.stopRequested) {
        final slice = queue.take(run.perCall).toList();
        await _openJudgeScenes(run, slice, views, unopened);
        if (run.stopRequested) break;
        final ready = [
          for (final m in slice)
            if (views.containsKey(m.left.id) && views.containsKey(m.right.id)) m,
        ];
        queue.removeWhere((m) =>
            unopened.containsKey(m.left.id) || unopened.containsKey(m.right.id));
        if (ready.isEmpty) continue;
        final (voted, big) =
            await _judgeConversation(run, job, ready, views, deadline);
        queue.removeWhere(voted.contains);
        // Only what the next conversations still need stays in memory.
        final needed = {for (final m in queue) ...[m.left.id, m.right.id]};
        views.removeWhere((id, _) => !needed.contains(id));
        if (big != null) {
          if (ready.length == 1) throw ToolModelRefused(big.message);
          run
            ..perCall = judgeFewerVotes(ready.length, big)
            ..perCallNote =
                'Lowered from ${run.askedPerCall}: ${_judgeClip(big.message)}';
        } else if (voted.isEmpty && ++fruitless >= 2) {
          throw const ToolModelRefused(
              'The model answered but never cast a vote. It may not take tools well.');
        }
        benchmarkJudge.saveRun(run);
      }
      if (unopened.isNotEmpty) {
        run.note = [
          run.note,
          '${unopened.length} ${unopened.length == 1 ? 'scene' : 'scenes'} could not be '
              'opened, so ${unopened.length == 1 ? 'its' : 'their'} matches were skipped: '
              '${unopened.entries.take(3).map((e) => '${e.key} (${_judgeClip(e.value)})').join(', ')}'
              '${unopened.length > 3 ? ' and more' : ''}.',
        ].where((s) => s.isNotEmpty).join(' ');
      }
      run.status = run.stopRequested
          ? 'stopped'
          : run.votes == 0 && unopened.isNotEmpty
              ? 'failed'
              : 'done';
    } catch (e) {
      run.status = run.stopRequested ? 'stopped' : 'failed';
      if (!run.stopRequested) {
        run.note = _judgeClip('$e', 500);
        stderr.writeln('[luma] benchmark judge ${run.id}: $e');
      }
    } finally {
      run
        ..phase = ''
        ..finishedAtMs = DateTime.now().millisecondsSinceEpoch;
      _judging = null;
      try {
        benchmarkJudge.saveRun(run);
        await store.logActivity(
            'benchmark_judge',
            '${job.route.upstream.label} · ${run.model} cast ${run.votes} of '
                '${run.wanted} arena votes in ${run.conversations} '
                'conversation(s)${run.status == 'done' ? '' : ', ${run.status}'}');
      } catch (e) {
        stderr.writeln('[luma] benchmark judge ${run.id} not saved: $e');
      }
    }
  }

  static String _judgeClip(String text, [int most = 160]) =>
      text.length > most ? '${text.substring(0, most)}…' : text;

  /// One conversation over [matches]: the ones that got a vote, and why the
  /// model couldn't take the conversation, if it couldn't.
  Future<(Set<JudgeMatch>, JudgeTooBig?)> _judgeConversation(
      JudgeRun run,
      BenchmarkGenJob job,
      List<JudgeMatch> matches,
      Map<String, SceneLook> views,
      DateTime deadline) async {
    final voted = <JudgeMatch>{};
    final number = run.conversations + 1;
    late final JudgeConversation talk;
    talk = JudgeConversation(
      matches: matches,
      views: views,
      briefs: {
        for (final m in matches)
          m.kind: (
            label: kBenchmarkPrompts[m.kind]?.label ?? m.kind,
            prompt: kBenchmarkPrompts[m.kind]?.prompt ?? '',
          ),
      },
      stopped: () => run.stopRequested,
      onProgress: (what) => run.phase = what,
      ask: (messages, tools, turn) async {
        try {
          await _askToolModel(job, messages, tools, turn, deadline);
        } finally {
          await _countJudgeUsage(run, job.route, turn.usage);
        }
        run.requests++;
      },
      look: (match, entry, steps) =>
          _lookAtScene(entry.id, match.kind, steps: steps),
      onVote: (match, verdict) async {
        await _keepJudgeVote(run, number, match, verdict);
        voted.add(match);
      },
    );
    JudgeTooBig? big;
    try {
      await talk.run();
    } on JudgeTooBig catch (e) {
      big = e;
    }
    if (talk.requests > 0) run.conversations = number;
    return (voted, big);
  }

  Future<void> _countJudgeUsage(
      JudgeRun run, AiModeRoute route, AiCallUsage usage) async {
    if (usage.totalTokens <= 0) return;
    run
      ..inputTokens += usage.inputTokens
      ..outputTokens += usage.outputTokens
      ..cachedTokens += usage.cacheReadTokens;
    if (usage.costUsd case final cost?) {
      run.costUsd = (run.costUsd ?? 0) + cost;
    }
    try {
      await recordBenchmarkGenerationUsage(
          aiUsage, store.userIdByEmail, route, usage,
          feature: 'Benchmark judge');
    } catch (e) {
      stderr.writeln('[luma] benchmark judge usage not recorded: $e');
    }
  }

  Future<void> _keepJudgeVote(JudgeRun run, int conversation, JudgeMatch match,
      JudgeVerdict verdict) async {
    final at = DateTime.now().millisecondsSinceEpoch;
    var counted = false;
    final hidden = benchmarkReports.hiddenIn(match.kind);
    if (run.counted &&
        !hidden.contains(match.left.id) &&
        !hidden.contains(match.right.id)) {
      counted = await benchmarkVotes.add(
            match.kind,
            BenchmarkVote(
              userId: run.voter,
              left: match.left.id,
              right: match.right.id,
              outcome: verdict.outcome,
              atMs: at,
            ),
          ) ==
          null;
    }
    benchmarkJudge.addVote(JudgedVote(
      runId: run.id,
      conversation: conversation,
      kind: match.kind,
      left: match.left,
      right: match.right,
      verdict: verdict,
      counted: counted,
      atMs: at,
    ));
    run.votes++;
    if (verdict.leftBroken) {
      await _reportFromJudge(run, match.kind, match.left, verdict.leftNotes,
          verdict.reason);
    }
    if (verdict.rightBroken) {
      await _reportFromJudge(run, match.kind, match.right, verdict.rightNotes,
          verdict.reason);
    }
  }

  /// Puts a scene the judge found broken in the Inbox's benchmark reports. A
  /// report that can't be saved never costs the run its votes.
  Future<void> _reportFromJudge(JudgeRun run, String kind, JudgeEntry entry,
      String notes, String reason) async {
    if (benchmarkReports.hiddenIn(kind).contains(entry.id)) return;
    try {
      final (report, _) = await benchmarkReports.file(
        userId: run.voter,
        email: 'AI judge ${run.model}',
        kind: kind,
        contestant: entry.id,
        model: entry.model,
        reason: 'broken',
        note: _judgeClip(notes.isEmpty ? reason : notes,
            BenchmarkReportStore.maxNoteLength - 1),
        automatic: true,
      );
      if (report == null) return;
      await store.logActivity('benchmark_report',
          'AI judge ${run.model} reported ${entry.id} in the $kind arena');
    } catch (e) {
      stderr.writeln('[luma] benchmark judge report not saved: $e');
    }
  }

  /// Fills [views] with the opening sheets [matches] still need, two at a
  /// time; a scene that won't open goes to [unopened] with the reason.
  Future<void> _openJudgeScenes(JudgeRun run, List<JudgeMatch> matches,
      Map<String, SceneLook> views, Map<String, String> unopened) async {
    final todo = <String, String>{
      for (final m in matches)
        for (final e in [m.left, m.right])
          if (!views.containsKey(e.id) && !unopened.containsKey(e.id))
            e.id: m.kind,
    }.entries.toList();
    var next = 0;
    var done = 0;
    void tell() => run.phase = 'opening scenes ($done of ${todo.length})';
    if (todo.isNotEmpty) tell();
    Future<void> worker() async {
      while (next < todo.length && !run.stopRequested) {
        final scene = todo[next++];
        try {
          views[scene.key] = await _lookAtScene(scene.key, scene.value);
        } catch (e) {
          if (!run.stopRequested) unopened[scene.key] = _judgeLookError(e);
        }
        done++;
        if (!run.stopRequested) tell();
      }
    }

    await Future.wait([worker(), worker()]);
    // A renderer that opens nothing at all is down, not a pile of bad scenes.
    if (!run.stopRequested &&
        todo.length > 1 &&
        todo.every((s) => unopened.containsKey(s.key))) {
      throw StateError(
          'The renderer opened none of the scenes: ${unopened[todo.first.key]}');
    }
  }

  static String _judgeLookError(Object e) => switch (e) {
        HttpException(:final message) => message,
        StateError(:final message) => message,
        TimeoutException() => 'took too long',
        SocketException() => 'the renderer can\'t be reached',
        _ => '$e',
      };

  /// Has the renderer open scene [id] and carry out [steps], or walk around it
  /// when there are none. That first walk is kept until the scene changes.
  Future<SceneLook> _lookAtScene(String id, String kind,
      {List<Object?>? steps}) async {
    final scene = await aiBenchmarks.readScene(id);
    if (scene == null) throw StateError('no scene file');
    final bytes = await previewRenders.sceneForRenderer(id, scene.bytes);
    final kept = steps != null
        ? null
        : File('${benchmarkJudge.views.path}/${c.sha256.convert(bytes)}.json');
    if (kept != null && await kept.exists()) {
      try {
        final look = SceneLook.fromJson(jsonDecode(await kept.readAsString()));
        if (look != null) return look;
      } on FormatException {
        // Half a file: the renderer makes a new one.
      }
    }
    final body = utf8.encode(jsonEncode({
      'id': id,
      'kind': kind,
      'scene': base64Encode(bytes),
      'steps': steps,
    }));
    for (var tries = 0;; tries++) {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 30);
      _judgeLookClients.add(client);
      try {
        final (status, text) = await () async {
          final request = await client.postUrl(_lookEndpoint!);
          request.headers.contentType = ContentType.json;
          request.contentLength = body.length;
          request.add(body);
          final response = await request.close();
          return (
            response.statusCode,
            await response.transform(utf8.decoder).join()
          );
        }()
            // Banner renders can be ahead of it in the renderer's line.
            .timeout(const Duration(minutes: 15));
        if (status == HttpStatus.serviceUnavailable && tries < 5) {
          await Future<void>.delayed(const Duration(seconds: 10));
          continue;
        }
        Object? answer;
        try {
          answer = jsonDecode(text);
        } on FormatException {
          // Said below.
        }
        final look = status == HttpStatus.ok ? SceneLook.fromJson(answer) : null;
        if (look == null) {
          throw HttpException(answer is Map && answer['message'] is String
              ? answer['message'] as String
              : status == HttpStatus.notFound
                  ? 'the renderer is too old for the judge; rebuild it'
                  : 'the renderer answered with HTTP $status');
        }
        // A walk that was cut short is worth another try next time.
        if (kept != null && !look.cut) {
          await kept.parent.create(recursive: true);
          await atomicWriteString(kept.path, jsonEncode(look.toJson()));
        }
        return look;
      } finally {
        _judgeLookClients.remove(client);
        client.close(force: true);
      }
    }
  }
}

/// The Tests tab's judge card: what it does, its buttons, and its last runs.
String _jdCardHtml() => '<div class="card">'
    '${Api._cardHead('scan', 'AI judge')}'
    '<div class="maint-desc" tabindex="0">Lets a model vote in the arena. It '
    'gets two entries of a test without their names, walks around in both, '
    'presses their buttons, and picks the better one. One conversation holds '
    'up to $kJudgeMaxVotesPerCall votes, so a vote is never a call of its own. '
    'Every vote is kept with the reason behind it.</div>'
    '<div class="maint-actions">'
    '<button id="jdOpenBtn" type="button" class="btn btn-primary">'
    '${Api._ico('sparkles')}Let a model vote…</button>'
    '<button id="jdVotesBtn" type="button" class="btn btn-ghost">'
    'Votes and reasons…</button></div>'
    '<div id="jdRuns" class="bg-runs" aria-live="polite"></div>'
    '<div id="jdRunsStatus" class="maint-status" role="status"></div>'
    '$_jdDialogsHtml</div>';

String get _jdDialogsHtml => '<dialog id="jdDialog" class="bn-dialog bg-dialog" '
    'aria-labelledby="jdTitle"><form id="jdForm" novalidate>'
    '<div class="bn-dlg-head"><div><h2 id="jdTitle">Let a model vote</h2>'
    '<div class="bn-dlg-sub">Blind, on one of the server\'s keys. It never '
    'gets the same pair twice.</div></div>'
    '<button type="button" class="bn-icon-btn" data-close aria-label="Close">'
    '${Api._bnCloseIcon}</button></div>'
    '<div class="bg-body">'
    '<div class="bm-grid bg-entry">'
    '<label class="bm-field"><span>Provider</span>'
    '<select id="jdKey" class="bn-input"></select></label>'
    '<label class="bm-field"><span>Reasoning</span>'
    '<select id="jdEffort" class="bn-input"></select></label>'
    '<label class="bm-field bm-wide"><span>AI model '
    '<span class="muted">(search the list, or type an ID; it has to see '
    'pictures and use tools)</span></span>'
    '<input id="jdModel" class="bn-input" list="jdModels" maxlength="200" '
    'spellcheck="false" autocomplete="off" placeholder="vendor/model-name">'
    '<datalist id="jdModels"></datalist></label>'
    '<label class="bm-field"><span>Votes</span>'
    '<input id="jdVotes" class="bn-input" type="number" min="1" '
    'max="$kJudgeMaxVotes" value="$kJudgeMaxVotesPerCall" inputmode="numeric">'
    '</label>'
    '<label class="bm-field"><span>Votes per conversation</span>'
    '<input id="jdPerCall" class="bn-input" type="number" min="1" '
    'max="$kJudgeMaxVotesPerCall" value="$kJudgeMaxVotesPerCall" '
    'inputmode="numeric" aria-describedby="jdPlan"></label></div>'
    '<div id="jdPlan" class="muted" aria-live="polite"></div>'
    '<div><div class="bg-prov-head"><span id="jdKindsLabel">Tests</span>'
    '<span id="jdKindsNote" class="muted"></span></div>'
    '<div id="jdKinds" class="bg-efforts" role="group" '
    'aria-labelledby="jdKindsLabel"></div></div>'
    '<label class="bg-skip" style="margin-left:0">'
    '<input id="jdCounted" type="checkbox" checked>Count these votes in the '
    'arena ranking, in the app and on the website</label>'
    '</div>'
    '<div class="bn-dlg-foot"><span id="jdStatus" class="bn-foot-note" '
    'role="status"></span>'
    '<button type="button" class="btn btn-ghost" data-close>Cancel</button>'
    '<button id="jdStart" type="submit" class="btn btn-primary">Start voting'
    '</button></div></form></dialog>'
    '<dialog id="jdVotesDialog" class="bn-dialog bg-dialog" '
    'aria-labelledby="jdVotesTitle">'
    '<div class="bn-dlg-head"><div><h2 id="jdVotesTitle">Votes and reasons</h2>'
    '<div id="jdVotesSub" class="bn-dlg-sub"></div></div>'
    '<button type="button" class="bn-icon-btn" data-close aria-label="Close">'
    '${Api._bnCloseIcon}</button></div>'
    '<div class="jd-tools"><select id="jdFilterKind" class="bn-input" '
    'aria-label="Test"></select>'
    '<input id="jdFilterText" class="bn-input" type="search" maxlength="100" '
    'placeholder="Search a model or a word in the reasons" '
    'aria-label="Search votes" autocomplete="off"></div>'
    '<div id="jdVoteList" class="jd-votes" tabindex="0"></div>'
    '</dialog>';

const _jdCss = r'''
#jdForm .bg-body>*{flex:none}
#jdForm .bm-grid{overflow:visible}
#jdStatus:empty{display:none}
#jdForm .bn-dlg-foot{justify-content:flex-end}
.jd-tools{display:flex;flex-wrap:wrap;gap:10px;padding:4px 22px 12px}
.jd-tools input{flex:1 1 240px}
.jd-votes{overflow:auto;min-height:120px;padding:0 22px 20px;display:flex;flex-direction:column;gap:10px}
.jd-vote{background:#12101e;border:1px solid #241e36;border-radius:12px;padding:12px 14px}
.jd-vote h3{margin:0 0 4px;font-size:13.5px;font-weight:600;line-height:1.45}
.jd-vote h3 span{color:#9b94b3;font-weight:400}
.jd-vote p{margin:8px 0 0;font-size:13px;line-height:1.55;color:#d8d2ec;overflow-wrap:anywhere;max-width:75ch}
.jd-vote dl{margin:8px 0 0;display:grid;grid-template-columns:repeat(auto-fit,minmax(230px,1fr));gap:8px 18px;font-size:12.5px;line-height:1.5;color:#c5bed9}
.jd-vote dt{color:#9b94b3;overflow-wrap:anywhere}
.jd-vote dd{margin:0;overflow-wrap:anywhere}
.jd-votes .btn{align-self:center;flex:none}
.jd-bar{grid-column:1/-1;height:4px;border-radius:99px;background:#241f38;overflow:hidden}
.jd-bar i{display:block;height:100%;border-radius:99px;background:#8a7ee0;transition:width .3s}
@media (prefers-reduced-motion:reduce){.jd-bar i{transition:none}}
@media (max-width:700px){.jd-tools,.jd-votes{padding-left:14px;padding-right:14px}}
''';

const _jdScript = r'''
(function () {
  const $ = (id) => document.getElementById(id);
  const dlg = $('jdDialog'), votesDlg = $('jdVotesDialog'), runsBox = $('jdRuns');
  if (!dlg || typeof dlg.showModal !== 'function') return;
  const key = $('jdKey'), effort = $('jdEffort'), model = $('jdModel'), votes = $('jdVotes');
  const perCall = $('jdPerCall'), status = $('jdStatus'), start = $('jdStart'), list = $('jdVoteList');
  const data = $('aiPickerData');
  const models = data ? JSON.parse(data.textContent) : [];
  const picked = new Set();
  let state = null, timer = null, filterRun = '', shown = [], total = 0, asked = 0;
  const esc = (v) => String(v == null ? '' : v).replace(/[&<>"']/g, (c) => '&#' + c.charCodeAt(0) + ';');
  const read = (r) => r.text().then((t) => {
    if (r.redirected && /\/admin\/login/.test(r.url)) return { message: 'Your admin session expired. Reload and sign in again.' };
    try { return JSON.parse(t); } catch (_) { return { message: 'The server answered with HTTP ' + r.status + '.' }; }
  });
  const get = (url) => fetch(url, { credentials: 'same-origin' }).then(read);
  const post = (url, body) => fetch(url, { method: 'POST', credentials: 'same-origin',
    headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body || {}) }).then(read);
  const count = (n, one) => n.toLocaleString() + ' ' + one + (n === 1 ? '' : 's');
  const money = (v) => '$' + (v >= 1 ? v.toFixed(2) : v >= 0.01 ? v.toFixed(3) : v ? v.toPrecision(2) : '0');
  const running = () => ((state && state.runs) || []).find((r) => r.status === 'running');

  function renderRuns() {
    const runs = ((state && state.runs) || []).slice(0, 6);
    runsBox.innerHTML = runs.map((r) => {
      const going = r.status === 'running';
      const badge = { running: ['warn', 'voting'], done: ['ok', 'done'], failed: ['err', 'failed'], stopped: ['warn', 'stopped'] }[r.status];
      const facts = [count(r.votes, 'vote') + ' of ' + r.wanted,
        r.conversations ? count(r.conversations, 'conversation') + ', ' + count(r.requests, 'request') : '',
        r.inputTokens ? (r.inputTokens + r.outputTokens).toLocaleString() + ' tokens' : '',
        r.costUsd != null ? money(r.costUsd) : ''].filter(Boolean).join(' · ');
      return '<div class="bg-run' + (r.status === 'failed' ? ' is-failed' : r.status === 'done' ? ' is-done' : '') + '" data-id="' + esc(r.id) + '">'
        + '<div><div class="bg-run-name">' + esc(r.model) + (r.effort ? ' <span class="badge">' + esc(r.effort) + '</span>' : '')
        + ' <span class="badge ' + badge[0] + '">' + badge[1] + '</span>' + (r.counted ? '' : ' <span class="badge">not in the ranking</span>') + '</div>'
        + '<div class="bg-run-meta">' + esc(r.upstreamLabel) + ' · ' + esc(new Date(r.startedAtMs).toLocaleString()) + '</div></div>'
        + '<div class="bg-run-actions">'
        + (going ? '<button type="button" class="btn btn-ghost btn-sm" data-stop>Stop</button>' : '')
        + (r.votes ? '<button type="button" class="btn btn-ghost btn-sm" data-reasons>Reasons</button>' : '')
        + (going ? '' : '<button type="button" class="btn btn-ghost btn-sm" data-del>Delete</button>') + '</div>'
        + '<div class="bg-run-line">' + esc(facts) + (going && r.phase ? ' · ' + esc(r.phase) : '') + '</div>'
        + (r.perCallNote ? '<div class="bg-run-meta">Up to ' + count(r.perCall, 'vote') + ' per conversation. ' + esc(r.perCallNote) + '</div>' : '')
        + (r.note ? '<div class="' + (r.status === 'failed' ? 'bg-run-err' : 'bg-run-meta') + '">' + esc(r.note) + '</div>' : '')
        + (going ? '<div class="jd-bar" role="progressbar" aria-label="Votes cast" aria-valuemin="0" aria-valuemax="' + r.wanted
          + '" aria-valuenow="' + r.votes + '"><i style="width:' + Math.round(r.votes / r.wanted * 100) + '%"></i></div>' : '')
        + '</div>';
    }).join('');
  }
  function load() {
    clearTimeout(timer);
    return get('/admin/benchmarks/judge').then((s) => {
      if (!s.runs) { $('jdRunsStatus').textContent = s.message || 'Could not load the judge.'; return; }
      state = s;
      $('jdRunsStatus').textContent = '';
      renderRuns();
      if (running()) timer = setTimeout(load, document.hidden ? 10000 : 2500);
    }).catch(() => { if (running()) timer = setTimeout(load, 10000); });
  }

  function sync() {
    const n = Math.max(0, Math.floor(Number(votes.value) || 0)), per = Math.max(1, Math.floor(Number(perCall.value) || 1));
    const each = Math.min(n, per), talks = n ? Math.ceil(n / per) : 0;
    $('jdPlan').textContent = n
      ? (talks === 1 ? 'All ' + count(n, 'vote') + ' in one conversation' : count(n, 'vote') + ' in ' + talks + ' conversations of up to ' + each)
        + ', usually two to four requests' + (talks === 1 ? '' : ' each') + '. A model with less room gets fewer per conversation by itself.'
      : '';
    $('jdKindsNote').textContent = picked.size ? count(picked.size, 'test') + ' picked' : 'None picked means all of them';
    $('jdKinds').querySelectorAll('[data-kind]').forEach((b) => b.setAttribute('aria-checked', String(picked.has(b.dataset.kind))));
  }
  function fillModels() {
    $('jdModels').innerHTML = models.filter((m) => m.upstream === key.value && m.vision !== false && !/:batch$/.test(m.id)).map((m) =>
      '<option value="' + esc(m.id) + '">' + esc(m.name || m.id) + (m.free ? ' (free)' : '') + '</option>').join('');
  }
  $('jdOpenBtn').addEventListener('click', () => {
    status.textContent = '';
    dlg.showModal();
    sync();
    Promise.all([get('/admin/benchmarks/generate'), load()]).then(([s]) => {
      if (!s.keys || !state) { status.textContent = s.message || 'Could not load the keys.'; return; }
      const usable = s.keys.filter((k) => k.configured && k.upstream !== 'agent');
      const keepKey = key.value, keepEffort = effort.value;
      key.innerHTML = usable.map((k) => '<option value="' + esc(k.upstream) + '">' + esc(k.label) + '</option>').join('');
      if (usable.some((k) => k.upstream === keepKey)) key.value = keepKey;
      effort.innerHTML = s.efforts.map((e) => '<option value="' + esc(e.value) + '">' + esc(e.label) + '</option>').join('');
      effort.value = keepEffort;
      $('jdKinds').innerHTML = state.kinds.map((k) => '<button type="button" class="bg-chip" role="checkbox" data-kind="' + esc(k.kind) + '">'
        + esc(k.label) + '<span class="bg-chip-note">' + k.entries + '</span></button>').join('');
      status.textContent = state.problem || (usable.length ? '' : 'The server has no AI keys set. Add one to its environment first.');
      start.disabled = !!state.problem || !usable.length;
      fillModels();
      sync();
    }).catch(() => { status.textContent = 'Could not load the keys and tests.'; });
  });
  $('jdKinds').addEventListener('click', (e) => {
    const b = e.target.closest('[data-kind]');
    if (!b) return;
    if (!picked.delete(b.dataset.kind)) picked.add(b.dataset.kind);
    sync();
  });
  key.addEventListener('change', () => { model.value = ''; fillModels(); });
  [votes, perCall].forEach((i) => i.addEventListener('input', sync));
  $('jdForm').addEventListener('submit', (e) => {
    e.preventDefault();
    if (!model.value.trim()) { status.textContent = 'Pick an AI model.'; model.focus(); return; }
    if (!votes.checkValidity() || !votes.value) { status.textContent = 'Votes goes from 1 to ' + votes.max + '.'; votes.focus(); return; }
    if (!perCall.checkValidity() || !perCall.value) { status.textContent = 'One conversation holds 1 to ' + perCall.max + ' votes.'; perCall.focus(); return; }
    start.disabled = true;
    status.textContent = 'Starting…';
    post('/admin/benchmarks/judge/run', { upstream: key.value, model: model.value.trim(), effort: effort.value,
      votes: Number(votes.value), perCall: Number(perCall.value), kinds: [...picked], counted: $('jdCounted').checked }).then((r) => {
      start.disabled = false;
      if (!r.ok) { status.textContent = r.message || 'Could not start.'; return; }
      dlg.close();
      load();
    }).catch(() => { start.disabled = false; status.textContent = 'Could not start (network error).'; });
  });
  runsBox.addEventListener('click', (e) => {
    const card = e.target.closest('[data-id]');
    if (!card) return;
    const id = card.dataset.id, run = state.runs.find((r) => r.id === id);
    if (e.target.closest('[data-stop]')) {
      e.target.disabled = true;
      post('/admin/benchmarks/judge/stop').then(load);
    } else if (e.target.closest('[data-reasons]')) openVotes(run);
    else if (e.target.closest('[data-del]')) {
      if (!confirm('Delete this run of ' + run.model + '? Its ' + count(run.votes, 'vote') + ' and the reasons go, also from the arena ranking.')) return;
      e.target.disabled = true;
      post('/admin/benchmarks/judge/runs/' + encodeURIComponent(id) + '/delete').then((r) => {
        return load().then(() => { if (!r.ok) $('jdRunsStatus').textContent = r.message || 'Could not delete it.'; });
      });
    }
  });

  function voteHtml(v) {
    const a = esc(v.leftModel), b = esc(v.rightModel);
    const head = v.outcome === 'tie' ? a + ' <span>tied with</span> ' + b
      : v.outcome === 'left' ? a + ' <span>beat</span> ' + b : b + ' <span>beat</span> ' + a;
    const side = (name, notes) => '<div><dt>' + name + '</dt><dd>' + esc(notes) + '</dd></div>';
    return '<article class="jd-vote"><h3>' + head + '</h3><div class="bg-run-meta">'
      + [esc(v.kindLabel), 'judged by ' + esc(v.judge) + (v.effort ? ' (' + esc(v.effort) + ')' : ''),
        v.confidence ? esc(v.confidence) + ' confidence' : '', count(v.looks, 'extra look'), esc(new Date(v.atMs).toLocaleString())].filter(Boolean).join(' · ')
      + '</div><p>' + esc(v.reason) + '</p><dl>' + side('A: ' + a, v.leftNotes) + side('B: ' + b, v.rightNotes) + '</dl></article>';
  }
  function loadVotes(more) {
    const turn = ++asked;
    if (!more) { shown = []; list.innerHTML = '<div class="muted">Loading…</div>'; }
    get('/admin/benchmarks/judge/votes?' + new URLSearchParams({ run: filterRun, kind: $('jdFilterKind').value,
      q: $('jdFilterText').value, offset: shown.length })).then((r) => {
      if (turn !== asked) return;
      if (!r.votes) { list.innerHTML = '<div class="muted">' + esc(r.message || 'Could not load the votes.') + '</div>'; return; }
      shown = shown.concat(r.votes);
      total = r.total;
      list.innerHTML = shown.length ? shown.map(voteHtml).join('')
        + (shown.length < total ? '<button type="button" class="btn btn-ghost btn-sm" data-more>Show more (' + (total - shown.length) + ')</button>' : '')
        : '<div class="muted">' + ($('jdFilterText').value || $('jdFilterKind').value ? 'No votes match.' : 'No votes yet. "Let a model vote" makes the first ones.') + '</div>';
    }).catch(() => { if (turn === asked) list.innerHTML = '<div class="muted">Could not load the votes.</div>'; });
  }
  function openVotes(run) {
    filterRun = run ? run.id : '';
    $('jdVotesSub').textContent = run ? 'The run of ' + run.model + ' on ' + new Date(run.startedAtMs).toLocaleString() : 'From every run';
    $('jdFilterText').value = '';
    $('jdFilterKind').innerHTML = '<option value="">All tests</option>' + ((state && state.kinds) || []).map((k) =>
      '<option value="' + esc(k.kind) + '">' + esc(k.label) + '</option>').join('');
    votesDlg.showModal();
    loadVotes();
  }
  $('jdVotesBtn').addEventListener('click', () => openVotes(null));
  $('jdFilterKind').addEventListener('change', () => loadVotes());
  let typing = null;
  $('jdFilterText').addEventListener('input', () => { clearTimeout(typing); typing = setTimeout(() => loadVotes(), 250); });
  list.addEventListener('click', (e) => { if (e.target.closest('[data-more]')) { e.target.disabled = true; loadVotes(true); } });
  [dlg, votesDlg].forEach((d) => d.addEventListener('click', (e) => {
    if (e.target.closest('[data-close]') || e.target === d) d.close();
  }));
  load();
})();
''';
