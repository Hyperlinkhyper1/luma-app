import 'dart:convert';
import 'dart:io';

import '../external_instance_import.dart';
import 'at_launcher.dart';
import 'curseforge_launcher.dart';
import 'mmc_launcher.dart';
import 'modrinth_launcher.dart';
import 'other_launcher.dart';

/// Finds the launchers on this PC that luma can hand an instance to. Only on
/// Windows: elsewhere luma has not been tried with them.
class InstalledLaunchers {
  const InstalledLaunchers._();

  static final _s = Platform.pathSeparator;

  static String _at(String base, String relative) =>
      '$base$_s${relative.replaceAll('/', _s)}';

  /// The ones that are installed and have been opened at least once.
  static Future<List<OtherLauncher>> all([
    Map<String, String>? environment,
  ]) async {
    if (!Platform.isWindows) return const [];
    return [
      for (final kind in ExternalLauncher.values)
        ?await find(kind, environment: environment),
    ];
  }

  static Future<OtherLauncher?> find(
    ExternalLauncher kind, {
    Map<String, String>? environment,
  }) async {
    if (!Platform.isWindows) return null;
    final env = environment ?? Platform.environment;
    for (final root in await _roots(kind, env)) {
      if (!await _isUsed(kind, root)) continue;
      if (await _exe(kind, root, env) case final exe?) {
        return launcherFor(kind, root, exe);
      }
    }
    return null;
  }

  static OtherLauncher launcherFor(
    ExternalLauncher kind,
    Directory root,
    File? exe,
  ) => switch (kind) {
    ExternalLauncher.prism ||
    ExternalLauncher.multiMc => MmcLauncher(kind: kind, root: root, exe: exe),
    ExternalLauncher.atLauncher => AtLauncher(root: root, exe: exe),
    ExternalLauncher.modrinth => ModrinthLauncher(root: root, exe: exe),
    ExternalLauncher.curseForge => CurseForgeLauncher(root: root, exe: exe),
  };

  static Future<List<Directory>> _roots(
    ExternalLauncher kind,
    Map<String, String> env,
  ) async {
    if (kind == ExternalLauncher.curseForge) {
      return [?await _curseForgeRoot(env)];
    }
    return [
      for (final (launcher, root) in ExternalInstanceScanner.knownRoots(env))
        if (launcher == kind) root,
    ];
  }

  /// The folder set in CurseForge's settings, or its usual one.
  static Future<Directory?> _curseForgeRoot(Map<String, String> env) async {
    if (env['APPDATA'] case final String appData) {
      try {
        final storage = jsonDecode(
          await File(_at(appData, 'CurseForge/storage.json')).readAsString(),
        );
        final settings = storage is Map ? storage['minecraft-settings'] : null;
        final json = settings is String ? jsonDecode(settings) : settings;
        if (json is Map && json['minecraftRoot'] is String) {
          return Directory(json['minecraftRoot'] as String);
        }
      } on FileSystemException {
        // Not there: the usual folder.
      } on FormatException {
        // Unreadable: the usual folder.
      }
    }
    final home = env['USERPROFILE'];
    return home == null ? null : Directory(_at(home, 'curseforge/minecraft'));
  }

  static Future<bool> _isUsed(ExternalLauncher kind, Directory root) {
    final file = switch (kind) {
      ExternalLauncher.prism => 'prismlauncher.cfg',
      ExternalLauncher.multiMc => 'multimc.cfg',
      ExternalLauncher.atLauncher => 'configs/ATLauncher.json',
      ExternalLauncher.modrinth => 'app.db',
      ExternalLauncher.curseForge => null,
    };
    return file == null
        ? Directory(_at(root.path, 'Instances')).exists()
        : File(_at(root.path, file)).exists();
  }

  static Future<File?> _exe(
    ExternalLauncher kind,
    Directory root,
    Map<String, String> env,
  ) async {
    final local = env['LOCALAPPDATA'];
    final programs = env['ProgramFiles'];
    final candidates = switch (kind) {
      ExternalLauncher.prism => [
        if (local != null)
          _at(local, 'Programs/PrismLauncher/prismlauncher.exe'),
        if (programs != null)
          _at(programs, 'PrismLauncher/prismlauncher.exe'),
        _at(root.path, 'prismlauncher.exe'),
      ],
      ExternalLauncher.multiMc => [_at(root.path, 'MultiMC.exe')],
      ExternalLauncher.atLauncher => [_at(root.path, 'ATLauncher.exe')],
      ExternalLauncher.modrinth => [
        if (local != null) _at(local, 'Modrinth App/Modrinth App.exe'),
        if (programs != null) _at(programs, 'Modrinth App/Modrinth App.exe'),
      ],
      ExternalLauncher.curseForge => [
        if (local != null)
          _at(local, 'Programs/CurseForge Windows/CurseForge.exe'),
      ],
    };
    for (final path in candidates) {
      if (await File(path).exists()) return File(path);
    }
    return null;
  }
}
