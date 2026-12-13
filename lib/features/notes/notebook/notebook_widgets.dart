import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../l10n/app_localizations.dart';
import '../../../theme/luma_theme.dart';
import '../note_colors.dart';
import '../note_document.dart';
import '../note_lines_view.dart';
import '../note_markdown.dart';
import '../notes_repository.dart';
import 'notebook_models.dart';
import 'notebook_passages.dart';

typedef OpenCitation = void Function(NotebookCitation citation);

/// One of the notebook's three panes: a titled card with its own body.
class NotebookPanel extends StatelessWidget {
  const NotebookPanel({
    super.key,
    required this.title,
    required this.child,
    this.leading,
    this.actions = const [],
  });

  final String title;
  final Widget? leading;
  final List<Widget> actions;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final decor = context.lumaDecor;
    return Material(
      color: luma.surface,
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      shape: decor.cardShape(
        side: BorderSide(color: luma.border, width: decor.borderWidth),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: EdgeInsetsDirectional.only(
                start: leading == null ? 16 : 6,
                end: 6,
              ),
              child: Row(
                children: [
                  ?leading,
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: luma.textPrimary,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  ...actions,
                ],
              ),
            ),
          ),
          Divider(height: 1, thickness: 1, color: luma.border),
          Expanded(child: child),
        ],
      ),
    );
  }
}

/// A small icon button for a panel's title bar or an answer's actions.
class NotebookIconButton extends StatelessWidget {
  const NotebookIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.size = 18,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final double size;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    iconSize: size,
    color: context.luma.textSecondary,
    style: IconButton.styleFrom(
      minimumSize: const Size.square(34),
      padding: EdgeInsets.zero,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      shape: context.lumaDecor.buttonShape(),
    ),
    onPressed: onPressed,
    icon: Icon(icon),
  );
}

/// The notebook's icon on its colour.
class NotebookBadge extends StatelessWidget {
  const NotebookBadge({super.key, required this.notebook, this.size = 36});

  final Notebook notebook;
  final double size;

  @override
  Widget build(BuildContext context) =>
      NotebookTile(icon: notebook.iconData, color: notebook.color, size: size);
}

class NotebookTile extends StatelessWidget {
  const NotebookTile({
    super.key,
    required this.icon,
    required this.color,
    this.size = 36,
  });

  final IconData icon;

  /// A key of `kNoteColors`.
  final String color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final hue = noteHue(color) ?? luma.accent;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: ShapeDecoration(
        color: noteInk(luma, hue).withValues(alpha: 0.18),
        shape: context.lumaDecor.buttonShape(),
      ),
      child: Icon(icon, size: size * 0.55, color: noteInk(luma, hue)),
    );
  }
}

/// Markdown whose `[2]`s are buttons that open the passage they rest on.
class NotebookText extends StatelessWidget {
  const NotebookText({
    super.key,
    required this.text,
    this.citations = const [],
    this.onCitation,
    this.fontSize = 14,
  });

  final String text;
  final List<NotebookCitation> citations;
  final OpenCitation? onCitation;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final byNumber = {for (final c in citations) c.number: c};
    return SelectionArea(
      child: NoteLinesView(
        lines: NoteMarkdown.toLines(text),
        fontSize: fontSize,
        lineHeight: 1.5,
        blankHeight: 8,
        reference: byNumber.isEmpty
            ? null
            : (number) => switch (byNumber[number]) {
                null => null,
                final citation => _CitationChip(
                  citation: citation,
                  onTap: onCitation == null
                      ? null
                      : () => onCitation!(citation),
                ),
              },
      ),
    );
  }
}

class _CitationChip extends StatelessWidget {
  const _CitationChip({required this.citation, required this.onTap});

  final NotebookCitation citation;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final quote = citation.quote.replaceAll(RegExp(r'\s+'), ' ');
    return Tooltip(
      constraints: const BoxConstraints(maxWidth: 340),
      waitDuration: const Duration(milliseconds: 250),
      richMessage: TextSpan(
        children: [
          TextSpan(
            text: '${citation.sourceTitle}\n',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          TextSpan(
            text: quote.length > 280 ? '${quote.substring(0, 280)}…' : quote,
          ),
        ],
      ),
      child: Semantics(
        button: true,
        label: '${citation.number}: ${citation.sourceTitle}',
        excludeSemantics: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 1.5),
          child: Material(
            color: luma.accentSubtle,
            borderRadius: BorderRadius.circular(9),
            child: InkWell(
              borderRadius: BorderRadius.circular(9),
              onTap: onTap,
              child: Container(
                constraints: const BoxConstraints(minWidth: 18),
                height: 17,
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: Center(
                  widthFactor: 1,
                  child: Text(
                    '${citation.number}',
                    style: TextStyle(
                      color: luma.accent,
                      fontSize: 10.5,
                      height: 1,
                      fontWeight: FontWeight.w700,
                    ),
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

/// A line of text with an icon for something that went wrong.
class NotebookProblem extends StatelessWidget {
  const NotebookProblem({super.key, required this.message, this.action});

  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      decoration: BoxDecoration(
        color: luma.danger.withValues(alpha: 0.08),
        borderRadius: context.lumaDecor.buttonBorderRadius,
        border: Border.all(color: luma.danger.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Expanded(
            child: SelectableText(
              message,
              style: TextStyle(color: luma.textPrimary, fontSize: 12.5),
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}

/// An icon over a title and a line of help, for a pane with nothing in it.
class NotebookEmpty extends StatelessWidget {
  const NotebookEmpty({
    super.key,
    required this.icon,
    required this.title,
    this.hint,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? hint;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 34, color: luma.textMuted),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: luma.textPrimary,
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (hint != null) ...[
              const SizedBox(height: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 340),
                child: Text(
                  hint!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: luma.textSecondary,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}

/// Puts [markdown] on the notes board as a note of its own. References turn
/// into a plain list of the sources they point at.
Future<void> saveNotebookNote(
  BuildContext context, {
  required String title,
  required String markdown,
  List<NotebookCitation> citations = const [],
}) async {
  final t = L.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final sources = {for (final c in citations) c.sourceTitle};
  final text = [
    NotebookReferences.strip(markdown).trim(),
    if (sources.isNotEmpty)
      '### ${t.notebookSources}\n${[for (final s in sources) '- $s'].join('\n')}',
  ].join('\n\n');
  final rich = NoteDocument.toOps(NoteMarkdown.toLines(text));
  final notes = NotesRepository();
  messenger.showSnackBar(SnackBar(content: Text(t.notebookSavedNote)));
  final note = await notes.create(
    title: title,
    content: NoteDocument.plainText(rich),
  );
  await notes.update(note.id, rich: rich);
}

void copyNotebookText(BuildContext context, String markdown) {
  Clipboard.setData(ClipboardData(text: NotebookReferences.strip(markdown)));
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(L.of(context).commonCopiedToClipboard)),
  );
}

/// The colour and icon a notebook wears on the board.
Future<void> showNotebookCoverDialog(
  BuildContext context, {
  required Notebook notebook,
  required void Function(String icon, String color) onChanged,
}) {
  var icon = notebook.icon;
  var color = notebook.color;
  return showDialog<void>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        final luma = context.luma;
        final t = L.of(context);
        void pick({String? newIcon, String? newColor}) {
          setState(() {
            icon = newIcon ?? icon;
            color = newColor ?? color;
          });
          onChanged(icon, color);
        }

        return AlertDialog(
          title: Text(t.notebookCover),
          content: SizedBox(
            width: 300,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final MapEntry(:key, value: hue)
                        in kNoteColors.entries)
                      Tooltip(
                        message: noteColorName(t, key),
                        child: InkResponse(
                          radius: 18,
                          onTap: () => pick(newColor: key),
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: hue,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: key == color
                                    ? luma.textPrimary
                                    : luma.border,
                                width: key == color ? 2.5 : 1,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final MapEntry(:key, :value) in kNotebookIcons.entries)
                      InkWell(
                        key: ValueKey('notebook-icon-$key'),
                        borderRadius: context.lumaDecor.buttonBorderRadius,
                        onTap: () => pick(newIcon: key),
                        child: key == icon
                            ? NotebookTile(icon: value, color: color, size: 40)
                            : SizedBox.square(
                                dimension: 40,
                                child: Icon(
                                  value,
                                  size: 21,
                                  color: luma.textSecondary,
                                ),
                              ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: Text(t.commonDone),
            ),
          ],
        );
      },
    ),
  );
}

Future<bool> confirmNotebookDelete(
  BuildContext context,
  Notebook notebook,
) async {
  if (notebook.isBlank) return true;
  final t = L.of(context);
  final title = notebook.title.trim();
  return await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(t.notebookDelete),
          content: Text(
            t.notebookDeleteConfirm(title.isEmpty ? t.notebookUntitled : title),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(t.commonCancel),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: context.luma.danger,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: Text(t.commonDelete),
            ),
          ],
        ),
      ) ??
      false;
}
