import 'package:flutter/widgets.dart';

import 'emergency_info_card_repository.dart';

class EmergencyInfoCardScope extends InheritedWidget {
  const EmergencyInfoCardScope({
    super.key,
    required this.repository,
    required super.child,
  });

  final EmergencyInfoCardRepository repository;

  static EmergencyInfoCardRepository of(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<EmergencyInfoCardScope>()!
      .repository;

  @override
  bool updateShouldNotify(EmergencyInfoCardScope oldWidget) =>
      oldWidget.repository != repository;
}
