import 'package:flutter/widgets.dart';

import 'alerts_112_repository.dart';

class Alerts112Scope extends InheritedWidget {
  const Alerts112Scope({
    super.key,
    required this.repository,
    required super.child,
  });

  final Alerts112Repository repository;

  static Alerts112Repository of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<Alerts112Scope>()!.repository;

  @override
  bool updateShouldNotify(Alerts112Scope oldWidget) =>
      oldWidget.repository != repository;
}
