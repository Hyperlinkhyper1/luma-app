import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../logic/bedrock_edition.dart';
import '../logic/launcher_window.dart';
import 'launcher_kit.dart';
import 'pixel_kit.dart';

String bedrockName(L t, BedrockChannel channel) => switch (channel) {
  BedrockChannel.release => t.mcBedrockName,
  BedrockChannel.preview => t.mcBedrockPreviewName,
};

/// What its Play button says. The game has no Stop: it saves worlds itself
/// when it is closed from its own window.
String bedrockPlayLabel(L t, BedrockState state) => switch (state) {
  BedrockState.closed => t.mcLauncherPlay,
  BedrockState.starting => t.minecraftLauncherStarting,
  BedrockState.running => t.homeMinecraftRunning,
};

/// Opens Bedrock Edition, and does with luma's window what the launcher's
/// settings say. The game signs in by itself, so no account is needed here.
Future<void> playBedrock(BuildContext context, BedrockInstall install) async {
  final bedrock = BedrockEdition.instance;
  if (bedrock.stateOf(install.channel) != BedrockState.closed) return;
  final messenger = ScaffoldMessenger.of(context);
  final failed = L
      .of(context)
      .mcBedrockStartFailed(bedrockName(L.of(context), install.channel));
  if (!await bedrock.launch(install)) {
    messenger.showSnackBar(SnackBar(content: Text(failed)));
    return;
  }
  final closed = bedrock.closed(install.channel);
  await LauncherWindow.gameStarted().catchError((_) {});
  await closed;
  await LauncherWindow.gameClosed().catchError((_) {});
}

/// Builds with the Bedrock Editions on this PC, and looks again whenever luma
/// comes back to the front: one may have been installed in the meantime. Null
/// until that is known.
class BedrockBuilder extends StatefulWidget {
  const BedrockBuilder({super.key, required this.builder});

  final Widget Function(BuildContext context, List<BedrockInstall>? installed)
  builder;

  @override
  State<BedrockBuilder> createState() => _BedrockBuilderState();
}

class _BedrockBuilderState extends State<BedrockBuilder> {
  final _bedrock = BedrockEdition.instance;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refresh);
    _refresh();
  }

  void _refresh() => unawaited(_bedrock.refresh());

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _bedrock,
    builder: (context, _) => widget.builder(context, _bedrock.installed),
  );
}

/// Bedrock Edition on the Versions tab: a row with Play for each one that is
/// installed, or the way to the Microsoft Store when there is none.
class BedrockSection extends StatelessWidget {
  const BedrockSection({super.key});

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return BedrockBuilder(
      builder: (context, installed) {
        if (installed == null) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            McSectionTitle(t.mcBedrockTitle),
            const SizedBox(height: 12),
            if (installed.isEmpty)
              _BedrockRow(
                name: t.mcBedrockName,
                detail: t.mcBedrockNotInstalled,
                button: McBrandButton(
                  label: t.mcBedrockGet,
                  icon: Icons.shopping_bag_outlined,
                  onTap: () => _openStore(context),
                ),
              ),
            for (final (i, install) in installed.indexed) ...[
              if (i > 0) const SizedBox(height: 10),
              _BedrockRow(
                name: bedrockName(t, install.channel),
                detail: t.mcBedrockDetail(install.version),
                install: install,
                button: _playButton(context, install),
              ),
            ],
            const SizedBox(height: 24),
          ],
        );
      },
    );
  }

  static Widget _playButton(BuildContext context, BedrockInstall install) {
    final state = BedrockEdition.instance.stateOf(install.channel);
    final label = bedrockPlayLabel(L.of(context), state);
    if (state == BedrockState.closed) {
      return McBrandButton(
        key: ValueKey('minecraft-${install.channel.id}-play'),
        label: label,
        icon: Icons.play_arrow_rounded,
        onTap: () => playBedrock(context, install),
      );
    }
    return Text(
      label,
      style: TextStyle(
        color: launcherBrand(context.luma).fill,
        fontSize: 14,
        fontWeight: FontWeight.w700,
      ),
    );
  }

  static Future<void> _openStore(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final failed = L.of(context).mcBedrockStoreFailed;
    var opened = false;
    try {
      opened = await launchUrl(BedrockEdition.storePage);
    } catch (_) {
      // A Windows without the Microsoft Store.
    }
    if (!opened) messenger.showSnackBar(SnackBar(content: Text(failed)));
  }
}

class _BedrockRow extends StatelessWidget {
  const _BedrockRow({
    required this.name,
    required this.detail,
    required this.button,
    this.install,
  });

  final String name;
  final String detail;
  final Widget button;
  final BedrockInstall? install;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return McPanel(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          BedrockIcon(install: install, size: 48),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: luma.textMuted, fontSize: 13),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          button,
        ],
      ),
    );
  }
}

/// The logo out of the game's own folder, or luma's block without one.
class BedrockIcon extends StatelessWidget {
  const BedrockIcon({
    super.key,
    required this.install,
    required this.size,
    this.radius,
  });

  final BedrockInstall? install;
  final double size;
  final double? radius;

  @override
  Widget build(BuildContext context) => McSquareImage(
    size: size,
    radius: radius,
    file: install?.logo,
    seed: (install?.channel ?? BedrockChannel.release).id,
  );
}
