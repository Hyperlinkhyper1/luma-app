import 'dart:async';
import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:shelf_web_socket/shelf_web_socket.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'minecraft_cosmetics.dart';
import 'rate_limit.dart';

class _Line {
  _Line(this.userId, this.player, this.channel);

  final String userId;

  /// The Minecraft account this game proved to be, without dashes.
  final String player;
  final WebSocketChannel channel;

  /// Who was told about the emote that is going on.
  final Set<String> audience = {};
}

/// Passes emotes on between games of the Luma Client, the moment they start.
///
/// A game says who is around its player, and only they hear of it: nobody can
/// ask what someone is doing. Nothing is kept once an emote is over.
class MinecraftEmotes {
  MinecraftEmotes({
    required this.mayConnect,
    required this.mayPlay,
    this.pingEvery = const Duration(seconds: 30),
  });

  /// Looked at again for every emote, so an account that was shut out stops
  /// at once.
  final bool Function(String userId) mayConnect;
  final bool Function(String userId, String emoteId) mayPlay;

  /// Shorter than the time after which Cloudflare drops a silent connection.
  final Duration pingEvery;

  static const mostAtOnce = 150;
  static const _mostAudience = 600;
  static const _mostLines = 5000;

  /// The same player in more games than this loses the oldest.
  static const _mostPerPlayer = 3;
  static const _mostBytes = 16 * 1024;
  static const _longest = 24 * 60 * 60;

  final Map<String, List<_Line>> _lines = {};
  final RateLimiter _limiter =
      RateLimiter(maxRequests: 60, window: const Duration(seconds: 20));
  int _count = 0;

  int get connected => _count;

  FutureOr<Response> connect(Request request, String userId, String player) {
    if (_count >= _mostLines) {
      return Response(503, body: 'full, try again later');
    }
    return webSocketHandler((WebSocketChannel channel, String? _) {
      final line = _Line(userId, player, channel);
      final own = _lines.putIfAbsent(player, () => [])..add(line);
      _count++;
      if (own.length > _mostPerPlayer) _drop(own.first);
      channel.stream.listen(
        (message) => _hear(line, message),
        onDone: () => _leave(line),
        onError: (_) => _leave(line),
        cancelOnError: true,
      );
    }, pingInterval: pingEvery)(request);
  }

  void _hear(_Line line, Object? message) {
    if (message is! String ||
        message.length > _mostBytes ||
        !mayConnect(line.userId) ||
        !_limiter.allow(line.player)) {
      return _drop(line);
    }
    final Object? json;
    try {
      json = jsonDecode(message);
    } on FormatException {
      return _drop(line);
    }
    if (json case {
      'emote': final String emote,
      'at': final num at,
      'to': final List<dynamic> to,
    } when to.length <= mostAtOnce && at >= 0 && at <= _longest) {
      if (!mayPlay(line.userId, emote)) return;
      final listeners = to.map(cleanMinecraftId).whereType<String>().toSet()
        ..remove(line.player);
      if (line.audience.length + listeners.length > _mostAudience) return;
      line.audience.addAll(listeners);
      _tell(listeners, {'player': line.player, 'emote': emote, 'at': at});
    } else if (json case {'stop': true}) {
      _stop(line);
    }
  }

  void _tell(Iterable<String> players, Map<String, Object> what) {
    final message = jsonEncode(what);
    for (final player in players) {
      for (final line in [...?_lines[player]]) {
        if (mayConnect(line.userId)) {
          line.channel.sink.add(message);
        } else {
          _drop(line);
        }
      }
    }
  }

  void _stop(_Line line) {
    if (line.audience.isEmpty) return;
    final told = [...line.audience];
    line.audience.clear();
    _tell(told, {'player': line.player, 'stop': true});
  }

  void _drop(_Line line) {
    unawaited(line.channel.sink.close());
    _leave(line);
  }

  /// A game that is gone can no longer say that its emote is over.
  void _leave(_Line line) {
    final own = _lines[line.player];
    if (own == null || !own.remove(line)) return;
    if (own.isEmpty) _lines.remove(line.player);
    _count--;
    _stop(line);
  }

  void deleteUser(String userId) {
    for (final line in [
      for (final lines in _lines.values)
        for (final line in lines)
          if (line.userId == userId) line,
    ]) {
      _drop(line);
    }
  }
}
