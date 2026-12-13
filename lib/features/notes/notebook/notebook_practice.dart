import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../l10n/app_localizations.dart';
import '../../../theme/luma_theme.dart';
import 'notebook_models.dart';
import 'notebook_widgets.dart';

/// A stack of cards: click or Space turns one over, the arrows move on.
class NotebookFlashcardsView extends StatefulWidget {
  const NotebookFlashcardsView({super.key, required this.cards});

  final List<NotebookFlashcard> cards;

  @override
  State<NotebookFlashcardsView> createState() => _NotebookFlashcardsViewState();
}

class _NotebookFlashcardsViewState extends State<NotebookFlashcardsView> {
  late List<NotebookFlashcard> _cards = [...widget.cards];
  int _index = 0;
  bool _turned = false;

  void _go(int by) {
    final next = _index + by;
    if (next < 0 || next >= _cards.length) return;
    setState(() {
      _index = next;
      _turned = false;
    });
  }

  void _turn() => setState(() => _turned = !_turned);

  void _shuffle() => setState(() {
    _cards = [..._cards]..shuffle();
    _index = 0;
    _turned = false;
  });

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    if (_cards.isEmpty) return const SizedBox.shrink();
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _go(-1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => _go(1),
        const SingleActivator(LogicalKeyboardKey.space): _turn,
      },
      child: Focus(
        autofocus: true,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: 560,
                      maxHeight: 380,
                    ),
                    child: _TurningCard(
                      key: ValueKey((_index, _cards[_index])),
                      card: _cards[_index],
                      turned: _turned,
                      onTap: _turn,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                t.notebookFlipHint,
                textAlign: TextAlign.center,
                style: TextStyle(color: luma.textMuted, fontSize: 12),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton.outlined(
                    tooltip: t.commonPrevious,
                    onPressed: _index == 0 ? null : () => _go(-1),
                    icon: const Icon(Icons.arrow_back_rounded, size: 19),
                  ),
                  SizedBox(
                    width: 84,
                    child: Text(
                      t.notebookPosition(_index + 1, _cards.length),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: luma.textSecondary, fontSize: 13),
                    ),
                  ),
                  IconButton.outlined(
                    tooltip: t.commonNext,
                    onPressed: _index == _cards.length - 1
                        ? null
                        : () => _go(1),
                    icon: const Icon(Icons.arrow_forward_rounded, size: 19),
                  ),
                  const SizedBox(width: 10),
                  NotebookIconButton(
                    icon: Icons.shuffle_rounded,
                    tooltip: t.notebookShuffle,
                    onPressed: _shuffle,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TurningCard extends StatelessWidget {
  const _TurningCard({
    super.key,
    required this.card,
    required this.turned,
    required this.onTap,
  });

  final NotebookFlashcard card;
  final bool turned;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: turned ? 1 : 0),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 320),
      curve: Curves.easeInOutCubic,
      builder: (context, value, _) {
        final back = value > 0.5;
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.0012)
            ..rotateY(math.pi * (back ? value - 1 : value)),
          child: _face(context, back),
        );
      },
    );
  }

  Widget _face(BuildContext context, bool back) {
    final luma = context.luma;
    final decor = context.lumaDecor;
    final text = back ? card.back : card.front;
    return Semantics(
      button: true,
      label: text,
      excludeSemantics: true,
      child: Material(
        color: back ? luma.accentSubtle : luma.background,
        shape: decor.cardShape(
          side: BorderSide(
            color: back ? luma.accent.withValues(alpha: 0.5) : luma.border,
            width: decor.borderWidth,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox.expand(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Text(
                  text,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: back ? 17 : 19,
                    height: 1.4,
                    fontWeight: back ? FontWeight.w500 : FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One question at a time, marked as soon as it is answered, with the
/// reason, and a score at the end.
class NotebookQuizView extends StatefulWidget {
  const NotebookQuizView({super.key, required this.questions});

  final List<NotebookQuestion> questions;

  @override
  State<NotebookQuizView> createState() => _NotebookQuizViewState();
}

class _NotebookQuizViewState extends State<NotebookQuizView> {
  final _answers = <int, int>{};
  int _index = 0;

  int get _score => [
    for (final MapEntry(:key, :value) in _answers.entries)
      if (widget.questions[key].answer == value) key,
  ].length;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final total = widget.questions.length;
    if (_index >= total) {
      return NotebookEmpty(
        icon: Icons.emoji_events_outlined,
        title: t.notebookQuizScore(_score, total),
        action: FilledButton.tonal(
          onPressed: () => setState(() {
            _answers.clear();
            _index = 0;
          }),
          child: Text(t.commonTryAgain),
        ),
      );
    }
    final question = widget.questions[_index];
    final given = _answers[_index];
    final right = given == question.answer;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LinearProgressIndicator(
          value: (_index + (given == null ? 0 : 1)) / total,
          minHeight: 3,
          color: luma.accent,
          backgroundColor: luma.border,
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      t.notebookPosition(_index + 1, total),
                      style: TextStyle(color: luma.textMuted, fontSize: 12.5),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      question.question,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 16,
                        height: 1.35,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 14),
                    for (final (i, option) in question.options.indexed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _Option(
                          text: option,
                          right: given == null ? null : i == question.answer,
                          chosen: given == i,
                          onTap: given == null
                              ? () => setState(() => _answers[_index] = i)
                              : null,
                        ),
                      ),
                    if (given != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        right ? t.notebookQuizRight : t.notebookQuizWrong,
                        style: TextStyle(
                          color: right ? luma.success : luma.danger,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (question.why.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          question.why,
                          style: TextStyle(
                            color: luma.textSecondary,
                            fontSize: 13.5,
                            height: 1.45,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: FilledButton(
                          onPressed: () => setState(() => _index++),
                          child: Text(
                            _index == total - 1
                                ? t.notebookQuizFinish
                                : t.commonNext,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({
    required this.text,
    required this.right,
    required this.chosen,
    required this.onTap,
  });

  final String text;

  /// Null until the question is answered.
  final bool? right;
  final bool chosen;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final decor = context.lumaDecor;
    final color = right == true
        ? luma.success
        : right == false && chosen
        ? luma.danger
        : null;
    return Material(
      color: color?.withValues(alpha: 0.12) ?? luma.background,
      shape: decor.cardShape(
        side: BorderSide(color: color ?? luma.border, width: decor.borderWidth),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  text,
                  style: TextStyle(
                    color: right == false && !chosen
                        ? luma.textSecondary
                        : luma.textPrimary,
                    fontSize: 14,
                    height: 1.35,
                  ),
                ),
              ),
              if (color != null) ...[
                const SizedBox(width: 10),
                Icon(
                  right! ? Icons.check_rounded : Icons.close_rounded,
                  size: 18,
                  color: color,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
