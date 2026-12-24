import 'dart:io';

import 'package:flutter/material.dart';

import '../../../../../l10n/app_localizations.dart';
import '../../../../../sync/sync_scope.dart';
import '../logic/mc_cloud_backup.dart';
import '../logic/mc_paths.dart';
import '../logic/world_level.dart';
import '../logic/world_reader.dart';
import 'busy_dialog.dart';

enum WorldAction { open, backup, cloud, duplicate, delete }

extension WorldActionLook on WorldAction {
  String label(L t) => switch (this) {
    WorldAction.open => t.mcLauncherOpenFolder,
    WorldAction.backup => t.mcLauncherBackupToZip,
    WorldAction.cloud => t.mcLauncherBackupToCloud,
    WorldAction.duplicate => t.mcLauncherDuplicate,
    WorldAction.delete => t.commonDelete,
  };

  IconData get icon => switch (this) {
    WorldAction.open => Icons.folder_open_rounded,
    WorldAction.backup => Icons.archive_outlined,
    WorldAction.cloud => Icons.cloud_upload_outlined,
    WorldAction.duplicate => Icons.copy_rounded,
    WorldAction.delete => Icons.delete_outline_rounded,
  };
}

/// Does [action] with a world and tells the player how it went. True when it
/// was done, false when it was called off or failed.
Future<bool> runWorldAction(
  BuildContext context,
  String instanceId,
  McWorldInfo world,
  WorldAction action,
) async {
  final t = L.of(context);
  final messenger = ScaffoldMessenger.of(context);
  void say(String text) =>
      messenger.showSnackBar(SnackBar(content: Text(text)));
  BusyDialog? busy;
  try {
    if (action == WorldAction.open) {
      final saves = await McPaths.instanceSubDir(instanceId, 'saves');
      await Process.run('explorer', [
        '${saves.path}${Platform.pathSeparator}${world.folderName}',
      ]);
      return true;
    }
    final file = await WorldLevelFile.of(instanceId, world.folderName);
    if (await file.inUse()) {
      say(t.mcWorldInUse);
      return false;
    }
    if (!context.mounted) return false;
    if (action == WorldAction.delete && !await _confirmDelete(context, world)) {
      return false;
    }
    if (!context.mounted) return false;
    final sync = action == WorldAction.cloud ? SyncScope.of(context) : null;
    busy = BusyDialog.show(context, action.label(t));
    switch (action) {
      case WorldAction.open:
        break;
      case WorldAction.backup:
        final zip = await WorldReader.backupWorld(instanceId, world.folderName);
        say(t.mcLauncherBackedUpTo(zip.path));
      case WorldAction.cloud:
        final zip = await WorldReader.backupWorld(instanceId, world.folderName);
        try {
          await McCloudBackup(sync!).uploadFile(
            instanceId: instanceId,
            kind: 'world',
            label: world.name,
            file: zip,
          );
        } finally {
          await zip.delete();
        }
        say(t.mcLauncherBackedUpToCloud(world.name));
      case WorldAction.duplicate:
        await WorldReader.duplicateWorld(instanceId, world.folderName);
      case WorldAction.delete:
        await WorldReader.deleteWorld(instanceId, world.folderName);
    }
    return true;
  } catch (e) {
    say('$e');
    return false;
  } finally {
    busy?.close();
  }
}

Future<bool> _confirmDelete(BuildContext context, McWorldInfo world) async {
  final t = L.of(context);
  return await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(t.mcLauncherDeleteWorldTitle(world.name)),
          content: Text(t.mcLauncherDeleteWorldBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(t.commonCancel),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(t.commonDelete),
            ),
          ],
        ),
      ) ??
      false;
}
