import 'dart:async';
import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

import 'clicker_engine_io.dart';
import 'macro_models.dart';

// `timeBeginPeriod`/`timeEndPeriod` are not in the win32 package; declare
// them here. Playback raises the system timer resolution to 1 ms for its
// duration (and restores it afterwards) because the default ~15.6 ms
// granularity would visibly distort fast recordings.
typedef _TimeBeginPeriodNative = Uint32 Function(Uint32 uPeriod);
typedef _TimeBeginPeriodDart = int Function(int uPeriod);
typedef _TimeEndPeriodNative = Uint32 Function(Uint32 uPeriod);
typedef _TimeEndPeriodDart = int Function(int uPeriod);

final _winmm = DynamicLibrary.open('winmm.dll');
final _timeBeginPeriod =
    _winmm.lookupFunction<_TimeBeginPeriodNative, _TimeBeginPeriodDart>(
        'timeBeginPeriod');
final _timeEndPeriod =
    _winmm.lookupFunction<_TimeEndPeriodNative, _TimeEndPeriodDart>(
        'timeEndPeriod');

/// Sends recorded macro events back through Win32 `SendInput`.
class MacroSender {
  const MacroSender._();

  static void _beginTimerResolution() => _timeBeginPeriod(1);
  static void _endTimerResolution() => _timeEndPeriod(1);

  /// Runs [body] with 1 ms timer resolution where available.
  static T withTimerResolution<T>(T Function() body) {
    _beginTimerResolution();
    try {
      return body();
    } finally {
      _endTimerResolution();
    }
  }

  static void send(MacroEvent event) {
    switch (event.type) {
      case MacroEventType.move:
        _sendMouse(
          flags: MOUSEEVENTF_MOVE | MOUSEEVENTF_ABSOLUTE,
          x: event.x,
          y: event.y,
          mouseData: 0,
        );
      case MacroEventType.down:
        _sendMouse(flags: _buttonFlags(event.button, down: true), x: 0, y: 0, mouseData: 0);
      case MacroEventType.up:
        _sendMouse(flags: _buttonFlags(event.button, down: false), x: 0, y: 0, mouseData: 0);
      case MacroEventType.wheel:
        if (event.wheelDelta != 0) {
          _sendMouse(
            flags: MOUSEEVENTF_WHEEL,
            x: 0,
            y: 0,
            mouseData: event.wheelDelta & 0xFFFF,
          );
        }
      case MacroEventType.keyDown:
        _sendKeyboard(event.virtualKey, keyUp: false);
      case MacroEventType.keyUp:
        _sendKeyboard(event.virtualKey, keyUp: true);
    }
  }

  static int _buttonFlags(MacroButton button, {required bool down}) {
    return switch (button) {
      MacroButton.left => down ? MOUSEEVENTF_LEFTDOWN : MOUSEEVENTF_LEFTUP,
      MacroButton.middle =>
        down ? MOUSEEVENTF_MIDDLEDOWN : MOUSEEVENTF_MIDDLEUP,
      MacroButton.right =>
        down ? MOUSEEVENTF_RIGHTDOWN : MOUSEEVENTF_RIGHTUP,
      MacroButton.x1 => down ? MOUSEEVENTF_XDOWN : MOUSEEVENTF_XUP,
      MacroButton.x2 => down ? MOUSEEVENTF_XDOWN : MOUSEEVENTF_XUP,
      MacroButton.none => down ? MOUSEEVENTF_LEFTDOWN : MOUSEEVENTF_LEFTUP,
    };
  }

  static void _sendMouse({
    required int flags,
    required int x,
    required int y,
    required int mouseData,
  }) {
    final input = calloc<INPUT>();
    try {
      input.ref.type = INPUT_MOUSE;
      input.ref.mi.dx = x;
      input.ref.mi.dy = y;
      input.ref.mi.mouseData = mouseData;
      input.ref.mi.dwFlags = flags;
      input.ref.mi.time = 0;
      input.ref.mi.dwExtraInfo = 0;
      SendInput(1, input, sizeOf<INPUT>());
    } finally {
      calloc.free(input);
    }
  }

  static void _sendKeyboard(int virtualKey, {required bool keyUp}) {
    if (virtualKey == 0) return;
    final input = calloc<INPUT>();
    try {
      input.ref.type = INPUT_KEYBOARD;
      input.ref.ki.wVk = virtualKey;
      input.ref.ki.wScan = 0;
      input.ref.ki.dwFlags = keyUp ? KEYEVENTF_KEYUP : 0;
      input.ref.ki.time = 0;
      input.ref.ki.dwExtraInfo = 0;
      SendInput(1, input, sizeOf<INPUT>());
    } finally {
      calloc.free(input);
    }
  }
}

/// Abstraction over "wait until [duration] has elapsed" so tests can drive
/// playback with a fake clock instead of real timers.
abstract interface class MacroClock {
  Future<void> wait(Duration duration);
  bool get isCancelled;
  void cancel();
}

class _TimerMacroClock implements MacroClock {
  Timer? _timer;
  Completer<void>? _completer;

  @override
  bool get isCancelled => _completer == null;

 ous @override
  Future<void> wait(Duration duration) {
    final completer = Completer<void>();
    _completer = completer;
    if (duration <= Duration.zero) {
      return Future.value();
    }
    _timer = Timer(duration, () {
      if (!completer.isCompleted) completer.complete();
    });
    return completer.future;
  }

  @override
  void cancel() {
    _timer?.cancel();
    _timer = null;
    final completer = _completer;
    _completer = null;
    if (completer != null && !completer.isCompleted) completer.complete();
  }
}

/// Replays a [RecordedMacro] through [MacroSender], scheduling each event
/// against a [Stopwatch] so timer jitter does not accumulate: every event
/// waits only for the *remaining* time until its target instant.
class MacroPlayer {
  MacroPlayer({
    required void Function(MacroEvent event) sender,
    MacroClock? clock,
    int Function()? nowMs,
  })  : _sender = sender,
        _clock = clock ?? _TimerMacroClock(),
        _nowMs = nowMs ?? _defaultNowMs;

  final void Function(MacroEvent event) _sender;
  final MacroClock _clock;
  final int Function() _nowMs;

  bool _playing = false;
  bool _cancelled = false;

  bool get isPlaying => _playing;

  static int _defaultNowMs() => DateTime.now().millisecondsSinceEpoch;

  /// Cumulative absolute time (ms) each event should fire at, given the
  /// recorded per-event delays.
  static List<int> scheduleTimes(List<MacroEvent> events) {
    final times = <int>[];
    var total = 0;
    for (final e in events) {
      total += e.delayMs;
      times.add(total);
    }
    return times;
  }

  /// Milliseconds of *recorded* time to wait for a delay at [speed].
  /// Delays below 1 ms after scaling still fire immediately (0).
  static int scaledDelayMs(int delayMs, double speed) {
    if (speed <= 0) return delayMs;
    return (delayMs / speed).round();
  }

  /// Plays [macro] [loopMode]-wise at [speed]. Returns when playback
  /// finishes or [stop] is called. Restores the cursor position captured
  /// at the start, mirroring `ClickerEngine.click`.
  Future<void> play(
    RecordedMacro macro, {
    required double speed,
    required MacroLoopMode loopMode,
    required int loopCount,
  }) async {
    if (_playing || macro.events.isEmpty) return;
    _playing = true;
    _cancelled = false;

    final stopwatch = Stopwatch()..start();
    final startMs = _nowMs();
    final savedCursor = ClickerEngine.cursorPosition;

    var iteration = 0;
    try {
      while (!_cancelled) {
        iteration++;
        final times = scheduleTimes(macro.events);
        final baseMs = iteration == 1 ? 0 : times.last;
        for (var i = 0; i < macro.events.length; i++) {
          if (_cancelled) break;
          final targetMs = ((baseMs + times[i]) / speed).round();
          final elapsed = stopwatch.elapsedMilliseconds;
          final remaining = targetMs - elapsed;
          if (remaining > 0) {
            await _clock.wait(Duration(milliseconds: remaining));
          }
          if (_cancelled) break;
          _sender(macro.events[i]);
        }
        if (_cancelled) break;
        switch (loopMode) {
          case MacroLoopMode.once:
            break;
          case MacroLoopMode.times:
            if (iteration >= loopCount) break;
            // Keep scheduling against the same stopwatch so loop N does
            // not drift relative to where loop N-1 started.
            continue;
          case MacroLoopMode.untilStopped:
            continue;
        }
        break;
      }
    } finally {
      stopwatch.stop();
      _playing = false;
      if (savedCursor != null) {
        // Move back without ClickerEngine.click's own save/restore dance.
        _restoreCursor(savedCursor);
      }
      _clock.cancel();
    }
  }

  void _restoreCursor(ClickPoint point) {
    // SetCursorPos is exposed by the win32 package; go through the same
    // call ClickerEngine.click uses.
    SetCursorPos(point.x, point.y);
  }

  /// Stops playback at the next scheduling point. Safe to call when idle.
  void stop() {
    _cancelled = true;
    _clock.cancel();
  }
}
