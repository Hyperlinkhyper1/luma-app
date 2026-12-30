import 'dart:io';
import 'dart:typed_data';

import '../../../../../l10n/current_l.dart';
import 'mc_nbt_reader.dart';
import 'mc_paths.dart';
import 'nbt_bytes.dart';
import 'world_map/world_map.dart';
import 'world_reader.dart';

/// A spot in a world.
class WorldSpot {
  const WorldSpot(this.dimension, this.x, this.y, this.z);
  final String dimension;
  final int x;
  final int y;
  final int z;
}

/// What a world's settings can be changed to. Anything the world doesn't
/// record is null and can't be changed.
class WorldLevel {
  const WorldLevel({
    this.name,
    this.gameType,
    this.difficulty,
    this.hardcore = false,
    this.difficultyLocked = false,
    this.commands,
    this.spawn,
    this.player,
  });

  static const difficulties = ['peaceful', 'easy', 'normal', 'hard'];

  final String? name;
  final int? gameType;

  /// An index in [difficulties].
  final int? difficulty;
  final bool hardcore;
  final bool difficultyLocked;
  final bool? commands;
  final WorldSpot? spawn;

  /// Where the owner of the world last was.
  final WorldSpot? player;
}

/// Reads and changes the settings in a world's `level.dat`. A change replaces
/// only the bytes of that one value, so nothing a mod or a newer Minecraft
/// keeps in there can get lost.
class WorldLevelFile {
  const WorldLevelFile(this.world);

  static Future<WorldLevelFile> of(String instanceId, String folderName) async {
    final saves = await McPaths.instanceSubDir(instanceId, 'saves');
    return WorldLevelFile(
      Directory('${saves.path}${Platform.pathSeparator}$folderName'),
    );
  }

  final Directory world;

  File _file(String name) =>
      File([world.path, ...name.split('/')].join(Platform.pathSeparator));

  static Future<Uint8List> _unzipped(File file) async {
    final plain = gzip.decode(await file.readAsBytes());
    return plain is Uint8List ? plain : Uint8List.fromList(plain);
  }

  /// Whether the game has this world open: it keeps `session.lock` locked.
  Future<bool> inUse() async {
    final lock = _file('session.lock');
    if (!await lock.exists()) return false;
    // Windows refuses to read a locked file, so there is no need to take the
    // lock, which would stop the game from opening the world at that moment.
    if (Platform.isWindows) {
      try {
        await lock.readAsBytes();
        return false;
      } on FileSystemException {
        return true;
      }
    }
    RandomAccessFile? file;
    try {
      file = await lock.open(mode: FileMode.append);
      await file.lock(FileLock.exclusive);
      await file.unlock();
      return false;
    } on FileSystemException {
      return true;
    } finally {
      await file?.close();
    }
  }

  /// Throws when the game has one of the worlds in the game folder [gameDir]
  /// open: a copy made now would hold parts of different moments.
  static Future<void> refuseOpenWorlds(Directory gameDir) async {
    final saves = Directory('${gameDir.path}${Platform.pathSeparator}saves');
    if (!await saves.exists()) return;
    await for (final world in saves.list()) {
      if (world is Directory) await WorldLevelFile(world)._refuseWhenInUse();
    }
  }

  Future<WorldLevel> read() async {
    final root = NbtReader(await _unzipped(_file('level.dat'))).parseRoot();
    final data = root['Data'];
    if (data is! Map) throw WorldReaderException(currentL.mcWorldUnreadable);
    final settings = data['difficulty_settings'];
    final newer = settings is Map ? settings : null;
    final named = WorldLevel.difficulties.indexOf('${newer?['difficulty']}');
    final commands = data['allowCommands'];
    return WorldLevel(
      name: data['LevelName'] as String?,
      gameType: data['GameType'] as int?,
      difficulty: named >= 0 ? named : data['Difficulty'] as int?,
      hardcore: (newer?['hardcore'] ?? data['hardcore']) == 1,
      difficultyLocked: (newer?['locked'] ?? data['DifficultyLocked']) == 1,
      commands: commands is int ? commands != 0 : null,
      spawn: _spawn(data),
      player: await _player(data),
    );
  }

  static WorldSpot? _spawn(Map<dynamic, dynamic> data) {
    final spawn = data['spawn'];
    if (spawn is Map) {
      final at = spawn['pos'];
      if (at is List && at.length == 3) {
        return WorldSpot(
          spawn['dimension'] as String? ?? WorldDimension.overworld,
          at[0] as int,
          at[1] as int,
          at[2] as int,
        );
      }
    }
    final (x, y, z) = (data['SpawnX'], data['SpawnY'], data['SpawnZ']);
    return x is int && z is int
        ? WorldSpot(WorldDimension.overworld, x, y is int ? y : 64, z)
        : null;
  }

  /// The file of the world's owner, which Minecraft 26.1 took out of
  /// `level.dat`.
  File? _playerFile(Map<dynamic, dynamic> data) {
    final owner = data['singleplayer_uuid'];
    if (owner is! List || owner.length != 4) return null;
    final hex = [
      for (final part in owner)
        ((part as int) & 0xFFFFFFFF).toRadixString(16).padLeft(8, '0'),
    ].join();
    final id = [
      hex.substring(0, 8),
      hex.substring(8, 12),
      hex.substring(12, 16),
      hex.substring(16, 20),
      hex.substring(20),
    ].join('-');
    return _file('players/data/$id.dat');
  }

  Future<WorldSpot?> _player(Map<dynamic, dynamic> data) async {
    try {
      var player = data['Player'];
      if (player is! Map) {
        final file = _playerFile(data);
        if (file == null || !await file.exists()) return null;
        player = NbtReader(await _unzipped(file)).parseRoot();
      }
      final at = player['Pos'];
      if (at is! List || at.length != 3) return null;
      final dimension = switch (player['Dimension']) {
        final String id => id,
        -1 => WorldDimension.nether,
        1 => WorldDimension.end,
        _ => WorldDimension.overworld,
      };
      final [x, y, z] = [for (final v in at) (v as num).floor()];
      return WorldSpot(dimension, x, y, z);
    } catch (_) {
      // The map can do without the player.
      return null;
    }
  }

  Future<void> rename(String name) =>
      _change((bytes) => replaceNbt(bytes, ['Data', 'LevelName'], name));

  Future<void> setCommands(bool allowed) => _change(
    (bytes) => replaceNbt(bytes, ['Data', 'allowCommands'], allowed ? 1 : 0),
  );

  Future<void> setDifficulty(int difficulty) => _change(
    (bytes) =>
        replaceNbt(bytes, [
          'Data',
          'difficulty_settings',
          'difficulty',
        ], WorldLevel.difficulties[difficulty]) ??
        replaceNbt(bytes, ['Data', 'Difficulty'], difficulty),
  );

  /// The game mode of the world and of its owner, who otherwise keeps the one
  /// they had.
  Future<void> setGameMode(int mode) async {
    await _refuseWhenInUse();
    final level = _file('level.dat');
    final data = NbtReader(await _unzipped(level)).parseRoot()['Data'];
    final player = data is Map ? _playerFile(data) : null;
    if (player != null && await player.exists()) {
      await _replace(
        player,
        (bytes) => replaceNbt(bytes, ['playerGameType'], mode) ?? bytes,
      );
    }
    await _replace(level, (bytes) {
      final changed = replaceNbt(bytes, ['Data', 'GameType'], mode);
      return changed == null
          ? null
          : replaceNbt(changed, ['Data', 'Player', 'playerGameType'], mode) ??
                changed;
    });
  }

  Future<void> _refuseWhenInUse() async {
    if (await inUse()) throw WorldReaderException(currentL.mcWorldInUse);
  }

  Future<void> _change(Uint8List? Function(Uint8List bytes) edit) async {
    await _refuseWhenInUse();
    await _replace(_file('level.dat'), edit);
  }

  /// Keeps the previous file as `<name>_old`, the way the game does, and only
  /// puts a complete new one in its place.
  static Future<void> _replace(
    File file,
    Uint8List? Function(Uint8List bytes) edit,
  ) async {
    final changed = edit(await _unzipped(file));
    if (changed == null) {
      throw WorldReaderException(currentL.mcWorldUnreadable);
    }
    NbtReader(changed).parseRoot();
    final fresh = File('${file.path}_luma');
    await fresh.writeAsBytes(gzip.encode(changed), flush: true);
    await file.copy('${file.path}_old');
    await fresh.rename(file.path);
  }
}
