import 'package:flutter/material.dart';

import '../../../../../l10n/app_localizations.dart';
import '../mail_repository.dart';
import '../mail_transport.dart';

/// A sentence for an error from the mail plugin. Server replies are passed
/// through as detail because they are often the only useful clue ("Daily
/// sending limit reached").
String mailErrorText(L t, Object error) => switch (error) {
  MailAuthException() => t.mailErrorAuth,
  MailConnectionException() => t.mailErrorConnection,
  MailServerException(:final detail) => t.mailErrorServer(
    (detail ?? '').trim().isEmpty ? '—' : detail!.trim(),
  ),
  MailLockedException() => t.mailLockedSubtitle,
  _ => t.mailErrorServer('$error'),
};

void showMailError(BuildContext context, Object error) {
  ScaffoldMessenger.maybeOf(
    context,
  )?.showSnackBar(SnackBar(content: Text(mailErrorText(L.of(context), error))));
}
