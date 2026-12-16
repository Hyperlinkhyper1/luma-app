import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'mail_transport.dart';

/// What Microsoft shows the user to type on its sign-in page.
class MicrosoftDeviceCode {
  const MicrosoftDeviceCode({
    required this.deviceCode,
    required this.userCode,
    required this.verificationUri,
    required this.expiresIn,
    required this.interval,
  });

  final String deviceCode;
  final String userCode;
  final String verificationUri;
  final Duration expiresIn;
  final Duration interval;
}

class MicrosoftMailTokens {
  const MicrosoftMailTokens({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
    this.username,
  });

  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;

  /// The signed-in mailbox, from the ID token, when Microsoft sends one.
  final String? username;
}

/// The user closed or declined the Microsoft sign-in, or let the code run out.
class MicrosoftSignInCancelled implements Exception {
  const MicrosoftSignInCancelled();
}

/// Microsoft sign-in for Outlook.com and Microsoft 365 mail.
///
/// Microsoft no longer accepts passwords from mail apps, so luma signs in the
/// way Thunderbird does: the user approves luma on Microsoft's own page (the
/// device-code flow, which works the same on Windows, Linux and Android),
/// and luma gets a token that only opens IMAP and SMTP. luma never sees the
/// Microsoft password. The refresh token is the "password" the repository
/// stores: only on this device, and checked with Microsoft on every start.
class MicrosoftMailAuth {
  MicrosoftMailAuth({
    String? clientId,
    http.Client? client,
    this.scopes = mailScopes,
  }) : _client = client,
       clientId = (clientId ?? defaultClientId).trim();

  /// luma's own "luma Mail" Entra app registration: any work/school tenant
  /// plus personal Microsoft accounts, public client flows allowed. A client
  /// ID is public, not a secret — it only names luma on Microsoft's consent
  /// screen. A build can point at another registration with
  /// `--dart-define=MAIL_MICROSOFT_CLIENT_ID=...`.
  static const lumaMailClientId = '1b8aa315-4c53-4e75-8ae4-d84c5330b779';

  static const _clientIdOverride = String.fromEnvironment(
    'MAIL_MICROSOFT_CLIENT_ID',
  );

  /// The override when a build sets one. CI always passes the define, so an
  /// unset Actions variable arrives as an empty string and must not win.
  static String get defaultClientId => _clientIdOverride.trim().isEmpty
      ? lumaMailClientId
      : _clientIdOverride.trim();

  static const _authority =
      'https://login.microsoftonline.com/common/oauth2/v2.0';
  static const mailScopes =
      'https://outlook.office.com/IMAP.AccessAsUser.All '
      'https://outlook.office.com/SMTP.Send offline_access';
  String get _signInScopes => '$scopes openid profile email';

  /// What Microsoft is asked to allow: mail, unless another part of luma
  /// signs in for something else.
  final String scopes;

  final String clientId;
  final http.Client? _client;

  bool get isConfigured => clientId.isNotEmpty;

  Future<Map<String, Object?>> _post(
    String path,
    Map<String, String> body,
  ) async {
    final client = _client ?? http.Client();
    try {
      final res = await client
          .post(Uri.parse('$_authority/$path'), body: body)
          .timeout(const Duration(seconds: 30));
      final decoded = jsonDecode(res.body);
      return decoded is Map<String, Object?> ? decoded : const {};
    } on SocketException catch (e) {
      throw MailConnectionException(e.message);
    } on TimeoutException catch (e) {
      throw MailConnectionException('$e');
    } on http.ClientException catch (e) {
      throw MailConnectionException(e.message);
    } on FormatException catch (e) {
      throw MailServerException(e.message);
    } finally {
      if (_client == null) client.close();
    }
  }

  Future<MicrosoftDeviceCode> requestDeviceCode() async {
    if (!isConfigured) throw const MailServerException('not configured');
    final json = await _post('devicecode', {
      'client_id': clientId,
      'scope': _signInScopes,
    });
    final code = json['device_code'];
    if (code is! String) {
      throw MailServerException(
        '${json['error_description'] ?? json['error']}',
      );
    }
    return MicrosoftDeviceCode(
      deviceCode: code,
      userCode: '${json['user_code']}',
      verificationUri:
          '${json['verification_uri'] ?? 'https://microsoft.com/devicelogin'}',
      expiresIn: Duration(
        seconds: (json['expires_in'] as num?)?.toInt() ?? 900,
      ),
      interval: Duration(seconds: (json['interval'] as num?)?.toInt() ?? 5),
    );
  }

  /// Waits for the user to approve luma in the browser. [isCancelled] lets
  /// the dialog stop the wait.
  Future<MicrosoftMailTokens> waitForApproval(
    MicrosoftDeviceCode device, {
    bool Function()? isCancelled,
    Future<void> Function(Duration)? delay,
  }) async {
    final wait = delay ?? Future<void>.delayed;
    final deadline = DateTime.now().add(device.expiresIn);
    var interval = device.interval;
    while (DateTime.now().isBefore(deadline)) {
      await wait(interval);
      if (isCancelled?.call() ?? false) throw const MicrosoftSignInCancelled();
      final json = await _post('token', {
        'client_id': clientId,
        'grant_type': 'urn:ietf:params:oauth:grant-type:device_code',
        'device_code': device.deviceCode,
      });
      switch (json['error']) {
        case null:
          return _tokens(json, null);
        case 'authorization_pending':
          continue;
        case 'slow_down':
          interval += const Duration(seconds: 5);
          continue;
        case 'authorization_declined' ||
            'expired_token' ||
            'bad_verification_code':
          throw const MicrosoftSignInCancelled();
        default:
          throw MailServerException(
            '${json['error_description'] ?? json['error']}',
          );
      }
    }
    throw const MicrosoftSignInCancelled();
  }

  /// Trades a refresh token for a fresh access token. A refused token (the
  /// user revoked luma, changed their password, or it expired) is a
  /// [MailAuthException], which locks the account like a wrong password.
  Future<MicrosoftMailTokens> refresh(String refreshToken) async {
    if (!isConfigured) throw const MailAuthException('not configured');
    final json = await _post('token', {
      'client_id': clientId,
      'grant_type': 'refresh_token',
      'refresh_token': refreshToken,
      'scope': scopes,
    });
    final error = json['error'];
    if (error == 'invalid_grant' ||
        error == 'interaction_required' ||
        error == 'invalid_client') {
      throw MailAuthException('${json['error_description'] ?? error}');
    }
    if (error != null) {
      throw MailServerException('${json['error_description'] ?? error}');
    }
    return _tokens(json, refreshToken);
  }

  static MicrosoftMailTokens _tokens(
    Map<String, Object?> json,
    String? previous,
  ) {
    final access = json['access_token'];
    if (access is! String) throw const MailServerException('no access token');
    final refresh = json['refresh_token'] as String? ?? previous;
    if (refresh == null) throw const MailServerException('no refresh token');
    final seconds = (json['expires_in'] as num?)?.toInt() ?? 3600;
    return MicrosoftMailTokens(
      accessToken: access,
      refreshToken: refresh,
      expiresAt: DateTime.now().add(Duration(seconds: seconds - 120)),
      username: usernameFromIdToken(json['id_token']),
    );
  }

  /// Reads the mailbox name out of an ID token's payload. The token arrived
  /// over TLS straight from Microsoft's token endpoint, and the name is only
  /// used as the IMAP username — the server checks it against the token.
  static String? usernameFromIdToken(Object? idToken) {
    if (idToken is! String) return null;
    final parts = idToken.split('.');
    if (parts.length < 2) return null;
    try {
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      if (payload is! Map) return null;
      final name = payload['email'] ?? payload['preferred_username'];
      return name is String && name.contains('@') ? name : null;
    } catch (_) {
      return null;
    }
  }
}
