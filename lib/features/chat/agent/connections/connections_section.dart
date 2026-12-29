import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/widgets.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../theme/luma_theme.dart';
import '../../../notes/notes_repository.dart';
import '../../../plugins/installed/mail/data/mail_database.dart';
import '../../../plugins/installed/mail/mail_models.dart';
import '../../../plugins/installed/mail/mail_repository.dart';
import '../../../plugins/installed/mail/mail_scope.dart';
import '../../../plugins/installed/mail/ui/mail_microsoft_dialog.dart';
import '../../../plugins/installed/mail/ui/mail_page.dart';
import '../../../plugins/installed/mail/ui/mail_sign_in.dart';
import '../assistant_agent.dart';
import 'calendar_connections.dart';
import 'keep_import.dart';
import 'luma_library.dart';

/// The accounts outside luma the Assistant can read, how to add one, and
/// which parts of luma itself it may look in.
class AgentConnectionsSection extends StatefulWidget {
  const AgentConnectionsSection({super.key, required this.agent});

  final AssistantAgent agent;

  @override
  State<AgentConnectionsSection> createState() =>
      _AgentConnectionsSectionState();
}

class _AgentConnectionsSectionState extends State<AgentConnectionsSection> {
  MailRepository? _mail;
  Stream<List<MailAccount>>? _accounts;
  String? _keepResult;

  AssistantAgent get _agent => widget.agent;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final mail = context
        .dependOnInheritedWidgetOfExactType<MailScope>()
        ?.notifier;
    if (identical(mail, _mail)) return;
    _mail = mail;
    _accounts = mail?.watchAccounts();
  }

  Future<void> _addMail(MailProviderPreset provider) async {
    final added = await showDialog<bool>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.all(16),
        child: MailSignInView(
          provider: provider,
          onAdded: (_) => Navigator.of(context).pop(true),
          onCancel: () => Navigator.of(context).pop(false),
        ),
      ),
    );
    if (added ?? false) _agent.setReadsMail(true);
  }

  Future<void> _addOutlookCalendar(CalendarConnections calendars) =>
      showMicrosoftApproval<bool>(
        context,
        auth: calendars.microsoft,
        explanation: L.of(context).connectOutlookExplain,
        onApproved: (tokens) async {
          await calendars.addOutlook(tokens);
          return true;
        },
      );

  Future<void> _importKeep() async {
    final t = L.of(context);
    final go = await showDialog<bool>(
      context: context,
      builder: (context) => _StepsDialog(
        title: t.connectKeepTitle,
        body: t.connectKeepSteps,
        open: Uri.parse(
          'https://takeout.google.com/settings/takeout/custom/keep',
        ),
        openLabel: t.connectKeepOpen,
        action: t.connectKeepPick,
      ),
    );
    if (go != true) return;
    final picked = await FilePicker.pickFiles(
      allowMultiple: true,
      type: FileType.custom,
      allowedExtensions: const ['zip', 'json'],
    );
    if (picked == null) return;
    String result;
    try {
      final notes = await readKeepExport([
        for (final file in picked.files) ?file.path,
      ]);
      result = notes.isEmpty
          ? t.connectKeepNothing
          : t.connectKeepDone(await NotesRepository().addImported(notes));
    } catch (_) {
      result = t.connectKeepUnreadable;
    }
    if (mounted) setState(() => _keepResult = result);
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final calendars = _agent.calendars;
    final detail = TextStyle(
      color: luma.textSecondary,
      fontSize: 13,
      height: 1.4,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(t.connectDetail, style: detail),
        const SizedBox(height: 8),
        if (calendars != null)
          ListenableBuilder(
            listenable: calendars,
            builder: (context, _) => Column(
              children: [
                for (final calendar in calendars.connections)
                  _Account(
                    icon: Icons.event_outlined,
                    name: calendar.name,
                    status:
                        calendars.errorOf(calendar.id) ??
                        switch (calendar.kind) {
                          CalendarConnectionKind.link => t.connectCalendar,
                          CalendarConnectionKind.outlook =>
                            t.connectOutlookCalendar,
                        },
                    failed: calendars.errorOf(calendar.id) != null,
                    onRemove: () => calendars.remove(calendar.id),
                  ),
              ],
            ),
          ),
        if (_mail case final mail?)
          StreamBuilder<List<MailAccount>>(
            stream: _accounts,
            builder: (context, snapshot) {
              final accounts = snapshot.data ?? const <MailAccount>[];
              if (accounts.isEmpty) return const SizedBox.shrink();
              return Column(
                children: [
                  for (final account in accounts)
                    _Account(
                      icon: Icons.mail_outline_rounded,
                      name: account.email,
                      status: switch (mail.stateOf(account.id)) {
                        MailLockState.unlocked => t.connectMail,
                        MailLockState.signingIn => t.connectMailSigningIn,
                        MailLockState.locked => t.connectMailLocked,
                      },
                      onRemove: () async {
                        if (await confirmRemoveAccount(context, account)) {
                          await mail.removeAccount(account.id);
                        }
                      },
                    ),
                  MergeSemantics(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  t.connectReadsMail,
                                  style: TextStyle(
                                    color: luma.textPrimary,
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(t.connectReadsMailDetail, style: detail),
                              ],
                            ),
                          ),
                          const SizedBox(width: 16),
                          Switch(
                            value: _agent.config.readsMail,
                            onChanged: _agent.setReadsMail,
                            activeThumbColor: luma.onAccent,
                            activeTrackColor: luma.accent,
                            inactiveThumbColor: luma.textSecondary,
                            inactiveTrackColor: luma.surfaceHover,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (calendars != null) ...[
              _AddButton(
                label: t.connectGoogleCalendar,
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (_) => _CalendarLinkDialog(calendars: calendars),
                ),
              ),
              _AddButton(
                label: t.connectOutlookCalendar,
                onTap: () => _addOutlookCalendar(calendars),
              ),
            ],
            if (_mail != null) ...[
              _AddButton(
                label: 'Gmail',
                onTap: () => _addMail(MailProviderPreset.gmail),
              ),
              _AddButton(
                label: t.connectOutlookMail,
                onTap: () => _addMail(MailProviderPreset.outlook),
              ),
            ],
            _AddButton(
              label: t.connectKeep,
              icon: Icons.download_rounded,
              onTap: _importKeep,
            ),
          ],
        ),
        if (_keepResult case final result?) ...[
          const SizedBox(height: 10),
          Semantics(
            liveRegion: true,
            child: Text(
              result,
              style: TextStyle(color: luma.textPrimary, fontSize: 13),
            ),
          ),
        ],
        const SizedBox(height: 22),
        Text(
          t.connectSources,
          style: TextStyle(color: luma.textPrimary, fontSize: 14),
        ),
        const SizedBox(height: 3),
        Text(t.connectSourcesDetail, style: detail),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final source in LumaSource.values)
              FilterChip(
                label: Text(lumaSourceLabel(source, t)),
                selected: !_agent.config.hiddenSources.contains(source),
                onSelected: (on) => _agent.setSourceHidden(source, !on),
                showCheckmark: true,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                checkmarkColor: luma.accent,
                selectedColor: luma.accentSubtle,
                backgroundColor: luma.surface,
                side: BorderSide(color: luma.border),
                labelStyle: TextStyle(color: luma.textPrimary, fontSize: 13),
              ),
          ],
        ),
      ],
    );
  }
}

String lumaSourceLabel(LumaSource source, L t) => switch (source) {
  LumaSource.notes => t.navNotes,
  LumaSource.notebooks => t.connectSourceNotebooks,
  LumaSource.tasks => t.pluginNameErrandManager,
  LumaSource.school => t.pluginNameSchool,
  LumaSource.board => t.pluginNameBulletinBoard,
  LumaSource.mindMaps => t.pluginNameMindMap,
  LumaSource.texts => t.pluginNameTextLibrary,
  LumaSource.recipes => t.pluginNameRecipeBook,
  LumaSource.dinners => t.connectSourceDinners,
  LumaSource.groceries => t.pluginNameGroceriesList,
  LumaSource.datasets => t.pluginNameDataManagement,
  LumaSource.plants => t.pluginNamePlantCare,
  LumaSource.stories => t.connectSourceStories,
  LumaSource.mood => t.pluginNameMoodJournal,
};

/// A button as wide as its label; on their own they fill the row.
class _AddButton extends StatelessWidget {
  const _AddButton({
    required this.label,
    required this.onTap,
    this.icon = Icons.add_rounded,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IntrinsicWidth(
    child: LumaGhostButton(label: label, icon: icon, onTap: onTap),
  );
}

class _Account extends StatelessWidget {
  const _Account({
    required this.icon,
    required this.name,
    required this.status,
    required this.onRemove,
    this.failed = false,
  });

  final IconData icon;
  final String name;
  final String status;
  final VoidCallback onRemove;
  final bool failed;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 20, color: luma.textSecondary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: luma.textPrimary, fontSize: 14),
                ),
                const SizedBox(height: 2),
                Text(
                  status,
                  style: TextStyle(
                    color: failed ? luma.warning : luma.textMuted,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: L.of(context).connectDisconnect,
            onPressed: onRemove,
            color: luma.textMuted,
            icon: const Icon(Icons.link_off_rounded, size: 18),
          ),
        ],
      ),
    );
  }
}

/// What to do on the provider's own site, with a button that goes there.
class _StepsDialog extends StatelessWidget {
  const _StepsDialog({
    required this.title,
    required this.body,
    required this.open,
    required this.openLabel,
    required this.action,
    this.onAction,
    this.busy = false,
    this.child,
  });

  final String title;
  final String body;
  final Uri open;
  final String openLabel;
  final String action;

  /// Closes the dialog with true when not given.
  final VoidCallback? onAction;
  final bool busy;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return AlertDialog(
      backgroundColor: luma.surface,
      scrollable: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: luma.border),
      ),
      title: Text(title, style: TextStyle(color: luma.textPrimary)),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              body,
              style: TextStyle(
                color: luma.textSecondary,
                fontSize: 14,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 12),
            LumaGhostButton(
              label: openLabel,
              icon: Icons.open_in_new_rounded,
              onTap: () =>
                  launchUrl(open, mode: LaunchMode.externalApplication),
            ),
            ?child,
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            t.commonCancel,
            style: TextStyle(color: luma.textSecondary),
          ),
        ),
        TextButton(
          onPressed: busy
              ? null
              : onAction ?? () => Navigator.of(context).pop(true),
          child: Text(
            action,
            style: TextStyle(color: busy ? luma.textMuted : luma.accent),
          ),
        ),
      ],
    );
  }
}

class _CalendarLinkDialog extends StatefulWidget {
  const _CalendarLinkDialog({required this.calendars});

  final CalendarConnections calendars;

  @override
  State<_CalendarLinkDialog> createState() => _CalendarLinkDialogState();
}

class _CalendarLinkDialogState extends State<_CalendarLinkDialog> {
  final _link = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    if (_busy || _link.text.trim().isEmpty) return;
    final unreadable = L.of(context).connectCalendarUnreachable;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.calendars.addLink(_link.text);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error is CalendarConnectionException
            ? error.message
            : unreadable;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return _StepsDialog(
      title: t.connectGoogleCalendar,
      body: t.connectGoogleSteps,
      open: Uri.parse('https://calendar.google.com/calendar/r/settings'),
      openLabel: t.connectGoogleOpen,
      action: _busy ? t.connectWorking : t.connectAction,
      busy: _busy,
      onAction: _connect,
      child: Padding(
        padding: const EdgeInsets.only(top: 14),
        child: TextField(
          controller: _link,
          enabled: !_busy,
          onSubmitted: (_) => _connect(),
          autocorrect: false,
          style: TextStyle(color: luma.textPrimary, fontSize: 13.5),
          decoration: InputDecoration(
            labelText: t.connectGoogleField,
            errorText: _error,
            errorMaxLines: 3,
          ),
        ),
      ),
    );
  }
}
