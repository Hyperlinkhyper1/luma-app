part of '../tool_benchmarks.dart';

/// One reply of the model with the answers to its calls, as they sit in the
/// conversation.
class _Exchange {
  _Exchange(this.messages);

  /// The assistant's message first, then one per answered call.
  final List<Map<String, dynamic>> messages;

  List<Map<String, dynamic>> get calls => [
        for (final c in messages.first['tool_calls'] as List) c as Map<String, dynamic>,
      ];

  List<String> get answers => [for (final m in messages.skip(1)) '${m['content']}'];

  /// The same for two exchanges that did the same and were told the same.
  late final String same = jsonEncode([
    for (final c in calls) c['function'],
    ...answers,
  ]);

  /// What went wrong, with numbers left out, or null when anything worked.
  late final String? failure = answers.isEmpty || answers.any((a) => !a.startsWith(_failed))
      ? null
      : jsonEncode([
          for (final c in calls) (c['function'] as Map)['name'],
          for (final a in answers) a.replaceAll(RegExp(r'\d+'), '0'),
        ]);

  /// Only reads: two of those with work in between are no loop.
  late final bool looking = calls.every((c) => const {'list_sources', 'read_source', 'look_at_file'}.contains((c['function'] as Map)['name']));
}

/// How the answer to a call that changed nothing starts.
const _failed = 'This call failed and changed nothing: ';

List<_Exchange> _exchanges(List<Map<String, dynamic>> messages) {
  final out = <_Exchange>[];
  var open = false;
  for (final m in messages) {
    if (m['role'] == 'assistant') {
      open = m['tool_calls'] is List;
      if (open) out.add(_Exchange([m]));
    } else if (m['role'] == 'tool' && open) {
      out.last.messages.add(m);
    } else {
      open = false;
    }
  }
  return out;
}

/// The exchanges that only repeat an earlier one: the same calls with the same
/// answers within a few turns, or the same failure right after itself.
List<_Exchange> _repeats(List<Map<String, dynamic>> messages) {
  final kept = <_Exchange>[], extra = <_Exchange>[];
  String? failing;
  for (final e in _exchanges(messages)) {
    final near = kept.skip(math.max(0, kept.length - (e.looking ? 1 : 6)));
    if (near.any((k) => k.same == e.same) || e.failure != null && e.failure == failing) {
      extra.add(e);
    } else {
      kept.add(e);
    }
    failing = e.failure;
  }
  return extra;
}

/// A run that can be picked up where it stopped: the conversation, the files
/// as the calls that made them, and the replay so far. Kept next to the run's
/// output for as long as the job isn't finished.
extension ToolCheckpoint on ToolBenchmarkRun {
  static const _version = 1;

  Map<String, Object?> save() => {
        'version': _version,
        'kind': kind,
        'prompt': prompt,
        'messages': messages,
        'failedCalls': failedCalls,
        'main': main.toState(),
        'helper': helper.toState(),
        'reviews': reviews,
        'sentBack': sentBack,
        'beforeReview': beforeReview,
        'summary': workspace.summary,
        'read': [...workspace.read],
        'readBeforeFirstFile': workspace.readBeforeFirstFile?.toList(),
        'files': [
          for (final f in workspace.files.values)
            {
              'name': f.name,
              'title': f.title,
              'theme': f.theme,
              'calls': f.calls,
              'scenes': f.scenes,
              'content': f.content,
              'imageWidth': f.imageWidth,
              'imageHeight': f.imageHeight,
              'glbBytes': f.glbBytes,
              'report': f.report,
              'reviewedAt': f.reviewedAt,
              'sentBack': f.sentBack,
            },
        ],
        'replay': {
          'done': recorder.now,
          'generating': recorder.generating,
          'events': recorder.events,
          'calls': recorder.calls,
          'versions': recorder.versions,
          'images': recorder.images,
        },
      };

  /// Goes back to where [saved] was made, ready for [run] to go on.
  void restore(Map<String, dynamic> saved) {
    if (saved['version'] != _version || saved['kind'] != kind) {
      throw const FormatException('This run was saved by another version of the test.');
    }
    List<Map<String, dynamic>> maps(Object? list) => [...(list as List? ?? const []).cast<Map<String, dynamic>>()];
    messages
      ..clear()
      ..addAll(maps(saved['messages']));
    // The tools may have changed since; through ScaleDown they are in here.
    if (messages.firstOrNull?['role'] == 'system') {
      messages[0] = {'role': 'system', 'content': toolSystemPrompt(scaleDown: scaleDown)};
    }
    failedCalls = saved['failedCalls'] as int;
    main.restore(saved['main'] as Map<String, dynamic>);
    helper.restore(saved['helper'] as Map<String, dynamic>);
    reviews = saved['reviews'] as int;
    sentBack = saved['sentBack'] as int;
    beforeReview = saved['beforeReview'] == null ? null : [for (final c in maps(saved['beforeReview'])) ToolCheck.fromJson(c)];
    final replay = saved['replay'] as Map<String, dynamic>;
    recorder.restore(replay);
    workspace
      ..summary = saved['summary'] as String?
      ..readBeforeFirstFile = (saved['readBeforeFirstFile'] as List?)?.cast<String>().toSet()
      ..read.addAll((saved['read'] as List).cast<String>());
    for (final f in maps(saved['files'])) {
      final file = ToolFile(f['name'] as String, f['title'] as String, f['theme'] as Map<String, dynamic>)
        ..scenes = maps(f['scenes'])
        ..content = f['content'] as String
        ..imageWidth = (f['imageWidth'] as num?)?.toInt() ?? 1920
        ..imageHeight = (f['imageHeight'] as num?)?.toInt() ?? 1080
        ..glbBytes = (f['glbBytes'] as num?)?.toInt() ?? 0
        ..report = f['report'] as Map<String, dynamic>
        ..reviewedAt = f['reviewedAt'] as int?
        ..sentBack = (f['sentBack'] as List).cast<String>();
      file.calls.addAll(maps(f['calls']));
      workspace.files[file.name] = file;
      _showLast(file);
    }
    _resume();
  }

  /// Rebuilds a run that was made before checkpoints were kept, from its
  /// stored replay [page] and the conversation's [transcript]: every call
  /// that worked is carried out once more. Only for a model that made its own
  /// calls; the transcript of a run through ScaleDown doesn't hold them.
  Future<void> rebuild(List<int> page, String transcript) async {
    final replay = toolReplayData(page);
    if (replay == null || scaleDown) throw const FormatException('This run can\'t be rebuilt.');
    _open();
    messages.addAll(_transcribed(transcript));
    for (final e in _exchanges(messages)) {
      for (final (i, call) in e.calls.indexed) {
        final answer = e.answers.elementAtOrNull(i);
        if (answer == null || answer.startsWith(_failed)) continue;
        final function = call['function'] as Map<String, dynamic>;
        await workspace._again('${function['name']}', ToolBenchmarkRun._arguments('${function['arguments']}'));
      }
    }
    final tokens = replay['mainTokens'] as Map<String, dynamic>? ?? const {};
    final speed = (tokens['tps'] as num?)?.toDouble() ?? 0;
    main.restore(tokens);
    recorder.restore({
      ...replay,
      'done': replay['total'],
      'generating': speed <= 0 ? 0 : (main.output * 1000 / speed).round(),
    });
    failedCalls = recorder.calls.where((c) => c['ok'] != true).length;
    for (final file in workspace.files.values) {
      if (file.office && file.calls.isNotEmpty) {
        file
          ..build = await workspace._build(file, file.calls)
          ..report = file.build!.report;
      }
      _showLast(file, keepBuild: true);
    }
    final summary = '${replay['summary'] ?? ''}';
    if (summary.isNotEmpty) workspace.summary = summary;
    _resume();
  }

  /// The pictures of [file] as the replay last showed them.
  void _showLast(ToolFile file, {bool keepBuild = false}) {
    final pages = [
      for (final p in recorder.versions[file.name]?.lastOrNull?['pages'] as List? ?? const [])
        (name: '${(p as Map)['n']}', jpeg: recorder.images[p['i'] as int]),
    ];
    if (file.ext == 'mp4') {
      const n = FilmRenderer.stillsPerScene;
      file.sceneStills = [
        for (var i = 0; i < file.scenes.length; i++) [for (final p in pages.skip(i * n).take(n)) p.jpeg],
      ];
    } else if (file.office && !keepBuild) {
      file.build = DocumentBuild(file: '', pages: pages, dpi: 84, report: file.report);
    }
  }

  /// Leaves out the replies at the end that did nothing, with the nudges they
  /// got. Those are why the run stopped, and a model that reads them back goes
  /// on the same way.
  bool _dropIdleEnd() {
    var dropped = false;
    while (true) {
      final at = messages.lastIndexWhere((m) => m['role'] == 'assistant');
      if (at < 2 || messages[at]['tool_calls'] is List) return dropped;
      final answer = messages.elementAtOrNull(at + 1);
      final idle = answer == null
          ? !scaleDown || parseScaleDownSteps('${messages[at]['content']}').isEmpty
          : !'${answer['content']}'.startsWith('Step ');
      if (!idle) return dropped;
      messages.removeRange(at, messages.length);
      dropped = true;
    }
  }

  /// Makes the conversation one that can go on: every call has an answer,
  /// nothing in it repeats itself, and the model knows where it is.
  void _resume() {
    for (final (id, call) in recorder.calls.indexed) {
      if (call['ok'] != null) continue;
      call.addAll({'ok': false, 'interrupted': true, 'label': 'Was interrupted'});
      recorder.effect(id);
    }
    final last = _exchanges(messages).lastOrNull;
    if (last != null) {
      for (final call in last.calls.skip(last.answers.length)) {
        messages.add({
          'role': 'tool',
          'tool_call_id': call['id'],
          'content': 'The run was interrupted before this call was carried out. Send it again if it is still needed.',
        });
      }
    }
    final finishes = scaleDown && workspace.nothingMade && _dropFinishes();
    final idled = _dropIdleEnd();
    final looped = _repeats(messages);
    _forget(looped);
    final stopped = workspace.summary != null;
    workspace.summary = null;
    if (stopped || finishes || idled || looped.isNotEmpty || messages.last['role'] == 'assistant') {
      final note = stopped && workspace.missing.isEmpty
          ? 'The job isn\'t finished yet — not every requirement from the brief has been met. $_leftToDo'
              'Review the brief, the sources, and your files, fix or complete anything that is missing or wrong, '
              'and ${scaleDown ? 'write a step that calls' : 'call'} finish when everything is ready.\n$standing'
          : idled
              ? _nudge
              : 'The job isn\'t finished yet, so go on with it from here. $standing';
      if (messages.isNotEmpty && messages.last['role'] == 'user') {
        messages.last = {...messages.last, 'content': '${messages.last['content']}\n\n$note'};
      } else {
        messages.add({'role': 'user', 'content': note});
      }
    }
  }
}

/// The messages in a [ToolBenchmarkRun.transcript].
List<Map<String, dynamic>> _transcribed(String text) {
  final heads = RegExp(r'(?:^|\n\n)\[(assistant|user|tool)\]\n').allMatches(text).toList();
  final out = <Map<String, dynamic>>[];
  final waiting = <Object?>[];
  for (final (i, head) in heads.indexed) {
    final role = head[1]!;
    final body = text.substring(head.end, i + 1 < heads.length ? heads[i + 1].start : text.length);
    if (role == 'tool') {
      if (waiting.isEmpty) throw const FormatException('An answer without a call.');
      out.add({'role': role, 'tool_call_id': waiting.removeAt(0), 'content': body});
      continue;
    }
    final at = role == 'assistant' ? body.lastIndexOf(RegExp(r'(?:^|\n)\[\n  \{\n    "id": ')) : -1;
    if (at < 0) {
      out.add({'role': role, 'content': body});
      continue;
    }
    final calls = (jsonDecode(body.substring(at)) as List).cast<Map<String, dynamic>>();
    waiting
      ..clear()
      ..addAll([for (final c in calls) c['id']]);
    out.add({
      'role': role,
      'content': at == 0 || body.substring(0, at).trim().isEmpty ? null : body.substring(0, at),
      'tool_calls': _sendable(calls),
    });
  }
  return out;
}

/// [calls] as they can go back to the model: some servers refuse a whole
/// request over one earlier call whose arguments aren't JSON.
List<Map<String, dynamic>> _sendable(List<Map<String, dynamic>> calls) => [
      for (final call in calls)
        () {
          final function = call['function'] as Map<String, dynamic>;
          final raw = '${function['arguments']}';
          try {
            jsonDecode(raw);
            return call;
          } on FormatException {
            Object? value;
            try {
              value = looseJson(raw);
            } on FormatException {
              value = {'not_json': raw.length > 2000 ? raw.substring(0, 2000) : raw};
            }
            return {
              ...call,
              'function': {...function, 'arguments': jsonEncode(value)},
            };
          }
        }(),
    ];
