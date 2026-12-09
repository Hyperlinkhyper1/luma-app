import 'package:flutter/widgets.dart';

import 'data/plant_care_repository.dart';

class PlantCareScope extends InheritedWidget {
  const PlantCareScope({
    super.key,
    required this.repository,
    required super.child,
  });

  final PlantCareRepository repository;

  static PlantCareRepository of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PlantCareScope>()!.repository;

  @override
  bool updateShouldNotify(PlantCareScope oldWidget) =>
      oldWidget.repository != repository;
}
