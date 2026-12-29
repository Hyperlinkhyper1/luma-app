import 'package:flutter/widgets.dart';

import 'desktop/homescreen_feed.dart';
import 'homescreen_repository.dart';

/// Exposes the shared [HomescreenRepository] to the widget tree.
class HomescreenScope extends InheritedNotifier<HomescreenRepository> {
  const HomescreenScope({
    super.key,
    required HomescreenRepository repository,
    required this.feed,
    required super.child,
  }) : super(notifier: repository);

  /// What widgets show that changes by itself.
  final HomescreenFeed feed;

  static HomescreenRepository of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<HomescreenScope>();
    assert(scope != null, 'HomescreenScope was not found in the widget tree');
    return scope!.notifier!;
  }

  static HomescreenFeed feedOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<HomescreenScope>()!.feed;
}
