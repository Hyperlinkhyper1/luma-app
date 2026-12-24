import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../../../../app/smooth_scroll.dart';
import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/minecraft_launcher_database.dart';
import '../logic/active_launch_registry.dart';
import '../logic/quick_play.dart';
import '../logic/world_level.dart';
import '../logic/world_reader.dart';
import '../minecraft_launcher_repository.dart';
import 'launcher_kit.dart';
import 'world_actions.dart';
import 'world_data_packs_section.dart';
import 'world_manage_section.dart';
import 'world_map_view.dart';

/// Opens the page of one world inside the launcher, under its top bar.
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

/// One world: its map, its settings, and the data packs in it.
class WorldSettingsPage extends StatefulWidget {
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
  State<WorldSettingsPage> createState() => _WorldSettingsPageState();
}

class _WorldSettingsPageState extends State<WorldSettingsPage> {
  late McWorldInfo _world = widget.world;
  WorldLevel? _level;
  int _tab = 0;
  bool _busy = false;
  late bool _running;

  @override
  void initState() {
    super.initState();
    final launches = ActiveLaunchRegistry.instance;
    _running = launches.isRunning(widget.instance.id);
    launches.addListener(_onLaunchesChanged);
    unawaited(_load());
  }

  @override
  void dispose() {
    ActiveLaunchRegistry.instance.removeListener(_onLaunchesChanged);
    super.dispose();
  }

  /// Playing moves the player and changes the settings.
  void _onLaunchesChanged() {
    final running = ActiveLaunchRegistry.instance.isRunning(widget.instance.id);
    if (_running && !running) unawaited(_load());
    _running = running;
  }

  Future<void> _load() async {
    unawaited(() async {
      final world = await WorldReader.readWorld(
        widget.instance.id,
        widget.world.folderName,
      );
      if (mounted && world != null) setState(() => _world = world);
    }());
    WorldLevel? level;
    try {
      final file = await WorldLevelFile.of(
        widget.instance.id,
        widget.world.folderName,
      );
      level = await file.read();
    } catch (e) {
      debugPrint('World settings unavailable: $e');
    }
    if (mounted && level != null) setState(() => _level = level);
  }

  Future<void> _change(Future<void> Function(WorldLevelFile) change) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await change(
        await WorldLevelFile.of(widget.instance.id, _world.folderName),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    }
    if (!mounted) return;
    await _load();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _act(WorldAction action) async {
    final done = await runWorldAction(
      context,
      widget.instance.id,
      _world,
      action,
    );
    if (!done || !mounted) return;
    if (action == WorldAction.delete || action == WorldAction.duplicate) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Padding(
        padding: const EdgeInsets.fromLTRB(28, 12, 28, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(context, t),
            const SizedBox(height: 16),
            LumaSegmentedTabs(
              tabs: [
                t.mcWorldTabMap,
                t.mcWorldTabManage,
                t.mcLauncherKindDatapacks,
              ],
              selectedIndex: _tab,
              onSelect: (tab) => setState(() => _tab = tab),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: Stack(
                children: [
                  // Stays alive, so coming back to it keeps the view.
                  Offstage(
                    offstage: _tab != 0,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 24),
                      child: WorldMapView(
                        instance: widget.instance,
                        world: _world,
                        level: _level,
                      ),
                    ),
                  ),
                  if (_tab == 1)
                    _scrolling(
                      WorldManageSection(
                        world: _world,
                        level: _level,
                        onChange: _busy ? null : _change,
                        onAction: _act,
                      ),
                    ),
                  if (_tab == 2)
                    _scrolling(
                      WorldDataPacksPanel(
                        instance: widget.instance,
                        repository: widget.repository,
                        world: _world,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _scrolling(Widget child) => SmoothScroll(
    child: ListView(
      padding: const EdgeInsets.only(bottom: 28),
      children: [child],
    ),
  );

  Widget _header(BuildContext context, L t) {
    final luma = context.luma;
    final icon = _world.iconPath;
    return Row(
      children: [
        McSquareImage(
          size: 56,
          seed: _world.folderName,
          fallbackIcon: Icons.public_rounded,
          file: icon == null ? null : File(icon),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _world.name,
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
                  widget.instance.name,
                  _world.gameModeLabel,
                  ?_world.versionName,
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: luma.textSecondary, fontSize: 13),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        McInstancePlayButton(
          instance: widget.instance,
          repository: widget.repository,
          quickPlay: QuickPlayWorld(_world.folderName),
        ),
      ],
    );
  }
}
