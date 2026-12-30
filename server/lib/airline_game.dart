import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data' show BytesBuilder;

import 'ai_usage_store.dart' show AiCallUsage;
import 'document_benchmarks.dart' show DocumentRunnerUnavailable;
import 'tool_benchmarks.dart';
import 'util.dart';

/// The algorithm variant: a benchmark kind like any other. The live variant,
/// in which models decide themselves, is an [AirlineMatch].
const kAirlineAlgorithmKind = 'airline_algorithm';

/// Airlines in a match. The baseline flies along as a fifth.
const kAirlineSeats = 4;
const kAirlineQuarters = 20;

/// The engine's rulesets (`RULESETS` in world.js).
const kAirlineRulesets = {
  'standard': 'Standard',
  'crisis': 'Crisis',
  'price_war': 'Price war',
  'tight_credit': 'Tight credit',
};

const _strategyMarker = 'id="airline-strategy"';
const _reportMarker = '<meta name="luma-airline-game"';

bool isAirlineSubmission(String page) => RegExp(
        r'''<script\b[^>]*\bid\s*=\s*["']airline-strategy["'][^>]*>\s*\S''',
        caseSensitive: false)
    .hasMatch(page);

bool isAirlineReport(String page) =>
    page.contains(_reportMarker) && page.contains(_strategyMarker);

/// The line under a finished Add benchmark run.
String? airlineValidationSummary(String page) {
  final json = RegExp(r'<meta name="luma-airline-game" content="([^"]*)">')
      .firstMatch(page)?[1];
  if (json == null) return null;
  try {
    final data = jsonDecode(json.replaceAllMapped(
        RegExp(r'&#(\d+);'), (m) => String.fromCharCode(int.parse(m[1]!))));
    if (data is! Map) return null;
    String million(Object? v) =>
        '${((v as num? ?? 0) / 1e6).toStringAsFixed(1)}m';
    return 'Average value ${million(data['average'])} over ${data['runs']} runs · '
        'bankrupt in ${data['bankrupt']} · '
        'beats the fixed rules in ${data['beatsBaseline']}';
  } on Object {
    return null;
  }
}

/// Has the engine run [request]: in the isolated renderer, because an
/// algorithm is code a model wrote. Only a development machine without one
/// runs Node itself. Throws [ArgumentError] for what is wrong with the request.
Future<Map<String, dynamic>> airlineEngine(Map<String, dynamic> request,
    {String? rendererUrl}) async {
  final url = _rendererUrl(rendererUrl);
  final Object? answer;
  if (url.isEmpty) {
    final script = [
      'tool/airline_game_eval.mjs',
      'server/tool/airline_game_eval.mjs',
    ].firstWhere((p) => File(p).existsSync(),
        orElse: () => throw StateError('Could not find airline_game_eval.mjs'));
    final process = await Process.start('node', [script]);
    process.stdin.add(utf8.encode(jsonEncode(request)));
    await process.stdin.close();
    final out = utf8.decodeStream(process.stdout);
    final err = utf8.decodeStream(process.stderr);
    if (await process.exitCode != 0) throw ArgumentError((await err).trim());
    answer = jsonDecode(await out);
  } else {
    final reply = jsonDecode(utf8
        .decode(await _askRenderer('$url/airline-game', jsonEncode(request))));
    if (reply is Map && reply['error'] is String) {
      throw ArgumentError(reply['error']);
    }
    answer = reply is Map ? reply['result'] : null;
  }
  if (answer is! Map<String, dynamic>) {
    throw const DocumentRunnerUnavailable(
        'The renderer sent no answer of the airline game.');
  }
  return answer;
}

/// [html] as a PDF, or null without a renderer.
Future<List<int>?> airlinePdf(String html, {String? rendererUrl}) async {
  final url = _rendererUrl(rendererUrl);
  if (url.isEmpty) return null;
  return _askRenderer('$url/airline-pdf', jsonEncode({'html': html}));
}

String _rendererUrl(String? given) =>
    (given ?? Platform.environment['LUMA_RENDERER_URL'] ?? '')
        .trim()
        .replaceAll(RegExp(r'/+$'), '');

Future<List<int>> _askRenderer(String url, String body) async {
  // A report may wait behind a scene or film that is being drawn.
  const patience = Duration(minutes: 15);
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  try {
    final request = await client.postUrl(Uri.parse(url));
    request.headers.contentType = ContentType.json;
    request.add(utf8.encode(body));
    final response = await request.close().timeout(patience);
    final bytes = await response
        .fold(BytesBuilder(copy: false), (b, chunk) => b..add(chunk))
        .timeout(patience);
    if (response.statusCode != HttpStatus.ok) {
      throw DocumentRunnerUnavailable(response.statusCode == HttpStatus.notFound
          ? 'The renderer is too old for the airline game; rebuild it.'
          : 'The renderer could not run the airline game (HTTP ${response.statusCode}).');
    }
    return bytes.takeBytes();
  } on IOException catch (e) {
    throw DocumentRunnerUnavailable('The renderer did not answer: $e');
  } on TimeoutException {
    throw const DocumentRunnerUnavailable(
        'The renderer did not finish in time.');
  } finally {
    client.close(force: true);
  }
}

/// Plays a submitted algorithm and turns it into its report page, which keeps
/// the algorithm so the app can let it play others.
Future<List<int>> prepareAirlineScene(List<int> bytes,
    {String? rendererUrl}) async {
  final page = utf8.decode(bytes, allowMalformed: true);
  if (isAirlineReport(page)) return bytes;
  if (!isAirlineSubmission(page)) {
    throw ArgumentError('An airline algorithm has to be in '
        '<script type="text/plain" id="airline-strategy">.');
  }
  final result = await airlineEngine({'op': 'algorithm', 'submission': page},
      rendererUrl: rendererUrl);
  if (result['error'] case final String error) throw ArgumentError(error);
  return utf8.encode(result['html'] as String);
}

/// One model in a live match.
class AirlinePlayer {
  const AirlinePlayer(
      {required this.upstream,
      required this.model,
      this.effort = '',
      this.via = ''});

  static AirlinePlayer? fromJson(Object? j) => j is Map &&
          j['upstream'] is String &&
          j['model'] is String
      ? AirlinePlayer(
          upstream: j['upstream'] as String,
          model: j['model'] as String,
          effort: j['effort'] is String ? j['effort'] as String : '',
          via: j['via'] is String ? j['via'] as String : '')
      : null;

  final String upstream;
  final String model;
  final String effort;

  /// The provider's name for people.
  final String via;

  String get label {
    final name = model.split('/').last;
    return effort.isEmpty ? name : '$name ($effort)';
  }

  Map<String, dynamic> toJson() =>
      {'upstream': upstream, 'model': model, 'effort': effort, 'via': via};
}

/// Four models running an airline each. Everything they answered is kept, so
/// the engine can work out any moment of it again and a match that stopped
/// goes on where it was.
class AirlineMatch {
  AirlineMatch({
    required this.id,
    required this.ruleset,
    required this.luck,
    required this.players,
    required this.startedAtMs,
    this.status = 'running',
  });

  static AirlineMatch? fromJson(Object? j) {
    if (j is! Map || j['id'] is! String || j['players'] is! List) return null;
    final players = [
      for (final p in j['players'] as List)
        if (AirlinePlayer.fromJson(p) case final player?) player,
    ];
    if (players.length != kAirlineSeats) return null;
    final status = '${j['status']}';
    return AirlineMatch(
      id: j['id'] as String,
      ruleset: '${j['ruleset']}',
      luck: '${j['luck']}',
      players: players,
      startedAtMs: (j['startedAtMs'] as num?)?.toInt() ?? 0,
      status: status == 'running' ? 'stopped' : status,
    )
      ..finishedAtMs = (j['finishedAtMs'] as num?)?.toInt()
      ..note = status == 'running'
          ? 'Was interrupted, for example by a restart of the server.'
          : '${j['note'] ?? ''}'
      ..hash = '${j['hash'] ?? ''}'
      ..standing = maps(j['standing'])
      ..values = j['values'] is List ? j['values'] as List : const []
      ..now = maps(j['now'])
      ..decisions.addAll([
        if (j['decisions'] case final List quarters)
          for (final q in quarters)
            if (q is List) [for (final a in q) a is Map<String, dynamic> ? a : null],
      ])
      ..pending.addAll({
        if (j['pending'] case final Map waiting)
          for (final e in waiting.entries)
            if (e.value is Map<String, dynamic>)
              int.parse('${e.key}'): e.value as Map<String, dynamic>,
      });
  }

  static List<Map<String, dynamic>> maps(Object? v) =>
      v is List ? v.whereType<Map<String, dynamic>>().toList() : const [];

  final String id;
  final String ruleset;
  final String luck;
  final List<AirlinePlayer> players;
  final int startedAtMs;

  /// running, done, stopped or failed. The last two can go on.
  String status;
  int? finishedAtMs;
  String note = '';
  String phase = '';
  String hash = '';

  /// Per finished quarter the four answers; null for a bankrupt airline.
  final List<List<Map<String, dynamic>?>> decisions = [];

  /// Answers of the quarter that isn't complete yet, by seat.
  final Map<int, Map<String, dynamic>> pending = {};

  /// What the airlines are worth while the match goes on.
  List<Map<String, dynamic>> now = const [];
  List<Map<String, dynamic>> standing = const [];
  List<dynamic> values = const [];
  bool stopRequested = false;

  bool get running => status == 'running';

  Iterable<Map<String, dynamic>> get _answers => [
        ...decisions.expand((q) => q),
        ...pending.values,
      ].whereType<Map<String, dynamic>>();

  num _sum(String key) =>
      _answers.fold<num>(0, (s, a) => s + ((a[key] as num?) ?? 0));

  Map<String, dynamic> get engineMatch => {'ruleset': ruleset, 'luck': luck};

  /// For the dashboard and the app: no answers, no notes.
  Map<String, dynamic> summary() => {
        'id': id,
        'ruleset': ruleset,
        'rulesetLabel': kAirlineRulesets[ruleset] ?? ruleset,
        'luck': luck,
        'players': [
          for (final p in players)
            {'label': p.label, 'model': p.model, 'effort': p.effort, 'via': p.via},
        ],
        'status': status,
        'quarter': decisions.length,
        'quarters': kAirlineQuarters,
        'startedAtMs': startedAtMs,
        'finishedAtMs': finishedAtMs,
        'standing': standing,
        'values': values,
      };

  Map<String, dynamic> adminJson() => {
        ...summary(),
        'note': note,
        'phase': phase,
        'now': now,
        'waitingFor': [
          if (running && now.isNotEmpty)
            for (var i = 0; i < players.length; i++)
              if (now[i]['died'] == null && !pending.containsKey(i))
                players[i].label,
        ],
        'inputTokens': _sum('inputTokens'),
        'outputTokens': _sum('outputTokens'),
        'costUsd': _answers.any((a) => a['costUsd'] != null) ? _sum('costUsd') : null,
      };

  Map<String, dynamic> toJson() => {
        ...summary(),
        'players': [for (final p in players) p.toJson()],
        'note': note,
        'hash': hash,
        'now': now,
        'decisions': decisions,
        'pending': {for (final e in pending.entries) '${e.key}': e.value},
      };
}

/// The played matches: `<data>/airline_matches/<id>.json`, with the report
/// (`.html`) and the full log (`.log.json`) of a finished one next to it.
class AirlineMatchStore {
  AirlineMatchStore(String dataDir)
      : _dir = Directory('$dataDir/airline_matches') {
    if (!_dir.existsSync()) return;
    for (final file in _dir.listSync().whereType<File>()) {
      if (!file.path.endsWith('.json') || file.path.endsWith('.log.json')) {
        continue;
      }
      try {
        final match = AirlineMatch.fromJson(jsonDecode(file.readAsStringSync()));
        if (match != null) _matches[match.id] = match;
      } catch (e) {
        stderr.writeln('[luma] could not read ${file.path}: $e');
      }
    }
  }

  final Directory _dir;
  final Map<String, AirlineMatch> _matches = {};
  final AsyncLock _lock = AsyncLock();

  /// Newest first.
  List<AirlineMatch> get matches => _matches.values.toList()
    ..sort((a, b) => b.startedAtMs.compareTo(a.startedAtMs));

  AirlineMatch? operator [](String? id) => _matches[id];

  Future<void> save(AirlineMatch match) => _lock.synchronized(() async {
        _matches[match.id] = match;
        await _dir.create(recursive: true);
        await atomicWriteString(
            '${_dir.path}/${match.id}.json', jsonEncode(match.toJson()));
      });

  Future<void> saveReport(String id, String html, Object? log) =>
      _lock.synchronized(() async {
        await _dir.create(recursive: true);
        await atomicWriteString('${_dir.path}/$id.log.json', jsonEncode(log));
        await atomicWriteString('${_dir.path}/$id.html', html);
      });

  File report(String id) => File('${_dir.path}/$id.html');
  File log(String id) => File('${_dir.path}/$id.log.json');

  Future<void> delete(String id) => _lock.synchronized(() async {
        _matches.remove(id);
        for (final file in [
          File('${_dir.path}/$id.json'),
          report(id),
          log(id),
        ]) {
          if (await file.exists()) await file.delete();
        }
      });

  /// Every model over all its finished matches of [ruleset], or of all.
  List<Map<String, dynamic>> board({String? ruleset}) {
    final rows = <String, List<Map<String, dynamic>>>{};
    for (final m in matches) {
      if (m.status != 'done' || (ruleset != null && m.ruleset != ruleset)) continue;
      final four = m.standing.take(kAirlineSeats).toList();
      if (four.length < kAirlineSeats) continue;
      final best = four.map((s) => s['equity'] as num).reduce(math.max);
      for (final (i, s) in four.indexed) {
        (rows[m.players[i].label] ??= []).add({
          ...s,
          'won': best > 0 && s['equity'] == best,
        });
      }
    }
    double? mean(List<Map<String, dynamic>> list, String key) {
      final values = [for (final s in list) if (s[key] is num) s[key] as num];
      return values.isEmpty
          ? null
          : values.reduce((a, b) => a + b) / values.length;
    }

    return [
      for (final e in rows.entries)
        {
          'label': e.key,
          'matches': e.value.length,
          'wins': e.value.where((s) => s['won'] == true).length,
          'survived': e.value.where((s) => s['died'] == null).length,
          'equity': mean(e.value, 'equity'),
          'average': mean(e.value, 'average'),
          'skill': mean(e.value, 'skill'),
        },
    ]..sort((a, b) => ((b['skill'] as double?) ?? double.negativeInfinity)
        .compareTo((a['skill'] as double?) ?? double.negativeInfinity));
  }
}

/// One streamed request to the model in [seat].
typedef AirlineAsk = Future<void> Function(
    int seat, List<Map<String, dynamic>> messages, ToolTurnAccumulator turn);
typedef AirlineEngineCall = Future<Map<String, dynamic>> Function(
    Map<String, dynamic> request);

/// Plays [match] to its end: all four decide at the same time, and nobody's
/// answer reaches the engine before everybody has given one.
class AirlineMatchRunner {
  AirlineMatchRunner({
    required this.match,
    required this.engine,
    required this.ask,
    required this.save,
    this.onUsage,
    this.wait = _sleep,
  });

  static Future<void> _sleep(Duration d) => Future<void>.delayed(d);
  static const _maxRetries = 5;
  static const _rateLimitPatience = Duration(minutes: 30);

  final AirlineMatch match;
  final AirlineEngineCall engine;
  final AirlineAsk ask;
  final Future<void> Function() save;
  final Future<void> Function(int seat, AiCallUsage usage)? onUsage;
  final Future<void> Function(Duration) wait;

  Map<String, dynamic> get _so => {
        'match': match.engineMatch,
        'decisions': match.decisions,
      };

  /// Returns the engine's report once the match is over, or null when it was
  /// stopped. Throws when a model or the renderer can't go on.
  Future<Map<String, dynamic>?> run() async {
    while (true) {
      final turn = await engine({'op': 'turn', ..._so});
      match.now = [
        for (final a in turn['airlines'] as List) a as Map<String, dynamic>,
      ];
      if (turn['over'] == true) break;
      if (match.stopRequested) return null;
      final pages = (turn['pages'] as Map).cast<String, dynamic>();
      if (pages.isEmpty) {
        // Only the baseline still flies; the engine needs the empty quarters.
        match.decisions.add(List.filled(kAirlineSeats, null));
        continue;
      }
      match.phase = 'deciding';
      Object? problem;
      await Future.wait([
        for (final e in pages.entries)
          if (!match.pending.containsKey(int.parse(e.key)))
            _decide(int.parse(e.key), e.value as String).then((row) async {
              if (row == null) return;
              match.pending[int.parse(e.key)] = row;
              await save();
            }, onError: (Object e2) {
              problem ??= e2;
            }),
      ]);
      if (problem case final e?) throw e;
      if (match.stopRequested) return null;
      match.decisions.add([
        for (var i = 0; i < kAirlineSeats; i++) match.pending[i],
      ]);
      match.pending.clear();
      await save();
    }
    match.phase = 'writing the report';
    return engine({
      'op': 'report',
      ..._so,
      'players': [
        for (final p in match.players) {'label': p.label, 'about': p.via},
      ],
      'playedAt': _date(DateTime.fromMillisecondsSinceEpoch(match.startedAtMs)),
    });
  }

  static String _date(DateTime d) {
    const months = [
      'January', 'February', 'March', 'April', 'May', 'June', 'July', //
      'August', 'September', 'October', 'November', 'December',
    ];
    return '${d.day} ${months[d.month - 1]} ${d.year}';
  }

  /// One airline's decision, corrected once when it can't be carried out.
  Future<Map<String, dynamic>?> _decide(int seat, String page) async {
    final messages = <Map<String, dynamic>>[
      {'role': 'user', 'content': page},
    ];
    final watch = Stopwatch();
    var usage = const AiCallUsage();
    double? cost;
    List<Object?> firstErrors = const [];
    for (var go = 0;; go++) {
      final reply = await _ask(seat, messages, watch);
      if (reply == null) return null;
      usage = AiCallUsage(
        inputTokens: usage.inputTokens + reply.usage.inputTokens,
        outputTokens: usage.outputTokens + reply.usage.outputTokens,
      );
      if (reply.usage.costUsd case final c?) cost = (cost ?? 0) + c;
      final text = reply.content;
      final checked = await engine(
          {'op': 'check', ..._so, 'seat': seat, 'answer': text});
      final ok = checked['ok'] == true;
      final errors = (checked['errors'] as List?) ?? const [];
      if (ok || go == 1) {
        return {
          'decision': ok ? checked['decision'] : null,
          if (!ok) 'errors': errors,
          if (firstErrors.isNotEmpty) 'firstErrors': firstErrors,
          'answer': text.length > 12000 ? text.substring(0, 12000) : text,
          'ms': watch.elapsedMilliseconds,
          'inputTokens': usage.inputTokens,
          'outputTokens': usage.outputTokens,
          if (cost != null) 'costUsd': cost,
        };
      }
      firstErrors = errors;
      messages.addAll([
        {'role': 'assistant', 'content': text.isEmpty ? '(no answer)' : text},
        {
          'role': 'user',
          'content': 'This decision can\'t be carried out, so nothing of it '
              'has happened:\n${errors.map((e) => '- $e').join('\n')}\n\n'
              'Answer once more with the whole decision as one JSON object.',
        },
      ]);
    }
  }

  Future<ToolTurn?> _ask(int seat, List<Map<String, dynamic>> messages,
      Stopwatch watch) async {
    var tries = 0;
    var waited = Duration.zero;
    while (!match.stopRequested) {
      final turn = ToolTurnAccumulator(ReplayRecorder());
      try {
        watch.start();
        try {
          await ask(seat, messages, turn);
        } finally {
          watch.stop();
          await onUsage?.call(seat, turn.usage);
        }
        if (match.stopRequested) return null;
        final reply = turn.turn;
        if (turn.error != null && reply.content.isEmpty) {
          final limited = turn.errorCode == 429;
          throw ToolTurnRetry(turn.error!,
              rateLimited: limited,
              wait: limited ? const Duration(seconds: 30) : null);
        }
        return ToolTurn(content: reply.content, usage: turn.usage);
      } on ToolTurnRetry catch (e) {
        final Duration pause;
        if (e.rateLimited) {
          final asked = e.wait;
          if (asked == null) {
            throw ToolModelRefused(
                '${match.players[seat].label}: ${e.message}');
          }
          pause = asked;
          waited += pause;
          if (waited > _rateLimitPatience) {
            throw ToolModelRefused(
                '${match.players[seat].label} is still rate-limited after '
                '${_rateLimitPatience.inMinutes} minutes: ${e.message}');
          }
        } else {
          if (++tries > _maxRetries) {
            throw ToolModelRefused(
                '${match.players[seat].label}: ${e.message}');
          }
          pause = e.wait ?? Duration(seconds: math.min(60, 4 << tries));
        }
        const step = Duration(seconds: 1);
        for (var left = pause;
            left > Duration.zero && !match.stopRequested;
            left -= step) {
          await wait(left < step ? left : step);
        }
      } on ToolModelRefused catch (e) {
        throw ToolModelRefused('${match.players[seat].label}: ${e.message}');
      } on ToolContextFull catch (e) {
        throw ToolModelRefused('${match.players[seat].label}: ${e.message}');
      }
    }
    return null;
  }
}
