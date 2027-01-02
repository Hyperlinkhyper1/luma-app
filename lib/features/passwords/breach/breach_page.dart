import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/widgets.dart';
import '../../../l10n/app_localizations.dart';
import '../../../security/secure_secret_store.dart';
import '../../../theme/luma_theme.dart';
import '../../plugins/installed/mail/data/mail_database.dart';
import '../../plugins/installed/mail/mail_repository.dart';
import '../../plugins/installed/mail/mail_scope.dart';
import '../../plugins/installed/mail/ui/mail_errors.dart';
import '../../plugins/installed/mail/ui/mail_sign_in.dart';
import '../password_entry_sheet.dart';
import '../password_repository.dart';
import 'breach_lookup.dart';
import 'breach_mail.dart';

/// Checks whether the user's data has leaked: their addresses and passwords
/// against the public lists, and their inbox for warnings companies sent.
/// Nothing is looked up until the user presses a button.
class BreachPage extends StatefulWidget {
  const BreachPage({super.key, required this.records, this.lookup});

  final List<PasswordRecord> records;
  final BreachLookup? lookup;

  @override
  State<BreachPage> createState() => _BreachPageState();
}

class _BreachPageState extends State<BreachPage> {
  late final BreachLookup _lookup = widget.lookup ?? BreachLookup();

  @override
  void dispose() {
    if (widget.lookup == null) _lookup.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _EmailCheck(records: widget.records, lookup: _lookup),
            const SizedBox(height: 16),
            _PasswordCheck(records: widget.records, lookup: _lookup),
            const SizedBox(height: 16),
            _InboxCheck(records: widget.records),
          ],
        ),
      ),
    ),
  );
}

String _problemText(L t, Object error) => switch (error) {
  BreachLookupException(problem: BreachLookupProblem.invalidKey) =>
    t.breachErrorKey,
  BreachLookupException(problem: BreachLookupProblem.rateLimited) =>
    t.breachErrorLimit,
  _ => t.breachErrorUnavailable,
};

class _EmailCheck extends StatefulWidget {
  const _EmailCheck({required this.records, required this.lookup});
  final List<PasswordRecord> records;
  final BreachLookup lookup;

  @override
  State<_EmailCheck> createState() => _EmailCheckState();
}

class _EmailCheckState extends State<_EmailCheck> {
  static const _keyName = 'passwords.hibp_key';
  static final _address = RegExp(r'^[^\s@/]+@[^\s@/]+\.[^\s@/]+$');

  final _email = TextEditingController();
  final _keyField = TextEditingController();
  String? _key;
  bool _editingKey = false;
  bool _busy = false;
  Object? _error;
  bool _invalid = false;
  String? _checked;
  bool _checkedWithKey = false;
  List<BreachHit> _hits = const [];

  @override
  void initState() {
    super.initState();
    _loadKey();
  }

  Future<void> _loadKey() async {
    try {
      final key = await SecureSecretStore.instance.read(_keyName);
      if (mounted) setState(() => _key = key);
    } catch (_) {}
  }

  @override
  void dispose() {
    _email.dispose();
    _keyField.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final email = _email.text.trim();
    if (_busy) return;
    if (!_address.hasMatch(email)) {
      setState(() => _invalid = true);
      return;
    }
    final key = _key;
    setState(() {
      _invalid = false;
      _busy = true;
      _error = null;
      _checked = null;
    });
    try {
      final hits = await widget.lookup.email(email, hibpKey: key);
      if (!mounted) return;
      setState(() {
        _hits = hits;
        _checked = email;
        _checkedWithKey = key != null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveKey(String? key) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final failed = L.of(context).breachKeyNotSaved;
    try {
      if (key == null) {
        await SecureSecretStore.instance.delete(_keyName);
      } else {
        await SecureSecretStore.instance.write(_keyName, key);
      }
    } catch (_) {
      messenger?.showSnackBar(SnackBar(content: Text(failed)));
      return;
    }
    if (!mounted) return;
    _keyField.clear();
    setState(() {
      _key = key;
      _editingKey = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final known = <String>{
      for (final r in widget.records)
        if (_address.hasMatch(r.email.trim())) r.email.trim().toLowerCase(),
    };
    final checked = _checked;
    return _Section(
      icon: Icons.alternate_email_rounded,
      title: t.breachEmailTitle,
      detail: _key == null ? t.breachEmailDetail : t.breachEmailDetailKey,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                style: TextStyle(color: luma.textPrimary),
                decoration: pwInputDecoration(luma, hint: t.commonEmail),
                onSubmitted: (_) => _check(),
              ),
            ),
            const SizedBox(width: 12),
            LumaPrimaryButton(
              label: t.breachCheck,
              loading: _busy,
              onTap: _check,
            ),
          ],
        ),
        if (known.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final address in known.take(8))
                ActionChip(
                  label: Text(address),
                  labelStyle: TextStyle(
                    color: luma.textSecondary,
                    fontSize: 12,
                  ),
                  backgroundColor: luma.surfaceHover,
                  side: BorderSide(color: luma.border),
                  onPressed: _busy
                      ? null
                      : () {
                          _email.text = address;
                          _check();
                        },
                ),
            ],
          ),
        ],
        if (_invalid) _Note.bad(t.breachEmailInvalid),
        if (_error case final error?) _Note.bad(_problemText(t, error)),
        if (checked != null) ...[
          if (_hits.isEmpty)
            _Note.good(t.breachEmailNone(checked))
          else
            _Note.bad(t.breachEmailFound(_hits.length, checked)),
          for (final hit in _hits) _HitRow(hit: hit),
          const SizedBox(height: 10),
          Text(
            _checkedWithKey ? t.breachSourceHibp : t.breachSourceXon,
            style: TextStyle(color: luma.textMuted, fontSize: 12),
          ),
        ],
        const SizedBox(height: 12),
        if (_editingKey)
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _keyField,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  style: TextStyle(color: luma.textPrimary),
                  decoration: pwInputDecoration(luma, hint: t.breachKeyHint),
                ),
              ),
              const SizedBox(width: 12),
              LumaGhostButton(
                label: t.commonSave,
                onTap: () {
                  final key = _keyField.text.trim();
                  if (key.isNotEmpty) _saveKey(key);
                },
              ),
            ],
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _Snug(
                LumaGhostButton(
                  label: _key == null ? t.breachKeyAdd : t.breachKeyRemove,
                  icon: Icons.key_rounded,
                  onTap: _key == null
                      ? () => setState(() => _editingKey = true)
                      : () => _saveKey(null),
                ),
              ),
              _Snug(
                LumaGhostButton(
                  label: t.breachOpenHibp,
                  icon: Icons.open_in_new_rounded,
                  onTap: () => launchUrl(
                    Uri.parse('https://haveibeenpwned.com/'),
                    mode: LaunchMode.externalApplication,
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class _HitRow extends StatelessWidget {
  const _HitRow({required this.hit});
  final BreachHit hit;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final records = hit.records;
    return _Row(
      title: hit.title,
      lines: [
        [
          if (hit.domain.isNotEmpty) hit.domain,
          if (hit.date.isNotEmpty) hit.date,
          if (records != null)
            t.breachAccounts(
              MaterialLocalizations.of(context).formatDecimal(records),
            ),
        ].join(' · '),
        if (hit.exposed.isNotEmpty) t.breachLeaked(hit.exposed.join(', ')),
      ],
    );
  }
}

class _PasswordCheck extends StatefulWidget {
  const _PasswordCheck({required this.records, required this.lookup});
  final List<PasswordRecord> records;
  final BreachLookup lookup;

  @override
  State<_PasswordCheck> createState() => _PasswordCheckState();
}

class _PasswordCheckState extends State<_PasswordCheck> {
  bool _busy = false;
  double _progress = 0;
  Object? _error;

  /// How often each checked password was seen, zero for never. Kept with the
  /// password it was about, so an entry that got a new one drops out.
  Map<int, (String password, int seen)>? _seen;

  List<PasswordRecord> get _usable => [
    for (final r in widget.records)
      if (!r.decryptFailed && r.password.isNotEmpty) r,
  ];

  Future<void> _check() async {
    if (_busy) return;
    final records = _usable;
    setState(() {
      _busy = true;
      _progress = 0;
      _error = null;
      _seen = null;
    });
    try {
      final found = await widget.lookup.passwords(
        records,
        onProgress: (done, total) {
          if (mounted) setState(() => _progress = done / total);
        },
      );
      if (!mounted) return;
      setState(
        () => _seen = {
          for (final r in records) r.id: (r.password, found[r.id] ?? 0),
        },
      );
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final seen = _seen;
    final usable = _usable;
    final checked = [
      for (final r in usable)
        if (seen?[r.id]?.$1 == r.password) r,
    ];
    final bad = [
      for (final r in checked)
        if (seen![r.id]!.$2 > 0) r,
    ];
    return _Section(
      icon: Icons.password_rounded,
      title: t.breachPasswordsTitle,
      detail: t.breachPasswordsDetail,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: _Snug(
            LumaPrimaryButton(
              label: t.breachPasswordsCheck(usable.length),
              loading: _busy,
              onTap: usable.isEmpty ? null : _check,
            ),
          ),
        ),
        if (_busy) _Progress(value: _progress),
        if (_error case final error?) _Note.bad(_problemText(t, error)),
        if (checked.isNotEmpty)
          bad.isEmpty
              ? _Note.good(t.breachPasswordsNone(checked.length))
              : _Note.bad(t.breachPasswordsFound(bad.length)),
        for (final r in bad)
          _Row(
            title: r.service,
            lines: [
              r.email,
              t.breachPasswordSeen(
                MaterialLocalizations.of(
                  context,
                ).formatDecimal(seen![r.id]!.$2),
              ),
            ],
          ),
      ],
    );
  }
}

class _InboxCheck extends StatefulWidget {
  const _InboxCheck({required this.records});
  final List<PasswordRecord> records;

  @override
  State<_InboxCheck> createState() => _InboxCheckState();
}

class _InboxCheckState extends State<_InboxCheck> {
  MailRepository? _mail;
  Stream<List<MailAccount>>? _accounts;
  String? _scanning;
  double _progress = 0;

  /// Kept in memory only, and shown only while the account is unlocked.
  final Map<String, BreachScanResult> _results = {};
  final Map<String, Object> _errors = {};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final mail = context
        .dependOnInheritedWidgetOfExactType<MailScope>()
        ?.notifier;
    if (identical(mail, _mail)) return;
    _mail = mail;
    _accounts = mail?.watchAccounts();
    if (mail != null) unawaited(mail.restoreSessions());
  }

  Future<void> _connect() async {
    final id = await showDialog<String>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.all(16),
        child: MailSignInView(
          onAdded: (account) => Navigator.of(context).pop(account.id),
          onCancel: () => Navigator.of(context).pop(),
        ),
      ),
    );
    if (id != null && mounted) await _scan(id);
  }

  Future<void> _unlock(MailAccount account) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _UnlockDialog(account: account),
    );
    if (mounted && (_mail?.isUnlocked(account.id) ?? false)) {
      await _scan(account.id);
    }
  }

  Future<void> _disconnect(MailAccount account) async {
    final luma = context.luma;
    final t = L.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: luma.surface,
        title: Text(
          t.breachDisconnectTitle(account.email),
          style: TextStyle(color: luma.textPrimary),
        ),
        content: Text(
          t.breachDisconnectBody,
          style: TextStyle(color: luma.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(
              t.commonCancel,
              style: TextStyle(color: luma.textSecondary),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(
              t.breachDisconnect,
              style: TextStyle(color: luma.danger),
            ),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _mail?.removeAccount(account.id);
    if (!mounted) return;
    setState(() {
      _results.remove(account.id);
      _errors.remove(account.id);
    });
  }

  Future<void> _scan(String accountId) async {
    final mail = _mail;
    if (mail == null || _scanning != null) return;
    setState(() {
      _scanning = accountId;
      _progress = 0;
      _results.remove(accountId);
      _errors.remove(accountId);
    });
    try {
      final result = await BreachMailScanner(mail).scan(
        accountId,
        cancelled: () => !mounted,
        onProgress: (value) {
          if (mounted) setState(() => _progress = value);
        },
      );
      if (mounted) setState(() => _results[accountId] = result);
    } catch (e) {
      if (mounted) setState(() => _errors[accountId] = e);
    } finally {
      if (mounted) setState(() => _scanning = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final mail = _mail;
    if (mail == null) return const SizedBox.shrink();
    return _Section(
      icon: Icons.mark_email_unread_rounded,
      title: t.breachInboxTitle,
      detail: t.breachInboxDetail,
      children: [
        StreamBuilder<List<MailAccount>>(
          stream: _accounts,
          builder: (context, snapshot) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final a in snapshot.data ?? const <MailAccount>[])
                ..._account(context, mail, a),
            ],
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: _Snug(
            LumaGhostButton(
              label: t.breachInboxConnect,
              icon: Icons.add_rounded,
              onTap: _scanning == null ? _connect : null,
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _account(
    BuildContext context,
    MailRepository mail,
    MailAccount a,
  ) {
    final luma = context.luma;
    final t = L.of(context);
    final state = mail.stateOf(a.id);
    final unlocked = state == MailLockState.unlocked;
    final busy = _scanning == a.id || state == MailLockState.signingIn;
    final result = unlocked ? _results[a.id] : null;
    final error = _errors[a.id];
    return [
      LumaResponsiveRow(
        breakpoint: 420,
        spacing: 12,
        runSpacing: 8,
        primary: Text(
          a.email,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: luma.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            LumaPrimaryButton(
              label: unlocked ? t.breachInboxScan : t.breachInboxSignIn,
              loading: busy,
              onTap: busy || _scanning != null
                  ? null
                  : () => unlocked ? _scan(a.id) : _unlock(a),
            ),
            IconButton(
              tooltip: t.breachDisconnect,
              icon: Icon(
                Icons.link_off_rounded,
                size: 18,
                color: luma.textMuted,
              ),
              onPressed: busy ? null : () => _disconnect(a),
            ),
          ],
        ),
      ),
      if (_scanning == a.id) _Progress(value: _progress),
      if (error != null) _Note.bad(mailErrorText(t, error)),
      if (result != null) ...[
        result.found.isEmpty
            ? _Note.good(t.breachInboxNone)
            : _Note.bad(t.breachInboxFound(result.found.length)),
        if (!result.complete)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              t.breachInboxPartial,
              style: TextStyle(color: luma.textMuted, fontSize: 12),
            ),
          ),
        for (final found in result.found) _mailRow(context, found),
        if (result.found.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              t.breachInboxFakeHint,
              style: TextStyle(
                color: luma.textSecondary,
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ),
      ],
      const SizedBox(height: 14),
    ];
  }

  Widget _mailRow(BuildContext context, BreachMail found) {
    final t = L.of(context);
    final mail = found.mail;
    final logins = [
      for (final r in widget.records)
        if (found.isFrom(r.service)) r.service,
    ];
    return _Row(
      title: found.company,
      lines: [
        mail.subject,
        '${mail.from.email} · '
            '${MaterialLocalizations.of(context).formatShortDate(mail.date)}',
        if (found.leaked.isNotEmpty)
          t.breachLeaked(
            [for (final d in found.leaked) _dataName(t, d)].join(', '),
          ),
        if (logins.isNotEmpty) t.breachInboxLogin(logins.first),
      ],
    );
  }
}

String _dataName(L t, LeakedData data) => switch (data) {
  LeakedData.name => t.breachDataName,
  LeakedData.email => t.breachDataEmail,
  LeakedData.birthDate => t.breachDataBirthDate,
  LeakedData.phone => t.breachDataPhone,
  LeakedData.address => t.breachDataAddress,
  LeakedData.password => t.breachDataPassword,
  LeakedData.payment => t.breachDataPayment,
  LeakedData.identity => t.breachDataIdentity,
};

/// The Mail plugin's own unlock screen, which closes itself once the provider
/// has let the account in.
class _UnlockDialog extends StatefulWidget {
  const _UnlockDialog({required this.account});
  final MailAccount account;

  @override
  State<_UnlockDialog> createState() => _UnlockDialogState();
}

class _UnlockDialogState extends State<_UnlockDialog> {
  bool _closing = false;

  @override
  Widget build(BuildContext context) {
    if (!_closing && MailScope.of(context).isUnlocked(widget.account.id)) {
      _closing = true;
      final route = ModalRoute.of(context);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && (route?.isActive ?? false)) {
          Navigator.of(context).removeRoute(route!);
        }
      });
    }
    return Dialog(
      backgroundColor: context.luma.background,
      insetPadding: const EdgeInsets.all(16),
      child: SizedBox(
        width: 480,
        height: 560,
        child: MailUnlockView(
          account: widget.account,
          switcher: IconButton(
            tooltip: L.of(context).commonClose,
            icon: Icon(Icons.close_rounded, color: context.luma.textSecondary),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
      ),
    );
  }
}

/// Keeps a button as wide as its label instead of the whole card.
class _Snug extends StatelessWidget {
  const _Snug(this.child);
  final Widget child;

  @override
  Widget build(BuildContext context) => IntrinsicWidth(child: child);
}

class _Section extends StatelessWidget {
  const _Section({
    required this.icon,
    required this.title,
    required this.detail,
    required this.children,
  });
  final IconData icon;
  final String title;
  final String detail;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return LumaCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: luma.accent),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            detail,
            style: TextStyle(
              color: luma.textSecondary,
              fontSize: 13,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.title, required this.lines});
  final String title;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.only(top: 12),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: luma.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: luma.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          for (final line in lines)
            if (line.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  line,
                  style: TextStyle(
                    color: luma.textSecondary,
                    fontSize: 12.5,
                    height: 1.35,
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note.good(this.text) : bad = false;
  const _Note.bad(this.text) : bad = true;
  final String text;
  final bool bad;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final color = bad ? luma.danger : luma.success;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            bad ? Icons.gpp_bad_rounded : Icons.verified_user_rounded,
            size: 18,
            color: color,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: color, fontSize: 13, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.value});
  final double value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: LinearProgressIndicator(
      value: value,
      backgroundColor: context.luma.surfaceHover,
      color: context.luma.accent,
    ),
  );
}
