import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'logic/chess_game.dart';
import 'logic/review.dart';

/// A game with the engine's verdict on every position in it.
class AnalyzedGame {
  const AnalyzedGame({
    required this.game,
    required this.depth,
    required this.evals,
    required this.savedAt,
    this.flipped = false,
  });

  final ChessGame game;
  final int depth;

  /// One per position, so one more than there are moves.
  final List<PositionEval> evals;
  final DateTime savedAt;

  /// Whether Black is at the bottom of the board.
  final bool flipped;

  Map<String, Object?> toJson() => {
    'game': game.toJson(),
    'depth': depth,
    'evals': [for (final eval in evals) eval.toJson()],
    'savedAt': savedAt.toUtc().toIso8601String(),
    'flipped': flipped,
  };

  static AnalyzedGame fromJson(Map<String, Object?> json) {
    final game = ChessGame.fromJson(json['game'] as Map<String, Object?>);
    final evals = [
      for (final eval in json['evals'] as List)
        PositionEval.fromJson(eval as Map<String, Object?>),
    ];
    if (evals.length != game.moves.length + 1) {
      throw const FormatException('Not a whole analysis');
    }
    return AnalyzedGame(
      game: game,
      depth: json['depth'] as int,
      evals: evals,
      savedAt: DateTime.parse(json['savedAt'] as String),
      flipped: json['flipped'] == true,
    );
  }
}

/// Keeps finished analyses in one file on this device.
class ChessAnalysisStore {
  ChessAnalysisStore({Future<Directory> Function()? directory})
    : _directory = directory ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _directory;
  Future<void> _writing = Future.value();

  Future<File> _file() async =>
      File('${(await _directory()).path}/chess_analysis.json');

  Future<List<AnalyzedGame>> load() async {
    final file = await _file();
    if (!await file.exists()) return [];
    final List<Object?> entries;
    try {
      entries = jsonDecode(await file.readAsString()) as List;
    } on Exception {
      return [];
    } on TypeError {
      return [];
    }
    final games = <AnalyzedGame>[];
    for (final entry in entries) {
      try {
        games.add(AnalyzedGame.fromJson(entry as Map<String, Object?>));
      } on FormatException {
        continue;
      } on TypeError {
        continue;
      }
    }
    return games;
  }

  Future<void> save(List<AnalyzedGame> games) {
    final text = jsonEncode([for (final game in games) game.toJson()]);
    return _writing = _writing.catchError((Object _) {}).then((_) async {
      final file = await _file();
      await file.parent.create(recursive: true);
      final fresh = File('${file.path}.new');
      await fresh.writeAsString(text, flush: true);
      await fresh.rename(file.path);
    });
  }
}
