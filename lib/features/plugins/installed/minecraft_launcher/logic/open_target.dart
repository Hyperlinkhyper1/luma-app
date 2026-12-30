import 'active_launch_registry.dart';
import 'quick_play.dart';
import 'world_level.dart';

/// Whether the running game of [instanceId] is in [target]. While it is still
/// starting, that is the world or server it was started into.
Future<bool> isTargetOpen(String instanceId, QuickPlayTarget target) async {
  final launches = ActiveLaunchRegistry.instance;
  if (!launches.isRunning(instanceId)) return false;
  final log = launches.logFor(instanceId);
  final starting =
      !(log?.hasOpenedSomething ?? false) &&
      _sameTarget(launches.targetFor(instanceId), target);
  switch (target) {
    case QuickPlayWorld(:final folderName):
      final world = await WorldLevelFile.of(instanceId, folderName);
      return await world.inUse() || starting;
    case QuickPlayServer(:final address):
      final server = log?.server;
      if (server == null) return starting;
      final wanted = splitServerAddress(address);
      return server.host.toLowerCase() == wanted.host.toLowerCase() &&
          server.port == wanted.port;
  }
}

bool _sameTarget(QuickPlayTarget? a, QuickPlayTarget b) => switch ((a, b)) {
  (final QuickPlayWorld a, final QuickPlayWorld b) =>
    a.folderName == b.folderName,
  (final QuickPlayServer a, final QuickPlayServer b) => a.address == b.address,
  _ => false,
};
