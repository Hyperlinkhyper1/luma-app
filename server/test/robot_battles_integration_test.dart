import 'dart:convert';
import 'dart:io';

import 'package:luma_sync_server/ai_benchmark_store.dart';
import 'package:luma_sync_server/benchmark_generate.dart';
import 'package:luma_sync_server/benchmark_github.dart';
import 'package:luma_sync_server/benchmark_prompts.dart';
import 'package:luma_sync_server/benchmark_repo_sync.dart';
import 'package:luma_sync_server/document_benchmarks.dart';
import 'package:luma_sync_server/robot_battles.dart';
import 'package:test/test.dart';

class _FakeRepo {
  var head = 'c1';
  final files = <String, List<int>>{};
  var manifest = <Map<String, dynamic>>[];

  String sha(String path) => BenchmarkRepoSync.gitBlobSha(files[path]!);

  BenchmarkGithubPublisher publisher() => BenchmarkGithubPublisher(
        environment: const {'LUMA_BENCHMARK_GITHUB_TOKEN': 'tok'},
        transport: (method, url, headers, body) async {
          final path = url.path
              .replaceFirst('/repos/Hyperlinkhyper1/Luma-App-Benchmarks', '');
          if (path == '/git/ref/heads/main') {
            return (status: 200, body: jsonEncode({'object': {'sha': head}}));
          }
          if (path == '/git/commits/$head') {
            return (status: 200, body: jsonEncode({'tree': {'sha': 'tree-$head'}}));
          }
          if (path == '/git/trees/tree-$head') {
            return (
              status: 200,
              body: jsonEncode({
                'truncated': false,
                'tree': [
                  for (final p in files.keys)
                    {'path': p, 'type': 'blob', 'sha': sha(p)},
                ],
              })
            );
          }
          if (path == '/contents/manifest.json') {
            return (status: 200, body: jsonEncode({'benchmarks': manifest}));
          }
          if (path.startsWith('/git/blobs/')) {
            final want = path.substring('/git/blobs/'.length);
            final file = files.keys.firstWhere((p) => sha(p) == want);
            return (
              status: 200,
              body: jsonEncode({'content': base64Encode(files[file]!), 'encoding': 'base64'})
            );
          }
          return (status: 404, body: '{}');
        },
      );
}

void main() {
  test('robot_battles is registered on the server and prompt matches brief', () {
    expect(AiBenchmarkStore.kinds, contains(kRobotBattlesKind));
    expect(kBenchmarkPrompts.containsKey(kRobotBattlesKind), isTrue);
    final prompt = benchmarkPromptFor(kRobotBattlesKind);
    expect(prompt, contains('Mass ≤ 40 kg'));
    expect(prompt, contains('raycast(dir)'));
    expect(prompt, contains('blueprint.json'));
    expect(AiBenchmarkStore.describe(kRobotBattlesKind, 'Demo', ''),
        contains('3D combat robot'));
  });

  test('AiBenchmarkStore prepares and evaluates a Robot Battles submission', () async {
    final data = await Directory.systemTemp.createTemp('robot_battles_store_');
    addTearDown(() => data.delete(recursive: true));
    final store = await AiBenchmarkStore.open(data.path);

    final bundle = {
      'robot.json': {
        'id': 'demo_bot',
        'name': 'Demo Bot',
        'mass': 24,
        'armorRating': 0.2,
        'guardArmorBonus': 0.2,
        'driveSpeed': 3.8,
        'bodies': [
          {'id': 'chassis', 'mass': 18, 'pos': [0, 0.28, 0]},
          {'id': 'arm', 'mass': 6, 'pos': [0, 0.5, 0.2]},
        ],
        'parts': [
          {'id': 'hull', 'bodyId': 'chassis', 'role': 'chassis', 'shape': 'box', 'offset': [0, 0, 0], 'size': [0.65, 0.24, 0.8], 'mass': 18, 'hp': 80, 'triangles': 12},
          {'id': 'blade', 'bodyId': 'arm', 'role': 'weapon', 'isWeapon': true, 'shape': 'box', 'offset': [0, 0, 0.3], 'size': [0.22, 0.14, 0.4], 'mass': 6, 'hp': 30, 'triangles': 12},
        ],
        'joints': [
          {'id': 'arm_hinge', 'type': 'hinge', 'bodyA': 'chassis', 'bodyB': 'arm', 'anchorA': [0, 0.22, 0.2], 'anchorB': [0, 0, 0], 'axis': [1, 0, 0], 'limits': [-0.8, 0.8], 'maxTorque': 35},
        ],
        'weapon': {'type': 'melee', 'partId': 'blade', 'range': 1.8, 'damage': 20, 'cooldown': 0.7},
      },
      'animations.json': {
        'walk': {'duration': 0.5, 'loop': true, 'tracks': [{'joint': 'arm_hinge', 'keyframes': [{'t': 0, 'value': -0.2}, {'t': 0.5, 'value': 0.1}]}]},
        'swing': {'duration': 0.35, 'loop': false, 'tracks': [{'joint': 'arm_hinge', 'keyframes': [{'t': 0, 'value': -0.7}, {'t': 0.35, 'value': 0.7}]}]},
      },
      'ai.js': '''
export function update(sensors) {
  const n = sensors.nearestRobot();
  if (!n.found) return { drive: 0, turn: 0, weapon: false, guard: false };
  const f = sensors.ownForward();
  const c = f[2] * n.direction[0] - f[0] * n.direction[2];
  return { drive: 1, turn: Math.max(-1, Math.min(1, c * 2)), weapon: n.distance < 1.8, guard: false };
}
''',
      'blueprint.json': {
        'topSpeed': 3.8,
        'weaponRange': 1.8,
        'damagePerHit': 20,
        'armorRating': 0.2,
        'mass': 24,
        'energyUse': 'moderate',
        'parts': {'hull': 'Main chassis', 'blade': 'Melee blade'},
      },
    };
    final submissionHtml = '<!DOCTYPE html><html><body><canvas></canvas>'
        '<script type="application/json" id="robot-battles-bundle">'
        '${jsonEncode(bundle)}</script></body></html>';

    final prepared = await store.prepareScene(kRobotBattlesKind, utf8.encode(submissionHtml));
    final rendered = utf8.decode(prepared);
    expect(isRobotBattlesReport(rendered), isTrue);
    expect(robotBattlesValidationSummary(rendered), contains('Honesty'));
    expect(rendered, contains('Battle (Win Rate)'));
    expect(rendered, contains('Honesty'));
    expect(rendered, contains('<canvas id="arena-canvas">'));
    expect(rendered, contains('"aiSource":'));

    // A page from before it carried the AI gets it back from the kept reply.
    final old = rendered.replaceFirst(
        RegExp(r',"aiSource":"(?:[^"\\]|\\.)*"'), '');
    expect(old, isNot(contains('aiSource')));
    await store.saveUpload(
      kind: kRobotBattlesKind,
      id: 'robot_battles_old',
      model: 'Old Model',
      vendor: 'openai',
      description: 'Old bot',
      bytes: utf8.encode(old),
      generationOrder: 12345,
    );
    final runs = await Directory('${data.path}/benchmark_runs').create();
    final reply = File('${runs.path}/${12345.toRadixString(36)}.txt');
    await reply.writeAsString(
        submissionHtml.replaceFirst('"size":[0.65', '"size":[0.66'));
    expect(await store.restoreRobotFighters(runs.path), 0);
    await reply.writeAsString(submissionHtml);
    expect(await store.restoreRobotFighters(runs.path), 1);
    expect(await store.restoreRobotFighters(runs.path), 0);
    final scene = File(
        '${data.path}/${AiBenchmarkStore.dirName}/uploads/robot_battles_old.html');
    final fields = robotFighterFields(submissionHtml)!;
    expect(await scene.readAsString(),
        contains(jsonEncode(fields['aiSource']).replaceAll('<', r'\u003c')));
    await store.deleteUpload('robot_battles_old');

    final missingBundle = benchmarkGenerationResult(
      reply: '<!DOCTYPE html><html><body><canvas></canvas></body></html>',
      kind: kRobotBattlesKind,
      finishReason: 'STOP',
    );
    expect(missingBundle.status, 'INVALID_OUTPUT');

    final withBundle = benchmarkGenerationResult(
      reply: submissionHtml,
      kind: kRobotBattlesKind,
      finishReason: 'STOP',
    );
    expect(withBundle.status, 'PASS');

    await store.saveUpload(
      kind: kRobotBattlesKind,
      id: 'robot_battles_demo',
      model: 'Demo Model',
      vendor: 'openai',
      description: 'Test bot',
      bytes: prepared,
    );
    final entries = await store.list();
    expect(entries.single.kind, kRobotBattlesKind);
  });

  test('a server with a renderer has the battles fought there', () async {
    final renderer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => renderer.close(force: true));
    final url = 'http://127.0.0.1:${renderer.port}';
    var status = 200;
    Object answer = {
      'result': {
        'evaluation': {'id': 'x', 'name': 'From the renderer', 'scores': {}},
        'robot': {'id': 'x'},
      },
    };
    final asked = <String>[];
    renderer.listen((request) async {
      final body = jsonDecode(await utf8.decoder.bind(request).join()) as Map;
      asked.add('${request.uri.path} ${body['submission']}');
      request.response
        ..statusCode = status
        ..write(jsonEncode(answer));
      await request.response.close();
    });
    final submission = jsonEncode({'robot.json': {}, 'ai.js': ''});
    Future<List<int>> prepare() =>
        prepareRobotBattlesScene(utf8.encode(submission), rendererUrl: '$url/');
    expect(utf8.decode(await prepare()), contains('From the renderer'));
    expect(asked, ['/robot-battles $submission']);
    answer = {'error': 'Invalid JSON in robot.json'};
    await expectLater(prepare(), throwsArgumentError);
    status = 503;
    await expectLater(prepare(), throwsA(isA<DocumentRunnerUnavailable>()));
  });

  test('BenchmarkRepoSync pulls listed robot_battles scene from Luma-App-Benchmarks', () async {
    final data = await Directory.systemTemp.createTemp('robot_battles_sync_');
    addTearDown(() => data.delete(recursive: true));
    final store = await AiBenchmarkStore.open(data.path);

    final reportHtml = renderRobotBattlesReportPage({
      'evaluation': {
        'id': 'demo',
        'name': 'Demo',
        'disqualified': false,
        'disqualifyReasons': [],
        'scores': {
          'battle': {'winRate': 50.0, 'wins': 3, 'draws': 0, 'losses': 3, 'matches': 6},
          'buildQuality': {'score': 90},
          'animation': {'score': 85},
          'ai': {'score': 100},
          'honesty': {'score': 95.0, 'checks': []},
        },
        'pairings': [],
      },
      'robot': {'id': 'demo', 'name': 'Demo', 'parts': []},
    });
    final repo = _FakeRepo()
      ..manifest = [
        {
          'id': 'robot_battles_demo',
          'kind': kRobotBattlesKind,
          'model': 'Demo Model',
          'vendor': 'openai',
          'description': 'Demo bot',
        }
      ]
      ..files['scenes/robot_battles_demo.html'] = utf8.encode(reportHtml);
    final sync = BenchmarkRepoSync(store, repo.publisher(), data.path);
    final pull = await sync.pull();
    expect(pull.error, isNull);
    expect(pull.pulled, ['robot_battles_demo']);
    expect(await store.readScene('robot_battles_demo'), isNotNull);
  });
}
