import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:luma/features/plugins/installed/chess_analysis/chess_analysis_page.dart';
import 'package:luma/features/plugins/installed/chess_analysis/chess_analysis_repository.dart';
import 'package:luma/features/plugins/installed/chess_analysis/chess_analysis_scope.dart';
import 'package:luma/features/plugins/installed/chess_analysis/chess_analysis_store.dart';
import 'package:luma/features/plugins/installed/chess_analysis/engine/engine_server.dart';
import 'package:luma/features/plugins/installed/chess_analysis/engine/uci_engine.dart';
import 'package:luma/features/plugins/installed/chess_analysis/logic/chess_com.dart';
import 'package:luma/features/plugins/installed/chess_analysis/logic/pgn.dart';
import 'package:luma/features/plugins/installed/chess_analysis/logic/position.dart';
import 'package:luma/features/plugins/installed/chess_analysis/logic/review.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';

/// One game as chess.com encodes it, and as its own PGN writes it.
const _encoded =
    'kA2Ugv92lBZRbs5Qow6Zfo76egZxox6xBJQKsHxZdyKvmvYQJQXQHs!TcM8!adZXyk3VMT2T'
    'jrWGgoT2fe97pF0SFNUMsCRJCIX0ItGyvDyrirMDtD0MDS1SeSJBSQ79kU4idfMuQYinoxnp'
    'xpumpxmfxEfmExmKYZKLUL9LrzLNxENhAIhcZJcAzHBtEvtlvm2sIQsGJlGlmlAIltIHtBHb'
    'BJ!1JRbd';
const _pgn = '''
[Event "Live Chess"]
[Site "Chess.com"]
[White "Ann"]
[Black "Ben"]
[Result "0-1"]
[ECOUrl "https://www.chess.com/openings/Modern-Defense-3.Nc3-Bg7-4.Nf3-Nc6"]
[Link "https://www.chess.com/game/live/12345"]

1. c4 g6 2. Nf3 Bg7 3. d4 d6 4. Nc3 Nc6 5. g3 Bd7 6. Bg2 Qc8 7. O-O Bh3 8. Bxh3
Qxh3 9. d5 Ne5 10. Nb5 Qd7 11. Qa4 Nxf3+ 12. exf3 c6 13. dxc6 bxc6 14. Nc3 Nf6
15. Bg5 O-O 16. Rad1 Qb7 17. Qc2 h6 18. Bxf6 Bxf6 19. b3 a5 20. Kg2 Bg7 21. Rfe1
Rfd8 22. h4 e6 23. h5 g5 24. Ne4 d5 25. Nc5 Qe7 26. Nd3 a4 27. f4 axb3 28. axb3
gxf4 29. Nxf4 Qg5 30. Nxe6 fxe6 31. Rxe6 d4 32. Rxc6 Rf8 33. Qg6 Ra2 34. Rf1 Qe3
35. Rc7 Raxf2+ 36. Kh3 Rh2+ 37. Kxh2 Qe2+ 38. Kh3 Qxf1+ 39. Kg4 Qe2+ 40. Kh3 Qe5
41. Rd7 Qf5+ 42. Qxf5 Rxf5 43. b4 Rxh5+ 44. Kg4 Rh1 45. c5 Rc1 46. Rd5 Rc4 47. b5
d3+ 48. Kf3 d2 49. Ke2 Bc3 50. c6 Ba5 51. Rxd2 Bxd2 52. Kxd2 Rc5 53. Kd3 Rxb5
54. Kd4 Rb1 55. Kd5 Kf7 56. Kd6 Rd1+ 0-1
''';

String _callback({
  String moves = _encoded,
  String type = 'chess',
  bool finished = true,
}) => jsonEncode({
  'game': {
    'id': 12345,
    'type': type,
    'isFinished': finished,
    'isLiveGame': true,
    'initialSetup': '',
    'moveList': moves,
    'moveTimestamps': [
      for (var i = 0; i <= moves.length ~/ 2; i++) 1800 - i,
    ].join(','),
    'pgnHeaders': {
      'White': 'Ann',
      'Black': 'Ben',
      'WhiteElo': 1500,
      'BlackElo': 1510,
      'Result': '0-1',
      'Date': '2026.11.30',
      'ECO': 'A41',
    },
  },
});

int _perft(Position position, int depth) => depth == 0
    ? 1
    : position.legalMoves.fold(
        0,
        (sum, move) => sum + _perft(position.play(move), depth - 1),
      );

/// Answers every search at once: the first legal-looking move, a level game.
class _FakeTransport implements UciTransport {
  _FakeTransport({this.silent = false});

  final bool silent;
  final _lines = StreamController<String>();
  final sent = <String>[];
  bool closed = false;

  @override
  Stream<String> get lines => _lines.stream;

  @override
  void send(String command) {
    sent.add(command);
    if (command == 'uci') _lines.add('id name Fake\nuciok');
    if (command == 'isready') _lines.add('readyok');
    if (command.startsWith('go') && !silent) {
      _lines
        ..add('info depth 1 multipv 1 score cp 90 pv a2a3')
        ..add('info depth 2 multipv 1 score cp 20 lowerbound pv a2a4')
        ..add('info depth 2 multipv 1 score cp 30 nodes 9 pv e2e4 e7e5')
        ..add('info depth 2 multipv 2 score mate -3 pv g2g4')
        ..add('bestmove e2e4 ponder e7e5');
    }
  }

  @override
  Future<void> close() async {
    closed = true;
    unawaited(_lines.close());
  }
}

class _MemoryStore extends ChessAnalysisStore {
  List<AnalyzedGame> saved = [];

  @override
  Future<List<AnalyzedGame>> load() async => saved;

  @override
  Future<void> save(List<AnalyzedGame> games) async => saved = games;
}

ChessAnalysisRepository _repository({
  http.Client? client,
  ChessAnalysisStore? store,
  Future<UciEngine> Function()? engine,
}) => ChessAnalysisRepository(
  client: ChessComClient(
    client: client ?? MockClient((_) async => http.Response(_callback(), 200)),
  ),
  store: store ?? _MemoryStore(),
  launchEngine: engine ?? () => UciEngine.start(_FakeTransport()),
);

void main() {
  group('rules', () {
    for (final (name, fen, depth, count) in const [
      ('the start', Position.startFen, 3, 8902),
      (
        'castling, pins and en passant',
        'r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1',
        3,
        97862,
      ),
      (
        'an en passant that opens the rank',
        '8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1',
        4,
        43238,
      ),
      (
        'promotions',
        'rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8',
        3,
        62379,
      ),
    ]) {
      test('finds every move from $name', () {
        expect(_perft(Position.fromFen(fen), depth), count);
      });
    }

    test('names moves that need more than the piece', () {
      final position = Position.fromFen('4k3/8/8/8/8/8/4K3/R6R w - - 0 1');
      expect(position.san(const ChessMove(0, 3)), 'Rad1');
      expect(position.parseSan('Rhd1'), const ChessMove(7, 3));
      expect(position.parseSan('Rd1'), isNull);
    });

    test('refuses a broken FEN', () {
      expect(() => Position.fromFen('8/8/8 w - -'), throwsFormatException);
      expect(
        () => Position.fromFen('8/8/8/8/8/8/8/8 w - - 0 1'),
        throwsFormatException,
      );
    });
  });

  group('chess.com links', () {
    for (final (text, id, daily) in const [
      ('https://www.chess.com/game/live/188409266312', '188409266312', false),
      ('chess.com/game/daily/1033338800', '1033338800', true),
      ('https://www.chess.com/live/game/123?move=4', '123', false),
      ('https://www.chess.com/analysis/game/live/123/review', '123', false),
      ('https://www.chess.com/nl/game/123', '123', null),
      ('https://www.chess.com/live#g=123', '123', false),
      ('Look: https://www.chess.com/game/live/123 !', '123', false),
      (
        'https://www.chess.com/game/live/23deaeab-ed0d-11f1-9aae-3c219501000f',
        '23deaeab-ed0d-11f1-9aae-3c219501000f',
        false,
      ),
    ]) {
      test('reads $text', () {
        final link = ChessComLink.parse(text);
        expect(link?.id, id);
        expect(link?.daily, daily);
      });
    }

    for (final text in const [
      'https://www.chess.com/member/hikaru',
      'https://notchess.com/game/live/123',
      'https://chess.com.evil.test/game/live/123',
      'https://www.chess.com/game/live/../../x',
      'https://lichess.org/abcdefgh',
      '123',
    ]) {
      test('refuses $text', () => expect(ChessComLink.parse(text), isNull));
    }

    test('remembers whose link it is', () {
      expect(
        ChessComLink.parse(
          'https://www.chess.com/live/game/1?username=Ben',
        )?.username,
        'Ben',
      );
    });
  });

  group('games', () {
    test("chess.com's encoding gives the same game as its PGN", () {
      final game = ChessComClient.parseGame(_callback());
      final pgn = parsePgn(_pgn);
      expect(game.moves, pgn.moves);
      expect(game.moves, hasLength(112));
      expect(game.sans.last, 'Rd1+');
      expect(game.clocks, hasLength(112));
      expect(game.clocks.first, const Duration(minutes: 3));
      expect(pgn.opening, 'Modern Defense');
    });

    test('decodes promotions in every direction', () {
      final alphabet =
          'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789!?'
          '{~}(^)[_]@#\$';
      String at(int index) => alphabet[index];
      final b7 = parseSquare('b7')!;
      expect(
        ChessComClient.decodeMoves(
          [for (var i = 64; i < 76; i++) '${at(b7)}${at(i)}'].join(),
        ).map((move) => move.uci),
        [
          for (final piece in ['q', 'n', 'r', 'b'])
            for (final to in ['a8', 'b8', 'c8']) 'b7$to$piece',
        ],
      );
      final g2 = parseSquare('g2')!;
      expect(
        ChessComClient.decodeMoves('${at(g2)}${at(64)}').single.uci,
        'g2f1q',
      );
    });

    test('a PGN may have comments, variations and clocks', () {
      final game = parsePgn('''
[White "A"]
[Black "B"]

1. e4 {best [%clk 0:03:00]} (1. d4 d5 (1... Nf6) 2. c4) 1... e5 \$1
{[%clk 0:02:59.5]} 2. Qh5?! {[%clk 0:02:50]} Ke7?? {[%clk 0:02:40]}
3. Qxe5# {[%clk 0:02:30]} 1-0

[White "Another game"]
1. d4 *
''');
      expect(game.sans, ['e4', 'e5', 'Qh5', 'Ke7', 'Qxe5#']);
      expect(game.result, '1-0');
      expect(game.clocks[1], const Duration(minutes: 2, milliseconds: 59500));
    });

    test('a PGN with an impossible move is refused', () {
      expect(() => parsePgn('1. e4 e5 2. Ke3'), throwsFormatException);
      expect(() => parsePgn('[White "A"]'), throwsFormatException);
      expect(
        () => parsePgn('[Variant "Atomic"]\n1. e4'),
        throwsA(isA<UnsupportedVariantException>()),
      );
    });

    test('games that are still going on or are variants are refused', () {
      Matcher problem(ChessComProblem problem) => throwsA(
        isA<ChessComException>().having((e) => e.problem, 'problem', problem),
      );
      expect(
        () => ChessComClient.parseGame(_callback(finished: false)),
        problem(ChessComProblem.unfinished),
      );
      expect(
        () => ChessComClient.parseGame(_callback(type: 'crazyhouse')),
        problem(ChessComProblem.variant),
      );
      for (final body in [_callback(moves: 'mCmC'), '{}', '<html>', '[]']) {
        expect(
          () => ChessComClient.parseGame(body),
          problem(ChessComProblem.unreadable),
        );
      }
    });
  });

  group('grades', () {
    final game = parsePgn('1. e4 e5 2. Qh5 Ke7 3. Qxe5#');

    test('follow the winning chance a move gives away', () {
      MoveGrade grade(int before, int after) => reviewMove(
        game,
        0,
        PositionEval(score: Score.cp(before), line: const ['d2d4']),
        PositionEval(score: Score.cp(after)),
      ).grade;
      expect(grade(30, 25), MoveGrade.excellent);
      expect(grade(30, 60), MoveGrade.excellent);
      expect(grade(30, -10), MoveGrade.good);
      expect(grade(30, -50), MoveGrade.inaccuracy);
      expect(grade(30, -130), MoveGrade.mistake);
      expect(grade(30, -400), MoveGrade.blunder);
      expect(grade(2000, 1500), MoveGrade.excellent);
    });

    test("look from Black's side at Black's moves", () {
      final review = reviewMove(
        game,
        3,
        const PositionEval(score: Score.cp(0), line: ['b8c6']),
        const PositionEval(score: Score.mate(1)),
      );
      expect(review.grade, MoveGrade.blunder);
      expect(review.chanceLost, 50);
    });

    test('the only good move is a great one', () {
      final review = reviewMove(
        game,
        0,
        const PositionEval(
          score: Score.cp(50),
          line: ['e2e4'],
          second: Score.cp(-300),
        ),
        const PositionEval(score: Score.cp(50)),
      );
      expect(review.grade, MoveGrade.great);
      expect(review.accuracy, closeTo(100, 0.01));
    });

    test('a finished game needs no engine', () {
      final mate = PositionEval.ofFinished(game.positions.last)!;
      expect(mate.score.whiteChance, 100);
      expect(PositionEval.ofFinished(game.positions.first), isNull);
      final stalemate = Position.fromFen('7k/5Q2/6K1/8/8/8/8/8 b - - 0 1');
      expect(PositionEval.ofFinished(stalemate)!.score.cp, 0);
    });

    test('perfect play is 100% accurate, a blunder is not', () {
      double accuracy(List<int> scores) {
        final evals = [
          for (final cp in scores) PositionEval(score: Score.cp(cp)),
        ];
        return gameAccuracy(game, evals, [
          for (var ply = 0; ply < game.moves.length; ply++)
            reviewMove(game, ply, evals[ply], evals[ply + 1]),
        ], white: false)!;
      }

      expect(accuracy([0, 0, 0, 0, 0, 0]), closeTo(100, 0.1));
      expect(accuracy([0, 0, 0, 0, 900, 900]), lessThan(50));
    });
  });

  group('engine', () {
    test("turns Black's scores round and keeps the deepest line", () async {
      final transport = _FakeTransport();
      final engine = await UciEngine.start(transport);
      final eval = await engine.evaluate(
        startFen: Position.startFen,
        moves: const ['e2e4'],
        whiteToMove: false,
        depth: 12,
      );
      expect(eval.score.cp, -30);
      expect(eval.second!.mate, 3);
      expect(eval.line, ['e2e4', 'e7e5']);
      expect(
        transport.sent,
        contains('position fen ${Position.startFen} moves e2e4'),
      );
      await engine.close();
      expect(transport.closed, isTrue);
    });

    test('closing it ends a search that is under way', () async {
      final engine = await UciEngine.start(_FakeTransport(silent: true));
      final search = expectLater(
        engine.evaluate(
          startFen: Position.startFen,
          moves: const [],
          whiteToMove: true,
          depth: 12,
        ),
        throwsA(isA<EngineStoppedException>()),
      );
      await engine.close();
      await search;
    });

    test('is served whole, and only to the page that knows the path', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final server = await EngineServer.start();
      addTearDown(server.close);
      await HttpOverrides.runZoned(() async {
        final client = HttpClient();
        Future<HttpClientResponse> get(Uri uri) async =>
            (await client.getUrl(uri)).close();
        for (final (name, type) in const [
          ('index.html', 'text/html'),
          ('host.js', 'text/javascript'),
          ('stockfish-19-lite-single.js', 'text/javascript'),
          ('stockfish-19-lite-single.wasm', 'application/wasm'),
        ]) {
          final response = await get(server.url.resolve(name));
          expect(response.statusCode, 200, reason: name);
          expect(response.headers.contentType?.mimeType, type);
          final size = await response.fold(0, (sum, part) => sum + part.length);
          expect(size, File('assets/chess_analysis/engine/$name').lengthSync());
        }
        expect((await get(server.url.resolve('/index.html'))).statusCode, 404);
        expect(
          (await get(server.url.resolve('STOCKFISH-LICENSE.txt'))).statusCode,
          404,
        );
        client.close(force: true);
      }, createHttpClient: (context) => _RealHttp().createHttpClient(context));
    });
  });

  group('repository', () {
    test(
      'analyzes a link once and opens it from the list after that',
      () async {
        final asked = <Uri>[];
        var launches = 0;
        final repository = _repository(
          client: MockClient((request) async {
            asked.add(request.url);
            return http.Response(_callback(), 200);
          }),
          engine: () {
            launches++;
            return UciEngine.start(_FakeTransport());
          },
        );
        const link = 'https://www.chess.com/game/live/12345?username=ben';
        await repository.open(link);
        expect(asked.single.path, '/callback/live/game/12345');
        expect(repository.isComplete, isTrue);
        expect(repository.analyzing, isFalse);
        expect(repository.reviews, hasLength(112));
        expect(repository.flipped, isTrue);
        expect(repository.recent, hasLength(1));

        await repository.leave();
        await repository.open(link);
        expect(launches, 1);
        expect(repository.isComplete, isTrue);
        repository.dispose();
      },
    );

    test('says what is wrong', () async {
      Future<ChessProblem?> problemOf(
        String text, {
        int status = 200,
        String body = '',
      }) async {
        final repository = _repository(
          client: MockClient((_) async => http.Response(body, status)),
        );
        await repository.open(text);
        final problem = repository.problem;
        expect(repository.fetching, isFalse);
        repository.dispose();
        return problem;
      }

      const link = 'chess.com/game/live/1';
      expect(await problemOf('hello'), ChessProblem.notALink);
      expect(await problemOf('1. e4 Ke4'), ChessProblem.badPgn);
      expect(await problemOf(link, status: 404), ChessProblem.notFound);
      expect(await problemOf(link, status: 403), ChessProblem.refused);
      expect(await problemOf(link, body: '<html>'), ChessProblem.unreadable);
      expect(
        await problemOf(link, body: _callback(finished: false)),
        ChessProblem.unfinished,
      );
    });

    test('keeps the game on the board without an engine', () async {
      final repository = _repository(
        engine: () async => throw const EngineMissingException(),
      );
      await repository.open(_pgn);
      expect(repository.problem, ChessProblem.engineMissing);
      expect(repository.game, isNotNull);
      expect(repository.recent, isEmpty);
      repository.dispose();
    });

    test('leaving a game stops the engine', () async {
      final transport = _FakeTransport(silent: true);
      final repository = _repository(engine: () => UciEngine.start(transport));
      final opening = repository.open(_pgn);
      while (!transport.sent.any((line) => line.startsWith('go'))) {
        await Future<void>.delayed(Duration.zero);
      }
      await repository.leave();
      await opening;
      expect(transport.closed, isTrue);
      expect(repository.game, isNull);
      expect(repository.problem, isNull);
      repository.dispose();
    });

    test('the file survives a round trip and a broken entry', () async {
      final folder = await Directory.systemTemp.createTemp('luma_chess');
      addTearDown(() => folder.delete(recursive: true));
      final store = ChessAnalysisStore(directory: () async => folder);
      final repository = _repository(store: store);
      await repository.open(_pgn);
      repository.dispose();
      final file = File('${folder.path}/chess_analysis.json');
      final entries = jsonDecode(await file.readAsString()) as List;
      await file.writeAsString(
        jsonEncode([
          {'game': 1},
          ...entries,
        ]),
      );
      final loaded = await store.load();
      expect(loaded.single.game.sans.last, 'Rd1+');
      expect(loaded.single.evals, hasLength(113));
    });
  });

  for (final size in const [Size(1280, 800), Size(390, 800), Size(900, 500)]) {
    testWidgets('the page fits ${size.width.toInt()} wide', (tester) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repository = _repository();
      addTearDown(repository.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: LumaTheme.dark,
          localizationsDelegates: L.localizationsDelegates,
          supportedLocales: L.supportedLocales,
          home: Scaffold(
            body: ChessAnalysisScope(
              repository: repository,
              child: const ChessAnalysisPage(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), _pgn);
      await tester.testTextInput.receiveAction(TextInputAction.go);
      await tester.pumpAndSettle();
      expect(repository.isComplete, isTrue);
      expect(find.text('Accuracy'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(repository.ply, 2);
      expect(find.textContaining('1… g6'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await tester.pumpAndSettle();
      expect(repository.ply, 112);
      expect(tester.takeException(), isNull);
    });
  }
}

class _RealHttp extends HttpOverrides {}
