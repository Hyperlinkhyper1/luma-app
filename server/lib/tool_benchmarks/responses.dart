part of '../tool_benchmarks.dart';

/// Whether [error] is a model sending tool calls to OpenAI's Responses API:
/// its reasoning models refuse tools on chat completions.
bool wantsResponsesApi(String error) => error.contains('/v1/responses');

/// [chat], a chat completion request with tools, as a Responses API request.
///
/// Nothing is stored at OpenAI, so the model's earlier reasoning goes back to
/// it encrypted; models without reasoning refuse to be asked for that, and
/// get [encryptedReasoning] false.
Map<String, Object?> responsesRequestBody(Map<String, dynamic> chat, {bool encryptedReasoning = true}) {
  final cap = chat['max_completion_tokens'] ?? chat['max_tokens'];
  return {
    'model': chat['model'],
    'input': [
      for (final m in chat['messages'] as List) ..._responsesInput(m as Map<String, dynamic>, encryptedReasoning),
    ],
    if (chat['tools'] case final List tools)
      'tools': [
        // Left out, `strict` is on here, and these schemas aren't strict ones.
        for (final t in tools) {'type': 'function', ...(t as Map)['function'] as Map, 'strict': false},
      ],
    if (chat['reasoning_effort'] != null) 'reasoning': {'effort': chat['reasoning_effort']},
    if (cap != null) 'max_output_tokens': cap,
    if (encryptedReasoning) 'include': ['reasoning.encrypted_content'],
    'store': false,
    'stream': true,
  };
}

Iterable<Map<String, dynamic>> _responsesInput(Map<String, dynamic> message, bool encryptedReasoning) sync* {
  if (message['role'] == 'tool') {
    yield {'type': 'function_call_output', 'call_id': message['tool_call_id'], 'output': message['content']};
    return;
  }
  if (message['response_items'] case final List items) {
    for (final item in items.cast<Map<String, dynamic>>()) {
      if (encryptedReasoning || item['type'] != 'reasoning') yield item;
    }
    return;
  }
  switch (message['content']) {
    case final String text when text.isNotEmpty:
      yield {'role': message['role'], 'content': text};
    // A message with pictures, as the benchmark judge sends them.
    case final List parts:
      yield {
        'role': message['role'],
        'content': [
          for (final p in parts.cast<Map>())
            if (p['type'] == 'image_url')
              {'type': 'input_image', 'image_url': (p['image_url'] as Map)['url']}
            else
              {'type': 'input_text', 'text': p['text']},
        ],
      };
  }
  for (final call in message['tool_calls'] as List? ?? const []) {
    final function = (call as Map)['function'] as Map;
    yield {'type': 'function_call', 'call_id': call['id'], 'name': function['name'], 'arguments': function['arguments']};
  }
}
