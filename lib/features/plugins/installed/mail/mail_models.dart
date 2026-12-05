import 'dart:convert';
import 'dart:typed_data';

/// What a folder is for, from the server's special-use flags. Drives the
/// order and the icon in the folder pane, and where Delete moves mail.
enum MailFolderRole {
  inbox,
  drafts,
  sent,
  archive,
  junk,
  trash,
  other;

  static MailFolderRole parse(String value) => MailFolderRole.values.firstWhere(
    (r) => r.name == value,
    orElse: () => MailFolderRole.other,
  );
}

/// How an account proves itself to its provider.
enum MailAuthKind {
  /// A password typed by the user; for Gmail, Yahoo and iCloud an app password.
  password,

  /// Microsoft sign-in (OAuth 2). The stored secret is a refresh token.
  microsoft;

  static MailAuthKind parse(String value) => MailAuthKind.values.firstWhere(
    (k) => k.name == value,
    orElse: () => MailAuthKind.password,
  );
}

/// A name and an address, as shown in the message list and the headers.
class MailContact {
  const MailContact(this.name, this.email);

  final String name;
  final String email;

  String get label => name.trim().isEmpty ? email : name;

  Map<String, String> toJson() => {'n': name, 'e': email};

  static MailContact fromJson(Object? json) {
    if (json is! Map) return const MailContact('', '');
    return MailContact('${json['n'] ?? ''}', '${json['e'] ?? ''}');
  }

  static String encodeList(List<MailContact> list) =>
      jsonEncode([for (final c in list) c.toJson()]);

  static List<MailContact> decodeList(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return const [];
      return [for (final item in list) fromJson(item)];
    } catch (_) {
      return const [];
    }
  }

  @override
  bool operator ==(Object other) =>
      other is MailContact && other.name == name && other.email == email;

  @override
  int get hashCode => Object.hash(name, email);
}

/// The server settings for one account, before it is saved.
class MailServerSettings {
  const MailServerSettings({
    required this.displayName,
    required this.email,
    required this.username,
    required this.imapHost,
    required this.imapPort,
    required this.smtpHost,
    required this.smtpPort,
    this.providerSavesSent = false,
    this.authKind = MailAuthKind.password,
  });

  final String displayName;
  final String email;
  final String username;
  final String imapHost;
  final int imapPort;
  final String smtpHost;
  final int smtpPort;

  /// Gmail and Outlook file a copy of everything sent over SMTP in Sent
  /// themselves; appending our own copy there would show every mail twice.
  final bool providerSavesSent;

  final MailAuthKind authKind;

  /// The servers Microsoft gives mail apps that sign in with OAuth; the same
  /// for Outlook.com and Microsoft 365.
  static MailServerSettings microsoft({
    required String displayName,
    required String email,
  }) => MailServerSettings(
    displayName: displayName,
    email: email,
    username: email,
    imapHost: 'outlook.office365.com',
    imapPort: 993,
    smtpHost: 'smtp.office365.com',
    smtpPort: 587,
    providerSavesSent: true,
    authKind: MailAuthKind.microsoft,
  );
}

/// A known provider's servers, so most people only type an address and an
/// app password. Looked up from the address's domain on this device; no
/// autoconfig request goes out to a third party.
class MailProviderPreset {
  const MailProviderPreset({
    required this.name,
    required this.domains,
    required this.imapHost,
    required this.smtpHost,
    this.imapPort = 993,
    this.smtpPort = 465,
    this.savesSent = false,
    this.appPasswordUrl,
    this.auth = MailAuthKind.password,
  });

  final String name;
  final List<String> domains;
  final String imapHost;
  final int imapPort;
  final String smtpHost;
  final int smtpPort;
  final bool savesSent;
  final String? appPasswordUrl;

  /// [MailAuthKind.microsoft] for providers that no longer take passwords.
  final MailAuthKind auth;

  static const gmail = MailProviderPreset(
    name: 'Gmail',
    domains: ['gmail.com', 'googlemail.com'],
    imapHost: 'imap.gmail.com',
    smtpHost: 'smtp.gmail.com',
    savesSent: true,
    appPasswordUrl: 'https://myaccount.google.com/apppasswords',
  );

  static const outlook = MailProviderPreset(
    name: 'Outlook',
    domains: [
      'outlook.com',
      'hotmail.com',
      'live.com',
      'msn.com',
      'passport.com',
      'outlook.be',
      'outlook.nl',
      'hotmail.nl',
      'live.nl',
      'hotmail.be',
      'live.be',
      'outlook.fr',
      'hotmail.fr',
      'live.fr',
      'outlook.es',
      'hotmail.es',
      'outlook.de',
      'hotmail.de',
      'hotmail.co.uk',
      'live.co.uk',
      'outlook.it',
      'hotmail.it',
    ],
    imapHost: 'outlook.office365.com',
    smtpHost: 'smtp.office365.com',
    smtpPort: 587,
    savesSent: true,
    auth: MailAuthKind.microsoft,
  );

  static const all = [
    gmail,
    outlook,
    MailProviderPreset(
      name: 'iCloud',
      domains: ['icloud.com', 'me.com', 'mac.com'],
      imapHost: 'imap.mail.me.com',
      smtpHost: 'smtp.mail.me.com',
      smtpPort: 587,
      appPasswordUrl: 'https://account.apple.com',
    ),
    MailProviderPreset(
      name: 'Yahoo',
      domains: ['yahoo.com', 'ymail.com'],
      imapHost: 'imap.mail.yahoo.com',
      smtpHost: 'smtp.mail.yahoo.com',
      appPasswordUrl: 'https://login.yahoo.com/account/security',
    ),
    MailProviderPreset(
      name: 'Fastmail',
      domains: ['fastmail.com', 'fastmail.fm'],
      imapHost: 'imap.fastmail.com',
      smtpHost: 'smtp.fastmail.com',
      appPasswordUrl: 'https://app.fastmail.com/settings/security/apps',
    ),
    MailProviderPreset(
      name: 'GMX',
      domains: ['gmx.com', 'gmx.net', 'gmx.de'],
      imapHost: 'imap.gmx.net',
      smtpHost: 'mail.gmx.net',
      smtpPort: 587,
    ),
    MailProviderPreset(
      name: 'Zoho',
      domains: ['zoho.com', 'zohomail.com'],
      imapHost: 'imap.zoho.com',
      smtpHost: 'smtp.zoho.com',
    ),
    MailProviderPreset(
      name: 'AOL',
      domains: ['aol.com'],
      imapHost: 'imap.aol.com',
      smtpHost: 'smtp.aol.com',
    ),
  ];

  static MailProviderPreset? forEmail(String email) {
    final at = email.lastIndexOf('@');
    if (at < 0) return null;
    final domain = email.substring(at + 1).trim().toLowerCase();
    for (final preset in all) {
      if (preset.domains.contains(domain)) return preset;
    }
    return null;
  }

  /// The usual `imap.<domain>` / `smtp.<domain>` guess for a domain luma
  /// has no preset for; the advanced fields let the user correct it.
  static ({String imap, String smtp}) guessHosts(String email) {
    final at = email.lastIndexOf('@');
    final domain = at < 0 ? '' : email.substring(at + 1).trim().toLowerCase();
    return (imap: 'imap.$domain', smtp: 'smtp.$domain');
  }
}

/// One cached message as the list and reading pane see it.
class MailMessageSummary {
  const MailMessageSummary({
    required this.accountId,
    required this.folderPath,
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
  });

  final String accountId;
  final String folderPath;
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

  String get key => '$accountId|$folderPath|$uid';
}

/// An attachment's metadata. The bytes are fetched from the server only
/// when the user saves it, and are never opened automatically.
class MailAttachment {
  const MailAttachment({
    required this.fetchId,
    required this.fileName,
    required this.mimeType,
    required this.size,
  });

  final String fetchId;
  final String fileName;
  final String mimeType;
  final int? size;

  Map<String, Object?> toJson() => {
    'id': fetchId,
    'name': fileName,
    'type': mimeType,
    'size': size,
  };

  static MailAttachment fromJson(Map<String, Object?> json) => MailAttachment(
    fetchId: '${json['id']}',
    fileName: '${json['name'] ?? ''}',
    mimeType: '${json['type'] ?? 'application/octet-stream'}',
    size: json['size'] is int ? json['size'] as int : null,
  );

  static String encodeList(List<MailAttachment> list) =>
      jsonEncode([for (final a in list) a.toJson()]);

  static List<MailAttachment> decodeList(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw);
      if (list is! List) return const [];
      return [
        for (final item in list)
          if (item is Map<String, Object?>) fromJson(item),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// File types that run code when opened. Saving them still works, but the
  /// reading pane warns first.
  static const _riskyExtensions = {
    'exe',
    'msi',
    'bat',
    'cmd',
    'com',
    'scr',
    'pif',
    'vbs',
    'vbe',
    'js',
    'jse',
    'wsf',
    'wsh',
    'ps1',
    'psm1',
    'hta',
    'cpl',
    'msc',
    'jar',
    'lnk',
    'reg',
    'dll',
    'apk',
    'sh',
    'docm',
    'xlsm',
    'pptm',
    'iso',
    'img',
    'vhd',
    'vhdx',
    'appx',
    'msix',
    'msp',
    'scf',
    'url',
    'chm',
    'inf',
  };

  bool get isRisky {
    final dot = fileName.lastIndexOf('.');
    if (dot < 0) return false;
    return _riskyExtensions.contains(fileName.substring(dot + 1).toLowerCase());
  }
}

/// A message's content once opened.
class MailBody {
  const MailBody({
    required this.html,
    required this.text,
    required this.attachments,
  });

  final String? html;
  final String? text;
  final List<MailAttachment> attachments;
}

/// A file picked to go out with a message.
class OutgoingAttachment {
  const OutgoingAttachment({required this.fileName, required this.bytes});

  final String fileName;
  final Uint8List bytes;
}

/// A message the user wrote. Plain text only: luma never builds HTML mail,
/// so there is no editor that could be tricked into sending markup.
class OutgoingMail {
  const OutgoingMail({
    required this.to,
    this.cc = const [],
    this.bcc = const [],
    required this.subject,
    required this.text,
    this.attachments = const [],
    this.inReplyTo,
    this.references,
    this.replyingTo,
  });

  final List<MailContact> to;
  final List<MailContact> cc;
  final List<MailContact> bcc;
  final String subject;
  final String text;
  final List<OutgoingAttachment> attachments;
  final String? inReplyTo;
  final String? references;

  /// The cached message being answered, so it can be marked as answered.
  final MailMessageSummary? replyingTo;
}

/// Splits `Ann <ann@x.com>, bob@y.com` into contacts. Anything without a
/// plausible address is returned in [invalid] so the composer can say so.
({List<MailContact> contacts, List<String> invalid}) parseAddressList(
  String raw,
) {
  final contacts = <MailContact>[];
  final invalid = <String>[];
  for (final part in raw.split(RegExp(r'[,;]'))) {
    final item = part.trim();
    if (item.isEmpty) continue;
    final angle = RegExp(r'^(.*)<([^<>]+)>$').firstMatch(item);
    final name = angle == null
        ? ''
        : angle.group(1)!.trim().replaceAll(RegExp(r'^"|"$'), '');
    final email = (angle == null ? item : angle.group(2)!).trim();
    if (isPlausibleEmail(email)) {
      contacts.add(MailContact(name, email));
    } else {
      invalid.add(item);
    }
  }
  return (contacts: contacts, invalid: invalid);
}

bool isPlausibleEmail(String value) =>
    RegExp(r'^[^\s@<>,;"]+@[^\s@<>,;"]+\.[^\s@<>,;"]+$').hasMatch(value);
