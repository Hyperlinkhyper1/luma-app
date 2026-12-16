import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:luma/features/plugins/installed/mail/data/mail_database.dart';
import 'package:luma/features/plugins/installed/mail/mail_credentials.dart';
import 'package:luma/features/plugins/installed/mail/mail_models.dart';
import 'package:luma/features/plugins/installed/mail/mail_repository.dart';
import 'package:luma/features/plugins/installed/mail/mail_transport.dart';
import 'package:luma/storage/storage_guard.dart';

class _MemoryCredentials implements MailCredentialStore {
  final Map<String, String> saved = {};

  @override
  Future<void> delete(String accountId) async => saved.remove(accountId);

  @override
  Future<String?> read(String accountId) async => saved[accountId];

  @override
  Future<void> write(String accountId, String password) async =>
      saved[accountId] = password;
}

/// A mail server in memory. [password] is what it accepts; flip [online] to
/// pretend the network is down.
class _FakeServer {
  String password = 'app-password';
  bool online = true;
  int uidValidity = 1;
  final Map<String, List<RemoteHeader>> folders = {
    'INBOX': [],
    'Sent': [],
    'Trash': [],
  };
  final List<OutgoingMail> sent = [];
  final List<String> sentCopies = [];
  int connects = 0;

  /// Bumped to drop every open session, like a server restart would.
  int epoch = 0;

  RemoteHeader header(int uid, {bool seen = false, String subject = 's'}) =>
      RemoteHeader(
        uid: uid,
        subject: '$subject $uid',
        from: const MailContact('Ann', 'ann@example.com'),
        to: const [MailContact('', 'me@example.com')],
        cc: const [],
        date: DateTime(2026, 12, 1).add(Duration(minutes: uid)),
        seen: seen,
        flagged: false,
        answered: false,
        hasAttachments: false,
        messageId: '<m$uid@example.com>',
      );
}

class _FakeTransport implements MailTransport {
  _FakeTransport(this.server, this.password);

  final _FakeServer server;
  final String password;
  bool connected = false;
  int _epoch = -1;

  void _check() {
    if (!server.online) throw const MailConnectionException('offline');
    if (!connected || _epoch != server.epoch) {
      throw const MailConnectionException('not connected');
    }
  }

  @override
  Future<void> connect() async {
    server.connects++;
    if (!server.online) throw const MailConnectionException('offline');
    if (password != server.password) throw const MailAuthException('nope');
    connected = true;
    _epoch = server.epoch;
  }

  @override
  Future<void> close() async => connected = false;

  @override
  Future<List<RemoteFolder>> listFolders() async {
    _check();
    return [
      const RemoteFolder(
        path: 'INBOX',
        name: 'INBOX',
        role: MailFolderRole.inbox,
      ),
      const RemoteFolder(path: 'Sent', name: 'Sent', role: MailFolderRole.sent),
      const RemoteFolder(
        path: 'Trash',
        name: 'Trash',
        role: MailFolderRole.trash,
      ),
      const RemoteFolder(
        path: '[Gmail]',
        name: '[Gmail]',
        role: MailFolderRole.other,
        selectable: false,
      ),
    ];
  }

  @override
  Future<FolderSnapshot> fetchLatest(String path, {int count = 50}) async {
    _check();
    final all = [...server.folders[path]!]..sort((a, b) => a.uid - b.uid);
    final page = all.sublist(all.length > count ? all.length - count : 0);
    return FolderSnapshot(
      uidValidity: server.uidValidity,
      total: all.length,
      unread: all.where((h) => !h.seen).length,
      headers: page,
    );
  }

  @override
  Future<List<RemoteHeader>> fetchOlder(
    String path,
    int beforeUid, {
    int count = 50,
  }) async {
    _check();
    final older = server.folders[path]!.where((h) => h.uid < beforeUid).toList()
      ..sort((a, b) => a.uid - b.uid);
    return older.sublist(older.length > count ? older.length - count : 0);
  }

  @override
  Future<List<RemoteHeader>> search(
    String path, {
    String? text,
    bool unreadOnly = false,
    DateTime? since,
    int count = 20,
  }) async {
    _check();
    final found = [
      for (final h in server.folders[path]!)
        if (text == null || h.subject.toLowerCase().contains(text.toLowerCase()))
          if (!unreadOnly || !h.seen)
            if (since == null || !h.date.isBefore(since)) h,
    ];
    return found.sublist(found.length > count ? found.length - count : 0);
  }

  @override
  Future<RemoteBody> fetchBody(String path, int uid) async {
    _check();
    return RemoteBody(
      html: '<p>Body $uid</p>',
      text: 'Body $uid',
      attachments: const [
        MailAttachment(
          fetchId: '2',
          fileName: 'invoice.pdf',
          mimeType: 'application/pdf',
          size: 10,
        ),
      ],
    );
  }

  @override
  Future<Uint8List> fetchAttachment(
    String path,
    int uid,
    String fetchId,
  ) async {
    _check();
    return Uint8List.fromList([1, 2, 3]);
  }

  @override
  Future<void> setFlags(
    String path,
    List<int> uids, {
    bool? seen,
    bool? flagged,
    bool? answered,
  }) async {
    _check();
    final list = server.folders[path]!;
    for (var i = 0; i < list.length; i++) {
      final h = list[i];
      if (!uids.contains(h.uid)) continue;
      list[i] = RemoteHeader(
        uid: h.uid,
        subject: h.subject,
        from: h.from,
        to: h.to,
        cc: h.cc,
        date: h.date,
        seen: seen ?? h.seen,
        flagged: flagged ?? h.flagged,
        answered: answered ?? h.answered,
        hasAttachments: h.hasAttachments,
        messageId: h.messageId,
      );
    }
  }

  @override
  Future<void> move(String path, List<int> uids, String targetPath) async {
    _check();
    final moving = server.folders[path]!.where((h) => uids.contains(h.uid));
    server.folders[targetPath]!.addAll(moving);
    server.folders[path]!.removeWhere((h) => uids.contains(h.uid));
  }

  @override
  Future<void> deletePermanently(String path, List<int> uids) async {
    _check();
    server.folders[path]!.removeWhere((h) => uids.contains(h.uid));
  }

  @override
  Future<void> send(
    OutgoingMail mail, {
    required MailContact from,
    String? sentFolderPath,
  }) async {
    _check();
    server.sent.add(mail);
    if (sentFolderPath != null) server.sentCopies.add(sentFolderPath);
  }
}

/// Microsoft-style: every accepted refresh token is spent and replaced.
class _RotatingTransport extends _FakeTransport implements MailSecretRotation {
  _RotatingTransport(super.server, super.password) : currentSecret = password;

  @override
  String currentSecret;

  @override
  Future<void> connect() async {
    server.connects++;
    if (!server.online) throw const MailConnectionException("offline");
    if (currentSecret != server.password) throw const MailAuthException();
    final next = "rt${server.connects}";
    server.password = next;
    currentSecret = next;
    connected = true;
    _epoch = server.epoch;
  }

  @override
  String get password => currentSecret;
}

const _settings = MailServerSettings(
  displayName: 'Me',
  email: 'Me@Example.com',
  username: 'me@example.com',
  imapHost: 'imap.example.com',
  imapPort: 993,
  smtpHost: 'smtp.example.com',
  smtpPort: 465,
);

void main() {
  setUpAll(() => StorageGuardService.instance = StorageGuardService());
  tearDownAll(() => StorageGuardService.instance.dispose());

  late MailDatabase db;
  late _FakeServer server;
  late _MemoryCredentials credentials;
  late MailRepository repo;

  MailRepository newRepo() => MailRepository(
    db,
    credentials: credentials,
    transports: (settings, password) => _FakeTransport(server, password),
  );

  setUp(() {
    db = MailDatabase(NativeDatabase.memory());
    server = _FakeServer();
    credentials = _MemoryCredentials();
    repo = newRepo();
  });

  tearDown(() async {
    repo.dispose();
    await db.close();
  });

  Future<String> signedIn({bool remember = true}) async {
    final a = await repo.addAccount(
      _settings,
      'app-password',
      remember: remember,
    );
    await repo.refreshFolders(a.id);
    return a.id;
  }

  group('signing in', () {
    test('a wrong password saves nothing', () async {
      await expectLater(
        repo.addAccount(_settings, 'wrong', remember: true),
        throwsA(isA<MailAuthException>()),
      );
      expect(await repo.accounts(), isEmpty);
      expect(credentials.saved, isEmpty);
    });

    test('an unreachable server saves nothing', () async {
      server.online = false;
      await expectLater(
        repo.addAccount(_settings, 'app-password', remember: true),
        throwsA(isA<MailConnectionException>()),
      );
      expect(await repo.accounts(), isEmpty);
    });

    test('an accepted login saves the account and unlocks it', () async {
      final id = await signedIn();
      final a = (await repo.account(id))!;
      expect(a.email, 'me@example.com');
      expect(repo.isUnlocked(id), isTrue);
      expect(credentials.saved[id], 'app-password');
    });

    test('the password never lands in the database', () async {
      await signedIn();
      final rows = await db.select(db.mailAccounts).get();
      expect(rows.single.toString(), isNot(contains('app-password')));
    });

    test('without remember the password is kept only in memory', () async {
      final id = await signedIn(remember: false);
      expect(credentials.saved, isEmpty);
      expect(repo.isUnlocked(id), isTrue);
    });

    test('signing in again with the same address reuses the account', () async {
      final first = await signedIn();
      final second = await repo.addAccount(
        _settings,
        'app-password',
        remember: true,
      );
      expect(second.id, first);
      expect(await repo.accounts(), hasLength(1));
    });
  });

  group('the per-device lock', () {
    test('a fresh start is locked until the provider accepts again', () async {
      final id = await signedIn();
      repo.dispose();
      repo = newRepo();
      expect(repo.isUnlocked(id), isFalse);
      expect(
        () => repo.refreshFolder(id, 'INBOX'),
        throwsA(isA<MailLockedException>()),
      );

      await repo.restoreSessions();
      expect(repo.isUnlocked(id), isTrue);
    });

    test('a device with no remembered password stays locked', () async {
      final id = await signedIn(remember: false);
      repo.dispose();
      repo = newRepo();
      await repo.restoreSessions();
      expect(repo.isUnlocked(id), isFalse);
      expect(repo.stateOf(id), MailLockState.locked);
    });

    test('a revoked password locks the device and forgets it', () async {
      final id = await signedIn();
      server.password = 'revoked-and-replaced';
      repo.dispose();
      repo = newRepo();
      await repo.restoreSessions();
      expect(repo.isUnlocked(id), isFalse);
      expect(repo.lastErrorOf(id), isA<MailAuthException>());
      expect(credentials.saved.containsKey(id), isFalse);
    });

    test('offline at start stays locked but keeps the password', () async {
      final id = await signedIn();
      server.online = false;
      repo.dispose();
      repo = newRepo();
      await repo.restoreSessions();
      expect(repo.isUnlocked(id), isFalse);
      expect(repo.lastErrorOf(id), isA<MailConnectionException>());
      expect(credentials.saved[id], 'app-password');

      server.online = true;
      await repo.retryRemembered(id);
      expect(repo.isUnlocked(id), isTrue);
    });

    test('unlocking by hand with a typed password', () async {
      final id = await signedIn(remember: false);
      repo.dispose();
      repo = newRepo();
      await expectLater(
        repo.unlock(id, 'nope', remember: false),
        throwsA(isA<MailAuthException>()),
      );
      expect(repo.isUnlocked(id), isFalse);
      await repo.unlock(id, 'app-password', remember: false);
      expect(repo.isUnlocked(id), isTrue);
    });

    test('a password revoked mid-session locks on the next request', () async {
      final id = await signedIn();
      server.folders['INBOX']!.add(server.header(1));
      await repo.refreshFolder(id, 'INBOX');
      server.password = 'changed';
      server.epoch++;
      await expectLater(
        repo.refreshFolder(id, 'INBOX'),
        throwsA(isA<MailAuthException>()),
      );
      expect(credentials.saved.containsKey(id), isFalse);
      expect(repo.isUnlocked(id), isFalse);
    });

    test('lock hides the account again for this run', () async {
      final id = await signedIn();
      await repo.lock(id);
      expect(repo.isUnlocked(id), isFalse);
      expect(
        () => repo.folderWithRole(id, MailFolderRole.inbox),
        throwsA(isA<MailLockedException>()),
      );
    });

    test('removing the account wipes cache and password', () async {
      final id = await signedIn();
      server.folders['INBOX']!.add(server.header(1));
      await repo.refreshFolder(id, 'INBOX');
      await repo.removeAccount(id);
      expect(await repo.accounts(), isEmpty);
      expect(await db.select(db.mailMessages).get(), isEmpty);
      expect(await db.select(db.mailFolders).get(), isEmpty);
      expect(credentials.saved, isEmpty);
    });
  });

  group('folders and messages', () {
    test('folders are stored by role, unselectable ones skipped', () async {
      final id = await signedIn();
      final folders = await repo.watchFolders(id).first;
      expect(folders.map((f) => f.path), ['INBOX', 'Sent', 'Trash']);
    });

    test('refresh adds new mail and drops what the server expunged', () async {
      final id = await signedIn();
      server.folders['INBOX']!.addAll([
        server.header(1),
        server.header(2),
        server.header(3),
      ]);
      await repo.refreshFolder(id, 'INBOX');
      expect((await repo.watchMessages(id, 'INBOX').first).length, 3);

      server.folders['INBOX']!.removeWhere((h) => h.uid == 2);
      server.folders['INBOX']!.add(server.header(4));
      await repo.refreshFolder(id, 'INBOX');
      final uids = (await repo.watchMessages(id, 'INBOX').first).map(
        (m) => m.uid,
      );
      expect(uids, [4, 3, 1]);
    });

    test('a changed UIDVALIDITY throws the stale cache away', () async {
      final id = await signedIn();
      server.folders['INBOX']!.add(server.header(7));
      await repo.refreshFolder(id, 'INBOX');
      server.uidValidity = 2;
      server.folders['INBOX']!
        ..clear()
        ..add(server.header(1));
      await repo.refreshFolder(id, 'INBOX');
      final uids = (await repo.watchMessages(id, 'INBOX').first).map(
        (m) => m.uid,
      );
      expect(uids, [1]);
    });

    test('older pages load until the folder is exhausted', () async {
      final id = await signedIn();
      for (var uid = 1; uid <= 120; uid++) {
        server.folders['INBOX']!.add(server.header(uid, seen: true));
      }
      await repo.refreshFolder(id, 'INBOX');
      expect((await repo.watchMessages(id, 'INBOX').first).length, 50);
      expect(await repo.loadOlder(id, 'INBOX'), isTrue);
      expect(await repo.loadOlder(id, 'INBOX'), isTrue);
      expect((await repo.watchMessages(id, 'INBOX').first).length, 120);
      expect(await repo.loadOlder(id, 'INBOX'), isFalse);
    });

    test('opening a message caches the body and marks it read', () async {
      final id = await signedIn();
      server.folders['INBOX']!.add(server.header(5));
      await repo.refreshFolder(id, 'INBOX');
      final m = (await repo.watchMessages(id, 'INBOX').first).single;

      final opened = await repo.openMessage(m);
      expect(opened.body.text, 'Body 5');
      expect(opened.body.attachments.single.fileName, 'invoice.pdf');

      await Future<void>.delayed(Duration.zero);
      final after = (await repo.watchMessages(id, 'INBOX').first).single;
      expect(after.seen, isTrue);
      expect(server.folders['INBOX']!.single.seen, isTrue);

      server.online = false;
      final again = await repo.openMessage(after);
      expect(again.body.html, '<p>Body 5</p>');
    });

    test('delete moves to Trash, and from Trash deletes for good', () async {
      final id = await signedIn();
      server.folders['INBOX']!.add(server.header(9, seen: true));
      await repo.refreshFolder(id, 'INBOX');
      final m = (await repo.watchMessages(id, 'INBOX').first).single;
      await repo.delete(m);
      expect(server.folders['INBOX'], isEmpty);
      expect(server.folders['Trash']!.single.uid, 9);
      expect(await repo.watchMessages(id, 'INBOX').first, isEmpty);

      await repo.refreshFolder(id, 'Trash');
      final trashed = (await repo.watchMessages(id, 'Trash').first).single;
      await repo.delete(trashed);
      expect(server.folders['Trash'], isEmpty);
    });

    test('sending files a copy in Sent unless the provider does', () async {
      final id = await signedIn();
      await repo.send(
        id,
        const OutgoingMail(
          to: [MailContact('', 'bob@example.com')],
          subject: 'Hi',
          text: 'Hello',
        ),
      );
      expect(server.sent.single.subject, 'Hi');
      expect(server.sentCopies, ['Sent']);

      final gmail = await repo.addAccount(
        const MailServerSettings(
          displayName: 'G',
          email: 'g@gmail.com',
          username: 'g@gmail.com',
          imapHost: 'imap.gmail.com',
          imapPort: 993,
          smtpHost: 'smtp.gmail.com',
          smtpPort: 465,
          providerSavesSent: true,
        ),
        'app-password',
        remember: false,
      );
      await repo.refreshFolders(gmail.id);
      await repo.send(
        gmail.id,
        const OutgoingMail(
          to: [MailContact('', 'bob@example.com')],
          subject: 'Hi again',
          text: 'Hello',
        ),
      );
      expect(server.sentCopies, ['Sent']);
    });

    test('replying marks the original as answered', () async {
      final id = await signedIn();
      server.folders['INBOX']!.add(server.header(3, seen: true));
      await repo.refreshFolder(id, 'INBOX');
      final m = (await repo.watchMessages(id, 'INBOX').first).single;
      await repo.send(
        id,
        OutgoingMail(
          to: [m.from],
          subject: 'Re: ${m.subject}',
          text: 'Thanks',
          inReplyTo: m.messageId,
          replyingTo: m,
        ),
      );
      expect(
        (await repo.watchMessages(id, 'INBOX').first).single.answered,
        isTrue,
      );
      expect(server.folders['INBOX']!.single.answered, isTrue);
    });
  });

  test('trusted senders are matched case-insensitively', () async {
    expect(await repo.isTrustedSender('News@Shop.com'), isFalse);
    await repo.trustSender('News@Shop.com');
    expect(await repo.isTrustedSender('news@shop.com'), isTrue);
  });

  group("Microsoft accounts", () {
    MailRepository rotatingRepo() => MailRepository(
      db,
      credentials: credentials,
      transports: (settings, secret) {
        expect(settings.authKind, MailAuthKind.microsoft);
        return _RotatingTransport(server, secret);
      },
    );

    final outlook = MailServerSettings.microsoft(
      displayName: "Me",
      email: "me@outlook.com",
    );

    test("the account remembers it signs in with Microsoft", () async {
      server.password = "rt-initial";
      repo.dispose();
      repo = rotatingRepo();
      final a = await repo.addAccount(outlook, "rt-initial", remember: true);
      expect(a.authKind, "microsoft");
      expect(a.imapHost, "outlook.office365.com");
      expect(a.smtpPort, 587);
      expect(MailRepository.settingsOf(a).authKind, MailAuthKind.microsoft);
    });

    test("a replaced refresh token is what gets stored", () async {
      server.password = "rt-initial";
      repo.dispose();
      repo = rotatingRepo();
      final a = await repo.addAccount(outlook, "rt-initial", remember: true);
      expect(credentials.saved[a.id], server.password);
      expect(credentials.saved[a.id], isNot("rt-initial"));

      repo.dispose();
      repo = rotatingRepo();
      await repo.restoreSessions();
      expect(repo.isUnlocked(a.id), isTrue);
      expect(credentials.saved[a.id], server.password);
    });

    test("a token replaced on reconnect is stored too", () async {
      server.password = "rt-initial";
      repo.dispose();
      repo = rotatingRepo();
      final a = await repo.addAccount(outlook, "rt-initial", remember: true);
      await repo.refreshFolders(a.id);
      server.epoch++;
      await repo.refreshFolder(a.id, "INBOX");
      expect(credentials.saved[a.id], server.password);
    });

    test("not remembered means the token never reaches storage", () async {
      server.password = "rt-initial";
      repo.dispose();
      repo = rotatingRepo();
      final a = await repo.addAccount(outlook, "rt-initial", remember: false);
      await repo.refreshFolders(a.id);
      server.epoch++;
      await repo.refreshFolder(a.id, "INBOX");
      expect(credentials.saved, isEmpty);
      expect(repo.isUnlocked(a.id), isTrue);
    });
  });

  group('models', () {
    test('address lists parse names and flag bad entries', () {
      final parsed = parseAddressList(
        'Ann <ann@x.com>, bob@y.org; nope, "C" <c@z.io>',
      );
      expect(parsed.contacts, const [
        MailContact('Ann', 'ann@x.com'),
        MailContact('', 'bob@y.org'),
        MailContact('C', 'c@z.io'),
      ]);
      expect(parsed.invalid, ['nope']);
    });

    test('presets are found from the address domain', () {
      expect(
        MailProviderPreset.forEmail('a@GMAIL.com')?.imapHost,
        'imap.gmail.com',
      );
      expect(MailProviderPreset.forEmail('a@hotmail.com')?.savesSent, isTrue);
      expect(MailProviderPreset.forEmail('a@mydomain.nl'), isNull);
      expect(
        MailProviderPreset.guessHosts('a@mydomain.nl').imap,
        'imap.mydomain.nl',
      );
    });

    test('executables are flagged as risky attachments', () {
      MailAttachment a(String name) => MailAttachment(
        fetchId: '1',
        fileName: name,
        mimeType: 'application/octet-stream',
        size: 1,
      );
      expect(a('setup.EXE').isRisky, isTrue);
      expect(a('invoice.pdf.js').isRisky, isTrue);
      expect(a('macro.docm').isRisky, isTrue);
      expect(a('photo.jpg').isRisky, isFalse);
      expect(a('README').isRisky, isFalse);
    });
  });

  test('the Assistant finds and reads mail without marking it read', () async {
    final inbox = server.folders['INBOX']!
      ..addAll([server.header(1, seen: true), server.header(2)]);
    final id = await signedIn();
    await repo.refreshFolder(id, 'INBOX');
    final unread = inbox.firstWhere((h) => !h.seen);
    final cached = await repo.watchMessages(id, 'INBOX').first;

    final found = await repo.search(id, text: unread.subject);
    expect(found.map((m) => m.uid), contains(unread.uid));
    final body = await repo.readQuietly(id, 'INBOX', unread.uid);
    expect(body.text, 'Body ${unread.uid}');
    expect(
      server.folders['INBOX']!.firstWhere((h) => h.uid == unread.uid).seen,
      isFalse,
    );
    expect(
      (await repo.watchMessages(id, 'INBOX').first).length,
      cached.length,
    );

    await repo.lock(id);
    await expectLater(repo.search(id), throwsA(isA<MailLockedException>()));
  });
}
