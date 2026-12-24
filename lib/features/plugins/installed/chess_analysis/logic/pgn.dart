import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'chess_game.dart';
import 'position.dart';

/// Reads the first game in [pgn]. Throws a [FormatException] when there are
/// no moves in it, or one that can't be played.
ChessGame parsePgn(String pgn) {
  final headers = <String, String>{};
  final headerLine = RegExp(r'^\s*\[(\w+)\s+"((?:[^"\\]|\\.)*)"\]\s*$');
  final body = StringBuffer();
  var inMoves = false;
  for (final line in const LineSplitter().convert(pgn)) {
    final header = headerLine.firstMatch(line);
    if (header != null) {
      if (inMoves) break;
      headers[header[1]!] = header[2]!.replaceAllMapped(
        RegExp(r'\\(.)'),
        (match) => match[1]!,
      );
    } else {
      if (line.trimLeft().startsWith('%')) continue;
      if (line.trim().isNotEmpty) inMoves = true;
      body.writeln(line);
    }
  }
  final variant = headers['Variant']?.toLowerCase();
  if (variant != null &&
      !const {'standard', 'chess', 'from position'}.contains(variant)) {
    throw const UnsupportedVariantException();
  }

  final startFen = headers['FEN'] ?? Position.startFen;
  var position = Position.fromFen(startFen);
  final moves = <ChessMove>[];
  final clocks = <int, Duration>{};
  var result = headers['Result'] ?? '*';
  final token = RegExp(r'\{([^}]*)\}|;[^\n]*|\(|\)|[^\s(){};]+');
  var depth = 0;
  for (final match in token.allMatches(body.toString())) {
    final text = match[0]!;
    if (text == '(') {
      depth++;
    } else if (text == ')') {
      if (depth > 0) depth--;
    } else if (depth > 0 || text.startsWith(';') || text.startsWith(r'$')) {
      continue;
    } else if (text.startsWith('{')) {
      final clock = _clock(match[1]!);
      if (clock != null && moves.isNotEmpty) clocks[moves.length - 1] = clock;
    } else if (const {'1-0', '0-1', '1/2-1/2', '*'}.contains(text)) {
      result = text;
      break;
    } else {
      final san = text.replaceFirst(RegExp(r'^\d+\.*'), '');
      if (san.replaceAll(RegExp(r'[.!?]'), '').isEmpty) continue;
      final move = position.parseSan(san);
      if (move == null) throw FormatException('Not a legal move', san);
      moves.add(move);
      position = position.play(move);
    }
  }
  if (moves.isEmpty) throw const FormatException('No moves');

  String? named(String key) {
    final value = headers[key]?.trim();
    return value == null || value.isEmpty || value == '?' ? null : value;
  }

  final white = named('White') ?? '?';
  final black = named('Black') ?? '?';
  final key = [white, black, named('Date'), startFen, ...moves].join(' ');
  return ChessGame(
    id: 'pgn:${sha256.convert(utf8.encode(key)).toString().substring(0, 24)}',
    white: white,
    black: black,
    whiteElo: int.tryParse(headers['WhiteElo'] ?? ''),
    blackElo: int.tryParse(headers['BlackElo'] ?? ''),
    result: result,
    date: named('Date'),
    eco: named('ECO'),
    opening: named('Opening') ?? openingFromUrl(named('ECOUrl')),
    startFen: startFen,
    moves: moves,
    clocks: clocks.length == moves.length
        ? [for (var ply = 0; ply < moves.length; ply++) clocks[ply]!]
        : const [],
  );
}

class UnsupportedVariantException implements Exception {
  const UnsupportedVariantException();
}

/// `…/openings/Modern-Defense-3.Nc3-Bg7` names the opening "Modern Defense".
String? openingFromUrl(String? url) {
  if (url == null) return null;
  final name = Uri.tryParse(url)?.pathSegments.lastOrNull;
  if (name == null) return null;
  final words = name
      .split('-')
      .takeWhile((word) => !RegExp(r'^(\d|\.\.\.)').hasMatch(word));
  return words.isEmpty ? null : words.join(' ');
}

Duration? _clock(String comment) {
  final match = RegExp(
    r'\[%clk\s+(\d+):(\d+):(\d+)(?:\.(\d+))?\]',
  ).firstMatch(comment);
  if (match == null) return null;
  return Duration(
    hours: int.parse(match[1]!),
    minutes: int.parse(match[2]!),
    seconds: int.parse(match[3]!),
    milliseconds: int.parse((match[4] ?? '0').padRight(3, '0').substring(0, 3)),
  );
}
