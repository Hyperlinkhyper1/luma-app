import 'dart:convert';
import 'dart:io';

import 'package:luma_sync_server/ai_benchmark_store.dart';
import 'package:luma_sync_server/ai_mode_routing.dart';
import 'package:luma_sync_server/api.dart';
import 'package:luma_sync_server/asset_models.dart';
import 'package:luma_sync_server/benchmark_generate.dart';
import 'package:test/test.dart';

/// "Add models": the descriptions it takes, the Blender hand-over and what
/// the store keeps.
void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('luma_asset_models_test');
  });
  tearDown(() => dir.delete(recursive: true));

  test('batch mode makes one model per non-blank line', () {
    const text = 'a red dragon\r\n\n  a lighthouse  \n';
    expect(assetIdeas(text, batch: true), ['a red dragon', 'a lighthouse']);
    expect(assetIdeas(text, batch: false), hasLength(1));
    expect(assetIdeas(' \n ', batch: true), isEmpty);
    expect(assetIdeas('  ', batch: false), isEmpty);
  });

  test('names and descriptions fit the roster', () {
    final idea = 'an enormous steam locomotive ${'with brass pipes ' * 40}';
    expect(assetName('a red dragon'), 'A red dragon');
    expect(assetName(idea).length, lessThanOrEqualTo(80));
    expect(assetDescription(idea, 'vendor/model').length,
        lessThanOrEqualTo(300));
    expect(assetDescription(idea, 'vendor/model'), endsWith('vendor/model'));
  });

  test('a Blender reply has to carry its script', () {
    const script = 'import bpy\nif 1 < 2:\n    bpy.ops.mesh.primitive_cube_add()';
    const good = '<!DOCTYPE html><html><body>'
        '<script type="text/x-blender-python">\n$script\n</script>'
        '</body></html>';
    expect(blenderScriptFrom(good), script);
    BenchmarkGenerationResult check(String reply) => benchmarkGenerationResult(
        reply: reply, kind: kAssetBlender, finishReason: 'stop');
    expect(check(good).status, 'PASS');
    expect(check('<!DOCTYPE html><html><body>no</body></html>').status,
        'INVALID_OUTPUT');
  });

  test('only the cathedral asks for its lights and cameras', () {
    expect(blenderJobScript(kAssetBlender, 'import bpy'), 'import bpy');
    expect(blenderJobScript('cathedral', 'import bpy').trimRight(),
        'import bpy\n\n$kBlenderSceneMarker');
    expect(File('blender_runner/build_model.py').readAsStringSync(),
        contains('SCENE_MARKER = "$kBlenderSceneMarker"'));
  });

  test('a queued run keeps its description over a restart', () {
    final job = BenchmarkGenJob(
      id: 'run1',
      kind: kAssetBlender,
      sceneId: 'asset_blender_dragon',
      name: 'Dragon',
      vendor: '',
      route: const AiModeRoute(AiUpstream.openrouter, 'demo/model'),
      prompt: 'p',
      maxTokens: 1000,
      startedAtMs: 1,
    )
      ..idea = 'a dragon'
      ..buildFixes = 1;
    final restored =
        BenchmarkGenJob.fromState(jsonDecode(jsonEncode(job.toState())))!;
    expect(restored.idea, 'a dragon');
    expect(restored.buildFixes, 1);
  });

  group('BlenderJobFolder', () {
    const poll = Duration(milliseconds: 10);

    /// Stands in for the runner: takes the job and answers with [files].
    Future<String> answer(Map<String, List<int>> files) async {
      final job = File('${dir.path}/run1.job.py');
      while (!await job.exists()) {
        await Future<void>.delayed(poll);
      }
      final script = await job.readAsString();
      await job.delete();
      for (final e in files.entries) {
        await File('${dir.path}/${e.key}.part').writeAsBytes(e.value);
        await File('${dir.path}/${e.key}.part').rename('${dir.path}/${e.key}');
      }
      return script;
    }

    Future<List<int>?> build({bool Function()? stopped}) =>
        BlenderJobFolder(dir.path).build('run1', 'import bpy',
            stopped: stopped ?? () => false, poll: poll);

    test('hands the script over and the model back', () async {
      final got = answer({'run1.glb': utf8.encode('glTF')});
      expect(await build(), utf8.encode('glTF'));
      expect(await got, 'import bpy');
      expect(await dir.list().isEmpty, isTrue);
    });

    test('reports what Blender said about a broken script', () async {
      final got = answer({'run1.error.txt': utf8.encode('NameError: x')});
      await expectLater(
          build(),
          throwsA(isA<BlenderBuildException>()
              .having((e) => e.message, 'message', 'NameError: x')
              .having((e) => e.scriptFault, 'scriptFault', isTrue)));
      await got;
    });

    test('withdraws the script when the run is stopped', () async {
      expect(await build(stopped: () => true), isNull);
      expect(await dir.list().isEmpty, isTrue);
    });

    test('is online only while the heartbeat is fresh', () async {
      final folder = BlenderJobFolder(dir.path);
      expect(await folder.online(), isFalse);
      final at = DateTime(2026, 12, 10);
      await File('${dir.path}/status.json')
          .writeAsString('{"updatedAtMs":${at.millisecondsSinceEpoch}}');
      expect(await folder.online(now: at.add(const Duration(seconds: 20))),
          isTrue);
      expect(await folder.online(now: at.add(const Duration(minutes: 5))),
          isFalse);
    });
  });

  test('a model is stored as its own file type, listed and deleted', () async {
    final store = await AiBenchmarkStore.open(dir.path);
    const id = 'asset_blender_dragon';
    await store.saveUpload(
      kind: kAssetBlender,
      id: id,
      model: 'Dragon',
      vendor: '',
      description: 'a dragon · demo/model',
      bytes: [...utf8.encode('glTF'), ...List.filled(16, 0)],
    );
    final entry = (await store.list()).single;
    expect(entry.kind, kAssetBlender);
    expect(entry.description, 'a dragon · demo/model');
    expect(await File('${dir.path}/ai_benchmarks/uploads/$id.glb').exists(),
        isTrue);
    expect(await store.deleteUpload('asset_blender_nothing'), isFalse);
    expect(await store.deleteUpload(id), isTrue);
    expect(await store.list(), isEmpty);
    expect(
        () => store.saveUpload(
            kind: kAssetThreejs,
            id: 'asset_threejs_x',
            model: 'X',
            vendor: '',
            description: '',
            bytes: utf8.encode('<html>text only</html>')),
        throwsArgumentError);
  });
}
