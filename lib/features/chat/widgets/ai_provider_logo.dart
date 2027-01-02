import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../theme/luma_theme.dart';
import '../providers/ai_providers.dart';

/// The logo of an AI provider. It always stands next to the provider's name,
/// so screen readers skip it.
class AiProviderLogo extends StatelessWidget {
  const AiProviderLogo({super.key, required this.provider, this.size = 16});

  final AiProviderInfo provider;
  final double size;

  @override
  Widget build(BuildContext context) {
    final logo = provider.logo;
    if (logo.endsWith('.svg')) {
      return SvgPicture.asset(
        logo,
        width: size,
        height: size,
        excludeFromSemantics: true,
        colorFilter: provider.logoIsMonochrome
            ? ColorFilter.mode(context.luma.textPrimary, BlendMode.srcIn)
            : null,
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.25),
      child: Image.asset(
        logo,
        width: size,
        height: size,
        filterQuality: FilterQuality.medium,
        excludeFromSemantics: true,
      ),
    );
  }
}
