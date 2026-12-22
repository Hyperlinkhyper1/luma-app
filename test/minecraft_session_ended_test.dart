import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/data/minecraft_launcher_database.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/microsoft_auth_client.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/minecraft_session.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_repository.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_scope.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/microsoft_sign_in.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/skins_page.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _RefusingAuth extends MicrosoftAuthClient {
  _RefusingAuth(this.failure, {this.isConfigured = true}) : super('client');
  final Object failure;
  @override
  final bool isConfigured;

  @override
  Future<MicrosoftAuthResult> signInWithRefreshToken(String refreshToken) =>
      Future.error(failure);
}

/// None of these paths may read or save anything.
class _UntouchedRepository implements MinecraftLauncherRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      fail('unexpected ${invocation.memberName}');
}

class _OneAccount implements MinecraftLauncherRepository {
  _OneAccount(this.accounts);
  final Stream<McAccount?> accounts;

  @override
  Stream<McAccount?> watchActiveAccount() => accounts;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      fail('unexpected ${invocation.memberName}');
}

class _SupportPaths extends PathProviderPlatform {
  _SupportPaths(this.path);
  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}

McAccount _account({
  String accessToken = 'old-access',
  Duration expiresIn = const Duration(days: -90),
  String type = 'microsoft',
}) => McAccount(
  id: 1,
  type: type,
  username: 'Steve',
  uuid: 'uuid-1',
  accessToken: accessToken,
  refreshToken: 'old-refresh',
  accessTokenExpiresAt: DateTime.now().add(expiresIn),
  isActive: true,
  createdAt: DateTime(2026),
);

Widget _app(void Function(BuildContext) context) => MaterialApp(
  theme: LumaTheme.dark,
  localizationsDelegates: L.localizationsDelegates,
  supportedLocales: L.supportedLocales,
  home: Scaffold(
    body: Builder(
      builder: (c) {
        context(c);
        return const SizedBox();
      },
    ),
  ),
);

void main() {
  final refused = MicrosoftAuthException('invalid_grant');

  test('a sign-in has only ended once Microsoft refused it', () {
    expect(MinecraftSession.hasEnded(_account(), refused), isTrue);
    expect(
      MinecraftSession.hasEnded(_account(), const SocketException('offline')),
      isFalse,
    );
    expect(
      MinecraftSession.hasEnded(
        _account(expiresIn: const Duration(minutes: 5)),
        refused,
      ),
      isFalse,
    );
  });

  testWidgets('a refused sign-in asks before the game starts', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(_app((c) => context = c));
    for (final (button, plays) in [('Play anyway', true), ('Cancel', false)]) {
      final account = _account();
      McAccount? answer;
      var answered = false;
      unawaited(
        accountToPlayWith(
          context,
          repository: _UntouchedRepository(),
          account: account,
          client: _RefusingAuth(refused),
        ).then((a) {
          answer = a;
          answered = true;
        }),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sign in to Microsoft again'), findsOneWidget);
      expect(find.textContaining('Essential'), findsOneWidget);
      expect(find.text('Sign in with Microsoft'), findsOneWidget);
      expect(answered, isFalse);
      await tester.tap(find.text(button));
      await tester.pumpAndSettle();
      expect(answered, isTrue);
      expect(answer, plays ? same(account) : isNull);
      expect(find.byType(AlertDialog), findsNothing);
    }
  });

  testWidgets('without an answer from Microsoft the game still starts', (
    tester,
  ) async {
    late BuildContext context;
    await tester.pumpWidget(_app((c) => context = c));
    for (final client in [
      _RefusingAuth(const SocketException('offline')),
      _RefusingAuth(refused, isConfigured: false),
    ]) {
      final account = _account();
      McAccount? answer;
      unawaited(
        accountToPlayWith(
          context,
          repository: _UntouchedRepository(),
          account: account,
          client: client,
        ).then((a) => answer = a),
      );
      await tester.pumpAndSettle();
      expect(answer, same(account));
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(SnackBar), findsOneWidget);
      ScaffoldMessenger.of(context).clearSnackBars();
      await tester.pumpAndSettle();
    }
  });

  test('a sign-in from another app registration asks for a new one', () async {
    Future<Object?> refusal(int status, Map<String, String> body) =>
        http.runWithClient(
          () => MicrosoftAuthClient('client')
              .signInWithRefreshToken('old-refresh')
              .then<Object?>((_) => null, onError: (Object e) => e),
          () => MockClient(
            (_) async => http.Response(jsonEncode(body), status),
          ),
        );

    final other = await refusal(400, {
      'error': 'invalid_grant',
      'error_description':
          "AADSTS70000: The provided value for the input parameter "
          "'refresh_token' or 'assertion' is not valid. The token was issued "
          'for a different client id Trace ID: x',
    });
    expect(other, isA<MicrosoftAuthException>());
    expect((other as MicrosoftAuthException).signInAgain, isTrue);
    expect(other.message, isNot(contains('AADSTS')));

    final busy = await refusal(503, {
      'error': 'temporarily_unavailable',
      'error_description': 'Try again later',
    });
    expect((busy as MicrosoftAuthException).signInAgain, isFalse);
    expect(busy.message, 'Try again later');
  });

  testWidgets('the wardrobe offers a new sign-in and loads after it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final temp = Directory.systemTemp.createTempSync('luma_wardrobe');
    addTearDown(() => temp.deleteSync(recursive: true));
    final paths = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _SupportPaths(temp.path);
    addTearDown(() => PathProviderPlatform.instance = paths);

    var status = 401;
    final accounts = StreamController<McAccount?>();
    addTearDown(accounts.close);
    Future<void> settle() async {
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          MaterialApp(
            theme: LumaTheme.dark,
            localizationsDelegates: L.localizationsDelegates,
            supportedLocales: L.supportedLocales,
            home: MinecraftLauncherScope(
              repository: _OneAccount(accounts.stream),
              child: const Scaffold(body: SkinsPage()),
            ),
          ),
        );
        const day = Duration(days: 1);
        accounts.add(_account(expiresIn: day));
        await settle();
        expect(find.text('Sign in with Microsoft'), findsOneWidget);
        expect(find.text('Retry'), findsNothing);

        status = 500;
        accounts.add(_account(expiresIn: day, accessToken: 'new-access'));
        await settle();
        expect(find.text('Sign in with Microsoft'), findsNothing);
        expect(find.text('Retry'), findsOneWidget);

        status = 200;
        await tester.tap(find.text('Retry'));
        await settle();
        expect(find.text('Retry'), findsNothing);
        expect(find.text('No cape'), findsOneWidget);
      },
      () => MockClient(
        (request) async => http.Response(
          status == 200 && request.url.path == '/minecraft/profile'
              ? '{"skins":[],"capes":[{"id":"c","alias":"Migrator",'
                    '"state":"INACTIVE",'
                    '"url":"https://textures.minecraft.net/texture/c"}]}'
              : '{}',
          status == 200 && request.url.path != '/minecraft/profile'
              ? 404
              : status,
        ),
      ),
    );
    await tester.pumpWidget(const SizedBox());
  });
}
