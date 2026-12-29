import 'dart:io';
import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../leaderboard/ai_vendor_style.dart';
import '../leaderboard/vendor_logos.dart';
import 'ai_benchmark.dart';
import 'ai_benchmark_scope.dart';
import 'arena/arena_page.dart';
import 'benchmark_token_bar.dart';
import 'benchmark_webview.dart';
import 'model_banner.dart';
import 'model_search_field.dart';
import 'test_view_prefs.dart';

/// The **Pagoda Test** page loads an interactive Three.js voxel garden
/// benchmark — a procedurally generated Japanese garden with a 5-story pagoda.
///
/// The scene demonstrates voxel rendering, animation, interaction, and dynamic
/// day/night cycles. It runs in an embedded WebView on Windows and phones.
///
/// Scenes used to ship inside the app bundle; they live on the luma server
/// now. The roster comes from [AiBenchmarkScope], each scene downloads on
/// first open and is cached on disk after that.
class PagodaTestPage extends StatefulWidget {
  const PagodaTestPage({super.key, this.openId});

  /// Start on this entry; going back leaves the page.
  final String? openId;

  @override
  State<PagodaTestPage> createState() => _PagodaTestPageState();
}

/// The scenes that ship in the app.
List<AiBenchmark> bundledPagodaBenchmarks(L t) => [
    AiBenchmark(
      id: 'pagoda_step5',
      kind: 'pagoda',
      model: 'Step 5',
      description: t.aiTestsPagodaDescStep5,
      sizeBytes: 0,
      sha256: '',
    ),
    AiBenchmark(
      id: 'pagoda_gpt6_luna_low',
      kind: 'pagoda',
      model: 'GPT 6 Luna (Low)',
      description: t.aiTestsPagodaDescIndependent,
      sizeBytes: 0,
      sha256: '',
    ),
    AiBenchmark(
      id: 'pagoda_space_bunny_xhigh',
      kind: 'pagoda',
      model: 'Space Bunny (Xhigh)',
      description: t.aiTestsPagodaDescSpaceBunny,
      sizeBytes: 0,
      sha256: '',
    ),
    AiBenchmark(
      id: 'pagoda_sonnet55_xhigh',
      kind: 'pagoda',
      model: 'Sonnet 5.5 (Xhigh)',
      description: t.aiTestsPagodaDescSonnetXhigh,
      sizeBytes: 0,
      sha256: '',
    ),
    AiBenchmark(
      id: 'pagoda_gpt_sol_61_xhigh',
      kind: 'pagoda',
      model: 'GPT 6.1 Sol (Xhigh)',
      description: t.aiTestsPagodaDescGptSolXhigh,
      sizeBytes: 0,
      sha256: '',
    ),
    AiBenchmark(
      id: 'pagoda_gpt_sol_61_low',
      kind: 'pagoda',
      model: 'GPT 6.1 Sol (Low)',
      description: t.aiTestsPagodaDescGptSolLow,
      sizeBytes: 0,
      sha256: '',
    ),
];

const _modelVendorPrefixes = <String, String>{
  'solar ': 'upstage',
  'apodex ': 'apodex',
  'north mini code': 'cohere',
  'cohere-': 'cohere',
  'cohere ': 'cohere',
  'command-': 'cohere',
  'command ': 'cohere',
  'ling ': 'inclusionai',
  'ling-': 'inclusionai',
  'dots3-': 'dots-studio',
  'nova micro': 'amazon',
  'amazon ergo': 'amazon',
  'mercury ': 'inception',
  'granite ': 'ibm-granite',
  'beam ': 'reflection',
  'particle-': 'particle-ai',
  'nex-n': 'nex-agi',
  'ernie-': 'baidu',
  'ernie ': 'baidu',
  'inkling ': 'thinkingmachines',
  'daisyrose ': 'radixark',
  'flint ': 'recursive',
  'flint-': 'recursive',
  'phi-': 'microsoft',
  'phi ': 'microsoft',
};

/// Resolves the roster's vendor key or infers it from older model names.
String? pagodaVendorKey(String model, {String vendor = ''}) {
  if (vendor.isNotEmpty) {
    return switch (vendor) {
      'hy4' => 'tencent',
      'laguna' => 'poolside',
      _ => vendor,
    };
  }
  final m = model.trim().toLowerCase();
  for (final entry in _modelVendorPrefixes.entries) {
    if (m.startsWith(entry.key)) return entry.value;
  }
  if (m == 'beam') return 'reflection';
  if (m.contains('space bunny')) return 'spacebunny';
  if (m.contains('step 5') || m.contains('stepfun')) return 'stepfun';
  if (m.contains('mistral')) return 'mistralai';
  if (m.contains('nemotron')) return 'nvidia';
  if (m.contains('haiku') ||
      m.contains('sonnet') ||
      m.contains('opus') ||
      m.contains('claude') ||
      m.contains('fable')) {
    return 'anthropic';
  }
  if (m.contains('muse spark') || m.contains('llama')) return 'meta';
  if (m.contains('grok')) return 'x-ai';
  if (m.contains('hy4')) return 'tencent';
  if (m.contains('gemini') || m.contains('gemma')) return 'google';
  if (m.contains('gpt') || m.contains('openai')) return 'openai';
  if (m.contains('glm') || m.contains('zhipu')) return 'z-ai';
  if (m.contains('qwen')) return 'qwen';
  if (m.contains('deepseek')) return 'deepseek';
  if (m.contains('kimi') || m.contains('moonshot')) return 'moonshotai';
  if (m.contains('minimax')) return 'minimax';
  if (m.contains('seed')) return 'seed';
  if (m.contains('mimo') || m.contains('xiaomi')) return 'xiaomi';
  if (m.contains('mai code') || m.contains('copilot') || m.contains('github')) {
    return 'github';
  }
  if (m.contains('pickle')) return 'pickle';
  if (m.contains('laguna')) return 'poolside';
  return null;
}

/// Display name of the vendor behind [model], for by-vendor lines and
/// logo tooltips.
String pagodaVendorName(String model, {String vendor = ''}) {
  switch (pagodaVendorKey(model, vendor: vendor)) {
    case 'spacebunny':
      return 'Space Bunny';
    case 'stepfun':
      return 'StepFun';
    case 'anthropic':
      return 'Anthropic';
    case 'meta':
      return 'Meta';
    case 'nvidia':
      return 'NVIDIA';
    case 'openai':
      return 'OpenAI';
    case 'z-ai':
      return 'Z.ai';
    case 'qwen':
      return 'Qwen';
    case 'deepseek':
      return 'DeepSeek';
    case 'moonshotai':
      return 'Moonshot AI';
    case 'minimax':
      return 'MiniMax';
    case 'mistralai':
      return 'Mistral AI';
    case 'x-ai':
      return 'xAI';
    case 'google':
      return 'Google';
    case 'seed':
      return 'ByteDance';
    case 'tencent':
      return 'Tencent Hunyuan';
    case 'xiaomi':
      return 'Xiaomi';
    case 'github':
      return 'GitHub Copilot';
    case 'pickle':
      return 'Big Pickle';
    case 'poolside':
      return 'Poolside';
    case 'upstage':
      return 'Upstage';
    case 'apodex':
      return 'Apodex';
    case 'cohere':
      return 'Cohere';
    case 'inclusionai':
      return 'inclusionAI';
    case 'dots-studio':
      return 'Dots Studio';
    case 'amazon':
      return 'Amazon';
    case 'inception':
      return 'Inception Labs';
    case 'ibm-granite':
      return 'IBM';
    case 'reflection':
      return 'Reflection AI';
    case 'particle-ai':
      return 'Particle AI';
    case 'nex-agi':
      return 'Nex AGI';
    case 'baidu':
      return 'Baidu';
    case 'thinkingmachines':
      return 'Thinking Machines Lab';
    case 'radixark':
      return 'RadixArk';
    case 'recursive':
      return 'Recursive';
    case 'microsoft':
      return 'Microsoft';
    case _:
      return model;
  }
}

/// Company colors behind a model button.
List<Color> pagodaBrandStops(String model, {String vendor = ''}) {
  final key = pagodaVendorKey(model, vendor: vendor);
  return switch (key) {
    'spacebunny' => const [Color(0xFF7C5CFF), Color(0xFF2DD4BF)],
    'mistralai' => const [
      Color(0xFFFFD800),
      Color(0xFFFF8205),
      Color(0xFFE10500),
    ],
    'seed' => const [Color(0xFF00C8C8)],
    'xiaomi' => const [Color(0xFFFF6900)],
    'github' => const [Color(0xFF6E40C9)],
    'pickle' => const [Color(0xFF6DBE45)],
    _ => [vendorColor(key ?? '')],
  };
}

class _PagodaTestPageState extends State<PagodaTestPage> {
  static const _nativeModelIds = {
    'pagoda_gpt6_luna_low',
    'pagoda_step5',
    'pagoda_space_bunny_xhigh',
    'pagoda_sonnet55_xhigh',
    'pagoda_gpt_sol_61_xhigh',
    'pagoda_gpt_sol_61_low',
  };

  /// Bundled scenes, by benchmark id. These ship in the app rather than on
  /// the luma server, so they are opened straight off disk.
  static const _nativeAssetPaths = <String, String>{
    'pagoda_gpt6_luna_low': 'assets/pagoda_gpt6_luna_low.html',
    'pagoda_step5': 'assets/tests/pagoda_step5.html',
    'pagoda_space_bunny_xhigh': 'assets/tests/pagoda_space_bunny.html',
    'pagoda_sonnet55_xhigh': 'assets/tests/pagoda_sonnet55_xhigh.html',
    'pagoda_gpt_sol_61_xhigh': 'assets/tests/pagoda_gpt_sol_61_xhigh.html',
    'pagoda_gpt_sol_61_low': 'assets/tests/pagoda_gpt_sol_61_low.html',
  };
  late String? _selectedId = widget.openId;
  bool _bannerView = false;
  final _searchController = TextEditingController();
  String _query = '';
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    AiBenchmarkScope.of(context).load();
    TestViewPrefs.loadBannerView('pagoda').then((banners) {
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
        final t = L.of(context);
        final benchmarks = [
          ...repo
              .benchmarksOfKind('pagoda')
              .where((b) => !_nativeModelIds.contains(b.id)),
          ...bundledPagodaBenchmarks(t),
        ];
        final query = _query.trim().toLowerCase();
        final filtered = query.isEmpty
            ? benchmarks
            : [
                for (final b in benchmarks)
                  if (b.model.toLowerCase().contains(query)) b,
              ];

        if (_selectedId != null) {
          if (_nativeModelIds.contains(_selectedId)) {
            return _sceneView(
              context,
              benchmarks.firstWhere((b) => b.id == _selectedId),
            );
          }
          final selected = repo.byId(_selectedId!);
          if (selected == null) {
            // The roster moved under us (rare) — back to the list.
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) setState(() => _selectedId = null);
            });
          } else {
            return _sceneView(context, selected);
          }
        }

        return _listView(context, filtered, benchmarks);
      },
    );
  }

  Widget _listView(
    BuildContext context,
    List<AiBenchmark> filtered,
    List<AiBenchmark> all,
  ) {
    final luma = context.luma;
    final t = L.of(context);
    final repo = AiBenchmarkScope.of(context);
    return Scaffold(
      backgroundColor: luma.background,
      appBar: AppBar(
        backgroundColor: luma.background,
        elevation: 0,
        title: Text(t.aiTestsPagodaTitle),
        actions: [
          ArenaVoteAction(
            kind: 'pagoda',
            title: t.aiTestsPagodaTitle,
            contestants: all,
            loadScene: (b) async => _nativeModelIds.contains(b.id)
                ? ArenaScene.asset(
                    _nativeAssetPaths[b.id] ??
                        'assets/tests/pagoda_space_bunny.html',
                  )
                : ArenaScene.file((await repo.sceneFile(b.id)).path),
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
                    t.aiTestsBenchmarkSceneHeading,
                    style: TextStyle(
                      color: luma.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    t.aiTestsPagodaIntro,
                    style: TextStyle(color: luma.textSecondary, fontSize: 13),
                  ),
                  const SizedBox(height: 20),
                  ModelSearchField(
                    controller: _searchController,
                    onChanged: (v) => setState(() => _query = v),
                  ),
                  const SizedBox(height: 20),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 16,
                    runSpacing: 8,
                    children: [
                      Text(
                        t.aiTestsSelectModel,
                        style: TextStyle(
                          color: luma.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      LumaSegmentedTabs(
                        tabs: [t.aiTestsListView, t.aiTestsBannersView],
                        selectedIndex: _bannerView ? 1 : 0,
                        onSelect: (i) {
                          final banners = i == 1;
                          setState(() => _bannerView = banners);
                          TestViewPrefs.saveBannerView('pagoda', banners);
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
                  title: t.aiTestsNoModelsMatch(_query.trim()),
                  subtitle: t.aiTestsTryShorterSearch,
                ),
              ),
            )
          else if (filtered.isEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              sliver: SliverToBoxAdapter(
                child: LumaEmptyState(
                  icon: Icons.cloud_download_outlined,
                  title: t.aiTestsNoBenchmarksYet,
                  subtitle: repo.canRefresh
                      ? t.aiTestsBenchmarkListFailed
                      : t.aiTestsBenchmarksSignInHint,
                  action: LumaGhostButton(
                    label: repo.refreshing ? t.aiTestsRefreshing : t.commonRetry,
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
                fallbackIcon: Icons.temple_buddhist_rounded,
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

  Widget _sceneView(BuildContext context, AiBenchmark benchmark) {
    final luma = context.luma;
    final t = L.of(context);
    final repo = AiBenchmarkScope.of(context);

    if (!BenchmarkWebview.supported) {
      return Scaffold(
        backgroundColor: luma.background,
        appBar: AppBar(
          backgroundColor: luma.background,
          elevation: 0,
          title: Text(t.aiTestsPagodaTitle),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: _close,
          ),
          bottom: BenchmarkTokenBar(benchmark.tokenUse),
        ),
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: LumaEmptyState(
            icon: Icons.computer_rounded,
            title: t.aiTestsNotAvailableOnPlatform,
            subtitle: t.aiTestsNeedsWindowsDesktop(t.aiTestsPagodaTitle),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: luma.background,
      appBar: AppBar(
        backgroundColor: luma.background,
        elevation: 0,
        title: Text(t.aiTestsPagodaTitle),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: _close,
        ),
        bottom: BenchmarkTokenBar(benchmark.tokenUse),
      ),
      body: _nativeModelIds.contains(benchmark.id)
          ? _SceneWebview(
              assetPath:
                  _nativeAssetPaths[benchmark.id] ??
                  'assets/tests/pagoda_space_bunny.html',
            )
          : FutureBuilder<File>(
              future: repo.sceneFile(benchmark.id),
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(
                          valueColor: AlwaysStoppedAnimation<Color>(
                            luma.accent,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          t.aiTestsDownloadingModel(benchmark.model),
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
                      title: t.aiTestsCouldNotLoadModel(benchmark.model),
                      subtitle: t.aiTestsSceneLoadFailedBody(
                        snapshot.error?.toString() ?? t.aiTestsDownloadFailed,
                      ),
                      action: LumaGhostButton(
                        label: t.commonRetry,
                        icon: Icons.refresh_rounded,
                        onTap: () => setState(() {}),
                      ),
                    ),
                  );
                }
                return _SceneWebview(path: snapshot.data!.path);
              },
            ),
    );
  }
}

/// The embedded scene, remounted per file so going back and opening another
/// model never shows the previous scene.
class _SceneWebview extends StatefulWidget {
  const _SceneWebview({this.path, this.assetPath});

  final String? path;
  final String? assetPath;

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
            key: ValueKey(widget.path ?? widget.assetPath),
            path: widget.path,
            assetPath: widget.assetPath,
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

/// A button to select and start a model benchmark.
class ModelButton extends StatefulWidget {
  const ModelButton({
    super.key,
    required this.model,
    required this.description,
    required this.onTap,
    required this.isSelected,
    this.vendor = '',
    this.scaleDown = false,
  });

  /// ScaleDown made this run's tool calls: two logos, and its blue on the
  /// right against the company's colour on the left.
  final bool scaleDown;

  final String model;
  final String description;

  /// Vendor key the roster names for [model], or '' to match on the name.
  final String vendor;
  final VoidCallback onTap;
  final bool isSelected;

  @override
  State<ModelButton> createState() => _ModelButtonState();
}

class _ModelButtonState extends State<ModelButton> {
  bool _hovered = false;

  bool get _isMistral => _vendorKey() == 'mistralai';

  List<Color> _brandStops() =>
      pagodaBrandStops(widget.model, vendor: widget.vendor);

  String? _vendorKey() => pagodaVendorKey(widget.model, vendor: widget.vendor);

  String _badgeLabel() => pagodaVendorName(widget.model, vendor: widget.vendor);

  Widget _logoBadge() {
    if (widget.scaleDown) {
      return ScaleDownLogoPair(
        vendorKey: _vendorKey() ?? '',
        vendor: _badgeLabel(),
        size: 32,
        ring: context.luma.surface,
      );
    }
    return VendorLogo(
      vendor: _vendorKey() ?? '',
      vendorName: _badgeLabel(),
      size: 32,
    );
  }

  /// Static background wash for the button: the company gradient for most
  /// models, Mistral's diagonal cube mosaic (see [_MistralCubesPainter]).
  Widget _brandUnderlay() {
    if (_isMistral && !widget.scaleDown) {
      return const CustomPaint(painter: _MistralCubesPainter());
    }
    return DecoratedBox(
      decoration: BoxDecoration(gradient: _buildGradient()),
      child: const SizedBox.expand(),
    );
  }

  /// Company gradient painted over the card base: it runs from the left edge
  /// and fades fully to transparent at the middle (`Alignment.center`), so
  /// the right half stays the plain surface.
  ///
  /// Deliberately a static per-model layer (see `build`): it is never part
  /// of the hover animation.
  Gradient _buildGradient() {
    final brand = _brandStops().first;
    if (widget.scaleDown) {
      return LinearGradient(
        colors: [
          brand.withValues(alpha: 0.38),
          Color.lerp(brand, scaleDownBlue, 0.6)!.withValues(alpha: 0.12),
          scaleDownBlue.withValues(alpha: 0.42),
        ],
        stops: const [0, 0.5, 1],
      );
    }
    return LinearGradient(
      begin: Alignment.centerLeft,
      end: Alignment.center,
      colors: [brand.withValues(alpha: 0.38), brand.withValues(alpha: 0.0)],
    );
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final base = _hovered ? luma.surfaceHover : luma.surface;
    final brand = _isMistral ? const Color(0xFFFF8205) : _brandStops().first;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        decoration: BoxDecoration(
          color: base,
          border: Border.all(color: _hovered ? brand : luma.border, width: 1),
          borderRadius: BorderRadius.circular(12),
        ),
        // Static gradient underlay: hover animates only the base color and
        // border above. Re-animating the gradient itself on every hover
        // frame — chiefly Mistral's hard-stop blocks — is what flickered.
        child: Stack(
          children: [
            Positioned.fill(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: _brandUnderlay(),
              ),
            ),
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: widget.onTap,
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      _logoBadge(),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              widget.model,
                              style: TextStyle(
                                color: luma.textPrimary,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              widget.description,
                              style: TextStyle(
                                color: luma.textMuted,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      AnimatedSlide(
                        duration: const Duration(milliseconds: 160),
                        offset: Offset(_hovered ? 0.2 : 0, 0),
                        child: Icon(
                          Icons.arrow_forward_rounded,
                          size: 20,
                          color: brand,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Mistral's button background: small voxel cubes tiling the left half,
/// shaded yellow → orange → red along the top-left to bottom-right diagonal.
class _MistralCubesPainter extends CustomPainter {
  const _MistralCubesPainter();

  static const _yellow = Color(0xFFFFD800);
  static const _orange = Color(0xFFFF8205);
  static const _red = Color(0xFFE10500);

  static Color _at(double t) => t < 0.5
      ? Color.lerp(_yellow, _orange, t * 2)!
      : Color.lerp(_orange, _red, (t - 0.5) * 2)!;

  @override
  void paint(Canvas canvas, Size size) {
    const cube = 9.0;
    const step = 12.0; // cube + gap
    final halfW = size.width / 2;
    final cols = (halfW / step).floor();
    if (cols < 1) return;
    final rows = (size.height / step).ceil().clamp(1, 1 << 20);
    final yOff = (size.height - (rows * step - (step - cube))) / 2;
    final denom = (cols + rows - 2).clamp(1, 1 << 20);
    final paint = Paint();
    for (var col = 0; col < cols; col++) {
      for (var row = 0; row < rows; row++) {
        final t = ((col + row) / denom).clamp(0.0, 1.0);
        paint.color = _at(t).withValues(alpha: 0.42);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(col * step, yOff + row * step, cube, cube),
            const Radius.circular(2),
          ),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
