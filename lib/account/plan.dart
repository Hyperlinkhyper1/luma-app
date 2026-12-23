import '../l10n/current_l.dart';
import 'loyalty.dart';

/// A displayable plan tier. The selected plan's [storageMb] is the server-side
/// sync storage quota this plan grants — how much of the user's synced data
/// the luma server will hold for this account, enforced server-side (see
/// `kPlanQuotaBytes` in `server/lib/store.dart`). It has nothing to do with
/// how much purely local data sits on this device; selecting a plan is the
/// only thing that changes today, since there's no billing yet.
class Plan {
  const Plan({
    required this.id,
    required this.name,
    required this.shortName,
    required this.storageMb,
    required this.maxSyncCollections,
    required this.maxFamilyMembers,
    required this.monthlyPriceCents,
    required this.monthlyLumina,
  });

  final String id;
  final String name;

  /// Short label for tight spaces (nav rail badge, phone "More" sheet row).
  final String shortName;

  /// Server-side sync storage quota, in megabytes, this plan grants — how
  /// much of what's actually synced to the luma server counts against the
  /// account, enforced server-side. Unrelated to how much purely local data
  /// (never synced) sits on this device.
  final int storageMb;

  /// How many features (besides the always-on Settings sync) this plan may
  /// sync to the server at once. Null means unlimited. Enforced in
  /// `SyncService.enableCollection`.
  final int? maxSyncCollections;

  /// How many people (including the owner) may belong to one family at once.
  /// Enforced server-side (see kFamilyMemberLimit in server/lib/family_store.dart,
  /// which must stay in sync with this).
  final int maxFamilyMembers;

  /// List price per month, in cents. Zero for the free plan.
  final int monthlyPriceCents;

  /// Lumina, the coin cosmetics cost, this plan adds every month. The server
  /// (kPlanMonthlyLumina in server/lib/lumina.dart) is what hands it out;
  /// keep the two in step.
  final int monthlyLumina;

  bool get isPaid => monthlyPriceCents > 0;

  /// What this plan costs per month with the loyalty discount applied when
  /// [loyal]: [kLoyaltyDiscountCents] off a paid plan, never below zero.
  int priceCentsFor({required bool loyal}) {
    if (!loyal || !isPaid) return monthlyPriceCents;
    final cents = monthlyPriceCents - kLoyaltyDiscountCents;
    return cents < 0 ? 0 : cents;
  }

  String get priceLabel => priceLabelFor(loyal: false);

  String priceLabelFor({required bool loyal}) {
    if (!isPaid) return currentL.planPriceFree;
    return currentL.planPricePerMonth(
      formatPlanCents(priceCentsFor(loyal: loyal)),
    );
  }

  String get blurb => switch (id) {
        'orbit' => currentL.planOrbitBlurb,
        'nova' => currentL.planNovaBlurb,
        _ => currentL.planCoreBlurb,
      };

  List<String> get features {
    final t = currentL;
    return switch (id) {
      'orbit' => [
          t.planFeatureSyncUpTo(maxSyncCollections ?? 0),
          t.planFeatureOrbitAirline,
          t.planFeatureOrbitCs2,
          t.planFeatureOrbitSftp,
          t.planFeatureOrbitGroceries,
          t.planFeatureOrbitCoffee,
          t.planFeatureOrbitAutumn,
          t.planFeatureFamilyRoom(maxFamilyMembers),
          t.planFeatureAiOrbit,
          t.planFeatureLumina(monthlyLumina),
          t.planFeatureStorage(storageMb),
        ],
      'nova' => [
          t.planFeatureNovaEverythingSync,
          t.planFeatureNovaAssistant,
          t.planFeatureNovaGallery,
          t.planFeatureNovaClassroom,
          t.planFeatureNovaEverythingOrbit,
          t.planFeatureFamilyRoom(maxFamilyMembers),
          t.planFeatureAiNova,
          t.planFeatureLumina(monthlyLumina),
          t.planFeatureStorage(storageMb),
        ],
      _ => [
          t.planFeatureSyncUpTo(maxSyncCollections ?? 0),
          t.planFeatureEveryPlugin,
          t.planFeatureFamilyRoom(maxFamilyMembers),
          t.planFeatureAiCoreExchange,
          t.planFeatureLumina(monthlyLumina),
          t.planFeatureStorage(storageMb),
        ],
    };
  }

  /// Whether picking this plan requires redeeming an access code (see
  /// [SettingsController.redeemPlanCode]). False for the free default plan.
  bool get requiresCode => id != 'core';
}

const kPlans = <Plan>[
  Plan(
    id: 'core',
    name: 'Core',
    shortName: 'Core',
    storageMb: 5,
    maxSyncCollections: 3,
    maxFamilyMembers: 4,
    monthlyPriceCents: 0,
    monthlyLumina: 100,
  ),
  Plan(
    id: 'orbit',
    name: 'Orbit',
    shortName: 'Orbit',
    storageMb: 15,
    maxSyncCollections: 5,
    maxFamilyMembers: 6,
    monthlyPriceCents: 400,
    monthlyLumina: 500,
  ),
  Plan(
    id: 'nova',
    name: 'Nova',
    shortName: 'Nova',
    storageMb: 30,
    maxSyncCollections: null,
    maxFamilyMembers: 12,
    monthlyPriceCents: 800,
    monthlyLumina: 1200,
  ),
];

/// Whole dollars without a fraction ("4"), otherwise two decimals ("3.50").
String formatPlanCents(int cents) => cents % 100 == 0
    ? '${cents ~/ 100}'
    : (cents / 100).toStringAsFixed(2);

Plan planById(String id) => kPlans.firstWhere(
      (p) => p.id == id,
      orElse: () => kPlans.first,
    );

/// Plan tiers, lowest first. The single source of truth for "is this plan at
/// least X" — [themeStyleUnlocked] and `SyncService` both defer to this
/// rather than keeping their own copy of the ordering.
int planTierIndex(String? id) => switch (id) {
      'nova' => 2,
      'orbit' => 1,
      _ => 0,
    };

/// Whether [planId] is at or above [minPlanId]. A null [minPlanId] means the
/// thing is free, so every plan clears it; Nova clears everything Orbit does.
bool planAtLeast(String? planId, String? minPlanId) =>
    minPlanId == null || planTierIndex(planId) >= planTierIndex(minPlanId);

/// A one-time pack of extra Luma AI tokens. Credits never expire and are only
/// used once the plan's own 5-hour or weekly budget runs out. The server
/// (kAiCreditPacks in server/lib/ai_usage_store.dart) is the source of truth
/// for what each pack grants; keep the two lists in step.
class AiCreditPack {
  const AiCreditPack({
    required this.id,
    required this.tokens,
    required this.priceCents,
  });

  final String id;
  final int tokens;
  final int priceCents;

  String get tokensLabel => tokens % 1000000 == 0
      ? '${tokens ~/ 1000000}M'
      : '${tokens / 1000000}M';

  String get priceLabel => priceCents % 100 == 0
      ? '\$${priceCents ~/ 100}'
      : '\$${(priceCents / 100).toStringAsFixed(2)}';
}

const kAiCreditPacks = <AiCreditPack>[
  AiCreditPack(id: 'credits_1m', tokens: 1000000, priceCents: 200),
  AiCreditPack(id: 'credits_2_5m', tokens: 2500000, priceCents: 400),
  AiCreditPack(id: 'credits_5m', tokens: 5000000, priceCents: 750),
  AiCreditPack(id: 'credits_10m', tokens: 10000000, priceCents: 1400),
];

/// Lumina bought on its own; it never expires. kLuminaPacks in
/// server/lib/lumina.dart lists the same packs; keep the two in step.
class LuminaPack {
  const LuminaPack({
    required this.id,
    required this.amount,
    required this.priceCents,
  });

  final String id;
  final int amount;
  final int priceCents;

  String get priceLabel => '\$${formatPlanCents(priceCents)}';
}

const kLuminaPacks = <LuminaPack>[
  LuminaPack(id: 'lumina_500', amount: 500, priceCents: 200),
  LuminaPack(id: 'lumina_1200', amount: 1200, priceCents: 400),
  LuminaPack(id: 'lumina_2500', amount: 2500, priceCents: 750),
  LuminaPack(id: 'lumina_5200', amount: 5200, priceCents: 1400),
];
