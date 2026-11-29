import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'quick_play.dart';

/// What a server answered to a status ping.
class McServerStatus {
  const McServerStatus({
    required this.motd,
    this.online,
    this.max,
    this.versionName,
    this.favicon,
    this.latency,
  });

  final String motd;
  final int? online;
  final int? max;
  final String? versionName;
  final Uint8List? favicon;
  final Duration? latency;
}

/// Asks a Minecraft Java server for its status the way the multiplayer
/// screen does (Server List Ping: a handshake in "status" state, then an
/// empty status request; the reply is one JSON string). Only the user's own
/// saved servers are ever pinged. SRV records are not resolved, so a server
/// that only answers through one shows as offline here while the game,
/// which resolves them, still joins it.
class ServerPinger {
  const ServerPinger._();

  static final Map<String, ({DateTime at, Future<McServerStatus?> result})>
  _cache = {};

  /// A ping shared by every card asking about [address] within a minute, so
  /// rebuilding the home page does not knock on the server again.
  static Future<McServerStatus?> cached(String address) {
    final now = DateTime.now();
    final hit = _cache[address];
    if (hit != null && now.difference(hit.at) < const Duration(minutes: 1)) {
      return hit.result;
    }
    final result = ping(address);
    _cache[address] = (at: now, result: result);
    return result;
  }

  /// Null when the server is unreachable or answers with something that is
  /// not a status reply.
  static Future<McServerStatus?> ping(
    String address, {
    Duration timeout = const Duration(seconds: 4),
  }) async {
    final target = splitServerAddress(address);
    if (target.host.isEmpty) return null;
    Socket? socket;
    try {
      final started = DateTime.now();
      socket = await Socket.connect(target.host, target.port, timeout: timeout);
      socket.add(handshakePacket(target.host, target.port));
      socket.add(const [0x01, 0x00]);
      await socket.flush();
      final buffer = BytesBuilder(copy: false);
      await for (final chunk in socket.timeout(timeout)) {
        buffer.add(chunk);
        final json = readStatusPacket(buffer.toBytes());
        if (json == null) continue;
        final latency = DateTime.now().difference(started);
        return parseStatus(json, latency: latency);
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      socket?.destroy();
    }
  }

  /// The handshake packet: id 0, protocol -1 ("just asking"), the host and
  /// port as the player typed them, and next state 1 (status).
  static Uint8List handshakePacket(String host, int port) {
    final hostBytes = utf8.encode(host);
    final body = BytesBuilder()
      ..add(encodeVarInt(0x00))
      ..add(encodeVarInt(-1))
      ..add(encodeVarInt(hostBytes.length))
      ..add(hostBytes)
      ..add([(port >> 8) & 0xff, port & 0xff])
      ..add(encodeVarInt(1));
    final payload = body.toBytes();
    return (BytesBuilder()
          ..add(encodeVarInt(payload.length))
          ..add(payload))
        .toBytes();
  }

  /// Returns the status JSON once [bytes] hold a whole status packet, null
  /// while more bytes are still needed. Throws [FormatException] on a reply
  /// that is not a status response.
  static String? readStatusPacket(Uint8List bytes) {
    final length = decodeVarInt(bytes, 0);
    if (length == null) return null;
    final packetEnd = length.next + length.value;
    if (bytes.length < packetEnd) return null;
    final id = decodeVarInt(bytes, length.next);
    if (id == null || id.value != 0x00) {
      throw const FormatException('Not a status response');
    }
    final stringLength = decodeVarInt(bytes, id.next);
    if (stringLength == null) {
      throw const FormatException('Truncated status response');
    }
    final end = stringLength.next + stringLength.value;
    if (end > packetEnd) throw const FormatException('Bad status length');
    return utf8.decode(bytes.sublist(stringLength.next, end));
  }

  static McServerStatus? parseStatus(String json, {Duration? latency}) {
    final Object? decoded;
    try {
      decoded = jsonDecode(json);
    } catch (_) {
      return null;
    }
    if (decoded is! Map<String, dynamic>) return null;
    final players = decoded['players'];
    final version = decoded['version'];
    return McServerStatus(
      motd: flattenDescription(decoded['description']),
      online: players is Map ? (players['online'] as num?)?.toInt() : null,
      max: players is Map ? (players['max'] as num?)?.toInt() : null,
      versionName: version is Map ? version['name'] as String? : null,
      favicon: _decodeFavicon(decoded['favicon']),
      latency: latency,
    );
  }

  /// A MOTD can be a plain string or a chat component tree (`text` plus
  /// `extra` children, or a bare list of them). Either way this returns the
  /// visible text with the `§` formatting codes taken out.
  static String flattenDescription(Object? description) {
    final out = StringBuffer();
    void walk(Object? node) {
      if (node is String) {
        out.write(node);
      } else if (node is List) {
        node.forEach(walk);
      } else if (node is Map) {
        walk(node['text']);
        walk(node['extra']);
      }
    }

    walk(description);
    return out
        .toString()
        .replaceAll(RegExp('§.', dotAll: true), '')
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .join('  ');
  }

  static Uint8List? _decodeFavicon(Object? raw) {
    if (raw is! String) return null;
    final comma = raw.indexOf(',');
    if (!raw.startsWith('data:image/') || comma < 0) return null;
    try {
      return base64Decode(raw.substring(comma + 1).replaceAll('\n', ''));
    } catch (_) {
      return null;
    }
  }

  static Uint8List encodeVarInt(int value) {
    var remaining = value & 0xffffffff;
    final out = <int>[];
    do {
      var byte = remaining & 0x7f;
      remaining >>= 7;
      if (remaining != 0) byte |= 0x80;
      out.add(byte);
    } while (remaining != 0);
    return Uint8List.fromList(out);
  }

  /// Reads a VarInt at [offset]. Null when the bytes run out first; throws
  /// on one longer than the five bytes a 32-bit value can need.
  static ({int value, int next})? decodeVarInt(Uint8List bytes, int offset) {
    var result = 0;
    var shift = 0;
    var position = offset;
    while (true) {
      if (position >= bytes.length) return null;
      final byte = bytes[position++];
      result |= (byte & 0x7f) << shift;
      if (byte & 0x80 == 0) break;
      shift += 7;
      if (shift >= 35) throw const FormatException('VarInt too long');
    }
    return (value: result.toSigned(32), next: position);
  }
}
