import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../../l10n/app_localizations.dart';

/// A dialog with a spinner and one line of text, up for as long as a step
/// takes. The player can only close it when there is something to cancel.
class BusyDialog {
  BusyDialog._(this._navigator, this.status);

  static BusyDialog show(BuildContext context, String text) {
    final dialog = BusyDialog._(
      Navigator.of(context, rootNavigator: true),
      ValueNotifier(text),
    );
    unawaited(
      dialog._navigator.push(
        dialog._route = DialogRoute<void>(
          context: context,
          barrierDismissible: false,
          builder: dialog._build,
        ),
      ),
    );
    return dialog;
  }

  final NavigatorState _navigator;
  final ValueNotifier<String> status;
  late final DialogRoute<void> _route;

  /// Shows a Cancel button.
  final canCancel = ValueNotifier(false);
  bool cancelled = false;

  void close() {
    if (_route.isActive) _navigator.removeRoute(_route);
  }

  Widget _build(BuildContext context) => PopScope(
    canPop: false,
    child: ValueListenableBuilder(
      valueListenable: canCancel,
      builder: (context, canCancel, _) => AlertDialog(
        content: Row(
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: ValueListenableBuilder(
                valueListenable: status,
                builder: (_, text, _) => Text(text),
              ),
            ),
          ],
        ),
        actions: [
          if (canCancel)
            TextButton(
              onPressed: () => cancelled = true,
              child: Text(L.of(context).commonCancel),
            ),
        ],
      ),
    ),
  );
}
