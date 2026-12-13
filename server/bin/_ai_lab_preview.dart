import 'dart:io';
import 'package:luma_sync_server/ai_benchmark_store.dart';
import 'package:luma_sync_server/ai_model_catalog.dart';
import 'package:luma_sync_server/ai_usage_store.dart';
import 'package:luma_sync_server/api.dart';
import 'package:luma_sync_server/chat_store.dart';
import 'package:luma_sync_server/family_store.dart';
import 'package:luma_sync_server/mail.dart';
import 'package:luma_sync_server/recipe_store.dart';
import 'package:luma_sync_server/store.dart';
import 'package:luma_sync_server/subway_store.dart';
import 'package:shelf/shelf_io.dart' as io;

Future<void> main() async {
  final d = Platform.environment['LAB_DATA']!;
  await Directory(d).create(recursive: true);
  final api = Api(
      await Store.open(d),
      ServerConfig(
          port: 8140, dataDir: d, allowRegistration: true, maxBlobBytes: 1 << 20,
          tokenTtl: const Duration(days: 30), corsOrigin: '*', trustProxy: false,
          verificationTtl: const Duration(hours: 24), maxVerificationEmailsPerHour: 50,
          approvalMode: ApprovalMode.open, adminKey: 'local-preview-key',
          mistralApiKey: null, googleApiKey: null, itadApiKey: null, groceriesUrl: '',
          groceriesAdminKey: null, artificialAnalysisKey: null, repoPath: null,
          wikiDir: null, publicUrl: 'http://127.0.0.1:8140', oauthProviders: const {}),
      Mailer(MailConfig.fromEnvironment(const {})),
      await FamilyStore.open(d), await ChatStore.open(d), await AiUsageStore.open(d),
      await SubwayStore.open(d), await RecipeStore.open(d),
      await AiModelCatalogStore.open(d), await AiBenchmarkStore.open(d));
  await io.serve(api.handler, '127.0.0.1', 8140);
  print('lab preview on 8140');
}
