import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:luma/features/chat/providers/ai_client.dart';
import 'package:luma/features/chat/providers/ai_providers.dart';

Future<http.Request> _send(AiClient client, Map<String, dynamic> reply) async {
  late http.Request sent;
  final mock = MockClient((request) async {
    sent = request;
    return http.Response(jsonEncode(reply), 200);
  });
  await http.runWithClient(
    () => client.chat(
      apiKey: 'key',
      history: const [AiTurn(role: 'user', text: 'Hi')],
      systemPrompt: '',
      tools: const [],
      executeTool: (_, _) async => const {},
      metadataFor: (_, _) => null,
    ),
    () => mock,
  );
  return sent;
}

const _openAiReply = {
  'choices': [
    {
      'message': {'role': 'assistant', 'content': 'Hello'},
    },
  ],
};

void main() {
  test(
    'Luma AI delivers partial text while the response is still open',
    () async {
      final body = StreamController<List<int>>();
      final firstText = Completer<String>();
      final updates = <String>[];
      final mock = MockClient.streaming((request, _) async {
        return http.StreamedResponse(
          body.stream,
          200,
          headers: {'content-type': 'text/event-stream'},
        );
      });
      final reply = http.runWithClient(
        () => aiClientFor('google').chat(
          apiKey: 'key',
          history: const [AiTurn(role: 'user', text: 'Hi')],
          systemPrompt: '',
          tools: const [],
          executeTool: (_, _) async => const {},
          metadataFor: (_, _) => null,
          onText: (text) {
            updates.add(text);
            if (!firstText.isCompleted) firstText.complete(text);
          },
        ),
        () => mock,
      );
      final outcome = expectLater(reply, completion(isA<AiChatResult>()));
      body.add(
        utf8.encode('data: {"choices":[{"delta":{"content":"Hel"}}]}\r\n\r\n'),
      );
      try {
        expect(
          await firstText.future.timeout(const Duration(seconds: 1)),
          'Hel',
        );
      } finally {
        body.add(
          utf8.encode(
            'data: {"choices":[{"delta":{"content":"lo"},'
            '"finish_reason":"stop"}]}\n\n'
            'data: {"model":"served-model","choices":[],"usage":'
            '{"prompt_tokens":8,"completion_tokens":2,"total_tokens":10}}\n\n'
            'data: [DONE]\n\n',
          ),
        );
        await body.close();
        await outcome;
      }
      expect(updates, ['Hel', 'Hello']);
      final result = await reply;
      expect(result.text, 'Hello');
      expect(result.usage?.model, 'served-model');
      expect(result.usage?.inputTokens, 8);
    },
  );

  test('Luma AI emits public progress before a tool executes', () async {
    final events = <String>[];
    var requests = 0;
    final mock = MockClient((request) async {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['stream'], isTrue);
      if (requests++ == 0) {
        return http.Response(
          'data: {"choices":[{"delta":{"content":"I’ll check your notes.",'
          '"reasoning_content":"Private reasoning","tool_calls":[{"index":0,'
          '"id":"call_notes","type":"function","function":{"name":"search_notes",'
          '"arguments":"{\\"query\\":"}}]}}]}\n\n'
          'data: {"choices":[{"delta":{"tool_calls":[{"index":0,"function":'
          '{"arguments":"\\"work\\"}"}}]},"finish_reason":"tool_calls"}]}\n\n'
          'data: [DONE]\n\n',
          200,
          headers: {'content-type': 'text/event-stream; charset=utf-8'},
        );
      }
      final history = body['messages'] as List;
      expect(history.last['tool_call_id'], 'call_notes');
      return http.Response(
        jsonEncode(_openAiReply),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });

    final result = await http.runWithClient(
      () => aiClientFor('google').chat(
        apiKey: 'key',
        history: const [AiTurn(role: 'user', text: 'Find my notes')],
        systemPrompt: '',
        tools: const [
          AiToolDefinition(
            name: 'search_notes',
            description: 'Find notes',
            parameters: {},
          ),
        ],
        executeTool: (name, arguments) async {
          expect(arguments, {'query': 'work'});
          events.add(name);
          return {'status': 'ok'};
        },
        metadataFor: (_, _) => null,
        onText: (text) => events.add('draft:$text'),
        onCommentary: events.add,
      ),
      () => mock,
    );

    expect(events, [
      'draft:I’ll check your notes.',
      'I’ll check your notes.',
      'draft:',
      'search_notes',
    ]);
    expect(result.text, 'Hello');
  });

  test(
    'Claude streams reply text and combines starting and final usage',
    () async {
      final updates = <String>[];
      final mock = MockClient((request) async {
        expect(jsonDecode(request.body)['stream'], isTrue);
        return http.Response(
          'event: message_start\n'
          'data: {"type":"message_start","message":{"model":"served-claude",'
          '"usage":{"input_tokens":8,"output_tokens":1}}}\n\n'
          'data: {"type":"content_block_start","index":0,"content_block":'
          '{"type":"thinking","thinking":""}}\n\n'
          'data: {"type":"content_block_delta","index":0,"delta":'
          '{"type":"thinking_delta","thinking":"Private reasoning"}}\n\n'
          'data: {"type":"content_block_stop","index":0}\n\n'
          'data: {"type":"content_block_start","index":1,"content_block":'
          '{"type":"text","text":""}}\n\n'
          'data: {"type":"content_block_delta","index":1,"delta":'
          '{"type":"text_delta","text":"Hel"}}\n\n'
          'data: {"type":"content_block_delta","index":1,"delta":'
          '{"type":"text_delta","text":"lo"}}\n\n'
          'data: {"type":"content_block_stop","index":1}\n\n'
          'data: {"type":"message_delta","usage":{"output_tokens":4}}\n\n'
          'data: {"type":"message_stop"}\n\n',
          200,
          headers: {'content-type': 'text/event-stream; charset=utf-8'},
        );
      });
      final result = await http.runWithClient(
        () => aiClientFor('anthropic').chat(
          apiKey: 'key',
          history: const [AiTurn(role: 'user', text: 'Hi')],
          systemPrompt: '',
          tools: const [],
          executeTool: (_, _) async => const {},
          metadataFor: (_, _) => null,
          onText: updates.add,
        ),
        () => mock,
      );
      expect(updates, ['Hel', 'Hello']);
      expect(result.text, 'Hello');
      expect(result.usage?.model, 'served-claude');
      expect(result.usage?.inputTokens, 8);
      expect(result.usage?.outputTokens, 4);
    },
  );

  test('the API screen lists Claude, OpenAI, OpenRouter and Google', () {
    expect(kApiKeyProviders.map((p) => p.id), [
      AiProviderId.anthropic,
      AiProviderId.openai,
      AiProviderId.openrouter,
      AiProviderId.gemini,
    ]);
    for (final p in kApiKeyProviders) {
      expect(p.defaultModel, isNotEmpty, reason: p.id.name);
      expect(p.keyUrl, startsWith('https://'), reason: p.id.name);
    }
  });

  test('Claude sends the chosen model with room to think', () async {
    final request = await _send(
      aiClientFor('anthropic', model: 'claude-sonnet-5-5'),
      {
        'model': 'claude-sonnet-5-5',
        'content': [
          {'type': 'thinking', 'thinking': ''},
          {'type': 'text', 'text': 'Hello'},
        ],
      },
    );
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    expect(request.url.host, 'api.anthropic.com');
    expect(request.headers['x-api-key'], 'key');
    expect(body['model'], 'claude-sonnet-5-5');
    expect(body['max_tokens'], greaterThanOrEqualTo(16000));
    expect(body['fallbacks'], 'default');
  });

  test('Claude falls back to its default model', () async {
    final request = await _send(aiClientFor('anthropic', model: '  '), {
      'content': [
        {'type': 'text', 'text': 'Hello'},
      ],
    });
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    expect(body['model'], aiProviderById('anthropic').defaultModel);
  });

  test('OpenAI uses max_completion_tokens', () async {
    final request = await _send(
      aiClientFor('openai', model: 'gpt-5.4-nano'),
      _openAiReply,
    );
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    expect(request.url.host, 'api.openai.com');
    expect(body['model'], 'gpt-5.4-nano');
    expect(body.containsKey('max_tokens'), isFalse);
    expect(body['max_completion_tokens'], greaterThan(1024));
  });

  test('OpenRouter talks to openrouter.ai with the chosen slug', () async {
    final request = await _send(
      aiClientFor('openrouter', model: 'anthropic/claude-sonnet-5-5'),
      _openAiReply,
    );
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    expect(
      request.url.toString(),
      'https://openrouter.ai/api/v1/chat/completions',
    );
    expect(request.headers['Authorization'], 'Bearer key');
    expect(request.headers['HTTP-Referer'], 'https://luma-app.cc');
    expect(request.headers['X-OpenRouter-Title'], 'luma');
    expect(request.headers['X-Title'], 'luma');
    expect(
      request.headers['X-OpenRouter-Categories'],
      'general-chat,personal-agent',
    );
    expect(body['model'], 'anthropic/claude-sonnet-5-5');
    expect(body['max_tokens'], greaterThan(1024));
  });

  test('Google Gemini uses the user key against AI Studio', () async {
    final request = await _send(aiClientFor('gemini'), _openAiReply);
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    expect(request.url.host, 'generativelanguage.googleapis.com');
    expect(request.headers.containsKey('HTTP-Referer'), isFalse);
    expect(body['model'], aiProviderById('gemini').defaultModel);
  });
}
