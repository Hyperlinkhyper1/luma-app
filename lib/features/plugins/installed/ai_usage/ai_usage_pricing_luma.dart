import 'ai_usage_pricing_anthropic.dart';
import 'ai_usage_pricing_gemini.dart';
import 'ai_usage_pricing_openai.dart';
import 'ai_usage_pricing_opencode.dart';
import 'ai_usage_pricing_openrouter.dart';
import 'ai_usage_pricing_rates.dart';
import 'ai_usage_source.dart';

/// Static Mistral API pricing for the models luma's "Luma Support" provider
/// can answer with. Manually maintained snapshot, effective Sep 2026 — needs
/// updating by hand as Mistral changes prices. Keys are slug prefixes, so a
/// `-latest` alias or a dated `-2509` snapshot both resolve. Mistral has no
/// separate cache pricing, so both cache rates are 0.
const Map<String, AiPricingRates> kMistralPricing = {
  'mistral-small': AiPricingRates(
    input: 0.10,
    output: 0.30,
    cacheWrite: 0,
    cacheRead: 0,
  ),
  'mistral-medium': AiPricingRates(
    input: 0.40,
    output: 2.00,
    cacheWrite: 0,
    cacheRead: 0,
  ),
  'mistral-large': AiPricingRates(
    input: 0.50,
    output: 1.50,
    cacheWrite: 0,
    cacheRead: 0,
  ),
  'magistral-small': AiPricingRates(
    input: 0.50,
    output: 1.50,
    cacheWrite: 0,
    cacheRead: 0,
  ),
  'magistral-medium': AiPricingRates(
    input: 2.00,
    output: 5.00,
    cacheWrite: 0,
    cacheRead: 0,
  ),
  'ministral-8b': AiPricingRates(
    input: 0.10,
    output: 0.10,
    cacheWrite: 0,
    cacheRead: 0,
  ),
  'ministral-3b': AiPricingRates(
    input: 0.04,
    output: 0.04,
    cacheWrite: 0,
    cacheRead: 0,
  ),
  'codestral': AiPricingRates(
    input: 0.30,
    output: 0.90,
    cacheWrite: 0,
    cacheRead: 0,
  ),
};

/// Resolves a Mistral slug against [kMistralPricing], longest key first so
/// `magistral-small` is never shadowed. Null for anything not in the table.
AiPricingRates? mistralTablePricingFor(String model) {
  final m = model.toLowerCase();
  final keysByLengthDesc = kMistralPricing.keys.toList()
    ..sort((a, b) => b.length.compareTo(a.length));
  for (final key in keysByLengthDesc) {
    if (m.startsWith(key)) return kMistralPricing[key]!;
  }
  return null;
}

/// [mistralTablePricingFor], then OpenRouter's listed price for the model.
/// Anything still unrecognized — a hosted agent's model — prices at Mistral
/// Small, the model Luma Support is configured with.
AiPricingRates mistralPricingFor(String model) =>
    mistralTablePricingFor(model) ??
    openRouterPricingFor(model, provider: 'mistral') ??
    kMistralPricing['mistral-small']!;

/// Which Gemini each rolling `-latest` alias is priced as. Google never says
/// in the response which release an alias resolved to, so this is the one
/// place that guess lives — bump it when Google moves the alias.
const Map<String, String> kGeminiLatestAliases = {
  'flash-lite': 'Gemini 3.5 Flash-Lite',
  'flash': 'Gemini 3.5 Flash',
  'pro': 'Gemini 3.1 Pro',
};

/// Turns a Gemini API slug into the display name [kGeminiPricing] is keyed
/// by: `"gemini-3.5-flash-lite"` -> `"Gemini 3.5 Flash-Lite"`, and a
/// version-less alias like `"gemini-flash-latest"` via
/// [kGeminiLatestAliases]. Null for anything that isn't a Gemini slug.
String? geminiDisplayNameForSlug(String slug) {
  var s = slug.toLowerCase().trim();
  if (s.startsWith('models/')) s = s.substring('models/'.length);
  final match = RegExp(
    r'^gemini-(?:(\d+(?:\.\d+)?)-)?(pro|flash)(-lite)?',
  ).firstMatch(s);
  if (match == null) return null;
  final version = match.group(1);
  final tier = '${match.group(2)}${match.group(3) ?? ''}';
  if (version == null) return kGeminiLatestAliases[tier];
  final name = switch (tier) {
    'pro' => 'Pro',
    'flash' => 'Flash',
    _ => 'Flash-Lite',
  };
  return 'Gemini $version $name';
}

// Azure Foundry retail estimates in USD per million tokens. Where Azure
// publishes no cache discount, estimate cached input at the regular rate.
const _azurePhiMini = AiPricingRates(
  input: 0.075,
  output: 0.30,
  cacheWrite: 0,
  cacheRead: 0.075,
);
const _azureFoundryPricing = {
  'gpt-4.1-mini': AiPricingRates(
    input: 0.40,
    output: 1.60,
    cacheWrite: 0,
    cacheRead: 0.10,
  ),
  'gpt-5-nano': AiPricingRates(
    input: 0.05,
    output: 0.40,
    cacheWrite: 0,
    cacheRead: 0.005,
  ),
  'gpt-5-mini': AiPricingRates(
    input: 0.25,
    output: 2.00,
    cacheWrite: 0,
    cacheRead: 0.025,
  ),
  'gpt-5.2': AiPricingRates(
    input: 1.75,
    output: 14.00,
    cacheWrite: 0,
    cacheRead: 0.175,
  ),
  'gpt-5.4-mini': AiPricingRates(
    input: 0.75,
    output: 4.50,
    cacheWrite: 0,
    cacheRead: 0.075,
  ),
  'o3': AiPricingRates(
    input: 2.00,
    output: 8.00,
    cacheWrite: 0,
    cacheRead: 0.50,
  ),
  'phi-4-reasoning': AiPricingRates(
    input: 0.125,
    output: 0.50,
    cacheWrite: 0,
    cacheRead: 0.125,
  ),
  'phi-4-mini-reasoning': _azurePhiMini,
  'phi-4-mini-instruct': _azurePhiMini,
  'deepseek-v3.2-speciale': AiPricingRates(
    input: 0.58,
    output: 1.68,
    cacheWrite: 0,
    cacheRead: 0.58,
  ),
};

// Older usage rows can carry a deployment name. Use the corresponding
// published Phi model rates to estimate these calls.
const _azureDeploymentAliases = {
  'phi-4.1-reasoning': 'phi-4-reasoning',
  'phi-4.1-mini-reasoning': 'phi-4-mini-reasoning',
  'phi4-mini-construct': 'phi-4-mini-instruct',
  'phi4-mini-instruct': 'phi-4-mini-instruct',
};

final _azureSnapshotDate = RegExp(r'-\d{4}-\d{2}-\d{2}$');

AiPricingRates? _azureFoundryPricingFor(String model) {
  final slug = model.replaceFirst(_azureSnapshotDate, '');
  return _azureFoundryPricing[_azureDeploymentAliases[slug] ?? slug];
}

const _zaiGlm45Flash = AiPricingRates(
  input: 0,
  output: 0,
  cacheWrite: 0,
  cacheRead: 0,
);

// OpenRouter's listed GLM-5.3-Flash rates as of December 2026. Used for
// historical calls when the public catalog does not have the model loaded.
const _openRouterGlm53Flash = AiPricingRates(
  input: 0.0399,
  output: 0.0784,
  cacheWrite: 0.0399,
  cacheRead: 0.03,
);

/// Pricing for a [AiUsageSource.luma] turn's `"<providerId>/<model>"`.
/// Anthropic and OpenAI reuse the same tables Claude Code and Codex CLI are
/// priced with. A server mode can route to an OpenRouter vendor/model while
/// the stored outer provider remains `google`. Historical turns without a
/// reported cost use that vendor's API estimate, as OpenCode turns do.
///
/// Known direct and hosted routes use their provider's rates. Other models
/// use OpenRouter's public price list when available, followed by estimates
/// for historical routed models and vendor-level fallbacks.
AiPricingRates? lumaPricingFor(String? model) {
  if (model == null) return null;
  final split = splitLumaModel(model);
  if (split == null) return null;
  var (provider, modelId) = split;
  if (provider == 'local') return opencodeProviderPricingFor('local');
  final routed = splitOpencodeModel(modelId);
  if (routed != null) {
    (provider, modelId) = routed;
    if (provider.isEmpty || modelId.isEmpty) return null;
    final vendor = provider.toLowerCase();
    final known = switch (vendor) {
      'anthropic' => anthropicPricingFor(modelId),
      'openai' => openAiPricingFor(modelId),
      'google' => switch (geminiDisplayNameForSlug(modelId)) {
        final name? => geminiPricingFor(name),
        null => null,
      },
      'mistralai' => mistralTablePricingFor(modelId),
      _ => null,
    };
    if (known != null) return known;
    final listed = openRouterPricingFor('$vendor/$modelId');
    if (listed != null) return listed;
    if (vendor == 'z-ai' && modelId.toLowerCase() == 'glm-5.3-flash') {
      return _openRouterGlm53Flash;
    }
    return switch (vendor) {
      'mistralai' => kMistralPricing['mistral-small'],
      'z-ai' => opencodeProviderPricingFor('zai'),
      'x-ai' => opencodeProviderPricingFor('xai'),
      _ => opencodeProviderPricingFor(vendor),
    };
  }
  // The backend feed stores Azure and direct Z.ai under `backend`. The
  // Assistant also stores hosted replies under its outer `google` provider.
  final slug = modelId.trim().toLowerCase();
  final hosted = switch (provider) {
    'backend' || 'google' when slug == 'glm-4.5-flash' => _zaiGlm45Flash,
    'backend' || 'google' => _azureFoundryPricingFor(slug),
    _ => null,
  };
  if (hosted != null) return hosted;

  return switch (provider) {
        'anthropic' => anthropicPricingFor(modelId),
        'openai' => openAiPricingFor(modelId),
        'mistral' => mistralTablePricingFor(modelId),
        'google' || 'gemini' => switch (geminiDisplayNameForSlug(modelId)) {
            final name? => geminiPricingFor(name),
            null => null,
          },
        _ => null,
      } ??
      openRouterPricingFor(modelId, provider: provider) ??
      (provider == 'mistral' ? kMistralPricing['mistral-small'] : null);
}

/// Splits a luma turn's stored model into provider and model id — the same
/// `"<provider>/<model>"` shape opencode uses, so it shares that parser.
(String provider, String modelId)? splitLumaModel(String model) {
  final split = splitOpencodeModel(model);
  if (split == null || split.$1.isEmpty || split.$2.isEmpty) return null;
  return split;
}
