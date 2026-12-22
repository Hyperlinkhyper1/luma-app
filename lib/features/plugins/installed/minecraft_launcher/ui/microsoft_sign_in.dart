import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../data/minecraft_launcher_database.dart';
import '../logic/microsoft_auth_client.dart';
import '../logic/minecraft_session.dart';
import '../logic/official_launcher.dart';
import '../minecraft_launcher_repository.dart';
import 'official_launcher_hand_off.dart';

/// Signs in with a code in the browser and saves the account. Returns it, or
/// null when the user cancelled or it failed, which is shown to them here.
Future<McAccount?> signInToMicrosoft(
  BuildContext context,
  MinecraftLauncherRepository repository,
) async {
  final t = L.of(context);
  final client = MicrosoftAuthClient();
  if (!client.isConfigured) {
    if (!context.mounted) return null;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t.minecraftLauncherMicrosoftUnavailable),
        content: Text(t.minecraftLauncherMicrosoftUnavailableBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(t.commonOk),
          ),
        ],
      ),
    );
    return null;
  }

  try {
    final device = await client.requestDeviceCode();
    if (!context.mounted) return null;

    final navigator = Navigator.of(context, rootNavigator: true);
    var cancelled = false;
    var dialogOpen = true;
    unawaited(
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => _DeviceCodeDialog(
          device: device,
          onCancel: () {
            cancelled = true;
            dialogOpen = false;
            Navigator.pop(dialogContext);
          },
        ),
      ).whenComplete(() => dialogOpen = false),
    );
    unawaited(
      launchUrl(
        Uri.parse(device.verificationUri),
        mode: LaunchMode.externalApplication,
      ),
    );

    MicrosoftAuthResult result;
    try {
      result = await client.pollAndSignIn(device);
    } finally {
      // Only close the dialog if it's still up — the user's own Cancel
      // already popped it, and popping again here would remove whatever
      // route sits underneath.
      if (dialogOpen && navigator.canPop()) navigator.pop();
    }
    if (cancelled) return null;

    final id = await repository.addOrUpdateMicrosoftAccount(
      username: result.username,
      uuid: result.uuid,
      accessToken: result.mcAccessToken,
      refreshToken: result.msaRefreshToken,
      accessTokenExpiresAt: result.mcAccessTokenExpiresAt,
      avatarUrl: 'https://mc-heads.net/avatar/${result.uuid}/64',
    );
    final accounts = await repository.watchAccounts().first;
    return accounts.where((account) => account.id == id).firstOrNull;
  } catch (e) {
    if (!context.mounted) return null;
    if (e case MicrosoftAuthException(appNotApproved: true, :final message)) {
      await offerOfficialLauncher(context, message);
      return null;
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    return null;
  }
}

enum _EndedChoice { signIn, playAnyway }

/// The account to start the game with. Renews a Microsoft session that is
/// running out. When Microsoft no longer accepts the saved sign-in, the game
/// would start with a dead session that every server, Realms and mods such as
/// Essential refuse, so the user is asked first. Null means they don't want
/// to play now, or chose to play with the Minecraft Launcher instead.
Future<McAccount?> accountToPlayWith(
  BuildContext context, {
  required MinecraftLauncherRepository repository,
  required McAccount account,
  MicrosoftAuthClient? client,
  OfficialLauncher? official,
}) async {
  if (!MinecraftSession.needsRenewal(account)) return account;
  final t = L.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final auth = client ?? MicrosoftAuthClient();
  final navigator = Navigator.of(context, rootNavigator: true);
  final renewing = DialogRoute<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => AlertDialog(
      content: Row(
        children: [
          const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 14),
          Expanded(child: Text(t.mcLauncherRenewingSession)),
        ],
      ),
    ),
  );
  unawaited(navigator.push(renewing));
  Object? failure;
  try {
    return await MinecraftSession.ensureFresh(
      repository,
      account,
      client: auth,
    );
  } catch (e) {
    failure = e;
  } finally {
    if (renewing.isActive) navigator.removeRoute(renewing);
  }

  if (!auth.isConfigured || !MinecraftSession.hasEnded(account, failure)) {
    if (failure case MicrosoftAuthException(
      appNotApproved: true,
      :final message,
    ) when context.mounted) {
      final switched = await offerOfficialLauncher(
        context,
        message,
        launcher: official,
        decline: t.mcSessionEndedPlayAnyway,
      );
      return switched == false ? account : null;
    }
    messenger.showSnackBar(SnackBar(content: Text(t.mcLauncherRenewFailed)));
    return account;
  }
  if (!context.mounted) return null;
  final choice = await showDialog<_EndedChoice>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(t.mcSessionEndedTitle),
      content: SizedBox(
        width: lumaDialogWidth(dialogContext, 420),
        child: Text(t.mcSessionEndedBody(account.username)),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: Text(t.commonCancel),
        ),
        TextButton(
          onPressed: () =>
              Navigator.pop(dialogContext, _EndedChoice.playAnyway),
          child: Text(t.mcSessionEndedPlayAnyway),
        ),
        LumaPrimaryButton(
          label: t.minecraftLauncherSignInMicrosoft,
          icon: Icons.window_rounded,
          onTap: () => Navigator.pop(dialogContext, _EndedChoice.signIn),
        ),
      ],
    ),
  );
  if (choice == _EndedChoice.playAnyway) return account;
  if (choice == null || !context.mounted) return null;
  final signedIn = await signInToMicrosoft(context, repository);
  if (signedIn != null && !signedIn.isActive) {
    await repository.setActiveAccount(signedIn.id);
  }
  return signedIn;
}

/// The "go to this URL and enter this code" dialog shown for the duration of
/// the device-code poll. Closed externally by the caller once the sign-in
/// future settles (see [signInToMicrosoft]); [onCancel] is only the user's
/// own cancel button.
class _DeviceCodeDialog extends StatelessWidget {
  const _DeviceCodeDialog({required this.device, required this.onCancel});
  final DeviceCodeInfo device;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return AlertDialog(
      title: Text(t.minecraftLauncherSignInMicrosoft),
      content: SizedBox(
        width: lumaDialogWidth(context, 380),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t.minecraftLauncherDeviceCodeInstructions),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: SelectableText(
                    device.userCode,
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 2,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: t.minecraftLauncherCopyCode,
                  onPressed: () async {
                    await Clipboard.setData(
                      ClipboardData(text: device.userCode),
                    );
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(t.minecraftLauncherCodeCopied)),
                    );
                  },
                  icon: const Icon(Icons.copy_rounded),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(t.minecraftLauncherWaitingForBrowser)),
              ],
            ),
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: () => launchUrl(
                Uri.parse(device.verificationUri),
                mode: LaunchMode.externalApplication,
              ),
              icon: const Icon(Icons.open_in_browser_rounded),
              label: Text(t.minecraftLauncherOpenMicrosoftSignIn),
            ),
          ],
        ),
      ),
      actions: [TextButton(onPressed: onCancel, child: Text(t.commonCancel))],
    );
  }
}
