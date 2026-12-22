import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../logic/modrinth_api_client.dart';
import 'modrinth_ui.dart';

/// A search result as a tile: a banner from the project's gallery with the
/// icon over its edge, the name and author, a summary, and the install
/// button at the bottom. [ModrinthProjectTile] is the same result as a row.
class ModrinthProjectCard extends StatefulWidget {
  const ModrinthProjectCard({
    super.key,
    required this.hit,
    required this.onOpen,
    required this.onInstall,
    this.installed = false,
    this.installing = false,
    this.installTooltip,
  });

  final ModrinthSearchHit hit;
  final VoidCallback onOpen;
  final Future<void> Function() onInstall;
  final bool installed;
  final bool installing;
  final String? installTooltip;

  static const _bannerHeight = 76.0;
  static const _iconSize = 48.0;
  static const _iconOverlap = 32.0;
  static const _gap = 14.0;
  static const _minWidth = 240.0;

  /// The grid these cards sit in: as many columns as fit in [width], and a
  /// height that leaves room for larger text.
  static SliverGridDelegate gridDelegate(BuildContext context, double width) {
    final text = MediaQuery.textScalerOf(context).scale(100) / 100;
    return SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: math.max(1, (width + _gap) ~/ (_minWidth + _gap)),
      crossAxisSpacing: _gap,
      mainAxisSpacing: _gap,
      mainAxisExtent: 158 + 82 * math.max(1, text),
    );
  }

  @override
  State<ModrinthProjectCard> createState() => _ModrinthProjectCardState();
}

class _ModrinthProjectCardState extends State<ModrinthProjectCard> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final decor = context.lumaDecor;
    final hit = widget.hit;
    final accent = modrinthAccentOf(hit.color) ?? luma.accent;
    final surface = _hovering ? luma.surfaceHover : luma.surface;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        onTap: widget.onOpen,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: surface,
            borderRadius: decor.cardBorderRadius,
            border: Border.all(
              color: _hovering
                  ? Color.lerp(luma.border, accent, 0.55)!
                  : luma.border,
              width: decor.borderWidth,
            ),
            boxShadow: _hovering ? decor.cardShadow : const [],
          ),
          child: Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: ModrinthProjectCard._bannerHeight,
                child: RepaintBoundary(
                  child: _ProjectBanner(hit: hit, accent: accent),
                ),
              ),
              Positioned.fill(
                top:
                    ModrinthProjectCard._bannerHeight -
                    ModrinthProjectCard._iconOverlap,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                  child: _details(luma, accent),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _details(LumaPalette luma, Color accent) {
    final hit = widget.hit;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: luma.surface,
            borderRadius: BorderRadius.circular(10),
          ),
          child: ModrinthThumb(
            url: hit.iconUrl,
            kind: hit.projectType,
            accent: accent,
            size: ModrinthProjectCard._iconSize,
            radius: 10,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          hit.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: luma.textPrimary,
            fontSize: 15,
            height: 1.25,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (hit.author != null) ...[
          const SizedBox(height: 2),
          Text(
            L.of(context).mcLauncherByAuthor(hit.author!),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: luma.textMuted, fontSize: 12, height: 1.25),
          ),
        ],
        const SizedBox(height: 6),
        Expanded(
          child: Text(
            hit.description,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: luma.textSecondary,
              fontSize: 12.5,
              height: 1.35,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: ModrinthInstallButton(
                  onInstall: widget.onInstall,
                  installed: widget.installed,
                  busy: widget.installing,
                  showLabel: true,
                  tooltip: widget.installTooltip,
                ),
              ),
            ),
            const SizedBox(width: 10),
            ModrinthStat(
              icon: Icons.download_rounded,
              value: formatCompactCount(hit.downloads),
            ),
          ],
        ),
      ],
    );
  }
}

/// The project's own screenshot, or its icon blown up and blurred when it
/// has none.
class _ProjectBanner extends StatelessWidget {
  const _ProjectBanner({required this.hit, required this.accent});

  final ModrinthSearchHit hit;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final surface = context.luma.surface;
    final wash = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(accent.withValues(alpha: 0.34), surface),
            Color.alphaBlend(accent.withValues(alpha: 0.10), surface),
          ],
        ),
      ),
    );
    final shot = hit.featuredGallery ?? hit.gallery.firstOrNull;
    final icon = hit.iconUrl;
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          wash,
          if (shot != null)
            Image.network(
              shot,
              fit: BoxFit.cover,
              cacheWidth: 640,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            )
          else if (icon != null)
            Opacity(
              opacity: 0.55,
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                child: Image.network(
                  icon,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
