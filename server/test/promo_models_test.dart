import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as c;
import 'package:luma_sync_server/ai_benchmark_store.dart';
import 'package:luma_sync_server/ai_model_catalog.dart';
import 'package:luma_sync_server/ai_mode_routing.dart';
import 'package:luma_sync_server/ai_usage_store.dart';
import 'package:luma_sync_server/api.dart';
import 'package:luma_sync_server/chat_store.dart';
import 'package:luma_sync_server/family_store.dart';
import 'package:luma_sync_server/mail.dart';
import 'package:luma_sync_server/promo_models.dart';
import 'package:luma_sync_server/recipe_store.dart';
import 'package:luma_sync_server/store.dart';
import 'package:luma_sync_server/subway_store.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

/// Limited models from the Messages tab: handed out with an announcement,
/// visible only while live and to the plans picked, and metered by the
/// server from the provider's own usage report, never the app's word.
void main() {
  group('PromoModel', () {
    PromoModel promo({Set<String>? plans, int? endedAtMs}) => PromoModel(
          id: 'p1',
          name: 'Luma Shooting Star',
          route: const AiModeRoute(AiUpstream.google, 'gemini-pro-latest'),
          tokensPerUser: 10000,
          startsAtMs: 1000,
          endsAtMs: 2000,
          audience: PromoModel.audienceAll,
          createdAtMs: 1000,
          planIds: plans,
          endedAtMs: endedAtMs,
        );

    test('is live only inside its window, and ending it early cuts it short',
        () {
      expect(promo().isLive(999), isFalse);
      expect(promo().isLive(1500), isTrue);
      expect(promo().isLive(2000), isFalse);
      expect(promo(endedAtMs: 1200).isLive(1500), isFalse);
    });

    test('plan criteria decide who gets it', () {
      final core = _user('u1', 'core');
      final nova = _user('u2', 'nova');
      expect(promo().isFor(core), isTrue);
      expect(promo(plans: {'nova'}).isFor(core), isFalse);
      expect(promo(plans: {'nova'}).isFor(nova), isTrue);
    });

    test('round-trips through json', () {
      final p = promo(plans: {'orbit', 'nova'})..usedTokensByUserId['u'] = 42;
      final back = PromoModel.fromJson(jsonDecode(jsonEncode(p.toJson())))!;
      expect(back.planIds, {'orbit', 'nova'});
      expect(back.usedBy('u'), 42);
      expect(back.route.model, 'gemini-pro-latest');
    });

    test('image data does not count as prompt text', () {
      final tokens = estimatePromptTokens({
        'messages': [
          {
            'role': 'user',
            'content': [
              {'type': 'text', 'text': 'What is this?'},
              {
                'type': 'image_url',
                'image_url': {'url': 'data:image/png;base64,${'A' * 400000}'},
              },
            ],
          },
        ],
      });
      expect(tokens, lessThan(2000));
      expect(tokens, greaterThanOrEqualTo(1500));
    });
  });

  group('server', () {
    late Directory dir;
    late Store store;
    late Api api;
    late HttpServer upstream;
    late int upstreamTokens;
    late List<Map<String, dynamic>> upstreamBodies;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('luma_promo_models_test');
      store = await Store.open(dir.path);
      final config = ServerConfig(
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
        googleApiKey: 'fake-google-key',
        itadApiKey: null,
        groceriesUrl: '',
        groceriesAdminKey: null,
        artificialAnalysisKey: null,
        repoPath: null,
        wikiDir: null,
        publicUrl: 'https://sync.example.com',
        oauthProviders: const {},
      );
      api = Api(
        store,
        config,
        Mailer(MailConfig.fromEnvironment(const {})),
        await FamilyStore.open(dir.path),
        await ChatStore.open(dir.path),
        await AiUsageStore.open(dir.path),
        await SubwayStore.open(dir.path),
        await RecipeStore.open(dir.path),
        await AiModelCatalogStore.open(dir.path),
        await AiBenchmarkStore.open(dir.path),
      );
      upstreamTokens = 1234;
      upstreamBodies = [];
      upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      upstream.listen((request) async {
        upstreamBodies.add(jsonDecode(await utf8.decoder.bind(request).join())
            as Map<String, dynamic>);
        request.response
          ..headers.contentType = ContentType.json
          ..write(jsonEncode({
            'model': 'gemini-pro-latest',
            'choices': [
              {
                'message': {'role': 'assistant', 'content': 'Hi!'},
              },
            ],
            'usage': {
              'prompt_tokens': 10,
              'completion_tokens': upstreamTokens - 10,
              'total_tokens': upstreamTokens,
            },
          }));
        await request.response.close();
      });
    });

    tearDown(() async {
      await upstream.close(force: true);
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    Uint8List authKeyFor(String password) => Uint8List.fromList(
        c.sha256.convert(utf8.encode('key:$password')).bytes);

    Future<Map<String, dynamic>> call(
      String method,
      String path, {
      Object? json,
      String? form,
      String? token,
      bool admin = false,
    }) {
      final local = Uri.parse('http://127.0.0.1:${upstream.port}');
      final realZone = Zone.current;
      return HttpOverrides.runZoned(() async {
        final response = await api.handler(Request(
          method,
          Uri.parse('http://localhost$path'),
          headers: {
            if (json != null) 'Content-Type': 'application/json',
            if (form != null)
              'Content-Type': 'application/x-www-form-urlencoded',
            if (token != null) 'Authorization': 'Bearer $token',
            if (admin) 'x-admin-key': 'test-admin-key',
          },
          body: json != null ? jsonEncode(json) : form,
        ));
        final raw = await response.readAsString();
        return {
          ...(raw.isEmpty || !raw.trimLeft().startsWith('{')
              ? const <String, dynamic>{}
              : jsonDecode(raw) as Map<String, dynamic>),
          'httpStatus': response.statusCode,
        };
      },
          createHttpClient: (_) =>
              _LocalUpstreamClient(local, realZone.run(HttpClient.new)));
    }

    Future<String> register(String email) async {
      final result = await call('POST', '/api/v1/auth/register', json: {
        'email': email,
        'authKey': base64Encode(authKeyFor('password-1')),
        'kdfSalt': base64Encode(List.filled(16, 7)),
        'kdfIterations': 210000,
      });
      expect(result['httpStatus'], 201, reason: 'register: $result');
      return result['token'] as String;
    }

    String form(Map<String, List<String>> fields) => [
          for (final e in fields.entries)
            for (final v in e.value)
              '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(v)}',
        ].join('&');

    Map<String, List<String>> promoForm({
      List<String> plans = const ['core', 'orbit', 'nova'],
      String tokens = '5000',
    }) =>
        {
          'title': ['Shooting Star is here'],
          'body': ['Try our best model for a week.'],
          'audience': ['all'],
          'promo': ['on'],
          'promoName': ['Luma Shooting Star'],
          'promoUpstream': ['google'],
          'promoModel': ['gemini-pro-latest'],
          'promoEffort': [''],
          'promoTokens': [tokens],
          'promoDuration': ['7'],
          'promoUnit': ['days'],
          'promoPlan': plans,
        };

    Future<List> promosFor(String token) async {
      final status = await call('GET', '/api/v1/ai/status', token: token);
      expect(status['httpStatus'], 200);
      return status['promoModels'] as List;
    }

    Future<Map<String, dynamic>> chat(String token, String mode,
            {int? maxTokens}) =>
        call('POST', '/api/v1/ai/google/chat', token: token, json: {
          'model': mode,
          if (maxTokens != null) 'max_tokens': maxTokens,
          'messages': [
            {'role': 'user', 'content': 'Hello'},
          ],
        });

    test('nothing shows until a model is handed out', () async {
      final a = await register('a@example.com');
      expect(await promosFor(a), isEmpty);
    });

    test('the announcement carries the model, and only qualifying plans see it',
        () async {
      final core = await register('core@example.com');
      final nova = await register('nova@example.com');
      store.usersById[store.userIdByEmail['nova@example.com']]!.planId = 'nova';

      final sent = await call('POST', '/admin/messages/send',
          admin: true, form: form(promoForm(plans: ['nova'])));
      expect(sent['httpStatus'], 200, reason: '$sent');
      expect(sent['promoModelId'], isA<String>());

      final inbox = await call('GET', '/api/v1/messages', token: nova);
      final body = (inbox['messages'] as List).single['body'] as String;
      expect(body, contains('Luma Shooting Star: 5,000 tokens'));
      expect(body, contains('next 7 days'));

      expect(await promosFor(core), isEmpty);
      final list = await promosFor(nova);
      expect(list.single['name'], 'Luma Shooting Star');
      expect(list.single['tokensRemaining'], 5000);

      final refused = await chat(core, list.single['mode'] as String);
      expect(refused['httpStatus'], 410);
    });

    test('tokens are counted from the provider, not the app', () async {
      final a = await register('a@example.com');
      final userId = store.userIdByEmail['a@example.com']!;
      final sent = await call('POST', '/admin/messages/send',
          admin: true, form: form(promoForm()));
      final mode = 'promo:${sent['promoModelId']}';

      final reply = await chat(a, mode, maxTokens: 999999);
      expect(reply['httpStatus'], 200, reason: '$reply');
      expect(upstreamBodies.single['model'], 'gemini-pro-latest');
      expect(upstreamBodies.single['max_tokens'], lessThanOrEqualTo(5000));

      expect((await promosFor(a)).single['tokensUsed'], 1234);
      expect(api.aiUsage.tokensUsed(userId, const Duration(hours: 1)), 0,
          reason: 'the plan allowance is untouched');

      upstreamTokens = 4000;
      expect((await chat(a, mode))['httpStatus'], 200);
      expect((await promosFor(a)).single['tokensRemaining'], 0);

      final usedUp = await chat(a, mode);
      expect(usedUp['httpStatus'], 429);
      expect(usedUp['error'], 'promo_used_up');
      expect(upstreamBodies, hasLength(2));
    });

    test('ending a model early takes it out of the menu', () async {
      final a = await register('a@example.com');
      final sent = await call('POST', '/admin/messages/send',
          admin: true, form: form(promoForm()));
      expect(await promosFor(a), hasLength(1));

      final ended = await call('POST', '/admin/promo-models/end',
          admin: true, form: form({'id': [sent['promoModelId'] as String]}));
      expect(ended['httpStatus'], 200);
      expect(await promosFor(a), isEmpty);
      expect((await chat(a, 'promo:${sent['promoModelId']}'))['httpStatus'],
          410);
    });

    test('a bad limited-model form sends nothing', () async {
      final a = await register('a@example.com');
      final bad = await call('POST', '/admin/messages/send',
          admin: true, form: form(promoForm(tokens: '5')));
      expect(bad['httpStatus'], 400);
      expect(bad['error'], 'bad_promo');
      final inbox = await call('GET', '/api/v1/messages', token: a);
      expect(inbox['messages'], isEmpty);
      expect(api.promoModels.all, isEmpty);
    });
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
  Future<HttpClientRequest> openUrl(String method, Uri url) =>
      inner.openUrl(method, base.resolve(url.path));

  @override
  set connectionTimeout(Duration? value) => inner.connectionTimeout = value;

  @override
  set idleTimeout(Duration value) => inner.idleTimeout = value;

  @override
  void close({bool force = false}) => inner.close(force: force);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

StoredUser _user(String id, String planId) => StoredUser(
      id: id,
      email: '$id@example.com',
      authHash: '',
      authSalt: '',
      kdfSalt: '',
      kdfIterations: 1,
      quotaBytes: 0,
      createdAtMs: 0,
      planId: planId,
    );
