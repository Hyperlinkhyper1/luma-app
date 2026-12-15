part of 'api.dart';

/// "Add models": descriptions in, 3D models in the app's Assets section out
/// (see `asset_models.dart`). The runs share the Add benchmark queue and
/// show up as its cards.
extension AssetModelsApi on Api {
  /// The models made so far, and why Blender ones can't be built, if so.
  Future<Response> _adminAssetModels(Request request) async =>
      jsonResponse(200, {
        'blender': await _blenderProblem(),
        'models': [
          for (final e in await aiBenchmarks.editableEntries())
            if (isAssetKind(e['kind'] as String)) e,
        ],
      });

  /// Why Blender models can't be built now, or null when they can.
  Future<String?> _blenderProblem() async {
    final dir = config.blenderJobsDir;
    if (dir == null) {
      return 'The Blender runner isn\'t set up (LUMA_BLENDER_JOBS_DIR).';
    }
    return await BlenderJobFolder(dir).online()
        ? null
        : 'The Blender runner isn\'t running. Start it with '
            '`docker compose up -d --build blender-runner` in server/.';
  }

  Future<Response> _adminAssetModelsStart(Request request) async {
    final Map<String, dynamic> body;
    try {
      body = await Api._readJson(request);
    } on FormatException {
      return errorResponse(400, 'bad_request', 'Malformed request.');
    }
    String str(String k) => body[k] is String ? (body[k] as String).trim() : '';

    final upstream = AiUpstream.parseAny(str('upstream'));
    if (upstream == null || !config.benchmarkAiUpstreams.contains(upstream)) {
      return errorResponse(
          400, 'bad_request', 'Pick one of the server\'s keys.');
    }
    final model = str('model');
    if (!isValidAiModelId(model)) {
      return errorResponse(400, 'bad_request', 'Pick an AI model.');
    }
    final effort = str('effort');
    if (upstream == AiUpstream.agent) {
      final refusal = await _agentRunRefusal(model);
      if (refusal != null) return errorResponse(409, 'agent', refusal);
      final efforts = await _agentEffortsFor(model);
      if (effort.isNotEmpty && !efforts.any((e) => e.value == effort)) {
        return errorResponse(400, 'bad_request',
            'That agent doesn\'t take this reasoning level.');
      }
    } else if (!kBenchmarkEfforts.containsKey(effort)) {
      return errorResponse(400, 'bad_request', 'Pick a valid reasoning level.');
    }
    final kind = str('kind');
    if (!isAssetKind(kind)) {
      return errorResponse(400, 'bad_request', 'Pick Three.js or Blender.');
    }
    final ideas = assetIdeas(str('prompt'), batch: body['batch'] == true);
    if (ideas.isEmpty) {
      return errorResponse(400, 'bad_request', 'Describe a model to make.');
    }
    if (ideas.length > kBenchmarkMultiMaxRuns) {
      return errorResponse(400, 'bad_request',
          'That is ${ideas.length} models; queue at most $kBenchmarkMultiMaxRuns at once.');
    }
    if (ideas.any((i) => i.length > kAssetMaxIdeaChars)) {
      return errorResponse(400, 'bad_request',
          'Keep each description under $kAssetMaxIdeaChars characters.');
    }
    // Checked before any model call, so nothing is paid for that can't be
    // built.
    if (kind == kAssetBlender) {
      final problem = await _blenderProblem();
      if (problem != null) return errorResponse(409, 'no_blender', problem);
    }
    final vendor = str('vendor');
    if (!AiBenchmarkStore.vendorPattern.hasMatch(vendor)) {
      return errorResponse(400, 'bad_request', 'Unknown company "$vendor".');
    }
    final taken = {
      for (final e in await aiBenchmarks.editableEntries()) e['id'] as String,
      for (final j in _benchmarkGenJobs)
        if (j.status == 'running' || j.active) j.sceneId,
    };
    final jobs = <BenchmarkGenJob>[];
    for (final idea in ideas) {
      final id = benchmarkSceneId(kind, assetName(idea), '', taken);
      taken.add(id);
      jobs.add(_assetJob(
        kind: kind,
        sceneId: id,
        idea: idea,
        prompt: assetPrompt(kind, idea),
        vendor: vendor,
        route: AiModeRoute(upstream, model,
            reasoningEffort: effort.isEmpty ? null : effort),
      ));
    }
    _benchmarkGenJobs.addAll(jobs);
    await _pruneBenchmarkGenJobs();
    await _saveBenchmarkBatches();
    _scheduleBenchmarkGen();
    return jsonResponse(200, {'count': jobs.length});
  }

  BenchmarkGenJob _assetJob({
    required String kind,
    required String sceneId,
    required String idea,
    required String prompt,
    required String vendor,
    required AiModeRoute route,
  }) {
    const maxTokens = 64000;
    final now = DateTime.now();
    final number = now.microsecondsSinceEpoch < _nextBenchmarkRunNumber
        ? _nextBenchmarkRunNumber
        : now.microsecondsSinceEpoch;
    _nextBenchmarkRunNumber = number + 1;
    final rateCap = route.upstream == AiUpstream.azure
        ? azureRateCappedMaxTokens(route.model, maxTokens, prompt.length)
        : null;
    return BenchmarkGenJob(
      id: number.toRadixString(36),
      kind: kind,
      sceneId: sceneId,
      name: assetName(idea),
      vendor: vendor,
      route: route,
      prompt: prompt,
      maxTokens: rateCap ?? maxTokens,
      autoCompact: true,
      startedAtMs: now.millisecondsSinceEpoch,
    )
      ..idea = idea
      ..outputCapSent = rateCap != null;
  }

  /// The .glb the script in [page] builds. Null when the run should end
  /// here, its status already set: it was stopped, or Blender refused the
  /// script, which then goes back to the model: an asset's as a new run, a
  /// benchmark's within its own (`_prepareSecondTry`).
  Future<List<int>?> _buildAssetModel(BenchmarkGenJob job, String page) async {
    final script = blenderScriptFrom(page)!;
    job.phase = 'building';
    try {
      final dir = config.blenderJobsDir;
      if (dir == null) {
        throw const BlenderBuildException('The Blender runner isn\'t set up.');
      }
      final glb = await BlenderJobFolder(dir)
          .build(job.id, blenderJobScript(job.kind, script),
              stopped: () => job.stopRequested);
      if (glb == null) job.status = 'stopped';
      return glb;
    } on BlenderBuildException catch (e) {
      job.status = job.stopRequested ? 'stopped' : 'failed';
      if (job.stopRequested) return null;
      job.resultStatus = 'BLENDER_ERROR';
      job.error = e.message;
      if (!isAssetKind(job.kind)) {
        if (e.scriptFault) job.scriptError = e.message;
        return null;
      }
      if (e.scriptFault && job.buildFixes < kAssetMaxBuildFixes) {
        job.resultReason =
            'Blender refused the script, so the model was asked to fix it.';
        _benchmarkGenJobs.add(_assetJob(
          kind: job.kind,
          sceneId: job.sceneId,
          idea: job.idea,
          prompt: assetFixPrompt(job.idea, script, e.message),
          vendor: job.vendor,
          route: job.route,
        )..buildFixes = job.buildFixes + 1);
      }
      return null;
    }
  }

  /// Like [_publishBenchmarkScene], without the commit to the benchmarks
  /// repository: these aren't benchmarks.
  Future<Map<String, Object>> _publishAssetModel(String id) async => {
        'github': 'asset',
        'render': await previewRenders.enqueue([id]) ?? 'started',
      };

  Future<Response> _adminAssetModelsDelete(Request request) async {
    final id = request.params['id']!;
    if (!isAssetKind(AiBenchmarkStore.kindOfId(id) ?? '') ||
        !await aiBenchmarks.deleteUpload(id)) {
      return errorResponse(404, 'not_found', 'No model with that id.');
    }
    return jsonResponse(200, {'ok': true});
  }
}

String _amDialogHtml() => '<dialog id="amDialog" class="bn-dialog bg-dialog" '
    'aria-labelledby="amTitle"><form id="amForm" novalidate>'
    '<div class="bn-dlg-head"><div><h2 id="amTitle">Add models</h2>'
    '<div class="bn-dlg-sub">An AI makes 3D models from your descriptions. '
    'They show up in the app under AI Tools, Assets.</div></div>'
    '<button type="button" class="bn-icon-btn" data-close aria-label="Close">'
    '${Api._bnCloseIcon}</button></div>'
    '<div class="bg-body">'
    '<div class="bg-runmode-field">'
    '<div id="amKind" class="bg-runmode" role="radiogroup" '
    'aria-label="Made with">'
    '<button type="button" role="radio" data-kind="$kAssetThreejs" '
    'aria-checked="true">Three.js</button>'
    '<button type="button" role="radio" data-kind="$kAssetBlender" '
    'aria-checked="false">Blender</button></div>'
    '<span id="amKindHint" class="bg-step-hint"></span></div>'
    '<div class="bm-grid bg-entry">'
    '<label class="bm-field"><span>API key</span>'
    '<select id="amKey" class="bn-input"></select></label>'
    '<label class="bm-field"><span>Reasoning</span>'
    '<select id="amEffort" class="bn-input"></select></label>'
    '<label class="bm-field bm-wide"><span>AI model '
    '<span class="muted">(search the list, or type an ID)</span></span>'
    '<input id="amModel" class="bn-input" list="amModels" maxlength="200" '
    'spellcheck="false" autocomplete="off" placeholder="vendor/model-name">'
    '<datalist id="amModels"></datalist></label></div>'
    '<div>'
    '<label class="bm-field"><span id="amPromptLabel">What should it make?'
    '</span><textarea id="amPrompt" class="bn-input" rows="7" '
    'style="min-height:150px;resize:vertical" '
    'placeholder="A medieval lighthouse on a rocky cliff"></textarea></label>'
    '<div class="bg-test-tools"><label class="bg-skip" style="margin-left:0">'
    '<input id="amBatch" type="checkbox">Batch mode: every line is its own '
    'model</label><span id="amCount" class="bg-step-hint" '
    'aria-live="polite"></span></div></div>'
    '<details class="bg-prompt"><summary>Made so far '
    '<span id="amMadeCount" class="muted"></span></summary>'
    '<div id="amMade" class="bg-runs" style="margin:0 12px 12px;'
    'max-height:260px;overflow:auto"></div></details>'
    '</div>'
    '<div class="bn-dlg-foot"><span id="amStatus" class="bn-foot-note" '
    'role="status"></span>'
    '<button type="button" class="btn btn-ghost" data-close>Cancel</button>'
    '<button id="amStart" type="submit" class="btn btn-primary">Make model'
    '</button></div></form></dialog>';

const _amScript = r'''
(function () {
  const $ = (id) => document.getElementById(id);
  const open = $('amOpenBtn'), dlg = $('amDialog');
  if (!open || !dlg || typeof dlg.showModal !== 'function') return;
  const key = $('amKey'), effort = $('amEffort'), model = $('amModel');
  const prompt = $('amPrompt'), batch = $('amBatch'), status = $('amStatus'), start = $('amStart');
  const kinds = [...$('amKind').querySelectorAll('[data-kind]')];
  const data = $('aiPickerData');
  const listed = data ? JSON.parse(data.textContent) : [];
  // Agent models come fresh from the runner each time the dialog opens.
  for (let i = listed.length - 1; i >= 0; i--) if (listed[i].upstream === 'agent') listed.splice(i, 1);
  let models = listed, kind = kinds[0].dataset.kind, blender = null, made = [], agents = [], efforts = [];
  const esc = (v) => String(v == null ? '' : v).replace(/[&<>"']/g, (c) => '&#' + c.charCodeAt(0) + ';');
  const get = (url) => fetch(url, { credentials: 'same-origin' }).then((r) => r.json());
  const post = (url, body) => fetch(url, { method: 'POST', credentials: 'same-origin',
    headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body || {}) }).then((r) => r.json());
  const lines = () => batch.checked ? prompt.value.split(/\r?\n/).filter((l) => l.trim()) : prompt.value.trim() ? [prompt.value] : [];

  function sync() {
    const n = lines().length;
    kinds.forEach((b) => {
      b.setAttribute('aria-checked', String(b.dataset.kind === kind));
      b.tabIndex = b.dataset.kind === kind ? 0 : -1;
    });
    $('amKindHint').textContent = kind === 'asset_blender'
      ? (blender || 'Built in Blender, saved as a .glb. A script that fails goes back to the AI up to twice.')
      : 'An interactive web page with the model in it';
    $('amPromptLabel').textContent = batch.checked ? 'What should it make? One model per line' : 'What should it make?';
    $('amCount').textContent = batch.checked ? n + (n === 1 ? ' model' : ' models') : '';
    start.textContent = n > 1 ? 'Make ' + n + ' models' : 'Make model';
  }
  function fillModels() {
    $('amModels').innerHTML = models.filter((m) => m.upstream === key.value).map((m) =>
      '<option value="' + esc(m.id) + '">' + esc(m.name || m.id) + (m.free ? ' (free)' : '') + '</option>').join('');
  }
  function fillEfforts() {
    const keep = effort.value;
    const id = model.value.trim(), at = id.indexOf(':');
    const h = key.value === 'agent' ? agents.find((a) => a.id === (at < 0 ? id : id.slice(0, at))) : null;
    const own = at >= 0 && h?.freebuff?.models?.[id.slice(at + 1)]?.efforts;
    const list = key.value === 'agent' ? [{ value: '', label: 'Default' }].concat(own || h?.efforts || []) : efforts;
    effort.innerHTML = list.map((e) => '<option value="' + esc(e.value) + '">' + esc(e.label) + '</option>').join('');
    effort.value = list.some((e) => e.value === keep) ? keep : '';
  }
  function showMade() {
    $('amMadeCount').textContent = '· ' + made.length;
    $('amMade').innerHTML = made.length ? made.map((m) => '<div class="bg-run" data-id="' + esc(m.id) + '">'
      + '<div><div class="bg-run-name">' + esc(m.model) + ' <span class="badge">'
      + (m.kind === 'asset_blender' ? 'Blender' : 'Three.js') + '</span></div>'
      + '<div class="bg-run-meta">' + esc(m.description) + '</div></div>'
      + '<div class="bg-run-actions"><button type="button" class="btn btn-ghost btn-sm" data-del>Delete</button></div></div>').join('')
      : '<div class="muted">No models yet.</div>';
  }
  function loadMade() {
    return get('/admin/models').then((s) => {
      blender = s.blender;
      made = (s.models || []).reverse();
      showMade();
      sync();
    });
  }
  open.addEventListener('click', () => {
    status.textContent = '';
    start.disabled = false;
    sync();
    dlg.showModal();
    loadMade().catch(() => {});
    get('/admin/benchmarks/generate').then((s) => {
      agents = (s.agentRunner && s.agentRunner.harnesses) || [];
      models = listed.slice();
      agents.filter((h) => h.installed).forEach((h) => {
        models.push({ upstream: 'agent', id: h.id, name: h.name });
        (h.models || []).forEach((m) => models.push({ upstream: 'agent', id: h.id + ':' + m, name: h.name + ' · ' + (h.freebuff?.models?.[m]?.name || m) }));
      });
      efforts = s.efforts;
      const keep = key.value;
      const usable = s.keys.filter((k) => k.configured);
      key.innerHTML = usable.map((k) => '<option value="' + esc(k.upstream) + '">' + esc(k.label) + '</option>').join('');
      if (usable.some((k) => k.upstream === keep)) key.value = keep;
      if (!usable.length) status.textContent = 'The server has no AI keys set. Add one to its environment first.';
      fillModels();
      fillEfforts();
      prompt.focus();
    }).catch(() => { status.textContent = 'Could not load the keys and models.'; });
  });
  function pickKind(b) { kind = b.dataset.kind; sync(); b.focus(); }
  kinds.forEach((b) => b.addEventListener('click', () => pickKind(b)));
  $('amKind').addEventListener('keydown', (e) => {
    if (!/^Arrow/.test(e.key)) return;
    e.preventDefault();
    pickKind(kinds.find((b) => b.dataset.kind !== kind));
  });
  key.addEventListener('change', () => { model.value = ''; fillModels(); fillEfforts(); });
  model.addEventListener('input', () => { if (key.value === 'agent') fillEfforts(); });
  prompt.addEventListener('input', sync);
  batch.addEventListener('change', sync);
  dlg.addEventListener('click', (e) => {
    if (e.target.closest('[data-close]') || e.target === dlg) dlg.close();
  });
  $('amMade').addEventListener('click', (e) => {
    const b = e.target.closest('[data-del]');
    if (!b) return;
    const id = b.closest('[data-id]').dataset.id;
    const m = made.find((x) => x.id === id);
    if (!m || !confirm('Delete "' + m.model + '"? It goes from the app for everyone and can\'t be brought back.')) return;
    b.disabled = true;
    post('/admin/models/' + encodeURIComponent(id) + '/delete').then((r) => {
      if (!r.ok) status.textContent = r.message || 'Could not delete it.';
      return loadMade();
    }).catch(() => { b.disabled = false; status.textContent = 'Could not delete it (network error).'; });
  });
  $('amForm').addEventListener('submit', (e) => {
    e.preventDefault();
    if (!model.value.trim()) { status.textContent = 'Pick an AI model.'; model.focus(); return; }
    if (!lines().length) { status.textContent = 'Describe a model to make.'; prompt.focus(); return; }
    const org = model.value.trim().split('/')[0].toLowerCase();
    const known = [...$('bgVendor').options].some((o) => o.value === org);
    start.disabled = true;
    status.textContent = 'Queueing…';
    post('/admin/models/generate', { upstream: key.value, model: model.value.trim(), effort: effort.value,
      kind: kind, prompt: prompt.value, batch: batch.checked, vendor: known ? org : '' }).then((r) => {
      start.disabled = false;
      if (!r.count) { status.textContent = r.message || 'Could not start.'; return; }
      prompt.value = '';
      dlg.close();
      if (window.lumaBgPoll) window.lumaBgPoll();
    }).catch(() => { start.disabled = false; status.textContent = 'Could not start (network error).'; });
  });
})();
''';
