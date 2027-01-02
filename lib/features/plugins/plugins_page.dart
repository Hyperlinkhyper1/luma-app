import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../app/home_widgets.dart';
import '../../app/update/app_version.dart';
import '../../app/widgets.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/luma_theme.dart';
import '../../settings/ai_features.dart';
import '../../settings/settings_controller.dart';
import '../../settings/settings_scope.dart';
import 'builtin_plugins.dart';
import 'plugin_catalog_service.dart';
import 'plugin_icons.dart';
import 'plugin_l10n.dart';
import 'plugin_repository.dart';
import 'plugin_scope.dart';

enum _SortMode { relevance, nameAsc, nameDesc }

enum _PriceFilter { all, free, paid }

/// The Plugins marketplace: a Modrinth-style browser fetched live from the
/// luma-app GitHub repo's `plugins/` folder. Newly compiled plugins may add
/// bundled metadata until their registry entry is published. A plugin only
/// gets its own nav rail icon once the user downloads it.
class PluginsPage extends StatefulWidget {
  const PluginsPage({
    super.key,
    required this.onOpenPlugin,
    this.onOpenSection,
    this.focusRequest,
    @visibleForTesting this.catalogService,
  });

  /// Called with a plugin id when the user opens an already-installed plugin.
  final ValueChanged<String> onOpenPlugin;

  /// Called with a shell section index when the user opens a built-in
  /// plugin ([kBuiltInPlugins]).
  final ValueChanged<int>? onOpenSection;

  /// A plugin id whose detail page should open, e.g. from a home-screen
  /// widget for a plugin that isn't installed yet. Cleared once handled.
  final ValueNotifier<String?>? focusRequest;

  /// Where the catalog is read from; null reads the published one.
  final PluginCatalogService? catalogService;

  @override
  State<PluginsPage> createState() => _PluginsPageState();
}

class _PluginsPageState extends State<PluginsPage> {
  late final _service = widget.catalogService ?? PluginCatalogService();
  late Future<List<PluginCatalogEntry>> _catalog = _service.fetchCatalog();

  final _searchController = TextEditingController();
  String _query = '';
  _SortMode _sort = _SortMode.relevance;
  _PriceFilter _priceFilter = _PriceFilter.all;
  final Set<String> _selectedTags = {};
  bool _showTags = false;

  // Non-null while the detail page for a plugin is open, taking priority
  // over the marketplace list.
  PluginCatalogEntry? _detailEntry;

  @override
  void initState() {
    super.initState();
    widget.focusRequest?.addListener(_onFocusRequest);
    _onFocusRequest();
  }

  @override
  void didUpdateWidget(PluginsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusRequest != widget.focusRequest) {
      oldWidget.focusRequest?.removeListener(_onFocusRequest);
      widget.focusRequest?.addListener(_onFocusRequest);
      _onFocusRequest();
    }
  }

  @override
  void dispose() {
    widget.focusRequest?.removeListener(_onFocusRequest);
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _onFocusRequest() async {
    final request = widget.focusRequest;
    final id = request?.value;
    if (request == null || id == null) return;
    final List<PluginCatalogEntry> catalog;
    try {
      catalog = await _catalog;
    } catch (_) {
      return;
    }
    if (!mounted || request.value != id) return;
    request.value = null;
    for (final entry in catalog) {
      if (entry.id == id) {
        setState(() => _detailEntry = entry);
        return;
      }
    }
  }

  List<PluginCatalogEntry> _applyFilters(
    L t,
    List<PluginCatalogEntry> plugins,
  ) {
    final lang = t.localeName;
    var result = plugins.where((entry) {
      if (_query.isNotEmpty) {
        final q = _query.toLowerCase();
        final matches =
            entry.name.toLowerCase().contains(q) ||
            entry.nameIn(lang).toLowerCase().contains(q) ||
            entry.description.toLowerCase().contains(q) ||
            entry.descriptionIn(lang).toLowerCase().contains(q) ||
            entry.tags.any(
              (tag) =>
                  tag.toLowerCase().contains(q) ||
                  pluginTagLabel(t, tag).toLowerCase().contains(q),
            );
        if (!matches) return false;
      }
      if (_selectedTags.isNotEmpty &&
          !_selectedTags.any((t) => entry.tags.contains(t))) {
        return false;
      }
      if (_priceFilter == _PriceFilter.free && !entry.free) return false;
      if (_priceFilter == _PriceFilter.paid && entry.free) return false;
      return true;
    }).toList();

    switch (_sort) {
      case _SortMode.relevance:
        break;
      case _SortMode.nameAsc:
        result.sort((a, b) => a.nameIn(lang).compareTo(b.nameIn(lang)));
      case _SortMode.nameDesc:
        result.sort((a, b) => b.nameIn(lang).compareTo(a.nameIn(lang)));
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final repo = PluginScope.of(context);
    final settings = SettingsScope.of(context);
    final t = L.of(context);
    final aiEnabled = aiFeaturesEnabled(context);
    final builtIns = [
      for (final plugin in kBuiltInPlugins)
        if (aiEnabled || plugin.sectionIndex != kAssistantSectionIndex)
          plugin.toCatalogEntry(t),
    ];
    final builtInEpoch = DateTime.fromMillisecondsSinceEpoch(0);

    return StreamBuilder<List<InstalledPluginRecord>>(
      stream: repo.watchInstalled(),
      builder: (context, installedSnap) {
        final installedById = {
          for (final entry in builtIns)
            if (!settings.removedBuiltIns.contains(entry.id))
              entry.id: InstalledPluginRecord(
                pluginId: entry.id,
                name: entry.name,
                icon: entry.icon,
                version: entry.version,
                installedAt: builtInEpoch,
                downloadCount: 0,
              ),
          for (final p in installedSnap.data ?? const <InstalledPluginRecord>[])
            p.pluginId: p,
        };

        return FutureBuilder<List<PluginCatalogEntry>>(
          future: _catalog,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.4),
                ),
              );
            }
            final allPlugins = [
              ...builtIns,
              if (!snap.hasError)
                for (final entry in snap.data ?? const <PluginCatalogEntry>[])
                  if (aiEnabled || !isAiPlugin(entry.id)) entry,
            ];
            if (allPlugins.isEmpty) {
              return LumaEmptyState(
                icon: Icons.extension_rounded,
                title: t.marketplaceEmpty,
              );
            }

            final allTags = <String>{
              for (final p in allPlugins) ...p.tags,
            }.toList()..sort();

            final plugins = _applyFilters(t, allPlugins);
            final detailEntry = _detailEntry;
            final catalogError = snap.hasError
                ? LumaEmptyState(
                    icon: Icons.cloud_off_rounded,
                    title: t.marketplaceLoadFailed,
                    subtitle: t.marketplaceLoadFailedDetail,
                    action: LumaGhostButton(
                      label: t.commonRetry,
                      icon: Icons.refresh_rounded,
                      onTap: () =>
                          setState(() => _catalog = _service.fetchCatalog()),
                    ),
                  )
                : null;

            return AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: detailEntry != null
                  ? _PluginDetailView(
                      key: ValueKey('detail-${detailEntry.id}'),
                      entry: detailEntry,
                      record: installedById[detailEntry.id],
                      repo: repo,
                      service: _service,
                      onOpen: () => widget.onOpenPlugin(detailEntry.id),
                      onBack: () => setState(() => _detailEntry = null),
                    )
                  : _buildList(
                      context,
                      plugins: plugins,
                      allTags: allTags,
                      installedById: installedById,
                      repo: repo,
                      settings: settings,
                      catalogError: catalogError,
                    ),
            );
          },
        );
      },
    );
  }

  Widget _buildList(
    BuildContext context, {
    required List<PluginCatalogEntry> plugins,
    required List<String> allTags,
    required Map<String, InstalledPluginRecord> installedById,
    required PluginRepository repo,
    required SettingsController settings,
    Widget? catalogError,
  }) {
    final t = L.of(context);
    // A single scrollable (instead of a pinned header Column next to a
    // separately-scrolling ListView) so the search/filter controls scroll
    // away with the tiles rather than clipping them behind a static bar.
    return CustomScrollView(
      key: const ValueKey('list'),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _SearchField(
                  controller: _searchController,
                  onChanged: (v) => setState(() => _query = v),
                ),
                const SizedBox(height: 12),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    _SortDropdown(
                      value: _sort,
                      onChanged: (v) => setState(() => _sort = v),
                    ),
                    _PriceFilterPills(
                      value: _priceFilter,
                      onChanged: (v) => setState(() => _priceFilter = v),
                    ),
                    Text(
                      t.marketplaceCount(plugins.length),
                      style: TextStyle(
                        color: context.luma.textMuted,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                if (allTags.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => setState(() => _showTags = !_showTags),
                        icon: Icon(_showTags ? Icons.expand_less : Icons.tune),
                        label: Text(t.galleryPageCategories),
                      ),
                      for (final tag in _selectedTags)
                        InputChip(
                          label: Text(pluginTagLabel(t, tag)),
                          onDeleted: () =>
                              setState(() => _selectedTags.remove(tag)),
                        ),
                    ],
                  ),
                  if (_showTags)
                    LayoutBuilder(
                      builder: (context, constraints) {
                        // A full Wrap of every category tag can run to 5-6
                        // rows on a phone-width screen, burying the actual
                        // plugin list below the fold. Below this width, show
                        // the tags as a single horizontally-scrolling row
                        // instead so filters stay reachable without the
                        // clutter.
                        final compact = constraints.maxWidth < 640;
                        final chips = [
                          for (final tag in allTags)
                            _TagFilterChip(
                              label: pluginTagLabel(t, tag),
                              selected: _selectedTags.contains(tag),
                              onTap: () => setState(() {
                                if (!_selectedTags.remove(tag)) {
                                  _selectedTags.add(tag);
                                }
                              }),
                            ),
                        ];
                        if (!compact) {
                          return Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: chips,
                          );
                        }
                        return SizedBox(
                          height: 36,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: chips.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 8),
                            itemBuilder: (context, i) => chips[i],
                          ),
                        );
                      },
                    ),
                ],
              ],
            ),
          ),
        ),
        if (plugins.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: LumaEmptyState(
              icon: Icons.search_off_rounded,
              title: t.marketplaceNoMatches,
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
            sliver: SliverList.separated(
              itemCount: plugins.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, i) {
                final entry = plugins[i];
                final builtIn = builtInPluginById(entry.id);
                if (builtIn != null) {
                  final installed = installedById.containsKey(entry.id);
                  void open() => widget.onOpenSection?.call(builtIn.sectionIndex);
                  return _PluginTile(
                    entry: entry,
                    record: installedById[entry.id],
                    builtIn: true,
                    onInstall: () async =>
                        settings.setBuiltInInstalled(entry.id, true),
                    onRemove: () => _removeBuiltIn(settings, builtIn),
                    onOpen: open,
                    onOpenDetail: installed ? open : () {},
                  );
                }
                return _PluginTile(
                  entry: entry,
                  record: installedById[entry.id],
                  onInstall: () => repo.install(entry),
                  onRemove: () async {
                    try {
                      await repo.uninstall(entry.id);
                    } catch (error) {
                      if (context.mounted) {
                        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                          SnackBar(content: Text(t.commonErrorDetail('$error'))),
                        );
                      }
                    }
                  },
                  onOpen: () => widget.onOpenPlugin(entry.id),
                  onOpenDetail: () => setState(() => _detailEntry = entry),
                );
              },
            ),
          ),
        if (catalogError != null)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
            sliver: SliverToBoxAdapter(child: catalogError),
          ),
      ],
    );
  }

  void _removeBuiltIn(SettingsController settings, BuiltInPlugin plugin) {
    settings.setBuiltInInstalled(plugin.id, false);
    final t = L.of(context);
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(t.marketplaceBuiltInRemoved(plugin.name(t)))),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.controller, required this.onChanged});

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: luma.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: luma.border),
      ),
      child: Row(
        children: [
          Icon(Icons.search_rounded, size: 19, color: luma.textMuted),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              style: TextStyle(color: luma.textPrimary, fontSize: 14),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                filled: false,
                hintText: L.of(context).marketplaceSearchHint,
                hintStyle: TextStyle(color: luma.textMuted, fontSize: 14),
              ),
            ),
          ),
          if (controller.text.isNotEmpty)
            GestureDetector(
              onTap: () {
                controller.clear();
                onChanged('');
              },
              child: Icon(Icons.close_rounded, size: 17, color: luma.textMuted),
            ),
        ],
      ),
    );
  }
}

class _SortDropdown extends StatelessWidget {
  const _SortDropdown({required this.value, required this.onChanged});

  final _SortMode value;
  final ValueChanged<_SortMode> onChanged;

  static String _label(L t, _SortMode mode) => switch (mode) {
    _SortMode.relevance => t.marketplaceSortRelevance,
    _SortMode.nameAsc => t.marketplaceSortNameAsc,
    _SortMode.nameDesc => t.marketplaceSortNameDesc,
  };

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return LayoutBuilder(
      builder: (context, constraints) => ConstrainedBox(
        constraints: BoxConstraints(maxWidth: constraints.maxWidth),
        child: Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: luma.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: luma.border),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<_SortMode>(
              value: value,
              isDense: true,
              isExpanded: constraints.maxWidth < 340,
              icon: Icon(
                Icons.expand_more_rounded,
                size: 18,
                color: luma.textMuted,
              ),
              dropdownColor: luma.surface,
              borderRadius: BorderRadius.circular(10),
              style: TextStyle(
                color: luma.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
              items: [
                for (final mode in _SortMode.values)
                  DropdownMenuItem(
                    value: mode,
                    child: Text(
                      t.marketplaceSortBy(_label(t, mode)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              selectedItemBuilder: (context) => [
                for (final mode in _SortMode.values)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      t.marketplaceSortBy(_label(t, mode)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (v) {
                if (v != null) onChanged(v);
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _PriceFilterPills extends StatelessWidget {
  const _PriceFilterPills({required this.value, required this.onChanged});

  final _PriceFilter value;
  final ValueChanged<_PriceFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final options = [
      (_PriceFilter.all, t.commonAll),
      (_PriceFilter.free, t.pluginTagFree),
      (_PriceFilter.paid, t.pluginTagPaid),
    ];
    return Container(
      height: 38,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: luma.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: luma.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (mode, label) in options)
            GestureDetector(
              onTap: () => onChanged(mode),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                alignment: Alignment.center,
                height: 32,
                decoration: BoxDecoration(
                  color: value == mode ? luma.accentSubtle : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    color: value == mode ? luma.accent : luma.textSecondary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TagFilterChip extends StatefulWidget {
  const _TagFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_TagFilterChip> createState() => _TagFilterChipState();
}

class _TagFilterChipState extends State<_TagFilterChip> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final selected = widget.selected;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: selected
                ? luma.accentSubtle
                : (_hovering ? luma.surfaceHover : luma.surface),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: selected ? luma.accent : luma.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) ...[
                Icon(Icons.check_rounded, size: 14, color: luma.accent),
                const SizedBox(width: 4),
              ],
              Text(
                widget.label,
                style: TextStyle(
                  color: selected ? luma.accent : luma.textSecondary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PluginTile extends StatefulWidget {
  const _PluginTile({
    required this.entry,
    required this.record,
    required this.onInstall,
    required this.onRemove,
    required this.onOpen,
    required this.onOpenDetail,
    this.builtIn = false,
  });

  final PluginCatalogEntry entry;

  /// Non-null when the plugin is installed on this device; carries the
  /// installed version so the tile can offer a per-plugin update.
  final InstalledPluginRecord? record;
  final Future<void> Function() onInstall;
  final VoidCallback onRemove;
  final VoidCallback onOpen;

  /// Whether this is one of luma's own sections ([kBuiltInPlugins]).
  final bool builtIn;

  /// Opens the plugin's full detail page (tapping anywhere on the tile
  /// except the action buttons).
  final VoidCallback onOpenDetail;

  @override
  State<_PluginTile> createState() => _PluginTileState();
}

class _PluginTileState extends State<_PluginTile> {
  bool _hovering = false;
  bool _actionBusy = false;
  String? _error;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final entry = widget.entry;
    final record = widget.record;
    final installed = record != null;
    final hasUpdate =
        installed && AppVersion.compare(entry.version, record.version) > 0;
    final t = L.of(context);

    final openButton = LumaGhostButton(
      label: t.commonOpen,
      icon: Icons.open_in_new_rounded,
      onTap: widget.onOpen,
    );

    // Present while the plugin needs downloading or updating, and kept
    // mounted while its animation runs even after the install record lands.
    final actionButton = (!installed || hasUpdate || _actionBusy)
        ? _PluginActionButton(
            onInstall: widget.onInstall,
            isUpdate: installed,
            onError: (e) {
              if (mounted) setState(() => _error = e);
            },
            onBusyChanged: (b) {
              if (mounted) setState(() => _actionBusy = b);
            },
          )
        : null;

    final deleteButton = Tooltip(
      message: t.marketplaceRemovePlugin,
      child: IconButton(
        icon: Icon(
          Icons.delete_outline_rounded,
          color: luma.textMuted,
          size: 20,
        ),
        onPressed: widget.onRemove,
      ),
    );

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onOpenDetail,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: luma.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: _hovering
                  ? luma.accent.withValues(alpha: 0.5)
                  : luma.border,
            ),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              // A fixed 64px icon + a fixed 152px button leaves almost no
              // room for the name/description on a phone-width card, so
              // below this width the action row drops beneath the text
              // instead of squeezing it.
              final narrow = constraints.maxWidth < 420;

              final header = Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LumaIconBadge(
                    icon: pluginIconFor(entry.icon),
                    color: luma.accent,
                    size: narrow ? 48 : 64,
                  ),
                  SizedBox(width: narrow ? 14 : 20),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 10,
                          runSpacing: 6,
                          children: [
                            Text(
                              entry.nameIn(t.localeName),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: luma.textPrimary,
                                fontSize: 19,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (widget.builtIn)
                              _CategoryChip(
                                label: t.marketplacePreinstalled,
                                luma: luma,
                              ),
                            for (final tag in entry.tags.take(2))
                              _CategoryChip(
                                label: pluginTagLabel(t, tag),
                                luma: luma,
                              ),
                            if (!entry.free)
                              _CategoryChip(label: t.pluginTagPaid, luma: luma),
                            if (entry.requiresAccount)
                              _CategoryChip(
                                label: t.commonAccountRequired,
                                luma: luma,
                              ),
                            if (hasUpdate)
                              _CategoryChip(
                                label: t.marketplaceUpdateAvailable,
                                luma: luma,
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          entry.descriptionIn(t.localeName),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: luma.textSecondary,
                            fontSize: 13.5,
                            height: 1.45,
                          ),
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 6),
                          Text(
                            _error!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: luma.danger, fontSize: 11),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (!narrow) ...[
                    const SizedBox(width: 20),
                    SizedBox(
                      width: 152,
                      child: actionButton == null
                          ? openButton
                          : (installed && !_actionBusy
                                ? Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      actionButton,
                                      const SizedBox(height: 8),
                                      openButton,
                                    ],
                                  )
                                : actionButton),
                    ),
                    if (installed) ...[const SizedBox(width: 8), deleteButton],
                  ],
                ],
              );

              if (!narrow) return header;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  header,
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(child: actionButton ?? openButton),
                      if (actionButton != null &&
                          installed &&
                          !_actionBusy) ...[
                        const SizedBox(width: 8),
                        Expanded(child: openButton),
                      ],
                      if (installed) ...[
                        const SizedBox(width: 8),
                        deleteButton,
                      ],
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

enum _ActionPhase { idle, busy, done }

/// The Download / Update button on a plugin tile and detail page.
///
/// Runs the actual install/update, but always holds an animated in-progress
/// state on screen for at least 3 seconds (even when the network round trip
/// is faster) so the action reads as deliberate work, then flashes a success
/// check before settling. While it runs, [onBusyChanged] lets the parent keep
/// this button mounted even after the installed record has already landed.
class _PluginActionButton extends StatefulWidget {
  const _PluginActionButton({
    required this.onInstall,
    required this.isUpdate,
    required this.onError,
    required this.onBusyChanged,
  });

  /// Does the actual install or update.
  final Future<void> Function() onInstall;

  /// True when the plugin is already installed, making this an update.
  final bool isUpdate;
  final ValueChanged<String?> onError;
  final ValueChanged<bool> onBusyChanged;

  @override
  State<_PluginActionButton> createState() => _PluginActionButtonState();
}

class _PluginActionButtonState extends State<_PluginActionButton>
    with SingleTickerProviderStateMixin {
  static const _minBusyTime = Duration(seconds: 3);

  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  _ActionPhase _phase = _ActionPhase.idle;
  bool _hovering = false;

  // Latched when a run starts so the label doesn't flip from "Downloading"
  // to "Updating" mid-animation once the installed record lands.
  late bool _runIsUpdate = widget.isUpdate;

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    if (_phase != _ActionPhase.idle) return;
    widget.onError(null);
    widget.onBusyChanged(true);
    setState(() {
      _runIsUpdate = widget.isUpdate;
      _phase = _ActionPhase.busy;
    });
    _loop.repeat();
    try {
      await Future.wait([
        widget.onInstall(),
        Future<void>.delayed(_minBusyTime),
      ]);
      if (mounted) {
        _loop.stop();
        setState(() => _phase = _ActionPhase.done);
        await Future<void>.delayed(const Duration(milliseconds: 1200));
      }
    } catch (e) {
      widget.onError('$e');
    } finally {
      _loop.stop();
      if (mounted) setState(() => _phase = _ActionPhase.idle);
      widget.onBusyChanged(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final idle = _phase == _ActionPhase.idle;
    final isUpdate = idle ? widget.isUpdate : _runIsUpdate;

    final textStyle = TextStyle(
      color: luma.onAccent,
      fontSize: 13.5,
      fontWeight: FontWeight.w600,
    );

    final Widget content = switch (_phase) {
      _ActionPhase.idle => Row(
        key: ValueKey('idle-$isUpdate'),
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isUpdate ? Icons.autorenew_rounded : Icons.download_rounded,
            color: luma.onAccent,
            size: 18,
          ),
          const SizedBox(width: 8),
          Text(
            isUpdate
                ? L.of(context).commonUpdate
                : L.of(context).commonDownload,
            style: textStyle,
          ),
        ],
      ),
      _ActionPhase.busy => Row(
        key: const ValueKey('busy'),
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isUpdate)
            RotationTransition(
              turns: _loop,
              child: Icon(Icons.sync_rounded, color: luma.onAccent, size: 17),
            )
          else
            _DownloadingIcon(loop: _loop, color: luma.onAccent),
          const SizedBox(width: 8),
          Text(
            isUpdate
                ? L.of(context).marketplaceUpdating
                : L.of(context).marketplaceDownloading,
            style: textStyle,
          ),
        ],
      ),
      _ActionPhase.done => Row(
        key: const ValueKey('done'),
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check_circle_rounded, color: luma.onAccent, size: 18),
          const SizedBox(width: 8),
          Text(
            isUpdate
                ? L.of(context).marketplaceUpdated
                : L.of(context).marketplaceInstalled,
            style: textStyle,
          ),
        ],
      ),
    };

    return MouseRegion(
      cursor: idle ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        onTap: idle ? _run : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: idle && _hovering ? luma.accentHover : luma.accent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Center(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              switchInCurve: Curves.easeOut,
              switchOutCurve: Curves.easeIn,
              transitionBuilder: (child, anim) => FadeTransition(
                opacity: anim,
                child: ScaleTransition(
                  scale: Tween(begin: 0.85, end: 1.0).animate(anim),
                  child: child,
                ),
              ),
              child: content,
            ),
          ),
        ),
      ),
    );
  }
}

/// A download arrow that repeatedly drops toward a baseline "tray" and fades
/// out, driven by the button's looping controller.
class _DownloadingIcon extends StatelessWidget {
  const _DownloadingIcon({required this.loop, required this.color});

  final Animation<double> loop;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 18,
      height: 18,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          ClipRect(
            child: AnimatedBuilder(
              animation: loop,
              builder: (context, _) {
                final t = loop.value;
                final opacity = t < 0.2
                    ? t / 0.2
                    : (t > 0.75 ? ((1 - t) / 0.25).clamp(0.0, 1.0) : 1.0);
                return Opacity(
                  opacity: opacity,
                  child: Transform.translate(
                    offset: Offset(0, -9 + 12 * Curves.easeIn.transform(t)),
                    child: Icon(
                      Icons.arrow_downward_rounded,
                      size: 14,
                      color: color,
                    ),
                  ),
                );
              },
            ),
          ),
          Container(
            width: 12,
            height: 2,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(1),
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({required this.label, required this.luma});
  final String label;
  final LumaPalette luma;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: luma.accentSubtle,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: luma.accent,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
//  PLUGIN DETAIL PAGE
// ═══════════════════════════════════════════════════════════════════════════

/// The full write-up for a plugin: long-form details and screenshots, both
/// sourced from that plugin's `manifest.json` (fetched fresh here so authors
/// can add to it any time without shipping a new build).
class _PluginDetailView extends StatefulWidget {
  const _PluginDetailView({
    super.key,
    required this.entry,
    required this.record,
    required this.repo,
    required this.service,
    required this.onOpen,
    required this.onBack,
  });

  final PluginCatalogEntry entry;

  /// Non-null when the plugin is installed; carries the installed version so
  /// the detail page can offer a per-plugin update.
  final InstalledPluginRecord? record;
  final PluginRepository repo;
  final PluginCatalogService service;
  final VoidCallback onOpen;
  final VoidCallback onBack;

  @override
  State<_PluginDetailView> createState() => _PluginDetailViewState();
}

class _PluginDetailViewState extends State<_PluginDetailView> {
  late final Future<PluginManifest> _manifest = widget.service.fetchManifest(
    widget.entry.id,
  );
  bool _actionBusy = false;
  String? _error;

  Future<void> _addToHomeScreen() async {
    final widgets = PluginHomeWidgets.instance;
    final pinned = await widgets.canPin() && await widgets.pin(widget.entry.id);
    if (pinned || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(L.of(context).pluginAddToHomeScreenUnsupported)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<PluginManifest>(
      future: _manifest,
      builder: (context, snap) => LayoutBuilder(
        builder: (context, viewport) => _buildPage(context, snap, viewport),
      ),
    );
  }

  Widget _buildPage(
    BuildContext context,
    AsyncSnapshot<PluginManifest> snap,
    BoxConstraints viewport,
  ) {
    final luma = context.luma;
    final entry = widget.entry;
    final t = L.of(context);

    final screenshots = snap.data?.screenshots ?? const <String>[];
    final urls = [
      for (final s in screenshots)
        PluginCatalogService.screenshotUrl(entry.id, s),
    ];
    final hero = urls.isEmpty ? null : urls.first;
    final others = urls.length > 1 ? urls.sublist(1) : const <String>[];
    final viewportHeight = viewport.maxHeight.isFinite
        ? viewport.maxHeight
        : MediaQuery.sizeOf(context).height;
    final heroHeight = viewportHeight * 2 / 3;
    final sideColumn = others.isNotEmpty && viewport.maxWidth >= 980;

    final details =
        snap.data?.detailsIn(t.localeName) ?? entry.descriptionIn(t.localeName);
    final paragraphs = details
        .split(RegExp(r'\n\s*\n'))
        .where((p) => p.trim().isNotEmpty)
        .toList();

    final about = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          t.marketplaceAbout,
          style: TextStyle(
            color: luma.textPrimary,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        for (final p in paragraphs) ...[
          Text(
            p.trim(),
            style: TextStyle(
              color: luma.textSecondary,
              fontSize: 14,
              height: 1.6,
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (snap.connectionState != ConnectionState.done)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: luma.textMuted,
              ),
            ),
          ),
        if (others.isNotEmpty && !sideColumn) ...[
          const SizedBox(height: 20),
          Text(
            t.marketplaceScreenshots,
            style: TextStyle(
              color: luma.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 200,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: others.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, i) => _Screenshot(
                url: others[i],
                luma: luma,
                size: const Size(320, 200),
              ),
            ),
          ),
        ],
      ],
    );

    final body = sideColumn
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: about),
              const SizedBox(width: 32),
              SizedBox(
                width: 340,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final url in others) ...[
                      _Screenshot(
                        url: url,
                        luma: luma,
                        size: const Size(340, 212),
                      ),
                      const SizedBox(height: 14),
                    ],
                  ],
                ),
              ),
            ],
          )
        : about;

    return SingleChildScrollView(
      child: Stack(
        children: [
          if (hero != null)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: heroHeight,
              child: _HeroBackdrop(url: hero, luma: luma),
            ),
          ConstrainedBox(
            constraints: BoxConstraints(minHeight: viewportHeight),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 40),
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: sideColumn ? 1200 : 900,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _backLink(luma, t),
                      SizedBox(
                        height: hero == null
                            ? 20
                            : (heroHeight * 0.32).clamp(20.0, 260.0),
                      ),
                      _header(context),
                      if (_error != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          _error!,
                          style: TextStyle(color: luma.danger, fontSize: 12),
                        ),
                      ],
                      const SizedBox(height: 28),
                      body,
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _backLink(LumaPalette luma, L t) {
    return Align(
      alignment: Alignment.centerLeft,
      child: GestureDetector(
        onTap: widget.onBack,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.arrow_back_rounded, color: luma.textMuted, size: 18),
              const SizedBox(width: 6),
              Text(
                t.commonBack,
                style: TextStyle(color: luma.textMuted, fontSize: 13),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    final luma = context.luma;
    final entry = widget.entry;
    final record = widget.record;
    final installed = record != null;
    final hasUpdate =
        installed && AppVersion.compare(entry.version, record.version) > 0;
    final t = L.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 420;
        final openOnly = LumaGhostButton(
          label: t.commonOpen,
          icon: Icons.open_in_new_rounded,
          onTap: widget.onOpen,
        );
        final openButton = installed && PluginHomeWidgets.supported
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  openOnly,
                  const SizedBox(height: 8),
                  LumaGhostButton(
                    label: L.of(context).pluginAddToHomeScreen,
                    icon: Icons.add_to_home_screen_rounded,
                    onTap: _addToHomeScreen,
                  ),
                ],
              )
            : openOnly;
        final installButton = (!installed || hasUpdate || _actionBusy)
            ? _PluginActionButton(
                onInstall: () => widget.repo.install(entry),
                isUpdate: installed,
                onError: (e) {
                  if (mounted) setState(() => _error = e);
                },
                onBusyChanged: (b) {
                  if (mounted) setState(() => _actionBusy = b);
                },
              )
            : null;
        final actionButton = installButton == null
            ? openButton
            : (installed && !_actionBusy
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        installButton,
                        const SizedBox(height: 8),
                        openButton,
                      ],
                    )
                  : installButton);

        final header = Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LumaIconBadge(
              icon: pluginIconFor(entry.icon),
              color: luma.accent,
              size: narrow ? 56 : 72,
            ),
            SizedBox(width: narrow ? 14 : 20),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.nameIn(t.localeName),
                    style: TextStyle(
                      color: luma.textPrimary,
                      fontSize: narrow ? 20 : 24,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final tag in entry.tags)
                        _CategoryChip(
                          label: pluginTagLabel(t, tag),
                          luma: luma,
                        ),
                      if (!entry.free)
                        _CategoryChip(
                          label: t.pluginTagPaid,
                          luma: luma,
                        ),
                      if (entry.requiresAccount)
                        _CategoryChip(
                          label: t.commonAccountRequired,
                          luma: luma,
                        ),
                      _CategoryChip(
                        label: hasUpdate
                            ? 'v${record.version} → v${entry.version}'
                            : 'v${entry.version}',
                        luma: luma,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (!narrow) ...[
              const SizedBox(width: 20),
              SizedBox(width: 160, child: actionButton),
            ],
          ],
        );

        if (!narrow) return header;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            const SizedBox(height: 14),
            actionButton,
          ],
        );
      },
    );
  }
}

/// The plugin's lead screenshot painted behind the top two thirds of its
/// detail page, dimmed so the header stays readable and faded into the page
/// background at the bottom.
class _HeroBackdrop extends StatelessWidget {
  const _HeroBackdrop({required this.url, required this.luma});
  final String url;
  final LumaPalette luma;

  @override
  Widget build(BuildContext context) {
    final bg = luma.background;
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          // A slight blur keeps the screenshot's own text from competing
          // with the header painted over it.
          // Clipped, or the blur bleeds a seam below the faded edge.
          ClipRect(
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(sigmaX: 2.5, sigmaY: 2.5),
              child: Image.network(
                url,
                fit: BoxFit.cover,
                alignment: Alignment.topCenter,
                frameBuilder: (context, child, frame, sync) => AnimatedOpacity(
                  opacity: frame == null ? 0 : 1,
                  duration: const Duration(milliseconds: 400),
                  child: child,
                ),
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0, 0.4, 0.72, 0.94],
                colors: [
                  bg.withValues(alpha: 0.3),
                  bg.withValues(alpha: 0.58),
                  bg.withValues(alpha: 0.9),
                  bg,
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Screenshot extends StatelessWidget {
  const _Screenshot({
    required this.url,
    required this.luma,
    this.size = const Size(340, 220),
  });
  final String url;
  final LumaPalette luma;
  final Size size;

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      width: size.width,
      height: size.height,
      color: luma.surface,
      alignment: Alignment.center,
    );
    return GestureDetector(
      onTap: () => showDialog(
        context: context,
        builder: (_) => Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(24),
          child: InteractiveViewer(
            child: Image.network(url, fit: BoxFit.contain),
          ),
        ),
      ),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: luma.border),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(11),
            child: Image.network(
              url,
              width: size.width,
              height: size.height,
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
              loadingBuilder: (context, child, progress) {
                if (progress == null) return child;
                return Stack(
                  alignment: Alignment.center,
                  children: [
                    placeholder,
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ],
                );
              },
              errorBuilder: (context, error, stack) => Stack(
                alignment: Alignment.center,
                children: [
                  placeholder,
                  Icon(Icons.broken_image_outlined, color: luma.textMuted),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
