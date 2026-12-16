import 'dart:async';
import 'dart:convert';
import 'dart:ffi' hide Size;

import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:ffi/ffi.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:win32/win32.dart';
import 'package:window_manager/window_manager.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../l10n/current_l.dart';
import '../../../../theme/luma_theme.dart';
import 'island_protocol.dart';
import 'island_view.dart';

/// Boots the engine that draws the island. Windows only: the window is cut
/// to the island's shape with Win32 regions.
Future<void> runIslandWindow(
  WindowController controller,
  Map<String, dynamic> arguments,
) async {
  final state = ValueNotifier(IslandState.fromJson(arguments));
  final level = ValueNotifier<double>(0);
  setCurrentLocale(Locale(state.value.locale));
  await controller.setWindowMethodHandler((call) async {
    switch (call.method) {
      case islandUpdate:
        state.value = IslandState.fromJson(
          jsonDecode(call.arguments as String) as Map<String, dynamic>,
        );
      case islandLevel:
        level.value = (call.arguments as num).toDouble();
    }
  });
  await windowManager.ensureInitialized();
  await windowManager.setPreventClose(true);
  final surface = IslandSurface(await windowManager.getId());
  await windowManager.setBackgroundColor(Colors.transparent);
  surface.prepare(state.value.x);
  runApp(
    IslandApp(
      state: state,
      level: level,
      surface: surface,
      actions: const _ChannelActions(),
    ),
  );
  await islandMainChannel.invokeMethod<void>(islandReady);
}

/// The native window under the island.
class IslandSurface {
  IslandSurface(this.handle, {this.hideFromCapture = true});

  final int handle;

  /// Keeps the island out of the agent's own pictures of the screen.
  final bool hideFromCapture;

  double _x = 0.5;
  bool _shown = false;
  Size _island = const Size(132, 34);
  int? _dragCursor;
  double _dragX = 0.5;

  double get _scale => GetDpiForWindow(handle) / 96;

  void prepare(double x) {
    _x = x;
    SetWindowLongPtr(handle, GWL_STYLE, WS_POPUP | WS_CLIPCHILDREN);
    SetWindowLongPtr(handle, GWL_EXSTYLE, WS_EX_TOOLWINDOW | WS_EX_TOPMOST);
    const excludeFromCapture = 0x11;
    if (hideFromCapture) SetWindowDisplayAffinity(handle, excludeFromCapture);
    place();
    shape(_island);
  }

  set x(double value) {
    if (_dragCursor != null || value == _x) return;
    _x = value;
    place();
  }

  /// The main monitor without its taskbar, in physical pixels.
  static ({int left, int top, int width}) _workArea() => using((arena) {
    final info = arena<MONITORINFO>()..ref.cbSize = sizeOf<MONITORINFO>();
    GetMonitorInfo(
      MonitorFromPoint(arena<POINT>().ref, MONITOR_DEFAULTTOPRIMARY),
      info,
    );
    final work = info.ref.rcWork;
    return (left: work.left, top: work.top, width: work.right - work.left);
  });

  void place() {
    final work = _workArea();
    final width = (kIslandWindowSize.width * _scale).round();
    final height = (kIslandWindowSize.height * _scale).round();
    final half = width ~/ 2;
    final center = (_x * work.width)
        .clamp(half.toDouble(), (work.width - half).toDouble())
        .round();
    SetWindowPos(
      handle,
      HWND_TOPMOST,
      work.left + center - half,
      work.top,
      width,
      height,
      SWP_NOACTIVATE | SWP_FRAMECHANGED,
    );
  }

  /// Cuts the window down to the island, so the rest lets clicks through.
  void shape(Size island) {
    _island = island;
    final scale = _scale;
    final left = (kIslandWindowSize.width - island.width) / 2;
    SetWindowRgn(
      handle,
      CreateRectRgn(
        (left * scale).floor(),
        (kIslandTop * scale).floor(),
        ((left + island.width) * scale).ceil(),
        ((kIslandTop + island.height) * scale).ceil(),
      ),
      TRUE,
    );
  }

  void show(bool visible) {
    if (visible == _shown) return;
    _shown = visible;
    if (visible) place();
    // Never takes the keyboard away from what the user is doing.
    ShowWindow(handle, visible ? SW_SHOWNOACTIVATE : SW_HIDE);
  }

  void screensChanged() {
    place();
    shape(_island);
  }

  static int _cursorX() => using((arena) {
    final point = arena<POINT>();
    GetCursorPos(point);
    return point.ref.x;
  });

  void startDrag() {
    _dragCursor = _cursorX();
    _dragX = _x;
  }

  void drag() {
    final from = _dragCursor;
    if (from == null) return;
    final moved = (_cursorX() - from) / _workArea().width;
    _x = (_dragX + moved).clamp(0.0, 1.0);
    place();
  }

  double endDrag() {
    _dragCursor = null;
    return _x;
  }
}

class IslandApp extends StatefulWidget {
  const IslandApp({
    super.key,
    required this.state,
    required this.level,
    required this.surface,
    required this.actions,
    this.startOpen = false,
  });

  final ValueNotifier<IslandState> state;
  final ValueNotifier<double> level;
  final IslandSurface surface;
  final IslandActions actions;
  final bool startOpen;

  @override
  State<IslandApp> createState() => _IslandAppState();
}

class _IslandAppState extends State<IslandApp>
    with WindowListener, WidgetsBindingObserver {
  final _view = GlobalKey<IslandViewState>();
  late bool _open = widget.startOpen;

  IslandSurface get _surface => widget.surface;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    WidgetsBinding.instance.addObserver(this);
    widget.state.addListener(_apply);
    WidgetsBinding.instance.addPostFrameCallback((_) => _apply());
  }

  @override
  void dispose() {
    widget.state.removeListener(_apply);
    WidgetsBinding.instance.removeObserver(this);
    windowManager.removeListener(this);
    super.dispose();
  }

  void _apply() {
    final state = widget.state.value;
    setCurrentLocale(Locale(state.locale));
    _surface.x = state.x;
    _surface.show(state.visible);
  }

  @override
  void didChangeMetrics() => _surface.screensChanged();

  /// A click anywhere else folds the island up again.
  @override
  void onWindowBlur() => _view.currentState?.collapse();

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: widget.state,
    // Flutter activates its window as soon as anything in it has focus, so
    // nothing may until the user opens the island.
    builder: (context, state, _) => TickerMode(
      enabled: state.visible,
      child: ExcludeFocus(
        excluding: !_open,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          color: Colors.transparent,
          theme: LumaTheme.from(Brightness.dark, Color(state.accent)),
          locale: Locale(state.locale),
          supportedLocales: L.supportedLocales,
          localizationsDelegates: const [
            L.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: IslandView(
            key: _view,
            state: state,
            level: widget.level,
            actions: widget.actions,
            startOpen: widget.startOpen,
            onSize: _surface.shape,
            onOpenChanged: (open) => setState(() => _open = open),
            onDragStart: _surface.startDrag,
            onDragUpdate: _surface.drag,
            onDragEnd: () => unawaited(
              islandMainChannel.invokeMethod<void>(
                islandMoved,
                _surface.endDrag(),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _ChannelActions implements IslandActions {
  const _ChannelActions();

  static void _send(String method, [Object? arguments]) =>
      unawaited(islandMainChannel.invokeMethod<void>(method, arguments));

  @override
  void ask(String text, {required bool look}) =>
      _send(islandAsk, {'text': text, 'look': look});
  @override
  void talk() => _send(islandTalk);
  @override
  void watch() => _send(islandWatch);
  @override
  void snooze() => _send(islandSnooze);
  @override
  void openLuma() => _send(islandOpenLuma);
  @override
  void openChat() => _send(islandOpenChat);
  @override
  void startOver() => _send(islandStartOver);
  @override
  void dismissNotice() => _send(islandDismiss);
}
