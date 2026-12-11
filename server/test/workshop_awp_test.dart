import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:luma_sync_server/ai_benchmark_store.dart';
import 'package:luma_sync_server/preview_render.dart';
import 'package:luma_sync_server/weapon_skin_scene.dart';
import 'package:luma_sync_server/workshop_awp.dart';
import 'package:test/test.dart';

/// A stored (uncompressed) zip holding [members].
Uint8List _zip(Map<String, List<int>> members) {
  final out = BytesBuilder();
  final central = BytesBuilder();
  void u16(BytesBuilder b, int v) =>
      b.add((ByteData(2)..setUint16(0, v, Endian.little)).buffer.asUint8List());
  void u32(BytesBuilder b, int v) =>
      b.add((ByteData(4)..setUint32(0, v, Endian.little)).buffer.asUint8List());
  members.forEach((name, data) {
    final offset = out.length;
    final nameBytes = ascii.encode(name);
    u32(out, 0x04034b50);
    for (final v in [20, 0, 0, 0, 0]) {
      u16(out, v);
    }
    u32(out, 0);
    u32(out, data.length);
    u32(out, data.length);
    u16(out, nameBytes.length);
    u16(out, 0);
    out
      ..add(nameBytes)
      ..add(data);
    u32(central, 0x02014b50);
    for (final v in [20, 20, 0, 0, 0, 0]) {
      u16(central, v);
    }
    u32(central, 0);
    u32(central, data.length);
    u32(central, data.length);
    for (final v in [nameBytes.length, 0, 0, 0, 0]) {
      u16(central, v);
    }
    u32(central, 0);
    u32(central, offset);
    central.add(nameBytes);
  });
  final centralOffset = out.length;
  final centralBytes = central.takeBytes();
  out.add(centralBytes);
  u32(out, 0x06054b50);
  for (final v in [0, 0, members.length, members.length]) {
    u16(out, v);
  }
  u32(out, centralBytes.length);
  u32(out, centralOffset);
  u16(out, 0);
  return out.takeBytes();
}

class _FakeAwp extends WorkshopAwp {
  _FakeAwp(this._bytes) : super('unused');
  final List<int>? _bytes;
  @override
  Future<List<int>> gzipped() async =>
      _bytes ?? (throw const SocketException('offline'));
}

const _slot =
    '<script type="application/octet-stream" id="workshop-awp-gzip"></script>';

void main() {
  test('only the verified Workshop AWP is taken from the archive', () {
    expect(() => extractWorkshopAwp(Uint8List.fromList([1, 2, 3])),
        throwsFormatException);
    expect(
        () => extractWorkshopAwp(_zip({
              'readme.txt': utf8.encode('hello'),
              WorkshopAwp.memberName: utf8.encode('v 0 0 0\n'),
            })),
        throwsFormatException);
  });

  test('a failed download is retried on the next render', () async {
    final dir = await Directory.systemTemp.createTemp('luma_awp_test_');
    addTearDown(() => dir.delete(recursive: true));
    var calls = 0;
    final awp = WorkshopAwp(dir.path, download: () async {
      calls++;
      return _zip({WorkshopAwp.memberName: utf8.encode('tampered')});
    });
    await expectLater(awp.gzipped(), throwsFormatException);
    await expectLater(awp.gzipped(), throwsFormatException);
    expect(calls, 2);
    expect(dir.listSync(), isEmpty);
  });

  test('embedding fills the viewer slot and leaves legacy pages alone', () {
    final page = utf8.encode('<html>$_slot</html>');
    final filled = utf8.decode(embedWorkshopAwp(page, [1, 2, 3]));
    expect(filled, contains('id="workshop-awp-gzip">AQID</script>'));
    final legacy = utf8.encode('<html><canvas></canvas></html>');
    expect(embedWorkshopAwp(legacy, [1, 2, 3]), legacy);
  });

  group('banner renders of a Weapon Skin', () {
    late Directory dir;
    late HttpServer renderer;
    const id = 'weapon_skin_banner';

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('luma_awp_banner_test_');
      renderer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final seed = Directory('benchmarks').absolute.path;
      final store = await AiBenchmarkStore.open(dir.path, seedDir: seed);
      final bytes = await store.prepareScene(
          'weapon_skin',
          utf8.encode('<script type="application/json" id="weapon-skin">'
              '{"name":"Demo","materials":{"stock":{"color":"#101010"}}}'
              '</script>'));
      await store.saveUpload(
          kind: 'weapon_skin',
          id: id,
          model: 'Demo',
          vendor: 'google',
          description: '',
          bytes: bytes);
    });
    tearDown(() async {
      await renderer.close(force: true);
      await dir.delete(recursive: true);
    });

    Future<String> sentScene(WorkshopAwp awp) async {
      final received = Completer<String>();
      renderer.listen((request) async {
        final body = jsonDecode(await utf8.decoder.bind(request).join());
        received.complete(utf8.decode(base64Decode(body['scene'] as String)));
        request.response.statusCode = HttpStatus.internalServerError;
        await request.response.close();
      });
      final service = PreviewRenderService(
          dataDir: dir.path,
          seedDir: Directory('benchmarks').absolute.path,
          rendererUrl: 'http://127.0.0.1:${renderer.port}',
          environment: const {},
          workshopMesh: (_) => awp);
      expect(
          await service.start(PreviewRenderMode.selected, only: [id]), isNull);
      return received.future;
    }

    test('carry the Workshop AWP to the isolated renderer', () async {
      final scene = await sentScene(_FakeAwp([1, 2, 3]));
      expect(scene, contains('id="workshop-awp-gzip">AQID</script>'));
      expect(scene, contains('"#101010"'));
    });

    test('fall back to the stand-in mesh when Valve is unreachable', () async {
      expect(await sentScene(_FakeAwp(null)), contains(_slot));
    });
  });
}
