import 'dart:typed_data';

import 'mail_models.dart';

/// The provider refused the username or password.
class MailAuthException implements Exception {
  const MailAuthException([this.detail]);
  final String? detail;
  @override
  String toString() => 'MailAuthException: ${detail ?? ''}';
}

/// The server could not be reached, the connection broke, or it would not
/// talk over an encrypted connection.
class MailConnectionException implements Exception {
  const MailConnectionException([this.detail]);
  final String? detail;
  @override
  String toString() => 'MailConnectionException: ${detail ?? ''}';
}

/// The server answered, but refused the request.
class MailServerException implements Exception {
  const MailServerException([this.detail]);
  final String? detail;
  @override
  String toString() => 'MailServerException: ${detail ?? ''}';
}

class RemoteFolder {
  const RemoteFolder({
    required this.path,
    required this.name,
    required this.role,
    this.selectable = true,
  });

  final String path;
  final String name;
  final MailFolderRole role;
  final bool selectable;
}

class RemoteHeader {
  const RemoteHeader({
    required this.uid,
    required this.subject,
    required this.from,
    required this.to,
    required this.cc,
    required this.date,
    required this.seen,
    required this.flagged,
    required this.answered,
    required this.hasAttachments,
    this.replyTo,
    this.messageId,
    this.references,
    this.size = 0,
  });

  final int uid;
  final String subject;
  final MailContact from;
  final List<MailContact> to;
  final List<MailContact> cc;
  final MailContact? replyTo;
  final DateTime date;
  final bool seen;
  final bool flagged;
  final bool answered;
  final bool hasAttachments;
  final String? messageId;
  final String? references;
  final int size;
}

/// What a folder holds right now, plus the newest headers in it.
class FolderSnapshot {
  const FolderSnapshot({
    required this.uidValidity,
    required this.total,
    required this.unread,
    required this.headers,
  });

  final int? uidValidity;
  final int total;
  final int unread;

  /// Newest last, as the server numbers them.
  final List<RemoteHeader> headers;
}

class RemoteBody {
  const RemoteBody({
    required this.html,
    required this.text,
    required this.attachments,
    this.inlineImages = const {},
  });

  final String? html;
  final String? text;
  final List<MailAttachment> attachments;

  /// Content-ID (see [MailHtmlSanitizer.cidKey]) → `data:` URI, for the
  /// pictures a mail carries inside itself.
  final Map<String, String> inlineImages;
}

/// One account's connection to its mail provider. Everything goes straight
/// from this device to the provider over TLS; nothing passes through luma.
abstract class MailTransport {
  /// Logs in. Throws [MailAuthException] on a wrong password and
  /// [MailConnectionException] when the server cannot be reached securely.
  Future<void> connect();

  Future<List<RemoteFolder>> listFolders();

  /// Selects [path] and returns the newest [count] headers.
  Future<FolderSnapshot> fetchLatest(String path, {int count = 50});

  /// Headers with a UID below [beforeUid], newest [count] of them.
  Future<List<RemoteHeader>> fetchOlder(
    String path,
    int beforeUid, {
    int count = 50,
  });

  /// The newest [count] headers in [path] that match everything given: words
  /// anywhere in the mail, still unread, and no older than [since].
  Future<List<RemoteHeader>> search(
    String path, {
    String? text,
    bool unreadOnly = false,
    DateTime? since,
    int count = 20,
  });

  Future<RemoteBody> fetchBody(String path, int uid);

  Future<Uint8List> fetchAttachment(String path, int uid, String fetchId);

  Future<void> setFlags(
    String path,
    List<int> uids, {
    bool? seen,
    bool? flagged,
    bool? answered,
  });

  Future<void> move(String path, List<int> uids, String targetPath);

  Future<void> deletePermanently(String path, List<int> uids);

  /// Sends over SMTP and, when [sentFolderPath] is given, files a copy there.
  Future<void> send(
    OutgoingMail mail, {
    required MailContact from,
    String? sentFolderPath,
  });

  Future<void> close();
}

/// A transport whose secret can change while it runs: Microsoft replaces
/// the refresh token on every refresh, and the old one stops working.
abstract interface class MailSecretRotation {
  String get currentSecret;
}

/// [secret] is the password, or for [MailAuthKind.microsoft] the refresh
/// token.
typedef MailTransportFactory =
    MailTransport Function(MailServerSettings settings, String secret);
