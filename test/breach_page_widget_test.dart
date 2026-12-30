import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:luma/features/passwords/breach/breach_page.dart';
import 'package:luma/features/passwords/password_repository.dart';
import 'package:luma/features/plugins/installed/mail/data/mail_database.dart';
import 'package:luma/features/plugins/installed/mail/mail_credentials.dart';
import 'package:luma/features/plugins/installed/mail/mail_models.dart';
import 'package:luma/features/plugins/installed/mail/mail_repository.dart';
import 'package:luma/features/plugins/installed/mail/mail_scope.dart';
import 'package:luma/features/plugins/installed/mail/mail_transport.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/storage/storage_guard.dart';
import 'package:luma/theme/luma_theme.dart';

import 'breach_check_test.dart' show familyWall;

/// Drives the inbox scan of the breach check through the real page and the
/// real [MailRepository]: nothing before the provider lets the account in,
/// and afterwards only the mails that really are a warning.
class _NoCredentials implements MailCredentialStore {
  @override
  Future<void> delete(String accountId) async {}
  @override
  Future<String?> read(String accountId) async => null;
  @override
  Future<void> write(String accountId, String password) async {}
}

const _subject = 'Belangrijke informatie over je FamilyWall-profiel';

RemoteHeader _header([int uid = 1]) => RemoteHeader(
  uid: uid,
  subject: uid == 1 ? _subject : 'Weekly security news',
  from: uid == 1
      ? const MailContact(
          'FamilyWall (no-reply)',
          'noreply@news.familywall.com',
        )
      : const MailContact('News', 'news@example.com'),
  to: const [MailContact('', 'me@example.com')],
  cc: const [],
  date: DateTime(2026, 12, 1, 9),
  seen: true,
  flagged: false,
  answered: false,
  hasAttachments: false,
);

var _flagsTouched = false;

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
  }) async => [
    if (text == 'onbevoegde partij') _header(),
    if (text == 'data breach') _header(2),
  ];

  @override
  Future<RemoteBody> fetchBody(String path, int uid) async => RemoteBody(
    html: null,
    text: uid == 1
        ? familyWall
        : 'A data breach hit a shop. Read more in our newsletter.',
    attachments: const [],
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
  }) async => _flagsTouched = true;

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
    tester.view.physicalSize = const Size(1400, 1600);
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
          home: Scaffold(
            body: BreachPage(
              records: [
                PasswordRecord(
                  id: 1,
                  service: 'FamilyWall',
                  email: 'me@example.com',
                  password: 'x',
                  updatedAt: DateTime(2026),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  testWidgets('an inbox is scanned only once its provider let it in', (
    tester,
  ) async {
    _flagsTouched = false;
    await seedEarlierRun(tester);
    await pumpPage(tester);
    expect(find.text('Scan inbox'), findsNothing);

    await tester.tap(find.text('Sign in'));
    await settle(tester);
    await tester.enterText(
      find.byKey(const ValueKey('mail-unlock-password')),
      'app-password',
    );
    await tester.tap(find.text('Sign in').last);
    for (var i = 0; i < 5; i++) {
      await settle(tester);
    }

    expect(find.byKey(const ValueKey('mail-unlock-password')), findsNothing);
    expect(find.text('1 mail says your data may have leaked.'), findsOneWidget);
    expect(find.text('FamilyWall'), findsOneWidget);
    expect(find.text(_subject), findsOneWidget);
    expect(
      find.text('Leaked: name, email address, date of birth'),
      findsOneWidget,
    );
    expect(find.text('In your vault: FamilyWall'), findsOneWidget);
    expect(find.text('Weekly security news'), findsNothing);
    expect(_flagsTouched, isFalse);
    expect(tester.takeException(), isNull);

    await tester.runAsync(() => repo.lock('acc'));
    await settle(tester);
    expect(find.text(_subject), findsNothing);
    await unmount(tester);
  });

  testWidgets('the page fits a phone', (tester) async {
    await seedEarlierRun(tester);
    await pumpPage(tester);
    tester.view.physicalSize = const Size(360, 1600);
    await settle(tester);
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });
}
