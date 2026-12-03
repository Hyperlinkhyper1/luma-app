import 'dart:io';

import 'package:luma_sync_server/ai_model_catalog.dart';
import 'package:luma_sync_server/ai_model_sources.dart';
import 'package:test/test.dart';

/// One entry shaped exactly like OpenRouter's `/api/v1/models` payload, so a
/// change in how the mapping reads it shows up here rather than as a blank
/// column in the app.
Map<String, dynamic> _openRouterEntry({
  String id = 'anthropic/claude-opus-5',
  Object? huggingFaceId,
  Object? designArena,
}) =>
    {
      'id': id,
      'name': 'Anthropic: Claude Opus 5',
      'created': 1787086655,
      'description': 'A  model   with\n messy whitespace.',
      'context_length': 1000000,
      'hugging_face_id': huggingFaceId,
      'architecture': {
        'input_modalities': ['text', 'image'],
        'output_modalities': ['text'],
      },
      'pricing': {
        'prompt': '0.000005',
        'completion': '0.000025',
        'input_cache_read': '0.0000005',
        'image': '-1',
      },
      'top_provider': {'max_completion_tokens': 64000},
      'benchmarks': {
        'artificial_analysis': {
          'intelligence_index': 63.1,
          'coding_index': 78.0,
          'agentic_index': 59.2,
        },
        'design_arena': designArena ?? const [],
      },
      'reasoning': {
        'supported_efforts': ['low', 'high', 'none'],
        'default_effort': 'high',
      },
    };

void main() {
  group('parseOpenRouterModel', () {
    test('maps prices per token onto USD per million', () {
      final model = parseOpenRouterModel(_openRouterEntry(), nowMs: 1)!;
      expect(model.inputPricePerM, closeTo(5.0, 1e-9));
      expect(model.outputPricePerM, closeTo(25.0, 1e-9));
      expect(model.cacheReadPerM, closeTo(0.5, 1e-9));
      expect(model.avgPricePerM, closeTo(15.0, 1e-9));
      // 8:1 input:output, so the cheaper input side dominates.
      expect(model.blendedPricePerM, closeTo((5 * 8 + 25) / 9, 1e-9));
    });

    test('a price of -1 means "not priced here", not a negative price', () {
      final entry = _openRouterEntry();
      (entry['pricing'] as Map<String, dynamic>)['completion'] = '-1';
      final model = parseOpenRouterModel(entry, nowMs: 1)!;
      expect(model.outputPricePerM, isNull);
      // Half a price is not a price: averaging against a missing side would
      // report this model as cheaper than it is.
      expect(model.avgPricePerM, isNull);
      expect(model.blendedPricePerM, isNull);
    });

    test('an empty hugging_face_id is treated as absent', () {
      // Regression: closed models carry `""` here. Left as a real value, the
      // lookup URL collapses to Hugging Face's list endpoint, which answers
      // 200 with a JSON array of every model on the hub.
      expect(parseOpenRouterModel(_openRouterEntry(huggingFaceId: ''), nowMs: 1)!
          .huggingFaceId, isNull);
      expect(parseOpenRouterModel(_openRouterEntry(huggingFaceId: '   '),
              nowMs: 1)!
          .huggingFaceId, isNull);
      expect(
          parseOpenRouterModel(_openRouterEntry(huggingFaceId: 'org/Repo'),
                  nowMs: 1)!
              .huggingFaceId,
          'org/Repo');
    });

    test('strips the vendor prefix and tidies the description', () {
      final model = parseOpenRouterModel(_openRouterEntry(), nowMs: 1)!;
      expect(model.name, 'Claude Opus 5');
      expect(model.vendor, 'anthropic');
      expect(model.vendorName, 'Anthropic');
      expect(model.description, 'A model with messy whitespace.');
    });

    test('drops the "none" effort but keeps the real tiers', () {
      final model = parseOpenRouterModel(_openRouterEntry(), nowMs: 1)!;
      expect(model.supportedEfforts, ['low', 'high']);
      expect(model.defaultEffort, 'high');
    });

    test('skips alias and routing-variant rows', () {
      for (final id in [
        '~anthropic/claude-latest',
        'anthropic/claude-opus-5:free',
        'anthropic/claude-opus-5:thinking',
        'no-slash-id',
      ]) {
        expect(parseOpenRouterModel(_openRouterEntry(id: id), nowMs: 1), isNull,
            reason: '$id should not become a leaderboard row');
      }
    });

    test('survives fields that arrive as the wrong JSON type', () {
      final entry = _openRouterEntry()
        ..['pricing'] = ['not', 'an', 'object']
        ..['architecture'] = 'text->text'
        ..['benchmarks'] = 42;
      final model = parseOpenRouterModel(entry, nowMs: 1);
      expect(model, isNotNull);
      expect(model!.inputPricePerM, isNull);
      expect(model.inputModalities, isEmpty);
      expect(model.llmStatsIndex, isNull);
    });

    test('code arena prefers the code category over the mean', () {
      final model = parseOpenRouterModel(
        _openRouterEntry(designArena: const [
          {'arena': 'agents', 'category': 'androidnative', 'elo': 9999},
          {'arena': 'models', 'category': 'website', 'elo': 1300},
          {'arena': 'models', 'category': 'codecategories', 'elo': 1333, 'rank': 4},
        ]),
        nowMs: 1,
      )!;
      expect(model.codeArena, 1333);
      expect(model.codeArenaRank, 4);
    });

    test('code arena falls back to the mean of the model arena only', () {
      final model = parseOpenRouterModel(
        _openRouterEntry(designArena: const [
          {'arena': 'agents', 'category': 'androidnative', 'elo': 9999},
          {'arena': 'models', 'category': 'website', 'elo': 1300},
          {'arena': 'models', 'category': 'gamedev', 'elo': 1400},
        ]),
        nowMs: 1,
      )!;
      expect(model.codeArena, 1350);
      expect(model.codeArenaRank, isNull);
    });
  });

  group('splitEffortSuffix', () {
    test('recognises a bare tier in parentheses', () {
      expect(splitEffortSuffix('GPT-5.6 Sol (max)'), ('GPT-5.6 Sol', 'max'));
      expect(splitEffortSuffix('gpt-oss-20B (high)'), ('gpt-oss-20B', 'high'));
    });

    test('finds the tier inside a longer descriptive phrase', () {
      // Artificial Analysis describes Anthropic's variants this way rather
      // than with the bare tier name — this is the exact shape that let
      // every one of these rows silently fail to become a graph point.
      expect(
        splitEffortSuffix('Claude Opus 5 (Adaptive Reasoning, Max Effort)'),
        ('Claude Opus 5', 'max'),
      );
      expect(
        splitEffortSuffix('Claude Opus 5 (Adaptive Reasoning, Xhigh Effort)'),
        ('Claude Opus 5', 'xhigh'),
      );
    });

    test('does not mistake "xhigh" for "high"', () {
      final (base, effort) =
          splitEffortSuffix('Some Model (Adaptive Reasoning, Xhigh Effort)');
      expect(base, 'Some Model');
      expect(effort, 'xhigh');
    });

    test('leaves a non-effort parenthetical alone', () {
      expect(splitEffortSuffix('Claude Opus 5 (Preview)'),
          ('Claude Opus 5 (Preview)', null));
      expect(splitEffortSuffix('Plain Model Name'), ('Plain Model Name', null));
    });
  });

  group('AiModel.mergedWith', () {
    test('a later source refines earlier values but never blanks them', () {
      final base = parseOpenRouterModel(_openRouterEntry(), nowMs: 1)!;
      final overlay = AiModel(
        id: base.id,
        slug: base.slug,
        name: base.name,
        vendor: base.vendor,
        vendorName: base.vendorName,
        updatedAtMs: 2,
        reasoningIndex: 71.4,
        speedTokensPerSec: 50,
        sources: const ['artificial-analysis'],
      );
      final merged = base.mergedWith(overlay);

      expect(merged.reasoningIndex, 71.4);
      expect(merged.speedTokensPerSec, 50);
      // Everything the overlay said nothing about survives.
      expect(merged.inputPricePerM, closeTo(5.0, 1e-9));
      expect(merged.codingIndex, 78.0);
      expect(merged.contextTokens, 1000000);
      expect(merged.sources, containsAll(['openrouter', 'artificial-analysis']));
    });

    test('open weights latch on once any source confirms a repo', () {
      final closed = parseOpenRouterModel(_openRouterEntry(), nowMs: 1)!;
      final open = AiModel(
        id: closed.id,
        slug: closed.slug,
        name: closed.name,
        vendor: closed.vendor,
        vendorName: closed.vendorName,
        updatedAtMs: 2,
        openWeights: true,
        licenseId: 'apache-2.0',
      );
      expect(closed.mergedWith(open).openWeights, isTrue);
      // And a later overlay that says nothing about it doesn't reclose it.
      expect(closed.mergedWith(open).mergedWith(closed).openWeights, isTrue);
    });
  });

  group('parseFeed', () {
    test('reads RSS 2.0 items, CDATA and RFC-822 dates', () {
      final items = parseFeed('''
<rss><channel>
<item>
  <title><![CDATA[Claude Opus 5 is here]]></title>
  <link>https://example.com/a</link>
  <pubDate>Tue, 12 Aug 2026 10:00:00 GMT</pubDate>
  <description>&lt;p&gt;A &amp;amp; B&lt;/p&gt;</description>
</item>
</channel></rss>
''', 'Example');
      expect(items, hasLength(1));
      expect(items.single.title, 'Claude Opus 5 is here');
      expect(items.single.url, 'https://example.com/a');
      expect(items.single.summary, 'A & B');
      expect(
        DateTime.fromMillisecondsSinceEpoch(items.single.publishedAtMs,
            isUtc: true),
        DateTime.utc(2026, 8, 12, 10),
      );
    });

    test('reads Atom entries, whose link is an attribute', () {
      final items = parseFeed('''
<feed>
<entry>
  <title>Qwen3.8 released</title>
  <link rel="alternate" href="https://example.com/b"/>
  <published>2026-08-12T10:00:00Z</published>
  <summary>Weights on the hub.</summary>
</entry>
</feed>
''', 'Example');
      expect(items.single.url, 'https://example.com/b');
      expect(items.single.title, 'Qwen3.8 released');
    });

    test('unescapes Markdown-escaped titles', () {
      final items = parseFeed(
        '<feed><entry><title>LFM2.5 Q4\\_0 Checkpoints</title>'
        '<link href="https://example.com/c"/></entry></feed>',
        'Example',
      );
      expect(items.single.title, 'LFM2.5 Q4_0 Checkpoints');
    });

    test('a page that is not a feed yields nothing rather than throwing', () {
      // A docs site answering 200 with its HTML 404 page is the real case
      // this guards; the refresh reports it as a failed source.
      expect(parseFeed('<!doctype html><html><body>Not a feed</body></html>',
              'Example'),
          isEmpty);
    });

    test('gives the same item the same id across polls', () {
      String idOf() => parseFeed(
            '<feed><entry><title>T</title>'
            '<link href="https://example.com/same"/></entry></feed>',
            'Example',
          ).single.id;
      expect(idOf(), idOf());
    });
  });

  group('parseAnthropicNews', () {
    // Trimmed from the live page: a featured card and the same article's list
    // row, a list-only row, and a dateless nav link into /news.
    const page = '''
<a href="/news/improving-alignment-security-efforts" class="Card_x1"><div class="m"><span class="s">Announcements</span><time class="d">Aug 31, 2026</time></div><h4 class="t">Improving our alignment and security efforts</h4><p class="b">We are sharing some of the changes we&#x27;ve made. More detail follows.</p></a>
<li><a href="/news/accenture-embedded-evaluation" class="List_y2"><div class="m"><time class="d">Sep 18, 2026</time><span class="s">Announcements</span></div><span class="t"> Partnering with Accenture on embedded evaluation</span></a></li>
<li><a href="/news/improving-alignment-security-efforts" class="List_y2"><div class="m"><time class="d">Aug 31, 2026</time><span class="s">Announcements</span></div><span class="t">Improving our alignment and security efforts</span></a></li>
<a href="https://www.anthropic.com/news/announcing-our-updated-responsible-scaling-policy" class="n">Responsible Scaling Policy</a>
''';

    test('reads cards and list rows, merging duplicates', () {
      final items = parseAnthropicNews(page, 'Anthropic');
      expect(items.map((i) => i.url), [
        'https://www.anthropic.com/news/improving-alignment-security-efforts',
        'https://www.anthropic.com/news/accenture-embedded-evaluation',
      ]);
      final featured = items.first;
      expect(featured.title, 'Improving our alignment and security efforts');
      expect(featured.summary,
          startsWith("We are sharing some of the changes we've made."));
      expect(
        DateTime.fromMillisecondsSinceEpoch(featured.publishedAtMs,
            isUtc: true),
        DateTime.utc(2026, 8, 31),
      );
    });

    test('the list-row title excludes the date and category', () {
      final items = parseAnthropicNews(page, 'Anthropic');
      expect(
          items.last.title, 'Partnering with Accenture on embedded evaluation');
      expect(items.last.summary, isNull);
    });

    test('reads the date-beside-the-link layout', () {
      // Trimmed from the live page (Dec 2026): two tiles whose <header> date
      // precedes the title link, one leaving /news, then a list row whose
      // date follows its title link and a hidden details copy of that link.
      const page = '''
<nav><a href="/news"><h3>News</h3></a></nav><main>
<article class="t"><header><p><a href="/news/announcements">Announcements</a></p><time>Nov 9, 2026</time></header><a href="/claude-fable-and-mythos-5-2"><h2>Introducing Claude Fable 5.2</h2><p>Our most capable models.</p></a></article>
<article class="t"><header><p><a href="/news/announcements">Announcements</a></p><time>Oct 18, 2026</time></header><a aria-hidden="true" href="/news/public-benefit-fund"><img alt="x"/></a><a href="/news/public-benefit-fund"><h3>Investing in the public benefit</h3><p>A new fund.</p></a></article>
<ul><li class="r"><div class="s"><div class="title"><a href="/news/joint-statement-pqc"><span><h3>Joint statement on post-quantum cryptography</h3></span></a></div><div class="c"><a href="/news/security">Security</a></div><div class="d"><time>Dec 2, 2026</time></div></div><div class="details"><div>Dec 2, 2026</div><a tabindex="-1" href="/news/joint-statement-pqc"><h3>Joint statement on post-quantum cryptography</h3></a></div></li></ul>
</main>''';
      final items = parseAnthropicNews(page, 'Anthropic');
      String day(int ms) => DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true)
          .toIso8601String()
          .substring(0, 10);
      expect({for (final i in items) i.url: day(i.publishedAtMs)}, {
        'https://www.anthropic.com/claude-fable-and-mythos-5-2': '2026-11-09',
        'https://www.anthropic.com/news/public-benefit-fund': '2026-10-18',
        'https://www.anthropic.com/news/joint-statement-pqc': '2026-12-02',
      });
      expect(items.first.summary, 'Our most capable models.');
      expect(items.last.title, 'Joint statement on post-quantum cryptography');
    });

    test('a page with no dated articles yields nothing', () {
      expect(parseAnthropicNews('<html><a href="/news/x">X</a></html>', 'A'),
          isEmpty);
    });
  });

  group('AiModelCatalogStore', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('luma_ai_catalog_test');
    });

    tearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    AiModel model(String id, {double? index}) => AiModel(
          id: id,
          slug: id.split('/').last,
          name: id.split('/').last,
          vendor: id.split('/').first,
          vendorName: 'Vendor',
          updatedAtMs: 1,
          llmStatsIndex: index,
        );

    test('reports which ids are new, and only the new ones', () async {
      final store = await AiModelCatalogStore.open(dir.path);
      expect(await store.upsertModels([model('a/one'), model('a/two')]),
          unorderedEquals(['a/one', 'a/two']));
      expect(await store.upsertModels([model('a/one'), model('a/three')]),
          ['a/three']);
      expect(store.modelCount, 3);
    });

    test('keeps a model an upstream stopped listing', () async {
      final store = await AiModelCatalogStore.open(dir.path);
      await store.upsertModels([model('a/one'), model('a/two')]);
      await store.upsertModels([model('a/one')]);
      // A provider dropping a model from one response must not erase it.
      expect(store.byId('a/two'), isNotNull);
    });

    test('retireRatingsExcept blanks scores from a retired index scale',
        () async {
      final store = await AiModelCatalogStore.open(dir.path);
      // 63.1 is Opus 5 on AA's previous scale; 50.7 is the same model on the
      // current one. Left alone, the old number outranks every live model.
      await store.upsertModels([
        model('a/current', index: 50.7),
        model('a/retired', index: 63.1),
        model('a/unrated'),
      ]);

      expect(await store.retireRatingsExcept({'a/current'}), ['a/retired']);
      expect(store.byId('a/current')!.llmStatsIndex, 50.7);
      expect(store.byId('a/retired')!.llmStatsIndex, isNull);
      // Still on the board, just without a rating — not deleted.
      expect(store.byId('a/retired'), isNotNull);
      // Nothing to clear, so nothing is reported as cleared.
      expect(await store.retireRatingsExcept({'a/current'}), isEmpty);
    });

    test('retireRatingsExcept keeps everything a rating is not derived from',
        () async {
      final store = await AiModelCatalogStore.open(dir.path);
      await store.upsertModels([
        AiModel(
          id: 'a/one',
          slug: 'one',
          name: 'One',
          vendor: 'a',
          vendorName: 'Vendor',
          updatedAtMs: 1,
          llmStatsIndex: 63.1,
          codingIndex: 73.6,
          agentIndex: 39.5,
          contextTokens: 200000,
          inputPricePerM: 5,
          openWeights: true,
          licenseName: 'MIT',
        ),
      ]);

      await store.retireRatingsExcept(const {});
      final m = store.byId('a/one')!;
      expect(m.llmStatsIndex, isNull);
      expect(m.codingIndex, isNull);
      expect(m.agentIndex, isNull);
      expect(m.contextTokens, 200000);
      expect(m.inputPricePerM, 5);
      expect(m.openWeights, isTrue);
      expect(m.licenseName, 'MIT');
    });

    test('pruneVendorsNotIn removes only disallowed vendors, permanently',
        () async {
      final store = await AiModelCatalogStore.open(dir.path);
      await store.upsertModels(
          [model('openai/gpt'), model('baidu/ernie'), model('qwen/max')]);

      final removed = await store.pruneVendorsNotIn({'openai', 'qwen'});
      expect(removed, ['baidu/ernie']);
      expect(store.byId('baidu/ernie'), isNull);
      expect(store.byId('openai/gpt'), isNotNull);
      expect(store.byId('qwen/max'), isNotNull);

      // A later upsertModels can't bring it back on its own — the vendor
      // filter runs upstream of the store, so nothing should be re-adding
      // pruned vendors in the first place.
      await store.upsertModels([model('a/one')]);
      expect(store.byId('baidu/ernie'), isNull);
    });

    test('sorts rated models first and leaves unrated ones at the end',
        () async {
      final store = await AiModelCatalogStore.open(dir.path);
      await store.upsertModels([
        model('a/unrated'),
        model('a/low', index: 10),
        model('a/high', index: 90),
      ]);
      expect([for (final m in store.models) m.id],
          ['a/high', 'a/low', 'a/unrated']);
    });

    test('round-trips through disk', () async {
      final store = await AiModelCatalogStore.open(dir.path);
      await store.upsertModels([model('a/one', index: 42)]);
      await store.upsertNews([
        const AiNewsItem(
          id: 'n1',
          title: 'T',
          url: 'https://example.com',
          source: 'Example',
          publishedAtMs: 5,
        ),
      ]);

      final reopened = await AiModelCatalogStore.open(dir.path);
      expect(reopened.modelCount, 1);
      expect(reopened.byId('a/one')?.llmStatsIndex, 42);
      expect(reopened.news.single.title, 'T');
      expect(reopened.etag, store.etag);
    });

    test('the etag moves when the catalogue does', () async {
      final store = await AiModelCatalogStore.open(dir.path);
      final before = store.etag;
      await store.upsertModels([model('a/one')]);
      expect(store.etag, isNot(before));
    });

    test('news is kept newest-first and capped', () async {
      final store = await AiModelCatalogStore.open(dir.path);
      await store.upsertNews([
        for (var i = 0; i < kAiNewsRetained + 10; i++)
          AiNewsItem(
            id: 'n$i',
            title: 'T$i',
            url: 'https://example.com/$i',
            source: 'Example',
            publishedAtMs: i,
          ),
      ]);
      expect(store.news, hasLength(kAiNewsRetained));
      expect(store.news.first.publishedAtMs,
          greaterThan(store.news.last.publishedAtMs));
    });

    test('a corrupt catalogue file starts empty rather than refusing to boot',
        () async {
      await File('${dir.path}${Platform.pathSeparator}ai_models.json')
          .writeAsString('{not json');
      final store = await AiModelCatalogStore.open(dir.path);
      expect(store.modelCount, 0);
    });
  });

  group('display names', () {
    test('known vendors and licences read as names', () {
      expect(vendorDisplayName('moonshotai'), 'Moonshot AI');
      expect(vendorDisplayName('x-ai'), 'xAI');
      expect(licenseDisplayName('apache-2.0'), 'Apache 2.0');
      expect(licenseDisplayName('mit'), 'MIT');
    });

    test('an unknown vendor or licence still reads as a name, not a slug', () {
      expect(vendorDisplayName('brand-new-lab'), 'Brand New Lab');
      expect(licenseDisplayName('some-new-license'), 'Some New License');
    });
  });

  group('aaOverlays', () {
    AiModel known(String id, String name) => AiModel(
          id: id,
          slug: id.split('/').last,
          name: name,
          vendor: id.split('/').first,
          vendorName: vendorDisplayName(id.split('/').first),
          updatedAtMs: 0,
          llmStatsIndex: 12,
        );

    Map<String, dynamic> row(String name, double intelligence,
            {double? coding}) =>
        {
          'name': name,
          'evaluations': {
            'artificial_analysis_intelligence_index': intelligence,
            if (coding != null) 'artificial_analysis_coding_index': coding,
          },
        };

    test('a model AA lists only per effort tier still gets a rating', () {
      // Why the intelligence column used to read low: AA has no bare
      // "Claude Opus 5" row, only "(medium)", "(high)" and "(max)".
      final out = aaOverlays([
        row('Claude Opus 5 (medium)', 45),
        row('Claude Opus 5 (high)', 48),
        row('Claude Opus 5 (max)', 50.7),
      ], [
        known('anthropic/claude-opus-5', 'Claude Opus 5')
      ]);

      expect(out, hasLength(1));
      expect(out.single.llmStatsIndex, 50.7);
      expect(
        out.single.effortProfiles.map((e) => e.effort),
        ['medium', 'high', 'max'],
      );
    });

    test('the best tier outranks a lower bare row but inherits its gaps', () {
      final out = aaOverlays([
        row('GPT-6 Astra', 45, coding: 30),
        row('GPT-6 Astra (max)', 52.8),
      ], [
        known('openai/gpt-6-astra', 'GPT-6 Astra')
      ]);

      expect(out.single.llmStatsIndex, 52.8);
      expect(out.single.codingIndex, 30);
    });

    test('a non-reasoning row never stands in as the rating', () {
      final out = aaOverlays([
        row('GPT-6 Astra (Non-reasoning)', 45),
        row('GPT-6 Astra (high)', 51),
      ], [
        known('openai/gpt-6-astra', 'GPT-6 Astra')
      ]);

      expect(out.single.llmStatsIndex, 51);
      expect(out.single.effortProfiles, hasLength(1));
    });

    test('reads speed, latency and GPQA from the v2 language API shape', () {
      final out = aaOverlays([
        {
          'name': 'GPT-6 Astra',
          'evaluations': {
            'artificial_analysis_intelligence_index': 45.0,
            'gpqa_diamond': 0.8,
          },
          'performance': {
            'median_output_tokens_per_second': 120.5,
            'median_time_to_first_token_seconds': 0.65,
          },
        },
      ], [
        known('openai/gpt-6-astra', 'GPT-6 Astra')
      ]);

      expect(out.single.speedTokensPerSec, 120.5);
      expect(out.single.latencyMs, 650);
      expect(out.single.reasoningIndex, 80);
    });

    test('prefers performance_v3 and survives the old performance going null',
        () {
      final out = aaOverlays([
        {
          'name': 'GPT-6 Astra',
          'evaluations': {'artificial_analysis_intelligence_index': 45.0},
          'performance_v3': {
            'mean_output_tokens_per_second': 98.2,
            'mean_time_to_first_token_seconds': 1.2,
            'mean_time_to_first_answer_token_seconds': 9.5,
          },
          'performance': {
            'median_output_tokens_per_second': null,
            'median_time_to_first_token_seconds': null,
          },
        },
        {
          'name': 'Claude Opus 5.5',
          'evaluations': {'artificial_analysis_intelligence_index': 54.0},
          'performance_v3': null,
          'performance': {
            'median_output_tokens_per_second': 76.0,
            'median_time_to_first_token_seconds': 2.0,
          },
        },
      ], [
        known('openai/gpt-6-astra', 'GPT-6 Astra'),
        known('anthropic/claude-opus-5.5', 'Claude Opus 5.5'),
      ]);

      final byId = {for (final m in out) m.id: m};
      expect(byId['openai/gpt-6-astra']!.speedTokensPerSec, 98.2);
      expect(byId['openai/gpt-6-astra']!.latencyMs, 1200);
      expect(byId['anthropic/claude-opus-5.5']!.speedTokensPerSec, 76.0);
      expect(byId['anthropic/claude-opus-5.5']!.latencyMs, 2000);
    });

    test('each effort tier keeps its own scores, speed and price', () {
      final out = aaOverlays([
        {
          'name': 'Claude Opus 5.5 (high)',
          'evaluations': {
            'artificial_analysis_intelligence_index': 54.0,
            'artificial_analysis_coding_index': 48.0,
          },
          'performance': {'median_output_tokens_per_second': 76.0},
          'pricing': {
            'price_1m_input_tokens': 5.0,
            'price_1m_output_tokens': 25.0,
          },
        },
        row('Claude Opus 5.5 (max)', 58, coding: 52),
      ], [
        known('anthropic/claude-opus-5.5', 'Claude Opus 5.5')
      ]);

      final [high, max] = out.single.effortProfiles;
      expect(high.effort, 'high');
      expect(high.codingIndex, 48);
      expect(high.speedTokensPerSec, 76);
      expect(high.inputPricePerM, 5);
      expect(high.outputPricePerM, 25);
      expect(max.codingIndex, 52);
      expect(max.speedTokensPerSec, isNull);

      final roundTrip = AiEffortProfile.fromJson(high.toJson());
      expect(roundTrip.codingIndex, 48);
      expect(roundTrip.inputPricePerM, 5);
    });

    test('rows for models the catalogue does not carry are dropped', () {
      expect(aaOverlays([row('Some Other Model (max)', 40)], []), isEmpty);
    });
  });
}
