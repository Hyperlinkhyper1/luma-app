import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show IconData, Icons;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../app/png_icon.dart';
import '../../../sync/sync_collections.dart';
import '../data/chat_database.dart';
import '../data/chat_repository.dart' show ChatProjectNote;
import 'artifact_screening.dart';

/// Sync collection id for conversations, messages and projects.
const kAssistantChatsCollectionId = 'assistant_chats';

/// Sync collection id for the files in the Artifacts library.
const kAssistantArtifactsCollectionId = 'assistant_artifacts';

/// Stands in for an artifact's device-specific path inside synced message
/// metadata; each device swaps it back for its own path.
const _artifactRef = 'luma-artifact:';

/// Tombstones older than this are dropped: every device that synced in the
/// meantime has applied them, and the list can't grow forever.
const _tombstoneLifetime = Duration(days: 365);

/// Where artifacts that arrived from another device are written.
Future<Directory> defaultSyncedArtifactDirectory() async => Directory(
  p.join((await getApplicationSupportDirectory()).path, 'assistant_synced'),
);

/// The local path an artifact from another device is stored at. Keyed by
/// its sync id, so two files with the same name never collide and the chat
/// and artifact collections agree on it without talking to each other.
String syncedArtifactPath(Directory dir, String syncId, String name) =>
    p.join(dir.path, '${syncId}_${sanitizeArtifactName(name)}');

int _ms(DateTime t) => t.millisecondsSinceEpoch;
DateTime _date(Object? ms) =>
    DateTime.fromMillisecondsSinceEpoch(ms is int ? ms : 0);

final _syncIdPattern = RegExp(r'^[0-9a-f]{32}$');
bool _validId(Object? id) => id is String && _syncIdPattern.hasMatch(id);

String _clip(String s, int max) => s.length <= max ? s : s.substring(0, max);

/// A project's synced notes, validated and re-encoded for the notes column.
String _notes(List raw) => ChatProjectNote.encodeList([
  for (final item in raw.take(200)) ?ChatProjectNote.fromJson(item),
]);

/// A project's synced icon. A snapshot without the key (from an older
/// client) leaves the local icon alone; an explicit null clears it; anything
/// that isn't a valid PNG icon is ignored.
Value<Uint8List?> _icon(Map item) {
  if (!item.containsKey('icon')) return const Value.absent();
  final raw = item['icon'];
  if (raw == null) return const Value(null);
  if (raw is! String || raw.length > kMaxIconPngBytes * 4 ~/ 3 + 4) {
    return const Value.absent();
  }
  try {
    final bytes = base64Decode(raw);
    return checkPngIcon(bytes) == null ? Value(bytes) : const Value.absent();
  } on FormatException {
    return const Value.absent();
  }
}

/// Syncs the Assistant's history. Snapshots are merged record by record
/// rather than replaced, so two devices that both chatted while apart end up
/// with both sets of conversations. Deletions travel as tombstones.
///
/// Image attachment bytes are left out (the message keeps the file name):
/// a single 4 MB picture would otherwise use most of a Core account's quota.
class ChatHistorySync {
  ChatHistorySync(
    this._db, {
    Future<Directory> Function()? syncedDirectory,
    DateTime Function()? now,
  }) : _syncedDirectory = syncedDirectory ?? defaultSyncedArtifactDirectory,
       _now = now ?? DateTime.now;

  final ChatDatabase _db;
  final Future<Directory> Function() _syncedDirectory;
  final DateTime Function() _now;

  Stream<void> get changes => _db
      .tableUpdates(
        TableUpdateQuery.onAllTables([
          _db.chatConversations,
          _db.chatMessages,
          _db.chatProjects,
          _db.chatArtifacts,
          _db.chatTombstones,
        ]),
      )
      .map((_) {});

  Future<Object?> export() async {
    final projects = await (_db.select(
      _db.chatProjects,
    )..orderBy([(t) => OrderingTerm.asc(t.syncId)])).get();
    // Private conversations, and the files made in them, never leave here.
    final conversations =
        await (_db.select(_db.chatConversations)
              ..where((t) => t.isPrivate.not())
              ..orderBy([(t) => OrderingTerm.asc(t.syncId)]))
            .get();
    final messages =
        await (_db.select(_db.chatMessages)
              ..where((t) => t.sealed.not())
              ..orderBy([
                (t) => OrderingTerm.asc(t.conversationId),
                (t) => OrderingTerm.asc(t.createdAt),
                (t) => OrderingTerm.asc(t.syncId),
              ]))
            .get();
    final artifacts =
        await (_db.select(_db.chatArtifacts)
              ..where((t) => t.isPrivate.not())
              ..orderBy([(t) => OrderingTerm.asc(t.syncId)]))
            .get();
    final cutoff = _now().subtract(_tombstoneLifetime);
    final tombstones =
        await (_db.select(_db.chatTombstones)
              ..where((t) => t.deletedAt.isBiggerThanValue(cutoff))
              ..orderBy([(t) => OrderingTerm.asc(t.syncId)]))
            .get();

    final projectIds = {for (final r in projects) r.id: r.syncId};
    final used = {for (final m in messages) m.conversationId};
    final conversationIds = {
      for (final c in conversations)
        if (used.contains(c.id)) c.id: c.syncId,
    };
    final artifactRefs = {
      for (final a in artifacts)
        if (a.syncId != null) a.path: '$_artifactRef${a.syncId}',
    };

    return {
      'format': 1,
      'projects': [
        for (final r in projects)
          if (r.syncId != null)
            {
              'id': r.syncId,
              'name': r.name,
              'description': r.description,
              'memory': r.memory,
              'notes': [
                for (final note in ChatProjectNote.decodeList(r.notes))
                  note.toJson(),
              ],
              'icon': r.icon == null ? null : base64Encode(r.icon!),
              'createdAt': _ms(r.createdAt),
              'modifiedAt': _ms(r.modifiedAt ?? r.createdAt),
            },
      ],
      'conversations': [
        for (final c in conversations)
          if (c.syncId != null && conversationIds.containsKey(c.id))
            {
              'id': c.syncId,
              'title': c.title,
              'pinned': c.pinned,
              'archived': c.archived,
              'archiveChangedAt': c.archiveChangedAt,
              'project': projectIds[c.projectId],
              'createdAt': _ms(c.createdAt),
              'updatedAt': _ms(c.updatedAt),
              'modifiedAt': _ms(c.modifiedAt ?? c.createdAt),
            },
      ],
      'messages': [
        for (final m in messages)
          if (m.syncId != null && conversationIds[m.conversationId] != null)
            {
              'id': m.syncId,
              'conversation': conversationIds[m.conversationId],
              'role': m.role,
              'content': m.content,
              'metadata': _portableMetadata(m.metadataJson, artifactRefs),
              'createdAt': _ms(m.createdAt),
            },
      ],
      'artifacts': [
        for (final a in artifacts)
          if (a.syncId != null)
            {
              'id': a.syncId,
              'conversation': conversationIds[a.conversationId],
              'name': p.basename(a.name),
              'mimeType': a.mimeType,
              'createdAt': _ms(a.createdAt),
            },
      ],
      'tombstones': {for (final t in tombstones) t.syncId: _ms(t.deletedAt)},
    };
  }

  Future<void> import(Object? data) async {
    if (data is! Map || data['format'] != 1) {
      throw const FormatException('Unsupported chat snapshot.');
    }
    final dir = await _syncedDirectory();
    await _db.transaction(() async {
      final tombstones = <String, DateTime>{};
      final rawTombstones = data['tombstones'];
      if (rawTombstones is Map) {
        rawTombstones.forEach((id, at) {
          if (_validId(id)) tombstones[id as String] = _date(at);
        });
      }
      for (final t in await _db.select(_db.chatTombstones).get()) {
        tombstones[t.syncId] = t.deletedAt;
      }
      await _applyTombstones(tombstones);

      final projectIds = await _mergeProjects(data['projects'], tombstones);
      final conversationIds = await _mergeConversations(
        data['conversations'],
        tombstones,
        projectIds,
      );
      final artifactPaths = await _mergeArtifacts(
        data['artifacts'],
        conversationIds,
        dir,
      );
      await _mergeMessages(data['messages'], conversationIds, artifactPaths);
    });
  }

  Future<void> _applyTombstones(Map<String, DateTime> tombstones) async {
    for (final entry in tombstones.entries) {
      await _db
          .into(_db.chatTombstones)
          .insertOnConflictUpdate(
            ChatTombstonesCompanion.insert(
              syncId: entry.key,
              deletedAt: entry.value,
            ),
          );
    }
    final ids = tombstones.keys.toList();
    if (ids.isEmpty) return;
    final doomed = await (_db.select(
      _db.chatConversations,
    )..where((t) => t.syncId.isIn(ids))).get();
    for (final c in doomed) {
      await (_db.update(_db.chatArtifacts)
            ..where((t) => t.conversationId.equals(c.id)))
          .write(const ChatArtifactsCompanion(conversationId: Value(null)));
      await (_db.delete(
        _db.chatMessages,
      )..where((t) => t.conversationId.equals(c.id))).go();
      await (_db.delete(
        _db.chatConversations,
      )..where((t) => t.id.equals(c.id))).go();
    }
    final doomedProjects = await (_db.select(
      _db.chatProjects,
    )..where((t) => t.syncId.isIn(ids))).get();
    for (final r in doomedProjects) {
      await (_db.update(_db.chatConversations)
            ..where((t) => t.projectId.equals(r.id)))
          .write(const ChatConversationsCompanion(projectId: Value(null)));
      await (_db.delete(
        _db.chatProjects,
      )..where((t) => t.id.equals(r.id))).go();
    }
  }

  Future<Map<String, int>> _mergeProjects(
    Object? raw,
    Map<String, DateTime> tombstones,
  ) async {
    final local = {
      for (final r in await _db.select(_db.chatProjects).get())
        if (r.syncId != null) r.syncId!: r,
    };
    final ids = {for (final e in local.entries) e.key: e.value.id};
    for (final item in raw is List ? raw : const []) {
      if (item is! Map || !_validId(item['id'])) continue;
      final id = item['id'] as String;
      final name = item['name'];
      if (tombstones.containsKey(id) || name is! String) continue;
      final trimmed = _clip(name.trim(), 200);
      if (trimmed.isEmpty) continue;
      final modifiedAt = _date(item['modifiedAt']);
      final companion = ChatProjectsCompanion(
        name: Value(trimmed),
        description: Value(_clip('${item['description'] ?? ''}', 20000)),
        memory: Value(_clip('${item['memory'] ?? ''}', 50000)),
        notes: item['notes'] is List
            ? Value(_notes(item['notes'] as List))
            : const Value.absent(),
        icon: _icon(item),
        modifiedAt: Value(modifiedAt),
      );
      final existing = local[id];
      if (existing == null) {
        ids[id] = await _db
            .into(_db.chatProjects)
            .insert(
              companion.copyWith(
                syncId: Value(id),
                createdAt: Value(_date(item['createdAt'])),
              ),
            );
      } else if (modifiedAt.isAfter(
        existing.modifiedAt ?? existing.createdAt,
      )) {
        await (_db.update(
          _db.chatProjects,
        )..where((t) => t.id.equals(existing.id))).write(companion);
      }
    }
    return ids;
  }

  Future<Map<String, int>> _mergeConversations(
    Object? raw,
    Map<String, DateTime> tombstones,
    Map<String, int> projectIds,
  ) async {
    final local = {
      for (final c in await _db.select(_db.chatConversations).get())
        if (c.syncId != null) c.syncId!: c,
    };
    final ids = {for (final e in local.entries) e.key: e.value.id};
    for (final item in raw is List ? raw : const []) {
      if (item is! Map || !_validId(item['id'])) continue;
      final id = item['id'] as String;
      if (tombstones.containsKey(id) || item['title'] is! String) continue;
      final modifiedAt = _date(item['modifiedAt']);
      final updatedAt = _date(item['updatedAt']);
      final project = item['project'];
      final archived = item['archived'];
      final archiveChangedAt = item['archiveChangedAt'];
      final hasArchiveChange =
          archived is bool &&
          archiveChangedAt is int &&
          archiveChangedAt > 0 &&
          archiveChangedAt <= 8640000000000000000;
      final companion = ChatConversationsCompanion(
        title: Value(_clip(item['title'] as String, 200)),
        pinned: Value(item['pinned'] == true),
        projectId: Value(project is String ? projectIds[project] : null),
        modifiedAt: Value(modifiedAt),
      );
      final existing = local[id];
      if (existing == null) {
        ids[id] = await _db
            .into(_db.chatConversations)
            .insert(
              companion.copyWith(
                syncId: Value(id),
                createdAt: Value(_date(item['createdAt'])),
                updatedAt: Value(updatedAt),
                archived: hasArchiveChange
                    ? Value(archived)
                    : const Value.absent(),
                archiveChangedAt: hasArchiveChange
                    ? Value(archiveChangedAt)
                    : const Value.absent(),
              ),
            );
        continue;
      }
      var update = const ChatConversationsCompanion();
      if (modifiedAt.isAfter(existing.modifiedAt ?? existing.createdAt)) {
        update = companion;
      }
      if (updatedAt.isAfter(existing.updatedAt)) {
        update = update.copyWith(updatedAt: Value(updatedAt));
      }
      final localArchiveChangedAt = existing.archiveChangedAt ?? 0;
      if (hasArchiveChange &&
          (archiveChangedAt > localArchiveChangedAt ||
              (archiveChangedAt == localArchiveChangedAt &&
                  archived &&
                  !existing.archived))) {
        update = update.copyWith(
          archived: Value(archived),
          archiveChangedAt: Value(archiveChangedAt),
        );
      }
      if (update != const ChatConversationsCompanion()) {
        await (_db.update(
          _db.chatConversations,
        )..where((t) => t.id.equals(existing.id))).write(update);
      }
    }
    return ids;
  }

  /// Adds artifact records from another device. Their files arrive through
  /// [ArtifactFileSync]; until then the library shows them as not found.
  Future<Map<String, String>> _mergeArtifacts(
    Object? raw,
    Map<String, int> conversationIds,
    Directory dir,
  ) async {
    final local = {
      for (final a in await _db.select(_db.chatArtifacts).get())
        if (a.syncId != null) a.syncId!: a,
    };
    final paths = {for (final e in local.entries) e.key: e.value.path};
    for (final item in raw is List ? raw : const []) {
      if (item is! Map || !_validId(item['id'])) continue;
      final id = item['id'] as String;
      final conversation = item['conversation'];
      final conversationId = conversation is String
          ? conversationIds[conversation]
          : null;
      final existing = local[id];
      if (existing != null) {
        if (existing.conversationId == null && conversationId != null) {
          await (_db.update(
            _db.chatArtifacts,
          )..where((t) => t.id.equals(existing.id))).write(
            ChatArtifactsCompanion(conversationId: Value(conversationId)),
          );
        }
        continue;
      }
      final name = item['name'];
      final mime = item['mimeType'];
      if (name is! String || mime is! String) continue;
      final String safeName;
      try {
        safeName = sanitizeArtifactName(name);
      } on ArtifactRejected {
        continue;
      }
      if (syncableArtifactTypes[artifactExtension(safeName)] != mime) continue;
      final path = syncedArtifactPath(dir, id, safeName);
      await _db
          .into(_db.chatArtifacts)
          .insert(
            ChatArtifactsCompanion.insert(
              syncId: Value(id),
              conversationId: Value(conversationId),
              name: safeName,
              path: path,
              mimeType: mime,
              createdAt: Value(_date(item['createdAt'])),
            ),
            mode: InsertMode.insertOrIgnore,
          );
      paths[id] = path;
    }
    return paths;
  }

  Future<void> _mergeMessages(
    Object? raw,
    Map<String, int> conversationIds,
    Map<String, String> artifactPaths,
  ) async {
    final known = {
      for (final m in await _db.select(_db.chatMessages).get())
        if (m.syncId != null) m.syncId!,
    };
    final touched = <int, DateTime>{};
    for (final item in raw is List ? raw : const []) {
      if (item is! Map || !_validId(item['id'])) continue;
      final id = item['id'] as String;
      if (known.contains(id)) continue;
      final conversation = item['conversation'];
      final conversationId = conversation is String
          ? conversationIds[conversation]
          : null;
      final role = item['role'];
      final content = item['content'];
      if (conversationId == null ||
          content is! String ||
          !const {'user', 'assistant', 'error'}.contains(role)) {
        continue;
      }
      final createdAt = _date(item['createdAt']);
      final metadata = item['metadata'];
      await _db
          .into(_db.chatMessages)
          .insert(
            ChatMessagesCompanion.insert(
              syncId: Value(id),
              conversationId: conversationId,
              role: role as String,
              content: content,
              metadataJson: Value(
                metadata is String
                    ? _localMetadata(metadata, artifactPaths)
                    : null,
              ),
              createdAt: Value(createdAt),
            ),
          );
      known.add(id);
      final last = touched[conversationId];
      if (last == null || createdAt.isAfter(last)) {
        touched[conversationId] = createdAt;
      }
    }
    for (final entry in touched.entries) {
      await (_db.update(_db.chatConversations)..where(
            (t) =>
                t.id.equals(entry.key) &
                t.updatedAt.isSmallerThanValue(entry.value),
          ))
          .write(ChatConversationsCompanion(updatedAt: Value(entry.value)));
    }
  }
}

/// Swaps this device's artifact paths for portable references and drops
/// image bytes, which are re-sent to the model only on the device that has
/// them.
String? _portableMetadata(String? json, Map<String, String> artifactRefs) {
  if (json == null) return null;
  final Object? decoded;
  try {
    decoded = jsonDecode(json);
  } on FormatException {
    return null;
  }
  if (decoded is! Map) return null;
  final out = Map<String, Object?>.from(decoded);
  final imagePath = out['imagePath'];
  if (imagePath is String && artifactRefs.containsKey(imagePath)) {
    out['imagePath'] = artifactRefs[imagePath];
  }
  final artifacts = out['artifacts'];
  if (artifacts is List) {
    out['artifacts'] = [
      for (final a in artifacts)
        if (a is Map &&
            a['path'] is String &&
            artifactRefs.containsKey(a['path']))
          {...a, 'path': artifactRefs[a['path']]}
        else
          a,
    ];
  }
  final attachments = out['attachments'];
  if (attachments is List) {
    out['attachments'] = [
      for (final a in attachments)
        if (a is Map && a['base64Data'] != null)
          {...a, 'base64Data': null}
        else
          a,
    ];
  }
  return jsonEncode(out);
}

String? _localMetadata(String json, Map<String, String> artifactPaths) {
  final Object? decoded;
  try {
    decoded = jsonDecode(json);
  } on FormatException {
    return null;
  }
  if (decoded is! Map) return null;
  String? resolve(Object? ref) {
    if (ref is! String || !ref.startsWith(_artifactRef)) return null;
    return artifactPaths[ref.substring(_artifactRef.length)];
  }

  final out = Map<String, Object?>.from(decoded);
  if (out['imagePath'] is String &&
      (out['imagePath'] as String).startsWith(_artifactRef)) {
    final local = resolve(out['imagePath']);
    if (local == null) {
      out.remove('imagePath');
    } else {
      out['imagePath'] = local;
    }
  }
  final artifacts = out['artifacts'];
  if (artifacts is List) {
    out['artifacts'] = [
      for (final a in artifacts)
        if (a is Map && resolve(a['path']) != null)
          {...a, 'path': resolve(a['path'])}
        else if (a is Map &&
            a['path'] is String &&
            (a['path'] as String).startsWith(_artifactRef))
          {...a}..remove('path')
        else
          a,
    ];
  }
  return jsonEncode(out);
}

/// Something [ArtifactFileSync] left out of a sync, and why.
class SkippedArtifact {
  const SkippedArtifact(this.name, this.reason);
  final String name;
  final String reason;
}

/// Syncs the bytes of the Artifacts library. Kept apart from the chat
/// history so that running out of storage stops new files from syncing,
/// not your conversations.
///
/// Every file is screened with [screenArtifactFile] before it is uploaded
/// and again before a downloaded one is written to disk, its SHA-256 is
/// checked, and it is only ever written inside the synced-artifacts folder.
/// Files are packed newest first while they fit in the account's remaining
/// quota (as last reported by the server); the server still enforces the
/// quota itself and refuses anything over it.
class ArtifactFileSync {
  ArtifactFileSync(
    this._db, {
    required this._budgetBytes,
    Future<Directory> Function()? syncedDirectory,
  }) : _syncedDirectory = syncedDirectory ?? defaultSyncedArtifactDirectory;

  final ChatDatabase _db;
  final int? Function() _budgetBytes;
  final Future<Directory> Function() _syncedDirectory;

  /// What the last export or import left out.
  List<SkippedArtifact> get skipped => List.unmodifiable(_skipped);
  final _skipped = <SkippedArtifact>[];

  final _cache = <String, _CachedFile>{};

  Stream<void> get changes => _db
      .tableUpdates(TableUpdateQuery.onAllTables([_db.chatArtifacts]))
      .map((_) {});

  Future<Object?> export() async {
    _skipped.clear();
    final rows =
        await (_db.select(_db.chatArtifacts)
              ..where((t) => t.isPrivate.not())
              ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
            .get();
    var budget = _budgetBytes();
    final files = <String, Object?>{};
    for (final row in rows) {
      final id = row.syncId;
      if (id == null) continue;
      final file = await _read(row);
      if (file == null) continue;
      if (file.rejection != null) {
        _skipped.add(SkippedArtifact(row.name, file.rejection!));
        continue;
      }
      final cost = file.size + file.size ~/ 20 + 512;
      if (budget != null) {
        if (cost > budget) {
          _skipped.add(SkippedArtifact(row.name, 'quota'));
          continue;
        }
        budget -= cost;
      }
      files[id] = {
        'name': file.name,
        'mimeType': row.mimeType,
        'sha256': file.sha256,
        'data': file.base64,
      };
    }
    final ordered = files.keys.toList()..sort();
    return {
      'format': 1,
      'files': {for (final k in ordered) k: files[k]},
    };
  }

  Future<_CachedFile?> _read(ChatArtifact row) async {
    final file = File(row.path);
    final FileStat stat;
    try {
      stat = await file.stat();
    } catch (_) {
      return null;
    }
    if (stat.type != FileSystemEntityType.file) return null;
    final key =
        '${row.path}|${stat.size}|${stat.modified.millisecondsSinceEpoch}';
    final cached = _cache[row.path];
    if (cached != null && cached.key == key) return cached;
    _CachedFile result;
    if (stat.size > maxSyncedArtifactBytes) {
      result = _CachedFile.rejected(key, 'too_large');
    } else {
      try {
        final name = sanitizeArtifactName(row.name);
        final bytes = await file.readAsBytes();
        screenArtifactFile(name: name, mimeType: row.mimeType, bytes: bytes);
        result = _CachedFile(
          key: key,
          name: name,
          size: bytes.length,
          sha256: sha256.convert(bytes).toString(),
          base64: base64Encode(bytes),
        );
      } on ArtifactRejected catch (e) {
        result = _CachedFile.rejected(key, e.reason);
      } on FileSystemException {
        return null;
      }
    }
    _cache[row.path] = result;
    return result;
  }

  Future<void> import(Object? data) async {
    _skipped.clear();
    if (data is! Map || data['format'] != 1 || data['files'] is! Map) {
      throw const FormatException('Unsupported artifact snapshot.');
    }
    final dir = await _syncedDirectory();
    final local = {
      for (final a in await _db.select(_db.chatArtifacts).get())
        if (a.syncId != null) a.syncId!: a,
    };
    for (final entry in (data['files'] as Map).entries) {
      final id = entry.key;
      final item = entry.value;
      if (!_validId(id) || item is! Map) continue;
      final rawName = item['name'];
      final mime = item['mimeType'];
      final hash = item['sha256'];
      final encoded = item['data'];
      if (rawName is! String ||
          mime is! String ||
          hash is! String ||
          encoded is! String) {
        continue;
      }
      final existing = local[id];
      if (existing != null && await File(existing.path).exists()) continue;
      try {
        if (encoded.length > maxSyncedArtifactBytes * 4 ~/ 3 + 4) {
          throw const ArtifactRejected('too_large');
        }
        final name = sanitizeArtifactName(rawName);
        final Uint8List bytes;
        try {
          bytes = base64Decode(encoded);
        } on FormatException {
          throw const ArtifactRejected('The file data is corrupt.');
        }
        if (sha256.convert(bytes).toString() != hash) {
          throw const ArtifactRejected('The file failed its integrity check.');
        }
        screenArtifactFile(name: name, mimeType: mime, bytes: bytes);
        final target = existing != null && p.isWithin(dir.path, existing.path)
            ? existing.path
            : syncedArtifactPath(dir, id as String, name);
        if (!p.isWithin(dir.path, target)) {
          throw const ArtifactRejected('Unsafe file location.');
        }
        await dir.create(recursive: true);
        final part = File('$target.part');
        await part.writeAsBytes(bytes, flush: true);
        await part.rename(target);
        if (existing == null) {
          await _db
              .into(_db.chatArtifacts)
              .insert(
                ChatArtifactsCompanion.insert(
                  syncId: Value(id as String),
                  name: name,
                  path: target,
                  mimeType: mime,
                ),
                mode: InsertMode.insertOrIgnore,
              );
        } else if (existing.path != target) {
          await (_db.update(_db.chatArtifacts)
                ..where((t) => t.id.equals(existing.id)))
              .write(ChatArtifactsCompanion(path: Value(target)));
        }
      } on ArtifactRejected catch (e) {
        debugPrint('Refused synced artifact $rawName: ${e.reason}');
        _skipped.add(SkippedArtifact(rawName, e.reason));
      }
    }
  }
}

class _CachedFile {
  _CachedFile({
    required this.key,
    required this.name,
    required this.size,
    required this.sha256,
    required this.base64,
  }) : rejection = null;

  _CachedFile.rejected(this.key, this.rejection)
    : name = '',
      size = 0,
      sha256 = '',
      base64 = '';

  final String key;
  final String name;
  final int size;
  final String sha256;
  final String base64;
  final String? rejection;
}

/// Bytes the Artifacts collection may use: what is left of the account's
/// quota once every other collection is counted, minus a reserve so new
/// chats and notes can still sync. Null when the account hasn't been
/// fetched yet, in which case the server's own quota check is the limit.
int? artifactSyncBudget({
  required int? quotaBytes,
  required int? usedBytes,
  required int currentArtifactBlobBytes,
}) {
  if (quotaBytes == null || usedBytes == null || quotaBytes <= 0) return null;
  final reserve = quotaBytes ~/ 10 < 256 * 1024 ? 256 * 1024 : quotaBytes ~/ 10;
  final free = quotaBytes - (usedBytes - currentArtifactBlobBytes) - reserve;
  return free < 0 ? 0 : free;
}

/// [ChatHistorySync] as a sync collection.
class AssistantChatsSyncCollection extends SyncCollection {
  AssistantChatsSyncCollection(this.sync, {required this.labelBuilder});
  final ChatHistorySync sync;
  final String Function() labelBuilder;

  @override
  String get id => kAssistantChatsCollectionId;
  @override
  String get label => labelBuilder();
  @override
  IconData get icon => Icons.forum_rounded;
  @override
  bool get mergeOnImport => true;
  @override
  Stream<void> get changes => sync.changes;
  @override
  bool get reportsEveryChange => true;
  @override
  Future<Object?> export() => sync.export();
  @override
  Future<void> import(Object? data) => sync.import(data);
}

/// [ArtifactFileSync] as a sync collection.
class AssistantArtifactsSyncCollection extends SyncCollection {
  AssistantArtifactsSyncCollection(this.sync, {required this.labelBuilder});
  final ArtifactFileSync sync;
  final String Function() labelBuilder;

  @override
  String get id => kAssistantArtifactsCollectionId;
  @override
  String get label => labelBuilder();
  @override
  IconData get icon => Icons.folder_copy_rounded;
  @override
  bool get mergeOnImport => true;
  @override
  Stream<void> get changes => sync.changes;

  /// A file changed outside luma, or room that came free in the account, is
  /// not reported and waits for the engine's own full comparison.
  @override
  bool get reportsEveryChange => true;
  @override
  Future<Object?> export() => sync.export();
  @override
  Future<void> import(Object? data) => sync.import(data);
}
