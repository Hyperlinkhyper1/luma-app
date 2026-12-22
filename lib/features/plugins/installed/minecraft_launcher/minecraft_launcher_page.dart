import 'dart:io';

import 'package:flutter/material.dart';

import '../../../../app/widgets.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../theme/luma_theme.dart';
import 'data/minecraft_launcher_database.dart';
import 'minecraft_launcher_scope.dart';
import 'ui/accounts_tab.dart';
import 'ui/browse_content_tab.dart';
import 'ui/create_instance_wizard.dart';
import 'ui/global_search_page.dart';
import 'ui/home_page.dart';
import 'ui/key_art_view.dart';
import 'ui/launcher_kit.dart';
import 'ui/launcher_top_bar.dart';
import 'ui/library_page.dart';
import 'ui/servers_tab.dart';
import 'ui/settings_tab.dart';
import 'ui/skins_page.dart';

/// Root of the Minecraft Launcher plugin: a top bar with the tabs (Home,
/// Versions, Browse, Wardrobe), and a navigator under it so instance and
/// project pages open in place. On Home, Mojang's art for the instance put
/// forward fills everything behind both.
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
  final _featuredId = ValueNotifier<String?>(null);
  final _stack = _RouteStack();
  late final Stream<List<McInstance>> _artInstances = MinecraftLauncherScope.of(
    context,
  ).watchInstances();
  late final Stream<List<McInstance>> _pillInstances =
      MinecraftLauncherScope.of(context).watchInstances();

  @override
  void dispose() {
    _section.dispose();
    _featuredId.dispose();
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
      featuredId: _featuredId,
      child: ListenableBuilder(
        listenable: Listenable.merge([_section, _stack]),
        builder: (context, navigator) {
          final onHome = _section.value == LauncherSection.home;
          final onArt = onHome && !_stack.canPop;
          return Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(color: luma.background),
              AnimatedOpacity(
                opacity: onArt ? 1 : 0,
                duration: const Duration(milliseconds: 200),
                child: _Backdrop(
                  instances: _artInstances,
                  featuredId: _featuredId,
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LauncherTopBar(
                    key: const ValueKey('minecraft-launcher-top-bar'),
                    section: _section.value,
                    trail: [for (final info in _stack.trail) info.title],
                    canPop: _stack.canPop,
                    onArt: onArt,
                    instances: _pillInstances,
                    repository: MinecraftLauncherScope.of(context),
                    onSection: _openSection,
                    onBack: () => _navigatorKey.currentState?.maybePop(),
                    onSearch: () =>
                        _push(const GlobalSearchPage(), t.commonSearch),
                  ),
                  Expanded(child: navigator!),
                ],
              ),
            ],
          );
        },
        child: Navigator(
          key: _navigatorKey,
          observers: [_stack],
          onGenerateRoute: (_) => MaterialPageRoute<void>(
            builder: (_) => _SectionHost(section: _section),
          ),
        ),
      ),
    );
  }
}

/// The art of whichever instance Home puts forward.
class _Backdrop extends StatelessWidget {
  const _Backdrop({required this.instances, required this.featuredId});
  final Stream<List<McInstance>> instances;
  final ValueNotifier<String?> featuredId;

  @override
  Widget build(BuildContext context) => StreamBuilder<List<McInstance>>(
    stream: instances,
    builder: (context, snapshot) => ListenableBuilder(
      listenable: Listenable.merge([featuredId, keyArtChanges]),
      builder: (context, _) {
        final loaded = snapshot.data;
        final instance = loaded == null
            ? null
            : featuredInstance(loaded, featuredId.value);
        return KeyArtBackdrop(
          file: loaded == null ? null : keyArtFile(instance),
          seed: instance?.id ?? 'luma',
        );
      },
    ),
  );
}

/// Follows the page routes on the launcher's navigator so the top bar
/// can show where the user is. Listeners hear about a change after the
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
      LauncherSection.versions => const LauncherLibraryPage(),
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
