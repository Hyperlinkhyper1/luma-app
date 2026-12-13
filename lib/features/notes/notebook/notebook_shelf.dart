import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../theme/luma_theme.dart';
import '../note_colors.dart';
import 'notebook_models.dart';
import 'notebook_studio_panel.dart' show notebookTimeAgo;
import 'notebook_widgets.dart';

/// The notebooks on the notes board: one row of them above the notes, with
/// the rest behind "Show more".
class NotebookShelf extends StatefulWidget {
  const NotebookShelf({
    super.key,
    required this.notebooks,
    required this.columns,
    required this.cardWidth,
    required this.gap,
    required this.onOpen,
    required this.onCover,
    required this.onDelete,
  });

  final List<Notebook> notebooks;
  final int columns;
  final double cardWidth;
  final double gap;
  final ValueChanged<Notebook> onOpen;
  final ValueChanged<Notebook> onCover;
  final ValueChanged<Notebook> onDelete;

  @override
  State<NotebookShelf> createState() => _NotebookShelfState();
}

class _NotebookShelfState extends State<NotebookShelf> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final notebooks = widget.notebooks;
    final more = notebooks.length > widget.columns;
    final shown = _all ? notebooks : notebooks.take(widget.columns);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: BoardHeading(t.notebookShelf)),
            if (more)
              TextButton(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () => setState(() => _all = !_all),
                child: Text(_all ? t.commonShowLess : t.commonShowMore),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: widget.gap,
          runSpacing: widget.gap,
          children: [
            for (final notebook in shown)
              SizedBox(
                width: widget.cardWidth,
                child: _NotebookCard(
                  key: ValueKey(notebook.id),
                  notebook: notebook,
                  onOpen: () => widget.onOpen(notebook),
                  onCover: () => widget.onCover(notebook),
                  onDelete: () => widget.onDelete(notebook),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class BoardHeading extends StatelessWidget {
  const BoardHeading(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text,
      style: TextStyle(
        color: context.luma.textSecondary,
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

/// A notebook as a small book: a coloured spine down the side, so it never
/// reads as one more note.
class _NotebookCard extends StatefulWidget {
  const _NotebookCard({
    super.key,
    required this.notebook,
    required this.onOpen,
    required this.onCover,
    required this.onDelete,
  });

  final Notebook notebook;
  final VoidCallback onOpen;
  final VoidCallback onCover;
  final VoidCallback onDelete;

  @override
  State<_NotebookCard> createState() => _NotebookCardState();
}

class _NotebookCardState extends State<_NotebookCard> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final decor = context.lumaDecor;
    final t = L.of(context);
    final notebook = widget.notebook;
    final hue = noteHue(notebook.color) ?? luma.accent;
    final title = notebook.title.trim();
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOutCubic,
      transform: Matrix4.translationValues(0, _hovering ? -3 : 0, 0),
      child: Material(
        color: noteTint(luma, hue, hover: _hovering),
        surfaceTintColor: Colors.transparent,
        shape: decor.cardShape(
          side: BorderSide(
            color: Color.lerp(luma.border, hue, _hovering ? 0.7 : 0.4)!,
            width: decor.borderWidth,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          hoverColor: Colors.transparent,
          onHover: (value) => setState(() => _hovering = value),
          onTap: widget.onOpen,
          child: SizedBox(
            height: 112,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(width: 7, color: hue.withValues(alpha: 0.75)),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 4, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              notebook.iconData,
                              size: 21,
                              color: noteInk(luma, hue),
                            ),
                            const Spacer(),
                            PopupMenuButton<VoidCallback>(
                              tooltip: t.commonMore,
                              icon: const Icon(Icons.more_horiz_rounded),
                              iconColor: luma.textSecondary,
                              iconSize: 18,
                              style: IconButton.styleFrom(
                                minimumSize: const Size.square(32),
                                padding: EdgeInsets.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onSelected: (action) => action(),
                              itemBuilder: (context) => [
                                PopupMenuItem(
                                  value: widget.onCover,
                                  child: Text(t.notebookCover),
                                ),
                                PopupMenuItem(
                                  value: widget.onDelete,
                                  child: Text(
                                    t.commonDelete,
                                    style: TextStyle(color: luma.danger),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        Expanded(
                          child: Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                              title.isEmpty ? t.notebookUntitled : title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: title.isEmpty
                                    ? luma.textSecondary
                                    : luma.textPrimary,
                                fontSize: 14.5,
                                height: 1.2,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        Text(
                          '${t.notebookSourceCount(notebook.sources.length)}'
                          ' · ${notebookTimeAgo(context, notebook.updatedAt)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: luma.textSecondary,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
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

/// Asks before a notebook with anything in it goes, then calls [onDelete].
Future<void> deleteNotebookFromShelf(
  BuildContext context,
  Notebook notebook,
  VoidCallback onDelete,
) async {
  if (await confirmNotebookDelete(context, notebook)) onDelete();
}
