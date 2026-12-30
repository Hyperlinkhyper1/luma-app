import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show IconData, Icons;

import '../features/passwords/data/password_database.dart';
import '../features/passwords/password_crypto.dart';
import '../features/passwords/password_metadata.dart';
import '../l10n/current_l.dart';

/// One syncable unit of app data (a feature's storage). Adapters know how to
/// snapshot their feature to a JSON-encodable object and how to restore it.
abstract class SyncCollection {
  /// Stable server-side name: lowercase letters, digits, underscores.
  String get id;

  /// Human name shown next to the toggle in Settings.
  String get label;

  IconData get icon;

  /// Lowest plan tier allowed to sync this collection, or null when every
  /// plan may. Enforced by [SyncService.enableCollection] and again on every
  /// sync and peer exchange — the Settings toggle mirrors it, but the service
  /// is the gate. Defaults to null so existing collections are unaffected.
  String? get minPlanId => null;

  /// Whether import merges independent records rather than replacing a
  /// snapshot. The sync engine must pull before pushing concurrent edits.
  bool get mergeOnImport => false;

  /// Fires whenever the underlying data changes (drives auto-sync).
  Stream<void> get changes;

  /// Whether nothing can change without [changes] firing. The sync engine
  /// then leaves the collection alone while it is quiet, instead of exporting
  /// and hashing all of it on every round just to see that it is the same.
  bool get reportsEveryChange => false;

  /// Snapshots the current local data as a JSON-encodable object.
  Future<Object?> export();

  /// Whether this device's copy became unreadable and what [export] returns
  /// is only a fresh start. The server's copy then wins, whatever changed.
  Future<bool> copyLost() async => false;

  /// Replaces the local data with a previously exported snapshot.
  Future<void> import(Object? data);
}

/// Generic adapter for a Drift database: exports every table's raw rows and
/// restores them wholesale inside a transaction. Works for any schema, so
/// new features stay syncable without extra code.
class DriftSyncCollection extends SyncCollection {
  DriftSyncCollection({
    required this.id,
    String? label,
    String Function()? labelBuilder,
    required this.icon,
    required this.db,
    this.minPlanId,
    this.excludedTables = const {},
  }) : _label = label,
       _labelBuilder = labelBuilder {
    assert((label != null) != (labelBuilder != null));
  }

  @override
  final String id;
  @override
  String get label => _labelBuilder?.call() ?? _label!;
  final String? _label;
  final String Function()? _labelBuilder;
  @override
  final IconData icon;
  @override
  final String? minPlanId;

  final GeneratedDatabase db;

  /// Tables that stay on this device: neither exported nor wiped on import
  /// (for example login tokens that only one device may hold at a time).
  final Set<String> excludedTables;

  Iterable<TableInfo> get _syncedTables =>
      db.allTables.where((t) => !excludedTables.contains(t.actualTableName));

  @override
  Stream<void> get changes =>
      db.tableUpdates(TableUpdateQuery.any()).map((_) {});

  @override
  bool get reportsEveryChange => true;

  /// Hook for subclasses to rewrite a row on export (returns a new map).
  @protected
  Future<Map<String, Object?>> transformExportRow(
    String table,
    Map<String, Object?> row,
  ) async => row;

  /// Hook for subclasses to rewrite a row on import.
  @protected
  Future<Map<String, Object?>> transformImportRow(
    String table,
    Map<String, Object?> row,
  ) async => row;

  @override
  Future<Object?> export() async {
    final tables = <String, List<Map<String, Object?>>>{};
    for (final table in _syncedTables) {
      final name = table.actualTableName;
      final rows = await db.customSelect('SELECT * FROM "$name"').get();
      final exported = <Map<String, Object?>>[];
      for (final row in rows) {
        exported.add(
          _encodeRow(await transformExportRow(name, Map.of(row.data))),
        );
      }
      tables[name] = exported;
    }
    return {'format': 1, 'schemaVersion': db.schemaVersion, 'tables': tables};
  }

  @override
  Future<void> import(Object? data) async {
    if (data is! Map<String, dynamic>) {
      throw FormatException(currentL.syncCollectionInvalidSnapshot);
    }
    final snapshotSchema = data['schemaVersion'] as int? ?? 0;
    if (snapshotSchema > db.schemaVersion) {
      throw StateError(currentL.syncCollectionSnapshotNewerVersion);
    }
    final tables = data['tables'];
    if (tables is! Map<String, dynamic>) {
      throw FormatException(currentL.syncCollectionInvalidSnapshot);
    }

    await db.transaction(() async {
      // References between rows are restored as a whole; don't check them
      // until the transaction commits.
      await db.customStatement('PRAGMA defer_foreign_keys = ON');

      // Children first on delete (declaration order lists parents first).
      for (final table in _syncedTables.toList().reversed) {
        await db.delete(table).go();
      }
      for (final table in _syncedTables) {
        final name = table.actualTableName;
        final rows = tables[name];
        if (rows is! List) continue;
        for (final raw in rows) {
          if (raw is! Map<String, dynamic>) continue;
          final row = await transformImportRow(name, _decodeRow(Map.of(raw)));
          final columns = [
            for (final key in row.keys)
              if (_isColumn(table, key)) key,
          ];
          if (columns.isEmpty) continue;
          await db.customInsert(
            'INSERT INTO "$name" '
            '(${columns.map((c) => '"$c"').join(', ')}) '
            'VALUES (${List.filled(columns.length, '?').join(', ')})',
            variables: [for (final c in columns) Variable(row[c])],
          );
        }
      }
    });
    db.markTablesUpdated(db.allTables);
  }

  static bool _isColumn(TableInfo table, String name) =>
      table.columnsByName.containsKey(name);

  /// SQLite values are int/double/String/blob/null; only blobs need special
  /// treatment to survive the JSON round trip.
  static Map<String, Object?> _encodeRow(Map<String, Object?> row) => row.map(
    (key, value) => MapEntry(
      key,
      value is Uint8List ? {'__bytes__': base64Encode(value)} : value,
    ),
  );

  static Map<String, Object?> _decodeRow(Map<String, Object?> row) => row.map(
    (key, value) => MapEntry(
      key,
      value is Map<String, dynamic> && value['__bytes__'] is String
          ? Uint8List.fromList(base64Decode(value['__bytes__'] as String))
          : value,
    ),
  );
}

/// The password vault. Password ciphers are bound to this device's local key
/// file, so on export they are decrypted (the snapshot itself is end-to-end
/// encrypted before upload) and on import re-encrypted with this device's key.
class PasswordVaultSyncCollection extends DriftSyncCollection {
  PasswordVaultSyncCollection({
    required PasswordDatabase db,
    required this.crypto,
  }) : super(
         id: 'passwords',
         labelBuilder: () => currentL.syncCollectionPasswords,
         icon: Icons.password_rounded,
         db: db,
       );

  final PasswordCrypto crypto;

  @override
  Future<Map<String, Object?>> transformExportRow(
    String table,
    Map<String, Object?> row,
  ) async {
    if (table == 'password_entries') {
      final entryId = row['id'] as int;
      row = PasswordMetadata.open(row, crypto, entryId);
      final cipher = row.remove('password_cipher');
      final plain = cipher is String
          ? crypto.decrypt(cipher, entryId: entryId, field: 'password')
          : null;
      if (plain == null) {
        // Never export an entry we can't decrypt: syncing '' in its place
        // would overwrite the real password on every other device.
        throw StateError(currentL.syncCollectionPasswordDecryptFailed(entryId));
      }
      row['password_plain'] = plain;
      // The TOTP secret is encrypted with this device's local key too — it
      // must cross the wire as plaintext (inside the E2E-encrypted sync
      // envelope) or the other device can never decrypt it.
      final totpCipher = row.remove('totp_secret_cipher');
      final totpPlain = totpCipher is String
          ? crypto.decrypt(totpCipher, entryId: entryId, field: 'totp')
          : null;
      if (totpCipher != null && totpPlain == null) {
        throw StateError(currentL.syncCollectionTotpDecryptFailed);
      }
      row['totp_secret_plain'] = totpPlain;
    }
    return row;
  }

  @override
  Future<Map<String, Object?>> transformImportRow(
    String table,
    Map<String, Object?> row,
  ) async {
    if (table == 'password_entries') {
      final entryId = row['id'] as int;
      final plain = row.remove('password_plain');
      if (plain is! String) {
        throw FormatException(currentL.syncCollectionSnapshotMissingPassword);
      }
      row['password_cipher'] = crypto.encrypt(
        plain,
        entryId: entryId,
        field: 'password',
      );
      // Older snapshots carried totp_secret_cipher (this device can't decrypt
      // a peer's local ciphertext, so drop it); newer ones carry the plain
      // secret to re-encrypt under this device's key.
      final totpPlain = row.remove('totp_secret_plain');
      if ((totpPlain != null && totpPlain is! String) ||
          (row['totp_secret_cipher'] != null && totpPlain == null)) {
        throw FormatException(currentL.syncCollectionSnapshotUnreadableTotp);
      }
      if (row.containsKey('totp_secret_cipher') || totpPlain != null) {
        row['totp_secret_cipher'] = totpPlain is String && totpPlain.isNotEmpty
            ? crypto.encrypt(totpPlain, entryId: entryId, field: 'totp')
            : null;
      }
      row = PasswordMetadata.seal(row, crypto, entryId);
    }
    return row;
  }
}

/// Adapter for the JSON-file-backed repositories (notes, price tracker).
class JsonStoreSyncCollection extends SyncCollection {
  JsonStoreSyncCollection({
    required this.id,
    String? label,
    String Function()? labelBuilder,
    required this.icon,
    required Listenable listenable,
    required this.exporter,
    required this.importer,
    this.lossChecker,
    this.minPlanId,
    this.mergeOnImport = false,
    this.reportsEveryChange = true,
  }) : _label = label,
       _labelBuilder = labelBuilder {
    assert((label != null) != (labelBuilder != null));
    listenable.addListener(_notify);
  }

  @override
  final String id;
  @override
  String get label => _labelBuilder?.call() ?? _label!;
  final String? _label;
  final String Function()? _labelBuilder;
  @override
  final IconData icon;
  @override
  final String? minPlanId;

  @override
  final bool mergeOnImport;

  @override
  final bool reportsEveryChange;

  final Future<Object?> Function() exporter;
  final Future<void> Function(Object? data) importer;
  final Future<bool> Function()? lossChecker;
  final _controller = StreamController<void>.broadcast();

  void _notify() {
    if (!_controller.isClosed) _controller.add(null);
  }

  @override
  Stream<void> get changes => _controller.stream;

  @override
  Future<Object?> export() => exporter();

  @override
  Future<bool> copyLost() async => await lossChecker?.call() ?? false;

  @override
  Future<void> import(Object? data) => importer(data);
}
