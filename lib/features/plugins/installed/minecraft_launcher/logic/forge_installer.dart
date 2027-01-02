import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:http/http.dart' as http;

import '../../../../../l10n/current_l.dart';
import '../../../../../security/guarded_download.dart';
import 'forge_style_install.dart';
import 'forge_style_profile_merger.dart';
import 'mc_paths.dart';
import 'piston_meta_client.dart';

class ForgeInstallerException implements Exception {
  ForgeInstallerException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Unlike Fabric/Quilt, Forge has no manifest API that hands back a ready
/// launch profile: you download its installer jar and run it, and it does
/// its own thing (in modern versions: writes a version JSON + libraries,
/// possibly with a small number of "processor" steps like re-obfuscating or
/// binary-patching the client jar for older versions). This shells out to
/// the installer's official headless client-install mode rather than
/// reimplementing its processor pipeline — simpler and far less fragile than
/// hand-rolling install_profile.json processor execution, at the cost of
/// requiring a working `java` on the resolved runtime.
class ForgeInstaller {
  const ForgeInstaller._();

  static const _mavenBase = 'https://maven.minecraftforge.net/net/minecraftforge/forge';

  /// Recommended/latest Forge build per Minecraft version, from Forge's own
  /// promotions feed (`<mcVersion>-recommended` / `<mcVersion>-latest` keys).
  static Future<Map<String, String>> fetchPromotions() async {
    final res = await http
        .get(Uri.parse('https://files.minecraftforge.net/net/minecraftforge/forge/promotions_slim.json'))
        .timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) {
      throw ForgeInstallerException(currentL.mcForgeVersionListUnreachable);
    }
    final json = jsonDecode(res.body) as Map<String, dynamic>;
    return (json['promos'] as Map<String, dynamic>).map((k, v) => MapEntry(k, v as String));
  }

  /// Installs [mcVersion]/[forgeVersion] unless that was done before (see
  /// [ForgeStyleInstall]): downloads its installer and runs it in
  /// client-install mode against luma's own `minecraft/` root, which mirrors
  /// the vanilla launcher's directory layout closely enough for the installer
  /// to find the vanilla client jar and write its own
  /// `versions/<id>/<id>.json` + libraries into the same tree. That profile
  /// is then merged onto [vanilla].
  static Future<VersionDetail> installAndMerge({
    required String mcVersion,
    required String forgeVersion,
    required VersionDetail vanilla,
    required String javawPath,
    void Function(String status, double? fraction)? onStatus,
    @visibleForTesting InstallerRun? run,
  }) async {
    final install = ForgeStyleInstall(
      root: await McPaths.sharedRoot(),
      folder: await _folder(mcVersion, forgeVersion),
    );
    var profile = await install.installedProfile();
    if (profile == null) {
      onStatus?.call(currentL.mcForgeDownloadingInstaller, null);
      final installer = await downloadInstaller(mcVersion, forgeVersion);
      onStatus?.call(currentL.mcForgeRunningInstaller, null);
      profile = await install.install(
        installer,
        java: javawPath,
        run: run,
        failed: (output) => ForgeInstallerException(currentL.mcForgeInstallerFailed(output)),
        unknownVersion: () => ForgeInstallerException(currentL.mcForgeInstallerNoNewProfile),
        noProfile: (id) => ForgeInstallerException(currentL.mcForgeInstallerNoProfile(id)),
      );
    }
    return mergeForgeStyleProfile(vanilla, profile);
  }

  static Future<Directory> _folder(String mcVersion, String forgeVersion) {
    final coord = '$mcVersion-$forgeVersion';
    if (!_coordinate.hasMatch(coord)) {
      throw ForgeInstallerException(currentL.mcForgeInstallerDownloadFailed(forgeVersion));
    }
    return McPaths.versionDir('forge-$coord');
  }

  static Future<File> downloadInstaller(String mcVersion, String forgeVersion) async {
    final dir = await _folder(mcVersion, forgeVersion);
    final coord = '$mcVersion-$forgeVersion';
    final url = '$_mavenBase/$coord/forge-$coord-installer.jar';
    final file = File('${dir.path}${Platform.pathSeparator}installer.jar');
    if (await file.exists()) return file;

    final Uint8List bytes;
    try {
      bytes = await guardedDownload(Uri.parse(url), maxBytes: _maxInstallerBytes)
          .timeout(const Duration(minutes: 3));
    } catch (_) {
      throw ForgeInstallerException(currentL.mcForgeInstallerDownloadFailed(forgeVersion));
    }
    final part = File('${file.path}.part');
    await part.writeAsBytes(bytes, flush: true);
    await part.rename(file.path);
    return file;
  }

  /// The version pair ends up in a URL and a folder name, and it comes from
  /// a feed on the network, so it may only look like a version.
  static final _coordinate = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._+-]*$');

  static const _maxInstallerBytes = 128 * 1024 * 1024;
}
