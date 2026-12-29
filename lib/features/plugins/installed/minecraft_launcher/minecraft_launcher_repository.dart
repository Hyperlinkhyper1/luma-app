import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart';

import '../../../../l10n/current_l.dart';
import '../../../../security/authenticated_cipher.dart';
import '../../../../security/secure_secret_store.dart';
import '../../../../storage/storage_guard.dart';
import 'data/minecraft_launcher_database.dart';
import 'logic/external_play_stats.dart';
import 'logic/launcher_prefs.dart';
import 'logic/launcher_totals.dart';
import 'logic/mc_paths.dart';
import 'logic/offline_account_helper.dart';

class MinecraftLauncherRepository {
  MinecraftLauncherRepository(
    this._db, {
    SecureSecretStore? secretStore,
    this._loadDefaults,
  }) : _secretStore = secretStore ?? SecureSecretStore.instance {
    _ready = _open();
    _ready.ignore();
  }

  static const tokenKeyName = 'minecraft_launcher_tokens.key';
  static const _tokenPrefix = 'enc:v1:';
  final MinecraftLauncherDatabase _db;
  final SecureSecretStore _secretStore;

  /// The launcher settings a new instance starts with; without it the
  /// table's own defaults apply.
  final Future<LauncherPrefs> Function()? _loadDefaults;
  late final Future<void> _ready;
  late final Uint8List _tokenKey;

  Future<void> _open() async {
    final accounts = await _db.select(_db.mcAccounts).get();
    _tokenKey = await _secretStore.loadKey(
      tokenKeyName,
      hasEncryptedData: () async => accounts.any(
        (account) =>
            _isEncrypted(account.accessToken) ||
            _isEncrypted(account.refreshToken),
      ),
    );
    await _db.transaction(() async {
      for (final account in accounts) {
        if (account.type != 'microsoft') continue;
        if (_secretStore.lostKeys.contains(tokenKeyName) &&
            (_isEncrypted(account.accessToken) ||
                _isEncrypted(account.refreshToken)) &&
            requiresSignIn(_decodeAccount(account))) {
          await (_db.update(
            _db.mcAccounts,
          )..where((table) => table.id.equals(account.id))).write(
            const McAccountsCompanion(
              accessToken: Value(null),
              refreshToken: Value(null),
              accessTokenExpiresAt: Value(null),
            ),
          );
          continue;
        }
        final access = _migrateToken(
          account.accessToken,
          account.uuid,
          'access',
        );
        final refresh = _migrateToken(
          account.refreshToken,
          account.uuid,
          'refresh',
        );
        if (access != account.accessToken || refresh != account.refreshToken) {
          await (_db.update(
            _db.mcAccounts,
          )..where((table) => table.id.equals(account.id))).write(
            McAccountsCompanion(
              accessToken: Value(access),
              refreshToken: Value(refresh),
            ),
          );
        }
      }
    });
  }

  static bool _isEncrypted(String? token) => token?.startsWith('enc:') ?? false;

  String? _migrateToken(String? token, String uuid, String kind) =>
      token == null || _isEncrypted(token)
      ? token
      : _sealToken(token, uuid, kind);

  String _sealToken(String token, String uuid, String kind) =>
      '$_tokenPrefix${base64Encode(AuthenticatedCipher.seal(utf8.encode(token), _tokenKey, 'luma-minecraft:$uuid:$kind'))}';

  String? _openToken(String? token, String uuid, String kind) {
    if (token == null) return null;
    if (!token.startsWith(_tokenPrefix)) {
      throw const FormatException('Unsupported Minecraft token envelope');
    }
    return utf8.decode(
      AuthenticatedCipher.open(
        base64Decode(token.substring(_tokenPrefix.length)),
        _tokenKey,
        'luma-minecraft:$uuid:$kind',
      ),
    );
  }

  McAccount _decodeAccount(McAccount account) {
    if (account.type != 'microsoft') return account;
    try {
      return account.copyWith(
        accessToken: Value(
          _openToken(account.accessToken, account.uuid, 'access'),
        ),
        refreshToken: Value(
          _openToken(account.refreshToken, account.uuid, 'refresh'),
        ),
      );
    } catch (_) {
      return account.copyWith(
        accessToken: const Value(null),
        refreshToken: const Value(null),
        accessTokenExpiresAt: const Value(null),
      );
    }
  }

  static bool requiresSignIn(McAccount account) =>
      account.type == 'microsoft' &&
      ((account.accessToken?.isEmpty ?? true) ||
          (account.refreshToken?.isEmpty ?? true));

  /// A random, folder-name-safe id used both as the instance's primary key
  /// and its directory name under `minecraft/instances/`.
  static String newInstanceId() {
    final rand = Random.secure();
    final bytes = List<int>.generate(16, (_) => rand.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  // â”€â”€ Accounts â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

  Stream<List<McAccount>> watchAccounts() async* {
    await _ready;
    final query = _db.select(_db.mcAccounts)
      ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]);
    yield* query.watch().map((rows) => rows.map(_decodeAccount).toList());
  }

  Stream<McAccount?> watchActiveAccount() async* {
    await _ready;
    final query = _db.select(_db.mcAccounts)
      ..where((t) => t.isActive.equals(true));
    yield* query.watchSingleOrNull().map((row) {
      if (row == null) return null;
      final account = _decodeAccount(row);
      return requiresSignIn(account) ? null : account;
    });
  }

  /// Whether any Microsoft account has ever been added on this device. A
  /// successful Microsoft sign-in already fails with
  /// [MicrosoftAuthException] when the account doesn't own Minecraft (see
  /// `microsoft_auth_client.dart`'s profile-lookup 404 check), so its
  /// presence here is the ownership proof offline accounts piggyback on.
  Future<bool> hasVerifiedOwnership() async {
    await _ready;
    final row =
        await (_db.select(_db.mcAccounts)
              ..where((t) => t.type.equals('microsoft'))
              ..limit(1))
            .getSingleOrNull();
    return row != null;
  }

  /// Adds a local offline profile. luma never bundles or authorises the
  /// game itself, so this only works once at least one Microsoft account
  /// that owns Minecraft has been added on this device â€” offline mode is
  /// then just a convenience for playing without a network connection, not
  /// a way to skip proving ownership. Throws [StateError] otherwise.
  Future<int> addOfflineAccount(String username) async {
    if (!await hasVerifiedOwnership()) {
      throw StateError(currentL.minecraftLauncherOfflineNeedsMicrosoft);
    }
    final id = await _db
        .into(_db.mcAccounts)
        .insert(
          McAccountsCompanion.insert(
            type: 'offline',
            username: username,
            uuid: offlinePlayerUuid(username),
          ),
        );
    final hasActive = await (_db.select(
      _db.mcAccounts,
    )..where((t) => t.isActive.equals(true))).getSingleOrNull();
    if (hasActive == null) await setActiveAccount(id);
    StorageGuard.instance.scheduleRefresh();
    return id;
  }

  Future<int> addOrUpdateMicrosoftAccount({
    required String username,
    required String uuid,
    required String accessToken,
    required String refreshToken,
    required DateTime accessTokenExpiresAt,
    String? avatarUrl,
  }) async {
    await _ready;
    final encryptedAccess = _sealToken(accessToken, uuid, 'access');
    final encryptedRefresh = _sealToken(refreshToken, uuid, 'refresh');
    final existing =
        await (_db.select(_db.mcAccounts)
              ..where((t) => t.type.equals('microsoft') & t.uuid.equals(uuid)))
            .getSingleOrNull();
    if (existing != null) {
      await (_db.update(
        _db.mcAccounts,
      )..where((t) => t.id.equals(existing.id))).write(
        McAccountsCompanion(
          username: Value(username),
          accessToken: Value(encryptedAccess),
          refreshToken: Value(encryptedRefresh),
          accessTokenExpiresAt: Value(accessTokenExpiresAt),
          avatarUrl: Value(avatarUrl),
        ),
      );
      StorageGuard.instance.scheduleRefresh();
      return existing.id;
    }
    final id = await _db
        .into(_db.mcAccounts)
        .insert(
          McAccountsCompanion.insert(
            type: 'microsoft',
            username: username,
            uuid: uuid,
            accessToken: Value(encryptedAccess),
            refreshToken: Value(encryptedRefresh),
            accessTokenExpiresAt: Value(accessTokenExpiresAt),
            avatarUrl: Value(avatarUrl),
          ),
        );
    final hasActive = await (_db.select(
      _db.mcAccounts,
    )..where((t) => t.isActive.equals(true))).getSingleOrNull();
    if (hasActive == null) await setActiveAccount(id);
    StorageGuard.instance.scheduleRefresh();
    return id;
  }

  Future<void> setActiveAccount(int id) async {
    await _ready;
    await _db
        .update(_db.mcAccounts)
        .write(const McAccountsCompanion(isActive: Value(false)));
    await (_db.update(_db.mcAccounts)..where((t) => t.id.equals(id))).write(
      const McAccountsCompanion(isActive: Value(true)),
    );
  }

  Future<void> deleteAccount(int id) async {
    await _ready;
    await (_db.delete(_db.mcAccounts)..where((t) => t.id.equals(id))).go();
  }

  // â”€â”€ Instances â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

  Stream<List<McInstance>> watchInstances() {
    final query = _db.select(_db.mcInstances)
      ..orderBy([(t) => OrderingTerm.desc(t.lastPlayedAt)]);
    return query.watch().map((rows) {
      rows.forEach(_shareFolder);
      return rows;
    });
  }

  Stream<McInstance?> watchInstance(String id) {
    final query = _db.select(_db.mcInstances)..where((t) => t.id.equals(id));
    return query.watchSingleOrNull().map((row) {
      if (row != null) _shareFolder(row);
      return row;
    });
  }

  /// Tells [McPaths] where an instance lives before anyone gets to use it.
  static void _shareFolder(McInstance instance) =>
      McPaths.setLinkedFolder(instance.id, instance.linkedDir);

  /// [linkedDir] makes the instance play from another launcher's folder.
  Future<String> createInstance({
    required String name,
    required String versionId,
    String loader = 'vanilla',
    String? loaderVersion,
    String? linkedDir,
  }) async {
    final id = newInstanceId();
    McPaths.setLinkedFolder(id, linkedDir);
    final defaults = await _loadDefaults?.call();
    final jvmArgs = defaults?.jvmArgs.trim() ?? '';
    await _db
        .into(_db.mcInstances)
        .insert(
          McInstancesCompanion.insert(
            id: id,
            name: name,
            versionId: versionId,
            loader: Value(loader),
            loaderVersion: Value(loaderVersion),
            minMemoryMb: Value.absentIfNull(defaults?.minMemoryMb),
            maxMemoryMb: Value.absentIfNull(defaults?.maxMemoryMb),
            resolutionWidth: Value.absentIfNull(defaults?.resolutionWidth),
            resolutionHeight: Value.absentIfNull(defaults?.resolutionHeight),
            fullscreen: Value.absentIfNull(defaults?.fullscreen),
            jvmArgs: Value(jvmArgs.isEmpty ? null : jvmArgs),
            linkedDir: Value(linkedDir),
          ),
        );
    StorageGuard.instance.scheduleRefresh();
    return id;
  }

  /// Adds [source] again as [id]: the same settings and installed-content
  /// records, but its own playtime and history. The files are copied
  /// separately, before this is called.
  Future<void> insertInstanceCopy({
    required McInstance source,
    required String id,
    required String name,
    String? iconPath,
  }) async {
    await _db.transaction(() async {
      await _db
          .into(_db.mcInstances)
          .insert(
            source
                .copyWith(
                  id: id,
                  name: name,
                  iconPath: Value(iconPath),
                  linkedDir: const Value(null),
                  pinned: false,
                  createdAt: DateTime.now(),
                  lastPlayedAt: const Value(null),
                  totalPlayTimeSeconds: 0,
                )
                .toCompanion(true),
          );
      final content = await (_db.select(
        _db.mcInstalledMods,
      )..where((t) => t.instanceId.equals(source.id))).get();
      for (final item in content) {
        await _db
            .into(_db.mcInstalledMods)
            .insert(
              item
                  .toCompanion(true)
                  .copyWith(id: const Value.absent(), instanceId: Value(id)),
            );
      }
    });
    StorageGuard.instance.scheduleRefresh();
  }

  /// Points an instance at a folder in another launcher, or with null back at
  /// luma's own. The files have to be there already.
  Future<void> setLinkedDir(String id, String? path) async {
    await (_db.update(_db.mcInstances)..where((t) => t.id.equals(id))).write(
      McInstancesCompanion(linkedDir: Value(path)),
    );
    McPaths.setLinkedFolder(id, path);
  }

  /// Every group name in use, for the pickers.
  Future<List<String>> instanceGroups() async {
    final rows = await _db.select(_db.mcInstances).get();
    return {
      for (final row in rows)
        if (row.groupName case final String group) group,
    }.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  Future<void> setPinned(String id, bool pinned) =>
      (_db.update(_db.mcInstances)..where((t) => t.id.equals(id))).write(
        McInstancesCompanion(pinned: Value(pinned)),
      );

  Future<void> changeVersion(
    String id, {
    required String versionId,
    required String loader,
    String? loaderVersion,
  }) => (_db.update(_db.mcInstances)..where((t) => t.id.equals(id))).write(
    McInstancesCompanion(
      versionId: Value(versionId),
      loader: Value(loader),
      loaderVersion: Value(loader == 'vanilla' ? null : loaderVersion),
    ),
  );

  /// Writes a version change whose files are in place, all at once.
  Future<void> finishVersionChange(
    String id, {
    required String versionId,
    required String loader,
    required String? loaderVersion,
    required Map<int, McInstalledModsCompanion> changed,
    required List<int> removed,
    required List<McInstalledModsCompanion> added,
  }) async {
    await _db.transaction(() async {
      for (final MapEntry(key: row, value: change) in changed.entries) {
        await (_db.update(
          _db.mcInstalledMods,
        )..where((t) => t.id.equals(row))).write(change);
      }
      await (_db.delete(
        _db.mcInstalledMods,
      )..where((t) => t.id.isIn(removed))).go();
      for (final item in added) {
        await _db.into(_db.mcInstalledMods).insert(item);
      }
      await changeVersion(
        id,
        versionId: versionId,
        loader: loader,
        loaderVersion: loaderVersion,
      );
    });
    StorageGuard.instance.scheduleRefresh();
  }

  /// A null argument leaves that setting as it is; an empty string clears
  /// the optional text ones.
  Future<void> updateInstanceSettings(
    String id, {
    String? name,
    int? minMemoryMb,
    int? maxMemoryMb,
    String? jvmArgs,
    String? javaPath,
    int? resolutionWidth,
    int? resolutionHeight,
    bool? fullscreen,
    String? iconPath,
    String? groupName,
    String? notes,
  }) {
    Value<String?> text(String? value) => value == null
        ? const Value.absent()
        : Value(value.trim().isEmpty ? null : value.trim());
    return (_db.update(_db.mcInstances)..where((t) => t.id.equals(id))).write(
      McInstancesCompanion(
        name: name == null ? const Value.absent() : Value(name),
        minMemoryMb: minMemoryMb == null
            ? const Value.absent()
            : Value(minMemoryMb),
        maxMemoryMb: maxMemoryMb == null
            ? const Value.absent()
            : Value(maxMemoryMb),
        jvmArgs: text(jvmArgs),
        javaPath: text(javaPath),
        groupName: text(groupName),
        notes: text(notes),
        resolutionWidth: resolutionWidth == null
            ? const Value.absent()
            : Value(resolutionWidth),
        resolutionHeight: resolutionHeight == null
            ? const Value.absent()
            : Value(resolutionHeight),
        fullscreen: fullscreen == null
            ? const Value.absent()
            : Value(fullscreen),
        iconPath: iconPath == null ? const Value.absent() : Value(iconPath),
      ),
    );
  }

  Future<void> markLaunched(String id) {
    return (_db.update(_db.mcInstances)..where((t) => t.id.equals(id))).write(
      McInstancesCompanion(lastPlayedAt: Value(DateTime.now())),
    );
  }


  Future<void> deleteInstance(String id) async {
    await (_db.delete(
      _db.mcLaunchHistory,
    )..where((t) => t.instanceId.equals(id))).go();
    await (_db.delete(
      _db.mcInstalledMods,
    )..where((t) => t.instanceId.equals(id))).go();
    await (_db.delete(_db.mcInstances)..where((t) => t.id.equals(id))).go();
  }

  // â”€â”€ Launch history â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

  Future<int> recordLaunchStart(String instanceId) {
    final future = _db
        .into(_db.mcLaunchHistory)
        .insert(
          McLaunchHistoryCompanion.insert(
            instanceId: instanceId,
            startedAt: DateTime.now(),
          ),
        );
    StorageGuard.instance.scheduleRefresh();
    return future;
  }

  /// Closes a session that reached the game and adds it to the instance's
  /// playtime. [startedAt] is when the game itself came up: the row was
  /// written before the download and setup steps, which are not play time.
  Future<void> finishSession(
    int launchId, {
    required DateTime startedAt,
    required int exitCode,
    required String logFilePath,
  }) => _db.transaction(() async {
    final row = await (_db.select(
      _db.mcLaunchHistory,
    )..where((t) => t.id.equals(launchId))).getSingleOrNull();
    if (row == null) return;
    await (_db.update(_db.mcLaunchHistory)
          ..where((t) => t.id.equals(launchId)))
        .write(McLaunchHistoryCompanion(startedAt: Value(startedAt)));
    await recordLaunchEnd(
      launchId,
      exitCode: exitCode,
      logFilePath: logFilePath,
    );
    final seconds = DateTime.now().difference(startedAt).inSeconds;
    final instance = await (_db.select(
      _db.mcInstances,
    )..where((t) => t.id.equals(row.instanceId))).getSingleOrNull();
    if (instance == null || seconds <= 0) return;
    await (_db.update(
      _db.mcInstances,
    )..where((t) => t.id.equals(instance.id))).write(
      McInstancesCompanion(
        totalPlayTimeSeconds: Value(instance.totalPlayTimeSeconds + seconds),
      ),
    );
  });

  /// Every finished session that reached the game, newest first.
  Stream<List<McLaunchHistoryData>> watchSessions() {
    final query = _db.select(_db.mcLaunchHistory)
      ..where((t) => t.endedAt.isNotNull() & t.logFilePath.isNotNull())
      ..orderBy([(t) => OrderingTerm.desc(t.startedAt)]);
    return query.watch();
  }

  Future<void> recordLaunchEnd(
    int launchId, {
    int? exitCode,
    String? logFilePath,
  }) {
    return (_db.update(
      _db.mcLaunchHistory,
    )..where((t) => t.id.equals(launchId))).write(
      McLaunchHistoryCompanion(
        endedAt: Value(DateTime.now()),
        exitCode: exitCode == null ? const Value.absent() : Value(exitCode),
        logFilePath: logFilePath == null
            ? const Value.absent()
            : Value(logFilePath),
      ),
    );
  }

  Stream<List<McLaunchHistoryData>> watchLaunchHistory(String instanceId) {
    final query = _db.select(_db.mcLaunchHistory)
      ..where((t) => t.instanceId.equals(instanceId))
      ..orderBy([(t) => OrderingTerm.desc(t.startedAt)]);
    return query.watch();
  }

  /// Playtime brought over from other launchers, most played first.
  Stream<List<McImportedStat>> watchImportedStats() {
    final query = _db.select(_db.mcImportedStats)
      ..orderBy([(t) => OrderingTerm.desc(t.playTimeSeconds)]);
    return query.watch();
  }

  /// All instances together, for the Luma Client.
  Future<LauncherTotals> launcherTotals() async {
    final instances = await watchInstances().first;
    final imported = await _db.select(_db.mcImportedStats).get();
    final launches = await _db.select(_db.mcLaunchHistory).get();
    final accounts = await _db.select(_db.mcAccounts).get();
    final saves = <String>[];
    for (final instance in instances) {
      try {
        final folder = await McPaths.instanceDir(instance.id);
        saves.add('${folder.path}${Platform.pathSeparator}saves');
      } on LinkedFolderMissingException {
        // Its worlds are gone with it; its playtime still counts.
      }
    }
    return LauncherTotals(
      playTimeSeconds:
          instances.fold(0, (sum, i) => sum + i.totalPlayTimeSeconds) +
          imported.fold(0, (sum, i) => sum + i.playTimeSeconds),
      launches: launches.length,
      instances: instances.length,
      saves: saves,
      players: [for (final account in accounts) account.uuid],
    );
  }

  /// Adds [stats] to the overall figures. An instance imported before is
  /// updated, and its playtime never goes down: hours that were played stay
  /// played when the other launcher forgets them.
  Future<void> importStats(Iterable<ExternalPlayStats> stats) =>
      _db.transaction(() async {
        final table = _db.mcImportedStats;
        for (final item in stats) {
          final known =
              await (_db.select(table)..where(
                    (t) =>
                        t.launcher.equals(item.launcher.name) &
                        t.sourceKey.equals(item.sourceKey),
                  ))
                  .getSingleOrNull();
          if (known != null && known.playTimeSeconds > item.playTimeSeconds) {
            continue;
          }
          await _db
              .into(table)
              .insertOnConflictUpdate(
                McImportedStatsCompanion.insert(
                  launcher: item.launcher.name,
                  sourceKey: item.sourceKey,
                  name: item.name,
                  playTimeSeconds: item.playTimeSeconds,
                  lastPlayedAt: Value(item.lastPlayedAt),
                ),
              );
        }
      });

  /// Takes everything imported from one launcher out of the figures again.
  /// [launcher] is the name stored in the rows.
  Future<void> removeImportedStats(String launcher) => (_db.delete(
    _db.mcImportedStats,
  )..where((t) => t.launcher.equals(launcher))).go();

  // â”€â”€ Installed mods/resource packs/shader packs/datapacks â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

  Stream<List<McInstalledMod>> watchInstalledContent(
    String instanceId, {
    String? kind,
  }) {
    final query = _db.select(_db.mcInstalledMods)
      ..where((t) => t.instanceId.equals(instanceId))
      ..orderBy([(t) => OrderingTerm.asc(t.fileName)]);
    if (kind != null) query.where((t) => t.kind.equals(kind));
    return query.watch();
  }

  Future<bool> isProjectInstalled(String instanceId, String projectId) async {
    final row =
        await (_db.select(_db.mcInstalledMods)..where(
              (t) =>
                  t.instanceId.equals(instanceId) &
                  t.projectId.equals(projectId),
            ))
            .getSingleOrNull();
    return row != null;
  }

  Future<int> recordInstalledContent({
    required String instanceId,
    String? projectId,
    String? versionId,
    String? projectName,
    String? projectIconUrl,
    required String fileName,
    String? sha1,
    String kind = 'mod',
    String? category,
  }) {
    final future = _db
        .into(_db.mcInstalledMods)
        .insert(
          McInstalledModsCompanion.insert(
            instanceId: instanceId,
            projectId: Value(projectId),
            versionId: Value(versionId),
            projectName: Value(projectName),
            projectIconUrl: Value(projectIconUrl),
            fileName: fileName,
            sha1: Value(sha1),
            kind: Value(kind),
            category: Value(category),
          ),
        );
    StorageGuard.instance.scheduleRefresh();
    return future;
  }

  Future<List<McInstalledMod>> installedContent(String instanceId) =>
      (_db.select(
        _db.mcInstalledMods,
      )..where((t) => t.instanceId.equals(instanceId))).get();

  Future<void> setContentEnabled(int id, bool enabled) {
    return (_db.update(_db.mcInstalledMods)..where((t) => t.id.equals(id)))
        .write(McInstalledModsCompanion(enabled: Value(enabled)));
  }

  /// Puts these items under [category], or under none with null.
  Future<void> setContentCategory(Iterable<int> ids, String? category) =>
      (_db.update(_db.mcInstalledMods)..where((t) => t.id.isIn(ids))).write(
        McInstalledModsCompanion(category: Value(category)),
      );

  Future<void> deleteInstalledContent(int id) =>
      (_db.delete(_db.mcInstalledMods)..where((t) => t.id.equals(id))).go();
}
