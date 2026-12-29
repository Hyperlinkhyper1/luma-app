import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

import '../../../../../l10n/current_l.dart';
import '../minecraft_launcher_repository.dart';
import 'curseforge_api_client.dart';
import 'instance_lock.dart';
import 'instance_mover.dart';
import 'launcher_storage.dart';
import 'mc_paths.dart';
import 'modrinth_api_client.dart';
import 'other_launchers/hand_over.dart';
import 'other_launchers/other_launcher.dart';
import 'safe_copy.dart';
import 'safe_path.dart';
import 'world_level.dart';
import 'world_reader.dart';

/// The other launchers luma can pull an instance out of.
enum ExternalLauncher {
  atLauncher('ATLauncher'),
  modrinth('Modrinth App'),
  prism('Prism Launcher'),
  multiMc('MultiMC'),
  curseForge('CurseForge');

  const ExternalLauncher(this.displayName);
  final String displayName;
}

/// Catalogue ids another launcher already knows for one of its files, keyed
/// by the file's path relative to the game folder (`mods/foo.jar`).
class ExternalContentHint {
  const ExternalContentHint({this.projectId, this.versionId, this.projectName, this.iconUrl});
  final String? projectId;
  final String? versionId;
  final String? projectName;
  final String? iconUrl;
}

/// One instance found in another launcher's data. Importing copies [gameDir]
/// into a fresh luma instance, moves it there, or links to it so the game
/// plays right where it is.
class ExternalInstance {
  const ExternalInstance({
    required this.launcher,
    required this.name,
    required this.mcVersion,
    required this.loader,
    required this.gameDir,
    this.loaderVersion,
    this.iconFile,
    this.hints = const {},
    this.extraDisabledDir,
  });

  final ExternalLauncher launcher;
  final String name;
  final String mcVersion;

  /// One of luma's loader ids: vanilla, fabric, forge, neoforge, quilt.
  final String loader;
  final String? loaderVersion;
  final Directory gameDir;
  final File? iconFile;
  final Map<String, ExternalContentHint> hints;

  /// ATLauncher moves disabled mods out to their own folder instead of
  /// renaming them; those come back as `mods/<file>.disabled`.
  final Directory? extraDisabledDir;

  String get key => gameDir.absolute.path.toLowerCase();
}

/// Normalises a loader name from any launcher onto luma's ids.
String? normalizeLoader(String raw) {
  final value = raw.toLowerCase().replaceAll(RegExp(r'[\s_]'), '');
  if (value.isEmpty || value == 'vanilla' || value == 'minecraft') return 'vanilla';
  if (value.contains('neoforge') || value.contains('neoforged')) return 'neoforge';
  if (value.contains('forge')) return 'forge';
  if (value.contains('fabric')) return 'fabric';
  if (value.contains('quilt')) return 'quilt';
  return null;
}

/// Strips the Minecraft-version wrapping some launchers put around a loader
/// version (`1.20.1-47.2.0`, `0.15.11-1.20.1`), leaving what luma's
/// installers expect.
String? normalizeLoaderVersion(String loader, String? version, String mcVersion) {
  if (loader == 'vanilla' || version == null) return null;
  var v = version.trim();
  if (v.isEmpty) return null;
  if (v.startsWith('$mcVersion-')) v = v.substring(mcVersion.length + 1);
  if (v.endsWith('-$mcVersion')) v = v.substring(0, v.length - mcVersion.length - 1);
  return v.isEmpty ? null : v;
}

ExternalContentHint? _hintFromAtMod(Map<String, dynamic> mod) {
  final mr = mod['modrinthProject'];
  final mrVersion = mod['modrinthVersion'];
  if (mr is Map && mr['id'] is String) {
    return ExternalContentHint(
      projectId: mr['id'] as String,
      versionId: mrVersion is Map ? mrVersion['id'] as String? : null,
      projectName: mr['title'] as String? ?? mod['name'] as String?,
      iconUrl: mr['icon_url'] as String?,
    );
  }
  final cfProject = mod['curseForgeProjectId'];
  if (cfProject is num) {
    final cfFile = mod['curseForgeFileId'];
    return ExternalContentHint(
      projectId: '${CurseForgeApiClient.idPrefix}${cfProject.toInt()}',
      versionId: cfFile is num ? '${CurseForgeApiClient.idPrefix}${cfFile.toInt()}' : null,
      projectName: mod['name'] as String?,
    );
  }
  return null;
}

/// Parses an ATLauncher `instance.json`. Its top level is the Minecraft
/// version manifest (so `id` is the game version); the launcher's own
/// metadata sits under `launcher`.
ExternalInstance? parseAtLauncherInstance(Map<String, dynamic> json, Directory dir) {
  final launcher = json['launcher'];
  if (launcher is! Map<String, dynamic>) return null;
  final mcVersion = json['id'] as String?;
  if (mcVersion == null || mcVersion.isEmpty) return null;
  final loaderJson = launcher['loaderVersion'];
  var loader = 'vanilla';
  String? loaderVersion;
  if (loaderJson is Map<String, dynamic>) {
    loader = normalizeLoader(loaderJson['type'] as String? ?? '') ?? 'vanilla';
    loaderVersion = normalizeLoaderVersion(loader, loaderJson['version'] as String?, mcVersion);
  }
  final hints = <String, ExternalContentHint>{};
  for (final mod in (launcher['mods'] as List?) ?? const []) {
    if (mod is! Map<String, dynamic>) continue;
    final file = mod['file'] as String?;
    if (file == null) continue;
    final hint = _hintFromAtMod(mod);
    if (hint == null) continue;
    final path = mod['path'] as String?;
    final folder = const {'mods', 'resourcepacks', 'shaderpacks'}.contains(path)
        ? path!
        : switch (mod['type']) {
            'resourcepack' => 'resourcepacks',
            'shaderpack' => 'shaderpacks',
            _ => 'mods',
          };
    hints['$folder/$file'] = hint;
  }
  final icon = File('${dir.path}${Platform.pathSeparator}instance.png');
  return ExternalInstance(
    launcher: ExternalLauncher.atLauncher,
    name: (launcher['name'] as String?)?.trim().isNotEmpty == true
        ? (launcher['name'] as String).trim()
        : dir.uri.pathSegments.where((s) => s.isNotEmpty).last,
    mcVersion: mcVersion,
    loader: loader,
    loaderVersion: loaderVersion,
    gameDir: dir,
    iconFile: icon.existsSync() ? icon : null,
    hints: hints,
    extraDisabledDir: Directory('${dir.path}${Platform.pathSeparator}disabledmods'),
  );
}

/// Parses a Prism Launcher / MultiMC instance from its `mmc-pack.json`
/// components and `instance.cfg`.
ExternalInstance? parseMmcInstance({
  required Map<String, dynamic> pack,
  required String instanceCfg,
  required Directory dir,
  required ExternalLauncher launcher,
  Directory? iconsDir,
}) {
  String? mcVersion;
  var loader = 'vanilla';
  String? loaderVersion;
  for (final component in (pack['components'] as List?) ?? const []) {
    if (component is! Map<String, dynamic>) continue;
    final version = component['version'] as String?;
    switch (component['uid']) {
      case 'net.minecraft':
        mcVersion = version;
      case 'net.fabricmc.fabric-loader':
        loader = 'fabric';
        loaderVersion = version;
      case 'org.quiltmc.quilt-loader':
        loader = 'quilt';
        loaderVersion = version;
      case 'net.minecraftforge':
        loader = 'forge';
        loaderVersion = version;
      case 'net.neoforged':
        loader = 'neoforge';
        loaderVersion = version;
    }
  }
  if (mcVersion == null) return null;
  final cfg = parseLauncherIni(instanceCfg);
  final sep = Platform.pathSeparator;
  final gameDir = [
    Directory('${dir.path}$sep.minecraft'),
    Directory('${dir.path}${sep}minecraft'),
  ].firstWhere((d) => d.existsSync(), orElse: () => Directory('${dir.path}$sep.minecraft'));
  File? icon;
  final iconKey = cfg['iconKey'];
  if (iconsDir != null && iconKey != null && iconKey.isNotEmpty && !iconKey.contains(RegExp(r'[\\/:]'))) {
    final candidate = File('${iconsDir.path}$sep$iconKey.png');
    if (candidate.existsSync()) icon = candidate;
  }
  return ExternalInstance(
    launcher: launcher,
    name: (cfg['name']?.trim().isNotEmpty ?? false) ? cfg['name']!.trim() : dir.uri.pathSegments.where((s) => s.isNotEmpty).last,
    mcVersion: mcVersion,
    loader: loader,
    loaderVersion: normalizeLoaderVersion(loader, loaderVersion, mcVersion),
    gameDir: gameDir,
    iconFile: icon,
  );
}

/// Parses a CurseForge app `minecraftinstance.json`.
ExternalInstance? parseCurseForgeInstance(Map<String, dynamic> json, Directory dir) {
  final mcVersion = (json['gameVersion'] as String?) ??
      ((json['baseModLoader'] as Map?)?['minecraftVersion'] as String?);
  if (mcVersion == null || mcVersion.isEmpty) return null;
  var loader = 'vanilla';
  String? loaderVersion;
  final base = json['baseModLoader'];
  if (base is Map && base['name'] is String) {
    final name = base['name'] as String;
    final dash = name.indexOf('-');
    loader = normalizeLoader(dash < 0 ? name : name.substring(0, dash)) ?? 'vanilla';
    loaderVersion = normalizeLoaderVersion(loader, dash < 0 ? null : name.substring(dash + 1), mcVersion);
  }
  final hints = <String, ExternalContentHint>{};
  for (final addon in (json['installedAddons'] as List?) ?? const []) {
    if (addon is! Map<String, dynamic>) continue;
    final file = addon['installedFile'];
    if (file is! Map<String, dynamic>) continue;
    final fileName = file['fileName'] as String?;
    final addonId = addon['addonID'];
    if (fileName == null || addonId is! num) continue;
    final fileId = file['id'];
    final folder = switch (addon['type'] ?? (addon['categoryClass'] as Map?)?['id']) {
      12 => 'resourcepacks',
      6552 => 'shaderpacks',
      _ => 'mods',
    };
    hints['$folder/$fileName'] = ExternalContentHint(
      projectId: '${CurseForgeApiClient.idPrefix}${addonId.toInt()}',
      versionId: fileId is num ? '${CurseForgeApiClient.idPrefix}${fileId.toInt()}' : null,
      projectName: addon['name'] as String?,
    );
  }
  return ExternalInstance(
    launcher: ExternalLauncher.curseForge,
    name: (json['name'] as String?)?.trim().isNotEmpty == true
        ? (json['name'] as String).trim()
        : dir.uri.pathSegments.where((s) => s.isNotEmpty).last,
    mcVersion: mcVersion,
    loader: loader,
    loaderVersion: loaderVersion,
    gameDir: dir,
    hints: hints,
  );
}

/// Parses an old (pre-database) Modrinth App `profile.json`.
ExternalInstance? parseModrinthProfileJson(Map<String, dynamic> json, Directory dir) {
  final meta = json['metadata'];
  if (meta is! Map<String, dynamic>) return null;
  final mcVersion = meta['game_version'] as String?;
  if (mcVersion == null) return null;
  final loader = normalizeLoader(meta['loader'] as String? ?? '') ?? 'vanilla';
  final loaderJson = meta['loader_version'];
  final loaderVersion = loaderJson is Map ? loaderJson['id'] as String? : loaderJson as String?;
  final icon = json['icon_path'] as String?;
  return ExternalInstance(
    launcher: ExternalLauncher.modrinth,
    name: meta['name'] as String? ?? dir.uri.pathSegments.where((s) => s.isNotEmpty).last,
    mcVersion: mcVersion,
    loader: loader,
    loaderVersion: normalizeLoaderVersion(loader, loaderVersion, mcVersion),
    gameDir: dir,
    iconFile: icon != null && File(icon).existsSync() ? File(icon) : null,
  );
}

/// The `key=value` lines of a Prism Launcher or MultiMC config file.
Map<String, String> parseLauncherIni(String text) {
  final out = <String, String>{};
  for (final line in const LineSplitter().convert(text)) {
    final eq = line.indexOf('=');
    if (eq <= 0 || line.startsWith('[') || line.startsWith('#')) continue;
    out.putIfAbsent(line.substring(0, eq).trim(), () => line.substring(eq + 1).trim());
  }
  return out;
}

/// Finds instances in other launchers' data folders. Everything is opened
/// read-only; a launcher that's missing or unreadable just contributes none.
class ExternalInstanceScanner {
  const ExternalInstanceScanner._();

  static String _join(String base, String relative) =>
      '$base${Platform.pathSeparator}${relative.replaceAll('/', Platform.pathSeparator)}';

  /// The default data folders of each supported launcher on this platform.
  static List<(ExternalLauncher, Directory)> knownRoots([Map<String, String>? environment]) {
    final env = environment ?? Platform.environment;
    final roots = <(ExternalLauncher, Directory)>[];
    void add(ExternalLauncher launcher, String? base, List<String> relatives) {
      if (base == null || base.isEmpty) return;
      for (final r in relatives) {
        roots.add((launcher, Directory(_join(base, r))));
      }
    }

    if (Platform.isWindows) {
      final appData = env['APPDATA'];
      final home = env['USERPROFILE'];
      add(ExternalLauncher.atLauncher, appData, const ['ATLauncher']);
      add(ExternalLauncher.atLauncher, home, const ['ATLauncher', 'Documents/ATLauncher', 'OneDrive/ATLauncher']);
      add(ExternalLauncher.modrinth, appData, const ['ModrinthApp', 'com.modrinth.theseus']);
      add(ExternalLauncher.prism, appData, const ['PrismLauncher']);
      add(ExternalLauncher.prism, env['LOCALAPPDATA'], const ['Programs/PrismLauncher']);
      add(ExternalLauncher.multiMc, home, const ['MultiMC', 'Documents/MultiMC']);
      add(ExternalLauncher.curseForge, home, const ['curseforge/minecraft/Instances']);
    } else if (Platform.isMacOS) {
      final support = env['HOME'] == null ? null : _join(env['HOME']!, 'Library/Application Support');
      add(ExternalLauncher.atLauncher, support, const ['ATLauncher']);
      add(ExternalLauncher.modrinth, support, const ['ModrinthApp', 'com.modrinth.theseus']);
      add(ExternalLauncher.prism, support, const ['PrismLauncher']);
      add(ExternalLauncher.curseForge, env['HOME'], const ['Documents/curseforge/minecraft/Instances']);
    } else if (Platform.isLinux) {
      final home = env['HOME'];
      add(ExternalLauncher.atLauncher, home, const ['ATLauncher', '.local/share/atlauncher', '.local/share/ATLauncher']);
      add(ExternalLauncher.modrinth, home, const ['.local/share/ModrinthApp', '.local/share/com.modrinth.theseus']);
      add(ExternalLauncher.prism, home, const [
        '.local/share/PrismLauncher',
        '.var/app/org.prismlauncher.PrismLauncher/data/PrismLauncher',
      ]);
      add(ExternalLauncher.multiMc, home, const ['.local/share/multimc', 'MultiMC']);
    }
    return roots;
  }

  /// Every instance in every launcher found at its default location.
  static Future<List<ExternalInstance>> scanAll([Map<String, String>? environment]) async {
    final found = <String, ExternalInstance>{};
    for (final (launcher, dir) in knownRoots(environment)) {
      if (!await dir.exists()) continue;
      for (final instance in await _scanLauncherRoot(launcher, dir)) {
        found.putIfAbsent(instance.key, () => instance);
      }
    }
    return found.values.toList();
  }

  /// Instances in a folder the user picked: an instance folder itself, a
  /// launcher's data folder, or a folder holding instance folders.
  static Future<List<ExternalInstance>> scanFolder(Directory dir) async {
    if (!await dir.exists()) return const [];
    final single = await _parseInstanceDir(dir);
    if (single != null) return [single];
    final sep = Platform.pathSeparator;
    if (await File('${dir.path}${sep}app.db').exists() || await Directory('${dir.path}${sep}profiles').exists()) {
      return _scanLauncherRoot(ExternalLauncher.modrinth, dir);
    }
    final isMultiMc = await File('${dir.path}${sep}multimc.cfg').exists();
    if (isMultiMc ||
        await File('${dir.path}${sep}prismlauncher.cfg').exists() ||
        await Directory('${dir.path}${sep}instances').exists()) {
      final launcher = isMultiMc ? ExternalLauncher.multiMc : ExternalLauncher.prism;
      final viaRoot = await _scanLauncherRoot(launcher, dir);
      if (viaRoot.isNotEmpty) return viaRoot;
    }
    return _scanChildren(dir, iconsDir: Directory('${dir.parent.path}${sep}icons'));
  }

  static Future<List<ExternalInstance>> _scanLauncherRoot(ExternalLauncher launcher, Directory root) async {
    final sep = Platform.pathSeparator;
    switch (launcher) {
      case ExternalLauncher.atLauncher:
        return _scanChildren(Directory('${root.path}${sep}instances'));
      case ExternalLauncher.prism:
      case ExternalLauncher.multiMc:
        final instancesDir = await mmcInstancesDir(launcher, root);
        return _scanChildren(instancesDir, iconsDir: Directory('${root.path}${sep}icons'), mmcLauncher: launcher);
      case ExternalLauncher.curseForge:
        return _scanChildren(root);
      case ExternalLauncher.modrinth:
        return _scanModrinth(root);
    }
  }

  /// Where a Prism Launcher or MultiMC data folder keeps its instances, which
  /// the user can have moved elsewhere.
  static Future<Directory> mmcInstancesDir(ExternalLauncher launcher, Directory root) async {
    final sep = Platform.pathSeparator;
    final cfgName = launcher == ExternalLauncher.prism ? 'prismlauncher.cfg' : 'multimc.cfg';
    final cfgFile = File('${root.path}$sep$cfgName');
    if (await cfgFile.exists()) {
      try {
        final custom = parseLauncherIni(await cfgFile.readAsString())['InstanceDir'];
        if (custom != null && custom.isNotEmpty) {
          return Directory(File(custom).isAbsolute ? custom : _join(root.path, custom));
        }
      } catch (_) {}
    }
    return Directory('${root.path}${sep}instances');
  }

  static Future<List<ExternalInstance>> _scanChildren(
    Directory dir, {
    Directory? iconsDir,
    ExternalLauncher mmcLauncher = ExternalLauncher.prism,
  }) async {
    if (!await dir.exists()) return const [];
    final out = <ExternalInstance>[];
    try {
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! Directory) continue;
        final instance = await _parseInstanceDir(entity, iconsDir: iconsDir, mmcLauncher: mmcLauncher);
        if (instance != null) out.add(instance);
      }
    } on FileSystemException {
      return out;
    }
    out.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return out;
  }

  static Future<Map<String, dynamic>?> _readJson(File file) async {
    try {
      if (!await file.exists()) return null;
      final decoded = jsonDecode(await file.readAsString());
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  static Future<ExternalInstance?> _parseInstanceDir(
    Directory dir, {
    Directory? iconsDir,
    ExternalLauncher mmcLauncher = ExternalLauncher.prism,
  }) async {
    final sep = Platform.pathSeparator;
    final at = await _readJson(File('${dir.path}${sep}instance.json'));
    if (at != null) return parseAtLauncherInstance(at, dir);
    final pack = await _readJson(File('${dir.path}${sep}mmc-pack.json'));
    if (pack != null) {
      final cfgFile = File('${dir.path}${sep}instance.cfg');
      final cfg = await cfgFile.exists() ? await cfgFile.readAsString() : '';
      return parseMmcInstance(
        pack: pack,
        instanceCfg: cfg,
        dir: dir,
        launcher: mmcLauncher,
        iconsDir: iconsDir ?? Directory('${dir.parent.parent.path}${sep}icons'),
      );
    }
    final cf = await _readJson(File('${dir.path}${sep}minecraftinstance.json'));
    if (cf != null) return parseCurseForgeInstance(cf, dir);
    final mr = await _readJson(File('${dir.path}${sep}profile.json'));
    if (mr != null) return parseModrinthProfileJson(mr, dir);
    return null;
  }

  /// The Modrinth App keeps instance metadata in `app.db`. Its schema has
  /// changed over the years, so both the current `instances` +
  /// `instance_content_sets` layout and the older `profiles` table are read,
  /// with per-folder `profile.json` files as the oldest fallback.
  static Future<List<ExternalInstance>> _scanModrinth(Directory root) async {
    final sep = Platform.pathSeparator;
    final profilesDir = Directory('${root.path}${sep}profiles');
    final out = <ExternalInstance>[];
    final dbFile = File('${root.path}${sep}app.db');
    if (await dbFile.exists()) {
      sqlite.Database? db;
      try {
        db = sqlite.sqlite3.open(dbFile.path, mode: sqlite.OpenMode.readOnly);
        final tables = db
            .select("SELECT name FROM sqlite_master WHERE type = 'table'")
            .map((r) => r['name'] as String)
            .toSet();
        final List<Map<String, Object?>> rows;
        if (tables.contains('instances') && tables.contains('instance_content_sets')) {
          rows = db.select(
            'SELECT i.name AS name, i.path AS path, i.icon_path AS icon_path, '
            's.game_version AS game_version, s.loader AS loader, s.loader_version AS loader_version '
            'FROM instances i JOIN instance_content_sets s ON s.id = i.applied_content_set_id',
          ).toList();
        } else if (tables.contains('profiles')) {
          rows = db.select(
            'SELECT name, path, icon_path, game_version, mod_loader AS loader, '
            'mod_loader_version AS loader_version FROM profiles',
          ).toList();
        } else {
          rows = const [];
        }
        for (final row in rows) {
          final path = row['path'] as String?;
          final mcVersion = row['game_version'] as String?;
          if (path == null || mcVersion == null || path.contains('..')) continue;
          final gameDir = File(path).isAbsolute ? Directory(path) : Directory('${profilesDir.path}$sep$path');
          if (!await gameDir.exists()) continue;
          final loader = normalizeLoader(row['loader'] as String? ?? '') ?? 'vanilla';
          final icon = row['icon_path'] as String?;
          out.add(ExternalInstance(
            launcher: ExternalLauncher.modrinth,
            name: (row['name'] as String?) ?? path,
            mcVersion: mcVersion,
            loader: loader,
            loaderVersion: normalizeLoaderVersion(loader, row['loader_version'] as String?, mcVersion),
            gameDir: gameDir,
            iconFile: icon != null && File(icon).existsSync() ? File(icon) : null,
          ));
        }
      } catch (_) {
      } finally {
        db?.close();
      }
    }
    if (out.isEmpty) out.addAll(await _scanChildren(profilesDir));
    out.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return out;
  }
}

/// Folders and files at the top of a game folder that belong to the old
/// launcher or are throwaway, and so are never copied.
const _skippedTopLevel = {
  'logs',
  'crash-reports',
  '.fabric',
  '.quilt',
  '.mixin.out',
  '.cache',
  'natives',
  'downloads',
  'disabledmods',
  'jarmods',
  'libraries',
  'loaders',
  'versions',
  'assets',
  'bin',
  'instance.json',
  'instance.png',
  'instance.cfg',
  'mmc-pack.json',
  'minecraftinstance.json',
  'profile.json',
};

const _contentFolders = {
  'mods': 'mod',
  'resourcepacks': 'resourcepack',
  'shaderpacks': 'shader',
};

/// What importing does with the other launcher's files.
enum ImportMode {
  copy,

  /// The files leave the other launcher, so nothing is stored twice.
  move,

  /// The instance plays from the other launcher's folder.
  link,
}

/// Turns an [ExternalInstance] into a new luma instance and records its
/// mods, resource packs and shaders so they show up and can be updated.
class ExternalInstanceImporter {
  const ExternalInstanceImporter._();

  /// In luma's own folder for as long as an instance's files are moving in.
  static const moveRecord = 'import_move.json';

  static Future<File> _record(String instanceId) async => File(
    '${(await McPaths.ownDir(instanceId)).path}'
    '${Platform.pathSeparator}$moveRecord',
  );

  /// Completes an [ImportMode.move] that was cut off, for a caller that holds
  /// the [InstanceLock]. As long as the other launcher's folder can't be
  /// reached, it is left for the next time.
  static Future<void> finishMove(String instanceId) async {
    final record = await _record(instanceId);
    if (!await record.exists()) return;
    final Object? json;
    try {
      json = jsonDecode(await record.readAsString());
    } on FormatException {
      return;
    }
    if (json case {'from': final String path}) {
      final from = Directory(path);
      if (!await from.exists()) return;
      await LauncherHandOver.checkNotInUse(from.path, from);
      await WorldLevelFile.refuseOpenWorlds(from);
      final disabled = json['disabledMods'];
      await InstanceMover.finish(
        from: from,
        to: await McPaths.instanceDir(instanceId),
        skip: _skippedTopLevel,
        disabledMods: disabled is String ? Directory(disabled) : null,
      );
      await record.delete();
    }
  }

  static Future<String> importInstance({
    required MinecraftLauncherRepository repository,
    required ExternalInstance source,
    ImportMode mode = ImportMode.copy,
    void Function(String status, double? fraction)? onStatus,
    void Function(List<String> files)? onSkipped,
    bool identifyOnModrinth = true,
  }) async {
    final folder = McPaths.normalizeFolder(source.gameDir);
    if (mode != ImportMode.copy && !await source.gameDir.exists()) {
      throw mode == ImportMode.link
          ? LinkedFolderMissingException(folder)
          : InstanceMoveException(folder, restored: true);
    }
    if (mode != ImportMode.link) {
      await WorldLevelFile.refuseOpenWorlds(Directory(folder));
    }
    if (mode == ImportMode.move) {
      await LauncherHandOver.checkNotInUse(source.name, Directory(folder));
    }
    // Read now: the icon can be among the files that are about to move.
    final icon = await _readIcon(source.iconFile);
    final instanceId = await repository.createInstance(
      name: source.name,
      versionId: source.mcVersion,
      loader: source.loader,
      loaderVersion: source.loaderVersion,
      linkedDir: mode == ImportMode.link ? folder : null,
    );
    // The instance is in the library from here on, where opening it would
    // already look through its files.
    return InstanceLock.run(
      instanceId,
      () => _fill(
        repository: repository,
        instanceId: instanceId,
        source: source,
        folder: folder,
        icon: icon,
        mode: mode,
        onStatus: onStatus,
        onSkipped: onSkipped,
        identifyOnModrinth: identifyOnModrinth,
      ),
    );
  }

  static Future<String> _fill({
    required MinecraftLauncherRepository repository,
    required String instanceId,
    required ExternalInstance source,
    required String folder,
    required ({Uint8List bytes, String ext})? icon,
    required ImportMode mode,
    required void Function(String status, double? fraction)? onStatus,
    required void Function(List<String> files)? onSkipped,
    required bool identifyOnModrinth,
  }) async {
    final instanceDir = await McPaths.instanceDir(instanceId);
    final ownDir = await McPaths.ownDir(instanceId);
    final sep = Platform.pathSeparator;

    switch (mode) {
      case ImportMode.copy:
        try {
          final skipped = await _copyFiles(source, instanceDir, onStatus);
          // One that was opened meanwhile was copied at different moments.
          await WorldLevelFile.refuseOpenWorlds(Directory(folder));
          if (skipped.isNotEmpty) onSkipped?.call(skipped);
        } catch (_) {
          await repository.deleteInstance(instanceId);
          await LauncherStorage.deleteInstanceFiles(instanceId);
          rethrow;
        }
      case ImportMode.move:
        final record = await _record(instanceId);
        try {
          await OtherLauncher.writeWhole(
            record,
            jsonEncode({
              'from': folder,
              'disabledMods': ?source.extraDisabledDir?.absolute.path,
            }),
          );
          await InstanceMover.move(
            from: Directory(folder),
            to: instanceDir,
            skip: _skippedTopLevel,
            disabledMods: source.extraDisabledDir,
            onStatus: onStatus,
          );
          await record.delete();
        } on InstanceMoveException catch (e) {
          // Without everything back in place, this folder holds the only copy
          // of what did move, so the instance stays, and so does the record:
          // [finishMove] tries again.
          if (e.restored) {
            await repository.deleteInstance(instanceId);
            await LauncherStorage.deleteInstanceFiles(instanceId);
          }
          rethrow;
        }
      case ImportMode.link:
        break;
    }

    if (icon != null) {
      var destPath = '${ownDir.path}${sep}icon.${icon.ext}';
      if (await File(destPath).exists()) {
        destPath = '${ownDir.path}${sep}luma-icon.${icon.ext}';
      }
      try {
        await File(destPath).writeAsBytes(icon.bytes);
        await repository.updateInstanceSettings(instanceId, iconPath: destPath);
      } on FileSystemException {
        // The icon is cosmetic; the import still succeeded.
      }
    }

    onStatus?.call(currentL.mcImportIdentifying, null);
    final entries = <_ContentEntry>[];
    for (final MapEntry(key: folder, value: kind) in _contentFolders.entries) {
      final dir = Directory('${instanceDir.path}$sep$folder');
      if (!await dir.exists()) continue;
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        var name = entity.uri.pathSegments.last;
        final disabled = name.endsWith('.disabled');
        if (disabled) name = name.substring(0, name.length - '.disabled'.length);
        final lower = name.toLowerCase();
        if (!(lower.endsWith('.jar') || lower.endsWith('.zip'))) continue;
        String? sha1Hex;
        try {
          sha1Hex = (await sha1.bind(entity.openRead()).first).toString();
        } catch (_) {}
        entries.add(_ContentEntry(
          fileName: name,
          kind: kind,
          enabled: !disabled,
          sha1: sha1Hex,
          hint: source.hints['$folder/$name'],
        ));
      }
    }

    if (identifyOnModrinth) await _identifyOnModrinth(entries);

    for (final e in entries) {
      final id = await repository.recordInstalledContent(
        instanceId: instanceId,
        projectId: e.hint?.projectId,
        versionId: e.hint?.versionId,
        projectName: e.hint?.projectName,
        projectIconUrl: e.hint?.iconUrl,
        fileName: e.fileName,
        sha1: e.sha1,
        kind: e.kind,
      );
      if (!e.enabled) await repository.setContentEnabled(id, false);
    }

    onStatus?.call(currentL.mcModpackDone, 1);
    return instanceId;
  }

  static Future<({Uint8List bytes, String ext})?> _readIcon(File? file) async {
    if (file == null) return null;
    try {
      return (
        bytes: await file.readAsBytes(),
        ext: file.path.split('.').last.toLowerCase(),
      );
    } on FileSystemException {
      return null;
    }
  }

  /// Copies the game folder, with what its links lead to, because that is what
  /// the game sees. Returns the files that were left out because
  /// they could not be read. A world is never copied in part: when one of its
  /// files can't be, the whole import ends.
  static Future<List<String>> _copyFiles(
    ExternalInstance source,
    Directory instanceDir,
    void Function(String status, double? fraction)? onStatus,
  ) async {
    final copies = <(File from, String relPath)>[];
    final skipped = <String>[];
    if (await source.gameDir.exists()) {
      final rootPath = source.gameDir.absolute.path;
      await for (final entity in source.gameDir.list(recursive: true)) {
        if (entity is Directory) continue;
        final rel = entity.absolute.path.substring(rootPath.length).replaceAll('\\', '/').replaceFirst(RegExp('^/+'), '');
        if (rel.isEmpty || _skippedTopLevel.contains(rel.split('/').first)) continue;
        if (entity is File) {
          copies.add((entity, rel));
        } else {
          skipped.add(rel);
        }
      }
    }
    final disabledDir = source.extraDisabledDir;
    if (disabledDir != null && await disabledDir.exists()) {
      await for (final entity in disabledDir.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last;
        final rel = name.endsWith('.disabled') ? 'mods/$name' : 'mods/$name.disabled';
        if (copies.any((c) => c.$2.toLowerCase() == rel.toLowerCase())) continue;
        copies.add((entity, rel));
      }
    }

    var done = 0;
    onStatus?.call(currentL.mcImportCopying('0', '${copies.length}'), copies.isEmpty ? null : 0);
    for (final (from, rel) in copies) {
      final dest = safeJoin(instanceDir.path, rel);
      if (dest == null) {
        skipped.add(rel);
      } else {
        try {
          await SafeCopy.copy(from, dest);
        } on FileSystemException {
          if (rel.startsWith('saves/')) {
            throw WorldReaderException(currentL.mcImportWorldFileFailed(rel));
          }
          skipped.add(rel);
        }
      }
      done++;
      if (done % 25 == 0 || done == copies.length) {
        onStatus?.call(currentL.mcImportCopying('$done', '${copies.length}'), done / copies.length);
      }
    }
    return skipped;
  }

  /// Fills in Modrinth ids for files the old launcher didn't tag, so the
  /// update checker and dependency resolver can see them. Best-effort: with
  /// no network the files are still imported, just untagged.
  static Future<void> _identifyOnModrinth(List<_ContentEntry> entries) async {
    final unknown = entries.where((e) => e.hint?.projectId == null && e.sha1 != null).toList();
    if (unknown.isEmpty) return;
    try {
      final versions = await ModrinthApiClient.instance.versionsFromSha1(unknown.map((e) => e.sha1!).toList());
      if (versions.isEmpty) return;
      final projectIds = versions.values.map((v) => v.projectId).toSet().toList();
      final projects = <String, ModrinthProject>{};
      for (var i = 0; i < projectIds.length; i += 100) {
        final batch = projectIds.sublist(i, i + 100 > projectIds.length ? projectIds.length : i + 100);
        for (final p in await ModrinthApiClient.instance.getProjects(batch)) {
          projects[p.id] = p;
        }
      }
      for (final e in unknown) {
        final version = versions[e.sha1];
        if (version == null) continue;
        final project = projects[version.projectId];
        e.hint = ExternalContentHint(
          projectId: version.projectId,
          versionId: version.id,
          projectName: project?.title,
          iconUrl: project?.iconUrl,
        );
      }
    } catch (_) {}
  }
}

class _ContentEntry {
  _ContentEntry({
    required this.fileName,
    required this.kind,
    required this.enabled,
    required this.sha1,
    required this.hint,
  });
  final String fileName;
  final String kind;
  final bool enabled;
  final String? sha1;
  ExternalContentHint? hint;
}
