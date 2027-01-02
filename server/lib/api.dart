import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'assistant_files.dart';
import 'assistant_routines.dart';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as c;
import 'package:cs2_dataset/cs2_dataset.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:shelf_web_socket/shelf_web_socket.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'account_database.dart';
import 'agent_jobs.dart';
import 'ai_benchmark_store.dart';
import 'ai_book_review.dart';
import 'ai_detector_review.dart';
import 'ai_effort.dart';
import 'ai_image.dart';
import 'ai_lab.dart';
import 'ai_lab_dataset.dart';
import 'ai_lab_teacher.dart';
import 'ai_mode_routing.dart';
import 'ai_model_catalog.dart';
import 'ai_model_refresh.dart';
import 'ai_model_sources.dart';
import 'ai_preferred.dart';
import 'ai_price_guard.dart';
import 'preview_render.dart';
import 'ai_usage_store.dart';
import 'azure_continuation.dart';
import 'azure_foundry_models.dart';
import 'benchmark_cost.dart';
import 'benchmark_run_log.dart';
import 'benchmark_judge.dart';
import 'benchmark_judge_store.dart';
import 'benchmark_reports.dart';
import 'benchmark_votes.dart';
import 'benchmark_generate.dart';
import 'benchmark_github.dart';
import 'benchmark_repo_sync.dart';
import 'benchmark_prompts.dart';
import 'benchmark_tasks.dart';
import 'benchmark_token_use.dart';
import 'benchmark_proxy.dart';
import 'benchmark_repair.dart';
import 'chat_store.dart';
import 'classroom.dart';
import 'cs2_dataset_store.dart';
import 'cs2_heatmap.dart';
import 'cs2_offline_store.dart';
import 'cs2_replay.dart';
import 'decider_test.dart';
import 'tts_test.dart';
import 'wiki_search_test.dart';
import 'deploy_console.dart';
import 'document_benchmarks.dart';
import 'airline_game.dart';
import 'robot_battles.dart';
import 'power_console.dart';
import 'admin_ai_lab.dart';
import 'admin_databases.dart';
import 'admin_projects.dart';
import 'admin_totp.dart';
import 'arena_bot_guard.dart';
import 'arena_browser.dart';
import 'arena_todo.dart';
import 'arena_usage.dart';
import 'asset_models.dart';
import 'admin_fish_library.dart';
import 'fish_library.dart';
import 'fishing_waters.dart';
import 'free_models.dart';
import 'google_model_list.dart';
import 'update_check.dart';
import 'family_store.dart';
import 'finance_import.dart';
import 'lumina.dart';
import 'mail.dart';
import 'meal_chef.dart';
import 'metrics.dart';
import 'minecraft_cosmetics.dart';
import 'minecraft_emotes.dart';
import 'process_metrics.dart';
import 'promo_models.dart';
import 'oauth.dart';
import 'openrouter_attribution.dart';
import 'rate_limit.dart';
import 'recipe_store.dart';
import 'school_test.dart';
import 'store.dart';
import 'storage_usage.dart';
import 'subway_relay.dart';
import 'subway_store.dart';
import 'team_board.dart';
import 'site_icon.dart';
import 'team_discord.dart';
import 'team_library.dart';
import 'tool_benchmarks.dart';
import 'tool_run_folder.dart';
import 'transcribe.dart';
import 'util.dart';
import 'web_search.dart';
import 'weapon_skin_scene.dart';
import 'wiki_flags.dart';

part 'api_ai_chat_stream.dart';
part 'api_ai_lab.dart';
part 'api_arena_browser.dart';
part 'api_asset_models.dart';
part 'api_assistant_routines.dart';
part 'api_benchmark_generate.dart';
part 'api_benchmark_edit.dart';
part 'api_benchmark_edit_model.dart';
part 'api_airline_game.dart';
part 'api_benchmark_judge.dart';
part 'api_benchmark_votes.dart';
part 'api_lumina.dart';
part 'api_promo_models.dart';
part 'api_public_benchmarks.dart';
part 'api_benchmark_repair.dart';
part 'admin_benchmark_edit.dart';
part 'api_classroom.dart';
part 'api_cs2_datasets.dart';
part 'api_decider_tests.dart';
part 'api_meal_chef.dart';
part 'api_minecraft_cosmetics.dart';
part 'api_tts_tests.dart';
part 'api_wiki_tests.dart';
part 'api_school_tests.dart';
part 'api_team_board.dart';
part 'api_team_discord.dart';
part 'api_team_library.dart';
part 'api_tool_benchmarks.dart';
part 'api_tool_resume.dart';
part 'api_transcribe.dart';
part 'api_finance_import.dart';
part 'admin_finance_import.dart';

/// How a newly registered account becomes usable.
enum ApprovalMode {
  /// The operator approves each account by hand from the admin dashboard.
  /// No email is sent and no verification code exists — the default, so a
  /// deployment works with no SMTP configured at all.
  manual,

  /// The user proves their address by typing a 6-digit code emailed to
  /// them. That makes the account official, but it still waits for the
  /// operator to approve it from the admin dashboard before it gets anything
  /// past the account handshake.
  email,

  /// No approval step: accounts are active (and signed in) the moment they
  /// are created.
  open;

  static ApprovalMode parse(String? raw) => switch (raw?.trim().toLowerCase()) {
        'email' => ApprovalMode.email,
        'open' || 'none' || 'off' => ApprovalMode.open,
        _ => ApprovalMode.manual,
      };

  /// Whether new accounts start out waiting for approval.
  bool get holdsNewAccounts => this != ApprovalMode.open;
}

/// Server configuration, read from environment variables (see .env.example).
class ServerConfig {
  ServerConfig({
    required this.port,
    required this.dataDir,
    required this.allowRegistration,
    required this.maxBlobBytes,
    required this.tokenTtl,
    required this.corsOrigin,
    required this.trustProxy,
    required this.verificationTtl,
    required this.maxVerificationEmailsPerHour,
    required this.approvalMode,
    required this.adminKey,
    required this.mistralApiKey,
    required this.googleApiKey,
    required this.itadApiKey,
    required this.groceriesUrl,
    required this.groceriesAdminKey,
    required this.artificialAnalysisKey,
    required this.repoPath,
    required this.wikiDir,
    required this.publicUrl,
    required this.oauthProviders,
    this.searxngUrl,
    this.openRouterApiKey,
    this.openAiApiKey,
    this.ollamaApiKey,
    this.kadoApiKey,
    this.zaiApiKey,
    this.cloudflareApiToken,
    this.cloudflareAccountId,
    this.groqApiKey,
    this.cohereApiKey,
    this.huggingfaceApiKey,
    this.nvidiaApiKey,
    this.commandCodeApiKey,
    this.agentJobsDir,
    this.blenderJobsDir,
    this.arenaBrowserDir,
    this.azureFoundryApiKey,
    this.azureFoundryEndpoint,
    this.azureFoundryDeployments = const [],
    this.fishingWatersKey,
    this.benchmarkProxy,
    this.adminTotpRequired = false,
    this.adminTotpSecret,
    this.secretsKey,
    this.clientIpHeader,
    this.turnstileSiteKey,
    this.turnstileSecret,
  });

  final int port;
  final String dataDir;
  final bool allowRegistration;
  final int maxBlobBytes;
  final Duration tokenTtl;
  final String corsOrigin;
  final bool trustProxy;
  final String? searxngUrl;

  /// How long an email-verification code stays valid.
  final Duration verificationTtl;

  /// Hard ceiling on verification codes sent per hour, across every
  /// requester — on top of the per-IP and per-email limits [Api] enforces
  /// around it. The backstop against a botnet spread across many IPs and
  /// throwaway addresses running up the Resend bill; see
  /// LUMA_MAX_VERIFICATION_EMAILS_PER_HOUR in .env.example.
  final int maxVerificationEmailsPerHour;

  /// How a new account gets approved before it can sign in. Defaults to
  /// [ApprovalMode.manual] — the operator approves each one from the admin
  /// dashboard, so nobody waits on email and no SMTP setup is needed.
  final ApprovalMode approvalMode;

  /// Whether new accounts have to verify their own email address.
  bool get requireEmailVerification => approvalMode == ApprovalMode.email;

  /// Shared secret for the /admin/* endpoints. When unset, the admin
  /// dashboard is disabled entirely rather than left open.
  final String? adminKey;

  bool get adminEnabled => adminKey != null && adminKey!.isNotEmpty;

  /// Whether signing in to /admin also takes a code from the operator's
  /// authenticator app (see AdminTotp). Always on for a real server —
  /// [ServerConfig.fromEnvironment] sets it — and off only for tests that
  /// construct a config by hand.
  final bool adminTotpRequired;

  /// LUMA_ADMIN_TOTP_SECRET: a base32 TOTP key to use instead of enrolling
  /// from the login page.
  final String? adminTotpSecret;

  /// LUMA_SECRETS_KEY: optional dedicated master key (kept in .env, outside
  /// /data) for encrypting persisted operational secrets such as
  /// admin_totp.json and team_board/discord.json. Falls back to [adminKey]
  /// when unset.
  final String? secretsKey;

  String? get effectiveSecretsKey =>
      (secretsKey != null && secretsKey!.isNotEmpty) ? secretsKey : adminKey;

  /// LUMA_CLIENT_IP_HEADER: a header the reverse proxy always overwrites
  /// with the real client address (the shipped Caddyfile sets
  /// X-Luma-Client-IP from Cloudflare's CF-Connecting-IP). Only read when
  /// [trustProxy] is on; unset falls back to the last X-Forwarded-For hop.
  final String? clientIpHeader;

  /// LUMA_TURNSTILE_SITE_KEY / LUMA_TURNSTILE_SECRET: the Cloudflare
  /// Turnstile widget the website's Benchmarks page shows when a vote looks
  /// scripted (see `ArenaBotGuard`). Both unset turns the captcha off.
  final String? turnstileSiteKey;
  final String? turnstileSecret;

  /// The shortest LUMA_ADMIN_KEY [ServerConfig.fromEnvironment] accepts.
  static const minAdminKeyLength = 32;

  /// The shortest LUMA_FISHING_WATERS_KEY [ServerConfig.fromEnvironment]
  /// accepts.
  static const minFishingWatersKeyLength = 32;

  /// A Mistral ("Luma" in the app's UI) API key configured once by the
  /// operator, so individual users don't each have to paste their own — see
  /// Api._mistralKey. Optional; when unset, the app falls back to its
  /// existing per-device key entry.
  final String? mistralApiKey;

  bool get mistralKeyConfigured =>
      mistralApiKey != null && mistralApiKey!.isNotEmpty;

  /// A Google AI Studio key configured once by the operator, powering the
  /// app's "Luma AI" modes (Aurora/Nebula/Pulsar → Gemini models). Same
  /// deal as [mistralApiKey]: used only server-side by Api._googleChatProxy,
  /// never sent to clients. Usage is token-metered per user and mode — see
  /// [aiTokenBudget].
  final String? googleApiKey;

  bool get googleKeyConfigured =>
      googleApiKey != null && googleApiKey!.isNotEmpty;

  /// An OpenRouter key configured once by the operator — a second upstream
  /// for the "Luma AI" modes next to [googleApiKey]. Which mode runs on
  /// which upstream and model is picked in the admin dashboard's Assistant
  /// tab (see [AiModeRoutingStore]). Never sent to clients.
  final String? openRouterApiKey;

  /// LUMA_FISHING_WATERS_KEY: the shared secret the Roblox game Fishing
  /// Waters sends with its heartbeats (see [FishingWaters]). Unset leaves
  /// that bridge switched off.
  final String? fishingWatersKey;

  bool get openRouterKeyConfigured =>
      openRouterApiKey != null && openRouterApiKey!.isNotEmpty;

  /// The upstreams the Luma AI modes can currently be served by. Mistral
  /// counts here too — the same LUMA_MISTRAL_API_KEY that powers the
  /// separate "Luma Support" chat (Api._mistralChatProxy) can also serve
  /// Aurora/Nebula/Pulsar if the operator routes a mode to it.
  Set<AiUpstream> get configuredAiUpstreams => {
        if (googleKeyConfigured) AiUpstream.google,
        if (openRouterKeyConfigured) AiUpstream.openrouter,
      };

  /// LUMA_OPENAI_API_KEY and LUMA_OLLAMA_API_KEY (Ollama Cloud): admin
  /// benchmark keys, kept out of [configuredAiUpstreams].
  final String? openAiApiKey;
  final String? ollamaApiKey;

  /// More benchmark-only keys, kept out of [configuredAiUpstreams] too:
  /// LUMA_KADO_API_KEY, LUMA_ZAI_API_KEY, LUMA_GROQ_API_KEY,
  /// LUMA_COHERE_API_KEY, LUMA_HUGGINGFACE_API_KEY (an HF access token),
  /// LUMA_NVIDIA_API_KEY, LUMA_COMMAND_CODE_API_KEY (Command Code's Provider
  /// API), and LUMA_CLOUDFLARE_API_TOKEN, which only counts
  /// once LUMA_CLOUDFLARE_ACCOUNT_ID is set too.
  final String? kadoApiKey;
  final String? zaiApiKey;
  final String? cloudflareApiToken;
  final String? cloudflareAccountId;
  final String? groqApiKey;
  final String? cohereApiKey;
  final String? huggingfaceApiKey;
  final String? nvidiaApiKey;
  final String? commandCodeApiKey;

  /// LUMA_AGENT_JOBS_DIR: the folder shared with the agent-runner container,
  /// where Add benchmark's agent-harness runs are handed over. Null when the
  /// runner isn't set up, which hides the "Agent harness" key.
  final String? agentJobsDir;

  /// LUMA_BLENDER_JOBS_DIR: the folder shared with the blender-runner
  /// container, which builds "Add models" Blender models. Null without it.
  final String? blenderJobsDir;

  /// LUMA_ARENA_BROWSER_DIR: the folder shared with the arena-browser
  /// container, the arena.ai browser the Tests tab links to. Null without it.
  final String? arenaBrowserDir;

  /// LUMA_AZURE_FOUNDRY_API_KEY and LUMA_AZURE_FOUNDRY_ENDPOINT: an Azure AI
  /// Foundry resource, the third benchmark-only key. The endpoint is kept as
  /// the resource's OpenAI v1 base (see [azureFoundryBaseUrl]); the key only
  /// counts once the endpoint is set too. LUMA_AZURE_FOUNDRY_DEPLOYMENTS
  /// names deployments to list even when Azure won't list them itself.
  final String? azureFoundryApiKey;
  final String? azureFoundryEndpoint;
  final List<String> azureFoundryDeployments;

  /// LUMA_BENCHMARK_PROXY: the proxy Add benchmark and Repair runs reach
  /// their provider through, so a model that refuses the server's country
  /// can still be tested. Null sends them over the host's own connection.
  final BenchmarkProxy? benchmarkProxy;

  /// The client for a benchmark run's request to its AI provider.
  HttpClient benchmarkHttpClient() =>
      benchmarkProxy?.client() ?? HttpClient();

  /// The keys an Add benchmark run can use: the mode upstreams plus the
  /// benchmark-only ones that have a key.
  Set<AiUpstream> get benchmarkAiUpstreams => {
        for (final u in AiUpstream.values)
          if (u != AiUpstream.mistral && (aiUpstreamKey(u)?.isNotEmpty ?? false))
            u,
      };

  /// [benchmarkAiUpstreams] that answer a chat completion: everything but
  /// the agent runner, for the flows that make one model call (editing a
  /// scene) rather than hand a whole run over.
  Set<AiUpstream> get benchmarkApiUpstreams =>
      benchmarkAiUpstreams.difference(const {AiUpstream.agent});

  String? aiUpstreamKey(AiUpstream upstream) => switch (upstream) {
        AiUpstream.google => googleApiKey,
        AiUpstream.openrouter => openRouterApiKey,
        AiUpstream.mistral => mistralApiKey,
        AiUpstream.openai => openAiApiKey,
        AiUpstream.ollama => ollamaApiKey,
        AiUpstream.azure =>
          azureFoundryEndpoint == null ? null : azureFoundryApiKey,
        AiUpstream.kado => kadoApiKey,
        AiUpstream.zai => zaiApiKey,
        AiUpstream.cloudflare =>
          cloudflareAccountId == null ? null : cloudflareApiToken,
        AiUpstream.groq => groqApiKey,
        AiUpstream.cohere => cohereApiKey,
        AiUpstream.huggingface => huggingfaceApiKey,
        AiUpstream.nvidia => nvidiaApiKey,
        AiUpstream.commandcode => commandCodeApiKey,
        // Not a key: whether the agent-runner job folder is mounted.
        AiUpstream.agent => agentJobsDir == null ? null : 'agent-runner',
      };

  /// Workers AI's API base for the configured account, or null.
  String? get cloudflareAiBase => cloudflareAccountId == null
      ? null
      : 'https://api.cloudflare.com/client/v4/accounts/$cloudflareAccountId/ai';

  /// Where [upstream]'s chat completions go.
  String aiUpstreamEndpoint(AiUpstream upstream) => switch (upstream) {
        AiUpstream.azure => '${azureFoundryEndpoint ?? ''}/chat/completions',
        AiUpstream.cloudflare => '${cloudflareAiBase ?? ''}/v1/chat/completions',
        _ => upstream.endpoint,
      };

  /// The header carrying [upstream]'s key. Azure takes its resource keys in
  /// `api-key`; a Bearer token there would be read as an Entra ID token.
  MapEntry<String, String> aiUpstreamAuthHeader(AiUpstream upstream) {
    final key = aiUpstreamKey(upstream) ?? '';
    return upstream == AiUpstream.azure
        ? MapEntry('api-key', key)
        : MapEntry(HttpHeaders.authorizationHeader, 'Bearer $key');
  }

  /// An IsThereAnyDeal key configured once by the operator, so individual
  /// users never register for one of their own. Same deal as [mistralApiKey]:
  /// used only server-side by Api._itadLookupProxy / _itadHistoryProxy /
  /// _itadOverviewProxy, never sent to clients. IsThereAnyDeal is where the
  /// Steam Tools plugin's price-history chart gets its data — Steam's own
  /// store API only ever answers with today's price. Without this key the
  /// plugin's library and store details still work; only the chart is
  /// unavailable.
  final String? itadApiKey;

  bool get itadKeyConfigured => itadApiKey != null && itadApiKey!.isNotEmpty;

  /// Where the supermarket-db API lives (see supermarket-db/ at the repo
  /// root) and its admin key, so the dashboard's Control panel tab can
  /// trigger database syncs by proxy — the groceries key never reaches the
  /// browser, only this server's own admin key does.
  final String groceriesUrl;
  final String? groceriesAdminKey;

  bool get groceriesAdminEnabled =>
      groceriesAdminKey != null && groceriesAdminKey!.isNotEmpty;

  /// Optional Artificial Analysis data-API key (free tier, 100 requests a
  /// day) used only while refreshing the AI model leaderboard. Without it the
  /// catalogue still builds from OpenRouter and Hugging Face; the reasoning
  /// column, the speed figures and the per-effort measurements are what go
  /// missing. Like the other provider keys here it never reaches a client.
  final String? artificialAnalysisKey;

  bool get artificialAnalysisConfigured =>
      artificialAnalysisKey != null && artificialAnalysisKey!.isNotEmpty;

  /// Absolute path to this repo's checkout on the host, used only by
  /// [DeployConsole] to know where to `git pull` and re-run `docker compose`
  /// from. See LUMA_REPO_PATH in .env.example for why there is no default —
  /// a wrong guess here can create files in the wrong place on the host.
  final String? repoPath;

  bool get repoPathConfigured => repoPath != null && repoPath!.isNotEmpty;

  /// Root of the wiki checkout mounted into the container (contains
  /// `source/` with the Astro project and `site/` with the built output).
  /// When unset, the /admin/website editor is disabled.
  final String? wikiDir;

  bool get wikiEnabled => wikiDir != null && wikiDir!.isNotEmpty;

  /// Where this server is reachable from the public internet, without a
  /// trailing slash. OAuth needs it because the redirect URI has to be an
  /// absolute URL the provider can send a browser back to.
  final String publicUrl;

  /// Client credentials per OAuth provider id, from
  /// LUMA_GOOGLE_OAUTH_CLIENT_ID / _SECRET and the GitHub pair. Providers
  /// with no credentials configured are simply absent, and the app hides
  /// their button — "Sign in with Google" is opt-in for the operator, not
  /// something a self-hosted deployment is forced to set up.
  final Map<String, OAuthProviderConfig> oauthProviders;

  /// The configured providers, in the order they are shown in the app.
  List<OAuthProviderSpec> get enabledOAuthProviders => OAuthProviderSpec.all
      .where((spec) => oauthProviders[spec.id]?.configured ?? false)
      .toList();

  bool get anyOAuthConfigured => enabledOAuthProviders.isNotEmpty;

  /// Where a provider sends the browser back to after the user approves.
  /// Must be registered verbatim in the provider's app settings.
  String oauthRedirectUri(String providerId) =>
      '$publicUrl/api/v1/auth/oauth/callback/$providerId';

  /// Whether new accounts may be created. Open by default; set
  /// LUMA_ALLOW_REGISTRATION=false to close it (existing accounts keep working).
  bool get registrationEnabled => allowRegistration;

  /// A key short enough to guess would make the admin dashboard — deploys,
  /// host reboots, every account — one brute force away, so a weak one
  /// disables the dashboard instead of being used.
  static String? _strongAdminKey(String? raw) {
    final key = raw?.trim();
    if (key == null || key.isEmpty) return null;
    if (key.length < minAdminKeyLength) {
      stderr.writeln('[luma] LUMA_ADMIN_KEY is shorter than '
          '$minAdminKeyLength characters, so the admin dashboard is '
          'DISABLED. Generate a strong one with `openssl rand -hex 32`.');
      return null;
    }
    return key;
  }

  static BenchmarkProxy? _benchmarkProxy(String? raw) {
    try {
      return BenchmarkProxy.parse(raw);
    } on FormatException catch (e) {
      stderr.writeln('[luma] LUMA_BENCHMARK_PROXY is not usable '
          '(${e.message}), so benchmark runs go out directly.');
      return null;
    }
  }

  /// The game endpoint is reachable without an account and its only lock is
  /// this key: whoever holds it can pose as a game server and collect the
  /// gamepass grants and weather commands queued for one. A guessable key
  /// switches the bridge off instead of being used.
  static String? _strongFishingWatersKey(String? raw) {
    final key = raw?.trim();
    if (key == null || key.isEmpty) return null;
    if (key.length < minFishingWatersKeyLength) {
      stderr.writeln('[luma] LUMA_FISHING_WATERS_KEY is shorter than '
          '$minFishingWatersKeyLength characters, so the Fishing Waters '
          'bridge is DISABLED. Generate a strong one with '
          '`openssl rand -hex 32` and put the same value in the Roblox '
          'secret.');
      return null;
    }
    return key;
  }

  factory ServerConfig.fromEnvironment(Map<String, String> env) {
    int intOf(String key, int fallback) =>
        int.tryParse(env[key] ?? '') ?? fallback;
    return ServerConfig(
      port: intOf('LUMA_PORT', 8080),
      dataDir: env['LUMA_DATA_DIR'] ?? 'data',
      // Registration is open unless explicitly disabled.
      allowRegistration:
          (env['LUMA_ALLOW_REGISTRATION'] ?? 'true').toLowerCase() != 'false',
      // A single collection snapshot may not exceed this (protects disk/RAM).
      maxBlobBytes: intOf('LUMA_MAX_BLOB_BYTES', 256 * 1024 * 1024),
      tokenTtl: Duration(days: intOf('LUMA_TOKEN_TTL_DAYS', 90)),
      corsOrigin: env['LUMA_CORS_ORIGIN'] ?? '*',
      trustProxy: env['LUMA_TRUST_PROXY'] == 'true',
      searxngUrl: env['LUMA_SEARXNG_URL'],
      verificationTtl:
          Duration(minutes: intOf('LUMA_VERIFICATION_CODE_TTL_MINUTES', 10)),
      maxVerificationEmailsPerHour:
          intOf('LUMA_MAX_VERIFICATION_EMAILS_PER_HOUR', 50),
      // LUMA_APPROVAL_MODE wins; the older LUMA_REQUIRE_EMAIL_VERIFICATION
      // is still honoured so existing .env files keep their behaviour
      // (true → email, false → no approval at all).
      approvalMode: env['LUMA_APPROVAL_MODE'] != null
          ? ApprovalMode.parse(env['LUMA_APPROVAL_MODE'])
          : switch (env['LUMA_REQUIRE_EMAIL_VERIFICATION']?.toLowerCase()) {
              'true' => ApprovalMode.email,
              'false' => ApprovalMode.open,
              _ => ApprovalMode.manual,
            },
      adminKey: _strongAdminKey(env['LUMA_ADMIN_KEY']),
      adminTotpRequired: true,
      adminTotpSecret: env['LUMA_ADMIN_TOTP_SECRET'],
      secretsKey: (env['LUMA_SECRETS_KEY'] ?? '').trim().isEmpty
          ? null
          : env['LUMA_SECRETS_KEY']!.trim(),
      clientIpHeader: (env['LUMA_CLIENT_IP_HEADER'] ?? '').trim().isEmpty
          ? null
          : env['LUMA_CLIENT_IP_HEADER']!.trim().toLowerCase(),
      turnstileSiteKey: (env['LUMA_TURNSTILE_SITE_KEY'] ?? '').trim().isEmpty
          ? null
          : env['LUMA_TURNSTILE_SITE_KEY']!.trim(),
      turnstileSecret: (env['LUMA_TURNSTILE_SECRET'] ?? '').trim().isEmpty
          ? null
          : env['LUMA_TURNSTILE_SECRET']!.trim(),
      mistralApiKey: env['LUMA_MISTRAL_API_KEY'],
      googleApiKey: env['LUMA_GOOGLE_API_KEY'],
      openRouterApiKey: env['LUMA_OPENROUTER_API_KEY'],
      openAiApiKey: env['LUMA_OPENAI_API_KEY']?.trim(),
      ollamaApiKey: env['LUMA_OLLAMA_API_KEY']?.trim(),
      kadoApiKey: env['LUMA_KADO_API_KEY']?.trim(),
      zaiApiKey: env['LUMA_ZAI_API_KEY']?.trim(),
      cloudflareApiToken: env['LUMA_CLOUDFLARE_API_TOKEN']?.trim(),
      cloudflareAccountId: cloudflareAccountIdFrom(env['LUMA_CLOUDFLARE_ACCOUNT_ID']),
      groqApiKey: env['LUMA_GROQ_API_KEY']?.trim(),
      cohereApiKey: env['LUMA_COHERE_API_KEY']?.trim(),
      huggingfaceApiKey: env['LUMA_HUGGINGFACE_API_KEY']?.trim(),
      nvidiaApiKey: env['LUMA_NVIDIA_API_KEY']?.trim(),
      commandCodeApiKey: env['LUMA_COMMAND_CODE_API_KEY']?.trim(),
      agentJobsDir: (env['LUMA_AGENT_JOBS_DIR'] ?? '').trim().isEmpty
          ? null
          : env['LUMA_AGENT_JOBS_DIR']!.trim(),
      blenderJobsDir: (env['LUMA_BLENDER_JOBS_DIR'] ?? '').trim().isEmpty
          ? null
          : env['LUMA_BLENDER_JOBS_DIR']!.trim(),
      arenaBrowserDir: (env['LUMA_ARENA_BROWSER_DIR'] ?? '').trim().isEmpty
          ? null
          : env['LUMA_ARENA_BROWSER_DIR']!.trim(),
      azureFoundryApiKey: env['LUMA_AZURE_FOUNDRY_API_KEY']?.trim(),
      azureFoundryEndpoint:
          azureFoundryBaseUrl(env['LUMA_AZURE_FOUNDRY_ENDPOINT']),
      azureFoundryDeployments: [
        for (final d in (env['LUMA_AZURE_FOUNDRY_DEPLOYMENTS'] ?? '').split(','))
          if (isValidAiModelId(d.trim())) d.trim(),
      ],
      fishingWatersKey: _strongFishingWatersKey(env['LUMA_FISHING_WATERS_KEY']),
      benchmarkProxy: _benchmarkProxy(env['LUMA_BENCHMARK_PROXY']),
      itadApiKey: env['LUMA_ITAD_API_KEY'],
      groceriesUrl:
          env['LUMA_GROCERIES_URL'] ?? 'https://groceries.luma-app.cc',
      groceriesAdminKey: env['LUMA_GROCERIES_ADMIN_KEY'],
      artificialAnalysisKey: env['LUMA_AA_API_KEY'],
      repoPath: env['LUMA_REPO_PATH'],
      wikiDir: env['LUMA_WIKI_DIR'],
      publicUrl: (env['LUMA_PUBLIC_URL'] ?? 'http://localhost:8080')
          .replaceAll(RegExp(r'/+$'), ''),
      oauthProviders: {
        for (final spec in OAuthProviderSpec.all)
          spec.id: OAuthProviderConfig(
            id: spec.id,
            clientId:
                env['LUMA_${spec.id.toUpperCase()}_OAUTH_CLIENT_ID'] ?? '',
            clientSecret:
                env['LUMA_${spec.id.toUpperCase()}_OAUTH_CLIENT_SECRET'] ?? '',
          ),
      },
    );
  }
}

/// Iterations for the *server-side* hash of the client's auth key. The auth
/// key is already a 256-bit output of a slow client-side KDF, so this only
/// needs to make a leaked database non-trivially reusable, not resist
/// password guessing.
const int _serverHashIterations = 20000;

/// Default KDF params advertised for unknown emails so the params endpoint
/// looks identical for existing and non-existing accounts.
const int _defaultClientIterations = 200000;

const int _maxJsonBody = 64 * 1024;

/// Luma Support (Mistral) messages per rolling day, counted separately
/// from Luma AI token budgets.
const int kSupportMessagesPerDay = 15;

/// How long an emailed "forgot password" code stays valid.
const Duration kPasswordResetCodeTtl = Duration(minutes: 15);

class Api {
  /// The arena.ai browser's folder, or null when it isn't set up.
  late ArenaBrowserFolder? arenaBrowser = config.arenaBrowserDir == null
      ? null
      : ArenaBrowserFolder(config.arenaBrowserDir!);
  bool _arenaImporting = false;

  /// Unbuilt zips on their way to the repository's `broken` folder, by file
  /// id: empty while committing, else why it failed.
  final _arenaBroken = <String, String>{};

  /// [oauthClient] is only passed by tests, which substitute one that
  /// resolves an identity without a round trip to Google or GitHub.
  Api(
      this.store,
      this.config,
      this.mailer,
      this.familyStore,
      this.chatStore,
      this.aiUsage,
      this.subwayStore,
      this.recipeStore,
      this.aiCatalog,
      this.aiBenchmarks,
      {OAuthClient? oauthClient,
      this.cs2OfflineStore,
      PreviewRenderService? previewRenders,
      this.benchmarkRepairPrice,
      this.benchmarkRepairCall,
      this.mealChefCall,
      this.whisperUrl,
      this.minecraftJoined = askMojang,
      BenchmarkGithubPublisher? benchmarkGithub,
      CaptchaVerifier? captchaVerifier,
      ArenaBotGuard? arenaBotGuard})
      : _oauthClient = oauthClient ?? OAuthClient(),
        _captchaVerifier = captchaVerifier ??
            (config.turnstileSecret == null
                ? null
                : turnstileVerifier(config.turnstileSecret!)),
        _arenaBotGuard = arenaBotGuard ?? ArenaBotGuard(),
        benchmarkGithub = benchmarkGithub ?? BenchmarkGithubPublisher(),
        previewRenders = previewRenders ??
            PreviewRenderService(
                dataDir: config.dataDir, seedDir: aiBenchmarks.seedDir),
        _authLimiter =
            RateLimiter(maxRequests: 15, window: const Duration(minutes: 10)),
        _generalLimiter =
            RateLimiter(maxRequests: 300, window: const Duration(minutes: 1)),
        _resendLimiter =
            RateLimiter(maxRequests: 3, window: const Duration(minutes: 15)),
        // Deliberately tighter than [_authLimiter]: this one gates only the
        // two endpoints that cost real money through Resend (register in
        // email mode, and resend-verification), so it has to bite before a
        // bot burns through the per-IP auth budget on cheap calls elsewhere.
        _verificationSendLimiter =
            RateLimiter(maxRequests: 3, window: const Duration(hours: 1)),
        // Server-wide circuit breaker on top of the per-IP and per-email
        // limits above: a botnet spread across enough IPs and throwaway
        // addresses can still exhaust those, but not this one. Caps the
        // worst case at [ServerConfig.maxVerificationEmailsPerHour] Resend
        // calls an hour no matter how distributed the traffic is.
        _verificationGlobalLimiter = RateLimiter(
            maxRequests: config.maxVerificationEmailsPerHour,
            window: const Duration(hours: 1)),
        // Per-email limit on *wrong* code guesses. 6 digits is only
        // 1,000,000 combinations, so this has to be tight; exhausting it
        // also burns the outstanding code (see _verifyCode), so the window
        // matching the code's own TTL is what actually forces a fresh one.
        _codeAttemptLimiter =
            RateLimiter(maxRequests: 5, window: const Duration(minutes: 10)),
        // Same idea for password-reset codes, with the window matching
        // [kPasswordResetCodeTtl] for the same reason — but keyed per
        // (address, requester), see [_checkResetCode].
        _resetCodeAttemptLimiter =
            RateLimiter(maxRequests: 5, window: kPasswordResetCodeTtl),
        _adminFailLimiter =
            RateLimiter(maxRequests: 1, window: const Duration(minutes: 1)),
        _inviteLimiter =
            RateLimiter(maxRequests: 10, window: const Duration(hours: 1)),
        _aiChatLimiter =
            RateLimiter(maxRequests: 20, window: const Duration(minutes: 1)),
        _aiImageLimiter =
            RateLimiter(maxRequests: 5, window: const Duration(minutes: 1)),
        _searchLimiter =
            RateLimiter(maxRequests: 20, window: const Duration(minutes: 1)),
        _itadLimiter =
            RateLimiter(maxRequests: 60, window: const Duration(minutes: 1)),
        _benchmarkLimiter =
            RateLimiter(maxRequests: 600, window: const Duration(minutes: 1)),
        _syncWriteLimiter =
            RateLimiter(maxRequests: 60, window: const Duration(minutes: 1)),
        _uploadLimiter =
            RateLimiter(maxRequests: 30, window: const Duration(minutes: 10)),
        _socketLimiter =
            RateLimiter(maxRequests: 30, window: const Duration(minutes: 1)),
        _adminLimiter =
            RateLimiter(maxRequests: 240, window: const Duration(minutes: 1)),
        _loginFailLimiter =
            RateLimiter(maxRequests: 10, window: const Duration(minutes: 15)) {
    _adminSessionByTokenHash.addAll(_adminSessions.load());
    _adminTrustByTokenHash.addAll(_adminTrustedDevices.load());
  }

  final Store store;
  final ServerConfig config;
  final Mailer mailer;
  final FamilyStore familyStore;
  final ChatStore chatStore;
  final AiUsageStore aiUsage;
  final SubwayStore subwayStore;
  final RecipeStore recipeStore;
  final AiModelCatalogStore aiCatalog;
  final AiBenchmarkStore aiBenchmarks;
  final Map<String, _BenchmarkEditJob> _benchmarkEditJobs = {};
  late final _assistantRoutines = AssistantRoutineStore.open(config.dataDir);
  Timer? _routineTimer;
  bool _runningRoutines = false;
  late final _cs2Datasets = Cs2DatasetStore(config.dataDir);
  late final _cs2Heatmaps = Cs2HeatmapStore(config.dataDir);
  late final _cs2ReplayImporter = Cs2ReplayImporter(
      Platform.environment['LUMA_CS2_REPLAY_PARSER'] ?? 'luma-cs2-replay');

  /// Renders benchmark banners for the dashboard's Control panel. Tests
  /// substitute one with a fake renderer process.
  final PreviewRenderService previewRenders;

  late final BenchmarkRepairSettings benchmarkRepairSettings =
      BenchmarkRepairSettings(config.dataDir);
  final Map<String, BenchmarkRepairJob> benchmarkRepairJobs = {};
  final BenchmarkRepairAll benchmarkRepairAll = BenchmarkRepairAll();
  bool benchmarkRepairStarting = false;

  /// The wait before a repair re-sends a call the provider was too busy
  /// for. Tests shorten it.
  Duration Function(int retry) benchmarkRepairBusyBackoff = repairBusyBackoff;

  /// How long a rate-limited model sits out of a "Repair all" run while the
  /// other models carry on. Tests shorten it.
  Duration benchmarkRepairBusyCooldown = kRepairBusyCooldown;
  final Future<AiPrice?> Function(AiModeRoute)? benchmarkRepairPrice;
  final Future<void> Function(
          AiModeRoute, Map<String, dynamic>, ChatStreamAccumulator)?
      benchmarkRepairCall;

  /// Commits scenes uploaded from the dashboard to the repo. Tests substitute
  /// one with a fake transport.
  final BenchmarkGithubPublisher benchmarkGithub;
  final Cs2OfflineStore? cs2OfflineStore;

  /// Stands in for the upstream call in the meal chef tests.
  final Future<(int, String)> Function(AiModeRoute, Map<String, dynamic>)?
      mealChefCall;

  /// The local Whisper worker for voice typing. Null reads
  /// `LUMA_WHISPER_URL`; tests point it at a fake worker.
  final String? whisperUrl;

  /// Asks Mojang who a player is. Tests answer for it.
  final MojangJoinCheck minecraftJoined;
  final Map<String, int> _mealChefPending = {};
  final SubwayRelay _subwayRelay = SubwayRelay();
  final SubwayTicketStore _subwayTickets = SubwayTicketStore();

  /// Arena votes per account. A person on the keyboard shortcuts can judge
  /// an obvious pair in well under a second, so this only stops a runaway
  /// script; the store's per-pair and per-test caps are what keep one
  /// account from swaying the shared leaderboard.
  final RateLimiter _arenaVoteLimiter =
      RateLimiter(maxRequests: 120, window: const Duration(minutes: 1));

  /// Website arena votes per IP bucket: the same budget an account gets in
  /// the app, since an anonymous visitor is keyed on their address.
  final RateLimiter _publicVoteLimiter =
      RateLimiter(maxRequests: 120, window: const Duration(minutes: 1));

  /// The website arena's captcha: when a vote looks scripted and a
  /// Turnstile key is configured, it must carry a solved token.
  final CaptchaVerifier? _captchaVerifier;
  final ArenaBotGuard _arenaBotGuard;

  /// The website's benchmark roster, see `_publicCatalog`.
  ({int atMs, int revision, List<PublicBenchmark> entries})? _publicCatalogCache;
  ({int atMs, int revision, String hiddenKey, String body, String etag})?
      _publicListCache;

  /// Arena reports per account: plenty for flagging a few broken scenes in
  /// a row, not enough to bury the dashboard's Inbox.
  final RateLimiter _arenaReportLimiter =
      RateLimiter(maxRequests: 10, window: const Duration(minutes: 10));

  /// Browser sign-ins currently in flight, and the client that talks to
  /// Google/GitHub on their behalf. See oauth.dart for the whole dance.
  final OAuthFlowStore _oauthFlows = OAuthFlowStore();
  final OAuthClient _oauthClient;
  final RateLimiter _authLimiter;
  final RateLimiter _generalLimiter;

  /// Extra, per-email limit on top of [_authLimiter] so someone can't spam
  /// verification mail to one address from many IPs.
  final RateLimiter _resendLimiter;

  /// Per-IP budget for endpoints that trigger a paid Resend send.
  final RateLimiter _verificationSendLimiter;

  /// Server-wide budget for the same endpoints, regardless of IP or email.
  final RateLimiter _verificationGlobalLimiter;

  /// Per-email budget for wrong guesses against an outstanding code.
  final RateLimiter _codeAttemptLimiter;

  /// Per-email budget for wrong guesses against an outstanding
  /// password-reset code.
  final RateLimiter _resetCodeAttemptLimiter;

  /// Per-IP limit on *failed* admin-key attempts: one wrong guess per
  /// minute, so the admin key cannot be brute-forced by a bot. Successful
  /// logins never count against it.
  final RateLimiter _adminFailLimiter;

  /// Per-user limit on family/chat invites, each of which sends an email to
  /// an arbitrary address — without this, any account could use the server
  /// as a spam relay at the general limiter's speed.
  final RateLimiter _inviteLimiter;

  /// Tighter per-IP budgets for the expensive endpoint classes, layered into
  /// [_rateLimit] by [_limiterFor]. The general 300/min budget is fine for
  /// small JSON calls but far too generous for endpoints that burn upstream
  /// AI quota, accept multi-megabyte bodies, or hold a socket open.
  final RateLimiter _aiChatLimiter;
  final RateLimiter _aiImageLimiter;
  final RateLimiter _searchLimiter;
  final RateLimiter _itadLimiter;

  /// The app's benchmark tests and arena: every pair prefetches two scenes
  /// and their previews on top of the vote, so a quick voter makes a burst
  /// of cheap reads that must not eat the same IP's ordinary API budget.
  final RateLimiter _benchmarkLimiter;
  final RateLimiter _syncWriteLimiter;
  final RateLimiter _uploadLimiter;
  final RateLimiter _socketLimiter;

  /// Per-IP budget for /admin/* — high enough for the dashboard's live
  /// polling, low enough that the admin surface can't be hammered.
  final RateLimiter _adminLimiter;

  /// Failed logins per (email, requester IP). Keying on the email alone
  /// let anyone who knew an address keep its owner locked out with ten bad
  /// guesses every 15 minutes; this way the guesser only locks itself out.
  /// Only failures count — successful logins never lock anyone out.
  final RateLimiter _loginFailLimiter;

  /// Failed logins per email from every requester together — the backstop
  /// against one password being guessed from many IPs. It never applies to
  /// an address this account has signed in from before, so even a
  /// distributed attacker can't lock the owner out of their usual devices.
  final RateLimiter _loginEmailFailLimiter =
      RateLimiter(maxRequests: 50, window: const Duration(hours: 1));

  /// Wrong reset-code guesses per address across all requesters, above the
  /// per-requester [_resetCodeAttemptLimiter]; exhausting it burns the code.
  final RateLimiter _resetCodeEmailLimiter =
      RateLimiter(maxRequests: 30, window: kPasswordResetCodeTtl);

  /// Wrong reset codes per address in a day, across every requester and every
  /// code sent, so new codes don't buy a patient guesser more tries. A device
  /// the account already used is let through, which keeps an attacker from
  /// locking the owner out of their own reset.
  final RateLimiter _resetCodeDailyLimiter =
      RateLimiter(maxRequests: 50, window: const Duration(days: 1));

  bool _loginLocked(String email, String clientKey, StoredUser? user) {
    if (_loginFailLimiter.isLimited('$email|$clientKey')) return true;
    final knownDevice = user != null && user.recentIps.contains(clientKey);
    return !knownDevice && _loginEmailFailLimiter.isLimited(email);
  }

  void _noteLoginFailure(String email, String clientKey) {
    _loginFailLimiter.allow('$email|$clientKey');
    _loginEmailFailLimiter.allow(email);
  }

  /// Per-account limit on joining a subway room with a code that does not
  /// exist. Holding a code is all it takes to join and read a room's state,
  /// so wrong guesses have to run out long before a 6-character code could
  /// be found by trying.
  final RateLimiter _roomJoinFailLimiter =
      RateLimiter(maxRequests: 10, window: const Duration(minutes: 10));

  /// Budgets for the buckets whose requests spend an operator-held upstream
  /// key (AI providers, SearXNG, IsThereAnyDeal), on top of the per-IP
  /// limiter [_limiterFor] picks. Per-IP alone doesn't protect the key: a
  /// bot rotating addresses, or one account spread over many devices, sails
  /// past it. So every such request also counts against its account
  /// (hourly) and against a server-wide cap per bucket, which bounds what a
  /// swarm of approved accounts can burn however it is spread out.
  final Map<String, ({RateLimiter perAccount, RateLimiter global})>
      _keySpendLimits = {
    'ai': (
      perAccount:
          RateLimiter(maxRequests: 300, window: const Duration(hours: 1)),
      global: RateLimiter(maxRequests: 600, window: const Duration(minutes: 1)),
    ),
    'img': (
      perAccount: RateLimiter(maxRequests: 30, window: const Duration(hours: 1)),
      global: RateLimiter(maxRequests: 60, window: const Duration(minutes: 1)),
    ),
    'search': (
      perAccount:
          RateLimiter(maxRequests: 200, window: const Duration(hours: 1)),
      global: RateLimiter(maxRequests: 300, window: const Duration(minutes: 1)),
    ),
    'itad': (
      perAccount:
          RateLimiter(maxRequests: 300, window: const Duration(hours: 1)),
      global: RateLimiter(maxRequests: 600, window: const Duration(minutes: 1)),
    ),
  };

  /// Admin dashboard login sessions, keyed by SHA-256 of the session cookie
  /// token (mirrors [Store.sessionsByTokenHash] for regular users), so the
  /// admin key no longer has to travel in every dashboard URL/log line/Referer
  /// header.
  ///
  /// Kept on disk as well as in memory, by [AdminSessionStore] — see there
  /// for why a restart must not sign the operator out.
  final Map<String, AdminSession> _adminSessionByTokenHash = {};
  static const _adminSessionTtl = Duration(hours: 12);
  static const _adminCookieName = 'luma_admin';

  /// Devices the operator ticked "Trust this device" on, keyed by SHA-256 of
  /// the trust cookie's token. A trusted device still needs the admin key
  /// every [_adminSessionTtl], but skips the authenticator code until
  /// [_adminTrustTtl] after the sign-in that last asked for one. Bound to
  /// [_adminKeyFingerprint] like sessions, so rotating the key or the
  /// authenticator forgets every device; "sign out everywhere" does too.
  final Map<String, AdminSession> _adminTrustByTokenHash = {};
  static const _adminTrustTtl = Duration(days: 30);
  static const _adminTrustCookieName = 'luma_admin_trust';

  Handler get handler {
    final router = Router()
      ..get('/', _root)
      ..get('/favicon.ico', siteIconResponse)
      ..get('/favicon.png', siteIconResponse)
      ..get('/apple-touch-icon.png', siteIconResponse)
      ..get('/health', _health)
      ..post('/api/v1/auth/params', _authParams)
      ..post('/api/v1/auth/register', _register)
      ..post('/api/v1/auth/verify-code', _verifyCode)
      ..post('/api/v1/auth/resend-verification', _resendVerification)
      ..post('/api/v1/auth/login', _login)
      ..post('/api/v1/auth/forgot-password', _forgotPassword)
      ..post('/api/v1/auth/reset-with-code', _resetPasswordWithCode)
      ..post('/api/v1/auth/recovery-envelope', _recoveryEnvelope)
      ..get('/api/v1/auth/oauth/providers', _oauthProviders)
      ..post('/api/v1/auth/oauth/start', _oauthStart)
      ..get('/api/v1/auth/oauth/callback/<provider>', _oauthCallback)
      ..post('/api/v1/auth/oauth/poll', _oauthPoll)
      ..post('/api/v1/auth/oauth/complete', _oauthComplete)
      ..post('/api/v1/auth/logout', _requireAuth(_logout))
      ..post('/api/v1/auth/change', _requireAuth(_changePassword))
      ..post('/api/v1/auth/reset', _requireAuth(_resetPassword))
      ..get('/api/v1/auth/sessions', _requireAuth(_listSessions))
      ..post('/api/v1/auth/sessions/<id>/revoke', _requireAuth(_revokeSession))
      ..get('/api/v1/account', _requireAuth(_accountInfo))
      ..post('/api/v1/account/delete', _requireAuth(_deleteAccount))
      ..post('/api/v1/account/recovery', _requireAuth(_setRecovery))
      ..post('/api/v1/account/email/send-code',
          _requireAuth(_sendEmailVerificationCode))
      ..post('/api/v1/account/email/verify', _requireAuth(_confirmEmail))
      ..post('/api/v1/account/deletion-request',
          _requireAuth(_requestAccountDeletion))
      ..post('/api/v1/account/deletion-request/cancel',
          _requireAuth(_cancelAccountDeletionRequest))
      ..get(
          '/api/v1/ai/mistral-key-configured', _requireAuth(_mistralKeyStatus))
      ..get('/api/v1/ai/status', _requireAuth(_aiStatus))
      ..get(
          '/api/v1/ai/usage-calls',
          _requireAuth((request, user) => _revalidated(
              request, jsonEncode({'calls': aiUsage.usageCalls(user.id)}))))
      ..post('/api/v1/ai/mistral/chat', _requireAuth(_mistralChatProxy))
      ..post('/api/v1/ai/google/chat', _requireAuth(_googleChatProxy))
      ..post('/api/v1/ai/image', _requireAuth(_aiImage))
      ..post('/api/v1/ai/web-search', _requireAuth(_webSearch))
      ..get('/api/v1/ai/routines', _requireAuth(_listAssistantRoutines))
      ..post('/api/v1/ai/routines', _requireAuth(_saveAssistantRoutine))
      ..put('/api/v1/ai/routines/<id>', _requireAuth(_saveAssistantRoutine))
      ..delete('/api/v1/ai/routines/<id>', _requireAuth(_deleteAssistantRoutine))
      ..post('/api/v1/ai/detect', _requireAuth(_aiDetect))
      ..post('/api/v1/ai/book-review', _requireAuth(_aiBookReview))
      ..post('/api/v1/ai/meal-chef', _requireAuth(_aiMealChef))
      ..post('/api/v1/ai/meal-chef/plan', _requireAuth(_aiMealChefPlan))
      ..post('/api/v1/ai/transcribe', _requireAuth(_aiTranscribe))
      ..get('/api/v1/finance/import-model', _requireAuth(_financeImportStatus))
      ..post('/api/v1/finance/import-model', _requireAuth(_financeImportClassify))
      ..get('/api/v1/classroom', _requireAuth(_classroomState))
      ..post('/api/v1/classroom/country', _requireAuth(_classroomSetCountry))
      ..post('/api/v1/classroom/question', _requireAuth(_classroomQuestion))
      ..post('/api/v1/classroom/review', _requireAuth(_classroomReview))
      ..get('/api/v1/steam/itad/status', _requireAuth(_itadStatus))
      ..get('/api/v1/steam/itad/lookup', _requireAuth(_itadLookupProxy))
      ..get('/api/v1/steam/itad/history', _requireAuth(_itadHistoryProxy))
      ..post('/api/v1/steam/itad/overview', _requireAuth(_itadOverviewProxy))
      ..get('/api/v1/steam/cs2/offline', _requireAuth(_cs2OfflineGet))
      ..put('/api/v1/steam/cs2/offline', _requireAuth(_cs2OfflinePut))
      ..get('/api/v1/datasets/cs2', _requireAuth(_cs2Catalog))
      ..get('/api/v1/datasets/cs2/prediction', _requireAuth(_cs2Prediction))
      ..get('/api/v1/datasets/cs2/heatmap', _requireAuth(_cs2Heatmap))
      ..get('/api/v1/datasets/cs2/download', _requireAuth(_cs2Download))
      ..post('/api/v1/datasets/cs2/replay', _requireAuth(_cs2PrivateReplay))
      ..get('/api/v1/sync/<collection>', _requireAuth(_getBlob))
      ..put('/api/v1/sync/<collection>', _requireAuth(_putBlob))
      ..delete('/api/v1/sync/<collection>', _requireAuth(_deleteBlobHandler))
      ..post('/api/v1/family', _requireAuth(_createFamily))
      ..get('/api/v1/family', _requireAuth(_getMyFamily))
      ..post('/api/v1/family/<id>/invite', _requireAuth(_inviteFamilyMember))
      ..get('/api/v1/family/invites', _requireAuth(_listMyInvites))
      ..post('/api/v1/family/invites/<inviteId>/accept',
          _requireAuth(_acceptFamilyInvite))
      ..post('/api/v1/family/invites/<inviteId>/decline',
          _requireAuth(_declineFamilyInvite))
      ..post('/api/v1/family/<id>/members/<userId>/remove',
          _requireAuth(_removeFamilyMember))
      ..get('/api/v1/lumina', _requireAuth(_luminaGet))
      ..post('/api/v1/lumina/buy', _requireAuth(_luminaBuy))
      ..post('/api/v1/lumina/buy-bundle', _requireAuth(_luminaBuyBundle))
      ..post('/api/v1/minecraft/cosmetics/pass', _requireAuth(_cosmeticsPass))
      ..post('/api/v1/minecraft/cosmetics/challenge',
          _requireCosmeticsPass(_cosmeticsChallenge))
      ..post('/api/v1/minecraft/cosmetics/prove',
          _requireCosmeticsPass(_cosmeticsProve))
      ..post('/api/v1/minecraft/cosmetics/wear',
          _requireCosmeticsPass(_cosmeticsWear))
      ..post('/api/v1/minecraft/cosmetics/lookup',
          _requireCosmeticsPass(_cosmeticsLookup))
      ..get('/api/v1/minecraft/cosmetics/live',
          _requireCosmeticsPass(_cosmeticsLive))
      ..get('/api/v1/messages', _requireAuth(_listMyMessages))
      ..post('/api/v1/messages/<messageId>/read',
          _requireAuth(_markMessageRead))
      ..post('/api/v1/family/<id>/delete', _requireAuth(_deleteFamily))
      ..post('/api/v1/family/<id>/events', _requireAuth(_addSharedEvent))
      ..get('/api/v1/family/<id>/events', _requireAuth(_listSharedEvents))
      ..put('/api/v1/family/<id>/events/<eventId>',
          _requireAuth(_updateSharedEvent))
      ..delete('/api/v1/family/<id>/events/<eventId>',
          _requireAuth(_deleteSharedEvent))
      ..put('/api/v1/chat/key', _requireAuth(_putChatKey))
      ..get('/api/v1/chat/key/<userId>', _requireAuth(_getChatKey))
      ..post('/api/v1/chat/invite', _requireAuth(_sendChatInvite))
      ..get('/api/v1/chat/invites', _requireAuth(_listChatInvites))
      ..post('/api/v1/chat/invites/<inviteId>/accept',
          _requireAuth(_acceptChatInvite))
      ..post('/api/v1/chat/invites/<inviteId>/decline',
          _requireAuth(_declineChatInvite))
      ..get('/api/v1/chat/conversations', _requireAuth(_listChatConversations))
      ..get('/api/v1/chat/conversations/<id>/messages',
          _requireAuth(_listChatMessages))
      ..post('/api/v1/chat/conversations/<id>/messages',
          _requireAuth(_sendChatMessage))
      ..get('/api/v1/ai-models', _requireAuth(_listAiModels))
      ..get('/api/v1/ai-benchmarks', _requireAuth(_listAiBenchmarks))
      ..get('/api/v1/ai-benchmarks/wiki-search', _requireAuth(_wikiResults))
      ..get('/api/v1/ai-benchmarks/decider', _requireAuth(_deciderResults))
      ..get('/api/v1/ai-benchmarks/decider-support',
          _requireAuth(_deciderSupportResults))
      ..get('/api/v1/ai-benchmarks/decider-medical',
          _requireAuth(_deciderMedicalResults))
      ..get('/api/v1/ai-benchmarks/airline-matches',
          _requireAuth(_airlineMatches))
      ..get('/api/v1/ai-benchmarks/airline-matches/<id>/report',
          _requireAuth(_airlineReport))
      ..get('/api/v1/ai-benchmarks/tts', _requireAuth(_ttsResults))
      ..get('/api/v1/ai-benchmarks/tts/audio/<id>/<test>',
          _requireAuth(_ttsAppAudio))
      ..get('/api/v1/ai-benchmarks/scene/<id>',
          _requireAuth(_getAiBenchmarkScene))
      ..get('/api/v1/ai-benchmarks/preview/<id>',
          _requireAuth(_getAiBenchmarkPreview))
      ..get('/api/v1/ai-benchmarks/fallback/<file>',
          _requireAuth(_getAiBenchmarkFallback))
      ..get('/api/v1/ai-benchmarks/votes', _requireAuth(_benchmarkVotesAll))
      ..get('/api/v1/ai-benchmarks/votes/<kind>',
          _requireAuth(_benchmarkVotesGet))
      ..post('/api/v1/ai-benchmarks/votes/<kind>',
          _requireAuth(_benchmarkVoteCast))
      ..delete('/api/v1/ai-benchmarks/votes/<kind>/last',
          _requireAuth(_benchmarkVoteUndo))
      ..delete('/api/v1/ai-benchmarks/votes/<kind>',
          _requireAuth(_benchmarkVotesReset))
      ..post('/api/v1/ai-benchmarks/reports/<kind>',
          _requireAuth(_benchmarkReportFile))
      ..get('/api/v1/recipes', _requireAuth(_listPublicRecipes))
      ..post('/api/v1/recipes', _requireAuth(_publishRecipe))
      ..get('/api/v1/recipes/media/<photoId>', _requireAuth(_getRecipeMedia))
      ..get('/api/v1/recipes/<id>', _requireAuth(_getPublicRecipe))
      ..put('/api/v1/recipes/<id>', _requireAuth(_updatePublicRecipe))
      ..delete('/api/v1/recipes/<id>', _requireAuth(_deletePublicRecipe))
      ..post('/api/v1/recipes/<id>/photo', _requireAuth(_uploadRecipePhoto))
      ..get('/api/v1/recipes/<id>/reviews', _requireAuth(_listRecipeReviews))
      ..post('/api/v1/recipes/<id>/reviews', _requireAuth(_putRecipeReview))
      ..post('/api/v1/recipes/<id>/reviews/photo',
          _requireAuth(_uploadReviewPhoto))
      ..delete(
          '/api/v1/recipes/<id>/reviews', _requireAuth(_deleteRecipeReview))
      ..get('/api/v1/team-board', _requireAuth(_teamBoardGet))
      ..put('/api/v1/team-board/me', _requireAuth(_teamNameSet))
      ..get('/api/v1/team-board/settings', _requireAuth(_teamSettingsGet))
      ..put('/api/v1/team-board/settings', _requireAuth(_teamSettingsUpdate))
      ..post('/api/v1/team-board/entries', _requireAuth(_teamEntryCreate))
      ..get('/api/v1/team-board/entries/<id>', _requireAuth(_teamEntryGet))
      ..put('/api/v1/team-board/entries/<id>', _requireAuth(_teamEntryUpdate))
      ..delete(
          '/api/v1/team-board/entries/<id>', _requireAuth(_teamEntryDelete))
      ..post('/api/v1/team-board/entries/<id>/stage',
          _requireAuth(_teamEntryStage))
      ..post('/api/v1/team-board/entries/<id>/close',
          _requireAuth(_teamEntryClose))
      ..post('/api/v1/team-board/entries/<id>/messages',
          _requireAuth(_teamMessagePost))
      ..post('/api/v1/team-board/entries/<id>/files',
          _requireAuth(_teamFileUpload))
      ..delete('/api/v1/team-board/entries/<id>/files/<fileId>',
          _requireAuth(_teamFileDelete))
      ..get('/api/v1/team-board/files/<fileId>', _requireAuth(_teamFileGet))
      ..get('/api/v1/team-board/discord', _requireAuth(_teamDiscordGet))
      ..put('/api/v1/team-board/discord', _requireAuth(_teamDiscordUpdate))
      ..get('/api/v1/team-board/discord/models',
          _requireAuth(_teamDiscordModels))
      ..put('/api/v1/team-board/discord/token', _requireAuth(_teamDiscordLink))
      ..delete('/api/v1/team-board/discord/token',
          _requireAuth(_teamDiscordUnlink))
      ..get('/api/v1/team-board/library', _requireAuth(_teamLibraryGet))
      ..get('/api/v1/team-board/library/search',
          _requireAuth(_teamLibrarySearch))
      ..post('/api/v1/team-board/library/mods', _requireAuth(_teamLibraryAdd))
      ..put('/api/v1/team-board/library/mods/<id>',
          _requireAuth(_teamLibraryUpdate))
      ..delete('/api/v1/team-board/library/mods/<id>',
          _requireAuth(_teamLibraryRemove))
      ..get('/api/v1/team-board/library/mods/<id>/files',
          _requireAuth(_teamLibraryFiles))
      ..post('/api/v1/team-board/library/check', _requireAuth(_teamLibraryCheck))
      ..post('/api/v1/team-board/library/blobs',
          _requireAuth(_teamLibraryBlobBatch))
      ..get('/api/v1/team-board/library/blobs/<sha1>',
          _requireAuth(_teamLibraryBlob))
      ..post('/api/v1/plugins/download', _requireAuth(_reportPluginDownload))
      ..post('/api/v1/subway/rooms', _requireAuth(_createSubwayRoom))
      ..get('/api/v1/subway/rooms', _requireAuth(_listSubwayRooms))
      ..post('/api/v1/subway/rooms/<code>/invite',
          _requireAuth(_inviteToSubwayRoom))
      ..post('/api/v1/subway/rooms/<code>/join', _requireAuth(_joinSubwayRoom))
      ..put('/api/v1/subway/rooms/<code>/state', _requireAuth(_putSubwayState))
      ..get('/api/v1/subway/rooms/<code>/state', _requireAuth(_getSubwayState))
      ..post('/api/v1/subway/rooms/<code>/clock/claim',
          _requireAuth(_claimSubwayClock))
      ..post('/api/v1/subway/rooms/<code>/clock/release',
          _requireAuth(_releaseSubwayClock))
      ..post(
          '/api/v1/subway/rooms/<code>/ticket', _requireAuth(_mintSubwayTicket))
      ..get('/api/v1/subway/room/<room>', _subwayRoomSocket)
      ..post('/api/v1/fishing-waters/heartbeat',
          (Request r) => fishingWaters.heartbeat(r))
      ..get('/api/v1/fishing-waters/leaderboards',
          (Request r) => fishingWaters.leaderboards(r))
      ..get('/api/v1/public/benchmarks', _publicBenchmarkList)
      ..get('/api/v1/public/benchmarks/preview/<id>', _publicBenchmarkPreview)
      ..get('/api/v1/public/benchmarks/scene/<id>', _publicBenchmarkScene)
      ..get('/api/v1/public/benchmarks/votes', _publicBenchmarkVotesAll)
      ..get('/api/v1/public/benchmarks/votes/<kind>', _publicBenchmarkVotesGet)
      ..post(
          '/api/v1/public/benchmarks/votes/<kind>', _publicBenchmarkVoteCast)
      ..delete('/api/v1/public/benchmarks/votes/<kind>/last',
          _publicBenchmarkVoteUndo)
      ..get('/admin/login', _adminLoginPage)
      ..post('/admin/login', _adminLoginSubmit)
      ..post('/admin/login/enroll', _adminTotpEnrollSubmit)
      ..post('/admin/logout', _adminLogout)
      ..post('/admin/logout-all', _requireAdmin(_adminLogoutAll))
      ..get('/admin', _requireAdmin(_adminDashboard))
      ..get('/admin/databases/cs2', _requireAdmin(_adminCs2Datasets))
      ..post('/admin/databases/cs2/cases', _requireAdmin(_adminCs2Cases))
      ..post('/admin/databases/cs2/replay', _requireAdmin(_adminCs2Replay))
      ..get('/admin/databases/cs2/heatmap', _requireAdmin(_adminCs2Heatmap))
      ..post('/admin/databases/cs2/publish', _requireAdmin(_adminCs2Publish))
      ..get('/admin/users', _requireAdmin(_adminUsers))
      ..get('/admin/fishing-waters/state', _requireAdmin(fishingWaters.state))
      ..post('/admin/fishing-waters/weather',
          _requireAdmin(fishingWaters.setWeather))
      ..post('/admin/fishing-waters/limited',
          _requireAdmin(fishingWaters.setLimited))
      ..post(
          '/admin/fishing-waters/grants', _requireAdmin(fishingWaters.grant))
      ..post('/admin/fishing-waters/grants/revoke',
          _requireAdmin(fishingWaters.revoke))
      ..get(
          '/admin/fishing-waters/avatar/<id>',
          (Request r, String id) =>
              _requireAdmin((r) => fishingWaters.avatar(r, id))(r))
      ..get('/admin/fishing-waters/fish', _requireAdmin(fishLibrary.library))
      ..get('/admin/fishing-waters/fish/providers',
          _requireAdmin(_adminFishProviders))
      ..get('/admin/fishing-waters/fish/hosts',
          _requireAdmin(_adminFishHosts))
      ..get(
          '/admin/fishing-waters/fish/model/<slug>',
          (Request r, String slug) =>
              _requireAdmin((r) => fishLibrary.model(r, slug))(r))
      ..get(
          '/admin/fishing-waters/fish/source/<id>',
          (Request r, String id) =>
              _requireAdmin((r) => fishLibrary.source(r, id))(r))
      ..post(
          '/admin/fishing-waters/fish/<id>/quick',
          (Request r, String id) => _requireAdmin(
              _sameOriginOnly((r) => fishLibrary.quickEdit(r, id)))(r))
      ..get('/admin/fishing-waters/fish-jobs', _requireAdmin(fishLibrary.jobs))
      ..post('/admin/fishing-waters/fish-jobs',
          _requireAdmin(_sameOriginOnly(fishLibrary.createJob)))
      ..get(
          '/admin/fishing-waters/fish-jobs/<id>',
          (Request r, String id) =>
              _requireAdmin((r) => fishLibrary.job(r, id))(r))
      ..get(
          '/admin/fishing-waters/fish-jobs/<id>/preview',
          (Request r, String id) =>
              _requireAdmin((r) => fishLibrary.preview(r, id))(r))
      ..post(
          '/admin/fishing-waters/fish-jobs/<id>/<action>',
          (Request r, String id, String action) => _requireAdmin(
              _sameOriginOnly((r) async => switch (action) {
                    'approve' => await fishLibrary.approveJob(r, id),
                    'revise' => await fishLibrary.reviseJob(r, id),
                    'discard' => await fishLibrary.discardJob(r, id),
                    _ => errorResponse(404, 'not_found', 'Not found.'),
                  }))(r))
      ..get('/admin/stats', _requireAdmin(_adminStats))
      ..get('/admin/metrics', _requireAdmin(_adminMetrics))
      ..get('/admin/metrics/history', _requireAdmin(_adminMetricsHistory))
      ..get('/admin/metrics/processes', _requireAdmin(_adminMetricsProcesses))
      ..get('/admin/storage', _requireAdmin(_adminStorage))
      ..get('/admin/activity', _requireAdmin(_adminActivity))
      ..post('/admin/verify', _requireAdmin(_adminVerifyUser))
      ..post('/admin/revoke', _requireAdmin(_adminRevokeUser))
      ..post('/admin/password-reset', _requireAdmin(_adminResetPassword))
      ..post('/admin/password-reset/cancel',
          _requireAdmin(_adminCancelPasswordReset))
      ..post('/admin/access/revoke', _requireAdmin(_adminRevokeAccess))
      ..post('/admin/access/restore', _requireAdmin(_adminRestoreAccess))
      ..post('/admin/account/delete', _requireAdmin(_adminDeleteAccount))
      ..post('/admin/ip-ban', _requireAdmin(_adminBanIp))
      ..post('/admin/ip-unban', _requireAdmin(_adminUnbanIp))
      ..get('/admin/ip-bans', _requireAdmin(_adminIpBans))
      ..get('/admin/messages', _requireAdmin(_adminMessages))
      ..post('/admin/messages/send', _requireAdmin(_adminSendMessage))
      ..post('/admin/messages/delete', _requireAdmin(_adminDeleteMessage))
      ..get('/admin/promo-models', _requireAdmin(_adminPromoList))
      ..post('/admin/promo-models/end', _requireAdmin(_adminPromoEnd))
      ..get('/admin/deletion-requests', _requireAdmin(_adminDeletionRequests))
      ..post('/admin/deletion-requests/decide',
          _requireAdmin(_adminDecideDeletionRequest))
      ..post('/admin/plan', _requireAdmin(_adminSetPlan))
      ..post('/admin/credits', _requireAdmin(_adminGrantCredits))
      ..post('/admin/lumina', _requireAdmin(_adminGiveLumina))
      ..post('/admin/ai-limits/reset', _requireAdmin(_adminResetAiLimits))
      ..post('/admin/groceries/sync', _requireAdmin(_adminGroceriesSync))
      ..post('/admin/groceries/reload', _requireAdmin(_adminGroceriesReload))
      ..get('/admin/groceries/status', _requireAdmin(_adminGroceriesStatus))
      ..post('/admin/ai-models/refresh', _requireAdmin(_adminAiModelsRefresh))
      ..get('/admin/ai-models/status', _requireAdmin(_adminAiModelsStatus))
      ..post('/admin/ai-routes', _requireAdmin(_adminAiRoutesSave))
      ..post('/admin/ai-routes/test', _requireAdmin(_adminAiRoutesTest))
      ..get('/admin/ai-prices', _requireAdmin(_adminAiPrices))
      ..post('/admin/ai-prices/accept', _requireAdmin(_adminAiPriceAccept))
      ..post('/admin/ai-prices/guard', _requireAdmin(_adminAiPriceGuard))
      ..post('/admin/ai-detector', _requireAdmin(_adminAiDetectorSave))
      ..post('/admin/ai-book-review', _requireAdmin(_adminAiBookReviewSave))
      ..post('/admin/ai-classroom', _requireAdmin(_adminAiClassroomSave))
      ..post('/admin/ai-transcribe', _requireAdmin(_adminAiTranscribeSave))
      ..get('/admin/ai-transcribe/status',
          _requireAdmin(_adminAiTranscribeStatus))
      ..get('/admin/ai-transcribe/models',
          _requireAdmin(_adminAiTranscribeModels))
      ..get('/admin/ai-finance-import/models',
          _requireAdmin(_adminFinanceImportModels))
      ..put('/admin/ai-finance-import', _requireAdmin(_adminFinanceImportSave))
      ..get('/admin/school-tests', _requireAdmin(_adminSchoolTestsState))
      ..get('/admin/school-tests/runs/<id>',
          _requireAdmin(_adminSchoolTestsRunDetail))
      ..post('/admin/school-tests/run', _requireAdmin(_adminSchoolTestsStart))
      ..post('/admin/school-tests/stop', _requireAdmin(_adminSchoolTestsStop))
      ..post(
          '/admin/school-tests/suite', _requireAdmin(_adminSchoolTestsSuite))
      ..post('/admin/school-tests/runs/<id>/delete',
          _requireAdmin(_adminSchoolTestsDelete))
      ..get('/admin/decider-tests', _requireAdmin(_adminDeciderTestsState))
      ..get('/admin/decider-tests/models',
          _requireAdmin(_adminDeciderTestsModels))
      ..get('/admin/decider-tests/runs/<id>',
          _requireAdmin(_adminDeciderTestsRunDetail))
      ..post('/admin/decider-tests/run', _requireAdmin(_adminDeciderTestsStart))
      ..post('/admin/decider-tests/stop', _requireAdmin(_adminDeciderTestsStop))
      ..post(
          '/admin/decider-tests/suite', _requireAdmin(_adminDeciderTestsSuite))
      ..post('/admin/decider-tests/runs/<id>/delete',
          _requireAdmin(_adminDeciderTestsDelete))
      ..get('/admin/wiki-tests', _requireAdmin(_wikiState))
      ..get('/admin/wiki-tests/models', _requireAdmin(_wikiModels))
      ..post('/admin/wiki-tests/run', _requireAdmin(_wikiStart))
      ..get('/admin/tts-tests', _requireAdmin(_adminTtsTestsState))
      ..get('/admin/tts-tests/models', _requireAdmin(_adminTtsTestsModels))
      ..get('/admin/tts-tests/audio/<id>/<test>',
          _requireAdmin(_adminTtsTestsAudio))
      ..post('/admin/tts-tests/run', _requireAdmin(_adminTtsTestsStart))
      ..post('/admin/tts-tests/stop', _requireAdmin(_adminTtsTestsStop))
      ..post('/admin/tts-tests/runs/<id>/delete',
          _requireAdmin(_adminTtsTestsDelete))
      ..post('/admin/classroom/country/reset',
          _requireAdmin(_adminClassroomCountryReset))
      ..post('/admin/team-board/access', _requireAdmin(_adminTeamBoardAccess))
      ..post('/admin/ai-image', _requireAdmin(_adminAiImageSave))
      ..post(
          '/admin/benchmark-banners/render', _requireAdmin(_adminBannersRender))
      ..get('/admin/benchmark-banners/settings',
          _requireAdmin(_adminBannerSettings))
      ..put('/admin/benchmark-banners/settings',
          _requireAdmin(_adminBannerSettingsSave))
      ..get('/admin/benchmark-banners/repair/settings',
          _requireAdmin(_adminRepairSettings))
      ..put('/admin/benchmark-banners/repair/settings',
          _requireAdmin(_adminRepairSettingsSave))
      ..post('/admin/benchmark-banners/repair-all',
          _requireAdmin(_adminRepairAll))
      ..post('/admin/benchmark-banners/repair-all/stop',
          _requireAdmin(_adminRepairAllStop))
      ..post('/admin/benchmark-banners/repair-all/dismiss',
          _requireAdmin(_adminRepairAllDismiss))
      ..post('/admin/benchmark-banners/repair/<id>',
          _requireAdmin(_adminRepairStart))
      ..get('/admin/benchmark-banners/repair/<id>/replies',
          _requireAdmin(_adminRepairReplies))
      ..post('/admin/benchmark-banners/stop', _requireAdmin(_adminBannersStop))
      ..get('/admin/benchmark-banners/status',
          _requireAdmin(_adminBannersStatus))
      ..get('/admin/benchmark-banners/image/<id>',
          _requireAdmin(_adminBannerImage))
      ..get('/admin/benchmark-banners/catalog',
          _requireAdmin(_adminBannersCatalog))
      ..get('/admin/benchmark-banners/scene/<id>',
          _requireAdmin(_adminBannerScene))
      ..get('/admin/benchmark-banners/framing/<id>',
          _requireAdmin(_adminBannerFramingGet))
      ..put('/admin/benchmark-banners/framing/<id>',
          _requireAdmin(_adminBannerFramingSave))
      ..delete('/admin/benchmark-banners/framing/<id>',
          _requireAdmin(_adminBannerFramingDelete))
      ..get('/admin/benchmark-reports', _requireAdmin(_adminBenchmarkReports))
      ..post('/admin/benchmark-reports/decide',
          _requireAdmin(_adminBenchmarkReportDecide))
      ..post('/admin/benchmark-reports/dismiss-all',
          _requireAdmin(_adminBenchmarkReportDismissAll))
      ..post('/admin/benchmark-reports/unhide',
          _requireAdmin(_adminBenchmarkUnhide))
      ..get('/admin/benchmark-reports/scene/<id>',
          _requireAdmin(_adminBenchmarkReportScene))
      ..post('/admin/benchmarks/upload', _requireAdmin(_adminBenchmarkUpload))
      ..get('/admin/benchmarks/upload/status',
          _requireAdmin(_adminBenchmarkUploadStatus))
      ..get('/admin/benchmarks/pull', _requireAdmin(_adminBenchmarkPullStatus))
      ..post('/admin/benchmarks/pull', _requireAdmin(_adminBenchmarkPull))
      ..post('/admin/benchmarks/manifest',
          _requireAdmin(_adminBenchmarkAddToManifest))
      ..get('/admin/benchmarks/entries',
          _requireAdmin(_adminBenchmarkEntries))
      ..get('/admin/benchmarks/edit/catalog',
          _requireAdmin(_adminBenchmarkEditCatalog))
      ..get('/admin/benchmarks/edit/models',
          _requireAdmin(_adminBenchmarkEditModelList))
      ..get('/admin/benchmarks/edit/current/<id>',
          _requireAdmin(_adminBenchmarkEditCurrent))
      ..get('/admin/benchmarks/edit', _requireAdmin(_adminBenchmarkEditState))
      ..post('/admin/benchmarks/edit',
          _requireAdmin(_sameOriginOnly(_adminBenchmarkEditStart)))
      ..get('/admin/benchmarks/edit/<id>/preview/<version>',
          _requireAdmin(_adminBenchmarkEditPreview))
      ..post('/admin/benchmarks/edit/<id>/decide',
          _requireAdmin(_sameOriginOnly(_adminBenchmarkEditDecide)))
      ..post('/admin/benchmarks/edit/<id>/dismiss',
          _requireAdmin(_sameOriginOnly(_adminBenchmarkEditDismiss)))
      ..get('/admin/arena', _requireAdmin(_adminArenaPage))
      ..get('/admin/arena/state', _requireAdmin(_adminArenaState))
      ..get('/admin/arena/setup', _requireAdmin(_adminArenaSetup))
      ..get('/admin/arena/todo', _requireAdmin(_adminArenaTodo))
      ..get('/admin/arena/socket', _requireAdmin(_adminArenaSocket))
      ..get(
          '/admin/arena/prompt/<kind>',
          (Request r, String kind) =>
              _requireAdmin((r) => _adminArenaPrompt(r, kind))(r))
      ..get(
          '/admin/arena/web/<name>',
          (Request r, String name) =>
              _requireAdmin((r) => _adminArenaAsset(r, name))(r))
      ..post('/admin/arena/open',
          _requireAdmin(_sameOriginOnly(_adminArenaOpen)))
      ..post('/admin/arena/stop',
          _requireAdmin(_sameOriginOnly(_adminArenaStop)))
      ..post('/admin/arena/copied',
          _requireAdmin(_sameOriginOnly(_adminArenaCopied)))
      ..post('/admin/arena/import',
          _requireAdmin(_sameOriginOnly(_adminArenaImport)))
      ..post(
          '/admin/arena/files/<id>/delete',
          (Request r, String id) => _requireAdmin(
              _sameOriginOnly((r) => _adminArenaDelete(r, id)))(r))
      ..post(
          '/admin/arena/files/<id>/broken',
          (Request r, String id) => _requireAdmin(
              _sameOriginOnly((r) => _adminArenaBroken(r, id)))(r))
      ..get('/admin/models', _requireAdmin(_adminAssetModels))
      ..post('/admin/models/generate',
          _requireAdmin(_sameOriginOnly(_adminAssetModelsStart)))
      ..post('/admin/models/<id>/delete',
          _requireAdmin(_sameOriginOnly(_adminAssetModelsDelete)))
      ..get('/admin/airline-matches', _requireAdmin(_adminAirlineState))
      ..post('/admin/airline-matches/run', _requireAdmin(_adminAirlineStart))
      ..post('/admin/airline-matches/<id>/stop',
          _requireAdmin(_adminAirlineStop))
      ..post('/admin/airline-matches/<id>/resume',
          _requireAdmin(_adminAirlineResume))
      ..post('/admin/airline-matches/<id>/delete',
          _requireAdmin(_adminAirlineDelete))
      ..get('/admin/airline-matches/<id>/<file>',
          _requireAdmin(_adminAirlineFile))
      ..get('/admin/benchmarks/judge', _requireAdmin(_adminJudgeState))
      ..get('/admin/benchmarks/judge/votes', _requireAdmin(_adminJudgeVotes))
      ..post('/admin/benchmarks/judge/run', _requireAdmin(_adminJudgeStart))
      ..post('/admin/benchmarks/judge/stop', _requireAdmin(_adminJudgeStop))
      ..post('/admin/benchmarks/judge/runs/<id>/delete',
          _requireAdmin(_adminJudgeDelete))
      ..get('/admin/benchmarks/generate',
          _requireAdmin(_adminBenchmarkGenState))
      ..post('/admin/benchmarks/generate',
          _requireAdmin(_adminBenchmarkGenStart))
      ..get('/admin/benchmarks/generate/providers',
          _requireAdmin(_adminBenchmarkGenProviders))
      ..post('/admin/benchmarks/agent-login',
          _requireAdmin(_sameOriginOnly(_adminBenchmarkAgentLogin)))
      ..post('/admin/benchmarks/agent-refresh',
          _requireAdmin(_sameOriginOnly(_adminBenchmarkAgentRefresh)))
      ..post('/admin/benchmarks/generate/cancel-queued',
          _requireAdmin(_adminBenchmarkGenCancelQueued))
      ..post('/admin/benchmarks/generate/unfinished/<id>/resume',
          _requireAdmin(_sameOriginOnly(_adminToolRunResume)))
      ..post('/admin/benchmarks/generate/unfinished/<id>/discard',
          _requireAdmin(_sameOriginOnly(_adminToolRunDiscard)))
      ..post('/admin/benchmarks/generate/<id>/stop',
          _requireAdmin(_adminBenchmarkGenStop))
      ..post('/admin/benchmarks/generate/<id>/dismiss',
          _requireAdmin(_adminBenchmarkGenDismiss))
      ..post('/admin/benchmarks/generate/<id>/recheck',
          _requireAdmin(_adminBenchmarkGenRecheck))
      ..get('/admin/benchmarks/generate/<id>/output',
          _requireAdmin(_adminBenchmarkGenOutput))
      ..get('/admin/benchmarks/generate/<id>/result',
          _requireAdmin(_adminBenchmarkGenResult))
      ..post('/admin/deploy', _requireAdmin(_deploy.requestDeploy))
      ..get('/admin/deploy/status', _requireAdmin(_deploy.deployStatus))
      ..post('/admin/system/check-updates',
          _requireAdmin(_updateCheck.requestCheck))
      ..get('/admin/system/check-updates/status',
          _requireAdmin(_updateCheck.checkStatus))
      ..post('/admin/system/reboot',
          _requireAdmin(_updateCheck.requestReboot))
      ..get('/admin/power/status', _requireAdmin(_power.status))
      ..post('/admin/power/start', _requireAdmin(_power.start))
      ..post('/admin/power/restart', _requireAdmin(_power.restart))
      ..post('/admin/power/shutdown', _requireAdmin(_power.shutdown))
      ..get('/admin/system/reboot/status',
          _requireAdmin(_updateCheck.rebootStatus))
      ..get('/admin/website',_requireAdmin(_adminWebsiteIndex))
      ..post('/admin/website/build', _requireAdmin(_adminWebsiteBuild))
      ..post('/admin/website/fish-refresh',
          _requireAdmin(_adminWebsiteFishRefresh))
      ..get('/admin/website/build/status',
          _requireAdmin(_adminWebsiteBuildStatus))
      // Preview assets + upload must be registered before the <page|.*>
      // catch-alls or those would swallow them.
      ..get('/admin/website/preview/page.css', _requireAdmin(_wikiPreviewCss))
      ..get('/admin/website/preview/astro/<file>',
          _requireAdmin(_wikiPreviewAstroAsset))
      ..get('/admin/website/preview/public/<path|.*>',
          _requireAdmin(_wikiPreviewPublicAsset))
      ..post('/admin/website/upload', _requireAdmin(_adminWebsiteUpload))
      ..get('/admin/website/new-devlog', _requireAdmin(_adminNewDevlogForm))
      ..post('/admin/website/new-devlog', _requireAdmin(_adminNewDevlogCreate))
      // Registered before the <page|.*> catch-all, which would otherwise
      // treat "team" as a Markdown page at the content root rather than the
      // roster form.
      ..get('/admin/website/team', _requireAdmin(_adminTeamEditor))
      ..post('/admin/website/team', _requireAdmin(_adminTeamSave))
      ..post(
          '/admin/website/<page|.*>/delete', _requireAdmin(_adminWebsiteDelete))
      ..get('/admin/website/<page|.*>', _requireAdmin(_adminWebsiteEditor))
      ..post('/admin/website/<page|.*>', _requireAdmin(_adminWebsiteSave));

    _mountAiLab(router);

    return const Pipeline()
        .addMiddleware(_recover)
        .addMiddleware(_adminOrigin)
        .addMiddleware(_cors)
        .addMiddleware(_ipBan)
        .addMiddleware(_lumaOff)
        .addMiddleware(_rateLimit)
        .addHandler(router.call);
  }

  // ---- Middleware ---------------------------------------------------------

  Handler _adminOrigin(Handler inner) => (request) async {
        final path = request.url.path;
        if (request.method != 'GET' &&
            (path == 'admin' || path.startsWith('admin/')) &&
            !_sameOrigin(request)) {
          return errorResponse(403, 'forbidden', 'Invalid request origin.');
        }
        return inner(request);
      };

  /// Refuses every request from a banned address (see [BannedIp]), before any
  /// route or rate limiter runs.
  ///
  /// `/admin/*` is deliberately exempt: banning is done from the dashboard by
  /// address, and an operator who bans an address that turns out to be their
  /// own must still be able to reach the dashboard to lift it. The admin key
  /// (and its own failed-attempt limiter) is what protects those routes.
  Handler _ipBan(Handler inner) => (request) async {
        final path = request.url.path;
        if (path == 'admin' || path.startsWith('admin/')) {
          return inner(request);
        }
        if (store.bansByIp.containsKey(_clientKey(request))) {
          return errorResponse(
              403, 'ip_banned', 'This address is blocked by the operator.');
        }
        return inner(request);
      };

  /// While luma is shut down from the dashboard (see [PowerConsole]), every
  /// request outside `/admin` gets a 503. `/health` stays answerable so the
  /// host can still tell the process is alive.
  Handler _lumaOff(Handler inner) => (request) async {
        if (!_power.lumaStopped) return inner(request);
        final path = request.url.path;
        if (path == 'admin' || path.startsWith('admin/') || path == 'health') {
          return inner(request);
        }
        return errorResponse(503, 'service_stopped',
            'luma is shut down by the operator. Try again later.');
      };

  /// Turns unexpected exceptions into a clean 500 without leaking internals.
  Handler _recover(Handler inner) => (request) async {
        try {
          return await inner(request);
        } on HijackException {
          // WebSocket upgrades (subway co-op) hijack the connection instead
          // of returning a Response — this must propagate untouched, never
          // get converted into a 500.
          rethrow;
        } on FormatException {
          return errorResponse(400, 'bad_request', 'Malformed request.');
        } on TypeError catch (e, st) {
          // Almost always a JSON field of the wrong type (`"color": "null"`
          // where a number belongs, `null` inside a list of ids) hitting an
          // `as` cast. That is the caller's mistake, not a server fault —
          // but it is still logged in case it is a real bug.
          stderr.writeln('[luma] type error (answered 400): $e\n$st');
          return errorResponse(400, 'bad_request', 'Malformed request.');
        } catch (e, st) {
          stderr.writeln('[luma] unhandled error: $e\n$st');
          return errorResponse(500, 'internal', 'Internal server error.');
        }
      };

  Handler _cors(Handler inner) => (request) async {
        final path = request.url.path;
        final isAdmin = path == 'admin' || path.startsWith('admin/');
        final isPublicVotes = path == 'api/v1/public/benchmarks/votes' ||
            path.startsWith('api/v1/public/benchmarks/votes/');
        String? allowOrigin;
        if (!isAdmin) {
          if (isPublicVotes) {
            final origin = request.headers['origin']?.trim() ?? '';
            if (origin.isNotEmpty && _isAllowedPublicVoteOrigin(origin)) {
              allowOrigin = origin;
            }
          } else {
            allowOrigin = config.corsOrigin;
          }
        }
        final headers = {
          if (allowOrigin != null) 'Access-Control-Allow-Origin': allowOrigin,
          if (isPublicVotes) 'Vary': 'Origin',
          if (!isAdmin && allowOrigin != null)
            'Access-Control-Allow-Methods': 'GET, PUT, POST, DELETE, OPTIONS',
          if (!isAdmin && allowOrigin != null)
            'Access-Control-Allow-Headers':
                'Authorization, Content-Type, X-Base-Version, X-Payload-Saved-At, X-Luma-Track-AI-Usage',
          if (!isAdmin && allowOrigin != null)
            'Access-Control-Expose-Headers': 'X-Version, X-Payload-Saved-At',
          'X-Content-Type-Options': 'nosniff',
          // Nothing this server serves should ever render inside a frame on
          // someone else's site (clickjacking the admin dashboard, mainly).
          // SAMEORIGIN, not DENY: the website editor's live preview frames
          // its own /admin/website/preview pages.
          'X-Frame-Options': 'SAMEORIGIN',
        };
        // The website frames public benchmark scenes; their own CSP
        // frame-ancestors says from where.
        if (request.url.path.startsWith('api/v1/public/benchmarks/scene/')) {
          headers.remove('X-Frame-Options');
        }
        if (request.method == 'OPTIONS') {
          return Response(204, headers: headers);
        }
        final response = await inner(request);
        return response.change(headers: headers);
      };

  Handler _rateLimit(Handler inner) => (request) async {
        final key = _clientKey(request);
        final (tag, limiter) = _limiterFor(request.method, request.url.path);
        if (!limiter.allow('$tag:$key')) {
          return _tooManyRequests(limiter, '$tag:$key');
        }
        final spend = _keySpendLimits[tag];
        if (spend != null) {
          // Only a session _requireAuth would accept counts, so tokenless or
          // unapproved bots get their 401/403 without eating into the
          // server-wide cap that real accounts share.
          final userId = _spendingUserId(request);
          if (userId != null) {
            if (!spend.perAccount.allow('$tag:$userId')) {
              return _tooManyRequests(spend.perAccount, '$tag:$userId');
            }
            if (!spend.global.allow(tag)) {
              return _tooManyRequests(spend.global, tag,
                  message: 'This service is busy right now. Try again soon.');
            }
          }
        }
        return inner(request);
      };

  Response _tooManyRequests(RateLimiter limiter, String key,
          {String message = 'Too many requests. Slow down.'}) =>
      errorResponse(429, 'rate_limited', message).change(
          headers: {'Retry-After': '${limiter.retryAfterSeconds(key)}'});

  /// The account behind [request]'s bearer token, if it is one that
  /// [_requireAuth] would accept — live session, approved, not revoked.
  String? _spendingUserId(Request request) {
    final auth = request.headers['authorization'] ?? '';
    if (!auth.startsWith('Bearer ') || auth.length < 20) return null;
    final tokenHash =
        c.sha256.convert(utf8.encode(auth.substring(7).trim())).toString();
    final session = store.sessionsByTokenHash[tokenHash];
    if (session == null ||
        session.expiresAtMs <= DateTime.now().millisecondsSinceEpoch) {
      return null;
    }
    final user = store.usersById[session.userId];
    if (user == null || user.accessRevoked || user.isPending) return null;
    return user.id;
  }

  /// Buckets every request into the limiter matching how expensive it is.
  /// Each bucket keys separately (the tag), so e.g. hammering uploads can't
  /// starve the same IP's ordinary API calls or vice versa.
  (String, RateLimiter) _limiterFor(String method, String path) {
    // The app polls this one every couple of seconds for as long as the user
    // is in their browser, so it cannot share the 15-per-10-minutes auth
    // budget — a single sign-in would exhaust it. It does no work beyond a
    // map lookup and reveals nothing without the ticket.
    if (path == 'api/v1/auth/oauth/poll') {
      return ('op', _generalLimiter);
    }
    if (path.startsWith('api/v1/auth/') && !path.endsWith('/logout')) {
      return ('a', _authLimiter);
    }
    if ((path.startsWith('api/v1/ai/') &&
            (path.endsWith('/chat') ||
                path == 'api/v1/ai/detect' ||
                path == 'api/v1/ai/book-review' ||
                path == 'api/v1/ai/meal-chef' ||
                path == 'api/v1/ai/meal-chef/plan' ||
                path == 'api/v1/ai/transcribe')) ||
        path == 'api/v1/classroom/question' ||
        path == 'api/v1/classroom/review') {
      return ('ai', _aiChatLimiter);
    }
    if (path == 'api/v1/ai/image') {
      return ('img', _aiImageLimiter);
    }
    if (path == 'api/v1/ai/web-search') {
      return ('search', _searchLimiter);
    }
    if (path.startsWith('api/v1/steam/itad/')) {
      return ('itad', _itadLimiter);
    }
    if (path.startsWith('api/v1/ai-benchmarks/')) {
      return ('bench', _benchmarkLimiter);
    }
    // The website's Benchmarks page loads a preview per scene as its gallery
    // scrolls (270 in one test). On the shared budget that locked the same
    // visitor out of the blind arena, and out of their luma app, for a
    // minute, so previews and the rest of the page each get their own.
    if (path.startsWith('api/v1/public/benchmarks/preview/')) {
      return ('pubprev', _benchmarkLimiter);
    }
    if (path == 'api/v1/public/benchmarks' ||
        path.startsWith('api/v1/public/benchmarks/')) {
      return ('pubbench', _generalLimiter);
    }
    if (path.startsWith('api/v1/sync/') &&
        (method == 'PUT' || method == 'DELETE')) {
      return ('w', _syncWriteLimiter);
    }
    if (method == 'POST' &&
        (path.endsWith('/photo') ||
            path.endsWith('/reviews/photo') ||
            path == 'admin/website/upload')) {
      return ('u', _uploadLimiter);
    }
    if (path.startsWith('api/v1/subway/room/')) {
      return ('ws', _socketLimiter);
    }
    if (path == 'admin' || path.startsWith('admin/')) {
      return ('adm', _adminLimiter);
    }
    // Browsing the Team Clipboard's assets library fetches files in
    // batches as the grid scrolls; its own budget keeps that from starving
    // the same device's board polls and sync.
    if (path.startsWith('api/v1/team-board/library/blobs')) {
      return ('lib', _generalLimiter);
    }
    // A Colab notebook reports every few seconds and polls for test chat,
    // from an address it may share with other people's notebooks.
    if (path.startsWith('api/v1/ai-lab/')) {
      return ('ailab', _generalLimiter);
    }
    // Every game asks about the players around it a few times a minute, and
    // friends playing together often share an address.
    if (path.startsWith('api/v1/minecraft/cosmetics/')) {
      return ('mccos', _generalLimiter);
    }
    return ('g', _generalLimiter);
  }

  String _clientKey(Request request) => clientKeyFor(request, config);

  /// The address every per-IP limit, ban and lockout keys on.
  ///
  /// Behind Cloudflare the last X-Forwarded-For hop is a Cloudflare edge
  /// shared by many unrelated clients, so the proxy can instead hand over
  /// the real client in [ServerConfig.clientIpHeader] (the shipped Caddyfile
  /// sets X-Luma-Client-IP from CF-Connecting-IP, overwriting anything the
  /// client sent). IPv6 addresses are bucketed by /64 — one home connection
  /// or VPS gets a whole /64, and keying on /128 would hand an attacker
  /// unlimited fresh budgets.
  static String clientKeyFor(Request request, ServerConfig config) {
    String? raw;
    if (config.trustProxy) {
      final header = config.clientIpHeader;
      if (header != null) {
        final value = request.headers[header]?.split(',').first.trim();
        if (value != null && value.isNotEmpty) raw = value;
      }
      if (raw == null) {
        final forwarded = request.headers['x-forwarded-for'];
        if (forwarded != null && forwarded.isNotEmpty) {
          // Take the LAST entry — that's the one appended by our own trusted
          // proxy. Earlier entries are client-supplied and trivially spoofed,
          // which would let an attacker rotate fake IPs past the rate limiter.
          raw = forwarded.split(',').last.trim();
        }
      }
    }
    if (raw == null) {
      final conn = request.context['shelf.io.connection_info'];
      if (conn is HttpConnectionInfo) raw = conn.remoteAddress.address;
    }
    if (raw == null) return 'unknown';
    return ipBucket(raw);
  }

  /// Gate in front of every Resend call ([_register]'s email-mode branch and
  /// [_resendVerification]): true only when both the per-IP and the global
  /// hourly budget have room, and consumes a slot from each when it does.
  /// Checked *before* anything is written to the store, so a caller that
  /// trips it never even gets a pending account created.
  bool _allowVerificationSend(Request request) =>
      _verificationSendLimiter.allow(_clientKey(request)) &&
      _verificationGlobalLimiter.allow('global');

  /// Wraps a handler so it only runs with a valid bearer token; the session's
  /// user is passed along. Also slides the token expiry forward.
  Handler _requireAuth(
      FutureOr<Response> Function(Request, StoredUser) handler) {
    return (request) async {
      final auth = request.headers['authorization'] ?? '';
      if (!auth.startsWith('Bearer ') || auth.length < 20) {
        return errorResponse(401, 'unauthorized', 'Missing or invalid token.');
      }
      final token = auth.substring(7).trim();
      final tokenHash = c.sha256.convert(utf8.encode(token)).toString();
      final session = store.sessionsByTokenHash[tokenHash];
      final now = DateTime.now().millisecondsSinceEpoch;
      if (session == null || session.expiresAtMs <= now) {
        return errorResponse(
            401, 'unauthorized', 'Session expired. Sign in again.');
      }
      final user = store.usersById[session.userId];
      if (user == null) {
        return errorResponse(401, 'unauthorized', 'Account no longer exists.');
      }
      // Revoking access kills the account's sessions, but this second check
      // keeps the block absolute: it holds for any session issued before the
      // revocation that somehow survived, and it is what the app sees when
      // an operator revokes a device mid-use.
      if (user.accessRevoked) {
        return _accessRevokedResponse(user);
      }
      // An account that is (back to) waiting for approval gets nothing but
      // the account handshake — the app mirrors this by shutting its own
      // server-access gate when it sees this code.
      if (user.isPending) {
        return errorResponse(403, 'account_not_approved',
            'This account is waiting to be approved.');
      }
      // Sliding expiry: refresh when past the halfway point.
      final half = config.tokenTtl.inMilliseconds ~/ 2;
      if (session.expiresAtMs - now < half) {
        await store.lock.synchronized(() async {
          session.expiresAtMs = now + config.tokenTtl.inMilliseconds;
          await store.saveSessions();
        });
      }
      final response = await runZoned(
        () async => await handler(request, user),
        zoneValues: {
          #trackBackendAiUsage:
              request.headers['x-luma-track-ai-usage'] == 'true',
        },
      );
      if (store.usersById.containsKey(user.id)) {
        store.userTraffic.record(
          user.id,
          uploadBytes: request.contentLength ?? 0,
          downloadBytes: response.contentLength ?? 0,
        );
      }
      return response;
    };
  }

  /// Wraps a handler so it only runs for an authenticated admin. If no admin
  /// key is configured, the route behaves as if it doesn't exist (404)
  /// rather than being left open.
  ///
  /// Primary path: a session cookie set by [_adminLoginSubmit] after the
  /// operator enters the key once at /admin/login — this is what the
  /// dashboard itself uses, so the key never appears in a URL, browser
  /// history, or a reverse-proxy access log line. Fallback path, for
  /// non-browser callers (curl, scripts): the raw key via the `X-Admin-Key`
  /// header. Old bookmarked URLs containing a key redirect to the login form.
  Handler _requireAdmin(FutureOr<Response> Function(Request) handler) {
    return (request) async {
      if (!config.adminEnabled) {
        return errorResponse(404, 'not_found', 'Not found.');
      }
      if (request.url.queryParameters.containsKey('key')) {
        return _withAdminHeaders(Response.found('/admin/login'));
      }
      // A signed-in operator is let through before any failure budget is
      // consulted: someone else's wrong guesses from the same address (a
      // shared Cloudflare edge, a NAT) must never lock out a valid session.
      if (_hasValidAdminSession(request)) {
        return _withAdminHeaders(await handler(request));
      }

      final clientKey = _clientKey(request);
      // Refuse outright while this IP (or the whole server) is over its
      // failed-attempt budget — only *failed* attempts count, so the
      // dashboard's own polling never locks a legitimate operator out.
      final locked = _adminLockout(clientKey);
      if (locked != null) {
        return errorResponse(429, 'rate_limited',
                'Too many failed admin attempts. Try again later.')
            .change(headers: {'Retry-After': '$locked'});
      }

      // Fall back to the raw key, for non-browser/API callers (curl, scripts)
      // that don't hold a session cookie.
      final provided = request.headers['x-admin-key'];
      if (provided == null) {
        // No credential of any kind — most likely a browser navigating here
        // directly, so send it to the login form rather than a bare 401.
        return Response.found('/admin/login');
      }
      final expected = config.adminKey!;
      final match =
          constantTimeEquals(utf8.encode(provided), utf8.encode(expected));
      if (!match) {
        _noteAdminFailure(clientKey);
        return errorResponse(
            401, 'unauthorized', 'Invalid or missing admin key.');
      }
      // Scripts need the second factor too, as an X-Admin-Totp header with
      // the authenticator's current code — otherwise the header would be a
      // way round the code the login form asks for.
      if (_totpInForce) {
        if (!_adminTotp.enrolled) {
          return errorResponse(403, 'totp_not_enrolled',
              'Sign in at /admin/login once to set up the authenticator app.');
        }
        if (!_adminTotp.verifyHeader(request.headers['x-admin-totp'] ?? '')) {
          _noteAdminFailure(clientKey);
          return errorResponse(401, 'totp_required',
              'Send the authenticator code in the X-Admin-Totp header.');
        }
      }
      return _withAdminHeaders(await handler(request));
    };
  }

  Response _establishAdminSession(Response response, Request request,
      {String? trustCookie}) {
    final token = base64UrlEncode(randomBytes(32)).replaceAll('=', '');
    final tokenHash = c.sha256.convert(utf8.encode(token)).toString();
    _pruneAdminSessions();
    _adminSessionByTokenHash[tokenHash] = AdminSession(
      expiresAt: DateTime.now().millisecondsSinceEpoch +
          _adminSessionTtl.inMilliseconds,
      keyFp: _adminKeyFingerprint,
    );
    _adminSessions.save(_adminSessionByTokenHash);
    final secure = _isSecureRequest(request);
    final session = '$_adminCookieName=$token; Path=/admin; HttpOnly; '
        'SameSite=Strict${secure ? '; Secure' : ''}; '
        'Max-Age=${_adminSessionTtl.inSeconds}';
    return response.change(headers: {
      'Set-Cookie': [session, if (trustCookie != null) trustCookie],
    });
  }

  /// The dashboard used to carry the admin key in its URL (every link, form
  /// action, and fetch call) — that leaks into reverse-proxy access logs,
  /// browser history, and the Referer header. These headers close that off
  /// for the cookie-authenticated path; `no-store` also keeps a shared/public
  /// machine from caching a page full of account data.
  ///
  /// A handler that sets its own Content-Security-Policy keeps it: the
  /// framing editor's scene page is sandboxed to an opaque origin by its
  /// own policy, which is stricter about the dashboard than this one.
  Response _withAdminHeaders(Response response) => response.change(headers: {
        'Referrer-Policy': 'no-referrer',
        'Cache-Control': 'no-store',
        if (response.headers['content-security-policy'] case final own?)
          'Content-Security-Policy': own
        else
        // The dashboard is self-contained (inline styles/scripts, same-origin
        // fetches) — everything external is refused, so even an HTML-injection
        // slip could not load or exfiltrate to an outside host.
        // 'self' in style-src is what lets the wiki editor's preview iframe
        // load /admin/website/preview/page.css — a srcdoc iframe inherits this
        // policy, and 'unsafe-inline' alone covers <style> blocks but refuses
        // <link rel=stylesheet>, which left the live preview unstyled.
        'Content-Security-Policy': "default-src 'none'; "
            "style-src 'self' 'unsafe-inline'; script-src 'unsafe-inline'; "
            "img-src 'self' data:; media-src 'self' data:; "
            "connect-src 'self'; form-action 'self'; "
            "frame-src 'self'; frame-ancestors 'self'; base-uri 'none'; "
            "font-src 'self'",
      });

  String? _adminSessionToken(Request request) =>
      _adminCookie(request, _adminCookieName);

  String? _adminCookie(Request request, String cookieName) {
    final cookieHeader = request.headers['cookie'];
    if (cookieHeader == null) return null;
    for (final part in cookieHeader.split(';')) {
      final eq = part.indexOf('=');
      if (eq < 0) continue;
      final name = part.substring(0, eq).trim();
      if (name == cookieName) return part.substring(eq + 1).trim();
    }
    return null;
  }

  /// Whether this browser holds a live trust cookie, letting its sign-in
  /// skip the authenticator code (never the admin key).
  bool _isTrustedAdminDevice(Request request) {
    final token = _adminCookie(request, _adminTrustCookieName);
    if (token == null || token.isEmpty) return false;
    if (!_totpInForce || !_adminTotp.enrolled) return false;
    final tokenHash = c.sha256.convert(utf8.encode(token)).toString();
    final trust = _adminTrustByTokenHash[tokenHash];
    if (trust == null) return false;
    if (trust.expiresAt <= DateTime.now().millisecondsSinceEpoch ||
        !constantTimeEquals(
            utf8.encode(trust.keyFp), utf8.encode(_adminKeyFingerprint))) {
      _adminTrustByTokenHash.remove(tokenHash);
      _adminTrustedDevices.save(_adminTrustByTokenHash);
      return false;
    }
    return true;
  }

  /// The Set-Cookie value that trusts this browser for [_adminTrustTtl].
  /// Scoped to the login routes: no other page needs to see it.
  ///
  /// SameSite=Lax, not Strict: Cloudflare Access sits in front of /admin,
  /// and when its session runs out the browser comes back to the login page
  /// through a redirect that started on cloudflareaccess.com. A Strict
  /// cookie is withheld on that navigation, so the page asked for the code
  /// once a day on a trusted device. Lax still keeps it off cross-site
  /// POSTs, and the cookie never stands in for the admin key.
  String _trustAdminDevice(Request request) {
    final token = base64UrlEncode(randomBytes(32)).replaceAll('=', '');
    final now = DateTime.now().millisecondsSinceEpoch;
    _adminTrustByTokenHash
      ..removeWhere((_, t) => t.expiresAt <= now || t.keyFp != _adminKeyFingerprint)
      ..[c.sha256.convert(utf8.encode(token)).toString()] = AdminSession(
        expiresAt: now + _adminTrustTtl.inMilliseconds,
        keyFp: _adminKeyFingerprint,
      );
    _adminTrustedDevices.save(_adminTrustByTokenHash);
    return _trustCookie(request, token, _adminTrustTtl.inSeconds);
  }

  /// The trust cookie this browser already holds, sent again with today's
  /// attributes and the lifetime it has left.
  ///
  /// A cookie from when it was still SameSite=Strict is withheld on the way
  /// back from Cloudflare Access, so the login page asks for the code, yet
  /// it does come along with the form's own POST. Without sending it again
  /// here it would stay Strict, and the page would ask every day until it
  /// ran out.
  String? _resendTrustCookie(Request request) {
    final token = _adminCookie(request, _adminTrustCookieName);
    if (token == null) return null;
    final trust = _adminTrustByTokenHash[
        c.sha256.convert(utf8.encode(token)).toString()];
    if (trust == null) return null;
    final left = trust.expiresAt - DateTime.now().millisecondsSinceEpoch;
    if (left < 1000) return null;
    return _trustCookie(request, token, left ~/ 1000);
  }

  String _trustCookie(Request request, String token, int maxAgeSeconds) {
    final secure = _isSecureRequest(request);
    return '$_adminTrustCookieName=$token; Path=/admin/login; HttpOnly; '
        'SameSite=Lax${secure ? '; Secure' : ''}; '
        'Max-Age=$maxAgeSeconds';
  }

  bool _hasValidAdminSession(Request request) {
    final token = _adminSessionToken(request);
    if (token == null) return false;
    // No session counts until the authenticator is set up, so one made
    // before the second factor existed has to sign in again with a code.
    if (_totpInForce && !_adminTotp.enrolled) return false;
    final tokenHash = c.sha256.convert(utf8.encode(token)).toString();
    final session = _adminSessionByTokenHash[tokenHash];
    if (session == null) return false;
    if (session.expiresAt <= DateTime.now().millisecondsSinceEpoch ||
        !constantTimeEquals(
            utf8.encode(session.keyFp), utf8.encode(_adminKeyFingerprint))) {
      _adminSessionByTokenHash.remove(tokenHash);
      return false;
    }
    return true;
  }

  void _pruneAdminSessions() {
    final now = DateTime.now().millisecondsSinceEpoch;
    _adminSessionByTokenHash.removeWhere((_, session) =>
        session.expiresAt <= now || session.keyFp != _adminKeyFingerprint);
  }

  /// Binds sessions to the admin key and, when the second factor is in
  /// force, to the enrolled TOTP secret: rotating either one signs every
  /// dashboard out.
  String get _adminKeyFingerprint {
    final totp = _totpInForce ? _adminTotp.secret : null;
    final material = totp == null
        ? config.adminKey!
        : '${config.adminKey!}\u0000totp:${base32Encode(totp)}';
    return c.Hmac(c.sha256, store.serverSecret)
        .convert(utf8.encode(material))
        .toString();
  }

  late final AdminSessionStore _adminSessions =
      AdminSessionStore(config.dataDir);

  late final AdminSessionStore _adminTrustedDevices = AdminSessionStore(
      config.dataDir,
      fileName: 'admin_trusted_devices.json');

  late final AdminTotp _adminTotp = AdminTotp(
    config.dataDir,
    envSecret: config.adminTotpSecret,
    storageKey: config.effectiveSecretsKey,
  );

  /// Server-wide ceiling on failed admin sign-ins (wrong key or wrong code),
  /// on top of the per-IP [_adminFailLimiter]: an attacker spreading guesses
  /// over many addresses still gets no more than this many an hour. Tripping
  /// it locks the login form for everyone, but never an operator who is
  /// already signed in — [_requireAdmin] checks the session first.
  final RateLimiter _adminGlobalFailLimiter =
      RateLimiter(maxRequests: 20, window: const Duration(hours: 1));

  /// Authenticator-app enrollments started at /admin/login but not yet
  /// confirmed with a code, keyed by SHA-256 of the one-time token the
  /// enrollment form carries.
  final Map<String, ({Uint8List secret, int expiresAtMs})>
      _pendingTotpEnrollments = {};
  static const _totpEnrollmentTtl = Duration(minutes: 10);

  bool get _totpInForce => config.adminTotpRequired;

  void _noteAdminFailure(String clientKey) {
    _adminFailLimiter.allow(clientKey);
    _adminGlobalFailLimiter.allow('global');
  }

  /// Seconds the login stays locked for [clientKey], or null when it isn't.
  int? _adminLockout(String clientKey) {
    if (_adminFailLimiter.isLimited(clientKey)) {
      return _adminFailLimiter.retryAfterSeconds(clientKey);
    }
    if (_adminGlobalFailLimiter.isLimited('global')) {
      return _adminGlobalFailLimiter.retryAfterSeconds('global');
    }
    return null;
  }

  /// Whether to mark the session cookie `Secure` (HTTPS-only). Mirrors the
  /// scheme-detection [_originHint] already uses for the landing page: trust
  /// the proxy's forwarded-proto header, and otherwise assume plain HTTP only
  /// on localhost.
  bool _isSecureRequest(Request request) {
    final proto = request.headers['x-forwarded-proto'];
    if (proto != null) return proto == 'https';
    final host = request.headers['host'] ?? '';
    return !(host.startsWith('localhost') || host.startsWith('127.'));
  }

  static String _fmtWait(int seconds) {
    if (seconds < 60) return '$seconds second${seconds == 1 ? '' : 's'}';
    final minutes = (seconds / 60).ceil();
    return '$minutes minute${minutes == 1 ? '' : 's'}';
  }

  static const _adminFavicon =
      '<link rel="icon" type="image/png" href="data:image/png;base64,'
      'iVBORw0KGgoAAAANSUhEUgAAABAAAAAQCAYAAAAf8/9hAAABwklEQVR4nJWTTUsCQRjH/0Oz'
      'pkEltCuB6KXwVEoaHvNS5FexS1FdLD9Cb1DnutaxznUtPdQHSC9SoKwb1LqS65obM+tOL65E'
      'Dww78+z8f/P2/GkqvmKOECoRQgj+EbZt2x9216JMrCgy0bSXgUkMKcsyGg3N4x8hI6ASZR0v'
      'sbMKPMUspqdDqNdVQt1EKCRDVTWXjsXUIqgk4e7ulud8Ph/8/lHoepOP63WVfwXAFQcCAezu'
      'FBCNRpBby4kVO50Ob7+D/k5sbW4jHo/j/OIcrVbLc/tDAbMzs0in07z//PT0p1gAJibG0W6b'
      'iMVi4oeiKENFweAkXl/fvgDuxdjfJi0vr+Dy6hLdbncAYBhfR/txhHL5UfTD4TDW1zdwcnIM'
      '0zRFXpIkWJblDahUKrh/uEcqmeLjzFIGiUQCxWIRRrOJSCSC07NT1Go1bwCL/f095PM7mJ+b'
      'd847GUR2Nctf5PDogItleQpu8QlAv7JgGAYKhV3+GsmFJEb9flSrVdzcXEPXdT73e+UKgFtZ'
      'cIyCUqnEG4uxsQB6vd7AZXIAc9UwJ4YUGWpDw/t721PMtJRZkrnKC6L2jcR2JKB9zzh2/rA+'
      'ASX6vpF9KxmpAAAAAElFTkSuQmCC'
      '">';

  String _adminPageHtml(String title, String body) =>
      '<!doctype html><html><head><meta charset="utf-8">'
      '<meta name="viewport" content="width=device-width, initial-scale=1">'
      '$_adminFavicon'
      '<title>luma admin — ${_htmlEscape(title)}</title>'
      '<style>$_adminCss</style></head><body><div class="wrap" '
      'style="max-width:380px;padding-top:15vh">'
      '<header class="top"><h1>luma<span class="dot">.</span> admin</h1></header>'
      '<div class="card">$body</div></div></body></html>';

  static String _adminErrorLine(String? message) => message == null
      ? ''
      : '<p class="hint" style="color:#e07e7e">${_htmlEscape(message)}</p>';

  /// The authenticator code field, shared by the sign-in and enrollment
  /// forms. `one-time-code` lets a phone offer the code from the app.
  static String _totpInput({bool disabled = false}) =>
      '<input type="text" name="code" placeholder="6-digit code" required '
      'inputmode="numeric" autocomplete="one-time-code" pattern="[0-9 ]{6,7}" '
      'maxlength="7" ${disabled ? 'disabled' : ''} style="width:100%">';

  static String _trustDeviceCheckbox({bool disabled = false}) =>
      '<label class="hint" style="display:flex;gap:8px;align-items:center;'
      'margin:0;cursor:pointer">'
      '<input type="checkbox" name="trust" value="1" '
      '${disabled ? 'disabled' : ''}>'
      'Trust this device for 30 days (the admin key is still asked every '
      '12 hours)</label>';

  String _adminLoginFormHtml(
      {bool failed = false, int? lockedSeconds, bool trusted = false}) {
    final misconfigured = _totpInForce && _adminTotp.misconfigured;
    final askCode = _totpInForce && _adminTotp.enrolled && !trusted;
    final enrollNext = _totpInForce && !_adminTotp.enrolled && !misconfigured;
    final message = lockedSeconds != null
        ? 'Too many failed attempts — try again in ${_fmtWait(lockedSeconds)}.'
        : misconfigured
            ? 'LUMA_ADMIN_TOTP_SECRET is not a valid key — fix it in the '
                'server .env and restart.'
            : (failed
                ? (askCode
                    ? 'Invalid admin key or authenticator code.'
                    : 'Invalid admin key.')
                : null);
    final disabled = lockedSeconds != null || misconfigured;
    final enrollHint = enrollNext
        ? '<p class="hint">Next you will link an authenticator app (Google '
            'Authenticator, Authy, 1Password…). Every sign-in after that asks '
            'for its 30-second code.</p>'
        : '';
    return _adminPageHtml(
        'sign in',
        '${_adminErrorLine(message)}'
            '<form method="post" action="/admin/login">'
            '<div class="product-form" style="flex-direction:column;align-items:stretch">'
            '<input type="password" name="key" placeholder="Admin key" autofocus required '
            'autocomplete="current-password" '
            '${disabled ? 'disabled' : ''} style="width:100%">'
            '${askCode ? _totpInput(disabled: disabled) : ''}'
            '${askCode ? _trustDeviceCheckbox(disabled: disabled) : ''}'
            '<button type="submit" class="btn btn-primary" '
            '${disabled ? 'disabled' : ''}>Sign in</button>'
            '</div></form>$enrollHint'
            '${trusted && !disabled ? '<p class="hint">This device is trusted, '
                'so no authenticator code is needed.</p>' : ''}');
  }

  /// Step two of the first sign-in: show the new secret and ask for a code
  /// from it, which proves the operator's app really holds it before the
  /// server starts requiring it.
  String _totpEnrollHtml(String enrollmentToken, Uint8List secret,
      {String? error}) {
    final key = base32Encode(secret);
    final grouped = [
      for (var i = 0; i < key.length; i += 4)
        key.substring(i, i + 4 > key.length ? key.length : i + 4)
    ].join(' ');
    final uri = AdminTotp.otpauthUri(secret);
    return _adminPageHtml(
        'set up authenticator',
        '${_adminErrorLine(error)}'
            '<p><strong>Link your authenticator app</strong></p>'
            '<p class="hint">Scan this code with your authenticator app '
            '(Microsoft Authenticator: <em>+ → Other account</em>).</p>'
            '<div style="margin:12px 0">${AdminTotp.qrSvg(secret)}</div>'
            '<p class="hint">Can\'t scan? Choose <em>Enter a setup key</em> '
            '(time-based) and type this key — or, on the phone that has the '
            'app, tap the button below.</p>'
            '<p style="font-family:ui-monospace,monospace;font-size:15px;'
            'letter-spacing:.04em;word-break:break-all;user-select:all">'
            '${_htmlEscape(grouped)}</p>'
            '<p><a class="btn" href="${_htmlEscape(uri)}">Open in authenticator app</a></p>'
            '<form method="post" action="/admin/login/enroll">'
            '<input type="hidden" name="enrollment" value="${_htmlEscape(enrollmentToken)}">'
            '<div class="product-form" style="flex-direction:column;align-items:stretch">'
            '${_totpInput()}'
            '<button type="submit" class="btn btn-primary">Confirm and sign in</button>'
            '</div></form>'
            '<p class="hint">This key is shown once. Lost the phone? Delete '
            "admin_totp.json from the server's data directory and sign in "
            'again to re-enroll.</p>');
  }

  Response _adminHtml(int status, String body) => Response(status,
      body: body,
      headers: {
        'Content-Type': 'text/html; charset=utf-8',
        'Cache-Control': 'no-store',
        'Referrer-Policy': 'no-referrer',
      });

  Response _adminLoginPage(Request request) {
    if (!config.adminEnabled)
      return errorResponse(404, 'not_found', 'Not found.');
    final locked = int.tryParse(request.url.queryParameters['locked'] ?? '');
    return _adminHtml(
        200,
        _adminLoginFormHtml(
            failed: request.url.queryParameters.containsKey('failed'),
            lockedSeconds: locked,
            trusted: _isTrustedAdminDevice(request)));
  }

  /// The login and enrollment routes are reachable by anyone, so the body is
  /// capped: each form is a couple of short fields, and an uncapped read
  /// would let a single request stream gigabytes into memory.
  Future<Map<String, String>> _readAdminForm(Request request) async {
    try {
      final raw = await _readCappedString(request, 4096);
      if (raw != null) return Uri.splitQueryString(raw);
    } catch (_) {}
    return const {};
  }

  Future<Response> _adminLoginSubmit(Request request) async {
    if (!config.adminEnabled)
      return errorResponse(404, 'not_found', 'Not found.');
    final clientKey = _clientKey(request);
    final locked = _adminLockout(clientKey);
    if (locked != null) return Response.found('/admin/login?locked=$locked');
    final form = await _readAdminForm(request);
    final provided = form['key'] ?? '';
    final match = constantTimeEquals(
        utf8.encode(provided), utf8.encode(config.adminKey!));
    if (!match) {
      _noteAdminFailure(clientKey);
      return Response.found('/admin/login?failed=1');
    }

    if (_totpInForce) {
      if (_adminTotp.misconfigured) return Response.found('/admin/login');
      if (!_adminTotp.enrolled) {
        final token = base64UrlEncode(randomBytes(32)).replaceAll('=', '');
        final secret = AdminTotp.newSecret();
        final now = DateTime.now().millisecondsSinceEpoch;
        _pendingTotpEnrollments
          ..removeWhere((_, e) => e.expiresAtMs <= now)
          ..[c.sha256.convert(utf8.encode(token)).toString()] = (
            secret: secret,
            expiresAtMs: now + _totpEnrollmentTtl.inMilliseconds,
          );
        return _adminHtml(200, _totpEnrollHtml(token, secret));
      }
      if (_isTrustedAdminDevice(request)) {
        return _establishAdminSession(Response.found('/admin'), request,
            trustCookie: _resendTrustCookie(request));
      }
      if (!_adminTotp.verifyLogin(form['code'] ?? '')) {
        _noteAdminFailure(clientKey);
        return Response.found('/admin/login?failed=1');
      }
      if (form['trust'] == '1') {
        return _establishAdminSession(Response.found('/admin'), request,
            trustCookie: _trustAdminDevice(request));
      }
    }

    return _establishAdminSession(Response.found('/admin'), request);
  }

  /// Confirms an enrollment begun by [_adminLoginSubmit]. The one-time token
  /// in the form is only ever handed to someone who just typed the admin
  /// key, and [AdminTotp.completeEnrollment] refuses once a secret is kept.
  Future<Response> _adminTotpEnrollSubmit(Request request) async {
    if (!config.adminEnabled || !_totpInForce) {
      return errorResponse(404, 'not_found', 'Not found.');
    }
    final clientKey = _clientKey(request);
    final locked = _adminLockout(clientKey);
    if (locked != null) return Response.found('/admin/login?locked=$locked');
    final form = await _readAdminForm(request);
    final token = form['enrollment'] ?? '';
    final tokenHash = c.sha256.convert(utf8.encode(token)).toString();
    final pending = _pendingTotpEnrollments[tokenHash];
    if (pending == null ||
        pending.expiresAtMs <= DateTime.now().millisecondsSinceEpoch ||
        _adminTotp.enrolled) {
      _pendingTotpEnrollments.remove(tokenHash);
      return Response.found('/admin/login');
    }
    if (!_adminTotp.completeEnrollment(pending.secret, form['code'] ?? '')) {
      _noteAdminFailure(clientKey);
      return _adminHtml(
          200,
          _totpEnrollHtml(token, pending.secret,
              error: "That code did not match. Check that the phone's clock "
                  'is set automatically and use the newest code. Server '
                  'time: ${DateTime.now().toUtc().toIso8601String().substring(11, 19)} UTC.'));
    }
    _pendingTotpEnrollments.clear();
    // Anything signed in before the second factor existed is void now; the
    // fingerprint change already does this, the clear makes it immediate.
    _adminSessionByTokenHash.clear();
    await store.logActivity('admin_totp_enrolled',
        'Authenticator app linked to the admin dashboard');
    return _establishAdminSession(Response.found('/admin'), request);
  }

  Response _adminLogout(Request request) {
    final token = _adminSessionToken(request);
    if (token != null) {
      _adminSessionByTokenHash
          .remove(c.sha256.convert(utf8.encode(token)).toString());
      _adminSessions.save(_adminSessionByTokenHash);
    }
    return Response.found('/admin/login', headers: {
      'Set-Cookie': '$_adminCookieName=; Path=/admin; HttpOnly; '
          'SameSite=Strict; Max-Age=0',
    });
  }

  /// Also forgets every trusted device, so the next sign-in anywhere asks
  /// for the authenticator code again.
  Response _adminLogoutAll(Request request) {
    _adminSessionByTokenHash.clear();
    _adminSessions.save(_adminSessionByTokenHash);
    _adminTrustByTokenHash.clear();
    _adminTrustedDevices.save(_adminTrustByTokenHash);
    return _adminLogout(request);
  }

  // ---- Handlers: misc -----------------------------------------------------

  /// A friendly landing page. This server is an API, not a website — there is
  /// nothing to browse here; the luma app connects to it directly.
  Response _root(Request request) {
    if (isApexHost(request.headers['host'])) {
      return Response.ok(kApexLandingHtml,
          headers: {'Content-Type': 'text/html; charset=utf-8'});
    }
    return _syncLanding(request);
  }

  Response _syncLanding(Request request) => Response.ok(
        '<!doctype html><html><head><meta charset="utf-8">'
        '<title>luma sync server</title>$kSiteIconLink'
        '<style>body{background:#161320;color:#e8e4f3;font-family:system-ui,'
        'sans-serif;display:flex;min-height:100vh;margin:0;align-items:center;'
        'justify-content:center}main{max-width:420px;padding:32px;text-align:'
        'center}h1{font-size:20px;margin:0 0 8px}p{color:#a49fb8;line-height:'
        '1.5;font-size:14px}code{background:#241f33;padding:2px 6px;border-radius'
        ':6px}</style></head><body><main>'
        '<h1>luma sync server</h1>'
        '<p>It\'s running. This is an API for the luma app, not a website — '
        'open luma and add <code>${_originHint(request)}</code> as your server '
        'address under <b>Settings &rarr; Sync &amp; account</b>.</p>'
        '<p>Status: <code>/health</code></p>'
        '</main></body></html>',
        headers: {'Content-Type': 'text/html; charset=utf-8'},
      );

  /// Best-effort reconstruction of the URL the user reached us on, for the
  /// landing page hint.
  static String _originHint(Request request) {
    final host = request.headers['host'];
    if (host == null || host.isEmpty) return 'http://localhost:8080';
    // Behind Caddy the original scheme arrives here; default to http locally.
    final scheme = request.headers['x-forwarded-proto'] ??
        (host.startsWith('localhost') || host.startsWith('127.')
            ? 'http'
            : 'https');
    return '$scheme://$host';
  }

  Response _health(Request request) => jsonResponse(200, {
        'ok': true,
        'name': 'luma-sync-server',
        'registration': config.registrationEnabled ? 'open' : 'closed',
        'approval': config.approvalMode.name,
      });

  // ---- Handlers: auth -----------------------------------------------------

  /// Returns the client-side KDF parameters for an email. For unknown emails
  /// a stable fake salt is fabricated so accounts cannot be enumerated.
  Future<Response> _authParams(Request request) async {
    final body = await _readJson(request);
    final email = _normalizeEmail(body['email']);
    if (email == null) return errorResponse(400, 'bad_email', 'Invalid email.');

    final userId = store.userIdByEmail[email];
    final user = userId == null ? null : store.usersById[userId];
    if (user != null) {
      return jsonResponse(200, {
        'kdfSalt': user.kdfSalt,
        'kdfIterations': user.kdfIterations,
      });
    }
    final fake = c.Hmac(c.sha256, store.serverSecret)
        .convert(utf8.encode('kdf-salt:$email'))
        .bytes
        .sublist(0, 16);
    return jsonResponse(200, {
      'kdfSalt': base64Encode(fake),
      'kdfIterations': _defaultClientIterations,
    });
  }

  Future<Response> _register(Request request) async {
    if (!config.registrationEnabled) {
      return errorResponse(403, 'registration_closed',
          'This server does not accept new accounts.');
    }
    final body = await _readJson(request);

    final email = _normalizeEmail(body['email']);
    if (email == null) return errorResponse(400, 'bad_email', 'Invalid email.');

    final authKey = _decodeB64(body['authKey'], minLen: 32, maxLen: 64);
    if (authKey == null) {
      return errorResponse(400, 'bad_auth_key', 'Invalid auth key.');
    }
    final kdfSalt = _decodeB64(body['kdfSalt'], minLen: 16, maxLen: 64);
    if (kdfSalt == null) {
      return errorResponse(400, 'bad_kdf_salt', 'Invalid KDF salt.');
    }
    final iterations = body['kdfIterations'];
    if (iterations is! int || iterations < 50000 || iterations > 5000000) {
      return errorResponse(
          400, 'bad_kdf_iterations', 'Invalid KDF iterations.');
    }
    final deviceLabel = body['deviceLabel'] as String?;

    // Checked before anything touches the store: a caller over budget for
    // Resend sends gets refused outright rather than left with a pending
    // account it can never get a code for.
    if (config.approvalMode == ApprovalMode.email &&
        !_allowVerificationSend(request)) {
      return errorResponse(429, 'rate_limited',
          'Too many verification emails requested right now. Try again later.');
    }

    return store.lock.synchronized(() async {
      if (store.userIdByEmail.containsKey(email)) {
        return errorResponse(
            409, 'email_taken', 'An account already exists for this email.');
      }
      final authSalt = randomBytes(16);
      final authHash = await _hashAuthKey(authKey, authSalt);
      final mode = config.approvalMode;
      final user = StoredUser(
        id: base64UrlEncode(randomBytes(12)).replaceAll('=', ''),
        email: email,
        authHash: base64Encode(authHash),
        authSalt: base64Encode(authSalt),
        kdfSalt: base64Encode(kdfSalt),
        kdfIterations: iterations,
        // New accounts start on the free 'core' plan; quota comes from the
        // plan map, not LUMA_QUOTA_BYTES — see kPlanQuotaBytes.
        quotaBytes: kPlanQuotaBytes[kDefaultPlanId]!,
        createdAtMs: DateTime.now().millisecondsSinceEpoch,
        status: mode.holdsNewAccounts ? 'pending' : 'active',
      );
      // Noted here as well as at login so an account that never got as far as
      // signing in — the common case for one waiting on manual approval —
      // still has an address the dashboard's "IP ban" action can act on.
      user.noteIp(_clientKey(request));
      store.usersById[user.id] = user;
      store.userIdByEmail[email] = user.id;

      if (!mode.holdsNewAccounts) {
        await store.saveUsers();
        await store.logActivity('account_registered', '$email registered');
        final token = await _createSession(user, deviceLabel: deviceLabel);
        return jsonResponse(201, {
          'token': token.$1,
          'expiresAtMs': token.$2,
          'quotaBytes': user.quotaBytes,
          'approval': mode.name,
        });
      }

      if (mode == ApprovalMode.manual) {
        // Nothing to send and nothing for the user to do: the account sits
        // in 'pending' until the operator approves it from /admin.
        await store.saveUsers();
        await store.logActivity(
            'account_registered', '$email registered (awaiting approval)');
        return jsonResponse(201, {
          'status': 'pending_approval',
          'approval': mode.name,
          'message': 'Account created. It has to be approved by the server '
              'operator before you can sign in — no email needed, just try '
              'signing in once they have approved it.',
        });
      }

      final verificationCode = await _issueVerificationCode(user);
      await store.saveUsers();
      await store.logActivity(
          'account_registered', '$email registered (pending verification)');
      await _sendVerificationEmail(user, verificationCode);
      return jsonResponse(201, {
        'status': 'pending_approval',
        'approval': mode.name,
        'message': 'We sent a 6-digit code to $email — enter it to verify '
            'your account before signing in.',
      });
    });
  }

  /// Refusal handed to a sign-in attempt on an account an admin has flagged
  /// for a password reset. The app matches on the code and shows its
  /// "choose a new password" screen (see PasswordResetPage).
  Response _passwordResetRequiredResponse() => errorResponse(
      403,
      'password_reset_required',
      'The server operator reset this account\'s password. Open luma on a '
          'device that is still signed in and choose a new password there, '
          'then sign in with it here — or use "Forgot password?" to get a '
          'reset code by email.');

  /// Refusal handed to an account whose access an operator revoked. Carries
  /// their note when there is one, because "you are locked out" with no
  /// reason is the worst version of this message.
  Response _accessRevokedResponse(StoredUser user) => errorResponse(
      403,
      'access_revoked',
      user.accessRevokedReason == null || user.accessRevokedReason!.isEmpty
          ? 'The server operator has revoked this account\'s access. Contact '
              'them to have it restored.'
          : 'The server operator has revoked this account\'s access: '
              '${user.accessRevokedReason}');

  Response? _loginEligibility(StoredUser u) {
    if (u.accessRevoked) return _accessRevokedResponse(u);
    if (u.passwordResetRequired) return _passwordResetRequiredResponse();
    if (u.awaitingApproval) {
      // Its own code, so the app stops offering code entry and settles into
      // "created, waiting on the operator" instead.
      return errorResponse(
          403,
          'account_awaiting_approval',
          'Your account is created and your email is verified. It is now '
              'waiting for the server operator to approve it.');
    }
    if (u.isPending) {
      return errorResponse(
          403,
          'account_pending_approval',
          config.approvalMode == ApprovalMode.email
              ? 'Please verify your email address before signing in.'
              : 'This account is waiting to be approved by the server '
                  'operator.');
    }
    return null;
  }

  Future<Response> _login(Request request) async {
    final body = await _readJson(request);
    final email = _normalizeEmail(body['email']);
    final authKey = _decodeB64(body['authKey'], minLen: 32, maxLen: 64);
    final deviceLabel = body['deviceLabel'] as String?;
    if (email == null || authKey == null) {
      return errorResponse(400, 'bad_request', 'Invalid email or auth key.');
    }

    final userId = store.userIdByEmail[email];
    final user = userId == null ? null : store.usersById[userId];
    final clientKey = _clientKey(request);

    // Refuse before doing any hashing work while this requester is over its
    // failed-attempt budget for this address (see [_loginLocked]).
    if (_loginLocked(email, clientKey, user)) {
      return errorResponse(429, 'rate_limited',
          'Too many failed sign-in attempts for this account. Try again later.');
    }

    // Always burn the same hashing work so response timing does not reveal
    // whether the account exists.
    final salt = user != null
        ? Uint8List.fromList(base64Decode(user.authSalt))
        : randomBytes(16);
    final hash = await _hashAuthKey(authKey, salt);

    if (user == null ||
        !constantTimeEquals(hash, base64Decode(user.authHash))) {
      _noteLoginFailure(email, clientKey);
      // A forced reset is announced even on a wrong password, because the
      // password that is on file is exactly the one the user can no longer
      // use — telling them "wrong password" would send them round in
      // circles. It reveals nothing an attacker can act on: the reset can
      // only be finished from a device that already holds a session.
      if (user != null && user.passwordResetRequired) {
        return _passwordResetRequiredResponse();
      }
      return errorResponse(
          401, 'invalid_credentials', 'Wrong email or password.');
    }

    // Checked only once the password is known to be right, so this never
    // becomes a way to probe which addresses have accounts. (The reset check
    // above cannot afford that luxury — there, no password is correct.)
    final ineligible = _loginEligibility(user);
    if (ineligible != null) return ineligible;

    return store.lock.synchronized(() async {
      final token = await _createSession(user, deviceLabel: deviceLabel);
      user.lastLoginAtMs = DateTime.now().millisecondsSinceEpoch;
      // The only place an account gets linked to an address, which is what
      // the dashboard's "IP ban" action then acts on.
      user.noteIp(_clientKey(request));
      await store.saveUsers();
      await store.logActivity('login', '${user.email} logged in');
      return jsonResponse(200, {
        'token': token.$1,
        'expiresAtMs': token.$2,
        'quotaBytes': user.quotaBytes,
      });
    });
  }

  // ---- Handlers: sign in with Google / GitHub -----------------------------

  /// Which providers this deployment has credentials for. Called before the
  /// sign-in screen is drawn, so an operator who configured neither simply
  /// never sees the buttons.
  Response _oauthProviders(Request request) => jsonResponse(200, {
        'providers': config.enabledOAuthProviders
            .map((spec) => {'id': spec.id, 'name': spec.displayName})
            .toList(),
      });

  /// Opens a flow: returns the provider URL for the app to hand to the
  /// system browser, plus the private ticket it polls with.
  Future<Response> _oauthStart(Request request) async {
    final body = await _readJson(request);
    final spec = OAuthProviderSpec.byId(body['provider'] as String?);
    final providerConfig = spec == null ? null : config.oauthProviders[spec.id];
    if (spec == null || providerConfig == null || !providerConfig.configured) {
      return errorResponse(400, 'unknown_provider',
          'This server is not set up for that sign-in method.');
    }
    final OAuthFlow flow;
    final String ticket;
    try {
      (flow, ticket) = _oauthFlows.create(spec.id);
    } on OAuthException catch (e) {
      return errorResponse(503, 'oauth_busy', e.message);
    }
    final authUrl = Uri.parse(spec.authorizeUrl).replace(queryParameters: {
      'client_id': providerConfig.clientId,
      'redirect_uri': config.oauthRedirectUri(spec.id),
      'response_type': 'code',
      'scope': spec.scope,
      'state': flow.state,
      ...spec.extraAuthorizeParams,
    });
    return jsonResponse(200, {
      'ticket': ticket,
      'authUrl': authUrl.toString(),
      'expiresInSeconds': OAuthFlow.ttl.inSeconds,
    });
  }

  /// Where the provider sends the browser back. Swaps the code for a
  /// verified email, parks the result on the flow, and renders a page the
  /// user can close — the app is polling and picks it up from there.
  Future<Response> _oauthCallback(Request request) async {
    final spec = OAuthProviderSpec.byId(request.params['provider']);
    final providerConfig = spec == null ? null : config.oauthProviders[spec.id];
    if (spec == null || providerConfig == null || !providerConfig.configured) {
      return _verifyPage(404, 'Unknown sign-in provider.');
    }
    final query = request.url.queryParameters;
    final flow = _oauthFlows.byState(query['state']);
    if (flow == null || flow.provider != spec.id) {
      return _verifyPage(
          400, 'This sign-in link has expired. Start again from the luma app.');
    }
    if (query['error'] != null) {
      flow.error = 'Sign-in was cancelled at ${spec.displayName}.';
      return _verifyPage(400, flow.error!);
    }
    final code = query['code'];
    if (code == null || code.isEmpty) {
      flow.error = '${spec.displayName} did not return an authorization code.';
      return _verifyPage(400, flow.error!);
    }

    final OAuthIdentity identity;
    try {
      identity = await _oauthClient.fetchIdentity(
        spec: spec,
        config: providerConfig,
        code: code,
        redirectUri: config.oauthRedirectUri(spec.id),
      );
    } on OAuthException catch (e) {
      flow.error = e.message;
      return _verifyPage(502, e.message);
    } catch (_) {
      flow.error = 'Could not complete sign-in with ${spec.displayName}.';
      return _verifyPage(502, flow.error!);
    }

    return store.lock.synchronized(() async {
      // A previously linked identity wins over the address: someone who
      // changed their email at the provider still lands on their own
      // account rather than creating a second one (or, worse, being handed
      // whoever now owns the old address).
      final linkedId =
          store.userIdByOAuth[Store.oauthKey(spec.id, identity.subject)];
      final user = store.usersById[linkedId] ??
          store.usersById[store.userIdByEmail[identity.email]];

      if (user == null && !config.registrationEnabled) {
        flow.error = 'This server does not accept new accounts.';
        return _verifyPage(403, flow.error!);
      }

      flow.identity = identity;
      if (user != null) {
        // Not linked here: an account found by email alone may have been
        // registered by someone who never owned the address. The provider
        // is linked in [_oauthComplete], only once the account's own
        // passphrase has been given as well.
        flow
          ..existingAccount = true
          ..kdfSalt = user.kdfSalt
          ..kdfIterations = user.kdfIterations;
      }
      return _verifyPage(
        200,
        'Signed in as ${identity.email}. You can close this window and go '
        'back to luma.',
      );
    });
  }

  /// Tells the app whether the browser half has landed yet. Requires the
  /// ticket, so knowing a state (which is visible in the browser) is not
  /// enough to learn the email address behind a flow.
  Future<Response> _oauthPoll(Request request) async {
    final body = await _readJson(request);
    final flow = _oauthFlows.byTicket(body['ticket'] as String?);
    if (flow == null) {
      return jsonResponse(200, {
        'status': 'error',
        'message': 'This sign-in attempt expired. Please try again.',
      });
    }
    if (flow.error != null) {
      _oauthFlows.remove(flow);
      return jsonResponse(200, {'status': 'error', 'message': flow.error});
    }
    if (!flow.ready) return jsonResponse(200, {'status': 'pending'});
    return jsonResponse(200, {
      'status': 'ready',
      'provider': flow.provider,
      'email': flow.identity!.email,
      'displayName': flow.identity!.displayName,
      'existingAccount': flow.existingAccount,
      if (flow.kdfSalt != null) 'kdfSalt': flow.kdfSalt,
      if (flow.kdfIterations != null) 'kdfIterations': flow.kdfIterations,
    });
  }

  /// Finishes the sign-in. The provider settled *who* the user is; this is
  /// where they prove they hold the passphrase that decrypts their data —
  /// the server never learns it, only the derived auth key, exactly as with
  /// [_login]. For a brand new account the supplied key and KDF parameters
  /// become the account's, which is what makes the passphrase step on first
  /// sign-in unskippable.
  Future<Response> _oauthComplete(Request request) async {
    final body = await _readJson(request);
    final flow = _oauthFlows.byTicket(body['ticket'] as String?);
    if (flow == null || !flow.ready) {
      return errorResponse(400, 'oauth_expired',
          'This sign-in attempt expired. Please try again.');
    }
    final authKey = _decodeB64(body['authKey'], minLen: 32, maxLen: 64);
    if (authKey == null) {
      return errorResponse(400, 'bad_auth_key', 'Invalid auth key.');
    }
    final identity = flow.identity!;
    final deviceLabel = body['deviceLabel'] as String?;
    final spec = OAuthProviderSpec.byId(flow.provider)!;

    return store.lock.synchronized(() async {
      final linkedId =
          store.userIdByOAuth[Store.oauthKey(flow.provider, identity.subject)];
      final existing = store.usersById[linkedId] ??
          store.usersById[store.userIdByEmail[identity.email]];

      if (existing != null) {
        if (_loginLocked(existing.email, _clientKey(request), existing)) {
          return errorResponse(429, 'rate_limited',
              'Too many failed sign-in attempts for this account. Try again later.');
        }
        final hash = await _hashAuthKey(
            authKey, Uint8List.fromList(base64Decode(existing.authSalt)));
        if (!constantTimeEquals(hash, base64Decode(existing.authHash))) {
          _noteLoginFailure(existing.email, _clientKey(request));
          flow.attempts++;
          if (flow.attempts >= OAuthFlow.maxAttempts) {
            _oauthFlows.remove(flow);
          }
          if (existing.passwordResetRequired) {
            return _passwordResetRequiredResponse();
          }
          if (flow.attempts >= OAuthFlow.maxAttempts) {
            return errorResponse(429, 'too_many_attempts',
                'Too many wrong passphrases. Start the sign-in again.');
          }
          return errorResponse(401, 'invalid_credentials',
              'That passphrase does not match this account.');
        }
        final ineligible = _loginEligibility(existing);
        if (ineligible != null &&
            (existing.accessRevoked ||
                existing.passwordResetRequired ||
                config.approvalMode != ApprovalMode.email)) {
          return ineligible;
        }
        store.linkOAuthIdentity(existing, flow.provider, identity.subject);
        // The provider vouched for this address and the passphrase proved
        // the account, so the email now counts as verified — what invites
        // and future provider sign-ins rely on.
        if (identity.email == existing.email &&
            existing.emailVerifiedAtMs == null &&
            !existing.isPending) {
          existing.emailVerifiedAtMs = DateTime.now().millisecondsSinceEpoch;
        }
        if (existing.isPending) {
          // Only email approval gets here. The provider vouched for the
          // address, which is exactly what the emailed code was there to
          // establish — so it counts as verified, but like the code it only
          // makes the account official: the operator still has to approve it.
          if (existing.emailVerifiedAtMs == null) {
            existing.emailVerifiedAtMs = DateTime.now().millisecondsSinceEpoch;
            existing.verificationTokenHash = null;
            existing.verificationExpiresAtMs = null;
            await store.logActivity(
                'account_verified',
                '${existing.email} verified via ${spec.displayName} '
                    '(awaiting approval)');
          }
          _oauthFlows.remove(flow);
          await store.saveUsers();
          return jsonResponse(200, {
            'status': 'pending_approval',
            'approval': config.approvalMode.name,
            'message': 'Your email is verified and your account is created. '
                'The server operator still has to approve it before you can '
                'sign in.',
          });
        }
        _oauthFlows.remove(flow);
        final token = await _createSession(existing, deviceLabel: deviceLabel);
        existing.lastLoginAtMs = DateTime.now().millisecondsSinceEpoch;
        await store.saveUsers();
        await store.logActivity(
            'login', '${existing.email} logged in with ${spec.displayName}');
        return jsonResponse(200, {
          'token': token.$1,
          'expiresAtMs': token.$2,
          'quotaBytes': existing.quotaBytes,
          'email': existing.email,
        });
      }

      // ---- New account ----------------------------------------------------
      if (!config.registrationEnabled) {
        return errorResponse(403, 'registration_closed',
            'This server does not accept new accounts.');
      }
      final kdfSalt = _decodeB64(body['kdfSalt'], minLen: 16, maxLen: 64);
      if (kdfSalt == null) {
        return errorResponse(400, 'bad_kdf_salt', 'Invalid KDF salt.');
      }
      final iterations = body['kdfIterations'];
      if (iterations is! int || iterations < 50000 || iterations > 5000000) {
        return errorResponse(
            400, 'bad_kdf_iterations', 'Invalid KDF iterations.');
      }
      final authSalt = randomBytes(16);
      // A new account still waits for the operator whenever this server holds
      // new accounts; the provider only proves the address is real, not that
      // this deployment wants the person behind it. Under email approval
      // that proof stands in for the emailed code.
      final pending = config.approvalMode.holdsNewAccounts;
      final now = DateTime.now().millisecondsSinceEpoch;
      final user = StoredUser(
        id: base64UrlEncode(randomBytes(12)).replaceAll('=', ''),
        email: identity.email,
        authHash: base64Encode(await _hashAuthKey(authKey, authSalt)),
        authSalt: base64Encode(authSalt),
        kdfSalt: base64Encode(kdfSalt),
        kdfIterations: iterations,
        quotaBytes: kPlanQuotaBytes[kDefaultPlanId]!,
        createdAtMs: now,
        status: pending ? 'pending' : 'active',
        emailVerifiedAtMs:
            config.approvalMode == ApprovalMode.email ? now : null,
      );
      store.usersById[user.id] = user;
      store.userIdByEmail[user.email] = user.id;
      store.linkOAuthIdentity(user, flow.provider, identity.subject);
      await store.saveUsers();

      if (pending) {
        // The account exists now, so this flow can never complete — a retry
        // on it would only fail the pending check.
        _oauthFlows.remove(flow);
        await store.logActivity(
            'account_registered',
            '${user.email} registered with ${spec.displayName} '
                '(awaiting approval)');
        return jsonResponse(201, {
          'status': 'pending_approval',
          'approval': config.approvalMode.name,
          'message': 'Account created with ${spec.displayName}. It has to be '
              'approved by the server operator before you can sign in.',
        });
      }
      _oauthFlows.remove(flow);
      await store.logActivity('account_registered',
          '${user.email} registered with ${spec.displayName}');
      final token = await _createSession(user, deviceLabel: deviceLabel);
      return jsonResponse(201, {
        'token': token.$1,
        'expiresAtMs': token.$2,
        'quotaBytes': user.quotaBytes,
        'email': user.email,
      });
    });
  }

  /// Opaque public identifier for a session, derived via HMAC with the server
  /// secret so [StoredSession.tokenHash] is never exposed over HTTP.
  String _publicSessionId(String tokenHash) =>
      c.Hmac(c.sha256, store.serverSecret)
          .convert(utf8.encode('public-session-id:$tokenHash'))
          .toString()
          .substring(0, 32);

  /// Lists this account's active (non-expired) sessions, newest first, with
  /// the caller's own session flagged via `isCurrent` so the UI can show
  /// "This device" and disable revoking it (use Sign out for that instead).
  Response _listSessions(Request request, StoredUser user) {
    final auth = request.headers['authorization']!;
    final currentTokenHash =
        c.sha256.convert(utf8.encode(auth.substring(7).trim())).toString();
    final now = DateTime.now().millisecondsSinceEpoch;
    final sessions = store.sessionsByTokenHash.values
        .where((s) => s.userId == user.id && s.expiresAtMs > now)
        .toList()
      ..sort((a, b) => b.createdAtMs.compareTo(a.createdAtMs));
    return jsonResponse(200, {
      'sessions': sessions
          .map((s) => {
                'id': _publicSessionId(s.tokenHash),
                'deviceLabel': s.deviceLabel,
                'createdAtMs': s.createdAtMs,
                'expiresAtMs': s.expiresAtMs,
                'isCurrent': s.tokenHash == currentTokenHash,
              })
          .toList(),
    });
  }

  /// Revokes one of the caller's own sessions by its opaque public id.
  /// Revoking the current session is rejected — use /auth/logout for that,
  /// which also clears the client's local token.
  Future<Response> _revokeSession(Request request, StoredUser user) async {
    final id = request.params['id']!;
    final auth = request.headers['authorization']!;
    final currentTokenHash =
        c.sha256.convert(utf8.encode(auth.substring(7).trim())).toString();
    if (constantTimeEquals(
        utf8.encode(id), utf8.encode(_publicSessionId(currentTokenHash)))) {
      return errorResponse(400, 'cannot_revoke_current',
          'Cannot revoke the session you are currently using — sign out instead.');
    }
    return store.lock.synchronized(() async {
      StoredSession? target;
      for (final s in store.sessionsByTokenHash.values) {
        if (s.userId == user.id &&
            constantTimeEquals(
                utf8.encode(id), utf8.encode(_publicSessionId(s.tokenHash)))) {
          target = s;
          break;
        }
      }
      if (target == null) {
        return errorResponse(404, 'not_found', 'Session not found.');
      }
      store.sessionsByTokenHash.remove(target.tokenHash);
      await store.saveSessions();
      return jsonResponse(200, {'ok': true});
    });
  }

  /// Confirms a pending account with the 6-digit code from
  /// [_sendVerificationEmail]. A POST the app itself calls, unlike the old
  /// link this replaced — nothing here is meant to be opened in a browser.
  Future<Response> _verifyCode(Request request) async {
    // In manual (or open) mode no codes are ever issued, so this endpoint
    // must be inert — it is the only path that could flip an account to
    // 'active' without the operator pressing Approve.
    if (config.approvalMode != ApprovalMode.email) {
      return errorResponse(
          403,
          'not_applicable',
          'This server approves accounts by hand from the admin dashboard — '
              'there is no code to enter.');
    }
    final body = await _readJson(request);
    final email = _normalizeEmail(body['email']);
    if (email == null) return errorResponse(400, 'bad_email', 'Invalid email.');
    final code = body['code'];
    if (code is! String || !RegExp(r'^\d{6}$').hasMatch(code)) {
      return errorResponse(
          400, 'bad_code', 'Enter the 6-digit code from your email.');
    }

    return store.lock.synchronized(() async {
      final userId = store.userIdByEmail[email];
      final user = userId == null ? null : store.usersById[userId];

      // Checked before anything else so the attempt budget is spent
      // uniformly whether or not the address has an account — otherwise the
      // limiter's behaviour would itself leak which emails are registered.
      if (!_codeAttemptLimiter.allow(email)) {
        // Burn the outstanding code too: the attempt window matches the
        // code's own TTL, so without this a caller could just wait out the
        // window and resume guessing the same secret.
        if (user != null && user.verificationTokenHash != null) {
          user.verificationTokenHash = null;
          user.verificationExpiresAtMs = null;
          await store.saveUsers();
        }
        return errorResponse(429, 'too_many_attempts',
            'Too many incorrect attempts. Request a new code.');
      }

      if (user == null ||
          !user.isPending ||
          user.emailVerifiedAtMs != null ||
          user.verificationTokenHash == null) {
        return errorResponse(
            400, 'bad_code', 'That code is invalid or has already been used.');
      }
      final codeHash = c.sha256.convert(utf8.encode(code)).toString();
      // Same answer as the no-account branch above, so a wrong guess cannot
      // tell an address with a pending code from one with no account.
      if (!constantTimeEquals(
          utf8.encode(user.verificationTokenHash!), utf8.encode(codeHash))) {
        return errorResponse(
            400, 'bad_code', 'That code is invalid or has already been used.');
      }
      final now = DateTime.now().millisecondsSinceEpoch;
      if ((user.verificationExpiresAtMs ?? 0) <= now) {
        user.verificationTokenHash = null;
        user.verificationExpiresAtMs = null;
        await store.saveUsers();
        return errorResponse(
            400, 'code_expired', 'That code has expired. Request a new one.');
      }
      // The code proves the address and makes the account official, but it
      // stays 'pending': only the operator's Approve lets it reach anything
      // past the account handshake.
      user.emailVerifiedAtMs = now;
      user.verificationTokenHash = null;
      user.verificationExpiresAtMs = null;
      await store.saveUsers();
      await store.logActivity('account_verified',
          '${user.email} verified their email (awaiting approval)');
      return jsonResponse(200, {
        'status': 'awaiting_approval',
        'message': 'Your email is verified and your account is created. The '
            'server operator still has to approve it before you can sign in.',
      });
    });
  }

  /// Re-sends the verification email. Responds identically whether or not
  /// the address is registered, so this cannot be used to enumerate accounts.
  Future<Response> _resendVerification(Request request) async {
    final body = await _readJson(request);
    final email = _normalizeEmail(body['email']);
    if (email == null) return errorResponse(400, 'bad_email', 'Invalid email.');

    if (config.approvalMode != ApprovalMode.email) {
      // No code exists to resend. Answered the same way for every address,
      // so this still says nothing about whether the account exists.
      return jsonResponse(200, {
        'status': 'pending_approval',
        'approval': config.approvalMode.name,
        'message': config.approvalMode == ApprovalMode.manual
            ? 'This server approves accounts by hand — there is no email to '
                'resend. The operator will approve it.'
            : 'This server does not require approval; just sign in.',
      });
    }

    // Order matters: the cheap per-email check first, then the two shared
    // budgets — so one address hammering this endpoint can't itself burn
    // through the IP/global budget other callers depend on.
    if (!_resendLimiter.allow(email) || !_allowVerificationSend(request)) {
      return errorResponse(429, 'rate_limited',
          'Too many verification requests. Try again later.');
    }

    const genericResponse = {
      'status': 'pending_verification',
      'message': 'If that email has an unverified account, we just sent a new '
          'verification code.',
    };

    return store.lock.synchronized(() async {
      final userId = store.userIdByEmail[email];
      final user = userId == null ? null : store.usersById[userId];
      if (user == null || !user.isPending || user.emailVerifiedAtMs != null) {
        return jsonResponse(200, genericResponse);
      }
      final verificationCode = await _issueVerificationCode(user);
      await store.saveUsers();
      await _sendVerificationEmail(user, verificationCode);
      return jsonResponse(200, genericResponse);
    });
  }

  /// Small HTML status page for flows the browser lands on directly (only
  /// the OAuth callback now — the old email-verification link used this too
  /// before it was replaced by the in-app code).
  Response _verifyPage(int status, String message) => Response(
        status,
        body: '<!doctype html><html><head><meta charset="utf-8">'
            '<title>luma sync server</title>'
            '<style>body{background:#161320;color:#e8e4f3;font-family:system-ui,'
            'sans-serif;display:flex;min-height:100vh;margin:0;align-items:center;'
            'justify-content:center}main{max-width:420px;padding:32px;text-align:'
            'center}h1{font-size:20px;margin:0 0 8px}p{color:#a49fb8;line-height:'
            '1.5;font-size:14px}</style></head><body><main>'
            '<h1>luma sync server</h1>'
            '<p>${_htmlEscape(message)}</p>'
            '</main></body></html>',
        headers: {'Content-Type': 'text/html; charset=utf-8'},
      );

  /// Safe for element text and for quoted attribute values alike — quotes are
  /// escaped too, because account emails may legally contain them and land in
  /// `value="…"` attributes on the dashboard.
  static String _htmlEscape(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&#39;');

  /// For text placed inside a single-quoted JS string that itself sits in an
  /// inline handler attribute (`onsubmit="return confirm('…')"`).
  ///
  /// [_htmlEscape] is not enough there: the browser decodes `&#39;` back to
  /// `'` before the handler runs, so an account registered as
  /// `a'+evil()+'@x.co` would break out of the string and run as the operator
  /// the moment they clicked Approve. Every character outside a plain
  /// allow-list becomes a `\uXXXX` escape instead, which neither the HTML
  /// parser nor the JS string can misread.
  static String _jsAttrString(String s) {
    final out = StringBuffer();
    for (final unit in s.codeUnits) {
      final safe = (unit >= 0x30 && unit <= 0x39) ||
          (unit >= 0x41 && unit <= 0x5a) ||
          (unit >= 0x61 && unit <= 0x7a) ||
          ' .,@_-:/?!()+'.codeUnits.contains(unit);
      if (safe) {
        out.writeCharCode(unit);
      } else {
        out.write('\\u${unit.toRadixString(16).padLeft(4, '0')}');
      }
    }
    return out.toString();
  }

  Future<Response> _logout(Request request, StoredUser user) async {
    final auth = request.headers['authorization']!;
    final tokenHash =
        c.sha256.convert(utf8.encode(auth.substring(7).trim())).toString();
    return store.lock.synchronized(() async {
      store.sessionsByTokenHash.remove(tokenHash);
      await store.saveSessions();
      return jsonResponse(200, {'ok': true});
    });
  }

  /// Rotates the account credentials. The client is expected to re-upload
  /// its blobs afterwards (they are encrypted under a key derived from the
  /// old password). All other sessions are revoked.
  Future<Response> _changePassword(Request request, StoredUser user) async {
    final body = await _readJson(request);
    final current = _decodeB64(body['currentAuthKey'], minLen: 32, maxLen: 64);
    final next = _decodeB64(body['newAuthKey'], minLen: 32, maxLen: 64);
    final newSalt = _decodeB64(body['newKdfSalt'], minLen: 16, maxLen: 64);
    final iterations = body['newKdfIterations'];
    if (current == null ||
        next == null ||
        newSalt == null ||
        iterations is! int ||
        iterations < 50000 ||
        iterations > 5000000) {
      return errorResponse(
          400, 'bad_request', 'Invalid change-password payload.');
    }
    final recovery = _readRecoveryPair(body);
    if (!recovery.valid) {
      return errorResponse(
          400, 'bad_request', 'Invalid recovery key payload.');
    }

    final currentHash = await _hashAuthKey(
        current, Uint8List.fromList(base64Decode(user.authSalt)));
    if (!constantTimeEquals(currentHash, base64Decode(user.authHash))) {
      return errorResponse(
          401, 'invalid_credentials', 'Current password is wrong.');
    }

    final auth = request.headers['authorization']!;
    final keepTokenHash =
        c.sha256.convert(utf8.encode(auth.substring(7).trim())).toString();

    return store.lock.synchronized(() async {
      final authSalt = randomBytes(16);
      user.authSalt = base64Encode(authSalt);
      user.authHash = base64Encode(await _hashAuthKey(next, authSalt));
      user.kdfSalt = base64Encode(newSalt);
      user.kdfIterations = iterations;
      // Choosing a new password is exactly what a forced reset was asking
      // for, so satisfy it here too rather than leaving the account flagged.
      user.passwordResetRequiredAtMs = null;
      _replaceRecovery(user, recovery);
      store.sessionsByTokenHash.removeWhere(
          (hash, s) => s.userId == user.id && hash != keepTokenHash);
      await store.saveUsers();
      await store.saveSessions();
      return jsonResponse(200, {'ok': true});
    });
  }

  /// Finishes an admin-forced password reset (see
  /// [StoredUser.passwordResetRequiredAtMs]). Same payload as
  /// [_changePassword] minus `currentAuthKey` — the caller's session token is
  /// the proof of identity, which is why the reset leaves sessions alone.
  ///
  /// Only accepted while a reset is actually outstanding, so this is never an
  /// alternative route around [_changePassword]'s current-password check.
  Future<Response> _resetPassword(Request request, StoredUser user) async {
    if (!user.passwordResetRequired) {
      return errorResponse(409, 'no_reset_pending',
          'There is no password reset outstanding on this account.');
    }
    final body = await _readJson(request);
    final next = _decodeB64(body['newAuthKey'], minLen: 32, maxLen: 64);
    final newSalt = _decodeB64(body['newKdfSalt'], minLen: 16, maxLen: 64);
    final iterations = body['newKdfIterations'];
    if (next == null ||
        newSalt == null ||
        iterations is! int ||
        iterations < 50000 ||
        iterations > 5000000) {
      return errorResponse(
          400, 'bad_request', 'Invalid password-reset payload.');
    }
    final recovery = _readRecoveryPair(body);
    if (!recovery.valid) {
      return errorResponse(
          400, 'bad_request', 'Invalid recovery key payload.');
    }

    final auth = request.headers['authorization']!;
    final keepTokenHash =
        c.sha256.convert(utf8.encode(auth.substring(7).trim())).toString();

    return store.lock.synchronized(() async {
      final authSalt = randomBytes(16);
      user.authSalt = base64Encode(authSalt);
      user.authHash = base64Encode(await _hashAuthKey(next, authSalt));
      user.kdfSalt = base64Encode(newSalt);
      user.kdfIterations = iterations;
      user.passwordResetRequiredAtMs = null;
      _replaceRecovery(user, recovery);
      store.sessionsByTokenHash.removeWhere(
          (hash, s) => s.userId == user.id && hash != keepTokenHash);
      await store.saveUsers();
      await store.saveSessions();
      await store.logActivity('password_reset_done',
          '${user.email} set a new password after an admin reset');
      return jsonResponse(200, {'ok': true});
    });
  }

  /// After a password change the encryption key is a new one, so whatever
  /// recovery envelope the account had now opens to a key nothing is sealed
  /// with. A client that knows the recovery key sends the pair re-sealed
  /// for the new key; without that, the stale pair is dropped so a later
  /// reset cannot "keep" data its recovery key no longer opens.
  static void _replaceRecovery(StoredUser user,
      ({bool present, bool valid, String? envelope, String? box}) recovery) {
    user.recoveryEnvelope = recovery.present ? recovery.envelope : null;
    user.recoveryKeyBox = recovery.present ? recovery.box : null;
  }

  /// Sets or removes the account's recovery key: `recoveryEnvelope` plus
  /// `recoveryKeyBox`, or both null to remove it. Both are sealed on the
  /// client, so the server only ever stores what it cannot open.
  Future<Response> _setRecovery(Request request, StoredUser user) async {
    final body = await _readJson(request);
    final recovery = _readRecoveryPair(body);
    if (!recovery.valid) {
      return errorResponse(
          400, 'bad_request', 'Invalid recovery key payload.');
    }
    return store.lock.synchronized(() async {
      _replaceRecovery(user, recovery);
      await store.saveUsers();
      await store.logActivity(
          recovery.present ? 'recovery_key_set' : 'recovery_key_removed',
          recovery.present
              ? '${user.email} set up a recovery key'
              : '${user.email} removed their recovery key');
      return jsonResponse(200, {'ok': true});
    });
  }

  /// Checks a forgotten-password code without spending it. Returns the user
  /// on success, or the error response to send. Caller holds [store.lock].
  ///
  /// Wrong guesses count per (address, requester) in
  /// [_resetCodeAttemptLimiter], which refuses that requester but leaves the
  /// code alone — otherwise anyone who knows an email could destroy every
  /// code its owner asks for with five bad guesses. Only the far higher
  /// per-address [_resetCodeEmailLimiter], a backstop against guessing
  /// spread across many addresses, burns the code.
  Future<(StoredUser?, Response?)> _checkResetCode(
      String email, Object? code, String clientKey) async {
    if (code is! String || !RegExp(r'^\d{6}$').hasMatch(code)) {
      return (
        null,
        errorResponse(
            400, 'bad_code', 'Enter the 6-digit code from your email.'),
      );
    }
    final userId = store.userIdByEmail[email];
    final user = userId == null ? null : store.usersById[userId];

    final knownDevice = user != null && user.recentIps.contains(clientKey);
    if (_resetCodeAttemptLimiter.isLimited('$email|$clientKey') ||
        (!knownDevice && _resetCodeDailyLimiter.isLimited(email))) {
      return (
        null,
        errorResponse(429, 'too_many_attempts',
            'Too many incorrect attempts. Try again later.'),
      );
    }
    void countWrong() {
      _resetCodeAttemptLimiter.allow('$email|$clientKey');
      _resetCodeDailyLimiter.allow(email);
    }
    if (!_resetCodeEmailLimiter.allow(email)) {
      if (user != null && user.passwordResetCodeHash != null) {
        user.passwordResetCodeHash = null;
        user.passwordResetCodeExpiresAtMs = null;
        await store.saveUsers();
      }
      return (
        null,
        errorResponse(429, 'too_many_attempts',
            'Too many incorrect attempts. Request a new code.'),
      );
    }

    if (user == null ||
        user.passwordResetCodeHash == null ||
        user.accessRevoked) {
      // Counted like a wrong code, so being locked out says nothing about
      // whether the address has an account.
      countWrong();
      return (
        null,
        errorResponse(
            400, 'bad_code', 'That code is invalid or has already been used.'),
      );
    }
    final codeHash = c.sha256.convert(utf8.encode(code)).toString();
    // Same answer as the no-account branch above: [_forgotPassword] replies
    // identically for every address, and a wrong guess here must not undo
    // that by telling an account with a pending code from no account.
    if (!constantTimeEquals(utf8.encode(user.passwordResetCodeHash!),
        utf8.encode(codeHash))) {
      countWrong();
      return (
        null,
        errorResponse(
            400, 'bad_code', 'That code is invalid or has already been used.'),
      );
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    if ((user.passwordResetCodeExpiresAtMs ?? 0) <= now) {
      user.passwordResetCodeHash = null;
      user.passwordResetCodeExpiresAtMs = null;
      await store.saveUsers();
      return (
        null,
        errorResponse(
            400, 'code_expired', 'That code has expired. Request a new one.'),
      );
    }
    return (user, null);
  }

  /// Hands the recovery envelope to someone holding a valid reset code, so
  /// their device can check the recovery key they typed *before* the reset
  /// commits to keeping data. Does not spend the code. The envelope is
  /// sealed under a random 160-bit key, so handing it out reveals nothing.
  Future<Response> _recoveryEnvelope(Request request) async {
    final body = await _readJson(request);
    final email = _normalizeEmail(body['email']);
    if (email == null) return errorResponse(400, 'bad_email', 'Invalid email.');
    return store.lock.synchronized(() async {
      final (user, error) =
          await _checkResetCode(email, body['code'], _clientKey(request));
      if (error != null) return error;
      // A right code already wins everything this limiter guards, and the
      // reset itself still has to pass it.
      _resetCodeEmailLimiter.forget(email);
      if (!user!.hasRecoveryKey) {
        return errorResponse(404, 'no_recovery_key',
            'This account has no recovery key set up.');
      }
      return jsonResponse(200, {'recoveryEnvelope': user.recoveryEnvelope});
    });
  }

  /// Emails a 6-digit code (valid for [kPasswordResetCodeTtl]) that
  /// [_resetPasswordWithCode] accepts in place of the forgotten password.
  /// Answers identically whether or not the address has an account, so it
  /// cannot be used to enumerate accounts. Asking again replaces the code.
  Future<Response> _forgotPassword(Request request) async {
    final body = await _readJson(request);
    final email = _normalizeEmail(body['email']);
    if (email == null) return errorResponse(400, 'bad_email', 'Invalid email.');

    // Same layering as [_resendVerification]: per-email first, then the
    // shared per-IP and global Resend budgets.
    if (!_resendLimiter.allow('reset:$email') ||
        !_allowVerificationSend(request)) {
      return errorResponse(429, 'rate_limited',
          'Too many reset requests. Try again later.');
    }

    const genericResponse = {
      'status': 'reset_code_sent',
      'message': 'If that email has a luma account, we just sent it a '
          '6-digit reset code.',
    };

    return store.lock.synchronized(() async {
      final userId = store.userIdByEmail[email];
      final user = userId == null ? null : store.usersById[userId];
      // A pending account has nothing to reset into, and a revoked one must
      // not be able to talk its way back in through its inbox.
      if (user == null || user.isPending || user.accessRevoked) {
        return jsonResponse(200, genericResponse);
      }
      final code = randomDigits(6);
      user.passwordResetCodeHash =
          c.sha256.convert(utf8.encode(code)).toString();
      user.passwordResetCodeExpiresAtMs =
          DateTime.now().millisecondsSinceEpoch +
              kPasswordResetCodeTtl.inMilliseconds;
      await store.saveUsers();
      await store.logActivity(
          'password_reset_requested', '$email asked for a password reset code');
      try {
        await mailer.sendPasswordResetCode(
            toEmail: user.email, code: code, validFor: kPasswordResetCodeTtl);
      } catch (e) {
        stderr.writeln(
            '[luma] could not send password reset email to ${user.email}: $e');
      }
      return jsonResponse(200, genericResponse);
    });
  }

  /// Sets a new password for someone who proved they own the address with
  /// the code from [_forgotPassword]. Same key payload as [_resetPassword]
  /// plus `email`, `code` and an optional `keepData`.
  ///
  /// Sync is zero-knowledge, and unlike [_resetPassword] there is no signed-in
  /// device vouching for the reset. Every session is revoked either way. What
  /// happens to the synced snapshots depends on the recovery key:
  ///
  /// * `keepData: true`, sent only by a device that opened the recovery
  ///   envelope (see [_recoveryEnvelope]) with the user's recovery key: the
  ///   snapshots stay. That device now holds the old encryption key and
  ///   re-seals them under the new one once it signs in, then stores a fresh
  ///   envelope. Until then the old envelope is kept, since it still opens
  ///   to the key the data is sealed with.
  /// * otherwise the snapshots would be unreadable under the new password, so
  ///   they are deleted along with the now-useless recovery envelope; each
  ///   device re-uploads its local copy once it signs in again.
  Future<Response> _resetPasswordWithCode(Request request) async {
    final body = await _readJson(request);
    final email = _normalizeEmail(body['email']);
    if (email == null) return errorResponse(400, 'bad_email', 'Invalid email.');
    final code = body['code'];
    if (code is! String || !RegExp(r'^\d{6}$').hasMatch(code)) {
      return errorResponse(
          400, 'bad_code', 'Enter the 6-digit code from your email.');
    }
    final next = _decodeB64(body['newAuthKey'], minLen: 32, maxLen: 64);
    final newSalt = _decodeB64(body['newKdfSalt'], minLen: 16, maxLen: 64);
    final iterations = body['newKdfIterations'];
    final keepData = body['keepData'] ?? false;
    if (next == null ||
        newSalt == null ||
        iterations is! int ||
        iterations < 50000 ||
        iterations > 5000000 ||
        keepData is! bool) {
      return errorResponse(
          400, 'bad_request', 'Invalid password-reset payload.');
    }

    return store.lock.synchronized(() async {
      final (checked, error) =
          await _checkResetCode(email, code, _clientKey(request));
      if (error != null) return error;
      final user = checked!;
      if (keepData && !user.hasRecoveryKey) {
        return errorResponse(409, 'no_recovery_key',
            'This account has no recovery key set up, so its synced data '
                'cannot be kept.');
      }

      final authSalt = randomBytes(16);
      user.authSalt = base64Encode(authSalt);
      user.authHash = base64Encode(await _hashAuthKey(next, authSalt));
      user.kdfSalt = base64Encode(newSalt);
      user.kdfIterations = iterations;
      user.passwordResetCodeHash = null;
      user.passwordResetCodeExpiresAtMs = null;
      user.passwordResetRequiredAtMs = null;
      store.sessionsByTokenHash.removeWhere((_, s) => s.userId == user.id);
      if (!keepData) {
        user.recoveryEnvelope = null;
        user.recoveryKeyBox = null;
        store.collectionsByUser.remove(user.id);
        await store.deleteUserData(user.id);
      }
      await store.saveUsers();
      await store.saveSessions();
      if (!keepData) await store.saveCollections();
      _loginEmailFailLimiter.forget(email);
      _resetCodeEmailLimiter.forget(email);
      _resetCodeDailyLimiter.forget(email);
      await store.logActivity(
          'password_reset_done',
          keepData
              ? '$email reset their password with an emailed code and '
                  'their recovery key'
              : '$email reset their password with an emailed code');
      return jsonResponse(200, {
        'ok': true,
        'keptData': keepData,
        'message': 'Your password was reset. Sign in with your new password.',
      });
    });
  }

  Future<Response> _deleteAccount(Request request, StoredUser user) async {
    final body = await _readJson(request);
    final authKey = _decodeB64(body['authKey'], minLen: 32, maxLen: 64);
    if (authKey == null) {
      return errorResponse(
          400, 'bad_request', 'Auth key required to delete account.');
    }
    final hash = await _hashAuthKey(
        authKey, Uint8List.fromList(base64Decode(user.authSalt)));
    if (!constantTimeEquals(hash, base64Decode(user.authHash))) {
      return errorResponse(401, 'invalid_credentials', 'Wrong password.');
    }
    return store.lock.synchronized(() async {
      await _tearDownAccount(user);
      await store.logActivity(
          'account_deleted', 'An account was deleted by its owner');
      return jsonResponse(200, {'ok': true});
    });
  }

  /// Removes [user] and everything the server holds for it: identity, OAuth
  /// links, sessions, collection metadata and blobs on disk, family, chat,
  /// public recipes and reviews, co-op rooms, AI usage and traffic history,
  /// and the email wherever the server's own history mentions it. Caller
  /// holds [Store.lock] and logs whatever activity line fits the reason —
  /// without the email, which this has just scrubbed.
  ///
  /// Shared by the self-service delete ([_deleteAccount]) and by the operator
  /// accepting a deletion request from the Inbox
  /// ([_adminDecideDeletionRequest]) so the two can never drift apart.
  Future<void> _tearDownAccount(StoredUser user) async {
    store.usersById.remove(user.id);
    store.userIdByEmail.remove(user.email.toLowerCase());
    store.unlinkAllOAuthIdentities(user);
    store.sessionsByTokenHash.removeWhere((_, s) => s.userId == user.id);
    store.collectionsByUser.remove(user.id);
    store.userTraffic.remove(user.id);
    await store.deleteUserData(user.id);
    await store.userTraffic.flush();
    await cs2OfflineStore?.deleteForUser(user.id);
    await (await _assistantRoutines).deleteUser(user.id);
    await familyStore.deleteUser(user.id, user.email);
    await chatStore.deleteUser(user.id, user.email);
    await recipeStore.deleteUser(user.id);
    await teamBoard.forgetUser(user.id);
    await teamLibrary.forgetUser(user.id);
    await benchmarkVotes.forgetUser(user.id);
    await benchmarkReports.forgetUser(user.id);
    await subwayStore.deleteUser(user.id);
    await aiUsage.deleteUser(user.id);
    await classroomCountries.reset(user.id);
    await lumina.deleteUser(user.id);
    await minecraftCosmetics.deleteUser(user.id);
    minecraftEmotes.deleteUser(user.id);
    await store.forgetUser(user.id, user.email);
    await store.saveUsers();
    await store.saveSessions();
    await store.saveCollections();
  }

  // ---- Handlers: account-data deletion requests ---------------------------

  /// The shape the app reads: the account's most recent deletion request, or
  /// `{'request': null}` when it has never filed one.
  Map<String, dynamic> _deletionRequestJson(DeletionRequest r) => {
        'id': r.id,
        'reason': r.reason,
        'status': r.status,
        'createdAtMs': r.createdAtMs,
        'decidedAtMs': r.decidedAtMs,
        'adminNote': r.adminNote,
      };

  /// Files a request to have every trace of this account deleted from the
  /// server. Deliberately does *not* delete anything — it lands in the admin
  /// dashboard's Inbox, where the operator accepts or declines it. The reason
  /// is optional: nobody has to justify asking for their data to be erased.
  Future<Response> _requestAccountDeletion(
      Request request, StoredUser user) async {
    final body = await _readJson(request);
    final reason = (body['reason'] as String? ?? '').trim();
    if (reason.length > 2000) {
      return errorResponse(
          400, 'reason_too_long', 'Keep the reason under 2000 characters.');
    }
    return store.lock.synchronized(() async {
      final existing = store.pendingDeletionRequestFor(user.id);
      if (existing != null) {
        return errorResponse(409, 'already_pending',
            'You already have a deletion request waiting for a decision.');
      }
      final id = base64Url.encode(randomBytes(12));
      store.deletionRequestsById[id] = DeletionRequest(
        id: id,
        userId: user.id,
        email: user.email,
        reason: reason,
        createdAtMs: DateTime.now().millisecondsSinceEpoch,
      );
      await store.saveDeletionRequests();
      await store.logActivity('deletion_requested',
          '${user.email} asked for all their account data to be deleted');
      return jsonResponse(200, {
        'request': _deletionRequestJson(store.deletionRequestsById[id]!),
      });
    });
  }

  /// Withdraws the account's own still-undecided request.
  Future<Response> _cancelAccountDeletionRequest(
      Request request, StoredUser user) async {
    return store.lock.synchronized(() async {
      final pending = store.pendingDeletionRequestFor(user.id);
      if (pending == null) {
        return errorResponse(404, 'not_found',
            'You have no deletion request waiting for a decision.');
      }
      store.deletionRequestsById.remove(pending.id);
      await store.saveDeletionRequests();
      await store.logActivity('deletion_cancelled',
          '${user.email} withdrew their data-deletion request');
      return jsonResponse(200, {'request': null});
    });
  }

  // ---- Handlers: AI ---------------------------------------------------------

  /// Whether the operator has configured a shared Mistral key
  /// (LUMA_MISTRAL_API_KEY) — status only, never the key itself. Lets the
  /// app show "a key is available" in Settings without exposing the secret;
  /// the actual key is only ever used server-side, by [_mistralChatProxy].
  Response _mistralKeyStatus(Request request, StoredUser user) =>
      jsonResponse(200, {'configured': config.mistralKeyConfigured});

  /// Which shared AI keys the operator has configured, plus this user's
  /// usage — expressed only as percentages / message counts, never raw
  /// token numbers (the budgets are a server-side implementation detail).
  bool _assistantRouteSupportsImages(AiModeRoute? route) {
    if (route == null) return false;
    final catalog = aiCatalog.routingModelById(route.model) ??
        aiCatalog.routingModelById('${route.upstream.name}/${route.model}');
    if (catalog != null && catalog.inputModalities.isNotEmpty) {
      return catalog.inputModalities.contains('image');
    }
    return (route.upstream == AiUpstream.google &&
            route.model.startsWith('gemini-')) ||
        (route.upstream == AiUpstream.openrouter &&
            route.model.startsWith('google/gemini-'));
  }

  bool _pictureRouteSupportsImages(AiModeRoute? route) {
    if (route == null) return false;
    route = canonicalAiImageRoute(route, config.configuredAiUpstreams);
    return aiImageSupportsInput(route,
        inputModalities: aiImageInputModalities(aiCatalog, route));
  }

  bool _selectorSupportsImages(String selector, AiModeRoute? main,
      {bool picture = false}) {
    final supports = picture
        ? _pictureRouteSupportsImages
        : _assistantRouteSupportsImages;
    return supports(main) ||
        supports(aiPreferred.resolve(selector, config.configuredAiUpstreams));
  }

  Response _aiStatus(Request request, StoredUser user) {
    int pct(int used, int limit) =>
        ((used * 100) / limit).clamp(0, 100).round();
    // One allowance for every mode. Shipped apps read a block per mode, so
    // each mode carries the same shared numbers.
    final budget = aiTokenBudget(user.planId);
    final fiveHourUsed =
        aiUsage.unitsUsed(user.id, const Duration(hours: 5));
    final weeklyUsed = aiUsage.unitsUsed(user.id, const Duration(days: 7));
    final shared = <String, int>{
      'fiveHourUsed': fiveHourUsed,
      'fiveHourLimit': budget.fiveHour,
      'fiveHourPct': pct(fiveHourUsed, budget.fiveHour),
      'weeklyUsed': weeklyUsed,
      'weeklyLimit': budget.weekly,
      'weeklyPct': pct(weeklyUsed, budget.weekly),
      if (aiUsage.windowClearsAt(user.id, const Duration(hours: 5))
          case final at?)
        'fiveHourResetsAt': at.millisecondsSinceEpoch,
      if (aiUsage.windowClearsAt(user.id, const Duration(days: 7))
          case final at?)
        'weeklyResetsAt': at.millisecondsSinceEpoch,
    };
    final modes = {
      for (final mode in kAiModeNames.keys)
        if (mode != 'smartest' || user.planId == 'nova') mode: shared,
    };
    return jsonResponse(200, {
      'mistralConfigured': config.mistralKeyConfigured,
      // Named for Google because shipped apps read it to show the Luma AI
      // modes; either upstream can serve them now.
      'googleConfigured': config.configuredAiUpstreams.isNotEmpty,
      'modeVersions': aiModeRoutes.versions,
      'promoModels': _promoStatusJson(user),
      'imageInputModes': {
        for (final mode in modes.keys) mode: _selectorSupportsImages(mode,
          aiModeRoutes.resolve(mode, config.configuredAiUpstreams)),
      },
      'usage': {
        'fiveHourPct': shared['fiveHourPct'],
        'weeklyPct': shared['weeklyPct'],
        'modes': modes,
        'modeWeights': {
          for (final mode in modes.keys) mode: aiModeWeightTenths(mode) / 10,
        },
        'effortWeights': assistantEffortWeights,
        'supportUsed': aiUsage.supportMessagesUsed(user.id),
        'supportLimit': kSupportMessagesPerDay,
        'webSearchUsed': aiUsage.webSearchesUsed(user.id),
        'webSearchLimit': webSearchWeeklyLimitForPlan(user.planId),
        'aiCheckUsed': aiUsage.aiChecksUsed(user.id),
        'aiCheckLimit': aiCheckerWeeklyChecksForPlan(user.planId),
        'aiCheckExchangePct': aiCheckerExchangePercentForPlan(user.planId),
      },
      'credits': {
        'balance': aiUsage.creditBalance(user.id),
        'packs': [
          for (final pack in kAiCreditPacks)
            {
              'id': pack.id,
              'tokens': pack.tokens,
              'priceCents': pack.priceCents,
            },
        ],
      },
      'transcribe': {'enabled': transcribeConfig.config.enabled},
      'picture': {
        'imageInput': _selectorSupportsImages(kAiImageSelector,
            aiImageConfig.resolve(config.configuredAiUpstreams), picture: true),
        'proImageInput': _selectorSupportsImages(kAiImageProSelector,
            aiImageConfig.resolve(config.configuredAiUpstreams, kAiImageProSelector),
            picture: true),
        'configured':
            aiImageConfig.resolve(config.configuredAiUpstreams) != null,
        'weeklyPct': aiImageWeeklyPercentForPlan(user.planId),
        'proConfigured': aiImageConfig.resolve(
                config.configuredAiUpstreams, kAiImageProSelector) !=
            null,
        'proWeeklyPct': aiImageWeeklyPercentForPlan(user.planId,
            selector: kAiImageProSelector),
      },
    });
  }

  /// Which upstream and model each "Luma AI" mode runs on, as picked in the
  /// admin dashboard's Assistant tab. Clients only ever send the mode name,
  /// so models can change without an app release.
  late final AiModeRoutingStore aiModeRoutes =
      AiModeRoutingStore(config.dataDir);

  /// Per-mode price baseline and the auto-disable switch (see
  /// [AiPriceGuardStore]).
  late final AiPriceGuardStore aiPriceGuard =
      AiPriceGuardStore(config.dataDir);

  /// Which models are free on the keys that don't say so themselves, read
  /// from the providers' pages once a day (see [FreeModelStore.start]).
  late final FreeModelStore freeModels = FreeModelStore(config.dataDir);

  late final BenchmarkRepoSync benchmarkRepoSync =
      BenchmarkRepoSync(aiBenchmarks, benchmarkGithub, config.dataDir);
  Timer? _benchmarkRepoTimer;
  static const _benchmarkRepoSyncEvery = Duration(minutes: 5);

  /// Pulls scenes changed in the benchmarks repository at startup (so
  /// "Update & restart server" brings them in) and every few minutes after.
  void startBenchmarkRepoSync() {
    _benchmarkRepoTimer?.cancel();
    if (!benchmarkGithub.enabled) return;
    unawaited(pullBenchmarkRepo());
    _benchmarkRepoTimer = Timer.periodic(
        _benchmarkRepoSyncEvery, (_) => unawaited(pullBenchmarkRepo()));
  }

  void stopBenchmarkRepoSync() => _benchmarkRepoTimer?.cancel();

  /// One pull; every scene it replaced gets a fresh banner. [fresh] waits
  /// out a pull already running so this one sees the latest commit.
  Future<BenchmarkRepoPull> pullBenchmarkRepo({bool fresh = false}) async {
    final result = await (fresh
        ? benchmarkRepoSync.pullFresh()
        : benchmarkRepoSync.pull());
    if (result.error != null) {
      stderr.writeln('[luma] benchmark repo pull failed: ${result.error}');
    }
    if (result.pulled.isNotEmpty) {
      stdout.writeln('[luma] benchmark repo: pulled '
          '${result.pulled.length} scene(s): ${result.pulled.join(', ')}');
      try {
        await previewRenders.enqueue(result.pulled);
      } catch (e) {
        stderr.writeln('[luma] banner render after repo pull failed: $e');
      }
    }
    return result;
  }

  Timer? _aiPriceTimer;
  static const _aiPriceWatchEvery = Duration(minutes: 5);

  /// Re-reads OpenRouter's prices every few minutes and re-checks every mode
  /// against its accepted price, so a rise switches a model off without
  /// anyone opening the dashboard.
  void startAiPriceWatch() {
    _aiPriceTimer?.cancel();
    Future<void> tick() async {
      try {
        await _refreshAiPrices();
      } catch (e) {
        stderr.writeln('[luma] ai price watch failed: $e');
      }
    }

    unawaited(tick());
    _aiPriceTimer = Timer.periodic(_aiPriceWatchEvery, (_) => tick());
  }

  void stopAiPriceWatch() => _aiPriceTimer?.cancel();

  Future<void> _refreshAiPrices() async {
    if (aiCatalog.status.running) return;
    final fetcher = AiCatalogFetcher();
    try {
      final fetched = await fetcher.fetchOpenRouter();
      if (fetched.result.ok && fetched.routingModels.isNotEmpty) {
        await aiCatalog.updatePrices(fetched.routingModels);
      }
      await aiCatalog
          .updateImageInputs(await fetcher.fetchOpenRouterImageInputs());
    } finally {
      fetcher.close();
    }
    for (final mode in kAiGuardedSelectors) {
      await _evaluateAiPrice(mode, fetch: true);
    }
  }

  /// Each selector's "if possible" model, tried before its main one (see
  /// [AiPreferredStore]).
  late final AiPreferredStore aiPreferred = AiPreferredStore(config.dataDir);

  /// Limited-time models handed out from the Messages tab (see [PromoModel]).
  late final PromoModelStore promoModels = PromoModelStore(config.dataDir);

  /// Lumina, the coin the wardrobe's cosmetics cost, and who bought what.
  late final LuminaStore lumina = LuminaStore(config.dataDir);

  /// What players of the Luma Client wear, for each other to see.
  late final MinecraftCosmetics minecraftCosmetics = MinecraftCosmetics(
      config.dataDir,
      secret: store.serverSecret,
      joined: minecraftJoined);

  /// Their emotes, passed on as they happen.
  late final MinecraftEmotes minecraftEmotes = MinecraftEmotes(
    mayConnect: (userId) => switch (store.usersById[userId]) {
      null => false,
      final user => !user.accessRevoked && !user.isPending,
    },
    mayPlay: (userId, emoteId) => lumina.owns(userId, emoteId),
  );

  /// Each one has luma ask Mojang something.
  final RateLimiter _cosmeticsProveLimiter =
      RateLimiter(maxRequests: 20, window: const Duration(minutes: 10));

  /// The route a guarded key is served by right now: a selector's main
  /// model, or its "if possible" model when one is set and has a key.
  AiModeRoute? _guardedRoute(String mode) {
    if (isAiPreferredKey(mode)) {
      return aiPreferred.resolve(
          aiSelectorOf(mode), config.configuredAiUpstreams);
    }
    return switch (mode) {
      'detector' => _aiDetectorRoute(),
      'bookreview' => _aiBookReviewRoute(),
      'classroom' => _aiClassroomRoute(),
      kAiImageSelector || kAiImageProSelector =>
        aiImageConfig.resolve(config.configuredAiUpstreams, mode),
      _ => aiModeRoutes.resolve(mode, config.configuredAiUpstreams),
    };
  }

  String _guardedLabel(String mode) {
    final label = switch (aiSelectorOf(mode)) {
      'detector' => 'AI Detector',
      'bookreview' => 'Book reviewer',
      'classroom' => 'Classroom tutor',
      kAiImageSelector => 'Picture model',
      kAiImageProSelector => 'Pro picture model',
      final selector => aiModeRoutes.displayName(selector),
    };
    return isAiPreferredKey(mode) ? '$label (if possible)' : label;
  }

  /// The models a [selector] request tries, in order: its "if possible"
  /// model unless that is unset, keyless or paused by its price guard, then
  /// [main] unless that is paused. Empty when every model is paused.
  Future<List<AiRouteCandidate>> _aiCandidates(
      String selector, AiModeRoute? main) async {
    final preferred =
        aiPreferred.resolve(selector, config.configuredAiUpstreams);
    return aiRouteCandidates(
      selector,
      preferred: preferred,
      preferredPaused: preferred != null &&
          await _evaluateAiPrice(aiPreferredKey(selector), route: preferred),
      main: main,
      mainPaused:
          main != null && await _evaluateAiPrice(selector, route: main),
    );
  }

  /// Adds `provider.max_price` to an OpenRouter request body for [mode], so
  /// OpenRouter itself refuses every provider above the accepted price.
  /// Returns the cap it applied, or null when there is none.
  AiPrice? _applyAiMaxPrice(
      String mode, AiModeRoute route, Map<String, dynamic> upstreamBody) {
    if (route.upstream != AiUpstream.openrouter) return null;
    final maxPrice = aiPriceGuard.maxPrice(mode, route);
    if (maxPrice == null) return null;
    upstreamBody['provider'] = {
      'max_price': {
        if (maxPrice.input != null) 'prompt': maxPrice.input! * 1.000001,
        if (maxPrice.output != null) 'completion': maxPrice.output! * 1.000001,
      },
    };
    return maxPrice;
  }

  final Map<String, ({int atMs, List<AiEndpointPrice> endpoints})>
      _aiEndpointCache = {};

  /// OpenRouter's per-provider prices for [modelId], cached for one watch
  /// interval. With [fetch] false only the cache is used, so a chat request
  /// never waits on OpenRouter's catalogue.
  Future<List<AiEndpointPrice>?> _openRouterEndpoints(String modelId,
      {bool fetch = false, bool force = false}) async {
    final cached = _aiEndpointCache[modelId];
    final fresh = cached != null &&
        DateTime.now().millisecondsSinceEpoch - cached.atMs <
            _aiPriceWatchEvery.inMilliseconds;
    if (!force && (fresh || !fetch)) return cached?.endpoints;
    final fetcher = AiCatalogFetcher();
    try {
      final endpoints = await fetcher.fetchOpenRouterEndpoints(modelId);
      if (endpoints.isEmpty) return cached?.endpoints;
      _aiEndpointCache[modelId] = (
        atMs: DateTime.now().millisecondsSinceEpoch,
        endpoints: endpoints,
      );
      return endpoints;
    } catch (e) {
      stderr.writeln('[luma] could not read $modelId endpoints: $e');
      return cached?.endpoints;
    } finally {
      fetcher.close();
    }
  }

  /// Checks [mode]'s route against its accepted price; true when the mode is
  /// switched off because the price rose. OpenRouter routes are priced by
  /// their provider endpoints, since that is where discounts live; the rest
  /// by their catalogue list price.
  Future<bool> _evaluateAiPrice(String mode,
      {AiModeRoute? route, bool fetch = false, bool force = false}) async {
    route ??= _guardedRoute(mode);
    if (route == null) return false;
    if (route.upstream == AiUpstream.openrouter) {
      final endpoints = await _openRouterEndpoints(route.model,
          fetch: fetch, force: force);
      if (endpoints != null) {
        return aiPriceGuard.evaluateEndpoints(mode, route, endpoints);
      }
      if (aiPriceGuard.entry(mode).source == 'endpoints') {
        return aiPriceGuard.isDisabled(mode);
      }
    }
    return aiPriceGuard.evaluate(mode, route, priceFor(aiCatalog, route));
  }

  /// Notes which OpenRouter provider served a chat turn and what it charges.
  /// Adds one call on the operator's keys to the admin dashboard's per-user
  /// AI log: which feature, provider and model, and the tokens it cost.
  Future<void> _logAiCall(StoredUser user, String feature, AiModeRoute route,
          String responseBody) =>
      aiUsage.recordCall(user.id,
          feature: feature,
          upstream: route.upstream.label,
          model: route.model,
          includeInUsage: Zone.current[#trackBackendAiUsage] == true,
          usage: AiCallUsage.parse(responseBody));

  Future<void> _recordAiPaid(
      String mode, AiModeRoute route, String responseBody) async {
    if (route.upstream != AiUpstream.openrouter) return;
    String? provider;
    try {
      final decoded = jsonDecode(responseBody);
      if (decoded is Map && decoded['provider'] is String) {
        provider = decoded['provider'] as String;
      }
    } catch (_) {}
    if (provider == null) return;
    // One provider can list several endpoints (tiers) at different prices;
    // always matching its cheapest keeps the charged price comparable
    // from one request to the next.
    AiEndpointPrice? served(List<AiEndpointPrice>? list) => cheapestEndpoint([
          for (final e in list ?? const <AiEndpointPrice>[])
            if (e.provider == provider) e,
        ]);

    final endpoint = served(await _openRouterEndpoints(route.model)) ??
        served(await _openRouterEndpoints(route.model, force: true));
    if (endpoint == null) return;
    await aiPriceGuard.recordPaid(
        mode, route, provider, AiPrice.ofEndpoint(endpoint));
  }

  /// Live prices and guard state for the Assistant tab, one object per mode.
  Future<Response> _adminAiPrices(Request request) async {
    final out = <String, dynamic>{};
    for (final mode in kAiGuardedSelectors) {
      final route = _guardedRoute(mode);
      if (route == null) continue;
      final disabled =
          await _evaluateAiPrice(mode, route: route, fetch: true);
      final entry = aiPriceGuard.entry(mode);
      final price = entry.source == 'endpoints'
          ? entry.paid ?? entry.latest
          : priceFor(aiCatalog, route);
      out[mode] = {
        'model': route.model,
        'upstream': route.upstream.label,
        'upstreamId': route.upstream.name,
        'defaultModels': switch (mode) {
          _ when isAiPreferredKey(mode) => const <String, String>{},
          kAiImageSelector || kAiImageProSelector => {
              for (final e in aiImageDefaultModels(mode).entries)
                e.key.name: e.value,
            },
          'detector' || 'bookreview' || 'classroom' => {
              for (final upstream in AiUpstream.modeUpstreams)
                upstream.name: aiModeRoutes
                    .resolve('smarter', config.configuredAiUpstreams)
                    ?.model,
            },
          _ => {
              for (final upstream in kDefaultAiModeModels.entries)
                upstream.key.name: upstream.value[mode],
            },
        },
        'price': price?.toJson(),
        'baseline': entry.baseline?.toJson(),
        'autoDisable': entry.autoDisable,
        'disabled': disabled,
        'disabledAtMs': entry.disabledAtMs,
        'source': entry.source,
        'paidProvider': entry.paid == null ? null : entry.paidProvider,
        'cheapest': entry.source == 'endpoints' ? entry.latest?.toJson() : null,
        'cheapestProvider': entry.cheapestProvider,
      };
    }
    return jsonResponse(200, {
      'modes': out,
      'refreshedAtMs': aiCatalog.routingRefreshedAtMs,
    });
  }

  /// Accepts a mode's current price as its new baseline and turns it back on.
  Future<Response> _adminAiPriceAccept(Request request) async {
    Map<String, String> form = const {};
    try {
      form = Uri.splitQueryString(
          await _readCappedString(request, 64 * 1024) ?? '');
    } catch (_) {}
    final mode = form['mode'] ?? '';
    if (!kAiGuardedSelectors.contains(mode)) {
      return errorResponse(400, 'bad_request', 'Unknown mode.');
    }
    final route = _guardedRoute(mode);
    if (route != null) {
      await _evaluateAiPrice(mode, route: route, fetch: true, force: true);
      final entry = aiPriceGuard.entry(mode);
      if (entry.source == 'endpoints') {
        await aiPriceGuard.acceptEndpoints(mode, route);
      } else {
        await aiPriceGuard.accept(mode, route, priceFor(aiCatalog, route));
      }
      await store.logActivity('ai_price_accepted',
          '${_guardedLabel(mode)} re-enabled at the current ${route.model} price');
    }
    return jsonResponse(200, {'ok': true});
  }

  /// Turns a mode's "disable if the price rises" guard on or off.
  Future<Response> _adminAiPriceGuard(Request request) async {
    Map<String, String> form = const {};
    try {
      form = Uri.splitQueryString(
          await _readCappedString(request, 64 * 1024) ?? '');
    } catch (_) {}
    final mode = form['mode'] ?? '';
    if (!kAiGuardedSelectors.contains(mode)) {
      return errorResponse(400, 'bad_request', 'Unknown mode.');
    }
    final on = form['enabled'] == '1';
    await aiPriceGuard.setAutoDisable(mode, on);
    await store.logActivity('ai_price_guard',
        '${_guardedLabel(mode)} price guard ${on ? 'on' : 'off'}');
    return jsonResponse(200, {'ok': true});
  }

  /// The AI Detector plugin's reviewer model and its instructions, set on
  /// the same Assistant tab.
  late final AiDetectorConfigStore aiDetectorConfig =
      AiDetectorConfigStore(config.dataDir);

  /// The route the AI Detector is served by: the operator's pick when its
  /// provider still has a key, otherwise whatever Nebula runs on.
  AiModeRoute? _aiDetectorRoute() {
    final configured = config.configuredAiUpstreams;
    final chosen = aiDetectorConfig.config.route;
    if (chosen != null && configured.contains(chosen.upstream)) return chosen;
    return aiModeRoutes.resolve('smarter', configured);
  }

  /// The Text Library's book reviewer: which model reads the books readers
  /// upload from the Minecraft hall's market desk, and how it judges them.
  /// The Text Library classroom's tutor model and instructions, and the
  /// country each account picked for it (see `api_classroom.dart`).
  late final ClassroomConfigStore classroomConfig =
      ClassroomConfigStore(config.dataDir);
  late final ClassroomCountryStore classroomCountries =
      ClassroomCountryStore(config.dataDir);

  /// The Assistant's voice typing: its Assistant-tab settings, how many
  /// recordings the local Whisper worker is on, and the card's counters
  /// (see `api_transcribe.dart`).
  late final TranscribeConfigStore transcribeConfig =
      TranscribeConfigStore(config.dataDir);
  late final FinanceImportService financeImport =
      FinanceImportService(config.dataDir);
  /// A statement goes up as about six batches at once (see
  /// `financeImportMaxInFlight`), so this allows a few dozen imports.
  final _financeImportLimiter =
      RateLimiter(maxRequests: 240, window: const Duration(minutes: 10));
  final _financeImportInFlight = <String, int>{};
  final TranscribeStats transcribeStats = TranscribeStats();
  int _transcribeInFlight = 0;

  /// Server mode's line for the local worker: each recording waits for the
  /// one before it.
  int _transcribeQueued = 0;
  Future<void> _transcribeQueueTail = Future.value();
  ({DateTime at, List<Map<String, Object?>> models})? _transcribeModelsCache;

  /// The Tests tab's school test: the operator's cases and every run (see
  /// `api_school_tests.dart`).
  late final SchoolTestStore schoolTests = SchoolTestStore(config.dataDir);

  /// The Add benchmark dialog's Decider tests (moderation, support emails,
  /// and medical triage): their suites and runs (see `api_decider_tests.dart`).
  late final DeciderTestStore deciderTests = DeciderTestStore(config.dataDir);
  late final DeciderTestStore deciderSupportTests =
      DeciderTestStore(config.dataDir, DeciderTest.support);
  late final DeciderTestStore deciderMedicalTests =
      DeciderTestStore(config.dataDir, DeciderTest.medical);

  /// The Add benchmark dialog's Text to Speech test: its runs and clips (see
  /// `api_tts_tests.dart`).
  late final TtsTestStore ttsTests = TtsTestStore(config.dataDir);

  /// The AI Lab tab's datasets and training runs (see `api_ai_lab.dart`).
  late final AiLabStore aiLab = AiLabStore(config.dataDir);
  late final AiLabTeachers aiLabTeachers = AiLabTeachers(aiLab,
      ask: _aiLabAskTeacher,
      fetchHub: _aiLabFetchJson,
      book: _aiLabBookTeacher);
  ({DateTime at, List<Map<String, dynamic>> models})? _aiLabTeacherCache;
  late final _WikiStore wikiTests = _WikiStore(config.dataDir);

  /// The Team Clipboard: its entries, files and who is on the team (see
  /// `api_team_board.dart`).
  late final TeamBoardStore teamBoard = TeamBoardStore(config.dataDir);
  late final BenchmarkVoteStore benchmarkVotes =
      BenchmarkVoteStore(config.dataDir);

  /// The airline game's live matches (see `api_airline_game.dart`), and the
  /// one that is being played.
  late final AirlineMatchStore airlineMatches =
      AirlineMatchStore(config.dataDir);
  ({AirlineMatch match, List<BenchmarkGenJob> jobs})? _airlinePlaying;

  /// The Tests tab's AI judge: its memory, and the run that is going (see
  /// `api_benchmark_judge.dart`).
  late final BenchmarkJudgeStore benchmarkJudge =
      BenchmarkJudgeStore(config.dataDir);
  ({JudgeRun run, BenchmarkGenJob job})? _judging;
  final Set<HttpClient> _judgeLookClients = {};

  /// Scenes reported from the arena, and the ones hidden because of it (see
  /// `benchmark_reports.dart`); worked through on the dashboard's Inbox.
  late final BenchmarkReportStore benchmarkReports =
      BenchmarkReportStore(config.dataDir);

  /// The admin dashboard's Fishing Waters project and the Roblox game's
  /// heartbeat endpoint (see `fishing_waters.dart`).
  late final FishingWaters fishingWaters =
      FishingWaters(config.dataDir, gameKey: config.fishingWatersKey);

  /// The Fishing Waters project's fish library and editor: species read
  /// from and committed to the game's GitHub repo (see `fish_library.dart`).
  late final FishLibrary fishLibrary = FishLibrary(
    dataDir: config.dataDir,
    wikiDir: config.wikiDir,
    aiKey: (upstream) => config.aiUpstreamKey(upstream),
  );

  /// The Team Clipboard's Discord bot (see `api_team_discord.dart`). It
  /// only connects once `main` calls `start`.
  late final TeamDiscordBot teamDiscord = TeamDiscordBot(
    config.dataDir,
    storageKey: config.effectiveSecretsKey,
  )
    ..board = teamBoard
    ..judge = config.openRouterKeyConfigured
        ? (body) => _deciderCall(DeciderProvider.openrouter,
            config.aiUpstreamKey(AiUpstream.openrouter)!, body,
            retries: 1,
            attribution: openRouterDiscordBotHeaders(),
            timeout: const Duration(seconds: 12))
        : null;

  /// The Team Clipboard's assets library (see `api_team_library.dart`). It
  /// only watches Modrinth for updates once `main` calls `start`.
  late final TeamLibraryStore teamLibrary = TeamLibraryStore(config.dataDir);

  late final BookReviewConfigStore aiBookReviewConfig =
      BookReviewConfigStore(config.dataDir);

  /// The route the book reviewer is served by: the operator's pick when its
  /// provider still has a key, otherwise whatever Nebula runs on.
  AiModeRoute? _aiBookReviewRoute() {
    final configured = config.configuredAiUpstreams;
    final chosen = aiBookReviewConfig.config.route;
    if (chosen != null && configured.contains(chosen.upstream)) return chosen;
    return aiModeRoutes.resolve('smarter', configured);
  }

  /// Every chat model the operator's own Google key can see, not just the
  /// "-latest" aliases this server defaults new modes to. Those still show up
  /// via [kDefaultAiModeModels] while this is empty.
  late final GoogleModelList googleModelList =
      GoogleModelList(config.dataDir, config.googleApiKey);

  Future<List<String>> _googleModelIdsForSuggestions() => googleModelList.ids();

  /// The only client fields an AI proxy forwards upstream. Everything is
  /// billed to the operator's key, so anything else — OpenRouter's `models`
  /// fallback list, `plugins` (billed per call, outside the token meter),
  /// `provider` routing, `max_completion_tokens`, `stream`, `n` — is dropped
  /// rather than passed through.
  static const aiUpstreamFields = {
    'messages',
    'tools',
    'tool_choice',
    'temperature',
    'top_p',
  };

  /// Copies just [aiUpstreamFields] out of a client body, with only the tools
  /// the app itself carries out. Providers run other tool types on their own
  /// side and bill them to the operator's key: OpenRouter's
  /// `openrouter:advisor` even lets the caller name any model.
  static Map<String, dynamic> allowedAiFields(Map<String, dynamic> body) {
    final out = {
      for (final key in aiUpstreamFields)
        if (body.containsKey(key)) key: body[key],
    };
    bool isFunction(Object? tool) =>
        tool is Map && tool['type'] == 'function' && tool['function'] is Map;
    final tools = out['tools'];
    final kept = tools is List ? tools.where(isFunction).toList() : const [];
    if (tools is List && (tools.isEmpty || kept.isNotEmpty)) {
      out['tools'] = kept;
    } else {
      out
        ..remove('tools')
        ..remove('tool_choice');
    }
    final choice = out['tool_choice'];
    if (!const {'auto', 'none', 'required', 'any'}.contains(choice) &&
        !isFunction(choice)) {
      out.remove('tool_choice');
    }
    return out;
  }

  /// Builds the upstream request body for [route] from the client's body:
  /// [aiUpstreamFields] pass through, `model` comes from the route,
  /// `max_tokens` is clamped and reasoning is set. OpenRouter spells
  /// reasoning as a `reasoning` object rather than OpenAI's
  /// `reasoning_effort`. [maxTokensCap] is raised only by server-side
  /// callers that need room for a reasoning model's thinking (the classroom,
  /// the school test); a client's own request stays capped at 4096.
  static Map<String, dynamic> _aiUpstreamBody(
      Map<String, dynamic> body, AiModeRoute route,
      {int maxTokensCap = 4096}) {
    final maxTokensRaw = body['max_tokens'];
    final effort = route.reasoningEffort ?? body['reasoning_effort'];
    final out = {
      ...allowedAiFields(body),
      'model': route.model,
      'max_tokens':
          (maxTokensRaw is int ? maxTokensRaw : 1024).clamp(1, maxTokensCap),
    };
    if (effort is String && effort.isNotEmpty) {
      if (route.upstream == AiUpstream.openrouter) {
        out['reasoning'] =
            effort == 'none' ? {'enabled': false} : {'effort': effort};
      } else {
        out['reasoning_effort'] = effort;
      }
    }
    return out;
  }

  /// Sends one chat-completion body to [route]'s upstream with the
  /// operator's key for it. Returns the status and the raw response body.
  /// Retries once on a 429 — see [_postJsonWithRetry]. [apiKey] replaces
  /// the operator's key for this one call (the Tests tab's own-key runs).
  Future<(int, String)> _callAiUpstream(
      AiModeRoute route, Map<String, dynamic> upstreamBody,
      {String? apiKey,
      Uri? endpoint,
      String categories = kOpenRouterCategories,
      Duration timeout = const Duration(seconds: 60)}) {
    return _postJsonWithRetry(
      timeout: timeout,
      endpoint ?? Uri.parse(route.upstream.endpoint),
      _aiUpstreamHeaders(route, apiKey: apiKey, categories: categories),
      jsonEncode(upstreamBody),
    );
  }

  Map<String, String> _aiUpstreamHeaders(AiModeRoute route,
          {String? apiKey, String categories = kOpenRouterCategories}) =>
      {
        HttpHeaders.authorizationHeader:
            'Bearer ${apiKey ?? config.aiUpstreamKey(route.upstream)}',
        if (route.upstream == AiUpstream.openrouter)
          ...openRouterAttributionHeaders(categories: categories),
      };

  /// Shared POST-JSON-with-retry for the AI proxies (Mistral, Google,
  /// OpenRouter). Every one of them is fronted by a free or low-tier key
  /// with a tight per-second rate limit, and a single chat turn can fire
  /// several upstream calls back-to-back when the model uses tools — so a
  /// plain pass-through surfaced 429s to users far more than the account's
  /// real capacity warranted. One retry, honouring the provider's own
  /// `Retry-After` when it sends one (Mistral does) and falling back to a
  /// short fixed wait otherwise, absorbs that without stacking enough delay
  /// to trip the client's own 30s request timeout.
  Future<(int, String)> _postJsonWithRetry(
      Uri url, Map<String, String> headers, String body,
      {Duration timeout = const Duration(seconds: 60)}) async {
    final (client, response) =
        await _openAiPostWithRetry(url, headers, body, timeout);
    try {
      return (
        response.statusCode,
        await response.timeout(timeout).transform(utf8.decoder).join(),
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<(HttpClient, HttpClientResponse)> _openAiPostWithRetry(
      Uri url, Map<String, String> headers, String body, Duration timeout) async {
    for (var attempt = 0; ; attempt++) {
      final httpClient = HttpClient();
      final HttpClientResponse response;
      try {
        final upstreamRequest = await httpClient.postUrl(url).timeout(timeout);
        headers.forEach(upstreamRequest.headers.set);
        upstreamRequest.headers.contentType = ContentType.json;
        upstreamRequest.write(body);
        response = await upstreamRequest.close().timeout(timeout);
      } catch (_) {
        httpClient.close(force: true);
        rethrow;
      }
      if (response.statusCode != 429 || attempt >= 1) {
        return (httpClient, response);
      }
      final retryAfter = response.headers.value('retry-after');
      httpClient.close(force: true);
      final waitSeconds = int.tryParse(retryAfter ?? '');
      await Future<void>.delayed(Duration(
          seconds: waitSeconds != null && waitSeconds > 0
              ? waitSeconds.clamp(1, 5)
              : 2));
    }
  }

  /// Proxies a "Luma AI" chat-completion request to whichever upstream
  /// (Google AI Studio or OpenRouter) and model the operator routed the
  /// requested mode to — same trust model as [_mistralChatProxy]: the keys
  /// never leave this server. Each user is token-metered against rolling
  /// per-mode 5-hour and weekly budgets using the
  /// exact `usage.total_tokens` the upstream reports per call.
  ///
  /// The path still says "google" because shipped apps call it by that
  /// name; the mode, not the path, decides the upstream now.
  Future<Response> _googleChatProxy(Request request, StoredUser user) async {
    if (config.configuredAiUpstreams.isEmpty) {
      return errorResponse(
          404, 'not_configured', 'No server-wide Luma AI key is configured.');
    }
    Map<String, dynamic> body;
    try {
      body = await _readJson(request, maxBytes: assistantChatBodyLimit(user.planId));
    } on FormatException {
      return errorResponse(400, 'bad_request', 'Malformed request.');
    }
    return _assistantChat(user, body);
  }

  Future<Response> _assistantChat(
    StoredUser user,
    Map<String, dynamic> body, {
    bool routine = false,
  }) async {
    if (body['messages'] is! List) {
      return errorResponse(400, 'bad_request', 'messages is required.');
    }
    if (!assistantFilesAllowed(user.planId)) {
      stripAssistantFileTools(body);
      if (assistantRequestUsesFiles(body)) {
        return errorResponse(403, 'plan_required', assistantFilePlanMessage);
      }
    }
    final mode = body['model'] is String ? body['model'] as String : 'normal';
    // A limited model has its own allowance, metered on its own.
    if (promoIdOfMode(mode) case final promoId?) {
      return _promoChat(user, body, promoId);
    }
    final meteredMode = kAiModeNames.containsKey(mode) ? mode : 'normal';
    if (mode == 'smartest' && user.planId != 'nova') {
      return errorResponse(
          403, 'plan_required', 'Pulsar requires a Nova (\$8/month) plan.');
    }
    final budget = aiTokenBudget(user.planId);
    if (!aiUsage.canSpend(user.id, budget)) {
      if (aiUsage.unitsUsed(user.id, const Duration(hours: 5)) >=
          budget.fiveHour) {
        return errorResponse(
            429,
            'usage_limit',
            "You've hit your assistant usage limit for now — it frees up "
                'again over the next few hours, or buy extra credits.');
      }
      return errorResponse(
          429,
          'usage_limit',
          "You've hit your weekly assistant usage limit — it frees up again "
              'over the coming days, or buy extra credits.');
    }

    // The effort level is decided and charged here, never taken on trust:
    // the client's own reasoning_effort is replaced by the level's.
    final effort = planAssistantEffort(body, meteredMode);
    body
      ..remove('reasoning_effort')
      ..['max_tokens'] = effort.maxTokens;
    if (effort.reasoningEffort != null) {
      body['reasoning_effort'] = effort.reasoningEffort;
    }

    final candidates = await _aiCandidates(meteredMode,
        aiModeRoutes.resolve(mode, config.configuredAiUpstreams));
    Response paused() => errorResponse(503, 'model_disabled',
        'This assistant mode is paused right now. Try another mode.');

    // The "if possible" model goes first; when it fails, the main model
    // answers instead. Only the last model tried reports its failure.
    for (final (index, candidate) in candidates.indexed) {
      final last = index == candidates.length - 1;
      final route = candidate.route;
      if (assistantRequestHasImages(body) && !_assistantRouteSupportsImages(route)) {
        if (!last) continue;
        return errorResponse(400, 'unsupported_attachment', 'This model does not support image uploads. Choose another model or a text file.');
      }
      final upstreamBody = _aiUpstreamBody(
          body,
          effort.overridesRoute
              ? AiModeRoute(route.upstream, route.model,
                  reasoningEffort: effort.reasoningEffort)
              : route,
          maxTokensCap: effort.level.maxTokens);
      final maxPrice = _applyAiMaxPrice(candidate.key, route, upstreamBody);
      final _AiChatReply reply;
      try {
        reply = await _openAiChatReply(route, upstreamBody,
            stream: body['stream'] == true,
            categories: openRouterCategoriesForFeature(body['luma_feature']),
            timeout: effort.level.index >= AssistantEffort.extra.index
                ? const Duration(seconds: 170)
                : const Duration(seconds: 60));
      } catch (e) {
        if (!last) continue;
        return errorResponse(
            502, 'upstream_error', 'Could not reach the AI service.');
      }
      if (reply.status != 200) {
        // OpenRouter refuses when no provider is left at the accepted price.
        // Re-read the endpoints right away so the refusal pauses the model
        // instead of surfacing as a raw upstream error.
        final nowPaused = maxPrice != null &&
            await _evaluateAiPrice(candidate.key,
                route: route, fetch: true, force: true);
        if (!last) {
          stderr.writeln('[luma] ${_guardedLabel(candidate.key)} '
              '${route.model} answered ${reply.status}, falling back');
          continue;
        }
        if (nowPaused) return paused();
        return reply.toResponse();
      }
      return reply.toResponse(onComplete: (responseBody) async {
        var tokens = 0;
        try {
          final decoded = jsonDecode(responseBody) as Map<String, dynamic>;
          tokens = (decoded['usage']?['total_tokens'] as num?)?.toInt() ?? 0;
          // Hanging up before the provider's count arrives still costs what
          // was sent and written so far.
          if (tokens <= 0 && decoded[_kStreamedBytesKey] is int) {
            tokens = math.max(
                500,
                estimatePromptTokens(upstreamBody) +
                    ((decoded[_kStreamedBytesKey] as int) / 4).ceil());
          }
        } catch (_) {}
        Future<void> recordUsage() async {
          await aiUsage.charge(
              user.id, tokens > 0 ? tokens : 500, meteredMode, budget,
              effortTenths: effort.weightTenths);
          await _logAiCall(
              user,
              routine
                  ? 'Assistant · Routine'
                  : 'Assistant · ${aiModeRoutes.displayName(meteredMode)}',
              route,
              responseBody);
        }

        if (routine) {
          await store.lock.synchronized(() async {
            if (store.usersById.containsKey(user.id)) await recordUsage();
          });
        } else {
          await recordUsage();
        }
        await _recordAiPaid(candidate.key, route, responseBody);
      });
    }
    return paused();
  }

  /// Reads a selector's "if possible" fields (`<selector>.preferred.*`) from
  /// an Assistant tab form. A blank model clears it; an error message means
  /// the form is invalid.
  static ({AiModeRoute? route, String? error}) _formPreferredRoute(
      Map<String, String> form, String selector) {
    final key = aiPreferredKey(selector);
    final model = (form['$key.model'] ?? '').trim();
    if (model.isEmpty) return (route: null, error: null);
    final upstream = AiUpstream.parse(form['$key.upstream']);
    if (upstream == null || !aiSelectorAccepts(selector, upstream)) {
      return (
        route: null,
        error: 'Unknown provider for the $selector "if possible" model.'
      );
    }
    if (!isValidAiModelId(model)) {
      return (route: null, error: '"$model" is not a valid model id.');
    }
    final effort = form['$key.effort'] ?? '';
    if (!kAiReasoningEfforts.contains(effort)) {
      return (
        route: null,
        error: 'Unknown reasoning effort for the $selector "if possible" model.'
      );
    }
    return (
      route: AiModeRoute(upstream, model,
          reasoningEffort: effort.isEmpty ? null : effort),
      error: null
    );
  }

  /// Saves the Assistant tab's mode → upstream/model form. A blank model
  /// clears that mode back to the defaults.
  Future<Response> _adminAiRoutesSave(Request request) async {
    Map<String, String> form = const {};
    try {
      form = Uri.splitQueryString(
          await _readCappedString(request, 64 * 1024) ?? '');
    } catch (_) {}
    final preferred = <String, AiModeRoute?>{};
    for (final mode in kAiModeNames.keys) {
      final parsed = _formPreferredRoute(form, mode);
      if (parsed.error != null) {
        return errorResponse(400, 'bad_request', parsed.error!);
      }
      preferred[mode] = parsed.route;
    }
    final routes = <String, AiModeRoute>{};
    for (final mode in kAiModeNames.keys) {
      final model = (form['$mode.model'] ?? '').trim();
      if (model.isEmpty) continue;
      final upstream = AiUpstream.parse(form['$mode.upstream']);
      if (upstream == null) {
        return errorResponse(400, 'bad_request', 'Unknown provider for $mode.');
      }
      if (!isValidAiModelId(model)) {
        return errorResponse(
            400, 'bad_request', '"$model" is not a valid model id.');
      }
      final effort = form['$mode.effort'] ?? '';
      if (!kAiReasoningEfforts.contains(effort)) {
        return errorResponse(
            400, 'bad_request', 'Unknown reasoning effort for $mode.');
      }
      routes[mode] = AiModeRoute(upstream, model,
          reasoningEffort: effort.isEmpty ? null : effort);
    }
    await aiModeRoutes.save(routes);
    for (final e in preferred.entries) {
      await aiPreferred.save(e.key, e.value);
    }
    await store.logActivity(
        'ai_routes_changed',
        'Assistant models: ${[
          for (final e in kAiModeNames.entries)
            '${aiModeRoutes.displayName(e.key)} → '
                '${routes[e.key]?.model ?? 'default'}'
                '${preferred[e.key] == null ? '' : ' (if possible ${preferred[e.key]!.model})'}'
        ].join(', ')}');
    return _adminFormResponse(request, '/admin',
        fragment: 'assistant',
        json: {
          'ok': true,
          'routes': {for (final e in routes.entries) e.key: e.value.toJson()},
          'preferred': {
            for (final e in preferred.entries)
              if (e.value != null) e.key: e.value!.toJson(),
          },
          'modeVersions': aiModeRoutes.versions,
        });
  }

  /// Sends a one-line prompt through a mode's current route so the operator
  /// can see a model id actually works before users hit it.
  Future<Response> _adminAiRoutesTest(Request request) async {
    Map<String, dynamic> body;
    try {
      body = await _readJson(request);
    } on FormatException {
      return errorResponse(400, 'bad_request', 'Malformed request.');
    }
    var mode = body['mode'];
    // An "if possible" row tests exactly like its selector's main row, but
    // only once a model is typed — a blank one means "not set".
    if (mode is String && isAiPreferredKey(mode)) {
      final model = body['model'];
      if (model is! String || model.trim().isEmpty) {
        return jsonResponse(200, {
          'ok': false,
          'error': 'Type an "if possible" model to test it.',
        });
      }
      mode = aiSelectorOf(mode);
    }
    if (mode is String && isAiImageSelector(mode)) {
      return _adminAiImageTest(mode, body);
    }
    if (mode is! String ||
        (!kAiModeNames.containsKey(mode) &&
            mode != 'detector' &&
            mode != 'bookreview' &&
            mode != 'classroom')) {
      return errorResponse(400, 'bad_request', 'Unknown mode.');
    }
    // The detector and the book reviewer follow Nebula until a model is set.
    final followsNebula =
        mode == 'detector' || mode == 'bookreview' || mode == 'classroom';
    AiModeRoute? route;
    // The dashboard can test the current row before saving it. Older callers
    // that send only a mode retain the saved-route behavior.
    if (body.containsKey('upstream') || body.containsKey('model')) {
      final upstreamValue = body['upstream'];
      final selectedUpstream = AiUpstream.parse(
          upstreamValue is String ? upstreamValue : null);
      if (selectedUpstream == null) {
        return errorResponse(400, 'bad_request', 'Choose a valid provider.');
      }
      final modelInput = body['model'];
      if (!aiSelectorAccepts(mode, selectedUpstream)) {
        return errorResponse(400, 'unsupported_provider',
            'This provider cannot run that model.');
      }
      if (modelInput is! String) {
        return errorResponse(400, 'bad_request', 'Model must be text.');
      }
      final nebulaRoute = followsNebula && modelInput.trim().isEmpty
          ? aiModeRoutes.resolve('smarter', config.configuredAiUpstreams)
          : null;
      final upstream = nebulaRoute?.upstream ?? selectedUpstream;
      final model = modelInput.trim().isEmpty
          ? nebulaRoute?.model ??
              kDefaultAiModeModels[upstream]![followsNebula ? 'smarter' : mode]!
          : modelInput.trim();
      if (!isValidAiModelId(model)) {
        return errorResponse(400, 'bad_request', 'Enter a valid model ID.');
      }
      final effort = body['reasoningEffort'];
      if (effort != null &&
          (effort is! String || !kAiReasoningEfforts.contains(effort))) {
        return errorResponse(
            400, 'bad_request', 'Choose a valid reasoning effort.');
      }
      if (!config.configuredAiUpstreams.contains(upstream)) {
        return jsonResponse(200, {
          'ok': false,
          'upstream': upstream.label,
          'model': model,
          'error': 'No API key is configured for ${upstream.label}.',
        });
      }
      route = nebulaRoute ??
          AiModeRoute(upstream, model,
              reasoningEffort:
                  effort is String && effort.isNotEmpty ? effort : null);
    } else {
      route = switch (mode) {
        'detector' => _aiDetectorRoute(),
        'bookreview' => _aiBookReviewRoute(),
        'classroom' => _aiClassroomRoute(),
        _ => aiModeRoutes.resolve(mode, config.configuredAiUpstreams),
      };
    }
    if (route == null) {
      return errorResponse(404, 'not_configured',
          'Set an API key for Google AI Studio or OpenRouter first.');
    }
    final started = DateTime.now();
    try {
      // One overall deadline, well inside Cloudflare's 100 s origin timeout:
      // a slow model plus the 429 retry could otherwise outlast it, and the
      // dashboard would get Cloudflare's HTML error page instead of JSON.
      final testBody = _aiUpstreamBody({
        'messages': [
          {'role': 'user', 'content': 'Reply with just the word OK.'}
        ],
        'max_tokens': 256,
      }, route);
      final (status, responseBody) =
          await _callAiUpstream(route, testBody).timeout(_aiTestDeadline);
      final ms = DateTime.now().difference(started).inMilliseconds;
      String? reply;
      String? error;
      try {
        final rawDecoded = jsonDecode(responseBody);
        if (rawDecoded is Map) {
          final decoded = Map<String, dynamic>.from(rawDecoded);
          reply = decoded['choices']?[0]?['message']?['content'] as String?;
          if (status != HttpStatus.ok) {
            final upstreamError = decoded['error'];
            if (upstreamError is Map) {
              error = upstreamError['message']?.toString() ??
                  upstreamError['detail']?.toString();
            } else if (upstreamError is String) {
              error = upstreamError;
            }
            error ??= decoded['message']?.toString() ??
                decoded['detail']?.toString();
            final code = decoded['code'] ??
                (upstreamError is Map ? upstreamError['code'] : null);
            final type = decoded['type'] ??
                (upstreamError is Map ? upstreamError['type'] : null);
            final metadata = [
              if (type is String && type.isNotEmpty) type,
              if (code is String && code.isNotEmpty) code,
            ].join(' / ');
            if (metadata.isNotEmpty && error != null) {
              error = '$error ($metadata)';
            }
          }
        }
      } catch (_) {
        if (status != HttpStatus.ok) {
          error = responseBody.length > 500
              ? '${responseBody.substring(0, 500)}…'
              : responseBody;
        }
      }
      if (status != HttpStatus.ok && error == null) {
        error = switch (status) {
          HttpStatus.tooManyRequests =>
            'The provider rate limited this request (HTTP 429).',
          HttpStatus.unauthorized || HttpStatus.forbidden =>
            'The provider rejected its API key (HTTP $status).',
          HttpStatus.notFound =>
            'The provider could not find this model (HTTP 404).',
          _ => 'The provider returned HTTP $status without an error message.',
        };
      } else if (error != null && error.length > 500) {
        error = '${error.substring(0, 500)}…';
      }
      return jsonResponse(200, {
        'ok': status == 200 && error == null,
        'status': status,
        'upstream': route.upstream.label,
        'model': route.model,
        'ms': ms,
        'reply': reply,
        'error': error,
      });
    } on TimeoutException {
      return jsonResponse(200, {
        'ok': false,
        'upstream': route.upstream.label,
        'model': route.model,
        'error': 'No answer within ${_aiTestDeadline.inSeconds} s — the model '
            'is too slow or the provider is queueing it.',
      });
    } catch (e) {
      return jsonResponse(200, {
        'ok': false,
        'upstream': route.upstream.label,
        'model': route.model,
        'error': 'Could not reach ${route.upstream.label}: $e',
      });
    }
  }

  static const _aiTestDeadline = Duration(seconds: 45);

  /// Sends [text] to [route] under the detector [instructions]. Returns the
  /// upstream status, the parsed verdict (null when the reply was unusable),
  /// an error message for the operator, and the tokens the call cost.
  Future<
      ({
        int status,
        AiDetectorVerdict? verdict,
        String? error,
        int tokens
      })> _runAiDetector(
      AiModeRoute route, String instructions, String text,
      {String? guardKey, StoredUser? user}) async {
    final upstreamBody = _aiUpstreamBody({
      'messages': aiDetectorMessages(instructions, text),
      'max_tokens': 3000,
      'temperature': 0.2,
    }, route);
    if (guardKey != null) _applyAiMaxPrice(guardKey, route, upstreamBody);
    final (status, responseBody) = await _callAiUpstream(route, upstreamBody);
    if (guardKey != null && status == HttpStatus.ok) {
      await _recordAiPaid(guardKey, route, responseBody);
    }
    if (user != null && status == HttpStatus.ok) {
      await _logAiCall(user, 'AI Detector', route, responseBody);
    }
    var tokens = 0;
    String? content;
    String? error;
    try {
      final decoded = jsonDecode(responseBody);
      if (decoded is Map) {
        tokens = (decoded['usage']?['total_tokens'] as num?)?.toInt() ?? 0;
        content = decoded['choices']?[0]?['message']?['content'] as String?;
        final upstreamError = decoded['error'];
        if (upstreamError is Map) {
          error = upstreamError['message']?.toString();
        } else if (upstreamError is String) {
          error = upstreamError;
        }
      }
    } catch (_) {}
    if (status != HttpStatus.ok) {
      return (
        status: status,
        verdict: null,
        error: error ?? 'The provider returned HTTP $status.',
        tokens: tokens,
      );
    }
    final verdict =
        content == null ? null : parseAiDetectorReply(content, text);
    return (
      status: status,
      verdict: verdict,
      error: verdict == null
          ? 'The model did not answer in the expected JSON shape.'
          : null,
      tokens: tokens,
    );
  }

  /// The AI Detector plugin's AI review: the operator's chosen model
  /// reviews the user's text and says where and how it reads AI-generated.
  /// Metered against the user's Aurora token budget, like a chat turn.
  Future<Response> _aiDetect(Request request, StoredUser user) async {
    final route = _aiDetectorRoute();
    if (route == null) {
      return errorResponse(
          404, 'not_configured', 'No server-wide Luma AI key is configured.');
    }
    Map<String, dynamic> body;
    try {
      body = await _readJson(request);
    } on FormatException {
      return errorResponse(400, 'bad_request', 'Malformed request.');
    }
    final raw = body['text'];
    final text = raw is String ? raw.trim() : '';
    if (text.isEmpty) {
      return errorResponse(400, 'bad_request', 'text is required.');
    }
    if (text.length > kAiDetectorMaxChars) {
      return errorResponse(400, 'too_long',
          'That text is too long for a deep check — keep it under about 3,000 words.');
    }
    // Each plan includes a number of reviews a week. Past those, a review is
    // paid for with a flat share of the weekly Luma AI limit instead.
    const meteredMode = 'normal';
    final included = aiCheckerWeeklyChecksForPlan(user.planId);
    final used = aiUsage.aiChecksUsed(user.id);
    final exchange = used >= included;
    final exchangePct = aiCheckerExchangePercentForPlan(user.planId);
    final budget = aiTokenBudget(user.planId);
    final exchangeCost = budget.weekly * exchangePct ~/ 100;
    if (exchange && !aiUsage.canAfford(user.id, budget, exchangeCost)) {
      return errorResponse(
          429,
          'usage_limit',
          "You've used this week's checks and there isn't enough of your "
              'weekly limit left to exchange for another. It frees up again '
              'over the coming days, or buy extra credits.');
    }
    final candidates = await _aiCandidates('detector', route);
    if (candidates.isEmpty) {
      return errorResponse(503, 'model_disabled',
          'The AI check is paused right now. Try again later.');
    }
    // The "if possible" model goes first; the main model answers when it
    // fails or replies in an unusable shape.
    for (final (index, candidate) in candidates.indexed) {
      final last = index == candidates.length - 1;
      try {
        final result = await _runAiDetector(candidate.route,
            aiDetectorConfig.config.effectiveInstructions, text,
            guardKey: candidate.key, user: user);
        final verdict = result.verdict;
        if (verdict != null) {
          if (exchange) {
            await aiUsage.chargeFlat(
                user.id, exchangeCost, meteredMode, budget);
          } else {
            await aiUsage.recordAiCheck(user.id);
          }
          return jsonResponse(200, {
            ...verdict.toJson(),
            'checks': {
              'included': included,
              'used': exchange ? used : used + 1,
              'exchanged': exchange,
              'exchangePct': exchangePct,
            },
          });
        }
        if (last) {
          return errorResponse(502, 'upstream_error',
              'The AI review did not come back in a usable form. Try again.');
        }
      } catch (_) {
        if (last) {
          return errorResponse(
              502, 'upstream_error', 'Could not reach the AI service.');
        }
      }
    }
    return errorResponse(
        502, 'upstream_error', 'Could not reach the AI service.');
  }

  /// Saves the Assistant tab's AI Detector card. A blank model falls back
  /// to Nebula's route; blank or "reset" instructions fall back to the
  /// built-in ones.
  Future<Response> _adminAiDetectorSave(Request request) async {
    Map<String, String> form = const {};
    try {
      form = Uri.splitQueryString(
          await _readCappedString(request, 64 * 1024) ?? '');
    } catch (_) {}
    AiModeRoute? route;
    final model = (form['detector.model'] ?? '').trim();
    if (model.isNotEmpty) {
      final upstream = AiUpstream.parse(form['detector.upstream']);
      if (upstream == null) {
        return errorResponse(
            400, 'bad_request', 'Unknown provider for the AI Detector.');
      }
      if (!isValidAiModelId(model)) {
        return errorResponse(
            400, 'bad_request', '"$model" is not a valid model id.');
      }
      final effort = form['detector.effort'] ?? '';
      if (!kAiReasoningEfforts.contains(effort)) {
        return errorResponse(400, 'bad_request',
            'Unknown reasoning effort for the AI Detector.');
      }
      route = AiModeRoute(upstream, model,
          reasoningEffort: effort.isEmpty ? null : effort);
    }
    var instructions = (form['detector.instructions'] ?? '')
        .replaceAll('\r\n', '\n')
        .trim();
    if (instructions.length > kAiDetectorMaxInstructionChars) {
      return errorResponse(400, 'bad_request',
          'Instructions are limited to $kAiDetectorMaxInstructionChars characters.');
    }
    if (form['detector.reset'] == '1' ||
        instructions == kDefaultAiDetectorInstructions.trim()) {
      instructions = '';
    }
    final preferred = _formPreferredRoute(form, 'detector');
    if (preferred.error != null) {
      return errorResponse(400, 'bad_request', preferred.error!);
    }
    final saved = AiDetectorConfig(
        route: route, instructions: instructions.isEmpty ? null : instructions);
    await aiDetectorConfig.save(saved);
    await aiPreferred.save('detector', preferred.route);
    await store.logActivity(
        'ai_routes_changed',
        'AI Detector model → ${route?.model ?? 'Nebula default'}'
            '${preferred.route == null ? '' : ' (if possible ${preferred.route!.model})'}, '
            '${saved.instructions == null ? 'default' : 'custom'} instructions');
    return _adminFormResponse(request, '/admin',
        fragment: 'assistant',
        json: {
          'ok': true,
          ...saved.toJson(),
          if (preferred.route != null) 'preferred': preferred.route!.toJson(),
        });
  }

  /// Sends a book to [route] under the reviewer [instructions]. Returns the
  /// upstream status, the parsed review (null when the reply was unusable)
  /// and the tokens the call cost.
  Future<({int status, BookReview? review, int tokens})> _runBookReview(
      AiModeRoute route, String instructions, String title, String text,
      {String? guardKey, StoredUser? user}) async {
    final upstreamBody = _aiUpstreamBody({
      'messages': bookReviewMessages(instructions, title, text),
      'max_tokens': 2000,
      'temperature': 0.3,
    }, route);
    if (guardKey != null) _applyAiMaxPrice(guardKey, route, upstreamBody);
    final (status, responseBody) = await _callAiUpstream(route, upstreamBody,
        categories: kOpenRouterWritingCategories);
    if (guardKey != null && status == HttpStatus.ok) {
      await _recordAiPaid(guardKey, route, responseBody);
    }
    if (user != null && status == HttpStatus.ok) {
      await _logAiCall(user, 'Book reviewer', route, responseBody);
    }
    var tokens = 0;
    String? content;
    try {
      final decoded = jsonDecode(responseBody);
      if (decoded is Map) {
        tokens = (decoded['usage']?['total_tokens'] as num?)?.toInt() ?? 0;
        content = decoded['choices']?[0]?['message']?['content'] as String?;
      }
    } catch (_) {}
    final review = status == HttpStatus.ok && content != null
        ? parseBookReviewReply(content)
        : null;
    return (status: status, review: review, tokens: tokens);
  }

  /// The Text Library's book review: the operator's chosen model reads a
  /// book the reader uploaded from the Minecraft hall and scores it, with
  /// praise and tips. The score sets the coins it earns (see
  /// [bookReviewCoins]); the app only delivers them. Metered against the
  /// user's Aurora token budget, like a chat turn.
  Future<Response> _aiBookReview(Request request, StoredUser user) async {
    final route = _aiBookReviewRoute();
    if (route == null) {
      return errorResponse(
          404, 'not_configured', 'No server-wide Luma AI key is configured.');
    }
    Map<String, dynamic> body;
    try {
      body = await _readJson(request);
    } on FormatException {
      return errorResponse(400, 'bad_request', 'Malformed request.');
    }
    final rawTitle = body['title'];
    final title = rawTitle is String ? rawTitle.trim() : '';
    final raw = body['text'];
    final text = raw is String ? raw.trim() : '';
    if (text.isEmpty) {
      return errorResponse(400, 'bad_request', 'text is required.');
    }
    if (text.length > kBookReviewMaxChars) {
      return errorResponse(400, 'too_long',
          'That book is too long for the reviewer — keep it under about 4,000 words.');
    }
    const meteredMode = 'normal';
    final budget = aiTokenBudget(user.planId);
    if (!aiUsage.canSpend(user.id, budget)) {
      return errorResponse(
          429,
          'usage_limit',
          "You've hit your Luma AI usage limit for now — it frees up again "
              'over time, or buy extra credits.');
    }
    final candidates = await _aiCandidates('bookreview', route);
    if (candidates.isEmpty) {
      return errorResponse(503, 'model_disabled',
          'The book reviewer is paused right now. Try again later.');
    }
    final shortTitle = title.length > 120 ? title.substring(0, 120) : title;
    for (final (index, candidate) in candidates.indexed) {
      final last = index == candidates.length - 1;
      try {
        final result = await _runBookReview(candidate.route,
            aiBookReviewConfig.config.effectiveInstructions, shortTitle, text,
            guardKey: candidate.key, user: user);
        if (result.status == HttpStatus.ok) {
          await aiUsage.charge(user.id,
              result.tokens > 0 ? result.tokens : 1500, meteredMode, budget);
        }
        final review = result.review;
        if (review != null) return jsonResponse(200, review.toJson());
        if (last) {
          return errorResponse(502, 'upstream_error',
              'The review did not come back in a usable form. Try again.');
        }
      } catch (_) {
        if (last) {
          return errorResponse(
              502, 'upstream_error', 'Could not reach the AI service.');
        }
      }
    }
    return errorResponse(
        502, 'upstream_error', 'Could not reach the AI service.');
  }

  /// Saves the Assistant tab's book reviewer card. A blank model falls back
  /// to Nebula's route; blank or "reset" instructions fall back to the
  /// built-in ones.
  Future<Response> _adminAiBookReviewSave(Request request) async {
    Map<String, String> form = const {};
    try {
      form = Uri.splitQueryString(
          await _readCappedString(request, 64 * 1024) ?? '');
    } catch (_) {}
    AiModeRoute? route;
    final model = (form['bookreview.model'] ?? '').trim();
    if (model.isNotEmpty) {
      final upstream = AiUpstream.parse(form['bookreview.upstream']);
      if (upstream == null) {
        return errorResponse(
            400, 'bad_request', 'Unknown provider for the book reviewer.');
      }
      if (!isValidAiModelId(model)) {
        return errorResponse(
            400, 'bad_request', '"$model" is not a valid model id.');
      }
      final effort = form['bookreview.effort'] ?? '';
      if (!kAiReasoningEfforts.contains(effort)) {
        return errorResponse(400, 'bad_request',
            'Unknown reasoning effort for the book reviewer.');
      }
      route = AiModeRoute(upstream, model,
          reasoningEffort: effort.isEmpty ? null : effort);
    }
    var instructions = (form['bookreview.instructions'] ?? '')
        .replaceAll('\r\n', '\n')
        .trim();
    if (instructions.length > kBookReviewMaxInstructionChars) {
      return errorResponse(400, 'bad_request',
          'Instructions are limited to $kBookReviewMaxInstructionChars characters.');
    }
    if (form['bookreview.reset'] == '1' ||
        instructions == kDefaultBookReviewInstructions.trim()) {
      instructions = '';
    }
    final preferred = _formPreferredRoute(form, 'bookreview');
    if (preferred.error != null) {
      return errorResponse(400, 'bad_request', preferred.error!);
    }
    final saved = BookReviewConfig(
        route: route, instructions: instructions.isEmpty ? null : instructions);
    await aiBookReviewConfig.save(saved);
    await aiPreferred.save('bookreview', preferred.route);
    await store.logActivity(
        'ai_routes_changed',
        'Book reviewer model → ${route?.model ?? 'Nebula default'}'
            '${preferred.route == null ? '' : ' (if possible ${preferred.route!.model})'}, '
            '${saved.instructions == null ? 'default' : 'custom'} instructions');
    return _adminFormResponse(request, '/admin',
        fragment: 'assistant',
        json: {
          'ok': true,
          ...saved.toJson(),
          if (preferred.route != null) 'preferred': preferred.route!.toJson(),
        });
  }

  /// The Assistant's picture mode model, picked on the Assistant tab.
  late final AiImageConfigStore aiImageConfig =
      AiImageConfigStore(config.dataDir);

  /// The Assistant's picture mode: draws one image with the operator's
  /// picture model. Each picture costs a flat share of the user's weekly
  /// allowance ([kAiImageWeeklyPercent]), rather than its token count, since
  /// image models bill per picture. The five-hour allowance and purchased
  /// credits are never touched.
  Future<Response> _aiImage(Request request, StoredUser user) async {
    Map<String, dynamic> body;
    try {
      body = await _readJson(request,
          maxBytes: assistantChatBodyLimit(user.planId));
    } on FormatException {
      return errorResponse(400, 'bad_request', 'Malformed request.');
    }
    final List<AiImageInput> images;
    try {
      images = parseAiImageInputs(body['images']);
    } on FormatException catch (error) {
      return errorResponse(400, 'bad_request', error.message);
    }
    if (images.isNotEmpty && !assistantFilesAllowed(user.planId)) {
      return errorResponse(403, 'plan_required', assistantFilePlanMessage);
    }
    final selector = aiImageSelectorForTier(body['tier']);
    final pct = aiImageWeeklyPercentForPlan(user.planId, selector: selector);
    final route = aiImageConfig.resolve(config.configuredAiUpstreams, selector);
    if (route == null) {
      return errorResponse(
          404, 'not_configured', 'No picture model is configured.');
    }
    final raw = body['prompt'];
    final prompt = raw is String ? raw.trim() : '';
    if (prompt.isEmpty) {
      return errorResponse(400, 'bad_request', 'prompt is required.');
    }
    if (prompt.length > kAiImageMaxPromptChars) {
      return errorResponse(400, 'too_long', 'That description is too long.');
    }
    final budget = aiTokenBudget(user.planId);
    final reservation = await aiUsage.reserveWeeklyOnly(
        user.id, budget.weekly * pct / 100, budget);
    if (reservation == null) {
      return errorResponse(429, 'usage_limit',
          "There isn't enough of your weekly limit left for a picture — it "
              'frees up again over the coming days.');
    }
    var drawn = false;
    try {
      final response =
          await _aiImageDraw(user, selector, route, prompt, images, pct);
      drawn = response.statusCode == HttpStatus.ok;
      return response;
    } finally {
      if (!drawn) await aiUsage.releaseWeeklyOnly(user.id, reservation);
    }
  }

  /// The upstream half of [_aiImage], run once the picture's share of the
  /// weekly allowance is reserved. Anything but a 200 releases it again.
  Future<Response> _aiImageDraw(StoredUser user, String selector,
      AiModeRoute route, String prompt, List<AiImageInput> images,
      double pct) async {
    Response paused() => errorResponse(503, 'model_disabled',
        'Picture mode is paused right now. Try again later.');
    final candidates = (await _aiCandidates(selector, route))
        .where((candidate) => images.isEmpty ||
            _pictureRouteSupportsImages(candidate.route))
        .toList();
    if (images.isNotEmpty && candidates.isEmpty) {
      return errorResponse(400, 'unsupported_attachment',
          'This picture model does not support reference images. Choose another model or remove the images.');
    }
    if (candidates.isEmpty) return paused();

    // The "if possible" model draws first; the main model takes over when
    // it fails or answers without a picture.
    for (final (index, candidate) in candidates.indexed) {
      final last = index == candidates.length - 1;
      final drawWith =
          canonicalAiImageRoute(candidate.route, config.configuredAiUpstreams);
      if (aiImageNeedsOpenRouter(drawWith)) {
        stderr.writeln('[luma] ${_guardedLabel(candidate.key)} '
            '${drawWith.model} needs an OpenRouter key');
        if (!last) continue;
        return errorResponse(503, 'not_configured',
            'The picture model is not available right now.');
      }
      final imageBody = aiImageRequestBody(drawWith, prompt, images: images);
      final maxPrice = _applyAiMaxPrice(candidate.key, drawWith, imageBody);
      final int status;
      final String responseBody;
      try {
        (status, responseBody) = await _postJsonWithRetry(
          aiImageEndpoint(drawWith.upstream, model: drawWith.model),
          {
            if (aiImageUsesGemini(drawWith))
              'x-goog-api-key': config.aiUpstreamKey(drawWith.upstream)!
            else
              HttpHeaders.authorizationHeader:
                'Bearer ${config.aiUpstreamKey(drawWith.upstream)}',
            if (drawWith.upstream == AiUpstream.openrouter)
              ...openRouterAttributionHeaders(
                  categories: kOpenRouterImageCategories),
          },
          jsonEncode(imageBody),
          timeout: const Duration(seconds: 120),
        );
      } catch (_) {
        if (!last) continue;
        return errorResponse(
            502, 'upstream_error', 'Could not reach the picture model.');
      }
      if (status != HttpStatus.ok) {
        final nowPaused = maxPrice != null &&
            await _evaluateAiPrice(candidate.key,
                route: drawWith, fetch: true, force: true);
        stderr.writeln('[luma] ${_guardedLabel(candidate.key)} '
            '${drawWith.model} answered $status');
        if (!last) continue;
        if (nowPaused) return paused();
        return errorResponse(502, 'upstream_error',
            'The picture model could not draw that. Try again.');
      }
      await _recordAiPaid(candidate.key, drawWith, responseBody);
      await _logAiCall(user,
          selector == kAiImageProSelector ? 'Picture Pro' : 'Picture',
          drawWith, responseBody);
      final image = parseAiImageResponse(responseBody);
      if (image == null) {
        if (!last) continue;
        return errorResponse(502, 'no_image',
            'The picture model answered without a picture. Try rewording it.');
      }
      return jsonResponse(200, {
        'image': image.base64,
        'mimeType': image.mimeType,
        if (image.text != null) 'text': image.text,
        'model': drawWith.model,
        'tier': selector == kAiImageProSelector ? 'pro' : 'standard',
        'weeklyPct': pct,
      });
    }
    return paused();
  }

  /// The picture card's Test button: draws one small picture with the
  /// provider and model currently in the form (saved or not), so the
  /// operator sees the model really returns an image before users try it.
  Future<Response> _adminAiImageTest(
      String selector, Map<String, dynamic> body) async {
    AiModeRoute? route;
    if (body.containsKey('upstream') || body.containsKey('model')) {
      final upstreamValue = body['upstream'];
      final upstream =
          AiUpstream.parse(upstreamValue is String ? upstreamValue : null);
      if (upstream == null || !kAiImageUpstreams.contains(upstream)) {
        return errorResponse(
            400, 'bad_request', 'Pick Google AI Studio or OpenRouter.');
      }
      final modelInput = body['model'];
      final model = modelInput is String && modelInput.trim().isNotEmpty
          ? modelInput.trim()
          : aiImageDefaultModels(selector)[upstream]!;
      if (!isValidAiModelId(model)) {
        return errorResponse(400, 'bad_request', 'Enter a valid model ID.');
      }
      if (!config.configuredAiUpstreams.contains(upstream)) {
        return jsonResponse(200, {
          'ok': false,
          'upstream': upstream.label,
          'model': model,
          'error': 'No API key is configured for ${upstream.label}.',
        });
      }
      route = canonicalAiImageRoute(
          AiModeRoute(upstream, model), config.configuredAiUpstreams);
    } else {
      route = aiImageConfig.resolve(config.configuredAiUpstreams, selector);
    }
    if (route == null) {
      return errorResponse(404, 'not_configured',
          'Set an API key for Google AI Studio or OpenRouter first.');
    }
    if (aiImageNeedsOpenRouter(route)) {
      return jsonResponse(200, {
        'ok': false,
        'upstream': route.upstream.label,
        'model': route.model,
        'error': '${route.model} is only on OpenRouter, and this server has '
            'no OpenRouter key. Add one, or pick a Google id such as '
            'gemini-2.5-flash-image.',
      });
    }
    final started = DateTime.now();
    try {
      final (status, responseBody) = await _postJsonWithRetry(
        aiImageEndpoint(route.upstream, model: route.model),
        {
          if (aiImageUsesGemini(route))
            'x-goog-api-key': config.aiUpstreamKey(route.upstream)!
          else
            HttpHeaders.authorizationHeader:
              'Bearer ${config.aiUpstreamKey(route.upstream)}',
          if (route.upstream == AiUpstream.openrouter)
            ...openRouterAttributionHeaders(
                categories: kOpenRouterImageCategories),
        },
        jsonEncode(aiImageRequestBody(route,
            'A small flat icon of a purple crescent moon on a plain background.')),
        timeout: const Duration(seconds: 120),
      );
      final ms = DateTime.now().difference(started).inMilliseconds;
      final image = status == HttpStatus.ok
          ? parseAiImageResponse(responseBody)
          : null;
      String? error;
      if (status != HttpStatus.ok) {
        try {
          final decoded = jsonDecode(responseBody);
          final upstreamError = decoded is Map ? decoded['error'] : null;
          error = upstreamError is Map
              ? upstreamError['message']?.toString()
              : upstreamError?.toString();
        } catch (_) {}
        error ??= 'The provider returned HTTP $status.';
        if (error.length > 500) error = '${error.substring(0, 500)}…';
      } else if (image == null) {
        error = 'The model answered without a picture. It may not be able '
            'to output images.';
      }
      return jsonResponse(200, {
        'ok': image != null,
        'status': status,
        'upstream': route.upstream.label,
        'model': route.model,
        'ms': ms,
        if (image != null) 'image': 'data:${image.mimeType};base64,${image.base64}',
        'error': error,
      });
    } catch (e) {
      return jsonResponse(200, {
        'ok': false,
        'upstream': route.upstream.label,
        'model': route.model,
        'error': 'Could not reach ${route.upstream.label}: $e',
      });
    }
  }

  /// Saves one of the Assistant tab's picture model cards (standard or pro,
  /// named by the form's `selector`). A blank model falls back to the
  /// default of the first provider with a key.
  Future<Response> _adminAiImageSave(Request request) async {
    Map<String, String> form = const {};
    try {
      form = Uri.splitQueryString(
          await _readCappedString(request, 64 * 1024) ?? '');
    } catch (_) {}
    final selector = form['selector'] == kAiImageProSelector
        ? kAiImageProSelector
        : kAiImageSelector;
    AiModeRoute? route;
    final model = (form['$selector.model'] ?? '').trim();
    if (model.isNotEmpty) {
      final upstream = AiUpstream.parse(form['$selector.upstream']);
      if (upstream == null || !kAiImageUpstreams.contains(upstream)) {
        return errorResponse(
            400, 'bad_request', 'Pick Google AI Studio or OpenRouter.');
      }
      if (!isValidAiModelId(model)) {
        return errorResponse(
            400, 'bad_request', '"$model" is not a valid model id.');
      }
      route = canonicalAiImageRoute(
          AiModeRoute(upstream, model), config.configuredAiUpstreams);
      if (aiImageNeedsOpenRouter(route)) {
        return errorResponse(
            400,
            'bad_request',
            '"$model" is an OpenRouter model id. Pick OpenRouter as the '
                'provider, or a Google AI Studio id like gemini-2.5-flash-image.');
      }
    }
    final preferred = _formPreferredRoute(form, selector);
    if (preferred.error != null) {
      return errorResponse(400, 'bad_request', preferred.error!);
    }
    await aiImageConfig.save(route, selector);
    await aiPreferred.save(selector, preferred.route);
    await store.logActivity(
        'ai_routes_changed',
        '${_guardedLabel(selector)} → ${route?.model ?? 'default'}'
            '${preferred.route == null ? '' : ' (if possible ${preferred.route!.model})'}');
    return _adminFormResponse(request, '/admin',
        fragment: 'assistant',
        json: {
          'ok': true,
          if (route != null) 'route': route.toJson(),
          if (preferred.route != null) 'preferred': preferred.route!.toJson(),
        });
  }

  Response _itadStatus(Request request, StoredUser user) =>
      jsonResponse(200, {'configured': config.itadKeyConfigured});

  Future<Response> _cs2OfflineGet(Request request, StoredUser user) async {
    final offline = cs2OfflineStore;
    if (offline == null) {
      return errorResponse(503, 'not_configured',
          'CS2 offline saving is not configured on this server.');
    }
    if (!_cs2OfflinePlanAllowed(user)) {
      return errorResponse(403, 'plan_required',
          'CS2 offline saving requires an Orbit or Nova account.');
    }
    final existing = offline.forUser(user.id);
    if (existing != null && existing['enabled'] == true) {
      const intervalHours = 1;
      if (existing['intervalHours'] != intervalHours) {
        existing['intervalHours'] = intervalHours;
        existing['nextCheckAtMs'] = _nextCs2OfflineBoundary(
          DateTime.now().toUtc(),
          intervalHours,
        );
        await offline.put(user.id, existing);
      }
    }
    // Every signed-in device asks for this after each 10-second sync tick,
    // but it only changes on a scheduled check or a device's push. The price
    // history alone runs to hundreds of kilobytes, so a device that is
    // already current gets a 304 instead of the whole snapshot again.
    return _revalidated(
      request,
      jsonEncode(_cs2OfflineJson(existing, intervalHours: 1)),
    );
  }

  /// Answers with the JSON [body], or with a 304 when the device already has
  /// exactly that. For what a device asks again and again.
  Response _revalidated(Request request, String body) {
    final etag = '"${c.sha256.convert(utf8.encode(body))}"';
    // Cloudflare weakens a strong ETag when it compresses the response, so
    // the device may echo it back as W/"...".
    final known = request.headers['if-none-match']?.replaceFirst('W/', '');
    if (known == etag) {
      return Response.notModified(headers: {'ETag': etag});
    }
    return Response(
      200,
      body: body,
      headers: {
        'Content-Type': 'application/json',
        'ETag': etag,
        'Cache-Control': 'no-cache',
      },
    );
  }

  Future<Response> _cs2OfflinePut(Request request, StoredUser user) async {
    final offline = cs2OfflineStore;
    if (offline == null) {
      return errorResponse(503, 'not_configured',
          'CS2 offline saving is not configured on this server.');
    }
    if (!_cs2OfflinePlanAllowed(user)) {
      return errorResponse(403, 'plan_required',
          'CS2 offline saving requires an Orbit or Nova account.');
    }
    // No cap on how many listings or copies are tracked; this only bounds
    // one request's size so a broken client can't exhaust memory.
    final raw = await _readCappedString(request, kCs2OfflineMaxBodyBytes);
    if (raw == null) {
      return errorResponse(
          413, 'body_too_large', 'CS2 offline saving data is too large.');
    }
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return errorResponse(400, 'bad_request', 'Malformed request body.');
    }
    if (decoded is! Map) {
      return errorResponse(400, 'bad_request', 'A JSON object is required.');
    }
    final enabled = decoded['enabled'];
    final rawItems = decoded['items'];
    final rawEntries = decoded['entries'];
    final rawPoints = decoded['points'];
    if (enabled is! bool ||
        rawItems is! List ||
        rawEntries is! List ||
        rawPoints is! List) {
      return errorResponse(400, 'bad_request',
          'enabled, items, entries and points are required.');
    }
    final items = <Map<String, dynamic>>[];
    for (final item in rawItems) {
      if (item is! Map || item['marketHashName'] is! String) {
        return errorResponse(400, 'bad_request',
            'Every tracked listing needs a market hash name.');
      }
      final hash = item['marketHashName'] as String;
      if (hash.isEmpty || hash.length > 300) {
        return errorResponse(400, 'bad_request', 'Invalid market hash name.');
      }
      items.add(Map<String, dynamic>.from(item));
    }
    final entries = <Map<String, dynamic>>[];
    for (final entry in rawEntries) {
      if (entry is! Map || entry['marketHashName'] is! String) {
        return errorResponse(
            400, 'bad_request', 'Every tracked copy needs a market hash name.');
      }
      entries.add(Map<String, dynamic>.from(entry));
    }
    final points = <Map<String, dynamic>>[];
    for (final point in rawPoints) {
      if (point is! Map || point['marketHashName'] is! String) {
        return errorResponse(400, 'bad_request',
            'Every price observation needs a market hash name.');
      }
      points.add(Map<String, dynamic>.from(point));
    }

    const intervalHours = 1;
    final previous = offline.forUser(user.id);
    final config = previous == null
        ? <String, dynamic>{}
        : Map<String, dynamic>.from(previous);
    config['enabled'] = enabled;
    config['intervalHours'] = intervalHours;
    config['items'] = items;
    config['entries'] = entries;
    config['points'] = _mergeCs2OfflinePoints(
      previous?['points'],
      points,
      maxPoints: kCs2OfflineMaxPoints,
    );
    if (!enabled) {
      config['nextCheckAtMs'] = null;
    } else if (previous?['enabled'] != true ||
        previous?['intervalHours'] != intervalHours ||
        previous?['nextCheckAtMs'] == null) {
      config['nextCheckAtMs'] = _nextCs2OfflineBoundary(
        DateTime.now().toUtc(),
        intervalHours,
      );
    }
    await offline.put(user.id, config);
    return jsonResponse(
        200, _cs2OfflineJson(config, intervalHours: intervalHours));
  }

  bool _cs2OfflinePlanAllowed(StoredUser user) =>
      user.planId == 'orbit' || user.planId == 'nova';

  Map<String, dynamic> _cs2OfflineJson(Map<String, dynamic>? raw,
      {required int intervalHours}) {
    final config = raw ?? const <String, dynamic>{};
    return {
      'enabled': config['enabled'] == true,
      'intervalHours': intervalHours,
      'nextCheckAtMs': config['nextCheckAtMs'],
      'lastCheckedAtMs': config['lastCheckedAtMs'],
      'items': config['items'] is List ? config['items'] : const [],
      'entries': config['entries'] is List ? config['entries'] : const [],
      'points': config['points'] is List ? config['points'] : const [],
    };
  }

  static int _nextCs2OfflineBoundary(DateTime now, int intervalHours) {
    final intervalMs = Duration(hours: intervalHours).inMilliseconds;
    final nowMs = now.millisecondsSinceEpoch;
    return ((nowMs ~/ intervalMs) + 1) * intervalMs;
  }

  static List<Map<String, dynamic>> _mergeCs2OfflinePoints(
    Object? previous,
    List<Map<String, dynamic>> incoming, {
    required int maxPoints,
  }) {
    final merged = <String, Map<String, dynamic>>{};
    if (previous is List) {
      for (final point in previous.whereType<Map>()) {
        final copy = Map<String, dynamic>.from(point);
        final key = '${copy['marketHashName']}|${copy['observedAtMs']}';
        merged[key] = copy;
      }
    }
    for (final point in incoming) {
      final key = '${point['marketHashName']}|${point['observedAtMs']}';
      merged[key] = point;
    }
    final values = merged.values.toList()
      ..sort((a, b) => ((a['observedAtMs'] as num?)?.toInt() ?? 0)
          .compareTo((b['observedAtMs'] as num?)?.toInt() ?? 0));
    return values.length <= maxPoints
        ? values
        : values.sublist(values.length - maxPoints);
  }

  /// Sends one validated query to the operator's private SearXNG service.
  Future<Response> _webSearch(Request request, StoredUser user) async {
    final base = WebSearch.configuredBase(config.searxngUrl);
    if (base == null) {
      return errorResponse(503, 'not_configured', 'Web search is not configured on this server.');
    }
    Map<String, dynamic> body;
    try {
      body = await _readJson(request);
    } on FormatException {
      return errorResponse(400, 'bad_request', 'Malformed search request.');
    }
    final query = body['query'];
    if (query is! String || query.trim().isEmpty || query.length > 200) {
      return errorResponse(400, 'bad_request', 'query must contain 1-200 characters.');
    }
    final limit = webSearchWeeklyLimitForPlan(user.planId);
    if (!await aiUsage.consumeWebSearch(user.id, limit)) {
      return errorResponse(
        429,
        'usage_limit',
        "You've used all $limit web searches for this rolling week.",
      );
    }
    final search = WebSearch(base);
    try {
      return jsonResponse(200, {'results': await search.search(query.trim())});
    } catch (_) {
      return errorResponse(502, 'upstream_error', 'Web search is temporarily unavailable.');
    } finally {
      search.close();
    }
  }

  /// A Steam app id has no meaning to IsThereAnyDeal — it identifies games by
  /// its own id, resolved once here and then cached client-side.
  Future<Response> _itadLookupProxy(Request request, StoredUser user) async {
    if (!config.itadKeyConfigured) {
      return errorResponse(404, 'not_configured',
          'No server-wide IsThereAnyDeal key is configured.');
    }
    final appId = int.tryParse(request.url.queryParameters['appid'] ?? '');
    if (appId == null) {
      return errorResponse(400, 'bad_request', 'appid must be a Steam app id.');
    }
    return _forwardToItad(
      Uri.https('api.isthereanydeal.com', '/games/lookup/v1', {
        'key': config.itadApiKey,
        'appid': '$appId',
      }),
    );
  }

  /// Every Steam price change IsThereAnyDeal has on file for one game.
  Future<Response> _itadHistoryProxy(Request request, StoredUser user) async {
    if (!config.itadKeyConfigured) {
      return errorResponse(404, 'not_configured',
          'No server-wide IsThereAnyDeal key is configured.');
    }
    final id = request.url.queryParameters['id'] ?? '';
    if (!_itadIdPattern.hasMatch(id)) {
      return errorResponse(
          400, 'bad_request', 'id must be an IsThereAnyDeal game id.');
    }
    return _forwardToItad(
      Uri.https('api.isthereanydeal.com', '/games/history/v2', {
        'key': config.itadApiKey,
        'id': id,
        'country': _sanitizeCountry(request.url.queryParameters['country']),
      }),
    );
  }

  /// Current price and all-time low for up to a handful of games at once.
  Future<Response> _itadOverviewProxy(Request request, StoredUser user) async {
    if (!config.itadKeyConfigured) {
      return errorResponse(404, 'not_configured',
          'No server-wide IsThereAnyDeal key is configured.');
    }
    Object? body;
    try {
      final raw = await _readCappedString(request, _maxJsonBody);
      if (raw == null) {
        return errorResponse(413, 'too_large', 'Request body too large.');
      }
      body = jsonDecode(raw);
    } catch (_) {
      return errorResponse(400, 'bad_request', 'Malformed request body.');
    }
    // Kept narrow on purpose: this exists to answer "what does this one game
    // cost", not to become a general-purpose batch passthrough to ITAD.
    if (body is! List ||
        body.isEmpty ||
        body.length > 5 ||
        body.any((e) => e is! String || !_itadIdPattern.hasMatch(e))) {
      return errorResponse(400, 'bad_request',
          'Body must be a JSON array of 1-5 IsThereAnyDeal game ids.');
    }
    return _forwardToItad(
      Uri.https('api.isthereanydeal.com', '/games/overview/v2', {
        'key': config.itadApiKey,
        'country': _sanitizeCountry(request.url.queryParameters['country']),
      }),
      body: jsonEncode(body),
    );
  }

  static final _itadIdPattern = RegExp(r'^[0-9a-fA-F-]{8,40}$');

  String _sanitizeCountry(String? raw) {
    final upper = (raw ?? 'US').toUpperCase();
    return RegExp(r'^[A-Z]{2}$').hasMatch(upper) ? upper : 'US';
  }

  /// Shared GET/POST forwarder for the three ITAD proxy endpoints above:
  /// same upstream host, same timeout, same "pass the status and body
  /// straight through" behaviour as the AI chat proxies. IsThereAnyDeal's
  /// response shape is untouched, so the client's existing parsing keeps
  /// working unchanged — only the URL and the (now server-held) key moved.
  Future<Response> _forwardToItad(Uri upstream, {String? body}) async {
    final httpClient = HttpClient();
    try {
      final upstreamRequest = body == null
          ? await httpClient.getUrl(upstream)
          : await httpClient.postUrl(upstream);
      if (body != null) {
        upstreamRequest.headers.contentType = ContentType.json;
        upstreamRequest.write(body);
      }
      final upstreamResponse =
          await upstreamRequest.close().timeout(const Duration(seconds: 30));
      final responseBody =
          await upstreamResponse.transform(utf8.decoder).join();
      return Response(upstreamResponse.statusCode,
          body: responseBody, headers: {'Content-Type': 'application/json'});
    } catch (e) {
      return errorResponse(
          502, 'upstream_error', 'Could not reach IsThereAnyDeal.');
    } finally {
      httpClient.close();
    }
  }

  /// Proxies a stateless chat-completion request to Mistral using the
  /// operator-configured LUMA_MISTRAL_API_KEY, so signed-in users can chat
  /// through the shared key without it ever being sent to any client — only
  /// the caller's own bearer token (already required by [_requireAuth])
  /// leaves their device. The request body is forwarded to Mistral almost
  /// unchanged except that hosted agent routing is stripped and `max_tokens`
  /// is clamped. Mistral's hosted Agents API is outside its ZDR coverage.
  /// The one model Luma Support runs on. The app has only ever asked for
  /// this one.
  static const kSupportMistralModel = 'mistral-small-latest';

  /// Each user's latest counted Luma Support turn, and how many tool
  /// follow-up calls it has made since.
  final Map<String, ({int atMs, int followUps})> _supportTurns = {};
  static const _supportTurnWindow = Duration(minutes: 5);
  static const _supportFollowUpsPerTurn = 8;

  /// Building or editing a Word, PowerPoint or Excel file takes a create,
  /// several edits and a check, so those turns get more follow-ups and more
  /// time. Each follow-up resends the conversation to mistral-small, so a
  /// full document turn costs a few cents at most; the daily message cap
  /// still bounds how many such turns there are.
  static const _supportOfficeTurnWindow = Duration(minutes: 10);
  static const _supportOfficeFollowUpsPerTurn = 24;

  /// A call that doesn't end with a user message is a tool follow-up, so it
  /// is free — but only a few of them, shortly after a turn that counted.
  bool _supportFollowUpAllowed(String userId, {bool officeTurn = false}) {
    final turn = _supportTurns[userId];
    final now = DateTime.now().millisecondsSinceEpoch;
    final window =
        officeTurn ? _supportOfficeTurnWindow : _supportTurnWindow;
    final limit =
        officeTurn ? _supportOfficeFollowUpsPerTurn : _supportFollowUpsPerTurn;
    if (turn == null ||
        now - turn.atMs > window.inMilliseconds ||
        turn.followUps >= limit) {
      return false;
    }
    _supportTurns[userId] = (atMs: turn.atMs, followUps: turn.followUps + 1);
    return true;
  }

  Future<Response> _mistralChatProxy(Request request, StoredUser user) async {
    if (!config.mistralKeyConfigured) {
      return errorResponse(404, 'not_configured',
          'No server-wide Mistral API key is configured.');
    }
    Map<String, dynamic> body;
    try {
      body = await _readJson(request, maxBytes: assistantChatBodyLimit(user.planId));
    } on FormatException {
      return errorResponse(400, 'bad_request', 'Malformed request.');
    }
    if (body['messages'] is! List) {
      return errorResponse(400, 'bad_request', 'messages is required.');
    }
    if (!assistantFilesAllowed(user.planId)) {
      stripAssistantFileTools(body);
      if (assistantRequestUsesFiles(body)) {
        return errorResponse(403, 'plan_required', assistantFilePlanMessage);
      }
    }
    if (assistantRequestHasImages(body)) {
      return errorResponse(400, 'unsupported_attachment', 'Luma Support accepts text files only.');
    }
    // One "support message" = one user turn. A single turn can trigger
    // several upstream calls when the model uses tools (the follow-up calls
    // end with a 'tool' role message), so only calls that end with a fresh
    // user message are counted — and a follow-up is only accepted inside a
    // turn that was, see [_supportFollowUpAllowed]. Otherwise ending the
    // array with an assistant or tool message would skip the daily cap.
    final messages = body['messages'] as List;
    final lastMessage = messages.isNotEmpty && messages.last is Map
        ? messages.last as Map
        : null;
    final isNewUserTurn = lastMessage?['role'] == 'user';
    if (isNewUserTurn &&
        aiUsage.supportMessagesUsed(user.id) >= kSupportMessagesPerDay) {
      return errorResponse(
          429,
          'usage_limit',
          "You've used all $kSupportMessagesPerDay Luma Support messages for "
              'today — more tomorrow.');
    }
    if (!isNewUserTurn &&
        !_supportFollowUpAllowed(user.id,
            officeTurn: assistantFilesAllowed(user.planId) &&
                assistantRequestEditsOfficeFiles(body))) {
      return errorResponse(
          429,
          'usage_limit',
          'Send a new message to keep talking to Luma Support.');
    }
    final maxTokensRaw = body['max_tokens'];
    // The model is the server's choice, not the client's: any Mistral model
    // would otherwise be billable to the operator's key, large and
    // reasoning tiers included.
    final upstreamBody = {
      ...allowedAiFields(body),
      'model': kSupportMistralModel,
      'max_tokens': (maxTokensRaw is int ? maxTokensRaw : 1024).clamp(1, 4096),
    };
    const route = AiModeRoute(AiUpstream.mistral, kSupportMistralModel);

    try {
      final reply = await _openAiChatReply(
        route,
        upstreamBody,
        stream: body['stream'] == true,
        timeout: const Duration(seconds: 30),
      );
      if (reply.status != 200) return reply.toResponse();
      return await reply.toResponse(onComplete: (responseBody) async {
        if (isNewUserTurn) {
          await aiUsage.recordSupportMessage(user.id);
          _supportTurns[user.id] = (
            atMs: DateTime.now().millisecondsSinceEpoch,
            followUps: 0,
          );
        }
        await _logAiCall(user, 'Luma Support', route, responseBody);
      });
    } catch (e) {
      return errorResponse(502, 'upstream_error', 'Could not reach Mistral.');
    }
  }

  // ---- Handlers: account & sync -------------------------------------------

  Response _accountInfo(Request request, StoredUser user) {
    final collections = store.collectionsByUser[user.id] ?? const {};
    return jsonResponse(200, {
      'email': user.email,
      'usedBytes': store.usedBytes(user.id),
      'quotaBytes': user.quotaBytes,
      'planId': user.planId,
      // Plugins that can't be downloaded, only granted from the dashboard's
      // Users tab. The app shows each one in the nav rail while it is here.
      'grantedPlugins': [
        if (teamBoard.roleOf(user.id) != null) 'team-clipboard',
      ],
      // Ids only ('google', 'github') — never the provider-side subject.
      'linkedProviders': user.oauthSubjects.keys.toList()..sort(),
      // The client mirrors this into its own server-access gate: an account
      // that is back to 'pending' stops talking to the server until it is
      // approved again (see ServerAccessGate in the app).
      'status': user.status,
      // Set by an admin from the dashboard. The app turns this into a
      // blocking "choose a new password" screen; until then this device keeps
      // working, which is what lets it re-seal the snapshots under the new
      // key (see _resetPassword).
      'passwordResetRequired': user.passwordResetRequired,
      // The recovery key sealed under this account's encryption key, so a
      // signed-in device can re-seal the recovery envelope when the password
      // changes (see _setRecovery). Null when none is set up.
      'recoveryKeyBox': user.recoveryKeyBox,
      // The account's latest data-deletion request (see
      // _requestAccountDeletion), or null. Rides along here rather than on its
      // own endpoint so the app learns about a decision on the sync it was
      // already doing.
      'deletionRequest': () {
        final latest = store.latestDeletionRequestFor(user.id);
        return latest == null ? null : _deletionRequestJson(latest);
      }(),
      'collections': collections.values.map((m) => m.toJson()).toList(),
    });
  }

  Future<Response> _getBlob(Request request, StoredUser user) async {
    final name = request.params['collection']!;
    if (!collectionPattern.hasMatch(name)) {
      return errorResponse(400, 'bad_collection', 'Invalid collection name.');
    }
    final meta = store.collectionsByUser[user.id]?[name];
    final bytes = meta == null ? null : await store.readBlob(user.id, name);
    if (meta == null || bytes == null) {
      return errorResponse(404, 'not_found', 'No data for this collection.');
    }
    return Response(200, body: bytes, headers: {
      'Content-Type': 'application/octet-stream',
      'X-Version': '${meta.version}',
      'X-Payload-Saved-At': '${meta.payloadSavedAtMs}',
    });
  }

  Future<Response> _putBlob(Request request, StoredUser user) async {
    final name = request.params['collection']!;
    if (!collectionPattern.hasMatch(name)) {
      return errorResponse(400, 'bad_collection', 'Invalid collection name.');
    }
    final baseVersion =
        int.tryParse(request.headers['x-base-version'] ?? '') ?? -1;
    final savedAtMs =
        int.tryParse(request.headers['x-payload-saved-at'] ?? '') ??
            DateTime.now().millisecondsSinceEpoch;
    if (baseVersion < 0) {
      return errorResponse(
          400, 'bad_version', 'X-Base-Version header required.');
    }

    // Read the body with a hard cap so oversized uploads cannot exhaust RAM.
    // The cap is the smaller of the global per-upload limit and what this
    // user's quota could possibly accept (replacing their existing blob), so
    // a 5 MB-quota account can't buffer 256 MB into memory per request. The
    // authoritative quota check still happens under the lock below.
    final existingSize = store.collectionsByUser[user.id]?[name]?.size ?? 0;
    final quotaHeadroom =
        user.quotaBytes - store.usedBytes(user.id) + existingSize;
    final cap = quotaHeadroom < config.maxBlobBytes
        ? quotaHeadroom
        : config.maxBlobBytes;
    if (cap <= 0) {
      return errorResponse(413, 'quota_exceeded',
          'Storage quota exceeded (${user.quotaBytes} bytes).');
    }
    final declared = request.contentLength ?? -1;
    if (declared > cap) {
      return errorResponse(413, 'blob_too_large',
          'Snapshot exceeds the allowed upload size of $cap bytes.');
    }
    final builder = BytesBuilder(copy: false);
    await for (final chunk in request.read()) {
      builder.add(chunk);
      if (builder.length > cap) {
        return errorResponse(413, 'blob_too_large',
            'Snapshot exceeds the allowed upload size of $cap bytes.');
      }
    }
    final bytes = builder.takeBytes();
    if (bytes.isEmpty) {
      return errorResponse(400, 'empty_body', 'Empty snapshot rejected.');
    }

    return store.lock.synchronized(() async {
      final perUser = store.collectionsByUser.putIfAbsent(user.id, () => {});
      final existing = perUser[name];
      final currentVersion = existing?.version ?? 0;

      if (baseVersion != currentVersion) {
        return errorResponse(
            409, 'version_conflict', 'Server has a newer snapshot.',
            extra: {
              'version': currentVersion,
              'payloadSavedAtMs': existing?.payloadSavedAtMs ?? 0,
            });
      }

      final newUsed =
          store.usedBytes(user.id) - (existing?.size ?? 0) + bytes.length;
      if (newUsed > user.quotaBytes) {
        return errorResponse(413, 'quota_exceeded',
            'Storage quota exceeded (${user.quotaBytes} bytes).',
            extra: {
              'usedBytes': store.usedBytes(user.id),
              'quotaBytes': user.quotaBytes,
            });
      }

      await store.writeBlob(user.id, name, bytes);
      final now = DateTime.now().millisecondsSinceEpoch;
      final meta = existing ??
          CollectionMeta(
              name: name,
              version: 0,
              size: 0,
              payloadSavedAtMs: 0,
              updatedAtMs: 0);
      meta
        ..version = currentVersion + 1
        ..size = bytes.length
        ..payloadSavedAtMs = savedAtMs
        ..updatedAtMs = now;
      perUser[name] = meta;
      await store.saveCollections();

      return jsonResponse(200, {
        'version': meta.version,
        'usedBytes': store.usedBytes(user.id),
        'quotaBytes': user.quotaBytes,
      });
    });
  }

  Future<Response> _deleteBlobHandler(Request request, StoredUser user) async {
    final name = request.params['collection']!;
    if (!collectionPattern.hasMatch(name)) {
      return errorResponse(400, 'bad_collection', 'Invalid collection name.');
    }
    return store.lock.synchronized(() async {
      store.collectionsByUser[user.id]?.remove(name);
      await store.deleteBlob(user.id, name);
      await store.saveCollections();
      return jsonResponse(200, {
        'ok': true,
        'usedBytes': store.usedBytes(user.id),
        'quotaBytes': user.quotaBytes,
      });
    });
  }

  // ---- Handlers: AI model leaderboard --------------------------------------

  /// The whole model catalogue plus the news rail, in one response.
  ///
  /// Public data — identical for every account and carrying nothing a user
  /// typed — so unlike the sync collections it is served in the clear, the
  /// same way the recipe catalogue is. It is still behind [_requireAuth]: the
  /// app may not talk to a luma server at all before its account is approved
  /// (see lib/sync/server_access.dart), and this endpoint is no exception.
  ///
  /// The payload is a few hundred kilobytes and changes only when the
  /// operator refreshes it, so it is served with an ETag and the app sends it
  /// back as `If-None-Match` — a client that is already current pays for a
  /// 304 and nothing else.
  Response _listAiModels(Request request, StoredUser user) {
    final etag = aiCatalog.etag;
    if (request.headers['if-none-match'] == etag) {
      return Response.notModified(headers: {'ETag': etag});
    }
    return Response(
      200,
      body: jsonEncode(aiCatalog.toJson()),
      headers: {
        'Content-Type': 'application/json',
        'ETag': etag,
        // Must revalidate rather than sit in a cache: a refresh should reach
        // devices on their next launch, not whenever a TTL happens to lapse.
        'Cache-Control': 'no-cache',
      },
    );
  }

  /// The benchmark roster: which scenes exist, how big they are and what hash
  /// the client should expect. Public data like the model catalogue, served in
  /// the clear but still behind [_requireAuth] — the app may not talk to a
  /// luma server at all before its account is approved.
  ///
  /// Scenes used to ship inside the app bundle, where megabytes of HTML made
  /// every install bigger. They live here now; the app downloads each scene
  /// on demand and caches it on disk.
  Future<Response> _listAiBenchmarks(Request request, StoredUser user) async {
    final manifest = await aiBenchmarks.manifestEncoded();
    if (request.headers['if-none-match'] == manifest.etag) {
      return Response.notModified(headers: {'ETag': manifest.etag});
    }
    return Response(
      200,
      body: manifest.encoded,
      headers: {
        'Content-Type': 'application/json',
        'ETag': manifest.etag,
        'Cache-Control': 'no-cache',
      },
    );
  }

  /// One benchmark scene as self-contained HTML. The client verifies the
  /// SHA-256 from the manifest before pointing a WebView at it.
  Future<Response> _getAiBenchmarkScene(
      Request request, StoredUser user) async {
    final id = request.params['id']!;
    if (!AiBenchmarkStore.idPattern.hasMatch(id)) {
      return errorResponse(400, 'bad_benchmark_id', 'Invalid benchmark id.');
    }
    final scene = await aiBenchmarks.readScene(id);
    if (scene == null) {
      return errorResponse(404, 'not_found', 'No such benchmark scene.');
    }
    if (request.headers['if-none-match'] == scene.etag) {
      return Response.notModified(headers: {'ETag': scene.etag});
    }
    return Response(200, body: scene.bytes, headers: {
      'Content-Type': 'text/html; charset=utf-8',
      'ETag': scene.etag,
      'Cache-Control': 'private, max-age=3600',
      'Content-Security-Policy': 'sandbox allow-scripts allow-pointer-lock; '
          "default-src * data: blob: 'unsafe-inline' 'unsafe-eval'; "
          "frame-ancestors 'none'",
    });
  }

  /// A scene's PNG preview for the model cards. Scenes without their own
  /// preview 404 here and the client falls back to the kind's generic artwork.
  Future<Response> _getAiBenchmarkPreview(
      Request request, StoredUser user) async {
    final raw = request.params['id']!;
    final wantWebp =
        raw.endsWith('.webp') || request.url.queryParameters['format'] == 'webp';
    final id = raw.endsWith('.webp')
        ? raw.substring(0, raw.length - 5)
        : raw.endsWith('.png')
            ? raw.substring(0, raw.length - 4)
            : raw;
    if (!AiBenchmarkStore.idPattern.hasMatch(id)) {
      return errorResponse(400, 'bad_benchmark_id', 'Invalid benchmark id.');
    }
    final preview = await aiBenchmarks.readPreviewImage(id, webp: wantWebp);
    if (preview == null) {
      return errorResponse(404, 'not_found', 'No preview for this benchmark.');
    }
    if (request.headers['if-none-match'] == preview.etag) {
      return Response.notModified(headers: {
        'ETag': preview.etag,
        'Cache-Control': 'private, max-age=86400',
      });
    }
    return Response(200, body: preview.bytes, headers: {
      'Content-Type': preview.contentType,
      'ETag': preview.etag,
      'Cache-Control': 'private, max-age=86400',
    });
  }

  /// Generic tile artwork (see `AiBenchmarkStore.fallbackPreviews`), e.g. the
  /// Pagoda tile image. Only files actually present in the previews directory
  /// are served.
  Future<Response> _getAiBenchmarkFallback(
      Request request, StoredUser user) async {
    final raw = request.params['file']!;
    final wantWebp =
        raw.endsWith('.webp') || request.url.queryParameters['format'] == 'webp';
    final file = raw.endsWith('.webp')
        ? '${raw.substring(0, raw.length - 5)}.png'
        : raw;
    final fallback =
        await aiBenchmarks.readFallbackImage(file, webp: wantWebp);
    if (fallback == null) {
      return errorResponse(404, 'not_found', 'No such artwork file.');
    }
    if (request.headers['if-none-match'] == fallback.etag) {
      return Response.notModified(headers: {
        'ETag': fallback.etag,
        'Cache-Control': 'private, max-age=86400',
      });
    }
    return Response(200, body: fallback.bytes, headers: {
      'Content-Type': fallback.contentType,
      'ETag': fallback.etag,
      'Cache-Control': 'private, max-age=86400',
    });
  }

  /// Rebuilds the catalogue from OpenRouter, Artificial Analysis and Hugging
  /// Face, and re-polls the news feeds.
  ///
  /// A full refresh takes a minute or two — far longer than a dashboard
  /// request should hold a connection open — so this starts the job and
  /// returns immediately; the dashboard follows it through
  /// [_adminAiModelsStatus]. Only one may run at a time, since two concurrent
  /// refreshes would interleave writes to the same store.
  Future<Response> _adminAiModelsRefresh(Request request) async {
    if (aiCatalog.status.running) {
      return errorResponse(409, 'refresh_running',
          'A catalogue refresh is already in progress.');
    }
    unawaited(refreshAiCatalog(
      aiCatalog,
      artificialAnalysisKey: config.artificialAnalysisKey,
    ));
    return jsonResponse(202, {'started': true});
  }

  Response _adminAiModelsStatus(Request request) => jsonResponse(200, {
        'status': aiCatalog.status.toJson(),
        'modelCount': aiCatalog.modelCount,
        'newsCount': aiCatalog.news.length,
        'refreshedAtMs': aiCatalog.refreshedAtMs,
        // Drives the dashboard's "reasoning column needs a key" hint, so an
        // operator can tell a missing key from a broken upstream.
        'artificialAnalysisConfigured': config.artificialAnalysisConfigured,
      });

  /// Starts a banner render: `?mode=missing` (the default) for scenes
  /// without a banner, `?mode=all` to re-render every one, `?mode=selected`
  /// with a JSON body `{"ids": [...]}` for the scenes picked in the
  /// catalog. Like the model refresh it can take a long while (a minute or
  /// two per scene), so this only launches the job; the dashboard follows
  /// it via [_adminBannersStatus].
  Future<Response> _adminBannersRender(Request request) async {
    final mode = switch (request.url.queryParameters['mode']) {
      'all' => PreviewRenderMode.all,
      'selected' => PreviewRenderMode.selected,
      _ => PreviewRenderMode.missing,
    };
    List<String>? only;
    if (mode == PreviewRenderMode.selected) {
      final ids = (await _readJson(request))['ids'];
      only = ids is List
          ? [
              for (final id in ids)
                if (id is String && AiBenchmarkStore.idPattern.hasMatch(id)) id,
            ]
          : const [];
      if (only.isEmpty) {
        return errorResponse(400, 'no_scenes', 'Pick at least one scene.');
      }
      // Picked scenes are always accepted: they wait behind a running job
      // rather than bouncing, and a repair in flight doesn't block them
      // (repairs queue their own banners the same way).
      final queued = await previewRenders.enqueue(only);
      if (queued == null || queued == 'queued') {
        return jsonResponse(202, {
          'started': queued == null,
          'queued': queued == 'queued',
          'count': queued == null
              ? previewRenders.status.items.length
              : previewRenders.status.queued.length,
        });
      }
      if (previewRenders.status.error == queued) {
        return errorResponse(503, 'renderer_unavailable', queued);
      }
      return jsonResponse(200, {'started': false, 'message': queued});
    }
    if (benchmarkRepairStarting ||
        benchmarkRepairAll.running ||
        benchmarkRepairJobs.values.any((j) => j.state == 'running')) {
      return errorResponse(
          409, 'repair_running', 'Wait for the requested repair to finish.');
    }
    if (previewRenders.status.running) {
      return errorResponse(
          409, 'render_running', 'A banner render is already running.');
    }
    final problem = await previewRenders.start(mode, only: only);
    if (problem == null) {
      return jsonResponse(202, {
        'started': true,
        'count': previewRenders.status.items.length,
      });
    }
    if (previewRenders.status.error == problem) {
      return errorResponse(503, 'renderer_unavailable', problem);
    }
    return jsonResponse(200, {'started': false, 'message': problem});
  }

  Response _adminBannerSettings(Request request) => jsonResponse(200, {
        'workers': previewRenders.workers,
        'min': kMinPreviewWorkers,
        'max': kMaxPreviewWorkers,
        'checks': previewRenders.checks,
        'checksMin': kMinRepairChecks,
        'checksMax': kMaxRepairChecks,
      });

  /// Saves the render worker count and how many repaired scenes are checked
  /// at once. Repair workers are set per repair model, in the repair
  /// settings.
  Future<Response> _adminBannerSettingsSave(Request request) async {
    if (!_sameOrigin(request)) {
      return errorResponse(403, 'bad_origin', 'Cross-origin request rejected.');
    }
    final body = await Api._readJson(request);
    final workers = body['workers'];
    if (workers is! int || !PreviewRenderService.validWorkers(workers)) {
      return errorResponse(400, 'bad_workers',
          'Workers must be a whole number from $kMinPreviewWorkers to $kMaxPreviewWorkers.');
    }
    final checks = body['checks'];
    if (checks != null &&
        (checks is! int || !PreviewRenderService.validChecks(checks))) {
      return errorResponse(400, 'bad_checks',
          'Repair checks must be a whole number from $kMinRepairChecks to $kMaxRepairChecks.');
    }
    await previewRenders.setWorkers(workers);
    if (checks is int) await previewRenders.setChecks(checks);
    return jsonResponse(200, {
      'workers': previewRenders.workers,
      'checks': previewRenders.checks,
      'running': previewRenders.status.running,
    });
  }

  Response _adminBannersStop(Request request) =>
      jsonResponse(200, {'stopped': previewRenders.stop()});

  Future<Response> _adminBannersStatus(Request request) async {
    // One coverage scan for the counts, the failure list and the repairable
    // count: each used to rescan every scene on disk, so one poll cost four
    // scans and everything waiting on this answer (a dismiss included)
    // waited for all of them.
    final coverage = await previewRenders.previewCoverage();
    final failures = await _bannerFailureList(coverage);
    return jsonResponse(200, {
      ...previewRenders.status.toJson(),
      'repairs': [for (final job in benchmarkRepairJobs.values) job.toJson()],
      'repairAll': benchmarkRepairAll.toJson(),
      'repairable': failures
          .where((f) =>
              f['repairable'] == true &&
              (f['error'] as String).trim().isNotEmpty)
          .length,
      'repairModel': switch (benchmarkRepairSettings.route) {
        final route? => {
            'upstream': route.upstream.label,
            'model': route.model,
            'maxCostUsd': benchmarkRepairSettings.maxCostUsd,
            'workers': benchmarkRepairSettings.repairWorkers,
          },
        null => null,
      },
      'repairModels': [
        for (final r in benchmarkRepairSettings.routes)
          {
            'upstream': r.route.upstream.label,
            'model': r.route.model,
            'workers': r.workers,
          }
      ],
      'sceneCount': coverage.length,
      'missingCount': coverage.where((c) => !c.hasPreview).length,
      'failures': failures,
    });
  }

  /// Every scene whose last banner render failed, newest first, with the
  /// model it belongs to: the dashboard's "Render problems" list. Survives
  /// the job that hit it and server restarts.
  Future<List<Map<String, dynamic>>> _bannerFailureList([
    List<({String id, bool hasPreview})>? coverage,
  ]) async {
    final records = coverage == null
        ? await previewRenders.failureRecords()
        : previewRenders
            .failureRecordsFor({for (final c in coverage) c.id});
    if (records.isEmpty) return const [];
    final entries = {
      for (final e in await aiBenchmarks.editableEntries(coverage: coverage))
        e['id']: e,
    };
    final list = [
      for (final r in records.entries)
        {
          'id': r.key,
          'model': entries[r.key]?['model'] ?? r.key,
          'kind': entries[r.key]?['kind'] ?? '',
          'repairable': r.value.sceneFault &&
              AiBenchmarkStore.rewritable(
                  AiBenchmarkStore.kindOfId(r.key) ?? 'cathedral'),
          ...r.value.toJson(),
        },
    ];
    list.sort((a, b) => (b['atMs'] as int).compareTo(a['atMs'] as int));
    return list;
  }

  /// A scene's current banner, so the dashboard can show what a render
  /// produced. The app's own preview route needs a user session, which the
  /// admin dashboard doesn't have.
  Future<Response> _adminBannerImage(Request request) async {
    final id = request.params['id']!;
    if (!AiBenchmarkStore.idPattern.hasMatch(id)) {
      return errorResponse(400, 'bad_benchmark_id', 'Invalid benchmark id.');
    }
    final preview = await aiBenchmarks.readPreview(id);
    if (preview == null) {
      return errorResponse(404, 'not_found', 'No banner for this scene.');
    }
    return Response(200, body: preview.bytes, headers: {
      'Content-Type': 'image/png',
      'Cache-Control': 'no-store',
    });
  }

  /// Every scene for the dashboard's banner catalog.
  Future<Response> _adminBannersCatalog(Request request) async {
    final failures = await previewRenders.failureRecords();
    return jsonResponse(200, {
      'scenes': [
        for (final scene in await aiBenchmarks.bannerCatalog())
          {
            ...scene,
            if (failures[scene['id']] case final failure?)
              'renderError': failure.toJson(),
          },
      ],
    });
  }

  /// A scene for the framing editor, with the shot control's interactive
  /// half inlined ahead of the scene's own scripts.
  ///
  /// Scenes are model-written HTML, so the page gets a CSP `sandbox`: it
  /// runs in an opaque origin, never the dashboard's, and can neither read
  /// the admin cookie nor call admin routes. The editor talks to it only
  /// over postMessage. Scenes load three.js from CDNs, hence the otherwise
  /// open policy.
  Future<Response> _adminBannerScene(Request request) async {
    final id = request.params['id']!;
    final scene = await aiBenchmarks.readScene(id);
    if (scene == null ||
        id.startsWith('cathedral_') ||
        id.startsWith('${kAssetBlender}_')) {
      return errorResponse(404, 'not_found', 'No framable scene with that id.');
    }
    final script = await previewRenders.editorScript();
    if (script == null) {
      return errorResponse(503, 'renderer_unavailable',
          'The render tool (shot_control.mjs) is not installed here.');
    }
    final html = utf8.decode(scene.bytes, allowMalformed: true);
    final tag = '<script>${script.replaceAll('</script', r'<\/script')}'
        '</script>';
    final head = RegExp(r'<head[^>]*>', caseSensitive: false).firstMatch(html);
    final body = head != null
        ? html.replaceRange(head.end, head.end, tag)
        : '$tag$html';
    return Response(200, body: body, headers: {
      'Content-Type': 'text/html; charset=utf-8',
      'Content-Security-Policy': 'sandbox allow-scripts allow-pointer-lock; '
          "default-src * data: blob: 'unsafe-inline' 'unsafe-eval'; "
          "frame-ancestors 'self'",
    });
  }

  Future<Response> _adminBannerFramingGet(Request request) async {
    final id = request.params['id']!;
    return jsonResponse(200, {'framing': await aiBenchmarks.readFraming(id)});
  }

  /// Saves the camera the operator set up in the framing editor and
  /// re-renders that scene's banner with it — right away, or after the
  /// running job.
  Future<Response> _adminBannerFramingSave(Request request) async {
    final id = request.params['id']!;
    final pose = AiBenchmarkStore.cleanFraming(await _readJson(request));
    if (pose == null) {
      return errorResponse(400, 'bad_framing', 'That is not a camera pose.');
    }
    if (await aiBenchmarks.readScene(id) == null ||
        !await aiBenchmarks.writeFraming(id, pose)) {
      return errorResponse(404, 'not_found', 'No framable scene with that id.');
    }
    final render = await previewRenders.enqueue([id]);
    return jsonResponse(200, {
      'saved': true,
      'render': render == null
          ? 'started'
          : render == 'queued'
              ? 'queued'
              : 'failed',
      if (render != null && render != 'queued') 'message': render,
    });
  }

  /// What the upload dialog needs to know up front: whether uploads will
  /// also reach GitHub, and where.
  Future<Response> _adminBenchmarkUploadStatus(Request request) async =>
      jsonResponse(200, {
        'github': benchmarkGithub.enabled,
        if (benchmarkGithub.setupProblem case final problem?) 'problem': problem,
        'repo': benchmarkGithub.repo,
        'branch': benchmarkGithub.branch,
        'maxBytes': AiBenchmarkStore.maxUploadBytes,
      });

  /// The last pull from the benchmarks repository, for the scenes card.
  Future<Response> _adminBenchmarkPullStatus(Request request) async =>
      jsonResponse(200, {
        'enabled': benchmarkGithub.enabled,
        if (benchmarkGithub.setupProblem case final problem?) 'problem': problem,
        'repo': benchmarkGithub.repo,
        'running': benchmarkRepoSync.running,
        if (benchmarkRepoSync.last case final last?) 'last': last.toJson(),
      });

  /// "Pull from GitHub": the same pull the timer runs, right now.
  Future<Response> _adminBenchmarkPull(Request request) async {
    if (!_sameOrigin(request)) {
      return errorResponse(403, 'bad_origin', 'Cross-origin request rejected.');
    }
    if (benchmarkGithub.setupProblem case final problem?) {
      return errorResponse(409, 'github_off', problem);
    }
    final result = await pullBenchmarkRepo();
    return jsonResponse(200, {'last': result.toJson()});
  }

  /// "Add to manifest": lists scene files the benchmarks repository has but
  /// its manifest.json does not (every one the last pull found, or the
  /// posted `ids`), then pulls them onto this server.
  Future<Response> _adminBenchmarkAddToManifest(Request request) async {
    if (!_sameOrigin(request)) {
      return errorResponse(403, 'bad_origin', 'Cross-origin request rejected.');
    }
    if (benchmarkGithub.setupProblem case final problem?) {
      return errorResponse(409, 'github_off', problem);
    }
    List<String> ids;
    try {
      final text = await _readCappedString(request, 256 * 1024) ?? '';
      final body = text.trim().isEmpty ? null : jsonDecode(text);
      final posted = body is Map ? body['ids'] : null;
      ids = posted is List
          ? posted.whereType<String>().toList()
          : [...?benchmarkRepoSync.last?.unlisted];
    } on FormatException {
      return errorResponse(400, 'bad_request', 'Send JSON: {"ids": [...]}.');
    }
    if (ids.isEmpty) {
      return errorResponse(
          400, 'bad_request', 'No scenes are waiting for manifest.json.');
    }
    if (ids.length > 500) {
      return errorResponse(400, 'bad_request', 'At most 500 scenes at once.');
    }
    final ({List<String> added, Map<String, String> skipped, String? commitUrl})
        result;
    try {
      result = await benchmarkRepoSync.addToManifest(ids);
    } catch (e) {
      return errorResponse(502, 'github_failed', '$e');
    }
    final pull = result.added.isEmpty
        ? benchmarkRepoSync.last
        : await pullBenchmarkRepo(fresh: true);
    return jsonResponse(200, {
      'added': result.added,
      'skipped': result.skipped,
      if (result.commitUrl case final url?) 'commitUrl': url,
      if (pull != null) 'last': pull.toJson(),
    });
  }

  /// Every test with its roster fields, for the dashboard's edit picker.
  Future<Response> _adminBenchmarkEntries(Request request) async =>
      jsonResponse(200, {'entries': await aiBenchmarks.editableEntries()});

  /// Raw-body scene upload (no multipart, like the website editor's image
  /// upload): the roster fields travel in the query, the file in the body.
  /// The scene goes live on this server at once, is committed to the repo
  /// when a GitHub token is configured, and gets its banner rendered.
  Future<Response> _adminBenchmarkUpload(Request request) async {
    if (!_sameOrigin(request)) {
      return errorResponse(403, 'bad_origin', 'Cross-origin request rejected.');
    }
    final q = request.url.queryParameters;
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in request.read()) {
      bytes.add(chunk);
      if (bytes.length > AiBenchmarkStore.maxUploadBytes) {
        return errorResponse(413, 'too_large',
            'File too large (max ${AiBenchmarkStore.maxUploadBytes ~/ (1024 * 1024)} MB).');
      }
    }
    final kind = q['kind'] ?? '';
    final id = q['id'] ?? '';
    // No body: an edit of an existing entry's roster fields only.
    final taken = bytes.takeBytes();
    final List<int>? data;
    final Map<String, dynamic> entry;
    try {
      data = taken.isEmpty ? null : await aiBenchmarks.prepareScene(kind, taken);
      entry = await aiBenchmarks.saveUpload(
        kind: kind,
        id: id,
        model: q['model'] ?? '',
        vendor: q['vendor'] ?? '',
        description: q['description'] ?? '',
        bytes: data,
      );
      unawaited(logArenaUsage());
    } on ArgumentError catch (e) {
      return errorResponse(400, 'bad_upload', '${e.message}');
    } on DocumentRunnerUnavailable catch (e) {
      return errorResponse(503, 'documents', e.message);
    }
    return jsonResponse(200, {
      'saved': true,
      'id': id,
      'entry': entry,
      ...await _publishBenchmarkScene(entry, kind: kind, id: id, bytes: data),
    });
  }

  /// After a scene is saved: commits it to the repo when a GitHub token is
  /// set, and renders its banner. Shared by the upload dialog and "Add
  /// benchmark". Returns `github` (`off`/`committed`/`failed`) plus
  /// `commitUrl`, `githubError` and `render` when they apply.
  Future<Map<String, Object>> _publishBenchmarkScene(Map<String, dynamic> entry,
      {required String kind, required String id, List<int>? bytes}) async {
    var github = 'off';
    String? commitUrl;
    String? githubError;
    if (benchmarkGithub.enabled) {
      try {
        commitUrl = await benchmarkGithub.publish(
          entry: entry,
          fileName: '$id.${AiBenchmarkStore.extForKind(kind)}',
          bytes: bytes,
        );
        github = 'committed';
      } catch (e) {
        github = 'failed';
        githubError = '$e';
      }
    }

    String? render;
    // A new or replaced scene gets a fresh banner; an edit keeps its own.
    if (bytes != null || await aiBenchmarks.readPreview(id) == null) {
      final queued = await previewRenders.enqueue([id]);
      render = queued == null ? 'started' : queued;
    }
    return {
      'github': github,
      if (commitUrl != null) 'commitUrl': commitUrl,
      if (githubError != null) 'githubError': githubError,
      if (render != null) 'render': render,
    };
  }

  /// Back to automatic framing. Doesn't re-render; the catalog offers that.
  Future<Response> _adminBannerFramingDelete(Request request) async {
    final id = request.params['id']!;
    return jsonResponse(
        200, {'deleted': await aiBenchmarks.deleteFraming(id)});
  }

  // ---- Handlers: recipes ---------------------------------------------------

  static final RegExp _photoIdPattern = RegExp(r'^[a-z0-9_]{1,80}$');

  String _newRecipeId() =>
      randomBytes(12).map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  /// A public recipe's author display name: the local-part of their email,
  /// so the whole address isn't broadcast to everyone browsing the catalogue.
  static String _authorDisplay(String email) {
    final at = email.indexOf('@');
    return at > 0 ? email.substring(0, at) : email;
  }

  Map<String, dynamic> _recipeJson(PublicRecipe r, StoredUser viewer,
      {bool includeReviews = false}) {
    final summary = recipeStore.ratingSummary(r.id);
    final mine = recipeStore.reviewBy(r.id, viewer.id);
    return {
      'id': r.id,
      'authorName': _authorDisplay(r.authorEmail),
      'mine': r.authorId == viewer.id,
      'title': r.title,
      'description': r.description,
      'category': r.category,
      'servings': r.servings,
      'prepMinutes': r.prepMinutes,
      'cookMinutes': r.cookMinutes,
      'ingredients': jsonDecode(r.ingredients),
      'steps': jsonDecode(r.steps),
      'photoId': r.photoId,
      'createdAtMs': r.createdAtMs,
      'ratingCount': summary.count,
      'ratingAvg': summary.avg,
      'myRating': mine?.rating,
      if (includeReviews)
        'reviews': recipeStore
            .reviewsFor(r.id)
            .map((rv) => _reviewJson(rv, viewer))
            .toList(),
    };
  }

  Map<String, dynamic> _reviewJson(RecipeReview r, StoredUser viewer) => {
        'id': r.id,
        'authorName': _authorDisplay(r.userEmail),
        'mine': r.userId == viewer.id,
        'rating': r.rating,
        'text': r.text,
        'photoId': r.photoId,
        'createdAtMs': r.createdAtMs,
      };

  Response _listPublicRecipes(Request request, StoredUser user) =>
      jsonResponse(200, {
        'recipes':
            recipeStore.browse().map((r) => _recipeJson(r, user)).toList(),
      });

  Response _getPublicRecipe(Request request, StoredUser user) {
    final recipe = recipeStore.recipesById[request.params['id']];
    if (recipe == null)
      return errorResponse(404, 'not_found', 'Recipe not found.');
    return jsonResponse(200, _recipeJson(recipe, user, includeReviews: true));
  }

  /// Validates the shared recipe body used by publish + update. Returns either
  /// a normalised field record or a validation error.
  ({
    String title,
    String? description,
    String category,
    int servings,
    int prep,
    int cook,
    String ingredients,
    String steps
  })? _parseRecipeBody(Map<String, dynamic> body,
      {required void Function(Response) fail}) {
    final title = (body['title'] as String? ?? '').trim();
    if (title.isEmpty || title.length > 200) {
      fail(errorResponse(
          400, 'bad_title', 'A title of up to 200 characters is required.'));
      return null;
    }
    final descRaw = (body['description'] as String?)?.trim();
    if (descRaw != null && descRaw.length > 2000) {
      fail(errorResponse(400, 'bad_description', 'Description is too long.'));
      return null;
    }
    final category = (body['category'] as String? ?? 'Other').trim();
    if (category.length > 40) {
      fail(errorResponse(400, 'bad_category', 'Category is too long.'));
      return null;
    }
    int clampInt(dynamic v, int lo, int hi, int fallback) {
      final n = v is int ? v : (v is num ? v.toInt() : fallback);
      return n < lo ? lo : (n > hi ? hi : n);
    }

    final ingredientsRaw = body['ingredients'];
    final stepsRaw = body['steps'];
    if (ingredientsRaw is! List || stepsRaw is! List) {
      fail(errorResponse(
          400, 'bad_body', 'ingredients and steps must be lists.'));
      return null;
    }
    if (ingredientsRaw.length > 100 || stepsRaw.length > 100) {
      fail(errorResponse(400, 'too_many', 'Too many ingredients or steps.'));
      return null;
    }
    final ingredients = <Map<String, dynamic>>[];
    for (final i in ingredientsRaw) {
      if (i is! Map) continue;
      final name = (i['name'] as String? ?? '').trim();
      if (name.isEmpty || name.length > 120) continue;
      ingredients.add({
        'name': name,
        'amount': (i['amount'] as String? ?? '').trim(),
        'unit': (i['unit'] as String? ?? '').trim(),
      });
    }
    final steps = <String>[];
    for (final s in stepsRaw) {
      final text = (s is String ? s : '').trim();
      if (text.isEmpty || text.length > 1000) continue;
      steps.add(text);
    }
    final ingredientsJson = jsonEncode(ingredients);
    final stepsJson = jsonEncode(steps);
    if (ingredientsJson.length + stepsJson.length > 32 * 1024) {
      fail(errorResponse(400, 'too_large', 'Recipe body is too large.'));
      return null;
    }
    return (
      title: title,
      description: (descRaw == null || descRaw.isEmpty) ? null : descRaw,
      category: category.isEmpty ? 'Other' : category,
      servings: clampInt(body['servings'], 1, 999, 2),
      prep: clampInt(body['prepMinutes'], 0, 100000, 0),
      cook: clampInt(body['cookMinutes'], 0, 100000, 0),
      ingredients: ingredientsJson,
      steps: stepsJson,
    );
  }

  Future<Response> _publishRecipe(Request request, StoredUser user) async {
    final body = await _readJson(request);
    Response? error;
    final fields = _parseRecipeBody(body, fail: (r) => error = r);
    if (fields == null) return error!;
    return store.lock.synchronized(() async {
      final recipe = PublicRecipe(
        id: _newRecipeId(),
        authorId: user.id,
        authorEmail: user.email,
        title: fields.title,
        description: fields.description,
        category: fields.category,
        servings: fields.servings,
        prepMinutes: fields.prep,
        cookMinutes: fields.cook,
        ingredients: fields.ingredients,
        steps: fields.steps,
        createdAtMs: DateTime.now().millisecondsSinceEpoch,
      );
      recipeStore.recipesById[recipe.id] = recipe;
      await recipeStore.saveRecipes();
      return jsonResponse(201, _recipeJson(recipe, user));
    });
  }

  Future<Response> _updatePublicRecipe(Request request, StoredUser user) async {
    final recipe = recipeStore.recipesById[request.params['id']];
    if (recipe == null)
      return errorResponse(404, 'not_found', 'Recipe not found.');
    if (recipe.authorId != user.id) {
      return errorResponse(
          403, 'forbidden', 'You can only edit your own recipes.');
    }
    final body = await _readJson(request);
    Response? error;
    final fields = _parseRecipeBody(body, fail: (r) => error = r);
    if (fields == null) return error!;
    return store.lock.synchronized(() async {
      recipe
        ..title = fields.title
        ..description = fields.description
        ..category = fields.category
        ..servings = fields.servings
        ..prepMinutes = fields.prep
        ..cookMinutes = fields.cook
        ..ingredients = fields.ingredients
        ..steps = fields.steps
        ..updatedAtMs = DateTime.now().millisecondsSinceEpoch;
      await recipeStore.saveRecipes();
      return jsonResponse(200, _recipeJson(recipe, user, includeReviews: true));
    });
  }

  Future<Response> _deletePublicRecipe(Request request, StoredUser user) async {
    final recipe = recipeStore.recipesById[request.params['id']];
    if (recipe == null)
      return errorResponse(404, 'not_found', 'Recipe not found.');
    if (recipe.authorId != user.id) {
      return errorResponse(
          403, 'forbidden', 'You can only delete your own recipes.');
    }
    return store.lock.synchronized(() async {
      await recipeStore.deleteRecipe(recipe.id);
      return jsonResponse(200, {'ok': true});
    });
  }

  Response _listRecipeReviews(Request request, StoredUser user) {
    final recipe = recipeStore.recipesById[request.params['id']];
    if (recipe == null)
      return errorResponse(404, 'not_found', 'Recipe not found.');
    return jsonResponse(200, {
      'reviews': recipeStore
          .reviewsFor(recipe.id)
          .map((r) => _reviewJson(r, user))
          .toList(),
    });
  }

  /// Adds or updates the caller's review (one per recipe). Rating is required
  /// (1..5); text is optional.
  Future<Response> _putRecipeReview(Request request, StoredUser user) async {
    final recipe = recipeStore.recipesById[request.params['id']];
    if (recipe == null)
      return errorResponse(404, 'not_found', 'Recipe not found.');
    final body = await _readJson(request);
    final rating = body['rating'];
    if (rating is! int || rating < 1 || rating > 5) {
      return errorResponse(
          400, 'bad_rating', 'A rating from 1 to 5 is required.');
    }
    final text = (body['text'] as String? ?? '').trim();
    if (text.length > 2000) {
      return errorResponse(400, 'bad_text', 'Review text is too long.');
    }
    return store.lock.synchronized(() async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final existing = recipeStore.reviewBy(recipe.id, user.id);
      if (existing != null) {
        existing
          ..rating = rating
          ..text = text
          ..updatedAtMs = now;
      } else {
        recipeStore.reviewsByRecipeId.putIfAbsent(recipe.id, () => []).insert(
            0,
            RecipeReview(
              id: _newRecipeId(),
              recipeId: recipe.id,
              userId: user.id,
              userEmail: user.email,
              rating: rating,
              text: text,
              createdAtMs: now,
            ));
      }
      await recipeStore.saveReviews();
      return jsonResponse(200, _recipeJson(recipe, user, includeReviews: true));
    });
  }

  Future<Response> _deleteRecipeReview(Request request, StoredUser user) async {
    final recipe = recipeStore.recipesById[request.params['id']];
    if (recipe == null)
      return errorResponse(404, 'not_found', 'Recipe not found.');
    return store.lock.synchronized(() async {
      final list = recipeStore.reviewsByRecipeId[recipe.id];
      if (list != null) {
        final mine = list.where((r) => r.userId == user.id).toList();
        for (final r in mine) {
          await recipeStore.deleteMedia(r.photoId);
        }
        list.removeWhere((r) => r.userId == user.id);
        await recipeStore.saveReviews();
      }
      return jsonResponse(200, _recipeJson(recipe, user, includeReviews: true));
    });
  }

  Future<Response> _uploadRecipePhoto(Request request, StoredUser user) async {
    final recipe = recipeStore.recipesById[request.params['id']];
    if (recipe == null)
      return errorResponse(404, 'not_found', 'Recipe not found.');
    if (recipe.authorId != user.id) {
      return errorResponse(
          403, 'forbidden', 'You can only edit your own recipes.');
    }
    final bytes = await _readCappedBytes(request, RecipeStore.maxPhotoBytes);
    if (bytes == null) {
      return errorResponse(413, 'photo_too_large', 'That image is too large.');
    }
    return store.lock.synchronized(() async {
      final photoId = 'r_${recipe.id}';
      await recipeStore.writeMedia(photoId, bytes);
      recipe
        ..photoId = photoId
        ..updatedAtMs = DateTime.now().millisecondsSinceEpoch;
      await recipeStore.saveRecipes();
      return jsonResponse(200, {'photoId': photoId});
    });
  }

  Future<Response> _uploadReviewPhoto(Request request, StoredUser user) async {
    final recipe = recipeStore.recipesById[request.params['id']];
    if (recipe == null)
      return errorResponse(404, 'not_found', 'Recipe not found.');
    final review = recipeStore.reviewBy(recipe.id, user.id);
    if (review == null) {
      return errorResponse(
          404, 'no_review', 'Post your review before adding a photo.');
    }
    final bytes = await _readCappedBytes(request, RecipeStore.maxPhotoBytes);
    if (bytes == null) {
      return errorResponse(413, 'photo_too_large', 'That image is too large.');
    }
    return store.lock.synchronized(() async {
      final photoId = 'v_${review.id}';
      await recipeStore.writeMedia(photoId, bytes);
      review.photoId = photoId;
      await recipeStore.saveReviews();
      return jsonResponse(200, {'photoId': photoId});
    });
  }

  Future<Response> _getRecipeMedia(Request request, StoredUser user) async {
    final photoId = request.params['photoId']!;
    if (!_photoIdPattern.hasMatch(photoId)) {
      return errorResponse(400, 'bad_photo_id', 'Invalid photo id.');
    }
    final bytes = await recipeStore.readMedia(photoId);
    if (bytes == null) return errorResponse(404, 'not_found', 'No such photo.');
    return Response(200, body: bytes, headers: {
      'Content-Type': 'image/jpeg',
      'Cache-Control': 'private, max-age=86400',
    });
  }

  /// Streams a request body into memory with a hard cap, returning null if it
  /// exceeds [cap] (mirrors the streaming guard in [_putBlob]).
  Future<Uint8List?> _readCappedBytes(Request request, int cap) async {
    if ((request.contentLength ?? 0) > cap) return null;
    final builder = BytesBuilder(copy: false);
    await for (final chunk in request.read()) {
      builder.add(chunk);
      if (builder.length > cap) return null;
    }
    final bytes = builder.takeBytes();
    return bytes.isEmpty ? null : bytes;
  }

  /// [request]'s body as text, or null once it passes [cap] bytes. Use this
  /// instead of `readAsString()`, which buffers however much a client sends
  /// before anything gets to look at its size. A client that stops sending
  /// for [idleTimeout] also gets null, so a trickled body cannot hold the
  /// request open indefinitely.
  static Future<String?> _readCappedString(Request request, int cap,
      {Duration idleTimeout = const Duration(seconds: 20)}) async {
    if ((request.contentLength ?? 0) > cap) return null;
    final builder = BytesBuilder(copy: false);
    try {
      await for (final chunk in request.read().timeout(idleTimeout)) {
        builder.add(chunk);
        if (builder.length > cap) return null;
      }
    } on TimeoutException {
      return null;
    }
    return utf8.decode(builder.takeBytes(), allowMalformed: true);
  }

  // ---- Handlers: plugins ---------------------------------------------------

  /// Records one plugin install for the admin dashboard's "Plugins" tab (see
  /// Api._adminDashboard). Deliberately unauthenticated — plugins can be
  /// installed without a sync account — and just a best-effort counter, so a
  /// malformed or missing body is ignored rather than erroring the client's
  /// install flow.
  /// Records a plugin install for the dashboard's aggregate counter.
  /// Authenticated: the app only ever reaches a luma server once its account
  /// is approved, so anonymous stats pings no longer exist.
  Future<Response> _reportPluginDownload(
      Request request, StoredUser user) async {
    Map<String, dynamic> body;
    try {
      body = await _readJson(request);
    } on FormatException {
      return errorResponse(400, 'bad_request', 'Malformed request.');
    }
    final pluginId = body['pluginId'];
    if (pluginId is! String || !pluginIdPattern.hasMatch(pluginId)) {
      return errorResponse(400, 'bad_plugin_id', 'Invalid plugin id.');
    }
    final name = (body['name'] as String?)?.trim();
    final safeName =
        (name == null || name.isEmpty || name.length > 80) ? pluginId : name;

    return store.lock.synchronized(() async {
      await store.recordPluginDownload(pluginId, safeName);
      return jsonResponse(200, {'ok': true});
    });
  }

  // ---- Handlers: subway co-op ------------------------------------------------
  //
  // The server never simulates the game — it holds room membership and
  // whatever full-state JSON snapshot a member last pushed, so a room stays
  // joinable without its creator's client needing to stay online. See
  // subway_store.dart and subway_relay.dart for the persistence/relay split.

  static const _maxSubwayStateBytes = 4 * 1024 * 1024;
  static const _clockLeaseTtl = Duration(seconds: 12);

  /// Rooms one account may own, each up to [_maxSubwayStateBytes] on disk.
  static const kMaxSubwayRoomsPerOwner = 25;

  /// How long a room must have gone unplayed before a new one may replace it.
  static const _subwayRoomIdleAfter = Duration(days: 90);

  Future<Response> _createSubwayRoom(Request request, StoredUser user) async {
    return store.lock.synchronized(() async {
      final owned = subwayStore.roomsByCode.values
          .where((r) => r.ownerId == user.id)
          .toList();
      if (owned.length >= kMaxSubwayRoomsPerOwner) {
        int lastUsed(SubwayRoom r) => r.updatedAtMs ?? r.createdAtMs;
        final oldest =
            owned.reduce((a, b) => lastUsed(a) <= lastUsed(b) ? a : b);
        if (_nowMs - lastUsed(oldest) < _subwayRoomIdleAfter.inMilliseconds) {
          return errorResponse(409, 'too_many_rooms',
              'You already have $kMaxSubwayRoomsPerOwner co-op rooms. Join one of those instead.');
        }
        await subwayStore.deleteRoom(oldest.code);
      }
      final code = subwayStore.newRoomCode();
      final room = SubwayRoom(
        code: code,
        ownerId: user.id,
        createdAtMs: _nowMs,
        memberIds: {user.id},
      );
      subwayStore.roomsByCode[code] = room;
      await subwayStore.saveRooms();
      return jsonResponse(201, {'code': code, 'createdAtMs': room.createdAtMs});
    });
  }

  Response _listSubwayRooms(Request request, StoredUser user) {
    final rooms = subwayStore.roomsForUser(user.id);
    return jsonResponse(200, {
      'rooms': rooms
          .map((r) => {
                'code': r.code,
                'ownerId': r.ownerId,
                'isOwner': r.ownerId == user.id,
                'memberCount': r.memberIds.length,
                'updatedAtMs': r.updatedAtMs,
              })
          .toList(),
    });
  }

  /// The room behind `<code>` when [user] is in it. A room the caller isn't
  /// in answers exactly like one that doesn't exist and counts as a wrong
  /// guess on the join limiter, so no room route can be used to find live
  /// codes around [_joinSubwayRoom]'s budget.
  (SubwayRoom?, Response?) _subwayRoomOf(Request request, StoredUser user) {
    final code = (request.params['code'] ?? '').toUpperCase();
    final room = subwayStore.roomsByCode[code];
    if (room != null && room.isMember(user.id)) return (room, null);
    if (_roomJoinFailLimiter.isLimited(user.id)) {
      return (
        null,
        errorResponse(429, 'rate_limited',
            'Too many wrong room codes. Try again later.')
      );
    }
    _roomJoinFailLimiter.allow(user.id);
    return (null, errorResponse(404, 'not_found', 'Room not found.'));
  }

  /// Owner-only. [contactUserId] must already be someone the caller has an
  /// accepted chat conversation with — this is the "existing chat contacts
  /// only" invite scope. Does not itself send anything; the client is
  /// responsible for actually notifying the invitee via a real chat message
  /// (the server cannot compose one — chat messages are end-to-end
  /// encrypted client-side, see chat_store.dart).
  Future<Response> _inviteToSubwayRoom(Request request, StoredUser user) async {
    final body = await _readJson(request);
    final contactUserId = body['contactUserId'];
    if (contactUserId is! String || contactUserId.isEmpty) {
      return errorResponse(400, 'bad_request', 'Missing contactUserId.');
    }
    return store.lock.synchronized(() async {
      final (room, missing) = _subwayRoomOf(request, user);
      if (missing != null) return missing;
      if (room!.ownerId != user.id) {
        return errorResponse(
            403, 'forbidden', 'Only the room owner can invite.');
      }
      if (chatStore.conversationBetween(user.id, contactUserId) == null) {
        return errorResponse(403, 'not_a_contact',
            'You can only invite people you already chat with.');
      }
      room.memberIds.add(contactUserId);
      room.updatedAtMs = _nowMs;
      await subwayStore.saveRooms();
      return jsonResponse(200, {'ok': true});
    });
  }

  /// Presenting a valid code is itself an invite path (alongside the
  /// chat-contact invite above) — any signed-in account holding the code
  /// can join. There's no public room listing/discovery, so this only works
  /// for someone who was actually given the code.
  Future<Response> _joinSubwayRoom(Request request, StoredUser user) async {
    final code = (request.params['code'] ?? '').toUpperCase();
    if (_roomJoinFailLimiter.isLimited(user.id)) {
      return errorResponse(429, 'rate_limited',
          'Too many wrong room codes. Try again later.');
    }
    return store.lock.synchronized(() async {
      final room = subwayStore.roomsByCode[code];
      if (room == null) {
        _roomJoinFailLimiter.allow(user.id);
        return errorResponse(404, 'not_found', 'Room not found.');
      }
      if (room.memberIds.add(user.id)) {
        room.updatedAtMs = _nowMs;
        await subwayStore.saveRooms();
      }
      final stateJson = await subwayStore.readState(code);
      return jsonResponse(200, {
        'ok': true,
        'code': room.code,
        'ownerId': room.ownerId,
        'memberIds': room.memberIds.toList(),
        'state': stateJson == null ? null : jsonDecode(stateJson),
      });
    });
  }

  Future<Response> _putSubwayState(Request request, StoredUser user) async {
    final (room, missing) = _subwayRoomOf(request, user);
    if (missing != null) return missing;
    final code = room!.code;
    final raw = await _readCappedString(request, _maxSubwayStateBytes);
    if (raw == null) {
      return errorResponse(413, 'too_large', 'Room state too large.');
    }
    // Shape-validate without needing to understand it. A bare `null` (or any
    // non-object) would parse fine but replace the room with nothing, so
    // every member's next join would load an empty world.
    try {
      if (jsonDecode(raw) is! Map) {
        return errorResponse(400, 'bad_request', 'Malformed state.');
      }
    } on FormatException {
      return errorResponse(400, 'bad_request', 'Malformed state.');
    }
    return store.lock.synchronized(() async {
      await subwayStore.writeState(code, raw);
      room.stateVersion++;
      room.updatedAtMs = _nowMs;
      await subwayStore.saveRooms();
      return jsonResponse(200, {'ok': true, 'version': room.stateVersion});
    });
  }

  Future<Response> _getSubwayState(Request request, StoredUser user) async {
    final (room, missing) = _subwayRoomOf(request, user);
    if (missing != null) return missing;
    final stateJson = await subwayStore.readState(room!.code);
    if (stateJson == null)
      return errorResponse(404, 'no_state', 'Room has no state yet.');
    return Response.ok(stateJson,
        headers: {'Content-Type': 'application/json'});
  }

  /// A lease on "who runs the world clock right now" (see world.js/mp.js on
  /// the client) — floats to whichever member claims it first, renewed
  /// every few seconds while held, expires on its own if that client goes
  /// away so someone else can pick it up. Not who "owns" the room.
  Future<Response> _claimSubwayClock(Request request, StoredUser user) async {
    return store.lock.synchronized(() async {
      final (room, missing) = _subwayRoomOf(request, user);
      if (missing != null) return missing;
      final now = _nowMs;
      final held = room!.clockHolderId != null &&
          room.clockLeaseExpiresAtMs != null &&
          room.clockLeaseExpiresAtMs! > now;
      if (held && room.clockHolderId != user.id) {
        return jsonResponse(
            200, {'granted': false, 'holderId': room.clockHolderId});
      }
      room.clockHolderId = user.id;
      room.clockLeaseExpiresAtMs = now + _clockLeaseTtl.inMilliseconds;
      await subwayStore.saveRooms();
      return jsonResponse(200, {
        'granted': true,
        'leaseExpiresAtMs': room.clockLeaseExpiresAtMs,
      });
    });
  }

  Future<Response> _releaseSubwayClock(Request request, StoredUser user) async {
    return store.lock.synchronized(() async {
      final (room, missing) = _subwayRoomOf(request, user);
      if (missing != null) return missing;
      if (room!.clockHolderId == user.id) {
        room.clockHolderId = null;
        room.clockLeaseExpiresAtMs = null;
        await subwayStore.saveRooms();
      }
      return jsonResponse(200, {'ok': true});
    });
  }

  /// Mints a short-lived, single-use ticket that authorizes exactly one
  /// WebSocket upgrade for this room (see SubwayTicketStore's doc comment
  /// for why — browsers can't attach an Authorization header to a WS
  /// handshake, so this keeps the real session token out of the connection
  /// URL / any proxy log line).
  Future<Response> _mintSubwayTicket(Request request, StoredUser user) async {
    final (room, missing) = _subwayRoomOf(request, user);
    if (missing != null) return missing;
    final ticket = _subwayTickets.mint(user.id, room!.code);
    return jsonResponse(200, {
      'ticket': ticket,
      'ttlSeconds': SubwayTicketStore.ttl.inSeconds,
    });
  }

  /// The WebSocket upgrade itself is unauthenticated at the shelf_router
  /// level (routes can't run `_requireAuth`'s bearer-token check against a
  /// WS handshake the same way) — this wrapper enforces the ticket instead,
  /// then falls through to the unchanged dumb-relay handler.
  FutureOr<Response> _subwayRoomSocket(Request request) {
    final code = (request.params['room'] ?? '').toUpperCase();
    final ticket = request.url.queryParameters['ticket'];
    if (ticket == null) {
      return errorResponse(401, 'unauthorized', 'Missing ticket.');
    }
    final redeemed = _subwayTickets.redeem(ticket, code);
    if (redeemed == null) {
      return errorResponse(401, 'unauthorized', 'Invalid or expired ticket.');
    }
    final room = subwayStore.roomsByCode[code];
    if (room == null || !room.isMember(redeemed.userId)) {
      return errorResponse(403, 'forbidden', 'Not a member of this room.');
    }
    return _subwayRelay.subwayRoomHandler(request);
  }

  // ---- Handlers: family -----------------------------------------------------
  //
  // Unlike /api/v1/sync/<collection>, this data is deliberately readable by
  // the server in the clear — sharing across accounts is incompatible with
  // the per-account zero-knowledge key derivation used for everything else,
  // and the user chose plain server-side storage (secured the same way the
  // rest of the API is: bearer-token auth + explicit membership checks) over
  // building a per-family encryption/key-distribution scheme. Every handler
  // below must verify the caller is a current member before returning or
  // mutating anything for a family.

  static const _familyInviteTtl = Duration(days: 7);

  int get _nowMs => DateTime.now().millisecondsSinceEpoch;

  String _genId() => base64UrlEncode(randomBytes(12)).replaceAll('=', '');

  int _familyMemberLimitFor(StoredUser owner) =>
      kFamilyMemberLimit[owner.planId] ?? kFamilyMemberLimit[kDefaultPlanId]!;

  Map<String, dynamic> _familyJson(Family family, StoredUser requester,
      {required bool includeInvites}) {
    final owner = store.usersById[family.ownerUserId];
    final members = familyStore.membersOf(family.id);
    final now = _nowMs;
    final json = {
      'id': family.id,
      'name': family.name,
      'ownerUserId': family.ownerUserId,
      'createdAtMs': family.createdAtMs,
      'slotLimit': owner == null ? null : _familyMemberLimitFor(owner),
      'slotsUsed': familyStore.slotsUsed(family.id, now),
      'members': members
          .map((m) => {
                'userId': m.userId,
                'email': store.usersById[m.userId]?.email ?? '',
                'role': m.role,
                'joinedAtMs': m.joinedAtMs,
              })
          .toList(),
    };
    if (includeInvites && requester.id == family.ownerUserId) {
      json['pendingInvites'] = familyStore
          .pendingInvitesForFamily(family.id, now)
          .map((i) => {
                'id': i.id,
                'email': i.inviteeEmail,
                'createdAtMs': i.createdAtMs,
                'expiresAtMs': i.expiresAtMs,
              })
          .toList();
    }
    return json;
  }

  Map<String, dynamic> _sharedEventJson(FamilySharedEvent e) => {
        'id': e.id,
        'familyId': e.familyId,
        'authorUserId': e.authorUserId,
        'title': e.title,
        'description': e.description,
        'location': e.location,
        'startMs': e.startMs,
        'endMs': e.endMs,
        'allDay': e.allDay,
        'color': e.color,
        'recurrence': e.recurrence,
        'recurrenceEndMs': e.recurrenceEndMs,
        'reminderMinutes': e.reminderMinutes,
        'visibility': e.visibility,
        'visibleMemberUserIds': e.visibleMemberUserIds,
        'createdAtMs': e.createdAtMs,
        'updatedAtMs': e.updatedAtMs,
      };

  Future<Response> _createFamily(Request request, StoredUser user) async {
    if (familyStore.familyIdByUserId.containsKey(user.id)) {
      return errorResponse(409, 'already_in_family',
          'You already belong to a family. Leave it before creating another.');
    }
    final body = await _readJson(request);
    final name = (body['name'] as String?)?.trim() ?? '';
    if (name.isEmpty || name.length > 60) {
      return errorResponse(
          400, 'bad_name', 'Family name must be 1–60 characters.');
    }
    // No control characters: the name is later interpolated into an email
    // Subject header (see Mailer.sendFamilyInviteEmail), where a CR/LF would
    // be an SMTP header-injection vector.
    if (name.codeUnits.any((c) => c < 0x20 || c == 0x7f)) {
      return errorResponse(
          400, 'bad_name', 'Family name contains invalid characters.');
    }

    return store.lock.synchronized(() async {
      if (familyStore.familyIdByUserId.containsKey(user.id)) {
        return errorResponse(409, 'already_in_family',
            'You already belong to a family. Leave it before creating another.');
      }
      final now = _nowMs;
      final family = Family(
          id: _genId(), name: name, ownerUserId: user.id, createdAtMs: now);
      familyStore.familiesById[family.id] = family;
      familyStore.membersByFamilyId[family.id] = {
        user.id: FamilyMember(
            familyId: family.id,
            userId: user.id,
            role: 'owner',
            joinedAtMs: now),
      };
      familyStore.familyIdByUserId[user.id] = family.id;
      await familyStore.saveFamilies();
      await familyStore.saveMembers();
      return jsonResponse(201, _familyJson(family, user, includeInvites: true));
    });
  }

  Response _getMyFamily(Request request, StoredUser user) {
    final family = familyStore.familyForUser(user.id);
    if (family == null) {
      return errorResponse(404, 'no_family', 'You are not in a family yet.');
    }
    return jsonResponse(200, _familyJson(family, user, includeInvites: true));
  }

  /// The family behind `<id>` when [user] is in it. Someone outside it gets
  /// the same 404 as for a family that doesn't exist, so family ids can't
  /// be confirmed by probing.
  (Family?, Response?) _familyOf(Request request, StoredUser user) {
    final familyId = request.params['id']!;
    final family = familyStore.familiesById[familyId];
    if (family == null || !familyStore.isMember(familyId, user.id)) {
      return (null, errorResponse(404, 'not_found', 'Family not found.'));
    }
    return (family, null);
  }

  Future<Response> _inviteFamilyMember(Request request, StoredUser user) async {
    final (family, missing) = _familyOf(request, user);
    if (missing != null) return missing;
    final familyId = family!.id;
    if (family.ownerUserId != user.id) {
      return errorResponse(
          403, 'forbidden', 'Only the family owner can invite members.');
    }
    final body = await _readJson(request);
    final email = _normalizeEmail(body['email']);
    if (email == null) return errorResponse(400, 'bad_email', 'Invalid email.');
    if (!_inviteLimiter.allow(user.id)) {
      return errorResponse(429, 'rate_limited',
          'Too many invites sent recently. Try again later.');
    }

    return store.lock.synchronized(() async {
      final now = _nowMs;
      final existingUserId = store.userIdByEmail[email];
      if (existingUserId != null &&
          familyStore.isMember(familyId, existingUserId)) {
        return errorResponse(
            409, 'already_member', 'That person is already in the family.');
      }
      final alreadyPending = familyStore.invitesById.values.any((i) =>
          i.familyId == familyId &&
          i.inviteeEmail == email &&
          i.isPendingAt(now));
      if (alreadyPending) {
        return errorResponse(409, 'invite_pending',
            'An invite is already pending for that email.');
      }

      final owner = store.usersById[user.id]!;
      final limit = _familyMemberLimitFor(owner);
      if (familyStore.slotsUsed(familyId, now) >= limit) {
        return errorResponse(403, 'family_limit_exceeded',
            'Your plan allows up to $limit family members. Upgrade your plan to invite more.');
      }

      final invite = FamilyInvite(
        id: _genId(),
        familyId: familyId,
        inviteeEmail: email,
        invitedByUserId: user.id,
        createdAtMs: now,
        expiresAtMs: now + _familyInviteTtl.inMilliseconds,
      );
      familyStore.invitesById[invite.id] = invite;
      await familyStore.saveInvites();
      await _sendFamilyInviteEmail(
          toEmail: email, inviterEmail: user.email, familyName: family.name);
      return jsonResponse(201, {
        'id': invite.id,
        'email': invite.inviteeEmail,
        'expiresAtMs': invite.expiresAtMs,
      });
    });
  }

  Response _listMyInvites(Request request, StoredUser user) {
    final now = _nowMs;
    final invites =
        familyStore.pendingInvitesForEmail(user.email.toLowerCase(), now);
    return jsonResponse(200, {
      'invites': invites.map((i) {
        final family = familyStore.familiesById[i.familyId];
        final inviter = store.usersById[i.invitedByUserId];
        return {
          'id': i.id,
          'familyId': i.familyId,
          'familyName': family?.name ?? 'Family',
          'inviterEmail': inviter?.email ?? '',
          'createdAtMs': i.createdAtMs,
          'expiresAtMs': i.expiresAtMs,
        };
      }).toList(),
    });
  }

  Map<String, dynamic> _messageJson(AdminMessage m, StoredUser user) => {
        'id': m.id,
        'title': m.title,
        'body': m.body,
        'createdAtMs': m.createdAtMs,
        'read': m.readByUserIds.contains(user.id),
      };

  /// What the operator sent to this account from the dashboard's Messages
  /// tab, newest first — feeds the app's inbox.
  Response _listMyMessages(Request request, StoredUser user) {
    final messages = store.adminMessagesFor(user).take(100);
    return jsonResponse(
        200, {'messages': messages.map((m) => _messageJson(m, user)).toList()});
  }

  Future<Response> _markMessageRead(Request request, StoredUser user) async {
    final id = request.params['messageId']!;
    return store.lock.synchronized(() async {
      final message = store.adminMessagesById[id];
      if (message == null || !message.isFor(user)) {
        return errorResponse(404, 'not_found', 'No such message.');
      }
      if (message.readByUserIds.add(user.id)) {
        await store.saveAdminMessages();
      }
      return jsonResponse(200, {'ok': true});
    });
  }

  /// Invites are addressed by email, so accepting one has to prove the
  /// address: otherwise whoever registered `mom@example.com` first — and
  /// was approved by an operator who trusted the name — could take an
  /// invite meant for the real owner.
  Response? _requireVerifiedEmail(StoredUser user) {
    if (user.emailVerifiedAtMs != null) return null;
    return errorResponse(
        403,
        'email_unverified',
        'Confirm your email address before accepting invites — luma can '
            'email a code to ${user.email}.');
  }

  Future<Response> _acceptFamilyInvite(Request request, StoredUser user) async {
    final unverified = _requireVerifiedEmail(user);
    if (unverified != null) return unverified;
    final inviteId = request.params['inviteId']!;
    return store.lock.synchronized(() async {
      final now = _nowMs;
      final invite = familyStore.invitesById[inviteId];
      if (invite == null || invite.inviteeEmail != user.email.toLowerCase()) {
        return errorResponse(404, 'not_found', 'Invite not found.');
      }
      if (!invite.isPendingAt(now)) {
        return errorResponse(
            410, 'invite_not_pending', 'This invite is no longer available.');
      }
      final family = familyStore.familiesById[invite.familyId];
      if (family == null) {
        return errorResponse(404, 'not_found', 'This family no longer exists.');
      }
      if (familyStore.familyIdByUserId.containsKey(user.id)) {
        return errorResponse(409, 'already_in_family',
            'You already belong to a family. Leave it before accepting a new invite.');
      }
      final owner = store.usersById[family.ownerUserId];
      final limit = owner == null
          ? kFamilyMemberLimit[kDefaultPlanId]!
          : _familyMemberLimitFor(owner);
      if (familyStore.membersOf(family.id).length >= limit) {
        return errorResponse(
            403, 'family_limit_exceeded', 'This family is full.');
      }

      familyStore.membersByFamilyId.putIfAbsent(family.id, () => {})[user.id] =
          FamilyMember(
              familyId: family.id,
              userId: user.id,
              role: 'member',
              joinedAtMs: now);
      familyStore.familyIdByUserId[user.id] = family.id;
      invite.status = 'accepted';
      invite.respondedAtMs = now;
      await familyStore.saveMembers();
      await familyStore.saveInvites();
      return jsonResponse(
          200, _familyJson(family, user, includeInvites: false));
    });
  }

  Future<Response> _declineFamilyInvite(
      Request request, StoredUser user) async {
    final inviteId = request.params['inviteId']!;
    return store.lock.synchronized(() async {
      final now = _nowMs;
      final invite = familyStore.invitesById[inviteId];
      if (invite == null || invite.inviteeEmail != user.email.toLowerCase()) {
        return errorResponse(404, 'not_found', 'Invite not found.');
      }
      if (!invite.isPendingAt(now)) {
        return errorResponse(
            410, 'invite_not_pending', 'This invite is no longer available.');
      }
      invite.status = 'declined';
      invite.respondedAtMs = now;
      await familyStore.saveInvites();
      return jsonResponse(200, {'ok': true});
    });
  }

  Future<Response> _removeFamilyMember(Request request, StoredUser user) async {
    final targetUserId = request.params['userId']!;
    final (family, missing) = _familyOf(request, user);
    if (missing != null) return missing;
    final familyId = family!.id;
    final isOwner = family.ownerUserId == user.id;
    final isSelf = targetUserId == user.id;
    if (!isOwner && !isSelf) {
      return errorResponse(
          403, 'forbidden', 'Only the family owner can remove other members.');
    }
    if (targetUserId == family.ownerUserId) {
      return errorResponse(409, 'owner_cannot_leave',
          'The owner cannot leave the family. Delete the family instead.');
    }
    return store.lock.synchronized(() async {
      familyStore.membersByFamilyId[familyId]?.remove(targetUserId);
      if (familyStore.familyIdByUserId[targetUserId] == familyId) {
        familyStore.familyIdByUserId.remove(targetUserId);
      }
      await familyStore.saveMembers();
      return jsonResponse(200, {'ok': true});
    });
  }

  Future<Response> _deleteFamily(Request request, StoredUser user) async {
    final (family, missing) = _familyOf(request, user);
    if (missing != null) return missing;
    final familyId = family!.id;
    if (family.ownerUserId != user.id) {
      return errorResponse(
          403, 'forbidden', 'Only the family owner can delete the family.');
    }
    return store.lock.synchronized(() async {
      familyStore.deleteFamilyData(familyId);
      await familyStore.saveFamilies();
      await familyStore.saveMembers();
      await familyStore.saveInvites();
      await familyStore.saveEvents();
      return jsonResponse(200, {'ok': true});
    });
  }

  Future<Response> _addSharedEvent(Request request, StoredUser user) async {
    final (family, missing) = _familyOf(request, user);
    if (missing != null) return missing;
    final familyId = family!.id;
    final body = await _readJson(request);
    final parsed = _parseSharedEventBody(body, familyId);
    if (parsed is _ParseError) {
      return errorResponse(400, parsed.code, parsed.message);
    }
    final fields = parsed as _ParsedSharedEvent;
    if (fields.visibility == 'subset') {
      for (final id in fields.visibleMemberUserIds) {
        if (!familyStore.isMember(familyId, id)) {
          return errorResponse(400, 'bad_member',
              'One of the chosen members is not in this family.');
        }
      }
    }

    return store.lock.synchronized(() async {
      final now = _nowMs;
      final event = FamilySharedEvent(
        id: _genId(),
        familyId: familyId,
        authorUserId: user.id,
        title: fields.title,
        description: fields.description,
        location: fields.location,
        startMs: fields.startMs,
        endMs: fields.endMs,
        allDay: fields.allDay,
        color: fields.color,
        recurrence: fields.recurrence,
        recurrenceEndMs: fields.recurrenceEndMs,
        reminderMinutes: fields.reminderMinutes,
        visibility: fields.visibility,
        visibleMemberUserIds: fields.visibleMemberUserIds,
        createdAtMs: now,
        updatedAtMs: now,
      );
      familyStore.sharedEventsByFamilyId
          .putIfAbsent(familyId, () => {})[event.id] = event;
      await familyStore.saveEvents();
      return jsonResponse(201, _sharedEventJson(event));
    });
  }

  Response _listSharedEvents(Request request, StoredUser user) {
    final (family, missing) = _familyOf(request, user);
    if (missing != null) return missing;
    final events = familyStore.visibleEvents(family!.id, user.id);
    return jsonResponse(200, {'events': events.map(_sharedEventJson).toList()});
  }

  Future<Response> _updateSharedEvent(Request request, StoredUser user) async {
    final eventId = request.params['eventId']!;
    // Authorship alone is not enough: someone who wrote an event and then
    // left (or was removed from) the family keeps no write access to it.
    final (family, missing) = _familyOf(request, user);
    if (missing != null) return missing;
    final familyId = family!.id;
    final event = familyStore.sharedEventsByFamilyId[familyId]?[eventId];
    if (event == null ||
        (!event.visibleTo(user.id) && family.ownerUserId != user.id)) {
      return errorResponse(404, 'not_found', 'Event not found.');
    }
    if (event.authorUserId != user.id && family.ownerUserId != user.id) {
      return errorResponse(403, 'forbidden',
          'Only the author or family owner can edit this event.');
    }
    final body = await _readJson(request);
    final parsed = _parseSharedEventBody(body, familyId);
    if (parsed is _ParseError) {
      return errorResponse(400, parsed.code, parsed.message);
    }
    final fields = parsed as _ParsedSharedEvent;
    if (fields.visibility == 'subset') {
      for (final id in fields.visibleMemberUserIds) {
        if (!familyStore.isMember(familyId, id)) {
          return errorResponse(400, 'bad_member',
              'One of the chosen members is not in this family.');
        }
      }
    }

    return store.lock.synchronized(() async {
      event
        ..title = fields.title
        ..description = fields.description
        ..location = fields.location
        ..startMs = fields.startMs
        ..endMs = fields.endMs
        ..allDay = fields.allDay
        ..color = fields.color
        ..recurrence = fields.recurrence
        ..recurrenceEndMs = fields.recurrenceEndMs
        ..reminderMinutes = fields.reminderMinutes
        ..visibility = fields.visibility
        ..visibleMemberUserIds = fields.visibleMemberUserIds
        ..updatedAtMs = _nowMs;
      await familyStore.saveEvents();
      return jsonResponse(200, _sharedEventJson(event));
    });
  }

  Future<Response> _deleteSharedEvent(Request request, StoredUser user) async {
    final eventId = request.params['eventId']!;
    final (family, missing) = _familyOf(request, user);
    if (missing != null) return missing;
    final familyId = family!.id;
    final event = familyStore.sharedEventsByFamilyId[familyId]?[eventId];
    if (event == null ||
        (!event.visibleTo(user.id) && family.ownerUserId != user.id)) {
      return errorResponse(404, 'not_found', 'Event not found.');
    }
    if (event.authorUserId != user.id && family.ownerUserId != user.id) {
      return errorResponse(403, 'forbidden',
          'Only the author or family owner can delete this event.');
    }
    return store.lock.synchronized(() async {
      familyStore.sharedEventsByFamilyId[familyId]?.remove(eventId);
      await familyStore.saveEvents();
      return jsonResponse(200, {'ok': true});
    });
  }

  Object _parseSharedEventBody(Map<String, dynamic> body, String familyId) {
    final title = (body['title'] as String?)?.trim() ?? '';
    if (title.isEmpty || title.length > 200) {
      return const _ParseError('bad_title', 'Title must be 1–200 characters.');
    }
    final startMs = body['startMs'];
    final endMs = body['endMs'];
    if (startMs is! int || endMs is! int) {
      return const _ParseError('bad_dates', 'startMs and endMs are required.');
    }
    final visibility = body['visibility'] as String? ?? 'all';
    if (visibility != 'all' && visibility != 'subset') {
      return const _ParseError(
          'bad_visibility', "visibility must be 'all' or 'subset'.");
    }
    final memberIds =
        (body['memberUserIds'] as List?)?.map((e) => e as String).toList() ??
            const <String>[];
    if (visibility == 'subset' && memberIds.isEmpty) {
      return const _ParseError('bad_members',
          'Choose at least one member when sharing with specific people.');
    }
    return _ParsedSharedEvent(
      title: title,
      description: _nullIfBlank(body['description'] as String?),
      location: _nullIfBlank(body['location'] as String?),
      startMs: startMs,
      endMs: endMs,
      allDay: body['allDay'] as bool? ?? false,
      color: body['color'] as int? ?? 0xFF7C5AD9,
      recurrence: body['recurrence'] as String? ?? 'none',
      recurrenceEndMs: body['recurrenceEndMs'] as int?,
      reminderMinutes: body['reminderMinutes'] as int?,
      visibility: visibility,
      visibleMemberUserIds: visibility == 'subset' ? memberIds : const [],
    );
  }

  /// Best-effort send; a mail outage should not block invites outright since
  /// the invite still shows up in-app the next time the invitee's client
  /// polls /api/v1/family/invites.
  Future<void> _sendFamilyInviteEmail({
    required String toEmail,
    required String inviterEmail,
    required String familyName,
  }) async {
    try {
      await mailer.sendFamilyInviteEmail(
          toEmail: toEmail, inviterEmail: inviterEmail, familyName: familyName);
    } catch (e) {
      stderr
          .writeln('[luma] could not send family invite email to $toEmail: $e');
    }
  }

  // ---- Handlers: chat --------------------------------------------------------
  //
  // The server here is a dumb, opaque relay: it stores each user's X25519
  // public key (needed so others can encrypt *to* them) and, once two users
  // are connected, opaque ciphertext blobs per message. It never sees a
  // plaintext message, a private key, or has any way to decrypt what it
  // stores — see chat_crypto.dart on the client for the sealed-box scheme.

  static const _chatInviteTtl = Duration(days: 14);
  // A message body carries *two* blobs (one sealed to the recipient, one to
  // the sender) plus JSON overhead, and the whole request must still fit
  // under `_maxJsonBody` (64KB) — so each blob gets well under half of that.
  static const _maxChatBlobLength = 28000; // base64 chars (~20KB plaintext)

  /// Hard cap on stored messages per conversation; the oldest are dropped
  /// once it's exceeded, so one user can't grow the messages file (and the
  /// full rewrite each save does) without bound.
  static const _maxChatMessagesPerConversation = 2000;

  Future<Response> _putChatKey(Request request, StoredUser user) async {
    final body = await _readJson(request);
    final key = body['publicKey'];
    // Must be exactly a base64-encoded 32-byte X25519 public key — anything
    // else would silently break every peer that tries to encrypt to it.
    if (key is! String || key.isEmpty || key.length > 200) {
      return errorResponse(400, 'bad_key', 'Invalid public key.');
    }
    try {
      if (base64Decode(key).length != 32) {
        return errorResponse(400, 'bad_key', 'Invalid public key.');
      }
    } on FormatException {
      return errorResponse(400, 'bad_key', 'Invalid public key.');
    }
    // Replacing a key is what makes new messages readable by whoever holds
    // the new private half, so a stolen session token alone must not do it.
    // Only a session that signed in with the password a few minutes ago
    // can — which is exactly what a new device has just done. A first key,
    // or re-sending the same one, is always fine.
    final existing = chatStore.publicKeyByUserId[user.id];
    if (existing != null && existing != key) {
      final session = _sessionOf(request);
      final age = DateTime.now().millisecondsSinceEpoch -
          (session?.createdAtMs ?? 0);
      if (session == null || age > _chatKeyReplaceWindow.inMilliseconds) {
        return errorResponse(403, 'reauth_required',
            'Sign out and back in on this device to set up a new chat key.');
      }
    }
    return store.lock.synchronized(() async {
      chatStore.publicKeyByUserId[user.id] = key;
      await chatStore.saveKeys();
      return jsonResponse(200, {'ok': true});
    });
  }

  static const _chatKeyReplaceWindow = Duration(minutes: 15);

  /// The session behind [request]'s bearer token — [_requireAuth] has
  /// already checked it is valid.
  StoredSession? _sessionOf(Request request) {
    final auth = request.headers['authorization'] ?? '';
    if (!auth.startsWith('Bearer ')) return null;
    final token = auth.substring(7).trim();
    return store
        .sessionsByTokenHash[c.sha256.convert(utf8.encode(token)).toString()];
  }

  Response _getChatKey(Request request, StoredUser user) {
    final userId = request.params['userId']!;
    // Only your own key or a chat partner's: anyone else gets the same 404
    // as an account with no key, so this cannot be used to probe user ids.
    final key = userId == user.id ||
            chatStore.conversationBetween(user.id, userId) != null
        ? chatStore.publicKeyByUserId[userId]
        : null;
    if (key == null)
      return errorResponse(404, 'not_found', 'No public key for that user.');
    return jsonResponse(200, {'userId': userId, 'publicKey': key});
  }

  Future<Response> _sendChatInvite(Request request, StoredUser user) async {
    if (!chatStore.publicKeyByUserId.containsKey(user.id)) {
      return errorResponse(
          400, 'no_key', 'Set up chat encryption on this device first.');
    }
    final body = await _readJson(request);
    final email = _normalizeEmail(body['email']);
    if (email == null) return errorResponse(400, 'bad_email', 'Invalid email.');
    if (email == user.email.toLowerCase()) {
      return errorResponse(400, 'bad_email', 'You cannot invite yourself.');
    }
    if (!_inviteLimiter.allow(user.id)) {
      return errorResponse(429, 'rate_limited',
          'Too many invites sent recently. Try again later.');
    }

    return store.lock.synchronized(() async {
      final now = _nowMs;
      final existingUserId = store.userIdByEmail[email];
      if (existingUserId != null &&
          chatStore.conversationBetween(user.id, existingUserId) != null) {
        return errorResponse(409, 'already_chatting',
            'You already have a chat with that person.');
      }
      final alreadyPending = chatStore.invitesById.values.any((i) =>
          i.fromUserId == user.id && i.toEmail == email && i.isPendingAt(now));
      if (alreadyPending) {
        return errorResponse(409, 'invite_pending',
            'An invite is already pending for that email.');
      }

      final invite = ChatInvite(
        id: _genId(),
        fromUserId: user.id,
        toEmail: email,
        createdAtMs: now,
        expiresAtMs: now + _chatInviteTtl.inMilliseconds,
      );
      chatStore.invitesById[invite.id] = invite;
      await chatStore.saveInvites();
      await _sendChatInviteEmail(toEmail: email, inviterEmail: user.email);
      return jsonResponse(201, {
        'id': invite.id,
        'email': invite.toEmail,
        'expiresAtMs': invite.expiresAtMs,
      });
    });
  }

  Response _listChatInvites(Request request, StoredUser user) {
    final now = _nowMs;
    final invites =
        chatStore.pendingInvitesForEmail(user.email.toLowerCase(), now);
    return jsonResponse(200, {
      'invites': invites.map((i) {
        final inviter = store.usersById[i.fromUserId];
        return {
          'id': i.id,
          'inviterEmail': inviter?.email ?? '',
          'createdAtMs': i.createdAtMs,
          'expiresAtMs': i.expiresAtMs,
        };
      }).toList(),
    });
  }

  Future<Response> _acceptChatInvite(Request request, StoredUser user) async {
    final unverified = _requireVerifiedEmail(user);
    if (unverified != null) return unverified;
    if (!chatStore.publicKeyByUserId.containsKey(user.id)) {
      return errorResponse(
          400, 'no_key', 'Set up chat encryption on this device first.');
    }
    final inviteId = request.params['inviteId']!;
    return store.lock.synchronized(() async {
      final now = _nowMs;
      final invite = chatStore.invitesById[inviteId];
      if (invite == null || invite.toEmail != user.email.toLowerCase()) {
        return errorResponse(404, 'not_found', 'Invite not found.');
      }
      if (!invite.isPendingAt(now)) {
        return errorResponse(
            410, 'invite_not_pending', 'This invite is no longer available.');
      }

      var conversation =
          chatStore.conversationBetween(invite.fromUserId, user.id);
      conversation ??= ChatConversation(
        id: _genId(),
        userAId: invite.fromUserId,
        userBId: user.id,
        createdAtMs: now,
      );
      chatStore.conversationsById[conversation.id] = conversation;
      invite.status = 'accepted';
      invite.respondedAtMs = now;
      await chatStore.saveConversations();
      await chatStore.saveInvites();

      final peer = store.usersById[invite.fromUserId];
      return jsonResponse(200, _conversationJson(conversation, user.id, peer));
    });
  }

  Future<Response> _declineChatInvite(Request request, StoredUser user) async {
    final inviteId = request.params['inviteId']!;
    return store.lock.synchronized(() async {
      final now = _nowMs;
      final invite = chatStore.invitesById[inviteId];
      if (invite == null || invite.toEmail != user.email.toLowerCase()) {
        return errorResponse(404, 'not_found', 'Invite not found.');
      }
      invite.status = 'declined';
      invite.respondedAtMs = now;
      await chatStore.saveInvites();
      return jsonResponse(200, {'ok': true});
    });
  }

  Map<String, dynamic> _conversationJson(
      ChatConversation c, String meUserId, StoredUser? peer) {
    final peerId = c.otherUser(meUserId);
    return {
      'id': c.id,
      'peerUserId': peerId,
      'peerEmail': peer?.email ?? '',
      'peerPublicKey': chatStore.publicKeyByUserId[peerId],
      'createdAtMs': c.createdAtMs,
    };
  }

  Response _listChatConversations(Request request, StoredUser user) {
    final conversations = chatStore.conversationsForUser(user.id);
    return jsonResponse(200, {
      'conversations': conversations.map((c) {
        final peer = store.usersById[c.otherUser(user.id)];
        return _conversationJson(c, user.id, peer);
      }).toList(),
    });
  }

  Response _listChatMessages(Request request, StoredUser user) {
    final conversationId = request.params['id']!;
    final conversation = chatStore.conversationsById[conversationId];
    if (conversation == null || !conversation.hasUser(user.id)) {
      return errorResponse(404, 'not_found', 'Conversation not found.');
    }
    final sinceMs = int.tryParse(request.url.queryParameters['since'] ?? '');
    final messages = chatStore.messagesFor(conversationId, sinceMs: sinceMs);
    return jsonResponse(200, {
      'messages': messages
          .map((m) => {
                'id': m.id,
                'senderUserId': m.senderUserId,
                'createdAtMs': m.createdAtMs,
                'blob': m.senderUserId == user.id
                    ? m.blobForSender
                    : m.blobForRecipient,
              })
          .toList(),
    });
  }

  Future<Response> _sendChatMessage(Request request, StoredUser user) async {
    final conversationId = request.params['id']!;
    final conversation = chatStore.conversationsById[conversationId];
    if (conversation == null || !conversation.hasUser(user.id)) {
      return errorResponse(404, 'not_found', 'Conversation not found.');
    }
    final body = await _readJson(request);
    final forRecipient = body['blobForRecipient'];
    final forSender = body['blobForSender'];
    if (forRecipient is! String ||
        forSender is! String ||
        forRecipient.isEmpty ||
        forSender.isEmpty ||
        forRecipient.length > _maxChatBlobLength ||
        forSender.length > _maxChatBlobLength) {
      return errorResponse(400, 'bad_message', 'Invalid message payload.');
    }

    return store.lock.synchronized(() async {
      final message = ChatMessage(
        id: _genId(),
        conversationId: conversationId,
        senderUserId: user.id,
        createdAtMs: _nowMs,
        blobForRecipient: forRecipient,
        blobForSender: forSender,
      );
      final messages = chatStore.messagesByConversationId
          .putIfAbsent(conversationId, () => [])
        ..add(message);
      if (messages.length > _maxChatMessagesPerConversation) {
        messages.removeRange(
            0, messages.length - _maxChatMessagesPerConversation);
      }
      await chatStore.saveMessages();
      return jsonResponse(
          201, {'id': message.id, 'createdAtMs': message.createdAtMs});
    });
  }

  /// Best-effort send; a mail outage should not block invites outright since
  /// the invite still shows up in-app the next time the invitee's client
  /// polls /api/v1/chat/invites.
  Future<void> _sendChatInviteEmail({
    required String toEmail,
    required String inviterEmail,
  }) async {
    try {
      await mailer.sendChatInviteEmail(
          toEmail: toEmail, inviterEmail: inviterEmail);
    } catch (e) {
      stderr.writeln('[luma] could not send chat invite email to $toEmail: $e');
    }
  }

  // ---- Handlers: admin ------------------------------------------------------

  /// Metadata-only view of one account for the admin endpoints. Never
  /// includes anything that could help decrypt a user's blobs (authHash,
  /// authSalt, kdfSalt, session tokens, etc. are all withheld).
  Map<String, dynamic> _adminUserJson(StoredUser user) => {
        'email': user.email,
        'status': user.status,
        'emailVerifiedAtMs': user.emailVerifiedAtMs,
        'planId': user.planId,
        'createdAtMs': user.createdAtMs,
        'usedBytes': store.usedBytes(user.id),
        'quotaBytes': user.quotaBytes,
        'traffic': store.userTraffic.byUser[user.id]?.toJson(),
        'collections': (store.collectionsByUser[user.id]?.values.toList() ?? <CollectionMeta>[])
          .map((meta) => meta.toJson()).toList()
          ..sort((a, b) => (b['size'] as int).compareTo(a['size'] as int)),
        'lastLoginAtMs': user.lastLoginAtMs,
        'ai': aiUsage.callSummary(user.id),
      };

  Response _adminUsers(Request request) {
    final users = store.usersById.values.toList()
      ..sort((a, b) => b.createdAtMs.compareTo(a.createdAtMs));
    return jsonResponse(200, {'users': users.map(_adminUserJson).toList()});
  }

  Map<String, dynamic> _adminStatsJson() {
    final users = store.usersById.values;
    var active = 0;
    var pending = 0;
    var usedTotal = 0;
    var quotaTotal = 0;
    final planCounts = <String, int>{
      for (final id in kPlanQuotaBytes.keys) id: 0
    };
    for (final u in users) {
      if (u.isPending) {
        pending++;
      } else {
        active++;
      }
      usedTotal += store.usedBytes(u.id);
      quotaTotal += u.quotaBytes;
      planCounts[u.planId] = (planCounts[u.planId] ?? 0) + 1;
    }
    return {
      'totalAccounts': users.length,
      'activeAccounts': active,
      'pendingAccounts': pending,
      'usedBytesTotal': usedTotal,
      'quotaBytesTotal': quotaTotal,
      'planCounts': planCounts,
    };
  }

  Response _adminStats(Request request) => jsonResponse(200, _adminStatsJson());

  Future<Response> _adminMetrics(Request request) async {
    final metrics = await SystemMetrics.sample();
    await store.metricsHistory.addSample(metrics);
    return jsonResponse(200, metrics.toJson());
  }

  /// What is behind each metrics tile, for the dialog a tile click opens.
  /// Takes about a second: rates come from two procfs reads that far apart.
  Future<Response> _adminMetricsProcesses(Request request) async =>
      jsonResponse(200, (await ProcessBreakdown.sample()).toJson());

  /// Persisted graph history for the admin dashboard's range selector —
  /// range is one of 'minute' / 'hour' / 'day' / 'week' (default 'minute').
  /// Backed by [MetricsHistory], which downsamples raw /admin/metrics
  /// samples into minute/hour buckets so this survives page reloads and
  /// server restarts, unlike the old client-only rolling window.
  Response _adminMetricsHistory(Request request) {
    final range = request.url.queryParameters['range'] ?? 'minute';
    final points = store.metricsHistory.pointsForRange(range);
    return jsonResponse(200, {
      'range': range,
      'points': points.map((p) => p.toJson()).toList(),
    });
  }

  Future<StorageUsage> _measureLumaStorage() => measureStorageUsage({
        config.dataDir: 'Server data',
        if (config.wikiEnabled) config.wikiDir!: 'Website',
        if (aiBenchmarks.seedDir != null)
          aiBenchmarks.seedDir!: 'Bundled benchmark scenes',
        if (config.repoPathConfigured) config.repoPath!: 'Luma checkout',
        // The Docker runtime includes the server bundle and helper tools.
        if (Platform.isLinux && Platform.resolvedExecutable.startsWith('/app/'))
          '/app': 'Server runtime',
      });

  /// Storage breakdown for the admin dashboard's metrics tab: how many bytes
  /// each logical "database" (JSON store file or blob/media directory) is
  /// using on disk. Enables the doughnut chart in the metrics panel.
  Future<Response> _adminStorage(Request request) async {
    final root = config.dataDir;

    Future<int> fileBytes(String name) async {
      try {
        final f = File('$root/$name');
        if (!await f.exists()) return 0;
        return await f.length();
      } catch (_) {
        return 0;
      }
    }

    Future<int> dirBytes(String name) async {
      try {
        final d = Directory('$root/$name');
        if (!await d.exists()) return 0;
        var total = 0;
        await for (final e in d.list(recursive: true, followLinks: false)) {
          if (e is File) {
            try {
              total += await e.length();
            } catch (_) {}
          }
        }
        return total;
      } catch (_) {
        return 0;
      }
    }

    final raw = <Map<String, dynamic>>[
      {'id': 'blobs', 'label': 'Sync blobs', 'bytes': await dirBytes('blobs')},
      {'id': 'users', 'label': 'Users', 'bytes': await fileBytes('users.json')},
      {
        'id': 'sessions',
        'label': 'Sessions',
        'bytes': await fileBytes('sessions.json')
      },
      {
        'id': 'collections',
        'label': 'Collections',
        'bytes': await fileBytes('collections.json')
      },
      {
        'id': 'activity',
        'label': 'Activity',
        'bytes': await fileBytes('activity.json')
      },
      {
        'id': 'plugin_downloads',
        'label': 'Plugin stats',
        'bytes': await fileBytes('plugin_downloads.json')
      },
      {
        'id': 'metrics_history',
        'label': 'Metrics history',
        'bytes': await fileBytes('metrics_history.json')
      },
      {
        'id': 'families',
        'label': 'Families',
        'bytes': await fileBytes('families.json')
      },
      {
        'id': 'family_members',
        'label': 'Family members',
        'bytes': await fileBytes('family_members.json')
      },
      {
        'id': 'family_invites',
        'label': 'Family invites',
        'bytes': await fileBytes('family_invites.json')
      },
      {
        'id': 'family_events',
        'label': 'Shared events',
        'bytes': await fileBytes('family_shared_events.json')
      },
      {
        'id': 'chat_keys',
        'label': 'Chat keys',
        'bytes': await fileBytes('chat_keys.json')
      },
      {
        'id': 'chat_invites',
        'label': 'Chat invites',
        'bytes': await fileBytes('chat_invites.json')
      },
      {
        'id': 'chat_conversations',
        'label': 'Chat conversations',
        'bytes': await fileBytes('chat_conversations.json')
      },
      {
        'id': 'chat_messages',
        'label': 'Chat messages',
        'bytes': await fileBytes('chat_messages.json')
      },
      {
        'id': 'recipes',
        'label': 'Recipes',
        'bytes': await fileBytes('recipes.json')
      },
      {
        'id': 'recipe_reviews',
        'label': 'Recipe reviews',
        'bytes': await fileBytes('recipe_reviews.json')
      },
      {
        'id': 'recipe_media',
        'label': 'Recipe media',
        'bytes': await dirBytes('recipe_media')
      },
      {
        'id': 'subway_rooms',
        'label': 'Subway rooms',
        'bytes': await fileBytes('subway_rooms.json')
      },
      {
        'id': 'subway_state',
        'label': 'Subway states',
        'bytes': await dirBytes('subway_state')
      },
      {
        'id': 'ai_models',
        'label': 'AI models',
        'bytes': await fileBytes('ai_models.json')
      },
      {
        'id': 'ai_benchmarks',
        'label': 'AI benchmark scenes',
        'bytes': await dirBytes('ai_benchmarks')
      },
      {
        'id': 'ai_usage',
        'label': 'AI usage',
        'bytes': await fileBytes('ai_usage.json')
      },
      {
        'id': 'admin_sessions',
        'label': 'Admin sessions',
        'bytes': await fileBytes('admin_sessions.json')
      },
    ];

    final usage = await _measureLumaStorage();
    final knownBytes = raw.fold<int>(0, (s, e) => s + (e['bytes'] as int));
    final otherBytes = usage.totalBytes - knownBytes;
    if (otherBytes > 0) {
      raw.add({
        'id': 'other_luma_files',
        'label': 'Other Luma files',
        'bytes': otherBytes,
      });
    }

    // Drop empty stores so the chart doesn't render 20 zero-width slices;
    // keep at least one entry so the total is still reported.
    final entries = raw.where((e) => (e['bytes'] as int) > 0).toList()
      ..sort((a, b) => (b['bytes'] as int).compareTo(a['bytes'] as int));

    final total = raw.fold<int>(0, (s, e) => s + (e['bytes'] as int));

    // If every store is empty (fresh install) report zeros without filtering.
    final payloadEntries = entries.isEmpty && total == 0 ? raw : entries;

    return jsonResponse(200, {
      ...usage.toJson(),
      'entries': payloadEntries,
    });
  }

  /// Persisted activity feed (see Store.logActivity), filtered to the last
  /// [hours] (default 24) and newest first — unlike /admin/metrics this
  /// survives a server restart.
  Response _adminActivity(Request request) {
    final hours =
        int.tryParse(request.url.queryParameters['hours'] ?? '') ?? 24;
    final cutoff = DateTime.now().millisecondsSinceEpoch -
        Duration(hours: hours).inMilliseconds;
    final events = store.activity.where((a) => a.createdAtMs >= cutoff).toList()
      ..sort((a, b) => b.createdAtMs.compareTo(a.createdAtMs));
    return jsonResponse(
        200, {'events': events.map((e) => e.toJson()).toList()});
  }

  /// Approves a pending account, which is how accounts normally become
  /// usable: [ApprovalMode.manual] (the default) has every sign-up wait here
  /// until the operator presses Approve in the dashboard. It doubles as the
  /// escape hatch under [ApprovalMode.email] when the mail never arrived.
  Future<Response> _adminVerifyUser(Request request) async {
    final raw = await _readCappedString(request, 64 * 1024) ?? '';
    String? email;
    try {
      email = Uri.splitQueryString(raw)['email'];
    } catch (_) {}
    email = email?.trim().toLowerCase();
    if (email == null || email.isEmpty) {
      return errorResponse(400, 'bad_request', 'email is required.');
    }
    return store.lock.synchronized(() async {
      final userId = store.userIdByEmail[email];
      final user = userId == null ? null : store.usersById[userId];
      if (user == null) {
        return errorResponse(404, 'not_found', 'No account with that email.');
      }
      user.status = 'active';
      user.verificationTokenHash = null;
      user.verificationExpiresAtMs = null;
      await store.saveUsers();
      await store.logActivity(
          'admin_verified', '$email was approved by an admin');
      return _adminFormResponse(request, '/admin');
    });
  }

  /// The opposite of [_adminVerifyUser]: puts an account back to 'pending'
  /// and revokes every one of its sessions, so its devices are cut off on
  /// their very next request — [_requireAuth] rejects pending accounts, and
  /// the app shuts its own server-access gate when it sees
  /// `account_not_approved`.
  Future<Response> _adminRevokeUser(Request request) async {
    final raw = await _readCappedString(request, 64 * 1024) ?? '';
    String? email;
    try {
      email = Uri.splitQueryString(raw)['email'];
    } catch (_) {}
    email = email?.trim().toLowerCase();
    if (email == null || email.isEmpty) {
      return errorResponse(400, 'bad_request', 'email is required.');
    }
    return store.lock.synchronized(() async {
      final userId = store.userIdByEmail[email];
      final user = userId == null ? null : store.usersById[userId];
      if (user == null) {
        return errorResponse(404, 'not_found', 'No account with that email.');
      }
      user.status = 'pending';
      user.verificationTokenHash = null;
      user.verificationExpiresAtMs = null;
      store.sessionsByTokenHash.removeWhere((_, s) => s.userId == user.id);
      await store.saveUsers();
      await store.saveSessions();
      await store.logActivity(
          'admin_revoked', '$email had their approval revoked by an admin');
      return _adminFormResponse(request, '/admin');
    });
  }

  /// Forces a password reset on one account — the "Reset password" button on
  /// the dashboard's Users tab.
  ///
  /// The account's current password stops signing in immediately, but its
  /// already-signed-in devices keep their sessions on purpose: sync is
  /// zero-knowledge, so only a device still holding the encryption key can
  /// re-seal the stored snapshots under the new password. The next of those
  /// devices to talk to the server sees `passwordResetRequired` on /account
  /// and puts the user in front of a "choose a new password" screen.
  Future<Response> _adminResetPassword(Request request) async {
    final email = await _adminFormEmail(request);
    if (email == null) {
      return errorResponse(400, 'bad_request', 'email is required.');
    }
    return store.lock.synchronized(() async {
      final userId = store.userIdByEmail[email];
      final user = userId == null ? null : store.usersById[userId];
      if (user == null) {
        return errorResponse(404, 'not_found', 'No account with that email.');
      }
      user.passwordResetRequiredAtMs = DateTime.now().millisecondsSinceEpoch;
      await store.saveUsers();
      await store.logActivity('admin_password_reset',
          '$email had their password reset by an admin');
      return _adminFormResponse(request, '/admin');
    });
  }

  /// Undoes [_adminResetPassword] while the user has not acted on it yet, so
  /// a misclick doesn't cost anyone their password.
  Future<Response> _adminCancelPasswordReset(Request request) async {
    final email = await _adminFormEmail(request);
    if (email == null) {
      return errorResponse(400, 'bad_request', 'email is required.');
    }
    return store.lock.synchronized(() async {
      final userId = store.userIdByEmail[email];
      final user = userId == null ? null : store.usersById[userId];
      if (user == null) {
        return errorResponse(404, 'not_found', 'No account with that email.');
      }
      user.passwordResetRequiredAtMs = null;
      await store.saveUsers();
      await store.logActivity('admin_password_reset_cancelled',
          '$email\'s pending password reset was cancelled by an admin');
      return _adminFormResponse(request, '/admin');
    });
  }

  // ---- Handlers: account access --------------------------------------------

  /// Locks one account out — the "Revoke access" action on the Users tab.
  ///
  /// Distinct from [_adminRevokeUser], which only puts the account back to
  /// *pending* approval: this one cannot be undone by the user or by the
  /// normal approval flow, and stays until an operator restores it. Every
  /// session is dropped, so the account's devices lose the server on their
  /// very next request.
  ///
  /// Their data is left untouched — this is a lockout, not a deletion.
  Future<Response> _adminRevokeAccess(Request request) async {
    Map<String, String> form = const {};
    try {
      form = Uri.splitQueryString(
          await _readCappedString(request, 64 * 1024) ?? '');
    } catch (_) {}
    final email = form['email']?.trim().toLowerCase();
    final reason = (form['reason'] ?? '').trim();
    if (email == null || email.isEmpty) {
      return errorResponse(400, 'bad_request', 'email is required.');
    }
    return store.lock.synchronized(() async {
      final userId = store.userIdByEmail[email];
      final user = userId == null ? null : store.usersById[userId];
      if (user == null) {
        return errorResponse(404, 'not_found', 'No account with that email.');
      }
      user.accessRevokedAtMs = DateTime.now().millisecondsSinceEpoch;
      user.accessRevokedReason = reason.isEmpty
          ? null
          : (reason.length > 500 ? reason.substring(0, 500) : reason);
      store.sessionsByTokenHash.removeWhere((_, s) => s.userId == user.id);
      await store.saveUsers();
      await store.saveSessions();
      await store.logActivity(
          'access_revoked', '$email had their access revoked by an admin');
      return _adminFormResponse(request, '/admin');
    });
  }

  /// Lifts [_adminRevokeAccess]. The account signs in again with the password
  /// it already had; its devices need a fresh sign-in because the revocation
  /// dropped their sessions.
  Future<Response> _adminRestoreAccess(Request request) async {
    final email = await _adminFormEmail(request);
    if (email == null) {
      return errorResponse(400, 'bad_request', 'email is required.');
    }
    return store.lock.synchronized(() async {
      final userId = store.userIdByEmail[email];
      final user = userId == null ? null : store.usersById[userId];
      if (user == null) {
        return errorResponse(404, 'not_found', 'No account with that email.');
      }
      user
        ..accessRevokedAtMs = null
        ..accessRevokedReason = null;
      await store.saveUsers();
      await store.logActivity(
          'access_restored', '$email had their access restored by an admin');
      return _adminFormResponse(request, '/admin');
    });
  }

  /// Permanently deletes one account — the "Delete account" action on the
  /// Users tab. Runs the same teardown as the self-service delete and as
  /// accepting a deletion request, so identity, sessions, OAuth links and
  /// every blob go. Any open deletion request for the account is closed as
  /// accepted so the Inbox does not keep offering it.
  Future<Response> _adminDeleteAccount(Request request) async {
    final email = await _adminFormEmail(request);
    if (email == null) {
      return errorResponse(400, 'bad_request', 'email is required.');
    }
    return store.lock.synchronized(() async {
      final userId = store.userIdByEmail[email];
      final user = userId == null ? null : store.usersById[userId];
      if (user == null) {
        return errorResponse(404, 'not_found', 'No account with that email.');
      }
      var touchedRequests = false;
      for (final r in store.deletionRequestsById.values) {
        if (r.userId == user.id && r.isPending) {
          r.status = DeletionRequest.statusAccepted;
          r.decidedAtMs = DateTime.now().millisecondsSinceEpoch;
          touchedRequests = true;
        }
      }
      await _tearDownAccount(user);
      if (touchedRequests) await store.saveDeletionRequests();
      await store.logActivity(
          'admin_account_deleted', 'An account was deleted by an admin');
      return _adminFormResponse(request, '/admin');
    });
  }

  // ---- Handlers: IP bans ---------------------------------------------------

  /// Blocks an account's known addresses, or one address given directly.
  ///
  /// The Users tab posts `email`, which bans every address that account has
  /// signed in from ([StoredUser.recentIps]) — there is no other link from an
  /// email to an address, so an account that has never reached the server has
  /// nothing to ban and says so rather than silently doing nothing. A script
  /// can post `ip` instead to ban one address on its own.
  ///
  /// A ban does not touch the account itself: sessions, data and approval are
  /// left exactly as they were. Use Revoke for that.
  Future<Response> _adminBanIp(Request request) async {
    Map<String, String> form = const {};
    try {
      form = Uri.splitQueryString(
          await _readCappedString(request, 64 * 1024) ?? '');
    } catch (_) {}
    final email = form['email']?.trim().toLowerCase();
    final ip = form['ip']?.trim();
    final reason = (form['reason'] ?? '').trim();
    if ((email == null || email.isEmpty) && (ip == null || ip.isEmpty)) {
      return errorResponse(400, 'bad_request', 'email or ip is required.');
    }

    return store.lock.synchronized(() async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final banned = <String>[];

      void ban(String address, String? forEmail) {
        if (address.isEmpty || address == 'unknown') return;
        if (store.bansByIp.containsKey(address)) return;
        store.bansByIp[address] = BannedIp(
          ip: address,
          createdAtMs: now,
          email: forEmail,
          reason: reason.isEmpty ? null : reason,
        );
        banned.add(address);
      }

      if (ip != null && ip.isNotEmpty) {
        ban(ip, email);
      } else {
        final userId = store.userIdByEmail[email];
        final user = userId == null ? null : store.usersById[userId];
        if (user == null) {
          return errorResponse(404, 'not_found', 'No account with that email.');
        }
        if (user.recentIps.isEmpty) {
          return errorResponse(
              409,
              'no_known_ips',
              'This server has never seen $email connect, so there is no '
                  'address to ban yet.');
        }
        for (final address in user.recentIps) {
          ban(address, user.email);
        }
      }

      if (banned.isEmpty) {
        return _adminFormResponse(request, '/admin',
            json: {'ok': true, 'banned': const <String>[]});
      }
      await store.saveIpBans();
      await store.logActivity(
          'ip_banned',
          '${banned.length} address${banned.length == 1 ? '' : 'es'} blocked'
              '${email == null ? '' : ' for $email'}');
      return _adminFormResponse(request, '/admin',
          json: {'ok': true, 'banned': banned});
    });
  }

  /// Lifts a ban: `ip` for one address, or `email` for every address banned
  /// on that account's behalf.
  Future<Response> _adminUnbanIp(Request request) async {
    Map<String, String> form = const {};
    try {
      form = Uri.splitQueryString(
          await _readCappedString(request, 64 * 1024) ?? '');
    } catch (_) {}
    final email = form['email']?.trim().toLowerCase();
    final ip = form['ip']?.trim();
    if ((email == null || email.isEmpty) && (ip == null || ip.isEmpty)) {
      return errorResponse(400, 'bad_request', 'email or ip is required.');
    }

    return store.lock.synchronized(() async {
      final lifted = <String>[];
      if (ip != null && ip.isNotEmpty) {
        if (store.bansByIp.remove(ip) != null) lifted.add(ip);
      } else {
        final userId = store.userIdByEmail[email];
        final user = userId == null ? null : store.usersById[userId];
        // Fall back to the ban records' own email so addresses stay liftable
        // even once the account they were banned for is gone.
        final addresses = user != null
            ? store.bannedIpsFor(user)
            : store.bansByIp.values
                .where((b) => b.email?.toLowerCase() == email)
                .map((b) => b.ip)
                .toList();
        for (final address in addresses) {
          if (store.bansByIp.remove(address) != null) lifted.add(address);
        }
      }
      if (lifted.isEmpty) {
        return errorResponse(404, 'not_found', 'No matching ban to lift.');
      }
      await store.saveIpBans();
      await store.logActivity(
          'ip_unbanned',
          '${lifted.length} address${lifted.length == 1 ? '' : 'es'} unblocked'
              '${email == null ? '' : ' for $email'}');
      return _adminFormResponse(request, '/admin',
          json: {'ok': true, 'lifted': lifted});
    });
  }

  /// Every active ban, newest first — the JSON behind the Users tab's banned
  /// addresses card.
  Response _adminIpBans(Request request) {
    final bans = store.bansByIp.values.toList()
      ..sort((a, b) => b.createdAtMs.compareTo(a.createdAtMs));
    return jsonResponse(200, {'bans': bans.map((b) => b.toJson()).toList()});
  }

  /// Every deletion request, newest first — the JSON behind the Inbox tab for
  /// script/API callers.
  Response _adminDeletionRequests(Request request) {
    final requests = store.deletionRequestsById.values.toList()
      ..sort((a, b) => b.createdAtMs.compareTo(a.createdAtMs));
    return jsonResponse(200, {
      'requests':
          requests.map((r) => {...r.toJson(), 'pending': r.isPending}).toList(),
    });
  }

  /// Accepts or declines one deletion request from the Inbox tab.
  ///
  /// Accepting runs the very same teardown as the self-service delete
  /// ([_tearDownAccount]): the account, its sessions, its OAuth links and
  /// every blob on disk go. The request record itself stays so the Inbox
  /// keeps a history of what was decided and why.
  Future<Response> _adminDecideDeletionRequest(Request request) async {
    Map<String, String> form = const {};
    try {
      form = Uri.splitQueryString(
          await _readCappedString(request, 64 * 1024) ?? '');
    } catch (_) {}
    final id = form['id']?.trim();
    final decision = form['decision'];
    final note = (form['note'] ?? '').trim();
    if (id == null || id.isEmpty) {
      return errorResponse(400, 'bad_request', 'id is required.');
    }
    if (decision != 'accept' && decision != 'decline') {
      return errorResponse(
          400, 'bad_decision', "decision must be 'accept' or 'decline'.");
    }
    return store.lock.synchronized(() async {
      final req = store.deletionRequestsById[id];
      if (req == null) {
        return errorResponse(404, 'not_found', 'No such deletion request.');
      }
      if (!req.isPending) {
        return errorResponse(
            409, 'already_decided', 'That request was already ${req.status}.');
      }
      req.decidedAtMs = DateTime.now().millisecondsSinceEpoch;
      req.adminNote = note.isEmpty ? null : note;
      if (decision == 'decline') {
        req.status = DeletionRequest.statusDeclined;
        await store.saveDeletionRequests();
        await store.logActivity('deletion_declined',
            '${req.email}\'s data-deletion request was declined');
        return _adminFormResponse(request, '/admin', fragment: 'inbox');
      }

      req.status = DeletionRequest.statusAccepted;
      final user = store.usersById[req.userId];
      if (user != null) await _tearDownAccount(user);
      await store.saveDeletionRequests();
      await store.logActivity(
          'deletion_accepted', 'An account was deleted on request');
      return _adminFormResponse(request, '/admin', fragment: 'inbox');
    });
  }

  /// Every message sent from the Messages tab, newest first — the JSON for
  /// script/API callers.
  Response _adminMessages(Request request) {
    final messages = store.adminMessagesById.values.toList()
      ..sort((a, b) => b.createdAtMs.compareTo(a.createdAtMs));
    return jsonResponse(200, {
      'messages': messages
          .map((m) => {
                ...m.toJson(),
                'readCount': m.readByUserIds.length,
              })
          .toList(),
    });
  }

  /// Sends a message to every account (`audience=all`) or to the accounts in
  /// `emails` (`audience=selected`; comma, space or newline separated, plus
  /// any number of repeated `email` fields from the dashboard's checkboxes).
  Future<Response> _adminSendMessage(Request request) async {
    final raw = await _readCappedString(request, 128 * 1024) ?? '';
    final fields = <String, List<String>>{};
    try {
      Uri(query: raw).queryParametersAll.forEach((k, v) => fields[k] = v);
    } catch (_) {}
    String field(String name) => (fields[name]?.first ?? '').trim();

    final title = field('title');
    final body = field('body');
    final audience = field('audience');
    if (title.isEmpty || body.isEmpty) {
      return errorResponse(400, 'bad_request', 'title and body are required.');
    }
    if (title.length > 120) {
      return errorResponse(
          400, 'title_too_long', 'Keep the title under 120 characters.');
    }
    if (body.length > 4000) {
      return errorResponse(
          400, 'body_too_long', 'Keep the message under 4000 characters.');
    }
    if (audience != AdminMessage.audienceAll &&
        audience != AdminMessage.audienceSelected) {
      return errorResponse(
          400, 'bad_audience', "audience must be 'all' or 'selected'.");
    }
    final promo = _promoDraftFromForm(fields);
    if (promo.error != null) {
      return errorResponse(400, 'bad_promo', promo.error!);
    }

    return store.lock.synchronized(() async {
      final recipients = <String>[];
      if (audience == AdminMessage.audienceSelected) {
        final emails = <String>{
          for (final chunk in [
            ...?fields['email'],
            ...?fields['emails'],
          ])
            ...chunk
                .split(RegExp(r'[,;\s]+'))
                .map((e) => e.trim().toLowerCase())
                .where((e) => e.isNotEmpty),
        };
        if (emails.isEmpty) {
          return errorResponse(
              400, 'no_recipients', 'Pick at least one recipient.');
        }
        final unknown = <String>[];
        for (final email in emails) {
          final userId = store.userIdByEmail[email];
          if (userId == null || !store.usersById.containsKey(userId)) {
            unknown.add(email);
          } else {
            recipients.add(userId);
          }
        }
        if (unknown.isNotEmpty) {
          return errorResponse(404, 'not_found',
              'No account with: ${unknown.join(', ')}.');
        }
      }
      final id = base64Url.encode(randomBytes(12));
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final draft = promo.draft;
      final message = AdminMessage(
        id: id,
        title: title,
        body: draft == null ? body : '$body\n\n${draft.announcementLine}',
        audience: audience,
        createdAtMs: nowMs,
        recipientUserIds: recipients,
      );
      store.adminMessagesById[id] = message;
      await store.saveAdminMessages();
      final created = draft == null
          ? null
          : await _createPromo(draft,
              audience: audience,
              recipients: recipients,
              messageId: id,
              nowMs: nowMs);
      await store.logActivity(
          'admin_message',
          '${audience == AdminMessage.audienceAll ? 'A message was sent to all users' : 'A message was sent to ${recipients.length} '
              'user${recipients.length == 1 ? '' : 's'}'}'
              '${created == null ? '' : ' with ${created.name} (${created.route.model})'}');
      return _adminFormResponse(request, '/admin',
          json: {'ok': true, 'id': id, if (created != null) 'promoModelId': created.id},
          fragment: 'messages');
    });
  }

  Future<Response> _adminDeleteMessage(Request request) async {
    Map<String, String> form = const {};
    try {
      form = Uri.splitQueryString(
          await _readCappedString(request, 64 * 1024) ?? '');
    } catch (_) {}
    final id = form['id']?.trim();
    if (id == null || id.isEmpty) {
      return errorResponse(400, 'bad_request', 'id is required.');
    }
    return store.lock.synchronized(() async {
      if (store.adminMessagesById.remove(id) == null) {
        return errorResponse(404, 'not_found', 'No such message.');
      }
      await store.saveAdminMessages();
      return _adminFormResponse(request, '/admin', fragment: 'messages');
    });
  }

  /// Reads the single `email` field the Users tab's little forms POST,
  /// normalised the same way sign-in normalises it. Null when absent.
  Future<String?> _adminFormEmail(Request request) async {
    final raw = await _readCappedString(request, 64 * 1024) ?? '';
    String? email;
    try {
      email = Uri.splitQueryString(raw)['email'];
    } catch (_) {}
    email = email?.trim().toLowerCase();
    return (email == null || email.isEmpty) ? null : email;
  }

  /// The dashboard's forms POST here directly (cookie-authenticated) and
  /// expect an HTML redirect back to the page; a script/API caller
  /// authenticates with the `X-Admin-Key` header instead and expects JSON.
  Response _adminFormResponse(Request request, String path,
      {Map<String, dynamic>? json, String? fragment}) {
    if (request.headers['x-admin-key'] != null ||
        (request.headers['accept'] ?? '').contains('application/json')) {
      return jsonResponse(200, json ?? {'ok': true});
    }
    return Response.found(fragment != null ? '$path#$fragment' : path);
  }

  /// Grants (or revokes, by setting planId='core') a plan for an account —
  /// the "Products" tab on the dashboard. Storage quota is updated to match
  /// the plan immediately (see kPlanQuotaBytes).
  Future<Response> _adminSetPlan(Request request) async {
    final raw = await _readCappedString(request, 64 * 1024) ?? '';
    Map<String, String> form = const {};
    try {
      form = Uri.splitQueryString(raw);
    } catch (_) {}
    final email = form['email']?.trim().toLowerCase();
    final planId = form['planId'];
    if (email == null || email.isEmpty) {
      return errorResponse(400, 'bad_request', 'email is required.');
    }
    if (planId == null || !kPlanQuotaBytes.containsKey(planId)) {
      return errorResponse(400, 'bad_plan',
          'planId must be one of: ${kPlanQuotaBytes.keys.join(', ')}.');
    }
    return store.lock.synchronized(() async {
      final userId = store.userIdByEmail[email];
      final user = userId == null ? null : store.usersById[userId];
      if (user == null) {
        return errorResponse(404, 'not_found', 'No account with that email.');
      }
      await lumina.settle(user.id, user.planId);
      user.planId = planId;
      user.quotaBytes = kPlanQuotaBytes[planId]!;
      await store.saveUsers();
      await lumina.settle(user.id, planId);
      await store.logActivity(
          'plan_granted', '$email was granted the $planId plan');
      return _adminFormResponse(request, '/admin',
          fragment: 'products',
          json: {'ok': true, 'planId': planId, 'quotaBytes': user.quotaBytes});
    });
  }

  /// Adds a purchased pack of extra AI tokens to an account — the "Grant AI
  /// credits" card on the Products tab. There is no payment provider yet, so
  /// the operator records a sale here once it has been paid.
  Future<Response> _adminGrantCredits(Request request) async {
    final raw = await _readCappedString(request, 64 * 1024) ?? '';
    Map<String, String> form = const {};
    try {
      form = Uri.splitQueryString(raw);
    } catch (_) {}
    final email = form['email']?.trim().toLowerCase();
    final pack = aiCreditPackById(form['packId']);
    if (email == null || email.isEmpty) {
      return errorResponse(400, 'bad_request', 'email is required.');
    }
    if (pack == null) {
      return errorResponse(400, 'bad_pack',
          'packId must be one of: ${kAiCreditPacks.map((p) => p.id).join(', ')}.');
    }
    final userId = store.userIdByEmail[email];
    if (userId == null || store.usersById[userId] == null) {
      return errorResponse(404, 'not_found', 'No account with that email.');
    }
    await aiUsage.addCredits(userId, pack.tokens);
    await store.logActivity('credits_granted',
        '$email was granted ${pack.tokens} AI credit tokens (${pack.id})');
    return _adminFormResponse(request, '/admin',
        fragment: 'products',
        json: {
          'ok': true,
          'balance': aiUsage.creditBalance(userId),
        });
  }

  /// Users tab → Actions → "Reset AI limits": empties the account's rolling
  /// 5-hour and weekly windows so its plan allowance is full again.
  /// Purchased credits are left alone.
  Future<Response> _adminResetAiLimits(Request request) async {
    Map<String, String> form = const {};
    try {
      form = Uri.splitQueryString(
          await _readCappedString(request, 64 * 1024) ?? '');
    } catch (_) {}
    final email = form['email']?.trim().toLowerCase();
    final userId = email == null ? null : store.userIdByEmail[email];
    if (userId == null || store.usersById[userId] == null) {
      return errorResponse(404, 'not_found', 'No account with that email.');
    }
    final weekly = aiUsage.unitsUsed(userId, const Duration(days: 7));
    await aiUsage.resetLimits(userId);
    await store.logActivity('ai_limits_reset',
        '$email had their AI limits reset ($weekly weekly units cleared)');
    return _adminFormResponse(request, '/admin',
        fragment: 'users', json: {'ok': true, 'clearedWeeklyUnits': weekly});
  }

  /// Proxies a "reload the groceries database" click to the supermarket-db
  /// API's own admin endpoint. Keeping this server in the middle means the
  /// groceries admin key stays in this process's environment — the dashboard
  /// page only ever carries this server's admin key.
  Future<Response> _adminGroceriesSync(Request request) async {
    if (!config.groceriesAdminEnabled) {
      return errorResponse(404, 'not_configured',
          'LUMA_GROCERIES_ADMIN_KEY is not set on this server.');
    }
    Map<String, String> form = const {};
    try {
      form = Uri.splitQueryString(
          await _readCappedString(request, 64 * 1024) ?? '');
    } catch (_) {}
    final market = form['market'];
    if (market != null &&
        market.isNotEmpty &&
        !const ['jumbo', 'ah', 'lidl', 'hoogvliet'].contains(market)) {
      return errorResponse(400, 'unknown_market', 'Unknown groceries market.');
    }

    final httpClient = HttpClient();
    try {
      final upstream = await httpClient
          .postUrl(Uri.parse('${config.groceriesUrl}/admin/sync'));
      upstream.headers.set('x-admin-key', config.groceriesAdminKey!);
      upstream.headers.contentType =
          ContentType('application', 'x-www-form-urlencoded');
      if (market != null && market.isNotEmpty) {
        upstream.write('market=${Uri.encodeQueryComponent(market)}');
      }
      final response =
          await upstream.close().timeout(const Duration(seconds: 30));
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode >= 400) {
        return Response(response.statusCode,
            body: body, headers: {'Content-Type': 'application/json'});
      }
      if (request.headers['x-admin-key'] != null) {
        return Response(200,
            body: body, headers: {'Content-Type': 'application/json'});
      }
      return Response.found('/admin#control');
    } catch (_) {
      return errorResponse(
          502, 'upstream_error', 'Could not reach the groceries server.');
    } finally {
      httpClient.close();
    }
  }

  /// Wipes and re-fetches the groceries catalog. Unlike [_adminGroceriesSync]
  /// (incremental), this deletes existing rows for the chosen scope first, so
  /// stale unavailable products don't linger. Proxied so the groceries admin
  /// key never leaves this process.
  Future<Response> _adminGroceriesReload(Request request) async {
    if (!config.groceriesAdminEnabled) {
      return errorResponse(404, 'not_configured',
          'LUMA_GROCERIES_ADMIN_KEY is not set on this server.');
    }
    Map<String, String> form = const {};
    try {
      form = Uri.splitQueryString(
          await _readCappedString(request, 64 * 1024) ?? '');
    } catch (_) {}
    final market = form['market'];

    final httpClient = HttpClient();
    try {
      final upstream = await httpClient
          .postUrl(Uri.parse('${config.groceriesUrl}/admin/database/reload'));
      upstream.headers.set('x-admin-key', config.groceriesAdminKey!);
      upstream.headers.contentType =
          ContentType('application', 'x-www-form-urlencoded');
      if (market != null && market.isNotEmpty) {
        upstream.write('market=${Uri.encodeQueryComponent(market)}');
      }
      final response =
          await upstream.close().timeout(const Duration(seconds: 30));
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode >= 400) {
        return Response(response.statusCode,
            body: body, headers: {'Content-Type': 'application/json'});
      }
      if (request.headers['x-admin-key'] != null) {
        return Response(200,
            body: body, headers: {'Content-Type': 'application/json'});
      }
      return Response.found('/admin#control');
    } catch (_) {
      return errorResponse(
          502, 'upstream_error', 'Could not reach the groceries server.');
    } finally {
      httpClient.close();
    }
  }

  /// Fetches the groceries server's sync status (product counts + recent
  /// sync runs) for the Control panel tab, again by proxy so the key stays
  /// server-side. Reports `configured: false` instead of erroring when the
  /// operator hasn't wired the groceries server up.
  Future<Response> _adminGroceriesStatus(Request request) async {
    if (!config.groceriesAdminEnabled) {
      return jsonResponse(200, {'configured': false});
    }
    final httpClient = HttpClient();
    try {
      final upstream = await httpClient
          .getUrl(Uri.parse('${config.groceriesUrl}/admin/sync/status'));
      upstream.headers.set('x-admin-key', config.groceriesAdminKey!);
      final response =
          await upstream.close().timeout(const Duration(seconds: 15));
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode != 200) {
        return errorResponse(502, 'upstream_error',
            'Groceries server returned ${response.statusCode}.');
      }
      return Response(200,
          body: '{"configured":true,"status":$body}',
          headers: {'Content-Type': 'application/json'});
    } catch (_) {
      return errorResponse(
          502, 'upstream_error', 'Could not reach the groceries server.');
    } finally {
      httpClient.close();
    }
  }

  /// The "Update & restart server" button. All of it — the phase model, the
  /// request handling and the dashboard's script — lives in
  /// deploy_console.dart; see [DeployConsole] for why a deploy can't run
  /// inside this container.
  late final DeployConsole _deploy = DeployConsole(
    dataDir: config.dataDir,
    repoPathConfigured: config.repoPathConfigured,
  );

  /// The "System updates" button. Lives in update_check.dart for the same
  /// reason as [_deploy]: it needs deploy-watcher.sh on the host to run
  /// `apt`/`ubuntu-drivers` against the actual Ubuntu Desktop install and
  /// restart the server and wiki, not this container's own filesystem.
  late final UpdateCheckConsole _updateCheck = UpdateCheckConsole(
    dataDir: config.dataDir,
    repoPathConfigured: config.repoPathConfigured,
    startedAt: _startedAt,
  );

  /// The header's Start / Restart / Shut down buttons; see power_console.dart.
  late final PowerConsole _power = PowerConsole(
    dataDir: config.dataDir,
    repoPath: config.repoPath,
    startedAt: _startedAt,
  );

  /// Set when the Api is built at startup — not lazily like [_updateCheck],
  /// whose first use may come long after the process started.
  final DateTime _startedAt = DateTime.now();

  // ---------------------------------------------------------------------
  // Website (wiki) editor — /admin/website
  //
  // Edits only Markdown files under source/src/content in the mounted wiki
  // checkout; the served static output is never written directly. Publishing
  // drops a .build-request flag that a separate builder container picks up
  // (git commit → astro build → rsync into site/), so this process needs no
  // node, docker, or shell access to publish.
  // ---------------------------------------------------------------------

  /// One or more lowercase slug segments: `wiki/simply-cozy`, `blog/luma-1-1`.
  static final _wikiPageRe =
      RegExp(r'^[a-z0-9][a-z0-9._-]*(/[a-z0-9][a-z0-9._-]*)*$');

  String get _wikiContentPath => '${config.wikiDir}/source/src/content';

  /// Resolves a page name to its Markdown file, or null if the name is
  /// invalid. The regex already forbids `..`, empty segments, and leading
  /// dots, but the canonical-path containment check is kept as a second
  /// line of defense.
  File? _wikiPageFile(String page) {
    if (page.length > 200 || !_wikiPageRe.hasMatch(page)) return null;
    if (page.contains('..')) return null;
    final root = Directory(_wikiContentPath).absolute.path;
    final file = File('$_wikiContentPath/$page.md');
    if (!file.absolute.path.replaceAll('\\', '/').startsWith('$root/')) {
      return null;
    }
    return file;
  }

  /// CSRF guard for the state-changing website endpoints: the session cookie
  /// is SameSite=Strict, and on top of that the Origin header must match the
  /// Host we were reached on. Browser form posts always send Origin.
  ///
  /// The dashboard's `Referrer-Policy: no-referrer` makes browsers send
  /// `Origin: null` on its own form posts, so a null Origin falls back to
  /// Sec-Fetch-Site, which pages cannot set. A sandboxed or foreign page
  /// reports `cross-site` there and stays refused.
  /// [handler] behind the same Origin check as the website editor's posts.
  /// The fish editor commits to GitHub and spends AI credit, so a request
  /// another site makes with the operator's cookie must never reach it.
  FutureOr<Response> Function(Request) _sameOriginOnly(
          FutureOr<Response> Function(Request) handler) =>
      (request) => _sameOrigin(request)
          ? handler(request)
          : errorResponse(403, 'bad_origin', 'Cross-origin request rejected.');

  /// The fish editor's provider, model and effort pickers: every provider
  /// with its models, and whether the server holds its key.
  Future<Response> _adminFishProviders(Request request) async {
    final configured = config.configuredAiUpstreams;
    final catalogById = {for (final model in aiCatalog.models) model.id: model};
    Map<String, Object?> entry(String id, AiModel? model) => {
          'id': id,
          'name': model?.name ?? id,
          if (model != null) 'efforts': model.supportedEfforts,
          if (model?.defaultEffort != null) 'defaultEffort': model!.defaultEffort,
          if (model != null) 'images': model.inputModalities.contains('image'),
          if (model?.inputPricePerM != null) 'input': model!.inputPricePerM,
          if (model?.outputPricePerM != null) 'output': model!.outputPricePerM,
        };
    final google = {
      ...kDefaultAiModeModels[AiUpstream.google]!.values,
      if (configured.contains(AiUpstream.google))
        ...await _googleModelIdsForSuggestions(),
    };
    return jsonResponse(200, {
      'efforts': ['', 'none', 'minimal', 'low', 'medium', 'high', 'xhigh'],
      'providers': [
        {
          'id': AiUpstream.openrouter.name,
          'label': AiUpstream.openrouter.label,
          'configured': configured.contains(AiUpstream.openrouter),
          'models': [
            for (final model in aiCatalog.routingModels)
              entry(model.id, catalogById[model.id] ?? model),
          ],
        },
        {
          'id': AiUpstream.google.name,
          'label': AiUpstream.google.label,
          'configured': configured.contains(AiUpstream.google),
          'models': [for (final id in google) entry(id, catalogById['google/$id'])],
        },
      ],
    });
  }

  /// The fish editor's host picker: every endpoint OpenRouter can send
  /// `?model=` to, cheapest first, with the price it charges there.
  Future<Response> _adminFishHosts(Request request) async {
    final model = request.url.queryParameters['model'] ?? '';
    if (!isValidAiModelId(model) || !model.contains('/')) {
      return errorResponse(400, 'bad_request', 'Pick an OpenRouter model.');
    }
    final endpoints = [...?await _openRouterEndpoints(model, fetch: true)]
      ..sort((a, b) => (a.input + a.output).compareTo(b.input + b.output));
    return jsonResponse(200, {
      'hosts': [
        for (final e in endpoints)
          if (e.tag != null)
            {
              'tag': e.tag,
              'name': e.provider,
              if (e.quantization != null) 'quantization': e.quantization,
              'input': e.input,
              'output': e.output,
              if (e.discount > 0) 'discount': e.discount,
              'up': e.up,
            },
      ],
    });
  }

  bool _sameOrigin(Request request) {
    final origin = request.headers['origin'];
    if (origin == null) return request.headers['x-admin-key'] != null;
    if (origin == 'null') {
      return request.headers['sec-fetch-site'] == 'same-origin';
    }
    final host = request.headers['host'] ?? request.requestedUri.authority;
    final uri = Uri.tryParse(origin);
    return uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.userInfo.isEmpty &&
        uri.path.isEmpty &&
        !uri.hasQuery &&
        !uri.hasFragment &&
        uri.authority.toLowerCase() == host.toLowerCase();
  }

  Response? _wikiUnavailable() {
    if (!config.wikiEnabled) {
      return errorResponse(404, 'not_found',
          'Website editing is not configured (LUMA_WIKI_DIR unset).');
    }
    if (!Directory(_wikiContentPath).existsSync()) {
      return errorResponse(
          500,
          'wiki_missing',
          'Wiki source not found at $_wikiContentPath — run deploy.sh once '
              'to upload it.');
    }
    return null;
  }

  Future<Response> _adminWebsiteIndex(Request request) async {
    final unavailable = _wikiUnavailable();
    if (unavailable != null) return unavailable;

    final root = Directory(_wikiContentPath);
    final prefix = '${root.path}/';
    final pages = <String>[];
    await for (final entity in root.list(recursive: true, followLinks: false)) {
      if (entity is! File || !entity.path.endsWith('.md')) continue;
      final normalized = entity.path.replaceAll('\\', '/');
      if (!normalized.startsWith(prefix)) continue;
      pages.add(normalized
          .substring(prefix.length)
          .replaceFirst(RegExp(r'\.md$'), ''));
    }
    pages.sort();
    final pageSet = pages.toSet();

    // Scan every page's body for links to a wiki/blog/admin-editor page that
    // doesn't exist yet, so a page like simply-cozy can reference
    // "coffee-machine" before that page is created and the tree shows it as
    // a pending stub instead of the link silently going nowhere.
    final referencedMissing = <String>{};
    final linkRe = RegExp(r'\]\(([^)\s]+)\)');
    for (final p in pages) {
      final file = _wikiPageFile(p);
      if (file == null) continue;
      String content;
      try {
        content = await file.readAsString();
      } catch (_) {
        continue;
      }
      for (final m in linkRe.allMatches(content)) {
        final uri = Uri.tryParse(m[1]!);
        if (uri == null) continue;
        final path = uri.path;
        String? target;
        if (path.startsWith('/admin/website/')) {
          target = path.substring('/admin/website/'.length);
        } else if (path.startsWith('/wiki/') || path.startsWith('/blog/')) {
          target = path.substring(1);
        }
        if (target == null) continue;
        target = target.replaceAll(RegExp(r'/+$'), '');
        if (target.isEmpty || !_wikiPageRe.hasMatch(target)) continue;
        if (pageSet.contains(target)) continue; // already a real page
        referencedMissing.add(target);
      }
    }

    // Group by top-level folder — each is a content collection (wiki, blog…).
    final byCollection = <String, List<String>>{};
    for (final p in pages) {
      final slash = p.indexOf('/');
      final collection = slash > 0 ? p.substring(0, slash) : p;
      (byCollection[collection] ??= []).add(p);
    }
    for (final target in referencedMissing) {
      final slash = target.indexOf('/');
      final collection = slash > 0 ? target.substring(0, slash) : target;
      // A link to a collection with no real pages yet still gets its own
      // section (empty count, all-phantom tree) — that's a useful signal
      // too, e.g. a typo'd collection name in a link.
      byCollection.putIfAbsent(collection, () => []);
    }
    final collectionNames = {'wiki': 'Wiki', 'blog': 'Devlog'};

    // The team roster is data, not a Markdown page, so it never shows up in
    // the tree above — surface it here with its own count instead.
    var teamCount = 0;
    if (await _wikiTeamFile.exists()) {
      try {
        final decoded = jsonDecode(await _wikiTeamFile.readAsString());
        if (decoded is Map && decoded['members'] is List) {
          teamCount = (decoded['members'] as List).length;
        }
      } catch (_) {}
    }

    // The Fishing Waters fish library is generated data too (refreshed from
    // the game repo by the button below), so summarise what's live.
    var fishSummary = 'Not refreshed on this server yet.';
    if (await _wikiFishCatalogFile.exists()) {
      try {
        final decoded = jsonDecode(await _wikiFishCatalogFile.readAsString());
        final species = decoded['species'] as List;
        final models = species.where((s) => s is Map && s['model'] == true);
        final source = decoded['source'] as Map;
        final refreshed = DateTime.tryParse('${source['refreshed']}');
        final commit = source['commit'];
        fishSummary = '${species.length} species, ${models.length} with '
            '3D models'
            '${commit is String ? ' · game @ ${_htmlEscape(commit)}' : ''}'
            '${refreshed != null ? ' · refreshed ${refreshed.toUtc().toIso8601String().substring(0, 16).replaceFirst('T', ' ')} UTC' : ''}';
      } catch (_) {}
    }

    final sections = byCollection.entries.map((entry) {
      final collection = entry.key;
      final name = collectionNames[collection] ?? collection;
      final tree = _WikiTreeNode();
      for (final p in entry.value) {
        final rel = p.contains('/') ? p.substring(p.indexOf('/') + 1) : p;
        var node = tree;
        for (final segment in rel.split('/')) {
          node = node.children.putIfAbsent(segment, () => _WikiTreeNode());
        }
        node.pagePath = p;
      }
      for (final target
          in referencedMissing.where((t) => t.startsWith('$collection/'))) {
        final rel = target.substring(collection.length + 1);
        var node = tree;
        for (final segment in rel.split('/')) {
          node = node.children.putIfAbsent(segment, () => _WikiTreeNode());
        }
        if (node.pagePath == null) node.phantomPath = target;
      }
      final newDevlogBtn = collection == 'blog'
          ? '<a href="/admin/website/new-devlog" class="btn btn-primary btn-sm">'
              '+ New devlog</a>'
          : '';
      final newPageHint = collection == 'wiki'
          ? '<p class="hint tree-hint">New page: open '
              '<code>/admin/website/wiki/&lt;name&gt;</code> — nest it under an '
              'existing page the same way, e.g. '
              '<code>wiki/simply-cozy/&lt;name&gt;</code>. Link to a page that '
              'doesn\'t exist yet and it shows up below as '
              '<span class="tree-phantom-badge">not created</span> with a '
              'shortcut to make it.</p>'
          : '';
      return '<section class="site-collection" data-collection="${_htmlEscape(collection)}">'
          '<div class="tree-head">'
          '<div><h2><span>${_htmlEscape(name)}</span><span class="count-pill">${entry.value.length}</span></h2>'
          '<p class="site-collection-sub">Pages in ${_htmlEscape(name)}</p></div>'
          '$newDevlogBtn'
          '</div>'
          '<div class="tree">${_renderWikiTree(tree.children, collection: collection)}</div>'
          '$newPageHint'
          '</section>';
    }).join();

    return Response(200,
        body: '<!doctype html><html><head><meta charset="utf-8">'
            '<meta name="viewport" content="width=device-width, initial-scale=1">'
            '$_adminFavicon'
            '<title>luma admin — website</title>'
            '<style>$_adminCss$_wikiTreeCss</style></head>'
            '<body class="site-admin"><div class="wrap site-wrap">'
            '<header class="site-header">'
            '<div><a class="site-back" href="/admin">← Admin dashboard</a>'
            '<p class="site-eyebrow">Luma / Website</p>'
            '<h1>Website content</h1>'
            '<p class="site-intro">Edit your pages, manage the team and publish changes.</p></div>'
            '<div class="site-header-mark" aria-hidden="true">✦</div>'
            '</header>'
            '<div class="site-overview" aria-label="Website overview">'
            '<div><strong>${pages.length}</strong><span>Pages</span></div>'
            '<div><strong>${byCollection.length}</strong><span>Collections</span></div>'
            '<div><strong>$teamCount</strong><span>Team members</span></div>'
            '</div>'
            '<div class="site-layout"><main class="site-content">'
            '<div class="site-content-head"><div><p class="site-eyebrow">Content library</p>'
            '<h2>Pages &amp; collections</h2></div>'
            '<label class="site-search" id="siteSearchWrap" hidden>'
            '<span class="site-search-icon" aria-hidden="true">⌕</span>'
            '<span class="site-sr-only">Search pages</span>'
            '<input id="siteSearch" type="search" placeholder="Search pages…" autocomplete="off">'
            '</label></div>'
            '<p class="site-content-help">Choose a page to edit. Expand a collection to see nested pages.</p>'
            '<p id="siteSearchEmpty" class="site-empty" hidden>No pages match your search.</p>'
            '$sections'
            '</main><aside class="site-sidebar" aria-label="Website management">'
            '<section class="site-side-card"><p class="site-eyebrow">People</p>'
            '<h2>Team roster</h2>'
            '<p>Manage the people and profiles shown on the team page.</p>'
            '<a href="/admin/website/team" class="btn btn-ghost">Edit roster <span aria-hidden="true">→</span></a>'
            '</section>'
            '<section class="site-side-card"><p class="site-eyebrow">Fishing Waters</p>'
            '<h2>Fish library</h2>'
            '<p>Pull every species, its catch data and its in-game 3D model from the '
            'Fishing Waters repo on GitHub, then rebuild and publish the site. '
            'Progress shows under Publish changes.</p>'
            '<p class="site-fish-summary">$fishSummary</p>'
            '<form method="post" action="/admin/website/fish-refresh">'
            '<button type="submit" class="btn btn-ghost">Refresh fish library <span aria-hidden="true">↻</span></button></form>'
            '</section>'
            '<section class="site-side-card site-publish"><p class="site-eyebrow">Go live</p>'
            '<h2>Publish changes</h2>'
            '<p>Saved edits remain drafts until you publish. Publishing commits the changes, rebuilds the site and puts it live.</p>'
            '<form method="post" action="/admin/website/build">'
            '<button type="submit" class="btn btn-primary">Publish site <span aria-hidden="true">↗</span></button></form>'
            '<span id="buildbadge" class="badge" style="display:none"></span>'
            '<pre id="buildlog" class="log" style="display:none;margin-top:12px"></pre>'
            '</section></aside></div>'
            '<script>$_wikiBuildScript$_wikiIndexScript</script>'
            '</div></body></html>',
        headers: {'Content-Type': 'text/html; charset=utf-8'});
  }

  /// Renders one level of the page tree. A node with children becomes an
  /// expandable `<details>` (native disclosure semantics — keyboard and
  /// screen-reader accessible with zero extra JS). A childless node is
  /// either a real page (only created while walking toward one) or a
  /// "phantom" — a page some other page links to that doesn't exist yet.
  String _renderWikiTree(Map<String, _WikiTreeNode> nodes,
      {int depth = 0, required String collection}) {
    final keys = nodes.keys.toList()..sort();
    final buf = StringBuffer();
    for (final key in keys) {
      final node = nodes[key]!;
      final label = _htmlEscape(key);
      final isPhantom = node.pagePath == null && node.phantomPath != null;
      if (node.children.isNotEmpty) {
        final selfRow = node.pagePath != null
            ? '<div class="tree-row tree-self">'
                '<a href="/admin/website/${_htmlEscape(node.pagePath!)}">'
                'This page<span class="tree-self-name"> — $label</span></a></div>'
            : (isPhantom ? _phantomRow(label, node.phantomPath!) : '');
        buf.write('<details class="tree-node">'
            '<summary><span class="tree-toggle" aria-hidden="true"></span>'
            '<span class="tree-label">$label</span></summary>'
            '<div class="tree-children">'
            '$selfRow'
            '${_renderWikiTree(node.children, depth: depth + 1, collection: collection)}'
            '</div></details>');
      } else if (isPhantom) {
        buf.write(_phantomRow(label, node.phantomPath!));
      } else {
        final deleteBtn = collection == 'blog'
            ? '<form class="tree-delete-form" method="post" '
                'action="/admin/website/${_htmlEscape(node.pagePath!)}/delete" '
                'onsubmit="return confirm(\'Delete this devlog post? This '
                'cannot be undone.\')">'
                '<button class="tree-delete" type="submit">Delete</button>'
                '</form>'
            : '';
        buf.write('<div class="tree-row tree-leaf">'
            '<a href="/admin/website/${_htmlEscape(node.pagePath!)}">$label</a>'
            '<a class="tree-edit" href="/admin/website/${_htmlEscape(node.pagePath!)}">Edit</a>'
            '$deleteBtn'
            '</div>');
      }
    }
    return buf.toString();
  }

  /// A page some other page links to, that doesn't have a file yet —
  /// dimmed, dashed, with a shortcut straight into a blank editor for it.
  String _phantomRow(String label, String phantomPath) =>
      '<div class="tree-row tree-leaf tree-phantom">'
      '<a class="tree-phantom-link" href="/admin/website/${_htmlEscape(phantomPath)}">'
      '$label</a>'
      '<span class="tree-phantom-badge">not created</span>'
      '<a class="tree-edit" href="/admin/website/${_htmlEscape(phantomPath)}">Create</a>'
      '</div>';

  static const _wikiTreeCss = r'''
.tree-head{display:flex;align-items:center;justify-content:space-between;
gap:12px;padding:6px 6px 2px;margin-bottom:2px}
.tree-head h2{display:flex;align-items:center;gap:8px;margin:0;padding:0}
.count-pill{display:inline-flex;align-items:center;justify-content:center;
min-width:20px;height:20px;padding:0 6px;border-radius:999px;background:#241e3c;
color:#a89fd6;font-size:11px;font-weight:700;font-variant-numeric:tabular-nums}
.tree{padding:2px 6px 8px}
.tree-row{display:flex;align-items:center;justify-content:space-between;gap:10px;
min-height:40px;padding:0 10px 0 30px;border-radius:8px}
.tree-row:hover{background:#1a1530}
.tree-row a{color:#d3cef0;text-decoration:none;font-size:13.5px;
padding:8px 0;flex:1;min-width:0;overflow:hidden;text-overflow:ellipsis;
white-space:nowrap}
.tree-row a:hover{color:#ece8f7;text-decoration:underline}
.tree-row a:focus-visible{outline:2px solid #8a7ee0;outline-offset:2px;
border-radius:4px}
.tree-edit{flex:none!important;font-size:11px!important;font-weight:600;
color:#8d86a8!important;text-decoration:none!important;padding:4px 10px!important;
border-radius:999px;border:1px solid #262038;opacity:0;transition:opacity .12s}
.tree-row:hover .tree-edit,.tree-row:focus-within .tree-edit{opacity:1}
.tree-edit:hover{border-color:#463d6b;color:#ece8f7!important}
.tree-delete-form{flex:none;margin:0}
.tree-delete{flex:none;font:inherit;font-size:11px!important;font-weight:600;
color:#b08d8d!important;background:none;cursor:pointer;padding:4px 10px!important;
border-radius:999px;border:1px solid #262038;opacity:0;transition:opacity .12s,
border-color .12s,color .12s}
.tree-row:hover .tree-delete,.tree-row:focus-within .tree-delete{opacity:1}
.tree-delete:hover{border-color:#7a3d3d;color:#e08d8d!important}
.tree-node{position:relative}
.tree-node > summary{list-style:none;display:flex;align-items:center;gap:8px;
min-height:40px;padding:0 10px;border-radius:8px;cursor:pointer;user-select:none;
font-size:13.5px;font-weight:600;color:#c7c1e6}
.tree-node > summary::-webkit-details-marker{display:none}
.tree-node > summary:hover{background:#1a1530}
.tree-node > summary:focus-visible{outline:2px solid #8a7ee0;outline-offset:-2px}
.tree-toggle{flex:none;width:16px;height:16px;position:relative}
.tree-toggle::before{content:'';position:absolute;left:3px;top:6px;
border:4px solid transparent;border-left-color:#7f7898;border-right:none;
transition:transform .15s var(--ease-out,ease)}
.tree-node[open] > summary .tree-toggle::before{transform:rotate(90deg)
translate(2px,-2px)}
.tree-children{position:relative;margin-left:19px;padding-left:12px;
border-left:1px solid #262038}
.tree-children .tree-row,.tree-children .tree-node>summary{padding-left:11px}
.tree-self{opacity:.85}
.tree-self a{font-style:italic}
.tree-self-name{font-style:normal}
.tree-hint{margin:8px 6px 0;padding-top:10px;border-top:1px solid #1d1830}
.tree-hint code{background:#1a1530;border:1px solid #262038;border-radius:5px;
padding:1px 6px;font-size:11.5px;color:#c7c1e6}
.tree-hint .tree-phantom-badge{position:relative;top:-1px}
.tree-phantom-link{color:#9089b0!important;font-style:italic}
.tree-phantom-link:hover{color:#c7c1e6!important}
.tree-phantom-badge{flex:none;font-size:10px;font-weight:700;
letter-spacing:.03em;text-transform:uppercase;color:#e0c87e;
background:rgba(224,200,126,.12);border:1px dashed rgba(224,200,126,.4);
border-radius:999px;padding:2px 8px}

/* Website content library */
.site-wrap{max-width:1400px;padding-top:30px}
.site-header{display:flex;justify-content:space-between;align-items:flex-end;gap:24px;padding:0 0 25px;border-bottom:1px solid #302941}
.site-back{display:inline-flex;color:#bcb3de;font-size:13px;text-decoration:none;margin-bottom:27px}
.site-back:hover{color:#fff}.site-back:focus-visible,.site-content a:focus-visible,.site-sidebar a:focus-visible,.site-sidebar button:focus-visible{outline:2px solid #b4a6ff;outline-offset:3px}
.site-eyebrow{color:#a89bd4;font-size:11px;font-weight:700;letter-spacing:.12em;text-transform:uppercase;margin:0 0 7px}
.site-header h1{font-size:32px;letter-spacing:-.035em;line-height:1.15}
.site-intro{color:#b0a8c6;margin:9px 0 0;font-size:14px}
.site-header-mark{display:grid;place-items:center;width:62px;height:62px;border:1px solid #41365f;border-radius:17px;background:#201a33;color:#c3b7ff;font-size:30px}
.site-overview{display:flex;gap:0;padding:20px 0 23px;border-bottom:1px solid #302941;margin-bottom:32px}
.site-overview>div{display:flex;align-items:baseline;gap:9px;padding:0 26px;border-left:1px solid #302941}
.site-overview>div:first-child{padding-left:0;border-left:0}.site-overview strong{font-size:20px;font-variant-numeric:tabular-nums;line-height:1}
.site-overview span{font-size:12px;color:#aaa2bf}
.site-layout{display:grid;grid-template-columns:minmax(0,1fr) 290px;gap:26px;align-items:start}
.site-content{min-width:0}.site-content-head{display:flex;align-items:end;justify-content:space-between;gap:20px}
.site-content-head h2,.site-side-card h2{font-size:19px;line-height:1.25;letter-spacing:-.02em;text-transform:none;color:#ece8f7;margin:0}
.site-content-help{color:#a69ebc;font-size:13px;margin:8px 0 18px}
.site-search{display:flex;align-items:center;gap:8px;width:250px;max-width:100%;padding:0 11px;border:1px solid #3a3151;border-radius:9px;background:#151120;color:#aaa2bf}
.site-search[hidden],.site-empty[hidden],.site-collection[hidden],.tree-row[hidden],.tree-node[hidden]{display:none}
.site-search:focus-within{border-color:#a698f2;box-shadow:0 0 0 3px rgba(166,152,242,.14)}
.site-search-icon{font-size:22px;line-height:1}.site-search input{width:100%;min-width:0;min-height:40px;background:transparent;border:0;outline:0;color:#eee9ff;font:inherit;font-size:13px}
.site-search input::placeholder{color:#a49ab9;opacity:1}.site-sr-only{position:absolute;width:1px;height:1px;padding:0;margin:-1px;overflow:hidden;clip:rect(0,0,0,0);white-space:nowrap;border:0}
.site-empty{padding:18px;border:1px dashed #423958;border-radius:10px;color:#b6adc9}
.site-collection{background:#171322;border:1px solid #302941;border-radius:13px;margin-bottom:14px;overflow:hidden}
.site-collection .tree-head{padding:17px 18px 14px;margin:0;border-bottom:1px solid #302941}
.site-collection .tree-head h2{font-size:15px;letter-spacing:0;text-transform:none;color:#eeeaf9}
.site-collection-sub{margin:4px 0 0;font-size:12px;color:#a79fba}
.site-collection .tree{padding:8px}
.site-collection .tree-row,.site-collection .tree-node>summary{min-height:43px}
.site-collection .tree-row a,.site-collection .tree-node>summary{font-size:13.5px;color:#dfdaf0}
.site-collection .tree-edit,.site-collection .tree-delete{opacity:1;border-radius:7px;color:#c4bcdb!important;border-color:#403753;padding:5px 10px!important}
.site-collection .tree-delete{color:#e4aaaa!important}.site-collection .tree-delete:focus-visible{outline:2px solid #b4a6ff;outline-offset:2px}
.site-collection .tree-hint{margin:0;padding:13px 18px 16px;border-color:#302941;color:#aaa2bc;line-height:1.6}
.site-sidebar{display:grid;gap:14px}.site-side-card{background:#171322;border:1px solid #302941;border-radius:13px;padding:20px}
.site-side-card p:not(.site-eyebrow){color:#b0a8c4;font-size:13px;line-height:1.6;margin:10px 0 18px}
.site-side-card p.site-fish-summary{margin-top:-6px;font-size:12px;color:#8e86a6}
.site-side-card .btn{display:inline-flex;align-items:center;justify-content:center;gap:9px;min-height:38px;text-decoration:none}
.site-publish{border-color:#4a3d70;background:#1b162a}.site-publish form{margin:0}.site-publish .badge{margin-top:12px}
.site-publish .log{max-width:100%;overflow:auto;white-space:pre-wrap;overflow-wrap:anywhere}
@media(max-width:850px){.site-layout{grid-template-columns:1fr}.site-sidebar{grid-template-columns:repeat(2,minmax(0,1fr))}}
@media(max-width:560px){.site-wrap{padding:20px 16px 40px}.site-header-mark{display:none}.site-header h1{font-size:27px}.site-back{margin-bottom:22px}.site-overview{gap:12px;justify-content:space-between}.site-overview>div{display:flex;flex-direction:column;gap:5px;padding:0 10px}.site-content-head{align-items:stretch;flex-direction:column;gap:14px}.site-search{width:100%}.site-sidebar{grid-template-columns:1fr}.site-collection .tree-head{flex-wrap:wrap}.site-collection .tree-row{padding-left:10px}.site-collection .tree-children{margin-left:10px;padding-left:7px}}
''';

  static const _wikiIndexScript = r'''
(function () {
  var search = document.getElementById('siteSearch');
  var wrap = document.getElementById('siteSearchWrap');
  var empty = document.getElementById('siteSearchEmpty');
  if (!search || !wrap || !empty) return;
  var sections = Array.prototype.slice.call(document.querySelectorAll('.site-collection'));
  var previous = new WeakMap(), filtering = false;
  wrap.hidden = false;
  function filterTree(container, prefix, query) {
    var any = false;
    Array.prototype.forEach.call(container.children, function (child) {
      if (child.classList.contains('tree-row')) {
        var link = child.querySelector('a');
        var path = link ? link.getAttribute('href').toLowerCase() : '';
        var match = (prefix + ' ' + path).indexOf(query) !== -1;
        child.hidden = !match;
        any = any || match;
      } else if (child.classList.contains('tree-node')) {
        var label = child.querySelector('summary .tree-label').textContent.toLowerCase();
        var children = child.querySelector('.tree-children');
        var match = filterTree(children, prefix + '/' + label, query);
        child.hidden = !match;
        if (match) child.open = true;
        any = any || match;
      }
    });
    return any;
  }
  search.addEventListener('input', function () {
    var query = search.value.trim().toLowerCase();
    if (query && !filtering) {
      document.querySelectorAll('.tree-node').forEach(function (node) { previous.set(node, node.open); });
      filtering = true;
    }
    if (!query) {
      sections.forEach(function (section) {
        section.hidden = false;
        section.querySelectorAll('.tree-row,.tree-node').forEach(function (node) {
          node.hidden = false;
          if (node.classList.contains('tree-node') && filtering) node.open = previous.get(node) || false;
        });
      });
      filtering = false;
      empty.hidden = true;
      return;
    }
    var any = false;
    sections.forEach(function (section) {
      var prefix = section.dataset.collection.toLowerCase();
      var match = filterTree(section.querySelector('.tree'), prefix, query);
      section.hidden = !match;
      any = any || match;
    });
    empty.hidden = any;
  });
})();
''';

  /// Page name from the request path, e.g. /admin/website/wiki/simply-cozy
  /// → "wiki/simply-cozy". The single-arg [_requireAdmin] wrapper hides the
  /// router's path parameter, so it is re-derived here.
  static String _wikiPageOf(Request request) {
    const prefix = 'admin/website/';
    final path = request.url.path;
    return path.startsWith(prefix) ? path.substring(prefix.length) : '';
  }

  Future<Response> _adminWebsiteEditor(Request request) async {
    final unavailable = _wikiUnavailable();
    if (unavailable != null) return unavailable;
    final page = _wikiPageOf(request);
    final file = _wikiPageFile(page);
    if (file == null) {
      return errorResponse(400, 'bad_page',
          'Invalid page name. Use lowercase letters, digits, dashes, and "/".');
    }
    final exists = await file.exists();
    final content = exists ? await file.readAsString() : '';
    // JSON-embedded into a <script>; <-escape closes the XSS door of a
    // literal "</script>" inside page content.
    final initial = jsonEncode({
      'page': page,
      'content': content,
      'isNew': !exists,
      // The editing chrome rides along with the page content: the surface
      // lives in a srcdoc iframe, which has no URL of its own to resolve a
      // stylesheet against, so its CSS is handed to the client instead.
      'frameCss': _wikiFrameCss,
    }).replaceAll('<', '\\u003c');

    return Response(200,
        body: '<!doctype html><html><head><meta charset="utf-8">'
            '<meta name="viewport" content="width=device-width, initial-scale=1">'
            '$_adminFavicon'
            '<title>edit — ${_htmlEscape(page)}</title>'
            '<style>$_wikiEditorCss</style></head>'
            '<body>'
            '<header class="ed-top">'
            '<a class="ed-back" href="/admin/website" aria-label="All pages" '
            'title="All pages">'
            '<svg viewBox="0 0 16 16" aria-hidden="true">'
            '<path d="M9.5 3.5 5 8l4.5 4.5"/></svg></a>'
            '<h1 class="ed-name">${_htmlEscape(page)}</h1>'
            '<span id="status" class="ed-status" role="status" '
            'aria-live="polite"></span>'
            '<button id="undobtn" class="ed-undo" type="button" hidden>Undo</button>'
            '<div class="ed-actions">'
            '<button id="setbtn" class="ed-btn" type="button" '
            'aria-expanded="false" aria-controls="ed-panel">'
            '<svg viewBox="0 0 16 16" aria-hidden="true">'
            '<circle cx="8" cy="8" r="2.1"/>'
            '<path d="M8 1.6v1.7M8 12.7v1.7M2.5 8H4.2M11.8 8h1.7'
            'M4.1 4.1l1.2 1.2M10.7 10.7l1.2 1.2M11.9 4.1l-1.2 1.2'
            'M5.3 10.7l-1.2 1.2"/></svg><span>Page settings</span></button>'
            '<button id="savebtn" class="ed-btn" type="button">Save</button>'
            '<button id="pubbtn" class="ed-btn ed-primary" type="button">'
            'Save &amp; publish</button>'
            '</div></header>'
            '<div class="ed-format" role="toolbar" aria-label="Formatting">'
            '<button class="ed-fmt" type="button" data-fmt="bold" data-block '
            'title="Bold (Ctrl+B)" aria-label="Bold"><strong>B</strong></button>'
            '<button class="ed-fmt" type="button" data-fmt="italic" data-block '
            'title="Italic (Ctrl+I)" aria-label="Italic"><em>I</em></button>'
            '<button class="ed-fmt ed-fmt-t" type="button" data-fmt="code" '
            'data-block title="Inline code" aria-label="Inline code">'
            '<svg viewBox="0 0 16 16" aria-hidden="true">'
            '<path d="M6 3.5 2.5 8 6 12.5M10 3.5 13.5 8 10 12.5"/></svg></button>'
            '<span class="ed-fmt-sep"></span>'
            '<button class="ed-fmt" type="button" data-fmt="h2" data-block '
            'title="Heading" aria-label="Heading level 2">H2</button>'
            '<button class="ed-fmt" type="button" data-fmt="h3" data-block '
            'title="Subheading" aria-label="Heading level 3">H3</button>'
            '<button class="ed-fmt ed-fmt-t" type="button" data-fmt="list" '
            'data-block title="Bullet list" aria-label="Bullet list">'
            '<svg viewBox="0 0 16 16" aria-hidden="true">'
            '<path d="M6 4h8M6 8h8M6 12h6"/>'
            '<circle class="f" cx="3" cy="4" r="1"/>'
            '<circle class="f" cx="3" cy="8" r="1"/>'
            '<circle class="f" cx="3" cy="12" r="1"/></svg></button>'
            '<button class="ed-fmt ed-fmt-t" type="button" data-fmt="quote" '
            'data-block title="Quote" aria-label="Block quote">'
            '<svg viewBox="0 0 16 16" aria-hidden="true">'
            '<path d="M3 3.5v9" stroke-width="2.2"/>'
            '<path d="M6.8 5.5h6.4M6.8 8h6.4M6.8 10.5h4"/></svg></button>'
            '<span class="ed-fmt-sep"></span>'
            '<button id="linkbtn" class="ed-fmt ed-fmt-t" type="button" '
            'data-block aria-expanded="false" aria-label="Insert link" '
            'title="Insert link (Ctrl+K) — turns a name into a clickable link '
            'instead of a bare URL">'
            '<svg viewBox="0 0 16 16" aria-hidden="true">'
            '<path d="M6.8 9.2a2.7 2.7 0 0 0 3.8 0l2-2a2.7 2.7 0 0 0-3.8-3.8l-1 1"/>'
            '<path d="M9.2 6.8a2.7 2.7 0 0 0-3.8 0l-2 2a2.7 2.7 0 0 0 3.8 3.8l1-1"/>'
            '</svg></button>'
            '<button id="imgbtn" class="ed-fmt ed-fmt-t" type="button" '
            'title="Insert image — or drag one straight onto the page" '
            'aria-label="Insert image">'
            '<svg viewBox="0 0 16 16" aria-hidden="true">'
            '<rect x="2" y="3" width="12" height="10" rx="1.6"/>'
            '<circle cx="5.6" cy="6.4" r="1.1"/>'
            '<path d="m2.6 11.5 3.2-3 2.4 2.2 2-1.8 3.2 2.9"/></svg></button>'
            '<input id="imgfile" type="file" accept="image/*" hidden>'
            '<span class="ed-tip" id="tip">Click anywhere on the page to edit it'
            '</span>'
            '<div id="linkpop" class="ed-linkpop" hidden>'
            '<input id="linktext" type="text" placeholder="Text readers see" '
            'aria-label="Link text">'
            '<input id="linkurl" type="url" placeholder="https://…" '
            'aria-label="Link URL">'
            '<button id="linkgo" type="button" class="ed-btn ed-primary">Add</button>'
            '</div>'
            '</div>'
            '<main class="ed-stage">'
            '<iframe id="pv" title="Page — click any part of it to edit"></iframe>'
            '</main>'
            '<div id="ed-scrim" class="ed-scrim" hidden></div>'
            '<aside id="ed-panel" class="ed-panel" hidden role="dialog" '
            'aria-modal="true" aria-labelledby="ed-panel-h">'
            '<header class="ed-panel-top">'
            '<h2 id="ed-panel-h">Page settings</h2>'
            '<button id="setclose" class="ed-icon" type="button" '
            'aria-label="Close page settings">'
            '<svg viewBox="0 0 16 16" aria-hidden="true">'
            '<path d="M4 4l8 8M12 4l-8 8"/></svg></button>'
            '</header>'
            '<div class="ed-panel-body">'
            '<label class="ed-lab" for="ficon">Info box icon</label>'
            '<p class="ed-help">Shown in the top-right corner of the info box '
            'in the sidebar. Leave it empty and the info box looks as it does '
            'today.</p>'
            '<div class="ed-iconrow">'
            '<img id="ficonpv" class="ed-iconpv" alt="" hidden>'
            '<input id="ficon" type="text" spellcheck="false" '
            'placeholder="/images/uploads/logo.png">'
            '</div>'
            '<div class="ed-iconbtns">'
            '<button id="ficonup" class="ed-btn" type="button">Upload…</button>'
            '<button id="ficonclr" class="ed-btn" type="button">Clear</button>'
            '<input id="ficonfile" type="file" accept="image/*" hidden>'
            '</div>'
            '<label class="ed-lab" for="fm">Frontmatter</label>'
            '<p class="ed-help">YAML at the top of the file. The page title is '
            'edited on the page itself and kept in sync here.</p>'
            '<textarea id="fm" spellcheck="false" rows="10" '
            'aria-describedby="fm-help"></textarea>'
            '<p class="ed-help" id="fm-help">One <code>key: value</code> per '
            'line. Empty values are dropped when the page is saved.</p>'
            '<details class="ed-det"><summary>Keyboard shortcuts</summary>'
            '<dl class="ed-keys">'
            '<dt>Ctrl+S</dt><dd>Save</dd>'
            '<dt>Ctrl+B / Ctrl+I</dt><dd>Bold / italic</dd>'
            '<dt>Ctrl+K</dt><dd>Insert link</dd>'
            '<dt>Enter</dt><dd>New block below</dd>'
            '<dt>Shift+Enter</dt><dd>Line break inside the block</dd>'
            '<dt>Alt+↑ / Alt+↓</dt><dd>Move the block up or down</dd>'
            '<dt>↑ / ↓</dt><dd>Step between blocks</dd>'
            '<dt>Backspace</dt><dd>On an empty block, removes it</dd>'
            '<dt>Esc</dt><dd>Stop editing the block</dd>'
            '</dl></details>'
            '<details class="ed-det"><summary>Markdown source</summary>'
            '<pre class="ed-src" id="srcview" tabindex="0"></pre></details>'
            '</div></aside>'
            '<script>window.__initial=$initial;</script>'
            '<script>$_wikiEditorJs</script>'
            '</body></html>',
        headers: {'Content-Type': 'text/html; charset=utf-8'});
  }

  // ---- Preview assets: the editor iframe uses the *built site's* own CSS
  // and fonts so the preview is pixel-identical to wiki.luma-app.cc. ----

  static const _assetTypes = {
    'css': 'text/css; charset=utf-8',
    'woff2': 'font/woff2',
    'woff': 'font/woff',
    'png': 'image/png',
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'webp': 'image/webp',
    'gif': 'image/gif',
    'svg': 'image/svg+xml',
    'avif': 'image/avif',
    'ico': 'image/x-icon',
  };

  static final _assetNameRe = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]*$');

  Response _serveFile(File file, String name, {String cache = 'no-store'}) {
    if (!file.existsSync())
      return errorResponse(404, 'not_found', 'Not found.');
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
    final type = _assetTypes[ext];
    if (type == null) return errorResponse(404, 'not_found', 'Not found.');
    return Response(200, body: file.openRead(), headers: {
      'Content-Type': type,
      'Content-Length': '${file.lengthSync()}',
      'Cache-Control': cache,
      'X-Content-Type-Options': 'nosniff',
      'Content-Security-Policy': "default-src 'none'; sandbox",
      if (ext == 'svg') 'Content-Disposition': 'attachment',
    });
  }

  /// Built wiki pages worth sampling the preview's CSS from, best first:
  /// top-level articles, then one level of nesting (simply-cozy/trellis),
  /// then the wiki landing page as a last resort.
  List<File> _wikiPreviewSamples() {
    final root = Directory('${config.wikiDir}/site/wiki');
    if (!root.existsSync()) return const [];
    final dirs = root.listSync().whereType<Directory>().toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    final out = <File>[];
    for (final d in dirs) {
      final f = File('${d.path}/index.html');
      if (f.existsSync()) out.add(f);
    }
    for (final d in dirs) {
      final subs = d.listSync().whereType<Directory>().toList()
        ..sort((a, b) => a.path.compareTo(b.path));
      for (final s in subs) {
        final f = File('${s.path}/index.html');
        if (f.existsSync()) out.add(f);
      }
    }
    final landing = File('${root.path}/index.html');
    if (landing.existsSync()) out.add(landing);
    return out;
  }

  /// All of the built site's stylesheets concatenated, with asset URLs
  /// rewritten to our authed proxy so fonts/images resolve too.
  Future<Response> _wikiPreviewCss(Request request) async {
    final unavailable = _wikiUnavailable();
    if (unavailable != null) return unavailable;
    final dir = Directory('${config.wikiDir}/site/_astro');
    if (!dir.existsSync()) {
      return errorResponse(
          404, 'not_found', 'No built site yet — publish once.');
    }
    // Use exactly the stylesheets a built wiki page links, in order —
    // concatenating every page's CSS lets unrelated pages override the
    // wiki's own rules. Fall back to all of them if no page qualifies.
    var files = <File>[];
    // Astro inlines the page-specific CSS (the prose/wiki rules that
    // actually style an article) as <style> blocks and links only the
    // shared bundles, so the preview needs both halves.
    var inline = '';
    // Sample a real *article* page — the exact template the preview mirrors.
    // The wiki landing page and /wiki/changelog link different bundles, and a
    // page retired through Astro's `redirects:` is left as a bare meta-refresh
    // stub carrying no CSS at all. Sampling one of those (/wiki/about-
    // hyperlinkhyper, first alphabetically, did exactly that) drops every
    // inlined prose rule and the preview falls back to browser defaults, so
    // hold out for a page that renders `class="prose"`; settle for any page
    // with the wiki chrome only if none does.
    for (final strict in [true, false]) {
      for (final sample in _wikiPreviewSamples()) {
        final html = sample.readAsStringSync();
        if (html.contains('http-equiv="refresh"')) continue;
        if (!html.contains(strict ? 'class="prose"' : 'wiki-card')) continue;
        final links = RegExp(r'<link rel="stylesheet" href="/_astro/([^"]+)"')
            .allMatches(html)
            .map((m) => File('${dir.path}/${m[1]}'))
            .where((f) => f.existsSync())
            .toList();
        if (links.isEmpty) continue;
        files = links;
        inline = RegExp(r'<style>(.*?)</style>', dotAll: true)
            .allMatches(html)
            .map((m) => m[1]!)
            .join('\n');
        break;
      }
      if (files.isNotEmpty) break;
    }
    if (files.isEmpty) {
      files = dir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.css'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
    }
    final buf = StringBuffer();
    for (final f in files) {
      buf.writeln(f
          .readAsStringSync()
          .replaceAll('url(/_astro/', 'url(/admin/website/preview/astro/')
          .replaceAll('url("/_astro/', 'url("/admin/website/preview/astro/')
          .replaceAll("url('/_astro/", "url('/admin/website/preview/astro/"));
    }
    if (inline.isNotEmpty) {
      // Placeholder keeps the second (broader) rewrite from re-prefixing
      // URLs the first one already handled.
      buf.writeln(inline
          .replaceAll('url(/_astro/', 'url(@astro@')
          .replaceAll('url(/', 'url(/admin/website/preview/public/')
          .replaceAll('url(@astro@', 'url(/admin/website/preview/astro/'));
    }
    return Response(200, body: buf.toString(), headers: {
      'Content-Type': 'text/css; charset=utf-8',
      'Cache-Control': 'private, max-age=300',
    });
  }

  Future<Response> _wikiPreviewAstroAsset(Request request) async {
    final unavailable = _wikiUnavailable();
    if (unavailable != null) return unavailable;
    final name = request.url.pathSegments.last;
    if (!_assetNameRe.hasMatch(name) || name.contains('..')) {
      return errorResponse(404, 'not_found', 'Not found.');
    }
    return _serveFile(File('${config.wikiDir}/site/_astro/$name'), name,
        cache: 'private, max-age=3600');
  }

  /// Serves files from the editable source's public/ dir, so images that are
  /// uploaded but not yet published still show up in the preview.
  Future<Response> _wikiPreviewPublicAsset(Request request) async {
    final unavailable = _wikiUnavailable();
    if (unavailable != null) return unavailable;
    const prefix = 'admin/website/preview/public/';
    final rel = request.url.path.startsWith(prefix)
        ? request.url.path.substring(prefix.length)
        : '';
    if (rel.isEmpty ||
        rel.contains('..') ||
        !RegExp(r'^[A-Za-z0-9._/-]+$').hasMatch(rel)) {
      return errorResponse(404, 'not_found', 'Not found.');
    }
    bool inside(File candidate, String rootPath) {
      if (!candidate.existsSync()) return false;
      final dir = Directory(rootPath);
      if (!dir.existsSync()) return false;
      try {
        final realRoot =
            '${dir.resolveSymbolicLinksSync().replaceAll('\\', '/').replaceAll(RegExp(r'/+$'), '')}/';
        final realFile =
            candidate.resolveSymbolicLinksSync().replaceAll('\\', '/');
        return realFile.startsWith(realRoot);
      } catch (_) {
        return false;
      }
    }

    final root = '${config.wikiDir}/source/public';
    final file = File('$root/$rel');
    final fallbackRoot = '${config.wikiDir}/site';
    final fallback = File('$fallbackRoot/$rel');
    final target = inside(file, root)
        ? file
        : inside(fallback, fallbackRoot)
            ? fallback
            : null;
    if (target == null) {
      return errorResponse(404, 'not_found', 'Not found.');
    }
    return _serveFile(target, rel.split('/').last);
  }

  static const _wikiUploadMax = 8 * 1024 * 1024;

  /// Raw-body image upload (no multipart): the filename travels in ?name=,
  /// the bytes in the body. Saved under source/public/images/uploads/.
  Future<Response> _adminWebsiteUpload(Request request) async {
    final unavailable = _wikiUnavailable();
    if (unavailable != null) return unavailable;
    if (!_sameOrigin(request)) {
      return errorResponse(403, 'bad_origin', 'Cross-origin request rejected.');
    }
    final rawName = request.url.queryParameters['name'] ?? '';
    final dot = rawName.lastIndexOf('.');
    if (dot <= 0)
      return errorResponse(400, 'bad_name', 'Filename needs an extension.');
    final ext = rawName.substring(dot + 1).toLowerCase();
    if (!{'png', 'jpg', 'jpeg', 'webp', 'gif', 'svg', 'avif'}.contains(ext)) {
      return errorResponse(400, 'bad_type',
          'Only png, jpg, webp, gif, svg, and avif images are allowed.');
    }
    var stem = rawName
        .substring(0, dot)
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9-]+'), '-')
        .replaceAll(RegExp(r'-+'), '-')
        .replaceAll(RegExp(r'^-|-$'), '');
    if (stem.isEmpty) stem = 'image';

    final bytes = BytesBuilder();
    await for (final chunk in request.read()) {
      bytes.add(chunk);
      if (bytes.length > _wikiUploadMax) {
        return errorResponse(413, 'too_large', 'Image too large (max 8 MB).');
      }
    }
    if (bytes.length == 0) return errorResponse(400, 'empty', 'Empty upload.');

    final dir = Directory('${config.wikiDir}/source/public/images/uploads');
    await dir.create(recursive: true);
    var name = '$stem.$ext';
    var n = 1;
    while (File('${dir.path}/$name').existsSync()) {
      name = '$stem-${++n}.$ext';
    }
    await File('${dir.path}/$name')
        .writeAsBytes(bytes.takeBytes(), flush: true);
    return jsonResponse(200, {'url': '/images/uploads/$name'});
  }

  // ---------------------------------------------------------------------
  // Team roster editor — /admin/website/team
  //
  // The wiki's Team page renders src/content/team.json rather than Markdown,
  // because a roster is a list of records and not prose. This is the form for
  // that file: it writes into the same mounted source tree the page editor
  // uses, and publishes through the same .build-request flag, so a member
  // added here shows up on /wiki/team after the next build.
  // ---------------------------------------------------------------------

  /// Icons offered for a member, kept in step with TEAM_ICONS in the site's
  /// `src/data/team.ts`. A name outside the site's icon set renders as
  /// nothing at all, so anything unrecognised is replaced with the fallback
  /// on save rather than trusted through.
  static const _teamIcons = [
    'user',
    'users',
    'star',
    'sparkles',
    'leaf',
    'coffee',
    'moon',
    'rocket',
    'brush',
    'palette',
    'wrench',
    'braces',
    'bot',
    'book',
    'shield',
    'zap',
    'globe',
    'compass',
    'gamepad',
    'package',
    'server',
    'key',
    'image',
    'message',
    'pencil',
    'activity',
    'smile',
    'puzzle',
    'cloud',
    'mail',
    'github',
    'discord',
  ];

  File get _wikiTeamFile => File('$_wikiContentPath/team.json');

  static String _teamStr(Object? v, {int max = 200}) {
    if (v is! String) return '';
    final s = v.trim();
    return s.length > max ? s.substring(0, max) : s;
  }

  static String _teamIcon(Object? v, String fallback) {
    final s = v is String ? v.trim() : '';
    return _teamIcons.contains(s) ? s : fallback;
  }

  /// Site-relative paths and http(s)/mailto only. These end up as `href`s and
  /// image sources on a public page, so `javascript:` and protocol-relative
  /// URLs are dropped rather than escaped.
  static String _teamHref(Object? v) {
    final s = _teamStr(v, max: 500);
    if (s.isEmpty) return '';
    if (s.startsWith('//')) return '';
    if (s.startsWith('/')) return s;
    return RegExp(r'^(https?:|mailto:)', caseSensitive: false).hasMatch(s)
        ? s
        : '';
  }

  Future<Response> _adminTeamEditor(Request request) async {
    final unavailable = _wikiUnavailable();
    if (unavailable != null) return unavailable;

    var members = const <dynamic>[];
    if (await _wikiTeamFile.exists()) {
      try {
        final decoded = jsonDecode(await _wikiTeamFile.readAsString());
        if (decoded is Map && decoded['members'] is List) {
          members = decoded['members'] as List;
        }
      } catch (_) {
        // A corrupt or hand-edited file must not lock the operator out of the
        // only UI that can fix it — start empty and let a save overwrite it.
      }
    }
    // JSON in a <script>; escaping "<" closes the door on a literal
    // "</script>" arriving through a member's description.
    final initial = jsonEncode({'members': members, 'icons': _teamIcons})
        .replaceAll('<', '\\u003c');

    return Response(200,
        body: '<!doctype html><html><head><meta charset="utf-8">'
            '<meta name="viewport" content="width=device-width, initial-scale=1">'
            '$_adminFavicon'
            '<title>luma admin — team</title>'
            '<style>$_adminCss$_teamEditorCss</style></head>'
            '<body><div class="wrap">'
            '<header class="top"><h1>luma<span class="dot">.</span> team</h1>'
            '<span class="sub">wiki roster</span>'
            '<nav style="margin-left:auto">'
            '<a href="/admin/website" class="btn btn-ghost btn-sm">← all pages</a>'
            '</nav></header>'
            '<div class="card">'
            '<h2>Members</h2>'
            '<p class="hint">One card each on <code>/wiki/team</code>, shown in '
            'this order. Only the name is required — a member with no avatar '
            'falls back to the icon you pick.</p>'
            '<div id="tmlist" class="tm-list"></div>'
            '<button type="button" class="btn btn-ghost tm-addbtn" id="tmadd">'
            '+ Add member</button>'
            '</div>'
            '<div class="card">'
            '<h2>Save</h2>'
            '<p class="hint"><strong>Save</strong> writes the roster to '
            '<code>src/content/team.json</code> on the server and leaves it as '
            'a draft. <strong>Save &amp; publish</strong> also rebuilds the '
            'site, which is when the page actually changes.</p>'
            '<div class="product-form">'
            '<button type="button" class="btn btn-primary" id="tmsave">Save</button>'
            '<button type="button" class="btn btn-ghost" id="tmpub">Save &amp; publish</button>'
            '<span id="tmstatus" class="tm-status" role="status" aria-live="polite"></span>'
            '<span id="buildbadge" class="badge" style="display:none"></span>'
            '</div>'
            '<pre id="buildlog" class="log" style="display:none;margin-top:12px"></pre>'
            '</div>'
            '</div>'
            '<script type="application/json" id="teamdata">$initial</script>'
            '<script>$_teamEditorScript</script>'
            '</body></html>',
        headers: {'Content-Type': 'text/html; charset=utf-8'});
  }

  Future<Response> _adminTeamSave(Request request) async {
    final unavailable = _wikiUnavailable();
    if (unavailable != null) return unavailable;
    if (!_sameOrigin(request)) {
      return errorResponse(403, 'bad_origin', 'Cross-origin request rejected.');
    }
    Map<String, String> form = const {};
    try {
      final raw = await _readCappedString(request, 1024 * 1024);
      if (raw == null) {
        return errorResponse(413, 'too_large', 'Roster too large.');
      }
      form = Uri.splitQueryString(raw);
    } catch (_) {}
    final data = form['data'];
    if (data == null) {
      return errorResponse(400, 'bad_request', 'Missing data field.');
    }
    if (data.length > 512 * 1024) {
      return errorResponse(413, 'too_large', 'Roster too large.');
    }
    Object? decoded;
    try {
      decoded = jsonDecode(data);
    } catch (_) {
      return errorResponse(400, 'bad_json', 'Roster is not valid JSON.');
    }
    if (decoded is! Map || decoded['members'] is! List) {
      return errorResponse(
          400, 'bad_shape', 'Expected an object with a "members" list.');
    }

    // Normalised here as well as in the browser: the form is convenience, the
    // server is the thing that decides what lands in the file.
    final members = <Map<String, Object?>>[];
    for (final raw in decoded['members'] as List) {
      if (raw is! Map) continue;
      final name = _teamStr(raw['name'], max: 120);
      // A nameless row is a half-filled form, not a person.
      if (name.isEmpty) continue;
      final links = <Map<String, String>>[];
      final rawLinks = raw['links'];
      if (rawLinks is List) {
        for (final rl in rawLinks.take(8)) {
          if (rl is! Map) continue;
          final href = _teamHref(rl['href']);
          if (href.isEmpty) continue;
          links.add({
            'label': _teamStr(rl['label'], max: 60),
            'href': href,
            'icon': _teamIcon(rl['icon'], 'globe'),
          });
        }
      }
      members.add({
        'name': name,
        'role': _teamStr(raw['role'], max: 120),
        'description': _teamStr(raw['description'], max: 2000),
        'icon': _teamIcon(raw['icon'], 'user'),
        'avatar': _teamHref(raw['avatar']),
        'links': links,
      });
      if (members.length >= 100) break;
    }

    final file = _wikiTeamFile;
    await file.parent.create(recursive: true);
    // Indented so the file stays readable to anyone who opens it in the repo,
    // and write-then-rename so a build never reads a half-written roster.
    final encoded =
        const JsonEncoder.withIndent('  ').convert({'members': members});
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString('$encoded\n', flush: true);
    await tmp.rename(file.path);

    final publish = form['publish'] == '1';
    if (publish) _requestWikiBuild();
    return jsonResponse(
        200, {'ok': true, 'count': members.length, 'publishing': publish});
  }

  // ---- Quick devlog creation: a small form instead of hand-writing
  // frontmatter YAML in the raw editor. Writes the post as a draft by
  // default and hands off to the full split editor for everything else. ----

  static String _slugify(String s) {
    final slug = s
        .toLowerCase()
        .trim()
        .replaceAll(RegExp(r"[^a-z0-9\s-]"), '')
        .replaceAll(RegExp(r'[\s_-]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return slug.isEmpty ? 'post' : slug;
  }

  static String _yamlStr(String s) =>
      '"${s.replaceAll('\\', '\\\\').replaceAll('"', '\\"')}"';

  Response _adminNewDevlogForm(Request request) {
    final unavailable = _wikiUnavailable();
    if (unavailable != null) return unavailable;
    final today = DateTime.now().toIso8601String().substring(0, 10);
    return Response(200,
        body: '<!doctype html><html><head><meta charset="utf-8">'
            '<meta name="viewport" content="width=device-width, initial-scale=1">'
            '$_adminFavicon'
            '<title>luma admin — new devlog</title>'
            '<style>$_adminCss'
            '.product-form{flex-direction:column;align-items:stretch;gap:6px}'
            '.product-form label{font-size:11px;letter-spacing:.05em;'
            'text-transform:uppercase;color:#8d86a8;margin:10px 0 -2px}'
            '.product-form label:first-child{margin-top:0}'
            '.product-form input,.product-form select{width:100%}'
            '.product-form textarea{background:#1a1530;color:#ece8f7;'
            'border:1px solid #2d2645;border-radius:9px;padding:10px 12px;'
            'font-size:13px;font-family:inherit;outline:none;width:100%;'
            'min-height:220px;resize:vertical}'
            '.product-form textarea:focus{border-color:#8a7ee0}'
            '.devlog-row{display:flex;gap:10px}'
            '.devlog-row > div{flex:1}'
            '.devlog-check{flex-direction:row!important;align-items:center;'
            'gap:8px;text-transform:none!important;letter-spacing:0!important;'
            'font-size:13px!important;color:#ece8f7!important}'
            '.devlog-check input{width:auto!important}'
            '</style></head><body><div class="wrap">'
            '<header class="top"><h1>luma<span class="dot">.</span> new devlog</h1>'
            '<nav style="margin-left:auto">'
            '<a href="/admin/website" class="btn btn-ghost btn-sm">← all pages</a>'
            '</nav></header>'
            '<div class="card" style="max-width:640px">'
            '<h2>New devlog post</h2>'
            '<form method="post" action="/admin/website/new-devlog">'
            '<div class="product-form">'
            '<label for="title">Title</label>'
            '<input id="title" name="title" type="text" required autofocus '
            'placeholder="What happened this week">'
            '<label for="description">Description</label>'
            '<input id="description" name="description" type="text" required '
            'placeholder="One line for the devlog list">'
            '<div class="devlog-row">'
            '<div><label for="topic">Topic</label>'
            '<select id="topic" name="topic">'
            '<option value="site">Site</option>'
            '<option value="luma">Luma</option>'
            '<option value="minecraft">Minecraft</option>'
            '</select></div>'
            '<div><label for="date">Date</label>'
            '<input id="date" name="date" type="date" value="$today"></div>'
            '</div>'
            '<label for="tags">Tags (comma separated)</label>'
            '<input id="tags" name="tags" type="text" placeholder="update, mods">'
            '<label for="body">Body (Markdown)</label>'
            '<textarea id="body" name="body" '
            'placeholder="Write the devlog here — you can keep editing after '
            'it is created."></textarea>'
            '<label class="devlog-check">'
            '<input type="checkbox" name="draft" value="1" checked>'
            'Save as draft (hidden from the site until you publish it)</label>'
            '<button type="submit" class="btn btn-primary" '
            'style="align-self:flex-start;margin-top:6px">Create devlog</button>'
            '</div></form></div></div></body></html>',
        headers: {'Content-Type': 'text/html; charset=utf-8'});
  }

  Future<Response> _adminNewDevlogCreate(Request request) async {
    final unavailable = _wikiUnavailable();
    if (unavailable != null) return unavailable;
    if (!_sameOrigin(request)) {
      return errorResponse(403, 'bad_origin', 'Cross-origin request rejected.');
    }
    Map<String, String> form = const {};
    try {
      form = Uri.splitQueryString(
          await _readCappedString(request, 64 * 1024) ?? '');
    } catch (_) {}
    final title = (form['title'] ?? '').trim();
    final description = (form['description'] ?? '').trim();
    if (title.isEmpty || description.isEmpty) {
      return errorResponse(
          400, 'bad_request', 'Title and description are required.');
    }
    final topic = {'luma', 'minecraft', 'site'}.contains(form['topic'])
        ? form['topic']!
        : 'site';
    final date = RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(form['date'] ?? '')
        ? form['date']!
        : DateTime.now().toIso8601String().substring(0, 10);
    final tags = (form['tags'] ?? '')
        .split(',')
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toList();
    final draft = form['draft'] == '1';
    final body = (form['body'] ?? '').trim();

    final dir = Directory('$_wikiContentPath/blog');
    await dir.create(recursive: true);
    final baseSlug = _slugify(title);
    var file = File('${dir.path}/$baseSlug.md');
    var n = 2;
    while (await file.exists()) {
      file = File('${dir.path}/$baseSlug-${n++}.md');
    }
    final slug = file.path
        .replaceAll('\\', '/')
        .split('/')
        .last
        .replaceFirst(RegExp(r'\.md$'), '');

    final tagsYaml = tags.map(_yamlStr).join(', ');
    final frontmatter = 'title: ${_yamlStr(title)}\n'
        'description: ${_yamlStr(description)}\n'
        'date: $date\n'
        'tags: [$tagsYaml]\n'
        'topic: $topic\n'
        'draft: $draft\n';
    await file.writeAsString('---\n$frontmatter---\n\n$body\n', flush: true);

    return Response.found('/admin/website/blog/$slug?saved=1');
  }

  /// A frontmatter line like `description:` with nothing after the colon
  /// parses as YAML `null` — which a schema field like
  /// `z.string().optional()` rejects (optional allows the key to be
  /// *missing*, not present-but-null), and fails the whole site build with
  /// an opaque schema error. Dropping such lines makes the key genuinely
  /// absent instead, which every `.optional()` field accepts. Only drops a
  /// line when the next line isn't more indented — a real block sequence
  /// (`links:` followed by `  - ...`) is left alone.
  static String _dropEmptyFrontmatterKeys(String content) {
    if (!content.startsWith('---\n')) return content;
    final close = content.indexOf('\n---', 4);
    if (close < 0) return content;
    final lines = content.substring(4, close).split('\n');
    final kept = <String>[];
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (RegExp(r'^[A-Za-z0-9_-]+:\s*$').hasMatch(line)) {
        final next = i + 1 < lines.length ? lines[i + 1] : '';
        final isBlockContinuation =
            next.isNotEmpty && RegExp(r'^\s').hasMatch(next);
        if (!isBlockContinuation) continue;
      }
      kept.add(line);
    }
    return '---\n${kept.join('\n')}${content.substring(close)}';
  }

  Future<Response> _adminWebsiteSave(Request request) async {
    final unavailable = _wikiUnavailable();
    if (unavailable != null) return unavailable;
    if (!_sameOrigin(request)) {
      return errorResponse(403, 'bad_origin', 'Cross-origin request rejected.');
    }
    final page = _wikiPageOf(request);
    final file = _wikiPageFile(page);
    if (file == null) {
      return errorResponse(400, 'bad_page', 'Invalid page name.');
    }
    Map<String, String> form = const {};
    try {
      final raw = await _readCappedString(request, 4 * 1024 * 1024);
      if (raw == null) {
        return errorResponse(413, 'too_large', 'Page content too large.');
      }
      form = Uri.splitQueryString(raw);
    } catch (_) {}
    final content = form['content'];
    if (content == null) {
      return errorResponse(400, 'bad_request', 'Missing content field.');
    }
    if (content.length > 2 * 1024 * 1024) {
      return errorResponse(413, 'too_large', 'Page content too large.');
    }
    await file.parent.create(recursive: true);
    // Write-then-rename so the builder never sees a half-written file.
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(
        _dropEmptyFrontmatterKeys(content.replaceAll('\r\n', '\n')),
        flush: true);
    await tmp.rename(file.path);

    if (form['publish'] == '1') {
      _requestWikiBuild();
      return Response.found('/admin/website/$page?saved=1');
    }
    return Response.found('/admin/website/$page?saved=1');
  }

  Future<Response> _adminWebsiteDelete(Request request) async {
    final unavailable = _wikiUnavailable();
    if (unavailable != null) return unavailable;
    if (!_sameOrigin(request)) {
      return errorResponse(403, 'bad_origin', 'Cross-origin request rejected.');
    }
    var page = _wikiPageOf(request);
    if (page.endsWith('/delete')) {
      page = page.substring(0, page.length - '/delete'.length);
    }
    final file = _wikiPageFile(page);
    if (file == null) {
      return errorResponse(400, 'bad_page', 'Invalid page name.');
    }
    if (await file.exists()) {
      await file.delete();
    }
    _requestWikiBuild();
    return Response.found('/admin/website');
  }

  /// See [requestWikiFlag]: the wiki checkout is read-only in here, so in
  /// the Docker setup the flag goes through deploy-watcher.sh on the host.
  bool _requestWikiFlag(WikiFlag flag) {
    final ok = requestWikiFlag(flag,
        wikiDir: config.wikiDir!, dataDir: config.dataDir);
    if (!ok) {
      stderr.writeln('[luma] could not request a wiki ${flag.name}: neither '
          '${config.wikiDir} nor ${config.dataDir} is writable');
    }
    return ok;
  }

  void _requestWikiBuild() => _requestWikiFlag(WikiFlag.build);

  Response _wikiFlagFailed() => errorResponse(500, 'wiki_flag_failed',
      'Could not queue the build: the data directory is not writable.');

  Future<Response> _adminWebsiteBuild(Request request) async {
    final unavailable = _wikiUnavailable();
    if (unavailable != null) return unavailable;
    if (!_sameOrigin(request)) {
      return errorResponse(403, 'bad_origin', 'Cross-origin request rejected.');
    }
    if (!_requestWikiFlag(WikiFlag.build)) return _wikiFlagFailed();
    return Response.found('/admin/website');
  }

  /// "Refresh fish library": the builder container pulls the Fishing Waters
  /// game from GitHub, re-exports every species and in-game model
  /// (scripts/sync-fish-library.mjs in the site source), then rebuilds and
  /// publishes. Like publishing, this process only drops a flag file.
  Future<Response> _adminWebsiteFishRefresh(Request request) async {
    final unavailable = _wikiUnavailable();
    if (unavailable != null) return unavailable;
    if (!_sameOrigin(request)) {
      return errorResponse(403, 'bad_origin', 'Cross-origin request rejected.');
    }
    if (!_requestWikiFlag(WikiFlag.fishRefresh)) return _wikiFlagFailed();
    return Response.found('/admin/website');
  }

  File get _wikiFishCatalogFile =>
      File('${config.wikiDir}/source/src/data/fish-catalog.json');

  Future<Response> _adminWebsiteBuildStatus(Request request) async {
    final unavailable = _wikiUnavailable();
    if (unavailable != null) return unavailable;
    String status = '{}';
    final statusFile = File('${config.wikiDir}/.build-status.json');
    if (await statusFile.exists()) {
      try {
        status = await statusFile.readAsString();
        jsonDecode(status); // validate before embedding
      } catch (_) {
        status = '{}';
      }
    }
    String log = '';
    final logFile = File('${config.wikiDir}/.build-log');
    if (await logFile.exists()) {
      try {
        log = await logFile.readAsString();
        if (log.length > 20000) log = log.substring(log.length - 20000);
      } catch (_) {}
    }
    final pending = WikiFlag.values.any((flag) => wikiFlagPending(flag,
        wikiDir: config.wikiDir!, dataDir: config.dataDir));
    final queued = WikiFlag.values
        .any((flag) => wikiFlagQueued(flag, dataDir: config.dataDir));
    return jsonResponse(200, {
      'pending': pending,
      // A request still on the data volume with no live deploy watcher will
      // never reach the builder; the page says so instead of "Building…".
      'stalled': queued && !await _deploy.isWatcherAlive,
      'status': jsonDecode(status),
      'log': log,
    });
  }

  /// Polls build status after a publish and shows the tail of the build log.
  static const _wikiBuildScript = r'''
(function () {
  var el = document.getElementById('buildlog');
  if (!el) return;
  var badge = document.getElementById('buildbadge');
  var timer = null, idle = 0;
  function setBadge(text, cls) {
    if (!badge) return;
    badge.style.display = 'inline-block';
    badge.textContent = text;
    badge.className = 'badge' + (cls ? ' ' + cls : '');
  }
  function poll() {
    fetch('/admin/website/build/status', {credentials: 'same-origin'})
      .then(function (r) { return r.json(); })
      .then(function (s) {
        var state = (s.status && s.status.state) || '';
        if (s.stalled) {
          setBadge('Waiting for the host', 'err');
          el.style.display = 'block';
          el.textContent = 'The build is queued, but deploy-watcher.sh is not ' +
            'running on the host, so nothing will hand it to the wiki builder. ' +
            'Start it with: sudo systemctl start luma-deploy-watcher';
          idle = 0;
          return;
        }
        var busy = s.pending || state === 'building';
        var fish = state === 'building' && s.status.reason === 'fish library refresh';
        if (busy) setBadge(fish ? 'Refreshing fish…' : 'Building…', 'warn');
        else if (state === 'ok') setBadge('Live', 'ok');
        else if (state === 'error') setBadge('Build failed', 'err');
        if (busy || state === 'error') {
          el.style.display = 'block';
          el.textContent = s.log || '(no output yet)';
          el.scrollTop = el.scrollHeight;
        } else if (state === 'ok' && el.style.display !== 'none') {
          el.style.display = 'none';
        }
        idle = busy ? 0 : idle + 1;
        if (idle > 4 && timer) { clearInterval(timer); timer = null; }
      }).catch(function () {});
  }
  document.querySelectorAll('form').forEach(function (f) {
    f.addEventListener('submit', function () {
      idle = 0;
      if (!timer) timer = setInterval(poll, 2000);
    });
  });
  // If a build is already running when the page loads, start polling.
  poll(); timer = setInterval(poll, 2000);
})();
''';

  /// Roster editor. Layered on top of _adminCss so it inherits the
  /// dashboard's buttons, cards and spacing — this is one more panel of the
  /// admin, not a second design.
  static const _teamEditorCss = r'''
.tm-list{display:grid;gap:14px;margin-bottom:16px}
.tm-card{background:#191430;border:1px solid #262038;border-radius:12px;
padding:14px 16px 16px}
.tm-head{display:flex;align-items:center;gap:10px;padding-bottom:12px;
margin-bottom:14px;border-bottom:1px solid #241e36}
.tm-avatar{flex:none;display:grid;place-items:center;width:38px;height:38px;
overflow:hidden;border-radius:9px;border:1px solid #322a52;background:#221b3d}
.tm-avatar img{width:100%;height:100%;object-fit:cover}
.tm-avatar-icon{font-size:9px;line-height:1.1;text-align:center;padding:2px;
color:#9089b0;word-break:break-all}
.tm-title{flex:1;min-width:0;margin:0;font-size:14px;font-weight:600;
line-height:1.4;letter-spacing:0;text-transform:none;color:#ece8f7;
overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.tm-pos{flex:none;font-size:11px;color:#7f7898;font-variant-numeric:tabular-nums}
.tm-icon-btn{flex:none;width:32px;height:32px;display:grid;place-items:center;
background:#1c1730;color:#b4addc;border:1px solid #2d2645;border-radius:8px;
font:inherit;font-size:14px;line-height:1;cursor:pointer;
transition:border-color .15s,color .15s,opacity .15s}
.tm-icon-btn:hover:not(:disabled){border-color:#463d6b;color:#ece8f7}
.tm-icon-btn:disabled{opacity:.35;cursor:not-allowed}
.tm-icon-btn:focus-visible{outline:2px solid #8a7ee0;outline-offset:2px}
.tm-grid{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));
gap:14px 16px}
.tm-field{display:flex;flex-direction:column;gap:6px;min-width:0}
.tm-field.tm-wide{grid-column:1/-1}
.tm-label{font-size:11px;font-weight:600;letter-spacing:.05em;
text-transform:uppercase;color:#8d86a8}
.tm-input{width:100%;background:#1a1530;color:#ece8f7;border:1px solid #2d2645;
border-radius:9px;padding:9px 12px;font-size:13px;font-family:inherit;
outline:none;transition:border-color .15s}
.tm-input:focus{border-color:#8a7ee0}
.tm-input:focus-visible{outline:2px solid #8a7ee0;outline-offset:1px}
.tm-area{resize:vertical;line-height:1.55;min-height:74px}
.tm-help{margin:0;font-size:11.5px;line-height:1.45;color:#8d86a8}
.tm-file{display:flex;gap:8px;align-items:center}
.tm-file .tm-input{flex:1;min-width:0}
.tm-file .btn{flex:none}
.tm-links{margin-top:16px;padding-top:14px;border-top:1px solid #241e36;
display:flex;flex-direction:column;gap:8px;align-items:flex-start}
.tm-links .tm-label{margin-bottom:2px}
.tm-link-row{display:flex;gap:8px;width:100%}
.tm-link-row .tm-input:nth-child(1){flex:0 1 30%}
.tm-link-row .tm-input:nth-child(2){flex:1 1 45%;min-width:0}
.tm-link-row select.tm-input{flex:0 1 25%}
.tm-none{font-style:italic}
.tm-addbtn{width:100%}
.tm-status{font-size:12.5px;color:#9b94b3}
.tm-status.ok{color:#7ee08a}
.tm-status.err{color:#e07e7e}
@media (max-width:720px){
.tm-grid{grid-template-columns:1fr}
.tm-link-row{flex-wrap:wrap}
.tm-link-row .tm-input{flex:1 1 100%}
}
''';

  /// The roster form itself. State lives in one array; text edits mutate it
  /// in place and only structural changes (add / remove / reorder) re-render,
  /// so typing never loses the caret.
  static const _teamEditorScript = r'''
(function () {
  var data = {};
  try { data = JSON.parse(document.getElementById('teamdata').textContent); }
  catch (e) { data = {}; }
  var ICONS = (Array.isArray(data.icons) && data.icons.length)
    ? data.icons : ['user'];
  var list = document.getElementById('tmlist');
  var statusEl = document.getElementById('tmstatus');
  var badge = document.getElementById('buildbadge');
  var logEl = document.getElementById('buildlog');
  var dirty = false, saving = false, buildTimer = null, buildIdle = 0;

  function esc(v) {
    return String(v == null ? '' : v).replace(/[&<>"']/g, function (c) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;',
               "'": '&#39;' }[c];
    });
  }
  function str(v) { return typeof v === 'string' ? v : ''; }
  function icon(v, fallback) {
    return ICONS.indexOf(v) >= 0 ? v : fallback;
  }
  function normalise(m) {
    if (!m || typeof m !== 'object') m = {};
    return {
      name: str(m.name), role: str(m.role), description: str(m.description),
      icon: icon(m.icon, 'user'), avatar: str(m.avatar),
      links: (Array.isArray(m.links) ? m.links : []).map(function (l) {
        if (!l || typeof l !== 'object') l = {};
        return { label: str(l.label), href: str(l.href),
                 icon: icon(l.icon, 'globe') };
      })
    };
  }
  var members = (Array.isArray(data.members) ? data.members : []).map(normalise);

  function setStatus(msg, cls) {
    statusEl.textContent = msg || '';
    statusEl.className = 'tm-status' + (cls ? ' ' + cls : '');
  }
  function markDirty() { dirty = true; setStatus('Unsaved changes'); }

  /* ---------- markup ---------- */
  function field(id, label, control, help, wide) {
    return '<div class="tm-field' + (wide ? ' tm-wide' : '') + '">' +
      '<label class="tm-label" for="' + id + '">' + esc(label) + '</label>' +
      control +
      '<p class="tm-help" id="' + id + '-h">' + esc(help) + '</p></div>';
  }
  function iconSelect(id, selected, i, li) {
    var attrs = 'data-i="' + i + '" data-f="icon"' +
      (li == null ? '' : ' data-li="' + li + '"');
    var opts = ICONS.map(function (n) {
      return '<option value="' + esc(n) + '"' +
        (n === selected ? ' selected' : '') + '>' + esc(n) + '</option>';
    }).join('');
    return '<select class="tm-input" id="' + id + '" ' + attrs +
      (li == null ? ' aria-describedby="' + id + '-h"'
                  : ' aria-label="Link icon"') + '>' + opts + '</select>';
  }
  function avatarPreview(m) {
    return m.avatar
      ? '<img src="' + esc(m.avatar) + '" alt="">'
      : '<span class="tm-avatar-icon">' + esc(m.icon) + '</span>';
  }
  function linksBlock(m, i) {
    var rows = m.links.map(function (l, j) {
      var n = j + 1;
      return '<div class="tm-link-row">' +
        '<input class="tm-input" type="text" data-i="' + i + '" data-li="' + j +
          '" data-f="label" value="' + esc(l.label) +
          '" placeholder="Modrinth" aria-label="Link ' + n + ' label">' +
        '<input class="tm-input" type="url" data-i="' + i + '" data-li="' + j +
          '" data-f="href" value="' + esc(l.href) +
          '" placeholder="https://..." aria-label="Link ' + n + ' address">' +
        iconSelect('f' + i + 'l' + j + '-icon', l.icon, i, j) +
        '<button type="button" class="tm-icon-btn" data-act="dellink" data-i="' +
          i + '" data-li="' + j + '" aria-label="Remove link ' + n +
          '">&times;</button>' +
        '</div>';
    }).join('');
    return '<div class="tm-links"><span class="tm-label">Links</span>' +
      (rows || '<p class="tm-help tm-none">No links yet.</p>') +
      '<button type="button" class="btn btn-ghost btn-sm" data-act="addlink" ' +
      'data-i="' + i + '">+ Add link</button></div>';
  }
  function card(m, i) {
    var total = members.length;
    // Button names are positional, not the person's — the name changes as you
    // type and only the visible heading is refreshed, so a name in here would
    // go stale for screen readers.
    var n = i + 1;
    var p = 'f' + i + '-';
    return '<section class="tm-card" aria-labelledby="' + p + 'title">' +
      '<div class="tm-head">' +
        '<span class="tm-avatar" data-avatar="' + i + '">' +
          avatarPreview(m) + '</span>' +
        '<h3 class="tm-title" id="' + p + 'title" data-title="' + i + '">' +
          esc(m.name || 'New member') + '</h3>' +
        '<span class="tm-pos">' + n + ' / ' + total + '</span>' +
        '<button type="button" class="tm-icon-btn" data-act="up" data-i="' + i +
          '" aria-label="Move member ' + n + ' up"' +
          (i === 0 ? ' disabled' : '') + '>&uarr;</button>' +
        '<button type="button" class="tm-icon-btn" data-act="down" data-i="' + i +
          '" aria-label="Move member ' + n + ' down"' +
          (i === total - 1 ? ' disabled' : '') + '>&darr;</button>' +
        '<button type="button" class="btn btn-danger btn-sm" data-act="del" ' +
          'data-i="' + i + '" aria-label="Remove member ' + n + '">Remove</button>' +
      '</div><div class="tm-grid">' +
        field(p + 'name', 'Name',
          '<input class="tm-input" type="text" id="' + p + 'name" data-i="' + i +
          '" data-f="name" value="' + esc(m.name) + '" placeholder="Ada" ' +
          'aria-describedby="' + p + 'name-h">',
          'Required. A row left without a name is dropped when you save.') +
        field(p + 'role', 'Role',
          '<input class="tm-input" type="text" id="' + p + 'role" data-i="' + i +
          '" data-f="role" value="' + esc(m.role) + '" placeholder="Textures" ' +
          'aria-describedby="' + p + 'role-h">',
          'Short line under the name. Job, area, anything.') +
        field(p + 'icon', 'Icon', iconSelect(p + 'icon', m.icon, i, null),
          'Shown in place of an avatar when there is no image.') +
        field(p + 'avatar', 'Avatar',
          '<div class="tm-file"><input class="tm-input" type="url" id="' + p +
          'avatar" data-i="' + i + '" data-f="avatar" value="' + esc(m.avatar) +
          '" placeholder="/images/uploads/ada.png" aria-describedby="' + p +
          'avatar-h">' +
          '<button type="button" class="btn btn-ghost btn-sm" data-act="pick" ' +
          'data-i="' + i + '">Upload...</button>' +
          '<input type="file" accept="image/*" hidden data-up="' + i + '"></div>',
          'Square images look best. Uploading files it under the site uploads ' +
          'folder and fills this in for you.') +
        field(p + 'desc', 'Description',
          '<textarea class="tm-input tm-area" rows="3" id="' + p + 'desc" ' +
          'data-i="' + i + '" data-f="description" placeholder="What they work ' +
          'on." aria-describedby="' + p + 'desc-h">' + esc(m.description) +
          '</textarea>',
          'A sentence or two. Plain text, not Markdown.', true) +
      '</div>' + linksBlock(m, i) + '</section>';
  }
  function render(focusId) {
    list.innerHTML = members.length
      ? members.map(card).join('')
      : '<p class="tm-help tm-none">Nobody on the roster yet. Add the first ' +
        'member below.</p>';
    if (focusId) {
      var el = document.getElementById(focusId);
      if (el) el.focus();
    }
  }

  /* ---------- edits ---------- */
  list.addEventListener('input', function (e) {
    var t = e.target;
    var i = t.getAttribute('data-i'), f = t.getAttribute('data-f');
    if (i === null || !f) return;
    i = +i;
    var li = t.getAttribute('data-li');
    if (li !== null) { members[i].links[+li][f] = t.value; markDirty(); return; }
    members[i][f] = t.value;
    if (f === 'name') {
      var title = list.querySelector('[data-title="' + i + '"]');
      if (title) title.textContent = t.value || 'New member';
    }
    if (f === 'avatar' || f === 'icon') {
      var av = list.querySelector('[data-avatar="' + i + '"]');
      if (av) av.innerHTML = avatarPreview(members[i]);
    }
    markDirty();
  });

  list.addEventListener('change', function (e) {
    var t = e.target;
    if (t.type !== 'file' || !t.hasAttribute('data-up')) return;
    var i = +t.getAttribute('data-up');
    if (t.files && t.files[0]) upload(t.files[0], i);
    t.value = '';
  });

  list.addEventListener('click', function (e) {
    var btn = e.target.closest('[data-act]');
    if (!btn) return;
    var i = +btn.getAttribute('data-i');
    var act = btn.getAttribute('data-act');
    if (act === 'up' && i > 0) swap(i, i - 1);
    else if (act === 'down' && i < members.length - 1) swap(i, i + 1);
    else if (act === 'del') {
      var who = members[i].name || 'this member';
      if (!confirm('Remove ' + who + ' from the team page?')) return;
      members.splice(i, 1);
      markDirty(); render();
    } else if (act === 'addlink') {
      members[i].links.push({ label: '', href: '', icon: 'globe' });
      markDirty();
      render('f' + i + 'l' + (members[i].links.length - 1) + '-icon');
    } else if (act === 'dellink') {
      members[i].links.splice(+btn.getAttribute('data-li'), 1);
      markDirty(); render();
    } else if (act === 'pick') {
      var f = list.querySelector('input[type=file][data-up="' + i + '"]');
      if (f) f.click();
    }
  });

  function swap(a, b) {
    var tmp = members[a]; members[a] = members[b]; members[b] = tmp;
    markDirty();
    render('f' + b + '-name');
  }

  document.getElementById('tmadd').addEventListener('click', function () {
    members.push(normalise({}));
    markDirty();
    render('f' + (members.length - 1) + '-name');
  });

  /* ---------- avatar upload ---------- */
  function upload(file, i) {
    setStatus('Uploading ' + file.name + '...');
    fetch('/admin/website/upload?name=' + encodeURIComponent(file.name), {
      method: 'POST', body: file, credentials: 'same-origin'
    }).then(function (r) {
      return r.json().then(function (j) {
        if (!r.ok) throw new Error(j.message || 'HTTP ' + r.status);
        return j;
      });
    }).then(function (j) {
      members[i].avatar = j.url;
      var input = document.getElementById('f' + i + '-avatar');
      if (input) input.value = j.url;
      var av = list.querySelector('[data-avatar="' + i + '"]');
      if (av) av.innerHTML = avatarPreview(members[i]);
      markDirty();
      setStatus('Image uploaded', 'ok');
    }).catch(function (err) {
      setStatus('Upload failed: ' + err.message, 'err');
    });
  }

  /* ---------- save & publish ---------- */
  function setBadge(text, cls) {
    badge.style.display = 'inline-block';
    badge.textContent = text;
    badge.className = 'badge' + (cls ? ' ' + cls : '');
  }
  function pollBuild() {
    fetch('/admin/website/build/status', { credentials: 'same-origin' })
      .then(function (r) { return r.json(); })
      .then(function (s) {
        var st = (s.status && s.status.state) || '';
        var busy = s.pending || st === 'building';
        if (busy) setBadge('Building...', 'warn');
        else if (st === 'ok') setBadge('Live', 'ok');
        else if (st === 'error') setBadge('Build failed', 'err');
        if (busy || st === 'error') {
          logEl.style.display = 'block';
          logEl.textContent = s.log || '(no output yet)';
          logEl.scrollTop = logEl.scrollHeight;
        } else if (st === 'ok') {
          logEl.style.display = 'none';
        }
        buildIdle = busy ? 0 : buildIdle + 1;
        if (buildIdle > 4 && buildTimer) {
          clearInterval(buildTimer); buildTimer = null;
        }
      }).catch(function () {});
  }
  function save(publish) {
    if (saving) return;
    saving = true;
    var btn = document.getElementById(publish ? 'tmpub' : 'tmsave');
    btn.disabled = true;
    setStatus('Saving...');
    var body = new URLSearchParams();
    body.set('data', JSON.stringify({ members: members }));
    if (publish) body.set('publish', '1');
    fetch(location.pathname, {
      method: 'POST', body: body, credentials: 'same-origin'
    }).then(function (r) {
      return r.json().then(function (j) {
        if (!r.ok) throw new Error(j.message || 'HTTP ' + r.status);
        return j;
      });
    }).then(function (j) {
      dirty = false;
      var kept = j.count;
      var dropped = members.length - kept;
      var msg = 'Saved ' + kept + (kept === 1 ? ' member' : ' members');
      if (dropped > 0) {
        msg += ' - ' + dropped + (dropped === 1 ? ' row' : ' rows') +
          ' skipped (no name)';
      }
      setStatus(msg, 'ok');
      if (publish) {
        buildIdle = 0;
        if (!buildTimer) buildTimer = setInterval(pollBuild, 2000);
        pollBuild();
      }
    }).catch(function (err) {
      setStatus('Save failed: ' + err.message, 'err');
    }).finally(function () { saving = false; btn.disabled = false; });
  }
  document.getElementById('tmsave')
    .addEventListener('click', function () { save(false); });
  document.getElementById('tmpub')
    .addEventListener('click', function () { save(true); });
  document.addEventListener('keydown', function (e) {
    if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 's') {
      e.preventDefault(); save(false);
    }
  });
  window.addEventListener('beforeunload', function (e) {
    if (!dirty) return;
    e.preventDefault();
    e.returnValue = '';
  });

  render();
})();
''';

  /// Chrome for the split-view page editor. Dark, warm-neutral, amber accent
  /// to sit visually alongside the wiki itself; the preview pane's inside is
  /// styled entirely by the built site's own CSS.
  /// Chrome around the page: top bar, formatting toolbar, and the settings
  /// panel. The editing surface itself lives inside the iframe and is styled
  /// by `_wikiFrameCss`, on top of the built site's own stylesheet.
  static const _wikiEditorCss = '''
:root{--bg:#131110;--bg2:#1b1917;--bg3:#232019;--line:#2c2825;--tx:#ece7e1;
--tx2:#a89f94;--tx3:#7c7369;--accent:#e8a44e;--accent-tx:#241a0c;--ok:#8fc98f;
--err:#e07e7e;--focus:#7db3e8}
*{box-sizing:border-box}
html,body{height:100%}
body{margin:0;background:var(--bg);color:var(--tx);overflow:hidden;
font:15px/1.5 system-ui,-apple-system,"Segoe UI",sans-serif;
display:flex;flex-direction:column}
svg{width:16px;height:16px;display:block;fill:none;stroke:currentColor;
stroke-width:1.6;stroke-linecap:round;stroke-linejoin:round}
svg .f{fill:currentColor;stroke:none}
.ed-top{display:flex;align-items:center;gap:10px;padding:8px 12px;
background:var(--bg2);border-bottom:1px solid var(--line);flex:0 0 auto}
.ed-back{display:grid;place-items:center;color:var(--tx2);text-decoration:none;
width:40px;height:40px;border-radius:9px;flex:0 0 auto}
.ed-back:hover{background:var(--line);color:var(--tx)}
.ed-name{font-size:14px;font-weight:600;margin:0;color:var(--tx2);
white-space:nowrap;overflow:hidden;text-overflow:ellipsis;min-width:0}
.ed-status{margin-left:auto;font-size:13px;color:var(--tx2);white-space:nowrap;
overflow:hidden;text-overflow:ellipsis}
.ed-status.ok{color:var(--ok)}.ed-status.err{color:var(--err)}
.ed-undo{min-height:32px;padding:0 12px;border-radius:8px;cursor:pointer;
border:1px solid var(--line);background:var(--bg);color:var(--tx);
font:13px/1 inherit;font-weight:600;flex:0 0 auto}
.ed-undo:hover{background:var(--line)}
.ed-undo[hidden]{display:none}
.ed-actions{display:flex;gap:8px;flex:0 0 auto}
.ed-btn{display:inline-flex;align-items:center;gap:7px;min-height:40px;
padding:0 15px;border-radius:9px;cursor:pointer;border:1px solid var(--line);
background:var(--bg);color:var(--tx);font:inherit;font-weight:500}
.ed-btn:hover{background:var(--line)}
.ed-btn:disabled{opacity:.45;cursor:default}
.ed-primary{background:var(--accent);border-color:var(--accent);
color:var(--accent-tx);font-weight:600}
.ed-primary:hover{background:#f2b465}
.ed-icon{display:grid;place-items:center;width:36px;height:36px;padding:0;
border-radius:9px;border:1px solid transparent;background:none;
color:var(--tx2);cursor:pointer}
.ed-icon:hover{background:var(--line);color:var(--tx)}
.ed-btn:focus-visible,.ed-fmt:focus-visible,.ed-back:focus-visible,
.ed-icon:focus-visible,.ed-undo:focus-visible,.ed-src:focus-visible,
.ed-det summary:focus-visible{outline:2px solid var(--focus);outline-offset:2px}
/* ---- formatting toolbar ---- */
.ed-format{position:relative;display:flex;align-items:center;gap:3px;
padding:6px 12px;background:var(--bg2);border-bottom:1px solid var(--line);
flex:0 0 auto;flex-wrap:wrap}
.ed-fmt{display:grid;place-items:center;min-height:34px;min-width:34px;
padding:0 9px;border-radius:8px;border:1px solid transparent;background:none;
color:var(--tx2);cursor:pointer;font:13px/1 inherit}
.ed-fmt:hover:not(:disabled){background:var(--line);color:var(--tx)}
.ed-fmt:disabled{opacity:.34;cursor:default}
.ed-fmt[aria-expanded="true"]{background:var(--line);color:var(--tx);
border-color:var(--accent)}
.ed-fmt-sep{width:1px;height:20px;margin:0 5px;background:var(--line)}
.ed-tip{margin-left:8px;font-size:12.5px;color:var(--tx2)}
.ed-tip[hidden]{display:none}
/* In normal flow, not floating: a popover here would sit over the page and
   swallow clicks meant for the block being linked. */
.ed-linkpop[hidden]{display:none}
.ed-linkpop{width:100%;display:flex;flex-wrap:wrap;gap:6px;margin-top:6px;
padding:10px;background:var(--bg);border:1px solid var(--line);
border-radius:10px}
.ed-linkpop input{min-height:38px;padding:0 11px;border-radius:8px;
border:1px solid var(--line);background:var(--bg2);color:var(--tx);
font:14px inherit;flex:1;min-width:150px}
.ed-linkpop input:focus{outline:2px solid var(--focus);outline-offset:1px}
.ed-linkpop .ed-btn{min-height:38px;padding:0 16px}
/* ---- the page ---- */
.ed-stage{flex:1;min-height:0;display:flex}
#pv{flex:1;width:100%;border:0;background:#161311;display:block}
/* ---- settings panel ---- */
.ed-scrim{position:fixed;inset:0;z-index:30;background:rgba(0,0,0,.55);
opacity:0;transition:opacity .2s ease-out}
.ed-scrim.is-open{opacity:1}
.ed-scrim[hidden]{display:none}
.ed-panel{position:fixed;top:0;right:0;bottom:0;z-index:40;
width:min(430px,100%);display:flex;flex-direction:column;
background:var(--bg2);border-left:1px solid var(--line);
box-shadow:-24px 0 60px rgba(0,0,0,.45);
transform:translateX(100%);transition:transform .22s cubic-bezier(.2,.8,.3,1)}
.ed-panel.is-open{transform:none}
.ed-panel[hidden]{display:none}
.ed-panel-top{display:flex;align-items:center;gap:10px;padding:10px 10px 10px 18px;
border-bottom:1px solid var(--line);flex:0 0 auto}
.ed-panel-top h2{margin:0;font-size:15px;font-weight:600;flex:1}
.ed-panel-body{flex:1;overflow:auto;padding:18px}
.ed-lab{display:block;font-size:13px;font-weight:600;margin-bottom:4px}
.ed-help{margin:0 0 10px;font-size:12.5px;line-height:1.55;color:var(--tx2)}
.ed-help code{font:12px ui-monospace,SFMono-Regular,Consolas,monospace;
background:var(--bg);padding:1px 4px;border-radius:4px}
#fm{width:100%;padding:11px 12px;border-radius:9px;border:1px solid var(--line);
background:var(--bg);color:var(--tx);resize:vertical;min-height:150px;
font:13px/1.7 ui-monospace,SFMono-Regular,Consolas,monospace}
#fm:focus{outline:2px solid var(--focus);outline-offset:1px}
.ed-iconrow{display:flex;align-items:center;gap:10px}
.ed-iconrow input{flex:1;min-width:0;min-height:38px;padding:0 11px;
border-radius:9px;border:1px solid var(--line);background:var(--bg);
color:var(--tx);font:13px ui-monospace,SFMono-Regular,Consolas,monospace}
.ed-iconrow input:focus{outline:2px solid var(--focus);outline-offset:1px}
.ed-iconpv{width:38px;height:38px;flex:0 0 auto;object-fit:contain;
border-radius:8px;border:1px solid var(--line);background:var(--bg)}
.ed-iconpv[hidden]{display:none}
.ed-iconbtns{display:flex;gap:8px;margin:8px 0 18px}
.ed-iconbtns .ed-btn{min-height:34px;padding:0 14px}
.ed-det{margin-top:16px;border-top:1px solid var(--line);padding-top:12px}
.ed-det summary{font-size:13px;color:var(--tx2);cursor:pointer;
user-select:none;border-radius:6px}
.ed-det summary:hover{color:var(--tx)}
.ed-keys{display:grid;grid-template-columns:auto 1fr;gap:6px 14px;
margin:12px 0 0;font-size:12.5px}
.ed-keys dt{color:var(--tx);font-weight:600;white-space:nowrap}
.ed-keys dd{margin:0;color:var(--tx2)}
.ed-src{margin:12px 0 0;padding:12px;max-height:320px;overflow:auto;
background:var(--bg);border:1px solid var(--line);border-radius:9px;
color:var(--tx2);white-space:pre-wrap;word-break:break-word;
font:12px/1.65 ui-monospace,SFMono-Regular,Consolas,monospace}
@media(max-width:760px){
.ed-name{display:none}
.ed-btn>span{display:none}
#setbtn{padding:0 11px}
.ed-tip{display:none}
}
/* Nine tools, one row: wrapping left a single icon stranded on a second
   line, which read as a broken toolbar rather than a compact one. */
@media(max-width:480px){
.ed-format{gap:1px;padding:6px 8px}
.ed-fmt{min-width:32px;padding:0 5px}
.ed-fmt-sep{margin:0 2px}
.ed-top{gap:6px;padding:8px}
.ed-btn{padding:0 12px}
}
@media(prefers-reduced-motion:reduce){
.ed-panel,.ed-scrim{transition:none}
}
@media(prefers-reduced-motion:no-preference){
.ed-btn,.ed-fmt,.ed-icon{transition:background .15s ease-out,color .15s ease-out}
}''';

  /// Styling for the editing surface itself. It is injected into the iframe on
  /// top of the built site's real stylesheet, so a block being edited keeps the
  /// exact typography of the block it replaces and nothing jumps on the swap.
  static const _wikiFrameCss = '''
html{scrollbar-color:#3a352f transparent}
body{padding:0}
.wiki-shell{display:block!important;min-height:0!important;max-width:1000px;
margin:0 auto;padding:2.2rem 1rem 45vh!important}
.wiki-card{padding-left:62px}
.wiki-title-row{position:relative}
.wiki-title{outline:0;border-radius:6px}
.wiki-title:focus{box-shadow:0 0 0 2px rgba(232,164,78,.5)}
.wiki-title:empty:before{content:attr(data-ph);color:#978c7d}
.blk{position:relative}
.blk-in{min-width:0}
.blk:not(.is-edit){cursor:text}
.blk:not(.is-edit):hover{border-radius:3px;background:rgba(232,164,78,.06);
box-shadow:0 0 0 7px rgba(232,164,78,.06)}
.blk.is-edit:before{content:"";position:absolute;left:-14px;top:.15em;
bottom:.15em;width:2px;border-radius:2px;background:#e8a44e}
.blk-in a{cursor:text}
.blk img{pointer-events:none}
.blk-ph{color:#978c7d}
.blk-gut{position:absolute;right:100%;top:0;padding-right:9px;display:flex;
flex-direction:column;gap:2px;opacity:0;transition:opacity .12s ease-out}
.blk:hover>.blk-gut,.blk.is-edit>.blk-gut,.blk-gut:focus-within{opacity:1}
.blk-g{width:26px;height:26px;padding:0;display:grid;place-items:center;
border-radius:7px;border:1px solid transparent;background:none;color:#7c7369;
cursor:pointer;-webkit-appearance:none}
.blk-g:hover{background:#2b2622;color:#ece7e1}
.blk-g:focus-visible{outline:2px solid #7db3e8;outline-offset:1px}
.blk-g.drag{cursor:grab}
.blk-g.drag:active{cursor:grabbing}
.blk-g svg{width:15px;height:15px;display:block;fill:none;stroke:currentColor;
stroke-width:1.7;stroke-linecap:round;stroke-linejoin:round}
.blk-g svg .f{fill:currentColor;stroke:none}
.blk.dragging{opacity:.35}
.blk.drop-before{box-shadow:0 -3px 0 0 #e8a44e}
.blk.drop-after{box-shadow:0 3px 0 0 #e8a44e}
.blk-ed{display:block;width:100%;margin:0;padding:0;border:0;background:none;
color:inherit;font:inherit;line-height:inherit;letter-spacing:inherit;
resize:none;overflow:hidden;outline:0;caret-color:#e8a44e;
-webkit-appearance:none}
.blk-ed::placeholder{color:#978c7d}
.blk-list{padding-left:1.35em}
.blk-mono{font:13px/1.7 ui-monospace,SFMono-Regular,Consolas,monospace;
color:#d6cfc6;background:rgba(255,255,255,.035);border-radius:9px;
border:1px solid rgba(255,255,255,.08);padding:12px 14px}
#tail{min-height:30vh;cursor:text}
@media(max-width:820px){
.wiki-card{padding-left:46px}
.blk-gut{padding-right:5px}
}
@media(pointer:coarse){
.blk-g{width:38px;height:38px}
.blk:hover>.blk-gut{opacity:0}
.blk.is-edit>.blk-gut{opacity:1}
}
@media(prefers-reduced-motion:reduce){
.blk-gut{transition:none}
}''';

  /// The whole client side of the editor. The page is rendered once with the
  /// built site's own CSS, and every block is edited *in place*: clicking a
  /// paragraph swaps it for a textarea holding that block's Markdown, sized and
  /// typeset exactly like the text it replaced; leaving re-renders it. Markdown
  /// is therefore never round-tripped through HTML — what gets saved is what
  /// was typed, which is why there is no separate source pane to reconcile.
  static const _wikiEditorJs = r'''
(function () {
'use strict';
var pv = document.getElementById('pv');
var fm = document.getElementById('fm');
var statusEl = document.getElementById('status');
var undoBtn = document.getElementById('undobtn');
var tipEl = document.getElementById('tip');
var srcView = document.getElementById('srcview');
var dirty = false, saving = false, pollTimer = null, undoTimer = null;
var doc = null, prose = null, ttl = null;
var blocks = [], active = null, holdFocus = false, pendingUndo = null;

/* ---------- frontmatter ---------- */
function splitFM(text) {
  if (text.slice(0, 4) === '---\n' || text === '---') {
    var end = text.indexOf('\n---', 3);
    if (end > 0) {
      // Drop the newline closing the "---" line plus any blank lines after it:
      // fullContent() always re-adds exactly one, so keeping them grew the gap
      // above the first paragraph by a line on every save.
      var rest = text.slice(end + 4).replace(/^(?:[ \t]*\n)+/, '');
      return { fm: text.slice(4, end), body: rest };
    }
  }
  return { fm: '', body: text };
}
function titleOf() {
  var m = fm.value.match(/^title:\s*["']?(.*?)["']?\s*$/m);
  return m && m[1] ? m[1] : '';
}
function yamlScalar(v) {
  if (v === '') return '""';
  if (/^[A-Za-z][^:#\n"']*$/.test(v) && !/\s$/.test(v)) return v;
  return '"' + v.replace(/\\/g, '\\\\').replace(/"/g, '\\"') + '"';
}
function fmSetTitle(v) {
  var line = 'title: ' + yamlScalar(v);
  var t = fm.value;
  fm.value = /^title:/m.test(t) ? t.replace(/^title:.*$/m, line)
    : (t.trim() ? line + '\n' + t.replace(/^\n+/, '') : line);
}

function fmGet(key) {
  var m = fm.value.match(new RegExp('^' + key + ':\\s*(.*)$', 'm'));
  return m ? m[1].trim().replace(/^["']|["']$/g, '') : '';
}
function fmSet(key, v) {
  var re = new RegExp('^' + key + ':.*$', 'm');
  var t = fm.value;
  if (!v) {
    // Drop the key entirely rather than leaving an empty value behind, so an
    // unset icon is indistinguishable from a page that never had one.
    fm.value = t.replace(re, '').replace(/\n{2,}/g, '\n').replace(/^\n+/, '');
    return;
  }
  var line = key + ': ' + yamlScalar(v);
  fm.value = re.test(t) ? t.replace(re, line)
    : (t.trim() ? t.replace(/\s+$/, '') + '\n' + line : line);
}

/* ---------- markdown -> html (block level, for the page view) ---------- */
function esc(s) {
  return s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;').replace(/'/g, '&#39;');
}
// Links in a page are clickable here, inside the dashboard, so only the
// schemes a page needs keep their target; "javascript:" and friends don't.
// Control characters go first: browsers ignore them in front of a scheme.
function safeHref(u) {
  var bare = u.replace(/[\u0000-\u0020]/g, '');
  var scheme = /^([^\/?#]*?):/.exec(bare);
  return !scheme || /^(https?|mailto)$/i.test(scheme[1]) ? u : '#';
}
function mapSrc(u) {
  // Site-absolute assets go through the authed preview proxy, so uploads that
  // have not been published yet still render.
  return u.charAt(0) === '/' ? '/admin/website/preview/public' + u : u;
}
// Each rule runs over the output of the ones before it, so a tag with
// attributes is swapped for a placeholder until the end. Otherwise a link
// could start inside an image's alt text and close the attribute around it,
// and the rest of the page's text would become attributes of its own.
function inline(s) {
  var kept = [];
  function keep(html) {
    return '\u0000' + (kept.push(html) - 1) + '\u0000';
  }
  function attr(v) { return v.replace(/\u0000\d+\u0000/g, ''); }
  s = esc(s.replace(/\u0000/g, ''));
  s = s.replace(/`([^`]+)`/g, function (_, c) {
    return keep('<code>' + c + '</code>');
  });
  s = s.replace(/!\[([^\]]*)\]\(([^)\s]+)\)/g, function (_, alt, u) {
    return keep('<img src="' + mapSrc(attr(u)) + '" alt="' + attr(alt) +
      '" style="max-width:100%">');
  });
  s = s.replace(/\[([^\]]+)\]\(([^)\s]+)\)/g, function (_, label, u) {
    return keep('<a href="' + safeHref(attr(u)) + '">') + label + '</a>';
  });
  s = s.replace(/\*\*([^*]+)\*\*/g, '<strong>$1</strong>');
  s = s.replace(/(^|[^*])\*([^*\n]+)\*/g, '$1<em>$2</em>');
  return s.replace(/\u0000(\d+)\u0000/g, function (_, i) { return kept[i]; });
}
var RE_LIST = /^\s*([-*]|\d+\.)\s+/;
var RE_QUOTE = /^\s*>/;
function blockHtml(b) {
  var m;
  if (!b || !b.trim())
    return { h: '<p class="blk-ph">Empty block — click to write</p>', kind: 'p', tag: 'p' };
  if ((m = b.match(/^```(\w*)\n?([\s\S]*?)\n?```\s*$/)))
    return { h: '<pre><code>' + esc(m[2]) + '</code></pre>', kind: 'code', tag: 'div' };
  if ((m = b.match(/^(#{1,6})\s+(.*)$/m))) {
    var lvl = m[1].length; // same mapping as the site's markdown renderer
    return { h: '<h' + lvl + '>' + inline(m[2]) + '</h' + lvl + '>',
      kind: 'h', tag: 'h' + lvl };
  }
  if (/^(-{3,}|\*{3,})\s*$/.test(b)) return { h: '<hr>', kind: 'hr', tag: 'p' };
  var lines = b.split('\n');
  if (lines.every(function (l) { return RE_LIST.test(l); })) {
    var ordered = /^\s*\d+\./.test(lines[0]);
    var items = lines.map(function (l) {
      return '<li>' + inline(l.replace(RE_LIST, '')) + '</li>';
    }).join('');
    return { h: (ordered ? '<ol>' : '<ul>') + items + (ordered ? '</ol>' : '</ul>'),
      kind: 'list', tag: 'p' };
  }
  if (lines.every(function (l) { return RE_QUOTE.test(l); })) {
    return { h: '<blockquote><p>' + lines.map(function (l) {
      return inline(l.replace(/^\s*>\s?/, ''));
    }).join('<br>') + '</p></blockquote>', kind: 'quote', tag: 'blockquote' };
  }
  if (lines.length > 1 && lines[0].indexOf('|') >= 0 &&
      /^[\s|:-]+$/.test(lines[1] || '')) {
    var row = function (l, tg) {
      var cells = l.replace(/^\s*\|/, '').replace(/\|\s*$/, '').split('|');
      return '<tr>' + cells.map(function (c) {
        return '<' + tg + '>' + inline(c.trim()) + '</' + tg + '>';
      }).join('') + '</tr>';
    };
    return { h: '<table><thead>' + row(lines[0], 'th') + '</thead><tbody>' +
      lines.slice(2).map(function (l) { return row(l, 'td'); }).join('') +
      '</tbody></table>', kind: 'table', tag: 'div' };
  }
  if (/^\s*!\[([^\]]*)\]\(([^)\s]+)\)\s*$/.test(b))
    return { h: '<p>' + inline(b.trim()) + '</p>', kind: 'img', tag: 'p' };
  return { h: '<p>' + inline(lines.join('\n')) + '</p>', kind: 'p', tag: 'p' };
}
function blocksOf(body) {
  var out = [], cur = [], inFence = false;
  body.split('\n').forEach(function (line) {
    if (/^```/.test(line)) inFence = !inFence;
    if (!inFence && /^\s*$/.test(line)) {
      if (cur.length) { out.push(cur.join('\n')); cur = []; }
    } else {
      cur.push(line);
    }
  });
  if (cur.length) out.push(cur.join('\n'));
  return out.length ? out : [''];
}

/* ---------- the page frame ---------- */
var SVG = '<svg viewBox="0 0 16 16" aria-hidden="true">';
var GUT = '<div class="blk-gut" contenteditable="false">' +
  '<span class="blk-g drag" role="button" tabindex="0" draggable="true" ' +
  'aria-label="Move this block" title="Drag to move — or Alt+Up / Alt+Down">' + SVG +
  '<circle class="f" cx="6" cy="3.6" r="1.15"/><circle class="f" cx="10" cy="3.6" r="1.15"/>' +
  '<circle class="f" cx="6" cy="8" r="1.15"/><circle class="f" cx="10" cy="8" r="1.15"/>' +
  '<circle class="f" cx="6" cy="12.4" r="1.15"/><circle class="f" cx="10" cy="12.4" r="1.15"/>' +
  '</svg></span>' +
  '<button class="blk-g" type="button" data-act="add" ' +
  'aria-label="Insert a block below" title="Insert a block below">' + SVG +
  '<path d="M8 3.5v9M3.5 8h9"/></svg></button>' +
  '<button class="blk-g" type="button" data-act="del" ' +
  'aria-label="Delete this block" title="Delete this block">' + SVG +
  '<path d="M4 4l8 8M12 4l-8 8"/></svg></button>' +
  '</div>';

// The frame shares the dashboard's origin, and its policy allows inline
// scripts. Nothing in the page needs one, so the frame allows none: text that
// still got past inline() above could not run. This script's own listeners
// on the frame are unaffected.
pv.srcdoc = '<!doctype html><html data-theme="wiki"><head><meta charset="utf-8">' +
  '<meta http-equiv="Content-Security-Policy" content="script-src \'none\'">' +
  '<link rel="stylesheet" href="/admin/website/preview/page.css">' +
  '<style>' + window.__initial.frameCss + '</style></head><body>' +
  '<main id="main"><div class="wiki-shell"><article class="wiki-card">' +
  '<div class="wiki-title-row"><h1 class="wiki-title" id="ttl" spellcheck="false" ' +
  'data-ph="Untitled page"></h1></div>' +
  '<div class="prose" style="margin-top:2rem" id="prose"></div>' +
  '<div id="tail"></div>' +
  '</article></div></main></body></html>';

function blkEl(i) {
  return prose ? prose.querySelector('.blk[data-i="' + i + '"]') : null;
}
function blkHtml(md, i) {
  var r = blockHtml(md == null ? '' : md);
  return '<div class="blk" data-i="' + i + '" data-kind="' + r.kind +
    '" data-tag="' + r.tag + '">' + GUT + '<div class="blk-in">' + r.h + '</div></div>';
}
function renderAll() {
  if (!prose) return;
  var h = '';
  for (var i = 0; i < blocks.length; i++) h += blkHtml(blocks[i], i);
  prose.innerHTML = h;
}
function renderBlock(i) {
  var el = blkEl(i);
  if (!el) { renderAll(); return; }
  var box = doc.createElement('div');
  box.innerHTML = blkHtml(blocks[i], i);
  el.parentNode.replaceChild(box.firstChild, el);
}

/* ---------- click -> caret ----------
   The click gives an offset into the *rendered* text while the textarea holds
   Markdown. Walking the two together and skipping the source characters that
   produce no visible text (**, [](), #) maps one to the other closely enough
   that the caret lands on the word that was clicked. */
function visOffsetAt(inEl, x, y) {
  var r = null;
  if (doc.caretRangeFromPoint) r = doc.caretRangeFromPoint(x, y);
  else if (doc.caretPositionFromPoint) {
    var cp = doc.caretPositionFromPoint(x, y);
    if (cp) { r = doc.createRange(); r.setStart(cp.offsetNode, cp.offset); }
  }
  if (!r || !inEl.contains(r.startContainer)) return null;
  var pre = doc.createRange();
  pre.selectNodeContents(inEl);
  try { pre.setEnd(r.startContainer, r.startOffset); } catch (e) { return null; }
  return pre.toString().length;
}
function mdOffset(md, vis, n) {
  if (!n || n <= 0) return 0;
  var i = 0, j = 0, ws = /\s/;
  while (i < md.length && j < n) {
    var a = md.charAt(i), b = vis.charAt(j);
    if (a === b || (ws.test(a) && ws.test(b))) { i++; j++; } else { i++; }
  }
  return i;
}

/* ---------- editing a block in place ---------- */
function autosize(ta) {
  ta.style.height = 'auto';
  ta.style.height = ta.scrollHeight + 'px';
}
function exitEdit() {           // returns the index removed, else null
  if (!active) return null;
  var i = active.i, v = active.ta.value.replace(/\s+$/, '');
  active = null;
  syncToolbar();
  blocks[i] = v;
  if (!v.trim() && blocks.length > 1) { blocks.splice(i, 1); renderAll(); return i; }
  renderBlock(i);
  return null;
}
function enterEdit(i, caret) {
  if (active && active.i === i) return;
  var removed = exitEdit();
  if (removed !== null && removed < i) i--;
  if (i < 0 || i >= blocks.length) return;
  var el = blkEl(i);
  if (!el) return;
  var md = blocks[i] == null ? '' : blocks[i];
  var kind = el.getAttribute('data-kind') || 'p';
  var tag = el.getAttribute('data-tag') || 'p';
  var pos = caret === 'start' ? 0
    : (caret === 'end' || caret == null) ? md.length
    : Math.max(0, Math.min(md.length, caret));
  var mim = doc.createElement(tag);
  mim.className = 'blk-mim' +
    (kind === 'code' || kind === 'table' ? ' blk-mono' : '') +
    (kind === 'list' ? ' blk-list' : '');
  var ta = doc.createElement('textarea');
  ta.className = 'blk-ed';
  ta.rows = 1;
  ta.spellcheck = kind !== 'code';
  ta.value = md;
  ta.setAttribute('aria-label',
    'Block ' + (i + 1) + ' of ' + blocks.length + ', Markdown source');
  if (!md) ta.placeholder = 'Write here — Markdown works: **bold**, ## Heading, - list';
  mim.appendChild(ta);
  var inEl = el.querySelector('.blk-in');
  inEl.innerHTML = '';
  inEl.appendChild(mim);
  el.classList.add('is-edit');
  active = { i: i, ta: ta, kind: kind };
  bindTa(ta);
  autosize(ta);
  ta.focus();
  try { ta.setSelectionRange(pos, pos); } catch (e) {}
  syncToolbar();
}
function enterEditAt(i, x, y) {
  var el = blkEl(i), vis = null;
  if (el) {
    var inEl = el.querySelector('.blk-in');
    var n = visOffsetAt(inEl, x, y);
    if (n !== null) vis = mdOffset(blocks[i] || '', inEl.textContent, n);
  }
  enterEdit(i, vis === null ? 'end' : vis);
}
function editTail() {
  var last = blocks.length - 1;
  if (last >= 0 && !(blocks[last] || '').trim()) { enterEdit(last, 'end'); return; }
  exitEdit();
  blocks.push('');
  renderAll();
  enterEdit(blocks.length - 1, 'start');
}

/* ---------- structural edits ----------
   Typing is covered by the textarea's own undo stack; moving, inserting and
   deleting whole blocks is not, so those offer an explicit Undo instead. */
function snapshot() { pendingUndo = blocks.slice(); showUndo(); }
function showUndo() {
  undoBtn.hidden = false;
  clearTimeout(undoTimer);
  undoTimer = setTimeout(function () {
    undoBtn.hidden = true;
    pendingUndo = null;
  }, 15000);
}
undoBtn.addEventListener('click', function () {
  if (!pendingUndo) return;
  blocks = pendingUndo;
  pendingUndo = null;
  undoBtn.hidden = true;
  active = null;
  markDirty();
  renderAll();
  syncToolbar();
  setStatus('Reverted', 'ok');
});
function insertBlock(at, text) {
  snapshot();
  blocks.splice(at, 0, text || '');
  markDirty();
  renderAll();
}
function delBlock(i) {
  snapshot();
  blocks.splice(i, 1);
  if (!blocks.length) blocks = [''];
  markDirty();
  renderAll();
  setStatus('Block removed', 'ok');
}
function moveBlock(from, to) {
  if (from < 0 || from >= blocks.length || from === to || from + 1 === to) return null;
  snapshot();
  var b = blocks.splice(from, 1)[0];
  var at = from < to ? to - 1 : to;
  if (at < 0) at = 0;
  if (at > blocks.length) at = blocks.length;
  blocks.splice(at, 0, b);
  markDirty();
  renderAll();
  return at;
}
function splitAt(pos) {
  var i = active.i, v = active.ta.value;
  var before = v.slice(0, pos).replace(/\s+$/, '');
  var after = v.slice(pos).replace(/^[ \t]+/, '');
  active = null;
  blocks[i] = before;
  blocks.splice(i + 1, 0, after);
  markDirty();
  renderAll();
  enterEdit(i + 1, 'start');
}

/* ---------- keyboard inside a block ---------- */
function curLine(ta) {
  var s = ta.selectionStart;
  return ta.value.slice(ta.value.lastIndexOf('\n', s - 1) + 1, s);
}
function insertAt(ta, text) {
  var s = ta.selectionStart, e = ta.selectionEnd;
  ta.value = ta.value.slice(0, s) + text + ta.value.slice(e);
  blocks[active.i] = ta.value;
  ta.setSelectionRange(s + text.length, s + text.length);
  markDirty();
  autosize(ta);
}
function onTaKey(e) {
  var ta = e.currentTarget;
  if (!active || active.ta !== ta) return;
  var k = active.kind, i = active.i;
  if (e.altKey && (e.key === 'ArrowUp' || e.key === 'ArrowDown')) {
    e.preventDefault();
    var caret = ta.selectionStart;
    blocks[i] = ta.value;
    active = null;
    var at = moveBlock(i, e.key === 'ArrowUp' ? i - 1 : i + 2);
    enterEdit(at == null ? i : at, caret);
    return;
  }
  if (e.key === 'Escape') { e.preventDefault(); exitEdit(); return; }
  if (e.key === 'Enter' && !e.shiftKey && !e.ctrlKey && !e.metaKey) {
    if (k === 'code' || k === 'table') return;      // a newline belongs here
    if (k === 'quote') { e.preventDefault(); insertAt(ta, '\n> '); return; }
    if (k === 'list') {
      var m = curLine(ta).match(/^(\s*)([-*]|\d+\.)\s+(.*)$/);
      if (m && m[3]) {
        e.preventDefault();
        var next = /^\d+\./.test(m[2]) ? (parseInt(m[2], 10) + 1) + '. ' : m[2] + ' ';
        insertAt(ta, '\n' + m[1] + next);
        return;
      }
      if (m) {              // empty item: leave the list, start a block below
        e.preventDefault();
        var cut = ta.value.lastIndexOf('\n', ta.selectionStart - 1) + 1;
        ta.value = ta.value.slice(0, cut).replace(/\s+$/, '');
        blocks[i] = ta.value;
        splitAt(ta.value.length);
        return;
      }
    }
    e.preventDefault();
    splitAt(ta.selectionStart);
    return;
  }
  if (e.key === 'Backspace' && ta.selectionStart === 0 && ta.selectionEnd === 0) {
    if (!ta.value) {
      e.preventDefault();
      if (blocks.length === 1) return;
      active = null;
      delBlock(i);
      if (i - 1 >= 0) enterEdit(i - 1, 'end');
      return;
    }
    // Merging is only safe between two plain paragraphs; anything else would
    // silently change what the block is.
    if (i > 0 && k === 'p' && blockHtml(blocks[i - 1] || '').kind === 'p') {
      e.preventDefault();
      snapshot();
      var joinAt = blocks[i - 1].length + 1;
      blocks[i - 1] = blocks[i - 1] + '\n' + ta.value;
      blocks.splice(i, 1);
      active = null;
      markDirty();
      renderAll();
      enterEdit(i - 1, joinAt);
      return;
    }
  }
  if (e.key === 'ArrowUp' && !e.shiftKey && ta.selectionStart === ta.selectionEnd &&
      ta.value.lastIndexOf('\n', ta.selectionStart - 1) < 0 && i > 0) {
    e.preventDefault();
    enterEdit(i - 1, 'end');
    return;
  }
  if (e.key === 'ArrowDown' && !e.shiftKey && ta.selectionStart === ta.selectionEnd &&
      ta.value.indexOf('\n', ta.selectionStart) < 0 && i < blocks.length - 1) {
    e.preventDefault();
    enterEdit(i + 1, 'start');
    return;
  }
  if ((e.ctrlKey || e.metaKey) && !e.shiftKey) {
    var key = e.key.toLowerCase();
    if (key === 'b') { e.preventDefault(); doFmt('bold'); }
    else if (key === 'i') { e.preventDefault(); doFmt('italic'); }
    else if (key === 'k') { e.preventDefault(); openLinkPop(); }
    else if (key === 's') { e.preventDefault(); save(false); }
  }
}
function bindTa(ta) {
  ta.addEventListener('input', function () {
    if (active && active.ta === ta) blocks[active.i] = ta.value;
    markDirty();
    autosize(ta);
  });
  ta.addEventListener('keydown', onTaKey);
  ta.addEventListener('blur', function () {
    if (holdFocus) return;
    setTimeout(function () {
      if (holdFocus || !active || active.ta !== ta) return;
      if (doc.activeElement === ta) return;
      exitEdit();
    }, 0);
  });
  ta.addEventListener('paste', function (e) {
    var files = e.clipboardData && e.clipboardData.files;
    if (files && files.length) { e.preventDefault(); uploadFiles(files, active.i + 1); }
  });
}

/* ---------- wiring the frame ---------- */
var dragFrom = -1;
function clearDrop() {
  Array.prototype.forEach.call(prose.querySelectorAll('.drop-before,.drop-after'),
    function (el) { el.classList.remove('drop-before', 'drop-after'); });
}
function bindFrame() {
  doc = pv.contentDocument;
  prose = doc.getElementById('prose');
  ttl = doc.getElementById('ttl');
  ttl.setAttribute('contenteditable', 'plaintext-only');
  if (ttl.contentEditable !== 'plaintext-only') ttl.setAttribute('contenteditable', 'true');
  ttl.textContent = titleOf();
  ttl.addEventListener('input', function () {
    fmSetTitle(ttl.textContent.replace(/\n/g, ' ').trim());
    markDirty();
  });
  ttl.addEventListener('keydown', function (e) {
    if (e.key === 'Enter') { e.preventDefault(); enterEdit(0, 'start'); }
    else if (e.key === 'Escape') ttl.blur();
    else if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 's') {
      e.preventDefault(); save(false);
    }
  });
  ttl.addEventListener('paste', function (e) {
    e.preventDefault();
    var t = (e.clipboardData && e.clipboardData.getData('text')) || '';
    doc.execCommand('insertText', false, t.replace(/\s+/g, ' '));
  });
  renderAll();

  doc.addEventListener('click', function (e) {
    var t = e.target;
    if (!t || !t.closest) return;
    if (!linkpop.hidden) closeLinkPop(false);
    var g = t.closest('.blk-g');
    if (g) {
      e.preventDefault();
      var act = g.getAttribute('data-act');
      if (!act) return;                       // the drag handle
      var gi = +g.closest('.blk').getAttribute('data-i');
      var removed = exitEdit();
      if (removed !== null && removed < gi) gi--;
      if (act === 'add') { insertBlock(gi + 1, ''); enterEdit(gi + 1, 'start'); }
      else delBlock(gi);
      return;
    }
    if (t.closest('.wiki-title')) return;
    if (t.closest('#tail')) { e.preventDefault(); editTail(); return; }
    var blk = t.closest('.blk');
    if (!blk) { exitEdit(); return; }
    if (blk.classList.contains('is-edit')) return;
    if (t.closest('a')) e.preventDefault();   // never navigate out of the editor
    enterEditAt(+blk.getAttribute('data-i'), e.clientX, e.clientY);
  });

  doc.addEventListener('keydown', function (e) {
    var t = e.target;
    var onHandle = t && t.classList && t.classList.contains('drag');
    if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 's' &&
        !(t && t.classList && t.classList.contains('blk-ed'))) {
      e.preventDefault();
      save(false);
      return;
    }
    if (!onHandle) return;
    if (e.altKey && (e.key === 'ArrowUp' || e.key === 'ArrowDown')) {
      e.preventDefault();
      var hi = +t.closest('.blk').getAttribute('data-i');
      var removed = exitEdit();
      if (removed !== null && removed < hi) hi--;
      var at = moveBlock(hi, e.key === 'ArrowUp' ? hi - 1 : hi + 2);
      var moved = blkEl(at == null ? hi : at);
      if (moved) moved.querySelector('.blk-g.drag').focus();
    }
    if (e.key === 'Enter' || e.key === ' ') e.preventDefault();
  });

  doc.addEventListener('dragstart', function (e) {
    var h = e.target.closest && e.target.closest('.blk-g.drag');
    if (!h) { e.preventDefault(); return; }
    var blk = h.closest('.blk');
    // Deliberately no re-render here: replacing the drag source mid-dragstart
    // cancels the drag. The textarea's value is already mirrored into blocks
    // on every keystroke, and dragend repaints.
    if (active) { blocks[active.i] = active.ta.value; active = null; syncToolbar(); }
    dragFrom = +blk.getAttribute('data-i');
    blk.classList.add('dragging');
    e.dataTransfer.effectAllowed = 'move';
    try { e.dataTransfer.setData('text/plain', 'blk'); } catch (x) {}
  });
  doc.addEventListener('dragend', function () {
    dragFrom = -1;
    clearDrop();
    renderAll();
  });
  doc.addEventListener('dragover', function (e) {
    e.preventDefault();               // allow the drop (block moves and OS files)
    var blk = e.target.closest && e.target.closest('.blk');
    clearDrop();
    if (!blk) return;
    var r = blk.getBoundingClientRect();
    blk.classList.add(e.clientY < r.top + r.height / 2 ? 'drop-before' : 'drop-after');
  });
  doc.addEventListener('drop', function (e) {
    e.preventDefault();
    var blk = e.target.closest && e.target.closest('.blk');
    var idx = blocks.length;
    if (blk) {
      var r = blk.getBoundingClientRect();
      idx = +blk.getAttribute('data-i') + (e.clientY < r.top + r.height / 2 ? 0 : 1);
    }
    clearDrop();
    if (e.dataTransfer.files && e.dataTransfer.files.length) {
      uploadFiles(e.dataTransfer.files, idx);
    } else if (dragFrom >= 0) {
      moveBlock(dragFrom, idx);
    }
    dragFrom = -1;
  });

  // Web fonts land after first paint; a textarea sized before they do is short.
  if (doc.fonts && doc.fonts.ready) {
    doc.fonts.ready.then(function () { if (active) autosize(active.ta); });
  }
}
pv.addEventListener('load', bindFrame);

/* ---------- toolbar ---------- */
function setStatus(msg, cls) {
  statusEl.textContent = msg;
  statusEl.className = 'ed-status' + (cls ? ' ' + cls : '');
}
function markDirty() { dirty = true; setStatus(''); }
function syncToolbar() {
  var on = !!active;
  Array.prototype.forEach.call(document.querySelectorAll('.ed-fmt[data-block]'),
    function (b) { b.disabled = !on; });
  tipEl.hidden = on;
}
function stripMarkers(l) {
  return l.replace(/^\s*#{1,6}\s+/, '').replace(/^\s*>\s?/, '').replace(RE_LIST, '');
}
function applyBlock(v, caret) {
  var i = active.i;
  blocks[i] = v;
  active = null;
  markDirty();
  renderBlock(i);
  enterEdit(i, caret == null ? 'end' : caret);
}
function wrapSel(before, after, ph) {
  var ta = active.ta, s = ta.selectionStart, e = ta.selectionEnd;
  var sel = ta.value.slice(s, e) || ph || '';
  ta.value = ta.value.slice(0, s) + before + sel + after + ta.value.slice(e);
  blocks[active.i] = ta.value;
  markDirty();
  autosize(ta);
  ta.focus();
  ta.setSelectionRange(s + before.length, s + before.length + sel.length);
}
function blockFmt(marker, re) {
  var ta = active.ta, lines = ta.value.split('\n');
  var real = lines.filter(function (l) { return l.trim(); });
  var on = real.length > 0 && real.every(function (l) { return re.test(l); });
  var caret = ta.selectionStart;
  var out = lines.map(function (l) {
    if (!l.trim()) return l;
    var bare = stripMarkers(l);
    return on ? bare : marker + bare;
  }).join('\n');
  applyBlock(out, Math.max(0, caret + (out.length - ta.value.length)));
}
function doFmt(name) {
  if (!active) return;
  if (name === 'bold') wrapSel('**', '**', 'bold text');
  else if (name === 'italic') wrapSel('*', '*', 'italic text');
  else if (name === 'code') wrapSel('`', '`', 'code');
  else if (name === 'h2') blockFmt('## ', /^\s*##\s+/);
  else if (name === 'h3') blockFmt('### ', /^\s*###\s+/);
  else if (name === 'list') blockFmt('- ', RE_LIST);
  else if (name === 'quote') blockFmt('> ', /^\s*>\s?/);
}
Array.prototype.forEach.call(document.querySelectorAll('.ed-fmt'), function (b) {
  // Keep the block focused: a focus change here would end the edit mid-action.
  b.addEventListener('mousedown', function (e) { e.preventDefault(); });
});
document.querySelector('.ed-format').addEventListener('click', function (e) {
  var b = e.target.closest && e.target.closest('.ed-fmt[data-fmt]');
  if (!b || b.disabled) return;
  doFmt(b.getAttribute('data-fmt'));
});

/* ---------- link popover: a name readers can click, not a bare URL ------- */
var linkbtn = document.getElementById('linkbtn');
var linkpop = document.getElementById('linkpop');
var linktext = document.getElementById('linktext');
var linkurl = document.getElementById('linkurl');
var linkgo = document.getElementById('linkgo');
var linkAt = null;
function openLinkPop() {
  if (!active) return;
  var ta = active.ta;
  linkAt = { i: active.i, s: ta.selectionStart, e: ta.selectionEnd };
  linktext.value = ta.value.slice(linkAt.s, linkAt.e);
  linkurl.value = '';
  linkpop.hidden = false;
  linkbtn.setAttribute('aria-expanded', 'true');
  holdFocus = true;                 // the popover inputs take focus by design
  (linktext.value ? linkurl : linktext).focus();
}
function closeLinkPop(refocus) {
  linkpop.hidden = true;
  linkbtn.setAttribute('aria-expanded', 'false');
  holdFocus = false;
  linkAt = null;
  if (refocus && active) active.ta.focus();
}
linkbtn.addEventListener('click', function () {
  if (linkpop.hidden) openLinkPop(); else closeLinkPop(true);
});
linkgo.addEventListener('click', function () {
  var url = linkurl.value.trim();
  if (!url) { linkurl.focus(); return; }
  if (!linkAt || !active || active.i !== linkAt.i) { closeLinkPop(false); return; }
  var text = linktext.value.trim() || url;
  var ta = active.ta, s = linkAt.s, e = linkAt.e;
  var md = '[' + text + '](' + url + ')';
  ta.value = ta.value.slice(0, s) + md + ta.value.slice(e);
  blocks[active.i] = ta.value;
  markDirty();
  autosize(ta);
  closeLinkPop(true);
  ta.setSelectionRange(s + md.length, s + md.length);
});
linkurl.addEventListener('keydown', function (e) {
  if (e.key === 'Enter') { e.preventDefault(); linkgo.click(); }
  else if (e.key === 'Escape') closeLinkPop(true);
});
linktext.addEventListener('keydown', function (e) {
  if (e.key === 'Enter') { e.preventDefault(); linkurl.focus(); }
  else if (e.key === 'Escape') closeLinkPop(true);
});

/* ---------- images ---------- */
function uploadFiles(files, atIdx) {
  Array.prototype.forEach.call(files, function (file) {
    if (!/^image\//.test(file.type)) return;
    setStatus('Uploading ' + file.name + '…');
    fetch('/admin/website/upload?name=' + encodeURIComponent(file.name), {
      method: 'POST', body: file, credentials: 'same-origin'
    }).then(function (r) {
      return r.json().then(function (j) { return { ok: r.ok, j: j }; });
    }).then(function (res) {
      if (!res.ok) throw new Error(res.j.message || 'upload failed');
      var at = atIdx == null || atIdx > blocks.length ? blocks.length : atIdx;
      var removed = exitEdit();
      if (removed !== null && removed < at) at--;
      insertBlock(at, '![' + file.name.replace(/\.[^.]+$/, '') + '](' + res.j.url + ')');
      var el = blkEl(at);
      if (el && el.scrollIntoView) el.scrollIntoView({ block: 'nearest' });
      setStatus('Image added — drag its handle to move it', 'ok');
    }).catch(function (e) {
      setStatus('Upload failed: ' + e.message, 'err');
    });
  });
}
var imgbtn = document.getElementById('imgbtn');
imgbtn.addEventListener('mousedown', function (e) { e.preventDefault(); });
imgbtn.addEventListener('click', function () {
  document.getElementById('imgfile').click();
});
document.getElementById('imgfile').addEventListener('change', function () {
  if (this.files.length) uploadFiles(this.files, active ? active.i + 1 : null);
  this.value = '';
});

/* ---------- page settings panel ---------- */
var panel = document.getElementById('ed-panel');
var scrim = document.getElementById('ed-scrim');
var setbtn = document.getElementById('setbtn');
function openPanel() {
  exitEdit();
  closeLinkPop(false);
  srcView.textContent = fullContent();
  syncIconField();
  panel.hidden = false;
  scrim.hidden = false;
  // Flush layout so the panel starts at translateX(100%) and the transition
  // actually runs. requestAnimationFrame would do, but it is throttled hard in
  // background/offscreen frames, and the panel would then never slide in.
  void panel.offsetWidth;
  panel.classList.add('is-open');
  scrim.classList.add('is-open');
  setbtn.setAttribute('aria-expanded', 'true');
  fm.focus();
}
function closePanel() {
  panel.classList.remove('is-open');
  scrim.classList.remove('is-open');
  setbtn.setAttribute('aria-expanded', 'false');
  setTimeout(function () {
    if (panel.classList.contains('is-open')) return;
    panel.hidden = true;
    scrim.hidden = true;
  }, 220);
  setbtn.focus();
}
setbtn.addEventListener('click', function () {
  if (panel.hidden) openPanel(); else closePanel();
});
document.getElementById('setclose').addEventListener('click', closePanel);
scrim.addEventListener('click', closePanel);
panel.addEventListener('keydown', function (e) {
  if (e.key === 'Escape') { e.preventDefault(); closePanel(); }
});
fm.addEventListener('input', function () {
  markDirty();
  if (ttl && doc && doc.activeElement !== ttl) ttl.textContent = titleOf();
  syncIconField();
});

/* ---------- info box icon ---------- */
var ficon = document.getElementById('ficon');
var ficonpv = document.getElementById('ficonpv');
function syncIconField() {
  // Don't fight the user while they are typing a path into the field.
  if (ficon === document.activeElement) return;
  ficon.value = fmGet('infoboxIcon');
  showIconPreview();
}
function showIconPreview() {
  var v = ficon.value.trim();
  if (!v) { ficonpv.hidden = true; ficonpv.removeAttribute('src'); return; }
  ficonpv.src = mapSrc(v);
  ficonpv.hidden = false;
}
ficon.addEventListener('input', function () {
  fmSet('infoboxIcon', ficon.value.trim());
  srcView.textContent = fullContent();
  showIconPreview();
  markDirty();
});
document.getElementById('ficonclr').addEventListener('click', function () {
  ficon.value = '';
  fmSet('infoboxIcon', '');
  srcView.textContent = fullContent();
  showIconPreview();
  markDirty();
});
var ficonfile = document.getElementById('ficonfile');
document.getElementById('ficonup').addEventListener('click', function () {
  ficonfile.click();
});
ficonfile.addEventListener('change', function () {
  var file = this.files[0];
  this.value = '';
  if (!file || !/^image\//.test(file.type)) return;
  setStatus('Uploading ' + file.name + '…');
  fetch('/admin/website/upload?name=' + encodeURIComponent(file.name), {
    method: 'POST', body: file, credentials: 'same-origin'
  }).then(function (r) {
    return r.json().then(function (j) { return { ok: r.ok, j: j }; });
  }).then(function (res) {
    if (!res.ok) throw new Error(res.j.message || 'upload failed');
    ficon.value = res.j.url;
    fmSet('infoboxIcon', res.j.url);
    srcView.textContent = fullContent();
    showIconPreview();
    markDirty();
    setStatus('Icon set — save to publish it', 'ok');
  }).catch(function (e) {
    setStatus('Upload failed: ' + e.message, 'err');
  });
});

/* ---------- save & publish ---------- */
function fullContent() {
  var f = fm.value.replace(/\s+$/, '');
  var body = blocks
    .map(function (b) { return (b || '').replace(/\s+$/, ''); })
    .filter(function (b) { return b.trim() !== ''; })
    .join('\n\n');
  if (body) body += '\n';
  return f ? '---\n' + f + '\n---\n\n' + body : body;
}
function save(publish) {
  if (saving) return;
  saving = true;
  var btn = document.getElementById(publish ? 'pubbtn' : 'savebtn');
  btn.disabled = true;
  setStatus('Saving…');
  var body = new URLSearchParams();
  body.set('content', fullContent());
  if (publish) body.set('publish', '1');
  fetch(location.pathname, {
    method: 'POST', body: body, credentials: 'same-origin', redirect: 'manual'
  }).then(function (r) {
    if (r.status >= 400) throw new Error('HTTP ' + r.status);
    dirty = false;
    if (publish) { setStatus('Building…'); pollBuild(); }
    else setStatus('Saved ✓', 'ok');
  }).catch(function (e) {
    setStatus('Save failed: ' + e.message, 'err');
  }).finally(function () { saving = false; btn.disabled = false; });
}
function pollBuild() {
  clearInterval(pollTimer);
  pollTimer = setInterval(function () {
    fetch('/admin/website/build/status', { credentials: 'same-origin' })
      .then(function (r) { return r.json(); })
      .then(function (s) {
        var st = (s.status && s.status.state) || '';
        if (s.pending || st === 'building') { setStatus('Building…'); return; }
        clearInterval(pollTimer);
        if (st === 'ok') setStatus('Published ✓ — live on the wiki', 'ok');
        else if (st === 'error') setStatus('Build failed — check /admin/website log', 'err');
      }).catch(function () {});
  }, 2000);
}
document.getElementById('savebtn').addEventListener('click', function () { save(false); });
document.getElementById('pubbtn').addEventListener('click', function () { save(true); });
document.addEventListener('keydown', function (e) {
  if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 's') {
    e.preventDefault();
    save(false);
  } else if (e.key === 'Escape' && !linkpop.hidden) {
    closeLinkPop(true);
  }
});
window.addEventListener('beforeunload', function (e) {
  if (dirty) { e.preventDefault(); e.returnValue = ''; }
});
window.addEventListener('resize', function () { if (active) autosize(active.ta); });

/* ---------- boot ---------- */
var parts = splitFM(window.__initial.content);
fm.value = parts.fm;
blocks = blocksOf(parts.body);
if (!parts.fm && window.__initial.isNew) fm.value = 'title: New page\ndescription: ';
syncIconField();
syncToolbar();
})();
''';

  Future<Response> _adminDashboard(Request request) async {
    final googleModels = await _googleModelIdsForSuggestions();
    // Each benchmark-only key's list is fetched at once, not one after
    // another: each is cached, but a cold dashboard would otherwise wait on
    // every provider in turn.
    final listed = await Future.wait([
      for (final u in kBenchmarkListedUpstreams)
        benchmarkUpstreamModels(config, u, offer: freeModels.offerFor(u)),
    ]);
    final upstreamModels = {
      for (var i = 0; i < kBenchmarkListedUpstreams.length; i++)
        kBenchmarkListedUpstreams[i]: listed[i],
    };
    final azureModels = await azureFoundryModels(config);
    final stats = _adminStatsJson();
    final serverStorage = await _measureLumaStorage();
    // Accounts waiting for approval float to the top: with the default
    // manual approval mode, working through them is the operator's routine
    // job here, and they'd otherwise be scattered through the list.
    final users = store.usersById.values.toList()
      ..sort((a, b) {
        if (a.isPending != b.isPending) return a.isPending ? -1 : 1;
        return b.createdAtMs.compareTo(a.createdAtMs);
      });

    String fmtBytes(int bytes) {
      const units = ['B', 'KB', 'MB', 'GB', 'TB'];
      var value = bytes.toDouble();
      var unit = 0;
      while (value >= 1024 && unit < units.length - 1) {
        value /= 1024;
        unit++;
      }
      return '${value.toStringAsFixed(value >= 10 || unit == 0 ? 0 : 1)} ${units[unit]}';
    }

    String fmtDate(int? ms) {
      if (ms == null) return '—';
      final d = DateTime.fromMillisecondsSinceEpoch(ms).toUtc();
      String two(int n) => n.toString().padLeft(2, '0');
      return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)} UTC';
    }

    const planLabels = {
      'core': 'Core (Free)',
      'orbit': 'Orbit (\$4/mo)',
      'nova': 'Nova (\$8/mo)',
    };

    String fmtCount(int n) => n
        .toString()
        .replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

    // Requests and tokens on the operator's AI keys, with the model that
    // used the most; the full breakdown lives on the Usage & stats tab.
    String aiCell(StoredUser u) {
      final models = (aiUsage.callSummary(u.id, recent: 0)['models'] as List)
          .cast<Map<String, dynamic>>();
      if (models.isEmpty) return '<span class="muted">—</span>';
      var calls = 0, tokens = 0;
      for (final m in models) {
        calls += m['calls'] as int;
        tokens += m['totalTokens'] as int;
      }
      return '${fmtCount(tokens)} tokens'
          '<div class="muted" style="font-size:12px">${fmtCount(calls)} requests'
          ' · mostly ${_htmlEscape(models.first['model'] as String)}</div>';
    }

    final rows = users.map((u) {
      final used = store.usedBytes(u.id);
      final pct =
          u.quotaBytes > 0 ? (used / u.quotaBytes * 100).clamp(0, 100) : 0.0;
      final statusClass = u.status == 'active' ? 'ok' : 'warn';
      final safeEmail = _htmlEscape(u.email);
      final jsEmail = _jsAttrString(u.email);
      final bannedIps = store.bannedIpsFor(u);

      /// One row of the Actions menu: a single-button form, so every action
      /// stays an ordinary POST that works without JavaScript.
      ///
      /// With [askReason] the confirm is followed by a prompt whose answer
      /// rides along as `reason` — used for the actions whose reason the user
      /// is shown, so a lockout is never silent.
      String item(String action, String label,
              {String? confirm, bool danger = false, bool askReason = false}) =>
          '<form method="post" action="$action" class="menu-form"'
          '${confirm == null ? '' : askReason ? ' onsubmit="return lumaAskReason(this, \'$confirm\')"' : ' onsubmit="return confirm(\'$confirm\')"'}>'
          '<input type="hidden" name="email" value="$safeEmail">'
          '${askReason ? '<input type="hidden" name="reason" value="">' : ''}'
          '<button type="submit" role="menuitem" '
          'class="menu-item${danger ? ' menu-item--danger' : ''}">$label</button>'
          '</form>';

      final items = <String>[
        if (u.isPending)
          item('/admin/verify', 'Approve account',
              confirm: 'Approve $jsEmail? They can sign in straight after.')
        else
          item('/admin/revoke', 'Revoke approval',
              confirm: 'Revoke $jsEmail? All their devices are signed out '
                  'immediately and blocked until you approve them again.',
              danger: true),
        if (u.passwordResetRequired)
          item('/admin/password-reset/cancel', 'Cancel password reset',
              confirm: 'Cancel the pending password reset for $jsEmail? '
                  'Their old password starts working again.')
        else
          item('/admin/password-reset', 'Reset password',
              confirm: 'Reset the password for $jsEmail?\\n\\nTheir current '
                  'password stops working right away. luma will ask them to '
                  'choose a new one the next time they open it on a device '
                  'that is still signed in — that device is also the only '
                  'thing that can re-encrypt their synced data, so do not '
                  'sign them out first.'),
        '<div class="menu-sep"></div>',
        if (u.accessRevoked)
          item('/admin/access/restore', 'Restore access',
              confirm: 'Give $jsEmail their access back? They can sign in '
                  'again with the password they already had.')
        else
          item('/admin/access/revoke', 'Revoke access',
              confirm: 'Revoke access for $jsEmail?\\n\\nThey are signed '
                  'out everywhere and cannot sign in again until you restore '
                  'it here — approving them will not lift it. Their data is '
                  'left untouched.',
              danger: true,
              askReason: true),
        if (bannedIps.isEmpty)
          item('/admin/ip-ban', 'Ban their IP address',
              confirm: 'Block every address $jsEmail has connected from '
                  '(${u.recentIps.length})?\\n\\nNothing from those addresses '
                  'reaches luma — including anyone else behind them. The '
                  'account itself is left alone; use Revoke for that.',
              danger: true)
        else
          item('/admin/ip-unban', 'Lift IP ban (${bannedIps.length})',
              confirm: 'Unblock the ${bannedIps.length} address'
                  '${bannedIps.length == 1 ? '' : 'es'} banned for $jsEmail?'),
        '<div class="menu-sep"></div>',
        ..._teamBoardMenuItems(u, jsEmail, item),
        '<div class="menu-sep"></div>',
        item('/admin/ai-limits/reset', 'Reset AI limits',
            confirm: 'Reset the AI limits for $jsEmail?\\n\\nTheir 5-hour '
                'and weekly Luma AI usage, web searches, support messages '
                'and AI Detector checks go back to zero. Purchased credits '
                'are kept.'),
        _luminaMenuItem(u),
        if (classroomCountries.countryOf(u.id) case final country?) ...[
          item('/admin/classroom/country/reset',
              'Reset classroom country (${_htmlEscape(country)})',
              confirm: 'Let $jsEmail pick their classroom country again?'),
          '<div class="menu-sep"></div>',
        ],
        item('/admin/account/delete', 'Delete account',
            confirm: 'Permanently delete $jsEmail?\\n\\nThe account, its '
                'sessions and every synced snapshot are erased from the '
                'server. This cannot be undone.',
            danger: true),
      ];

      final action = '<div class="menu">'
          '<button type="button" class="btn btn-ghost btn-sm menu-btn" '
          'aria-haspopup="true" aria-expanded="false" '
          'aria-label="Actions for ${u.email.replaceAll('"', '')}">'
          'Actions<span class="menu-caret" aria-hidden="true">&#9662;</span>'
          '</button>'
          '<div class="menu-pop" role="menu" hidden>${items.join()}</div>'
          '</div>';

      // Anything the operator has done to this account outranks the plain
      // approval status in the pill, most severe first — a revoked account is
      // locked out whatever its `status` says.
      final statusBadge = u.accessRevoked
          ? '<span class="badge err">access revoked</span>'
          : u.passwordResetRequired
              ? '<span class="badge warn">reset pending</span>'
              : bannedIps.isNotEmpty
                  ? '<span class="badge err">ip banned</span>'
                  : u.awaitingApproval
                      ? '<span class="badge warn">verified · awaiting approval</span>'
                      : '<span class="badge $statusClass">${_htmlEscape(u.status)}</span>';
      // Approving an account vouches for the person, not the address:
      // until it is verified, invites and provider sign-ins won't trust it.
      final emailBadge = u.emailVerifiedAtMs == null
          ? ' <span class="badge" title="Nobody has proven they own this '
              'address">email unverified</span>'
          : '';
      return '<tr>'
          '<td data-label="Email">$safeEmail${_teamBoardBadge(u)}</td>'
          '<td data-label="Status">$statusBadge$emailBadge</td>'
          '<td data-label="Plan">${_htmlEscape(planLabels[u.planId] ?? u.planId)}</td>'
          '<td data-label="Storage">'
          '<div class="meter"><div style="width:${pct.toStringAsFixed(0)}%"></div></div>'
          '<span class="muted" style="font-size:12px">${fmtBytes(used)} / ${fmtBytes(u.quotaBytes)} (${pct.toStringAsFixed(0)}%)</span>'
          '</td>'
          '<td data-label="AI usage">${aiCell(u)}</td>'
          '<td data-label="Created">${fmtDate(u.createdAtMs)}</td>'
          '<td data-label="Last login">${fmtDate(u.lastLoginAtMs)}</td>'
          '<td data-label="Actions" class="actions-cell">$action</td>'
          '</tr>';
    }).join();

    final subscriptionRows =
        users.where((u) => u.planId != kDefaultPlanId).map((u) {
      final label = planLabels[u.planId] ?? u.planId;
      return '<tr>'
          '<td>${_htmlEscape(u.email)}</td>'
          '<td>${_htmlEscape(label)}</td>'
          '<td><form method="post" action="/admin/plan" '
          'style="margin:0" onsubmit="return confirm(\'Remove '
          '${_jsAttrString(u.email)}\\\'s ${_jsAttrString(label)} plan? They '
          'revert to Core.\')">'
          '<input type="hidden" name="email" value="${_htmlEscape(u.email)}">'
          '<input type="hidden" name="planId" value="$kDefaultPlanId">'
          '<button type="submit" class="btn btn-danger btn-sm">Remove</button>'
          '</form></td>'
          '</tr>';
    }).join();

    final planOptions = kPlanQuotaBytes.keys.map((id) {
      final selected = id == 'orbit' ? ' selected' : '';
      return '<option value="$id"$selected>${_htmlEscape(planLabels[id] ?? id)}</option>';
    }).join();

    final creditPackOptions = kAiCreditPacks.map((p) {
      final tokens = p.tokens % 1000000 == 0
          ? '${p.tokens ~/ 1000000}M'
          : '${p.tokens / 1000000}M';
      final price = (p.priceCents / 100)
          .toStringAsFixed(p.priceCents % 100 == 0 ? 0 : 2);
      return '<option value="${p.id}">$tokens tokens · \$$price</option>';
    }).join();

    final activityCutoff = DateTime.now().millisecondsSinceEpoch -
        const Duration(hours: 24).inMilliseconds;
    final recentActivity = store.activity
        .where((a) => a.createdAtMs >= activityCutoff)
        .toList()
      ..sort((a, b) => b.createdAtMs.compareTo(a.createdAtMs));

    const activityLabels = {
      'account_registered': 'Registered',
      'account_verified': 'Verified',
      'login': 'Login',
      'account_deleted': 'Account deleted',
      'admin_account_deleted': 'Deleted by admin',
      'admin_verified': 'Admin verified',
      'admin_revoked': 'Admin revoked',
      'plan_granted': 'Plan granted',
      'credits_granted': 'AI credits granted',
      'lumina_given': 'Lumina given',
      'ai_limits_reset': 'AI limits reset',
      'classroom_country_reset': 'Classroom country reset',
      'team_board_access': 'Team Clipboard access',
      'school_test_run': 'School test',
      'ai_routes_changed': 'Assistant models',
      'admin_password_reset': 'Password reset',
      'admin_password_reset_cancelled': 'Password reset cancelled',
      'password_reset_done': 'New password set',
      'deletion_requested': 'Deletion requested',
      'deletion_cancelled': 'Deletion withdrawn',
      'deletion_accepted': 'Deletion accepted',
      'deletion_declined': 'Deletion declined',
      'ip_banned': 'IP banned',
      'ip_unbanned': 'IP unbanned',
      'access_revoked': 'Access revoked',
      'access_restored': 'Access restored',
    };

    final activityRows = recentActivity.map((a) {
      return '<tr>'
          '<td>${fmtDate(a.createdAtMs)}</td>'
          '<td>${_htmlEscape(activityLabels[a.type] ?? a.type)}</td>'
          '<td>${_htmlEscape(a.message)}</td>'
          '</tr>';
    }).join();

    // ---- Blocked addresses -------------------------------------------------
    // Only rendered when there is something to show: an empty ban list is not
    // a fact the operator needs a card for.
    final bans = store.bansByIp.values.toList()
      ..sort((a, b) => b.createdAtMs.compareTo(a.createdAtMs));
    final banRows = bans.map((b) {
      final safeIp = _htmlEscape(b.ip);
      return '<tr>'
          '<td class="nowrap"><code>$safeIp</code></td>'
          '<td>${b.email == null ? '<span class="muted">—</span>' : _htmlEscape(b.email!)}</td>'
          '<td class="nowrap">${fmtDate(b.createdAtMs)}</td>'
          '<td class="actions-cell">'
          '<form method="post" action="/admin/ip-unban" style="margin:0" '
          'onsubmit="return confirm(\'Unblock ${_jsAttrString(b.ip)}?\')">'
          '<input type="hidden" name="ip" value="$safeIp">'
          '<button type="submit" class="btn btn-ghost btn-sm">Unban</button>'
          '</form></td>'
          '</tr>';
    }).join();

    final bansCard = bans.isEmpty
        ? ''
        : '<div class="card table-card">'
            '<h2>Blocked addresses</h2>'
            '<table><thead><tr><th>Address</th><th>Banned for</th>'
            '<th>Since</th><th></th></tr></thead>'
            '<tbody>$banRows</tbody></table>'
            '<div class="muted" style="padding:10px 12px 4px;font-size:11px;'
            'color:#6f688a">Blocked everywhere except this dashboard, so a '
            'ban on your own address can always be lifted here.</div>'
            '</div>';

    // ---- Inbox: data-deletion requests ------------------------------------
    final deletionRequests = store.deletionRequestsById.values.toList()
      ..sort((a, b) => b.createdAtMs.compareTo(a.createdAtMs));
    final pendingDeletions =
        deletionRequests.where((r) => r.isPending).toList();
    final decidedDeletions =
        deletionRequests.where((r) => !r.isPending).toList();

    /// One pending request as a card: who asked, when, why, and the two
    /// buttons — with the reason and an optional note in plain sight so the
    /// operator never has to decide blind.
    String deletionCard(DeletionRequest r) {
      final safeEmail = _htmlEscape(r.email);
      return '<div class="inbox-item">'
          '<div class="inbox-head">'
          '<span class="inbox-from">$safeEmail</span>'
          '<span class="badge warn">awaiting decision</span>'
          '<span class="muted inbox-when">${fmtDate(r.createdAtMs)}</span>'
          '</div>'
          '<div class="inbox-reason">${_htmlEscape(r.reason)}</div>'
          '<form method="post" action="/admin/deletion-requests/decide" '
          'class="inbox-actions">'
          '<input type="hidden" name="id" value="${_htmlEscape(r.id)}">'
          '<input type="text" name="note" maxlength="500" '
          'placeholder="Note back to the user (optional)">'
          '<button type="submit" name="decision" value="accept" '
          'class="btn btn-danger btn-sm" '
          'onclick="return confirm(\'Accept ${_jsAttrString(r.email)}\\\'s '
          'request?\\n\\nThis '
          'permanently deletes their account and every synced snapshot the '
          'server holds. It cannot be undone.\')">Accept &amp; delete</button>'
          '<button type="submit" name="decision" value="decline" '
          'class="btn btn-ghost btn-sm">Decline</button>'
          '</form>'
          '</div>';
    }

    final deletionCards = pendingDeletions.map(deletionCard).join();

    // ---- Inbox: benchmark arena reports ------------------------------------
    const reportReasonLabels = {
      'broken': 'Broken / won\'t load',
      'blank': 'Blank or unfinished',
      'offensive': 'Offensive content',
      'off_prompt': 'Doesn\'t match the test',
      'other': 'Other',
    };
    final pendingReports = benchmarkReports.pending;
    final decidedReports =
        benchmarkReports.all.where((r) => !r.isPending).take(50).toList();

    String reportSceneLink(String contestant) =>
        AiBenchmarkStore.idPattern.hasMatch(contestant) &&
                !contestant.startsWith('cathedral_')
            ? '<a class="btn btn-ghost btn-sm" target="_blank" rel="noopener" '
                'href="/admin/benchmark-reports/scene/${Uri.encodeComponent(contestant)}">'
                'Open scene</a>'
            : '<span class="muted" style="font-size:12px">'
                '${contestant.startsWith('bundled:') ? 'Bundled with the app' : 'No server copy'}'
                '</span>';

    String reportCard(BenchmarkReport r) {
      final model = r.model.isEmpty ? r.contestant : r.model;
      final others = benchmarkReports.openReportsOn(r) - 1;
      final votes = benchmarkVotes.votesFor(r.kind, r.contestant);
      return '<div class="inbox-item" data-report-kind="${_htmlEscape(r.kind)}" '
          'data-report-contestant="${_htmlEscape(r.contestant)}">'
          '<div class="inbox-head">'
          '<span class="inbox-from">${_htmlEscape(model)}</span>'
          '<span class="badge warn">${_htmlEscape(reportReasonLabels[r.reason] ?? r.reason)}</span>'
          '${others > 0 ? '<span class="badge err">+$others more report${others == 1 ? '' : 's'}</span>' : ''}'
          '<span class="muted inbox-when">${fmtDate(r.createdAtMs)}</span>'
          '</div>'
          '<div class="muted" style="font-size:12px;margin:2px 0 6px">'
          '${_htmlEscape(r.kind)} test · <code>${_htmlEscape(r.contestant)}</code>'
          ' · $votes vote${votes == 1 ? '' : 's'} · reported by ${_htmlEscape(r.email)}'
          '</div>'
          '${r.note.isEmpty ? '' : '<div class="inbox-reason">${_htmlEscape(r.note)}</div>'}'
          '<form method="post" action="/admin/benchmark-reports/decide" '
          'class="inbox-actions" data-instant-report>'
          '<input type="hidden" name="id" value="${_htmlEscape(r.id)}">'
          '${reportSceneLink(r.contestant)}'
          '<input type="text" name="note" maxlength="500" '
          'placeholder="Note for the record (optional)">'
          '<button type="submit" name="decision" value="dismiss" '
          'class="btn btn-ghost btn-sm">Dismiss</button>'
          '<button type="submit" name="decision" value="hide" '
          'class="btn btn-primary btn-sm">Hide from arena</button>'
          '<button type="submit" name="decision" value="hide_clear" '
          'class="btn btn-danger btn-sm" '
          'onclick="return confirm(\'Hide ${_jsAttrString(model)} and clear its '
          '$votes vote${votes == 1 ? '' : 's'}?\\n\\nThe scene leaves every '
          'arena and the votes it was in are deleted for good.\')">'
          'Hide &amp; clear votes</button>'
          '</form>'
          '</div>';
    }

    final reportCards = pendingReports.map(reportCard).join();
    final dismissAllReports = pendingReports.isEmpty
        ? ''
        : '<form method="post" action="/admin/benchmark-reports/dismiss-all" '
            'id="benchmark-reports-dismiss-all" data-instant-report '
            'style="margin:0 0 10px;text-align:right">'
            '<input type="hidden" name="upTo" '
            'value="${pendingReports.first.createdAtMs}">'
            '<button type="submit" class="btn btn-ghost btn-sm" '
            'onclick="return confirm(\'Dismiss every report in this list? '
            'The scenes stay in the arena.\')">Dismiss all</button>'
            '</form>';
    final hiddenReportRows = [
      for (final e in benchmarkReports.hidden.entries)
        for (final id in e.value.toList()..sort())
          '<tr><td>${_htmlEscape(e.key)}</td>'
              '<td><code>${_htmlEscape(id)}</code></td>'
              '<td>${reportSceneLink(id)}</td>'
              '<td><form method="post" action="/admin/benchmark-reports/unhide" style="margin:0" data-instant-report>'
              '<input type="hidden" name="kind" value="${_htmlEscape(e.key)}">'
              '<input type="hidden" name="contestant" value="${_htmlEscape(id)}">'
              '<button type="submit" class="btn btn-ghost btn-sm">Unhide</button>'
              '</form></td></tr>',
    ].join();
    final decidedReportRows = decidedReports.map((r) {
      final badge = r.status == BenchmarkReport.statusHidden
          ? '<span class="badge err">hidden</span>'
          : '<span class="badge ok">dismissed</span>';
      return '<tr>'
          '<td>${fmtDate(r.decidedAtMs ?? r.createdAtMs)}</td>'
          '<td>${_htmlEscape(r.model.isEmpty ? r.contestant : r.model)}'
          '<div class="muted" style="font-size:11px">${_htmlEscape(r.kind)} · ${_htmlEscape(r.contestant)}</div></td>'
          '<td>$badge</td>'
          '<td>${_htmlEscape(reportReasonLabels[r.reason] ?? r.reason)}'
          '${r.note.isEmpty ? '' : '<div class="muted" style="font-size:11px">${_htmlEscape(r.note)}</div>'}</td>'
          '<td>${_htmlEscape(r.email)}</td>'
          '<td>${r.adminNote == null ? '<span class="muted">—</span>' : _htmlEscape(r.adminNote!)}</td>'
          '</tr>';
    }).join();
    final inboxCount = pendingDeletions.length + pendingReports.length;

    final decidedDeletionRows = decidedDeletions.map((r) {
      final badge = r.status == DeletionRequest.statusAccepted
          ? '<span class="badge err">deleted</span>'
          : '<span class="badge ok">declined</span>';
      return '<tr>'
          '<td>${fmtDate(r.decidedAtMs ?? r.createdAtMs)}</td>'
          '<td>${_htmlEscape(r.email)}</td>'
          '<td>$badge</td>'
          '<td>${_htmlEscape(r.reason)}</td>'
          '<td>${r.adminNote == null ? '<span class="muted">—</span>' : _htmlEscape(r.adminNote!)}</td>'
          '</tr>';
    }).join();

    // ---- Messages: operator -> in-app inbox ---------------------------------
    final sentMessages = store.adminMessagesById.values.toList()
      ..sort((a, b) => b.createdAtMs.compareTo(a.createdAtMs));
    final messageRecipients = store.usersById.values.toList()
      ..sort((a, b) => a.email.compareTo(b.email));
    final recipientOptions = messageRecipients.map((u) {
      final safe = _htmlEscape(u.email);
      return '<label class="msg-user" data-email="${_htmlEscape(u.email.toLowerCase())}">'
          '<input type="checkbox" name="email" value="$safe">'
          '<span>$safe</span></label>';
    }).join();
    final sentMessageRows = sentMessages.map((m) {
      final to = m.audience == AdminMessage.audienceAll
          ? 'All users'
          : '${m.recipientUserIds.length} selected';
      final reach = m.audience == AdminMessage.audienceAll
          ? messageRecipients.where((u) => m.isFor(u)).length
          : m.recipientUserIds.length;
      return '<tr>'
          '<td>${fmtDate(m.createdAtMs)}</td>'
          '<td>${_htmlEscape(m.title)}'
          '<div class="muted" style="white-space:pre-wrap;max-width:60ch">'
          '${_htmlEscape(m.body)}</div></td>'
          '<td>$to</td>'
          '<td>${m.readByUserIds.length} / $reach</td>'
          '<td><form method="post" action="/admin/messages/delete" style="margin:0">'
          '<input type="hidden" name="id" value="${_htmlEscape(m.id)}">'
          '<button type="submit" class="btn btn-ghost btn-sm" '
          'onclick="return confirm(\'Delete this message? It disappears from every inbox.\')">'
          'Delete</button></form></td>'
          '</tr>';
    }).join();
    final messagesPanel = '<div class="tab-panel" id="panel-messages">'
        '<div class="card msg-compose">'
        '<h2>Send a message</h2>'
        '<p class="msg-help">Shows up in the app\'s inbox (top-right) '
        'for the people you pick, with an unread badge.</p>'
        '<form method="post" action="/admin/messages/send" id="msgForm" '
        'class="msg-form">'
        '<div class="msg-field">'
        '<div class="msg-field-head"><label for="msgTitle">Title</label>'
        '<span id="msgTitleHint" class="msg-limit">Up to 120 characters</span></div>'
        '<input class="msg-input" type="text" id="msgTitle" name="title" '
        'maxlength="120" required aria-describedby="msgTitleHint" '
        'placeholder="Give your message a clear title"></div>'
        '<div class="msg-field">'
        '<div class="msg-field-head"><label for="msgBody">Message</label>'
        '<span id="msgBodyHint" class="msg-limit">Up to 4,000 characters</span></div>'
        '<textarea class="msg-input msg-body" id="msgBody" name="body" '
        'maxlength="4000" rows="7" required aria-describedby="msgBodyHint" '
        'placeholder="Write the message your users will receive"></textarea></div>'
        '<fieldset class="msg-audience"><legend>Recipients</legend>'
        '<div class="msg-options">'
        '<label class="msg-option"><input type="radio" name="audience" '
        'value="all" checked><span>All users</span></label>'
        '<label class="msg-option"><input type="radio" name="audience" '
        'value="selected"><span>Selected users</span></label>'
        '</div></fieldset>'
        '<div id="msgPicker" class="msg-picker" style="display:none">'
        '<label class="msg-picker-label" for="msgSearch">Choose recipients</label>'
        '<input class="msg-input msg-search" type="text" id="msgSearch" '
        'placeholder="Filter by email">'
        '<div class="msg-users">'
        '${recipientOptions.isEmpty ? '<span class="muted">No accounts yet.</span>' : recipientOptions}'
        '</div></div>'
        '${_promoComposeHtml()}'
        '<div class="msg-footer"><button type="submit" id="msgSend" '
        'class="btn btn-primary msg-send">Send message</button></div>'
        '</form>'
        '</div>'
        '<div class="card table-card"><h2>Sent</h2>'
        '<table><thead><tr><th>Sent</th><th>Message</th><th>To</th>'
        '<th>Read</th><th></th></tr></thead>'
        '<tbody>${sentMessageRows.isEmpty ? '<tr><td colspan="5" class="muted">Nothing sent yet.</td></tr>' : sentMessageRows}</tbody></table>'
        '</div>'
        '${_promoTableHtml(fmtDate)}'
        '<script>(function(){'
        'var f=document.getElementById("msgForm");'
        'var p=document.getElementById("msgPicker");'
        'var s=document.getElementById("msgSearch");'
        'var pt=document.getElementById("promoToggle");'
        'var pf=document.getElementById("promoFields");'
        'var sb=document.getElementById("msgSend");'
        'function sync(){var sel=f.audience.value==="selected";'
        'p.style.display=sel?"block":"none";'
        'pf.style.display=pt.checked?"block":"none";'
        'sb.textContent=pt.checked?"Send message and model":"Send message";}'
        'f.addEventListener("change",sync);sync();'
        'f.addEventListener("submit",function(e){if(!pt.checked)return;'
        'if(!f.promoModel.value.trim()){e.preventDefault();e.stopImmediatePropagation();'
        'alert("Enter the model ID for the limited model.");f.promoModel.focus();return;}'
        'if(!f.querySelector("input[name=promoPlan]:checked")){e.preventDefault();'
        'e.stopImmediatePropagation();alert("Pick at least one plan for the limited model.");}});'
        's.addEventListener("input",function(){var q=s.value.trim().toLowerCase();'
        'p.querySelectorAll(".msg-user").forEach(function(l){'
        'l.style.display=l.dataset.email.indexOf(q)>=0?"":"none";});});'
        'f.addEventListener("submit",function(e){'
        'if(f.audience.value==="selected"&&'
        '!f.querySelector("input[name=email]:checked")){'
        'e.preventDefault();alert("Pick at least one recipient.");return;}'
        'if(f.audience.value==="all"&&'
        '!confirm("Send this to every user?")){e.preventDefault();}});'
        '})();</script>'
        '</div>';

    final pluginStats = store.pluginDownloadsById.values.toList()
      ..sort((a, b) => b.count.compareTo(a.count));
    final pluginDownloadsTotal =
        pluginStats.fold<int>(0, (sum, p) => sum + p.count);
    final pluginRows = pluginStats.map((p) {
      return '<tr>'
          '<td>${_htmlEscape(p.name)}</td>'
          '<td>${_htmlEscape(p.pluginId)}</td>'
          '<td>${p.count}</td>'
          '<td>${fmtDate(p.lastDownloadedAtMs)}</td>'
          '</tr>';
    }).join();

    final body = '<!doctype html><html><head><meta charset="utf-8">'
        '<meta name="viewport" content="width=device-width, initial-scale=1">'
        '$_adminFavicon'
        '<title>luma admin</title>'
        '<style>$_adminCss$_bannersCss$_bmCss$_adminPolishCss$_bgCss$_jdCss$_alCss$_benchmarkEditCss${PowerConsole.css}${AdminProjects.css}${AdminFishLibrary.css}${AdminDatabases.css}${AdminAiLab.css}</style>'
        '</head><body class="no-js"><div class="wrap admin-wrap">'
        '<header class="top">${AdminProjects.switcherHtml}'
        '<div style="margin-left:auto;display:flex;gap:8px;align-items:center;flex-wrap:wrap;justify-content:flex-end">'
        '${PowerConsole.headerButtonsHtml}'
        '<form method="post" action="/admin/logout" style="margin:0">'
        '<button type="submit" class="btn btn-ghost btn-sm">Sign out</button>'
        '</form>'
        '<form method="post" action="/admin/logout-all" style="margin:0">'
        '<button type="submit" class="btn btn-ghost btn-sm">Sign out all admin sessions</button>'
        '</form>'
        '</div></header>'
        '${PowerConsole.dialogHtml}'
        '<div class="project" id="project-luma">'
        '<div class="stats">'
        '<div class="stat"><div class="n">${stats['totalAccounts']}</div><div class="l">Total accounts</div></div>'
        '<div class="stat"><div class="n">${stats['activeAccounts']}</div><div class="l">Active</div></div>'
        '<div class="stat"><div class="n">${stats['pendingAccounts']}</div><div class="l">Pending</div></div>'
        '<div class="stat"><div class="n">${fmtBytes(stats['usedBytesTotal'] as int)}</div><div class="l">Storage used</div></div>'
        '<div class="stat"><div class="n" id="serverStorageValue">${serverStorage.capacityText}</div><div class="l">Luma server storage</div></div>'
        '<div class="stat"><div class="n">${recentActivity.length}</div><div class="l">Activity (24h)</div></div>'
        '</div>'
        '<div class="tabs">'
        '<button class="tab-btn" data-tab="users">Users</button>'
        '<button class="tab-btn" data-tab="usage">Usage &amp; stats</button>'
        '<button class="tab-btn" data-tab="inbox">Inbox'
        '${inboxCount == 0 ? '' : '<span class="tab-count">$inboxCount</span>'}'
        '</button>'
        '<button class="tab-btn" data-tab="messages">Messages</button>'
        '<button class="tab-btn" data-tab="products">Products</button>'
        '<button class="tab-btn" data-tab="activity">Activity</button>'
        '<button class="tab-btn" data-tab="plugins">Plugins</button>'
        '<button class="tab-btn" data-tab="metrics">Metrics</button>'
        '<button class="tab-btn" data-tab="assistant">Assistant</button>'
        '<button class="tab-btn" data-tab="ailab">AI Lab</button>'
        '<button class="tab-btn" data-tab="databases">Databases</button>'
        '<button class="tab-btn" data-tab="tests">Tests</button>'
        '<button class="tab-btn" data-tab="control">Maintenance</button>'
        '</div>'
        '${_adminAssistantPanel(googleModels, upstreamModels: upstreamModels, azureModels: azureModels)}'
        '${AdminAiLab.html}'
        '${AdminDatabases.html}'
        '<div class="tab-panel" id="panel-users">'
        '<div class="card table-card users-table-card">'
        '<table class="users-table"><thead><tr><th>Email</th><th>Status</th><th>Plan</th>'
        '<th>Storage</th><th>AI usage</th><th>Created</th><th>Last login</th><th>Actions</th></tr></thead>'
        '<tbody>$rows</tbody></table>'
        '</div>'
        '$bansCard'
        '</div>'
        '$_adminUsagePanel'
        '<div class="tab-panel" id="panel-inbox">'
        '<div class="card">'
        '<h2>Data-deletion requests</h2>'
        '<div class="maint-desc">Filed by users from Account → Sync &amp; '
        'account in the app. Accepting one permanently deletes that account '
        'and every synced snapshot the server holds; declining leaves the '
        'account untouched and shows the user your note.</div>'
        '${deletionCards.isEmpty ? '<div class="empty">Nothing waiting. New requests show up here.</div>' : '<div class="inbox-list">$deletionCards</div>'}'
        '</div>'
        '<div class="card table-card">'
        '<h2>Decided</h2>'
        '<table><thead><tr><th>Decided</th><th>Account</th><th>Outcome</th>'
        '<th>Their reason</th><th>Your note</th></tr></thead>'
        '<tbody>${decidedDeletionRows.isEmpty ? '<tr><td colspan="5" class="muted">No decisions yet.</td></tr>' : decidedDeletionRows}</tbody></table>'
        '</div>'
        '<div class="card" id="benchmark-reports" tabindex="-1" '
        'role="region" aria-labelledby="benchmark-reports-title">'
        '<h2 id="benchmark-reports-title">Benchmark reports</h2>'
        '<div class="maint-desc">Filed using Report on a scene in the app\'s '
        'arena, or by the AI judge when a scene doesn\'t work. Hiding a scene takes it out of every account\'s '
        'arena and stops its votes counting; clearing also deletes those '
        'votes. Dismissing leaves the scene in play.</div>'
        '$dismissAllReports'
        '${reportCards.isEmpty ? '<div class="empty">No reports waiting. New ones show up here.</div>' : '<div class="inbox-list">$reportCards</div>'}'
        '</div>'
        '<div class="card table-card" id="benchmark-hidden">'
        '<h2>Hidden from the arena</h2>'
        '<table><thead><tr><th>Test</th><th>Scene</th><th></th><th></th></tr></thead>'
        '<tbody>${hiddenReportRows.isEmpty ? '<tr><td colspan="4" class="muted">Nothing hidden.</td></tr>' : hiddenReportRows}</tbody></table>'
        '</div>'
        '<div class="card table-card" id="benchmark-decided">'
        '<h2>Decided reports</h2>'
        '<table><thead><tr><th>Decided</th><th>Scene</th><th>Outcome</th>'
        '<th>Reason</th><th>Reporter</th><th>Your note</th></tr></thead>'
        '<tbody>${decidedReportRows.isEmpty ? '<tr><td colspan="6" class="muted">No decisions yet.</td></tr>' : decidedReportRows}</tbody></table>'
        '</div>'
        '</div>'
        '$messagesPanel'
        '<div class="tab-panel" id="panel-products">'
        '<div class="card">'
        '<h2>Grant a plan</h2>'
        '<form class="product-form" method="post" action="/admin/plan">'
        '<select name="planId">$planOptions</select>'
        '<input type="email" name="email" placeholder="user@example.com" required>'
        '<button type="submit" class="btn btn-primary">Grant</button>'
        '</form>'
        '</div>'
        '<div class="card">'
        '<h2>Grant AI credits</h2>'
        '<p class="muted">Record a paid credit pack. Credits are only used '
        'once an account\'s plan budget runs out.</p>'
        '<form class="product-form" method="post" action="/admin/credits">'
        '<select name="packId">$creditPackOptions</select>'
        '<input type="email" name="email" placeholder="user@example.com" required>'
        '<button type="submit" class="btn btn-primary">Grant</button>'
        '</form>'
        '</div>'
        '${_luminaProductCards(users)}'
        '<div class="card table-card">'
        '<h2>Active subscriptions</h2>'
        '<table><thead><tr><th>Email</th><th>Plan</th><th></th></tr></thead>'
        '<tbody>${subscriptionRows.isEmpty ? '<tr><td colspan="3" class="muted">No paid subscriptions yet.</td></tr>' : subscriptionRows}</tbody></table>'
        '</div>'
        '</div>'
        '<div class="tab-panel" id="panel-activity">'
        '<div class="card table-card">'
        '<h2>Last 24 hours</h2>'
        '<table><thead><tr><th>Time</th><th>Type</th><th>Detail</th></tr></thead>'
        '<tbody>${activityRows.isEmpty ? '<tr><td colspan="3" class="muted">No activity in the last 24 hours.</td></tr>' : activityRows}</tbody></table>'
        '</div>'
        '</div>'
        '<div class="tab-panel" id="panel-plugins">'
        '<div class="stats" style="margin-bottom:20px">'
        '<div class="stat"><div class="n">$pluginDownloadsTotal</div><div class="l">Total downloads</div></div>'
        '<div class="stat"><div class="n">${pluginStats.length}</div><div class="l">Plugins tracked</div></div>'
        '</div>'
        '<div class="card table-card">'
        '<table><thead><tr><th>Plugin</th><th>ID</th><th>Downloads</th><th>Last downloaded</th></tr></thead>'
        '<tbody>${pluginRows.isEmpty ? '<tr><td colspan="4" class="muted">No plugin downloads reported yet.</td></tr>' : pluginRows}</tbody></table>'
        '</div>'
        '</div>'
        '<div class="tab-panel" id="panel-metrics">'
        '<div id="metricsUnsupported" class="hint" style="display:none">'
        'Live metrics aren\'t available on this server\'s OS/platform.</div>'
        '<div class="range-tabs" id="rangeTabs">'
        '<button class="range-btn" data-range="minute">1 minute</button>'
        '<button class="range-btn" data-range="hour">1 hour</button>'
        '<button class="range-btn" data-range="day">24 hours</button>'
        '<button class="range-btn" data-range="week">1 week</button>'
        '</div>'
        '<div class="metrics-grid" id="metricsGrid">'
        '<div class="metric-card" data-kind="cpu"><div class="metric-title">CPU</div>'
        '<canvas id="cpuGraph" width="280" height="120"></canvas>'
        '<div class="metric-value" id="cpuValue">–</div></div>'
        '<div class="metric-card" data-kind="ram"><div class="metric-title">RAM</div>'
        '<canvas id="ramGraph" width="280" height="120"></canvas>'
        '<div class="metric-value" id="ramValue">–</div></div>'
        '<div class="metric-card" data-kind="net"><div class="metric-title">Network '
        '<span class="legend"><span class="k accent">&#8595; down</span>'
        '<span class="k green">&#8593; up</span></span></div>'
        '<canvas id="netGraph" width="280" height="120"></canvas>'
        '<div class="metric-value" id="netValue">–</div></div>'
        '<div class="metric-card" data-kind="disk"><div class="metric-title">SSD '
        '<span class="legend"><span class="k accent">&#8595; read</span>'
        '<span class="k green">&#8593; write</span></span></div>'
        '<canvas id="diskGraph" width="280" height="120"></canvas>'
        '<div class="metric-value" id="diskValue">–</div></div>'
        '</div>'
        '<dialog id="procDialog" class="proc-dialog" aria-labelledby="procTitle">'
        '<div class="proc-head"><h2 id="procTitle">CPU</h2>'
        '<span class="proc-live" id="procLive">Sampling…</span>'
        '<label class="proc-group"><input type="checkbox" id="procGroup"> Group by name</label>'
        '<button type="button" class="proc-close" id="procClose" aria-label="Close">&times;</button></div>'
        '<div class="proc-body"><div id="procNote" class="hint" style="display:none"></div>'
        '<div id="procSummary"></div><div id="procTable"></div></div>'
        '</dialog>'
        '<div class="card" style="margin-top:18px">'
        '<h2>Storage by database</h2>'
        '<div class="storage-wrap">'
        '<div class="storage-chart-box"><canvas id="storageChart" width="220" height="220"></canvas></div>'
        '<div id="storageLegend" class="storage-legend"></div>'
        '</div>'
        '<div class="muted" id="storageTotal" style="margin-top:14px;font-size:12px"></div>'
        '<div class="muted" id="storageHint" style="margin-top:4px;font-size:11px;color:#6f688a">Each slice is one store file or directory on disk. Zero-byte stores are hidden.</div>'
        '</div>'
        '</div>'
        '<div class="tab-panel" id="panel-control">'
        '${_panelHead('Maintenance', 'Refresh the data the app reads from '
            'this server, and keep the server and its host up to date.')}'
        '${_sectionLabel('Data sources')}'
        '<div class="maint-grid">'
        '<div class="card">'
        '${_cardHead('cart', 'Groceries database')}'
        '<div class="maint-desc" tabindex="0">Pulls the latest products and prices from '
        'each supermarket, records price changes, and marks products that '
        'disappeared as unavailable.</div>'
        '<div class="maint-split">'
        '<form method="post" action="/admin/groceries/sync" style="margin:0">'
        '<button type="submit" class="btn btn-primary">Sync all markets</button></form>'
        '<div style="display:flex;gap:6px">'
        '<button id="groceriesLogBtn" type="button" class="btn btn-ghost btn-sm">'
        'Show sync log</button>'
        '<form method="post" action="/admin/groceries/reload" style="margin:0" onsubmit="return confirm(\'Reload the entire groceries database — this deletes all products and re-fetches every market. Continue?\')">'
        '<button type="submit" class="btn btn-danger btn-sm">Reload DB</button></form>'
        '</div>'
        '</div>'
        '<div class="chip-row" style="margin-bottom:12px">'
        '<span class="chip-row-label">Or one market:</span>'
        '${[
          ('jumbo', 'Jumbo'),
          ('ah', 'Albert Heijn'),
          ('lidl', 'Lidl'),
          ('hoogvliet', 'Hoogvliet'),
        ].map((m) => '<form method="post" action="/admin/groceries/sync">'
            '<input type="hidden" name="market" value="${m.$1}">'
            '<button type="submit" class="chip">${m.$2}</button></form>').join()}'
        '</div>'
        '<div id="groceriesSummary" class="maint-status">Loading groceries '
        'status…</div>'
        '<div id="groceriesLog" class="maint-out" style="display:none">'
        '<table><thead><tr><th>Market</th><th>Status</th><th>Started</th>'
        '<th>Finished</th><th>Checked</th><th>Added</th><th>Updated</th>'
        '<th>Failed</th><th>Error</th></tr></thead>'
        '<tbody id="groceriesSyncRows">'
        '<tr><td colspan="9" class="muted">Loading…</td></tr>'
        '</tbody></table>'
        '</div>'
        '</div>'
        '<div class="card">'
        '${_cardHead('chart', 'AI model leaderboard')}'
        '<div class="maint-desc" tabindex="0">Re-fetches the model catalogue and news '
        'that back the AI Usage plugin\'s leaderboard.</div>'
        '<div class="maint-actions">'
        '<button id="aiModelsBtn" type="button" class="btn btn-primary">'
        'Refresh model data</button>'
        '</div>'
        '<div id="aiModelsSummary" class="maint-status">Loading catalogue '
        'status…</div>'
        '<div id="aiModelsLog" class="maint-out" style="display:none">'
        '<table><thead><tr><th>Source</th><th>Status</th><th>Fetched</th>'
        '<th>Applied</th><th>Detail</th></tr></thead>'
        '<tbody id="aiModelsRows"></tbody></table>'
        '</div>'
        '</div>'
        '</div>'
        '${_sectionLabel('Server &amp; host', note: 'Each of these restarts the server; the dashboard is briefly unreachable.')}'
        '<div class="maint-grid">'
        '<div class="card">'
        '${_cardHead('download', 'Server update')}'
        '<div class="maint-desc" tabindex="0">Pulls the latest code, rebuilds the image '
        'and recreates the container. <strong>The server restarts and is '
        'briefly unavailable.</strong></div>'
        '<div class="maint-actions">'
        '<button id="deployBtn" type="button" class="btn btn-primary">'
        'Update &amp; restart server</button>'
        '</div>'
        '<div id="deployStatus" class="maint-status"></div>'
        '<pre id="deployLog" class="log maint-out" style="display:none"></pre>'
        '</div>'
        '<div class="card">'
        '${_cardHead('package', 'System updates', tone: 'warn')}'
        '<div class="maint-desc" tabindex="0">Installs apt package upgrades and graphics '
        'driver updates on the host (Ubuntu Desktop), then immediately '
        'restarts the server and wiki. <strong>The server is briefly '
        'unavailable during the restart.</strong></div>'
        '<div class="maint-actions">'
        '<button id="updateCheckBtn" type="button" class="btn btn-ghost">'
        'Install updates &amp; restart</button>'
        '</div>'
        '<div id="updateCheckStatus" class="maint-status"></div>'
        '<pre id="updateCheckLog" class="log maint-out" style="display:none"></pre>'
        '</div>'
        '<div class="card card-danger">'
        '${_cardHead('power', 'Reboot server', tone: 'danger')}'
        '<div class="maint-desc" tabindex="0">Reboots the whole host machine — needed '
        'for kernel and driver updates to take effect. Docker, the server, '
        'the wiki and the deploy watcher all start again on their own. '
        '<strong>Everything is offline until it has booted, usually a '
        'minute or two.</strong></div>'
        '<div class="maint-actions">'
        '<button id="rebootBtn" type="button" class="btn btn-danger solid">'
        'Reboot server</button>'
        '</div>'
        '<div id="rebootStatus" class="maint-status"></div>'
        '<pre id="rebootLog" class="log maint-out" style="display:none"></pre>'
        '</div>'
        '</div>'
        '</div>'
        '<div class="tab-panel" id="panel-tests">'
        '${_panelHead('Tests', 'Score models as the classroom tutor, and add '
            'models\' runs of the AI Usage plugin\'s scene and website tests — generated '
            'here on the server\'s keys, or uploaded by hand.')}'
        '${_sectionLabel('AI benchmarks')}'
        '<div class="maint-grid">'
        '<div class="card">'
        '${_cardHead('cube', 'AI benchmark scenes')}'
        '<div class="maint-desc" tabindex="0">Adds a model\'s run of one of the AI Usage '
        'plugin\'s tests. "Add benchmark" has a model on one of the '
        'server\'s keys write the scene from the test\'s prompt, or runs '
        'the separate Decider tests (moderation, support emails, medical triage) on decision '
        'models or the '
        'Text to Speech test on speech models; "Upload" '
        'takes a page you already have. Either way the scene is live in the '
        'app right away and is committed to the benchmarks repository on '
        'GitHub, so the repo keeps every test. Scenes you fix and push there '
        'come back here by themselves: the server pulls changed files at '
        'startup and every 5 minutes, then re-renders their banners. '
        '"Pull from GitHub" does it now.</div>'
        '<div class="maint-actions">'
        '<button id="bgOpenBtn" type="button" class="btn btn-primary">'
        '${_ico('plus')}Add benchmark…</button>'
        '<button id="amOpenBtn" type="button" class="btn btn-primary">'
        '${_ico('cube')}Add models…</button>'
        '${config.arenaBrowserDir == null ? '' : '<a class="btn btn-ghost" '
            'href="/admin/arena">arena.ai browser</a>'}'
        '<button id="bmUploadBtn" type="button" class="btn btn-ghost">'
        'Upload test…</button>'
        '<button id="bmEditBtn" type="button" class="btn btn-ghost">'
        'Edit test…</button>'
        '<button id="bmCoverageBtn" type="button" class="btn btn-ghost">'
        '$_bnGridIcon Coverage…</button>'
        '<button id="bmPullBtn" type="button" class="btn btn-ghost">'
        'Pull from GitHub</button>'
        '<a class="btn btn-ghost" href="#benchmark-reports">Benchmark reports'
        '${pendingReports.isEmpty ? '' : ' (${pendingReports.length})'}</a>'
        '</div>'
        '<div id="beJobs" class="bg-runs" aria-live="polite"></div>'
        '<div id="beJobsStatus" class="maint-status" role="status" hidden></div>'
        '<div id="bmPullStatus" class="maint-status" aria-live="polite"></div>'
        '<details id="bmPullUnlisted" hidden>'
        '<summary>Scenes missing from manifest.json</summary>'
        '<div id="bmPullUnlistedIds" class="bm-unlisted"></div>'
        '<div class="maint-actions"><button id="bmManifestAllBtn" type="button" '
        'class="btn btn-primary btn-sm">Add all to manifest</button></div>'
        '<div id="bmManifestStatus" class="maint-status" aria-live="polite">'
        '</div></details>'
        '<div id="bmUploadSummary" class="maint-status"></div>'
        '<div id="bgRuns" class="bg-runs" aria-live="polite"></div>'
        '<div id="bgRepairs" class="bg-runs" aria-live="polite"></div>'
        '$_bmUploadDialogHtml'
        '$_benchmarkEditHtml'
        '$_bmCoverageDialogHtml'
        '${_bgDialogHtml(deciderView: _adminDeciderView(), ttsView: _adminTtsView(), wikiView: _wikiView())}'
        '${_amDialogHtml()}'
        '</div>'
        '<div class="card">'
        '${_cardHead('image', 'AI benchmark banners', extra: '<button id="bannersRepairSettingsBtn" type="button" class="bn-icon-btn bn-icon-btn--sm" aria-label="Banner render settings" title="Banner render settings">${_ico('cog')}</button>')}'
        '<div class="maint-desc" tabindex="0">Renders the model-card banners of the AI '
        'Usage plugin\'s Tests tab in a headless browser, a few scenes at a '
        'time (set in the cog). Pagoda banners are shot in daylight, framed as the whole '
        'garden from above, unless you framed one by hand in the catalog. '
        '<strong>Each scene takes a minute or two;</strong> a scene that '
        'fails to render keeps its old banner.</div>'
        '<div class="maint-actions">'
        '<button id="bannersMissingBtn" type="button" class="btn btn-primary">'
        'Render missing banners</button>'
        '<button id="bannersCatalogBtn" type="button" class="btn btn-ghost">'
        '$_bnGridIcon Browse &amp; pick…</button>'
        '<button id="bannersAllBtn" type="button" class="btn btn-ghost">'
        'Re-render all</button>'
        '<button id="bannersRepairAllBtn" type="button" class="btn btn-ghost" '
        'disabled>Repair all</button>'
        '<button id="bannersStopBtn" type="button" class="btn btn-ghost btn-sm" '
        'style="display:none">Stop</button>'
        '</div>'
        '<div id="bannersSummary" class="maint-status">Loading banner '
        'status…</div>'
        '<div id="bannersProgress" class="bn-progress" hidden>'
        '<div class="bn-progress-head"><span id="bannersProgressLabel"></span>'
        '<span id="bannersProgressEta" class="muted"></span></div>'
        '<div id="bannersBar" class="bn-bar" role="progressbar" '
        'aria-label="Banner render progress" aria-valuemin="0" '
        'aria-valuemax="100" aria-valuenow="0">'
        '<div id="bannersBarFill" class="bn-bar-fill"></div></div>'
        '</div>'
        '<div id="bannersLog" class="maint-out" style="display:none">'
        '<table><thead><tr><th>Scene</th><th>Status</th><th>Banner</th>'
        '<th>Detail</th></tr></thead>'
        '<tbody id="bannersRows"></tbody></table>'
        '</div>'
        '<div id="bannersProblems" class="bn-problems" hidden>'
        '<div class="bn-problems-head"><h3 class="bn-dlg-sec">Render problems</h3>'
        '<span id="bannersProblemsCount" class="muted"></span></div>'
        '<p class="muted bn-problems-help">Every benchmark whose last banner '
        'render failed, kept until it renders again (across jobs and '
        'restarts). Open one to see exactly what went wrong.</p>'
        '<div id="bannersProblemList"></div>'
        '</div>'
        '$_bnDialogsHtml'
        '$_bnRepairDialogHtml'
        '</div>'
        '</div>'
        '${_alCardHtml()}'
        '${_jdCardHtml()}'
        '${_sectionLabel('School test')}'
        '${_adminSchoolTestsCard()}'
        '</div>'
        '</div>'
        '${AdminProjects.fishingWatersHtml}'
        '<script>$_adminMenuScript</script>'
        '<script>$_adminTabScript</script>'
        '<script>${AdminAiLab.script}</script>'
        '<script>${AdminDatabases.script}</script>'
        '<script>$_adminUsageScript</script>'
        '<script>$_adminMetricsScript</script>'
        '<script>$_adminGroceriesScript</script>'
        '<script>$_adminAiModelsScript</script>'
        '<script>$_adminAssistantScript</script>'
        '<script>$_adminBannersScript</script>'
        '<script>$_adminBenchmarkUploadScript</script>'
        '<script>$_benchmarkTokensScript</script><script>$_benchmarkEditScript</script>'
        '<script>$_adminBenchmarkPullScript</script>'
        '<script>$_adminBenchmarkReportsScript</script>'
        '<script>$_adminBenchmarkCoverageScript</script>'
        '<script>$_bgScript</script>'
        '<script>$_amScript</script>'
        '<script>$_jdScript</script>'
        '<script>$_alScript</script>'
        '<script>$_adminSchoolTestsScript</script>'
        '<script>$_adminTtsScript</script>'
        '<script>$_adminDeciderScript</script>'
        '<script>$_wikiScript</script>'
        '<script>${DeployConsole.deployScript}</script>'
        '<script>${UpdateCheckConsole.updateCheckScript}</script>'
        '<script>${UpdateCheckConsole.rebootScript}</script>'
        '<script>${PowerConsole.script}</script>'
        '<script>${AdminProjects.fishingWatersScript}</script>'
        '<script>${AdminFishLibrary.script}</script>'
        '<script>${AdminProjects.switcherScript}</script>'
        '</body></html>';

    return Response(200,
        body: body, headers: {'Content-Type': 'text/html; charset=utf-8'});
  }

  /// The Assistant tab: one row per Luma AI mode choosing the upstream (by
  /// whose key it is paid for), the model id and an optional reasoning
  /// override. Model suggestions come from the leaderboard catalogue for
  /// OpenRouter, whose ids it already uses; from Google's own /v1beta/models
  /// endpoint for Google (see [_googleModelIdsForSuggestions] — AI Studio
  /// lists far more than the three "-latest" aliases this server defaults
  /// to). The browse dialog uses
  /// the same suggestions and the already refreshed leaderboard catalogue.
  String _adminAssistantPanel(
      List<String> googleModels,
      {Map<AiUpstream, List<String>> upstreamModels = const {},
      List<AzureFoundryModel> azureModels = const []}) {
    final configured = config.configuredAiUpstreams;
    String esc(String s) => _htmlEscape(s);

    final googleOptions = {
      ...kDefaultAiModeModels[AiUpstream.google]!.values,
      ...googleModels,
    }.map((m) => '<option value="${esc(m)}">').join();
    String price(double? p) =>
        p == null ? '?' : '\$${p < 1 ? double.parse(p.toStringAsFixed(6)) : p.toStringAsFixed(2)}';
    final openRouterOptions = aiCatalog.routingModels
        .map((m) => '<option value="${esc(m.id)}">${esc(m.name)} · '
            '${price(m.inputPricePerM)} in / ${price(m.outputPricePerM)} out per M'
            '</option>')
        .join();
    Map<String, Object?> modelStats(AiModel? model, {required bool pricing}) => {
          if (model != null) 'name': model.name,
          'intelligence': model?.llmStatsIndex,
          'tokensPerSecond': model?.speedTokensPerSec,
          'input': pricing ? model?.inputPricePerM : null,
          'output': pricing ? model?.outputPricePerM : null,
          'cacheRead': pricing ? model?.cacheReadPerM : null,
          'cacheWrite': pricing ? model?.cacheWritePerM : null,
          'intelligenceSource': model?.sources.contains('artificial-analysis') ?? false,
          'maxOutput': model?.maxOutputTokens,
          // For the Add benchmark dialog's cost estimate: whether the model
          // thinks, and the OpenRouter price of the same model when its own
          // upstream (Google, Mistral) has none here.
          if (model != null) 'efforts': model.supportedEfforts,
          // The benchmark judge only lists models that can see.
          if (model != null && model.inputModalities.isNotEmpty)
            'vision': model.inputModalities.contains('image'),
          if (model?.defaultEffort != null)
            'defaultEffort': model!.defaultEffort,
          if (!pricing) 'refInput': model?.inputPricePerM,
          if (!pricing) 'refOutput': model?.outputPricePerM,
          if (!pricing) 'refCacheRead': model?.cacheReadPerM,
        };
    final catalogById = {for (final model in aiCatalog.models) model.id: model};
    final catalogByKey = <String, AiModel>{};
    for (final model in aiCatalog.models) {
      final k = benchmarkModelKey(model.id);
      final had = catalogByKey[k];
      if (had == null || (had.id.contains(':') && !model.id.contains(':'))) {
        catalogByKey[k] = model;
      }
    }
    Map<String, Object?> hostedCard(AiUpstream upstream, String id) {
      final exact = catalogById[id.toLowerCase()];
      final like = exact ?? catalogByKey[benchmarkModelKey(id)];
      return {
        'upstream': upstream.name,
        'free': benchmarkModelIsFree(upstream, id,
            offer: freeModels.offerFor(upstream)),
        'id': id,
        ...modelStats(exact, pricing: false),
        if (exact == null && like != null) ...{
          'intelligence': like.llmStatsIndex,
          'intelligenceSource': like.sources.contains('artificial-analysis'),
        },
        'name': upstream == AiUpstream.agent
            ? agentRunLabel(id)
            : like?.name.replaceFirst(RegExp(r'\s*\(free\)$'), '') ??
                benchmarkModelDisplayName(id),
      };
    }

    final pickerModels = <Map<String, Object?>>[
      for (final model in aiCatalog.routingModels)
        {
          'upstream': 'openrouter',
          'id': model.id,
          ...modelStats(catalogById[model.id] ?? model, pricing: false),
          'input': model.inputPricePerM,
          'output': model.outputPricePerM,
          'cacheRead': model.cacheReadPerM,
          'cacheWrite': model.cacheWritePerM,
        },
      for (final id in {
        ...kDefaultAiModeModels[AiUpstream.google]!.values,
        ...googleModels,
      })
        {
          'upstream': 'google',
          'free': benchmarkModelIsFree(AiUpstream.google, id,
              offer: freeModels.offerFor(AiUpstream.google)),
          'id': id,
          ...modelStats(catalogById['google/$id'], pricing: false),
        },
      // Benchmark-only upstreams: the Assistant's picker never offers
      // them (no mode row can pick their upstream); the Add benchmark
      // dialog does. OpenAI is priced by the same model on OpenRouter.
      for (final id in upstreamModels[AiUpstream.openai] ?? const <String>[])
        {
          'upstream': 'openai',
          'free': benchmarkModelIsFree(AiUpstream.openai, id),
          'id': id,
          ...modelStats(catalogById['openai/$id'], pricing: false),
        },
      // The other benchmark-only keys list by their own ids. A hosted copy
      // of a model OpenRouter lists under the same id (Groq's and NVIDIA's
      // `openai/gpt-oss-120b`) borrows its stats, never its price: these
      // keys bill (or don't) on their own terms. One OpenRouter lists under
      // another spelling (Workers AI's `@cf/zai-org/glm-4.7-flash`) borrows
      // only its name and intelligence, so its entry is named like the
      // OpenRouter run and counts as the same model's test.
      for (final e in upstreamModels.entries)
        if (e.key != AiUpstream.openai)
          for (final id in e.value) hostedCard(e.key, id),
      // Azure: a deployment's id is its name, priced by the OpenAI model
      // behind it where there is one; the rest of the resource's catalogue
      // follows, marked not deployed.
      for (final m in azureModels)
        {
          'upstream': 'azure',
          'free': benchmarkModelIsFree(AiUpstream.azure, m.id),
          'id': m.id,
          'deployed': m.deployed,
          ...modelStats(catalogById[azureOpenRouterPriceId(m.model ?? m.id)],
              pricing: false),
          'name': m.model == null || m.model == m.id
              ? m.id
              : '${m.id} (${m.model})',
        },
    ];
    // JSON in a script element must not contain a literal closing tag.
    final pickerJson = jsonEncode(pickerModels).replaceAll('<', r'\u003c');
    final catalogUpdated = aiCatalog.routingRefreshedAtMs == 0
        ? 'never refreshed'
        : DateTime.fromMillisecondsSinceEpoch(aiCatalog.routingRefreshedAtMs,
                isUtc: true)
            .toIso8601String();

    final rows = kAiModeNames.entries.map((e) {
      final mode = e.key;
      final stored = aiModeRoutes.stored(mode);
      final live = aiModeRoutes.resolve(mode, configured);
      final upstream = stored?.upstream ??
          live?.upstream ??
          (configured.isEmpty ? AiUpstream.google : configured.first);
      final upstreamOptions = AiUpstream.modeUpstreams.map((u) {
        final hasKey = configured.contains(u);
        return '<option value="${u.name}"${u == upstream ? ' selected' : ''}>'
            '${esc(u.label)}${hasKey ? '' : ' (no key)'}</option>';
      }).join();
      final effortOptions = kAiReasoningEfforts.map((r) {
        final label = r.isEmpty ? "App's choice" : r;
        return '<option value="$r"'
            '${(stored?.reasoningEffort ?? '') == r ? ' selected' : ''}>'
            '$label</option>';
      }).join();
      final String status;
      if (live == null) {
        status = '<span class="badge err">no key</span>';
      } else if (stored != null && stored.upstream != live.upstream) {
        status = '<span class="badge warn">key missing — using '
            '${esc(live.upstream.label)} default</span>';
      } else if (stored == null) {
        status = '<span class="badge warn">default</span>';
      } else {
        status = '<span class="badge ok">custom</span>';
      }
      return '<tr>'
          '<td class="nowrap"><strong class="ai-mode-name">${esc(aiModeRoutes.displayName(mode))}</strong>'
          '<div class="muted" style="font-size:11px">$mode</div></td>'
          '<td><select name="$mode.upstream" class="ai-upstream" '
          'data-mode="$mode">$upstreamOptions</select></td>'
          '<td><input type="text" name="$mode.model" id="ai-model-$mode" '
          'list="ai-dl-${upstream.name}" value="${esc(stored?.model ?? '')}" '
          'placeholder="${esc(live?.model ?? kDefaultAiModeModels[upstream]![mode]!)}" '
          'maxlength="200" spellcheck="false" autocomplete="off">'
          '<button type="button" class="btn btn-ghost btn-sm ai-browse" '
          'data-mode="$mode">Browse models</button></td>'
          '<td class="ai-price-cell" data-mode="$mode">${_aiPriceBlock(mode)}</td>'
          '<td><select name="$mode.effort">$effortOptions</select></td>'
          '<td class="nowrap">$status<div id="ai-paused-$mode"></div></td>'
          '<td class="actions-cell"><button type="button" '
          'class="btn btn-ghost btn-sm ai-test" data-mode="$mode">Test</button>'
          '<div class="ai-test-out muted" id="ai-test-$mode"></div></td>'
          '</tr>'
          '${_aiPreferredRow(mode, configured)}';
    }).join();

    const upstreamEnvVar = {
      AiUpstream.google: 'LUMA_GOOGLE_API_KEY',
      AiUpstream.openrouter: 'LUMA_OPENROUTER_API_KEY',
    };
    final keyLine = AiUpstream.modeUpstreams.map((u) {
      final ok = configured.contains(u);
      return '<span class="key-chip${ok ? ' ok' : ''}" title="'
          '${ok ? 'Key set' : 'Set ${upstreamEnvVar[u]} on the server'}">'
          '${esc(u.label)} <span class="muted">${ok ? 'key set' : 'no key'}'
          '</span></span>';
    }).join();
    const sections = [
      ('ai-sec-modes', 'sparkles', 'Chat modes'),
      ('ai-sec-detector', 'scan', 'AI Detector'),
      ('ai-sec-bookreview', 'book', 'Book reviewer'),
      ('ai-sec-classroom', 'cap', 'Classroom tutor'),
      ('ai-sec-transcribe', 'mic', 'Transcription'),
      ('ai-sec-finance-import', 'download', 'Bank import'),
      ('ai-sec-picture', 'image', 'Pictures'),
      ('ai-sec-picture_pro', 'image', 'Pro pictures'),
    ];
    final subnav = '<nav class="subnav" aria-label="Assistant sections">'
        '${sections.map((s) => '<a href="#${s.$1}">${_ico(s.$2)}${s.$3}</a>').join()}'
        '</nav>';

    return '<div class="tab-panel" id="panel-assistant">'
        '<style>'
        '.ai-routes select,.ai-routes input[type=text]{background:#1a1530;'
        'color:#ece8f7;border:1px solid #2d2645;border-radius:9px;padding:7px 10px;'
        'font-size:13px;font-family:inherit;outline:none;max-width:100%}'
        '.ai-routes input[type=text]{width:100%;min-width:150px;'
        'font-family:ui-monospace,Consolas,monospace;font-size:12.5px}'
        '.ai-routes select:focus,.ai-routes input:focus{border-color:#8a7ee0}'
        '.ai-test-out{font-size:11.5px;margin-top:4px;white-space:normal;'
        'max-width:190px;margin-left:auto;text-align:right;overflow-wrap:anywhere}'
        '.ai-routes td{padding-left:8px;padding-right:8px}'
        '.ai-routes td.nowrap{white-space:normal}'
        '.ai-test-img{display:block;width:96px;height:96px;object-fit:cover;'
        'border-radius:8px;margin-top:6px;border:1px solid #2d2645}'
        '.ai-test-out.ok{color:#7ee08a}.ai-test-out.err{color:#e07e7e}'
        '.ai-browse{margin-top:6px;white-space:nowrap}'
        '.ai-price-cell{min-width:130px;max-width:190px}.ai-price{font:13px ui-monospace,Consolas,monospace}'
        '.ai-price.up{color:#e07e7e}.ai-price-note{font-size:11px;margin-top:2px;white-space:normal}'
        '.ai-price-actions{display:flex;flex-direction:column;gap:6px;margin-top:8px;align-items:flex-start}'
        '.ai-routes textarea{width:100%;min-height:260px;resize:vertical;'
        'background:#1a1530;color:#ece8f7;border:1px solid #2d2645;'
        'border-radius:9px;padding:10px 12px;outline:none;line-height:1.5;'
        'font:12.5px/1.5 ui-monospace,Consolas,monospace}'
        '.ai-routes textarea:focus{border-color:#8a7ee0}'
        '.ai-detector-grid{display:grid;grid-template-columns:repeat(auto-fit,'
        'minmax(230px,1fr));gap:12px;margin-bottom:14px;align-items:start}'
        '.ai-detector-grid label,.ai-detector-label{display:block;font-size:11px;'
        'letter-spacing:.05em;text-transform:uppercase;color:#8d86a8;margin-bottom:6px}'
        '.ai-detector-grid select{width:100%}'
        '.ai-pref-row td{border-top:0;padding-top:0}'
        '.ai-pref-tag{color:#a9a0c3;font-size:12.5px}'
        '.ai-pref-head{font-size:12px;font-weight:600;color:#a9a0c3;'
        'margin:4px 0 8px;padding-top:12px;border-top:1px dashed #2d2645}'
        '.ai-picker{background:#151122;color:#ece8f7;border:1px solid #2d2645;'
        'border-radius:16px;padding:0;width:min(1120px,calc(100vw - 24px));'
        'max-height:calc(100dvh - 24px);box-shadow:0 24px 64px #0009}'
        '.ai-picker[open]{display:flex;flex-direction:column}'
        '.ai-picker::backdrop{background:#080610aa}'
        '.ai-picker-head,.ai-picker-tools,.ai-picker-foot{padding:14px 20px;'
        'border-bottom:1px solid #2d2645;display:flex;gap:12px;align-items:center;'
        'flex-wrap:wrap}'
        '.ai-picker-head{justify-content:space-between}.ai-picker-head h2{margin:0}'
        '.ai-picker-tools input{flex:1;min-width:180px;background:#1a1530;color:#ece8f7;'
        'border:1px solid #4b4268;border-radius:9px;padding:9px 11px;font:inherit}'
        '.ai-picker-list{overflow:auto;padding:14px 20px;display:grid;'
        'grid-template-columns:repeat(auto-fill,minmax(240px,1fr));gap:12px;'
        'min-height:0;flex:1 1 auto}'
        '.ai-picker-card{background:#1b172a;border:1px solid #302945;'
        'border-radius:12px;padding:14px;display:flex;flex-direction:column;gap:8px}'
        '.ai-picker-card strong{font-size:14px}.ai-picker-id{overflow-wrap:anywhere;'
        'font:11px ui-monospace,Consolas,monospace;color:#a9a0c3}'
        '.ai-picker-stats{display:grid;grid-template-columns:1fr 1fr;gap:5px 9px;'
        'font-size:11.5px;color:#c5bed9}.ai-picker-stats b{color:#ece8f7}'
        '.ai-picker-card button{margin-top:auto}.ai-picker-foot{border-top:1px solid #2d2645;'
        'border-bottom:0;color:#a9a0c3;font-size:11.5px}'
        '</style>'
        '${_panelHead('Assistant', 'Which provider and model answer for each '
            'Luma AI feature. Changes apply to the next request; no app '
            'update needed.', extra: keyLine)}'
        '$subnav'
        '<section class="ai-sec" id="ai-sec-modes">'
        '<div class="card">'
        '${_cardHead('sparkles', 'Chat modes')}'
        '<div class="maint-desc" tabindex="0">Pick which provider and model serve each '
        'Luma AI mode in the Assistant. Changes apply to the next message, '
        'no app update needed. Leave a model blank to use the default shown '
        'in grey. Each saved provider, model or reasoning change advances that mode\'s '
        'version by 0.1 (1.9 becomes 2.0). '
        'Usage limits are the same whichever model you pick, so '
        'mind the per-token price on OpenRouter. Prices refresh '
        'live (Google uses the same model\'s OpenRouter price). '
        'With Guard on, a mode switches itself off as soon as its price rises '
        'above the price you last accepted, and stays off until you press '
        '"Accept price &amp; re-enable", pick another model, or turn Guard off. '
        'Under each main model you can set an "if possible" model: it '
        'answers first whenever it can, and the main model takes over when '
        'it is unset, its provider has no key, it fails, or its own price '
        'guard paused it.</div>'
        '<form method="post" action="/admin/ai-routes" class="ai-routes">'
        '<div style="overflow-x:auto">'
        '<table><thead><tr><th>Mode</th><th>Provider</th><th>Model</th>'
        '<th>Price / 1M tokens</th><th>Reasoning</th><th>Status</th><th></th></tr></thead>'
        '<tbody>$rows</tbody></table></div>'
        '<div class="form-foot">'
        '<button type="submit" class="btn btn-primary">Save models</button>'
        '<span class="muted">Test checks the current '
        'provider and model. Save models to apply them to chats.</span>'
        '</div>'
        '</form>'
        '<datalist id="ai-dl-google">$googleOptions</datalist>'
        '<datalist id="ai-dl-openrouter">$openRouterOptions</datalist>'
        '${aiCatalog.routingModels.isEmpty ? '<div class="muted" style="font-size:12px;margin-top:10px">No OpenRouter suggestions yet — press "Refresh model data" on the Maintenance tab to load the model list.</div>' : ''}'
        '<dialog id="aiPicker" class="ai-picker" aria-labelledby="aiPickerTitle">'
        '<div class="ai-picker-head"><div><h2 id="aiPickerTitle">Select a model</h2>'
        '<span id="aiPickerCount" class="muted"></span></div>'
        '<button id="aiPickerClose" type="button" class="btn btn-ghost btn-sm" '
        'aria-label="Close model picker">Close</button></div>'
        '<div class="ai-picker-tools"><input id="aiPickerSearch" type="search" '
        'placeholder="Search name or model ID" aria-label="Search models" '
        'autocomplete="off"><label><input id="aiPickerScored" '
        'type="checkbox"> Rated only</label></div>'
        '<div id="aiPickerList" class="ai-picker-list"></div>'
        '<div class="ai-picker-foot">Prices: OpenRouter USD per 1M tokens. '
        'Intelligence and median output speed: Artificial Analysis when available. '
        'Tokens/min is estimated from its measured tokens/second, not an API rate limit. '
        'Intelligence uses the best measured effort. '
        'Direct Google prices are unavailable here. '
        'Catalog refreshed: ${esc(catalogUpdated)}. '
        'Selecting a model fills the field; Save models applies it.</div>'
        '</dialog>'
        '<script type="application/json" id="aiPickerData">$pickerJson</script>'
        '</div>'
        '</section>'
        '${_adminAiDetectorCard(configured)}'
        '${_adminAiBookReviewCard(configured)}'
        '${_adminAiClassroomCard(configured)}'
        '${_adminAiTranscribeCard()}'
        '${_adminFinanceImportCard()}'
        '${_adminAiImageCard(configured, kAiImageSelector)}'
        '${_adminAiImageCard(configured, kAiImageProSelector)}'
        '</div>';
  }

  /// The live price, Guard toggle and re-enable button every model selector
  /// on the Assistant tab shares; filled in by the tab's price poller.
  static String _aiPriceBlock(String mode) =>
      '<div class="ai-price" id="ai-price-$mode">Loading…</div>'
      '<div class="ai-price-note muted" id="ai-price-note-$mode"></div>'
      '<div class="ai-price-actions">'
      '<button type="button" class="btn btn-ghost btn-sm ai-guard" '
      'data-mode="$mode" id="ai-guard-$mode">Guard</button>'
      '<button type="button" class="btn btn-primary btn-sm ai-accept" '
      'data-mode="$mode" id="ai-accept-$mode" style="display:none">'
      'Accept price &amp; re-enable</button></div>';

  /// The form controls of [selector]'s "if possible" model: provider,
  /// model (with the model browser), reasoning (not for pictures) and its
  /// status badge. Field names use `<selector>.preferred` so the browser,
  /// Test button and price poller treat it like any other selector.
  ({String upstream, String model, String? effort, String status})
      _aiPreferredFields(String selector, Set<AiUpstream> configured) {
    String esc(String s) => _htmlEscape(s).replaceAll('"', '&quot;');
    final key = aiPreferredKey(selector);
    final stored = aiPreferred.stored(selector);
    final upstreams = [
      for (final u in AiUpstream.modeUpstreams)
        if (aiSelectorAccepts(selector, u)) u
    ];
    final upstream = stored?.upstream ??
        upstreams.firstWhere(configured.contains,
            orElse: () => upstreams.first);
    final upstreamOptions = upstreams.map((u) {
      final hasKey = configured.contains(u);
      return '<option value="${u.name}"${u == upstream ? ' selected' : ''}>'
          '${esc(u.label)}${hasKey ? '' : ' (no key)'}</option>';
    }).join();
    final effortOptions = kAiReasoningEfforts.map((r) {
      final label = r.isNotEmpty
          ? r
          : kAiModeNames.containsKey(selector)
              ? "App's choice"
              : "Model's default";
      return '<option value="$r"'
          '${(stored?.reasoningEffort ?? '') == r ? ' selected' : ''}>'
          '$label</option>';
    }).join();
    final String status;
    if (stored == null) {
      status = '<span class="badge warn">not set · main answers</span>';
    } else if (!configured.contains(stored.upstream)) {
      status = '<span class="badge err">no key · main answers</span>';
    } else {
      status = '<span class="badge ok">tried first</span>';
    }
    return (
      upstream: '<select name="$key.upstream" id="ai-upstream-$key" '
          'class="ai-upstream" data-mode="$key">$upstreamOptions</select>',
      model: '<input type="text" name="$key.model" id="ai-model-$key" '
          'list="ai-dl-${upstream.name}" value="${esc(stored?.model ?? '')}" '
          'placeholder="not set — the main model answers" maxlength="200" '
          'spellcheck="false" autocomplete="off">'
          '<button type="button" class="btn btn-ghost btn-sm ai-browse" '
          'data-mode="$key">Browse models</button>',
      effort: isAiImageSelector(selector)
          ? null
          : '<select name="$key.effort" id="ai-effort-$key">'
              '$effortOptions</select>',
      status: status,
    );
  }

  /// The Assistant models table row under each mode for its "if possible"
  /// model.
  String _aiPreferredRow(String mode, Set<AiUpstream> configured) {
    final key = aiPreferredKey(mode);
    final f = _aiPreferredFields(mode, configured);
    return '<tr class="ai-pref-row">'
        '<td class="nowrap"><span class="ai-pref-tag">↳ If possible</span>'
        '<div class="muted" style="font-size:11px">falls back to the main model</div></td>'
        '<td>${f.upstream}</td>'
        '<td>${f.model}</td>'
        '<td class="ai-price-cell" data-mode="$key">${_aiPriceBlock(key)}</td>'
        '<td>${f.effort}</td>'
        '<td class="nowrap">${f.status}<div id="ai-paused-$key"></div></td>'
        '<td class="actions-cell"><button type="button" '
        'class="btn btn-ghost btn-sm ai-test" data-mode="$key">Test</button>'
        '<div class="ai-test-out muted" id="ai-test-$key"></div></td>'
        '</tr>';
  }

  /// The "if possible" block of the AI Detector and picture cards, laid out
  /// on the same grid as the card's main model.
  String _aiPreferredGrid(String selector, Set<AiUpstream> configured) {
    final key = aiPreferredKey(selector);
    final f = _aiPreferredFields(selector, configured);
    return '<div class="ai-pref-head">If possible, use this model</div>'
        '<div class="ai-detector-grid ai-pref-grid">'
        '<div><label for="ai-upstream-$key">Provider</label>${f.upstream}</div>'
        '<div><label for="ai-model-$key">Model</label>${f.model}</div>'
        '${f.effort == null ? '' : '<div><label for="ai-effort-$key">Reasoning</label>${f.effort}</div>'}'
        '<div><span class="ai-detector-label">Status</span>${f.status}'
        '<div style="margin-top:6px"><button type="button" '
        'class="btn btn-ghost btn-sm ai-test" data-mode="$key">Test</button>'
        '<div class="ai-test-out muted" id="ai-test-$key"></div></div>'
        '<div id="ai-paused-$key"></div></div>'
        '<div class="ai-price-cell" data-mode="$key">'
        '<span class="ai-detector-label">Price / 1M tokens</span>'
        '${_aiPriceBlock(key)}</div>'
        '</div>';
  }

  /// The Assistant tab's AI Detector card: which model the AI Detector
  /// plugin's deep check runs on, and the instructions it judges by.
  String _adminAiDetectorCard(Set<AiUpstream> configured) {
    final saved = aiDetectorConfig.config;
    return _adminAiReviewerCard(
      configured,
      mode: 'detector',
      title: 'AI Detector model',
      description: 'The model behind the AI Detector plugin\'s check. It reads '
          'the user\'s text with the instructions below and answers with an '
          'overall score plus the exact passages that read AI-generated, and '
          'why. The answer format is added automatically after your '
          'instructions, so you only need to describe how to judge. Each '
          'check counts against the user\'s Aurora usage limit.',
      action: '/admin/ai-detector',
      stored: saved.route,
      live: _aiDetectorRoute(),
      instructions: saved.instructions,
      defaultInstructions: kDefaultAiDetectorInstructions,
      maxInstructionChars: kAiDetectorMaxInstructionChars,
      saveLabel: 'Save detector',
    );
  }

  /// The Assistant tab's book reviewer card: which model reads the books
  /// readers upload from the Text Library's Minecraft hall, and how it
  /// judges them.
  String _adminAiBookReviewCard(Set<AiUpstream> configured) {
    final saved = aiBookReviewConfig.config;
    return _adminAiReviewerCard(
      configured,
      mode: 'bookreview',
      title: 'Book reviewer model',
      description: 'The model behind the Text Library\'s market desk: readers '
          'upload a book they wrote, this model reads it with the '
          'instructions below and scores it. A score of '
          '$kBookReviewPaidFrom or more pays 1–50 coins in a letter the next '
          'in-game day; below that the letter brings its tips instead. The '
          'answer format is added automatically after your instructions. '
          'Each review counts against the user\'s Aurora usage limit.',
      action: '/admin/ai-book-review',
      stored: saved.route,
      live: _aiBookReviewRoute(),
      instructions: saved.instructions,
      defaultInstructions: kDefaultBookReviewInstructions,
      maxInstructionChars: kBookReviewMaxInstructionChars,
      saveLabel: 'Save book reviewer',
    );
  }

  /// A card for a model that reviews text under editable instructions: the
  /// AI Detector and the book reviewer. Its fields use [mode] as their mode
  /// name, so the model browser, the test button, the price cell and the
  /// provider → suggestions swap all work on it unchanged.
  String _adminAiReviewerCard(
    Set<AiUpstream> configured, {
    required String mode,
    required String title,
    required String description,
    required String action,
    required AiModeRoute? stored,
    required AiModeRoute? live,
    required String? instructions,
    required String defaultInstructions,
    required int maxInstructionChars,
    required String saveLabel,
    String defaultLabel = 'Nebula',
    String? sectionId,
  }) {
    String esc(String s) => _htmlEscape(s).replaceAll('"', '&quot;');
    final upstream = stored?.upstream ??
        live?.upstream ??
        AiUpstream.modeUpstreams.firstWhere(
            (u) => configured.contains(u) && aiSelectorAccepts(mode, u),
            orElse: () => AiUpstream.google);
    final upstreamOptions = AiUpstream.modeUpstreams
        .where((u) => aiSelectorAccepts(mode, u)).map((u) {
      final hasKey = configured.contains(u);
      return '<option value="${u.name}"${u == upstream ? ' selected' : ''}>'
          '${esc(u.label)}${hasKey ? '' : ' (no key)'}</option>';
    }).join();
    final effortOptions = kAiReasoningEfforts.map((r) {
      final label = r.isEmpty ? "Model's default" : r;
      return '<option value="$r"'
          '${(stored?.reasoningEffort ?? '') == r ? ' selected' : ''}>'
          '$label</option>';
    }).join();
    final String status;
    if (live == null) {
      status = '<span class="badge err">no key</span>';
    } else if (stored != null && stored.upstream != live.upstream) {
      status = '<span class="badge warn">key missing — using $defaultLabel '
          '${esc(live.model)}</span>';
    } else if (stored == null) {
      status = '<span class="badge warn">same as $defaultLabel · '
          '${esc(live.model)}</span>';
    } else {
      status = '<span class="badge ok">custom</span>';
    }
    final instructionsBadge = instructions == null
        ? '<span class="badge warn">built-in</span>'
        : '<span class="badge ok">custom</span>';
    final icon = switch (mode) {
      'detector' => 'scan',
      'bookreview' => 'book',
      'classroom' => 'cap',
      _ => 'sparkles',
    };
    return '<section class="ai-sec" id="ai-sec-${sectionId ?? mode}"><div class="card">'
        '${_cardHead(icon, esc(title))}'
        '<div class="maint-desc" tabindex="0">${esc(description)}</div>'
        '<form method="post" action="$action" class="ai-routes ai-reviewer-form" '
        'data-mode="$mode">'
        '<div class="ai-detector-grid">'
        '<div><label for="ai-upstream-$mode">Provider</label>'
        '<select name="$mode.upstream" id="ai-upstream-$mode" '
        'class="ai-upstream" data-mode="$mode">$upstreamOptions</select></div>'
        '<div><label for="ai-model-$mode">Model</label>'
        '<input type="text" name="$mode.model" id="ai-model-$mode" '
        'list="ai-dl-${upstream.name}" value="${esc(stored?.model ?? '')}" '
        'placeholder="${esc(live?.model ?? 'same as Nebula')}" maxlength="200" '
        'spellcheck="false" autocomplete="off">'
        '<button type="button" class="btn btn-ghost btn-sm ai-browse" '
        'data-mode="$mode">Browse models</button></div>'
        '<div><label for="ai-effort-$mode">Reasoning</label>'
        '<select name="$mode.effort" id="ai-effort-$mode">'
        '$effortOptions</select></div>'
        '<div><span class="ai-detector-label">Status</span>$status'
        '<div style="margin-top:6px"><button type="button" '
        'class="btn btn-ghost btn-sm ai-test" data-mode="$mode">Test</button>'
        '<div class="ai-test-out muted" id="ai-test-$mode"></div></div>'
        '<div id="ai-paused-$mode"></div></div>'
        '<div class="ai-price-cell" data-mode="$mode">'
        '<span class="ai-detector-label">Price / 1M tokens</span>'
        '${_aiPriceBlock(mode)}</div>'
        '</div>'
        '${_aiPreferredGrid(mode, configured)}'
        '<div style="display:flex;justify-content:space-between;align-items:center;'
        'gap:8px;margin-bottom:6px"><label class="ai-detector-label" '
        'for="ai-$mode-instructions" style="margin:0">Instructions '
        '$instructionsBadge</label>'
        '<button type="button" class="btn btn-ghost btn-sm ai-instructions-reset">'
        'Restore built-in</button></div>'
        '<textarea name="$mode.instructions" id="ai-$mode-instructions" '
        'maxlength="$maxInstructionChars" spellcheck="false">'
        '${esc(instructions ?? defaultInstructions)}</textarea>'
        '<input type="hidden" name="$mode.reset" value="0">'
        '<template>${esc(defaultInstructions)}</template>'
        '<div class="form-foot">'
        '<button type="submit" class="btn btn-primary">${esc(saveLabel)}</button>'
        '<span class="muted">Leave the model blank to use $defaultLabel.</span>'
        '</div>'
        '</form>'
        '</div></section>';
  }

  /// One of the Assistant tab's picture model cards: which model the
  /// Assistant's standard or pro picture option draws with. Uses the
  /// selector as its mode name so the model browser and the provider →
  /// suggestions swap work on it unchanged.
  String _adminAiImageCard(Set<AiUpstream> configured, String selector) {
    String esc(String s) => _htmlEscape(s).replaceAll('"', '&quot;');
    final pro = selector == kAiImageProSelector;
    final stored = aiImageConfig.stored(selector);
    final live = aiImageConfig.resolve(configured, selector);
    final upstream = stored?.upstream ??
        live?.upstream ??
        kAiImageUpstreams.firstWhere(configured.contains,
            orElse: () => AiUpstream.google);
    final upstreamOptions = kAiImageUpstreams.map((u) {
      final hasKey = configured.contains(u);
      return '<option value="${u.name}"${u == upstream ? ' selected' : ''}>'
          '${esc(u.label)}${hasKey ? '' : ' (no key)'}</option>';
    }).join();
    final String status;
    if (live == null) {
      status = '<span class="badge err">no key</span>';
    } else if (stored != null && stored.upstream != live.upstream) {
      status = '<span class="badge warn">key missing — using '
          '${esc(live.model)}</span>';
    } else if (stored == null) {
      status = '<span class="badge warn">default · ${esc(live.model)}</span>';
    } else {
      status = '<span class="badge ok">custom</span>';
    }
    final costs = (pro ? kAiImageProWeeklyPercent : kAiImageWeeklyPercent)
        .entries
        .map((e) => '${esc(e.key == 'core' ? 'free' : e.key)} '
            '${formatAiImagePercent(e.value)}%')
        .join(', ');
    final s = selector;
    return '<section class="ai-sec" id="ai-sec-$s"><div class="card">'
        '${_cardHead('image', pro ? 'Pro picture model' : 'Picture model')}'
        '<div class="maint-desc" tabindex="0">'
        '${pro ? 'The pricier picture model users can pick as "Pro" in the '
            'Assistant, for higher-quality pictures. ' : 'The standard, cheaper model behind the Assistant\'s picture '
            'mode, available on every plan. '}'
        'Google AI Studio draws with Imagen through its images '
        'endpoint; OpenRouter draws through its images endpoint with any '
        'image model (Gemini Flash Image, Ming, FLUX…). Each picture takes a flat share of the '
        'user\'s weekly limit for the mode they have selected: $costs.</div>'
        '<form method="post" action="/admin/ai-image" class="ai-routes" '
        'id="aiImageForm-$s">'
        '<input type="hidden" name="selector" value="$s">'
        '<div class="ai-detector-grid">'
        '<div><label for="ai-upstream-$s">Provider</label>'
        '<select name="$s.upstream" id="ai-upstream-$s" '
        'class="ai-upstream" data-mode="$s">$upstreamOptions</select></div>'
        '<div><label for="ai-model-$s">Model</label>'
        '<input type="text" name="$s.model" id="ai-model-$s" '
        'list="ai-dl-${upstream.name}" value="${esc(stored?.model ?? '')}" '
        'placeholder="${esc(live?.model ?? aiImageDefaultModels(s)[upstream]!)}" '
        'maxlength="200" spellcheck="false" autocomplete="off">'
        '<button type="button" class="btn btn-ghost btn-sm ai-browse" '
        'data-mode="$s">Browse models</button></div>'
        '<div><span class="ai-detector-label">Status</span>$status'
        '<div style="margin-top:6px"><button type="button" '
        'class="btn btn-ghost btn-sm ai-test" data-mode="$s">Test</button>'
        '<div class="ai-test-out muted" id="ai-test-$s"></div></div>'
        '<div id="ai-paused-$s"></div></div>'
        '<div class="ai-price-cell" data-mode="$s">'
        '<span class="ai-detector-label">Price / 1M tokens</span>'
        '${_aiPriceBlock(s)}</div>'
        '</div>'
        '${_aiPreferredGrid(s, configured)}'
        '<div class="form-foot">'
        '<button type="submit" class="btn btn-primary">'
        'Save ${pro ? 'pro ' : ''}picture model</button>'
        '<span class="muted">Leave the model blank for the default.</span>'
        '</div>'
        '</form>'
        '</div></section>';
  }

  /// Assistant tab: swaps a row's model suggestions when its provider
  /// changes, and runs the per-mode Test button.
  static const _adminAssistantScript = r'''
(function () {
  const picker = document.getElementById('aiPicker');
  const data = document.getElementById('aiPickerData');
  const models = data ? JSON.parse(data.textContent) : [];
  if (picker && data) {
    document.body.appendChild(picker);
    const search = document.getElementById('aiPickerSearch');
    const scored = document.getElementById('aiPickerScored');
    const list = document.getElementById('aiPickerList');
    const count = document.getElementById('aiPickerCount');
    let activeMode = null;
    let activeUpstream = null;

    function money(value) {
      return value == null ? '—' : '$' + Number(value).toFixed(value < 0.1 ? 3 : 2);
    }
    function stat(grid, label, value) {
      const cell = document.createElement('span');
      cell.textContent = label + ' ';
      const strong = document.createElement('b');
      strong.textContent = value;
      cell.appendChild(strong);
      grid.appendChild(cell);
    }
    function render() {
      const query = search.value.trim().toLowerCase();
      const shown = models.filter((m) =>
        m.upstream === activeUpstream &&
        (!scored.checked || (m.intelligenceSource && m.intelligence != null)) &&
        (!query || (m.name || '').toLowerCase().includes(query) ||
          m.id.toLowerCase().includes(query)));
      count.textContent = shown.length + ' model' + (shown.length === 1 ? '' : 's') +
        ' · ' + activeUpstream;
      list.replaceChildren();
      if (!shown.length) {
        const empty = document.createElement('p');
        empty.className = 'muted';
        empty.textContent = 'No matching models. You can still type a model ID in the field.';
        list.appendChild(empty);
        return;
      }
      const fragment = document.createDocumentFragment();
      shown.forEach((m) => {
        const card = document.createElement('article');
        card.className = 'ai-picker-card';
        const title = document.createElement('strong');
        title.textContent = m.name || m.id;
        card.appendChild(title);
        const id = document.createElement('div');
        id.className = 'ai-picker-id';
        id.textContent = m.id;
        card.appendChild(id);
        const stats = document.createElement('div');
        stats.className = 'ai-picker-stats';
        const hasAa = m.intelligenceSource;
        stat(stats, 'Intelligence Index', hasAa && m.intelligence != null
          ? Number(m.intelligence).toFixed(1) : '—');
        stat(stats, 'Output tokens/min', hasAa && m.tokensPerSecond != null
          ? Math.round(m.tokensPerSecond * 60).toLocaleString() : '—');
        stat(stats, 'Input / 1M', money(m.input));
        stat(stats, 'Output / 1M', money(m.output));
        stat(stats, 'Cache read / 1M', money(m.cacheRead));
        stat(stats, 'Cache write / 1M', money(m.cacheWrite));
        card.appendChild(stats);
        const select = document.createElement('button');
        select.type = 'button';
        select.className = 'btn btn-ghost btn-sm';
        select.textContent = 'Select model';
        select.addEventListener('click', () => {
          const input = document.getElementById('ai-model-' + activeMode);
          if (input) {
            input.value = m.id;
            input.dispatchEvent(new Event('input', { bubbles: true }));
            input.focus();
          }
          picker.close();
        });
        card.appendChild(select);
        fragment.appendChild(card);
      });
      list.appendChild(fragment);
    }
    document.querySelectorAll('.ai-browse').forEach((button) => {
      button.addEventListener('click', () => {
        activeMode = button.dataset.mode;
        activeUpstream = document.querySelector(
          '.ai-upstream[data-mode="' + activeMode + '"]').value;
        search.value = '';
        scored.checked = false;
        render();
        picker.showModal();
        search.focus();
      });
    });
    search.addEventListener('input', render);
    scored.addEventListener('change', render);
    document.getElementById('aiPickerClose').addEventListener('click', () => picker.close());
    picker.addEventListener('mousedown', (event) => {
      if (event.target !== picker) return;
      const rect = picker.getBoundingClientRect();
      if (event.clientX < rect.left || event.clientX > rect.right ||
          event.clientY < rect.top || event.clientY > rect.bottom) picker.close();
    });
  }
  document.querySelectorAll('.ai-upstream').forEach(function (sel) {
    sel.addEventListener('change', function () {
      var input = document.getElementById('ai-model-' + sel.dataset.mode);
      if (input) input.setAttribute('list', 'ai-dl-' + sel.value);
    });
  });
  document.querySelectorAll('.ai-test').forEach(function (btn) {
    btn.addEventListener('click', function () {
      var mode = btn.dataset.mode;
      var out = document.getElementById('ai-test-' + mode);
      var effortSelect = document.querySelector(
        '.ai-routes select[name="' + mode + '.effort"]');
      btn.disabled = true;
      out.className = 'ai-test-out muted';
      out.textContent = 'Testing…';
      fetch('/admin/ai-routes/test', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          mode: mode,
          upstream: document.querySelector(
            '.ai-upstream[data-mode="' + mode + '"]').value,
          model: document.getElementById('ai-model-' + mode).value,
          reasoningEffort: effortSelect ? effortSelect.value : undefined,
        }),
      })
        .then(function (r) {
          return r.text().then(function (text) {
            if (r.redirected && /\/admin\/login/.test(r.url)) {
              return { error: 'Your admin session expired. Reload the page and sign in again.' };
            }
            try { return JSON.parse(text); } catch (_) {}
            var title = /<title>([^<]*)<\/title>/i.exec(text);
            return {
              status: r.status,
              error: (title ? title[1].trim() : 'The server answered with a page instead of a result') +
                (r.status === 524 || r.status === 504
                  ? ' — the model took too long to answer.' : '.'),
            };
          });
        })
        .then(function (j) {
          var who = j.upstream || j.model
            ? (j.upstream || '') + ' · ' + (j.model || '') : 'Test';
          if (j.ok && j.image) {
            out.className = 'ai-test-out ok';
            out.textContent = '✓ ' + who + ' — drew a picture in ' + j.ms + ' ms';
            var img = document.createElement('img');
            img.src = j.image;
            img.alt = 'Test picture';
            img.className = 'ai-test-img';
            out.appendChild(img);
          } else if (j.ok) {
            out.className = 'ai-test-out ok';
            out.textContent = '✓ ' + who + ' — ' + j.ms + ' ms: "' +
              String(j.reply || '').trim().slice(0, 60) + '"';
          } else {
            out.className = 'ai-test-out err';
            out.textContent = '✗ ' + who + (j.status ? ' (' + j.status + ')' : '') +
              ': ' + (j.error || (j.message) || 'failed');
          }
        })
        .catch(function (e) {
          out.className = 'ai-test-out err';
          out.textContent = '✗ ' + e;
        })
        .finally(function () { btn.disabled = false; });
    });
  });
  function usd(v) {
    return v == null ? '?' : '$' + (v < 1
      ? Number(Number(v).toFixed(6)).toString() : Number(v).toFixed(2));
  }
  function priceText(p) {
    return p ? usd(p.input) + ' in / ' + usd(p.output) + ' out' +
      (p.image != null ? ' / ' + usd(p.image) + ' image out' : '') : 'price unknown';
  }
  function loadPrices() {
    fetch('/admin/ai-prices').then(function (r) { return r.json(); }).then(function (j) {
      lastPrices = j;
      renderPrices(j);
    }).catch(function () {});
  }
  var lastPrices;
  function renderPrices(j) {
      document.querySelectorAll('.ai-price-cell').forEach(function (cell) {
        var mode = cell.dataset.mode;
        var m = (j.modes || {})[mode];
        var preferred = /\.preferred$/.test(mode);
        if (!m && !preferred) return;
        var el = document.getElementById('ai-price-' + mode);
        if (!el) return;
        var input = document.getElementById('ai-model-' + mode);
        var upstream = document.querySelector('.ai-upstream[data-mode="' + mode + '"]');
        var modelId = input.value.trim() || (m ? m.defaultModels[upstream.value] : '');
        var guard = document.getElementById('ai-guard-' + mode);
        if (!modelId) {
          el.textContent = '—';
          el.className = 'ai-price';
          document.getElementById('ai-price-note-' + mode).textContent =
            'Not set: the main model answers every request.';
          guard.style.display = 'none';
          document.getElementById('ai-accept-' + mode).style.display = 'none';
          document.getElementById('ai-paused-' + mode).replaceChildren();
          return;
        }
        guard.style.display = '';
        var draft = !m || modelId !== m.model || upstream.value !== m.upstreamId;
        guard.disabled = draft;
        if (draft) {
          var candidate = models.find(function (model) {
            return model.upstream === upstream.value && model.id === modelId;
          });
          el.textContent = priceText(candidate && (candidate.input != null || candidate.output != null) ? candidate : null);
          el.className = 'ai-price';
          document.getElementById('ai-price-note-' + mode).textContent = 'Save routes to apply this model and its price guard.';
          document.getElementById('ai-accept-' + mode).style.display = 'none';
          document.getElementById('ai-paused-' + mode).replaceChildren();
          return;
        }
        var risen = m.disabled;
        el.textContent = priceText(m.price);
        el.className = 'ai-price' + (risen ? ' up' : '');
        var note = document.getElementById('ai-price-note-' + mode);
        var parts = [];
        if (m.source === 'endpoints') {
          if (m.paidProvider) parts.push('last request via ' + m.paidProvider);
          if (m.cheapest) parts.push('cheapest now ' + priceText(m.cheapest) +
            (m.cheapestProvider ? ' (' + m.cheapestProvider + ')' : ''));
        }
        if (!m.autoDisable) parts.push('guard is off');
        else if (m.baseline) parts.push((risen ? 'was ' : 'max accepted ') + priceText(m.baseline));
        else if (m.price) parts.push('the first request sets the accepted price');
        note.textContent = m.price || m.cheapest ? parts.join(' · ')
          : 'no price found for this model, so it cannot be guarded';
        guard.textContent = m.autoDisable ? 'Guard: on' : 'Guard: off';
        guard.dataset.on = m.autoDisable ? '1' : '0';
        document.getElementById('ai-accept-' + mode).style.display = risen ? '' : 'none';
        var paused = document.getElementById('ai-paused-' + mode);
        paused.replaceChildren();
        if (risen) {
          var badge = document.createElement('span');
          badge.className = 'badge err';
          badge.textContent = preferred
            ? 'paused — price rose, main model answers'
            : 'paused — price rose';
          paused.appendChild(badge);
        }
      });
  }
  document.querySelectorAll('.ai-upstream, .ai-routes input[name$=".model"]').forEach(function (input) {
    input.addEventListener(input.classList.contains('ai-upstream') ? 'change' : 'input', function () {
      if (lastPrices) renderPrices(lastPrices);
    });
  });
  function priceAction(url, body) {
    return fetch(url, {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body: body,
    }).then(loadPrices);
  }
  document.querySelectorAll('.ai-guard').forEach(function (btn) {
    btn.addEventListener('click', function () {
      priceAction('/admin/ai-prices/guard',
        'mode=' + btn.dataset.mode + '&enabled=' + (btn.dataset.on === '1' ? '0' : '1'));
    });
  });
  document.querySelectorAll('.ai-accept').forEach(function (btn) {
    btn.addEventListener('click', function () {
      priceAction('/admin/ai-prices/accept', 'mode=' + btn.dataset.mode);
    });
  });
  if (document.querySelector('.ai-price-cell')) {
    loadPrices();
    setInterval(function () { if (!document.hidden) loadPrices(); }, 30000);
  }
  document.querySelectorAll('.ai-reviewer-form').forEach(function (form) {
    var instructions = form.querySelector('textarea');
    var resetFlag = form.querySelector('input[name="' + form.dataset.mode + '.reset"]');
    form.querySelector('.ai-instructions-reset').addEventListener('click', function () {
      instructions.value = form.querySelector('template').content.textContent.trim();
      resetFlag.value = '1';
    });
    instructions.addEventListener('input', function () { resetFlag.value = '0'; });
  });
})();
''';

  /// Embedded stylesheet for the admin dashboard. Self-contained (no external
  /// fonts or CDNs), dark-only, built around the app's purple accent.
  /// Stroke icons (24-unit, Lucide-style) for card headers. One visual
  /// language: 1.8 stroke, round caps, drawn in `currentColor`.
  static const _icoPaths = <String, String>{
    'cog':
        'M12.22 2h-.44a2 2 0 0 0-2 2v.18a2 2 0 0 1-1 1.73l-.43.25a2 2 0 0 1-2 0l-.15-.08a2 2 0 0 0-2.73.73l-.22.38a2 2 0 0 0 .73 2.73l.15.1a2 2 0 0 1 1 1.72v.51a2 2 0 0 1-1 1.74l-.15.09a2 2 0 0 0-.73 2.73l.22.38a2 2 0 0 0 2.73.73l.15-.08a2 2 0 0 1 2 0l.43.25a2 2 0 0 1 1 1.73V20a2 2 0 0 0 2 2h.44a2 2 0 0 0 2-2v-.18a2 2 0 0 1 1-1.73l.43-.25a2 2 0 0 1 2 0l.15.08a2 2 0 0 0 2.73-.73l.22-.39a2 2 0 0 0-.73-2.73l-.15-.08a2 2 0 0 1-1-1.74v-.5a2 2 0 0 1 1-1.74l.15-.09a2 2 0 0 0 .73-2.73l-.22-.38a2 2 0 0 0-2.73-.73l-.15.08a2 2 0 0 1-2 0l-.43-.25a2 2 0 0 1-1-1.73V4a2 2 0 0 0-2-2z'
            'M15 12a3 3 0 1 1-6 0 3 3 0 0 1 6 0z',
    'sparkles': 'M12 3l1.8 4.7 4.7 1.8-4.7 1.8L12 16l-1.8-4.7L5.5 9.5l4.7-1.8z'
        'M19 15l.8 2.2L22 18l-2.2.8L19 21l-.8-2.2L16 18l2.2-.8z',
    'scan': 'M3 7V5a2 2 0 0 1 2-2h2M17 3h2a2 2 0 0 1 2 2v2M21 17v2a2 2 0 0 1-2 '
        '2h-2M7 21H5a2 2 0 0 1-2-2v-2M7 12h10',
    'book': 'M4 19.5A2.5 2.5 0 0 1 6.5 17H20V3H6.5A2.5 2.5 0 0 0 4 5.5z'
        'M4 19.5A2.5 2.5 0 0 0 6.5 22H20v-5',
    'cap': 'M22 10 12 5 2 10l10 5 10-5zM6 12v5c3 2 9 2 12 0v-5',
    'mic': 'M12 2a3 3 0 0 0-3 3v7a3 3 0 0 0 6 0V5a3 3 0 0 0-3-3z'
        'M19 10v2a7 7 0 0 1-14 0v-2M12 19v3',
    'image': 'M4 5h16a1 1 0 0 1 1 1v12a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V6a1 1 0 0 '
        '1 1-1zM3 16l5-5 4 4 3-3 6 6M15.5 9.5h.01',
    'cart': 'M3 4h2l2.4 11.2a2 2 0 0 0 2 1.6h7.7a2 2 0 0 0 2-1.6L21 8H6'
        'M10 21h.01M17 21h.01',
    'chart': 'M4 20V10M10 20V4M16 20v-7M22 20H2',
    'download': 'M12 3v12M7 10l5 5 5-5M5 21h14',
    'package': 'M21 8l-9-5-9 5 9 5 9-5zM3 8v8l9 5 9-5V8M12 13v8',
    'power': 'M12 2v10M18.4 6.6a9 9 0 1 1-12.8 0',
    'clipboard': 'M9 3h6v3H9zM7 4.5H5V21h14V4.5h-2M9 14l2 2 4-4',
    'cube': 'M12 2l9 5v10l-9 5-9-5V7zM3 7l9 5 9-5M12 12v10',
    'code': 'M8 6l-6 6 6 6M16 6l6 6-6 6',
    'plus': 'M12 5v14M5 12h14',
    'key': 'M15 7a4 4 0 1 1-3.9 4.9L3 20v-3h3v-3h3l1.1-1.1A4 4 0 0 1 15 7z'
        'M16 9h.01',
  };

  static String _ico(String name) =>
      '<svg class="ico" viewBox="0 0 24 24" aria-hidden="true">'
      '<path d="${_icoPaths[name] ?? ''}"/></svg>';

  /// A card's header: tinted icon tile, title and optional trailing [extra]
  /// (a badge, a link). [tone] is '', `warn` or `danger`.
  static String _cardHead(String icon, String title,
          {String tone = '', String extra = '', String? id}) =>
      '<div class="card-head"><span class="card-ico${tone.isEmpty ? '' : ' $tone'}">'
      '${_ico(icon)}</span><h2${id == null ? '' : ' id="$id"'}>$title</h2>'
      '${extra.isEmpty ? '' : '<div class="card-head-extra">$extra</div>'}</div>';

  /// The intro at the top of a tab: what the tab is for, plus [extra] on
  /// the right (status chips, a jump menu).
  static String _panelHead(String title, String description,
          {String extra = ''}) =>
      '<div class="panel-head"><div><h2 class="panel-title">$title</h2>'
      '<p>$description</p></div>'
      '${extra.isEmpty ? '' : '<div class="panel-head-extra">$extra</div>'}</div>';

  static String _sectionLabel(String label, {String note = ''}) =>
      '<div class="section-label"><span>$label</span>'
      '${note.isEmpty ? '' : '<span class="section-note">$note</span>'}</div>';

  /// Shared look for the Assistant, Tests and Maintenance tabs: tab intros,
  /// section dividers, icon card headers and the danger treatment for
  /// actions that restart or wipe something.
  static const _adminPolishCss = r'''
.ico{width:18px;height:18px;fill:none;stroke:currentColor;stroke-width:1.8;stroke-linecap:round;stroke-linejoin:round;flex:none}
.btn .ico{width:15px;height:15px;margin-right:7px}
.panel-head{display:flex;align-items:flex-end;justify-content:space-between;gap:16px 24px;flex-wrap:wrap;margin:2px 0 20px}
.panel-head h2.panel-title{font-size:20px;font-weight:700;letter-spacing:-.015em;text-transform:none;color:#ece8f7;margin:0}
.panel-head p{margin:5px 0 0;color:#9b94b3;font-size:13px;line-height:1.55;max-width:72ch}
.panel-head-extra{display:flex;gap:6px;flex-wrap:wrap;align-items:center}
.section-label{display:flex;align-items:center;gap:10px;font-size:11px;font-weight:600;letter-spacing:.08em;text-transform:uppercase;color:#7f7898;margin:28px 0 12px}
.section-label:first-of-type{margin-top:4px}
.section-label::after{content:"";flex:1;height:1px;background:#241e36;order:3}
.section-note{order:2;text-transform:none;letter-spacing:0;font-weight:500;color:#8d86a8;font-size:12px}
.card-head{display:flex;align-items:center;gap:12px;margin-bottom:10px;min-width:0}
.card-head h2,.maint-grid .card .card-head h2{margin:0;font-size:14.5px;font-weight:650;letter-spacing:-.005em;text-transform:none;color:#ece8f7;min-width:0}
.card-head-extra{margin-left:auto;display:flex;gap:6px;align-items:center;flex-wrap:wrap}
.bn-dlg-head h2{text-transform:none;letter-spacing:-.01em;color:#ece8f7;font-weight:700}
.card-ico{width:34px;height:34px;border-radius:10px;display:inline-flex;align-items:center;justify-content:center;flex:none;background:rgba(138,126,224,.12);border:1px solid rgba(138,126,224,.2);color:#b9b0f5}
.card-ico.warn{background:rgba(224,200,126,.10);border-color:rgba(224,200,126,.22);color:#e0c87e}
.card-ico.danger{background:rgba(224,126,126,.10);border-color:rgba(224,126,126,.24);color:#ec9a9a}
.card{transition:border-color .15s}
#bmPullUnlisted summary{cursor:pointer;color:#c9c3dd;font-size:13px;margin:4px 0}
.bm-unlisted{display:flex;flex-direction:column;gap:4px;margin:6px 0 8px;max-height:260px;overflow:auto}
.bm-unlisted-row{display:flex;align-items:center;gap:10px;justify-content:space-between;padding:4px 8px;border-radius:8px;background:rgba(138,126,224,.06)}
.bm-unlisted-row code{font-size:12.5px;color:#d8d2ee;overflow-wrap:anywhere}
.maint-grid .card:hover,.ai-sec .card:hover{border-color:#2f2748}
.card.card-danger{border-color:#3a2430;background:linear-gradient(180deg,#1a1220,#151122 60%)}
.card.card-danger:hover{border-color:#4d2c3a}
.maint-desc{white-space:normal;display:-webkit-box;-webkit-line-clamp:2;-webkit-box-orient:vertical;line-height:1.55;font-size:12.5px;color:#958eae}
.maint-desc:hover{color:#aaa3c4}
.maint-desc.open{display:block;-webkit-line-clamp:unset}
.maint-desc:focus-visible{outline:2px solid #8a7ee0;outline-offset:2px;border-radius:4px}
.chip-row{display:flex;flex-wrap:wrap;gap:6px;align-items:center}
.chip-row-label{font-size:12px;color:#8d86a8;margin-right:2px}
.chip-row form{margin:0}
.chip{display:inline-flex;align-items:center;min-height:32px;padding:5px 12px;border-radius:999px;background:#1a1530;border:1px solid #2d2645;color:#c5bed9;font:inherit;font-size:12.5px;font-weight:500;cursor:pointer;transition:border-color .15s,color .15s,background .15s}
.chip:hover{border-color:#463d6b;color:#ece8f7;background:#1f1937}
.chip:focus-visible{outline:2px solid #8a7ee0;outline-offset:2px}
.maint-split{display:flex;gap:8px;flex-wrap:wrap;align-items:center;justify-content:space-between;margin-bottom:12px}
.btn-danger.solid{background:#c95f6a;color:#160c10;border-color:#c95f6a}
.btn-danger.solid:hover{background:#d8737d;border-color:#d8737d}
.btn-danger:disabled{opacity:.5;cursor:not-allowed}
.btn[hidden]{display:none}
.key-chip{display:inline-flex;align-items:center;gap:7px;padding:5px 11px;border-radius:999px;font-size:12px;font-weight:600;background:#151122;border:1px solid #262038;color:#c5bed9}
.key-chip::before{content:"";width:7px;height:7px;border-radius:50%;background:#e07e7e;box-shadow:0 0 0 3px rgba(224,126,126,.14)}
.key-chip.ok::before{background:#7ee08a;box-shadow:0 0 0 3px rgba(126,224,138,.14)}
.key-chip .muted{font-weight:500}
.subnav{position:sticky;top:0;z-index:30;display:flex;gap:4px;flex-wrap:wrap;padding:8px 0 10px;margin:0 0 14px;background:linear-gradient(180deg,#0f0d17 75%,rgba(15,13,23,0))}
.subnav a{display:inline-flex;align-items:center;gap:7px;min-height:34px;padding:6px 12px;border-radius:9px;font-size:12.5px;font-weight:500;color:#9b94b3;text-decoration:none;border:1px solid transparent;transition:color .15s,background .15s,border-color .15s}
.subnav a .ico{width:15px;height:15px}
.subnav a:hover{color:#ece8f7;background:#161225;border-color:#262038}
.subnav a:focus-visible{outline:2px solid #8a7ee0;outline-offset:1px}
.subnav a.on{color:#ece8f7;background:#1c1730;border-color:#352c55}
.ai-sec{scroll-margin-top:64px}
.ai-routes table{border-collapse:separate;border-spacing:0}
.ai-routes thead th{position:sticky;top:0;background:#151122;z-index:1}
.ai-routes tbody tr:not(.ai-pref-row) td{border-bottom:0;border-top:1px solid #262038;padding-top:14px}
.ai-routes tbody tr:first-child td{border-top:0}
.ai-routes tbody tr.ai-pref-row td{background:#120f1d;padding-top:10px;padding-bottom:12px;border-bottom:0}
.ai-routes tbody tr.ai-pref-row td:first-child{box-shadow:inset 3px 0 #3a3160;border-radius:0 0 0 10px}
.ai-routes tbody tr.ai-pref-row td:last-child{border-radius:0 0 10px 0}
.ai-routes tbody tr:hover td{background:transparent}
.ai-routes tbody tr.ai-pref-row:hover td{background:#120f1d}
.ai-mode-name{font-size:14px}
.ai-detector-grid{background:#12101e;border:1px solid #221c33;border-radius:12px;padding:14px}
.ai-pref-grid{background:#110e1b;border-style:dashed}
.ai-pref-head{border-top:0;padding-top:0;margin-top:14px;display:flex;align-items:center;gap:8px}
.ai-pref-head::before{content:"\21B3";color:#7f7898}
.form-foot{display:flex;gap:10px;flex-wrap:wrap;align-items:center;margin-top:16px;padding-top:14px;border-top:1px solid #221c33}
.form-foot .muted{font-size:12px}
details.fold{padding:0}
details.fold>summary{list-style:none;cursor:pointer;padding:18px 22px;display:flex;align-items:center;gap:12px;border-radius:14px}
details.fold>summary::-webkit-details-marker{display:none}
details.fold>summary:focus-visible{outline:2px solid #8a7ee0;outline-offset:-2px}
details.fold>summary .card-head{margin:0;flex:1}
details.fold>summary::after{content:"";width:8px;height:8px;border-right:2px solid #8d86a8;border-bottom:2px solid #8d86a8;transform:rotate(45deg);transition:transform .2s;margin:-4px 6px 0 0;flex:none}
details.fold[open]>summary::after{transform:rotate(225deg);margin-top:4px}
details.fold>.fold-body{padding:0 22px 20px}
@media (prefers-reduced-motion:no-preference){html{scroll-behavior:smooth}}
@media (max-width:640px){.panel-head h2.panel-title{font-size:18px}.subnav{position:static}details.fold>summary{padding:16px}details.fold>.fold-body{padding:0 16px 16px}}
''';

  static const _adminCss = r'''
*{box-sizing:border-box}
body{background:#0f0d17;color:#ece8f7;margin:0;-webkit-font-smoothing:antialiased;
  font-family:ui-sans-serif,system-ui,"Segoe UI",Roboto,sans-serif;font-size:14px;line-height:1.5}
.wrap{max-width:1180px;margin:0 auto;padding:36px 28px 64px}
.wrap.admin-wrap{max-width:none}
header.top{display:flex;align-items:baseline;gap:12px;margin-bottom:26px}
h1{font-size:19px;font-weight:700;letter-spacing:-.01em;margin:0}
h1 .dot{color:#8a7ee0}
.sub{font-size:12px;color:#6f688a}
h2{font-size:12px;font-weight:600;letter-spacing:.06em;text-transform:uppercase;color:#8d86a8;margin:0 0 14px}
.stats{display:grid;grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:12px;margin-bottom:28px}
.stat{background:linear-gradient(180deg,#1a1628,#151122);border:1px solid #262038;border-radius:12px;padding:16px 18px}
.stat .n{font-size:24px;font-weight:700;letter-spacing:-.02em;font-variant-numeric:tabular-nums}
.stat .l{font-size:11px;letter-spacing:.05em;text-transform:uppercase;color:#8d86a8;margin-top:6px}
.tabs{display:inline-flex;gap:4px;background:#161225;border:1px solid #262038;border-radius:12px;padding:4px;margin-bottom:24px;flex-wrap:wrap}
.tab-btn{background:transparent;color:#9b94b3;border:0;border-radius:8px;padding:8px 16px;font-size:13px;font-weight:500;cursor:pointer;font-family:inherit;transition:color .15s,background .15s}
.tab-btn:hover{color:#ece8f7}
.tab-btn.active{background:#8a7ee0;color:#14111f;font-weight:600}
.tab-panel{display:none}.tab-panel.active{display:block}
/* Pending-work count on the Inbox tab. Sits inside the button so the number
   travels with the label, and inverts on the active tab so it stays legible
   against the accent fill. */
.tab-btn{display:inline-flex;align-items:center;gap:7px}
.tab-count{display:inline-flex;align-items:center;justify-content:center;min-width:18px;height:18px;padding:0 5px;border-radius:999px;background:#e0c87e;color:#1b1608;font-size:11px;font-weight:700;font-variant-numeric:tabular-nums}
.tab-btn.active .tab-count{background:#14111f;color:#e0c87e}
/* Every per-row action lives in one "Actions" dropdown so rows stay exactly
   one line tall however many actions an account has. Each item is its own
   single-button form, so the menu still works with JS off — it just renders
   as a stack of buttons. */
.nowrap{white-space:nowrap}
.actions-cell{text-align:right;white-space:nowrap}
.menu{position:relative;display:inline-block;text-align:left}
.menu-btn{gap:6px}
.menu-caret{font-size:10px;line-height:1;opacity:.7;transition:transform .15s}
.menu-btn[aria-expanded=true]{border-color:#463d6b;color:#ece8f7}
.menu-btn[aria-expanded=true] .menu-caret{transform:rotate(180deg)}
.menu-pop{position:absolute;right:0;top:calc(100% + 6px);z-index:60;min-width:220px;
  background:#191428;border:1px solid #322a4d;border-radius:11px;padding:5px;
  box-shadow:0 12px 32px rgba(0,0,0,.55);display:flex;flex-direction:column;gap:1px}
/* Beats the UA's [hidden] rule on specificity, so this has to restate it —
   without it every menu on the page renders open. */
.menu-pop[hidden]{display:none}
.menu-pop.menu-pop--up{top:auto;bottom:calc(100% + 6px)}
.menu-form{margin:0;display:block}
.menu-item{display:block;width:100%;text-align:left;background:transparent;border:0;
  border-radius:7px;padding:9px 12px;font:inherit;font-size:13px;color:#cdc7e2;
  cursor:pointer;white-space:nowrap;transition:background .12s,color .12s}
.menu-item:hover{background:#241d3d;color:#ece8f7}
.menu-item:focus-visible{outline:2px solid #8a7ee0;outline-offset:-2px}
.menu-item--danger{color:#e07e7e}
.menu-item--danger:hover{background:rgba(224,126,126,.10);color:#f0a0a0}
.menu-sep{height:1px;background:#2b2444;margin:5px 8px}
/* No JS: show the items inline rather than hiding them behind a dead button. */
.no-js .menu-pop{position:static;display:flex;flex-direction:row;flex-wrap:wrap;
  box-shadow:none;background:transparent;border:0;padding:0;min-width:0}
.no-js .menu-btn,.no-js .menu-sep{display:none}
.no-js .menu-pop[hidden]{display:flex!important}
/* Inbox: one card per request. The reason is the point of the card, so it
   gets the readable measure and the buttons sit under it, destructive one
   first but coloured as the danger it is. */
.inbox-list{display:flex;flex-direction:column;gap:12px}
.inbox-item{background:#12101e;border:1px solid #241e36;border-radius:12px;padding:14px 16px}
.inbox-head{display:flex;align-items:center;gap:10px;flex-wrap:wrap;margin-bottom:10px}
.inbox-from{font-weight:600;font-size:13.5px}
.inbox-when{font-size:12px;margin-left:auto;font-variant-numeric:tabular-nums}
.inbox-reason{color:#cdc7e2;font-size:13.5px;line-height:1.6;white-space:pre-wrap;max-width:70ch;border-left:2px solid #2f2749;padding-left:12px;margin-bottom:14px}
.inbox-actions{display:flex;gap:8px;flex-wrap:wrap;align-items:center;margin:0}
.inbox-actions input[type=text]{flex:1 1 220px;min-width:180px;background:#1a1530;color:#ece8f7;border:1px solid #2d2645;border-radius:9px;padding:7px 12px;font-size:13px;font-family:inherit;outline:none}
.inbox-actions input[type=text]:focus{border-color:#8a7ee0}
.msg-compose h2{margin:0 0 6px;font-size:18px;font-weight:650;letter-spacing:-.015em;text-transform:none;color:#ece8f7}
.msg-help{margin:0 0 24px;color:#aaa3c4;font-size:13px;line-height:1.6;max-width:76ch}
.msg-form{display:flex;flex-direction:column;gap:20px;max-width:920px;margin:0}
.msg-field{min-width:0}
.msg-field-head{display:flex;justify-content:space-between;align-items:baseline;flex-wrap:wrap;gap:4px 12px;margin-bottom:8px}
.msg-field-head label,.msg-audience legend,.msg-picker-label{color:#d9d3eb;font-size:13px;font-weight:600}
.msg-limit{color:#9b94b3;font-size:12px}
.msg-input{display:block;width:100%;min-width:0;background:#110e1c;color:#ece8f7;border:1px solid #39314d;border-radius:10px;padding:12px 14px;font:inherit;font-size:14px;line-height:1.6;transition:border-color .15s,box-shadow .15s}
.msg-input::placeholder{color:#9188a9;opacity:1}
.msg-input:hover{border-color:#554b70}
.msg-input:focus{outline:none;border-color:#a89bf0;box-shadow:0 0 0 3px rgba(168,155,240,.16)}
.msg-body{min-height:190px;resize:vertical}
.msg-audience{border:0;padding:0;margin:0;min-width:0}
.msg-audience legend{padding:0;margin-bottom:9px}
.msg-options{display:flex;flex-wrap:wrap;gap:8px}
.msg-option{display:inline-flex;align-items:center;gap:9px;min-height:42px;padding:9px 14px;border:1px solid #342b48;border-radius:9px;background:#171226;color:#bdb5d3;font-size:13px;cursor:pointer;transition:background .15s,border-color .15s,color .15s}
.msg-option:hover{border-color:#554b70;color:#ece8f7}
.msg-option:has(input:checked){border-color:#7668bc;background:#241c3c;color:#ece8f7}
.msg-option input,.msg-user input{margin:0;accent-color:#a89bf0;flex:none;width:15px;height:15px}
.msg-option:focus-within,.msg-user:focus-within{outline:2px solid #a89bf0;outline-offset:2px}
.msg-picker{background:#110e1c;border:1px solid #30283f;border-radius:11px;padding:16px;margin-top:-8px}
.msg-picker-label{display:block;margin-bottom:9px}
.msg-search{background:#191426;padding:9px 12px;margin-bottom:10px}
.msg-users{display:flex;flex-direction:column;gap:4px;max-height:220px;overflow:auto;padding:3px}
.msg-user{display:flex;align-items:flex-start;gap:10px;padding:8px 9px;border-radius:7px;color:#c5bed9;cursor:pointer;font-size:13px}
.msg-user input{margin-top:3px}
.msg-user span{min-width:0;overflow-wrap:anywhere}
.msg-user:hover,.msg-user:has(input:checked){background:#211a33;color:#ece8f7}
.promo-grid{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:14px 16px}
.promo-duration{display:flex;gap:8px}
.promo-duration input{flex:1;min-width:0}
.promo-duration select{width:auto;flex:none}
select.msg-input{appearance:auto;padding-top:10px;padding-bottom:10px}
@media(max-width:640px){.promo-grid{grid-template-columns:minmax(0,1fr)}}
.msg-footer{border-top:1px solid #2b233d;padding-top:18px}
.msg-footer .msg-send{min-height:42px;padding:10px 18px}
@media(max-width:640px){.card.msg-compose{padding:18px 16px}.msg-help{margin-bottom:20px}.msg-form{gap:18px}.msg-input{padding:11px 12px}.msg-picker{padding:12px}.msg-limit{font-size:11px}}
.empty{color:#8d86a8;font-size:13px;padding:10px 0}
.card{background:#151122;border:1px solid #241e36;border-radius:14px;padding:20px 22px;margin-bottom:18px}
.card.table-card{padding:14px 16px;overflow-x:auto}
.card.users-table-card{overflow:visible}
.users-table{table-layout:fixed}
.users-table th,.users-table td{padding:10px 8px;white-space:normal;overflow-wrap:anywhere}
.users-table th:nth-child(1){width:18%}
.users-table th:nth-child(2){width:8%}
.users-table th:nth-child(3){width:9%}
.users-table th:nth-child(4){width:16%}
.users-table th:nth-child(5){width:20%}
.users-table th:nth-child(6),.users-table th:nth-child(7){width:10%}
.users-table th:nth-child(8){width:9%;text-align:right}
.users-table .meter{display:block;width:100%;max-width:120px;margin:0 0 6px}
@media(max-width:1000px){
  .users-table,.users-table tbody,.users-table tr{display:block}
  .users-table thead{display:none}
  .users-table tr{padding:10px 0;border-bottom:1px solid #262038}
  .users-table tr:last-child{border-bottom:0}
  .users-table td{display:grid;grid-template-columns:90px minmax(0,1fr);gap:12px;border:0;text-align:left;padding:6px 8px}
  .users-table td::before{content:attr(data-label);color:#7f7898;font-size:11px;font-weight:600;text-transform:uppercase}
  .users-table td[data-label=Storage] .muted{grid-column:2}
  .users-table td[data-label="AI usage"] .muted{grid-column:2}
  .users-table .menu{justify-self:start;max-width:100%}
  .users-table .menu-pop{left:0;right:auto;min-width:0;width:min(260px,calc(100vw - 190px))}
  .users-table .menu-item{white-space:normal;overflow-wrap:anywhere}
}
.card.table-card h2{padding:6px 6px 0}
table{border-collapse:collapse;width:100%;font-size:13px}
th{text-align:left;color:#7f7898;font-weight:600;font-size:11px;letter-spacing:.05em;text-transform:uppercase;padding:10px 12px;border-bottom:1px solid #262038;white-space:nowrap}
td{padding:10px 12px;border-bottom:1px solid #1d1830;font-variant-numeric:tabular-nums}
tbody tr:last-child td{border-bottom:0}
tbody tr:hover td{background:#181330}
.muted{color:#9b94b3}
.hint{color:#9b94b3;font-size:13px;margin-bottom:16px}
.badge{display:inline-block;padding:2px 9px;border-radius:999px;font-size:11px;font-weight:600;letter-spacing:.02em}
.badge.ok{background:rgba(126,224,138,.12);color:#7ee08a}
.badge.warn{background:rgba(224,200,126,.12);color:#e0c87e}
.badge.err{background:rgba(224,126,126,.12);color:#e07e7e}
.meter{background:#241f38;border-radius:99px;overflow:hidden;width:120px;height:6px;display:inline-block;vertical-align:middle;margin-right:8px}
.meter>div{background:linear-gradient(90deg,#8a7ee0,#a89bf0);height:100%}
#panel-usage{--ux-bg:#151122;--ux-bg2:#12101e;--ux-bg3:#1a1530;--ux-pop:#191428;--ux-line:#241e36;--ux-line2:#2d2645;--ux-line3:#463d6b;--ux-grid:#201a31;--ux-track:#1f1a31;--ux-tx:#ece8f7;--ux-tx2:#c5bed9;--ux-tx3:#8d86a8;--ux-accent:#8a7ee0;--ux-accent-soft:rgba(138,126,224,.16);--ux-hot:rgba(138,126,224,.10)}
.usage-note{color:#9b94b3;font-size:12px;line-height:1.6;margin:10px 0 0}
.ux-bar{display:flex;align-items:center;justify-content:space-between;gap:12px 20px;flex-wrap:wrap;margin:0 0 16px}
.ux-heading{display:flex;align-items:center;gap:6px 12px;flex-wrap:wrap;min-width:0}
.ux-scope{font-size:20px;font-weight:700;letter-spacing:-.015em;text-transform:none;color:var(--ux-tx);margin:0;overflow-wrap:anywhere;min-width:0}
.ux-status{margin:0;font-size:12px;color:var(--ux-tx3);font-variant-numeric:tabular-nums}
.ux-clear{background:var(--ux-bg3);border:1px solid var(--ux-line2);color:var(--ux-tx2);border-radius:999px;padding:3px 11px;font:inherit;font-size:12px;cursor:pointer;transition:border-color .15s,color .15s}
.ux-clear:hover{color:var(--ux-tx);border-color:var(--ux-line3)}
.ux-clear:focus-visible{outline:2px solid var(--ux-accent);outline-offset:2px}
.ux-clear[hidden]{display:none}
.ux-filters{display:flex;align-items:center;gap:8px;flex-wrap:wrap}
.ux-filters .btn-sm{height:34px;padding:0 12px}
.ux-range button{min-width:42px}
.ux-user{position:relative}
.ux-search{display:block;width:230px;max-width:100%;height:34px;background:var(--ux-bg3);color:var(--ux-tx);border:1px solid var(--ux-line2);border-radius:9px;padding:0 11px;font:inherit;font-size:12.5px;transition:border-color .15s,box-shadow .15s}
.ux-search::placeholder{color:#8a83a3;opacity:1}
.ux-search:hover{border-color:var(--ux-line3)}
.ux-search:focus{outline:none;border-color:var(--ux-accent);box-shadow:0 0 0 3px var(--ux-accent-soft)}
.ux-pop{position:absolute;right:0;top:calc(100% + 6px);z-index:70;width:min(340px,calc(100vw - 32px));background:var(--ux-pop);border:1px solid #322a4d;border-radius:11px;padding:5px;box-shadow:0 12px 32px rgba(0,0,0,.55)}
.ux-pop[hidden]{display:none}
.usage-picker{display:flex;flex-direction:column;gap:1px;max-height:300px;overflow-y:auto}
.ux-opt{display:flex;align-items:center;justify-content:space-between;gap:10px;width:100%;text-align:left;background:transparent;border:0;border-radius:7px;padding:8px 10px;font:inherit;font-size:13px;color:#cdc7e2;cursor:pointer;overflow-wrap:anywhere}
.ux-opt:hover,.ux-opt:focus-visible{background:#241d3d;color:var(--ux-tx);outline:none}
.ux-opt[aria-pressed=true]{color:var(--ux-tx);background:var(--ux-accent-soft)}
.ux-opt[aria-pressed=true]::after{content:'\2713';color:var(--ux-accent);flex:none}
.ux-pop .empty{padding:8px 10px}
.ux-more{font-size:11.5px;color:var(--ux-tx3);padding:6px 10px 3px}
.ux-more[hidden]{display:none}
.ux-sr{position:absolute;width:1px;height:1px;overflow:hidden;clip:rect(0 0 0 0);clip-path:inset(50%);white-space:nowrap}
.ux-cards{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:14px}
@media(max-width:1000px){.ux-cards{grid-template-columns:1fr}}
.ux-card{background:var(--ux-bg);border:1px solid var(--ux-line);border-radius:14px;padding:16px 18px 14px;min-width:0;display:flex;flex-direction:column;transition:border-color .15s}
.ux-card:hover{border-color:#2f2748}
.ux-card-head{display:flex;align-items:center;justify-content:space-between;gap:8px;min-height:22px}
.ux-card-label{font-size:13px;font-weight:600;color:var(--ux-tx2)}
.ux-delta{display:inline-flex;align-items:center;gap:3px;font-size:11.5px;font-weight:600;padding:2px 8px;border-radius:999px;font-variant-numeric:tabular-nums;background:#1f1a31;color:var(--ux-tx2);white-space:nowrap}
.ux-delta.up{background:rgba(138,126,224,.16);color:#c3bbf7}
.ux-delta.down{background:rgba(126,196,224,.12);color:#9fd2e6}
.ux-delta[hidden]{display:none}
.ux-card-value{font-size:30px;font-weight:700;letter-spacing:-.025em;color:var(--ux-tx);font-variant-numeric:tabular-nums;line-height:1.2;margin-top:4px}
.ux-card-sub{font-size:12px;color:var(--ux-tx3);margin-top:2px;min-height:18px;font-variant-numeric:tabular-nums}
.ux-chart{margin-top:14px;display:grid;grid-template-columns:auto minmax(0,1fr);column-gap:8px}
.ux-y{position:relative;min-width:30px;height:128px;font-size:10.5px;color:var(--ux-tx3);font-variant-numeric:tabular-nums}
.ux-y span{position:absolute;right:0;transform:translateY(50%);white-space:nowrap;line-height:1}
.ux-plot{position:relative;height:128px;display:flex;align-items:flex-end;gap:2px;min-width:0}
.ux-gl{position:absolute;left:0;right:0;height:0;border-top:1px solid var(--ux-grid);pointer-events:none}
.ux-gl.base{border-top-color:#2c2542}
.ux-col{flex:1 1 0;height:100%;display:flex;align-items:flex-end;justify-content:center;border-radius:4px;outline:none;min-width:0;position:relative;z-index:1;cursor:default}
.ux-col:hover,.ux-col.is-hot,.ux-col:focus-visible{background:var(--ux-hot)}
.ux-col:focus-visible{box-shadow:0 0 0 2px var(--ux-accent)}
.ux-stack{width:100%;max-width:26px;display:flex;flex-direction:column-reverse;border-radius:3px 3px 1px 1px;overflow:hidden}
.ux-stack>span{display:block;min-height:1px;transition:opacity .15s}
.ux-x{grid-column:2;display:flex;justify-content:space-between;gap:8px;font-size:10.5px;color:var(--ux-tx3);margin-top:7px;font-variant-numeric:tabular-nums;white-space:nowrap}
.ux-chart-empty{position:absolute;inset:0;display:flex;align-items:center;justify-content:center;text-align:center;font-size:12px;color:var(--ux-tx3);pointer-events:none;z-index:2;padding:0 12px}
.ux-cards.ux-focus .ux-stack>span{opacity:.16}
.ux-cards.ux-focus .ux-stack>span.is-on{opacity:1}
.ux-card.is-loading .ux-card-value{color:#4a4263}
.ux-legend{display:flex;flex-wrap:wrap;gap:6px;margin:12px 0 18px}
.ux-legend:empty{display:none}
.ux-chip{display:inline-flex;align-items:center;gap:7px;padding:4px 10px;border-radius:999px;background:var(--ux-bg);border:1px solid var(--ux-line);font:inherit;font-size:12px;color:var(--ux-tx2);max-width:100%;cursor:default;transition:border-color .15s,color .15s}
.ux-chip:hover,.ux-chip:focus-visible{border-color:var(--ux-line3);color:var(--ux-tx);outline:none}
.ux-chip>span:last-child{overflow:hidden;text-overflow:ellipsis;white-space:nowrap;min-width:0}
.ux-dot{width:8px;height:8px;border-radius:50%;flex:none;display:inline-block}
.card.ux-card-flat{padding:16px 18px}
.ux-sec-head{display:flex;align-items:baseline;justify-content:space-between;gap:4px 12px;margin-bottom:10px;flex-wrap:wrap}
.ux-sec-head h3{margin:0;font-size:14.5px;font-weight:650;color:var(--ux-tx);letter-spacing:-.005em}
.ux-sub{font-size:12px;color:var(--ux-tx3)}
.ux-scroll{overflow-x:auto;margin:0 -18px;padding:0 18px}
.ux-table{min-width:680px}
.ux-table th{padding:8px 10px;border-bottom:1px solid var(--ux-line)}
.ux-table td{padding:10px;border-bottom:1px solid #1b1629;vertical-align:middle}
.ux-table th.num,.ux-table td.num{text-align:right}
.ux-table th button{background:none;border:0;padding:0;font:inherit;color:inherit;letter-spacing:inherit;text-transform:inherit;cursor:pointer;display:inline-flex;align-items:center;gap:4px}
.ux-table th button:hover{color:var(--ux-tx)}
.ux-table th button:focus-visible{outline:2px solid var(--ux-accent);outline-offset:2px;border-radius:3px}
.ux-table th[aria-sort=ascending],.ux-table th[aria-sort=descending]{color:var(--ux-tx2)}
.ux-table th[aria-sort=ascending] button::after{content:'\2191'}
.ux-table th[aria-sort=descending] button::after{content:'\2193'}
.ux-table td.num{font-variant-numeric:tabular-nums;color:var(--ux-tx2);white-space:nowrap}
.ux-table td.ux-strong{color:var(--ux-tx)}
.ux-share-h{width:22%}
.ux-model{display:flex;align-items:center;gap:10px;min-width:0}
.ux-model-name{font-family:ui-monospace,SFMono-Regular,Menlo,Consolas,monospace;font-size:12.5px;color:var(--ux-tx);overflow-wrap:anywhere}
.ux-model-sub{font-size:11.5px;color:var(--ux-tx3);margin-top:1px;overflow-wrap:anywhere}
.ux-share{display:flex;align-items:center;gap:10px;min-width:130px}
.ux-share-track{flex:1;height:6px;border-radius:3px;background:var(--ux-track);overflow:hidden}
.ux-share-track>span{display:block;height:100%;border-radius:3px}
.ux-share-n{font-size:12px;color:var(--ux-tx2);min-width:42px;text-align:right;font-variant-numeric:tabular-nums}
.ux-provider{color:var(--ux-tx2);white-space:nowrap}
.ux-log td{font-size:12.5px}
.ux-time{color:var(--ux-tx2);white-space:nowrap;font-variant-numeric:tabular-nums}
.ux-time small{display:block;color:var(--ux-tx3);font-size:11px}
.ux-acct{background:none;border:0;padding:0;font:inherit;color:var(--ux-tx);cursor:pointer;text-align:left;overflow-wrap:anywhere}
.ux-acct:hover{color:#b9b0f5;text-decoration:underline}
.ux-acct:focus-visible{outline:2px solid var(--ux-accent);outline-offset:2px;border-radius:3px}
.ux-table td.ux-feat{white-space:nowrap;color:var(--ux-tx2)}
.ux-show-more{display:flex;margin:12px auto 0}
.ux-show-more[hidden]{display:none}
.ux-empty-row td{color:var(--ux-tx3);text-align:center;padding:26px 10px}
.ux-grid{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:18px;margin-bottom:18px}
.ux-grid>.card{margin-bottom:0;min-width:0}
.ux-grid>.card[hidden]{display:none}
.ux-grid:has(>.card[hidden]){grid-template-columns:1fr}
@media(max-width:860px){.ux-grid{grid-template-columns:1fr}}
#panel-usage .section-label{margin-top:30px}
.ux-tracking{margin:0 0 16px}
.ukpis{display:grid;grid-template-columns:repeat(auto-fit,minmax(260px,1fr));gap:14px;margin:0 0 10px}
.ukpi{background:var(--ux-bg);border:1px solid var(--ux-line);border-radius:14px;padding:16px 18px;display:flex;flex-direction:column;gap:4px;min-width:0}
.ukpi-l{font-size:13px;font-weight:600;color:var(--ux-tx2)}
.ukpi-n{font-size:26px;font-weight:700;letter-spacing:-.02em;font-variant-numeric:tabular-nums;color:#ece8f7}
.ukpi-sub{font-size:12px;color:#c5bed9;font-variant-numeric:tabular-nums}
.ukpi-foot{font-size:11.5px;color:#8d86a8;font-variant-numeric:tabular-nums;margin-top:2px}
.umeter{display:flex;gap:2px;height:8px;background:#241f38;border-radius:4px;overflow:hidden;margin-top:8px}
.umeter>span{display:block;height:100%}
.useg{display:inline-flex;gap:2px;background:#12101e;border:1px solid #262038;border-radius:9px;padding:3px}
.useg button{background:transparent;border:0;color:#9b94b3;font:inherit;font-size:12px;font-weight:500;padding:5px 11px;border-radius:6px;cursor:pointer}
.useg button:hover{color:#ece8f7}
.useg button[aria-pressed=true]{background:#2b2444;color:#ece8f7}
.useg button:focus-visible{outline:2px solid #8a7ee0;outline-offset:1px}
.ukey{display:inline-block;width:9px;height:9px;border-radius:3px;margin-right:7px;vertical-align:0;flex:none}
.hbars{display:flex;flex-direction:column;gap:6px}
.hbar{display:block;text-align:left;background:transparent;border:0;border-radius:8px;padding:6px 8px;margin:0 -8px;width:calc(100% + 16px);font:inherit;color:inherit;cursor:default;outline:none}
button.hbar{cursor:pointer}
.hbar:hover,.hbar:focus-visible{background:rgba(138,126,224,.08)}
.hbar:focus-visible{box-shadow:0 0 0 2px #8a7ee0}
.hbar-head{display:flex;justify-content:space-between;gap:12px;font-size:12.5px;margin-bottom:5px}
.hbar-label{color:#ece8f7;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;min-width:0;display:flex;align-items:center}
.hbar-value{color:#c5bed9;font-variant-numeric:tabular-nums;white-space:nowrap}
.hbar-track{height:8px;background:#1f1a31;border-radius:4px}
.hbar-track>span{display:block;height:100%;border-radius:0 4px 4px 0}
.card.udetails{padding:0}
.udetails>summary{cursor:pointer;padding:14px 18px;font-weight:600;font-size:14px;list-style:none;display:flex;align-items:center;gap:10px}
.udetails>summary::-webkit-details-marker{display:none}
.udetails>summary::before{content:'\25B8';color:#8d86a8;font-size:12px;transition:transform .15s}
.udetails[open]>summary::before{transform:rotate(90deg)}
.udetails>summary .usage-note{margin:0;font-weight:400}
.card.udetails[open]{padding-bottom:12px}
.udetails>p,.udetails>table{margin-left:16px;margin-right:16px}
.udetails>table{width:calc(100% - 32px)}
.udetails>p{margin-top:0;margin-bottom:10px}
.utip{position:fixed;z-index:200;pointer-events:none;background:#0f0c19;border:1px solid #352d55;border-radius:9px;padding:8px 11px;font-size:12px;line-height:1.55;color:#ece8f7;white-space:pre-line;max-width:320px;box-shadow:0 8px 24px rgba(0,0,0,.45);font-variant-numeric:tabular-nums}
.utip[hidden]{display:none}
.utip-h{font-weight:650;margin-bottom:4px;white-space:nowrap}
.utip-row{display:flex;align-items:center;gap:8px;white-space:nowrap}
.utip-row>span:nth-child(2){flex:1;min-width:0;overflow:hidden;text-overflow:ellipsis;color:#c5bed9;max-width:200px}
.utip-row>b{font-weight:600;margin-left:12px}
.utip-row.total{border-bottom:1px solid #2a2342;padding-bottom:4px;margin-bottom:4px}
.utip-row.total>span:nth-child(2){color:#ece8f7}
.utip-foot{color:#8d86a8;margin-top:4px;white-space:nowrap}
.btn{display:inline-flex;align-items:center;justify-content:center;border-radius:9px;padding:8px 16px;font-size:13px;font-weight:600;cursor:pointer;text-decoration:none;font-family:inherit;border:1px solid transparent;transition:background .15s,border-color .15s,color .15s}
.btn-primary{background:#8a7ee0;color:#14111f}
.btn-primary:hover{background:#9c91ec}
.btn-primary:disabled{opacity:.5;cursor:not-allowed}
.btn-ghost{background:#1c1730;color:#b4addc;border-color:#2d2645;font-weight:500}
.btn-ghost:hover{border-color:#463d6b;color:#ece8f7}
.btn-danger{background:transparent;color:#e07e7e;border-color:#443030}
.btn-danger:hover{background:rgba(224,126,126,.08)}
.btn-sm{padding:4px 12px;font-size:12px;border-radius:7px}
.btn:focus-visible,.tab-btn:focus-visible,.range-btn:focus-visible{outline:2px solid #8a7ee0;outline-offset:2px}
.product-form{display:flex;gap:10px;flex-wrap:wrap;align-items:center;margin-bottom:18px}
.product-form select,.product-form input{background:#1a1530;color:#ece8f7;border:1px solid #2d2645;border-radius:9px;padding:8px 12px;font-size:13px;font-family:inherit;outline:none}
.product-form select:focus,.product-form input:focus{border-color:#8a7ee0}
.range-tabs{display:inline-flex;gap:4px;background:#161225;border:1px solid #262038;border-radius:10px;padding:4px;margin-bottom:18px}
.range-btn{background:transparent;color:#9b94b3;border:0;border-radius:7px;padding:6px 12px;font-size:12px;font-weight:500;cursor:pointer;font-family:inherit;transition:color .15s,background .15s}
.range-btn:hover{color:#ece8f7}
.range-btn.active{background:#8a7ee0;color:#14111f;font-weight:600}
.metrics-grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(440px,1fr));gap:14px}
@media (max-width:960px){.metrics-grid{grid-template-columns:1fr}}
/* Four maintenance cards, each "button + status + output". Their natural
   heights differ wildly (a deploy log is 20x a one-line status), so this is
   a 2-col grid of equal-height cards with every output box capped and
   scrolling internally — an auto-fit 3-col grid left one card stranded on a
   second row and the tall deploy log punched a hole through the first. */
.maint-grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(400px,1fr));gap:18px}
.maint-grid + .card{margin-top:18px}
.maint-grid .card{margin-bottom:0;display:flex;flex-direction:column;min-width:0}
.maint-grid .card h2{margin-bottom:8px}
/* Collapsed to one line by default; click to read the rest. */
.maint-desc{color:#8d86a8;font-size:12px;line-height:1.4;margin:0 0 10px;max-width:62ch;cursor:pointer;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.maint-desc.open{white-space:normal;overflow:visible;line-height:1.55}
.maint-desc strong{color:#b4addc;font-weight:600}
.maint-actions{display:flex;gap:10px;flex-wrap:wrap;align-items:center;margin-bottom:14px}
/* Reserves its line so an arriving status message doesn't shift the card. */
.maint-status{font-size:13px;color:#9b94b3;line-height:1.5;min-height:20px}
/* Both output kinds — the sync tables and the deploy/update logs — render as
   the same inset panel, so the four cards read as one family. */
.maint-out{margin-top:14px;max-height:220px;overflow:auto;background:#12101e;border:1px solid #241e36;border-radius:10px}
.maint-grid pre.log{margin-top:14px;max-height:220px}
@media (max-width:900px){.maint-grid{grid-template-columns:1fr}}
.metric-card{background:#151122;border:1px solid #241e36;border-radius:14px;padding:16px 18px;position:relative;cursor:pointer;transition:border-color .15s}
.metric-card:hover{border-color:#3a3160}
.metric-card::after{content:'Details \203A';position:absolute;right:18px;bottom:17px;font-size:11px;color:#6f688a;transition:color .15s}
.metric-card:hover::after{color:#b4addc}
.proc-dialog{background:#151122;color:#ece8f7;border:1px solid #2d2645;border-radius:16px;padding:0;width:min(980px,calc(100vw - 32px));max-height:calc(100dvh - 32px);box-shadow:0 24px 64px rgba(0,0,0,.6);color-scheme:dark}
.proc-dialog[open]{display:flex;flex-direction:column}
.proc-dialog::backdrop{background:rgba(8,6,16,.62);backdrop-filter:blur(3px)}
.proc-head{display:flex;align-items:center;gap:14px;padding:16px 20px;border-bottom:1px solid #241e36}
.proc-head h2{margin:0;font-size:16px}
.proc-live{font-size:12px;color:#8d86a8;flex:1}
.proc-group{font-size:12px;color:#9b94b3;display:flex;align-items:center;gap:6px;cursor:pointer}
.proc-close{background:transparent;border:0;color:#9b94b3;font-size:22px;line-height:1;cursor:pointer;padding:2px 6px;border-radius:6px}
.proc-close:hover{color:#ece8f7;background:#241e36}
.proc-body{padding:16px 20px 20px;overflow:auto}
.proc-states{display:flex;height:12px;border-radius:6px;overflow:hidden;background:#241e36;margin-bottom:8px}
.proc-states span{display:block;height:100%}
.proc-legend{display:flex;flex-wrap:wrap;gap:6px 16px;font-size:12px;color:#9b94b3;margin-bottom:16px;font-variant-numeric:tabular-nums}
.proc-legend i{display:inline-block;width:9px;height:9px;border-radius:2px;margin-right:6px;vertical-align:0}
.proc-table{width:100%;border-collapse:collapse;font-size:13px;font-variant-numeric:tabular-nums}
.proc-table th{text-align:left;font-size:11px;font-weight:500;letter-spacing:.04em;text-transform:uppercase;color:#8d86a8;padding:6px 8px;border-bottom:1px solid #241e36}
.proc-table td{padding:8px;border-bottom:1px solid #1e1930;vertical-align:top}
.proc-table td.n{text-align:right;white-space:nowrap}
.proc-table th.n{text-align:right}
.proc-name{font-weight:600}
.proc-desc{color:#b4addc;font-size:12px;margin-top:2px}
.proc-cmd{color:#6f688a;font-size:11px;margin-top:3px;font-family:ui-monospace,Consolas,monospace;word-break:break-all;max-width:560px}
.proc-bar{height:4px;border-radius:2px;background:#8a7ee0;margin-top:5px;min-width:1px}
.proc-section{font-size:12px;color:#8d86a8;text-transform:uppercase;letter-spacing:.05em;margin:18px 0 6px}
.metric-title{font-size:11px;letter-spacing:.05em;text-transform:uppercase;color:#8d86a8;margin-bottom:10px;display:flex;align-items:center;justify-content:space-between;gap:8px}
.metric-title .legend{display:inline-flex;gap:10px;text-transform:none;letter-spacing:0}
.metric-title .k.accent{color:#8a7ee0}
.metric-title .k.green{color:#7ee08a}
.metric-value{font-size:15px;font-weight:600;margin-top:10px;font-variant-numeric:tabular-nums}
canvas{display:block;width:100%;height:170px;cursor:crosshair}
.chart-tip{position:fixed;pointer-events:none;background:#1e1834;border:1px solid #352c55;border-radius:8px;padding:6px 10px;font-size:12px;line-height:1.6;color:#ece8f7;z-index:100;display:none;box-shadow:0 6px 20px rgba(0,0,0,.45);font-variant-numeric:tabular-nums;white-space:nowrap}
.chart-tip .t{color:#8d86a8;font-size:11px}
.storage-wrap{display:flex;gap:24px;align-items:center;flex-wrap:wrap}
.storage-chart-box{flex:0 0 220px;width:220px;height:220px;display:flex;align-items:center;justify-content:center}
#storageChart{width:220px;height:220px;max-width:220px;max-height:220px;cursor:default}
.storage-legend{display:flex;flex-direction:column;gap:7px;min-width:220px;flex:1}
.storage-legend-item{display:flex;align-items:center;gap:8px;font-size:13px;line-height:1.4}
.storage-legend-swatch{width:12px;height:12px;border-radius:3px;flex-shrink:0;display:inline-block}
.storage-legend-label{flex:1;color:#ece8f7}
.storage-legend-value{color:#9b94b3;font-variant-numeric:tabular-nums;white-space:nowrap}
.storage-legend-pct{color:#6f688a;font-size:11px;min-width:38px;text-align:right}
@media (max-width:640px){.storage-wrap{flex-direction:column;align-items:flex-start}.storage-legend{width:100%}}
pre.log{background:#12101e;border:1px solid #241e36;border-radius:12px;padding:16px;font-size:12px;line-height:1.55;max-height:400px;overflow:auto;white-space:pre-wrap;word-break:break-all;color:#b9b2d4;margin:0}
@media (max-width:640px){.wrap{padding:24px 16px 48px}.card{padding:16px}}
''';

  /// Drives the per-row "Actions" dropdowns on the Users tab: one open at a
  /// time, closed by Escape or a click outside, flipped above the button when
  /// there isn't room below (the last rows of a long table).
  ///
  /// Removing `no-js` from the body is the first thing it does — without it
  /// the stylesheet renders each menu's items inline instead, so the actions
  /// are never stranded behind a button that cannot open.
  static const _adminMenuScript = r'''
// Confirm, then collect the note the user will be shown, into the form's
// hidden `reason` field. Cancelling either step abandons the action.
window.lumaAskReason = function (form, message) {
  if (!confirm(message)) return false;
  var reason = prompt('Reason to show them (optional):', '');
  if (reason === null) return false;
  var input = form.querySelector('input[name=reason]');
  if (input) input.value = reason;
  return true;
};

// How much Lumina to give, into the form's hidden `amount` field.
window.lumaAskLumina = function (form) {
  var email = form.querySelector('input[name=email]').value;
  var answer = prompt('How much Lumina for ' + email +
      '? A negative number takes it back.', '500');
  if (answer === null) return false;
  var amount = answer.trim();
  if (!/^-?\d+$/.test(amount) || Number(amount) === 0) {
    alert('Enter a whole number.');
    return false;
  }
  form.querySelector('input[name=amount]').value = amount;
  return true;
};

(function () {
  document.body.classList.remove('no-js');
  var open = null;

  function close() {
    if (!open) return;
    open.pop.hidden = true;
    open.pop.classList.remove('menu-pop--up');
    open.btn.setAttribute('aria-expanded', 'false');
    open = null;
  }

  function openMenu(btn, pop) {
    close();
    pop.hidden = false;
    btn.setAttribute('aria-expanded', 'true');
    open = { btn: btn, pop: pop };
    // Flip upward when the menu would run off the bottom of the window.
    var room = window.innerHeight - btn.getBoundingClientRect().bottom;
    if (room < pop.offsetHeight + 16) pop.classList.add('menu-pop--up');
  }

  document.querySelectorAll('.menu').forEach(function (menu) {
    var btn = menu.querySelector('.menu-btn');
    var pop = menu.querySelector('.menu-pop');
    if (!btn || !pop) return;
    btn.addEventListener('click', function (e) {
      e.stopPropagation();
      if (open && open.btn === btn) close(); else openMenu(btn, pop);
    });
    pop.addEventListener('keydown', function (e) {
      if (e.key !== 'ArrowDown' && e.key !== 'ArrowUp') return;
      e.preventDefault();
      var items = Array.prototype.slice.call(pop.querySelectorAll('.menu-item'));
      var at = items.indexOf(document.activeElement);
      var next = e.key === 'ArrowDown' ? at + 1 : at - 1;
      if (next < 0) next = items.length - 1;
      if (next >= items.length) next = 0;
      if (items[next]) items[next].focus();
    });
  });

  document.addEventListener('click', close);
  document.addEventListener('click', function (e) {
    var d = e.target.closest && e.target.closest('.maint-desc');
    if (d && !e.target.closest('a')) d.classList.toggle('open');
  });
  document.addEventListener('keydown', function (e) {
    if (e.key !== 'Enter' && e.key !== ' ') return;
    var d = e.target.classList && e.target.classList.contains('maint-desc') ? e.target : null;
    if (!d) return;
    e.preventDefault();
    d.classList.toggle('open');
  });
  // The Assistant tab's jump links: mark the section in view.
  var subLinks = document.querySelectorAll('.subnav a');
  // Scroll without touching the hash: it holds the open tab.
  subLinks.forEach(function (a) {
    a.addEventListener('click', function (e) {
      var target = document.querySelector(a.getAttribute('href'));
      if (!target) return;
      e.preventDefault();
      target.scrollIntoView({ block: 'start' });
      var focusable = target.querySelector('h2');
      if (focusable) { focusable.tabIndex = -1; focusable.focus({ preventScroll: true }); }
    });
  });
  if (subLinks.length && 'IntersectionObserver' in window) {
    var seen = new IntersectionObserver(function (entries) {
      entries.forEach(function (en) {
        if (!en.isIntersecting) return;
        subLinks.forEach(function (a) {
          a.classList.toggle('on', a.getAttribute('href') === '#' + en.target.id);
        });
      });
    }, { rootMargin: '-80px 0px -60% 0px' });
    document.querySelectorAll('.ai-sec').forEach(function (s) { seen.observe(s); });
  }
  document.addEventListener('keydown', function (e) {
    if (e.key !== 'Escape' || !open) return;
    var btn = open.btn;
    close();
    btn.focus();
  });
  // A menu left hanging over a panel the user just switched away from would
  // float on top of the new one.
  document.querySelectorAll('.tab-btn').forEach(function (b) {
    b.addEventListener('click', close);
  });
})();
''';

  static const _adminUsagePanel = '''
<div class="tab-panel" id="panel-usage">
  <div class="ux-bar">
    <div class="ux-heading">
      <h2 id="usageScope" class="ux-scope">All users</h2>
      <button id="usageClear" type="button" class="ux-clear" hidden aria-label="Show all users">All users ×</button>
      <p id="usageStatus" class="ux-status" role="status">Loading usage…</p>
    </div>
    <div class="ux-filters">
      <div class="useg ux-range" id="usageRange" role="group" aria-label="Time range">
        <button type="button" data-range="24h" aria-pressed="false">24h</button>
        <button type="button" data-range="7d" aria-pressed="false">7d</button>
        <button type="button" data-range="30d" aria-pressed="true">30d</button>
      </div>
      <div class="ux-user" id="usageUser">
        <label for="usageSearch" class="ux-sr">Search users by email</label>
        <input id="usageSearch" class="ux-search" type="search" placeholder="Filter by user…" autocomplete="off" aria-controls="usagePicker">
        <div class="ux-pop" id="usagePop" hidden>
          <div id="usagePicker" class="usage-picker" aria-label="Choose a user"></div>
          <div id="usageSearchEmpty" class="empty" hidden>No matching users.</div>
          <div id="usagePickerMore" class="ux-more" hidden></div>
        </div>
      </div>
      <button id="usageRefresh" type="button" class="btn btn-ghost btn-sm">Refresh</button>
    </div>
  </div>
  <div id="usageCards" class="ux-cards" aria-live="polite"></div>
  <div id="usageLegend" class="ux-legend"></div>
  <div class="card ux-card-flat">
    <div class="ux-sec-head">
      <h3>Models</h3>
      <span class="ux-sub" id="usageModelsNote">Last 30 days</span>
    </div>
    <div class="ux-scroll">
      <table class="ux-table" id="usageModelsTable">
        <thead><tr>
          <th data-sort="model" aria-sort="none"><button type="button">Model</button></th>
          <th data-sort="provider" aria-sort="none"><button type="button">Provider</button></th>
          <th data-sort="calls" aria-sort="none" class="num"><button type="button">Requests</button></th>
          <th data-sort="inputTokens" aria-sort="none" class="num"><button type="button">Prompt</button></th>
          <th data-sort="outputTokens" aria-sort="none" class="num"><button type="button">Completion</button></th>
          <th data-sort="costUsd" aria-sort="none" class="num"><button type="button">Cost</button></th>
          <th data-sort="tokens" aria-sort="descending" class="ux-share-h"><button type="button">Share of tokens</button></th>
        </tr></thead>
        <tbody id="usageModelsRows"></tbody>
      </table>
    </div>
  </div>
  <div class="ux-grid">
    <div class="card ux-card-flat">
      <div class="ux-sec-head"><h3>By feature</h3><span class="ux-sub" id="usageFeaturesNote">Tokens · last 30 days</span></div>
      <div id="usageByFeature" class="hbars"></div>
    </div>
    <div class="card ux-card-flat" data-all-users>
      <div class="ux-sec-head"><h3>Top accounts by AI tokens</h3><span class="ux-sub" id="usageTopAiNote">Click to open</span></div>
      <div id="usageTopAi" class="hbars"></div>
    </div>
  </div>
  <div class="card ux-card-flat">
    <div class="ux-sec-head">
      <h3>Recent activity</h3>
      <span class="ux-sub" id="usageRecentNote">Latest requests</span>
    </div>
    <div class="ux-scroll">
      <table class="ux-table ux-log">
        <thead><tr><th>Time</th><th>Account</th><th>Feature</th><th>Model</th><th class="num">Tokens in</th><th class="num">Tokens out</th><th class="num">Cost</th></tr></thead>
        <tbody id="usageAiRecent"></tbody>
      </table>
    </div>
    <button id="usageRecentMore" type="button" class="btn btn-ghost btn-sm ux-show-more" hidden></button>
  </div>
  <div class="section-label"><span>Storage &amp; transfer</span><span class="section-note" id="usageAccount"></span></div>
  <div id="usageKpis" class="ukpis"></div>
  <p id="usageTracking" class="usage-note ux-tracking"></p>
  <div class="ux-grid">
    <div class="card ux-card-flat">
      <div class="ux-sec-head"><h3>Storage by collection</h3></div>
      <div id="usageByCollection" class="hbars"></div>
    </div>
    <div class="card ux-card-flat" data-all-users>
      <div class="ux-sec-head"><h3>Top accounts by storage</h3><span class="ux-sub">Click to open</span></div>
      <div id="usageTopStorage" class="hbars"></div>
    </div>
  </div>
  <details class="card table-card udetails">
    <summary>AI usage on your API keys <span class="usage-note">all time, by feature</span></summary>
    <p class="usage-note">Every Assistant, Picture, AI Detector and Luma Support request the server answered with your keys. On-device models are not included.</p>
    <table>
      <thead><tr><th>Feature</th><th>Provider</th><th>Model</th><th>Requests</th><th>Input tokens</th><th>Output tokens</th><th>Total tokens</th><th>Last 7 days</th><th>Cost</th><th>Last used</th></tr></thead>
      <tbody id="usageAiModels"></tbody>
    </table>
  </details>
  <details class="card table-card udetails">
    <summary>Storage by collection <span class="usage-note">full table</span></summary>
    <table>
      <thead><tr><th>Collection</th><th>Storage used</th><th>Share</th><th>Accounts</th><th>Last updated</th></tr></thead>
      <tbody id="usageCollections"></tbody>
    </table>
  </details>
  <p class="usage-note">AI usage is logged per request from when this tracking was added, kept for 180 days; the charts cover up to 30 days (24h is per UTC hour, longer ranges per UTC day). Storage covers encrypted sync collections and their plan quota. App transfer estimates authenticated API payloads before compression. Streamed bodies, headers, TLS, WebSockets and other device traffic are excluded.</p>
  <div id="usageTip" class="utip" role="tooltip" hidden></div>
  <noscript><p class="empty">Enable JavaScript to search users and view usage.</p></noscript>
</div>
''';

  static const _adminUsageScript = r'''
(function () {
  const panel = document.getElementById('panel-usage');
  if (!panel) return;
  const $ = id => document.getElementById(id);
  const search = $('usageSearch');
  const picker = $('usagePicker');
  const pop = $('usagePop');
  const userBox = $('usageUser');
  const pickerMore = $('usagePickerMore');
  const empty = $('usageSearchEmpty');
  const scope = $('usageScope');
  const clearScope = $('usageClear');
  const status = $('usageStatus');
  const cards = $('usageCards');
  const legend = $('usageLegend');
  const kpis = $('usageKpis');
  const account = $('usageAccount');
  const tracking = $('usageTracking');
  const collectionsBody = $('usageCollections');
  const aiModelsBody = $('usageAiModels');
  const aiRecentBody = $('usageAiRecent');
  const modelsBody = $('usageModelsRows');
  const modelsTable = $('usageModelsTable');
  const refresh = $('usageRefresh');
  const tip = $('usageTip');
  const DAYS = 30;
  const HOURS = 48;
  const DAY_MS = 86400000;
  const HOUR_MS = 3600000;
  const TOP_MODELS = 8;
  const PICKER_LIMIT = 60;
  const RECENT_LIMIT = 50;
  const RECENT_FOLDED = 12;
  const RANGES = {
    '24h': { title: 'Last 24 hours', long: 'last 24 hours', prev: 'previous 24h' },
    '7d': { title: 'Last 7 days', long: 'last 7 days', prev: 'previous 7d' },
    '30d': { title: 'Last 30 days', long: 'last 30 days', prev: 'previous 30d' },
  };
  // Fixed categorical order (validated for CVD on the dashboard's dark
  // surface). Models take these by their rank over the last 30 days, so a
  // model keeps its colour when the range changes; a feature keeps its own
  // colour whichever user is shown.
  const PALETTE = ['#3987e5', '#d95926', '#199e70', '#c98500', '#d55181', '#008300', '#9085e9', '#e66767'];
  const OTHER = '#6f688a';
  const knownFeatures = ['Assistant · Aurora', 'Assistant · Nebula', 'Assistant · Pulsar', 'Picture',
    'AI Detector', 'Book reviewer', 'Classroom', 'Luma Support'];
  const featureColors = new Map(knownFeatures.map((f, i) => [f, PALETTE[i]]));
  function featureColor(feature) {
    if (featureColors.has(feature)) return featureColors.get(feature);
    return OTHER;
  }
  // Server object names are the app's sync ids. Some carry a random id per
  // device or file (aiu_<device>, cf_<file>_<chunk>), which means nothing to
  // a person, so those are grouped under one readable name.
  const collectionNames = {
    settings: 'Settings', notes: 'Notes', finance: 'Finance', calendar: 'Calendar',
    bulletin_board: 'Bulletin board', qr_codes: 'QR codes', card_wallet: 'Card wallet',
    errands: 'Errands', data_management: 'Data management', mood_journal: 'Mood journal',
    ai_usage: 'AI Usage (agents & library)', school: 'School', mind_map: 'Mind maps',
    whiteboard: 'Whiteboards', storymaker: 'Stories', text_library: 'Text library', price_tracker: 'Price tracker', wifi_speed_test: 'Wi-Fi speed test',
    groceries: 'Groceries', airline_tycoon: 'Airline Tycoon',
    airline_tycoon_airport_v2: 'Airline Tycoon (airport mode)', passwords: 'Passwords',
    assistant_memory: 'Assistant memory', cloud_files_index: 'Cloud Files (file list)',
    minecraft_cloud_index: 'Minecraft cloud backups (list)'
  };
  const collectionPatterns = [
    [/^aiu_[0-9a-f]+$/, 'AI Usage (usage history per device)', 'device', 'devices'],
    [/^cf_.+_\d+$/, 'Cloud Files (file contents)', 'file part', 'file parts'],
    [/^mc_.+_\d+$/, 'Minecraft cloud backups (world data)', 'backup part', 'backup parts'],
  ];
  function describeCollection(name) {
    if (collectionNames[name]) return { label: collectionNames[name] };
    for (const [pattern, label, one, many] of collectionPatterns) {
      if (pattern.test(name)) return { label: label, one: one, many: many };
    }
    const home = /^home_(.+)$/.exec(name);
    if (home) return { label: 'Home layout (' + home[1].replace(/_/g, ' ') + ')' };
    const words = name.replace(/_/g, ' ');
    return { label: words.charAt(0).toUpperCase() + words.slice(1) };
  }
  function count(value) {
    return Math.round(value || 0).toLocaleString();
  }
  function compact(value) {
    value = value || 0;
    if (value >= 1e9) return (value / 1e9).toFixed(value >= 1e10 ? 0 : 1) + 'B';
    if (value >= 1e6) return (value / 1e6).toFixed(value >= 1e7 ? 0 : 1) + 'M';
    if (value >= 1e3) return (value / 1e3).toFixed(value >= 1e4 ? 0 : 1) + 'K';
    return String(Math.round(value));
  }
  function money(value) {
    if (value == null) return '—';
    return '$' + (value < 0.01 && value > 0 ? value.toFixed(4) : value.toFixed(2));
  }
  function bytes(value) {
    const units = ['B', 'KB', 'MB', 'GB', 'TB'];
    let unit = 0;
    while (value >= 1024 && unit < units.length - 1) {
      value /= 1024;
      unit++;
    }
    return value.toFixed(value >= 10 || unit === 0 ? 0 : 1) + ' ' + units[unit];
  }
  function date(ms) {
    return ms == null ? '—' : new Date(ms).toISOString().slice(0, 16).replace('T', ' ') + ' UTC';
  }
  function day(ms) {
    return new Date(ms).toLocaleDateString(undefined, { month: 'short', day: 'numeric', timeZone: 'UTC' });
  }
  function pct(part, whole) {
    return whole > 0 ? Math.min(100, part / whole * 100) : 0;
  }
  function node(tag, text, className) {
    const element = document.createElement(tag);
    if (text !== undefined) element.textContent = text;
    if (className) element.className = className;
    return element;
  }
  function moneyAxis(value) {
    if (value <= 0) return '$0';
    if (value >= 1000) return '$' + compact(value);
    if (value >= 10) return '$' + Math.round(value);
    if (value >= 1) return '$' + value.toFixed(1).replace(/\.0$/, '');
    return '$' + value.toFixed(value >= 0.1 ? 2 : 4).replace(/\.?0+$/, '');
  }
  function countAxis(value) {
    return value > 0 && value < 10 && value % 1 ? String(+value.toFixed(2)) : compact(value);
  }
  function hourMinute(ms) {
    return new Date(ms).toISOString().slice(11, 16);
  }
  function ago(ms) {
    const seconds = Math.max(0, (Date.now() - ms) / 1000);
    if (seconds < 60) return 'just now';
    if (seconds < 3600) return Math.floor(seconds / 60) + 'm ago';
    if (seconds < 86400) return Math.floor(seconds / 3600) + 'h ago';
    return Math.floor(seconds / 86400) + 'd ago';
  }
  function dot(color) {
    const element = node('span', undefined, 'ux-dot');
    element.style.background = color;
    return element;
  }
  function emptyRow(body, text, span) {
    const row = node('tr', undefined, 'ux-empty-row');
    const cell = node('td', text, 'empty');
    cell.colSpan = span;
    row.append(cell);
    body.append(row);
  }
  function numCell(text, tipText, strong) {
    const cell = node('td', text, strong ? 'num ux-strong' : 'num');
    if (tipText) cell.dataset.tip = tipText;
    return cell;
  }

  let users = [];
  let selectedEmail = null;
  let loading = false;
  let range = '30d';
  let sortKey = 'tokens';
  let sortDir = -1;
  let current = null;
  let recentExpanded = false;
  const recentMore = $('usageRecentMore');
  recentMore.addEventListener('click', () => {
    recentExpanded = !recentExpanded;
    if (current) renderStats();
  });

  // ---- Tooltip: any element with data-tip shows it on hover or focus; the
  // chart columns register a builder for a richer, per-model breakdown.
  const richTips = new WeakMap();
  let tipTarget = null;
  function showTip(target, x, y) {
    if (target !== tipTarget) {
      const build = richTips.get(target);
      if (build) tip.replaceChildren(build()); else tip.textContent = target.dataset.tip;
      tipTarget = target;
    }
    tip.hidden = false;
    const box = tip.getBoundingClientRect();
    let left = x + 14, top = y + 14;
    if (left + box.width > window.innerWidth - 8) left = x - box.width - 14;
    if (top + box.height > window.innerHeight - 8) top = y - box.height - 14;
    tip.style.left = Math.max(8, left) + 'px';
    tip.style.top = Math.max(8, top) + 'px';
  }
  function hideTip() {
    tip.hidden = true;
    tipTarget = null;
  }
  let hot = null;
  function setHot(index) {
    if (hot === index) return;
    hot = index;
    cards.querySelectorAll('.ux-col.is-hot').forEach(col => col.classList.remove('is-hot'));
    if (index != null) {
      cards.querySelectorAll('.ux-col[data-i="' + Number(index) + '"]').forEach(col => col.classList.add('is-hot'));
    }
  }
  panel.addEventListener('mousemove', event => {
    const target = event.target.closest('[data-tip]');
    if (target) showTip(target, event.clientX, event.clientY); else hideTip();
    const col = event.target.closest('.ux-col');
    setHot(col ? col.dataset.i : null);
  });
  panel.addEventListener('mouseleave', () => { hideTip(); setHot(null); });
  panel.addEventListener('focusin', event => {
    const target = event.target.closest('[data-tip]');
    if (!target) return;
    const rect = target.getBoundingClientRect();
    showTip(target, rect.left + rect.width / 2, rect.top + rect.height / 2);
  });
  panel.addEventListener('focusout', hideTip);
  window.addEventListener('scroll', hideTip, { passive: true });

  // ---- Legend: pointing at a model fades every other model in the charts.
  function focusModel(key) {
    cards.classList.toggle('ux-focus', key != null);
    cards.querySelectorAll('.ux-stack>span').forEach(segment => {
      segment.classList.toggle('is-on', key != null && segment.dataset.m === key);
    });
  }
  legend.addEventListener('mouseover', event => {
    const chip = event.target.closest('.ux-chip');
    focusModel(chip ? chip.dataset.m : null);
  });
  legend.addEventListener('mouseleave', () => focusModel(null));
  legend.addEventListener('focusin', event => {
    const chip = event.target.closest('.ux-chip');
    focusModel(chip ? chip.dataset.m : null);
  });
  legend.addEventListener('focusout', () => focusModel(null));

  // ---- User scope: a compact search box with a dropdown of matches.
  function setPop(open) {
    pop.hidden = !open;
    search.setAttribute('aria-expanded', String(open));
  }
  function select(email) {
    selectedEmail = email;
    search.value = '';
    setPop(false);
    renderPicker();
    renderStats();
  }
  function renderPicker() {
    picker.replaceChildren();
    function option(label, email) {
      const element = node('button', label, 'ux-opt');
      element.type = 'button';
      element.dataset.email = email || '';
      element.setAttribute('aria-pressed', String(selectedEmail === email));
      element.addEventListener('click', () => select(email));
      picker.append(element);
    }
    const query = search.value.trim().toLowerCase();
    if (!query) option('All users', null);
    const matching = users.filter(user => user.email.toLowerCase().includes(query));
    matching.slice(0, PICKER_LIMIT).forEach(user => option(user.email, user.email));
    empty.hidden = matching.length > 0 || !query;
    const rest = matching.length - PICKER_LIMIT;
    pickerMore.hidden = rest <= 0;
    pickerMore.textContent = rest > 0 ? rest.toLocaleString() + ' more · keep typing to narrow down' : '';
  }
  search.addEventListener('click', () => { renderPicker(); setPop(true); });
  search.addEventListener('input', () => { renderPicker(); setPop(true); });
  search.addEventListener('keydown', event => {
    if (event.key === 'Escape') {
      setPop(false);
    } else if (event.key === 'ArrowDown') {
      event.preventDefault();
      renderPicker();
      setPop(true);
      const first = picker.querySelector('button');
      if (first) first.focus();
    } else if (event.key === 'Enter') {
      event.preventDefault();
      const query = search.value.trim().toLowerCase();
      const match = query && users.find(user => user.email.toLowerCase().includes(query));
      if (match) select(match.email);
    }
  });
  picker.addEventListener('keydown', event => {
    const buttons = Array.from(picker.querySelectorAll('button'));
    const index = buttons.indexOf(document.activeElement);
    if (event.key === 'ArrowDown' || event.key === 'ArrowUp') {
      event.preventDefault();
      const next = index + (event.key === 'ArrowDown' ? 1 : -1);
      if (next < 0) search.focus(); else if (buttons[next]) buttons[next].focus();
    } else if (event.key === 'Escape') {
      setPop(false);
      search.focus();
    }
  });
  pop.addEventListener('mousedown', event => event.preventDefault());
  userBox.addEventListener('focusout', event => {
    if (!userBox.contains(event.relatedTarget)) setPop(false);
  });
  document.addEventListener('mousedown', event => {
    if (!userBox.contains(event.target)) setPop(false);
  });
  clearScope.addEventListener('click', () => select(null));
  $('usageRange').addEventListener('click', event => {
    const button = event.target.closest('button[data-range]');
    if (!button || !RANGES[button.dataset.range]) return;
    range = button.dataset.range;
    $('usageRange').querySelectorAll('button').forEach(b =>
      b.setAttribute('aria-pressed', String(b === button)));
    renderStats();
  });
  modelsTable.querySelector('thead').addEventListener('click', event => {
    const th = event.target.closest('th[data-sort]');
    if (!th) return;
    const key = th.dataset.sort;
    if (key === sortKey) {
      sortDir = -sortDir;
    } else {
      sortKey = key;
      sortDir = key === 'model' || key === 'provider' ? 1 : -1;
    }
    if (current) renderModels(current);
  });

  // ---- Usage series ------------------------------------------------------
  // A bucket is one slice of usage. Days come from the server's `daily`
  // (last 30 UTC days), hours from `hourly` (last 48 UTC hours); both carry
  // a per-model split that the stacked bars and the models table read.
  function bucket() {
    return { calls: 0, inputTokens: 0, outputTokens: 0, tokens: 0, costUsd: 0, hasCost: false };
  }
  function addUsage(target, source) {
    target.calls += source.calls || 0;
    target.inputTokens += source.inputTokens || 0;
    target.outputTokens += source.outputTokens || 0;
    target.tokens += source.tokens || 0;
    if (source.costUsd != null && source.hasCost !== false) {
      target.costUsd += source.costUsd;
      target.hasCost = true;
    }
  }
  function slot(startMs) {
    return Object.assign(bucket(), { startMs: startMs, models: new Map(), features: new Map() });
  }
  function addSlot(target, source) {
    addUsage(target, source);
    const models = source.models ? Object.entries(source.models) : [['Unattributed', source]];
    models.forEach(([name, usage]) => {
      let item = target.models.get(name);
      if (!item) {
        item = bucket();
        target.models.set(name, item);
      }
      addUsage(item, usage);
    });
    Object.entries(source.features || {}).forEach(([feature, tokens]) => {
      target.features.set(feature, (target.features.get(feature) || 0) + tokens);
    });
  }
  function series(list) {
    const now = Date.now();
    const today = Math.floor(now / DAY_MS) * DAY_MS;
    const thisHour = Math.floor(now / HOUR_MS) * HOUR_MS;
    const days = [];
    const hours = [];
    for (let i = DAYS - 1; i >= 0; i--) days.push(slot(today - i * DAY_MS));
    for (let i = HOURS - 1; i >= 0; i--) hours.push(slot(thisHour - i * HOUR_MS));
    const dayAt = new Map(days.map(d => [d.startMs, d]));
    const hourAt = new Map(hours.map(h => [h.startMs, h]));
    const previous = bucket();
    list.forEach(user => {
      const ai = user.ai || {};
      (ai.daily || []).forEach(d => {
        const target = dayAt.get(d.dayMs);
        if (target) addSlot(target, d);
      });
      (ai.hourly || []).forEach(h => {
        const target = hourAt.get(h.hourMs);
        if (target) addSlot(target, h);
      });
      if (ai.previous30d) addUsage(previous, ai.previous30d);
    });
    return { days: days, hours: hours, previous: previous };
  }
  function sum(slots) {
    const total = bucket();
    slots.forEach(s => addUsage(total, s));
    return total;
  }
  function forRange(s) {
    if (range === '24h') {
      return { slots: s.hours.slice(-24), previous: sum(s.hours.slice(0, 24)), hourly: true };
    }
    if (range === '7d') {
      return { slots: s.days.slice(-7), previous: sum(s.days.slice(-14, -7)), hourly: false };
    }
    return { slots: s.days, previous: s.previous, hourly: false };
  }
  function modelRanking(s) {
    const totals = new Map();
    s.days.forEach(d => d.models.forEach((usage, name) => {
      const total = totals.get(name) || bucket();
      addUsage(total, usage);
      totals.set(name, total);
    }));
    const colors = new Map();
    Array.from(totals.entries())
      .sort((a, b) => b[1].tokens - a[1].tokens || b[1].calls - a[1].calls || a[0].localeCompare(b[0]))
      .slice(0, TOP_MODELS)
      .forEach(([name], index) => colors.set(name, index));
    return colors;
  }
  function modelColor(index) {
    return index == null ? OTHER : PALETTE[index];
  }
  function splitByModel(s, key, colors) {
    const parts = new Map();
    s.models.forEach((usage, name) => {
      const index = colors.get(name);
      const partKey = index == null ? 'o' : String(index);
      const part = parts.get(partKey) || {
        key: partKey, label: index == null ? 'Other' : name, color: modelColor(index),
        rank: index == null ? TOP_MODELS : index, value: 0, names: 0
      };
      part.value += usage[key] || 0;
      part.names++;
      parts.set(partKey, part);
    });
    return Array.from(parts.values()).sort((a, b) => a.rank - b.rank);
  }

  // ---- Chart pieces ------------------------------------------------------
  const METRICS = [
    { key: 'costUsd', label: 'Spend', value: money, axis: moneyAxis },
    { key: 'tokens', label: 'Tokens', value: compact, axis: countAxis, exact: v => count(v) + ' tokens' },
    { key: 'calls', label: 'Requests', value: count, axis: countAxis },
  ];
  function bucketLabel(ms, hourly) {
    return hourly ? day(ms) + ', ' + hourMinute(ms) + ' UTC' : day(ms) + ' (UTC)';
  }
  function tipContent(label, metric, total, parts, s) {
    const box = document.createDocumentFragment();
    box.append(node('div', label, 'utip-h'));
    const head = node('div', undefined, 'utip-row total');
    head.append(dot('transparent'), node('span', metric.label), node('b', metric.value(total)));
    box.append(head);
    parts.filter(p => p.value > 0).sort((a, b) => b.value - a.value).forEach(p => {
      const row = node('div', undefined, 'utip-row');
      row.append(dot(p.color), node('span', p.key === 'o' ? 'Other (' + p.names + ')' : p.label),
        node('b', metric.value(p.value)));
      box.append(row);
    });
    const foot = [];
    if (metric.key !== 'calls') foot.push(count(s.calls) + ' requests');
    if (metric.key !== 'tokens') foot.push(compact(s.tokens) + ' tokens');
    if (metric.key !== 'costUsd' && s.hasCost) foot.push(money(s.costUsd));
    if (foot.length) box.append(node('div', foot.join(' · '), 'utip-foot'));
    return box;
  }
  function chart(metric, view, colors, r) {
    const wrap = node('div', undefined, 'ux-chart');
    const yAxis = node('div', undefined, 'ux-y');
    const plot = node('div', undefined, 'ux-plot');
    const n = view.slots.length;
    plot.style.gap = n > 24 ? '2px' : n > 10 ? '3px' : '8px';
    const values = view.slots.map(s => s[metric.key]);
    const highest = Math.max(0, ...values);
    const max = niceMax(highest);
    [0, 0.5, 1].forEach(f => {
      const line = node('i', undefined, f === 0 ? 'ux-gl base' : 'ux-gl');
      line.style.bottom = (f * 100) + '%';
      plot.append(line);
      const label = node('span', f === 0 || highest > 0 ? metric.axis(max * f) : '');
      label.style.bottom = (f * 100) + '%';
      yAxis.append(label);
    });
    view.slots.forEach((s, i) => {
      const col = node('div', undefined, 'ux-col');
      col.tabIndex = 0;
      col.dataset.i = String(i);
      const total = s[metric.key];
      const parts = splitByModel(s, metric.key, colors);
      const stack = node('div', undefined, 'ux-stack');
      stack.style.height = (total / max * 100) + '%';
      if (total > 0) stack.style.minHeight = '2px';
      const partsTotal = parts.reduce((acc, p) => acc + Math.max(0, p.value), 0);
      parts.forEach(p => {
        if (p.value <= 0) return;
        const segment = node('span');
        segment.style.flex = (p.value / partsTotal * 100) + ' 1 0px';
        segment.style.background = p.color;
        segment.dataset.m = p.key;
        stack.append(segment);
      });
      col.append(stack);
      const label = bucketLabel(s.startMs, view.hourly);
      col.dataset.tip = label + ' · ' + metric.label + ': ' + metric.value(total);
      col.setAttribute('aria-label', col.dataset.tip);
      richTips.set(col, () => tipContent(label, metric, total, parts, s));
      plot.append(col);
    });
    if (!values.some(v => v > 0)) {
      const noCost = metric.key === 'costUsd' && view.slots.some(s => s.calls > 0);
      plot.append(node('div', noCost ? 'No cost reported in the ' + r.long : 'No requests in the ' + r.long, 'ux-chart-empty'));
    }
    const xAxis = node('div', undefined, 'ux-x');
    const tick = ms => view.hourly ? hourMinute(ms) : day(ms);
    [0, Math.floor((n - 1) / 2), n - 1].forEach(i => xAxis.append(node('span', tick(view.slots[i].startMs))));
    wrap.append(yAxis, plot, xAxis);
    return wrap;
  }
  function headlineCard(metric, view, total, colors, r) {
    const element = node('div', undefined, 'ux-card');
    const head = node('div', undefined, 'ux-card-head');
    head.append(node('span', metric.label, 'ux-card-label'));
    const now = total[metric.key];
    const before = view.previous[metric.key];
    const delta = node('span', undefined, 'ux-delta');
    delta.hidden = true;
    let sub;
    if (metric.key === 'costUsd' && !total.hasCost && total.calls > 0) {
      sub = 'No cost reported for these requests';
    } else if (before > 0) {
      const change = (now - before) / before * 100;
      const size = Math.abs(change);
      const direction = change >= 0.05 ? 'up' : change <= -0.05 ? 'down' : 'flat';
      delta.hidden = false;
      delta.classList.add(direction);
      delta.textContent = (direction === 'up' ? '▲ ' : direction === 'down' ? '▼ ' : '') +
        (size >= 10 ? Math.round(size).toLocaleString() : size.toFixed(1)) + '%';
      delta.dataset.tip = 'Compared with the ' + r.prev + ': ' + metric.value(before);
      sub = 'vs ' + metric.value(before) + ' in the ' + r.prev;
    } else {
      sub = now > 0 ? 'Nothing in the ' + r.prev + ' to compare' : 'Nothing in the ' + r.long;
    }
    head.append(delta);
    const value = node('div', metric.value(now), 'ux-card-value');
    if (metric.exact) value.dataset.tip = metric.exact(now);
    element.append(head, value, node('div', sub, 'ux-card-sub'), chart(metric, view, colors, r));
    return element;
  }
  function renderSkeleton() {
    cards.replaceChildren();
    METRICS.forEach(metric => {
      const element = node('div', undefined, 'ux-card is-loading');
      const head = node('div', undefined, 'ux-card-head');
      head.append(node('span', metric.label, 'ux-card-label'));
      const box = node('div', undefined, 'ux-chart');
      const plot = node('div', undefined, 'ux-plot');
      const base = node('i', undefined, 'ux-gl base');
      base.style.bottom = '0';
      plot.append(base);
      box.append(node('div', undefined, 'ux-y'), plot, node('div', ' ', 'ux-x'));
      element.append(head, node('div', '—', 'ux-card-value'), node('div', 'Loading…', 'ux-card-sub'), box);
      cards.append(element);
    });
  }
  function renderLegend(view, colors) {
    legend.replaceChildren();
    const present = new Map();
    view.slots.forEach(s => s.models.forEach((usage, name) => {
      if (!usage.calls && !usage.tokens) return;
      const index = colors.get(name);
      const key = index == null ? 'o' : String(index);
      const item = present.get(key) || {
        key: key, rank: index == null ? TOP_MODELS : index, label: name,
        color: modelColor(index), names: new Set()
      };
      item.names.add(name);
      present.set(key, item);
    }));
    Array.from(present.values()).sort((a, b) => a.rank - b.rank).forEach(item => {
      const chip = node('span', undefined, 'ux-chip');
      chip.tabIndex = 0;
      chip.dataset.m = item.key;
      const names = Array.from(item.names).sort();
      chip.append(dot(item.color), node('span', item.key === 'o' ? 'Other (' + names.length + ')' : item.label));
      chip.dataset.tip = item.key === 'o'
        ? names.slice(0, 12).join('\n') + (names.length > 12 ? '\n+' + (names.length - 12) + ' more' : '')
        : item.label;
      legend.append(chip);
    });
  }
  function rangeModels(view, list) {
    const providers = new Map();
    const features = new Map();
    list.forEach(user => ((user.ai && user.ai.models) || []).forEach(m => {
      if (!providers.has(m.model)) providers.set(m.model, new Set());
      providers.get(m.model).add(m.upstream);
      if (!features.has(m.model)) features.set(m.model, new Set());
      features.get(m.model).add(m.feature);
    }));
    const rows = new Map();
    view.slots.forEach(s => s.models.forEach((usage, name) => {
      let row = rows.get(name);
      if (!row) {
        row = Object.assign(bucket(), {
          model: name,
          provider: Array.from(providers.get(name) || []).join(', ') || '—',
          features: Array.from(features.get(name) || [])
        });
        rows.set(name, row);
      }
      addUsage(row, usage);
    }));
    return Array.from(rows.values()).filter(row => row.calls > 0 || row.tokens > 0);
  }
  function renderModels(state) {
    const rows = state.models.slice();
    const totalTokens = rows.reduce((s, row) => s + row.tokens, 0);
    const valueOf = row => sortKey === 'costUsd' ? (row.hasCost ? row.costUsd : -1) : row[sortKey];
    rows.sort((a, b) => {
      const x = valueOf(a), y = valueOf(b);
      const order = typeof x === 'string' ? x.localeCompare(y) : x - y;
      return order * sortDir || b.tokens - a.tokens || a.model.localeCompare(b.model);
    });
    modelsTable.querySelectorAll('th[data-sort]').forEach(th => {
      th.setAttribute('aria-sort', th.dataset.sort === sortKey ? (sortDir > 0 ? 'ascending' : 'descending') : 'none');
    });
    modelsBody.replaceChildren();
    rows.forEach(row => {
      const color = modelColor(state.colors.get(row.model));
      const tr = node('tr');
      const nameCell = node('td');
      const model = node('div', undefined, 'ux-model');
      const text = node('div');
      text.append(node('div', row.model, 'ux-model-name'));
      if (row.features.length) text.append(node('div', row.features.join(' · '), 'ux-model-sub'));
      model.append(dot(color), text);
      nameCell.append(model);
      const share = pct(row.tokens, totalTokens);
      const shareCell = node('td');
      const bar = node('div', undefined, 'ux-share');
      const track = node('div', undefined, 'ux-share-track');
      const fill = node('span');
      fill.style.width = Math.max(row.tokens > 0 ? 1 : 0, share) + '%';
      fill.style.background = color;
      track.append(fill);
      bar.append(track, node('span', share.toFixed(share >= 10 || share === 0 ? 0 : 1) + '%', 'ux-share-n'));
      shareCell.append(bar);
      tr.append(nameCell, node('td', row.provider, 'ux-provider'),
        numCell(count(row.calls)),
        numCell(compact(row.inputTokens), count(row.inputTokens) + ' prompt tokens'),
        numCell(compact(row.outputTokens), count(row.outputTokens) + ' completion tokens'),
        numCell(row.hasCost ? money(row.costUsd) : '—', null, true), shareCell);
      modelsBody.append(tr);
    });
    if (!rows.length) emptyRow(modelsBody, 'No AI requests in the ' + RANGES[range].long + '.', 7);
  }

  // ---- Storage pieces ----------------------------------------------------
  function meter(segments, title) {
    const bar = node('div', undefined, 'umeter');
    segments.forEach(([value, color, label]) => {
      if (value <= 0) return;
      const fill = node('span');
      fill.style.width = value + '%';
      fill.style.background = color;
      if (label) fill.dataset.tip = label;
      bar.append(fill);
    });
    if (title) bar.setAttribute('aria-label', title);
    return bar;
  }
  function kpi(label, value, sub, extra, foot) {
    const card = node('div', undefined, 'ukpi');
    card.append(node('div', label, 'ukpi-l'), node('div', value, 'ukpi-n'));
    if (sub) card.append(node('div', sub, 'ukpi-sub'));
    if (extra) card.append(extra);
    if (foot) card.append(node('div', foot, 'ukpi-foot'));
    return card;
  }
  /// Horizontal bars: label above a track, value on the right. Rows past
  /// [limit] fold into one "Other" bar so the chart stays readable.
  function hbars(container, rows, opts) {
    container.replaceChildren();
    if (!rows.length) {
      container.append(node('div', opts.empty, 'empty'));
      return;
    }
    let shown = rows.slice(0, opts.limit || 8);
    const rest = rows.slice(opts.limit || 8);
    if (rest.length) {
      shown = shown.concat([{
        label: 'Other (' + rest.length + ')', value: rest.reduce((s, r) => s + r.value, 0),
        tip: rest.length + ' more', other: true
      }]);
    }
    const max = Math.max(...shown.map(r => r.value), 1);
    shown.forEach(row => {
      const element = node(row.onClick ? 'button' : 'div', undefined, 'hbar');
      if (row.onClick) {
        element.type = 'button';
        element.addEventListener('click', row.onClick);
      } else {
        element.tabIndex = 0;
      }
      const head = node('div', undefined, 'hbar-head');
      const label = node('span', row.label, 'hbar-label');
      if (row.color) {
        const key = node('i', undefined, 'ukey');
        key.style.background = row.color;
        label.prepend(key);
      }
      head.append(label, node('span', opts.format(row.value), 'hbar-value'));
      const track = node('div', undefined, 'hbar-track');
      const fill = node('span');
      fill.style.width = Math.max(row.value > 0 ? 1.5 : 0, row.value / max * 100) + '%';
      fill.style.background = row.other ? OTHER : (row.color || '#8a7ee0');
      track.append(fill);
      element.append(head, track);
      element.dataset.tip = row.label + '\n' + opts.format(row.value) + (row.tip ? '\n' + row.tip : '');
      container.append(element);
    });
  }
  function niceMax(value) {
    if (value <= 0) return 1;
    const power = Math.pow(10, Math.floor(Math.log10(value)));
    for (const step of [1, 2, 2.5, 5, 10]) if (step * power >= value) return step * power;
    return 10 * power;
  }
  function renderStats() {
    const selected = users.find(user => user.email === selectedEmail);
    const shown = selected ? [selected] : users;
    scope.textContent = selected ? selected.email : 'All users';
    clearScope.hidden = !selected;
    hideTip();
    hot = null;
    focusModel(null);
    let used = 0, quota = 0, uploaded = 0, downloaded = 0, requests = 0;
    let tracked = 0, since = null, collectionCount = 0;
    const collections = new Map();
    const aiModels = new Map();
    const aiRecent = [];
    shown.forEach(user => {
      used += user.usedBytes;
      quota += user.quotaBytes;
      if (user.traffic) {
        tracked++;
        uploaded += user.traffic.uploadBytes;
        downloaded += user.traffic.downloadBytes;
        requests += user.traffic.requests;
        since = since == null ? user.traffic.startedAtMs : Math.min(since, user.traffic.startedAtMs);
      }
      (user.collections || []).forEach(collection => {
        collectionCount++;
        const described = describeCollection(collection.name);
        const item = collections.get(described.label) || {
          name: described.label, one: described.one, many: described.many,
          size: 0, objects: 0, accounts: new Set(), updatedAtMs: 0
        };
        item.size += collection.size;
        item.objects++;
        item.accounts.add(user.email);
        item.updatedAtMs = Math.max(item.updatedAtMs, collection.updatedAtMs);
        collections.set(item.name, item);
      });
      const ai = user.ai || { models: [], recent: [], daily: [] };
      ai.models.forEach(model => {
        const key = model.feature + '\u0000' + model.upstream + '\u0000' + model.model;
        const item = aiModels.get(key) || {
          feature: model.feature, upstream: model.upstream, model: model.model, calls: 0,
          inputTokens: 0, outputTokens: 0, totalTokens: 0, tokens7d: 0, costUsd: null, lastAtMs: 0
        };
        item.calls += model.calls;
        item.inputTokens += model.inputTokens;
        item.outputTokens += model.outputTokens;
        item.totalTokens += model.totalTokens;
        item.tokens7d += model.tokens7d;
        if (model.costUsd != null) item.costUsd = (item.costUsd || 0) + model.costUsd;
        item.lastAtMs = Math.max(item.lastAtMs, model.lastAtMs);
        aiModels.set(key, item);
      });
      (ai.recent || []).forEach(call => aiRecent.push(Object.assign({ email: user.email }, call)));
    });

    // ---- Headline cards: spend, tokens and requests for the range, each
    // stacked by model per day (or per hour for 24h).
    const r = RANGES[range];
    const s = series(shown);
    const view = forRange(s);
    const colors = modelRanking(s);
    const total = sum(view.slots);
    current = { colors: colors, models: rangeModels(view, shown) };
    cards.replaceChildren();
    METRICS.forEach(metric => cards.append(headlineCard(metric, view, total, colors, r)));
    renderLegend(view, colors);
    $('usageModelsNote').textContent = r.title + (view.hourly ? ' · per UTC hour' : ' · per UTC day');
    renderModels(current);

    const featureTotals = new Map();
    view.slots.forEach(slot => slot.features.forEach((tokens, feature) => {
      featureTotals.set(feature, (featureTotals.get(feature) || 0) + tokens);
    }));
    $('usageFeaturesNote').textContent = 'Tokens · ' + r.long;
    hbars($('usageByFeature'), Array.from(featureTotals.entries())
      .filter(([, tokens]) => tokens > 0)
      .sort((a, b) => b[1] - a[1])
      .map(([feature, tokens]) => ({ label: feature, value: tokens, color: featureColor(feature),
        tip: pct(tokens, total.tokens).toFixed(1) + '% of tokens' })),
      { format: v => compact(v) + ' tokens', empty: 'No AI requests in the ' + r.long + '.' });

    // ---- Storage & transfer tiles
    kpis.replaceChildren();
    const usedPct = pct(used, quota);
    kpis.append(kpi('Storage', bytes(used), 'of ' + bytes(quota) + ' · ' + usedPct.toFixed(0) + '% used',
      meter([[usedPct, usedPct > 90 ? '#e66767' : '#8a7ee0', bytes(used) + ' used']], 'Storage used'),
      bytes(Math.max(0, quota - used)) + ' free · ' + collectionCount.toLocaleString() + ' collections'));
    const transfer = uploaded + downloaded;
    kpis.append(kpi('App transfer', bytes(transfer),
      requests.toLocaleString() + ' API requests',
      meter([[pct(downloaded, transfer), '#8a7ee0', '↓ ' + bytes(downloaded) + ' downloaded'],
        [pct(uploaded, transfer), '#7ee08a', '↑ ' + bytes(uploaded) + ' uploaded']], 'Download vs upload'),
      '↓ ' + bytes(downloaded) + ' down · ↑ ' + bytes(uploaded) + ' up'));

    account.textContent = selected
      ? 'Plan: ' + selected.planId + ' · Status: ' + selected.status +
        ' · Created: ' + date(selected.createdAtMs) + ' · Last login: ' + date(selected.lastLoginAtMs)
      : shown.length + ' accounts · ' + shown.filter(user => user.status === 'active').length + ' approved';
    tracking.textContent = since == null
      ? 'Transfer tracking starts with the next authenticated request.'
      : 'Transfer recorded since ' + date(since) +
        (selected ? '.' : ' · ' + tracked + ' of ' + shown.length + ' accounts have recorded traffic.');

    const sorted = Array.from(collections.values()).sort((a, b) => b.size - a.size || a.name.localeCompare(b.name));
    hbars($('usageByCollection'), sorted.map(c => ({
      label: c.name, value: c.size,
      tip: pct(c.size, used).toFixed(1) + '% of storage · ' + c.accounts.size + ' account' + (c.accounts.size === 1 ? '' : 's')
    })), { format: bytes, empty: 'No synced collections.' });
    panel.querySelectorAll('[data-all-users]').forEach(card => { card.hidden = !!selected; });
    if (!selected) {
      hbars($('usageTopStorage'), users.filter(u => u.usedBytes > 0)
        .sort((a, b) => b.usedBytes - a.usedBytes)
        .map(u => ({ label: u.email, value: u.usedBytes, onClick: () => select(u.email),
          tip: pct(u.usedBytes, u.quotaBytes).toFixed(0) + '% of their ' + bytes(u.quotaBytes) + ' (' + u.planId + ')' })),
        { limit: 6, format: bytes, empty: 'No account stores anything yet.' });
      $('usageTopAiNote').textContent = r.title + ' · click to open';
      hbars($('usageTopAi'), users.map(u => ({ user: u, usage: sum(forRange(series([u])).slots) }))
        .filter(row => row.usage.tokens > 0 || row.usage.calls > 0)
        .sort((a, b) => b.usage.tokens - a.usage.tokens || b.usage.calls - a.usage.calls)
        .map(row => ({ label: row.user.email, value: row.usage.tokens, onClick: () => select(row.user.email),
          tip: count(row.usage.calls) + ' requests' + (row.usage.hasCost ? ' · ' + money(row.usage.costUsd) : '') })),
        { limit: 6, format: v => compact(v) + ' tokens', empty: 'No AI requests in the ' + r.long + '.' });
    }

    // ---- Full tables (collapsed by default)
    collectionsBody.replaceChildren();
    sorted.forEach(collection => {
      const share = pct(collection.size, used);
      const row = node('tr');
      const name = node('td', collection.name);
      if (collection.one) {
        name.append(node('div', collection.objects.toLocaleString() + ' ' +
          (collection.objects === 1 ? collection.one : collection.many), 'usage-note'));
      }
      row.append(name, node('td', bytes(collection.size)), node('td', share.toFixed(1) + '%'),
        node('td', collection.accounts.size.toLocaleString()), node('td', date(collection.updatedAtMs)));
      collectionsBody.append(row);
    });
    if (!sorted.length) emptyRow(collectionsBody, 'No synced collections.', 5);
    aiModelsBody.replaceChildren();
    Array.from(aiModels.values())
      .sort((a, b) => b.totalTokens - a.totalTokens || b.calls - a.calls)
      .forEach(model => {
        const row = node('tr');
        const feature = node('td', model.feature);
        const key = node('i', undefined, 'ukey');
        key.style.background = featureColor(model.feature);
        feature.prepend(key);
        row.append(feature, node('td', model.upstream), node('td', model.model),
          node('td', count(model.calls)), node('td', count(model.inputTokens)),
          node('td', count(model.outputTokens)), node('td', count(model.totalTokens)),
          node('td', count(model.tokens7d)), node('td', money(model.costUsd)),
          node('td', date(model.lastAtMs)));
        aiModelsBody.append(row);
      });
    if (!aiModels.size) emptyRow(aiModelsBody, 'No AI requests on your keys yet.', 10);

    // ---- Recent activity: the newest requests inside the range. The server
    // sends each account's latest 25, so older ones in a busy range drop out.
    const rangeStart = view.hourly ? Date.now() - 24 * HOUR_MS : view.slots[0].startMs;
    const recent = aiRecent.filter(call => call.atMs >= rangeStart)
      .sort((a, b) => b.atMs - a.atMs).slice(0, RECENT_LIMIT);
    $('usageRecentNote').textContent = recent.length
      ? 'Newest ' + recent.length + ' in the ' + r.long + (selected ? '' : ' · up to 25 per account')
      : r.title;
    aiRecentBody.replaceChildren();
    recentMore.hidden = recent.length <= RECENT_FOLDED;
    recentMore.textContent = recentExpanded ? 'Show fewer' : 'Show all ' + recent.length;
    recentMore.setAttribute('aria-expanded', String(recentExpanded));
    recent.slice(0, recentExpanded ? RECENT_LIMIT : RECENT_FOLDED).forEach(call => {
      const row = node('tr');
      const when = node('td', ago(call.atMs), 'ux-time');
      when.append(node('small', day(call.atMs) + ', ' + hourMinute(call.atMs)));
      when.dataset.tip = date(call.atMs);
      const who = node('td');
      if (selected) {
        who.textContent = call.email;
      } else {
        const open = node('button', call.email, 'ux-acct');
        open.type = 'button';
        open.addEventListener('click', () => select(call.email));
        who.append(open);
      }
      const feature = node('td', call.feature, 'ux-feat');
      const modelCell = node('td');
      const model = node('div', undefined, 'ux-model');
      const text = node('div');
      text.append(node('div', call.model, 'ux-model-name'));
      if (call.upstream) text.append(node('div', call.upstream, 'ux-model-sub'));
      model.append(dot(modelColor(colors.get(call.model))), text);
      modelCell.append(model);
      row.append(when, who, feature, modelCell,
        numCell(count(call.inputTokens)), numCell(count(call.outputTokens)),
        numCell(money(call.costUsd), count(call.totalTokens) + ' tokens in total', true));
      aiRecentBody.append(row);
    });
    if (!recent.length) emptyRow(aiRecentBody, 'No AI requests in the ' + r.long + '.', 7);
  }
  async function load() {
    if (loading) return;
    loading = true;
    refresh.disabled = true;
    status.textContent = 'Loading usage…';
    try {
      const response = await fetch('/admin/users', { credentials: 'same-origin' });
      if (!response.ok || response.redirected) throw new Error('Could not load usage. Refresh or sign in again.');
      const data = await response.json();
      users = data.users.sort((a, b) => a.email.localeCompare(b.email));
      if (!users.some(user => user.email === selectedEmail)) selectedEmail = null;
      if (pop.hidden) renderPicker();
      renderStats();
      status.textContent = 'Updated ' + date(Date.now());
    } catch (error) {
      status.textContent = error.message || 'Could not load usage. Try refreshing.';
      if (!current) cards.querySelectorAll('.ux-card-sub').forEach(sub => { sub.textContent = 'Unavailable'; });
    } finally {
      loading = false;
      refresh.disabled = false;
    }
  }
  refresh.addEventListener('click', load);
  renderSkeleton();
  load();
  setInterval(function () {
    if (panel.classList.contains('active') && !document.hidden) load();
  }, 30000);
})();
''';

  /// Tiny vanilla-JS tab switcher for the admin panels,
  /// keeping the selected tab in the URL hash so it survives a form POST's
  /// redirect back to the page (see _adminSetPlan/_adminVerifyUser).
  static const _adminTabScript = r'''
(function () {
  const buttons = document.querySelectorAll('#project-luma .tab-btn');
  const panels = {
    users: document.getElementById('panel-users'),
    usage: document.getElementById('panel-usage'),
    inbox: document.getElementById('panel-inbox'),
    messages: document.getElementById('panel-messages'),
    products: document.getElementById('panel-products'),
    activity: document.getElementById('panel-activity'),
    plugins: document.getElementById('panel-plugins'),
    metrics: document.getElementById('panel-metrics'),
    assistant: document.getElementById('panel-assistant'),
    ailab: document.getElementById('panel-ailab'),
    databases: document.getElementById('panel-databases'),
    tests: document.getElementById('panel-tests'),
    control: document.getElementById('panel-control'),
  };
  function activate(tab) {
    if (!panels[tab]) tab = 'users';
    buttons.forEach((b) => b.classList.toggle('active', b.dataset.tab === tab));
    Object.entries(panels).forEach(([k, el]) => el.classList.toggle('active', k === tab));
  }
  buttons.forEach((b) => b.addEventListener('click', () => {
    activate(b.dataset.tab);
    history.replaceState(null, '', '#' + b.dataset.tab);
  }));
  function activateHash() {
    const target = location.hash.slice(1);
    if (target === 'benchmark-reports') {
      activate('inbox');
      const reports = document.getElementById(target);
      reports.focus({preventScroll: true});
      reports.scrollIntoView({block: 'start'});
    } else {
      activate(target);
    }
  }
  window.addEventListener('hashchange', activateHash);
  activateHash();
})();
''';

  /// Control panel tab: loads the groceries server's sync status through
  /// this server's /admin/groceries/status proxy and renders it; refreshes
  /// every 3 seconds while a sync is running so the counters fill in live.
  /// The sync/reload forms are submitted with fetch so starting a sync
  /// doesn't reload the dashboard; without JS they still post and redirect.
  static const _adminGroceriesScript = r'''
(function () {
  const summary = document.getElementById('groceriesSummary');
  const rows = document.getElementById('groceriesSyncRows');
  if (!summary || !rows) return;

  const logBtn = document.getElementById('groceriesLogBtn');
  const logBox = document.getElementById('groceriesLog');
  if (logBtn && logBox) {
    logBtn.addEventListener('click', () => {
      const open = logBox.style.display !== 'none';
      logBox.style.display = open ? 'none' : 'block';
      logBtn.textContent = open ? 'Show sync log' : 'Hide sync log';
    });
  }

  function esc(v) {
    return String(v == null ? '' : v).replace(/[&<>"']/g, (c) => ({
      '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;',
    })[c]);
  }

  function render(data) {
    if (data.error) {
      summary.textContent = 'Could not reach the groceries server ('
        + (data.message || data.error) + ')';
      rows.innerHTML = '<tr><td colspan="9" class="muted">—</td></tr>';
      return false;
    }
    if (!data.configured) {
      summary.textContent = 'Not connected: set LUMA_GROCERIES_ADMIN_KEY '
        + '(and optionally LUMA_GROCERIES_URL) in this server\'s .env, '
        + 'then restart.';
      rows.innerHTML = '<tr><td colspan="9" class="muted">—</td></tr>';
      return false;
    }
    const s = data.status;
    summary.innerHTML = '<strong>' + s.products.total + '</strong> products ('
      + s.products.available + ' available), '
      + s.priceSnapshots + ' price snapshots'
      + (s.running ? ' — <strong>sync running…</strong>' : '');
    const syncs = s.syncs.filter((r) =>
      ['jumbo', 'ah', 'lidl', 'hoogvliet'].includes(r.market));
    rows.innerHTML = syncs.length === 0
      ? '<tr><td colspan="9" class="muted">No syncs yet.</td></tr>'
      : syncs.map((r) => {
          const cls = r.status === 'success' ? 'ok'
            : r.status === 'running' ? 'warn' : 'err';
          return '<tr><td>' + esc(r.marketName) + '</td>'
            + '<td><span class="badge ' + cls + '">' + esc(r.status) + '</span></td>'
            + '<td>' + esc(r.startedAt) + '</td>'
            + '<td>' + esc(r.finishedAt || '—') + '</td>'
            + '<td>' + r.checked + '</td><td>' + r.added + '</td>'
            + '<td>' + r.updated + '</td><td>' + r.failed + '</td>'
            + '<td>' + esc(r.error) + '</td></tr>';
        }).join('');
    return s.running;
  }

  let timer = null;
  function load() {
    fetch('/admin/groceries/status')
      .then((r) => r.json())
      .then((data) => {
        const running = render(data);
        clearTimeout(timer);
        if (running) timer = setTimeout(load, 3000);
      })
      .catch(() => {
        summary.textContent = 'Could not reach the groceries server.';
      });
  }

  document.querySelectorAll(
    'form[action="/admin/groceries/sync"], form[action="/admin/groceries/reload"]'
  ).forEach((form) => form.addEventListener('submit', (e) => {
    if (e.defaultPrevented) return;
    e.preventDefault();
    const btn = form.querySelector('button[type="submit"]');
    if (btn) btn.disabled = true;
    fetch(form.action, {
      method: 'POST',
      body: new URLSearchParams(new FormData(form)),
      redirect: 'manual',
    })
      .then((r) => {
        if (r.type !== 'opaqueredirect' && !r.ok) {
          return r.json().catch(() => ({})).then((j) => {
            summary.textContent = 'Could not start the sync ('
              + (j.message || j.error || r.status) + ')';
          });
        }
        setTimeout(load, 500);
      })
      .catch(() => {
        summary.textContent = 'Could not reach the groceries server.';
      })
      .finally(() => { if (btn) btn.disabled = false; });
  }));

  load();
})();
''';

  /// Control panel tab: "Refresh model data" POSTs to
  /// /admin/ai-models/refresh and then polls /admin/ai-models/status every
  /// 2s until the job reports it has stopped running, rendering one row per
  /// upstream. The job outlives the request that started it, so the poll —
  /// not the POST response — is what reports the outcome; reloading the
  /// dashboard mid-refresh picks the same poll back up.
  static const _adminAiModelsScript = r'''
(function () {
  const btn = document.getElementById('aiModelsBtn');
  const summary = document.getElementById('aiModelsSummary');
  const logBox = document.getElementById('aiModelsLog');
  const rows = document.getElementById('aiModelsRows');
  if (!btn || !summary || !logBox || !rows) return;

  function esc(v) {
    return String(v == null ? '' : v).replace(/[&<>"']/g, (c) => ({
      '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;',
    })[c]);
  }

  function when(ms) {
    if (!ms) return 'never';
    return new Date(ms).toLocaleString();
  }

  let timer = null;

  function render(data) {
    const s = data.status || {};
    const running = !!s.running;
    btn.disabled = running;
    btn.textContent = running ? 'Refreshing…' : 'Refresh model data';

    let text = '<strong>' + data.modelCount + '</strong> models · '
      + data.newsCount + ' news items · last refreshed ' + when(data.refreshedAtMs);
    if (running) {
      text += ' — <strong>refresh running…</strong>';
    } else if (s.error) {
      text += ' — <span class="badge err">failed</span> ' + esc(s.error);
    } else if (s.finishedAtMs) {
      const added = (s.modelsAdded || []).length;
      text += added > 0
        ? ' — <span class="badge ok">' + added + ' new model'
          + (added === 1 ? '' : 's') + '</span> '
          + esc((s.modelsAdded || []).slice(0, 6).join(', '))
          + (added > 6 ? ' …' : '')
        : ' — <span class="badge ok">no new models</span>';
    }
    if (!data.artificialAnalysisConfigured) {
      text += '<br><span class="muted">Reasoning, speed and effort-level data '
        + 'need LUMA_AA_API_KEY (free key from artificialanalysis.ai) in this '
        + "server's .env. Every other column works without it.</span>";
    }
    summary.innerHTML = text;

    const results = s.results || [];
    logBox.style.display = results.length ? 'block' : 'none';
    rows.innerHTML = results.map((r) => {
      const cls = r.ok ? 'ok' : 'err';
      return '<tr><td>' + esc(r.source) + '</td>'
        + '<td><span class="badge ' + cls + '">'
        + (r.ok ? 'ok' : 'failed') + '</span></td>'
        + '<td>' + esc(r.fetched) + '</td>'
        + '<td>' + esc(r.applied) + '</td>'
        + '<td>' + esc(r.error || '—') + '</td></tr>';
    }).join('');
    return running;
  }

  function load() {
    fetch('/admin/ai-models/status')
      .then((r) => r.json())
      .then((data) => {
        clearTimeout(timer);
        if (render(data)) timer = setTimeout(load, 2000);
      })
      .catch(() => {
        summary.textContent = 'Could not read the catalogue status.';
      });
  }

  btn.addEventListener('click', () => {
    btn.disabled = true;
    btn.textContent = 'Refreshing…';
    fetch('/admin/ai-models/refresh', { method: 'POST' })
      .then(() => setTimeout(load, 500))
      .catch(() => {
        btn.disabled = false;
        btn.textContent = 'Refresh model data';
        summary.textContent = 'Could not start the refresh.';
      });
  });

  load();
})();
''';

  static const _bnGridIcon = '<svg class="bn-ico" viewBox="0 0 24 24" '
      'aria-hidden="true"><rect x="3" y="3" width="7" height="7" rx="1.5"/>'
      '<rect x="14" y="3" width="7" height="7" rx="1.5"/><rect x="3" y="14" '
      'width="7" height="7" rx="1.5"/><rect x="14" y="14" width="7" height="7" '
      'rx="1.5"/></svg>';

  static const _bnCloseIcon = '<svg class="bn-ico" viewBox="0 0 24 24" '
      'aria-hidden="true"><path d="M6 6l12 12M18 6L6 18"/></svg>';

  /// Companies the upload dialog offers, as the app's vendor keys (see
  /// `pagodaVendorKey` in the AI Usage plugin). "Auto" leaves the key out
  /// and the app keeps working the company out from the model name.
  static const _bmVendors = <String, String>{
    '': 'Auto (from the model name)',
    'anthropic': 'Anthropic',
    'openai': 'OpenAI',
    'google': 'Google',
    'meta': 'Meta',
    'x-ai': 'xAI',
    'deepseek': 'DeepSeek',
    'qwen': 'Qwen',
    'z-ai': 'Z.ai',
    'moonshotai': 'Moonshot AI',
    'minimax': 'MiniMax',
    'mistralai': 'Mistral AI',
    'nvidia': 'NVIDIA',
    'xiaomi': 'Xiaomi',
    'stepfun': 'StepFun',
    'seed': 'ByteDance',
    'hy4': 'Tencent Hunyuan',
    'github': 'GitHub Copilot',
    'laguna': 'Poolside',
    'pickle': 'Big Pickle',
    'spacebunny': 'Space Bunny',
    'upstage': 'Upstage',
    'apodex': 'Apodex',
    'cohere': 'Cohere',
    'inclusionai': 'inclusionAI',
    'dots-studio': 'Dots Studio',
    'amazon': 'Amazon',
    'inception': 'Inception Labs',
    'ibm-granite': 'IBM',
    'reflection': 'Reflection AI',
    'particle-ai': 'Particle AI',
    'nex-agi': 'Nex AGI',
    'baidu': 'Baidu',
    'thinkingmachines': 'Thinking Machines Lab',
    'radixark': 'RadixArk',
    'recursive': 'Recursive',
    'microsoft': 'Microsoft',
  };

  static const _bmKinds = <String, String>{
    'pagoda': 'Pagoda (voxel garden, .html)',
    'engine': 'Engine (.html)',
    'pc': 'PC build (.html)',
    'keyboard': 'Keyboard (.html)',
    'server_rack': 'Server Rack (.html)',
    'cruise_ship': 'Cruise Ship (.html)',
    'sports_car': 'Sports Car (.html)',
    'train_world': 'Train World (.html)',
    'world_timeline': 'World Timeline (SVG, .html)',
    'fluid_sim': 'Fluid Simulation (.html)',
    'galaxy': 'Galaxy Voyage (.html)',
    'cruise_port': 'Cruise Port (.html)',
    'website_landing_page': 'Website landing page (.html)',
    'website_3d_showcase': '3D Showcase Website (.html)',
    'website_luma': 'luma Website (.html)',
    'butterfly_knife': 'Butterfly Knife (.html)',
    'weapon_skin': 'Weapon Skin (.html)',
    'deagle_skin': 'Desert Eagle Skin (.html)',
    'm4a1s_skin': 'M4A1-S Skin (.html)',
    'xm1014_skin': 'XM1014 Skin (.html)',
    'motherboard_pcb': 'Motherboard PCB (.html)',
    'lego_scene': 'LEGO Scene (.html)',
    'transport_hub': 'Transport Hub City (.html)',
    'minecraft_models': 'Minecraft Models (.html)',
    'minecraft_clone': 'Minecraft Clone (.html)',
    'fighter_jet': 'Sixth-Generation Fighter Jet (.html)',
    'weather_sim': 'Weather Simulation (.html)',
    'medieval_battle_film': 'Medieval Battle Short Film (.html)',
    'space_battle_film': 'Space Battle Short Film (.html)',
    'night_drive_film': 'Cyberpunk Night Drive (.html)',
    'ascii_animations': 'ASCII Animations (.html)',
    'cyberpunk_svg': 'Cyberpunk SVG (SVG, .html)',
    'excel_workbook': 'Excel Workbook (.xlsx, or .html with its script)',
    'powerpoint_deck': 'PowerPoint Deck (.pptx, or .html with its script)',
    'word_document': 'Word Document (.docx, or .html with its script)',
    'transit_launch': 'Longitude Launch Package (replay .html)',
    'scaledown_transit': 'Longitude Launch Package, ScaleDown (replay .html)',
    'bug_fixing': 'Bug Fixing (.html)',
    'data_analysis': 'Data Analysis (.html)',
    'document_understanding': 'Document Understanding (.html)',
    'planning_optimization': 'Planning and Optimization (.html)',
    'security_review': 'Security Review (.html)',
    'robot_battles': 'Robot Battles (3D arena, .html)',
    'airline_algorithm': 'Airline Game algorithm (.html)',
    'cathedral': 'Cathedral (3D model, .glb)',
  };

  static const _bmEfforts = <String, String>{
    '': 'None',
    'minimal': 'Minimal',
    'low': 'Low',
    'medium': 'Medium',
    'high': 'High',
    'xhigh': 'Xhigh',
    'max': 'Max',
    'ultra': 'Ultra',
    'ultracode': 'Ultracode',
  };

  /// Short test names for the coverage grid's columns, in the order it
  /// shows them. Handed to the page as JSON on the dialog's `data-kinds`.
  static const _bmKindShort = <String, String>{
    'pagoda': 'Pagoda',
    'engine': 'Engine',
    'pc': 'PC',
    'keyboard': 'Keyboard',
    'server_rack': 'Server Rack',
    'cruise_ship': 'Cruise Ship',
    'sports_car': 'Sports Car',
    'train_world': 'Train World',
    'world_timeline': 'World Timeline',
    'fluid_sim': 'Fluid Sim',
    'galaxy': 'Galaxy',
    'cruise_port': 'Cruise Port',
    'website_landing_page': 'Website',
    'website_3d_showcase': '3D Website',
    'website_luma': 'luma Website',
    'butterfly_knife': 'Butterfly Knife',
    'weapon_skin': 'Weapon Skin',
    'deagle_skin': 'Deagle Skin',
    'm4a1s_skin': 'M4A1-S Skin',
    'xm1014_skin': 'XM1014 Skin',
    'motherboard_pcb': 'Motherboard PCB',
    'lego_scene': 'LEGO Scene',
    'transport_hub': 'Transport Hub City',
    'minecraft_models': 'Minecraft Models',
    'minecraft_clone': 'Minecraft Clone',
    'fighter_jet': 'Fighter Jet',
    'weather_sim': 'Weather Simulation',
    'medieval_battle_film': 'Medieval Battle Film',
    'space_battle_film': 'Space Battle Film',
    'night_drive_film': 'Cyberpunk Night Drive',
    'ascii_animations': 'ASCII Animations',
    'cyberpunk_svg': 'Cyberpunk SVG',
    'excel_workbook': 'Excel',
    'powerpoint_deck': 'PowerPoint',
    'word_document': 'Word',
    'transit_launch': 'Longitude',
    'scaledown_transit': 'Longitude + ScaleDown',
    'bug_fixing': 'Bug Fixing',
    'data_analysis': 'Data Analysis',
    'document_understanding': 'Document Understanding',
    'planning_optimization': 'Planning and Optimization',
    'security_review': 'Security Review',
    'robot_battles': 'Robot Battles',
    'airline_algorithm': 'Airline Game',
    'cathedral': 'Cathedral',
  };

  static String _bmOptions(Map<String, String> options) => [
        for (final e in options.entries)
          '<option value="${e.key}">${e.value}</option>',
      ].join();

  static final _bmUploadDialogHtml =
      '<dialog id="bmUpload" class="bn-dialog bm-dialog" '
      'aria-labelledby="bmUploadTitle">'
      '<form id="bmForm">'
      '<div class="bn-dlg-head"><div><h2 id="bmUploadTitle">Upload a test</h2>'
      '<div id="bmGithubNote" class="bn-dlg-sub">Checking GitHub…</div></div>'
      '<button type="button" class="bn-icon-btn" data-close aria-label="Close">'
      '$_bnCloseIcon</button></div>'
      '<div class="bm-grid">'
      '<label class="bm-field bm-wide"><span>Entry</span>'
      '<select id="bmEntry" class="bn-input"><option value="">New test'
      '</option></select></label>'
      '<label class="bm-field"><span>Test</span>'
      '<select id="bmKind" class="bn-input">${_bmOptions(_bmKinds)}'
      '</select></label>'
      '<label class="bm-field"><span>Company</span>'
      '<select id="bmVendor" class="bn-input">${_bmOptions(_bmVendors)}'
      '</select></label>'
      '<label class="bm-field"><span>Model</span>'
      '<input id="bmModel" class="bn-input" required maxlength="60" '
      'placeholder="Sonnet 5.5" autocomplete="off"></label>'
      '<label class="bm-field"><span>Reasoning effort</span>'
      '<select id="bmEffort" class="bn-input">${_bmOptions(_bmEfforts)}'
      '</select></label>'
      '<label class="bm-field bm-wide"><span>Description</span>'
      '<input id="bmDesc" class="bn-input" maxlength="300" '
      'placeholder="Shown under the model name in the app" autocomplete="off">'
      '</label>'
      '<label class="bm-field bm-wide"><span id="bmFileLabel">File</span>'
      '<input id="bmFile" class="bn-input" type="file" accept=".html,.htm">'
      '</label>'
      '<label id="bmPasteField" class="bm-field bm-wide"><span>…or paste the '
      'HTML</span>'
      '<textarea id="bmPaste" class="bn-input bm-paste" spellcheck="false" '
      'placeholder="Click here and Ctrl+V the whole page" '
      'autocomplete="off"></textarea></label>'
      '<label class="bm-field bm-wide"><span>Id (file name)</span>'
      '<input id="bmId" class="bn-input" required pattern="[a-z0-9_]{3,80}" '
      'autocomplete="off" spellcheck="false"></label>'
      '<div class="bm-field bm-wide"><span>Shows up as</span>'
      '<div class="bm-preview"><strong id="bmPreviewName">—</strong> '
      '<span id="bmPreviewVendor" class="muted"></span></div></div>'
      '</div>'
      '<div class="bn-dlg-foot">'
      '<span id="bmStatus" class="bn-foot-note" aria-live="polite"></span>'
      '<button type="button" class="btn btn-ghost" data-close>Cancel</button>'
      '<button id="bmSubmit" type="submit" class="btn btn-primary">Upload'
      '</button></div>'
      '</form></dialog>';

  /// The coverage grid: one row per model and reasoning effort, one column
  /// per test, so a glance says which runs are in and which are missing.
  static final _bmCoverageDialogHtml =
      '<dialog id="bmCoverage" class="bn-dialog" '
      'aria-labelledby="bmCoverageTitle" '
      'data-kinds="${_htmlEscape(jsonEncode(_bmKindShort))}">'
      '<div class="bn-dlg-head"><div><h2 id="bmCoverageTitle">Benchmark '
      'coverage</h2>'
      '<div id="bmCovCount" class="bn-dlg-sub">Loading tests…</div></div>'
      '<button type="button" class="bn-icon-btn" data-close aria-label="Close">'
      '$_bnCloseIcon</button></div>'
      '<div class="bn-toolbar">'
      '<input id="bmCovSearch" class="bn-input" type="search" '
      'placeholder="Search model, e.g. sonnet 5.5 high" '
      'aria-label="Search models" autocomplete="off">'
      '<label class="bn-check"><input id="bmCovIncomplete" type="checkbox"> '
      'Hide complete</label>'
      '<span class="bn-spacer"></span>'
      '<span class="bm-cov-legend"><span><i class="bm-cov-dot is-done"></i>'
      'added</span><span><i class="bm-cov-dot"></i>missing: click to '
      'generate, Shift+click to paste</span></span></div>'
      '<div class="bm-cov-wrap"><table class="bm-cov">'
      '<thead><tr id="bmCovHead"></tr></thead>'
      '<tbody id="bmCovRows"></tbody></table>'
      '<div id="bmCovEmpty" class="bn-empty" hidden>No model matches.</div>'
      '</div>'
      '</dialog>';

  /// The coverage grid. Every run in /admin/benchmarks/entries is grouped
  /// by model and reasoning effort: the effort is the display name's
  /// trailing "(High)", or for a scene the roster doesn't name, the id's
  /// last part; the model is the rest, compared on letters and digits
  /// only, so "flint-v1.0:free" and "Flint V1.0 (free)" are one row. An
  /// empty cell opens the Add benchmark dialog with that test, the effort,
  /// the company and the model of that name on a server key picked, the
  /// entry named as the roster already spells it; Shift+click opens the
  /// upload dialog filled in the same way plus the id the model's other
  /// runs use. A filled cell opens its test in edit.
  static const _adminBenchmarkCoverageScript = r'''
(function () {
  const $ = (id) => document.getElementById(id);
  const btn = $('bmCoverageBtn');
  const dlg = $('bmCoverage');
  if (!btn || !dlg || typeof dlg.showModal !== 'function') return;
  const head = $('bmCovHead'), rowsEl = $('bmCovRows'), count = $('bmCovCount');
  const search = $('bmCovSearch'), incomplete = $('bmCovIncomplete');
  const empty = $('bmCovEmpty');
  let KINDS = {};
  try { KINDS = JSON.parse(dlg.dataset.kinds || '{}'); } catch (_) {}
  const kindIds = Object.keys(KINDS);
  const EFFORTS = ['', 'none', 'minimal', 'low', 'medium', 'high', 'xhigh', 'max', 'ultra', 'ultracode'];
  const EFFORT_LABEL = { '': 'no effort', none: 'None', minimal: 'Minimal', low: 'Low', medium: 'Medium', high: 'High', xhigh: 'Xhigh', max: 'Max', ultra: 'Ultra', ultracode: 'Ultracode' };
  const CHECK = '<svg class="bn-ico" viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>';
  let rows = [];

  function effortKey(s) {
    const k = String(s || '').toLowerCase().replace(/[^a-z]/g, '');
    if (k === 'extrahigh') return 'xhigh';
    return EFFORTS.indexOf(k) > 0 ? k : null;
  }
  // "(free)" / ":free" is the same model on a free route, so one row.
  function isFree(s) { return /(^|[^a-z])free([^a-z]|$)/i.test(s); }
  function modelKey(s) {
    return s.toLowerCase().replace(/(^|[^a-z])free(?=[^a-z]|$)/g, '$1')
      .replace(/[^a-z0-9]/g, '');
  }

  // One run -> { key, name, effort, slug }. slug is the id between the
  // test and the effort, which new runs of the model reuse.
  function parse(e) {
    const prefix = e.kind + '_';
    const toks = (e.id.indexOf(prefix) === 0 ? e.id.slice(prefix.length) : e.id).split('_');
    if (toks.length > 1 && /^\d+$/.test(toks[toks.length - 1]) &&
        effortKey(toks[toks.length - 2])) toks.pop();
    let name = String(e.model || '').trim(), effort = '';
    const m = name.match(/^(.*\S)\s*\(\s*([A-Za-z -]+?)\s*\)$/);
    const bare = name.match(/^(.*\S)\s+([A-Za-z]+)$/);
    if (m && effortKey(m[2])) {
      name = m[1];
      effort = effortKey(m[2]);
    } else if (bare && effortKey(bare[2]) && effortKey(bare[2]) === effortKey(toks[toks.length - 1])) {
      name = bare[1];
      effort = effortKey(bare[2]);
    } else if (!e.named && toks.length > 1 && effortKey(toks[toks.length - 1])) {
      effort = effortKey(toks[toks.length - 1]);
      name = toks.slice(0, -1).map(function (t) { return t.charAt(0).toUpperCase() + t.slice(1); }).join(' ');
    }
    if (effort && toks.length > 1 && effortKey(toks[toks.length - 1]) === effort) toks.pop();
    if (effort === 'none') effort = '';
    return { key: modelKey(name) || modelKey(e.id), name: name, effort: effort, slug: toks.join('_') };
  }
  function mostCommon(list) {
    const n = {};
    let best = '', bestN = 0;
    list.forEach(function (v) {
      if (!v) return;
      n[v] = (n[v] || 0) + 1;
      if (n[v] > bestN) { best = v; bestN = n[v]; }
    });
    return best;
  }

  function build(entries) {
    const models = {};
    entries.forEach(function (e) {
      if (!KINDS[e.kind]) return;
      const p = parse(e);
      const g = models[p.key] || (models[p.key] = { names: [], named: [], vendors: [], slugs: [], efforts: {} });
      g.names.push(p.name);
      if (e.named) g.named.push(p.name);
      g.vendors.push(e.vendor || '');
      g.slugs.push(p.slug);
      const r = g.efforts[p.effort] || (g.efforts[p.effort] = { runs: {} });
      (r.runs[e.kind] || (r.runs[e.kind] = [])).push(e.id);
    });
    const out = [];
    Object.keys(models).forEach(function (k) {
      const g = models[k];
      const plain = function (n) { return !isFree(n); };
      const name = mostCommon(g.named.filter(plain)) || mostCommon(g.named) ||
        mostCommon(g.names.filter(plain)) || mostCommon(g.names);
      const vendor = mostCommon(g.vendors);
      const slug = mostCommon(g.slugs);
      const hay = (name + ' ' + g.names.join(' ')).toLowerCase();
      Object.keys(g.efforts).forEach(function (eff) {
        const runs = g.efforts[eff].runs;
        const done = kindIds.filter(function (kd) { return runs[kd]; }).length;
        out.push({ key: k, name: name, vendor: vendor, slug: slug, effort: eff, runs: runs, done: done,
          hay: hay + ' ' + (EFFORT_LABEL[eff] || eff).toLowerCase() });
      });
    });
    out.sort(function (a, b) {
      return a.name.localeCompare(b.name, undefined, { numeric: true, sensitivity: 'base' }) ||
        a.key.localeCompare(b.key) ||
        EFFORTS.indexOf(a.effort) - EFFORTS.indexOf(b.effort);
    });
    return out;
  }

  function el(tag, cls, text) {
    const n = document.createElement(tag);
    if (cls) n.className = cls;
    if (text != null) n.textContent = text;
    return n;
  }
  function who(r) { return r.name + (r.effort ? ' (' + EFFORT_LABEL[r.effort] + ')' : ''); }

  function renderHead() {
    head.innerHTML = '';
    const cols = [['bm-cov-model', 'Model']].concat(kindIds.map(function (k) {
      return ['bm-cov-col', KINDS[k]];
    }), [['bm-cov-total', 'Done']]);
    cols.forEach(function (c) {
      const th = el('th', c[0], c[1]);
      th.scope = 'col';
      head.appendChild(th);
    });
  }

  function render() {
    const words = search.value.toLowerCase().split(/\s+/).filter(Boolean);
    const hideFull = incomplete.checked;
    const shown = rows.filter(function (r) {
      if (hideFull && r.done >= kindIds.length) return false;
      return words.every(function (w) { return r.hay.indexOf(w) >= 0; });
    });
    rowsEl.innerHTML = '';
    let lastKey = null;
    const frag = document.createDocumentFragment();
    shown.forEach(function (r) {
      const first = r.key !== lastKey;
      lastKey = r.key;
      const tr = el('tr', first ? 'bm-cov-first' : '');
      const th = el('th');
      th.scope = 'row';
      th.title = who(r);
      th.appendChild(el('span', 'bm-cov-name', r.name));
      th.appendChild(el('span', 'bm-cov-eff' + (r.effort ? '' : ' is-none'), EFFORT_LABEL[r.effort] || r.effort));
      if (r.vendor && first) th.appendChild(el('span', 'bm-cov-vendor', r.vendor));
      tr.appendChild(th);
      kindIds.forEach(function (k) {
        const td = el('td');
        const b = el('button', 'bm-cov-cell');
        b.type = 'button';
        const ids = r.runs[k];
        if (ids) {
          b.classList.add('is-done');
          b.innerHTML = CHECK;
          if (ids.length > 1) { b.classList.add('is-many'); b.dataset.n = ids.length; }
          b.title = KINDS[k] + ' · ' + who(r) + ': ' + ids.join(', ') + '. Click to edit.';
          b.setAttribute('aria-label', KINDS[k] + ' for ' + who(r) + ' is added. Edit it');
          b.dataset.edit = ids[0];
        } else {
          b.textContent = '+';
          b.setAttribute('aria-label', 'Generate ' + KINDS[k] + ' for ' + who(r));
          b.title = 'Generate ' + KINDS[k] + ' for ' + who(r) + ' on a server key. Shift+click to paste it in.';
          b.dataset.kind = k;
        }
        b._row = r;
        td.appendChild(b);
        tr.appendChild(td);
      });
      tr.appendChild(el('td', 'bm-cov-total' + (r.done >= kindIds.length ? ' is-full' : ''),
        r.done + '/' + kindIds.length));
      frag.appendChild(tr);
    });
    rowsEl.appendChild(frag);
    empty.hidden = shown.length > 0;
    const models = {};
    rows.forEach(function (r) { models[r.key] = 1; });
    const runs = rows.reduce(function (n, r) { return n + r.done; }, 0);
    count.textContent = Object.keys(models).length + ' models · ' + rows.length +
      ' model + effort rows · ' + runs + ' runs' +
      (shown.length !== rows.length ? ' · showing ' + shown.length : '');
  }

  function load() {
    return fetch('/admin/benchmarks/entries', { credentials: 'same-origin' })
      .then(function (r) { return r.json(); })
      .then(function (j) { rows = build(j.entries || []); render(); })
      .catch(function () { count.textContent = 'Could not load the tests.'; });
  }

  rowsEl.addEventListener('click', function (e) {
    const b = e.target.closest('.bm-cov-cell');
    if (!b) return;
    if (b.dataset.edit) { if (window.lumaBmUpload) window.lumaBmUpload.edit(b.dataset.edit); return; }
    const r = b._row, k = b.dataset.kind;
    if (!e.shiftKey && window.lumaBgAdd) {
      window.lumaBgAdd({ kind: k, model: r.name, effort: r.effort, effortLabel: EFFORT_LABEL[r.effort], vendor: r.vendor });
      return;
    }
    if (!window.lumaBmUpload) return;
    window.lumaBmUpload.add({
      kind: k, model: r.name, effort: r.effort, vendor: r.vendor,
      id: r.slug ? [k, r.slug, r.effort].filter(Boolean).join('_') : '',
    });
  });
  search.addEventListener('input', render);
  incomplete.addEventListener('change', render);
  dlg.addEventListener('click', function (e) {
    if (e.target.closest('[data-close]') || e.target === dlg) dlg.close();
  });
  document.addEventListener('bm-uploaded', function () { if (dlg.open) load(); });
  btn.addEventListener('click', function () {
    renderHead();
    dlg.showModal();
    search.focus();
    load();
  });
})();
''';

  static const _bmCss = r'''
.bm-dialog{width:min(640px,calc(100vw - 32px))}
.bm-dialog form{display:flex;flex-direction:column;min-height:0}
.bm-grid{display:grid;grid-template-columns:1fr 1fr;gap:14px;padding:6px 22px 18px;overflow:auto}
.bm-field{display:flex;flex-direction:column;gap:6px;font-size:12.5px;color:#9b94b3;min-width:0}
.bm-field .bn-input{min-width:0;flex:none;width:100%;box-sizing:border-box}
.bm-wide{grid-column:1/-1}
.bm-paste{min-height:110px;resize:vertical;font-family:ui-monospace,Consolas,monospace;font-size:12px;white-space:pre;overflow:auto}
.bm-field[hidden]{display:none}
.bm-preview{background:#12101e;border:1px solid #241e36;border-radius:9px;padding:10px 12px;color:#ece8f7;font-size:13.5px}
@media (max-width:700px){.bm-grid{grid-template-columns:1fr;padding-left:14px;padding-right:14px}}
.bm-cov-legend{display:inline-flex;align-items:center;gap:14px;font-size:12px;color:#9b94b3}
.bm-cov-legend>span{display:inline-flex;align-items:center;gap:6px}
.bm-cov-dot{display:inline-block;width:11px;height:11px;border-radius:3px;border:1px dashed #4d4670}
.bm-cov-dot.is-done{background:#7ee08a;border:0}
.bm-cov-wrap{overflow:auto;min-height:200px;flex:1 1 auto;padding:0 0 12px}
.bm-cov{border-collapse:separate;border-spacing:0;font-size:12.5px;width:max-content;min-width:100%}
.bm-cov th,.bm-cov td{padding:0;border-bottom:1px solid #1e1930}
.bm-cov thead th{position:sticky;top:0;z-index:2;background:#151122;color:#9b94b3;font-weight:600;font-size:11.5px;padding:10px 4px 8px;vertical-align:bottom;white-space:nowrap}
.bm-cov thead th.bm-cov-col{width:62px;max-width:62px;white-space:normal;line-height:1.2;text-align:center;text-transform:none;letter-spacing:normal}
.bm-cov thead th.bm-cov-model{left:0;z-index:3;text-align:left;padding-left:22px}
.bm-cov tbody th{position:sticky;left:0;z-index:1;background:#151122;text-align:left;font-weight:500;text-transform:none;letter-spacing:normal;font-size:13px;padding:5px 14px 5px 22px;white-space:nowrap;max-width:320px;overflow:hidden;text-overflow:ellipsis}
.bm-cov tbody tr:hover th,.bm-cov tbody tr:hover td{background:#1a1530}
.bm-cov tr.bm-cov-first th,.bm-cov tr.bm-cov-first td{border-top:1px solid #2d2645}
.bm-cov-name{color:#ece8f7}
.bm-cov tr:not(.bm-cov-first) .bm-cov-name{color:transparent}
.bm-cov-eff{display:inline-block;margin-left:8px;padding:1px 7px;border-radius:99px;background:#1f1a33;color:#b4addc;font-size:11px;font-weight:600}
.bm-cov-eff.is-none{background:transparent;color:#6f6890;font-weight:500}
.bm-cov-vendor{color:#6f6890;font-size:11.5px;margin-left:8px}
.bm-cov td{text-align:center}
.bm-cov-cell{display:inline-flex;align-items:center;justify-content:center;width:30px;height:26px;margin:2px;border-radius:7px;border:1px dashed #2d2645;background:transparent;color:#4d4670;cursor:pointer;font:inherit;padding:0}
.bm-cov-cell:hover{border-color:#8a7ee0;color:#b9b0f5;background:rgba(138,126,224,.1)}
.bm-cov-cell:focus-visible{outline:2px solid #8a7ee0;outline-offset:1px}
.bm-cov-cell.is-done{border:0;background:rgba(126,224,138,.16);color:#7ee08a}
.bm-cov-cell.is-done:hover{background:rgba(126,224,138,.28)}
.bm-cov-cell.is-many::after{content:attr(data-n);font-size:9.5px;align-self:flex-start;margin-top:2px}
.bm-cov-cell .bn-ico{width:14px;height:14px;margin:0}
.bm-cov td.bm-cov-total{color:#9b94b3;font-variant-numeric:tabular-nums;padding:0 22px 0 10px;text-align:right;white-space:nowrap}
.bm-cov td.bm-cov-total.is-full{color:#7ee08a}
.bm-cov thead th.bm-cov-total{text-align:right;padding-right:22px}
@media (max-width:700px){.bm-cov tbody th,.bm-cov thead th.bm-cov-model{padding-left:14px;max-width:170px}.bm-cov-vendor,.bm-cov-legend{display:none}}
''';

  /// The Inbox tab's benchmark report buttons and the Unhide buttons: post
  /// in the background so a decision takes effect without reloading the
  /// dashboard. The decided card goes at once; the hidden and decided tables
  /// and the Inbox count are then swapped in from a fresh render of /admin.
  static const _adminBenchmarkReportsScript = r'''
(function () {
  const emptyHtml =
    '<div class="empty">No reports waiting. New ones show up here.</div>';

  const dismissAllId = 'benchmark-reports-dismiss-all';

  function inInbox(form) {
    return form.id === dismissAllId || !!form.closest('.inbox-item');
  }

  function affectedItems(form, decision) {
    if (form.id === dismissAllId) {
      return Array.from(document.querySelectorAll(
        '#benchmark-reports .inbox-item'));
    }
    const item = form.closest('.inbox-item');
    if (item) {
      if (decision === 'dismiss') return [item];
      const kind = item.dataset.reportKind;
      const contestant = item.dataset.reportContestant;
      return Array.from(document.querySelectorAll(
        '#benchmark-reports .inbox-item')).filter(function (el) {
        return el.dataset.reportKind === kind &&
          el.dataset.reportContestant === contestant;
      });
    }
    const row = form.closest('tr');
    return row ? [row] : [];
  }

  function syncEmptyState() {
    const list = document.querySelector('#benchmark-reports .inbox-list');
    if (!list) return;
    const left = Array.from(list.querySelectorAll('.inbox-item'))
      .some(function (el) { return !el.hidden; });
    let empty = list.parentNode.querySelector(':scope > .empty');
    if (!left && !empty) {
      list.insertAdjacentHTML('afterend', emptyHtml);
    } else if (left && empty) {
      empty.remove();
    }
    list.hidden = !left;
    const dismissAll = document.getElementById(dismissAllId);
    if (dismissAll) dismissAll.hidden = !left;
  }

  function refreshTables() {
    fetch('/admin', { credentials: 'same-origin' })
      .then(function (r) { return r.ok ? r.text() : Promise.reject(); })
      .then(function (html) {
        const doc = new DOMParser().parseFromString(html, 'text/html');
        ['benchmark-hidden', 'benchmark-decided'].forEach(function (id) {
          const fresh = doc.getElementById(id);
          const live = document.getElementById(id);
          if (fresh && live) live.replaceWith(document.importNode(fresh, true));
        });
        const tab = document.querySelector('.tab-btn[data-tab="inbox"]');
        const freshTab = doc.querySelector('.tab-btn[data-tab="inbox"]');
        if (tab && freshTab) {
          const count = tab.querySelector('.tab-count');
          const freshCount = freshTab.querySelector('.tab-count');
          if (count && freshCount) count.textContent = freshCount.textContent;
          else if (count) count.remove();
          else if (freshCount) tab.appendChild(document.importNode(freshCount, true));
        }
      })
      .catch(function () {});
  }

  document.addEventListener('submit', function (e) {
    const form = e.target;
    if (e.defaultPrevented || !(form instanceof HTMLFormElement) ||
        !form.hasAttribute('data-instant-report')) return;
    e.preventDefault();
    const submitter = e.submitter;
    const body = new URLSearchParams(new FormData(form));
    if (submitter && submitter.name) body.set(submitter.name, submitter.value);
    const items = affectedItems(form, body.get('decision'));
    const buttons = form.querySelectorAll('button');
    buttons.forEach(function (b) { b.disabled = true; });
    items.forEach(function (el) { el.hidden = true; });
    if (inInbox(form)) syncEmptyState();

    fetch(form.action, {
      method: 'POST',
      credentials: 'same-origin',
      headers: {
        'Accept': 'application/json',
        'Content-Type': 'application/x-www-form-urlencoded',
      },
      body: body.toString(),
    }).then(function (r) {
      const isJson = (r.headers.get('content-type') || '').includes('json');
      if (!isJson) throw new Error('Signed out? Reload the dashboard and try again.');
      return r.json().catch(function () { return {}; }).then(function (j) {
        if (!r.ok) {
          if (r.status === 404 && j.error === 'not_found' &&
              body.has('decision')) {
            history.replaceState(history.state, '', '#benchmark-reports');
            window.location.reload();
            return;
          }
          throw new Error((j && j.message) || ('Request failed (' + r.status + ')'));
        }
        items.forEach(function (el) { el.remove(); });
        refreshTables();
      });
    }).catch(function (err) {
      buttons.forEach(function (b) { b.disabled = false; });
      items.forEach(function (el) { el.hidden = false; });
      if (inInbox(form)) syncEmptyState();
      alert(err && err.message ? err.message : 'That did not go through.');
    });
  });
})();
''';

  /// The scenes card's "Pull from GitHub" button and the line under it
  /// saying what the last pull from the benchmarks repository did.
  static const _adminBenchmarkPullScript = r'''
(function () {
  const btn = document.getElementById('bmPullBtn');
  const line = document.getElementById('bmPullStatus');
  const unlisted = document.getElementById('bmPullUnlisted');
  const unlistedIds = document.getElementById('bmPullUnlistedIds');
  if (!btn || !line) return;
  function list(ids) {
    return ids.length > 6 ? ids.slice(0, 6).join(', ') + ' and ' + (ids.length - 6) + ' more' : ids.join(', ');
  }
  const allBtn = document.getElementById('bmManifestAllBtn');
  const manifestLine = document.getElementById('bmManifestStatus');
  let adding = false;
  function show(j) {
    const ids = j && j.last && j.last.unlisted || [];
    if (unlisted && unlistedIds) {
      unlisted.hidden = !ids.length;
      unlistedIds.replaceChildren.apply(unlistedIds, ids.map(function (id) {
        const row = document.createElement('div');
        row.className = 'bm-unlisted-row';
        const code = document.createElement('code');
        code.textContent = id;
        const add = document.createElement('button');
        add.type = 'button';
        add.className = 'btn btn-ghost btn-sm';
        add.textContent = 'Add to manifest';
        add.disabled = adding;
        add.addEventListener('click', function () { addToManifest([id]); });
        row.append(code, add);
        return row;
      }));
      if (allBtn) {
        allBtn.disabled = adding;
        allBtn.textContent = ids.length > 1 ? 'Add all ' + ids.length + ' to manifest' : 'Add to manifest';
      }
    }
    if (!j || j.enabled === false) {
      line.textContent = (j && j.problem) || '';
      btn.disabled = !!(j && j.enabled === false);
      return;
    }
    const last = j.last;
    if (!last) { line.textContent = j.running ? 'Pulling from GitHub…' : ''; return; }
    const when = new Date(last.atMs).toLocaleTimeString();
    const parts = [];
    if (last.error) parts.push('Pull failed: ' + last.error);
    if (last.pulled && last.pulled.length) parts.push('pulled ' + last.pulled.length + ' (' + list(last.pulled) + '), banners re-rendering');
    if (last.kept && last.kept.length) parts.push('kept the server copy of ' + list(last.kept));
    const failed = Object.keys(last.failed || {});
    if (failed.length) parts.push('refused ' + failed.map(function (id) { return id + ': ' + last.failed[id]; }).join('; '));
    if (!parts.length) parts.push(last.upToDate ? 'up to date' : 'nothing changed');
    line.textContent = 'GitHub pull at ' + when + ': ' + parts.join(' · ');
  }
  function checkStatus() {
    fetch('/admin/benchmarks/pull').then(function (r) { return r.json(); }).then(function (j) {
      show(j);
      if (j.running) setTimeout(checkStatus, 2000);
    }).catch(function () {});
  }
  function addToManifest(ids) {
    if (adding) return;
    adding = true;
    unlisted.querySelectorAll('button').forEach(function (b) { b.disabled = true; });
    manifestLine.textContent = 'Committing manifest.json and pulling ' + (ids ? ids.join(', ') : 'every scene') + '…';
    fetch('/admin/benchmarks/manifest', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(ids ? { ids: ids } : {}),
    }).then(function (r) { return r.json(); }).then(function (j) {
      if (j.error) { manifestLine.textContent = 'Not added: ' + (j.error.message || j.message || j.error); return; }
      const parts = [];
      if (j.added && j.added.length) parts.push('Added ' + list(j.added) + ' to manifest.json');
      const skipped = Object.keys(j.skipped || {});
      if (skipped.length) parts.push('skipped ' + skipped.map(function (id) { return id + ' (' + j.skipped[id] + ')'; }).join(', '));
      manifestLine.textContent = parts.join(' · ') || 'Nothing to add.';
      if (j.commitUrl) {
        const a = document.createElement('a');
        a.href = j.commitUrl; a.target = '_blank'; a.rel = 'noopener';
        a.textContent = 'View commit';
        manifestLine.append(' ', a);
      }
      if (j.last) show(j);
    }).catch(function (e) {
      manifestLine.textContent = 'Not added: ' + e;
    }).finally(function () {
      adding = false;
      unlisted.querySelectorAll('button').forEach(function (b) { b.disabled = false; });
    });
  }
  if (allBtn && unlisted) allBtn.addEventListener('click', function () { addToManifest(null); });
  checkStatus();
  btn.addEventListener('click', function () {
    btn.disabled = true;
    line.textContent = 'Pulling from GitHub…';
    fetch('/admin/benchmarks/pull', { method: 'POST' })
      .then(function (r) { return r.json(); })
      .then(function (j) { show(j.last ? j : { last: { atMs: Date.now(), error: (j.error && j.error.message) || j.message || 'unknown error' } }); })
      .catch(function (e) { line.textContent = 'Pull failed: ' + e; })
      .finally(function () { btn.disabled = false; });
  });
})();
''';

  /// The upload dialog derives the roster id and display name, then posts
  /// the raw scene file to /admin/benchmarks/upload.
  static const _adminBenchmarkUploadScript = r'''
(function () {
  const $ = (id) => document.getElementById(id);
  const btn = $('bmUploadBtn');
  const dlg = $('bmUpload');
  if (!btn || !dlg || typeof dlg.showModal !== 'function') return;
  const form = $('bmForm');
  const kind = $('bmKind'), vendor = $('bmVendor'), model = $('bmModel');
  const effort = $('bmEffort'), desc = $('bmDesc'), file = $('bmFile');
  const idBox = $('bmId'), status = $('bmStatus'), submit = $('bmSubmit');
  const summary = $('bmUploadSummary');
  const entryPick = $('bmEntry');
  let idEdited = false;
  let maxBytes = 60 * 1024 * 1024;
  let entries = [];
  const OFFICE_EXT = { excel_workbook: 'xlsx', powerpoint_deck: 'pptx', word_document: 'docx' };
  const KIND_LABEL = { pagoda: 'Pagoda', engine: 'Engine', pc: 'PC', cathedral: 'Cathedral', keyboard: 'Keyboard', cruise_ship: 'Cruise Ship', server_rack: 'Server Rack', sports_car: 'Sports Car', train_world: 'Train World', world_timeline: 'World Timeline', fluid_sim: 'Fluid Sim', galaxy: 'Galaxy', cruise_port: 'Cruise Port', website_landing_page: 'Website landing page', website_3d_showcase: '3D Showcase Website', website_luma: 'luma Website', butterfly_knife: 'Butterfly Knife', weapon_skin: 'Weapon Skin', deagle_skin: 'Desert Eagle Skin', m4a1s_skin: 'M4A1-S Skin', xm1014_skin: 'XM1014 Skin', motherboard_pcb: 'Motherboard PCB', lego_scene: 'LEGO Scene', transport_hub: 'Transport Hub City', minecraft_models: 'Minecraft Models', minecraft_clone: 'Minecraft Clone', fighter_jet: 'Fighter Jet', weather_sim: 'Weather Simulation', medieval_battle_film: 'Medieval Battle Film', space_battle_film: 'Space Battle Film', night_drive_film: 'Cyberpunk Night Drive', ascii_animations: 'ASCII Animations', cyberpunk_svg: 'Cyberpunk SVG', asset_threejs: '3D Model', asset_blender: 'Blender Model', excel_workbook: 'Excel Workbook', powerpoint_deck: 'PowerPoint Deck', word_document: 'Word Document', transit_launch: 'Longitude Launch Package', scaledown_transit: 'Longitude (ScaleDown tools)', bug_fixing: 'Bug Fixing', data_analysis: 'Data Analysis', document_understanding: 'Document Understanding', planning_optimization: 'Planning and Optimization', security_review: 'Security Review' };

  function editing() {
    return entries.find(function (e) { return e.id === entryPick.value; }) || null;
  }
  function loadEntries() {
    return fetch('/admin/benchmarks/entries').then(function (r) { return r.json(); })
      .then(function (j) {
        const keep = entryPick.value;
        // "Add models" assets are managed in their own dialog.
        entries = (j.entries || []).filter(function (e) { return !/^asset_/.test(e.kind); }).sort(function (a, b) {
          return a.kind === b.kind ? a.model.localeCompare(b.model) : a.kind.localeCompare(b.kind);
        });
        entryPick.innerHTML = '<option value="">New test</option>';
        entries.forEach(function (e) {
          const o = document.createElement('option');
          o.value = e.id;
          o.textContent = (KIND_LABEL[e.kind] || e.kind) + ' · ' + e.model + ' (' + e.id + ')';
          entryPick.appendChild(o);
        });
        entryPick.value = keep;
      })
      .catch(function () {});
  }
  // Picking an entry fills the form with its roster fields and locks what
  // names the scene; the file becomes optional (only to replace the scene).
  function applyEntry() {
    const e = editing();
    kind.disabled = idBox.disabled = !!e;
    $('bmUploadTitle').textContent = e ? 'Edit a test' : 'Upload a test';
    $('bmFileLabel').textContent = e ? 'Replace file (optional)' : 'File';
    submit.textContent = e ? 'Save' : 'Upload';
    if (e) {
      kind.value = e.kind;
      model.value = e.model;
      effort.value = '';
      vendor.value = e.vendor || '';
      if (vendor.value !== (e.vendor || '')) vendor.value = '';
      desc.value = e.description || '';
      idBox.value = e.id;
      idEdited = true;
    } else {
      form.reset();
      idEdited = false;
    }
    file.value = '';
    $('bmPaste').value = '';
    refresh();
  }
  entryPick.addEventListener('change', applyEntry);

  function slug(s) {
    return s.toLowerCase().replace(/\([^)]*\)/g, ' ').replace(/\./g, '')
      .replace(/[^a-z0-9]+/g, '_').replace(/^_+|_+$/g, '');
  }
  function displayName() {
    const m = model.value.trim();
    const e = effort.options[effort.selectedIndex];
    return m && effort.value ? m + ' (' + e.text + ')' : m;
  }
  function refresh() {
    if (!idEdited) {
      const s = slug(model.value);
      idBox.value = s ? [kind.value, s, effort.value].filter(Boolean).join('_') : '';
    }
    file.accept = kind.value === 'cathedral' ? '.glb'
      : '.html,.htm' + (OFFICE_EXT[kind.value] ? ',.' + OFFICE_EXT[kind.value] : '');
    $('bmPasteField').hidden = kind.value === 'cathedral';
    $('bmPreviewName').textContent = displayName() || '—';
    $('bmPreviewVendor').textContent = vendor.value
      ? 'by ' + vendor.options[vendor.selectedIndex].text : '';
  }
  [kind, effort, model, vendor].forEach(function (el) {
    el.addEventListener('input', refresh);
    el.addEventListener('change', refresh);
  });
  idBox.addEventListener('input', function () { idEdited = idBox.value !== ''; });

  dlg.addEventListener('click', function (e) {
    if (e.target.closest('[data-close]') || e.target === dlg) dlg.close();
  });

  // [prefill] comes from the coverage grid's empty cells: the test, the
  // model's name as the roster already spells it, the effort, the company
  // and the id its other runs use. [editId] from its filled ones.
  function open(prefill, editId) {
    status.textContent = '';
    submit.disabled = false;
    entryPick.value = '';
    applyEntry();
    if (prefill) {
      kind.value = prefill.kind || kind.value;
      model.value = prefill.model || '';
      effort.value = prefill.effort || '';
      if (effort.value !== (prefill.effort || '')) effort.value = '';
      vendor.value = prefill.vendor || '';
      if (vendor.value !== (prefill.vendor || '')) vendor.value = '';
      idEdited = false;
      refresh();
      if (prefill.id) { idBox.value = prefill.id; idEdited = true; }
    }
    dlg.showModal();
    if (prefill) $('bmPaste').focus();
    loadEntries().then(function () {
      if (editId) { entryPick.value = editId; applyEntry(); }
    });
    fetch('/admin/benchmarks/upload/status').then(function (r) { return r.json(); })
      .then(function (j) {
        if (j.maxBytes) maxBytes = j.maxBytes;
        $('bmGithubNote').textContent = j.github
          ? 'Commits to ' + j.repo + ' (' + j.branch + ') with [skip ci].'
          : (j.problem || 'GitHub is not set up (LUMA_BENCHMARK_GITHUB_TOKEN) — the scene only goes live on this server.');
      })
      .catch(function () { $('bmGithubNote').textContent = ''; });
  }
  btn.addEventListener('click', function () { open(); });
  window.lumaBmUpload = {
    add: function (prefill) { open(prefill); },
    edit: function (id) { open(null, id); },
  };

  form.addEventListener('submit', function (e) {
    e.preventDefault();
    const edit = editing();
    const pasted = kind.value === 'cathedral' ? '' : $('bmPaste').value.trim();
    const picked = file.files && file.files[0];
    // A picked file wins; otherwise the pasted page goes up as the file.
    // Editing without either sends no body: only the roster fields change.
    const f = picked || (pasted
      ? new Blob([pasted], { type: 'text/html' }) : null);
    if (!f && !edit) {
      status.textContent = kind.value === 'cathedral'
        ? 'Pick the .glb file.' : 'Pick a file or paste the HTML.';
      return;
    }
    if (f && f.size > maxBytes) {
      status.textContent = 'That file is over ' + Math.round(maxBytes / 1048576) + ' MB.';
      return;
    }
    const office = OFFICE_EXT[kind.value];
    const want = kind.value === 'cathedral' ? /\.glb$/i
      : office ? new RegExp('\\.(html?|' + office + ')$', 'i') : /\.html?$/i;
    if (picked && !want.test(picked.name)) {
      status.textContent = kind.value === 'cathedral'
        ? 'The Cathedral test takes a .glb file.'
        : office ? 'This test takes a .' + office + ' file, or the model\'s .html reply.'
        : 'This test takes an .html file.';
      return;
    }
    const q = new URLSearchParams({
      kind: kind.value, id: idBox.value.trim(), model: displayName(),
      vendor: vendor.value, description: desc.value.trim(),
    });
    submit.disabled = true;
    status.textContent = f
      ? 'Uploading ' + (f.size / 1048576).toFixed(1) + ' MB…' : 'Saving…';
    fetch('/admin/benchmarks/upload?' + q.toString(), {
      method: 'POST', credentials: 'same-origin',
      headers: { 'Content-Type': 'application/octet-stream' }, body: f || '',
    }).then(function (r) {
      return r.json().then(function (j) { return { ok: r.ok, j: j }; });
    }).then(function (res) {
      submit.disabled = false;
      if (!res.ok) {
        status.textContent = (res.j && (res.j.message || res.j.error)) || 'Upload failed.';
        return;
      }
      const j = res.j;
      let line = j.id + (edit ? ' saved.' : ' is live.');
      if (j.github === 'committed') line += ' Committed to GitHub.';
      else if (j.github === 'failed') line += ' GitHub commit failed: ' + j.githubError;
      else line += ' Not pushed (no GitHub token).';
      if (j.render === 'started') line += ' Banner rendering.';
      else if (j.render === 'queued') line += ' Banner queued.';
      summary.textContent = line;
      if (j.commitUrl) {
        const a = document.createElement('a');
        a.href = j.commitUrl; a.target = '_blank'; a.rel = 'noopener';
        a.textContent = ' View commit';
        summary.appendChild(a);
      }
      document.dispatchEvent(new CustomEvent('bm-uploaded', { detail: { id: j.id } }));
      if (j.github === 'failed') { status.textContent = line; return; }
      entryPick.value = '';
      applyEntry();
      dlg.close();
    }).catch(function () {
      submit.disabled = false;
      status.textContent = 'Upload failed — network error.';
    });
  });
})();
''';

  /// The banner card's two dialogs: the catalog of every scene (pick some,
  /// re-render them) and the framing editor (fly the scene's own camera to
  /// the shot you want, save, and that scene re-renders with it).
  static const _bnDialogsHtml =
      '<dialog id="bnCatalog" class="bn-dialog" aria-labelledby="bnCatalogTitle">'
      '<div class="bn-dlg-head"><div><h2 id="bnCatalogTitle">Banner catalog</h2>'
      '<div id="bnCatalogCount" class="bn-dlg-sub">Loading scenes…</div></div>'
      '<button type="button" class="bn-icon-btn" data-close aria-label="Close">'
      '$_bnCloseIcon</button></div>'
      '<div class="bn-toolbar">'
      '<input id="bnSearch" class="bn-input" type="search" '
      'placeholder="Search model or id" aria-label="Search scenes" autocomplete="off">'
      '<div id="bnKinds" class="range-tabs bn-kinds" role="group" '
      'aria-label="Test kind"></div>'
      '<label class="bn-check"><input id="bnMissingOnly" type="checkbox"> '
      'Missing only</label>'
      '<label class="bn-check"><input id="bnFramedOnly" type="checkbox"> '
      'Hand-framed</label>'
      '<label class="bn-check"><input id="bnFailedOnly" type="checkbox"> '
      'Failed only</label>'
      '<span class="bn-spacer"></span>'
      '<button id="bnSelectShown" type="button" class="btn btn-ghost btn-sm">'
      'Select shown</button>'
      '<button id="bnClear" type="button" class="btn btn-ghost btn-sm">'
      'Clear</button></div>'
      '<div id="bnGrid" class="bn-grid" aria-live="off"></div>'
      '<div class="bn-dlg-foot">'
      '<span id="bnSelCount" class="bn-foot-note" aria-live="polite">'
      'Nothing selected</span>'
      '<button id="bnRenderSelected" type="button" class="btn btn-primary" '
      'disabled>Re-render selected</button></div>'
      '</dialog>'
      '<dialog id="bnFramer" class="bn-dialog bn-dialog--wide" '
      'aria-labelledby="bnFramerTitle">'
      '<div class="bn-dlg-head"><div><h2 id="bnFramerTitle">Frame banner</h2>'
      '<div id="bnFramerSub" class="bn-dlg-sub"></div></div>'
      '<button type="button" class="bn-icon-btn" data-close aria-label="Close">'
      '$_bnCloseIcon</button></div>'
      '<div class="bn-framer-bar">'
      '<div id="bnViewModes" class="range-tabs bn-modes" role="group" '
      'aria-label="What the frame shows">'
      '<button type="button" class="range-btn active" data-mode="live" '
      'aria-pressed="true">Your camera</button>'
      '<button type="button" class="range-btn" data-mode="auto" '
      'aria-pressed="false">Auto framing</button>'
      '<button type="button" class="range-btn" data-mode="saved" '
      'aria-pressed="false">Saved framing</button></div>'
      '<label class="bn-check"><input id="bnThirds" type="checkbox" checked> '
      'Thirds grid</label></div>'
      '<div id="bnStageWrap" class="bn-stage-wrap"><div id="bnStage" class="bn-stage">'
      '<iframe id="bnSceneFrame" title="Scene" width="1120" height="700" '
      'sandbox="allow-scripts allow-pointer-lock"></iframe>'
      '<div id="bnThirdsGrid" class="bn-thirds" aria-hidden="true"></div>'
      '<div id="bnStageMsg" class="bn-stage-msg">Loading scene…</div>'
      '</div></div>'
      '<p class="bn-help">Move with the scene\'s own controls — usually drag '
      'to orbit, scroll to zoom, right-drag to pan. The frame is exactly the '
      'banner (1120 × 700). The time of day is still picked at render time: '
      'the brightest daylight.</p>'
      '<div class="bn-dlg-foot">'
      '<span id="bnFrameStatus" class="bn-foot-note" aria-live="polite"></span>'
      '<button id="bnFrameReset" type="button" class="btn btn-danger btn-sm" '
      'hidden>Reset to auto</button>'
      '<button type="button" class="btn btn-ghost" data-close>Cancel</button>'
      '<button id="bnFrameSave" type="button" class="btn btn-primary" disabled>'
      'Save &amp; re-render</button></div>'
      '</dialog>';

  static const _bannersCss = r'''
.bn-ico{width:15px;height:15px;fill:none;stroke:currentColor;stroke-width:1.8;stroke-linecap:round;stroke-linejoin:round;flex:none}
.btn .bn-ico{margin-right:7px}
.bn-progress{margin-top:12px}
.bn-progress[hidden]{display:none}
.bn-progress-head{display:flex;justify-content:space-between;gap:12px;font-size:12.5px;color:#cdc7e2;margin-bottom:7px;font-variant-numeric:tabular-nums}
.bn-bar{position:relative;height:8px;border-radius:99px;background:#241f38;overflow:hidden}
.bn-bar-fill{position:absolute;inset:0 auto 0 0;width:0;border-radius:99px;background:linear-gradient(90deg,#8a7ee0,#a89bf0);transition:width .6s cubic-bezier(.2,.8,.2,1)}
.bn-bar.is-live .bn-bar-fill::after{content:"";position:absolute;inset:0;background:linear-gradient(90deg,transparent,rgba(255,255,255,.28),transparent);transform:translateX(-100%);animation:bn-sheen 1.6s ease-in-out infinite}
.bn-bar.is-done .bn-bar-fill{background:#7ee08a}
.bn-bar.is-warn .bn-bar-fill{background:#e0c87e}
@keyframes bn-sheen{to{transform:translateX(100%)}}
@media (prefers-reduced-motion:reduce){.bn-bar-fill{transition:none}.bn-bar.is-live .bn-bar-fill::after{animation:none}}
.bn-dialog{background:#151122;color:#ece8f7;border:1px solid #2d2645;border-radius:16px;padding:0;width:min(1180px,calc(100vw - 32px));max-height:calc(100dvh - 32px);box-shadow:0 24px 64px rgba(0,0,0,.6)}
.bn-dialog[open]{display:flex;flex-direction:column}
.bn-dialog::backdrop{background:rgba(8,6,16,.62);backdrop-filter:blur(3px)}
.bn-dialog--wide{width:min(1240px,calc(100vw - 32px))}
.bn-dlg-head{display:flex;align-items:flex-start;justify-content:space-between;gap:16px;padding:18px 22px 12px}
.bn-dlg-head h2{margin:0;font-size:17px}
.bn-dlg-sub{color:#9b94b3;font-size:12.5px;margin-top:4px;font-variant-numeric:tabular-nums}
.bn-icon-btn{display:inline-flex;align-items:center;justify-content:center;width:40px;height:40px;border-radius:10px;border:1px solid transparent;background:transparent;color:#b4addc;cursor:pointer;flex:none}
.bn-icon-btn:hover{background:#1c1730;border-color:#2d2645;color:#ece8f7}
.bn-icon-btn:focus-visible,.bn-tile:focus-within{outline:2px solid #8a7ee0;outline-offset:2px}
.bn-icon-btn .bn-ico{width:18px;height:18px}
.bn-icon-btn--sm{width:34px;height:34px}
.bn-dialog{color-scheme:dark}
.bn-dlg-scroll{min-height:0;overflow-y:auto}
.bn-dlg-sec{margin:0;font-size:12px;font-weight:700;letter-spacing:.06em;text-transform:uppercase;color:#9b94b3}
.bn-dlg-body{padding:2px 22px 20px;display:grid;gap:14px}
.bn-dlg-body .muted{margin:0;font-size:12.5px;line-height:1.5;color:#9b94b3}
.bn-field{display:grid;gap:6px;font-size:13px;font-weight:600;color:#cdc7e2}
.bn-field .bn-input{width:100%;min-width:0;box-sizing:border-box;flex:none}
.bn-rule{border:0;border-top:1px solid #241e36;margin:0}
.bn-toolbar{display:flex;flex-wrap:wrap;gap:10px;align-items:center;padding:0 22px 14px;border-bottom:1px solid #241e36}
.bn-toolbar .range-tabs{margin:0}
.bn-input{background:#1a1530;color:#ece8f7;border:1px solid #2d2645;border-radius:9px;padding:9px 12px;font:inherit;font-size:13px;min-width:220px;flex:0 1 260px;outline:none}
.bn-input:focus{border-color:#8a7ee0}
.bn-check{display:inline-flex;align-items:center;gap:7px;font-size:13px;color:#cdc7e2;cursor:pointer;min-height:36px;user-select:none}
.bn-check input{accent-color:#8a7ee0;width:16px;height:16px;cursor:pointer}
.bn-spacer{flex:1}
.bn-dialog [hidden]{display:none!important}
/* max-content rows: in a height-capped scroll box, auto rows shrink
   overflow:hidden tiles to fit instead of letting the box scroll. */
.bn-grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(210px,1fr));grid-auto-rows:max-content;align-content:start;gap:14px;padding:16px 22px;overflow:auto;min-height:200px;flex:1 1 auto}
.bn-empty{grid-column:1/-1;color:#8d86a8;font-size:13px;text-align:center;padding:40px 0}
.bn-tile{position:relative;display:flex;flex-direction:column;background:#12101e;border:1px solid #241e36;border-radius:12px;overflow:hidden;transition:border-color .15s,background .15s}
.bn-tile:hover{border-color:#3a3160}
.bn-tile.is-selected{border-color:#8a7ee0;background:#18132b}
.bn-thumb{position:relative;display:block;aspect-ratio:16/10;background:#0e0c18;cursor:pointer}
.bn-thumb img{width:100%;height:100%;object-fit:cover;display:block}
.bn-noimg{position:absolute;inset:0;display:flex;align-items:center;justify-content:center;color:#6f6890;font-size:12px;background:repeating-linear-gradient(135deg,#12101e 0 10px,#151225 10px 20px)}
.bn-thumb input{position:absolute;top:8px;left:8px;width:20px;height:20px;margin:0;accent-color:#8a7ee0;cursor:pointer;z-index:1}
.bn-thumb::before{content:"";position:absolute;top:4px;left:4px;width:28px;height:28px;border-radius:8px;background:rgba(10,8,20,.55)}
.bn-tile-job{position:absolute;right:8px;top:8px}
.bn-tile-meta{padding:10px 12px 4px;min-width:0}
.bn-tile-name{font-size:13.5px;font-weight:600;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.bn-tile-id{font-size:11.5px;color:#8d86a8;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;font-family:ui-monospace,Consolas,monospace}
.bn-tile-tags{display:flex;flex-wrap:wrap;gap:5px;margin-top:7px}
.bn-tile-tags .badge{background:#1f1a33;color:#b4addc}
.bn-tile-tags .badge.accent{background:rgba(138,126,224,.16);color:#b9b0f5}
.bn-tile-tags .badge.warn{background:rgba(224,200,126,.12);color:#e0c87e}
.bn-tile-tags .badge.err{background:rgba(224,126,126,.14);color:#f0a0a0}
.bn-tile-err{margin-top:7px;font-size:11.5px;line-height:1.4;color:#f0a0a0;font-family:ui-monospace,Consolas,monospace;display:-webkit-box;-webkit-line-clamp:3;-webkit-box-orient:vertical;overflow:hidden;word-break:break-word}
.bn-problems{margin-top:16px}
.bn-problems[hidden]{display:none}
.bn-problems-head{display:flex;align-items:baseline;gap:10px}
.bn-problems-head .muted{font-size:12.5px}
.bn-problems-help{margin:4px 0 10px;font-size:12.5px;line-height:1.5}
.bn-problem{border:1px solid #2d2645;border-left:3px solid #e07e7e;border-radius:10px;background:#12101e;margin-bottom:8px}
.bn-problem.is-env{border-left-color:#e0c87e}
.bn-problem>summary{display:flex;align-items:center;gap:10px;flex-wrap:wrap;padding:10px 12px;cursor:pointer;list-style:none;min-height:24px}
.bn-problem>summary::-webkit-details-marker{display:none}
.bn-problem>summary::before{content:"\25B8";color:#8d86a8;transition:transform .15s}
.bn-problem[open]>summary::before{transform:rotate(90deg)}
.bn-problem-name{font-weight:600;font-size:13.5px}
.bn-problem-id{font-size:11.5px;color:#8d86a8;font-family:ui-monospace,Consolas,monospace}
.bn-problem-when{margin-left:auto;font-size:12px;color:#9b94b3;font-variant-numeric:tabular-nums}
.bn-problem-short{flex-basis:100%;font-size:12px;color:#f0a0a0;font-family:ui-monospace,Consolas,monospace;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;padding-left:18px}
.bn-problem[open] .bn-problem-short{display:none}
.bn-problem-body{padding:0 12px 12px 30px;display:grid;gap:8px;font-size:12.5px;color:#cdc7e2}
.bn-problem-body pre{margin:0;padding:10px 12px;background:#0b0915;border:1px solid #241e36;border-radius:8px;white-space:pre-wrap;word-break:break-word;font-size:12px;line-height:1.5;color:#f3d0d0;max-height:320px;overflow:auto}
.bn-problem-body pre.notes{color:#cdc7e2}
.bn-problem-label{font-size:11px;font-weight:700;letter-spacing:.06em;text-transform:uppercase;color:#9b94b3}
.bn-problem-actions{display:flex;gap:8px;flex-wrap:wrap}
@media (prefers-reduced-motion:reduce){.bn-problem>summary::before{transition:none}}
.bn-tile-actions{padding:8px 12px 12px;margin-top:auto}
.bn-tile-actions .btn{width:100%;min-height:36px}
.bn-dlg-foot{display:flex;align-items:center;gap:10px;padding:14px 22px;border-top:1px solid #241e36;flex-wrap:wrap}
.bn-foot-note{flex:1;min-width:180px;font-size:13px;color:#9b94b3}
.bn-foot-note strong{color:#ece8f7}
.bn-framer-bar{display:flex;align-items:center;justify-content:space-between;gap:12px;flex-wrap:wrap;padding:0 22px 12px}
.bn-framer-bar .range-tabs{margin:0}
.range-btn:disabled{opacity:.4;cursor:not-allowed}
.bn-stage-wrap{padding:0 22px;display:flex;justify-content:center}
.bn-stage{position:relative;width:100%;max-width:min(1120px,calc((100dvh - 290px) * 1.6));aspect-ratio:16/10;border-radius:10px;overflow:hidden;background:#07060c;box-shadow:0 0 0 1px #2d2645}
.bn-stage iframe{position:absolute;left:0;top:0;width:1120px;height:700px;border:0;transform-origin:0 0;background:#000}
.bn-thirds{position:absolute;inset:0;pointer-events:none;background:linear-gradient(90deg,transparent calc(33.333% - .5px),rgba(255,255,255,.28) calc(33.333% - .5px) calc(33.333% + .5px),transparent calc(33.333% + .5px) calc(66.666% - .5px),rgba(255,255,255,.28) calc(66.666% - .5px) calc(66.666% + .5px),transparent calc(66.666% + .5px)),linear-gradient(180deg,transparent calc(33.333% - .5px),rgba(255,255,255,.28) calc(33.333% - .5px) calc(33.333% + .5px),transparent calc(33.333% + .5px) calc(66.666% - .5px),rgba(255,255,255,.28) calc(66.666% - .5px) calc(66.666% + .5px),transparent calc(66.666% + .5px))}
.bn-thirds[hidden]{display:none}
.bn-stage-msg{position:absolute;left:50%;top:50%;transform:translate(-50%,-50%);background:rgba(12,10,22,.82);border:1px solid #2d2645;color:#cdc7e2;font-size:13px;padding:9px 14px;border-radius:9px;pointer-events:none;max-width:80%;text-align:center}
.bn-stage-msg[hidden]{display:none}
.bn-stage.is-pinned{box-shadow:0 0 0 2px #8a7ee0}
.bn-help{color:#8d86a8;font-size:12.5px;line-height:1.55;margin:10px 22px 0;max-width:90ch}
@media (max-width:700px){.bn-dlg-head,.bn-toolbar,.bn-grid,.bn-dlg-foot,.bn-framer-bar,.bn-stage-wrap{padding-left:14px;padding-right:14px}.bn-input{flex:1 1 100%}.bn-grid{grid-template-columns:repeat(auto-fill,minmax(150px,1fr))}}
''';

  /// Control panel tab: "Render missing banners" / "Re-render all" POST to
  /// /admin/benchmark-banners/render and then poll
  /// /admin/benchmark-banners/status every 2s while the job runs, one row
  /// per scene with a thumbnail of each banner as it lands, under a
  /// progress bar that follows the renderer's steps inside each scene and
  /// estimates the time left from the scenes done so far. A failed poll is
  /// retried rather than ending the watch, so the page never needs a
  /// reload to catch up. Like the model refresh, the job outlives the
  /// request, so a reload mid-render picks the same poll back up.
  ///
  /// "Browse & pick…" opens the catalog of every scene to select some and
  /// re-render just those; each tile's "Frame" opens the framing editor,
  /// which loads the scene into a sandboxed iframe at banner size and
  /// talks to the shot control inside it over postMessage.
  static const _bnRepairDialogHtml = r'''
<dialog id="bnRepairSettings" class="bn-dialog" style="width:min(540px,calc(100vw - 32px))" aria-labelledby="bnRepairTitle">
  <div class="bn-dlg-head"><div><h2 id="bnRepairTitle">Banner render settings</h2><div class="bn-dlg-sub">Two separate settings, each with its own Save</div></div><button type="button" id="bnRepairClose" class="bn-icon-btn" aria-label="Close"><svg class="bn-ico" viewBox="0 0 24 24" aria-hidden="true"><path d="M6 6l12 12M18 6L6 18"/></svg></button></div>
  <div class="bn-dlg-scroll">
    <form id="bnWorkersForm" class="bn-dlg-body">
      <h3 class="bn-dlg-sec">Speed</h3>
      <label class="bn-field">Render workers<input id="bnWorkers" class="bn-input" type="number" min="1" max="6" step="1" value="2" required></label>
      <p class="muted">Scenes rendered side by side, each in a browser of its own. More is faster only while the GPU has room; if banners come out dark or blank, lower it. Applies to the next render.</p>
      <label class="bn-field">Repair checks<input id="bnChecks" class="bn-input" type="number" min="1" max="4" step="1" value="2" required></label>
      <p class="muted">Repaired scenes test-rendered side by side before they replace the live test. Every repair waits here for its turn, so this sets how fast Repair all goes far more than the repair workers do. The isolated renderer runs two at a time unless LUMA_RENDERER_CONCURRENCY says otherwise; going above that only queues inside it. Applies at once.</p>
      <p class="muted">Repair workers are set per repair model, below.</p>
      <div><button id="bnWorkersSave" type="submit" class="btn btn-primary">Save speed</button></div>
      <div id="bnWorkersNote" role="status" class="muted"></div>
    </form>
    <hr class="bn-rule" style="margin:4px 22px 0">
    <form id="bnRepairForm">
      <div class="bn-dlg-body" style="padding-top:16px">
        <h3 class="bn-dlg-sec">Repair models</h3>
        <p class="muted">Repairs run only when you click <strong>Repair</strong> on a failed scene (or Repair all). The model fixes what stops the scene rendering, rewriting broken sections where needed, and tries up to three times, each time shown what is still wrong. The cost limit below covers all attempts for one scene. Saving settings does not run anything.</p>
        <p class="muted">Add models from several providers to repair more at once: Repair all gives each model its own workers, all taking from one queue. A model that is rate-limited before anything was billed hands its scene to another model and sits out a minute. A single Repair uses the first model.</p>
        <div id="bnRepairRoutes"></div>
        <div><button type="button" id="bnRepairAdd" class="btn btn-ghost btn-sm">+ Add model</button></div>
        <label class="bn-field">Maximum cost per scene, all attempts together (USD)<input id="bnRepairLimit" class="bn-input" type="number" min="0.001" max="10" step="0.001" value="0.25" required></label>
        <label class="bn-field">Maximum output tokens per model call<input id="bnRepairOutCap" class="bn-input" type="number" min="512" max="200000" step="1" value="16384" required></label>
        <p class="muted">The most tokens one call may write, reasoning included. Lower it to stop a model that rambles; the cost limit can still lower it further.</p>
        <p class="muted">Price guard is always on: unknown prices and price increases block a call. Saving accepts the selected model’s current token prices. Output is capped to fit the estimate. Usage is recorded in the AI Usage plugin for aydenjue@outlook.com.</p>
        <div id="bnRepairNote" role="status" class="muted"></div>
      </div>
      <div class="bn-dlg-foot"><button id="bnRepairSave" type="submit" class="btn btn-primary">Save repair settings &amp; accept current price</button></div>
    </form>
  </div>
</dialog>
''';

  static const _adminBannersScript = r'''
(function () {
  const $ = (id) => document.getElementById(id);
  const missingBtn = $('bannersMissingBtn');
  const allBtn = $('bannersAllBtn');
  const stopBtn = $('bannersStopBtn');
  const catalogBtn = $('bannersCatalogBtn');
  const repairAllBtn = $('bannersRepairAllBtn');
  const repairBox = $('bgRepairs');
  const summary = $('bannersSummary');
  const logBox = $('bannersLog');
  const rows = $('bannersRows');
  const progress = $('bannersProgress');
  const bar = $('bannersBar');
  const barFill = $('bannersBarFill');
  const progressLabel = $('bannersProgressLabel');
  const progressEta = $('bannersProgressEta');
  if (!missingBtn || !allBtn || !stopBtn || !summary || !logBox || !rows) return;

  function esc(v) {
    return String(v == null ? '' : v).replace(/[&<>"']/g, (c) => ({
      '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;',
    })[c]);
  }

  function json(url, init) {
    return fetch(url, Object.assign({ cache: 'no-store' }, init)).then((r) => r.json().catch(() => ({}))
      .then((body) => ({ ok: r.ok, status: r.status, body })));
  }

  function duration(ms) {
    const s = Math.max(0, Math.round(ms / 1000));
    if (s < 60) return s + 's';
    const m = Math.round(s / 60);
    if (m < 60) return m + ' min';
    return Math.floor(m / 60) + ' h ' + (m % 60) + ' min';
  }

  const BADGE = {
    queued: ['', 'queued'],
    rendering: ['warn', 'rendering…'],
    ok: ['ok', 'done'],
    failed: ['err', 'failed'],
    skipped: ['', 'skipped'],
  };

  let timer = null;
  let ticker = null;
  let last = null;
  let repairSettings = null;
  const repairDialog = $('bnRepairSettings');
  wireClose(repairDialog);
  const repairNote = $('bnRepairNote');
  // One row per repair model: { upstream, model, reasoningEffort, workers }.
  let repairRoutes = [];
  const EFFORTS = [['', 'Default (low)'], ['none', 'Off'], ['low', 'Low'], ['medium', 'Medium'], ['high', 'High']];
  function repairAgentHarness(model) {
    const id = String(model || '').trim().split(':')[0];
    return ((repairSettings && repairSettings.agentHarnesses) || []).find((h) => h.id === id) || null;
  }
  function repairEfforts(i, preferred) {
    const key = $('bnRepairKey' + i).value;
    const effortEl = $('bnRepairEffort' + i);
    const keep = preferred !== undefined ? preferred : effortEl.value;
    let opts;
    if (key === 'agent') {
      const val = String($('bnRepairModel' + i).value || '').trim();
      const colon = val.indexOf(':');
      const modelPart = colon >= 0 ? val.slice(colon + 1) : '';
      const h = repairAgentHarness(val);
      if (h) {
        const list = (h.freebuff && h.freebuff.models && h.freebuff.models[modelPart] && h.freebuff.models[modelPart].efforts)
          || h.efforts || [];
        opts = list.length
          ? [['', 'Harness default']].concat(list.map((e) => [e.value, e.label]))
          : [['', 'Harness default (no effort flag)']];
      } else {
        opts = [['', 'Harness default']].concat(EFFORTS.slice(1));
      }
    } else {
      const def = (key === 'openrouter' || key === 'google' || key === 'openai' || key === 'azure')
        ? 'Default (low)' : 'Default';
      opts = [['', def]].concat(EFFORTS.slice(1));
    }
    effortEl.innerHTML = opts.map(([v, l]) => '<option value="' + esc(v) + '">' + esc(l) + '</option>').join('');
    effortEl.value = opts.some(([v]) => v === keep) ? keep : '';
  }
  function repairAgentHint(i) {
    const key = $('bnRepairKey' + i).value;
    const note = $('bnRepairAgentNote' + i);
    if (!note) return;
    note.hidden = key !== 'agent';
    if (key !== 'agent') { note.textContent = ''; return; }
    if (repairSettings && repairSettings.agentOnline === false) {
      note.textContent = 'Agent runner is offline. Start it before running repairs.';
      return;
    }
    const h = repairAgentHarness($('bnRepairModel' + i).value);
    if (!h) {
      note.textContent = 'Enter harness or harness:model (e.g. opencode:opencode/big-pickle, or bare kimi).';
    } else if (!h.installed) {
      note.textContent = h.name + ' is not installed in the agent runner.';
    } else if (!h.ready) {
      note.textContent = h.name + ' is not signed in yet. Sign in from Add benchmark → Agent harness.';
    } else {
      note.textContent = h.name + ' is ready.';
    }
  }
  function repairModels(i, preferredEffort) {
    const key = $('bnRepairKey' + i).value;
    const ids = repairSettings && repairSettings.models[key] || [];
    $('bnRepairModelLabel' + i).textContent = key === 'azure' ? 'Deployment name' : key === 'agent' ? 'Harness : model' : 'Model';
    $('bnRepairReferencePrice' + i).hidden = key !== 'openai' && key !== 'azure';
    $('bnRepairModels' + i).innerHTML = ids.map((id) => '<option value="' + esc(id) + '"></option>').join('');
    repairEfforts(i, preferredEffort);
    repairAgentHint(i);
  }
  // Reads what is typed into the rows back into repairRoutes.
  function readRepairRows() {
    repairRoutes = repairRoutes.map((_, i) => ({
      upstream: $('bnRepairKey' + i).value,
      model: String($('bnRepairModel' + i).value || '').trim(),
      reasoningEffort: $('bnRepairEffort' + i).value,
      workers: Number($('bnRepairWorkers' + i).value),
    }));
    return repairRoutes;
  }
  function drawRepairRows() {
    const keys = (repairSettings && repairSettings.keys) || [];
    const max = (repairSettings && repairSettings.workerMax) || 16;
    const min = (repairSettings && repairSettings.workerMin) || 1;
    const one = repairRoutes.length === 1;
    $('bnRepairRoutes').innerHTML = repairRoutes.map((r, i) =>
      '<fieldset class="bn-repair-route" style="border:1px solid #2d2645;border-radius:10px;padding:10px 12px;margin:0 0 10px;display:grid;gap:8px">'
      + '<legend class="muted" style="padding:0 6px">' + (i === 0 ? 'Model 1 · also used by a single Repair' : 'Model ' + (i + 1)) + '</legend>'
      + '<label class="bn-field">Server API key / harness<select id="bnRepairKey' + i + '" class="bn-input" required>'
      + keys.map((k) => '<option value="' + esc(k.upstream) + '">' + esc(k.label) + '</option>').join('') + '</select></label>'
      + '<label class="bn-field"><span id="bnRepairModelLabel' + i + '">Model</span><input id="bnRepairModel' + i + '" class="bn-input" list="bnRepairModels' + i
      + '" required maxlength="200" autocomplete="off"><datalist id="bnRepairModels' + i + '"></datalist></label>'
      + '<p id="bnRepairAgentNote' + i + '" class="muted" style="margin:0" hidden></p>'
      + '<p id="bnRepairReferencePrice' + i + '" class="muted" hidden>Cost limits for this provider use catalogue estimates. Your provider\'s billed rates may vary.</p>'
      + '<div style="display:flex;gap:10px;flex-wrap:wrap;align-items:flex-end">'
      + '<label class="bn-field" style="flex:1 1 140px">Reasoning effort<select id="bnRepairEffort' + i + '" class="bn-input">'
      + EFFORTS.map(([v, l]) => '<option value="' + v + '">' + l + '</option>').join('') + '</select></label>'
      + '<label class="bn-field" style="flex:0 1 110px">Workers<input id="bnRepairWorkers' + i + '" class="bn-input" type="number" min="' + min + '" max="' + max + '" step="1" required></label>'
      + '<button type="button" class="btn btn-ghost btn-sm" data-repair-remove="' + i + '"' + (one ? ' disabled' : '') + '>Remove</button>'
      + '</div>'
      + (r.upstream === 'agent'
        ? '<p class="muted" style="margin:0">Runs in agent-runner (uses the harness’s own account / free tier).</p>'
        : r.acceptedPrice
          ? '<p class="muted" style="margin:0">Accepted USD / million tokens: input ' + esc(r.acceptedPrice.input) + ' · output ' + esc(r.acceptedPrice.output) + '</p>'
          : r.model ? '<p class="muted" style="margin:0">No catalogue price for this provider — token cost limits are not enforced.</p>' : '')
      + '</fieldset>').join('');
    repairRoutes.forEach((r, i) => {
      if (r.upstream) $('bnRepairKey' + i).value = r.upstream;
      $('bnRepairModel' + i).value = r.model || '';
      $('bnRepairWorkers' + i).value = r.workers || 3;
      repairModels(i, r.reasoningEffort || '');
      $('bnRepairKey' + i).addEventListener('change', () => { $('bnRepairModel' + i).value = ''; repairModels(i, ''); });
      $('bnRepairModel' + i).addEventListener('input', () => {
        if ($('bnRepairKey' + i).value === 'agent') { repairEfforts(i); repairAgentHint(i); }
      });
    });
    const max2 = (repairSettings && repairSettings.maxModels) || 8;
    $('bnRepairAdd').disabled = !keys.length || repairRoutes.length >= max2;
  }
  $('bnRepairRoutes').addEventListener('click', (event) => {
    const button = event.target.closest && event.target.closest('[data-repair-remove]');
    if (!button || repairRoutes.length < 2) return;
    readRepairRows();
    repairRoutes.splice(Number(button.dataset.repairRemove), 1);
    drawRepairRows();
  });
  $('bnRepairAdd').addEventListener('click', () => {
    readRepairRows();
    const keys = (repairSettings && repairSettings.keys) || [];
    // A new row starts on a provider not used yet, since spreading over
    // providers is what avoids their rate limits.
    const used = new Set(repairRoutes.map((r) => r.upstream));
    const fresh = keys.find((k) => !used.has(k.upstream)) || keys[0];
    repairRoutes.push({ upstream: fresh ? fresh.upstream : '', model: '', reasoningEffort: '', workers: 3 });
    drawRepairRows();
  });
  $('bannersRepairSettingsBtn').addEventListener('click', async () => {
    repairDialog.showModal();
    loadWorkers();
    repairNote.textContent = 'Loading server models…';
    $('bnRepairSave').disabled = true;
    try {
      const result = await json('/admin/benchmark-banners/repair/settings');
      if (!result.ok) throw new Error(result.body.message || 'Could not load settings.');
      repairSettings = result.body;
      const saved = repairSettings.routes && repairSettings.routes.length ? repairSettings.routes
        : repairSettings.route ? [Object.assign({ acceptedPrice: repairSettings.acceptedPrice }, repairSettings.route)] : [];
      repairRoutes = saved.length ? saved.map((r) => Object.assign({ workers: 3 }, r))
        : [{ upstream: repairSettings.keys.length ? repairSettings.keys[0].upstream : '', model: '', reasoningEffort: '', workers: 3 }];
      $('bnRepairLimit').value = repairSettings.maxCostUsd;
      $('bnRepairOutCap').value = repairSettings.maxOutputTokens;
      drawRepairRows();
      repairNote.textContent = !repairSettings.keys.length ? 'No server API keys are configured.'
        : saved.length ? 'Saved prices are shown under each model.' : 'Choose a model; saving checks and accepts its current price.';
      $('bnRepairSave').disabled = !repairSettings.keys.length;
    } catch (e) { repairNote.textContent = e.message; }
  });
  const workersInput = $('bnWorkers');
  const workersNote = $('bnWorkersNote');
  const checksInput = $('bnChecks');
  async function loadWorkers() {
    try {
      const result = await json('/admin/benchmark-banners/settings');
      if (!result.ok) throw new Error();
      workersInput.min = result.body.min;
      workersInput.max = result.body.max;
      workersInput.value = result.body.workers;
      if (result.body.checks != null) {
        checksInput.min = result.body.checksMin;
        checksInput.max = result.body.checksMax;
        checksInput.value = result.body.checks;
      }
      workersNote.textContent = '';
    } catch (e) { workersNote.textContent = 'Could not load the speed settings.'; }
  }
  $('bnWorkersForm').addEventListener('submit', async (event) => {
    event.preventDefault();
    const n = Number(workersInput.value);
    if (!Number.isInteger(n) || n < Number(workersInput.min) || n > Number(workersInput.max)) {
      workersNote.textContent = 'Render workers: use a whole number from ' + workersInput.min + ' to ' + workersInput.max + '.';
      return;
    }
    const c = Number(checksInput.value);
    if (!Number.isInteger(c) || c < Number(checksInput.min) || c > Number(checksInput.max)) {
      workersNote.textContent = 'Repair checks: use a whole number from ' + checksInput.min + ' to ' + checksInput.max + '.';
      return;
    }
    $('bnWorkersSave').disabled = true;
    workersNote.textContent = 'Saving…';
    try {
      const result = await json('/admin/benchmark-banners/settings', {
        method: 'PUT', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ workers: n, checks: c }),
      });
      if (!result.ok) throw new Error(result.body.message || 'Could not save.');
      workersNote.textContent = 'Saved: ' + n + ' render' + (n === 1 ? ' worker' : ' workers')
        + (result.body.running ? ' (takes effect on the next run)' : '')
        + ', ' + c + ' repair ' + (c === 1 ? 'check' : 'checks') + ' at once.';
    } catch (e) { workersNote.textContent = e.message; }
    finally { $('bnWorkersSave').disabled = false; }
  });
  $('bnRepairClose').addEventListener('click', () => repairDialog.close());
  $('bnRepairForm').addEventListener('submit', async (event) => {
    event.preventDefault();
    const routes = readRepairRows().map((r) => ({ upstream: r.upstream, model: r.model, reasoningEffort: r.reasoningEffort, workers: r.workers }));
    const min = (repairSettings && repairSettings.workerMin) || 1;
    const max = (repairSettings && repairSettings.workerMax) || 16;
    const badWorkers = routes.findIndex((r) => !Number.isInteger(r.workers) || r.workers < min || r.workers > max);
    if (badWorkers >= 0) {
      repairNote.textContent = 'Model ' + (badWorkers + 1) + ': workers must be a whole number from ' + min + ' to ' + max + '.';
      return;
    }
    $('bnRepairSave').disabled = true;
    repairNote.textContent = 'Checking current pricing…';
    try {
      const result = await json('/admin/benchmark-banners/repair/settings', {
        method: 'PUT', headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ routes, maxCostUsd: Number($('bnRepairLimit').value), maxOutputTokens: Number($('bnRepairOutCap').value) }),
      });
      if (!result.ok) throw new Error(result.body.message || 'Could not save settings.');
      const savedRoutes = result.body.routes || [];
      if (savedRoutes.length === repairRoutes.length) {
        repairRoutes = savedRoutes.map((r) => Object.assign({}, r));
        drawRepairRows();
      }
      const total = routes.reduce((sum, r) => sum + r.workers, 0);
      repairNote.textContent = 'Saved ' + routes.length + (routes.length === 1 ? ' model' : ' models') + ', ' + total
        + ' repair' + (total === 1 ? ' worker' : ' workers') + ' in all. Price guard accepted the prices shown under each model. No repair was started.';
    } catch (e) { repairNote.textContent = e.message; }
    finally { $('bnRepairSave').disabled = false; }
  });
  rows.addEventListener('click', async (event) => {
    const button = event.target.closest('[data-repair-scene]');
    if (!button) return;
    button.disabled = true;
    summary.textContent = 'Starting one repair…';
    try {
      const result = await json('/admin/benchmark-banners/repair/' + encodeURIComponent(button.dataset.repairScene), { method: 'POST' });
      if (!result.ok) throw new Error(result.body.message || 'Could not start repair.');
      watchUntil = Date.now() + 15000;
      load();
    } catch (e) { summary.textContent = e.message; button.disabled = false; }
  });

  // ---- Progress bar --------------------------------------------------------

  // Finished scenes plus a share of the one on screen: how far the renderer
  // says it is, or a guess from how long finished scenes took when that is
  // further. Never reaches the end on a guess.
  function drawProgress() {
    const data = last;
    const items = (data && data.items) || [];
    if (!items.length) {
      progress.hidden = true;
      return;
    }
    progress.hidden = false;
    const now = Date.now();
    const total = items.length;
    const finished = items.filter((i) => ['ok', 'failed', 'skipped'].includes(i.state)).length;
    const took = items
      .filter((i) => i.startedAtMs && i.finishedAtMs && i.state !== 'skipped')
      .map((i) => i.finishedAtMs - i.startedAtMs);
    const avg = took.length ? took.reduce((a, b) => a + b, 0) / took.length : 0;
    const current = items.find((i) => i.state === 'rendering');
    const elapsed = current && current.startedAtMs ? now - current.startedAtMs : 0;
    const stepped = current ? Number(current.progress) || 0 : 0;
    const share = current ? Math.min(0.95, Math.max(stepped, avg ? elapsed / avg : 0)) : 0;
    const running = !!data.running;
    const pct = running
      ? Math.min(99, ((finished + share) / total) * 100)
      : (finished / total) * 100;
    barFill.style.width = pct.toFixed(1) + '%';
    bar.setAttribute('aria-valuenow', String(Math.round(pct)));
    const failed = items.filter((i) => i.state === 'failed').length;
    bar.classList.toggle('is-live', running);
    bar.classList.toggle('is-done', !running && !failed && !data.stopped && !data.error);
    bar.classList.toggle('is-warn', !running && (failed > 0 || !!data.stopped || !!data.error));
    const queued = (data.queued || []).length;
    if (running) {
      progressLabel.textContent = 'Scene ' + Math.min(finished + 1, total) + ' of ' + total
        + (current ? ' · ' + current.id : '')
        + (queued ? ' · ' + queued + ' more queued' : '');
      // Before any scene has finished, extrapolate the first one from how
      // far into it the renderer is.
      const perScene = avg || (stepped > 0.15 ? elapsed / stepped : 0);
      progressEta.textContent = perScene
        ? 'about ' + duration(Math.max(0, perScene * (total - finished) - elapsed)) + ' left'
        : (current ? 'first scene · ' + duration(elapsed) + ' so far' : 'starting…');
    } else {
      progressLabel.textContent = finished + ' of ' + total + ' scenes finished'
        + (failed ? ' · ' + failed + ' failed' : '');
      progressEta.textContent = data.startedAtMs && data.finishedAtMs
        ? 'took ' + duration(data.finishedAtMs - data.startedAtMs) : '';
    }
  }

  // ---- Repair all ----------------------------------------------------------

  // Whether any repair is under way or still waiting its turn.
  function repairActive(d) {
    return !!d && (!!(d.repairAll && d.repairAll.running)
      || (d.repairs || []).some((r) => r.state === 'running'));
  }

  // Cards under the "AI benchmark scenes" tile, laid out like its run cards:
  // one summary for the whole run, then a card per scene being repaired.
  function drawRepairs(data) {
    const all = data.repairAll || {};
    const model = data.repairModel;
    const jobs = (data.repairs || []).slice().sort((a, b) =>
      (a.state === 'running' ? 0 : 1) - (b.state === 'running' ? 0 : 1)
      || b.startedAtMs - a.startedAtMs);
    if (!jobs.length && !all.startedAtMs) {
      repairBox.innerHTML = '';
      return;
    }
    const doneN = jobs.filter((j) => j.state === 'done').length;
    const failedN = jobs.filter((j) => j.state === 'failed').length;
    const workingN = jobs.filter((j) => j.state === 'running').length;
    const waitingN = (all.queued || []).length;
    const label = (m) => m ? esc(m.upstream) + ' · <code>' + esc(m.model) + '</code>' : '';
    const repairLabel = label(model);
    const runModels = (all.models && all.models.length ? all.models : data.repairModels) || [];
    const now = Date.now();
    const modelsLabel = runModels.length > 1
      ? runModels.map((m) => label(m) + ' ×' + esc(m.workers)
        + (m.coolingUntilMs > now ? ' <span class="badge warn">rate-limited</span>' : '')).join(', ')
      : repairLabel;
    let head = '';
    if (all.startedAtMs) {
      const settled = doneN + failedN;
      const total = Math.max(all.total || 0, settled + workingN + waitingN);
      const pct = total ? Math.round(100 * settled / total) : 0;
      const live = !!all.running;
      const badge = live ? '<span class="badge warn">' + (all.stopped ? 'Stopping' : 'Repairing') + '</span>'
        : all.stopped ? '<span class="badge">Stopped</span>'
        : failedN ? '<span class="badge warn">Finished</span>' : '<span class="badge ok">All repaired</span>';
      const took = duration((all.finishedAtMs || Date.now()) - all.startedAtMs);
      head = '<div class="bg-run is-' + (live ? 'running' : failedN ? 'failed' : 'done') + '" data-repair-head="1">'
        + '<div><div class="bg-run-name">Repair all ' + badge + '</div>'
        + '<div class="bg-run-meta">' + modelsLabel + ' · ' + (all.workers || 3) + ' at a time</div></div>'
        + '<div class="bg-run-actions">'
        + (live ? '<button type="button" class="btn btn-ghost btn-sm" data-repair-act="stop">Stop</button>'
          : '<button type="button" class="btn btn-ghost btn-sm" data-repair-act="dismiss">Dismiss</button>')
        + '</div>'
        + '<div style="grid-column:1/-1"><div class="bn-bar' + (live ? ' is-live' : failedN ? ' is-warn' : ' is-done') + '">'
        + '<div class="bn-bar-fill" style="width:' + pct + '%"></div></div></div>'
        + '<div class="bg-run-line">' + settled + ' of ' + total + ' done'
        + (workingN ? ' · ' + workingN + ' repairing' : '')
        + (waitingN ? ' · ' + waitingN + ' waiting' : '')
        + (failedN ? ' · ' + failedN + ' failed' : '') + ' · ' + took + '</div></div>';
    }
    const cards = jobs.map((j) => {
      const running = j.state === 'running';
      const badge = running ? '<span class="badge warn">Repairing</span>'
        : j.state === 'done' ? '<span class="badge ok">Repaired</span>'
        : '<span class="badge err">Failed</span>';
      const took = duration((j.finishedAtMs || Date.now()) - j.startedAtMs);
      const cost = j.costUsd != null ? ' · $' + Number(j.costUsd).toFixed(4) : '';
      const timings = repairTimings(j);
      return '<div class="bg-run is-' + esc(j.state) + '" data-id="' + esc(j.id) + '">'
        + '<div><div class="bg-run-name">' + esc(j.name || j.id)
        + (j.kind ? ' <span class="badge">' + esc(j.kind) + '</span>' : '') + badge + '</div>'
        + '<div class="bg-run-meta">' + (j.model ? label(j.model) : repairLabel) + ((j.model || repairLabel) ? ' → ' : '') + '<code>' + esc(j.id) + '</code></div></div>'
        + '<div class="bg-run-actions">'
        + (!running && j.hasReplies
          ? '<a class="btn btn-ghost btn-sm" href="/admin/benchmark-banners/repair/' + encodeURIComponent(j.id)
            + '/replies" target="_blank" rel="noopener" title="What the repair model answered on each attempt">Replies</a>'
          : '')
        + (j.state === 'failed' && j.kind && window.lumaRegenerate
          ? '<button type="button" class="btn btn-ghost btn-sm" data-regen="1" data-kind="' + esc(j.kind)
            + '" data-name="' + esc(j.name || j.id) + '" title="Have a model write this test again from its prompt, '
            + 'under the same name. The current page is backed up first.">Regenerate</button>'
          : '')
        + '</div>'
        + (running ? '<div class="bg-bar" role="progressbar" aria-label="' + esc(j.id) + ' is being repaired"></div>' : '')
        + (j.state === 'failed'
          ? '<div class="bg-run-err">' + esc(j.detail) + '</div>'
          : '<div class="bg-run-line">' + esc(j.detail) + '</div>')
        + timings
        + '<div class="bg-run-line muted">' + esc(took + cost) + '</div></div>';
    }).join('');
    repairBox.innerHTML = head + cards;
  }

  // Seconds-precise, for the per-phase timings: "42s", "6m10s", "1h04m".
  function phaseTime(ms) {
    const s = Math.max(0, Math.round(ms / 1000));
    if (s < 60) return s + 's';
    const m = Math.floor(s / 60);
    if (m < 60) return m + 'm' + String(s % 60).padStart(2, '0') + 's';
    return Math.floor(m / 60) + 'h' + String(m % 60).padStart(2, '0') + 'm';
  }

  // One line per try of a repair: where its time went. The phase running
  // now keeps counting between polls.
  const REPAIR_PHASES = [['model', 'model'], ['busy', 'provider busy'],
    ['queue', 'waiting for a render slot'], ['render', 'render']];
  function repairTimings(j) {
    const rows = j.timings || [];
    if (!rows.length) return '';
    const lines = rows.map((t, i) => {
      const ms = Object.assign({}, t);
      if (i === rows.length - 1 && j.phase && j.phaseStartedAtMs) {
        ms[j.phase] = (ms[j.phase] || 0) + Date.now() - j.phaseStartedAtMs;
      }
      const parts = REPAIR_PHASES.filter(([k]) => ms[k] > 0).map(([k, name]) =>
        (i === rows.length - 1 && j.phase === k ? '<strong>' : '')
        + esc(name) + ' ' + phaseTime(ms[k])
        + (i === rows.length - 1 && j.phase === k ? '</strong>' : ''));
      return esc(t.label) + ': ' + (parts.length ? parts.join(' · ') : '…');
    });
    return '<div class="bg-run-line muted" style="grid-column:1/-1;font-size:12px">'
      + lines.join('<br>') + '</div>';
  }
  repairBox.addEventListener('click', (e) => {
    const regen = e.target.closest('button[data-regen]');
    if (regen && window.lumaRegenerate) {
      window.lumaRegenerate({ id: regen.closest('.bg-run').dataset.id,
        kind: regen.dataset.kind, name: regen.dataset.name });
      return;
    }
    const b = e.target.closest('button[data-repair-act]');
    if (!b) return;
    b.disabled = true;
    // Dismissing is only clearing settled cards, so clear them now instead
    // of leaving them on screen until the reload after the POST lands
    // (the status answer behind that reload takes a moment). The reload
    // still runs afterwards, so a failed POST restores the cards.
    if (b.dataset.repairAct === 'dismiss' && last) {
      drawRepairs({ ...last,
        repairs: (last.repairs || []).filter((r) => r.state === 'running'),
        repairAll: {} });
    }
    json('/admin/benchmark-banners/repair-all/' + b.dataset.repairAct, { method: 'POST' })
      .then(() => load(), () => load());
  });
  repairAllBtn.addEventListener('click', async () => {
    const model = last && last.repairModel;
    if (!model) {
      summary.innerHTML = '<span class="badge err">failed</span> Choose a repair model using the cog first.';
      return;
    }
    const n = Number(repairAllBtn.dataset.count) || 0;
    const cap = n * Number(model.maxCostUsd);
    const models = (last.repairModels && last.repairModels.length) ? last.repairModels : [model];
    const workers = Number(model.workers) || models.reduce((sum, m) => sum + (Number(m.workers) || 0), 0) || 3;
    const names = models.map((m) => m.model + (models.length > 1 ? ' (' + m.workers + ')' : '')).join(', ');
    if (!confirm('Repair ' + n + ' failed scene' + (n === 1 ? '' : 's') + ' with ' + names + '?\n\n'
      + workers + ' at a time, up to three attempts each. Each scene is capped at $' + model.maxCostUsd
      + ', so this costs at most $' + cap.toFixed(2) + '. Each scene gets up to three attempts, each shown what the last left wrong.')) return;
    repairAllBtn.disabled = true;
    const { ok, body } = await json('/admin/benchmark-banners/repair-all', { method: 'POST' });
    if (!ok) {
      summary.innerHTML = '<span class="badge err">failed</span> ' + esc(body.message || 'Could not start repair all.');
      repairAllBtn.disabled = false;
      return;
    }
    watchUntil = Date.now() + 60000;
    load();
  });

  // ---- Render problems -----------------------------------------------------

  // Every scene whose last render failed, from the server's record rather
  // than the current job, so it outlives the job and a restart. Rows keep
  // their open/closed state across polls.
  const problemsBox = $('bannersProblems');
  const problemList = $('bannersProblemList');
  const problemsCount = $('bannersProblemsCount');
  const openProblems = new Set();

  function when(ms) {
    if (!ms) return 'before this was tracked';
    const ago = Date.now() - ms;
    return (ago < 60000 ? 'just now' : duration(ago) + ' ago')
      + ' (' + new Date(ms).toLocaleString() + ')';
  }

  function drawProblems(data) {
    if (!problemsBox) return;
    const list = data.failures || [];
    problemsBox.hidden = list.length === 0;
    if (!list.length) { problemList.innerHTML = ''; problemList.dataset.sig = ''; return; }
    const repairing = repairActive(data);
    const busy = !!data.running || repairing;
    // Polls come every 2s during a job; redrawing unchanged rows would drop
    // a text selection in the error the owner is copying.
    const sig = JSON.stringify([busy, repairing, list]);
    if (sig === problemList.dataset.sig) return;
    problemList.dataset.sig = sig;
    problemsCount.textContent = list.length + (list.length === 1 ? ' benchmark' : ' benchmarks');
    problemList.innerHTML = list.map((f) => {
      const firstLine = String(f.error).split('\n')[0];
      const streak = f.count > 1 ? 'failed ' + f.count + '× in a row' : 'failed once';
      const env = f.sceneFault === false;
      return '<details class="bn-problem' + (env ? ' is-env' : '') + '" data-problem="' + esc(f.id) + '"'
        + (openProblems.has(f.id) ? ' open' : '') + '>'
        + '<summary><span class="bn-problem-name">' + esc(f.model) + '</span>'
        + '<span class="bn-problem-id">' + esc(f.id) + '</span>'
        + (f.kind ? '<span class="badge">' + esc(f.kind) + '</span>' : '')
        + '<span class="badge ' + (env ? 'warn' : 'err') + '">' + (env ? 'renderer problem' : 'scene error') + '</span>'
        + '<span class="bn-problem-when">' + esc(streak) + ' · last ' + esc(f.atMs ? duration(Date.now() - f.atMs) + ' ago' : 'earlier') + '</span>'
        + '<span class="bn-problem-short">' + esc(firstLine) + '</span></summary>'
        + '<div class="bn-problem-body">'
        + '<div class="bn-problem-label">What went wrong</div><pre>' + esc(f.error) + '</pre>'
        + (f.notes ? '<div class="bn-problem-label">Renderer notes before it failed</div><pre class="notes">' + esc(f.notes) + '</pre>' : '')
        + (env ? '<div class="muted">The renderer itself stopped (crash, timeout or unreachable service), so this may not be the scene\'s fault. Re-render it first; it is not offered to the repair model.</div>' : '')
        + '<div class="muted">Last failed ' + esc(when(f.atMs))
        + (f.count > 1 && f.firstAtMs ? ' · first failed ' + esc(when(f.firstAtMs)) : '')
        + (f.mode ? ' · during a “' + esc(f.mode) + '” render' : '') + '</div>'
        + '<div class="bn-problem-actions">'
        + '<button type="button" class="btn btn-ghost btn-sm" data-problem-render="' + esc(f.id) + '"' + (busy ? ' title="Waits for the running job, then renders"' : '') + '>Re-render</button>'
        + (f.repairable ? '<button type="button" class="btn btn-ghost btn-sm" data-problem-repair="' + esc(f.id) + '"' + (repairing ? ' disabled title="One repair at a time"' : '') + '>Repair</button>' : '')
        + '<button type="button" class="btn btn-ghost btn-sm" data-problem-copy="' + esc(f.id) + '">Copy error</button>'
        + '</div></div></details>';
    }).join('');
  }

  if (problemList) {
    problemList.addEventListener('toggle', (e) => {
      const d = e.target;
      if (!d || !d.dataset || !d.dataset.problem) return;
      if (d.open) openProblems.add(d.dataset.problem); else openProblems.delete(d.dataset.problem);
    }, true);
    problemList.addEventListener('click', async (e) => {
      const renderBtn = e.target.closest('[data-problem-render]');
      const repairBtn = e.target.closest('[data-problem-repair]');
      const copyBtn = e.target.closest('[data-problem-copy]');
      if (renderBtn) {
        renderBtn.disabled = true;
        const r = await start('selected', [renderBtn.dataset.problemRender]);
        renderBtn.textContent = r.ok ? (r.queued ? 'Queued' : 'Rendering…') : 'Re-render';
        setTimeout(() => {
          if (!renderBtn.isConnected) return;
          renderBtn.disabled = false;
          renderBtn.textContent = 'Re-render';
        }, r.ok ? 3000 : 0);
      } else if (repairBtn) {
        repairBtn.disabled = true;
        summary.textContent = 'Starting one repair…';
        try {
          const result = await json('/admin/benchmark-banners/repair/' + encodeURIComponent(repairBtn.dataset.problemRepair), { method: 'POST' });
          if (!result.ok) throw new Error(result.body.message || 'Could not start repair.');
          watchUntil = Date.now() + 15000;
          load();
        } catch (err) { summary.textContent = err.message; repairBtn.disabled = false; }
      } else if (copyBtn) {
        const f = ((last && last.failures) || []).find((x) => x.id === copyBtn.dataset.problemCopy);
        if (!f) return;
        const text = f.id + ' (' + f.model + ')\n' + f.error + (f.notes ? '\n\nNotes:\n' + f.notes : '');
        try {
          await navigator.clipboard.writeText(text);
          copyBtn.textContent = 'Copied';
        } catch (_) { copyBtn.textContent = 'Copy failed'; }
        setTimeout(() => { copyBtn.textContent = 'Copy error'; }, 1500);
      }
    });
  }

  // ---- Job status ----------------------------------------------------------

  function render(data) {
    last = data;
    const running = !!data.running;
    const repairs = data.repairs || [];
    const repairing = repairActive(data);
    const items = data.items || [];
    const repairable = Number(data.repairable) || 0;
    repairAllBtn.dataset.count = repairable;
    repairAllBtn.disabled = running || repairing || repairable === 0;
    repairAllBtn.textContent = 'Repair all' + (repairable > 0 ? ' (' + repairable + ')' : '');
    repairAllBtn.title = repairing ? 'A repair is running'
      : running ? 'Wait for the render to finish'
      : repairable === 0 ? 'No scene has a recorded render error yet. Render the banners first; scenes that fail are listed here.'
      : 'Repair every scene whose render failed, three at a time';
    missingBtn.disabled = running || repairing || data.missingCount === 0;
    allBtn.disabled = running || repairing || data.sceneCount === 0;
    missingBtn.textContent = 'Render missing banners'
      + (data.missingCount > 0 ? ' (' + data.missingCount + ')' : '');
    stopBtn.style.display = running ? '' : 'none';

    const done = items.filter((i) => i.state === 'ok').length;
    const failed = items.filter((i) => i.state === 'failed').length;
    let text = '<strong>' + data.sceneCount + '</strong> scenes · '
      + (data.missingCount === 0 ? 'every one has a banner'
        : data.missingCount + ' without a banner');
    if (running) {
      text += ' — <strong>rendering</strong>'
        + (data.mode === 'selected' ? ' picked scenes' : data.mode === 'all' ? ' all' : ' missing')
        + (data.renderer ? ' <span class="muted">on ' + esc(data.renderer) + '</span>' : '');
    } else if (data.error) {
      text += ' — <span class="badge err">failed</span> ' + esc(data.error);
    } else if (data.finishedAtMs && items.length) {
      text += ' — <span class="badge ' + (failed ? 'warn' : 'ok') + '">'
        + done + ' rendered' + (failed ? ', ' + failed + ' failed' : '')
        + '</span>' + (data.stopped ? ' (stopped)' : '')
        + ' <span class="muted">' + new Date(data.finishedAtMs).toLocaleString() + '</span>';
    }
    summary.innerHTML = text;
    drawProgress();
    clearInterval(ticker);
    if (running) ticker = setInterval(drawProgress, 1000);

    const shown = items.concat((data.queued || [])
      .filter((id) => !items.some((i) => i.id === id))
      .map((id) => ({ id: id, state: 'queued', detail: 'waits for the running job' })));
    logBox.style.display = shown.length ? 'block' : 'none';
    rows.innerHTML = shown.map((i) => {
      const b = BADGE[i.state] || ['', i.state];
      const label = i.state === 'rendering' && i.progress > 0
        ? b[1] + ' ' + Math.round(i.progress * 100) + '%' : b[1];
      const note = i.state === 'rendering' && i.stage
        ? esc(i.stage) + (i.detail ? ' · ' + esc(i.detail) : '')
        : esc(i.detail || '—');
      const stamp = i.finishedAtMs || data.finishedAtMs || 0;
      const repair = repairs.find((r) => r.id === i.id);
      const repairControl = i.state === 'failed' && !i.id.startsWith('cathedral_')
        ? '<button type="button" class="btn btn-ghost btn-sm" data-repair-scene="' + esc(i.id) + '"'
          + (repairing ? ' disabled title="One repair at a time"' : '') + '>Repair</button>' : '';
      const repairDetail = repair ? '<div style="margin-top:6px">' + esc(repair.detail)
        + (repair.costUsd != null ? ' · $' + Number(repair.costUsd).toFixed(4) : '') + '</div>' : '';
      const img = i.state === 'ok'
        ? '<a href="/admin/benchmark-banners/image/' + encodeURIComponent(i.id)
          + '?v=' + stamp + '" target="_blank" rel="noopener">'
          + '<img alt="Banner for ' + esc(i.id) + '" style="width:96px;height:60px;object-fit:cover;'
          + 'border-radius:6px;display:block" src="/admin/benchmark-banners/image/'
          + encodeURIComponent(i.id) + '?v=' + stamp + '"></a>'
        : '';
      return '<tr><td>' + esc(i.id) + '</td>'
        + '<td><span class="badge ' + b[0] + '">' + label + '</span></td>'
        + '<td>' + img + '</td>'
        + '<td class="muted" style="font-size:12px">' + note + repairDetail + repairControl + '</td></tr>';
    }).join('');
    catalog.onStatus(data);
    drawRepairs(data);
    drawProblems(data);
    return running || repairing || (data.queued || []).length > 0;
  }

  // One poll at a time; while a job runs (or might, after a failed read)
  // the next is always scheduled, so a dropped request or a tunnel hiccup
  // only delays the page instead of freezing it until a reload.
  let failures = 0;
  // Just after starting a job the last status read still says idle; keep
  // retrying through that window too.
  let watchUntil = 0;
  function load() {
    clearTimeout(timer);
    timer = null;
    json('/admin/benchmark-banners/status')
      .then(({ ok, body }) => {
        if (!ok || !body || !Array.isArray(body.items)) throw new Error('bad status');
        failures = 0;
        let more = false;
        try {
          more = render(body);
        } finally {
          clearTimeout(timer);
          timer = more ? setTimeout(load, 2000) : null;
        }
      })
      .catch(() => {
        failures++;
        if (failures >= 3) summary.textContent = 'Could not read the banner status — retrying…';
        clearTimeout(timer);
        if (!last || last.running || repairActive(last) || (last.queued || []).length || Date.now() < watchUntil) {
          timer = setTimeout(load, Math.min(15000, 2000 * failures));
        }
      });
  }

  document.addEventListener('visibilitychange', () => {
    if (!document.hidden && last && (last.running || repairActive(last) || (last.queued || []).length)) load();
  });

  function start(mode, ids) {
    missingBtn.disabled = true;
    allBtn.disabled = true;
    const init = { method: 'POST' };
    if (ids) {
      init.headers = { 'Content-Type': 'application/json' };
      init.body = JSON.stringify({ ids });
    }
    return json('/admin/benchmark-banners/render?mode=' + mode, init)
      .then(({ ok, body }) => {
        if (!ok || (body.started === false && !body.queued)) {
          const msg = body.message || 'Could not start the render.';
          summary.innerHTML = '<span class="badge ' + (ok ? 'ok' : 'err') + '">'
            + (ok ? 'nothing to do' : 'failed') + '</span> ' + esc(msg);
          missingBtn.disabled = false;
          allBtn.disabled = false;
          return { ok: false, message: msg };
        }
        watchUntil = Date.now() + 60000;
        setTimeout(load, 500);
        return { ok: true, queued: !!body.queued, count: body.count };
      })
      .catch(() => {
        missingBtn.disabled = false;
        allBtn.disabled = false;
        summary.textContent = 'Could not start the render.';
        return { ok: false, message: 'Could not start the render.' };
      });
  }

  missingBtn.addEventListener('click', () => start('missing'));
  allBtn.addEventListener('click', () => {
    if (confirm('Re-render every benchmark banner, one scene at a time? '
      + 'This replaces the current banners and takes a while.')) start('all');
  });
  stopBtn.addEventListener('click', () => {
    stopBtn.disabled = true;
    fetch('/admin/benchmark-banners/stop', { method: 'POST' })
      .finally(() => { stopBtn.disabled = false; setTimeout(load, 800); });
  });

  // ---- Dialog plumbing -----------------------------------------------------

  function wireClose(dialog) {
    // Out of the tab panel: a dialog under a display:none ancestor opens
    // with no box at all, and the scene inside it gets a 0×0 viewport.
    document.body.appendChild(dialog);
    dialog.querySelectorAll('[data-close]').forEach((b) =>
      b.addEventListener('click', () => dialog.close()));
    // A click on the backdrop lands on the dialog element itself.
    dialog.addEventListener('mousedown', (e) => {
      if (e.target !== dialog) return;
      const r = dialog.getBoundingClientRect();
      if (e.clientX < r.left || e.clientX > r.right || e.clientY < r.top || e.clientY > r.bottom) {
        dialog.close();
      }
    });
  }

  // ---- Catalog -------------------------------------------------------------

  const catalog = (function () {
    const dlg = $('bnCatalog');
    if (!dlg || !catalogBtn || typeof dlg.showModal !== 'function') {
      if (catalogBtn) catalogBtn.hidden = true;
      return { onStatus() {}, updateScene() {}, setNote() {} };
    }
    const grid = $('bnGrid');
    const search = $('bnSearch');
    const kindsBox = $('bnKinds');
    const missingOnly = $('bnMissingOnly');
    const framedOnly = $('bnFramedOnly');
    const failedOnly = $('bnFailedOnly');
    const selCount = $('bnSelCount');
    const renderSel = $('bnRenderSelected');
    const countLine = $('bnCatalogCount');
    const KIND_LABEL = { pagoda: 'Pagoda', engine: 'Engine', pc: 'PC', cathedral: 'Cathedral', keyboard: 'Keyboard', cruise_ship: 'Cruise Ship', server_rack: 'Server Rack', sports_car: 'Sports Car', train_world: 'Train World', world_timeline: 'World Timeline', fluid_sim: 'Fluid Sim', galaxy: 'Galaxy', cruise_port: 'Cruise Port', website_landing_page: 'Website landing page', website_3d_showcase: '3D Showcase Website', website_luma: 'luma Website', butterfly_knife: 'Butterfly Knife', weapon_skin: 'Weapon Skin', deagle_skin: 'Desert Eagle Skin', m4a1s_skin: 'M4A1-S Skin', xm1014_skin: 'XM1014 Skin', motherboard_pcb: 'Motherboard PCB', lego_scene: 'LEGO Scene', transport_hub: 'Transport Hub City', minecraft_models: 'Minecraft Models', minecraft_clone: 'Minecraft Clone', fighter_jet: 'Fighter Jet', weather_sim: 'Weather Simulation', medieval_battle_film: 'Medieval Battle Film', space_battle_film: 'Space Battle Film', night_drive_film: 'Cyberpunk Night Drive', ascii_animations: 'ASCII Animations', cyberpunk_svg: 'Cyberpunk SVG', asset_threejs: '3D Model', asset_blender: 'Blender Model', excel_workbook: 'Excel Workbook', powerpoint_deck: 'PowerPoint Deck', word_document: 'Word Document', transit_launch: 'Longitude Launch Package', scaledown_transit: 'Longitude (ScaleDown tools)', bug_fixing: 'Bug Fixing', data_analysis: 'Data Analysis', document_understanding: 'Document Understanding', planning_optimization: 'Planning and Optimization', security_review: 'Security Review' };
    let scenes = [];
    let kind = 'all';
    const selected = new Set();
    let jobState = {};
    let note = '';
    wireClose(dlg);

    function shown() {
      const q = search.value.trim().toLowerCase();
      return scenes.filter((s) => (kind === 'all' || s.kind === kind)
        && (!missingOnly.checked || !s.hasPreview)
        && (!framedOnly.checked || s.hasFraming)
        && (!failedOnly.checked || s.renderError)
        && (!q || s.id.includes(q) || String(s.model).toLowerCase().includes(q)));
    }

    function thumb(s) {
      return s.hasPreview
        ? '<img loading="lazy" decoding="async" alt="" src="/admin/benchmark-banners/image/'
          + encodeURIComponent(s.id) + '?v=' + s.previewAtMs + '">'
        : '<span class="bn-noimg">No banner yet</span>';
    }

    function jobBadge(id) {
      const st = jobState[id];
      if (!st || st === 'ok') return '';
      const b = BADGE[st] || ['', st];
      return '<span class="badge ' + b[0] + '">' + b[1] + '</span>';
    }

    function tile(s) {
      const on = selected.has(s.id);
      const tags = '<span class="badge">' + esc(KIND_LABEL[s.kind] || s.kind) + '</span>'
        + (s.hasFraming ? '<span class="badge accent">hand-framed</span>' : '')
        + (s.hasPreview ? '' : '<span class="badge warn">missing</span>')
        + (s.renderError ? '<span class="badge err">render failed'
          + (s.renderError.count > 1 ? ' ×' + s.renderError.count : '') + '</span>' : '');
      const err = s.renderError
        ? '<div class="bn-tile-err" title="' + esc(s.renderError.error) + '">'
          + esc(s.renderError.error) + '</div>' : '';
      const frame = s.framable
        ? '<button type="button" class="btn btn-ghost btn-sm" data-frame="' + esc(s.id) + '">'
          + '<svg class="bn-ico" viewBox="0 0 24 24" aria-hidden="true"><path d="M3 8V5a2 2 0 0 1 2-2h3M16 3h3a2 2 0 0 1 2 2v3M21 16v3a2 2 0 0 1-2 2h-3M8 21H5a2 2 0 0 1-2-2v-3"/><circle cx="12" cy="12" r="3"/></svg>'
          + (s.hasFraming ? 'Edit framing' : 'Set framing') + '</button>'
        : '<button type="button" class="btn btn-ghost btn-sm" data-render-banner="' + esc(s.id) + '">'
          + (s.hasPreview ? 'Re-render banner' : 'Make banner') + '</button>';
      return '<div class="bn-tile' + (on ? ' is-selected' : '') + '" data-id="' + esc(s.id) + '">'
        + '<label class="bn-thumb"><input type="checkbox" data-pick="' + esc(s.id) + '"'
        + (on ? ' checked' : '') + ' aria-label="Select ' + esc(s.model) + '">'
        + thumb(s) + '<span class="bn-tile-job">' + jobBadge(s.id) + '</span></label>'
        + '<div class="bn-tile-meta"><div class="bn-tile-name" title="' + esc(s.model) + '">'
        + esc(s.model) + '</div><div class="bn-tile-id">' + esc(s.id) + '</div>'
        + '<div class="bn-tokens">' + benchmarkTokens(s.tokenUse) + '</div>'
        + '<div class="bn-tile-tags">' + tags + '</div>' + err + '</div>'
        + '<div class="bn-tile-actions">' + frame + '</div></div>';
    }

    function drawGrid() {
      const list = shown();
      grid.innerHTML = list.length ? list.map(tile).join('')
        : '<div class="bn-empty">No scenes match these filters.</div>';
      drawFoot();
    }

    function drawFoot() {
      const n = selected.size;
      selCount.innerHTML = note || (n
        ? '<strong>' + n + '</strong> scene' + (n === 1 ? '' : 's') + ' selected'
        : 'Nothing selected — tick scenes to re-render them');
      renderSel.disabled = n === 0;
      renderSel.textContent = n ? 'Re-render ' + n + ' selected' : 'Re-render selected';
      const missing = scenes.filter((s) => !s.hasPreview).length;
      const framed = scenes.filter((s) => s.hasFraming).length;
      const broken = scenes.filter((s) => s.renderError).length;
      countLine.textContent = scenes.length + ' scenes · ' + missing + ' without a banner · '
        + framed + ' hand-framed' + (broken ? ' · ' + broken + ' failed to render' : '');
    }

    function drawKinds() {
      const kinds = ['all', ...new Set(scenes.map((s) => s.kind))];
      kindsBox.innerHTML = kinds.map((k) => '<button type="button" class="range-btn'
        + (k === kind ? ' active' : '') + '" data-kind="' + esc(k) + '" aria-pressed="'
        + (k === kind) + '">' + esc(k === 'all' ? 'All' : (KIND_LABEL[k] || k)) + '</button>').join('');
    }

    function fetchCatalog() {
      return json('/admin/benchmark-banners/catalog').then(({ ok, body }) => {
        if (!ok) throw new Error();
        scenes = body.scenes || [];
        for (const id of [...selected]) {
          if (!scenes.some((s) => s.id === id)) selected.delete(id);
        }
        drawKinds();
        drawGrid();
      }).catch(() => {
        grid.innerHTML = '<div class="bn-empty">Could not load the scenes.</div>';
      });
    }

    function patchTile(id) {
      const el = grid.querySelector('.bn-tile[data-id="' + CSS.escape(id) + '"]');
      const s = scenes.find((x) => x.id === id);
      if (!el || !s) return;
      const focused = el.contains(document.activeElement);
      const wrap = document.createElement('div');
      wrap.innerHTML = tile(s);
      el.replaceWith(wrap.firstChild);
      if (focused) {
        const again = grid.querySelector('.bn-tile[data-id="' + CSS.escape(id) + '"] input');
        if (again) again.focus();
      }
    }

    grid.addEventListener('change', (e) => {
      const id = e.target && e.target.getAttribute('data-pick');
      if (!id) return;
      if (e.target.checked) selected.add(id); else selected.delete(id);
      e.target.closest('.bn-tile').classList.toggle('is-selected', e.target.checked);
      note = '';
      drawFoot();
    });
    grid.addEventListener('click', (e) => {
      const btn = e.target.closest('[data-frame]');
      if (btn) framer.open(scenes.find((s) => s.id === btn.getAttribute('data-frame')));
      const renderBtn = e.target.closest('[data-render-banner]');
      if (renderBtn) {
        renderBtn.disabled = true;
        start('selected', [renderBtn.getAttribute('data-render-banner')])
          .then((result) => { if (!result.ok) renderBtn.disabled = false; });
      }
    });
    kindsBox.addEventListener('click', (e) => {
      const b = e.target.closest('[data-kind]');
      if (!b) return;
      kind = b.getAttribute('data-kind');
      drawKinds();
      drawGrid();
    });
    let searchTimer = null;
    search.addEventListener('input', () => {
      clearTimeout(searchTimer);
      searchTimer = setTimeout(drawGrid, 120);
    });
    missingOnly.addEventListener('change', drawGrid);
    framedOnly.addEventListener('change', drawGrid);
    failedOnly.addEventListener('change', drawGrid);
    $('bnSelectShown').addEventListener('click', () => {
      shown().forEach((s) => selected.add(s.id));
      note = '';
      drawGrid();
    });
    $('bnClear').addEventListener('click', () => {
      selected.clear();
      note = '';
      drawGrid();
    });
    renderSel.addEventListener('click', () => {
      const ids = scenes.filter((s) => selected.has(s.id)).map((s) => s.id);
      if (!ids.length) return;
      renderSel.disabled = true;
      start('selected', ids).then((r) => {
        if (!r.ok) {
          note = '<span class="badge err">failed</span> ' + esc(r.message);
        } else {
          note = r.queued
            ? '<span class="badge warn">queued</span> ' + ids.length
              + ' scene(s) will render after the current job.'
            : '<span class="badge ok">started</span> Rendering ' + ids.length
              + ' scene(s). Progress shows on the tiles and in the card.';
          ids.forEach((id) => { jobState[id] = 'queued'; });
          selected.clear();
          drawGrid();
        }
        drawFoot();
      });
    });
    catalogBtn.addEventListener('click', () => {
      note = '';
      dlg.showModal();
      fetchCatalog().then(() => search.focus());
    });

    return {
      // Tiles follow the job: a badge while queued or rendering, and a
      // fresh thumbnail the moment a scene's banner lands.
      onStatus(data) {
        const next = {};
        for (const i of data.items || []) next[i.id] = i.state;
        for (const id of data.queued || []) next[id] = next[id] === 'rendering' ? 'rendering' : 'queued';
        const changed = new Set([...Object.keys(next), ...Object.keys(jobState)]
          .filter((id) => next[id] !== jobState[id]));
        jobState = next;
        if (!dlg.open || !changed.size) return;
        const recorded = {};
        for (const f of data.failures || []) recorded[f.id] = f;
        for (const i of data.items || []) {
          if (!changed.has(i.id)) continue;
          const s = scenes.find((x) => x.id === i.id);
          if (!s) continue;
          if (i.state === 'ok') {
            s.hasPreview = true;
            s.previewAtMs = i.finishedAtMs || Date.now();
            delete s.renderError;
          } else if (i.state === 'failed' && recorded[i.id]) {
            s.renderError = recorded[i.id];
          }
        }
        changed.forEach(patchTile);
        drawFoot();
      },
      updateScene(id, patch) {
        const s = scenes.find((x) => x.id === id);
        if (!s) return;
        Object.assign(s, patch);
        patchTile(id);
        drawFoot();
      },
      setNote(html) {
        note = html;
        drawFoot();
      },
    };
  })();

  // ---- Framing editor ------------------------------------------------------

  const framer = (function () {
    const dlg = $('bnFramer');
    const frame = $('bnSceneFrame');
    if (!dlg || !frame) return { open() {} };
    const stage = $('bnStage');
    const stageMsg = $('bnStageMsg');
    const title = $('bnFramerTitle');
    const sub = $('bnFramerSub');
    const status = $('bnFrameStatus');
    const saveBtn = $('bnFrameSave');
    const resetBtn = $('bnFrameReset');
    const modes = $('bnViewModes');
    const thirds = $('bnThirds');
    const thirdsGrid = $('bnThirdsGrid');
    let scene = null;
    let saved = null;
    let mode = 'live';
    let ready = false;
    let pingTimer = null;
    let seq = 0;
    const waiting = new Map();
    wireClose(dlg);

    window.addEventListener('message', (e) => {
      if (e.source !== frame.contentWindow) return;
      const m = e.data;
      if (!m || m.lumaShot !== 'reply' || !waiting.has(m.id)) return;
      waiting.get(m.id)(m);
      waiting.delete(m.id);
    });

    function ask(type, extra) {
      return new Promise((resolve) => {
        if (!frame.contentWindow) return resolve({ ok: false, reason: 'The scene is not loaded.' });
        const id = ++seq;
        waiting.set(id, resolve);
        // The scene lives in an opaque origin, so there is no origin to
        // target; it answers with its pose and nothing else.
        frame.contentWindow.postMessage(Object.assign({ lumaShot: type, id }, extra || {}), '*');
        setTimeout(() => {
          if (waiting.has(id)) {
            waiting.delete(id);
            resolve({ ok: false, reason: 'The scene did not answer.' });
          }
        }, 4000);
      });
    }

    // The iframe is always 1120×700, the banner's own size, scaled down to
    // fit: what is in the frame is exactly what the banner will show.
    function fit() {
      const k = stage.clientWidth / 1120;
      if (k > 0) frame.style.transform = 'scale(' + k + ')';
    }
    if (typeof ResizeObserver === 'function') new ResizeObserver(fit).observe(stage);
    window.addEventListener('resize', fit);

    function setStatus(html) {
      status.innerHTML = html || '';
    }

    function drawModes() {
      modes.querySelectorAll('[data-mode]').forEach((b) => {
        const m = b.getAttribute('data-mode');
        b.classList.toggle('active', m === mode);
        b.setAttribute('aria-pressed', String(m === mode));
        b.disabled = !ready || (m === 'saved' && !saved);
      });
      stage.classList.toggle('is-pinned', mode !== 'live');
      saveBtn.disabled = !ready || mode !== 'live';
      saveBtn.title = mode !== 'live' ? 'Switch to "Your camera" to save what you framed' : '';
      resetBtn.hidden = !saved;
    }

    function setMode(next) {
      if (!ready) return;
      const req = next === 'live' ? ask('release')
        : next === 'auto' ? ask('preview')
          : ask('preview', { pose: saved });
      req.then((r) => {
        if (!r.ok) {
          setStatus('<span class="badge err">could not switch</span> ' + esc(r.reason || ''));
          return;
        }
        mode = next;
        drawModes();
        setStatus(next === 'live'
          ? 'Your camera — move it, then save.'
          : next === 'auto'
            ? 'Showing the automatic framing the renderer would use' + (r.camera ? ' (' + esc(r.camera) + ')' : '') + '.'
            : 'Showing the saved framing.');
      });
    }

    // A scene that answers but never draws a three.js camera is a 2D page
    // (canvas, SVG, DOM): its banner is a shot of the page as it is, so
    // there is nothing to frame. Keep asking quietly in case it is a 3D
    // scene still sitting behind a start screen.
    let noCameraAnswers = 0;
    function ping() {
      clearTimeout(pingTimer);
      ask('ping').then((r) => {
        if (!dlg.open) return;
        if (r.ok) {
          ready = true;
          stageMsg.hidden = true;
          drawModes();
          setStatus('Your camera — move it, then save.');
          return;
        }
        if (r.noCamera && ++noCameraAnswers === 6) {
          stageMsg.hidden = true;
          setStatus('<span class="badge">no 3D camera</span> This scene has not drawn a '
            + 'three.js camera. If it is a 2D page there is nothing to frame — its banner '
            + 'is a shot of the page as it is. If it has a start screen, click through it.');
        }
        pingTimer = setTimeout(ping, noCameraAnswers >= 6 ? 1500 : 800);
      });
    }

    function open(s) {
      if (!s) return;
      scene = s;
      saved = null;
      mode = 'live';
      ready = false;
      noCameraAnswers = 0;
      title.textContent = 'Frame ' + s.model;
      sub.textContent = s.id;
      stageMsg.hidden = false;
      stageMsg.textContent = 'Loading scene… (click through any start screen once it appears)';
      setStatus('');
      drawModes();
      dlg.showModal();
      fit();
      frame.src = '/admin/benchmark-banners/scene/' + encodeURIComponent(s.id);
      json('/admin/benchmark-banners/framing/' + encodeURIComponent(s.id))
        .then(({ body }) => { saved = body.framing || null; drawModes(); });
      frame.onload = () => {
        fit();
        stageMsg.textContent = 'Waiting for the scene to draw…';
        setTimeout(ping, 300);
      };
    }

    dlg.addEventListener('close', () => {
      clearTimeout(pingTimer);
      waiting.clear();
      // Stops the scene's WebGL loop instead of leaving it running unseen.
      frame.onload = null;
      frame.src = 'about:blank';
    });

    thirds.addEventListener('change', () => { thirdsGrid.hidden = !thirds.checked; });
    modes.addEventListener('click', (e) => {
      const b = e.target.closest('[data-mode]');
      if (b && !b.disabled) setMode(b.getAttribute('data-mode'));
    });

    saveBtn.addEventListener('click', () => {
      if (!scene || !ready) return;
      saveBtn.disabled = true;
      setStatus('Saving…');
      ask('capture').then((r) => {
        if (!r.ok) {
          drawModes();
          setStatus('<span class="badge err">no camera</span> ' + esc(r.reason || ''));
          return null;
        }
        return json('/admin/benchmark-banners/framing/' + encodeURIComponent(scene.id), {
          method: 'PUT',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify(r.pose),
        });
      }).then((res) => {
        if (!res) return;
        if (!res.ok) {
          drawModes();
          setStatus('<span class="badge err">not saved</span> '
            + esc((res.body && res.body.message) || 'The server refused the framing.'));
          return;
        }
        const how = res.body.render;
        catalog.updateScene(scene.id, { hasFraming: true });
        catalog.setNote(how === 'failed'
          ? '<span class="badge err">saved, not rendered</span> ' + esc(res.body.message || '')
          : '<span class="badge ok">framing saved</span> <strong>' + esc(scene.model) + '</strong> '
            + (how === 'queued' ? 'will re-render after the current job.' : 'is re-rendering now.'));
        dlg.close();
        load();
      });
    });

    resetBtn.addEventListener('click', () => {
      if (!scene || !confirm('Forget the hand-set framing of ' + scene.model
        + ' and go back to automatic framing?')) return;
      json('/admin/benchmark-banners/framing/' + encodeURIComponent(scene.id), { method: 'DELETE' })
        .then(({ ok }) => {
          if (!ok) {
            setStatus('<span class="badge err">failed</span> Could not reset the framing.');
            return;
          }
          const s = scene;
          catalog.updateScene(s.id, { hasFraming: false });
          dlg.close();
          if (confirm('Re-render ' + s.model + ' with automatic framing now?')) {
            start('selected', [s.id]);
          }
        });
    });

    return { open };
  })();

  load();
})();
''';

  /// Vanilla JS (no external deps, per the self-contained-dashboard style):
  /// polls /admin/metrics every 2s for a live reading, and separately loads
  /// persisted history from /admin/metrics/history for whichever range is
  /// selected (1 minute / 1 hour / 24 hours / 1 week) so the graphs survive
  /// a page reload or server restart instead of starting blank every time.
  static const _adminMetricsScript = r'''
(function () {
  const RANGE_CAPS = { minute: 45, hour: 60, day: 24, week: 24 * 7 };
  let currentRange = 'minute';
  let cap = RANGE_CAPS[currentRange];
  const history = { cpu: [], ram: [], rx: [], tx: [], diskRead: [], diskWrite: [] };

  function push(arr, v) {
    arr.push(v);
    if (arr.length > cap) arr.shift();
  }

  function fmtBytes(v) {
    if (v == null) return '–';
    const units = ['B', 'KB', 'MB', 'GB', 'TB'];
    let i = 0, val = v;
    while (val >= 1024 && i < units.length - 1) { val /= 1024; i++; }
    return val.toFixed(val >= 10 || i === 0 ? 0 : 1) + ' ' + units[i];
  }

  function fmtRate(v) {
    return v == null ? '–' : fmtBytes(v) + '/s';
  }

  // Backs each canvas with a devicePixelRatio-scaled bitmap (drawn in CSS
  // pixel coordinates via ctx.scale) so lines stay crisp instead of being
  // upscaled/blurred by the browser. Returns null while the canvas isn't
  // visible (e.g. its tab isn't active — panels start display:none, but
  // polling runs in the background regardless): getBoundingClientRect is
  // 0×0 there, and there's no CSS size to size the bitmap to yet. Skipping
  // the draw in that case (rather than falling back to some other size) is
  // what makes this self-correcting — the very first draw AFTER the tab
  // becomes visible sizes the bitmap correctly, once, with no stale cache
  // or compounding resize to work around.
  function ensureHiDPI(canvas) {
    const rect = canvas.getBoundingClientRect();
    if (rect.width < 1 || rect.height < 1) return null;
    if (canvas._ctx && canvas._cssW === rect.width && canvas._cssH === rect.height) {
      return canvas._ctx;
    }
    const dpr = window.devicePixelRatio || 1;
    canvas.width = Math.round(rect.width * dpr);
    canvas.height = Math.round(rect.height * dpr);
    const ctx = canvas.getContext('2d');
    ctx.scale(dpr, dpr);
    canvas._cssW = rect.width;
    canvas._cssH = rect.height;
    canvas._ctx = ctx;
    return ctx;
  }

  // Shared tooltip element for chart hover (one for all four graphs).
  const tip = document.createElement('div');
  tip.className = 'chart-tip';
  document.body.appendChild(tip);

  // Autoscaled graphs (maxValue null) never scale below [minScale], so a
  // few KB/s of idle chatter stays near the floor instead of filling the
  // chart the way a real burst would.
  function drawGraph(canvas, series, maxValue, minScale) {
    if (!canvas) return;
    canvas._series = series;
    const ctx = ensureHiDPI(canvas);
    if (!ctx) return; // hidden right now — history keeps accumulating either way
    const w = canvas._cssW, h = canvas._cssH;
    ctx.clearRect(0, 0, w, h);
    ctx.strokeStyle = '#2c2640';
    ctx.lineWidth = 1;
    ctx.beginPath();
    for (let i = 1; i <= 3; i++) {
      const y = Math.round(h * i / 4) + 0.5;
      ctx.moveTo(0, y);
      ctx.lineTo(w, y);
    }
    ctx.stroke();

    let max = maxValue;
    if (max == null) {
      max = minScale || 1;
      for (const s of series) {
        for (const v of s.values) max = Math.max(max, v);
      }
    }

    for (const s of series) {
      const values = s.values;
      if (values.length < 2) continue;
      const pts = values.map((v, i) => ({
        x: (w * i) / (values.length - 1),
        y: h - (Math.min(v, max) / max) * h,
      }));
      ctx.strokeStyle = s.color;
      ctx.lineWidth = 2;
      ctx.lineJoin = 'round';
      ctx.lineCap = 'round';
      ctx.beginPath();
      ctx.moveTo(pts[0].x, pts[0].y);
      // Smooth the polyline into a curve by drawing a quadratic segment
      // through the midpoint of each pair of points — avoids the jagged,
      // "low-res" look of a raw point-to-point line with no extra libs.
      // The very first hop goes to mid(0,1) (a tiny straight nub) instead of
      // curving straight from pts[0], so every quadratic segment afterward
      // is symmetric — control point pts[i] sits at t=0.5 between two
      // midpoints. Without this, the first segment was the odd one out
      // (start = pts[0] exactly, not a midpoint), so the on-curve point
      // near pts[1] landed off to the side of where a hover marker placed
      // at pts[1] expected it to be.
      if (pts.length > 2) {
        ctx.lineTo((pts[0].x + pts[1].x) / 2, (pts[0].y + pts[1].y) / 2);
      }
      for (let i = 1; i < pts.length - 1; i++) {
        const mx = (pts[i].x + pts[i + 1].x) / 2;
        const my = (pts[i].y + pts[i + 1].y) / 2;
        ctx.quadraticCurveTo(pts[i].x, pts[i].y, mx, my);
      }
      ctx.lineTo(pts[pts.length - 1].x, pts[pts.length - 1].y);
      ctx.stroke();
    }

    // Hover crosshair + markers at the sample nearest the cursor.
    if (canvas._hoverFrac != null) {
      const x = canvas._hoverFrac * w;
      ctx.strokeStyle = 'rgba(236,232,247,0.25)';
      ctx.lineWidth = 1;
      ctx.beginPath();
      ctx.moveTo(x + 0.5, 0);
      ctx.lineTo(x + 0.5, h);
      ctx.stroke();
      for (const s of series) {
        const values = s.values;
        if (!values.length) continue;
        const i = Math.round(canvas._hoverFrac * (values.length - 1));
        const px = values.length > 1 ? (w * i) / (values.length - 1) : 0;
        const yOf = (v) => h - (Math.min(v, max) / max) * h;
        // The line itself is smoothed (quadratic through segment midpoints),
        // so at interior samples the rendered curve sits at
        // (prev + 6*this + next) / 8, not at the raw sample — put the marker
        // on the curve so it never floats off the line at sharp peaks.
        const py = (i > 0 && i < values.length - 1)
            ? (yOf(values[i - 1]) + 6 * yOf(values[i]) + yOf(values[i + 1])) / 8
            : yOf(values[i]);
        ctx.fillStyle = s.color;
        ctx.beginPath();
        ctx.arc(px, py, 3.5, 0, Math.PI * 2);
        ctx.fill();
      }
    }
  }

  function redrawAll() {
    drawGraph(document.getElementById('cpuGraph'),
        [{ values: history.cpu, color: '#8a7ee0', label: 'CPU' }], 100);
    drawGraph(document.getElementById('ramGraph'),
        [{ values: history.ram, color: '#8a7ee0', label: 'RAM' }], 100);
    drawGraph(document.getElementById('netGraph'), [
      { values: history.rx, color: '#8a7ee0', label: '↓ down' },
      { values: history.tx, color: '#7ee08a', label: '↑ up' },
    ], null, 256 * 1024);
    drawGraph(document.getElementById('diskGraph'), [
      { values: history.diskRead, color: '#8a7ee0', label: '↓ read' },
      { values: history.diskWrite, color: '#7ee08a', label: '↑ write' },
    ], null, 4 * 1024 * 1024);
  }

  function esc(v) {
    return String(v == null ? '' : v).replace(/[&<>"']/g, (c) => ({
      '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;',
    })[c]);
  }

  // Shows the exact value(s) at the hovered sample in a floating tooltip
  // and redraws the chart with a crosshair. `fmt` formats one raw value
  // (percent for CPU/RAM, bytes/s for network and disk).
  function attachHover(canvas, fmt) {
    if (!canvas) return;
    canvas.addEventListener('mousemove', (e) => {
      const rect = canvas.getBoundingClientRect();
      if (rect.width < 1) return;
      canvas._hoverFrac =
          Math.min(1, Math.max(0, (e.clientX - rect.left) / rect.width));
      redrawAll();
      let html = '';
      for (const s of canvas._series || []) {
        const values = s.values;
        if (!values.length) continue;
        const i = Math.round(canvas._hoverFrac * (values.length - 1));
        html += '<div><span style="color:' + s.color + '">●</span> '
            + esc(s.label) + ' <strong>' + esc(fmt(values[i])) + '</strong></div>';
      }
      if (!html) { tip.style.display = 'none'; return; }
      tip.innerHTML = html;
      tip.style.display = 'block';
      const tw = tip.offsetWidth;
      const left = e.clientX + 14 + tw > window.innerWidth
          ? e.clientX - 14 - tw : e.clientX + 14;
      tip.style.left = left + 'px';
      tip.style.top = (e.clientY - 12) + 'px';
    });
    canvas.addEventListener('mouseleave', () => {
      canvas._hoverFrac = null;
      tip.style.display = 'none';
      redrawAll();
    });
  }

  attachHover(document.getElementById('cpuGraph'), (v) => v.toFixed(1) + '%');
  attachHover(document.getElementById('ramGraph'), (v) => v.toFixed(1) + '%');
  attachHover(document.getElementById('netGraph'), fmtRate);
  attachHover(document.getElementById('diskGraph'), fmtRate);

  // ---- Tile click: what is behind the number ---------------------------
  // /admin/metrics/processes samples for ~1s per call, so the dialog polls
  // it back to back while open rather than on a fixed timer.
  const procDialog = document.getElementById('procDialog');
  const procTitles = { cpu: 'CPU', ram: 'RAM', net: 'Network', disk: 'SSD' };
  const STATE_COLORS = {
    'User': '#8a7ee0', 'Nice': '#a07ee0', 'System': '#e0a07e',
    'I/O wait': '#e07e7e', 'IRQ': '#e0c87e', 'Soft IRQ': '#c8e07e',
    'Steal': '#7ec8e0', 'Idle': '#2c2640',
  };
  let procKind = null;
  let procLast = null;
  let procBusy = false;

  function groupProcesses(list) {
    const by = new Map();
    for (const p of list) {
      const key = p.name + '\u0000' + (p.description || '');
      let g = by.get(key);
      if (!g) {
        g = Object.assign({}, p, {
          count: 0, cpuPercent: 0, ramBytes: 0,
          readBytesPerSec: 0, writeBytesPerSec: 0, pids: [],
        });
        by.set(key, g);
      }
      g.count++;
      g.pids.push(p.pid);
      g.cpuPercent += p.cpuPercent || 0;
      g.ramBytes += p.ramBytes || 0;
      g.readBytesPerSec += p.readBytesPerSec || 0;
      g.writeBytesPerSec += p.writeBytesPerSec || 0;
    }
    return [...by.values()];
  }

  function procCell(p) {
    const label = p.count > 1
        ? esc(p.name) + ' <span class="muted">×' + p.count + '</span>'
        : esc(p.name);
    const where = [];
    if (p.parent && p.count == null) where.push('started by ' + esc(p.parent));
    if (p.container) where.push('container ' + esc(p.container));
    return '<div class="proc-name">' + label + '</div>'
        + (p.description ? '<div class="proc-desc">' + esc(p.description) + '</div>' : '')
        + (where.length ? '<div class="proc-desc muted">' + where.join(' · ') + '</div>' : '')
        + (p.command && p.count == null
            ? '<div class="proc-cmd">' + esc(p.command) + '</div>' : '');
  }

  function throughputTable(rows, inLabel, outLabel) {
    const sorted = rows.slice().sort((a, b) =>
        ((b.in || 0) + (b.out || 0)) - ((a.in || 0) + (a.out || 0)));
    if (!sorted.length) return '<div class="muted">Nothing to show.</div>';
    return '<table class="proc-table"><thead><tr><th>Name</th><th class="n">'
        + inLabel + '</th><th class="n">' + outLabel + '</th></tr></thead><tbody>'
        + sorted.map((r) => '<tr><td class="proc-name">' + esc(r.name) + '</td><td class="n">'
            + fmtRate(r.in) + '</td><td class="n">' + fmtRate(r.out) + '</td></tr>').join('')
        + '</tbody></table>';
  }

  function renderProc() {
    const d = procLast;
    if (!d || !procKind) return;
    const note = document.getElementById('procNote');
    const summary = document.getElementById('procSummary');
    const table = document.getElementById('procTable');
    if (!d.platformSupported) {
      note.style.display = 'block';
      note.textContent = 'A breakdown isn\'t available on this server\'s OS.';
      summary.innerHTML = table.innerHTML = '';
      return;
    }
    const notes = [];
    if (d.scope === 'container' && procKind !== 'net') {
      notes.push('Only the luma-sync container\'s own processes are visible, so '
          + 'other containers (renderer, SearXNG, Caddy) and the host are missing. '
          + 'Mount /proc:/host/proc:ro into the container to see everything.');
    }
    if (procKind === 'net') {
      notes.push('The OS doesn\'t count network traffic per process, so this is per '
          + 'network interface. On Linux, docker0 / br-… / veth… are containers\' virtual links.');
    }
    if (procKind === 'disk' && !d.processIoAvailable) {
      notes.push('Per-process disk counters aren\'t readable from inside the '
          + 'container, so only per-disk totals are shown.');
    }
    note.style.display = notes.length ? 'block' : 'none';
    note.textContent = notes.join(' ');

    summary.innerHTML = '';
    if (procKind === 'cpu' && d.cpuStates && d.cpuStates.length) {
      const states = d.cpuStates.filter((s) => s.percent > 0.05);
      summary.innerHTML = '<div class="proc-states">'
          + states.map((s) => '<span style="width:' + s.percent.toFixed(2) + '%;background:'
              + (STATE_COLORS[s.label] || '#6f688a') + '"></span>').join('')
          + '</div><div class="proc-legend">'
          + states.map((s) => '<span><i style="background:'
              + (STATE_COLORS[s.label] || '#6f688a') + '"></i>' + esc(s.label) + ' '
              + s.percent.toFixed(1) + '%</span>').join('')
          + '</div>';
    }

    if (procKind === 'net') {
      table.innerHTML = throughputTable(d.interfaces || [], '↓ down', '↑ up');
      return;
    }
    let html = '';
    if (procKind === 'disk') {
      html += '<div class="proc-section">Disks</div>'
          + throughputTable(d.disks || [], '↓ read', '↑ write');
      if (!d.processIoAvailable) { table.innerHTML = html; return; }
      html += '<div class="proc-section">Processes</div>';
    }

    let list = d.processes || [];
    if (document.getElementById('procGroup').checked) list = groupProcesses(list);
    const metric = {
      cpu: (p) => p.cpuPercent || 0,
      ram: (p) => p.ramBytes || 0,
      disk: (p) => (p.readBytesPerSec || 0) + (p.writeBytesPerSec || 0),
    }[procKind];
    list = list.slice().sort((a, b) => metric(b) - metric(a)).slice(0, 30);
    const top = list.length ? Math.max(metric(list[0]), 1e-9) : 1;
    const head = {
      cpu: '<th class="n">CPU</th><th class="n">RAM</th>',
      ram: '<th class="n">RAM</th><th class="n">CPU</th>',
      disk: '<th class="n">↓ read</th><th class="n">↑ write</th>',
    }[procKind];
    const ramPct = (b) => d.ramTotalBytes
        ? ' <span class="muted">' + (b / d.ramTotalBytes * 100).toFixed(1) + '%</span>' : '';
    const cells = (p) => {
      const cpu = p.cpuPercent == null ? '–' : p.cpuPercent.toFixed(1) + '%';
      const ram = p.ramBytes == null ? '–' : fmtBytes(p.ramBytes);
      if (procKind === 'cpu') return '<td class="n">' + cpu + '</td><td class="n">' + ram + '</td>';
      if (procKind === 'ram') {
        return '<td class="n">' + ram + ramPct(p.ramBytes || 0) + '</td><td class="n">' + cpu + '</td>';
      }
      return '<td class="n">' + fmtRate(p.readBytesPerSec) + '</td><td class="n">'
          + fmtRate(p.writeBytesPerSec) + '</td>';
    };
    html += '<table class="proc-table"><thead><tr><th>Process</th><th class="n">PID</th>'
        + head + '</tr></thead><tbody>'
        + list.map((p) => '<tr><td>' + procCell(p)
            + '<div class="proc-bar" style="width:' + (metric(p) / top * 100).toFixed(1) + '%"></div></td>'
            + '<td class="n muted">' + (p.pids ? (p.pids.length > 1 ? p.pids.length + ' pids' : p.pids[0]) : p.pid) + '</td>'
            + cells(p) + '</tr>').join('')
        + '</tbody></table>';
    table.innerHTML = html;
  }

  async function pollProc() {
    if (procBusy || !procDialog.open) return;
    procBusy = true;
    try {
      const res = await fetch('/admin/metrics/processes');
      if (res.ok) {
        procLast = await res.json();
        document.getElementById('procLive').textContent = procLast.sampleSeconds
            ? 'Live · averaged over the last ' + procLast.sampleSeconds.toFixed(1) + 's'
            : 'Live';
        renderProc();
      } else {
        document.getElementById('procLive').textContent = 'Couldn\'t load (' + res.status + ')';
      }
    } catch (e) {
      document.getElementById('procLive').textContent = 'Couldn\'t reach the server';
    }
    procBusy = false;
    if (procDialog.open) setTimeout(pollProc, 1000);
  }

  function openProc(kind) {
    procKind = kind;
    document.getElementById('procTitle').textContent = procTitles[kind] + ' breakdown';
    document.getElementById('procGroup').parentElement.style.display =
        kind === 'net' ? 'none' : '';
    if (procLast) renderProc();
    else document.getElementById('procTable').innerHTML = '';
    if (!procDialog.open) procDialog.showModal();
    pollProc();
  }

  document.querySelectorAll('.metric-card[data-kind]').forEach((card) =>
      card.addEventListener('click', () => openProc(card.dataset.kind)));
  document.getElementById('procClose').addEventListener('click', () => procDialog.close());
  document.getElementById('procGroup').addEventListener('change', renderProc);
  procDialog.addEventListener('click', (e) => {
    if (e.target === procDialog) procDialog.close();
  });

  // Rebuilds the `history` arrays (as drawn on the graphs) from a server
  // history payload — same derived fields poll() computes per live sample
  // (RAM as a percentage, etc.), just applied to a whole point list at once.
  function seedHistory(points) {
    history.cpu = points.map((p) => p.cpuPercent).filter((v) => v != null);
    history.ram = points
        .filter((p) => p.ramUsedBytes != null && p.ramTotalBytes)
        .map((p) => (p.ramUsedBytes / p.ramTotalBytes) * 100);
    history.rx = points.map((p) => p.netRxBytesPerSec).filter((v) => v != null);
    history.tx = points.map((p) => p.netTxBytesPerSec).filter((v) => v != null);
    history.diskRead =
        points.map((p) => p.diskReadBytesPerSec).filter((v) => v != null);
    history.diskWrite =
        points.map((p) => p.diskWriteBytesPerSec).filter((v) => v != null);
  }

  async function loadRange(range) {
    currentRange = range;
    cap = RANGE_CAPS[range];
    document.querySelectorAll('.range-btn').forEach((b) =>
        b.classList.toggle('active', b.dataset.range === range));
    try {
      const res = await fetch('/admin/metrics/history?range=' + range);
      if (res.ok) {
        const data = await res.json();
        seedHistory(data.points || []);
        redrawAll();
      }
    } catch (e) {}
  }

  document.querySelectorAll('.range-btn').forEach((b) =>
      b.addEventListener('click', () => loadRange(b.dataset.range)));

  async function poll() {
    let res;
    try {
      res = await fetch('/admin/metrics');
    } catch (e) {
      return;
    }
    if (!res.ok) return;
    const m = await res.json();

    if (!m.platformSupported) {
      document.getElementById('metricsUnsupported').style.display = 'block';
      document.getElementById('metricsGrid').style.display = 'none';
      return;
    }

    if (m.cpuPercent != null) {
      document.getElementById('cpuValue').textContent = m.cpuPercent.toFixed(1) + '%';
    }
    if (m.ramUsedBytes != null && m.ramTotalBytes) {
      document.getElementById('ramValue').textContent =
          fmtBytes(m.ramUsedBytes) + ' / ' + fmtBytes(m.ramTotalBytes);
    }
    if (m.netRxBytesPerSec != null && m.netTxBytesPerSec != null) {
      document.getElementById('netValue').textContent =
          '↓ ' + fmtRate(m.netRxBytesPerSec) + '   ↑ ' + fmtRate(m.netTxBytesPerSec);
    }
    document.getElementById('diskValue').textContent =
        (m.diskReadBytesPerSec != null && m.diskWriteBytesPerSec != null)
            ? '↓ ' + fmtRate(m.diskReadBytesPerSec) + '   ↑ ' + fmtRate(m.diskWriteBytesPerSec)
            : 'Not available on this host';

    // The server records this same poll into its own history (see
    // Api._adminMetrics), so the finest ("1 minute") view can just append
    // the live reading locally. Coarser ranges are re-fetched wholesale
    // instead, since a single new sample barely moves a minute/hour bucket.
    if (currentRange === 'minute') {
      if (m.cpuPercent != null) push(history.cpu, m.cpuPercent);
      if (m.ramUsedBytes != null && m.ramTotalBytes) {
        push(history.ram, (m.ramUsedBytes / m.ramTotalBytes) * 100);
      }
      if (m.netRxBytesPerSec != null && m.netTxBytesPerSec != null) {
        push(history.rx, m.netRxBytesPerSec);
        push(history.tx, m.netTxBytesPerSec);
      }
      if (m.diskReadBytesPerSec != null && m.diskWriteBytesPerSec != null) {
        push(history.diskRead, m.diskReadBytesPerSec);
        push(history.diskWrite, m.diskWriteBytesPerSec);
      }
      redrawAll();
    }
  }

  // ---- Storage doughnut (bytes per database) ---------------------------
  const STORAGE_COLORS = [
    '#8a7ee0','#7ee08a','#e0c87e','#e07e7e','#7ec8e0','#c87ee0',
    '#7ee0c8','#e0a07e','#a07ee0','#e07ea0','#a0c8e0','#c8e07e',
    '#e0c8a0','#8ae0a0','#a0a0e0','#e08a7e','#8ac87e','#c8a0e0',
    '#7ea0e0','#e0c87e','#8ae0c8','#a0e0c8',
  ];

  function drawStorageChart(entries, totalBytes) {
    const canvas = document.getElementById('storageChart');
    const legend = document.getElementById('storageLegend');
    const totalEl = document.getElementById('storageTotal');
    if (!canvas || !legend || !totalEl) return;
    if (!entries || !entries.length || totalBytes === 0) {
      const ctx0 = ensureHiDPI(canvas);
      if (ctx0) {
        ctx0.clearRect(0,0,canvas._cssW||220,canvas._cssH||220);
        ctx0.fillStyle = '#6f688a';
        ctx0.font = '12px system-ui, sans-serif';
        ctx0.textAlign = 'center';
        const w = canvas._cssW || 220, h = canvas._cssH || 220;
        ctx0.fillText('No storage used yet', w/2, h/2);
      }
      legend.innerHTML = '<span class="muted" style="font-size:13px">All stores are empty — data appears here once accounts and content exist.</span>';
      totalEl.textContent = 'Total: ' + fmtBytes(0);
      return;
    }
    const ctx = ensureHiDPI(canvas);
    if (!ctx) {
      // Canvas hidden (tab not active) — still build legend; chart draws on next frame.
      let html = '';
      entries.forEach((e, i) => {
        const color = STORAGE_COLORS[i % STORAGE_COLORS.length];
        const pct = ((e.bytes / totalBytes) * 100);
        html += '<div class="storage-legend-item">'
          + '<span class="storage-legend-swatch" style="background:' + color + '"></span>'
          + '<span class="storage-legend-label">' + esc(e.label) + '</span>'
          + '<span class="storage-legend-value">' + esc(fmtBytes(e.bytes)) + '</span>'
          + '<span class="storage-legend-pct">' + pct.toFixed(1) + '%</span>'
          + '</div>';
      });
      legend.innerHTML = html;
      totalEl.textContent = 'Total: ' + fmtBytes(totalBytes) + ' across ' + entries.length + ' stores';
      return;
    }
    const w = canvas._cssW, h = canvas._cssH;
    const cx = w / 2, cy = h / 2;
    const outerR = Math.min(w, h) / 2 - 6;
    const innerR = outerR * 0.58;
    ctx.clearRect(0, 0, w, h);

    let angle = -Math.PI / 2;
    entries.forEach((e, i) => {
      const color = STORAGE_COLORS[i % STORAGE_COLORS.length];
      const slice = (e.bytes / totalBytes) * Math.PI * 2;
      if (slice <= 0) return;
      ctx.beginPath();
      ctx.moveTo(cx + Math.cos(angle) * innerR, cy + Math.sin(angle) * innerR);
      ctx.arc(cx, cy, outerR, angle, angle + slice);
      ctx.arc(cx, cy, innerR, angle + slice, angle, true);
      ctx.closePath();
      ctx.fillStyle = color;
      ctx.fill();
      // thin separator between slices
      ctx.strokeStyle = '#151122';
      ctx.lineWidth = 1.5;
      ctx.stroke();
      // stash slice for hit-test tooltip
      e._start = angle; e._end = angle + slice; e._color = color;
      angle += slice;
    });

    // center label
    ctx.fillStyle = '#ece8f7';
    ctx.font = '700 14px system-ui, sans-serif';
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.fillText(fmtBytes(totalBytes), cx, cy - 4);
    ctx.fillStyle = '#8d86a8';
    ctx.font = '10px system-ui, sans-serif';
    ctx.fillText('total', cx, cy + 12);

    // legend
    let html2 = '';
    entries.forEach((e, i) => {
      const color = STORAGE_COLORS[i % STORAGE_COLORS.length];
      const pct = ((e.bytes / totalBytes) * 100);
      html2 += '<div class="storage-legend-item">'
        + '<span class="storage-legend-swatch" style="background:' + color + '"></span>'
        + '<span class="storage-legend-label">' + esc(e.label) + '</span>'
        + '<span class="storage-legend-value">' + esc(fmtBytes(e.bytes)) + '</span>'
        + '<span class="storage-legend-pct">' + pct.toFixed(1) + '%</span>'
        + '</div>';
    });
    legend.innerHTML = html2;
    totalEl.textContent = 'Total: ' + fmtBytes(totalBytes) + ' across ' + entries.length + ' stores';

    // hover tooltip for slices
    if (!canvas._storageHoverBound) {
      canvas._storageHoverBound = true;
      const hoverTip = tip;
      canvas.addEventListener('mousemove', (ev) => {
        const rect = canvas.getBoundingClientRect();
        const x = ev.clientX - rect.left, y = ev.clientY - rect.top;
        const scaleX = (canvas._cssW || 220) / rect.width;
        const scaleY = (canvas._cssH || 220) / rect.height;
        const lx = x * scaleX, ly = y * scaleY;
        const dx = lx - cx, dy = ly - cy;
        const dist = Math.sqrt(dx*dx + dy*dy);
        if (dist < innerR || dist > outerR) { hoverTip.style.display = 'none'; return; }
        let a = Math.atan2(dy, dx);
        if (a < -Math.PI/2) a += Math.PI*2;
        let hit = null;
        for (const e of entries) {
          let s = e._start, en = e._end;
          if (a >= s && a < en) { hit = e; break; }
        }
        if (!hit) { hoverTip.style.display = 'none'; return; }
        const pct2 = ((hit.bytes / totalBytes)*100).toFixed(1);
        hoverTip.innerHTML = '<div><span style="color:' + hit._color + '">●</span> '
          + esc(hit.label) + ' <strong>' + esc(fmtBytes(hit.bytes)) + '</strong>'
          + ' <span class="t">' + pct2 + '%</span></div>';
        hoverTip.style.display = 'block';
        const tw = hoverTip.offsetWidth;
        const left = ev.clientX + 14 + tw > window.innerWidth ? ev.clientX - 14 - tw : ev.clientX + 14;
        hoverTip.style.left = left + 'px';
        hoverTip.style.top = (ev.clientY - 12) + 'px';
      });
      canvas.addEventListener('mouseleave', () => { hoverTip.style.display = 'none'; });
    }
  }

  let storageCache = null;
  async function loadStorage() {
    try {
      const res = await fetch('/admin/storage');
      if (!res.ok) return;
      const data = await res.json();
      storageCache = data;
      const serverStorageValue = document.getElementById('serverStorageValue');
      if (serverStorageValue) serverStorageValue.textContent = data.capacityText;
      drawStorageChart(data.entries || [], data.totalBytes || 0);
    } catch (_) {}
  }

  // Redraw cached storage chart when tab becomes visible (canvas was 0×0 before).
  const metricsPanel = document.getElementById('panel-metrics');
  if (metricsPanel) {
    const obs = new MutationObserver(() => {
      if (metricsPanel.classList.contains('active') && storageCache) {
        drawStorageChart(storageCache.entries || [], storageCache.totalBytes || 0);
      }
      // also keep live graphs crisp after tab switch
      redrawAll();
    });
    obs.observe(metricsPanel, { attributes: true, attributeFilter: ['class'] });
    window.addEventListener('resize', () => {
      if (storageCache) drawStorageChart(storageCache.entries || [], storageCache.totalBytes || 0);
      redrawAll();
    });
  }

  loadRange('minute');
  poll();
  loadStorage();
  setInterval(poll, 2000);
  setInterval(() => {
    if (currentRange !== 'minute') loadRange(currentRange);
  }, 30000);
  setInterval(loadStorage, 30000);
})();
''';

  // ---- Helpers -------------------------------------------------------------

  /// PBKDF2 over the client's already-derived auth key, on a background
  /// isolate with a server-wide concurrency cap (see [pbkdf2Sha256Async]).
  Future<Uint8List> _hashAuthKey(Uint8List authKey, Uint8List salt) =>
      pbkdf2Sha256Async(authKey, salt, _serverHashIterations, 32);

  /// Creates a session and returns (token, expiresAtMs). Caller holds the lock.
  Future<(String, int)> _createSession(StoredUser user,
      {String? deviceLabel}) async {
    final token = base64UrlEncode(randomBytes(32)).replaceAll('=', '');
    final tokenHash = c.sha256.convert(utf8.encode(token)).toString();
    final now = DateTime.now().millisecondsSinceEpoch;
    final expires = now + config.tokenTtl.inMilliseconds;
    store.pruneSessions();
    store.sessionsByTokenHash[tokenHash] = StoredSession(
      tokenHash: tokenHash,
      userId: user.id,
      createdAtMs: now,
      expiresAtMs: expires,
      deviceLabel: _sanitizeDeviceLabel(deviceLabel),
    );
    await store.saveSessions();
    return (token, expires);
  }

  /// Trims and caps a client-supplied device label so it can't be used to
  /// stuff an oversized/garbage value into the sessions file.
  static String? _sanitizeDeviceLabel(String? raw) {
    final trimmed = raw?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed.length > 60 ? trimmed.substring(0, 60) : trimmed;
  }

  /// Generates a fresh 6-digit verification code, stores only its hash
  /// against the user (mirroring how session tokens are handled), and
  /// returns the raw code to send by email. Caller holds the store lock.
  /// Emails a signed-in account a code proving it owns its address — for
  /// accounts approved by hand (manual mode never sends one at sign-up) that
  /// now need a verified email, e.g. to accept an invite.
  Future<Response> _sendEmailVerificationCode(
      Request request, StoredUser user) async {
    if (user.emailVerifiedAtMs != null) {
      return jsonResponse(200, {'verified': true});
    }
    if (!mailer.resendConfig.enabled) {
      return errorResponse(503, 'mail_not_configured',
          'This server cannot send email, so it cannot verify addresses. '
              'Ask the server operator to set up email.');
    }
    if (!_resendLimiter.allow(user.email) || !_allowVerificationSend(request)) {
      return errorResponse(429, 'rate_limited',
          'Too many verification requests. Try again later.');
    }
    return store.lock.synchronized(() async {
      final code = await _issueVerificationCode(user);
      await store.saveUsers();
      await _sendVerificationEmail(user, code);
      return jsonResponse(200, {'verified': false, 'sent': true});
    });
  }

  Future<Response> _confirmEmail(Request request, StoredUser user) async {
    if (user.emailVerifiedAtMs != null) {
      return jsonResponse(200, {'verified': true});
    }
    final body = await _readJson(request);
    final code = body['code'];
    if (code is! String || !RegExp(r'^\d{6}$').hasMatch(code)) {
      return errorResponse(
          400, 'bad_code', 'Enter the 6-digit code from your email.');
    }
    return store.lock.synchronized(() async {
      // Keyed by account, not address: only this account's own session can
      // reach here, so nobody else can burn its code with wrong guesses.
      final attemptKey = 'account:${user.id}';
      if (!_codeAttemptLimiter.allow(attemptKey)) {
        user.verificationTokenHash = null;
        user.verificationExpiresAtMs = null;
        await store.saveUsers();
        return errorResponse(429, 'too_many_attempts',
            'Too many incorrect attempts. Request a new code.');
      }
      final hash = user.verificationTokenHash;
      final now = DateTime.now().millisecondsSinceEpoch;
      if (hash == null || (user.verificationExpiresAtMs ?? 0) <= now) {
        return errorResponse(
            400, 'code_expired', 'That code has expired. Request a new one.');
      }
      final codeHash = c.sha256.convert(utf8.encode(code)).toString();
      if (!constantTimeEquals(utf8.encode(hash), utf8.encode(codeHash))) {
        return errorResponse(400, 'bad_code', 'That code is incorrect.');
      }
      user.emailVerifiedAtMs = now;
      user.verificationTokenHash = null;
      user.verificationExpiresAtMs = null;
      _codeAttemptLimiter.forget(attemptKey);
      await store.saveUsers();
      await store.logActivity(
          'account_verified', '${user.email} verified their email');
      return jsonResponse(200, {'verified': true});
    });
  }

  Future<String> _issueVerificationCode(StoredUser user) async {
    final code = randomDigits(6);
    user.verificationTokenHash = c.sha256.convert(utf8.encode(code)).toString();
    user.verificationExpiresAtMs = DateTime.now().millisecondsSinceEpoch +
        config.verificationTtl.inMilliseconds;
    return code;
  }

  /// Best-effort send; a Resend outage should not make registration fail
  /// outright since the user can always request a fresh code.
  Future<void> _sendVerificationEmail(StoredUser user, String code) async {
    try {
      await mailer.sendVerificationCode(toEmail: user.email, code: code);
    } catch (e) {
      stderr.writeln(
          '[luma] could not send verification email to ${user.email}: $e');
    }
  }

  static String? _nullIfBlank(String? raw) {
    final trimmed = raw?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  static String? _normalizeEmail(Object? raw) {
    if (raw is! String) return null;
    final email = raw.trim().toLowerCase();
    if (email.length > 254 || !emailPattern.hasMatch(email)) return null;
    return email;
  }

  /// The `recoveryEnvelope` / `recoveryKeyBox` pair in [body] (see
  /// [StoredUser.recoveryEnvelope]), each still base64. [present] is false
  /// when the body carries neither; [valid] is false when it carries only
  /// one, or one that is not a plausible sealed key.
  static ({bool present, bool valid, String? envelope, String? box})
      _readRecoveryPair(Map<String, dynamic> body) {
    final rawEnvelope = body['recoveryEnvelope'];
    final rawBox = body['recoveryKeyBox'];
    if (rawEnvelope == null && rawBox == null) {
      return (present: false, valid: true, envelope: null, box: null);
    }
    final ok = _decodeB64(rawEnvelope, minLen: 32, maxLen: 256) != null &&
        _decodeB64(rawBox, minLen: 32, maxLen: 256) != null &&
        (rawEnvelope as String).length <=
            AccountDatabase.maxRecoveryFieldLength &&
        (rawBox as String).length <= AccountDatabase.maxRecoveryFieldLength;
    return ok
        ? (
            present: true,
            valid: true,
            envelope: rawEnvelope,
            box: rawBox,
          )
        : (present: true, valid: false, envelope: null, box: null);
  }

  static Uint8List? _decodeB64(Object? raw,
      {required int minLen, required int maxLen}) {
    if (raw is! String || raw.length > 512) return null;
    try {
      final bytes = base64Decode(raw);
      if (bytes.length < minLen || bytes.length > maxLen) return null;
      return Uint8List.fromList(bytes);
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>> _readJson(Request request, {int maxBytes = _maxJsonBody}) async {
    final declared = request.contentLength ?? -1;
    if (declared > maxBytes) {
      throw const FormatException('body too large');
    }
    // Enforce the cap while streaming, not after: a chunked request has no
    // Content-Length, so checking only the fully-buffered string would let a
    // client stream an arbitrarily large body into RAM first.
    Future<String> readCapped() async {
      final builder = BytesBuilder(copy: false);
      await for (final chunk in request.read()) {
        builder.add(chunk);
        if (builder.length > maxBytes) {
          throw const FormatException('body too large');
        }
      }
      return utf8.decode(builder.takeBytes());
    }

    final body = await readCapped().timeout(const Duration(seconds: 15),
        onTimeout: () => throw const FormatException('body read timed out'));
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('expected JSON object');
    }
    return decoded;
  }
}

/// One node of the /admin/website page tree: a path segment that either is
/// an actual page ([pagePath] set), a folder grouping deeper pages
/// ([children] non-empty), or both — e.g. `wiki/simply-cozy` existing
/// alongside `wiki/simply-cozy/sub-page`.
class _WikiTreeNode {
  final Map<String, _WikiTreeNode> children = {};
  String? pagePath;

  /// Set when no page exists at this path, but some other page links to it.
  String? phantomPath;
}

/// Result type for [Api._parseSharedEventBody]: either a validated set of
/// fields or a single validation error to surface to the client.
class _ParsedSharedEvent {
  const _ParsedSharedEvent({
    required this.title,
    required this.description,
    required this.location,
    required this.startMs,
    required this.endMs,
    required this.allDay,
    required this.color,
    required this.recurrence,
    required this.recurrenceEndMs,
    required this.reminderMinutes,
    required this.visibility,
    required this.visibleMemberUserIds,
  });

  final String title;
  final String? description;
  final String? location;
  final int startMs;
  final int endMs;
  final bool allDay;
  final int color;
  final String recurrence;
  final int? recurrenceEndMs;
  final int? reminderMinutes;
  final String visibility;
  final List<String> visibleMemberUserIds;
}

class _ParseError {
  const _ParseError(this.code, this.message);
  final String code;
  final String message;
}
