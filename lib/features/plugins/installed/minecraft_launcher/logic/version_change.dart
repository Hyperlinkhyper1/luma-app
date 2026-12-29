import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;

import '../../../../../l10n/current_l.dart';
import '../data/minecraft_launcher_database.dart';
import '../minecraft_launcher_repository.dart';
import 'active_launch_registry.dart';
import 'download_manager.dart';
import 'external_instance_import.dart';
import 'instance_lock.dart';
import 'mc_paths.dart';
import 'mod_installer.dart';
import 'modrinth_api_client.dart';
import 'other_launchers/hand_over.dart';
import 'other_launchers/other_launcher.dart';
import 'safe_path.dart';
import 'version_plan.dart';
import 'world_level.dart';
import 'world_reader.dart';

class VersionChangeException implements Exception {
  const VersionChangeException(this.message, {this.restored = true});
  final String message;

  /// Whether every file is where it was.
  final bool restored;

  @override
  String toString() => message;
}

/// Carries out a [VersionPlan], all or nothing.
///
/// Everything new is downloaded next to the instance's files first. Then a
/// journal of every rename is written, the files are renamed, and one database
/// transaction moves the instance to its new version. That transaction is the
/// turning point: when something goes wrong or luma is closed before it, the
/// journal is read backwards and every file returns; after it, only what was
/// set aside is left to delete. Nothing of the player is deleted earlier.
class VersionChange {
  const VersionChange._();

  /// In the game folder, so that a rename never has to cross drives.
  static const folder = '.luma-version-change';
  static const _journal = '$folder/journal.json';

  static Future<void> apply({
    required MinecraftLauncherRepository repository,
    required VersionPlan plan,
    required Map<int, LeftOutChoice> choices,
    required bool backUpWorlds,
    void Function(String status, double? fraction)? onStatus,
  }) => InstanceLock.run(plan.instance.id, () async {
    final id = plan.instance.id;
    await recoverLocked(repository, id);
    final gameDir = await McPaths.instanceDir(id);
    await _checkReady(repository, plan, gameDir);
    try {
      final incoming = await _download(plan, gameDir, onStatus);
      if (backUpWorlds) {
        for (final (i, world) in plan.worlds.indexed) {
          onStatus?.call(
            currentL.mcVersionBackingUp(world.name),
            i / plan.worlds.length,
          );
          await WorldReader.backupWorld(id, world.folderName);
        }
      }
      onStatus?.call(currentL.mcVersionApplying, null);
      // All of that can take minutes.
      await _checkReady(repository, plan, gameDir);
      final moves = await _movesFor(plan, choices, gameDir, incoming);
      await _write(gameDir, plan.target, moves);
      for (final (from, to) in moves) {
        await _rename(gameDir, from, to);
      }
      await repository.finishVersionChange(
        id,
        versionId: plan.target.versionId,
        loader: plan.target.loader,
        loaderVersion: plan.target.loaderVersion,
        changed: {
          for (final u in plan.updates)
            u.item.id: _row(u.project, u.version, u.item.kind),
          for (final out in plan.leftOut)
            if (_choice(choices, out) == LeftOutChoice.disable)
              out.item.id: const McInstalledModsCompanion(
                enabled: Value(false),
              ),
        },
        removed: [
          for (final out in plan.leftOut)
            if (_choice(choices, out) == LeftOutChoice.remove) out.item.id,
        ],
        added: [
          for (final dep in plan.added)
            _row(
              dep.project,
              dep.version,
              dep.project.projectType,
            ).copyWith(instanceId: Value(id)),
        ],
      );
    } catch (_) {
      await recoverLocked(repository, id);
      rethrow;
    }
    try {
      await recoverLocked(repository, id);
    } catch (_) {
      // The change is made. What is left over goes the next time.
    }
  });

  /// Finishes or undoes a change that was cut off, or a move to or from
  /// another launcher. Safe to call at any time, and has to be done before the
  /// files of an instance are used.
  static Future<void> recover(
    MinecraftLauncherRepository repository,
    String instanceId,
  ) => InstanceLock.run(
    instanceId,
    () => recoverLocked(repository, instanceId),
  );

  /// [recover] for a caller that holds the [InstanceLock].
  static Future<void> recoverLocked(
    MinecraftLauncherRepository repository,
    String instanceId,
  ) async {
    await LauncherHandOver(repository).settle(instanceId);
    await ExternalInstanceImporter.finishMove(instanceId);
    final Directory gameDir;
    try {
      gameDir = await McPaths.instanceDir(instanceId);
    } on LinkedFolderMissingException {
      return;
    }
    final stage = Directory(_at(gameDir, folder));
    if (!await stage.exists()) return;
    final journal = File(_at(gameDir, _journal));
    if (await journal.exists()) {
      final (target, moves) = await _read(journal);
      final instance = await repository.watchInstance(instanceId).first;
      if (instance == null) return;
      if (!target.isWhereItIs(instance)) {
        for (final (from, to) in moves.reversed) {
          final original = _at(gameDir, from);
          final moved = File(_at(gameDir, to));
          // Not renamed yet, or already back.
          if (!await moved.exists()) continue;
          var place = original;
          if (await File(original).exists()) {
            if (!to.startsWith('$folder/old/')) continue;
            // Someone put a file there since. Both stay.
            place = '$original.${DateTime.now().millisecondsSinceEpoch}.old';
          }
          try {
            await moved.rename(place);
          } on FileSystemException {
            throw VersionChangeException(
              currentL.mcVersionUndoFailed(stage.path),
              restored: false,
            );
          }
        }
      }
      await journal.delete();
    }
    try {
      await stage.delete(recursive: true);
    } on FileSystemException {
      // Without a journal it is only leftovers, which go the next time.
    }
  }

  static LeftOutChoice _choice(
    Map<int, LeftOutChoice> choices,
    LeftOutMod mod,
  ) => choices[mod.item.id] ?? LeftOutChoice.disable;

  static McInstalledModsCompanion _row(
    ModrinthProject project,
    ModrinthVersion version,
    String kind,
  ) {
    final file = version.primaryFile;
    return McInstalledModsCompanion(
      projectId: Value(project.id),
      versionId: Value(version.id),
      projectName: Value(project.title),
      projectIconUrl: Value(project.iconUrl),
      fileName: Value(file.filename),
      sha1: Value(file.sha1.isEmpty ? null : file.sha1),
      kind: Value(kind),
    );
  }

  /// A path in the journal always has forward slashes and starts in the game
  /// folder. The journal is a file like any other in there, so a modpack could
  /// have brought its own.
  static String _at(Directory gameDir, String relative) =>
      safeJoin(gameDir.path, relative) ??
      (throw VersionChangeException(currentL.mcModUnsafeFileName(relative)));

  static Future<void> _checkReady(
    MinecraftLauncherRepository repository,
    VersionPlan plan,
    Directory gameDir,
  ) async {
    final instance = await repository.watchInstance(plan.instance.id).first;
    if (instance == null ||
        instance.versionId != plan.instance.versionId ||
        instance.loader != plan.instance.loader ||
        instance.loaderVersion != plan.instance.loaderVersion ||
        instance.linkedDir != plan.instance.linkedDir ||
        !_same(await repository.installedContent(instance.id), plan.content)) {
      throw VersionChangeException(currentL.mcVersionStale);
    }
    if (ActiveLaunchRegistry.instance.isRunning(instance.id)) {
      throw VersionChangeException(currentL.mcLauncherCloseGameFirst);
    }
    // Another launcher can have started it, and it may not be in a world yet.
    await LauncherHandOver.checkNotInUse(instance.name, gameDir);
    await WorldLevelFile.refuseOpenWorlds(gameDir);
  }

  static bool _same(List<McInstalledMod> now, List<McInstalledMod> then) {
    Set<(int, String, String?, bool)> keys(List<McInstalledMod> items) => {
      for (final i in items) (i.id, i.fileName, i.versionId, i.enabled),
    };
    return now.length == then.length &&
        keys(now).containsAll(keys(then));
  }

  /// Returns the staged path of every new file and where it belongs.
  static Future<List<(String, String)>> _download(
    VersionPlan plan,
    Directory gameDir,
    void Function(String status, double? fraction)? onStatus,
  ) async {
    final incoming = <(String, String)>[];
    final items = <DownloadItem>[];
    void add(ModrinthVersion version, String kind, bool enabled) {
      final file = version.primaryFile;
      final staged = '$folder/new/${items.length}';
      items.add(
        DownloadItem(
          url: file.url,
          destPath: _at(gameDir, staged),
          sha1: file.sha1.isEmpty ? null : file.sha1,
          size: file.size,
          label: file.filename,
        ),
      );
      incoming.add((
        staged,
        '${contentFolderFor(kind)}/${file.filename}${enabled ? '' : '.disabled'}',
      ));
    }

    for (final u in plan.updates) {
      add(u.version, u.item.kind, u.item.enabled);
    }
    for (final dep in plan.added) {
      add(dep.version, dep.project.projectType, true);
    }
    // Also when nothing has to be downloaded: the journal goes in it.
    await Directory(_at(gameDir, '$folder/new')).create(recursive: true);
    if (items.isEmpty) return incoming;
    onStatus?.call(currentL.mcVersionDownloading(0, items.length), 0);
    await DownloadManager.instance.downloadAll(
      items,
      onProgress: (p) => onStatus?.call(
        currentL.mcVersionDownloading(p.filesDone, p.filesTotal),
        p.fraction,
      ),
    );
    for (final item in items) {
      final length = await File(item.destPath).length();
      if (length == 0 || item.size! > 0 && length != item.size) {
        throw VersionChangeException(
          currentL.mcDownloadChecksumMismatch(item.label!),
        );
      }
    }
    return incoming;
  }

  /// Every rename, in order: first what leaves its place, then what is new.
  static Future<List<(String, String)>> _movesFor(
    VersionPlan plan,
    Map<int, LeftOutChoice> choices,
    Directory gameDir,
    List<(String, String)> incoming,
  ) async {
    final moves = <(String, String)>[];
    Future<bool> there(String path) => File(_at(gameDir, path)).exists();
    Future<void> setAside(String path) async {
      if (await there(path)) moves.add((path, '$folder/old/${moves.length}'));
    }

    String placeOf(McInstalledMod item) =>
        '${contentFolderFor(item.kind)}/${item.fileName}';

    for (final update in plan.updates) {
      final path = placeOf(update.item);
      await setAside(path);
      await setAside('$path.disabled');
    }
    for (final out in plan.leftOut) {
      final path = placeOf(out.item);
      switch (_choice(choices, out)) {
        case LeftOutChoice.keep:
          break;
        case LeftOutChoice.remove:
          await setAside(path);
          await setAside('$path.disabled');
        case LeftOutChoice.disable:
          if (!await there(path)) break;
          await setAside('$path.disabled');
          moves.add((path, '$path.disabled'));
      }
    }
    if (await _stageOptions(plan, gameDir)) {
      await setAside('options.txt');
      moves.add(('$folder/new/options', 'options.txt'));
    }
    return moves..addAll(incoming);
  }

  /// The game remembers its resource packs by file name, and would switch one
  /// off whose name has changed.
  static Future<bool> _stageOptions(VersionPlan plan, Directory gameDir) async {
    final file = File(_at(gameDir, 'options.txt'));
    if (!await file.exists()) return false;
    final String before;
    try {
      before = await file.readAsString();
    } on FileSystemException {
      // Not UTF-8, as very old versions wrote it.
      return false;
    }
    final names = {
      for (final u in plan.updates)
        if (u.item.kind == 'resourcepack' && u.item.enabled)
          jsonEncode('file/${u.item.fileName}'): jsonEncode(
            'file/${u.version.primaryFile.filename}',
          ),
    };
    if (names.isEmpty) return false;
    final after = before.replaceAllMapped(
      RegExp(names.keys.map(RegExp.escape).join('|')),
      (match) => names[match[0]]!,
    );
    if (after == before) return false;
    await File(
      _at(gameDir, '$folder/new/options'),
    ).writeAsString(after, flush: true);
    return true;
  }

  static Future<void> _write(
    Directory gameDir,
    VersionTarget target,
    List<(String, String)> moves,
  ) => OtherLauncher.writeWhole(
    File(_at(gameDir, _journal)),
    jsonEncode({
      'version': target.versionId,
      'loader': target.loader,
      'loaderVersion': target.loaderVersion,
      'moves': [
        for (final (from, to) in moves) [from, to],
      ],
    }),
  );

  static Future<(VersionTarget, List<(String, String)>)> _read(
    File journal,
  ) async {
    try {
      final json = jsonDecode(await journal.readAsString());
      return (
        VersionTarget(
          versionId: json['version'] as String,
          loader: json['loader'] as String,
          loaderVersion: json['loaderVersion'] as String?,
        ),
        [
          for (final move in json['moves'] as List)
            (move[0] as String, move[1] as String),
        ],
      );
    } catch (_) {
      throw VersionChangeException(
        currentL.mcVersionUndoFailed(journal.parent.path),
        restored: false,
      );
    }
  }

  /// A rename on Windows replaces what is there without a word.
  static Future<void> _rename(
    Directory gameDir,
    String from,
    String to,
  ) async {
    final target = File(_at(gameDir, to));
    if (await target.exists()) {
      throw FileSystemException(currentL.mcVersionStale, target.path);
    }
    await target.parent.create(recursive: true);
    await File(_at(gameDir, from)).rename(target.path);
  }
}
