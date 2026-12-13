import 'dart:io';

import 'package:flutter/material.dart';

import '../../../../app/widgets.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../theme/luma_theme.dart';
import 'data/minecraft_launcher_database.dart';
import 'logic/active_launch_registry.dart';
import 'minecraft_launcher_scope.dart';
import 'ui/accounts_tab.dart';
import 'ui/browse_content_tab.dart';
import 'ui/create_instance_wizard.dart';
import 'ui/global_search_page.dart';
import 'ui/home_page.dart';
import 'ui/launcher_kit.dart';
import 'ui/servers_tab.dart';
import 'ui/settings_tab.dart';
import 'ui/skins_page.dart';

/// Root of the Minecraft Launcher plugin, laid out like the Modrinth app: an
/// icon rail (pages, then the instances played last, then New instance and
/// Settings), a top bar with Back, the page name and what is running, and
/// a navigator under both so instance and project pages open in place.
///
/// [navigatorKey] is how luma's shell reaches that navigator for the system
/// Back button; it is per tab, so each tab keeps its own page stack.
class MinecraftLauncherPage extends StatefulWidget {
  const MinecraftLauncherPage({super.key, this.navigatorKey});

  final GlobalKey<NavigatorState>? navigatorKey;

  @override
  State<MinecraftLauncherPage> createState() => _MinecraftLauncherPageState();
}

class _MinecraftLauncherPageState extends State<MinecraftLauncherPage> {
  late final GlobalKey<NavigatorState> _navigatorKey =
      widget.navigatorKey ?? GlobalKey<NavigatorState>();
  final _section = ValueNotifier(LauncherSection.home);
  final _stack = _RouteStack();
  late final Stream<List<McInstance>> _railInstances =
      MinecraftLauncherScope.of(context).watchInstances();
  late final Stream<List<McInstance>> _pillInstances =
      MinecraftLauncherScope.of(context).watchInstances();

  @override
  void dispose() {
    _section.dispose();
    _stack.dispose();
    super.dispose();
  }

  void _openSection(LauncherSection section) {
    _navigatorKey.currentState?.popUntil((route) => route.isFirst);
    _section.value = section;
  }

  void _push(Widget page, String title) {
    _navigatorKey.currentState?.push(
      MaterialPageRoute<void>(
        settings: RouteSettings(arguments: LauncherRouteInfo(title: title)),
        builder: (_) => page,
      ),
    );
  }

  void _newInstance() =>
      _push(const CreateInstanceWizard(), L.of(context).mcLauncherNewInstance);

  void _openInstance(McInstance instance) {
    final navigator = _navigatorKey.currentState;
    if (navigator == null) return;
    navigator.popUntil((route) => route.isFirst);
    openInstancePage(navigator.context, instance);
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    if (!Platform.isWindows) {
      return Center(
        child: LumaEmptyState(
          icon: Icons.videogame_asset_off_outlined,
          title: t.minecraftLauncherNotWindowsTitle,
          subtitle: t.minecraftLauncherNotWindowsSubtitle,
        ),
      );
    }

    final luma = context.luma;
    return LauncherNav(
      openSection: _openSection,
      newInstance: _newInstance,
      child: ColoredBox(
        color: luma.background,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _LauncherRail(
              key: const ValueKey('minecraft-launcher-rail'),
              section: _section,
              stack: _stack,
              instances: _railInstances,
              onSection: _openSection,
              onNewInstance: _newInstance,
              onOpenInstance: _openInstance,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _LauncherTopBar(
                    key: const ValueKey('minecraft-launcher-top-bar'),
                    section: _section,
                    stack: _stack,
                    instances: _pillInstances,
                    onBack: () => _navigatorKey.currentState?.maybePop(),
                    onSearch: () =>
                        _push(const GlobalSearchPage(), t.commonSearch),
                  ),
                  Expanded(
                    child: Navigator(
                      key: _navigatorKey,
                      observers: [_stack],
                      onGenerateRoute: (_) => MaterialPageRoute<void>(
                        builder: (_) => _SectionHost(section: _section),
                      ),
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
}

String _sectionLabel(L t, LauncherSection section) => switch (section) {
  LauncherSection.home => t.mcLauncherHome,
  LauncherSection.discover => t.mcLauncherDiscover,
  LauncherSection.skins => t.mcSkinTitle,
  LauncherSection.accounts => t.minecraftLauncherTabAccounts,
  LauncherSection.servers => t.minecraftLauncherTabServers,
  LauncherSection.settings => t.minecraftLauncherTabSettings,
};

/// Follows the page routes on the launcher's navigator so the rail and top
/// bar can show where the user is. Listeners hear about a change after the
/// frame it happened in, since pushes can land in the middle of a build.
class _RouteStack extends NavigatorObserver with ChangeNotifier {
  final List<Route<dynamic>> _routes = [];
  bool _notifyScheduled = false;
  bool _disposed = false;

  bool get canPop => _routes.length > 1;

  List<LauncherRouteInfo> get trail => [
    for (final route in _routes)
      if (route.settings.arguments case final LauncherRouteInfo info) info,
  ];

  String? get viewedInstanceId {
    for (final info in trail.reversed) {
      if (info.instanceId != null) return info.instanceId;
    }
    return null;
  }

  void _changed() {
    if (_notifyScheduled || _disposed) return;
    _notifyScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _notifyScheduled = false;
      if (!_disposed) notifyListeners();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is! PageRoute) return;
    _routes.add(route);
    _changed();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_routes.remove(route)) _changed();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_routes.remove(route)) _changed();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final index = oldRoute == null ? -1 : _routes.indexOf(oldRoute);
    if (index >= 0) {
      if (newRoute is PageRoute) {
        _routes[index] = newRoute;
      } else {
        _routes.removeAt(index);
      }
    } else if (newRoute is PageRoute) {
      _routes.add(newRoute);
    }
    _changed();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// The first route: every section, built the first time it is opened and
/// then kept, so switching back does not lose a search or a scroll.
class _SectionHost extends StatefulWidget {
  const _SectionHost({required this.section});
  final ValueNotifier<LauncherSection> section;

  @override
  State<_SectionHost> createState() => _SectionHostState();
}

class _SectionHostState extends State<_SectionHost> {
  final _visited = <LauncherSection>{};

  Widget _build(LauncherSection section) {
    if (!_visited.contains(section)) return const SizedBox.shrink();
    return switch (section) {
      LauncherSection.home => const LauncherHomePage(),
      LauncherSection.discover => BrowseContentPage(
        instance: null,
        repository: MinecraftLauncherScope.of(context),
      ),
      LauncherSection.skins => const SkinsPage(),
      LauncherSection.accounts => const AccountsTab(),
      LauncherSection.servers => const ServersTab(),
      LauncherSection.settings => const SettingsTab(),
    };
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: widget.section,
      builder: (context, current, _) {
        _visited.add(current);
        return IndexedStack(
          index: current.index,
          sizing: StackFit.expand,
          children: [for (final s in LauncherSection.values) _build(s)],
        );
      },
    );
  }
}

class _LauncherRail extends StatelessWidget {
  const _LauncherRail({
    super.key,
    required this.section,
    required this.stack,
    required this.instances,
    required this.onSection,
    required this.onNewInstance,
    required this.onOpenInstance,
  });

  final ValueNotifier<LauncherSection> section;
  final _RouteStack stack;
  final Stream<List<McInstance>> instances;
  final void Function(LauncherSection) onSection;
  final VoidCallback onNewInstance;
  final void Function(McInstance) onOpenInstance;

  static const _maxRecent = 8;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return Container(
      width: 68,
      decoration: BoxDecoration(
        color: Color.lerp(luma.background, luma.rail, 0.6),
        border: Border(right: BorderSide(color: luma.border)),
      ),
      child: ListenableBuilder(
        listenable: Listenable.merge([
          section,
          stack,
          ActiveLaunchRegistry.instance,
        ]),
        builder: (context, _) {
          final viewing = stack.viewedInstanceId;
          final onPage = !stack.canPop;
          Widget sectionButton(LauncherSection s, IconData icon) => _RailButton(
            tooltip: _sectionLabel(t, s),
            selected: section.value == s && (onPage || viewing == null),
            onTap: () => onSection(s),
            child: Icon(icon, size: 22),
          );
          return Column(
            children: [
              const SizedBox(height: 12),
              sectionButton(LauncherSection.home, Icons.play_arrow_outlined),
              sectionButton(LauncherSection.discover, Icons.explore_outlined),
              sectionButton(LauncherSection.skins, Icons.checkroom_rounded),
              sectionButton(
                LauncherSection.accounts,
                Icons.person_outline_rounded,
              ),
              sectionButton(LauncherSection.servers, Icons.dns_outlined),
              const _RailDivider(),
              Expanded(
                child: StreamBuilder<List<McInstance>>(
                  stream: instances,
                  builder: (context, snapshot) {
                    final recent = (snapshot.data ?? const <McInstance>[])
                        .take(_maxRecent)
                        .toList();
                    return SingleChildScrollView(
                      child: Column(
                        children: [
                          for (final instance in recent)
                            _RailButton(
                              tooltip: instance.name,
                              selected: viewing == instance.id,
                              indicator: true,
                              running: ActiveLaunchRegistry.instance.isRunning(
                                instance.id,
                              ),
                              onTap: () => onOpenInstance(instance),
                              child: McInstanceIcon(
                                instance: instance,
                                size: 36,
                                radius: 10,
                              ),
                            ),
                          if (recent.isNotEmpty) const _RailDivider(),
                          _RailButton(
                            tooltip: t.mcLauncherNewInstance,
                            selected: false,
                            onTap: onNewInstance,
                            child: const Icon(Icons.add_rounded, size: 24),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              sectionButton(LauncherSection.settings, Icons.settings_outlined),
              const SizedBox(height: 12),
            ],
          );
        },
      ),
    );
  }
}

class _RailDivider extends StatelessWidget {
  const _RailDivider();

  @override
  Widget build(BuildContext context) => Container(
    width: 32,
    height: 1,
    margin: const EdgeInsets.symmetric(vertical: 10),
    color: context.luma.border,
  );
}

class _RailButton extends StatefulWidget {
  const _RailButton({
    required this.tooltip,
    required this.selected,
    required this.onTap,
    required this.child,
    this.indicator = false,
    this.running = false,
  });

  final String tooltip;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  /// Instance buttons mark the open instance with a bar on the left edge,
  /// the way Modrinth does, instead of filling the button.
  final bool indicator;
  final bool running;

  @override
  State<_RailButton> createState() => _RailButtonState();
}

class _RailButtonState extends State<_RailButton> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final brand = launcherBrand(luma);
    final filled = widget.selected && !widget.indicator;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: SizedBox(
        width: 68,
        height: 46,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (widget.indicator)
              Positioned(
                left: 0,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: 4,
                  height: widget.selected ? 28 : (_hovering ? 12 : 0),
                  decoration: BoxDecoration(
                    color: luma.textPrimary,
                    borderRadius: const BorderRadius.horizontal(
                      right: Radius.circular(4),
                    ),
                  ),
                ),
              ),
            Tooltip(
              message: widget.tooltip,
              waitDuration: const Duration(milliseconds: 300),
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                onEnter: (_) => setState(() => _hovering = true),
                onExit: (_) => setState(() => _hovering = false),
                child: GestureDetector(
                  onTap: widget.onTap,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    width: 46,
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: filled
                          ? brand.fill.withValues(alpha: 0.16)
                          : (_hovering && !widget.indicator
                                ? luma.surfaceHover
                                : Colors.transparent),
                      shape: BoxShape.circle,
                    ),
                    child: IconTheme(
                      data: IconThemeData(
                        color: filled
                            ? brand.fill
                            : (_hovering
                                  ? luma.textPrimary
                                  : luma.textSecondary),
                      ),
                      child: widget.child,
                    ),
                  ),
                ),
              ),
            ),
            if (widget.running)
              Positioned(
                right: 13,
                bottom: 4,
                child: Container(
                  width: 11,
                  height: 11,
                  decoration: BoxDecoration(
                    color: brand.fill,
                    shape: BoxShape.circle,
                    border: Border.all(color: luma.background, width: 2),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _LauncherTopBar extends StatelessWidget {
  const _LauncherTopBar({
    super.key,
    required this.section,
    required this.stack,
    required this.instances,
    required this.onBack,
    required this.onSearch,
  });

  final ValueNotifier<LauncherSection> section;
  final _RouteStack stack;
  final Stream<List<McInstance>> instances;
  final VoidCallback onBack;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return SizedBox(
      height: 56,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: ListenableBuilder(
          listenable: Listenable.merge([section, stack]),
          builder: (context, _) {
            final crumbs = [
              _sectionLabel(t, section.value),
              for (final info in stack.trail) info.title,
            ];
            return Row(
              children: [
                McRoundIconButton(
                  icon: Icons.chevron_left_rounded,
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  onTap: stack.canPop ? onBack : null,
                  size: 32,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Row(
                    children: [
                      for (var i = 0; i < crumbs.length; i++) ...[
                        if (i > 0)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Icon(
                              Icons.chevron_right_rounded,
                              size: 18,
                              color: luma.textMuted,
                            ),
                          ),
                        Flexible(
                          child: Text(
                            crumbs[i],
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: i == crumbs.length - 1
                                  ? luma.textPrimary
                                  : luma.textMuted,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                McRoundIconButton(
                  icon: Icons.search_rounded,
                  tooltip: t.commonSearch,
                  onTap: onSearch,
                  size: 32,
                ),
                const SizedBox(width: 10),
                _RunningPill(instances: instances),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// "No instances running", or how many are, with a menu to stop them.
class _RunningPill extends StatelessWidget {
  const _RunningPill({required this.instances});
  final Stream<List<McInstance>> instances;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final brand = launcherBrand(luma);
    return StreamBuilder<List<McInstance>>(
      stream: instances,
      builder: (context, snapshot) => ListenableBuilder(
        listenable: ActiveLaunchRegistry.instance,
        builder: (context, _) {
          final byId = {
            for (final instance in snapshot.data ?? const <McInstance>[])
              instance.id: instance,
          };
          final running = ActiveLaunchRegistry.instance.runningIds.toList();
          final pill = Container(
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: luma.surface,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: luma.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: running.isEmpty ? luma.textMuted : brand.fill,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  running.isEmpty
                      ? t.mcLauncherNoInstancesRunning
                      : running.length == 1 && byId[running.first] != null
                      ? byId[running.first]!.name
                      : t.mcLauncherInstancesRunning(running.length),
                  style: TextStyle(
                    color: running.isEmpty
                        ? luma.textMuted
                        : luma.textSecondary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (running.isNotEmpty) ...[
                  const SizedBox(width: 4),
                  Icon(
                    Icons.expand_more_rounded,
                    size: 16,
                    color: luma.textMuted,
                  ),
                ],
              ],
            ),
          );
          if (running.isEmpty) return pill;
          return PopupMenuButton<String>(
            tooltip: '',
            color: luma.surface,
            position: PopupMenuPosition.under,
            onSelected: stopInstance,
            itemBuilder: (context) => [
              for (final id in running)
                PopupMenuItem(
                  value: id,
                  child: Row(
                    children: [
                      Icon(Icons.stop_rounded, size: 18, color: luma.danger),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          t.mcLauncherStopInstance(byId[id]?.name ?? id),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            child: pill,
          );
        },
      ),
    );
  }
}
