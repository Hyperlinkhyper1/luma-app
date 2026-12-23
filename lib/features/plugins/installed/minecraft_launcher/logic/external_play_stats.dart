import 'dart:convert';
import 'dart:io';

import 'package:sqlite3/sqlite3.dart' as sqlite;

import 'external_instance_import.dart';

/// How long one instance of another launcher was played, as that launcher
/// recorded it.
class ExternalPlayStats {
  const ExternalPlayStats({
    required this.launcher,
    required this.sourceKey,
    required this.name,
    required this.playTimeSeconds,
    this.lastPlayedAt,
  });

  final ExternalLauncher launcher;

  /// The same for the same instance on every scan.
  final String sourceKey;
  final String name;
  final int playTimeSeconds;
  final DateTime? lastPlayedAt;
}

/// What one launcher on this computer has to offer. [instances] only holds
/// the ones with playtime, so it is empty for a launcher that keeps none.
class ExternalLauncherStats {
  const ExternalLauncherStats(
    this.launcher,
    this.instances, {
    this.unreadable = false,
  });

  final ExternalLauncher launcher;
  final List<ExternalPlayStats> instances;

  /// Its data is there but could not be read, usually because the launcher
  /// has it locked.
  final bool unreadable;

  int get playTimeSeconds =>
      instances.fold(0, (sum, i) => sum + i.playTimeSeconds);
}

/// Reads the playtime other launchers keep. Everything is opened read-only.
///
/// The Modrinth App, Prism Launcher, MultiMC and CurseForge keep a total per
/// instance and no list of sessions. ATLauncher keeps no playtime on disk.
class ExternalPlayStatsScanner {
  const ExternalPlayStatsScanner._();

  static final _sep = Platform.pathSeparator;

  /// Every launcher found at its default location.
  static Future<List<ExternalLauncherStats>> scanAll([
    Map<String, String>? environment,
  ]) async {
    final found = <ExternalLauncherStats>[];
    for (final (launcher, root) in ExternalInstanceScanner.knownRoots(
      environment,
    )) {
      if (await _scanRoot(launcher, root) case final stats?) found.add(stats);
    }
    return merge(found);
  }

  /// The launcher in a folder the user picked: its data folder, the folder
  /// with its instances, or a single instance.
  static Future<List<ExternalLauncherStats>> scanFolder(Directory dir) async {
    for (final root in [dir, dir.parent]) {
      for (final (marker, launcher) in const [
        ('app.db', ExternalLauncher.modrinth),
        ('multimc.cfg', ExternalLauncher.multiMc),
        ('prismlauncher.cfg', ExternalLauncher.prism),
      ]) {
        if (!await File('${root.path}$_sep$marker').exists()) continue;
        if (await _scanRoot(launcher, root) case final stats?) return [stats];
      }
    }
    if (await _instanceStats(dir) case final single?) {
      return [
        ExternalLauncherStats(single.launcher, [
          if (single.playTimeSeconds > 0) single,
        ]),
      ];
    }
    for (final sub in const [
      '',
      'instances',
      'Instances',
      'minecraft/Instances',
    ]) {
      final folder = sub.isEmpty
          ? dir
          : Directory('${dir.path}$_sep${sub.replaceAll('/', _sep)}');
      final stats = await _scanInstances(folder);
      if (stats.isNotEmpty) return stats;
    }
    return const [];
  }

  /// One entry per launcher, with an instance that turned up in two places
  /// (the Modrinth App renamed its data folder once) counted once.
  static List<ExternalLauncherStats> merge(
    Iterable<ExternalLauncherStats> found,
  ) {
    final byLauncher = <ExternalLauncher, Map<String, ExternalPlayStats>>{};
    final unreadable = <ExternalLauncher>{};
    for (final stats in found) {
      final instances = byLauncher.putIfAbsent(stats.launcher, () => {});
      if (stats.unreadable) unreadable.add(stats.launcher);
      for (final instance in stats.instances) {
        final known = instances[instance.sourceKey];
        if (known == null || instance.playTimeSeconds > known.playTimeSeconds) {
          instances[instance.sourceKey] = instance;
        }
      }
    }
    return [
      for (final launcher in ExternalLauncher.values)
        if (byLauncher[launcher] case final instances?)
          ExternalLauncherStats(
            launcher,
            instances.values.toList()
              ..sort((a, b) => b.playTimeSeconds.compareTo(a.playTimeSeconds)),
            unreadable: unreadable.contains(launcher),
          ),
    ];
  }

  static Future<ExternalLauncherStats?> _scanRoot(
    ExternalLauncher launcher,
    Directory root,
  ) async {
    if (!await root.exists()) return null;
    switch (launcher) {
      case ExternalLauncher.modrinth:
        return _scanModrinth(root);
      case ExternalLauncher.prism || ExternalLauncher.multiMc:
        final dir = await ExternalInstanceScanner.mmcInstancesDir(
          launcher,
          root,
        );
        if (!await dir.exists()) return null;
        return _only(
          launcher,
          await _scanInstances(dir, mmcLauncher: launcher),
        );
      case ExternalLauncher.curseForge:
        return _only(launcher, await _scanInstances(root));
      case ExternalLauncher.atLauncher:
        return await Directory('${root.path}${_sep}instances').exists()
            ? ExternalLauncherStats(launcher, const [])
            : null;
    }
  }

  static ExternalLauncherStats _only(
    ExternalLauncher launcher,
    List<ExternalLauncherStats> found,
  ) => found.firstWhere(
    (stats) => stats.launcher == launcher,
    orElse: () => ExternalLauncherStats(launcher, const []),
  );

  static Future<List<ExternalLauncherStats>> _scanInstances(
    Directory dir, {
    ExternalLauncher mmcLauncher = ExternalLauncher.prism,
  }) async {
    if (!await dir.exists()) return const [];
    final found = <ExternalLauncherStats>[];
    try {
      await for (final entity in dir.list()) {
        if (entity is! Directory) continue;
        final stats = await _instanceStats(entity, mmcLauncher: mmcLauncher);
        if (stats == null) continue;
        found.add(
          ExternalLauncherStats(stats.launcher, [
            if (stats.playTimeSeconds > 0) stats,
          ]),
        );
      }
    } on FileSystemException {
      return merge(found);
    }
    return merge(found);
  }

  /// The record in one instance folder of Prism Launcher, MultiMC or
  /// CurseForge, null when it is not one of those.
  static Future<ExternalPlayStats?> _instanceStats(
    Directory dir, {
    ExternalLauncher mmcLauncher = ExternalLauncher.prism,
  }) async {
    final cfg = File('${dir.path}${_sep}instance.cfg');
    final curseForge = File('${dir.path}${_sep}minecraftinstance.json');
    try {
      if (await cfg.exists()) {
        return parseMmcPlayStats(await cfg.readAsString(), dir, mmcLauncher);
      }
      if (await curseForge.exists()) {
        final json = jsonDecode(await curseForge.readAsString());
        if (json is Map<String, dynamic>) {
          return parseCurseForgePlayStats(json, dir);
        }
      }
    } on FormatException {
      return null;
    } on FileSystemException {
      return null;
    }
    return null;
  }

  /// Play time is split in two there: what was already reported to Modrinth
  /// and what still has to be.
  static Future<ExternalLauncherStats> _scanModrinth(Directory root) async {
    const launcher = ExternalLauncher.modrinth;
    final file = File('${root.path}${_sep}app.db');
    if (!await file.exists()) return const ExternalLauncherStats(launcher, []);
    sqlite.Database? db;
    try {
      db = sqlite.sqlite3.open(file.path, mode: sqlite.OpenMode.readOnly);
      final tables = {
        for (final row in db.select(
          "SELECT name FROM sqlite_master WHERE type = 'table'",
        ))
          row['name'] as String,
      };
      final table = const [
        'instances',
        'profiles',
      ].where(tables.contains).firstOrNull;
      if (table == null) return const ExternalLauncherStats(launcher, []);
      final rows = db.select(
        'SELECT name, path, created, last_played, '
        'MAX(submitted_time_played, 0) + MAX(recent_time_played, 0) AS seconds '
        'FROM $table',
      );
      return merge([
        ExternalLauncherStats(launcher, [
          for (final row in rows)
            if (row['seconds'] case final int seconds when seconds > 0)
              ExternalPlayStats(
                launcher: launcher,
                // The folder alone would mix up two instances that used the
                // same name after each other, or on two synced computers.
                sourceKey: '${row['path']}|${row['created']}'.toLowerCase(),
                name: '${row['name']}',
                playTimeSeconds: seconds,
                lastPlayedAt: _fromEpoch(row['last_played'], 1000),
              ),
        ]),
      ]).single;
    } on sqlite.SqliteException {
      return const ExternalLauncherStats(launcher, [], unreadable: true);
    } finally {
      db?.close();
    }
  }
}

/// Reads `instance.cfg` of Prism Launcher and MultiMC, which count in
/// seconds.
ExternalPlayStats parseMmcPlayStats(
  String instanceCfg,
  Directory dir,
  ExternalLauncher launcher,
) {
  final cfg = parseLauncherIni(instanceCfg);
  final name = cfg['name']?.trim() ?? '';
  final seconds = int.tryParse(cfg['totalTimePlayed'] ?? '') ?? 0;
  return ExternalPlayStats(
    launcher: launcher,
    sourceKey: _folderKey(dir),
    name: name.isEmpty ? _folderName(dir) : name,
    playTimeSeconds: seconds < 0 ? 0 : seconds,
    lastPlayedAt: _fromEpoch(int.tryParse(cfg['lastLaunchTime'] ?? ''), 1),
  );
}

/// Reads CurseForge's `minecraftinstance.json`, which counts in milliseconds.
ExternalPlayStats parseCurseForgePlayStats(
  Map<String, dynamic> json,
  Directory dir,
) {
  final name = json['name'];
  final guid = json['guid'];
  final played = json['timePlayed'];
  final last = json['lastPlayed'];
  final lastPlayed = last is String ? DateTime.tryParse(last) : null;
  return ExternalPlayStats(
    launcher: ExternalLauncher.curseForge,
    sourceKey: guid is String && guid.isNotEmpty
        ? guid.toLowerCase()
        : _folderKey(dir),
    name: name is String && name.trim().isNotEmpty
        ? name.trim()
        : _folderName(dir),
    playTimeSeconds: played is num && played > 0 ? played ~/ 1000 : 0,
    // Never played is written as the year 1.
    lastPlayedAt: lastPlayed != null && lastPlayed.year > 1970
        ? lastPlayed.toLocal()
        : null,
  );
}

DateTime? _fromEpoch(Object? value, int millisecondsPerUnit) =>
    value is int && value > 0
    ? DateTime.fromMillisecondsSinceEpoch(value * millisecondsPerUnit)
    : null;

String _folderKey(Directory dir) =>
    dir.absolute.path.replaceAll('\\', '/').toLowerCase();

String _folderName(Directory dir) =>
    dir.uri.pathSegments.where((s) => s.isNotEmpty).last;
