import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/luma_theme.dart';
import 'note_page_setup.dart';

/// The name Word gives [size]: ISO sizes keep their code, the North
/// American ones are translated.
String notePaperName(L t, NotePaperSize size) => switch (size) {
  NotePaperSize.a3 => 'A3',
  NotePaperSize.a4 => 'A4',
  NotePaperSize.a5 => 'A5',
  NotePaperSize.b5 => 'B5',
  NotePaperSize.letter => t.notesPaperLetter,
  NotePaperSize.legal => t.notesPaperLegal,
  NotePaperSize.tabloid => t.notesPaperTabloid,
  NotePaperSize.executive => t.notesPaperExecutive,
};

String noteMarginsName(L t, NoteMargins margins) => switch (margins) {
  NoteMargins.normal => t.notesMarginsNormal,
  NoteMargins.narrow => t.notesMarginsNarrow,
  NoteMargins.moderate => t.notesMarginsModerate,
  NoteMargins.wide => t.notesMarginsWide,
};

/// Asks which paper a new note goes on. Returns null when cancelled.
Future<NotePageSetup?> showNotePageDialog(
  BuildContext context, {
  NotePageSetup initial = const NotePageSetup(),
}) => showDialog<NotePageSetup>(
  context: context,
  builder: (_) => NotePageDialog(initial: initial),
);

class NotePageDialog extends StatefulWidget {
  const NotePageDialog({super.key, required this.initial});

  final NotePageSetup initial;

  @override
  State<NotePageDialog> createState() => _NotePageDialogState();
}

class _NotePageDialogState extends State<NotePageDialog> {
  late NotePageSetup _setup = widget.initial;

  NotePaperSize? _lastTapped;
  DateTime _lastTapAt = DateTime(0);

  void _create() => Navigator.of(context).pop(_setup);

  /// Picks [size] at once; a second click on it within a moment creates the
  /// note. (A GestureDetector double-tap would hold every single tap back.)
  void _tap(NotePaperSize size) {
    final now = DateTime.now();
    final second =
        _lastTapped == size &&
        now.difference(_lastTapAt) < const Duration(milliseconds: 400);
    _lastTapped = size;
    _lastTapAt = now;
    setState(() => _setup = _setup.copyWith(size: size));
    if (second) _create();
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    return AlertDialog(
      title: Text(t.notesPageDialogTitle),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t.notesPageDialogHint,
                style: TextStyle(color: luma.textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final size in NotePaperSize.values)
                    PaperTile(
                      setup: _setup.copyWith(size: size),
                      name: notePaperName(t, size),
                      selected: _setup.size == size,
                      onTap: () => _tap(size),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              Text(
                t.notesEditorOrientation,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: false,
                    icon: const Icon(Icons.crop_portrait_rounded, size: 18),
                    label: Text(t.notesPagePortrait),
                  ),
                  ButtonSegment(
                    value: true,
                    icon: const Icon(Icons.crop_landscape_rounded, size: 18),
                    label: Text(t.notesPageLandscape),
                  ),
                ],
                selected: {_setup.landscape},
                onSelectionChanged: (value) => setState(
                  () => _setup = _setup.copyWith(landscape: value.first),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(t.commonCancel),
        ),
        FilledButton(onPressed: _create, child: Text(t.notesPageDialogCreate)),
      ],
    );
  }
}

/// One paper size: a sheet drawn to scale against the others, its name and
/// its measurements.
class PaperTile extends StatelessWidget {
  const PaperTile({
    super.key,
    required this.setup,
    required this.name,
    required this.selected,
    required this.onTap,
  });

  final NotePageSetup setup;
  final String name;
  final bool selected;
  final VoidCallback onTap;

  /// Every sheet is drawn at this many pixels per millimetre, so the largest
  /// (Tabloid) just fits the tile and A5 looks as small as it is.
  static const double _scale = 64 / 431.8;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Semantics(
      button: true,
      selected: selected,
      label: '$name, ${setup.dimensions}',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: 116,
            padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
            decoration: BoxDecoration(
              color: selected ? luma.accentSubtle : luma.background,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: selected ? luma.accent : luma.border,
                width: selected ? 1.5 : 1,
              ),
            ),
            child: Column(
              children: [
                SizedBox(
                  height: 66,
                  child: Center(
                    child: Container(
                      width: setup.widthMm * _scale,
                      height: setup.heightMm * _scale,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF7F7F9),
                        borderRadius: BorderRadius.circular(2),
                        border: Border.all(
                          color: selected
                              ? luma.accent
                              : luma.textMuted.withValues(alpha: 0.5),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? luma.accent : luma.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  setup.dimensions,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: luma.textMuted, fontSize: 11),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
