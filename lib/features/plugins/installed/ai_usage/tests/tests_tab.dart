import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import 'ai_benchmark_repository.dart';
import 'ai_benchmark_scope.dart';
import 'airline_game/airline_games_page.dart';
import 'arena/arena_source.dart';
import 'arena/arena_votes.dart';
import 'arena/benchmark_rankings_page.dart';
import 'benchmark_search_page.dart';
import 'cathedral_test_page.dart';
import 'cruise_ship_test_page.dart';
import 'decider_results.dart';
import 'decider_test_page.dart';
import 'wiki_search_test_page.dart';
import 'tts_test_page.dart';
import 'engine_test_page.dart';
import 'hero_tile.dart';
import 'keyboard_test_page.dart';
import 'pagoda_test_page.dart';
import 'pc_test_page.dart';
import 'scene_test_page.dart';
import 'server_rack_test_page.dart';

/// The plugin's **Tests** section: a board of hero tiles, one per experiment,
/// each opening its own screen.
///
/// Five square tiles to a row, sized to share the width. They stay square, so
/// the artwork keeps the framing it was cropped for.
///
/// Tile artwork downloads from the luma server with the benchmark roster (see
/// [AiBenchmarkScope]); until it arrives the tiles show their gradient
/// stand-in, so the tab looks deliberate with no account at all.
class TestsTab extends StatefulWidget {
  const TestsTab({super.key});

  @override
  State<TestsTab> createState() => _TestsTabState();
}

class _TestsTabState extends State<TestsTab> {
  bool _started = false;

  /// Drawn once per visit so the tiles can show different artwork each time
  /// the section opens, with stable picks across builds.
  final int _seed = Random().nextInt(1 << 32);

  /// Tiles per row on a wide window. Narrower windows drop columns rather
  /// than shrinking a tile below [_minTileWidth], where its label stops
  /// fitting the purple band.
  static const int _columns = 5;
  static const double _minTileWidth = 200;
  static const double _gap = 18;

  /// The scene each tile shows this visit, for as long as it stays eligible.
  final Map<String, String> _picks = {};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final repo = AiBenchmarkScope.of(context);
    repo.load();
    _loadTopVoted(repo, allArenaTestKinds(L.of(context)));
  }

  /// Ranks each test's arena votes and keeps its top [arenaBannerLimit] for the
  /// tiles. The shared board when this device has an approved account, this
  /// device's own votes otherwise.
  Future<void> _loadTopVoted(
    AiBenchmarkRepository repo,
    List<String> kinds,
  ) async {
    await repo.readTopVoted();
    if (mounted) setState(() {});
    final source = repo.canRefresh
        ? ServerArenaVoteSource(repo)
        : LocalArenaVoteSource();
    final fresh = <String, List<String>>{};
    try {
      final boards = await source.loadAll(kinds);
      for (final entry in boards.entries) {
        fresh[entry.key] = arenaTopIds(
          repo.benchmarksOfKind(entry.key).map((b) => b.id),
          entry.value.all,
          hidden: entry.value.hidden,
        );
      }
    } catch (_) {
      // Keep last known rankings if the server couldn't be reached.
    }
    await repo.saveTopVoted(fresh);
    if (mounted) setState(() {});
  }

  /// Artwork for a test's tile: a preview of one of that test's top
  /// [arenaBannerLimit] scenes by arena votes, picked at random for this visit.
  /// Uses generic artwork while the ranking or the preview is unavailable,
  /// or, with [anyEntry], a preview of any of the test's entries.
  ///
  /// The pick is taken over the roster rather than only the previews already
  /// on disk, so a preview arriving mid-visit never swaps the picture out
  /// from under the user.
  File? _tileArt(
    AiBenchmarkRepository repo,
    String kind, {
    bool anyEntry = false,
  }) {
    final fallback = repo.fallbackFile(kind);
    final top = repo.topVoted(kind) ?? const <String>[];
    if (top.isEmpty && !anyEntry) return fallback;

    final withPreview = {
      for (final b in repo.benchmarksOfKind(kind))
        if (b.hasPreview) b.id,
    };
    var pool = top.take(arenaBannerLimit).where(withPreview.contains).toList();
    if (pool.isEmpty && anyEntry) pool = withPreview.toList();
    if (pool.isEmpty) return fallback;

    var id = _picks[kind];
    if (id == null || !pool.contains(id)) {
      id = pool[(_seed ^ kind.hashCode).abs() % pool.length];
      _picks[kind] = id;
    }
    final file = repo.previewFile(id);
    if (file == null) repo.ensurePreview(id);
    return file ?? fallback;
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final repo = AiBenchmarkScope.of(context);
    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.aiUsageSectionTests,
                        style: TextStyle(
                          color: luma.textPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        t.aiTestsBlurb,
                        style: TextStyle(color: luma.textMuted, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      LumaGhostButton(
                        label: t.aiTestsSearch,
                        icon: Icons.search_rounded,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const BenchmarkSearchPage(),
                          ),
                        ),
                      ),
                      LumaGhostButton(
                        label: t.aiTestsRankings,
                        icon: Icons.leaderboard_rounded,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const BenchmarkRankingsPage(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = min(
                  _columns,
                  max(
                    1,
                    (constraints.maxWidth + _gap) ~/ (_minTileWidth + _gap),
                  ),
                );
                final width =
                    (constraints.maxWidth - _gap * (columns - 1)) / columns;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: _gap,
                      runSpacing: _gap,
                      children: _tiles(context, repo, width.floorToDouble()),
                    ),
                    for (final banner in _banners(
                      context,
                      constraints.maxWidth.floorToDouble(),
                    )) ...[
                      const SizedBox(height: _gap),
                      banner,
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  /// Tests whose result is a graph or a score rather than a model: one
  /// full-width banner each, below every model tile.
  List<Widget> _banners(BuildContext context, double width) {
    final t = L.of(context);
    final openScreen = t.aiTestOpenScreen;
    final newOpenScreen = t.aiTestNewOpenScreen;
    return [
      LumaHeroBanner(
        title: 'Wiki search test',
        subtitle: openScreen,
        fallbackIcon: Icons.search_rounded,
        width: width,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const WikiSearchTestPage()),
        ),
      ),
      LumaHeroBanner(
        title: t.airlineLiveTitle,
        subtitle: newOpenScreen,
        fallbackIcon: Icons.flight_takeoff_rounded,
        width: width,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const AirlineGamesPage()),
        ),
      ),
      LumaHeroBanner(
        title: t.aiTestDeciderTitle,
        subtitle: newOpenScreen,
        fallbackIcon: Icons.gavel_rounded,
        width: width,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const DeciderTestPage()),
        ),
      ),
      LumaHeroBanner(
        title: t.aiTestDeciderSupportTitle,
        subtitle: newOpenScreen,
        fallbackIcon: Icons.support_agent_rounded,
        width: width,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => const DeciderTestPage(test: DeciderTest.support),
          ),
        ),
      ),
      LumaHeroBanner(
        title: t.aiTestTtsTitle,
        subtitle: newOpenScreen,
        fallbackIcon: Icons.record_voice_over_rounded,
        width: width,
        onTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => const TtsTestPage())),
      ),
      for (final test in sceneTestsOf(t))
        if (test.scored)
          LumaHeroBanner(
            title: test.title,
            subtitle: newOpenScreen,
            fallbackIcon: test.icon,
            width: width,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => SceneTestPage(test: test),
              ),
            ),
          ),
    ];
  }

  /// Tests that produce a model to look at: square tiles with scene artwork.
  List<Widget> _tiles(
    BuildContext context,
    AiBenchmarkRepository repo,
    double width,
  ) {
    final t = L.of(context);
    final openScreen = t.aiTestOpenScreen;
    final newOpenScreen = t.aiTestNewOpenScreen;
    return [
      LumaHeroTile(
        title: t.aiTestPagodaTitle,
        subtitle: openScreen,
        imageFile: _tileArt(repo, 'pagoda'),
        artworkAboveBand: true,
        fallbackIcon: Icons.temple_buddhist_rounded,
        width: width,
        onTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => const PagodaTestPage())),
      ),
      LumaHeroTile(
        title: t.aiTestEngineTitle,
        subtitle: openScreen,
        imageFile: _tileArt(repo, 'engine'),
        artworkAboveBand: true,
        fallbackIcon: Icons.precision_manufacturing_rounded,
        width: width,
        onTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => const EngineTestPage())),
      ),
      LumaHeroTile(
        title: t.aiTestPcTitle,
        subtitle: openScreen,
        imageFile: _tileArt(repo, 'pc'),
        artworkAboveBand: true,
        fallbackIcon: Icons.computer_rounded,
        width: width,
        onTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => const PcTestPage())),
      ),
      LumaHeroTile(
        title: t.aiTestCathedralTitle,
        subtitle: newOpenScreen,
        imageFile: _tileArt(repo, 'cathedral'),
        artworkAboveBand: true,
        fallbackIcon: Icons.church_rounded,
        width: width,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const CathedralTestPage()),
        ),
      ),
      LumaHeroTile(
        title: t.aiTestKeyboardTitle,
        subtitle: newOpenScreen,
        imageFile: _tileArt(repo, 'keyboard'),
        artworkAboveBand: true,
        fallbackIcon: Icons.keyboard_rounded,
        width: width,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const KeyboardTestPage()),
        ),
      ),
      LumaHeroTile(
        title: t.aiTestServerRackTitle,
        subtitle: newOpenScreen,
        imageFile: _tileArt(repo, 'server_rack'),
        artworkAboveBand: true,
        fallbackIcon: Icons.dns_rounded,
        width: width,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const ServerRackTestPage()),
        ),
      ),
      LumaHeroTile(
        title: t.aiTestCruiseShipTitle,
        subtitle: newOpenScreen,
        imageFile: _tileArt(repo, 'cruise_ship'),
        artworkAboveBand: true,
        fallbackIcon: Icons.directions_boat_rounded,
        width: width,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const CruiseShipTestPage()),
        ),
      ),
      for (final test in sceneTestsOf(t))
        if (!test.scored)
          LumaHeroTile(
            title: test.title,
            subtitle: newOpenScreen,
            imageFile: _tileArt(
              repo,
              test.kind,
              anyEntry: test.document != null,
            ),
            artworkAboveBand: true,
            fallbackIcon: test.icon,
            width: width,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => SceneTestPage(test: test),
              ),
            ),
          ),
    ];
  }
}
