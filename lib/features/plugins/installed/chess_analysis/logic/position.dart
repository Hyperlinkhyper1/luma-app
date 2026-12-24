/// The pieces, numbered as [Position.board] holds them. Black's are negative.
abstract final class Piece {
  static const pawn = 1;
  static const knight = 2;
  static const bishop = 3;
  static const rook = 4;
  static const queen = 5;
  static const king = 6;
}

/// A square is `file + rank * 8`, so a1 is 0 and h8 is 63.
String squareName(int square) =>
    '${String.fromCharCode(97 + square % 8)}${square ~/ 8 + 1}';

int? parseSquare(String name) {
  if (name.length != 2) return null;
  final file = name.codeUnitAt(0) - 97;
  final rank = name.codeUnitAt(1) - 49;
  if (file < 0 || file > 7 || rank < 0 || rank > 7) return null;
  return file + rank * 8;
}

class ChessMove {
  const ChessMove(this.from, this.to, [this.promotion = 0]);

  final int from;
  final int to;

  /// One of [Piece], or 0.
  final int promotion;

  static const _letters = {
    'n': Piece.knight,
    'b': Piece.bishop,
    'r': Piece.rook,
    'q': Piece.queen,
  };

  static ChessMove? fromUci(String uci) {
    if (uci.length != 4 && uci.length != 5) return null;
    final from = parseSquare(uci.substring(0, 2));
    final to = parseSquare(uci.substring(2, 4));
    if (from == null || to == null) return null;
    if (uci.length == 4) return ChessMove(from, to);
    final promotion = _letters[uci[4]];
    return promotion == null ? null : ChessMove(from, to, promotion);
  }

  String get uci =>
      '${squareName(from)}${squareName(to)}'
      '${promotion == 0 ? '' : ' nbrq'[promotion - 1]}';

  @override
  bool operator ==(Object other) =>
      other is ChessMove &&
      other.from == from &&
      other.to == to &&
      other.promotion == promotion;

  @override
  int get hashCode => Object.hash(from, to, promotion);

  @override
  String toString() => uci;
}

/// A position in standard chess. Never changes: [play] returns a new one.
class Position {
  Position._(
    this.board,
    this.whiteToMove,
    this.castling,
    this.enPassant,
    this.halfmoves,
    this.moveNumber,
  );

  static const startFen =
      'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1';

  static final start = Position.fromFen(startFen);

  /// Throws a [FormatException] when [fen] is not a position both sides have
  /// a king in.
  factory Position.fromFen(String fen) {
    final parts = fen.trim().split(RegExp(r'\s+'));
    final rows = parts.first.split('/');
    if (rows.length != 8) throw FormatException('Not a FEN', fen);
    final board = List.filled(64, 0);
    for (var row = 0; row < 8; row++) {
      var file = 0;
      for (final char in rows[row].split('')) {
        final skip = int.tryParse(char);
        if (skip != null) {
          file += skip;
          continue;
        }
        final piece = 'pnbrqk'.indexOf(char.toLowerCase()) + 1;
        if (piece == 0 || file > 7) throw FormatException('Not a FEN', fen);
        board[(7 - row) * 8 + file] = char == char.toUpperCase()
            ? piece
            : -piece;
        file++;
      }
      if (file != 8) throw FormatException('Not a FEN', fen);
    }
    for (final king in [Piece.king, -Piece.king]) {
      if (board.where((piece) => piece == king).length != 1) {
        throw FormatException('Not one king each', fen);
      }
    }
    String part(int index, String fallback) =>
        parts.length > index ? parts[index] : fallback;
    var castling = 0;
    final rights = part(2, '-');
    if (rights.contains('K') && board[4] == 6 && board[7] == 4) castling |= 1;
    if (rights.contains('Q') && board[4] == 6 && board[0] == 4) castling |= 2;
    if (rights.contains('k') && board[60] == -6 && board[63] == -4) {
      castling |= 4;
    }
    if (rights.contains('q') && board[60] == -6 && board[56] == -4) {
      castling |= 8;
    }
    return Position._(
      List.unmodifiable(board),
      part(1, 'w') != 'b',
      castling,
      parseSquare(part(3, '-')) ?? -1,
      int.tryParse(part(4, '0')) ?? 0,
      int.tryParse(part(5, '1')) ?? 1,
    );
  }

  final List<int> board;
  final bool whiteToMove;

  /// Bits: white short, white long, black short, black long.
  final int castling;

  /// The square a pawn just skipped, or -1.
  final int enPassant;
  final int halfmoves;
  final int moveNumber;

  static const _knightSteps = [
    (1, 2),
    (2, 1),
    (2, -1),
    (1, -2),
    (-1, -2),
    (-2, -1),
    (-2, 1),
    (-1, 2),
  ];
  static const _straight = [(1, 0), (-1, 0), (0, 1), (0, -1)];
  static const _diagonal = [(1, 1), (1, -1), (-1, 1), (-1, -1)];
  static const _allWays = [..._straight, ..._diagonal];

  static int _step(int square, int files, int ranks) {
    final file = square % 8 + files;
    final rank = square ~/ 8 + ranks;
    return file < 0 || file > 7 || rank < 0 || rank > 7 ? -1 : file + rank * 8;
  }

  static bool _attacked(List<int> board, int square, bool byWhite) {
    final sign = byWhite ? 1 : -1;
    for (final (file, rank) in _knightSteps) {
      final from = _step(square, file, rank);
      if (from >= 0 && board[from] == Piece.knight * sign) return true;
    }
    for (final (file, rank) in _allWays) {
      final from = _step(square, file, rank);
      if (from >= 0 && board[from] == Piece.king * sign) return true;
    }
    for (final file in const [-1, 1]) {
      final from = _step(square, file, -sign);
      if (from >= 0 && board[from] == Piece.pawn * sign) return true;
    }
    for (final (ways, slider) in const [
      (_straight, Piece.rook),
      (_diagonal, Piece.bishop),
    ]) {
      for (final (file, rank) in ways) {
        var from = _step(square, file, rank);
        while (from >= 0 && board[from] == 0) {
          from = _step(from, file, rank);
        }
        if (from >= 0 &&
            (board[from] == slider * sign ||
                board[from] == Piece.queen * sign)) {
          return true;
        }
      }
    }
    return false;
  }

  int kingSquare(bool white) => board.indexOf(white ? 6 : -6);

  late final bool isCheck = _attacked(
    board,
    kingSquare(whiteToMove),
    !whiteToMove,
  );

  bool get isCheckmate => isCheck && legalMoves.isEmpty;
  bool get isStalemate => !isCheck && legalMoves.isEmpty;

  late final List<ChessMove> legalMoves = [
    for (final move in _pseudoMoves())
      if (_isSafe(move)) move,
  ];

  bool _isSafe(ChessMove move) {
    final after = _boardAfter(move);
    return !_attacked(after, after.indexOf(whiteToMove ? 6 : -6), !whiteToMove);
  }

  List<ChessMove> _pseudoMoves() {
    final moves = <ChessMove>[];
    final sign = whiteToMove ? 1 : -1;
    for (var from = 0; from < 64; from++) {
      final piece = board[from] * sign;
      if (piece <= 0) continue;
      switch (piece) {
        case Piece.pawn:
          _pawnMoves(from, sign, moves);
        case Piece.knight:
          _steps(from, _knightSteps, sign, moves);
        case Piece.king:
          _steps(from, _allWays, sign, moves);
          _castles(from, sign, moves);
        case Piece.bishop:
          _slides(from, _diagonal, sign, moves);
        case Piece.rook:
          _slides(from, _straight, sign, moves);
        case Piece.queen:
          _slides(from, _allWays, sign, moves);
      }
    }
    return moves;
  }

  void _pawnMoves(int from, int sign, List<ChessMove> moves) {
    void add(int to) {
      final rank = to ~/ 8;
      if (rank == 0 || rank == 7) {
        for (final piece in const [5, 4, 3, 2]) {
          moves.add(ChessMove(from, to, piece));
        }
      } else {
        moves.add(ChessMove(from, to));
      }
    }

    final ahead = _step(from, 0, sign);
    if (ahead >= 0 && board[ahead] == 0) {
      add(ahead);
      if (from ~/ 8 == (sign > 0 ? 1 : 6)) {
        final two = _step(from, 0, 2 * sign);
        if (board[two] == 0) add(two);
      }
    }
    for (final file in const [-1, 1]) {
      final to = _step(from, file, sign);
      if (to < 0) continue;
      final skipped =
          to == enPassant &&
          to ~/ 8 == (sign > 0 ? 5 : 2) &&
          board[to - 8 * sign] == -sign;
      if (board[to] * sign < 0 || skipped) add(to);
    }
  }

  void _steps(
    int from,
    List<(int, int)> steps,
    int sign,
    List<ChessMove> moves,
  ) {
    for (final (file, rank) in steps) {
      final to = _step(from, file, rank);
      if (to >= 0 && board[to] * sign <= 0) moves.add(ChessMove(from, to));
    }
  }

  void _slides(
    int from,
    List<(int, int)> ways,
    int sign,
    List<ChessMove> moves,
  ) {
    for (final (file, rank) in ways) {
      var to = _step(from, file, rank);
      while (to >= 0 && board[to] * sign <= 0) {
        moves.add(ChessMove(from, to));
        if (board[to] != 0) break;
        to = _step(to, file, rank);
      }
    }
  }

  void _castles(int from, int sign, List<ChessMove> moves) {
    final rights = sign > 0 ? castling & 3 : castling >> 2;
    if (rights == 0 || _attacked(board, from, sign < 0)) return;
    bool empty(List<int> offsets) =>
        offsets.every((offset) => board[from + offset] == 0);
    if (rights & 1 != 0 &&
        empty(const [1, 2]) &&
        !_attacked(board, from + 1, sign < 0)) {
      moves.add(ChessMove(from, from + 2));
    }
    if (rights & 2 != 0 &&
        empty(const [-1, -2, -3]) &&
        !_attacked(board, from - 1, sign < 0)) {
      moves.add(ChessMove(from, from - 2));
    }
  }

  List<int> _boardAfter(ChessMove move) {
    final after = List.of(board);
    final piece = board[move.from];
    final sign = piece.sign;
    after[move.from] = 0;
    after[move.to] = move.promotion == 0 ? piece : move.promotion * sign;
    if (piece.abs() == Piece.pawn &&
        move.from % 8 != move.to % 8 &&
        board[move.to] == 0) {
      after[move.to - 8 * sign] = 0;
    }
    if (piece.abs() == Piece.king && (move.to - move.from).abs() == 2) {
      final short = move.to > move.from;
      after[short ? move.from + 3 : move.from - 4] = 0;
      after[short ? move.from + 1 : move.from - 1] = Piece.rook * sign;
    }
    return after;
  }

  static int _rightsLostAt(int square) => switch (square) {
    4 => 3,
    7 => 1,
    0 => 2,
    60 => 12,
    63 => 4,
    56 => 8,
    _ => 0,
  };

  /// Plays [move], which has to be one of [legalMoves].
  Position play(ChessMove move) {
    final piece = board[move.from].abs();
    final pawn = piece == Piece.pawn;
    final capture = board[move.to] != 0;
    return Position._(
      List.unmodifiable(_boardAfter(move)),
      !whiteToMove,
      castling & ~_rightsLostAt(move.from) & ~_rightsLostAt(move.to),
      pawn && (move.to - move.from).abs() == 16
          ? (move.from + move.to) ~/ 2
          : -1,
      pawn || capture ? 0 : halfmoves + 1,
      whiteToMove ? moveNumber : moveNumber + 1,
    );
  }

  bool isCapture(ChessMove move) =>
      board[move.to] != 0 ||
      (board[move.from].abs() == Piece.pawn && move.from % 8 != move.to % 8);

  /// [move] in the notation chess books use, e.g. `Nxf3+`.
  String san(ChessMove move) {
    final piece = board[move.from].abs();
    final text = StringBuffer();
    if (piece == Piece.king && (move.to - move.from).abs() == 2) {
      text.write(move.to > move.from ? 'O-O' : 'O-O-O');
    } else {
      if (piece == Piece.pawn) {
        if (isCapture(move)) text.write(squareName(move.from)[0]);
      } else {
        text.write(' NBRQK'[piece - 1]);
        final rivals = legalMoves.where(
          (other) =>
              other.to == move.to &&
              other.from != move.from &&
              board[other.from] == board[move.from],
        );
        if (rivals.isNotEmpty) {
          final name = squareName(move.from);
          if (rivals.every((other) => other.from % 8 != move.from % 8)) {
            text.write(name[0]);
          } else if (rivals.every(
            (other) => other.from ~/ 8 != move.from ~/ 8,
          )) {
            text.write(name[1]);
          } else {
            text.write(name);
          }
        }
      }
      if (isCapture(move)) text.write('x');
      text.write(squareName(move.to));
      if (move.promotion != 0) text.write('=${' NBRQ'[move.promotion - 1]}');
    }
    final after = play(move);
    if (after.isCheck) text.write(after.legalMoves.isEmpty ? '#' : '+');
    return text.toString();
  }

  static final _san = RegExp(
    r'^([NBRQK])?([a-h])?([1-8])?[x:]?([a-h][1-8])(?:=?([NBRQ]))?$',
  );

  /// The legal move that [san] means, or null when there is none or more
  /// than one.
  ChessMove? parseSan(String san) {
    final text = san.replaceAll(RegExp(r'[+#!?]+$'), '');
    final castle = text.replaceAll('0', 'O');
    if (castle == 'O-O' || castle == 'O-O-O') {
      final from = kingSquare(whiteToMove);
      final move = ChessMove(from, castle == 'O-O' ? from + 2 : from - 2);
      return board[from].abs() == Piece.king && legalMoves.contains(move)
          ? move
          : null;
    }
    final match = _san.firstMatch(text);
    if (match == null) return null;
    final piece = match[1] == null
        ? Piece.pawn
        : ' NBRQK'.indexOf(match[1]!) + 1;
    final promotion = match[5] == null ? 0 : ' NBRQ'.indexOf(match[5]!) + 1;
    final to = parseSquare(match[4]!);
    final found = legalMoves.where((move) {
      final name = squareName(move.from);
      return move.to == to &&
          board[move.from].abs() == piece &&
          move.promotion == promotion &&
          (match[2] == null || name[0] == match[2]) &&
          (match[3] == null || name[1] == match[3]);
    }).toList();
    return found.length == 1 ? found.single : null;
  }
}
