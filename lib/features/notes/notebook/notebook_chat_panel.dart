import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../l10n/app_localizations.dart';
import '../../../theme/luma_theme.dart';
import 'notebook_ai.dart';
import 'notebook_models.dart';
import 'notebook_widgets.dart';

/// The middle pane: what the sources are about, then questions and answers
/// that point back into them.
class NotebookChatPanel extends StatefulWidget {
  const NotebookChatPanel({
    super.key,
    required this.notebook,
    required this.session,
    required this.ai,
    required this.input,
    required this.onAddSources,
    required this.onCitation,
  });

  final Notebook notebook;
  final NotebookSession session;

  /// Null when AI is switched off in Settings.
  final NotebookAi? ai;

  /// Held by the page, so a half-typed question survives switching panes.
  final TextEditingController input;
  final VoidCallback onAddSources;
  final OpenCitation onCitation;

  @override
  State<NotebookChatPanel> createState() => _NotebookChatPanelState();
}

class _NotebookChatPanelState extends State<NotebookChatPanel> {
  final _scroll = ScrollController();

  @override
  void didUpdateWidget(NotebookChatPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(oldWidget.notebook.messages, widget.notebook.messages)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scroll.hasClients) _scroll.jumpTo(0);
      });
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  bool get _canAsk =>
      widget.ai != null &&
      !widget.session.answering &&
      widget.notebook.selectedSources.isNotEmpty;

  void _ask(String question) {
    if (!_canAsk || question.trim().isEmpty) return;
    widget.session.ask(widget.ai!, question);
  }

  void _send() {
    final text = widget.input.text;
    if (!_canAsk || text.trim().isEmpty) return;
    widget.input.clear();
    _ask(text);
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final notebook = widget.notebook;
    return ListenableBuilder(
      listenable: widget.session,
      builder: (context, _) => NotebookPanel(
        title: t.notebookChat,
        actions: [
          if (notebook.messages.isNotEmpty)
            NotebookIconButton(
              icon: Icons.delete_sweep_outlined,
              tooltip: t.notebookClearChat,
              onPressed: widget.session.answering
                  ? null
                  : widget.session.clearChat,
            ),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: notebook.sources.isEmpty && notebook.messages.isEmpty
                  ? NotebookEmpty(
                      icon: Icons.auto_stories_outlined,
                      title: t.notebookStart,
                      hint: t.notebookAddSourcesHint,
                      action: FilledButton(
                        onPressed: widget.onAddSources,
                        child: Text(t.notebookAddSources),
                      ),
                    )
                  : _conversation(t),
            ),
            _composer(t),
          ],
        ),
      ),
    );
  }

  Widget _conversation(L t) {
    final luma = context.luma;
    final session = widget.session;
    final notebook = widget.notebook;
    final messages = notebook.messages;
    final waiting = messages.lastOrNull?.fromUser == true;
    final items = <Widget>[
      _overview(t),
      for (final message in messages)
        message.fromUser
            ? _Question(text: message.text)
            : _Answer(message: message, onCitation: widget.onCitation),
      if (session.answering)
        ValueListenableBuilder<String>(
          valueListenable: session.draft,
          builder: (context, draft, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (draft.trim().isNotEmpty) ...[
                NotebookText(text: draft),
                const SizedBox(height: 8),
              ],
              _Busy(label: t.notebookThinking),
            ],
          ),
        )
      else if (session.chatError != null || waiting)
        NotebookProblem(
          message: session.chatError ?? t.notebookUnanswered,
          action: waiting && widget.ai != null
              ? TextButton(
                  onPressed: () => session.retry(widget.ai!),
                  child: Text(t.commonRetry),
                )
              : null,
        ),
    ];
    // Bottom-up, so it opens at the newest answer and stays there while one
    // is being written; a short chat still starts at the top.
    return Align(
      alignment: Alignment.topCenter,
      child: ListView.separated(
        controller: _scroll,
        reverse: true,
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 18),
        itemBuilder: (context, i) => Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: DefaultTextStyle.merge(
              style: TextStyle(color: luma.textPrimary),
              child: SizedBox(
                width: double.infinity,
                child: items[items.length - 1 - i],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _overview(L t) {
    final luma = context.luma;
    final notebook = widget.notebook;
    final session = widget.session;
    final title = notebook.title.trim();
    final ai = widget.ai;
    final questions = notebook.suggestions.isNotEmpty
        ? notebook.suggestions
        : [
            t.notebookStarterMain,
            t.notebookStarterSimple,
            t.notebookStarterTest,
          ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        NotebookBadge(notebook: notebook, size: 44),
        const SizedBox(height: 12),
        Text(
          title.isEmpty ? t.notebookUntitled : title,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 2),
        Text(
          t.notebookSourceCount(notebook.sources.length),
          style: TextStyle(color: luma.textMuted, fontSize: 12.5),
        ),
        const SizedBox(height: 12),
        if (notebook.summary.isNotEmpty) ...[
          NotebookText(text: notebook.summary),
          const SizedBox(height: 6),
          _Actions(
            children: [
              NotebookIconButton(
                icon: Icons.copy_rounded,
                tooltip: t.commonCopy,
                size: 16,
                onPressed: () => copyNotebookText(context, notebook.summary),
              ),
              if (ai != null)
                NotebookIconButton(
                  icon: Icons.refresh_rounded,
                  tooltip: t.notebookOverviewAgain,
                  size: 17,
                  onPressed:
                      session.describing || notebook.selectedSources.isEmpty
                      ? null
                      : () => session.describe(ai),
                ),
            ],
          ),
        ] else if (ai != null && !session.describing)
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.tonalIcon(
                onPressed: notebook.selectedSources.isEmpty
                    ? null
                    : () => session.describe(ai),
                icon: const Icon(Icons.auto_awesome_rounded, size: 17),
                label: Text(t.notebookOverviewCreate),
              ),
              Text(
                t.notebookOverviewHint,
                style: TextStyle(color: luma.textSecondary, fontSize: 12.5),
              ),
            ],
          ),
        if (session.describing)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: _Busy(label: t.notebookThinking),
          ),
        if (ai != null && notebook.messages.isEmpty) ...[
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final question in questions)
                _QuestionChip(
                  text: question,
                  onTap: _canAsk ? () => _ask(question) : null,
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _composer(L t) {
    final luma = context.luma;
    final notebook = widget.notebook;
    if (widget.ai == null) {
      return Padding(
        padding: const EdgeInsets.all(14),
        child: Text(
          t.notebookAiOff,
          textAlign: TextAlign.center,
          style: TextStyle(color: luma.textSecondary, fontSize: 12.5),
        ),
      );
    }
    final selected = notebook.selectedSources.length;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: luma.border)),
      ),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: CallbackShortcuts(
                      bindings: {
                        const SingleActivator(LogicalKeyboardKey.enter): _send,
                        const SingleActivator(LogicalKeyboardKey.numpadEnter):
                            _send,
                      },
                      child: TextField(
                        controller: widget.input,
                        enabled: notebook.sources.isNotEmpty,
                        minLines: 1,
                        maxLines: 6,
                        keyboardType: TextInputType.multiline,
                        textInputAction: TextInputAction.newline,
                        style: TextStyle(color: luma.textPrimary, fontSize: 14),
                        decoration: InputDecoration(
                          hintText: selected == 0 && notebook.sources.isNotEmpty
                              ? t.notebookAskNoSources
                              : t.notebookAskHint,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: t.commonSend,
                    onPressed: _canAsk ? _send : null,
                    color: luma.onAccent,
                    icon: const Icon(Icons.arrow_upward_rounded, size: 19),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${t.notebookSourceCount(selected)} · ${t.notesAiLimitHint}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: luma.textMuted, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Icon buttons under a text, pulled out so the first icon lines up with it.
class _Actions extends StatelessWidget {
  const _Actions({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Transform.translate(
    offset: Offset(Directionality.of(context) == TextDirection.rtl ? 9 : -9, 0),
    child: Row(mainAxisSize: MainAxisSize.min, children: children),
  );
}

class _Busy extends StatelessWidget {
  const _Busy({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox.square(
          dimension: 13,
          child: CircularProgressIndicator(
            strokeWidth: 1.8,
            color: luma.accent,
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            label,
            style: TextStyle(color: luma.textSecondary, fontSize: 12.5),
          ),
        ),
      ],
    );
  }
}

class _QuestionChip extends StatelessWidget {
  const _QuestionChip({required this.text, required this.onTap});

  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final decor = context.lumaDecor;
    return Material(
      color: luma.background,
      shape: decor.cardShape(
        side: BorderSide(color: luma.border, width: decor.borderWidth),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          child: Text(
            text,
            style: TextStyle(
              color: onTap == null ? luma.textMuted : luma.textPrimary,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
  }
}

class _Question extends StatelessWidget {
  const _Question({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 520),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: luma.accentSubtle,
          borderRadius: context.lumaDecor.cardBorderRadius,
        ),
        child: SelectableText(
          text,
          style: TextStyle(color: luma.textPrimary, fontSize: 14, height: 1.4),
        ),
      ),
    );
  }
}

class _Answer extends StatelessWidget {
  const _Answer({required this.message, required this.onCitation});

  final NotebookMessage message;
  final OpenCitation onCitation;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NotebookText(
          text: message.text,
          citations: message.citations,
          onCitation: onCitation,
        ),
        if (message.partial)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              t.notebookPartial,
              style: TextStyle(color: luma.textMuted, fontSize: 12),
            ),
          ),
        const SizedBox(height: 4),
        _Actions(
          children: [
            NotebookIconButton(
              icon: Icons.copy_rounded,
              tooltip: t.commonCopy,
              size: 16,
              onPressed: () => copyNotebookText(context, message.text),
            ),
            NotebookIconButton(
              icon: Icons.note_add_outlined,
              tooltip: t.notebookSaveNote,
              size: 17,
              onPressed: () => saveNotebookNote(
                context,
                title: '',
                markdown: message.text,
                citations: message.citations,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
