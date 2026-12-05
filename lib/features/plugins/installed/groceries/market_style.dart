import 'package:flutter/material.dart';

import '../../../../theme/luma_theme.dart';

/// Approximate per-market accent colors, used only to tell store sections
/// and badges apart at a glance — not official brand colors.
const marketColors = <String, Color>{
  'jumbo': Color(0xFFF6C500),
  'ah': Color(0xFF4FA8DE),
  'lidl': Color(0xFF3D6DC7),
  'hoogvliet': Color(0xFFE53935),
};

Color colorForMarket(String slug, LumaPalette luma) =>
    marketColors[slug] ?? luma.accent;

/// Short monogram for a market: short slugs read as-is ("AH"), longer ones
/// by their first letter ("J" for Jumbo).
String marketInitials(String slug, [String? name]) {
  if (slug.isNotEmpty && slug.length <= 3) return slug.toUpperCase();
  final source = (name != null && name.trim().isNotEmpty) ? name.trim() : slug;
  return source.isEmpty ? '?' : source.characters.first.toUpperCase();
}

/// Text color that stays readable on [background].
Color onMarketColor(Color background) => background.computeLuminance() > 0.45
    ? const Color(0xFF1A1626)
    : Colors.white;

/// A round monogram badge in the market's color.
class MarketBadge extends StatelessWidget {
  const MarketBadge({
    super.key,
    required this.slug,
    this.name,
    this.size = 28,
    this.ring,
  });

  final String slug;
  final String? name;
  final double size;

  /// Optional outline in the surface color, so overlapping badges in a
  /// stack stay separate.
  final Color? ring;

  @override
  Widget build(BuildContext context) {
    final color = colorForMarket(slug, context.luma);
    final initials = marketInitials(slug, name);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: ring == null ? null : Border.all(color: ring!, width: 2),
      ),
      child: Text(
        initials,
        maxLines: 1,
        style: TextStyle(
          color: onMarketColor(color),
          fontSize: size * (initials.length > 1 ? 0.36 : 0.44),
          fontWeight: FontWeight.w800,
          height: 1,
        ),
      ),
    );
  }
}
