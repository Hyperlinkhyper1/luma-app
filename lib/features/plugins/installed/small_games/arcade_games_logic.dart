import 'dart:math';

enum MinesDifficulty {
  easy(9, 9, 10),
  medium(12, 12, 24),
  hard(16, 16, 48);

  const MinesDifficulty(this.rows, this.columns, this.mines);

  final int rows;
  final int columns;
  final int mines;
}

enum MinesState { ready, playing, won, lost }

class MinesCell {
  bool mine = false;
  bool revealed = false;
  bool flagged = false;
  int adjacent = 0;
}

class MinesGame {
  MinesGame({this.difficulty = MinesDifficulty.easy, Random? random})
    : _random = random ?? Random() {
    newGame();
  }

  final Random _random;
  MinesDifficulty difficulty;
  late List<List<MinesCell>> cells;
  MinesState state = MinesState.ready;
  int? explodedRow;
  int? explodedColumn;

  int get rows => difficulty.rows;
  int get columns => difficulty.columns;
  bool get finished => state == MinesState.won || state == MinesState.lost;

  int get flagsPlaced =>
      [for (final row in cells) ...row].where((cell) => cell.flagged).length;

  int get minesLeft => difficulty.mines - flagsPlaced;

  void newGame([MinesDifficulty? next]) {
    if (next != null) difficulty = next;
    cells = [
      for (var r = 0; r < rows; r++)
        [for (var c = 0; c < columns; c++) MinesCell()],
    ];
    state = MinesState.ready;
    explodedRow = null;
    explodedColumn = null;
  }

  Iterable<(int, int)> _neighbours(int row, int column) sync* {
    for (var dr = -1; dr <= 1; dr++) {
      for (var dc = -1; dc <= 1; dc++) {
        if (dr == 0 && dc == 0) continue;
        final r = row + dr;
        final c = column + dc;
        if (r >= 0 && r < rows && c >= 0 && c < columns) yield (r, c);
      }
    }
  }

  void _layMines(int safeRow, int safeColumn) {
    final safe = {(safeRow, safeColumn), ..._neighbours(safeRow, safeColumn)};
    final spots = [
      for (var r = 0; r < rows; r++)
        for (var c = 0; c < columns; c++)
          if (!safe.contains((r, c))) (r, c),
    ]..shuffle(_random);
    for (final (r, c) in spots.take(difficulty.mines)) {
      cells[r][c].mine = true;
    }
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < columns; c++) {
        cells[r][c].adjacent = _neighbours(
          r,
          c,
        ).where((p) => cells[p.$1][p.$2].mine).length;
      }
    }
  }

  void layMinesAt(Iterable<(int, int)> positions) {
    for (final (r, c) in positions) {
      cells[r][c].mine = true;
    }
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < columns; c++) {
        cells[r][c].adjacent = _neighbours(
          r,
          c,
        ).where((p) => cells[p.$1][p.$2].mine).length;
      }
    }
    state = MinesState.playing;
  }

  void toggleFlag(int row, int column) {
    if (finished) return;
    final cell = cells[row][column];
    if (cell.revealed) return;
    cell.flagged = !cell.flagged;
  }

  void reveal(int row, int column) {
    if (finished) return;
    final cell = cells[row][column];
    if (cell.flagged) return;
    if (state == MinesState.ready) {
      _layMines(row, column);
      state = MinesState.playing;
    }
    if (cell.revealed) {
      _chord(row, column);
      return;
    }
    _open(row, column);
    _checkWin();
  }

  void _chord(int row, int column) {
    final cell = cells[row][column];
    if (cell.adjacent == 0) return;
    final around = _neighbours(row, column).toList();
    final flags = around.where((p) => cells[p.$1][p.$2].flagged).length;
    if (flags != cell.adjacent) return;
    for (final (r, c) in around) {
      if (!cells[r][c].flagged && !cells[r][c].revealed) _open(r, c);
      if (state == MinesState.lost) return;
    }
    _checkWin();
  }

  void _open(int row, int column) {
    final pending = [(row, column)];
    while (pending.isNotEmpty) {
      final (r, c) = pending.removeLast();
      final cell = cells[r][c];
      if (cell.revealed || cell.flagged) continue;
      cell.revealed = true;
      if (cell.mine) {
        state = MinesState.lost;
        explodedRow = r;
        explodedColumn = c;
        for (final row in cells) {
          for (final each in row) {
            if (each.mine) each.revealed = true;
          }
        }
        return;
      }
      if (cell.adjacent == 0) pending.addAll(_neighbours(r, c));
    }
  }

  void _checkWin() {
    if (state != MinesState.playing) return;
    final cleared = cells.every(
      (row) => row.every((cell) => cell.mine || cell.revealed),
    );
    if (!cleared) return;
    state = MinesState.won;
    for (final row in cells) {
      for (final cell in row) {
        if (cell.mine) cell.flagged = true;
      }
    }
  }
}

enum SnakeDirection {
  up(0, -1),
  down(0, 1),
  left(-1, 0),
  right(1, 0);

  const SnakeDirection(this.dx, this.dy);

  final int dx;
  final int dy;

  bool isOpposite(SnakeDirection other) =>
      dx + other.dx == 0 && dy + other.dy == 0;
}

enum SnakeState { ready, running, paused, over }

class SnakeGame {
  SnakeGame({this.size = 16, Random? random}) : _random = random ?? Random() {
    newGame();
  }

  final int size;
  final Random _random;
  final body = <Point<int>>[];
  final _queued = <SnakeDirection>[];
  SnakeDirection direction = SnakeDirection.right;
  Point<int>? food;
  SnakeState state = SnakeState.ready;
  int score = 0;

  Point<int> get head => body.first;

  Duration get tickInterval => Duration(milliseconds: max(70, 160 - score * 3));

  void newGame() {
    final middle = size ~/ 2;
    body
      ..clear()
      ..addAll([
        Point(middle, middle),
        Point(middle - 1, middle),
        Point(middle - 2, middle),
      ]);
    _queued.clear();
    direction = SnakeDirection.right;
    score = 0;
    state = SnakeState.ready;
    _placeFood();
  }

  void start() {
    if (state == SnakeState.over) newGame();
    state = SnakeState.running;
  }

  void togglePause() {
    if (state == SnakeState.running) {
      state = SnakeState.paused;
    } else if (state == SnakeState.paused || state == SnakeState.ready) {
      state = SnakeState.running;
    }
  }

  void steer(SnakeDirection next) {
    if (state == SnakeState.over) return;
    final last = _queued.isEmpty ? direction : _queued.last;
    if (next == last || next.isOpposite(last)) return;
    if (_queued.length < 3) _queued.add(next);
    if (state == SnakeState.ready) state = SnakeState.running;
  }

  void tick() {
    if (state != SnakeState.running) return;
    if (_queued.isNotEmpty) direction = _queued.removeAt(0);
    final next = Point(head.x + direction.dx, head.y + direction.dy);
    final eating = next == food;
    final hitsWall =
        next.x < 0 || next.y < 0 || next.x >= size || next.y >= size;
    final occupied = eating ? body : body.sublist(0, body.length - 1);
    if (hitsWall || occupied.contains(next)) {
      state = SnakeState.over;
      return;
    }
    body.insert(0, next);
    if (eating) {
      score++;
      _placeFood();
    } else {
      body.removeLast();
    }
  }

  void placeFoodAt(Point<int> point) => food = point;

  void _placeFood() {
    final taken = body.toSet();
    final free = [
      for (var y = 0; y < size; y++)
        for (var x = 0; x < size; x++)
          if (!taken.contains(Point(x, y))) Point(x, y),
    ];
    if (free.isEmpty) {
      food = null;
      state = SnakeState.over;
      return;
    }
    food = free[_random.nextInt(free.length)];
  }
}

class MemoryCard {
  MemoryCard(this.symbol);

  final int symbol;
  bool faceUp = false;
  bool matched = false;
}

class MemoryGame {
  MemoryGame({this.pairs = 8, Random? random}) : _random = random ?? Random() {
    newGame();
  }

  final int pairs;
  final Random _random;
  late List<MemoryCard> cards;
  final _open = <int>[];
  int moves = 0;

  int get matchedPairs => cards.where((c) => c.matched).length ~/ 2;
  bool get won => matchedPairs == pairs;
  bool get waitingToHide =>
      _open.length == 2 && cards[_open[0]].symbol != cards[_open[1]].symbol;

  void newGame() {
    cards = [
      for (var i = 0; i < pairs; i++) ...[MemoryCard(i), MemoryCard(i)],
    ]..shuffle(_random);
    _open.clear();
    moves = 0;
  }

  bool flip(int index) {
    if (waitingToHide) hideMismatch();
    final card = cards[index];
    if (card.faceUp || card.matched) return false;
    card.faceUp = true;
    _open.add(index);
    if (_open.length == 2) {
      moves++;
      final a = cards[_open[0]];
      final b = cards[_open[1]];
      if (a.symbol == b.symbol) {
        a.matched = true;
        b.matched = true;
        _open.clear();
      }
    }
    return true;
  }

  void hideMismatch() {
    if (!waitingToHide) return;
    for (final index in _open) {
      cards[index].faceUp = false;
    }
    _open.clear();
  }
}

enum FourState { playing, playerWon, computerWon, draw }

class FourInARowGame {
  FourInARowGame({Random? random}) : _random = random ?? Random() {
    newGame();
  }

  static const rows = 6;
  static const columns = 7;
  static const player = 1;
  static const computer = 2;

  final Random _random;
  late List<List<int>> board;
  FourState state = FourState.playing;
  List<(int, int)> winningCells = const [];
  (int, int)? lastMove;

  bool get finished => state != FourState.playing;

  void newGame() {
    board = [for (var r = 0; r < rows; r++) List.filled(columns, 0)];
    state = FourState.playing;
    winningCells = const [];
    lastMove = null;
  }

  bool canDrop(int column) => !finished && board[0][column] == 0;

  int? _landingRow(List<List<int>> grid, int column) {
    for (var r = rows - 1; r >= 0; r--) {
      if (grid[r][column] == 0) return r;
    }
    return null;
  }

  bool playerMove(int column) {
    if (!canDrop(column)) return false;
    _place(column, player);
    if (!finished) _place(chooseComputerColumn(), computer);
    return true;
  }

  /// Drops a single disc for [who] ([player] or [computer]) without moving
  /// the opponent — the two-player LAN Games plugin drives both sides this
  /// way, validating each peer move before it lands. Returns false, changing
  /// nothing, when the column is out of range, full, or the game is over.
  bool placeDisc(int column, int who) {
    if (who != player && who != computer) return false;
    if (column < 0 || column >= columns) return false;
    if (!canDrop(column)) return false;
    _place(column, who);
    return true;
  }

  void _place(int column, int who) {
    final row = _landingRow(board, column)!;
    board[row][column] = who;
    lastMove = (row, column);
    final line = _winningLine(board, row, column);
    if (line != null) {
      winningCells = line;
      state = who == player ? FourState.playerWon : FourState.computerWon;
    } else if (board[0].every((cell) => cell != 0)) {
      state = FourState.draw;
    }
  }

  static List<(int, int)>? _winningLine(
    List<List<int>> grid,
    int row,
    int column,
  ) {
    final who = grid[row][column];
    if (who == 0) return null;
    for (final (dr, dc) in const [(0, 1), (1, 0), (1, 1), (1, -1)]) {
      final line = [(row, column)];
      for (final sign in const [1, -1]) {
        var r = row + dr * sign;
        var c = column + dc * sign;
        while (r >= 0 &&
            r < rows &&
            c >= 0 &&
            c < columns &&
            grid[r][c] == who) {
          line.add((r, c));
          r += dr * sign;
          c += dc * sign;
        }
      }
      if (line.length >= 4) return line;
    }
    return null;
  }

  bool _winsWith(List<List<int>> grid, int column, int who) {
    final row = _landingRow(grid, column);
    if (row == null) return false;
    grid[row][column] = who;
    final wins = _winningLine(grid, row, column) != null;
    grid[row][column] = 0;
    return wins;
  }

  int chooseComputerColumn() {
    final open = [
      for (var c = 0; c < columns; c++)
        if (board[0][c] == 0) c,
    ];
    for (final c in open) {
      if (_winsWith(board, c, computer)) return c;
    }
    for (final c in open) {
      if (_winsWith(board, c, player)) return c;
    }
    final safe = open.where((c) {
      final row = _landingRow(board, c)!;
      if (row == 0) return true;
      board[row][c] = computer;
      final givesWin = _winsWith(board, c, player);
      board[row][c] = 0;
      return !givesWin;
    }).toList();
    final candidates = safe.isEmpty ? open : safe;
    var best = <int>[];
    var bestScore = -1 << 30;
    for (final c in candidates) {
      final score = _scoreColumn(c) * 10 + _random.nextInt(10);
      if (score > bestScore) {
        bestScore = score;
        best = [c];
      } else if (score == bestScore) {
        best.add(c);
      }
    }
    return best[_random.nextInt(best.length)];
  }

  int _scoreColumn(int column) {
    final row = _landingRow(board, column)!;
    var score = 3 - (column - columns ~/ 2).abs();
    for (final (dr, dc) in const [(0, 1), (1, 0), (1, 1), (1, -1)]) {
      for (final who in const [computer, player]) {
        var run = 0;
        for (final sign in const [1, -1]) {
          var r = row + dr * sign;
          var c = column + dc * sign;
          while (r >= 0 &&
              r < rows &&
              c >= 0 &&
              c < columns &&
              board[r][c] == who) {
            run++;
            r += dr * sign;
            c += dc * sign;
          }
        }
        score += who == computer ? run * 2 : run;
      }
    }
    return score;
  }
}
