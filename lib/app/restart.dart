import 'dart:io';

import 'package:flutter/services.dart';

import '../features/plugins/installed/audio_tools/default_microphone.dart'
    show giveDefaultMicrophoneBack;
import '../features/plugins/installed/homescreen_editor/native/windows_desktop.dart'
    show giveWindowsTaskbarBack;

/// Ends this process and starts luma again. Does not return. Even when luma
/// can't be started it still closes, because whoever called this is done with
/// the data that is open.
Future<void> restartProcess() async {
  try {
    final exe = Platform.resolvedExecutable;
    if (Platform.isWindows) {
      giveWindowsTaskbarBack();
      await giveDefaultMicrophoneBack();
      await Process.start(exe, [
        '--after-exit=$pid',
      ], mode: ProcessStartMode.detached);
    } else if (Platform.isAndroid) {
      await const MethodChannel('luma/restart').invokeMethod<void>('restart');
    } else {
      await Process.start('/bin/sh', [
        '-c',
        r'while kill -0 "$0" 2>/dev/null; do sleep 0.2; done; exec "$1"',
        '$pid',
        exe,
      ], mode: ProcessStartMode.detached);
    }
  } finally {
    exit(0);
  }
}
