import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/media_downloader/yt_dlp_manager.dart';
import 'package:luma/l10n/current_l.dart';

/// maxvandaag.nl posts that are not YouTube embeds play through NPO Player
/// v2: the page carries a viewer token, NPO's stream-link endpoint trades it
/// for a DASH address. Only an unencrypted stream may reach yt-dlp.
void main() {
  setUpAll(() => setCurrentLocale(const Locale('en')));

  const token =
      'eyJ0eXAiOiJKV1QiLCJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJXT19NQVhfMSJ9.sig-_A1';

  group('npoPlayerToken', () {
    test('reads the token out of the player plugin config', () {
      const html = '<script>(function(config){window.__npoPlayerPluginV2='
          'window.__npoPlayerPluginV2||{instances:{}};})({"containerId":'
          '"npoplayer-1","jwt":"$token","playerType":"video"});</script>';
      expect(npoPlayerToken(html), token);
    });

    test('is null for a page without the NPO player', () {
      expect(
        npoPlayerToken('<iframe data-src="https://www.youtube.com/embed/x">'
            '<script>var s={"jwt":"$token"};</script>'),
        isNull,
      );
      expect(npoPlayerToken('<p>__npoPlayerPluginV2</p>'), isNull);
    });
  });

  group('parseNpoStreamLink', () {
    Map<String, Object?> answer({Object? drm, String? drmType}) => {
          'stream': {
            'streamURL': 'https://npo-vod.prd.cdn.bcms.kpn.com/t/legacy/'
                'package/clear/WO_MAX_1/x.ism/dash.mpd',
            'streamProfile': 'dash',
            'drm': drm,
            'drmType': ?drmType,
          },
          'metadata': {
            'prid': 'WO_MAX_15701907',
            'title': 'BINNENVAART aflevering 1',
            'poster': 'https://picture-cdn.metadatahub.npox.nl/p.jpg',
          },
        };

    test('takes the stream address and clip details', () {
      final s = parseNpoStreamLink(answer());
      expect(s.url, endsWith('/dash.mpd'));
      expect(s.id, 'WO_MAX_15701907');
      expect(s.title, 'BINNENVAART aflevering 1');
      expect(s.thumbnail, 'https://picture-cdn.metadatahub.npox.nl/p.jpg');
    });

    test('refuses a DRM-protected stream', () {
      Matcher protected = throwsA(isA<YtDlpException>().having(
          (e) => e.message, 'message', contains('DRM')));
      expect(() => parseNpoStreamLink(answer(drm: {'type': 'widevine'})),
          protected);
      expect(() => parseNpoStreamLink(answer(drmType: 'playready')),
          protected);
    });

    test('reports an NPO error answer as unavailable', () {
      expect(
        () => parseNpoStreamLink({
          'body': 'Stream is niet opvraagbaar vanaf het CDN (2)',
          'status': 404,
        }),
        throwsA(isA<YtDlpException>()
            .having((e) => e.message, 'message', contains('not available'))),
      );
    });

    test('refuses a stream address that is not https', () {
      final bad = answer();
      (bad['stream'] as Map)['streamURL'] = 'file:///C:/x.mpd';
      expect(() => parseNpoStreamLink(bad), throwsA(isA<YtDlpException>()));
    });
  });
}
