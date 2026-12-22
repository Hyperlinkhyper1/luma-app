import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/data/minecraft_launcher_database.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/microsoft_auth_client.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/minecraft_session.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/minecraft_launcher_repository.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/ui/microsoft_sign_in.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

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

McAccount _account({
  Duration expiresIn = const Duration(days: -90),
  String type = 'microsoft',
}) => McAccount(
  id: 1,
  type: type,
  username: 'Steve',
  uuid: 'uuid-1',
  accessToken: 'old-access',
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
}
