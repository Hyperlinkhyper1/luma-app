import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:luma/features/plugins/installed/mail/mail_transport.dart';
import 'package:luma/features/plugins/installed/mail/microsoft_mail_auth.dart';

String _idToken(Map<String, Object?> claims) {
  String part(Object json) =>
      base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  return '${part({'alg': 'none'})}.${part(claims)}.sig';
}

void main() {
  late List<http.Request> requests;

  MicrosoftMailAuth auth(List<Map<String, Object?>> replies) {
    requests = [];
    var i = 0;
    return MicrosoftMailAuth(
      clientId: 'client-123',
      client: MockClient((request) async {
        requests.add(request);
        final reply = replies[i < replies.length ? i++ : replies.length - 1];
        return http.Response(jsonEncode(reply), 200);
      }),
    );
  }

  Future<void> noWait(Duration _) async {}

  test('no client ID means not configured', () {
    expect(MicrosoftMailAuth(clientId: '').isConfigured, isFalse);
  });

  test("builds use luma Mail's own registration by default", () {
    final auth = MicrosoftMailAuth();
    expect(auth.isConfigured, isTrue);
    expect(auth.clientId, MicrosoftMailAuth.lumaMailClientId);
  });

  test('the device code asks for mail scopes and offline access', () async {
    final a = auth([
      {
        'device_code': 'dev',
        'user_code': 'ABCD-1234',
        'verification_uri': 'https://www.microsoft.com/link',
        'expires_in': 900,
        'interval': 5,
      },
    ]);
    final code = await a.requestDeviceCode();
    expect(code.userCode, 'ABCD-1234');
    expect(
      requests.single.url.path,
      endsWith('/common/oauth2/v2.0/devicecode'),
    );
    final scope = requests.single.bodyFields['scope']!;
    expect(scope, contains('https://outlook.office.com/IMAP.AccessAsUser.All'));
    expect(scope, contains('https://outlook.office.com/SMTP.Send'));
    expect(scope, contains('offline_access'));
    expect(requests.single.bodyFields['client_id'], 'client-123');
  });

  test('waits through pending and slow_down, then returns tokens', () async {
    final a = auth([
      {'error': 'authorization_pending'},
      {'error': 'slow_down'},
      {
        'access_token': 'at',
        'refresh_token': 'rt',
        'expires_in': 3600,
        'id_token': _idToken({'preferred_username': 'Me@Outlook.com'}),
      },
    ]);
    final waits = <Duration>[];
    final tokens = await a.waitForApproval(
      const MicrosoftDeviceCode(
        deviceCode: 'dev',
        userCode: 'X',
        verificationUri: 'https://microsoft.com/devicelogin',
        expiresIn: Duration(minutes: 15),
        interval: Duration(seconds: 5),
      ),
      delay: (d) async => waits.add(d),
    );
    expect(tokens.accessToken, 'at');
    expect(tokens.refreshToken, 'rt');
    expect(tokens.username, 'Me@Outlook.com');
    expect(waits.last, const Duration(seconds: 10));
    expect(
      requests.last.bodyFields['grant_type'],
      'urn:ietf:params:oauth:grant-type:device_code',
    );
  });

  test('a declined sign-in is a cancellation, not an error', () async {
    final a = auth([
      {'error': 'authorization_declined'},
    ]);
    await expectLater(
      a.waitForApproval(
        const MicrosoftDeviceCode(
          deviceCode: 'dev',
          userCode: 'X',
          verificationUri: '',
          expiresIn: Duration(minutes: 1),
          interval: Duration(seconds: 1),
        ),
        delay: noWait,
      ),
      throwsA(isA<MicrosoftSignInCancelled>()),
    );
  });

  test('cancelling stops the wait before the next poll', () async {
    final a = auth([
      {'error': 'authorization_pending'},
    ]);
    await expectLater(
      a.waitForApproval(
        const MicrosoftDeviceCode(
          deviceCode: 'dev',
          userCode: 'X',
          verificationUri: '',
          expiresIn: Duration(minutes: 1),
          interval: Duration(seconds: 1),
        ),
        isCancelled: () => true,
        delay: noWait,
      ),
      throwsA(isA<MicrosoftSignInCancelled>()),
    );
    expect(requests, isEmpty);
  });

  test('refresh keeps a rotated refresh token', () async {
    final a = auth([
      {'access_token': 'at2', 'refresh_token': 'rt2', 'expires_in': 3600},
    ]);
    final tokens = await a.refresh('rt1');
    expect(tokens.refreshToken, 'rt2');
    expect(requests.single.bodyFields['refresh_token'], 'rt1');
    expect(requests.single.bodyFields['grant_type'], 'refresh_token');
  });

  test('refresh without a new refresh token keeps the old one', () async {
    final a = auth([
      {'access_token': 'at2', 'expires_in': 3600},
    ]);
    expect((await a.refresh('rt1')).refreshToken, 'rt1');
  });

  test('a revoked refresh token is an auth failure, which locks', () async {
    final a = auth([
      {'error': 'invalid_grant', 'error_description': 'AADSTS70000'},
    ]);
    await expectLater(a.refresh('rt1'), throwsA(isA<MailAuthException>()));
  });

  test('ID tokens without an address give no username', () {
    expect(MicrosoftMailAuth.usernameFromIdToken('not.a.jwt'), isNull);
    expect(
      MicrosoftMailAuth.usernameFromIdToken(_idToken({'name': 'Me'})),
      isNull,
    );
    expect(
      MicrosoftMailAuth.usernameFromIdToken(
        _idToken({'email': 'a@b.com', 'preferred_username': 'x@y.com'}),
      ),
      'a@b.com',
    );
  });
}
