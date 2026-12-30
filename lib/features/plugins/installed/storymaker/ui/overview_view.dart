import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/storymaker_database.dart';
import '../model/story_kind.dart';
import 'saved_text.dart';
import 'story_desk.dart';
import 'story_labels.dart';
import 'story_parts.dart';

/// The first page of a story: what it is about, how much there is, and what
/// was touched last.
class OverviewView extends StatelessWidget {
  const OverviewView({super.key});

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final desk = StoryDesk.of(context);
    final data = desk.data;
    final recent = [...data.entries]
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final scenes = data.ofKind(StoryKind.scene);
    final linked = [
      for (final e in data.entries)
        (entry: e, count: data.connectionsOf(e.id).length),
    ]..sort((a, b) => b.count.compareTo(a.count));

    return ListView(
      padding: EdgeInsets.fromLTRB(
        context.isPhoneWidth ? 12 : 24,
        18,
        context.isPhoneWidth ? 12 : 24,
        28,
      ),
      children: [
        SavedTextField(
          text: data.story.title,
          plain: true,
          whileTyping: false,
          required: true,
          style: TextStyle(
            color: luma.textPrimary,
            fontSize: 26,
            fontWeight: FontWeight.w700,
          ),
          onSave: (text) =>
              desk.repository.updateStory(data.story.id, title: text.trim()),
        ),
        SavedTextField(
          text: data.story.summary,
          plain: true,
          hint: t.storySummaryHint,
          maxLines: 6,
          minLines: 1,
          style: TextStyle(
            color: luma.textSecondary,
            fontSize: 14.5,
            height: 1.5,
          ),
          onSave: (text) =>
              desk.repository.updateStory(data.story.id, summary: text),
        ),
        const SizedBox(height: 6),
        Text(
          t.storyWords(data.wordCount),
          style: TextStyle(color: luma.textMuted, fontSize: 12.5),
        ),
        const SizedBox(height: 20),
        PanelTitle(
          t.storyBooks,
          action: TextButton.icon(
            onPressed: () async {
              final id = await createStoryBook(context);
              if (id != null) desk.openBook(id);
            },
            style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
            icon: const Icon(Icons.add_rounded, size: 17),
            label: Text(t.storyStartBook),
          ),
        ),
        const SizedBox(height: 6),
        if (data.books.isEmpty)
          Text(
            t.storyNoBooksYet,
            style: TextStyle(color: luma.textMuted, fontSize: 13),
          )
        else
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final book in data.books)
                _BookTile(
                  book: book,
                  chapters: data.bookChapterCount(book.id),
                  words: data.bookWordCount(book.id),
                ),
            ],
          ),
        const SizedBox(height: 20),
        PanelTitle(t.storyAddToStory),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final kind in StoryKind.values)
              _KindTile(kind: kind, count: data.ofKind(kind).length),
          ],
        ),
        if (scenes.isNotEmpty) ...[
          const SizedBox(height: 24),
          PanelTitle(t.storyProgress),
          const SizedBox(height: 6),
          _Progress(scenes: scenes),
        ],
        if (recent.isNotEmpty) ...[
          const SizedBox(height: 24),
          PanelTitle(t.storyRecent),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [for (final e in recent.take(12)) EntryChip(entry: e)],
          ),
        ],
        if (linked.isNotEmpty && linked.first.count > 0) ...[
          const SizedBox(height: 24),
          PanelTitle(t.storyMostConnected),
          const SizedBox(height: 6),
          for (final row in linked.take(6))
            if (row.count > 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Flexible(child: EntryChip(entry: row.entry)),
                    const SizedBox(width: 10),
                    Text(
                      t.storyConnectionCount(row.count),
                      style: TextStyle(color: luma.textMuted, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
        ],
      ],
    );
  }
}

class _BookTile extends StatelessWidget {
  const _BookTile({
    required this.book,
    required this.chapters,
    required this.words,
  });

  final StoryBook book;
  final int chapters;
  final int words;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return Material(
      color: luma.surface,
      shape: context.lumaDecor.shape(
        BorderRadius.circular(10),
        side: BorderSide(color: luma.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => StoryDesk.read(context).openBook(book.id),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 16, 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.menu_book_rounded,
                size: 18,
                color: Color(0xFFD98E4A),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    book.title,
                    style: TextStyle(
                      color: luma.textPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${t.storyChapterCount(chapters)} · ${t.storyWords(words)}',
                    style: TextStyle(color: luma.textMuted, fontSize: 12),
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

class _KindTile extends StatelessWidget {
  const _KindTile({required this.kind, required this.count});

  final StoryKind kind;
  final int count;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return Tooltip(
      message: t.storyNewKind(storyKindLabel(t, kind)),
      child: Material(
        color: luma.surface,
        shape: context.lumaDecor.shape(
          BorderRadius.circular(10),
          side: BorderSide(color: luma.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () async {
            final desk = StoryDesk.read(context);
            final id = await createStoryEntry(context, kind);
            if (id != null) desk.openEntry(id);
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 9, 14, 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(kind.icon, size: 18, color: kind.color),
                const SizedBox(width: 9),
                Text(
                  storyKindPlural(t, kind),
                  style: TextStyle(color: luma.textPrimary, fontSize: 13),
                ),
                const SizedBox(width: 9),
                Text(
                  '$count',
                  style: TextStyle(color: luma.textMuted, fontSize: 13),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Color storyProgressColor(LumaPalette luma, int progress) => switch (progress) {
  0 => luma.textMuted,
  1 => luma.warning,
  _ => luma.success,
};

class _Progress extends StatelessWidget {
  const _Progress({required this.scenes});
  final List<StoryEntry> scenes;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final counts = [0, 0, 0];
    for (final s in scenes) {
      counts[s.progress.clamp(0, 2)]++;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: SizedBox(
            height: 10,
            child: Row(
              children: [
                for (final i in const [2, 1, 0])
                  if (counts[i] > 0)
                    Expanded(
                      flex: counts[i],
                      child: ColoredBox(
                        color: storyProgressColor(luma, i),
                        child: const SizedBox.expand(),
                      ),
                    ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 16,
          children: [
            for (final i in const [2, 1, 0])
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.circle,
                    size: 9,
                    color: storyProgressColor(luma, i),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${storyProgressLabel(t, i)} ${counts[i]}',
                    style: TextStyle(color: luma.textSecondary, fontSize: 12.5),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}
