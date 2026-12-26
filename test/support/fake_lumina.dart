import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:luma/lumina/lumina_bundles.dart';
import 'package:luma/lumina/lumina_prices.dart';
import 'package:luma/lumina/lumina_repository.dart';
import 'package:luma/sync/sync_api.dart';

/// Stands in for the server: keeps a balance and sells at [prices].
class FakeLuminaAccount extends ChangeNotifier implements LuminaAccount {
  FakeLuminaAccount({
    this.balance = 1000,
    Iterable<String> owned = const [],
    this.email = 'a@example.com',
  }) : owned = {...owned};

  int balance;
  final Set<String> owned;
  Map<String, int> prices = {...kLuminaPrices};
  bool offline = false;
  int asked = 0;

  /// Holds back the answer about the balance.
  Future<void>? delay;

  @override
  String? email;

  @override
  bool get serverReady => email != null;

  void signIn(String? address) {
    email = address;
    notifyListeners();
  }

  Map<String, dynamic> get _wallet => {
    'balance': balance,
    'monthly': 500,
    'nextAtMs': DateTime(2027, 1, 1).millisecondsSinceEpoch,
    'owned': owned.toList(),
    'prices': prices,
  };

  void _reach() {
    asked++;
    if (offline) throw const SocketException('offline');
  }

  @override
  Future<Map<String, dynamic>> luminaWallet() async {
    _reach();
    final answer = _wallet;
    await delay;
    return answer;
  }

  @override
  Future<Map<String, dynamic>> buyWithLumina(String item, int price) async {
    _reach();
    if (owned.contains(item)) return _wallet;
    Never refuse(int status, String code) =>
        throw SyncApiException(status, code, code, extra: {'wallet': _wallet});
    if (prices[item] != price) refuse(409, 'price_changed');
    if (balance < price) refuse(402, 'not_enough_lumina');
    balance -= price;
    owned.add(item);
    return _wallet;
  }

  @override
  Future<Map<String, dynamic>> buyBundleWithLumina(
    String bundleId,
    int price,
  ) async {
    _reach();
    final bundle = luminaBundleById(bundleId);
    Never refuse(int status, String code) =>
        throw SyncApiException(status, code, code, extra: {'wallet': _wallet});
    if (bundle == null) refuse(404, 'unknown_item');
    final pricing = luminaBundlePricing(bundle, owned, prices: prices);
    if (pricing.allOwned) return _wallet;
    if (pricing.bundlePrice != price) refuse(409, 'price_changed');
    if (balance < price) refuse(402, 'not_enough_lumina');
    balance -= price;
    for (final item in bundle.items) {
      owned.add(item.id);
    }
    return _wallet;
  }
}
