import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as c;
import 'package:luma_sync_server/ai_benchmark_store.dart';
import 'package:luma_sync_server/ai_model_catalog.dart';
import 'package:luma_sync_server/ai_usage_store.dart';
import 'package:luma_sync_server/api.dart';
import 'package:luma_sync_server/chat_store.dart';
import 'package:luma_sync_server/family_store.dart';
import 'package:luma_sync_server/lumina.dart';
import 'package:luma_sync_server/mail.dart';
import 'package:luma_sync_server/recipe_store.dart';
import 'package:luma_sync_server/store.dart';
import 'package:luma_sync_server/subway_store.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

/// Lumina: what a month gives, that a purchase is paid exactly once and only
/// at the price the user saw, and that only the operator can hand it out.
void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('luma_lumina_test');
  });
  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  group('LuminaStore', () {
    var now = DateTime.utc(2026, 11, 20);
    LuminaStore open() => LuminaStore(dir.path, now: () => now);
    setUp(() => now = DateTime.utc(2026, 11, 20));

    test('a month is paid once, and the next one again', () async {
      final store = open();
      await store.settle('u', 'orbit');
      await store.settle('u', 'orbit');
      expect(store.balanceOf('u'), 500);
      now = DateTime.utc(2026, 12, 1);
      await store.settle('u', 'orbit');
      expect(store.balanceOf('u'), 1000);
      expect(store.nextMonth, DateTime.utc(2027, 1));
    });

    test('months the app stayed closed still count, also over new year',
        () async {
      final store = open();
      await store.settle('u', 'core');
      now = DateTime.utc(2027, 2, 3);
      await store.settle('u', 'core');
      expect(store.balanceOf('u'), 400);
    });

    test('an upgrade adds the difference, once', () async {
      final store = open();
      await store.settle('u', 'core');
      await store.settle('u', 'nova');
      expect(store.balanceOf('u'), 1200);
      await store.settle('u', 'core');
      await store.settle('u', 'nova');
      expect(store.balanceOf('u'), 1200);
    });

    test('a clock that jumps back gives nothing extra', () async {
      final store = open();
      await store.settle('u', 'core');
      now = DateTime.utc(2026, 10, 1);
      await store.settle('u', 'core');
      now = DateTime.utc(2026, 11, 21);
      await store.settle('u', 'core');
      expect(store.balanceOf('u'), 100);
    });

    test('buying twice at the same time is paid once', () async {
      final store = open();
      final price = kLuminaPrices['beanie']!;
      final results = await Future.wait([
        store.buy('u', 'orbit', 'beanie', price),
        store.buy('u', 'orbit', 'beanie', price),
      ]);
      expect(results, [LuminaBuyResult.bought, LuminaBuyResult.alreadyOwned]);
      expect(store.balanceOf('u'), 500 - price);
    });

    test('never goes below zero', () async {
      final store = open();
      expect(
        await store.buy('u', 'core', 'crown', kLuminaPrices['crown']!),
        LuminaBuyResult.tooLittle,
      );
      expect(store.balanceOf('u'), 100);
      expect(store.owns('u', 'crown'), isFalse);
      expect(await store.give('u', 'core', -5000), -100);
      expect(store.balanceOf('u'), 0);
    });

    test('is still there after a restart, and gone with the account', () async {
      final store = open();
      await store.buy('u', 'orbit', 'beanie', kLuminaPrices['beanie']!);
      final again = open();
      await again.settle('u', 'orbit');
      expect(again.owns('u', 'beanie'), isTrue);
      expect(again.balanceOf('u'), 500 - kLuminaPrices['beanie']!);
      await again.deleteUser('u');
      expect(open().ownedBy('u'), isEmpty);
    });

    test('buying a bundle unlocks all items and adjusts for owned ones',
        () async {
      final store = open();
      final bundle = kLuminaBundles.first;
      await store.give('u', 'nova', 5000);
      final first = bundle.items.first.id;
      expect(
        await store.buy('u', 'nova', first, kLuminaPrices[first]!),
        LuminaBuyResult.bought,
      );
      final pricing = luminaBundlePricing(bundle, store.ownedBy('u'));
      expect(pricing.ownedCount, 1);
      expect(pricing.bundlePrice, lessThan(bundle.price));
      expect(
        await store.buyBundle('u', 'nova', bundle.id, bundle.price),
        LuminaBuyResult.priceChanged,
      );
      expect(
        await store.buyBundle('u', 'nova', bundle.id, pricing.bundlePrice),
        LuminaBuyResult.bought,
      );
      for (final item in bundle.items) {
        expect(store.owns('u', item.id), isTrue);
      }
      expect(
        await store.buyBundle('u', 'nova', bundle.id, 0),
        LuminaBuyResult.alreadyOwned,
      );
      expect(
        await store.buyBundle('u', 'nova', 'no_such_bundle', 0),
        LuminaBuyResult.unknownItem,
      );
    });

    test('a file it cannot read is kept aside', () async {
      File('${dir.path}/lumina.json').writeAsStringSync('{"u": {"balance"');
      final store = open();
      await store.settle('u', 'core');
      expect(
        dir.listSync().where((f) => f.path.contains('.unreadable-')),
        hasLength(1),
      );
    });
  });

  group('API', () {
    late Store store;
    late Api api;

    setUp(() async {
      store = await Store.open(dir.path);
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
          itadApiKey: null,
          groceriesUrl: '',
          groceriesAdminKey: null,
          artificialAnalysisKey: null,
          repoPath: null,
          wikiDir: null,
          publicUrl: 'https://sync.example.com',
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
      );
    });

    Future<(int, String)> send(String method, String path,
        {Object? json, String? form, String? token, bool admin = false}) async {
      final response = await api.handler(Request(
        method,
        Uri.parse('http://localhost$path'),
        headers: {
          if (json != null) 'Content-Type': 'application/json',
          if (form != null) 'Content-Type': 'application/x-www-form-urlencoded',
          if (token != null) 'Authorization': 'Bearer $token',
          if (admin) 'x-admin-key': 'test-admin-key',
        },
        body: json != null ? jsonEncode(json) : form,
      ));
      return (response.statusCode, await response.readAsString());
    }

    Future<(int, Map<String, dynamic>)> call(String method, String path,
        {Object? json, String? form, String? token, bool admin = false}) async {
      final (status, body) = await send(method, path,
          json: json, form: form, token: token, admin: admin);
      return (
        status,
        body.startsWith('{')
            ? jsonDecode(body) as Map<String, dynamic>
            : const <String, dynamic>{},
      );
    }

    Future<String> register(String email) async {
      final (status, body) = await call('POST', '/api/v1/auth/register', json: {
        'email': email,
        'authKey': base64Encode(c.sha256.convert(utf8.encode('key')).bytes),
        'kdfSalt': base64Encode(List.filled(16, 7)),
        'kdfIterations': 210000,
      });
      expect(status, 201, reason: '$body');
      return body['token'] as String;
    }

    test('buying takes the price off and keeps the item', () async {
      final token = await register('a@example.com');
      var (status, wallet) = await call('GET', '/api/v1/lumina', token: token);
      expect(status, 200);
      expect(wallet['balance'], 100);
      expect(wallet['monthly'], 100);
      expect(wallet['owned'], isEmpty);

      (status, wallet) = await call('POST', '/api/v1/lumina/buy',
          token: token, json: {'item': 'wave', 'price': 50});
      expect(status, 200);
      expect(wallet['balance'], 50);
      expect(wallet['owned'], ['wave']);

      (status, wallet) = await call('POST', '/api/v1/lumina/buy',
          token: token, json: {'item': 'crown', 'price': 500});
      expect((status, wallet['error']), (402, 'not_enough_lumina'));

      (status, wallet) = await call('POST', '/api/v1/lumina/buy',
          token: token, json: {'item': 'crown', 'price': 1});
      expect((status, wallet['error']), (409, 'price_changed'));

      (status, wallet) = await call('POST', '/api/v1/lumina/buy',
          token: token, json: {'item': 'nothing', 'price': 0});
      expect((status, wallet['error']), (404, 'unknown_item'));
    });

    test('buying a bundle via API takes the discounted price', () async {
      final token = await register('b@example.com');
      await call('POST', '/admin/lumina',
          admin: true, form: 'email=b%40example.com&amount=4000');
      final bundle = kLuminaBundles.first;
      var (status, wallet) = await call('POST', '/api/v1/lumina/buy-bundle',
          token: token, json: {'bundle': bundle.id, 'price': 1});
      expect((status, wallet['error']), (409, 'price_changed'));

      (status, wallet) = await call('POST', '/api/v1/lumina/buy-bundle',
          token: token, json: {'bundle': bundle.id, 'price': bundle.price});
      expect(status, 200);
      expect(wallet['balance'], 4100 - bundle.price);
      expect(
        (wallet['owned'] as List).toSet(),
        containsAll(bundle.items.map((e) => e.id)),
      );
    });

    test('needs an account, and giving needs the operator', () async {
      final token = await register('a@example.com');
      expect((await call('GET', '/api/v1/lumina')).$1, 401);
      final (status, _) = await call('POST', '/admin/lumina',
          token: token, form: 'email=a%40example.com&amount=500');
      expect(status, isNot(200));
      expect(api.lumina.balanceOf(store.userIdByEmail['a@example.com']!), 0);
    });

    test('the operator gives and takes back', () async {
      final token = await register('a@example.com');
      var (status, body) = await call('POST', '/admin/lumina',
          admin: true, form: 'email=A%40example.com&amount=2500');
      expect((status, body['balance']), (200, 2600));
      (status, body) = await call('POST', '/admin/lumina',
          admin: true, form: 'email=a%40example.com&amount=-600');
      expect((status, body['balance']), (200, 2000));
      final (_, wallet) = await call('GET', '/api/v1/lumina', token: token);
      expect(wallet['balance'], 2000);

      for (final amount in ['', '0', '1.5', 'x', '1000001']) {
        (status, _) = await call('POST', '/admin/lumina',
            admin: true, form: 'email=a%40example.com&amount=$amount');
        expect(status, 400, reason: amount);
      }
      (status, _) = await call('POST', '/admin/lumina',
          admin: true, form: 'email=b%40example.com&amount=5');
      expect(status, 404);
    });

    test('a plan from the dashboard brings its Lumina along', () async {
      final token = await register('a@example.com');
      await call('GET', '/api/v1/lumina', token: token);
      await call('POST', '/admin/plan',
          admin: true, form: 'email=a%40example.com&planId=nova');
      final (_, wallet) = await call('GET', '/api/v1/lumina', token: token);
      expect(wallet['balance'], 1200);
      expect(wallet['monthly'], 1200);
    });

    test('the dashboard shows the cards and the menu entry', () async {
      await register('a@example.com');
      await call('POST', '/admin/lumina',
          admin: true, form: 'email=a%40example.com&amount=1234');
      final (status, page) = await send('GET', '/admin', admin: true);
      expect(status, 200);
      expect(page, contains('<h2>Give Lumina</h2>'));
      expect(page, contains('<td>1,334</td>'));
      expect(page, contains('Give Lumina (has 1,334)'));
      expect(page, contains('window.lumaAskLumina'));
    });
  });
}
