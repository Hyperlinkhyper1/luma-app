import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:enough_mail/enough_mail.dart';

import 'mail_html_sanitizer.dart';
import 'mail_models.dart';
import 'mail_transport.dart';
import 'microsoft_mail_auth.dart';

/// [MailTransport] over IMAP and SMTP with `enough_mail`.
///
/// Only encrypted connections: IMAP over implicit TLS, SMTP over implicit
/// TLS (465) or STARTTLS that must succeed before the password is sent. A
/// certificate that does not check out is refused outright — there is no
/// "connect anyway".
///
/// For a [MailAuthKind.microsoft] account the secret is a refresh token: it
/// is traded for a short-lived access token, which logs in with XOAUTH2.
/// Microsoft hands back a new refresh token as it goes; [currentSecret]
/// carries it to the repository so the stored one stays usable.
class EnoughMailTransport implements MailTransport, MailSecretRotation {
  EnoughMailTransport(this._settings, this._secret, {this._microsoft});

  final MailServerSettings _settings;
  String _secret;
  MicrosoftMailAuth? _microsoft;
  String? _accessToken;
  DateTime? _accessTokenExpiry;

  bool get _oauth => _settings.authKind == MailAuthKind.microsoft;

  @override
  String get currentSecret => _secret;

  /// The password, or for Microsoft a valid access token.
  Future<String> _credential({bool forceRefresh = false}) async {
    if (!_oauth) return _secret;
    final cached = _accessToken;
    final expiry = _accessTokenExpiry;
    if (!forceRefresh &&
        cached != null &&
        expiry != null &&
        DateTime.now().isBefore(expiry)) {
      return cached;
    }
    final tokens = await (_microsoft ??= MicrosoftMailAuth()).refresh(_secret);
    _secret = tokens.refreshToken;
    _accessToken = tokens.accessToken;
    _accessTokenExpiry = tokens.expiresAt;
    return tokens.accessToken;
  }

  static const _timeout = Duration(seconds: 30);
  static const _maxInlineImageBytes = 6 * 1024 * 1024;
  static const _headerFetch =
      '(UID FLAGS ENVELOPE RFC822.SIZE BODYSTRUCTURE '
      'BODY.PEEK[HEADER.FIELDS (REFERENCES)])';

  ImapClient? _imap;
  final Map<String, Mailbox> _boxes = {};
  String? _selected;
  Mailbox? _selectedBox;

  static bool _refuseBadCertificate(X509Certificate _) => false;

  @override
  Future<void> connect() async {
    await close();
    final client = ImapClient(
      onBadCertificate: _refuseBadCertificate,
      defaultResponseTimeout: _timeout,
    );
    try {
      await client.connectToServer(
        _settings.imapHost,
        _settings.imapPort,
        isSecure: true,
        timeout: _timeout,
      );
    } on Object catch (e) {
      throw MailConnectionException('$e');
    }
    try {
      final credential = await _credential();
      if (_oauth) {
        await client.authenticateWithOAuth2(_settings.username, credential);
      } else {
        await client.login(_settings.username, credential);
      }
    } on MailAuthException {
      await _quietDisconnect(client);
      rethrow;
    } on MailConnectionException {
      await _quietDisconnect(client);
      rethrow;
    } on MailServerException {
      await _quietDisconnect(client);
      rethrow;
    } on ImapException catch (e) {
      _accessToken = null;
      await _quietDisconnect(client);
      throw MailAuthException(e.message);
    } on Object catch (e) {
      await _quietDisconnect(client);
      throw MailConnectionException('$e');
    }
    _imap = client;
  }

  Future<ImapClient> _client() async {
    final client = _imap;
    if (client != null && client.isConnected) return client;
    await connect();
    return _imap!;
  }

  Future<T> _guard<T>(Future<T> Function(ImapClient client) run) async {
    try {
      return await run(await _client());
    } on MailAuthException {
      rethrow;
    } on MailConnectionException {
      rethrow;
    } on ImapException catch (e) {
      throw MailServerException(e.message);
    } on SocketException catch (e) {
      _imap = null;
      throw MailConnectionException(e.message);
    } on TimeoutException catch (e) {
      _imap = null;
      throw MailConnectionException('$e');
    } on HandshakeException catch (e) {
      _imap = null;
      throw MailConnectionException(e.message);
    }
  }

  Future<Mailbox> _select(ImapClient client, String path) async {
    final current = _selectedBox;
    if (_selected == path && current != null) return current;
    var box = _boxes[path];
    if (box == null) {
      await _list(client);
      box = _boxes[path];
    }
    if (box == null) throw MailServerException('No folder $path');
    final selected = await client.selectMailbox(box);
    _selected = path;
    _selectedBox = selected;
    return selected;
  }

  Future<List<Mailbox>> _list(ImapClient client) async {
    final boxes = await client.listMailboxes(recursive: true);
    _boxes
      ..clear()
      ..addEntries(boxes.map((b) => MapEntry(b.path, b)));
    return boxes;
  }

  static MailFolderRole _role(Mailbox box) {
    if (box.isInbox || box.path.toUpperCase() == 'INBOX') {
      return MailFolderRole.inbox;
    }
    if (box.isDrafts) return MailFolderRole.drafts;
    if (box.isSent) return MailFolderRole.sent;
    if (box.isArchive) return MailFolderRole.archive;
    if (box.isJunk) return MailFolderRole.junk;
    if (box.isTrash) return MailFolderRole.trash;
    return MailFolderRole.other;
  }

  @override
  Future<List<RemoteFolder>> listFolders() => _guard((client) async {
    final boxes = await _list(client);
    return [
      for (final box in boxes)
        RemoteFolder(
          path: box.path,
          name: box.name,
          role: _role(box),
          selectable: !box.isNotSelectable && !box.isVirtual,
        ),
    ];
  });

  @override
  Future<FolderSnapshot> fetchLatest(String path, {int count = 50}) =>
      _guard((client) async {
        _selected = null;
        final box = await _select(client, path);
        final exists = box.messagesExists;
        var unread = 0;
        try {
          final search = await client.searchMessages(searchCriteria: 'UNSEEN');
          unread = search.matchingSequence?.length ?? 0;
        } on ImapException {
          unread = 0;
        }
        if (exists == 0) {
          return FolderSnapshot(
            uidValidity: box.uidValidity,
            total: 0,
            unread: unread,
            headers: const [],
          );
        }
        final start = exists - count + 1 < 1 ? 1 : exists - count + 1;
        final result = await client.fetchMessages(
          MessageSequence.fromRange(start, exists),
          _headerFetch,
        );
        return FolderSnapshot(
          uidValidity: box.uidValidity,
          total: exists,
          unread: unread,
          headers: _headers(result.messages),
        );
      });

  @override
  Future<List<RemoteHeader>> fetchOlder(
    String path,
    int beforeUid, {
    int count = 50,
  }) => _guard((client) async {
    if (beforeUid <= 1) return const [];
    await _select(client, path);
    final search = await client.uidSearchMessages(
      searchCriteria: 'UID 1:${beforeUid - 1}',
    );
    final uids =
        (search.matchingSequence?.toList() ?? const <int>[])
            .where((u) => u < beforeUid)
            .toList()
          ..sort();
    if (uids.isEmpty) return const [];
    final page = uids.sublist(uids.length > count ? uids.length - count : 0);
    final result = await client.uidFetchMessages(
      MessageSequence.fromIds(page, isUid: true),
      _headerFetch,
    );
    return _headers(result.messages);
  });

  @override
  Future<List<RemoteHeader>> search(
    String path, {
    String? text,
    bool unreadOnly = false,
    DateTime? since,
    int count = 20,
  }) => _guard((client) async {
    // Select again: the server only reports new mail to a fresh selection.
    _selected = null;
    await _select(client, path);
    final query = SearchQueryBuilder.from(
      text ?? '',
      SearchQueryType.allTextHeaders,
      messageType: unreadOnly ? SearchMessageType.unseen : null,
      since: since,
    );
    if (query.searchTerms.isEmpty) query.add(const SearchTermAll());
    final search = await client.uidSearchMessagesWithQuery(query);
    final uids = (search.matchingSequence?.toList() ?? const <int>[]).toList()
      ..sort();
    if (uids.isEmpty) return const [];
    final result = await client.uidFetchMessages(
      MessageSequence.fromIds(
        uids.sublist(uids.length > count ? uids.length - count : 0),
        isUid: true,
      ),
      _headerFetch,
    );
    return _headers(result.messages);
  });

  List<RemoteHeader> _headers(List<MimeMessage> messages) {
    final out = <RemoteHeader>[];
    for (final m in messages) {
      final uid = m.uid;
      if (uid == null) continue;
      final env = m.envelope;
      final from = (env?.from ?? m.from)?.firstOrNull;
      final replyTo = env?.replyTo?.firstOrNull;
      out.add(
        RemoteHeader(
          uid: uid,
          subject: env?.subject ?? m.decodeSubject() ?? '',
          from: _contact(from),
          to: [for (final a in env?.to ?? const <MailAddress>[]) _contact(a)],
          cc: [for (final a in env?.cc ?? const <MailAddress>[]) _contact(a)],
          replyTo: replyTo == null || replyTo.email == from?.email
              ? null
              : _contact(replyTo),
          date: (env?.date ?? m.decodeDate() ?? DateTime.now()).toLocal(),
          seen: m.isSeen,
          flagged: m.isFlagged,
          answered: m.isAnswered,
          hasAttachments: _safeHasAttachments(m),
          messageId: env?.messageId,
          references: m.getHeaderValue('references')?.trim(),
          size: m.size ?? 0,
        ),
      );
    }
    return out;
  }

  static bool _safeHasAttachments(MimeMessage m) {
    try {
      return m.hasAttachments();
    } catch (_) {
      return false;
    }
  }

  static MailContact _contact(MailAddress? a) => a == null
      ? const MailContact('', '')
      : MailContact(a.personalName ?? '', a.email);

  Future<MimeMessage> _fetchFull(
    ImapClient client,
    String path,
    int uid,
  ) async {
    await _select(client, path);
    final result = await client.uidFetchMessage(uid, 'BODY.PEEK[]');
    final message = result.messages.firstOrNull;
    if (message == null) throw const MailServerException('Message is gone');
    return message;
  }

  @override
  Future<RemoteBody> fetchBody(String path, int uid) => _guard((client) async {
    final message = await _fetchFull(client, path, uid);
    final attachments = <MailAttachment>[];
    for (final info in message.findContentInfo()) {
      attachments.add(
        MailAttachment(
          fetchId: info.fetchId,
          fileName: info.fileName ?? 'attachment',
          mimeType: info.mediaType?.text ?? 'application/octet-stream',
          size: info.size,
        ),
      );
    }
    final inline = <String, String>{};
    var inlineBytes = 0;
    for (final part in message.allPartsFlat) {
      final cid = part.getHeaderValue('content-id');
      final type = part.mediaType;
      if (cid == null || type.top != MediaToptype.image) continue;
      if (type.text.toLowerCase().contains('svg')) continue;
      final bytes = part.decodeContentBinary();
      if (bytes == null) continue;
      inlineBytes += bytes.length;
      if (inlineBytes > _maxInlineImageBytes) break;
      inline[MailHtmlSanitizer.cidKey(cid)] =
          'data:${type.text};base64,${base64Encode(bytes)}';
    }
    return RemoteBody(
      html: message.decodeTextHtmlPart(),
      text: message.decodeTextPlainPart(),
      attachments: attachments,
      inlineImages: inline,
    );
  });

  @override
  Future<Uint8List> fetchAttachment(String path, int uid, String fetchId) =>
      _guard((client) async {
        final message = await _fetchFull(client, path, uid);
        final bytes = message.getPart(fetchId)?.decodeContentBinary();
        if (bytes == null) {
          throw const MailServerException('Attachment not found');
        }
        return bytes;
      });

  @override
  Future<void> setFlags(
    String path,
    List<int> uids, {
    bool? seen,
    bool? flagged,
    bool? answered,
  }) => _guard((client) async {
    if (uids.isEmpty) return;
    await _select(client, path);
    final seq = MessageSequence.fromIds(uids, isUid: true);
    if (seen == true) await client.uidMarkSeen(seq);
    if (seen == false) await client.uidMarkUnseen(seq);
    if (flagged == true) await client.uidMarkFlagged(seq);
    if (flagged == false) await client.uidMarkUnflagged(seq);
    if (answered == true) await client.uidMarkAnswered(seq);
    if (answered == false) await client.uidMarkUnanswered(seq);
  });

  @override
  Future<void> move(String path, List<int> uids, String targetPath) =>
      _guard((client) async {
        if (uids.isEmpty) return;
        await _select(client, path);
        final seq = MessageSequence.fromIds(uids, isUid: true);
        final target = _boxes[targetPath];
        if (client.serverInfo.supports('MOVE')) {
          await client.uidMove(
            seq,
            targetMailbox: target,
            targetMailboxPath: target == null ? targetPath : null,
          );
        } else {
          await client.uidCopy(
            seq,
            targetMailbox: target,
            targetMailboxPath: target == null ? targetPath : null,
          );
          await client.uidMarkDeleted(seq);
          await _expunge(client, seq);
        }
      });

  @override
  Future<void> deletePermanently(String path, List<int> uids) =>
      _guard((client) async {
        if (uids.isEmpty) return;
        await _select(client, path);
        final seq = MessageSequence.fromIds(uids, isUid: true);
        await client.uidMarkDeleted(seq);
        await _expunge(client, seq);
      });

  Future<void> _expunge(ImapClient client, MessageSequence seq) async {
    if (client.serverInfo.supportsUidPlus) {
      await client.uidExpunge(seq);
    } else {
      await client.expunge();
    }
  }

  @override
  Future<void> send(
    OutgoingMail mail, {
    required MailContact from,
    String? sentFolderPath,
  }) async {
    final message = _build(mail, from);
    await _sendSmtp(message, from);
    if (sentFolderPath == null) return;
    try {
      await _guard((client) async {
        final target = _boxes[sentFolderPath];
        await client.appendMessage(
          message,
          flags: [MessageFlags.seen],
          targetMailbox: target,
          targetMailboxPath: target == null ? sentFolderPath : null,
        );
        _selected = null;
      });
    } on Object {
      // The mail went out; a missing copy in Sent must not report a failure.
    }
  }

  MimeMessage _build(OutgoingMail mail, MailContact from) {
    MailAddress address(MailContact c) =>
        MailAddress(c.name.isEmpty ? null : c.name, c.email);
    final builder = MessageBuilder()
      ..from = [address(from)]
      ..to = [for (final c in mail.to) address(c)]
      ..cc = mail.cc.isEmpty ? null : [for (final c in mail.cc) address(c)]
      ..bcc = mail.bcc.isEmpty ? null : [for (final c in mail.bcc) address(c)]
      ..subject = mail.subject;
    if (mail.inReplyTo != null) {
      builder.setHeader(MailConventions.headerInReplyTo, mail.inReplyTo);
      final refs = [
        if (mail.references != null && mail.references!.isNotEmpty)
          mail.references!,
        mail.inReplyTo!,
      ].join(' ');
      builder.setHeader(MailConventions.headerReferences, refs);
    }
    if (mail.attachments.isEmpty) {
      builder.addTextPlain(mail.text);
    } else {
      builder.addTextPlain(mail.text);
      for (final a in mail.attachments) {
        builder.addBinary(
          a.bytes,
          MediaType.guessFromFileName(a.fileName),
          filename: a.fileName,
        );
      }
    }
    return builder.buildMimeMessage();
  }

  Future<void> _sendSmtp(MimeMessage message, MailContact from) async {
    final implicitTls = _settings.smtpPort == 465;
    final client = SmtpClient(
      'luma.local',
      onBadCertificate: _refuseBadCertificate,
    );
    try {
      await client.connectToServer(
        _settings.smtpHost,
        _settings.smtpPort,
        isSecure: implicitTls,
        timeout: _timeout,
      );
      await client.ehlo();
      if (!implicitTls) {
        if (!client.serverInfo.supportsStartTls) {
          throw const MailConnectionException('STARTTLS not offered');
        }
        await client.startTls();
      }
      final credential = await _credential();
      try {
        if (_oauth) {
          await client.authenticate(
            _settings.username,
            credential,
            AuthMechanism.xoauth2,
          );
        } else if (client.serverInfo.supportsAuth(AuthMechanism.plain)) {
          await client.authenticate(_settings.username, credential);
        } else {
          await client.authenticate(
            _settings.username,
            credential,
            AuthMechanism.login,
          );
        }
      } on SmtpException catch (e) {
        throw MailAuthException(e.message);
      }
      await client.sendMessage(
        message,
        from: MailAddress(null, from.email),
        use8BitEncoding: client.serverInfo.supports8BitMime,
      );
    } on MailAuthException {
      rethrow;
    } on MailConnectionException {
      rethrow;
    } on MailServerException {
      rethrow;
    } on SmtpException catch (e) {
      throw MailServerException(e.message);
    } on Object catch (e) {
      throw MailConnectionException('$e');
    } finally {
      try {
        await client.quit();
      } catch (_) {}
      try {
        await client.disconnect();
      } catch (_) {}
    }
  }

  static Future<void> _quietDisconnect(ImapClient client) async {
    try {
      await client.disconnect();
    } catch (_) {}
  }

  @override
  Future<void> close() async {
    final client = _imap;
    _imap = null;
    _selected = null;
    if (client == null) return;
    try {
      await client.logout();
    } catch (_) {}
    await _quietDisconnect(client);
  }
}
