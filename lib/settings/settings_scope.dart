import 'package:flutter/widgets.dart';

import '../finance/logic/money.dart';
import 'settings_controller.dart';

/// Provides the app-wide [SettingsController] to the widget tree and rebuilds
/// dependents whenever a preference changes.
class SettingsScope extends InheritedNotifier<SettingsController> {
  const SettingsScope({
    super.key,
    required SettingsController controller,
    required super.child,
  }) : super(notifier: controller);

  static SettingsController of(BuildContext context) {
    final controller = maybeOf(context);
    assert(
      controller != null,
      'SettingsScope was not found in the widget tree',
    );
    return controller!;
  }

  static SettingsController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SettingsScope>()?.notifier;
}

extension FinanceMoneyContext on BuildContext {
  FinanceMoney get financeMoney =>
      SettingsScope.maybeOf(this)?.financeMoney ?? const FinanceMoney();
}
