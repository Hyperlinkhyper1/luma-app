import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../../app/smooth_scroll.dart';
import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/minecraft_launcher_database.dart';
import '../logic/mod_install_flow.dart';
import '../logic/mod_installer.dart';
import '../logic/modpack_install_flow.dart';
import '../logic/browse_filters.dart';
import '../logic/content_api.dart';
import '../logic/curseforge_api_client.dart';
import '../logic/featured_listing.dart';
import '../logic/launcher_prefs.dart';
import '../logic/modrinth_api_client.dart';
import '../logic/world_data_packs.dart';
import '../logic/world_reader.dart';
import '../minecraft_launcher_repository.dart';
import 'browse_filter_panel.dart';
import 'curseforge_key_dialog.dart';
import 'launcher_kit.dart';
import 'modrinth_ui.dart';
import 'project_card.dart';
import 'project_detail_page.dart';

/// Modrinth or CurseForge search: pick a source and a content kind (mods,
/// resource packs, shader packs), search, and either install straight from
/// a result tile or open the project for its description, screenshots and
/// version list.
///
/// With an [instance], results are filtered to what fits it and installs go
/// into it. Without one it is the launcher's Discover page: an install asks
/// which instance, unless one was picked to filter by, and Modrinth modpacks
/// are offered too, each installing as a new instance.
///
/// With a [world] of the [instance] it is all about data packs, and they go
/// into that world.
class BrowseContentPage extends StatefulWidget {
  const BrowseContentPage({
    super.key,
    required this.instance,
    required this.repository,
    this.initialKind = 'mod',
    this.world,
  }) : assert(world == null || instance != null);
  final McInstance? instance;
  final MinecraftLauncherRepository repository;
  final String initialKind;
  final McWorldInfo? world;

  @override
  State<BrowseContentPage> createState() => _BrowseContentPageState();
}

class _BrowseContentPageState extends State<BrowseContentPage> {
  /// Fills whole rows of two, three, four or six tiles.
  static const _pageSize = 24;

  /// How far before the end of the list the next page is fetched, so it is
  /// there by the time someone scrolls down to it.
  static const _loadAhead = 1500.0;

  /// From this width on the filters stay beside the results.
  static const _sidebarFrom = 900.0;
  static const _sidebarWidth = 212.0;

  final _prefs = LauncherPrefsStore.instance;

  ContentSource _source = ContentSource.modrinth;
  late String _kind = widget.world != null
      ? 'datapack'
      : modrinthProjectTypes.containsKey(widget.initialKind)
      ? widget.initialKind
      : 'mod';
  String _sort = 'relevance';

  /// Kept per source and kind, so switching tabs and back loses nothing.
  final _filtersByView = <(ContentSource, String), BrowseFilters>{};

  /// CurseForge's own categories by content kind, once it has listed them.
  final _curseForgeCategories = <String, List<BrowseOption>>{};

  /// The instance picked on Discover to see only what fits it.
  McInstance? _picked;
  List<McInstance> _instances = const [];
  StreamSubscription<List<McInstance>>? _instancesSub;

  final _searchController = TextEditingController();
  final _scrollController = SmoothScrollController();
  final _filterScrollController = SmoothScrollController();
  Timer? _debounce;

  List<ModrinthSearchHit> _hits = const [];
  int _totalHits = 0;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  /// CurseForge was picked but no API key is stored yet.
  bool _needsKey = false;

  Set<String> _installedProjectIds = {};
  final _installing = <String>{};

  /// Bumped on every new search so a slow response from an abandoned query
  /// can't overwrite the results of the current one.
  int _searchToken = 0;

  /// The list being shown, when it is one that moves projects up.
  FeaturedListing? _featured;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _prefs.load().ignore();
    if (widget.instance == null) {
      _instancesSub = widget.repository.watchInstances().listen(
        _onInstances,
        onError: (_) {},
      );
    }
    _refreshInstalled();
    _search();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _instancesSub?.cancel();
    _searchController.dispose();
    _scrollController.dispose();
    _filterScrollController.dispose();
    super.dispose();
  }

  /// What results have to fit and installs go into. A modpack always becomes
  /// an instance of its own.
  McInstance? get _instance =>
      _kind == 'modpack' ? null : widget.instance ?? _picked;

  BrowseFilters get _filters =>
      _filtersByView[(_source, _kind)] ?? const BrowseFilters();

  List<BrowseFilterGroup> get _groups {
    final groups = switch (_source) {
      ContentSource.modrinth => modrinthFilterGroups(_kind),
      ContentSource.curseforge => curseForgeFilterGroups(
        _kind,
        _curseForgeCategories[_kind] ?? const [],
      ),
    };
    if (_kind != 'mod' || _loaderOf(_instance) == null) return groups;
    return [
      for (final group in groups)
        if (group.section != BrowseSection.loaders) group,
    ];
  }

  /// Only Modrinth says where a project runs, and only for these kinds.
  bool get _hasSides =>
      _source == ContentSource.modrinth &&
      (_kind == 'mod' || _kind == 'modpack');

  static String? _loaderOf(McInstance? instance) =>
      instance == null || instance.loader == 'vanilla' ? null : instance.loader;

  void _setFilters(BrowseFilters filters) {
    setState(() => _filtersByView[(_source, _kind)] = filters);
    _search();
  }

  void _onInstances(List<McInstance> instances) {
    if (!mounted) return;
    final before = _picked;
    final now = instances.where((i) => i.id == before?.id).firstOrNull;
    setState(() {
      _instances = instances;
      _picked = now;
    });
    if (before?.versionId != now?.versionId || before?.loader != now?.loader) {
      _refreshInstalled();
      _search();
    }
  }

  void _pickInstance(McInstance? instance) {
    if (instance?.id == _picked?.id) return;
    setState(() {
      _picked = instance;
      _installedProjectIds = {};
    });
    _refreshInstalled();
    _search();
  }

  void _onScroll() {
    if (!_scrollController.hasClients || _loading || _loadingMore) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - _loadAhead) _loadMore();
  }

  Future<void> _refreshInstalled() async {
    final instance = widget.instance ?? _picked;
    if (instance == null) return;
    final world = widget.world;
    final Set<String> ids;
    if (world == null) {
      ids = await ModInstallFlow.installedProjectIds(
        widget.repository,
        instance.id,
      );
    } else {
      try {
        ids = {
          for (final pack in await WorldDataPacks(
            instance.id,
            world.folderName,
          ).list())
            ?pack.projectId,
        };
      } catch (_) {
        // The world is gone or locked, which installing into it will say.
        return;
      }
    }
    if (!mounted || instance.id != (widget.instance ?? _picked)?.id) return;
    setState(() => _installedProjectIds = ids);
  }

  void _onQueryChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _search);
  }

  Future<void> _search() async {
    _debounce?.cancel();
    final token = ++_searchToken;
    setState(() {
      _loading = true;
      _loadingMore = false;
      _error = null;
      _needsKey = false;
    });
    try {
      _featured = _newFeatured();
      final result = await (_featured?.next() ?? _fetch(offset: 0));
      if (!mounted || token != _searchToken) return;
      setState(() {
        _hits = result.hits;
        _totalHits = result.totalHits;
        _loading = false;
      });
      if (_scrollController.hasClients) _scrollController.jumpTo(0);
      _loadCurseForgeCategories();
    } on CurseForgeKeyMissingException {
      if (!mounted || token != _searchToken) return;
      setState(() {
        _needsKey = true;
        _hits = const [];
        _totalHits = 0;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || token != _searchToken) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  /// Asked for after a search went through, so a missing key has already been
  /// dealt with. Without them the other filters still work.
  Future<void> _loadCurseForgeCategories() async {
    final kind = _kind;
    if (_source != ContentSource.curseforge ||
        _curseForgeCategories.containsKey(kind)) {
      return;
    }
    try {
      final found = await CurseForgeApiClient.instance.categories(kind);
      if (mounted) setState(() => _curseForgeCategories[kind] = found);
    } on ModrinthApiException {
      return;
    }
  }

  void _setSource(ContentSource source) {
    if (source == _source) return;
    setState(() {
      _source = source;
      if (!_kinds.contains(_kind)) _kind = 'mod';
      _hits = const [];
    });
    _search();
  }

  /// Switches between rows and tiles, staying about as far down the results
  /// as before.
  void _setView(BrowseView view) {
    if (view == _prefs.value.browseView) return;
    double? progress;
    if (_scrollController.hasClients) {
      final position = _scrollController.position;
      if (position.maxScrollExtent > 0) {
        progress = position.pixels / position.maxScrollExtent;
      }
    }
    _prefs.save(_prefs.value.copyWith(browseView: view));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (progress == null || !mounted || !_scrollController.hasClients) return;
      _scrollController.jumpTo(
        progress * _scrollController.position.maxScrollExtent,
      );
    });
  }

  /// Modpacks only make sense on Discover (they become their own instance)
  /// and only from Modrinth, whose `.mrpack` format the importer reads.
  List<String> get _kinds => widget.world != null ? const ['datapack'] : [
    ...modrinthProjectTypes.keys,
    if (widget.instance == null && _source == ContentSource.modrinth) 'modpack',
  ];

  Future<void> _addCurseForgeKey() async {
    if (await showCurseForgeKeyDialog(context)) _search();
  }

  Future<void> _loadMore() async {
    if (_loading || _hits.length >= _totalHits) return;
    final token = _searchToken;
    setState(() => _loadingMore = true);
    try {
      final result = await (_featured?.next() ?? _fetch(offset: _hits.length));
      if (!mounted || token != _searchToken) return;
      setState(() {
        _hits = [..._hits, ...result.hits];
        _totalHits = result.totalHits;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted || token != _searchToken) return;
      setState(() => _loadingMore = false);
    }
  }

  FeaturedListing? _newFeatured() {
    if (_source != ContentSource.modrinth ||
        !FeaturedListing.appliesTo(
          query: _searchController.text.trim(),
          sort: _sort,
        )) {
      return null;
    }
    return FeaturedListing(
      pageSize: _pageSize,
      search: ({required facets, required limit, required offset}) =>
          _fetch(offset: offset, limit: limit, facets: facets),
    );
  }

  Future<ModrinthSearchResult> _fetch({
    required int offset,
    int limit = _pageSize,
    List<List<String>> facets = const [],
  }) {
    final instance = _instance;
    return ContentApi.search(
      source: _source,
      query: _searchController.text.trim(),
      projectType: _kind,
      gameVersion: instance?.versionId,
      loader: _loaderOf(instance),
      index: _sort,
      filters: _filters,
      groups: _groups,
      modrinthFacets: facets,
      limit: limit,
      offset: offset,
    );
  }

  Future<void> _quickInstall(ModrinthSearchHit hit) async {
    if (_kind == 'modpack') {
      setState(() => _installing.add(hit.projectId));
      final id = await ModpackInstallFlow.install(
        context: context,
        repository: widget.repository,
        projectId: hit.projectId,
      );
      if (!mounted) return;
      setState(() => _installing.remove(hit.projectId));
      if (id != null) await _openNewInstance(id);
      return;
    }
    final instance = _instance ?? await _pickTarget(hit.title);
    if (instance == null || !mounted) return;
    setState(() => _installing.add(hit.projectId));
    await ModInstallFlow.installLatest(
      context: context,
      repository: widget.repository,
      instance: instance,
      projectId: hit.projectId,
      kind: _kind,
      world: widget.world,
    );
    if (!mounted) return;
    setState(() => _installing.remove(hit.projectId));
    await _refreshInstalled();
  }

  Future<McInstance?> _pickTarget(String projectTitle) async {
    final instances = await widget.repository.watchInstances().first;
    if (!mounted) return null;
    if (instances.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(L.of(context).mcLauncherCreateInstanceFirst)),
      );
      return null;
    }
    return pickInstance(context, instances, projectTitle: projectTitle);
  }

  Future<void> _openNewInstance(String id) async {
    final instance = await widget.repository.watchInstance(id).first;
    if (instance == null || !mounted) return;
    await openInstancePage(context, instance);
  }

  Future<void> _openProject(ModrinthSearchHit hit) async {
    await Navigator.of(context).push(MaterialPageRoute(
      settings: RouteSettings(arguments: LauncherRouteInfo(title: hit.title)),
      builder: (_) => ProjectDetailPage(
        projectId: hit.projectId,
        instance: _instance,
        kind: _kind,
        repository: widget.repository,
        world: widget.world,
      ),
    ));
    // The detail page can install things, so the "already installed" ticks
    // on these tiles need a refresh on the way back.
    await _refreshInstalled();
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        automaticallyImplyLeading: false,
        title: Text(
          widget.world != null
              ? t.mcWorldDataPacksFor(widget.world!.name)
              : widget.instance == null
              ? t.mcLauncherDiscover
              : t.minecraftLauncherBrowseFor(widget.instance!.name),
        ),
        elevation: 0,
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final sidebar = constraints.maxWidth >= _sidebarFrom;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                child: _controls(luma, sidebar: sidebar),
              ),
              const SizedBox(height: 14),
              Expanded(
                child: sidebar && !_needsKey
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _sidebar(),
                          // The chips sit over the results only, so the
                          // sidebar stays put under the mouse.
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (_filters.countIn(_groups) > 0)
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      20,
                                      0,
                                      24,
                                      10,
                                    ),
                                    child: _activeFilters(),
                                  ),
                                Expanded(child: _buildResults(luma, left: 20)),
                              ],
                            ),
                          ),
                        ],
                      )
                    : _buildResults(luma, left: 24),
              ),
            ],
          );
        },
      ),
    );
  }

  // ── Filters ───────────────────────────────────────────────────────────

  BrowseFilterPanel _filterPanel({
    bool touch = false,
    ValueChanged<BrowseFilters>? onChanged,
  }) => BrowseFilterPanel(
    groups: _groups,
    filters: _filters,
    showSide: _hasSides,
    touch: touch,
    onChanged: onChanged ?? _setFilters,
  );

  Widget _activeFilters() => BrowseActiveFilters(
    groups: _groups,
    filters: _filters,
    onChanged: _setFilters,
  );

  Widget _sidebar() => SizedBox(
    width: 24 + _sidebarWidth,
    child: SingleChildScrollView(
      controller: _filterScrollController,
      padding: const EdgeInsets.fromLTRB(24, 0, 12, 24),
      child: _filterPanel(),
    ),
  );

  Future<void> _openFilterSheet() {
    final luma = context.luma;
    final t = L.of(context);
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      backgroundColor: luma.surface,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) {
          void change(BrowseFilters filters) {
            _setFilters(filters);
            setSheetState(() {});
          }

          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.8,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 16, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            t.mcBrowseFilters,
                            style: TextStyle(
                              color: luma.textPrimary,
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (_filters.countIn(_groups) > 0)
                          TextButton(
                            onPressed: () => change(const BrowseFilters()),
                            child: Text(t.mcBrowseClearAll),
                          ),
                      ],
                    ),
                  ),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                      child: _filterPanel(touch: true, onChanged: change),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _filterButton(LumaPalette luma) {
    final count = _filters.countIn(_groups);
    final radius = context.lumaDecor.buttonBorderRadius;
    return Tooltip(
      message: L.of(context).mcBrowseFilters,
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: _openFilterSheet,
          borderRadius: radius,
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: count > 0 ? luma.accentSubtle : luma.surface,
              borderRadius: radius,
              border: Border.all(color: count > 0 ? luma.accent : luma.border),
            ),
            child: Center(
              child: Badge(
                isLabelVisible: count > 0,
                label: Text('$count'),
                backgroundColor: luma.accent,
                textColor: luma.onAccent,
                child: Icon(
                  Icons.tune_rounded,
                  size: 20,
                  color: count > 0 ? luma.accent : luma.textMuted,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Discover's "show only what fits this instance".
  Widget _instancePicker(LumaPalette luma) {
    final t = L.of(context);
    final picked = _picked;
    final radius = BorderRadius.circular(context.lumaDecor.pillRadius);
    final color = picked == null ? luma.textSecondary : luma.accent;
    return Material(
      color: picked == null ? luma.surface : luma.accentSubtle,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: picked == null ? luma.border : luma.accent),
      ),
      clipBehavior: Clip.antiAlias,
      child: PopupMenuButton<String>(
        tooltip: t.mcBrowseFitInstance,
        color: luma.surface,
        position: PopupMenuPosition.under,
        constraints: const BoxConstraints(maxWidth: 340, maxHeight: 420),
        onSelected: (id) =>
            _pickInstance(_instances.where((i) => i.id == id).firstOrNull),
        itemBuilder: (context) => [
          CheckedPopupMenuItem(
            value: '',
            checked: picked == null,
            child: Text(t.mcBrowseAnyInstance),
          ),
          for (final instance in _instances)
            CheckedPopupMenuItem(
              value: instance.id,
              checked: instance.id == picked?.id,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    instance.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: luma.textPrimary, fontSize: 13.5),
                  ),
                  Text(
                    '${instance.versionId} · ${prettyTag(instance.loader)}',
                    style: TextStyle(color: luma.textMuted, fontSize: 12),
                  ),
                ],
              ),
            ),
        ],
        child: Padding(
          padding: const EdgeInsets.fromLTRB(11, 6, 7, 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.videogame_asset_rounded, size: 14, color: color),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  picked?.name ?? t.mcBrowseAnyInstance,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Icon(Icons.expand_more_rounded, size: 16, color: color),
            ],
          ),
        ),
      ),
    );
  }

  // ── Controls ──────────────────────────────────────────────────────────

  Widget _controls(LumaPalette luma, {required bool sidebar}) {
    final t = L.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _sourceToggle(luma),
            if (_kinds.length > 1) ...[
              const SizedBox(width: 4),
              for (final kind in _kinds)
                _kindChip(luma, kind, modrinthProjectTypeLabel(kind)),
            ],
          ],
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final field = TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: t.minecraftLauncherSearchKindHint(modrinthProjectTypeLabel(_kind).toLowerCase()),
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _searchController.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          _search();
                        },
                      ),
              ),
              onChanged: (value) {
                setState(() {});
                _onQueryChanged(value);
              },
              onSubmitted: (_) => _search(),
            );
            if (constraints.maxWidth < 520) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  field,
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: _sortMenu(luma, fill: true)),
                      const SizedBox(width: 8),
                      _filterButton(luma),
                      const SizedBox(width: 8),
                      _viewToggle(luma),
                    ],
                  ),
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: field),
                const SizedBox(width: 12),
                _sortMenu(luma),
                const SizedBox(width: 12),
                if (!sidebar) ...[
                  _filterButton(luma),
                  const SizedBox(width: 12),
                ],
                _viewToggle(luma),
              ],
            );
          },
        ),
        const SizedBox(height: 10),
        _contextLine(luma),
        if (!sidebar && _filters.countIn(_groups) > 0) ...[
          const SizedBox(height: 8),
          _activeFilters(),
        ],
      ],
    );
  }

  /// Modrinth / CurseForge switch, drawn as one segmented pill so it reads
  /// as "where from" rather than as another content kind.
  Widget _sourceToggle(LumaPalette luma) {
    final radius = BorderRadius.circular(context.lumaDecor.pillRadius);
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: luma.surface,
        borderRadius: radius,
        border: Border.all(color: luma.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final source in ContentSource.values)
            InkWell(
              onTap: () => _setSource(source),
              borderRadius: radius,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: source == _source ? luma.accent : Colors.transparent,
                  borderRadius: radius,
                ),
                child: Text(
                  source.label,
                  style: TextStyle(
                    color: source == _source ? luma.onAccent : luma.textSecondary,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _kindChip(LumaPalette luma, String kind, String label) {
    final selected = _kind == kind;
    return InkWell(
      onTap: () {
        if (selected) return;
        setState(() {
          _kind = kind;
          _hits = const [];
        });
        _search();
      },
      borderRadius: BorderRadius.circular(context.lumaDecor.pillRadius),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? luma.accentSubtle : luma.surface,
          borderRadius: BorderRadius.circular(context.lumaDecor.pillRadius),
          border: Border.all(color: selected ? luma.accent : luma.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              contentKindIcon(kind),
              size: 16,
              color: selected ? luma.accent : luma.textMuted,
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                color: selected ? luma.accent : luma.textSecondary,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// With [fill] it takes the width it is given and shortens a label that
  /// does not fit.
  Widget _sortMenu(LumaPalette luma, {bool fill = false}) {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: luma.surface,
        borderRadius: context.lumaDecor.buttonBorderRadius,
        border: Border.all(color: luma.border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _sort,
          isDense: true,
          isExpanded: fill,
          borderRadius: context.lumaDecor.cardBorderRadius,
          dropdownColor: luma.surface,
          icon: Icon(Icons.expand_more_rounded, color: luma.textMuted, size: 18),
          style: TextStyle(color: luma.textSecondary, fontSize: 13),
          items: [
            for (final entry in modrinthSortIndexes.entries)
              DropdownMenuItem(
                value: entry.key,
                child: Row(
                  mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
                  children: [
                    Icon(Icons.sort_rounded, size: 15, color: luma.textMuted),
                    const SizedBox(width: 8),
                    if (fill)
                      Expanded(
                        child: Text(
                          modrinthSortLabel(entry.key),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      )
                    else
                      Text(modrinthSortLabel(entry.key)),
                  ],
                ),
              ),
          ],
          onChanged: (value) {
            if (value == null || value == _sort) return;
            setState(() => _sort = value);
            _search();
          },
        ),
      ),
    );
  }

  /// Rows or tiles.
  Widget _viewToggle(LumaPalette luma) {
    final t = L.of(context);
    final radius = context.lumaDecor.buttonBorderRadius;
    return ListenableBuilder(
      listenable: _prefs,
      builder: (context, _) => Container(
        height: 48,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: luma.surface,
          borderRadius: radius,
          border: Border.all(color: luma.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (view, icon, label) in [
              (
                BrowseView.list,
                Icons.view_agenda_outlined,
                t.mcLauncherBrowseViewList,
              ),
              (
                BrowseView.tiles,
                Icons.grid_view_rounded,
                t.mcLauncherBrowseViewTiles,
              ),
            ])
              _viewButton(luma, view, icon, label, radius),
          ],
        ),
      ),
    );
  }

  Widget _viewButton(
    LumaPalette luma,
    BrowseView view,
    IconData icon,
    String label,
    BorderRadius radius,
  ) {
    final selected = view == _prefs.value.browseView;
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          onTap: () => _setView(view),
          borderRadius: radius,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            width: 38,
            height: double.infinity,
            decoration: BoxDecoration(
              color: selected ? luma.accentSubtle : Colors.transparent,
              borderRadius: radius,
            ),
            child: Icon(
              icon,
              size: 18,
              color: selected ? luma.accent : luma.textMuted,
            ),
          ),
        ),
      ),
    );
  }

  /// Says out loud what the result list is already filtered to, so an empty
  /// list reads as "nothing fits this instance" rather than "search broken".
  Widget _contextLine(LumaPalette luma) {
    final t = L.of(context);
    final instance = _instance;
    final narrow = MediaQuery.sizeOf(context).width < 520;
    final canPick =
        widget.instance == null && _kind != 'modpack' && _instances.isNotEmpty;
    return Row(
      children: [
        if (canPick && narrow)
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: _instancePicker(luma),
            ),
          )
        else if (canPick)
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 260),
            child: _instancePicker(luma),
          )
        else
          Icon(
            instance == null
                ? Icons.travel_explore_rounded
                : Icons.filter_alt_rounded,
            size: 14,
            color: luma.textMuted,
          ),
        SizedBox(width: canPick ? 10 : 6),
        // The picker says enough by itself where there is no room for more.
        if (!canPick || !narrow)
          Expanded(
            child: Text(
              instance == null
                  ? (_kind == 'modpack'
                        ? t.mcLauncherModpacksBecomeInstances
                        : t.mcLauncherDiscoverAnyInstance)
                  : instance.loader == 'vanilla' || _kind != 'mod'
                  ? t.minecraftLauncherCompatibleWith(instance.versionId)
                  : t.minecraftLauncherCompatibleWithLoader(
                      instance.versionId,
                      prettyTag(instance.loader),
                    ),
              style: TextStyle(color: luma.textMuted, fontSize: 12),
            ),
          ),
        if (!_loading && _error == null)
          Text(
            _totalHits == 0
                ? ''
                : t.minecraftLauncherResultCount(
                    _totalHits,
                    formatCompactCount(_totalHits),
                  ),
            style: TextStyle(color: luma.textMuted, fontSize: 12),
          ),
      ],
    );
  }

  // ── Results ───────────────────────────────────────────────────────────

  Widget _buildResults(LumaPalette luma, {required double left}) {
    final t = L.of(context);
    if (_loading && _hits.isEmpty) return const Center(child: CircularProgressIndicator(strokeWidth: 2.4));
    if (_needsKey) {
      return LumaEmptyState(
        icon: Icons.key_rounded,
        title: t.minecraftLauncherCurseForgeNeedsKey,
        subtitle: t.minecraftLauncherCurseForgeNeedsKeySubtitle,
        action: LumaPrimaryButton(
          label: t.minecraftLauncherAddApiKey,
          icon: Icons.key_rounded,
          onTap: _addCurseForgeKey,
        ),
      );
    }
    if (_error != null) {
      return Center(
        child: LumaEmptyState(
          icon: Icons.cloud_off_rounded,
          title: t.minecraftLauncherSearchFailed,
          subtitle: _error,
          action: _source == ContentSource.curseforge
              ? LumaGhostButton(
                  label: t.minecraftLauncherChangeApiKey,
                  icon: Icons.key_rounded,
                  onTap: _addCurseForgeKey,
                )
              : null,
        ),
      );
    }
    if (_hits.isEmpty) {
      final filtered = _filters.countIn(_groups) > 0;
      return LumaEmptyState(
        icon: Icons.search_off_rounded,
        title: t.minecraftLauncherNoResults,
        subtitle: filtered
            ? t.mcBrowseNoFilterMatch
            : t.minecraftLauncherNoResultsSubtitle,
        action: filtered
            ? LumaGhostButton(
                label: t.mcBrowseClearAll,
                icon: Icons.filter_alt_off_rounded,
                onTap: () => _setFilters(const BrowseFilters()),
              )
            : null,
      );
    }
    return Stack(
      children: [
        // The old results stay in view, dimmed, until the new ones are in.
        IgnorePointer(
          ignoring: _loading,
          child: AnimatedOpacity(
            opacity: _loading ? 0.45 : 1,
            duration: const Duration(milliseconds: 120),
            child: _resultList(luma, left: left),
          ),
        ),
        if (_loading)
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(minHeight: 2),
          ),
      ],
    );
  }

  Widget _resultList(LumaPalette luma, {required double left}) {
    return LayoutBuilder(
      builder: (context, constraints) => ListenableBuilder(
        listenable: _prefs,
        builder: (context, _) => CustomScrollView(
          controller: _scrollController,
          slivers: [
            SliverPadding(
              padding: EdgeInsets.only(left: left, right: 24),
              sliver: _prefs.value.browseView == BrowseView.tiles
                  ? SliverGrid.builder(
                      gridDelegate: ModrinthProjectCard.gridDelegate(
                        context,
                        constraints.maxWidth - left - 24,
                      ),
                      itemCount: _hits.length,
                      itemBuilder: (context, i) => _tile(_hits[i]),
                    )
                  : SliverList.separated(
                      itemCount: _hits.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, i) => _row(_hits[i]),
                    ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(left, 10, 24, 24),
              sliver: SliverToBoxAdapter(child: _footer(luma)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(ModrinthSearchHit hit) => ModrinthProjectTile(
    hit: hit,
    onOpen: () => _openProject(hit),
    onInstall: () => _quickInstall(hit),
    installed: _installedProjectIds.contains(hit.projectId),
    installing: _installing.contains(hit.projectId),
    installTooltip: _installTooltip,
  );

  Widget _tile(ModrinthSearchHit hit) => ModrinthProjectCard(
    hit: hit,
    onOpen: () => _openProject(hit),
    onInstall: () => _quickInstall(hit),
    installed: _installedProjectIds.contains(hit.projectId),
    installing: _installing.contains(hit.projectId),
    installTooltip: _installTooltip,
  );

  String? get _installTooltip {
    final t = L.of(context);
    final instance = _instance;
    final world = widget.world;
    if (world != null) return t.minecraftLauncherInstallInto(world.name);
    if (instance != null) return t.minecraftLauncherInstallInto(instance.name);
    return _kind == 'modpack' ? t.mcLauncherInstallAsInstance : null;
  }

  Widget _footer(LumaPalette luma) {
    final t = L.of(context);
    if (_loadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2.4)),
      );
    }
    if (_hits.length >= _totalHits) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Center(
          child: Text(
            t.minecraftLauncherEndOfResults,
            style: TextStyle(color: luma.textMuted, fontSize: 12),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Center(
        child: LumaGhostButton(label: t.minecraftLauncherLoadMore, onTap: _loadMore),
      ),
    );
  }
}
