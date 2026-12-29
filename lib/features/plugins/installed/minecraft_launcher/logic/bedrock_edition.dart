import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:win32/win32.dart';

/// Minecraft for Windows, and the Preview of it that is installed next to it.
enum BedrockChannel {
  release('Microsoft.MinecraftUWP'),
  preview('Microsoft.MinecraftWindowsBeta');

  const BedrockChannel(this.package);

  /// The name of its package in the Microsoft Store.
  final String package;

  /// Stands where the id of an instance does, on Home.
  String get id => 'bedrock-$name';

  static bool isId(String? id) => values.any((c) => c.id == id);
}

/// A Bedrock Edition that is installed on this PC.
@immutable
class BedrockInstall {
  const BedrockInstall({
    required this.channel,
    required this.version,
    required this.appId,
    this.logo,
  });

  final BedrockChannel channel;

  /// As the game itself writes it: `26.71`, `1.21.121`.
  final String version;

  /// What Windows starts it by.
  final String appId;

  /// The game's own logo, in its own folder.
  final File? logo;

  static final _fullName = RegExp(r'^(.+?)_(\d+(?:\.\d+)+)_[^_]*_[^_]*_(\w+)$');
  static final _application = RegExp(r'<Application\s[^>]*?\bId="([\w.]+)"');

  /// Reads a package's full name, such as
  /// `Microsoft.MinecraftUWP_1.26.7101.0_x64__8wekyb3d8bbwe`. Null when it is
  /// some other package. [manifest] is the text of its `AppxManifest.xml`.
  static BedrockInstall? parse(
    String fullName, {
    String? manifest,
    File? logo,
  }) {
    final match = _fullName.firstMatch(fullName);
    if (match == null) return null;
    final channel = BedrockChannel.values
        .where((c) => c.package == match.group(1))
        .firstOrNull;
    if (channel == null) return null;
    final app = _application.firstMatch(manifest ?? '')?.group(1) ?? 'Game';
    return BedrockInstall(
      channel: channel,
      version: gameVersion(match.group(2)!),
      appId: '${channel.package}_${match.group(3)}!$app',
      logo: logo,
    );
  }

  /// The Store packs the last two numbers of a version together: `1.26.7101.0`
  /// is 26.71, and `1.21.12101.0` is 1.21.121. The leading 1 went in 2026.
  static String gameVersion(String packageVersion) {
    final parts = packageVersion.split('.').map(int.tryParse).toList();
    if (parts.length < 3 || parts.contains(null)) return packageVersion;
    final (major, minor, patch) = (parts[0]!, parts[1]!, parts[2]! ~/ 100);
    return major == 1 && minor >= 26 ? '$minor.$patch' : '$major.$minor.$patch';
  }
}

enum BedrockState { closed, starting, running }

/// Finds Bedrock Edition and starts it. The game comes from the Microsoft
/// Store and signs in by itself, so luma only opens it and watches whether it
/// is still there. Only on Windows.
class BedrockEdition extends ChangeNotifier {
  BedrockEdition({
    Future<List<BedrockInstall>> Function()? find,
    Set<BedrockChannel> Function()? running,
    Future<void> Function(String appId)? start,
    this.pollEvery = const Duration(seconds: 3),
    this.giveUpAfter = const Duration(minutes: 1),
  }) : _find = find ?? _findInstalled,
       _running = running ?? _runningNow,
       _start = start ?? _startApp;

  static BedrockEdition instance = BedrockEdition();

  /// Minecraft for Windows in the Microsoft Store.
  static final storePage = Uri.parse(
    'ms-windows-store://pdp/?productid=9NBLGGH2JHXJ',
  );

  final Future<List<BedrockInstall>> Function() _find;
  final Set<BedrockChannel> Function() _running;
  final Future<void> Function(String appId) _start;
  final Duration pollEvery;

  /// How long the game may take to appear.
  final Duration giveUpAfter;

  List<BedrockInstall>? _installed;
  final Map<BedrockChannel, BedrockState> _states = {};
  final Map<BedrockChannel, Future<void>> _closing = {};

  /// Null until the first [refresh] is done.
  List<BedrockInstall>? get installed => _installed;

  BedrockState stateOf(BedrockChannel channel) =>
      _states[channel] ?? BedrockState.closed;

  bool get isRunning => _states.values.contains(BedrockState.running);

  /// Looks again at what is installed and whether it is open.
  Future<void> refresh() async {
    final found = await _find();
    final open = found.isEmpty ? const <BedrockChannel>{} : _running();
    _installed = found;
    for (final channel in open) {
      if (stateOf(channel) == BedrockState.closed) _follow(channel);
    }
    notifyListeners();
  }

  /// Opens the game and waits until it is there. False when it never came.
  Future<bool> launch(BedrockInstall install) async {
    final channel = install.channel;
    if (stateOf(channel) != BedrockState.closed) return true;
    _set(channel, BedrockState.starting);
    try {
      await _start(install.appId);
      final waited = Stopwatch()..start();
      while (!_running().contains(channel)) {
        if (waited.elapsed >= giveUpAfter) {
          _set(channel, BedrockState.closed);
          return false;
        }
        await Future<void>.delayed(pollEvery);
      }
    } on ProcessException {
      _set(channel, BedrockState.closed);
      return false;
    }
    _follow(channel);
    return true;
  }

  /// Done once the game is closed.
  Future<void> closed(BedrockChannel channel) =>
      _closing[channel] ?? Future.value();

  void _follow(BedrockChannel channel) {
    final done = Completer<void>();
    _closing[channel] = done.future;
    _set(channel, BedrockState.running);
    Timer.periodic(pollEvery, (timer) {
      if (_running().contains(channel)) return;
      timer.cancel();
      _closing.remove(channel);
      _set(channel, BedrockState.closed);
      done.complete();
    });
  }

  void _set(BedrockChannel channel, BedrockState state) {
    _states[channel] = state;
    notifyListeners();
  }

  static Future<void> _startApp(String appId) => Process.start('explorer.exe', [
    'shell:AppsFolder\\$appId',
  ], mode: ProcessStartMode.detached);

  /// Windows keeps a list of the user's own Store apps in the registry.
  static const _packages =
      r'Software\Classes\Local Settings\Software\Microsoft\Windows'
      r'\CurrentVersion\AppModel\Repository\Packages';

  static Future<List<BedrockInstall>> _findInstalled() async {
    if (!Platform.isWindows) return const [];
    final found = <BedrockInstall>[];
    for (final (name, folder) in _packagesOf(BedrockChannel.values)) {
      String? manifest;
      File? logo;
      if (folder != null) {
        try {
          manifest = await File('$folder\\AppxManifest.xml').readAsString();
          final file = File('$folder\\LargeLogo.png');
          if (await file.exists()) logo = file;
        } on FileSystemException {
          // Windows can keep that folder to itself.
        }
      }
      final install = BedrockInstall.parse(
        name,
        manifest: manifest,
        logo: logo,
      );
      if (install != null) found.add(install);
    }
    return found..sort((a, b) => a.channel.index.compareTo(b.channel.index));
  }

  static List<(String name, String? folder)> _packagesOf(
    List<BedrockChannel> channels,
  ) => using((arena) {
    final key = arena<HKEY>();
    if (RegOpenKeyEx(
          HKEY_CURRENT_USER,
          _packages.toNativeUtf16(allocator: arena),
          0,
          KEY_READ,
          key,
        ) !=
        ERROR_SUCCESS) {
      return const [];
    }
    final found = <(String, String?)>[];
    try {
      const longest = 256;
      final name = arena<Uint16>(longest).cast<Utf16>();
      final length = arena<DWORD>();
      for (var i = 0; ; i++) {
        length.value = longest;
        final result = RegEnumKeyEx(
          key.value,
          i,
          name,
          length,
          nullptr,
          nullptr,
          nullptr,
          nullptr,
        );
        if (result != ERROR_SUCCESS) break;
        final package = name.toDartString(length: length.value);
        if (!channels.any((c) => package.startsWith('${c.package}_'))) continue;
        found.add((package, _folderOf(key.value, package, arena)));
      }
    } finally {
      RegCloseKey(key.value);
    }
    return found;
  });

  static String? _folderOf(int packages, String package, Arena arena) {
    const bytes = 2048;
    final buffer = arena<Uint8>(bytes).cast<Utf16>();
    final size = arena<DWORD>()..value = bytes;
    final result = RegGetValue(
      packages,
      package.toNativeUtf16(allocator: arena),
      'PackageRootFolder'.toNativeUtf16(allocator: arena),
      RRF_RT_REG_SZ,
      nullptr,
      buffer,
      size,
    );
    return result == ERROR_SUCCESS ? buffer.toDartString() : null;
  }

  /// Which one a running program is, by the path of its file. Both have the
  /// same name, but the Preview is in a folder that says so, whether the Store
  /// or the Xbox app put it there.
  static BedrockChannel? channelOf(String programPath) {
    final path = programPath.toLowerCase();
    if (!path.endsWith(r'\minecraft.windows.exe')) return null;
    return path.contains('windowsbeta') || path.contains('preview')
        ? BedrockChannel.preview
        : BedrockChannel.release;
  }

  static Set<BedrockChannel> _runningNow() {
    if (!Platform.isWindows) return const {};
    return using((arena) {
      const most = 8192;
      final ids = arena<DWORD>(most);
      final used = arena<DWORD>();
      if (EnumProcesses(ids, most * sizeOf<DWORD>(), used) == 0) {
        return const {};
      }
      const queryLimitedInformation = 0x1000;
      const longest = 1024;
      final path = arena<Uint16>(longest).cast<Utf16>();
      final length = arena<DWORD>();
      final running = <BedrockChannel>{};
      for (var i = 0; i < used.value ~/ sizeOf<DWORD>(); i++) {
        final process = OpenProcess(queryLimitedInformation, FALSE, ids[i]);
        if (process == 0) continue;
        length.value = longest;
        if (QueryFullProcessImageName(process, 0, path, length) != 0) {
          final channel = channelOf(path.toDartString(length: length.value));
          if (channel != null) running.add(channel);
        }
        CloseHandle(process);
      }
      return running;
    });
  }
}
