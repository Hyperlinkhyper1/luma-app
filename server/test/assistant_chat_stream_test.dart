import 'dart:async';
import 'dart:convert';
import 'dart:io';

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
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:test/test.dart';

void main() {
  test('Assistant relays text before the upstream ends and records usage',
      () async {
    final dir = await Directory.systemTemp.createTemp('assistant-chat-stream');
    addTearDown(() => dir.delete(recursive: true));
    final store = await Store.open(dir.path);
    final usage = await AiUsageStore.open(dir.path);
    final api = Api(
      store,
      ServerConfig.fromEnvironment({
        'LUMA_DATA_DIR': dir.path,
        'LUMA_APPROVAL_MODE': 'open',
        'LUMA_GOOGLE_API_KEY': 'fake-upstream-key',
      }),
      Mailer(MailConfig.fromEnvironment(const {})),
      await FamilyStore.open(dir.path),
      await ChatStore.open(dir.path),
      usage,
      await SubwayStore.open(dir.path),
      await RecipeStore.open(dir.path),
      await AiModelCatalogStore.open(dir.path),
      await AiBenchmarkStore.open(dir.path),
    );
    final finishUpstream = Completer<void>();
    final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => upstream.close(force: true));
    const firstChunk = 'data: {"choices":[{"delta":{"content":"Hel"}}]}';
    upstream.listen((request) async {
      final body = jsonDecode(await utf8.decoder.bind(request).join());
      expect(body['stream'], isTrue);
      expect(body['stream_options'], {'include_usage': true});
      final response = request.response
        ..bufferOutput = false
        ..headers.contentType = ContentType('text', 'event-stream')
        ..write('$firstChunk\n\n');
      await response.flush();
      await finishUpstream.future;
      response.write('data: {"model":"served-model","choices":[],"usage":'
          '{"prompt_tokens":8,"completion_tokens":2,"total_tokens":10}}\n\n'
          'data: [DONE]\n\n');
      await response.close();
    });

    final local = Uri.parse('http://127.0.0.1:${upstream.port}');
    final client = HttpClient();
    addTearDown(() => client.close(force: true));
    final realHttpZone = Zone.current;
    final server = await HttpOverrides.runZoned(
      () => shelf_io.serve(api.handler, InternetAddress.loopbackIPv4, 0),
      createHttpClient: (_) =>
          _LocalUpstreamClient(local, realHttpZone.run(HttpClient.new)),
    );
    addTearDown(() => server.close(force: true));
    server.autoCompress = true;
    final base = Uri.parse('http://127.0.0.1:${server.port}');

    Future<HttpClientResponse> post(String path, Map<String, dynamic> body,
        {String? token}) async {
      final request = await client.postUrl(base.resolve(path));
      request.headers.contentType = ContentType.json;
      if (token != null) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
        request.headers.set('X-Luma-Track-AI-Usage', 'true');
      }
      request.write(jsonEncode(body));
      return request.close();
    }

    final register = await post('/api/v1/auth/register', {
      'email': 'stream@example.test',
      'authKey': base64Encode(List.filled(32, 2)),
      'kdfSalt': base64Encode(List.filled(16, 7)),
      'kdfIterations': 210000,
    });
    final account = jsonDecode(await utf8.decoder.bind(register).join());
    expect(register.statusCode, 201);
    final userId = store.usersById.keys.single;

    try {
      final response = await post(
              '/api/v1/ai/google/chat',
              {
                'model': 'normal',
                'stream': true,
                'messages': [
                  {'role': 'user', 'content': 'Hi'},
                ],
              },
              token: account['token'] as String)
          .timeout(const Duration(seconds: 3));
      expect(response.statusCode, 200);
      expect(response.headers.contentType?.mimeType, 'text/event-stream');
      final lines = StreamIterator(
          response.transform(utf8.decoder).transform(const LineSplitter()));
      addTearDown(lines.cancel);
      expect(
          await lines.moveNext().timeout(const Duration(seconds: 3)), isTrue);
      expect(lines.current, firstChunk);
      expect(usage.usageCalls(userId), isEmpty);
      finishUpstream.complete();
      while (await lines.moveNext().timeout(const Duration(seconds: 3))) {
        if (lines.current == 'data: [DONE]') break;
      }
      expect(lines.current, 'data: [DONE]');
      expect(usage.tokensUsed(userId, const Duration(hours: 1)), 10);
      expect(usage.usageCalls(userId).single['model'], 'served-model');
    } finally {
      if (!finishUpstream.isCompleted) finishUpstream.complete();
    }
  });
}

class _LocalUpstreamClient implements HttpClient {
  _LocalUpstreamClient(this.base, this.inner);

  final Uri base;
  final HttpClient inner;

  @override
  Future<HttpClientRequest> postUrl(Uri url) =>
      inner.postUrl(base.resolve(url.path));

  @override
  void close({bool force = false}) => inner.close(force: force);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
