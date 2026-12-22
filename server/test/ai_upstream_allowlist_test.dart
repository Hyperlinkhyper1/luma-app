import 'package:luma_sync_server/api.dart';
import 'package:test/test.dart';

/// The AI proxies bill the operator's key, so only a fixed set of client
/// fields may reach the upstream provider.
void main() {
  test('only allow-listed fields survive', () {
    final out = Api.allowedAiFields({
      'messages': [
        {'role': 'user', 'content': 'hi'}
      ],
      'tools': [],
      'tool_choice': 'auto',
      'temperature': 0.4,
      'top_p': 0.9,
      'model': 'mistral-large-latest',
      'models': ['openai/o1-pro', 'anthropic/claude-opus'],
      'plugins': [
        {'id': 'web'}
      ],
      'provider': {'order': ['expensive']},
      'max_completion_tokens': 100000,
      'stream': true,
      'n': 8,
      'agent_id': 'ag_123',
    });
    expect(out.keys.toSet(),
        {'messages', 'tools', 'tool_choice', 'temperature', 'top_p'});
  });

  test('absent fields stay absent', () {
    expect(Api.allowedAiFields({'messages': []}).keys, ['messages']);
  });

  test('tools a provider runs and bills itself never pass', () {
    final mine = {
      'type': 'function',
      'function': {'name': 'web_search', 'parameters': {}},
    };
    final mixed = Api.allowedAiFields({
      'messages': [],
      'tools': [
        {
          'type': 'openrouter:advisor',
          'parameters': {'model': 'some/most-expensive-model'},
        },
        mine,
        {'type': 'web_search'},
        {'type': 'function'},
        'openrouter:fusion',
      ],
      'tool_choice': {'type': 'openrouter:advisor'},
    });
    expect(mixed['tools'], [mine]);
    expect(mixed.containsKey('tool_choice'), isFalse);

    final only = Api.allowedAiFields({
      'messages': [],
      'tools': [
        {'type': 'openrouter:image_generation'},
      ],
      'tool_choice': 'required',
    });
    expect(only.keys, ['messages']);

    final named = {
      'type': 'function',
      'function': {'name': 'web_search'},
    };
    expect(
        Api.allowedAiFields({
          'messages': [],
          'tools': [mine],
          'tool_choice': named,
        })['tool_choice'],
        named);
  });

  test('Luma Support runs on one server-chosen model', () {
    expect(Api.kSupportMistralModel, 'mistral-small-latest');
  });
}
