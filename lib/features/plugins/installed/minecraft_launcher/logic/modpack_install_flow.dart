import 'dart:io';

import 'package:flutter/material.dart';

import '../../../../../l10n/app_localizations.dart';
import '../../../../../l10n/current_l.dart';
import '../minecraft_launcher_repository.dart';
import '../ui/launcher_kit.dart';
import 'download_manager.dart';
import 'mod_install_flow.dart';
import 'modpack_importer.dart';
import 'modrinth_api_client.dart';

/// Installs a Modrinth modpack the way the Modrinth app does: as a brand
/// new instance. The pack's `.mrpack` is downloaded to a temporary file and
/// handed to [ModpackImporter], the same path a file picked from disk
/// takes.
class ModpackInstallFlow {
  const ModpackInstallFlow._();

  /// Installs [version], or the best version of [projectId] when no version
  /// is given. Returns the new instance's id, or null if it failed (the
  /// reason is shown as a snack bar).
  static Future<String?> install({
    required BuildContext context,
    required MinecraftLauncherRepository repository,
    required String projectId,
    ModrinthVersion? version,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final t = L.of(context);
    ModrinthVersion? chosen = version;
    if (chosen == null) {
      try {
        chosen = ModInstallFlow.bestVersion(
          await ModrinthApiClient.instance.getProjectVersions(projectId),
        );
      } catch (e) {
        messenger.showSnackBar(SnackBar(content: Text('$e')));
        return null;
      }
    }
    if (chosen == null || chosen.files.isEmpty) {
      messenger.showSnackBar(
        SnackBar(content: Text(t.mcLauncherModpackNoFile)),
      );
      return null;
    }
    if (!context.mounted) return null;
    final file = chosen.primaryFile;
    return runModpackImport(context, (onStatus) async {
      final temp = await Directory.systemTemp.createTemp('luma-mrpack');
      try {
        final pack = File('${temp.path}${Platform.pathSeparator}pack.mrpack');
        onStatus(currentL.mcLauncherDownloadingModpack, 0);
        await DownloadManager.instance.downloadAll(
          [
            DownloadItem(
              url: file.url,
              destPath: pack.path,
              sha1: file.sha1.isEmpty ? null : file.sha1,
              size: file.size == 0 ? null : file.size,
              label: file.filename,
            ),
          ],
          onProgress: (p) =>
              onStatus(currentL.mcLauncherDownloadingModpack, p.fraction),
        );
        return await ModpackImporter.importMrpack(
          repository: repository,
          mrpackFile: pack,
          onStatus: onStatus,
        );
      } finally {
        await temp.delete(recursive: true).catchError((_) => temp);
      }
    });
  }
}
