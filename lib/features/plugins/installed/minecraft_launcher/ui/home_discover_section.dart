import 'package:flutter/material.dart';

import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../logic/home_discover.dart';
import '../logic/mod_install_flow.dart';
import '../logic/modpack_install_flow.dart';
import '../logic/modrinth_api_client.dart';
import '../minecraft_launcher_repository.dart';
import 'launcher_kit.dart';
import 'modrinth_ui.dart';
import 'project_detail_page.dart';

/// Trending Modrinth projects shown on the launcher's Home page below the
/// Library, with a kind switcher (Modpacks, Mods, Shaders, Resource packs),
/// one-click install and a shortcut to the full Discover page.
class HomeDiscoverSection extends StatefulWidget {
  const HomeDiscoverSection({
    super.key,
    required this.repository,
    this.feed,
  });

  final MinecraftLauncherRepository repository;
  final HomeDiscoverFeed? feed;

  @override
  State<HomeDiscoverSection> createState() => _HomeDiscoverSectionState();
}

class _HomeDiscoverSectionState extends State<HomeDiscoverSection> {
  String _kind = kHomeDiscoverKinds.first;
  bool _collapsed = false;
  List<ModrinthSearchHit> _hits = const [];
  bool _loading = true;
  String? _error;
  final Set<String> _installing = <String>{};
  int _loadToken = 0;

  HomeDiscoverFeed get _feed => widget.feed ?? HomeDiscoverFeed.instance;

  @override
  void initState() {
    super.initState();
    _load(_kind);
  }

  Future<void> _load(String kind, {bool forceRefresh = false}) async {
    final token = ++_loadToken;
    final cached = forceRefresh ? null : _feed.peek(kind);
    if (cached != null) {
      setState(() {
        _kind = kind;
        _hits = cached;
        _loading = false;
        _error = null;
      });
      return;
    }

    setState(() {
      _kind = kind;
      _loading = true;
      _error = null;
      if (!forceRefresh) _hits = const [];
    });

    try {
      final hits = await _feed.load(kind, forceRefresh: forceRefresh);
      if (!mounted || token != _loadToken) return;
      setState(() {
        _hits = hits;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || token != _loadToken) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  Future<void> _openProject(ModrinthSearchHit hit) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: RouteSettings(arguments: LauncherRouteInfo(title: hit.title)),
        builder: (_) => ProjectDetailPage(
          projectId: hit.projectId,
          instance: null,
          kind: _kind,
          repository: widget.repository,
        ),
      ),
    );
  }

  Future<void> _quickInstall(ModrinthSearchHit hit) async {
    if (_installing.contains(hit.projectId)) return;
    if (_kind == 'modpack') {
      setState(() => _installing.add(hit.projectId));
      final id = await ModpackInstallFlow.install(
        context: context,
        repository: widget.repository,
        projectId: hit.projectId,
      );
      if (!mounted) return;
      setState(() => _installing.remove(hit.projectId));
      if (id != null) {
        final instance = await widget.repository.watchInstance(id).first;
        if (instance != null && mounted) {
          await openInstancePage(context, instance);
        }
      }
      return;
    }

    final instances = await widget.repository.watchInstances().first;
    if (!mounted) return;
    if (instances.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(L.of(context).mcLauncherCreateInstanceFirst)),
      );
      return;
    }
    final target = await pickInstance(
      context,
      instances,
      projectTitle: hit.title,
    );
    if (target == null || !mounted) return;
    setState(() => _installing.add(hit.projectId));
    await ModInstallFlow.installLatest(
      context: context,
      repository: widget.repository,
      instance: target,
      projectId: hit.projectId,
      kind: _kind,
    );
    if (!mounted) return;
    setState(() => _installing.remove(hit.projectId));
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final nav = LauncherNav.maybeOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        McSectionTitle(
          t.mcLauncherDiscover,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: t.commonRefresh,
                onPressed: _loading
                    ? null
                    : () => _load(_kind, forceRefresh: true),
                icon: Icon(
                  Icons.refresh_rounded,
                  size: 19,
                  color: luma.textSecondary,
                ),
              ),
              if (nav != null) ...[
                const SizedBox(width: 4),
                _BrowseAllButton(
                  label: t.mcLauncherBrowseAll,
                  onTap: () => nav.openSection(LauncherSection.discover),
                ),
              ],
              const SizedBox(width: 4),
              IconButton(
                tooltip: _collapsed
                    ? t.mcLauncherShowSection
                    : t.mcLauncherHideSection,
                onPressed: () => setState(() => _collapsed = !_collapsed),
                icon: AnimatedRotation(
                  turns: _collapsed ? 0.5 : 0,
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
        AnimatedSize(
          duration: const Duration(milliseconds: 180),
          alignment: Alignment.topCenter,
          child: _collapsed
              ? const SizedBox(width: double.infinity)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final kind in kHomeDiscoverKinds)
                          _KindChip(
                            icon: contentKindIcon(kind),
                            label: contentKindLabel(t, kind),
                            selected: _kind == kind,
                            onTap: () {
                              if (kind != _kind) _load(kind);
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _body(context),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _body(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    if (_loading && _hits.isEmpty) {
      return _cardGrid(
        children: [for (var i = 0; i < 6; i++) const _DiscoverSkeletonCard()],
      );
    }
    if (_error != null && _hits.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: luma.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: luma.border.withValues(alpha: 0.6)),
        ),
        child: Row(
          children: [
            Icon(Icons.cloud_off_rounded, size: 20, color: luma.textMuted),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                t.mcModrinthUnreachable,
                style: TextStyle(color: luma.textSecondary, fontSize: 13.5),
              ),
            ),
            const SizedBox(width: 12),
            OutlinedButton.icon(
              onPressed: () => _load(_kind, forceRefresh: true),
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: Text(t.commonRetry),
            ),
          ],
        ),
      );
    }
    return _cardGrid(
      children: [
        for (final hit in _hits)
          _DiscoverCard(
            key: ValueKey('discover:${hit.projectId}'),
            hit: hit,
            installing: _installing.contains(hit.projectId),
            onOpen: () => _openProject(hit),
            onInstall: () => _quickInstall(hit),
          ),
      ],
    );
  }

  Widget _cardGrid({required List<Widget> children}) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 12.0;
        final columns = constraints.maxWidth >= 980
            ? 3
            : constraints.maxWidth >= 600
            ? 2
            : 1;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final child in children) SizedBox(width: width, child: child),
          ],
        );
      },
    );
  }
}

class _KindChip extends StatefulWidget {
  const _KindChip({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_KindChip> createState() => _KindChipState();
}

class _KindChipState extends State<_KindChip> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final brand = launcherBrand(luma);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: widget.selected
                ? brand.fill.withValues(alpha: 0.16)
                : (_hovering ? luma.surfaceHover : luma.surface),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: widget.selected
                  ? brand.fill.withValues(alpha: 0.6)
                  : luma.border.withValues(alpha: 0.6),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                widget.icon,
                size: 16,
                color: widget.selected ? brand.fill : luma.textSecondary,
              ),
              const SizedBox(width: 7),
              Text(
                widget.label,
                style: TextStyle(
                  color: widget.selected ? luma.textPrimary : luma.textSecondary,
                  fontSize: 13,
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

class _BrowseAllButton extends StatefulWidget {
  const _BrowseAllButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  State<_BrowseAllButton> createState() => _BrowseAllButtonState();
}

class _BrowseAllButtonState extends State<_BrowseAllButton> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            color: _hovering ? luma.surfaceHover : luma.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: luma.border.withValues(alpha: 0.6)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.label,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.arrow_forward_rounded,
                size: 15,
                color: luma.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DiscoverCard extends StatefulWidget {
  const _DiscoverCard({
    super.key,
    required this.hit,
    required this.installing,
    required this.onOpen,
    required this.onInstall,
  });

  final ModrinthSearchHit hit;
  final bool installing;
  final VoidCallback onOpen;
  final VoidCallback onInstall;

  @override
  State<_DiscoverCard> createState() => _DiscoverCardState();
}

class _DiscoverCardState extends State<_DiscoverCard> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final brand = launcherBrand(luma);
    final hit = widget.hit;
    final accent = modrinthAccentOf(hit.color) ?? brand.fill;
    final bannerUrl = hit.featuredGallery ?? hit.gallery.firstOrNull;
    final surface = _hovering ? luma.surfaceHover : luma.surface;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        onTap: widget.onOpen,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: _hovering
                  ? brand.fill.withValues(alpha: 0.45)
                  : luma.border.withValues(alpha: 0.6),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 88,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _banner(bannerUrl, accent, surface),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            surface.withValues(alpha: 0.85),
                          ],
                          stops: const [0.45, 1.0],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        ModrinthThumb(
                          url: hit.iconUrl,
                          kind: hit.projectType,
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
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (hit.author != null)
                                Text(
                                  t.mcLauncherByAuthor(hit.author!),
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
                        _InstallIconButton(
                          tooltip: t.commonInstall,
                          installing: widget.installing,
                          onTap: widget.onInstall,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 34,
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
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Icon(
                          Icons.download_rounded,
                          size: 14,
                          color: luma.textMuted,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          formatCompactCount(hit.downloads),
                          style: TextStyle(
                            color: luma.textSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Icon(
                          Icons.favorite_outline_rounded,
                          size: 13.5,
                          color: luma.textMuted,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          formatCompactCount(hit.follows),
                          style: TextStyle(
                            color: luma.textSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    if (hit.displayCategories.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final tag in hit.displayCategories.take(2))
                            ModrinthTag(
                              icon: modrinthTagIcon(tag),
                              label: prettyTag(tag),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _banner(String? url, Color accent, Color surface) {
    final fallback = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(accent.withValues(alpha: 0.30), surface),
            Color.alphaBlend(accent.withValues(alpha: 0.08), surface),
          ],
        ),
      ),
    );
    if (url == null) return fallback;
    return Image.network(
      url,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => fallback,
    );
  }
}

class _InstallIconButton extends StatelessWidget {
  const _InstallIconButton({
    required this.tooltip,
    required this.installing,
    required this.onTap,
  });

  final String tooltip;
  final bool installing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final brand = launcherBrand(luma);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: brand.fill.withValues(alpha: 0.16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: brand.fill.withValues(alpha: 0.4)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: installing ? null : onTap,
          child: SizedBox(
            width: 34,
            height: 34,
            child: Center(
              child: installing
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: brand.fill,
                      ),
                    )
                  : Icon(
                      Icons.download_rounded,
                      size: 18,
                      color: brand.fill,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DiscoverSkeletonCard extends StatelessWidget {
  const _DiscoverSkeletonCard();

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final bar = luma.surfaceHover;
    return Container(
      height: 214,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: luma.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: luma.border.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(height: 88, color: bar.withValues(alpha: 0.7)),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: bar,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            height: 12,
                            width: 120,
                            decoration: BoxDecoration(
                              color: bar,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            height: 10,
                            width: 72,
                            decoration: BoxDecoration(
                              color: bar.withValues(alpha: 0.7),
                              borderRadius: BorderRadius.circular(5),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  height: 10,
                  decoration: BoxDecoration(
                    color: bar.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  height: 10,
                  width: 160,
                  decoration: BoxDecoration(
                    color: bar.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
