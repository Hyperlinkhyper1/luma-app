import 'package:flutter/widgets.dart';

import 'logic/heirloom_game.dart';

/// Exposes the shared [HeirloomGame], so a download goes on when its page is
/// closed.
class HeirloomIslandScope extends InheritedNotifier<HeirloomGame> {
  const HeirloomIslandScope({
    super.key,
    required HeirloomGame game,
    required super.child,
  }) : super(notifier: game);

  static HeirloomGame of(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<HeirloomIslandScope>();
    assert(scope != null, 'HeirloomIslandScope was not found in the tree');
    return scope!.notifier!;
  }
}
