import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart' show sha256, Hmac;
import 'package:flutter/foundation.dart';

import '../profiles/luma_profiles.dart';
import '../account/plan.dart';
import '../features/plugins/installed/minecraft_launcher/logic/wardrobe/cosmetics_pass.dart';
import '../l10n/current_l.dart';
import '../lumina/lumina_repository.dart';
import '../security/secure_secret_store.dart';
import 'recovery_key.dart';
import 'server_access.dart';
import 'sync_api.dart';
import 'sync_collections.dart';
import 'sync_crypto.dart';
import 'sync_state.dart';

enum SyncStatus { idle, syncing, error }

/// Thrown by [SyncService.enableCollection] when the current plan's limit
/// on the number of synced collections is already reached.
class SyncLimitExceededException implements Exception {
  const SyncLimitExceededException(this.limit);
  final int limit;

  @override
  String toString() => currentL.syncServiceSyncLimitExceeded(limit);
}

/// Thrown by [SyncService.enableCollection] when the collection itself is
/// restricted to a higher plan than this device is on, regardless of how many
/// other collections are enabled.
class SyncPlanRequiredException implements Exception {
  const SyncPlanRequiredException(this.requiredPlanId, this.label);

  final String requiredPlanId;
  final String label;

  @override
  String toString() =>
      currentL.syncServicePlanRequired(label, planById(requiredPlanId).name);
}

/// Orchestrates account state and synchronization.
///
/// Flow per enabled collection: snapshot the local data, compare against the
/// last synced state, then push, pull, or â€” when both sides changed â€” let the
/// newest edit win. Snapshots are end-to-end encrypted before upload; the
/// server only ever sees ciphertext.
class SyncService extends ChangeNotifier
    implements LuminaAccount, CosmeticsAccount {
  SyncService({
    required this.collections,
    this.syncCollectionLimit,
    this.currentPlanId,
    this.onServerPlan,
    this.onSyncCompleted,
    this.profiles,
  });

  final List<SyncCollection> collections;

  /// Keeps the local data of accounts apart. Null in tests without profiles.
  final LumaProfiles? profiles;

  /// Returns the current plan's cap on how many collections (besides the
  /// automatic preferences and home layouts) may be enabled at once, or null for
  /// unlimited. Read fresh on every check so plan changes apply immediately.
  final int? Function()? syncCollectionLimit;

  /// The plan tier this device is on right now, for collections that are
  /// restricted to a tier (see [SyncCollection.minPlanId]). Read fresh on
  /// every check — same contract as [syncCollectionLimit] — so a downgrade
  /// takes effect immediately rather than at the next restart.
  final String? Function()? currentPlanId;

  /// Invoked with the plan tier the server reports for this account on every
  /// /account fetch, so an admin-granted subscription is applied locally
  /// (see SettingsController.setAdminPlan). Null/empty means the server has
  /// no grant on file (or is older than the planId field).
  final void Function(String? planId)? onServerPlan;

  /// Lets server-backed feature caches pull their own snapshots after a
  /// successful account sync, without making them part of encrypted generic
  /// collections the server cannot inspect.
  final Future<void> Function()? onSyncCompleted;

  SyncStateStore? _state;
  SyncApi? _api;
  RemoteAccount? _account;

  SyncStatus _status = SyncStatus.idle;
  String? _lastError;
  bool _requiresReauth = false;
  bool _importing = false;
  // One serialized chain for ALL mutations of synced collections, whether the
  // trigger is a cloud sync or a peer-to-peer import. `_syncTail` swallows
  // errors so one failed run can't poison the chain; each caller awaits its
  // own `run` future to observe its own outcome.
  Future<void> _syncTail = Future.value();

  Timer? _debounce;
  Timer? _periodic;
  final List<StreamSubscription<void>> _subscriptions = [];

  static const _debounceDelay = Duration(seconds: 8);
  // Without this, a device that hasn't edited anything itself only picks up
  // another device's changes on its next restart or a 15-minute wait â€” this
  // pulls much sooner so two signed-in devices converge close to live.
  static const _periodicInterval = Duration(seconds: 10);

  /// How many changes each collection has reported since the app started.
  final _changesSeen = <String, int>{};

  /// Collections the last full comparison left equal to the server's copy,
  /// with the number of changes seen before it and when it was made.
  final _settled = <String, ({int changes, Duration at})>{};
  final _uptime = Stopwatch()..start();

  /// A quiet collection is still compared in full this often, in case a
  /// change went by without being reported.
  static const _fullCheckInterval = Duration(minutes: 10);

  /// Tag bound into the ciphertext of every sealed snapshot, identifying the
  /// collection. P2P receivers reuse [applyPeerSnapshot] which checks this.
  static const _peerHandshakeTag = 'luma-p2p-handshake-v1';

  /// Tags for the LOCAL (serverless) account: the salt is derived from the
  /// email alone (not random) so any device that types the same email
  /// reproduces the same salt with no server to hand one out. Only the
  /// password's secrecy matters for security here â€” the email just keeps
  /// two different people's derivations from colliding.
  static const _localAccountSaltTag = 'luma-local-account-salt-v1';
  static const _localVerifierTag = 'luma-local-account-verify-v1';

  /// A deterministic, account-scoped token a peer presents to prove it is on
  /// the same account â€” derived (HMAC) from the encryption key. Revealing it
  /// gains nothing: blobs still need the real key, and the cloud server uses
  /// a separately derived auth key.
  String? peerHandshakeToken() {
    final key = _state?.encryptionKey;
    if (key == null) return null;
    final mac = Hmac(sha256, key).convert(utf8.encode(_peerHandshakeTag)).bytes;
    return _hexEncode(mac);
  }

  // ---- Public state ----------------------------------------------------------

  @override
  bool get ready => _state != null;
  bool get signedIn => _state?.signedIn ?? false;

  /// True when this device still belongs to a cloud account but its session
  /// has ended (expired, or dropped by the server), so nothing server-backed
  /// works until the user signs in again. Read from the saved state too, so
  /// it still holds after a restart.
  bool get requiresReauth => _requiresReauth || _sessionEnded;

  /// The encryption key outlives the session. Without a token it looks like a
  /// local-only identity, but only those have a [SyncStateStore.localVerifier].
  bool get _sessionEnded {
    final s = _state;
    return s != null &&
        s.token == null &&
        s.encryptionKey != null &&
        s.localVerifier == null;
  }
  @override
  String? get email => _state?.email;
  @override
  String? get serverUrl => _state?.serverUrl;

  /// Whether the server has approved this account (email verified, or
  /// approved by the operator). Signing in already proves it â€” the server
  /// refuses to issue a token otherwise â€” but it is tracked explicitly so
  /// the gate below has one unambiguous source of truth.
  bool get accountApproved => _state?.accountApproved ?? false;

  /// **The gate every server-backed feature must check.** True only when
  /// this device is signed in to an approved account; until then the app
  /// makes no requests to the server at all (see [ServerAccessGate]).
  @override
  bool get serverReady => _state?.serverReady ?? false;

  /// The address of an account created on this device that is still waiting
  /// for approval, or null. Display-only â€” it grants no access.
  String? get pendingApprovalEmail => _state?.pendingApprovalEmail;

  /// How that account gets approved. [ServerApprovalMode.manual] (the
  /// default) means the server's operator approves it from the admin
  /// dashboard â€” there is no email to wait for and nothing to resend.
  ServerApprovalMode get pendingApprovalMode =>
      ServerApprovalMode.parse(_state?.pendingApprovalMode);

  /// True once the pending account has proved its address: it is officially
  /// created and only the server operator's approval is left. Still no
  /// access: the gate stays shut until a sign-in succeeds.
  bool get pendingEmailVerified =>
      pendingApprovalEmail != null && (_state?.pendingEmailVerified ?? false);

  /// True while the pending account still has to enter its emailed code.
  bool get awaitingEmailCode =>
      pendingApprovalEmail != null &&
      pendingApprovalMode == ServerApprovalMode.email &&
      !pendingEmailVerified;

  /// True when an account exists on this device but the server has put it
  /// back to "waiting for approval", so the UI can explain why everything
  /// server-backed stopped working.
  bool get awaitingApproval =>
      pendingApprovalEmail != null || (signedIn && !accountApproved);

  /// True once the user has closed the automatic first-run account setup
  /// prompt without completing it. See [dismissAccountSetupPrompt] and
  /// `maybePromptAccountSetup` in main.dart.
  bool get accountSetupPromptDismissed =>
      _state?.accountSetupPromptDismissed ?? false;

  /// Records that the first-run account setup prompt was closed without
  /// creating or signing into an account, so it does not automatically pop
  /// up again on future launches. Opening it manually (e.g. from Settings)
  /// is unaffected.
  Future<void> dismissAccountSetupPrompt() async {
    final s = _state;
    if (s == null || s.accountSetupPromptDismissed) return;
    s.accountSetupPromptDismissed = true;
    await s.save();
  }

  /// Persists the current sync state (toggles, credentials, bookkeeping) to
  /// disk. Called automatically on toggle changes and on [dispose], but also
  /// exposed so the app can flush state on lifecycle events.
  Future<void> saveState() async => await _state?.save();

  /// The current bearer token, if signed in. Used by features (e.g. Families)
  /// that talk to their own, non-encrypted server endpoints rather than the
  /// zero-knowledge sync/blob ones â€” see [FamilyApi] in lib/family/family_api.dart.
  String? get authToken => _state?.token;
  SyncStatus get status => _status;
  String? get lastError => _lastError;
  DateTime? get lastSyncAt => _state?.lastSyncAt;

  /// True once there's an encryption key at all â€” via a cloud account
  /// ([signedIn]) or a local-only, serverless identity ([isLocalOnly]). This
  /// is the actual gate for P2P: peers only need a shared key, not a server.
  bool get p2pReady => _state?.encryptionKey != null;

  /// True when [p2pReady] but the key did NOT come from a cloud account â€”
  /// i.e. set up purely for device-to-device sync via [setLocalAccount].
  bool get isLocalOnly => p2pReady && !signedIn && !_sessionEnded;

  /// Latest known storage usage / quota, refreshed on every sync.
  RemoteAccount? get account => _account;

  /// Plugins the admin granted this account, from the last account fetch.
  /// Empty while the device can't use the server.
  Set<String> get grantedPlugins =>
      serverReady ? {...?_account?.grantedPlugins} : const {};

  /// The operator reset this account's password from the admin dashboard and
  /// the user has not chosen a new one yet. While this is true the app puts
  /// a blocking "choose a new password" screen over everything (see
  /// PasswordResetPage) â€” and this device deliberately keeps working until
  /// then, because it holds the only copy of the encryption key that can
  /// re-seal the synced snapshots under the new password.
  bool get passwordResetRequired => _account?.passwordResetRequired ?? false;

  /// Whether the account has a recovery key, which lets a forgotten
  /// password be reset without erasing the synced data (see RecoveryKey).
  bool get hasRecoveryKey => _account?.hasRecoveryKey ?? false;

  /// The encryption key a recovery-key reset just got back, waiting for the
  /// sign-in that follows it to re-seal the server's snapshots under the new
  /// password. Kept only in memory; the key is also in the rotation history
  /// (see [_retainRotationKey]), so reads keep working if that never comes.
  _PendingReseal? _pendingReseal;

  bool isEnabled(String collectionId) =>
      _state?.collection(collectionId).enabled ?? false;

  /// Pushes the current account state into the app-wide [ServerAccessGate].
  /// Called after every change to sign-in/approval so a single check
  /// ([serverReady]) and the transport-level gate can never disagree.
  void _applyServerAccess() {
    ServerAccessGate.instance
      ..sessionEnded = requiresReauth
      ..setApproved(serverReady);
  }

  // ---- Lifecycle -------------------------------------------------------------

  /// Loads persisted state and starts background syncing when signed in.
  Future<void> init() async {
    _state = await SyncStateStore.load();
    final s = _state!;
    if (s.credentialsLost) _requiresReauth = true;
    if (SecureSecretStore.instance.lostKeys.contains('passwords.key')) {
      // The local vault was moved aside with its lost key and this one is
      // empty. Pull the server copy instead of pushing the empty vault over
      // it.
      s.collection('passwords')
        ..lastSyncedVersion = null
        ..lastSyncedHash = null;
      await s.save();
    }
    var lost = false;
    for (final collection in collections) {
      lost = await _forgetLostCopy(collection) || lost;
    }
    if (lost) await s.save();
    if (!s.localAccountMigrated) {
      // One-time migration: local-only (serverless) identities predate the
      // plan-based server sync limits, so any device still using one is
      // reset back to "no account" and prompted to create a real cloud
      // account instead. Cloud accounts and fresh installs are unaffected.
      if (s.localVerifier != null) {
        s
          ..email = null
          ..encryptionKey = null
          ..kdfSalt = null
          ..kdfIterations = null
          ..localVerifier = null;
      }
      s.localAccountMigrated = true;
      await s.save();
    }
    _applyServerAccess();
    if (s.signedIn) {
      // Also for a signed-in device whose gate is shut: its only allowed
      // call is [_recheckApproval], and the gated transport enforces that.
      _api = SyncApi(s.serverUrl!, token: s.token);
    }
    await _matchProfile(s);
    for (final collection in collections) {
      _subscriptions.add(
        collection.changes.listen((_) => _onLocalChange(collection.id)),
      );
    }
    _periodic = Timer.periodic(_periodicInterval, (_) {
      if (serverReady) {
        syncNow(silent: true);
      } else {
        unawaited(_recheckApproval());
      }
    });
    notifyListeners();
    if (serverReady) {
      // Kick off the initial sync right away (still off the critical path â€”
      // syncNow is async/non-blocking) so admin-granted plan info and other
      // account state reach the UI as soon as possible instead of showing
      // stale/default values for the first few seconds after launch.
      syncNow(silent: true);
    } else {
      unawaited(_recheckApproval());
    }
  }

  /// Makes sure the open profile belongs to the account in it, and isn't shown
  /// when its owner signed out but luma stopped before it could close it.
  Future<void> _matchProfile(SyncStateStore s) async {
    final profiles = this.profiles;
    if (profiles == null) return;
    try {
      if (s.email != null && s.serverUrl != null && !isLocalOnly) {
        await profiles.adopt(LumaProfiles.ownerKey(s.serverUrl!, s.email!));
      } else if (s.email == null) {
        await profiles.leave();
      }
      if (s.signedIn) await _resumeReseal();
    } catch (e) {
      debugPrint('Could not match the profile to its account: $e');
    }
  }

  static const _resealSecret = 'sync.pending-reseal';

  Future<void> _resumeReseal() async {
    final saved = await SecureSecretStore.instance.read(_resealSecret);
    if (saved == null) return;
    final json = jsonDecode(saved) as Map;
    await _finishRecoveryReset(
      _PendingReseal(
        serverUrl: _state!.serverUrl!,
        email: _state!.email!,
        oldKey: base64Decode(json['oldKey'] as String),
        recoveryKey: base64Decode(json['recoveryKey'] as String),
      ),
    );
    await SecureSecretStore.instance.delete(_resealSecret);
  }

  /// Every account has its own data on this device. When the open profile is
  /// someone else's, luma restarts in the one of the account that just signed
  /// in and this returns true: nothing of it may touch the data that is open.
  Future<bool> _openOwnProfile(
    SyncApi api, {
    required String email,
    required String token,
    required Uint8List encryptionKey,
    required Uint8List kdfSalt,
    required int kdfIterations,
  }) async {
    final profiles = this.profiles;
    if (profiles == null) return false;
    final key = LumaProfiles.ownerKey(api.baseUrl, email);
    if (await profiles.claim(key)) return false;
    final reseal = _pendingReseal;
    final rotation = _rotationName(api.baseUrl, email);
    final history = await SecureSecretStore.instance.read(rotation);
    final session = ProfileSession(
      serverUrl: api.baseUrl,
      email: email,
      token: token,
      encryptionKey: encryptionKey,
      kdfSalt: kdfSalt,
      kdfIterations: kdfIterations,
      secrets: {
        rotation: ?history,
        if (reseal != null &&
            reseal.serverUrl == api.baseUrl &&
            reseal.email == email)
          _resealSecret: jsonEncode({
            'oldKey': base64Encode(reseal.oldKey),
            'recoveryKey': base64Encode(reseal.recoveryKey),
          }),
      },
    );
    final s = _state!;
    s
      ..pendingApprovalEmail = null
      ..pendingApprovalMode = null
      ..pendingEmailVerified = false;
    await s.save();
    await profiles.switchTo(key, session);
    api.close();
    return true;
  }

  static String _rotationName(String? serverUrl, String? email) =>
      'sync.rotation.${sha256.convert(utf8.encode('$serverUrl|$email'))}';

  /// Drops the sync markers of a collection whose data here became
  /// unreadable, so its fresh start is replaced by the server's or a peer's
  /// copy instead of being pushed over it.
  Future<bool> _forgetLostCopy(SyncCollection collection) async {
    if (!await _copyLost(collection)) return false;
    _state!.collection(collection.id)
      ..lastSyncedVersion = null
      ..lastSyncedHash = null
      ..localChangedAt = null;
    return true;
  }

  /// Lost collections the server had no copy of either: the fresh start is
  /// the real one from then on.
  final _freshStarts = <String>{};

  Future<bool> _copyLost(SyncCollection collection) async =>
      !_freshStarts.contains(collection.id) && await collection.copyLost();

  static const _approvalRecheckInterval = Duration(minutes: 1);
  DateTime? _lastApprovalCheck;
  bool _approvalCheckRunning = false;

  /// True while this device holds a session token but has its gate shut
  /// because the server once said the account was waiting for approval.
  bool get waitingForReapproval =>
      signedIn && !accountApproved && !_requiresReauth;

  /// Asks the server whether an account it once put back to "waiting for
  /// approval" has been approved again, and reopens the gate if so. Sync
  /// itself can't notice: it never runs while the gate is shut, so without
  /// this the device stayed cut off until the user signed out and back in.
  Future<void> _recheckApproval({bool force = false}) async {
    final s = _state;
    final api = _api;
    if (s == null || api == null || !waitingForReapproval) return;
    if (_approvalCheckRunning) return;
    final last = _lastApprovalCheck;
    if (!force &&
        last != null &&
        DateTime.now().difference(last) < _approvalRecheckInterval) {
      return;
    }
    _approvalCheckRunning = true;
    _lastApprovalCheck = DateTime.now();
    try {
      final remote = await api.approvalCheck();
      if (!remote.approved || !identical(_state, s) || s.token == null) return;
      _account = remote;
      onServerPlan?.call(remote.planId);
      s.accountApproved = true;
      await s.save();
      _lastError = null;
      _applyServerAccess();
      notifyListeners();
      unawaited(syncNow(silent: true));
    } on SyncApiException catch (e) {
      if (e.isUnauthorized) {
        _requiresReauth = true;
        s.token = null;
        await s.save();
        _applyServerAccess();
        notifyListeners();
      } else if (e.isAccountBlocked) {
        _lastError = e.message;
        notifyListeners();
      }
    } catch (_) {
      // Offline or the server is down: try again on a later tick.
    } finally {
      _approvalCheckRunning = false;
    }
  }

  /// Checks right now whether this device's account was approved again.
  Future<void> recheckApproval() => _recheckApproval(force: true);

  @override
  void dispose() {
    _debounce?.cancel();
    _periodic?.cancel();
    for (final sub in _subscriptions) {
      sub.cancel();
    }
    _api?.close();
    _state?.save();
    super.dispose();
  }

  void _onLocalChange(String collectionId) {
    _changesSeen.update(collectionId, (n) => n + 1, ifAbsent: () => 1);
    if (_importing) return;
    final s = _state;
    if (s == null) return;
    final st = s.collection(collectionId);
    st.localChangedAt = DateTime.now();
    // Persist lazily along with the debounced sync.
    if (!serverReady || !st.enabled) return;
    _debounce?.cancel();
    _debounce = Timer(_debounceDelay, () => syncNow(silent: true));
  }

  // ---- Account management ------------------------------------------------------

  /// Whether a sign-in continues the session that ended on this device: same
  /// server, account and key. What was last synced is then still true, and
  /// forgetting it would let the server's copy replace everything the user
  /// changed since the session ended.
  bool _resumes(SyncApi api, String email, Uint8List encryptionKey) {
    final s = _state;
    return s != null &&
        _sessionEnded &&
        s.serverUrl == api.baseUrl &&
        s.email == email &&
        listEquals(s.encryptionKey, encryptionKey);
  }

  void _forgetSyncedVersions(SyncStateStore s) {
    for (final st in s.collections.values) {
      st.lastSyncedVersion = null;
      st.lastSyncedHash = null;
    }
  }

  /// Signs in to an existing account and starts syncing.
  Future<void> signIn({
    required String serverUrl,
    required String email,
    required String password,
  }) async {
    final s = _state ?? (_state = await SyncStateStore.load());
    final api = SyncApi(serverUrl);
    try {
      final normalizedEmail = email.trim().toLowerCase();
      final params = await api.authParams(normalizedEmail);
      SyncCrypto.validateServerKdfParams(
        kdfSalt: params.kdfSalt,
        iterations: params.kdfIterations,
      );
      final keys = await SyncCrypto.deriveKeys(
        password: password,
        kdfSalt: params.kdfSalt,
        iterations: params.kdfIterations,
      );
      final String token;
      try {
        token = await api.login(
          email: normalizedEmail,
          authKey: keys.authKey,
          deviceLabel: _deviceLabel(),
        );
      } on SyncApiException catch (e) {
        if (e.code == 'account_awaiting_approval') {
          await _markAwaitingApproval(api.baseUrl, normalizedEmail);
        }
        rethrow;
      }
      api.token = token;
      if (await _openOwnProfile(
        api,
        email: normalizedEmail,
        token: token,
        encryptionKey: keys.encryptionKey,
        kdfSalt: params.kdfSalt,
        kdfIterations: params.kdfIterations,
      )) {
        return;
      }

      final resumed = _resumes(api, normalizedEmail, keys.encryptionKey);
      _api?.close();
      _api = api;
      s
        ..serverUrl = api.baseUrl
        ..email = normalizedEmail
        ..token = token
        ..encryptionKey = keys.encryptionKey
        ..localVerifier = null
        ..kdfSalt = params.kdfSalt
        ..kdfIterations = params.kdfIterations
        // The server refuses to issue a token to an account that hasn't been
        // approved yet, so holding one is the proof â€” this is what opens the
        // server-access gate for the rest of the app.
        ..accountApproved = true
        ..pendingApprovalEmail = null
        ..pendingApprovalMode = null
        ..pendingEmailVerified = false;
      // Fresh account on this device: forget previous sync bookkeeping.
      if (!resumed) _forgetSyncedVersions(s);
      _requiresReauth = false;
      _lastError = null;
      await s.save();
      _applyServerAccess();
      notifyListeners();
      final reseal = _pendingReseal;
      if (reseal != null &&
          reseal.serverUrl == api.baseUrl &&
          reseal.email == normalizedEmail) {
        _pendingReseal = null;
        await _finishRecoveryReset(reseal);
      }
      unawaited(syncNow(silent: true));
    } catch (_) {
      if (api != _api) api.close();
      rethrow;
    }
  }

  /// Creates a new account on the server. Returns null when the account is
  /// signed in immediately; returns a human-readable message when the
  /// server requires email verification first (the account exists, but the
  /// caller is NOT signed in yet â€” the user must verify, then [signIn]).
  Future<String?> register({
    required String serverUrl,
    required String email,
    required String password,
  }) async {
    final s = _state ?? (_state = await SyncStateStore.load());
    final api = SyncApi(serverUrl);
    try {
      final normalizedEmail = email.trim().toLowerCase();
      // If this device already has a local-only (serverless) identity for
      // the SAME email, reuse its salt so the resulting key comes out
      // identical (given the same password) â€” devices already paired over
      // P2P aren't orphaned by this device also gaining a cloud account.
      final reuseLocalSalt =
          isLocalOnly && s.email == normalizedEmail && s.kdfSalt != null;
      final kdfSalt = reuseLocalSalt ? s.kdfSalt! : SyncCrypto.randomBytes(16);
      const iterations = SyncCrypto.defaultKdfIterations;
      final keys = await SyncCrypto.deriveKeys(
        password: password,
        kdfSalt: kdfSalt,
        iterations: iterations,
      );
      final result = await api.register(
        email: normalizedEmail,
        authKey: keys.authKey,
        kdfSalt: kdfSalt,
        kdfIterations: iterations,
        deviceLabel: _deviceLabel(),
      );
      if (result.pendingApproval) {
        api.close();
        // The account exists but is NOT approved: remember who we're waiting
        // for (and who does the approving) so the UI can explain it, and
        // leave the gate shut â€” no further request reaches the server until
        // the approval lands and the user signs in.
        // The server is remembered too: the code, the resend and the later
        // sign-in all have to go to the one the account was created on.
        s
          ..serverUrl = api.baseUrl
          ..pendingApprovalEmail = normalizedEmail
          ..pendingApprovalMode = result.approvalMode.name
          ..pendingEmailVerified = false;
        await s.save();
        notifyListeners();
        return result.message;
      }
      final token = result.token!;
      api.token = token;
      if (await _openOwnProfile(
        api,
        email: normalizedEmail,
        token: token,
        encryptionKey: keys.encryptionKey,
        kdfSalt: kdfSalt,
        kdfIterations: iterations,
      )) {
        return null;
      }

      _api?.close();
      _api = api;
      s
        ..serverUrl = api.baseUrl
        ..email = normalizedEmail
        ..token = token
        ..encryptionKey = keys.encryptionKey
        ..localVerifier = null
        ..kdfSalt = kdfSalt
        ..kdfIterations = iterations
        ..accountApproved = true
        ..pendingApprovalEmail = null
        ..pendingApprovalMode = null
        ..pendingEmailVerified = false;
      _forgetSyncedVersions(s);
      _requiresReauth = false;
      _lastError = null;
      await s.save();
      _applyServerAccess();
      notifyListeners();
      unawaited(syncNow(silent: true));
      return null;
    } catch (_) {
      if (api != _api) api.close();
      rethrow;
    }
  }

  // ---- Sign in with Google / GitHub -------------------------------------------

  /// Which providers [serverUrl] offers a button for. Never throws: a server
  /// that is old, unreachable, or simply has none configured all mean the
  /// same thing to the sign-in screen â€” show email and password only.
  Future<List<OAuthProviderInfo>> availableOAuthProviders(
    String serverUrl,
  ) async {
    if (SyncApi.validateServerUrl(serverUrl) != null) return const [];
    final api = SyncApi(serverUrl);
    try {
      return await api.oauthProviders();
    } catch (_) {
      return const [];
    } finally {
      api.close();
    }
  }

  /// Opens a browser sign-in and hands back the URL to launch. The caller
  /// then [waitForOAuthIdentity], collects the passphrase, and finishes with
  /// [completeOAuthSignIn] â€” nothing here touches this device's account
  /// state until that last step succeeds.
  Future<OAuthSignInHandle> startOAuthSignIn({
    required String serverUrl,
    required String providerId,
  }) async {
    final urlError = SyncApi.validateServerUrl(serverUrl);
    if (urlError != null) throw SyncApiException(0, 'bad_server_url', urlError);
    final api = SyncApi(serverUrl);
    try {
      final started = await api.oauthStart(providerId);
      final authUri = Uri.tryParse(started.authUrl);
      if (authUri == null ||
          authUri.scheme != 'https' ||
          authUri.host.isEmpty ||
          authUri.userInfo.isNotEmpty) {
        throw SyncApiException(
          0,
          'bad_oauth_url',
          'Server returned an invalid OAuth authorization URL.',
        );
      }
      return OAuthSignInHandle._(
        api: api,
        providerId: providerId,
        ticket: started.ticket,
        authUrl: started.authUrl,
      );
    } catch (_) {
      api.close();
      rethrow;
    }
  }

  /// Polls until the provider has vouched for an address, the attempt fails,
  /// or [timeout] runs out. The user is in their browser for all of it, so
  /// the poll is deliberately slow and cheap.
  Future<OAuthPollResult> waitForOAuthIdentity(
    OAuthSignInHandle handle, {
    Duration timeout = const Duration(minutes: 5),
    Duration interval = const Duration(seconds: 2),
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      if (handle._cancelled) {
        return OAuthPollResult(
          status: 'error',
          message: currentL.syncOAuthSignInCancelled,
        );
      }
      final result = await handle.api.oauthPoll(handle.ticket);
      if (!result.isPending) return result;
      await Future<void>.delayed(interval);
    }
    return OAuthPollResult(
      status: 'error',
      message: currentL.syncOAuthBrowserTimeout,
    );
  }

  /// Finishes a browser sign-in.
  ///
  /// The provider settled which account this is; [passphrase] is what
  /// actually decrypts its data, and it never leaves this device â€” only the
  /// key derived from it does, exactly as in [signIn]. For an account that
  /// already exists the server checks that key, so a wrong passphrase throws
  /// rather than quietly producing an account whose data won't open.
  ///
  /// Returns null once signed in, or a human-readable message when the
  /// account still has to be approved (same contract as [register]).
  Future<String?> completeOAuthSignIn({
    required OAuthSignInHandle handle,
    required OAuthPollResult identity,
    required String passphrase,
  }) async {
    if (!identity.isReady || identity.email == null) {
      throw SyncApiException(
        0,
        'oauth_not_ready',
        currentL.syncOAuthDidNotComplete,
      );
    }
    final s = _state ?? (_state = await SyncStateStore.load());
    final api = handle.api;
    final email = identity.email!;

    // An existing account dictates its own KDF parameters. For a new one,
    // reuse this device's local-only salt when the address matches, so a
    // device already paired over P2P is not orphaned by gaining a cloud
    // account â€” same reasoning as [register].
    final reuseLocalSalt = isLocalOnly && s.email == email && s.kdfSalt != null;
    final kdfSalt =
        identity.kdfSalt ??
        (reuseLocalSalt ? s.kdfSalt! : SyncCrypto.randomBytes(16));
    final iterations =
        identity.kdfIterations ?? SyncCrypto.defaultKdfIterations;
    SyncCrypto.validateServerKdfParams(
      kdfSalt: kdfSalt,
      iterations: iterations,
    );

    final keys = await SyncCrypto.deriveKeys(
      password: passphrase,
      kdfSalt: kdfSalt,
      iterations: iterations,
    );
    final result = await api.oauthComplete(
      ticket: handle.ticket,
      authKey: keys.authKey,
      kdfSalt: kdfSalt,
      kdfIterations: iterations,
      deviceLabel: _deviceLabel(),
    );

    if (result.pendingApproval) {
      handle.close();
      // The provider vouched for the address, so all that is left is the
      // operator's approval; there is never a code to enter here.
      s
        ..serverUrl = api.baseUrl
        ..pendingApprovalEmail = email
        ..pendingApprovalMode = ServerApprovalMode.manual.name
        ..pendingEmailVerified = true;
      await s.save();
      notifyListeners();
      return result.message ??
          'Your account has to be approved before you can sign in.';
    }

    final token = result.token!;
    api.token = token;
    handle._adopted = true;
    if (await _openOwnProfile(
      api,
      email: email,
      token: token,
      encryptionKey: keys.encryptionKey,
      kdfSalt: kdfSalt,
      kdfIterations: iterations,
    )) {
      return null;
    }
    final resumed = _resumes(api, email, keys.encryptionKey);
    _api?.close();
    _api = api;
    s
      ..serverUrl = api.baseUrl
      ..email = email
      ..token = token
      ..encryptionKey = keys.encryptionKey
      ..localVerifier = null
      ..kdfSalt = kdfSalt
      ..kdfIterations = iterations
      ..accountApproved = true
      ..pendingApprovalEmail = null
      ..pendingApprovalMode = null
      ..pendingEmailVerified = false;
    if (!resumed) _forgetSyncedVersions(s);
    _requiresReauth = false;
    _lastError = null;
    await s.save();
    _applyServerAccess();
    notifyListeners();
    unawaited(syncNow(silent: true));
    return null;
  }

  /// Signs out of this device. Data already on the server stays there, and so
  /// does what is on this device: luma restarts without it, and signing in to
  /// the same account opens it again.
  Future<void> signOut() async {
    final s = _state;
    if (s == null) return;
    try {
      await _api?.logout();
    } catch (_) {
      // Token may already be invalid; local sign-out proceeds regardless.
    }
    _api?.close();
    _api = null;
    _account = null;
    _requiresReauth = false;
    s.clearAccount();
    s
      ..pendingApprovalEmail = null
      ..pendingApprovalMode = null
      ..pendingEmailVerified = false;
    await s.save();
    _applyServerAccess();
    notifyListeners();
    await profiles?.leave();
  }

  /// Asks the server to send the approval mail again for an account created
  /// on this device that is still waiting. Only meaningful under
  /// [ServerApprovalMode.email] â€” with manual approval there is no mail, and
  /// the server says so. Returns the server's (deliberately generic)
  /// message. Throws [StateError] when nothing is pending â€” this is part of
  /// the account handshake, so it is one of the few calls allowed through
  /// the closed gate.
  Future<String> resendApprovalEmail() async {
    final s = _state;
    final pending = s?.pendingApprovalEmail;
    if (s == null || pending == null) {
      throw StateError(currentL.syncServiceApprovalNotPending);
    }
    final api = SyncApi(s.serverUrl ?? kDefaultSyncServerUrl);
    try {
      return await api.resendVerification(pending);
    } finally {
      api.close();
    }
  }

  /// Called when sign-in is refused because the account is not verified yet
  /// (for example it was registered on another device, or before an app
  /// restart lost the pending state). Records the account as pending and asks
  /// the server for a fresh code. Returns true when a code was emailed, so
  /// the UI can move to code entry; false means the operator approves by hand.
  Future<bool> beginEmailVerification({
    required String serverUrl,
    required String email,
  }) async {
    final s = _state ?? (_state = await SyncStateStore.load());
    final api = SyncApi(serverUrl);
    try {
      final normalizedEmail = email.trim().toLowerCase();
      final result = await api.requestVerificationCode(normalizedEmail);
      s
        ..serverUrl = api.baseUrl
        ..pendingApprovalEmail = normalizedEmail
        ..pendingApprovalMode =
            (result.emailed
                    ? ServerApprovalMode.email
                    : ServerApprovalMode.manual)
                .name
        ..pendingEmailVerified = false;
      await s.save();
      notifyListeners();
      return result.emailed;
    } finally {
      api.close();
    }
  }

  /// Submits the 6-digit code emailed for the account this device is
  /// waiting on. Only confirms the code server-side — it does NOT sign
  /// anything in, since that needs the password again.
  ///
  /// The code makes the account official, but the server operator still has
  /// to approve it: the account moves to [pendingEmailVerified], the gate
  /// stays shut, and this returns the server's message to show. It returns
  /// null only for an older server that activates the account on the code
  /// alone; call [signIn] then. Throws [StateError] when nothing is pending,
  /// or [SyncApiException] when the server rejects the code (wrong, expired,
  /// or too many attempts) — same contract as [resendApprovalEmail].
  Future<String?> verifyEmailCode(String code) async {
    final s = _state;
    final pending = s?.pendingApprovalEmail;
    if (s == null || pending == null || !awaitingEmailCode) {
      throw StateError(currentL.syncServiceEmailVerificationNotPending);
    }
    final api = SyncApi(s.serverUrl ?? kDefaultSyncServerUrl);
    final ({bool awaitingApproval, String? message}) result;
    try {
      result = await api.verifyEmailCode(email: pending, code: code);
    } finally {
      api.close();
    }
    if (!result.awaitingApproval) return null;
    s.pendingEmailVerified = true;
    await s.save();
    notifyListeners();
    return result.message ?? currentL.loginAwaitingApproval;
  }

  /// Records that [email]'s account exists and is verified but not yet
  /// approved, as a refused sign-in reported it (the code may have been
  /// entered on another device, or before a reinstall).
  Future<void> _markAwaitingApproval(String serverUrl, String email) async {
    final s = _state;
    if (s == null) return;
    s
      ..serverUrl = serverUrl
      ..pendingApprovalEmail = email
      ..pendingApprovalMode = ServerApprovalMode.email.name
      ..pendingEmailVerified = true;
    await s.save();
    notifyListeners();
  }

  /// Asks the server to email a 6-digit password-reset code (valid for 15
  /// minutes) to [email]. Returns the server's deliberately generic message.
  /// Part of the account handshake, so it works with the gate closed.
  Future<String> requestPasswordReset({
    required String serverUrl,
    required String email,
  }) async {
    final api = SyncApi(serverUrl);
    try {
      return await api.requestPasswordResetCode(email.trim().toLowerCase());
    } finally {
      api.close();
    }
  }

  /// Sets [newPassword] on the account using the emailed [code]. Does not
  /// sign in — call [signIn] with the new password afterwards. Every device
  /// is signed out either way.
  ///
  /// With the account's [recoveryKey] the synced data survives: the key is
  /// checked against the server's recovery envelope *before* anything
  /// changes, which hands back the old encryption key, and the [signIn] that
  /// follows re-seals every snapshot under the new password. A wrong
  /// recovery key throws and leaves the account untouched.
  ///
  /// Without one, nobody holds the old encryption key, so the server cannot
  /// keep the snapshots readable: it deletes them. Signing in afterwards
  /// re-uploads this device's local data; the other devices do the same once
  /// they sign in with the new password.
  Future<void> resetPasswordWithCode({
    required String serverUrl,
    required String email,
    required String code,
    required String newPassword,
    String? recoveryKey,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    final typedRecovery = recoveryKey?.trim() ?? '';
    Uint8List? recoveryBytes;
    if (typedRecovery.isNotEmpty) {
      recoveryBytes = RecoveryKey.parse(typedRecovery);
      if (recoveryBytes == null) {
        throw StateError(currentL.syncServiceRecoveryKeyIncomplete);
      }
    }
    final api = SyncApi(serverUrl);
    try {
      Uint8List? oldKey;
      if (recoveryBytes != null) {
        final envelope = await api.recoveryEnvelope(
          email: normalizedEmail,
          code: code,
        );
        if (envelope == null) {
          throw StateError(currentL.syncServiceNoRecoveryKey);
        }
        try {
          oldKey = RecoveryKey.openEnvelope(envelope, recoveryBytes);
        } on SyncCryptoException {
          throw StateError(currentL.syncServiceRecoveryKeyMismatch);
        }
      }

      final newSalt = SyncCrypto.randomBytes(16);
      const newIterations = SyncCrypto.defaultKdfIterations;
      final newKeys = await SyncCrypto.deriveKeys(
        password: newPassword,
        kdfSalt: newSalt,
        iterations: newIterations,
      );
      if (oldKey != null) {
        // Before the reset commits: if this device stops halfway, it can
        // still read whatever was not re-sealed yet.
        await _retainRotationKey(
          serverUrl: api.baseUrl,
          email: normalizedEmail,
          key: oldKey,
        );
      }
      await api.resetPasswordWithCode(
        email: normalizedEmail,
        code: code,
        newAuthKey: newKeys.authKey,
        newKdfSalt: newSalt,
        newKdfIterations: newIterations,
        keepData: oldKey != null,
      );
      if (oldKey != null) {
        _pendingReseal = _PendingReseal(
          serverUrl: api.baseUrl,
          email: normalizedEmail,
          oldKey: oldKey,
          recoveryKey: recoveryBytes!,
        );
      }
    } finally {
      api.close();
    }
  }

  /// Runs right after the sign-in that follows a recovery-key reset: re-seals
  /// every snapshot from the recovered key to the new one, then stores a
  /// recovery envelope for the new key. The same recovery key keeps working.
  ///
  /// Never throws — the user is signed in by now, and what was not re-sealed
  /// stays readable on this device through the rotation history. Running
  /// "Change password" later finishes the job.
  Future<void> _finishRecoveryReset(_PendingReseal reseal) async {
    final s = _state!;
    final api = _api!;
    try {
      final failed = await _resealAll(
        oldKey: reseal.oldKey,
        newKey: s.encryptionKey!,
      );
      final pair = RecoveryKey.seal(
        recoveryKey: reseal.recoveryKey,
        encryptionKey: s.encryptionKey!,
      );
      await api.setRecovery(envelope: pair.envelope, keyBox: pair.keyBox);
      await _refreshAccount();
      if (failed) {
        _lastError =
            'Your password was reset, but some synced data could not be '
            're-encrypted yet. This device can still read it; keep it until '
            'a sync succeeds.';
      }
    } catch (e) {
      _lastError =
          'Your password was reset, but your synced data could not be '
          're-encrypted yet ($e). This device can still read it.';
    }
    notifyListeners();
  }

  /// Creates a new recovery key for the signed-in account, replacing any
  /// earlier one, and returns it formatted for the user to write down. It is
  /// shown this once: luma keeps no copy it could show again.
  Future<String> createRecoveryKey() async {
    final s = _state;
    final api = _api;
    if (s == null || api == null || !s.serverReady) {
      throw StateError(currentL.syncServiceApprovedAccountRequired);
    }
    final key = RecoveryKey.generate();
    final pair = RecoveryKey.seal(
      recoveryKey: key,
      encryptionKey: s.encryptionKey!,
    );
    await api.setRecovery(envelope: pair.envelope, keyBox: pair.keyBox);
    await _refreshAccount();
    notifyListeners();
    return RecoveryKey.format(key);
  }

  /// Removes the account's recovery key. A forgotten password then erases
  /// the synced data again.
  Future<void> removeRecoveryKey() async {
    final s = _state;
    final api = _api;
    if (s == null || api == null || !s.serverReady) {
      throw StateError(currentL.syncServiceApprovedAccountRequired);
    }
    await api.setRecovery();
    await _refreshAccount();
    notifyListeners();
  }

  /// The account's recovery pair re-sealed for [newEncryptionKey], for a
  /// password change to send along — or null when there is no recovery key,
  /// or its key box no longer opens with this device's key. A null makes the
  /// server drop the old pair rather than keep one that opens to a key
  /// nothing is sealed with any more.
  Future<RecoveryPair?> _recoveryFor(Uint8List newEncryptionKey) async {
    final account = await _api!.account();
    final box = account.recoveryKeyBox;
    if (box == null) return null;
    try {
      return RecoveryKey.seal(
        recoveryKey: RecoveryKey.openKeyBox(box, _state!.encryptionKey!),
        encryptionKey: newEncryptionKey,
      );
    } on SyncCryptoException {
      return null;
    }
  }

  /// Forgets an account that was created here but never approved, so the
  /// user can start over with a different address.
  Future<void> cancelPendingApproval() async {
    final s = _state;
    if (s == null || s.pendingApprovalEmail == null) return;
    s
      ..pendingApprovalEmail = null
      ..pendingApprovalMode = null
      ..pendingEmailVerified = false;
    await s.save();
    notifyListeners();
  }

  /// Sets up (or re-enters) a LOCAL, serverless identity for peer-to-peer
  /// sync: the encryption key is derived from [email] + [password] alone â€”
  /// no network call, no server. Entering the same email and password on
  /// another device derives the exact same key, which is how two devices
  /// recognize each other as "the same account" over Wi-Fi.
  ///
  /// Throws [StateError] if this device already has a local identity and
  /// [password] doesn't reproduce it â€” the only mistyped-password check
  /// possible without a server, and only effective on the SAME device.
  Future<void> setLocalAccount({
    required String email,
    required String password,
  }) async {
    final s = _state ?? (_state = await SyncStateStore.load());
    final normalizedEmail = email.trim().toLowerCase();
    final kdfSalt = Uint8List.fromList(
      sha256
          .convert(utf8.encode('$_localAccountSaltTag:$normalizedEmail'))
          .bytes,
    );
    const iterations = SyncCrypto.defaultKdfIterations;
    final keys = await SyncCrypto.deriveKeys(
      password: password,
      kdfSalt: kdfSalt,
      iterations: iterations,
    );
    final verifier = _hexEncode(
      Hmac(
        sha256,
        keys.encryptionKey,
      ).convert(utf8.encode(_localVerifierTag)).bytes,
    );

    if (isLocalOnly && s.localVerifier != null && s.localVerifier != verifier) {
      throw StateError(currentL.syncServiceWrongDevicePassword);
    }

    s
      ..email = normalizedEmail
      ..encryptionKey = keys.encryptionKey
      ..kdfSalt = kdfSalt
      ..kdfIterations = iterations
      ..localVerifier = verifier;
    _requiresReauth = false;
    await s.save();
    _applyServerAccess();
    notifyListeners();
  }

  /// Removes the local-only identity set up by [setLocalAccount], stopping
  /// P2P. Refuses (no-op) if the current identity is actually a signed-in
  /// cloud account â€” sign out of that from Sync & account instead.
  Future<void> clearLocalAccount() async {
    final s = _state;
    if (s == null || !isLocalOnly) return;
    s
      ..email = null
      ..encryptionKey = null
      ..kdfSalt = null
      ..kdfIterations = null
      ..localVerifier = null;
    await s.save();
    notifyListeners();
  }

  /// Changes the account password. Requires the current password (to prove
  /// identity) and re-encrypts every server-side snapshot under the new key.
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final s = _state;
    final api = _api;
    if (s == null || api == null || !s.serverReady) {
      throw StateError(currentL.syncServiceApprovedAccountRequired);
    }

    final currentKeys = await SyncCrypto.deriveKeys(
      password: currentPassword,
      kdfSalt: s.kdfSalt!,
      iterations: s.kdfIterations!,
    );
    final newSalt = SyncCrypto.randomBytes(16);
    const newIterations = SyncCrypto.defaultKdfIterations;
    final newKeys = await SyncCrypto.deriveKeys(
      password: newPassword,
      kdfSalt: newSalt,
      iterations: newIterations,
    );

    final recovery = await _recoveryFor(newKeys.encryptionKey);
    await _retainRotationKey();
    await api.changePassword(
      currentAuthKey: currentKeys.authKey,
      newAuthKey: newKeys.authKey,
      newKdfSalt: newSalt,
      newKdfIterations: newIterations,
      recovery: recovery,
    );

    await _adoptNewPassword(
      newKeys: newKeys,
      newSalt: newSalt,
      newIterations: newIterations,
    );
    await _refreshAccount();
    notifyListeners();
  }

  /// Finishes a password reset the server operator forced from the admin
  /// dashboard ([passwordResetRequired]).
  ///
  /// There is no current password to prove anything with â€” that is the whole
  /// point of a reset â€” so this device's session token stands in for it, and
  /// the server only accepts the call while a reset is outstanding. Because
  /// this device still holds the old encryption key in memory, the same
  /// re-seal pass as [changePassword] keeps every synced snapshot readable;
  /// that is why an admin reset does *not* sign the account's devices out.
  Future<void> completePasswordReset({required String newPassword}) async {
    final s = _state;
    final api = _api;
    if (s == null || api == null || !s.serverReady) {
      throw StateError(currentL.syncServiceApprovedAccountRequired);
    }

    final newSalt = SyncCrypto.randomBytes(16);
    const newIterations = SyncCrypto.defaultKdfIterations;
    final newKeys = await SyncCrypto.deriveKeys(
      password: newPassword,
      kdfSalt: newSalt,
      iterations: newIterations,
    );

    final recovery = await _recoveryFor(newKeys.encryptionKey);
    await _retainRotationKey();
    await api.resetPassword(
      newAuthKey: newKeys.authKey,
      newKdfSalt: newSalt,
      newKdfIterations: newIterations,
      recovery: recovery,
    );

    await _adoptNewPassword(
      newKeys: newKeys,
      newSalt: newSalt,
      newIterations: newIterations,
    );
    // Pull the account snapshot again so [passwordResetRequired] flips back
    // to false and the blocking screen comes down.
    await _refreshAccount();
    notifyListeners();
  }

  /// Switches this device onto [newKeys] and re-encrypts every snapshot the
  /// server holds so the account's *other* devices — which will derive the
  /// same new key from the new password — can still read them.
  ///
  /// Shared by [changePassword] and [completePasswordReset]: the server-side
  /// credential rotation differs between the two, everything after it does
  /// not. Caller has already rotated the credentials server-side.
  Future<void> _adoptNewPassword({
    required DerivedKeys newKeys,
    required Uint8List newSalt,
    required int newIterations,
  }) async {
    final s = _state!;
    final oldEncryptionKey = s.encryptionKey!;
    s
      ..encryptionKey = newKeys.encryptionKey
      ..kdfSalt = newSalt
      ..kdfIterations = newIterations;
    await s.save();

    final failed = await _resealAll(
      oldKey: oldEncryptionKey,
      newKey: newKeys.encryptionKey,
    );
    if (failed) {
      throw StateError(currentL.syncServicePasswordReencryptFailed);
    }
  }

  static String _collectionContext(String collection) =>
      'collection:$collection';
  static String _objectContext(String collection) => 'object:$collection';
  static String _jsonObjectContext(String collection) => 'json:$collection';

  /// Re-encrypts every snapshot the server holds from [oldKey] to [newKey],
  /// so devices that derive the new key from the new password can read them.
  /// Returns whether any snapshot could not be re-sealed.
  Future<bool> _resealAll({
    required Uint8List oldKey,
    required Uint8List newKey,
  }) async {
    final s = _state!;
    final api = _api!;
    final remote = await api.account();
    var failed = false;
    for (final meta in remote.collections.values) {
      try {
        final blob = await api.getBlob(meta.name);
        if (blob == null) continue;
        String? matchedContext;
        Uint8List? clear;
        if (SyncCrypto.isV3Envelope(blob.bytes)) {
          for (final ctx in [
            _collectionContext(meta.name),
            _objectContext(meta.name),
            _jsonObjectContext(meta.name),
          ]) {
            try {
              clear = await SyncCrypto.openBytes(
                blob.bytes,
                oldKey,
                context: ctx,
                allowLegacyV2: false,
              );
              matchedContext = ctx;
              break;
            } on SyncCryptoException {
              continue;
            }
          }
          if (clear == null) throw SyncCryptoException('Unreadable v3 blob.');
        } else {
          clear = await SyncCrypto.openBytes(blob.bytes, oldKey);
        }
        final sealed = await SyncCrypto.sealBytes(
          clear,
          newKey,
          context: matchedContext,
        );
        final newVersion = await api.putBlob(
          meta.name,
          sealed,
          baseVersion: blob.version,
          payloadSavedAt: blob.payloadSavedAt,
        );
        final st = s.collection(meta.name);
        if (st.lastSyncedVersion == blob.version) {
          st.lastSyncedVersion = newVersion;
        }
      } catch (_) {
        failed = true;
      }
    }
    await s.save();
    return failed;
  }

  /// Preserve every pre-rotation key before changing server credentials.
  /// This is recovery material, never sent to the server or diagnostics.
  /// Defaults to this device's current account and key.
  Future<void> _retainRotationKey({
    String? serverUrl,
    String? email,
    Uint8List? key,
  }) async {
    final s = _state!;
    final name = _rotationName(serverUrl ?? s.serverUrl, email ?? s.email);
    final saved = await SecureSecretStore.instance.read(name);
    final history = saved == null
        ? <String, dynamic>{}
        : Map<String, dynamic>.from(jsonDecode(saved) as Map);
    final retained = key ?? s.encryptionKey!;
    history[sha256.convert(retained).toString()] = base64Encode(retained);
    await SecureSecretStore.instance.write(name, jsonEncode(history));
  }

  Future<T> _withRecoveryKeys<T>(Future<T> Function(Uint8List) open) async {
    final s = _state!;
    try {
      return await open(s.encryptionKey!);
    } on SyncCryptoException {
      final saved = await SecureSecretStore.instance.read(
        _rotationName(s.serverUrl, s.email),
      );
      if (saved != null) {
        final history = jsonDecode(saved) as Map<String, dynamic>;
        for (final value in history.values) {
          final key = base64Decode(value as String);
          if (key.length != 32) continue;
          try {
            return await open(key);
          } on SyncCryptoException {
            continue;
          }
        }
      }
      rethrow;
    }
  }

  /// Lists every active cloud session on this account (across all
  /// signed-in devices), newest first. Requires a cloud (not local-only)
  /// sign-in.
  Future<List<RemoteSession>> listSessions() async {
    final api = _api;
    if (api == null || !serverReady) {
      throw StateError(currentL.syncServiceApprovedAccountRequired);
    }
    return api.listSessions();
  }

  /// Revokes another device's session, signing it out remotely. The
  /// server rejects revoking the session this device is currently using â€”
  /// call [signOut] for that instead.
  Future<void> revokeSession(String id) async {
    final api = _api;
    if (api == null || !serverReady) {
      throw StateError(currentL.syncServiceApprovedAccountRequired);
    }
    await api.revokeSession(id);
  }

  /// A short, human-readable platform label sent to the server at
  /// sign-in/registration so [listSessions] can show something more useful
  /// than an opaque session id (e.g. "Windows", "Android"). Display-only â€”
  /// never used for authentication.
  static String? _deviceLabel() {
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'Android';
      case TargetPlatform.macOS:
        return 'Mac';
      case TargetPlatform.windows:
        return 'Windows';
      case TargetPlatform.linux:
        return 'Linux';
      default:
        return null;
    }
  }

  /// Permanently deletes the account and everything stored on the server.
  Future<void> deleteAccount({required String password}) async {
    final s = _state;
    final api = _api;
    if (s == null || api == null || !s.serverReady) {
      throw StateError(currentL.syncServiceApprovedAccountRequired);
    }
    final keys = await SyncCrypto.deriveKeys(
      password: password,
      kdfSalt: s.kdfSalt!,
      iterations: s.kdfIterations!,
    );
    await api.deleteAccount(authKey: keys.authKey);
    _api?.close();
    _api = null;
    _account = null;
    s.clearAccount();
    s
      ..pendingApprovalEmail = null
      ..pendingApprovalMode = null
      ..pendingEmailVerified = false;
    await s.save();
    _applyServerAccess();
    notifyListeners();
    await profiles?.release();
  }

  // ---- Account-data deletion requests --------------------------------------
  //
  // The self-service [deleteAccount] above is instant and needs the password.
  // This is the other route: the user asks the server's operator to wipe
  // everything, with a reason, and the request waits in the admin dashboard's
  // Inbox for a decision. Nothing is deleted until the operator accepts.

  /// This account's most recent deletion request, or null if it has never
  /// filed one. Read off the last /account snapshot, so it is as fresh as the
  /// last sync â€” no extra request per rebuild.
  DataDeletionRequest? get dataDeletionRequest => _account?.deletionRequest;

  /// Files a request to have every trace of this account deleted from the
  /// server. [reason] is what the operator reads before deciding.
  Future<void> requestDataDeletion(String reason) async {
    final api = _api;
    if (api == null || !serverReady) {
      throw StateError(currentL.syncServiceApprovedAccountRequired);
    }
    await api.requestDeletion(reason);
    await _refreshAccount();
    notifyListeners();
  }

  /// Withdraws a request the operator has not decided on yet.
  Future<void> cancelDataDeletionRequest() async {
    final api = _api;
    if (api == null || !serverReady) {
      throw StateError(currentL.syncServiceApprovedAccountRequired);
    }
    await api.cancelDeletionRequest();
    await _refreshAccount();
    notifyListeners();
  }

  // ---- Collection toggles --------------------------------------------------------

  /// Automatic preferences and home layouts do not consume a feature slot.
  int get enabledSyncCollectionCount =>
      _state?.collections.entries
          .where((e) => !isAutomaticSyncCollection(e.key) && e.value.enabled)
          .length ??
      0;

  /// Turns syncing on for a collection and uploads it right away. Throws
  /// [SyncLimitExceededException] if the current plan's limit on the number
  /// of synced collections is already reached.
  SyncCollection? collectionById(String id) => collections
      .cast<SyncCollection?>()
      .firstWhere((c) => c?.id == id, orElse: () => null);

  bool _planAllows(SyncCollection collection) =>
      planAtLeast(currentPlanId?.call(), collection.minPlanId);

  /// Whether this device's plan may sync [id] at all. Public so Settings can
  /// show a lock instead of a switch without knowing anything about plans.
  /// An unknown id is allowed, matching the permissive default elsewhere.
  bool planAllowsCollection(String id) {
    final collection = collectionById(id);
    return collection == null || _planAllows(collection);
  }

  Future<void> enableCollection(String id) async {
    final s = _state;
    if (s == null) return;
    final st = s.collection(id);
    if (!isAutomaticSyncCollection(id) && !st.enabled) {
      // The plan gate is checked before the count gate so a free user is told
      // "this needs Orbit" rather than the misleading "you are out of slots".
      final collection = collectionById(id);
      if (collection != null && !_planAllows(collection)) {
        throw SyncPlanRequiredException(
          collection.minPlanId!,
          collection.label,
        );
      }
      final limit = syncCollectionLimit?.call();
      if (limit != null && enabledSyncCollectionCount >= limit) {
        throw SyncLimitExceededException(limit);
      }
    }
    st.enabled = true;
    await s.save();
    notifyListeners();
    if (serverReady) unawaited(syncNow(silent: true));
  }

  /// Turns on every collection this plan allows (up to its slot limit) and
  /// runs a single sync. Returns how many were newly enabled.
  Future<int> enableAllCollections() async {
    final s = _state;
    if (s == null) return 0;
    final limit = syncCollectionLimit?.call();
    var enabledNow = 0;
    for (final collection in collections) {
      if (isAutomaticSyncCollection(collection.id)) continue;
      if (!_planAllows(collection)) continue;
      final st = s.collection(collection.id);
      if (st.enabled) continue;
      if (limit != null && enabledSyncCollectionCount >= limit) break;
      st.enabled = true;
      enabledNow++;
    }
    if (enabledNow > 0) {
      await s.save();
      notifyListeners();
    }
    if (serverReady) await syncNow();
    return enabledNow;
  }

  /// Turns syncing off. With [removeRemote], the server's copy is deleted
  /// too (other devices that still sync this collection may re-upload it).
  Future<void> disableCollection(String id, {bool removeRemote = false}) async {
    if (isAutomaticSyncCollection(id)) return;
    final s = _state;
    if (s == null) return;
    final st = s.collection(id)
      ..enabled = false
      ..lastSyncedVersion = null
      ..lastSyncedHash = null;
    if (removeRemote && serverReady) {
      try {
        await _api!.deleteBlob(id);
        await _refreshAccount();
      } catch (e) {
        _lastError = 'Could not remove the server copy: $e';
      }
    }
    st.localChangedAt ??= DateTime.now();
    await s.save();
    notifyListeners();
  }

  // ---- Cloud storage primitives (used by the Cloud Files plugin) ---------------
  //
  // These let a feature manage its own server-side blobs (files) using the
  // same account, token and end-to-end encryption key as sync. They do NOT go
  // through the auto-sync collection loop, and their blobs count against the
  // account's storage quota just like everything else.

  /// Refreshes the storage usage / quota snapshot and notifies listeners.
  Future<void> refreshCloudAccount() async {
    await _refreshAccount();
    notifyListeners();
  }

  /// Uploads [bytes] as an encrypted object under [collection] (optimistic
  /// locking via [baseVersion]; 0 = create). Returns the new server version.
  Future<int> putObject(
    String collection,
    Uint8List bytes, {
    int baseVersion = 0,
  }) async {
    final api = _api, s = _state;
    if (api == null || s == null || !s.serverReady) {
      throw StateError(currentL.syncServiceApprovedAccountRequired);
    }
    final sealed = await SyncCrypto.sealBytes(
      bytes,
      s.encryptionKey!,
      context: _objectContext(collection),
    );
    return api.putBlob(
      collection,
      sealed,
      baseVersion: baseVersion,
      payloadSavedAt: DateTime.now(),
    );
  }

  /// Fetches and decrypts a raw object, or null if it does not exist.
  Future<Uint8List?> getObject(String collection) async {
    final api = _api, s = _state;
    if (api == null || s == null || !s.serverReady) {
      throw StateError(currentL.syncServiceApprovedAccountRequired);
    }
    final blob = await api.getBlob(collection);
    if (blob == null) return null;
    return _withRecoveryKeys(
      (key) => SyncCrypto.openBytes(
        blob.bytes,
        key,
        context: _objectContext(collection),
      ),
    );
  }

  /// Fetches and decrypts a JSON object with its current version, or null.
  Future<({Object? data, int version})?> getJsonObject(
    String collection,
  ) async {
    final api = _api, s = _state;
    if (api == null || s == null || !s.serverReady) {
      throw StateError(currentL.syncServiceApprovedAccountRequired);
    }
    final blob = await api.getBlob(collection);
    if (blob == null) return null;
    final data = await _withRecoveryKeys(
      (key) => SyncCrypto.openPayload(
        blob.bytes,
        key,
        context: _jsonObjectContext(collection),
      ),
    );
    return (data: data, version: blob.version);
  }

  /// Uploads a JSON object with optimistic locking. Returns the new version.
  Future<int> putJsonObject(
    String collection,
    Object payload, {
    int baseVersion = 0,
  }) async {
    final api = _api, s = _state;
    if (api == null || s == null || !s.serverReady) {
      throw StateError(currentL.syncServiceApprovedAccountRequired);
    }
    final sealed = await SyncCrypto.sealPayload(
      payload,
      s.encryptionKey!,
      context: _jsonObjectContext(collection),
    );
    return api.putBlob(
      collection,
      sealed,
      baseVersion: baseVersion,
      payloadSavedAt: DateTime.now(),
    );
  }

  /// Deletes a server object (no-op if it doesn't exist).
  Future<void> deleteObject(String collection) async {
    final api = _api, s = _state;
    if (api == null || s == null || !s.serverReady) {
      throw StateError(currentL.syncServiceApprovedAccountRequired);
    }
    await api.deleteBlob(collection);
  }

  // ---- AI --------------------------------------------------------------------

  /// Whether the sync server has an operator-configured Mistral key
  /// available â€” see AiSettingsSection (status display) and ChatController
  /// (which then sends chat requests through the server's proxy instead of
  /// asking for a locally-stored key). The key itself never reaches this
  /// device; only this yes/no travels here.
  Future<bool> mistralKeyConfiguredOnServer() async {
    final api = _api;
    if (api == null || !serverReady) return false;
    try {
      return await api.mistralKeyConfigured();
    } catch (_) {
      return false;
    }
  }

  /// Shared-AI status for this account: which operator keys exist and how
  /// much of this user's budget is used â€” percentages only, the raw token
  /// numbers never leave the server. Null when signed out or unreachable.
  Future<AiServerStatus?> aiStatus() async {
    final api = _api;
    if (api == null || !serverReady) return null;
    try {
      return AiServerStatus.fromJson(await api.aiStatus());
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Map<String, dynamic>> luminaWallet() => _approvedApi.luminaWallet();

  @override
  Future<Map<String, dynamic>> buyWithLumina(String item, int price) =>
      _approvedApi.buyWithLumina(item, price);

  @override
  Future<Map<String, dynamic>> buyBundleWithLumina(String bundle, int price) =>
      _approvedApi.buyBundleWithLumina(bundle, price);

  @override
  Future<Map<String, dynamic>> minecraftCosmeticsPass() =>
      _approvedApi.minecraftCosmeticsPass();

  SyncApi get _approvedApi {
    final api = _api;
    if (api == null || !serverReady) throw const ServerAccessDeniedException();
    return api;
  }

  int _aiUsageRevision = 0;
  int get aiUsageRevision => _aiUsageRevision;

  void notifyAiUsageChanged() {
    _aiUsageRevision++;
    notifyListeners();
  }

  /// With [onlyIfChanged] the answer is null when it would be the same as the
  /// last one.
  Future<List<Map<String, dynamic>>?> backendAiUsageCalls({
    bool onlyIfChanged = false,
  }) async {
    final api = _api;
    if (api == null || !serverReady) return null;
    return api.backendAiUsageCalls(onlyIfChanged: onlyIfChanged);
  }

  // ---- Sync ---------------------------------------------------------------------

  /// Synchronizes all enabled collections. Safe to call at any time â€”
  /// concurrent calls are serialized, and awaiting the future always means
  /// "my run has completed".
  Future<void> syncNow({bool silent = false}) {
    final run = _syncTail.then((_) => _syncOnce(silent: silent));
    // The tail swallows errors so one failed run can't poison the chain.
    _syncTail = run.catchError((_) {});
    return run;
  }

  Future<Map<String, dynamic>?> getCs2OfflineSnapshot() async {
    final api = _api;
    if (api == null || !serverReady) return null;
    return api.cs2OfflineSnapshot();
  }

  Future<Map<String, dynamic>?> putCs2OfflineSnapshot(
    Map<String, dynamic> snapshot,
  ) async {
    final api = _api;
    if (api == null || !serverReady) return null;
    return api.putCs2OfflineSnapshot(snapshot);
  }

  Future<void> _syncOnce({required bool silent}) async {
    final s = _state;
    final api = _api;
    if (s == null || api == null || !s.serverReady) return;

    _status = SyncStatus.syncing;
    if (!silent) _lastError = null;
    notifyListeners();

    final errors = <String>[];
    var anyCollectionSynced = false;
    var stateDirty = !silent;
    try {
      final remote = await api.account();
      _account = remote;
      onServerPlan?.call(remote.planId);
      if (!remote.approved) {
        // The server put this account back to "waiting for approval" (an
        // operator un-approved it). Shut the gate immediately rather than
        // finishing the run.
        s.accountApproved = false;
        await s.save();
        _applyServerAccess();
        _status = SyncStatus.error;
        _lastError =
            'This account is waiting for approval — sync is paused '
            'until it is approved.';
        notifyListeners();
        return;
      }
      for (final collection in collections) {
        final st = s.collection(collection.id);
        if (!st.enabled) continue;
        // Re-checked on every sync, not just on enable: someone who turned
        // this on while subscribed and has since downgraded must stop
        // syncing, not keep going forever on a stale toggle.
        if (!_planAllows(collection)) continue;
        final meta = remote.collections[collection.id];
        try {
          if (silent && await _isSettled(collection, meta)) continue;
          anyCollectionSynced = true;
          stateDirty = true;
          final changes = _changesSeen[collection.id] ?? 0;
          _settled.remove(collection.id);
          await _syncCollection(collection, meta);
          _settled[collection.id] = (changes: changes, at: _uptime.elapsed);
        } on SyncApiException catch (e) {
          if (e.isUnauthorized) rethrow;
          errors.add('${collection.label}: ${e.message}');
        } catch (e) {
          errors.add('${collection.label}: $e');
        }
      }
      s.lastSyncAt = DateTime.now();
      if (anyCollectionSynced) {
        await _refreshAccount();
      }
    } on SyncApiException catch (e) {
      stateDirty = true;
      if (e.isUnauthorized) {
        // Token expired or revoked: require a fresh sign-in, and shut the
        // gate until that sign-in succeeds.
        _requiresReauth = true;
        s.token = null;
        _applyServerAccess();
        errors.add('Session expired — please sign in again.');
      } else if (e.isAccountBlocked) {
        // The server put this account back to "waiting for approval", or an
        // operator revoked its access outright. Either way: shut the gate and
        // show the server's own explanation rather than guessing at one.
        s.accountApproved = false;
        _applyServerAccess();
        errors.add(e.message);
      } else {
        errors.add(e.message);
      }
    } catch (e) {
      errors.add('$e');
    }

    if (stateDirty) {
      await s.save();
    }
    _status = errors.isEmpty ? SyncStatus.idle : SyncStatus.error;
    _lastError = errors.isEmpty ? null : errors.join('\n');
    notifyListeners();
    if (errors.isEmpty) {
      try {
        await onSyncCompleted?.call();
      } catch (_) {
        // A feature cache being unavailable must not turn account sync into
        // an error after all encrypted collections already converged.
      }
    }
  }

  /// Whether [collection] is known to equal the server's copy without looking
  /// at its data: nothing was reported as changed here since the last full
  /// comparison, and the server still holds the version that one ended on.
  Future<bool> _isSettled(
    SyncCollection collection,
    RemoteCollectionMeta? meta,
  ) async {
    final settled = _settled[collection.id];
    return collection.reportsEveryChange &&
        settled != null &&
        meta != null &&
        settled.changes == (_changesSeen[collection.id] ?? 0) &&
        meta.version == _state!.collection(collection.id).lastSyncedVersion &&
        _uptime.elapsed - settled.at < _fullCheckInterval &&
        !await _copyLost(collection);
  }

  Future<void> _syncCollection(
    SyncCollection collection,
    RemoteCollectionMeta? meta,
  ) async {
    final s = _state!;
    final st = s.collection(collection.id);

    final exported = await collection.export();
    final hash = await compute(_hashSnapshot, exported);

    if (await _forgetLostCopy(collection)) {
      if (meta != null) {
        await _pull(collection, meta);
      } else {
        await _push(collection, exported, hash, baseVersion: 0);
        _freshStarts.add(collection.id);
      }
      return;
    }

    if (meta != null &&
        st.lastSyncedVersion != null &&
        meta.version < st.lastSyncedVersion!) {
      throw SyncCryptoException(
        'Server returned an older snapshot version for ${collection.id} '
        '(${meta.version} < ${st.lastSyncedVersion}).',
      );
    }

    if (collection.mergeOnImport && meta != null) {
      if (st.lastSyncedVersion == meta.version && st.lastSyncedHash == hash) {
        return;
      }
      await _pull(collection, meta);
      final merged = await collection.export();
      final mergedHash = await compute(_hashSnapshot, merged);
      if (mergedHash != st.lastSyncedHash) {
        await _push(
          collection,
          merged,
          mergedHash,
          baseVersion: st.lastSyncedVersion!,
        );
      }
      return;
    }

    // First time this device links a collection that already exists on the
    // server: the server copy wins. Without this, a fresh install's default
    // (seed) data would count as the "newest edit" and overwrite real data.
    if (st.lastSyncedVersion == null && meta != null) {
      await _pull(collection, meta);
      return;
    }

    final localChanged = st.lastSyncedHash != hash;
    final serverVersion = meta?.version ?? 0;
    final serverChanged = serverVersion != (st.lastSyncedVersion ?? 0);

    if (!localChanged && !serverChanged) return;

    if (localChanged && !serverChanged) {
      await _push(collection, exported, hash, baseVersion: serverVersion);
      return;
    }
    if (!localChanged && serverChanged) {
      if (meta == null) {
        // The server copy was deleted elsewhere; keep local data and
        // re-upload so nothing is lost.
        await _push(collection, exported, hash, baseVersion: 0);
      } else {
        await _pull(collection, meta);
      }
      return;
    }

    // Both sides changed since the last sync: the newest edit wins.
    final localAt = st.localChangedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
    if (meta == null || localAt.isAfter(meta.payloadSavedAt)) {
      await _push(collection, exported, hash, baseVersion: serverVersion);
    } else {
      await _pull(collection, meta);
    }
  }

  Future<void> _push(
    SyncCollection collection,
    Object? exported,
    String hash, {
    required int baseVersion,
    bool isRetry = false,
  }) async {
    final s = _state!;
    final st = s.collection(collection.id);
    final payload = {
      'v': 1,
      'collection': collection.id,
      'expectedVersion': baseVersion + 1,
      'savedAtMs': (st.localChangedAt ?? DateTime.now()).millisecondsSinceEpoch,
      'data': exported,
    };
    final sealed = await SyncCrypto.sealPayload(
      payload,
      s.encryptionKey!,
      context: _collectionContext(collection.id),
    );
    try {
      final version = await _api!.putBlob(
        collection.id,
        sealed,
        baseVersion: baseVersion,
        payloadSavedAt: st.localChangedAt ?? DateTime.now(),
      );
      st.lastSyncedVersion = version;
      st.lastSyncedHash = hash;
    } on SyncApiException catch (e) {
      if (!e.isConflict || isRetry) rethrow;
      if (collection.mergeOnImport) {
        final blob = await _api!.getBlob(collection.id);
        if (blob == null) rethrow;
        await _importBlob(collection, blob);
        final merged = await collection.export();
        final mergedHash = sha256
            .convert(utf8.encode(jsonEncode(merged)))
            .toString();
        await _push(
          collection,
          merged,
          mergedHash,
          baseVersion: blob.version,
          isRetry: true,
        );
        return;
      }
      // Someone uploaded in between: re-resolve newest-wins once.
      final conflictVersion = e.extra?['version'] as int? ?? 0;
      final conflictSavedAt = DateTime.fromMillisecondsSinceEpoch(
        e.extra?['payloadSavedAtMs'] as int? ?? 0,
      );
      final localAt =
          st.localChangedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      if (localAt.isAfter(conflictSavedAt)) {
        await _push(
          collection,
          exported,
          hash,
          baseVersion: conflictVersion,
          isRetry: true,
        );
      } else {
        final blob = await _api!.getBlob(collection.id);
        if (blob != null) {
          await _importBlob(collection, blob);
        }
      }
    }
  }

  Future<void> _pull(
    SyncCollection collection,
    RemoteCollectionMeta meta,
  ) async {
    final blob = await _api!.getBlob(collection.id);
    if (blob == null) return;
    await _importBlob(collection, blob);
  }

  Future<void> _importBlob(SyncCollection collection, RemoteBlob blob) async {
    final s = _state!;
    final st = s.collection(collection.id);

    if (st.lastSyncedVersion != null && blob.version < st.lastSyncedVersion!) {
      throw SyncCryptoException(
        'Server returned an older snapshot version for ${collection.id} '
        '(${blob.version} < ${st.lastSyncedVersion}).',
      );
    }

    final payload = await _withRecoveryKeys(
      (key) => SyncCrypto.openPayload(
        blob.bytes,
        key,
        context: _collectionContext(collection.id),
      ),
    );
    if (payload is! Map<String, dynamic> ||
        payload['collection'] != collection.id) {
      // Binding the collection name inside the ciphertext prevents a
      // (compromised) server from swapping snapshots between collections.
      throw SyncCryptoException(currentL.syncSnapshotCollectionMismatch);
    }
    final expectedVersion = payload['expectedVersion'];
    if (expectedVersion is int && blob.version < expectedVersion) {
      throw SyncCryptoException(
        'Server returned an older snapshot version for ${collection.id} '
        '(${blob.version} < $expectedVersion).',
      );
    }

    _importing = true;
    try {
      await collection.import(payload['data']);
    } finally {
      // Import triggers the change streams; swallow those events briefly.
      Timer(const Duration(seconds: 2), () => _importing = false);
    }

    // Hash the state as imported so it doesn't read as a fresh local edit.
    final reExported = await collection.export();
    final hash = await compute(
      _hashSnapshot,
      collection.mergeOnImport ? payload['data'] : reExported,
    );
    st.lastSyncedHash = hash;
    st.lastSyncedVersion = blob.version;
    st.localChangedAt =
        collection.mergeOnImport &&
            await compute(_hashSnapshot, reExported) != hash
        ? DateTime.now()
        : null;
  }

  Future<void> _refreshAccount() async {
    try {
      final remote = await _api!.account();
      _account = remote;
      onServerPlan?.call(remote.planId);
    } catch (_) {
      // Usage display just stays stale.
    }
  }

  // ---- Peer-to-peer sync seams ----------------------------------------------
  //
  // The transport coupling of cloud sync lives in `SyncApi`. These methods
  // expose the transport-AGNOSTIC parts (sealing, collection-binding check,
  // newest-edit-wins merge) so a peer link can ship the same sealed blobs
  // directly between two same-account devices, with no server in the loop.

  /// State to advertise to a peer: for every enabled collection, our last
  /// agreed cloud version and the timestamp of the freshest local edit. The
  /// peer compares against its own state to decide what to request.
  Map<String, ({int cloudVersion, int savedAtMs})> peerState() {
    final s = _state;
    if (s == null) return const {};
    final out = <String, ({int cloudVersion, int savedAtMs})>{};
    for (final c in collections) {
      final st = s.collection(c.id);
      if (!st.enabled) continue;
      // Peer sync must not become a way around the plan gate.
      if (!_planAllows(c)) continue;
      out[c.id] = (
        cloudVersion: st.lastSyncedVersion ?? 0,
        savedAtMs: (st.localChangedAt ?? DateTime.fromMillisecondsSinceEpoch(0))
            .millisecondsSinceEpoch,
      );
    }
    return out;
  }

  /// Builds a sealed snapshot of [collectionId] for a peer. Returns null when
  /// the collection is disabled, unknown, or we're not signed in. The
  /// returned [savedAtMs] is the local edit time the peer should compare
  /// against.
  Future<({Uint8List sealed, int savedAtMs})?> buildPeerSnapshot(
    String collectionId,
  ) async {
    final s = _state;
    if (s == null || s.encryptionKey == null) return null;
    final collection = collections.cast<SyncCollection?>().firstWhere(
      (c) => c?.id == collectionId,
      orElse: () => null,
    );
    if (collection == null) return null;
    if (!_planAllows(collection)) return null;
    final st = s.collection(collectionId);
    if (!st.enabled) return null;

    final exported = await collection.export();
    if (await _copyLost(collection)) return null;
    final savedAt = st.localChangedAt ?? DateTime.now();
    final payload = {
      'v': 1,
      'collection': collectionId,
      'savedAtMs': savedAt.millisecondsSinceEpoch,
      'data': exported,
    };
    final sealed = await SyncCrypto.sealPayload(
      payload,
      s.encryptionKey!,
      context: _collectionContext(collectionId),
    );
    return (sealed: sealed, savedAtMs: savedAt.millisecondsSinceEpoch);
  }

  /// Applies a sealed snapshot received from a peer. Performs the SAME crypto
  /// open + collection-binding check as cloud `_importBlob`, then decides via
  /// newest-edit-wins whether our local data is older.
  ///
  /// Returns true if applied, false if declined (we're newer or equal, or the
  /// collection is disabled here). On a successful apply the import is
  /// recorded as a LOCAL EDIT so the change fans out to the cloud and to any
  /// other connected peers via the normal change triggers.
  Future<bool> applyPeerSnapshot(
    String collectionId,
    Uint8List sealed,
    int peerSavedAtMs,
  ) async {
    final s = _state;
    if (s == null || s.encryptionKey == null) return false;
    final collection = collections.cast<SyncCollection?>().firstWhere(
      (c) => c?.id == collectionId,
      orElse: () => null,
    );
    if (collection == null) return false;
    if (!_planAllows(collection)) return false;
    final st = s.collection(collectionId);
    if (!st.enabled) return false;

    // Serialize against cloud sync and any other concurrent peer import so
    // two writers can't interleave on the same collection.
    final run = _syncTail.then(
      (_) => _applyPeerLocked(collection, st, sealed, peerSavedAtMs),
    );
    _syncTail = run.catchError((_) => false);
    return run;
  }

  Future<bool> _applyPeerLocked(
    SyncCollection collection,
    CollectionSyncState st,
    Uint8List sealed,
    int peerSavedAtMs,
  ) async {
    final s = _state!;
    final payload = await _withRecoveryKeys(
      (key) => SyncCrypto.openPayload(
        sealed,
        key,
        context: _collectionContext(collection.id),
      ),
    );
    if (payload is! Map<String, dynamic> ||
        payload['collection'] != collection.id) {
      // Same collection-binding check as cloud sync: a malicious peer can't
      // swap a blob from another collection in.
      throw SyncCryptoException(currentL.syncSnapshotCollectionMismatch);
    }

    // Newest-edit-wins, mirroring `_syncCollection`.
    final localAt = st.localChangedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
    final peerAt = DateTime.fromMillisecondsSinceEpoch(peerSavedAtMs);
    if (!collection.mergeOnImport &&
        !peerAt.isAfter(localAt) &&
        st.lastSyncedHash != null) {
      // We are at least as new as the peer â€” decline to avoid clobbering a
      // local edit that hasn't propagated yet.
      return false;
    }

    final beforeImport = collection.mergeOnImport
        ? jsonEncode(await collection.export())
        : null;
    _importing = true;
    try {
      await collection.import(payload['data']);
    } finally {
      // The import re-triggers change streams; swallow them briefly so they
      // don't immediately fire off a fresh (lossy) push.
      Timer(const Duration(seconds: 2), () => _importing = false);
    }

    // Record as a local edit so it fans out to the cloud and other peers.
    final reExported = await collection.export();
    if (collection.mergeOnImport && jsonEncode(reExported) == beforeImport) {
      return false;
    }
    st.localChangedAt = DateTime.now();
    if (!collection.mergeOnImport) {
      st.lastSyncedHash = sha256
          .convert(utf8.encode(jsonEncode(reExported)))
          .toString();
    }
    await s.save();
    notifyListeners();
    return true;
  }
}

/// Lowercase-hex encoder (avoids pulling in a hex package).
String _hexEncode(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

/// Parsed GET /api/v1/ai/status response â€” see [SyncService.aiStatus].
class AiServerStatus {
  const AiServerStatus({
    required this.mistralConfigured,
    required this.googleConfigured,
    required this.fiveHourPct,
    required this.weeklyPct,
    required this.supportUsed,
    required this.supportLimit,
    required this.webSearchUsed,
    required this.webSearchLimit,
    this.modes = const {},
    this.modeWeights = const {},
    this.effortWeights = const {},
    this.modeVersions = const {},
    this.pictureConfigured = false,
    this.pictureWeeklyPct,
    this.pictureProConfigured = false,
    this.pictureProWeeklyPct,
    this.pictureImageInput = false,
    this.pictureProImageInput = false,
    this.transcribeEnabled = false,
    this.imageInputModes = const {},
    this.aiCheckUsed = 0,
    this.aiCheckLimit = 0,
    this.aiCheckExchangePct = 0,
    this.creditBalance = 0,
    this.promoModels = const [],
  });

  /// Purchased extra AI tokens still unspent. Used only once the plan's own
  /// budget is gone.
  final int creditBalance;

  /// Limited-time models the operator handed out that this account can
  /// pick right now. Empty when none is running.
  final List<AiPromoModel> promoModels;

  AiPromoModel? promoFor(String mode) {
    for (final promo in promoModels) {
      if (promo.mode == mode) return promo;
    }
    return null;
  }

  /// AI Detector reviews this plan includes per rolling week, and how many
  /// of them this account has used.
  final int aiCheckUsed;
  final int aiCheckLimit;

  /// Share of the weekly Luma AI limit one review costs once the included
  /// ones are used up.
  final int aiCheckExchangePct;

  int get aiCheckRemaining =>
      (aiCheckLimit - aiCheckUsed).clamp(0, aiCheckLimit);

  /// Whether the operator configured a shared Luma Support (Mistral) key.
  final bool mistralConfigured;

  /// Whether the operator configured a shared Luma AI (Google) key.
  final bool googleConfigured;

  /// Percent (0-100) of this user's rolling 5-hour Luma AI budget used.
  final int fiveHourPct;

  /// Percent (0-100) of this user's rolling weekly Luma AI budget used.
  final int weeklyPct;

  /// Luma Support messages used today, out of [supportLimit].
  final int supportUsed;
  final int supportLimit;

  /// Searches used this rolling week by the on-device Luma Assistant.
  final int webSearchUsed;
  final int webSearchLimit;
  final Map<String, AiModeUsage> modes;

  /// How fast each mode drains the one shared allowance, as a multiple of
  /// Aurora (1.0). The usage numbers in [modes] are the same for every mode.
  final Map<String, double> modeWeights;

  /// How much faster each Assistant effort level drains usage, as the
  /// server charges it. Empty from servers without effort levels.
  final Map<String, double> effortWeights;
  final Map<String, String> modeVersions;

  /// The allowance's current numbers: the shared usage every mode reports.
  AiModeUsage get shared => usageFor('normal');

  /// Whether the operator set up a model for the Assistant's picture mode.
  final bool pictureConfigured;
  final Map<String, bool> imageInputModes;

  /// Share of the weekly limit one picture costs on this plan; null when
  /// the plan can't make pictures.
  final double? pictureWeeklyPct;

  /// The same for the operator's pricier "Pro" picture model.
  final bool pictureProConfigured;
  final bool pictureImageInput;
  final bool pictureProImageInput;
  final double? pictureProWeeklyPct;

  /// Whether the operator has voice typing switched on (the Assistant
  /// tab's Transcription card), so the composer may offer its mic.
  final bool transcribeEnabled;

  AiModeUsage usageFor(String mode) =>
      modes[mode] ??
      AiModeUsage(fiveHourPct: fiveHourPct, weeklyPct: weeklyPct);

  int get supportRemaining =>
      (supportLimit - supportUsed).clamp(0, supportLimit);

  factory AiServerStatus.fromJson(Map<String, dynamic> json) {
    final usage = json['usage'] as Map<String, dynamic>? ?? const {};
    final picture = json['picture'] is Map ? json['picture'] as Map : const {};
    int intOf(Object? v, [int fallback = 0]) => v is num ? v.toInt() : fallback;
    final credits = json['credits'] is Map ? json['credits'] as Map : const {};
    return AiServerStatus(
      creditBalance: intOf(credits['balance']),
      promoModels: [
        if (json['promoModels'] case final List raw)
          for (final entry in raw)
            if (entry is Map) ?AiPromoModel.tryParse(entry),
      ],
      imageInputModes: {
        if (json['imageInputModes'] is Map)
          for (final entry in (json['imageInputModes'] as Map).entries)
            entry.key.toString(): entry.value == true,
      },
      transcribeEnabled:
          json['transcribe'] is Map &&
          (json['transcribe'] as Map)['enabled'] == true,
      pictureConfigured: picture['configured'] == true,
      pictureImageInput: picture['imageInput'] == true,
      pictureProImageInput: picture['proImageInput'] == true,
      pictureWeeklyPct: picture['weeklyPct'] is num
          ? (picture['weeklyPct'] as num).toDouble()
          : null,
      pictureProConfigured: picture['proConfigured'] == true,
      pictureProWeeklyPct: picture['proWeeklyPct'] is num
          ? (picture['proWeeklyPct'] as num).toDouble()
          : null,
      mistralConfigured: json['mistralConfigured'] == true,
      googleConfigured: json['googleConfigured'] == true,
      fiveHourPct: intOf(usage['fiveHourPct']),
      weeklyPct: intOf(usage['weeklyPct']),
      supportUsed: intOf(usage['supportUsed']),
      supportLimit: intOf(usage['supportLimit'], 15),
      webSearchUsed: intOf(usage['webSearchUsed']),
      webSearchLimit: intOf(usage['webSearchLimit']),
      aiCheckUsed: intOf(usage['aiCheckUsed']),
      aiCheckLimit: intOf(usage['aiCheckLimit']),
      aiCheckExchangePct: intOf(usage['aiCheckExchangePct']),
      modeVersions: {
        if (json['modeVersions'] case final Map rawVersions)
          for (final entry in rawVersions.entries)
            if (entry.key is String && entry.value is String)
              entry.key as String: entry.value as String,
      },
      modes: {
        if (usage['modes'] case final Map rawModes)
          for (final entry in rawModes.entries)
            if (entry.key is String && entry.value is Map)
              entry.key as String: AiModeUsage.fromJson(entry.value as Map),
      },
      modeWeights: {
        if (usage['modeWeights'] case final Map rawWeights)
          for (final entry in rawWeights.entries)
            if (entry.key is String && entry.value is num)
              entry.key as String: (entry.value as num).toDouble(),
      },
      effortWeights: {
        if (usage['effortWeights'] case final Map rawWeights)
          for (final entry in rawWeights.entries)
            if (entry.key is String && entry.value is num)
              entry.key as String: (entry.value as num).toDouble(),
      },
    );
  }
}

/// A limited-time Assistant model ("Luma Shooting Star"). The server owns
/// every number here: it counts the tokens from the provider's own usage
/// report, and this is only what it said last.
class AiPromoModel {
  const AiPromoModel({
    required this.id,
    required this.mode,
    required this.name,
    required this.endsAt,
    required this.tokensPerUser,
    required this.tokensUsed,
    required this.tokensRemaining,
    this.imageInput = false,
  });

  final String id;

  /// What is sent as the chat's `model`, and stored as the selected mode.
  final String mode;
  final String name;
  final DateTime endsAt;
  final int tokensPerUser;
  final int tokensUsed;
  final int tokensRemaining;
  final bool imageInput;

  double get usedFraction =>
      tokensPerUser <= 0 ? 1 : (tokensUsed / tokensPerUser).clamp(0, 1);

  static AiPromoModel? tryParse(Map json) {
    final id = json['id'];
    final mode = json['mode'];
    final name = json['name'];
    final endsAt = json['endsAtMs'];
    if (id is! String || mode is! String || name is! String || endsAt is! num) {
      return null;
    }
    int intOf(Object? v) => v is num ? v.toInt() : 0;
    return AiPromoModel(
      id: id,
      mode: mode,
      name: name,
      endsAt: DateTime.fromMillisecondsSinceEpoch(endsAt.toInt()),
      tokensPerUser: intOf(json['tokensPerUser']),
      tokensUsed: intOf(json['tokensUsed']),
      tokensRemaining: intOf(json['tokensRemaining']),
      imageInput: json['imageInput'] == true,
    );
  }
}

class AiModeUsage {
  const AiModeUsage({
    required this.fiveHourPct,
    required this.weeklyPct,
    this.fiveHourUsed = 0,
    this.fiveHourLimit = 0,
    this.weeklyUsed = 0,
    this.weeklyLimit = 0,
    this.fiveHourResetsAt,
    this.weeklyResetsAt,
  });

  /// When the 5-hour and weekly windows empty out again, from servers that
  /// report it. Null when the window is already empty or the server is older.
  final DateTime? fiveHourResetsAt;
  final DateTime? weeklyResetsAt;

  final int fiveHourPct;
  final int weeklyPct;
  final int fiveHourUsed;
  final int fiveHourLimit;
  final int weeklyUsed;
  final int weeklyLimit;

  factory AiModeUsage.fromJson(Map json) {
    int value(String key) => json[key] is num ? (json[key] as num).toInt() : 0;
    DateTime? time(String key) => json[key] is num
        ? DateTime.fromMillisecondsSinceEpoch((json[key] as num).toInt())
        : null;
    return AiModeUsage(
      fiveHourPct: value('fiveHourPct'),
      weeklyPct: value('weeklyPct'),
      fiveHourUsed: value('fiveHourUsed'),
      fiveHourLimit: value('fiveHourLimit'),
      weeklyUsed: value('weeklyUsed'),
      weeklyLimit: value('weeklyLimit'),
      fiveHourResetsAt: time('fiveHourResetsAt'),
      weeklyResetsAt: time('weeklyResetsAt'),
    );
  }
}

/// One browser sign-in in progress, from [SyncService.startOAuthSignIn] to
/// [SyncService.completeOAuthSignIn].
///
/// It owns the [SyncApi] the flow runs over. That client is adopted by
/// [SyncService] when the sign-in succeeds; on any other ending â€” cancelled,
/// timed out, the user backed out of the passphrase step â€” the caller must
/// [close] it so the socket does not outlive the attempt.
class OAuthSignInHandle {
  OAuthSignInHandle._({
    required this.api,
    required this.providerId,
    required this.ticket,
    required this.authUrl,
  });

  final SyncApi api;

  /// 'google' or 'github'.
  final String providerId;

  /// This attempt's private handle. Never travels through the browser, so
  /// seeing the provider URL is not enough to hijack the sign-in.
  final String ticket;

  /// The provider URL to open in the system browser.
  final String authUrl;

  bool _cancelled = false;
  bool _adopted = false;

  /// Stops [SyncService.waitForOAuthIdentity] at its next tick.
  void cancel() => _cancelled = true;

  /// Releases the client unless the service took it over on success.
  void close() {
    _cancelled = true;
    if (!_adopted) api.close();
  }
}

/// What [SyncService.resetPasswordWithCode] hands to the sign-in after it.
class _PendingReseal {
  const _PendingReseal({
    required this.serverUrl,
    required this.email,
    required this.oldKey,
    required this.recoveryKey,
  });

  final String serverUrl;
  final String email;
  final Uint8List oldKey;
  final Uint8List recoveryKey;
}

/// Top-level worker for [compute]: JSON-encodes and SHA-256 hashes a sync
/// snapshot off the UI thread so large collections do not stall rendering.
String _hashSnapshot(Object? data) =>
    sha256.convert(utf8.encode(jsonEncode(data))).toString();
