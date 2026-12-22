import 'dart:io';

import 'package:flutter/material.dart';

import '../../../../../app/smooth_scroll.dart';
import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/minecraft_launcher_database.dart';
import '../logic/active_launch_registry.dart';
import '../logic/library_view.dart';
import '../minecraft_launcher_repository.dart';
import '../minecraft_launcher_scope.dart';
import 'content_section.dart';
import 'instance_actions.dart';
import 'instance_overview_section.dart';
import 'instance_settings_section.dart';
import 'instance_share_dialogs.dart';
import 'launcher_kit.dart';
import 'log_section.dart';
import 'screenshots_tab.dart';
import 'worlds_tab.dart';

enum InstanceTab {
  overview,
  logs,
  screenshots,
  mods,
  shaders,
  textures,
  worlds,
  datapacks,
  settings,
}

/// One instance: a clean header with name, loader/version, quick folder and
/// share actions and the primary Launch button, an underline tab bar
/// (Overview, Logs, Screenshots, Mods, Shaders, Textures, Worlds, Data packs,
/// Settings), and the selected section below.
class InstanceDetailPage extends StatefulWidget {
  const InstanceDetailPage({
    super.key,
    required this.instanceId,
    this.initialTab = InstanceTab.overview,
  });

  final String instanceId;
  final InstanceTab initialTab;

  @override
  State<InstanceDetailPage> createState() => _InstanceDetailPageState();
}

class _InstanceDetailPageState extends State<InstanceDetailPage> {
  late InstanceTab _tab = widget.initialTab;
  late final Stream<McInstance?> _instance = MinecraftLauncherScope.of(
    context,
  ).watchInstance(widget.instanceId);

  @override
  Widget build(BuildContext context) {
    final repository = MinecraftLauncherScope.of(context);
    final luma = context.luma;
    final t = L.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: luma.background,
      body: StreamData<McInstance?>(
        stream: _instance,
        builder: (context, instance) {
          if (instance == null) {
            return Center(child: Text(t.mcLauncherInstanceNotFound));
          }
          final linkedDir = instance.linkedDir;
          final missing =
              linkedDir != null && !Directory(linkedDir).existsSync();
          final tint = instanceTint(instance.id);
          return Stack(
            children: [
              if (isDark)
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: 220,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: const Alignment(0.65, -0.9),
                          radius: 1.25,
                          colors: [
                            tint.withValues(alpha: 0.14),
                            luma.accent.withValues(alpha: 0.05),
                            luma.background.withValues(alpha: 0),
                          ],
                          stops: const [0, 0.45, 1],
                        ),
                      ),
                    ),
                  ),
                ),
              SmoothScroll(
                child: CustomScrollView(
                  slivers: [
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(28, 12, 28, 0),
                        child: _InstanceHeader(
                          instance: instance,
                          repository: repository,
                          onSettings: () =>
                              setState(() => _tab = InstanceTab.settings),
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(28, 18, 28, 28),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _TabStrip(
                              tabs: [
                                t.mcLauncherTabOverview,
                                t.mcLauncherTabLogs,
                                t.mcLauncherTabScreenshots,
                                t.mcLauncherKindMods,
                                t.mcLauncherTabShaders,
                                t.mcLauncherTabTextures,
                                t.mcLauncherTabWorlds,
                                t.mcLauncherKindDatapacks,
                                t.commonSettings,
                              ],
                              selected: _tab.index,
                              onSelect: (i) =>
                                  setState(() => _tab = InstanceTab.values[i]),
                            ),
                            const SizedBox(height: 20),
                            switch (_tab) {
                              InstanceTab.overview ||
                              InstanceTab.mods ||
                              InstanceTab.shaders ||
                              InstanceTab.textures ||
                              InstanceTab.worlds ||
                              InstanceTab.datapacks ||
                              InstanceTab.screenshots
                                  when missing =>
                                Padding(
                                  padding: const EdgeInsets.only(top: 40),
                                  child: LumaEmptyState(
                                    icon: Icons.link_off_rounded,
                                    title: t.mcLinkedFolderMissingTitle,
                                    subtitle: t.mcLinkedFolderMissingBody(
                                      linkedDir,
                                    ),
                                    action: LumaGhostButton(
                                      label: t.commonTryAgain,
                                      icon: Icons.refresh_rounded,
                                      onTap: () => setState(() {}),
                                    ),
                                  ),
                                ),
                              InstanceTab.overview => InstanceOverviewSection(
                                instance: instance,
                                repository: repository,
                              ),
                              InstanceTab.logs => LogsSection(
                                instance: instance,
                                repository: repository,
                              ),
                              InstanceTab.screenshots => ScreenshotsSection(
                                instance: instance,
                              ),
                              InstanceTab.mods => ContentSection(
                                key: const ValueKey('content:mod'),
                                instance: instance,
                                repository: repository,
                                fixedKind: 'mod',
                              ),
                              InstanceTab.shaders => ContentSection(
                                key: const ValueKey('content:shader'),
                                instance: instance,
                                repository: repository,
                                fixedKind: 'shader',
                              ),
                              InstanceTab.textures => ContentSection(
                                key: const ValueKey('content:resourcepack'),
                                instance: instance,
                                repository: repository,
                                fixedKind: 'resourcepack',
                              ),
                              InstanceTab.worlds => WorldsSection(
                                instance: instance,
                              ),
                              InstanceTab.datapacks => ContentSection(
                                key: const ValueKey('content:datapack'),
                                instance: instance,
                                repository: repository,
                                fixedKind: 'datapack',
                              ),
                              InstanceTab.settings => InstanceSettingsSection(
                                instance: instance,
                                repository: repository,
                              ),
                            },
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _InstanceHeader extends StatelessWidget {
  const _InstanceHeader({
    required this.instance,
    required this.repository,
    required this.onSettings,
  });

  final McInstance instance;
  final MinecraftLauncherRepository repository;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final customIconPath = instance.iconPath;
    final hasCustomIcon =
        customIconPath != null && File(customIconPath).existsSync();

    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _HeaderSquareButton(
          icon: Icons.folder_outlined,
          tooltip: t.mcLauncherOpenFolder,
          onTap: () => openInstanceFolder(context, instance),
        ),
        const SizedBox(width: 8),
        _HeaderSquareButton(
          icon: Icons.share_outlined,
          tooltip: t.mcShareInstance,
          onTap: () => shareInstance(context, repository, instance),
        ),
        const SizedBox(width: 8),
        _HeaderMoreMenu(
          instance: instance,
          repository: repository,
          onSettings: onSettings,
        ),
        const SizedBox(width: 10),
        _InstanceLaunchButton(instance: instance, repository: repository),
      ],
    );

    final metaStyle = TextStyle(color: luma.textSecondary, fontSize: 13);
    Widget metaChip(IconData icon, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: luma.textMuted),
        const SizedBox(width: 4),
        Text(label, style: metaStyle),
      ],
    );

    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          instance.name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: luma.textPrimary,
            fontSize: 28,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.4,
            height: 1.15,
          ),
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 14,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(instanceSubtitle(instance), style: metaStyle),
            if (instance.groupName case final String group)
              metaChip(Icons.folder_outlined, group),
            if (instance.linkedDir case final String dir)
              Tooltip(
                message: t.mcLauncherLinkedTooltip(dir),
                child: metaChip(Icons.link_rounded, t.mcLauncherLinked),
              ),
          ],
        ),
        if (instance.notes case final String notes) ...[
          const SizedBox(height: 8),
          Text(
            notes,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: luma.textMuted, fontSize: 12.5, height: 1.4),
          ),
        ],
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 640;
        final leading = Row(
          children: [
            if (hasCustomIcon) ...[
              McInstanceIcon(instance: instance, size: 48, radius: 12),
              const SizedBox(width: 14),
            ],
            Expanded(child: details),
            if (!narrow) ...[const SizedBox(width: 16), actions],
          ],
        );
        if (!narrow) return leading;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [leading, const SizedBox(height: 12), actions],
        );
      },
    );
  }
}

class _HeaderSquareButton extends StatelessWidget {
  const _HeaderSquareButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 350),
      child: Material(
        color: luma.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: luma.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 38,
            height: 38,
            child: Icon(icon, size: 18, color: luma.textSecondary),
          ),
        ),
      ),
    );
  }
}

class _HeaderMoreMenu extends StatelessWidget {
  const _HeaderMoreMenu({
    required this.instance,
    required this.repository,
    required this.onSettings,
  });

  final McInstance instance;
  final MinecraftLauncherRepository repository;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return PopupMenuButton<String>(
      tooltip: t.commonMore,
      color: luma.surface,
      position: PopupMenuPosition.under,
      onSelected: (value) async {
        switch (value) {
          case 'pin':
            await repository.setPinned(instance.id, !instance.pinned);
          case 'edit':
            await editInstanceDetails(context, repository, instance);
          case 'duplicate':
            await duplicateInstance(context, repository, instance);
          case 'export':
            await exportInstance(context, repository, instance);
          case 'settings':
            onSettings();
          case 'delete':
            final navigator = Navigator.of(context);
            if (await confirmDeleteInstance(context, repository, instance) &&
                navigator.mounted) {
              navigator.pop();
            }
        }
      },
      itemBuilder: (context) => [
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
          value: 'duplicate',
          child: LauncherMenuRow(
            icon: Icons.copy_all_rounded,
            label: t.mcLauncherDuplicate,
          ),
        ),
        PopupMenuItem(
          value: 'export',
          child: LauncherMenuRow(
            icon: Icons.ios_share_rounded,
            label: t.mcLauncherExportModpack,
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
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: luma.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: luma.border),
        ),
        child: Icon(
          Icons.more_horiz_rounded,
          size: 18,
          color: luma.textSecondary,
        ),
      ),
    );
  }
}

class _InstanceLaunchButton extends StatelessWidget {
  const _InstanceLaunchButton({
    required this.instance,
    required this.repository,
  });

  final McInstance instance;
  final MinecraftLauncherRepository repository;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return ListenableBuilder(
      listenable: ActiveLaunchRegistry.instance,
      builder: (context, _) {
        final running = ActiveLaunchRegistry.instance.isRunning(instance.id);
        final fill = running ? luma.danger : luma.accent;
        final onFill = running ? Colors.white : luma.onAccent;
        return Material(
          color: fill,
          borderRadius: BorderRadius.circular(10),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: running
                ? () => stopInstance(instance.id)
                : () => playInstance(context, repository, instance),
            hoverColor: onFill.withValues(alpha: 0.12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 96, minHeight: 38),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: Text(
                    running ? t.commonStop : t.mcLauncherLaunch,
                    style: TextStyle(
                      color: onFill,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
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

/// Clean underline tab strip matching the launcher's top bar feel.
class _TabStrip extends StatelessWidget {
  const _TabStrip({
    required this.tabs,
    required this.selected,
    required this.onSelect,
  });

  final List<String> tabs;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: luma.border)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 0; i < tabs.length; i++)
              _TabItem(
                label: tabs[i],
                selected: i == selected,
                onTap: () => onSelect(i),
              ),
          ],
        ),
      ),
    );
  }
}

class _TabItem extends StatefulWidget {
  const _TabItem({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_TabItem> createState() => _TabItemState();
}

class _TabItemState extends State<_TabItem> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final color = widget.selected || _hovering
        ? luma.textPrimary
        : luma.textSecondary;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: const EdgeInsets.fromLTRB(2, 6, 2, 10),
          margin: const EdgeInsets.only(right: 20),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: widget.selected ? luma.textPrimary : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              color: color,
              fontSize: 13.5,
              fontWeight: widget.selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}
