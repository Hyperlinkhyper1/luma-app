import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:image/image.dart' as img;
import 'package:win32/win32.dart';

/// The window the user is working in.
class ScreenWindow {
  const ScreenWindow({
    required this.handle,
    required this.title,
    required this.program,
    this.isLuma = false,
    this.fullScreen = false,
  });

  final int handle;
  final String title;

  /// Its executable without `.exe`, such as `chrome`.
  final String program;
  final bool isLuma;
  final bool fullScreen;

  String get label =>
      program.isEmpty ? title : program[0].toUpperCase() + program.substring(1);

  /// Whether one of [words] is in the title or the program's name. A
  /// program that can't be named counts: it runs as administrator or is
  /// protected, so it is better left alone.
  bool hiddenBy(Iterable<String> words) {
    if (program.isEmpty) return true;
    final name = '$title $program'.toLowerCase();
    return words.any((word) {
      final wanted = word.trim().toLowerCase();
      return wanted.isNotEmpty && name.contains(wanted);
    });
  }
}

/// A picture of the screen. It lives in memory only.
class ScreenShot {
  const ScreenShot({required this.jpeg, required this.signature});

  final Uint8List jpeg;

  /// A 16×16 greyscale miniature, to tell whether anything changed.
  final Uint8List signature;

  /// How different two pictures are, 0 (same) to 255.
  double differenceFrom(ScreenShot other) {
    var sum = 0;
    for (var i = 0; i < signature.length; i++) {
      sum += (signature[i] - other.signature[i]).abs();
    }
    return sum / signature.length;
  }
}

abstract class ScreenReader {
  static ScreenReader? forThisDevice() =>
      Platform.isWindows ? WindowsScreenReader() : null;

  /// The window in front, luma's own included; null on the lock screen.
  ScreenWindow? foreground();

  /// The window the user was in before turning to luma, or the one in front.
  ScreenWindow? lastUsed();

  /// Every window that can be seen, for whole-screen pictures.
  List<ScreenWindow> visible();

  /// Every visible top-level window including tool/popup overlays (such as
  /// password-manager quick-access windows) so privacy filters never miss them.
  List<ScreenWindow> visibleForPrivacy() => visible();

  /// How long ago the keyboard or mouse was last used.
  Duration idle();

  /// Pictures [window], or the whole monitor it is on. Null when Windows
  /// gives nothing but black, as protected content does.
  Future<ScreenShot?> capture(ScreenWindow window, {bool wholeScreen = false});
}

class WindowsScreenReader implements ScreenReader {
  static const _maxSide = 1440;

  @override
  ScreenWindow? foreground() {
    final handle = GetForegroundWindow();
    return handle == 0 ? null : _describe(handle);
  }

  @override
  ScreenWindow? lastUsed() =>
      visible().where((window) => !window.isLuma).firstOrNull;

  @override
  List<ScreenWindow> visible() {
    final windows = <ScreenWindow>[];
    for (
      var handle = GetTopWindow(0);
      handle != 0;
      handle = GetWindow(handle, GW_HWNDNEXT)
    ) {
      if (IsWindowVisible(handle) == FALSE ||
          IsIconic(handle) != FALSE ||
          _cloaked(handle) ||
          GetWindowLongPtr(handle, GWL_EXSTYLE) & WS_EX_TOOLWINDOW != 0) {
        continue;
      }
      final window = _describe(handle);
      if (window.title.isNotEmpty && window.title != 'Program Manager') {
        windows.add(window);
      }
    }
    return windows;
  }

  @override
  List<ScreenWindow> visibleForPrivacy() {
    final windows = <ScreenWindow>[];
    for (
      var handle = GetTopWindow(0);
      handle != 0;
      handle = GetWindow(handle, GW_HWNDNEXT)
    ) {
      if (IsWindowVisible(handle) == FALSE ||
          IsIconic(handle) != FALSE ||
          _cloaked(handle)) {
        continue;
      }
      final window = _describe(handle);
      if (window.title != 'Program Manager' &&
          (window.title.isNotEmpty || window.program.isNotEmpty)) {
        windows.add(window);
      }
    }
    return windows;
  }

  @override
  Duration idle() {
    final info = calloc<LASTINPUTINFO>()..ref.cbSize = sizeOf<LASTINPUTINFO>();
    try {
      if (GetLastInputInfo(info) == 0) return Duration.zero;
      // Both tick counts wrap at 32 bits.
      final ms = (GetTickCount() - info.ref.dwTime) & 0xFFFFFFFF;
      return Duration(milliseconds: ms);
    } finally {
      calloc.free(info);
    }
  }

  static bool _cloaked(int handle) {
    final value = calloc<Uint32>();
    try {
      const dwmwaCloaked = 14;
      return DwmGetWindowAttribute(handle, dwmwaCloaked, value, 4) == S_OK &&
          value.value != 0;
    } finally {
      calloc.free(value);
    }
  }

  static ScreenWindow _describe(int handle) => using((arena) {
    final buffer = arena<Uint16>(1024);
    final length = GetWindowText(handle, buffer.cast<Utf16>(), 512);
    final title = length <= 0
        ? ''
        : buffer.cast<Utf16>().toDartString(length: length);

    final pid = arena<DWORD>();
    GetWindowThreadProcessId(handle, pid);
    var program = '';
    const queryLimitedInformation = 0x1000;
    final process = OpenProcess(queryLimitedInformation, FALSE, pid.value);
    if (process != 0) {
      final size = arena<DWORD>()..value = 1024;
      if (QueryFullProcessImageName(process, 0, buffer.cast<Utf16>(), size) !=
          0) {
        final path = buffer.cast<Utf16>().toDartString(length: size.value);
        program = path.substring(path.lastIndexOf('\\') + 1);
        if (program.toLowerCase().endsWith('.exe')) {
          program = program.substring(0, program.length - 4);
        }
      }
      CloseHandle(process);
    }

    final rect = arena<RECT>();
    GetWindowRect(handle, rect);
    final screen = _monitorOf(handle, arena);
    final desktop = program.toLowerCase() == 'explorer' && title.isEmpty;
    return ScreenWindow(
      handle: handle,
      title: title,
      program: program,
      isLuma: pid.value == GetCurrentProcessId(),
      fullScreen:
          !desktop &&
          title != 'Program Manager' &&
          rect.ref.left <= screen.left &&
          rect.ref.top <= screen.top &&
          rect.ref.right >= screen.right &&
          rect.ref.bottom >= screen.bottom &&
          // A maximised window overhangs its screen too, but has a frame.
          GetWindowLongPtr(handle, GWL_STYLE) & WS_MAXIMIZE == 0,
    );
  });

  static RECT _monitorOf(int handle, Allocator arena) {
    final info = arena<MONITORINFO>()..ref.cbSize = sizeOf<MONITORINFO>();
    GetMonitorInfo(MonitorFromWindow(handle, MONITOR_DEFAULTTONEAREST), info);
    return info.ref.rcMonitor;
  }

  @override
  Future<ScreenShot?> capture(
    ScreenWindow window, {
    bool wholeScreen = false,
  }) async {
    final raw = _grab(window.handle, wholeScreen: wholeScreen);
    if (raw == null) return null;
    return Isolate.run(() => shotOf(raw.pixels, raw.width, raw.height));
  }

  /// Copies the pixels, already scaled down by Windows, as BGRA rows.
  static ({Uint8List pixels, int width, int height})? _grab(
    int handle, {
    required bool wholeScreen,
  }) => using((arena) {
    final rect = arena<RECT>();
    if (wholeScreen) {
      rect.ref = _monitorOf(handle, arena);
    } else if (GetWindowRect(handle, rect) == 0) {
      return null;
    }
    final width = rect.ref.right - rect.ref.left;
    final height = rect.ref.bottom - rect.ref.top;
    if (width < 80 || height < 80) return null;
    final scale = math.min(1.0, _maxSide / math.max(width, height));
    final outWidth = (width * scale).round();
    final outHeight = (height * scale).round();

    final screen = GetDC(NULL);
    final full = CreateCompatibleDC(screen);
    final small = CreateCompatibleDC(screen);
    final fullBitmap = CreateCompatibleBitmap(screen, width, height);
    final smallBitmap = CreateCompatibleBitmap(screen, outWidth, outHeight);
    final oldFull = SelectObject(full, fullBitmap);
    final oldSmall = SelectObject(small, smallBitmap);
    try {
      // PrintWindow draws only the window itself, so nothing lying over it
      // ends up in the picture.
      const renderFullContent = 2;
      final copied = wholeScreen
          ? BitBlt(
              full,
              0,
              0,
              width,
              height,
              screen,
              rect.ref.left,
              rect.ref.top,
              SRCCOPY,
            )
          : PrintWindow(handle, full, renderFullContent);
      if (copied == 0) return null;
      SetStretchBltMode(small, HALFTONE);
      StretchBlt(
        small,
        0,
        0,
        outWidth,
        outHeight,
        full,
        0,
        0,
        width,
        height,
        SRCCOPY,
      );
      SelectObject(small, oldSmall);
      final info = arena<BITMAPINFO>();
      info.ref.bmiHeader
        ..biSize = sizeOf<BITMAPINFOHEADER>()
        ..biWidth = outWidth
        ..biHeight = -outHeight
        ..biPlanes = 1
        ..biBitCount = 32
        ..biCompression = BI_RGB;
      final size = outWidth * outHeight * 4;
      final pixels = arena<Uint8>(size);
      final rows = GetDIBits(
        screen,
        smallBitmap,
        0,
        outHeight,
        pixels,
        info,
        DIB_RGB_COLORS,
      );
      if (rows == 0) return null;
      return (
        pixels: Uint8List.fromList(pixels.asTypedList(size)),
        width: outWidth,
        height: outHeight,
      );
    } finally {
      SelectObject(full, oldFull);
      DeleteObject(fullBitmap);
      DeleteObject(smallBitmap);
      DeleteDC(full);
      DeleteDC(small);
      ReleaseDC(NULL, screen);
    }
  });
}

/// Turns BGRA [pixels] into a [ScreenShot], or null when they are all black.
ScreenShot? shotOf(Uint8List pixels, int width, int height) {
  const side = 16;
  final signature = Uint8List(side * side);
  var brightest = 0;
  for (var y = 0; y < side; y++) {
    for (var x = 0; x < side; x++) {
      final x0 = x * width ~/ side, x1 = (x + 1) * width ~/ side;
      final y0 = y * height ~/ side, y1 = (y + 1) * height ~/ side;
      var sum = 0, count = 0;
      for (var py = y0; py < y1; py += 3) {
        for (var px = x0; px < x1; px += 3) {
          final at = (py * width + px) * 4;
          final light =
              (pixels[at] * 29 + pixels[at + 1] * 150 + pixels[at + 2] * 77) >>
              8;
          brightest = math.max(brightest, light);
          sum += light;
          count++;
        }
      }
      signature[y * side + x] = count == 0 ? 0 : sum ~/ count;
    }
  }
  if (brightest < 8) return null;
  final image = img.Image.fromBytes(
    width: width,
    height: height,
    bytes: pixels.buffer,
    numChannels: 4,
    order: img.ChannelOrder.bgra,
  );
  return ScreenShot(
    jpeg: img.encodeJpg(image, quality: 72),
    signature: signature,
  );
}
