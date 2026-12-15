part of 'api.dart';

/// Where the notebook is opened from. Colab only opens notebooks it can
/// fetch itself, so this is the copy in the public repository.
const _kAiLabNotebookUrl = 'https://colab.research.google.com/github/'
    'Hyperlinkhyper1/luma-app/blob/master/server/ai_lab/luma_ai_lab.ipynb';

/// The AI Lab (see `ai_lab.dart`): the dashboard's side under
/// `/admin/ai-lab`, and the Colab notebook's side under `/api/v1/ai-lab`,
/// which takes a run code and only ever reaches that run.
extension AiLabApi on Api {
  void _mountAiLab(Router router) {
    Handler admin(FutureOr<Response> Function(Request) handler) =>
        _requireAdmin(_aiLabGuard(handler));

    router
      ..get('/admin/ai-lab', admin(_aiLabState))
      ..get('/admin/ai-lab/hub', admin(_aiLabHub))
      ..get(
          '/admin/ai-lab/hub/browse',
          admin((r) async => jsonResponse(
              200,
              await aiLabBrowseDatasets(
                  r.url.queryParameters, _aiLabFetchJson))))
      ..get(
          '/admin/ai-lab/hub/preview',
          admin((r) async => jsonResponse(
              200,
              await aiLabPreviewDataset(
                  r.url.queryParameters, _aiLabFetchJson))))
      ..get('/admin/ai-lab/hub/media', admin(_aiLabHubMedia))
      ..get(
          '/admin/ai-lab/notebook',
          admin((_) => Response(200,
              body: _aiLabFile('luma_ai_lab.ipynb').readAsBytesSync(),
              headers: {'Content-Type': 'application/json; charset=utf-8'})))
      ..post('/admin/ai-lab/datasets/upload', admin(_aiLabUpload))
      ..post('/admin/ai-lab/datasets/hub', admin((r) async {
        final dataset = await aiLab.addHub(await Api._readJson(r));
        return jsonResponse(200, {'dataset': dataset.toJson()});
      }))
      ..post('/admin/ai-lab/datasets/new', admin((r) async {
        final body = await Api._readJson(r);
        final dataset = await aiLab.addEmpty(body['name']);
        return jsonResponse(200, {'dataset': dataset.toJson()});
      }))
      ..get('/admin/ai-lab/teachers', admin((_) async => jsonResponse(
          200, {'models': await _aiLabTeacherModels()})))
      ..post('/admin/ai-lab/datasets/teacher', admin(_aiLabTeach))
      ..get('/admin/ai-lab/datasets/<id>',
          (Request r, String id) => admin((r) => _aiLabExamples(r, id))(r))
      ..post(
          '/admin/ai-lab/datasets/<id>/<action>',
          (Request r, String id, String action) =>
              admin((r) => _aiLabDatasetAction(r, id, action))(r))
      ..post('/admin/ai-lab/runs', admin(_aiLabCreateRun))
      ..get('/admin/ai-lab/runs/<id>',
          (Request r, String id) => admin((r) => _aiLabRun(id))(r))
      ..get(
          '/admin/ai-lab/runs/<id>/chat/<message>',
          (Request r, String id, String message) =>
              admin((r) => _aiLabReply(id, message))(r))
      ..post(
          '/admin/ai-lab/runs/<id>/<action>',
          (Request r, String id, String action) =>
              admin((r) => _aiLabRunAction(r, id, action))(r))
      ..get('/api/v1/ai-lab/trainer.py', _withRunCode(_aiLabTrainer))
      ..get('/api/v1/ai-lab/job', _withRunCode(_aiLabJob))
      ..get(
          '/api/v1/ai-lab/datasets/<id>',
          (Request r, String id) =>
              _withRunCode((r, run) => _aiLabDatasetFile(run, id))(r))
      ..post('/api/v1/ai-lab/report', _withRunCode((r, run) async {
        final body = await Api._readJson(r, maxBytes: 2 << 20);
        return jsonResponse(200, await aiLab.report(run, body));
      }))
      ..post(
          '/api/v1/ai-lab/chat/<action>',
          (Request r, String action) =>
              _withRunCode((r, run) => _aiLabChatPoll(r, run, action))(r));
  }

  /// Turns an [AiLabProblem] into an answer the page can show.
  Future<Response> Function(Request) _aiLabGuard(
          FutureOr<Response> Function(Request) handler) =>
      (request) async {
        try {
          return await handler(request);
        } on AiLabProblem catch (e) {
          return errorResponse(e.status, 'ai_lab', e.message);
        }
      };

  Handler _withRunCode(
          FutureOr<Response> Function(Request, AiLabRun) handler) =>
      (request) async {
        final auth = request.headers['authorization'] ?? '';
        final run = auth.startsWith('Bearer ')
            ? aiLab.runForCode(auth.substring(7).trim())
            : null;
        if (run == null) {
          return errorResponse(
              401,
              'bad_run_code',
              'This run code does not work any more. Copy a new one from the '
                  'AI Lab tab.');
        }
        return _aiLabGuard((r) => handler(r, run))(request);
      };

  // ---- dashboard

  Response _aiLabState(Request request) => jsonResponse(200, {
        'datasets': [for (final d in aiLab.datasets) d.toJson()],
        'runs': [for (final r in aiLab.runs) r.summaryJson()],
        'baseModels': [
          for (final m in kAiLabBaseModels)
            {'id': m.id, 'params': m.params, 'note': m.note},
        ],
        'shapes': [for (final s in kAiLabShapes) s.toJson()],
        'pickedDatasets': [
          for (final d in kAiLabPickedDatasets)
            {
              'id': d.id,
              'config': d.config,
              'split': d.split,
              'senses': d.senses,
              'name': d.name,
              'about': d.about,
              'license': d.license,
              'limit': d.limit,
            },
        ],
        'server': config.publicUrl,
        'notebookUrl': _kAiLabNotebookUrl,
      });

  Future<Response> _aiLabHub(Request request) async {
    final query = request.url.queryParameters;
    return jsonResponse(
        200,
        await aiLabHubLookup(query['type'] ?? '', (query['id'] ?? '').trim(),
            _aiLabFetchJson));
  }

  Future<Response> _aiLabHubMedia(Request request) async {
    final url = aiLabHubMediaUrl(request.url.queryParameters['src']);
    const gone = AiLabProblem('That file could not be loaded.', status: 502);
    final type = aiLabHubMediaType(url);
    if (type == null) throw gone;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final asked = await client.getUrl(url);
      asked.followRedirects = false;
      final response =
          await asked.close().timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) throw gone;
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(const Duration(seconds: 15))) {
        builder.add(chunk);
        if (builder.length > 12 << 20) throw gone;
      }
      return Response(200, body: builder.takeBytes(), headers: {
        'Content-Type': type,
        'X-Content-Type-Options': 'nosniff',
      });
    } on TimeoutException {
      throw gone;
    } on IOException {
      throw gone;
    } finally {
      client.close(force: true);
    }
  }

  /// One completion from a teacher model. Long answers from a big model take
  /// their time, so it gets more of it than the Assistant does.
  Future<(int, String)> _aiLabAskTeacher(
      AiUpstream upstream, Map<String, dynamic> body) {
    final auth = config.aiUpstreamAuthHeader(upstream);
    return _postJsonWithRetry(
        Uri.parse(config.aiUpstreamEndpoint(upstream)),
        {
          auth.key: auth.value,
          if (upstream == AiUpstream.openrouter)
            ...openRouterAttributionHeaders(),
        },
        jsonEncode(body),
        timeout: const Duration(minutes: 4));
  }

  /// The account whose AI Usage plugin shows what teachers use.
  String _aiLabUsageOwner() =>
      store.userIdByEmail[benchmarkRepairOwner] ??
      (throw const AiLabProblem(
          'The usage account $benchmarkRepairOwner does not exist on this '
          'server.'));

  Future<void> _aiLabBookTeacher(
          AiUpstream upstream, String model, AiCallUsage usage) =>
      aiUsage.recordCall(_aiLabUsageOwner(),
          feature: 'AI Lab teacher',
          upstream: upstream.label,
          model: model,
          usage: usage,
          includeInUsage: true);

  Future<List<Map<String, dynamic>>> _aiLabTeacherModels() async {
    final others = [
      for (final u in kAiLabTeacherUpstreams)
        if (config.aiUpstreamKey(u)?.isNotEmpty ?? false) u,
    ];
    if (!config.openRouterKeyConfigured && others.isEmpty) {
      throw const AiLabProblem(
          'None of the AI keys on this server can be used for a teacher. Set '
          'LUMA_OPENROUTER_API_KEY, for example.');
    }
    final known = _aiLabTeacherCache;
    if (known != null &&
        DateTime.now().difference(known.at) < const Duration(hours: 1)) {
      return known.models;
    }
    // Its list is public, and also decides what the other keys may teach.
    final catalogue =
        await _aiLabFetchJson(kAiLabTeacherModelsUrl, site: 'OpenRouter');
    final mayTeach = aiLabMayTeach(catalogue);
    final priceOf = aiLabPriceOf(catalogue);
    final lists = await Future.wait([
      for (final u in others)
        _aiLabUpstreamModels(u)
            .then((models) => aiLabOtherTeachers(u, models, mayTeach, priceOf)),
    ]);
    final models = [
      if (config.openRouterKeyConfigured) ...aiLabTeacherModels(catalogue),
      for (final list in lists) ...list,
    ];
    if (models.isEmpty) {
      throw const AiLabProblem(
          'None of your AI keys offers a suitable model right now.',
          status: 502);
    }
    _aiLabTeacherCache = (at: DateTime.now(), models: models);
    return models;
  }

  /// What [upstream]'s key can use, as `(id, model name)`. On Azure the id is
  /// a deployment, whose name can be anything; without knowing the model
  /// behind it there is no telling whether it may teach, except by that name.
  Future<List<(String, String)>> _aiLabUpstreamModels(
      AiUpstream upstream) async {
    if (upstream == AiUpstream.azure) {
      return [
        for (final (id, model) in await azureFoundryDeployments(config))
          (id, model ?? id),
      ];
    }
    return [
      for (final id in await benchmarkUpstreamModels(config, upstream))
        (id, id),
    ];
  }

  Future<Response> _aiLabTeach(Request request) async {
    final body = await Api._readJson(request, maxBytes: 4 << 20);
    _aiLabUsageOwner();
    final dataset =
        await aiLabTeachers.create(body, await _aiLabTeacherModels());
    await store.logActivity('ai_lab_run',
        '${dataset.name}: ${dataset.teacher!['model']} started teaching');
    return jsonResponse(200, {'dataset': dataset.toJson()});
  }

  Future<Object?> _aiLabFetchJson(Uri uri,
      {String site = 'Hugging Face'}) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.getUrl(uri);
      final response =
          await request.close().timeout(const Duration(seconds: 15));
      if (response.statusCode == 401 || response.statusCode == 404) {
        throw AiLabProblem('$site has nothing public under that name.'
            '${uri.path.startsWith('/api/models') ? ' A private one of your own still works: Colab signs in as you.' : ''}');
      }
      if (response.statusCode != 200) {
        throw AiLabProblem(
            '$site answered ${response.statusCode}. Try again later.',
            status: 502);
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(const Duration(seconds: 15))) {
        builder.add(chunk);
        if (builder.length > 8 << 20) {
          throw AiLabProblem('$site sent too much.', status: 502);
        }
      }
      return jsonDecode(utf8.decode(builder.takeBytes()));
    } on TimeoutException {
      throw AiLabProblem('$site did not answer in time.',
          status: 504);
    } on IOException {
      throw AiLabProblem('$site could not be reached.', status: 502);
    } finally {
      client.close(force: true);
    }
  }

  Future<Response> _aiLabUpload(Request request) async {
    final query = request.url.queryParameters;
    final builder = BytesBuilder(copy: false);
    try {
      await for (final chunk
          in request.read().timeout(const Duration(seconds: 60))) {
        builder.add(chunk);
        if (builder.length > kAiLabMaxUploadBytes) {
          throw const AiLabProblem('The file is over 25 MB. Split it.',
              status: 413);
        }
      }
    } on TimeoutException {
      throw const AiLabProblem('The upload stalled. Try again.', status: 408);
    }
    final added = await aiLab.addUpload(
        query['name'] ?? '', query['file'] ?? '', builder.takeBytes());
    return jsonResponse(
        200, {'dataset': added.dataset.toJson(), 'skipped': added.skipped});
  }

  Future<Response> _aiLabExamples(Request request, String id) async {
    final dataset = aiLab.dataset(id);
    final offset =
        (int.tryParse(request.url.queryParameters['offset'] ?? '') ?? 0)
            .clamp(0, dataset.examples);
    final examples = await aiLab.readPage(id, offset, 20);
    return jsonResponse(200, {
      'dataset': dataset.toJson(),
      'offset': offset,
      'examples': examples,
    });
  }

  Future<Response> _aiLabDatasetAction(
      Request request, String id, String action) async {
    final body = await Api._readJson(request, maxBytes: 512 * 1024);
    switch (action) {
      case 'add':
        final dataset = await aiLab.addExample(id, body['example']);
        return jsonResponse(200, {'dataset': dataset.toJson()});
      case 'remove':
        final dataset = await aiLab.removeExample(id, body['index']);
        return jsonResponse(200, {'dataset': dataset.toJson()});
      case 'teacher-stop':
        await aiLabTeachers.stop(id);
        return jsonResponse(200, {'ok': true});
      case 'teacher-resume':
        _aiLabUsageOwner();
        await aiLabTeachers.resume(id, body['maxUsd']);
        return jsonResponse(200, {'ok': true});
      case 'delete':
        await aiLab.deleteDataset(id);
        return jsonResponse(200, {'ok': true});
    }
    return errorResponse(404, 'not_found', 'Not found.');
  }

  Future<Response> _aiLabCreateRun(Request request) async {
    final run = await aiLab.createRun(await Api._readJson(request));
    await store.logActivity('ai_lab_run', '${run.config['name']} created');
    return jsonResponse(200, {'run': run.summaryJson()});
  }

  Future<Response> _aiLabRun(String id) async {
    final run = aiLab.run(id);
    return jsonResponse(200, {
      'run': run.summaryJson(),
      if (run.config['kind'] == 'scratch')
        'growth': [
          for (final s in aiLabGrowth(
              run.trainedConfig['shape'] as Map<String, dynamic>))
            s.toJson(),
        ],
      ...(await aiLab.progress(id)).toJson(),
      'chatOpen': aiLab.chat(run).open,
    });
  }

  Response _aiLabReply(String id, String message) {
    final reply = aiLab.chat(aiLab.run(id)).reply(message);
    return reply == null
        ? errorResponse(404, 'not_found', 'That answer is gone.')
        : jsonResponse(200, reply);
  }

  Future<Response> _aiLabRunAction(
      Request request, String id, String action) async {
    // A chat can carry the images and audio of its last few questions.
    final body = await Api._readJson(request,
        maxBytes: action == 'chat' ? 16 << 20 : 2 << 20);
    switch (action) {
      case 'code':
        return jsonResponse(200, {'code': await aiLab.newCode(id)});
      case 'datasets':
        await aiLab.setRunDatasets(id, body['datasetIds'],
            senses: body['senses']);
        return jsonResponse(200, {'ok': true});
      case 'further':
        final run = await aiLab.trainFurther(id, body);
        await store.logActivity(
            'ai_lab_run', '${run.config['name']} set up for more training');
        return jsonResponse(200, {'ok': true});
      case 'further-cancel':
        await aiLab.cancelFurther(id);
        return jsonResponse(200, {'ok': true});
      case 'stop':
        await aiLab.requestStop(id);
        return jsonResponse(200, {'ok': true});
      case 'delete':
        await aiLab.deleteRun(id);
        return jsonResponse(200, {'ok': true});
      case 'chat':
        return _aiLabAsk(aiLab.run(id), body);
      case 'chat-cancel':
        final chat = aiLab.chat(aiLab.run(id));
        if (body['ids'] case final List ids) {
          ids.whereType<String>().forEach(chat.cancel);
        }
        return jsonResponse(200, {'ok': true});
    }
    return errorResponse(404, 'not_found', 'Not found.');
  }

  Response _aiLabAsk(AiLabRun run, Map<String, dynamic> body) {
    final messages = aiLabChatMessages(body['messages'],
        senses: (run.config['senses'] as List? ?? const []).cast<String>());
    final chat = aiLab.chat(run);
    if (!chat.open) {
      throw const AiLabProblem(
          'No Colab session is open for this model. Run the notebook again.',
          status: 409);
    }
    final temperature = body['temperature'];
    final question = {
      'messages': messages,
      'maxTokens': 600,
      'temperature':
          temperature is num ? temperature.clamp(0, 1.5).toDouble() : 0.7,
    };
    final compare = body['compare'] == true && run.config['kind'] == 'finetune';
    return jsonResponse(200, {
      'ids': chat.ask([
        {...question, 'base': false},
        if (compare) {...question, 'base': true},
      ]),
    });
  }

  // ---- notebook

  File _aiLabFile(String name) {
    for (final folder in ['ai_lab', '/seed/ai_lab']) {
      final file = File('$folder/$name');
      if (file.existsSync()) return file;
    }
    throw const AiLabProblem('The AI Lab files are missing on the server.',
        status: 500);
  }

  Response _aiLabTrainer(Request request, AiLabRun run) =>
      Response(200, body: _aiLabFile('trainer.py').readAsBytesSync(), headers: {
        'Content-Type': 'text/x-python; charset=utf-8',
        'Cache-Control': 'no-store',
      });

  Future<Response> _aiLabJob(Request request, AiLabRun run) async {
    final session = request.url.queryParameters['session'] ?? '';
    if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(session)) {
      throw const AiLabProblem('Malformed request.');
    }
    await store.logActivity(
        'ai_lab_run', '${run.config['name']} opened in Colab');
    return jsonResponse(200, await aiLab.connect(run, session));
  }

  Response _aiLabDatasetFile(AiLabRun run, String id) {
    final file = aiLab.datasetFile(id);
    if (!run.datasetIds.contains(id) || !file.existsSync()) {
      return errorResponse(404, 'not_found', 'This run has no such dataset.');
    }
    return Response(200, body: file.openRead(), headers: {
      'Content-Type': 'application/x-ndjson; charset=utf-8',
      'Cache-Control': 'no-store',
    });
  }

  Future<Response> _aiLabChatPoll(
      Request request, AiLabRun run, String action) async {
    final body = await Api._readJson(request, maxBytes: 256 * 1024);
    if (body['session'] != run.session) {
      return jsonResponse(200, {'stop': true, 'cancel': true});
    }
    final chat = aiLab.chat(run);
    switch (action) {
      case 'next':
        // Well under the time after which a proxy would cut the request.
        final next = await chat.next(const Duration(seconds: 20));
        return jsonResponse(200, {if (next != null) 'request': next});
      case 'reply':
        final id = body['id'];
        final text = body['text'];
        if (id is! String || text is! String) {
          throw const AiLabProblem('Malformed request.');
        }
        final error = body['error'];
        final cancel = chat.write(id, {
          'text': text,
          'done': body['done'] == true,
          if (error is String)
            'error': error.length > 300 ? error.substring(0, 300) : error,
          for (final key in ['seconds', 'tokens'])
            if (body[key] case final num value when value.isFinite) key: value,
        });
        return jsonResponse(200, {'cancel': cancel});
      case 'close':
        chat.close();
        return jsonResponse(200, {'ok': true});
    }
    return errorResponse(404, 'not_found', 'Not found.');
  }
}
