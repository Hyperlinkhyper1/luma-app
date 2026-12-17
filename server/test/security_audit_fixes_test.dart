import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as c;
import 'package:luma_sync_server/admin_totp.dart';
import 'package:luma_sync_server/ai_benchmark_store.dart';
import 'package:luma_sync_server/ai_model_catalog.dart';
import 'package:luma_sync_server/ai_usage_store.dart';
import 'package:luma_sync_server/api.dart';
import 'package:luma_sync_server/chat_store.dart';
import 'package:luma_sync_server/family_store.dart';
import 'package:luma_sync_server/mail.dart';
import 'package:luma_sync_server/recipe_store.dart';
import 'package:luma_sync_server/secret_box.dart';
import 'package:luma_sync_server/store.dart';
import 'package:luma_sync_server/subway_store.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

void main() {
  late Directory dir;
  late Directory wikiDir;
  late Store store;
  late AiBenchmarkStore benchmarks;
  late Handler handler;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('luma_sec_audit_srv_');
    wikiDir = Directory('${dir.path}/wiki');
    await Directory('${wikiDir.path}/source/src/content')
        .create(recursive: true);
    await Directory('${wikiDir.path}/source/public').create(recursive: true);
    await File('${wikiDir.path}/source/public/icon.svg')
        .writeAsString('<svg xmlns="http://www.w3.org/2000/svg"></svg>');
    await File('${wikiDir.path}/source/public/img.png')
        .writeAsBytes([137, 80, 78, 71]);

    final benchDir = Directory('${dir.path}/ai_benchmarks');
    await benchDir.create(recursive: true);
    await File('${benchDir.path}/pagoda_test.html').writeAsString(
      '<!doctype html><html><body><script>console.log(1)</script></body></html>',
    );
    await File('${benchDir.path}/manifest.json').writeAsString(jsonEncode({
      'scenes': [
        {
          'id': 'pagoda_test',
          'kind': 'pagoda',
          'model': 'Test Model',
          'description': 'Test',
        },
      ],
    }));

    store = await Store.open(dir.path);
    benchmarks = await AiBenchmarkStore.open(dir.path);
    final config = ServerConfig(
      port: 0,
      dataDir: dir.path,
      allowRegistration: true,
      maxBlobBytes: 1024 * 1024,
      tokenTtl: const Duration(days: 30),
      corsOrigin: '*',
      trustProxy: false,
      verificationTtl: const Duration(hours: 24),
      maxVerificationEmailsPerHour: 50,
      approvalMode: ApprovalMode.open,
      adminKey: 'test-admin-key',
      mistralApiKey: null,
      googleApiKey: null,
      itadApiKey: null,
      groceriesUrl: '',
      groceriesAdminKey: null,
      artificialAnalysisKey: null,
      repoPath: null,
      wikiDir: wikiDir.path,
      publicUrl: 'https://sync.example.com',
      oauthProviders: const {},
    );
    handler = Api(
      store,
      config,
      Mailer(MailConfig.fromEnvironment(const {})),
      await FamilyStore.open(dir.path),
      await ChatStore.open(dir.path),
      await AiUsageStore.open(dir.path),
      await SubwayStore.open(dir.path),
      await RecipeStore.open(dir.path),
      await AiModelCatalogStore.open(dir.path),
      benchmarks,
    ).handler;
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  Future<Response> send(
    String method,
    String path, {
    Object? json,
    String? token,
    bool admin = false,
  }) =>
      Future.value(handler(Request(
        method,
        Uri.parse('http://localhost$path'),
        headers: {
          if (json != null) 'Content-Type': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
          if (admin) 'x-admin-key': 'test-admin-key',
          'Origin': 'https://evil.example',
        },
        body: json != null ? jsonEncode(json) : null,
      )));

  Future<String> register(String email) async {
    final res = await send('POST', '/api/v1/auth/register', json: {
      'email': email,
      'authKey': base64Encode(c.sha256.convert(utf8.encode('key:$email')).bytes),
      'kdfSalt': base64Encode(List.filled(16, 7)),
      'kdfIterations': 210000,
    });
    expect(res.statusCode, 201);
    return (jsonDecode(await res.readAsString()) as Map<String, dynamic>)['token']
        as String;
  }

  test('admin routes omit wildcard Access-Control-Allow-Origin', () async {
    final page = await send('GET', '/admin', admin: true);
    expect(page.statusCode, 200);
    expect(page.headers['access-control-allow-origin'], isNull);

    final storage = await send('GET', '/admin/storage', admin: true);
    expect(storage.statusCode, 200);
    expect(storage.headers['access-control-allow-origin'], isNull);

    final health = await send('GET', '/health');
    expect(health.statusCode, 200);
    expect(health.headers['access-control-allow-origin'], '*');
  });

  test('static file serving enforces nosniff, sandbox CSP, and SVG attachment',
      () async {
    final svg = await send(
      'GET',
      '/admin/website/preview/public/icon.svg',
      admin: true,
    );
    expect(svg.statusCode, 200);
    expect(svg.headers['x-content-type-options'], 'nosniff');
    expect(svg.headers['content-security-policy'], contains('sandbox'));
    expect(svg.headers['content-disposition'], 'attachment');

    final png = await send(
      'GET',
      '/admin/website/preview/public/img.png',
      admin: true,
    );
    expect(png.statusCode, 200);
    expect(png.headers['x-content-type-options'], 'nosniff');
    expect(png.headers['content-security-policy'], contains('sandbox'));
    expect(png.headers['content-disposition'], isNull);
  });

  test('AI benchmark scenes are served with a sandbox Content-Security-Policy',
      () async {
    final token = await register('bench@example.com');
    final res = await send(
      'GET',
      '/api/v1/ai-benchmarks/scene/pagoda_test',
      token: token,
    );
    expect(res.statusCode, 200);
    final csp = res.headers['content-security-policy'] ?? '';
    expect(csp, contains('sandbox'));
    expect(csp, isNot(contains('allow-same-origin')));
  });

  test('admin fish dashboard validates palette hex colors before SVG insertion',
      () async {
    final res = await send('GET', '/admin', admin: true);
    expect(res.statusCode, 200);
    final html = await res.readAsString();
    expect(
      html,
      contains('function hex(v, fallback)'),
    );
  });

  test('ServerSecretBox seals secrets with purpose binding and AdminTotp encrypts at rest',
      () {
    final sealed = ServerSecretBox.seal(
      'top-secret-token',
      masterKey: 'env-master-key-1234',
      purpose: 'team_discord_token',
    );
    expect(ServerSecretBox.isSealed(sealed), isTrue);
    expect(sealed, isNot(contains('top-secret-token')));
    expect(
      ServerSecretBox.open(
        sealed,
        masterKey: 'env-master-key-1234',
        purpose: 'team_discord_token',
      ),
      'top-secret-token',
    );
    expect(
      ServerSecretBox.open(
        sealed,
        masterKey: 'wrong-key',
        purpose: 'team_discord_token',
      ),
      isNull,
    );
    expect(
      ServerSecretBox.open(
        sealed,
        masterKey: 'env-master-key-1234',
        purpose: 'admin_totp',
      ),
      isNull,
    );

    final totpDir = Directory('${dir.path}/totp_enc')..createSync();
    final totp = AdminTotp(totpDir.path, storageKey: 'env-master-key-1234');
    final candidate = AdminTotp.newSecret();
    final nowMs = DateTime.utc(2026, 12, 17, 12, 0).millisecondsSinceEpoch;
    final code = totpCode(candidate, totpStep(nowMs));
    expect(totp.completeEnrollment(candidate, code, nowMs: nowMs), isTrue);

    final rawDisk = File('${totpDir.path}/admin_totp.json').readAsStringSync();
    expect(rawDisk, contains('enc:v1:'));
    expect(rawDisk, isNot(contains(base32Encode(candidate))));

    final reloaded = AdminTotp(totpDir.path, storageKey: 'env-master-key-1234');
    expect(reloaded.enrolled, isTrue);
    expect(reloaded.verifyHeader(code, nowMs: nowMs), isTrue);

    final wrongKey = AdminTotp(totpDir.path, storageKey: 'different-key');
    expect(wrongKey.enrolled, isFalse);
  });

  test('auth sessions expose opaque IDs instead of raw tokenHash', () async {
    final token1 = await register('sessions@example.com');
    final tokenHash1 = c.sha256.convert(utf8.encode(token1)).toString();

    final loginRes = await send('POST', '/api/v1/auth/login', json: {
      'email': 'sessions@example.com',
      'authKey': base64Encode(
          c.sha256.convert(utf8.encode('key:sessions@example.com')).bytes),
    });
    expect(loginRes.statusCode, 200);
    final token2 = (jsonDecode(await loginRes.readAsString())
        as Map<String, dynamic>)['token'] as String;
    final tokenHash2 = c.sha256.convert(utf8.encode(token2)).toString();

    final listRes = await send('GET', '/api/v1/auth/sessions', token: token1);
    expect(listRes.statusCode, 200);
    final sessions = (jsonDecode(await listRes.readAsString())
        as Map<String, dynamic>)['sessions'] as List;
    expect(sessions, hasLength(2));
    for (final raw in sessions) {
      final s = raw as Map<String, dynamic>;
      final id = s['id'] as String;
      expect(id, isNot(tokenHash1));
      expect(id, isNot(tokenHash2));
      expect(id, hasLength(32));
    }

    final rawHashRevoke = await send(
      'POST',
      '/api/v1/auth/sessions/$tokenHash2/revoke',
      token: token1,
    );
    expect(rawHashRevoke.statusCode, 404);

    final otherId = (sessions.firstWhere(
      (s) => (s as Map<String, dynamic>)['isCurrent'] == false,
    ) as Map<String, dynamic>)['id'] as String;
    final okRevoke = await send(
      'POST',
      '/api/v1/auth/sessions/$otherId/revoke',
      token: token1,
    );
    expect(okRevoke.statusCode, 200);
  });
}
