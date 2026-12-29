import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';

import '../data/minecraft_launcher_database.dart';
import '../minecraft_launcher_repository.dart';
import 'instance_lock.dart';
import 'mc_paths.dart';
import 'mod_installer.dart';
import 'version_change.dart';

const _scannedKinds = ['mod', 'resourcepack', 'shader'];

/// Files the user brought in themselves: picked, dragged onto the Content
/// tab, or put in the instance's folders with Explorer.
class ContentFolder {
  const ContentFolder._();

  static bool _isContent(String name) {
    final lower = name.toLowerCase();
    return lower.endsWith('.jar') || lower.endsWith('.zip');
  }

  /// Which folder a file belongs in, read from what is inside it: a jar is a
  /// mod, a zip with a `shaders/` folder a shader pack, one with a
  /// `pack.mcmeta` a resource pack. Null when it is none of those.
  static String? kindOf(File file) {
    final lower = file.path.toLowerCase();
    if (lower.endsWith('.jar')) return 'mod';
    if (!lower.endsWith('.zip')) return null;
    final input = InputFileStream(file.path);
    try {
      final names = [
        for (final entry in ZipDecoder().decodeStream(input).files) entry.name,
      ];
      if (names.any((n) => n.startsWith('shaders/'))) return 'shader';
      if (names.contains('pack.mcmeta')) return 'resourcepack';
      if (names.any((n) => RegExp(r'^[^/]+/shaders/').hasMatch(n))) {
        return 'shader';
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      input.closeSync();
    }
  }

  /// The name a mod gives itself in its loader metadata.
  static String? modName(File jar) {
    final input = InputFileStream(jar.path);
    try {
      final archive = ZipDecoder().decodeStream(input);
      String? read(String name) {
        final bytes = archive.findFile(name)?.readBytes();
        return bytes == null ? null : utf8.decode(bytes, allowMalformed: true);
      }

      final fabric = read('fabric.mod.json');
      if (fabric != null) {
        // Newlines inside strings are common in the wild and not valid JSON.
        final json = jsonDecode(fabric.replaceAll(RegExp(r'[\r\n\t]'), ' '));
        if (json is Map && json['name'] is String) return json['name'];
      }
      final quilt = read('quilt.mod.json');
      if (quilt != null) {
        final json = jsonDecode(quilt.replaceAll(RegExp(r'[\r\n\t]'), ' '));
        final loader = json is Map ? json['quilt_loader'] : null;
        final metadata = loader is Map ? loader['metadata'] : null;
        if (metadata is Map && metadata['name'] is String) {
          return metadata['name'];
        }
      }
      for (final name in const [
        'META-INF/neoforge.mods.toml',
        'META-INF/mods.toml',
      ]) {
        final toml = read(name);
        final match = toml == null
            ? null
            : RegExp(
                r'''^\s*displayName\s*=\s*["']([^"'\n]+)["']''',
                multiLine: true,
              ).firstMatch(toml);
        if (match != null) return match.group(1);
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      input.closeSync();
    }
  }

  /// Copies [files] into the right folders of [instance] and lists them.
  /// Returns how many were added and the names luma could not place.
  static Future<({int added, List<String> rejected})> addFiles({
    required MinecraftLauncherRepository repository,
    required McInstance instance,
    required List<File> files,
  }) async {
    final sep = Platform.pathSeparator;
    final rejected = <String>[];
    var added = 0;
    for (final file in files) {
      final name = file.uri.pathSegments.last;
      final path = file.path;
      final kind = await Isolate.run(() => kindOf(File(path)));
      if (kind == null) {
        rejected.add(name);
        continue;
      }
      final dir = await McPaths.instanceSubDir(
        instance.id,
        contentFolderFor(kind),
      );
      final target = '${dir.path}$sep$name';
      if (File(target).absolute.path != file.absolute.path) {
        await file.copy(target);
        final disabled = File('$target.disabled');
        if (await disabled.exists()) await disabled.delete();
      }
      final known = (await repository.installedContent(
        instance.id,
      )).where((c) => c.kind == kind && c.fileName == name).firstOrNull;
      if (known != null) {
        if (!known.enabled) await repository.setContentEnabled(known.id, true);
      } else {
        await _record(repository, instance.id, File(target), name, kind, true);
      }
      added++;
    }
    return (added: added, rejected: rejected);
  }

  /// Lists files that are in the instance's folders but not in luma yet.
  /// Nothing is ever removed here: the records sync between devices, the
  /// files do not, so a missing file says nothing about the record. A linked
  /// instance is the exception, because the other launcher changes its files
  /// too: there the list follows the folder.
  static Future<int> pickUpNewFiles({
    required MinecraftLauncherRepository repository,
    required McInstance instance,
  }) => InstanceLock.run(
    instance.id,
    () => pickUpNewFilesLocked(repository: repository, instance: instance),
  );

  /// [pickUpNewFiles] for a caller that holds the [InstanceLock].
  static Future<int> pickUpNewFilesLocked({
    required MinecraftLauncherRepository repository,
    required McInstance instance,
  }) async {
    await VersionChange.recoverLocked(repository, instance.id);
    // That can have brought the files back to luma.
    instance = await repository.watchInstance(instance.id).first ?? instance;
    final categories = instance.linkedDir == null
        ? const <String, String>{}
        : await _followFolder(repository, instance);
    final known = {
      for (final item in await repository.installedContent(instance.id))
        '${item.kind}/${item.fileName.toLowerCase()}',
    };
    var added = 0;
    for (final kind in _scannedKinds) {
      final dir = await McPaths.instanceSubDir(
        instance.id,
        contentFolderFor(kind),
      );
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        var name = entity.path.split(Platform.pathSeparator).last;
        final disabled = name.endsWith('.disabled');
        if (disabled) name = name.substring(0, name.length - 9);
        if (!_isContent(name)) continue;
        if (!known.add('$kind/${name.toLowerCase()}')) continue;
        await _record(
          repository,
          instance.id,
          entity,
          name,
          kind,
          !disabled,
          categories: categories,
        );
        added++;
      }
    }
    return added;
  }

  /// Returns the categories of what is gone, by kind and name: a mod the
  /// other launcher updated comes back as a file with another name.
  static Future<Map<String, String>> _followFolder(
    MinecraftLauncherRepository repository,
    McInstance instance,
  ) async {
    final categories = <String, String>{};
    for (final item in await repository.installedContent(instance.id)) {
      if (!_scannedKinds.contains(item.kind)) continue;
      final dir = await McPaths.instanceSubDir(
        instance.id,
        contentFolderFor(item.kind),
      );
      final path = '${dir.path}${Platform.pathSeparator}${item.fileName}';
      final enabled = await File(path).exists();
      if (!enabled && !await File('$path.disabled').exists()) {
        await repository.deleteInstalledContent(item.id);
        if ((item.projectName, item.category) case (
          final String name,
          final String category,
        )) {
          categories['${item.kind}/$name'] = category;
        }
      } else if (enabled != item.enabled) {
        await repository.setContentEnabled(item.id, enabled);
      }
    }
    return categories;
  }

  static Future<void> _record(
    MinecraftLauncherRepository repository,
    String instanceId,
    File file,
    String fileName,
    String kind,
    bool enabled, {
    Map<String, String> categories = const {},
  }) async {
    final path = file.path;
    final (name, hash) = await Isolate.run(
      () async => (
        kind == 'mod' ? modName(File(path)) : null,
        (await sha1.bind(File(path).openRead()).first).toString(),
      ),
    );
    final id = await repository.recordInstalledContent(
      instanceId: instanceId,
      projectName: name,
      fileName: fileName,
      sha1: hash,
      kind: kind,
      category: categories['$kind/$name'],
    );
    if (!enabled) await repository.setContentEnabled(id, false);
  }
}
