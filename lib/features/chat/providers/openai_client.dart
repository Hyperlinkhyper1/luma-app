import 'openai_compatible_client.dart';

/// Talks to OpenAI's Chat Completions API directly from the device using the
/// user's own API key.
///
/// Sends `max_completion_tokens` rather than `max_tokens`: OpenAI's
/// reasoning models (the whole GPT-5 line) reject the older field outright.
class OpenAiClient extends OpenAiCompatibleClient {
  OpenAiClient({String model = defaultModelId})
    : super(
        baseUrl: 'https://api.openai.com/v1/chat/completions',
        defaultModel: model,
        providerLabel: 'OpenAI',
        disableResponseStorage: true,
        maxOutputTokens: 8192,
        maxTokensField: 'max_completion_tokens',
      );

  static const defaultModelId = 'gpt-5.4-mini';
}

/// Whether an OpenRouter [model] is known to take pictures: the router picks
/// one that can, and so do the current models of these makers. OpenRouter
/// refuses the whole request when a model can't.
bool openRouterModelSeesImages(String? model) {
  final id = (model ?? '').trim().toLowerCase();
  if (id.isEmpty || id == OpenRouterClient.defaultModelId) return true;
  return RegExp(
    r'^~?(anthropic/claude-|google/gemini-|openai/(gpt-(4o|4\.1|5)|chatgpt-4o))',
  ).hasMatch(id);
}

/// Talks to OpenRouter's OpenAI-compatible endpoint with the user's own
/// OpenRouter key. The model is any OpenRouter slug (`vendor/model`);
/// `openrouter/auto` lets OpenRouter pick one per request.
class OpenRouterClient extends OpenAiCompatibleClient {
  OpenRouterClient({String model = defaultModelId})
    : super(
        baseUrl: 'https://openrouter.ai/api/v1/chat/completions',
        defaultModel: model,
        providerLabel: 'OpenRouter',
        maxOutputTokens: 8192,
        extraHeaders: attributionHeaders,
      );

  static const defaultModelId = 'openrouter/auto';

  /// OpenRouter's app attribution, matching the luma server's
  /// `openRouterAttributionHeaders`: the referer is what puts luma on an app
  /// page and in the rankings, so it is always the primary domain.
  static const attributionHeaders = {
    'HTTP-Referer': 'https://luma-app.cc',
    'X-OpenRouter-Title': 'luma',
    'X-Title': 'luma',
    'X-OpenRouter-Categories': 'general-chat,personal-agent',
  };
}
