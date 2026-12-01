import 'package:luma_sync_server/site_icon.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

/// OpenRouter shows luma's icon by reading the favicon of https://luma-app.cc,
/// the Referer the app and server send it.
void main() {
  test('the favicon is the moon icon as a PNG', () async {
    final res = siteIconResponse(
        Request('GET', Uri.parse('https://luma-app.cc/favicon.ico')));
    expect(res.statusCode, 200);
    expect(res.headers['content-type'], 'image/png');
    final bytes = await res.read().expand((c) => c).toList();
    expect(bytes.take(8), [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
    expect(bytes, kSiteIconPng);
  });

  test('only the bare domain gets the luma landing page', () {
    expect(isApexHost('luma-app.cc'), isTrue);
    expect(isApexHost('www.luma-app.cc'), isTrue);
    expect(isApexHost('LUMA-APP.CC:443'), isTrue);
    expect(isApexHost('sync.luma-app.cc'), isFalse);
    expect(isApexHost('localhost:8080'), isFalse);
    expect(isApexHost(null), isFalse);
  });

  test('the landing page links the favicon', () {
    expect(kApexLandingHtml, contains('rel="icon"'));
    expect(kApexLandingHtml, contains('/favicon.png'));
  });
}
