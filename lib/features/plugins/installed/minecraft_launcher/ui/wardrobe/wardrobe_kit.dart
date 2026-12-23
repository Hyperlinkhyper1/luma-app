import 'package:flutter/material.dart';

import '../../../../../../l10n/app_localizations.dart';
import '../../../../../../lumina/lumina_coin.dart';
import '../../../../../../lumina/lumina_prices.dart';
import '../../../../../../lumina/lumina_rarity.dart';
import '../../../../../../theme/luma_theme.dart';
import '../../logic/wardrobe/cosmetics.dart';
import '../launcher_kit.dart';

String slotLabel(L t, CosmeticSlot slot) => switch (slot) {
  CosmeticSlot.hat => t.mcSlotHat,
  CosmeticSlot.face => t.mcSlotFace,
  CosmeticSlot.neck => t.mcSlotNeck,
  CosmeticSlot.top => t.mcSlotTop,
  CosmeticSlot.belt => t.mcSlotBelt,
  CosmeticSlot.bottom => t.mcSlotBottom,
  CosmeticSlot.boots => t.mcSlotBoots,
  CosmeticSlot.gloves => t.mcSlotGloves,
  CosmeticSlot.cape => t.mcSlotCape,
  CosmeticSlot.back => t.mcSlotBack,
  CosmeticSlot.wings => t.mcSlotWings,
  CosmeticSlot.tail => t.mcSlotTail,
  CosmeticSlot.shoulder => t.mcSlotShoulder,
  CosmeticSlot.pet => t.mcSlotPet,
  CosmeticSlot.aura => t.mcSlotAura,
};

/// The language the catalogue's names are looked up in.
String catalogueLanguage(BuildContext context) =>
    Localizations.localeOf(context).languageCode;

const wardrobeGrid = SliverGridDelegateWithMaxCrossAxisExtent(
  maxCrossAxisExtent: 196,
  mainAxisExtent: 252,
  crossAxisSpacing: 14,
  mainAxisSpacing: 14,
);

/// A heading over a part of the wardrobe's grid.
class WardrobeHeading extends StatelessWidget {
  const WardrobeHeading(this.text, {super.key, this.subtitle});
  final String text;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          text,
          style: TextStyle(
            color: luma.textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (subtitle case final String subtitle) ...[
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: TextStyle(color: luma.textMuted, fontSize: 13, height: 1.4),
          ),
        ],
      ],
    );
  }
}

/// A card with a 3D picture, a name, and one thing to do with it at the
/// bottom. Its picture starts to move under the pointer.
class WardrobeCard extends StatefulWidget {
  const WardrobeCard({
    super.key,
    required this.name,
    required this.picture,
    required this.action,
    required this.actionIcon,
    required this.onAction,
    required this.selected,
    this.onTap,
    this.corner,
    this.bottom,
    this.caption,
    this.price,
    this.rarity,
  });

  final String name;
  final Widget Function(bool hovering) picture;
  final String action;
  final IconData actionIcon;
  final VoidCallback onAction;
  final bool selected;

  /// What a tap on the picture does; [onAction] when left out.
  final VoidCallback? onTap;
  final Widget? corner;

  /// Over the bottom of the picture.
  final Widget? bottom;
  final String? caption;

  /// Lumina it still has to be bought for, shown in place of [action].
  final int? price;

  /// Rarity tier shown as a subtle backdrop glow, border tint and badge.
  final LuminaRarity? rarity;

  @override
  State<WardrobeCard> createState() => _WardrobeCardState();
}

class _WardrobeCardState extends State<WardrobeCard> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final brand = launcherBrand(luma);
    final selected = widget.selected;
    final rarity = widget.rarity;
    final rarityColor = rarity == null ? null : luminaRarityColor(luma, rarity);
    final restBorder = rarityColor != null && rarity!.index >= LuminaRarity.rare.index
        ? Color.alphaBlend(
            rarityColor.withValues(
              alpha: rarity == LuminaRarity.legendary
                  ? 0.42
                  : rarity == LuminaRarity.epic
                  ? 0.30
                  : 0.22,
            ),
            luma.border,
          )
        : luma.border.withValues(alpha: 0.7);
    final hoverBorder = rarityColor != null
        ? Color.alphaBlend(rarityColor.withValues(alpha: 0.6), luma.border)
        : Color.alphaBlend(luma.textMuted.withValues(alpha: 0.4), luma.border);
    final line = selected
        ? brand.fill
        : _hovering
        ? hoverBorder
        : restBorder;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: Material(
        color: luma.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: line, width: selected ? 1.6 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
                child: Material(
                  color: luma.background,
                  borderRadius: BorderRadius.circular(10),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: widget.onTap ?? widget.onAction,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (rarity != null && rarityColor != null)
                          DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                stops: const [0.35, 1.0],
                                colors: [
                                  Colors.transparent,
                                  rarityColor.withValues(
                                    alpha: luminaRarityGlowAlpha(rarity),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        widget.picture(_hovering),
                        if (rarity != null)
                          Positioned(
                            top: 8,
                            left: 8,
                            right: widget.corner == null ? 8 : 34,
                            child: Align(
                              alignment: Alignment.topLeft,
                              child: LuminaRarityBadge(rarity, compact: true),
                            ),
                          ),
                        if (widget.corner case final Widget corner)
                          Positioned(top: 8, right: 8, child: corner),
                        if (widget.bottom case final Widget bottom)
                          Positioned(
                            left: 8,
                            right: 8,
                            bottom: 8,
                            child: Center(child: bottom),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (widget.caption case final String caption)
                    Text(
                      caption,
                      style: TextStyle(color: luma.textMuted, fontSize: 12),
                    ),
                ],
              ),
            ),
            Container(height: 1, color: luma.border.withValues(alpha: 0.6)),
            Material(
              color: selected
                  ? brand.fill.withValues(alpha: 0.12)
                  : Colors.transparent,
              child: InkWell(
                onTap: widget.onAction,
                child: SizedBox(
                  height: 38,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (widget.price case final int price)
                        LuminaAmount(price)
                      else ...[
                        Icon(
                          widget.actionIcon,
                          size: 17,
                          color: selected ? brand.fill : luma.textSecondary,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            widget.action,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: selected ? brand.fill : luma.textPrimary,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
