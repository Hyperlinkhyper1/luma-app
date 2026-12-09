import 'package:flutter/widgets.dart';

import 'lan_games_repository.dart';

/// Exposes the LAN games repository down the tree.
///
/// The repository is created in `main.dart` (next to the peer sync
/// controller it registers itself with) rather than by the plugin page, so
/// sessions keep living while the user is elsewhere in the app.
class LanGamesScope extends InheritedNotifier<LanGamesRepository> {
  const LanGamesScope({
    super.key,
    required LanGamesRepository repository,
    required super.child,
  }) : super(notifier: repository);

  static LanGamesRepository of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<LanGamesScope>();
    assert(scope != null, 'LanGamesScope not found in widget tree');
    return scope!.notifier!;
  }
}
