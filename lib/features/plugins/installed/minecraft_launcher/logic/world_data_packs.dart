import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';

import '../../../../../l10n/current_l.dart';
import 'content_api.dart';
import 'download_manager.dart';
import 'mc_paths.dart';
import 'modrinth_api_client.dart';
import 'safe_path.dart';
import 'world_reader.dart';

/// One data pack in a world's `datapacks/` folder.
class WorldDataPack {
  const WorldDataPack({
    required this.fileName,
    required this.enabled,
    this.isFolder = false,
    this.offInGame = false,
    this.projectId,
    this.versionId,
    this.title,
    this.iconUrl,
  });

  /// Without the `.disabled` a switched off pack carries on disk.
  final String fileName;
  final bool enabled;

  /// An unpacked pack. The game reads it whatever its name is, so luma can't
  /// switch it off.
  final bool isFolder;

  /// Moved out of the active packs in the game's own data pack screen.
  final bool offInGame;

  /// Where it came from, for a pack that was installed from Browse.
  final String? projectId;
  final String? versionId;
  final String? title;
  final String? iconUrl;

  String get name => title ?? fileName;
}

/// The data packs of one world. The game only reads them from inside the
/// world, so the folder is what counts; luma only remembers which project a
/// file came from, in the instance's own folder and not in the world.
class WorldDataPacks {
  const WorldDataPacks(this.instanceId, this.worldFolder);

  final String instanceId;
  final String worldFolder;

  static const _off = '.disabled';
  static const _sourcesFile = 'world_data_packs.json';

  /// Installs can overlap, and each one rewrites the same file.
  static Future<void> _lastWrite = Future.value();

  /// The file of [version] the game can load, null when there is none: a
  /// project can hold a mod and a data pack side by side.
  static ModrinthVersionFile? fileOf(ModrinthVersion version) {
    final zips = version.files.where(
      (f) => f.filename.toLowerCase().endsWith('.zip'),
    );
    return zips.where((f) => f.primary).firstOrNull ?? zips.firstOrNull;
  }

  /// What a project that a data pack asks for is to the game: a data pack, a
  /// resource pack, or null for anything that doesn't go with a world.
  static String? kindOfDependency(
    ModrinthProject project,
    ModrinthVersion version,
  ) {
    if (fileOf(version) == null) return null;
    if (ContentSource.ofId(project.id) == ContentSource.curseforge) {
      return const {'datapack', 'resourcepack'}.contains(project.projectType)
          ? project.projectType
          : null;
    }
    if (version.loaders.contains('datapack')) return 'datapack';
    return version.loaders.contains('minecraft') ? 'resourcepack' : null;
  }

  Future<Directory> _world() async {
    final saves = await McPaths.instanceSubDir(instanceId, 'saves');
    final path = worldFolder.contains(RegExp(r'[/\\]'))
        ? null
        : safeJoin(saves.path, worldFolder);
    if (path == null || !await Directory(path).exists()) {
      throw WorldReaderException(currentL.mcWorldNoLongerExists(worldFolder));
    }
    return Directory(path);
  }

  /// The world's `datapacks/` folder, made when the world has none yet.
  Future<Directory> folder() async {
    final world = await _world();
    return Directory(
      '${world.path}${Platform.pathSeparator}datapacks',
    ).create();
  }

  static String _pathIn(Directory folder, String fileName) {
    final path = fileName.contains(RegExp(r'[/\\]'))
        ? null
        : safeJoin(folder.path, fileName);
    if (path == null) {
      throw WorldReaderException(currentL.mcModUnsafeFileName(fileName));
    }
    return path;
  }

  Future<List<WorldDataPack>> list() async {
    final world = await _world();
    final dir = Directory('${world.path}${Platform.pathSeparator}datapacks');
    if (!await dir.exists()) return const [];
    final offInGame = await WorldReader.disabledDataPacks(world);
    final sources = _of(await _readSources());
    final packs = <WorldDataPack>[];
    await for (final entity in dir.list(followLinks: false)) {
      var name = entity.path.split(Platform.pathSeparator).last;
      final isFolder = entity is Directory;
      var enabled = true;
      if (isFolder) {
        final meta = File('${entity.path}${Platform.pathSeparator}pack.mcmeta');
        if (!await meta.exists()) continue;
      } else {
        enabled = !name.endsWith(_off);
        if (!enabled) name = name.substring(0, name.length - _off.length);
        if (!name.toLowerCase().endsWith('.zip')) continue;
      }
      final source = sources[name];
      packs.add(
        WorldDataPack(
          fileName: name,
          enabled: enabled,
          isFolder: isFolder,
          offInGame: enabled && offInGame.contains('file/$name'),
          projectId: source?['projectId'],
          versionId: source?['versionId'],
          title: source?['title'],
          iconUrl: source?['iconUrl'],
        ),
      );
    }
    packs.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return packs;
  }

  /// Downloads [version] into the world. An older version of the same project
  /// makes way for it, or the game would load both.
  Future<void> install(ModrinthProject project, ModrinthVersion version) async {
    final file = fileOf(version);
    if (file == null) {
      throw ModrinthApiException(currentL.mcWorldDataPackNoFile(project.title));
    }
    if (file.url.isEmpty) {
      throw ModrinthApiException(currentL.mcModCurseForgeOnly(project.title));
    }
    final dir = await folder();
    final path = _pathIn(dir, file.filename);
    final before = [
      for (final pack in await list())
        if (pack.projectId == project.id && pack.fileName != file.filename)
          pack,
    ];
    await DownloadManager.instance.downloadAll([
      DownloadItem(
        url: file.url,
        destPath: path,
        sha1: file.sha1.isEmpty ? null : file.sha1,
        size: file.size,
        label: file.filename,
      ),
    ]);
    await _deleteIfThere('$path$_off');
    await _changeSources((sources) {
      sources[file.filename] = {
        'projectId': project.id,
        'versionId': version.id,
        'title': project.title,
        'iconUrl': ?project.iconUrl,
      };
    });
    for (final pack in before) {
      await delete(pack);
    }
  }

  /// Copies zips the user already has into the world. Returns how many were
  /// added and the names that are no data pack.
  Future<({int added, List<String> rejected})> addFiles(
    List<File> files,
  ) async {
    final dir = await folder();
    final rejected = <String>[];
    var added = 0;
    for (final file in files) {
      final name = file.uri.pathSegments.last;
      final path = file.path;
      if (!await Isolate.run(() => isDataPack(File(path)))) {
        rejected.add(name);
        continue;
      }
      final target = _pathIn(dir, name);
      if (File(target).absolute.path != file.absolute.path) {
        await file.copy(target);
        await _deleteIfThere('$target$_off');
        await _changeSources((sources) => sources.remove(name));
      }
      added++;
    }
    return (added: added, rejected: rejected);
  }

  /// A zip with a `pack.mcmeta` and a `data/` folder at its top. An overlay
  /// for another game version may hold the `data/` folder instead.
  static bool isDataPack(File file) {
    if (!file.path.toLowerCase().endsWith('.zip')) return false;
    final input = InputFileStream(file.path);
    try {
      final names = [
        for (final entry in ZipDecoder().decodeStream(input).files) entry.name,
      ];
      return names.contains('pack.mcmeta') &&
          names.any((n) => RegExp(r'^([^/]+/)?data/').hasMatch(n));
    } catch (_) {
      return false;
    } finally {
      input.closeSync();
    }
  }

  /// The game skips a file that doesn't end in `.zip`, and picks it up by
  /// itself again once it does.
  Future<void> setEnabled(WorldDataPack pack, bool enabled) async {
    if (pack.isFolder || pack.enabled == enabled) return;
    final path = _pathIn(await folder(), pack.fileName);
    await File(
      enabled ? '$path$_off' : path,
    ).rename(enabled ? path : '$path$_off');
  }

  Future<void> delete(WorldDataPack pack) async {
    final path = _pathIn(await folder(), pack.fileName);
    if (pack.isFolder) {
      final dir = Directory(path);
      if (await dir.exists()) await dir.delete(recursive: true);
    } else {
      await _deleteIfThere(path);
      await _deleteIfThere('$path$_off');
    }
    await _changeSources((sources) => sources.remove(pack.fileName));
  }

  static Future<void> _deleteIfThere(String path) async {
    final file = File(path);
    if (await file.exists()) await file.delete();
  }

  // ── Where each pack came from ─────────────────────────────────────────

  Future<File> _sources() async {
    final own = await McPaths.ownDir(instanceId);
    return File('${own.path}${Platform.pathSeparator}$_sourcesFile');
  }

  /// World folder → file name → source.
  Future<Map<String, dynamic>> _readSources() async {
    try {
      final json = jsonDecode(await (await _sources()).readAsString());
      return json is Map<String, dynamic> ? json : {};
    } on FileSystemException {
      return {};
    } on FormatException {
      return {};
    }
  }

  Map<String, Map<String, String>> _of(Map<String, dynamic> all) {
    final world = all[worldFolder];
    if (world is! Map) return {};
    return {
      for (final MapEntry(:key, :value) in world.entries)
        if (key is String && value is Map)
          key: {
            for (final field in value.entries)
              if (field.key is String && field.value is String)
                field.key as String: field.value as String,
          },
    };
  }

  Future<void> _changeSources(
    void Function(Map<String, Map<String, String>> sources) change,
  ) {
    final write = _lastWrite.then((_) async {
      final all = await _readSources();
      final mine = _of(all);
      change(mine);
      if (mine.isEmpty) {
        all.remove(worldFolder);
      } else {
        all[worldFolder] = mine;
      }
      await (await _sources()).writeAsString(jsonEncode(all));
    });
    _lastWrite = write.then((_) {}, onError: (_) {});
    return write;
  }
}
