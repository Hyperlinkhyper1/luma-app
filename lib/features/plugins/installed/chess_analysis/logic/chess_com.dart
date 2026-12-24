import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'chess_game.dart';
import 'position.dart';

/// A link to one game on chess.com.
class ChessComLink {
  const ChessComLink({required this.id, this.daily, this.username});

  /// A number, or the UUID that chess.com's own PGN files use.
  final String id;

  /// Null when the link doesn't tell what kind of game it is.
  final bool? daily;

  /// Whose side the link was shared from.
  final String? username;

  static final _id = RegExp(
    r'^(\d{1,20}|[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12})$',
    caseSensitive: false,
  );

  /// Finds the link in [text], which may be a whole shared message.
  static ChessComLink? parse(String text) {
    final found = RegExp(
      r'(?:https?://)?(?:[a-z0-9-]+\.)*chess\.com/[^\s<>"]+',
      caseSensitive: false,
    ).firstMatch(text);
    if (found == null) return null;
    if (found.start > 0 &&
        RegExp(r'[\w.@/-]').hasMatch(text[found.start - 1])) {
      return null;
    }
    final address = found[0]!;
    final uri = Uri.tryParse(
      address.toLowerCase().startsWith('http') ? address : 'https://$address',
    );
    if (uri == null) return null;
    final segments = [
      for (final segment in uri.pathSegments)
        if (segment.isNotEmpty) segment.toLowerCase(),
    ];
    final old = RegExp(r'(?:^|&)g=(\d+)').firstMatch(uri.fragment);
    if (segments.lastOrNull == 'live' && old != null) {
      return ChessComLink(id: old[1]!, daily: false);
    }
    if (!segments.contains('game') || segments.contains('computer')) {
      return null;
    }
    final id = segments.where(_id.hasMatch).firstOrNull;
    if (id == null) return null;
    String? username;
    try {
      username = uri.queryParameters['username'];
    } on FormatException {
      username = null;
    }
    return ChessComLink(
      id: id,
      daily: segments.contains('daily')
          ? true
          : segments.contains('live')
          ? false
          : null,
      username: username,
    );
  }
}

enum ChessComProblem {
  notFound,
  unfinished,
  variant,
  refused,
  offline,
  unreadable,
}

class ChessComException implements Exception {
  const ChessComException(this.problem);

  final ChessComProblem problem;

  @override
  String toString() => 'ChessComException(${problem.name})';
}

/// Fetches one game from chess.com, only when the user asks for it.
///
/// chess.com's published API can't look a game up by its id, so this asks the
/// address the site's own game page uses.
class ChessComClient {
  ChessComClient({http.Client? client}) : _client = client ?? http.Client();

  static const _timeout = Duration(seconds: 20);

  final http.Client _client;

  void close() => _client.close();

  Future<ChessGame> fetch(ChessComLink link) async {
    final kinds = switch (link.daily) {
      true => const ['daily'],
      false => const ['live'],
      null => const ['live', 'daily'],
    };
    for (final kind in kinds) {
      final http.Response response;
      try {
        response = await _client
            .get(
              Uri.https('www.chess.com', '/callback/$kind/game/${link.id}'),
              headers: const {
                'User-Agent': 'luma',
                'Accept': 'application/json',
              },
            )
            .timeout(_timeout);
      } on Exception {
        throw const ChessComException(ChessComProblem.offline);
      }
      if (response.statusCode == 404) continue;
      if (response.statusCode != 200) {
        throw const ChessComException(ChessComProblem.refused);
      }
      return parseGame(utf8.decode(response.bodyBytes, allowMalformed: true));
    }
    throw const ChessComException(ChessComProblem.notFound);
  }

  static ChessGame parseGame(String body) {
    try {
      final json = jsonDecode(body) as Map<String, Object?>;
      final game = json['game'] as Map<String, Object?>;
      if (game['type'] != 'chess') {
        throw const ChessComException(ChessComProblem.variant);
      }
      if (game['isFinished'] != true) {
        throw const ChessComException(ChessComProblem.unfinished);
      }
      final headers = game['pgnHeaders'] as Map<String, Object?>;
      final setup = '${game['initialSetup'] ?? ''}'.trim();
      final startFen = setup.isNotEmpty
          ? setup
          : headers['FEN'] as String? ?? Position.startFen;
      final moves = ChessGame.checkedMoves(
        startFen,
        decodeMoves(game['moveList'] as String),
      );
      if (moves.isEmpty) {
        throw const ChessComException(ChessComProblem.unreadable);
      }
      final live = game['isLiveGame'] == true;
      final times = '${live ? game['moveTimestamps'] ?? '' : ''}'
          .split(',')
          .map(int.tryParse)
          .nonNulls
          .toList();
      final id = '${game['id']}';
      return ChessGame(
        id: 'chesscom:${live ? 'live' : 'daily'}:$id',
        url: 'https://www.chess.com/game/${live ? 'live' : 'daily'}/$id',
        white: headers['White'] as String? ?? '?',
        black: headers['Black'] as String? ?? '?',
        whiteElo: (headers['WhiteElo'] as num?)?.toInt(),
        blackElo: (headers['BlackElo'] as num?)?.toInt(),
        result: headers['Result'] as String? ?? '*',
        date: headers['Date'] as String?,
        eco: headers['ECO'] as String?,
        startFen: startFen,
        moves: moves,
        clocks: times.length >= moves.length
            ? [
                for (final tenths in times.take(moves.length))
                  Duration(milliseconds: tenths * 100),
              ]
            : const [],
      );
    } on FormatException {
      throw const ChessComException(ChessComProblem.unreadable);
    } on TypeError {
      throw const ChessComException(ChessComProblem.unreadable);
    }
  }

  static const _alphabet =
      'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789!?'
      '{~}(^)[_]@#\$,./&-*++=';

  /// chess.com writes a move as two characters: the square it leaves and the
  /// one it goes to, or past those the promotion and its direction.
  static List<ChessMove> decodeMoves(String text) {
    if (text.length.isOdd) throw const FormatException('Half a move');
    return [
      for (var i = 0; i < text.length; i += 2)
        _decodeMove(_alphabet.indexOf(text[i]), _alphabet.indexOf(text[i + 1])),
    ];
  }

  static ChessMove _decodeMove(int from, int to) {
    if (from < 0 || from > 63 || to < 0 || to > 75) {
      throw const FormatException('Not a move in standard chess');
    }
    if (to < 64) return ChessMove(from, to);
    const pieces = [Piece.queen, Piece.knight, Piece.rook, Piece.bishop];
    final square = from + (from < 16 ? -8 : 8) + (to - 1) % 3 - 1;
    if (square < 0 || square > 63) throw const FormatException('Off the board');
    return ChessMove(from, square, pieces[(to - 64) ~/ 3]);
  }
}
