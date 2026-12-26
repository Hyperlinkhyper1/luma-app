import 'dart:convert';
import 'dart:io';

import 'lumina_bundles.dart';
import 'lumina_prices.dart';
import 'util.dart';

export 'lumina_bundles.dart';
export 'lumina_prices.dart';

/// Lumina each plan gets at the start of every month. Mirrors
/// `Plan.monthlyLumina` in lib/account/plan.dart: change both.
const kPlanMonthlyLumina = <String, int>{
  'core': 100,
  'orbit': 500,
  'nova': 1200,
};

int monthlyLuminaForPlan(String planId) =>
    kPlanMonthlyLumina[planId] ?? kPlanMonthlyLumina['core']!;

/// Lumina bought on its own. There is no payment provider yet, so the
/// operator gives a paid pack from the dashboard's Products tab. The app
/// lists the same packs in lib/account/plan.dart: change both.
class LuminaPack {
  const LuminaPack(this.id, this.amount, this.priceCents);

  final String id;
  final int amount;
  final int priceCents;
}

const kLuminaPacks = <LuminaPack>[
  LuminaPack('lumina_500', 500, 200),
  LuminaPack('lumina_1200', 1200, 400),
  LuminaPack('lumina_2500', 2500, 750),
  LuminaPack('lumina_5200', 5200, 1400),
];

/// The most one gift from the dashboard may be, so a slipped key can't hand
/// out a fortune.
const kLuminaMaxGift = 1000000;

enum LuminaBuyResult { bought, alreadyOwned, unknownItem, priceChanged, tooLittle }

class _Wallet {
  _Wallet({
    required this.month,
    this.balance = 0,
    this.monthGiven = 0,
    Map<String, int>? owned,
  }) : owned = owned ?? {};

  int balance;

  /// The last month (see [_monthOf]) this account got its plan's Lumina for,
  /// and how much of it.
  int month;
  int monthGiven;

  /// What was paid for each item, by id.
  final Map<String, int> owned;

  Map<String, dynamic> toJson() => {
        'balance': balance,
        'month': month,
        'monthGiven': monthGiven,
        'owned': owned,
      };

  static _Wallet? fromJson(Object? raw) {
    if (raw is! Map || raw['month'] is! num) return null;
    int intOf(Object? v) => v is num ? v.toInt() : 0;
    return _Wallet(
      balance: intOf(raw['balance']),
      month: intOf(raw['month']),
      monthGiven: intOf(raw['monthGiven']),
      owned: {
        if (raw['owned'] case final Map owned)
          for (final e in owned.entries) e.key as String: intOf(e.value),
      },
    );
  }
}

/// Months counted from year 0, in UTC, so every account's month turns over at
/// the same moment.
int _monthOf(DateTime at) {
  final utc = at.toUtc();
  return utc.year * 12 + utc.month - 1;
}

/// Everyone's Lumina and what they bought with it, kept in `lumina.json`.
///
/// Nothing runs at the turn of a month: an account's Lumina is added when it
/// is next looked at ([settle]), including for months it was not opened.
class LuminaStore {
  LuminaStore(String dataDir, {DateTime Function()? now})
      : _file = File('$dataDir/lumina.json'),
        _now = now ?? DateTime.now {
    _load();
  }

  final File _file;
  final DateTime Function() _now;
  final Map<String, _Wallet> _wallets = {};
  final AsyncLock _lock = AsyncLock();

  void _load() {
    if (!_file.existsSync()) return;
    try {
      final decoded = jsonDecode(_file.readAsStringSync()) as Map;
      for (final e in decoded.entries) {
        final wallet = _Wallet.fromJson(e.value);
        if (wallet != null) _wallets[e.key as String] = wallet;
      }
    } catch (e) {
      // People paid for what is in here, so it is kept for repair instead of
      // being written over by the next purchase.
      final aside = '${_file.path}.unreadable-'
          '${DateTime.now().millisecondsSinceEpoch}';
      stderr.writeln('[luma] could not read ${_file.path}, moved to $aside: $e');
      _wallets.clear();
      _file.renameSync(aside);
    }
  }

  Future<void> _save() => atomicWriteString(_file.path,
      jsonEncode({for (final e in _wallets.entries) e.key: e.value.toJson()}));

  int balanceOf(String userId) => _wallets[userId]?.balance ?? 0;

  bool owns(String userId, String itemId) =>
      _wallets[userId]?.owned.containsKey(itemId) ?? false;

  List<String> ownedBy(String userId) =>
      _wallets[userId]?.owned.keys.toList() ?? const [];

  /// When the next monthly Lumina arrives.
  DateTime get nextMonth {
    final now = _now().toUtc();
    return DateTime.utc(now.year, now.month + 1);
  }

  /// Adds the plan's Lumina for this month and any month since the last look.
  /// A better plan halfway through a month gets the difference; a lesser one
  /// takes nothing back. True when something was added.
  bool _settle(String userId, String planId) {
    final month = _monthOf(_now());
    final monthly = monthlyLuminaForPlan(planId);
    final wallet = _wallets[userId] ??= _Wallet(month: month);
    var added = 0;
    if (month > wallet.month) {
      added = monthly * (month - wallet.month - 1);
      wallet
        ..month = month
        ..monthGiven = 0;
    }
    if (month == wallet.month && monthly > wallet.monthGiven) {
      added += monthly - wallet.monthGiven;
      wallet.monthGiven = monthly;
    }
    wallet.balance += added;
    return added > 0;
  }

  /// Brings [userId]'s monthly Lumina up to date for [planId]. Call it with
  /// the old plan before a plan changes, so earlier months are paid at that
  /// plan, and with the new one after.
  Future<void> settle(String userId, String planId) =>
      _lock.synchronized(() async {
        if (_settle(userId, planId)) await _save();
      });

  /// Buys [itemId] for good. [expectedPrice] is what the app showed: when the
  /// price is no longer that, nothing is bought.
  Future<LuminaBuyResult> buy(
          String userId, String planId, String itemId, int expectedPrice) =>
      _lock.synchronized(() async {
        final price = kLuminaPrices[itemId];
        if (price == null) return LuminaBuyResult.unknownItem;
        final settled = _settle(userId, planId);
        final wallet = _wallets[userId]!;
        final result = wallet.owned.containsKey(itemId)
            ? LuminaBuyResult.alreadyOwned
            : price != expectedPrice
                ? LuminaBuyResult.priceChanged
                : wallet.balance < price
                    ? LuminaBuyResult.tooLittle
                    : LuminaBuyResult.bought;
        if (result == LuminaBuyResult.bought) {
          wallet.balance -= price;
          wallet.owned[itemId] = price;
        }
        if (settled || result == LuminaBuyResult.bought) await _save();
        return result;
      });

  /// Buys every unowned item in [bundleId] together at the discounted bundle
  /// price. Owning items already lowers the remaining price proportionally.
  Future<LuminaBuyResult> buyBundle(
          String userId, String planId, String bundleId, int expectedPrice) =>
      _lock.synchronized(() async {
        final bundle = luminaBundleById(bundleId);
        if (bundle == null) return LuminaBuyResult.unknownItem;
        final settled = _settle(userId, planId);
        final wallet = _wallets[userId]!;
        final pricing = luminaBundlePricing(bundle, wallet.owned.keys);
        final price = pricing.bundlePrice;
        final result = pricing.allOwned
            ? LuminaBuyResult.alreadyOwned
            : price != expectedPrice
                ? LuminaBuyResult.priceChanged
                : wallet.balance < price
                    ? LuminaBuyResult.tooLittle
                    : LuminaBuyResult.bought;
        if (result == LuminaBuyResult.bought) {
          wallet.balance -= price;
          for (final item in bundle.items) {
            if (!wallet.owned.containsKey(item.id)) {
              final itemPrice = kLuminaPrices[item.id] ?? 0;
              wallet.owned[item.id] = pricing.remainingOriginalPrice > 0
                  ? (itemPrice * price / pricing.remainingOriginalPrice).round()
                  : 0;
            }
          }
        }
        if (settled || result == LuminaBuyResult.bought) await _save();
        return result;
      });

  /// Gives [amount] Lumina, or takes it back when negative, down to an empty
  /// wallet at most. Returns how much really changed.
  Future<int> give(String userId, String planId, int amount) =>
      _lock.synchronized(() async {
        _settle(userId, planId);
        final wallet = _wallets[userId]!;
        final change = amount < -wallet.balance ? -wallet.balance : amount;
        wallet.balance += change;
        await _save();
        return change;
      });

  Future<void> deleteUser(String userId) => _lock.synchronized(() async {
        if (_wallets.remove(userId) != null) await _save();
      });
}
