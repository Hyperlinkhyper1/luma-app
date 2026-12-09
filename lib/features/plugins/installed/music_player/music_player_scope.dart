import 'package:flutter/widgets.dart';

import 'music_player_repository.dart';

/// Provides the app-wide [MusicPlayerRepository] to the widget tree. The
/// repository lives in `main.dart` (like AutoClicker), so playback and
/// the mini-player keep working while the user is in another plugin.
class MusicPlayerScope extends InheritedNotifier<MusicPlayerRepository> {
  const MusicPlayerScope({
    super.key,
    required MusicPlayerRepository repository,
    required super.child,
  }) : super(notifier: repository);

  static MusicPlayerRepository of(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<MusicPlayerScope>();
    assert(scope != null, 'MusicPlayerScope was not found in the widget tree');
    return scope!.notifier!;
  }

  /// Non-listening lookup for the shell, which must not rebuild on every
  /// playback position tick.
  static MusicPlayerRepository? maybeOf(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<MusicPlayerScope>();
    return scope?.notifier;
  }
}
