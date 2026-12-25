import 'dart:convert';
import 'dart:io';

import 'package:luma_sync_server/agent_jobs.dart';
import 'package:luma_sync_server/ai_benchmark_store.dart';
import 'package:luma_sync_server/ai_mode_routing.dart';
import 'package:luma_sync_server/api.dart';
import 'package:luma_sync_server/asset_models.dart';
import 'package:luma_sync_server/benchmark_generate.dart';
import 'package:luma_sync_server/benchmark_prompts.dart';
import 'package:luma_sync_server/document_benchmarks.dart';
import 'package:luma_sync_server/tool_benchmarks.dart';
import 'package:luma_sync_server/benchmark_tasks.dart';
import 'package:test/test.dart';

import 'benchmark_task_answers.dart';

/// Covers the pure half of the dashboard's "Add benchmark": pulling the
/// page out of a model's reply, reading the stream, and naming the entry.
void main() {
  group('benchmarkProvidersFrom', () {
    Map<String, Object?> endpoint(String tag, String prompt, String out,
            {num discount = 0, Object? throughput}) =>
        {
          'provider_name': tag.split('/').first,
          'tag': tag,
          'quantization': 'fp8',
          'service_tier': null,
          'pricing': {
            'prompt': prompt,
            'completion': out,
            'input_cache_read': '0.00000001',
            'discount': discount,
          },
          'max_completion_tokens': 16384,
          'uptime_last_1d': 99.5,
          'throughput_last_30m': throughput,
          'supported_parameters': ['reasoning', 'max_tokens'],
          'status': 0,
        };

    test('reads per-million prices, cheapest output first', () {
      final rows = benchmarkProvidersFrom({
        'data': {
          'endpoints': [
            endpoint('wafer', '0.00000016', '0.0000005'),
            endpoint('deepinfra/fp8', '0.000000098', '0.000000294',
                discount: 0.51, throughput: {'p50': 64}),
          ],
        },
      });
      expect(rows.map((r) => r['tag']), ['deepinfra/fp8', 'wafer']);
      expect(rows.first['input'], closeTo(0.098, 1e-9));
      expect(rows.first['output'], closeTo(0.294, 1e-9));
      expect(rows.first['discount'], 0.51);
      expect(rows.first['throughput'], 64);
      expect(rows.first['maxOutput'], 16384);
      expect(rows.last['discount'], 0.0);
    });

    test('drops rows it cannot price or route to', () {
      final rows = benchmarkProvidersFrom({
        'data': {
          'endpoints': [
            endpoint('Bad Tag!', '0.1', '0.1'),
            {'tag': 'noprice', 'pricing': {}},
            'junk',
          ],
        },
      });
      expect(rows, isEmpty);
      expect(benchmarkProvidersFrom('not json'), isEmpty);
    });

    test('pins a run to the one provider', () {
      expect(benchmarkProviderRouting('deepinfra/fp8'), {
        'order': ['deepinfra/fp8'],
        'allow_fallbacks': false,
      });
    });
  });

  group('extractBenchmarkHtml', () {
    const page = '<!DOCTYPE html><html><body><canvas></canvas></body></html>';

    test('takes a bare page as is', () {
      expect(extractBenchmarkHtml(page), page);
    });

    test('drops chatter around the page', () {
      expect(extractBenchmarkHtml('Here you go!\n\n$page\n\nEnjoy.'), page);
    });

    test('prefers the longest fenced page', () {
      final reply = 'Snippet:\n```js\nconst a = 1;\n```\n'
          'Full page:\n```html\n$page\n```\nDone.';
      expect(extractBenchmarkHtml(reply), page);
    });

    test('ignores a think block that quotes html', () {
      final reply = '<think>maybe <html> like this</think>$page';
      expect(extractBenchmarkHtml(reply), page);
    });

    test('skips a draft page before an unopened </think>', () {
      final reply = '<!DOCTYPE html><html>draft</html>\nNot done yet.</think>'
          '$page';
      expect(extractBenchmarkHtml(reply), page);
    });

    test('keeps a page cut off before </html>, flagged incomplete', () {
      const cut = '<!doctype html><html><body><script>let x = 1';
      final got = extractBenchmarkHtml('Sure:\n$cut');
      expect(got, cut);
      expect(benchmarkHtmlComplete(got!), isFalse);
      expect(benchmarkHtmlComplete(page), isTrue);
    });

    test('null when there is no page at all', () {
      expect(extractBenchmarkHtml('I cannot help with that.'), isNull);
    });
  });

  group('ChatStreamAccumulator', () {
    test('collects content, reasoning, usage and finish reason', () {
      final acc = ChatStreamAccumulator();
      for (final line in [
        ': OPENROUTER PROCESSING',
        'data: {"choices":[{"delta":{"reasoning":"hmm"}}]}',
        'data: {"choices":[{"delta":{"content":"<html>"}}]}',
        '',
        'data: {"choices":[{"delta":{"content":"</html>"},"finish_reason":"stop"}]}',
        'data: {"choices":[],"usage":{"total_tokens":1234}}',
        'data: [DONE]',
      ]) {
        acc.addLine(line);
      }
      expect(acc.content, '<html></html>');
      expect(acc.reasoningChars, 3);
      expect(acc.finishReason, 'stop');
      expect(acc.tokens, 1234);
      expect(acc.done, isTrue);
    });

    test('reads Google-style reasoning_content and mid-stream errors', () {
      final acc = ChatStreamAccumulator()
        ..addLine('data: {"choices":[{"delta":{"reasoning_content":"ab"}}]}')
        ..addLine('data: {"error":{"message":"Rate limited"}}')
        ..addLine('data: not json');
      expect(acc.reasoningChars, 2);
      expect(acc.error, 'Rate limited');
      expect(acc.content, isEmpty);
    });
  });

  group('naming', () {
    test('display name drops the company prefix and adds the effort', () {
      expect(benchmarkDisplayName('Anthropic: Claude Sonnet 5.5', 'high'),
          'Claude Sonnet 5.5 (High)');
      expect(benchmarkDisplayName('gemini-3-pro', ''), 'gemini-3-pro');
      expect(benchmarkDisplayName('Grok 5', 'none'), 'Grok 5');
      expect(benchmarkDisplayName('DeepSeek V4.1 Flash (Freebuff)', 'max'),
          'DeepSeek V4.1 Flash (Freebuff) (Max)');
    });

    test('tested key ignores case, hyphens, spacing and brackets', () {
      final key = benchmarkTestedKey('pagoda', 'GPT-4.1 Mini');
      expect(benchmarkTestedKey('pagoda', 'gpt-4.1-mini'), key);
      expect(benchmarkTestedKey('pagoda', ' GPT 4.1  mini '), key);
      expect(benchmarkTestedKey('pagoda', 'GPT 5.6 Sol (XHigh)'),
          benchmarkTestedKey('pagoda', 'gpt 5.6 sol xhigh'));
      expect(benchmarkTestedKey('pagoda', 'GPT-4.1 Nano'), isNot(key));
      expect(benchmarkTestedKey('lego', 'GPT-4.1 Mini'), isNot(key));
      expect(benchmarkTestedKey('pagoda', 'GPT 41 Mini'), isNot(key));
    });

    test('tested key treats one model on two keys as one contestant', () {
      String k(String n) => benchmarkTestedKey('pagoda', n);
      expect(k('glm-4.5 (High)'), k('GLM 4.5 (High)'));
      expect(k('@cf/openai/gpt-oss-20b'), k('gpt-oss-20b'));
      expect(k('Llama 3.3 70B Instruct FP8 Fast'), k('Llama 3.3 70B'));
      expect(k('llama-3.3-70b-versatile'), k('Llama 3.3 70B Instruct'));
      expect(k('Gemma 3 12B IT'), k('gemma-3-12b'));
      expect(k('claude-sonnet-4-5-20250929'), k('Claude Sonnet 4.5'));
      expect(k('command-a-03-2025'), k('Command A'));
      expect(k('gpt-oss:120b-cloud'), k('gpt-oss-120b'));
      expect(k('Llama 3.3 70B Instruct (free)'), k('Llama 3.3 70B'));
      expect(k('GLM 5.3 (free) (High)'), k('Z.ai: GLM 5.3 (High)'));
      expect(k('Opus 5.5 (Xhigh)'), k('Anthropic: Claude Opus 5.5 (Xhigh)'));
      expect(k('GLM 5.3 Flash (TEE)'), k('GLM 5.3 Flash'));
      expect(k('flint-v1.1:free (Low)'), k('Flint 1.1 (Low)'));
      expect(k('GLM 4.5 (High)'), isNot(k('GLM 4.5 (Low)')));
      expect(k('GLM 4.5 Air'), isNot(k('GLM 4.5')));
      expect(k('gemma-3-4b'), isNot(k('Gemma 3.4B')));
      expect(k('Qwen3 235B A22B 2507'), isNot(k('Qwen3 235B A22B')));
      expect(k('Opus 5.5 / Ultra'), isNot(k('Ultra')));
    });

    test('tested key counts an agent run as its model', () {
      String k(String n) => benchmarkTestedKey('pagoda', n);
      expect(k('mimo-v2.6-flash-free (OpenCode) (Xhigh)'),
          k('Xiaomi: MiMo-V2.6-Flash (Xhigh)'));
      expect(k('DeepSeek V4.1 Flash (Freebuff)'),
          k('deepseek-v4.1-flash-free (OpenCode)'));
      expect(k('mimo-v2.6-flash-free (OpenCode) (Low)'),
          isNot(k('MiMo-V2.6-Flash (Xhigh)')));
      expect(k('Default (Kimi CLI)'), isNot(k('Default (Cline)')));
      expect(k('Default (Kimi CLI) (Low)'), isNot(k('Default (Cline) (Low)')));
      for (final name in kAgentHarnessNames.values) {
        expect(k('glm-4.5 ($name)'), k('GLM 4.5'));
      }
    });

    test('the dashboard strips every harness name too', () {
      final script =
          File('lib/api_benchmark_generate.dart').readAsStringSync();
      final names =
          kAgentHarnessNames.values.map((n) => n.toLowerCase()).join('|');
      expect(script, contains('MODEL_KEY_HARNESS = /\\((?:$names)\\)/g'));
    });

    test('model key matches OpenRouter ids to hosted ids', () {
      expect(benchmarkModelKey('@cf/meta/llama-3.2-11b-vision-instruct'),
          benchmarkModelKey('meta-llama/llama-3.2-11b-vision-instruct'));
      expect(benchmarkModelKey('@cf/zai-org/glm-4.7-flash'),
          benchmarkModelKey('z-ai/glm-4.7-flash'));
      expect(benchmarkModelKey('meta-llama/llama-3.3-70b-instruct:free'),
          benchmarkModelKey('meta-llama/llama-3.3-70b-instruct'));
    });

    test('hosted ids get readable names', () {
      expect(benchmarkModelDisplayName('@cf/meta/llama-3.2-11b-vision-instruct'),
          'Llama 3.2 11B Vision Instruct');
      expect(benchmarkModelDisplayName('@cf/openai/gpt-oss-20b'),
          'GPT OSS 20B');
      expect(benchmarkModelDisplayName('@cf/qwen/qwen2.5-coder-32b-instruct'),
          'Qwen2.5 Coder 32B Instruct');
      expect(benchmarkModelDisplayName('@cf/mistral/mistral-7b-instruct-v0.2-lora'),
          'Mistral 7B Instruct v0.2 LoRA');
      expect(benchmarkModelDisplayName('@cf/meta/llama-4-scout-17b-16e-instruct'),
          'Llama 4 Scout 17B 16E Instruct');
      expect(benchmarkModelDisplayName('deepseek-ai/DeepSeek-V3.1'),
          'DeepSeek V3.1');
    });

    test('vendor comes from the key or the OpenRouter id', () {
      const known = {'anthropic', 'google', 'mistralai', 'x-ai'};
      expect(benchmarkVendorFor(AiUpstream.openrouter, 'x-ai/grok-5', known),
          'x-ai');
      expect(
          benchmarkVendorFor(AiUpstream.openrouter, 'acme/thing', known), '');
      expect(benchmarkVendorFor(AiUpstream.google, 'gemini-3-pro', known),
          'google');
      expect(benchmarkVendorFor(AiUpstream.mistral, 'mistral-large', known),
          'mistralai');
    });

    test('OpenAI and Ollama keys name the company too', () {
      const known = {'openai', 'qwen', 'moonshotai'};
      expect(benchmarkVendorFor(AiUpstream.openai, 'gpt-5.1', known), 'openai');
      expect(benchmarkVendorFor(AiUpstream.ollama, 'gpt-oss:120b', known),
          'openai');
      expect(benchmarkVendorFor(AiUpstream.ollama, 'qwen3-coder:480b', known),
          'qwen');
      expect(benchmarkVendorFor(AiUpstream.ollama, 'kimi-k2:1t', known),
          'moonshotai');
      expect(benchmarkVendorFor(AiUpstream.ollama, 'glm-4.6', known), '');
    });
  });

  group('benchmark-only upstreams', () {
    test('OpenAI and Ollama never serve a mode', () {
      expect(AiUpstream.modeUpstreams,
          [AiUpstream.google, AiUpstream.openrouter]);
      expect(AiUpstream.parse('openai'), isNull);
      expect(AiUpstream.parse('ollama'), isNull);
      expect(AiUpstream.parseAny('openai'), AiUpstream.openai);
      expect(AiUpstream.parseAny('ollama'), AiUpstream.ollama);
      expect(AiUpstream.parse('openrouter'), AiUpstream.openrouter);
    });

    test('Azure AI Foundry is benchmark-only too', () {
      expect(AiUpstream.parse('azure'), isNull);
      expect(AiUpstream.parseAny('azure'), AiUpstream.azure);
      expect(AiUpstream.modeUpstreams, isNot(contains(AiUpstream.azure)));
      expect(benchmarkModelIsFree(AiUpstream.azure, 'gpt-5-mini'), isNull);
    });

    test('an Azure endpoint becomes the resource\'s OpenAI v1 base', () {
      const base = 'https://luma-res.services.ai.azure.com/openai/v1';
      expect(
          azureFoundryBaseUrl('https://luma-res.services.ai.azure.com'), base);
      expect(
          azureFoundryBaseUrl(
              ' https://Luma-Res.services.ai.azure.com/api/projects/p1/ '),
          base);
      expect(
          azureFoundryBaseUrl('https://x.openai.azure.com/openai/deployments/'
              'gpt-4o/chat/completions?api-version=2024-10-21'),
          'https://x.openai.azure.com/openai/v1');
      expect(azureFoundryBaseUrl('http://x.openai.azure.com'), isNull);
      expect(azureFoundryBaseUrl(''), isNull);
      expect(azureFoundryBaseUrl(null), isNull);
    });

    test('Azure deployments keep chat models and the listed extras', () {
      final list = azureFoundryDeploymentsFrom({
        'data': [
          {'id': 'gpt5mini', 'model': 'gpt-5-mini', 'status': 'succeeded'},
          {'id': 'DeepSeek-V3.1', 'model': 'DeepSeek-V3.1'},
          {'id': 'embed', 'model': 'text-embedding-3-large'},
          {'id': 'busy', 'model': 'gpt-4.1', 'status': 'creating'},
          {'id': 'bad id!', 'model': 'gpt-4o'},
        ],
      }, extra: [
        'grok-4',
        'gpt5mini'
      ]);
      expect(list, [
        ('DeepSeek-V3.1', 'DeepSeek-V3.1'),
        ('gpt5mini', 'gpt-5-mini'),
        ('grok-4', null),
      ]);
      expect(azureFoundryDeploymentsFrom(null, extra: ['a']), [('a', null)]);
    });

    test('Kimi-K2.6 on Azure stays inside its per-minute quota', () {
      expect(azureRateCappedMaxTokens('Kimi-K2.6', 64000, 3000), 18500);
      expect(azureRateCappedMaxTokens('kimi-k2.6', 8000, 3000), 8000);
      expect(azureRateCappedMaxTokens('Kimi-K2.6', 64000, 90000), 1000);
      expect(azureRateCappedMaxTokens('gpt-4.1-mini', 64000, 3000), isNull);
      // Cohere refuses a cap over its own 8,192-token output maximum.
      expect(azureRateCappedMaxTokens('cohere-command-a', 64000, 3000), 8192);
      expect(azureRateCappedMaxTokens('cohere-command-a', 4000, 3000), 4000);
      expect(azureOutputCapped('Cohere-Command-A', 18469), 8192);
      expect(azureOutputCapped('gpt-4.1-mini', 18469), 18469);
    });

    test('Azure deployments name their company', () {
      const known = {'openai', 'deepseek', 'x-ai', 'microsoft', 'cohere'};
      expect(
          benchmarkVendorFor(AiUpstream.azure, 'gpt-5-mini', known), 'openai');
      expect(benchmarkVendorFor(AiUpstream.azure, 'DeepSeek-R1', known),
          'deepseek');
      expect(benchmarkVendorFor(AiUpstream.azure, 'grok-4', known), 'x-ai');
      expect(benchmarkVendorFor(AiUpstream.azure, 'Phi-4', known), 'microsoft');
      expect(benchmarkVendorFor(AiUpstream.azure, 'cohere-command-a', known),
          'cohere');
      expect(benchmarkVendorFor(AiUpstream.azure, 'command-r-plus', known),
          'cohere');
      expect(benchmarkVendorFor(AiUpstream.azure, 'my-deploy', known), '');
    });

    test('OpenAI model list keeps only chat models', () {
      final ids = benchmarkUpstreamModelIds(AiUpstream.openai, {
        'object': 'list',
        'data': [
          for (final id in [
            'gpt-5.1',
            'gpt-5.1-2025-11-13',
            'gpt-4.1-2025-04-14',
            'o3',
            'o3-pro',
            'gpt-5-pro',
            'gpt-5-codex',
            'gpt-4o-audio-preview',
            'gpt-4o-mini-tts',
            'gpt-image-1',
            'text-embedding-3-large',
            'whisper-1',
            'dall-e-3',
            'omni-moderation-latest',
            'gpt-4o-search-preview',
            'chatgpt-4o-latest',
          ])
            {'id': id, 'object': 'model'},
        ],
      });
      expect(ids, ['chatgpt-4o-latest', 'gpt-4.1-2025-04-14', 'gpt-5.1', 'o3']);
    });

    test('free models per key', () {
      bool? free(AiUpstream u, String id) => benchmarkModelIsFree(u, id);
      expect(free(AiUpstream.openrouter, 'x-ai/grok-5'), isNull);

      expect(free(AiUpstream.google, 'gemini-flash-latest'), isTrue);
      expect(free(AiUpstream.google, 'gemini-2.5-flash-lite'), isTrue);
      expect(free(AiUpstream.google, 'gemma-3-27b-it'), isTrue);
      expect(free(AiUpstream.google, 'gemini-2.5-pro'), isFalse);
      expect(free(AiUpstream.google, 'gemini-3-pro-preview'), isFalse);
      expect(free(AiUpstream.google, 'gemini-pro-latest'), isFalse);
      expect(free(AiUpstream.google, 'gemini-2.5-flash-image'), isFalse);
      // Free tier per Google's pricing page.
      for (final id in [
        'gemini-4-hydrogen',
        'gemini-3.8-flash',
        'gemini-3.6-flash',
        'gemini-3.5-flash-lite',
        'gemini-3.1-flash-lite',
        'gemini-3-flash-preview',
        'gemini-3.8-flash-tts',
      ]) {
        expect(free(AiUpstream.google, id), isTrue, reason: id);
      }
      // Paid only, including the codenamed ones a pattern can't spot.
      for (final id in [
        'gemini-4-carbon',
        'gemini-4-neon',
        'gemini-4-argon',
        'gemini-3.1-pro-preview',
        'gemini-3.1-pro-preview-customtools',
        'gemini-nano-banana-2.1',
        'gemini-3.1-flash-image',
        'gemini-3.1-flash-lite-image',
        'gemini-omni-1.2-flash',
        'lyria-3.5',
        'genie-4',
        'gemini-5-something-new',
      ]) {
        expect(free(AiUpstream.google, id), isFalse, reason: id);
      }

      expect(free(AiUpstream.mistral, 'mistral-small-latest'), isTrue);
      expect(free(AiUpstream.mistral, 'ministral-8b-latest'), isTrue);
      expect(free(AiUpstream.mistral, 'open-mistral-nemo'), isTrue);
      expect(free(AiUpstream.mistral, 'mistral-large-latest'), isFalse);
      expect(free(AiUpstream.mistral, 'magistral-medium-2509'), isFalse);

      expect(free(AiUpstream.openai, 'gpt-5-mini'), isTrue);
      expect(free(AiUpstream.openai, 'gpt-4.1-nano-2025-04-14'), isTrue);
      expect(free(AiUpstream.openai, 'o4-mini'), isTrue);
      expect(free(AiUpstream.openai, 'gpt-5.6-terra'), isFalse);
      expect(free(AiUpstream.openai, 'gpt-5.6-luna'), isFalse);
      expect(free(AiUpstream.openai, 'gpt-5.4-mini-2026-03-17'), isTrue);
      expect(free(AiUpstream.openai, 'o3-mini'), isTrue);
      expect(free(AiUpstream.openai, 'gpt-5.1'), isTrue);
      expect(free(AiUpstream.openai, 'gpt-5.4-2026-03-05'), isTrue);
      expect(free(AiUpstream.openai, 'gpt-4o'), isTrue);
      expect(free(AiUpstream.openai, 'o3'), isTrue);
      expect(free(AiUpstream.openai, 'gpt-5.1-mini'), isFalse);
      expect(free(AiUpstream.openai, 'gpt-5.5'), isFalse);
      expect(free(AiUpstream.openai, 'gpt-6.1-sol'), isFalse);
      expect(free(AiUpstream.openai, 'o3-pro'), isFalse);

      // Ollama lists every model: no free/paid split.
      expect(free(AiUpstream.ollama, 'gpt-oss:20b'), isNull);
      expect(free(AiUpstream.ollama, 'deepseek-v3.1:671b'), isNull);
    });

    test('Ollama model list reads both reply shapes', () {
      expect(
          benchmarkUpstreamModelIds(AiUpstream.ollama, {
            'data': [
              {'id': 'qwen3-coder:480b'},
              {'id': 'gpt-oss:120b'},
            ]
          }),
          ['gpt-oss:120b', 'qwen3-coder:480b']);
      expect(
          benchmarkUpstreamModelIds(AiUpstream.ollama, {
            'models': [
              {'name': 'deepseek-v3.1:671b', 'model': 'deepseek-v3.1:671b'},
            ]
          }),
          ['deepseek-v3.1:671b']);
      expect(benchmarkUpstreamModelIds(AiUpstream.ollama, 'nope'), isEmpty);
    });

    test('the newer benchmark keys never serve a mode', () {
      for (final u in [
        AiUpstream.kado,
        AiUpstream.zai,
        AiUpstream.cloudflare,
        AiUpstream.groq,
        AiUpstream.cohere,
        AiUpstream.huggingface,
        AiUpstream.nvidia,
        AiUpstream.commandcode,
      ]) {
        expect(AiUpstream.parse(u.name), isNull, reason: u.name);
        expect(AiUpstream.parseAny(u.name), u, reason: u.name);
        expect(u.servesModes, isFalse, reason: u.name);
      }
    });

    test('each newer key tags its free models', () {
      bool? free(AiUpstream u, String id) => benchmarkModelIsFree(u, id);
      expect(free(AiUpstream.kado, 'kado'), isTrue);
      expect(free(AiUpstream.kado, 'kado-overflow'), isTrue);
      expect(free(AiUpstream.kado, 'gpt-5.5'), isFalse);

      expect(free(AiUpstream.zai, 'glm-4.7-flash'), isTrue);
      expect(free(AiUpstream.zai, 'glm-4.5-flash'), isTrue);
      expect(free(AiUpstream.zai, 'glm-4.6v-flash'), isTrue);
      expect(free(AiUpstream.zai, 'glm-5.3-flash'), isFalse);
      expect(free(AiUpstream.zai, 'glm-4.7-flashx'), isFalse);
      expect(free(AiUpstream.zai, 'glm-5.4'), isFalse);

      expect(free(AiUpstream.cloudflare, '@cf/meta/llama-3.3-70b-instruct-fp8-fast'),
          isTrue);
      expect(free(AiUpstream.cloudflare, '@cf/openai/gpt-oss-120b'), isTrue);
      expect(free(AiUpstream.cloudflare, '@cf/zai-org/glm-4.7-flash'), isTrue);
      expect(free(AiUpstream.cloudflare, '@cf/moonshotai/kimi-k2-instruct'),
          isTrue);
      expect(free(AiUpstream.cloudflare,
          '@cf/deepseek-ai/deepseek-r1-distill-qwen-32b'), isTrue);
      for (final id in [
        '@cf/moonshotai/kimi-k2.6',
        '@cf/moonshotai/kimi-k2.7-code',
        '@cf/zai-org/glm-5.2',
        '@cf/zai-org/glm-5.3-flash',
        '@cf/deepseek-ai/deepseek-v4-flash-0731',
        '@cf/deepseek-ai/deepseek-v4.1-flash-1017',
        '@cf/deepseek-ai/deepseek-v4-pro-0813',
        '@cf/thinkingmachines/inkling-2-small',
      ]) {
        expect(free(AiUpstream.cloudflare, id), isFalse, reason: id);
      }

      expect(free(AiUpstream.groq, 'openai/gpt-oss-120b'), isTrue);
      expect(free(AiUpstream.cohere, 'command-a-03-2025'), isTrue);
      expect(free(AiUpstream.nvidia, 'meta/llama-3.3-70b-instruct'), isTrue);
      // Hugging Face bills every call to credits: no split, no tag.
      expect(free(AiUpstream.huggingface, 'deepseek-ai/DeepSeek-V4'), isNull);
    });

    test('newer keys read their model lists', () {
      expect(
          benchmarkUpstreamModelIds(AiUpstream.cohere, {
            'models': [
              {'name': 'command-a-03-2025', 'endpoints': ['chat']},
              {'name': 'command-r-old', 'is_deprecated': true},
            ]
          }),
          ['command-a-03-2025']);
      expect(
          benchmarkUpstreamModelIds(AiUpstream.cloudflare, {
            'success': true,
            'result': [
              {
                'id': '9b9c87c6-d4b7-494c-b177-87feab5904db',
                'name': '@cf/meta/llama-3.1-8b-instruct',
              },
            ]
          }),
          ['@cf/meta/llama-3.1-8b-instruct']);
      expect(
          benchmarkUpstreamModelIds(AiUpstream.groq, {
            'data': [
              {'id': 'llama-3.3-70b-versatile'},
              {'id': 'whisper-large-v3'},
              {'id': 'meta-llama/llama-prompt-guard-2-86m'},
              {'id': 'canopylabs/orpheus-v1-english'},
              {'id': 'openai/gpt-oss-120b'},
            ]
          }),
          ['llama-3.3-70b-versatile', 'openai/gpt-oss-120b']);
      expect(
          benchmarkUpstreamModelIds(AiUpstream.nvidia, {
            'data': [
              {'id': 'nvidia/nv-embedqa-e5-v5'},
              {'id': 'nvidia/llama-3.1-nemoguard-8b-content-safety'},
              {'id': 'deepseek-ai/deepseek-v4-pro'},
            ]
          }),
          ['deepseek-ai/deepseek-v4-pro']);
    });

    test('newer keys name the company', () {
      const known = {'meta-llama', 'deepseek', 'z-ai', 'openai', 'qwen', 'cohere'};
      expect(benchmarkVendorFor(AiUpstream.kado, 'kado', known), 'deepseek');
      expect(benchmarkVendorFor(AiUpstream.zai, 'glm-4.7-flash', known), 'z-ai');
      expect(benchmarkVendorFor(AiUpstream.cohere, 'command-a', known), 'cohere');
      expect(
          benchmarkVendorFor(
              AiUpstream.cloudflare, '@cf/meta/llama-3.1-8b-instruct', known),
          'meta-llama');
      expect(
          benchmarkVendorFor(
              AiUpstream.cloudflare, '@cf/zai-org/glm-4.7-flash', known),
          'z-ai');
      expect(
          benchmarkVendorFor(
              AiUpstream.huggingface, 'deepseek-ai/DeepSeek-V4', known),
          'deepseek');
      expect(benchmarkVendorFor(AiUpstream.groq, 'llama-3.3-70b-versatile', known),
          'meta-llama');
      expect(benchmarkVendorFor(AiUpstream.nvidia, 'openai/gpt-oss-120b', known),
          'openai');
      expect(benchmarkVendorFor(AiUpstream.nvidia, 'acme/thing', known), '');
    });

    group('Command Code', () {
      test('lists only models its chat completions serve', () {
        expect(
            benchmarkUpstreamModelIds(AiUpstream.commandcode, {
              'data': [
                {
                  'id': 'deepseek/deepseek-v4.1-flash',
                  'supported_endpoints': ['/messages', '/chat/completions'],
                },
                {'id': 'gpt-5.5', 'supported_endpoints': ['chat_completions']},
                {'id': 'moonshotai/Kimi-K3', 'supported_endpoints': ['/messages']},
                {'id': 'claude-sonnet-5-5'},
                {'id': 'flint-v1.1:free'},
              ]
            }),
            ['deepseek/deepseek-v4.1-flash', 'flint-v1.1:free', 'gpt-5.5']);
      });

      test('tags only the :free models free', () {
        expect(benchmarkModelIsFree(AiUpstream.commandcode, 'flint-v1.1:free'),
            isTrue);
        expect(
            benchmarkModelIsFree(
                AiUpstream.commandcode, 'deepseek/deepseek-v4-flash'),
            isFalse);
      });

      test('names the company from bare and vendor/model ids', () {
        const known = {'openai', 'anthropic', 'x-ai', 'z-ai', 'moonshotai'};
        expect(benchmarkVendorFor(AiUpstream.commandcode, 'gpt-5.5', known),
            'openai');
        expect(benchmarkVendorFor(AiUpstream.commandcode, 'grok-4.7', known),
            'x-ai');
        expect(
            benchmarkVendorFor(AiUpstream.commandcode, 'xai/grok-4.7', known),
            'x-ai');
        expect(
            benchmarkVendorFor(AiUpstream.commandcode, 'zai-org/GLM-5.2', known),
            'z-ai');
        expect(
            benchmarkVendorFor(
                AiUpstream.commandcode, 'moonshotai/Kimi-K3', known),
            'moonshotai');
        expect(benchmarkVendorFor(AiUpstream.commandcode, 'typesafe/jev', known),
            '');
      });

      test('reads its key from LUMA_COMMAND_CODE_API_KEY', () {
        final config = ServerConfig.fromEnvironment(
            const {'LUMA_COMMAND_CODE_API_KEY': ' cmd-key '});
        expect(config.aiUpstreamKey(AiUpstream.commandcode), 'cmd-key');
        expect(config.benchmarkAiUpstreams, contains(AiUpstream.commandcode));
        expect(config.aiUpstreamEndpoint(AiUpstream.commandcode),
            'https://api.commandcode.ai/provider/v1/chat/completions');
        expect(config.aiUpstreamAuthHeader(AiUpstream.commandcode).value,
            'Bearer cmd-key');
        expect(
            ServerConfig.fromEnvironment(const {}).benchmarkAiUpstreams,
            isNot(contains(AiUpstream.commandcode)));
      });
    });

    test('Cloudflare needs both its token and a valid account id', () {
      expect(cloudflareAccountIdFrom(' 0123456789ABCDEF0123456789abcdef '),
          '0123456789abcdef0123456789abcdef');
      expect(cloudflareAccountIdFrom('../x'), isNull);
      expect(cloudflareAccountIdFrom(''), isNull);
      expect(benchmarkUpstreamBodyExtras(AiUpstream.kado),
          {'safety_identifier': 'luma-benchmark'});
      expect(benchmarkUpstreamBodyExtras(AiUpstream.groq), isEmpty);
    });

    test('scene id matches the upload dialog and never reuses an id', () {
      expect(benchmarkSceneId('pagoda', 'Sonnet 5.5 (High)', 'high', {}),
          'pagoda_sonnet_55_high');
      expect(
          benchmarkSceneId('engine', 'Sonnet 5.5 (High)', 'high',
              {'engine_sonnet_55_high', 'engine_sonnet_55_high_2'}),
          'engine_sonnet_55_high_3');
      expect(benchmarkSceneId('pc', 'Grok 5', '', {}), 'pc_grok_5');
      expect(benchmarkSceneId('pc', 'Grok 5', 'none', {}), 'pc_grok_5');
    });

    test('generated ids and names pass the store\'s own validation', () {
      for (final kind in kBenchmarkPrompts.keys) {
        final name = benchmarkDisplayName('OpenAI: GPT-6.1 Sol', 'xhigh');
        final id = benchmarkSceneId(kind, name, 'xhigh', {});
        expect(
          () => AiBenchmarkStore.validateUpload(
            kind: kind,
            id: id,
            model: name,
            vendor: 'openai',
            description: 'x',
            bytes: null,
          ),
          returnsNormally,
          reason: id,
        );
      }
    });
  });

  group('prompts', () {
    test('landing page brief exceeds 3000 characters and allows scrolling', () {
      const kind = 'website_landing_page';
      expect(kBenchmarkPrompts[kind]!.prompt.trim().length, greaterThan(3000));
      final prompt = benchmarkPromptFor(kind);
      expect(prompt, contains('entire website must be coffee related'));
      expect(prompt, contains('Ember & Bean'));
      expect(prompt, contains('roast selector'));
      expect(prompt, isNot(contains('Forma')));
      expect(prompt, contains('normal vertical document scrolling'));
      expect(prompt, isNot(contains('no page scrollbars')));
      expect(prompt, contains('320 CSS pixels'));
      expect(benchmarkPromptFor('pagoda'), contains('no page scrollbars'));
    });

    test('website briefs scroll like a document', () {
      for (final kind in kBenchmarkWebsiteKinds) {
        final prompt = benchmarkPromptFor(kind);
        expect(prompt, contains('normal vertical document scrolling'),
            reason: kind);
        expect(prompt, isNot(contains('no page scrollbars')), reason: kind);
      }
    });

    test('the luma website may be plain HTML and quotes the real plans', () {
      const kind = 'website_luma';
      final prompt = benchmarkPromptFor(kind);
      expect(prompt, contains('It is the only ad.'));
      expect(prompt, contains('Core, free: sync up to 3 features, 5 MB'));
      expect(prompt, contains('Orbit, \$4: sync up to 5 features, 15 MB'));
      expect(prompt, contains('Nova, \$8: sync everything, 30 MB'));
      expect(
        () => AiBenchmarkStore.validateUpload(
          kind: kind,
          id: '${kind}_demo',
          model: 'Demo',
          vendor: '',
          description: '',
          bytes: utf8.encode('<!doctype html><main><h1>luma</h1></main>'),
        ),
        returnsNormally,
      );
    });

    test('a butterfly knife run is dealt a lot from its scene id', () {
      const kind = 'butterfly_knife';
      final prompt = benchmarkPromptFor(kind);
      expect(prompt, contains('No lot was dealt for this run'));
      expect(benchmarkDealsLot(kind), isTrue);
      expect(benchmarkDealsLot('pagoda'), isFalse);

      final dealt = benchmarkPromptWithLot(kind, prompt, 'butterfly_knife_x');
      expect(dealt, isNot(contains('No lot was dealt')));
      expect(dealt, contains(butterflyDesignLot('butterfly_knife_x')));
      expect(dealt.trimRight(), endsWith('breaks it.'));
      expect(benchmarkPromptWithLot(kind, prompt, 'butterfly_knife_x'), dealt);
      expect(benchmarkPromptWithLot('pagoda', prompt, 'x'), prompt);
      expect(
          benchmarkPromptWithLot(kind, 'my own prompt', 'x'), 'my own prompt');

      for (final line in [
        'PALETTE AND FINISH',
        'BLADE',
        'HANDLES',
        'LATCH',
        'THEME',
        'STAGE',
        'PIVOTS AND SOUND',
      ]) {
        expect(butterflyDesignLot('a'), contains('- $line: '));
      }
      final palettes = {
        for (var i = 0; i < 40; i++)
          butterflyDesignLot('butterfly_knife_model_$i').split('\n').first,
      };
      expect(palettes.length, greaterThan(8));
    });

    test('every test has a prompt ending in the output contract', () {
      for (final kind in kBenchmarkPrompts.keys) {
        expect(AiBenchmarkStore.kinds, contains(kind));
        // These deliver through tools, not in their reply.
        if (toolBenchmarks.containsKey(kind)) continue;
        final p = benchmarkPromptFor(kind);
        expect(p, contains('<!DOCTYPE html>'));
        expect(
            p.trimRight(),
            endsWith(documentBenchmarks.containsKey(kind)
                ? documentOutputContract(kind).trimRight()
                : benchmarkTasks.containsKey(kind)
                ? benchmarkTaskOutputContract.trimRight()
                : kind == 'cathedral'
                ? kCathedralOutputContract.trimRight()
                : 'breaks it.'));
      }
    });

    test('the exported prompt files match the prompts', () {
      final dir = Directory('benchmarks/prompts');
      final files = benchmarkPromptFiles();
      expect(
          files.keys, containsAll(kBenchmarkPrompts.keys.map((k) => '$k.md')));
      for (final e in files.entries) {
        final file = File('${dir.path}/${e.key}');
        expect(file.existsSync(), isTrue,
            reason: 'run `dart run tool/export_benchmark_prompts.dart`');
        expect(file.readAsStringSync().replaceAll('\r\n', '\n'), e.value,
            reason: '${e.key} is stale: run '
                '`dart run tool/export_benchmark_prompts.dart`');
      }
      for (final kind in kBenchmarkPrompts.keys) {
        final copy = File('../info/Prompts/$kind.txt');
        expect(copy.existsSync(), isTrue,
            reason: 'run `dart run tool/export_benchmark_prompts.dart`');
        expect(copy.readAsStringSync().replaceAll('\r\n', '\n'),
            files['$kind.md'],
            reason: 'info/Prompts/$kind.txt is stale: run '
                '`dart run tool/export_benchmark_prompts.dart`');
      }
    });

    test('SVG scene tests may not use a canvas',
        () {
      for (final kind in ['world_timeline', 'cyberpunk_svg']) {
        expect(benchmarkPromptFor(kind), contains('Do NOT use <canvas>'),
            reason: kind);
        expect(
          () => AiBenchmarkStore.validateUpload(
            kind: kind,
            id: '${kind}_demo',
            model: 'Demo',
            vendor: '',
            description: '',
            bytes: utf8.encode('<!doctype html><svg><path d="M0 0"/></svg>'),
          ),
          returnsNormally,
          reason: kind,
        );
      }
      for (final kind in [
        'sports_car',
        'train_world',
        'fluid_sim',
        'galaxy',
        'cruise_port',
        'butterfly_knife',
        'motherboard_pcb',
        'lego_scene',
        'transport_hub',
        'minecraft_models',
        'fighter_jet',
        'weather_sim',
        'medieval_battle_film',
        'space_battle_film',
        'night_drive_film',
        'website_3d_showcase',
      ]) {
        expect(benchmarkPromptFor(kind), contains('three@0.160.0'));
        expect(
          () => AiBenchmarkStore.validateUpload(
            kind: kind,
            id: '${kind}_demo',
            model: 'Demo',
            vendor: '',
            description: '',
            bytes: utf8.encode('<!doctype html><p>No scene</p>'),
          ),
          throwsArgumentError,
          reason: kind,
        );
      }
    });

    test('the transport hub names every ship and place', () {
      final p = benchmarkPromptFor('transport_hub');
      for (final part in [
        'MSC Preziosa', 'MSC Grandiosa', 'Icon of the Seas', 'Rotterdam', //
        'Celebrity Edge', 'MSC Irina', 'MSC Gülsün', 'MSC Oscar',
        'MSC Daniela', 'Berlin Hauptbahnhof', 'Schiphol', 'THREE runways',
        'high-speed', 'metro', 'tram', 'timetable', 'WALK', 'FLY',
        'window.HUB_STATS',
      ]) {
        expect(p, contains(part));
      }
    });

    test('the ASCII animations may be plain text and can be scrubbed', () {
      final p = benchmarkPromptFor('ascii_animations');
      expect(p, contains('Christmas'));
      expect(p, contains('rollercoaster'));
      expect(p, contains('golden hour'));
      expect(p, contains('window.FILM'));
      expect(
        () => AiBenchmarkStore.validateUpload(
          kind: 'ascii_animations',
          id: 'ascii_animations_demo',
          model: 'Demo',
          vendor: '',
          description: '',
          bytes: utf8.encode('<!doctype html><pre>/\\</pre>'),
        ),
        returnsNormally,
      );
    });

    test('the cathedral prompt asks for a Blender script', () {
      final p = benchmarkPromptFor('cathedral');
      expect(p, contains('cathedral.glb'));
      expect(p, contains('text/x-blender-python'));
      expect(p, isNot(contains('saved byte for byte as the page')));
      expect(
          benchmarkGenerationResult(
                  reply: '<!DOCTYPE html><html><body>no</body></html>',
                  kind: 'cathedral',
                  finishReason: 'stop')
              .status,
          'INVALID_OUTPUT');
      expect(AiBenchmarkStore.extForKind('cathedral'), 'glb');
    });
  });

  group('scored benchmark tasks', () {
    String envelope(Map<String, Object> answer) => '<!DOCTYPE html><html><body>'
        '<script type="application/json" id="benchmark-answer">'
        '${jsonEncode(answer).replaceAll('<', r'\u003c')}'
        '</script></body></html>';

    test('each task saves a report with independently scored answers',
        () async {
      final dir = await Directory.systemTemp.createTemp('benchmark-tasks-');
      addTearDown(() => dir.delete(recursive: true));
      final store = await AiBenchmarkStore.open(dir.path);
      final answers = benchmarkTaskReferenceAnswers;
      expect(answers.keys, unorderedEquals(benchmarkTasks.keys));
      for (final entry in answers.entries) {
        final kind = entry.key;
        final page = envelope({...entry.value, 'notes': '<img src=x>'});
        final id = '${kind}_demo';
        expect(
            benchmarkGenerationResult(reply: page, kind: kind).status, 'PASS');
        final report = await store.prepareScene(kind, utf8.encode(page));
        await store.saveUpload(
            kind: kind,
            id: id,
            model: 'Demo',
            vendor: '',
            description: '',
            bytes: report);
        final saved = utf8.decode((await store.readScene(id))!.bytes);
        final checks = scoreBenchmarkTask(kind, entry.value).length;
        expect(saved, contains('$checks of $checks scored checks passed'));
        expect(benchmarkTaskScore(saved), (passed: checks, total: checks));
        expect(saved, contains('&lt;img'));
        expect(saved, isNot(contains('<script')));
        if (kind == 'data_analysis') expect(saved, contains('<meter'));
      }
    });

    test('rejects executable markup but records an incorrect schedule', () {
      final page = envelope({
        'P1': {
          'routes': [
            ['E', 'G', 'C'],
            ['B', 'F', 'D', 'H', 'A']
          ],
          'distance': 52,
        },
      });
      final forged =
          page.replaceFirst('</body>', '<script>alert(1)</script></body>');
      expect(
          benchmarkGenerationResult(
                  reply: forged, kind: 'planning_optimization')
              .status,
          'INVALID_OUTPUT');
      final checks = scoreBenchmarkTask(
          'planning_optimization', parseBenchmarkTaskAnswer(page));
      expect(checks.values, everyElement(isFalse));
    });
  });

  group('batch', () {
    const page = '<!doctype html><html><body></body></html>';

    test('only OpenRouter :batch ids run as a batch', () {
      expect(
          isBenchmarkBatchModel(
              AiUpstream.openrouter, 'anthropic/claude-sonnet-5.5:batch'),
          isTrue);
      expect(
          isBenchmarkBatchModel(
              AiUpstream.openrouter, 'anthropic/claude-sonnet-5.5'),
          isFalse);
      expect(isBenchmarkBatchModel(AiUpstream.google, 'gemini:batch'), isFalse);
      expect(isBenchmarkBatchModel(AiUpstream.openrouter, ':batch'), isFalse);
      expect(benchmarkBatchBaseModel('anthropic/claude-sonnet-5.5:batch'),
          'anthropic/claude-sonnet-5.5');
      expect(benchmarkBatchBaseModel('x-ai/grok-5'), 'x-ai/grok-5');
    });

    test('the entry name drops OpenRouter\'s (batch) tag', () {
      expect(
          benchmarkDisplayName('Anthropic: Claude Sonnet 5.5 (batch)', 'high'),
          'Claude Sonnet 5.5 (High)');
    });

    test('reads a completed batch like a finished stream', () {
      final acc = ChatStreamAccumulator();
      final why = readBenchmarkBatch({
        'status': 'completed',
        'usage': {'prompt_tokens': 10, 'completion_tokens': 90, 'cost': 0.5},
        'results': [
          {
            'custom_id': 'pagoda_x',
            'response': {
              'status_code': 200,
              'body': {
                'choices': [
                  {
                    'message': {
                      'content': page,
                      'reasoning': 'thinking it over',
                    },
                    'finish_reason': 'stop',
                  },
                ],
                'usage': {'prompt_tokens': 10, 'completion_tokens': 90},
              },
            },
            'error': null,
          },
        ],
      }, acc);
      expect(why, isNull);
      expect(acc.content, page);
      expect(acc.reasoningChars, 'thinking it over'.length);
      expect(acc.finishReason, 'stop');
      expect(acc.tokens, 100);
      expect(acc.usage.costUsd, 0.5);
    });

    test('says why a batch produced nothing', () {
      expect(
          readBenchmarkBatch({
            'status': 'failed',
            'error': {'message': 'model has no batch endpoint'},
          }, ChatStreamAccumulator()),
          'The batch ended failed: model has no batch endpoint.');
      expect(
          readBenchmarkBatch({
            'status': 'completed',
            'results': [
              {
                'response': null,
                'error': {'message': 'max_tokens too large'},
              },
            ],
          }, ChatStreamAccumulator()),
          'max_tokens too large');
      expect(readBenchmarkBatch({'status': 'expired'}, ChatStreamAccumulator()),
          'The batch ended expired.');
    });
  });
  group('benchmarkRunsToStart', () {
    List<({String worker, bool active})> runs(List<String> spec) => [
          for (final s in spec)
            (worker: s.replaceFirst('*', ''), active: s.startsWith('*')),
        ];

    test('runs of one model go one at a time', () {
      expect(benchmarkRunsToStart(runs(['a', 'a', 'a'])), [0]);
      expect(benchmarkRunsToStart(runs(['*a', 'a', 'a'])), isEmpty);
    });

    test('every different model gets its own worker with no global cap', () {
      expect(
          benchmarkRunsToStart(
              runs(['a', 'b', 'a', 'c', 'd', 'e', 'f', 'g'])),
          [0, 1, 3, 4, 5, 6, 7]);
      expect(
          benchmarkRunsToStart(runs(['*a', '*b', '*c', '*d', 'e', 'f', 'e'])),
          [4, 5]);
      expect(benchmarkRunsToStart(runs(['*a', 'a', 'b'])), [2]);
    });

    test('the worker is the upstream and the model, case ignored', () {
      expect(benchmarkWorkerKey(AiUpstream.openrouter, 'X/Model '),
          benchmarkWorkerKey(AiUpstream.openrouter, 'x/model'));
      expect(benchmarkWorkerKey(AiUpstream.openrouter, 'x/model'),
          isNot(benchmarkWorkerKey(AiUpstream.openrouter, 'x/model:batch')));
    });
  });
}
