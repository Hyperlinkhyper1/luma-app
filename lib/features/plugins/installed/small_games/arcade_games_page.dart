import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/widgets.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../theme/luma_theme.dart';
import 'arcade_games_logic.dart';

class _ArcadeFrame extends StatelessWidget {
  const _ArcadeFrame({
    required this.title,
    required this.onBack,
    required this.onNewGame,
    required this.status,
    required this.child,
    required this.hint,
    this.toolbar,
    this.banner,
  });

  final String title;
  final VoidCallback onBack;
  final VoidCallback onNewGame;
  final String status;
  final Widget child;
  final String hint;
  final Widget? toolbar;
  final String? banner;

  @override
  Widget build(BuildContext context) {
    final palette = context.luma;
    final t = L.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: t.smallGamesAllGames,
                    onPressed: onBack,
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ),
                  if (context.isPhoneWidth)
                    IconButton(
                      tooltip: t.smallGamesNewGame,
                      onPressed: onNewGame,
                      icon: const Icon(Icons.restart_alt_rounded),
                    )
                  else
                    TextButton.icon(
                      onPressed: onNewGame,
                      icon: const Icon(Icons.restart_alt_rounded),
                      label: Text(t.smallGamesNewGame),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              LumaCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      runSpacing: 10,
                      children: [
                        Text(
                          status,
                          key: const ValueKey('arcade_status'),
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                        ?toolbar,
                      ],
                    ),
                    const SizedBox(height: 16),
                    child,
                    if (banner != null) ...[
                      const SizedBox(height: 16),
                      Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: palette.accentSubtle,
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Text(
                            banner!,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: palette.accent,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                hint,
                textAlign: TextAlign.center,
                style: TextStyle(color: palette.textSecondary, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class MinesPage extends StatefulWidget {
  const MinesPage({super.key, required this.onBack, this.random});

  final VoidCallback onBack;
  final Random? random;

  @override
  State<MinesPage> createState() => _MinesPageState();
}

class _MinesPageState extends State<MinesPage> {
  late final _game = MinesGame(random: widget.random);
  bool _flagMode = false;

  static const _numberColors = [
    Color(0xFF2F6FDB),
    Color(0xFF2E8B57),
    Color(0xFFD14343),
    Color(0xFF5B3FB8),
    Color(0xFF9A4B16),
    Color(0xFF138A8A),
    Color(0xFF333333),
    Color(0xFF777777),
  ];

  void _tap(int r, int c) =>
      setState(() => _flagMode ? _game.toggleFlag(r, c) : _game.reveal(r, c));

  void _flag(int r, int c) => setState(() => _game.toggleFlag(r, c));

  @override
  Widget build(BuildContext context) {
    final palette = context.luma;
    final t = L.of(context);
    return _ArcadeFrame(
      title: t.smallGamesMinesName,
      onBack: widget.onBack,
      onNewGame: () => setState(_game.newGame),
      status: t.smallGamesMinesLeft(_game.minesLeft),
      hint: t.smallGamesMinesHint,
      banner: switch (_game.state) {
        MinesState.won => t.smallGamesMinesWon,
        MinesState.lost => t.smallGamesMinesLost,
        _ => null,
      },
      toolbar: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SegmentedButton<MinesDifficulty>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: MinesDifficulty.easy,
                label: Text(t.smallGamesEasy),
              ),
              ButtonSegment(
                value: MinesDifficulty.medium,
                label: Text(t.smallGamesMedium),
              ),
              ButtonSegment(
                value: MinesDifficulty.hard,
                label: Text(t.smallGamesHard),
              ),
            ],
            selected: {_game.difficulty},
            onSelectionChanged: (value) =>
                setState(() => _game.newGame(value.first)),
          ),
          FilterChip(
            key: const ValueKey('mines_flag_mode'),
            avatar: const Icon(Icons.flag_rounded, size: 18),
            label: Text(t.smallGamesFlagMode),
            selected: _flagMode,
            onSelected: (value) => setState(() => _flagMode = value),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = min(
            36.0,
            (constraints.maxWidth - (_game.columns - 1) * 2) / _game.columns,
          );
          return Center(
            child: Column(
              children: [
                for (var r = 0; r < _game.rows; r++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var c = 0; c < _game.columns; c++)
                          Padding(
                            padding: EdgeInsets.only(left: c == 0 ? 0 : 2),
                            child: _cell(palette, r, c, size),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _cell(LumaPalette palette, int r, int c, double size) {
    final cell = _game.cells[r][c];
    final exploded = _game.explodedRow == r && _game.explodedColumn == c;
    Widget? content;
    if (cell.flagged && !(cell.revealed && cell.mine && !_game.finished)) {
      content = Icon(
        Icons.flag_rounded,
        size: size * .58,
        color: palette.danger,
      );
    } else if (cell.revealed && cell.mine) {
      content = Icon(
        Icons.brightness_7_rounded,
        size: size * .6,
        color: exploded ? Colors.white : palette.textPrimary,
      );
    } else if (cell.revealed && cell.adjacent > 0) {
      content = Text(
        '${cell.adjacent}',
        style: TextStyle(
          fontWeight: FontWeight.w900,
          fontSize: size * .5,
          color: _numberColors[cell.adjacent - 1],
        ),
      );
    }
    return GestureDetector(
      key: ValueKey('mines_${r}_$c'),
      onTap: () => _tap(r, c),
      onLongPress: () => _flag(r, c),
      onSecondaryTap: () => _flag(r, c),
      child: SizedBox(
        width: size,
        height: size,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: exploded
                ? palette.danger
                : cell.revealed
                ? palette.surface
                : palette.accentSubtle,
            borderRadius: BorderRadius.circular(size * .18),
            border: Border.all(
              color: cell.revealed
                  ? palette.border
                  : palette.accent.withValues(alpha: .35),
            ),
          ),
          child: content,
        ),
      ),
    );
  }
}

class SnakePage extends StatefulWidget {
  const SnakePage({super.key, required this.onBack, this.random});

  final VoidCallback onBack;
  final Random? random;

  @override
  State<SnakePage> createState() => _SnakePageState();
}

class _SnakePageState extends State<SnakePage> {
  late final _game = SnakeGame(random: widget.random);
  final _focus = FocusNode();
  Timer? _timer;
  int _best = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _focus.dispose();
    super.dispose();
  }

  void _schedule() {
    _timer?.cancel();
    if (_game.state != SnakeState.running) return;
    _timer = Timer(_game.tickInterval, () {
      if (!mounted) return;
      setState(() {
        _game.tick();
        _best = max(_best, _game.score);
      });
      _schedule();
    });
  }

  void _update(VoidCallback change) {
    final wasRunning = _game.state == SnakeState.running;
    setState(change);
    if (_game.state == SnakeState.running && !wasRunning) _schedule();
    if (_game.state != SnakeState.running) _timer?.cancel();
    _focus.requestFocus();
  }

  void _steer(SnakeDirection direction) {
    if (_game.state == SnakeState.paused) return;
    _update(() {
      if (_game.state == SnakeState.over) _game.newGame();
      _game.steer(direction);
    });
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final direction = switch (key) {
      LogicalKeyboardKey.arrowUp ||
      LogicalKeyboardKey.keyW => SnakeDirection.up,
      LogicalKeyboardKey.arrowDown ||
      LogicalKeyboardKey.keyS => SnakeDirection.down,
      LogicalKeyboardKey.arrowLeft ||
      LogicalKeyboardKey.keyA => SnakeDirection.left,
      LogicalKeyboardKey.arrowRight ||
      LogicalKeyboardKey.keyD => SnakeDirection.right,
      _ => null,
    };
    if (direction != null) {
      _steer(direction);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.space || key == LogicalKeyboardKey.keyP) {
      _toggle();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _toggle() => _update(() {
    if (_game.state == SnakeState.over) {
      _game.start();
    } else {
      _game.togglePause();
    }
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.luma;
    final t = L.of(context);
    final playLabel = switch (_game.state) {
      SnakeState.running => t.smallGamesPause,
      SnakeState.paused => t.smallGamesResume,
      _ => t.smallGamesStart,
    };
    return Focus(
      focusNode: _focus,
      onKeyEvent: _onKey,
      child: _ArcadeFrame(
        title: t.smallGamesSnakeName,
        onBack: widget.onBack,
        onNewGame: () => _update(_game.newGame),
        status: t.smallGamesScore(_game.score, _best),
        hint: t.smallGamesSnakeHint,
        banner: _game.state == SnakeState.over
            ? t.smallGamesSnakeOver(_game.score)
            : null,
        toolbar: FilledButton.tonalIcon(
          key: const ValueKey('snake_play'),
          onPressed: _toggle,
          icon: Icon(
            _game.state == SnakeState.running
                ? Icons.pause_rounded
                : Icons.play_arrow_rounded,
          ),
          label: Text(playLabel),
        ),
        child: Column(
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final side = min(constraints.maxWidth, 440.0);
                return GestureDetector(
                  onTap: _focus.requestFocus,
                  child: SizedBox(
                    width: side,
                    height: side,
                    child: CustomPaint(
                      painter: _SnakePainter(
                        game: _game,
                        length: _game.body.length,
                        head: _game.head,
                        food: _game.food,
                        board: palette.surfaceHover,
                        grid: palette.border,
                        snake: palette.accent,
                        snakeHead: palette.accentHover,
                        apple: palette.danger,
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 14),
            _pad(t),
          ],
        ),
      ),
    );
  }

  Widget _pad(L t) {
    Widget button(SnakeDirection d, IconData icon, String tooltip) =>
        IconButton.filledTonal(
          key: ValueKey('snake_${d.name}'),
          tooltip: tooltip,
          iconSize: 28,
          onPressed: () => _steer(d),
          icon: Icon(icon),
        );
    return Column(
      children: [
        button(
          SnakeDirection.up,
          Icons.keyboard_arrow_up_rounded,
          t.smallGamesUp,
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            button(
              SnakeDirection.left,
              Icons.keyboard_arrow_left_rounded,
              t.smallGamesLeft,
            ),
            const SizedBox(width: 52),
            button(
              SnakeDirection.right,
              Icons.keyboard_arrow_right_rounded,
              t.smallGamesRight,
            ),
          ],
        ),
        button(
          SnakeDirection.down,
          Icons.keyboard_arrow_down_rounded,
          t.smallGamesDown,
        ),
      ],
    );
  }
}

class _SnakePainter extends CustomPainter {
  _SnakePainter({
    required this.game,
    required this.length,
    required this.head,
    required this.food,
    required this.board,
    required this.grid,
    required this.snake,
    required this.snakeHead,
    required this.apple,
  });

  final SnakeGame game;
  final int length;
  final Point<int> head;
  final Point<int>? food;
  final Color board;
  final Color grid;
  final Color snake;
  final Color snakeHead;
  final Color apple;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / game.size;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(14)),
      Paint()..color = board,
    );
    final line = Paint()
      ..color = grid.withValues(alpha: .35)
      ..strokeWidth = .6;
    for (var i = 1; i < game.size; i++) {
      canvas.drawLine(Offset(i * cell, 0), Offset(i * cell, size.height), line);
      canvas.drawLine(Offset(0, i * cell), Offset(size.width, i * cell), line);
    }
    if (food != null) {
      canvas.drawCircle(
        Offset((food!.x + .5) * cell, (food!.y + .5) * cell),
        cell * .36,
        Paint()..color = apple,
      );
    }
    for (var i = game.body.length - 1; i >= 0; i--) {
      final part = game.body[i];
      final rect = Rect.fromLTWH(
        part.x * cell + 1.5,
        part.y * cell + 1.5,
        cell - 3,
        cell - 3,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(cell * .3)),
        Paint()..color = i == 0 ? snakeHead : snake,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SnakePainter oldDelegate) =>
      oldDelegate.length != length ||
      oldDelegate.head != head ||
      oldDelegate.food != food ||
      oldDelegate.board != board ||
      oldDelegate.snake != snake;
}

class MemoryMatchPage extends StatefulWidget {
  const MemoryMatchPage({super.key, required this.onBack, this.random});

  final VoidCallback onBack;
  final Random? random;

  @override
  State<MemoryMatchPage> createState() => _MemoryMatchPageState();
}

class _MemoryMatchPageState extends State<MemoryMatchPage> {
  late final _game = MemoryGame(random: widget.random);
  Timer? _hideTimer;

  static const _symbols = [
    Icons.star_rounded,
    Icons.favorite_rounded,
    Icons.local_florist_rounded,
    Icons.pets_rounded,
    Icons.rocket_launch_rounded,
    Icons.music_note_rounded,
    Icons.wb_sunny_rounded,
    Icons.anchor_rounded,
  ];

  static const _symbolColors = [
    Color(0xFFE0A100),
    Color(0xFFD64560),
    Color(0xFF3E9B5B),
    Color(0xFF9A6A3A),
    Color(0xFF5468D4),
    Color(0xFF9B4FC4),
    Color(0xFFE5772E),
    Color(0xFF1F8A9E),
  ];

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }

  void _flip(int index) {
    _hideTimer?.cancel();
    setState(() => _game.flip(index));
    if (_game.waitingToHide) {
      _hideTimer = Timer(const Duration(milliseconds: 800), () {
        if (mounted) setState(_game.hideMismatch);
      });
    }
  }

  void _newGame() {
    _hideTimer?.cancel();
    setState(_game.newGame);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.luma;
    final t = L.of(context);
    return _ArcadeFrame(
      title: t.smallGamesMemoryName,
      onBack: widget.onBack,
      onNewGame: _newGame,
      status: t.smallGamesMemoryProgress(
        _game.matchedPairs,
        _game.pairs,
        _game.moves,
      ),
      hint: t.smallGamesMemoryHint,
      banner: _game.won ? t.smallGamesMemoryWon(_game.moves) : null,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final side = min(constraints.maxWidth, 440.0);
          final tile = (side - 3 * 10) / 4;
          return Center(
            child: SizedBox(
              width: side,
              child: Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (var i = 0; i < _game.cards.length; i++)
                    _tile(palette, i, tile),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _tile(LumaPalette palette, int index, double size) {
    final card = _game.cards[index];
    final shown = card.faceUp || card.matched;
    return GestureDetector(
      key: ValueKey('memory_$index'),
      onTap: () => _flip(index),
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: shown ? 1 : 0),
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeInOut,
        builder: (context, value, _) {
          final front = value >= .5;
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, .001)
              ..rotateY(pi * value),
            child: Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()..rotateY(front ? pi : 0),
              child: Container(
                width: size,
                height: size,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: front
                      ? (card.matched ? palette.accentSubtle : palette.surface)
                      : palette.accent,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: front ? palette.border : palette.accentHover,
                  ),
                ),
                child: front
                    ? Icon(
                        _symbols[card.symbol % _symbols.length],
                        size: size * .5,
                        color:
                            _symbolColors[card.symbol % _symbolColors.length],
                      )
                    : Icon(
                        Icons.question_mark_rounded,
                        size: size * .34,
                        color: palette.onAccent.withValues(alpha: .7),
                      ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class FourInARowPage extends StatefulWidget {
  const FourInARowPage({super.key, required this.onBack, this.random});

  final VoidCallback onBack;
  final Random? random;

  @override
  State<FourInARowPage> createState() => _FourInARowPageState();
}

class _FourInARowPageState extends State<FourInARowPage> {
  late final _game = FourInARowGame(random: widget.random);

  @override
  Widget build(BuildContext context) {
    final palette = context.luma;
    final t = L.of(context);
    final you = palette.accent;
    final computer = palette.warning;
    return _ArcadeFrame(
      title: t.smallGamesFourName,
      onBack: widget.onBack,
      onNewGame: () => setState(_game.newGame),
      status: switch (_game.state) {
        FourState.playing => t.smallGamesYourTurn,
        FourState.playerWon => t.smallGamesYouWin,
        FourState.computerWon => t.smallGamesComputerWins,
        FourState.draw => t.smallGamesDraw,
      },
      banner: switch (_game.state) {
        FourState.playing => null,
        FourState.playerWon => t.smallGamesYouWin,
        FourState.computerWon => t.smallGamesComputerWins,
        FourState.draw => t.smallGamesDraw,
      },
      hint: t.smallGamesFourHint,
      toolbar: Wrap(
        spacing: 14,
        children: [
          _legend(you, t.smallGamesYou),
          _legend(computer, t.smallGamesComputer),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = min(constraints.maxWidth, 470.0);
          final cell = width / FourInARowGame.columns;
          return Center(
            child: Container(
              width: width,
              padding: const EdgeInsets.symmetric(vertical: 4),
              decoration: BoxDecoration(
                color: palette.accentSubtle,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  for (var c = 0; c < FourInARowGame.columns; c++)
                    GestureDetector(
                      key: ValueKey('four_column_$c'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _game.playerMove(c)),
                      child: SizedBox(
                        width: cell,
                        child: Column(
                          children: [
                            for (var r = 0; r < FourInARowGame.rows; r++)
                              _disc(palette, r, c, cell, you, computer),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _legend(Color color, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 14,
        height: 14,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 6),
      Text(label),
    ],
  );

  Widget _disc(
    LumaPalette palette,
    int r,
    int c,
    double cell,
    Color you,
    Color computer,
  ) {
    final value = _game.board[r][c];
    final winning = _game.winningCells.contains((r, c));
    final last = _game.lastMove == (r, c);
    return Container(
      width: cell,
      height: cell,
      padding: EdgeInsets.all(cell * .1),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: switch (value) {
            FourInARowGame.player => you,
            FourInARowGame.computer => computer,
            _ => palette.surface,
          },
          border: Border.all(
            color: winning
                ? palette.textPrimary
                : last
                ? palette.textSecondary
                : palette.border,
            width: winning ? 3 : (last ? 2 : 1),
          ),
        ),
      ),
    );
  }
}
