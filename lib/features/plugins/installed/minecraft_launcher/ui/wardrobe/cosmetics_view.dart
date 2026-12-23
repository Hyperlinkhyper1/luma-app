import 'package:flutter/material.dart';

import '../../../../../../app/smooth_scroll.dart';
import '../../../../../../app/widgets.dart';
import '../../../../../../l10n/app_localizations.dart';
import '../../../../../../lumina/lumina_dialogs.dart';
import '../../../../../../lumina/lumina_prices.dart';
import '../../../../../../lumina/lumina_scope.dart';
import '../../../../../../theme/luma_theme.dart';
import '../../../game_tools/minecraft/data/skin_model.dart';
import '../../logic/wardrobe/avatar_model.dart';
import '../../logic/wardrobe/cosmetic_catalogue.dart';
import '../../logic/wardrobe/cosmetics.dart';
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
  });

  final CosmeticCatalogue catalogue;
  final WardrobeStore store;
  final String query;

  /// Something was put on, so the stand can turn that side to the user.
  final ValueChanged<Cosmetic> onWorn;

  /// What the stand shows without it being bought.
  final WornItem? trying;

  /// Tries something on, or with null stops.
  final void Function(Cosmetic? cosmetic, String variant) onTry;
  final EdgeInsets padding;

  @override
  State<CosmeticsView> createState() => _CosmeticsViewState();
}

class _CosmeticsViewState extends State<CosmeticsView> {
  /// Null shows every place.
  CosmeticSlot? _slot;
  bool _wornOnly = false;
  bool _ownedOnly = false;

  /// The colour picked on a card that is not worn yet.
  final _picked = <String, String>{};

  bool _matches(Cosmetic cosmetic, String language) {
    final query = widget.query.trim().toLowerCase();
    return query.isEmpty ||
        cosmetic.nameIn(language).toLowerCase().contains(query) ||
        cosmetic.nameIn('en').toLowerCase().contains(query);
  }

  void _toggle(Cosmetic cosmetic, String variant, bool worn) {
    if (worn) {
      widget.store.takeOff(cosmetic.slot);
      return;
    }
    widget.store.wear(cosmetic, variant);
    widget.onWorn(cosmetic);
  }

  void _pick(Cosmetic cosmetic, String variant, bool worn) {
    setState(() => _picked[cosmetic.id] = variant);
    if (worn) {
      widget.store.wear(cosmetic, variant);
    } else if (widget.trying?.id == cosmetic.id) {
      widget.onTry(cosmetic, variant);
    }
  }

  Future<void> _buy(Cosmetic cosmetic, String variant) async {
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
        variant: variant,
        moving: true,
      ),
    );
    if (!bought || !mounted) return;
    widget.store.wear(cosmetic, variant);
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
                        _matches(cosmetic, language) &&
                        (!_ownedOnly || owned(cosmetic)) &&
                        (!_wornOnly || worn[slot]?.id == cosmetic.id))
                      cosmetic,
                ],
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
    }) => setState(() {
      _slot = slot;
      _wornOnly = worn;
      _ownedOnly = owned;
    });
    return Padding(
      padding: EdgeInsets.only(bottom: _wornOnly ? 16 : 0),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          McChip(
            label: t.commonAll,
            selected: _slot == null && !_wornOnly && !_ownedOnly,
            onTap: () => show(null),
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
        final item = widget.store.value.active.worn[cosmetic.slot];
        final worn = item?.id == cosmetic.id;
        final variant = cosmetic.variantOr(
          worn ? item!.variant : _picked[cosmetic.id],
        );
        final forSale = !worn && !(lumina?.owns(cosmetic.id) ?? false);
        final trying = widget.trying?.id == cosmetic.id;
        return WardrobeCard(
          key: ValueKey(cosmetic.id),
          name: cosmetic.nameIn(language),
          selected: worn,
          action: worn ? t.mcWardrobeTakeOff : t.mcWardrobeWear,
          actionIcon: worn ? Icons.check_rounded : Icons.add_rounded,
          price: !forSale
              ? null
              : lumina?.priceOf(cosmetic.id) ?? kLuminaPrices[cosmetic.id],
          onAction: forSale
              ? () => _buy(cosmetic, variant)
              : () => _toggle(cosmetic, variant, worn),
          onTap: forSale
              ? () => widget.onTry(trying ? null : cosmetic, variant)
              : null,
          picture: (hovering) => CosmeticPicture(
            catalogue: widget.catalogue,
            cosmetic: cosmetic,
            variant: variant,
            moving: hovering,
          ),
          corner: cosmetic.variants.length < 2
              ? null
              : _Swatches(
                  variants: cosmetic.variants,
                  picked: variant,
                  onPick: (v) => _pick(cosmetic, v, worn),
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

final McSkin wardrobeMannequin = mannequinSkin();

/// One cosmetic on the mannequin, from its best side.
class CosmeticPicture extends StatefulWidget {
  const CosmeticPicture({
    super.key,
    required this.catalogue,
    required this.cosmetic,
    required this.variant,
    this.moving = false,
  });
  final CosmeticCatalogue catalogue;
  final Cosmetic cosmetic;
  final String variant;
  final bool moving;

  @override
  State<CosmeticPicture> createState() => _CosmeticPictureState();
}

class _CosmeticPictureState extends State<CosmeticPicture> {
  AvatarModel? _model;
  late final _camera = cameraOn(widget.cosmetic);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(CosmeticPicture old) {
    super.didUpdateWidget(old);
    if (old.variant != widget.variant) _load();
  }

  Future<void> _load() async {
    final variant = widget.variant;
    final texture = await widget.catalogue.texture(widget.cosmetic, variant);
    if (!mounted || variant != widget.variant) return;
    setState(() {
      _model = AvatarModel(
        skin: wardrobeMannequin,
        slim: false,
        worn: [WornCosmetic(widget.cosmetic, texture)],
      );
    });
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
