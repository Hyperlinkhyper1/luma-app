import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../data/minecraft_launcher_database.dart';
import '../logic/launcher_prefs.dart';
import '../logic/official_launcher.dart';
import '../logic/other_launchers/hand_over.dart';
import '../minecraft_launcher_repository.dart';
import 'busy_dialog.dart';

/// Sets [instance] up in the Minecraft Launcher and opens it there. The game
/// is not luma's to follow then, so no session is recorded.
Future<void> playWithOfficialLauncher(
  BuildContext context,
  MinecraftLauncherRepository repository,
  McInstance instance, {
  OfficialLauncher? launcher,
}) async {
  final t = L.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final busy = BusyDialog.show(context, t.mcOfficialSettingUp(instance.name));
  String message;
  try {
    // The Minecraft Launcher plays from luma's own folder.
    final hand = LauncherHandOver(repository);
    instance = await hand.bringBack(
      instance,
      onStatus: (text, _) => busy.status.value = text,
    );
    final launches = await repository.watchLaunchHistory(instance.id).first;
    final opened = await (launcher ?? OfficialLauncher()).handOff(
      instance,
      launches: launches.length,
      totals: await repository.launcherTotals(),
      onStatus: (text, _) => busy.status.value = text,
    );
    await repository.markLaunched(instance.id);
    message = opened
        ? t.mcOfficialOpened(instance.name)
        : t.mcOfficialOpenFailed(instance.name);
  } catch (e) {
    message = '$e';
  } finally {
    busy.close();
  }
  messenger.showSnackBar(
    SnackBar(content: Text(message), duration: const Duration(seconds: 8)),
  );
}

/// Explains that Mojang has not approved luma yet, and offers to play through
/// the Minecraft Launcher until then. True when the user switched to it, false
/// when they declined or don't have it, null when they closed the question.
Future<bool?> offerOfficialLauncher(
  BuildContext context,
  String message, {
  OfficialLauncher? launcher,
  String? decline,
}) async {
  if (!await (launcher ?? OfficialLauncher()).isAvailable) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
    return false;
  }
  if (!context.mounted) return null;
  final t = L.of(context);
  final use = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(t.mcOfficialOfferTitle),
      content: SizedBox(
        width: lumaDialogWidth(dialogContext, 420),
        child: Text('$message\n\n${t.mcOfficialOfferBody}'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text(decline ?? t.commonCancel),
        ),
        LumaPrimaryButton(
          label: t.mcOfficialUse,
          onTap: () => Navigator.pop(dialogContext, true),
        ),
      ],
    ),
  );
  if (use != true) return use;
  final prefs = LauncherPrefsStore.instance;
  if (!prefs.loaded) await prefs.load();
  // It holds at once; the file follows.
  prefs
      .save(prefs.value.copyWith(playWith: PlayWith.officialLauncher))
      .ignore();
  return true;
}
