import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../chess_analysis_repository.dart';
import '../logic/chess_game.dart';
import '../logic/position.dart';
import '../logic/review.dart';
import 'eval_views.dart';
import 'grade_style.dart';

/// `12. Nf3` for White's twelfth move, `12… Nf6` for Black's.
String moveLabel(ChessGame game, int ply) {
  final position = game.positions[ply];
  return '${position.moveNumber}${position.whiteToMove ? '.' : '…'} '
      '${game.sans[ply]}';
}

/// The first moves of [line] in book notation, numbered from [position].
String lineText(Position position, List<String> line, {int limit = 8}) {
  final words = <String>[];
  for (final uci in line.take(limit)) {
    final move = ChessMove.fromUci(uci);
    if (move == null || !position.legalMoves.contains(move)) break;
    if (position.whiteToMove) {
      words.add('${position.moveNumber}.');
    } else if (words.isEmpty) {
      words.add('${position.moveNumber}…');
    }
    words.add(position.san(move));
    position = position.play(move);
  }
  return words.join(' ');
}

/// Everything next to the board: the verdict on the game and on this move.
class ReviewPanel extends StatelessWidget {
  const ReviewPanel({
    super.key,
    required this.repository,
    required this.game,
    this.scrolls = true,
  });

  final ChessAnalysisRepository repository;
  final ChessGame game;

  /// Whether the move list scrolls by itself, or is shown in full.
  final bool scrolls;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final moves = _MoveList(
      repository: repository,
      game: game,
      scrolls: scrolls,
    );
    final summary = [
      if (repository.analyzing) ...[
        Text(
          t.chessAnalyzing((repository.progress * 100).floor()),
          style: TextStyle(color: luma.textSecondary, fontSize: 13),
        ),
        const SizedBox(height: 6),
        LinearProgressIndicator(
          value: repository.progress,
          minHeight: 4,
          borderRadius: BorderRadius.circular(2),
          backgroundColor: luma.surfaceHover,
          color: luma.accent,
        ),
        const SizedBox(height: 14),
      ] else if (repository.isComplete) ...[
        _Summary(repository: repository, game: game),
        const SizedBox(height: 14),
      ] else if (!repository.fetching) ...[
        LumaGhostButton(
          label: t.chessAnalyzeAgain,
          icon: Icons.refresh_rounded,
          onTap: () => unawaited(repository.analyze()),
        ),
        const SizedBox(height: 14),
      ],
      EvalGraph(
        evals: repository.evals,
        reviews: repository.reviews,
        moveCount: game.moves.length,
        ply: repository.ply,
        label: t.chessGraphLabel,
        onSelect: repository.goTo,
      ),
      const SizedBox(height: 14),
      _CurrentMove(repository: repository, game: game),
      const SizedBox(height: 10),
    ];
    if (!scrolls) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [...summary, moves],
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxHeight < 520
          ? SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ...summary,
                  _MoveList(repository: repository, game: game, scrolls: false),
                ],
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ...summary,
                Expanded(child: moves),
              ],
            ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.repository, required this.game});

  final ChessAnalysisRepository repository;
  final ChessGame game;

  static const _shown = [
    MoveGrade.great,
    MoveGrade.best,
    MoveGrade.inaccuracy,
    MoveGrade.mistake,
    MoveGrade.blunder,
  ];

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    int count(MoveGrade grade, bool white) => [
      for (var ply = 0; ply < repository.reviews.length; ply++)
        if (repository.reviews[ply].grade == grade &&
            game.isWhiteMove(ply) == white)
          ply,
    ].length;
    TableRow row(
      String label,
      String white,
      String black, {
      Color? color,
      bool large = false,
    }) {
      Widget cell(String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Text(
          text,
          textAlign: TextAlign.right,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: luma.textPrimary,
            fontSize: large ? 17 : 13,
            fontWeight: large ? FontWeight.w700 : FontWeight.w500,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      );
      return TableRow(
        children: [
          Row(
            children: [
              if (color != null) ...[
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: luma.textSecondary, fontSize: 13),
                ),
              ),
            ],
          ),
          cell(white),
          cell(black),
        ],
      );
    }

    String percent(double? value) =>
        value == null ? '–' : value.toStringAsFixed(1);
    return Table(
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      columnWidths: const {
        0: FlexColumnWidth(5),
        1: FlexColumnWidth(3),
        2: FlexColumnWidth(3),
      },
      children: [
        row('', t.chessWhite, t.chessBlack),
        row(
          t.chessAccuracy,
          percent(repository.accuracy(white: true)),
          percent(repository.accuracy(white: false)),
          large: true,
        ),
        for (final grade in _shown)
          row(
            grade.label(t),
            '${count(grade, true)}',
            '${count(grade, false)}',
            color: grade.color(luma),
          ),
      ],
    );
  }
}

class _CurrentMove extends StatelessWidget {
  const _CurrentMove({required this.repository, required this.game});

  final ChessAnalysisRepository repository;
  final ChessGame game;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final ply = repository.ply;
    final position = game.positions[ply];
    final eval = repository.evals.elementAtOrNull(ply);
    final review = ply == 0
        ? null
        : repository.reviews.elementAtOrNull(ply - 1);
    String? better;
    if (review != null && review.grade.index >= MoveGrade.excellent.index) {
      final best = repository.evals[ply - 1].best;
      if (best != null && review.grade != MoveGrade.forced) {
        better = lineText(game.positions[ply - 1], [best]);
      }
    }
    final line = eval == null ? '' : lineText(position, eval.line);
    final score = position.isCheckmate ? game.result : eval?.score.label;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 88),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    text: ply == 0
                        ? t.chessStartPosition
                        : moveLabel(game, ply - 1),
                    children: [
                      if (review != null)
                        TextSpan(
                          text: '  ${review.grade.label(t)}',
                          style: TextStyle(color: review.grade.color(luma)),
                        ),
                    ],
                  ),
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (score != null)
                Text(
                  score,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
            ],
          ),
          if (better != null) ...[
            const SizedBox(height: 4),
            Text(
              t.chessBestWas(better),
              style: TextStyle(color: luma.textPrimary, fontSize: 13.5),
            ),
          ],
          if (line.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              '${t.chessBestLine}: $line',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: luma.textSecondary,
                fontSize: 13,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MoveList extends StatefulWidget {
  const _MoveList({
    required this.repository,
    required this.game,
    required this.scrolls,
  });

  final ChessAnalysisRepository repository;
  final ChessGame game;
  final bool scrolls;

  @override
  State<_MoveList> createState() => _MoveListState();
}

class _MoveListState extends State<_MoveList> {
  static const _rowHeight = 32.0;

  final _scroll = ScrollController();
  int _shownPly = 0;

  /// Black can be the first to move in a game from a set-up position.
  int get _offset => widget.game.positions.first.whiteToMove ? 0 : 1;

  @override
  void didUpdateWidget(_MoveList old) {
    super.didUpdateWidget(old);
    final ply = widget.repository.ply;
    if (ply == _shownPly) return;
    _shownPly = ply;
    if (!widget.scrolls) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
  }

  void _reveal() {
    if (!mounted || !_scroll.hasClients) return;
    final row = (_shownPly == 0 ? 0 : _shownPly - 1 + _offset) ~/ 2;
    final view = _scroll.position;
    final top = row * _rowHeight;
    if (top >= view.pixels &&
        top + _rowHeight <= view.pixels + view.viewportDimension) {
      return;
    }
    _scroll.jumpTo(
      (top - view.viewportDimension / 2).clamp(0.0, view.maxScrollExtent),
    );
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final game = widget.game;
    final rows = (game.moves.length + _offset + 1) ~/ 2;
    final first = game.positions.first.moveNumber;
    return ListView.builder(
      controller: widget.scrolls ? _scroll : null,
      primary: false,
      shrinkWrap: !widget.scrolls,
      physics: widget.scrolls ? null : const NeverScrollableScrollPhysics(),
      itemExtent: _rowHeight,
      itemCount: rows,
      itemBuilder: (context, row) => Row(
        children: [
          SizedBox(
            width: 40,
            child: Text(
              '${first + row}.',
              style: TextStyle(color: luma.textMuted, fontSize: 13),
            ),
          ),
          Expanded(child: _move(context, row * 2 - _offset)),
          Expanded(child: _move(context, row * 2 + 1 - _offset)),
        ],
      ),
    );
  }

  Widget _move(BuildContext context, int ply) {
    final game = widget.game;
    if (ply < 0 || ply >= game.moves.length) return const SizedBox.shrink();
    final luma = context.luma;
    final repository = widget.repository;
    final grade = repository.reviews.elementAtOrNull(ply)?.grade;
    final sign = grade?.sign ?? '';
    final selected = repository.ply == ply + 1;
    return Semantics(
      button: true,
      selected: selected,
      label: grade == null
          ? game.sans[ply]
          : '${game.sans[ply]}, ${grade.label(L.of(context))}',
      excludeSemantics: true,
      child: Material(
        color: selected ? luma.accentSubtle : Colors.transparent,
        borderRadius: BorderRadius.circular(5),
        child: InkWell(
          borderRadius: BorderRadius.circular(5),
          canRequestFocus: false,
          onTap: () => repository.goTo(ply + 1),
          child: Container(
            height: _rowHeight,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            alignment: Alignment.centerLeft,
            child: Text.rich(
              TextSpan(
                text: game.sans[ply],
                children: [
                  if (sign.isNotEmpty)
                    TextSpan(
                      text: ' $sign',
                      style: TextStyle(
                        color: grade!.color(luma),
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: luma.textPrimary,
                fontSize: 14,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
