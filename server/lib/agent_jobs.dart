import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// luma-sync's side of the agent runner (`server/agent_runner/`), the
/// container that runs coding-agent CLIs on their free tiers for Add
/// benchmark.
///
/// The two never share a network or a volume beyond one folder
/// (LUMA_AGENT_JOBS_DIR here, `/control` there):
///
/// - `<id>.job.json` — written here: the run's id, `<harness>:<model>`, the
///   benchmark prompt and a time limit;
/// - `<id>.claimed.json`, `<id>.state.json` — the runner's: it took the job,
///   and what it is doing (phase, the agent's last output lines);
/// - `<id>.result.json` — the runner's: done/failed/stopped, the page, token
///   counts if the CLI reported any, a log tail;
/// - `<id>.stop` — written here to end a run;
/// - `harnesses.json` — the runner's heartbeat: which CLIs are installed and
///   signed in, and the models each lists;
/// - `login.sock` — the private stream for admin sign-in requests and output.

/// The harnesses `agent_runner/harnesses.mjs` knows, in its order. A test
/// keeps the two lists the same.
const kAgentHarnessIds = [
  'opencode',
  'kilo',
  'cline',
  'gemini',
  'qwen',
  'kimi',
  'freebuff',
  'vibe',
];

/// Display names, as the runner reports them; for messages written before
/// (or without) a heartbeat.
const kAgentHarnessNames = {
  'opencode': 'OpenCode',
  'kilo': 'Kilo',
  'cline': 'Cline',
  'gemini': 'Gemini CLI',
  'qwen': 'Qwen Code',
  'kimi': 'Kimi CLI',
  'freebuff': 'Freebuff',
  'vibe': 'Mistral Vibe',
};

String agentHarnessName(String id) => kAgentHarnessNames[id] ?? id;

/// How an agent model id reads on a card or in a description:
/// `OpenCode (opencode/big-pickle)`, or `Kimi CLI (default model)`.
String agentRunLabel(String modelId) {
  final parsed = parseAgentModelId(modelId);
  if (parsed == null) return modelId;
  final name = agentHarnessName(parsed.harness);
  return parsed.model.isEmpty ? '$name (default model)' : '$name (${parsed.model})';
}

/// A run the agent runner can't take; its message is shown as is.
class AgentRunnerException implements Exception {
  const AgentRunnerException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// How long one agent run may take inside the runner, and how much longer
/// luma-sync waits for it (a run may queue behind another on its harness).
const kAgentRunTimeout = Duration(minutes: 75);
const kAgentQueueGrace = Duration(minutes: 45);

/// A heartbeat older than this means the runner is down.
const kAgentHeartbeatStale = Duration(minutes: 3);

final _agentModelPattern = RegExp(r'^[A-Za-z0-9._:/@+-]{1,200}$');
final _agentJobIdPattern = RegExp(r'^[a-z0-9]{6,32}$');

num? _freebucksAmount(Object? value) =>
    value is num && value.isFinite && value >= 0 ? value : null;

typedef AgentEffort = ({String value, String label});

List<AgentEffort> _parseEfforts(Object? raw) => [
      if (raw is List)
        for (final e in raw.take(12))
          if (e case {'value': final String value, 'label': final String label}
              when kAgentEfforts.contains(value))
            (
              value: value,
              label: label.length > 40 ? label.substring(0, 40) : label,
            ),
    ];

List<Map<String, String>> _effortsJson(List<AgentEffort> efforts) => [
      for (final e in efforts) {'value': e.value, 'label': e.label},
    ];

class FreebuffAllowance {
  const FreebuffAllowance({
    required this.models,
    this.dailyRemaining,
    this.dailyLimit,
    this.wallet,
    this.resetsAt,
  });

  final Map<String, ({String name, num? freebucks, List<AgentEffort> efforts})>
      models;
  final num? dailyRemaining;
  final num? dailyLimit;
  final num? wallet;
  final DateTime? resetsAt;

  static FreebuffAllowance? parse(Object? raw) {
    if (raw is! Map || raw['models'] is! Map) return null;
    final models = raw['models'] as Map;
    return FreebuffAllowance(
      models: {
        for (final entry in models.entries.take(250))
          if (entry.key case final String id when _agentModelPattern.hasMatch(id))
            if (entry.value case {'name': final String name}
                when name.isNotEmpty && name.length <= 100)
              id: (
                name: name,
                freebucks: _freebucksAmount((entry.value as Map)['freebucks']),
                efforts: _parseEfforts((entry.value as Map)['efforts']),
              ),
      },
      dailyRemaining: _freebucksAmount(raw['dailyRemaining']),
      dailyLimit: _freebucksAmount(raw['dailyLimit']),
      wallet: _freebucksAmount(raw['wallet']),
      resetsAt: raw['resetsAt'] is String
          ? DateTime.tryParse(raw['resetsAt'] as String)
          : null,
    );
  }

  Map<String, Object?> toJson() => {
        'models': {
          for (final entry in models.entries)
            entry.key: {
              'name': entry.value.name,
              'freebucks': entry.value.freebucks,
              'efforts': _effortsJson(entry.value.efforts),
            },
        },
        'dailyRemaining': dailyRemaining,
        'dailyLimit': dailyLimit,
        'wallet': wallet,
        'resetsAt': resetsAt?.toUtc().toIso8601String(),
      };
}

/// The harness and model in an Add benchmark model id (`opencode:opencode/
/// big-pickle`, or just `kimi` for the harness's default model). Null when
/// it names no harness the runner knows.
({String harness, String model})? parseAgentModelId(String raw) {
  final at = raw.indexOf(':');
  final harness = at < 0 ? raw : raw.substring(0, at);
  final model = at < 0 ? '' : raw.substring(at + 1);
  if (!kAgentHarnessIds.contains(harness)) return null;
  if (model.isNotEmpty && !_agentModelPattern.hasMatch(model)) return null;
  return (harness: harness, model: model);
}

/// The reasoning levels a harness may report it can be told to use, in
/// order. The runner says which of them each CLI takes.
const kAgentEfforts = [
  'none',
  'minimal',
  'low',
  'medium',
  'high',
  'xhigh',
  'max',
  'ultra',
];

/// One harness as the runner last reported it.
class AgentHarness {
  const AgentHarness({
    required this.id,
    required this.name,
    this.installed = false,
    this.version = '',
    this.signedIn = false,
    this.needsLogin = true,
    this.experimental = false,
    this.defaultModel = '',
    this.efforts = const [],
    this.models = const [],
    this.modelNames = const {},
    this.modelsUpdatedAtMs = 0,
    this.listsModels = false,
    this.free = '',
    this.freebuff,
    this.busy,
    this.queued = 0,
    this.login = '',
  });

  final String id;
  final String name;
  final bool installed;
  final String version;
  final bool signedIn;
  final bool needsLogin;
  final bool experimental;
  final String defaultModel;

  /// The reasoning levels this CLI takes a flag for, with their labels.
  /// Empty when it takes none; a run without a level always works.
  final List<AgentEffort> efforts;
  final List<String> models;

  /// Full display names for some of [models], when the CLI's catalog has
  /// them (OpenCode's "DeepSeek V4.1 Flash 1214 Free").
  final Map<String, String> modelNames;
  final int modelsUpdatedAtMs;
  final bool listsModels;
  final String free;
  final FreebuffAllowance? freebuff;
  final String? busy;
  final int queued;
  final String login;

  /// Can take a run now: installed, and signed in unless it needs no login.
  bool get ready => installed && (signedIn || !needsLogin);

  /// The reasoning levels a run on [model] can ask for. Freebuff's differ
  /// per model; every other CLI takes the same ones whatever the model.
  List<AgentEffort> effortsFor(String model) =>
      freebuff?.models[model]?.efforts ?? efforts;

  static AgentHarness? parse(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    if (id is! String || !kAgentHarnessIds.contains(id)) return null;
    String str(String k, [int max = 400]) {
      final v = raw[k];
      if (v is! String) return '';
      return v.length > max ? v.substring(0, max) : v;
    }

    final models = raw['models'];
    final names = raw['modelNames'];
    final listed = <String>[
      if (models is List)
        for (final m in models.take(500))
          if (m is String && _agentModelPattern.hasMatch(m)) m,
    ];
    return AgentHarness(
      id: id,
      name: str('name', 60).isEmpty ? id : str('name', 60),
      installed: raw['installed'] == true,
      version: str('version', 80),
      signedIn: raw['signedIn'] == true,
      needsLogin: raw['needsLogin'] != false,
      experimental: raw['experimental'] == true,
      defaultModel: _agentModelPattern.hasMatch(str('defaultModel'))
          ? str('defaultModel')
          : '',
      efforts: _parseEfforts(raw['efforts']),
      models: listed,
      modelNames: {
        if (names is Map)
          for (final m in listed)
            if (names[m] case final String n when n.trim().isNotEmpty)
              m: n.trim().length > 120 ? n.trim().substring(0, 120) : n.trim(),
      },
      modelsUpdatedAtMs: (raw['modelsUpdatedAtMs'] as num?)?.toInt() ?? 0,
      listsModels: raw['listsModels'] == true,
      free: str('free'),
      freebuff: id == 'freebuff' ? FreebuffAllowance.parse(raw['freebuff']) : null,
      busy: raw['busy'] is String ? raw['busy'] as String : null,
      queued: (raw['queued'] as num?)?.toInt() ?? 0,
      login: str('login', 120),
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'installed': installed,
        'version': version,
        'signedIn': signedIn,
        'needsLogin': needsLogin,
        'experimental': experimental,
        'ready': ready,
        'defaultModel': defaultModel,
        'efforts': _effortsJson(efforts),
        'models': models,
        'modelNames': modelNames,
        'modelsUpdatedAtMs': modelsUpdatedAtMs,
        'listsModels': listsModels,
        'free': free,
        if (freebuff case final allowance?) 'freebuff': allowance.toJson(),
        'busy': busy,
        'queued': queued,
        'login': login,
      };
}

/// The runner's heartbeat file.
class AgentRunnerStatus {
  const AgentRunnerStatus({
    required this.updatedAtMs,
    this.refreshAckMs = 0,
    required this.network,
    required this.accepting,
    required this.harnesses,
    this.loginAvailable = false,
  });

  final int updatedAtMs;
  final int refreshAckMs;

  /// `locked` once its firewall is up, `open (…)` when the operator turned
  /// it off, `error: …` when it failed (the runner then takes no jobs).
  final String network;
  final bool accepting;
  final bool loginAvailable;
  final List<AgentHarness> harnesses;

  bool onlineAt(DateTime now) =>
      accepting &&
      now.millisecondsSinceEpoch - updatedAtMs <
          kAgentHeartbeatStale.inMilliseconds;

  AgentHarness? harness(String id) =>
      harnesses.where((h) => h.id == id).firstOrNull;

  static AgentRunnerStatus? parse(Object? raw) {
    if (raw is! Map) return null;
    final list = raw['harnesses'];
    return AgentRunnerStatus(
      updatedAtMs: (raw['updatedAtMs'] as num?)?.toInt() ?? 0,
      refreshAckMs: (raw['refreshAckMs'] as num?)?.toInt() ?? 0,
      network: raw['network'] is String ? raw['network'] as String : '',
      accepting: raw['accepting'] == true,
      loginAvailable: raw['loginAvailable'] == true,
      harnesses: [
        if (list is List)
          for (final h in list)
            if (AgentHarness.parse(h) case final parsed?) parsed,
      ],
    );
  }

  Map<String, Object?> toJson(DateTime now) => {
        'online': onlineAt(now),
        'updatedAtMs': updatedAtMs,
        'network': network,
        'accepting': accepting,
        'loginAvailable': loginAvailable,
        'harnesses': [for (final h in harnesses) h.toJson()],
      };
}

/// The Add benchmark model ids for the runner's harnesses: one per listed
/// model, plus the bare harness (its own default model) for every harness
/// that is installed.
List<String> agentModelIds(AgentRunnerStatus? status) => [
      if (status != null)
        for (final h in status.harnesses)
          if (h.installed) ...[
            h.id,
            for (final m in h.models)
              if (m != h.defaultModel) '${h.id}:$m',
          ],
    ];

/// What a finished run handed back.
class AgentRunResult {
  const AgentRunResult({
    required this.state,
    this.html,
    this.error,
    this.exitCode,
    this.timedOut = false,
    this.durationSec = 0,
    this.inputTokens = 0,
    this.cachedTokens = 0,
    this.outputTokens = 0,
    this.totalTokens = 0,
    this.costUsd = 0,
    this.page,
    this.files = const [],
    this.logTail = '',
  });

  /// done · failed · stopped
  final String state;
  final String? html;
  final String? error;
  final int? exitCode;
  final bool timedOut;
  final int durationSec;
  final int inputTokens;

  /// The part of [inputTokens] read from the provider's cache.
  final int cachedTokens;
  final int outputTokens;
  final int totalTokens;
  final double costUsd;
  final String? page;
  final List<String> files;
  final String logTail;

  static AgentRunResult parse(Map<String, dynamic> j) {
    final tokens = j['tokens'] is Map ? j['tokens'] as Map : const {};
    int count(Object? v) => v is num && v >= 0 ? v.toInt() : 0;
    final state = j['state'];
    final html = j['html'];
    return AgentRunResult(
      state: state == 'done' || state == 'stopped' ? state as String : 'failed',
      html: html is String && html.isNotEmpty ? html : null,
      error: j['error'] is String ? j['error'] as String : null,
      exitCode: (j['exitCode'] as num?)?.toInt(),
      timedOut: j['timedOut'] == true,
      durationSec: count(j['durationSec']),
      inputTokens: count(tokens['input']),
      cachedTokens: count(tokens['cached']),
      outputTokens: count(tokens['output']),
      totalTokens: count(tokens['total']),
      costUsd: tokens['cost'] is num ? (tokens['cost'] as num).toDouble() : 0,
      page: j['page'] is String ? j['page'] as String : null,
      files: [
        if (j['files'] is List)
          for (final f in (j['files'] as List).take(60))
            if (f is String) f,
      ],
      logTail: j['logTail'] is String ? j['logTail'] as String : '',
    );
  }

  /// What the dashboard's "raw reply" view shows for an agent run: how it
  /// ended, the files it left and the agent's last output.
  String report(String harnessModel) => [
        'Agent run: $harnessModel',
        'Result: $state${error == null ? '' : ' — $error'}',
        if (exitCode != null) 'Exit code: $exitCode${timedOut ? ' (timed out)' : ''}',
        'Took: ${durationSec}s',
        if (totalTokens > 0)
          'Tokens: $totalTokens ($inputTokens in, $outputTokens out)',
        if (page != null) 'Page: $page',
        if (files.isNotEmpty) 'Files:\n  ${files.join('\n  ')}',
        '',
        '--- last output ---',
        logTail,
      ].join('\n');
}

/// The shared folder, from luma-sync's side.
class AgentJobFolder {
  AgentJobFolder(this.dir);

  final String dir;

  File _file(String name) => File('$dir/$name');

  static void _checkId(String id) {
    if (!_agentJobIdPattern.hasMatch(id)) {
      throw ArgumentError('Not an agent job id: $id');
    }
  }

  Future<Map<String, dynamic>?> _readJson(String name) async {
    try {
      final decoded = jsonDecode(await _file(name).readAsString());
      return decoded is Map<String, dynamic> ? decoded : null;
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }

  Future<void> _writeJson(String name, Object data) async {
    final tmp = _file('.$name.$pid.tmp');
    await tmp.writeAsString(jsonEncode(data), flush: true);
    await tmp.rename('$dir/$name');
  }

  Future<AgentRunnerStatus?> status() async =>
      AgentRunnerStatus.parse(await _readJson('harnesses.json'));

  /// Asks the runner to re-check harness statuses and force-refresh model
  /// catalogs now (either one [harness] or all of them).
  Future<int> requestRefresh({String? harness, DateTime? now}) async {
    if (harness != null && !kAgentHarnessIds.contains(harness)) {
      throw ArgumentError('Not an agent harness: $harness');
    }
    final requestedAtMs = (now ?? DateTime.now()).millisecondsSinceEpoch;
    await _writeJson('harnesses.refresh', {
      'requestedAtMs': requestedAtMs,
      if (harness != null) 'harness': harness,
    });
    return requestedAtMs;
  }

  /// Login input and output stay in memory over the runner's socket.
  Future<Map<String, dynamic>> login(Map<String, dynamic> request) async {
    final socket = await Socket.connect(
      InternetAddress('$dir/login.sock', type: InternetAddressType.unix),
      0,
      timeout: const Duration(seconds: 2),
    );
    try {
      socket.writeln(jsonEncode(request));
      final response = await socket
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .first
          .timeout(const Duration(seconds: 15));
      return jsonDecode(response) as Map<String, dynamic>;
    } finally {
      socket.destroy();
    }
  }

  /// Hands a run to the runner. [model] is the `<harness>:<model>` id.
  Future<void> submit({
    required String id,
    required String model,
    required String prompt,
    String effort = '',
    String mode = 'page',
    String? html,
    Duration timeout = kAgentRunTimeout,
  }) async {
    _checkId(id);
    if (parseAgentModelId(model) == null) {
      throw ArgumentError('Not an agent harness model: $model');
    }
    if (mode != 'page' && mode != 'tools' && mode != 'repair') {
      throw ArgumentError('Unknown agent job mode: $mode');
    }
    if (mode == 'repair' && (html == null || html.isEmpty)) {
      throw ArgumentError('Repair jobs require html.');
    }
    await _writeJson('$id.job.json', {
      'id': id,
      'model': model,
      'prompt': prompt,
      if (effort.isNotEmpty) 'effort': effort,
      if (mode != 'page') 'mode': mode,
      if (html != null) 'html': html,
      'timeoutSec': timeout.inSeconds,
    });
  }

  /// Pending bridged tool calls from `agent-runner` for a `mode: 'tools'` run,
  /// ordered by sequence number.
  Future<List<({int seq, Map<String, dynamic> body})>> pendingToolCalls(
      String id) async {
    _checkId(id);
    final pattern = RegExp('^${RegExp.escape(id)}\\.treq\\.(\\d+)\\.json\$');
    final found = <({int seq, Map<String, dynamic> body})>[];
    try {
      await for (final entity in Directory(dir).list()) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last;
        final m = pattern.firstMatch(name);
        if (m == null) continue;
        final seq = int.tryParse(m.group(1)!);
        if (seq == null) continue;
        final body = await _readJson(name);
        if (body != null) found.add((seq: seq, body: body));
      }
    } on FileSystemException {
      return const [];
    }
    found.sort((a, b) => a.seq.compareTo(b.seq));
    return found;
  }

  /// Answers a bridged tool call and removes its request file.
  Future<void> replyToolCall(
      String id, int seq, Map<String, dynamic> reply) async {
    _checkId(id);
    await _writeJson('$id.tres.$seq.json', reply);
    try {
      await _file('$id.treq.$seq.json').delete();
    } on FileSystemException {
      // Already removed.
    }
  }

  /// The runner's live state for a run, or null before it claimed it.
  Future<Map<String, dynamic>?> state(String id) {
    _checkId(id);
    return _readJson('$id.state.json');
  }

  /// Whether the runner has taken the run off the queue file.
  Future<bool> claimed(String id) async {
    _checkId(id);
    return !await _file('$id.job.json').exists();
  }

  /// Whether the runner still has this run (queued, running, or finished
  /// and waiting to be collected).
  Future<bool> hasJob(String id) async {
    _checkId(id);
    for (final name in [
      '$id.job.json',
      '$id.claimed.json',
      '$id.state.json',
      '$id.result.json',
    ]) {
      if (await _file(name).exists()) return true;
    }
    return false;
  }

  Future<AgentRunResult?> result(String id) async {
    _checkId(id);
    final j = await _readJson('$id.result.json');
    return j == null ? null : AgentRunResult.parse(j);
  }

  Future<void> stop(String id) async {
    _checkId(id);
    await _file('$id.stop').writeAsString('stop', flush: true);
  }

  /// Removes every file of a run. The runner's `.claimed`/`.state` are its
  /// own to remove; a job file it never took is withdrawn here.
  Future<void> clear(String id) async {
    _checkId(id);
    for (final name in ['$id.job.json', '$id.result.json', '$id.stop']) {
      try {
        await _file(name).delete();
      } on FileSystemException {
        // Never written, or already gone.
      }
    }
    final prefix = '$id.';
    try {
      await for (final entity in Directory(dir).list()) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last;
        if (name.startsWith('${prefix}treq.') ||
            name.startsWith('${prefix}tres.')) {
          await entity.delete();
        }
      }
    } on FileSystemException {
      // Nothing to remove.
    }
  }

  /// Drops results no run here is waiting for (a luma-sync restart loses
  /// track of runs in flight), once they are a day old.
  Future<void> sweep(Set<String> active, {DateTime? now}) async {
    final cutoff = (now ?? DateTime.now()).subtract(const Duration(days: 1));
    try {
      await for (final entity in Directory(dir).list()) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last;
        final m = RegExp(
                r'^([a-z0-9]{6,32})\.(result\.json|job\.json|stop|(?:treq|tres)\.\d+\.json)$')
            .firstMatch(name);
        if (m == null || active.contains(m.group(1))) continue;
        if ((await entity.stat()).modified.isBefore(cutoff)) {
          await entity.delete();
        }
      }
    } on FileSystemException {
      // The folder isn't mounted; nothing to sweep.
    }
  }
}
