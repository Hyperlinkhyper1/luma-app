import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/mail_database.dart';
import '../mail_html_sanitizer.dart';
import '../mail_models.dart';
import '../mail_scope.dart';
import 'mail_compose.dart';
import 'mail_errors.dart';

/// The reading pane. Mail is drawn with Flutter widgets on a light sheet of
/// paper — senders design for a white background — after going through
/// [MailHtmlSanitizer]. There is no browser engine, so nothing in a mail can
/// run; links ask before they open, and remote pictures stay blocked until
/// the user lets them load.
class MailReader extends StatefulWidget {
  const MailReader({
    super.key,
    required this.account,
    required this.message,
    required this.onClose,
    required this.onCompose,
    this.showBack = false,
  });

  final MailAccount account;
  final MailMessageSummary message;
  final VoidCallback onClose;
  final Future<void> Function(MailComposeDraft draft) onCompose;
  final bool showBack;

  @override
  State<MailReader> createState() => _MailReaderState();
}

class _MailReaderState extends State<MailReader> {
  MailBody? _body;
  Map<String, String> _inline = const {};
  Object? _error;
  bool _loading = true;
  bool _allowImages = false;
  late bool _flagged = widget.message.flagged;
  late bool _seen = true;

  MailMessageSummary get _m => widget.message;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_body == null && _error == null && _loading) unawaited(_load());
  }

  Future<void> _load() async {
    final repo = MailScope.of(context);
    try {
      final trusted = await repo.isTrustedSender(_m.from.email);
      final result = await repo.openMessage(_m);
      if (!mounted) return;
      setState(() {
        _body = result.body;
        _inline = result.inlineImages;
        _allowImages = trusted;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _toggleFlag() async {
    final next = !_flagged;
    setState(() => _flagged = next);
    try {
      await MailScope.of(context).setFlagged(_m, next);
    } catch (e) {
      if (!mounted) return;
      setState(() => _flagged = !next);
      showMailError(context, e);
    }
  }

  Future<void> _toggleSeen() async {
    final next = !_seen;
    setState(() => _seen = next);
    try {
      await MailScope.of(context).setSeen(_m, next);
      if (!next) widget.onClose();
    } catch (e) {
      if (!mounted) return;
      setState(() => _seen = !next);
      showMailError(context, e);
    }
  }

  Future<void> _delete() async {
    final t = L.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await MailScope.of(context).delete(_m);
      widget.onClose();
      messenger?.showSnackBar(SnackBar(content: Text(t.mailDeleted)));
    } catch (e) {
      if (mounted) showMailError(context, e);
    }
  }

  String _quoted(L t) {
    final body = _body;
    final text = body?.text ?? _htmlToText(body?.html ?? '');
    final date = DateFormat.yMMMd(
      Localizations.localeOf(context).toLanguageTag(),
    ).add_Hm().format(_m.date);
    final header = t.mailReplyHeader(date, _m.from.label);
    final quoted = text
        .trimRight()
        .split('\n')
        .map((line) => '> $line')
        .join('\n');
    return '\n\n$header\n$quoted';
  }

  String _forwarded(L t) {
    final body = _body;
    final text = body?.text ?? _htmlToText(body?.html ?? '');
    final date = DateFormat.yMMMd(
      Localizations.localeOf(context).toLanguageTag(),
    ).add_Hm().format(_m.date);
    return [
      '',
      '',
      t.mailForwardHeader,
      '${t.mailFrom}: ${_formatContact(_m.from)}',
      '${t.mailDate}: $date',
      '${t.mailSubject}: ${_m.subject}',
      if (_m.to.isNotEmpty)
        '${t.mailTo}: ${_m.to.map(_formatContact).join(', ')}',
      '',
      text.trimRight(),
    ].join('\n');
  }

  static String _formatContact(MailContact c) =>
      c.name.isEmpty ? c.email : '${c.name} <${c.email}>';

  static String _prefixed(String prefix, String subject) {
    final s = subject.trim();
    return s.toLowerCase().startsWith(prefix.toLowerCase()) ? s : '$prefix $s';
  }

  void _reply({required bool all}) {
    final t = L.of(context);
    final me = widget.account.email.toLowerCase();
    final primary = _m.replyTo ?? _m.from;
    final cc = all
        ? [..._m.to, ..._m.cc].where(
            (c) => c.email.toLowerCase() != me && c.email != primary.email,
          )
        : const <MailContact>[];
    unawaited(
      widget.onCompose(
        MailComposeDraft(
          to: [primary],
          cc: {for (final c in cc) c.email.toLowerCase(): c}.values.toList(),
          subject: _prefixed('Re:', _m.subject),
          text: _quoted(t),
          replyingTo: _m,
        ),
      ),
    );
  }

  void _forward() {
    final t = L.of(context);
    unawaited(
      widget.onCompose(
        MailComposeDraft(
          subject: _prefixed('Fwd:', _m.subject),
          text: _forwarded(t),
        ),
      ),
    );
  }

  Future<void> _trustAndLoad() async {
    await MailScope.of(context).trustSender(_m.from.email);
    if (mounted) setState(() => _allowImages = true);
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Toolbar(
          showBack: widget.showBack,
          onBack: widget.onClose,
          flagged: _flagged,
          seen: _seen,
          enabled: _body != null,
          onReply: () => _reply(all: false),
          onReplyAll: () => _reply(all: true),
          onForward: _forward,
          onFlag: _toggleFlag,
          onSeen: _toggleSeen,
          onDelete: _delete,
        ),
        Divider(height: 1, color: luma.border),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: [
              SelectableText(
                _m.subject.trim().isEmpty ? t.mailNoSubject : _m.subject,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              _Headers(message: _m),
              const SizedBox(height: 14),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.4),
                    ),
                  ),
                )
              else if (_error != null)
                LumaEmptyState(
                  icon: Icons.error_outline_rounded,
                  title: t.mailLoadFailed,
                  subtitle: mailErrorText(t, _error!),
                )
              else
                ..._content(t),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _content(L t) {
    final body = _body!;
    final html = body.html;
    final SanitizedMail clean;
    if (html != null && html.trim().isNotEmpty) {
      clean = const MailHtmlSanitizer().sanitize(
        html,
        allowRemoteImages: _allowImages,
        inlineImages: _inline,
      );
    } else {
      clean = SanitizedMail(
        html: plainTextToHtml(body.text ?? ''),
        blockedImages: 0,
      );
    }
    return [
      if (clean.blockedImages > 0)
        _BlockedImagesBar(
          count: clean.blockedImages,
          onLoad: () => setState(() => _allowImages = true),
          onAlways: _trustAndLoad,
        ),
      if (body.attachments.isNotEmpty)
        _Attachments(message: _m, attachments: body.attachments),
      Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0x14000000)),
        ),
        padding: const EdgeInsets.all(16),
        child: DefaultTextStyle.merge(
          style: const TextStyle(color: Color(0xFF1F2328)),
          child: Theme(
            data: ThemeData.light(),
            child: HtmlWidget(
              clean.html,
              factoryBuilder: () => _SafeWidgetFactory(_allowImages),
              textStyle: const TextStyle(
                color: Color(0xFF1F2328),
                fontSize: 14,
                height: 1.4,
              ),
              onTapUrl: (url) async {
                await confirmAndOpenLink(context, url);
                return true;
              },
            ),
          ),
        ),
      ),
    ];
  }
}

/// Image loading at the renderer as a second check behind the sanitiser:
/// files and assets never load, network pictures only once allowed.
class _SafeWidgetFactory extends WidgetFactory {
  _SafeWidgetFactory(this.allowRemote);
  final bool allowRemote;

  @override
  ImageProvider? imageProviderFromFileUri(String url) => null;

  @override
  ImageProvider? imageProviderFromAsset(String url) => null;

  @override
  ImageProvider? imageProviderFromNetwork(String url) {
    if (!allowRemote) return null;
    final uri = Uri.tryParse(url);
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
      return null;
    }
    return super.imageProviderFromNetwork(url);
  }
}

/// Shows where a link really goes and opens it in the default browser only
/// once the user agrees. Mail can display one address and link another.
Future<void> confirmAndOpenLink(BuildContext context, String raw) async {
  final target = MailHtmlSanitizer.safeLinkTarget(raw);
  if (target == null) return;
  final t = L.of(context);
  final uri = Uri.parse(target);
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) {
      final luma = context.luma;
      return AlertDialog(
        title: Text(t.mailOpenLinkTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t.mailOpenLinkBody),
            const SizedBox(height: 8),
            if (uri.host.isNotEmpty)
              Text(
                uri.host,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
            const SizedBox(height: 4),
            SelectableText(
              target,
              style: TextStyle(color: luma.textSecondary, fontSize: 12),
              maxLines: 4,
            ),
            const SizedBox(height: 12),
            Text(
              t.mailOpenLinkWarning,
              style: TextStyle(color: luma.textMuted, fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(t.mailCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(t.mailOpen),
          ),
        ],
      );
    },
  );
  if (ok == true) {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}

String _htmlToText(String html) {
  final withBreaks = html
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(
        RegExp(r'</(p|div|tr|li|h[1-6])>', caseSensitive: false),
        '\n',
      );
  final stripped = withBreaks
      .replaceAll(
        RegExp(
          r'<(style|script)[^>]*>.*?</\1>',
          caseSensitive: false,
          dotAll: true,
        ),
        '',
      )
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&amp;', '&');
  return stripped.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}

class _Toolbar extends StatelessWidget {
  const _Toolbar({
    required this.showBack,
    required this.onBack,
    required this.flagged,
    required this.seen,
    required this.enabled,
    required this.onReply,
    required this.onReplyAll,
    required this.onForward,
    required this.onFlag,
    required this.onSeen,
    required this.onDelete,
  });

  final bool showBack;
  final VoidCallback onBack;
  final bool flagged;
  final bool seen;
  final bool enabled;
  final VoidCallback onReply;
  final VoidCallback onReplyAll;
  final VoidCallback onForward;
  final VoidCallback onFlag;
  final VoidCallback onSeen;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          if (showBack)
            IconButton(
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              onPressed: onBack,
              icon: const Icon(Icons.arrow_back_rounded),
            ),
          IconButton(
            tooltip: t.mailReply,
            onPressed: enabled ? onReply : null,
            icon: const Icon(Icons.reply_rounded),
          ),
          IconButton(
            tooltip: t.mailReplyAll,
            onPressed: enabled ? onReplyAll : null,
            icon: const Icon(Icons.reply_all_rounded),
          ),
          IconButton(
            tooltip: t.mailForward,
            onPressed: enabled ? onForward : null,
            icon: const Icon(Icons.forward_rounded),
          ),
          const Spacer(),
          IconButton(
            tooltip: flagged ? t.mailUnflag : t.mailFlag,
            onPressed: onFlag,
            icon: Icon(
              flagged ? Icons.flag_rounded : Icons.outlined_flag_rounded,
              color: flagged ? luma.danger : null,
            ),
          ),
          IconButton(
            tooltip: seen ? t.mailMarkUnread : t.mailMarkRead,
            onPressed: onSeen,
            icon: Icon(
              seen ? Icons.mark_email_unread_outlined : Icons.drafts_outlined,
            ),
          ),
          IconButton(
            tooltip: t.mailDelete,
            onPressed: onDelete,
            icon: const Icon(Icons.delete_outline_rounded),
          ),
        ],
      ),
    );
  }
}

class _Headers extends StatelessWidget {
  const _Headers({required this.message});
  final MailMessageSummary message;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final from = message.from;
    final date = DateFormat.yMMMEd(
      Localizations.localeOf(context).toLanguageTag(),
    ).add_Hm().format(message.date);
    String list(List<MailContact> l) => l
        .map((c) => c.name.isEmpty ? c.email : '${c.name} <${c.email}>')
        .join(', ');
    TextStyle muted = TextStyle(color: luma.textSecondary, fontSize: 13);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        CircleAvatar(
          radius: 18,
          backgroundColor: luma.accentSubtle,
          child: Text(
            from.label.isEmpty ? '?' : from.label[0].toUpperCase(),
            style: TextStyle(color: luma.accent, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: from.name.isEmpty ? from.email : from.name,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (from.name.isNotEmpty)
                      TextSpan(text: '  <${from.email}>', style: muted),
                  ],
                ),
              ),
              if (message.replyTo != null)
                SelectableText(
                  '${t.mailReplyToLabel}: ${message.replyTo!.email}',
                  style: muted,
                ),
              if (message.to.isNotEmpty)
                SelectableText(
                  '${t.mailTo}: ${list(message.to)}',
                  style: muted,
                ),
              if (message.cc.isNotEmpty)
                SelectableText(
                  '${t.mailCc}: ${list(message.cc)}',
                  style: muted,
                ),
              Text(date, style: muted),
            ],
          ),
        ),
      ],
    );
  }
}

class _BlockedImagesBar extends StatelessWidget {
  const _BlockedImagesBar({
    required this.count,
    required this.onLoad,
    required this.onAlways,
  });

  final int count;
  final VoidCallback onLoad;
  final VoidCallback onAlways;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
      decoration: BoxDecoration(
        color: luma.accentSubtle,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 4,
        children: [
          Icon(
            Icons.image_not_supported_outlined,
            size: 18,
            color: luma.accent,
          ),
          const SizedBox(width: 4),
          Text(
            t.mailImagesBlocked(count),
            style: TextStyle(color: luma.textPrimary, fontSize: 13),
          ),
          TextButton(onPressed: onLoad, child: Text(t.mailLoadImages)),
          TextButton(onPressed: onAlways, child: Text(t.mailAlwaysLoadImages)),
        ],
      ),
    );
  }
}

class _Attachments extends StatelessWidget {
  const _Attachments({required this.message, required this.attachments});

  final MailMessageSummary message;
  final List<MailAttachment> attachments;

  static String _size(int? bytes) {
    if (bytes == null) return '';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<void> _save(BuildContext context, MailAttachment a) async {
    final t = L.of(context);
    final repo = MailScope.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (a.isRisky) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          icon: Icon(Icons.warning_amber_rounded, color: context.luma.warning),
          title: Text(t.mailRiskyAttachmentTitle),
          content: Text(t.mailRiskyAttachmentBody(a.fileName)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(t.mailCancel),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(t.mailSaveAnyway),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    try {
      final bytes = await repo.downloadAttachment(message, a);
      final safeName = a.fileName.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
      final path = await FilePicker.saveFile(fileName: safeName, bytes: bytes);
      if (path == null) return;
      if (!Platform.isAndroid && !Platform.isIOS) {
        await File(path).writeAsBytes(bytes, flush: true);
      }
      messenger?.showSnackBar(SnackBar(content: Text(t.mailSaved(path))));
    } catch (e) {
      messenger?.showSnackBar(SnackBar(content: Text(t.mailSaveFailed)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final a in attachments)
            Tooltip(
              message: L.of(context).mailSaveAttachment,
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => _save(context, a),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: a.isRisky ? luma.warning : luma.border,
                    ),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        a.isRisky
                            ? Icons.warning_amber_rounded
                            : Icons.insert_drive_file_outlined,
                        size: 18,
                        color: a.isRisky ? luma.warning : luma.textSecondary,
                      ),
                      const SizedBox(width: 8),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 220),
                        child: Text(
                          a.fileName,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: luma.textPrimary),
                        ),
                      ),
                      if (a.size != null) ...[
                        const SizedBox(width: 6),
                        Text(
                          _size(a.size),
                          style: TextStyle(color: luma.textMuted, fontSize: 12),
                        ),
                      ],
                      const SizedBox(width: 6),
                      Icon(
                        Icons.download_rounded,
                        size: 16,
                        color: luma.accent,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
