part of 'api.dart';

/// The airline game's live matches on the server's side: the models' requests,
/// storing the match and its report, and the Tests tab's card. How a match goes
/// is in `airline_game.dart`; the market itself is the engine's.
extension AirlineGameApi on Api {
  static const _maxOutput = 32000;
  static const _quarterLimit = Duration(hours: 1);

  Response _adminAirlineState(Request request) => jsonResponse(200, {
        'rulesets': [
          for (final e in kAirlineRulesets.entries)
            {'id': e.key, 'label': e.value},
        ],
        'matches': [
          for (final m in airlineMatches.matches.take(30)) m.adminJson(),
        ],
        'board': airlineMatches.board(),
      });

  /// Finished matches for the app: standings and the lines of the chart. The
  /// answers and notes are in the report.
  Response _airlineMatches(Request request, StoredUser user) =>
      jsonResponse(200, {
        'matches': [
          for (final m in airlineMatches.matches)
            if (m.status == 'done') m.summary(),
        ],
        'board': airlineMatches.board(),
      });

  Future<Response> _airlineReport(Request request, StoredUser user) async {
    final match = airlineMatches[request.params['id']];
    if (match == null || match.status != 'done') {
      return errorResponse(404, 'not_found', 'No finished match with that id.');
    }
    return _airlineReportPage(match.id);
  }

  Future<Response> _airlineReportPage(String id) async {
    final file = airlineMatches.report(id);
    if (!await file.exists()) {
      return errorResponse(404, 'not_found', 'This match has no report.');
    }
    return Response(200, body: await file.readAsBytes(), headers: {
      'Content-Type': 'text/html; charset=utf-8',
      'Cache-Control': 'no-cache',
      // What models wrote is in it as text; the page gets no reach either way.
      'Content-Security-Policy': 'sandbox allow-scripts allow-modals; '
          "default-src 'none'; script-src 'unsafe-inline'; "
          "style-src 'unsafe-inline'; frame-ancestors 'none'",
    });
  }

  Future<Response> _adminAirlineFile(Request request) async {
    final match = airlineMatches[request.params['id']];
    if (match == null) {
      return errorResponse(404, 'not_found', 'No match with that id.');
    }
    switch (request.params['file']) {
      case 'report':
        return _airlineReportPage(match.id);
      case 'report.pdf':
        final file = airlineMatches.report(match.id);
        if (!await file.exists()) break;
        try {
          final pdf = await airlinePdf(await file.readAsString(),
              rendererUrl: previewRenders.rendererUrl);
          if (pdf == null) {
            return errorResponse(409, 'no_renderer',
                'A PDF needs the isolated renderer. Open the report and print it instead.');
          }
          return Response(200, body: pdf, headers: {
            'Content-Type': 'application/pdf',
            'Content-Disposition':
                'inline; filename="airline-game-${match.id}.pdf"',
          });
        } on DocumentRunnerUnavailable catch (e) {
          return errorResponse(502, 'renderer', '$e');
        }
      case 'log.json':
        final file = airlineMatches.log(match.id);
        if (!await file.exists()) break;
        return Response(200, body: file.openRead(), headers: {
          'Content-Type': 'application/json; charset=utf-8',
          'Content-Disposition':
              'attachment; filename="airline-game-${match.id}.json"',
        });
    }
    return errorResponse(404, 'not_found', 'This match has no such file yet.');
  }

  Future<Response> _adminAirlineStart(Request request) async {
    final Map<String, dynamic> body;
    try {
      body = await Api._readJson(request);
    } on FormatException {
      return errorResponse(400, 'bad_request', 'Malformed request.');
    }
    final ruleset = body['ruleset'];
    if (ruleset is! String || !kAirlineRulesets.containsKey(ruleset)) {
      return errorResponse(400, 'bad_request', 'Pick a ruleset.');
    }
    final luck = body['luck'];
    if (luck is! int || luck < 1 || luck > 1000000) {
      return errorResponse(
          400, 'bad_request', 'The luck number goes from 1 to 1,000,000.');
    }
    final asked = body['players'];
    if (asked is! List || asked.length != kAirlineSeats) {
      return errorResponse(400, 'bad_request',
          'A match takes exactly $kAirlineSeats models.');
    }
    final players = <AirlinePlayer>[];
    for (final raw in asked) {
      final p = AirlinePlayer.fromJson(raw);
      final upstream = p == null ? null : AiUpstream.parseAny(p.upstream);
      if (p == null ||
          upstream == null ||
          !config.benchmarkApiUpstreams.contains(upstream)) {
        return errorResponse(
            400, 'bad_request', 'Pick one of the server\'s keys for every airline.');
      }
      final model = p.model.trim();
      if (!isValidAiModelId(model)) {
        return errorResponse(
            400, 'bad_request', 'Pick an AI model for every airline.');
      }
      if (isBenchmarkBatchModel(upstream, model)) {
        return errorResponse(400, 'bad_request',
            'A match waits for every answer, so "$model" can\'t play as a batch model.');
      }
      if (!kBenchmarkEfforts.containsKey(p.effort)) {
        return errorResponse(
            400, 'bad_request', 'Pick a valid reasoning level.');
      }
      players.add(AirlinePlayer(
          upstream: upstream.name,
          model: model,
          effort: p.effort,
          via: upstream.label));
    }
    if (_airlinePlaying != null) {
      return errorResponse(409, 'busy',
          'A match is already being played. Stop it or wait for it.');
    }
    final now = DateTime.now();
    final match = AirlineMatch(
      id: now.microsecondsSinceEpoch.toRadixString(36),
      ruleset: ruleset,
      luck: '$luck',
      players: players,
      startedAtMs: now.millisecondsSinceEpoch,
    );
    _startAirlineMatch(match);
    return jsonResponse(200, {'ok': true, 'match': match.adminJson()});
  }

  Response _adminAirlineResume(Request request) {
    final match = airlineMatches[request.params['id']];
    if (match == null || match.running || match.status == 'done') {
      return errorResponse(404, 'not_found', 'No stopped match with that id.');
    }
    if (_airlinePlaying != null) {
      return errorResponse(409, 'busy',
          'A match is already being played. Stop it or wait for it.');
    }
    for (final p in match.players) {
      final upstream = AiUpstream.parseAny(p.upstream);
      if (upstream == null || !config.benchmarkApiUpstreams.contains(upstream)) {
        return errorResponse(409, 'no_key',
            'The server no longer has the key ${p.label} played with.');
      }
    }
    _startAirlineMatch(match
      ..status = 'running'
      ..note = ''
      ..finishedAtMs = null
      ..stopRequested = false);
    return jsonResponse(200, {'ok': true, 'match': match.adminJson()});
  }

  Response _adminAirlineStop(Request request) {
    final playing = _airlinePlaying;
    if (playing == null || playing.match.id != request.params['id']) {
      return jsonResponse(200, {'ok': true, 'running': false});
    }
    playing.match
      ..stopRequested = true
      ..phase = 'stopping';
    for (final job in playing.jobs) {
      job
        ..stopRequested = true
        ..client?.close(force: true);
    }
    return jsonResponse(200, {'ok': true, 'running': true});
  }

  Future<Response> _adminAirlineDelete(Request request) async {
    final match = airlineMatches[request.params['id']];
    if (match == null) {
      return errorResponse(404, 'not_found', 'No match with that id.');
    }
    if (_airlinePlaying?.match.id == match.id) {
      return errorResponse(409, 'busy', 'Stop this match first.');
    }
    await airlineMatches.delete(match.id);
    return jsonResponse(200, {'ok': true});
  }

  void _startAirlineMatch(AirlineMatch match) {
    final jobs = [
      for (final p in match.players)
        () {
          final route = AiModeRoute(AiUpstream.parseAny(p.upstream)!, p.model,
              reasoningEffort: p.effort.isEmpty ? null : p.effort);
          var maxTokens = _maxOutput;
          if (_repairCatalogModel(route, p.model)?.maxOutputTokens
              case final most? when most > 0) {
            maxTokens = math.min(maxTokens, most);
          }
          return BenchmarkGenJob(
            id: match.id,
            kind: 'airline_match',
            sceneId: 'airline_match',
            name: p.model,
            vendor: '',
            route: route,
            prompt: '',
            maxTokens: maxTokens,
            startedAtMs: match.startedAtMs,
          );
        }(),
    ];
    _airlinePlaying = (match: match, jobs: jobs);
    unawaited(_playAirlineMatch(match, jobs));
  }

  Future<void> _playAirlineMatch(
      AirlineMatch match, List<BenchmarkGenJob> jobs) async {
    try {
      await airlineMatches.save(match);
      final report = await AirlineMatchRunner(
        match: match,
        engine: (request) =>
            airlineEngine(request, rendererUrl: previewRenders.rendererUrl),
        save: () => airlineMatches.save(match),
        ask: (seat, messages, turn) => _askToolModel(jobs[seat], messages, null,
            turn, DateTime.now().add(_quarterLimit)),
        onUsage: (seat, usage) async {
          try {
            await recordBenchmarkGenerationUsage(
                aiUsage, store.userIdByEmail, jobs[seat].route, usage,
                feature: 'Airline game');
          } catch (e) {
            stderr.writeln('[luma] airline game usage not recorded: $e');
          }
        },
      ).run();
      if (report == null) {
        match.status = 'stopped';
      } else {
        await airlineMatches.saveReport(
            match.id, report['html'] as String, report['log']);
        match
          ..standing = AirlineMatch.maps(report['standing'])
          ..values = report['values'] as List
          ..hash = '${report['hash']}'
          ..status = 'done';
      }
    } catch (e) {
      match.status = match.stopRequested ? 'stopped' : 'failed';
      if (!match.stopRequested) {
        final text = e is ArgumentError ? '${e.message}' : '$e';
        match.note = text.length > 500 ? '${text.substring(0, 500)}…' : text;
        stderr.writeln('[luma] airline match ${match.id}: $text');
      }
    } finally {
      match
        ..phase = ''
        ..finishedAtMs = DateTime.now().millisecondsSinceEpoch;
      _airlinePlaying = null;
      try {
        await airlineMatches.save(match);
        await store.logActivity(
            'airline_match',
            '${match.players.map((p) => p.label).join(', ')}: '
                '${match.decisions.length} of $kAirlineQuarters quarters, '
                '${match.status}');
      } catch (e) {
        stderr.writeln('[luma] airline match ${match.id} not saved: $e');
      }
    }
  }
}

String _alCardHtml() => '<div class="card">'
    '${Api._cardHead('scan', 'Airline game')}'
    '<div class="maint-desc" tabindex="0">Four models each run an airline for '
    'five years in one market. They decide every three months, all at the same '
    'time, and feel each other through the travellers and the leased planes '
    'they share. Fixed rules fly along as a fifth airline to compare with. '
    'Afterwards the match is replayed under other luck, and a report with '
    'graphs is written. For algorithms instead of live decisions, use '
    '"Airline Game (algorithm)" in Add benchmark.</div>'
    '<div class="maint-actions">'
    '<button id="alOpenBtn" type="button" class="btn btn-primary">'
    '${Api._ico('sparkles')}Start a match…</button></div>'
    '<div id="alMatches" class="bg-runs" aria-live="polite"></div>'
    '<div id="alBoard"></div>'
    '<div id="alStatus" class="maint-status" role="status"></div>'
    '<dialog id="alDialog" class="bn-dialog bg-dialog" aria-labelledby="alTitle">'
    '<form id="alForm" novalidate>'
    '<div class="bn-dlg-head"><div><h2 id="alTitle">Start a match</h2>'
    '<div class="bn-dlg-sub">Every model answers 20 pages, 80 requests in all. '
    'An answer that can\'t be carried out is asked once more.</div></div>'
    '<button type="button" class="bn-icon-btn" data-close aria-label="Close">'
    '${Api._bnCloseIcon}</button></div>'
    '<div class="bg-body"><div id="alPlayers"></div>'
    '<div class="bm-grid bg-entry">'
    '<label class="bm-field"><span>Ruleset</span>'
    '<select id="alRuleset" class="bn-input"></select></label>'
    '<label class="bm-field"><span>Luck number '
    '<span class="muted">(the same number gives the same good and bad months)'
    '</span></span><input id="alLuck" class="bn-input" type="number" min="1" '
    'max="1000000" value="1" inputmode="numeric"></label></div></div>'
    '<div class="bn-dlg-foot"><span id="alFoot" class="bn-foot-note" '
    'role="status"></span>'
    '<button type="button" class="btn btn-ghost" data-close>Cancel</button>'
    '<button id="alStart" type="submit" class="btn btn-primary">Start the match'
    '</button></div></form></dialog></div>';

const _alCss = r'''
#alForm .bg-body>*{flex:none}
#alForm .bm-grid{overflow:visible}
#alFoot:empty{display:none}
#alForm .bn-dlg-foot{justify-content:flex-end}
.al-player{display:grid;grid-template-columns:minmax(0,.9fr) minmax(0,2fr) minmax(0,.8fr);gap:10px;margin:0 0 12px;padding:0;border:0;min-width:0}
.al-player .bn-input{width:100%;min-width:0;box-sizing:border-box}
.al-player legend{font-size:13px;font-weight:600;margin-bottom:6px;padding:0}
.al-now{grid-column:1/-1;display:flex;flex-wrap:wrap;gap:4px 18px;font-size:12.5px;color:#c5bed9;font-variant-numeric:tabular-nums}
.al-bar{grid-column:1/-1;height:4px;border-radius:99px;background:#241f38;overflow:hidden}
.al-bar i{display:block;height:100%;border-radius:99px;background:#8a7ee0;transition:width .3s}
#alBoard table{width:100%;margin-top:14px;font-variant-numeric:tabular-nums}
#alBoard .al-scroll{overflow-x:auto}
@media (prefers-reduced-motion:reduce){.al-bar i{transition:none}}
@media (max-width:700px){.al-player{grid-template-columns:1fr}}
''';

const _alScript = r'''
(function () {
  const $ = (id) => document.getElementById(id);
  const dlg = $('alDialog'), box = $('alMatches');
  if (!dlg || typeof dlg.showModal !== 'function') return;
  const data = $('aiPickerData');
  const models = data ? JSON.parse(data.textContent) : [];
  let state = null, timer = null, keys = [], efforts = [];
  const esc = (v) => String(v == null ? '' : v).replace(/[&<>"']/g, (c) => '&#' + c.charCodeAt(0) + ';');
  const read = (r) => r.text().then((t) => {
    if (r.redirected && /\/admin\/login/.test(r.url)) return { message: 'Your admin session expired. Reload and sign in again.' };
    try { return JSON.parse(t); } catch (_) { return { message: 'The server answered with HTTP ' + r.status + '.' }; }
  });
  const get = (url) => fetch(url, { credentials: 'same-origin' }).then(read);
  const post = (url, body) => fetch(url, { method: 'POST', credentials: 'same-origin',
    headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body || {}) }).then(read);
  const mil = (v) => v == null ? '–' : (v / 1e6).toFixed(1) + 'm';
  const money = (v) => '$' + (v >= 1 ? v.toFixed(2) : v >= 0.01 ? v.toFixed(3) : v ? v.toPrecision(2) : '0');
  const running = () => ((state && state.matches) || []).some((m) => m.status === 'running');

  function render() {
    box.innerHTML = state.matches.map((m) => {
      const going = m.status === 'running', done = m.status === 'done';
      const badge = { running: ['warn', 'playing'], done: ['ok', 'done'], failed: ['err', 'failed'], stopped: ['warn', 'stopped'] }[m.status];
      const names = m.players.map((p) => p.label);
      const rows = (done ? m.standing : m.now).map((a, i) => ({ name: names[i] || 'Fixed rules', v: a.equity, died: a.died }))
        .sort((a, b) => b.v - a.v);
      const facts = [m.rulesetLabel, 'luck ' + m.luck, 'quarter ' + Math.min(m.quarter + (going ? 1 : 0), m.quarters) + ' of ' + m.quarters,
        m.inputTokens ? (m.inputTokens + m.outputTokens).toLocaleString() + ' tokens' : '', m.costUsd != null ? money(m.costUsd) : ''].filter(Boolean).join(' · ');
      const link = (file, text) => '<a class="btn btn-ghost btn-sm" target="_blank" rel="noopener" href="/admin/airline-matches/' + esc(m.id) + '/' + file + '">' + text + '</a>';
      return '<div class="bg-run' + (m.status === 'failed' ? ' is-failed' : done ? ' is-done' : '') + '" data-id="' + esc(m.id) + '">'
        + '<div><div class="bg-run-name">' + esc(names.join(' · ')) + ' <span class="badge ' + badge[0] + '">' + badge[1] + '</span></div>'
        + '<div class="bg-run-meta">' + esc(new Date(m.startedAtMs).toLocaleString()) + '</div></div>'
        + '<div class="bg-run-actions">' + (done ? link('report', 'Report') + link('report.pdf', 'PDF') + link('log.json', 'Log') : '')
        + (going ? '<button type="button" class="btn btn-ghost btn-sm" data-act="stop">Stop</button>'
          : (done ? '' : '<button type="button" class="btn btn-primary btn-sm" data-act="resume">Go on</button>')
            + '<button type="button" class="btn btn-ghost btn-sm" data-act="delete">Delete</button>') + '</div>'
        + '<div class="bg-run-line">' + esc(facts) + (going && m.phase ? ' · ' + esc(m.phase === 'deciding' && m.waitingFor.length ? 'waiting for ' + m.waitingFor.join(', ') : m.phase) : '') + '</div>'
        + (rows.length ? '<div class="al-now">' + rows.map((r) => '<span>' + esc(r.name) + ' <b>' + (r.died ? 'bankrupt' : mil(r.v)) + '</b></span>').join('') + '</div>' : '')
        + (m.note ? '<div class="' + (m.status === 'failed' ? 'bg-run-err' : 'bg-run-meta') + '">' + esc(m.note) + '</div>' : '')
        + (going ? '<div class="al-bar" role="progressbar" aria-label="Quarters played" aria-valuemin="0" aria-valuemax="' + m.quarters + '" aria-valuenow="' + m.quarter
          + '"><i style="width:' + Math.round(m.quarter / m.quarters * 100) + '%"></i></div>' : '') + '</div>';
    }).join('');
    $('alBoard').innerHTML = state.board.length ? '<div class="al-scroll"><table><thead><tr><th>Model</th><th>Matches</th><th>Won</th><th>Survived</th><th>Value</th><th>Under other luck</th><th>Against fixed rules</th></tr></thead><tbody>'
      + state.board.map((b) => '<tr><td>' + esc(b.label) + '</td><td>' + b.matches + '</td><td>' + b.wins + '</td><td>' + b.survived + '</td><td>' + mil(b.equity) + '</td><td>' + mil(b.average)
        + '</td><td>' + (b.skill == null ? '–' : (b.skill > 0 ? '+' : '') + mil(b.skill)) + '</td></tr>').join('') + '</tbody></table></div>' : '';
  }
  function load() {
    clearTimeout(timer);
    return get('/admin/airline-matches').then((s) => {
      if (!s.matches) { $('alStatus').textContent = s.message || 'Could not load the matches.'; return; }
      state = s;
      $('alStatus').textContent = '';
      render();
      if (running()) timer = setTimeout(load, document.hidden ? 10000 : 3000);
    }).catch(() => { if (running()) timer = setTimeout(load, 10000); });
  }

  const options = (list) => list.map((o) => '<option value="' + esc(o[0]) + '">' + esc(o[1]) + '</option>').join('');
  function fill(row) {
    row.querySelector('datalist').innerHTML = options(models.filter((m) => m.upstream === row.querySelector('[data-key]').value && !/:batch$/.test(m.id))
      .map((m) => [m.id, (m.name || m.id) + (m.free ? ' (free)' : '')]));
  }
  function buildPlayers() {
    if ($('alPlayers').children.length) return;
    $('alPlayers').innerHTML = [1, 2, 3, 4].map((n) => '<fieldset class="al-player"><legend>Airline ' + n + '</legend>'
      + '<select class="bn-input" data-key aria-label="Provider">' + options(keys.map((k) => [k.upstream, k.label])) + '</select>'
      + '<input class="bn-input" data-model list="alModels' + n + '" maxlength="200" spellcheck="false" autocomplete="off" placeholder="vendor/model-name" aria-label="AI model">'
      + '<datalist id="alModels' + n + '"></datalist>'
      + '<select class="bn-input" data-effort aria-label="Reasoning">' + options(efforts.map((e) => [e.value, e.label])) + '</select></fieldset>').join('');
    $('alPlayers').querySelectorAll('.al-player').forEach(fill);
  }
  $('alPlayers').addEventListener('change', (e) => {
    if (!e.target.matches('[data-key]')) return;
    const row = e.target.closest('.al-player');
    row.querySelector('[data-model]').value = '';
    fill(row);
  });
  $('alOpenBtn').addEventListener('click', () => {
    $('alFoot').textContent = '';
    $('alLuck').value = 1 + Math.floor(Math.random() * 9999);
    dlg.showModal();
    Promise.all([get('/admin/benchmarks/generate'), load()]).then(([s]) => {
      if (!s.keys || !state) { $('alFoot').textContent = s.message || 'Could not load the keys.'; return; }
      keys = s.keys.filter((k) => k.configured && k.upstream !== 'agent');
      efforts = s.efforts;
      if (!keys.length) { $('alFoot').textContent = 'The server has no AI keys set. Add one to its environment first.'; return; }
      if (!$('alRuleset').options.length) $('alRuleset').innerHTML = options(state.rulesets.map((r) => [r.id, r.label]));
      buildPlayers();
    }).catch(() => { $('alFoot').textContent = 'Could not load the keys.'; });
  });
  $('alForm').addEventListener('submit', (e) => {
    e.preventDefault();
    const rows = [...$('alPlayers').querySelectorAll('.al-player')];
    const empty = rows.map((r) => r.querySelector('[data-model]')).find((i) => !i.value.trim());
    if (!rows.length) return;
    if (empty) { $('alFoot').textContent = 'Pick an AI model for every airline.'; empty.focus(); return; }
    const luck = $('alLuck');
    if (!luck.checkValidity() || !luck.value) { $('alFoot').textContent = 'The luck number goes from 1 to 1,000,000.'; luck.focus(); return; }
    $('alStart').disabled = true;
    $('alFoot').textContent = 'Starting…';
    post('/admin/airline-matches/run', { ruleset: $('alRuleset').value, luck: Number(luck.value), players: rows.map((r) => ({
      upstream: r.querySelector('[data-key]').value, model: r.querySelector('[data-model]').value.trim(), effort: r.querySelector('[data-effort]').value })) }).then((r) => {
      $('alStart').disabled = false;
      if (!r.ok) { $('alFoot').textContent = r.message || 'Could not start.'; return; }
      dlg.close();
      load();
    }).catch(() => { $('alStart').disabled = false; $('alFoot').textContent = 'Could not start (network error).'; });
  });
  box.addEventListener('click', (e) => {
    const button = e.target.closest('[data-act]');
    if (!button) return;
    const id = button.closest('[data-id]').dataset.id;
    if (button.dataset.act === 'delete' && !confirm('Delete this match with its log and report?')) return;
    button.disabled = true;
    post('/admin/airline-matches/' + encodeURIComponent(id) + '/' + button.dataset.act).then((r) => load().then(() => {
      if (!r.ok) $('alStatus').textContent = r.message || 'That did not work.';
    }));
  });
  dlg.addEventListener('click', (e) => { if (e.target.closest('[data-close]') || e.target === dlg) dlg.close(); });
  load();
})();
''';
