import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';

import '../../../../../l10n/current_l.dart';
import 'mc_nbt_reader.dart';
import 'mc_paths.dart';
import 'safe_copy.dart';
import 'safe_path.dart';

class McWorldInfo {
  McWorldInfo({
    required this.folderName,
    required this.name,
    this.seed,
    this.gameType,
    this.lastPlayed,
    this.versionName,
    required this.sizeBytes,
    this.iconPath,
  });

  final String folderName;
  final String name;
  final int? seed;
  final int? gameType; // 0 survival, 1 creative, 2 adventure, 3 spectator
  final DateTime? lastPlayed;
  final String? versionName;
  final int sizeBytes;

  /// The world's `icon.png` thumbnail, when the game has written one.
  final String? iconPath;

  String get gameModeLabel => switch (gameType) {
        0 => currentL.mcWorldModeSurvival,
        1 => currentL.mcWorldModeCreative,
        2 => currentL.mcWorldModeAdventure,
        3 => currentL.mcWorldModeSpectator,
        _ => currentL.commonUnknown,
      };
}

class WorldReaderException implements Exception {
  WorldReaderException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Why a zip could not be added as a world.
enum _WorldZipProblem implements Exception { noWorld, damaged, tooLarge }

/// Lists an instance's `saves/` folders, reading `level.dat` (gzip-compressed
/// NBT, see [NbtReader]) to surface world name/seed/gamemode/last-played
/// without needing the game itself. A world whose `level.dat` can't be
/// parsed is skipped rather than aborting the whole list — better to show
/// N-1 worlds than none.
class WorldReader {
  const WorldReader._();

  /// [withSize] walks every file of every world to total its size, which is
  /// slow for big worlds; the home page's Jump in row passes false.
  static Future<List<McWorldInfo>> listWorlds(
    String instanceId, {
    bool withSize = true,
  }) async {
    final savesDir = await McPaths.instanceSubDir(instanceId, 'saves');
    if (!await savesDir.exists()) return [];

    final result = <McWorldInfo>[];
    await for (final entity in savesDir.list()) {
      if (entity is! Directory) continue;
      final levelDat = File('${entity.path}${Platform.pathSeparator}level.dat');
      if (!await levelDat.exists()) continue;
      try {
        result.add(await _parseWorld(entity, levelDat, withSize: withSize));
      } catch (_) {
        // Skip unreadable/corrupt worlds rather than failing the whole list.
      }
    }
    return result;
  }

  /// One world by its folder, or null when it is gone or can't be read.
  static Future<McWorldInfo?> readWorld(
    String instanceId,
    String folderName,
  ) async {
    final savesDir = await McPaths.instanceSubDir(instanceId, 'saves');
    final dir = Directory('${savesDir.path}${Platform.pathSeparator}$folderName');
    try {
      return await _parseWorld(
        dir,
        File('${dir.path}${Platform.pathSeparator}level.dat'),
      );
    } catch (_) {
      return null;
    }
  }

  static Future<McWorldInfo> _parseWorld(
    Directory worldDir,
    File levelDat, {
    bool withSize = true,
  }) async {
    final data = await _readLevel(levelDat);

    final folderName = worldDir.path.split(Platform.pathSeparator).last;
    final name = data['LevelName'] as String? ?? folderName;

    int? seed;
    final worldGenSettings = data['WorldGenSettings'] as Map<String, dynamic>?;
    if (worldGenSettings != null && worldGenSettings['seed'] is int) {
      seed = worldGenSettings['seed'] as int;
    } else if (data['RandomSeed'] is int) {
      seed = data['RandomSeed'] as int;
    }
    seed ??= await _separateSeed(worldDir);

    final gameType = data['GameType'] as int?;
    final lastPlayedMillis = data['LastPlayed'] as int?;
    final versionMap = data['Version'] as Map<String, dynamic>?;
    final versionName = versionMap?['Name'] as String?;

    var sizeBytes = 0;
    if (withSize) {
      await for (final entity in worldDir.list(recursive: true)) {
        if (entity is File) sizeBytes += await entity.length();
      }
    }
    final icon = File('${worldDir.path}${Platform.pathSeparator}icon.png');

    return McWorldInfo(
      folderName: folderName,
      name: name,
      seed: seed,
      gameType: gameType,
      lastPlayed: lastPlayedMillis == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(lastPlayedMillis),
      versionName: versionName,
      sizeBytes: sizeBytes,
      iconPath: await icon.exists() ? icon.path : null,
    );
  }

  /// Since Minecraft 26.1 the seed has a file of its own.
  static Future<int?> _separateSeed(Directory world) async {
    final file = File(
      [world.path, 'data', 'minecraft', 'world_gen_settings.dat'].join(
        Platform.pathSeparator,
      ),
    );
    try {
      if (!await file.exists()) return null;
      final raw = GZipDecoder().decodeBytes(await file.readAsBytes());
      final data = NbtReader(Uint8List.fromList(raw)).parseRoot()['data'];
      final seed = data is Map ? data['seed'] : null;
      return seed is int ? seed : null;
    } catch (_) {
      return null;
    }
  }

  static Future<Map<String, dynamic>> _readLevel(File levelDat) async {
    final gzipped = await levelDat.readAsBytes();
    final raw = GZipDecoder().decodeBytes(gzipped);
    final root = NbtReader(Uint8List.fromList(raw)).parseRoot();
    return (root['Data'] as Map<String, dynamic>?) ?? root;
  }

  /// The data packs switched off in the game itself, by the names it gives
  /// them: `file/<name>` for one in the world's `datapacks/` folder.
  static Future<Set<String>> disabledDataPacks(Directory world) async {
    try {
      final data = await _readLevel(
        File('${world.path}${Platform.pathSeparator}level.dat'),
      );
      final packs = data['DataPacks'];
      final disabled = packs is Map ? packs['Disabled'] : null;
      return disabled is List ? disabled.whereType<String>().toSet() : const {};
    } catch (_) {
      // An unreadable level.dat only costs the note next to a pack.
      return const {};
    }
  }

  static Future<void> deleteWorld(String instanceId, String folderName) async {
    final savesDir = await McPaths.instanceSubDir(instanceId, 'saves');
    final dir = Directory('${savesDir.path}${Platform.pathSeparator}$folderName');
    if (await dir.exists()) await dir.delete(recursive: true);
    final maps = await mapFolder(instanceId, folderName);
    if (await maps.exists()) await maps.delete(recursive: true);
  }

  /// Where luma keeps the drawn map of a world, outside the world itself.
  static Future<Directory> mapFolder(
    String instanceId,
    String folderName,
  ) async {
    final maps = await McPaths.ownSubDir(instanceId, 'world_maps');
    return Directory('${maps.path}${Platform.pathSeparator}$folderName');
  }

  static Future<void> duplicateWorld(String instanceId, String folderName) async {
    final savesDir = await McPaths.instanceSubDir(instanceId, 'saves');
    final source = Directory('${savesDir.path}${Platform.pathSeparator}$folderName');
    if (!await source.exists()) {
      throw WorldReaderException(currentL.mcWorldNoLongerExists(folderName));
    }
    var copyName = '$folderName (copy)';
    var target = Directory('${savesDir.path}${Platform.pathSeparator}$copyName');
    var suffix = 2;
    while (await target.exists()) {
      copyName = '$folderName (copy $suffix)';
      target = Directory('${savesDir.path}${Platform.pathSeparator}$copyName');
      suffix++;
    }
    try {
      await _copyDirectory(source, target);
    } catch (_) {
      // Half a copy would look like a whole world.
      await _deleteQuietly(target);
      rethrow;
    }
  }

  /// What an import takes at most. A backup refuses more than that too, so
  /// one that was made can always be put back.
  static const _maxWorldFiles = 1000000;
  static const _maxWorldBytes = 64 * 1024 * 1024 * 1024;

  /// Zips the world folder into `saves/<name>-backup-<timestamp>.zip`, next
  /// to the other saves so it's easy to find in the instance's file browser.
  static Future<File> backupWorld(String instanceId, String folderName) async {
    final savesDir = await McPaths.instanceSubDir(instanceId, 'saves');
    final sourcePath = safeJoin(savesDir.path, folderName);
    if (sourcePath == null ||
        folderName.contains('/') ||
        folderName.contains('\\')) {
      throw WorldReaderException(currentL.mcWorldNoLongerExists(folderName));
    }
    final source = Directory(sourcePath);
    if (!await source.exists()) {
      throw WorldReaderException(currentL.mcWorldNoLongerExists(folderName));
    }
    var files = 0;
    var bytes = 0;
    await for (final entity in source.list(recursive: true)) {
      if (entity is! File) continue;
      files++;
      bytes += await entity.length();
    }
    if (files > _maxWorldFiles || bytes > _maxWorldBytes) {
      throw WorldReaderException(currentL.mcWorldTooLarge);
    }
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final zipFile = File('${savesDir.path}${Platform.pathSeparator}$folderName-backup-$timestamp.zip');
    final encoder = ZipFileEncoder();
    encoder.create(zipFile.path);
    try {
      await encoder.addDirectory(source, includeDirName: true);
      await encoder.close();
    } catch (_) {
      // Half a backup is worse than none.
      try {
        await encoder.close();
      } catch (_) {}
      await _deleteQuietly(zipFile);
      rethrow;
    }
    return zipFile;
  }

  /// Adds the world in [zipFile] to `saves/` and returns its folder name.
  ///
  /// It always becomes a world of its own: a folder that is already there is
  /// never written to. Everything is unpacked in a folder the game does not
  /// look in and compared with the zip's checksums, and only a complete world
  /// gets its place in `saves/`.
  static Future<String> importWorldZip(String instanceId, File zipFile) async {
    final sep = Platform.pathSeparator;
    final savesDir = await McPaths.instanceSubDir(instanceId, 'saves');
    await _clearOldImports(savesDir);
    final stage = await savesDir.createTemp(_importPrefix);
    try {
      final zipPath = zipFile.path;
      final unpacked = Directory('${stage.path}${sep}world');
      final target = unpacked.path;
      final String inZip;
      try {
        inZip = await Isolate.run(() => _unpackWorld(zipPath, target));
      } on _WorldZipProblem catch (problem) {
        throw WorldReaderException(switch (problem) {
          _WorldZipProblem.noWorld => currentL.mcWorldZipNoWorld,
          _WorldZipProblem.damaged => currentL.mcWorldZipDamaged,
          _WorldZipProblem.tooLarge => currentL.mcWorldTooLarge,
        });
      }
      final wanted = [
        inZip,
        zipFile.uri.pathSegments.last.replaceFirst(
          RegExp(r'\.zip$', caseSensitive: false),
          '',
        ),
      ].firstWhere(
        (name) => safeJoin(savesDir.path, name) == '${savesDir.path}$sep$name',
        orElse: () => 'World',
      );
      var name = wanted;
      for (var n = 2; await _exists('${savesDir.path}$sep$name'); n++) {
        name = '$wanted ($n)';
      }
      await _moveIntoPlace(unpacked, '${savesDir.path}$sep$name');
      return name;
    } finally {
      await _deleteQuietly(stage);
    }
  }

  static const _importPrefix = '.luma-import-';

  static Future<bool> _exists(String path) async =>
      await FileSystemEntity.type(path, followLinks: false) !=
      FileSystemEntityType.notFound;

  /// What is left of an import that luma did not live to finish.
  static Future<void> _clearOldImports(Directory savesDir) async {
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    await for (final entity in savesDir.list(followLinks: false)) {
      if (entity is! Directory) continue;
      final name = entity.path.split(Platform.pathSeparator).last;
      if (!name.startsWith(_importPrefix)) continue;
      if ((await entity.stat()).changed.isBefore(yesterday)) {
        await _deleteQuietly(entity);
      }
    }
  }

  static Future<void> _deleteQuietly(FileSystemEntity entity) async {
    try {
      await entity.delete(recursive: true);
    } on FileSystemException {
      // Only space is lost.
    }
  }

  /// A virus scanner can hold a file it just saw appear for a moment, and
  /// Windows refuses to rename the folder until it is done.
  static Future<void> _moveIntoPlace(Directory from, String to) async {
    for (var attempt = 1; ; attempt++) {
      try {
        await from.rename(to);
        return;
      } on FileSystemException {
        if (attempt == 5) rethrow;
        await Future<void>.delayed(Duration(milliseconds: 200 * attempt));
      }
    }
  }

  /// Unpacks the one world in the zip into [target] and returns the name of
  /// its folder there, empty when the files are not in a folder. Runs in an
  /// isolate, so it reports problems without texts.
  static String _unpackWorld(String zipPath, String target) {
    final input = InputFileStream(zipPath);
    try {
      final decoder = ZipDecoder();
      final archive = decoder.decodeStream(input);
      final directory = decoder.directory;
      if (directory.filePosition < 0 ||
          directory.fileHeaders.length !=
              directory.totalCentralDirectoryEntries) {
        throw _WorldZipProblem.damaged;
      }

      final files = <(String, ArchiveFile)>[
        for (final entry in archive)
          if (entry.isFile && !entry.isSymbolicLink)
            (entry.name.replaceAll('\\', '/'), entry),
      ];
      final roots = [
        for (final (name, _) in files)
          if (name == 'level.dat' || name.endsWith('/level.dat'))
            name.substring(0, name.length - 'level.dat'.length),
      ];
      if (roots.isEmpty) throw _WorldZipProblem.noWorld;
      int depth(String root) => '/'.allMatches(root).length;
      final top = roots.map(depth).reduce(min);
      final outermost = roots.where((root) => depth(root) == top).toList();
      if (outermost.length != 1) throw _WorldZipProblem.noWorld;
      final root = outermost.single;

      final world = [
        for (final (name, entry) in files)
          if (name.startsWith(root)) (name.substring(root.length), entry),
      ];
      final total = world.fold(0, (sum, file) => sum + file.$2.size);
      if (world.length > _maxWorldFiles || total > _maxWorldBytes) {
        throw _WorldZipProblem.tooLarge;
      }
      for (final (name, entry) in world) {
        final path = safeJoin(target, name);
        if (path == null) throw _WorldZipProblem.damaged;
        final file = File(path)..parent.createSync(recursive: true);
        final output = OutputFileStream(path);
        try {
          entry.writeContent(output);
        } finally {
          output.closeSync();
        }
        if (file.lengthSync() != entry.size || _crcOf(file) != entry.crc32) {
          throw _WorldZipProblem.damaged;
        }
      }
      return root.isEmpty ? '' : root.substring(0, root.length - 1).split('/').last;
    } on _WorldZipProblem {
      rethrow;
    } on FileSystemException {
      rethrow;
    } catch (_) {
      throw _WorldZipProblem.damaged;
    } finally {
      input.closeSync();
    }
  }

  static int _crcOf(File file) {
    final reader = file.openSync();
    try {
      final buffer = Uint8List(1 << 20);
      var crc = 0;
      for (var n = reader.readIntoSync(buffer); n > 0;) {
        crc = getCrc32(Uint8List.sublistView(buffer, 0, n), crc);
        n = reader.readIntoSync(buffer);
      }
      return crc;
    } finally {
      reader.closeSync();
    }
  }

  static Future<void> _copyDirectory(Directory source, Directory target) async {
    await target.create(recursive: true);
    await for (final entity in source.list(recursive: false)) {
      final name = entity.path.split(Platform.pathSeparator).last;
      final destPath = '${target.path}${Platform.pathSeparator}$name';
      if (entity is Directory) {
        await _copyDirectory(entity, Directory(destPath));
      } else if (entity is File) {
        await SafeCopy.copy(entity, destPath);
      }
    }
  }
}
