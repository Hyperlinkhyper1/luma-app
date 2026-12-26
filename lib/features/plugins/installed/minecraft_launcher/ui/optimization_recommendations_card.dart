import 'package:flutter/material.dart';

import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/minecraft_launcher_database.dart';
import '../logic/mod_install_flow.dart';
import '../logic/optimization_recommendations.dart';
import '../minecraft_launcher_repository.dart';
import 'launcher_kit.dart';
import 'modrinth_ui.dart';
import 'project_detail_page.dart';

/// Automatically surfaces verified, compatible optimization mods for a modded
/// instance with one-click quick add and an "Add all" action.
class OptimizationRecommendationsCard extends StatefulWidget {
  const OptimizationRecommendationsCard({
    super.key,
    required this.instance,
    required this.repository,
    required this.installed,
    this.recommender,
    this.limit = 6,
    this.margin = EdgeInsets.zero,
  });

  final McInstance instance;
  final MinecraftLauncherRepository repository;
  final List<McInstalledMod> installed;
  final OptimizationModRecommender? recommender;
  final int limit;
  final EdgeInsetsGeometry margin;

  @override
  State<OptimizationRecommendationsCard> createState() =>
      _OptimizationRecommendationsCardState();
}

class _OptimizationRecommendationsCardState
    extends State<OptimizationRecommendationsCard> {
  static final Set<String> _collapsedInstances = <String>{};

  List<RecommendedOptimizationMod> _recommendations = const [];
  final Set<String> _installing = <String>{};
  bool _addingAll = false;
  bool _refreshing = false;
  int _loadToken = 0;
  late String _signature;

  OptimizationModRecommender get _recommender =>
      widget.recommender ?? OptimizationModRecommender.instance;

  bool get _collapsed => _collapsedInstances.contains(widget.instance.id);

  @override
  void initState() {
    super.initState();
    _signature = OptimizationModRecommender.signatureFor(
      widget.instance,
      widget.installed,
    );
    _load();
  }

  @override
  void didUpdateWidget(OptimizationRecommendationsCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextSignature = OptimizationModRecommender.signatureFor(
      widget.instance,
      widget.installed,
    );
    if (oldWidget.instance.id != widget.instance.id ||
        oldWidget.recommender != widget.recommender ||
        nextSignature != _signature) {
      _signature = nextSignature;
      _load();
    }
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (widget.instance.loader.toLowerCase() == 'vanilla') {
      if (_recommendations.isNotEmpty) {
        setState(() => _recommendations = const []);
      }
      return;
    }

    final token = ++_loadToken;
    if (forceRefresh && mounted) {
      setState(() => _refreshing = true);
    }

    try {
      final results = await _recommender.recommend(
        instance: widget.instance,
        installed: widget.installed,
        limit: widget.limit,
        forceRefresh: forceRefresh,
      );
      if (!mounted || token != _loadToken) return;
      setState(() {
        _recommendations = results;
        _refreshing = false;
      });
    } catch (_) {
      if (!mounted || token != _loadToken) return;
      setState(() => _refreshing = false);
    }
  }

  Future<void> _quickAdd(RecommendedOptimizationMod rec) async {
    final id = rec.project.id;
    if (_installing.contains(id) || _addingAll) return;
    setState(() => _installing.add(id));
    try {
      await ModInstallFlow.install(
        context: context,
        repository: widget.repository,
        instance: widget.instance,
        project: rec.project,
        version: rec.version,
        kind: 'mod',
      );
    } finally {
      if (mounted) {
        setState(() => _installing.remove(id));
      }
    }
  }

  Future<void> _addAll() async {
    if (_addingAll || _recommendations.isEmpty) return;
    final batch = List<RecommendedOptimizationMod>.of(_recommendations);
    setState(() => _addingAll = true);
    try {
      for (final rec in batch) {
        if (!mounted) break;
        final id = rec.project.id;
        setState(() => _installing.add(id));
        try {
          await ModInstallFlow.install(
            context: context,
            repository: widget.repository,
            instance: widget.instance,
            project: rec.project,
            version: rec.version,
            kind: 'mod',
          );
        } finally {
          if (mounted) {
            setState(() => _installing.remove(id));
          }
        }
      }
    } finally {
      if (mounted) {
        setState(() => _addingAll = false);
      }
    }
  }

  void _openProject(RecommendedOptimizationMod rec) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: RouteSettings(
          arguments: LauncherRouteInfo(title: rec.project.title),
        ),
        builder: (_) => ProjectDetailPage(
          projectId: rec.project.id,
          instance: widget.instance,
          kind: 'mod',
          repository: widget.repository,
        ),
      ),
    );
  }

  void _toggleCollapsed() => setState(() {
    if (!_collapsedInstances.remove(widget.instance.id)) {
      _collapsedInstances.add(widget.instance.id);
    }
  });

  @override
  Widget build(BuildContext context) {
    if (_recommendations.isEmpty) {
      return const SizedBox.shrink();
    }

    final luma = context.luma;
    final t = L.of(context);
    final brand = launcherBrand(luma);
    final collapsed = _collapsed;

    return Padding(
      padding: widget.margin,
      child: Container(
        decoration: BoxDecoration(
          color: luma.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: luma.border.withValues(alpha: 0.6)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: luma.surfaceHover.withValues(alpha: 0.45),
            child: InkWell(
              onTap: _toggleCollapsed,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                child: Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: brand.fill.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Icon(
                        Icons.speed_rounded,
                        size: 18,
                        color: brand.fill,
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t.mcOptimizeTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: luma.textPrimary,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            t.mcOptimizeSubtitle(
                              prettyTag(widget.instance.loader),
                              widget.instance.versionId,
                            ),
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
                    if (!collapsed && _recommendations.length > 1) ...[
                      const SizedBox(width: 8),
                      _AddAllPill(
                        label: _addingAll
                            ? t.mcOptimizeAddingAll
                            : t.mcOptimizeAddAll(_recommendations.length),
                        busy: _addingAll,
                        onTap: _addingAll ? null : _addAll,
                      ),
                    ],
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: t.commonRefresh,
                      onPressed: _refreshing || _addingAll
                          ? null
                          : () => _load(forceRefresh: true),
                      icon: _refreshing
                          ? SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: luma.textSecondary,
                              ),
                            )
                          : Icon(
                              Icons.refresh_rounded,
                              size: 18,
                              color: luma.textSecondary,
                            ),
                    ),
                    IconButton(
                      tooltip: collapsed
                          ? t.mcLauncherShowSection
                          : t.mcLauncherHideSection,
                      onPressed: _toggleCollapsed,
                      icon: AnimatedRotation(
                        turns: collapsed ? 0.5 : 0,
                        duration: const Duration(milliseconds: 160),
                        child: Icon(
                          Icons.expand_less_rounded,
                          color: luma.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 180),
            alignment: Alignment.topCenter,
            child: collapsed
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.all(12),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        const gap = 10.0;
                        final columns = constraints.maxWidth >= 980
                            ? 3
                            : constraints.maxWidth >= 580
                            ? 2
                            : 1;
                        final width =
                            (constraints.maxWidth - gap * (columns - 1)) /
                            columns;
                        return Wrap(
                          spacing: gap,
                          runSpacing: gap,
                          children: [
                            for (final rec in _recommendations)
                              SizedBox(
                                width: width,
                                child: _RecommendationTile(
                                  key: ValueKey('opt-rec:${rec.project.id}'),
                                  recommendation: rec,
                                  installing: _installing.contains(
                                    rec.project.id,
                                  ),
                                  disabled: _addingAll,
                                  onOpen: () => _openProject(rec),
                                  onAdd: () => _quickAdd(rec),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
      ),
    );
  }
}

class _AddAllPill extends StatefulWidget {
  const _AddAllPill({
    required this.label,
    required this.busy,
    required this.onTap,
  });

  final String label;
  final bool busy;
  final VoidCallback? onTap;

  @override
  State<_AddAllPill> createState() => _AddAllPillState();
}

class _AddAllPillState extends State<_AddAllPill> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final brand = launcherBrand(luma);
    final enabled = widget.onTap != null;
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: _hovering && enabled
                ? brand.fill.withValues(alpha: 0.24)
                : brand.fill.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: brand.fill.withValues(alpha: 0.4)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.busy)
                SizedBox(
                  width: 13,
                  height: 13,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: brand.fill,
                  ),
                )
              else
                Icon(Icons.bolt_rounded, size: 15, color: brand.fill),
              const SizedBox(width: 5),
              Text(
                widget.label,
                style: TextStyle(
                  color: brand.fill,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecommendationTile extends StatefulWidget {
  const _RecommendationTile({
    super.key,
    required this.recommendation,
    required this.installing,
    required this.disabled,
    required this.onOpen,
    required this.onAdd,
  });

  final RecommendedOptimizationMod recommendation;
  final bool installing;
  final bool disabled;
  final VoidCallback onOpen;
  final VoidCallback onAdd;

  @override
  State<_RecommendationTile> createState() => _RecommendationTileState();
}

class _RecommendationTileState extends State<_RecommendationTile> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final brand = launcherBrand(luma);
    final hit = widget.recommendation.hit;
    final depCount = widget.recommendation.requiredDependencies.length;
    final accent = modrinthAccentOf(hit.color) ?? brand.fill;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        onTap: widget.onOpen,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: _hovering
                ? luma.surfaceHover
                : luma.background.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _hovering
                  ? brand.fill.withValues(alpha: 0.45)
                  : luma.border.withValues(alpha: 0.6),
            ),
          ),
          child: Row(
            children: [
              ModrinthThumb(
                url: hit.iconUrl,
                kind: 'mod',
                size: 40,
                accent: accent,
                radius: 10,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hit.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hit.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: luma.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(
                          Icons.download_rounded,
                          size: 12.5,
                          color: luma.textMuted,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          formatCompactCount(hit.downloads),
                          style: TextStyle(
                            color: luma.textMuted,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (depCount > 0) ...[
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              t.mcOptimizeWithDeps(depCount),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: luma.textMuted,
                                fontSize: 11.5,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _QuickAddButton(
                label: t.mcOptimizeQuickAdd,
                installing: widget.installing,
                disabled: widget.disabled,
                onTap: widget.onAdd,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickAddButton extends StatefulWidget {
  const _QuickAddButton({
    required this.label,
    required this.installing,
    required this.disabled,
    required this.onTap,
  });

  final String label;
  final bool installing;
  final bool disabled;
  final VoidCallback onTap;

  @override
  State<_QuickAddButton> createState() => _QuickAddButtonState();
}

class _QuickAddButtonState extends State<_QuickAddButton> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final brand = launcherBrand(luma);
    final active = !widget.installing && !widget.disabled;
    return MouseRegion(
      cursor: active ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        onTap: active ? widget.onTap : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: active
                ? (_hovering ? brand.hover : brand.fill)
                : brand.fill.withValues(alpha: 0.25),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.installing)
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: brand.onFill,
                  ),
                )
              else
                Icon(Icons.add_rounded, size: 16, color: brand.onFill),
              const SizedBox(width: 4),
              Text(
                widget.label,
                style: TextStyle(
                  color: brand.onFill,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
