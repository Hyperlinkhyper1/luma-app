import 'package:flutter/widgets.dart';

import 'lumina_repository.dart';

/// Exposes the app-wide [LuminaRepository]. Widgets that look at it rebuild
/// when the balance or what is owned changes.
class LuminaScope extends InheritedNotifier<LuminaRepository> {
  const LuminaScope({
    super.key,
    required LuminaRepository repository,
    required super.child,
  }) : super(notifier: repository);

  /// Null where no scope is above [context], such as in a widget test.
  static LuminaRepository? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LuminaScope>()?.notifier;

  /// Like [maybeOf], without rebuilding on changes.
  static LuminaRepository? read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<LuminaScope>()?.notifier;
}
