import 'dart:io';

import 'package:luma_sync_server/ai_mode_routing.dart';
import 'package:luma_sync_server/benchmark_generate.dart';
import 'package:luma_sync_server/free_models.dart';
import 'package:test/test.dart';

String _googleSection(String id, {required bool free, String tabs = ''}) => '''
## Some Model  {% id="$id" %}
  *[`$id`](/docs/models/$id)*
  {% table %}
  * Feature
  * Free Tier
  * Paid Tier, per 1M tokens in USD

  ---

  * Input price
  * ${free ? 'Free of charge' : 'Not available'}
  * \$1.50

  ---

  * Output price (including thinking tokens)
  * ${free ? 'Free of charge' : 'Not available'}
  * \$7.50
$tabs
''';

String _google(Map<String, bool> models) => [
      '# Pricing\n',
      for (final e in models.entries)
        _googleSection(e.key,
            free: e.value,
            tabs: '  {% tab title="Batch" %}\n  * Input price\n'
                '  * Not available\n  * \$0.75\n'),
    ].join('\n');

final _googlePage = _google({
  'gemini-4-hydrogen': true,
  'gemini-4-carbon': false,
  'gemini-3.8-flash': true,
  'gemini-3.9-sodium': true,
  'gemini-2.5-flash-image': false,
});

const _zaiPage = r'''
| Model | Input | Cached Input | Cached Input Storage | Output |
| :- | :- | :- | :- | :- |
| GLM-5.4 | \$1.4 | \$0.26 | Limited-time Free | \$4.4 |
| GLM-5.3-Flash | \$0.15 | \$0.03 | Limited-time Free | \$0.50 |
| GLM-5 | \$1 | \$0.2 | Limited-time Free | \$3.2 |

| Agent | Price |
| :- | :- |
| Freebie | Free |

> | Model | Input | Cached Input | Cached Input Storage | Output |
> | :- | :- | :- | :- | :- |
> | GLM-4.5 | \$0.6 | \$0.11 | Limited-time Free | \$2.2 |
> | GLM-4.7-Flash | Free | Free | Free | Free |
> | GLM-5.5-Flash | Free | Free | Free | Free |
''';

const _cloudflarePage = '''
Some models require a paid billing method. This applies to `@cf/zai-org/glm-5.3`, and `@cf/acme/big-1`. You can pay.

| Model | Price in Tokens |
| --- | --- |
| @cf/zai-org/glm-5.3 | \$1.4 |
| @cf/acme/big-1 | \$2 |
| @cf/zai-org/glm-5.9-nano | \$0.01 |
| @cf/openai/gpt-oss-20b | \$0.2 |
''';

final _pages = {
  kFreeModelPages[AiUpstream.google]!: _googlePage,
  kFreeModelPages[AiUpstream.zai]!: _zaiPage,
  kFreeModelPages[AiUpstream.cloudflare]!: _cloudflarePage,
};

void main() {
  bool? free(AiUpstream u, String page, String id) =>
      benchmarkModelIsFree(u, id, offer: parseFreeModelPage(u, page)!);

  test('Google: the Standard free tier decides, retired models are not free',
      () {
    bool? g(String id) => free(AiUpstream.google, _googlePage, id);
    expect(g('gemini-4-hydrogen'), isTrue);
    expect(g('gemini-3.9-sodium'), isTrue, reason: 'new free model');
    expect(g('gemini-3.8-flash-001'), isTrue, reason: 'snapshot');
    expect(g('gemini-4-carbon'), isFalse);
    expect(g('gemini-2.5-flash-image'), isFalse);
    expect(g('gemini-2.0-flash'), isFalse, reason: 'gone from the page');
    expect(g('gemini-flash-latest'), isTrue);
    expect(g('gemini-pro-latest'), isFalse);
    expect(g('gemma-4-31b-it'), isTrue);
  });

  test('Google: reads the page with its prices in HTML tables', () {
    String row(String name, String free, String paid) =>
        '<tr>\n<th>\n\n$name\n\n</th>\n<td>\n\n$free\n\n</td>\n'
        '<td>\n\n$paid\n\n</td>\n</tr>\n';
    String section(String id, String free) =>
        '## Some Model {#$id}\n\n*[`$id`](/docs/models/$id)*\n\nStandard\n\n'
        '<table>\n<thead>\n${row('Feature', 'Free Tier', 'Paid Tier')}</thead>\n'
        '<tbody>\n${row('Input price', free, r'$1.50')}'
        '${row('Output price (including\nthinking tokens)', free, r'$7.50')}'
        '</tbody>\n</table>\n\nBatch\n\n'
        '<table>\n${row('Input price', 'Not available', r'$0.75')}</table>\n';
    final offer = parseFreeModelPage(AiUpstream.google, [
      '# Pricing\n',
      section('gemini-helium', 'Free of charge'),
      section('gemini-3.8-flash', 'Free of charge'),
      section('gemini-4-hydrogen', 'Free of charge'),
      section('gemini-4-carbon', 'Not available'),
      section('gemini-4-neon', 'Not available'),
    ].join('\n'))!;
    expect(offer.free,
        {'gemini-helium', 'gemini-3.8-flash', 'gemini-4-hydrogen'});
    expect(offer.paid, {'gemini-4-carbon', 'gemini-4-neon'});
  });

  test('Z.ai: free needs both prices free, and drives the added models', () {
    final offer = parseFreeModelPage(AiUpstream.zai, _zaiPage)!;
    expect(offer.free, {'glm-4.7-flash', 'glm-5.5-flash'});
    expect(free(AiUpstream.zai, _zaiPage, 'GLM-5.5-Flash'), isTrue);
    expect(free(AiUpstream.zai, _zaiPage, 'glm-4.5-flash'), isFalse);
    expect(
        benchmarkModelsWithSeeds(AiUpstream.zai, ['glm-5.4'], offer: offer),
        ['glm-4.7-flash', 'glm-5.4', 'glm-5.5-flash']);
    expect(benchmarkModelsWithSeeds(AiUpstream.zai, ['glm-5.4']),
        contains('glm-4.5-flash'));
  });

  test('Kado\'s managed models stand in only for an unread list', () {
    expect(benchmarkModelsWithSeeds(AiUpstream.kado, []),
        ['kado', 'kado-overflow']);
    expect(benchmarkModelsWithSeeds(AiUpstream.kado, ['kado']), ['kado']);
  });

  test('Cloudflare: the paid note wins over the built-in families', () {
    bool? c(String id) => free(AiUpstream.cloudflare, _cloudflarePage, id);
    expect(c('@cf/openai/gpt-oss-20b'), isTrue);
    expect(c('@cf/zai-org/glm-5.9-nano'), isTrue);
    expect(c('@cf/zai-org/glm-5.3'), isFalse);
    expect(c('@cf/acme/big-1'), isFalse);
    expect(c('@cf/moonshotai/kimi-k3'), isFalse, reason: 'not on the page');
  });

  test('OpenAI: a saved help-article offer no longer marks models free', () {
    final dir = Directory.systemTemp.createTempSync('free_models');
    addTearDown(() => dir.deleteSync(recursive: true));
    File('${dir.path}/free_models.json').writeAsStringSync(
        '{"openai":{"checkedAtMs":1,"free":["gpt-6.1-sol","gpt-5.5"]}}');
    final offer = FreeModelStore(dir.path).offerFor(AiUpstream.openai);
    expect(offer, isNull);
    for (final id in ['gpt-6.1-sol', 'gpt-5.5-2026-04-23', 'gpt-5.6-terra']) {
      expect(benchmarkModelIsFree(AiUpstream.openai, id, offer: offer), isFalse,
          reason: id);
    }
    expect(benchmarkModelIsFree(AiUpstream.openai, 'gpt-5.4-mini'), isTrue);
  });

  test('an unexpected page reads as nothing', () {
    for (final u in kFreeModelPages.keys) {
      expect(parseFreeModelPage(u, '<html>Just a moment...</html>'), isNull);
      expect(parseFreeModelPage(u, ''), isNull);
    }
  });

  group('FreeModelStore', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('free_models'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('reads each page once a day and survives a restart', () async {
      final asked = <String>[];
      FreeModelStore open() => FreeModelStore(dir.path, fetch: (url) async {
            asked.add(url);
            return _pages[url]!;
          });
      final day = DateTime(2026, 12, 14, 12);
      final store = open();
      await store.refreshDue(now: day);
      expect(asked, hasLength(3));

      final again = open();
      expect(again.offerFor(AiUpstream.zai)!.free, contains('glm-5.5-flash'));
      await again.refreshDue(now: day.add(const Duration(hours: 23)));
      expect(asked, hasLength(3));
      await again.refreshDue(now: day.add(const Duration(hours: 24)));
      expect(asked, hasLength(6));
    });

    test('a failed page keeps its offer, is retried, and spares the others',
        () async {
      final pages = {..._pages};
      final google = kFreeModelPages[AiUpstream.google]!;
      final store =
          FreeModelStore(dir.path, fetch: (url) async => pages[url]!);
      final day = DateTime(2026, 12, 14);
      await store.refreshDue(now: day);

      pages[google] = 'maintenance';
      pages[kFreeModelPages[AiUpstream.zai]!] =
          _zaiPage.replaceAll('GLM-5.5-Flash', 'GLM-6-Flash');
      await store.refreshDue(now: day.add(const Duration(days: 1)));
      expect(store.offerFor(AiUpstream.google)!.free,
          contains('gemini-4-hydrogen'));
      expect(store.offerFor(AiUpstream.zai)!.free,
          {'glm-4.7-flash', 'glm-6-flash'});

      pages[google] = _google({
        'gemini-5-helium': true,
        for (var i = 0; i < 5; i++) 'gemini-paid-$i': false,
      });
      await store.refreshDue(now: day.add(const Duration(days: 1, hours: 1)));
      expect(store.offerFor(AiUpstream.google)!.free, {'gemini-5-helium'});
    });
  });
}
