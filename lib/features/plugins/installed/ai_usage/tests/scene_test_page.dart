import 'dart:io';

import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../../../../chat/widgets/assistant_file_panel.dart'
    show openAssistantFileExternally;
import 'ai_benchmark.dart';
import 'ai_benchmark_scope.dart';
import 'arena/arena_page.dart';
import 'benchmark_score_chart.dart';
import 'benchmark_token_bar.dart';
import 'benchmark_webview.dart';
import 'document_file.dart';
import 'model_banner.dart';
import 'model_search_field.dart';
import 'pagoda_test_page.dart' show ModelButton;
import 'airline_game/airline_match_page.dart';
import 'robot_arena/robot_arena_page.dart';
import 'test_view_prefs.dart';
import 'workshop_awp_asset.dart' show workshopGuns;

/// One of the server-only scene tests: every entry is a model's own HTML
/// page, generated from the admin dashboard's "Add benchmark" (prompts in
/// `server/lib/benchmark_prompts.dart`) and downloaded on first open.
class SceneTest {
  const SceneTest({
    required this.kind,
    required this.title,
    required this.blurb,
    required this.icon,
    this.scored = false,
    this.voted = true,
    this.document,
    this.scaleDownKind,
  });

  /// The same test with ScaleDown's models making the tool calls: a roster
  /// of its own, behind a tab on this test's page. Its entries are replays
  /// that carry the files the model made.
  final String? scaleDownKind;

  /// The roster's test kind, as in the server's `AiBenchmarkStore.kinds`.
  final String kind;
  final String title;

  /// One line under "Benchmark Model" saying what each entry is.
  final String blurb;
  final IconData icon;
  final bool scored;

  /// Whether people vote on its entries in the arena. Not for a report, which
  /// already says how its entry did.
  final bool voted;

  /// For a test whose entries are Office files: the app that opens them and
  /// their extension. The scene shown is then pictures of the file's pages.
  final ({String app, String extension})? document;
}

/// The scene tests that share [SceneTestPage], in the order the Tests tab
/// shows them: a banner for each [SceneTest.scored] test, a tile for the rest.
List<SceneTest> sceneTestsOf(L t) => [
  SceneTest(
    kind: 'transit_launch',
    title: t.aiTestLongitudeTitle,
    blurb: t.aiTestLongitudeBlurb,
    icon: Icons.travel_explore_rounded,
    scaleDownKind: 'scaledown_transit',
  ),
  SceneTest(
    kind: 'bug_fixing',
    title: t.aiTestBugFixingTitle,
    blurb: t.aiTestBugFixingBlurb,
    icon: Icons.bug_report_outlined,
    scored: true,
  ),
  SceneTest(
    kind: 'data_analysis',
    title: t.aiTestDataAnalysisTitle,
    blurb: t.aiTestDataAnalysisBlurb,
    icon: Icons.bar_chart_rounded,
    scored: true,
  ),
  SceneTest(
    kind: 'document_understanding',
    title: t.aiTestDocumentUnderstandingTitle,
    blurb: t.aiTestDocumentUnderstandingBlurb,
    icon: Icons.description_outlined,
    scored: true,
  ),
  SceneTest(
    kind: 'planning_optimization',
    title: t.aiTestPlanningOptimizationTitle,
    blurb: t.aiTestPlanningOptimizationBlurb,
    icon: Icons.route_outlined,
    scored: true,
  ),
  SceneTest(
    kind: 'security_review',
    title: t.aiTestSecurityReviewTitle,
    blurb: t.aiTestSecurityReviewBlurb,
    icon: Icons.security_rounded,
    scored: true,
  ),
  SceneTest(
    kind: 'excel_workbook',
    title: t.aiTestExcelTitle,
    blurb: t.aiTestExcelBlurb,
    icon: Icons.table_chart_outlined,
    document: (app: 'Excel', extension: 'xlsx'),
  ),
  SceneTest(
    kind: 'powerpoint_deck',
    title: t.aiTestPowerPointTitle,
    blurb: t.aiTestPowerPointBlurb,
    icon: Icons.slideshow_rounded,
    document: (app: 'PowerPoint', extension: 'pptx'),
  ),
  SceneTest(
    kind: 'word_document',
    title: t.aiTestWordTitle,
    blurb: t.aiTestWordBlurb,
    icon: Icons.article_outlined,
    document: (app: 'Word', extension: 'docx'),
  ),
  SceneTest(
    kind: 'transport_hub',
    title: t.aiTestTransportHubTitle,
    blurb: t.aiTestTransportHubBlurb,
    icon: Icons.connecting_airports_rounded,
  ),
  SceneTest(
    kind: 'cyberpunk_svg',
    title: t.aiTestCyberpunkSvgTitle,
    blurb: t.aiTestCyberpunkSvgBlurb,
    icon: Icons.location_city_rounded,
  ),
  SceneTest(
    kind: 'ascii_animations',
    title: t.aiTestAsciiAnimationsTitle,
    blurb: t.aiTestAsciiAnimationsBlurb,
    icon: Icons.terminal_rounded,
  ),
  SceneTest(
    kind: 'robot_battles',
    title: t.aiTestRobotBattlesTitle,
    blurb: t.aiTestRobotBattlesBlurb,
    icon: Icons.smart_toy_rounded,
  ),
  SceneTest(
    kind: 'airline_algorithm',
    title: t.aiTestAirlineTitle,
    blurb: t.aiTestAirlineBlurb,
    icon: Icons.flight_takeoff_rounded,
    voted: false,
  ),
  SceneTest(
    kind: 'night_drive_film',
    title: t.aiTestNightDriveFilmTitle,
    blurb: t.aiTestNightDriveFilmBlurb,
    icon: Icons.directions_car_rounded,
  ),
  SceneTest(
    kind: 'space_battle_film',
    title: t.aiTestSpaceBattleFilmTitle,
    blurb: t.aiTestSpaceBattleFilmBlurb,
    icon: Icons.rocket_launch_rounded,
  ),
  SceneTest(
    kind: 'medieval_battle_film',
    title: t.aiTestMedievalBattleFilmTitle,
    blurb: t.aiTestMedievalBattleFilmBlurb,
    icon: Icons.movie_creation_outlined,
  ),
  SceneTest(
    kind: 'weather_sim',
    title: t.aiTestWeatherSimTitle,
    blurb: t.aiTestWeatherSimBlurb,
    icon: Icons.thunderstorm_outlined,
  ),
  SceneTest(
    kind: 'fighter_jet',
    title: t.aiTestFighterJetTitle,
    blurb: t.aiTestFighterJetBlurb,
    icon: Icons.flight_rounded,
  ),
  SceneTest(
    kind: 'minecraft_clone',
    title: t.aiTestMinecraftCloneTitle,
    blurb: t.aiTestMinecraftCloneBlurb,
    icon: Icons.grid_view_rounded,
  ),
  SceneTest(
    kind: 'minecraft_models',
    title: t.aiTestMinecraftModelsTitle,
    blurb: t.aiTestMinecraftModelsBlurb,
    icon: Icons.view_in_ar_rounded,
  ),
  SceneTest(
    kind: 'lego_scene',
    title: t.aiTestLegoSceneTitle,
    blurb: t.aiTestLegoSceneBlurb,
    icon: Icons.toys_rounded,
  ),
  SceneTest(
    kind: 'motherboard_pcb',
    title: t.aiTestMotherboardPcbTitle,
    blurb: t.aiTestMotherboardPcbBlurb,
    icon: Icons.developer_board_rounded,
  ),
  SceneTest(
    kind: 'weapon_skin',
    title: t.aiTestWeaponSkinTitle,
    blurb: t.aiTestWeaponSkinBlurb,
    icon: Icons.palette_outlined,
  ),
  SceneTest(
    kind: 'deagle_skin',
    title: t.aiTestDeagleSkinTitle,
    blurb: t.aiTestDeagleSkinBlurb,
    icon: Icons.palette_outlined,
  ),
  SceneTest(
    kind: 'm4a1s_skin',
    title: t.aiTestM4a1sSkinTitle,
    blurb: t.aiTestM4a1sSkinBlurb,
    icon: Icons.palette_outlined,
  ),
  SceneTest(
    kind: 'xm1014_skin',
    title: t.aiTestXm1014SkinTitle,
    blurb: t.aiTestXm1014SkinBlurb,
    icon: Icons.palette_outlined,
  ),
  SceneTest(
    kind: 'butterfly_knife',
    title: t.aiTestButterflyKnifeTitle,
    blurb: t.aiTestButterflyKnifeBlurb,
    icon: Icons.content_cut_rounded,
  ),
  SceneTest(
    kind: 'website_3d_showcase',
    title: t.aiTestWebsite3dTitle,
    blurb: t.aiTestWebsite3dBlurb,
    icon: Icons.view_in_ar_rounded,
  ),
  SceneTest(
    kind: 'website_luma',
    title: t.aiTestWebsiteLumaTitle,
    blurb: t.aiTestWebsiteLumaBlurb,
    icon: Icons.nightlight_round,
  ),
  SceneTest(
    kind: 'website_landing_page',
    title: t.aiTestWebsiteLandingTitle,
    blurb: t.aiTestWebsiteLandingBlurb,
    icon: Icons.web_rounded,
  ),
  SceneTest(
    kind: 'sports_car',
    title: t.aiTestSportsCarTitle,
    blurb: t.aiTestSportsCarBlurb,
    icon: Icons.directions_car_filled_rounded,
  ),
  SceneTest(
    kind: 'train_world',
    title: t.aiTestTrainWorldTitle,
    blurb: t.aiTestTrainWorldBlurb,
    icon: Icons.train_rounded,
  ),
  SceneTest(
    kind: 'world_timeline',
    title: t.aiTestWorldTimelineTitle,
    blurb: t.aiTestWorldTimelineBlurb,
    icon: Icons.timeline_rounded,
  ),
  SceneTest(
    kind: 'fluid_sim',
    title: t.aiTestFluidSimTitle,
    blurb: t.aiTestFluidSimBlurb,
    icon: Icons.water_drop_rounded,
  ),
  SceneTest(
    kind: 'galaxy',
    title: t.aiTestGalaxyTitle,
    blurb: t.aiTestGalaxyBlurb,
    icon: Icons.rocket_launch_rounded,
  ),
  SceneTest(
    kind: 'cruise_port',
    title: t.aiTestCruisePortTitle,
    blurb: t.aiTestCruisePortBlurb,
    icon: Icons.anchor_rounded,
  ),
];

/// A scene test's page: the searchable list (or banners) of contestants,
/// and the picked one's scene in an embedded WebView.
class SceneTestPage extends StatefulWidget {
  const SceneTestPage({super.key, required this.test, this.openId});

  final SceneTest test;

  /// Start on this entry; going back leaves the page.
  final String? openId;

  @override
  State<SceneTestPage> createState() => _SceneTestPageState();
}

class _SceneTestPageState extends State<SceneTestPage> {
  late String? _selectedId = widget.openId;
  bool _bannerView = false;
  final _searchController = TextEditingController();
  String _query = '';
  bool _started = false;

  bool _withScaleDown = false;

  SceneTest get _test => widget.test;
  String get _kind =>
      _withScaleDown ? _test.scaleDownKind ?? _test.kind : _test.kind;
  String? get _workshopGun =>
      workshopGuns.containsKey(_test.kind) ? _test.kind : null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final repo = AiBenchmarkScope.of(context);
    repo.load();
    final open = widget.openId;
    _withScaleDown =
        open != null && (repo.byId(open)?.usesScaleDown ?? false);
    TestViewPrefs.loadBannerView(_test.kind).then((banners) {
      if (mounted && banners != _bannerView) {
        setState(() => _bannerView = banners);
      }
    });
  }

  void _close() {
    if (widget.openId != null) {
      Navigator.of(context).pop();
    } else {
      setState(() => _selectedId = null);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repo = AiBenchmarkScope.of(context);
    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        final benchmarks = repo.benchmarksOfKind(_kind);
        final query = _query.trim().toLowerCase();
        final filtered = query.isEmpty
            ? benchmarks
            : [
                for (final b in benchmarks)
                  if (b.model.toLowerCase().contains(query)) b,
              ];

        if (_selectedId != null) {
          final selected = repo.byId(_selectedId!);
          if (selected == null) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) setState(() => _selectedId = null);
            });
          } else {
            return _sceneView(context, selected);
          }
        }

        return _listView(context, filtered);
      },
    );
  }

  Widget _listView(BuildContext context, List<AiBenchmark> filtered) {
    final luma = context.luma;
    final t = L.of(context);
    final repo = AiBenchmarkScope.of(context);
    return Scaffold(
      backgroundColor: luma.background,
      appBar: AppBar(
        backgroundColor: luma.background,
        elevation: 0,
        title: Text(_test.title),
        actions: [
          if (_test.kind == 'robot_battles' && BenchmarkWebview.supported)
            RobotArenaAction(
              contestants: repo.benchmarksOfKind(_kind),
              loadScene: (b) => repo.sceneFile(b.id),
            ),
          if (_test.kind == 'airline_algorithm' && BenchmarkWebview.supported)
            AirlineMatchAction(
              contestants: repo.benchmarksOfKind(_kind),
              loadScene: (b) => repo.sceneFile(b.id),
            ),
          if (!_test.scored && _test.voted)
            ArenaVoteAction(
              // Its own votes: a run with help isn't up against one without.
              key: ValueKey(_kind),
              kind: _kind,
              title: _test.title,
              contestants: repo.benchmarksOfKind(_kind),
              loadScene: (b) async => ArenaScene.file(
                (await repo.sceneFile(b.id)).path,
                workshopGun: _workshopGun,
              ),
            ),
        ],
      ),
      body: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.aiTestBenchmarkModel,
                    style: TextStyle(
                      color: luma.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _test.blurb,
                    style: TextStyle(color: luma.textSecondary, fontSize: 13),
                  ),
                  const SizedBox(height: 20),
                  if (_test.scaleDownKind != null) ...[
                    LumaSegmentedTabs(
                      tabs: [t.aiTestToolsOwn, t.aiTestToolsScaleDown],
                      selectedIndex: _withScaleDown ? 1 : 0,
                      onSelect: (i) => setState(() => _withScaleDown = i == 1),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _withScaleDown
                          ? t.aiTestToolsScaleDownHint
                          : t.aiTestToolsOwnHint,
                      style: TextStyle(color: luma.textMuted, fontSize: 12.5),
                    ),
                    const SizedBox(height: 16),
                  ],
                  ModelSearchField(
                    controller: _searchController,
                    onChanged: (v) => setState(() => _query = v),
                  ),
                  const SizedBox(height: 20),
                  if (_test.scored && !repo.loading && filtered.isNotEmpty) ...[
                    BenchmarkScoreChart(
                      entries: filtered,
                      onPick: (b) => setState(() => _selectedId = b.id),
                    ),
                    const SizedBox(height: 20),
                  ],
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 16,
                    runSpacing: 8,
                    children: [
                      Text(
                        t.aiTestSelectModel,
                        style: TextStyle(
                          color: luma.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      LumaSegmentedTabs(
                        tabs: [t.aiTestViewList, t.aiTestViewBanners],
                        selectedIndex: _bannerView ? 1 : 0,
                        onSelect: (i) {
                          final banners = i == 1;
                          setState(() => _bannerView = banners);
                          TestViewPrefs.saveBannerView(_test.kind, banners);
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (repo.loading)
            const SliverPadding(
              padding: EdgeInsets.all(32),
              sliver: SliverToBoxAdapter(
                child: Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.4),
                  ),
                ),
              ),
            )
          else if (filtered.isEmpty && _query.trim().isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              sliver: SliverToBoxAdapter(
                child: LumaEmptyState(
                  icon: Icons.search_off_rounded,
                  title: t.aiTestNoMatch(_query.trim()),
                  subtitle: t.aiTestTrySearchShorter,
                ),
              ),
            )
          else if (filtered.isEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              sliver: SliverToBoxAdapter(
                child: LumaEmptyState(
                  icon: _test.icon,
                  title: t.statsNoEntriesYet,
                  subtitle: repo.canRefresh
                      ? (_test.scored
                            ? t.aiTestNoResultsYet
                            : t.aiTestNoScenesYet)
                      : t.aiTestScenesDownloadNoAccount,
                  action: LumaGhostButton(
                    label: repo.refreshing
                        ? t.accountOverviewRefreshing
                        : t.commonRefresh,
                    icon: Icons.refresh_rounded,
                    onTap: repo.refreshing || !repo.canRefresh
                        ? null
                        : () => repo.refreshFromServer(force: true),
                  ),
                ),
              ),
            )
          else if (_bannerView)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              sliver: SliverModelBannerGrid(
                models: filtered,
                fallbackIcon: _test.icon,
                onPick: (b) => setState(() => _selectedId = b.id),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              sliver: SliverList.builder(
                itemCount: filtered.length,
                itemBuilder: (context, index) {
                  final entry = filtered[index];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: ModelButton(
                      model: entry.model,
                      vendor: entry.vendor,
                      scaleDown: entry.usesScaleDown,
                      description: entry.description,
                      onTap: () => setState(() => _selectedId = entry.id),
                      isSelected: false,
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _openDocument(AiBenchmark benchmark, String extension) async {
    final t = L.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final scene = await AiBenchmarkScope.of(context).sceneFile(benchmark.id);
      final file = await extractDocument(scene, extension);
      if (!mounted) return;
      if (file == null) throw StateError(t.aiTestDownloadFailed);
      await openAssistantFileExternally(context, file.path);
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(t.aiTestLoadFailedBody(e is StateError ? e.message : '$e')),
        ),
      );
    }
  }

  Widget _sceneView(BuildContext context, AiBenchmark benchmark) {
    final luma = context.luma;
    final t = L.of(context);
    final repo = AiBenchmarkScope.of(context);
    final back = IconButton(
      icon: const Icon(Icons.arrow_back_rounded),
      onPressed: _close,
    );

    final document = _test.document;
    final actions = [
      if (document != null)
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: TextButton.icon(
            onPressed: () => _openDocument(benchmark, document.extension),
            icon: const Icon(Icons.open_in_new_rounded, size: 18),
            label: Text(t.aiTestOpenInApp(document.app)),
          ),
        ),
      if (_test.scaleDownKind != null)
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: _ReplayFilesButton(
            key: ValueKey(benchmark.id),
            loadScene: () => repo.sceneFile(benchmark.id),
          ),
        ),
    ];

    if (!BenchmarkWebview.supported) {
      return Scaffold(
        backgroundColor: luma.background,
        appBar: AppBar(
          backgroundColor: luma.background,
          elevation: 0,
          title: Text(_test.title),
          leading: back,
          bottom: BenchmarkTokenBar(benchmark.tokenUse),
          actions: actions,
        ),
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: LumaEmptyState(
            icon: Icons.computer_rounded,
            title: t.aiTestNotAvailablePlatform,
            subtitle: t.aiTestScenePlatformBody(_test.title),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: luma.background,
      appBar: AppBar(
        backgroundColor: luma.background,
        elevation: 0,
        title: Text(_test.title),
        leading: back,
        bottom: BenchmarkTokenBar(benchmark.tokenUse),
        actions: actions,
      ),
      body: FutureBuilder<File>(
        future: repo.sceneFile(benchmark.id),
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(
                    valueColor: AlwaysStoppedAnimation<Color>(luma.accent),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    t.aiTestDownloadingModel(benchmark.model),
                    style: TextStyle(color: luma.textMuted, fontSize: 13),
                  ),
                ],
              ),
            );
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return Padding(
              padding: const EdgeInsets.all(24),
              child: LumaEmptyState(
                icon: Icons.cloud_off_rounded,
                title: t.aiTestCouldNotLoadModel(benchmark.model),
                subtitle: t.aiTestLoadFailedBody(
                  '${snapshot.error ?? t.aiTestDownloadFailed}',
                ),
                action: LumaGhostButton(
                  label: t.commonRetry,
                  icon: Icons.refresh_rounded,
                  onTap: () => setState(() {}),
                ),
              ),
            );
          }
          return _SceneWebview(
            path: snapshot.data!.path,
            workshopGun: _workshopGun,
          );
        },
      ),
    );
  }
}

/// "Open a file": the finished Office files and film inside a replay, each
/// opened in the app the system uses for it.
class _ReplayFilesButton extends StatefulWidget {
  const _ReplayFilesButton({super.key, required this.loadScene});

  final Future<File> Function() loadScene;

  @override
  State<_ReplayFilesButton> createState() => _ReplayFilesButtonState();
}

class _ReplayFilesButtonState extends State<_ReplayFilesButton> {
  List<String> _names = const [];
  File? _scene;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final scene = await widget.loadScene();
      final names = await loadReplayFileNames(scene);
      if (mounted) {
        setState(() {
          _scene = scene;
          _names = names;
        });
      }
    } catch (_) {
      // The page itself says why the replay couldn't be loaded.
    }
  }

  Future<void> _open(String name) async {
    final t = L.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final file = await extractReplayFile(_scene!, name);
      if (!mounted) return;
      if (file == null) throw StateError(t.aiTestDownloadFailed);
      await openAssistantFileExternally(context, file.path);
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            t.aiTestLoadFailedBody(e is StateError ? e.message : '$e'),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_names.isEmpty) return const SizedBox.shrink();
    return MenuAnchor(
      menuChildren: [
        for (final name in _names)
          MenuItemButton(
            leadingIcon: Icon(switch (name.split('.').last) {
              'docx' => Icons.article_outlined,
              'xlsx' => Icons.table_chart_outlined,
              'pptx' => Icons.slideshow_rounded,
              _ => Icons.movie_outlined,
            }, size: 18),
            onPressed: () => _open(name),
            child: Text(name),
          ),
      ],
      builder: (context, menu, _) => TextButton.icon(
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        icon: const Icon(Icons.open_in_new_rounded, size: 18),
        label: Text(L.of(context).aiTestOpenFile),
      ),
    );
  }
}

class _SceneWebview extends StatefulWidget {
  const _SceneWebview({required this.path, required this.workshopGun});

  final String path;
  final String? workshopGun;

  @override
  State<_SceneWebview> createState() => _SceneWebviewState();
}

class _SceneWebviewState extends State<_SceneWebview> {
  bool _loading = true;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Stack(
      children: [
        Positioned.fill(
          child: BenchmarkWebview(
            key: ValueKey(widget.path),
            path: widget.path,
            workshopGun: widget.workshopGun,
            onLoaded: () {
              if (mounted) setState(() => _loading = false);
            },
          ),
        ),
        if (_loading)
          Center(
            child: CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(luma.accent),
            ),
          ),
      ],
    );
  }
}
