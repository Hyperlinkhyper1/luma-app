import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/mail_database.dart';
import '../mail_models.dart';
import '../mail_repository.dart';
import '../mail_scope.dart';
import 'mail_compose.dart';
import 'mail_errors.dart';
import 'mail_reader.dart';
import 'mail_sign_in.dart';

/// The Mail plugin: a three-pane client (folders, messages, reading pane)
/// that collapses to one pane at a time on a phone.
///
/// Nothing from an account is shown until its provider has accepted a login
/// on this device during this run of luma (see [MailRepository]); until then
/// the page is a sign-in form.
class MailPage extends StatefulWidget {
  const MailPage({super.key});

  @override
  State<MailPage> createState() => _MailPageState();
}

class _MailPageState extends State<MailPage> {
  String? _accountId;
  bool _adding = false;
  bool _restoreStarted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_restoreStarted) {
      _restoreStarted = true;
      unawaited(MailScope.of(context).restoreSessions());
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = MailScope.of(context);
    return StreamData<List<MailAccount>>(
      stream: repo.watchAccounts(),
      builder: (context, accounts) {
        if (accounts.isEmpty || _adding) {
          return MailSignInView(
            onCancel: accounts.isEmpty
                ? null
                : () => setState(() => _adding = false),
            onAdded: (account) => setState(() {
              _adding = false;
              _accountId = account.id;
            }),
          );
        }
        final account = accounts.firstWhere(
          (a) => a.id == _accountId,
          orElse: () => accounts.firstWhere(
            (a) => repo.isUnlocked(a.id),
            orElse: () => accounts.first,
          ),
        );
        final switcher = _AccountSwitcher(
          accounts: accounts,
          current: account,
          onSelect: (id) => setState(() => _accountId = id),
          onAdd: () => setState(() => _adding = true),
        );
        if (!repo.isUnlocked(account.id)) {
          return MailUnlockView(
            key: ValueKey('unlock-${account.id}'),
            account: account,
            switcher: switcher,
          );
        }
        return _MailWorkspace(
          key: ValueKey('workspace-${account.id}'),
          account: account,
          switcher: switcher,
        );
      },
    );
  }
}

class _AccountSwitcher extends StatelessWidget {
  const _AccountSwitcher({
    required this.accounts,
    required this.current,
    required this.onSelect,
    required this.onAdd,
  });

  final List<MailAccount> accounts;
  final MailAccount current;
  final ValueChanged<String> onSelect;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final repo = MailScope.of(context);
    return PopupMenuButton<String>(
      tooltip: t.mailAccounts,
      onSelected: (value) async {
        if (value == '+add') {
          onAdd();
        } else if (value == '+lock') {
          await repo.lock(current.id);
        } else if (value == '+remove') {
          if (await confirmRemoveAccount(context, current)) {
            await repo.removeAccount(current.id);
          }
        } else {
          onSelect(value);
        }
      },
      itemBuilder: (context) => [
        for (final a in accounts)
          PopupMenuItem(
            value: a.id,
            child: Row(
              children: [
                Icon(
                  repo.isUnlocked(a.id)
                      ? Icons.mail_outline_rounded
                      : Icons.lock_outline_rounded,
                  size: 18,
                  color: luma.textSecondary,
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(a.email, overflow: TextOverflow.ellipsis)),
                if (a.id == current.id)
                  Icon(Icons.check_rounded, size: 18, color: luma.accent),
              ],
            ),
          ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: '+add',
          child: _MenuRow(icon: Icons.add_rounded, label: t.mailAddAccount),
        ),
        if (repo.isUnlocked(current.id))
          PopupMenuItem(
            value: '+lock',
            child: _MenuRow(
              icon: Icons.lock_outline_rounded,
              label: t.mailLock,
            ),
          ),
        PopupMenuItem(
          value: '+remove',
          child: _MenuRow(
            icon: Icons.logout_rounded,
            label: t.mailRemoveAccount,
          ),
        ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 14,
              backgroundColor: luma.accentSubtle,
              child: Text(
                current.email.isEmpty ? '?' : current.email[0].toUpperCase(),
                style: TextStyle(
                  color: luma.accent,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                current.email,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Icon(Icons.expand_more_rounded, color: luma.textSecondary),
          ],
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.icon, required this.label});
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    children: [Icon(icon, size: 18), const SizedBox(width: 10), Text(label)],
  );
}

Future<bool> confirmRemoveAccount(BuildContext context, MailAccount a) async {
  final t = L.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(t.mailRemoveAccount),
      content: Text(t.mailRemoveAccountConfirm(a.email)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(t.mailCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(t.mailRemove),
        ),
      ],
    ),
  );
  return ok ?? false;
}

class _MailWorkspace extends StatefulWidget {
  const _MailWorkspace({
    super.key,
    required this.account,
    required this.switcher,
  });

  final MailAccount account;
  final Widget switcher;

  @override
  State<_MailWorkspace> createState() => _MailWorkspaceState();
}

class _MailWorkspaceState extends State<_MailWorkspace> {
  String? _folderPath;
  MailMessageSummary? _open;
  bool _refreshing = false;
  bool _loadingOlder = false;
  bool _noOlder = false;
  Timer? _poll;

  static const _pollEvery = Duration(minutes: 2);

  String get _accountId => widget.account.id;

  @override
  void initState() {
    super.initState();
    _poll = Timer.periodic(_pollEvery, (_) => _refresh(quiet: true));
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _refresh({bool quiet = false}) async {
    final path = _folderPath;
    if (path == null || _refreshing) return;
    final repo = MailScope.of(context);
    if (!repo.isUnlocked(_accountId)) return;
    setState(() => _refreshing = true);
    try {
      if (!quiet) await repo.refreshFolders(_accountId);
      await repo.refreshFolder(_accountId, path);
    } catch (e) {
      if (!quiet && mounted) showMailError(context, e);
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  void _selectFolder(String path) {
    if (path == _folderPath) return;
    setState(() {
      _folderPath = path;
      _open = null;
      _noOlder = false;
    });
    unawaited(_refresh(quiet: true));
  }

  Future<void> _loadOlder() async {
    final path = _folderPath;
    if (path == null || _loadingOlder) return;
    setState(() => _loadingOlder = true);
    try {
      final more = await MailScope.of(context).loadOlder(_accountId, path);
      if (!more && mounted) setState(() => _noOlder = true);
    } catch (e) {
      if (mounted) showMailError(context, e);
    } finally {
      if (mounted) setState(() => _loadingOlder = false);
    }
  }

  Future<void> _compose([MailComposeDraft? draft]) async {
    await openMailComposer(
      context,
      account: widget.account,
      draft: draft ?? const MailComposeDraft(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final repo = MailScope.of(context);
    final phone = context.isPhoneWidth;
    return StreamData<List<MailFolder>>(
      stream: repo.watchFolders(_accountId),
      builder: (context, folders) {
        if (folders.isEmpty) {
          return const Center(
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.4),
            ),
          );
        }
        final current = folders.firstWhere(
          (f) => f.path == _folderPath,
          orElse: () => folders.first,
        );
        if (_folderPath != current.path) {
          _folderPath = current.path;
        }
        final list = _MessageList(
          key: ValueKey('list-${current.path}'),
          accountId: _accountId,
          folder: current,
          selected: _open,
          refreshing: _refreshing,
          loadingOlder: _loadingOlder,
          noOlder: _noOlder,
          onOpen: (m) => setState(() => _open = m),
          onLoadOlder: _loadOlder,
          onRefresh: () => _refresh(),
          onCompose: () => _compose(),
          folderPicker: phone
              ? _PhoneFolderPicker(
                  folders: folders,
                  current: current,
                  onSelect: _selectFolder,
                )
              : null,
          header: phone ? widget.switcher : null,
        );
        final reader = _open == null
            ? null
            : MailReader(
                key: ValueKey(_open!.key),
                account: widget.account,
                message: _open!,
                onClose: () => setState(() => _open = null),
                onCompose: _compose,
                showBack: phone,
              );
        if (phone) return reader ?? list;
        final t = L.of(context);
        final luma = context.luma;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 230,
              child: _FolderPane(
                switcher: widget.switcher,
                folders: folders,
                current: current,
                onSelect: _selectFolder,
                onCompose: () => _compose(),
              ),
            ),
            VerticalDivider(width: 1, color: luma.border),
            SizedBox(width: 360, child: list),
            VerticalDivider(width: 1, color: luma.border),
            Expanded(
              child:
                  reader ??
                  LumaEmptyState(
                    icon: Icons.mark_email_read_outlined,
                    title: t.mailNoSelection,
                  ),
            ),
          ],
        );
      },
    );
  }
}

IconData mailFolderIcon(MailFolderRole role) => switch (role) {
  MailFolderRole.inbox => Icons.inbox_rounded,
  MailFolderRole.drafts => Icons.edit_note_rounded,
  MailFolderRole.sent => Icons.send_rounded,
  MailFolderRole.archive => Icons.archive_outlined,
  MailFolderRole.junk => Icons.report_gmailerrorred_rounded,
  MailFolderRole.trash => Icons.delete_outline_rounded,
  MailFolderRole.other => Icons.folder_outlined,
};

String mailFolderLabel(L t, MailFolder f) =>
    switch (MailFolderRole.parse(f.role)) {
      MailFolderRole.inbox => t.mailFolderInbox,
      MailFolderRole.drafts => t.mailFolderDrafts,
      MailFolderRole.sent => t.mailFolderSent,
      MailFolderRole.archive => t.mailFolderArchive,
      MailFolderRole.junk => t.mailFolderJunk,
      MailFolderRole.trash => t.mailFolderTrash,
      MailFolderRole.other => f.name,
    };

class _FolderPane extends StatelessWidget {
  const _FolderPane({
    required this.switcher,
    required this.folders,
    required this.current,
    required this.onSelect,
    required this.onCompose,
  });

  final Widget switcher;
  final List<MailFolder> folders;
  final MailFolder current;
  final ValueChanged<String> onSelect;
  final VoidCallback onCompose;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 10, 8, 6),
          child: switcher,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
          child: LumaPrimaryButton(
            label: t.mailNewMail,
            icon: Icons.edit_rounded,
            onTap: onCompose,
            expand: true,
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            children: [
              for (final f in folders)
                _FolderTile(
                  folder: f,
                  selected: f.path == current.path,
                  onTap: () => onSelect(f.path),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Icon(Icons.shield_outlined, size: 14, color: luma.textMuted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  t.mailDirectNote,
                  style: TextStyle(color: luma.textMuted, fontSize: 11),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FolderTile extends StatelessWidget {
  const _FolderTile({
    required this.folder,
    required this.selected,
    required this.onTap,
  });

  final MailFolder folder;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final role = MailFolderRole.parse(folder.role);
    final depth = role == MailFolderRole.other
        ? '/'.allMatches(folder.path).length +
              '.'.allMatches(folder.path).length
        : 0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Material(
        color: selected ? luma.accentSubtle : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              10.0 + depth.clamp(0, 4) * 12,
              8,
              10,
              8,
            ),
            child: Row(
              children: [
                Icon(
                  mailFolderIcon(role),
                  size: 18,
                  color: selected ? luma.accent : luma.textSecondary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    mailFolderLabel(t, folder),
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: selected ? luma.accent : luma.textPrimary,
                      fontWeight: folder.unread > 0
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                ),
                if (folder.unread > 0 && role != MailFolderRole.trash)
                  Text(
                    '${folder.unread}',
                    style: TextStyle(
                      color: luma.accent,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PhoneFolderPicker extends StatelessWidget {
  const _PhoneFolderPicker({
    required this.folders,
    required this.current,
    required this.onSelect,
  });

  final List<MailFolder> folders;
  final MailFolder current;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return DropdownButton<String>(
      value: current.path,
      underline: const SizedBox.shrink(),
      isDense: true,
      onChanged: (path) {
        if (path != null) onSelect(path);
      },
      items: [
        for (final f in folders)
          DropdownMenuItem(
            value: f.path,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(mailFolderIcon(MailFolderRole.parse(f.role)), size: 18),
                const SizedBox(width: 8),
                Text(
                  f.unread > 0
                      ? '${mailFolderLabel(t, f)} (${f.unread})'
                      : mailFolderLabel(t, f),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _MessageList extends StatelessWidget {
  const _MessageList({
    super.key,
    required this.accountId,
    required this.folder,
    required this.selected,
    required this.refreshing,
    required this.loadingOlder,
    required this.noOlder,
    required this.onOpen,
    required this.onLoadOlder,
    required this.onRefresh,
    required this.onCompose,
    this.folderPicker,
    this.header,
  });

  final String accountId;
  final MailFolder folder;
  final MailMessageSummary? selected;
  final bool refreshing;
  final bool loadingOlder;
  final bool noOlder;
  final ValueChanged<MailMessageSummary> onOpen;
  final VoidCallback onLoadOlder;
  final VoidCallback onRefresh;
  final VoidCallback onCompose;
  final Widget? folderPicker;
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final repo = MailScope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?header,
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
          child: Row(
            children: [
              Expanded(
                child:
                    folderPicker ??
                    Text(
                      mailFolderLabel(t, folder),
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
              ),
              if (folderPicker != null)
                IconButton(
                  tooltip: t.mailNewMail,
                  onPressed: onCompose,
                  icon: const Icon(Icons.edit_rounded),
                ),
              IconButton(
                tooltip: t.mailRefresh,
                onPressed: refreshing ? null : onRefresh,
                icon: refreshing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
        ),
        Divider(height: 1, color: luma.border),
        Expanded(
          child: StreamData<List<MailMessageSummary>>(
            stream: repo.watchMessages(accountId, folder.path),
            builder: (context, messages) {
              if (messages.isEmpty) {
                return refreshing
                    ? const SizedBox.shrink()
                    : LumaEmptyState(
                        icon: mailFolderIcon(MailFolderRole.parse(folder.role)),
                        title: t.mailEmptyFolder,
                      );
              }
              final canLoadOlder = !noOlder && messages.length < folder.total;
              return ListView.separated(
                itemCount: messages.length + (canLoadOlder ? 1 : 0),
                separatorBuilder: (_, _) =>
                    Divider(height: 1, color: luma.border),
                itemBuilder: (context, i) {
                  if (i == messages.length) {
                    return Padding(
                      padding: const EdgeInsets.all(12),
                      child: Center(
                        child: loadingOlder
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : TextButton(
                                onPressed: onLoadOlder,
                                child: Text(t.mailLoadOlder),
                              ),
                      ),
                    );
                  }
                  final m = messages[i];
                  return _MessageTile(
                    message: m,
                    showRecipient:
                        MailFolderRole.parse(folder.role) ==
                            MailFolderRole.sent ||
                        MailFolderRole.parse(folder.role) ==
                            MailFolderRole.drafts,
                    selected: selected?.key == m.key,
                    onTap: () => onOpen(m),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

String formatMailDate(BuildContext context, DateTime date) {
  final locale = Localizations.localeOf(context).toLanguageTag();
  final now = DateTime.now();
  if (date.year == now.year && date.month == now.month && date.day == now.day) {
    return DateFormat.Hm(locale).format(date);
  }
  if (date.year == now.year) return DateFormat.MMMd(locale).format(date);
  return DateFormat.yMMMd(locale).format(date);
}

class _MessageTile extends StatelessWidget {
  const _MessageTile({
    required this.message,
    required this.showRecipient,
    required this.selected,
    required this.onTap,
  });

  final MailMessageSummary message;
  final bool showRecipient;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final unread = !message.seen;
    final who = showRecipient && message.to.isNotEmpty
        ? message.to.map((c) => c.label).join(', ')
        : message.from.label;
    return Material(
      color: selected ? luma.accentSubtle : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 14, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 14,
                child: unread
                    ? Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: luma.accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                      )
                    : null,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            who.isEmpty ? t.mailUnknownSender : who,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: luma.textPrimary,
                              fontWeight: unread
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          formatMailDate(context, message.date),
                          style: TextStyle(
                            color: unread ? luma.accent : luma.textMuted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        if (message.answered)
                          Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: Icon(
                              Icons.reply_rounded,
                              size: 14,
                              color: luma.textMuted,
                            ),
                          ),
                        Expanded(
                          child: Text(
                            message.subject.trim().isEmpty
                                ? t.mailNoSubject
                                : message.subject,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: unread
                                  ? luma.textPrimary
                                  : luma.textSecondary,
                              fontWeight: unread
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        if (message.hasAttachments)
                          Icon(
                            Icons.attach_file_rounded,
                            size: 15,
                            color: luma.textMuted,
                          ),
                        if (message.flagged)
                          Icon(
                            Icons.flag_rounded,
                            size: 15,
                            color: luma.danger,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
