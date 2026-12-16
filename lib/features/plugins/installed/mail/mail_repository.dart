import 'dart:async';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../../../../storage/storage_guard.dart';
import 'data/mail_database.dart';
import 'enough_mail_transport.dart';
import 'mail_credentials.dart';
import 'mail_models.dart';
import 'mail_transport.dart';
import 'microsoft_mail_auth.dart';

/// Where an account stands on this device in this run of the app.
enum MailLockState {
  /// No login has been accepted by the provider since luma started. Nothing
  /// from the account — not even its cached mail — is shown.
  locked,

  /// A login is in flight.
  signingIn,

  /// The provider accepted the password during this run.
  unlocked,
}

/// Thrown when something asks for an account's mail before the provider has
/// accepted a login on this device.
class MailLockedException implements Exception {
  const MailLockedException();
}

/// Mail accounts, their cached mail, and the per-device sign-in lock.
///
/// The lock is the point of this class. An account's folders and messages
/// are only handed out once the mail provider itself has accepted a login
/// on this device during the current run of luma, so:
///  - a second device never sees anything until it signs in itself: the
///    account list, the password and the cache are local and never synced;
///  - revoking the app password at the provider locks every device at its
///    next start, cached mail included;
///  - a remembered password only saves typing. It is still checked with the
///    provider on every start before the mailbox opens.
class MailRepository extends ChangeNotifier {
  MailRepository(
    this._db, {
    this._credentials = const SecureMailCredentialStore(),
    MailTransportFactory? transports,
    MicrosoftMailAuth? microsoft,
  }) : microsoft = microsoft ?? MicrosoftMailAuth(),
       _transports = transports ?? EnoughMailTransport.new;

  /// Microsoft sign-in, used by the sign-in screen for Outlook accounts.
  final MicrosoftMailAuth microsoft;

  final MailDatabase _db;
  final MailCredentialStore _credentials;
  final MailTransportFactory _transports;

  final Map<String, MailLockState> _states = {};
  final Map<String, Object> _lastErrors = {};
  final Map<String, MailTransport> _open = {};
  final Map<String, String> _sessionPasswords = {};
  final Set<String> _remembered = {};
  final Map<String, Future<void>> _queues = {};
  Future<void>? _restoring;
  bool _disposed = false;

  static const pageSize = 50;

  MailLockState stateOf(String accountId) =>
      _states[accountId] ?? MailLockState.locked;

  bool isUnlocked(String accountId) =>
      stateOf(accountId) == MailLockState.unlocked;

  /// Why the last sign-in failed: a [MailAuthException] or a
  /// [MailConnectionException], or null.
  Object? lastErrorOf(String accountId) => _lastErrors[accountId];

  void _set(String accountId, MailLockState state, {Object? error}) {
    _states[accountId] = state;
    if (error == null) {
      _lastErrors.remove(accountId);
    } else {
      _lastErrors[accountId] = error;
    }
    if (!_disposed) notifyListeners();
  }

  Stream<List<MailAccount>> watchAccounts() => (_db.select(
    _db.mailAccounts,
  )..orderBy([(t) => OrderingTerm.asc(t.createdAt)])).watch();

  Future<List<MailAccount>> accounts() => (_db.select(
    _db.mailAccounts,
  )..orderBy([(t) => OrderingTerm.asc(t.createdAt)])).get();

  Future<MailAccount?> account(String id) => (_db.select(
    _db.mailAccounts,
  )..where((t) => t.id.equals(id))).getSingleOrNull();

  static MailServerSettings settingsOf(MailAccount a) => MailServerSettings(
    displayName: a.displayName,
    email: a.email,
    username: a.username,
    imapHost: a.imapHost,
    imapPort: a.imapPort,
    smtpHost: a.smtpHost,
    smtpPort: a.smtpPort,
    providerSavesSent: a.providerSavesSent,
    authKind: MailAuthKind.parse(a.authKind),
  );

  /// Signs in every account that has a remembered password. Each login is
  /// checked with the provider; an account whose password is refused, or
  /// whose server cannot be reached, stays locked.
  Future<void> restoreSessions() => _restoring ??= () async {
    for (final a in await accounts()) {
      if (stateOf(a.id) != MailLockState.locked) continue;
      final saved = await _readSaved(a.id);
      if (saved == null) continue;
      try {
        await _signIn(a, saved, remember: true);
      } catch (_) {}
    }
  }();

  Future<String?> _readSaved(String id) async {
    try {
      return await _credentials.read(id);
    } catch (_) {
      return null;
    }
  }

  Future<bool> hasRememberedPassword(String accountId) async =>
      await _readSaved(accountId) != null;

  /// Tries the remembered password again, e.g. once the network is back.
  Future<void> retryRemembered(String accountId) async {
    final a = await account(accountId);
    final saved = await _readSaved(accountId);
    if (a == null || saved == null) return;
    await _signIn(a, saved, remember: true);
  }

  /// Checks [settings] and [password] with the provider and, only once the
  /// login is accepted, saves the account and unlocks it.
  Future<MailAccount> addAccount(
    MailServerSettings settings,
    String password, {
    required bool remember,
  }) async {
    final transport = _transports(settings, password);
    try {
      await transport.connect();
    } catch (_) {
      await transport.close();
      rethrow;
    }
    final existing =
        await (_db.select(_db.mailAccounts)..where(
              (t) => t.email.equals(settings.email.trim().toLowerCase()),
            ))
            .getSingleOrNull();
    final id = existing?.id ?? _newId();
    final row = MailAccountsCompanion.insert(
      id: id,
      displayName: settings.displayName.trim().isEmpty
          ? settings.email.trim()
          : settings.displayName.trim(),
      email: settings.email.trim().toLowerCase(),
      username: settings.username.trim(),
      imapHost: settings.imapHost.trim(),
      imapPort: settings.imapPort,
      smtpHost: settings.smtpHost.trim(),
      smtpPort: settings.smtpPort,
      providerSavesSent: Value(settings.providerSavesSent),
      authKind: Value(settings.authKind.name),
      createdAt: existing?.createdAt ?? DateTime.now(),
    );
    await _db.into(_db.mailAccounts).insertOnConflictUpdate(row);
    await _rememberOrForget(id, _secretOf(transport, password), remember);
    await _open.remove(id)?.close();
    _open[id] = transport;
    _sessionPasswords[id] = _secretOf(transport, password);
    _set(id, MailLockState.unlocked);
    unawaited(_initialSync(id));
    return (await account(id))!;
  }

  /// Unlocks an account this device already knows, with a password the user
  /// just typed.
  Future<void> unlock(
    String accountId,
    String password, {
    required bool remember,
  }) async {
    final a = await account(accountId);
    if (a == null) return;
    await _signIn(a, password, remember: remember);
  }

  Future<void> _signIn(
    MailAccount a,
    String password, {
    required bool remember,
  }) async {
    _set(a.id, MailLockState.signingIn);
    final transport = _transports(settingsOf(a), password);
    try {
      await transport.connect();
    } on MailAuthException catch (e) {
      await transport.close();
      if (remember) await _forgetQuietly(a.id);
      _set(a.id, MailLockState.locked, error: e);
      rethrow;
    } catch (e) {
      await transport.close();
      _set(a.id, MailLockState.locked, error: e);
      rethrow;
    }
    await _rememberOrForget(a.id, _secretOf(transport, password), remember);
    await _open.remove(a.id)?.close();
    _open[a.id] = transport;
    _sessionPasswords[a.id] = _secretOf(transport, password);
    _set(a.id, MailLockState.unlocked);
    unawaited(_initialSync(a.id));
  }

  Future<void> _initialSync(String accountId) async {
    try {
      await refreshFolders(accountId);
      final inbox = await _folderWithRole(accountId, MailFolderRole.inbox);
      if (inbox != null) await refreshFolder(accountId, inbox.path);
    } catch (_) {}
  }

  static String _secretOf(MailTransport transport, String fallback) =>
      switch (transport) {
        MailSecretRotation rotating => rotating.currentSecret,
        _ => fallback,
      };

  /// Picks up a refresh token Microsoft replaced during [transport]'s last
  /// request, so the next start does not present a spent one.
  Future<void> _keepSecretCurrent(
    String accountId,
    MailTransport transport,
  ) async {
    if (transport is! MailSecretRotation) return;
    final current = (transport as MailSecretRotation).currentSecret;
    if (_sessionPasswords[accountId] == current) return;
    _sessionPasswords[accountId] = current;
    if (_remembered.contains(accountId)) {
      try {
        await _credentials.write(accountId, current);
      } catch (_) {}
    }
  }

  Future<void> _rememberOrForget(
    String accountId,
    String password,
    bool remember,
  ) async {
    if (remember) {
      _remembered.add(accountId);
      try {
        await _credentials.write(accountId, password);
      } catch (_) {}
    } else {
      await _forgetQuietly(accountId);
    }
  }

  Future<void> _forgetQuietly(String accountId) async {
    _remembered.remove(accountId);
    try {
      await _credentials.delete(accountId);
    } catch (_) {}
  }

  /// Locks the account again for this run without forgetting anything.
  Future<void> lock(String accountId) async {
    await _open.remove(accountId)?.close();
    _sessionPasswords.remove(accountId);
    _set(accountId, MailLockState.locked);
  }

  /// Removes the account from this device: its cached mail, its remembered
  /// password and its settings. The mailbox at the provider is untouched,
  /// and other devices keep their own sign-in.
  Future<void> removeAccount(String accountId) async {
    await lock(accountId);
    await _forgetQuietly(accountId);
    await _db.transaction(() async {
      await (_db.delete(
        _db.mailMessages,
      )..where((t) => t.accountId.equals(accountId))).go();
      await (_db.delete(
        _db.mailFolders,
      )..where((t) => t.accountId.equals(accountId))).go();
      await (_db.delete(
        _db.mailAccounts,
      )..where((t) => t.id.equals(accountId))).go();
    });
    _states.remove(accountId);
    _lastErrors.remove(accountId);
    StorageGuard.instance.scheduleRefresh();
    if (!_disposed) notifyListeners();
  }

  void _requireUnlocked(String accountId) {
    if (!isUnlocked(accountId)) throw const MailLockedException();
  }

  /// Runs [job] on the account's connection, one job at a time: an IMAP
  /// connection has one selected folder, so two jobs must not interleave.
  /// A dropped connection is reopened once with the session's password.
  Future<T> _run<T>(
    String accountId,
    Future<T> Function(MailTransport transport) job,
  ) {
    _requireUnlocked(accountId);
    final previous = _queues[accountId] ?? Future<void>.value();
    final completer = Completer<T>();
    final next = previous.then((_) async {
      try {
        completer.complete(await _attempt(accountId, job));
      } catch (e, s) {
        completer.completeError(e, s);
      }
    });
    _queues[accountId] = next;
    return completer.future;
  }

  Future<T> _attempt<T>(
    String accountId,
    Future<T> Function(MailTransport transport) job,
  ) async {
    _requireUnlocked(accountId);
    final transport = await _transportFor(accountId);
    try {
      final result = await job(transport);
      await _keepSecretCurrent(accountId, transport);
      return result;
    } on MailConnectionException {
      await transport.close();
      try {
        await transport.connect();
      } on MailAuthException catch (e) {
        await _forgetQuietly(accountId);
        await lock(accountId);
        _lastErrors[accountId] = e;
        rethrow;
      }
      final result = await job(transport);
      await _keepSecretCurrent(accountId, transport);
      return result;
    } on MailAuthException catch (e) {
      await _forgetQuietly(accountId);
      await lock(accountId);
      _lastErrors[accountId] = e;
      rethrow;
    }
  }

  Future<MailTransport> _transportFor(String accountId) async {
    final open = _open[accountId];
    if (open != null) return open;
    final a = await account(accountId);
    final password = _sessionPasswords[accountId];
    if (a == null || password == null) throw const MailLockedException();
    final transport = _transports(settingsOf(a), password);
    _open[accountId] = transport;
    return transport;
  }

  // ── Folders ────────────────────────────────────────────────────────────

  Stream<List<MailFolder>> watchFolders(String accountId) {
    final query = _db.select(_db.mailFolders)
      ..where((t) => t.accountId.equals(accountId));
    return query.watch().map(sortFolders);
  }

  static List<MailFolder> sortFolders(List<MailFolder> folders) {
    int rank(MailFolder f) => MailFolderRole.parse(f.role).index;
    return [...folders]..sort((a, b) {
      final byRole = rank(a).compareTo(rank(b));
      if (byRole != 0) return byRole;
      return a.path.toLowerCase().compareTo(b.path.toLowerCase());
    });
  }

  Future<MailFolder?> _folderWithRole(String accountId, MailFolderRole role) =>
      (_db.select(_db.mailFolders)
            ..where(
              (t) => t.accountId.equals(accountId) & t.role.equals(role.name),
            )
            ..limit(1))
          .getSingleOrNull();

  Future<MailFolder?> folderWithRole(String accountId, MailFolderRole role) {
    _requireUnlocked(accountId);
    return _folderWithRole(accountId, role);
  }

  Future<void> refreshFolders(String accountId) => _run(accountId, (t) async {
    final remote = await t.listFolders();
    final selectable = remote.where((f) => f.selectable).toList();
    final paths = {for (final f in selectable) f.path};
    await _db.transaction(() async {
      for (final f in selectable) {
        await _db
            .into(_db.mailFolders)
            .insert(
              MailFoldersCompanion.insert(
                accountId: accountId,
                path: f.path,
                name: f.name,
                role: f.role.name,
              ),
              onConflict: DoUpdate(
                (_) => MailFoldersCompanion(
                  name: Value(f.name),
                  role: Value(f.role.name),
                ),
              ),
            );
      }
      final gone =
          await (_db.select(_db.mailFolders)..where(
                (row) =>
                    row.accountId.equals(accountId) & row.path.isNotIn(paths),
              ))
              .get();
      for (final folder in gone) {
        await _dropFolder(accountId, folder.path);
      }
    });
  });

  Future<void> _dropFolder(String accountId, String path) async {
    await (_db.delete(_db.mailMessages)..where(
          (t) => t.accountId.equals(accountId) & t.folderPath.equals(path),
        ))
        .go();
    await (_db.delete(
      _db.mailFolders,
    )..where((t) => t.accountId.equals(accountId) & t.path.equals(path))).go();
  }

  // ── Messages ───────────────────────────────────────────────────────────

  Stream<List<MailMessageSummary>> watchMessages(
    String accountId,
    String folderPath,
  ) {
    final query = _db.select(_db.mailMessages)
      ..where(
        (t) => t.accountId.equals(accountId) & t.folderPath.equals(folderPath),
      )
      ..orderBy([
        (t) => OrderingTerm.desc(t.date),
        (t) => OrderingTerm.desc(t.uid),
      ]);
    return query.watch().map((rows) => [for (final r in rows) _summary(r)]);
  }

  static MailMessageSummary _summary(MailMessage r) {
    final replyTo = MailContact.decodeList(r.replyTo);
    return MailMessageSummary(
      accountId: r.accountId,
      folderPath: r.folderPath,
      uid: r.uid,
      subject: r.subject,
      from: MailContact(r.fromName, r.fromEmail),
      to: MailContact.decodeList(r.toAddresses),
      cc: MailContact.decodeList(r.ccAddresses),
      replyTo: replyTo.isEmpty ? null : replyTo.first,
      date: r.date,
      seen: r.seen,
      flagged: r.flagged,
      answered: r.answered,
      hasAttachments: r.hasAttachments,
      messageId: r.messageId,
      references: r.references,
    );
  }

  /// Pulls the newest [pageSize] headers of a folder and reconciles the
  /// cache with them: new mail is added, flags are updated, and anything in
  /// that window the server no longer has is dropped.
  Future<void> refreshFolder(String accountId, String folderPath) => _run(
    accountId,
    (t) async {
      final snap = await t.fetchLatest(folderPath, count: pageSize);
      await _db.transaction(() async {
        final folder =
            await (_db.select(_db.mailFolders)..where(
                  (f) =>
                      f.accountId.equals(accountId) & f.path.equals(folderPath),
                ))
                .getSingleOrNull();
        if (folder != null &&
            folder.uidValidity != null &&
            snap.uidValidity != null &&
            folder.uidValidity != snap.uidValidity) {
          await (_db.delete(_db.mailMessages)..where(
                (m) =>
                    m.accountId.equals(accountId) &
                    m.folderPath.equals(folderPath),
              ))
              .go();
        }
        await (_db.update(_db.mailFolders)..where(
              (f) => f.accountId.equals(accountId) & f.path.equals(folderPath),
            ))
            .write(
              MailFoldersCompanion(
                total: Value(snap.total),
                unread: Value(snap.unread),
                uidValidity: Value(snap.uidValidity),
              ),
            );
        await _upsertHeaders(accountId, folderPath, snap.headers);
        final remoteUids = {for (final h in snap.headers) h.uid};
        if (snap.total == 0) {
          await (_db.delete(_db.mailMessages)..where(
                (m) =>
                    m.accountId.equals(accountId) &
                    m.folderPath.equals(folderPath),
              ))
              .go();
        } else if (remoteUids.isNotEmpty) {
          final lowest = remoteUids.reduce(min);
          await (_db.delete(_db.mailMessages)..where(
                (m) =>
                    m.accountId.equals(accountId) &
                    m.folderPath.equals(folderPath) &
                    m.uid.isBiggerOrEqualValue(lowest) &
                    m.uid.isNotIn(remoteUids),
              ))
              .go();
        }
      });
    },
  );

  /// Fetches the page of headers older than what is cached. Returns false
  /// when there is nothing older.
  Future<bool> loadOlder(String accountId, String folderPath) =>
      _run(accountId, (t) async {
        final oldest =
            await (_db.selectOnly(_db.mailMessages)
                  ..addColumns([_db.mailMessages.uid.min()])
                  ..where(
                    _db.mailMessages.accountId.equals(accountId) &
                        _db.mailMessages.folderPath.equals(folderPath),
                  ))
                .map((row) => row.read(_db.mailMessages.uid.min()))
                .getSingleOrNull();
        if (oldest == null || oldest <= 1) return false;
        final headers = await t.fetchOlder(folderPath, oldest, count: pageSize);
        await _upsertHeaders(accountId, folderPath, headers);
        return headers.isNotEmpty;
      });

  /// Asks the provider for mail matching the words and limits given, newest
  /// first. The results are not cached: the cache holds an unbroken run of
  /// the newest mail, and old finds would leave holes in it.
  Future<List<MailMessageSummary>> search(
    String accountId, {
    String? text,
    bool unreadOnly = false,
    DateTime? since,
    MailFolderRole role = MailFolderRole.inbox,
    int count = 20,
  }) async {
    _requireUnlocked(accountId);
    var folder = await _folderWithRole(accountId, role);
    if (folder == null) {
      await refreshFolders(accountId);
      folder = await _folderWithRole(accountId, role);
    }
    final path = folder?.path;
    if (path == null) return const [];
    final headers = await _run(
      accountId,
      (t) => t.search(
        path,
        text: text,
        unreadOnly: unreadOnly,
        since: since,
        count: count,
      ),
    );
    return [
      for (final h in headers)
        MailMessageSummary(
          accountId: accountId,
          folderPath: path,
          uid: h.uid,
          subject: h.subject,
          from: h.from,
          to: h.to,
          cc: h.cc,
          replyTo: h.replyTo,
          date: h.date,
          seen: h.seen,
          flagged: h.flagged,
          answered: h.answered,
          hasAttachments: h.hasAttachments,
          messageId: h.messageId,
          references: h.references,
        ),
    ]..sort((a, b) => b.date.compareTo(a.date));
  }

  /// A message's content without marking it read, for the Assistant: what it
  /// looked at, the user still has to read.
  Future<MailBody> readQuietly(
    String accountId,
    String folderPath,
    int uid,
  ) async {
    final remote = await _run(accountId, (t) => t.fetchBody(folderPath, uid));
    return MailBody(
      html: remote.html,
      text: remote.text,
      attachments: remote.attachments,
    );
  }

  Future<void> _upsertHeaders(
    String accountId,
    String folderPath,
    List<RemoteHeader> headers,
  ) async {
    for (final h in headers) {
      await _db
          .into(_db.mailMessages)
          .insert(
            MailMessagesCompanion.insert(
              accountId: accountId,
              folderPath: folderPath,
              uid: h.uid,
              messageId: Value(h.messageId),
              references: Value(h.references),
              subject: h.subject,
              fromName: h.from.name,
              fromEmail: h.from.email,
              replyTo: Value(
                h.replyTo == null ? null : MailContact.encodeList([h.replyTo!]),
              ),
              toAddresses: MailContact.encodeList(h.to),
              ccAddresses: MailContact.encodeList(h.cc),
              date: h.date,
              seen: h.seen,
              flagged: h.flagged,
              answered: h.answered,
              hasAttachments: h.hasAttachments,
              size: Value(h.size),
            ),
            onConflict: DoUpdate(
              (_) => MailMessagesCompanion(
                seen: Value(h.seen),
                flagged: Value(h.flagged),
                answered: Value(h.answered),
              ),
            ),
          );
    }
  }

  Future<MailMessage?> _row(MailMessageSummary m) =>
      (_db.select(_db.mailMessages)..where(
            (t) =>
                t.accountId.equals(m.accountId) &
                t.folderPath.equals(m.folderPath) &
                t.uid.equals(m.uid),
          ))
          .getSingleOrNull();

  Future<void> _updateRow(MailMessageSummary m, MailMessagesCompanion values) =>
      (_db.update(_db.mailMessages)..where(
            (t) =>
                t.accountId.equals(m.accountId) &
                t.folderPath.equals(m.folderPath) &
                t.uid.equals(m.uid),
          ))
          .write(values);

  /// The message's content, from the cache or the server. Opening an unread
  /// message marks it read, here and at the provider.
  Future<({MailBody body, Map<String, String> inlineImages})> openMessage(
    MailMessageSummary m,
  ) async {
    _requireUnlocked(m.accountId);
    final cached = await _row(m);
    MailBody body;
    var inline = const <String, String>{};
    if (cached != null && cached.bodyLoaded) {
      body = MailBody(
        html: cached.bodyHtml,
        text: cached.bodyText,
        attachments: MailAttachment.decodeList(cached.attachmentsJson),
      );
      inline = _inlineCache[m.key] ?? const {};
      if (cached.bodyHtml != null &&
          cached.bodyHtml!.toLowerCase().contains('cid:') &&
          inline.isEmpty) {
        final remote = await _run(
          m.accountId,
          (t) => t.fetchBody(m.folderPath, m.uid),
        );
        inline = remote.inlineImages;
        _rememberInline(m.key, inline);
      }
    } else {
      final remote = await _run(
        m.accountId,
        (t) => t.fetchBody(m.folderPath, m.uid),
      );
      body = MailBody(
        html: remote.html,
        text: remote.text,
        attachments: remote.attachments,
      );
      inline = remote.inlineImages;
      _rememberInline(m.key, inline);
      await _updateRow(
        m,
        MailMessagesCompanion(
          bodyHtml: Value(remote.html),
          bodyText: Value(remote.text),
          attachmentsJson: Value(MailAttachment.encodeList(remote.attachments)),
          bodyLoaded: const Value(true),
        ),
      );
      StorageGuard.instance.scheduleRefresh();
    }
    if (!m.seen) unawaited(setSeen(m, true).catchError((_) {}));
    return (body: body, inlineImages: inline);
  }

  /// Inline pictures are kept in memory only, for the last few messages, so
  /// the database does not fill up with every newsletter's artwork.
  final Map<String, Map<String, String>> _inlineCache = {};

  void _rememberInline(String key, Map<String, String> images) {
    if (images.isEmpty) return;
    _inlineCache.remove(key);
    _inlineCache[key] = images;
    while (_inlineCache.length > 8) {
      _inlineCache.remove(_inlineCache.keys.first);
    }
  }

  Future<void> setSeen(MailMessageSummary m, bool seen) async {
    await _updateRow(m, MailMessagesCompanion(seen: Value(seen)));
    await _adjustUnread(m, seen ? -1 : 1);
    await _run(
      m.accountId,
      (t) => t.setFlags(m.folderPath, [m.uid], seen: seen),
    );
  }

  Future<void> _adjustUnread(MailMessageSummary m, int delta) async {
    final folder =
        await (_db.select(_db.mailFolders)..where(
              (f) =>
                  f.accountId.equals(m.accountId) & f.path.equals(m.folderPath),
            ))
            .getSingleOrNull();
    if (folder == null) return;
    final next = max(0, folder.unread + delta);
    await (_db.update(_db.mailFolders)..where(
          (f) => f.accountId.equals(m.accountId) & f.path.equals(m.folderPath),
        ))
        .write(MailFoldersCompanion(unread: Value(next)));
  }

  Future<void> setFlagged(MailMessageSummary m, bool flagged) async {
    await _updateRow(m, MailMessagesCompanion(flagged: Value(flagged)));
    await _run(
      m.accountId,
      (t) => t.setFlags(m.folderPath, [m.uid], flagged: flagged),
    );
  }

  /// Moves the message to Trash, or deletes it for good when it is already
  /// there (or the account has no Trash folder).
  Future<void> delete(MailMessageSummary m) async {
    _requireUnlocked(m.accountId);
    final trash = await _folderWithRole(m.accountId, MailFolderRole.trash);
    await _run(m.accountId, (t) async {
      if (trash != null && trash.path != m.folderPath) {
        await t.move(m.folderPath, [m.uid], trash.path);
      } else {
        await t.deletePermanently(m.folderPath, [m.uid]);
      }
    });
    if (!m.seen) await _adjustUnread(m, -1);
    await (_db.delete(_db.mailMessages)..where(
          (t) =>
              t.accountId.equals(m.accountId) &
              t.folderPath.equals(m.folderPath) &
              t.uid.equals(m.uid),
        ))
        .go();
  }

  Future<Uint8List> downloadAttachment(
    MailMessageSummary m,
    MailAttachment attachment,
  ) => _run(
    m.accountId,
    (t) => t.fetchAttachment(m.folderPath, m.uid, attachment.fetchId),
  );

  Future<void> send(String accountId, OutgoingMail mail) async {
    final a = await account(accountId);
    if (a == null) throw const MailLockedException();
    final sent = a.providerSavesSent
        ? null
        : await _folderWithRole(accountId, MailFolderRole.sent);
    await _run(
      accountId,
      (t) => t.send(
        mail,
        from: MailContact(a.displayName, a.email),
        sentFolderPath: sent?.path,
      ),
    );
    final original = mail.replyingTo;
    if (original != null) {
      await _updateRow(
        original,
        MailMessagesCompanion(answered: const Value(true)),
      );
      try {
        await _run(
          accountId,
          (t) =>
              t.setFlags(original.folderPath, [original.uid], answered: true),
        );
      } catch (_) {}
    }
  }

  // ── Trusted senders ────────────────────────────────────────────────────

  Future<bool> isTrustedSender(String email) async {
    final row = await (_db.select(
      _db.mailTrustedSenders,
    )..where((t) => t.email.equals(email.toLowerCase()))).getSingleOrNull();
    return row != null;
  }

  Future<void> trustSender(String email) => _db
      .into(_db.mailTrustedSenders)
      .insertOnConflictUpdate(
        MailTrustedSendersCompanion.insert(email: email.toLowerCase()),
      );

  static String _newId() {
    final rand = Random.secure();
    final bytes = List<int>.generate(12, (_) => rand.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final t in _open.values) {
      unawaited(t.close());
    }
    _open.clear();
    _sessionPasswords.clear();
    _remembered.clear();
    super.dispose();
  }
}
