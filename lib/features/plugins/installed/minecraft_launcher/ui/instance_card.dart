import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/minecraft_launcher_database.dart';
import '../logic/active_launch_registry.dart';
import '../logic/library_view.dart';
import '../minecraft_launcher_repository.dart';
import 'change_version_dialog.dart';
import 'instance_actions.dart';
import 'instance_share_dialogs.dart';
import 'launcher_kit.dart';

/// The right-click menu of an instance, on its library tile and on Home.
Future<void> showInstanceMenu(
  BuildContext context,
  MinecraftLauncherRepository repository,
  McInstance instance,
  Offset position,
) async {
  final t = L.of(context);
  final luma = context.luma;
  final running = ActiveLaunchRegistry.instance.isRunning(instance.id);
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
  final choice = await showMenu<String>(
    context: context,
    color: luma.surface,
    position: RelativeRect.fromRect(
      overlay.globalToLocal(position) & const Size(1, 1),
      Offset.zero & overlay.size,
    ),
    items: [
      PopupMenuItem(
        value: 'play',
        child: LauncherMenuRow(
          icon: running ? Icons.stop_rounded : Icons.play_arrow_rounded,
          label: running ? t.commonStop : t.mcLauncherPlay,
          color: running ? luma.danger : launcherBrand(luma).fill,
        ),
      ),
      PopupMenuItem(
        value: 'open',
        child: LauncherMenuRow(
          icon: Icons.open_in_new_rounded,
          label: t.mcLauncherViewInstance,
        ),
      ),
      PopupMenuItem(
        value: 'folder',
        child: LauncherMenuRow(
          icon: Icons.folder_open_rounded,
          label: t.mcLauncherOpenFolder,
        ),
      ),
      const PopupMenuDivider(),
      PopupMenuItem(
        value: 'pin',
        child: LauncherMenuRow(
          icon: instance.pinned
              ? Icons.push_pin_rounded
              : Icons.push_pin_outlined,
          label: instance.pinned ? t.mcLauncherUnpin : t.mcLauncherPin,
        ),
      ),
      PopupMenuItem(
        value: 'edit',
        child: LauncherMenuRow(
          icon: Icons.edit_outlined,
          label: t.mcLauncherEditInstance,
        ),
      ),
      PopupMenuItem(
        value: 'version',
        child: LauncherMenuRow(
          icon: Icons.swap_horiz_rounded,
          label: t.mcVersionChange,
        ),
      ),
      PopupMenuItem(
        value: 'duplicate',
        child: LauncherMenuRow(
          icon: Icons.copy_all_rounded,
          label: t.mcLauncherDuplicate,
        ),
      ),
      PopupMenuItem(
        value: 'share',
        child: LauncherMenuRow(
          icon: Icons.group_add_outlined,
          label: t.mcShareInstance,
        ),
      ),
      const PopupMenuDivider(),
      PopupMenuItem(
        value: 'delete',
        child: LauncherMenuRow(
          icon: Icons.delete_outline_rounded,
          label: t.mcLauncherDeleteInstance,
          color: luma.danger,
        ),
      ),
    ],
  );
  if (!context.mounted || choice == null) return;
  switch (choice) {
    case 'play':
      if (running) {
        stopInstance(instance.id);
      } else {
        unawaited(playInstance(context, repository, instance));
      }
    case 'open':
      unawaited(openInstancePage(context, instance));
    case 'folder':
      await openInstanceFolder(context, instance);
    case 'pin':
      await repository.setPinned(instance.id, !instance.pinned);
    case 'edit':
      await editInstanceDetails(context, repository, instance);
    case 'version':
      await showChangeVersionDialog(
        context,
        repository: repository,
        instance: instance,
      );
    case 'duplicate':
      await duplicateInstance(context, repository, instance);
    case 'share':
      await shareInstance(context, repository, instance);
    case 'delete':
      await confirmDeleteInstance(context, repository, instance);
  }
}

/// A library tile in the Modrinth style: the instance's icon as a big
/// square, its name and loader + version under it. Hovering shows a play
/// button on the icon; a running instance keeps a stop button there. A
/// right click opens the same actions as a menu.
class LibraryInstanceCard extends StatefulWidget {
  const LibraryInstanceCard({
    super.key,
    required this.instance,
    required this.repository,
  });

  final McInstance instance;
  final MinecraftLauncherRepository repository;

  @override
  State<LibraryInstanceCard> createState() => _LibraryInstanceCardState();
}

class _LibraryInstanceCardState extends State<LibraryInstanceCard> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final instance = widget.instance;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        onTap: () => openInstancePage(context, instance),
        onSecondaryTapUp: (details) => showInstanceMenu(
          context,
          widget.repository,
          instance,
          details.globalPosition,
        ),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: _hovering ? luma.surfaceHover : luma.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: luma.border.withValues(alpha: 0.6)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 1,
                child: LayoutBuilder(
                  builder: (context, constraints) => Stack(
                    children: [
                      McInstanceIcon(
                        instance: instance,
                        size: constraints.maxWidth,
                        radius: 14,
                      ),
                      if (instance.pinned)
                        Positioned(
                          left: 8,
                          top: 8,
                          child: Container(
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(
                              color: luma.surface.withValues(alpha: 0.9),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.push_pin_rounded,
                              size: 14,
                              color: launcherBrand(luma).fill,
                            ),
                          ),
                        ),
                      if (instance.linkedDir case final String dir)
                        Positioned(
                          right: 8,
                          top: 8,
                          child: Tooltip(
                            message: t.mcLauncherLinkedTooltip(dir),
                            child: Container(
                              padding: const EdgeInsets.all(5),
                              decoration: BoxDecoration(
                                color: luma.surface.withValues(alpha: 0.9),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.link_rounded,
                                size: 14,
                                color: luma.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      Positioned(
                        right: 8,
                        bottom: 8,
                        child: _PlayOverlay(
                          instance: instance,
                          repository: widget.repository,
                          visible: _hovering,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                instance.name,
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
                instanceSubtitle(instance),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: luma.textMuted, fontSize: 13),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlayOverlay extends StatelessWidget {
  const _PlayOverlay({
    required this.instance,
    required this.repository,
    required this.visible,
  });

  final McInstance instance;
  final MinecraftLauncherRepository repository;
  final bool visible;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final brand = launcherBrand(luma);
    return ListenableBuilder(
      listenable: ActiveLaunchRegistry.instance,
      builder: (context, _) {
        final running = ActiveLaunchRegistry.instance.isRunning(instance.id);
        final show = visible || running;
        return AnimatedOpacity(
          duration: const Duration(milliseconds: 140),
          opacity: show ? 1 : 0,
          child: IgnorePointer(
            ignoring: !show,
            child: Tooltip(
              message: running ? t.commonStop : t.mcLauncherPlay,
              child: Material(
                color: running ? luma.danger : brand.fill,
                shape: const CircleBorder(),
                elevation: 3,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: running
                      ? () => stopInstance(instance.id)
                      : () => playInstance(context, repository, instance),
                  child: SizedBox(
                    width: 42,
                    height: 42,
                    child: Icon(
                      running ? Icons.stop_rounded : Icons.play_arrow_rounded,
                      color: running ? Colors.white : brand.onFill,
                      size: 26,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
