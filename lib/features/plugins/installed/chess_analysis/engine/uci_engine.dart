import 'dart:async';

import '../logic/review.dart';

/// Carries lines to and from a chess engine that speaks UCI.
abstract interface class UciTransport {
  /// Closes, or gives an error, once the engine is gone.
  Stream<String> get lines;

  void send(String command);

  Future<void> close();
}

/// There is no engine on this device to run.
class EngineMissingException implements Exception {
  const EngineMissingException();
}

class EngineStoppedException implements Exception {
  const EngineStoppedException([this.reason = '']);

  final String reason;

  @override
  String toString() => 'EngineStoppedException($reason)';
}

/// A running chess engine. It works on one position at a time.
class UciEngine {
  UciEngine._(this._transport) {
    _subscription = _transport.lines.listen(
      _onLine,
      onError: (Object error) => _fail('$error'),
      onDone: () => _fail('closed'),
    );
  }

  /// The number of moves the engine compares, enough to tell whether a move
  /// was the only good one.
  static const _choices = 2;
  static const _startTimeout = Duration(seconds: 30);
  static const _searchTimeout = Duration(seconds: 60);

  static Future<UciEngine> start(UciTransport transport) async {
    final engine = UciEngine._(transport);
    try {
      await engine._ask('uci', 'uciok', _startTimeout);
      transport
        ..send('setoption name MultiPV value $_choices')
        ..send('setoption name Hash value 32')
        ..send('ucinewgame');
      await engine._ask('isready', 'readyok', _startTimeout);
      return engine;
    } catch (_) {
      await engine.close();
      rethrow;
    }
  }

  final UciTransport _transport;
  late final StreamSubscription<String> _subscription;
  Completer<void>? _waiting;
  String _until = '';
  EngineStoppedException? _failure;
  final _infos = <int, UciInfo>{};

  void _onLine(String chunk) {
    for (final line in chunk.split('\n')) {
      final text = line.trim();
      final info = UciInfo.parse(text);
      if (info != null) _infos[info.choice] = info;
      if (_until.isNotEmpty && text.split(' ').first == _until) {
        _until = '';
        _waiting?.complete();
        _waiting = null;
      }
    }
  }

  void _fail(String reason) {
    _failure ??= EngineStoppedException(reason);
    _until = '';
    _waiting?.completeError(_failure!);
    _waiting = null;
  }

  Future<void> _ask(String command, String until, Duration timeout) {
    if (_failure case final failure?) return Future.error(failure);
    if (_waiting != null) throw StateError('The engine is already busy');
    final waiting = _waiting = Completer<void>();
    _until = until;
    _transport.send(command);
    return waiting.future.timeout(
      timeout,
      onTimeout: () {
        _fail('no answer to $command');
        throw _failure!;
      },
    );
  }

  /// Looks [depth] half-moves ahead from the position after [moves]. The
  /// engine gets the whole game, so that it sees repetitions coming.
  Future<PositionEval> evaluate({
    required String startFen,
    required List<String> moves,
    required bool whiteToMove,
    required int depth,
  }) async {
    _infos.clear();
    _transport.send(
      'position fen $startFen${moves.isEmpty ? '' : ' moves ${moves.join(' ')}'}',
    );
    await _ask('go depth $depth movetime 5000', 'bestmove', _searchTimeout);
    final best = _infos[1];
    if (best == null) throw const EngineStoppedException('no verdict');
    Score forWhite(Score score) => whiteToMove ? score : score.flipped;
    final second = _infos[2]?.score;
    return PositionEval(
      score: forWhite(best.score),
      line: best.line.take(10).toList(),
      second: second == null ? null : forWhite(second),
    );
  }

  Future<void> close() async {
    _fail('closed');
    await _subscription.cancel();
    await _transport.close();
  }
}

/// One `info` line with a score in it, seen from the side to move.
class UciInfo {
  const UciInfo({
    required this.choice,
    required this.score,
    required this.line,
  });

  /// 1 for the best move, 2 for the one after that.
  final int choice;
  final Score score;
  final List<String> line;

  static UciInfo? parse(String text) {
    if (!text.startsWith('info ')) return null;
    final words = text.split(RegExp(r'\s+'));
    final pv = words.indexOf('pv');
    final at = words.indexOf('score');
    if (pv < 0 || at < 0 || at + 2 >= words.length) return null;
    if (words.contains('lowerbound') || words.contains('upperbound')) {
      return null;
    }
    final value = int.tryParse(words[at + 2]);
    if (value == null) return null;
    final choice = words.indexOf('multipv');
    return UciInfo(
      choice: choice < 0 ? 1 : int.tryParse(words[choice + 1]) ?? 1,
      score: words[at + 1] == 'mate' ? Score.mate(value) : Score.cp(value),
      line: words.sublist(pv + 1),
    );
  }
}
