import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/account/plan.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/lumina/lumina_bundles.dart';
import 'package:luma/lumina/lumina_dialogs.dart';
import 'package:luma/lumina/lumina_prices.dart';
import 'package:luma/lumina/lumina_repository.dart';
import 'package:luma/lumina/lumina_scope.dart';
import 'package:luma/theme/luma_theme.dart';

import 'support/fake_lumina.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('luma_lumina'));
  final opened = <LuminaRepository>[];
  tearDown(() async {
    for (final lumina in opened) {
      await lumina.saved;
    }
    opened.clear();
    dir.deleteSync(recursive: true);
  });

  LuminaRepository open(FakeLuminaAccount account) {
    final lumina = LuminaRepository(
      account,
      file: () async => File('${dir.path}/lumina.json'),
    );
    opened.add(lumina);
    return lumina;
  }

  group('the app and the server agree on', () {
    final server = File('server/lib/lumina.dart').readAsStringSync();

    test('every price', () {
      String read(String path) =>
          File(path).readAsStringSync().replaceAll('\r\n', '\n');
      expect(
        read('lib/lumina/lumina_prices.dart'),
        read('server/lib/lumina_prices.dart'),
      );
    });

    test('every bundle', () {
      String read(String path) =>
          File(path).readAsStringSync().replaceAll('\r\n', '\n');
      expect(
        read('lib/lumina/lumina_bundles.dart'),
        read('server/lib/lumina_bundles.dart'),
      );
    });

    test('what each plan adds a month', () {
      for (final plan in kPlans) {
        expect(server, contains("'${plan.id}': ${plan.monthlyLumina},"));
      }
    });

    test('the packs', () {
      expect(
        RegExp(
          r"LuminaPack\('(\w+)', (\d+), (\d+)\)",
        ).allMatches(server).map((m) => (m[1], m[2], m[3])),
        kLuminaPacks.map((p) => (p.id, '${p.amount}', '${p.priceCents}')),
      );
    });
  });

  test('everything in the wardrobe has a price, and nothing else', () {
    final catalogue =
        jsonDecode(
              File(
                'assets/minecraft_cosmetics/catalogue.json',
              ).readAsStringSync(),
            )
            as Map<String, dynamic>;
    final ids = [
      for (final list in ['cosmetics', 'emotes'])
        for (final item in catalogue[list] as List) item['id'] as String,
    ];
    expect(ids.toSet(), hasLength(ids.length));
    expect(kLuminaPrices.keys.toSet(), ids.toSet());
    expect(kLuminaPrices.values.every((p) => p > 0), isTrue);
  });

  test('every model has a rarity, and higher rarities always cost more', () {
    final seen = <LuminaRarity>{};
    for (final entry in kLuminaPrices.entries) {
      final rarity = luminaRarityOf(entry.key);
      expect(rarity, isNotNull, reason: entry.key);
      seen.add(rarity!);
    }
    expect(seen, LuminaRarity.values.toSet());
    for (final a in kLuminaPrices.entries) {
      final ra = luminaRarityOf(a.key)!;
      for (final b in kLuminaPrices.entries) {
        final rb = luminaRarityOf(b.key)!;
        if (ra.index > rb.index) {
          expect(
            a.value,
            greaterThan(b.value),
            reason:
                '${a.key} (${ra.name}, ${a.value}) must cost more than '
                '${b.key} (${rb.name}, ${b.value})',
          );
        }
      }
    }
  });

  test('every bundle uses valid items, distinct slots, and saves Lumina', () {
    final catalogue =
        jsonDecode(
              File(
                'assets/minecraft_cosmetics/catalogue.json',
              ).readAsStringSync(),
            )
            as Map<String, dynamic>;
    final byId = {
      for (final item in catalogue['cosmetics'] as List)
        item['id'] as String: item as Map<String, dynamic>,
    };
    final bundleIds = kLuminaBundles.map((b) => b.id).toSet();
    expect(bundleIds, hasLength(kLuminaBundles.length));
    for (final bundle in kLuminaBundles) {
      final slots = <String>{};
      final items = <String>{};
      for (final item in bundle.items) {
        expect(byId, contains(item.id), reason: '${bundle.id}/${item.id}');
        expect(items.add(item.id), isTrue, reason: 'duplicate ${item.id}');
        final cosmetic = byId[item.id]!;
        final slot = cosmetic['slot'] as String;
        expect(
          slots.add(slot),
          isTrue,
          reason: '${bundle.id} has duplicate slot $slot',
        );
        final variants = {
          for (final v in cosmetic['variants'] as List) v['id'] as String,
        };
        if (item.variant.isNotEmpty) {
          expect(
            variants,
            contains(item.variant),
            reason: '${bundle.id}/${item.id} variant ${item.variant}',
          );
        }
      }
      final full = luminaBundlePricing(bundle, const <String>{});
      expect(full.bundlePrice, bundle.price);
      expect(full.bundlePrice, lessThan(full.fullOriginalPrice));
      expect(full.savings, greaterThan(0));
      final partial = luminaBundlePricing(bundle, {bundle.items.first.id});
      expect(partial.ownedCount, 1);
      expect(partial.bundlePrice, lessThan(full.bundlePrice));
      expect(partial.bundlePrice, greaterThan(0));
      expect(partial.savings, greaterThan(0));
      final done = luminaBundlePricing(bundle, items);
      expect(done.allOwned, isTrue);
      expect(done.bundlePrice, 0);
    }
  });

  group('LuminaRepository', () {
    test('buys a bundle after buying one item separately', () async {
      final account = FakeLuminaAccount(balance: 4000);
      final lumina = open(account);
      await lumina.refresh();
      final bundle = kLuminaBundles.first;
      final firstItem = bundle.items.first.id;
      final fullPrice = lumina.bundlePricing(bundle).bundlePrice;
      expect(
        await lumina.buy(firstItem, lumina.priceOf(firstItem)!),
        LuminaPurchase.bought,
      );
      final restPricing = lumina.bundlePricing(bundle);
      expect(restPricing.ownedCount, 1);
      expect(restPricing.bundlePrice, lessThan(fullPrice));
      expect(
        await lumina.buyBundle(bundle, restPricing.bundlePrice),
        LuminaPurchase.bought,
      );
      expect(lumina.bundlePricing(bundle).allOwned, isTrue);
      for (final item in bundle.items) {
        expect(lumina.owns(item.id), isTrue);
      }
      expect(
        account.balance,
        4000 - kLuminaPrices[firstItem]! - restPricing.bundlePrice,
      );
    });

    test('buys, and remembers it without the server', () async {
      final account = FakeLuminaAccount();
      final lumina = open(account);
      await lumina.refresh();
      expect(lumina.wallet!.balance, 1000);
      expect(
        await lumina.buy('beanie', lumina.priceOf('beanie')!),
        LuminaPurchase.bought,
      );
      expect(lumina.wallet!.balance, 1000 - kLuminaPrices['beanie']!);
      await lumina.saved;

      account.offline = true;
      final again = open(account);
      await again.refresh();
      expect(again.owns('beanie'), isTrue);
      expect(again.confirmed, isFalse);
    });

    test('shows the new price when it changed', () async {
      final account = FakeLuminaAccount();
      final lumina = open(account);
      await lumina.refresh();
      account.prices['beanie'] = 900;
      expect(
        await lumina.buy('beanie', kLuminaPrices['beanie']!),
        LuminaPurchase.priceChanged,
      );
      expect(lumina.priceOf('beanie'), 900);
      expect(lumina.owns('beanie'), isFalse);
      expect(account.balance, 1000);
    });

    test('an answer from before a purchase does not undo it', () async {
      final account = FakeLuminaAccount();
      final lumina = open(account);
      await lumina.refresh();
      final held = Completer<void>();
      account.delay = held.future;
      final refresh = lumina.refresh();
      await pumpEventQueue();
      await lumina.buy('beanie', kLuminaPrices['beanie']!);
      held.complete();
      await refresh;
      expect(lumina.owns('beanie'), isTrue);
    });

    test('says why it could not buy', () async {
      final account = FakeLuminaAccount(balance: 10);
      final lumina = open(account);
      expect(
        await lumina.buy('beanie', kLuminaPrices['beanie']!),
        LuminaPurchase.tooLittle,
      );
      account.offline = true;
      expect(
        await lumina.buy('beanie', kLuminaPrices['beanie']!),
        LuminaPurchase.failed,
      );
    });

    test('never shows one account what another owns', () async {
      final account = FakeLuminaAccount(owned: ['beanie']);
      final lumina = open(account);
      await lumina.refresh();
      expect(lumina.owns('beanie'), isTrue);
      account.signIn(null);
      expect(lumina.owns('beanie'), isFalse);
      expect(lumina.signedIn, isFalse);
      final asked = account.asked;
      await lumina.refresh();
      expect(account.asked, asked, reason: 'nothing is asked signed out');

      account.offline = true;
      account.signIn('b@example.com');
      await pumpEventQueue();
      await lumina.saved;
      expect(lumina.wallet, isNull);
    });
  });

  group('the purchase dialog', () {
    Future<bool?> Function() show(WidgetTester tester, LuminaRepository r) {
      bool? bought;
      return () async {
        await tester.pumpWidget(
          LuminaScope(
            repository: r,
            child: MaterialApp(
              theme: LumaTheme.dark,
              localizationsDelegates: L.localizationsDelegates,
              supportedLocales: L.supportedLocales,
              home: Builder(
                builder: (context) => TextButton(
                  onPressed: () async => bought = await showLuminaPurchase(
                    context,
                    item: 'crown',
                    name: 'Crown',
                    what: 'what',
                    picture: const SizedBox(),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        return bought;
      };
    }

    Future<LuminaRepository> ready(
      WidgetTester tester,
      FakeLuminaAccount account,
    ) async {
      // Real files don't get along with the test's own time.
      final lumina = LuminaRepository(
        account,
        file: () async => throw const FileSystemException(),
      );
      await lumina.refresh();
      return lumina;
    }

    testWidgets('says what is left and then buys', (tester) async {
      final account = FakeLuminaAccount();
      await show(tester, await ready(tester, account))();
      expect(find.text('Epic'), findsOneWidget);
      expect(find.text('You have 1,000, and 500 after this.'), findsOneWidget);
      await tester.tap(find.text('Buy for 500'));
      await tester.pumpAndSettle();
      expect(account.owned, {'crown'});
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('offers packs when there is too little', (tester) async {
      final account = FakeLuminaAccount(balance: 120);
      await show(tester, await ready(tester, account))();
      expect(find.text('You need 380 more Lumina.'), findsOneWidget);
      expect(find.textContaining('Buy for'), findsNothing);
      await tester.ensureVisible(find.text(r'$2 · Buy'));
      await tester.tap(find.text(r'$2 · Buy'));
      await tester.pumpAndSettle();
      expect(find.textContaining("You can't buy Lumina yet"), findsOneWidget);
    });

    testWidgets('asks to sign in without an account', (tester) async {
      final account = FakeLuminaAccount(email: null);
      await show(tester, await ready(tester, account))();
      expect(
        find.text('Sign in to your luma account to use Lumina.'),
        findsOneWidget,
      );
      expect(find.textContaining('Buy for'), findsNothing);
      expect(account.asked, 0);
    });
  });
}
