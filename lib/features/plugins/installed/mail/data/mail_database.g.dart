// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'mail_database.dart';

// ignore_for_file: type=lint
class $MailAccountsTable extends MailAccounts
    with TableInfo<$MailAccountsTable, MailAccount> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MailAccountsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _displayNameMeta = const VerificationMeta(
    'displayName',
  );
  @override
  late final GeneratedColumn<String> displayName = GeneratedColumn<String>(
    'display_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _emailMeta = const VerificationMeta('email');
  @override
  late final GeneratedColumn<String> email = GeneratedColumn<String>(
    'email',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _usernameMeta = const VerificationMeta(
    'username',
  );
  @override
  late final GeneratedColumn<String> username = GeneratedColumn<String>(
    'username',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _imapHostMeta = const VerificationMeta(
    'imapHost',
  );
  @override
  late final GeneratedColumn<String> imapHost = GeneratedColumn<String>(
    'imap_host',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _imapPortMeta = const VerificationMeta(
    'imapPort',
  );
  @override
  late final GeneratedColumn<int> imapPort = GeneratedColumn<int>(
    'imap_port',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _smtpHostMeta = const VerificationMeta(
    'smtpHost',
  );
  @override
  late final GeneratedColumn<String> smtpHost = GeneratedColumn<String>(
    'smtp_host',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _smtpPortMeta = const VerificationMeta(
    'smtpPort',
  );
  @override
  late final GeneratedColumn<int> smtpPort = GeneratedColumn<int>(
    'smtp_port',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _providerSavesSentMeta = const VerificationMeta(
    'providerSavesSent',
  );
  @override
  late final GeneratedColumn<bool> providerSavesSent = GeneratedColumn<bool>(
    'provider_saves_sent',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("provider_saves_sent" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _authKindMeta = const VerificationMeta(
    'authKind',
  );
  @override
  late final GeneratedColumn<String> authKind = GeneratedColumn<String>(
    'auth_kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('password'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    displayName,
    email,
    username,
    imapHost,
    imapPort,
    smtpHost,
    smtpPort,
    providerSavesSent,
    createdAt,
    authKind,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'mail_accounts';
  @override
  VerificationContext validateIntegrity(
    Insertable<MailAccount> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('display_name')) {
      context.handle(
        _displayNameMeta,
        displayName.isAcceptableOrUnknown(
          data['display_name']!,
          _displayNameMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_displayNameMeta);
    }
    if (data.containsKey('email')) {
      context.handle(
        _emailMeta,
        email.isAcceptableOrUnknown(data['email']!, _emailMeta),
      );
    } else if (isInserting) {
      context.missing(_emailMeta);
    }
    if (data.containsKey('username')) {
      context.handle(
        _usernameMeta,
        username.isAcceptableOrUnknown(data['username']!, _usernameMeta),
      );
    } else if (isInserting) {
      context.missing(_usernameMeta);
    }
    if (data.containsKey('imap_host')) {
      context.handle(
        _imapHostMeta,
        imapHost.isAcceptableOrUnknown(data['imap_host']!, _imapHostMeta),
      );
    } else if (isInserting) {
      context.missing(_imapHostMeta);
    }
    if (data.containsKey('imap_port')) {
      context.handle(
        _imapPortMeta,
        imapPort.isAcceptableOrUnknown(data['imap_port']!, _imapPortMeta),
      );
    } else if (isInserting) {
      context.missing(_imapPortMeta);
    }
    if (data.containsKey('smtp_host')) {
      context.handle(
        _smtpHostMeta,
        smtpHost.isAcceptableOrUnknown(data['smtp_host']!, _smtpHostMeta),
      );
    } else if (isInserting) {
      context.missing(_smtpHostMeta);
    }
    if (data.containsKey('smtp_port')) {
      context.handle(
        _smtpPortMeta,
        smtpPort.isAcceptableOrUnknown(data['smtp_port']!, _smtpPortMeta),
      );
    } else if (isInserting) {
      context.missing(_smtpPortMeta);
    }
    if (data.containsKey('provider_saves_sent')) {
      context.handle(
        _providerSavesSentMeta,
        providerSavesSent.isAcceptableOrUnknown(
          data['provider_saves_sent']!,
          _providerSavesSentMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('auth_kind')) {
      context.handle(
        _authKindMeta,
        authKind.isAcceptableOrUnknown(data['auth_kind']!, _authKindMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  MailAccount map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MailAccount(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      displayName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}display_name'],
      )!,
      email: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}email'],
      )!,
      username: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}username'],
      )!,
      imapHost: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}imap_host'],
      )!,
      imapPort: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}imap_port'],
      )!,
      smtpHost: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}smtp_host'],
      )!,
      smtpPort: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}smtp_port'],
      )!,
      providerSavesSent: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}provider_saves_sent'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      authKind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}auth_kind'],
      )!,
    );
  }

  @override
  $MailAccountsTable createAlias(String alias) {
    return $MailAccountsTable(attachedDatabase, alias);
  }
}

class MailAccount extends DataClass implements Insertable<MailAccount> {
  final String id;
  final String displayName;
  final String email;
  final String username;
  final String imapHost;
  final int imapPort;
  final String smtpHost;
  final int smtpPort;
  final bool providerSavesSent;
  final DateTime createdAt;

  /// A MailAuthKind name: 'password' or 'microsoft'.
  final String authKind;
  const MailAccount({
    required this.id,
    required this.displayName,
    required this.email,
    required this.username,
    required this.imapHost,
    required this.imapPort,
    required this.smtpHost,
    required this.smtpPort,
    required this.providerSavesSent,
    required this.createdAt,
    required this.authKind,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['display_name'] = Variable<String>(displayName);
    map['email'] = Variable<String>(email);
    map['username'] = Variable<String>(username);
    map['imap_host'] = Variable<String>(imapHost);
    map['imap_port'] = Variable<int>(imapPort);
    map['smtp_host'] = Variable<String>(smtpHost);
    map['smtp_port'] = Variable<int>(smtpPort);
    map['provider_saves_sent'] = Variable<bool>(providerSavesSent);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['auth_kind'] = Variable<String>(authKind);
    return map;
  }

  MailAccountsCompanion toCompanion(bool nullToAbsent) {
    return MailAccountsCompanion(
      id: Value(id),
      displayName: Value(displayName),
      email: Value(email),
      username: Value(username),
      imapHost: Value(imapHost),
      imapPort: Value(imapPort),
      smtpHost: Value(smtpHost),
      smtpPort: Value(smtpPort),
      providerSavesSent: Value(providerSavesSent),
      createdAt: Value(createdAt),
      authKind: Value(authKind),
    );
  }

  factory MailAccount.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MailAccount(
      id: serializer.fromJson<String>(json['id']),
      displayName: serializer.fromJson<String>(json['displayName']),
      email: serializer.fromJson<String>(json['email']),
      username: serializer.fromJson<String>(json['username']),
      imapHost: serializer.fromJson<String>(json['imapHost']),
      imapPort: serializer.fromJson<int>(json['imapPort']),
      smtpHost: serializer.fromJson<String>(json['smtpHost']),
      smtpPort: serializer.fromJson<int>(json['smtpPort']),
      providerSavesSent: serializer.fromJson<bool>(json['providerSavesSent']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      authKind: serializer.fromJson<String>(json['authKind']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'displayName': serializer.toJson<String>(displayName),
      'email': serializer.toJson<String>(email),
      'username': serializer.toJson<String>(username),
      'imapHost': serializer.toJson<String>(imapHost),
      'imapPort': serializer.toJson<int>(imapPort),
      'smtpHost': serializer.toJson<String>(smtpHost),
      'smtpPort': serializer.toJson<int>(smtpPort),
      'providerSavesSent': serializer.toJson<bool>(providerSavesSent),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'authKind': serializer.toJson<String>(authKind),
    };
  }

  MailAccount copyWith({
    String? id,
    String? displayName,
    String? email,
    String? username,
    String? imapHost,
    int? imapPort,
    String? smtpHost,
    int? smtpPort,
    bool? providerSavesSent,
    DateTime? createdAt,
    String? authKind,
  }) => MailAccount(
    id: id ?? this.id,
    displayName: displayName ?? this.displayName,
    email: email ?? this.email,
    username: username ?? this.username,
    imapHost: imapHost ?? this.imapHost,
    imapPort: imapPort ?? this.imapPort,
    smtpHost: smtpHost ?? this.smtpHost,
    smtpPort: smtpPort ?? this.smtpPort,
    providerSavesSent: providerSavesSent ?? this.providerSavesSent,
    createdAt: createdAt ?? this.createdAt,
    authKind: authKind ?? this.authKind,
  );
  MailAccount copyWithCompanion(MailAccountsCompanion data) {
    return MailAccount(
      id: data.id.present ? data.id.value : this.id,
      displayName: data.displayName.present
          ? data.displayName.value
          : this.displayName,
      email: data.email.present ? data.email.value : this.email,
      username: data.username.present ? data.username.value : this.username,
      imapHost: data.imapHost.present ? data.imapHost.value : this.imapHost,
      imapPort: data.imapPort.present ? data.imapPort.value : this.imapPort,
      smtpHost: data.smtpHost.present ? data.smtpHost.value : this.smtpHost,
      smtpPort: data.smtpPort.present ? data.smtpPort.value : this.smtpPort,
      providerSavesSent: data.providerSavesSent.present
          ? data.providerSavesSent.value
          : this.providerSavesSent,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      authKind: data.authKind.present ? data.authKind.value : this.authKind,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MailAccount(')
          ..write('id: $id, ')
          ..write('displayName: $displayName, ')
          ..write('email: $email, ')
          ..write('username: $username, ')
          ..write('imapHost: $imapHost, ')
          ..write('imapPort: $imapPort, ')
          ..write('smtpHost: $smtpHost, ')
          ..write('smtpPort: $smtpPort, ')
          ..write('providerSavesSent: $providerSavesSent, ')
          ..write('createdAt: $createdAt, ')
          ..write('authKind: $authKind')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    displayName,
    email,
    username,
    imapHost,
    imapPort,
    smtpHost,
    smtpPort,
    providerSavesSent,
    createdAt,
    authKind,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MailAccount &&
          other.id == this.id &&
          other.displayName == this.displayName &&
          other.email == this.email &&
          other.username == this.username &&
          other.imapHost == this.imapHost &&
          other.imapPort == this.imapPort &&
          other.smtpHost == this.smtpHost &&
          other.smtpPort == this.smtpPort &&
          other.providerSavesSent == this.providerSavesSent &&
          other.createdAt == this.createdAt &&
          other.authKind == this.authKind);
}

class MailAccountsCompanion extends UpdateCompanion<MailAccount> {
  final Value<String> id;
  final Value<String> displayName;
  final Value<String> email;
  final Value<String> username;
  final Value<String> imapHost;
  final Value<int> imapPort;
  final Value<String> smtpHost;
  final Value<int> smtpPort;
  final Value<bool> providerSavesSent;
  final Value<DateTime> createdAt;
  final Value<String> authKind;
  final Value<int> rowid;
  const MailAccountsCompanion({
    this.id = const Value.absent(),
    this.displayName = const Value.absent(),
    this.email = const Value.absent(),
    this.username = const Value.absent(),
    this.imapHost = const Value.absent(),
    this.imapPort = const Value.absent(),
    this.smtpHost = const Value.absent(),
    this.smtpPort = const Value.absent(),
    this.providerSavesSent = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.authKind = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MailAccountsCompanion.insert({
    required String id,
    required String displayName,
    required String email,
    required String username,
    required String imapHost,
    required int imapPort,
    required String smtpHost,
    required int smtpPort,
    this.providerSavesSent = const Value.absent(),
    required DateTime createdAt,
    this.authKind = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       displayName = Value(displayName),
       email = Value(email),
       username = Value(username),
       imapHost = Value(imapHost),
       imapPort = Value(imapPort),
       smtpHost = Value(smtpHost),
       smtpPort = Value(smtpPort),
       createdAt = Value(createdAt);
  static Insertable<MailAccount> custom({
    Expression<String>? id,
    Expression<String>? displayName,
    Expression<String>? email,
    Expression<String>? username,
    Expression<String>? imapHost,
    Expression<int>? imapPort,
    Expression<String>? smtpHost,
    Expression<int>? smtpPort,
    Expression<bool>? providerSavesSent,
    Expression<DateTime>? createdAt,
    Expression<String>? authKind,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (displayName != null) 'display_name': displayName,
      if (email != null) 'email': email,
      if (username != null) 'username': username,
      if (imapHost != null) 'imap_host': imapHost,
      if (imapPort != null) 'imap_port': imapPort,
      if (smtpHost != null) 'smtp_host': smtpHost,
      if (smtpPort != null) 'smtp_port': smtpPort,
      if (providerSavesSent != null) 'provider_saves_sent': providerSavesSent,
      if (createdAt != null) 'created_at': createdAt,
      if (authKind != null) 'auth_kind': authKind,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MailAccountsCompanion copyWith({
    Value<String>? id,
    Value<String>? displayName,
    Value<String>? email,
    Value<String>? username,
    Value<String>? imapHost,
    Value<int>? imapPort,
    Value<String>? smtpHost,
    Value<int>? smtpPort,
    Value<bool>? providerSavesSent,
    Value<DateTime>? createdAt,
    Value<String>? authKind,
    Value<int>? rowid,
  }) {
    return MailAccountsCompanion(
      id: id ?? this.id,
      displayName: displayName ?? this.displayName,
      email: email ?? this.email,
      username: username ?? this.username,
      imapHost: imapHost ?? this.imapHost,
      imapPort: imapPort ?? this.imapPort,
      smtpHost: smtpHost ?? this.smtpHost,
      smtpPort: smtpPort ?? this.smtpPort,
      providerSavesSent: providerSavesSent ?? this.providerSavesSent,
      createdAt: createdAt ?? this.createdAt,
      authKind: authKind ?? this.authKind,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (displayName.present) {
      map['display_name'] = Variable<String>(displayName.value);
    }
    if (email.present) {
      map['email'] = Variable<String>(email.value);
    }
    if (username.present) {
      map['username'] = Variable<String>(username.value);
    }
    if (imapHost.present) {
      map['imap_host'] = Variable<String>(imapHost.value);
    }
    if (imapPort.present) {
      map['imap_port'] = Variable<int>(imapPort.value);
    }
    if (smtpHost.present) {
      map['smtp_host'] = Variable<String>(smtpHost.value);
    }
    if (smtpPort.present) {
      map['smtp_port'] = Variable<int>(smtpPort.value);
    }
    if (providerSavesSent.present) {
      map['provider_saves_sent'] = Variable<bool>(providerSavesSent.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (authKind.present) {
      map['auth_kind'] = Variable<String>(authKind.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MailAccountsCompanion(')
          ..write('id: $id, ')
          ..write('displayName: $displayName, ')
          ..write('email: $email, ')
          ..write('username: $username, ')
          ..write('imapHost: $imapHost, ')
          ..write('imapPort: $imapPort, ')
          ..write('smtpHost: $smtpHost, ')
          ..write('smtpPort: $smtpPort, ')
          ..write('providerSavesSent: $providerSavesSent, ')
          ..write('createdAt: $createdAt, ')
          ..write('authKind: $authKind, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MailFoldersTable extends MailFolders
    with TableInfo<$MailFoldersTable, MailFolder> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MailFoldersTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _accountIdMeta = const VerificationMeta(
    'accountId',
  );
  @override
  late final GeneratedColumn<String> accountId = GeneratedColumn<String>(
    'account_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _pathMeta = const VerificationMeta('path');
  @override
  late final GeneratedColumn<String> path = GeneratedColumn<String>(
    'path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _roleMeta = const VerificationMeta('role');
  @override
  late final GeneratedColumn<String> role = GeneratedColumn<String>(
    'role',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _unreadMeta = const VerificationMeta('unread');
  @override
  late final GeneratedColumn<int> unread = GeneratedColumn<int>(
    'unread',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _totalMeta = const VerificationMeta('total');
  @override
  late final GeneratedColumn<int> total = GeneratedColumn<int>(
    'total',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _uidValidityMeta = const VerificationMeta(
    'uidValidity',
  );
  @override
  late final GeneratedColumn<int> uidValidity = GeneratedColumn<int>(
    'uid_validity',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    accountId,
    path,
    name,
    role,
    unread,
    total,
    uidValidity,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'mail_folders';
  @override
  VerificationContext validateIntegrity(
    Insertable<MailFolder> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('account_id')) {
      context.handle(
        _accountIdMeta,
        accountId.isAcceptableOrUnknown(data['account_id']!, _accountIdMeta),
      );
    } else if (isInserting) {
      context.missing(_accountIdMeta);
    }
    if (data.containsKey('path')) {
      context.handle(
        _pathMeta,
        path.isAcceptableOrUnknown(data['path']!, _pathMeta),
      );
    } else if (isInserting) {
      context.missing(_pathMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('role')) {
      context.handle(
        _roleMeta,
        role.isAcceptableOrUnknown(data['role']!, _roleMeta),
      );
    } else if (isInserting) {
      context.missing(_roleMeta);
    }
    if (data.containsKey('unread')) {
      context.handle(
        _unreadMeta,
        unread.isAcceptableOrUnknown(data['unread']!, _unreadMeta),
      );
    }
    if (data.containsKey('total')) {
      context.handle(
        _totalMeta,
        total.isAcceptableOrUnknown(data['total']!, _totalMeta),
      );
    }
    if (data.containsKey('uid_validity')) {
      context.handle(
        _uidValidityMeta,
        uidValidity.isAcceptableOrUnknown(
          data['uid_validity']!,
          _uidValidityMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {accountId, path};
  @override
  MailFolder map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MailFolder(
      accountId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_id'],
      )!,
      path: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}path'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      role: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}role'],
      )!,
      unread: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}unread'],
      )!,
      total: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}total'],
      )!,
      uidValidity: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}uid_validity'],
      ),
    );
  }

  @override
  $MailFoldersTable createAlias(String alias) {
    return $MailFoldersTable(attachedDatabase, alias);
  }
}

class MailFolder extends DataClass implements Insertable<MailFolder> {
  final String accountId;
  final String path;
  final String name;
  final String role;
  final int unread;
  final int total;
  final int? uidValidity;
  const MailFolder({
    required this.accountId,
    required this.path,
    required this.name,
    required this.role,
    required this.unread,
    required this.total,
    this.uidValidity,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['account_id'] = Variable<String>(accountId);
    map['path'] = Variable<String>(path);
    map['name'] = Variable<String>(name);
    map['role'] = Variable<String>(role);
    map['unread'] = Variable<int>(unread);
    map['total'] = Variable<int>(total);
    if (!nullToAbsent || uidValidity != null) {
      map['uid_validity'] = Variable<int>(uidValidity);
    }
    return map;
  }

  MailFoldersCompanion toCompanion(bool nullToAbsent) {
    return MailFoldersCompanion(
      accountId: Value(accountId),
      path: Value(path),
      name: Value(name),
      role: Value(role),
      unread: Value(unread),
      total: Value(total),
      uidValidity: uidValidity == null && nullToAbsent
          ? const Value.absent()
          : Value(uidValidity),
    );
  }

  factory MailFolder.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MailFolder(
      accountId: serializer.fromJson<String>(json['accountId']),
      path: serializer.fromJson<String>(json['path']),
      name: serializer.fromJson<String>(json['name']),
      role: serializer.fromJson<String>(json['role']),
      unread: serializer.fromJson<int>(json['unread']),
      total: serializer.fromJson<int>(json['total']),
      uidValidity: serializer.fromJson<int?>(json['uidValidity']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'accountId': serializer.toJson<String>(accountId),
      'path': serializer.toJson<String>(path),
      'name': serializer.toJson<String>(name),
      'role': serializer.toJson<String>(role),
      'unread': serializer.toJson<int>(unread),
      'total': serializer.toJson<int>(total),
      'uidValidity': serializer.toJson<int?>(uidValidity),
    };
  }

  MailFolder copyWith({
    String? accountId,
    String? path,
    String? name,
    String? role,
    int? unread,
    int? total,
    Value<int?> uidValidity = const Value.absent(),
  }) => MailFolder(
    accountId: accountId ?? this.accountId,
    path: path ?? this.path,
    name: name ?? this.name,
    role: role ?? this.role,
    unread: unread ?? this.unread,
    total: total ?? this.total,
    uidValidity: uidValidity.present ? uidValidity.value : this.uidValidity,
  );
  MailFolder copyWithCompanion(MailFoldersCompanion data) {
    return MailFolder(
      accountId: data.accountId.present ? data.accountId.value : this.accountId,
      path: data.path.present ? data.path.value : this.path,
      name: data.name.present ? data.name.value : this.name,
      role: data.role.present ? data.role.value : this.role,
      unread: data.unread.present ? data.unread.value : this.unread,
      total: data.total.present ? data.total.value : this.total,
      uidValidity: data.uidValidity.present
          ? data.uidValidity.value
          : this.uidValidity,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MailFolder(')
          ..write('accountId: $accountId, ')
          ..write('path: $path, ')
          ..write('name: $name, ')
          ..write('role: $role, ')
          ..write('unread: $unread, ')
          ..write('total: $total, ')
          ..write('uidValidity: $uidValidity')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(accountId, path, name, role, unread, total, uidValidity);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MailFolder &&
          other.accountId == this.accountId &&
          other.path == this.path &&
          other.name == this.name &&
          other.role == this.role &&
          other.unread == this.unread &&
          other.total == this.total &&
          other.uidValidity == this.uidValidity);
}

class MailFoldersCompanion extends UpdateCompanion<MailFolder> {
  final Value<String> accountId;
  final Value<String> path;
  final Value<String> name;
  final Value<String> role;
  final Value<int> unread;
  final Value<int> total;
  final Value<int?> uidValidity;
  final Value<int> rowid;
  const MailFoldersCompanion({
    this.accountId = const Value.absent(),
    this.path = const Value.absent(),
    this.name = const Value.absent(),
    this.role = const Value.absent(),
    this.unread = const Value.absent(),
    this.total = const Value.absent(),
    this.uidValidity = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MailFoldersCompanion.insert({
    required String accountId,
    required String path,
    required String name,
    required String role,
    this.unread = const Value.absent(),
    this.total = const Value.absent(),
    this.uidValidity = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : accountId = Value(accountId),
       path = Value(path),
       name = Value(name),
       role = Value(role);
  static Insertable<MailFolder> custom({
    Expression<String>? accountId,
    Expression<String>? path,
    Expression<String>? name,
    Expression<String>? role,
    Expression<int>? unread,
    Expression<int>? total,
    Expression<int>? uidValidity,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (accountId != null) 'account_id': accountId,
      if (path != null) 'path': path,
      if (name != null) 'name': name,
      if (role != null) 'role': role,
      if (unread != null) 'unread': unread,
      if (total != null) 'total': total,
      if (uidValidity != null) 'uid_validity': uidValidity,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MailFoldersCompanion copyWith({
    Value<String>? accountId,
    Value<String>? path,
    Value<String>? name,
    Value<String>? role,
    Value<int>? unread,
    Value<int>? total,
    Value<int?>? uidValidity,
    Value<int>? rowid,
  }) {
    return MailFoldersCompanion(
      accountId: accountId ?? this.accountId,
      path: path ?? this.path,
      name: name ?? this.name,
      role: role ?? this.role,
      unread: unread ?? this.unread,
      total: total ?? this.total,
      uidValidity: uidValidity ?? this.uidValidity,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (accountId.present) {
      map['account_id'] = Variable<String>(accountId.value);
    }
    if (path.present) {
      map['path'] = Variable<String>(path.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (role.present) {
      map['role'] = Variable<String>(role.value);
    }
    if (unread.present) {
      map['unread'] = Variable<int>(unread.value);
    }
    if (total.present) {
      map['total'] = Variable<int>(total.value);
    }
    if (uidValidity.present) {
      map['uid_validity'] = Variable<int>(uidValidity.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MailFoldersCompanion(')
          ..write('accountId: $accountId, ')
          ..write('path: $path, ')
          ..write('name: $name, ')
          ..write('role: $role, ')
          ..write('unread: $unread, ')
          ..write('total: $total, ')
          ..write('uidValidity: $uidValidity, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MailMessagesTable extends MailMessages
    with TableInfo<$MailMessagesTable, MailMessage> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MailMessagesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _accountIdMeta = const VerificationMeta(
    'accountId',
  );
  @override
  late final GeneratedColumn<String> accountId = GeneratedColumn<String>(
    'account_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _folderPathMeta = const VerificationMeta(
    'folderPath',
  );
  @override
  late final GeneratedColumn<String> folderPath = GeneratedColumn<String>(
    'folder_path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _uidMeta = const VerificationMeta('uid');
  @override
  late final GeneratedColumn<int> uid = GeneratedColumn<int>(
    'uid',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _messageIdMeta = const VerificationMeta(
    'messageId',
  );
  @override
  late final GeneratedColumn<String> messageId = GeneratedColumn<String>(
    'message_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _referencesMeta = const VerificationMeta(
    'references',
  );
  @override
  late final GeneratedColumn<String> references = GeneratedColumn<String>(
    'references',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _subjectMeta = const VerificationMeta(
    'subject',
  );
  @override
  late final GeneratedColumn<String> subject = GeneratedColumn<String>(
    'subject',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _fromNameMeta = const VerificationMeta(
    'fromName',
  );
  @override
  late final GeneratedColumn<String> fromName = GeneratedColumn<String>(
    'from_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _fromEmailMeta = const VerificationMeta(
    'fromEmail',
  );
  @override
  late final GeneratedColumn<String> fromEmail = GeneratedColumn<String>(
    'from_email',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _replyToMeta = const VerificationMeta(
    'replyTo',
  );
  @override
  late final GeneratedColumn<String> replyTo = GeneratedColumn<String>(
    'reply_to',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _toAddressesMeta = const VerificationMeta(
    'toAddresses',
  );
  @override
  late final GeneratedColumn<String> toAddresses = GeneratedColumn<String>(
    'to_addresses',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ccAddressesMeta = const VerificationMeta(
    'ccAddresses',
  );
  @override
  late final GeneratedColumn<String> ccAddresses = GeneratedColumn<String>(
    'cc_addresses',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dateMeta = const VerificationMeta('date');
  @override
  late final GeneratedColumn<DateTime> date = GeneratedColumn<DateTime>(
    'date',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _seenMeta = const VerificationMeta('seen');
  @override
  late final GeneratedColumn<bool> seen = GeneratedColumn<bool>(
    'seen',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("seen" IN (0, 1))',
    ),
  );
  static const VerificationMeta _flaggedMeta = const VerificationMeta(
    'flagged',
  );
  @override
  late final GeneratedColumn<bool> flagged = GeneratedColumn<bool>(
    'flagged',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("flagged" IN (0, 1))',
    ),
  );
  static const VerificationMeta _answeredMeta = const VerificationMeta(
    'answered',
  );
  @override
  late final GeneratedColumn<bool> answered = GeneratedColumn<bool>(
    'answered',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("answered" IN (0, 1))',
    ),
  );
  static const VerificationMeta _hasAttachmentsMeta = const VerificationMeta(
    'hasAttachments',
  );
  @override
  late final GeneratedColumn<bool> hasAttachments = GeneratedColumn<bool>(
    'has_attachments',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("has_attachments" IN (0, 1))',
    ),
  );
  static const VerificationMeta _sizeMeta = const VerificationMeta('size');
  @override
  late final GeneratedColumn<int> size = GeneratedColumn<int>(
    'size',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _bodyHtmlMeta = const VerificationMeta(
    'bodyHtml',
  );
  @override
  late final GeneratedColumn<String> bodyHtml = GeneratedColumn<String>(
    'body_html',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _bodyTextMeta = const VerificationMeta(
    'bodyText',
  );
  @override
  late final GeneratedColumn<String> bodyText = GeneratedColumn<String>(
    'body_text',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _attachmentsJsonMeta = const VerificationMeta(
    'attachmentsJson',
  );
  @override
  late final GeneratedColumn<String> attachmentsJson = GeneratedColumn<String>(
    'attachments_json',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _bodyLoadedMeta = const VerificationMeta(
    'bodyLoaded',
  );
  @override
  late final GeneratedColumn<bool> bodyLoaded = GeneratedColumn<bool>(
    'body_loaded',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("body_loaded" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    accountId,
    folderPath,
    uid,
    messageId,
    references,
    subject,
    fromName,
    fromEmail,
    replyTo,
    toAddresses,
    ccAddresses,
    date,
    seen,
    flagged,
    answered,
    hasAttachments,
    size,
    bodyHtml,
    bodyText,
    attachmentsJson,
    bodyLoaded,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'mail_messages';
  @override
  VerificationContext validateIntegrity(
    Insertable<MailMessage> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('account_id')) {
      context.handle(
        _accountIdMeta,
        accountId.isAcceptableOrUnknown(data['account_id']!, _accountIdMeta),
      );
    } else if (isInserting) {
      context.missing(_accountIdMeta);
    }
    if (data.containsKey('folder_path')) {
      context.handle(
        _folderPathMeta,
        folderPath.isAcceptableOrUnknown(data['folder_path']!, _folderPathMeta),
      );
    } else if (isInserting) {
      context.missing(_folderPathMeta);
    }
    if (data.containsKey('uid')) {
      context.handle(
        _uidMeta,
        uid.isAcceptableOrUnknown(data['uid']!, _uidMeta),
      );
    } else if (isInserting) {
      context.missing(_uidMeta);
    }
    if (data.containsKey('message_id')) {
      context.handle(
        _messageIdMeta,
        messageId.isAcceptableOrUnknown(data['message_id']!, _messageIdMeta),
      );
    }
    if (data.containsKey('references')) {
      context.handle(
        _referencesMeta,
        references.isAcceptableOrUnknown(data['references']!, _referencesMeta),
      );
    }
    if (data.containsKey('subject')) {
      context.handle(
        _subjectMeta,
        subject.isAcceptableOrUnknown(data['subject']!, _subjectMeta),
      );
    } else if (isInserting) {
      context.missing(_subjectMeta);
    }
    if (data.containsKey('from_name')) {
      context.handle(
        _fromNameMeta,
        fromName.isAcceptableOrUnknown(data['from_name']!, _fromNameMeta),
      );
    } else if (isInserting) {
      context.missing(_fromNameMeta);
    }
    if (data.containsKey('from_email')) {
      context.handle(
        _fromEmailMeta,
        fromEmail.isAcceptableOrUnknown(data['from_email']!, _fromEmailMeta),
      );
    } else if (isInserting) {
      context.missing(_fromEmailMeta);
    }
    if (data.containsKey('reply_to')) {
      context.handle(
        _replyToMeta,
        replyTo.isAcceptableOrUnknown(data['reply_to']!, _replyToMeta),
      );
    }
    if (data.containsKey('to_addresses')) {
      context.handle(
        _toAddressesMeta,
        toAddresses.isAcceptableOrUnknown(
          data['to_addresses']!,
          _toAddressesMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_toAddressesMeta);
    }
    if (data.containsKey('cc_addresses')) {
      context.handle(
        _ccAddressesMeta,
        ccAddresses.isAcceptableOrUnknown(
          data['cc_addresses']!,
          _ccAddressesMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_ccAddressesMeta);
    }
    if (data.containsKey('date')) {
      context.handle(
        _dateMeta,
        date.isAcceptableOrUnknown(data['date']!, _dateMeta),
      );
    } else if (isInserting) {
      context.missing(_dateMeta);
    }
    if (data.containsKey('seen')) {
      context.handle(
        _seenMeta,
        seen.isAcceptableOrUnknown(data['seen']!, _seenMeta),
      );
    } else if (isInserting) {
      context.missing(_seenMeta);
    }
    if (data.containsKey('flagged')) {
      context.handle(
        _flaggedMeta,
        flagged.isAcceptableOrUnknown(data['flagged']!, _flaggedMeta),
      );
    } else if (isInserting) {
      context.missing(_flaggedMeta);
    }
    if (data.containsKey('answered')) {
      context.handle(
        _answeredMeta,
        answered.isAcceptableOrUnknown(data['answered']!, _answeredMeta),
      );
    } else if (isInserting) {
      context.missing(_answeredMeta);
    }
    if (data.containsKey('has_attachments')) {
      context.handle(
        _hasAttachmentsMeta,
        hasAttachments.isAcceptableOrUnknown(
          data['has_attachments']!,
          _hasAttachmentsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_hasAttachmentsMeta);
    }
    if (data.containsKey('size')) {
      context.handle(
        _sizeMeta,
        size.isAcceptableOrUnknown(data['size']!, _sizeMeta),
      );
    }
    if (data.containsKey('body_html')) {
      context.handle(
        _bodyHtmlMeta,
        bodyHtml.isAcceptableOrUnknown(data['body_html']!, _bodyHtmlMeta),
      );
    }
    if (data.containsKey('body_text')) {
      context.handle(
        _bodyTextMeta,
        bodyText.isAcceptableOrUnknown(data['body_text']!, _bodyTextMeta),
      );
    }
    if (data.containsKey('attachments_json')) {
      context.handle(
        _attachmentsJsonMeta,
        attachmentsJson.isAcceptableOrUnknown(
          data['attachments_json']!,
          _attachmentsJsonMeta,
        ),
      );
    }
    if (data.containsKey('body_loaded')) {
      context.handle(
        _bodyLoadedMeta,
        bodyLoaded.isAcceptableOrUnknown(data['body_loaded']!, _bodyLoadedMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {accountId, folderPath, uid};
  @override
  MailMessage map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MailMessage(
      accountId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_id'],
      )!,
      folderPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}folder_path'],
      )!,
      uid: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}uid'],
      )!,
      messageId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}message_id'],
      ),
      references: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}references'],
      ),
      subject: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}subject'],
      )!,
      fromName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}from_name'],
      )!,
      fromEmail: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}from_email'],
      )!,
      replyTo: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}reply_to'],
      ),
      toAddresses: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}to_addresses'],
      )!,
      ccAddresses: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cc_addresses'],
      )!,
      date: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}date'],
      )!,
      seen: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}seen'],
      )!,
      flagged: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}flagged'],
      )!,
      answered: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}answered'],
      )!,
      hasAttachments: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}has_attachments'],
      )!,
      size: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}size'],
      )!,
      bodyHtml: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}body_html'],
      ),
      bodyText: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}body_text'],
      ),
      attachmentsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}attachments_json'],
      ),
      bodyLoaded: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}body_loaded'],
      )!,
    );
  }

  @override
  $MailMessagesTable createAlias(String alias) {
    return $MailMessagesTable(attachedDatabase, alias);
  }
}

class MailMessage extends DataClass implements Insertable<MailMessage> {
  final String accountId;
  final String folderPath;
  final int uid;
  final String? messageId;
  final String? references;
  final String subject;
  final String fromName;
  final String fromEmail;
  final String? replyTo;
  final String toAddresses;
  final String ccAddresses;
  final DateTime date;
  final bool seen;
  final bool flagged;
  final bool answered;
  final bool hasAttachments;
  final int size;
  final String? bodyHtml;
  final String? bodyText;
  final String? attachmentsJson;
  final bool bodyLoaded;
  const MailMessage({
    required this.accountId,
    required this.folderPath,
    required this.uid,
    this.messageId,
    this.references,
    required this.subject,
    required this.fromName,
    required this.fromEmail,
    this.replyTo,
    required this.toAddresses,
    required this.ccAddresses,
    required this.date,
    required this.seen,
    required this.flagged,
    required this.answered,
    required this.hasAttachments,
    required this.size,
    this.bodyHtml,
    this.bodyText,
    this.attachmentsJson,
    required this.bodyLoaded,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['account_id'] = Variable<String>(accountId);
    map['folder_path'] = Variable<String>(folderPath);
    map['uid'] = Variable<int>(uid);
    if (!nullToAbsent || messageId != null) {
      map['message_id'] = Variable<String>(messageId);
    }
    if (!nullToAbsent || references != null) {
      map['references'] = Variable<String>(references);
    }
    map['subject'] = Variable<String>(subject);
    map['from_name'] = Variable<String>(fromName);
    map['from_email'] = Variable<String>(fromEmail);
    if (!nullToAbsent || replyTo != null) {
      map['reply_to'] = Variable<String>(replyTo);
    }
    map['to_addresses'] = Variable<String>(toAddresses);
    map['cc_addresses'] = Variable<String>(ccAddresses);
    map['date'] = Variable<DateTime>(date);
    map['seen'] = Variable<bool>(seen);
    map['flagged'] = Variable<bool>(flagged);
    map['answered'] = Variable<bool>(answered);
    map['has_attachments'] = Variable<bool>(hasAttachments);
    map['size'] = Variable<int>(size);
    if (!nullToAbsent || bodyHtml != null) {
      map['body_html'] = Variable<String>(bodyHtml);
    }
    if (!nullToAbsent || bodyText != null) {
      map['body_text'] = Variable<String>(bodyText);
    }
    if (!nullToAbsent || attachmentsJson != null) {
      map['attachments_json'] = Variable<String>(attachmentsJson);
    }
    map['body_loaded'] = Variable<bool>(bodyLoaded);
    return map;
  }

  MailMessagesCompanion toCompanion(bool nullToAbsent) {
    return MailMessagesCompanion(
      accountId: Value(accountId),
      folderPath: Value(folderPath),
      uid: Value(uid),
      messageId: messageId == null && nullToAbsent
          ? const Value.absent()
          : Value(messageId),
      references: references == null && nullToAbsent
          ? const Value.absent()
          : Value(references),
      subject: Value(subject),
      fromName: Value(fromName),
      fromEmail: Value(fromEmail),
      replyTo: replyTo == null && nullToAbsent
          ? const Value.absent()
          : Value(replyTo),
      toAddresses: Value(toAddresses),
      ccAddresses: Value(ccAddresses),
      date: Value(date),
      seen: Value(seen),
      flagged: Value(flagged),
      answered: Value(answered),
      hasAttachments: Value(hasAttachments),
      size: Value(size),
      bodyHtml: bodyHtml == null && nullToAbsent
          ? const Value.absent()
          : Value(bodyHtml),
      bodyText: bodyText == null && nullToAbsent
          ? const Value.absent()
          : Value(bodyText),
      attachmentsJson: attachmentsJson == null && nullToAbsent
          ? const Value.absent()
          : Value(attachmentsJson),
      bodyLoaded: Value(bodyLoaded),
    );
  }

  factory MailMessage.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MailMessage(
      accountId: serializer.fromJson<String>(json['accountId']),
      folderPath: serializer.fromJson<String>(json['folderPath']),
      uid: serializer.fromJson<int>(json['uid']),
      messageId: serializer.fromJson<String?>(json['messageId']),
      references: serializer.fromJson<String?>(json['references']),
      subject: serializer.fromJson<String>(json['subject']),
      fromName: serializer.fromJson<String>(json['fromName']),
      fromEmail: serializer.fromJson<String>(json['fromEmail']),
      replyTo: serializer.fromJson<String?>(json['replyTo']),
      toAddresses: serializer.fromJson<String>(json['toAddresses']),
      ccAddresses: serializer.fromJson<String>(json['ccAddresses']),
      date: serializer.fromJson<DateTime>(json['date']),
      seen: serializer.fromJson<bool>(json['seen']),
      flagged: serializer.fromJson<bool>(json['flagged']),
      answered: serializer.fromJson<bool>(json['answered']),
      hasAttachments: serializer.fromJson<bool>(json['hasAttachments']),
      size: serializer.fromJson<int>(json['size']),
      bodyHtml: serializer.fromJson<String?>(json['bodyHtml']),
      bodyText: serializer.fromJson<String?>(json['bodyText']),
      attachmentsJson: serializer.fromJson<String?>(json['attachmentsJson']),
      bodyLoaded: serializer.fromJson<bool>(json['bodyLoaded']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'accountId': serializer.toJson<String>(accountId),
      'folderPath': serializer.toJson<String>(folderPath),
      'uid': serializer.toJson<int>(uid),
      'messageId': serializer.toJson<String?>(messageId),
      'references': serializer.toJson<String?>(references),
      'subject': serializer.toJson<String>(subject),
      'fromName': serializer.toJson<String>(fromName),
      'fromEmail': serializer.toJson<String>(fromEmail),
      'replyTo': serializer.toJson<String?>(replyTo),
      'toAddresses': serializer.toJson<String>(toAddresses),
      'ccAddresses': serializer.toJson<String>(ccAddresses),
      'date': serializer.toJson<DateTime>(date),
      'seen': serializer.toJson<bool>(seen),
      'flagged': serializer.toJson<bool>(flagged),
      'answered': serializer.toJson<bool>(answered),
      'hasAttachments': serializer.toJson<bool>(hasAttachments),
      'size': serializer.toJson<int>(size),
      'bodyHtml': serializer.toJson<String?>(bodyHtml),
      'bodyText': serializer.toJson<String?>(bodyText),
      'attachmentsJson': serializer.toJson<String?>(attachmentsJson),
      'bodyLoaded': serializer.toJson<bool>(bodyLoaded),
    };
  }

  MailMessage copyWith({
    String? accountId,
    String? folderPath,
    int? uid,
    Value<String?> messageId = const Value.absent(),
    Value<String?> references = const Value.absent(),
    String? subject,
    String? fromName,
    String? fromEmail,
    Value<String?> replyTo = const Value.absent(),
    String? toAddresses,
    String? ccAddresses,
    DateTime? date,
    bool? seen,
    bool? flagged,
    bool? answered,
    bool? hasAttachments,
    int? size,
    Value<String?> bodyHtml = const Value.absent(),
    Value<String?> bodyText = const Value.absent(),
    Value<String?> attachmentsJson = const Value.absent(),
    bool? bodyLoaded,
  }) => MailMessage(
    accountId: accountId ?? this.accountId,
    folderPath: folderPath ?? this.folderPath,
    uid: uid ?? this.uid,
    messageId: messageId.present ? messageId.value : this.messageId,
    references: references.present ? references.value : this.references,
    subject: subject ?? this.subject,
    fromName: fromName ?? this.fromName,
    fromEmail: fromEmail ?? this.fromEmail,
    replyTo: replyTo.present ? replyTo.value : this.replyTo,
    toAddresses: toAddresses ?? this.toAddresses,
    ccAddresses: ccAddresses ?? this.ccAddresses,
    date: date ?? this.date,
    seen: seen ?? this.seen,
    flagged: flagged ?? this.flagged,
    answered: answered ?? this.answered,
    hasAttachments: hasAttachments ?? this.hasAttachments,
    size: size ?? this.size,
    bodyHtml: bodyHtml.present ? bodyHtml.value : this.bodyHtml,
    bodyText: bodyText.present ? bodyText.value : this.bodyText,
    attachmentsJson: attachmentsJson.present
        ? attachmentsJson.value
        : this.attachmentsJson,
    bodyLoaded: bodyLoaded ?? this.bodyLoaded,
  );
  MailMessage copyWithCompanion(MailMessagesCompanion data) {
    return MailMessage(
      accountId: data.accountId.present ? data.accountId.value : this.accountId,
      folderPath: data.folderPath.present
          ? data.folderPath.value
          : this.folderPath,
      uid: data.uid.present ? data.uid.value : this.uid,
      messageId: data.messageId.present ? data.messageId.value : this.messageId,
      references: data.references.present
          ? data.references.value
          : this.references,
      subject: data.subject.present ? data.subject.value : this.subject,
      fromName: data.fromName.present ? data.fromName.value : this.fromName,
      fromEmail: data.fromEmail.present ? data.fromEmail.value : this.fromEmail,
      replyTo: data.replyTo.present ? data.replyTo.value : this.replyTo,
      toAddresses: data.toAddresses.present
          ? data.toAddresses.value
          : this.toAddresses,
      ccAddresses: data.ccAddresses.present
          ? data.ccAddresses.value
          : this.ccAddresses,
      date: data.date.present ? data.date.value : this.date,
      seen: data.seen.present ? data.seen.value : this.seen,
      flagged: data.flagged.present ? data.flagged.value : this.flagged,
      answered: data.answered.present ? data.answered.value : this.answered,
      hasAttachments: data.hasAttachments.present
          ? data.hasAttachments.value
          : this.hasAttachments,
      size: data.size.present ? data.size.value : this.size,
      bodyHtml: data.bodyHtml.present ? data.bodyHtml.value : this.bodyHtml,
      bodyText: data.bodyText.present ? data.bodyText.value : this.bodyText,
      attachmentsJson: data.attachmentsJson.present
          ? data.attachmentsJson.value
          : this.attachmentsJson,
      bodyLoaded: data.bodyLoaded.present
          ? data.bodyLoaded.value
          : this.bodyLoaded,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MailMessage(')
          ..write('accountId: $accountId, ')
          ..write('folderPath: $folderPath, ')
          ..write('uid: $uid, ')
          ..write('messageId: $messageId, ')
          ..write('references: $references, ')
          ..write('subject: $subject, ')
          ..write('fromName: $fromName, ')
          ..write('fromEmail: $fromEmail, ')
          ..write('replyTo: $replyTo, ')
          ..write('toAddresses: $toAddresses, ')
          ..write('ccAddresses: $ccAddresses, ')
          ..write('date: $date, ')
          ..write('seen: $seen, ')
          ..write('flagged: $flagged, ')
          ..write('answered: $answered, ')
          ..write('hasAttachments: $hasAttachments, ')
          ..write('size: $size, ')
          ..write('bodyHtml: $bodyHtml, ')
          ..write('bodyText: $bodyText, ')
          ..write('attachmentsJson: $attachmentsJson, ')
          ..write('bodyLoaded: $bodyLoaded')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hashAll([
    accountId,
    folderPath,
    uid,
    messageId,
    references,
    subject,
    fromName,
    fromEmail,
    replyTo,
    toAddresses,
    ccAddresses,
    date,
    seen,
    flagged,
    answered,
    hasAttachments,
    size,
    bodyHtml,
    bodyText,
    attachmentsJson,
    bodyLoaded,
  ]);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MailMessage &&
          other.accountId == this.accountId &&
          other.folderPath == this.folderPath &&
          other.uid == this.uid &&
          other.messageId == this.messageId &&
          other.references == this.references &&
          other.subject == this.subject &&
          other.fromName == this.fromName &&
          other.fromEmail == this.fromEmail &&
          other.replyTo == this.replyTo &&
          other.toAddresses == this.toAddresses &&
          other.ccAddresses == this.ccAddresses &&
          other.date == this.date &&
          other.seen == this.seen &&
          other.flagged == this.flagged &&
          other.answered == this.answered &&
          other.hasAttachments == this.hasAttachments &&
          other.size == this.size &&
          other.bodyHtml == this.bodyHtml &&
          other.bodyText == this.bodyText &&
          other.attachmentsJson == this.attachmentsJson &&
          other.bodyLoaded == this.bodyLoaded);
}

class MailMessagesCompanion extends UpdateCompanion<MailMessage> {
  final Value<String> accountId;
  final Value<String> folderPath;
  final Value<int> uid;
  final Value<String?> messageId;
  final Value<String?> references;
  final Value<String> subject;
  final Value<String> fromName;
  final Value<String> fromEmail;
  final Value<String?> replyTo;
  final Value<String> toAddresses;
  final Value<String> ccAddresses;
  final Value<DateTime> date;
  final Value<bool> seen;
  final Value<bool> flagged;
  final Value<bool> answered;
  final Value<bool> hasAttachments;
  final Value<int> size;
  final Value<String?> bodyHtml;
  final Value<String?> bodyText;
  final Value<String?> attachmentsJson;
  final Value<bool> bodyLoaded;
  final Value<int> rowid;
  const MailMessagesCompanion({
    this.accountId = const Value.absent(),
    this.folderPath = const Value.absent(),
    this.uid = const Value.absent(),
    this.messageId = const Value.absent(),
    this.references = const Value.absent(),
    this.subject = const Value.absent(),
    this.fromName = const Value.absent(),
    this.fromEmail = const Value.absent(),
    this.replyTo = const Value.absent(),
    this.toAddresses = const Value.absent(),
    this.ccAddresses = const Value.absent(),
    this.date = const Value.absent(),
    this.seen = const Value.absent(),
    this.flagged = const Value.absent(),
    this.answered = const Value.absent(),
    this.hasAttachments = const Value.absent(),
    this.size = const Value.absent(),
    this.bodyHtml = const Value.absent(),
    this.bodyText = const Value.absent(),
    this.attachmentsJson = const Value.absent(),
    this.bodyLoaded = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MailMessagesCompanion.insert({
    required String accountId,
    required String folderPath,
    required int uid,
    this.messageId = const Value.absent(),
    this.references = const Value.absent(),
    required String subject,
    required String fromName,
    required String fromEmail,
    this.replyTo = const Value.absent(),
    required String toAddresses,
    required String ccAddresses,
    required DateTime date,
    required bool seen,
    required bool flagged,
    required bool answered,
    required bool hasAttachments,
    this.size = const Value.absent(),
    this.bodyHtml = const Value.absent(),
    this.bodyText = const Value.absent(),
    this.attachmentsJson = const Value.absent(),
    this.bodyLoaded = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : accountId = Value(accountId),
       folderPath = Value(folderPath),
       uid = Value(uid),
       subject = Value(subject),
       fromName = Value(fromName),
       fromEmail = Value(fromEmail),
       toAddresses = Value(toAddresses),
       ccAddresses = Value(ccAddresses),
       date = Value(date),
       seen = Value(seen),
       flagged = Value(flagged),
       answered = Value(answered),
       hasAttachments = Value(hasAttachments);
  static Insertable<MailMessage> custom({
    Expression<String>? accountId,
    Expression<String>? folderPath,
    Expression<int>? uid,
    Expression<String>? messageId,
    Expression<String>? references,
    Expression<String>? subject,
    Expression<String>? fromName,
    Expression<String>? fromEmail,
    Expression<String>? replyTo,
    Expression<String>? toAddresses,
    Expression<String>? ccAddresses,
    Expression<DateTime>? date,
    Expression<bool>? seen,
    Expression<bool>? flagged,
    Expression<bool>? answered,
    Expression<bool>? hasAttachments,
    Expression<int>? size,
    Expression<String>? bodyHtml,
    Expression<String>? bodyText,
    Expression<String>? attachmentsJson,
    Expression<bool>? bodyLoaded,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (accountId != null) 'account_id': accountId,
      if (folderPath != null) 'folder_path': folderPath,
      if (uid != null) 'uid': uid,
      if (messageId != null) 'message_id': messageId,
      if (references != null) 'references': references,
      if (subject != null) 'subject': subject,
      if (fromName != null) 'from_name': fromName,
      if (fromEmail != null) 'from_email': fromEmail,
      if (replyTo != null) 'reply_to': replyTo,
      if (toAddresses != null) 'to_addresses': toAddresses,
      if (ccAddresses != null) 'cc_addresses': ccAddresses,
      if (date != null) 'date': date,
      if (seen != null) 'seen': seen,
      if (flagged != null) 'flagged': flagged,
      if (answered != null) 'answered': answered,
      if (hasAttachments != null) 'has_attachments': hasAttachments,
      if (size != null) 'size': size,
      if (bodyHtml != null) 'body_html': bodyHtml,
      if (bodyText != null) 'body_text': bodyText,
      if (attachmentsJson != null) 'attachments_json': attachmentsJson,
      if (bodyLoaded != null) 'body_loaded': bodyLoaded,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MailMessagesCompanion copyWith({
    Value<String>? accountId,
    Value<String>? folderPath,
    Value<int>? uid,
    Value<String?>? messageId,
    Value<String?>? references,
    Value<String>? subject,
    Value<String>? fromName,
    Value<String>? fromEmail,
    Value<String?>? replyTo,
    Value<String>? toAddresses,
    Value<String>? ccAddresses,
    Value<DateTime>? date,
    Value<bool>? seen,
    Value<bool>? flagged,
    Value<bool>? answered,
    Value<bool>? hasAttachments,
    Value<int>? size,
    Value<String?>? bodyHtml,
    Value<String?>? bodyText,
    Value<String?>? attachmentsJson,
    Value<bool>? bodyLoaded,
    Value<int>? rowid,
  }) {
    return MailMessagesCompanion(
      accountId: accountId ?? this.accountId,
      folderPath: folderPath ?? this.folderPath,
      uid: uid ?? this.uid,
      messageId: messageId ?? this.messageId,
      references: references ?? this.references,
      subject: subject ?? this.subject,
      fromName: fromName ?? this.fromName,
      fromEmail: fromEmail ?? this.fromEmail,
      replyTo: replyTo ?? this.replyTo,
      toAddresses: toAddresses ?? this.toAddresses,
      ccAddresses: ccAddresses ?? this.ccAddresses,
      date: date ?? this.date,
      seen: seen ?? this.seen,
      flagged: flagged ?? this.flagged,
      answered: answered ?? this.answered,
      hasAttachments: hasAttachments ?? this.hasAttachments,
      size: size ?? this.size,
      bodyHtml: bodyHtml ?? this.bodyHtml,
      bodyText: bodyText ?? this.bodyText,
      attachmentsJson: attachmentsJson ?? this.attachmentsJson,
      bodyLoaded: bodyLoaded ?? this.bodyLoaded,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (accountId.present) {
      map['account_id'] = Variable<String>(accountId.value);
    }
    if (folderPath.present) {
      map['folder_path'] = Variable<String>(folderPath.value);
    }
    if (uid.present) {
      map['uid'] = Variable<int>(uid.value);
    }
    if (messageId.present) {
      map['message_id'] = Variable<String>(messageId.value);
    }
    if (references.present) {
      map['references'] = Variable<String>(references.value);
    }
    if (subject.present) {
      map['subject'] = Variable<String>(subject.value);
    }
    if (fromName.present) {
      map['from_name'] = Variable<String>(fromName.value);
    }
    if (fromEmail.present) {
      map['from_email'] = Variable<String>(fromEmail.value);
    }
    if (replyTo.present) {
      map['reply_to'] = Variable<String>(replyTo.value);
    }
    if (toAddresses.present) {
      map['to_addresses'] = Variable<String>(toAddresses.value);
    }
    if (ccAddresses.present) {
      map['cc_addresses'] = Variable<String>(ccAddresses.value);
    }
    if (date.present) {
      map['date'] = Variable<DateTime>(date.value);
    }
    if (seen.present) {
      map['seen'] = Variable<bool>(seen.value);
    }
    if (flagged.present) {
      map['flagged'] = Variable<bool>(flagged.value);
    }
    if (answered.present) {
      map['answered'] = Variable<bool>(answered.value);
    }
    if (hasAttachments.present) {
      map['has_attachments'] = Variable<bool>(hasAttachments.value);
    }
    if (size.present) {
      map['size'] = Variable<int>(size.value);
    }
    if (bodyHtml.present) {
      map['body_html'] = Variable<String>(bodyHtml.value);
    }
    if (bodyText.present) {
      map['body_text'] = Variable<String>(bodyText.value);
    }
    if (attachmentsJson.present) {
      map['attachments_json'] = Variable<String>(attachmentsJson.value);
    }
    if (bodyLoaded.present) {
      map['body_loaded'] = Variable<bool>(bodyLoaded.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MailMessagesCompanion(')
          ..write('accountId: $accountId, ')
          ..write('folderPath: $folderPath, ')
          ..write('uid: $uid, ')
          ..write('messageId: $messageId, ')
          ..write('references: $references, ')
          ..write('subject: $subject, ')
          ..write('fromName: $fromName, ')
          ..write('fromEmail: $fromEmail, ')
          ..write('replyTo: $replyTo, ')
          ..write('toAddresses: $toAddresses, ')
          ..write('ccAddresses: $ccAddresses, ')
          ..write('date: $date, ')
          ..write('seen: $seen, ')
          ..write('flagged: $flagged, ')
          ..write('answered: $answered, ')
          ..write('hasAttachments: $hasAttachments, ')
          ..write('size: $size, ')
          ..write('bodyHtml: $bodyHtml, ')
          ..write('bodyText: $bodyText, ')
          ..write('attachmentsJson: $attachmentsJson, ')
          ..write('bodyLoaded: $bodyLoaded, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MailTrustedSendersTable extends MailTrustedSenders
    with TableInfo<$MailTrustedSendersTable, MailTrustedSender> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MailTrustedSendersTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _emailMeta = const VerificationMeta('email');
  @override
  late final GeneratedColumn<String> email = GeneratedColumn<String>(
    'email',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [email];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'mail_trusted_senders';
  @override
  VerificationContext validateIntegrity(
    Insertable<MailTrustedSender> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('email')) {
      context.handle(
        _emailMeta,
        email.isAcceptableOrUnknown(data['email']!, _emailMeta),
      );
    } else if (isInserting) {
      context.missing(_emailMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {email};
  @override
  MailTrustedSender map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MailTrustedSender(
      email: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}email'],
      )!,
    );
  }

  @override
  $MailTrustedSendersTable createAlias(String alias) {
    return $MailTrustedSendersTable(attachedDatabase, alias);
  }
}

class MailTrustedSender extends DataClass
    implements Insertable<MailTrustedSender> {
  final String email;
  const MailTrustedSender({required this.email});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['email'] = Variable<String>(email);
    return map;
  }

  MailTrustedSendersCompanion toCompanion(bool nullToAbsent) {
    return MailTrustedSendersCompanion(email: Value(email));
  }

  factory MailTrustedSender.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MailTrustedSender(email: serializer.fromJson<String>(json['email']));
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{'email': serializer.toJson<String>(email)};
  }

  MailTrustedSender copyWith({String? email}) =>
      MailTrustedSender(email: email ?? this.email);
  MailTrustedSender copyWithCompanion(MailTrustedSendersCompanion data) {
    return MailTrustedSender(
      email: data.email.present ? data.email.value : this.email,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MailTrustedSender(')
          ..write('email: $email')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => email.hashCode;
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MailTrustedSender && other.email == this.email);
}

class MailTrustedSendersCompanion extends UpdateCompanion<MailTrustedSender> {
  final Value<String> email;
  final Value<int> rowid;
  const MailTrustedSendersCompanion({
    this.email = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MailTrustedSendersCompanion.insert({
    required String email,
    this.rowid = const Value.absent(),
  }) : email = Value(email);
  static Insertable<MailTrustedSender> custom({
    Expression<String>? email,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (email != null) 'email': email,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MailTrustedSendersCompanion copyWith({
    Value<String>? email,
    Value<int>? rowid,
  }) {
    return MailTrustedSendersCompanion(
      email: email ?? this.email,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (email.present) {
      map['email'] = Variable<String>(email.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MailTrustedSendersCompanion(')
          ..write('email: $email, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$MailDatabase extends GeneratedDatabase {
  _$MailDatabase(QueryExecutor e) : super(e);
  $MailDatabaseManager get managers => $MailDatabaseManager(this);
  late final $MailAccountsTable mailAccounts = $MailAccountsTable(this);
  late final $MailFoldersTable mailFolders = $MailFoldersTable(this);
  late final $MailMessagesTable mailMessages = $MailMessagesTable(this);
  late final $MailTrustedSendersTable mailTrustedSenders =
      $MailTrustedSendersTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    mailAccounts,
    mailFolders,
    mailMessages,
    mailTrustedSenders,
  ];
}

typedef $$MailAccountsTableCreateCompanionBuilder =
    MailAccountsCompanion Function({
      required String id,
      required String displayName,
      required String email,
      required String username,
      required String imapHost,
      required int imapPort,
      required String smtpHost,
      required int smtpPort,
      Value<bool> providerSavesSent,
      required DateTime createdAt,
      Value<String> authKind,
      Value<int> rowid,
    });
typedef $$MailAccountsTableUpdateCompanionBuilder =
    MailAccountsCompanion Function({
      Value<String> id,
      Value<String> displayName,
      Value<String> email,
      Value<String> username,
      Value<String> imapHost,
      Value<int> imapPort,
      Value<String> smtpHost,
      Value<int> smtpPort,
      Value<bool> providerSavesSent,
      Value<DateTime> createdAt,
      Value<String> authKind,
      Value<int> rowid,
    });

class $$MailAccountsTableFilterComposer
    extends Composer<_$MailDatabase, $MailAccountsTable> {
  $$MailAccountsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get displayName => $composableBuilder(
    column: $table.displayName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get email => $composableBuilder(
    column: $table.email,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get username => $composableBuilder(
    column: $table.username,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get imapHost => $composableBuilder(
    column: $table.imapHost,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get imapPort => $composableBuilder(
    column: $table.imapPort,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get smtpHost => $composableBuilder(
    column: $table.smtpHost,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get smtpPort => $composableBuilder(
    column: $table.smtpPort,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get providerSavesSent => $composableBuilder(
    column: $table.providerSavesSent,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get authKind => $composableBuilder(
    column: $table.authKind,
    builder: (column) => ColumnFilters(column),
  );
}

class $$MailAccountsTableOrderingComposer
    extends Composer<_$MailDatabase, $MailAccountsTable> {
  $$MailAccountsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get displayName => $composableBuilder(
    column: $table.displayName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get email => $composableBuilder(
    column: $table.email,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get username => $composableBuilder(
    column: $table.username,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get imapHost => $composableBuilder(
    column: $table.imapHost,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get imapPort => $composableBuilder(
    column: $table.imapPort,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get smtpHost => $composableBuilder(
    column: $table.smtpHost,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get smtpPort => $composableBuilder(
    column: $table.smtpPort,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get providerSavesSent => $composableBuilder(
    column: $table.providerSavesSent,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get authKind => $composableBuilder(
    column: $table.authKind,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$MailAccountsTableAnnotationComposer
    extends Composer<_$MailDatabase, $MailAccountsTable> {
  $$MailAccountsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get displayName => $composableBuilder(
    column: $table.displayName,
    builder: (column) => column,
  );

  GeneratedColumn<String> get email =>
      $composableBuilder(column: $table.email, builder: (column) => column);

  GeneratedColumn<String> get username =>
      $composableBuilder(column: $table.username, builder: (column) => column);

  GeneratedColumn<String> get imapHost =>
      $composableBuilder(column: $table.imapHost, builder: (column) => column);

  GeneratedColumn<int> get imapPort =>
      $composableBuilder(column: $table.imapPort, builder: (column) => column);

  GeneratedColumn<String> get smtpHost =>
      $composableBuilder(column: $table.smtpHost, builder: (column) => column);

  GeneratedColumn<int> get smtpPort =>
      $composableBuilder(column: $table.smtpPort, builder: (column) => column);

  GeneratedColumn<bool> get providerSavesSent => $composableBuilder(
    column: $table.providerSavesSent,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get authKind =>
      $composableBuilder(column: $table.authKind, builder: (column) => column);
}

class $$MailAccountsTableTableManager
    extends
        RootTableManager<
          _$MailDatabase,
          $MailAccountsTable,
          MailAccount,
          $$MailAccountsTableFilterComposer,
          $$MailAccountsTableOrderingComposer,
          $$MailAccountsTableAnnotationComposer,
          $$MailAccountsTableCreateCompanionBuilder,
          $$MailAccountsTableUpdateCompanionBuilder,
          (
            MailAccount,
            BaseReferences<_$MailDatabase, $MailAccountsTable, MailAccount>,
          ),
          MailAccount,
          PrefetchHooks Function()
        > {
  $$MailAccountsTableTableManager(_$MailDatabase db, $MailAccountsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MailAccountsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MailAccountsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MailAccountsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> displayName = const Value.absent(),
                Value<String> email = const Value.absent(),
                Value<String> username = const Value.absent(),
                Value<String> imapHost = const Value.absent(),
                Value<int> imapPort = const Value.absent(),
                Value<String> smtpHost = const Value.absent(),
                Value<int> smtpPort = const Value.absent(),
                Value<bool> providerSavesSent = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<String> authKind = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MailAccountsCompanion(
                id: id,
                displayName: displayName,
                email: email,
                username: username,
                imapHost: imapHost,
                imapPort: imapPort,
                smtpHost: smtpHost,
                smtpPort: smtpPort,
                providerSavesSent: providerSavesSent,
                createdAt: createdAt,
                authKind: authKind,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String displayName,
                required String email,
                required String username,
                required String imapHost,
                required int imapPort,
                required String smtpHost,
                required int smtpPort,
                Value<bool> providerSavesSent = const Value.absent(),
                required DateTime createdAt,
                Value<String> authKind = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MailAccountsCompanion.insert(
                id: id,
                displayName: displayName,
                email: email,
                username: username,
                imapHost: imapHost,
                imapPort: imapPort,
                smtpHost: smtpHost,
                smtpPort: smtpPort,
                providerSavesSent: providerSavesSent,
                createdAt: createdAt,
                authKind: authKind,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$MailAccountsTableProcessedTableManager =
    ProcessedTableManager<
      _$MailDatabase,
      $MailAccountsTable,
      MailAccount,
      $$MailAccountsTableFilterComposer,
      $$MailAccountsTableOrderingComposer,
      $$MailAccountsTableAnnotationComposer,
      $$MailAccountsTableCreateCompanionBuilder,
      $$MailAccountsTableUpdateCompanionBuilder,
      (
        MailAccount,
        BaseReferences<_$MailDatabase, $MailAccountsTable, MailAccount>,
      ),
      MailAccount,
      PrefetchHooks Function()
    >;
typedef $$MailFoldersTableCreateCompanionBuilder =
    MailFoldersCompanion Function({
      required String accountId,
      required String path,
      required String name,
      required String role,
      Value<int> unread,
      Value<int> total,
      Value<int?> uidValidity,
      Value<int> rowid,
    });
typedef $$MailFoldersTableUpdateCompanionBuilder =
    MailFoldersCompanion Function({
      Value<String> accountId,
      Value<String> path,
      Value<String> name,
      Value<String> role,
      Value<int> unread,
      Value<int> total,
      Value<int?> uidValidity,
      Value<int> rowid,
    });

class $$MailFoldersTableFilterComposer
    extends Composer<_$MailDatabase, $MailFoldersTable> {
  $$MailFoldersTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get accountId => $composableBuilder(
    column: $table.accountId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get path => $composableBuilder(
    column: $table.path,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get role => $composableBuilder(
    column: $table.role,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get unread => $composableBuilder(
    column: $table.unread,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get total => $composableBuilder(
    column: $table.total,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get uidValidity => $composableBuilder(
    column: $table.uidValidity,
    builder: (column) => ColumnFilters(column),
  );
}

class $$MailFoldersTableOrderingComposer
    extends Composer<_$MailDatabase, $MailFoldersTable> {
  $$MailFoldersTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get accountId => $composableBuilder(
    column: $table.accountId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get path => $composableBuilder(
    column: $table.path,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get role => $composableBuilder(
    column: $table.role,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get unread => $composableBuilder(
    column: $table.unread,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get total => $composableBuilder(
    column: $table.total,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get uidValidity => $composableBuilder(
    column: $table.uidValidity,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$MailFoldersTableAnnotationComposer
    extends Composer<_$MailDatabase, $MailFoldersTable> {
  $$MailFoldersTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get accountId =>
      $composableBuilder(column: $table.accountId, builder: (column) => column);

  GeneratedColumn<String> get path =>
      $composableBuilder(column: $table.path, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get role =>
      $composableBuilder(column: $table.role, builder: (column) => column);

  GeneratedColumn<int> get unread =>
      $composableBuilder(column: $table.unread, builder: (column) => column);

  GeneratedColumn<int> get total =>
      $composableBuilder(column: $table.total, builder: (column) => column);

  GeneratedColumn<int> get uidValidity => $composableBuilder(
    column: $table.uidValidity,
    builder: (column) => column,
  );
}

class $$MailFoldersTableTableManager
    extends
        RootTableManager<
          _$MailDatabase,
          $MailFoldersTable,
          MailFolder,
          $$MailFoldersTableFilterComposer,
          $$MailFoldersTableOrderingComposer,
          $$MailFoldersTableAnnotationComposer,
          $$MailFoldersTableCreateCompanionBuilder,
          $$MailFoldersTableUpdateCompanionBuilder,
          (
            MailFolder,
            BaseReferences<_$MailDatabase, $MailFoldersTable, MailFolder>,
          ),
          MailFolder,
          PrefetchHooks Function()
        > {
  $$MailFoldersTableTableManager(_$MailDatabase db, $MailFoldersTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MailFoldersTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MailFoldersTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MailFoldersTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> accountId = const Value.absent(),
                Value<String> path = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> role = const Value.absent(),
                Value<int> unread = const Value.absent(),
                Value<int> total = const Value.absent(),
                Value<int?> uidValidity = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MailFoldersCompanion(
                accountId: accountId,
                path: path,
                name: name,
                role: role,
                unread: unread,
                total: total,
                uidValidity: uidValidity,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String accountId,
                required String path,
                required String name,
                required String role,
                Value<int> unread = const Value.absent(),
                Value<int> total = const Value.absent(),
                Value<int?> uidValidity = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MailFoldersCompanion.insert(
                accountId: accountId,
                path: path,
                name: name,
                role: role,
                unread: unread,
                total: total,
                uidValidity: uidValidity,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$MailFoldersTableProcessedTableManager =
    ProcessedTableManager<
      _$MailDatabase,
      $MailFoldersTable,
      MailFolder,
      $$MailFoldersTableFilterComposer,
      $$MailFoldersTableOrderingComposer,
      $$MailFoldersTableAnnotationComposer,
      $$MailFoldersTableCreateCompanionBuilder,
      $$MailFoldersTableUpdateCompanionBuilder,
      (
        MailFolder,
        BaseReferences<_$MailDatabase, $MailFoldersTable, MailFolder>,
      ),
      MailFolder,
      PrefetchHooks Function()
    >;
typedef $$MailMessagesTableCreateCompanionBuilder =
    MailMessagesCompanion Function({
      required String accountId,
      required String folderPath,
      required int uid,
      Value<String?> messageId,
      Value<String?> references,
      required String subject,
      required String fromName,
      required String fromEmail,
      Value<String?> replyTo,
      required String toAddresses,
      required String ccAddresses,
      required DateTime date,
      required bool seen,
      required bool flagged,
      required bool answered,
      required bool hasAttachments,
      Value<int> size,
      Value<String?> bodyHtml,
      Value<String?> bodyText,
      Value<String?> attachmentsJson,
      Value<bool> bodyLoaded,
      Value<int> rowid,
    });
typedef $$MailMessagesTableUpdateCompanionBuilder =
    MailMessagesCompanion Function({
      Value<String> accountId,
      Value<String> folderPath,
      Value<int> uid,
      Value<String?> messageId,
      Value<String?> references,
      Value<String> subject,
      Value<String> fromName,
      Value<String> fromEmail,
      Value<String?> replyTo,
      Value<String> toAddresses,
      Value<String> ccAddresses,
      Value<DateTime> date,
      Value<bool> seen,
      Value<bool> flagged,
      Value<bool> answered,
      Value<bool> hasAttachments,
      Value<int> size,
      Value<String?> bodyHtml,
      Value<String?> bodyText,
      Value<String?> attachmentsJson,
      Value<bool> bodyLoaded,
      Value<int> rowid,
    });

class $$MailMessagesTableFilterComposer
    extends Composer<_$MailDatabase, $MailMessagesTable> {
  $$MailMessagesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get accountId => $composableBuilder(
    column: $table.accountId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get folderPath => $composableBuilder(
    column: $table.folderPath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get messageId => $composableBuilder(
    column: $table.messageId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get references => $composableBuilder(
    column: $table.references,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get subject => $composableBuilder(
    column: $table.subject,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get fromName => $composableBuilder(
    column: $table.fromName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get fromEmail => $composableBuilder(
    column: $table.fromEmail,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get replyTo => $composableBuilder(
    column: $table.replyTo,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get toAddresses => $composableBuilder(
    column: $table.toAddresses,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ccAddresses => $composableBuilder(
    column: $table.ccAddresses,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get date => $composableBuilder(
    column: $table.date,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get seen => $composableBuilder(
    column: $table.seen,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get flagged => $composableBuilder(
    column: $table.flagged,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get answered => $composableBuilder(
    column: $table.answered,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get hasAttachments => $composableBuilder(
    column: $table.hasAttachments,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get size => $composableBuilder(
    column: $table.size,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get bodyHtml => $composableBuilder(
    column: $table.bodyHtml,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get bodyText => $composableBuilder(
    column: $table.bodyText,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get attachmentsJson => $composableBuilder(
    column: $table.attachmentsJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get bodyLoaded => $composableBuilder(
    column: $table.bodyLoaded,
    builder: (column) => ColumnFilters(column),
  );
}

class $$MailMessagesTableOrderingComposer
    extends Composer<_$MailDatabase, $MailMessagesTable> {
  $$MailMessagesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get accountId => $composableBuilder(
    column: $table.accountId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get folderPath => $composableBuilder(
    column: $table.folderPath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get uid => $composableBuilder(
    column: $table.uid,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get messageId => $composableBuilder(
    column: $table.messageId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get references => $composableBuilder(
    column: $table.references,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get subject => $composableBuilder(
    column: $table.subject,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get fromName => $composableBuilder(
    column: $table.fromName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get fromEmail => $composableBuilder(
    column: $table.fromEmail,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get replyTo => $composableBuilder(
    column: $table.replyTo,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get toAddresses => $composableBuilder(
    column: $table.toAddresses,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ccAddresses => $composableBuilder(
    column: $table.ccAddresses,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get date => $composableBuilder(
    column: $table.date,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get seen => $composableBuilder(
    column: $table.seen,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get flagged => $composableBuilder(
    column: $table.flagged,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get answered => $composableBuilder(
    column: $table.answered,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get hasAttachments => $composableBuilder(
    column: $table.hasAttachments,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get size => $composableBuilder(
    column: $table.size,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get bodyHtml => $composableBuilder(
    column: $table.bodyHtml,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get bodyText => $composableBuilder(
    column: $table.bodyText,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get attachmentsJson => $composableBuilder(
    column: $table.attachmentsJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get bodyLoaded => $composableBuilder(
    column: $table.bodyLoaded,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$MailMessagesTableAnnotationComposer
    extends Composer<_$MailDatabase, $MailMessagesTable> {
  $$MailMessagesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get accountId =>
      $composableBuilder(column: $table.accountId, builder: (column) => column);

  GeneratedColumn<String> get folderPath => $composableBuilder(
    column: $table.folderPath,
    builder: (column) => column,
  );

  GeneratedColumn<int> get uid =>
      $composableBuilder(column: $table.uid, builder: (column) => column);

  GeneratedColumn<String> get messageId =>
      $composableBuilder(column: $table.messageId, builder: (column) => column);

  GeneratedColumn<String> get references => $composableBuilder(
    column: $table.references,
    builder: (column) => column,
  );

  GeneratedColumn<String> get subject =>
      $composableBuilder(column: $table.subject, builder: (column) => column);

  GeneratedColumn<String> get fromName =>
      $composableBuilder(column: $table.fromName, builder: (column) => column);

  GeneratedColumn<String> get fromEmail =>
      $composableBuilder(column: $table.fromEmail, builder: (column) => column);

  GeneratedColumn<String> get replyTo =>
      $composableBuilder(column: $table.replyTo, builder: (column) => column);

  GeneratedColumn<String> get toAddresses => $composableBuilder(
    column: $table.toAddresses,
    builder: (column) => column,
  );

  GeneratedColumn<String> get ccAddresses => $composableBuilder(
    column: $table.ccAddresses,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get date =>
      $composableBuilder(column: $table.date, builder: (column) => column);

  GeneratedColumn<bool> get seen =>
      $composableBuilder(column: $table.seen, builder: (column) => column);

  GeneratedColumn<bool> get flagged =>
      $composableBuilder(column: $table.flagged, builder: (column) => column);

  GeneratedColumn<bool> get answered =>
      $composableBuilder(column: $table.answered, builder: (column) => column);

  GeneratedColumn<bool> get hasAttachments => $composableBuilder(
    column: $table.hasAttachments,
    builder: (column) => column,
  );

  GeneratedColumn<int> get size =>
      $composableBuilder(column: $table.size, builder: (column) => column);

  GeneratedColumn<String> get bodyHtml =>
      $composableBuilder(column: $table.bodyHtml, builder: (column) => column);

  GeneratedColumn<String> get bodyText =>
      $composableBuilder(column: $table.bodyText, builder: (column) => column);

  GeneratedColumn<String> get attachmentsJson => $composableBuilder(
    column: $table.attachmentsJson,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get bodyLoaded => $composableBuilder(
    column: $table.bodyLoaded,
    builder: (column) => column,
  );
}

class $$MailMessagesTableTableManager
    extends
        RootTableManager<
          _$MailDatabase,
          $MailMessagesTable,
          MailMessage,
          $$MailMessagesTableFilterComposer,
          $$MailMessagesTableOrderingComposer,
          $$MailMessagesTableAnnotationComposer,
          $$MailMessagesTableCreateCompanionBuilder,
          $$MailMessagesTableUpdateCompanionBuilder,
          (
            MailMessage,
            BaseReferences<_$MailDatabase, $MailMessagesTable, MailMessage>,
          ),
          MailMessage,
          PrefetchHooks Function()
        > {
  $$MailMessagesTableTableManager(_$MailDatabase db, $MailMessagesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MailMessagesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MailMessagesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MailMessagesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> accountId = const Value.absent(),
                Value<String> folderPath = const Value.absent(),
                Value<int> uid = const Value.absent(),
                Value<String?> messageId = const Value.absent(),
                Value<String?> references = const Value.absent(),
                Value<String> subject = const Value.absent(),
                Value<String> fromName = const Value.absent(),
                Value<String> fromEmail = const Value.absent(),
                Value<String?> replyTo = const Value.absent(),
                Value<String> toAddresses = const Value.absent(),
                Value<String> ccAddresses = const Value.absent(),
                Value<DateTime> date = const Value.absent(),
                Value<bool> seen = const Value.absent(),
                Value<bool> flagged = const Value.absent(),
                Value<bool> answered = const Value.absent(),
                Value<bool> hasAttachments = const Value.absent(),
                Value<int> size = const Value.absent(),
                Value<String?> bodyHtml = const Value.absent(),
                Value<String?> bodyText = const Value.absent(),
                Value<String?> attachmentsJson = const Value.absent(),
                Value<bool> bodyLoaded = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MailMessagesCompanion(
                accountId: accountId,
                folderPath: folderPath,
                uid: uid,
                messageId: messageId,
                references: references,
                subject: subject,
                fromName: fromName,
                fromEmail: fromEmail,
                replyTo: replyTo,
                toAddresses: toAddresses,
                ccAddresses: ccAddresses,
                date: date,
                seen: seen,
                flagged: flagged,
                answered: answered,
                hasAttachments: hasAttachments,
                size: size,
                bodyHtml: bodyHtml,
                bodyText: bodyText,
                attachmentsJson: attachmentsJson,
                bodyLoaded: bodyLoaded,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String accountId,
                required String folderPath,
                required int uid,
                Value<String?> messageId = const Value.absent(),
                Value<String?> references = const Value.absent(),
                required String subject,
                required String fromName,
                required String fromEmail,
                Value<String?> replyTo = const Value.absent(),
                required String toAddresses,
                required String ccAddresses,
                required DateTime date,
                required bool seen,
                required bool flagged,
                required bool answered,
                required bool hasAttachments,
                Value<int> size = const Value.absent(),
                Value<String?> bodyHtml = const Value.absent(),
                Value<String?> bodyText = const Value.absent(),
                Value<String?> attachmentsJson = const Value.absent(),
                Value<bool> bodyLoaded = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MailMessagesCompanion.insert(
                accountId: accountId,
                folderPath: folderPath,
                uid: uid,
                messageId: messageId,
                references: references,
                subject: subject,
                fromName: fromName,
                fromEmail: fromEmail,
                replyTo: replyTo,
                toAddresses: toAddresses,
                ccAddresses: ccAddresses,
                date: date,
                seen: seen,
                flagged: flagged,
                answered: answered,
                hasAttachments: hasAttachments,
                size: size,
                bodyHtml: bodyHtml,
                bodyText: bodyText,
                attachmentsJson: attachmentsJson,
                bodyLoaded: bodyLoaded,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$MailMessagesTableProcessedTableManager =
    ProcessedTableManager<
      _$MailDatabase,
      $MailMessagesTable,
      MailMessage,
      $$MailMessagesTableFilterComposer,
      $$MailMessagesTableOrderingComposer,
      $$MailMessagesTableAnnotationComposer,
      $$MailMessagesTableCreateCompanionBuilder,
      $$MailMessagesTableUpdateCompanionBuilder,
      (
        MailMessage,
        BaseReferences<_$MailDatabase, $MailMessagesTable, MailMessage>,
      ),
      MailMessage,
      PrefetchHooks Function()
    >;
typedef $$MailTrustedSendersTableCreateCompanionBuilder =
    MailTrustedSendersCompanion Function({
      required String email,
      Value<int> rowid,
    });
typedef $$MailTrustedSendersTableUpdateCompanionBuilder =
    MailTrustedSendersCompanion Function({
      Value<String> email,
      Value<int> rowid,
    });

class $$MailTrustedSendersTableFilterComposer
    extends Composer<_$MailDatabase, $MailTrustedSendersTable> {
  $$MailTrustedSendersTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get email => $composableBuilder(
    column: $table.email,
    builder: (column) => ColumnFilters(column),
  );
}

class $$MailTrustedSendersTableOrderingComposer
    extends Composer<_$MailDatabase, $MailTrustedSendersTable> {
  $$MailTrustedSendersTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get email => $composableBuilder(
    column: $table.email,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$MailTrustedSendersTableAnnotationComposer
    extends Composer<_$MailDatabase, $MailTrustedSendersTable> {
  $$MailTrustedSendersTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get email =>
      $composableBuilder(column: $table.email, builder: (column) => column);
}

class $$MailTrustedSendersTableTableManager
    extends
        RootTableManager<
          _$MailDatabase,
          $MailTrustedSendersTable,
          MailTrustedSender,
          $$MailTrustedSendersTableFilterComposer,
          $$MailTrustedSendersTableOrderingComposer,
          $$MailTrustedSendersTableAnnotationComposer,
          $$MailTrustedSendersTableCreateCompanionBuilder,
          $$MailTrustedSendersTableUpdateCompanionBuilder,
          (
            MailTrustedSender,
            BaseReferences<
              _$MailDatabase,
              $MailTrustedSendersTable,
              MailTrustedSender
            >,
          ),
          MailTrustedSender,
          PrefetchHooks Function()
        > {
  $$MailTrustedSendersTableTableManager(
    _$MailDatabase db,
    $MailTrustedSendersTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MailTrustedSendersTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MailTrustedSendersTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MailTrustedSendersTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> email = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MailTrustedSendersCompanion(email: email, rowid: rowid),
          createCompanionCallback:
              ({
                required String email,
                Value<int> rowid = const Value.absent(),
              }) => MailTrustedSendersCompanion.insert(
                email: email,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$MailTrustedSendersTableProcessedTableManager =
    ProcessedTableManager<
      _$MailDatabase,
      $MailTrustedSendersTable,
      MailTrustedSender,
      $$MailTrustedSendersTableFilterComposer,
      $$MailTrustedSendersTableOrderingComposer,
      $$MailTrustedSendersTableAnnotationComposer,
      $$MailTrustedSendersTableCreateCompanionBuilder,
      $$MailTrustedSendersTableUpdateCompanionBuilder,
      (
        MailTrustedSender,
        BaseReferences<
          _$MailDatabase,
          $MailTrustedSendersTable,
          MailTrustedSender
        >,
      ),
      MailTrustedSender,
      PrefetchHooks Function()
    >;

class $MailDatabaseManager {
  final _$MailDatabase _db;
  $MailDatabaseManager(this._db);
  $$MailAccountsTableTableManager get mailAccounts =>
      $$MailAccountsTableTableManager(_db, _db.mailAccounts);
  $$MailFoldersTableTableManager get mailFolders =>
      $$MailFoldersTableTableManager(_db, _db.mailFolders);
  $$MailMessagesTableTableManager get mailMessages =>
      $$MailMessagesTableTableManager(_db, _db.mailMessages);
  $$MailTrustedSendersTableTableManager get mailTrustedSenders =>
      $$MailTrustedSendersTableTableManager(_db, _db.mailTrustedSenders);
}
