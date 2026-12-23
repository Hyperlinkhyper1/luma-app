import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/minecraft_launcher_database.dart';
import '../logic/world_data_packs.dart';
import '../logic/world_reader.dart';
import '../minecraft_launcher_repository.dart';
import 'browse_content_tab.dart';
import 'content_section.dart';
import 'instance_actions.dart';
import 'launcher_kit.dart';
import 'modrinth_ui.dart';

/// An instance's Data packs tab. Data packs belong to a world, so it shows
/// those of one world at a time, the one played last first.
class DataPacksSection extends StatefulWidget {
  const DataPacksSection({
    super.key,
    required this.instance,
    required this.repository,
  });
  final McInstance instance;
  final MinecraftLauncherRepository repository;

  @override
  State<DataPacksSection> createState() => _DataPacksSectionState();
}

class _DataPacksSectionState extends State<DataPacksSection> {
  late final Stream<List<McInstalledMod>> _inInstance = widget.repository
      .watchInstalledContent(widget.instance.id, kind: 'datapack');
  List<McWorldInfo>? _worlds;
  McWorldInfo? _world;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final worlds = await WorldReader.listWorlds(
        widget.instance.id,
        withSize: false,
      );
      final never = DateTime.fromMillisecondsSinceEpoch(0);
      worlds.sort(
        (a, b) => (b.lastPlayed ?? never).compareTo(a.lastPlayed ?? never),
      );
      if (!mounted) return;
      setState(() {
        _worlds = worlds;
        _world = worlds.firstOrNull;
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final worlds = _worlds;
    final world = _world;
    if (_error != null) {
      return LumaEmptyState(
        icon: Icons.error_outline_rounded,
        title: t.mcLauncherCouldNotReadWorlds,
        subtitle: _error,
      );
    }
    if (worlds == null) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2.4));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (world == null)
          Padding(
            padding: const EdgeInsets.only(top: 40),
            child: LumaEmptyState(
              icon: Icons.public_off_rounded,
              title: t.mcLauncherNoWorlds,
              subtitle: t.mcWorldDataPacksNeedWorld,
            ),
          )
        else ...[
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final each in worlds)
                McChip(
                  label: each.name,
                  selected: each.folderName == world.folderName,
                  onTap: () => setState(() => _world = each),
                ),
            ],
          ),
          const SizedBox(height: 16),
          WorldDataPacksPanel(
            key: ValueKey(world.folderName),
            instance: widget.instance,
            repository: widget.repository,
            world: world,
          ),
        ],
        // A modpack can bring data packs that a mod of its own hands out to
        // every world. Those stay in the instance's folder.
        StreamBuilder<List<McInstalledMod>>(
          stream: _inInstance,
          builder: (context, snapshot) => (snapshot.data ?? const []).isEmpty
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(top: 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      McSectionTitle(t.mcWorldDataPacksInstance),
                      const SizedBox(height: 12),
                      ContentSection(
                        instance: widget.instance,
                        repository: widget.repository,
                        fixedKind: 'datapack',
                        canAdd: false,
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

/// The data packs of one world: browse for more, add a zip, switch them on
/// and off, take them out.
class WorldDataPacksPanel extends StatefulWidget {
  const WorldDataPacksPanel({
    super.key,
    required this.instance,
    required this.repository,
    required this.world,
  });
  final McInstance instance;
  final MinecraftLauncherRepository repository;
  final McWorldInfo world;

  @override
  State<WorldDataPacksPanel> createState() => _WorldDataPacksPanelState();
}

class _WorldDataPacksPanelState extends State<WorldDataPacksPanel> {
  late final _packs = WorldDataPacks(
    widget.instance.id,
    widget.world.folderName,
  );
  List<WorldDataPack>? _list;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await _packs.list();
      if (!mounted) return;
      setState(() {
        _list = list;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _browse() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: RouteSettings(
          arguments: LauncherRouteInfo(
            title: L.of(context).mcWorldBrowseDataPacks,
          ),
        ),
        builder: (_) => BrowseContentPage(
          instance: widget.instance,
          repository: widget.repository,
          world: widget.world,
        ),
      ),
    );
    if (mounted) await _load();
  }

  /// Windows keeps the packs of an open world locked, which [change] then
  /// fails on.
  Future<void> _change(Future<void> Function() change) async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await change();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    }
    if (!mounted) return;
    await _load();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _pickFiles() async {
    final t = L.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['zip'],
      allowMultiple: true,
    );
    if (result == null || !mounted) return;
    await _change(() async {
      final outcome = await _packs.addFiles([
        for (final path in result.paths.nonNulls) File(path),
      ]);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            [
              if (outcome.added > 0) t.mcContentFilesAdded(outcome.added),
              if (outcome.rejected.isNotEmpty)
                t.mcWorldDataPackRejected(outcome.rejected.join(', ')),
            ].join(' '),
          ),
        ),
      );
    });
  }

  Future<void> _delete(WorldDataPack pack) async {
    final t = L.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.mcWorldDataPackRemoveTitle(pack.name)),
        content: Text(t.mcWorldDataPackRemoveBody(widget.world.name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(t.commonCancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(t.commonRemove),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) await _change(() => _packs.delete(pack));
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final list = _list;
    if (_error != null) {
      return LumaEmptyState(
        icon: Icons.error_outline_rounded,
        title: t.mcLauncherCouldNotReadWorlds,
        subtitle: _error,
      );
    }
    if (list == null) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2.4));
    }
    final buttons = McButtonWrap(
      children: [
        LumaGhostButton(
          label: t.mcContentFromFile,
          icon: Icons.upload_file_rounded,
          onTap: _busy ? null : _pickFiles,
        ),
        McBrandButton(
          label: t.mcWorldBrowseDataPacks,
          icon: Icons.travel_explore_rounded,
          onTap: _browse,
        ),
      ],
    );
    final heading = Text(
      t.mcWorldDataPacksReopen,
      style: TextStyle(color: luma.textMuted, fontSize: 12.5),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) => constraints.maxWidth < 640
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [heading, const SizedBox(height: 10), buttons],
                )
              : Row(
                  children: [
                    Expanded(child: heading),
                    const SizedBox(width: 12),
                    buttons,
                  ],
                ),
        ),
        const SizedBox(height: 12),
        if (list.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 28),
            child: LumaEmptyState(
              icon: Icons.data_object_rounded,
              title: t.mcWorldNoDataPacks,
              subtitle: t.mcWorldNoDataPacksHint,
            ),
          )
        else
          Container(
            decoration: BoxDecoration(
              color: luma.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: luma.border.withValues(alpha: 0.6)),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final (i, pack) in list.indexed)
                  _row(luma, t, pack, first: i == 0),
              ],
            ),
          ),
      ],
    );
  }

  Widget _row(
    LumaPalette luma,
    L t,
    WorldDataPack pack, {
    required bool first,
  }) {
    final brand = launcherBrand(luma);
    final details = [
      if (pack.title != null) pack.fileName,
      if (pack.offInGame) t.mcWorldDataPackOffInGame,
    ].join('  •  ');
    return Container(
      key: ValueKey(pack.fileName),
      padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
      decoration: BoxDecoration(
        border: first
            ? null
            : Border(
                top: BorderSide(color: luma.border.withValues(alpha: 0.6)),
              ),
      ),
      child: Row(
        children: [
          Opacity(
            opacity: pack.enabled ? 1 : 0.45,
            child: ModrinthThumb(
              url: pack.iconUrl,
              kind: 'datapack',
              size: 36,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  pack.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: pack.enabled ? luma.textPrimary : luma.textMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (details.isNotEmpty)
                  Text(
                    details,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: luma.textMuted, fontSize: 12),
                  ),
              ],
            ),
          ),
          if (!pack.isFolder)
            Switch(
              activeTrackColor: brand.fill,
              activeThumbColor: brand.onFill,
              value: pack.enabled,
              onChanged: _busy
                  ? null
                  : (on) => _change(() => _packs.setEnabled(pack, on)),
            ),
          IconButton(
            tooltip: t.commonRemove,
            icon: Icon(Icons.delete_outline_rounded, color: luma.textMuted),
            onPressed: _busy ? null : () => _delete(pack),
          ),
        ],
      ),
    );
  }
}
