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

/// Hanging up on an Assistant answer, before the provider's own token count
/// arrives, must still cost what had been sent and written by then.
void main() {
  late AiUsageStore usage;
  late Store store;
  late Uri base;
  late Future<void> Function(HttpResponse response) answer;
  late HttpClient client;

  setUp(() async {
    final dir = await Directory.systemTemp.createTemp('assistant-charge');
    // The charge is counted in memory before the server has finished writing
    // it down, and Windows won't delete a file that is still open.
    addTearDown(() async {
      for (var attempt = 0;; attempt++) {
        try {
          return await dir.delete(recursive: true);
        } on FileSystemException {
          if (attempt == 100) rethrow;
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
      }
    });
    store = await Store.open(dir.path);
    usage = await AiUsageStore.open(dir.path);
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
    final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => upstream.close(force: true));
    upstream.listen((request) async {
      await request.drain<void>();
      final response = request.response
        ..bufferOutput = false
        ..headers.contentType = ContentType('text', 'event-stream');
      try {
        await answer(response);
        await response.close();
      } catch (_) {}
    });
    client = HttpClient();
    addTearDown(() => client.close(force: true));
    final realHttpZone = Zone.current;
    final server = await HttpOverrides.runZoned(
      () => shelf_io.serve(api.handler, InternetAddress.loopbackIPv4, 0),
      createHttpClient: (_) => _LocalUpstreamClient(
          Uri.parse('http://127.0.0.1:${upstream.port}'),
          realHttpZone.run(HttpClient.new)),
    );
    addTearDown(() => server.close(force: true));
    base = Uri.parse('http://127.0.0.1:${server.port}');
  });

  Future<HttpClientResponse> post(String path, Map<String, dynamic> body,
      {String? token}) async {
    final request = await client.postUrl(base.resolve(path));
    request.headers.contentType = ContentType.json;
    if (token != null) {
      request.headers.set('authorization', 'Bearer $token');
    }
    request.write(jsonEncode(body));
    return request.close();
  }

  Future<String> signUp() async {
    final response = await post('/api/v1/auth/register', {
      'email': 'stream@example.test',
      'authKey': base64Encode(List.filled(32, 2)),
      'kdfSalt': base64Encode(List.filled(16, 7)),
      'kdfIterations': 210000,
    });
    final account = jsonDecode(await utf8.decoder.bind(response).join());
    return account['token'] as String;
  }

  Future<HttpClientResponse> chat(String token, String question) => post(
      '/api/v1/ai/google/chat',
      {
        'model': 'normal',
        'stream': true,
        'messages': [
          {'role': 'user', 'content': question},
        ],
      },
      token: token);

  int charged() =>
      usage.tokensUsed(store.usersById.keys.single, const Duration(hours: 1));

  String chunk(Map<String, dynamic> delta) => 'data: ${jsonEncode({
            'choices': [
              {'delta': delta},
            ],
          })}\n\n';

  Future<int> chargedSoon() async {
    for (var i = 0; i < 100 && charged() == 0; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    return charged();
  }

  test('hanging up mid-answer costs the question and the text so far',
      () async {
    final token = await signUp();
    answer = (response) async {
      response.write(chunk({'content': 'w' * 8000}));
      await response.flush();
      for (var i = 0; i < 200; i++) {
        response.write(chunk({'content': 'w'}));
        await response.flush();
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    };
    final response = await chat(token, 'q' * 4000);
    final got = Completer<void>();
    late StreamSubscription<List<int>> sub;
    var bytes = 0;
    sub = response.listen((data) {
      bytes += data.length;
      if (bytes >= 8000 && !got.isCompleted) got.complete();
    }, onError: (_) {});
    await got.future.timeout(const Duration(seconds: 5));
    await sub.cancel();
    client.close(force: true);

    final cost = await chargedSoon();
    expect(cost, greaterThanOrEqualTo(3000));
    expect(cost, lessThan(4000));
  });

  test('an answer that ends without a count is charged by its size', () async {
    final token = await signUp();
    answer = (response) async {
      response.write(chunk({
        'reasoning': 'r' * 4000,
        'reasoning_details': [
          {'type': 'reasoning.text', 'text': 'r' * 4000},
        ],
      }));
      response.write('${chunk({'content': 'w' * 4000})}data: [DONE]\n\n');
    };
    await (await chat(token, 'Hi')).drain<void>();
    final cost = await chargedSoon();
    expect(cost, greaterThanOrEqualTo(2000));
    expect(cost, lessThan(2200), reason: 'thinking must count once');
  });

  test('a provider error before any answer costs only the floor', () async {
    final token = await signUp();
    answer = (response) async {
      response.write('data: {"error":{"message":"overloaded"}}\n\n');
    };
    await (await chat(token, 'q' * 40000)).drain<void>();
    expect(await chargedSoon(), 500);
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
