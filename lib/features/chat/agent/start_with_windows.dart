import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

/// Passed by Windows at sign-in, so luma starts in the tray without opening
/// its window. The runner (`flutter_window.cpp`) looks for the same word.
const kStartHiddenArgument = '--background';

/// Whether Windows starts luma when the user signs in. The entry is the
/// current user's own `Run` key, which the uninstaller removes.
abstract final class StartWithWindows {
  static const _key = r'Software\Microsoft\Windows\CurrentVersion\Run';
  static const _name = 'luma';

  static bool get supported => Platform.isWindows;

  static bool get enabled {
    if (!supported) return false;
    return using((arena) {
      final result = RegGetValue(
        HKEY_CURRENT_USER,
        _key.toNativeUtf16(allocator: arena),
        _name.toNativeUtf16(allocator: arena),
        RRF_RT_REG_SZ,
        nullptr,
        nullptr,
        nullptr,
      );
      return result == ERROR_SUCCESS;
    });
  }

  /// Returns whether the change was made.
  static bool set(bool on) {
    if (!supported) return false;
    return using((arena) {
      final key = _key.toNativeUtf16(allocator: arena);
      final name = _name.toNativeUtf16(allocator: arena);
      if (!on) {
        final result = RegDeleteKeyValue(HKEY_CURRENT_USER, key, name);
        return result == ERROR_SUCCESS || result == ERROR_FILE_NOT_FOUND;
      }
      final command = '"${Platform.resolvedExecutable}" $kStartHiddenArgument';
      return RegSetKeyValue(
            HKEY_CURRENT_USER,
            key,
            name,
            REG_SZ,
            command.toNativeUtf16(allocator: arena),
            (command.length + 1) * 2,
          ) ==
          ERROR_SUCCESS;
    });
  }
}
