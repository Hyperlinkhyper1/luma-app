import 'dart:async';
import 'dart:convert';

import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:window_manager/window_manager.dart';

import '../../../../../l10n/app_localizations.dart';
import '../../../../../l10n/current_l.dart';
import '../../../../../theme/luma_theme.dart';
import '../homescreen_live.dart';
import '../homescreen_models.dart';
import '../logic/snapping.dart';
import '../native/windows_desktop.dart';
import '../view/homescreen_view.dart';
import '../view/player_parts.dart';
import '../view/taskbar_view.dart';

/// The homescreen on the real desktop has an engine of its own. It draws what
/// the main window sends and opens shortcuts; it saves nothing.
const homescreenWindowKind = 'luma-homescreen';
const homescreenMainChannel = WindowMethodChannel(
  'luma/homescreen/main',
  mode: ChannelMode.unidirectional,
);

/// Main window to homescreen.
const homescreenShow = 'show';
const homescreenLive = 'live';

/// Homescreen to main window.
const homescreenReady = 'ready';
const homescreenMedia = 'media';

/// [desktop] lies on the desktop, [taskbar] stays above every window.
enum HomescreenRole { desktop, taskbar }

class HomescreenState {
  const HomescreenState({
    required this.visible,
    required this.locale,
    required this.layout,
  });

  factory HomescreenState.fromJson(Map<String, dynamic> json) =>
      HomescreenState(
        visible: json['visible'] == true,
        locale: json['locale'] as String? ?? 'en',
        layout: HomeLayout.fromJson(
          Map<String, dynamic>.from(json['layout'] as Map? ?? const {}),
        ),
      );

  final bool visible;
  final String locale;
  final HomeLayout layout;

  Map<String, dynamic> toJson() => {
    'visible': visible,
    'locale': locale,
    'layout': layout.toJson(),
  };
}

Future<void> runHomescreenWindow(
  WindowController controller,
  Map<String, dynamic> arguments,
) async {
  final role =
      HomescreenRole.values.asNameMap()[arguments['role']] ??
      HomescreenRole.desktop;
  final state = ValueNotifier(HomescreenState.fromJson(arguments));
  final live = ValueNotifier(const HomeLive());
  Uint8List? cover;
  setCurrentLocale(Locale(state.value.locale));
  await controller.setWindowMethodHandler((call) async {
    switch (call.method) {
      case homescreenShow:
        state.value = HomescreenState.fromJson(
          jsonDecode(call.arguments as String) as Map<String, dynamic>,
        );
      case homescreenLive:
        final map = Map<dynamic, dynamic>.from(call.arguments as Map);
        // A cover is only sent when it is a new one.
        if (map.containsKey('cover')) cover = map['cover'] as Uint8List?;
        if (map['media'] case final Map media) {
          map['media'] = {...media, 'cover': cover};
        }
        live.value = HomeLive.fromMap(map);
    }
  });
  await windowManager.ensureInitialized();
  await windowManager.setPreventClose(true);
  final surface = DesktopSurface(
    await windowManager.getId(),
    aboveWindows: role == HomescreenRole.taskbar,
  );
  await windowManager.setBackgroundColor(Colors.transparent);
  surface.prepare();
  runApp(
    HomescreenApp(
      role: role,
      state: state,
      live: live,
      surface: surface,
      actions: const _DesktopActions(),
    ),
  );
  await homescreenMainChannel.invokeMethod<void>(homescreenReady, role.name);
}

class _DesktopActions implements HomeActions {
  const _DesktopActions();

  @override
  void open(String target) => openTarget(target);
  @override
  void startMenu() => pressWindowsKey();
  @override
  void notifications() => pressWindowsKey('N');
  @override
  void quickSettings() => pressWindowsKey('A');
  @override
  void toggleWindow(RunningWindow window) =>
      toggleWindowOf(window.handle, active: window.active);
  @override
  void media(String action, [double amount = 0]) => unawaited(
    homescreenMainChannel.invokeMethod<void>(homescreenMedia, {
      'action': action,
      'amount': amount,
    }),
  );
}

class HomescreenApp extends StatefulWidget {
  const HomescreenApp({
    super.key,
    required this.role,
    required this.state,
    required this.live,
    required this.surface,
    required this.actions,
  });

  final HomescreenRole role;
  final ValueNotifier<HomescreenState> state;
  final ValueNotifier<HomeLive> live;
  final DesktopSurface surface;
  final HomeActions actions;

  @override
  State<HomescreenApp> createState() => _HomescreenAppState();
}

class _HomescreenAppState extends State<HomescreenApp> {
  Timer? _watch;
  bool _covered = false;
  ({double top, double bottom}) _windowsBar = windowsTaskbar();

  bool get _isBar => widget.role == HomescreenRole.taskbar;

  @override
  void initState() {
    super.initState();
    widget.state.addListener(_apply);
    _watch = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (!widget.state.value.visible) return;
      if (_isBar) {
        final covered = fullScreenInFront();
        if (covered != _covered) {
          _covered = covered;
          _apply();
        }
      }
      final windowsBar = windowsTaskbar();
      if (windowsBar != _windowsBar) setState(() => _windowsBar = windowsBar);
      widget.surface.keepInPlace();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _apply());
  }

  @override
  void dispose() {
    _watch?.cancel();
    widget.state.removeListener(_apply);
    super.dispose();
  }

  void _apply() {
    final state = widget.state.value;
    setCurrentLocale(Locale(state.locale));
    if (_isBar) {
      final bar = state.layout.taskbar;
      final metrics = TaskbarMetrics(
        bar,
        widget.live.value,
        const Size(9e3, 9e3),
      );
      widget.surface.reserve(
        state.visible ? metrics.reserved : 0,
        atTop: bar.atTop,
      );
    }
    widget.surface.show(state.visible && !_covered);
  }

  /// The parts of the window that are kept, with room for shadows and for
  /// icons that grow under the mouse.
  List<RRect> _shape(HomeLayout layout, HomeLive live, Size screen) {
    RRect part(Rect rect, double radius, double extra) =>
        RRect.fromRectAndRadius(
          rect.inflate(extra),
          Radius.circular(radius + extra),
        );
    final bar = layout.taskbar;
    final metrics = TaskbarMetrics(bar, live, screen, covered: _windowsBar);
    return [
      if (!_isBar)
        for (final item in layout.items)
          item.shortcut == null
              ? part(fitOnScreen(item.rect, screen), item.cornerRadius, 0)
              : part(
                  _placed(item, screen),
                  item.shortcut!.showLabel ? 0 : item.cornerRadius,
                  item.rect.width * 0.12,
                ),
      if (bar.enabled && bar.staysVisible == _isBar)
        for (final rect in metrics.parts) part(rect, metrics.radius, 0),
    ];
  }

  static Rect _placed(HomeItem item, Size screen) {
    final moved = fitOnScreen(item.rect, screen).topLeft - item.rect.topLeft;
    return item.bounds.shift(moved);
  }

  @override
  Widget build(BuildContext context) => ExcludeFocus(
    // Flutter activates its window as soon as anything in it has focus, and
    // this one never may: it would come to the front.
    child: ListenableBuilder(
      listenable: Listenable.merge([widget.state, widget.live]),
      builder: (context, _) {
        final state = widget.state.value;
        return TickerMode(
          enabled: state.visible,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            color: Colors.transparent,
            theme: LumaTheme.from(Brightness.dark, const Color(0xFFB49DF5)),
            locale: Locale(state.locale),
            supportedLocales: L.supportedLocales,
            localizationsDelegates: const [
              L.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: LayoutBuilder(
              builder: (context, box) =>
                  _screen(state.layout, widget.live.value, box.biggest),
            ),
          ),
        );
      },
    ),
  );

  Widget _screen(HomeLayout layout, HomeLive live, Size screen) {
    final shape = _shape(layout, live, screen);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => widget.surface.shape(shape),
    );
    final bar = layout.taskbar;
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: [
          if (!_isBar)
            for (final item in layout.items)
              Positioned.fromRect(
                key: ValueKey(item.id),
                rect: item.shortcut == null
                    ? fitOnScreen(item.rect, screen)
                    : _placed(item, screen),
                child: HomeItemView(
                  item: item,
                  live: live,
                  actions: widget.actions,
                ),
              ),
          if (bar.enabled && bar.staysVisible == _isBar)
            Positioned.fill(
              child: TaskbarView(
                bar: bar,
                live: live,
                screen: screen,
                covered: _windowsBar,
                actions: widget.actions,
              ),
            ),
        ],
      ),
    );
  }
}
