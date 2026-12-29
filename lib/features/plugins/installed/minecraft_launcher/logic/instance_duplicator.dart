import 'dart:io';

import '../../../../../l10n/current_l.dart';
import '../data/minecraft_launcher_database.dart';
import '../minecraft_launcher_repository.dart';
import 'external_instance_import.dart';
import 'instance_lock.dart';
import 'instance_mover.dart';
import 'mc_paths.dart';
import 'other_launchers/hand_over.dart';
import 'safe_copy.dart';
import 'version_change.dart';
import 'world_level.dart';

/// Makes a second, independent copy of an instance: its mods, config,
/// options and, if asked, its worlds.
class InstanceDuplicator {
  const InstanceDuplicator._();

  /// Leftovers of past runs and luma's own notes, which would only describe
  /// the original.
  static const _skipped = {
    'logs',
    'crash-reports',
    '.mod_icons',
    InstanceMover.asideFolder,
    LauncherHandOver.recordFile,
    ExternalInstanceImporter.moveRecord,
    VersionChange.folder,
  };

  static Future<String> duplicate({
    required MinecraftLauncherRepository repository,
    required McInstance source,
    required String name,
    bool includeWorlds = true,
    void Function(String status, double? fraction)? onStatus,
  }) => InstanceLock.run(source.id, () async {
    final sep = Platform.pathSeparator;
    await VersionChange.recoverLocked(repository, source.id);
    source = await repository.watchInstance(source.id).first ?? source;
    final from = await McPaths.instanceDir(source.id);
    final own = await McPaths.ownDir(source.id);
    if (includeWorlds) await WorldLevelFile.refuseOpenWorlds(from);
    final id = MinecraftLauncherRepository.newInstanceId();
    final to = await McPaths.instanceDir(id);
    try {
      final files = <(File, String)>[];
      // A folder that can't be read ends the copy, and links are followed:
      // the copy has to have everything the game sees.
      await for (final file in from.list(recursive: true)) {
        if (file is! File) continue;
        final relative = file.path.substring(from.path.length + 1);
        final top = relative.split(sep).first;
        if (_skipped.contains(top)) continue;
        if (!includeWorlds && top == 'saves') continue;
        files.add((file, relative));
      }
      var done = 0;
      for (final (file, relative) in files) {
        if (done % 20 == 0) {
          onStatus?.call(
            currentL.mcImportCopying('$done', '${files.length}'),
            files.isEmpty ? null : done / files.length,
          );
        }
        await SafeCopy.copy(file, '${to.path}$sep$relative');
        done++;
      }
      if (includeWorlds) await WorldLevelFile.refuseOpenWorlds(from);
      var icon = source.iconPath;
      if (source.linkedDir != null &&
          icon != null &&
          icon.startsWith('${own.path}$sep') &&
          await File(icon).exists()) {
        icon = (await File(
          icon,
        ).copy('${to.path}${icon.substring(own.path.length)}')).path;
      }
      await repository.insertInstanceCopy(
        source: source,
        id: id,
        name: name,
        iconPath: icon != null && icon.startsWith('${from.path}$sep')
            ? '${to.path}${icon.substring(from.path.length)}'
            : icon,
      );
      return id;
    } catch (_) {
      try {
        await to.delete(recursive: true);
      } on FileSystemException {
        // Reported as a leftover folder in the launcher's storage settings.
      }
      rethrow;
    }
  });
}
