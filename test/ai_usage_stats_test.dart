import 'package:flutter_test/flutter_test.dart';

import 'package:luma/features/plugins/installed/ai_usage/ai_usage_pricing.dart';
import 'package:luma/features/plugins/installed/ai_usage/ai_usage_source.dart';
import 'package:luma/features/plugins/installed/ai_usage/ai_usage_stats.dart';
import 'package:luma/features/plugins/installed/ai_usage/data/ai_usage_database.dart';
import 'package:luma/l10n/current_l.dart';

AiUsageTurn _turn({
  int id = 0,
  String sessionId = 's1',
  required DateTime timestamp,
  String model = 'claude-sonnet-4-6',
  AiUsageSource source = AiUsageSource.claudeCode,
  int inputTokens = 100,
  int outputTokens = 200,
  int cacheReadTokens = 0,
  int cacheCreationTokens = 0,
  String? project,
  AiEffort? effort,
  double? reportedCost,
  String? servingProvider,
}) =>
    AiUsageTurn(
      id: id,
      sessionId: sessionId,
      timestamp: timestamp.toUtc(),
      model: model,
      source: source,
      inputTokens: inputTokens,
      outputTokens: outputTokens,
      cacheReadTokens: cacheReadTokens,
      cacheCreationTokens: cacheCreationTokens,
      messageId: null,
      project: project,
      effort: effort,
      reportedCost: reportedCost,
      servingProvider: servingProvider,
    );

void main() {
  test('company chart pools everything at or below 5% into other', () {
    CompanyUsageTotal total(String company, int tokens) => CompanyUsageTotal(
      company: company,
      turnCount: 1,
      modelCount: 1,
      inputTokens: tokens,
      outputTokens: 0,
      cacheReadTokens: 0,
      cacheCreationTokens: 0,
      cost: 0,
      billable: true,
      estimated: false,
    );
    final split = splitMajorCompanies([
      total('Xiaomi', 780),
      total('Other', 100),
      total('Meta', 51),
      total('Google', 50),
      total('OpenAI', 19),
    ], otherNames: {'Other'});
    expect(split.major.map((c) => c.company), ['Xiaomi', 'Meta']);
    expect(split.otherTokens, 169);
    expect(splitMajorCompanies([]).otherTokens, 0);
  });

  group('resolveAiUsageRange', () {
    final now = DateTime(2026, 3, 15, 14, 30);

    test('today starts at local midnight', () {
      final (start, end) = resolveAiUsageRange(AiUsageRangePreset.today, now);
      expect(start, DateTime(2026, 3, 15));
      expect(end, now);
    });

    test('last7Days starts 7 days before now', () {
      final (start, end) = resolveAiUsageRange(AiUsageRangePreset.last7Days, now);
      expect(start, now.subtract(const Duration(days: 7)));
      expect(end, now);
    });

    test('last30Days starts 30 days before now', () {
      final (start, end) = resolveAiUsageRange(AiUsageRangePreset.last30Days, now);
      expect(start, now.subtract(const Duration(days: 30)));
      expect(end, now);
    });

    test('all has no lower bound', () {
      final (start, end) = resolveAiUsageRange(AiUsageRangePreset.all, now);
      expect(start, isNull);
      expect(end, now);
    });
  });

  group('Anthropic pricing (via dispatcher)', () {
    test('recognizes every Anthropic model family', () {
      for (final family in ['fable', 'mythos', 'opus', 'sonnet', 'haiku']) {
        expect(isBillableModel(AiUsageSource.claudeCode, 'claude-$family-4-6'), isTrue,
            reason: family);
      }
    });

    test('rejects unrecognized model names', () {
      expect(isBillableModel(AiUsageSource.claudeCode, 'gpt-4o-mini'), isFalse);
      expect(isBillableModel(AiUsageSource.claudeCode, null), isFalse);
    });

    test('exact match wins over prefix/fallback', () {
      final rates = pricingFor(AiUsageSource.claudeCode, 'claude-haiku-4-5');
      expect(rates!.input, 1.00);
      expect(rates.output, 5.00);
    });

    test('dated suffix falls back to prefix match', () {
      final rates = pricingFor(AiUsageSource.claudeCode, 'claude-opus-4-8-20260315');
      expect(rates, isNotNull);
      expect(rates!.input, kAnthropicPricing['claude-opus-4-8']!.input);
    });

    test('unrecognized model has no pricing', () {
      expect(pricingFor(AiUsageSource.claudeCode, 'gpt-4o-mini'), isNull);
    });
  });

  group('OpenAI pricing (via dispatcher)', () {
    test('recognizes gpt- models, rejects everything else', () {
      expect(isBillableModel(AiUsageSource.codexCli, 'gpt-5.5'), isTrue);
      expect(isBillableModel(AiUsageSource.codexCli, 'claude-sonnet-4-6'), isFalse,
          reason: "a cross-source substring shouldn't leak");
      expect(isBillableModel(AiUsageSource.codexCli, null), isFalse);
    });

    test('exact match rates for confirmed real model strings', () {
      final gpt55 = pricingFor(AiUsageSource.codexCli, 'gpt-5.5');
      expect(gpt55!.input, 5.00);
      expect(gpt55.output, 30.00);

      final mini = pricingFor(AiUsageSource.codexCli, 'gpt-5.4-mini');
      expect(mini!.input, 0.75);
      expect(mini.output, 4.50);
    });

    test('a more specific suffix is never shadowed by a shorter prefix', () {
      // Regression test: 'gpt-5.4-mini-...'.startsWith('gpt-5.4') is also
      // true, so a naive first-match-wins prefix scan could resolve this to
      // the (wrong, more expensive) base gpt-5.4 rate instead of mini's.
      final rates = pricingFor(AiUsageSource.codexCli, 'gpt-5.4-mini-2026-08-01');
      expect(rates!.input, kOpenAiPricing['gpt-5.4-mini']!.input);
      expect(rates.input, isNot(kOpenAiPricing['gpt-5.4']!.input));
    });

    test('unlisted suffix of a known generation falls back to that generation\'s rate', () {
      final rates = pricingFor(AiUsageSource.codexCli, 'gpt-5.6-mini');
      expect(rates, isNotNull);
      expect(rates!.input, kOpenAiPricing['gpt-5.6']!.input);
    });

    test('unrecognized model has no pricing', () {
      expect(pricingFor(AiUsageSource.codexCli, 'gemini-2.0'), isNull);
    });
  });

  group('Antigravity pricing (via dispatcher)', () {
    test('a recognized Gemini model prices at its rate, suffix and all', () {
      final rates = pricingFor(AiUsageSource.antigravity, 'Gemini 3.1 Pro (High)');
      expect(rates, isNotNull);
      expect(rates!.input, kGeminiPricing['Gemini 3.1 Pro']!.input);
      expect(isBillableModel(AiUsageSource.antigravity, 'Gemini 3.1 Pro (High)'), isTrue);
    });

    test('the reasoning-effort suffix does not change which rate is picked', () {
      final withSuffix = pricingFor(AiUsageSource.antigravity, 'Gemini 3.5 Flash (Medium)');
      final withoutSuffix = pricingFor(AiUsageSource.antigravity, 'Gemini 3.5 Flash');
      expect(withSuffix!.input, withoutSuffix!.input);
    });

    test('Flash-Lite is never shadowed by the shorter Flash prefix', () {
      final rates = pricingFor(AiUsageSource.antigravity, 'Gemini 3.5 Flash-Lite (Low)');
      expect(rates!.input, kGeminiPricing['Gemini 3.5 Flash-Lite']!.input);
      expect(rates.input, isNot(kGeminiPricing['Gemini 3.5 Flash']!.input));
    });

    test('a recognized Claude model falls back to the Anthropic family rate', () {
      // Antigravity's Claude-named turns never hit the Anthropic table's
      // exact/dated-prefix tiers (those expect slugs like
      // "claude-opus-4-6", not this prose form) — only its family-word
      // fallback, so this always resolves to the newest known Opus rate
      // regardless of which specific version Antigravity's UI names.
      final rates = pricingFor(AiUsageSource.antigravity, 'Claude Opus 4.6 (Thinking)');
      expect(rates, isNotNull);
      expect(rates!.input, kAnthropicPricing['claude-opus-4-8']!.input);
    });

    test('an unrecognized model stays unbillable with no pricing', () {
      for (final model in ['Some Local Model', null]) {
        expect(isBillableModel(AiUsageSource.antigravity, model), isFalse, reason: '$model');
        expect(pricingFor(AiUsageSource.antigravity, model), isNull, reason: '$model');
      }
      expect(costForTurn(AiUsageSource.antigravity, 'Some Local Model', 100, 200, 0, 0), 0);
    });
  });

  group('Muse Ember 1.1 pricing', () {
    test('the paid and free endpoints share one price in every source', () {
      for (final (source, model) in [
        (AiUsageSource.openRouter, 'meta/muse-ember-1.1'),
        (AiUsageSource.openRouter, 'meta/muse-ember-1.1:free'),
        (AiUsageSource.luma, 'openrouter/meta/muse-ember-1.1'),
        (AiUsageSource.luma, 'google/meta/muse-ember-1.1:free'),
        (AiUsageSource.opencode, 'opencode/muse-ember-1.1-free'),
        (AiUsageSource.freebuff, 'meta/muse-ember-1.1'),
        (AiUsageSource.claudeCode, 'meta/muse-ember-1.1:free'),
      ]) {
        expect(isBillableModel(source, model), isTrue, reason: model);
        final rates = pricingFor(source, model)!;
        expect(rates.input, 0.07, reason: model);
        expect(rates.output, 0.35, reason: model);
        expect(rates.cacheRead, 0.002, reason: model);
      }
    });

    test('a free call reported at \$0 shows the list price', () {
      double cost(String model, double? reported) => costForRow(_turn(
            timestamp: DateTime(2026, 12, 16),
            source: AiUsageSource.luma,
            model: model,
            inputTokens: 1000000,
            outputTokens: 1000000,
            cacheReadTokens: 1000000,
            reportedCost: reported,
          ));
      const free = 'openrouter/meta/muse-ember-1.1:free';
      expect(cost(free, 0), closeTo(0.422, 1e-9));
      expect(cost(free, null), closeTo(0.422, 1e-9));
      expect(cost('openrouter/meta/muse-ember-1.1', 0.3), 0.3);
      expect(cost('openrouter/deepseek/deepseek-v4-pro:free', 0), 0);
    });
  });

  test('the free Nemotron 3.5 Super VL shows its list price', () {
    const free = 'nvidia/nemotron-3.5-super-vl:free';
    for (final (source, model) in [
      (AiUsageSource.openRouter, free),
      (AiUsageSource.luma, 'openrouter/$free'),
      (AiUsageSource.opencode, 'openrouter/$free'),
    ]) {
      expect(isBillableModel(source, model), isTrue, reason: model);
      final rates = pricingFor(source, model)!;
      expect(rates.input, 0.06, reason: model);
      expect(rates.output, 0.35, reason: model);
      expect(rates.cacheRead, 0.01, reason: model);
    }
    final reportedFree = _turn(
      timestamp: DateTime(2026, 12, 16),
      source: AiUsageSource.luma,
      model: 'openrouter/$free',
      inputTokens: 1000000,
      outputTokens: 1000000,
      cacheReadTokens: 1000000,
      reportedCost: 0,
    );
    expect(costForRow(reportedFree), closeTo(0.42, 1e-9));
  });

  group('OpenCode Zen pricing (via dispatcher)', () {
    test("a named free model is billable, not treated as actually free", () {
      expect(
        isBillableModel(AiUsageSource.opencode, 'opencode/x-preview-f-free'),
        isTrue,
      );
      expect(
        isBillableModel(
            AiUsageSource.opencode, 'opencode/muse-spark-1.2-contributor-free'),
        isTrue,
      );
    });

    test('prices as if reached through a normal paid API key', () {
      // 1M input + 1M output tokens on x-preview-f-free at the assumed
      // Haiku-tier rate: $1.00 + $5.00.
      final cost = costForTurn(
          AiUsageSource.opencode, 'opencode/x-preview-f-free', 1000000, 1000000, 0, 0);
      expect(cost, closeTo(6.00, 0.0001));
    });

    test('a different named Zen model gets its own distinct rate', () {
      final sparkRates =
          pricingFor(AiUsageSource.opencode, 'opencode/muse-spark-1.2-contributor-free');
      final previewRates = pricingFor(AiUsageSource.opencode, 'opencode/x-preview-f-free');
      expect(sparkRates, isNotNull);
      expect(sparkRates!.input, isNot(previewRates!.input));
    });

    test('an unnamed future Zen model still prices, via the fallback rate', () {
      final rates = pricingFor(AiUsageSource.opencode, 'opencode/some-new-free-model');
      expect(rates, isNotNull);
      expect(rates, kOpencodeZenFallback);
      expect(isBillableModel(AiUsageSource.opencode, 'opencode/some-new-free-model'), isTrue);
    });

    test('a named third-party provider gets its own estimated rate', () {
      expect(isBillableModel(AiUsageSource.opencode, 'openrouter/some-model'), isTrue);
      expect(isBillableModel(AiUsageSource.opencode, 'minimax/MiniMax-M3'), isTrue);
      final rates = pricingFor(AiUsageSource.opencode, 'minimax/MiniMax-M3');
      expect(rates, kOpencodeProviderPricing['minimax']);
    });

    test('a provider this app has never been told about still prices, generically', () {
      expect(
        isBillableModel(AiUsageSource.opencode, 'some-brand-new-provider/model-x'),
        isTrue,
      );
      expect(
        pricingFor(AiUsageSource.opencode, 'some-brand-new-provider/model-x'),
        kOpencodeGenericProviderFallback,
      );
    });

    test('a provider that runs entirely on local hardware prices at a real \$0', () {
      final turn = _turn(
        timestamp: DateTime(2026, 3, 15, 10),
        source: AiUsageSource.opencode,
        model: 'ollama/llama3.3',
        inputTokens: 1000000,
        outputTokens: 1000000,
      );
      expect(isBillableModel(AiUsageSource.opencode, 'ollama/llama3.3'), isTrue);
      expect(costForRow(turn), 0);
      expect(totals([turn]).hasUnbillable, isFalse);
    });

    test('a bare model id with no provider prefix stays unbillable — nothing to price', () {
      expect(isBillableModel(AiUsageSource.opencode, 'bare-model-id'), isFalse);
    });
  });

  group('costForTurn', () {
    test('non-billable model costs nothing', () {
      expect(costForTurn(AiUsageSource.claudeCode, 'gpt-4o-mini', 1000000, 1000000, 0, 0), 0);
    });

    test('billable Anthropic model costs per the rate table', () {
      // 1M input + 1M output tokens on sonnet-4-6: $3.00 + $15.00.
      final cost =
          costForTurn(AiUsageSource.claudeCode, 'claude-sonnet-4-6', 1000000, 1000000, 0, 0);
      expect(cost, closeTo(18.00, 0.0001));
    });

    test('billable OpenAI model costs per the rate table', () {
      // 1M input + 1M output tokens on gpt-5.5: $5.00 + $30.00.
      final cost = costForTurn(AiUsageSource.codexCli, 'gpt-5.5', 1000000, 1000000, 0, 0);
      expect(cost, closeTo(35.00, 0.0001));
    });
  });

  group('aggregateByModel', () {
    test('sums per model and sorts by descending total tokens', () {
      final day = DateTime(2026, 1, 1);
      final turns = [
        _turn(timestamp: day, model: 'claude-haiku-4-5', inputTokens: 10, outputTokens: 10),
        _turn(
            timestamp: day,
            model: 'claude-opus-4-8',
            inputTokens: 1000,
            outputTokens: 1000),
        _turn(timestamp: day, model: 'claude-opus-4-8', inputTokens: 500, outputTokens: 500),
      ];

      final totals = aggregateByModel(turns);
      expect(totals, hasLength(2));
      expect(totals.first.model, 'claude-opus-4-8');
      expect(totals.first.turnCount, 2);
      expect(totals.first.totalTokens, 3000);
      expect(totals.first.billable, isTrue);
    });

    test('totalTokens excludes cache reads even though cost still bills them', () {
      final turns = [
        _turn(
          timestamp: DateTime(2026, 1, 1),
          model: 'claude-sonnet-4-6',
          inputTokens: 100,
          outputTokens: 200,
          cacheReadTokens: 5000000,
        ),
      ];
      final result = aggregateByModel(turns).single;
      expect(result.totalTokens, 300);
      expect(result.cacheReadTokens, 5000000, reason: 'raw field is untouched');
      expect(result.cost, greaterThan(1.0), reason: 'cost calc still includes the cache read');
    });

    test('groups a non-Anthropic model as unbillable', () {
      final turns = [
        _turn(timestamp: DateTime(2026, 1, 1), model: 'gpt-4o-mini'),
      ];
      final totals = aggregateByModel(turns);
      expect(totals.single.billable, isFalse);
      expect(totals.single.cost, 0);
    });

    test('same model string from different sources never merges', () {
      final day = DateTime(2026, 1, 1);
      final turns = [
        _turn(timestamp: day, model: 'claude-sonnet-5', inputTokens: 10),
        _turn(
          timestamp: day,
          model: 'claude-sonnet-5',
          source: AiUsageSource.codexCli,
          inputTokens: 20,
        ),
      ];

      final totals = aggregateByModel(turns);
      expect(totals, hasLength(2), reason: 'identical model name, different source');
      final sources = totals.map((t) => t.source).toSet();
      expect(sources, {AiUsageSource.claudeCode, AiUsageSource.codexCli});
    });
  });

  group('aggregateByDay', () {
    test('buckets turns by local calendar day', () {
      final turns = [
        _turn(timestamp: DateTime(2026, 1, 1, 9), inputTokens: 100, outputTokens: 0),
        _turn(timestamp: DateTime(2026, 1, 1, 23), inputTokens: 50, outputTokens: 0),
        _turn(timestamp: DateTime(2026, 1, 2, 1), inputTokens: 10, outputTokens: 0),
      ];

      final buckets = aggregateByDay(turns);
      expect(buckets, hasLength(2));
      expect(buckets[0].day, DateTime(2026, 1, 1));
      expect(buckets[0].totalTokens, 150);
      expect(buckets[1].day, DateTime(2026, 1, 2));
      expect(buckets[1].totalTokens, 10);
    });

    test('excludes cache reads from the daily total', () {
      final turns = [
        _turn(
          timestamp: DateTime(2026, 1, 1),
          inputTokens: 100,
          outputTokens: 50,
          cacheReadTokens: 500000,
        ),
      ];
      final buckets = aggregateByDay(turns);
      expect(buckets.single.totalTokens, 150,
          reason: 'a huge repeated cache read must not dominate the daily total');
    });

    test('sums each of the four token categories independently per day', () {
      final turns = [
        _turn(
          timestamp: DateTime(2026, 1, 1, 9),
          inputTokens: 10,
          outputTokens: 20,
          cacheReadTokens: 30,
          cacheCreationTokens: 40,
        ),
        _turn(
          timestamp: DateTime(2026, 1, 1, 15),
          inputTokens: 1,
          outputTokens: 2,
          cacheReadTokens: 3,
          cacheCreationTokens: 4,
        ),
      ];
      final bucket = aggregateByDay(turns).single;
      expect(bucket.inputTokens, 11);
      expect(bucket.outputTokens, 22);
      expect(bucket.cacheReadTokens, 33);
      expect(bucket.cacheCreationTokens, 44);
    });
  });

  test('company totals track developers across tools and hosted routes', () {
    final day = DateTime(2026, 12, 9);
    final turns = [
      for (final (source, model) in [
        (AiUsageSource.luma, 'openrouter/meta/muse-ember-1.1:free'),
        (AiUsageSource.opencode, 'openrouter/meta-llama/llama-4-maverick'),
        (AiUsageSource.luma, 'backend/Phi-4-mini-reasoning'),
        (AiUsageSource.luma, 'backend/phi4-mini-instruct'),
        (AiUsageSource.luma, 'backend/gpt-4.1-mini-2025-04-14'),
        (AiUsageSource.codexCli, 'gpt-6.2-sol'),
        (AiUsageSource.luma, 'openrouter/qwen/qwen4-35b-a3b'),
        (AiUsageSource.freebuff, 'qwen/qwen3.8-flash'),
        (AiUsageSource.antigravity, 'Unknown model'),
      ])
        _turn(
          timestamp: day,
          source: source,
          model: model,
          cacheCreationTokens: 50,
          cacheReadTokens: 10000,
        ),
    ];
    final snapshot = AiUsageDashboardSnapshot.fromTurns(turns);
    final byCompany = {
      for (final company in snapshot.companyTotals)
        company.company: company.totalTokens,
    };

    expect(byCompany, {
      'Meta': 700,
      'Microsoft': 700,
      'OpenAI': 700,
      'Alibaba': 700,
      currentL.commonOther: 350,
    });
    expect(
      byCompany.values.reduce((a, b) => a + b),
      snapshot.summary.totalTokens,
    );
  });

  test(
    'provider totals keep OpenRouter hosts and direct providers distinct',
    () {
      final day = DateTime(2026, 12, 9);
      final turns = [
        for (final (source, model, host) in [
          (AiUsageSource.luma, 'openrouter/deepseek/deepseek-v4-pro', 'Novita'),
          (AiUsageSource.luma, 'openrouter/qwen/qwen4', 'novita-ai'),
          (AiUsageSource.opencode, 'openrouter/deepseek/deepseek-v4-pro', null),
          (AiUsageSource.opencode, 'novita/deepseek/deepseek-v4-pro', null),
          (AiUsageSource.claudeCode, 'claude-sonnet-5', null),
          (AiUsageSource.luma, 'anthropic/claude-sonnet-5', null),
          (
            AiUsageSource.luma,
            'backend/Phi-4-mini-reasoning',
            'Azure AI Foundry',
          ),
        ])
          _turn(
            timestamp: day,
            source: source,
            model: model,
            servingProvider: host,
            cacheCreationTokens: 50,
            cacheReadTokens: 10000,
          ),
      ];
      final snapshot = AiUsageDashboardSnapshot.fromTurns(turns);

      expect(
        {
          for (final total in snapshot.providerTokens)
            (total.provider, total.viaOpenRouter): total.totalTokens,
        },
        {
          ('Novita', true): 700,
          ('OpenRouter', false): 350,
          ('Novita', false): 350,
          ('Anthropic', false): 700,
          ('Azure AI Foundry', false): 350,
        },
      );
      expect(snapshot.summary.totalTokens, 2450);
    },
  );

  test('OpenRouter groups legacy benchmarks and non-Claude Claude Code turns', () {
    final day = DateTime(2026, 12, 9);
    final turns = [
      _turn(
        timestamp: day,
        source: AiUsageSource.luma,
        model: 'backend/phi4-mini-instruct',
        project: 'Add benchmark',
        reportedCost: 0.1,
        servingProvider: 'Azure AI Foundry',
      ),
      _turn(timestamp: day, model: 'deepseek/deepseek-v4-pro:free'),
      _turn(timestamp: day, model: 'anthropic/claude-sonnet-5'),
      _turn(timestamp: day, model: 'claude-2.1'),
      _turn(timestamp: day, source: AiUsageSource.luma, model: 'google/test'),
    ];

    final all = AiUsageDashboardSnapshot.fromTurns(turns);
    final routed = AiUsageDashboardSnapshot.fromTurns(
      turns,
      source: AiUsageSource.openRouter,
    );
    final claude = AiUsageDashboardSnapshot.fromTurns(
      turns,
      source: AiUsageSource.claudeCode,
    );

    expect(all.summary.turnCount, 5);
    expect(routed.availableSources, {
      AiUsageSource.openRouter,
      AiUsageSource.claudeCode,
      AiUsageSource.luma,
    });
    expect(routed.summary.turnCount, 2);
    expect(routed.summary.cost, 0.1);
    expect(routed.providerTokens.single.provider, 'OpenRouter');
    expect(routed.modelTotals.map((total) => total.model).toSet(), {
      'phi4-mini-instruct',
      'deepseek/deepseek-v4-pro:free',
    });
    expect(claude.summary.turnCount, 2);
    expect(claude.providerTokens.single.provider, 'Anthropic');
  });

  group('aggregateByProject', () {
    test('groups by project, sorted by descending tokens', () {
      final day = DateTime(2026, 1, 1);
      final turns = [
        _turn(timestamp: day, project: 'org/small', inputTokens: 10, outputTokens: 0),
        _turn(timestamp: day, project: 'org/big', inputTokens: 1000, outputTokens: 0),
        _turn(timestamp: day, project: 'org/big', inputTokens: 500, outputTokens: 0),
      ];

      final result = aggregateByProject(turns);
      expect(result, hasLength(2));
      expect(result.first.project, 'org/big');
      expect(result.first.turnCount, 2);
      expect(result.first.totalTokens, 1500);
    });

    test('a turn with no project folds into "Unknown project"', () {
      final turns = [_turn(timestamp: DateTime(2026, 1, 1), project: null)];
      final result = aggregateByProject(turns);
      expect(result.single.project, kUnknownProject);
    });

    test('sessionCount counts distinct sessions within the project', () {
      final day = DateTime(2026, 1, 1);
      final turns = [
        _turn(sessionId: 'a', timestamp: day, project: 'org/repo'),
        _turn(sessionId: 'a', timestamp: day, project: 'org/repo'),
        _turn(sessionId: 'b', timestamp: day, project: 'org/repo'),
      ];
      expect(aggregateByProject(turns).single.sessionCount, 2);
    });

    test('costs a mixed-source project using each turn\'s own source', () {
      final day = DateTime(2026, 1, 1);
      final turns = [
        _turn(
          timestamp: day,
          project: 'org/repo',
          model: 'claude-sonnet-4-6',
          source: AiUsageSource.claudeCode,
          inputTokens: 1000000,
          outputTokens: 0,
        ),
        _turn(
          timestamp: day,
          project: 'org/repo',
          model: 'gpt-5.5',
          source: AiUsageSource.codexCli,
          inputTokens: 1000000,
          outputTokens: 0,
        ),
      ];
      expect(aggregateByProject(turns).single.cost, closeTo(8.00, 0.0001));
    });
  });

  group('aggregateBySession', () {
    test('groups by (source, sessionId), sorted by descending cost', () {
      final turns = [
        _turn(sessionId: 'cheap', timestamp: DateTime(2026, 1, 1), inputTokens: 10),
        _turn(sessionId: 'pricey', timestamp: DateTime(2026, 1, 1), inputTokens: 1000000),
      ];
      final result = aggregateBySession(turns);
      expect(result, hasLength(2));
      expect(result.first.sessionId, 'pricey');
    });

    test('the same sessionId from different sources never merges', () {
      final turns = [
        _turn(sessionId: 'shared', source: AiUsageSource.claudeCode, timestamp: DateTime(2026, 1, 1)),
        _turn(sessionId: 'shared', source: AiUsageSource.codexCli, timestamp: DateTime(2026, 1, 1)),
      ];
      expect(aggregateBySession(turns), hasLength(2));
    });

    test('duration spans the first to the last turn in the session', () {
      final turns = [
        _turn(sessionId: 'a', timestamp: DateTime(2026, 1, 1, 10, 0)),
        _turn(sessionId: 'a', timestamp: DateTime(2026, 1, 1, 12, 30)),
      ];
      expect(aggregateBySession(turns).single.duration, const Duration(hours: 2, minutes: 30));
    });

    test('project is carried from the session\'s turns', () {
      final turns = [_turn(sessionId: 'a', timestamp: DateTime(2026, 1, 1), project: 'org/repo')];
      expect(aggregateBySession(turns).single.project, 'org/repo');
    });
  });

  group('longestActiveDayStreak', () {
    test('no turns means a zero-length streak', () {
      final streak = longestActiveDayStreak(const []);
      expect(streak.days, 0);
      expect(streak.start, isNull);
      expect(streak.end, isNull);
    });

    test('a single active day is a streak of 1', () {
      final streak = longestActiveDayStreak([_turn(timestamp: DateTime(2026, 1, 1))]);
      expect(streak.days, 1);
      expect(streak.start, DateTime(2026, 1, 1));
      expect(streak.end, DateTime(2026, 1, 1));
    });

    test('picks the longest of several runs, not the most recent', () {
      final turns = [
        // A 3-day run (Jan 1-3), a gap, then a 2-day run (Jan 10-11).
        _turn(timestamp: DateTime(2026, 1, 1)),
        _turn(timestamp: DateTime(2026, 1, 2)),
        _turn(timestamp: DateTime(2026, 1, 3)),
        _turn(timestamp: DateTime(2026, 1, 10)),
        _turn(timestamp: DateTime(2026, 1, 11)),
      ];
      final streak = longestActiveDayStreak(turns);
      expect(streak.days, 3);
      expect(streak.start, DateTime(2026, 1, 1));
      expect(streak.end, DateTime(2026, 1, 3));
    });

    test('multiple turns on the same day only count once', () {
      final turns = [
        _turn(timestamp: DateTime(2026, 1, 1, 9)),
        _turn(timestamp: DateTime(2026, 1, 1, 15)),
        _turn(timestamp: DateTime(2026, 1, 2, 9)),
      ];
      expect(longestActiveDayStreak(turns).days, 2);
    });
  });

  group('aggregateByHour', () {
    test('always returns 24 buckets, empty hours included as 0', () {
      final buckets = aggregateByHour(const []);
      expect(buckets, hasLength(24));
      expect(
        buckets.every((b) => b.totalTurns == 0 && b.avgTurns == 0 && b.avgTokens == 0),
        isTrue,
      );
    });

    test('averages by the number of distinct days present, not the full range', () {
      final turns = [
        _turn(timestamp: DateTime(2026, 1, 1, 9), sessionId: 'a'),
        _turn(timestamp: DateTime(2026, 1, 2, 9), sessionId: 'b'),
        _turn(timestamp: DateTime(2026, 1, 2, 9), sessionId: 'c'),
      ];
      final buckets = aggregateByHour(turns);
      final hour9 = buckets.firstWhere((b) => b.hour == 9);
      expect(hour9.totalTurns, 3);
      expect(hour9.avgTurns, closeTo(1.5, 0.0001), reason: '3 turns over 2 distinct days');
    });

    test('avgTokens uses the input+output+cache-write definition, averaged by distinct days', () {
      final turns = [
        _turn(
            timestamp: DateTime(2026, 1, 1, 9),
            sessionId: 'a',
            inputTokens: 100,
            outputTokens: 200),
        _turn(
            timestamp: DateTime(2026, 1, 2, 9),
            sessionId: 'b',
            inputTokens: 50,
            outputTokens: 50),
      ];
      final buckets = aggregateByHour(turns);
      final hour9 = buckets.firstWhere((b) => b.hour == 9);
      expect(hour9.avgTokens, closeTo(200, 0.0001), reason: '(300 + 100) new tokens over 2 days');
    });
  });

  group('totals', () {
    test('sums tokens/cost and counts distinct sessions', () {
      final day = DateTime(2026, 1, 1);
      final turns = [
        _turn(sessionId: 'a', timestamp: day, model: 'claude-sonnet-4-6'),
        _turn(sessionId: 'a', timestamp: day, model: 'claude-sonnet-4-6'),
        _turn(sessionId: 'b', timestamp: day, model: 'gpt-4o-mini'),
      ];

      final result = totals(turns);
      expect(result.turnCount, 3);
      expect(result.sessionCount, 2);
      expect(result.hasUnbillable, isTrue);
    });

    test('totalTokens excludes cache reads, but cost and cacheReadTokens still reflect them',
        () {
      // Regression test for a real bug: a long agentic session re-reads the
      // same growing cached context on nearly every turn, so summing cache
      // reads into "total tokens" inflated real usage by ~100x in practice
      // (1.93B reported vs. a reference tool's ~15M for the same history).
      final turns = [
        _turn(
          timestamp: DateTime(2026, 1, 1),
          model: 'claude-sonnet-4-6',
          inputTokens: 100,
          outputTokens: 200,
          cacheReadTokens: 1000000, // $0.30/MTok on sonnet-4-6 -> $0.30
          cacheCreationTokens: 0,
        ),
      ];

      final result = totals(turns);
      expect(result.totalTokens, 300, reason: 'input + output only, cache read excluded');
      expect(result.cacheReadTokens, 1000000, reason: 'still reported, just separately');
      expect(result.cost, greaterThan(0.29),
          reason: 'cost must still bill the cache read, even though tokens excludes it');
    });

    test('costs a mixed Claude Code + Codex CLI list using each turn\'s own source', () {
      final day = DateTime(2026, 1, 1);
      final turns = [
        // $3.00/MTok input * 1M = $3.00
        _turn(
          sessionId: 'a',
          timestamp: day,
          model: 'claude-sonnet-4-6',
          source: AiUsageSource.claudeCode,
          inputTokens: 1000000,
          outputTokens: 0,
        ),
        // $5.00/MTok input * 1M = $5.00
        _turn(
          sessionId: 'b',
          timestamp: day,
          model: 'gpt-5.5',
          source: AiUsageSource.codexCli,
          inputTokens: 1000000,
          outputTokens: 0,
        ),
      ];

      final result = totals(turns);
      expect(result.cost, closeTo(8.00, 0.0001));
      expect(result.hasUnbillable, isFalse);
    });
  });

  group("cost from the tool's own figure", () {
    final at = DateTime(2026, 3, 15, 10);

    test('prices a model this app has no provider-prefixed pricing for from reportedCost', () {
      final turn = _turn(
        timestamp: at,
        source: AiUsageSource.opencode,
        model: 'bare-model-id',
        reportedCost: 0.25,
      );
      expect(rowHasKnownCost(turn), isTrue);
      expect(costForRow(turn), closeTo(0.25, 1e-9));
    });

    test("this app's own pricing wins over the tool's figure", () {
      final turn = _turn(
        timestamp: at,
        source: AiUsageSource.opencode,
        model: 'anthropic/claude-sonnet-4-6',
        inputTokens: 1000000,
        outputTokens: 0,
        reportedCost: 999,
      );
      final expected = costForTurn(
          AiUsageSource.opencode, 'anthropic/claude-sonnet-4-6', 1000000, 0, 0, 0);
      expect(expected, greaterThan(0));
      expect(costForRow(turn), closeTo(expected, 1e-9));
    });

    test('a reported cost of zero is a known cost, not a missing one', () {
      // A model string with no provider prefix at all is the one case this
      // app truly has nothing to price against — every named provider,
      // including unrecognized ones, now resolves to some estimated rate
      // (see opencodeProviderPricingFor), so a reported 0 has nothing left
      // to be overridden by only here.
      final turn = _turn(
        timestamp: at,
        source: AiUsageSource.opencode,
        model: 'bare-model-id',
        reportedCost: 0,
      );
      expect(rowHasKnownCost(turn), isTrue);
      expect(costForRow(turn), 0);
      expect(totals([turn]).hasUnbillable, isFalse);
    });

    test('an unpriced turn with no reported cost stays unbillable', () {
      final turn = _turn(
        timestamp: at,
        source: AiUsageSource.opencode,
        model: 'bare-model-id',
      );
      expect(rowHasKnownCost(turn), isFalse);
      expect(costForRow(turn), 0);
      expect(totals([turn]).hasUnbillable, isTrue);
      expect(aggregateByModel([turn]).single.billable, isFalse);
    });

    test('a model priced only by the tool (no provider prefix at all) still reads as billable', () {
      final turn = _turn(
        timestamp: at,
        source: AiUsageSource.opencode,
        model: 'bare-model-id',
        reportedCost: 0.25,
      );
      expect(aggregateByModel([turn]).single.billable, isTrue);
    });
  });

  group('aggregateOpencodeByProvider', () {
    final at = DateTime(2026, 3, 15, 10);

    test('groups by the provider half of the model id', () {
      final result = aggregateOpencodeByProvider([
        _turn(
          timestamp: at,
          source: AiUsageSource.opencode,
          model: 'minimax/MiniMax-M3',
          inputTokens: 1000000,
          outputTokens: 500000,
          reportedCost: 999, // ignored — this app's own minimax rate wins
        ),
        _turn(
          timestamp: at,
          source: AiUsageSource.opencode,
          model: 'minimax/MiniMax-M2.7',
          inputTokens: 500000,
          outputTokens: 250000,
          reportedCost: 999,
        ),
        _turn(
          timestamp: at,
          source: AiUsageSource.opencode,
          model: 'opencode/x-preview-f-free',
          inputTokens: 10,
          outputTokens: 10,
          reportedCost: 0,
        ),
      ]);

      expect(result.map((p) => p.provider), ['minimax', 'opencode']);
      final minimax = result.first;
      expect(minimax.turnCount, 2);
      expect(minimax.modelCount, 2);
      expect(minimax.totalTokens, 2250000);
      // At kOpencodeProviderPricing['minimax'] ($0.30/$1.20 per M):
      // (1M*0.30 + 0.5M*1.20)/1e6 + (0.5M*0.30 + 0.25M*1.20)/1e6 = 0.90 + 0.45.
      expect(minimax.cost, closeTo(1.35, 1e-9));
      expect(minimax.billable, isTrue);
    });

    test('ignores turns from every other source', () {
      final result = aggregateOpencodeByProvider([
        _turn(timestamp: at, model: 'claude-sonnet-4-6'),
        _turn(timestamp: at, source: AiUsageSource.codexCli, model: 'gpt-5.5'),
      ]);
      expect(result, isEmpty);
    });

    test('a model with no provider prefix falls into the unknown bucket', () {
      final result = aggregateOpencodeByProvider([
        _turn(
          timestamp: at,
          source: AiUsageSource.opencode,
          model: 'bare-model-id',
        ),
      ]);
      expect(result.single.provider, kUnknownProvider);
      expect(result.single.billable, isFalse);
    });
  });
}
