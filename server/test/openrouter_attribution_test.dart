import 'package:luma_sync_server/openrouter_attribution.dart';
import 'package:test/test.dart';

void main() {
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

  test('every category list stays within OpenRouter\'s two per request', () {
    for (final categories in [
      kOpenRouterCategories,
      kOpenRouterImageCategories,
      kOpenRouterAudioCategories,
    ]) {
      expect(categories.split(',').length, lessThanOrEqualTo(2));
    }
  });
}
