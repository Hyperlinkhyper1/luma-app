import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/wardrobe/game_shop.dart';
import 'package:luma/lumina/lumina_prices.dart';
import 'package:luma/lumina/lumina_repository.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

import 'support/fake_lumina.dart';

class _SupportPaths extends PathProviderPlatform {
  _SupportPaths(this.path);
  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}

final _sep = Platform.pathSeparator;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory support;
  late FakeLuminaAccount account;
  late LuminaRepository lumina;
  late GameShop shop;

  setUp(() async {
    support = Directory.systemTemp.createTempSync('luma-shop-');
    final previous = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _SupportPaths(support.path);
    account = FakeLuminaAccount(balance: 500);
    lumina = LuminaRepository(
      account,
      file: () async => File('${support.path}${_sep}lumina.json'),
    );
    shop = GameShop();
    addTearDown(() async {
      shop.detach();
      await shop.settled;
      lumina.dispose();
      await lumina.saved;
      PathProviderPlatform.instance = previous;
      support.deleteSync(recursive: true);
    });
    await lumina.refresh();
  });

  Future<File> file(String name) async =>
      File('${(await GameShop.folder()).path}$_sep$name');

  Future<Map<String, dynamic>?> wallet() async {
    await shop.settled;
    final saved = await file('wallet.json');
    return saved.existsSync()
        ? jsonDecode(saved.readAsStringSync()) as Map<String, dynamic>
        : null;
  }

  var asked = 0;

  /// Leaves a request like the game and waits for the answer. Null when there
  /// is none.
  Future<String?> ask(Map<String, Object> request, {DateTime? at}) async {
    final id = 'request ${asked++}';
    final fresh = await file('request.json.tmp');
    fresh.writeAsStringSync(
      jsonEncode({
        ...request,
        'id': id,
        'at': (at ?? DateTime.now()).millisecondsSinceEpoch,
      }),
    );
    await fresh.rename((await file('request.json')).path);
    for (var i = 0; i < 40; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 25));
      final answer = await file('answer.json');
      if (!answer.existsSync()) continue;
      final json = jsonDecode(answer.readAsStringSync()) as Map;
      if (json['id'] == id) return json['result'] as String;
    }
    return null;
  }

  Future<String?> buy(String item, int price, {DateTime? at}) =>
      ask({'item': item, 'price': price}, at: at);

  test('without a game there is no folder and nothing is written', () async {
    await shop.attach(lumina);
    await shop.settled;
    expect((await GameShop.folder()).existsSync(), isFalse);
  });

  test('the game sees the balance and the prices, and only those', () async {
    await shop.attach(lumina);
    await shop.forGame();
    expect(await wallet(), {'balance': 500, 'prices': kLuminaPrices});
  });

  test('buys at the price the player agreed to', () async {
    await shop.attach(lumina);
    await shop.forGame();
    final price = kLuminaPrices['top_hat']!;
    expect(await buy('top_hat', price - 1), 'price_changed');
    expect(account.owned, isEmpty);
    expect(await buy('top_hat', price), 'bought');
    expect(account.owned, {'top_hat'});
    expect((await wallet())!['balance'], 500 - price);

    expect(await buy('top_hat', price), 'bought');
    expect(account.balance, 500 - price, reason: 'nothing is paid twice');
    expect(await buy('crown', kLuminaPrices['crown']!), 'too_little');
    expect(await buy('no_such_thing', 1), 'failed');
    expect(account.owned, {'top_hat'});
  });

  test('a request that was left behind buys nothing', () async {
    await shop.attach(lumina);
    await shop.forGame();
    final old = DateTime.now().subtract(const Duration(minutes: 1));
    expect(await buy('cap', kLuminaPrices['cap']!, at: old), isNull);
    expect(account.owned, isEmpty);
    expect((await file('request.json')).existsSync(), isFalse);
  });

  test('something that is no request does no harm', () async {
    await shop.attach(lumina);
    await shop.forGame();
    (await file('request.json')).writeAsStringSync('not a request');
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await shop.settled;
    expect(await buy('cap', kLuminaPrices['cap']!), 'bought');
  });

  test('opening the shop asks the server for the balance', () async {
    await shop.attach(lumina);
    await shop.forGame();
    account.balance = 900;
    expect(await ask({}), 'bought');
    expect((await wallet())!['balance'], 900);
  });

  test('signing out takes the wallet away and buys nothing', () async {
    await shop.attach(lumina);
    await shop.forGame();
    expect(await wallet(), isNotNull);
    account.signIn(null);
    expect(await wallet(), isNull);
    final before = account.asked;
    expect(await buy('cap', kLuminaPrices['cap']!), 'failed');
    expect(account.asked, before, reason: 'the gate is shut');
  });

  test('a luma that starts later sells to a game that already runs', () async {
    await (await GameShop.folder()).create(recursive: true);
    await shop.attach(lumina);
    await shop.settled;
    expect(await buy('cap', kLuminaPrices['cap']!), 'bought');
  });
}
