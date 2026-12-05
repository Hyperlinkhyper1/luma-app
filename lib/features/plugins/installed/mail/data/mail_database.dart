import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';

part 'mail_database.g.dart';

/// The mail accounts this device has signed in to. Server addresses and the
/// username only; the password never lands in this database. Nothing here is
/// registered with a sync collection, so every device keeps its own list and
/// has to sign in to the mail provider itself.
class MailAccounts extends Table {
  TextColumn get id => text()();
  TextColumn get displayName => text()();
  TextColumn get email => text()();
  TextColumn get username => text()();
  TextColumn get imapHost => text()();
  IntColumn get imapPort => integer()();
  TextColumn get smtpHost => text()();
  IntColumn get smtpPort => integer()();
  BoolColumn get providerSavesSent =>
      boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();

  /// A MailAuthKind name: 'password' or 'microsoft'.
  TextColumn get authKind => text().withDefault(const Constant('password'))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class MailFolders extends Table {
  TextColumn get accountId => text()();
  TextColumn get path => text()();
  TextColumn get name => text()();
  TextColumn get role => text()();
  IntColumn get unread => integer().withDefault(const Constant(0))();
  IntColumn get total => integer().withDefault(const Constant(0))();
  IntColumn get uidValidity => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {accountId, path};
}

/// Cached headers, and the body once a message has been opened. Bodies are
/// stored as the sender wrote them; sanitising happens every time one is
/// shown, so a fix to the sanitiser also covers mail already cached.
class MailMessages extends Table {
  TextColumn get accountId => text()();
  TextColumn get folderPath => text()();
  IntColumn get uid => integer()();
  TextColumn get messageId => text().nullable()();
  TextColumn get references => text().nullable()();
  TextColumn get subject => text()();
  TextColumn get fromName => text()();
  TextColumn get fromEmail => text()();
  TextColumn get replyTo => text().nullable()();
  TextColumn get toAddresses => text()();
  TextColumn get ccAddresses => text()();
  DateTimeColumn get date => dateTime()();
  BoolColumn get seen => boolean()();
  BoolColumn get flagged => boolean()();
  BoolColumn get answered => boolean()();
  BoolColumn get hasAttachments => boolean()();
  IntColumn get size => integer().withDefault(const Constant(0))();
  TextColumn get bodyHtml => text().nullable()();
  TextColumn get bodyText => text().nullable()();
  TextColumn get attachmentsJson => text().nullable()();
  BoolColumn get bodyLoaded => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {accountId, folderPath, uid};
}

/// Senders whose remote images load without asking.
class MailTrustedSenders extends Table {
  TextColumn get email => text()();

  @override
  Set<Column<Object>> get primaryKey => {email};
}

@DriftDatabase(
  tables: [MailAccounts, MailFolders, MailMessages, MailTrustedSenders],
)
class MailDatabase extends _$MailDatabase {
  MailDatabase([QueryExecutor? executor])
    : super(
        executor ??
            driftDatabase(
              name: 'luma_mail',
              native: DriftNativeOptions(
                databaseDirectory: getApplicationSupportDirectory,
              ),
            ),
      );

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from < 2) await m.addColumn(mailAccounts, mailAccounts.authKind);
    },
  );
}
