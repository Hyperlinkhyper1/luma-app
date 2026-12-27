import 'dart:io';

import '../../../../../l10n/current_l.dart';
import '../data/minecraft_launcher_database.dart';
import '../minecraft_launcher_repository.dart';
import 'file_tree.dart';
import 'mc_paths.dart';
import 'version_change.dart';
import 'world_level.dart';

/// Makes a second, independent copy of an instance: its mods, config,
/// options and, if asked, its worlds.
class InstanceDuplicator {
  const InstanceDuplicator._();

  /// Leftovers of past runs, which would only describe the original.
  static const _skipped = {
    'logs',
    'crash-reports',
    '.mod_icons',
    VersionChange.folder,
  };

  static Future<String> duplicate({
    required MinecraftLauncherRepository repository,
    required McInstance source,
    required String name,
    bool includeWorlds = true,
    void Function(String status, double? fraction)? onStatus,
  }) async {
    final sep = Platform.pathSeparator;
    await VersionChange.recover(repository, source.id);
    final from = await McPaths.instanceDir(source.id);
    final own = await McPaths.ownDir(source.id);
    if (includeWorlds) await WorldLevelFile.refuseOpenWorlds(from);
    final id = MinecraftLauncherRepository.newInstanceId();
    final to = await McPaths.instanceDir(id);
    try {
      final files = <(File, String)>[];
      for (final file in walkFiles(from)) {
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
        final target = File('${to.path}$sep$relative');
        await target.parent.create(recursive: true);
        await file.copy(target.path);
        done++;
      }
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
  }
}
