import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';

import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import 'ai_benchmark_repository.dart';
import 'ai_benchmark_scope.dart';
import 'arena/arena_source.dart';
import 'arena/arena_votes.dart';
import 'cathedral_test_page.dart';
import 'cruise_ship_test_page.dart';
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

  /// Drawn once per visit to the tab, so the three tiles show a different
  /// scene's artwork each time the section is opened rather than the same
  /// frozen picture forever. Held in state — re-rolling it on every build
  /// would reshuffle the board on hover.
  final int _seed = Random().nextInt(1 << 32);

  /// Tiles per row on a wide window. Narrower windows drop columns rather
  /// than shrinking a tile below [_minTileWidth], where its label stops
  /// fitting the purple band.
  static const int _columns = 5;
  static const double _minTileWidth = 200;
  static const double _gap = 18;

  /// Tile artwork only ever comes from a test's best-voted scenes.
  static const int _artPool = 15;

  /// The scene each tile shows this visit, once picked. Never re-picked, so
  /// fresh votes or a preview landing mid-visit don't swap the picture.
  final Map<String, String> _picks = {};

  /// True once this visit's vote fetch finished, successfully or not.
  bool _votesSettled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final repo = AiBenchmarkScope.of(context);
    repo.load();
    _loadTopVoted(repo, _tileKinds(L.of(context)));
  }

  static List<String> _tileKinds(L t) => [
    'pagoda',
    'engine',
    'pc',
    'cathedral',
    'keyboard',
    'server_rack',
    'cruise_ship',
    for (final test in sceneTestsOf(t)) test.kind,
  ];

  /// Ranks each test's arena votes and keeps its top [_artPool] for the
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
    await Future.wait([
      for (final kind in kinds)
        () async {
          try {
            final board = await source.load(kind);
            fresh[kind] = arenaTopIds(
              repo.benchmarksOfKind(kind).map((b) => b.id),
              board.all,
              hidden: board.hidden,
              count: _artPool,
            );
          } catch (_) {
            // That test keeps its last known ranking.
          }
        }(),
    ]);
    await repo.saveTopVoted(fresh);
    if (mounted) setState(() => _votesSettled = true);
  }

  /// Artwork for a test's tile: a preview of one of that test's top
  /// [_artPool] scenes by arena votes, picked at random for this visit,
  /// falling back to the test's generic artwork while the ranking or the
  /// previews are still on their way (and to the gradient stand-in when there
  /// is nothing cached at all). A test nobody has voted on yet draws from its
  /// whole roster.
  ///
  /// The pick is taken over the roster rather than only the previews already
  /// on disk, so a preview arriving mid-visit never swaps the picture out
  /// from under the user.
  File? _tileArt(AiBenchmarkRepository repo, String kind) {
    final fallback = repo.fallbackFile(kind);
    var id = _picks[kind];
    if (id == null) {
      final withPreview = [
        for (final b in repo.benchmarksOfKind(kind))
          if (b.hasPreview) b.id,
      ];
      if (withPreview.isEmpty) return fallback;
      final top = repo.topVoted(kind);
      if (top == null && !_votesSettled) return fallback;
      final pool = top == null || top.isEmpty
          ? withPreview
          : [
              for (final t in top)
                if (withPreview.contains(t)) t,
            ];
      if (pool.isEmpty) return fallback;
      id = pool[(_seed ^ kind.hashCode).abs() % pool.length];
      _picks[kind] = id;
    }
    return repo.previewFile(id) ?? fallback;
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

  /// Tests whose result is a graph rather than a model: one full-width
  /// banner each, below every model tile.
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
        title: t.aiTestDeciderTitle,
        subtitle: newOpenScreen,
        fallbackIcon: Icons.gavel_rounded,
        width: width,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const DeciderTestPage()),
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
        LumaHeroTile(
          title: test.title,
          subtitle: newOpenScreen,
          imageFile: _tileArt(repo, test.kind),
          artworkAboveBand: true,
          fallbackIcon: test.icon,
          width: width,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => SceneTestPage(test: test)),
          ),
        ),
    ];
  }
}
