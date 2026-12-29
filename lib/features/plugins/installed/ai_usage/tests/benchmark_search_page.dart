import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import 'ai_benchmark.dart';
import 'ai_benchmark_repository.dart';
import 'ai_benchmark_scope.dart';
import 'cathedral_test_page.dart';
import 'cruise_ship_test_page.dart';
import 'decider_results.dart';
import 'decider_test_page.dart';
import 'engine_test_page.dart';
import 'keyboard_test_page.dart';
import 'model_search_field.dart';
import 'pagoda_test_page.dart';
import 'pc_test_page.dart';
import 'scene_test_page.dart';
import 'server_rack_test_page.dart';
import 'tts_test_page.dart';
import 'wiki_search_test_page.dart';

/// One model's entry in one test, as the search lists it.
@immutable
class BenchmarkSearchHit {
  const BenchmarkSearchHit({
    required this.model,
    required this.test,
    required this.open,
    this.vendor = '',
    this.scaleDown = false,
  });

  final String model;
  final String test;
  final String vendor;
  final bool scaleDown;
  final WidgetBuilder open;
}

/// The hits whose model or test name holds every word of [query], by model
/// and then test.
List<BenchmarkSearchHit> searchBenchmarkHits(
  List<BenchmarkSearchHit> hits,
  String query,
) {
  final words = query.toLowerCase().split(RegExp(r'\s+'))
    ..removeWhere((word) => word.isEmpty);
  return [
    for (final hit in hits)
      if (words.every('${hit.model} ${hit.test}'.toLowerCase().contains)) hit,
  ]..sort((a, b) {
    final byModel = a.model.toLowerCase().compareTo(b.model.toLowerCase());
    return byModel != 0 ? byModel : a.test.compareTo(b.test);
  });
}

List<BenchmarkSearchHit> _allHits(L t, AiBenchmarkRepository repo) {
  final hits = <BenchmarkSearchHit>[];

  void add(
    String test,
    String kind,
    Widget Function(String id) page, [
    List<AiBenchmark> bundled = const [],
  ]) {
    final server = repo.benchmarksOfKind(kind);
    final serverIds = {for (final b in server) b.id};
    for (final b in [
      ...server,
      for (final b in bundled)
        if (!serverIds.contains(b.id)) b,
    ]) {
      hits.add(
        BenchmarkSearchHit(
          model: b.model,
          test: test,
          vendor: b.vendor,
          scaleDown: b.usesScaleDown,
          open: (_) => page(b.id),
        ),
      );
    }
  }

  add(
    t.aiTestPagodaTitle,
    'pagoda',
    (id) => PagodaTestPage(openId: id),
    bundledPagodaBenchmarks(t),
  );
  add(
    t.aiTestEngineTitle,
    'engine',
    (id) => EngineTestPage(openId: id),
    bundledEngineArenaBenchmarks({
      for (final b in repo.benchmarksOfKind('engine')) b.id,
    }),
  );
  add(t.aiTestPcTitle, 'pc', (id) => PcTestPage(openId: id), [
    bundledPcBenchmark(t),
  ]);
  add(
    t.aiTestCathedralTitle,
    'cathedral',
    (id) => CathedralTestPage(openId: id),
  );
  add(t.aiTestKeyboardTitle, 'keyboard', (id) => KeyboardTestPage(openId: id));
  add(
    t.aiTestServerRackTitle,
    'server_rack',
    (id) => ServerRackTestPage(openId: id),
    bundledServerRackBenchmarks(t),
  );
  add(
    t.aiTestCruiseShipTitle,
    'cruise_ship',
    (id) => CruiseShipTestPage(openId: id),
    bundledCruiseShips(t),
  );
  for (final test in sceneTestsOf(t)) {
    Widget page(String id) => SceneTestPage(test: test, openId: id);
    add(test.title, test.kind, page);
    final scaleDownKind = test.scaleDownKind;
    if (scaleDownKind != null) {
      add('${test.title} · ${t.aiTestToolsScaleDown}', scaleDownKind, page);
    }
  }

  for (final deciderTest in DeciderTest.values) {
    for (final entry in repo.decider(deciderTest)?.entries ?? const []) {
      hits.add(
        BenchmarkSearchHit(
          model: entry.shortName,
          vendor: entry.vendor,
          test: switch (deciderTest) {
            DeciderTest.moderation => t.aiTestDeciderTitle,
            DeciderTest.support => t.aiTestDeciderSupportTitle,
          },
          open: (_) => DeciderTestPage(test: deciderTest),
        ),
      );
    }
  }
  for (final entry in repo.tts?.entries ?? const []) {
    hits.add(
      BenchmarkSearchHit(
        model: entry.shortName,
        vendor: entry.vendor,
        test: t.aiTestTtsTitle,
        open: (_) => const TtsTestPage(),
      ),
    );
  }
  if (repo.wikiSearch?['models'] case final List models) {
    for (final entry in models) {
      if (entry case {'model': final String model}) {
        hits.add(
          BenchmarkSearchHit(
            model: model,
            test: 'Wiki search test',
            open: (_) => const WikiSearchTestPage(),
          ),
        );
      }
    }
  }
  return hits;
}

/// Finds a model's entries across every test and opens the picked one.
class BenchmarkSearchPage extends StatefulWidget {
  const BenchmarkSearchPage({super.key});

  @override
  State<BenchmarkSearchPage> createState() => _BenchmarkSearchPageState();
}

class _BenchmarkSearchPageState extends State<BenchmarkSearchPage> {
  final _controller = TextEditingController();
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final repo = AiBenchmarkScope.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      repo.load();
      for (final test in DeciderTest.values) {
        repo.loadDecider(test);
      }
      repo.loadTts();
      repo.loadWikiSearch();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final repo = AiBenchmarkScope.of(context);
    return Scaffold(
      backgroundColor: luma.background,
      appBar: AppBar(
        backgroundColor: luma.background,
        elevation: 0,
        title: Text(t.aiTestsSearchTitle),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
            child: ModelSearchField(
              controller: _controller,
              hintText: t.aiTestsSearchHint,
              autofocus: true,
              onChanged: (_) => setState(() {}),
            ),
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: repo,
              builder: (context, _) => _results(context, repo),
            ),
          ),
        ],
      ),
    );
  }

  Widget _results(BuildContext context, AiBenchmarkRepository repo) {
    final t = L.of(context);
    final query = _controller.text.trim();
    final hits = searchBenchmarkHits(_allHits(t, repo), query);
    if (hits.isEmpty) {
      if (repo.loading) {
        return const Center(child: CircularProgressIndicator());
      }
      return SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: LumaEmptyState(
          icon: Icons.search_off_rounded,
          title: t.aiTestNoMatch(query),
          subtitle: repo.canRefresh
              ? t.aiTestTrySearchShorter
              : t.aiTestScenesDownloadNoAccount,
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      itemCount: hits.length,
      itemBuilder: (context, index) {
        final hit = hits[index];
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: ModelButton(
            key: ValueKey('${hit.test}/${hit.model}/$index'),
            model: hit.model,
            vendor: hit.vendor,
            scaleDown: hit.scaleDown,
            description: hit.test,
            isSelected: false,
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute<void>(builder: hit.open)),
          ),
        );
      },
    );
  }
}
