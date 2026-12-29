import 'dart:io';

import 'package:flutter/material.dart';

import '../../../../app/widgets.dart';
import '../../../../l10n/app_localizations.dart';
import 'data/minecraft_launcher_database.dart';
import 'logic/bedrock_edition.dart';
import 'minecraft_launcher_scope.dart';
import 'ui/accounts_tab.dart';
import 'ui/browse_content_tab.dart';
import 'ui/create_instance_wizard.dart';
import 'ui/global_search_page.dart';
import 'ui/home_page.dart';
import 'ui/key_art_view.dart';
import 'ui/launcher_intro.dart';
import 'ui/launcher_kit.dart';
import 'ui/launcher_top_bar.dart';
import 'ui/library_page.dart';
import 'ui/section_slide.dart';
import 'ui/servers_tab.dart';
import 'ui/settings_tab.dart';
import 'ui/wardrobe/wardrobe_page.dart';

/// Root of the Minecraft Launcher plugin: a top bar with the tabs (Home,
/// Versions, Browse, Wardrobe), and a navigator under it so instance and
/// project pages open in place. Mojang's art for the instance put forward
/// fills everything behind both: sharp on Home, heavily blurred elsewhere, so
/// pages leave their own background transparent. Scrolling where nothing else scrolls
/// goes to the tab before or after, and the pages slide past. Opening the
/// launcher plays [LauncherIntro] over it.
///
/// [navigatorKey] is how luma's shell reaches that navigator for the system
/// Back button; it is per tab, so each tab keeps its own page stack.
class MinecraftLauncherPage extends StatefulWidget {
  const MinecraftLauncherPage({super.key, this.navigatorKey});

  final GlobalKey<NavigatorState>? navigatorKey;

  @override
  State<MinecraftLauncherPage> createState() => _MinecraftLauncherPageState();
}

class _MinecraftLauncherPageState extends State<MinecraftLauncherPage>
    with SingleTickerProviderStateMixin {
  static final _artZoom = Tween(begin: 1.14, end: 1.0);

  /// In place for as long as the cover hides it, so that it has been drawn
  /// once before it drops in.
  static final _barDrop = Animatable<Offset>.fromCallback(
    (t) => Offset(0, t == 0 ? 0 : t - 1),
  );
  static final _pageRise = Tween(
    begin: const Offset(0, 0.06),
    end: Offset.zero,
  );

  late final GlobalKey<NavigatorState> _navigatorKey =
      widget.navigatorKey ?? GlobalKey<NavigatorState>();
  late final SectionSlide _slide;
  final _artBehindBar = ValueNotifier(true);

  /// Whether the art is on screen, both sharp and blurred: the last things to
  /// load.
  final _artShown = ValueNotifier(false);
  bool _sharpShown = false;
  bool _blurShown = false;
  bool _still = false;
  final _featuredId = ValueNotifier<String?>(null);
  final _stack = _RouteStack();
  late final Stream<List<McInstance>> _artInstances = MinecraftLauncherScope.of(
    context,
  ).watchInstances();
  late final Stream<List<McInstance>> _blurInstances =
      MinecraftLauncherScope.of(context).watchInstances();
  late final Stream<List<McInstance>> _pillInstances =
      MinecraftLauncherScope.of(context).watchInstances();

  @override
  void initState() {
    super.initState();
    _slide = SectionSlide(vsync: this)..motion.addListener(_followArt);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void dispose() {
    _slide.dispose();
    _artBehindBar.dispose();
    _artShown.dispose();
    _featuredId.dispose();
    _stack.dispose();
    super.dispose();
  }

  void _openSection(LauncherSection section) {
    _navigatorKey.currentState?.popUntil((route) => route.isFirst);
    _slide.go(section, animate: !_still);
  }

  /// The bar is white for as long as Home's art is what it lies on.
  void _followArt() {
    final offset = _slide.offsetOf(LauncherSection.home);
    _artBehindBar.value = offset != null && offset > -0.9;
  }

  void _stepTab(int step) {
    // An instance page or an open menu is on top of the tabs.
    if (_navigatorKey.currentState?.canPop() ?? true) return;
    final tabs = LauncherSection.tabs;
    final from = tabs.indexOf(_slide.section.value);
    final to = from + step;
    if (from < 0 || to < 0 || to >= tabs.length) return;
    _openSection(tabs[to]);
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

    return LauncherNav(
      openSection: _openSection,
      newInstance: _newInstance,
      featuredId: _featuredId,
      child: LauncherIntro(
        ready: _artShown,
        builder: (context, reveal) => ListenableBuilder(
          listenable: Listenable.merge([_slide.section, _artBehindBar, _stack]),
          builder: (context, navigator) {
            return Stack(
              fit: StackFit.expand,
              children: [
                RepaintBoundary(
                  child: _Backdrop(
                    instances: _blurInstances,
                    featuredId: _featuredId,
                    blurred: true,
                    covered: () => reveal.value == 0,
                    onShown: () {
                      _blurShown = true;
                      _artShown.value = _sharpShown;
                    },
                  ),
                ),
                AnimatedOpacity(
                  opacity: _stack.canPop ? 0 : 1,
                  duration: const Duration(milliseconds: 200),
                  child: _SlidingArt(
                    slide: _slide,
                    child: ScaleTransition(
                      scale: reveal.drive(_artZoom),
                      child: RepaintBoundary(
                        child: _Backdrop(
                          instances: _artInstances,
                          featuredId: _featuredId,
                          covered: () => reveal.value == 0,
                          onShown: () {
                            _sharpShown = true;
                            _artShown.value = _blurShown;
                          },
                        ),
                      ),
                    ),
                  ),
                ),
                ScrollSteps(
                  onStep: _stepTab,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SlideTransition(
                        position: reveal.drive(_barDrop),
                        child: RepaintBoundary(
                          child: LauncherTopBar(
                            key: const ValueKey('minecraft-launcher-top-bar'),
                            section: _slide.section.value,
                            trail: [
                              for (final info in _stack.trail) info.title,
                            ],
                            canPop: _stack.canPop,
                            onArt: _artBehindBar.value && !_stack.canPop,
                            instances: _pillInstances,
                            repository: MinecraftLauncherScope.of(context),
                            onSection: _openSection,
                            onBack: () =>
                                _navigatorKey.currentState?.maybePop(),
                            onSearch: () =>
                                _push(const GlobalSearchPage(), t.commonSearch),
                          ),
                        ),
                      ),
                      Expanded(
                        child: SlideTransition(
                          position: reveal.drive(_pageRise),
                          child: navigator!,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
          child: Theme(
            data: Theme.of(context).copyWith(
              pageTransitionsTheme: const PageTransitionsTheme(
                builders: {TargetPlatform.windows: _FadeThrough()},
              ),
            ),
            child: Navigator(
              key: _navigatorKey,
              observers: [_stack],
              onGenerateRoute: (_) => MaterialPageRoute<void>(
                builder: (_) =>
                    SectionSlideView(slide: _slide, pageBuilder: _sectionPage),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Widget _sectionPage(BuildContext context, LauncherSection section) =>
    switch (section) {
      LauncherSection.home => const LauncherHomePage(),
      LauncherSection.versions => const LauncherLibraryPage(),
      LauncherSection.discover => BrowseContentPage(
        instance: null,
        repository: MinecraftLauncherScope.of(context),
      ),
      LauncherSection.skins => const WardrobePage(),
      LauncherSection.accounts => const AccountsTab(),
      LauncherSection.servers => const ServersTab(),
      LauncherSection.settings => const SettingsTab(),
    };

/// The page underneath is gone before the next one shows. Pages here are
/// see-through, so the usual transition would show one through the other.
///
/// A page also catches the clicks that land on nothing. They would otherwise
/// reach the route's barrier, which answers with the Windows alert sound.
class _FadeThrough extends PageTransitionsBuilder {
  const _FadeThrough();

  static final _arrive = CurveTween(
    curve: const Interval(0.35, 1, curve: Curves.easeOutCubic),
  );
  static final _leave = Tween(
    begin: 1.0,
    end: 0.0,
  ).chain(CurveTween(curve: const Interval(0, 0.35)));
  static final _rise = Tween(
    begin: const Offset(0, 0.02),
    end: Offset.zero,
  ).chain(_arrive);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => FadeTransition(
    opacity: secondaryAnimation.drive(_leave),
    child: FadeTransition(
      opacity: animation.drive(_arrive),
      child: SlideTransition(
        position: animation.drive(_rise),
        child: MetaData(behavior: HitTestBehavior.opaque, child: child),
      ),
    ),
  );
}

/// Home's art, which goes up and comes back down along with Home.
class _SlidingArt extends StatelessWidget {
  const _SlidingArt({required this.slide, required this.child});
  final SectionSlide slide;
  final Widget child;

  @override
  Widget build(BuildContext context) => ClipRect(
    child: ListenableBuilder(
      listenable: slide.motion,
      builder: (context, child) {
        final offset = slide.offsetOf(LauncherSection.home);
        return Visibility(
          visible: offset != null,
          maintainState: true,
          child: FractionalTranslation(
            translation: Offset(0, offset ?? 0),
            child: child,
          ),
        );
      },
      child: child,
    ),
  );
}

/// The art of whichever instance Home puts forward.
class _Backdrop extends StatelessWidget {
  const _Backdrop({
    required this.instances,
    required this.featuredId,
    this.blurred = false,
    this.onShown,
    this.covered,
  });
  final Stream<List<McInstance>> instances;
  final ValueNotifier<String?> featuredId;
  final bool blurred;
  final VoidCallback? onShown;
  final bool Function()? covered;

  @override
  Widget build(BuildContext context) => StreamBuilder<List<McInstance>>(
    stream: instances,
    builder: (context, snapshot) => ListenableBuilder(
      listenable: Listenable.merge([featuredId, keyArtChanges]),
      builder: (context, _) {
        final loaded = snapshot.data;
        final instance = loaded == null || BedrockChannel.isId(featuredId.value)
            ? null
            : featuredInstance(loaded, featuredId.value);
        return KeyArtBackdrop(
          file: loaded == null ? null : keyArtFile(instance),
          seed: instance?.id ?? 'luma',
          blurred: blurred,
          onShown: onShown,
          covered: covered,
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
