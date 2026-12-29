import 'dart:async';
import 'dart:ffi' hide Size;
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

/// The main screen in physical pixels, and how many make a logical one.
class MainScreen {
  const MainScreen(this.left, this.top, this.width, this.height, this.scale);

  final int left;
  final int top;
  final int width;
  final int height;
  final double scale;

  Size get logicalSize => Size(width / scale, height / scale);
}

MainScreen mainScreen() => using((arena) {
  final monitor = MonitorFromPoint(
    arena<POINT>().ref,
    MONITOR_DEFAULTTOPRIMARY,
  );
  final info = arena<MONITORINFO>()..ref.cbSize = sizeOf<MONITORINFO>();
  GetMonitorInfo(monitor, info);
  final dpiX = arena<Uint32>()..value = 96;
  GetDpiForMonitor(monitor, MDT_EFFECTIVE_DPI, dpiX, arena<Uint32>());
  final rect = info.ref.rcMonitor;
  return MainScreen(
    rect.left,
    rect.top,
    rect.right - rect.left,
    rect.bottom - rect.top,
    dpiX.value / 96,
  );
});

String? wallpaperPath() => using((arena) {
  const length = 1024;
  final buffer = arena<Uint16>(length);
  SystemParametersInfo(SPI_GETDESKWALLPAPER, length, buffer, 0);
  final path = buffer.cast<Utf16>().toDartString();
  return path.isEmpty ? null : path;
});

/// Opens a file, folder, program, Store app or web address the way a
/// shortcut would.
void openTarget(String target) => using((arena) {
  final folder = target.contains(r':\') && FileSystemEntity.isFileSync(target)
      ? File(target).parent.path.toNativeUtf16(allocator: arena)
      : nullptr;
  ShellExecute(
    0,
    nullptr,
    target.toNativeUtf16(allocator: arena),
    nullptr,
    folder.cast(),
    SW_SHOWNORMAL,
  );
});

/// Presses the Windows key, which opens Start, or a shortcut with [letter].
void pressWindowsKey([String? letter]) {
  final other = letter?.codeUnitAt(0);
  final steps = [
    (VK_LWIN, 0),
    if (other != null) ...[(other, 0), (other, KEYEVENTF_KEYUP)],
    (VK_LWIN, KEYEVENTF_KEYUP),
  ];
  using((arena) {
    final keys = arena<INPUT>(steps.length);
    for (final (i, (code, flags)) in steps.indexed) {
      final key = (keys + i).ref;
      key.type = INPUT_KEYBOARD;
      key.ki.wVk = code;
      key.ki.dwFlags = flags;
    }
    SendInput(steps.length, keys, sizeOf<INPUT>());
  });
}

/// Whether luma took the Windows taskbar away.
bool windowsTaskbarRemoved = false;

/// Shows the Windows taskbar again right before luma stops with `exit`, which
/// skips the clean-up in the runner.
void giveWindowsTaskbarBack() {
  if (!windowsTaskbarRemoved) return;
  using((arena) {
    final taskbar = FindWindow(
      'Shell_TrayWnd'.toNativeUtf16(allocator: arena),
      nullptr,
    );
    if (taskbar != 0) ShowWindowAsync(taskbar, SW_SHOWNA);
  });
}

/// Brings a window to the front, or puts the one in front away.
void toggleWindowOf(int handle, {required bool active}) {
  if (active) {
    ShowWindowAsync(handle, SW_MINIMIZE);
    return;
  }
  if (IsIconic(handle) != FALSE) ShowWindowAsync(handle, SW_RESTORE);
  SetForegroundWindow(handle);
}

String _classOf(int handle) => using((arena) {
  final buffer = arena<Uint16>(64).cast<Utf16>();
  GetClassName(handle, buffer, 64);
  return buffer.toDartString();
});

bool _isDesktop(int handle) =>
    const {'Progman', 'WorkerW'}.contains(_classOf(handle));

/// Whether a game or film fills the main screen.
bool fullScreenInFront() {
  final front = GetForegroundWindow();
  if (front == 0 || _isDesktop(front)) return false;
  // Windows' own Start menu and search also cover the screen for a moment.
  if (_classOf(front).startsWith('Windows.UI.Core')) return false;
  final screen = mainScreen();
  return using((arena) {
    final rect = arena<RECT>();
    GetWindowRect(front, rect);
    // A maximised window reaches past the edges but still has a caption.
    if (GetWindowLongPtr(front, GWL_STYLE) & WS_CAPTION == WS_CAPTION &&
        IsZoomed(front) != FALSE) {
      return false;
    }
    return rect.ref.left <= screen.left &&
        rect.ref.top <= screen.top &&
        rect.ref.right >= screen.left + screen.width &&
        rect.ref.bottom >= screen.top + screen.height;
  });
}

final _gdi = DynamicLibrary.open('gdi32.dll');
final _roundRegion = _gdi
    .lookupFunction<
      IntPtr Function(Int32, Int32, Int32, Int32, Int32, Int32),
      int Function(int, int, int, int, int, int)
    >('CreateRoundRectRgn');
final _combineRegions = _gdi
    .lookupFunction<
      Int32 Function(IntPtr, IntPtr, IntPtr, Int32),
      int Function(int, int, int, int)
    >('CombineRgn');

final class _AppBarData extends Struct {
  @Uint32()
  external int size;
  @IntPtr()
  external int window;
  @Uint32()
  external int message;
  @Uint32()
  external int edge;
  external RECT rect;
  @IntPtr()
  external int parameter;
}

final _appBar = DynamicLibrary.open('shell32.dll')
    .lookupFunction<
      UintPtr Function(Uint32, Pointer<_AppBarData>),
      int Function(int, Pointer<_AppBarData>)
    >('SHAppBarMessage');

/// What the Windows taskbar covers of the main screen, in logical pixels.
/// Nothing while it hides itself.
({double top, double bottom}) windowsTaskbar() => using((arena) {
  const getState = 4, getPosition = 5;
  const hidesItself = 1, topEdge = 1, bottomEdge = 3;
  final data = arena<_AppBarData>()..ref.size = sizeOf<_AppBarData>();
  if (_appBar(getState, data) & hidesItself != 0 ||
      _appBar(getPosition, data) == 0) {
    return (top: 0.0, bottom: 0.0);
  }
  final rect = data.ref.rect;
  final height = (rect.bottom - rect.top) / mainScreen().scale;
  return (
    top: data.ref.edge == topEdge ? height : 0.0,
    bottom: data.ref.edge == bottomEdge ? height : 0.0,
  );
});

/// The see-through window the homescreen, or a taskbar above every window,
/// is drawn in. It covers the main screen but is cut down to what is on it,
/// so everything else stays clickable.
class DesktopSurface {
  DesktopSurface(this.handle, {required this.aboveWindows});

  final int handle;
  final bool aboveWindows;

  bool _shown = false;
  bool _raised = false;
  int _reserved = 0;
  bool _reservedAtTop = false;
  List<int>? _region;

  /// How many pixels shorter than the screen the window is for a moment.
  int _short = 0;
  Timer? _refresh;

  void prepare() {
    SetWindowLongPtr(handle, GWL_STYLE, WS_POPUP | WS_CLIPCHILDREN);
    SetWindowLongPtr(
      handle,
      GWL_EXSTYLE,
      WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE | (aboveWindows ? WS_EX_TOPMOST : 0),
    );
    _place();
    shape(const []);
  }

  void _place() {
    final screen = mainScreen();
    SetWindowPos(
      handle,
      aboveWindows || _raised ? HWND_TOPMOST : HWND_BOTTOM,
      screen.left,
      screen.top,
      screen.width,
      screen.height - _short,
      SWP_NOACTIVATE | SWP_FRAMECHANGED,
    );
  }

  /// Leaves only [parts], in logical pixels with their corner radius.
  void shape(List<RRect> parts) {
    final scale = GetDpiForWindow(handle) / 96;
    final numbers = [
      for (final part in parts) ...[
        (part.left * scale).floor(),
        (part.top * scale).floor(),
        (part.right * scale).ceil() + 1,
        (part.bottom * scale).ceil() + 1,
        (part.tlRadiusX * 2 * scale).round(),
      ],
    ];
    if (_same(numbers, _region)) return;
    _region = numbers;
    final region = _roundRegion(0, 0, 0, 0, 0, 0);
    for (var i = 0; i < numbers.length; i += 5) {
      final part = _roundRegion(
        numbers[i],
        numbers[i + 1],
        numbers[i + 2],
        numbers[i + 3],
        numbers[i + 4],
        numbers[i + 4],
      );
      const either = 2;
      _combineRegions(region, region, part, either);
      DeleteObject(part);
    }
    // Windows owns the region from here on.
    SetWindowRgn(handle, region, TRUE);
  }

  static bool _same(List<int> a, List<int>? b) {
    if (b == null || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  void show(bool visible) {
    if (visible == _shown) return;
    _shown = visible;
    ShowWindow(handle, visible ? SW_SHOWNOACTIVATE : SW_HIDE);
    if (visible) {
      _place();
      _refreshSurface();
    }
  }

  /// Flutter keeps drawing on a surface of the old shape when its window got
  /// another size while hidden, which stretches everything. A real change of
  /// size while it can be seen gives it a new one.
  void _refreshSurface() {
    const wait = Duration(milliseconds: 250);
    _refresh?.cancel();
    _refresh = Timer(wait, () {
      _short = 1;
      _place();
      _refresh = Timer(wait, () {
        _short = 0;
        _place();
      });
    });
  }

  /// Called twice a second: follows a changed screen, and keeps the
  /// homescreen under every window but above the desktop.
  void keepInPlace() {
    if (!_shown) return;
    final screen = mainScreen();
    final moved = using((arena) {
      final rect = arena<RECT>();
      GetWindowRect(handle, rect);
      return rect.ref.left != screen.left ||
          rect.ref.top != screen.top ||
          rect.ref.right - rect.ref.left != screen.width ||
          rect.ref.bottom - rect.ref.top != screen.height - _short;
    });
    if (moved) {
      _place();
      _refreshSurface();
    }
    if (aboveWindows) return;

    // "Show desktop" lifts the desktop over every window, this one too.
    final front = GetForegroundWindow();
    final desktopLifted = _isDesktop(front) && (_raised || _isAbove(front));
    if (desktopLifted != _raised) {
      _raised = desktopLifted;
      _order(desktopLifted ? HWND_TOPMOST : HWND_NOTOPMOST);
      if (!desktopLifted) _order(HWND_BOTTOM);
    }
  }

  bool _isAbove(int other) {
    for (
      var window = GetWindow(handle, GW_HWNDPREV);
      window != 0;
      window = GetWindow(window, GW_HWNDPREV)
    ) {
      if (window == other) return true;
    }
    return false;
  }

  void _order(int after) => SetWindowPos(
    handle,
    after,
    0,
    0,
    0,
    0,
    SWP_NOACTIVATE | SWP_NOMOVE | SWP_NOSIZE,
  );

  /// Keeps [height] logical pixels free along an edge, the way the Windows
  /// taskbar does, so maximised windows stop there. Zero gives it back.
  void reserve(double height, {required bool atTop}) {
    final screen = mainScreen();
    final pixels = (height * screen.scale).round();
    if (pixels == _reserved && atTop == _reservedAtTop) return;
    using((arena) {
      const add = 0, remove = 1, position = 3;
      const topEdge = 1, bottomEdge = 3;
      final data = arena<_AppBarData>();
      data.ref
        ..size = sizeOf<_AppBarData>()
        ..window = handle
        ..message = WM_APP + 40
        ..edge = atTop ? topEdge : bottomEdge;
      if (_reserved != 0) _appBar(remove, data);
      if (pixels > 0) {
        _appBar(add, data);
        const queryPosition = 2;
        data.ref.rect
          ..left = screen.left
          ..right = screen.left + screen.width
          ..top = atTop ? screen.top : screen.top + screen.height - pixels
          ..bottom = atTop ? screen.top + pixels : screen.top + screen.height;
        _appBar(queryPosition, data);
        // Windows moves the outer edge past other bars; the inner one follows.
        if (atTop) {
          data.ref.rect.bottom = data.ref.rect.top + pixels;
        } else {
          data.ref.rect.top = math.max(0, data.ref.rect.bottom - pixels);
        }
        _appBar(position, data);
      }
    });
    _reserved = pixels;
    _reservedAtTop = atTop;
  }
}
