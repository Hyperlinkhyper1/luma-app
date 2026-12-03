import 'package:flutter/material.dart';

import '../../theme/luma_theme.dart';

/// The paper the notes editor draws its page on.
enum NotePageColor { theme, white, sepia }

/// Print layout shows a page with margins; web layout lets the text run the
/// full width of the editor.
enum NoteLayout { print, web }

/// How the notes board lays out its cards: a masonry of full cards, one wide
/// card per row, or a dense masonry of small cards.
enum NoteBoardView { grid, list, compact }

/// The notes editor's View tab: how the page looks, not what is on it. Kept
/// as a device preference in `SettingsController.noteView`.
@immutable
class NoteViewPrefs {
  const NoteViewPrefs({
    this.page = NotePageColor.theme,
    this.layout = NoteLayout.print,
    this.zoom = 1,
    this.showWordCount = true,
    this.board = NoteBoardView.grid,
  });

  static const zoomSteps = [0.5, 0.75, 0.9, 1.0, 1.1, 1.25, 1.5, 1.75, 2.0];

  final NotePageColor page;
  final NoteLayout layout;
  final double zoom;
  final bool showWordCount;
  final NoteBoardView board;

  factory NoteViewPrefs.fromJson(Map<String, Object?> json) {
    T pick<T extends Enum>(List<T> values, Object? raw, T fallback) =>
        values.where((v) => v.name == raw).firstOrNull ?? fallback;
    final zoom = json['zoom'];
    return NoteViewPrefs(
      page: pick(NotePageColor.values, json['page'], NotePageColor.theme),
      layout: pick(NoteLayout.values, json['layout'], NoteLayout.print),
      zoom: zoom is num
          ? zoom.toDouble().clamp(zoomSteps.first, zoomSteps.last)
          : 1,
      showWordCount: json['wordCount'] != false,
      board: pick(NoteBoardView.values, json['board'], NoteBoardView.grid),
    );
  }

  Map<String, Object?> toJson() => {
    'page': page.name,
    'layout': layout.name,
    'zoom': zoom,
    'wordCount': showWordCount,
    'board': board.name,
  };

  NoteViewPrefs copyWith({
    NotePageColor? page,
    NoteLayout? layout,
    double? zoom,
    bool? showWordCount,
    NoteBoardView? board,
  }) => NoteViewPrefs(
    page: page ?? this.page,
    layout: layout ?? this.layout,
    zoom: zoom ?? this.zoom,
    showWordCount: showWordCount ?? this.showWordCount,
    board: board ?? this.board,
  );

  /// The next zoom step in [direction] (+1 in, -1 out) from the current one.
  double stepZoom(int direction) {
    if (direction > 0) {
      return zoomSteps.firstWhere(
        (z) => z > zoom + 0.001,
        orElse: () => zoomSteps.last,
      );
    }
    return zoomSteps.lastWhere(
      (z) => z < zoom - 0.001,
      orElse: () => zoomSteps.first,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is NoteViewPrefs &&
      other.page == page &&
      other.layout == layout &&
      other.zoom == zoom &&
      other.showWordCount == showWordCount &&
      other.board == board;

  @override
  int get hashCode => Object.hash(page, layout, zoom, showWordCount, board);
}

/// The colours text is drawn in on a given paper. On the theme paper these
/// are the app's own; white and sepia paper get fixed dark ink so a dark
/// theme's light text never ends up on a light page.
@immutable
class NotePagePalette {
  const NotePagePalette({
    required this.paper,
    required this.text,
    required this.secondary,
    required this.muted,
    required this.accent,
    required this.codeBackground,
    required this.border,
  });

  factory NotePagePalette.of(NotePageColor page, LumaPalette luma) =>
      switch (page) {
        NotePageColor.theme => NotePagePalette(
          paper: luma.surface,
          text: luma.textPrimary,
          secondary: luma.textSecondary,
          muted: luma.textMuted,
          accent: luma.accent,
          codeBackground: luma.background,
          border: luma.border,
        ),
        NotePageColor.white => NotePagePalette(
          paper: const Color(0xFFFFFFFF),
          text: const Color(0xFF1F1F23),
          secondary: const Color(0xFF4A4A52),
          muted: const Color(0xFF9A9AA2),
          accent: Color.lerp(luma.accent, Colors.black, 0.25)!,
          codeBackground: const Color(0xFFF3F3F5),
          border: const Color(0xFFDADADF),
        ),
        NotePageColor.sepia => NotePagePalette(
          paper: const Color(0xFFF5EDDA),
          text: const Color(0xFF3B2F22),
          secondary: const Color(0xFF5F4B36),
          muted: const Color(0xFFA08E74),
          accent: const Color(0xFF8A5A2B),
          codeBackground: const Color(0xFFEDE2C8),
          border: const Color(0xFFD9CAA8),
        ),
      };

  final Color paper;
  final Color text;
  final Color secondary;
  final Color muted;
  final Color accent;
  final Color codeBackground;
  final Color border;

  @override
  bool operator ==(Object other) =>
      other is NotePagePalette &&
      other.paper == paper &&
      other.text == text &&
      other.secondary == secondary &&
      other.muted == muted &&
      other.accent == accent &&
      other.codeBackground == codeBackground &&
      other.border == border;

  @override
  int get hashCode => Object.hash(
    paper,
    text,
    secondary,
    muted,
    accent,
    codeBackground,
    border,
  );
}
