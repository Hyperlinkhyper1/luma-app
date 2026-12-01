import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:luma/features/plugins/installed/ai_usage/ai_usage_pricing.dart';
import 'package:luma/features/plugins/installed/ai_usage/ai_usage_source.dart';
import 'package:luma/features/plugins/installed/ai_usage/openrouter_price_loader.dart';

Map<String, Object?> _model(
  String id, {
  required String prompt,
  required String completion,
  String? cacheRead,
  int created = 0,
}) => {
  'id': id,
  'created': created,
  'pricing': {
    'prompt': prompt,
    'completion': completion,
    'input_cache_read': ?cacheRead,
  },
};

final _catalog = {
  'data': [
    _model(
      'mistralai/codestral-2508',
      prompt: '0.0000003',
      completion: '0.0000009',
      created: 1754000000,
    ),
    _model(
      'mistralai/codestral-2501',
      prompt: '0.0000004',
      completion: '0.0000012',
      created: 1737000000,
    ),
    _model(
      'google/gemma-4-26b-a4b-it',
      prompt: '0.00000007',
      completion: '0.00000034',
      created: 1775000000,
    ),
    _model(
      'google/gemma-4-26b-a4b-it:free',
      prompt: '0',
      completion: '0',
    ),
    _model(
      'google/gemma-4-31b-it',
      prompt: '0.00000009',
      completion: '0.00000034',
      cacheRead: '0.00000005',
    ),
    _model(
      'deepseek/deepseek-v4',
      prompt: '0.0000005',
      completion: '0.000002',
    ),
    _model('openrouter/auto', prompt: '-1', completion: '-1'),
  ],
};

void main() {
  setUp(() {
    OpenRouterPriceBook.instance.adopt(parseOpenRouterModels(_catalog));
  });

  tearDown(() => OpenRouterPriceBook.instance.adopt(const []));

  group('parseOpenRouterModels', () {
    test('converts per-token strings to per-million rates', () {
      final prices = parseOpenRouterModels(_catalog);
      final gemma = prices.firstWhere((p) => p.id == 'google/gemma-4-31b-it');
      expect(gemma.rates.input, closeTo(0.09, 1e-9));
      expect(gemma.rates.output, closeTo(0.34, 1e-9));
      expect(gemma.rates.cacheRead, closeTo(0.05, 1e-9));
    });

    test('skips router models with a variable price', () {
      final prices = parseOpenRouterModels(_catalog);
      expect(prices.any((p) => p.id == 'openrouter/auto'), isFalse);
    });

    test('ignores anything that is not a model list', () {
      expect(parseOpenRouterModels(null), isEmpty);
      expect(parseOpenRouterModels({'data': 'nope'}), isEmpty);
    });
  });

  group('OpenRouterPriceBook.lookup', () {
    test('matches an exact OpenRouter id', () {
      expect(
        openRouterPricingFor('google/gemma-4-31b-it')!.input,
        closeTo(0.09, 1e-9),
      );
    });

    test('a -latest alias lands on the newest snapshot', () {
      expect(
        openRouterPricingFor('codestral-latest')!.input,
        closeTo(0.30, 1e-9),
      );
    });

    test('an AI Studio slug matches its OpenRouter spelling', () {
      expect(
        openRouterPricingFor('gemma-4-26b-it', provider: 'google')!.output,
        closeTo(0.34, 1e-9),
      );
    });

    test('an unlisted date snapshot falls back to the same model', () {
      expect(
        openRouterPricingFor('codestral-2412', provider: 'mistral'),
        isNotNull,
      );
    });

    test('never prices a paid model at its free variant', () {
      expect(
        openRouterPricingFor('gemma-4-26b-a4b-it')!.input,
        greaterThan(0),
      );
    });

    test('stays inside the provider vendor', () {
      expect(openRouterPricingFor('codestral', provider: 'google'), isNull);
    });

    test('does not guess for an unrelated model', () {
      expect(openRouterPricingFor('gemma-4-12b-it'), isNull);
      expect(openRouterPricingFor('totally-unknown'), isNull);
    });

    test('an empty book prices nothing', () {
      OpenRouterPriceBook.instance.adopt(const []);
      expect(openRouterPricingFor('google/gemma-4-31b-it'), isNull);
    });
  });

  group('luma turns', () {
    test('Gemma through Google AI Studio is priced', () {
      expect(isBillableModel(AiUsageSource.luma, 'google/gemma-4-26b-it'), isTrue);
      expect(
        pricingFor(AiUsageSource.luma, 'google/gemma-4-26b-it')!.input,
        closeTo(0.07, 1e-9),
      );
    });

    test('Codestral through the server backend is priced', () {
      expect(
        pricingFor(AiUsageSource.luma, 'backend/codestral-latest')!.output,
        closeTo(0.90, 1e-9),
      );
    });

    test('a newer price list replaces a remembered "unpriced" answer', () {
      OpenRouterPriceBook.instance.adopt(const []);
      expect(isBillableModel(AiUsageSource.luma, 'backend/deepseek-v4'), isFalse);
      OpenRouterPriceBook.instance.adopt(parseOpenRouterModels(_catalog));
      expect(isBillableModel(AiUsageSource.luma, 'backend/deepseek-v4'), isTrue);
    });

    test("luma's own tables still win", () {
      expect(
        pricingFor(AiUsageSource.luma, 'mistral/codestral-latest'),
        same(kMistralPricing['codestral']),
      );
    });
  });

  test('opencode prefers the listed price over a provider estimate', () {
    expect(
      pricingFor(AiUsageSource.opencode, 'deepseek/deepseek-v4')!.input,
      closeTo(0.5, 1e-9),
    );
    expect(
      pricingFor(AiUsageSource.opencode, 'ollama/gemma-4-26b-it')!.input,
      0,
    );
  });

  group('OpenRouterPriceLoader', () {
    late Directory dir;

    setUp(() async {
      OpenRouterPriceBook.instance.adopt(const []);
      dir = await Directory.systemTemp.createTemp('openrouter_prices');
    });

    tearDown(() => dir.delete(recursive: true));

    test('fetches once, caches, and reads the cache next launch', () async {
      var requests = 0;
      final cache = File('${dir.path}/prices.json');
      OpenRouterPriceLoader loader() => OpenRouterPriceLoader(
        clientFactory: () => MockClient((request) async {
          requests++;
          expect(request.url, kOpenRouterModelsUrl);
          return http.Response(jsonEncode(_catalog), 200);
        }),
        cacheFile: () async => cache,
      );

      final now = DateTime(2026, 11, 30, 12);
      expect(await loader().refresh(now: now), isTrue);
      expect(requests, 1);
      expect(openRouterPricingFor('google/gemma-4-31b-it'), isNotNull);
      expect(cache.existsSync(), isTrue);

      OpenRouterPriceBook.instance.adopt(const []);
      final second = loader();
      expect(await second.refresh(now: now.add(const Duration(hours: 1))), isTrue);
      expect(requests, 1);
      expect(openRouterPricingFor('google/gemma-4-31b-it'), isNotNull);

      await second.refresh(now: now.add(const Duration(days: 2)));
      expect(requests, 2);
    });

    test('a failed fetch leaves the book alone and does not throw', () async {
      final loader = OpenRouterPriceLoader(
        clientFactory: () =>
            MockClient((_) async => http.Response('down', 503)),
        cacheFile: () async => File('${dir.path}/prices.json'),
      );
      expect(await loader.refresh(), isFalse);
      expect(OpenRouterPriceBook.instance.isEmpty, isTrue);
    });
  });
}
