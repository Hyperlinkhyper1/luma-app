import 'package:flutter/material.dart';

import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../leaderboard/vendor_logos.dart';
import 'ai_benchmark.dart';
import 'ai_benchmark_scope.dart';
import 'pagoda_test_page.dart'
    show pagodaBrandStops, pagodaVendorKey, pagodaVendorName;

/// Banner-style model card: the scene's preview image on top with the model
/// name and vendor below, Modrinth-tile style. The alternative to the list's
/// `ModelButton`, shared by every test page.
///
/// The preview is the server-cached PNG when it has downloaded, otherwise the
/// test's generic artwork, otherwise [fallbackIcon] — a card whose artwork is
/// still downloading looks intentional rather than broken.
class ModelBanner extends StatefulWidget {
  const ModelBanner({
    super.key,
    required this.benchmark,
    required this.onTap,
    this.fallbackIcon = Icons.image_outlined,
  });

  final AiBenchmark benchmark;
  final VoidCallback onTap;

  /// Shown in place of artwork that has not downloaded. Each test passes its
  /// own mark, the same one its hero tile uses.
  final IconData fallbackIcon;

  @override
  State<ModelBanner> createState() => _ModelBannerState();
}

class _ModelBannerState extends State<ModelBanner> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final repo = AiBenchmarkScope.of(context);
    final vendorKey =
        pagodaVendorKey(
          widget.benchmark.model,
          vendor: widget.benchmark.vendor,
        ) ??
        '';
    final vendor = pagodaVendorName(
      widget.benchmark.model,
      vendor: widget.benchmark.vendor,
    );
    final brand = vendorKey == 'mistralai'
        ? const Color(0xFFFF8205)
        : pagodaBrandStops(
            widget.benchmark.model,
            vendor: widget.benchmark.vendor,
          ).first;
    final cachedPreview = repo.previewFile(widget.benchmark.id);
    if (cachedPreview == null && widget.benchmark.hasPreview) {
      repo.ensurePreview(widget.benchmark.id);
    }
    final preview = cachedPreview ?? repo.fallbackFile(widget.benchmark.kind);

    /// Branded stand-in for artwork that has not downloaded (or was never
    /// made): the vendor's colour wash with its logo, plus the test's own
    /// mark underneath — so a missing thumbnail reads as intentional rather
    /// than broken, and still tells the provider apart at a glance.
    Widget placeholder() => Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [brand.withValues(alpha: 0.30), luma.surface],
        ),
      ),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          VendorLogo(vendor: vendorKey, vendorName: vendor, size: 44),
          const SizedBox(height: 8),
          Icon(widget.fallbackIcon, size: 20, color: luma.textMuted),
        ],
      ),
    );

    final artwork = preview == null
        ? placeholder()
        : Image.file(
            preview,
            // Previews are 1120px wide; the card shows about half that.
            // Decoding the full file for every card in a 40+ model roster is
            // what janked the Banners tab — a thumbnail decode is a quarter
            // of the pixels.
            cacheWidth: 640,
            gaplessPlayback: true,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) => placeholder(),
          );

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          decoration: BoxDecoration(
            color: _hovered ? luma.surfaceHover : luma.surface,
            border: Border.all(color: _hovered ? brand : luma.border, width: 1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(12),
                ),
                child: AspectRatio(
                  aspectRatio: 16 / 10,
                  child: widget.benchmark.usesScaleDown
                      ? _ScaleDownFrame(
                          brand: brand,
                          vendorKey: vendorKey,
                          vendor: vendor,
                          child: artwork,
                        )
                      : artwork,
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    if (widget.benchmark.usesScaleDown)
                      ScaleDownLogoPair(
                        vendorKey: vendorKey,
                        vendor: vendor,
                        size: 30,
                        ring: _hovered ? luma.surfaceHover : luma.surface,
                      )
                    else
                      VendorLogo(
                        vendor: vendorKey,
                        vendorName: vendor,
                        size: 30,
                      ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            widget.benchmark.model,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: luma.textPrimary,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            widget.benchmark.usesScaleDown
                                ? t.aiTestsByVendor('$vendor + ScaleDown')
                                : t.aiTestsByVendor(vendor),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: luma.textMuted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    BenchmarkHarnessTag(benchmark: widget.benchmark),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// ScaleDown's blue, from its logo.
const scaleDownBlue = Color(0xFF1580EE);

/// The two companies behind a run whose tool calls ScaleDown made: the
/// model's logo with ScaleDown's laid over its corner.
class ScaleDownLogoPair extends StatelessWidget {
  const ScaleDownLogoPair({
    super.key,
    required this.vendorKey,
    required this.vendor,
    required this.size,
    required this.ring,
  });

  final String vendorKey;
  final String vendor;
  final double size;

  /// What the pair sits on, so the front logo keeps a clear edge.
  final Color ring;

  @override
  Widget build(BuildContext context) {
    const edge = 2.5;
    return SizedBox(
      width: size * 1.72,
      height: size + edge * 2,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            top: edge,
            child: VendorLogo(vendor: vendorKey, vendorName: vendor, size: size),
          ),
          Positioned(
            right: 0,
            top: 0,
            child: Container(
              padding: const EdgeInsets.all(edge),
              decoration: BoxDecoration(
                color: ring,
                borderRadius: BorderRadius.circular(size * 0.25 + edge),
              ),
              child: VendorLogo(
                vendor: 'scaledown',
                vendorName: 'ScaleDown',
                size: size,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A ScaleDown run's artwork: the model's colour running into ScaleDown's
/// blue, with the picture standing in it.
class _ScaleDownFrame extends StatelessWidget {
  const _ScaleDownFrame({
    required this.brand,
    required this.vendorKey,
    required this.vendor,
    required this.child,
  });

  final Color brand;
  final String vendorKey;
  final String vendor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            brand,
            Color.lerp(brand, scaleDownBlue, 0.55)!,
            scaleDownBlue,
          ],
          stops: const [0.05, 0.5, 0.9],
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth, h = constraints.maxHeight;
          return Stack(
            children: [
              Positioned(
                left: w * 0.1,
                right: w * 0.1,
                top: h * 0.2,
                bottom: 0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(10),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.35),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(10),
                    ),
                    child: child,
                  ),
                ),
              ),
              Positioned(
                top: h * 0.045,
                left: 0,
                right: 0,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    VendorLogo(
                      vendor: vendorKey,
                      vendorName: vendor,
                      size: h * 0.125,
                    ),
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: h * 0.025),
                      child: Icon(
                        Icons.add_rounded,
                        color: Colors.white,
                        size: h * 0.09,
                      ),
                    ),
                    VendorLogo(
                      vendor: 'scaledown',
                      vendorName: 'ScaleDown',
                      size: h * 0.125,
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// The "API" / "Agent" pill: whether a scene came from one model call or
/// from a coding agent that could test and revise its page, so the two are
/// never compared as if they were the same kind of run.
class BenchmarkHarnessTag extends StatelessWidget {
  const BenchmarkHarnessTag({super.key, required this.benchmark});

  final AiBenchmark benchmark;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final agent = benchmark.isAgentRun;
    final color = agent ? luma.accent : luma.textMuted;
    return Tooltip(
      message: agent ? t.aiTestsHarnessAgentHint : t.aiTestsHarnessApiHint,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: agent ? luma.accentSubtle : Colors.transparent,
          border: Border.all(color: color.withValues(alpha: 0.5)),
          borderRadius: BorderRadius.circular(99),
        ),
        child: Text(
          agent ? t.aiTestsHarnessAgent : t.aiTestsHarnessApi,
          style: TextStyle(
            color: color,
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.2,
          ),
        ),
      ),
    );
  }
}

/// Responsive grid of [ModelBanner] cards: four columns on wide desktop
/// screens, two on medium widths, and one below 560px. Renders whichever
/// [models] the caller passes in — the full roster, or a search-filtered
/// subset.
///
/// A lazily-built grid rather than a [Wrap]: the pagoda roster is 40+ models
/// and building (and image-decoding) every card on the first frame is what
/// froze the Banners tab. Only visible rows plus [cacheExtent] exist at once.
class ModelBannerGrid extends StatelessWidget {
  const ModelBannerGrid({
    super.key,
    required this.models,
    required this.onPick,
    this.fallbackIcon = Icons.image_outlined,
  });

  final List<AiBenchmark> models;
  final ValueChanged<AiBenchmark> onPick;
  final IconData fallbackIcon;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 12.0;
        final columns = constraints.maxWidth >= 900
            ? 4
            : constraints.maxWidth > 560
            ? 2
            : 1;
        final width =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        // Image row (16:10) plus the label row below it, with a few pixels
        // of slack: the label's text height varies by font, and a cell that
        // is a pixel short overflows while a slightly tall one just pads.
        final mainAxisExtent = width * 10 / 16 + 72;
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: models.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: spacing,
            mainAxisSpacing: spacing,
            mainAxisExtent: mainAxisExtent,
          ),
          itemBuilder: (context, index) {
            final model = models[index];
            return ModelBanner(
              benchmark: model,
              fallbackIcon: fallbackIcon,
              onTap: () => onPick(model),
            );
          },
        );
      },
    );
  }
}

/// Truly lazy sliver counterpart to [ModelBannerGrid], for use inside a
/// [CustomScrollView] so only visible rows plus `cacheExtent` are built,
/// decoded, and fetched at once.
class SliverModelBannerGrid extends StatelessWidget {
  const SliverModelBannerGrid({
    super.key,
    required this.models,
    required this.onPick,
    this.fallbackIcon = Icons.image_outlined,
  });

  final List<AiBenchmark> models;
  final ValueChanged<AiBenchmark> onPick;
  final IconData fallbackIcon;

  @override
  Widget build(BuildContext context) {
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        const spacing = 12.0;
        final maxWidth = constraints.crossAxisExtent;
        final columns = maxWidth >= 900
            ? 4
            : maxWidth > 560
            ? 2
            : 1;
        final width = (maxWidth - spacing * (columns - 1)) / columns;
        final mainAxisExtent = width * 10 / 16 + 72;
        return SliverGrid.builder(
          itemCount: models.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: spacing,
            mainAxisSpacing: spacing,
            mainAxisExtent: mainAxisExtent,
          ),
          itemBuilder: (context, index) {
            final model = models[index];
            return ModelBanner(
              benchmark: model,
              fallbackIcon: fallbackIcon,
              onTap: () => onPick(model),
            );
          },
        );
      },
    );
  }
}
