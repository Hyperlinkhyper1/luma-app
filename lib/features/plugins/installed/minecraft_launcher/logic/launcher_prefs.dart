import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'external_instance_import.dart';
import 'library_view.dart';
import 'mc_paths.dart';

/// What luma's own window does once a game has started.
enum AfterLaunch { keep, minimize, hide }

/// Who starts the game: luma, or another launcher with its own sign-in.
enum PlayWith {
  luma,
  officialLauncher,
  prism(ExternalLauncher.prism),
  multiMc(ExternalLauncher.multiMc),
  modrinth(ExternalLauncher.modrinth),
  atLauncher(ExternalLauncher.atLauncher),
  curseForge(ExternalLauncher.curseForge);

  const PlayWith([this.other]);

  /// The launcher an instance's files move to, null for luma itself and for
  /// Mojang's launcher, which plays from luma's folder.
  final ExternalLauncher? other;

  static PlayWith of(ExternalLauncher launcher) =>
      values.firstWhere((v) => v.other == launcher);
}

/// How Browse lays out its search results.
enum BrowseView { list, tiles }

/// The launcher's own settings: what a new instance starts with, what
/// happens to the window while playing, and how the library was last sorted.
@immutable
class LauncherPrefs {
  const LauncherPrefs({
    this.minMemoryMb = 1024,
    this.maxMemoryMb = 4096,
    this.resolutionWidth = 854,
    this.resolutionHeight = 480,
    this.fullscreen = false,
    this.jvmArgs = '',
    this.afterLaunch = AfterLaunch.keep,
    this.reopenAfterGame = true,
    this.sort = LibrarySort.lastPlayed,
    this.group = LibraryGroup.none,
    this.lumaClient = true,
    this.lumaClientOff = const {},
    this.shareKeybinds = false,
    this.shareGameSettings = false,
    this.sharedSettingsOff = const {},
    this.keyArt = true,
    this.browseView = BrowseView.list,
    this.playWith = PlayWith.luma,
  });

  factory LauncherPrefs.fromJson(Map<String, dynamic> json) {
    const fallback = LauncherPrefs();
    int whole(String key, int other, int min, int max) {
      final value = json[key];
      return value is int && value >= min && value <= max ? value : other;
    }

    T named<T extends Enum>(String key, List<T> values, T other) =>
        values.where((v) => v.name == json[key]).firstOrNull ?? other;

    final maxMemory = whole('maxMemoryMb', fallback.maxMemoryMb, 512, 131072);
    final minMemory = whole('minMemoryMb', fallback.minMemoryMb, 256, 131072);
    return LauncherPrefs(
      minMemoryMb: minMemory > maxMemory ? maxMemory : minMemory,
      maxMemoryMb: maxMemory,
      resolutionWidth: whole(
        'resolutionWidth',
        fallback.resolutionWidth,
        320,
        16384,
      ),
      resolutionHeight: whole(
        'resolutionHeight',
        fallback.resolutionHeight,
        240,
        16384,
      ),
      fullscreen: json['fullscreen'] == true,
      jvmArgs: json['jvmArgs'] is String ? json['jvmArgs'] as String : '',
      afterLaunch: named(
        'afterLaunch',
        AfterLaunch.values,
        fallback.afterLaunch,
      ),
      reopenAfterGame: json['reopenAfterGame'] != false,
      sort: named('sort', LibrarySort.values, fallback.sort),
      group: named('group', LibraryGroup.values, fallback.group),
      lumaClient: json['lumaClient'] != false,
      lumaClientOff: switch (json['lumaClientOff']) {
        final List<dynamic> ids => ids.whereType<String>().toSet(),
        _ => const {},
      },
      shareKeybinds: json['shareKeybinds'] == true,
      shareGameSettings: json['shareGameSettings'] == true,
      sharedSettingsOff: switch (json['sharedSettingsOff']) {
        final List<dynamic> ids => ids.whereType<String>().toSet(),
        _ => const {},
      },
      keyArt: json['keyArt'] != false,
      browseView: named('browseView', BrowseView.values, fallback.browseView),
      playWith: named('playWith', PlayWith.values, fallback.playWith),
    );
  }

  final int minMemoryMb;
  final int maxMemoryMb;
  final int resolutionWidth;
  final int resolutionHeight;
  final bool fullscreen;
  final String jvmArgs;
  final AfterLaunch afterLaunch;

  /// Bring the window back when the last game closes, if [afterLaunch] put
  /// it away.
  final bool reopenAfterGame;
  final LibrarySort sort;
  final LibraryGroup group;

  /// Start instances that can take it with the Luma Client.
  final bool lumaClient;

  /// Ids of the instances that start without it all the same.
  final Set<String> lumaClientOff;

  /// Share Minecraft keybinds (`key_*` in `options.txt`) across instances.
  final bool shareKeybinds;

  /// Share general Minecraft settings (`options.txt` and Luma Client config)
  /// across instances.
  final bool shareGameSettings;

  /// Ids of the instances that keep their own in-game settings.
  final Set<String> sharedSettingsOff;

  /// Show Mojang's update art on Home, fetched from minecraft.net.
  final bool keyArt;
  final BrowseView browseView;
  final PlayWith playWith;

  bool usesLumaClient(String instanceId) =>
      lumaClient && !lumaClientOff.contains(instanceId);

  bool get hasSharedSettings => shareKeybinds || shareGameSettings;

  bool usesSharedSettings(String instanceId) =>
      hasSharedSettings && !sharedSettingsOff.contains(instanceId);

  bool usesSharedKeybinds(String instanceId) =>
      shareKeybinds && !sharedSettingsOff.contains(instanceId);

  bool usesSharedGameSettings(String instanceId) =>
      shareGameSettings && !sharedSettingsOff.contains(instanceId);

  LauncherPrefs copyWith({
    int? minMemoryMb,
    int? maxMemoryMb,
    int? resolutionWidth,
    int? resolutionHeight,
    bool? fullscreen,
    String? jvmArgs,
    AfterLaunch? afterLaunch,
    bool? reopenAfterGame,
    LibrarySort? sort,
    LibraryGroup? group,
    bool? lumaClient,
    Set<String>? lumaClientOff,
    bool? shareKeybinds,
    bool? shareGameSettings,
    Set<String>? sharedSettingsOff,
    bool? keyArt,
    BrowseView? browseView,
    PlayWith? playWith,
  }) => LauncherPrefs(
    minMemoryMb: minMemoryMb ?? this.minMemoryMb,
    maxMemoryMb: maxMemoryMb ?? this.maxMemoryMb,
    resolutionWidth: resolutionWidth ?? this.resolutionWidth,
    resolutionHeight: resolutionHeight ?? this.resolutionHeight,
    fullscreen: fullscreen ?? this.fullscreen,
    jvmArgs: jvmArgs ?? this.jvmArgs,
    afterLaunch: afterLaunch ?? this.afterLaunch,
    reopenAfterGame: reopenAfterGame ?? this.reopenAfterGame,
    sort: sort ?? this.sort,
    group: group ?? this.group,
    lumaClient: lumaClient ?? this.lumaClient,
    lumaClientOff: lumaClientOff ?? this.lumaClientOff,
    shareKeybinds: shareKeybinds ?? this.shareKeybinds,
    shareGameSettings: shareGameSettings ?? this.shareGameSettings,
    sharedSettingsOff: sharedSettingsOff ?? this.sharedSettingsOff,
    keyArt: keyArt ?? this.keyArt,
    browseView: browseView ?? this.browseView,
    playWith: playWith ?? this.playWith,
  );

  Map<String, dynamic> toJson() => {
    'minMemoryMb': minMemoryMb,
    'maxMemoryMb': maxMemoryMb,
    'resolutionWidth': resolutionWidth,
    'resolutionHeight': resolutionHeight,
    'fullscreen': fullscreen,
    'jvmArgs': jvmArgs,
    'afterLaunch': afterLaunch.name,
    'reopenAfterGame': reopenAfterGame,
    'sort': sort.name,
    'group': group.name,
    'lumaClient': lumaClient,
    'lumaClientOff': lumaClientOff.toList(),
    'shareKeybinds': shareKeybinds,
    'shareGameSettings': shareGameSettings,
    'sharedSettingsOff': sharedSettingsOff.toList(),
    'keyArt': keyArt,
    'browseView': browseView.name,
    'playWith': playWith.name,
  };
}

/// Keeps [LauncherPrefs] in `minecraft/launcher_settings.json`, on this
/// device only: memory and window sizes belong to the machine.
class LauncherPrefsStore extends ChangeNotifier {
  LauncherPrefsStore();
  static final LauncherPrefsStore instance = LauncherPrefsStore();

  LauncherPrefs _value = const LauncherPrefs();
  bool _loaded = false;
  Future<void>? _pendingWrite;

  LauncherPrefs get value => _value;

  /// Whether [value] is the saved one yet, rather than the defaults.
  bool get loaded => _loaded;

  static Future<File> _file() async {
    final root = await McPaths.root();
    return File('${root.path}${Platform.pathSeparator}launcher_settings.json');
  }

  Future<LauncherPrefs> load() async {
    if (_loaded) return _value;
    try {
      final file = await _file();
      if (await file.exists()) {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map<String, dynamic> && !_loaded) {
          _value = LauncherPrefs.fromJson(decoded);
        }
      }
    } catch (_) {
      // An unreadable settings file falls back to the defaults.
    }
    if (!_loaded) {
      _loaded = true;
      notifyListeners();
    }
    return _value;
  }

  Future<void> save(LauncherPrefs prefs) {
    _value = prefs;
    _loaded = true;
    notifyListeners();
    final previous = _pendingWrite ?? Future<void>.value();
    late final Future<void> current;
    current = previous.then((_) async {
      try {
        (await _file()).writeAsStringSync(jsonEncode(prefs.toJson()));
      } on FileSystemException {
        // The change still holds until luma closes.
      } finally {
        if (identical(_pendingWrite, current)) _pendingWrite = null;
      }
    });
    return _pendingWrite = current;
  }
}
