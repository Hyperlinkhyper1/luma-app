import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/school_database.dart';
import '../logic/spaced_repetition.dart';
import '../school_repository.dart';
import '../school_scope.dart';

/// Flashcard decks, card management, and an SM-2 spaced-repetition review
/// session.
class FlashcardsTab extends StatefulWidget {
  const FlashcardsTab({super.key});

  @override
  State<FlashcardsTab> createState() => _FlashcardsTabState();
}

class _FlashcardsTabState extends State<FlashcardsTab> {
  int? _activeDeckId;

  @override
  Widget build(BuildContext context) {
    final repo = SchoolScope.of(context);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      child: _activeDeckId == null
          ? _DeckListView(
              key: const ValueKey('list'),
              onOpen: (id) => setState(() => _activeDeckId = id),
            )
          : _DeckDetailView(
              key: ValueKey('deck-$_activeDeckId'),
              deckId: _activeDeckId!,
              repo: repo,
              onClose: () => setState(() => _activeDeckId = null),
            ),
    );
  }
}

class _DeckListView extends StatefulWidget {
  const _DeckListView({super.key, required this.onOpen});
  final ValueChanged<int> onOpen;

  @override
  State<_DeckListView> createState() => _DeckListViewState();
}

class _DeckListViewState extends State<_DeckListView> {
  final _nameController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _create(SchoolRepository repo) async {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;
    final id = await repo.createDeck(name);
    _nameController.clear();
    if (mounted) widget.onOpen(id);
  }

  @override
  Widget build(BuildContext context) {
    final repo = SchoolScope.of(context);
    final luma = context.luma;
    final t = L.of(context);
    return StreamData<List<FlashcardDeck>>(
      stream: repo.watchDecks(),
      builder: (context, decks) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _nameController,
                      decoration: InputDecoration(
                        hintText: t.schoolDeckNameHint,
                        isDense: true,
                      ),
                      onSubmitted: (_) => _create(repo),
                    ),
                  ),
                  const SizedBox(width: 12),
                  LumaPrimaryButton(
                    label: t.schoolFlashcardsCreateDeck,
                    icon: Icons.add_rounded,
                    onTap: () => _create(repo),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Expanded(
                child: decks.isEmpty
                    ? LumaEmptyState(
                        icon: Icons.style_rounded,
                        title: t.schoolFlashcardsNoDecks,
                        subtitle: t.schoolFlashcardsNoDecksSub,
                      )
                    : GridView.builder(
                        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 260,
                          mainAxisExtent: 100,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                        ),
                        itemCount: decks.length,
                        itemBuilder: (context, i) {
                          final d = decks[i];
                          return StreamData<List<Flashcard>>(
                            stream: repo.watchCards(d.id),
                            builder: (context, cards) {
                              final due = cards
                                  .where((c) => !c.nextReviewDate.isAfter(DateTime.now()))
                                  .length;
                              return LumaCard(
                                child: InkWell(
                                  onTap: () => widget.onOpen(d.id),
                                  borderRadius: BorderRadius.circular(12),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(d.name,
                                          style: TextStyle(
                                              color: luma.textPrimary, fontWeight: FontWeight.w700)),
                                      const Spacer(),
                                      Text(t.schoolFlashcardsCardCount(cards.length),
                                          style: TextStyle(color: luma.textMuted, fontSize: 12)),
                                      if (due > 0)
                                        Text(t.schoolFlashcardsDueNow(due),
                                            style: TextStyle(
                                                color: luma.accent,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600)),
                                    ],
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _DeckDetailView extends StatefulWidget {
  const _DeckDetailView({
    super.key,
    required this.deckId,
    required this.repo,
    required this.onClose,
  });
  final int deckId;
  final SchoolRepository repo;
  final VoidCallback onClose;

  @override
  State<_DeckDetailView> createState() => _DeckDetailViewState();
}

class _DeckDetailViewState extends State<_DeckDetailView> {
  // A frozen snapshot of the due cards at the moment "Study now" is tapped.
  // Studying against a live stream-filtered list caused the in-progress
  // session's card list to shrink out from under it mid-review (a card
  // leaving the "due" set as soon as it was reviewed), which could push
  // the session's current index past the end of the new list and crash
  // the build with a RangeError. Freezing the list for the session's
  // lifetime avoids that entirely.
  List<Flashcard>? _sessionCards;

  @override
  Widget build(BuildContext context) {
    return StreamData<List<Flashcard>>(
      stream: widget.repo.watchCards(widget.deckId),
      builder: (context, cards) {
        final due = cards.where((c) => !c.nextReviewDate.isAfter(DateTime.now())).toList();
        final sessionCards = _sessionCards;
        if (sessionCards != null) {
          return _StudySession(
            key: ValueKey('session-${sessionCards.map((c) => c.id).join('-')}'),
            repo: widget.repo,
            cards: sessionCards,
            onDone: () => setState(() => _sessionCards = null),
          );
        }
        return _ManageCardsView(
          deckId: widget.deckId,
          repo: widget.repo,
          cards: cards,
          dueCount: due.length,
          onClose: widget.onClose,
          onStudy: due.isEmpty ? null : () => setState(() => _sessionCards = due),
        );
      },
    );
  }
}

class _ManageCardsView extends StatefulWidget {
  const _ManageCardsView({
    required this.deckId,
    required this.repo,
    required this.cards,
    required this.dueCount,
    required this.onClose,
    required this.onStudy,
  });
  final int deckId;
  final SchoolRepository repo;
  final List<Flashcard> cards;
  final int dueCount;
  final VoidCallback onClose;
  final VoidCallback? onStudy;

  @override
  State<_ManageCardsView> createState() => _ManageCardsViewState();
}

class _ManageCardsViewState extends State<_ManageCardsView> {
  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final hPad = context.isPhoneWidth ? 14.0 : 24.0;
    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LumaResponsiveRow(
            breakpoint: 520,
            primary: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.arrow_back_rounded),
                  onPressed: widget.onClose,
                ),
                Expanded(
                  child: Text(
                      t.schoolFlashcardsDeckSummary(
                          widget.cards.length, widget.dueCount),
                      style: TextStyle(color: luma.textSecondary)),
                ),
              ],
            ),
            trailing: Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                LumaGhostButton(
                  label: t.schoolFlashcardsAddCard,
                  icon: Icons.add_rounded,
                  onTap: () => _openEditor(context),
                ),
                LumaPrimaryButton(
                  label: t.schoolFlashcardsStudyNow,
                  icon: Icons.play_arrow_rounded,
                  onTap: widget.onStudy,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: widget.cards.isEmpty
                ? LumaEmptyState(
                    icon: Icons.style_outlined,
                    title: t.schoolFlashcardsNoCards,
                    subtitle: t.schoolFlashcardsNoCardsSub,
                  )
                : ListView.separated(
                    itemCount: widget.cards.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, i) {
                      final c = widget.cards[i];
                      final accuracy =
                          c.reviewCount == 0 ? null : (c.correctCount / c.reviewCount * 100).round();
                      final avgSeconds = c.reviewCount == 0
                          ? null
                          : (c.totalTimeMs / c.reviewCount / 1000).toStringAsFixed(1);
                      return LumaCard(
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(c.front,
                                      style: TextStyle(
                                          color: luma.textPrimary, fontWeight: FontWeight.w600)),
                                  const SizedBox(height: 2),
                                  Text(c.back, style: TextStyle(color: luma.textMuted, fontSize: 13)),
                                  if (accuracy != null) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      t.schoolFlashcardsReviewStats(
                                          c.reviewCount, accuracy, avgSeconds ?? '0.0'),
                                      style: TextStyle(color: luma.textMuted, fontSize: 11),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.edit_outlined, size: 20),
                              onPressed: () => _openEditor(context, existing: c),
                            ),
                            IconButton(
                              icon: Icon(Icons.delete_outline_rounded,
                                  color: luma.textMuted, size: 20),
                              onPressed: () => widget.repo.deleteCard(c.id),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _openEditor(BuildContext context, {Flashcard? existing}) {
    return showDialog(
      context: context,
      builder: (_) => _CardDialog(deckId: widget.deckId, repo: widget.repo, existing: existing),
    );
  }
}

class _CardDialog extends StatefulWidget {
  const _CardDialog({required this.deckId, required this.repo, this.existing});
  final int deckId;
  final SchoolRepository repo;
  final Flashcard? existing;

  @override
  State<_CardDialog> createState() => _CardDialogState();
}

class _CardDialogState extends State<_CardDialog> {
  late final _frontController = TextEditingController(text: widget.existing?.front ?? '');
  late final _backController = TextEditingController(text: widget.existing?.back ?? '');

  @override
  void dispose() {
    _frontController.dispose();
    _backController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final front = _frontController.text.trim();
    final back = _backController.text.trim();
    if (front.isEmpty || back.isEmpty) return;
    if (widget.existing == null) {
      await widget.repo.createCard(widget.deckId, front, back);
    } else {
      await widget.repo.updateCard(widget.existing!.id, front: front, back: back);
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return AlertDialog(
      title: Text(widget.existing == null ? t.schoolFlashcardsAddCard : t.schoolFlashcardsEditCard),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _frontController,
            autofocus: true,
            decoration: InputDecoration(labelText: t.schoolCardFront),
            maxLines: 2,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _backController,
            decoration: InputDecoration(labelText: t.schoolCardBack),
            maxLines: 2,
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(t.commonCancel)),
        FilledButton(onPressed: _save, child: Text(t.commonSave)),
      ],
    );
  }
}

class _StudySession extends StatefulWidget {
  const _StudySession({super.key, required this.repo, required this.cards, required this.onDone});
  final SchoolRepository repo;
  final List<Flashcard> cards;
  final VoidCallback onDone;

  @override
  State<_StudySession> createState() => _StudySessionState();
}

class _StudySessionState extends State<_StudySession> {
  int _index = 0;
  bool _checked = false;
  bool _correct = false;
  DateTime _cardShownAt = DateTime.now();
  final _answerController = TextEditingController();
  final _answerFocus = FocusNode();

  @override
  void dispose() {
    _answerController.dispose();
    _answerFocus.dispose();
    super.dispose();
  }

  void _checkAnswer() {
    if (_checked) return;
    final typed = _answerController.text.trim().toLowerCase();
    final expected = widget.cards[_index].back.trim().toLowerCase();
    setState(() {
      _checked = true;
      _correct = typed.isNotEmpty && typed == expected;
    });
  }

  Future<void> _next() async {
    final elapsed = DateTime.now().difference(_cardShownAt);
    await widget.repo.reviewCard(
      widget.cards[_index],
      _correct ? ReviewRating.good : ReviewRating.again,
      correct: _correct,
      timeTaken: elapsed,
    );
    if (!mounted) return;
    setState(() {
      _index = (_index + 1) % widget.cards.length;
      _checked = false;
      _correct = false;
      _answerController.clear();
      _cardShownAt = DateTime.now();
    });
    _answerFocus.requestFocus();
  }

  Future<void> _stop() async {
    if (_checked) {
      final elapsed = DateTime.now().difference(_cardShownAt);
      await widget.repo.reviewCard(
        widget.cards[_index],
        _correct ? ReviewRating.good : ReviewRating.again,
        correct: _correct,
        timeTaken: elapsed,
      );
    }
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final card = widget.cards[_index];
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Text(t.schoolFlashcardsCardOf(_index + 1, widget.cards.length),
              style: TextStyle(color: luma.textMuted)),
          const SizedBox(height: 24),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: LumaCard(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(card.front,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: luma.textPrimary, fontSize: 20, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 20),
                      TextField(
                        controller: _answerController,
                        focusNode: _answerFocus,
                        autofocus: true,
                        enabled: !_checked,
                        textAlign: TextAlign.center,
                        decoration: InputDecoration(hintText: t.schoolFlashcardsTypeAnswer),
                        onSubmitted: (_) => _checkAnswer(),
                      ),
                      if (_checked) ...[
                        const SizedBox(height: 20),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              _correct ? Icons.check_circle_rounded : Icons.cancel_rounded,
                              color: _correct ? luma.success : luma.danger,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              _correct ? t.schoolFlashcardsCorrect : t.schoolFlashcardsNotQuite,
                              style: TextStyle(
                                color: _correct ? luma.success : luma.danger,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(t.schoolFlashcardsAnswer(card.back),
                            textAlign: TextAlign.center,
                            style: TextStyle(color: luma.textSecondary, fontSize: 16)),
                      ] else ...[
                        const SizedBox(height: 16),
                        LumaGhostButton(label: t.schoolFlashcardsCheckAnswer, onTap: _checkAnswer),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (_checked)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                LumaGhostButton(label: t.commonStop, onTap: _stop),
                const SizedBox(width: 10),
                LumaPrimaryButton(label: t.commonNext, icon: Icons.arrow_forward_rounded, onTap: _next),
              ],
            )
          else
            LumaGhostButton(label: t.commonStop, onTap: _stop),
        ],
      ),
    );
  }
}
