import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'server_access.dart';

/// The one luma sync server. Fixed so no UI ever needs to ask for it.
const kDefaultSyncServerUrl = 'https://sync.luma-app.cc';
const _legacyDefaultSyncServerUrl = 'http://192.168.2.158:8080';

/// How the server approves a newly created account — mirrors `ApprovalMode`
/// in server/lib/api.dart, and comes back on the register response.
enum ServerApprovalMode {
  /// The operator approves each account by hand from the admin dashboard.
  /// Nothing is emailed, so there is nothing for the user to resend.
  manual,

  /// The user proves their address with a code emailed to them; the
  /// operator then approves the account like [manual].
  email,

  /// No approval step at all — registering signs you straight in.
  open;

  static ServerApprovalMode parse(String? raw) => switch (raw) {
    'email' => ServerApprovalMode.email,
    'open' => ServerApprovalMode.open,
    _ => ServerApprovalMode.manual,
  };
}

/// Metadata the server keeps for one synced collection.
class RemoteCollectionMeta {
  const RemoteCollectionMeta({
    required this.name,
    required this.version,
    required this.size,
    required this.payloadSavedAt,
    required this.updatedAt,
  });

  final String name;
  final int version;
  final int size;
  final DateTime payloadSavedAt;
  final DateTime updatedAt;

  factory RemoteCollectionMeta.fromJson(Map<String, dynamic> j) =>
      RemoteCollectionMeta(
        name: j['name'] as String,
        version: j['version'] as int,
        size: j['size'] as int,
        payloadSavedAt: DateTime.fromMillisecondsSinceEpoch(
          j['payloadSavedAtMs'] as int? ?? 0,
        ),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(
          j['updatedAtMs'] as int? ?? 0,
        ),
      );
}

/// The /account response: identity, storage usage and per-collection state.
class RemoteAccount {
  const RemoteAccount({
    required this.email,
    required this.usedBytes,
    required this.quotaBytes,
    required this.collections,
    this.planId,
    this.status = 'active',
    this.linkedProviders = const [],
    this.passwordResetRequired = false,
    this.deletionRequest,
    this.recoveryKeyBox,
    this.grantedPlugins = const [],
  });

  final String email;
  final int usedBytes;
  final int quotaBytes;
  final Map<String, RemoteCollectionMeta> collections;

  /// The account's approval state on the server: `active` once it has been
  /// approved (email verified, or approved from the admin dashboard),
  /// `pending` while it is still waiting. Servers older than this field omit
  /// it; they only ever hand a token to an approved account, so treating a
  /// missing value as `active` matches what the token already proves.
  final String status;

  /// Whether the server considers this account approved to use it.
  bool get approved => status == 'active';

  /// The plan tier the server has on file for this account — granted by an
  /// admin via the dashboard (see Api._adminSetPlan). Null when the server
  /// is older than the planId field and didn't include it.
  final String? planId;

  /// Provider ids ('google', 'github') that can sign in to this account
  /// besides the password. Empty until the first such sign-in links one.
  final List<String> linkedProviders;

  /// The operator reset this account's password from the admin dashboard.
  /// The old password no longer signs in anywhere, but *this* device keeps
  /// its session on purpose — it is the only thing that still holds the
  /// encryption key, so it is what re-seals the synced snapshots under the
  /// new password (see SyncService.completePasswordReset). Servers older
  /// than this field omit it, which reads as "no reset outstanding".
  final bool passwordResetRequired;

  /// The account's most recent account-data deletion request, or null if it
  /// has never filed one. Comes along with every /account fetch so a decision
  /// by the operator shows up on the sync the app was doing anyway.
  final DataDeletionRequest? deletionRequest;

  /// The account's recovery key sealed under its encryption key, or null
  /// when no recovery key is set up (see SyncService.createRecoveryKey).
  final Uint8List? recoveryKeyBox;

  bool get hasRecoveryKey => recoveryKeyBox != null;

  /// Plugins the admin granted this account from the dashboard. They can't
  /// be downloaded; the app shows them in the nav rail while they are listed
  /// here (see kGrantedOnlyPlugins). Servers older than this field omit it.
  final List<String> grantedPlugins;

  factory RemoteAccount.fromJson(Map<String, dynamic> j) {
    final collections = <String, RemoteCollectionMeta>{};
    for (final raw in (j['collections'] as List<dynamic>? ?? const [])) {
      final meta = RemoteCollectionMeta.fromJson(raw as Map<String, dynamic>);
      collections[meta.name] = meta;
    }
    return RemoteAccount(
      email: j['email'] as String? ?? '',
      usedBytes: j['usedBytes'] as int? ?? 0,
      quotaBytes: j['quotaBytes'] as int? ?? 0,
      planId: j['planId'] as String?,
      status: j['status'] as String? ?? 'active',
      linkedProviders: (j['linkedProviders'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toList(),
      passwordResetRequired: j['passwordResetRequired'] == true,
      deletionRequest: j['deletionRequest'] == null
          ? null
          : DataDeletionRequest.fromJson(
              j['deletionRequest'] as Map<String, dynamic>,
            ),
      recoveryKeyBox: switch (j['recoveryKeyBox']) {
        final String box => base64Decode(box),
        _ => null,
      },
      collections: collections,
      grantedPlugins: (j['grantedPlugins'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toList(),
    );
  }
}

/// The account's recovery envelope and key box, both sealed on this device
/// (see RecoveryKey), as a password change sends them.
class RecoveryPair {
  const RecoveryPair({required this.envelope, required this.keyBox});

  final Uint8List envelope;
  final Uint8List keyBox;

  Map<String, String> toJson() => {
    'recoveryEnvelope': base64Encode(envelope),
    'recoveryKeyBox': base64Encode(keyBox),
  };
}

/// A request to have every trace of this account deleted from the server,
/// waiting on (or already decided by) the operator in the admin dashboard's
/// Inbox. Filed by the user from Account → Sync & account; nothing is deleted
/// until the operator accepts it.
class DataDeletionRequest {
  const DataDeletionRequest({
    required this.id,
    required this.reason,
    required this.status,
    required this.createdAt,
    this.decidedAt,
    this.adminNote,
  });

  static const statusPending = 'pending';
  static const statusAccepted = 'accepted';
  static const statusDeclined = 'declined';

  final String id;

  /// Why the user asked, in their own words — echoed back so the app can
  /// show what is on the operator's desk.
  final String reason;

  /// [statusPending], [statusAccepted] or [statusDeclined].
  final String status;
  final DateTime createdAt;
  final DateTime? decidedAt;

  /// What the operator wrote when deciding, if anything. Worth showing on a
  /// decline — it is the only explanation the user gets.
  final String? adminNote;

  bool get isPending => status == statusPending;
  bool get isDeclined => status == statusDeclined;

  factory DataDeletionRequest.fromJson(Map<String, dynamic> j) =>
      DataDeletionRequest(
        id: j['id'] as String? ?? '',
        reason: j['reason'] as String? ?? '',
        status: j['status'] as String? ?? statusPending,
        createdAt: DateTime.fromMillisecondsSinceEpoch(
          j['createdAtMs'] as int? ?? 0,
        ),
        decidedAt: j['decidedAtMs'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(j['decidedAtMs'] as int),
        adminNote: j['adminNote'] as String?,
      );
}

/// A sign-in provider this server is configured for, as returned by
/// GET /auth/oauth/providers.
class OAuthProviderInfo {
  const OAuthProviderInfo({required this.id, required this.name});

  /// 'google' or 'github'.
  final String id;

  /// Display name for the button ("Continue with Google").
  final String name;

  factory OAuthProviderInfo.fromJson(Map<String, dynamic> j) =>
      OAuthProviderInfo(
        id: j['id'] as String,
        name: j['name'] as String? ?? j['id'] as String,
      );
}

/// Where a browser sign-in has got to.
class OAuthPollResult {
  const OAuthPollResult({
    required this.status,
    this.email,
    this.displayName,
    this.existingAccount = false,
    this.kdfSalt,
    this.kdfIterations,
    this.message,
  });

  /// `pending` while the user is still in their browser, `ready` once the
  /// provider has vouched for [email], `error` when it went wrong or the
  /// attempt timed out.
  final String status;

  bool get isPending => status == 'pending';
  bool get isReady => status == 'ready';
  bool get isError => status == 'error';

  /// The provider-verified address. Only set once [isReady].
  final String? email;
  final String? displayName;

  /// Whether that address already has an account here — which is what
  /// decides between asking for the existing passphrase and having the user
  /// choose a new one. True for an account originally made with an email and
  /// password too: matching addresses is exactly what links the two.
  final bool existingAccount;

  /// The existing account's KDF parameters, so the passphrase derives the
  /// same keys it would on a password sign-in. Null for a new account.
  final Uint8List? kdfSalt;
  final int? kdfIterations;

  /// Set when [isError]; already user-facing.
  final String? message;

  factory OAuthPollResult.fromJson(Map<String, dynamic> j) {
    final salt = j['kdfSalt'] as String?;
    return OAuthPollResult(
      status: j['status'] as String? ?? 'pending',
      email: j['email'] as String?,
      displayName: j['displayName'] as String?,
      existingAccount: j['existingAccount'] as bool? ?? false,
      kdfSalt: salt == null ? null : Uint8List.fromList(base64Decode(salt)),
      kdfIterations: j['kdfIterations'] as int?,
      message: j['message'] as String?,
    );
  }
}

/// One active cloud session, as returned by GET /auth/sessions.
class RemoteSession {
  const RemoteSession({
    required this.id,
    required this.deviceLabel,
    required this.createdAt,
    required this.expiresAt,
    required this.isCurrent,
  });

  final String id;
  final String? deviceLabel;
  final DateTime createdAt;
  final DateTime expiresAt;
  final bool isCurrent;

  factory RemoteSession.fromJson(Map<String, dynamic> j) => RemoteSession(
    id: j['id'] as String,
    deviceLabel: j['deviceLabel'] as String?,
    createdAt: DateTime.fromMillisecondsSinceEpoch(
      j['createdAtMs'] as int? ?? 0,
    ),
    expiresAt: DateTime.fromMillisecondsSinceEpoch(
      j['expiresAtMs'] as int? ?? 0,
    ),
    isCurrent: j['isCurrent'] as bool? ?? false,
  );
}

class RemoteBlob {
  const RemoteBlob({
    required this.bytes,
    required this.version,
    required this.payloadSavedAt,
  });

  final Uint8List bytes;
  final int version;
  final DateTime payloadSavedAt;
}

/// Raised for every non-successful server response, with the machine-readable
/// [code] the server includes (e.g. `version_conflict`, `quota_exceeded`).
class SyncApiException implements Exception {
  const SyncApiException(this.status, this.code, this.message, {this.extra});

  final int status;
  final String code;
  final String message;
  final Map<String, dynamic>? extra;

  bool get isConflict => code == 'version_conflict';
  bool get isUnauthorized => status == 401;
  bool get isNotFound => status == 404;

  /// The account exists and the token is valid, but the server has it
  /// waiting for approval — everything server-backed has to stop until it
  /// is approved.
  bool get isNotApproved => code == 'account_not_approved';

  /// The operator revoked this account's access from the admin dashboard.
  /// Unlike [isNotApproved] there is nothing the user can do about it; only
  /// the operator restoring it lifts the block. [message] carries whatever
  /// reason they left, so it is worth showing as-is.
  bool get isAccessRevoked => code == 'access_revoked';

  /// Either way the server is refusing this account outright, and the app
  /// must shut its own server-access gate rather than keep retrying.
  bool get isAccountBlocked => isNotApproved || isAccessRevoked;

  @override
  String toString() => message;
}

/// Thin typed HTTP client for the luma sync server.
///
/// Every request goes through a [GatedServerClient], so while this device
/// has no approved account the only calls that can leave it are the account
/// handshake ones ([ServerAccessGate.accountSetupPaths]) — everything else
/// throws [ServerAccessDeniedException] before a socket is opened.
class SyncApi {
  factory SyncApi(String baseUrl, {String? token, http.Client? client}) =>
      SyncApi._(normalizeBaseUrl(baseUrl), client ?? http.Client())
        ..token = token;

  SyncApi._(this.baseUrl, http.Client inner)
    : _client = GatedServerClient(
        inner: inner,
        allowBeforeApproval: ServerAccessGate.accountSetupPaths,
      ),
      _approvalClient = GatedServerClient(
        inner: inner,
        allowBeforeApproval: const {ServerAccessGate.approvalCheckPath},
      );

  final String baseUrl;
  String? token;
  final http.Client _client;

  /// Reaches only [ServerAccessGate.approvalCheckPath] while the gate is
  /// shut; see [approvalCheck].
  final http.Client _approvalClient;

  static const _jsonTimeout = Duration(seconds: 30);
  static const _blobTimeout = Duration(minutes: 5);

  /// Trims whitespace/trailing slashes so paths join predictably.
  static String normalizeBaseUrl(String raw) {
    var url = raw.trim();
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    return url;
  }

  /// Replaces the old built-in development address without changing URLs
  /// that users deliberately configured for self-hosted servers.
  static String? canonicalizeSavedServerUrl(String? raw) {
    if (raw == null) return null;
    return normalizeBaseUrl(raw) == _legacyDefaultSyncServerUrl
        ? kDefaultSyncServerUrl
        : raw;
  }

  /// Sync servers must use HTTPS; plain HTTP is only tolerated for
  /// localhost and private-LAN addresses (home server setups).
  static String? validateServerUrl(String raw) {
    final uri = Uri.tryParse(normalizeBaseUrl(raw));
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      return 'Enter the full server address, e.g. https://sync.example.com';
    }
    if (uri.scheme == 'https') return null;
    if (uri.scheme != 'http') return 'Only http(s) addresses are supported.';
    final host = uri.host;
    final isPrivate =
        host == 'localhost' ||
        host.endsWith('.local') ||
        RegExp(r'^127\.').hasMatch(host) ||
        RegExp(r'^10\.').hasMatch(host) ||
        RegExp(r'^192\.168\.').hasMatch(host) ||
        RegExp(r'^172\.(1[6-9]|2\d|3[01])\.').hasMatch(host);
    return isPrivate
        ? null
        : 'Plain http is only allowed for local/home-network servers. '
              'Use https:// for servers on the internet.';
  }

  Uri _uri(String path) => Uri.parse('$baseUrl/api/v1$path');

  Map<String, String> get _authHeaders => {
    if (token != null) 'Authorization': 'Bearer $token',
  };

  // ---- Auth ----------------------------------------------------------------

  Future<({Uint8List kdfSalt, int kdfIterations})> authParams(
    String email,
  ) async {
    final body = await _postJson('/auth/params', {'email': email});
    return (
      kdfSalt: Uint8List.fromList(base64Decode(body['kdfSalt'] as String)),
      kdfIterations: body['kdfIterations'] as int,
    );
  }

  /// Registers a new account. The server either signs the account in
  /// immediately (`token` set) or, when the account has to be approved
  /// first, comes back with no token and a human-readable [message] instead
  /// — in that case [pendingApproval] is true and the caller must not treat
  /// this as a successful sign-in.
  ///
  /// [approvalMode] says who does the approving: `manual` (the operator, from
  /// the admin dashboard — the default) or `email` (the user, by typing a
  /// 6-digit code). It decides whether offering to resend anything makes
  /// sense.
  Future<
    ({
      String? token,
      bool pendingApproval,
      String? message,
      ServerApprovalMode approvalMode,
    })
  >
  register({
    required String email,
    required Uint8List authKey,
    required Uint8List kdfSalt,
    required int kdfIterations,
    String? deviceLabel,
  }) async {
    final body = await _postJson('/auth/register', {
      'email': email,
      'authKey': base64Encode(authKey),
      'kdfSalt': base64Encode(kdfSalt),
      'kdfIterations': kdfIterations,
      if (deviceLabel != null) 'deviceLabel': deviceLabel,
    });
    final mode = ServerApprovalMode.parse(body['approval'] as String?);
    final token = body['token'] as String?;
    if (token == null) {
      return (
        token: null,
        pendingApproval: true,
        approvalMode: mode,
        message:
            body['message'] as String? ??
            'Your account has to be approved before you can sign in.',
      );
    }
    return (
      token: token,
      pendingApproval: false,
      approvalMode: mode,
      message: null,
    );
  }

  Future<String> login({
    required String email,
    required Uint8List authKey,
    String? deviceLabel,
  }) async {
    final body = await _postJson('/auth/login', {
      'email': email,
      'authKey': base64Encode(authKey),
      if (deviceLabel != null) 'deviceLabel': deviceLabel,
    });
    return body['token'] as String;
  }

  // ---- Sign in with Google / GitHub ---------------------------------------

  /// Which providers this server has credentials for. An older server has no
  /// such endpoint and a self-hosted one may have configured none, so the
  /// empty list is the normal answer, not an error — callers hide the
  /// buttons and carry on with email and password.
  Future<List<OAuthProviderInfo>> oauthProviders() async {
    final response = await _client
        .get(_uri('/auth/oauth/providers'))
        .timeout(_jsonTimeout);
    if (response.statusCode == 404) return const [];
    final body = _decodeOrThrow(response);
    return (body['providers'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(OAuthProviderInfo.fromJson)
        .toList();
  }

  /// Opens a browser sign-in. Returns the provider URL to send the user to
  /// and the private ticket every later step is keyed by.
  Future<({String ticket, String authUrl})> oauthStart(
    String providerId,
  ) async {
    final body = await _postJson('/auth/oauth/start', {'provider': providerId});
    return (
      ticket: body['ticket'] as String,
      authUrl: body['authUrl'] as String,
    );
  }

  /// Asks whether the browser half has finished. Keeps returning
  /// [OAuthPollResult.pending] until the user comes back from the provider.
  Future<OAuthPollResult> oauthPoll(String ticket) async {
    final body = await _postJson('/auth/oauth/poll', {'ticket': ticket});
    return OAuthPollResult.fromJson(body);
  }

  /// Finishes a browser sign-in with the key derived from the passphrase.
  ///
  /// [kdfSalt] and [kdfIterations] are only read when the account is new —
  /// they become its KDF parameters. For an account that already exists the
  /// server checks [authKey] against what it has on file, so a wrong
  /// passphrase fails here exactly as it would on a password sign-in.
  Future<
    ({String? token, bool pendingApproval, String? message, String? email})
  >
  oauthComplete({
    required String ticket,
    required Uint8List authKey,
    required Uint8List kdfSalt,
    required int kdfIterations,
    String? deviceLabel,
  }) async {
    final body = await _postJson('/auth/oauth/complete', {
      'ticket': ticket,
      'authKey': base64Encode(authKey),
      'kdfSalt': base64Encode(kdfSalt),
      'kdfIterations': kdfIterations,
      if (deviceLabel != null) 'deviceLabel': deviceLabel,
    });
    final token = body['token'] as String?;
    return (
      token: token,
      pendingApproval: token == null,
      email: body['email'] as String?,
      message: body['message'] as String?,
    );
  }

  /// Asks the server to send the approval (verification) mail again for an
  /// account that is still waiting. The response is deliberately generic —
  /// it never reveals whether the address has an account — so the returned
  /// message is safe to show as-is.
  Future<String> resendVerification(String email) async {
    final body = await _postJson('/auth/resend-verification', {'email': email});
    return body['message'] as String? ??
        'If that email has an account waiting for approval, we just sent a '
            'new code.';
  }

  /// Like [resendVerification], but also reports whether the server sent a
  /// code (email approval) rather than deferring to its operator.
  Future<({String message, bool emailed})> requestVerificationCode(
    String email,
  ) async {
    final body = await _postJson('/auth/resend-verification', {'email': email});
    return (
      message:
          body['message'] as String? ??
          'If that email has an unverified account, we just sent a new code.',
      emailed: body['status'] == 'pending_verification',
    );
  }

  /// Submits the 6-digit code emailed to [email] for the pending account
  /// [register] created. Throws [SyncApiException] if the code is wrong,
  /// expired, or the account has made too many bad attempts. Never signs
  /// anything in. `awaitingApproval` is true when the server keeps the
  /// now-verified account waiting for its operator (an older server
  /// activates it on the code alone and reports false).
  Future<({bool awaitingApproval, String? message})> verifyEmailCode({
    required String email,
    required String code,
  }) async {
    final body = await _postJson('/auth/verify-code', {
      'email': email,
      'code': code,
    });
    return (
      awaitingApproval: body['status'] == 'awaiting_approval',
      message: body['message'] as String?,
    );
  }

  /// Asks the server to email a 6-digit password-reset code to [email]. The
  /// reply is deliberately generic, so the returned message is safe to show
  /// whether or not the address has an account.
  Future<String> requestPasswordResetCode(String email) async {
    final body = await _postJson('/auth/forgot-password', {'email': email});
    return body['message'] as String? ??
        'If that email has a luma account, we just sent it a reset code.';
  }

  /// The account's recovery envelope, for a reset code from
  /// [requestPasswordResetCode] — the encryption key sealed under the
  /// recovery key. Does not spend the code. Null when the account has no
  /// recovery key set up.
  Future<Uint8List?> recoveryEnvelope({
    required String email,
    required String code,
  }) async {
    try {
      final body = await _postJson('/auth/recovery-envelope', {
        'email': email,
        'code': code,
      });
      return base64Decode(body['recoveryEnvelope'] as String);
    } on SyncApiException catch (e) {
      if (e.code == 'no_recovery_key') return null;
      rethrow;
    }
  }

  /// Sets a new password using the code from [requestPasswordResetCode] and
  /// revokes every session; the caller signs in afterwards. With [keepData]
  /// the synced snapshots stay, for a caller that holds the old encryption
  /// key (from the recovery envelope) and re-seals them. Without it the
  /// server wipes them, since nobody could read them under the new password.
  Future<void> resetPasswordWithCode({
    required String email,
    required String code,
    required Uint8List newAuthKey,
    required Uint8List newKdfSalt,
    required int newKdfIterations,
    bool keepData = false,
  }) async {
    await _postJson('/auth/reset-with-code', {
      'email': email,
      'code': code,
      'newAuthKey': base64Encode(newAuthKey),
      'newKdfSalt': base64Encode(newKdfSalt),
      'newKdfIterations': newKdfIterations,
      if (keepData) 'keepData': true,
    });
  }

  /// Stores (or, with both null, removes) the account's recovery envelope
  /// and key box. Both are sealed on this device; the server cannot open
  /// either.
  Future<void> setRecovery({Uint8List? envelope, Uint8List? keyBox}) async {
    await _postJson('/account/recovery', {
      'recoveryEnvelope': envelope == null ? null : base64Encode(envelope),
      'recoveryKeyBox': keyBox == null ? null : base64Encode(keyBox),
    });
  }

  Future<void> logout() async {
    await _postJson('/auth/logout', const {});
  }

  /// Lists every active session on this account (across all signed-in
  /// devices), newest first.
  Future<List<RemoteSession>> listSessions() async {
    final response = await _client
        .get(_uri('/auth/sessions'), headers: _authHeaders)
        .timeout(_jsonTimeout);
    final body = _decodeOrThrow(response);
    return (body['sessions'] as List<dynamic>? ?? const [])
        .map((j) => RemoteSession.fromJson(j as Map<String, dynamic>))
        .toList();
  }

  /// Revokes another device's session by [id] (from [RemoteSession.id]).
  /// The server rejects revoking the caller's own current session.
  Future<void> revokeSession(String id) async {
    await _postJson('/auth/sessions/$id/revoke', const {});
  }

  Future<void> changePassword({
    required Uint8List currentAuthKey,
    required Uint8List newAuthKey,
    required Uint8List newKdfSalt,
    required int newKdfIterations,
    RecoveryPair? recovery,
  }) async {
    await _postJson('/auth/change', {
      'currentAuthKey': base64Encode(currentAuthKey),
      'newAuthKey': base64Encode(newAuthKey),
      'newKdfSalt': base64Encode(newKdfSalt),
      'newKdfIterations': newKdfIterations,
      ...?recovery?.toJson(),
    });
  }

  /// Finishes an admin-forced password reset. No current password is sent —
  /// this session token is the proof of identity, and the server only accepts
  /// the call while a reset is actually outstanding.
  Future<void> resetPassword({
    required Uint8List newAuthKey,
    required Uint8List newKdfSalt,
    required int newKdfIterations,
    RecoveryPair? recovery,
  }) async {
    await _postJson('/auth/reset', {
      'newAuthKey': base64Encode(newAuthKey),
      'newKdfSalt': base64Encode(newKdfSalt),
      'newKdfIterations': newKdfIterations,
      ...?recovery?.toJson(),
    });
  }

  Future<void> deleteAccount({required Uint8List authKey}) async {
    await _postJson('/account/delete', {'authKey': base64Encode(authKey)});
  }

  // ---- Account-data deletion requests --------------------------------------
  //
  // Reading the current request is part of [account] — see
  // RemoteAccount.deletionRequest. These two are the writes.

  /// Files a request for the operator to delete everything this account has
  /// on the server. Deletes nothing by itself — it lands in the admin
  /// dashboard's Inbox for a decision.
  Future<DataDeletionRequest> requestDeletion(String reason) async {
    final body = await _postJson('/account/deletion-request', {
      'reason': reason,
    });
    return DataDeletionRequest.fromJson(
      body['request'] as Map<String, dynamic>,
    );
  }

  /// Withdraws a still-undecided request.
  Future<void> cancelDeletionRequest() async {
    await _postJson('/account/deletion-request/cancel', const {});
  }

  // ---- AI ------------------------------------------------------------------

  /// Whether the operator has configured a shared Mistral ("Luma") API key
  /// (LUMA_MISTRAL_API_KEY) — status only. The key itself never reaches this
  /// client; chat requests instead go through POST /api/v1/ai/mistral/chat
  /// (see [MistralProxyClient]), which uses the key server-side.
  Future<bool> mistralKeyConfigured() async {
    final response = await _client
        .get(
          Uri.parse('$baseUrl/api/v1/ai/mistral-key-configured'),
          headers: _authHeaders,
        )
        .timeout(_jsonTimeout);
    final body = _decodeOrThrow(response);
    return body['configured'] == true;
  }

  /// Which shared AI keys the operator configured plus this account's usage
  /// — usage arrives only as percentages / message counts (the server keeps
  /// the raw token budgets to itself). See Api._aiStatus server-side.
  Future<List<Map<String, dynamic>>?> backendAiUsageCalls({
    bool onlyIfChanged = false,
  }) async {
    final known = onlyIfChanged ? _usageCallsEtag : null;
    final response = await _client
        .get(
          _uri('/ai/usage-calls'),
          headers: {..._authHeaders, 'If-None-Match': ?known},
        )
        .timeout(const Duration(seconds: 20));
    if (response.statusCode == 304) return null;
    final body = _decodeOrThrow(response);
    _usageCallsEtag = response.headers['etag'];
    return (body['calls'] as List).cast<Map<String, dynamic>>();
  }

  String? _usageCallsEtag;

  Future<Map<String, dynamic>> aiStatus() async {
    final response = await _client
        .get(Uri.parse('$baseUrl/api/v1/ai/status'), headers: _authHeaders)
        .timeout(_jsonTimeout);
    return _decodeOrThrow(response);
  }

  // ---- Lumina ----------------------------------------------------------------

  /// The account's Lumina and what it owns. Reading it also adds what the
  /// plan gives for a new month.
  Future<Map<String, dynamic>> luminaWallet() async {
    final response = await _client
        .get(_uri('/lumina'), headers: _authHeaders)
        .timeout(_jsonTimeout);
    return _decodeOrThrow(response);
  }

  Future<Map<String, dynamic>> buyWithLumina(String item, int price) =>
      _postJson('/lumina/buy', {'item': item, 'price': price});

  Future<Map<String, dynamic>> buyBundleWithLumina(String bundle, int price) =>
      _postJson('/lumina/buy-bundle', {'bundle': bundle, 'price': price});

  /// A pass for the Luma Client in Minecraft, for seeing each other's outfits.
  Future<Map<String, dynamic>> minecraftCosmeticsPass() =>
      _postJson('/minecraft/cosmetics/pass', const {});

  // ---- Account & blobs -------------------------------------------------------

  Future<RemoteAccount> account() async {
    final response = await _client
        .get(_uri('/account'), headers: _authHeaders)
        .timeout(_jsonTimeout);
    return RemoteAccount.fromJson(_decodeOrThrow(response));
  }

  /// [account] for a device that holds a token but has its gate shut because
  /// the server once said the account was waiting for approval. A still
  /// pending account gets a [SyncApiException] with `account_not_approved`.
  Future<RemoteAccount> approvalCheck() async {
    final response = await _approvalClient
        .get(_uri('/account'), headers: _authHeaders)
        .timeout(_jsonTimeout);
    return RemoteAccount.fromJson(_decodeOrThrow(response));
  }

  /// Gets the server-maintained CS2 market snapshot used by Orbit/Nova
  /// offline saving. Unlike ordinary encrypted collections, the server must
  /// read the market hash names to perform the scheduled Steam checks.
  ///
  /// Asked for after every sync tick, so it revalidates with the last ETag
  /// and returns null when the snapshot hasn't changed since this client
  /// last received it.
  Future<Map<String, dynamic>?> cs2OfflineSnapshot() async {
    final known = _cs2OfflineEtag;
    final response = await _client
        .get(
          _uri('/steam/cs2/offline'),
          headers: {..._authHeaders, 'If-None-Match': ?known},
        )
        .timeout(_jsonTimeout);
    if (response.statusCode == 304) return null;
    final body = _decodeOrThrow(response);
    _cs2OfflineEtag = response.headers['etag'];
    return body;
  }

  String? _cs2OfflineEtag;

  Future<Map<String, dynamic>> putCs2OfflineSnapshot(
    Map<String, dynamic> snapshot,
  ) async {
    final response = await _client
        .put(
          _uri('/steam/cs2/offline'),
          headers: {..._authHeaders, 'Content-Type': 'application/json'},
          body: jsonEncode(snapshot),
        )
        .timeout(_blobTimeout);
    return _decodeOrThrow(response);
  }

  /// Returns null when the server has no snapshot for this collection.
  Future<RemoteBlob?> getBlob(String collection) async {
    final response = await _client
        .get(_uri('/sync/$collection'), headers: _authHeaders)
        .timeout(_blobTimeout);
    if (response.statusCode == 404) return null;
    if (response.statusCode != 200) {
      throw _errorFrom(response);
    }
    return RemoteBlob(
      bytes: response.bodyBytes,
      version: int.tryParse(response.headers['x-version'] ?? '') ?? 0,
      payloadSavedAt: DateTime.fromMillisecondsSinceEpoch(
        int.tryParse(response.headers['x-payload-saved-at'] ?? '') ?? 0,
      ),
    );
  }

  /// Uploads a snapshot. [baseVersion] is the version this upload was based
  /// on (0 = none); the server rejects the write with `version_conflict` if
  /// someone else uploaded in between.
  Future<int> putBlob(
    String collection,
    Uint8List bytes, {
    required int baseVersion,
    required DateTime payloadSavedAt,
  }) async {
    final response = await _client
        .put(
          _uri('/sync/$collection'),
          headers: {
            ..._authHeaders,
            'Content-Type': 'application/octet-stream',
            'X-Base-Version': '$baseVersion',
            'X-Payload-Saved-At': '${payloadSavedAt.millisecondsSinceEpoch}',
          },
          body: bytes,
        )
        .timeout(_blobTimeout);
    final body = _decodeOrThrow(response);
    return body['version'] as int;
  }

  Future<void> deleteBlob(String collection) async {
    final response = await _client
        .delete(_uri('/sync/$collection'), headers: _authHeaders)
        .timeout(_jsonTimeout);
    _decodeOrThrow(response);
  }

  // ---- Internals -------------------------------------------------------------

  Future<Map<String, dynamic>> _postJson(
    String path,
    Map<String, dynamic> body,
  ) async {
    final response = await _client
        .post(
          _uri(path),
          headers: {..._authHeaders, 'Content-Type': 'application/json'},
          body: jsonEncode(body),
        )
        .timeout(_jsonTimeout);
    return _decodeOrThrow(response);
  }

  Map<String, dynamic> _decodeOrThrow(http.Response response) {
    Map<String, dynamic>? decoded;
    try {
      final raw = jsonDecode(utf8.decode(response.bodyBytes));
      if (raw is Map<String, dynamic>) decoded = raw;
    } catch (_) {}

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return decoded ?? const {};
    }
    throw _errorFrom(response, decoded: decoded);
  }

  SyncApiException _errorFrom(
    http.Response response, {
    Map<String, dynamic>? decoded,
  }) {
    decoded ??= () {
      try {
        final raw = jsonDecode(utf8.decode(response.bodyBytes));
        return raw is Map<String, dynamic> ? raw : null;
      } catch (_) {
        return null;
      }
    }();
    return SyncApiException(
      response.statusCode,
      decoded?['error'] as String? ?? 'http_${response.statusCode}',
      decoded?['message'] as String? ??
          (_isUnreachableOrigin(response.statusCode)
              ? 'Couldn\'t reach the luma server (${response.statusCode}). '
                    'It may be restarting — try again in a minute.'
              : 'Server error (${response.statusCode}).'),
      extra: decoded,
    );
  }

  /// Statuses the proxy in front of the server (Caddy, Cloudflare) answers
  /// with when the luma server itself never saw the request. The server
  /// never sends these, so they always mean "down or unreachable", not a
  /// problem with what was asked.
  static bool _isUnreachableOrigin(int status) =>
      status == 502 ||
      status == 503 ||
      status == 504 ||
      (status >= 520 && status <= 530);

  void close() => _client.close();
}
