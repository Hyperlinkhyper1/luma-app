part of 'api.dart';

/// The admin dashboard's Tests tab: the school test (see `school_test.dart`)
/// run against any provider and model, with the server's key or one pasted
/// for that run only.
extension SchoolTestsApi on Api {
  static const _maxTokens = kClassroomMaxTokens;

  /// The suite, whether it is the operator's own, and every run.
  Future<Response> _adminSchoolTestsState(Request request) async {
    String? suiteError;
    var caseCount = 0;
    try {
      caseCount = SchoolTestSuite.parse(schoolTests.suiteText).cases.length;
    } on FormatException catch (e) {
      suiteError = e.message;
    }
    return jsonResponse(200, {
      'suite': schoolTests.suiteText,
      'customSuite': schoolTests.customSuite,
      'cases': caseCount,
      if (suiteError != null) 'suiteError': suiteError,
      'running': schoolTests.running?.id,
      'runs': [for (final r in schoolTests.runs) r.summaryJson()],
    });
  }

  /// One run with every case's result.
  Future<Response> _adminSchoolTestsRunDetail(Request request) async {
    final run = schoolTests.run(request.params['id'] ?? '');
    if (run == null) {
      return errorResponse(404, 'not_found', 'No run with that id.');
    }
    return jsonResponse(200, run.toJson());
  }

  /// Starts a run of the saved suite against the posted provider and model.
  /// A pasted `apiKey` is used for this run's calls and nothing else: it is
  /// held in memory until the run ends and never written anywhere.
  Future<Response> _adminSchoolTestsStart(Request request) async {
    Map<String, dynamic> body;
    try {
      body = await Api._readJson(request);
    } on FormatException {
      return errorResponse(400, 'bad_request', 'Malformed request.');
    }
    final upstream = AiUpstream.parse(
        body['upstream'] is String ? body['upstream'] as String : null);
    if (upstream == null) {
      return errorResponse(400, 'bad_request', 'Choose a valid provider.');
    }
    final model =
        body['model'] is String ? (body['model'] as String).trim() : '';
    if (!isValidAiModelId(model)) {
      return errorResponse(400, 'bad_request', 'Enter a valid model ID.');
    }
    final effort = body['reasoningEffort'] ?? '';
    if (effort is! String || !kAiReasoningEfforts.contains(effort)) {
      return errorResponse(
          400, 'bad_request', 'Choose a valid reasoning effort.');
    }
    final rawKey =
        body['apiKey'] is String ? (body['apiKey'] as String).trim() : '';
    final apiKey = rawKey.isEmpty ? null : rawKey;
    if (apiKey != null) {
      if (schoolTestKeyProblem(upstream, apiKey) case final problem?) {
        return errorResponse(400, 'bad_key', problem);
      }
    }
    if (apiKey == null && !config.configuredAiUpstreams.contains(upstream)) {
      return errorResponse(409, 'no_key',
          'The server has no ${upstream.label} key. Paste one to run the test with it.');
    }
    AiModeRoute? judge;
    final judgeModel = body['judgeModel'] is String
        ? (body['judgeModel'] as String).trim()
        : '';
    if (judgeModel.isNotEmpty) {
      final judgeUpstream = AiUpstream.parse(body['judgeUpstream'] is String
          ? body['judgeUpstream'] as String
          : null);
      if (judgeUpstream == null) {
        return errorResponse(
            400, 'bad_request', 'Choose a valid provider for the judge.');
      }
      if (!isValidAiModelId(judgeModel)) {
        return errorResponse(
            400, 'bad_request', 'Enter a valid model ID for the judge.');
      }
      final sharesKey = apiKey != null && judgeUpstream == upstream;
      if (!sharesKey && !config.configuredAiUpstreams.contains(judgeUpstream)) {
        return errorResponse(409, 'no_key',
            'The server has no ${judgeUpstream.label} key for the judge. Pick a judge on the same provider as the pasted key, or one the server has a key for.');
      }
      judge = AiModeRoute(judgeUpstream, judgeModel);
    }
    if (schoolTests.running != null) {
      return errorResponse(
          409, 'busy', 'A test is already running. Stop it or wait for it.');
    }
    final SchoolTestSuite suite;
    try {
      suite = SchoolTestSuite.parse(schoolTests.suiteText);
    } on FormatException catch (e) {
      return errorResponse(
          400, 'bad_suite', 'Fix the test prompts first: ${e.message}');
    }
    final route = AiModeRoute(upstream, model,
        reasoningEffort: effort.isEmpty ? null : effort);
    final now = DateTime.now().millisecondsSinceEpoch;
    final run = SchoolTestRun(
      id: DateTime.now().microsecondsSinceEpoch.toRadixString(36),
      route: route,
      ownKey: apiKey != null,
      keyHint: apiKey == null ? null : schoolTestKeyHint(apiKey),
      startedAtMs: now,
      total: suite.cases.length,
      judge: judge,
    );
    await schoolTests.add(run);
    unawaited(_runSchoolTest(run, suite, apiKey));
    return jsonResponse(200, run.summaryJson());
  }

  Future<void> _runSchoolTest(
      SchoolTestRun run, SchoolTestSuite suite, String? apiKey) async {
    String scrub(String s) {
      final clean = apiKey == null ? s : s.replaceAll(apiKey, '•••');
      final flat = clean.replaceAll(RegExp(r'\s+'), ' ').trim();
      return flat.length > 300 ? '${flat.substring(0, 300)}…' : flat;
    }

    Future<SchoolTestReply> callRoute(AiModeRoute route, String? key,
        List<Map<String, String>> messages, double temperature) async {
      final upstreamBody = Api._aiUpstreamBody({
        'messages': messages,
        'max_tokens': _maxTokens,
        'temperature': temperature,
      }, route, maxTokensCap: kClassroomMaxTokens);
      final (status, responseBody) =
          await _callAiUpstream(route, upstreamBody, apiKey: key);
      var tokens = 0;
      String? content;
      String? error;
      String? finish;
      try {
        final decoded = jsonDecode(responseBody);
        if (decoded is Map) {
          tokens = (decoded['usage']?['total_tokens'] as num?)?.toInt() ?? 0;
          content = decoded['choices']?[0]?['message']?['content'] as String?;
          finish = decoded['choices']?[0]?['finish_reason'] as String?;
          final upstreamError = decoded['error'];
          if (upstreamError is Map) {
            error = upstreamError['message']?.toString();
          } else if (upstreamError is String) {
            error = upstreamError;
          }
        }
      } catch (_) {}
      if (status != HttpStatus.ok) {
        final refused =
            status == HttpStatus.unauthorized || status == HttpStatus.forbidden;
        return SchoolTestReply(
            tokens: tokens,
            fatal: refused,
            error: scrub('HTTP $status${error == null ? '' : ': $error'}'
                '${refused ? ' — ${route.upstream.label} refused the '
                    '${key == null ? 'server\'s' : 'pasted'} key' : ''}'));
      }
      if (finish == 'length') {
        // The classroom retries this once at low effort, so the test does
        // the same: a run then measures what a student would get.
        final retry = classroomLowEffortRetry(route);
        if (retry != null && route.reasoningEffort != 'low') {
          final second = await callRoute(retry, key, messages, temperature);
          return SchoolTestReply(
              content: second.content,
              tokens: tokens + second.tokens,
              fatal: second.fatal,
              error: second.error);
        }
        return SchoolTestReply(
            content: content == null || content.trim().isEmpty ? null : content,
            tokens: tokens,
            error: 'Ran out of tokens while thinking '
                '($_maxTokens-token cap) before finishing the answer.');
      }
      final empty = content == null || content.trim().isEmpty;
      return SchoolTestReply(
          content: empty ? null : content,
          tokens: tokens,
          error: empty ? 'Empty reply.' : null);
    }

    Future<SchoolTestReply> call(List<Map<String, String>> messages,
            {required double temperature}) =>
        callRoute(run.route, apiKey, messages, temperature);
    final judge = run.judge;
    final judgeKey =
        judge != null && judge.upstream == run.route.upstream ? apiKey : null;

    var lastSave = DateTime.now();
    try {
      await runSchoolTestSuite(
        run,
        suite,
        classroomConfig.config.effectiveInstructions,
        call,
        judge: judge == null
            ? null
            : (messages, {required temperature}) =>
                callRoute(judge, judgeKey, messages, temperature),
        onProgress: () async {
          if (DateTime.now().difference(lastSave).inSeconds < 3) return;
          lastSave = DateTime.now();
          await schoolTests.persist();
        },
      );
      run.status = run.note != null
          ? 'failed'
          : (run.stopRequested ? 'stopped' : 'done');
    } catch (e) {
      stderr.writeln('[luma] school test ${run.id} failed: ${scrub('$e')}');
      run.status = 'stopped';
    }
    run.finishedAtMs = DateTime.now().millisecondsSinceEpoch;
    await schoolTests.persist();
    await store.logActivity(
        'school_test_run',
        '${run.route.upstream.label} · ${run.route.model}: '
            '${run.score.toStringAsFixed(1)}% over ${run.results.length}/'
            '${run.total} cases${run.ownKey ? ' (own key)' : ''}'
            '${run.status == 'done' ? '' : ', ${run.status}'}');
  }

  Future<Response> _adminSchoolTestsStop(Request request) async {
    final run = schoolTests.running;
    if (run == null) return jsonResponse(200, {'ok': true, 'running': false});
    run.stopRequested = true;
    return jsonResponse(200, {'ok': true, 'running': true, 'id': run.id});
  }

  /// Saves the operator's cases, or `{"reset": true}` for the starter set.
  Future<Response> _adminSchoolTestsSuite(Request request) async {
    Map<String, dynamic> body;
    try {
      body = await Api._readJson(request);
    } on FormatException {
      return errorResponse(400, 'bad_request', 'Malformed request.');
    }
    try {
      if (body['reset'] == true) {
        await schoolTests.saveSuite(null);
      } else {
        final text = body['suite'];
        if (text is! String) {
          return errorResponse(400, 'bad_request', 'Send the test prompts.');
        }
        await schoolTests.saveSuite(text);
      }
    } on FormatException catch (e) {
      return errorResponse(400, 'bad_suite', e.message);
    }
    return jsonResponse(200, {
      'ok': true,
      'cases': SchoolTestSuite.parse(schoolTests.suiteText).cases.length,
      'customSuite': schoolTests.customSuite,
      'suite': schoolTests.suiteText,
    });
  }

  Future<Response> _adminSchoolTestsDelete(Request request) async {
    final deleted = await schoolTests.delete(request.params['id'] ?? '');
    if (!deleted) {
      return errorResponse(404, 'not_found', 'No finished run with that id.');
    }
    return jsonResponse(200, {'ok': true});
  }

  /// The Tests tab's school test card: model picker, results and prompts.
  String _adminSchoolTestsCard() {
    String esc(String s) => Api._htmlEscape(s).replaceAll('"', '&quot;');
    final configured = config.configuredAiUpstreams;
    final classroom = _aiClassroomRoute();
    final upstream = classroom?.upstream ??
        (configured.isEmpty ? AiUpstream.openrouter : configured.first);
    final upstreamOptions = AiUpstream.modeUpstreams.map((u) {
      final hasKey = configured.contains(u);
      return '<option value="${u.name}"${u == upstream ? ' selected' : ''}>'
          '${esc(u.label)}${hasKey ? '' : ' (no server key)'}</option>';
    }).join();
    final effortOptions = kAiReasoningEfforts.map((r) {
      final label = r.isEmpty ? 'Default' : r;
      return '<option value="$r"'
          '${(classroom?.reasoningEffort ?? '') == r ? ' selected' : ''}>'
          '$label</option>';
    }).join();
    return '<style>'
        '.st-form{display:grid;grid-template-columns:minmax(150px,1fr) '
        'minmax(220px,2fr) minmax(120px,.8fr) minmax(200px,1.6fr) auto;'
        'gap:10px;align-items:end}'
        '.st-form label{display:block;font-size:11px;letter-spacing:.05em;'
        'text-transform:uppercase;color:#8d86a8;margin-bottom:6px}'
        '.st-form select,.st-form input,.st-suite textarea{width:100%;'
        'background:#1a1530;color:#ece8f7;border:1px solid #2d2645;'
        'border-radius:9px;padding:8px 10px;font:13px inherit;outline:none;'
        'box-sizing:border-box}'
        '.st-form input{font-family:ui-monospace,Consolas,monospace;font-size:12.5px}'
        '.st-form select:focus,.st-form input:focus,.st-suite textarea:focus'
        '{border-color:#8a7ee0}'
        '.st-suite textarea{min-height:340px;resize:vertical;'
        'font:12px/1.5 ui-monospace,Consolas,monospace}'
        '.st-score{font:600 22px ui-monospace,Consolas,monospace}'
        '.st-score.good{color:#7ee08a}.st-score.mid{color:#e0c87e}'
        '.st-score.bad{color:#e07e7e}'
        '.st-kinds{font-size:12px;color:#c5bed9;white-space:nowrap}'
        '.st-detail td{background:#151122}'
        '.st-detail table td{font-size:12px;vertical-align:top;'
        'overflow-wrap:anywhere}'
        '.st-best{font-size:10.5px;margin-left:6px}'
        '.st-lvl{font-family:ui-monospace,Consolas,monospace}'
        '.st-lvl.good{color:#7ee08a}.st-lvl.mid{color:#e0c87e}.st-lvl.bad{color:#e07e7e}'
        '.st-detail td.nowrap{white-space:nowrap}'
        '.st-judge{margin-top:10px;grid-template-columns:minmax(150px,1fr) minmax(220px,2fr) 3fr}'
        '.st-note{font-size:11.5px;color:#a9a0c3;margin-top:4px}'
        '.st-group-label{font-size:12px;font-weight:600;color:#c5bed9;'
        'margin:16px 0 8px}'
        '.st-judge{margin-top:0;padding-top:0}'
        '.st-form{background:#12101e;border:1px solid #221c33;'
        'border-radius:12px;padding:12px 14px}'
        '@media (max-width:900px){.st-form,.st-judge{grid-template-columns:1fr}'
        '.st-judge .muted{grid-column:auto!important}}'
        '</style>'
        '<div class="card">'
        '${Api._cardHead('clipboard', 'School test')}'
        '<div class="maint-desc" tabindex="0">Runs your test prompts against one provider '
        'and model and scores how well it would do as the classroom tutor. '
        'Answers with a number or an option letter are checked by the '
        'server, not by the model; grading cases compare the model\'s '
        'verdict with yours (half a point when it is one step off), and '
        '"harsh" counts right answers it marked wrong. Every case has a '
        'difficulty from 1 to 8 and counts that many times, so the hard cases '
        'decide the score. Grading and question '
        'cases use the classroom tutor\'s live instructions from the '
        'Assistant tab. Paste an API key to run a model on a key the server '
        'doesn\'t have, or on your own account; the key is used for that run '
        'only and is never saved.</div>'
        '<div class="st-group-label">Model under test</div>'
        '<div class="st-form">'
        '<div><label for="stUpstream">Provider</label>'
        '<select id="stUpstream">$upstreamOptions</select></div>'
        '<div><label for="stModel">Model</label>'
        '<input id="stModel" type="text" list="ai-dl-${upstream.name}" '
        'value="${esc(classroom?.model ?? '')}" maxlength="200" '
        'spellcheck="false" autocomplete="off" placeholder="model id"></div>'
        '<div><label for="stEffort">Reasoning</label>'
        '<select id="stEffort">$effortOptions</select></div>'
        '<div><label for="stKey">API key (optional)</label>'
        '<input id="stKey" name="st-provider-key" type="password" '
        'autocomplete="new-password" data-1p-ignore data-lpignore="true" '
        'data-bwignore data-form-type="other" '
        'spellcheck="false" placeholder="Use the server\'s key"></div>'
        '<div style="display:flex;gap:6px">'
        '<button id="stRunBtn" type="button" class="btn btn-primary">Run test</button>'
        '<button id="stStopBtn" type="button" class="btn btn-ghost" hidden>Stop</button>'
        '</div>'
        '</div>'
        '<div class="st-group-label">Judge</div>'
        '<div class="st-form st-judge">'
        '<div><label for="stJudgeUpstream">Judge provider</label>'
        '<select id="stJudgeUpstream">$upstreamOptions</select></div>'
        '<div><label for="stJudgeModel">Judge model (for L7–L8)</label>'
        '<input id="stJudgeModel" type="text" list="ai-dl-${upstream.name}" '
        'maxlength="200" spellcheck="false" autocomplete="off" '
        'placeholder="a strong model; blank skips judged cases"></div>'
        '<div class="muted" style="font-size:11.5px;grid-column:span 3">'
        'The judge solves each written question itself and rates the '
        'feedback. Pick a model stronger than the one you test. It uses the '
        'server\'s key, or the pasted key when it is on the same provider.'
        '</div>'
        '</div>'
        '<div id="stStatus" class="maint-status" style="margin-top:12px" '
        'aria-live="polite"></div>'
        '<div id="stProgress" class="bn-progress" hidden>'
        '<div class="bn-progress-head"><span id="stProgressLabel"></span></div>'
        '<div class="bn-bar" role="progressbar" aria-label="School test progress" '
        'aria-valuemin="0" aria-valuemax="100" aria-valuenow="0" id="stBar">'
        '<div id="stBarFill" class="bn-bar-fill"></div></div>'
        '</div>'
        '<div style="overflow-x:auto;margin-top:14px">'
        '<table><thead><tr><th>When</th><th>Model</th><th>Score</th>'
        '<th>By kind</th><th>By level</th><th>Harsh</th><th>Flaky</th><th>Errors</th><th>Tokens</th>'
        '<th>Avg time</th><th></th></tr></thead>'
        '<tbody id="stRuns"><tr><td colspan="11" class="muted">Loading…</td></tr>'
        '</tbody></table></div>'
        '</div>'
        '<details class="card fold st-suite">'
        '<summary>${Api._cardHead('code', 'Test prompts', extra: '<span '
            'id="stSuiteBadge" class="badge"></span>')}</summary>'
        '<div class="fold-body">'
        '<div class="maint-desc" tabindex="0">The cases every run goes through, as JSON. '
        'Each case has an <code>id</code>, a <code>kind</code> and a '
        '<code>lesson</code> (country, school, year, level, subject, '
        'publisher, chapter, paragraph, topic). '
        '<code>answer</code> cases add a <code>question</code>, optional '
        '<code>choices</code> and an <code>expect</code> with one of '
        '<code>number</code> (plus optional <code>tolerance</code>), '
        '<code>choice</code> (the option letter) or <code>accept</code> '
        '(a list of accepted phrases). <code>grade</code> cases add a '
        '<code>question</code>, a <code>studentAnswer</code> and '
        '<code>expect.result</code>: correct, partly or wrong. '
        '<code>question</code> cases need only the lesson; the model writes '
        'a question and its format is checked. <code>author</code> cases '
        'need the lesson and optional <code>requirements</code>; the model '
        'writes a question with its answer key and the judge checks it. '
        '<code>feedback</code> cases are written like <code>grade</code> '
        'cases; the judge also rates the feedback. <code>repeat</code> (1 to '
        '$kSchoolTestMaxRepeat) runs a case that often and scores the average. '
        'Every case may set a '
        '<code>difficulty</code> from 1 (easy) to $kSchoolTestMaxDifficulty '
        '(hardest), default 1; it is also the case\'s weight in the score. '
        'Up to $kSchoolTestMaxCases cases.</div>'
        '<textarea id="stSuite" spellcheck="false" aria-label="Test prompts JSON"></textarea>'
        '<div class="maint-actions" style="margin-top:10px">'
        '<button id="stSuiteSave" type="button" class="btn btn-primary">Save prompts</button>'
        '<button id="stSuiteReset" type="button" class="btn btn-ghost">Reset to starter set</button>'
        '<span id="stSuiteStatus" class="muted" style="font-size:12px"></span>'
        '</div>'
        '</div>'
        '</details>';
  }

  String get _adminSchoolTestsScript => _schoolTestsScript;
}

/// The Tests tab's school test card: starts runs, polls while one runs,
/// renders the results table and edits the prompts.
const _schoolTestsScript = r'''
(function () {
  const runBtn = document.getElementById('stRunBtn');
  if (!runBtn) return;
  const stopBtn = document.getElementById('stStopBtn');
  const upstream = document.getElementById('stUpstream');
  const model = document.getElementById('stModel');
  const effort = document.getElementById('stEffort');
  const key = document.getElementById('stKey');
  const status = document.getElementById('stStatus');
  const rows = document.getElementById('stRuns');
  const progress = document.getElementById('stProgress');
  const progressLabel = document.getElementById('stProgressLabel');
  const bar = document.getElementById('stBar');
  const barFill = document.getElementById('stBarFill');
  const suite = document.getElementById('stSuite');
  const suiteStatus = document.getElementById('stSuiteStatus');
  const open = new Set();
  let timer = null;
  let suiteLoaded = false;
  // Only a key the operator typed or pasted counts: a browser filling in
  // the admin password fires neither event.
  let keyTouched = false;
  key.addEventListener('keydown', () => { keyTouched = true; });
  key.addEventListener('paste', () => { keyTouched = true; });

  function esc(v) {
    return String(v == null ? '' : v).replace(/[&<>"']/g, (c) => ({
      '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;',
    })[c]);
  }
  function scoreClass(s) { return s >= 80 ? 'good' : s >= 55 ? 'mid' : 'bad'; }
  function json(r) {
    return r.text().then((text) => {
      if (r.redirected && /\/admin\/login/.test(r.url)) {
        return { message: 'Your admin session expired. Reload and sign in again.' };
      }
      try { return JSON.parse(text); } catch (_) {
        return { message: 'The server answered with HTTP ' + r.status + '.' };
      }
    });
  }
  function post(url, body) {
    return fetch(url, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body || {}),
    }).then(json);
  }

  upstream.addEventListener('change', () => {
    model.setAttribute('list', 'ai-dl-' + upstream.value);
  });
  const judgeUpstream = document.getElementById('stJudgeUpstream');
  const judgeModel = document.getElementById('stJudgeModel');
  judgeUpstream.addEventListener('change', () => {
    judgeModel.setAttribute('list', 'ai-dl-' + judgeUpstream.value);
  });

  const kindNames = { answer: 'Answers', grade: 'Grading', question: 'Questions',
    author: 'Writing', feedback: 'Feedback' };
  function render(state) {
    const runs = state.runs || [];
    const finished = runs.filter((r) => r.status === 'done');
    const best = finished.reduce((b, r) => (!b || r.score > b.score ? r : b), null);
    if (!runs.length) {
      rows.innerHTML = '<tr><td colspan="11" class="muted">No runs yet. Pick a model and press Run test.</td></tr>';
    } else {
      rows.innerHTML = runs.map((r) => {
        const kinds = Object.entries(r.byKind || {}).map(([k, v]) =>
          esc(kindNames[k] || k) + ' ' + Math.round(v.score) + '% <span class="muted">(' + v.n + ')</span>').join('<br>');
        const levels = Object.entries(r.byDifficulty || {}).map(([d, v]) =>
          'L' + esc(d) + ' <span class="st-lvl ' + scoreClass(v.score) + '">' + Math.round(v.score) + '%</span>'
          + ' <span class="muted">(' + v.n + ')</span>').join('<br>');
        const state = r.status === 'running'
          ? '<span class="badge warn">running ' + r.done + '/' + r.total + '</span>'
          : r.status === 'done' ? ''
          : '<span class="badge err">' + esc(r.status) + ' at ' + r.done + '/' + r.total + '</span>'
            + (r.note ? '<div class="muted" style="font-size:11px;color:#e07e7e;max-width:340px">' + esc(r.note) + '</div>' : '');
        const main = '<tr data-run="' + esc(r.id) + '">'
          + '<td class="nowrap">' + esc(new Date(r.startedAtMs).toLocaleString()) + '</td>'
          + '<td><strong>' + esc(r.model) + '</strong>'
          + (best && best.id === r.id && finished.length > 1 ? '<span class="badge ok st-best">best</span>' : '')
          + '<div class="muted" style="font-size:11px">' + esc(r.upstreamLabel)
          + (r.reasoningEffort ? ' · ' + esc(r.reasoningEffort) : '')
          + (r.ownKey ? ' · own key' + (r.keyHint ? ' <code>' + esc(r.keyHint) + '</code>' : '') : '') + '</div>' + state + '</td>'
          + '<td><span class="st-score ' + scoreClass(r.score) + '">' + r.score.toFixed(1) + '%</span></td>'
          + '<td class="st-kinds">' + (kinds || '—') + '</td>'
          + '<td class="st-kinds">' + (levels || '—') + '</td>'
          + '<td>' + (r.harsh ? '<span class="badge err">' + r.harsh + '</span>' : '0') + '</td>'
          + '<td>' + (r.flaky ? '<span class="badge warn">' + r.flaky + '</span>' : '0') + '</td>'
          + '<td>' + r.errors + (r.skipped ? '<div class="muted" style="font-size:11px">' + r.skipped + ' skipped</div>' : '') + '</td>'
          + '<td>' + r.tokens.toLocaleString() + '</td>'
          + '<td>' + (r.avgMs / 1000).toFixed(1) + ' s</td>'
          + '<td class="actions-cell nowrap">'
          + '<button type="button" class="btn btn-ghost btn-sm st-detail-btn">'
          + (open.has(r.id) ? 'Hide' : 'Details') + '</button> '
          + (r.status === 'running' ? '' : '<button type="button" class="btn btn-ghost btn-sm st-del-btn">Delete</button>')
          + '</td></tr>';
        return main + (open.has(r.id)
          ? '<tr class="st-detail" data-detail="' + esc(r.id) + '"><td colspan="11" class="muted">Loading…</td></tr>'
          : '');
      }).join('');
      open.forEach(loadDetail);
    }
    const running = runs.find((r) => r.status === 'running');
    runBtn.disabled = !!running;
    stopBtn.hidden = !running;
    progress.hidden = !running;
    if (running) {
      const pct = running.total ? Math.round(running.done / running.total * 100) : 0;
      progressLabel.textContent = running.model + ': ' + running.done + ' of ' + running.total + ' cases';
      bar.setAttribute('aria-valuenow', String(pct));
      barFill.style.width = pct + '%';
    }
    if (!suiteLoaded) {
      suite.value = state.suite || '';
      suiteLoaded = true;
    }
    const badge = document.getElementById('stSuiteBadge');
    if (badge) {
      badge.className = 'badge ' + (state.suiteError ? 'err' : state.customSuite ? 'ok' : 'warn');
      badge.textContent = state.suiteError ? 'needs fixing'
        : state.cases + ' cases' + (state.customSuite ? '' : ' · starter set');
    }
    suiteStatus.textContent = state.suiteError
      ? 'The saved prompts have a problem: ' + state.suiteError
      : state.cases + ' cases' + (state.customSuite ? '' : ' (starter set)');
    return !!running;
  }

  function loadDetail(id) {
    fetch('/admin/school-tests/runs/' + encodeURIComponent(id)).then(json).then((run) => {
      const cell = rows.querySelector('tr[data-detail="' + CSS.escape(id) + '"] td');
      if (!cell || !run.results) return;
      cell.classList.remove('muted');
      const results = run.results.slice().sort((a, b) =>
        (a.difficulty || 1) - (b.difficulty || 1) || a.id.localeCompare(b.id));
      cell.innerHTML = '<table><thead><tr><th>Case</th><th>Level</th><th>Kind</th><th>Expected</th>'
        + '<th>Model said</th><th>Score</th><th>Time</th></tr></thead><tbody>'
        + results.map((c) => '<tr><td class="nowrap">' + esc(c.id) + '</td>'
          + '<td class="nowrap">L' + (c.difficulty || 1) + '</td>'
          + '<td class="nowrap">' + esc(kindNames[c.kind] || c.kind) + '</td>'
          + '<td>' + esc(c.expected) + '</td>'
          + '<td>' + esc(c.got) + (c.error ? '<div class="badge err">' + esc(c.error) + '</div>' : '')
          + (c.harsh ? ' <span class="badge err">harsh</span>' : '')
          + (c.judgeNote ? '<div class="st-note">Judge: ' + esc(c.judgeNote) + '</div>' : '') + '</td>'
          + '<td class="nowrap">' + (c.skipped ? '<span class="muted">skipped</span>'
            : '<span class="st-score ' + scoreClass(c.score * 100) + '" style="font-size:13px">'
              + (c.score === 1 ? '✓' : c.score === 0 ? '✗' : Math.round(c.score * 100) + '%') + '</span>')
          + (c.attempts && c.attempts.length > 1
            ? '<div class="muted" style="font-size:11px">'
              + (c.attempts.every((a) => a === 0 || a === 1)
                ? c.attempts.filter((a) => a === 1).length + '/' + c.attempts.length + ' right'
                : 'runs: ' + c.attempts.map((a) => Math.round(a * 100) + '%').join(' · '))
              + '</div>' : '') + '</td>'
          + '<td>' + (c.ms / 1000).toFixed(1) + ' s</td></tr>').join('')
        + '</tbody></table>';
    });
  }

  function load() {
    fetch('/admin/school-tests').then(json).then((state) => {
      if (!state.runs) { status.textContent = state.message || 'Could not load the tests.'; return; }
      const running = render(state);
      clearTimeout(timer);
      if (running) timer = setTimeout(load, 2500);
    }).catch(() => { status.textContent = 'Could not load the tests.'; });
  }

  rows.addEventListener('click', (event) => {
    const tr = event.target.closest('tr[data-run]');
    if (!tr) return;
    const id = tr.dataset.run;
    if (event.target.closest('.st-detail-btn')) {
      if (open.has(id)) open.delete(id); else open.add(id);
      load();
    } else if (event.target.closest('.st-del-btn')) {
      if (!confirm('Delete this run?')) return;
      open.delete(id);
      post('/admin/school-tests/runs/' + encodeURIComponent(id) + '/delete').then(load);
    }
  });

  runBtn.addEventListener('click', () => {
    if (!model.value.trim()) { status.textContent = 'Enter a model first.'; model.focus(); return; }
    runBtn.disabled = true;
    status.textContent = 'Starting…';
    if (!keyTouched) key.value = '';
    post('/admin/school-tests/run', {
      upstream: upstream.value,
      model: model.value.trim(),
      reasoningEffort: effort.value,
      judgeUpstream: judgeUpstream.value,
      judgeModel: judgeModel.value.trim(),
      apiKey: keyTouched ? key.value.trim() : '',
    }).then((j) => {
      if (!j.id) {
        status.textContent = j.message || 'Could not start the test.';
        runBtn.disabled = false;
        return;
      }
      key.value = '';
      keyTouched = false;
      status.textContent = 'Running ' + j.model + ' through ' + j.total + ' cases'
        + (j.keyHint ? ' with key ' + j.keyHint : ' with the server\'s key') + '…';
      load();
    }).catch(() => { status.textContent = 'Could not start the test.'; runBtn.disabled = false; });
  });

  stopBtn.addEventListener('click', () => {
    stopBtn.disabled = true;
    post('/admin/school-tests/stop').then(() => {
      status.textContent = 'Stopping after the cases already in flight…';
      stopBtn.disabled = false;
      load();
    });
  });

  document.getElementById('stSuiteSave').addEventListener('click', () => {
    suiteStatus.textContent = 'Saving…';
    post('/admin/school-tests/suite', { suite: suite.value }).then((j) => {
      suiteStatus.textContent = j.ok ? 'Saved — ' + j.cases + ' cases.' : (j.message || 'Could not save.');
    });
  });
  document.getElementById('stSuiteReset').addEventListener('click', () => {
    if (!confirm('Replace your test prompts with the starter set?')) return;
    post('/admin/school-tests/suite', { reset: true }).then((j) => {
      if (j.ok) suite.value = j.suite;
      suiteStatus.textContent = j.ok ? 'Back to the starter set — ' + j.cases + ' cases.' : (j.message || 'Could not reset.');
    });
  });

  load();
})();
''';
