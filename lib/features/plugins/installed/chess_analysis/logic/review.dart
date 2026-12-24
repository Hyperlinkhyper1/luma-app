import 'dart:math';

import 'chess_game.dart';
import 'position.dart';

/// How good a position is for White: in hundredths of a pawn, or as the
/// number of moves to mate (negative when Black mates).
class Score {
  const Score.cp(int this.cp) : mate = null;
  const Score.mate(int this.mate) : cp = null;

  final int? cp;
  final int? mate;

  /// White's chance to win from 0 to 100, with the curve Lichess measured on
  /// its players' games.
  double get whiteChance {
    final mate = this.mate;
    if (mate != null) return mate > 0 ? 100 : 0;
    return 50 + 50 * (2 / (1 + exp(-0.00368208 * cp!.clamp(-1000, 1000))) - 1);
  }

  double chanceFor({required bool white}) =>
      white ? whiteChance : 100 - whiteChance;

  Score get flipped => mate == null ? Score.cp(-cp!) : Score.mate(-mate!);

  String get label {
    final mate = this.mate;
    if (mate != null) return mate < 0 ? '-M${-mate}' : 'M$mate';
    final pawns = cp! / 100;
    return '${pawns > 0 ? '+' : ''}${pawns.toStringAsFixed(1)}';
  }

  Map<String, Object?> toJson() => {'cp': ?cp, 'mate': ?mate};

  static Score fromJson(Map<String, Object?> json) => json['mate'] is int
      ? Score.mate(json['mate'] as int)
      : Score.cp(json['cp'] as int);
}

/// What the engine makes of one position.
class PositionEval {
  const PositionEval({required this.score, this.line = const [], this.second});

  final Score score;

  /// The best moves for both sides from here, in UCI notation.
  final List<String> line;

  /// The score after the second best move, when there is one.
  final Score? second;

  String? get best => line.firstOrNull;

  /// The verdict on a position in which the game is over, which no engine is
  /// needed for. Null while there are moves to play.
  static PositionEval? ofFinished(Position position) {
    if (position.legalMoves.isNotEmpty) return null;
    if (!position.isCheck) return const PositionEval(score: Score.cp(0));
    return PositionEval(
      score: position.whiteToMove ? const Score.mate(-1) : const Score.mate(1),
    );
  }

  Map<String, Object?> toJson() => {
    'score': score.toJson(),
    'line': line.join(' '),
    'second': ?second?.toJson(),
  };

  static PositionEval fromJson(Map<String, Object?> json) => PositionEval(
    score: Score.fromJson(json['score'] as Map<String, Object?>),
    line: [
      for (final move in (json['line'] as String).split(' '))
        if (move.isNotEmpty) move,
    ],
    second: json['second'] == null
        ? null
        : Score.fromJson(json['second'] as Map<String, Object?>),
  );
}

enum MoveGrade {
  great,
  best,
  excellent,
  good,
  forced,
  inaccuracy,
  mistake,
  blunder,
}

class MoveReview {
  const MoveReview({
    required this.grade,
    required this.chanceLost,
    required this.accuracy,
  });

  final MoveGrade grade;

  /// Winning chance the move gave away, in percentage points.
  final double chanceLost;

  /// 0 to 100.
  final double accuracy;
}

/// Grades the move at [ply] from the verdicts before and after it.
MoveReview reviewMove(
  ChessGame game,
  int ply,
  PositionEval before,
  PositionEval after,
) {
  final position = game.positions[ply];
  final move = game.moves[ply];
  final white = position.whiteToMove;
  final isBest = before.best == move.uci;
  final chance = before.score.chanceFor(white: white);
  final lost = isBest
      ? 0.0
      : max(0.0, chance - after.score.chanceFor(white: white));
  final accuracy = (103.1668 * exp(-0.04354 * lost) - 3.1669).clamp(0.0, 100.0);

  final MoveGrade grade;
  if (position.legalMoves.length == 1) {
    grade = MoveGrade.forced;
  } else if (isBest) {
    final second = before.second;
    final recapture =
        ply > 0 &&
        game.moves[ply - 1].to == move.to &&
        game.positions[ply - 1].isCapture(game.moves[ply - 1]);
    final onlyMove =
        second != null &&
        !recapture &&
        chance >= 25 &&
        chance - second.chanceFor(white: white) >= 15;
    grade = onlyMove ? MoveGrade.great : MoveGrade.best;
  } else {
    grade = switch (lost) {
      < 2 => MoveGrade.excellent,
      < 5 => MoveGrade.good,
      < 10 => MoveGrade.inaccuracy,
      < 20 => MoveGrade.mistake,
      _ => MoveGrade.blunder,
    };
  }
  return MoveReview(grade: grade, chanceLost: lost, accuracy: accuracy);
}

/// One player's accuracy over the whole game, worked out the way Lichess
/// does: moves in the tense part of a game weigh more, and one very bad move
/// is not hidden by many easy ones. Null when the player made no moves.
double? gameAccuracy(
  ChessGame game,
  List<PositionEval> evals,
  List<MoveReview> reviews, {
  required bool white,
}) {
  final chances = [for (final eval in evals) eval.score.whiteChance];
  final window = (game.moves.length ~/ 10).clamp(2, 8);
  var weighted = 0.0;
  var weights = 0.0;
  var inverse = 0.0;
  var count = 0;
  for (var ply = 0; ply < game.moves.length; ply++) {
    if (game.isWhiteMove(ply) != white) continue;
    final end = min(chances.length, max(window, ply + 2));
    final part = chances.sublist(max(0, end - window), end);
    final mean = part.reduce((a, b) => a + b) / part.length;
    final spread = sqrt(
      part.fold(0.0, (sum, x) => sum + (x - mean) * (x - mean)) / part.length,
    );
    final weight = spread.clamp(0.5, 12.0);
    final accuracy = reviews[ply].accuracy;
    weighted += accuracy * weight;
    weights += weight;
    inverse += 1 / max(accuracy, 1);
    count++;
  }
  if (count == 0) return null;
  return (weighted / weights + count / inverse) / 2;
}
