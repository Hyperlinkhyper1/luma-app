import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/app/widgets.dart';
import 'package:luma/features/plugins/installed/ai_usage/leaderboard/ai_catalog_repository.dart';
import 'package:luma/features/plugins/installed/ai_usage/leaderboard/ai_catalog_scope.dart';
import 'package:luma/features/plugins/installed/ai_usage/leaderboard/ai_leaderboard_graph.dart';
import 'package:luma/features/plugins/installed/ai_usage/leaderboard/ai_leaderboard_insights.dart';
import 'package:luma/features/plugins/installed/ai_usage/leaderboard/ai_leaderboard_metric.dart';
import 'package:luma/features/plugins/installed/ai_usage/leaderboard/ai_leaderboard_tab.dart';
import 'package:luma/features/plugins/installed/ai_usage/leaderboard/ai_model.dart';
import 'package:luma/features/plugins/installed/ai_usage/leaderboard/ai_model_detail_page.dart';
import 'package:luma/features/plugins/installed/ai_usage/open_source/open_source_tab.dart';
import 'package:luma/theme/luma_theme.dart';
import 'package:luma/theme/theme_style.dart';
import 'package:luma/l10n/app_localizations.dart';

const _catalog = AiCatalog(
  models: [
    AiModel(
      id: 'anthropic/claude-opus-5',
      slug: 'claude-opus-5',
      name: 'Claude Opus 5',
      vendor: 'anthropic',
      vendorName: 'Anthropic',
      llmStatsIndex: 63.1,
      reasoningIndex: 71.4,
      codingIndex: 78.0,
      agentIndex: 59.2,
      codeArena: 1344,
      contextTokens: 1000000,
      inputPricePerM: 5,
      outputPricePerM: 25,
    ),
    AiModel(
      id: 'moonshotai/kimi-k3',
      slug: 'kimi-k3',
      name: 'Kimi K3',
      vendor: 'moonshotai',
      vendorName: 'Moonshot AI',
      llmStatsIndex: 59.7,
      codingIndex: 76.2,
      contextTokens: 1048576,
      inputPricePerM: 3,
      outputPricePerM: 15,
      openWeights: true,
      licenseName: 'Custom licence',
      parametersB: 1026,
    ),
    AiModel(
      id: 'qwen/qwen3-8b',
      slug: 'qwen3-8b',
      name: 'Qwen3 8B',
      vendor: 'qwen',
      vendorName: 'Qwen',
      contextTokens: 128000,
      openWeights: true,
      licenseName: 'Apache 2.0',
      parametersB: 8,
    ),
  ],
  news: [],
  refreshedAt: null,
);

Widget _wrap(Widget child, {AiCatalog catalog = _catalog}) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: L.localizationsDelegates,
  supportedLocales: L.supportedLocales,
  theme: LumaTheme.from(Brightness.dark, null, LumaThemeStyle.standard),
  home: Scaffold(
    body: AiCatalogScope(
      repository: AiCatalogRepository.withCatalog(catalog),
      child: child,
    ),
  ),
);

/// The plugin renders in a desktop pane; the default 800x600 test window is
/// narrower than any real one, so the wide table would sit half off-screen and
/// taps on its right-hand headers would miss.
void _desktopSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1400, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  group('leaderboard table', () {
    testWidgets('renders a row per model, best rating first', (tester) async {
      _desktopSurface(tester);
      await tester.pumpWidget(_wrap(const AiLeaderboardTab()));
      await tester.pumpAndSettle();

      expect(find.text('Claude Opus 5'), findsOneWidget);
      expect(find.text('Kimi K3'), findsOneWidget);
      expect(find.text('Qwen3 8B'), findsOneWidget);
      expect(find.text('3 models'), findsOneWidget);

      // One rating column (the overall intelligence index) and the arena
      // column. Reasoning, coding and agent scores have no column of their
      // own — they stay on the model detail page, not this table.
      expect(find.text('63.1'), findsOneWidget);
      expect(find.text('78.0'), findsNothing);
      expect(find.text('59.2'), findsNothing);
      expect(find.text('1344'), findsOneWidget);
      // The Params column, using the open-weight models' parameter counts.
      expect(find.text('1.0T'), findsOneWidget);
      expect(find.text('8.0B'), findsOneWidget);
    });

    testWidgets('shows the average price and the context window', (
      tester,
    ) async {
      _desktopSurface(tester);
      await tester.pumpWidget(_wrap(const AiLeaderboardTab()));
      await tester.pumpAndSettle();

      // (5 + 25) / 2
      expect(find.text(r'$15.00'), findsOneWidget);
      expect(find.text('1.0M'), findsOneWidget);
      expect(find.text('128K'), findsOneWidget);
    });

    testWidgets('an unrated model shows a dash, not a zero', (tester) async {
      _desktopSurface(tester);
      await tester.pumpWidget(_wrap(const AiLeaderboardTab()));
      await tester.pumpAndSettle();

      // Qwen3 8B has no ratings and no price: four rating cells plus price.
      expect(find.text('–'), findsWidgets);
      expect(find.text('0.0'), findsNothing);
    });

    testWidgets('the open-weights filter narrows the table', (tester) async {
      _desktopSurface(tester);
      await tester.pumpWidget(_wrap(const AiLeaderboardTab()));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open weights'));
      await tester.pumpAndSettle();

      expect(find.text('Claude Opus 5'), findsNothing);
      expect(find.text('Kimi K3'), findsOneWidget);
      expect(find.text('2 of 3 models'), findsOneWidget);
    });

    testWidgets('searching filters down to one model', (tester) async {
      _desktopSurface(tester);
      await tester.pumpWidget(_wrap(const AiLeaderboardTab()));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'kimi');
      await tester.pumpAndSettle();

      expect(find.text('Kimi K3'), findsOneWidget);
      expect(find.text('Claude Opus 5'), findsNothing);
    });

    testWidgets('clicking a column header re-sorts, and again reverses it', (
      tester,
    ) async {
      _desktopSurface(tester);
      await tester.pumpWidget(_wrap(const AiLeaderboardTab()));
      await tester.pumpAndSettle();

      Offset firstRowCentre() => tester.getCenter(find.text('Claude Opus 5'));
      final topBefore = firstRowCentre().dy;

      // Price ascending puts the cheapest first, so Opus (the dearest of the
      // two priced models) drops below Kimi.
      await tester.tap(find.text(r'PRICE $/M'));
      await tester.pumpAndSettle();
      expect(firstRowCentre().dy, greaterThan(topBefore));

      await tester.tap(find.text(r'PRICE $/M'));
      await tester.pumpAndSettle();
      expect(firstRowCentre().dy, topBefore);
    });

    testWidgets('renders at a narrow window without overflowing', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(900, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_wrap(const AiLeaderboardTab()));
      await tester.pumpAndSettle();

      // The table scrolls sideways inside its own box rather than painting
      // past the edge of the page.
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'a wide pane fills with extra column width instead of leaving it blank',
      (tester) async {
        tester.view.physicalSize = const Size(2000, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(_wrap(const AiLeaderboardTab()));
        await tester.pumpAndSettle();

        SizedBox headerBoxFor(String label) => tester.widget<SizedBox>(
          find
              .ancestor(of: find.text(label), matching: find.byType(SizedBox))
              .first,
        );

        // The model column grows a little on a wide pane so long names still
        // have room, but it's capped well short of swallowing the window.
        final modelBox = headerBoxFor('MODEL');
        expect(modelBox.width, greaterThan(220));
        expect(modelBox.width, lessThan(400));

        // The rest of the extra space goes to the data columns instead, so
        // they read comfortably rather than staying pinned at their minimum.
        final priceBox = headerBoxFor(r'PRICE $/M');
        expect(priceBox.width, greaterThan(150));
      },
    );
  });

  testWidgets('plots only efficient models on the cost–performance frontier', (
    tester,
  ) async {
    _desktopSurface(tester);
    final catalog = AiCatalog(
      models: [
        ..._catalog.models,
        const AiModel(
          id: 'openai/dominated',
          slug: 'dominated',
          name: 'Dominated',
          vendor: 'openai',
          vendorName: 'OpenAI',
          llmStatsIndex: 50,
          inputPricePerM: 10,
          outputPricePerM: 30,
        ),
      ],
      news: [],
      refreshedAt: null,
    );
    await tester.pumpWidget(
      _wrap(const AiLeaderboardGraphView(), catalog: catalog),
    );
    await tester.pumpAndSettle();

    ScatterChart scatter() => tester.widget(find.byType(ScatterChart));
    List<FlSpot> frontier() => tester
        .widget<LineChart>(find.byType(LineChart))
        .data
        .lineBarsData
        .single
        .spots;

    expect(find.text('Cost–performance frontier'), findsOneWidget);
    expect(scatter().data.scatterSpots, hasLength(3));
    final [expensive, cheap, _] = scatter().data.scatterSpots;
    expect(frontier(), [
      FlSpot(cheap.x, cheap.y),
      FlSpot(expensive.x, cheap.y),
      FlSpot(expensive.x, expensive.y),
    ]);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(frontier().first.x, scatter().data.scatterSpots[1].x);
    expect(frontier().first.x, greaterThan(cheap.x));

    final dropdowns = find.byType(DropdownButton<AiMetric>);
    await tester.tap(dropdowns.last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Input Price').last);
    await tester.pumpAndSettle();
    expect(find.byType(LineChart), findsNothing);

    await tester.tap(dropdowns.first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Intelligence Index').last);
    await tester.pumpAndSettle();
    expect(frontier(), [
      const FlSpot(59.7, 3),
      const FlSpot(59.7, 5),
      const FlSpot(63.1, 5),
    ]);
  });

  testWidgets('the graph fits a phone width with its controls below', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_wrap(const AiLeaderboardGraphView()));
    await tester.pumpAndSettle();

    expect(find.text('Cost–performance frontier'), findsOneWidget);
    final scatter = tester.getRect(find.byType(ScatterChart));
    final controls = tester.getRect(
      find.byType(DropdownButton<AiMetric>).first,
    );
    expect(scatter.width, greaterThan(250));
    expect(controls.top, greaterThan(scatter.bottom));
    expect(tester.takeException(), isNull);
  });

  group('open source calculator', () {
    testWidgets('sizes the selected model and judges each device', (
      tester,
    ) async {
      _desktopSurface(tester);
      await tester.pumpWidget(_wrap(const OpenSourceTab()));
      await tester.pumpAndSettle();

      // Largest open-weight model is selected by default.
      expect(find.textContaining('Kimi K3'), findsWidgets);
      expect(find.text('GB of memory'), findsOneWidget);
      expect(find.text('Weights '), findsOneWidget);
      expect(find.text('Context cache '), findsOneWidget);

      // A 1026B model at Q4 needs ~616 GB — nothing on the list runs it, so
      // the card says how many 80 GB GPUs it takes instead of a smallest fit,
      // and the identical "won't run" rows stay folded until asked for.
      expect(find.text('Runs well'), findsNothing);
      expect(find.textContaining('80 GB GPUs'), findsOneWidget);
      expect(find.textContaining('Smallest fit'), findsNothing);
      expect(find.text('Won’t run'), findsNothing);
      expect(find.text('17 devices won’t run it'), findsOneWidget);

      await tester.tap(find.text('Show'));
      await tester.pumpAndSettle();
      expect(find.text('Won’t run'), findsNWidgets(17));
      expect(tester.takeException(), isNull);
    });

    testWidgets('lays out on a phone without overflowing', (tester) async {
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(_wrap(const OpenSourceTab()));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Show'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('a typed-in card gets its own verdict', (tester) async {
      _desktopSurface(tester);
      await tester.pumpWidget(_wrap(const OpenSourceTab()));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(DropdownButton<AiModel>));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Qwen3 8B').last);
      await tester.pumpAndSettle();

      expect(find.textContaining('Smallest fit'), findsOneWidget);

      // 8B at Q4 with 8K context is ~7 GB: a 6 GB card spills, 12 runs well.
      await tester.enterText(find.byType(TextField), '6');
      await tester.pumpAndSettle();
      expect(find.text('Spills to RAM'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a small model runs comfortably on ordinary hardware', (
      tester,
    ) async {
      _desktopSurface(tester);
      await tester.pumpWidget(_wrap(const OpenSourceTab()));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(DropdownButton<AiModel>));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Qwen3 8B').last);
      await tester.pumpAndSettle();

      // 8B at Q4_K_M is ~4.8 GB of weights: comfortable on a 12 GB card.
      expect(find.text('Runs well'), findsWidgets);
    });

    testWidgets('closed-weight models are not offered', (tester) async {
      _desktopSurface(tester);
      await tester.pumpWidget(_wrap(const OpenSourceTab()));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(DropdownButton<AiModel>));
      await tester.pumpAndSettle();

      // Claude has no downloadable weights, so it can't be sized.
      expect(find.textContaining('Claude Opus 5'), findsNothing);
    });
  });

  group('model detail page', () {
    testWidgets(
      'the effort graph draws from intelligence alone when no tier has a '
      'token count',
      (tester) async {
        // Artificial Analysis doesn't publish a token count for every model it
        // rates — the graph is the point here, not the token side-note, so it
        // has to draw without that second dimension rather than staying blank.
        const catalog = AiCatalog(
          models: [
            AiModel(
              id: 'anthropic/claude-opus-5',
              slug: 'claude-opus-5',
              name: 'Claude Opus 5',
              vendor: 'anthropic',
              vendorName: 'Anthropic',
              supportedEfforts: ['low', 'high', 'max'],
              effortProfiles: [
                AiEffortProfile(effort: 'low', intelligenceIndex: 50),
                AiEffortProfile(effort: 'high', intelligenceIndex: 60),
                AiEffortProfile(effort: 'max', intelligenceIndex: 65),
              ],
            ),
          ],
          news: [],
          refreshedAt: null,
        );

        await tester.pumpWidget(
          _wrap(
            const AiModelDetailPage(modelId: 'anthropic/claude-opus-5'),
            catalog: catalog,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('EFFORT VS TOKENS USED'), findsOneWidget);
        // fl_chart's axis builder runs more than once per label during layout,
        // so these are findsWidgets rather than findsOneWidget.
        expect(find.text('Low'), findsWidgets);
        expect(find.text('High'), findsWidgets);
        expect(find.text('Max'), findsWidgets);
        // No tier carries a token count in this fixture, so the token-count
        // row underneath the chart (formatted like "Low: 400 tok") has
        // nothing to show — the section's fixed subtitle also mentions
        // "tokens" in prose, so this matches the specific "<number> tok"
        // shape rather than the word.
        expect(
          find.byWidgetPredicate(
            (w) => w is Text && RegExp(r'[\d,]+ tok$').hasMatch(w.data ?? ''),
          ),
          findsNothing,
        );
      },
    );

    testWidgets('shows token counts under the chart when they are known', (
      tester,
    ) async {
      const catalog = AiCatalog(
        models: [
          AiModel(
            id: 'anthropic/claude-opus-5',
            slug: 'claude-opus-5',
            name: 'Claude Opus 5',
            vendor: 'anthropic',
            vendorName: 'Anthropic',
            supportedEfforts: ['low', 'high'],
            effortProfiles: [
              AiEffortProfile(
                effort: 'low',
                intelligenceIndex: 50,
                medianOutputTokens: 400,
              ),
              AiEffortProfile(
                effort: 'high',
                intelligenceIndex: 60,
                medianOutputTokens: 1200,
              ),
            ],
          ),
        ],
        news: [],
        refreshedAt: null,
      );

      await tester.pumpWidget(
        _wrap(
          const AiModelDetailPage(modelId: 'anthropic/claude-opus-5'),
          catalog: catalog,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('400 tok'), findsOneWidget);
      expect(find.textContaining('1,200 tok'), findsOneWidget);
    });
  });

  group('insights news cards', () {
    testWidgets('all news cards keep the exact same size regardless of copy', (
      tester,
    ) async {
      _desktopSurface(tester);
      final now = DateTime.now();
      final catalog = AiCatalog(
        models: _catalog.models,
        news: [
          AiNewsItem(
            id: 'short-no-summary',
            title: 'Short headline',
            url: 'https://example.com/1',
            source: 'Google AI',
            publishedAt: now.subtract(const Duration(days: 1)),
          ),
          AiNewsItem(
            id: 'one-line-summary',
            title: 'The latest AI news we announced in December 2026',
            url: 'https://example.com/2',
            source: 'Google AI',
            publishedAt: now.subtract(const Duration(days: 1)),
            summary: 'Here are the latest updates.',
          ),
          AiNewsItem(
            id: 'long-title-and-summary',
            title:
                'A much longer announcement headline that wraps onto two full lines inside the card body',
            url: 'https://example.com/3',
            source: 'OpenAI',
            publishedAt: now.subtract(const Duration(days: 2)),
            summary:
                'A month-by-month timeline of 60 of our top AI launches in 2026, including multiple frontier models, tools, and much more detail.',
          ),
        ],
        refreshedAt: now,
      );

      await tester.pumpWidget(
        _wrap(const AiLeaderboardInsightsView(), catalog: catalog),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Short headline'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      Size cardSizeFor(String title) => tester.getSize(
        find.ancestor(of: find.text(title), matching: find.byType(LumaCard)),
      );

      final first = cardSizeFor('Short headline');
      final second = cardSizeFor(
        'The latest AI news we announced in December 2026',
      );
      final third = cardSizeFor(
        'A much longer announcement headline that wraps onto two full lines inside the card body',
      );
      expect(second, first);
      expect(third, first);
    });
  });
}
