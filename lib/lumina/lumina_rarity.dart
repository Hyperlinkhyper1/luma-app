import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/luma_theme.dart';
import 'lumina_prices.dart';

/// Localized display name for [rarity].
String luminaRarityLabel(L t, LuminaRarity rarity) => switch (rarity) {
  LuminaRarity.common => t.luminaRarityCommon,
  LuminaRarity.uncommon => t.luminaRarityUncommon,
  LuminaRarity.rare => t.luminaRarityRare,
  LuminaRarity.epic => t.luminaRarityEpic,
  LuminaRarity.legendary => t.luminaRarityLegendary,
};

/// English name for search matching across languages.
String luminaRarityEnglish(LuminaRarity rarity) => switch (rarity) {
  LuminaRarity.common => 'common',
  LuminaRarity.uncommon => 'uncommon',
  LuminaRarity.rare => 'rare',
  LuminaRarity.epic => 'epic',
  LuminaRarity.legendary => 'legendary',
};

/// Accent colour for [rarity], tuned for legibility on [luma].
Color luminaRarityColor(LumaPalette luma, LuminaRarity rarity) {
  final dark = luma.background.computeLuminance() < 0.25;
  return switch (rarity) {
    LuminaRarity.common =>
      dark ? const Color(0xFFA5ABB8) : const Color(0xFF5C6370),
    LuminaRarity.uncommon =>
      dark ? const Color(0xFF4FD18B) : const Color(0xFF137A48),
    LuminaRarity.rare =>
      dark ? const Color(0xFF5AA9FF) : const Color(0xFF1A64C7),
    LuminaRarity.epic =>
      dark ? const Color(0xFFC084FC) : const Color(0xFF7B3FE4),
    LuminaRarity.legendary =>
      dark ? const Color(0xFFFFB84D) : const Color(0xFFA85D00),
  };
}

/// Subtle glow strength behind a card preview for [rarity].
double luminaRarityGlowAlpha(LuminaRarity rarity) => switch (rarity) {
  LuminaRarity.common => 0.08,
  LuminaRarity.uncommon => 0.12,
  LuminaRarity.rare => 0.16,
  LuminaRarity.epic => 0.20,
  LuminaRarity.legendary => 0.26,
};

/// A compact pill naming an item's rarity tier in its tier colour.
class LuminaRarityBadge extends StatelessWidget {
  const LuminaRarityBadge(this.rarity, {super.key, this.compact = false});

  final LuminaRarity rarity;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final color = luminaRarityColor(luma, rarity);
    final label = luminaRarityLabel(L.of(context), rarity);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 7 : 9,
        vertical: compact ? 2.5 : 3.5,
      ),
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          color.withValues(alpha: 0.16),
          luma.surface.withValues(alpha: 0.9),
        ),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: compact ? 6 : 7,
            height: compact ? 6 : 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          SizedBox(width: compact ? 4.5 : 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: compact ? 10.5 : 12,
                fontWeight: FontWeight.w700,
                height: 1.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
