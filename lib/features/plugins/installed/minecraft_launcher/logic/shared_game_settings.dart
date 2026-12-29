import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../data/minecraft_launcher_database.dart';
import 'launcher_prefs.dart';
import 'luma_client.dart';
import 'mc_paths.dart';

/// How many shared settings are stored launcher-wide right now.
@immutable
class SharedSettingsSummary {
  const SharedSettingsSummary({
    required this.keybindCount,
    required this.generalSettingCount,
    required this.hasLumaClientSettings,
  });

  static const empty = SharedSettingsSummary(
    keybindCount: 0,
    generalSettingCount: 0,
    hasLumaClientSettings: false,
  );

  final int keybindCount;
  final int generalSettingCount;
  final bool hasLumaClientSettings;

  bool get isEmpty =>
      keybindCount == 0 && generalSettingCount == 0 && !hasLumaClientSettings;
}

/// Snapshot of an instance's in-game settings right before the game started,
/// so only keys the player changed (or brand-new keys) are merged back on exit.
@immutable
class LaunchSettingsSnapshot {
  const LaunchSettingsSnapshot({
    required this.optionsBefore,
    required this.clientConfigBefore,
  });

  static const empty = LaunchSettingsSnapshot(
    optionsBefore: {},
    clientConfigBefore: {},
  );

  final Map<String, String> optionsBefore;
  final Map<String, dynamic> clientConfigBefore;
}

/// Keeps launcher-wide Minecraft keybinds and general settings in
/// `<app support>/minecraft/shared_options.txt` (and Luma Client settings in
/// `shared_luma_client.json`), syncing them into instances before launch and
/// merging changes back when the game closes.
class SharedGameSettings {
  const SharedGameSettings._();

  static const sharedOptionsFileName = 'shared_options.txt';
  static const sharedClientConfigFileName = 'shared_luma_client.json';

  /// Keys in `options.txt` that belong to a single instance and are never
  /// overwritten from another instance.
  static const perInstanceOptionKeys = {
    'version',
    'resourcePacks',
    'incompatibleResourcePacks',
    'lastServer',
  };

  /// Keys in `config/luma-client.json` that belong to a single instance or
  /// transient sync state.
  static const perInstanceClientConfigKeys = {
    'serversJoined',
    'takeBackOutfit',
  };

  /// Bumped whenever the shared files change so UI cards can refresh.
  static final ValueNotifier<int> changes = ValueNotifier<int>(0);

  static Future<void>? _writeQueue;

  static Future<T> _serialized<T>(Future<T> Function() action) async {
    final previous = _writeQueue;
    final done = Completer<void>();
    _writeQueue = done.future;
    try {
      if (previous != null) await previous;
      return await action();
    } finally {
      if (identical(_writeQueue, done.future)) _writeQueue = null;
      done.complete();
    }
  }

  static bool isKeybindKey(String key) => key.startsWith('key_');

  static bool isPerInstanceOptionKey(String key) =>
      perInstanceOptionKeys.contains(key);

  static bool isGeneralOptionKey(String key) =>
      !isKeybindKey(key) && !isPerInstanceOptionKey(key);

  /// Parses Minecraft's `options.txt` (`key:value`, splitting on the first
  /// colon because values like server addresses and resource packs hold colons).
  static Map<String, String> parseOptions(String content) {
    final result = <String, String>{};
    for (final line in const LineSplitter().convert(content)) {
      if (line.isEmpty) continue;
      final colon = line.indexOf(':');
      if (colon <= 0) continue;
      final key = line.substring(0, colon);
      final value = line.substring(colon + 1);
      result[key] = value;
    }
    return result;
  }

  static String formatOptions(Map<String, String> options) {
    if (options.isEmpty) return '';
    final buffer = StringBuffer();
    for (final entry in options.entries) {
      buffer
        ..write(entry.key)
        ..write(':')
        ..write(entry.value)
        ..writeln();
    }
    return buffer.toString();
  }

  /// Merges the enabled parts of [sharedOptions] into [instanceOptions],
  /// keeping the instance's own per-instance keys intact. When creating a new
  /// `options.txt` without a `version` line, copies the shared `version` so
  /// Minecraft does not treat modern option values as legacy version 0.
  static Map<String, String> mergeIntoInstance({
    required Map<String, String> instanceOptions,
    required Map<String, String> sharedOptions,
    required bool includeKeybinds,
    required bool includeGeneral,
  }) {
    final result = Map<String, String>.of(instanceOptions);
    if ((!includeKeybinds && !includeGeneral) || sharedOptions.isEmpty) {
      return result;
    }
    final additions = <String, String>{};
    for (final entry in sharedOptions.entries) {
      final key = entry.key;
      if (isPerInstanceOptionKey(key)) continue;
      if (includeKeybinds && isKeybindKey(key)) {
        additions[key] = entry.value;
      } else if (includeGeneral && isGeneralOptionKey(key)) {
        additions[key] = entry.value;
      }
    }
    if (additions.isEmpty) return result;
    if (!result.containsKey('version')) {
      final sharedVersion = sharedOptions['version'];
      if (sharedVersion != null && sharedVersion.isNotEmpty) {
        final withVersion = <String, String>{'version': sharedVersion};
        withVersion.addAll(result);
        withVersion.addAll(additions);
        return withVersion;
      }
    }
    result.addAll(additions);
    return result;
  }

  /// Merges [afterOptions] from an instance into [sharedOptions].
  ///
  /// When [beforeOptions] is provided (post-session capture), only keys that
  /// changed during the session or are not yet in [sharedOptions] are written,
  /// so concurrent instances and mod keybinds from other packs are preserved.
  /// When [beforeOptions] is null (explicit copy from an instance), all enabled
  /// categories in [sharedOptions] are replaced by [afterOptions].
  static Map<String, String> mergeIntoShared({
    required Map<String, String> sharedOptions,
    required Map<String, String> afterOptions,
    Map<String, String>? beforeOptions,
    required bool includeKeybinds,
    required bool includeGeneral,
  }) {
    if ((!includeKeybinds && !includeGeneral) || afterOptions.isEmpty) {
      return Map<String, String>.of(sharedOptions);
    }
    final result = <String, String>{};
    if (beforeOptions == null) {
      for (final entry in sharedOptions.entries) {
        final key = entry.key;
        if (key == 'version') continue;
        if (includeKeybinds && isKeybindKey(key)) continue;
        if (includeGeneral && isGeneralOptionKey(key)) continue;
        result[key] = entry.value;
      }
    } else {
      result.addAll(sharedOptions);
    }

    var touched = false;
    for (final entry in afterOptions.entries) {
      final key = entry.key;
      if (isPerInstanceOptionKey(key)) continue;
      final wanted =
          (includeKeybinds && isKeybindKey(key)) ||
          (includeGeneral && isGeneralOptionKey(key));
      if (!wanted) continue;
      final shouldWrite =
          beforeOptions == null ||
          !sharedOptions.containsKey(key) ||
          beforeOptions[key] != entry.value;
      if (shouldWrite) {
        result[key] = entry.value;
        touched = true;
      }
    }

    final afterVersion = afterOptions['version'];
    if (afterVersion != null &&
        afterVersion.isNotEmpty &&
        (touched || result.isNotEmpty)) {
      if (beforeOptions == null) {
        result['version'] = afterVersion;
      } else {
        final existingNum = int.tryParse(result['version'] ?? '');
        final afterNum = int.tryParse(afterVersion);
        if (existingNum == null ||
            (afterNum != null && afterNum > existingNum)) {
          result['version'] = afterVersion;
        }
      }
    }
    return result;
  }

  /// Merges shared Luma Client config into an instance's config, keeping
  /// per-instance keys intact.
  static Map<String, dynamic> mergeClientConfigIntoInstance({
    required Map<String, dynamic> instanceConfig,
    required Map<String, dynamic> sharedConfig,
  }) {
    final result = _deepCopyMap(instanceConfig);
    if (sharedConfig.isEmpty) return result;
    for (final entry in sharedConfig.entries) {
      if (perInstanceClientConfigKeys.contains(entry.key)) continue;
      result[entry.key] = _deepCopyValue(entry.value);
    }
    return result;
  }

  /// Merges an instance's Luma Client config into the shared config.
  static Map<String, dynamic> mergeClientConfigIntoShared({
    required Map<String, dynamic> sharedConfig,
    required Map<String, dynamic> afterConfig,
    Map<String, dynamic>? beforeConfig,
  }) {
    if (afterConfig.isEmpty) return _deepCopyMap(sharedConfig);
    final result = beforeConfig == null
        ? <String, dynamic>{}
        : _deepCopyMap(sharedConfig);
    for (final entry in afterConfig.entries) {
      if (perInstanceClientConfigKeys.contains(entry.key)) continue;
      final shouldWrite =
          beforeConfig == null ||
          !sharedConfig.containsKey(entry.key) ||
          jsonEncode(beforeConfig[entry.key]) != jsonEncode(entry.value);
      if (shouldWrite) {
        result[entry.key] = _deepCopyValue(entry.value);
      }
    }
    return result;
  }

  static Future<File> _sharedOptionsFile(Directory? root) async {
    final dir = root ?? await McPaths.root();
    return File('${dir.path}${Platform.pathSeparator}$sharedOptionsFileName');
  }

  static Future<File> _sharedClientConfigFile(Directory? root) async {
    final dir = root ?? await McPaths.root();
    return File(
      '${dir.path}${Platform.pathSeparator}$sharedClientConfigFileName',
    );
  }

  static File _instanceOptionsFile(Directory instanceDir) =>
      File('${instanceDir.path}${Platform.pathSeparator}options.txt');

  static File _instanceClientConfigFile(Directory instanceDir) => File(
    '${instanceDir.path}${Platform.pathSeparator}config'
    '${Platform.pathSeparator}luma-client.json',
  );

  static Future<Map<String, String>> _readOptionsFile(File file) async =>
      await _tryOptionsFile(file) ?? {};

  /// Null when it is there but can't be read, for instance because it is
  /// locked. Then it must not be written either: everything in it would go.
  static Future<Map<String, String>?> _tryOptionsFile(File file) async {
    try {
      if (!await file.exists()) return {};
      final bytes = await file.readAsBytes();
      return parseOptions(utf8.decode(bytes, allowMalformed: true));
    } on FileSystemException {
      return null;
    }
  }

  static Future<Map<String, dynamic>> _readJsonMap(File file) async =>
      await _tryJsonMap(file) ?? {};

  /// Null in the same case as with [_tryOptionsFile].
  static Future<Map<String, dynamic>?> _tryJsonMap(File file) async {
    try {
      if (!await file.exists()) return {};
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map<String, dynamic>) return decoded;
    } on FormatException {
      // Corrupt or half-written file: fall back cleanly.
    } on FileSystemException {
      return null;
    }
    return {};
  }

  static Future<void> _writeAtomic(File file, String content) async {
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.luma.tmp');
    await tmp.writeAsString(content, flush: true);
    await tmp.rename(file.path);
  }

  static Future<SharedSettingsSummary> summary({Directory? root}) async {
    final dir = root ?? await McPaths.root();
    final sep = Platform.pathSeparator;
    final optionsFile = File('${dir.path}$sep$sharedOptionsFileName');
    final clientFile = File('${dir.path}$sep$sharedClientConfigFileName');
    final options = optionsFile.existsSync()
        ? await _readOptionsFile(optionsFile)
        : const <String, String>{};
    final clientConfig = clientFile.existsSync()
        ? await _readJsonMap(clientFile)
        : const <String, dynamic>{};
    var keybinds = 0;
    var general = 0;
    for (final key in options.keys) {
      if (isKeybindKey(key)) {
        keybinds++;
      } else if (isGeneralOptionKey(key)) {
        general++;
      }
    }
    final hasClient = clientConfig.keys.any(
      (k) => !perInstanceClientConfigKeys.contains(k),
    );
    return SharedSettingsSummary(
      keybindCount: keybinds,
      generalSettingCount: general,
      hasLumaClientSettings: hasClient,
    );
  }

  /// Whether [instanceId]'s folder currently has an `options.txt` or
  /// `config/luma-client.json` that can be copied from.
  static Future<bool> instanceHasSettings(String instanceId) async {
    try {
      final dir = await McPaths.instanceDir(instanceId);
      return await _instanceOptionsFile(dir).exists() ||
          await _instanceClientConfigFile(dir).exists();
    } on LinkedFolderMissingException {
      return false;
    }
  }

  /// Applies launcher-wide settings to [instanceDir] before the game starts
  /// and returns a snapshot of the settings now on disk for post-exit diffing.
  static Future<LaunchSettingsSnapshot> prepareForLaunch({
    required String instanceId,
    required Directory instanceDir,
    required LauncherPrefs prefs,
    bool includeLumaClient = false,
    Directory? root,
  }) async {
    final useKeys = prefs.usesSharedKeybinds(instanceId);
    final useGeneral = prefs.usesSharedGameSettings(instanceId);
    if (!useKeys && !useGeneral) return LaunchSettingsSnapshot.empty;

    final optionsFile = _instanceOptionsFile(instanceDir);
    final currentOptions = await _tryOptionsFile(optionsFile);
    final sharedOptions = await _readOptionsFile(
      await _sharedOptionsFile(root),
    );
    final mergedOptions = mergeIntoInstance(
      instanceOptions: currentOptions ?? {},
      sharedOptions: sharedOptions,
      includeKeybinds: useKeys,
      includeGeneral: useGeneral,
    );
    if (currentOptions != null &&
        !_sameStringMap(currentOptions, mergedOptions)) {
      try {
        await _writeAtomic(optionsFile, formatOptions(mergedOptions));
      } on FileSystemException {
        // Don't block launching if the file is temporarily locked.
      }
    }

    var finalClientConfig = <String, dynamic>{};
    if (useGeneral) {
      final clientFile = _instanceClientConfigFile(instanceDir);
      final clientFileExists = await clientFile.exists();
      final currentClient = clientFileExists
          ? await _tryJsonMap(clientFile)
          : <String, dynamic>{};
      final sharedClient = await _readJsonMap(
        await _sharedClientConfigFile(root),
      );
      if (currentClient != null &&
          sharedClient.isNotEmpty &&
          (includeLumaClient || clientFileExists)) {
        finalClientConfig = mergeClientConfigIntoInstance(
          instanceConfig: currentClient,
          sharedConfig: sharedClient,
        );
        if (jsonEncode(currentClient) != jsonEncode(finalClientConfig)) {
          try {
            await _writeAtomic(
              clientFile,
              const JsonEncoder.withIndent('  ').convert(finalClientConfig),
            );
          } on FileSystemException {
            // Don't block launching if the file is temporarily locked.
          }
        }
      } else {
        finalClientConfig = currentClient ?? {};
      }
    }

    return LaunchSettingsSnapshot(
      optionsBefore: mergedOptions,
      clientConfigBefore: finalClientConfig,
    );
  }

  /// Captures changes the player made during the session back into the
  /// launcher-wide store.
  static Future<void> captureAfterExit({
    required String instanceId,
    required Directory instanceDir,
    required LauncherPrefs prefs,
    required LaunchSettingsSnapshot snapshot,
    Directory? root,
  }) => _serialized(() async {
    final useKeys = prefs.usesSharedKeybinds(instanceId);
    final useGeneral = prefs.usesSharedGameSettings(instanceId);
    if (!useKeys && !useGeneral) return;

    var changed = false;

    final optionsFile = _instanceOptionsFile(instanceDir);
    if (await optionsFile.exists()) {
      final afterOptions = await _readOptionsFile(optionsFile);
      final sharedFile = await _sharedOptionsFile(root);
      final sharedOptions = await _tryOptionsFile(sharedFile);
      final updated = mergeIntoShared(
        sharedOptions: sharedOptions ?? {},
        afterOptions: afterOptions,
        beforeOptions: snapshot.optionsBefore,
        includeKeybinds: useKeys,
        includeGeneral: useGeneral,
      );
      if (sharedOptions != null && !_sameStringMap(sharedOptions, updated)) {
        try {
          await _writeAtomic(sharedFile, formatOptions(updated));
          changed = true;
        } on FileSystemException {
          // Keep going; will sync on next session.
        }
      }
    }

    if (useGeneral) {
      final clientFile = _instanceClientConfigFile(instanceDir);
      if (await clientFile.exists()) {
        final afterClient = await _readJsonMap(clientFile);
        final sharedClientFile = await _sharedClientConfigFile(root);
        final sharedClient = await _tryJsonMap(sharedClientFile);
        final updatedClient = mergeClientConfigIntoShared(
          sharedConfig: sharedClient ?? {},
          afterConfig: afterClient,
          beforeConfig: snapshot.clientConfigBefore,
        );
        if (sharedClient != null &&
            jsonEncode(sharedClient) != jsonEncode(updatedClient)) {
          try {
            await _writeAtomic(
              sharedClientFile,
              const JsonEncoder.withIndent('  ').convert(updatedClient),
            );
            changed = true;
          } on FileSystemException {
            // Keep going; will sync on next session.
          }
        }
      }
    }

    if (changed) changes.value++;
  });

  /// Copies the enabled categories from [instanceDir] into the launcher-wide
  /// store, replacing previously stored entries in those categories.
  static Future<SharedSettingsSummary> copyFromInstance({
    required Directory instanceDir,
    required bool includeKeybinds,
    required bool includeGeneral,
    Directory? root,
  }) => _serialized(() async {
    if (!includeKeybinds && !includeGeneral) return summary(root: root);

    final optionsFile = _instanceOptionsFile(instanceDir);
    if (await optionsFile.exists()) {
      final sourceOptions = await _readOptionsFile(optionsFile);
      final sharedFile = await _sharedOptionsFile(root);
      final existingShared = await _readOptionsFile(sharedFile);
      final updated = mergeIntoShared(
        sharedOptions: existingShared,
        afterOptions: sourceOptions,
        beforeOptions: null,
        includeKeybinds: includeKeybinds,
        includeGeneral: includeGeneral,
      );
      if (updated.isNotEmpty) {
        await _writeAtomic(sharedFile, formatOptions(updated));
      }
    }

    if (includeGeneral) {
      final clientFile = _instanceClientConfigFile(instanceDir);
      if (await clientFile.exists()) {
        final sourceClient = await _readJsonMap(clientFile);
        final filtered = mergeClientConfigIntoShared(
          sharedConfig: const {},
          afterConfig: sourceClient,
          beforeConfig: null,
        );
        if (filtered.isNotEmpty) {
          final sharedClientFile = await _sharedClientConfigFile(root);
          await _writeAtomic(
            sharedClientFile,
            const JsonEncoder.withIndent('  ').convert(filtered),
          );
        }
      }
    }

    changes.value++;
    return summary(root: root);
  });

  /// Applies the currently saved launcher-wide settings to every non-running,
  /// non-opted-out instance in [instances]. Returns how many instances were
  /// updated.
  static Future<int> applyToAllInstances({
    required Iterable<McInstance> instances,
    required LauncherPrefs prefs,
    Set<String> skipInstanceIds = const {},
    Directory? root,
  }) async {
    if (!prefs.hasSharedSettings) return 0;
    final sharedOptions = await _readOptionsFile(
      await _sharedOptionsFile(root),
    );
    final sharedClient = await _readJsonMap(
      await _sharedClientConfigFile(root),
    );
    if (sharedOptions.isEmpty && sharedClient.isEmpty) return 0;

    var count = 0;
    for (final instance in instances) {
      if (skipInstanceIds.contains(instance.id)) continue;
      if (!prefs.usesSharedSettings(instance.id)) continue;
      final Directory dir;
      try {
        dir = await McPaths.instanceDir(instance.id);
      } on LinkedFolderMissingException {
        continue;
      }
      await prepareForLaunch(
        instanceId: instance.id,
        instanceDir: dir,
        prefs: prefs,
        includeLumaClient:
            LumaClient.fitOf(instance) == LumaClientFit.ready &&
            prefs.usesLumaClient(instance.id),
        root: root,
      );
      count++;
    }
    return count;
  }

  /// Removes the saved launcher-wide settings files without touching any
  /// instance's own files.
  static Future<void> clear({Directory? root}) => _serialized(() async {
    for (final file in [
      await _sharedOptionsFile(root),
      await _sharedClientConfigFile(root),
    ]) {
      if (await file.exists()) {
        try {
          await file.delete();
        } on FileSystemException {
          // Best-effort cleanup.
        }
      }
    }
    changes.value++;
  });

  static bool _sameStringMap(Map<String, String> a, Map<String, String> b) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (b[entry.key] != entry.value) return false;
    }
    return true;
  }

  static Map<String, dynamic> _deepCopyMap(Map<String, dynamic> source) => {
    for (final entry in source.entries)
      entry.key: _deepCopyValue(entry.value),
  };

  static dynamic _deepCopyValue(dynamic value) => switch (value) {
    final Map<String, dynamic> map => _deepCopyMap(map),
    final Map map => {
      for (final entry in map.entries)
        '${entry.key}': _deepCopyValue(entry.value),
    },
    final List list => [for (final item in list) _deepCopyValue(item)],
    _ => value,
  };
}
