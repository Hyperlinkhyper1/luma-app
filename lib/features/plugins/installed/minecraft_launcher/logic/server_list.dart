import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';

import 'mc_nbt_reader.dart';
import 'mc_paths.dart';

/// One entry of an instance's multiplayer server list.
class McSavedServer {
  const McSavedServer({required this.name, required this.address, this.icon});

  final String name;
  final String address;

  /// The server's 64×64 favicon as the game cached it, PNG bytes.
  final Uint8List? icon;
}

/// Reads `servers.dat`, the game's own multiplayer list: an uncompressed NBT
/// compound holding a `servers` list of `{name, ip, icon?}` compounds. The
/// game owns the file, so luma only ever reads it.
class ServerListReader {
  const ServerListReader._();

  static Future<List<McSavedServer>> read(String instanceId) async {
    final dir = await McPaths.instanceDir(instanceId);
    final file = File('${dir.path}${Platform.pathSeparator}servers.dat');
    if (!await file.exists()) return const [];
    try {
      return parse(await file.readAsBytes());
    } catch (_) {
      return const [];
    }
  }

  /// Parses the file's bytes. Entries without an address are dropped, and a
  /// broken icon only loses the icon, not the server.
  static List<McSavedServer> parse(Uint8List bytes) {
    var data = bytes;
    if (data.length > 2 && data[0] == 0x1f && data[1] == 0x8b) {
      data = Uint8List.fromList(GZipDecoder().decodeBytes(data));
    }
    final root = NbtReader(data).parseRoot();
    final servers = root['servers'];
    if (servers is! List) return const [];
    final result = <McSavedServer>[];
    for (final entry in servers) {
      if (entry is! Map<String, dynamic>) continue;
      final address = (entry['ip'] as String?)?.trim() ?? '';
      if (address.isEmpty) continue;
      final name = (entry['name'] as String?)?.trim();
      result.add(
        McSavedServer(
          name: name == null || name.isEmpty ? address : name,
          address: address,
          icon: _decodeIcon(entry['icon']),
        ),
      );
    }
    return result;
  }

  static Uint8List? _decodeIcon(Object? raw) {
    if (raw is! String || raw.isEmpty) return null;
    try {
      return base64Decode(raw);
    } catch (_) {
      return null;
    }
  }
}
