import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:luma/features/chat/providers/ai_client.dart';
import 'package:luma/features/chat/providers/anthropic_client.dart';
import 'package:luma/features/chat/providers/google_client.dart';
import 'package:luma/features/chat/providers/openai_client.dart';
import 'package:luma/features/plugins/installed/ai_usage/ai_usage_format.dart';
import 'package:luma/features/plugins/installed/ai_usage/ai_usage_pricing.dart';
import 'package:luma/features/plugins/installed/ai_usage/ai_usage_repository.dart';
import 'package:luma/features/plugins/installed/ai_usage/ai_usage_source.dart';
import 'package:luma/features/plugins/installed/ai_usage/ai_usage_stats.dart';
import 'package:luma/features/plugins/installed/ai_usage/data/ai_usage_database.dart';

Future<AiChatResult> _chat(
  AiClient client, {
  List<AiToolDefinition> tools = const [],
  AiTextProgress? onText,
}) => client.chat(
  apiKey: 'key',
  history: const [AiTurn(role: 'user', text: 'Hi')],
  systemPrompt: '',
  tools: tools,
  executeTool: (_, _) async => const {'ok': true},
  metadataFor: (_, _) => null,
  onText: onText,
);

const _tool = AiToolDefinition(
  name: 'ping',
  description: 'ping',
  parameters: {'type': 'object'},
);

void main() {
  group('client usage', () {
    test('reported costs preserve zero and reject unusable values', () async {
      for (final cost in [0, 0.25, -1, '0.25', null]) {
        final mock = MockClient(
          (_) async => http.Response(
            jsonEncode({
              'model': 'qwen/qwen3.5-plus',
              'choices': [
                {
                  'message': {'role': 'assistant', 'content': 'Hi'},
                },
              ],
              'usage': {
                'prompt_tokens': 100,
                'completion_tokens': 20,
                'cost': cost,
              },
            }),
            200,
          ),
        );
        final result = await http.runWithClient(
          () => _chat(OpenAiClient()),
          () => mock,
        );
        expect(
          result.usage!.reportedCost,
          cost is num && cost >= 0 ? cost.toDouble() : null,
        );
      }
    });

    test('a partial reported cost never stands in for the whole tool loop', () {
      const priced = AiTokenUsage(
        model: 'qwen/qwen3.5-plus',
        reportedCost: 0.25,
      );
      const unpriced = AiTokenUsage(model: 'qwen/qwen3.5-plus');
      expect((priced + unpriced).reportedCost, isNull);
      expect((unpriced + priced).reportedCost, isNull);
    });

    test('a mixed-provider tool loop falls back to its gateway', () {
      const novita = AiTokenUsage(
        model: 'deepseek/deepseek-v4-pro',
        servingProvider: 'Novita',
      );
      const other = AiTokenUsage(
        model: 'deepseek/deepseek-v4-pro',
        servingProvider: 'DeepSeek',
      );
      expect((novita + novita).servingProvider, 'Novita');
      expect((novita + other).servingProvider, isNull);
      expect((novita + other + novita).servingProvider, isNull);
    });

    test('OpenAI-shape usage splits cached input and sums tool hops', () async {
      var call = 0;
      final mock = MockClient((request) async {
        call++;
        final message = call == 1
            ? {
                'role': 'assistant',
                'content': null,
                'tool_calls': [
                  {
                    'id': 't1',
                    'type': 'function',
                    'function': {'name': 'ping', 'arguments': '{}'},
                  },
                ],
              }
            : {'role': 'assistant', 'content': 'Done'};
        return http.Response(
          jsonEncode({
            'model': 'gpt-4o-mini-2024-07-18',
            'choices': [
              {'message': message},
            ],
            'usage': {
              'prompt_tokens': 100,
              'completion_tokens': 20,
              'total_tokens': 120,
              'prompt_tokens_details': {'cached_tokens': 40},
            },
          }),
          200,
        );
      });

      final result = await http.runWithClient(
        () => _chat(OpenAiClient(), tools: const [_tool]),
        () => mock,
      );

      expect(result.text, 'Done');
      final usage = result.usage!;
      expect(usage.model, 'gpt-4o-mini-2024-07-18');
      expect(usage.requests, 2);
      expect(usage.inputTokens, 120);
      expect(usage.cacheReadTokens, 80);
      expect(usage.outputTokens, 40);
    });

    test('Gemini thinking tokens left out of completion count as output', () async {
      final mock = MockClient((_) async => http.Response(
            jsonEncode({
              'model': 'gemini-flash-latest',
              'choices': [
                {
                  'message': {'role': 'assistant', 'content': 'Hi'},
                },
              ],
              'usage': {
                'prompt_tokens': 10,
                'completion_tokens': 5,
                'total_tokens': 65,
              },
            }),
            200,
          ),
        );

        final result = await http.runWithClient(
          () => _chat(OpenAiClient()),
          () => mock,
        );

        expect(result.usage!.outputTokens, 55);
        expect(result.usage!.totalTokens, 65);
      },
    );

    test('a response without usage reports none', () async {
      final mock = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'choices': [
              {
                'message': {'role': 'assistant', 'content': 'Hi'},
              },
            ],
          }),
          200,
        ),
      );

      final result = await http.runWithClient(
        () => _chat(OpenAiClient()),
        () => mock,
      );

      expect(result.usage, isNull);
    });

    test('Anthropic usage keeps cache reads and writes apart', () async {
      final mock = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'model': 'claude-3-5-haiku-20241022',
            'content': [
              {'type': 'text', 'text': 'Hi'},
            ],
            'usage': {
              'input_tokens': 12,
              'output_tokens': 7,
              'cache_read_input_tokens': 3,
              'cache_creation_input_tokens': 4,
            },
          }),
          200,
        ),
      );

      final result = await http.runWithClient(
        () => _chat(AnthropicClient()),
        () => mock,
      );

      final usage = result.usage!;
      expect(usage.model, 'claude-3-5-haiku-20241022');
      expect(usage.inputTokens, 12);
      expect(usage.outputTokens, 7);
      expect(usage.cacheReadTokens, 3);
      expect(usage.cacheWriteTokens, 4);
    });
  });

  group('luma pricing', () {
    test(
      'historical hosted turns have model-specific rates without a catalog',
      () {
        final book = OpenRouterPriceBook.instance;
        final savedPrices = book.prices;
        addTearDown(() => book.adopt(savedPrices));
        book.adopt([]);

        for (final (model, input, output, cachedInput) in [
          ('backend/gpt-4.1-mini-2025-04-14', 0.40, 1.60, 0.10),
          ('backend/phi-4.1-reasoning', 0.125, 0.50, 0.125),
          ('backend/phi-4.1-mini-reasoning', 0.075, 0.30, 0.075),
          ('backend/Phi-4-mini-reasoning', 0.075, 0.30, 0.075),
          ('backend/deepseek-v3.2-speciale', 0.58, 1.68, 0.58),
          ('backend/phi4-mini-construct', 0.075, 0.30, 0.075),
          ('backend/gpt-5-nano-2025-08-07', 0.05, 0.40, 0.005),
          ('backend/gpt-5-mini-2025-08-07', 0.25, 2.00, 0.025),
          ('backend/gpt-5.2-2025-12-11', 1.75, 14.00, 0.175),
          ('backend/glm-4.5-flash', 0.0, 0.0, 0.0),
          ('backend/o3-2025-04-16', 2.00, 8.00, 0.50),
          ('backend/gpt-5.4-mini-2026-03-17', 0.75, 4.50, 0.075),
          ('google/gpt-5.4-mini-2026-03-17', 0.75, 4.50, 0.075),
          ('openrouter/z-ai/glm-5.3-flash', 0.0399, 0.0784, 0.03),
          ('google/z-ai/glm-5.3-flash', 0.0399, 0.0784, 0.03),
        ]) {
          expect(
            isBillableModel(AiUsageSource.luma, model),
            isTrue,
            reason: model,
          );
          final rates = pricingFor(AiUsageSource.luma, model)!;
          expect(rates.input, input, reason: model);
          expect(rates.output, output, reason: model);
          expect(rates.cacheRead, cachedInput, reason: model);
        }
        expect(pricingFor(AiUsageSource.luma, 'backend/o3-pro'), isNull);
        expect(pricingFor(AiUsageSource.luma, 'backend/gpt-5.2-pro'), isNull);
      },
    );

    test('a live OpenRouter rate supersedes its offline estimate', () {
      final book = OpenRouterPriceBook.instance;
      final savedPrices = book.prices;
      addTearDown(() => book.adopt(savedPrices));
      const live = AiPricingRates(
        input: 0.15,
        output: 0.50,
        cacheRead: 0.03,
        cacheWrite: 0.15,
      );
      book.adopt(const [
        OpenRouterPrice(id: 'z-ai/glm-5.3-flash', rates: live),
      ]);
      expect(
        pricingFor(AiUsageSource.luma, 'openrouter/z-ai/glm-5.3-flash'),
        same(live),
      );
    });

    test('every provider the Assistant can use is priced', () {
      for (final model in [
        'anthropic/claude-3-5-haiku-20241022',
        'anthropic/${AnthropicClient.defaultModel}',
        'openai/gpt-4o-mini',
        'openai/${OpenAiClient.defaultModelId}',
        'gemini/${GeminiClient.defaultModelId}',
        'mistral/mistral-small-latest',
        'google/gemini-flash-lite-latest',
        'google/gemini-flash-latest',
      ]) {
        expect(
          isBillableModel(AiUsageSource.luma, model),
          isTrue,
          reason: model,
        );
      }
    });

    test('gpt-4o-mini prices at its own rate, not the flagship fallback', () {
      expect(
        pricingFor(AiUsageSource.luma, 'openai/gpt-4o-mini-2024-07-18')!.input,
        0.15,
      );
    });

    test('Gemini slugs map onto the Gemini table', () {
      expect(
        geminiDisplayNameForSlug('gemini-3.5-flash-lite'),
        'Gemini 3.5 Flash-Lite',
      );
      expect(
        geminiDisplayNameForSlug('models/gemini-3.1-pro-preview'),
        'Gemini 3.1 Pro',
      );
      expect(
        geminiDisplayNameForSlug('gemini-flash-latest'),
        'Gemini 3.5 Flash',
      );
      expect(geminiDisplayNameForSlug('gpt-4o'), isNull);
    });

    test('an unknown Mistral model prices as Mistral Small', () {
      expect(
        mistralPricingFor('some-agent-model'),
        kMistralPricing['mistral-small'],
      );
      expect(
        mistralPricingFor('magistral-small-2509'),
        kMistralPricing['magistral-small'],
      );
    });

    test('a model with no provider prefix is not billable', () {
      expect(isBillableModel(AiUsageSource.luma, 'gpt-4o-mini'), isFalse);
    });

    test('malformed model ids remain unpriced', () {
      for (final model in [
        '',
        '/gpt-4o-mini',
        'google/',
        'google//model',
        'google/z-ai/',
      ]) {
        expect(pricingFor(AiUsageSource.luma, model), isNull, reason: model);
      }
    });

    test('on-device Qwen has a known zero API cost', () {
      const model = 'local/Qwen3.5-0.8B (on-device)';
      expect(isBillableModel(AiUsageSource.luma, model), isTrue);
      expect(costForTurn(AiUsageSource.luma, model, 100, 20, 0, 0), 0);
    });

    test('a routed model uses its own vendor rate', () {
      expect(
        pricingFor(AiUsageSource.luma, 'google/openai/gpt-4o-mini')!.input,
        0.15,
      );
      expect(
        pricingFor(
          AiUsageSource.luma,
          'google/anthropic/claude-sonnet-4-6',
        )!.input,
        3,
      );
      expect(
        pricingFor(AiUsageSource.luma, 'google/google/gemini-3.5-flash')!.input,
        1.5,
      );
    });

    test('display names and companies follow the provider', () {
      expect(
        displayName(AiUsageSource.luma, 'openai/gpt-4o-mini'),
        'Luma · GPT 4o mini',
      );
      expect(
        displayName(AiUsageSource.luma, 'anthropic/claude-3-5-haiku-20241022'),
        'Luma · Haiku 3.5',
      );
      expect(
        companyForModel(AiUsageSource.luma, 'google/gemini-flash-latest'),
        'Google',
      );
      expect(
        companyForModel(AiUsageSource.luma, 'mistral/mistral-small-latest'),
        'Mistral',
      );
    });
  });

  group('recordLumaCall', () {
    late AiUsageDatabase db;
    late AiUsageRepository repo;

    setUp(() {
      db = AiUsageDatabase(NativeDatabase.memory());
      repo = AiUsageRepository(db);
    });

    tearDown(() => db.close());

    test('records the host from a streamed OpenRouter reply', () async {
      final mock = MockClient(
        (_) async => http.Response(
          'data: {"provider":"Novita","model":"deepseek/deepseek-v4-pro","choices":[{"delta":{"content":"Hi"},"finish_reason":"stop"}]}\n\n'
          'data: {"usage":{"prompt_tokens":12,"completion_tokens":8},"choices":[]}\n\n'
          'data: [DONE]\n\n',
          200,
          headers: {'content-type': 'text/event-stream'},
        ),
      );
      final result = await http.runWithClient(
        () => _chat(OpenRouterClient(), onText: (_) {}),
        () => mock,
      );
      await repo.recordLumaCall(
        providerId: 'openrouter',
        usage: result.usage!,
        feature: 'Assistant',
      );

      final row = (await db.select(db.aiUsageTurns).get()).single;
      expect(aggregateProviderTokens([row]).single, (
        provider: 'Novita',
        viaOpenRouter: true,
        totalTokens: 20,
      ));
    });

    test('a reported zero wins over the Luma model estimate', () async {
      await repo.recordLumaCall(
        providerId: 'google',
        usage: const AiTokenUsage(
          model: 'openai/gpt-4o-mini',
          inputTokens: 1000000,
          reportedCost: 0,
        ),
        feature: 'Assistant',
      );
      final row = (await db.select(db.aiUsageTurns).get()).single;
      expect(rowHasKnownCost(row), isTrue);
      expect(costForRow(row), 0);
      expect(totals([row]).hasUnbillable, isFalse);
    });

    test(
      'OpenRouter response cost survives tool hops and persistence',
      () async {
        for (final model in ['z-ai/glm-5.3-flash', 'openai/gpt-4o-mini']) {
          var call = 0;
          final mock = MockClient((_) async {
            call++;
            return http.Response(
              jsonEncode({
                'model': model,
                'choices': [
                  {
                    'message': call == 1
                        ? {
                            'role': 'assistant',
                            'content': null,
                            'tool_calls': [
                              {
                                'id': 't1',
                                'type': 'function',
                                'function': {'name': 'ping', 'arguments': '{}'},
                              },
                            ],
                          }
                        : {'role': 'assistant', 'content': 'Done'},
                  },
                ],
                'usage': {
                  'prompt_tokens': 100,
                  'completion_tokens': 20,
                  'total_tokens': 120,
                  'cost': call == 1 ? 0.12 : 0.03,
                },
              }),
              200,
            );
          });
          final result = await http.runWithClient(
            () => _chat(OpenAiClient(), tools: const [_tool]),
            () => mock,
          );
          await repo.recordLumaCall(
            providerId: 'google',
            usage: result.usage!,
            feature: 'Assistant',
          );
        }
        final rows = await db.select(db.aiUsageTurns).get();
        for (final row in rows) {
          expect(row.reportedCost, closeTo(0.15, 1e-9));
          expect(rowHasKnownCost(row), isTrue);
          expect(costForRow(row), closeTo(0.15, 1e-9));
        }
        expect(totals(rows).cost, closeTo(0.30, 1e-9));
        expect(totals(rows).hasUnbillable, isFalse);
      },
    );

    test('OpenRouter models routed through Luma retain a known cost', () async {
      for (final model in [
        'z-ai/glm-5.3-flash',
        'qwen/qwen3.5-plus',
        'anthropic/claude-sonnet-4-6',
        'openai/gpt-4o-mini',
      ]) {
        await repo.recordLumaCall(
          providerId: 'google',
          usage: AiTokenUsage(
            model: model,
            inputTokens: 1000000,
            outputTokens: 1000000,
          ),
          feature: 'Assistant',
        );
      }
      final rows = await db.select(db.aiUsageTurns).get();
      for (final row in rows) {
        expect(rowHasKnownCost(row), isTrue, reason: row.model);
        expect(costForRow(row), greaterThan(0), reason: row.model);
      }
      expect(totals(rows).hasUnbillable, isFalse);
      expect(aggregateByModel(rows).every((model) => model.billable), isTrue);
    });

    test('stores a priced, dated turn and opens the page', () async {
      expect(repo.anyDirFound, isNull);
      final at = DateTime.utc(2026, 9, 23, 12);

      await repo.recordLumaCall(
        providerId: 'openai',
        usage: const AiTokenUsage(
          model: 'gpt-4o-mini',
          inputTokens: 1000000,
          outputTokens: 1000000,
        ),
        feature: 'Assistant',
        sessionId: 'luma:chat:7',
        at: at,
      );

      final rows = await db.select(db.aiUsageTurns).get();
      expect(rows, hasLength(1));
      final row = rows.single;
      expect(row.source, AiUsageSource.luma);
      expect(row.model, 'openai/gpt-4o-mini');
      expect(row.timestamp.toUtc(), at);
      expect(row.project, 'Assistant');
      expect(row.sessionId, 'luma:chat:7');
      expect(row.deviceId, isNull);
      expect(costForRow(row), closeTo(0.75, 1e-9));
      expect(repo.anyDirFound, isTrue);
    });

    test("strips Gemini's models/ prefix", () async {
      await repo.recordLumaCall(
        providerId: 'google',
        usage: const AiTokenUsage(
          model: 'models/gemini-flash-latest',
          inputTokens: 5,
        ),
        feature: 'Mind Map',
      );

      final row = (await db.select(db.aiUsageTurns).get()).single;
      expect(row.model, 'google/gemini-flash-latest');
      expect(row.sessionId, 'luma:Mind Map');
    });
  });
}
