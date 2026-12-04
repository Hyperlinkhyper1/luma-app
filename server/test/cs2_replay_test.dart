import 'dart:convert';
import 'dart:io';

import 'package:cs2_dataset/cs2_dataset.dart';
import 'package:luma_sync_server/cs2_heatmap.dart';
import 'package:luma_sync_server/cs2_replay.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

const _digest =
    '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

/// Stands in for the Go parser: records which file it was handed, checks the
/// replay really is on disk while it runs, then answers like the real one.
const _fakeParser = r'''
import 'dart:convert';
import 'dart:io';

void main(List<String> args) {
  final [record, mode, replay] = args;
  File(record).writeAsStringSync(replay);
  File('$record.body').writeAsBytesSync(File(replay).readAsBytesSync());
  if (mode == 'slow') sleep(const Duration(milliseconds: 800));
  if (!File(replay).existsSync()) exit(3);
  if (mode == 'fail') exit(1);
  stdout.write(jsonEncode({
    'map': 'de_mirage',
    'blocks': ['ab'],
    'digest': '%DIGEST%',
    'heat': [[100, 200, 2], [110, 210, 2], [-500, 900, 3], [5000, 5000, 3]],
    'moves': [[100, 200, 300, 200, 2]],
  }));
}
''';

void main() {
  late Directory temp;
  late File script;
  late File record;
  late Directory scratchRoot;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('cs2-replay-test-');
    script = File('${temp.path}/fake_parser.dart')
      ..writeAsStringSync(_fakeParser.replaceFirst('%DIGEST%', _digest));
    record = File('${temp.path}/record.txt');
    scratchRoot = Directory('${temp.path}/scratch');
  });

  tearDown(() => temp.deleteSync(recursive: true));

  Cs2ReplayImporter importer(String mode) => Cs2ReplayImporter(
        Platform.resolvedExecutable,
        arguments: [script.path, record.path, mode],
        scratchRoot: scratchRoot,
      );

  Request upload() => Request(
        'POST',
        Uri.parse('http://localhost/admin/databases/cs2/replay?name=m.dem'),
        headers: {'content-type': 'application/octet-stream'},
        body: utf8.encode('PBDEMS2\x00 not really a demo'),
      );

  void expectReplayGone() {
    final path = record.readAsStringSync();
    expect(path, startsWith(scratchRoot.path));
    expect(File(path).existsSync(), isFalse);
    expect(scratchRoot.listSync(), isEmpty);
  }

  test('deletes the replay before the extracted data is stored', () async {
    late bool replayExistedDuringAccept;
    late Cs2Heatmap heat;
    final response = await importer('ok').import(upload(), (match, digest, h) {
      replayExistedDuringAccept = File(record.readAsStringSync()).existsSync();
      heat = h;
      expect(match.map, 'de_mirage');
      expect(digest, _digest);
      return Response.ok('staged');
    });

    expect(response.statusCode, 200);
    expect(replayExistedDuringAccept, isFalse);
    expectReplayGone();
    expect(heat.samples, 4);
    expect(heat.replays, 1);
  });

  test('deletes the replay when the parser rejects it', () async {
    final response = await importer('fail')
        .import(upload(), (_, __, ___) => fail('should not accept'));

    expect(response.statusCode, 422);
    expectReplayGone();
  });

  test('deletes the replay when storing the result fails', () async {
    await expectLater(
      importer('ok').import(upload(), (_, __, ___) => throw StateError('disk')),
      throwsStateError,
    );
    expectReplayGone();
  });

  group('pieces', () {
    const id = '0123456789abcdef0123456789abcdef';
    final replay = utf8.encode('PBDEMS2\x00 a replay sent in three pieces');

    Cs2ReplayImporter chunked(
      String mode, {
      Duration resultWait = const Duration(seconds: 30),
      Duration idleTimeout = const Duration(minutes: 2),
    }) =>
        Cs2ReplayImporter(
          Platform.resolvedExecutable,
          arguments: [script.path, record.path, mode],
          scratchRoot: scratchRoot,
          resultWait: resultWait,
          idleTimeout: idleTimeout,
        );

    Request piece(int offset, List<int> body,
            {String upload = id, int? total}) =>
        Request(
          'POST',
          Uri.parse('http://localhost/admin/databases/cs2/replay').replace(
            queryParameters: {
              'name': 'match.dem',
              'upload': upload,
              'offset': '$offset',
              'total': '${total ?? replay.length}',
            },
          ),
          headers: {'content-type': 'application/octet-stream'},
          body: body,
        );

    Future<Response> sendAll(
      Cs2ReplayImporter importer,
      Cs2ReplayAccept accept,
    ) async {
      final cuts = [0, 10, 20, replay.length];
      late Response response;
      for (var i = 0; i < 3; i++) {
        response = await importer.import(
            piece(cuts[i], replay.sublist(cuts[i], cuts[i + 1])), accept);
        if (i < 2) {
          expect(response.statusCode, 202);
          expect(jsonDecode(await response.readAsString()),
              {'received': cuts[i + 1]});
        }
      }
      return response;
    }

    test('reassembles the replay, parses it and deletes it', () async {
      final response = await sendAll(chunked('ok'), (match, digest, heat) {
        expect(File(record.readAsStringSync()).existsSync(), isFalse);
        return Response.ok('staged');
      });

      expect(response.statusCode, 200);
      expect(await response.readAsString(), 'staged');
      expect(File('${record.path}.body').readAsBytesSync(), replay);
      expectReplayGone();
    });

    test('answers "processing" and hands over the result on a later ask',
        () async {
      final importer =
          chunked('slow', resultWait: const Duration(milliseconds: 50));
      final first = await sendAll(importer, (_, __, ___) => Response.ok('ok'));
      expect(first.statusCode, 202);
      expect(jsonDecode(await first.readAsString()), {'processing': true});

      Response response;
      do {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        response = await importer.import(
            piece(replay.length, const []), (_, __, ___) => Response.ok('ok'));
      } while (response.statusCode == 202);

      expect(response.statusCode, 200);
      expectReplayGone();
      final again = await importer.import(
          piece(replay.length, const []), (_, __, ___) => Response.ok('ok'));
      expect(again.statusCode, 409);
    });

    test('refuses a piece out of order and lets a new upload start', () async {
      final importer = chunked('ok');
      expect((await importer.import(piece(0, replay.sublist(0, 10)),
                  (_, __, ___) => fail('incomplete')))
              .statusCode,
          202);
      expect((await importer.import(
                  piece(0, replay.sublist(0, 10),
                      upload: 'ffffffffffffffffffffffffffffffff'),
                  (_, __, ___) => fail('busy')))
              .statusCode,
          429);
      expect((await importer.import(piece(20, replay.sublist(20)),
                  (_, __, ___) => fail('skipped a piece')))
              .statusCode,
          409);
      expect(scratchRoot.listSync(), hasLength(1));
    });

    test('deletes an upload that went idle', () async {
      final importer =
          chunked('ok', idleTimeout: const Duration(milliseconds: 50));
      await importer.import(
          piece(0, replay.sublist(0, 10)), (_, __, ___) => fail('incomplete'));
      expect(scratchRoot.listSync(), hasLength(1));

      await Future<void>.delayed(const Duration(milliseconds: 300));

      expect(scratchRoot.listSync(), isEmpty);
      expect((await importer.import(piece(10, replay.sublist(10, 20)),
                  (_, __, ___) => fail('expired')))
              .statusCode,
          409);
    });

    test('refuses a replay over the size limit', () async {
      final response = await chunked('ok').import(
          piece(0, replay, total: cs2MaxReplayBytes + 1),
          (_, __, ___) => fail('too large'));
      expect(response.statusCode, 413);
      expect(scratchRoot.existsSync() ? scratchRoot.listSync() : [], isEmpty);
    });
  });

  test('sweeps replays a crash left behind on startup', () {
    final stale = Directory('${scratchRoot.path}/replay-old')
      ..createSync(recursive: true);
    File('${stale.path}/replay').writeAsStringSync('left over');

    importer('ok');

    expect(scratchRoot.listSync(), isEmpty);
  });

  group('Cs2Heatmap', () {
    test('bins samples into cells per side', () {
      final heat = Cs2Heatmap.fromSamples([
        [10, 10, 2],
        [60, 63, 2],
        [10, 10, 3],
        [-1, -64, 3],
      ]);
      final cells = {
        for (final cell in heat.toJson()['cells'] as List)
          ((cell as List)[0], cell[1]): [cell[2], cell[3]],
      };
      expect(cells, {
        (0, 0): [2, 1],
        (-1, -1): [0, 1],
      });
      expect(heat.samples, 4);
    });

    test('joins moves into undirected cell paths per side', () {
      final heat = Cs2Heatmap.fromSamples(const [], [
        [10, 10, 100, 10, 2],
        [100, 10, 10, 10, 3],
        [10, 10, 20, 20, 2],
        [10, 10, 5000, 10, 2],
      ]);
      expect(heat.pathEntries.toList(), [(0, 0, 1, 0, 1, 1)]);
      expect(heat.moves, 2);

      final copy = Cs2Heatmap.fromJson(heat.toJson())..add(heat);
      expect(copy.pathEntries.toList(), [(0, 0, 1, 0, 2, 2)]);
      expect(Cs2Heatmap.fromSamples(const []).toJson().containsKey('paths'),
          isFalse);
      expect(
          () => Cs2Heatmap.fromSamples(const [], [
                [1, 2, 3, 4, 1]
              ]),
          throwsFormatException);
    });

    test('rejects malformed samples', () {
      for (final bad in [
        'nope',
        [
          [1, 2]
        ],
        [
          [1, 2, 1]
        ],
        [
          [1.5, 2, 2]
        ],
        [
          [100000, 0, 3]
        ],
      ]) {
        expect(() => Cs2Heatmap.fromSamples(bad), throwsFormatException,
            reason: '$bad');
      }
    });

    test('store accumulates replays per map and survives a restart',
        () async {
      final store = Cs2HeatmapStore(temp.path);
      await store.add(
          'de_mirage',
          Cs2Heatmap.fromSamples([
            [0, 0, 2],
          ]));
      await store.add(
          'de_mirage',
          Cs2Heatmap.fromSamples([
            [0, 0, 3],
            [640, 0, 2],
          ]));
      await store.add('de_nuke', Cs2Heatmap.fromSamples(const []));

      final reloaded = Cs2HeatmapStore(temp.path);
      expect(reloaded.samplesByMap, {'de_mirage': 3});
      final mirage = reloaded.describe('de_mirage');
      expect(mirage['replays'], 2);
      expect(mirage['name'], 'Mirage');
      expect(
          (mirage['cells'] as List).map((cell) => (cell as List).join(',')),
          unorderedEquals(['0,0,1,1', '10,0,1,0']));
    });
  });
}
