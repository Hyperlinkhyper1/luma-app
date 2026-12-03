import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/app_localizations.dart';
import '../../l10n/current_l.dart';
import '../../theme/luma_theme.dart';
import 'note_ai.dart';
import 'note_document.dart';
import 'note_markdown.dart';

/// One message in the editor's AI panel. A user message shows [display] and
/// sends [prompt]; a reply keeps the model's raw [text] for the next turn's
/// history and its parsed [reply] for the panel.
class NoteAiMessage {
  NoteAiMessage.user({required this.display, required this.prompt})
    : fromUser = true,
      text = prompt;

  NoteAiMessage.reply(this.text) : fromUser = false, display = '', prompt = '';

  NoteAiMessage.error(String message)
    : fromUser = false,
      text = '',
      display = message,
      prompt = '';

  final bool fromUser;
  final String display;
  final String prompt;
  final String text;
  bool applied = false;

  bool get isError => !fromUser && text.isEmpty;
  late final NoteAiReply? reply = fromUser || isError
      ? null
      : NoteAiReply.parse(text);
  late final List<NoteLine> lines = reply == null || reply!.content.isEmpty
      ? const []
      : NoteMarkdown.toLines(reply!.content);
}

/// The panel's conversation for one open note. Kept by the editor, so
/// closing and reopening the panel doesn't lose it.
class NoteAiSession extends ChangeNotifier {
  NoteAiSession(this.service, {this.noteId});

  final NoteAiService service;
  final String? noteId;
  final List<NoteAiMessage> messages = [];

  /// The reply as it streams in.
  final ValueNotifier<String> draft = ValueNotifier('');
  bool _busy = false;
  bool get busy => _busy;
  int _generation = 0;

  Future<void> send({
    required String display,
    required String prompt,
    required NoteAiContext note,
  }) async {
    if (_busy || prompt.trim().isEmpty) return;
    final history = [
      for (final m in messages)
        if (!m.isError)
          NoteAiTurn(
            fromUser: m.fromUser,
            text: m.fromUser ? m.prompt : m.text,
          ),
    ];
    messages.add(NoteAiMessage.user(display: display, prompt: prompt));
    _busy = true;
    draft.value = '';
    final generation = ++_generation;
    notifyListeners();
    NoteAiMessage result;
    try {
      final reply = await service.ask(
        request: prompt,
        note: note,
        history: history,
        noteId: noteId,
        onText: (text) {
          if (generation == _generation) draft.value = text;
        },
      );
      result = reply.raw.trim().isEmpty
          ? NoteAiMessage.error(currentL.commonErrorDetail('empty reply'))
          : NoteAiMessage.reply(reply.raw);
    } on NoteAiUnavailable catch (e) {
      result = NoteAiMessage.error(e.message);
    } catch (e) {
      result = NoteAiMessage.error(e.toString());
    }
    if (generation != _generation) return;
    messages.add(result);
    _busy = false;
    draft.value = '';
    notifyListeners();
  }

  void clear() {
    _generation++;
    _busy = false;
    messages.clear();
    draft.value = '';
    notifyListeners();
  }

  void markApplied(NoteAiMessage message) {
    message.applied = true;
    notifyListeners();
  }

  @override
  void dispose() {
    _generation++;
    draft.dispose();
    super.dispose();
  }
}

enum NoteAiApply { insert, replaceNote }

/// The AI side panel of the note editor.
class NoteAiPanel extends StatefulWidget {
  const NoteAiPanel({
    super.key,
    required this.session,
    required this.noteContext,
    required this.selection,
    required this.onApply,
    required this.onClose,
  });

  final NoteAiSession session;

  /// The note as the model should see it right now.
  final NoteAiContext Function() noteContext;

  /// The editor's selected text, empty when nothing is selected.
  final ValueListenable<String> selection;
  final void Function(List<NoteLine> lines, NoteAiApply mode) onApply;
  final VoidCallback onClose;

  @override
  State<NoteAiPanel> createState() => _NoteAiPanelState();
}

class _NoteAiPanelState extends State<NoteAiPanel> {
  final TextEditingController _input = TextEditingController();
  final FocusNode _inputFocus = FocusNode();
  final ScrollController _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_onSession);
    widget.session.draft.addListener(_scrollToEnd);
  }

  @override
  void didUpdateWidget(NoteAiPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session) {
      oldWidget.session.removeListener(_onSession);
      oldWidget.session.draft.removeListener(_scrollToEnd);
      widget.session.addListener(_onSession);
      widget.session.draft.addListener(_scrollToEnd);
    }
  }

  @override
  void dispose() {
    widget.session.removeListener(_onSession);
    widget.session.draft.removeListener(_scrollToEnd);
    _input.dispose();
    _inputFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onSession() {
    if (!mounted) return;
    setState(() {});
    _scrollToEnd();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  void _send([String? display, String? prompt]) {
    final typed = _input.text.trim();
    final shown = display ?? typed;
    final sent = prompt ?? typed;
    if (sent.isEmpty || widget.session.busy) return;
    if (prompt == null) _input.clear();
    widget.session.send(
      display: shown,
      prompt: sent,
      note: widget.noteContext(),
    );
  }

  List<(IconData, String, String)> _actions(L t, bool hasSelection) {
    final target = hasSelection ? 'the selected text' : 'the note';
    return [
      if (!hasSelection)
        (
          Icons.edit_note_rounded,
          t.notesAiActionContinue,
          'Continue writing from where the note ends, in the same style. Return only the new text.',
        ),
      (
        Icons.auto_fix_high_rounded,
        t.notesAiActionImprove,
        'Improve the writing of $target: clearer, better flow, same meaning and language.',
      ),
      (
        Icons.spellcheck_rounded,
        t.notesAiActionFix,
        'Fix spelling, grammar and punctuation in $target. Change nothing else.',
      ),
      (
        Icons.short_text_rounded,
        t.notesAiActionShorter,
        'Make $target shorter and tighter without losing the key points.',
      ),
      (
        Icons.summarize_outlined,
        t.notesAiActionSummarize,
        'Write a short summary of $target as a few bullet points under a "Summary" heading.',
      ),
      (
        Icons.view_agenda_outlined,
        t.notesAiActionFormat,
        'Lay out $target: add clear headings, lists, bold key terms and a table where it fits. Keep all the content.',
      ),
      (
        Icons.table_chart_outlined,
        t.notesAiActionTable,
        'Turn $target into a well-organised Markdown table.',
      ),
      (
        Icons.checklist_rounded,
        t.notesAiActionChecklist,
        'Turn $target into a checklist of concrete action items.',
      ),
      if (!hasSelection)
        (
          Icons.account_tree_outlined,
          t.notesAiActionOutline,
          'Draft a structured outline for this note with headings and bullet points, based on its title and content.',
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final session = widget.session;
    return Material(
      color: luma.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(luma, t),
          Divider(height: 1, thickness: 1, color: luma.border),
          Expanded(
            child: ValueListenableBuilder<String>(
              valueListenable: widget.selection,
              builder: (context, selection, _) => ListView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                children: [
                  if (session.messages.isEmpty) ...[
                    Text(
                      t.notesAiEmpty,
                      style: TextStyle(color: luma.textSecondary, fontSize: 13),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final (icon, label, prompt) in _actions(
                          t,
                          selection.trim().isNotEmpty,
                        ))
                          _ActionChip(
                            icon: icon,
                            label: label,
                            onTap: session.busy
                                ? null
                                : () => _send(label, prompt),
                          ),
                      ],
                    ),
                  ],
                  for (final message in session.messages)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: message.fromUser
                          ? _UserBubble(text: message.display)
                          : _ReplyCard(
                              message: message,
                              hasSelection: selection.trim().isNotEmpty,
                              onApply: (mode) {
                                widget.onApply(message.lines, mode);
                                session.markApplied(message);
                              },
                            ),
                    ),
                  if (session.busy)
                    ValueListenableBuilder<String>(
                      valueListenable: session.draft,
                      builder: (context, draft, _) => _DraftCard(text: draft),
                    ),
                ],
              ),
            ),
          ),
          if (session.messages.isNotEmpty)
            ValueListenableBuilder<String>(
              valueListenable: widget.selection,
              builder: (context, selection, _) => SizedBox(
                height: 38,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    for (final (icon, label, prompt) in _actions(
                      t,
                      selection.trim().isNotEmpty,
                    ))
                      Padding(
                        padding: const EdgeInsets.only(right: 6, bottom: 6),
                        child: _ActionChip(
                          icon: icon,
                          label: label,
                          onTap: session.busy
                              ? null
                              : () => _send(label, prompt),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          _composer(luma, t),
        ],
      ),
    );
  }

  Widget _header(LumaPalette luma, L t) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
    child: Row(
      children: [
        Icon(Icons.auto_awesome_rounded, size: 18, color: luma.accent),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                t.notesAiTitle,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                t.notesAiLimitHint,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: luma.textMuted, fontSize: 11),
              ),
            ],
          ),
        ),
        if (widget.session.messages.isNotEmpty)
          IconButton(
            tooltip: t.notesAiNewChat,
            iconSize: 18,
            color: luma.textSecondary,
            onPressed: widget.session.clear,
            icon: const Icon(Icons.add_comment_outlined),
          ),
        IconButton(
          tooltip: t.commonClose,
          iconSize: 18,
          color: luma.textSecondary,
          onPressed: widget.onClose,
          icon: const Icon(Icons.close_rounded),
        ),
      ],
    ),
  );

  Widget _composer(LumaPalette luma, L t) => Container(
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
    decoration: BoxDecoration(
      border: Border(top: BorderSide(color: luma.border)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ValueListenableBuilder<String>(
          valueListenable: widget.selection,
          builder: (context, selection, _) {
            final text = selection.trim().replaceAll(RegExp(r'\s+'), ' ');
            if (text.isEmpty) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Icon(Icons.text_fields_rounded, size: 14, color: luma.accent),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      t.notesAiSelection(
                        text.length > 60 ? '${text.substring(0, 60)}…' : text,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: luma.textMuted, fontSize: 12),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.enter): _send,
                  const SingleActivator(LogicalKeyboardKey.numpadEnter): _send,
                },
                child: TextField(
                  controller: _input,
                  focusNode: _inputFocus,
                  minLines: 1,
                  maxLines: 6,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.newline,
                  style: TextStyle(color: luma.textPrimary, fontSize: 13),
                  decoration: InputDecoration(
                    hintText: t.notesAiPromptHint,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            IconButton.filled(
              tooltip: t.commonSend,
              onPressed: widget.session.busy ? null : _send,
              icon: widget.session.busy
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: luma.textMuted,
                      ),
                    )
                  : const Icon(Icons.arrow_upward_rounded, size: 18),
            ),
          ],
        ),
      ],
    ),
  );
}

class _ActionChip extends StatelessWidget {
  const _ActionChip({required this.icon, required this.label, this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: luma.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: luma.accent),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: onTap == null ? luma.textMuted : luma.textPrimary,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UserBubble extends StatelessWidget {
  const _UserBubble({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 280),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: luma.accentSubtle,
          borderRadius: BorderRadius.circular(12),
        ),
        child: SelectableText(
          text,
          style: TextStyle(color: luma.textPrimary, fontSize: 13),
        ),
      ),
    );
  }
}

class _DraftCard extends StatelessWidget {
  const _DraftCard({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final reply = NoteAiReply.parse(text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(
                strokeWidth: 1.6,
                color: luma.accent,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              t.notesAiWriting,
              style: TextStyle(color: luma.textMuted, fontSize: 12),
            ),
          ],
        ),
        if (reply.content.isNotEmpty) ...[
          const SizedBox(height: 8),
          _PreviewBox(lines: NoteMarkdown.toLines(reply.content)),
        ],
      ],
    );
  }
}

class _ReplyCard extends StatelessWidget {
  const _ReplyCard({
    required this.message,
    required this.hasSelection,
    required this.onApply,
  });

  final NoteAiMessage message;
  final bool hasSelection;
  final ValueChanged<NoteAiApply> onApply;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    if (message.isError) {
      return Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: luma.danger.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: luma.danger.withValues(alpha: 0.35)),
        ),
        child: SelectableText(
          message.display,
          style: TextStyle(color: luma.danger, fontSize: 12.5),
        ),
      );
    }
    final reply = message.reply!;
    final hasContent = message.lines.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (reply.remark.isNotEmpty) ...[
          SelectableText(
            reply.remark,
            style: TextStyle(color: luma.textPrimary, fontSize: 13),
          ),
          if (hasContent) const SizedBox(height: 8),
        ],
        if (hasContent) ...[
          _PreviewBox(lines: message.lines),
          const SizedBox(height: 6),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _SmallButton(
                icon: hasSelection
                    ? Icons.find_replace_rounded
                    : Icons.playlist_add_rounded,
                label: hasSelection
                    ? t.notesAiReplaceSelection
                    : t.notesAiInsert,
                primary: true,
                onTap: () => onApply(NoteAiApply.insert),
              ),
              _SmallButton(
                icon: Icons.swap_horiz_rounded,
                label: t.notesAiReplaceNote,
                onTap: () => onApply(NoteAiApply.replaceNote),
              ),
              _SmallButton(
                icon: Icons.copy_rounded,
                label: t.commonCopy,
                onTap: () =>
                    Clipboard.setData(ClipboardData(text: reply.content)),
              ),
              if (message.applied)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_rounded, size: 14, color: luma.success),
                      const SizedBox(width: 4),
                      Text(
                        t.notesAiInserted,
                        style: TextStyle(color: luma.success, fontSize: 12),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _SmallButton extends StatelessWidget {
  const _SmallButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.primary = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final fg = primary ? luma.onAccent : luma.textPrimary;
    return Material(
      color: primary ? luma.accent : Colors.transparent,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: primary
              ? null
              : BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: luma.border),
                ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: fg),
              const SizedBox(width: 5),
              Text(label, style: TextStyle(color: fg, fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}

/// A small rendering of note lines, so the reply's layout shows before it
/// goes into the note.
class _PreviewBox extends StatelessWidget {
  const _PreviewBox({required this.lines});
  final List<NoteLine> lines;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final children = <Widget>[];
    final counters = <int, int>{};
    for (final line in lines) {
      if (line.list != 'ordered') counters.clear();
      children.add(_line(luma, line, counters));
    }
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: luma.background,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: luma.border),
      ),
      child: SelectionArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }

  Widget _line(LumaPalette luma, NoteLine line, Map<int, int> counters) {
    final embed = line.embed;
    if (embed != null) {
      final table = embed.type == NoteEmbed.tableType
          ? NoteTable.tryParse(embed.data)
          : null;
      if (table == null) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Table(
            defaultColumnWidth: const IntrinsicColumnWidth(),
            border: TableBorder.all(color: luma.border),
            children: [
              for (var r = 0; r < table.rows.length; r++)
                TableRow(
                  decoration: table.header && r == 0
                      ? BoxDecoration(color: luma.surfaceHover)
                      : null,
                  children: [
                    for (final cell in table.rows[r])
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 3,
                        ),
                        child: Text(
                          cell,
                          style: TextStyle(
                            color: luma.textPrimary,
                            fontSize: 12,
                            fontWeight: table.header && r == 0
                                ? FontWeight.w600
                                : FontWeight.normal,
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      );
    }
    final size = switch (line.header) {
      1 => 18.0,
      2 => 16.0,
      3 => 14.5,
      _ => 13.0,
    };
    final base = TextStyle(
      color: luma.textPrimary,
      fontSize: size,
      height: 1.35,
      fontWeight: line.header > 0 ? FontWeight.w700 : FontWeight.normal,
      fontFamily: line.isCode ? 'monospace' : null,
    );
    final text = Text.rich(
      TextSpan(
        style: base,
        children: [
          for (final span in line.spans)
            TextSpan(
              text: span.text,
              style: TextStyle(
                fontWeight: span.attributes['bold'] == true
                    ? FontWeight.w700
                    : null,
                fontStyle: span.attributes['italic'] == true
                    ? FontStyle.italic
                    : null,
                decoration: span.attributes['strike'] == true
                    ? TextDecoration.lineThrough
                    : span.attributes['link'] != null
                    ? TextDecoration.underline
                    : null,
                color: span.attributes['link'] != null ? luma.accent : null,
                fontFamily: span.attributes['code'] == true
                    ? 'monospace'
                    : null,
                backgroundColor: span.attributes['code'] == true
                    ? luma.surfaceHover
                    : null,
              ),
            ),
        ],
      ),
    );
    Widget? marker;
    if (line.list == 'ordered') {
      counters.removeWhere((k, _) => k > line.indent);
      final n = (counters[line.indent] ?? 0) + 1;
      counters[line.indent] = n;
      marker = Text('$n.', style: base);
    } else if (line.list == 'bullet') {
      marker = Text('•', style: base);
    } else if (line.isChecklist) {
      marker = Icon(
        line.isChecked
            ? Icons.check_box_rounded
            : Icons.check_box_outline_blank_rounded,
        size: 15,
        color: line.isChecked ? luma.accent : luma.textMuted,
      );
    }
    Widget row = marker == null
        ? text
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 20, child: marker),
              Expanded(child: text),
            ],
          );
    if (line.isQuote) {
      row = Container(
        padding: const EdgeInsets.only(left: 8),
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: luma.border, width: 3)),
        ),
        child: row,
      );
    } else if (line.isCode) {
      row = Container(
        color: luma.surfaceHover,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: row,
      );
    }
    return Padding(
      padding: EdgeInsets.only(
        left: 14.0 * line.indent,
        top: line.header > 0 ? 6 : 1,
        bottom: line.header > 0 ? 3 : 1,
      ),
      child: row,
    );
  }
}
