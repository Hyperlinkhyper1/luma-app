import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:luma_sync_server/ai_benchmark_store.dart';
import 'package:luma_sync_server/ai_model_catalog.dart';
import 'package:luma_sync_server/ai_usage_store.dart';
import 'package:luma_sync_server/api.dart';
import 'package:luma_sync_server/chat_store.dart';
import 'package:luma_sync_server/family_store.dart';
import 'package:luma_sync_server/mail.dart';
import 'package:luma_sync_server/recipe_store.dart';
import 'package:luma_sync_server/store.dart';
import 'package:luma_sync_server/subway_store.dart';
import 'package:luma_sync_server/transcribe.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

Uint8List _wav(int seconds) {
  final dataLength = seconds * 32000;
  final b = ByteData(44 + dataLength);
  void tag(int at, String s) {
    for (var i = 0; i < 4; i++) {
      b.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  tag(0, 'RIFF');
  b.setUint32(4, 36 + dataLength, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  b.setUint32(16, 16, Endian.little);
  b.setUint16(20, 1, Endian.little);
  b.setUint16(22, 1, Endian.little);
  b.setUint32(24, 16000, Endian.little);
  b.setUint32(28, 32000, Endian.little);
  b.setUint16(32, 2, Endian.little);
  b.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  b.setUint32(40, dataLength, Endian.little);
  return b.buffer.asUint8List();
}

/// The voice typing endpoint against a fake Whisper worker that, like the
/// real one, takes one recording at a time and answers 429 to a second.
void main() {
  late Directory dir;
  late HttpServer worker;
  late Api api;
  late Handler handler;
  var workerCalls = 0;
  var active = 0;
  var maxActive = 0;
  const token = 'transcribe-session-token-0123456789';

  setUp(() async {
    workerCalls = 0;
    active = 0;
    maxActive = 0;
    worker = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    worker.listen((request) async {
      final res = request.response..headers.contentType = ContentType.json;
      if (request.uri.path == '/health') {
        res.write(jsonEncode({'ready': true, 'busy': active > 0}));
      } else {
        await request.drain<void>();
        workerCalls++;
        if (active > 0) {
          res.statusCode = 429;
          res.write('{"error":"busy"}');
        } else {
          active++;
          if (active > maxActive) maxActive = active;
          await Future<void>.delayed(const Duration(milliseconds: 150));
          active--;
          res.write(jsonEncode({'text': 'local words'}));
        }
      }
      await res.close();
    });

    dir = await Directory.systemTemp.createTemp('transcribe_endpoint');
    final store = await Store.open(dir.path);
    final user = StoredUser(
      id: 'speaker',
      email: 'speaker@example.com',
      authHash: base64Encode(List.filled(32, 1)),
      authSalt: base64Encode(List.filled(16, 2)),
      kdfSalt: base64Encode(List.filled(16, 3)),
      kdfIterations: 200000,
      quotaBytes: 1024,
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
      planId: 'orbit',
    );
    store.usersById[user.id] = user;
    store.userIdByEmail[user.email] = user.id;
    final hash = sha256.convert(utf8.encode(token)).toString();
    store.sessionsByTokenHash[hash] = StoredSession(
      tokenHash: hash,
      userId: user.id,
      createdAtMs: DateTime.now().millisecondsSinceEpoch,
      expiresAtMs:
          DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch,
    );
    await store.saveUsers();
    await store.saveSessions();
    api = Api(
      store,
      ServerConfig(
        port: 0,
        dataDir: dir.path,
        allowRegistration: true,
        maxBlobBytes: 1024 * 1024,
        tokenTtl: const Duration(days: 30),
        corsOrigin: '*',
        trustProxy: false,
        verificationTtl: const Duration(hours: 24),
        maxVerificationEmailsPerHour: 50,
        approvalMode: ApprovalMode.open,
        adminKey: 'test-admin-key',
        mistralApiKey: null,
        googleApiKey: null,
        openRouterApiKey: null,
        itadApiKey: null,
        groceriesUrl: '',
        groceriesAdminKey: null,
        artificialAnalysisKey: null,
        repoPath: null,
        wikiDir: null,
        publicUrl: 'https://example.com',
        oauthProviders: const {},
      ),
      Mailer(MailConfig.fromEnvironment(const {})),
      await FamilyStore.open(dir.path),
      await ChatStore.open(dir.path),
      await AiUsageStore.open(dir.path),
      await SubwayStore.open(dir.path),
      await RecipeStore.open(dir.path),
      await AiModelCatalogStore.open(dir.path),
      await AiBenchmarkStore.open(dir.path),
      whisperUrl: 'http://127.0.0.1:${worker.port}',
    );
    handler = api.handler;
  });

  tearDown(() async {
    await worker.close(force: true);
    await dir.delete(recursive: true);
  });

  Future<(int, Map<String, dynamic>)> transcribe() async {
    final response = await handler(Request(
      'POST',
      Uri.parse('http://localhost/api/v1/ai/transcribe?format=wav'),
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/octet-stream',
      },
      body: _wav(1),
    ));
    return (
      response.statusCode,
      jsonDecode(await response.readAsString()) as Map<String, dynamic>,
    );
  }

  Future<Response> saveCard(Map<String, String> form) => Future.value(handler(
        Request(
          'POST',
          Uri.parse('http://localhost/admin/ai-transcribe'),
          headers: {
            'x-admin-key': 'test-admin-key',
            'Content-Type': 'application/x-www-form-urlencoded',
          },
          body: Uri(queryParameters: form).query,
        ),
      ));

  test('the admin card saves the mode', () async {
    final response = await saveCard({
      'transcribe.enabled': '1',
      'transcribe.mode': 'server',
      'transcribe.model': 'openai/gpt-4o-transcribe',
      'transcribe.load': '0.9',
      'transcribe.memory': '1200',
    });
    expect(response.statusCode, 200);
    final saved = api.transcribeConfig.config;
    expect(saved.mode, TranscribeMode.server);
    expect(saved.fallbackModel, 'openai/gpt-4o-transcribe');
    expect(
        (await saveCard({'transcribe.mode': 'sometimes', 'transcribe.load': '1',
                'transcribe.memory': '1'}))
            .statusCode,
        400);
  });

  test('auto transcribes locally on a free worker', () async {
    final (status, body) = await transcribe();
    expect(status, 200);
    expect(body['engine'], 'local');
    expect(body['text'], 'local words');
  });

  test('server mode queues recordings instead of falling back', () async {
    await api.transcribeConfig
        .save(const TranscribeConfig(mode: TranscribeMode.server));
    final results = await Future.wait([transcribe(), transcribe(), transcribe()]);
    for (final (status, body) in results) {
      expect(status, 200);
      expect(body['engine'], 'local');
    }
    expect(maxActive, 1);
    expect(workerCalls, 3);
  });

  test('provider mode never touches the worker', () async {
    await api.transcribeConfig
        .save(const TranscribeConfig(mode: TranscribeMode.provider));
    final (status, body) = await transcribe();
    expect(status, 503);
    expect(body['error'], 'not_configured');
    expect(workerCalls, 0);
  });

  test('auto sends the second of two recordings to the provider', () async {
    final results = await Future.wait([transcribe(), transcribe()]);
    final engines = [for (final (_, body) in results) body['engine']];
    expect(engines, contains('local'));
    // No OpenRouter key in this test, so the fallback reports busy.
    expect([for (final (_, body) in results) body['error']], contains('busy'));
    expect(maxActive, 1);
  });

  test('switched off, the endpoint refuses and the status says so', () async {
    await api.transcribeConfig.save(const TranscribeConfig(enabled: false));
    final (status, body) = await transcribe();
    expect(status, 404);
    expect(body['error'], 'not_configured');
  });
}
