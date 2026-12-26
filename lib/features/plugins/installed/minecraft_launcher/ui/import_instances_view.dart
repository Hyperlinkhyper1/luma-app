import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../../app/smooth_scroll.dart';
import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../logic/external_instance_import.dart';
import '../logic/mc_paths.dart';
import '../minecraft_launcher_scope.dart';
import 'instance_actions.dart';

/// The "Import from launcher" side of the new-instance screen: lists the
/// instances found in ATLauncher, the Modrinth App, Prism/MultiMC and
/// CurseForge, plus any folder the user points at, and turns the picked ones
/// into luma instances: copied, moved, or played from where they are.
class ImportInstancesView extends StatefulWidget {
  const ImportInstancesView({super.key, this.scan, this.onImported});

  /// Overrides the default-location scan; tests feed fixtures through it.
  final Future<List<ExternalInstance>> Function()? scan;

  /// Called once at least one instance was imported and none failed;
  /// defaults to closing the screen.
  final VoidCallback? onImported;

  @override
  State<ImportInstancesView> createState() => _ImportInstancesViewState();
}

class _ImportInstancesViewState extends State<ImportInstancesView> {
  List<ExternalInstance>? _found;
  final _browsed = <ExternalInstance>[];
  final _selected = <String>{};
  ImportMode _mode = ImportMode.copy;

  /// Folders some luma instance already plays from. Two instances in one
  /// folder could run at the same time and damage its worlds, and moving the
  /// files away would leave the linked one empty.
  Set<String> _linkedFolders = const {};
  bool _importing = false;
  String? _status;
  double? _fraction;

  @override
  void initState() {
    super.initState();
    _scan();
  }

  Future<void> _scan() async {
    setState(() => _found = null);
    List<ExternalInstance> found;
    try {
      found = await (widget.scan ?? ExternalInstanceScanner.scanAll)();
    } catch (_) {
      found = const [];
    }
    if (!mounted) return;
    setState(() {
      _found = _merge(found, _browsed);
      _selected.removeWhere((key) => !_found!.any((i) => i.key == key));
    });
  }

  static String _folderKey(String path) =>
      McPaths.normalizeFolder(Directory(path)).toLowerCase();

  bool _alreadyLinked(ExternalInstance instance) =>
      _mode != ImportMode.copy &&
      _linkedFolders.contains(_folderKey(instance.gameDir.path));

  Future<void> _setMode(ImportMode mode) async {
    if (mode == _mode) return;
    if (mode != ImportMode.copy) {
      final repository = MinecraftLauncherScope.read(context);
      final instances = await repository.watchInstances().first;
      if (!mounted) return;
      _linkedFolders = {
        for (final instance in instances)
          if (instance.linkedDir case final String dir) _folderKey(dir),
      };
    }
    setState(() {
      _mode = mode;
      _dropLinked();
    });
  }

  void _dropLinked() => _selected.removeWhere(
    (key) => _found?.any((i) => i.key == key && _alreadyLinked(i)) ?? false,
  );

  List<ExternalInstance> _merge(List<ExternalInstance> a, List<ExternalInstance> b) {
    final byKey = <String, ExternalInstance>{for (final i in a) i.key: i};
    for (final i in b) {
      byKey.putIfAbsent(i.key, () => i);
    }
    final list = byKey.values.toList()
      ..sort((x, y) {
        final byLauncher = x.launcher.index.compareTo(y.launcher.index);
        return byLauncher != 0 ? byLauncher : x.name.toLowerCase().compareTo(y.name.toLowerCase());
      });
    return list;
  }

  Future<void> _browse() async {
    final t = L.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final path = await FilePicker.getDirectoryPath(dialogTitle: t.mcImportBrowseFolder);
    if (path == null || !mounted) return;
    final found = await ExternalInstanceScanner.scanFolder(Directory(path));
    if (!mounted) return;
    if (found.isEmpty) {
      messenger.showSnackBar(SnackBar(content: Text(t.mcImportNothingInFolder)));
      return;
    }
    _browsed.addAll(found);
    setState(() {
      _found = _merge(_found ?? const [], found);
      _selected.addAll(found.map((i) => i.key));
      _dropLinked();
    });
  }

  Future<bool> _confirmMove(int count) async {
    final t = L.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.mcImportMoveConfirm(count)),
        content: SizedBox(
          width: lumaDialogWidth(context, 420),
          child: Text(t.mcImportMoveConfirmBody),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(t.commonCancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(t.mcImportMoveAction),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  Future<void> _import() async {
    final found = _found;
    if (found == null || _selected.isEmpty) return;
    final t = L.of(context);
    final repository = MinecraftLauncherScope.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final picked = found.where((i) => _selected.contains(i.key)).toList();
    final mode = _mode;
    if (mode == ImportMode.move) {
      if (!await _confirmMove(picked.length) || !mounted) return;
    }
    setState(() {
      _importing = true;
      _fraction = null;
    });

    var imported = 0;
    final failures = <String>[];
    final incomplete = <String>[];
    for (var i = 0; i < picked.length; i++) {
      final source = picked[i];
      final heading = t.mcImportInstanceProgress(source.name, '${i + 1}', '${picked.length}');
      setState(() => _status = heading);
      try {
        await ExternalInstanceImporter.importInstance(
          repository: repository,
          source: source,
          mode: mode,
          onSkipped: (files) => incomplete.add(
            t.mcImportSkippedFiles(
              source.name,
              files.length,
              files.take(3).join(', '),
            ),
          ),
          onStatus: (status, fraction) {
            if (!mounted) return;
            setState(() {
              _status = '$heading\n$status';
              _fraction = fraction;
            });
          },
        );
        imported++;
        _selected.remove(source.key);
        if (mode == ImportMode.link) {
          _linkedFolders = {..._linkedFolders, _folderKey(source.gameDir.path)};
        } else if (mode == ImportMode.move) {
          _browsed.removeWhere((i) => i.key == source.key);
          _found?.removeWhere((i) => i.key == source.key);
        }
      } catch (e) {
        failures.add(t.mcImportFailed(source.name, '$e'));
      }
    }

    if (imported > 0) messenger.showSnackBar(SnackBar(content: Text(t.mcImportDone(imported))));
    for (final failure in [...failures, ...incomplete]) {
      messenger.showSnackBar(SnackBar(content: Text(failure)));
    }
    if (!mounted) return;
    if (imported > 0 && failures.isEmpty) {
      if (widget.onImported != null) {
        widget.onImported!();
      } else {
        navigator.pop();
      }
      return;
    }
    setState(() {
      _importing = false;
      _status = null;
      _fraction = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final found = _found;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final mode in ImportMode.values)
                McChip(
                  label: switch (mode) {
                    ImportMode.copy => t.mcImportModeCopy,
                    ImportMode.move => t.mcImportModeMove,
                    ImportMode.link => t.mcImportModeLink,
                  },
                  selected: _mode == mode,
                  onTap: () {
                    if (!_importing) _setMode(mode);
                  },
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            switch (_mode) {
              ImportMode.copy => t.mcImportHint,
              ImportMode.move => t.mcImportMoveHint,
              ImportMode.link => t.mcImportLinkHint,
            },
            style: TextStyle(color: luma.textSecondary, fontSize: 13),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              LumaGhostButton(
                label: t.mcImportBrowseFolder,
                icon: Icons.folder_open_rounded,
                onTap: _importing ? null : _browse,
              ),
              const SizedBox(width: 10),
              LumaGhostButton(
                label: t.mcImportRescan,
                icon: Icons.refresh_rounded,
                onTap: _importing || found == null ? null : _scan,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: found == null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4)),
                        const SizedBox(height: 12),
                        Text(t.mcImportScanning, style: TextStyle(color: luma.textMuted, fontSize: 13)),
                      ],
                    ),
                  )
                : found.isEmpty
                    ? Center(
                        child: LumaEmptyState(
                          icon: Icons.drive_folder_upload_rounded,
                          title: t.mcImportNoneFound,
                          subtitle: t.mcImportNoneFoundSubtitle,
                          action: LumaGhostButton(label: t.mcImportBrowseFolder, onTap: _browse),
                        ),
                      )
                    : LumaCard(
                        padding: EdgeInsets.zero,
                        clipBehavior: Clip.antiAlias,
                        child: SmoothScroll(child: _buildList(luma, found)),
                      ),
          ),
          const SizedBox(height: 16),
          if (_importing && _status != null) ...[
            Text(_status!, style: TextStyle(color: luma.textPrimary, fontSize: 13)),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: _fraction,
                minHeight: 6,
                backgroundColor: luma.border,
                valueColor: AlwaysStoppedAnimation(luma.accent),
              ),
            ),
            const SizedBox(height: 12),
          ],
          Align(
            alignment: Alignment.centerRight,
            child: LumaPrimaryButton(
              label: t.mcImportButton(_selected.length),
              icon: Icons.download_rounded,
              loading: _importing,
              onTap: _selected.isEmpty || _importing ? null : _import,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList(LumaPalette luma, List<ExternalInstance> found) {
    final t = L.of(context);
    final rows = <Widget>[];
    ExternalLauncher? current;
    for (final instance in found) {
      if (instance.launcher != current) {
        current = instance.launcher;
        rows.add(Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
          child: Text(
            current.displayName,
            style: TextStyle(color: luma.textMuted, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.4),
          ),
        ));
      }
      final selected = _selected.contains(instance.key);
      final linked = _alreadyLinked(instance);
      final loader = instance.loader == 'vanilla'
          ? t.minecraftLauncherLoaderVanilla
          : [_loaderLabel(instance.loader), ?instance.loaderVersion].join(' ');
      rows.add(ListTile(
        dense: true,
        selected: selected,
        selectedTileColor: luma.accentSubtle,
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: instance.iconFile != null
              ? Image.file(
                  instance.iconFile!,
                  width: 32,
                  height: 32,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => _fallbackIcon(luma),
                )
              : _fallbackIcon(luma),
        ),
        title: Text(instance.name, style: TextStyle(color: luma.textPrimary, fontWeight: FontWeight.w600)),
        subtitle: Tooltip(
          message: instance.gameDir.path,
          child: Text(
            ['${instance.mcVersion} · $loader', if (linked) t.mcImportAlreadyLinked].join(' · '),
            style: TextStyle(color: luma.textMuted, fontSize: 12),
          ),
        ),
        trailing: Checkbox(
          value: selected,
          onChanged: _importing || linked ? null : (_) => _toggle(instance),
        ),
        onTap: _importing || linked ? null : () => _toggle(instance),
      ));
    }
    return Material(type: MaterialType.transparency, child: ListView(children: rows));
  }

  void _toggle(ExternalInstance instance) => setState(() {
        if (!_selected.remove(instance.key)) _selected.add(instance.key);
      });

  Widget _fallbackIcon(LumaPalette luma) => Container(
        width: 32,
        height: 32,
        color: luma.accentSubtle,
        child: Icon(Icons.inventory_2_rounded, size: 18, color: luma.accent),
      );
}

String _loaderLabel(String loader) => switch (loader) {
      'fabric' => 'Fabric',
      'forge' => 'Forge',
      'neoforge' => 'NeoForge',
      'quilt' => 'Quilt',
      _ => loader,
    };
