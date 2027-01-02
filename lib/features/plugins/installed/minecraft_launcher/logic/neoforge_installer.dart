import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:http/http.dart' as http;

import '../../../../../l10n/current_l.dart';
import 'forge_style_install.dart';
import 'forge_style_profile_merger.dart';
import 'mc_paths.dart';
import 'piston_meta_client.dart';

class NeoForgeInstallerException implements Exception {
  NeoForgeInstallerException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// NeoForge is a Forge fork that kept the same installer-jar approach (see
/// `forge_installer.dart` for why this shells out rather than reimplementing
/// the processor pipeline), just hosted on its own Maven and versioned
/// independently of Forge's `<mcVersion>-<forgeVersion>` scheme — NeoForge
/// versions look like `21.1.63` and only indirectly imply a Minecraft
/// version (the first two components), so version listing is filtered by
/// prefix rather than looked up by exact key.
class NeoForgeInstaller {
  const NeoForgeInstaller._();

  static const _mavenBase = 'https://maven.neoforged.net/releases/net/neoforged/neoforge';

  /// All published NeoForge versions whose `<major>.<minor>` prefix matches
  /// [mcVersion]'s `<minor>.<patch>` (NeoForge drops the leading "1."), e.g.
  /// Minecraft 1.21.1 → NeoForge versions starting with "21.1.".
  static Future<List<String>> fetchVersions(String mcVersion) async {
    final res = await http
        .get(Uri.parse('https://maven.neoforged.net/api/maven/versions/releases/net/neoforged/neoforge'))
        .timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) {
      throw NeoForgeInstallerException(currentL.mcNeoForgeVersionListUnreachable);
    }
    final json = jsonDecode(res.body) as Map<String, dynamic>;
    final all = (json['versions'] as List).cast<String>();
    final prefix = _neoForgePrefix(mcVersion);
    final matching = all.where((v) => v.startsWith(prefix)).toList()..sort();
    return matching.reversed.toList();
  }

  static String _neoForgePrefix(String mcVersion) {
    final parts = mcVersion.split('.');
    if (parts.length < 2) return mcVersion;
    return parts.length >= 3 ? '${parts[1]}.${parts[2]}.' : '${parts[1]}.0.';
  }

  static Future<VersionDetail> installAndMerge({
    required String neoForgeVersion,
    required VersionDetail vanilla,
    required String javawPath,
    void Function(String status, double? fraction)? onStatus,
    @visibleForTesting InstallerRun? run,
  }) async {
    final install = ForgeStyleInstall(
      root: await McPaths.sharedRoot(),
      folder: await _folder(neoForgeVersion),
    );
    var profile = await install.installedProfile();
    if (profile == null) {
      onStatus?.call(currentL.mcNeoForgeDownloadingInstaller, null);
      final installer = await downloadInstaller(neoForgeVersion);
      onStatus?.call(currentL.mcNeoForgeRunningInstaller, null);
      profile = await install.install(
        installer,
        java: javawPath,
        run: run,
        failed: (output) => NeoForgeInstallerException(currentL.mcNeoForgeInstallerFailed(output)),
        unknownVersion: () => NeoForgeInstallerException(currentL.mcNeoForgeInstallerNoNewProfile),
        noProfile: (id) => NeoForgeInstallerException(currentL.mcNeoForgeInstallerNoProfile(id)),
      );
    }
    return mergeForgeStyleProfile(vanilla, profile);
  }

  static Future<Directory> _folder(String neoForgeVersion) =>
      McPaths.versionDir('neoforge-$neoForgeVersion');

  static Future<File> downloadInstaller(String neoForgeVersion) async {
    final url = '$_mavenBase/$neoForgeVersion/neoforge-$neoForgeVersion-installer.jar';
    final dir = await _folder(neoForgeVersion);
    final file = File('${dir.path}${Platform.pathSeparator}installer.jar');
    if (await file.exists()) return file;

    final res = await http.get(Uri.parse(url)).timeout(const Duration(minutes: 3));
    if (res.statusCode != 200) {
      throw NeoForgeInstallerException(currentL.mcNeoForgeInstallerDownloadFailed(neoForgeVersion));
    }
    await file.writeAsBytes(res.bodyBytes);
    return file;
  }
}
