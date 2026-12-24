import 'dart:async';

import 'package:flutter/foundation.dart';

import 'chess_analysis_store.dart';
import 'engine/engine_launcher.dart';
import 'engine/uci_engine.dart';
import 'logic/chess_com.dart';
import 'logic/chess_game.dart';
import 'logic/pgn.dart';
import 'logic/review.dart';

enum ChessDepth {
  quick(12),
  normal(16),
  deep(19);

  const ChessDepth(this.plies);

  final int plies;
}

enum ChessProblem {
  notALink,
  badPgn,
  notFound,
  unfinished,
  variant,
  refused,
  offline,
  unreadable,
  engineMissing,
  engineFailed,
}

/// The game on the board and its analysis, plus the ones done before.
class ChessAnalysisRepository extends ChangeNotifier {
  ChessAnalysisRepository({
    ChessComClient? client,
    ChessAnalysisStore? store,
    Future<UciEngine> Function()? launchEngine,
  }) : _client = client ?? ChessComClient(),
       _store = store ?? ChessAnalysisStore(),
       _launchEngine = launchEngine ?? launchChessEngine;

  static const _kept = 50;

  final ChessComClient _client;
  final ChessAnalysisStore _store;
  final Future<UciEngine> Function() _launchEngine;

  Future<void>? _loadingRecent;
  UciEngine? _engine;

  /// Goes up with everything that makes work under way pointless.
  int _run = 0;
  bool _disposed = false;

  List<AnalyzedGame> recent = const [];
  ChessDepth depth = ChessDepth.normal;
  bool fetching = false;
  bool analyzing = false;
  ChessProblem? problem;

  ChessGame? game;
  bool flipped = false;

  /// Position [ply] is the one before move [ply].
  int ply = 0;

  List<PositionEval> evals = const [];

  /// As many as there are moves with a verdict before and after them.
  List<MoveReview> reviews = const [];

  bool get isComplete => game != null && evals.length > game!.moves.length;

  double get progress =>
      game == null ? 0 : evals.length / (game!.moves.length + 1);

  double? accuracy({required bool white}) =>
      isComplete ? gameAccuracy(game!, evals, reviews, white: white) : null;

  Future<void> loadRecent() => _loadingRecent ??= () async {
    try {
      recent = await _store.load();
    } on Exception {
      recent = const [];
    }
    _notify();
  }();

  /// Takes a chess.com link or a whole PGN.
  Future<void> open(String input) async {
    final text = input.trim();
    if (text.isEmpty) return;
    final hasHeaders = RegExp(r'^\[\w+\s+"').hasMatch(text);
    final link = hasHeaders ? null : ChessComLink.parse(text);
    if (link != null) return _openLink(link);
    final looksLikePgn = hasHeaders || RegExp(r'\b1\.\s*\S').hasMatch(text);
    if (!looksLikePgn) return _reject(ChessProblem.notALink);
    try {
      await _show(parsePgn(text));
    } on UnsupportedVariantException {
      _reject(ChessProblem.variant);
    } on FormatException {
      _reject(ChessProblem.badPgn);
    }
  }

  void _reject(ChessProblem reason) {
    problem = reason;
    _notify();
  }

  Future<void> _openLink(ChessComLink link) async {
    final run = ++_run;
    await _stopEngine();
    fetching = true;
    analyzing = false;
    problem = null;
    _notify();
    try {
      final found = await _client.fetch(link);
      if (run != _run) return;
      fetching = false;
      await _show(
        found,
        blackBelow: link.username?.toLowerCase() == found.black.toLowerCase(),
      );
    } on ChessComException catch (error) {
      if (run != _run) return;
      fetching = false;
      _reject(switch (error.problem) {
        ChessComProblem.notFound => ChessProblem.notFound,
        ChessComProblem.unfinished => ChessProblem.unfinished,
        ChessComProblem.variant => ChessProblem.variant,
        ChessComProblem.refused => ChessProblem.refused,
        ChessComProblem.offline => ChessProblem.offline,
        ChessComProblem.unreadable => ChessProblem.unreadable,
      });
    }
  }

  Future<void> _show(ChessGame next, {bool blackBelow = false}) async {
    await loadRecent();
    final done = recent.where((entry) => entry.game.id == next.id).firstOrNull;
    if (done != null && done.depth >= depth.plies) {
      return openRecent(done);
    }
    game = next;
    flipped = blackBelow;
    ply = 0;
    await analyze();
  }

  Future<void> openRecent(AnalyzedGame entry) async {
    _run++;
    fetching = false;
    analyzing = false;
    problem = null;
    game = entry.game;
    flipped = entry.flipped;
    ply = 0;
    evals = entry.evals;
    reviews = _reviewsOf(entry.game, entry.evals);
    _notify();
    await _stopEngine();
  }

  static List<MoveReview> _reviewsOf(
    ChessGame game,
    List<PositionEval> evals,
  ) => [
    for (var ply = 0; ply + 1 < evals.length; ply++)
      reviewMove(game, ply, evals[ply], evals[ply + 1]),
  ];

  Future<void> removeRecent(AnalyzedGame entry) async {
    recent = [
      for (final other in recent)
        if (other.game.id != entry.game.id) other,
    ];
    _notify();
    await _store.save(recent);
  }

  /// Goes over the game on the board from the start.
  Future<void> analyze() async {
    final game = this.game;
    if (game == null) return;
    final run = ++_run;
    final depth = this.depth.plies;
    evals = const [];
    reviews = const [];
    problem = null;
    analyzing = true;
    _notify();
    await _stopEngine();
    if (run != _run) return;
    UciEngine? engine;
    try {
      engine = await _launchEngine();
      if (run != _run) return;
      _engine = engine;
      final moves = [for (final move in game.moves) move.uci];
      for (var at = 0; at <= moves.length; at++) {
        final position = game.positions[at];
        final eval =
            PositionEval.ofFinished(position) ??
            await engine.evaluate(
              startFen: game.startFen,
              moves: moves.sublist(0, at),
              whiteToMove: position.whiteToMove,
              depth: depth,
            );
        if (run != _run) return;
        evals = [...evals, eval];
        if (at > 0) {
          reviews = [
            ...reviews,
            reviewMove(game, at - 1, evals[at - 1], evals[at]),
          ];
        }
        _notify();
      }
      analyzing = false;
      _notify();
      await _remember(game, depth);
    } on EngineMissingException {
      if (run == _run) _engineProblem(ChessProblem.engineMissing);
    } on Exception catch (error) {
      debugPrint('Chess analysis stopped: $error');
      if (run == _run) _engineProblem(ChessProblem.engineFailed);
    } finally {
      if (identical(_engine, engine)) _engine = null;
      await engine?.close();
    }
  }

  void _engineProblem(ChessProblem reason) {
    analyzing = false;
    _reject(reason);
  }

  Future<void> _remember(ChessGame game, int depth) async {
    final entry = AnalyzedGame(
      game: game,
      depth: depth,
      evals: evals,
      savedAt: DateTime.now(),
      flipped: flipped,
    );
    recent = [
      entry,
      for (final other in recent)
        if (other.game.id != game.id) other,
    ].take(_kept).toList();
    _notify();
    try {
      await _store.save(recent);
    } on Exception catch (error) {
      debugPrint('Could not keep the chess analysis: $error');
    }
  }

  void setDepth(ChessDepth value) {
    depth = value;
    _notify();
  }

  void goTo(int value) {
    final last = game?.moves.length ?? 0;
    final next = value.clamp(0, last);
    if (next == ply) return;
    ply = next;
    _notify();
  }

  void flip() {
    flipped = !flipped;
    _notify();
  }

  /// Back to the start screen.
  Future<void> leave() async {
    _run++;
    game = null;
    evals = const [];
    reviews = const [];
    fetching = false;
    analyzing = false;
    problem = null;
    ply = 0;
    _notify();
    await _stopEngine();
  }

  Future<void> _stopEngine() async {
    final engine = _engine;
    _engine = null;
    await engine?.close();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _run++;
    unawaited(_stopEngine());
    _client.close();
    super.dispose();
  }
}
