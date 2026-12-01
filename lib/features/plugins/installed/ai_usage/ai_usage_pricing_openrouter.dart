import 'ai_usage_pricing_rates.dart';

/// One model's rates as OpenRouter lists them.
class OpenRouterPrice {
  const OpenRouterPrice({
    required this.id,
    required this.rates,
    this.createdMs = 0,
  });

  /// OpenRouter's `<vendor>/<slug>` id, lowercased.
  final String id;
  final AiPricingRates rates;

  /// When OpenRouter added the model; the newest wins a tie between two
  /// equally close matches, so `codestral-latest` lands on the current
  /// Codestral rather than an older snapshot.
  final int createdMs;
}

/// The last price list fetched from OpenRouter's public model catalogue, used
/// to price any model luma's own tables do not know. Pure lookup, no I/O:
/// `openrouter_price_loader.dart` fills it, and the dashboard's worker
/// isolate gets its own copy through [adopt].
class OpenRouterPriceBook {
  OpenRouterPriceBook._();

  static final OpenRouterPriceBook instance = OpenRouterPriceBook._();

  List<OpenRouterPrice> _prices = const [];
  Map<String, OpenRouterPrice> _byId = const {};
  Map<String, OpenRouterPrice> _bySlug = const {};
  List<(OpenRouterPrice, List<String>)> _fuzzy = const [];

  /// Bumped on every change, so memoized price answers can tell they are
  /// stale.
  int get version => _version;
  int _version = 0;

  bool get isEmpty => _prices.isEmpty;

  /// What [adopt] needs to rebuild this book somewhere else.
  List<OpenRouterPrice> get prices => _prices;

  /// Replaces the whole price list.
  void adopt(List<OpenRouterPrice> prices) {
    final byId = <String, OpenRouterPrice>{};
    final bySlug = <String, OpenRouterPrice>{};
    final fuzzy = <(OpenRouterPrice, List<String>)>[];
    for (final price in prices) {
      byId[price.id] = price;
      if (price.id.contains(':')) continue;
      if (price.rates.input <= 0 && price.rates.output <= 0) continue;
      final slug = _slugOf(price.id);
      final existing = bySlug[slug];
      if (existing == null || price.createdMs > existing.createdMs) {
        bySlug[slug] = price;
      }
      fuzzy.add((price, _tokens(slug)));
    }
    _prices = List.unmodifiable(prices);
    _byId = byId;
    _bySlug = bySlug;
    _fuzzy = fuzzy;
    _version++;
  }

  /// Rates for [model], or null when nothing in the list is a confident
  /// match. [provider] is whichever provider the turn went through (luma's
  /// `google`, opencode's `mistral`, …); when it names a known vendor the
  /// search stays inside that vendor's models.
  ///
  /// Tried in order: the exact OpenRouter id, the exact slug, then a token
  /// match where every word of the model name appears in order in the
  /// candidate's (`gemma-4-26b-it` → `gemma-4-26b-a4b-it`,
  /// `codestral-latest` → `codestral-2508`), preferring the fewest extra
  /// words and then the newest model. A trailing date snapshot that is not
  /// listed falls back to the same model's other snapshots.
  AiPricingRates? lookup(String model, {String? provider}) {
    if (_prices.isEmpty) return null;
    var m = model.trim().toLowerCase();
    if (m.startsWith('models/')) m = m.substring('models/'.length);
    if (m.isEmpty) return null;

    final exact = _byId[m];
    if (exact != null) return exact.rates;

    String? vendor = _vendorFor(provider);
    var slug = m;
    final slash = m.lastIndexOf('/');
    if (slash >= 0) {
      vendor = _vendorFor(m.substring(0, m.indexOf('/'))) ?? vendor;
      slug = m.substring(slash + 1);
      if (vendor != null) {
        final hit = _byId['$vendor/$slug'];
        if (hit != null) return hit.rates;
      }
    }
    final colon = slug.indexOf(':');
    if (colon >= 0) slug = slug.substring(0, colon);
    if (slug.isEmpty) return null;

    final bySlug = _bySlug[slug];
    if (bySlug != null && (vendor == null || _vendorOf(bySlug.id) == vendor)) {
      return bySlug.rates;
    }

    var query = _tokens(slug)..removeWhere(_kNoiseTokens.contains);
    if (query.isEmpty) return null;
    final found = _bestTokenMatch(query, vendor);
    if (found != null) return found.rates;
    if (query.length > 1 && _isDateToken(query.last)) {
      query = query.sublist(0, query.length - 1);
      return _bestTokenMatch(query, vendor)?.rates;
    }
    return null;
  }

  OpenRouterPrice? _bestTokenMatch(List<String> query, String? vendor) {
    OpenRouterPrice? best;
    var bestExtra = 1 << 30;
    for (final (price, tokens) in _fuzzy) {
      if (vendor != null && _vendorOf(price.id) != vendor) continue;
      if (tokens.isEmpty || tokens.first != query.first) continue;
      if (!_isSubsequence(query, tokens)) continue;
      final extra = tokens.length - query.length;
      if (extra < bestExtra ||
          (extra == bestExtra && price.createdMs > best!.createdMs)) {
        best = price;
        bestExtra = extra;
      }
    }
    return best;
  }
}

/// Words that name a release channel rather than a model, dropped before a
/// token match.
const Set<String> _kNoiseTokens = {'latest', 'preview', 'exp', 'experimental'};

/// Provider ids luma, opencode and Freebuff use, mapped onto OpenRouter's
/// vendor prefix. A provider not listed here (a host such as Groq, the
/// server's `backend` or `openrouter` itself) leaves the search open across
/// every vendor.
const Map<String, String> _kOpenRouterVendors = {
  'anthropic': 'anthropic',
  'openai': 'openai',
  'google': 'google',
  'gemini': 'google',
  'mistral': 'mistralai',
  'mistralai': 'mistralai',
  'xai': 'x-ai',
  'x-ai': 'x-ai',
  'zai': 'z-ai',
  'z-ai': 'z-ai',
  'zhipuai': 'z-ai',
  'deepseek': 'deepseek',
  'moonshotai': 'moonshotai',
  'moonshot': 'moonshotai',
  'qwen': 'qwen',
  'alibaba': 'qwen',
  'minimax': 'minimax',
  'meta': 'meta-llama',
  'meta-llama': 'meta-llama',
  'cohere': 'cohere',
  'perplexity': 'perplexity',
  'nvidia': 'nvidia',
  'amazon': 'amazon',
  'microsoft': 'microsoft',
};

String? _vendorFor(String? provider) =>
    provider == null ? null : _kOpenRouterVendors[provider.toLowerCase()];

String _vendorOf(String id) {
  final slash = id.indexOf('/');
  return slash < 0 ? '' : id.substring(0, slash);
}

String _slugOf(String id) => id.substring(id.lastIndexOf('/') + 1);

List<String> _tokens(String slug) =>
    slug.split(RegExp(r'[-_.\s]+')).where((t) => t.isNotEmpty).toList();

bool _isDateToken(String token) => RegExp(r'^\d{4,8}$').hasMatch(token);

bool _isSubsequence(List<String> needle, List<String> haystack) {
  var i = 0;
  for (final token in haystack) {
    if (i < needle.length && token == needle[i]) i++;
  }
  return i == needle.length;
}

/// Rates for [model] from the OpenRouter price list, or null. See
/// [OpenRouterPriceBook.lookup].
AiPricingRates? openRouterPricingFor(String model, {String? provider}) =>
    OpenRouterPriceBook.instance.lookup(model, provider: provider);

/// Parses OpenRouter's `GET /api/v1/models` body. Prices there are USD per
/// token as decimal strings; a negative price (OpenRouter's router models,
/// whose price depends on where they route) is skipped.
List<OpenRouterPrice> parseOpenRouterModels(Object? decoded) {
  if (decoded is! Map || decoded['data'] is! List) return const [];
  final out = <OpenRouterPrice>[];
  for (final entry in decoded['data'] as List) {
    if (entry is! Map) continue;
    final id = entry['id'];
    final pricing = entry['pricing'];
    if (id is! String || id.isEmpty || pricing is! Map) continue;
    final input = _perMillion(pricing['prompt']);
    final output = _perMillion(pricing['completion']);
    if (input == null || output == null || input < 0 || output < 0) continue;
    final cacheRead = _perMillion(pricing['input_cache_read']);
    final cacheWrite = _perMillion(pricing['input_cache_write']);
    final created = entry['created'];
    out.add(OpenRouterPrice(
      id: id.toLowerCase(),
      rates: AiPricingRates(
        input: input,
        output: output,
        cacheRead: cacheRead == null || cacheRead < 0 ? 0 : cacheRead,
        cacheWrite: cacheWrite == null || cacheWrite < 0 ? input : cacheWrite,
      ),
      createdMs: created is num ? (created * 1000).toInt() : 0,
    ));
  }
  return out;
}

double? _perMillion(Object? value) {
  final perToken = switch (value) {
    final num n => n.toDouble(),
    final String s => double.tryParse(s),
    _ => null,
  };
  return perToken == null ? null : perToken * 1e6;
}

/// [prices] as JSON, for the on-disk cache; [openRouterPricesFromJson] reads
/// it back.
List<Map<String, Object>> openRouterPricesToJson(List<OpenRouterPrice> prices) => [
      for (final p in prices)
        {
          'id': p.id,
          'in': p.rates.input,
          'out': p.rates.output,
          'cr': p.rates.cacheRead,
          'cw': p.rates.cacheWrite,
          'at': p.createdMs,
        },
    ];

List<OpenRouterPrice> openRouterPricesFromJson(Object? decoded) {
  if (decoded is! List) return const [];
  final out = <OpenRouterPrice>[];
  for (final e in decoded) {
    if (e is! Map) continue;
    final id = e['id'];
    final input = e['in'];
    final output = e['out'];
    if (id is! String || input is! num || output is! num) continue;
    out.add(OpenRouterPrice(
      id: id,
      rates: AiPricingRates(
        input: input.toDouble(),
        output: output.toDouble(),
        cacheRead: (e['cr'] as num?)?.toDouble() ?? 0,
        cacheWrite: (e['cw'] as num?)?.toDouble() ?? input.toDouble(),
      ),
      createdMs: (e['at'] as num?)?.toInt() ?? 0,
    ));
  }
  return out;
}
