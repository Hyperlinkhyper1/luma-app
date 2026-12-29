import 'package:flutter/widgets.dart';

import 'storymaker_repository.dart';

class StorymakerScope extends InheritedWidget {
  const StorymakerScope({
    super.key,
    required this.repository,
    required super.child,
  });

  final StorymakerRepository repository;

  static StorymakerRepository of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<StorymakerScope>();
    assert(scope != null, 'StorymakerScope was not found in the widget tree');
    return scope!.repository;
  }

  @override
  bool updateShouldNotify(StorymakerScope oldWidget) =>
      oldWidget.repository != repository;
}
