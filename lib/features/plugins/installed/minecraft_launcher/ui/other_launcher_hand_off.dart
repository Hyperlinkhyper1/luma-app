import 'package:flutter/material.dart';

import '../../../../../l10n/app_localizations.dart';
import '../data/minecraft_launcher_database.dart';
import '../logic/external_instance_import.dart';
import '../logic/instance_mover.dart';
import '../logic/launcher_prefs.dart';
import '../logic/other_launchers/hand_over.dart';
import '../logic/other_launchers/installed_launchers.dart';
import '../logic/other_launchers/other_launcher.dart';
import '../logic/quick_play.dart';
import '../minecraft_launcher_repository.dart';
import 'busy_dialog.dart';

/// Hands [instance] to another launcher and has it start the game. That
/// launcher follows the game from there, so no session is recorded.
Future<void> playWithOtherLauncher(
  BuildContext context,
  MinecraftLauncherRepository repository,
  McInstance instance,
  ExternalLauncher kind, {
  QuickPlayTarget? quickPlay,
  OtherLauncher? launcher,
}) async {
  final t = L.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final busy = BusyDialog.show(
    context,
    t.mcOtherSettingUp(instance.name, kind.displayName),
  );
  String? message;
  try {
    final found = launcher ?? await InstalledLaunchers.find(kind);
    if (found == null) {
      throw OtherLauncherException(t.mcOtherMissing(kind.displayName));
    }
    final waiting = t.mcOtherWaiting(kind.displayName);
    final launches = await repository.watchLaunchHistory(instance.id).first;
    await LauncherHandOver(repository).play(
      instance,
      found,
      quickPlay: quickPlay,
      launches: launches.length,
      totals: await repository.launcherTotals(),
      onStatus: (text, _) {
        busy.status.value = text;
        busy.canCancel.value = text == waiting;
      },
      isCancelled: () => busy.cancelled,
    );
    await repository.markLaunched(instance.id);
    message = found.startsAs == LauncherStart.byHand
        ? t.mcOtherOpened(instance.name, kind.displayName)
        : t.mcOtherStarted(instance.name, kind.displayName);
  } on HandOverCancelled {
    message = null;
  } catch (e) {
    message = _reason(instance, e);
  } finally {
    busy.close();
  }
  if (message == null) return;
  messenger.showSnackBar(
    SnackBar(content: Text(message), duration: const Duration(seconds: 8)),
  );
}

/// A failed move is worded to follow the instance's name.
String _reason(McInstance instance, Object error) =>
    error is InstanceMoveException ? '${instance.name}: $error' : '$error';

/// Moves the files of [instances] back from the launchers they are with.
/// False when one of them had to stay, after saying why.
Future<bool> bringInstancesBack(
  BuildContext context,
  MinecraftLauncherRepository repository,
  List<McInstance> instances,
) async {
  if (instances.isEmpty) return true;
  final t = L.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final busy = BusyDialog.show(context, t.mcMovingBack(instances.first.name));
  final stayed = <String>[];
  String? reason;
  try {
    for (final instance in instances) {
      try {
        await LauncherHandOver(repository).bringBack(
          instance,
          onStatus: (text, _) =>
              busy.status.value = '${instance.name}: $text',
        );
      } catch (e) {
        stayed.add(instance.name);
        reason ??= _reason(instance, e);
      }
    }
  } finally {
    busy.close();
  }
  if (stayed.isEmpty) return true;
  messenger.showSnackBar(
    SnackBar(
      content: Text(t.mcMovingBackFailed(stayed.join(', '), reason!)),
      duration: const Duration(seconds: 10),
    ),
  );
  return false;
}

/// Chooses who starts the game from now on, and brings back the instances
/// that are still with another launcher.
Future<void> choosePlayWith(
  BuildContext context,
  MinecraftLauncherRepository repository,
  PlayWith choice,
) async {
  final prefs = LauncherPrefsStore.instance;
  if (prefs.value.playWith == choice) return;
  // It holds at once; the file follows.
  prefs.save(prefs.value.copyWith(playWith: choice)).ignore();
  final away = await LauncherHandOver(repository).away(except: choice.other);
  if (context.mounted) await bringInstancesBack(context, repository, away);
}
