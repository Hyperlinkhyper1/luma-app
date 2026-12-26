import 'package:flutter/material.dart';

import '../../../../../../app/smooth_scroll.dart';
import '../../../../../../app/widgets.dart';
import '../../../../../../l10n/app_localizations.dart';
import '../../../../../../lumina/lumina_dialogs.dart';
import '../../../../../../lumina/lumina_prices.dart';
import '../../../../../../lumina/lumina_rarity.dart';
import '../../../../../../lumina/lumina_scope.dart';
import '../../../../../../theme/luma_theme.dart';
import '../../logic/wardrobe/avatar_model.dart';
import '../../logic/wardrobe/cosmetic_catalogue.dart';
import '../../logic/wardrobe/cosmetics.dart';
import '../../logic/wardrobe/wardrobe_mannequin.dart';
import '../../logic/wardrobe/wardrobe_store.dart';
import '../../logic/wardrobe/wardrobe_views.dart';
import '../instance_actions.dart';
import 'avatar_view.dart';
import 'wardrobe_kit.dart';

/// Everything there is to wear, by place, with a tap to put it on. What is not
/// bought yet goes on the stand to try, and has its price on the card.
class CosmeticsView extends StatefulWidget {
  const CosmeticsView({
    super.key,
    required this.catalogue,
    required this.store,
    required this.query,
    required this.onWorn,
    required this.trying,
    required this.onTry,
    required this.padding,
    this.mannequin,
  });

  final CosmeticCatalogue catalogue;
  final WardrobeStore store;
  final String query;

  /// Something was put on, so the stand can turn that side to the user.
  final ValueChanged<Cosmetic> onWorn;

  /// What the stand shows without it being bought.
  final WornItem? trying;

  /// Tries something on, or with null stops.
  final ValueChanged<(Cosmetic, WornItem)?> onTry;
  final EdgeInsets padding;

  /// The player, or null for [wardrobeMannequin].
  final Mannequin? mannequin;

  @override
  State<CosmeticsView> createState() => _CosmeticsViewState();
}

class _CosmeticsViewState extends State<CosmeticsView> {
  /// Null shows every place.
  CosmeticSlot? _slot;
  LuminaRarity? _rarity;
  bool _wornOnly = false;
  bool _ownedOnly = false;

  /// The colour picked on a card that is not worn yet.
  final _picked = <String, String>{};

  /// The hand picked on a card of gloves that are not worn yet, null for both.
  final _hands = <String, GloveHand?>{};

  /// The vertical offset picked on a movable face item that is not worn yet.
  final _offsets = <String, double>{};

  bool _matches(Cosmetic cosmetic, String language, L t, LuminaRarity? rarity) {
    final query = widget.query.trim().toLowerCase();
    return query.isEmpty ||
        cosmetic.nameIn(language).toLowerCase().contains(query) ||
        cosmetic.nameIn('en').toLowerCase().contains(query) ||
        (rarity != null &&
            (luminaRarityLabel(t, rarity).toLowerCase().contains(query) ||
                luminaRarityEnglish(rarity).contains(query)));
  }

  void _toggle(Cosmetic cosmetic, WornItem item, bool worn) {
    if (worn) {
      if (cosmetic.movable) _offsets[cosmetic.id] = item.offset;
      widget.store.takeOff(cosmetic.slot);
      return;
    }
    widget.store.wear(
      cosmetic,
      item.variant,
      hand: item.hand,
      offset: item.offset,
    );
    widget.onWorn(cosmetic);
  }

  void _pick(Cosmetic cosmetic, WornItem item, bool worn) {
    final offset = cosmetic.clampOffset(item.offset);
    final next = WornItem(
      item.id,
      item.variant,
      hand: item.hand,
      offset: offset,
    );
    setState(() {
      _picked[cosmetic.id] = next.variant;
      _hands[cosmetic.id] = next.hand;
      if (cosmetic.movable) _offsets[cosmetic.id] = offset;
    });
    if (worn) {
      widget.store.wear(
        cosmetic,
        next.variant,
        hand: next.hand,
        offset: next.offset,
      );
    } else if (widget.trying?.id == cosmetic.id) {
      widget.onTry((cosmetic, next));
    }
  }

  void _nudge(Cosmetic cosmetic, String variant, GloveHand? hand, double by) {
    final inPlace = widget.store.value.active.worn[cosmetic.slot];
    final worn = inPlace?.id == cosmetic.id;
    final current = worn ? inPlace!.offset : (_offsets[cosmetic.id] ?? 0);
    final next = ((current + by) * 100).roundToDouble() / 100;
    _pick(
      cosmetic,
      WornItem(cosmetic.id, variant, hand: hand, offset: next),
      worn,
    );
  }

  Future<void> _buy(Cosmetic cosmetic, WornItem item) async {
    final t = L.of(context);
    final name = cosmetic.nameIn(catalogueLanguage(context));
    final bought = await showLuminaPurchase(
      context,
      item: cosmetic.id,
      name: name,
      what: t.luminaBuyCosmetic,
      picture: CosmeticPicture(
        catalogue: widget.catalogue,
        cosmetic: cosmetic,
        variant: item.variant,
        hand: item.hand,
        offset: item.offset,
        mannequin: widget.mannequin,
        moving: true,
      ),
    );
    if (!bought || !mounted) return;
    widget.store.wear(
      cosmetic,
      item.variant,
      hand: item.hand,
      offset: item.offset,
    );
    widget.onWorn(cosmetic);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(t.luminaBought(name))));
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final language = catalogueLanguage(context);
    final lumina = LuminaScope.maybeOf(context);
    bool owned(Cosmetic cosmetic) => lumina?.owns(cosmetic.id) ?? false;
    int priceOf(Cosmetic cosmetic) =>
        lumina?.priceOf(cosmetic.id) ?? kLuminaPrices[cosmetic.id] ?? 0;
    LuminaRarity rarityOf(Cosmetic cosmetic) =>
        luminaRarityForPrice(priceOf(cosmetic));
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final worn = widget.store.value.active.worn;
        final shown = [
          for (final slot in CosmeticSlot.values)
            if (_slot == null || _slot == slot)
              (
                slot,
                [
                  for (final cosmetic in widget.catalogue.cosmetics)
                    if (cosmetic.slot == slot &&
                        (_rarity == null || rarityOf(cosmetic) == _rarity) &&
                        _matches(cosmetic, language, t, rarityOf(cosmetic)) &&
                        (!_ownedOnly || owned(cosmetic)) &&
                        (!_wornOnly || worn[slot]?.id == cosmetic.id))
                      cosmetic,
                ]..sort((a, b) {
                  final byRarity = rarityOf(a).index.compareTo(
                    rarityOf(b).index,
                  );
                  return byRarity != 0
                      ? byRarity
                      : priceOf(a).compareTo(priceOf(b));
                }),
              ),
        ].where((group) => group.$2.isNotEmpty).toList();
        return SmoothScroll(
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: widget.padding.copyWith(top: 0, bottom: 0),
                sliver: SliverToBoxAdapter(child: _filters(t, worn.length)),
              ),
              if (shown.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _wornOnly && worn.isEmpty
                      ? LumaEmptyState(
                          icon: Icons.checkroom_rounded,
                          title: t.mcWardrobeEmptyOutfit,
                          subtitle: t.mcWardrobeEmptyOutfitHint,
                        )
                      : _ownedOnly && !widget.catalogue.cosmetics.any(owned)
                      ? LumaEmptyState(
                          icon: Icons.nightlight_round,
                          title: t.luminaNothingOwned,
                        )
                      : LumaEmptyState(
                          icon: Icons.search_off_rounded,
                          title: t.mcWardrobeNothingFound,
                        ),
                )
              else if (_wornOnly)
                _grid([for (final (_, group) in shown) ...group], language)
              else
                for (final (slot, group) in shown) ...[
                  SliverPadding(
                    padding: widget.padding.copyWith(top: 20, bottom: 12),
                    sliver: SliverToBoxAdapter(
                      child: WardrobeHeading(slotLabel(t, slot)),
                    ),
                  ),
                  _grid(group, language),
                ],
              SliverToBoxAdapter(
                child: SizedBox(height: widget.padding.bottom),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _filters(L t, int wornCount) {
    void show(
      CosmeticSlot? slot, {
      bool worn = false,
      bool owned = false,
      bool clearRarity = false,
    }) => setState(() {
      _slot = slot;
      _wornOnly = worn;
      _ownedOnly = owned;
      if (clearRarity) _rarity = null;
    });
    return Padding(
      padding: EdgeInsets.only(bottom: _wornOnly ? 16 : 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              McChip(
                label: t.commonAll,
                selected:
                    _slot == null &&
                    !_wornOnly &&
                    !_ownedOnly &&
                    _rarity == null,
                onTap: () => show(null, clearRarity: true),
              ),
              McChip(
                label: wornCount == 0
                    ? t.mcWardrobeWorn
                    : '${t.mcWardrobeWorn} · $wornCount',
                selected: _wornOnly,
                onTap: () => show(null, worn: true),
              ),
              McChip(
                label: t.luminaOwned,
                selected: _ownedOnly,
                onTap: () => show(null, owned: true),
              ),
              for (final slot in CosmeticSlot.values)
                McChip(
                  label: slotLabel(t, slot),
                  selected: _slot == slot,
                  onTap: () => show(slot),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final rarity in LuminaRarity.values)
                _RarityChip(
                  rarity: rarity,
                  selected: _rarity == rarity,
                  onTap: () => setState(
                    () => _rarity = _rarity == rarity ? null : rarity,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _grid(List<Cosmetic> cosmetics, String language) => SliverPadding(
    padding: widget.padding.copyWith(top: 0, bottom: 0),
    sliver: SliverGrid.builder(
      gridDelegate: wardrobeGrid,
      itemCount: cosmetics.length,
      itemBuilder: (context, i) {
        final t = L.of(context);
        final lumina = LuminaScope.maybeOf(context);
        final cosmetic = cosmetics[i];
        final inPlace = widget.store.value.active.worn[cosmetic.slot];
        final worn = inPlace?.id == cosmetic.id;
        final variant = cosmetic.variantOr(
          worn ? inPlace!.variant : _picked[cosmetic.id],
        );
        final hand = worn ? inPlace!.hand : _hands[cosmetic.id];
        final forSale = !worn && !(lumina?.owns(cosmetic.id) ?? false);
        final offset = !cosmetic.movable || forSale
            ? 0.0
            : cosmetic.clampOffset(
                worn ? inPlace!.offset : (_offsets[cosmetic.id] ?? 0),
              );
        final item = WornItem(
          cosmetic.id,
          variant,
          hand: hand,
          offset: offset,
        );
        final trying = widget.trying?.id == cosmetic.id;
        final itemPrice =
            lumina?.priceOf(cosmetic.id) ?? kLuminaPrices[cosmetic.id];
        return WardrobeCard(
          key: ValueKey(cosmetic.id),
          name: cosmetic.nameIn(language),
          selected: worn,
          action: worn ? t.mcWardrobeTakeOff : t.mcWardrobeWear,
          actionIcon: worn ? Icons.check_rounded : Icons.add_rounded,
          price: !forSale ? null : itemPrice,
          rarity: itemPrice == null ? null : luminaRarityForPrice(itemPrice),
          onAction: forSale
              ? () => _buy(cosmetic, item)
              : () => _toggle(cosmetic, item, worn),
          onTap: forSale
              ? () => widget.onTry(trying ? null : (cosmetic, item))
              : null,
          picture: (hovering) => CosmeticPicture(
            catalogue: widget.catalogue,
            cosmetic: cosmetic,
            variant: variant,
            hand: hand,
            offset: offset,
            mannequin: widget.mannequin,
            moving: hovering,
          ),
          bottom: cosmetic.slot == CosmeticSlot.gloves
              ? _HandPicker(
                  picked: hand,
                  onPick: (h) => _pick(
                    cosmetic,
                    WornItem(cosmetic.id, variant, hand: h, offset: offset),
                    worn,
                  ),
                )
              : cosmetic.movable && !forSale
              ? _FaceHeightPicker(
                  offset: offset,
                  range: cosmetic.shift!,
                  onStep: (by) => _nudge(cosmetic, variant, hand, by),
                  onReset: () => _pick(
                    cosmetic,
                    WornItem(cosmetic.id, variant, hand: hand),
                    worn,
                  ),
                )
              : null,
          corner: cosmetic.variants.length < 2
              ? null
              : _Swatches(
                  variants: cosmetic.variants,
                  picked: variant,
                  onPick: (v) => _pick(
                    cosmetic,
                    WornItem(cosmetic.id, v, hand: hand, offset: offset),
                    worn,
                  ),
                ),
        );
      },
    ),
  );
}

/// The colours something comes in, under one another.
class _Swatches extends StatelessWidget {
  const _Swatches({
    required this.variants,
    required this.picked,
    required this.onPick,
  });
  final List<CosmeticVariant> variants;
  final String picked;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final variant in variants)
          Semantics(
            button: true,
            selected: variant.id == picked,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onPick(variant.id),
                child: Padding(
                  padding: const EdgeInsets.all(2.5),
                  child: Container(
                    width: 17,
                    height: 17,
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(5.5),
                      border: Border.all(
                        width: 1.5,
                        color: variant.id == picked
                            ? luma.textPrimary
                            : luma.border,
                      ),
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Color(variant.swatch),
                        borderRadius: BorderRadius.circular(2.5),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Which hands gloves go on. The right one is on the left, like on the figure
/// in the picture, who looks at the user.
class _HandPicker extends StatelessWidget {
  const _HandPicker({required this.picked, required this.onPick});
  final GloveHand? picked;
  final ValueChanged<GloveHand?> onPick;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: luma.surface.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: luma.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (hand, label) in [
            (GloveHand.right, t.mcWardrobeRightHand),
            (null, t.mcWardrobeBothHands),
            (GloveHand.left, t.mcWardrobeLeftHand),
          ])
            Tooltip(
              message: label,
              child: Semantics(
                button: true,
                selected: hand == picked,
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onPick(hand),
                    child: Container(
                      height: 24,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(
                        color: hand == picked ? luma.surfaceHover : null,
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final shown in GloveHand.values)
                            if (hand == null || hand == shown)
                              Transform.flip(
                                flipX: shown == GloveHand.left,
                                child: Icon(
                                  Icons.back_hand_rounded,
                                  size: 14,
                                  color: hand == picked
                                      ? luma.textPrimary
                                      : luma.textMuted,
                                ),
                              ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Moves a simple face item up or down along the head, in half-pixel steps.
class _FaceHeightPicker extends StatelessWidget {
  const _FaceHeightPicker({
    required this.offset,
    required this.range,
    required this.onStep,
    required this.onReset,
  });

  static const _step = 0.5;

  final double offset;
  final (double, double) range;
  final ValueChanged<double> onStep;
  final VoidCallback onReset;

  String get _label {
    if (offset == 0) return '0';
    final magnitude = offset.abs() == offset.abs().truncateToDouble()
        ? offset.abs().toInt().toString()
        : offset.abs().toStringAsFixed(1);
    return offset > 0 ? '+$magnitude' : '-$magnitude';
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final canDown = offset > range.$1 + 1e-6;
    final canUp = offset < range.$2 - 1e-6;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {},
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: luma.surface.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: luma.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _button(
              context,
              icon: Icons.keyboard_arrow_down_rounded,
              tooltip: t.mcWardrobeMoveDown,
              enabled: canDown,
              onTap: () => onStep(-_step),
            ),
            Tooltip(
              message: t.mcWardrobeResetPosition,
              child: Semantics(
                button: true,
                enabled: offset != 0,
                label: t.mcWardrobeResetPosition,
                child: MouseRegion(
                  cursor: offset != 0
                      ? SystemMouseCursors.click
                      : SystemMouseCursors.basic,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: offset != 0 ? onReset : null,
                    child: Container(
                      height: 24,
                      constraints: const BoxConstraints(minWidth: 32),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Text(
                        _label,
                        style: TextStyle(
                          color: offset != 0
                              ? luma.textPrimary
                              : luma.textMuted,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            _button(
              context,
              icon: Icons.keyboard_arrow_up_rounded,
              tooltip: t.mcWardrobeMoveUp,
              enabled: canUp,
              onTap: () => onStep(_step),
            ),
          ],
        ),
      ),
    );
  }

  Widget _button(
    BuildContext context, {
    required IconData icon,
    required String tooltip,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    final luma = context.luma;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: tooltip,
        child: MouseRegion(
          cursor: enabled
              ? SystemMouseCursors.click
              : SystemMouseCursors.basic,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: enabled ? onTap : null,
            child: SizedBox(
              width: 24,
              height: 24,
              child: Icon(
                icon,
                size: 16,
                color: enabled
                    ? luma.textPrimary
                    : luma.textMuted.withValues(alpha: 0.45),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RarityChip extends StatelessWidget {
  const _RarityChip({
    required this.rarity,
    required this.selected,
    required this.onTap,
  });

  final LuminaRarity rarity;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final color = luminaRarityColor(luma, rarity);
    final label = luminaRarityLabel(L.of(context), rarity);
    return Material(
      color: selected
          ? color.withValues(alpha: 0.18)
          : luma.surfaceHover.withValues(alpha: 0.55),
      shape: StadiumBorder(
        side: BorderSide(
          color: selected ? color.withValues(alpha: 0.7) : Colors.transparent,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5.5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: selected ? color : luma.textSecondary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One cosmetic on the player or the mannequin, from its best side.
class CosmeticPicture extends StatefulWidget {
  const CosmeticPicture({
    super.key,
    required this.catalogue,
    required this.cosmetic,
    required this.variant,
    this.hand,
    this.offset = 0,
    this.mannequin,
    this.moving = false,
  });
  final CosmeticCatalogue catalogue;
  final Cosmetic cosmetic;
  final String variant;
  final GloveHand? hand;
  final double offset;

  /// The player, or null for [wardrobeMannequin].
  final Mannequin? mannequin;
  final bool moving;

  @override
  State<CosmeticPicture> createState() => _CosmeticPictureState();
}

class _CosmeticPictureState extends State<CosmeticPicture> {
  AvatarTexture? _texture;
  AvatarModel? _model;
  late final _camera = cameraOn(widget.cosmetic);

  @override
  void initState() {
    super.initState();
    wardrobeMannequin.addListener(_mannequinLoaded);
    _load();
  }

  @override
  void didUpdateWidget(CosmeticPicture old) {
    super.didUpdateWidget(old);
    if (old.variant != widget.variant) {
      _load();
    } else if (old.hand != widget.hand ||
        old.offset != widget.offset ||
        old.mannequin != widget.mannequin) {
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
    final texture = _texture;
    if (!mounted || texture == null) return;
    setState(() {
      _model = AvatarModel(
        skin: widget.mannequin?.skin ?? wardrobeMannequin.value,
        slim: widget.mannequin?.slim ?? false,
        worn: [
          WornCosmetic(
            widget.cosmetic,
            texture,
            hand: widget.hand,
            offset: widget.offset,
          ),
        ],
      );
    });
  }

  Future<void> _load() async {
    final variant = widget.variant;
    final texture = await widget.catalogue.texture(widget.cosmetic, variant);
    if (!mounted || variant != widget.variant) return;
    _texture = texture;
    _rebuildModel();
  }

  @override
  Widget build(BuildContext context) => switch (_model) {
    final AvatarModel model => AvatarView(
      model: model,
      camera: _camera,
      moving: widget.moving,
    ),
    null => const SizedBox.expand(),
  };
}
