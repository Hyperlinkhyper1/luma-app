import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:luma_sync_server/ai_benchmark_store.dart';
import 'package:luma_sync_server/ai_model_catalog.dart';
import 'package:luma_sync_server/ai_usage_store.dart';
import 'package:luma_sync_server/api.dart';
import 'package:luma_sync_server/benchmark_judge.dart';
import 'package:luma_sync_server/benchmark_repair.dart';
import 'package:luma_sync_server/benchmark_reports.dart';
import 'package:luma_sync_server/chat_store.dart';
import 'package:luma_sync_server/family_store.dart';
import 'package:luma_sync_server/mail.dart';
import 'package:luma_sync_server/recipe_store.dart';
import 'package:luma_sync_server/subway_store.dart';
import 'package:luma_sync_server/tool_benchmarks.dart';
import 'package:shelf/shelf.dart' show Request;
import 'package:test/test.dart';

import 'benchmark_repair_test.dart' show RepairAccounts, RepairRenderer;

const _look = SceneLook(jpeg: 'AAAA', controls: [
  {'n': 1, 'type': 'button', 'label': 'Say "A wins"'},
]);

JudgeEntry _entry(String kind, int i) => (id: '${kind}_m$i', model: 'Model $i');
List<JudgeMatch> _matches(int count) => [
      for (var i = 0; i < count; i++)
        (kind: 'pagoda', left: _entry('pagoda', i * 2), right: _entry('pagoda', i * 2 + 1)),
    ];

Map<String, Object?> _call(String name, Object args) => {
      'tool_calls': [
        {'index': 0, 'id': 'call_$name', 'function': {'name': name, 'arguments': jsonEncode(args)}},
      ],
    };
Map<String, Object?> _looks(Iterable<int> matches) => _call('look', {
      'looks': [
        for (final m in matches)
          for (final e in ['A', 'B'])
            {'match': m, 'entry': e, 'steps': [{'do': 'orbit', 'right': 90}, {'do': 'click', 'control': 1}]},
      ],
    });
Map<String, Object?> _votes(Iterable<int> matches, {String winner = 'A'}) => _call('submit_votes', {
      'votes': [
        for (final m in matches)
          {'match': m, 'winner': winner, 'reason': 'Reason $m', 'a_notes': 'crisp', 'b_notes': 'flat', 'confidence': 'high'},
      ],
    });

String _sse(Map<String, Object?> delta) => 'data: ${jsonEncode({
          'choices': [{'delta': delta, 'finish_reason': 'stop'}],
          'usage': {'prompt_tokens': 1000, 'completion_tokens': 100, 'total_tokens': 1100, 'cost': 0.01},
        })}\n\ndata: [DONE]\n\n';

/// A conversation with a scripted model: each reply is a delta or an error.
({JudgeConversation talk, List<(JudgeMatch, JudgeVerdict)> votes, List<String> looked}) _talk(
    List<JudgeMatch> matches, List<Object Function(List<Map<String, dynamic>>)> replies, {int maxPictures = kJudgeMaxPictures, void Function(Duration)? onWait, bool Function()? stopped}) {
  final votes = <(JudgeMatch, JudgeVerdict)>[];
  final looked = <String>[];
  var at = 0;
  return (
    votes: votes,
    looked: looked,
    talk: JudgeConversation(
      matches: matches,
      views: {for (final m in matches) ...{m.left.id: _look, m.right.id: _look}},
      briefs: {'pagoda': (label: 'Pagoda', prompt: 'Build a pagoda. ' * 400)},
      maxPictures: maxPictures,
      wait: (d) async => onWait?.call(d),
      stopped: stopped ?? () => false,
      onVote: (m, v) async => votes.add((m, v)),
      look: (m, e, steps) async {
        looked.add('${e.id}:${steps.length}');
        return _look;
      },
      ask: (messages, tools, turn) async {
        final reply = replies[at++](messages);
        if (reply is! Map<String, Object?>) throw reply;
        const LineSplitter().convert(_sse(reply)).forEach(turn.addLine);
      },
    ),
  );
}

List<Map> _parts(Map<String, dynamic> message) => (message['content'] as List).cast<Map>();
int _pictures(List<Map<String, dynamic>> messages) => [
      for (final m in messages)
        if (m['content'] is List) ..._parts(m).where((p) => p['type'] == 'image_url'),
    ].length;

void main() {
  group('picking matches', () {
    final entries = {
      'pagoda': [for (var i = 0; i < 6; i++) _entry('pagoda', i)],
      'engine': [for (var i = 0; i < 3; i++) _entry('engine', i)],
      'lonely': [_entry('lonely', 0)],
    };

    test('never repeats a pair, and stops when they run out', () {
      final done = {judgePairKey('engine_m0', 'engine_m1')};
      final all = pickJudgeMatches(entries: entries, count: 100, done: done, random: math.Random(1));
      final keys = [for (final m in all) judgePairKey(m.left.id, m.right.id)];
      expect(keys.toSet(), hasLength(keys.length));
      expect(keys, hasLength(15 + 2));
      expect(keys, isNot(contains(done.single)));
      for (final m in all) {
        expect(m.left.id, startsWith(m.kind));
        expect(m.right.id, startsWith(m.kind));
      }
    });

    test('starts with the entries judged least, on either side', () {
      final seen = {for (var i = 0; i < 4; i++) 'pagoda_m$i': 50};
      final sides = <String>{};
      for (var s = 0; s < 20; s++) {
        final m = pickJudgeMatches(entries: {'pagoda': entries['pagoda']!}, count: 1, seen: seen, random: math.Random(s)).single;
        expect({m.left.id, m.right.id}, {'pagoda_m4', 'pagoda_m5'});
        sides.add(m.left.id);
      }
      expect(sides, hasLength(2));
    });
  });

  test('a conversation holds 25 votes, fewer when the context is small', () {
    expect(judgeVotesPerCall(25, maxTokens: 64000), 25);
    expect(judgeVotesPerCall(25, contextTokens: 1000000, maxTokens: 64000), 25);
    expect(judgeVotesPerCall(40, contextTokens: 1000000, maxTokens: 64000), 25);
    expect(judgeVotesPerCall(25, contextTokens: 200000, maxTokens: 50000), inInclusiveRange(15, 24));
    expect(judgeVotesPerCall(25, contextTokens: 32000, maxTokens: 8000), 1);
  });

  group('a conversation', () {
    test('casts 25 votes in two requests, after a look at both sides', () async {
      late List<Map<String, dynamic>> second;
      final t = _talk(_matches(25), [
        (_) => _looks([for (var i = 1; i <= 25; i++) i]),
        (m) {
          second = [...m];
          return _votes([for (var i = 1; i <= 25; i++) i], winner: 'B');
        },
      ]);
      await t.talk.run();
      expect(t.talk.requests, 2);
      expect(t.votes, hasLength(25));
      expect(t.looked, hasLength(50));
      expect(t.votes[6].$1, _matches(25)[6]);
      final v = t.votes[6].$2;
      expect((v.outcome, v.reason, v.leftNotes, v.confidence, v.looks), ('right', 'Reason 7', 'crisp', 'high', 2));
      expect(_pictures(second), 100);
      final opening = jsonEncode(second[1]);
      expect(opening, isNot(contains('Model ')), reason: 'the judge is blind');
      expect(opening, isNot(contains('pagoda_m')));
      expect(opening.length, lessThan(40000), reason: 'a long brief is cut');
    });

    test('sends a vote without a look back once, then takes it', () async {
      final t = _talk(_matches(2), [
        (_) => _votes([1, 2]),
        (m) {
          expect(m[3]['content'], contains('Not counted yet: matches 1, 2'));
          return _votes([1, 2], winner: 'tie');
        },
      ]);
      await t.talk.run();
      expect([for (final v in t.votes) v.$2.outcome], ['tie', 'tie']);
    });

    test('asks again for votes that are missing or have no reason', () async {
      final t = _talk(_matches(3), [
        (_) => _looks([1, 2, 3]),
        (_) => _call('submit_votes', {
              'votes': [
                {'match': 1, 'winner': 'A', 'reason': 'Better light'},
                {'match': 2, 'winner': 'A', 'reason': ''},
                {'match': 9, 'winner': 'A', 'reason': 'What?'},
              ],
            }),
        (m) {
          expect(m.last['content'], contains('Still without a vote: matches 2, 3'));
          return {'content': 'Here: {"votes":[{"match":2,"winner":"Entry B","reason":"x"},{"match":3,"winner":"A","reason":"y"}]}'};
        },
      ]);
      await t.talk.run();
      expect([for (final v in t.votes) v.$2.outcome], ['left', 'right', 'left']);
    });

    test('has a limit on pictures, and still gets its votes', () async {
      final t = _talk(_matches(2), [
        (_) => _looks([1, 2]),
        (m) {
          expect(_pictures(m), 5);
          return _votes([1, 2]);
        },
        (_) => _votes([1, 2]),
      ], maxPictures: 5);
      await t.talk.run();
      expect(t.votes, hasLength(2));
    });

    test('retries an upstream failure and gives up on a silent model', () async {
      final t = _talk(_matches(1), [
        (_) => const ToolTurnRetry('HTTP 502'),
        for (var i = 0; i < 3; i++) (_) => {'content': 'Both look nice.'},
      ]);
      await t.talk.run();
      expect(t.votes, isEmpty);
      expect(t.talk.requests, 3);
    });

    test('sits out a long rate limit, longer each time', () async {
      const busy = ToolTurnRetry('HTTP 429', rateLimited: true, wait: Duration(seconds: 2));
      var waited = Duration.zero;
      final t = _talk(_matches(1), [
        for (var i = 0; i < 12; i++) (_) => busy,
        (_) => _looks([1]),
        (_) => _votes([1]),
      ], onWait: (d) => waited += d);
      await t.talk.run();
      expect(t.votes, hasLength(1));
      expect(t.talk.requests, 2);
      expect(waited.inMinutes, inInclusiveRange(20, 60));
    });

    test('gives up on a rate limit that never lifts or lasts until tomorrow', () async {
      Future<(Duration, String)> refused(ToolTurnRetry error) async {
        var waited = Duration.zero;
        final t = _talk(_matches(1), [for (var i = 0; i < 100; i++) (_) => error], onWait: (d) => waited += d);
        try {
          await t.talk.run();
        } on ToolModelRefused catch (e) {
          return (waited, e.message);
        }
        fail('It went on.');
      }

      final (long, why) = await refused(const ToolTurnRetry('HTTP 429', rateLimited: true, wait: Duration(seconds: 2)));
      expect(long, lessThanOrEqualTo(JudgeConversation.rateLimitPatience));
      expect(long.inMinutes, greaterThan(50));
      expect(why, contains('votes so far are kept'));
      expect((await refused(const ToolTurnRetry('HTTP 429', rateLimited: true))).$1, Duration.zero);
    });

    test('stopping ends a wait right away', () async {
      var steps = 0;
      final t = _talk(_matches(1), [
        (_) => const ToolTurnRetry('HTTP 429', rateLimited: true, wait: Duration(minutes: 5)),
      ], onWait: (_) => steps++, stopped: () => steps >= 3);
      await t.talk.run();
      expect(steps, 3);
    });

    test('says when the model can not take it, and how much it does take', () async {
      Future<JudgeTooBig> refused(String message) async {
        final t = _talk(_matches(25), [(_) => ToolModelRefused(message)]);
        try {
          await t.talk.run();
        } on JudgeTooBig catch (e) {
          return e;
        }
        fail('It went on.');
      }

      expect(judgeFewerVotes(25, await refused('HTTP 400: At most 8 image(s) may be provided in one request')), 2);
      expect(judgeFewerVotes(25, await refused('HTTP 400: too many images: 50, the limit is 20')), 5);
      expect(judgeFewerVotes(25, await refused('HTTP 413: Payload Too Large')), 12);
      expect(judgeFewerVotes(2, const JudgeTooBig('x', pictures: 1)), 1);
      final blind = _talk(_matches(1), [(_) => const ToolModelRefused('HTTP 404: No endpoints found that support image input')]);
      await expectLater(blind.talk.run(), throwsA(isA<ToolModelRefused>()));
    });
  });

  test('pictures reach the Responses API and count little for the length', () {
    final messages = [
      {
        'role': 'user',
        'content': [
          {'type': 'text', 'text': 'Match 1'},
          {'type': 'image_url', 'image_url': {'url': 'data:image/jpeg;base64,${'A' * 200000}'}},
        ],
      },
    ];
    expect(toolConversationChars(messages), lessThan(10000));
    final input = responsesRequestBody({'model': 'm', 'messages': messages})['input'] as List;
    final content = (input.single as Map)['content'] as List;
    expect(content.first, {'type': 'input_text', 'text': 'Match 1'});
    expect((content.last as Map)['type'], 'input_image');
    expect((content.last as Map)['image_url'], startsWith('data:image/jpeg'));
  });

  group('the dashboard', () {
    late Directory dir;
    late Api api;
    late HttpServer upstream;
    late AiBenchmarkStore scenes;
    late List<Object Function(Map<String, dynamic>)> replies;
    late List<Map<String, dynamic>> asked;
    late List<Map<String, dynamic>> looks;
    late bool cut;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('luma_judge');
      replies = [];
      asked = [];
      looks = [];
      cut = false;
      upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      upstream.listen((r) async {
        final body = jsonDecode(await utf8.decoder.bind(r).join()) as Map<String, dynamic>;
        Object answer;
        if (r.uri.path.endsWith('/look')) {
          looks.add(body);
          answer = {..._look.toJson(), if (cut) 'cut': true};
        } else {
          asked.add(body);
          answer = replies.removeAt(0)(body);
        }
        if (answer is int) {
          r.response.statusCode = answer;
          answer = {'error': {'message': 'At most 4 images per request'}};
        }
        r.response.write(answer is String ? answer : jsonEncode(answer));
        await r.response.close();
      });
      scenes = await AiBenchmarkStore.open(dir.path);
      for (var i = 0; i < 4; i++) {
        await scenes.saveUpload(kind: 'pagoda', id: 'pagoda_m$i', model: 'Model $i', vendor: '', description: '',
            bytes: utf8.encode('<!doctype html><html><body><canvas></canvas><script>const n=$i;document.querySelector("canvas").getContext("webgl")</script></body></html>'));
      }
      api = Api(
        RepairAccounts()..userIdByEmail[benchmarkRepairOwner] = 'owner',
        ServerConfig(
          port: 0, dataDir: dir.path, allowRegistration: true, maxBlobBytes: 1024 * 1024,
          tokenTtl: const Duration(days: 30), corsOrigin: '*', trustProxy: false,
          verificationTtl: const Duration(hours: 24), maxVerificationEmailsPerHour: 50,
          approvalMode: ApprovalMode.open, adminKey: 'test-admin-key', mistralApiKey: null, googleApiKey: null,
          openRouterApiKey: 'fake-test-key', itadApiKey: null, groceriesUrl: '', groceriesAdminKey: null,
          artificialAnalysisKey: null, repoPath: null, wikiDir: null, publicUrl: 'http://localhost', oauthProviders: const {},
        ),
        Mailer(MailConfig.fromEnvironment(const {})),
        await FamilyStore.open(dir.path), await ChatStore.open(dir.path), await AiUsageStore.open(dir.path),
        await SubwayStore.open(dir.path), await RecipeStore.open(dir.path), await AiModelCatalogStore.open(dir.path), scenes,
        previewRenders: RepairRenderer(dataDir: dir.path, rendererUrl: 'http://renderer.test'),
      );
    });
    tearDown(() async {
      await upstream.close(force: true);
      await dir.delete(recursive: true);
    });

    Future<Map<String, dynamic>> request(String method, String path, {Object? body}) async {
      final r = await api.handler(Request(method, Uri.parse('http://localhost/admin/benchmarks/judge$path'),
          headers: {'x-admin-key': 'test-admin-key', 'content-type': 'application/json', 'origin': 'http://localhost', 'host': 'localhost'},
          body: body == null ? null : jsonEncode(body)));
      return {...jsonDecode(await r.readAsString()) as Map<String, dynamic>, 'httpStatus': r.statusCode};
    }

    Future<Map<String, dynamic>> vote(Map<String, Object?> body) => HttpOverrides.runWithHttpOverrides(() async {
          final started = await request('POST', '/run', body: {'upstream': 'openrouter', 'model': 'demo/judge-1', 'effort': 'high', ...body});
          expect(started['httpStatus'], 200, reason: '$started');
          for (var i = 0; i < 500; i++) {
            final run = ((await request('GET', ''))['runs'] as List).first as Map<String, dynamic>;
            if (run['status'] != 'running') return run;
            await Future<void>.delayed(const Duration(milliseconds: 20));
          }
          fail('The run never ended.');
        }, _ToLocal(upstream.port));

    test('a walk that ran out of time is used, but not kept', () async {
      final kept = Directory('${dir.path}/benchmark_judge/views');
      int files() => kept.existsSync() ? kept.listSync().length : 0;
      cut = true;
      replies = [(_) => _sse(_looks([1])), (_) => _sse(_votes([1]))];
      expect((await vote({'votes': 1, 'kinds': ['pagoda']}))['votes'], 1);
      expect((looks.where((l) => l['steps'] == null).length, files()), (2, 0));
      cut = false;
      replies = [(_) => _sse(_looks([1])), (_) => _sse(_votes([1]))];
      expect((await vote({'votes': 1, 'kinds': ['pagoda']}))['votes'], 1);
      expect(files(), 2);
    });

    test('votes land in the arena and the reasons in the database', () async {
      replies = [(_) => _sse(_looks([1, 2, 3])), (_) => _sse(_votes([1, 2, 3]))];
      final run = await vote({'votes': 3, 'kinds': ['pagoda']});
      expect((run['status'], run['votes'], run['conversations'], run['requests']), ('done', 3, 1, 2), reason: '$run');
      expect((run['inputTokens'], run['costUsd']), (2000, 0.02));
      expect(asked.first['model'], 'demo/judge-1');
      expect(asked.first['reasoning'], {'effort': 'high'});
      expect((asked.last['messages'] as List).length, greaterThan(3), reason: 'the same conversation goes on');
      expect(api.benchmarkVotes.board('pagoda', 'someone')['total'], 3);
      expect(looks.where((l) => l['steps'] != null), hasLength(6));
      expect(looks.where((l) => l['steps'] == null).length, lessThanOrEqualTo(4), reason: 'one opening walk a scene');

      final all = await request('GET', '/votes?q=reason%202');
      expect(all['total'], 1);
      final kept = (all['votes'] as List).single as Map;
      expect((kept['reason'], kept['leftNotes'], kept['judge'], kept['counted']), ('Reason 2', 'crisp', 'demo/judge-1', 1));
      expect((await request('GET', '/votes?q=100%25'))['total'], 0);

      // The next run only gets what is left of the six pairs, from kept views.
      looks.clear();
      replies = [(_) => _sse(_looks([1, 2, 3])), (_) => _sse(_votes([1, 2, 3]))];
      final next = await vote({'votes': 25});
      expect(next['votes'], 3, reason: '$next');
      expect(next['note'], contains('Only 3 pairs were left'));
      expect(looks.where((l) => l['steps'] == null), isEmpty);

      expect((await request('POST', '/runs/${run['id']}/delete'))['ok'], isTrue);
      expect(api.benchmarkVotes.board('pagoda', 'someone')['total'], 3);
      expect((await request('GET', '/votes'))['total'], 3);
    });

    test('a broken scene gets one report, with what is wrong with it', () async {
      Map<String, Object?> broken(int from, int to, {String winner = 'A', Object a = false, Object b = false}) => _call('submit_votes', {
            'votes': [
              for (var m = from; m <= to; m++)
                {'match': m, 'winner': winner, 'reason': 'B shows nothing', 'a_notes': 'crisp',
                 'b_notes': 'Black screen, no rendering.', 'a_broken': a, 'b_broken': b, 'confidence': 'high'},
            ],
          });
      replies = [(_) => _sse(_looks([1])), (_) => _sse(broken(1, 1, a: true))];
      expect((await vote({'votes': 1, 'kinds': ['pagoda'], 'counted': false}))['votes'], 1);
      expect(api.benchmarkReports.pending, isEmpty, reason: 'an entry that wins from a working one works');

      replies = [(_) => _sse(_looks([1])), (_) => _sse(broken(1, 1, b: 'true'))];
      expect((await vote({'votes': 1, 'kinds': ['pagoda'], 'counted': false}))['votes'], 1);
      final report = api.benchmarkReports.pending.single;
      final kept = ((await request('GET', '/votes'))['votes'] as List).first as Map;
      expect(report.contestant, kept['rightId']);
      expect((report.kind, report.reason, report.note, report.model, report.email),
          ('pagoda', 'broken', 'Black screen, no rendering.', kept['rightModel'], 'AI judge demo/judge-1'));

      // Once dismissed, no judge brings the same scene up again.
      await api.benchmarkReports.decide(report.id, BenchmarkReportDecision.dismiss);
      replies = [(_) => _sse(_looks([1, 2, 3, 4])), (_) => _sse(broken(1, 4, a: true, b: true))];
      expect((await vote({'votes': 4, 'kinds': ['pagoda']}))['votes'], 4);
      final scenes = [for (final r in api.benchmarkReports.pending) r.contestant];
      expect(scenes, hasLength(3));
      expect(scenes.toSet(), hasLength(3));
      expect(scenes, isNot(contains(report.contestant)));
    });

    test('a model that takes few pictures gets fewer votes a conversation', () async {
      replies = [
        (_) => 400,
        for (var i = 0; i < 4; i++) ...[
          (_) => _sse(_looks([1])),
          (_) => _sse(_votes([1])),
        ],
      ];
      final run = await vote({'votes': 4, 'counted': false});
      expect((run['status'], run['votes'], run['perCall'], run['conversations']), ('done', 4, 1, 4), reason: '$run');
      expect(run['perCallNote'], contains('At most 4 images'));
      expect(api.benchmarkVotes.board('pagoda', 'someone')['total'], 0);
    });

    test('refuses what can not work before any call', () async {
      Future<String> refusal(Map<String, Object?> body) async {
        final r = await request('POST', '/run', body: {'upstream': 'openrouter', 'model': 'demo/judge-1', 'votes': 5, ...body});
        expect(r['httpStatus'], isNot(200));
        return '${r['message'] ?? r['error']}';
      }

      expect(await refusal({'votes': 0}), contains('between 1 and'));
      expect(await refusal({'perCall': 26}), contains('1 to 25'));
      expect(await refusal({'upstream': 'google'}), contains('keys'));
      expect(await refusal({'kinds': ['engine']}), contains('two entries'));
      expect(await refusal({'model': 'demo/judge:batch'}), contains(':batch'));
      expect(asked, isEmpty);
    });
  });
}

/// Sends every request to the test's own server instead of the internet.
class _ToLocal extends HttpOverrides {
  _ToLocal(this.port);
  final int port;
  @override
  HttpClient createHttpClient(SecurityContext? context) => _LocalClient(super.createHttpClient(context), port);
}

class _LocalClient implements HttpClient {
  _LocalClient(this._real, this.port);
  final HttpClient _real;
  final int port;
  @override
  Future<HttpClientRequest> postUrl(Uri url) => _real.postUrl(Uri.parse('http://127.0.0.1:$port${url.path}'));
  @override
  void close({bool force = false}) => _real.close(force: force);
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
