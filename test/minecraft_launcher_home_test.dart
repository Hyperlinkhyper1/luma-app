import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/data/minecraft_launcher_database.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/jump_in.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/launch_command_builder.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/library_view.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/piston_meta_client.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/quick_play.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/server_list.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/server_pinger.dart';
import 'package:luma/features/plugins/installed/minecraft_launcher/logic/world_reader.dart';

McInstance _instance(
  String id, {
  String name = 'Pack',
  String version = '1.21.4',
  String loader = 'fabric',
  DateTime? lastPlayed,
  DateTime? created,
  bool pinned = false,
  String? group,
}) => McInstance(
  id: id,
  name: name,
  versionId: version,
  loader: loader,
  minMemoryMb: 1024,
  maxMemoryMb: 4096,
  resolutionWidth: 854,
  resolutionHeight: 480,
  fullscreen: false,
  createdAt: created ?? DateTime(2026),
  lastPlayedAt: lastPlayed,
  totalPlayTimeSeconds: 0,
  pinned: pinned,
  groupName: group,
);

VersionDetail _detail({List<dynamic> game = const [], String? legacy}) =>
    VersionDetail(
      id: '1.21.4',
      mainClass: 'net.minecraft.client.main.Main',
      assetIndexId: '19',
      assetIndexUrl: 'https://example.invalid/19.json',
      clientDownload: DownloadRef(
        url: 'https://example.invalid/c.jar',
        sha1: '',
        size: 0,
      ),
      libraries: const [],
      javaMajorVersion: 21,
      gameArguments: game,
      jvmArguments: game.isEmpty ? const [] : const ['-Dx=1'],
      legacyMinecraftArguments: legacy,
    );

LaunchContext _ctx(QuickPlayTarget? quickPlay) => LaunchContext(
  javaPath: 'javaw.exe',
  instanceDir: Directory('instance'),
  nativesDir: Directory('natives'),
  assetsRoot: Directory('assets'),
  librariesDir: Directory('libraries'),
  clientJarPath: 'client.jar',
  libraries: const [],
  accountUsername: 'Steve',
  accountUuid: 'uuid',
  accountAccessToken: 'token',
  accountIsMicrosoft: true,
  quickPlay: quickPlay,
);

/// The quick-play entries exactly as Mojang's 1.20+ version JSON has them.
final _modernGameArgs = <dynamic>[
  '--username',
  r'${auth_player_name}',
  {
    'rules': [
      {
        'action': 'allow',
        'features': {'is_quick_play_singleplayer': true},
      },
    ],
    'value': ['--quickPlaySingleplayer', r'${quickPlaySingleplayer}'],
  },
  {
    'rules': [
      {
        'action': 'allow',
        'features': {'is_quick_play_multiplayer': true},
      },
    ],
    'value': ['--quickPlayMultiplayer', r'${quickPlayMultiplayer}'],
  },
];

/// Minimal NBT writer for building a `servers.dat` fixture.
class _Nbt {
  final _out = BytesBuilder();

  void _string(String s) {
    final bytes = utf8.encode(s);
    _out.add([bytes.length >> 8, bytes.length & 0xff]);
    _out.add(bytes);
  }

  Uint8List serversDat(List<Map<String, String>> servers) {
    _out.addByte(10);
    _string('');
    _out.addByte(9);
    _string('servers');
    _out.addByte(10);
    final n = servers.length;
    _out.add([n >> 24, (n >> 16) & 0xff, (n >> 8) & 0xff, n & 0xff]);
    for (final server in servers) {
      for (final entry in server.entries) {
        _out.addByte(8);
        _string(entry.key);
        _string(entry.value);
      }
      _out.addByte(0);
    }
    _out.addByte(0);
    return _out.toBytes();
  }
}

Uint8List _statusPacket(String json) {
  final body = BytesBuilder()
    ..add(ServerPinger.encodeVarInt(0))
    ..add(ServerPinger.encodeVarInt(utf8.encode(json).length))
    ..add(utf8.encode(json));
  final payload = body.toBytes();
  return (BytesBuilder()
        ..add(ServerPinger.encodeVarInt(payload.length))
        ..add(payload))
      .toBytes();
}

void main() {
  group('splitServerAddress', () {
    test('defaults the port and reads an explicit one', () {
      expect(splitServerAddress('play.example.com'), (
        host: 'play.example.com',
        port: 25565,
      ));
      expect(splitServerAddress(' mc.example.com:25570 '), (
        host: 'mc.example.com',
        port: 25570,
      ));
    });

    test('keeps IPv6 colons and rejects a bad port', () {
      expect(splitServerAddress('[::1]:25566'), (host: '::1', port: 25566));
      expect(splitServerAddress('::1'), (host: '::1', port: 25565));
      expect(splitServerAddress('host:99999'), (host: 'host', port: 25565));
    });
  });

  group('quick play launch arguments', () {
    final instance = _instance('a');

    test('a modern version gets its own quick-play arguments', () {
      final world = buildLaunchCommand(
        _detail(game: _modernGameArgs),
        instance,
        _ctx(const QuickPlayWorld('New World')),
      );
      final i = world.indexOf('--quickPlaySingleplayer');
      expect(i, greaterThan(0));
      expect(world[i + 1], 'New World');
      expect(world, isNot(contains('--quickPlayMultiplayer')));

      final server = buildLaunchCommand(
        _detail(game: _modernGameArgs),
        instance,
        _ctx(const QuickPlayServer('mc.example.com:25570')),
      );
      final j = server.indexOf('--quickPlayMultiplayer');
      expect(server[j + 1], 'mc.example.com:25570');
      expect(server, isNot(contains('--server')));
    });

    test('without a target no quick-play argument is added', () {
      final args = buildLaunchCommand(
        _detail(game: _modernGameArgs),
        instance,
        _ctx(null),
      );
      expect(args, isNot(contains('--quickPlaySingleplayer')));
      expect(args, isNot(contains('--quickPlayMultiplayer')));
      expect(args, isNot(contains('--server')));
    });

    test('an old version joins a server through --server/--port', () {
      final args = buildLaunchCommand(
        _detail(legacy: r'--username ${auth_player_name}'),
        instance,
        _ctx(const QuickPlayServer('old.example.com')),
      );
      final i = args.indexOf('--server');
      expect(args.sublist(i, i + 4), [
        '--server',
        'old.example.com',
        '--port',
        '25565',
      ]);
    });
  });

  group('servers.dat', () {
    test('reads names, addresses and icons, skipping blank addresses', () {
      final icon = base64Encode([1, 2, 3]);
      final bytes = _Nbt().serversDat([
        {'name': 'Black Sakura', 'ip': 'sakura.example.com', 'icon': icon},
        {'name': '', 'ip': 'bare.example.com:25570'},
        {'name': 'Broken', 'ip': '  '},
      ]);
      final servers = ServerListReader.parse(bytes);
      expect(servers, hasLength(2));
      expect(servers[0].name, 'Black Sakura');
      expect(servers[0].address, 'sakura.example.com');
      expect(servers[0].icon, [1, 2, 3]);
      expect(servers[1].name, 'bare.example.com:25570');
      expect(servers[1].icon, isNull);
    });

    test('reads a gzipped copy too', () {
      final bytes = _Nbt().serversDat([
        {'name': 'Pebble', 'ip': 'pebble.example.com'},
      ]);
      final servers = ServerListReader.parse(
        Uint8List.fromList(gzip.encode(bytes)),
      );
      expect(servers.single.name, 'Pebble');
    });
  });

  group('server list ping', () {
    test('VarInts round-trip, including -1', () {
      for (final value in [0, 1, 127, 128, 300, 25565, 2147483647, -1]) {
        final encoded = ServerPinger.encodeVarInt(value);
        expect(ServerPinger.decodeVarInt(encoded, 0)!.value, value);
      }
      expect(ServerPinger.encodeVarInt(-1), [0xff, 0xff, 0xff, 0xff, 0x0f]);
    });

    test('the handshake carries host, port and the status state', () {
      final packet = ServerPinger.handshakePacket('a.b', 25565);
      final length = ServerPinger.decodeVarInt(packet, 0)!;
      expect(packet.length, length.next + length.value);
      expect(packet[length.next], 0x00);
      expect(packet.sublist(packet.length - 3), [0x63, 0xdd, 0x01]);
      expect(
        utf8.decode(packet.sublist(packet.length - 6, packet.length - 3)),
        'a.b',
      );
    });

    test('a status reply is only read once it is complete', () {
      final packet = _statusPacket('{"description":"hi"}');
      expect(ServerPinger.readStatusPacket(packet.sublist(0, 4)), isNull);
      expect(ServerPinger.readStatusPacket(packet), '{"description":"hi"}');
      expect(
        () => ServerPinger.readStatusPacket(Uint8List.fromList([2, 5, 0])),
        throwsFormatException,
      );
    });

    test('a chat-component MOTD flattens to plain text', () {
      final status = ServerPinger.parseStatus(
        jsonEncode({
          'version': {'name': '1.21.4', 'protocol': 769},
          'players': {'max': 20, 'online': 3},
          'description': {
            'text': '§aA Minecraft ',
            'extra': [
              {'text': 'Server', 'bold': true},
              '\n§7the worms are listening',
            ],
          },
        }),
      )!;
      expect(status.online, 3);
      expect(status.max, 20);
      expect(status.versionName, '1.21.4');
      expect(status.motd, 'A Minecraft Server  the worms are listening');
      expect(ServerPinger.parseStatus('not json'), isNull);
    });

    test('pings a real socket end to end', () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      final received = <int>[];
      server.listen((client) {
        client.listen((data) {
          received.addAll(data);
          if (received.length >= 2 &&
              received.sublist(received.length - 2).join() == '10') {
            client.add(
              _statusPacket(
                jsonEncode({
                  'players': {'max': 10, 'online': 0},
                  'description': 'A Minecraft Server',
                }),
              ),
            );
            unawaited(client.flush());
          }
        });
      });
      final status = await ServerPinger.ping('127.0.0.1:${server.port}');
      expect(status, isNotNull);
      expect(status!.online, 0);
      expect(status.motd, 'A Minecraft Server');
      expect(status.latency, isNotNull);
    });

    test('an unreachable server is null, not an error', () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = server.port;
      await server.close();
      expect(
        await ServerPinger.ping(
          '127.0.0.1:$port',
          timeout: const Duration(seconds: 2),
        ),
        isNull,
      );
    });
  });

  group('Jump in', () {
    test('mixes instances, worlds and servers, newest first', () {
      final older = _instance(
        'old',
        name: 'Old',
        lastPlayed: DateTime(2026, 1, 1),
      );
      final newer = _instance(
        'new',
        name: 'New',
        lastPlayed: DateTime(2026, 3, 1),
      );
      final never = _instance('never', name: 'Never');
      final entries = JumpIn.assemble(
        instances: [older, never, newer],
        worlds: {
          'old': [
            McWorldInfo(
              folderName: 'w',
              name: 'Creative World',
              lastPlayed: DateTime(2026, 2, 1),
              sizeBytes: 0,
            ),
            McWorldInfo(folderName: 'x', name: 'Untouched', sizeBytes: 0),
          ],
        },
        servers: {
          'new': [
            const McSavedServer(name: 'Pebble', address: 'pebble.example.com'),
          ],
          'old': [
            const McSavedServer(name: 'Joined', address: 'Joined.Example.com'),
          ],
        },
        serverJoins: {
          JumpIn.serverKey('old', 'joined.example.com'): DateTime(2026, 4, 1),
        },
      );
      expect(entries.map((e) => e.title), [
        'Joined',
        'New',
        'Creative World',
        'Old',
        'Pebble',
      ]);
      expect(entries.first.kind, JumpInKind.server);
      expect(entries.last.lastPlayed, isNull);
    });

    test('stops at the limit', () {
      final instances = [
        for (var i = 0; i < 12; i++)
          _instance('$i', lastPlayed: DateTime(2026, 1, i + 1)),
      ];
      final entries = JumpIn.assemble(instances: instances, limit: 8);
      expect(entries, hasLength(8));
      expect(entries.first.instance.id, '11');
    });
  });

  group('library view', () {
    final a = _instance(
      'a',
      name: 'beta',
      version: '1.20.1',
      loader: 'forge',
      lastPlayed: DateTime(2026, 2, 1),
      created: DateTime(2025, 1, 1),
    );
    final b = _instance(
      'b',
      name: 'Alpha',
      version: '26.2',
      loader: 'fabric',
      created: DateTime(2026, 5, 1),
    );
    final c = _instance(
      'c',
      name: 'gamma',
      version: '1.21.10',
      loader: 'fabric',
      lastPlayed: DateTime(2026, 3, 1),
      created: DateTime(2025, 6, 1),
    );

    test('sorts by each key', () {
      List<String> names(LibrarySort sort) => sortAndFilterInstances([
        a,
        b,
        c,
      ], sort: sort).map((i) => i.name).toList();
      expect(names(LibrarySort.name), ['Alpha', 'beta', 'gamma']);
      expect(names(LibrarySort.lastPlayed), ['gamma', 'beta', 'Alpha']);
      expect(names(LibrarySort.dateCreated), ['Alpha', 'gamma', 'beta']);
      expect(names(LibrarySort.gameVersion), ['Alpha', 'gamma', 'beta']);
    });

    test('filters by name, version or loader', () {
      expect(sortAndFilterInstances([a, b, c], query: 'GAM').single.id, 'c');
      expect(sortAndFilterInstances([a, b, c], query: '26.2').single.id, 'b');
      expect(sortAndFilterInstances([a, b, c], query: 'forge').single.id, 'a');
    });

    test('groups by loader and by version', () {
      final sorted = sortAndFilterInstances([a, b, c]);
      final byLoader = groupInstances(sorted, LibraryGroup.loader);
      expect(byLoader.map((g) => g.label), ['Fabric', 'Forge']);
      expect(byLoader.first.instances.map((i) => i.id), ['b', 'c']);
      final byVersion = groupInstances(sorted, LibraryGroup.gameVersion);
      expect(byVersion.map((g) => g.label), ['26.2', '1.21.10', '1.20.1']);
      expect(groupInstances(sorted, LibraryGroup.none).single.label, '');
    });

    test('pinned instances lead whatever the sort', () {
      final pinned = _instance('z', name: 'zulu', pinned: true);
      for (final sort in LibrarySort.values) {
        expect(
          sortAndFilterInstances([a, b, c, pinned], sort: sort).first.id,
          'z',
          reason: sort.name,
        );
      }
    });

    test('custom groups are named and the ungrouped come last', () {
      final friends = _instance('f', name: 'Friends', group: 'SMP');
      final groups = groupInstances(
        sortAndFilterInstances([a, friends]),
        LibraryGroup.custom,
      );
      expect(groups.map((g) => g.label), ['SMP', '']);
      expect(sortAndFilterInstances([a, friends], query: 'smp').single.id, 'f');
    });

    test('compares versions newest first', () {
      expect(compareGameVersionsNewestFirst('1.21.10', '1.21.9'), lessThan(0));
      expect(compareGameVersionsNewestFirst('26.1', '1.21.4'), lessThan(0));
      expect(compareGameVersionsNewestFirst('1.21', '1.21.1'), greaterThan(0));
    });

    test('subtitles read like Modrinth', () {
      expect(instanceSubtitle(b), 'Fabric 26.2');
      expect(loaderDisplayName('neoforge'), 'NeoForge');
    });
  });
}
