part of 'api.dart';

/// Voice typing for the Assistant's composer (see `transcribe.dart`): the
/// endpoint the app sends a recording to, and the Assistant tab's card.
extension TranscribeApi on Api {
  /// Usage charged per second of audio when OpenRouter reports no tokens.
  static const _tokensPerSecond = 25;

  static const _meteredMode = 'normal';

  LocalWhisperClient? get _localWhisper {
    final url =
        (whisperUrl ?? Platform.environment['LUMA_WHISPER_URL'])?.trim() ?? '';
    return url.isEmpty ? null : LocalWhisperClient(url);
  }

  /// POST /api/v1/ai/transcribe?format=wav — the body is the recording
  /// itself. Answers `{text, engine, model}`.
  Future<Response> _aiTranscribe(Request request, StoredUser user) async {
    final settings = transcribeConfig.config;
    if (!settings.enabled) {
      return errorResponse(
          404, 'not_configured', 'Voice typing is switched off on this server.');
    }
    final format =
        (request.url.queryParameters['format'] ?? 'wav').toLowerCase();
    if (!kTranscribeFormats.contains(format)) {
      return errorResponse(400, 'bad_request', 'Unsupported audio format.');
    }
    final rawLanguage = request.url.queryParameters['language'];
    final language = rawLanguage != null &&
            RegExp(r'^[a-z]{2}$').hasMatch(rawLanguage)
        ? rawLanguage
        : null;
    final audio = await _readCappedBytes(request, kTranscribeMaxBytes);
    if (audio == null) {
      return errorResponse(413, 'too_large',
          'Recordings are limited to ${kTranscribeMaxSeconds ~/ 60} minutes.');
    }
    final seconds = format == 'wav' ? wavDurationSeconds(audio) : null;
    if (format == 'wav' && seconds == null) {
      return errorResponse(400, 'bad_request', 'That is not a WAV recording.');
    }
    if (seconds != null && seconds > kTranscribeMaxSeconds + 5) {
      return errorResponse(413, 'too_large',
          'Recordings are limited to ${kTranscribeMaxSeconds ~/ 60} minutes.');
    }
    if (seconds != null && seconds < 0.3) {
      return jsonResponse(200, {'text': '', 'engine': 'none'});
    }

    final worker = _localWhisper;
    final timeout = Duration(
        seconds: (30 + (seconds ?? kTranscribeMaxSeconds) * 2).round());
    Future<Response> runLocal() async {
      _transcribeInFlight++;
      try {
        final text = await worker!.transcribe(audio,
            format: format, language: language, timeout: timeout);
        transcribeStats.local++;
        return jsonResponse(200, {
          'text': text,
          'engine': 'local',
          'model': kLocalWhisperModel,
        });
      } finally {
        _transcribeInFlight--;
      }
    }

    if (settings.mode == TranscribeMode.server) {
      return _transcribeServerOnly(worker, runLocal);
    }

    final decision = decideTranscriber(
      config: settings,
      workerConfigured: worker != null,
      health: worker == null || settings.mode == TranscribeMode.provider
          ? const WhisperHealth.unreachable()
          : await worker.health(),
      load: HostLoad.read(),
      inFlight: _transcribeInFlight,
    );

    var reason = decision.reason;
    if (decision.useLocal) {
      try {
        return await runLocal();
      } catch (e) {
        stderr.writeln('[luma] transcribe: local worker failed: $e');
        reason = 'failed';
      }
    }

    final key = config.aiUpstreamKey(AiUpstream.openrouter);
    if (key == null || key.isEmpty) {
      transcribeStats.failed++;
      return settings.mode == TranscribeMode.provider
          ? errorResponse(503, 'not_configured',
              'Voice typing needs an OpenRouter key on the server.')
          : errorResponse(503, 'busy',
              'Voice typing is busy right now. Try again in a moment.');
    }
    final budget = aiTokenBudget(user.planId);
    if (!aiUsage.canSpend(user.id, budget)) {
      return errorResponse(
          429,
          'usage_limit',
          "You've hit your Luma AI usage limit for now — it frees up again "
              'over time, or buy extra credits.');
    }
    final model = settings.fallbackModel;
    try {
      final result = await openRouterTranscribe(audio,
          apiKey: key, model: model, format: format, language: language);
      transcribeStats.recordFallback(reason);
      final route = AiModeRoute(AiUpstream.openrouter, model);
      await _logAiCall(user, 'Voice typing', route, result.responseBody);
      final usage = AiCallUsage.parse(result.responseBody);
      final tokens = usage.totalTokens > 0
          ? usage.totalTokens
          : ((seconds ?? 30) * _tokensPerSecond).ceil();
      await aiUsage.charge(user.id, tokens, _meteredMode, budget);
      return jsonResponse(200, {
        'text': result.text,
        'engine': 'openrouter',
        'model': model,
      });
    } catch (e) {
      transcribeStats.failed++;
      stderr.writeln('[luma] transcribe: OpenRouter $model failed: $e');
      // 503, not 502: Cloudflare swaps an origin 502 for its own page.
      return errorResponse(503, 'upstream_error',
          'Could not transcribe that recording. Try again.');
    }
  }

  /// Server mode: the local worker always answers. Recordings wait their
  /// turn behind each other (at most [kTranscribeMaxQueue] of them) rather
  /// than going to OpenRouter.
  Future<Response> _transcribeServerOnly(
      LocalWhisperClient? worker, Future<Response> Function() runLocal) async {
    if (worker == null) {
      transcribeStats.failed++;
      return errorResponse(503, 'not_configured',
          "The server's Whisper worker isn't set up (LUMA_WHISPER_URL).");
    }
    if (_transcribeQueued >= kTranscribeMaxQueue) {
      transcribeStats.failed++;
      return errorResponse(503, 'busy',
          'Voice typing is busy right now. Try again in a moment.');
    }
    _transcribeQueued++;
    final previous = _transcribeQueueTail;
    final mine = Completer<void>();
    _transcribeQueueTail = mine.future;
    try {
      await previous;
      final health = await worker.health();
      if (!health.reachable || !health.ready) {
        transcribeStats.failed++;
        return errorResponse(
            503,
            'busy',
            health.reachable
                ? "The server's Whisper is still loading. Try again in a minute."
                : "The server's Whisper is not running right now.");
      }
      return await runLocal();
    } catch (e) {
      transcribeStats.failed++;
      stderr.writeln('[luma] transcribe: local worker failed: $e');
      return errorResponse(503, 'upstream_error',
          'Could not transcribe that recording. Try again.');
    } finally {
      _transcribeQueued--;
      mine.complete();
    }
  }

  /// Saves the Assistant tab's transcription card.
  Future<Response> _adminAiTranscribeSave(Request request) async {
    Map<String, String> form = const {};
    try {
      form = Uri.splitQueryString(
          await Api._readCappedString(request, 64 * 1024) ?? '');
    } catch (_) {}
    final model = (form['transcribe.model'] ?? '').trim();
    if (model.isNotEmpty && !isValidAiModelId(model)) {
      return errorResponse(
          400, 'bad_request', '"$model" is not a valid model id.');
    }
    final load = double.tryParse(form['transcribe.load'] ?? '');
    final memory = int.tryParse(form['transcribe.memory'] ?? '');
    if (load == null || load < 0.1 || load > 8) {
      return errorResponse(400, 'bad_request',
          'The CPU limit must be a load per core between 0.1 and 8.');
    }
    if (memory == null || memory < 0 || memory > 65536) {
      return errorResponse(400, 'bad_request',
          'The memory floor must be between 0 and 65536 MB.');
    }
    final mode = TranscribeMode.parse(form['transcribe.mode']);
    if (mode == null) {
      return errorResponse(400, 'bad_request', 'Unknown transcription mode.');
    }
    final saved = TranscribeConfig(
      enabled: form['transcribe.enabled'] == '1',
      mode: mode,
      fallbackModel: model.isEmpty ? kDefaultTranscribeFallbackModel : model,
      maxLoadPerCore: load,
      minFreeMemoryMb: memory,
    );
    await transcribeConfig.save(saved);
    await store.logActivity(
        'ai_routes_changed',
        'Voice typing ${saved.enabled ? 'on' : 'off'}, ${mode.name} mode'
            '${mode == TranscribeMode.server ? '' : ', OpenRouter ${saved.fallbackModel}'}');
    return _adminFormResponse(request, '/admin',
        fragment: 'assistant', json: {'ok': true, ...saved.toJson()});
  }

  /// The card's live status line: the worker's health, the machine's load
  /// and what the counters say since the last restart.
  Future<Response> _adminAiTranscribeStatus(Request request) async {
    final worker = _localWhisper;
    final health =
        worker == null ? const WhisperHealth.unreachable() : await worker.health();
    final load = HostLoad.read();
    final settings = transcribeConfig.config;
    final decision = decideTranscriber(
      config: settings,
      workerConfigured: worker != null,
      health: health,
      load: load,
      inFlight: _transcribeInFlight,
    );
    final stats = transcribeStats;
    return jsonResponse(200, {
      'mode': settings.mode.name,
      'queued': _transcribeQueued,
      'workerConfigured': worker != null,
      'reachable': health.reachable,
      'ready': health.ready,
      'busy': health.busy || _transcribeInFlight > 0,
      'error': health.error,
      'loadPerCore': load.loadPerCore,
      'availableMemoryMb': load.availableMemoryMb,
      'next': decision.useLocal ? 'local' : 'openrouter',
      'nextReason': transcribeReasonLabel(decision.reason),
      'local': stats.local,
      'fallback': stats.fallback,
      'failed': stats.failed,
      'lastFallbackReason': transcribeReasonLabel(stats.lastFallbackReason),
      'lastFallbackAt': stats.lastFallbackAt?.millisecondsSinceEpoch,
    });
  }

  /// OpenRouter's transcription models, for the card's model suggestions.
  Future<Response> _adminAiTranscribeModels(Request request) async {
    final cached = _transcribeModelsCache;
    if (cached != null &&
        DateTime.now().difference(cached.at) < const Duration(hours: 6)) {
      return jsonResponse(200, {'models': cached.models});
    }
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final req = await client.getUrl(Uri.parse(
          'https://openrouter.ai/api/v1/models?output_modalities=transcription'));
      openRouterAttributionHeaders(categories: kOpenRouterAudioCategories)
          .forEach(req.headers.set);
      final res = await req.close().timeout(const Duration(seconds: 15));
      final body = await res.transform(utf8.decoder).join();
      if (res.statusCode != HttpStatus.ok) {
        return jsonResponse(200, {'models': const []});
      }
      final data = (jsonDecode(body) as Map)['data'];
      final models = [
        if (data is List)
          for (final m in data)
            if (m is Map && m['id'] is String)
              {
                'id': m['id'],
                'name': m['name'] is String ? m['name'] : m['id'],
              },
      ];
      _transcribeModelsCache = (at: DateTime.now(), models: models);
      return jsonResponse(200, {'models': models});
    } catch (_) {
      return jsonResponse(200, {'models': const []});
    } finally {
      client.close(force: true);
    }
  }

  /// The Assistant tab's transcription card.
  String _adminAiTranscribeCard() {
    String esc(String s) => Api._htmlEscape(s).replaceAll('"', '&quot;');
    final s = transcribeConfig.config;
    final hasKey = config.openRouterKeyConfigured;
    String check(String name, bool on, String label) =>
        '<label style="display:flex;gap:8px;align-items:center;font-size:13px;'
        'text-transform:none;letter-spacing:0;color:#ece8f7">'
        '<input type="checkbox" name="$name" value="1"${on ? ' checked' : ''}>'
        '$label</label>';
    return '<section class="ai-sec" id="ai-sec-transcribe"><div class="card">'
        '${Api._cardHead('mic', 'Transcription assistant')}'
        '<div class="maint-desc" tabindex="0">Voice typing in the Assistant: '
        'with nothing typed, the send button turns into a microphone, and '
        'what the user says is written into the message box. '
        '<b>Auto</b>: the server\'s own Whisper worker '
        '(${esc(kLocalWhisperModel)}, the whisper container) answers '
        'whenever it can, free; when it is still loading, already busy with '
        'another recording, or the machine is above the CPU limit or below '
        'the memory floor, the recording goes to the OpenRouter model '
        'instead. <b>Provider</b>: every recording goes to the OpenRouter '
        'model. <b>Server</b>: every recording is transcribed locally; while '
        'Whisper is busy, recordings wait their turn (up to '
        '$kTranscribeMaxQueue at once) instead of going to OpenRouter, and '
        'the CPU and memory limits are ignored. OpenRouter calls count '
        'against the user\'s Aurora usage limit. Recordings are capped at '
        '${kTranscribeMaxSeconds ~/ 60} minutes and never stored.</div>'
        '<form method="post" action="/admin/ai-transcribe" class="ai-routes">'
        '<div class="ai-detector-grid">'
        '<div><label for="ai-transcribe-mode">Mode</label>'
        '<select name="transcribe.mode" id="ai-transcribe-mode" '
        'style="width:100%">'
        '${TranscribeMode.values.map((m) => '<option value="${m.name}"${m == s.mode ? ' selected' : ''}>${esc(m.label)}</option>').join()}'
        '</select>'
        '<div style="margin-top:10px">'
        '${check('transcribe.enabled', s.enabled, 'Voice typing on')}'
        '</div></div>'
        '<div><label for="ai-transcribe-model">OpenRouter model</label>'
        '<input type="text" name="transcribe.model" id="ai-transcribe-model" '
        'list="ai-dl-transcribe" value="${esc(s.fallbackModel)}" '
        'placeholder="${esc(kDefaultTranscribeFallbackModel)}" maxlength="200" '
        'spellcheck="false" autocomplete="off">'
        '<datalist id="ai-dl-transcribe"></datalist>'
        '<div class="muted" style="font-size:11.5px;margin-top:6px">'
        '${hasKey ? 'Suggestions are OpenRouter\'s transcription models.' : '<span class="badge err">no OpenRouter key</span> only Server mode works'}'
        '</div></div>'
        '<div><label for="ai-transcribe-load">CPU limit (load per core, Auto)</label>'
        '<input type="text" inputmode="decimal" name="transcribe.load" '
        'id="ai-transcribe-load" value="${s.maxLoadPerCore}">'
        '<label for="ai-transcribe-memory" style="margin-top:10px">'
        'Memory floor (MB free, Auto)</label>'
        '<input type="text" inputmode="numeric" name="transcribe.memory" '
        'id="ai-transcribe-memory" value="${s.minFreeMemoryMb}"></div>'
        '<div><span class="ai-detector-label">Status</span>'
        '<div id="ai-transcribe-status" class="muted" style="font-size:12.5px;'
        'line-height:1.6">Loading…</div></div>'
        '</div>'
        '<div class="form-foot">'
        '<button type="submit" class="btn btn-primary">Save transcription</button>'
        '</div>'
        '</form>'
        '<script>(function(){'
        'var box=document.getElementById("ai-transcribe-status");'
        'var dl=document.getElementById("ai-dl-transcribe");'
        'function e(s){return String(s==null?"":s).replace(/[&<>"]/g,function(c){'
        'return{"&":"&amp;","<":"&lt;",">":"&gt;","\\"":"&quot;"}[c]})}'
        'function badge(ok,warn,text){return \'<span class="badge \'+(ok?"ok":warn?"warn":"err")+\'">\'+e(text)+"</span>"}'
        'function tick(){fetch("/admin/ai-transcribe/status",{headers:{Accept:"application/json"},credentials:"same-origin"})'
        '.then(function(r){return r.json()}).then(function(s){'
        'var w=!s.workerConfigured?badge(false,false,"no worker"):!s.reachable?badge(false,false,"unreachable")'
        ':s.error?badge(false,false,"failed: "+s.error):!s.ready?badge(false,true,"loading model")'
        ':s.busy?badge(false,true,"busy"):badge(true,false,"ready");'
        'var load=s.loadPerCore==null?"?":s.loadPerCore.toFixed(2);'
        'var mem=s.availableMemoryMb==null?"?":(s.availableMemoryMb/1024).toFixed(1)+" GB";'
        'box.innerHTML="Worker "+w+"<br>Load "+e(load)+" / core · "+e(mem)+" free"'
        '+"<br>Mode <b>"+e(s.mode)+"</b>"+(s.mode==="server"&&s.queued?" · "+s.queued+" queued":"")'
        '+"<br>Next recording → <b>"+(s.next==="local"?"local Whisper":"OpenRouter")+"</b>"'
        '+(s.next==="local"?"":" ("+e(s.nextReason)+")")'
        '+"<br>Since restart: "+s.local+" local · "+s.fallback+" OpenRouter · "+s.failed+" failed"'
        '+(s.lastFallbackAt?"<br>Last fallback: "+e(s.lastFallbackReason)+", "+e(new Date(s.lastFallbackAt).toLocaleTimeString()):"");'
        '}).catch(function(){box.textContent="Status unavailable"})}'
        'tick();setInterval(function(){if(!document.hidden&&box.offsetParent)tick()},5000);'
        'fetch("/admin/ai-transcribe/models",{headers:{Accept:"application/json"},credentials:"same-origin"})'
        '.then(function(r){return r.json()}).then(function(d){'
        'dl.innerHTML=(d.models||[]).map(function(m){return \'<option value="\'+e(m.id)+\'">\'+e(m.name)+"</option>"}).join("")})'
        '.catch(function(){});'
        '})();</script>'
        '</div></section>';
  }
}
