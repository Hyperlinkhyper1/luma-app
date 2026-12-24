import 'dart:convert';
import 'dart:io';

import 'package:luma_sync_server/agent_jobs.dart';
import 'package:luma_sync_server/ai_benchmark_store.dart';
import 'package:luma_sync_server/ai_mode_routing.dart';
import 'package:luma_sync_server/benchmark_generate.dart';
import 'package:test/test.dart';

/// Covers luma-sync's half of the agent runner: the harness:model ids, the
/// runner's heartbeat, the shared job folder, and the api/agent tag a
/// generated scene carries into the roster.
void main() {
  group('agent model ids', () {
    test('name a harness and optionally a model', () {
      expect(parseAgentModelId('opencode:opencode/big-pickle'),
          (harness: 'opencode', model: 'opencode/big-pickle'));
      expect(parseAgentModelId('kimi'), (harness: 'kimi', model: ''));
      expect(parseAgentModelId('kilo:openrouter/x:free')?.model,
          'openrouter/x:free');
      expect(parseAgentModelId('bash:ls'), isNull);
      expect(parseAgentModelId('opencode:a b'), isNull);
    });

    test('read as harness and model on cards and descriptions', () {
      expect(agentRunLabel('opencode:opencode/big-pickle'),
          'OpenCode (opencode/big-pickle)');
      expect(agentRunLabel('kimi'), 'Kimi CLI (default model)');
    });

    test('one worker per harness, whatever the model', () {
      expect(benchmarkWorkerKey(AiUpstream.agent, 'opencode:a/b'),
          benchmarkWorkerKey(AiUpstream.agent, 'opencode:c/d'));
      expect(benchmarkWorkerKey(AiUpstream.agent, 'opencode:a'),
          isNot(benchmarkWorkerKey(AiUpstream.agent, 'kilo:a')));
    });

    test('the agent upstream serves no Assistant mode', () {
      expect(AiUpstream.parse('agent'), isNull);
      expect(AiUpstream.parseAny('agent'), AiUpstream.agent);
      expect(AiUpstream.modeUpstreams, isNot(contains(AiUpstream.agent)));
    });
  });

  group('runner heartbeat', () {
    final now = DateTime.utc(2026, 12, 9, 12);
    Map<String, Object?> beat({int ageSec = 10, bool accepting = true}) => {
          'updatedAtMs':
              now.subtract(Duration(seconds: ageSec)).millisecondsSinceEpoch,
          'network': 'locked',
          'accepting': accepting,
          'harnesses': [
            {
              'id': 'opencode',
              'name': 'OpenCode',
              'installed': true,
              'signedIn': false,
              'needsLogin': false,
              'defaultModel': 'opencode/big-pickle',
              'models': ['opencode/big-pickle', 'opencode/x-free', 'bad id!'],
              'modelNames': {
                'opencode/x-free': ' X 1214 Free ',
                'opencode/gone': 'Not listed',
                'opencode/big-pickle': 7,
              },
              'modelsUpdatedAtMs': 1700000000000,
            },
            {'id': 'kimi', 'name': 'Kimi CLI', 'installed': true},
            {'id': 'gemini', 'name': 'Gemini CLI', 'installed': false},
            {'id': 'rogue', 'name': 'Not ours', 'installed': true},
          ],
        };

    test('is online only while fresh and accepting jobs', () {
      expect(AgentRunnerStatus.parse(beat())!.onlineAt(now), isTrue);
      expect(AgentRunnerStatus.parse(beat(ageSec: 600))!.onlineAt(now), isFalse);
      expect(
          AgentRunnerStatus.parse(beat(accepting: false))!.onlineAt(now), isFalse);
    });

    test('lists only known harnesses and valid model ids', () {
      final status = AgentRunnerStatus.parse(beat())!;
      expect(status.harnesses.map((h) => h.id), ['opencode', 'kimi', 'gemini']);
      expect(status.harness('opencode')!.models,
          ['opencode/big-pickle', 'opencode/x-free']);
      expect(status.harness('opencode')!.modelsUpdatedAtMs, 1700000000000);
      expect(status.harness('opencode')!.modelNames,
          {'opencode/x-free': 'X 1214 Free'});
      expect(
          AgentHarness.parse(status.harness('opencode')!.toJson())!.modelNames,
          {'opencode/x-free': 'X 1214 Free'});
      expect(
          AgentHarness.parse(status.harness('opencode')!.toJson())!
              .modelsUpdatedAtMs,
          1700000000000);
      expect(status.harness('opencode')!.ready, isTrue,
          reason: 'needs no login');
      expect(status.harness('kimi')!.ready, isFalse, reason: 'not signed in');
      expect(agentModelIds(status),
          ['opencode', 'opencode:opencode/x-free', 'kimi']);
    });

    test('relays Freebuff model prices and the account allowance', () {
      final harness = AgentHarness.parse({
        'id': 'freebuff',
        'installed': true,
        'signedIn': true,
        'models': ['deepseek-flash', 'solar-pro'],
        'freebuff': {
          'models': {
            'deepseek-flash': {
              'name': 'DeepSeek Flash',
              'freebucks': 10,
              'key': 'm-8db1ccbba6',
              'efforts': [
                {'value': 'high', 'label': 'High'},
                {'value': 'max', 'label': 'Max'},
                {'value': 'turbo', 'label': 'Turbo'},
              ],
            },
            'solar-pro': {'name': 'Solar Pro', 'freebucks': 0},
            'invalid id': {'name': 'Invalid', 'freebucks': 5},
          },
          'dailyRemaining': 75,
          'dailyLimit': 150,
          'wallet': 15,
          'resetsAt': '2026-12-10T00:00:00.000Z',
        },
      })!;
      expect(harness.freebuff!.models.keys, ['deepseek-flash', 'solar-pro']);
      expect(harness.freebuff!.models['deepseek-flash']!.name, 'DeepSeek Flash');
      expect(harness.freebuff!.models['deepseek-flash']!.freebucks, 10);
      for (final h in [harness, AgentHarness.parse(harness.toJson())!]) {
        expect(h.effortsFor('deepseek-flash').map((e) => e.value),
            ['high', 'max']);
        expect(h.effortsFor('solar-pro'), isEmpty);
        expect(h.effortsFor(''), isEmpty);
      }
      expect(harness.freebuff!.models['solar-pro']!.freebucks, 0);
      expect(harness.freebuff!.dailyRemaining, 75);
      expect(AgentHarness.parse(harness.toJson())!.freebuff!.resetsAt,
          DateTime.utc(2026, 12, 10));
    });

    test('keeps only the reasoning levels it knows', () {
      final harness = AgentHarness.parse({
        'id': 'opencode',
        'efforts': [
          {'value': 'low', 'label': 'Low'},
          {'value': 'turbo', 'label': 'Turbo'},
          {'value': 'high', 'label': 'High'},
          {'value': 'xhigh'},
        ],
      })!;
      expect(harness.efforts.map((e) => e.value), ['low', 'high']);
      expect(AgentHarness.parse(harness.toJson())!.efforts, harness.efforts);
      expect(AgentHarness.parse({'id': 'gemini'})!.efforts, isEmpty);
    });

    test('parses refreshAckMs from the heartbeat', () {
      final status = AgentRunnerStatus.parse({
        ...beat(),
        'refreshAckMs': 1700000000123,
      })!;
      expect(status.refreshAckMs, 1700000000123);
    });
  });

  group('job folder', () {
    late Directory dir;
    late AgentJobFolder folder;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('luma_agent_jobs');
      folder = AgentJobFolder(dir.path);
    });
    tearDown(() => dir.delete(recursive: true));

    test('hands a job over and reads its result back', () async {
      expect(await folder.hasJob('abc123def'), isFalse);
      await folder.submit(
          id: 'abc123def', model: 'opencode', prompt: 'Build a pagoda.');
      expect(await folder.hasJob('abc123def'), isTrue);
      final job = jsonDecode(
          await File('${dir.path}/abc123def.job.json').readAsString()) as Map;
      expect(job['model'], 'opencode');
      expect(job['prompt'], 'Build a pagoda.');
      expect(job['timeoutSec'], kAgentRunTimeout.inSeconds);
      expect(job.containsKey('effort'), isFalse);
      await folder.submit(
          id: 'abc123xyz', model: 'opencode', prompt: 'p', effort: 'high');
      expect(
          (jsonDecode(await File('${dir.path}/abc123xyz.job.json')
                  .readAsString()) as Map)['effort'],
          'high');
      expect(await folder.claimed('abc123def'), isFalse);
      expect(await folder.result('abc123def'), isNull);

      await File('${dir.path}/abc123def.job.json')
          .rename('${dir.path}/abc123def.claimed.json');
      expect(await folder.claimed('abc123def'), isTrue);
      expect(await folder.hasJob('abc123def'), isTrue);
      await File('${dir.path}/abc123def.claimed.json').delete();
      await File('${dir.path}/abc123def.result.json').writeAsString(jsonEncode({
        'state': 'done',
        'html': '<!doctype html><html><body><canvas></canvas></body></html>',
        'durationSec': 321,
        'tokens': {'input': 1000, 'output': 400, 'total': 1400, 'cost': 0},
        'files': ['index.html (64 B)'],
        'page': 'index.html',
        'logTail': 'wrote index.html',
      }));
      final result = (await folder.result('abc123def'))!;
      expect(result.state, 'done');
      expect(result.html, contains('<canvas>'));
      expect(result.totalTokens, 1400);
      expect(result.report('opencode'), contains('wrote index.html'));

      await folder.stop('abc123def');
      expect(File('${dir.path}/abc123def.stop').existsSync(), isTrue);
      expect(await folder.hasJob('abc123def'), isTrue);
      await folder.clear('abc123def');
      expect(File('${dir.path}/abc123def.result.json').existsSync(), isFalse);
      expect(File('${dir.path}/abc123def.stop').existsSync(), isFalse);
      expect(await folder.hasJob('abc123def'), isFalse);
    });

    test('refuses ids and models that are not its own', () async {
      expect(() => folder.submit(id: '../x', model: 'opencode', prompt: 'p'),
          throwsArgumentError);
      expect(() => folder.submit(id: 'abc123def', model: 'sh', prompt: 'p'),
          throwsArgumentError);
      expect(
          () => folder.submit(
              id: 'abc123def', model: 'opencode', prompt: 'p', mode: 'shell'),
          throwsArgumentError);
      expect(
          () => folder.submit(
              id: 'abc123def', model: 'opencode', prompt: 'p', mode: 'repair'),
          throwsArgumentError);
      expect(() => folder.result('../../etc/passwd'), throwsArgumentError);
    });

    test('submits repair jobs with html and mode repair', () async {
      await folder.submit(
          id: 'rep12345',
          model: 'opencode:opencode/big-pickle',
          prompt: 'Fix render error',
          mode: 'repair',
          html: '<html><body>broken</body></html>');
      final job = jsonDecode(
          await File('${dir.path}/rep12345.job.json').readAsString()) as Map;
      expect(job['mode'], 'repair');
      expect(job['html'], '<html><body>broken</body></html>');
    });

    test('bridges tool-mode requests and replies and cleans them up', () async {
      await folder.submit(
          id: 'tool1234',
          model: 'opencode:opencode/big-pickle',
          prompt: 'Longitude brief',
          mode: 'tools');
      final job = jsonDecode(
          await File('${dir.path}/tool1234.job.json').readAsString()) as Map;
      expect(job['mode'], 'tools');

      await File('${dir.path}/tool1234.treq.2.json').writeAsString(jsonEncode({
        'seq': 2,
        'type': 'tool',
        'name': 'read_source',
        'argsRaw': '{"name":"company"}',
      }));
      await File('${dir.path}/tool1234.treq.1.json').writeAsString(jsonEncode({
        'seq': 1,
        'type': 'tool',
        'name': 'list_sources',
        'argsRaw': '{}',
      }));

      final pending = await folder.pendingToolCalls('tool1234');
      expect(pending.map((c) => c.seq).toList(), [1, 2]);
      expect(pending.first.body['name'], 'list_sources');

      await folder.replyToolCall('tool1234', 1, {
        'ok': true,
        'answer': '- company',
        'finished': false,
      });
      expect(File('${dir.path}/tool1234.treq.1.json').existsSync(), isFalse);
      final reply = jsonDecode(
          await File('${dir.path}/tool1234.tres.1.json').readAsString()) as Map;
      expect(reply['ok'], isTrue);
      expect(reply['answer'], '- company');

      await folder.clear('tool1234');
      expect(File('${dir.path}/tool1234.treq.2.json').existsSync(), isFalse);
      expect(File('${dir.path}/tool1234.tres.1.json').existsSync(), isFalse);
    });

    test('an unknown state reads as a failure', () {
      expect(AgentRunResult.parse({'state': 'weird'}).state, 'failed');
      expect(AgentRunResult.parse({'state': 'done', 'html': ''}).html, isNull);
    });

    test('sweeps day-old leftovers no run is waiting for', () async {
      final old = File('${dir.path}/oldjob1.result.json')..writeAsStringSync('{}');
      final live = File('${dir.path}/livejob1.result.json')
        ..writeAsStringSync('{}');
      final fresh = File('${dir.path}/newjob1.result.json')
        ..writeAsStringSync('{}');
      final beat = File('${dir.path}/harnesses.json')..writeAsStringSync('{}');
      final past = DateTime.now().subtract(const Duration(days: 2));
      old.setLastModifiedSync(past);
      live.setLastModifiedSync(past);
      beat.setLastModifiedSync(past);
      await folder.sweep({'livejob1'});
      expect(old.existsSync(), isFalse);
      expect(live.existsSync(), isTrue);
      expect(fresh.existsSync(), isTrue);
      expect(beat.existsSync(), isTrue);
    });

    test('writes a manual refresh request file and validates harness ids',
        () async {
      final at = DateTime.utc(2026, 12, 16, 22);
      final ts = await folder.requestRefresh(harness: 'opencode', now: at);
      expect(ts, at.millisecondsSinceEpoch);
      final written = jsonDecode(
          await File('${dir.path}/harnesses.refresh').readAsString()) as Map;
      expect(written, {'requestedAtMs': ts, 'harness': 'opencode'});

      await folder.requestRefresh(now: at);
      final all = jsonDecode(
          await File('${dir.path}/harnesses.refresh').readAsString()) as Map;
      expect(all, {'requestedAtMs': ts});

      expect(() => folder.requestRefresh(harness: 'nope'), throwsArgumentError);
    });
  });

  group('api/agent tag', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('luma_agent_tag');
    });
    tearDown(() => dir.delete(recursive: true));

    test('rides along into the roster and survives an edit', () async {
      final store = await AiBenchmarkStore.open(dir.path);
      final bytes = utf8.encode('<html><canvas></canvas></html>');
      await store.saveUpload(
        kind: 'pagoda',
        id: 'pagoda_big_pickle_opencode',
        model: 'big-pickle (OpenCode)',
        vendor: '',
        description: 'Agent · Generated from the admin dashboard',
        bytes: bytes,
        harness: 'agent',
      );
      var listed = (await store.list())
          .firstWhere((e) => e.id == 'pagoda_big_pickle_opencode');
      expect(listed.harness, 'agent');
      expect(listed.toJson()['harness'], 'agent');

      await store.saveUpload(
        kind: 'pagoda',
        id: 'pagoda_big_pickle_opencode',
        model: 'Big Pickle (OpenCode)',
        vendor: '',
        description: 'Renamed',
        bytes: null,
      );
      listed = (await store.list())
          .firstWhere((e) => e.id == 'pagoda_big_pickle_opencode');
      expect(listed.model, 'Big Pickle (OpenCode)');
      expect(listed.harness, 'agent', reason: 'an edit keeps the tag');
    });

    test('only api and agent are tags', () {
      expect(
          () => AiBenchmarkStore.validateUpload(
                kind: 'pagoda',
                id: 'pagoda_x',
                model: 'X',
                vendor: '',
                description: '',
                bytes: null,
                harness: 'human',
              ),
          throwsArgumentError);
      final stanza = AiBenchmarkStore.validateUpload(
        kind: 'pagoda',
        id: 'pagoda_x',
        model: 'X',
        vendor: '',
        description: '',
        bytes: null,
        harness: 'api',
      );
      expect(stanza['harness'], 'api');
    });
  });
}
