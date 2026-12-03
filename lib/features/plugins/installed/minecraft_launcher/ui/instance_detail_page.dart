import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../settings/ai_features.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/minecraft_launcher_database.dart';
import '../logic/active_launch_registry.dart';
import '../logic/ai_crash_analyzer.dart';
import '../logic/game_process_manager.dart';
import '../logic/jump_in.dart';
import '../logic/library_view.dart';
import '../logic/mc_paths.dart';
import '../logic/mod_icon_extractor.dart';
import '../logic/mod_installer.dart';
import '../logic/modpack_exporter.dart';
import '../minecraft_launcher_repository.dart';
import '../minecraft_launcher_scope.dart';
import 'browse_content_tab.dart';
import 'hover_sync_scroll.dart';
import 'launcher_kit.dart';
import 'mod_updates_dialog.dart';
import 'modrinth_ui.dart';
import 'screenshots_tab.dart';
import 'worlds_tab.dart';

/// One instance, laid out like the Modrinth app's instance page: a header
/// with the icon, name, loader, last played and playtime, a big Play button
/// and the instance's own menu, then tabs for its content, worlds,
/// screenshots, logs and settings.
class InstanceDetailPage extends StatefulWidget {
  const InstanceDetailPage({super.key, required this.instanceId});
  final String instanceId;

  @override
  State<InstanceDetailPage> createState() => _InstanceDetailPageState();
}

class _InstanceDetailPageState extends State<InstanceDetailPage> {
  int _tab = 0;

  static const _settingsTab = 4;

  @override
  Widget build(BuildContext context) {
    final repository = MinecraftLauncherScope.of(context);
    final luma = context.luma;
    final t = L.of(context);
    return Scaffold(
      backgroundColor: luma.background,
      body: StreamData<McInstance?>(
        stream: repository.watchInstance(widget.instanceId),
        builder: (context, instance) {
          if (instance == null) {
            return Center(child: Text(t.mcLauncherInstanceNotFound));
          }
          return HoverSyncScroll(
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                    child: _InstanceHeader(
                      instance: instance,
                      repository: repository,
                      onSettings: () => setState(() => _tab = _settingsTab),
                      onExport: () =>
                          _exportModpack(context, repository, instance),
                      onDelete: () =>
                          _confirmDelete(context, repository, instance),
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
                          selected: _tab,
                          onSelect: (i) => setState(() => _tab = i),
                        ),
                        const SizedBox(height: 16),
                        switch (_tab) {
                          0 => _ContentSection(
                            instance: instance,
                            repository: repository,
                          ),
                          1 => WorldsSection(instance: instance),
                          2 => ScreenshotsSection(instance: instance),
                          3 => _LogsSection(
                            instance: instance,
                            repository: repository,
                          ),
                          _ => _SettingsSection(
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

  Future<void> _exportModpack(
    BuildContext context,
    MinecraftLauncherRepository repository,
    McInstance instance,
  ) async {
    final t = L.of(context);
    final path = await FilePicker.saveFile(
      dialogTitle: t.mcLauncherExportModpackTitle,
      fileName: '${instance.name}.mrpack',
      type: FileType.custom,
      allowedExtensions: ['mrpack'],
    );
    if (path == null) return;
    try {
      await ModpackExporter.exportInstance(
        repository: repository,
        instance: instance,
        destPath: path,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(t.mcLauncherExportedTo(path))));
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    MinecraftLauncherRepository repository,
    McInstance instance,
  ) async {
    final t = L.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.mcLauncherDeleteInstanceTitle(instance.name)),
        content: Text(t.mcLauncherDeleteInstanceBody),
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
    );
    if (confirmed == true) {
      await repository.deleteInstance(instance.id);
      unawaited(JumpIn.forgetInstance(instance.id).catchError((_) {}));
      if (context.mounted) Navigator.of(context).pop();
    }
  }
}

class _InstanceHeader extends StatelessWidget {
  const _InstanceHeader({
    required this.instance,
    required this.repository,
    required this.onSettings,
    required this.onExport,
    required this.onDelete,
  });

  final McInstance instance;
  final MinecraftLauncherRepository repository;
  final VoidCallback onSettings;
  final VoidCallback onExport;
  final VoidCallback onDelete;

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
                final dir = await McPaths.instanceDir(instance.id);
                await Process.run('explorer', [dir.path]);
              case 'export':
                onExport();
              case 'delete':
                onDelete();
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
          ],
        ),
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

class _ContentSection extends StatelessWidget {
  const _ContentSection({required this.instance, required this.repository});
  final McInstance instance;
  final MinecraftLauncherRepository repository;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            LumaGhostButton(
              label: t.mcLauncherCheckUpdates,
              icon: Icons.system_update_alt_rounded,
              onTap: () => showModUpdatesDialog(
                context,
                instance: instance,
                repository: repository,
              ),
            ),
            const SizedBox(width: 10),
            McBrandButton(
              label: t.mcLauncherAddContent,
              icon: Icons.add_rounded,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  settings: RouteSettings(
                    arguments: LauncherRouteInfo(title: t.mcLauncherAddContent),
                  ),
                  builder: (_) => BrowseContentPage(
                    instance: instance,
                    repository: repository,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        StreamData(
          stream: repository.watchInstalledContent(instance.id),
          builder: (context, content) {
            if (content.isEmpty) {
              return Padding(
                padding: const EdgeInsets.only(top: 40),
                child: LumaEmptyState(
                  icon: Icons.extension_off_rounded,
                  title: t.mcLauncherNothingInstalled,
                  subtitle: t.mcLauncherNothingInstalledSubtitle,
                ),
              );
            }
            final brand = launcherBrand(luma);
            return Container(
              decoration: BoxDecoration(
                color: luma.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: luma.border.withValues(alpha: 0.6)),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < content.length; i++)
                    Container(
                      padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
                      decoration: BoxDecoration(
                        border: i == 0
                            ? null
                            : Border(
                                top: BorderSide(
                                  color: luma.border.withValues(alpha: 0.6),
                                ),
                              ),
                      ),
                      child: Builder(
                        builder: (context) {
                          final item = content[i];
                          return Row(
                            children: [
                              Opacity(
                                opacity: item.enabled ? 1 : 0.45,
                                child: _ContentIcon(
                                  instance: instance,
                                  item: item,
                                  luma: luma,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.projectName ?? item.fileName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: item.enabled
                                            ? luma.textPrimary
                                            : luma.textMuted,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Text(
                                      item.projectName == null
                                          ? contentKindLabel(t, item.kind)
                                          : '${contentKindLabel(t, item.kind)}  •  ${item.fileName}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: luma.textMuted,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Switch(
                                activeTrackColor: brand.fill,
                                activeThumbColor: brand.onFill,
                                value: item.enabled,
                                onChanged: (v) => ModInstaller.setEnabled(
                                  repository: repository,
                                  instanceId: instance.id,
                                  content: item,
                                  enabled: v,
                                ),
                              ),
                              IconButton(
                                tooltip: t.commonDelete,
                                icon: Icon(
                                  Icons.delete_outline_rounded,
                                  color: luma.textMuted,
                                ),
                                onPressed: () => ModInstaller.deleteInstalled(
                                  repository: repository,
                                  instanceId: instance.id,
                                  content: item,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

/// Shows the project's icon from Modrinth when it's known (anything
/// installed through the in-app browser); otherwise tries to pull the real
/// icon out of the jar itself (see [ModIconExtractor] — covers manually
/// dropped files and modpack imports, which never get a `projectIconUrl`),
/// falling back to the generic puzzle badge only if neither source has one.
class _ContentIcon extends StatelessWidget {
  const _ContentIcon({
    required this.instance,
    required this.item,
    required this.luma,
  });
  final McInstance instance;
  final McInstalledMod item;
  final LumaPalette luma;

  Widget _fallback() => LumaIconBadge(
    icon: Icons.extension_rounded,
    color: luma.accent,
    size: 36,
  );

  @override
  Widget build(BuildContext context) {
    if (item.projectIconUrl != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.network(
          item.projectIconUrl!,
          width: 36,
          height: 36,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) => _fallback(),
        ),
      );
    }
    return FutureBuilder<File?>(
      future: ModIconExtractor.iconFor(
        instanceId: instance.id,
        kind: item.kind,
        fileName: item.fileName,
      ),
      builder: (context, snapshot) {
        final file = snapshot.data;
        if (file == null) return _fallback();
        return ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.file(file, width: 36, height: 36, fit: BoxFit.cover),
        );
      },
    );
  }
}

class _LogsSection extends StatelessWidget {
  const _LogsSection({required this.instance, required this.repository});
  final McInstance instance;
  final MinecraftLauncherRepository repository;

  @override
  Widget build(BuildContext context) {
    final handle = ActiveLaunchRegistry.instance.handleFor(instance.id);
    if (handle != null) return _LiveLog(handle: handle);
    return _PastLog(instance: instance, repository: repository);
  }
}

/// Sends the last ~200 lines to `analyzeCrashLog` and shows the answer in a
/// dialog — shared by both the live and past-log views.
class _AnalyzeWithAiButton extends StatefulWidget {
  const _AnalyzeWithAiButton({required this.logTail});
  final String logTail;

  @override
  State<_AnalyzeWithAiButton> createState() => _AnalyzeWithAiButtonState();
}

class _AnalyzeWithAiButtonState extends State<_AnalyzeWithAiButton> {
  bool _loading = false;

  Future<void> _analyze() async {
    setState(() => _loading = true);
    try {
      final answer = await analyzeCrashLog(context, widget.logTail);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(L.of(context).mcLauncherAiAnalysis),
          content: SizedBox(
            width: lumaDialogWidth(context, 420),
            child: SingleChildScrollView(child: Text(answer)),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(L.of(context).commonClose),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!aiFeaturesEnabled(context)) return const SizedBox.shrink();
    final t = L.of(context);
    return LumaGhostButton(
      label: _loading ? t.mcLauncherAnalyzing : t.mcLauncherAnalyzeWithAi,
      icon: Icons.auto_awesome_rounded,
      onTap: widget.logTail.trim().isEmpty || _loading ? () {} : _analyze,
    );
  }
}

class _LiveLog extends StatefulWidget {
  const _LiveLog({required this.handle});
  final GameProcessHandle handle;

  @override
  State<_LiveLog> createState() => _LiveLogState();
}

class _LiveLogState extends State<_LiveLog> {
  final _lines = <String>[];
  StreamSubscription<String>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = widget.handle.logLines.listen((line) {
      setState(() => _lines.add(line));
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: _AnalyzeWithAiButton(
            logTail: _lines
                .skip(_lines.length > 200 ? _lines.length - 200 : 0)
                .join('\n'),
          ),
        ),
        const SizedBox(height: 8),
        Container(
          height: 420,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: luma.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: luma.border),
          ),
          child: _lines.isEmpty
              ? Center(
                  child: Text(
                    t.mcLauncherWaitingForOutput,
                    style: TextStyle(color: luma.textMuted),
                  ),
                )
              : ListView.builder(
                  itemCount: _lines.length,
                  itemBuilder: (context, i) => Text(
                    _lines[i],
                    style: TextStyle(
                      color: luma.textSecondary,
                      fontSize: 12,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

class _PastLog extends StatefulWidget {
  const _PastLog({required this.instance, required this.repository});
  final McInstance instance;
  final MinecraftLauncherRepository repository;

  @override
  State<_PastLog> createState() => _PastLogState();
}

class _PastLogState extends State<_PastLog> {
  String? _content;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final history = await widget.repository
        .watchLaunchHistory(widget.instance.id)
        .first;
    final withLog = history.where((h) => h.logFilePath != null).toList();
    if (withLog.isEmpty) {
      if (!mounted) return;
      setState(() => _loaded = true);
      return;
    }
    final file = File(withLog.first.logFilePath!);
    final content = await file.exists() ? await file.readAsString() : null;
    if (!mounted) return;
    setState(() {
      _content = content;
      _loaded = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    if (!_loaded) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2.4));
    }
    if (_content == null) {
      return LumaEmptyState(
        icon: Icons.terminal_rounded,
        title: t.mcLauncherNotRunning,
        subtitle: t.mcLauncherNotRunningSubtitle,
      );
    }
    final lines = _content!.split('\n');
    final tail = lines
        .skip(lines.length > 200 ? lines.length - 200 : 0)
        .join('\n');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: _AnalyzeWithAiButton(logTail: tail),
        ),
        const SizedBox(height: 8),
        Container(
          height: 420,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: luma.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: luma.border),
          ),
          child: SingleChildScrollView(
            child: Text(
              _content!,
              style: TextStyle(
                color: luma.textSecondary,
                fontSize: 12,
                fontFamily: 'monospace',
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SettingsSection extends StatefulWidget {
  const _SettingsSection({required this.instance, required this.repository});
  final McInstance instance;
  final MinecraftLauncherRepository repository;

  @override
  State<_SettingsSection> createState() => _SettingsSectionState();
}

class _SettingsSectionState extends State<_SettingsSection> {
  late double _minMemory = widget.instance.minMemoryMb.toDouble();
  late double _maxMemory = widget.instance.maxMemoryMb.toDouble();
  late final _jvmArgsController = TextEditingController(
    text: widget.instance.jvmArgs ?? '',
  );
  late final _javaPathController = TextEditingController(
    text: widget.instance.javaPath ?? '',
  );

  @override
  void dispose() {
    _jvmArgsController.dispose();
    _javaPathController.dispose();
    super.dispose();
  }

  void _save() {
    widget.repository.updateInstanceSettings(
      widget.instance.id,
      minMemoryMb: _minMemory.round(),
      maxMemoryMb: _maxMemory.round(),
      jvmArgs: _jvmArgsController.text.trim().isEmpty
          ? null
          : _jvmArgsController.text.trim(),
      javaPath: _javaPathController.text.trim().isEmpty
          ? null
          : _javaPathController.text.trim(),
    );
  }

  Future<void> _pickIcon() async {
    final result = await FilePicker.pickFiles(type: FileType.image);
    final path = result?.files.single.path;
    if (path == null) return;
    final instanceDir = await McPaths.instanceDir(widget.instance.id);
    final ext = path.split('.').last;
    final destPath = '${instanceDir.path}${Platform.pathSeparator}icon.$ext';
    await File(path).copy(destPath);
    await widget.repository.updateInstanceSettings(
      widget.instance.id,
      iconPath: destPath,
    );
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LumaCard(
          child: Row(
            children: [
              if (widget.instance.iconPath != null &&
                  File(widget.instance.iconPath!).existsSync())
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.file(
                    File(widget.instance.iconPath!),
                    width: 48,
                    height: 48,
                    fit: BoxFit.cover,
                  ),
                )
              else
                LumaIconBadge(
                  icon: Icons.videogame_asset_rounded,
                  color: luma.accent,
                  size: 48,
                ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  t.mcLauncherInstanceIcon,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              LumaGhostButton(
                label: t.converterChange,
                icon: Icons.image_outlined,
                onTap: _pickIcon,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        LumaCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t.mcLauncherMemory,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                t.mcLauncherMemoryRange(_minMemory.round(), _maxMemory.round()),
                style: TextStyle(color: luma.textMuted, fontSize: 12),
              ),
              RangeSlider(
                values: RangeValues(_minMemory, _maxMemory),
                min: 512,
                max: 16384,
                divisions: 62,
                labels: RangeLabels(
                  '${_minMemory.round()}',
                  '${_maxMemory.round()}',
                ),
                onChanged: (v) => setState(() {
                  _minMemory = v.start;
                  _maxMemory = v.end;
                }),
                onChangeEnd: (_) => _save(),
              ),
              const SizedBox(height: 12),
              Text(
                t.mcLauncherJavaOverride,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _javaPathController,
                decoration: InputDecoration(
                  hintText: t.mcLauncherJavaOverrideHint,
                ),
                onChanged: (_) => _save(),
              ),
              const SizedBox(height: 12),
              Text(
                t.mcLauncherJvmArgs,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _jvmArgsController,
                decoration: InputDecoration(hintText: t.mcLauncherJvmArgsHint),
                onChanged: (_) => _save(),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
