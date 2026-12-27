import 'package:luma_sync_server/openrouter_attribution.dart';
import 'package:test/test.dart';

void main() {
  const lists = [
    kOpenRouterCategories,
    kOpenRouterImageCategories,
    kOpenRouterAudioCategories,
    kOpenRouterAutomationCategories,
    kOpenRouterGameCategories,
    kOpenRouterClassroomCategories,
    kOpenRouterCodingCategories,
    kOpenRouterWritingCategories,
    kOpenRouterResearchCategories,
  ];

  test('attribution names luma on its primary domain', () {
    expect(openRouterAttributionHeaders(), {
      'HTTP-Referer': 'https://luma-app.cc',
      'X-OpenRouter-Title': 'luma',
      'X-Title': 'luma',
      'X-OpenRouter-Categories': 'general-chat,personal-agent',
    });
  });

  test('a call can pick its own categories without changing the app', () {
    final image =
        openRouterAttributionHeaders(categories: kOpenRouterImageCategories);
    expect(image['X-OpenRouter-Categories'], 'image-gen');
    expect(image['HTTP-Referer'], kOpenRouterReferer);
    expect(image['X-OpenRouter-Title'], kOpenRouterTitle);
    expect(
        openRouterAttributionHeaders(
            categories: kOpenRouterAudioCategories)['X-OpenRouter-Categories'],
        'audio-gen');
  });

  test('the Discord bot is an app of its own under Customer Support', () {
    expect(openRouterDiscordBotHeaders(), {
      'HTTP-Referer': 'https://discord.luma-app.cc',
      'X-OpenRouter-Title': 'luma Discord bot',
      'X-Title': 'luma Discord bot',
      'X-OpenRouter-Categories': 'customer-support',
    });
  });

  test('every category list stays within OpenRouter\'s two per request', () {
    for (final categories in lists) {
      expect(categories.split(',').length, lessThanOrEqualTo(2));
    }
  });

  test('an Assistant request is labelled by the feature that sent it', () {
    expect(openRouterCategoriesForFeature('notes'), 'writing-assistant');
    expect(openRouterCategoriesForFeature('research'), 'research');
    for (final other in [null, 'game', 7]) {
      expect(openRouterCategoriesForFeature(other), kOpenRouterCategories);
    }
  });

  test('together they cover every group luma fits within ten per app', () {
    final all = {for (final list in lists) ...list.split(',')};
    expect(all, containsAll(['workflow-automation', 'game', 'programming-app']));
    expect(all.length, lessThanOrEqualTo(10));
  });
}
