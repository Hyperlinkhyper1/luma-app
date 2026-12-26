import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/minecraft_launcher_database.dart';
import '../logic/world_reader.dart';
import '../minecraft_launcher_repository.dart';
import 'busy_dialog.dart';
import 'cloud_backup_section.dart';
import 'launcher_kit.dart';
import 'world_actions.dart';
import 'world_settings_page.dart';

class WorldsSection extends StatefulWidget {
  const WorldsSection({
    super.key,
    required this.instance,
    required this.repository,
  });
  final McInstance instance;
  final MinecraftLauncherRepository repository;

  @override
  State<WorldsSection> createState() => _WorldsSectionState();
}

class _WorldsSectionState extends State<WorldsSection> {
  List<McWorldInfo>? _worlds;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    try {
      final worlds = await WorldReader.listWorlds(widget.instance.id);
      if (!mounted) return;
      setState(() => _worlds = worlds);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '$e');
    }
  }

  Future<void> _importWorld() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['zip'],
    );
    final path = result?.files.single.path;
    if (path == null) return;
    await _addWorld(() async => File(path));
  }

  /// Adds the world in the zip that [fetch] comes up with, next to the ones
  /// that are there.
  Future<void> _addWorld(Future<File> Function() fetch) async {
    if (!mounted) return;
    final t = L.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final busy = BusyDialog.show(context, t.mcWorldAdding);
    String result;
    try {
      final name = await WorldReader.importWorldZip(
        widget.instance.id,
        await fetch(),
      );
      result = t.mcWorldAdded(name);
    } catch (e) {
      result = '$e';
    } finally {
      busy.close();
    }
    messenger.showSnackBar(SnackBar(content: Text(result)));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    if (_error != null) {
      return LumaEmptyState(icon: Icons.error_outline_rounded, title: t.mcLauncherCouldNotReadWorlds, subtitle: _error);
    }
    if (_worlds == null) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2.4));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: LumaGhostButton(
            label: t.mcLauncherImportWorld,
            icon: Icons.upload_file_rounded,
            onTap: _importWorld,
          ),
        ),
        const SizedBox(height: 12),
        CloudBackupSection(
          instanceId: widget.instance.id,
          kind: 'world',
          onRestore: (entry, backup) async {
            final tmpDir = await Directory.systemTemp.createTemp('mc_world_restore_');
            // Fixed temp file name — the label is display text, not a path.
            final zipPath = '${tmpDir.path}${Platform.pathSeparator}restore.zip';
            try {
              await _addWorld(() async {
                await backup.downloadToFile(entry, zipPath);
                return File(zipPath);
              });
            } finally {
              if (await tmpDir.exists()) await tmpDir.delete(recursive: true);
            }
          },
        ),
        const SizedBox(height: 12),
        if (_worlds!.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 40),
            child: LumaEmptyState(
              icon: Icons.public_off_rounded,
              title: t.mcLauncherNoWorlds,
              subtitle: t.mcLauncherNoWorldsSubtitle,
            ),
          )
        else
          for (final world in _worlds!)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _WorldCard(
                instance: widget.instance,
                repository: widget.repository,
                world: world,
                onChanged: _load,
              ),
            ),
      ],
    );
  }
}

class _WorldCard extends StatelessWidget {
  const _WorldCard({
    required this.instance,
    required this.repository,
    required this.world,
    required this.onChanged,
  });
  final McInstance instance;
  final MinecraftLauncherRepository repository;
  final McWorldInfo world;
  final VoidCallback onChanged;

  String get instanceId => instance.id;

  Future<void> _openSettings(BuildContext context) async {
    await openWorldSettings(
      context,
      instance: instance,
      repository: repository,
      world: world,
    );
    onChanged();
  }

  String _formatSize(int bytes) {
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final icon = world.iconPath;
    final card = LumaCard(
      child: Row(
        children: [
          if (icon == null)
            LumaIconBadge(icon: Icons.public_rounded, color: luma.accent)
          else
            McSquareImage(size: 40, seed: world.folderName, file: File(icon)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(world.name, style: TextStyle(color: luma.textPrimary, fontWeight: FontWeight.w700)),
                Text(
                  [
                    world.gameModeLabel,
                    if (world.seed != null) t.mcLauncherWorldSeed('${world.seed}'),
                    _formatSize(world.sizeBytes),
                    if (world.lastPlayed != null) t.mcLauncherLastPlayed('${world.lastPlayed}'),
                  ].join(' · '),
                  style: TextStyle(color: luma.textMuted, fontSize: 12),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: t.mcWorldManage,
            icon: Icon(Icons.map_outlined, color: luma.textSecondary),
            onPressed: () => _openSettings(context),
          ),
          PopupMenuButton<WorldAction>(
            onSelected: (action) => _handleAction(context, action),
            itemBuilder: (context) => [
              PopupMenuItem(
                onTap: () => _openSettings(context),
                child: Text(t.mcWorldManage),
              ),
              for (final action in WorldAction.values)
                PopupMenuItem(value: action, child: Text(action.label(t))),
            ],
          ),
        ],
      ),
    );
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _openSettings(context),
        child: card,
      ),
    );
  }

  Future<void> _handleAction(BuildContext context, WorldAction action) async {
    if (await runWorldAction(context, instanceId, world, action)) {
      if (action != WorldAction.open) onChanged();
    }
  }
}
