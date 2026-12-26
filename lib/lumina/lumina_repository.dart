import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../sync/sync_api.dart';
import 'lumina_bundles.dart';
import 'lumina_prices.dart';

/// What [LuminaRepository] needs from the account, which is [SyncService] in
/// the app.
abstract interface class LuminaAccount implements Listenable {
  bool get serverReady;
  String? get email;
  Future<Map<String, dynamic>> luminaWallet();
  Future<Map<String, dynamic>> buyWithLumina(String item, int price);
  Future<Map<String, dynamic>> buyBundleWithLumina(String bundle, int price);
}

/// An account's Lumina as the server last told it.
@immutable
class LuminaWallet {
  const LuminaWallet({
    required this.balance,
    required this.monthly,
    required this.next,
    required this.owned,
    this.prices = kLuminaPrices,
  });

  factory LuminaWallet.fromJson(Map<String, dynamic> json) => LuminaWallet(
    balance: (json['balance'] as num).toInt(),
    monthly: (json['monthly'] as num).toInt(),
    next: DateTime.fromMillisecondsSinceEpoch(
      (json['nextAtMs'] as num).toInt(),
    ),
    owned: (json['owned'] as List).cast<String>().toSet(),
    prices: {
      for (final MapEntry(:key, :value) in (json['prices'] as Map).entries)
        key as String: (value as num).toInt(),
    },
  );

  final int balance;

  /// What the plan adds every month, and when it does so next.
  final int monthly;
  final DateTime next;
  final Set<String> owned;
  final Map<String, int> prices;

  Map<String, Object> toJson() => {
    'balance': balance,
    'monthly': monthly,
    'nextAtMs': next.millisecondsSinceEpoch,
    'owned': owned.toList(),
    'prices': prices,
  };
}

enum LuminaPurchase { bought, tooLittle, priceChanged, failed }

/// Lumina, the moon coin that buys cosmetics and emotes. The server keeps the
/// balance and who owns what; this only shows it and asks to buy.
///
/// The last answer is kept on disk, so what someone bought stays theirs
/// offline.
class LuminaRepository extends ChangeNotifier {
  LuminaRepository(this._account, {Future<File> Function()? file})
    : _file = file ?? _defaultFile {
    _account.addListener(_onAccount);
    _email = _signedInEmail;
    _restoring = _restore();
  }

  static Future<File> _defaultFile() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}${Platform.pathSeparator}lumina.json');
  }

  final LuminaAccount _account;
  final Future<File> Function() _file;
  String? _email;
  LuminaWallet? _wallet;
  bool _confirmed = false;
  bool _loading = false;
  bool _disposed = false;
  int _purchases = 0;
  Future<void> _pendingWrite = Future.value();
  Future<void> _restoring = Future.value();

  String? get _signedInEmail => _account.serverReady ? _account.email : null;

  bool get signedIn => _email != null;
  bool get loading => _loading;

  /// Null while signed out, and until the first answer.
  LuminaWallet? get wallet => _wallet;

  /// The server itself said what is owned since luma started, so what is not
  /// in there really isn't.
  bool get confirmed => _confirmed;

  /// Done once the last answer is on disk.
  Future<void> get saved => _pendingWrite;

  bool owns(String item) => _wallet?.owned.contains(item) ?? false;

  int? priceOf(String item) => (_wallet?.prices ?? kLuminaPrices)[item];

  LuminaBundlePricing bundlePricing(LuminaBundle bundle) => luminaBundlePricing(
    bundle,
    _wallet?.owned ?? const <String>{},
    prices: _wallet?.prices ?? kLuminaPrices,
  );

  void _onAccount() {
    final email = _signedInEmail;
    if (email == _email) return;
    _email = email;
    _wallet = null;
    _confirmed = false;
    notifyListeners();
    if (email == null) return;
    _restoring = _restore();
    unawaited(refresh());
  }

  Future<void> _restore() async {
    final email = _email;
    if (email == null) return;
    try {
      final file = await _file();
      if (!await file.exists()) return;
      final json = jsonDecode(await file.readAsString());
      if (json is! Map<String, dynamic> || json['email'] != email) return;
      final wallet = LuminaWallet.fromJson(
        json['wallet'] as Map<String, dynamic>,
      );
      if (_disposed || email != _email || _wallet != null) return;
      _wallet = wallet;
      notifyListeners();
    } catch (_) {
      // The next answer from the server writes it again.
    }
  }

  void _use(Map<String, dynamic> json, String email) {
    final wallet = LuminaWallet.fromJson(json);
    if (_disposed || email != _email) return;
    _wallet = wallet;
    _confirmed = true;
    final saved = jsonEncode({'email': email, 'wallet': wallet.toJson()});
    _pendingWrite = _pendingWrite.then((_) async {
      try {
        final target = await _file();
        final fresh = File('${target.path}.tmp');
        await fresh.writeAsString(saved, flush: true);
        await fresh.rename(target.path);
      } catch (_) {
        // Only what an offline start shows is lost.
      }
    });
  }

  /// Asks the server for the balance. This is also what makes it add a new
  /// month's Lumina.
  Future<void> refresh() async {
    final email = _email;
    if (email == null || _loading) return;
    _loading = true;
    notifyListeners();
    try {
      await _restoring;
      final purchases = _purchases;
      final answer = await _account.luminaWallet();
      // One from before a purchase would take the new item away again.
      if (purchases == _purchases) _use(answer, email);
    } catch (_) {
      // What was known stays.
    } finally {
      _loading = false;
      if (!_disposed) notifyListeners();
    }
    if (!_disposed && _email != null && _email != email) await refresh();
  }

  /// Buys [item] at [price], the one the user agreed to. The server takes
  /// nothing for something already owned, so trying again is safe.
  Future<LuminaPurchase> buy(String item, int price) async {
    final email = _email;
    if (email == null) return LuminaPurchase.failed;
    _purchases++;
    try {
      _use(await _account.buyWithLumina(item, price), email);
      return owns(item) ? LuminaPurchase.bought : LuminaPurchase.failed;
    } on SyncApiException catch (e) {
      if (e.extra?['wallet'] case final Map<String, dynamic> wallet) {
        _use(wallet, email);
      }
      return switch (e.code) {
        'not_enough_lumina' => LuminaPurchase.tooLittle,
        'price_changed' => LuminaPurchase.priceChanged,
        _ => LuminaPurchase.failed,
      };
    } catch (_) {
      return LuminaPurchase.failed;
    } finally {
      if (!_disposed) notifyListeners();
    }
  }

  /// Buys every unowned item in [bundle] at [price], the one the user agreed
  /// to. Already owning everything costs nothing and returns bought.
  Future<LuminaPurchase> buyBundle(LuminaBundle bundle, int price) async {
    final email = _email;
    if (email == null) return LuminaPurchase.failed;
    _purchases++;
    try {
      _use(await _account.buyBundleWithLumina(bundle.id, price), email);
      return bundle.items.every((item) => owns(item.id))
          ? LuminaPurchase.bought
          : LuminaPurchase.failed;
    } on SyncApiException catch (e) {
      if (e.extra?['wallet'] case final Map<String, dynamic> wallet) {
        _use(wallet, email);
      }
      return switch (e.code) {
        'not_enough_lumina' => LuminaPurchase.tooLittle,
        'price_changed' => LuminaPurchase.priceChanged,
        _ => LuminaPurchase.failed,
      };
    } catch (_) {
      return LuminaPurchase.failed;
    } finally {
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _account.removeListener(_onAccount);
    super.dispose();
  }
}
