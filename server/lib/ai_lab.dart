import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';

import 'ai_lab_dataset.dart';
import 'util.dart';

/// The AI Lab: the operator's own language models, set up in the admin
/// dashboard's AI Lab tab and trained in a Google Colab notebook.
///
/// This server never trains anything. It keeps the datasets, the runs and
/// what Colab reports about them. A notebook gets in with a run code, a
/// bearer token that opens that one run and nothing else (see
/// `api_ai_lab.dart`). Finished models live in the operator's own private
/// Hugging Face repos; the Hugging Face token stays in Colab.

/// Counted in real parameters, so models sold as "8B" (8.0 to 8.2) fit. The
/// trainer measures the model and enforces the same limit (`MAX_PARAMS`).
const kAiLabMaxParams = 8500000000;

/// How long a run code works.
const kAiLabCodeTtl = Duration(days: 14);

/// A session that hasn't reported for this long counts as gone.
const kAiLabSilence = Duration(seconds: 90);

const kAiLabMaxDatasets = 100;
const kAiLabMaxRuns = 200;

/// A teacher's answers carry token probabilities, so they take more room
/// than an upload may (see `ai_lab_teacher.dart`).
const kAiLabMaxTeacherBytes = 100 * 1024 * 1024;
const _maxMetricPoints = 2000;
const _maxLogLines = 400;
const _maxSamples = 60;

/// Open models to start from, checked on Hugging Face in December 2026. All
/// Apache-2.0 and usable without accepting a licence first. Any other model
/// within the limit can be typed in.
const kAiLabBaseModels = [
  (
    id: 'Qwen/Qwen3-8B',
    params: 8190735360,
    note: 'The strongest here, and about the most a free T4 can train.',
  ),
  (
    id: 'mistralai/Mistral-7B-Instruct-v0.3',
    params: 7248023552,
    note: 'Good at European languages.',
  ),
  (
    id: 'Qwen/Qwen3-4B',
    params: 4022468096,
    note: 'About twice as fast to train as the 8B.',
  ),
  (
    id: 'HuggingFaceTB/SmolLM3-3B',
    params: 3075098624,
    note: 'Small, with openly published training data.',
  ),
  (
    id: 'Qwen/Qwen3-1.7B',
    params: 2031739904,
    note: 'Quick runs, for trying out a dataset.',
  ),
  (
    id: 'Qwen/Qwen3-0.6B',
    params: 751632384,
    note: 'The fastest. Start here to test the whole chain.',
  ),
];

class AiLabShape {
  const AiLabShape(this.id, this.label, this.width, this.inner, this.layers,
      this.heads, this.vocab);

  final String id;
  final String label;
  final int width;
  final int inner;
  final int layers;
  final int heads;
  final int vocab;

  /// Parameters of a Llama-style model with tied embeddings: attention and
  /// feed-forward weights plus two norms per layer, a final norm, and the
  /// embedding table.
  int get params =>
      layers * (4 * width * width + 3 * width * inner + 2 * width) +
      width +
      vocab * width;

  /// This size for a model that already has its tokenizer and attention
  /// heads of [headWidth].
  AiLabShape fitted(int headWidth, int vocab) => AiLabShape(
      id, label, width, inner, layers, width ~/ headWidth, vocab);

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'width': width,
        'inner': inner,
        'layers': layers,
        'heads': heads,
        'vocab': vocab,
        'params': params,
      };
}

const kAiLabShapes = [
  AiLabShape('tiny', 'Tiny', 256, 688, 6, 8, 8192),
  AiLabShape('small', 'Small', 384, 1024, 8, 6, 16384),
  AiLabShape('medium', 'Medium', 512, 1408, 12, 8, 16384),
  AiLabShape('large', 'Large', 768, 2048, 12, 12, 16384),
];

/// What a model from scratch can grow to once it has been trained, on top of
/// [kAiLabShapes]. Widths are multiples of 64, so the attention heads of every
/// smaller size fit, and the biggest stays within 3B parameters.
const kAiLabGrowthShapes = [
  AiLabShape('xl', 'Extra large', 1024, 2752, 16, 16, 16384),
  AiLabShape('2xl', '2X large', 1280, 3456, 24, 20, 16384),
  AiLabShape('3xl', '3X large', 1536, 4096, 32, 24, 16384),
  AiLabShape('4xl', '4X large', 2048, 5632, 32, 32, 16384),
  AiLabShape('5xl', '5X large', 2560, 6912, 37, 40, 16384),
];

/// The sizes a model with this [shape] can grow to, smallest first.
List<AiLabShape> aiLabGrowth(Map<String, dynamic> shape) {
  final width = shape['width'] as int;
  return [
    for (final s in [...kAiLabShapes, ...kAiLabGrowthShapes])
      if (s.width > width)
        s.fitted(width ~/ (shape['heads'] as int), shape['vocab'] as int),
  ];
}

/// `owner/name` on Hugging Face.
final RegExp aiLabHubIdPattern =
    RegExp(r'^[A-Za-z0-9][\w.-]{0,95}/[A-Za-z0-9][\w.-]{0,95}$');

final RegExp _hubPartPattern = RegExp(r'^[\w.\-]{1,100}$');

int _now() => DateTime.now().millisecondsSinceEpoch;

String _newId() => [
      for (final byte in randomBytes(8)) byte.toRadixString(16).padLeft(2, '0')
    ].join();

String _clip(Object? value, int max) {
  final text = value is String ? value.trim() : '';
  return text.length > max ? text.substring(0, max) : text;
}

class AiLabDataset {
  AiLabDataset({
    required this.id,
    required this.name,
    required this.kind,
    required this.createdAtMs,
    this.format = 'chat',
    this.examples = 0,
    this.bytes = 0,
    this.hubId,
    this.hubConfig,
    this.hubSplit,
    this.maxExamples,
    this.senses = const [],
    this.teacher,
  });

  factory AiLabDataset.fromJson(Map<String, dynamic> j) => AiLabDataset(
        id: j['id'] as String,
        name: j['name'] as String,
        kind: j['kind'] as String,
        createdAtMs: j['createdAtMs'] as int,
        format: j['format'] as String? ?? 'chat',
        examples: j['examples'] as int? ?? 0,
        bytes: j['bytes'] as int? ?? 0,
        hubId: j['hubId'] as String?,
        hubConfig: j['hubConfig'] as String?,
        hubSplit: j['hubSplit'] as String?,
        maxExamples: j['maxExamples'] as int?,
        senses: (j['senses'] as List? ?? const []).cast<String>(),
        teacher: j['teacher'] as Map<String, dynamic>?,
      );

  final String id;
  final String name;

  /// `upload` (stored here) or `hub` (streamed from Hugging Face by Colab).
  final String kind;
  final int createdAtMs;
  String format;
  int examples;
  int bytes;
  final String? hubId;
  final String? hubConfig;
  final String? hubSplit;
  final int? maxExamples;

  /// Which of [kAiLabSenses] its questions are about, besides text.
  final List<String> senses;

  /// For answers written by a bigger model: which one, its settings and how
  /// far it is. `status` is `reading` or `asking` while it works, and then
  /// `done`, `stopped` or `failed`.
  final Map<String, dynamic>? teacher;

  bool get teacherBusy =>
      const {'reading', 'asking'}.contains(teacher?['status']);

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'kind': kind,
        'createdAtMs': createdAtMs,
        'format': format,
        'examples': examples,
        'bytes': bytes,
        if (hubId != null) 'hubId': hubId,
        if (hubConfig != null) 'hubConfig': hubConfig,
        if (hubSplit != null) 'hubSplit': hubSplit,
        if (maxExamples != null) 'maxExamples': maxExamples,
        if (senses.isNotEmpty) 'senses': senses,
        if (teacher != null) 'teacher': teacher,
      };
}

class AiLabRun {
  AiLabRun({
    required this.id,
    required this.config,
    required this.datasetIds,
    required this.createdAtMs,
    this.status = 'waiting',
    this.step = 0,
    this.totalSteps = 0,
    this.startedAtMs,
    this.lastSeenMs,
    this.finishedAtMs,
    this.error,
    this.codeHash,
    this.codeExpiresAtMs = 0,
    this.session,
    this.stopRequested = false,
    this.trained,
    Map<String, dynamic>? info,
  }) : info = info ?? {};

  factory AiLabRun.fromJson(Map<String, dynamic> j) => AiLabRun(
        id: j['id'] as String,
        config: j['config'] as Map<String, dynamic>,
        datasetIds: (j['datasetIds'] as List).cast<String>(),
        createdAtMs: j['createdAtMs'] as int,
        status: j['status'] as String,
        step: j['step'] as int? ?? 0,
        totalSteps: j['totalSteps'] as int? ?? 0,
        startedAtMs: j['startedAtMs'] as int?,
        lastSeenMs: j['lastSeenMs'] as int?,
        finishedAtMs: j['finishedAtMs'] as int?,
        error: j['error'] as String?,
        codeHash: j['codeHash'] as String?,
        codeExpiresAtMs: j['codeExpiresAtMs'] as int? ?? 0,
        session: j['session'] as String?,
        stopRequested: j['stopRequested'] == true,
        trained: j['trained'] as Map<String, dynamic>?,
        info: j['info'] as Map<String, dynamic>?,
      );

  final String id;
  Map<String, dynamic> config;
  List<String> datasetIds;
  final int createdAtMs;

  /// `waiting` until a notebook connects, then what the notebook says:
  /// `preparing`, `training`, `saving`, and at the end `done`, `paused`
  /// (time limit or interrupted), `stopped` or `failed`.
  String status;
  int step;
  int totalSteps;
  int? startedAtMs;
  int? lastSeenMs;
  int? finishedAtMs;
  String? error;

  /// SHA-256 of the current run code. The code itself is shown once.
  String? codeHash;
  int codeExpiresAtMs;

  /// The notebook session that owns the run. A second notebook on the same
  /// code takes over, and the first is told to stop.
  String? session;
  bool stopRequested;

  /// What Colab reported about the run: GPU, parameters, repo and so on.
  Map<String, dynamic> info;

  /// While a finished model is trained further: what it was before. The
  /// trained model stays in its repo until the new one replaces it, so
  /// cancelling only has to put this back.
  Map<String, dynamic>? trained;

  /// The config of the model that is in the repo now.
  Map<String, dynamic> get trainedConfig =>
      trained?['config'] as Map<String, dynamic>? ?? config;

  bool get busy => const {'preparing', 'training', 'saving'}.contains(status);

  bool get online =>
      lastSeenMs != null && _now() - lastSeenMs! < kAiLabSilence.inMilliseconds;

  /// [status], except that a session that went quiet mid-run is `lost`.
  String get shownStatus => busy && !online ? 'lost' : status;

  /// For the index file, with what the dashboard must not see.
  Map<String, dynamic> toJson() => {
        ...summaryJson(),
        'status': status,
        if (codeHash != null) 'codeHash': codeHash,
        'codeExpiresAtMs': codeExpiresAtMs,
        if (session != null) 'session': session,
      };

  Map<String, dynamic> summaryJson() => {
        'id': id,
        'config': config,
        'datasetIds': datasetIds,
        'createdAtMs': createdAtMs,
        'status': shownStatus,
        'online': online,
        'step': step,
        'totalSteps': totalSteps,
        if (startedAtMs != null) 'startedAtMs': startedAtMs,
        if (lastSeenMs != null) 'lastSeenMs': lastSeenMs,
        if (finishedAtMs != null) 'finishedAtMs': finishedAtMs,
        if (error != null) 'error': error,
        'stopRequested': stopRequested,
        if (trained != null) 'trained': trained,
        'info': info,
      };
}

/// What grows while a run trains, in a file of its own per run.
class AiLabProgress {
  AiLabProgress();

  factory AiLabProgress.fromJson(Map<String, dynamic> j) {
    List<Map<String, dynamic>> list(String key) =>
        (j[key] as List? ?? const []).cast<Map<String, dynamic>>().toList();
    return AiLabProgress()
      ..metrics = list('metrics')
      ..logs = list('logs')
      ..samples = list('samples');
  }

  List<Map<String, dynamic>> metrics = [];
  List<Map<String, dynamic>> logs = [];
  List<Map<String, dynamic>> samples = [];
  int savedAtMs = 0;

  Map<String, dynamic> toJson() =>
      {'metrics': metrics, 'logs': logs, 'samples': samples};

  /// Keeps the curve's shape in a bounded file: past the limit, every other
  /// training point goes. Validation points are few and always stay.
  void thin() {
    if (metrics.length > _maxMetricPoints) {
      var keep = false;
      metrics = [
        for (final point in metrics)
          if (point.containsKey('valLoss') || (keep = !keep)) point,
      ];
    }
    if (logs.length > _maxLogLines) {
      logs = logs.sublist(logs.length - _maxLogLines);
    }
    if (samples.length > _maxSamples) {
      samples = samples.sublist(samples.length - _maxSamples);
    }
  }
}

/// The dashboard's test chat with one running notebook. Kept in memory
/// only: the conversation belongs to the page, not to the server.
class AiLabChat {
  final _queue = <Map<String, dynamic>>[];
  final _replies = <String, Map<String, dynamic>>{};
  final _cancelled = <String>{};
  Completer<void>? _arrival;
  int _seenMs = 0;

  bool get open => _now() - _seenMs < 45000;

  List<String> ask(List<Map<String, dynamic>> requests) {
    final ids = <String>[];
    for (final request in requests) {
      final id = _newId();
      ids.add(id);
      _queue.add({'id': id, ...request});
      _replies[id] = {'text': '', 'done': false};
    }
    while (_replies.length > 40) {
      _replies.remove(_replies.keys.first);
    }
    _wake();
    return ids;
  }

  void _wake() {
    final arrival = _arrival;
    _arrival = null;
    if (arrival != null && !arrival.isCompleted) arrival.complete();
  }

  /// The next question, waiting up to [wait] for one.
  Future<Map<String, dynamic>?> next(Duration wait) async {
    _seenMs = _now();
    if (_queue.isEmpty) {
      _wake();
      final arrival = _arrival = Completer<void>();
      await arrival.future.timeout(wait, onTimeout: () {});
      _seenMs = _now();
    }
    return _queue.isEmpty ? null : _queue.removeAt(0);
  }

  Map<String, dynamic>? reply(String id) => _replies[id];

  /// Stores what the model wrote so far. True when the page asked to stop.
  bool write(String id, Map<String, dynamic> reply) {
    _seenMs = _now();
    if (!_replies.containsKey(id)) return true;
    _replies[id] = reply;
    if (reply['done'] == true) return _cancelled.remove(id);
    return _cancelled.contains(id);
  }

  void cancel(String id) {
    final waiting = _queue.any((r) => r['id'] == id);
    _queue.removeWhere((r) => r['id'] == id);
    if (waiting) {
      _replies[id] = {'text': '', 'done': true};
    } else if (_replies[id]?['done'] == false) {
      _cancelled.add(id);
    }
  }

  void close() {
    _seenMs = 0;
    for (final MapEntry(:key, :value) in _replies.entries.toList()) {
      if (value['done'] != true) {
        _replies[key] = {
          'text': value['text'],
          'done': true,
          'error': 'The Colab session closed before it finished.',
        };
      }
    }
    _queue.clear();
    _cancelled.clear();
  }
}

/// A request the operator can correct; the message is shown as is.
class AiLabProblem implements Exception {
  const AiLabProblem(this.message, {this.status = 400});

  final String message;
  final int status;

  @override
  String toString() => message;
}

class AiLabStore {
  AiLabStore(String dataDir) : _root = '$dataDir/ai_lab' {
    final index = File('$_root/index.json');
    if (!index.existsSync()) return;
    final json = jsonDecode(index.readAsStringSync()) as Map<String, dynamic>;
    for (final d in (json['datasets'] as List).cast<Map<String, dynamic>>()) {
      final dataset = AiLabDataset.fromJson(d);
      _datasets[dataset.id] = dataset;
      if (dataset.teacherBusy) {
        dataset.teacher!
          ..['status'] = 'stopped'
          ..['note'] = 'The server restarted.';
        _dropHalfWritten(dataset);
      }
    }
    for (final r in (json['runs'] as List).cast<Map<String, dynamic>>()) {
      final run = AiLabRun.fromJson(r);
      _runs[run.id] = run;
    }
  }

  final String _root;
  final _lock = AsyncLock();
  final _datasets = <String, AiLabDataset>{};
  final _runs = <String, AiLabRun>{};
  final _progress = <String, AiLabProgress>{};
  final _chats = <String, AiLabChat>{};

  /// Newest first.
  List<AiLabDataset> get datasets => _datasets.values.toList().reversed.toList();
  List<AiLabRun> get runs => _runs.values.toList().reversed.toList();

  AiLabDataset dataset(String id) =>
      _datasets[id] ??
      (throw const AiLabProblem('That dataset no longer exists.', status: 404));

  AiLabRun run(String id) =>
      _runs[id] ??
      (throw const AiLabProblem('That run no longer exists.', status: 404));

  AiLabChat chat(AiLabRun run) => _chats.putIfAbsent(run.id, AiLabChat.new);

  File datasetFile(String id) => File('$_root/datasets/$id.jsonl');
  File questionsFile(String id) => File('$_root/datasets/$id.questions.jsonl');
  File _progressFile(String id) => File('$_root/runs/$id.json');

  Future<void> _save() async {
    await Directory(_root).create(recursive: true);
    await atomicWriteString(
        '$_root/index.json',
        jsonEncode({
          'datasets': [for (final d in _datasets.values) d.toJson()],
          'runs': [for (final r in _runs.values) r.toJson()],
        }));
  }

  // ---- datasets

  String _datasetName(Object? raw) {
    final name = _clip(raw, 80);
    if (name.isEmpty) throw const AiLabProblem('Give the dataset a name.');
    if (_datasets.length >= kAiLabMaxDatasets) {
      throw const AiLabProblem('Delete a dataset first: the list is full.');
    }
    return name;
  }

  Future<void> _writeExamples(
      AiLabDataset dataset, List<Map<String, dynamic>> examples) async {
    final bytes = await _encode(examples);
    final most = dataset.teacher == null
        ? kAiLabMaxUploadBytes * 2
        : kAiLabMaxTeacherBytes * 2;
    if (bytes.length > most) {
      throw const AiLabProblem('That makes the dataset too big. Start another.');
    }
    final file = datasetFile(dataset.id);
    await file.parent.create(recursive: true);
    await atomicWriteBytes(file.path, bytes);
    dataset
      ..examples = examples.length
      ..bytes = bytes.length
      ..format = examples.isEmpty ? 'chat' : aiLabFormat(examples);
  }

  // Static, so the isolates only carry over their arguments and not the
  // store with its pending timers and completers.
  static Future<List<int>> _encode(List<Map<String, dynamic>> examples) =>
      Isolate.run(() =>
          utf8.encode([for (final e in examples) '${jsonEncode(e)}\n'].join()));

  static Future<({List<Map<String, dynamic>> examples, int skipped})> _parse(
          String fileName, List<int> bytes) =>
      Isolate.run(() => parseAiLabFile(fileName, bytes));

  static Future<List<Map<String, dynamic>>> _decode(String path) =>
      Isolate.run(() {
        final file = File(path);
        if (!file.existsSync()) return <Map<String, dynamic>>[];
        return [
          for (final line in file.readAsLinesSync())
            if (line.isNotEmpty) jsonDecode(line) as Map<String, dynamic>,
        ];
      });

  Future<List<Map<String, dynamic>>> readExamples(String id) =>
      _decode(datasetFile(id).path);

  /// [count] examples from [offset] on, without the teacher's probabilities.
  Future<List<Map<String, dynamic>>> readPage(
          String id, int offset, int count) =>
      _decodePage(datasetFile(id).path, offset, count);

  static Future<List<Map<String, dynamic>>> _decodePage(
          String path, int offset, int count) =>
      Isolate.run(() {
        final file = File(path);
        if (!file.existsSync()) return <Map<String, dynamic>>[];
        return [
          for (final line in file
              .readAsLinesSync()
              .where((line) => line.isNotEmpty)
              .skip(offset)
              .take(count))
            (jsonDecode(line) as Map<String, dynamic>)..remove('teacher'),
        ];
      });

  // ---- a teacher's answers

  Future<AiLabDataset> addTeacher(
          Object? name, Map<String, dynamic> teacher) =>
      _addStored(name, [], teacher: teacher);

  Future<void> writeQuestions(String id, String lines, int total) =>
      _lock.synchronized(() async {
        final target = dataset(id);
        await atomicWriteString(questionsFile(id).path, lines);
        target.teacher!['total'] = total;
        await _save();
      });

  /// A null value takes the key out. Nothing happens once the dataset is
  /// gone: its job finds that out by itself.
  Future<void> updateTeacher(String id, Map<String, dynamic> changes) =>
      _lock.synchronized(() async {
        final teacher = _datasets[id]?.teacher;
        if (teacher == null) return;
        teacher
          ..addAll(changes)
          ..removeWhere((_, value) => value == null);
        await _save();
      });

  Future<void> appendTeacher(String id, List<Map<String, dynamic>> rows,
          Map<String, dynamic> changes) =>
      _lock.synchronized(() async {
        final target = _datasets[id];
        if (target == null) return;
        final bytes =
            utf8.encode([for (final r in rows) '${jsonEncode(r)}\n'].join());
        _dropHalfWritten(target);
        await datasetFile(id)
            .writeAsBytes(bytes, mode: FileMode.append, flush: true);
        target
          ..examples += rows.length
          ..bytes += bytes.length
          ..teacher!.addAll(changes);
        await _save();
      });

  /// Cuts off what an append left behind when it never reached the index.
  void _dropHalfWritten(AiLabDataset dataset) {
    final file = datasetFile(dataset.id);
    if (!file.existsSync() || file.lengthSync() <= dataset.bytes) return;
    final open = file.openSync(mode: FileMode.append);
    try {
      open.truncateSync(dataset.bytes);
    } finally {
      open.closeSync();
    }
  }

  /// A run that is halfway through [id] counts on it staying the same.
  void checkNotLearning(String id) {
    for (final run in _runs.values) {
      if (run.datasetIds.contains(id) &&
          run.status != 'done' &&
          (run.step > 0 || (run.busy && run.online))) {
        throw AiLabProblem(
            '"${run.config['name']}" is learning from this dataset. Let it '
            'finish first.');
      }
    }
  }

  Future<({AiLabDataset dataset, int skipped})> addUpload(
      String name, String fileName, List<int> bytes) async {
    final ({List<Map<String, dynamic>> examples, int skipped}) parsed;
    try {
      parsed = await _parse(fileName, bytes);
    } on FormatException catch (e) {
      throw AiLabProblem(e.message);
    }
    return (
      dataset: await _addStored(name, parsed.examples),
      skipped: parsed.skipped,
    );
  }

  /// An empty dataset, to write examples into by hand.
  Future<AiLabDataset> addEmpty(Object? name) => _addStored(name, []);

  Future<AiLabDataset> _addStored(
          Object? name, List<Map<String, dynamic>> examples,
          {Map<String, dynamic>? teacher}) =>
      _lock.synchronized(() async {
        final dataset = AiLabDataset(
            id: _newId(),
            name: _datasetName(name),
            kind: 'upload',
            createdAtMs: _now(),
            teacher: teacher);
        await _writeExamples(dataset, examples);
        _datasets[dataset.id] = dataset;
        await _save();
        return dataset;
      });

  Future<AiLabDataset> addHub(Map<String, dynamic> body) =>
      _lock.synchronized(() async {
        final hubId = _clip(body['hubId'], 200);
        final config = _clip(body['hubConfig'], 100);
        final split = _clip(body['hubSplit'], 100);
        final limit = body['maxExamples'];
        if (!aiLabHubIdPattern.hasMatch(hubId)) {
          throw const AiLabProblem(
              'Enter a Hugging Face dataset as owner/name.');
        }
        if ((config.isNotEmpty && !_hubPartPattern.hasMatch(config)) ||
            !_hubPartPattern.hasMatch(split)) {
          throw const AiLabProblem('Choose a subset and split from the list.');
        }
        if (limit != null && (limit is! int || limit < 1)) {
          throw const AiLabProblem('Enter a whole number of examples.');
        }
        final dataset = AiLabDataset(
          id: _newId(),
          name: _datasetName(
              _clip(body['name'], 80).isEmpty ? hubId : body['name']),
          kind: 'hub',
          format: 'hub',
          createdAtMs: _now(),
          hubId: hubId,
          hubConfig: config.isEmpty ? null : config,
          hubSplit: split,
          maxExamples: limit as int?,
          senses: _sensesIn(body['senses']),
        );
        _datasets[dataset.id] = dataset;
        await _save();
        return dataset;
      });

  Future<AiLabDataset> _editExamples(
          String id, void Function(List<Map<String, dynamic>>) change) =>
      _lock.synchronized(() async {
        final target = dataset(id);
        if (target.kind != 'upload') {
          throw const AiLabProblem('Hugging Face datasets are read-only here.');
        }
        if (target.teacherBusy) {
          throw const AiLabProblem('Wait until the teacher has finished.');
        }
        final examples = await readExamples(id);
        change(examples);
        await _writeExamples(target, examples);
        await _save();
        return target;
      });

  Future<AiLabDataset> addExample(String id, Object? raw) async {
    final example = aiLabExample(raw);
    if (example == null) {
      throw const AiLabProblem('Fill in both the question and the answer.');
    }
    return _editExamples(id, (all) {
      if (all.length >= kAiLabMaxExamples) {
        throw const AiLabProblem('This dataset is full. Start another.');
      }
      all.add(example);
    });
  }

  Future<AiLabDataset> removeExample(String id, Object? index) =>
      _editExamples(id, (all) {
        if (index is! int || index < 0 || index >= all.length) {
          throw const AiLabProblem('That example no longer exists.');
        }
        all.removeAt(index);
      });

  /// Only a run that is reading it right now keeps a dataset from going. A
  /// run that has not trained yet (it failed on this very dataset, say)
  /// carries on with the others it has; one that was cut off halfway can't,
  /// and [connect] says so.
  Future<void> deleteDataset(String id) => _lock.synchronized(() async {
        dataset(id);
        final users = _runs.values.where((r) => r.datasetIds.contains(id));
        for (final run in users) {
          if (run.busy && run.online) {
            throw AiLabProblem(
                '"${run.config['name']}" is using this dataset right now. Stop '
                'it first.');
          }
        }
        for (final run in users.toList()) {
          if (run.step == 0 && run.status != 'done') run.datasetIds.remove(id);
        }
        _datasets.remove(id);
        await _save();
        for (final file in [datasetFile(id), questionsFile(id)]) {
          if (await file.exists()) await file.delete();
        }
      });

  // ---- runs

  Future<AiLabRun> createRun(Map<String, dynamic> body) =>
      _lock.synchronized(() async {
        if (_runs.length >= kAiLabMaxRuns) {
          throw const AiLabProblem('Delete an old run first: the list is full.');
        }
        final id = _newId();
        final picked = _pickedDatasets(body['datasetIds']);
        final config = aiLabRunConfig(body, id);
        _useSenses(config, body['senses'], picked);
        final run = AiLabRun(
          id: id,
          config: config,
          datasetIds: picked,
          createdAtMs: _now(),
        );
        _runs[id] = run;
        await _save();
        return run;
      });

  List<String> _pickedDatasets(Object? ids) {
    if (ids is! List || ids.isEmpty || ids.any((d) => d is! String)) {
      throw const AiLabProblem('Pick at least one dataset.');
    }
    final picked = ids.cast<String>().toSet().toList();
    for (final id in picked) {
      final it = dataset(id);
      if (it.kind == 'upload' && it.examples == 0) {
        throw AiLabProblem('"${it.name}" has no examples yet.');
      }
      if (it.teacherBusy) {
        throw AiLabProblem('"${it.name}" is still being made by its teacher.');
      }
    }
    return picked;
  }

  static List<String> _sensesIn(Object? raw) => [
        if (raw is List)
          for (final sense in kAiLabSenses)
            if (raw.contains(sense)) sense,
      ];

  /// Puts what the model takes in besides text in [config]: what was [asked]
  /// for, and what it could already do ([known]). Each new sense needs data
  /// to learn it from, and data of a sense that is off would go unused.
  void _useSenses(
      Map<String, dynamic> config, Object? asked, List<String> picked,
      {List<String> known = const []}) {
    final senses = _sensesIn([..._sensesIn(asked), ...known]);
    const names = {'image': 'images', 'audio': 'audio'};
    final data = [for (final id in picked) dataset(id)];
    for (final it in data) {
      for (final sense in it.senses) {
        if (!senses.contains(sense)) {
          throw AiLabProblem(
              '"${it.name}" has ${names[sense]}, which this model does not '
              'take in. Switch that on under Input, or untick the dataset.');
        }
      }
    }
    for (final sense in senses) {
      if (!known.contains(sense) &&
          !data.any((d) => d.senses.contains(sense))) {
        throw AiLabProblem(
            'Pick a dataset with ${names[sense]}, so the model can learn to '
            'use them, or switch ${names[sense]} off under Input.');
      }
    }
    if (config['kind'] == 'scratch' && data.every((d) => d.senses.isNotEmpty)) {
      throw const AiLabProblem(
          'Pick a dataset of plain text as well. A model made from scratch '
          'learns to write from that.');
    }
    if (senses.isNotEmpty && (config['contextLength'] as int) < 256) {
      throw const AiLabProblem(
          'Images and audio need a context length of at least 256 tokens.');
    }
    if (senses.isEmpty) {
      config.remove('senses');
    } else {
      config['senses'] = senses;
    }
  }

  static List<String> _sensesOf(Map<String, dynamic>? config) =>
      _sensesIn(config?['senses']);

  /// Other data for a run that has not trained a step yet, so one that failed
  /// on a bad dataset can be tried again. The notebook that failed loses the
  /// run: it still holds the old list.
  Future<void> setRunDatasets(String id, Object? ids, {Object? senses}) =>
      _lock.synchronized(() async {
        final target = run(id);
        if (target.busy && target.online) {
          throw const AiLabProblem('Stop the run before changing its data.');
        }
        if (target.step > 0 || target.status == 'done') {
          throw const AiLabProblem(
              'This model already learned from its data. Make a new model to '
              'use other data.');
        }
        final picked = _pickedDatasets(ids);
        final config = {...target.config};
        _useSenses(config, senses, picked,
            known: _sensesOf(
                target.trained?['config'] as Map<String, dynamic>?));
        target.config = config;
        target.datasetIds
          ..clear()
          ..addAll(picked);
        target
          ..status = 'waiting'
          ..error = null
          ..session = null;
        await _save();
      });

  /// Trains a finished model again, on the datasets in [body] and, for one
  /// made from scratch, at a bigger size if asked. Can be called again to
  /// change the choices until the new training has done a step.
  Future<AiLabRun> trainFurther(String id, Map<String, dynamic> body) =>
      _lock.synchronized(() async {
        final target = run(id);
        if (target.busy && target.online) {
          throw const AiLabProblem('Stop the run before changing it.');
        }
        if (target.trained == null
            ? target.status != 'done'
            : target.step > 0) {
          throw AiLabProblem(target.trained == null
              ? 'Finish training this model first.'
              : 'This training has already started. Finish or cancel it first.');
        }
        if (target.trained == null && target.info['repo'] == null) {
          throw const AiLabProblem(
              'It is not known where this model was saved, so it cannot be '
              'trained further.');
        }
        final picked = _pickedDatasets(body['datasetIds']);
        final before = target.trained ??
            {
              'config': target.config,
              'datasetIds': target.datasetIds,
              'step': target.step,
              'totalSteps': target.totalSteps,
              'finishedAtMs': target.finishedAtMs,
              'info': target.info,
            };
        final known = (before['info'] as Map)['params'];
        final ids = (before['datasetIds'] as List).cast<String>();
        final config = aiLabFurtherConfig(
            before['config'] as Map<String, dynamic>, body,
            training: _newId(),
            params: known is int ? known : null,
            // The same names the model's page on Hugging Face uses.
            data: [
              for (final id in ids)
                if (_datasets[id] case final d?) d.hubId ?? d.name,
            ]);
        _useSenses(config, body['senses'], picked,
            known: _sensesOf(before['config'] as Map<String, dynamic>));
        target
          ..trained = before
          ..config = config
          ..datasetIds = picked
          ..status = 'waiting'
          ..step = 0
          ..totalSteps = 0
          ..startedAtMs = null
          ..finishedAtMs = null
          ..error = null
          ..session = null
          ..stopRequested = false
          ..info = {
            for (final key in ['repo', 'chatMode'])
              if (target.info[key] case final value?) key: value,
          };
        _chats[id]?.close();
        await _save();
        return target;
      });

  /// Back to the model as it was before [trainFurther].
  Future<void> cancelFurther(String id) => _lock.synchronized(() async {
        final target = run(id);
        final before = target.trained;
        if (before == null) {
          throw const AiLabProblem('There is no new training to cancel.');
        }
        if (target.busy && target.online) {
          throw const AiLabProblem('Stop the run before cancelling it.');
        }
        // By now these are of the training that is thrown away.
        if (target.startedAtMs != null) {
          (await progress(id))
            ..metrics = []
            ..samples = [];
          await _writeProgress(id);
        }
        target
          ..config = before['config'] as Map<String, dynamic>
          ..datasetIds = (before['datasetIds'] as List).cast<String>().toList()
          ..step = before['step'] as int
          ..totalSteps = before['totalSteps'] as int
          ..finishedAtMs = before['finishedAtMs'] as int?
          ..info = before['info'] as Map<String, dynamic>
          ..trained = null
          ..status = 'done'
          ..error = null
          ..session = null
          ..stopRequested = false;
        await _save();
      });

  Future<void> _writeProgress(String id) async {
    final file = _progressFile(id);
    await file.parent.create(recursive: true);
    await atomicWriteString(
        file.path, jsonEncode((await progress(id)).toJson()));
  }

  /// Makes a new code for [id]; the previous one stops working.
  Future<String> newCode(String id) => _lock.synchronized(() async {
        final target = run(id);
        final code =
            'lab_${base64Url.encode(randomBytes(32)).replaceAll('=', '')}';
        target
          ..codeHash = sha256.convert(utf8.encode(code)).toString()
          ..codeExpiresAtMs = _now() + kAiLabCodeTtl.inMilliseconds;
        await _save();
        return code;
      });

  AiLabRun? runForCode(String code) {
    if (!code.startsWith('lab_') || code.length > 100) return null;
    final hash = sha256.convert(utf8.encode(code)).toString();
    for (final run in _runs.values) {
      if (run.codeHash == hash) {
        return run.codeExpiresAtMs > _now() ? run : null;
      }
    }
    return null;
  }

  Future<void> requestStop(String id) => _lock.synchronized(() async {
        final target = run(id);
        if (!target.busy) throw const AiLabProblem('This run is not training.');
        if (target.online) {
          target.stopRequested = true;
        } else {
          target.status = 'stopped';
        }
        await _save();
      });

  Future<void> deleteRun(String id) => _lock.synchronized(() async {
        final target = run(id);
        if (target.busy && target.online) {
          throw const AiLabProblem('Stop the run before deleting it.');
        }
        _runs.remove(id);
        _progress.remove(id);
        _chats.remove(id)?.close();
        await _save();
        final file = _progressFile(id);
        if (await file.exists()) await file.delete();
      });

  Future<AiLabProgress> progress(String id) async {
    if (_progress[id] case final known?) return known;
    final file = _progressFile(id);
    final loaded = await file.exists()
        ? AiLabProgress.fromJson(
            jsonDecode(await file.readAsString()) as Map<String, dynamic>)
        : AiLabProgress();
    return _progress.putIfAbsent(id, () => loaded);
  }

  /// What a notebook needs to start. The session that asks owns the run from
  /// here on.
  Future<Map<String, dynamic>> connect(AiLabRun run, String session) =>
      _lock.synchronized(() async {
        if (run.status != 'done' &&
            (run.datasetIds.isEmpty ||
                run.datasetIds.any((id) => !_datasets.containsKey(id)))) {
          throw const AiLabProblem(
              'A dataset of this model was deleted, so it cannot be trained '
              'further. Make a new model in the AI Lab tab and pick other '
              'data.',
              status: 409);
        }
        for (final id in run.datasetIds) {
          if (_datasets[id] case final d? when d.teacherBusy) {
            throw AiLabProblem(
                'The teacher is still writing "${d.name}". Try again when it '
                'has finished.',
                status: 409);
          }
        }
        run
          ..session = session
          ..stopRequested = false
          ..lastSeenMs = _now();
        await _save();
        return {
          'id': run.id,
          'status': run.status,
          'info': run.info,
          'config': run.config,
          'datasets': [
            for (final id in run.datasetIds)
              if (_datasets[id] case final d?) d.toJson(),
          ],
        };
      });

  /// Takes in one report from the notebook and answers whether to stop.
  Future<Map<String, dynamic>> report(
      AiLabRun run, Map<String, dynamic> body) async {
    if (body['session'] != run.session) {
      return {
        'stop': true,
        'takenOver': true,
        'reason': 'Another notebook took over this run.',
      };
    }
    final progress = await this.progress(run.id);
    final now = _now();
    run
      ..lastSeenMs = now
      ..startedAtMs ??= now;
    if (_count(body['totalSteps']) case final total?) run.totalSteps = total;
    final step = _count(body['step']);
    if (step != null) run.step = step;

    final status = body['status'];
    final changed = status is String &&
        status != run.status &&
        _reportable.contains(status) &&
        run.status != 'done';
    if (changed) {
      run
        ..status = status
        ..error = status == 'failed' ? _clip(body['error'], 1000) : null;
      if (status == 'done') {
        run
          ..finishedAtMs = now
          ..trained = null;
      }
      if (status == 'preparing' && run.trained != null && run.step == 0) {
        // What is there is still of the training before this one.
        progress
          ..metrics = []
          ..samples = [];
      }
      if (!run.busy) run.stopRequested = false;
      if (status == 'training' && step != null) {
        // Resumed from a checkpoint: the steps after it happen again.
        progress.metrics.removeWhere((m) => (m['step'] as int) > step);
      }
    }
    if (body['info'] case final Map info) _mergeInfo(run, info);
    _addProgress(progress, body, now);
    if (changed || now - progress.savedAtMs > 20000) {
      progress.savedAtMs = now;
      await _lock.synchronized(() async {
        if (!_runs.containsKey(run.id)) return;
        await _writeProgress(run.id);
        await _save();
      });
    }
    return {
      'stop': run.stopRequested,
      if (run.stopRequested) 'reason': 'Stopped from the dashboard.',
    };
  }

  static const _reportable = {
    'preparing',
    'training',
    'saving',
    'done',
    'paused',
    'stopped',
    'failed',
  };

  static int? _count(Object? value) =>
      value is int && value >= 0 && value < 1 << 40 ? value : null;

  static num? _number(Object? value) =>
      value is num && value.isFinite && value.abs() < 1e15 ? value : null;

  static void _mergeInfo(AiLabRun run, Map info) {
    for (final key in ['gpu', 'chatMode']) {
      if (info[key] is String) run.info[key] = _clip(info[key], 100);
    }
    if (info['repo'] case final String repo
        when aiLabHubIdPattern.hasMatch(repo)) {
      run.info['repo'] = repo;
    }
    for (final key in [
      'params',
      'trainSamples',
      'trainTokens',
      'contextLength',
      'checkpointStep',
      'taughtPercent',
    ]) {
      if (_count(info[key]) case final value?) run.info[key] = value;
    }
  }

  static void _addProgress(
      AiLabProgress progress, Map<String, dynamic> body, int now) {
    if (body['metrics'] case final List points) {
      for (final point in points.take(400)) {
        if (point is! Map) continue;
        final step = _count(point['step']);
        if (step == null) continue;
        progress.metrics.add({
          'step': step,
          for (final key in const [
            'loss',
            'valLoss',
            'lr',
            'tokensPerSecond',
            'gpuGb',
          ])
            if (_number(point[key]) case final value?) key: value,
        });
      }
    }
    if (body['logs'] case final List lines) {
      for (final line in lines.take(200)) {
        if (line is! Map) continue;
        progress.logs.add({
          'at': _count(line['at']) ?? now,
          'text': _clip(line['text'], 500),
        });
      }
    }
    if (body['samples'] case final List samples) {
      for (final sample in samples.take(12)) {
        if (sample is! Map) continue;
        progress.samples.add({
          'label': switch (sample['label']) {
            'before' => 'before',
            'after' => 'after',
            _ => 'during',
          },
          'step': _count(sample['step']) ?? 0,
          'prompt': _clip(sample['prompt'], 2000),
          'text': _clip(sample['text'], 6000),
        });
      }
    }
    progress.thin();
  }
}

/// Checks a new run's settings and fills in the defaults the page left out.
Map<String, dynamic> aiLabRunConfig(Map<String, dynamic> body, String id) {
  num numberIn(String key, num fallback, num min, num max, String label) {
    final value = body[key] ?? fallback;
    if (value is! num || !value.isFinite || value < min || value > max) {
      throw AiLabProblem('$label must be between $min and $max.');
    }
    return value;
  }

  int wholeIn(String key, int fallback, int min, int max, String label) =>
      numberIn(key, fallback, min, max, label).round();

  int oneOf(String key, int fallback, List<int> allowed, String label) {
    final value = body[key] ?? fallback;
    if (value is! int || !allowed.contains(value)) {
      throw AiLabProblem('$label must be one of ${allowed.join(', ')}.');
    }
    return value;
  }

  final name = _clip(body['name'], 60);
  if (name.isEmpty) throw const AiLabProblem('Give the model a name.');
  final kind = body['kind'];
  if (kind != 'finetune' && kind != 'scratch') {
    throw const AiLabProblem('Choose how to make the model.');
  }
  final slug = name
      .toLowerCase()
      .replaceAll(RegExp('[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  final prompts = [
    if (body['testPrompts'] case final List list)
      for (final prompt in list)
        if (_clip(prompt, 1000) case final text when text.isNotEmpty) text,
  ];
  final rate = body['learningRate'];
  if (rate != null &&
      (rate is! num || !rate.isFinite || rate < 1e-6 || rate > 1e-2)) {
    throw const AiLabProblem(
        'The learning rate must be between 0.000001 and 0.01.');
  }
  final config = <String, dynamic>{
    'name': name,
    'kind': kind,
    'repoName': 'luma-${slug.isEmpty ? 'model' : slug}-${id.substring(0, 6)}',
    'systemPrompt': _clip(body['systemPrompt'], 4000),
    'testPrompts': prompts.take(6).toList(),
    'learningRate': rate,
    'seed': 42,
    'maxMinutes': wholeIn('maxMinutes', 180, 10, 1440, 'Minutes per session'),
    'checkpointSteps':
        wholeIn('checkpointSteps', 250, 10, 10000, 'Steps between checkpoints'),
    'chatMinutes': wholeIn('chatMinutes', 15, 0, 120, 'Test chat minutes'),
  };
  if (kind == 'finetune') {
    final base = _clip(body['baseModel'], 200);
    if (!aiLabHubIdPattern.hasMatch(base)) {
      throw const AiLabProblem('Enter a Hugging Face model as owner/name.');
    }
    return {
      ...config,
      'baseModel': base,
      'epochs': numberIn('epochs', 3, 0.1, 20, 'Passes over the data'),
      'maxSteps': body['maxSteps'] == null
          ? null
          : wholeIn('maxSteps', 1, 1, 200000, 'The step limit'),
      'contextLength': oneOf('contextLength', 1024,
          const [256, 512, 1024, 2048, 4096], 'Context length'),
      'teacherPercent': wholeIn('teacherPercent', 100, 0, 100,
          'How closely to follow the teacher'),
      'loraRank': oneOf('loraRank', 16, const [8, 16, 32, 64], 'Adapter rank'),
      'evalPercent': wholeIn('evalPercent', 5, 0, 20, 'Held-back data'),
    };
  }
  final shape = kAiLabShapes.where((s) => s.id == body['size']).firstOrNull;
  if (shape == null) throw const AiLabProblem('Choose a model size.');
  return {
    ...config,
    'shape': shape.toJson(),
    'maxSteps': wholeIn('maxSteps', 5000, 100, 200000, 'Training steps'),
    'contextLength': oneOf(
        'contextLength', 512, const [128, 256, 512, 1024], 'Context length'),
  };
}

/// The settings for training a finished model again. [config] is what it was
/// trained with, on [data], and [params] its size as Colab measured it.
/// [training] tells its checkpoints apart from those of any other attempt.
Map<String, dynamic> aiLabFurtherConfig(
    Map<String, dynamic> config, Map<String, dynamic> body,
    {required String training, required List<String> data, int? params}) {
  final scratch = config['kind'] == 'scratch';
  final (key, min, max, label) = scratch
      ? ('maxSteps', 100, 200000, 'Training steps')
      : ('epochs', 0.1, 20, 'Passes over the data');
  final amount = body[key] ?? config[key];
  if (amount is! num || !amount.isFinite || amount < min || amount > max) {
    throw AiLabProblem('$label must be between $min and $max.');
  }
  final size = body['size'];
  AiLabShape? bigger;
  if (size != null && size != '') {
    if (!scratch) {
      throw const AiLabProblem(
          'Only a model made from scratch can get more parameters.');
    }
    bigger = aiLabGrowth(config['shape'] as Map<String, dynamic>)
        .where((s) => s.id == size)
        .firstOrNull;
    if (bigger == null) {
      throw const AiLabProblem('Choose a size bigger than the model has now.');
    }
  }
  final now =
      params ?? (scratch ? (config['shape'] as Map)['params'] as int : null);
  return {
    for (final MapEntry(:key, :value) in config.entries)
      if (key != 'grownFrom') key: value,
    key: scratch ? amount.round() : amount,
    if (bigger != null) ...{'shape': bigger.toJson(), 'grownFrom': now},
    'training': training,
    'history': [
      ...config['history'] as List? ?? const [],
      {
        'data': data,
        key: config[key],
        if (now != null) 'params': now,
      },
    ],
  };
}

/// Looks a model or dataset up on Hugging Face, so the page can show its
/// size and licence, and a dataset's subsets, before a run depends on it.
Future<Map<String, dynamic>> aiLabHubLookup(
    String type, String id, Future<Object?> Function(Uri) fetch) async {
  if (!aiLabHubIdPattern.hasMatch(id)) {
    throw const AiLabProblem('Enter it as owner/name, as on Hugging Face.');
  }
  if (type == 'model') {
    final json =
        await fetch(Uri.https('huggingface.co', '/api/models/$id')) as Map;
    final weights = json['safetensors'];
    final params = weights is Map ? weights['total'] : null;
    final card = json['cardData'];
    final licence = card is Map ? card['license'] : null;
    return {
      'id': id,
      'params': params is int ? params : null,
      'gated': json['gated'] != null && json['gated'] != false,
      'license': licence is String ? _clip(licence, 60) : null,
      'tooBig': params is int && params > kAiLabMaxParams,
    };
  }
  final json = await fetch(Uri.https(
      'datasets-server.huggingface.co', '/splits', {'dataset': id})) as Map;
  final splits = [
    if (json['splits'] case final List list)
      for (final s in list)
        if (s is Map && s['config'] is String && s['split'] is String)
          {'config': s['config'], 'split': s['split']},
  ];
  if (splits.isEmpty) {
    throw const AiLabProblem('That dataset has nothing that can be streamed.');
  }
  return {'id': id, 'splits': splits.sublist(0, math.min(splits.length, 400))};
}

/// Datasets shown before anything is searched. Each one was read with
/// [aiLabExample] or [aiLabMediaExample] in December 2026 and is open without
/// a sign-in.
const List<
    ({
      String id,
      String config,
      String split,
      List<String> senses,
      String name,
      String about,
      String license,
      int? limit,
    })> kAiLabPickedDatasets = [
  (
    id: 'HuggingFaceTB/smol-smoltalk',
    config: 'default',
    split: 'train',
    senses: [],
    name: 'Everyday chats',
    about: 'Short, friendly conversations. A good first dataset for fine-tuning.',
    license: 'Apache 2.0',
    limit: 20000,
  ),
  (
    id: 'databricks/databricks-dolly-15k',
    config: 'default',
    split: 'train',
    senses: [],
    name: 'Questions and tasks',
    about: '15,000 questions and answers written by Databricks staff.',
    license: 'CC BY-SA 3.0',
    limit: null,
  ),
  (
    id: 'HuggingFaceH4/no_robots',
    config: 'default',
    split: 'train',
    senses: [],
    name: 'Written by people',
    about: '10,000 careful answers, none of them made by AI. Not for commercial use.',
    license: 'CC BY-NC 4.0',
    limit: null,
  ),
  (
    id: 'CohereLabs/aya_dataset',
    config: 'default',
    split: 'train',
    senses: [],
    name: 'Many languages',
    about: 'Questions and answers by native speakers of 65 languages.',
    license: 'Apache 2.0',
    limit: 50000,
  ),
  (
    id: 'openai/gsm8k',
    config: 'main',
    split: 'train',
    senses: [],
    name: 'School maths',
    about: '7,500 word problems, solved step by step.',
    license: 'MIT',
    limit: null,
  ),
  (
    id: 'roneneldan/TinyStories',
    config: 'default',
    split: 'train',
    senses: [],
    name: 'Children’s stories',
    about: 'Simple English stories. The best start for a model from scratch.',
    license: 'CDLA Sharing 1.0',
    limit: null,
  ),
  (
    id: 'wikimedia/wikipedia',
    config: '20231101.simple',
    split: 'train',
    senses: [],
    name: 'Simple English Wikipedia',
    about: 'Short articles in plain English, for from scratch.',
    license: 'CC BY-SA 3.0',
    limit: null,
  ),
  (
    id: 'wikimedia/wikipedia',
    config: '20231101.nl',
    split: 'train',
    senses: [],
    name: 'Dutch Wikipedia',
    about: 'Dutch articles, for a model from scratch that writes Dutch.',
    license: 'CC BY-SA 3.0',
    limit: 200000,
  ),
  (
    id: 'HuggingFaceFW/fineweb-edu',
    config: 'default',
    split: 'train',
    senses: [],
    name: 'Educational web pages',
    about: 'The clearest pages of the web, for from scratch.',
    license: 'ODC-By',
    limit: 200000,
  ),
  (
    id: 'HuggingFaceTB/cosmopedia-100k',
    config: 'default',
    split: 'train',
    senses: [],
    name: 'Textbook chapters',
    about: '100,000 lessons and stories written by an open model, for from scratch.',
    license: 'Apache 2.0',
    limit: null,
  ),
  (
    id: 'HuggingFaceM4/the_cauldron',
    config: 'vqav2',
    split: 'train',
    senses: ['image'],
    name: 'Questions about photos',
    about: 'Everyday photos with short questions and answers. A good first one for images.',
    license: 'Mixed, see its page',
    limit: 10000,
  ),
  (
    id: 'HuggingFaceM4/the_cauldron',
    config: 'localized_narratives',
    split: 'train',
    senses: ['image'],
    name: 'Photos described',
    about: 'What is in a photo, told in a few sentences.',
    license: 'Mixed, see its page',
    limit: 10000,
  ),
  (
    id: 'HuggingFaceM4/the_cauldron',
    config: 'textvqa',
    split: 'train',
    senses: ['image'],
    name: 'Reading text in photos',
    about: 'Questions about signs, labels and covers.',
    license: 'Mixed, see its page',
    limit: 10000,
  ),
  (
    id: 'HuggingFaceM4/the_cauldron',
    config: 'chartqa',
    split: 'train',
    senses: ['image'],
    name: 'Charts',
    about: 'Questions about bar, line and pie charts.',
    license: 'Mixed, see its page',
    limit: 10000,
  ),
  (
    id: 'HuggingFaceM4/the_cauldron',
    config: 'ai2d',
    split: 'train',
    senses: ['image'],
    name: 'School diagrams',
    about: '2,400 diagrams from science books, with questions.',
    license: 'Mixed, see its page',
    limit: null,
  ),
  (
    id: 'gpt-omni/VoiceAssistant-400K',
    config: 'default',
    split: 'train',
    senses: ['audio'],
    name: 'Spoken questions',
    about: 'Questions asked out loud, answered in text. For talking to your model.',
    license: 'Apache 2.0',
    limit: 10000,
  ),
  (
    id: 'openslr/librispeech_asr',
    config: 'clean',
    split: 'train.100',
    senses: ['audio'],
    name: 'Spoken English',
    about: 'Audiobooks with their text, for writing down speech.',
    license: 'CC BY 4.0',
    limit: 10000,
  ),
  (
    id: 'facebook/multilingual_librispeech',
    config: 'dutch',
    split: 'train',
    senses: ['audio'],
    name: 'Spoken Dutch',
    about: 'Dutch audiobooks with their text.',
    license: 'CC BY 4.0',
    limit: 10000,
  ),
  (
    id: 'OpenSound/AudioCaps',
    config: 'default',
    split: 'train',
    senses: ['audio'],
    name: 'Everyday sounds',
    about: 'Short clips of sounds, such as rain or a dog, described. Not for commercial use.',
    license: 'CC BY-NC 4.0',
    limit: 10000,
  ),
];

const kAiLabDatasetTopics = {
  'all': <String>[],
  'questions': ['task_categories:question-answering'],
  'instructions': ['instruction-finetuning'],
  'text': ['task_ids:language-modeling'],
  'code': ['code'],
  'math': ['math'],
  'dutch': ['language:nl'],
  'pictures': ['task_categories:visual-question-answering'],
  'captions': ['task_categories:image-to-text'],
  'speech': ['task_categories:automatic-speech-recognition'],
};
const _mediaTopics = {'pictures', 'captions', 'speech'};

/// Searches Hugging Face's datasets, most popular first. Those with text
/// only, unless the topic is about images or audio.
Future<Map<String, dynamic>> aiLabBrowseDatasets(Map<String, String> query,
    Future<Object?> Function(Uri) fetch) async {
  final search = _clip(query['q'], 80);
  final topic = kAiLabDatasetTopics[query['topic']] ?? const [];
  final sort = switch (query['sort']) {
    'downloads' => 'downloads',
    'trending' => 'trendingScore',
    _ => 'likes',
  };
  final limit = (int.tryParse(query['limit'] ?? '') ?? 30).clamp(10, 90);
  final found = await fetch(Uri.https('huggingface.co', '/api/datasets', {
    if (search.isNotEmpty) 'search': search,
    'sort': sort,
    'direction': '-1',
    'limit': '${limit + 1}',
    'filter': [
      if (!_mediaTopics.contains(query['topic']))
        'task_categories:text-generation',
      // Leaves out what Colab could not stream anyway.
      'library:datasets',
      ...topic,
    ],
  }));
  if (found is! List) {
    throw const AiLabProblem('Hugging Face sent something unexpected.',
        status: 502);
  }
  int? count(Object? value) => value is int ? value : null;
  final datasets = [
    for (final d in found.take(limit))
      if (d is Map &&
          d['id'] is String &&
          aiLabHubIdPattern.hasMatch(d['id'] as String) &&
          d['disabled'] != true)
        {
          'id': d['id'],
          'downloads': count(d['downloads']) ?? 0,
          'likes': count(d['likes']) ?? 0,
          'gated': d['gated'] != null && d['gated'] != false,
          'about': _clip(
              (d['description'] is String ? d['description'] as String : '')
                  .split('… See the full description')
                  .first
                  .replaceAll(RegExp(r'\s+'), ' ')
                  .replaceFirst(
                      RegExp(r'^\s*(Dataset Card for .*?)?'
                          r'(Dataset (Summary|Description|Card)\s+)+'),
                      ''),
              220),
          // Reversed, so the first licence named is the one that stays.
          for (final tag
              in (d['tags'] is List ? d['tags'] as List : const []).reversed)
            if (tag is String)
              if (tag.startsWith('license:'))
                'license': _clip(tag.substring(8), 60)
              else if (tag.startsWith('size_categories:'))
                'rows': _clip(tag.substring(16), 30),
        },
  ];
  return {'datasets': datasets, 'more': found.length > limit && limit < 90};
}

/// The first rows of a dataset read the way the trainer will read them, so
/// the page can say whether it works before anyone waits for a GPU.
Future<Map<String, dynamic>> aiLabPreviewDataset(
    Map<String, String> query, Future<Object?> Function(Uri) fetch) async {
  final id = (query['id'] ?? '').trim();
  final config = query['config'] ?? '';
  final split = query['split'] ?? '';
  if (!aiLabHubIdPattern.hasMatch(id) ||
      !_hubPartPattern.hasMatch(config) ||
      !_hubPartPattern.hasMatch(split)) {
    throw const AiLabProblem('Choose a dataset and a part of it first.');
  }
  final json = await fetch(Uri.https('datasets-server.huggingface.co',
      '/first-rows', {'dataset': id, 'config': config, 'split': split}));
  final rows = json is Map && json['rows'] is List ? json['rows'] as List : [];
  final examples = <Map<String, dynamic>>[];
  String? problem;
  var unread = 0;
  for (final entry in rows) {
    if (entry is! Map || entry['row'] is! Map) continue;
    final row = entry['row'] as Map;
    if (aiLabIsSessionLog(row)) {
      problem ??= aiLabRowProblem(row);
      continue;
    }
    final example = aiLabMediaExample(row) ?? aiLabExample(row);
    if (example != null) {
      examples.add(example);
    } else if (entry['truncated_cells'] case final List cut
        when cut.isNotEmpty) {
      // A long cell arrives cut off and can't be judged.
      unread++;
    } else {
      problem ??= aiLabRowProblem(row);
    }
  }
  final judged = rows.length - unread;
  String cut(String s) => s.length > 700 ? '${s.substring(0, 700)}…' : s;
  return {
    'verdict': examples.isNotEmpty ? 'ok' : (problem == null ? 'unknown' : 'no'),
    'format': examples.isEmpty ? null : aiLabFormat(examples),
    'usable': examples.length,
    'judged': judged,
    'senses': [
      for (final sense in kAiLabSenses)
        if (examples.any((e) =>
            (e['media'] as List? ?? const []).any((m) => m['kind'] == sense)))
          sense,
    ],
    if (problem != null) 'problem': problem,
    'examples': [
      for (final e in examples.take(3))
        e['text'] is String
            ? {'text': cut(e['text'] as String)}
            : {
                if (e['media'] != null) 'media': e['media'],
                'messages': [
                  for (final m in (e['messages'] as List).take(4))
                    {'role': m['role'], 'content': cut(m['content'] as String)},
                ],
              },
    ],
  };
}

/// Where the dataset viewer keeps the images and audio of the rows it shows.
/// The dashboard's policy allows no outside hosts, so they go through here,
/// and only these do.
Uri aiLabHubMediaUrl(String? src) {
  final url = Uri.tryParse(src ?? '');
  if (url == null ||
      url.scheme != 'https' ||
      url.host != 'datasets-server.huggingface.co' ||
      url.port != 443 ||
      url.userInfo.isNotEmpty ||
      !RegExp('^/(cached-)?assets/').hasMatch(url.path)) {
    throw const AiLabProblem('That is not a file from a dataset.');
  }
  return url;
}

/// What to serve such a file as, by its ending: Hugging Face calls all of them
/// plain bytes. Null for anything else.
String? aiLabHubMediaType(Uri url) => const {
      'png': 'image/png',
      'jpg': 'image/jpeg',
      'jpeg': 'image/jpeg',
      'webp': 'image/webp',
      'gif': 'image/gif',
      'wav': 'audio/wav',
      'mp3': 'audio/mpeg',
      'flac': 'audio/flac',
      'ogg': 'audio/ogg',
      'opus': 'audio/ogg',
    }[url.path.split('.').last.toLowerCase()];

/// The page shrinks what it sends: an image to 512 pixels, audio to 30
/// seconds at 16 kHz. Both stay well under this, in base64.
const _maxChatFile = 2 * 1024 * 1024;

/// The conversation the page sent: user and assistant turns, ending with a
/// question. A question may come with files of a kind in [senses].
List<Map<String, dynamic>> aiLabChatMessages(Object? raw,
    {List<String> senses = const []}) {
  List<Map<String, String>> files(Object? media) => [
        if (media is List)
          for (final file in media.take(kAiLabMaxMedia))
            if (file
                case {
                  'kind': final String kind,
                  'data': final String data,
                }
                when data.isNotEmpty)
              if (!senses.contains(kind))
                throw const AiLabProblem(
                    'This model did not learn to take in that kind of file.')
              else if (data.length > _maxChatFile)
                throw const AiLabProblem('That file is too big.')
              else
                {'kind': kind, 'data': data},
      ];
  if (raw is List && raw.isNotEmpty && raw.length <= 60) {
    final messages = [
      for (final m in raw)
        if (m
            case {
              'role': final String role && ('user' || 'assistant'),
              'content': final String content,
            }
            when content.length <= 20000)
          if (role == 'user' ? files(m['media']) : const <Map<String, String>>[]
              case final media
              when media.isNotEmpty || content.trim().isNotEmpty)
            {
              'role': role,
              'content': content,
              if (media.isNotEmpty) 'media': media,
            },
    ];
    if (messages.length == raw.length && messages.last['role'] == 'user') {
      return messages;
    }
  }
  throw const AiLabProblem('Type a message first.');
}
