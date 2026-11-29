/// Where a launch should put the player once the game has started: straight
/// into a singleplayer world or onto a server, the way the Modrinth app's
/// "Jump in" row does. Minecraft 1.20+ reads this from its own
/// `--quickPlaySingleplayer` / `--quickPlayMultiplayer` arguments; older
/// versions only understand `--server`/`--port`, and have no world option.
sealed class QuickPlayTarget {
  const QuickPlayTarget();
}

class QuickPlayWorld extends QuickPlayTarget {
  const QuickPlayWorld(this.folderName);

  /// The world's folder under `saves/`, which is what the game expects.
  final String folderName;
}

class QuickPlayServer extends QuickPlayTarget {
  const QuickPlayServer(this.address);

  /// As typed into the server list: `host`, `host:port` or `[ipv6]:port`.
  final String address;
}

const int defaultMinecraftPort = 25565;

/// Splits a server-list address into host and port, defaulting the port the
/// way the game does. Bracketed IPv6 (`[::1]:25566`) keeps its colons; a
/// bare IPv6 address with no brackets is taken whole.
({String host, int port}) splitServerAddress(String address) {
  final trimmed = address.trim();
  if (trimmed.startsWith('[')) {
    final close = trimmed.indexOf(']');
    if (close > 0) {
      final host = trimmed.substring(1, close);
      final rest = trimmed.substring(close + 1);
      final port = rest.startsWith(':')
          ? int.tryParse(rest.substring(1))
          : null;
      return (host: host, port: _validPort(port));
    }
  }
  final firstColon = trimmed.indexOf(':');
  if (firstColon > 0 && firstColon == trimmed.lastIndexOf(':')) {
    final port = int.tryParse(trimmed.substring(firstColon + 1));
    return (host: trimmed.substring(0, firstColon), port: _validPort(port));
  }
  return (host: trimmed, port: defaultMinecraftPort);
}

int _validPort(int? port) =>
    port != null && port > 0 && port <= 65535 ? port : defaultMinecraftPort;
