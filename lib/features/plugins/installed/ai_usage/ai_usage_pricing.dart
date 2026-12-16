import 'ai_usage_pricing_anthropic.dart';
import 'ai_usage_pricing_freebuff.dart';
import 'ai_usage_pricing_gemini.dart';
import 'ai_usage_pricing_luma.dart';
import 'ai_usage_pricing_opencode.dart';
import 'ai_usage_pricing_openai.dart';
import 'ai_usage_pricing_openrouter.dart';
import 'ai_usage_pricing_rates.dart';
import 'ai_usage_source.dart';

export 'ai_usage_pricing_anthropic.dart';
export 'ai_usage_pricing_freebuff.dart';
export 'ai_usage_pricing_gemini.dart';
export 'ai_usage_pricing_luma.dart';
export 'ai_usage_pricing_opencode.dart';
export 'ai_usage_pricing_openai.dart';
export 'ai_usage_pricing_openrouter.dart';
export 'ai_usage_pricing_rates.dart';

/// Muse Ember 1.1's list price. It has no separate cache-write rate, so those
/// tokens are charged as plain input.
const AiPricingRates kMuseEmber11Pricing = AiPricingRates(
  input: 0.07,
  output: 0.35,
  cacheWrite: 0.07,
  cacheRead: 0.002,
);

final _museEmber11 = RegExp(
  r'(?:^|/)muse-ember-1\.1(?:-\d{4,8})?(?:[:-]free)?$',
);

/// The price shown for Nemotron 3.5 Super VL's free endpoint. It has no
/// separate cache-write rate, so those tokens are charged as plain input.
const AiPricingRates kNemotron35SuperVlPricing = AiPricingRates(
  input: 0.06,
  output: 0.35,
  cacheWrite: 0.06,
  cacheRead: 0.01,
);

final _nemotron35SuperVlFree = RegExp(
  r'(?:^|/)nemotron-3\.5-super-vl(?:-\d{4,8})?[:-]free$',
);

/// The fixed list price of a model whose free endpoint is shown at the paid
/// rate too, or null for every other model. Applies whichever tool or
/// provider the turn went through, ahead of the live OpenRouter list, which
/// has the free endpoint at $0.
AiPricingRates? listPricingFor(String? model) {
  if (model == null) return null;
  final id = model.trim().toLowerCase();
  if (_museEmber11.hasMatch(id)) return kMuseEmber11Pricing;
  if (_nemotron35SuperVlFree.hasMatch(id)) return kNemotron35SuperVlPricing;
  return null;
}

/// Antigravity's own UI names the model in prose (e.g. `"Gemini 3.1 Pro
/// (High)"`, `"Claude Opus 4.6 (Thinking)"`) rather than a raw API slug.
/// Tries Gemini first, then falls back to Anthropic's family-word matching
/// for Claude-named turns — which only ever resolves via that table's
/// family fallback (never its exact/dated-prefix tiers, since those expect
/// slugs like `"claude-opus-4-6"`, not this prose form), so a detected
/// "Claude Opus 4.6" always prices as whatever's currently the newest known
/// Opus rate rather than a version-specific one. Accepted: this is already
/// an estimate stacked on an estimate (Antigravity's token counts
/// themselves are derived from message length, not metered).
AiPricingRates? _antigravityPricingFor(String? model) {
  if (model == null) return null;
  final stripped = stripReasoningEffortSuffix(model);
  final gemini = geminiPricingFor(stripped);
  if (gemini != null) return gemini;
  if (isAnthropicBillableModel(stripped)) return anthropicPricingFor(stripped);
  return null;
}

/// opencode's scanner stores each turn's model as `"<providerID>/<modelID>"`
/// (see `opencode_scanner.dart`) since a single turn can go through any
/// provider the user configured. Every provider OpenCode can route through
/// is priced — as if reached with a normal paid API key, never accepted at
/// face value from the tool's own report — because a model isn't free just
/// because a promo/contributor tier or a subscription-backed integration
/// makes a turn cost the user $0 out of pocket:
///
/// - Anthropic and OpenAI use this app's own exact per-model tables (same
///   ones Claude Code/Codex CLI's turns use).
/// - `'opencode'` is OpenCode's own Zen catalog — see [opencodeZenPricingFor].
/// - Every other provider (MiniMax, DeepSeek, OpenRouter, a local runtime,
///   a provider this app has never heard of, ...) resolves via
///   [opencodeProviderPricingFor], which always returns a rate — a real $0
///   for a local runtime, a named estimate for a known third-party
///   provider, or a generic fallback for anything else.
///
/// The only way this returns null is a model string with no `providerID`
/// prefix at all (see [splitOpencodeModel]) — nothing to price against.
AiPricingRates? _opencodePricingFor(String model) {
  final split = splitOpencodeModel(model);
  if (split == null) return null;
  final (provider, modelId) = split;
  // Exact per-model lookup first, then OpenRouter's listed price for the
  // same model, and only then the provider-level estimate below, so a model
  // this app has no table for still prices at a real rate when OpenRouter
  // sells it. A local runtime stays at its real $0.
  final exact = switch (provider) {
    'anthropic' => anthropicPricingFor(modelId),
    'openai' => openAiPricingFor(modelId),
    'opencode' => opencodeZenPricingFor(modelId),
    _ => null,
  };
  if (exact != null) return exact;
  if (!kOpencodeLocalProviders.contains(provider)) {
    final listed = openRouterPricingFor(modelId, provider: provider);
    if (listed != null) return listed;
  }
  return opencodeProviderPricingFor(provider);
}

/// A Freebuff turn's model is either a `"<providerID>/<modelID>"` pair from
/// its own native multi-provider catalog, or a bare slug from an embedded
/// Claude Code/Codex CLI thread (see `splitFreebuffModel`'s doc). Anthropic
/// and OpenAI both route to this app's own exact tables either way — with or
/// without the provider prefix, since [anthropicPricingFor]/
/// [openAiPricingFor] already substring-match regardless. Every other
/// provider resolves via [freebuffProviderPricingFor], which always returns
/// a rate, for the same "measured by normal standards" reasoning
/// `_opencodePricingFor` documents. A bare slug that isn't a recognized
/// Anthropic or OpenAI model (Freebuff's own default harness, e.g. GLM) has
/// no provider to key off of, so it prices at the generic fallback rather
/// than going unbillable. Freebuff's catalog writes Claude versions with a
/// dot (`claude-opus-4.8`), so those are dashed before the Anthropic lookup.
AiPricingRates _freebuffPricingFor(String model) {
  final split = splitFreebuffModel(model);
  final provider = split?.$1.toLowerCase();
  final modelId = split?.$2 ?? model;
  if (provider == 'anthropic' || isAnthropicBillableModel(modelId)) {
    return anthropicPricingFor(modelId.replaceAll('.', '-')) ??
        kFreebuffGenericProviderFallback;
  }
  if (provider == 'openai' || isOpenAiBillableModel(modelId)) {
    return openAiPricingFor(modelId) ?? kFreebuffGenericProviderFallback;
  }
  if (provider != null && kOpencodeLocalProviders.contains(provider)) {
    return freebuffProviderPricingFor(provider);
  }
  final listed = openRouterPricingFor(modelId, provider: provider);
  if (listed != null) return listed;
  if (provider == null) return kFreebuffGenericProviderFallback;
  return freebuffProviderPricingFor(provider);
}

// Resolved answers per (source, model). The tables are constant, a range
// holds a few dozen distinct models, and every aggregation asks once per
// turn, so the substring matching below runs once per model, not per turn.
final Map<(AiUsageSource, String?), bool> _billableCache = {};
final Map<(AiUsageSource, String?), AiPricingRates?> _pricingCache = {};

// Which OpenRouter price list the two caches above were filled against. A
// fresh list can turn an unpriced model into a priced one, so they are
// dropped whenever it changes.
int _cachedPriceBookVersion = -1;

void _syncCachesWithPriceBook() {
  final version = OpenRouterPriceBook.instance.version;
  if (version == _cachedPriceBookVersion) return;
  _cachedPriceBookVersion = version;
  _billableCache.clear();
  _pricingCache.clear();
}

/// Whether [model] is a recognized, priced model for [source]. Anything else
/// is grouped as "Other" in the UI, with cost shown as n/a. For Antigravity,
/// "recognized" means its detected model matched a known Gemini or Claude
/// family (see [_antigravityPricingFor]) — its cost is always shown more
/// tentatively than Claude Code/Codex's exact figures, since the token
/// counts feeding into it are themselves estimated from message length, not
/// metered.
///
/// For OpenCode, this is true for almost every well-formed turn — see
/// [_opencodePricingFor]'s doc for why every provider it can route through
/// prices, deliberately, rather than only the ones this app knows exactly.
/// The only way an OpenCode turn reads as unbillable is a stored model
/// string with no `providerID` prefix at all.
bool isBillableModel(AiUsageSource source, String? model) {
  _syncCachesWithPriceBook();
  return _billableCache.putIfAbsent(
      (source, model),
      () => listPricingFor(model) != null || _resolveBillable(source, model));
}

bool _resolveBillable(AiUsageSource source, String? model) => switch (source) {
      AiUsageSource.claudeCode => isAnthropicBillableModel(model),
      AiUsageSource.codexCli => isOpenAiBillableModel(model),
      AiUsageSource.antigravity => _antigravityPricingFor(model) != null,
      AiUsageSource.opencode => model != null && _opencodePricingFor(model) != null,
      // See _freebuffPricingFor's doc: every well-formed Freebuff turn
      // prices, the same way every opencode turn does.
      AiUsageSource.freebuff => model != null && model.isNotEmpty,
      AiUsageSource.luma => lumaPricingFor(model) != null,
      AiUsageSource.openRouter => _openRouterPricingFor(model) != null,
    };

/// Resolves [model]'s pricing rates for [source], or null if unrecognized.
AiPricingRates? pricingFor(AiUsageSource source, String? model) {
  _syncCachesWithPriceBook();
  return _pricingCache.putIfAbsent(
      (source, model),
      () => listPricingFor(model) ?? _resolvePricing(source, model));
}

AiPricingRates? _resolvePricing(AiUsageSource source, String? model) => switch (source) {
      AiUsageSource.claudeCode => anthropicPricingFor(model),
      AiUsageSource.codexCli => openAiPricingFor(model),
      AiUsageSource.antigravity => _antigravityPricingFor(model),
      AiUsageSource.opencode => model == null ? null : _opencodePricingFor(model),
      AiUsageSource.freebuff =>
        model == null || model.isEmpty ? null : _freebuffPricingFor(model),
      AiUsageSource.luma => lumaPricingFor(model),
      AiUsageSource.openRouter => _openRouterPricingFor(model),
    };

AiPricingRates? _openRouterPricingFor(String? model) {
  if (model == null) return null;
  if (model.toLowerCase().endsWith(':free')) {
    return const AiPricingRates(input: 0, output: 0, cacheRead: 0, cacheWrite: 0);
  }
  return openRouterPricingFor(model);
}

/// Estimated USD cost of one turn's token usage, or 0 for a non-billable /
/// unrecognized model.
double costForTurn(
  AiUsageSource source,
  String? model,
  int inputTokens,
  int outputTokens,
  int cacheReadTokens,
  int cacheCreationTokens,
) {
  if (!isBillableModel(source, model)) return 0;
  final rates = pricingFor(source, model);
  if (rates == null) return 0;
  return inputTokens * rates.input / 1e6 +
      outputTokens * rates.output / 1e6 +
      cacheReadTokens * rates.cacheRead / 1e6 +
      cacheCreationTokens * rates.cacheWrite / 1e6;
}
