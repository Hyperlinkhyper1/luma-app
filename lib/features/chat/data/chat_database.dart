import 'dart:math';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';

part 'chat_database.g.dart';

final _random = Random.secure();

/// A random 128-bit id, hex encoded. Every synced chat record gets one so
/// two devices can merge their histories without their local
/// autoincrement ids colliding.
String newChatSyncId() => List.generate(
  16,
  (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
).join();

class ChatConversations extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// At most 200 characters; the room above that is for an encrypted one.
  TextColumn get title => text().withLength(min: 0, max: 1200)();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  BoolColumn get pinned => boolean().withDefault(const Constant(false))();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();

  /// Archive and restore have their own sync order, in microseconds so rapid
  /// changes remain distinguishable and edits by older clients stay independent.
  IntColumn get archiveChangedAt => integer().nullable()();
  IntColumn get projectId =>
      integer().nullable().references(ChatProjects, #id)();
  TextColumn get syncId => text().nullable().clientDefault(newChatSyncId)();

  /// Last rename, pin or move. Decides which device wins when both edited
  /// the same conversation; kept apart from [updatedAt] so pinning doesn't
  /// reorder the list.
  DateTimeColumn get modifiedAt => dateTime().nullable()();

  /// Held on the Assistant tab: the title and messages are encrypted, and it
  /// never leaves this device through sync or an export.
  BoolColumn get isPrivate => boolean().withDefault(const Constant(false))();
}

class ChatProjects extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 200)();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get memory => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  TextColumn get syncId => text().nullable().clientDefault(newChatSyncId)();
  DateTimeColumn get modifiedAt => dateTime().nullable()();

  /// JSON list of the project's notes; see `ChatProjectNote`.
  TextColumn get notes => text().withDefault(const Constant('[]'))();

  /// The project's own PNG icon, at most `kMaxIconPngBytes`; null shows the
  /// name's first letter.
  BlobColumn get icon => blob().nullable()();
}

class ChatArtifacts extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get conversationId => integer().nullable()();
  TextColumn get name => text()();
  TextColumn get path => text().unique()();
  TextColumn get mimeType => text()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  TextColumn get syncId => text().nullable().clientDefault(newChatSyncId)();

  /// Made in a private conversation. Kept here as well, so the file still
  /// doesn't sync once that conversation is deleted.
  BoolColumn get isPrivate => boolean().withDefault(const Constant(false))();
}

class ChatMessages extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get conversationId =>
      integer().references(ChatConversations, #id)();

  /// 'user', 'assistant', or 'error'.
  TextColumn get role => text()();
  TextColumn get content => text()();

  /// Optional JSON blob for extra render hints on this message, e.g.
  /// `{"qrUrl": "..."}` when a tool call generated a QR code this turn.
  TextColumn get metadataJson => text().nullable()();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  TextColumn get syncId => text().nullable().clientDefault(newChatSyncId)();

  /// Whether [content] and [metadataJson] are encrypted; see `ChatVault`.
  BoolColumn get sealed => boolean().withDefault(const Constant(false))();
}

/// A deleted conversation or project, remembered so that merging another
/// device's older copy doesn't bring it back.
class ChatTombstones extends Table {
  TextColumn get syncId => text()();
  DateTimeColumn get deletedAt => dateTime()();
  @override
  Set<Column> get primaryKey => {syncId};
}

@DriftDatabase(
  tables: [
    ChatConversations,
    ChatMessages,
    ChatProjects,
    ChatArtifacts,
    ChatTombstones,
  ],
)
class ChatDatabase extends _$ChatDatabase {
  ChatDatabase([QueryExecutor? executor])
    : super(
        executor ??
            driftDatabase(
              name: 'luma_chat',
              native: DriftNativeOptions(
                databaseDirectory: getApplicationSupportDirectory,
              ),
            ),
      );

  @override
  int get schemaVersion => 8;

  static const _syncedTables = [
    'chat_conversations',
    'chat_messages',
    'chat_projects',
    'chat_artifacts',
  ];

  Future<void> _indexSyncIds() async {
    for (final table in _syncedTables) {
      await customStatement(
        'CREATE UNIQUE INDEX IF NOT EXISTS ${table}_sync_id '
        'ON $table (sync_id)',
      );
    }
  }

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await _indexSyncIds();
    },
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.addColumn(chatConversations, chatConversations.pinned);
      }
      if (from < 3) {
        await m.createTable(chatProjects);
        await m.addColumn(chatConversations, chatConversations.projectId);
        await m.createTable(chatArtifacts);
      }
      if (from < 4) {
        if (from >= 3) {
          await m.addColumn(chatProjects, chatProjects.syncId);
          await m.addColumn(chatArtifacts, chatArtifacts.syncId);
        }
        await m.addColumn(chatConversations, chatConversations.syncId);
        await m.addColumn(chatMessages, chatMessages.syncId);
        await m.addColumn(chatConversations, chatConversations.modifiedAt);
        if (from >= 3) {
          await m.addColumn(chatProjects, chatProjects.modifiedAt);
        }
        await m.createTable(chatTombstones);
        for (final table in _syncedTables) {
          await customStatement(
            'UPDATE $table SET sync_id = lower(hex(randomblob(16))) '
            'WHERE sync_id IS NULL',
          );
        }
        await _indexSyncIds();
      }
      if (from >= 3 && from < 5) {
        await m.addColumn(chatProjects, chatProjects.notes);
      }
      if (from >= 3 && from < 6) {
        await m.addColumn(chatProjects, chatProjects.icon);
      }
      if (from < 7) {
        await m.addColumn(chatConversations, chatConversations.archived);
        await m.addColumn(
          chatConversations,
          chatConversations.archiveChangedAt,
        );
      }
      if (from < 8) {
        await m.addColumn(chatConversations, chatConversations.isPrivate);
        await m.addColumn(chatMessages, chatMessages.sealed);
        if (from >= 3) {
          await m.addColumn(chatArtifacts, chatArtifacts.isPrivate);
        }
      }
    },
  );
}
