import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:luma/features/plugins/installed/mail/data/mail_database.dart';
import 'package:luma/features/plugins/installed/mail/mail_credentials.dart';
import 'package:luma/features/plugins/installed/mail/mail_models.dart';
import 'package:luma/features/plugins/installed/mail/mail_repository.dart';
import 'package:luma/features/plugins/installed/mail/mail_scope.dart';
import 'package:luma/features/plugins/installed/mail/mail_transport.dart';
import 'package:luma/features/plugins/installed/mail/microsoft_mail_auth.dart';
import 'package:luma/features/plugins/installed/mail/ui/mail_page.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/storage/storage_guard.dart';
import 'package:luma/theme/luma_theme.dart';

/// The page must not show an account's cached mail until the provider has
/// accepted a login on this device — this drives that through the real UI,
/// against a database that already holds a cached message from an earlier
/// run, the way a second start of luma would find it.
///
/// Drift's futures only complete in real time, so database work goes
/// through [WidgetTester.runAsync] and frames are driven by [settle] rather
/// than `pumpAndSettle` (see test/mind_map_widget_test.dart).
class _NoCredentials implements MailCredentialStore {
  @override
  Future<void> delete(String accountId) async {}
  @override
  Future<String?> read(String accountId) async => null;
  @override
  Future<void> write(String accountId, String password) async {}
}

const _subject = 'Secret quarterly numbers';

RemoteHeader _header() => RemoteHeader(
  uid: 1,
  subject: _subject,
  from: const MailContact('Ann', 'ann@example.com'),
  to: const [MailContact('', 'me@example.com')],
  cc: const [],
  date: DateTime(2026, 12, 1, 9),
  seen: true,
  flagged: false,
  answered: false,
  hasAttachments: false,
);

class _Transport implements MailTransport {
  _Transport(this.password);
  final String password;

  @override
  Future<void> connect() async {
    if (password != 'app-password') throw const MailAuthException();
  }

  @override
  Future<void> close() async {}

  @override
  Future<List<RemoteFolder>> listFolders() async => const [
    RemoteFolder(path: 'INBOX', name: 'INBOX', role: MailFolderRole.inbox),
  ];

  @override
  Future<FolderSnapshot> fetchLatest(String path, {int count = 50}) async =>
      FolderSnapshot(uidValidity: 1, total: 1, unread: 0, headers: [_header()]);

  @override
  Future<List<RemoteHeader>> fetchOlder(
    String path,
    int beforeUid, {
    int count = 50,
  }) async => const [];

  @override
  Future<List<RemoteHeader>> search(
    String path, {
    String? text,
    bool unreadOnly = false,
    DateTime? since,
    int count = 20,
  }) async => const [];

  @override
  Future<RemoteBody> fetchBody(String path, int uid) async => const RemoteBody(
    html: null,
    text: 'A plain body <script>x</script>',
    attachments: [],
  );

  @override
  Future<Uint8List> fetchAttachment(String path, int uid, String id) async =>
      Uint8List(0);

  @override
  Future<void> setFlags(
    String path,
    List<int> uids, {
    bool? seen,
    bool? flagged,
    bool? answered,
  }) async {}

  @override
  Future<void> move(String path, List<int> uids, String targetPath) async {}

  @override
  Future<void> deletePermanently(String path, List<int> uids) async {}

  @override
  Future<void> send(
    OutgoingMail mail, {
    required MailContact from,
    String? sentFolderPath,
  }) async {}
}

void main() {
  late MailDatabase db;
  late MailRepository repo;

  setUp(() {
    db = MailDatabase(NativeDatabase.memory());
    repo = MailRepository(
      db,
      credentials: _NoCredentials(),
      transports: (settings, password) => _Transport(password),
    );
    StorageGuardService.instance = StorageGuardService();
  });

  tearDown(() async {
    repo.dispose();
    StorageGuardService.instance.dispose();
    await db.close();
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
    }
  }

  /// An account and a cached message left behind by an earlier run.
  Future<void> seedEarlierRun(WidgetTester tester) => tester.runAsync(() async {
    await db
        .into(db.mailAccounts)
        .insert(
          MailAccountsCompanion.insert(
            id: 'acc',
            displayName: 'Me',
            email: 'me@example.com',
            username: 'me@example.com',
            imapHost: 'imap.example.com',
            imapPort: 993,
            smtpHost: 'smtp.example.com',
            smtpPort: 465,
            createdAt: DateTime(2026, 11, 1),
          ),
        );
    await db
        .into(db.mailFolders)
        .insert(
          MailFoldersCompanion.insert(
            accountId: 'acc',
            path: 'INBOX',
            name: 'INBOX',
            role: 'inbox',
          ),
        );
    await db
        .into(db.mailMessages)
        .insert(
          MailMessagesCompanion.insert(
            accountId: 'acc',
            folderPath: 'INBOX',
            uid: 1,
            subject: _subject,
            fromName: 'Ann',
            fromEmail: 'ann@example.com',
            toAddresses: '[]',
            ccAddresses: '[]',
            date: DateTime(2026, 12, 1, 9),
            seen: true,
            flagged: false,
            answered: false,
            hasAttachments: false,
          ),
        );
  });

  Future<void> pumpPage(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MailScope(
        repository: repo,
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: L.localizationsDelegates,
          supportedLocales: L.supportedLocales,
          theme: LumaTheme.dark,
          home: const Scaffold(body: MailPage()),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  testWidgets('cached mail stays hidden until the provider accepts', (
    tester,
  ) async {
    await seedEarlierRun(tester);
    await pumpPage(tester);

    expect(find.text('Sign in to open me@example.com'), findsOneWidget);
    expect(find.text(_subject), findsNothing);

    await tester.enterText(
      find.byKey(const ValueKey('mail-unlock-password')),
      'wrong',
    );
    await tester.tap(find.text('Sign in'));
    await settle(tester);
    expect(find.textContaining('refused this password'), findsOneWidget);
    expect(find.text(_subject), findsNothing);
    expect(repo.isUnlocked('acc'), isFalse);

    await tester.enterText(
      find.byKey(const ValueKey('mail-unlock-password')),
      'app-password',
    );
    await tester.tap(find.text('Sign in'));
    await settle(tester);
    await settle(tester);

    expect(repo.isUnlocked('acc'), isTrue);
    expect(find.text('Sign in to open me@example.com'), findsNothing);
    expect(find.text(_subject), findsOneWidget);

    await tester.tap(find.text(_subject));
    await settle(tester);
    await settle(tester);
    expect(find.text(_subject), findsNWidgets(2));
    expect(
      find.textContaining('A plain body', findRichText: true),
      findsOneWidget,
    );

    await unmount(tester);
  });

  testWidgets('a device with no account only offers to sign in', (
    tester,
  ) async {
    await pumpPage(tester);
    expect(find.text('Sign in to your mail'), findsOneWidget);
    expect(find.byKey(const ValueKey('mail-email')), findsOneWidget);
    await unmount(tester);
  });

  testWidgets(
    "Outlook signs in through Microsoft, Gmail with an app password",
    (tester) async {
      repo.dispose();
      repo = MailRepository(
        db,
        credentials: _NoCredentials(),
        transports: (settings, password) => _Transport(password),
        microsoft: MicrosoftMailAuth(clientId: ''),
      );
      await pumpPage(tester);
      expect(find.byKey(const ValueKey("mail-password")), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey("mail-provider-outlook")));
      await settle(tester);
      expect(find.byKey(const ValueKey("mail-password")), findsNothing);
      expect(find.text("Sign in with Microsoft"), findsOneWidget);
      expect(find.textContaining("isn't set up in this build"), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey("mail-email")),
        "someone@gmail.com",
      );
      await settle(tester);
      expect(find.byKey(const ValueKey("mail-password")), findsNothing);

      await tester.tap(find.byKey(const ValueKey("mail-provider-gmail")));
      await settle(tester);
      expect(find.byKey(const ValueKey("mail-password")), findsOneWidget);
      expect(find.textContaining("2-Step Verification"), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey("mail-email")),
        "me@hotmail.com",
      );
      await tester.tap(find.byKey(const ValueKey("mail-provider-other")));
      await settle(tester);
      expect(find.byKey(const ValueKey("mail-password")), findsOneWidget);
      await unmount(tester);
    },
  );
}
