import 'package:flutter/foundation.dart';

import 'game_log.dart';
import 'game_process_manager.dart';
import 'quick_play.dart';

/// Tracks which instances currently have a running game process, so any
/// screen (library grid, instance detail) can reflect "Running" state and
/// the live log view can find the handle for an instance it didn't itself
/// launch (e.g. after navigating away and back).
class ActiveLaunchRegistry extends ChangeNotifier {
  ActiveLaunchRegistry._();
  static final ActiveLaunchRegistry instance = ActiveLaunchRegistry._();

  final Map<String, GameProcessHandle> _handles = {};
  final Map<String, LiveGameLog> _logs = {};
  final Map<String, QuickPlayTarget> _targets = {};
  final Set<String> _stopping = {};

  GameProcessHandle? handleFor(String instanceId) => _handles[instanceId];
  LiveGameLog? logFor(String instanceId) => _logs[instanceId];
  bool isRunning(String instanceId) => _handles.containsKey(instanceId);
  Iterable<String> get runningIds => _handles.keys;

  /// The world or server the running game was started into.
  QuickPlayTarget? targetFor(String instanceId) => _targets[instanceId];

  /// Ends the game, and remembers that it was asked to: a killed process
  /// exits with an error code that would otherwise look like a crash.
  void stop(String instanceId) {
    final handle = _handles[instanceId];
    if (handle == null) return;
    _stopping.add(instanceId);
    handle.kill();
  }

  bool wasStopped(String instanceId) => _stopping.contains(instanceId);

  void register(
    String instanceId,
    GameProcessHandle handle, {
    QuickPlayTarget? quickPlay,
  }) {
    _handles[instanceId] = handle;
    if (quickPlay == null) {
      _targets.remove(instanceId);
    } else {
      _targets[instanceId] = quickPlay;
    }
    _stopping.remove(instanceId);
    final log = _logs[instanceId] = LiveGameLog(handle.logLines);
    notifyListeners();
    handle.exitCode.whenComplete(() {
      if (!identical(_handles[instanceId], handle)) return;
      _handles.remove(instanceId);
      _logs.remove(instanceId);
      _targets.remove(instanceId);
      notifyListeners();
      log.dispose();
    });
  }
}
