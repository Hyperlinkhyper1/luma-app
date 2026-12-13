import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../theme/luma_theme.dart';
import '../note_colors.dart';
import 'notebook_ai.dart';
import 'notebook_mind_map.dart';
import 'notebook_models.dart';
import 'notebook_practice.dart';
import 'notebook_widgets.dart';

/// "3 days ago" for anything in the last week, then the date.
String notebookTimeAgo(BuildContext context, DateTime time) {
  final t = L.of(context);
  final diff = DateTime.now().difference(time);
  if (diff.inMinutes < 1) return t.commonJustNow;
  if (diff.inHours < 1) return t.commonMinutesAgo(diff.inMinutes);
  if (diff.inDays < 1) return t.commonHoursAgo(diff.inHours);
  if (diff.inDays < 7) return t.commonDaysAgo(diff.inDays);
  return MaterialLocalizations.of(context).formatShortMonthDay(time);
}

/// An output as Markdown, for saving it as a note or copying it.
String notebookOutputMarkdown(L t, NotebookOutput output) =>
    switch (output.kind) {
      NotebookOutputKind.flashcards => [
        '| ${t.notebookCardFront} | ${t.notebookCardBack} |',
        '| --- | --- |',
        for (final card in output.cards)
          '| ${_cell(card.front)} | ${_cell(card.back)} |',
      ].join('\n'),
      NotebookOutputKind.quiz => [
        for (final (i, q) in output.questions.indexed) ...[
          '### ${i + 1}. ${q.question}',
          for (final (j, option) in q.options.indexed)
            '- [${j == q.answer ? 'x' : ' '}] $option',
          if (q.why.isNotEmpty) '\n${q.why}',
          '',
        ],
      ].join('\n'),
      _ => output.text,
    };

String _cell(String text) =>
    text.replaceAll('|', r'\|').replaceAll(RegExp(r'\s*\n\s*'), ' ');

/// The right-hand pane: makes study material from the ticked sources and
/// keeps what was made.
class NotebookStudioPanel extends StatelessWidget {
  const NotebookStudioPanel({
    super.key,
    required this.notebook,
    required this.session,
    required this.ai,
    required this.openId,
    required this.expanded,
    required this.onExpand,
    required this.onOpen,
    required this.onClose,
    required this.onDelete,
    required this.onCitation,
  });

  final Notebook notebook;
  final NotebookSession session;
  final NotebookAi? ai;
  final String? openId;
  final bool expanded;

  /// Toggles the full width, or null where the pane already has it.
  final VoidCallback? onExpand;
  final ValueChanged<NotebookOutput> onOpen;
  final VoidCallback onClose;
  final ValueChanged<NotebookOutput> onDelete;
  final OpenCitation onCitation;

  @override
  Widget build(BuildContext context) {
    final open = notebook.outputs.where((o) => o.id == openId).firstOrNull;
    if (open != null) return _viewer(context, open);
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) => _studio(context),
    );
  }

  Widget _viewer(BuildContext context, NotebookOutput output) {
    final luma = context.luma;
    final t = L.of(context);
    return NotebookPanel(
      title: output.title,
      leading: NotebookIconButton(
        icon: Icons.arrow_back_rounded,
        tooltip: t.notebookStudio,
        onPressed: onClose,
      ),
      actions: [
        NotebookIconButton(
          icon: Icons.copy_rounded,
          tooltip: t.commonCopy,
          size: 17,
          onPressed: () =>
              copyNotebookText(context, notebookOutputMarkdown(t, output)),
        ),
        NotebookIconButton(
          icon: Icons.note_add_outlined,
          tooltip: t.notebookSaveNote,
          onPressed: () => saveNotebookNote(
            context,
            title: output.title,
            markdown: notebookOutputMarkdown(t, output),
            citations: output.citations,
          ),
        ),
        if (onExpand != null)
          NotebookIconButton(
            icon: expanded
                ? Icons.close_fullscreen_rounded
                : Icons.open_in_full_rounded,
            tooltip: expanded ? t.notebookShrink : t.notebookExpand,
            size: 17,
            onPressed: onExpand,
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: switch (output.kind) {
              NotebookOutputKind.flashcards => NotebookFlashcardsView(
                key: ValueKey(output.id),
                cards: output.cards,
              ),
              NotebookOutputKind.quiz => NotebookQuizView(
                key: ValueKey(output.id),
                questions: output.questions,
              ),
              NotebookOutputKind.mindMap => NotebookMindMapView(
                key: ValueKey(output.id),
                title: output.title,
                markdown: output.text,
                color: output.kind.color,
              ),
              _ => SingleChildScrollView(
                key: ValueKey(output.id),
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: NotebookText(
                      text: output.text,
                      citations: output.citations,
                      onCitation: onCitation,
                    ),
                  ),
                ),
              ),
            },
          ),
          if (output.partial)
            Container(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: luma.border)),
              ),
              child: Text(
                t.notebookPartialOutput,
                style: TextStyle(color: luma.textMuted, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  Widget _studio(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final ready = ai != null && notebook.selectedSources.isNotEmpty;
    final rows = [
      for (final kind in session.making)
        _Row(
          key: ValueKey('making-${kind.name}'),
          kind: kind,
          title: t.notebookMaking(notebookOutputName(t, kind)),
          busy: true,
        ),
      for (final output in notebook.outputs)
        _Row(
          key: ValueKey(output.id),
          kind: output.kind,
          title: output.title,
          detail:
              '${notebookOutputName(t, output.kind)} · '
              '${t.notebookSourceCount(output.sourceCount)} · '
              '${notebookTimeAgo(context, output.createdAt)}',
          onTap: () => onOpen(output),
          onDelete: () => onDelete(output),
        ),
    ];
    return NotebookPanel(
      title: t.notebookStudio,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(10, 12, 10, 16),
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth < 230
                  ? 1
                  : (constraints.maxWidth / 190).floor().clamp(2, 4);
              final width =
                  (constraints.maxWidth - 8 * (columns - 1)) / columns;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final kind in NotebookOutputKind.values)
                    SizedBox(
                      width: width,
                      child: _MakeTile(
                        kind: kind,
                        label: notebookOutputName(t, kind),
                        onTap: ready && !session.making.contains(kind)
                            ? () => session.make(ai!, kind)
                            : null,
                      ),
                    ),
                ],
              );
            },
          ),
          for (final MapEntry(key: kind, value: message)
              in session.failed.entries)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: NotebookProblem(
                message: '${notebookOutputName(t, kind)}: $message',
                action: NotebookIconButton(
                  icon: Icons.close_rounded,
                  tooltip: t.commonClose,
                  size: 16,
                  onPressed: () => session.dismissFailure(kind),
                ),
              ),
            ),
          const SizedBox(height: 14),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 18, 12, 0),
              child: Text(
                ai == null ? t.notebookAiOff : t.notebookStudioEmpty,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: luma.textSecondary,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
            )
          else
            ...rows,
        ],
      ),
    );
  }
}

class _MakeTile extends StatelessWidget {
  const _MakeTile({
    required this.kind,
    required this.label,
    required this.onTap,
  });

  final NotebookOutputKind kind;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final decor = context.lumaDecor;
    final hue = noteHue(kind.color)!;
    final ink = noteInk(luma, hue);
    return Opacity(
      opacity: onTap == null ? 0.5 : 1,
      child: Material(
        color: noteTint(luma, hue),
        shape: decor.cardShape(
          side: BorderSide(
            color: Color.lerp(luma.border, hue, 0.25)!,
            width: decor.borderWidth,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('notebook-make-${kind.name}'),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(11, 10, 8, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(kind.icon, size: 19, color: ink),
                const SizedBox(height: 8),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    super.key,
    required this.kind,
    required this.title,
    this.detail,
    this.busy = false,
    this.onTap,
    this.onDelete,
  });

  final NotebookOutputKind kind;
  final String title;
  final String? detail;
  final bool busy;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final ink = noteInk(luma, noteHue(kind.color)!);
    return InkWell(
      borderRadius: context.lumaDecor.buttonBorderRadius,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(10, 8, 0, 8),
        child: Row(
          children: [
            SizedBox.square(
              dimension: 20,
              child: busy
                  ? Padding(
                      padding: const EdgeInsets.all(2),
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: ink,
                      ),
                    )
                  : Icon(kind.icon, size: 19, color: ink),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: busy ? luma.textSecondary : luma.textPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      height: 1.25,
                    ),
                  ),
                  if (detail != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      detail!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: luma.textMuted, fontSize: 11.5),
                    ),
                  ],
                ],
              ),
            ),
            if (onDelete != null)
              NotebookIconButton(
                icon: Icons.delete_outline_rounded,
                tooltip: t.commonDelete,
                size: 17,
                onPressed: onDelete,
              ),
          ],
        ),
      ),
    );
  }
}
