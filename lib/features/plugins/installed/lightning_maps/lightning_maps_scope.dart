import 'package:flutter/widgets.dart';

import 'lightning_maps_repository.dart';

class LightningMapsScope extends InheritedWidget {
  const LightningMapsScope({
    super.key,
    required this.repository,
    required super.child,
  });

  final LightningMapsRepository repository;

  static LightningMapsRepository of(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<LightningMapsScope>()!
      .repository;

  @override
  bool updateShouldNotify(LightningMapsScope oldWidget) =>
      oldWidget.repository != repository;
}
