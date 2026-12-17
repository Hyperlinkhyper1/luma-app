import 'dart:convert';
import 'dart:io';

import 'util.dart';

/// An upstream the server can send a chat completion to. All of them speak
/// the OpenAI chat-completions shape, so callers only swap the URL, key and
/// model.
///
/// [servesModes] is false for the upstreams only the admin's Add benchmark
/// dialog uses (OpenAI, Ollama Cloud, Azure AI Foundry, Kado, Z.ai,
/// Cloudflare Workers AI, Groq, Cohere, Hugging Face, NVIDIA, Command Code).
/// They never serve the
/// Luma AI modes, pictures, tests or anything else: [parse] and
/// [modeUpstreams] leave them out, so no admin form can route a feature to
/// them. Benchmark code uses [parseAny] and [values].
enum AiUpstream {
  google('Google AI Studio',
      'https://generativelanguage.googleapis.com/v1beta/openai/chat/completions'),
  openrouter('OpenRouter', 'https://openrouter.ai/api/v1/chat/completions'),

  /// Out of every model list since Mistral's free API keys end in January
  /// 2027. Only the app's Luma Support chat still calls it; it stays here
  /// so that old runs and test results still read.
  mistral('Mistral', 'https://api.mistral.ai/v1/chat/completions',
      servesModes: false),
  openai('OpenAI', 'https://api.openai.com/v1/chat/completions',
      servesModes: false),
  ollama('Ollama Cloud', 'https://ollama.com/v1/chat/completions',
      servesModes: false),

  /// Every Azure resource has a host of its own, so [endpoint] is empty and
  /// `ServerConfig.aiUpstreamEndpoint` builds the URL from the resource the
  /// operator set. Its models are that resource's deployments.
  azure('Azure AI Foundry', '', servesModes: false),
  kado('Kado', 'https://api.kado.so/v1/chat/completions', servesModes: false),
  zai('Z.ai', 'https://api.z.ai/api/paas/v4/chat/completions',
      servesModes: false),

  /// Workers AI's URL carries the account id, so [endpoint] is empty and
  /// `ServerConfig.aiUpstreamEndpoint` builds it from
  /// LUMA_CLOUDFLARE_ACCOUNT_ID.
  cloudflare('Cloudflare Workers AI', '', servesModes: false),
  groq('Groq', 'https://api.groq.com/openai/v1/chat/completions',
      servesModes: false),
  cohere('Cohere', 'https://api.cohere.ai/compatibility/v1/chat/completions',
      servesModes: false),
  huggingface('Hugging Face', 'https://router.huggingface.co/v1/chat/completions',
      servesModes: false),
  nvidia('NVIDIA', 'https://integrate.api.nvidia.com/v1/chat/completions',
      servesModes: false),

  /// Command Code's Provider API. Its chat completions serve every model
  /// but Claude (and a few others), which only its Anthropic-shaped
  /// `/messages` route takes; [benchmarkUpstreamModelIds] leaves those out.
  commandcode('Command Code',
      'https://api.commandcode.ai/provider/v1/chat/completions',
      servesModes: false),

  /// A coding-agent CLI in the agent-runner container (OpenCode, Kilo,
  /// Gemini CLI, …) rather than an HTTP API. No key and no endpoint: runs go
  /// through LUMA_AGENT_JOBS_DIR, and the model id is `<harness>:<model>`
  /// (see agent_jobs.dart). Benchmark-only.
  agent('Agent harness', '', servesModes: false);

  const AiUpstream(this.label, this.endpoint, {this.servesModes = true});

  final String label;
  final String endpoint;
  final bool servesModes;

  /// The upstreams a mode, picture or test can be routed to.
  static final List<AiUpstream> modeUpstreams =
      List.unmodifiable(values.where((u) => u.servesModes));

  /// [raw] as one of the [modeUpstreams], or null.
  static AiUpstream? parse(String? raw) {
    final u = parseAny(raw);
    return u != null && u.servesModes ? u : null;
  }

  /// [raw] as any upstream, benchmark-only ones included.
  static AiUpstream? parseAny(String? raw) {
    for (final u in values) {
      if (u.name == raw) return u;
    }
    return null;
  }
}

/// Fields [upstream] needs in every chat completion body beyond the OpenAI
/// shape. Kado's free tier asks for a stable, pseudonymous end-user id on
/// each request; benchmark runs all come from the admin, so they share one.
Map<String, Object> benchmarkUpstreamBodyExtras(AiUpstream upstream) =>
    upstream == AiUpstream.kado
        ? const {'safety_identifier': 'luma-benchmark'}
        : const {};

/// The app's three modes, keyed by the id the client sends as `model`.
const kAiModeNames = {
  'normal': 'Aurora',
  'smarter': 'Nebula',
  'smartest': 'Pulsar',
};

/// Reasoning-effort overrides the dashboard offers. An empty string means
/// "leave whatever the app sent alone" (the app sends `high` for Pulsar).
const kAiReasoningEfforts = ['', 'none', 'low', 'medium', 'high'];

/// Every reasoning effort a benchmark or agent harness route may carry.
const kBenchmarkAcceptedEfforts = [
  '',
  'none',
  'minimal',
  'low',
  'medium',
  'high',
  'xhigh',
  'max',
  'ultra',
];

final _modelPattern = RegExp(r'^[A-Za-z0-9._:/@+-]{1,200}$');

bool isValidAiModelId(String raw) => _modelPattern.hasMatch(raw);

/// Whether [id] is named like one of OpenAI's own models (`gpt-5-mini`,
/// `o4-mini`), as Azure deployments usually are.
bool isOpenAiModelName(String id) =>
    RegExp(r'^(gpt-|o\d|chatgpt-)', caseSensitive: false).hasMatch(id);

/// A Cloudflare account id as LUMA_CLOUDFLARE_ACCOUNT_ID gives it (the
/// 32 hex characters on the dashboard's Workers AI page), or null when it is
/// empty or not one, so it can go into a URL path safely.
String? cloudflareAccountIdFrom(String? raw) {
  final id = raw?.trim().toLowerCase() ?? '';
  return RegExp(r'^[0-9a-f]{32}$').hasMatch(id) ? id : null;
}

/// An Azure AI Foundry resource's OpenAI v1 base, `https://<host>/openai/v1`,
/// from whatever address of it the operator pasted: the bare resource, its
/// Foundry project endpoint (`.../api/projects/<name>`) or an older
/// `.../openai/deployments/...` URL all live on the same host. Null for
/// anything that isn't an https URL.
String? azureFoundryBaseUrl(String? raw) {
  final uri = Uri.tryParse((raw ?? '').trim());
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
  final port = uri.hasPort ? ':${uri.port}' : '';
  return 'https://${uri.host.toLowerCase()}$port/openai/v1';
}

/// Which upstream and model one mode is served by.
class AiModeRoute {
  const AiModeRoute(this.upstream, this.model, {this.reasoningEffort});

  final AiUpstream upstream;
  final String model;

  /// Null keeps the client's own `reasoning_effort`.
  final String? reasoningEffort;

  Map<String, dynamic> toJson() => {
        'upstream': upstream.name,
        'model': model,
        if (reasoningEffort != null) 'reasoningEffort': reasoningEffort,
      };

  /// A stored pick for a Luma AI feature: null once its upstream no longer
  /// serves them, so the feature counts as not picked.
  static AiModeRoute? featureFromJson(Object? raw) {
    final route = fromJson(raw);
    return route != null && route.upstream.servesModes ? route : null;
  }

  static AiModeRoute? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final upstream = AiUpstream.parseAny(raw['upstream'] as String?);
    final model = raw['model'];
    if (upstream == null || model is! String || !isValidAiModelId(model)) {
      return null;
    }
    final effort = raw['reasoningEffort'];
    final allowedEfforts = upstream.servesModes
        ? kAiReasoningEfforts
        : kBenchmarkAcceptedEfforts;
    return AiModeRoute(upstream, model,
        reasoningEffort: effort is String &&
                effort.isNotEmpty &&
                allowedEfforts.contains(effort)
            ? effort
            : null);
  }
}

/// What each mode runs on when the operator hasn't picked anything.
///
/// Google uses its rolling "-latest" aliases, since pinned versions get
/// retired for new keys while still listed. Pulsar shares Nebula's Flash
/// model there because free-tier keys get a hard zero quota on Pro; the app
/// asks for high reasoning effort on Pulsar instead.
const kDefaultAiModeModels = {
  AiUpstream.google: {
    'normal': 'gemini-flash-lite-latest',
    'smarter': 'gemini-flash-latest',
    'smartest': 'gemini-flash-latest',
  },
  AiUpstream.openrouter: {
    'normal': 'google/gemini-2.5-flash-lite',
    'smarter': 'google/gemini-2.5-flash',
    'smartest': 'google/gemini-2.5-flash',
  },
};

/// The operator's mode → upstream/model choices from the admin dashboard,
/// kept in `ai_mode_routes.json` so they survive restarts and deploys.
/// Only explicit choices are stored; everything else falls back to
/// [kDefaultAiModeModels].
class AiModeRoutingStore {
  AiModeRoutingStore(String dataDir)
      : _file = File('$dataDir/ai_mode_routes.json') {
    _load();
  }

  final File _file;
  final Map<String, AiModeRoute> _routes = {};
  final Map<String, int> _versions = {};
  final AsyncLock _lock = AsyncLock();

  void _load() {
    try {
      if (!_file.existsSync()) return;
      final decoded = jsonDecode(_file.readAsStringSync());
      if (decoded is! Map) return;
      final versions = decoded['_versions'];
      if (versions is Map) {
        for (final mode in kAiModeNames.keys) {
          final version = versions[mode];
          if (version is int && version >= 10) _versions[mode] = version;
        }
      }
      decoded.forEach((mode, raw) {
        final route = AiModeRoute.featureFromJson(raw);
        if (mode is String && kAiModeNames.containsKey(mode) && route != null) {
          _routes[mode] = route;
        }
      });
    } catch (e) {
      stderr.writeln('[luma] could not read ${_file.path}: $e');
    }
  }

  /// The operator's stored choice for [mode], if any — whether or not its
  /// upstream currently has a key.
  AiModeRoute? stored(String mode) => _routes[mode];

  /// Integer tenths avoid rounding errors and carry 1.9 over to 2.0.
  String version(String mode) {
    final tenths = _versions[mode] ?? 10;
    return '${tenths ~/ 10}.${tenths % 10}';
  }

  String displayName(String mode) => '${kAiModeNames[mode]} ${version(mode)}';

  Map<String, String> get versions => {
        for (final mode in kAiModeNames.keys) mode: version(mode),
      };

  /// The route [mode] is actually served by, given which upstreams have a
  /// key. A stored choice whose key has since been removed falls back to the
  /// defaults of a configured upstream rather than failing every chat.
  AiModeRoute? resolve(String mode, Set<AiUpstream> configured) {
    if (!kAiModeNames.containsKey(mode)) mode = 'normal';
    final chosen = _routes[mode];
    if (chosen != null && configured.contains(chosen.upstream)) return chosen;
    for (final upstream in AiUpstream.modeUpstreams) {
      if (configured.contains(upstream)) {
        return AiModeRoute(upstream, kDefaultAiModeModels[upstream]![mode]!);
      }
    }
    return null;
  }

  Future<void> save(Map<String, AiModeRoute> routes) =>
      _lock.synchronized(() async {
        final nextVersions = Map<String, int>.of(_versions);
        for (final mode in kAiModeNames.keys) {
          final before = _routes[mode];
          final after = routes[mode];
          if (before?.upstream != after?.upstream ||
              before?.model != after?.model ||
              before?.reasoningEffort != after?.reasoningEffort) {
            nextVersions[mode] = (nextVersions[mode] ?? 10) + 1;
          }
        }
        await atomicWriteString(
            _file.path,
            jsonEncode({
              for (final e in routes.entries) e.key: e.value.toJson(),
              '_versions': nextVersions,
            }));
        _routes
          ..clear()
          ..addAll(routes);
        _versions
          ..clear()
          ..addAll(nextVersions);
      });
}
