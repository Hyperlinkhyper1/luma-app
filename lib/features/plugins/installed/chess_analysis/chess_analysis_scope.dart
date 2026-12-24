import 'package:flutter/widgets.dart';

import 'chess_analysis_repository.dart';

class ChessAnalysisScope extends InheritedWidget {
  const ChessAnalysisScope({
    super.key,
    required this.repository,
    required super.child,
  });

  final ChessAnalysisRepository repository;

  static ChessAnalysisRepository of(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<ChessAnalysisScope>()!
      .repository;

  @override
  bool updateShouldNotify(ChessAnalysisScope oldWidget) =>
      oldWidget.repository != repository;
}
