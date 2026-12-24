import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';

import '../../../../../l10n/current_l.dart';
import 'mc_nbt_reader.dart';
import 'mc_paths.dart';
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
    await _copyDirectory(source, target);
  }

  static const _maxWorldZipEntries = 25000;
  static const _maxWorldUnpackedBytes = 2 * 1024 * 1024 * 1024;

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
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final zipFile = File('${savesDir.path}${Platform.pathSeparator}$folderName-backup-$timestamp.zip');
    final encoder = ZipFileEncoder();
    encoder.create(zipFile.path);
    await encoder.addDirectory(source, includeDirName: true);
    encoder.close();
    return zipFile;
  }

  /// Imports a `.zip` world backup (or any zip whose top-level entries are a
  /// single world folder) into `saves/`.
  static Future<void> importWorldZip(String instanceId, File zipFile) async {
    final savesDir = await McPaths.instanceSubDir(instanceId, 'saves');
    final bytes = await zipFile.readAsBytes();
    final archive = ZipDecoder().decodeBytes(bytes);
    if (archive.files.length > _maxWorldZipEntries) {
      throw const FormatException('World archive has too many entries.');
    }

    final topLevelDirs = <String>{};
    for (final entry in archive) {
      final firstSegment = entry.name.split('/').first;
      if (firstSegment.isNotEmpty) topLevelDirs.add(firstSegment);
    }
    final worldName = topLevelDirs.length == 1 ? topLevelDirs.first : zipFile.uri.pathSegments.last.replaceAll('.zip', '');

    var totalUnpacked = 0;
    for (final entry in archive) {
      if (!entry.isFile || entry.isSymbolicLink) continue;
      final relativePath = topLevelDirs.length == 1 ? entry.name : '$worldName/${entry.name}';
      final resolved = safeJoin(savesDir.path, relativePath);
      if (resolved == null) continue;
      if (entry.size > _maxWorldUnpackedBytes) {
        throw const FormatException('World archive entry exceeds size limit.');
      }
      final content = entry.content as List<int>;
      totalUnpacked += content.length;
      if (totalUnpacked > _maxWorldUnpackedBytes) {
        throw const FormatException('World archive exceeds unpacked size limit.');
      }
      final outFile = File(resolved);
      await outFile.parent.create(recursive: true);
      await outFile.writeAsBytes(content);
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
        await entity.copy(destPath);
      }
    }
  }
}
