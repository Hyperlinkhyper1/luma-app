import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

import 'macro_models.dart';

/// Low-level structs matching the Windows hook payloads. The `win32`
/// package does not expose these, so they are declared here.
final class _PointStruct extends Struct {
  @Int32()
  external int x;

  @Int32()
  external int y;
}

final class _MsllHookStruct extends Struct {
  external _PointStruct pt;

  @Uint32()
  external int mouseData;

  @Uint32()
  external int flags;

  @Uint32()
  external int time;

  external Pointer<Void> dwExtraInfo;
}

final class _KbdllHookStruct extends Struct {
  @Uint32()
  external int vkCode;

  @Uint32()
  external int scanCode;

  @Uint32()
  external int flags;

  @Uint32()
  external int time;

  external Pointer<Void> dwExtraInfo;
}

/// Records global mouse (and optionally keyboard) input through the
/// Windows low-level hooks `WH_MOUSE_LL` and `WH_KEYBOARD_LL`.
///
/// Flutter's engine runs a Win32 message pump on the UI thread, and
/// low-level hooks are delivered to the installing thread, so a
/// synchronous [NativeCallable.isolateLocal] callback installed from the
/// UI isolate receives every event without any extra thread.
///
/// The callbacks stay trivial on purpose: they validate, drop injected
/// events, stamp, and append. No coalescing or other Dart logic runs in
/// the callback path — a low-level hook that takes too long (Windows
/// allows roughly 300 ms) is silently uninstalled, which would end a
/// recording mid-gesture.
class MacroRecorder {
  MacroRecorder._();

  static bool get supported => Platform.isWindows;

  static final List<MacroEvent> _buffer = [];
  static int _startedAtUs = 0;
  static bool _recording = false;
  static bool _recordKeyboard = false;

  static int _mouseHook = 0;
  static int _keyboardHook = 0;

  static NativeCallable<HOOKPROC>? _mouseCallable;
  static NativeCallable<HOOKPROC>? _keyboardCallable;

  static bool get isRecording => _recording;

  /// Events captured since [start], before coalescing. Lets the UI show a
  /// live counter while recording.
  static int get bufferedCount => _buffer.length;

  /// Starts recording. [recordKeyboard] additionally installs the
  /// low-level keyboard hook; it is off by default because keystrokes can
  /// include passwords and other sensitive text.
  static void start({required bool recordKeyboard}) {
    if (_recording || !supported) return;
    _buffer.clear();
    _startedAtUs = DateTime.now().microsecondsSinceEpoch;
    _recordKeyboard = recordKeyboard;
    _recording = true;

    _mouseCallable = NativeCallable<HOOKPROC>.isolateLocal(
      _onMouseHook,
      exceptionalReturn: 0,
    );
    _mouseHook = SetWindowsHookEx(
      WH_MOUSE_LL,
      _mouseCallable!.nativeFunction,
      GetModuleHandle(nullptr),
      0,
    );

    if (recordKeyboard) {
      _keyboardCallable = NativeCallable<HOOKPROC>.isolateLocal(
        _onKeyboardHook,
        exceptionalReturn: 0,
      );
      _keyboardHook = SetWindowsHookEx(
        WH_KEYBOARD_LL,
        _keyboardCallable!.nativeFunction,
        GetModuleHandle(nullptr),
        0,
      );
    }
  }

  static void _uninstallHooks() {
    if (_mouseHook != 0) UnhookWindowsHookEx(_mouseHook);
    if (_keyboardHook != 0) UnhookWindowsHookEx(_keyboardHook);
    _mouseHook = 0;
    _keyboardHook = 0;
    _mouseCallable?.close();
    _mouseCallable = null;
    _keyboardCallable?.close();
    _keyboardCallable = null;
  }

  static int _nowMs() =>
      (DateTime.now().microsecondsSinceEpoch - _startedAtUs) ~/ 1000;

  static void _append(MacroEvent event) {
    final now = _nowMs();
    final previousAt = _buffer.isEmpty
        ? 0
        : _buffer.fold<int>(0, (sum, e) => sum + e.delayMs);
    _buffer.add(event.withDelayMs(now - previousAt));
  }

  static int _onMouseHook(int nCode, int wParam, int lParam) {
    if (nCode == 0 && _recording) {
      final hookStruct =
          Pointer<_MsllHookStruct>.fromAddress(lParam).ref;
      if (!isInjectedMouseEvent(hookStruct.flags)) {
        final (type, button, wheelDelta) = switch (wParam) {
          0x0200 => (MacroEventType.move, MacroButton.none, 0),
          0x0201 => (MacroEventType.down, MacroButton.left, 0),
          0x0202 => (MacroEventType.up, MacroButton.left, 0),
          0x0204 => (MacroEventType.down, MacroButton.middle, 0),
          0x0205 => (MacroEventType.up, MacroButton.middle, 0),
          0x0207 => (MacroEventType.down, MacroButton.right, 0),
          0x0208 => (MacroEventType.up, MacroButton.right, 0),
          0x020B => (MacroEventType.down, MacroButton.x1, 0),
          0x020C => (MacroEventType.up, MacroButton.x1, 0),
          0x020A => (
              MacroEventType.wheel,
              MacroButton.none,
              _signedWheelDelta(hookStruct.mouseData),
            ),
          _ => (null, MacroButton.none, 0),
        };
        if (type != null) {
          _append(MacroEvent(
            type: type,
            button: button,
            x: hookStruct.pt.x,
            y: hookStruct.pt.y,
            wheelDelta: wheelDelta,
          ));
        }
      }
    }
    return CallNextHookEx(_mouseHook, nCode, wParam, lParam);
  }

  static int _signedWheelDelta(int mouseData) {
    final hi = (mouseData >> 16) & 0xFFFF;
    return hi >= 0x8000 ? hi - 0x10000 : hi;
  }

  static int _onKeyboardHook(int nCode, int wParam, int lParam) {
    if (nCode == 0 && _recording && _recordKeyboard) {
      final hookStruct =
          Pointer<_KbdllHookStruct>.fromAddress(lParam).ref;
      if (!isInjectedKeyboardEvent(hookStruct.flags)) {
        final type = switch (wParam) {
          0x0100 => MacroEventType.keyDown,
          0x0104 => MacroEventType.keyDown,
          0x0101 => MacroEventType.keyUp,
          0x0105 => MacroEventType.keyUp,
          _ => null,
        };
        if (type != null) {
          _append(MacroEvent(
            type: type,
            virtualKey: hookStruct.vkCode,
            scanCode: hookStruct.scanCode,
          ));
        }
      }
    }
    return CallNextHookEx(_keyboardHook, nCode, wParam, lParam);
  }

  /// Stops recording and returns the captured events with move events
  /// coalesced to at most one per [kMacroMinMoveIntervalMs].
  static List<MacroEvent> stop() {
    if (!_recording) return const [];
    _recording = false;
    _uninstallHooks();
    final raw = List<MacroEvent>.of(_buffer);
    _buffer.clear();
    return coalesceMacroEvents(raw);
  }

  static void dispose() {
    if (!_recording) return;
    _recording = false;
    _uninstallHooks();
    _buffer.clear();
  }
}
