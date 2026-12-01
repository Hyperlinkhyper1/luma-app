import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/small_games/arcade_games_logic.dart';

void main() {
  group('MinesGame', () {
    test('first reveal is never a mine and opens an area', () {
      for (var seed = 0; seed < 50; seed++) {
        final game = MinesGame(
          difficulty: MinesDifficulty.hard,
          random: Random(seed),
        );
        game.reveal(5, 5);
        expect(game.state, MinesState.playing);
        expect(game.cells[5][5].mine, isFalse);
        expect(game.cells[5][5].adjacent, 0);
        final mines = [
          for (final row in game.cells) ...row,
        ].where((c) => c.mine).length;
        expect(mines, MinesDifficulty.hard.mines);
      }
    });

    test('revealing every safe square wins and flags the mines', () {
      final game = MinesGame(random: Random(1))..layMinesAt([(0, 0), (8, 8)]);
      game.reveal(4, 4);
      expect(game.state, MinesState.won);
      expect(game.cells[0][0].flagged, isTrue);
      expect(game.cells[8][8].flagged, isTrue);
      expect(game.flagsPlaced, 2);
    });

    test('a partly cleared board is still in play', () {
      final game = MinesGame(random: Random(1))
        ..layMinesAt([(0, 2), (1, 2), (2, 2), (2, 1), (2, 0)]);
      game.reveal(0, 0);
      expect(game.state, MinesState.playing);
      expect(game.cells[0][0].revealed, isTrue);
      expect(game.cells[5][5].revealed, isFalse);
    });

    test('hitting a mine loses and flags block reveals', () {
      final game = MinesGame(random: Random(1))..layMinesAt([(0, 0)]);
      game.toggleFlag(0, 0);
      game.reveal(0, 0);
      expect(game.state, MinesState.playing);
      game.toggleFlag(0, 0);
      game.reveal(0, 0);
      expect(game.state, MinesState.lost);
      expect(game.explodedRow, 0);
    });

    test('a satisfied number opens its neighbours', () {
      final game = MinesGame(random: Random(1))..layMinesAt([(0, 0)]);
      game.reveal(1, 1);
      expect(game.cells[0][1].revealed, isFalse);
      game.toggleFlag(0, 0);
      game.reveal(1, 1);
      expect(game.cells[0][1].revealed, isTrue);
      expect(game.cells[1][0].revealed, isTrue);
    });
  });

  group('SnakeGame', () {
    test('eats food, grows, and dies on the wall', () {
      final game = SnakeGame(size: 8, random: Random(2));
      game.placeFoodAt(Point(game.head.x + 1, game.head.y));
      game.start();
      game.tick();
      expect(game.score, 1);
      expect(game.body.length, 4);
      for (var i = 0; i < 10 && game.state != SnakeState.over; i++) {
        game.placeFoodAt(const Point(0, 0));
        game.tick();
      }
      expect(game.state, SnakeState.over);
    });

    test('ignores reversing straight into itself', () {
      final game = SnakeGame(size: 10, random: Random(3))..start();
      game.placeFoodAt(const Point(0, 0));
      game.steer(SnakeDirection.left);
      game.tick();
      expect(game.state, SnakeState.running);
      expect(game.direction, SnakeDirection.right);
    });

    test('running into its own body ends the game', () {
      final game = SnakeGame(size: 12, random: Random(4))..start();
      game.placeFoodAt(Point(game.head.x + 1, game.head.y));
      game.tick();
      game.placeFoodAt(Point(game.head.x + 1, game.head.y));
      game.tick();
      game.placeFoodAt(const Point(0, 0));
      game
        ..steer(SnakeDirection.down)
        ..steer(SnakeDirection.left)
        ..steer(SnakeDirection.up);
      game.tick();
      game.tick();
      game.tick();
      expect(game.state, SnakeState.over);
    });
  });

  group('MemoryGame', () {
    test('matching pairs stay up and mismatches hide', () {
      final game = MemoryGame(pairs: 4, random: Random(5));
      final first = game.cards.indexWhere((c) => c.symbol == 0);
      final second = game.cards.lastIndexWhere((c) => c.symbol == 0);
      final other = game.cards.indexWhere((c) => c.symbol == 1);
      game.flip(first);
      game.flip(other);
      expect(game.waitingToHide, isTrue);
      expect(game.moves, 1);
      game.hideMismatch();
      expect(game.cards[first].faceUp, isFalse);
      game.flip(first);
      expect(game.flip(first), isFalse);
      game.flip(second);
      expect(game.matchedPairs, 1);
      expect(game.moves, 2);
    });

    test('finding every pair wins', () {
      final game = MemoryGame(pairs: 3, random: Random(6));
      for (var symbol = 0; symbol < 3; symbol++) {
        game.flip(game.cards.indexWhere((c) => c.symbol == symbol));
        game.flip(game.cards.lastIndexWhere((c) => c.symbol == symbol));
      }
      expect(game.won, isTrue);
      expect(game.moves, 3);
    });
  });

  group('FourInARowGame', () {
    test('computer takes a winning move', () {
      final game = FourInARowGame(random: Random(7));
      for (final c in [0, 1, 2]) {
        game.board[5][c] = FourInARowGame.computer;
      }
      expect(game.chooseComputerColumn(), 3);
    });

    test('computer blocks the player', () {
      final game = FourInARowGame(random: Random(8));
      for (var r = 5; r >= 3; r--) {
        game.board[r][6] = FourInARowGame.player;
      }
      expect(game.chooseComputerColumn(), 6);
    });

    test('player can win with a diagonal', () {
      final game = FourInARowGame(random: Random(9));
      game.board[5][0] = FourInARowGame.player;
      game.board[5][1] = FourInARowGame.computer;
      game.board[4][1] = FourInARowGame.player;
      game.board[5][2] = FourInARowGame.computer;
      game.board[4][2] = FourInARowGame.computer;
      game.board[3][2] = FourInARowGame.player;
      game.board[5][3] = FourInARowGame.computer;
      game.board[4][3] = FourInARowGame.computer;
      game.board[3][3] = FourInARowGame.computer;
      game.playerMove(3);
      expect(game.state, FourState.playerWon);
      expect(game.winningCells, hasLength(4));
    });

    test('every game finishes within the board', () {
      for (var seed = 0; seed < 20; seed++) {
        final random = Random(seed);
        final game = FourInARowGame(random: Random(seed + 100));
        var turns = 0;
        while (!game.finished && turns < 50) {
          final open = [
            for (var c = 0; c < FourInARowGame.columns; c++)
              if (game.canDrop(c)) c,
          ];
          game.playerMove(open[random.nextInt(open.length)]);
          turns++;
        }
        expect(game.finished, isTrue);
      }
    });
  });
}
