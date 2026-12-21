part of 'api.dart';

/// One ticked side of a match, as the form sent it.
typedef _ArenaSide = ({String name, String effort, String vendor, String file});

/// The admin dashboard's arena.ai screen (`/admin/arena`): the streamed
/// browser and the form that turns what the operator downloaded there into
/// benchmark entries. See `arena_browser.dart` and `arena_browser/README.md`.
extension ArenaBrowserApi on Api {
  static const _assets = {
    'arena.css': 'text/css; charset=utf-8',
    'arena.js': 'text/javascript; charset=utf-8',
    'novnc.js': 'text/javascript; charset=utf-8',
  };

  /// Stricter than the dashboard's own policy: no inline scripts at all.
  static const _policy = "default-src 'none'; script-src 'self'; "
      "style-src 'self'; img-src 'self' data: blob:; connect-src 'self'; "
      "form-action 'none'; frame-ancestors 'none'; base-uri 'none'";

  List<int> _arenaAsset(String name) {
    for (final folder in ['arena_browser/web', '/seed/arena']) {
      final file = File('$folder/$name');
      if (file.existsSync()) return file.readAsBytesSync();
    }
    throw FileSystemException('The arena.ai screen is missing', name);
  }

  Response _adminArenaPage(Request request) =>
      Response.ok(_arenaAsset('index.html'), headers: {
        'Content-Type': 'text/html; charset=utf-8',
        'Content-Security-Policy': _policy,
      });

  Response _adminArenaAsset(Request request, String name) {
    final type = _assets[name];
    if (type == null) return errorResponse(404, 'not_found', 'Not found.');
    return Response.ok(_arenaAsset(name), headers: {'Content-Type': type});
  }

  Response get _arenaOff => errorResponse(503, 'arena_off',
      'The arena.ai browser isn\'t set up (LUMA_ARENA_BROWSER_DIR).');

  Future<Response> _adminArenaState(Request request) async {
    final folder = arenaBrowser;
    if (folder == null) return jsonResponse(200, {'configured': false});
    final files = await folder.files();
    _arenaBroken.removeWhere((id, _) => !files.any((f) => f.id == id));
    for (final f in files) {
      if (!_arenaBroken.containsKey(f.id)) _commitArenaBroken(folder, f);
    }
    return jsonResponse(200, {
      'configured': true,
      ...await folder.status(),
      'files': [
        for (final f in files)
          {
            ...f.toJson(),
            if (f.content.needsBuild) 'broken': _arenaBrokenState(f),
          },
      ],
    });
  }

  /// Puts an unbuilt project's whole zip in the benchmarks repository's
  /// `broken` folder, where the operator fixes it by hand. Runs on its own:
  /// the upload can outlast the request that found the file.
  void _commitArenaBroken(ArenaBrowserFolder folder, ArenaFile file) {
    if (!file.content.needsBuild ||
        file.commitUrl.isNotEmpty ||
        !benchmarkGithub.enabled) {
      return;
    }
    // Stays after success: a listing read just before it still lacks the url.
    _arenaBroken[file.id] = '';
    unawaited(() async {
      try {
        final url = await benchmarkGithub.publishBroken(
            name: file.brokenName, bytes: await folder.bytes(file.id));
        await folder.setCommitted(file.id, url);
      } catch (e) {
        _arenaBroken[file.id] = '$e';
      }
    }());
  }

  Map<String, Object> _arenaBrokenState(ArenaFile file) {
    if (file.commitUrl.isNotEmpty) {
      return {'state': 'committed', 'url': file.commitUrl};
    }
    return switch (_arenaBroken[file.id]) {
      null => {'state': 'off'},
      '' => {'state': 'committing'},
      final error => {'state': 'failed', 'error': error},
    };
  }

  /// "Try again" on a zip whose commit failed.
  Future<Response> _adminArenaBroken(Request request, String id) async {
    final folder = arenaBrowser;
    if (folder == null) return _arenaOff;
    final file = await folder.read(id);
    if (file == null) {
      return errorResponse(404, 'not_found', 'That file is gone.');
    }
    if (_arenaBroken[id] != '') _commitArenaBroken(folder, file);
    return jsonResponse(200, {'ok': true});
  }

  /// What the form needs once: the tests, companies and reasoning levels.
  Future<Response> _adminArenaSetup(Request request) async =>
      jsonResponse(200, {
        'models': [
          for (final m in arenaKnownModels([
            for (final e in await aiBenchmarks.editableEntries())
              (model: e['model'] as String, vendor: e['vendor'] as String),
          ]))
            {'name': m.name, 'vendor': m.vendor},
        ],
        'tests': [
          for (final e in kBenchmarkPrompts.entries)
            if (arenaTakesKind(e.key)) {'value': e.key, 'label': e.value.label},
        ],
        'vendors': [
          for (final e in Api._bmVendors.entries)
            {'value': e.key, 'label': e.value},
        ],
        'efforts': [
          for (final e in {...kBenchmarkEfforts, 'max': 'Max'}.entries)
            if (e.key != 'none')
              {'value': e.key, 'label': e.key.isEmpty ? 'Not shown' : e.value},
        ],
      });

  /// Which tests the model in `?model=` still needs at `?effort=`.
  Future<Response> _adminArenaTodo(Request request) async {
    final query = request.url.queryParameters;
    final model = (query['model'] ?? '').trim();
    if (model.isEmpty) {
      return errorResponse(400, 'bad_request', 'Fill in the model first.');
    }
    final tests = arenaTodo(
        model: model,
        effort: query['effort'] ?? '',
        entries: [
          for (final s in await aiBenchmarks.authoredScenes())
            (kind: s.kind, model: s.model),
        ]);
    return jsonResponse(200, {
      'tests': [
        for (final t in tests)
          {
            'value': t.kind,
            'label': t.label,
            'done': t.done,
            'levels': [...t.levels],
          },
      ],
    });
  }

  Response _adminArenaPrompt(Request request, String kind) =>
      arenaTakesKind(kind)
          ? jsonResponse(200, {'prompt': benchmarkPromptFor(kind)})
          : errorResponse(404, 'not_found', 'There is no such test.');

  Future<Response> _adminArenaOpen(Request request) async {
    final folder = arenaBrowser;
    if (folder == null) return _arenaOff;
    final mode = (await Api._readJson(request))['mode'];
    if (mode is! String || !kArenaModes.containsKey(mode)) {
      return errorResponse(400, 'bad_request', 'Pick how to play the match.');
    }
    await folder.open(mode);
    return jsonResponse(200, {'ok': true});
  }

  Future<Response> _adminArenaStop(Request request) async {
    final folder = arenaBrowser;
    if (folder == null) return _arenaOff;
    await folder.stop();
    return jsonResponse(200, {'ok': true});
  }

  Future<Response> _adminArenaCopied(Request request) async {
    final folder = arenaBrowser;
    if (folder == null) return _arenaOff;
    final body = await Api._readJson(request, maxBytes: 20 * 1024 * 1024);
    final text = body['text'];
    if (text is! String || text.trim().isEmpty) {
      return errorResponse(400, 'bad_request', 'There is nothing to keep.');
    }
    final file = await folder.addCopied(text);
    return jsonResponse(200, {'file': file?.toJson()});
  }

  Future<Response> _adminArenaDelete(Request request, String id) async {
    final folder = arenaBrowser;
    if (folder == null) return _arenaOff;
    await folder.delete(id);
    return jsonResponse(200, {'ok': true});
  }

  /// Carries the screen between the dashboard and the container. The bytes
  /// are the VNC protocol and pass through unread.
  ///
  /// Whoever holds this stream holds the operator's arena.ai sign-in, so it
  /// takes a dashboard session (not the bare admin key), refuses a page from
  /// any other site, and closes when that session ends.
  Future<Response> _adminArenaSocket(Request request) async {
    final folder = arenaBrowser;
    if (folder == null) return _arenaOff;
    if (!_hasValidAdminSession(request)) {
      return errorResponse(401, 'unauthorized', 'Sign in again.');
    }
    if (request.headers['origin'] == null || !_sameOrigin(request)) {
      return errorResponse(403, 'forbidden', 'Not from this site.');
    }
    if ((request.headers['upgrade'] ?? '').toLowerCase() != 'websocket') {
      return errorResponse(400, 'bad_request', 'This is a WebSocket.');
    }
    final Socket screen;
    try {
      screen = await folder.connect();
    } on Object {
      return errorResponse(
          503, 'arena_off', 'The arena.ai browser isn\'t running.');
    }
    final upgrade = webSocketHandler((WebSocketChannel viewer, String? _) {
      final session = Timer.periodic(const Duration(seconds: 30), (_) {
        if (!_hasValidAdminSession(request)) screen.destroy();
      });
      // addStream waits for the slower side, so a slow connection never
      // piles the screen up in memory.
      unawaited(viewer.sink
          .addStream(screen)
          .catchError((Object _) {})
          .whenComplete(() => viewer.sink.close().catchError((Object _) {})));
      unawaited(screen
          .addStream(viewer.stream
              .where((m) => m is List<int>)
              .map((m) => m as List<int>))
          .catchError((Object _) {})
          .whenComplete(() {
        session.cancel();
        screen.destroy();
      }));
    }, pingInterval: const Duration(seconds: 25));
    try {
      return await upgrade(request);
    } on HijackException {
      rethrow;
    } catch (_) {
      screen.destroy();
      rethrow;
    }
  }

  /// Turns the ticked sides of a match into benchmark entries. Both are
  /// checked before either is saved.
  Future<Response> _adminArenaImport(Request request) async {
    final folder = arenaBrowser;
    if (folder == null) return _arenaOff;
    final body = await Api._readJson(request);
    Response bad(String message) => errorResponse(400, 'bad_request', message);

    final kind = body['kind'];
    final mode = body['mode'];
    final result = body['result'];
    if (kind is! String || !arenaTakesKind(kind)) {
      return bad('Pick the test first.');
    }
    if (mode is! String || !kArenaModes.containsKey(mode)) {
      return bad('Pick how the match was played.');
    }
    if (result is! String || !const {'', 'a', 'b', 'tie'}.contains(result)) {
      return bad('Pick who won.');
    }

    final names = <String, String>{};
    final wanted = <String, _ArenaSide>{};
    final used = <String>{};
    for (final side in const ['a', 'b']) {
      final j = body[side];
      if (j is! Map<String, dynamic>) continue;
      String field(String key) =>
          j[key] is String ? (j[key] as String).trim() : '';
      final label = side == 'a' ? 'model A' : 'model B';
      final effort = field('effort');
      if (effort.isNotEmpty &&
          effort != 'max' &&
          !kBenchmarkEfforts.containsKey(effort)) {
        return bad('Unknown reasoning level "$effort".');
      }
      final name = field('name').isEmpty
          ? ''
          : benchmarkDisplayName(field('name'), effort);
      names[side] = name;
      final file = field('file');
      if (file.isNotEmpty && !used.add(file)) {
        return bad('Both models point at the same file.');
      }
      if (j['keep'] != true) continue;
      if (name.isEmpty) return bad('Fill in the name of $label.');
      if (file.isEmpty) return bad('Pick the file of $label.');
      wanted[side] =
          (name: name, effort: effort, vendor: field('vendor'), file: file);
    }
    if (wanted.isEmpty) return bad('Tick at least one model to keep.');
    if (_arenaImporting) {
      return errorResponse(409, 'busy', 'A match is already being saved.');
    }

    _arenaImporting = true;
    try {
      final taken = {
        for (final e in await aiBenchmarks.editableEntries()) e['id'] as String,
        for (final j in _benchmarkGenJobs)
          if (j.status == 'running') j.sceneId,
      };
      final ready =
          <({_ArenaSide side, String id, String description, List<int> bytes})>[];
      for (final MapEntry(:key, :value) in wanted.entries) {
        final file = await folder.read(value.file);
        if (file == null) {
          return errorResponse(
              404, 'not_found', 'The file of ${value.name} is gone.');
        }
        final content = file.content;
        if (content.problem.isNotEmpty) {
          return bad('${value.name}: ${content.problem}');
        }
        if (!content.page && !kWeaponSkinGuns.containsKey(kind)) {
          return bad('${value.name}: "${file.name}" has no HTML page in it.');
        }
        final id = benchmarkSceneId(kind, value.name, value.effort, taken);
        taken.add(id);
        final description = arenaDescription(
            mode: mode,
            side: key,
            result: result,
            opponent: names[key == 'a' ? 'b' : 'a'] ?? '');
        try {
          final bytes =
              await aiBenchmarks.prepareScene(kind, utf8.encode(content.text));
          AiBenchmarkStore.validateUpload(
              kind: kind,
              id: id,
              model: value.name,
              vendor: value.vendor,
              description: description,
              bytes: bytes);
          ready.add((
            side: value,
            id: id,
            description: description,
            bytes: bytes,
          ));
        } on ArgumentError catch (e) {
          return bad('${value.name}: ${e.message}');
        } on DocumentRunnerUnavailable catch (e) {
          return errorResponse(503, 'documents', e.message);
        }
      }

      final saved = <Map<String, Object>>[];
      for (final r in ready) {
        final entry = await aiBenchmarks.saveUpload(
          kind: kind,
          id: r.id,
          model: r.side.name,
          vendor: r.side.vendor,
          description: r.description,
          bytes: r.bytes,
          harness: mode == 'agent' ? 'agent' : 'api',
        );
        await folder.delete(r.side.file);
        saved.add({
          'id': r.id,
          'name': r.side.name,
          ...await _publishBenchmarkScene(entry,
              kind: kind, id: r.id, bytes: r.bytes),
        });
      }
      return jsonResponse(200, {'saved': saved});
    } finally {
      _arenaImporting = false;
      await logArenaUsage();
    }
  }

  /// Puts every arena.ai entry that AI Usage doesn't have yet in it, with
  /// estimated tokens. Runs at startup and after a save, so entries from
  /// before this existed, or marked by hand, are picked up too.
  Future<void> logArenaUsage() async {
    try {
      final owner = store.userIdByEmail[benchmarkRepairOwner];
      if (owner == null) return;
      final entries = [
        for (final e in await aiBenchmarks.editableEntries())
          if (isArenaEntry(e['description'] as String) ||
              arenaOlderEntries.containsKey(e['id']))
            e,
      ];
      if (entries.isEmpty) return;
      final times = await aiBenchmarks.sceneTimes();
      final runs = await _benchmarkRunLog.runs();
      final catalogIds = [for (final m in aiCatalog.models) m.id];
      final found = <String, BenchmarkTokenUse>{};
      for (final e in entries) {
        final older = arenaOlderEntries[e['id']];
        final usage = arenaUsageEstimate(
            kind: e['kind'] as String,
            model: e['model'] as String,
            agent: e['harness'] == 'agent',
            runs: runs,
            catalogIds: catalogIds,
            modelId: older?.model);
        if (usage == null) continue;
        if (BenchmarkTokenUse.of(usage, estimated: true) case final use?) {
          found[e['id'] as String] = use;
        }
        await aiUsage.recordCall(owner,
            feature: kArenaUsageFeature,
            upstream: kArenaUsageUpstream,
            model: usage.model!,
            usage: usage,
            includeInUsage: true,
            atMs: older?.atMs ??
                times[e['id']] ??
                DateTime.now().millisecondsSinceEpoch,
            id: arenaUsageId(e['id'] as String));
      }
      await aiBenchmarks.addTokenUses(found);
    } catch (e) {
      stderr.writeln('[luma] could not log arena.ai usage: $e');
    }
  }
}
