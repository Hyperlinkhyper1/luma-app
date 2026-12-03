import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:luma_sync_server/transcribe.dart';
import 'package:test/test.dart';

Uint8List wav({required int seconds, int sampleRate = 16000}) {
  final dataLength = seconds * sampleRate * 2;
  final bytes = ByteData(44 + dataLength);
  void tag(int at, String s) {
    for (var i = 0; i < 4; i++) {
      bytes.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  tag(0, 'RIFF');
  bytes.setUint32(4, 36 + dataLength, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  bytes.setUint32(16, 16, Endian.little);
  bytes.setUint16(20, 1, Endian.little);
  bytes.setUint16(22, 1, Endian.little);
  bytes.setUint32(24, sampleRate, Endian.little);
  bytes.setUint32(28, sampleRate * 2, Endian.little);
  bytes.setUint16(32, 2, Endian.little);
  bytes.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  bytes.setUint32(40, dataLength, Endian.little);
  return bytes.buffer.asUint8List();
}

void main() {
  const ready = WhisperHealth(reachable: true, ready: true);
  const calm = HostLoad(loadPerCore: 0.3, availableMemoryMb: 8000);

  TranscribeDecision decide({
    TranscribeConfig config = const TranscribeConfig(),
    bool workerConfigured = true,
    WhisperHealth health = ready,
    HostLoad load = calm,
    int inFlight = 0,
  }) =>
      decideTranscriber(
        config: config,
        workerConfigured: workerConfigured,
        health: health,
        load: load,
        inFlight: inFlight,
      );

  group('decideTranscriber', () {
    test('a quiet machine with a ready worker transcribes locally', () {
      expect(decide().useLocal, isTrue);
    });

    test('auto falls back with the reason it could not go local', () {
      expect(decide(workerConfigured: false).reason, 'no_worker');
      expect(decide(health: const WhisperHealth.unreachable()).reason,
          'unreachable');
      expect(decide(health: const WhisperHealth(reachable: true)).reason,
          'loading');
      expect(
          decide(
                  health:
                      const WhisperHealth(reachable: true, ready: true, busy: true))
              .reason,
          'busy');
      expect(decide(inFlight: 1).reason, 'busy');
    });

    test('a busy or full machine sends the clip to OpenRouter', () {
      expect(
          decide(load: const HostLoad(loadPerCore: 1.2, availableMemoryMb: 8000))
              .reason,
          'cpu');
      expect(
          decide(load: const HostLoad(loadPerCore: 0.2, availableMemoryMb: 900))
              .reason,
          'memory');
    });

    test('the limits come from the admin settings', () {
      const relaxed =
          TranscribeConfig(maxLoadPerCore: 2.0, minFreeMemoryMb: 500);
      expect(
          decide(
                  config: relaxed,
                  load: const HostLoad(loadPerCore: 1.2, availableMemoryMb: 900))
              .useLocal,
          isTrue);
    });

    test('unknown load (no /proc) does not block the worker', () {
      expect(decide(load: const HostLoad()).useLocal, isTrue);
    });

    test('provider mode always uses the OpenRouter model', () {
      const provider = TranscribeConfig(mode: TranscribeMode.provider);
      final d = decide(config: provider);
      expect(d.useLocal, isFalse);
      expect(d.reason, 'provider_mode');
    });

    test('server mode always stays local, however busy or full', () {
      const server = TranscribeConfig(mode: TranscribeMode.server);
      for (final d in [
        decide(config: server, inFlight: 3),
        decide(
            config: server,
            health:
                const WhisperHealth(reachable: true, ready: true, busy: true)),
        decide(
            config: server,
            load: const HostLoad(loadPerCore: 4, availableMemoryMb: 100)),
      ]) {
        expect(d.useLocal, isTrue);
      }
    });
  });

  group('wavDurationSeconds', () {
    test('reads the length from the header', () {
      expect(wavDurationSeconds(wav(seconds: 3)), closeTo(3, 0.001));
    });

    test('a stream that never patched the data size uses what arrived', () {
      final bytes = wav(seconds: 2);
      ByteData.sublistView(bytes).setUint32(40, 0xFFFFFFFF, Endian.little);
      expect(wavDurationSeconds(bytes), closeTo(2, 0.001));
    });

    test('anything else is not a WAV', () {
      expect(wavDurationSeconds(Uint8List(10)), isNull);
      expect(wavDurationSeconds(Uint8List.fromList(List.filled(64, 65))),
          isNull);
    });
  });

  test('config round-trips and clamps nonsense', () {
    const config = TranscribeConfig(
      enabled: false,
      mode: TranscribeMode.server,
      fallbackModel: 'openai/gpt-4o-transcribe',
      maxLoadPerCore: 1.5,
      minFreeMemoryMb: 2000,
    );
    final back = TranscribeConfig.fromJson(jsonDecode(jsonEncode(config.toJson())));
    expect(back.toJson(), config.toJson());

    final wild = TranscribeConfig.fromJson(
        {'maxLoadPerCore': 99, 'minFreeMemoryMb': -5, 'fallbackModel': ' '});
    expect(wild.maxLoadPerCore, 8.0);
    expect(wild.minFreeMemoryMb, 0);
    expect(wild.fallbackModel, kDefaultTranscribeFallbackModel);
    expect(TranscribeConfig.fromJson(null).enabled, isTrue);
    expect(TranscribeConfig.fromJson(null).mode, TranscribeMode.auto);
    expect(TranscribeConfig.fromJson({'mode': 'nope'}).mode, TranscribeMode.auto);
  });

  group('LocalWhisperClient', () {
    late HttpServer worker;
    var busy = false;
    String? lastFormat;

    setUp(() async {
      busy = false;
      worker = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      worker.listen((request) async {
        final res = request.response..headers.contentType = ContentType.json;
        if (request.uri.path == '/health') {
          res.write(jsonEncode({'ready': true, 'busy': busy}));
        } else if (request.uri.path == '/transcribe') {
          lastFormat = request.uri.queryParameters['format'];
          final body = await request.fold<int>(0, (n, c) => n + c.length);
          if (busy) {
            res.statusCode = 429;
            res.write('{"error":"busy"}');
          } else {
            res.write(jsonEncode({'text': '  heard $body bytes '}));
          }
        }
        await res.close();
      });
    });

    tearDown(() => worker.close(force: true));

    test('reports health and returns the trimmed text', () async {
      final client = LocalWhisperClient('http://127.0.0.1:${worker.port}/');
      final health = await client.health();
      expect(health.reachable && health.ready && !health.busy, isTrue);
      final audio = wav(seconds: 1);
      final text = await client.transcribe(audio,
          format: 'wav', timeout: const Duration(seconds: 5));
      expect(text, 'heard ${audio.length} bytes');
      expect(lastFormat, 'wav');
    });

    test('a busy worker throws so the server can fall back', () async {
      busy = true;
      final client = LocalWhisperClient('http://127.0.0.1:${worker.port}');
      expect((await client.health()).busy, isTrue);
      expect(
          client.transcribe(wav(seconds: 1),
              format: 'wav', timeout: const Duration(seconds: 5)),
          throwsA(isA<HttpException>()));
    });

    test('no worker at all is unreachable, not an exception', () async {
      final port = worker.port;
      await worker.close(force: true);
      final health = await LocalWhisperClient('http://127.0.0.1:$port').health();
      expect(health.reachable, isFalse);
    });
  });
}
