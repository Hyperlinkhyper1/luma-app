import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/mail_database.dart';
import '../mail_models.dart';
import '../mail_repository.dart';
import '../mail_scope.dart';
import '../mail_transport.dart';
import 'mail_errors.dart';
import 'mail_microsoft_dialog.dart';
import 'mail_page.dart';

/// The provider buttons above the form. Picking one overrides what the
/// address suggests, which is how a Google Workspace or Microsoft 365
/// address on a company domain gets the right servers.
enum _ProviderChoice { gmail, outlook, other }

/// Adds an account. Nothing is saved until the provider has accepted the
/// login, so a typo never leaves a half-made account behind.
class MailSignInView extends StatefulWidget {
  const MailSignInView({
    super.key,
    required this.onAdded,
    this.onCancel,
    this.provider,
  });

  final ValueChanged<MailAccount> onAdded;
  final VoidCallback? onCancel;

  /// Picked from the start: Gmail, Outlook or, when null, whatever the
  /// address suggests.
  final MailProviderPreset? provider;

  @override
  State<MailSignInView> createState() => _MailSignInViewState();
}

class _MailSignInViewState extends State<MailSignInView> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _username = TextEditingController();
  final _imapHost = TextEditingController();
  final _imapPort = TextEditingController(text: '993');
  final _smtpHost = TextEditingController();
  final _smtpPort = TextEditingController(text: '465');
  bool _remember = true;
  bool _advanced = false;
  bool _busy = false;
  bool _obscure = true;
  Object? _error;

  /// Server fields the user typed into themselves; a new address must not
  /// overwrite those.
  bool _serversEdited = false;
  bool _usernameEdited = false;
  MailProviderPreset? _preset;
  _ProviderChoice? _choice;

  /// The preset in force: the one picked, else the one the address implies.
  MailProviderPreset? get _effective => switch (_choice) {
    _ProviderChoice.gmail => MailProviderPreset.gmail,
    _ProviderChoice.outlook => MailProviderPreset.outlook,
    _ProviderChoice.other => null,
    null => _preset,
  };

  _ProviderChoice get _shownChoice =>
      _choice ??
      (identical(_preset, MailProviderPreset.gmail)
          ? _ProviderChoice.gmail
          : identical(_preset, MailProviderPreset.outlook)
          ? _ProviderChoice.outlook
          : _ProviderChoice.other);

  bool get _usesMicrosoft => _effective?.auth == MailAuthKind.microsoft;

  bool get _usesGmail => identical(_effective, MailProviderPreset.gmail);

  @override
  void initState() {
    super.initState();
    if (identical(widget.provider, MailProviderPreset.gmail)) {
      _choice = _ProviderChoice.gmail;
    } else if (identical(widget.provider, MailProviderPreset.outlook)) {
      _choice = _ProviderChoice.outlook;
    }
    _applyServers();
    _email.addListener(_fillFromEmail);
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _email,
      _password,
      _username,
      _imapHost,
      _imapPort,
      _smtpHost,
      _smtpPort,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _fillFromEmail() {
    final email = _email.text.trim();
    final preset = MailProviderPreset.forEmail(email);
    if (!_usernameEdited) _username.text = email;
    if (preset != _preset) setState(() => _preset = preset);
    _applyServers();
  }

  void _choose(_ProviderChoice choice) {
    setState(() {
      _choice = choice;
      _serversEdited = false;
      _error = null;
    });
    _applyServers();
  }

  void _applyServers() {
    final email = _email.text.trim();
    final preset = _effective;
    if (!_serversEdited) {
      if (preset != null) {
        _imapHost.text = preset.imapHost;
        _imapPort.text = '${preset.imapPort}';
        _smtpHost.text = preset.smtpHost;
        _smtpPort.text = '${preset.smtpPort}';
      } else if (email.contains('@')) {
        final guess = MailProviderPreset.guessHosts(email);
        _imapHost.text = guess.imap;
        _imapPort.text = '993';
        _smtpHost.text = guess.smtp;
        _smtpPort.text = '465';
      }
    }
  }

  Future<void> _signInWithMicrosoft() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() => _error = null);
    final account = await showMicrosoftSignIn(
      context,
      email: _email.text.trim(),
      displayName: _name.text.trim(),
      remember: _remember,
    );
    if (account != null && mounted) widget.onAdded(account);
  }

  Future<void> _submit() async {
    if (_usesMicrosoft) return _signInWithMicrosoft();
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final repo = MailScope.of(context);
    final email = _email.text.trim();
    try {
      final account = await repo.addAccount(
        MailServerSettings(
          displayName: _name.text.trim(),
          email: email,
          username: _username.text.trim().isEmpty
              ? email
              : _username.text.trim(),
          imapHost: _imapHost.text.trim(),
          imapPort: int.parse(_imapPort.text.trim()),
          smtpHost: _smtpHost.text.trim(),
          smtpPort: int.parse(_smtpPort.text.trim()),
          providerSavesSent: _effective?.savesSent ?? false,
        ),
        // Google shows app passwords in groups of four; the spaces are not
        // part of the password.
        _usesGmail
            ? _password.text.replaceAll(RegExp(r'\s'), '')
            : _password.text,
        remember: _remember,
      );
      if (!mounted) return;
      widget.onAdded(account);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        if (e is MailConnectionException) _advanced = true;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _required(String? value) =>
      (value ?? '').trim().isEmpty ? L.of(context).mailErrorRequired : null;

  String? _port(String? value) {
    final port = int.tryParse((value ?? '').trim());
    return port == null || port < 1 || port > 65535
        ? L.of(context).mailErrorRequired
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final preset = _effective;
    final microsoft = _usesMicrosoft;
    final microsoftReady = MailScope.of(context).microsoft.isConfigured;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: LumaCard(
            child: Form(
              key: _form,
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        LumaIconBadge(
                          icon: Icons.mail_lock_outlined,
                          color: luma.accent,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            t.mailSignInTitle,
                            style: TextStyle(
                              color: luma.textPrimary,
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (widget.onCancel != null)
                          IconButton(
                            tooltip: t.mailCancel,
                            onPressed: widget.onCancel,
                            icon: const Icon(Icons.close_rounded),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      t.mailSignInSubtitle,
                      style: TextStyle(color: luma.textSecondary, height: 1.4),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final (choice, label) in [
                          (_ProviderChoice.gmail, 'Gmail'),
                          (_ProviderChoice.outlook, 'Outlook'),
                          (_ProviderChoice.other, t.mailProviderOther),
                        ])
                          ChoiceChip(
                            key: ValueKey('mail-provider-${choice.name}'),
                            label: Text(label),
                            selected: _shownChoice == choice,
                            onSelected: (_) => _choose(choice),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _name,
                      decoration: InputDecoration(labelText: t.mailDisplayName),
                      autofillHints: const [AutofillHints.name],
                      textInputAction: TextInputAction.next,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      key: const ValueKey('mail-email'),
                      controller: _email,
                      decoration: InputDecoration(labelText: t.mailEmail),
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      textInputAction: TextInputAction.next,
                      validator: (v) => isPlausibleEmail((v ?? '').trim())
                          ? null
                          : t.mailErrorInvalidEmail,
                    ),
                    if (microsoft) ...[
                      const SizedBox(height: 12),
                      _InfoBox(
                        icon: Icons.verified_user_outlined,
                        text: t.mailMicrosoftHint,
                      ),
                      if (!microsoftReady) ...[
                        const SizedBox(height: 8),
                        _ErrorBox(text: t.mailMicrosoftNotConfigured),
                      ],
                    ] else ...[
                      const SizedBox(height: 12),
                      TextFormField(
                        key: const ValueKey('mail-password'),
                        controller: _password,
                        obscureText: _obscure,
                        autofillHints: const [AutofillHints.password],
                        decoration: InputDecoration(
                          labelText: t.mailPassword,
                          suffixIcon: IconButton(
                            onPressed: () =>
                                setState(() => _obscure = !_obscure),
                            icon: Icon(
                              _obscure
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                        validator: (v) =>
                            (v ?? '').isEmpty ? t.mailErrorRequired : null,
                        onFieldSubmitted: (_) => _submit(),
                      ),
                      if (preset != null && preset.appPasswordUrl != null) ...[
                        const SizedBox(height: 8),
                        _AppPasswordHint(preset: preset),
                      ],
                    ],
                    const SizedBox(height: 6),
                    _RememberToggle(
                      value: _remember,
                      onChanged: (v) => setState(() => _remember = v),
                      hint: t.mailRememberHint,
                    ),
                    if (!microsoft)
                      InkWell(
                        onTap: () => setState(() => _advanced = !_advanced),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            children: [
                              Icon(
                                _advanced
                                    ? Icons.expand_less_rounded
                                    : Icons.expand_more_rounded,
                                color: luma.textSecondary,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                t.mailAdvanced,
                                style: TextStyle(color: luma.textSecondary),
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (_advanced && !microsoft) ..._advancedFields(t),
                    if (_error != null) ...[
                      const SizedBox(height: 8),
                      _ErrorBox(text: mailErrorText(t, _error!)),
                    ],
                    const SizedBox(height: 14),
                    LumaPrimaryButton(
                      label: _busy
                          ? t.mailSigningIn
                          : microsoft
                          ? t.mailSignInMicrosoft
                          : t.mailSignIn,
                      icon: Icons.login_rounded,
                      loading: _busy,
                      expand: true,
                      onTap: _busy || (microsoft && !microsoftReady)
                          ? null
                          : _submit,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Icon(
                          Icons.shield_outlined,
                          size: 14,
                          color: luma.textMuted,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            t.mailDirectNote,
                            style: TextStyle(
                              color: luma.textMuted,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _advancedFields(L t) {
    void edited() => _serversEdited = true;
    Widget hostPort(
      String label,
      TextEditingController host,
      TextEditingController port,
    ) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: TextFormField(
              controller: host,
              decoration: InputDecoration(labelText: label),
              validator: _required,
              onChanged: (_) => edited(),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 90,
            child: TextFormField(
              controller: port,
              decoration: InputDecoration(labelText: t.mailPort),
              keyboardType: TextInputType.number,
              validator: _port,
              onChanged: (_) => edited(),
            ),
          ),
        ],
      ),
    );
    return [
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          controller: _username,
          decoration: InputDecoration(labelText: t.mailUsername),
          onChanged: (_) => _usernameEdited = true,
        ),
      ),
      hostPort(t.mailImapServer, _imapHost, _imapPort),
      hostPort(t.mailSmtpServer, _smtpHost, _smtpPort),
      Text(
        t.mailEncryptedOnly,
        style: TextStyle(color: context.luma.textMuted, fontSize: 12),
      ),
    ];
  }
}

class _AppPasswordHint extends StatelessWidget {
  const _AppPasswordHint({required this.preset});
  final MailProviderPreset preset;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: luma.accentSubtle,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(Icons.key_rounded, size: 18, color: luma.accent),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  identical(preset, MailProviderPreset.gmail)
                      ? t.mailGmailAppPasswordSteps
                      : t.mailAppPasswordHint(preset.name),
                  style: TextStyle(color: luma.textPrimary, fontSize: 13),
                ),
                const SizedBox(height: 4),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton(
                    onPressed: () => launchUrl(
                      Uri.parse(preset.appPasswordUrl!),
                      mode: LaunchMode.externalApplication,
                    ),
                    child: Text(t.mailCreateAppPassword),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RememberToggle extends StatelessWidget {
  const _RememberToggle({
    required this.value,
    required this.onChanged,
    this.hint,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Checkbox(value: value, onChanged: (v) => onChanged(v ?? false)),
            const SizedBox(width: 4),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.mailRemember,
                      style: TextStyle(color: luma.textPrimary),
                    ),
                    if (hint != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        hint!,
                        style: TextStyle(color: luma.textMuted, fontSize: 12),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoBox extends StatelessWidget {
  const _InfoBox({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: luma.accentSubtle,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: luma.accent),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: luma.textPrimary, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: luma.danger.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: luma.danger.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline_rounded, size: 18, color: luma.danger),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: TextStyle(color: luma.textPrimary)),
          ),
        ],
      ),
    );
  }
}

/// Shown for an account this device knows but whose provider has not
/// accepted a login during this run. The cached mail stays out of sight.
class MailUnlockView extends StatefulWidget {
  const MailUnlockView({
    super.key,
    required this.account,
    required this.switcher,
  });

  final MailAccount account;
  final Widget switcher;

  @override
  State<MailUnlockView> createState() => _MailUnlockViewState();
}

class _MailUnlockViewState extends State<MailUnlockView> {
  final _password = TextEditingController();
  bool _remember = true;
  bool _obscure = true;
  bool _busy = false;
  bool? _hasSaved;
  Object? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hasSaved == null) {
      _hasSaved = false;
      MailScope.of(context).hasRememberedPassword(widget.account.id).then((v) {
        if (mounted) setState(() => _hasSaved = v);
      });
    }
  }

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _unlock() async {
    if (_password.text.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await MailScope.of(
        context,
      ).unlock(widget.account.id, _password.text, remember: _remember);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _unlockWithMicrosoft() async {
    setState(() => _error = null);
    await showMicrosoftSignIn(
      context,
      email: widget.account.email,
      displayName: widget.account.displayName,
      remember: _remember,
    );
  }

  Future<void> _retrySaved() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final repo = MailScope.of(context);
    try {
      final saved = await repo.hasRememberedPassword(widget.account.id);
      if (!saved) return;
      await repo.retryRemembered(widget.account.id);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final repo = MailScope.of(context);
    final state = repo.stateOf(widget.account.id);
    final error = _error ?? repo.lastErrorOf(widget.account.id);
    final offline = error is MailConnectionException && (_hasSaved ?? false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 10, 8, 0),
          child: Align(alignment: Alignment.centerLeft, child: widget.switcher),
        ),
        Expanded(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: LumaCard(
                  child: state == MailLockState.signingIn
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 24),
                          child: Column(
                            children: [
                              const SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.4,
                                ),
                              ),
                              const SizedBox(height: 14),
                              Text(
                                t.mailSigningIn,
                                style: TextStyle(color: luma.textSecondary),
                              ),
                            ],
                          ),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                LumaIconBadge(
                                  icon: Icons.lock_outline_rounded,
                                  color: luma.accent,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    t.mailLockedTitle(widget.account.email),
                                    style: TextStyle(
                                      color: luma.textPrimary,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              offline
                                  ? t.mailLockedOffline
                                  : t.mailLockedSubtitle,
                              style: TextStyle(
                                color: luma.textSecondary,
                                height: 1.4,
                              ),
                            ),
                            if (offline) ...[
                              const SizedBox(height: 14),
                              LumaPrimaryButton(
                                label: t.mailTryAgain,
                                icon: Icons.refresh_rounded,
                                loading: _busy,
                                expand: true,
                                onTap: _busy ? null : _retrySaved,
                              ),
                            ] else if (widget.account.authKind ==
                                MailAuthKind.microsoft.name) ...[
                              const SizedBox(height: 12),
                              _RememberToggle(
                                value: _remember,
                                onChanged: (v) => setState(() => _remember = v),
                              ),
                              if (error != null) ...[
                                _ErrorBox(text: mailErrorText(t, error)),
                                const SizedBox(height: 10),
                              ],
                              LumaPrimaryButton(
                                label: t.mailSignInMicrosoft,
                                icon: Icons.login_rounded,
                                expand: true,
                                onTap: repo.microsoft.isConfigured
                                    ? _unlockWithMicrosoft
                                    : null,
                              ),
                            ] else ...[
                              const SizedBox(height: 16),
                              TextField(
                                key: const ValueKey('mail-unlock-password'),
                                controller: _password,
                                obscureText: _obscure,
                                autofocus: true,
                                decoration: InputDecoration(
                                  labelText: t.mailPassword,
                                  suffixIcon: IconButton(
                                    onPressed: () =>
                                        setState(() => _obscure = !_obscure),
                                    icon: Icon(
                                      _obscure
                                          ? Icons.visibility_outlined
                                          : Icons.visibility_off_outlined,
                                    ),
                                  ),
                                ),
                                onSubmitted: (_) => _unlock(),
                              ),
                              _RememberToggle(
                                value: _remember,
                                onChanged: (v) => setState(() => _remember = v),
                              ),
                              if (error != null) ...[
                                _ErrorBox(text: mailErrorText(t, error)),
                                const SizedBox(height: 10),
                              ],
                              LumaPrimaryButton(
                                label: _busy ? t.mailSigningIn : t.mailSignIn,
                                icon: Icons.login_rounded,
                                loading: _busy,
                                expand: true,
                                onTap: _busy ? null : _unlock,
                              ),
                            ],
                            const SizedBox(height: 8),
                            TextButton(
                              onPressed: () async {
                                if (await confirmRemoveAccount(
                                  context,
                                  widget.account,
                                )) {
                                  await repo.removeAccount(widget.account.id);
                                }
                              },
                              child: Text(t.mailRemoveAccount),
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
