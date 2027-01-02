import 'dart:io';

import 'package:flutter/material.dart';

import '../../../../../app/smooth_scroll.dart';
import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/minecraft_launcher_database.dart';
import '../logic/launcher_prefs.dart';
import '../logic/library_view.dart';
import '../logic/mc_paths.dart';
import '../minecraft_launcher_repository.dart';
import '../minecraft_launcher_scope.dart';
import 'bedrock_section.dart';
import 'home_discover_section.dart';
import 'instance_card.dart';
import 'jump_in_section.dart';
import 'launcher_kit.dart';
import 'playing_as_panel.dart';

/// The Versions tab: "Jump in" with what was played last, Bedrock Edition,
/// then every instance as a searchable, sortable, groupable grid, and on wide
/// windows a "Playing as" column.
class LauncherLibraryPage extends StatefulWidget {
  const LauncherLibraryPage({super.key});

  @override
  State<LauncherLibraryPage> createState() => _LauncherLibraryPageState();
}

class _LauncherLibraryPageState extends State<LauncherLibraryPage> {
  final _search = TextEditingController();
  late final Stream<List<McInstance>> _instances = MinecraftLauncherScope.of(
    context,
  ).watchInstances();
  final _prefs = LauncherPrefsStore.instance;
  LibrarySort get _sort => _prefs.value.sort;
  LibraryGroup get _group => _prefs.value.group;

  static const _panelBreakpoint = 1100.0;

  @override
  void initState() {
    super.initState();
    _prefs.load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repository = MinecraftLauncherScope.of(context);
    return StreamData<List<McInstance>>(
      stream: _instances,
      builder: (context, instances) => ListenableBuilder(
        listenable: _prefs,
        builder: (context, _) => LayoutBuilder(
          builder: (context, constraints) {
            final showPanel = constraints.maxWidth >= _panelBreakpoint;
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _scroll(context, repository, instances)),
                if (showPanel)
                  PlayingAsPanel(instances: instances, repository: repository),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _scroll(
    BuildContext context,
    MinecraftLauncherRepository repository,
    List<McInstance> instances,
  ) {
    final t = L.of(context);
    final luma = context.luma;
    final visible = sortAndFilterInstances(
      instances,
      query: _search.text,
      sort: _sort,
    );
    final groups = groupInstances(visible, _group);
    const gridDelegate = SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: 190,
      mainAxisSpacing: 14,
      crossAxisSpacing: 14,
      childAspectRatio: 0.74,
    );

    return SmoothScroll(
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
            sliver: SliverToBoxAdapter(
              child: JumpInSection(
                instances: instances,
                repository: repository,
              ),
            ),
          ),
          const SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: 24),
            sliver: SliverToBoxAdapter(child: BedrockSection()),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  McSectionTitle(t.minecraftLauncherTabLibrary),
                  const SizedBox(height: 12),
                  _toolbar(context, repository),
                  const SizedBox(height: 10),
                  _filters(context),
                ],
              ),
            ),
          ),
          if (instances.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: 40),
                child: LumaEmptyState(
                  icon: Icons.videogame_asset_outlined,
                  title: t.mcLauncherNoInstances,
                  subtitle: t.mcLauncherNoInstancesSubtitle,
                ),
              ),
            )
          else if (visible.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: 40),
                child: LumaEmptyState(
                  icon: Icons.search_off_rounded,
                  title: t.mcLauncherNoInstancesMatch,
                ),
              ),
            )
          else
            for (final group in groups) ...[
              if (_group != LibraryGroup.none)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(24, 10, 24, 10),
                  sliver: SliverToBoxAdapter(
                    child: Row(
                      children: [
                        Text(
                          group.label.isEmpty
                              ? t.mcLauncherNoGroup
                              : group.label,
                          style: TextStyle(
                            color: luma.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${group.instances.length}',
                          style: TextStyle(color: luma.textMuted, fontSize: 13),
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: Divider(color: luma.border, height: 1)),
                      ],
                    ),
                  ),
                ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 14),
                sliver: SliverGrid(
                  gridDelegate: gridDelegate,
                  delegate: SliverChildBuilderDelegate(
                    (context, i) => LibraryInstanceCard(
                      key: ValueKey(group.instances[i].id),
                      instance: group.instances[i],
                      repository: repository,
                    ),
                    childCount: group.instances.length,
                  ),
                ),
              ),
            ],
          if (_search.text.trim().isEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
              sliver: SliverToBoxAdapter(
                child: HomeDiscoverSection(repository: repository),
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }

  Widget _toolbar(
    BuildContext context,
    MinecraftLauncherRepository repository,
  ) {
    final t = L.of(context);
    final luma = context.luma;
    final nav = LauncherNav.maybeOf(context);
    final radius = BorderRadius.circular(12);
    final field = SizedBox(
      height: 40,
      child: TextField(
        controller: _search,
        onChanged: (_) => setState(() {}),
        style: TextStyle(color: luma.textPrimary, fontSize: 14),
        decoration: InputDecoration(
          hintText: t.commonSearch,
          prefixIcon: Icon(
            Icons.search_rounded,
            color: luma.textMuted,
            size: 20,
          ),
          suffixIcon: _search.text.isEmpty
              ? null
              : IconButton(
                  icon: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: luma.textMuted,
                  ),
                  onPressed: () => setState(_search.clear),
                ),
          filled: true,
          fillColor: luma.surface,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 10),
          border: OutlineInputBorder(
            borderRadius: radius,
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: radius,
            borderSide: BorderSide(color: luma.border.withValues(alpha: 0.6)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: radius,
            borderSide: BorderSide(color: launcherBrand(luma).fill),
          ),
        ),
      ),
    );
    final buttons = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _ToolbarButton(
          icon: Icons.upload_file_rounded,
          label: t.commonImport,
          onTap: () => importInstanceFile(context, repository),
        ),
        const SizedBox(width: 8),
        McBrandButton(
          label: t.mcLauncherNewInstance,
          icon: Icons.add_rounded,
          onTap: () => nav?.newInstance(),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 620) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              field,
              const SizedBox(height: 10),
              Align(alignment: Alignment.centerRight, child: buttons),
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: field),
            const SizedBox(width: 10),
            buttons,
          ],
        );
      },
    );
  }

  Widget _filters(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    return Row(
      children: [
        _ChoiceChip<LibrarySort>(
          icon: Icons.swap_vert_rounded,
          value: _sort,
          values: LibrarySort.values,
          label: (value) => _sortLabel(t, value),
          onChanged: (value) => _prefs.save(_prefs.value.copyWith(sort: value)),
        ),
        const SizedBox(width: 8),
        _ChoiceChip<LibraryGroup>(
          icon: Icons.grid_view_rounded,
          value: _group,
          values: LibraryGroup.values,
          label: (value) => _groupLabel(t, value),
          onChanged: (value) =>
              _prefs.save(_prefs.value.copyWith(group: value)),
        ),
        const Spacer(),
        IconButton(
          tooltip: t.mcLauncherOpenFolder,
          icon: Icon(
            Icons.folder_open_rounded,
            color: luma.textSecondary,
            size: 20,
          ),
          onPressed: () async {
            final dir = await McPaths.instancesRoot();
            await Process.run('explorer', [dir.path]);
          },
        ),
      ],
    );
  }

  static String _sortLabel(L t, LibrarySort sort) => switch (sort) {
    LibrarySort.name => t.mcLauncherSortName,
    LibrarySort.lastPlayed => t.mcLauncherSortLastPlayed,
    LibrarySort.playtime => t.mcLauncherPlaytime,
    LibrarySort.dateCreated => t.mcLauncherSortDateCreated,
    LibrarySort.gameVersion => t.mcLauncherSortGameVersion,
  };

  static String _groupLabel(L t, LibraryGroup group) => switch (group) {
    LibraryGroup.none => t.mcLauncherGroupNone,
    LibraryGroup.custom => t.mcLauncherGroupLabel,
    LibraryGroup.loader => t.mcLauncherGroupLoader,
    LibraryGroup.gameVersion => t.mcLauncherSortGameVersion,
  };
}

class _ToolbarButton extends StatefulWidget {
  const _ToolbarButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  State<_ToolbarButton> createState() => _ToolbarButtonState();
}

class _ToolbarButtonState extends State<_ToolbarButton> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: _hovering ? luma.surfaceHover : luma.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: luma.border.withValues(alpha: 0.6)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(widget.icon, size: 18, color: luma.textSecondary),
              const SizedBox(width: 6),
              Text(
                widget.label,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A dropdown drawn as a pill ("⇅ Last played ▾"), like Modrinth's library
/// sort and group pickers.
class _ChoiceChip<T> extends StatelessWidget {
  const _ChoiceChip({
    required this.icon,
    required this.value,
    required this.values,
    required this.label,
    required this.onChanged,
  });

  final IconData icon;
  final T value;
  final List<T> values;
  final String Function(T) label;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Material(
      color: luma.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: luma.border.withValues(alpha: 0.6)),
      ),
      clipBehavior: Clip.antiAlias,
      child: PopupMenuButton<T>(
        tooltip: '',
        color: luma.surface,
        position: PopupMenuPosition.under,
        initialValue: value,
        onSelected: onChanged,
        itemBuilder: (context) => [
          for (final option in values)
            PopupMenuItem(
              value: option,
              child: Row(
                children: [
                  SizedBox(
                    width: 24,
                    child: option == value
                        ? Icon(
                            Icons.check_rounded,
                            size: 18,
                            color: launcherBrand(luma).fill,
                          )
                        : null,
                  ),
                  Text(label(option)),
                ],
              ),
            ),
        ],
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 13),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 17, color: luma.textSecondary),
              const SizedBox(width: 8),
              Text(
                label(value),
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.expand_more_rounded, size: 18, color: luma.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}
