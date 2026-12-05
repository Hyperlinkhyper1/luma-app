import 'package:luma_sync_server/azure_foundry_models.dart';
import 'package:luma_sync_server/benchmark_generate.dart';
import 'package:test/test.dart';

/// Covers what the Add benchmark dialog lists for an Azure AI Foundry key:
/// the resource's text-output catalogue merged with its deployments, and
/// the readable failure for a run on a model that isn't deployed.
void main() {
  final now = DateTime.utc(2026, 12, 5);
  int secs(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;
  Map<String, Object?> chat(String id,
          {Map<String, Object?> extra = const {}}) =>
      {
        'id': id,
        'object': 'model',
        'status': 'succeeded',
        'lifecycle_status': 'generally-available',
        'capabilities': {
          'chat_completion': true,
          'completion': false,
          'embeddings': false,
          'inference': true,
          'fine_tune': false,
        },
        ...extra,
      };

  group('text-output check by name', () {
    test('keeps chat and reasoning models of any vendor', () {
      for (final id in [
        'gpt-4.1-mini',
        'o4-mini',
        'Kimi-K2.6',
        'DeepSeek-R1',
        'Llama-3.3-70B-Instruct',
        'Phi-3.5-vision-instruct',
        'Phi-4-multimodal-instruct',
        'Mistral-Large-2411',
        'grok-4',
        'model-router',
      ]) {
        expect(azureModelOutputsText(id), isTrue, reason: id);
      }
    });

    test('drops embedding, image, video, speech, audio and other models', () {
      for (final id in [
        'text-embedding-3-large',
        'Cohere-embed-v3-english',
        'dall-e-3',
        'gpt-image-1',
        'sora',
        'FLUX.1-Kontext-pro',
        'whisper',
        'gpt-4o-mini-tts',
        'gpt-4o-transcribe',
        'gpt-4o-realtime-preview',
        'gpt-4o-audio-preview',
        'Cohere-rerank-v3.5',
        'mistral-ocr-2503',
        'mistral-document-ai-2505',
        'davinci-002',
        'gpt-35-turbo-instruct',
      ]) {
        expect(azureModelOutputsText(id), isFalse, reason: id);
      }
    });

    test('deployments that answer in other media are left out', () {
      final list = azureFoundryDeploymentsFrom({
        'data': [
          {'id': 'gpt-4.1-mini', 'model': 'gpt-4.1-mini'},
          {'id': 'Kimi-K2.6', 'model': 'Kimi-K2.6'},
          {'id': 'voice', 'model': 'gpt-4o-mini-tts'},
          {'id': 'live', 'model': 'gpt-realtime'},
          {'id': 'pictures', 'model': 'gpt-image-1'},
          {'id': 'clips', 'model': 'sora'},
        ],
      });
      expect(
          list, [('Kimi-K2.6', 'Kimi-K2.6'), ('gpt-4.1-mini', 'gpt-4.1-mini')]);
    });
  });

  group('catalogue', () {
    test('keeps chat models by their capabilities', () {
      final ids = azureFoundryCatalogFrom({
        'object': 'list',
        'data': [
          chat('gpt-4.1'),
          chat('Kimi-K2.6'),
          {
            'id': 'text-embedding-3-small',
            'capabilities': {'chat_completion': false, 'embeddings': true},
          },
          {
            'id': 'babbage-002',
            'capabilities': {'chat_completion': false, 'completion': true},
          },
          chat('gpt-4o-base', extra: {
            'capabilities': {'chat_completion': true, 'inference': false},
          }),
          chat('gpt-4o-audio-preview'),
          chat('gpt-image-1'),
        ],
      }, now: now);
      expect(ids, ['gpt-4.1', 'Kimi-K2.6']);
    });

    test('capabilities spelled as strings are read too', () {
      final ids = azureFoundryCatalogFrom({
        'value': [
          {
            'name': 'DeepSeek-V3.1',
            'capabilities': {'chatCompletion': 'true'},
          },
          {
            'name': 'Cohere-command-r',
            'capabilities': {'chatCompletion': 'false'},
          },
        ],
      }, now: now);
      expect(ids, ['DeepSeek-V3.1']);
    });

    test('without capabilities the name decides', () {
      final ids = azureFoundryCatalogFrom({
        'data': [
          {'id': 'gpt-5-mini', 'object': 'model', 'owned_by': 'system'},
          {'id': 'Llama-4-Maverick-17B-128E-Instruct-FP8'},
          {'id': 'text-embedding-ada-002'},
          {'id': 'gpt-5-codex'},
          {'id': 'o3-pro'},
          {'id': 'o3-deep-research'},
          {'id': 'computer-use-preview'},
          {'id': 'tts-hd'},
        ],
      }, now: now);
      expect(ids, ['gpt-5-mini', 'Llama-4-Maverick-17B-128E-Instruct-FP8']);
    });

    test('drops retired models and ones past their deprecation date', () {
      final ids = azureFoundryCatalogFrom({
        'data': [
          chat('gpt-4o', extra: {
            'deprecation': {
              'inference': secs(DateTime.utc(2027, 3, 1)),
              'fine_tune': secs(DateTime.utc(2025, 1, 1)),
            },
          }),
          chat('gpt-35-turbo', extra: {
            'deprecation': {'inference': secs(DateTime.utc(2025, 2, 13))},
          }),
          chat('gpt-4-32k', extra: {'lifecycle_status': 'retired'}),
          chat('gpt-4', extra: {'lifecycle_status': 'deprecated'}),
          chat('o1-preview', extra: {
            'deprecation': {'inference': '2025-07-28T00:00:00Z'},
          }),
          chat('o1', extra: {
            'deprecation': {'inference': 'soon'}
          }),
          chat('broken', extra: {'status': 'failed'}),
          chat('gpt-4.1-nano', extra: {'lifecycle_status': 'preview'}),
        ],
      }, now: now);
      expect(ids, ['gpt-4.1-nano', 'gpt-4o', 'o1']);
    });

    test('collapses dated snapshots onto an undated alias', () {
      final ids = azureFoundryCatalogFrom({
        'data': [
          chat('gpt-4o'),
          chat('gpt-4o-2024-08-06'),
          chat('gpt-4o-2024-11-20'),
          chat('gpt-4.1-mini-2025-04-14'),
          chat('gpt-35-turbo-0125'),
          chat('GPT-35-Turbo'),
          chat('Mistral-Large-2411'),
        ],
      }, now: now);
      expect(ids, [
        'GPT-35-Turbo',
        'gpt-4.1-mini-2025-04-14',
        'gpt-4o',
        'Mistral-Large-2411',
      ]);
      expect(azureUndatedModelName('gpt-4.1-2025-04-14'), 'gpt-4.1');
      expect(azureUndatedModelName('gpt-35-turbo-0125'), 'gpt-35-turbo');
      expect(azureUndatedModelName('Kimi-K2.6'), 'Kimi-K2.6');
    });

    test('unknown shapes give an empty list', () {
      for (final decoded in [
        null,
        'nope',
        42,
        {'data': 'x'},
        {
          'error': {'code': '401'}
        },
        {
          'data': [
            null,
            3,
            'gpt-4o',
            {'id': 7},
            {'id': 'bad id!'}
          ],
        },
      ]) {
        expect(azureFoundryCatalogFrom(decoded, now: now), isEmpty,
            reason: '$decoded');
      }
      expect(azureFoundryCatalogFrom([chat('gpt-4o')], now: now), ['gpt-4o']);
    });
  });

  group('picker list', () {
    test('deployments first, then the catalogue they do not serve', () {
      final list = azureFoundryPickerModels([
        ('gpt-4.1-mini', 'gpt-4.1-mini'),
        ('Kimi-K2.6', 'Kimi-K2.6'),
        ('mychat', 'gpt-4o-2024-11-20'),
        ('grok-4', null),
      ], [
        'gpt-4.1',
        'gpt-4.1-mini-2025-04-14',
        'gpt-4o',
        'kimi-k2.6',
        'GROK-4',
        'o4-mini',
        'DeepSeek-R1',
        'deepseek-r1',
      ]);
      expect([
        for (final m in list) (m.id, m.model, m.deployed)
      ], [
        ('gpt-4.1-mini', 'gpt-4.1-mini', true),
        ('Kimi-K2.6', 'Kimi-K2.6', true),
        ('mychat', 'gpt-4o-2024-11-20', true),
        ('grok-4', null, true),
        ('gpt-4.1', null, false),
        ('o4-mini', null, false),
        ('DeepSeek-R1', null, false),
      ]);
    });

    test('nothing deployed lists the whole catalogue as not deployed', () {
      final list = azureFoundryPickerModels(const [], ['gpt-4.1', 'o4-mini']);
      expect(list.every((m) => !m.deployed), isTrue);
      expect(list.map((m) => m.id), ['gpt-4.1', 'o4-mini']);
    });

    test('OpenAI-named models are priced by their OpenRouter id', () {
      expect(azureOpenRouterPriceId('GPT-4.1-mini'), 'openai/gpt-4.1-mini');
      expect(azureOpenRouterPriceId('gpt-35-turbo'), 'openai/gpt-3.5-turbo');
      expect(azureOpenRouterPriceId('o4-mini'), 'openai/o4-mini');
      expect(azureOpenRouterPriceId('Kimi-K2.6'), isNull);
    });
  });

  group('DeploymentNotFound', () {
    test('becomes a reason that says to deploy the model first', () {
      const body = '{"error":{"code":"DeploymentNotFound","message":"The API '
          'deployment for this resource does not exist. If you created the '
          'deployment within the last 5 minutes, please wait a moment and '
          'try again."}}';
      final reason = azureDeploymentNotFoundReason('o4-mini', 404, body)!;
      expect(reason, startsWith('HTTP 404'));
      expect(reason, contains('"o4-mini"'));
      expect(reason, contains('Models → Deploy'));
      expect(reason, contains('trial subscription'));
    });

    test('a 404 for an unknown model reads the same', () {
      expect(
          azureDeploymentNotFoundReason(
              'x', 404, '{"error":{"code":"model_not_found","message":"..."}}'),
          isNotNull);
    });

    test('other errors are left to the generic message', () {
      expect(
          azureDeploymentNotFoundReason('gpt-4.1-mini', 429,
              '{"error":{"code":"429","message":"Rate limit"}}'),
          isNull);
      expect(azureDeploymentNotFoundReason('gpt-4.1-mini', 404, ''), isNull);
      expect(
          azureDeploymentNotFoundReason(
              'gpt-4.1-mini', 401, '{"error":{"code":"401"}}'),
          isNull);
    });
  });
}
