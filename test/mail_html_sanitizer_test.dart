import 'package:flutter_test/flutter_test.dart';

import 'package:luma/features/plugins/installed/mail/mail_html_sanitizer.dart';

void main() {
  const sanitizer = MailHtmlSanitizer();

  String clean(
    String html, {
    bool images = false,
    Map<String, String>? inline,
  }) => sanitizer
      .sanitize(
        html,
        allowRemoteImages: images,
        inlineImages: inline ?? const {},
      )
      .html;

  group('anything that could run is removed', () {
    test('script, style and frames go with their content', () {
      final out = clean(
        '<p>hi</p><script>alert(1)</script><style>p{}</style>'
        '<iframe src="https://evil.test"></iframe><noscript>x</noscript>',
      );
      expect(out, '<p>hi</p>');
    });

    test('event handlers are stripped from allowed tags', () {
      final out = clean('<p onclick="steal()" onmouseover="x()">hi</p>');
      expect(out, '<p>hi</p>');
    });

    test('forms, inputs and embeds are dropped', () {
      final out = clean(
        '<form action="https://evil.test"><input name="pw"><button>Go</button>'
        '</form><object data="x"></object><embed src="y">',
      );
      expect(out, isEmpty);
    });

    test(
      'svg and math are dropped, since they can carry their own scripts',
      () {
        final out = clean(
          '<svg><script>alert(1)</script></svg><math></math>ok',
        );
        expect(out, 'ok');
      },
    );

    test('meta refresh and base tags never survive', () {
      final out = clean(
        '<meta http-equiv="refresh" content="0;url=https://evil.test">'
        '<base href="https://evil.test/">text',
      );
      expect(out, 'text');
    });

    test('unknown tags are unwrapped, keeping their text', () {
      final out = clean('<custom-el><p>kept</p></custom-el>');
      expect(out, '<p>kept</p>');
    });

    test('comments are removed', () {
      expect(clean('a<!-- [if mso]>x<![endif] -->b'), 'ab');
    });
  });

  group('links', () {
    test('web and mail links stay', () {
      expect(
        clean('<a href="https://example.com/x">x</a>'),
        '<a href="https://example.com/x">x</a>',
      );
      expect(
        clean('<a href="mailto:a@b.com">m</a>'),
        '<a href="mailto:a@b.com">m</a>',
      );
    });

    test('javascript, data, file and app links lose their target', () {
      for (final href in [
        'javascript:alert(1)',
        ' JaVaScRiPt:alert(1)',
        'data:text/html,<script>alert(1)</script>',
        'file:///C:/Windows/System32',
        'ms-settings:privacy',
        'vbscript:msgbox',
      ]) {
        expect(clean('<a href="$href">x</a>'), '<a>x</a>', reason: href);
      }
    });

    test('safeLinkTarget refuses a hostless web link', () {
      expect(MailHtmlSanitizer.safeLinkTarget('https:///nohost'), isNull);
      expect(
        MailHtmlSanitizer.safeLinkTarget('https://a.com'),
        'https://a.com',
      );
    });
  });

  group('images', () {
    test('remote pictures are blocked and counted by default', () {
      final result = sanitizer.sanitize(
        '<img src="https://track.test/p.gif"><img src="http://x.test/a.png">',
      );
      expect(result.html, isEmpty);
      expect(result.blockedImages, 2);
    });

    test('remote pictures load once allowed', () {
      final result = sanitizer.sanitize(
        '<img src="https://cdn.test/a.png">',
        allowRemoteImages: true,
      );
      expect(result.html, contains('https://cdn.test/a.png'));
      expect(result.blockedImages, 0);
    });

    test('file and unknown sources never load, even when allowed', () {
      final out = clean(
        '<img src="file:///C:/secret.png"><img src="//evil.test/x">'
        '<img src="asset:icon.png">',
        images: true,
      );
      expect(out, isEmpty);
    });

    test('inline data images are kept, svg data images are not', () {
      expect(
        clean('<img src="data:image/png;base64,AAAA">'),
        contains('data:image/png;base64,AAAA'),
      );
      expect(clean('<img src="data:image/svg+xml;base64,AAAA">'), isEmpty);
    });

    test('cid images are swapped for the attached picture', () {
      final out = clean(
        '<img src="cid:Logo@Mail">',
        inline: {
          MailHtmlSanitizer.cidKey('<logo@mail>'): 'data:image/png;base64,QQ==',
        },
      );
      expect(out, contains('data:image/png;base64,QQ=='));
      expect(clean('<img src="cid:missing">'), isEmpty);
    });

    test('srcset cannot sneak a remote picture past the block', () {
      final out = clean(
        '<img src="data:image/png;base64,AA" srcset="https://track.test/x 2x">',
      );
      expect(out, isNot(contains('track.test')));
    });
  });

  group('styles', () {
    test('url(), expression and imports are removed from inline styles', () {
      final out = clean(
        '<div style="color: red; background: url(https://track.test/p); '
        'width: expression(alert(1)); font-weight: bold">x</div>',
      );
      expect(out, contains('color: red'));
      expect(out, contains('font-weight: bold'));
      expect(out, isNot(contains('url(')));
      expect(out, isNot(contains('expression')));
    });

    test('escaped CSS is not trusted', () {
      final out = clean(r'<p style="background: u\72l(https://x.test)">x</p>');
      expect(out, '<p>x</p>');
    });

    test('position is dropped so a mail cannot draw over luma', () {
      final out = clean('<div style="position: fixed; top: 0">x</div>');
      expect(out, '<div style="top: 0">x</div>');
    });
  });

  test('plain text is escaped before links are added', () {
    final html = plainTextToHtml('<b>hi</b> see https://a.com/x\nbye');
    expect(html, contains('&lt;b&gt;hi&lt;/b&gt;'));
    expect(html, contains('<a href="https://a.com/x">https://a.com/x</a>'));
    expect(html, contains('<br>'));
  });
}
