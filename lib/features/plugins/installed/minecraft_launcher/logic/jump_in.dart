import 'dart:convert';
import 'dart:io';

import '../data/minecraft_launcher_database.dart';
import 'mc_paths.dart';
import 'server_list.dart';
import 'world_reader.dart';

enum JumpInKind { instance, world, server }

/// One card of the home page's "Jump in" row: a recently played instance, a
/// world inside one, or a server from one's multiplayer list. Each launches
/// its instance, the latter two straight into the world or server.
class JumpInEntry {
  const JumpInEntry._(
    this.kind,
    this.instance,
    this.lastPlayed, {
    this.world,
    this.server,
  });

  factory JumpInEntry.instance(McInstance instance) =>
      JumpInEntry._(JumpInKind.instance, instance, instance.lastPlayedAt);

  factory JumpInEntry.world(McInstance instance, McWorldInfo world) =>
      JumpInEntry._(JumpInKind.world, instance, world.lastPlayed, world: world);

  factory JumpInEntry.server(
    McInstance instance,
    McSavedServer server,
    DateTime? lastJoined,
  ) => JumpInEntry._(JumpInKind.server, instance, lastJoined, server: server);

  final JumpInKind kind;
  final McInstance instance;
  final DateTime? lastPlayed;
  final McWorldInfo? world;
  final McSavedServer? server;

  String get title => switch (kind) {
    JumpInKind.instance => instance.name,
    JumpInKind.world => world!.name,
    JumpInKind.server => server!.name,
  };

  String get id => switch (kind) {
    JumpInKind.instance => 'i:${instance.id}',
    JumpInKind.world => 'w:${instance.id}:${world!.folderName}',
    JumpInKind.server => 's:${instance.id}:${server!.address}',
  };
}

/// Builds and remembers the "Jump in" row.
class JumpIn {
  const JumpIn._();

  static const defaultLimit = 8;

  /// How many instances' saves and server lists are read per refresh.
  static const scannedInstances = 6;

  /// Orders everything newest first; things with no known time (a server
  /// never joined from luma) come after, in the order their instances were
  /// last played, so a fresh install still shows its servers.
  static List<JumpInEntry> assemble({
    required List<McInstance> instances,
    Map<String, List<McWorldInfo>> worlds = const {},
    Map<String, List<McSavedServer>> servers = const {},
    Map<String, DateTime> serverJoins = const {},
    int limit = defaultLimit,
  }) {
    final ordered = [...instances]..sort(_byLastPlayed);
    final timed = <JumpInEntry>[];
    final untimed = <JumpInEntry>[];
    for (final instance in ordered) {
      if (instance.lastPlayedAt != null) {
        timed.add(JumpInEntry.instance(instance));
      }
      for (final world in worlds[instance.id] ?? const <McWorldInfo>[]) {
        if (world.lastPlayed != null) {
          timed.add(JumpInEntry.world(instance, world));
        }
      }
      for (final server in servers[instance.id] ?? const <McSavedServer>[]) {
        final joined = serverJoins[serverKey(instance.id, server.address)];
        final entry = JumpInEntry.server(instance, server, joined);
        (joined == null ? untimed : timed).add(entry);
      }
    }
    timed.sort((a, b) => b.lastPlayed!.compareTo(a.lastPlayed!));
    return [...timed, ...untimed].take(limit).toList();
  }

  static int _byLastPlayed(McInstance a, McInstance b) {
    final at = a.lastPlayedAt;
    final bt = b.lastPlayedAt;
    if (at == null && bt == null) return 0;
    if (at == null) return 1;
    if (bt == null) return -1;
    return bt.compareTo(at);
  }

  /// Reads the saves and server lists of the most recently played
  /// instances and assembles the row.
  static Future<List<JumpInEntry>> load(List<McInstance> instances) async {
    final scanned = ([
      ...instances,
    ]..sort(_byLastPlayed)).take(scannedInstances).toList();
    final worlds = <String, List<McWorldInfo>>{};
    final servers = <String, List<McSavedServer>>{};
    await Future.wait([
      for (final instance in scanned) ...[
        WorldReader.listWorlds(instance.id, withSize: false)
            .then((list) => worlds[instance.id] = list)
            .catchError((_) => worlds[instance.id] = const []),
        ServerListReader.read(instance.id)
            .then((list) => servers[instance.id] = list)
            .catchError((_) => servers[instance.id] = const []),
      ],
    ]);
    return assemble(
      instances: instances,
      worlds: worlds,
      servers: servers,
      serverJoins: await loadServerJoins(),
    );
  }

  static String serverKey(String instanceId, String address) =>
      '$instanceId\n${address.trim().toLowerCase()}';

  static Future<File> _historyFile() async {
    final root = await McPaths.root();
    return File('${root.path}${Platform.pathSeparator}jump_in.json');
  }

  /// When each server was last joined from a Jump in card. The game keeps
  /// no such date itself, unlike a world's `level.dat`.
  static Future<Map<String, DateTime>> loadServerJoins() async {
    try {
      final file = await _historyFile();
      if (!await file.exists()) return {};
      final decoded = jsonDecode(await file.readAsString());
      final servers = decoded is Map ? decoded['servers'] : null;
      if (servers is! Map) return {};
      return {
        for (final entry in servers.entries)
          if (entry.key is String && entry.value is int)
            entry.key as String: DateTime.fromMillisecondsSinceEpoch(
              entry.value as int,
            ),
      };
    } catch (_) {
      return {};
    }
  }

  static Future<void> recordServerJoin(
    String instanceId,
    String address,
  ) async {
    final joins = await loadServerJoins();
    joins[serverKey(instanceId, address)] = DateTime.now();
    await _writeServerJoins(joins);
  }

  /// Drops an instance's server history, for when the instance is deleted.
  static Future<void> forgetInstance(String instanceId) async {
    final joins = await loadServerJoins();
    final before = joins.length;
    joins.removeWhere((key, _) => key.startsWith('$instanceId\n'));
    if (joins.length != before) await _writeServerJoins(joins);
  }

  static Future<void> _writeServerJoins(Map<String, DateTime> joins) async {
    final file = await _historyFile();
    await file.writeAsString(
      jsonEncode({
        'servers': {
          for (final entry in joins.entries)
            entry.key: entry.value.millisecondsSinceEpoch,
        },
      }),
    );
  }
}
