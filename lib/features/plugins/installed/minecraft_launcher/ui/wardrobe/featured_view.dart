import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../../../app/smooth_scroll.dart';
import '../../../../../../app/widgets.dart';
import '../../../../../../l10n/app_localizations.dart';
import '../../../../../../lumina/lumina_bundles.dart';
import '../../../../../../lumina/lumina_coin.dart';
import '../../../../../../lumina/lumina_dialogs.dart';
import '../../../../../../lumina/lumina_prices.dart';
import '../../../../../../lumina/lumina_rarity.dart';
import '../../../../../../lumina/lumina_repository.dart';
import '../../../../../../lumina/lumina_scope.dart';
import '../../../../../../theme/luma_theme.dart';
import '../../../game_tools/minecraft/data/skin_model.dart';
import '../../logic/wardrobe/avatar_model.dart';
import '../../logic/wardrobe/avatar_rasterizer.dart';
import '../../logic/wardrobe/cosmetic_catalogue.dart';
import '../../logic/wardrobe/cosmetics.dart';
import '../../logic/wardrobe/emotes.dart';
import '../../logic/wardrobe/wardrobe_mannequin.dart';
import '../../logic/wardrobe/wardrobe_store.dart';
import '../launcher_kit.dart';
import 'avatar_view.dart';
import 'cosmetics_view.dart';
import 'emotes_view.dart';
import 'wardrobe_kit.dart';

const _kPopularEmoteIds = <String>[
  'wave',
  'groove',
  'backflip',
  'dab',
  'kick_dance',
  'robot',
  'twirl',
  'cheer',
];

const _kPopularCosmeticIds = <String>[
  'wizard_hat',
  'dragon_wings',
  'kitsune_mask',
  'baby_dragon',
  'aurora_cape',
  'mini_planet',
  'stained_glass_wings',
  'twin_katanas',
];

String bundleLabel(L t, String bundleId) => switch (bundleId) {
  'frost_warden' => t.mcBundleFrostWarden,
  'crimson_knight' => t.mcBundleCrimsonKnight,
  'starlight' => t.mcBundleStarlight,
  'woodland_spirit' => t.mcBundleWoodlandSpirit,
  _ => bundleId,
};

/// The Essential-inspired Featured tab: hero bundles with a side panel to buy
/// any piece separately, followed by popular emotes and clothing.
class FeaturedView extends StatelessWidget {
  const FeaturedView({
    super.key,
    required this.catalogue,
    required this.store,
    required this.query,
    required this.onWorn,
    required this.onTryItem,
    required this.onTryBundle,
    required this.playing,
    required this.onPlay,
    required this.padding,
    this.mannequin,
  });

  final CosmeticCatalogue catalogue;
  final WardrobeStore store;
  final String query;
  final ValueChanged<Cosmetic> onWorn;
  final ValueChanged<(Cosmetic, WornItem)?> onTryItem;
  final void Function(String name, List<(Cosmetic, WornItem)> items) onTryBundle;
  final String? playing;
  final ValueChanged<Emote?> onPlay;
  final EdgeInsets padding;
  final Mannequin? mannequin;

  static Mannequin? _cachedFor;
  static AvatarModel? _cachedModel;

  static AvatarModel _emoteModelFor(Mannequin mannequin) {
    if (_cachedFor == mannequin && _cachedModel != null) {
      return _cachedModel!;
    }
    _cachedFor = mannequin;
    return _cachedModel = AvatarModel(
      skin: mannequin.skin,
      slim: mannequin.slim,
    );
  }

  bool _bundleMatches(LuminaBundle bundle, L t, String language, String search) {
    if (search.isEmpty) return true;
    if (bundleLabel(t, bundle.id).toLowerCase().contains(search)) return true;
    for (final item in bundle.items) {
      final cosmetic = catalogue.cosmetic(item.id);
      if (cosmetic == null) continue;
      if (cosmetic.nameIn(language).toLowerCase().contains(search) ||
          cosmetic.nameIn('en').toLowerCase().contains(search)) {
        return true;
      }
    }
    return false;
  }

  bool _cosmeticMatches(Cosmetic cosmetic, String language, String search) =>
      search.isEmpty ||
      cosmetic.nameIn(language).toLowerCase().contains(search) ||
      cosmetic.nameIn('en').toLowerCase().contains(search);

  bool _emoteMatches(Emote emote, String language, String search) =>
      search.isEmpty ||
      emote.nameIn(language).toLowerCase().contains(search) ||
      emote.nameIn('en').toLowerCase().contains(search);

  Future<void> _buyItem(
    BuildContext context,
    Cosmetic cosmetic,
    String variant,
  ) async {
    final t = L.of(context);
    final name = cosmetic.nameIn(catalogueLanguage(context));
    final bought = await showLuminaPurchase(
      context,
      item: cosmetic.id,
      name: name,
      what: t.luminaBuyCosmetic,
      picture: CosmeticPicture(
        catalogue: catalogue,
        cosmetic: cosmetic,
        variant: variant,
        mannequin: mannequin,
        moving: true,
      ),
    );
    if (!bought || !context.mounted) return;
    store.wear(cosmetic, variant);
    onWorn(cosmetic);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(t.luminaBought(name))));
  }

  Future<void> _buyEmote(
    BuildContext context,
    Emote emote,
    AvatarModel model,
  ) async {
    final t = L.of(context);
    final name = emote.nameIn(catalogueLanguage(context));
    final bought = await showLuminaPurchase(
      context,
      item: emote.id,
      name: name,
      what: t.luminaBuyEmote,
      picture: EmotePicture(emote: emote, model: model, hovering: true),
    );
    if (!bought) return;
    store.addToWheel(emote.id);
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(t.luminaBought(name))));
  }

  Future<void> _buyBundle(
    BuildContext context,
    LuminaBundle bundle,
    List<(Cosmetic, String)> resolved,
  ) async {
    final t = L.of(context);
    final language = catalogueLanguage(context);
    final name = bundleLabel(t, bundle.id);
    final bought = await showLuminaBundlePurchase(
      context,
      bundle: bundle,
      name: name,
      itemNames: [for (final (cosmetic, _) in resolved) cosmetic.nameIn(language)],
      picture: BundlePreviewPicture(
        catalogue: catalogue,
        items: resolved,
        mannequin: mannequin,
        moving: true,
      ),
    );
    if (!bought || !context.mounted) return;
    store.wearAll(resolved);
    if (resolved.isNotEmpty) onWorn(resolved.first.$1);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(t.mcBundleBought(name))));
  }

  void _wearBundle(
    BuildContext context,
    List<(Cosmetic, String)> resolved,
  ) {
    store.wearAll(resolved);
    if (resolved.isNotEmpty) onWorn(resolved.first.$1);
  }

  void _toggleEmoteOnWheel(BuildContext context, Emote emote, bool on) {
    if (on) {
      store.removeFromWheel(emote.id);
    } else if (!store.addToWheel(emote.id)) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(L.of(context).mcEmoteWheelFull)));
    }
  }

  List<(Cosmetic, String)> _resolveBundle(LuminaBundle bundle) => [
    for (final item in bundle.items)
      if (catalogue.cosmetic(item.id) case final Cosmetic cosmetic)
        (cosmetic, cosmetic.variantOr(item.variant)),
  ];

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final language = catalogueLanguage(context);
    final search = query.trim().toLowerCase();
    final lumina = LuminaScope.maybeOf(context);
    final topBundles = [
      for (final b in kLuminaBundles)
        if (b.featured && _bundleMatches(b, t, language, search)) b,
    ];
    final moreBundles = [
      for (final b in kLuminaBundles)
        if (!b.featured && _bundleMatches(b, t, language, search)) b,
    ];
    final popularEmotes = [
      for (final id in _kPopularEmoteIds)
        if (catalogue.emote(id) case final Emote emote)
          if (_emoteMatches(emote, language, search)) emote,
    ];
    final popularCosmetics = [
      for (final id in _kPopularCosmeticIds)
        if (catalogue.cosmetic(id) case final Cosmetic cosmetic)
          if (_cosmeticMatches(cosmetic, language, search)) cosmetic,
    ];
    final empty =
        topBundles.isEmpty &&
        moreBundles.isEmpty &&
        popularEmotes.isEmpty &&
        popularCosmetics.isEmpty;

    return ValueListenableBuilder<McSkin>(
      valueListenable: wardrobeMannequin,
      builder: (context, skin, _) {
        final emoteModel = _emoteModelFor(mannequin ?? (skin: skin, slim: false));
        return ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            final worn = store.value.active.worn;
            final wheel = store.value.wheel;
            return SmoothScroll(
              child: CustomScrollView(
                key: const ValueKey('featured'),
                slivers: [
                  if (empty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: LumaEmptyState(
                        icon: Icons.search_off_rounded,
                        title: t.mcWardrobeNothingFound,
                      ),
                    )
                  else ...[
                    if (topBundles.isNotEmpty) ...[
                      SliverPadding(
                        padding: padding.copyWith(top: 4, bottom: 14),
                        sliver: SliverToBoxAdapter(
                          child: _SectionDivider(t.mcFeaturedTopBundles),
                        ),
                      ),
                      _bundleSliver(
                        context,
                        topBundles,
                        worn,
                      ),
                    ],
                    if (popularEmotes.isNotEmpty) ...[
                      SliverPadding(
                        padding: padding.copyWith(top: 26, bottom: 14),
                        sliver: SliverToBoxAdapter(
                          child: _SectionDivider(t.mcFeaturedPopularEmotes),
                        ),
                      ),
                      SliverPadding(
                        padding: padding.copyWith(top: 0, bottom: 0),
                        sliver: SliverGrid.builder(
                          gridDelegate: wardrobeGrid,
                          itemCount: popularEmotes.length,
                          itemBuilder: (context, i) {
                            final emote = popularEmotes[i];
                            final on = wheel.contains(emote.id);
                            final active = playing == emote.id;
                            final forSale =
                                !on && !(lumina?.owns(emote.id) ?? false);
                            final itemPrice =
                                lumina?.priceOf(emote.id) ??
                                kLuminaPrices[emote.id];
                            return WardrobeCard(
                              key: ValueKey('featured_emote_${emote.id}'),
                              name: emote.nameIn(language),
                              selected: on,
                              action: on ? t.mcEmoteOffWheel : t.mcEmoteOnWheel,
                              actionIcon: on
                                  ? Icons.check_rounded
                                  : Icons.add_rounded,
                              price: !forSale ? null : itemPrice,
                              rarity: itemPrice == null
                                  ? null
                                  : luminaRarityForPrice(itemPrice),
                              onAction: forSale
                                  ? () => _buyEmote(context, emote, emoteModel)
                                  : () => _toggleEmoteOnWheel(
                                      context,
                                      emote,
                                      on,
                                    ),
                              onTap: () => onPlay(active ? null : emote),
                              picture: (hovering) => EmotePicture(
                                emote: emote,
                                model: emoteModel,
                                hovering: hovering,
                              ),
                              corner: EmotePlayBadge(playing: active),
                            );
                          },
                        ),
                      ),
                    ],
                    if (moreBundles.isNotEmpty) ...[
                      SliverPadding(
                        padding: padding.copyWith(top: 26, bottom: 14),
                        sliver: SliverToBoxAdapter(
                          child: _SectionDivider(t.mcFeaturedMoreBundles),
                        ),
                      ),
                      _bundleSliver(
                        context,
                        moreBundles,
                        worn,
                      ),
                    ],
                    if (popularCosmetics.isNotEmpty) ...[
                      SliverPadding(
                        padding: padding.copyWith(top: 26, bottom: 14),
                        sliver: SliverToBoxAdapter(
                          child: _SectionDivider(t.mcFeaturedPopularCosmetics),
                        ),
                      ),
                      SliverPadding(
                        padding: padding.copyWith(top: 0, bottom: 0),
                        sliver: SliverGrid.builder(
                          gridDelegate: wardrobeGrid,
                          itemCount: popularCosmetics.length,
                          itemBuilder: (context, i) {
                            final cosmetic = popularCosmetics[i];
                            final inPlace = worn[cosmetic.slot];
                            final isWorn = inPlace?.id == cosmetic.id;
                            final variant = cosmetic.variantOr(
                              isWorn ? inPlace!.variant : null,
                            );
                            final item = WornItem(cosmetic.id, variant);
                            final forSale =
                                !isWorn && !(lumina?.owns(cosmetic.id) ?? false);
                            final itemPrice =
                                lumina?.priceOf(cosmetic.id) ??
                                kLuminaPrices[cosmetic.id];
                            return WardrobeCard(
                              key: ValueKey('featured_item_${cosmetic.id}'),
                              name: cosmetic.nameIn(language),
                              selected: isWorn,
                              action: isWorn
                                  ? t.mcWardrobeTakeOff
                                  : t.mcWardrobeWear,
                              actionIcon: isWorn
                                  ? Icons.check_rounded
                                  : Icons.add_rounded,
                              price: !forSale ? null : itemPrice,
                              rarity: itemPrice == null
                                  ? null
                                  : luminaRarityForPrice(itemPrice),
                              onAction: forSale
                                  ? () => _buyItem(context, cosmetic, variant)
                                  : () {
                                      if (isWorn) {
                                        store.takeOff(cosmetic.slot);
                                      } else {
                                        store.wear(cosmetic, variant);
                                        onWorn(cosmetic);
                                      }
                                    },
                              onTap: forSale
                                  ? () => onTryItem((cosmetic, item))
                                  : null,
                              picture: (hovering) => CosmeticPicture(
                                catalogue: catalogue,
                                cosmetic: cosmetic,
                                variant: variant,
                                offset: isWorn ? inPlace!.offset : 0,
                                mannequin: mannequin,
                                moving: hovering,
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                    SliverToBoxAdapter(
                      child: SizedBox(height: padding.bottom),
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _bundleSliver(
    BuildContext context,
    List<LuminaBundle> bundles,
    Map<CosmeticSlot, WornItem> worn,
  ) {
    final t = L.of(context);
    return SliverPadding(
      padding: padding.copyWith(top: 0, bottom: 0),
      sliver: SliverToBoxAdapter(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final twoUp = bundles.length > 1 && constraints.maxWidth >= 900;
            const gap = 14.0;
            final maxItems = bundles.fold<int>(
              0,
              (m, b) => math.max(m, b.items.length),
            );
            final rowHeight = (maxItems * 48.0 + 62.0).clamp(312.0, 380.0);
            Widget buildCard(LuminaBundle bundle) {
              final resolved = _resolveBundle(bundle);
              return _BundleCard(
                key: ValueKey('bundle_${bundle.id}'),
                bundle: bundle,
                name: bundleLabel(t, bundle.id),
                resolved: resolved,
                catalogue: catalogue,
                worn: worn,
                mannequin: mannequin,
                rowHeight: rowHeight,
                onTryBundle: () => onTryBundle(
                  bundleLabel(t, bundle.id),
                  [
                    for (final (cosmetic, variant) in resolved)
                      (cosmetic, WornItem(cosmetic.id, variant)),
                  ],
                ),
                onTryItem: (cosmetic, variant) =>
                    onTryItem((cosmetic, WornItem(cosmetic.id, variant))),
                onBuyBundle: () => _buyBundle(context, bundle, resolved),
                onWearBundle: () => _wearBundle(context, resolved),
                onBuyItem: (cosmetic, variant) =>
                    _buyItem(context, cosmetic, variant),
                onToggleItem: (cosmetic, variant, isWorn) {
                  if (isWorn) {
                    store.takeOff(cosmetic.slot);
                  } else {
                    store.wear(cosmetic, variant);
                    onWorn(cosmetic);
                  }
                },
              );
            }

            if (!twoUp) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < bundles.length; i++) ...[
                    if (i > 0) const SizedBox(height: gap),
                    buildCard(bundles[i]),
                  ],
                ],
              );
            }
            return Column(
              children: [
                for (var i = 0; i < bundles.length; i += 2) ...[
                  if (i > 0) const SizedBox(height: gap),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: buildCard(bundles[i])),
                      const SizedBox(width: gap),
                      if (i + 1 < bundles.length)
                        Expanded(child: buildCard(bundles[i + 1]))
                      else
                        const Expanded(child: SizedBox()),
                    ],
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

/// A centered section heading flanked by crisp divider lines, matching
/// Essential's Featured showcase rhythm in Luma's typography.
class _SectionDivider extends StatelessWidget {
  const _SectionDivider(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final line = Expanded(
      child: Container(
        height: 1,
        color: luma.border.withValues(alpha: 0.7),
      ),
    );
    return Row(
      children: [
        line,
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Text(
            text,
            style: TextStyle(
              color: luma.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.2,
            ),
          ),
        ),
        line,
      ],
    );
  }
}

/// A showcase bundle card with a big Essential-style 3D preview on the left
/// (or top on narrow screens) and a "Buy separately" item list right on its
/// side so users can purchase individual pieces without buying the whole set.
class _BundleCard extends StatefulWidget {
  const _BundleCard({
    super.key,
    required this.bundle,
    required this.name,
    required this.resolved,
    required this.catalogue,
    required this.worn,
    required this.rowHeight,
    required this.onTryBundle,
    required this.onTryItem,
    required this.onBuyBundle,
    required this.onWearBundle,
    required this.onBuyItem,
    required this.onToggleItem,
    this.mannequin,
  });

  final LuminaBundle bundle;
  final String name;
  final List<(Cosmetic, String)> resolved;
  final CosmeticCatalogue catalogue;
  final Map<CosmeticSlot, WornItem> worn;
  final Mannequin? mannequin;
  final double rowHeight;
  final VoidCallback onTryBundle;
  final void Function(Cosmetic cosmetic, String variant) onTryItem;
  final VoidCallback onBuyBundle;
  final VoidCallback onWearBundle;
  final void Function(Cosmetic cosmetic, String variant) onBuyItem;
  final void Function(Cosmetic cosmetic, String variant, bool isWorn)
  onToggleItem;

  @override
  State<_BundleCard> createState() => _BundleCardState();
}

class _BundleCardState extends State<_BundleCard> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final lumina = LuminaScope.maybeOf(context);
    final accent = Color(widget.bundle.accentHex);
    final pricing =
        lumina?.bundlePricing(widget.bundle) ??
        luminaBundlePricing(widget.bundle, const <String>{});
    final border = _hovering
        ? Color.alphaBlend(accent.withValues(alpha: 0.65), luma.border)
        : Color.alphaBlend(accent.withValues(alpha: 0.3), luma.border);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: Material(
        color: luma.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: border, width: 1.2),
        ),
        clipBehavior: Clip.antiAlias,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final horizontal = constraints.maxWidth >= 420;
            final hero = _hero(context, t, pricing, accent, horizontal);
            final side = _sidePanel(context, t, pricing, lumina, accent);
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (horizontal)
                  SizedBox(
                    height: widget.rowHeight,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: hero),
                        Container(
                          width: 1,
                          color: luma.border.withValues(alpha: 0.7),
                        ),
                        SizedBox(
                          width: (constraints.maxWidth * 0.46).clamp(
                            196.0,
                            248.0,
                          ),
                          child: side,
                        ),
                      ],
                    ),
                  )
                else ...[
                  SizedBox(height: 270, child: hero),
                  Container(
                    height: 1,
                    color: luma.border.withValues(alpha: 0.7),
                  ),
                  side,
                ],
                Container(height: 4, color: accent),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _hero(
    BuildContext context,
    L t,
    LuminaBundlePricing pricing,
    Color accent,
    bool horizontal,
  ) {
    final luma = context.luma;
    final dark = luma.background.computeLuminance() < 0.25;
    final badgeFg = accent.computeLuminance() > 0.45
        ? const Color(0xFF0E1117)
        : Colors.white;
    return Material(
      color: luma.background,
      child: InkWell(
        onTap: widget.onTryBundle,
        child: Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0, -0.15),
                  radius: 1.05,
                  colors: [
                    Color.alphaBlend(
                      accent.withValues(alpha: dark ? 0.30 : 0.18),
                      luma.background,
                    ),
                    luma.background,
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 18, bottom: 72),
              child: BundlePreviewPicture(
                catalogue: widget.catalogue,
                items: widget.resolved,
                mannequin: widget.mannequin,
                moving: _hovering,
              ),
            ),
            // Top-left Essential-style SAVE badge (or Owned badge).
            Positioned(
              top: 10,
              left: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 4.5,
                ),
                decoration: BoxDecoration(
                  color: pricing.allOwned ? luma.surface : accent,
                  borderRadius: BorderRadius.circular(8),
                  border: pricing.allOwned
                      ? Border.all(color: accent.withValues(alpha: 0.6))
                      : null,
                  boxShadow: pricing.allOwned
                      ? null
                      : [
                          BoxShadow(
                            color: accent.withValues(alpha: 0.35),
                            blurRadius: 10,
                            offset: const Offset(0, 2),
                          ),
                        ],
                ),
                child: pricing.allOwned
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.check_rounded, size: 14, color: accent),
                          const SizedBox(width: 4),
                          Text(
                            t.mcBundleOwned,
                            style: TextStyle(
                              color: accent,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ],
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            t.mcBundleSave(
                              luminaNumber(context, pricing.savings),
                            ),
                            style: TextStyle(
                              color: badgeFg,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.35,
                            ),
                          ),
                          const SizedBox(width: 5),
                          const LuminaCoin(size: 13),
                        ],
                      ),
              ),
            ),
            // Bottom title, crossed-out original price, discounted price, action.
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 22, 12, 10),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      luma.background.withValues(alpha: 0.88),
                      luma.background.withValues(alpha: 0.96),
                    ],
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      widget.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: horizontal ? 15 : 14.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: pricing.allOwned
                              ? Text(
                                  t.mcBundleItemCount(
                                    pricing.ownedCount,
                                    pricing.totalCount,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: luma.textMuted,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                )
                              : Wrap(
                                  spacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    if (pricing.savings > 0)
                                      Text(
                                        luminaNumber(
                                          context,
                                          pricing.remainingOriginalPrice,
                                        ),
                                        style: TextStyle(
                                          color: luma.textMuted,
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          decoration:
                                              TextDecoration.lineThrough,
                                          decorationColor: luma.textMuted,
                                        ),
                                      ),
                                    LuminaAmount(
                                      pricing.bundlePrice,
                                      size: 15,
                                    ),
                                  ],
                                ),
                        ),
                        const SizedBox(width: 8),
                        _BundleActionButton(
                          label: pricing.allOwned
                              ? t.mcBundleWearAll
                              : pricing.partiallyOwned
                              ? t.mcBundleBuyRemaining
                              : t.mcBundleBuy,
                          color: accent,
                          filled: !pricing.allOwned,
                          onTap: pricing.allOwned
                              ? widget.onWearBundle
                              : widget.onBuyBundle,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sidePanel(
    BuildContext context,
    L t,
    LuminaBundlePricing pricing,
    LuminaRepository? lumina,
    Color accent,
  ) {
    final luma = context.luma;
    final language = catalogueLanguage(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  t.mcBundleBuySeparately,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: luma.surfaceHover,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${pricing.ownedCount}/${pricing.totalCount}',
                  style: TextStyle(
                    color: pricing.allOwned ? accent : luma.textMuted,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),
        Container(height: 1, color: luma.border.withValues(alpha: 0.5)),
        for (var i = 0; i < widget.resolved.length; i++) ...[
          if (i > 0)
            Container(height: 1, color: luma.border.withValues(alpha: 0.35)),
          _buildItemRow(
            context,
            t,
            language,
            widget.resolved[i].$1,
            widget.resolved[i].$2,
            lumina,
          ),
        ],
      ],
    );
  }

  Widget _buildItemRow(
    BuildContext context,
    L t,
    String language,
    Cosmetic cosmetic,
    String variant,
    LuminaRepository? lumina,
  ) {
    final luma = context.luma;
    final inPlace = widget.worn[cosmetic.slot];
    final isWorn = inPlace?.id == cosmetic.id;
    final isOwned = lumina?.owns(cosmetic.id) ?? false;
    final forSale = !isWorn && !isOwned;
    final itemPrice =
        lumina?.priceOf(cosmetic.id) ?? kLuminaPrices[cosmetic.id];
    final rarity = itemPrice == null ? null : luminaRarityForPrice(itemPrice);
    final rarityColor = rarity == null ? luma.border : luminaRarityColor(luma, rarity);
    final brand = launcherBrand(luma);

    return Material(
      color: isWorn ? brand.fill.withValues(alpha: 0.08) : Colors.transparent,
      child: InkWell(
        onTap: () => widget.onTryItem(cosmetic, variant),
        child: SizedBox(
          height: 47,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: luma.background,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: rarityColor.withValues(alpha: 0.45),
                    ),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        luma.background,
                        rarityColor.withValues(alpha: 0.14),
                      ],
                    ),
                  ),
                  child: CosmeticPicture(
                    catalogue: widget.catalogue,
                    cosmetic: cosmetic,
                    variant: variant,
                    mannequin: widget.mannequin,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        cosmetic.nameIn(language),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: luma.textPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Row(
                        children: [
                          Container(
                            width: 5.5,
                            height: 5.5,
                            decoration: BoxDecoration(
                              color: rarityColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              slotLabel(t, cosmetic.slot),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: luma.textMuted,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Material(
                  key: ValueKey('bundle_${widget.bundle.id}_item_${cosmetic.id}'),
                  color: isWorn
                      ? brand.fill.withValues(alpha: 0.16)
                      : luma.surfaceHover.withValues(alpha: 0.85),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                    side: BorderSide(
                      color: isWorn
                          ? brand.fill.withValues(alpha: 0.5)
                          : luma.border.withValues(alpha: 0.6),
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: forSale
                        ? () => widget.onBuyItem(cosmetic, variant)
                        : () => widget.onToggleItem(cosmetic, variant, isWorn),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      child: forSale && itemPrice != null
                          ? LuminaAmount(itemPrice, size: 11.5)
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  isWorn
                                      ? Icons.check_rounded
                                      : Icons.add_rounded,
                                  size: 13,
                                  color: isWorn ? brand.fill : luma.textPrimary,
                                ),
                                const SizedBox(width: 2),
                                Text(
                                  isWorn ? t.mcWardrobeWorn : t.mcWardrobeWear,
                                  style: TextStyle(
                                    color: isWorn
                                        ? brand.fill
                                        : luma.textPrimary,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BundleActionButton extends StatelessWidget {
  const _BundleActionButton({
    required this.label,
    required this.color,
    required this.filled,
    required this.onTap,
  });

  final String label;
  final Color color;
  final bool filled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final fg = filled
        ? (color.computeLuminance() > 0.45
              ? const Color(0xFF0E1117)
              : Colors.white)
        : luma.textPrimary;
    return Material(
      color: filled ? color : luma.surfaceHover,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(9),
        side: filled
            ? BorderSide.none
            : BorderSide(color: luma.border.withValues(alpha: 0.7)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6.5),
          child: Text(
            label,
            maxLines: 1,
            style: TextStyle(
              color: fg,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}

/// Renders the entire bundle outfit on the player or mannequin in 3D.
class BundlePreviewPicture extends StatefulWidget {
  const BundlePreviewPicture({
    super.key,
    required this.catalogue,
    required this.items,
    this.mannequin,
    this.moving = false,
  });

  final CosmeticCatalogue catalogue;
  final List<(Cosmetic, String)> items;
  final Mannequin? mannequin;
  final bool moving;

  @override
  State<BundlePreviewPicture> createState() => _BundlePreviewPictureState();
}

class _BundlePreviewPictureState extends State<BundlePreviewPicture> {
  List<WornCosmetic>? _worn;
  AvatarModel? _model;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    wardrobeMannequin.addListener(_mannequinLoaded);
    _load();
  }

  static bool _sameItems(
    List<(Cosmetic, String)> a,
    List<(Cosmetic, String)> b,
  ) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].$1.id != b[i].$1.id || a[i].$2 != b[i].$2) return false;
    }
    return true;
  }

  @override
  void didUpdateWidget(BundlePreviewPicture old) {
    super.didUpdateWidget(old);
    if (!_sameItems(old.items, widget.items)) {
      _load();
    } else if (old.mannequin != widget.mannequin) {
      _rebuildModel();
    }
  }

  @override
  void dispose() {
    wardrobeMannequin.removeListener(_mannequinLoaded);
    super.dispose();
  }

  void _mannequinLoaded() {
    if (widget.mannequin == null) _rebuildModel();
  }

  void _rebuildModel() {
    final worn = _worn;
    if (!mounted || worn == null) return;
    setState(() {
      _model = AvatarModel(
        skin: widget.mannequin?.skin ?? wardrobeMannequin.value,
        slim: widget.mannequin?.slim ?? false,
        worn: worn,
      );
    });
  }

  Future<void> _load() async {
    final generation = ++_generation;
    final worn = <WornCosmetic>[];
    for (final (cosmetic, variant) in widget.items) {
      final texture = await widget.catalogue.texture(cosmetic, variant);
      if (!mounted || generation != _generation) return;
      worn.add(WornCosmetic(cosmetic, texture));
    }
    _worn = worn;
    _rebuildModel();
  }

  @override
  Widget build(BuildContext context) {
    final model = _model;
    if (model == null) return const SizedBox.expand();
    final hasWide = widget.items.any(
      (e) =>
          e.$1.slot == CosmeticSlot.wings ||
          e.$1.slot == CosmeticSlot.aura ||
          e.$1.slot == CosmeticSlot.pet,
    );
    return AvatarView(
      model: model,
      camera: AvatarCamera(
        yaw: 0.52,
        pitch: 0.14,
        lookAt: const Vec3(0, 18.2, 0),
        span: hasWide ? 56 : 48,
      ),
      moving: widget.moving,
    );
  }
}
