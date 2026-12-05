import 'package:flutter/widgets.dart';

import 'mail_repository.dart';

/// Exposes the [MailRepository] and rebuilds dependents when an account is
/// locked or unlocked.
class MailScope extends InheritedNotifier<MailRepository> {
  const MailScope({
    super.key,
    required MailRepository repository,
    required super.child,
  }) : super(notifier: repository);

  static MailRepository of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<MailScope>();
    assert(scope != null, 'MailScope was not found in the widget tree');
    return scope!.notifier!;
  }
}
