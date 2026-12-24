import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/minecraft_launcher_database.dart';
import '../logic/active_launch_registry.dart';
import '../logic/jump_in.dart';
import '../logic/library_view.dart';
import '../logic/mc_paths.dart';
import '../logic/quick_play.dart';
import '../logic/server_pinger.dart';
import '../minecraft_launcher_repository.dart';
import 'instance_actions.dart';
import 'launcher_kit.dart';
import 'modrinth_ui.dart';
import 'world_settings_page.dart';

/// The home page's "Jump in" row: instances, worlds and servers played
/// most recently, each one click from being back in the game. Hidden while
/// there is nothing to show.
class JumpInSection extends StatefulWidget {
  const JumpInSection({
    super.key,
    required this.instances,
    required this.repository,
  });

  final List<McInstance> instances;
  final MinecraftLauncherRepository repository;

  @override
  State<JumpInSection> createState() => _JumpInSectionState();
}

class _JumpInSectionState extends State<JumpInSection> {
  List<JumpInEntry> _entries = const [];
  bool _collapsed = false;
  int _loadToken = 0;
  int _running = 0;

  @override
  void initState() {
    super.initState();
    _running = ActiveLaunchRegistry.instance.runningIds.length;
    ActiveLaunchRegistry.instance.addListener(_onLaunchesChanged);
    _load();
  }

  @override
  void didUpdateWidget(JumpInSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_signature(oldWidget.instances) != _signature(widget.instances)) {
      _load();
    }
  }

  @override
  void dispose() {
    ActiveLaunchRegistry.instance.removeListener(_onLaunchesChanged);
    super.dispose();
  }

  static String _signature(List<McInstance> instances) => [
    for (final i in instances)
      '${i.id}:${i.name}:${i.lastPlayedAt?.millisecondsSinceEpoch}:${i.iconPath}',
  ].join('|');

  /// A game closing is when its worlds' `level.dat` gets its new
  /// last-played time, so that is when the row is read again.
  void _onLaunchesChanged() {
    final running = ActiveLaunchRegistry.instance.runningIds.length;
    if (running < _running) _load();
    _running = running;
  }

  Future<void> _load() async {
    if (!mounted) return;
    final token = ++_loadToken;
    try {
      final entries = await JumpIn.load(widget.instances);
      if (!mounted || token != _loadToken) return;
      setState(() => _entries = entries);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (_entries.isEmpty) return const SizedBox.shrink();
    final t = L.of(context);
    final luma = context.luma;
    return Padding(
      padding: const EdgeInsets.only(bottom: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          McSectionTitle(
            t.mcLauncherJumpIn,
            trailing: IconButton(
              tooltip: _collapsed
                  ? t.mcLauncherShowSection
                  : t.mcLauncherHideSection,
              onPressed: () => setState(() => _collapsed = !_collapsed),
              icon: AnimatedRotation(
                turns: _collapsed ? 0.5 : 0,
                duration: const Duration(milliseconds: 160),
                child: Icon(
                  Icons.expand_less_rounded,
                  color: luma.textSecondary,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          AnimatedSize(
            duration: const Duration(milliseconds: 180),
            alignment: Alignment.topCenter,
            child: _collapsed
                ? const SizedBox(width: double.infinity)
                : LayoutBuilder(
                    builder: (context, constraints) {
                      const gap = 12.0;
                      final columns = constraints.maxWidth >= 860 ? 2 : 1;
                      final width =
                          (constraints.maxWidth - gap * (columns - 1)) /
                          columns;
                      return Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: [
                          for (final entry in _entries)
                            SizedBox(
                              width: width,
                              child: _JumpInCard(
                                key: ValueKey(entry.id),
                                entry: entry,
                                repository: widget.repository,
                                onWorldClosed: _load,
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
  }
}

class _JumpInCard extends StatefulWidget {
  const _JumpInCard({
    super.key,
    required this.entry,
    required this.repository,
    required this.onWorldClosed,
  });
  final JumpInEntry entry;
  final MinecraftLauncherRepository repository;

  /// Called after the page of a world, where it can be renamed or deleted.
  final VoidCallback onWorldClosed;

  @override
  State<_JumpInCard> createState() => _JumpInCardState();
}

class _JumpInCardState extends State<_JumpInCard> {
  Future<McServerStatus?>? _status;
  bool _hovering = false;

  @override
  void initState() {
    super.initState();
    final server = widget.entry.server;
    if (server != null) _status = ServerPinger.cached(server.address);
  }

  QuickPlayTarget? get _quickPlay => switch (widget.entry.kind) {
    JumpInKind.instance => null,
    JumpInKind.world => QuickPlayWorld(widget.entry.world!.folderName),
    JumpInKind.server => QuickPlayServer(widget.entry.server!.address),
  };

  /// A world opens its own page, anything else that of its instance.
  Future<void> _open() async {
    final entry = widget.entry;
    if (entry.kind != JumpInKind.world) {
      return openInstancePage(context, entry.instance);
    }
    final closed = widget.onWorldClosed;
    await openWorldSettings(
      context,
      instance: entry.instance,
      repository: widget.repository,
      world: entry.world!,
    );
    closed();
  }

  Future<void> _openFolder() async {
    final entry = widget.entry;
    if (entry.kind != JumpInKind.world) {
      return openInstanceFolder(context, entry.instance);
    }
    final saves = await McPaths.instanceSubDir(entry.instance.id, 'saves');
    await Process.run('explorer', [
      '${saves.path}${Platform.pathSeparator}${entry.world!.folderName}',
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final entry = widget.entry;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        onTap: _open,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          height: 76,
          padding: const EdgeInsets.only(left: 12, right: 6),
          decoration: BoxDecoration(
            color: _hovering ? luma.surfaceHover : luma.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: luma.border.withValues(alpha: 0.6)),
          ),
          child: FutureBuilder<McServerStatus?>(
            future: _status,
            builder: (context, snapshot) {
              final status = snapshot.data;
              final pinged = snapshot.connectionState == ConnectionState.done;
              return LayoutBuilder(
                builder: (context, constraints) {
                  final roomy = constraints.maxWidth >= 480;
                  final middle = _middleText(status);
                  return Row(
                    children: [
                      _icon(status),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 5,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _titleLine(luma, t, status, pinged),
                            const SizedBox(height: 4),
                            _subtitleLine(luma, t),
                          ],
                        ),
                      ),
                      if (roomy && middle != null)
                        Expanded(
                          flex: 4,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Text(
                              middle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: luma.textMuted,
                                fontSize: 12.5,
                                fontFamily: 'monospace',
                                height: 1.3,
                              ),
                            ),
                          ),
                        ),
                      McInstancePlayButton(
                        instance: entry.instance,
                        repository: widget.repository,
                        quickPlay: _quickPlay,
                      ),
                      _menu(luma, t),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _icon(McServerStatus? status) {
    final entry = widget.entry;
    switch (entry.kind) {
      case JumpInKind.instance:
        return McInstanceIcon(instance: entry.instance, size: 48, radius: 12);
      case JumpInKind.world:
        final path = entry.world!.iconPath;
        return McSquareImage(
          size: 48,
          radius: 12,
          seed: entry.id,
          file: path == null ? null : File(path),
          fallbackIcon: Icons.public_rounded,
        );
      case JumpInKind.server:
        return McSquareImage(
          size: 48,
          radius: 12,
          seed: entry.id,
          bytes: status?.favicon ?? entry.server!.icon,
          fallbackIcon: Icons.dns_rounded,
        );
    }
  }

  String? _middleText(McServerStatus? status) {
    final entry = widget.entry;
    return switch (entry.kind) {
      JumpInKind.instance => null,
      JumpInKind.world => entry.world!.gameModeLabel,
      JumpInKind.server =>
        status == null ? null : (status.motd.isEmpty ? null : status.motd),
    };
  }

  Widget _titleLine(
    LumaPalette luma,
    L t,
    McServerStatus? status,
    bool pinged,
  ) {
    final entry = widget.entry;
    final title = Text(
      entry.title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: luma.textPrimary,
        fontSize: 15,
        fontWeight: FontWeight.w700,
      ),
    );
    if (entry.kind != JumpInKind.server || !pinged) return title;
    final online = status?.online;
    final brand = launcherBrand(luma);
    return Row(
      children: [
        Flexible(child: title),
        const SizedBox(width: 8),
        Icon(
          status == null
              ? Icons.signal_cellular_off_rounded
              : Icons.signal_cellular_alt_rounded,
          size: 14,
          color: status == null ? luma.textMuted : brand.fill,
        ),
        const SizedBox(width: 4),
        Text(
          status == null
              ? t.mcLauncherServerOffline
              : online == null
              ? t.mcLauncherServerOnline
              : t.mcLauncherPlayersOnline(online),
          style: TextStyle(color: luma.textMuted, fontSize: 12),
        ),
      ],
    );
  }

  Widget _subtitleLine(LumaPalette luma, L t) {
    final entry = widget.entry;
    final time = entry.lastPlayed == null
        ? null
        : relativeTime(t, entry.lastPlayed);
    final style = TextStyle(color: luma.textMuted, fontSize: 12.5);
    if (entry.kind == JumpInKind.instance) {
      return Text(
        [instanceSubtitle(entry.instance), ?time].join('  •  '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }
    return Row(
      children: [
        McInstanceIcon(instance: entry.instance, size: 16, radius: 4),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            [entry.instance.name, ?time].join('  •  '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
      ],
    );
  }

  Widget _menu(LumaPalette luma, L t) {
    return PopupMenuButton<String>(
      tooltip: t.commonMore,
      color: luma.surface,
      icon: Icon(Icons.more_vert_rounded, color: luma.textSecondary, size: 20),
      onSelected: (value) {
        switch (value) {
          case 'world':
            unawaited(_open());
          case 'open':
            openInstancePage(context, widget.entry.instance);
          case 'folder':
            unawaited(_openFolder());
        }
      },
      itemBuilder: (context) => [
        if (widget.entry.kind == JumpInKind.world)
          PopupMenuItem(
            value: 'world',
            child: LauncherMenuRow(
              icon: Icons.map_outlined,
              label: t.mcWorldManage,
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
      ],
    );
  }
}
