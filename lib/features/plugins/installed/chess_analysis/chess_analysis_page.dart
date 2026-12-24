import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/widgets.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../theme/luma_theme.dart';
import 'chess_analysis_repository.dart';
import 'chess_analysis_scope.dart';
import 'chess_analysis_store.dart';
import 'logic/chess_game.dart';
import 'logic/position.dart';
import 'ui/chess_board.dart';
import 'ui/eval_views.dart';
import 'ui/grade_style.dart';
import 'ui/review_panel.dart';

/// Paste a chess.com link, and see where the game was won and lost.
class ChessAnalysisPage extends StatefulWidget {
  const ChessAnalysisPage({super.key});

  @override
  State<ChessAnalysisPage> createState() => _ChessAnalysisPageState();
}

class _ChessAnalysisPageState extends State<ChessAnalysisPage> {
  final _input = TextEditingController();
  final _boardFocus = FocusNode(debugLabel: 'chess board');
  ChessAnalysisRepository? _repository;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final repository = ChessAnalysisScope.of(context);
    if (repository == _repository) return;
    _repository = repository;
    unawaited(repository.loadRecent());
  }

  @override
  void dispose() {
    _input.dispose();
    _boardFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final repository = _repository!;
    if (_input.text.trim().isEmpty || repository.fetching) return;
    final before = repository.game;
    final opening = repository.open(_input.text);
    _boardFocus.requestFocus();
    await opening;
    if (mounted &&
        repository.game != null &&
        repository.game != before &&
        repository.problem == null) {
      _input.clear();
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final repository = _repository!;
    final game = repository.game;
    if (event is KeyUpEvent || game == null || !node.hasPrimaryFocus) {
      return KeyEventResult.ignored;
    }
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowLeft:
        repository.goTo(repository.ply - 1);
      case LogicalKeyboardKey.arrowRight:
        repository.goTo(repository.ply + 1);
      case LogicalKeyboardKey.home:
        repository.goTo(0);
      case LogicalKeyboardKey.end:
        repository.goTo(game.moves.length);
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final repository = _repository!;
    return ListenableBuilder(
      listenable: repository,
      builder: (context, _) => Focus(
        focusNode: _boardFocus,
        onKeyEvent: _onKey,
        child: repository.game == null
            ? _start(context, repository)
            : _review(context, repository, repository.game!),
      ),
    );
  }

  Widget _start(BuildContext context, ChessAnalysisRepository repository) {
    final t = L.of(context);
    final luma = context.luma;
    return SingleChildScrollView(
      padding: EdgeInsets.all(context.isPhoneWidth ? 16 : 28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t.chessTitle,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                t.chessIntro,
                style: TextStyle(color: luma.textSecondary, fontSize: 14),
              ),
              const SizedBox(height: 18),
              _inputRow(context, repository),
              const SizedBox(height: 32),
              Text(
                t.chessRecent,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              if (repository.recent.isEmpty)
                Text(
                  t.chessRecentEmpty,
                  style: TextStyle(color: luma.textMuted, fontSize: 13),
                ),
              for (final entry in repository.recent)
                _RecentGame(
                  key: ValueKey(entry.game.id),
                  entry: entry,
                  onOpen: () {
                    unawaited(repository.openRecent(entry));
                    _boardFocus.requestFocus();
                  },
                  onRemove: () => unawaited(repository.removeRecent(entry)),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _inputRow(BuildContext context, ChessAnalysisRepository repository) {
    final t = L.of(context);
    final luma = context.luma;
    final field = TextField(
      controller: _input,
      minLines: 1,
      maxLines: 3,
      keyboardType: TextInputType.url,
      textInputAction: TextInputAction.go,
      autocorrect: false,
      onSubmitted: (_) => unawaited(_submit()),
      style: TextStyle(color: luma.textPrimary, fontSize: 14),
      decoration: InputDecoration(
        labelText: t.chessInputLabel,
        hintText: 'https://www.chess.com/game/live/…',
        border: const OutlineInputBorder(),
        isDense: true,
      ),
    );
    final options = Wrap(
      spacing: 12,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        IntrinsicWidth(
          child: LumaPrimaryButton(
            label: t.chessAnalyze,
            icon: Icons.search_rounded,
            loading: repository.fetching,
            onTap: () => unawaited(_submit()),
          ),
        ),
        LumaSegmentedTabs(
          tabs: [t.chessDepthQuick, t.chessDepthNormal, t.chessDepthDeep],
          selectedIndex: repository.depth.index,
          onSelect: (index) => repository.setDepth(ChessDepth.values[index]),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, constraints) => constraints.maxWidth >= 860
              ? Row(
                  children: [
                    Expanded(child: field),
                    const SizedBox(width: 12),
                    options,
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [field, const SizedBox(height: 10), options],
                ),
        ),
        if (repository.fetching)
          _note(luma.textSecondary, t.chessFetching)
        else if (repository.problem case final problem?)
          _note(luma.danger, _explain(t, problem)),
      ],
    );
  }

  static Widget _note(Color color, String text) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Semantics(
      liveRegion: true,
      child: Text(text, style: TextStyle(color: color, fontSize: 13)),
    ),
  );

  static String _explain(L t, ChessProblem problem) => switch (problem) {
    ChessProblem.notALink => t.chessErrorNotALink,
    ChessProblem.badPgn => t.chessErrorBadPgn,
    ChessProblem.notFound => t.chessErrorNotFound,
    ChessProblem.unfinished => t.chessErrorUnfinished,
    ChessProblem.variant => t.chessErrorVariant,
    ChessProblem.refused => t.chessErrorRefused,
    ChessProblem.offline => t.chessErrorOffline,
    ChessProblem.unreadable => t.chessErrorUnreadable,
    ChessProblem.engineMissing => t.chessErrorEngineMissing,
    ChessProblem.engineFailed => t.chessErrorEngineFailed,
  };

  Widget _review(
    BuildContext context,
    ChessAnalysisRepository repository,
    ChessGame game,
  ) {
    final top = Padding(
      padding: const EdgeInsets.fromLTRB(8, 12, 16, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconButton(
            tooltip: L.of(context).commonBack,
            onPressed: () => unawaited(repository.leave()),
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          const SizedBox(width: 4),
          Expanded(child: _inputRow(context, repository)),
        ],
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide =
            constraints.maxWidth >= 820 && constraints.maxHeight >= 600;
        if (wide) {
          return Column(
            children: [
              top,
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Flexible(
                        flex: 6,
                        child: LayoutBuilder(
                          builder: (context, box) {
                            final width = box.maxHeight - 132 + 20;
                            return Align(
                              alignment: Alignment.topCenter,
                              child: SizedBox(
                                width: width.clamp(200.0, box.maxWidth),
                                child: _boardArea(context, repository, game),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 20),
                      Flexible(
                        flex: 5,
                        child: ReviewPanel(repository: repository, game: game),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        }
        return SingleChildScrollView(
          child: Column(
            children: [
              top,
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: _boardArea(context, repository, game),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: ReviewPanel(
                  repository: repository,
                  game: game,
                  scrolls: false,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _boardArea(
    BuildContext context,
    ChessAnalysisRepository repository,
    ChessGame game,
  ) {
    final t = L.of(context);
    final ply = repository.ply;
    final eval = repository.evals.elementAtOrNull(ply);
    final review = ply == 0
        ? null
        : repository.reviews.elementAtOrNull(ply - 1);
    // After a mistake the board shows the move that was just played, so the
    // arrow points out what should have been played instead of it.
    final better = review != null && review.grade.isError
        ? repository.evals[ply - 1].best
        : eval?.best;
    final flipped = repository.flipped;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _PlayerRow(game: game, white: flipped, ply: ply),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              EvalBar(score: eval?.score, flipped: flipped),
              const SizedBox(width: 6),
              Expanded(
                child: ChessBoard(
                  position: game.positions[ply],
                  flipped: flipped,
                  lastMove: ply == 0 ? null : game.moves[ply - 1],
                  grade: review?.grade,
                  arrow: better == null ? null : ChessMove.fromUci(better),
                  semanticLabel: t.chessBoardLabel(
                    ply == 0 ? t.chessStartPosition : moveLabel(game, ply - 1),
                  ),
                ),
              ),
            ],
          ),
        ),
        _PlayerRow(game: game, white: !flipped, ply: ply),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _button(
              Icons.first_page_rounded,
              t.chessFirstMove,
              ply == 0 ? null : () => repository.goTo(0),
            ),
            _button(
              Icons.chevron_left_rounded,
              t.chessPreviousMove,
              ply == 0 ? null : () => repository.goTo(ply - 1),
            ),
            _button(
              Icons.chevron_right_rounded,
              t.chessNextMove,
              ply == game.moves.length ? null : () => repository.goTo(ply + 1),
            ),
            _button(
              Icons.last_page_rounded,
              t.chessLastMove,
              ply == game.moves.length
                  ? null
                  : () => repository.goTo(game.moves.length),
            ),
            _button(Icons.swap_vert_rounded, t.chessFlip, repository.flip),
            if (game.url case final url?)
              _button(
                Icons.open_in_new_rounded,
                t.chessOpenOriginal,
                () => unawaited(
                  launchUrl(
                    Uri.parse(url),
                    mode: LaunchMode.externalApplication,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _button(IconData icon, String tooltip, VoidCallback? onTap) =>
      IconButton(
        tooltip: tooltip,
        icon: Icon(icon),
        onPressed: onTap == null
            ? null
            : () {
                _boardFocus.requestFocus();
                onTap();
              },
      );
}

class _PlayerRow extends StatelessWidget {
  const _PlayerRow({
    required this.game,
    required this.white,
    required this.ply,
  });

  final ChessGame game;
  final bool white;
  final int ply;

  Duration? get _clock {
    for (var at = ply - 1; at >= 0 && at < game.clocks.length; at--) {
      if (game.isWhiteMove(at) == white) return game.clocks[at];
    }
    return null;
  }

  static String _time(Duration left) {
    String two(int value) => '$value'.padLeft(2, '0');
    final seconds = two(left.inSeconds % 60);
    if (left.inHours > 0) {
      return '${left.inHours}:${two(left.inMinutes % 60)}:$seconds';
    }
    if (left.inSeconds < 20) {
      return '0:$seconds.${left.inMilliseconds % 1000 ~/ 100}';
    }
    return '${left.inMinutes}:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final elo = white ? game.whiteElo : game.blackElo;
    final clock = _clock;
    final score = switch (game.result) {
      '1-0' => white ? '1' : '0',
      '0-1' => white ? '0' : '1',
      '1/2-1/2' => '½',
      _ => null,
    };
    return SizedBox(
      height: 36,
      child: Row(
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: white ? const Color(0xFFFBF8F2) : const Color(0xFF3B3547),
              border: Border.all(color: luma.textMuted),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              white ? game.white : game.black,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: luma.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (elo != null) ...[
            const SizedBox(width: 6),
            Text('$elo', style: TextStyle(color: luma.textSecondary)),
          ],
          if (score != null) ...[
            const SizedBox(width: 10),
            Text(
              score,
              style: TextStyle(
                color: luma.accent,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          const Spacer(),
          if (clock != null)
            Text(
              _time(clock),
              style: TextStyle(
                color: luma.textSecondary,
                fontSize: 14,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
        ],
      ),
    );
  }
}

class _RecentGame extends StatelessWidget {
  const _RecentGame({
    super.key,
    required this.entry,
    required this.onOpen,
    required this.onRemove,
  });

  final AnalyzedGame entry;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final game = entry.game;
    return Material(
      color: Colors.transparent,
      child: ListTile(
        contentPadding: const EdgeInsets.only(left: 8),
        onTap: onOpen,
        title: Text(
          '${game.white} – ${game.black}',
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: luma.textPrimary, fontSize: 14),
        ),
        subtitle: Text(
          [game.result, ?game.date, ?(game.opening ?? game.eco)].join(' · '),
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: luma.textSecondary, fontSize: 12.5),
        ),
        trailing: IconButton(
          tooltip: L.of(context).commonRemove,
          onPressed: onRemove,
          icon: Icon(Icons.close_rounded, color: luma.textMuted, size: 20),
        ),
      ),
    );
  }
}
