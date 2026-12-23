import 'dart:async';
import 'dart:io';

import 'package:shelf/shelf_io.dart' as shelf_io;

import 'package:luma_sync_server/ai_benchmark_store.dart';
import 'package:luma_sync_server/ai_model_catalog.dart';
import 'package:luma_sync_server/ai_usage_store.dart';
import 'package:luma_sync_server/api.dart';
import 'package:luma_sync_server/document_benchmarks.dart';
import 'package:luma_sync_server/chat_store.dart';
import 'package:luma_sync_server/cs2_offline_store.dart';
import 'package:luma_sync_server/family_store.dart';
import 'package:luma_sync_server/mail.dart';
import 'package:luma_sync_server/recipe_store.dart';
import 'package:luma_sync_server/store.dart';
import 'package:luma_sync_server/subway_store.dart';

Future<void> main() async {
  final config = ServerConfig.fromEnvironment(Platform.environment);
  final mailConfig = MailConfig.fromEnvironment(Platform.environment);
  final resendConfig = ResendConfig.fromEnvironment(Platform.environment);

  if (!config.registrationEnabled) {
    stdout.writeln('[luma] NOTE: registration is CLOSED '
        '(LUMA_ALLOW_REGISTRATION=false). Existing accounts still work; no '
        'new accounts can be created. Remove that setting to reopen.');
  }
  if (config.requireEmailVerification && !resendConfig.enabled) {
    stdout.writeln('[luma] NOTE: email verification is required but no '
        'LUMA_RESEND_API_KEY is set; verification codes will be logged to '
        'stderr instead of emailed. Set LUMA_RESEND_API_KEY to send real '
        'email, or set LUMA_REQUIRE_EMAIL_VERIFICATION=false.');
  }

  final store = await Store.open(config.dataDir);
  final cs2OfflineStore = await Cs2OfflineStore.open(config.dataDir);
  final cs2OfflineScheduler = Cs2OfflineScheduler(
    accounts: store,
    store: cs2OfflineStore,
  );
  final familyStore = await FamilyStore.open(config.dataDir);
  final chatStore = await ChatStore.open(config.dataDir);
  final aiUsage = await AiUsageStore.open(config.dataDir);
  final subwayStore = await SubwayStore.open(config.dataDir);
  final recipeStore = await RecipeStore.open(config.dataDir);
  final aiCatalog = await AiModelCatalogStore.open(
    config.dataDir,
    historicalCatalog: await _historicalModelCatalog(),
  );
  final documentJobsDir =
      (Platform.environment['LUMA_DOCUMENT_JOBS_DIR'] ?? '').trim();
  final aiBenchmarks = await AiBenchmarkStore.open(
    config.dataDir,
    seedDir: await _benchmarkSeedDir(),
    documents: documentJobsDir.isEmpty ? null : DocumentRunner(documentJobsDir),
  );
  try {
    final robots = await aiBenchmarks
        .restoreRobotFighters('${config.dataDir}/benchmark_runs');
    if (robots > 0) stdout.writeln('[luma] robot AIs restored: $robots');
  } on FileSystemException catch (e) {
    stderr.writeln('[luma] could not restore robot AIs: $e');
  }
  final api = Api(
      store,
      config,
      Mailer(mailConfig, resendConfig: resendConfig),
      familyStore,
      chatStore,
      aiUsage,
      subwayStore,
      recipeStore,
      aiCatalog,
      aiBenchmarks,
      cs2OfflineStore: cs2OfflineStore);

  api.startAiPriceWatch();
  api.freeModels.start();
  unawaited(api.googleModelList.ids());
  await api.startAssistantRoutines();
  api.teamDiscord.start();
  api.teamLibrary.start();
  await api.resumeBenchmarkBatches();
  api.startBenchmarkRepoSync();
  unawaited(api.findBenchmarkTokenUse().then((_) => api.logArenaUsage()));

  final server = await shelf_io.serve(
    api.handler,
    InternetAddress.anyIPv4,
    config.port,
  );
  // The reverse proxy (Caddy) terminates TLS; never expose this port directly.
  server.autoCompress = true;
  // dart:io stamps X-Frame-Options on every response by default. The API's
  // CORS middleware sets it itself on everything except the public benchmark
  // scenes, which the website frames under their own CSP frame-ancestors.
  server.defaultResponseHeaders.remove('x-frame-options', 'SAMEORIGIN');

  stdout.writeln('[luma] sync server listening on port ${server.port}');
  stdout.writeln(
      '[luma] data directory: ${Directory(config.dataDir).absolute.path}');
  stdout.writeln(
      '[luma] registration: ${config.allowRegistration ? 'open' : 'closed'}');
  stdout.writeln('[luma] plan quotas: core 5 MB · orbit 15 MB · nova 30 MB');
  stdout.writeln('[luma] accounts: ${store.usersById.length}');
  stdout.writeln('[luma] ai leaderboard: ${aiCatalog.modelCount} models'
      '${config.artificialAnalysisConfigured ? "" : " (no LUMA_AA_API_KEY: "
          "reasoning/speed/effort columns stay empty)"}');
  stdout.writeln(
      '[luma] ai benchmarks: ${(await aiBenchmarks.list()).length} scenes');
  stdout.writeln('[luma] benchmark requests: '
      '${config.benchmarkProxy == null ? "direct" : "through ${config.benchmarkProxy!.display}"}');
  stdout.writeln('[luma] admin deploy button: '
      '${config.repoPathConfigured ? "configured" : "disabled (no LUMA_REPO_PATH)"}');

  // Graceful shutdown so in-flight writes complete.
  ProcessSignal.sigint.watch().listen((_) async {
    stdout.writeln('[luma] shutting down...');
    cs2OfflineScheduler.dispose();
    api.stopAssistantRoutines();
    await server.close();
    await store.userTraffic.flush();
    exit(0);
  });
  if (!Platform.isWindows) {
    ProcessSignal.sigterm.watch().listen((_) async {
      cs2OfflineScheduler.dispose();
      api.stopAssistantRoutines();
      await server.close();
      await store.userTraffic.flush();
      exit(0);
    });
  }
}

/// Where the benchmark scenes checked into the repo live, so a fresh data
/// directory still serves every scene.
///
/// When running from source (`dart run bin/luma_server.dart` inside server/)
/// that is `benchmarks/` next to the checkout; in Docker the same files are
/// baked into the image at `/seed/benchmarks` (see the Dockerfile) because
/// the image contains no source checkout. A data-directory file always wins
/// over the seed (see [AiBenchmarkStore]), so operators override per file.
Future<String?> _benchmarkSeedDir() async {
  for (final candidate in ['benchmarks', '/seed/benchmarks']) {
    if (await Directory(candidate).exists()) return candidate;
  }
  return null;
}

Future<File?> _historicalModelCatalog() async {
  for (final path in [
    'ai_model_history.json',
    'server/ai_model_history.json',
    '/seed/ai_model_history.json',
  ]) {
    final file = File(path);
    if (await file.exists()) return file;
  }
  return null;
}
