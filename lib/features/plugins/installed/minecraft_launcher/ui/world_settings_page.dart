import 'dart:io';

import 'package:flutter/material.dart';

import '../../../../../app/smooth_scroll.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/minecraft_launcher_database.dart';
import '../logic/world_reader.dart';
import '../minecraft_launcher_repository.dart';
import 'launcher_kit.dart';
import 'world_data_packs_section.dart';

/// Opens the settings of one world inside the launcher, under its top bar.
Future<void> openWorldSettings(
  BuildContext context, {
  required McInstance instance,
  required MinecraftLauncherRepository repository,
  required McWorldInfo world,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    settings: RouteSettings(arguments: LauncherRouteInfo(title: world.name)),
    builder: (_) => WorldSettingsPage(
      instance: instance,
      repository: repository,
      world: world,
    ),
  ),
);

/// One world: what it is, and the data packs in it.
class WorldSettingsPage extends StatelessWidget {
  const WorldSettingsPage({
    super.key,
    required this.instance,
    required this.repository,
    required this.world,
  });
  final McInstance instance;
  final MinecraftLauncherRepository repository;
  final McWorldInfo world;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final icon = world.iconPath;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SmoothScroll(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(28, 12, 28, 28),
          children: [
            Row(
              children: [
                McSquareImage(
                  size: 56,
                  seed: world.folderName,
                  fallbackIcon: Icons.public_rounded,
                  file: icon == null ? null : File(icon),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        world.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: luma.textPrimary,
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          height: 1.15,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        [
                          instance.name,
                          world.gameModeLabel,
                          ?world.versionName,
                          if (world.seed != null)
                            t.mcLauncherWorldSeed('${world.seed}'),
                        ].join(' · '),
                        style: TextStyle(
                          color: luma.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 28),
            McSectionTitle(t.mcLauncherKindDatapacks),
            const SizedBox(height: 8),
            WorldDataPacksPanel(
              instance: instance,
              repository: repository,
              world: world,
            ),
          ],
        ),
      ),
    );
  }
}
