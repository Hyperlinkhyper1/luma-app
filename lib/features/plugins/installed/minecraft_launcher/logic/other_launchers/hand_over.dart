import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../../../../../l10n/current_l.dart';
import '../../data/minecraft_launcher_database.dart';
import '../../minecraft_launcher_repository.dart';
import '../content_folder.dart';
import '../external_instance_import.dart';
import '../instance_lock.dart';
import '../instance_mover.dart';
import '../launcher_prefs.dart';
import '../launcher_totals.dart';
import '../luma_client.dart';
import '../mc_paths.dart';
import '../memory_arguments.dart';
import '../quick_play.dart';
import '../safe_copy.dart';
import '../shared_game_settings.dart';
import '../version_change.dart';
import '../world_level.dart';
import 'installed_launchers.dart';
import 'other_launcher.dart';

/// Where luma took an instance's files, kept in luma's own folder for it.
class HandOverRecord {
  const HandOverRecord({
    required this.launcher,
    required this.root,
    required this.entry,
    this.setup,
    this.returning = false,
  });

  final ExternalLauncher launcher;
  final String root;
  final LauncherEntry entry;

  /// [OtherLauncher.setupOf] at the last [OtherLauncher.configure], null when
  /// that has not succeeded yet.
  final String? setup;

  /// Set before the first file goes back, so that a way back that was cut off
  /// is not taken for an instance that is still whole over there.
  final bool returning;

  HandOverRecord changed({String? setup, bool? returning}) => HandOverRecord(
    launcher: launcher,
    root: root,
    entry: entry,
    setup: setup ?? this.setup,
    returning: returning ?? this.returning,
  );

  static HandOverRecord? fromJson(Object? json) => switch (json) {
    {
      'launcher': final String launcher,
      'root': final String root,
      'id': final String id,
      'folder': final String folder,
      'gameDir': final String gameDir,
    } =>
      switch (ExternalLauncher.values.asNameMap()[launcher]) {
        final kind? => HandOverRecord(
          launcher: kind,
          root: root,
          entry: LauncherEntry(id: id, folder: folder, gameDir: gameDir),
          setup: json['setup'] as String?,
          returning: json['returning'] == true,
        ),
        null => null,
      },
    _ => null,
  };

  Map<String, dynamic> toJson() => {
    'launcher': launcher.name,
    'root': root,
    'id': entry.id,
    'folder': entry.folder,
    'gameDir': entry.gameDir,
    'setup': ?setup,
    if (returning) 'returning': true,
  };
}

/// Plays instances with another launcher. That launcher only knows its own
/// folders, so the instance's files move there and the instance plays from
/// there ([McInstances.linkedDir]) until they are brought back. Within one
/// drive that is a rename, across drives a copy.
///
/// The record is written before the first file moves and the link right after
/// the last, so a move that was cut off is recognised. [settle] then brings
/// everything back to luma.
class LauncherHandOver {
  LauncherHandOver(
    this.repository, {
    OtherLauncher Function(ExternalLauncher kind, Directory root)? launcherFor,
  }) : _launcherFor =
           launcherFor ??
           ((kind, root) => InstalledLaunchers.launcherFor(kind, root, null));

  final MinecraftLauncherRepository repository;
  final OtherLauncher Function(ExternalLauncher kind, Directory root)
  _launcherFor;

  static final _s = Platform.pathSeparator;
  static const recordFile = 'hand_over.json';
  static const _asideFolder = InstanceMover.asideFolder;

  /// Only luma needs these, so they never leave its folder.
  static const _lumaFiles = {
    'logs',
    'natives',
    '.mod_icons',
    '.luma-client.json',
    'world_data_packs.json',
    'world_maps',
    ExternalInstanceImporter.moveRecord,
    recordFile,
    _asideFolder,
  };

  static Future<File> _file(String instanceId) async =>
      File('${(await McPaths.ownDir(instanceId)).path}$_s$recordFile');

  static Future<HandOverRecord?> recordOf(String instanceId) async {
    try {
      final file = await _file(instanceId);
      if (!await file.exists()) return null;
      return HandOverRecord.fromJson(jsonDecode(await file.readAsString()));
    } on FormatException {
      return null;
    }
  }

  static Future<void> _save(String instanceId, HandOverRecord record) async =>
      OtherLauncher.writeWhole(
        await _file(instanceId),
        jsonEncode(record.toJson()),
      );

  static Future<void> _forget(String instanceId) async {
    final file = await _file(instanceId);
    if (await file.exists()) await file.delete();
  }

  /// The instances whose files are with another launcher than [except].
  Future<List<McInstance>> away({ExternalLauncher? except}) async => [
    for (final instance in await repository.watchInstances().first)
      if (await recordOf(instance.id) case final record?
          when record.launcher != except)
        instance,
  ];

  /// Starts [instance] with [launcher], after moving its files there the
  /// first time.
  Future<void> play(
    McInstance instance,
    OtherLauncher launcher, {
    QuickPlayTarget? quickPlay,
    int launches = 0,
    LauncherTotals? totals,
    void Function(String status, double? fraction)? onStatus,
    bool Function()? isCancelled,
  }) => InstanceLock.run(
    instance.id,
    () => _play(
      instance,
      launcher,
      quickPlay: quickPlay,
      launches: launches,
      totals: totals,
      onStatus: onStatus,
      isCancelled: isCancelled,
    ),
  );

  Future<void> _play(
    McInstance instance,
    OtherLauncher launcher, {
    required int launches,
    QuickPlayTarget? quickPlay,
    LauncherTotals? totals,
    void Function(String status, double? fraction)? onStatus,
    bool Function()? isCancelled,
  }) async {
    await _recover(instance.id);
    instance = await _fresh(instance);
    var record = await recordOf(instance.id);
    if (record == null && instance.linkedDir != null) {
      // Imported to play from the folder it was in. That launcher knows the
      // instance already, and its settings there are the player's.
      final gameDir = await McPaths.instanceDir(instance.id);
      final entry = await launcher.find(gameDir.path);
      if (entry == null) {
        throw OtherLauncherException(
          currentL.mcOtherElsewhere(instance.linkedDir!, launcher.name),
        );
      }
      final prefs = await LauncherPrefsStore.instance.load();
      await SharedGameSettings.prepareForLaunch(
        instanceId: instance.id,
        instanceDir: gameDir,
        prefs: prefs,
      );
      return launcher.start(entry, quickPlay: quickPlay);
    }

    onStatus?.call(
      currentL.mcOtherSettingUp(instance.name, launcher.name),
      null,
    );
    final stale =
        record != null &&
        (record.launcher != launcher.kind ||
            instance.linkedDir == null ||
            (!launcher.canReconfigure &&
                record.setup != launcher.setupOf(instance, null)));
    if (stale) {
      instance = await _bringBack(instance, onStatus: onStatus);
      record = null;
    }
    if (record == null) {
      await _checkClosed(launcher);
      (instance, record) = await _moveOut(
        instance,
        launcher,
        onStatus: onStatus,
        isCancelled: isCancelled,
      );
    }

    if (!await Directory(record.entry.gameDir).exists()) {
      throw LinkedFolderMissingException(record.entry.gameDir);
    }
    final client = launcher.takesClient
        ? await LumaClient.prepare(instance, launches: launches, totals: totals)
        : null;
    final tuned = await MemoryArguments.addedTo(instance);
    final setup = launcher.setupOf(tuned, client);
    if (record.setup != setup) {
      await _checkClosed(launcher);
      onStatus?.call(
        currentL.mcOtherSettingUp(instance.name, launcher.name),
        null,
      );
      await launcher.configure(
        record.entry,
        tuned,
        client: client,
        onStatus: onStatus,
      );
      await _save(instance.id, record.changed(setup: setup));
    }
    final prefs = await LauncherPrefsStore.instance.load();
    await SharedGameSettings.prepareForLaunch(
      instanceId: instance.id,
      instanceDir: Directory(record.entry.gameDir),
      prefs: prefs,
      includeLumaClient: client != null,
    );
    await launcher.start(record.entry, quickPlay: quickPlay);
  }

  static Future<void> _checkClosed(OtherLauncher launcher) async {
    if (launcher.canReconfigure && await launcher.isRunning()) {
      throw OtherLauncherException(currentL.mcOtherCloseFirst(launcher.name));
    }
  }

  Future<(McInstance, HandOverRecord)> _moveOut(
    McInstance instance,
    OtherLauncher launcher, {
    void Function(String status, double? fraction)? onStatus,
    bool Function()? isCancelled,
  }) async {
    final from = await McPaths.instanceDir(instance.id);
    await _checkFree(instance, from);
    final entry = await launcher.create(
      instance,
      onStatus: onStatus,
      isCancelled: isCancelled,
    );
    // That can have taken minutes.
    await _checkFree(instance, from);
    final record = HandOverRecord(
      launcher: launcher.kind,
      root: launcher.root.path,
      entry: entry,
    );
    await _save(instance.id, record);
    final skip = {..._lumaFiles, ?_iconName(instance, from)};
    try {
      await _move(
        from: from,
        to: Directory(entry.gameDir),
        skip: skip,
        onStatus: onStatus,
        onInPlace: () => repository.setLinkedDir(instance.id, entry.gameDir),
      );
    } on InstanceMoveException catch (e) {
      if (e.restored) {
        await _forget(instance.id);
        await launcher.remove(entry);
      }
      rethrow;
    }
    return (await _fresh(instance), record);
  }

  /// Moves the files of [instance] back into luma's folder. Does nothing for
  /// one that never left.
  Future<McInstance> bringBack(
    McInstance instance, {
    void Function(String status, double? fraction)? onStatus,
  }) => InstanceLock.run(instance.id, () async {
    await _recover(instance.id);
    return _bringBack(await _fresh(instance), onStatus: onStatus);
  });

  Future<McInstance> _bringBack(
    McInstance instance, {
    void Function(String status, double? fraction)? onStatus,
  }) async {
    final record = await recordOf(instance.id);
    if (record == null) return instance;
    final launcher = _launcherFor(record.launcher, Directory(record.root));
    final entry = record.entry;
    final from = Directory(entry.gameDir);
    final to = await McPaths.ownDir(instance.id);
    onStatus?.call(currentL.mcMovingBack(instance.name), null);
    if (!await from.exists()) throw LinkedFolderMissingException(from.path);
    await _checkClosed(launcher);
    await _checkFree(instance, from);
    // Mods the other launcher added or removed, while it is still known that
    // the folder decides.
    await ContentFolder.pickUpNewFilesLocked(
      repository: repository,
      instance: instance,
    );
    await _save(instance.id, record.changed(returning: true));
    try {
      await _move(
        from: from,
        to: to,
        skip: _staysThere(launcher, entry, instance, to),
        disabledMods: launcher.disabledMods(entry),
        onStatus: onStatus,
        onInPlace: () => repository.setLinkedDir(instance.id, null),
      );
    } on InstanceMoveException catch (e) {
      if (e.restored) await _save(instance.id, record);
      rethrow;
    }
    await _forget(instance.id);
    await launcher.remove(entry);
    return _fresh(instance);
  }

  /// What does not go back to luma: its own files, which never left, and the
  /// launcher's.
  static Set<String> _staysThere(
    OtherLauncher launcher,
    LauncherEntry entry,
    McInstance instance,
    Directory own,
  ) => {
    ..._lumaFiles,
    ...launcher.ownFiles,
    if (launcher.disabledMods(entry) case final disabled?)
      disabled.path.split(_s).last,
    ?_iconName(instance, own),
  };

  Future<void> _recover(String instanceId) async {
    // First here, because only this one knows [_launcherFor].
    await settle(instanceId);
    await VersionChange.recoverLocked(repository, instanceId);
  }

  /// Brings everything back to luma after a move that was cut off, in either
  /// direction: until then the files are in two places. For a caller that
  /// holds the [InstanceLock]; [VersionChange.recoverLocked] calls it too.
  Future<void> settle(String instanceId) async {
    final record = await recordOf(instanceId);
    if (record == null) return;
    final instance = await repository.watchInstance(instanceId).first;
    if (instance == null) return;
    if (instance.linkedDir != null && !record.returning) return;
    final launcher = _launcherFor(record.launcher, Directory(record.root));
    final entry = record.entry;
    final from = Directory(entry.gameDir);
    final to = await McPaths.ownDir(instanceId);
    if (await from.exists()) {
      await _checkClosed(launcher);
      await _checkFree(instance, from);
      await _checkFree(instance, to);
      await InstanceMover.finish(
        from: from,
        to: to,
        skip: _staysThere(launcher, entry, instance, to),
        disabledMods: launcher.disabledMods(entry),
        onInPlace: () => repository.setLinkedDir(instanceId, null),
      );
    } else if (!await Directory(p.rootPrefix(from.path)).exists()) {
      // Its drive is not connected, and may hold the only copy.
      throw LinkedFolderMissingException(from.path);
    } else {
      await repository.setLinkedDir(instanceId, null);
    }
    await _forget(instanceId);
    await launcher.remove(entry);
  }

  /// Whether luma's own folder of an instance holds files that had to make
  /// way for others.
  static Future<bool> hasSetAside(String instanceId) async => Directory(
    '${(await McPaths.ownDir(instanceId)).path}$_s$_asideFolder',
  ).exists();

  /// The caller's copy can be older than the last move.
  Future<McInstance> _fresh(McInstance instance) async =>
      await repository.watchInstance(instance.id).first ?? instance;

  static Future<void> _checkFree(McInstance instance, Directory gameDir) async {
    await checkNotInUse(instance.name, gameDir);
    await WorldLevelFile.refuseOpenWorlds(gameDir);
  }

  /// The game holds its log open for as long as it runs, and Windows refuses
  /// to rename a folder with an open file in it. Without this check a game at
  /// its title screen would lose its worlds halfway.
  static Future<void> checkNotInUse(
    String instanceName,
    Directory gameDir,
  ) async {
    final logs = Directory('${gameDir.path}${_s}logs');
    if (!await logs.exists()) return;
    try {
      final moved = await logs.rename('${logs.path}.luma-check');
      await SafeCopy.rename(moved, logs.path);
    } on FileSystemException {
      throw OtherLauncherException(currentL.mcOtherInUse(instanceName));
    }
  }

  /// The picture luma shows, when it is in [dir].
  static String? _iconName(McInstance instance, Directory dir) {
    final icon = instance.iconPath;
    return icon != null &&
            OtherLauncher.samePath(File(icon).parent.path, dir.path)
        ? icon.split(RegExp(r'[\\/]')).last
        : null;
  }

  /// [InstanceMover.move] into a folder that need not be empty: what is in
  /// the way there is set aside, and put back if the move fails.
  static Future<void> _move({
    required Directory from,
    required Directory to,
    required Set<String> skip,
    required Future<void> Function() onInPlace,
    Directory? disabledMods,
    void Function(String status, double? fraction)? onStatus,
  }) async {
    final aside = Directory(
      '${to.path}$_s$_asideFolder$_s${DateTime.now().millisecondsSinceEpoch}',
    );
    final moved = <(FileSystemEntity, String)>[];
    Future<void> putBack() async {
      for (final (entity, original) in moved.reversed) {
        try {
          await SafeCopy.rename(entity, original);
        } on FileSystemException {
          // It stays where it was set aside.
        }
      }
    }

    try {
      await for (final entity in from.list(followLinks: false)) {
        final name = entity.path.split(_s).last;
        if (skip.contains(name)) continue;
        final path = '${to.path}$_s$name';
        final there = switch (await FileSystemEntity.type(
          path,
          followLinks: false,
        )) {
          FileSystemEntityType.directory => Directory(path),
          FileSystemEntityType.file => File(path),
          FileSystemEntityType.link => Link(path),
          _ => null,
        };
        if (there == null) continue;
        if (await OtherLauncher.isEmptyTree(there)) {
          await there.delete(recursive: true);
          continue;
        }
        if (await OtherLauncher.isEmptyTree(entity)) {
          // Nothing to move, so what is there doesn't have to make way.
          skip = {...skip, name};
          continue;
        }
        await aside.create(recursive: true);
        moved.add((
          await SafeCopy.rename(there, '${aside.path}$_s$name'),
          path,
        ));
      }
    } on FileSystemException {
      await putBack();
      throw InstanceMoveException(from.path, restored: true);
    }
    try {
      await InstanceMover.move(
        from: from,
        to: to,
        skip: skip,
        disabledMods: disabledMods,
        onStatus: onStatus,
        onInPlace: onInPlace,
      );
    } on InstanceMoveException {
      await putBack();
      rethrow;
    }
  }
}
