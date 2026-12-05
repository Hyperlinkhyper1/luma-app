import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/mail_database.dart';
import '../mail_models.dart';
import '../mail_scope.dart';
import 'mail_errors.dart';

/// What the composer opens with: empty for new mail, filled in for a reply
/// or a forward.
class MailComposeDraft {
  const MailComposeDraft({
    this.to = const [],
    this.cc = const [],
    this.subject = '',
    this.text = '',
    this.replyingTo,
  });

  final List<MailContact> to;
  final List<MailContact> cc;
  final String subject;
  final String text;
  final MailMessageSummary? replyingTo;
}

Future<void> openMailComposer(
  BuildContext context, {
  required MailAccount account,
  required MailComposeDraft draft,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (_) => MailComposePage(account: account, draft: draft),
  ),
);

/// Plain-text composer. Attachments are read from disk when picked and sent
/// with the message; nothing is stored anywhere else.
class MailComposePage extends StatefulWidget {
  const MailComposePage({
    super.key,
    required this.account,
    required this.draft,
  });

  final MailAccount account;
  final MailComposeDraft draft;

  @override
  State<MailComposePage> createState() => _MailComposePageState();
}

class _MailComposePageState extends State<MailComposePage> {
  late final _to = TextEditingController(text: _joined(widget.draft.to));
  late final _cc = TextEditingController(text: _joined(widget.draft.cc));
  final _bcc = TextEditingController();
  late final _subject = TextEditingController(text: widget.draft.subject);
  late final _body = TextEditingController(text: widget.draft.text);
  late bool _showCc = widget.draft.cc.isNotEmpty;
  final List<OutgoingAttachment> _attachments = [];
  bool _sending = false;

  static const _maxAttachmentBytes = 25 * 1024 * 1024;

  static String _joined(List<MailContact> list) => list
      .map((c) => c.name.isEmpty ? c.email : '${c.name} <${c.email}>')
      .join(', ');

  @override
  void dispose() {
    for (final c in [_to, _cc, _bcc, _subject, _body]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _dirty =>
      _to.text != _joined(widget.draft.to) ||
      _subject.text != widget.draft.subject ||
      _body.text != widget.draft.text ||
      _attachments.isNotEmpty;

  Future<void> _attach() async {
    final picked = await FilePicker.pickFiles(
      allowMultiple: true,
      withData: true,
    );
    if (picked == null || !mounted) return;
    final t = L.of(context);
    var total = _attachments.fold<int>(0, (sum, a) => sum + a.bytes.length);
    for (final file in picked.files) {
      final bytes =
          file.bytes ??
          (file.path == null ? null : await File(file.path!).readAsBytes());
      if (bytes == null) continue;
      total += bytes.length;
      if (total > _maxAttachmentBytes) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(t.mailAttachmentsTooLarge)));
        }
        break;
      }
      setState(
        () => _attachments.add(
          OutgoingAttachment(fileName: file.name, bytes: bytes),
        ),
      );
    }
  }

  Future<void> _send() async {
    final t = L.of(context);
    final to = parseAddressList(_to.text);
    final cc = parseAddressList(_cc.text);
    final bcc = parseAddressList(_bcc.text);
    final invalid = [...to.invalid, ...cc.invalid, ...bcc.invalid];
    final messenger = ScaffoldMessenger.of(context);
    if (invalid.isNotEmpty) {
      messenger.showSnackBar(
        SnackBar(content: Text(t.mailInvalidAddresses(invalid.join(', ')))),
      );
      return;
    }
    if (to.contacts.isEmpty && cc.contacts.isEmpty && bcc.contacts.isEmpty) {
      messenger.showSnackBar(SnackBar(content: Text(t.mailNoRecipients)));
      return;
    }
    setState(() => _sending = true);
    final original = widget.draft.replyingTo;
    try {
      await MailScope.of(context).send(
        widget.account.id,
        OutgoingMail(
          to: to.contacts,
          cc: cc.contacts,
          bcc: bcc.contacts,
          subject: _subject.text.trim(),
          text: _body.text,
          attachments: List.of(_attachments),
          inReplyTo: original?.messageId,
          references: original?.references,
          replyingTo: original,
        ),
      );
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(content: Text(t.mailSent)));
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      messenger.showSnackBar(
        SnackBar(content: Text(t.mailSendFailed(mailErrorText(t, e)))),
      );
    }
  }

  Future<bool> _confirmDiscard() async {
    if (!_dirty || _sending) return !_sending;
    final t = L.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.mailDiscardTitle),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(t.mailCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(t.mailDiscard),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    InputDecoration field(String label) => InputDecoration(
      labelText: label,
      border: InputBorder.none,
      isDense: true,
    );
    Widget row(Widget child) => Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: luma.border)),
      ),
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: child,
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        if (await _confirmDiscard()) navigator.pop();
      },
      child: Scaffold(
        backgroundColor: luma.background,
        appBar: AppBar(
          backgroundColor: luma.surface,
          title: Text(
            widget.draft.replyingTo != null ? t.mailReply : t.mailNewMail,
          ),
          actions: [
            IconButton(
              tooltip: t.mailAttach,
              onPressed: _sending ? null : _attach,
              icon: const Icon(Icons.attach_file_rounded),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 12, left: 4),
              child: LumaPrimaryButton(
                label: _sending ? t.mailSending : t.mailSend,
                icon: Icons.send_rounded,
                loading: _sending,
                onTap: _sending ? null : _send,
              ),
            ),
          ],
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              children: [
                row(
                  Text(
                    '${t.mailFrom}: ${widget.account.displayName} <${widget.account.email}>',
                    style: TextStyle(color: luma.textSecondary),
                  ),
                ),
                row(
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const ValueKey('mail-compose-to'),
                          controller: _to,
                          decoration: field(t.mailTo),
                          keyboardType: TextInputType.emailAddress,
                        ),
                      ),
                      if (!_showCc)
                        TextButton(
                          onPressed: () => setState(() => _showCc = true),
                          child: Text(t.mailShowCcBcc),
                        ),
                    ],
                  ),
                ),
                if (_showCc) ...[
                  row(
                    TextField(
                      controller: _cc,
                      decoration: field(t.mailCc),
                      keyboardType: TextInputType.emailAddress,
                    ),
                  ),
                  row(
                    TextField(
                      controller: _bcc,
                      decoration: field(t.mailBcc),
                      keyboardType: TextInputType.emailAddress,
                    ),
                  ),
                ],
                row(
                  TextField(
                    key: const ValueKey('mail-compose-subject'),
                    controller: _subject,
                    decoration: field(t.mailSubject),
                  ),
                ),
                if (_attachments.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final a in _attachments)
                          InputChip(
                            avatar: const Icon(
                              Icons.insert_drive_file_outlined,
                              size: 18,
                            ),
                            label: Text(a.fileName),
                            onDeleted: _sending
                                ? null
                                : () => setState(() => _attachments.remove(a)),
                          ),
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
                TextField(
                  key: const ValueKey('mail-compose-body'),
                  controller: _body,
                  minLines: 14,
                  maxLines: null,
                  keyboardType: TextInputType.multiline,
                  decoration: InputDecoration(
                    hintText: t.mailMessageHint,
                    border: InputBorder.none,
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
