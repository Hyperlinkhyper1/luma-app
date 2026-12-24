import 'package:flutter/material.dart';

import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../logic/review.dart';

extension GradeStyle on MoveGrade {
  String label(L t) => switch (this) {
    MoveGrade.great => t.chessGradeGreat,
    MoveGrade.best => t.chessGradeBest,
    MoveGrade.excellent => t.chessGradeExcellent,
    MoveGrade.good => t.chessGradeGood,
    MoveGrade.forced => t.chessGradeForced,
    MoveGrade.inaccuracy => t.chessGradeInaccuracy,
    MoveGrade.mistake => t.chessGradeMistake,
    MoveGrade.blunder => t.chessGradeBlunder,
  };

  Color color(LumaPalette luma) => switch (this) {
    MoveGrade.great => luma.accent,
    MoveGrade.best || MoveGrade.excellent => luma.success,
    MoveGrade.good || MoveGrade.forced => luma.textMuted,
    MoveGrade.inaccuracy => luma.warning,
    MoveGrade.mistake => Color.lerp(luma.warning, luma.danger, 0.5)!,
    MoveGrade.blunder => luma.danger,
  };

  /// The sign chess books put behind such a move.
  String get sign => switch (this) {
    MoveGrade.great => '!',
    MoveGrade.inaccuracy => '?!',
    MoveGrade.mistake => '?',
    MoveGrade.blunder => '??',
    _ => '',
  };

  bool get isError => index >= MoveGrade.inaccuracy.index;
}
