part of 'api.dart';

const _benchmarkEditMaxPrompt = 4000;
const _benchmarkEditMaxJobs = 24;
const _benchmarkEditMaxRunning = 3;

class _BenchmarkEditJob {
  _BenchmarkEditJob({
    required this.sceneId,
    required this.kind,
    required this.name,
    required this.route,
    required List<int> source,
  })  : original = source,
        originalHash = c.sha256.convert(source);

  final id =
      randomBytes(12).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  final String sceneId;
  final String kind;
  final String name;
  final AiModeRoute route;
  final c.Digest originalHash;
  final int startedAtMs = DateTime.now().millisecondsSinceEpoch;
  String state = 'running';
  String detail = 'Preparing a small edit…';
  bool deciding = false;
  List<int>? original;
  List<int>? edited;

  bool get pending => state == 'running' || state == 'ready';

  void finish(String result, String message) {
    state = result;
    detail = message;
    original = null;
    edited = null;
  }

  Map<String, Object> toJson() => {
        'id': id,
        'sceneId': sceneId,
        'kind': kind,
        'name': name,
        'upstream': route.upstream.label,
        'model': route.model,
        'effort': route.reasoningEffort ?? '',
        'state': state,
        'detail': detail,
        'startedAtMs': startedAtMs,
      };
}

extension BenchmarkEditApi on Api {
  bool _isEditableBenchmark(String? kind) =>
      kind != null && AiBenchmarkStore.extForKind(kind) == 'html';

  Future<Response> _adminBenchmarkEditCatalog(Request request) async {
    final reports = <String, List<Map<String, String>>>{};
    for (final report in benchmarkReports.pending) {
      (reports[report.contestant] ??= []).add({
        'reason': report.reason,
        'note': report.note,
      });
    }
    final entries = await aiBenchmarks.editableEntries();
    return jsonResponse(200, {
      'entries': [
        for (final reported in [true, false])
          for (final entry in entries)
            if (reports.containsKey(entry['id']) == reported)
              {
                ...entry,
                'reports': reports[entry['id']] ?? const [],
                'editable': _isEditableBenchmark(entry['kind'] as String?),
              },
      ],
      'keys': [
        for (final key in config.benchmarkApiUpstreams)
          {'upstream': key.name, 'label': key.label},
      ],
      'efforts': [
        for (final effort in kBenchmarkEfforts.entries)
          {
            'value': effort.key,
            'label': switch (effort.key) {
              '' => "Model's default",
              'none' => 'None',
              'xhigh' => 'Extra high',
              _ => effort.value,
            },
          },
      ],
    });
  }

  Future<Response> _adminBenchmarkEditModelList(Request request) async {
    final key = AiUpstream.parseAny(request.url.queryParameters['upstream']);
    if (key == null || !config.benchmarkApiUpstreams.contains(key)) {
      return errorResponse(
          400, 'no_key', 'Choose a configured server API key.');
    }
    return jsonResponse(200, {'models': await _benchmarkEditModels(key)});
  }

  Response _adminBenchmarkEditState(Request request) => jsonResponse(200, {
        'jobs': [
          for (final job in _benchmarkEditJobs.values.toList().reversed)
            job.toJson()
        ],
      }).change(headers: {'Cache-Control': 'no-store'});

  Future<Response> _adminBenchmarkEditStart(Request request) async {
    final body = await Api._readJson(request, maxBytes: 32 * 1024);
    String field(String key) => (body[key] as String?)?.trim() ?? '';

    final sceneId = field('sceneId');
    final kind = AiBenchmarkStore.kindOfId(sceneId);
    if (!_isEditableBenchmark(kind)) {
      return errorResponse(400, 'bad_scene', 'Choose an HTML benchmark scene.');
    }
    final upstream = AiUpstream.parseAny(field('upstream'));
    if (upstream == null || !config.benchmarkApiUpstreams.contains(upstream)) {
      return errorResponse(
          400, 'no_key', 'Choose a configured server API key.');
    }
    final model = field('model');
    final effort = field('effort');
    if (!isValidAiModelId(model) || !kBenchmarkEfforts.containsKey(effort)) {
      return errorResponse(
          400, 'bad_model', 'Choose a model and a valid reasoning level.');
    }
    final prompt = field('prompt');
    if (prompt.isEmpty || prompt.length > _benchmarkEditMaxPrompt) {
      return errorResponse(400, 'bad_prompt',
          'Describe the small fix in up to $_benchmarkEditMaxPrompt characters.');
    }

    final source = await aiBenchmarks.storedScene(sceneId);
    if (source == null) {
      return errorResponse(404, 'not_found', 'The benchmark scene is missing.');
    }
    if (source.bytes.length > _benchmarkEditMaxSourceBytes) {
      return errorResponse(413, 'scene_too_large',
          'This scene is too large for the small-edit tool.');
    }
    final entry = await aiBenchmarks.rosterEntry(sceneId);
    final jobs = _benchmarkEditJobs.values;
    if (jobs.any((job) => job.sceneId == sceneId && job.pending)) {
      return errorResponse(409, 'edit_pending',
          'Finish reviewing the existing edit for this scene.');
    }
    if (jobs.where((job) => job.state == 'running').length >=
        _benchmarkEditMaxRunning) {
      return errorResponse(
          409, 'edit_busy', 'Wait for a running edit to finish.');
    }
    if (jobs.length >= _benchmarkEditMaxJobs) {
      final settled = jobs.where((job) => !job.pending).firstOrNull;
      if (settled == null) {
        return errorResponse(409, 'review_queue_full',
            'Review a finished edit before starting another.');
      }
      _benchmarkEditJobs.remove(settled.id);
    }
    final job = _BenchmarkEditJob(
      sceneId: sceneId,
      kind: kind!,
      name: entry?.model ?? sceneId,
      route: AiModeRoute(upstream, model,
          reasoningEffort: effort.isEmpty ? null : effort),
      source: source.bytes,
    );
    _benchmarkEditJobs[job.id] = job;
    unawaited(_runBenchmarkEdit(job, prompt, source.bytes));
    return jsonResponse(202, {'job': job.toJson()});
  }

  Future<void> _runBenchmarkEdit(
      _BenchmarkEditJob job, String prompt, List<int> original) async {
    try {
      job.edited = await _proposeBenchmarkEdit(job, prompt, original);
      job.state = 'ready';
      job.detail = 'Ready to compare.';
    } on ArgumentError catch (error) {
      job.finish('failed', '${error.message}');
    } on StateError catch (error) {
      job.finish('failed', '${error.message}');
    } on FormatException catch (error) {
      job.finish('failed', error.message);
    } on RepairHttpStatus catch (error) {
      job.finish('failed', '$error');
    } on RepairTimeout catch (error) {
      job.finish('failed', error.message);
    } catch (error, trace) {
      stderr.writeln(
          '[luma] benchmark edit ${job.sceneId} failed: $error\n$trace');
      job.finish('failed',
          'Could not prepare an edit. Check the server logs and try again.');
    }
  }

  Future<Response> _adminBenchmarkEditCurrent(Request request) async {
    final id = request.params['id']!;
    final scene = _isEditableBenchmark(AiBenchmarkStore.kindOfId(id))
        ? await aiBenchmarks.readScene(id)
        : null;
    return scene == null
        ? errorResponse(404, 'not_found', 'No viewable scene with that id.')
        : _benchmarkEditSandbox(scene.bytes);
  }

  Future<Response> _adminBenchmarkEditPreview(Request request) async {
    final job = _benchmarkEditJobs[request.params['id']];
    final bytes = job?.state == 'ready'
        ? switch (request.params['version']) {
            'original' => job!.original,
            'edited' => job!.edited,
            _ => null,
          }
        : null;
    return bytes == null
        ? errorResponse(
            404, 'not_found', 'This preview is no longer available.')
        : _benchmarkEditSandbox(
            await aiBenchmarks.sceneForViewing(job!.sceneId, bytes));
  }

  Response _benchmarkEditSandbox(List<int> bytes) =>
      Response(200, body: bytes, headers: {
        'Content-Type': 'text/html; charset=utf-8',
        'Content-Security-Policy': 'sandbox allow-scripts allow-pointer-lock; '
            "default-src * data: blob: 'unsafe-inline' 'unsafe-eval'; "
            "frame-ancestors 'self'; frame-src 'none'; form-action 'none'",
        'Cache-Control': 'no-store',
        'Referrer-Policy': 'no-referrer',
      });

  Future<Response> _adminBenchmarkEditDecide(Request request) async {
    final job = _benchmarkEditJobs[request.params['id']];
    if (job == null) {
      return errorResponse(404, 'not_found', 'No edit with that id.');
    }
    final keep = (await Api._readJson(request, maxBytes: 1024))['keep'];
    final result = switch (keep) {
      'original' => 'kept_original',
      'edited' => 'kept_edited',
      'still_not_fixed' => 'still_not_fixed',
      _ => null,
    };
    if (result == null) {
      return errorResponse(400, 'bad_choice', 'Choose a review action.');
    }
    if (job.state == result) {
      return jsonResponse(200, {'job': job.toJson()});
    }
    final edited = job.edited;
    if (job.state != 'ready' || edited == null || job.deciding) {
      return errorResponse(
          409, 'edit_not_ready', 'This edit is not available for review.');
    }
    if (result != 'kept_edited') {
      job.finish(result, 'Edit discarded.');
      return jsonResponse(200, {'job': job.toJson()});
    }

    job.deciding = true;
    try {
      if (!await aiBenchmarks.replaceSceneIfCurrent(
          job.sceneId, job.originalHash, edited)) {
        return errorResponse(409, 'scene_changed',
            'The live scene changed after this edit started. Discard this edit and start from the current scene.');
      }
      job.finish(result, 'Edited scene saved.');
      try {
        final render = await previewRenders.enqueue([job.sceneId]);
        if (render == null || render == 'queued') {
          job.detail =
              'Edited scene saved. Banner ${render ?? 'render started'}.';
        } else {
          job.detail = 'Edited scene saved. Banner render unavailable.';
        }
      } catch (error) {
        stderr.writeln(
            '[luma] could not render edited benchmark ${job.sceneId}: $error');
        job.detail = 'Edited scene saved. Banner render unavailable.';
      }
      return jsonResponse(200, {'job': job.toJson()});
    } finally {
      job.deciding = false;
    }
  }

  Response _adminBenchmarkEditDismiss(Request request) {
    final id = request.params['id'];
    final job = _benchmarkEditJobs[id];
    if (job != null && (job.pending || job.deciding)) {
      return errorResponse(
          409, 'edit_pending', 'Finish or discard this edit first.');
    }
    _benchmarkEditJobs.remove(id);
    return jsonResponse(200, {'dismissed': true});
  }
}
