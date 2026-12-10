import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../tests/ai_benchmark.dart';
import '../tests/ai_benchmark_repository.dart';
import '../tests/ai_benchmark_scope.dart';
import 'asset_studio.dart';
import 'asset_studio_view.dart';
import 'generated_asset.dart';

/// The plugin's **Assets** section: every procedural model made for the
/// airport game, each opening in the asset studio (a live 3D preview with
/// its source, footprint checks and export) and downloadable as a
/// self-contained HTML file. The models AIs made on the luma server (the
/// dashboard's "Add models") are listed along with them.
class AssetsTab extends StatefulWidget {
  const AssetsTab({super.key});

  @override
  State<AssetsTab> createState() => _AssetsTabState();
}

class _AssetsTabState extends State<AssetsTab> {
  late final Future<List<StudioAsset>> _catalog = loadStudioCatalog(
    rootBundle,
  );
  StudioAsset? _open;
  String? _openGenerated;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final repo = AiBenchmarkScope.maybeOf(context);
    if (_started || repo == null) return;
    _started = true;
    unawaited(repo.load());
  }

  @override
  Widget build(BuildContext context) {
    final repo = AiBenchmarkScope.maybeOf(context);
    final generated = repo?.byId(_openGenerated ?? '');
    if (repo != null && generated != null) {
      return GeneratedAssetDetail(
        key: ValueKey((generated.id, generated.sha256)),
        asset: generated,
        repository: repo,
        onBack: () => setState(() => _openGenerated = null),
      );
    }
    final open = _open;
    if (open != null) {
      return _AssetDetail(
        key: ValueKey(open.id),
        asset: open,
        onBack: () => setState(() => _open = null),
      );
    }
    return FutureBuilder<List<StudioAsset>>(
      future: _catalog,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return LumaEmptyState(
            icon: Icons.warning_amber_rounded,
            title: L.of(context).aiUsageAssetsLoadFailed,
            subtitle: '${snapshot.error}',
          );
        }
        final assets = snapshot.data;
        if (assets == null) {
          return const Center(
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        }
        return _AssetGallery(
          assets: assets,
          repository: repo,
          onOpen: (a) => setState(() => _open = a),
          onOpenGenerated: (a) => setState(() => _openGenerated = a.id),
        );
      },
    );
  }
}

// ── Gallery ───────────────────────────────────────────────────────────────

/// Look of each catalogue category: an icon and a tint for its tile.
({IconData icon, Color tint}) _categoryStyle(String category) =>
    switch (category) {
      'retail' => (icon: Icons.shopping_bag_outlined, tint: const Color(0xFFC6A15B)),
      'food' => (icon: Icons.local_cafe_outlined, tint: const Color(0xFFB9774E)),
      'entertainment' => (icon: Icons.sports_esports_outlined, tint: const Color(0xFF8C6BB1)),
      'security' => (icon: Icons.verified_user_outlined, tint: const Color(0xFF4F7FA8)),
      'passenger' => (icon: Icons.flight_takeoff_rounded, tint: const Color(0xFF3F8C86)),
      'asset_threejs' => (icon: Icons.view_in_ar_rounded, tint: const Color(0xFF6F7FD8)),
      'asset_blender' => (icon: Icons.view_in_ar_rounded, tint: const Color(0xFFD98236)),
      _ => (icon: Icons.chair_outlined, tint: const Color(0xFF6B8F5E)),
    };

String _categoryLabel(L t, String c) => switch (c) {
  'retail' => t.aiUsageAssetsCategoryRetail,
  'food' => t.aiUsageAssetsCategoryFood,
  'entertainment' => t.aiUsageAssetsCategoryEntertainment,
  'security' => t.aiUsageAssetsCategorySecurity,
  'passenger' => t.aiUsageAssetsCategoryPassenger,
  _ => c[0].toUpperCase() + c.substring(1),
};

class _AssetGallery extends StatefulWidget {
  const _AssetGallery({
    required this.assets,
    required this.repository,
    required this.onOpen,
    required this.onOpenGenerated,
  });

  final List<StudioAsset> assets;
  final AiBenchmarkRepository? repository;
  final ValueChanged<StudioAsset> onOpen;
  final ValueChanged<AiBenchmark> onOpenGenerated;

  @override
  State<_AssetGallery> createState() => _AssetGalleryState();
}

class _AssetGalleryState extends State<_AssetGallery> {
  final _search = TextEditingController();
  String _category = 'all';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<String> get _categories {
    final seen = <String>{};
    return [
      for (final a in widget.assets)
        if (seen.add(a.category)) a.category,
    ];
  }

  List<StudioAsset> get _visible {
    final q = _search.text.trim().toLowerCase();
    return [
      for (final a in widget.assets)
        if ((_category == 'all' || a.category == _category) &&
            (q.isEmpty ||
                a.name.toLowerCase().contains(q) ||
                a.keywords.toLowerCase().contains(q) ||
                a.description.toLowerCase().contains(q)))
          a,
    ];
  }

  /// Every AI-made model, newest first.
  List<AiBenchmark> get _generated => [
    for (final kind in kGeneratedAssetKinds.keys)
      ...?widget.repository?.benchmarksOfKind(kind),
  ]..sort((a, b) {
    final epoch = DateTime.fromMillisecondsSinceEpoch(0);
    return (b.updatedAt ?? epoch).compareTo(a.updatedAt ?? epoch);
  });

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final categories = _categories;
    final repo = widget.repository;
    final generated = _generated;
    final q = _search.text.trim().toLowerCase();
    final generatedVisible = [
      for (final a in generated)
        if ((_category == 'all' || a.kind == _category) &&
            (q.isEmpty ||
                a.model.toLowerCase().contains(q) ||
                a.description.toLowerCase().contains(q)))
          a,
    ];
    final visible = _visible;
    final phone = context.isPhoneWidth;
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(phone ? 16 : 28, 24, phone ? 16 : 28, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        t.aiUsageSectionAssets,
                        style: TextStyle(
                          color: luma.textPrimary,
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (repo != null && repo.canRefresh)
                      IconButton(
                        tooltip: t.commonRefresh,
                        icon: const Icon(Icons.refresh_rounded, size: 20),
                        onPressed: repo.refreshing
                            ? null
                            : () => repo.refreshFromServer(force: true),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  t.aiUsageAssetsIntro(widget.assets.length),
                  style: TextStyle(color: luma.textMuted, fontSize: 13),
                ),
                if (generated.isNotEmpty)
                  Text(
                    t.aiUsageAssetsGeneratedIntro(generated.length),
                    style: TextStyle(color: luma.textMuted, fontSize: 13),
                  ),
                const SizedBox(height: 18),
                TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: t.aiUsageAssetsSearchHint,
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    isDense: true,
                    suffixIcon: _search.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: t.aiUsageAssetsClearSearch,
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () => setState(_search.clear),
                          ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _CategoryChip(
                      label: t.aiUsageAssetsCategoryAll,
                      count: widget.assets.length + generated.length,
                      selected: _category == 'all',
                      onTap: () => setState(() => _category = 'all'),
                    ),
                    for (final MapEntry(key: kind, value: label)
                        in kGeneratedAssetKinds.entries)
                      if (_category == kind ||
                          generated.any((a) => a.kind == kind))
                        _CategoryChip(
                          label: label,
                          count: generated.where((a) => a.kind == kind).length,
                          selected: _category == kind,
                          onTap: () => setState(() => _category = kind),
                        ),
                    for (final c in categories)
                      _CategoryChip(
                        label: _categoryLabel(t, c),
                        count: widget.assets.where((a) => a.category == c).length,
                        selected: _category == c,
                        onTap: () => setState(() => _category = c),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
              ],
            ),
          ),
        ),
        if (visible.isEmpty && generatedVisible.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: LumaEmptyState(
              icon: Icons.search_off_rounded,
              title: t.aiUsageAssetsNoMatch,
              subtitle: t.aiUsageAssetsNoMatchHint,
            ),
          )
        else
          SliverPadding(
            padding: EdgeInsets.fromLTRB(phone ? 16 : 28, 0, phone ? 16 : 28, 28),
            sliver: SliverGrid.builder(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 320,
                mainAxisExtent: 268,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
              ),
              itemCount: generatedVisible.length + visible.length,
              itemBuilder: (context, i) {
                if (i < generatedVisible.length) {
                  final a = generatedVisible[i];
                  return _AssetCard(
                    name: a.model,
                    blurb: a.description,
                    detail: generatedAssetFormat(a),
                    detailIcon: Icons.insert_drive_file_outlined,
                    category: kGeneratedAssetKinds[a.kind]!,
                    style: _categoryStyle(a.kind),
                    image: switch (repo?.previewFile(a.id)) {
                      final file? => FileImage(file),
                      null => null,
                    },
                    onTap: () => widget.onOpenGenerated(a),
                  );
                }
                final a = visible[i - generatedVisible.length];
                return _AssetCard(
                  name: a.name,
                  blurb: a.keywords,
                  detail: a.footprint,
                  detailIcon: Icons.straighten_rounded,
                  category: _categoryLabel(t, a.category),
                  code: a.collectionCode,
                  style: _categoryStyle(a.category),
                  image: AssetImage(a.thumbnail),
                  onTap: () => widget.onOpen(a),
                );
              },
            ),
          ),
      ],
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? luma.accentSubtle : luma.surface,
        shape: StadiumBorder(
          side: BorderSide(color: selected ? luma.accent : luma.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          hoverColor: luma.surfaceHover,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Text(
              '$label  $count',
              style: TextStyle(
                color: selected ? luma.accent : luma.textSecondary,
                fontSize: 12,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AssetCard extends StatefulWidget {
  const _AssetCard({
    required this.name,
    required this.blurb,
    required this.detail,
    required this.detailIcon,
    required this.category,
    required this.style,
    required this.image,
    required this.onTap,
    this.code = '',
  });

  final String name;
  final String blurb;

  /// The card's bottom-left corner, e.g. the footprint.
  final String detail;
  final IconData detailIcon;
  final String category;

  /// Small catalogue code over the thumbnail.
  final String code;
  final ({IconData icon, Color tint}) style;
  final ImageProvider? image;
  final VoidCallback onTap;

  @override
  State<_AssetCard> createState() => _AssetCardState();
}

class _AssetCardState extends State<_AssetCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final style = widget.style;
    return Semantics(
      button: true,
      label: t.aiUsageAssetOpenLabel(widget.name),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          transform: Matrix4.translationValues(0, _hover ? -2 : 0, 0),
          decoration: BoxDecoration(
            color: luma.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _hover ? style.tint.withValues(alpha: .7) : luma.border,
            ),
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: widget.onTap,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Thumbnail(
                    image: widget.image,
                    code: widget.code,
                    tint: style.tint,
                    icon: style.icon,
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 13),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: luma.textPrimary,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Expanded(
                            child: Text(
                              widget.blurb,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: luma.textMuted,
                                fontSize: 12,
                                height: 1.4,
                              ),
                            ),
                          ),
                          // Both halves can shrink: "14 × 10 m" next to
                          // "Entertainment" does not fit a narrow card.
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Flexible(
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      widget.detailIcon,
                                      size: 14,
                                      color: luma.textMuted,
                                    ),
                                    const SizedBox(width: 5),
                                    Flexible(
                                      child: Text(
                                        widget.detail,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: luma.textSecondary,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  widget.category,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.end,
                                  style: TextStyle(
                                    color: style.tint,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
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
          ),
        ),
      ),
    );
  }
}

/// The model's picture, on a soft wash of its category colour.
///
/// The airport models' baked renders have a transparent background, so they
/// sit on the card in both themes; the icon stands in while a picture
/// decodes or if there is none.
class _Thumbnail extends StatelessWidget {
  const _Thumbnail({
    required this.image,
    required this.code,
    required this.tint,
    required this.icon,
  });

  final ImageProvider? image;
  final String code;
  final Color tint;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return SizedBox(
      height: 132,
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  tint.withValues(alpha: .14),
                  tint.withValues(alpha: .04),
                ],
              ),
            ),
          ),
          Center(child: Icon(icon, size: 26, color: tint.withValues(alpha: .35))),
          if (image case final image?)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Image(
                image: image,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.medium,
                excludeFromSemantics: true,
                errorBuilder: (context, _, _) => const SizedBox.shrink(),
              ),
            ),
          Positioned(
            top: 8,
            right: 10,
            child: Text(
              code,
              style: TextStyle(
                color: luma.textMuted,
                fontSize: 10,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Detail ────────────────────────────────────────────────────────────────

class _AssetDetail extends StatefulWidget {
  const _AssetDetail({super.key, required this.asset, required this.onBack});

  final StudioAsset asset;
  final VoidCallback onBack;

  @override
  State<_AssetDetail> createState() => _AssetDetailState();
}

class _AssetDetailState extends State<_AssetDetail> {
  bool _saving = false;
  String? _status;
  Timer? _statusTimer;

  @override
  void dispose() {
    _statusTimer?.cancel();
    super.dispose();
  }

  /// The status sits in the header rather than a snackbar: on Windows the
  /// studio is a native window that would cover one.
  void _flash(String message) {
    _statusTimer?.cancel();
    setState(() => _status = message);
    _statusTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _status = null);
    });
  }

  Future<void> _download() async {
    setState(() => _saving = true);
    try {
      final html = await buildAssetStudioHtml(
        rootBundle,
        assetId: widget.asset.id,
      );
      final path = await saveStudioFile(
        widget.asset.htmlFileName,
        Uint8List.fromList(utf8.encode(html)),
      );
      if (mounted && path != null) {
        _flash(L.of(context).aiUsageAssetSaved(widget.asset.htmlFileName));
      }
    } catch (e) {
      if (mounted) _flash(L.of(context).aiUsageAssetSaveFailed('$e'));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final a = widget.asset;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 16, 10),
          child: Row(
            children: [
              IconButton(
                tooltip: t.aiUsageAssetBackTooltip,
                onPressed: widget.onBack,
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      a.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      _status ??
                          '${_categoryLabel(t, a.category)} · ${a.collectionCode} · ${a.footprint}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: _status != null ? luma.accent : luma.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Tooltip(
                message: t.aiUsageAssetDownloadHtmlTooltip,
                child: LumaPrimaryButton(
                  label: context.isPhoneWidth
                      ? 'HTML'
                      : t.aiUsageAssetDownloadHtml,
                  icon: Icons.download_rounded,
                  loading: _saving,
                  onTap: _saving ? null : _download,
                ),
              ),
            ],
          ),
        ),
        Container(height: 1, color: luma.border),
        Expanded(child: AssetStudioView(asset: a)),
      ],
    );
  }
}
