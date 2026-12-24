import 'position.dart';

/// A finished game: who played, and every move.
class ChessGame {
  ChessGame({
    required this.id,
    required this.white,
    required this.black,
    required this.moves,
    this.url,
    this.whiteElo,
    this.blackElo,
    this.result = '*',
    this.date,
    this.eco,
    this.opening,
    this.startFen = Position.startFen,
    this.clocks = const [],
  });

  /// The same game always gets the same id, whatever link it came from.
  final String id;
  final String? url;
  final String white;
  final String black;
  final int? whiteElo;
  final int? blackElo;

  /// `1-0`, `0-1`, `1/2-1/2` or `*`.
  final String result;

  /// As PGN writes it: `2026.11.30`.
  final String? date;
  final String? eco;
  final String? opening;
  final String startFen;
  final List<ChessMove> moves;

  /// What the player had left after each move. Empty without clock times.
  final List<Duration> clocks;

  /// The position before each move, and the last one.
  late final List<Position> positions = () {
    var position = Position.fromFen(startFen);
    return [position, for (final move in moves) position = position.play(move)];
  }();

  late final List<String> sans = [
    for (var ply = 0; ply < moves.length; ply++) positions[ply].san(moves[ply]),
  ];

  bool isWhiteMove(int ply) => positions[ply].whiteToMove;

  Map<String, Object?> toJson() => {
    'id': id,
    'url': url,
    'white': white,
    'black': black,
    'whiteElo': whiteElo,
    'blackElo': blackElo,
    'result': result,
    'date': date,
    'eco': eco,
    'opening': opening,
    'startFen': startFen,
    'moves': moves.map((move) => move.uci).join(' '),
    'clocks': [for (final clock in clocks) clock.inMilliseconds],
  };

  factory ChessGame.fromJson(Map<String, Object?> json) {
    final startFen = json['startFen'] as String;
    return ChessGame(
      id: json['id'] as String,
      url: json['url'] as String?,
      white: json['white'] as String,
      black: json['black'] as String,
      whiteElo: json['whiteElo'] as int?,
      blackElo: json['blackElo'] as int?,
      result: json['result'] as String,
      date: json['date'] as String?,
      eco: json['eco'] as String?,
      opening: json['opening'] as String?,
      startFen: startFen,
      moves: checkedMoves(startFen, [
        for (final uci in (json['moves'] as String).split(' '))
          if (uci.isNotEmpty) ChessMove.fromUci(uci),
      ]),
      clocks: [
        for (final clock in json['clocks'] as List)
          Duration(milliseconds: clock as int),
      ],
    );
  }

  /// [moves] when all of them can be played one after the other, and
  /// otherwise a [FormatException].
  static List<ChessMove> checkedMoves(
    String startFen,
    Iterable<ChessMove?> moves,
  ) {
    var position = Position.fromFen(startFen);
    final checked = <ChessMove>[];
    for (final move in moves) {
      if (move == null || !position.legalMoves.contains(move)) {
        throw FormatException('Move ${checked.length + 1} is not legal');
      }
      checked.add(move);
      position = position.play(move);
    }
    return checked;
  }
}
