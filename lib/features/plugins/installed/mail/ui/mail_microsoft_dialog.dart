import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/mail_database.dart';
import '../mail_models.dart';
import '../mail_scope.dart';
import '../microsoft_mail_auth.dart';
import 'mail_errors.dart';

/// Runs Microsoft sign-in for [email] and adds (or unlocks) the account once
/// Microsoft approves. Returns null when the user gives up.
Future<MailAccount?> showMicrosoftSignIn(
  BuildContext context, {
  required String email,
  required String displayName,
  required bool remember,
}) {
  final repo = MailScope.of(context);
  return showMicrosoftApproval(
    context,
    auth: repo.microsoft,
    onApproved: (tokens) => repo.addAccount(
      MailServerSettings.microsoft(
        displayName: displayName,
        email: tokens.username ?? email,
      ),
      tokens.refreshToken,
      remember: remember,
    ),
  );
}

/// Has the user approve luma with [auth] on Microsoft's own page, then hands
/// the tokens to [onApproved] and returns its result. Null when they give up.
Future<T?> showMicrosoftApproval<T extends Object>(
  BuildContext context, {
  required MicrosoftMailAuth auth,
  required Future<T> Function(MicrosoftMailTokens tokens) onApproved,
  String? explanation,
}) => showDialog<T>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _MicrosoftSignInDialog<T>(
    auth: auth,
    onApproved: onApproved,
    explanation: explanation,
  ),
);

class _MicrosoftSignInDialog<T extends Object> extends StatefulWidget {
  const _MicrosoftSignInDialog({
    required this.auth,
    required this.onApproved,
    this.explanation,
  });

  final MicrosoftMailAuth auth;
  final Future<T> Function(MicrosoftMailTokens tokens) onApproved;
  final String? explanation;

  @override
  State<_MicrosoftSignInDialog<T>> createState() =>
      _MicrosoftSignInDialogState<T>();
}

class _MicrosoftSignInDialogState<T extends Object>
    extends State<_MicrosoftSignInDialog<T>> {
  MicrosoftDeviceCode? _code;
  Object? _error;
  bool _cancelled = false;
  bool _finishing = false;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_run());
    }
  }

  @override
  void dispose() {
    _cancelled = true;
    super.dispose();
  }

  Future<void> _run() async {
    setState(() {
      _error = null;
      _code = null;
      _finishing = false;
    });
    try {
      final code = await widget.auth.requestDeviceCode();
      if (!mounted) return;
      setState(() => _code = code);
      final tokens = await widget.auth.waitForApproval(
        code,
        isCancelled: () => _cancelled,
      );
      if (!mounted) return;
      setState(() => _finishing = true);
      final result = await widget.onApproved(tokens);
      if (mounted) Navigator.of(context).pop(result);
    } on MicrosoftSignInCancelled {
      if (mounted && !_cancelled) {
        setState(() => _error = const MicrosoftSignInCancelled());
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// Only Microsoft's own sign-in pages are opened from here.
  static Uri _signInPage(String raw) {
    final uri = Uri.tryParse(raw);
    final host = uri?.host.toLowerCase() ?? '';
    final trusted =
        uri != null &&
        uri.scheme == 'https' &&
        (host == 'microsoft.com' ||
            host.endsWith('.microsoft.com') ||
            host == 'live.com' ||
            host.endsWith('.live.com'));
    return trusted ? uri : Uri.parse('https://microsoft.com/devicelogin');
  }

  Future<void> _copyAndOpen(MicrosoftDeviceCode code) async {
    await Clipboard.setData(ClipboardData(text: code.userCode));
    await launchUrl(
      _signInPage(code.verificationUri),
      mode: LaunchMode.externalApplication,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final code = _code;
    final error = _error;
    return AlertDialog(
      title: Text(t.mailSignInMicrosoft),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (error != null)
              Text(
                error is MicrosoftSignInCancelled
                    ? t.mailMicrosoftCancelled
                    : mailErrorText(t, error),
                style: TextStyle(color: luma.textPrimary),
              )
            else if (code == null || _finishing)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2.4),
                  ),
                ),
              )
            else ...[
              Text(
                widget.explanation ?? t.mailMicrosoftDialogBody,
                style: TextStyle(color: luma.textSecondary, height: 1.4),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  color: luma.accentSubtle,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: SelectableText(
                  code.userCode,
                  key: const ValueKey('mail-microsoft-code'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 3,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => _copyAndOpen(code),
                icon: const Icon(Icons.open_in_new_rounded, size: 18),
                label: Text(t.mailMicrosoftCopyAndOpen),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      t.mailMicrosoftWaiting,
                      style: TextStyle(color: luma.textMuted, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            _cancelled = true;
            Navigator.of(context).pop();
          },
          child: Text(t.mailCancel),
        ),
        if (error != null)
          FilledButton(onPressed: _run, child: Text(t.mailTryAgain)),
      ],
    );
  }
}
