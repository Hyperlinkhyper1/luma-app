import 'dart:io';

import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/minecraft_launcher_database.dart';
import '../logic/library_view.dart';
import '../minecraft_launcher_repository.dart';
import '../minecraft_launcher_scope.dart';
import 'content_section.dart';
import 'hover_sync_scroll.dart';
import 'instance_actions.dart';
import 'instance_share_dialogs.dart';
import 'instance_settings_section.dart';
import 'launcher_kit.dart';
import 'log_section.dart';
import 'modrinth_ui.dart';
import 'screenshots_tab.dart';
import 'worlds_tab.dart';

enum InstanceTab { content, worlds, screenshots, logs, settings }

/// One instance, laid out like the Modrinth app's instance page: a header
/// with the icon, name, loader, last played and playtime, a big Play button
/// and the instance's own menu, then tabs for its content, worlds,
/// screenshots, logs and settings.
class InstanceDetailPage extends StatefulWidget {
  const InstanceDetailPage({
    super.key,
    required this.instanceId,
    this.initialTab = InstanceTab.content,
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
          return HoverSyncScroll(
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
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
                    padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _TabStrip(
                          tabs: [
                            t.mcLauncherTabContent,
                            t.mcLauncherTabWorlds,
                            t.mcLauncherTabScreenshots,
                            t.mcLauncherTabLogs,
                            t.commonSettings,
                          ],
                          selected: _tab.index,
                          onSelect: (i) =>
                              setState(() => _tab = InstanceTab.values[i]),
                        ),
                        const SizedBox(height: 16),
                        switch (_tab) {
                          InstanceTab.content ||
                          InstanceTab.worlds ||
                          InstanceTab.screenshots when missing => Padding(
                            padding: const EdgeInsets.only(top: 40),
                            child: LumaEmptyState(
                              icon: Icons.link_off_rounded,
                              title: t.mcLinkedFolderMissingTitle,
                              subtitle: t.mcLinkedFolderMissingBody(linkedDir),
                              action: LumaGhostButton(
                                label: t.commonTryAgain,
                                icon: Icons.refresh_rounded,
                                onTap: () => setState(() {}),
                              ),
                            ),
                          ),
                          InstanceTab.content => ContentSection(
                            instance: instance,
                            repository: repository,
                          ),
                          InstanceTab.worlds => WorldsSection(
                            instance: instance,
                          ),
                          InstanceTab.screenshots => ScreenshotsSection(
                            instance: instance,
                          ),
                          InstanceTab.logs => LogsSection(
                            instance: instance,
                            repository: repository,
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
    final seconds = instance.totalPlayTimeSeconds;
    final meta = TextStyle(color: luma.textSecondary, fontSize: 14);
    Widget fact(IconData icon, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: luma.textMuted),
        const SizedBox(width: 6),
        Text(text, style: meta),
      ],
    );

    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        McInstancePlayButton(
          instance: instance,
          repository: repository,
          large: true,
        ),
        const SizedBox(width: 8),
        McRoundIconButton(
          icon: instance.pinned
              ? Icons.push_pin_rounded
              : Icons.push_pin_outlined,
          tooltip: instance.pinned ? t.mcLauncherUnpin : t.mcLauncherPin,
          onTap: () => repository.setPinned(instance.id, !instance.pinned),
          size: 44,
        ),
        const SizedBox(width: 4),
        McRoundIconButton(
          icon: Icons.settings_outlined,
          tooltip: t.commonSettings,
          onTap: onSettings,
          size: 44,
        ),
        const SizedBox(width: 4),
        PopupMenuButton<String>(
          tooltip: t.commonMore,
          color: luma.surface,
          position: PopupMenuPosition.under,
          icon: Icon(Icons.more_vert_rounded, color: luma.textSecondary),
          onSelected: (value) async {
            switch (value) {
              case 'folder':
                await openInstanceFolder(context, instance);
              case 'edit':
                await editInstanceDetails(context, repository, instance);
              case 'duplicate':
                await duplicateInstance(context, repository, instance);
              case 'share':
                await shareInstance(context, repository, instance);
              case 'export':
                await exportInstance(context, repository, instance);
              case 'delete':
                final navigator = Navigator.of(context);
                if (await confirmDeleteInstance(
                      context,
                      repository,
                      instance,
                    ) &&
                    navigator.mounted) {
                  navigator.pop();
                }
            }
          },
          itemBuilder: (context) => [
            PopupMenuItem(
              value: 'folder',
              child: LauncherMenuRow(
                icon: Icons.folder_open_rounded,
                label: t.mcLauncherOpenFolder,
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
              value: 'share',
              child: LauncherMenuRow(
                icon: Icons.group_add_outlined,
                label: t.mcShareInstance,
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
        ),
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
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 18,
          runSpacing: 6,
          children: [
            fact(Icons.view_in_ar_rounded, instanceSubtitle(instance)),
            fact(
              Icons.history_rounded,
              instance.lastPlayedAt == null
                  ? t.mcLauncherNeverPlayed
                  : t.mcLauncherPlayedAgo(
                      relativeTime(t, instance.lastPlayedAt),
                    ),
            ),
            if (seconds > 0)
              fact(
                Icons.schedule_rounded,
                t.mcLauncherHoursMinutes(
                  seconds ~/ 3600,
                  (seconds % 3600) ~/ 60,
                ),
              ),
            if (instance.groupName case final String group)
              fact(Icons.folder_outlined, group),
            if (instance.linkedDir case final String dir)
              Tooltip(
                message: t.mcLauncherLinkedTooltip(dir),
                child: fact(Icons.link_rounded, t.mcLauncherLinked),
              ),
          ],
        ),
        if (instance.notes case final String notes) ...[
          const SizedBox(height: 10),
          Text(
            notes,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: luma.textMuted, fontSize: 13, height: 1.4),
          ),
        ],
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 640;
        final head = Row(
          children: [
            McInstanceIcon(
              instance: instance,
              size: narrow ? 72 : 96,
              radius: 20,
            ),
            const SizedBox(width: 20),
            Expanded(child: details),
            if (!narrow) ...[const SizedBox(width: 16), actions],
          ],
        );
        if (!narrow) return head;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [head, const SizedBox(height: 14), actions],
        );
      },
    );
  }
}

/// The instance page's tab row: quiet labels, the open one tinted green.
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
    final brand = launcherBrand(luma);
    return Container(
      padding: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: luma.border)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 0; i < tabs.length; i++)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Material(
                  color: i == selected
                      ? brand.fill.withValues(alpha: 0.14)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => onSelect(i),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: Text(
                        tabs[i],
                        style: TextStyle(
                          color: i == selected
                              ? brand.fill
                              : luma.textSecondary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
