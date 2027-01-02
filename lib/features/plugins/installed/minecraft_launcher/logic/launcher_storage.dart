import 'dart:io';
import 'dart:isolate';

import 'file_tree.dart';
import 'mc_paths.dart';

/// What the launcher has on disk, split the way its settings show it.
class LauncherStorage {
  const LauncherStorage({
    required this.gameFiles,
    required this.runtimes,
    required this.instances,
    required this.logs,
    required this.leftovers,
    required this.leftoverWorlds,
  });

  /// Versions, libraries and assets: downloaded again when needed.
  final int gameFiles;

  /// Java runtimes by major version.
  final Map<String, int> runtimes;
  final int instances;

  /// Old logs and crash reports, across every instance.
  final int logs;

  /// Folders of instances that are no longer in the library.
  final Map<String, int> leftovers;
  final int leftoverWorlds;

  int get total =>
      gameFiles +
      instances +
      runtimes.values.fold<int>(0, (a, b) => a + b) +
      leftovers.values.fold<int>(0, (a, b) => a + b);

  static const _gameFolders = ['versions', 'libraries', 'assets'];
  static const _logFolders = ['logs', 'crash-reports'];

  static String _name(FileSystemEntity e) =>
      e.path.split(Platform.pathSeparator).last;

  static List<Directory> _folders(Directory dir) => dir.existsSync()
      ? dir.listSync(followLinks: false).whereType<Directory>().toList()
      : const [];

  static Future<LauncherStorage> measure(Set<String> instanceIds) async {
    final root = (await McPaths.root()).path;
    final shared = (await McPaths.sharedRoot()).path;
    return Isolate.run(
      () => measureSync(root, instanceIds, sharedPath: shared),
    );
  }

  static LauncherStorage measureSync(
    String rootPath,
    Set<String> ids, {
    String? sharedPath,
  }) {
    Directory at(String name) =>
        Directory('$rootPath${Platform.pathSeparator}$name');
    Directory shared(String name) => Directory(
      '${sharedPath ?? rootPath}${Platform.pathSeparator}$name',
    );
    var instances = 0;
    var logs = 0;
    var leftoverWorlds = 0;
    final leftovers = <String, int>{};
    for (final folder in _folders(at('instances'))) {
      final size = treeSize(folder);
      if (ids.contains(_name(folder))) {
        instances += size;
        for (final name in _logFolders) {
          logs += treeSize(
            Directory('${folder.path}${Platform.pathSeparator}$name'),
          );
        }
      } else {
        leftovers[_name(folder)] = size;
        leftoverWorlds += _folders(
          Directory('${folder.path}${Platform.pathSeparator}saves'),
        ).length;
      }
    }
    return LauncherStorage(
      gameFiles: _gameFolders.fold(0, (sum, name) => sum + treeSize(shared(name))),
      runtimes: {
        for (final dir in _folders(shared('runtimes'))) _name(dir): treeSize(dir),
      },
      instances: instances,
      logs: logs,
      leftovers: leftovers,
      leftoverWorlds: leftoverWorlds,
    );
  }

  static Future<void> _deleteTree(Directory dir) async {
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  static Future<void> clearGameFiles() async {
    await _deleteTree(await McPaths.versions());
    await _deleteTree(await McPaths.libraries());
    await _deleteTree(await McPaths.assetsRoot());
  }

  static Future<void> deleteRuntime(String majorVersion) async {
    final runtimes = await McPaths.runtimes();
    for (final dir in _folders(runtimes)) {
      if (_name(dir) == majorVersion) await _deleteTree(dir);
    }
  }

  static Future<void> clearLogs(Set<String> instanceIds) async {
    for (final folder in _folders(await McPaths.instancesRoot())) {
      if (!instanceIds.contains(_name(folder))) continue;
      for (final name in _logFolders) {
        await _deleteTree(
          Directory('${folder.path}${Platform.pathSeparator}$name'),
        );
      }
    }
  }

  /// Deletes exactly [folderNames], checked again against the library so an
  /// instance created since the measurement is safe.
  static Future<void> deleteLeftovers(
    Iterable<String> folderNames,
    Set<String> instanceIds,
  ) async {
    final names = folderNames.toSet().difference(instanceIds);
    for (final folder in _folders(await McPaths.instancesRoot())) {
      if (names.contains(_name(folder))) await _deleteTree(folder);
    }
  }

  /// Deletes luma's own folder for an instance, never a linked one.
  static Future<void> deleteInstanceFiles(String instanceId) async =>
      _deleteTree(await McPaths.ownDir(instanceId));
}
