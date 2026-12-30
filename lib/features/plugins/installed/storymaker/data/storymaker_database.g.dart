// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'storymaker_database.dart';

// ignore_for_file: type=lint
class $StoriesTable extends Stories with TableInfo<$StoriesTable, Story> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $StoriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _summaryMeta = const VerificationMeta(
    'summary',
  );
  @override
  late final GeneratedColumn<String> summary = GeneratedColumn<String>(
    'summary',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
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
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    title,
    summary,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'stories';
  @override
  VerificationContext validateIntegrity(
    Insertable<Story> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('summary')) {
      context.handle(
        _summaryMeta,
        summary.isAcceptableOrUnknown(data['summary']!, _summaryMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Story map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Story(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      summary: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}summary'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $StoriesTable createAlias(String alias) {
    return $StoriesTable(attachedDatabase, alias);
  }
}

class Story extends DataClass implements Insertable<Story> {
  final int id;
  final String title;
  final String summary;
  final DateTime createdAt;
  final DateTime updatedAt;
  const Story({
    required this.id,
    required this.title,
    required this.summary,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['title'] = Variable<String>(title);
    map['summary'] = Variable<String>(summary);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  StoriesCompanion toCompanion(bool nullToAbsent) {
    return StoriesCompanion(
      id: Value(id),
      title: Value(title),
      summary: Value(summary),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory Story.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Story(
      id: serializer.fromJson<int>(json['id']),
      title: serializer.fromJson<String>(json['title']),
      summary: serializer.fromJson<String>(json['summary']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'title': serializer.toJson<String>(title),
      'summary': serializer.toJson<String>(summary),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  Story copyWith({
    int? id,
    String? title,
    String? summary,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => Story(
    id: id ?? this.id,
    title: title ?? this.title,
    summary: summary ?? this.summary,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  Story copyWithCompanion(StoriesCompanion data) {
    return Story(
      id: data.id.present ? data.id.value : this.id,
      title: data.title.present ? data.title.value : this.title,
      summary: data.summary.present ? data.summary.value : this.summary,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Story(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('summary: $summary, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, title, summary, createdAt, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Story &&
          other.id == this.id &&
          other.title == this.title &&
          other.summary == this.summary &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class StoriesCompanion extends UpdateCompanion<Story> {
  final Value<int> id;
  final Value<String> title;
  final Value<String> summary;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  const StoriesCompanion({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    this.summary = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  });
  StoriesCompanion.insert({
    this.id = const Value.absent(),
    required String title,
    this.summary = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  }) : title = Value(title);
  static Insertable<Story> custom({
    Expression<int>? id,
    Expression<String>? title,
    Expression<String>? summary,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (title != null) 'title': title,
      if (summary != null) 'summary': summary,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
    });
  }

  StoriesCompanion copyWith({
    Value<int>? id,
    Value<String>? title,
    Value<String>? summary,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
  }) {
    return StoriesCompanion(
      id: id ?? this.id,
      title: title ?? this.title,
      summary: summary ?? this.summary,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (summary.present) {
      map['summary'] = Variable<String>(summary.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('StoriesCompanion(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('summary: $summary, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }
}

class $StoryImagesTable extends StoryImages
    with TableInfo<$StoryImagesTable, StoryImage> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $StoryImagesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _storyIdMeta = const VerificationMeta(
    'storyId',
  );
  @override
  late final GeneratedColumn<int> storyId = GeneratedColumn<int>(
    'story_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES stories (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _bytesMeta = const VerificationMeta('bytes');
  @override
  late final GeneratedColumn<Uint8List> bytes = GeneratedColumn<Uint8List>(
    'bytes',
    aliasedName,
    false,
    type: DriftSqlType.blob,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, storyId, bytes];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'story_images';
  @override
  VerificationContext validateIntegrity(
    Insertable<StoryImage> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('story_id')) {
      context.handle(
        _storyIdMeta,
        storyId.isAcceptableOrUnknown(data['story_id']!, _storyIdMeta),
      );
    } else if (isInserting) {
      context.missing(_storyIdMeta);
    }
    if (data.containsKey('bytes')) {
      context.handle(
        _bytesMeta,
        bytes.isAcceptableOrUnknown(data['bytes']!, _bytesMeta),
      );
    } else if (isInserting) {
      context.missing(_bytesMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  StoryImage map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return StoryImage(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      storyId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}story_id'],
      )!,
      bytes: attachedDatabase.typeMapping.read(
        DriftSqlType.blob,
        data['${effectivePrefix}bytes'],
      )!,
    );
  }

  @override
  $StoryImagesTable createAlias(String alias) {
    return $StoryImagesTable(attachedDatabase, alias);
  }
}

class StoryImage extends DataClass implements Insertable<StoryImage> {
  final int id;
  final int storyId;
  final Uint8List bytes;
  const StoryImage({
    required this.id,
    required this.storyId,
    required this.bytes,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['story_id'] = Variable<int>(storyId);
    map['bytes'] = Variable<Uint8List>(bytes);
    return map;
  }

  StoryImagesCompanion toCompanion(bool nullToAbsent) {
    return StoryImagesCompanion(
      id: Value(id),
      storyId: Value(storyId),
      bytes: Value(bytes),
    );
  }

  factory StoryImage.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return StoryImage(
      id: serializer.fromJson<int>(json['id']),
      storyId: serializer.fromJson<int>(json['storyId']),
      bytes: serializer.fromJson<Uint8List>(json['bytes']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'storyId': serializer.toJson<int>(storyId),
      'bytes': serializer.toJson<Uint8List>(bytes),
    };
  }

  StoryImage copyWith({int? id, int? storyId, Uint8List? bytes}) => StoryImage(
    id: id ?? this.id,
    storyId: storyId ?? this.storyId,
    bytes: bytes ?? this.bytes,
  );
  StoryImage copyWithCompanion(StoryImagesCompanion data) {
    return StoryImage(
      id: data.id.present ? data.id.value : this.id,
      storyId: data.storyId.present ? data.storyId.value : this.storyId,
      bytes: data.bytes.present ? data.bytes.value : this.bytes,
    );
  }

  @override
  String toString() {
    return (StringBuffer('StoryImage(')
          ..write('id: $id, ')
          ..write('storyId: $storyId, ')
          ..write('bytes: $bytes')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, storyId, $driftBlobEquality.hash(bytes));
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is StoryImage &&
          other.id == this.id &&
          other.storyId == this.storyId &&
          $driftBlobEquality.equals(other.bytes, this.bytes));
}

class StoryImagesCompanion extends UpdateCompanion<StoryImage> {
  final Value<int> id;
  final Value<int> storyId;
  final Value<Uint8List> bytes;
  const StoryImagesCompanion({
    this.id = const Value.absent(),
    this.storyId = const Value.absent(),
    this.bytes = const Value.absent(),
  });
  StoryImagesCompanion.insert({
    this.id = const Value.absent(),
    required int storyId,
    required Uint8List bytes,
  }) : storyId = Value(storyId),
       bytes = Value(bytes);
  static Insertable<StoryImage> custom({
    Expression<int>? id,
    Expression<int>? storyId,
    Expression<Uint8List>? bytes,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (storyId != null) 'story_id': storyId,
      if (bytes != null) 'bytes': bytes,
    });
  }

  StoryImagesCompanion copyWith({
    Value<int>? id,
    Value<int>? storyId,
    Value<Uint8List>? bytes,
  }) {
    return StoryImagesCompanion(
      id: id ?? this.id,
      storyId: storyId ?? this.storyId,
      bytes: bytes ?? this.bytes,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (storyId.present) {
      map['story_id'] = Variable<int>(storyId.value);
    }
    if (bytes.present) {
      map['bytes'] = Variable<Uint8List>(bytes.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('StoryImagesCompanion(')
          ..write('id: $id, ')
          ..write('storyId: $storyId, ')
          ..write('bytes: $bytes')
          ..write(')'))
        .toString();
  }
}

class $StoryGroupsTable extends StoryGroups
    with TableInfo<$StoryGroupsTable, StoryGroup> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $StoryGroupsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _storyIdMeta = const VerificationMeta(
    'storyId',
  );
  @override
  late final GeneratedColumn<int> storyId = GeneratedColumn<int>(
    'story_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES stories (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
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
  static const VerificationMeta _positionMeta = const VerificationMeta(
    'position',
  );
  @override
  late final GeneratedColumn<int> position = GeneratedColumn<int>(
    'position',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _calendarMeta = const VerificationMeta(
    'calendar',
  );
  @override
  late final GeneratedColumn<String> calendar = GeneratedColumn<String>(
    'calendar',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    storyId,
    kind,
    name,
    position,
    calendar,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'story_groups';
  @override
  VerificationContext validateIntegrity(
    Insertable<StoryGroup> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('story_id')) {
      context.handle(
        _storyIdMeta,
        storyId.isAcceptableOrUnknown(data['story_id']!, _storyIdMeta),
      );
    } else if (isInserting) {
      context.missing(_storyIdMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('position')) {
      context.handle(
        _positionMeta,
        position.isAcceptableOrUnknown(data['position']!, _positionMeta),
      );
    }
    if (data.containsKey('calendar')) {
      context.handle(
        _calendarMeta,
        calendar.isAcceptableOrUnknown(data['calendar']!, _calendarMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  StoryGroup map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return StoryGroup(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      storyId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}story_id'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      position: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}position'],
      )!,
      calendar: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}calendar'],
      )!,
    );
  }

  @override
  $StoryGroupsTable createAlias(String alias) {
    return $StoryGroupsTable(attachedDatabase, alias);
  }
}

class StoryGroup extends DataClass implements Insertable<StoryGroup> {
  final int id;
  final int storyId;
  final String kind;
  final String name;
  final int position;

  /// Era names and month names of a timeline, as JSON.
  final String calendar;
  const StoryGroup({
    required this.id,
    required this.storyId,
    required this.kind,
    required this.name,
    required this.position,
    required this.calendar,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['story_id'] = Variable<int>(storyId);
    map['kind'] = Variable<String>(kind);
    map['name'] = Variable<String>(name);
    map['position'] = Variable<int>(position);
    map['calendar'] = Variable<String>(calendar);
    return map;
  }

  StoryGroupsCompanion toCompanion(bool nullToAbsent) {
    return StoryGroupsCompanion(
      id: Value(id),
      storyId: Value(storyId),
      kind: Value(kind),
      name: Value(name),
      position: Value(position),
      calendar: Value(calendar),
    );
  }

  factory StoryGroup.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return StoryGroup(
      id: serializer.fromJson<int>(json['id']),
      storyId: serializer.fromJson<int>(json['storyId']),
      kind: serializer.fromJson<String>(json['kind']),
      name: serializer.fromJson<String>(json['name']),
      position: serializer.fromJson<int>(json['position']),
      calendar: serializer.fromJson<String>(json['calendar']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'storyId': serializer.toJson<int>(storyId),
      'kind': serializer.toJson<String>(kind),
      'name': serializer.toJson<String>(name),
      'position': serializer.toJson<int>(position),
      'calendar': serializer.toJson<String>(calendar),
    };
  }

  StoryGroup copyWith({
    int? id,
    int? storyId,
    String? kind,
    String? name,
    int? position,
    String? calendar,
  }) => StoryGroup(
    id: id ?? this.id,
    storyId: storyId ?? this.storyId,
    kind: kind ?? this.kind,
    name: name ?? this.name,
    position: position ?? this.position,
    calendar: calendar ?? this.calendar,
  );
  StoryGroup copyWithCompanion(StoryGroupsCompanion data) {
    return StoryGroup(
      id: data.id.present ? data.id.value : this.id,
      storyId: data.storyId.present ? data.storyId.value : this.storyId,
      kind: data.kind.present ? data.kind.value : this.kind,
      name: data.name.present ? data.name.value : this.name,
      position: data.position.present ? data.position.value : this.position,
      calendar: data.calendar.present ? data.calendar.value : this.calendar,
    );
  }

  @override
  String toString() {
    return (StringBuffer('StoryGroup(')
          ..write('id: $id, ')
          ..write('storyId: $storyId, ')
          ..write('kind: $kind, ')
          ..write('name: $name, ')
          ..write('position: $position, ')
          ..write('calendar: $calendar')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, storyId, kind, name, position, calendar);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is StoryGroup &&
          other.id == this.id &&
          other.storyId == this.storyId &&
          other.kind == this.kind &&
          other.name == this.name &&
          other.position == this.position &&
          other.calendar == this.calendar);
}

class StoryGroupsCompanion extends UpdateCompanion<StoryGroup> {
  final Value<int> id;
  final Value<int> storyId;
  final Value<String> kind;
  final Value<String> name;
  final Value<int> position;
  final Value<String> calendar;
  const StoryGroupsCompanion({
    this.id = const Value.absent(),
    this.storyId = const Value.absent(),
    this.kind = const Value.absent(),
    this.name = const Value.absent(),
    this.position = const Value.absent(),
    this.calendar = const Value.absent(),
  });
  StoryGroupsCompanion.insert({
    this.id = const Value.absent(),
    required int storyId,
    required String kind,
    required String name,
    this.position = const Value.absent(),
    this.calendar = const Value.absent(),
  }) : storyId = Value(storyId),
       kind = Value(kind),
       name = Value(name);
  static Insertable<StoryGroup> custom({
    Expression<int>? id,
    Expression<int>? storyId,
    Expression<String>? kind,
    Expression<String>? name,
    Expression<int>? position,
    Expression<String>? calendar,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (storyId != null) 'story_id': storyId,
      if (kind != null) 'kind': kind,
      if (name != null) 'name': name,
      if (position != null) 'position': position,
      if (calendar != null) 'calendar': calendar,
    });
  }

  StoryGroupsCompanion copyWith({
    Value<int>? id,
    Value<int>? storyId,
    Value<String>? kind,
    Value<String>? name,
    Value<int>? position,
    Value<String>? calendar,
  }) {
    return StoryGroupsCompanion(
      id: id ?? this.id,
      storyId: storyId ?? this.storyId,
      kind: kind ?? this.kind,
      name: name ?? this.name,
      position: position ?? this.position,
      calendar: calendar ?? this.calendar,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (storyId.present) {
      map['story_id'] = Variable<int>(storyId.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (position.present) {
      map['position'] = Variable<int>(position.value);
    }
    if (calendar.present) {
      map['calendar'] = Variable<String>(calendar.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('StoryGroupsCompanion(')
          ..write('id: $id, ')
          ..write('storyId: $storyId, ')
          ..write('kind: $kind, ')
          ..write('name: $name, ')
          ..write('position: $position, ')
          ..write('calendar: $calendar')
          ..write(')'))
        .toString();
  }
}

class $StoryEntriesTable extends StoryEntries
    with TableInfo<$StoryEntriesTable, StoryEntry> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $StoryEntriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _storyIdMeta = const VerificationMeta(
    'storyId',
  );
  @override
  late final GeneratedColumn<int> storyId = GeneratedColumn<int>(
    'story_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES stories (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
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
  static const VerificationMeta _taglineMeta = const VerificationMeta(
    'tagline',
  );
  @override
  late final GeneratedColumn<String> tagline = GeneratedColumn<String>(
    'tagline',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _bodyMeta = const VerificationMeta('body');
  @override
  late final GeneratedColumn<String> body = GeneratedColumn<String>(
    'body',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _aliasesMeta = const VerificationMeta(
    'aliases',
  );
  @override
  late final GeneratedColumn<String> aliases = GeneratedColumn<String>(
    'aliases',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _tagsMeta = const VerificationMeta('tags');
  @override
  late final GeneratedColumn<String> tags = GeneratedColumn<String>(
    'tags',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _fieldsMeta = const VerificationMeta('fields');
  @override
  late final GeneratedColumn<String> fields = GeneratedColumn<String>(
    'fields',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _statsMeta = const VerificationMeta('stats');
  @override
  late final GeneratedColumn<String> stats = GeneratedColumn<String>(
    'stats',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _imageIdMeta = const VerificationMeta(
    'imageId',
  );
  @override
  late final GeneratedColumn<int> imageId = GeneratedColumn<int>(
    'image_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES story_images (id) ON DELETE SET NULL',
    ),
  );
  static const VerificationMeta _placeIdMeta = const VerificationMeta(
    'placeId',
  );
  @override
  late final GeneratedColumn<int> placeId = GeneratedColumn<int>(
    'place_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES story_entries (id) ON DELETE SET NULL',
    ),
  );
  static const VerificationMeta _groupIdMeta = const VerificationMeta(
    'groupId',
  );
  @override
  late final GeneratedColumn<int> groupId = GeneratedColumn<int>(
    'group_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES story_groups (id) ON DELETE SET NULL',
    ),
  );
  static const VerificationMeta _positionMeta = const VerificationMeta(
    'position',
  );
  @override
  late final GeneratedColumn<int> position = GeneratedColumn<int>(
    'position',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _progressMeta = const VerificationMeta(
    'progress',
  );
  @override
  late final GeneratedColumn<int> progress = GeneratedColumn<int>(
    'progress',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _yearMeta = const VerificationMeta('year');
  @override
  late final GeneratedColumn<int> year = GeneratedColumn<int>(
    'year',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _monthMeta = const VerificationMeta('month');
  @override
  late final GeneratedColumn<int> month = GeneratedColumn<int>(
    'month',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _dayMeta = const VerificationMeta('day');
  @override
  late final GeneratedColumn<int> day = GeneratedColumn<int>(
    'day',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _endYearMeta = const VerificationMeta(
    'endYear',
  );
  @override
  late final GeneratedColumn<int> endYear = GeneratedColumn<int>(
    'end_year',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _graphXMeta = const VerificationMeta('graphX');
  @override
  late final GeneratedColumn<double> graphX = GeneratedColumn<double>(
    'graph_x',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _graphYMeta = const VerificationMeta('graphY');
  @override
  late final GeneratedColumn<double> graphY = GeneratedColumn<double>(
    'graph_y',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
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
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    storyId,
    kind,
    name,
    tagline,
    body,
    aliases,
    tags,
    fields,
    stats,
    imageId,
    placeId,
    groupId,
    position,
    progress,
    year,
    month,
    day,
    endYear,
    graphX,
    graphY,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'story_entries';
  @override
  VerificationContext validateIntegrity(
    Insertable<StoryEntry> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('story_id')) {
      context.handle(
        _storyIdMeta,
        storyId.isAcceptableOrUnknown(data['story_id']!, _storyIdMeta),
      );
    } else if (isInserting) {
      context.missing(_storyIdMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('tagline')) {
      context.handle(
        _taglineMeta,
        tagline.isAcceptableOrUnknown(data['tagline']!, _taglineMeta),
      );
    }
    if (data.containsKey('body')) {
      context.handle(
        _bodyMeta,
        body.isAcceptableOrUnknown(data['body']!, _bodyMeta),
      );
    }
    if (data.containsKey('aliases')) {
      context.handle(
        _aliasesMeta,
        aliases.isAcceptableOrUnknown(data['aliases']!, _aliasesMeta),
      );
    }
    if (data.containsKey('tags')) {
      context.handle(
        _tagsMeta,
        tags.isAcceptableOrUnknown(data['tags']!, _tagsMeta),
      );
    }
    if (data.containsKey('fields')) {
      context.handle(
        _fieldsMeta,
        fields.isAcceptableOrUnknown(data['fields']!, _fieldsMeta),
      );
    }
    if (data.containsKey('stats')) {
      context.handle(
        _statsMeta,
        stats.isAcceptableOrUnknown(data['stats']!, _statsMeta),
      );
    }
    if (data.containsKey('image_id')) {
      context.handle(
        _imageIdMeta,
        imageId.isAcceptableOrUnknown(data['image_id']!, _imageIdMeta),
      );
    }
    if (data.containsKey('place_id')) {
      context.handle(
        _placeIdMeta,
        placeId.isAcceptableOrUnknown(data['place_id']!, _placeIdMeta),
      );
    }
    if (data.containsKey('group_id')) {
      context.handle(
        _groupIdMeta,
        groupId.isAcceptableOrUnknown(data['group_id']!, _groupIdMeta),
      );
    }
    if (data.containsKey('position')) {
      context.handle(
        _positionMeta,
        position.isAcceptableOrUnknown(data['position']!, _positionMeta),
      );
    }
    if (data.containsKey('progress')) {
      context.handle(
        _progressMeta,
        progress.isAcceptableOrUnknown(data['progress']!, _progressMeta),
      );
    }
    if (data.containsKey('year')) {
      context.handle(
        _yearMeta,
        year.isAcceptableOrUnknown(data['year']!, _yearMeta),
      );
    }
    if (data.containsKey('month')) {
      context.handle(
        _monthMeta,
        month.isAcceptableOrUnknown(data['month']!, _monthMeta),
      );
    }
    if (data.containsKey('day')) {
      context.handle(
        _dayMeta,
        day.isAcceptableOrUnknown(data['day']!, _dayMeta),
      );
    }
    if (data.containsKey('end_year')) {
      context.handle(
        _endYearMeta,
        endYear.isAcceptableOrUnknown(data['end_year']!, _endYearMeta),
      );
    }
    if (data.containsKey('graph_x')) {
      context.handle(
        _graphXMeta,
        graphX.isAcceptableOrUnknown(data['graph_x']!, _graphXMeta),
      );
    }
    if (data.containsKey('graph_y')) {
      context.handle(
        _graphYMeta,
        graphY.isAcceptableOrUnknown(data['graph_y']!, _graphYMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  StoryEntry map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return StoryEntry(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      storyId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}story_id'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      tagline: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tagline'],
      )!,
      body: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}body'],
      )!,
      aliases: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}aliases'],
      )!,
      tags: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tags'],
      )!,
      fields: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}fields'],
      )!,
      stats: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}stats'],
      )!,
      imageId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}image_id'],
      ),
      placeId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}place_id'],
      ),
      groupId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}group_id'],
      ),
      position: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}position'],
      )!,
      progress: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}progress'],
      )!,
      year: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}year'],
      ),
      month: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}month'],
      ),
      day: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}day'],
      ),
      endYear: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}end_year'],
      ),
      graphX: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}graph_x'],
      ),
      graphY: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}graph_y'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $StoryEntriesTable createAlias(String alias) {
    return $StoryEntriesTable(attachedDatabase, alias);
  }
}

class StoryEntry extends DataClass implements Insertable<StoryEntry> {
  final int id;
  final int storyId;
  final String kind;
  final String name;
  final String tagline;
  final String body;

  /// Other names, one per line.
  final String aliases;
  final String tags;

  /// JSON lists of `StoryField` and `StoryStat`.
  final String fields;
  final String stats;
  final int? imageId;

  /// Where it is: a character's home, a city's country, an event's stage.
  final int? placeId;

  /// The plotline of a scene or the timeline of an event.
  final int? groupId;
  final int position;

  /// How far a scene is: 0 idea, 1 draft, 2 done.
  final int progress;

  /// Years before the first one are negative; there is no year 0.
  final int? year;
  final int? month;
  final int? day;
  final int? endYear;

  /// Where the user dragged it on the connections canvas.
  final double? graphX;
  final double? graphY;
  final DateTime createdAt;
  final DateTime updatedAt;
  const StoryEntry({
    required this.id,
    required this.storyId,
    required this.kind,
    required this.name,
    required this.tagline,
    required this.body,
    required this.aliases,
    required this.tags,
    required this.fields,
    required this.stats,
    this.imageId,
    this.placeId,
    this.groupId,
    required this.position,
    required this.progress,
    this.year,
    this.month,
    this.day,
    this.endYear,
    this.graphX,
    this.graphY,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['story_id'] = Variable<int>(storyId);
    map['kind'] = Variable<String>(kind);
    map['name'] = Variable<String>(name);
    map['tagline'] = Variable<String>(tagline);
    map['body'] = Variable<String>(body);
    map['aliases'] = Variable<String>(aliases);
    map['tags'] = Variable<String>(tags);
    map['fields'] = Variable<String>(fields);
    map['stats'] = Variable<String>(stats);
    if (!nullToAbsent || imageId != null) {
      map['image_id'] = Variable<int>(imageId);
    }
    if (!nullToAbsent || placeId != null) {
      map['place_id'] = Variable<int>(placeId);
    }
    if (!nullToAbsent || groupId != null) {
      map['group_id'] = Variable<int>(groupId);
    }
    map['position'] = Variable<int>(position);
    map['progress'] = Variable<int>(progress);
    if (!nullToAbsent || year != null) {
      map['year'] = Variable<int>(year);
    }
    if (!nullToAbsent || month != null) {
      map['month'] = Variable<int>(month);
    }
    if (!nullToAbsent || day != null) {
      map['day'] = Variable<int>(day);
    }
    if (!nullToAbsent || endYear != null) {
      map['end_year'] = Variable<int>(endYear);
    }
    if (!nullToAbsent || graphX != null) {
      map['graph_x'] = Variable<double>(graphX);
    }
    if (!nullToAbsent || graphY != null) {
      map['graph_y'] = Variable<double>(graphY);
    }
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  StoryEntriesCompanion toCompanion(bool nullToAbsent) {
    return StoryEntriesCompanion(
      id: Value(id),
      storyId: Value(storyId),
      kind: Value(kind),
      name: Value(name),
      tagline: Value(tagline),
      body: Value(body),
      aliases: Value(aliases),
      tags: Value(tags),
      fields: Value(fields),
      stats: Value(stats),
      imageId: imageId == null && nullToAbsent
          ? const Value.absent()
          : Value(imageId),
      placeId: placeId == null && nullToAbsent
          ? const Value.absent()
          : Value(placeId),
      groupId: groupId == null && nullToAbsent
          ? const Value.absent()
          : Value(groupId),
      position: Value(position),
      progress: Value(progress),
      year: year == null && nullToAbsent ? const Value.absent() : Value(year),
      month: month == null && nullToAbsent
          ? const Value.absent()
          : Value(month),
      day: day == null && nullToAbsent ? const Value.absent() : Value(day),
      endYear: endYear == null && nullToAbsent
          ? const Value.absent()
          : Value(endYear),
      graphX: graphX == null && nullToAbsent
          ? const Value.absent()
          : Value(graphX),
      graphY: graphY == null && nullToAbsent
          ? const Value.absent()
          : Value(graphY),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory StoryEntry.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return StoryEntry(
      id: serializer.fromJson<int>(json['id']),
      storyId: serializer.fromJson<int>(json['storyId']),
      kind: serializer.fromJson<String>(json['kind']),
      name: serializer.fromJson<String>(json['name']),
      tagline: serializer.fromJson<String>(json['tagline']),
      body: serializer.fromJson<String>(json['body']),
      aliases: serializer.fromJson<String>(json['aliases']),
      tags: serializer.fromJson<String>(json['tags']),
      fields: serializer.fromJson<String>(json['fields']),
      stats: serializer.fromJson<String>(json['stats']),
      imageId: serializer.fromJson<int?>(json['imageId']),
      placeId: serializer.fromJson<int?>(json['placeId']),
      groupId: serializer.fromJson<int?>(json['groupId']),
      position: serializer.fromJson<int>(json['position']),
      progress: serializer.fromJson<int>(json['progress']),
      year: serializer.fromJson<int?>(json['year']),
      month: serializer.fromJson<int?>(json['month']),
      day: serializer.fromJson<int?>(json['day']),
      endYear: serializer.fromJson<int?>(json['endYear']),
      graphX: serializer.fromJson<double?>(json['graphX']),
      graphY: serializer.fromJson<double?>(json['graphY']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'storyId': serializer.toJson<int>(storyId),
      'kind': serializer.toJson<String>(kind),
      'name': serializer.toJson<String>(name),
      'tagline': serializer.toJson<String>(tagline),
      'body': serializer.toJson<String>(body),
      'aliases': serializer.toJson<String>(aliases),
      'tags': serializer.toJson<String>(tags),
      'fields': serializer.toJson<String>(fields),
      'stats': serializer.toJson<String>(stats),
      'imageId': serializer.toJson<int?>(imageId),
      'placeId': serializer.toJson<int?>(placeId),
      'groupId': serializer.toJson<int?>(groupId),
      'position': serializer.toJson<int>(position),
      'progress': serializer.toJson<int>(progress),
      'year': serializer.toJson<int?>(year),
      'month': serializer.toJson<int?>(month),
      'day': serializer.toJson<int?>(day),
      'endYear': serializer.toJson<int?>(endYear),
      'graphX': serializer.toJson<double?>(graphX),
      'graphY': serializer.toJson<double?>(graphY),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  StoryEntry copyWith({
    int? id,
    int? storyId,
    String? kind,
    String? name,
    String? tagline,
    String? body,
    String? aliases,
    String? tags,
    String? fields,
    String? stats,
    Value<int?> imageId = const Value.absent(),
    Value<int?> placeId = const Value.absent(),
    Value<int?> groupId = const Value.absent(),
    int? position,
    int? progress,
    Value<int?> year = const Value.absent(),
    Value<int?> month = const Value.absent(),
    Value<int?> day = const Value.absent(),
    Value<int?> endYear = const Value.absent(),
    Value<double?> graphX = const Value.absent(),
    Value<double?> graphY = const Value.absent(),
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => StoryEntry(
    id: id ?? this.id,
    storyId: storyId ?? this.storyId,
    kind: kind ?? this.kind,
    name: name ?? this.name,
    tagline: tagline ?? this.tagline,
    body: body ?? this.body,
    aliases: aliases ?? this.aliases,
    tags: tags ?? this.tags,
    fields: fields ?? this.fields,
    stats: stats ?? this.stats,
    imageId: imageId.present ? imageId.value : this.imageId,
    placeId: placeId.present ? placeId.value : this.placeId,
    groupId: groupId.present ? groupId.value : this.groupId,
    position: position ?? this.position,
    progress: progress ?? this.progress,
    year: year.present ? year.value : this.year,
    month: month.present ? month.value : this.month,
    day: day.present ? day.value : this.day,
    endYear: endYear.present ? endYear.value : this.endYear,
    graphX: graphX.present ? graphX.value : this.graphX,
    graphY: graphY.present ? graphY.value : this.graphY,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  StoryEntry copyWithCompanion(StoryEntriesCompanion data) {
    return StoryEntry(
      id: data.id.present ? data.id.value : this.id,
      storyId: data.storyId.present ? data.storyId.value : this.storyId,
      kind: data.kind.present ? data.kind.value : this.kind,
      name: data.name.present ? data.name.value : this.name,
      tagline: data.tagline.present ? data.tagline.value : this.tagline,
      body: data.body.present ? data.body.value : this.body,
      aliases: data.aliases.present ? data.aliases.value : this.aliases,
      tags: data.tags.present ? data.tags.value : this.tags,
      fields: data.fields.present ? data.fields.value : this.fields,
      stats: data.stats.present ? data.stats.value : this.stats,
      imageId: data.imageId.present ? data.imageId.value : this.imageId,
      placeId: data.placeId.present ? data.placeId.value : this.placeId,
      groupId: data.groupId.present ? data.groupId.value : this.groupId,
      position: data.position.present ? data.position.value : this.position,
      progress: data.progress.present ? data.progress.value : this.progress,
      year: data.year.present ? data.year.value : this.year,
      month: data.month.present ? data.month.value : this.month,
      day: data.day.present ? data.day.value : this.day,
      endYear: data.endYear.present ? data.endYear.value : this.endYear,
      graphX: data.graphX.present ? data.graphX.value : this.graphX,
      graphY: data.graphY.present ? data.graphY.value : this.graphY,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('StoryEntry(')
          ..write('id: $id, ')
          ..write('storyId: $storyId, ')
          ..write('kind: $kind, ')
          ..write('name: $name, ')
          ..write('tagline: $tagline, ')
          ..write('body: $body, ')
          ..write('aliases: $aliases, ')
          ..write('tags: $tags, ')
          ..write('fields: $fields, ')
          ..write('stats: $stats, ')
          ..write('imageId: $imageId, ')
          ..write('placeId: $placeId, ')
          ..write('groupId: $groupId, ')
          ..write('position: $position, ')
          ..write('progress: $progress, ')
          ..write('year: $year, ')
          ..write('month: $month, ')
          ..write('day: $day, ')
          ..write('endYear: $endYear, ')
          ..write('graphX: $graphX, ')
          ..write('graphY: $graphY, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hashAll([
    id,
    storyId,
    kind,
    name,
    tagline,
    body,
    aliases,
    tags,
    fields,
    stats,
    imageId,
    placeId,
    groupId,
    position,
    progress,
    year,
    month,
    day,
    endYear,
    graphX,
    graphY,
    createdAt,
    updatedAt,
  ]);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is StoryEntry &&
          other.id == this.id &&
          other.storyId == this.storyId &&
          other.kind == this.kind &&
          other.name == this.name &&
          other.tagline == this.tagline &&
          other.body == this.body &&
          other.aliases == this.aliases &&
          other.tags == this.tags &&
          other.fields == this.fields &&
          other.stats == this.stats &&
          other.imageId == this.imageId &&
          other.placeId == this.placeId &&
          other.groupId == this.groupId &&
          other.position == this.position &&
          other.progress == this.progress &&
          other.year == this.year &&
          other.month == this.month &&
          other.day == this.day &&
          other.endYear == this.endYear &&
          other.graphX == this.graphX &&
          other.graphY == this.graphY &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class StoryEntriesCompanion extends UpdateCompanion<StoryEntry> {
  final Value<int> id;
  final Value<int> storyId;
  final Value<String> kind;
  final Value<String> name;
  final Value<String> tagline;
  final Value<String> body;
  final Value<String> aliases;
  final Value<String> tags;
  final Value<String> fields;
  final Value<String> stats;
  final Value<int?> imageId;
  final Value<int?> placeId;
  final Value<int?> groupId;
  final Value<int> position;
  final Value<int> progress;
  final Value<int?> year;
  final Value<int?> month;
  final Value<int?> day;
  final Value<int?> endYear;
  final Value<double?> graphX;
  final Value<double?> graphY;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  const StoryEntriesCompanion({
    this.id = const Value.absent(),
    this.storyId = const Value.absent(),
    this.kind = const Value.absent(),
    this.name = const Value.absent(),
    this.tagline = const Value.absent(),
    this.body = const Value.absent(),
    this.aliases = const Value.absent(),
    this.tags = const Value.absent(),
    this.fields = const Value.absent(),
    this.stats = const Value.absent(),
    this.imageId = const Value.absent(),
    this.placeId = const Value.absent(),
    this.groupId = const Value.absent(),
    this.position = const Value.absent(),
    this.progress = const Value.absent(),
    this.year = const Value.absent(),
    this.month = const Value.absent(),
    this.day = const Value.absent(),
    this.endYear = const Value.absent(),
    this.graphX = const Value.absent(),
    this.graphY = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  });
  StoryEntriesCompanion.insert({
    this.id = const Value.absent(),
    required int storyId,
    required String kind,
    required String name,
    this.tagline = const Value.absent(),
    this.body = const Value.absent(),
    this.aliases = const Value.absent(),
    this.tags = const Value.absent(),
    this.fields = const Value.absent(),
    this.stats = const Value.absent(),
    this.imageId = const Value.absent(),
    this.placeId = const Value.absent(),
    this.groupId = const Value.absent(),
    this.position = const Value.absent(),
    this.progress = const Value.absent(),
    this.year = const Value.absent(),
    this.month = const Value.absent(),
    this.day = const Value.absent(),
    this.endYear = const Value.absent(),
    this.graphX = const Value.absent(),
    this.graphY = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  }) : storyId = Value(storyId),
       kind = Value(kind),
       name = Value(name);
  static Insertable<StoryEntry> custom({
    Expression<int>? id,
    Expression<int>? storyId,
    Expression<String>? kind,
    Expression<String>? name,
    Expression<String>? tagline,
    Expression<String>? body,
    Expression<String>? aliases,
    Expression<String>? tags,
    Expression<String>? fields,
    Expression<String>? stats,
    Expression<int>? imageId,
    Expression<int>? placeId,
    Expression<int>? groupId,
    Expression<int>? position,
    Expression<int>? progress,
    Expression<int>? year,
    Expression<int>? month,
    Expression<int>? day,
    Expression<int>? endYear,
    Expression<double>? graphX,
    Expression<double>? graphY,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (storyId != null) 'story_id': storyId,
      if (kind != null) 'kind': kind,
      if (name != null) 'name': name,
      if (tagline != null) 'tagline': tagline,
      if (body != null) 'body': body,
      if (aliases != null) 'aliases': aliases,
      if (tags != null) 'tags': tags,
      if (fields != null) 'fields': fields,
      if (stats != null) 'stats': stats,
      if (imageId != null) 'image_id': imageId,
      if (placeId != null) 'place_id': placeId,
      if (groupId != null) 'group_id': groupId,
      if (position != null) 'position': position,
      if (progress != null) 'progress': progress,
      if (year != null) 'year': year,
      if (month != null) 'month': month,
      if (day != null) 'day': day,
      if (endYear != null) 'end_year': endYear,
      if (graphX != null) 'graph_x': graphX,
      if (graphY != null) 'graph_y': graphY,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
    });
  }

  StoryEntriesCompanion copyWith({
    Value<int>? id,
    Value<int>? storyId,
    Value<String>? kind,
    Value<String>? name,
    Value<String>? tagline,
    Value<String>? body,
    Value<String>? aliases,
    Value<String>? tags,
    Value<String>? fields,
    Value<String>? stats,
    Value<int?>? imageId,
    Value<int?>? placeId,
    Value<int?>? groupId,
    Value<int>? position,
    Value<int>? progress,
    Value<int?>? year,
    Value<int?>? month,
    Value<int?>? day,
    Value<int?>? endYear,
    Value<double?>? graphX,
    Value<double?>? graphY,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
  }) {
    return StoryEntriesCompanion(
      id: id ?? this.id,
      storyId: storyId ?? this.storyId,
      kind: kind ?? this.kind,
      name: name ?? this.name,
      tagline: tagline ?? this.tagline,
      body: body ?? this.body,
      aliases: aliases ?? this.aliases,
      tags: tags ?? this.tags,
      fields: fields ?? this.fields,
      stats: stats ?? this.stats,
      imageId: imageId ?? this.imageId,
      placeId: placeId ?? this.placeId,
      groupId: groupId ?? this.groupId,
      position: position ?? this.position,
      progress: progress ?? this.progress,
      year: year ?? this.year,
      month: month ?? this.month,
      day: day ?? this.day,
      endYear: endYear ?? this.endYear,
      graphX: graphX ?? this.graphX,
      graphY: graphY ?? this.graphY,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (storyId.present) {
      map['story_id'] = Variable<int>(storyId.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (tagline.present) {
      map['tagline'] = Variable<String>(tagline.value);
    }
    if (body.present) {
      map['body'] = Variable<String>(body.value);
    }
    if (aliases.present) {
      map['aliases'] = Variable<String>(aliases.value);
    }
    if (tags.present) {
      map['tags'] = Variable<String>(tags.value);
    }
    if (fields.present) {
      map['fields'] = Variable<String>(fields.value);
    }
    if (stats.present) {
      map['stats'] = Variable<String>(stats.value);
    }
    if (imageId.present) {
      map['image_id'] = Variable<int>(imageId.value);
    }
    if (placeId.present) {
      map['place_id'] = Variable<int>(placeId.value);
    }
    if (groupId.present) {
      map['group_id'] = Variable<int>(groupId.value);
    }
    if (position.present) {
      map['position'] = Variable<int>(position.value);
    }
    if (progress.present) {
      map['progress'] = Variable<int>(progress.value);
    }
    if (year.present) {
      map['year'] = Variable<int>(year.value);
    }
    if (month.present) {
      map['month'] = Variable<int>(month.value);
    }
    if (day.present) {
      map['day'] = Variable<int>(day.value);
    }
    if (endYear.present) {
      map['end_year'] = Variable<int>(endYear.value);
    }
    if (graphX.present) {
      map['graph_x'] = Variable<double>(graphX.value);
    }
    if (graphY.present) {
      map['graph_y'] = Variable<double>(graphY.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('StoryEntriesCompanion(')
          ..write('id: $id, ')
          ..write('storyId: $storyId, ')
          ..write('kind: $kind, ')
          ..write('name: $name, ')
          ..write('tagline: $tagline, ')
          ..write('body: $body, ')
          ..write('aliases: $aliases, ')
          ..write('tags: $tags, ')
          ..write('fields: $fields, ')
          ..write('stats: $stats, ')
          ..write('imageId: $imageId, ')
          ..write('placeId: $placeId, ')
          ..write('groupId: $groupId, ')
          ..write('position: $position, ')
          ..write('progress: $progress, ')
          ..write('year: $year, ')
          ..write('month: $month, ')
          ..write('day: $day, ')
          ..write('endYear: $endYear, ')
          ..write('graphX: $graphX, ')
          ..write('graphY: $graphY, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }
}

class $StoryLinksTable extends StoryLinks
    with TableInfo<$StoryLinksTable, StoryLink> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $StoryLinksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _storyIdMeta = const VerificationMeta(
    'storyId',
  );
  @override
  late final GeneratedColumn<int> storyId = GeneratedColumn<int>(
    'story_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES stories (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _fromIdMeta = const VerificationMeta('fromId');
  @override
  late final GeneratedColumn<int> fromId = GeneratedColumn<int>(
    'from_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES story_entries (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _toIdMeta = const VerificationMeta('toId');
  @override
  late final GeneratedColumn<int> toId = GeneratedColumn<int>(
    'to_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES story_entries (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _relationMeta = const VerificationMeta(
    'relation',
  );
  @override
  late final GeneratedColumn<String> relation = GeneratedColumn<String>(
    'relation',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, storyId, fromId, toId, relation];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'story_links';
  @override
  VerificationContext validateIntegrity(
    Insertable<StoryLink> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('story_id')) {
      context.handle(
        _storyIdMeta,
        storyId.isAcceptableOrUnknown(data['story_id']!, _storyIdMeta),
      );
    } else if (isInserting) {
      context.missing(_storyIdMeta);
    }
    if (data.containsKey('from_id')) {
      context.handle(
        _fromIdMeta,
        fromId.isAcceptableOrUnknown(data['from_id']!, _fromIdMeta),
      );
    } else if (isInserting) {
      context.missing(_fromIdMeta);
    }
    if (data.containsKey('to_id')) {
      context.handle(
        _toIdMeta,
        toId.isAcceptableOrUnknown(data['to_id']!, _toIdMeta),
      );
    } else if (isInserting) {
      context.missing(_toIdMeta);
    }
    if (data.containsKey('relation')) {
      context.handle(
        _relationMeta,
        relation.isAcceptableOrUnknown(data['relation']!, _relationMeta),
      );
    } else if (isInserting) {
      context.missing(_relationMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  StoryLink map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return StoryLink(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      storyId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}story_id'],
      )!,
      fromId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}from_id'],
      )!,
      toId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}to_id'],
      )!,
      relation: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}relation'],
      )!,
    );
  }

  @override
  $StoryLinksTable createAlias(String alias) {
    return $StoryLinksTable(attachedDatabase, alias);
  }
}

class StoryLink extends DataClass implements Insertable<StoryLink> {
  final int id;
  final int storyId;
  final int fromId;
  final int toId;
  final String relation;
  const StoryLink({
    required this.id,
    required this.storyId,
    required this.fromId,
    required this.toId,
    required this.relation,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['story_id'] = Variable<int>(storyId);
    map['from_id'] = Variable<int>(fromId);
    map['to_id'] = Variable<int>(toId);
    map['relation'] = Variable<String>(relation);
    return map;
  }

  StoryLinksCompanion toCompanion(bool nullToAbsent) {
    return StoryLinksCompanion(
      id: Value(id),
      storyId: Value(storyId),
      fromId: Value(fromId),
      toId: Value(toId),
      relation: Value(relation),
    );
  }

  factory StoryLink.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return StoryLink(
      id: serializer.fromJson<int>(json['id']),
      storyId: serializer.fromJson<int>(json['storyId']),
      fromId: serializer.fromJson<int>(json['fromId']),
      toId: serializer.fromJson<int>(json['toId']),
      relation: serializer.fromJson<String>(json['relation']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'storyId': serializer.toJson<int>(storyId),
      'fromId': serializer.toJson<int>(fromId),
      'toId': serializer.toJson<int>(toId),
      'relation': serializer.toJson<String>(relation),
    };
  }

  StoryLink copyWith({
    int? id,
    int? storyId,
    int? fromId,
    int? toId,
    String? relation,
  }) => StoryLink(
    id: id ?? this.id,
    storyId: storyId ?? this.storyId,
    fromId: fromId ?? this.fromId,
    toId: toId ?? this.toId,
    relation: relation ?? this.relation,
  );
  StoryLink copyWithCompanion(StoryLinksCompanion data) {
    return StoryLink(
      id: data.id.present ? data.id.value : this.id,
      storyId: data.storyId.present ? data.storyId.value : this.storyId,
      fromId: data.fromId.present ? data.fromId.value : this.fromId,
      toId: data.toId.present ? data.toId.value : this.toId,
      relation: data.relation.present ? data.relation.value : this.relation,
    );
  }

  @override
  String toString() {
    return (StringBuffer('StoryLink(')
          ..write('id: $id, ')
          ..write('storyId: $storyId, ')
          ..write('fromId: $fromId, ')
          ..write('toId: $toId, ')
          ..write('relation: $relation')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, storyId, fromId, toId, relation);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is StoryLink &&
          other.id == this.id &&
          other.storyId == this.storyId &&
          other.fromId == this.fromId &&
          other.toId == this.toId &&
          other.relation == this.relation);
}

class StoryLinksCompanion extends UpdateCompanion<StoryLink> {
  final Value<int> id;
  final Value<int> storyId;
  final Value<int> fromId;
  final Value<int> toId;
  final Value<String> relation;
  const StoryLinksCompanion({
    this.id = const Value.absent(),
    this.storyId = const Value.absent(),
    this.fromId = const Value.absent(),
    this.toId = const Value.absent(),
    this.relation = const Value.absent(),
  });
  StoryLinksCompanion.insert({
    this.id = const Value.absent(),
    required int storyId,
    required int fromId,
    required int toId,
    required String relation,
  }) : storyId = Value(storyId),
       fromId = Value(fromId),
       toId = Value(toId),
       relation = Value(relation);
  static Insertable<StoryLink> custom({
    Expression<int>? id,
    Expression<int>? storyId,
    Expression<int>? fromId,
    Expression<int>? toId,
    Expression<String>? relation,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (storyId != null) 'story_id': storyId,
      if (fromId != null) 'from_id': fromId,
      if (toId != null) 'to_id': toId,
      if (relation != null) 'relation': relation,
    });
  }

  StoryLinksCompanion copyWith({
    Value<int>? id,
    Value<int>? storyId,
    Value<int>? fromId,
    Value<int>? toId,
    Value<String>? relation,
  }) {
    return StoryLinksCompanion(
      id: id ?? this.id,
      storyId: storyId ?? this.storyId,
      fromId: fromId ?? this.fromId,
      toId: toId ?? this.toId,
      relation: relation ?? this.relation,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (storyId.present) {
      map['story_id'] = Variable<int>(storyId.value);
    }
    if (fromId.present) {
      map['from_id'] = Variable<int>(fromId.value);
    }
    if (toId.present) {
      map['to_id'] = Variable<int>(toId.value);
    }
    if (relation.present) {
      map['relation'] = Variable<String>(relation.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('StoryLinksCompanion(')
          ..write('id: $id, ')
          ..write('storyId: $storyId, ')
          ..write('fromId: $fromId, ')
          ..write('toId: $toId, ')
          ..write('relation: $relation')
          ..write(')'))
        .toString();
  }
}

class $StoryMapsTable extends StoryMaps
    with TableInfo<$StoryMapsTable, StoryMap> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $StoryMapsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _storyIdMeta = const VerificationMeta(
    'storyId',
  );
  @override
  late final GeneratedColumn<int> storyId = GeneratedColumn<int>(
    'story_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES stories (id) ON DELETE CASCADE',
    ),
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
  static const VerificationMeta _imageIdMeta = const VerificationMeta(
    'imageId',
  );
  @override
  late final GeneratedColumn<int> imageId = GeneratedColumn<int>(
    'image_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES story_images (id) ON DELETE SET NULL',
    ),
  );
  static const VerificationMeta _terrainMeta = const VerificationMeta(
    'terrain',
  );
  @override
  late final GeneratedColumn<String> terrain = GeneratedColumn<String>(
    'terrain',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
  );
  @override
  List<GeneratedColumn> get $columns => [id, storyId, name, imageId, terrain];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'story_maps';
  @override
  VerificationContext validateIntegrity(
    Insertable<StoryMap> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('story_id')) {
      context.handle(
        _storyIdMeta,
        storyId.isAcceptableOrUnknown(data['story_id']!, _storyIdMeta),
      );
    } else if (isInserting) {
      context.missing(_storyIdMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('image_id')) {
      context.handle(
        _imageIdMeta,
        imageId.isAcceptableOrUnknown(data['image_id']!, _imageIdMeta),
      );
    }
    if (data.containsKey('terrain')) {
      context.handle(
        _terrainMeta,
        terrain.isAcceptableOrUnknown(data['terrain']!, _terrainMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  StoryMap map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return StoryMap(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      storyId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}story_id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      imageId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}image_id'],
      ),
      terrain: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}terrain'],
      )!,
    );
  }

  @override
  $StoryMapsTable createAlias(String alias) {
    return $StoryMapsTable(attachedDatabase, alias);
  }
}

class StoryMap extends DataClass implements Insertable<StoryMap> {
  final int id;
  final int storyId;
  final String name;
  final int? imageId;
  final String terrain;
  const StoryMap({
    required this.id,
    required this.storyId,
    required this.name,
    this.imageId,
    required this.terrain,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['story_id'] = Variable<int>(storyId);
    map['name'] = Variable<String>(name);
    if (!nullToAbsent || imageId != null) {
      map['image_id'] = Variable<int>(imageId);
    }
    map['terrain'] = Variable<String>(terrain);
    return map;
  }

  StoryMapsCompanion toCompanion(bool nullToAbsent) {
    return StoryMapsCompanion(
      id: Value(id),
      storyId: Value(storyId),
      name: Value(name),
      imageId: imageId == null && nullToAbsent
          ? const Value.absent()
          : Value(imageId),
      terrain: Value(terrain),
    );
  }

  factory StoryMap.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return StoryMap(
      id: serializer.fromJson<int>(json['id']),
      storyId: serializer.fromJson<int>(json['storyId']),
      name: serializer.fromJson<String>(json['name']),
      imageId: serializer.fromJson<int?>(json['imageId']),
      terrain: serializer.fromJson<String>(json['terrain']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'storyId': serializer.toJson<int>(storyId),
      'name': serializer.toJson<String>(name),
      'imageId': serializer.toJson<int?>(imageId),
      'terrain': serializer.toJson<String>(terrain),
    };
  }

  StoryMap copyWith({
    int? id,
    int? storyId,
    String? name,
    Value<int?> imageId = const Value.absent(),
    String? terrain,
  }) => StoryMap(
    id: id ?? this.id,
    storyId: storyId ?? this.storyId,
    name: name ?? this.name,
    imageId: imageId.present ? imageId.value : this.imageId,
    terrain: terrain ?? this.terrain,
  );
  StoryMap copyWithCompanion(StoryMapsCompanion data) {
    return StoryMap(
      id: data.id.present ? data.id.value : this.id,
      storyId: data.storyId.present ? data.storyId.value : this.storyId,
      name: data.name.present ? data.name.value : this.name,
      imageId: data.imageId.present ? data.imageId.value : this.imageId,
      terrain: data.terrain.present ? data.terrain.value : this.terrain,
    );
  }

  @override
  String toString() {
    return (StringBuffer('StoryMap(')
          ..write('id: $id, ')
          ..write('storyId: $storyId, ')
          ..write('name: $name, ')
          ..write('imageId: $imageId, ')
          ..write('terrain: $terrain')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, storyId, name, imageId, terrain);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is StoryMap &&
          other.id == this.id &&
          other.storyId == this.storyId &&
          other.name == this.name &&
          other.imageId == this.imageId &&
          other.terrain == this.terrain);
}

class StoryMapsCompanion extends UpdateCompanion<StoryMap> {
  final Value<int> id;
  final Value<int> storyId;
  final Value<String> name;
  final Value<int?> imageId;
  final Value<String> terrain;
  const StoryMapsCompanion({
    this.id = const Value.absent(),
    this.storyId = const Value.absent(),
    this.name = const Value.absent(),
    this.imageId = const Value.absent(),
    this.terrain = const Value.absent(),
  });
  StoryMapsCompanion.insert({
    this.id = const Value.absent(),
    required int storyId,
    required String name,
    this.imageId = const Value.absent(),
    this.terrain = const Value.absent(),
  }) : storyId = Value(storyId),
       name = Value(name);
  static Insertable<StoryMap> custom({
    Expression<int>? id,
    Expression<int>? storyId,
    Expression<String>? name,
    Expression<int>? imageId,
    Expression<String>? terrain,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (storyId != null) 'story_id': storyId,
      if (name != null) 'name': name,
      if (imageId != null) 'image_id': imageId,
      if (terrain != null) 'terrain': terrain,
    });
  }

  StoryMapsCompanion copyWith({
    Value<int>? id,
    Value<int>? storyId,
    Value<String>? name,
    Value<int?>? imageId,
    Value<String>? terrain,
  }) {
    return StoryMapsCompanion(
      id: id ?? this.id,
      storyId: storyId ?? this.storyId,
      name: name ?? this.name,
      imageId: imageId ?? this.imageId,
      terrain: terrain ?? this.terrain,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (storyId.present) {
      map['story_id'] = Variable<int>(storyId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (imageId.present) {
      map['image_id'] = Variable<int>(imageId.value);
    }
    if (terrain.present) {
      map['terrain'] = Variable<String>(terrain.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('StoryMapsCompanion(')
          ..write('id: $id, ')
          ..write('storyId: $storyId, ')
          ..write('name: $name, ')
          ..write('imageId: $imageId, ')
          ..write('terrain: $terrain')
          ..write(')'))
        .toString();
  }
}

class $StoryPinsTable extends StoryPins
    with TableInfo<$StoryPinsTable, StoryPin> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $StoryPinsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _mapIdMeta = const VerificationMeta('mapId');
  @override
  late final GeneratedColumn<int> mapId = GeneratedColumn<int>(
    'map_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES story_maps (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _entryIdMeta = const VerificationMeta(
    'entryId',
  );
  @override
  late final GeneratedColumn<int> entryId = GeneratedColumn<int>(
    'entry_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES story_entries (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _xMeta = const VerificationMeta('x');
  @override
  late final GeneratedColumn<double> x = GeneratedColumn<double>(
    'x',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _yMeta = const VerificationMeta('y');
  @override
  late final GeneratedColumn<double> y = GeneratedColumn<double>(
    'y',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _outlineMeta = const VerificationMeta(
    'outline',
  );
  @override
  late final GeneratedColumn<String> outline = GeneratedColumn<String>(
    'outline',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  @override
  List<GeneratedColumn> get $columns => [id, mapId, entryId, x, y, outline];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'story_pins';
  @override
  VerificationContext validateIntegrity(
    Insertable<StoryPin> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('map_id')) {
      context.handle(
        _mapIdMeta,
        mapId.isAcceptableOrUnknown(data['map_id']!, _mapIdMeta),
      );
    } else if (isInserting) {
      context.missing(_mapIdMeta);
    }
    if (data.containsKey('entry_id')) {
      context.handle(
        _entryIdMeta,
        entryId.isAcceptableOrUnknown(data['entry_id']!, _entryIdMeta),
      );
    } else if (isInserting) {
      context.missing(_entryIdMeta);
    }
    if (data.containsKey('x')) {
      context.handle(_xMeta, x.isAcceptableOrUnknown(data['x']!, _xMeta));
    } else if (isInserting) {
      context.missing(_xMeta);
    }
    if (data.containsKey('y')) {
      context.handle(_yMeta, y.isAcceptableOrUnknown(data['y']!, _yMeta));
    } else if (isInserting) {
      context.missing(_yMeta);
    }
    if (data.containsKey('outline')) {
      context.handle(
        _outlineMeta,
        outline.isAcceptableOrUnknown(data['outline']!, _outlineMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  StoryPin map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return StoryPin(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      mapId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}map_id'],
      )!,
      entryId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}entry_id'],
      )!,
      x: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}x'],
      )!,
      y: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}y'],
      )!,
      outline: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}outline'],
      )!,
    );
  }

  @override
  $StoryPinsTable createAlias(String alias) {
    return $StoryPinsTable(attachedDatabase, alias);
  }
}

class StoryPin extends DataClass implements Insertable<StoryPin> {
  final int id;
  final int mapId;
  final int entryId;
  final double x;
  final double y;
  final String outline;
  const StoryPin({
    required this.id,
    required this.mapId,
    required this.entryId,
    required this.x,
    required this.y,
    required this.outline,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['map_id'] = Variable<int>(mapId);
    map['entry_id'] = Variable<int>(entryId);
    map['x'] = Variable<double>(x);
    map['y'] = Variable<double>(y);
    map['outline'] = Variable<String>(outline);
    return map;
  }

  StoryPinsCompanion toCompanion(bool nullToAbsent) {
    return StoryPinsCompanion(
      id: Value(id),
      mapId: Value(mapId),
      entryId: Value(entryId),
      x: Value(x),
      y: Value(y),
      outline: Value(outline),
    );
  }

  factory StoryPin.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return StoryPin(
      id: serializer.fromJson<int>(json['id']),
      mapId: serializer.fromJson<int>(json['mapId']),
      entryId: serializer.fromJson<int>(json['entryId']),
      x: serializer.fromJson<double>(json['x']),
      y: serializer.fromJson<double>(json['y']),
      outline: serializer.fromJson<String>(json['outline']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'mapId': serializer.toJson<int>(mapId),
      'entryId': serializer.toJson<int>(entryId),
      'x': serializer.toJson<double>(x),
      'y': serializer.toJson<double>(y),
      'outline': serializer.toJson<String>(outline),
    };
  }

  StoryPin copyWith({
    int? id,
    int? mapId,
    int? entryId,
    double? x,
    double? y,
    String? outline,
  }) => StoryPin(
    id: id ?? this.id,
    mapId: mapId ?? this.mapId,
    entryId: entryId ?? this.entryId,
    x: x ?? this.x,
    y: y ?? this.y,
    outline: outline ?? this.outline,
  );
  StoryPin copyWithCompanion(StoryPinsCompanion data) {
    return StoryPin(
      id: data.id.present ? data.id.value : this.id,
      mapId: data.mapId.present ? data.mapId.value : this.mapId,
      entryId: data.entryId.present ? data.entryId.value : this.entryId,
      x: data.x.present ? data.x.value : this.x,
      y: data.y.present ? data.y.value : this.y,
      outline: data.outline.present ? data.outline.value : this.outline,
    );
  }

  @override
  String toString() {
    return (StringBuffer('StoryPin(')
          ..write('id: $id, ')
          ..write('mapId: $mapId, ')
          ..write('entryId: $entryId, ')
          ..write('x: $x, ')
          ..write('y: $y, ')
          ..write('outline: $outline')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, mapId, entryId, x, y, outline);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is StoryPin &&
          other.id == this.id &&
          other.mapId == this.mapId &&
          other.entryId == this.entryId &&
          other.x == this.x &&
          other.y == this.y &&
          other.outline == this.outline);
}

class StoryPinsCompanion extends UpdateCompanion<StoryPin> {
  final Value<int> id;
  final Value<int> mapId;
  final Value<int> entryId;
  final Value<double> x;
  final Value<double> y;
  final Value<String> outline;
  const StoryPinsCompanion({
    this.id = const Value.absent(),
    this.mapId = const Value.absent(),
    this.entryId = const Value.absent(),
    this.x = const Value.absent(),
    this.y = const Value.absent(),
    this.outline = const Value.absent(),
  });
  StoryPinsCompanion.insert({
    this.id = const Value.absent(),
    required int mapId,
    required int entryId,
    required double x,
    required double y,
    this.outline = const Value.absent(),
  }) : mapId = Value(mapId),
       entryId = Value(entryId),
       x = Value(x),
       y = Value(y);
  static Insertable<StoryPin> custom({
    Expression<int>? id,
    Expression<int>? mapId,
    Expression<int>? entryId,
    Expression<double>? x,
    Expression<double>? y,
    Expression<String>? outline,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (mapId != null) 'map_id': mapId,
      if (entryId != null) 'entry_id': entryId,
      if (x != null) 'x': x,
      if (y != null) 'y': y,
      if (outline != null) 'outline': outline,
    });
  }

  StoryPinsCompanion copyWith({
    Value<int>? id,
    Value<int>? mapId,
    Value<int>? entryId,
    Value<double>? x,
    Value<double>? y,
    Value<String>? outline,
  }) {
    return StoryPinsCompanion(
      id: id ?? this.id,
      mapId: mapId ?? this.mapId,
      entryId: entryId ?? this.entryId,
      x: x ?? this.x,
      y: y ?? this.y,
      outline: outline ?? this.outline,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (mapId.present) {
      map['map_id'] = Variable<int>(mapId.value);
    }
    if (entryId.present) {
      map['entry_id'] = Variable<int>(entryId.value);
    }
    if (x.present) {
      map['x'] = Variable<double>(x.value);
    }
    if (y.present) {
      map['y'] = Variable<double>(y.value);
    }
    if (outline.present) {
      map['outline'] = Variable<String>(outline.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('StoryPinsCompanion(')
          ..write('id: $id, ')
          ..write('mapId: $mapId, ')
          ..write('entryId: $entryId, ')
          ..write('x: $x, ')
          ..write('y: $y, ')
          ..write('outline: $outline')
          ..write(')'))
        .toString();
  }
}

class $StoryBooksTable extends StoryBooks
    with TableInfo<$StoryBooksTable, StoryBook> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $StoryBooksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _storyIdMeta = const VerificationMeta(
    'storyId',
  );
  @override
  late final GeneratedColumn<int> storyId = GeneratedColumn<int>(
    'story_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES stories (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _subtitleMeta = const VerificationMeta(
    'subtitle',
  );
  @override
  late final GeneratedColumn<String> subtitle = GeneratedColumn<String>(
    'subtitle',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _wordGoalMeta = const VerificationMeta(
    'wordGoal',
  );
  @override
  late final GeneratedColumn<int> wordGoal = GeneratedColumn<int>(
    'word_goal',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _fontMeta = const VerificationMeta('font');
  @override
  late final GeneratedColumn<String> font = GeneratedColumn<String>(
    'font',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('serif'),
  );
  static const VerificationMeta _dailyWordsMeta = const VerificationMeta(
    'dailyWords',
  );
  @override
  late final GeneratedColumn<String> dailyWords = GeneratedColumn<String>(
    'daily_words',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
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
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    storyId,
    title,
    subtitle,
    wordGoal,
    font,
    dailyWords,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'story_books';
  @override
  VerificationContext validateIntegrity(
    Insertable<StoryBook> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('story_id')) {
      context.handle(
        _storyIdMeta,
        storyId.isAcceptableOrUnknown(data['story_id']!, _storyIdMeta),
      );
    } else if (isInserting) {
      context.missing(_storyIdMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('subtitle')) {
      context.handle(
        _subtitleMeta,
        subtitle.isAcceptableOrUnknown(data['subtitle']!, _subtitleMeta),
      );
    }
    if (data.containsKey('word_goal')) {
      context.handle(
        _wordGoalMeta,
        wordGoal.isAcceptableOrUnknown(data['word_goal']!, _wordGoalMeta),
      );
    }
    if (data.containsKey('font')) {
      context.handle(
        _fontMeta,
        font.isAcceptableOrUnknown(data['font']!, _fontMeta),
      );
    }
    if (data.containsKey('daily_words')) {
      context.handle(
        _dailyWordsMeta,
        dailyWords.isAcceptableOrUnknown(data['daily_words']!, _dailyWordsMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  StoryBook map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return StoryBook(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      storyId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}story_id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      subtitle: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}subtitle'],
      )!,
      wordGoal: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}word_goal'],
      ),
      font: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}font'],
      )!,
      dailyWords: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}daily_words'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $StoryBooksTable createAlias(String alias) {
    return $StoryBooksTable(attachedDatabase, alias);
  }
}

class StoryBook extends DataClass implements Insertable<StoryBook> {
  final int id;
  final int storyId;
  final String title;
  final String subtitle;
  final int? wordGoal;

  /// Font preset: serif, sans, or mono.
  final String font;

  /// JSON map of `YYYY-MM-DD` to words added that day.
  final String dailyWords;
  final DateTime createdAt;
  final DateTime updatedAt;
  const StoryBook({
    required this.id,
    required this.storyId,
    required this.title,
    required this.subtitle,
    this.wordGoal,
    required this.font,
    required this.dailyWords,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['story_id'] = Variable<int>(storyId);
    map['title'] = Variable<String>(title);
    map['subtitle'] = Variable<String>(subtitle);
    if (!nullToAbsent || wordGoal != null) {
      map['word_goal'] = Variable<int>(wordGoal);
    }
    map['font'] = Variable<String>(font);
    map['daily_words'] = Variable<String>(dailyWords);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  StoryBooksCompanion toCompanion(bool nullToAbsent) {
    return StoryBooksCompanion(
      id: Value(id),
      storyId: Value(storyId),
      title: Value(title),
      subtitle: Value(subtitle),
      wordGoal: wordGoal == null && nullToAbsent
          ? const Value.absent()
          : Value(wordGoal),
      font: Value(font),
      dailyWords: Value(dailyWords),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory StoryBook.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return StoryBook(
      id: serializer.fromJson<int>(json['id']),
      storyId: serializer.fromJson<int>(json['storyId']),
      title: serializer.fromJson<String>(json['title']),
      subtitle: serializer.fromJson<String>(json['subtitle']),
      wordGoal: serializer.fromJson<int?>(json['wordGoal']),
      font: serializer.fromJson<String>(json['font']),
      dailyWords: serializer.fromJson<String>(json['dailyWords']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'storyId': serializer.toJson<int>(storyId),
      'title': serializer.toJson<String>(title),
      'subtitle': serializer.toJson<String>(subtitle),
      'wordGoal': serializer.toJson<int?>(wordGoal),
      'font': serializer.toJson<String>(font),
      'dailyWords': serializer.toJson<String>(dailyWords),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  StoryBook copyWith({
    int? id,
    int? storyId,
    String? title,
    String? subtitle,
    Value<int?> wordGoal = const Value.absent(),
    String? font,
    String? dailyWords,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => StoryBook(
    id: id ?? this.id,
    storyId: storyId ?? this.storyId,
    title: title ?? this.title,
    subtitle: subtitle ?? this.subtitle,
    wordGoal: wordGoal.present ? wordGoal.value : this.wordGoal,
    font: font ?? this.font,
    dailyWords: dailyWords ?? this.dailyWords,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  StoryBook copyWithCompanion(StoryBooksCompanion data) {
    return StoryBook(
      id: data.id.present ? data.id.value : this.id,
      storyId: data.storyId.present ? data.storyId.value : this.storyId,
      title: data.title.present ? data.title.value : this.title,
      subtitle: data.subtitle.present ? data.subtitle.value : this.subtitle,
      wordGoal: data.wordGoal.present ? data.wordGoal.value : this.wordGoal,
      font: data.font.present ? data.font.value : this.font,
      dailyWords: data.dailyWords.present
          ? data.dailyWords.value
          : this.dailyWords,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('StoryBook(')
          ..write('id: $id, ')
          ..write('storyId: $storyId, ')
          ..write('title: $title, ')
          ..write('subtitle: $subtitle, ')
          ..write('wordGoal: $wordGoal, ')
          ..write('font: $font, ')
          ..write('dailyWords: $dailyWords, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    storyId,
    title,
    subtitle,
    wordGoal,
    font,
    dailyWords,
    createdAt,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is StoryBook &&
          other.id == this.id &&
          other.storyId == this.storyId &&
          other.title == this.title &&
          other.subtitle == this.subtitle &&
          other.wordGoal == this.wordGoal &&
          other.font == this.font &&
          other.dailyWords == this.dailyWords &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class StoryBooksCompanion extends UpdateCompanion<StoryBook> {
  final Value<int> id;
  final Value<int> storyId;
  final Value<String> title;
  final Value<String> subtitle;
  final Value<int?> wordGoal;
  final Value<String> font;
  final Value<String> dailyWords;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  const StoryBooksCompanion({
    this.id = const Value.absent(),
    this.storyId = const Value.absent(),
    this.title = const Value.absent(),
    this.subtitle = const Value.absent(),
    this.wordGoal = const Value.absent(),
    this.font = const Value.absent(),
    this.dailyWords = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  });
  StoryBooksCompanion.insert({
    this.id = const Value.absent(),
    required int storyId,
    required String title,
    this.subtitle = const Value.absent(),
    this.wordGoal = const Value.absent(),
    this.font = const Value.absent(),
    this.dailyWords = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  }) : storyId = Value(storyId),
       title = Value(title);
  static Insertable<StoryBook> custom({
    Expression<int>? id,
    Expression<int>? storyId,
    Expression<String>? title,
    Expression<String>? subtitle,
    Expression<int>? wordGoal,
    Expression<String>? font,
    Expression<String>? dailyWords,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (storyId != null) 'story_id': storyId,
      if (title != null) 'title': title,
      if (subtitle != null) 'subtitle': subtitle,
      if (wordGoal != null) 'word_goal': wordGoal,
      if (font != null) 'font': font,
      if (dailyWords != null) 'daily_words': dailyWords,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
    });
  }

  StoryBooksCompanion copyWith({
    Value<int>? id,
    Value<int>? storyId,
    Value<String>? title,
    Value<String>? subtitle,
    Value<int?>? wordGoal,
    Value<String>? font,
    Value<String>? dailyWords,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
  }) {
    return StoryBooksCompanion(
      id: id ?? this.id,
      storyId: storyId ?? this.storyId,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      wordGoal: wordGoal ?? this.wordGoal,
      font: font ?? this.font,
      dailyWords: dailyWords ?? this.dailyWords,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (storyId.present) {
      map['story_id'] = Variable<int>(storyId.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (subtitle.present) {
      map['subtitle'] = Variable<String>(subtitle.value);
    }
    if (wordGoal.present) {
      map['word_goal'] = Variable<int>(wordGoal.value);
    }
    if (font.present) {
      map['font'] = Variable<String>(font.value);
    }
    if (dailyWords.present) {
      map['daily_words'] = Variable<String>(dailyWords.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('StoryBooksCompanion(')
          ..write('id: $id, ')
          ..write('storyId: $storyId, ')
          ..write('title: $title, ')
          ..write('subtitle: $subtitle, ')
          ..write('wordGoal: $wordGoal, ')
          ..write('font: $font, ')
          ..write('dailyWords: $dailyWords, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }
}

class $StoryChaptersTable extends StoryChapters
    with TableInfo<$StoryChaptersTable, StoryChapter> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $StoryChaptersTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _bookIdMeta = const VerificationMeta('bookId');
  @override
  late final GeneratedColumn<int> bookId = GeneratedColumn<int>(
    'book_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES story_books (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _isPartMeta = const VerificationMeta('isPart');
  @override
  late final GeneratedColumn<bool> isPart = GeneratedColumn<bool>(
    'is_part',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_part" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bodyMeta = const VerificationMeta('body');
  @override
  late final GeneratedColumn<String> body = GeneratedColumn<String>(
    'body',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _notesMeta = const VerificationMeta('notes');
  @override
  late final GeneratedColumn<String> notes = GeneratedColumn<String>(
    'notes',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('draft'),
  );
  static const VerificationMeta _povEntryIdMeta = const VerificationMeta(
    'povEntryId',
  );
  @override
  late final GeneratedColumn<int> povEntryId = GeneratedColumn<int>(
    'pov_entry_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES story_entries (id) ON DELETE SET NULL',
    ),
  );
  static const VerificationMeta _wordGoalMeta = const VerificationMeta(
    'wordGoal',
  );
  @override
  late final GeneratedColumn<int> wordGoal = GeneratedColumn<int>(
    'word_goal',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _positionMeta = const VerificationMeta(
    'position',
  );
  @override
  late final GeneratedColumn<int> position = GeneratedColumn<int>(
    'position',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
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
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    bookId,
    isPart,
    title,
    body,
    notes,
    status,
    povEntryId,
    wordGoal,
    position,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'story_chapters';
  @override
  VerificationContext validateIntegrity(
    Insertable<StoryChapter> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('book_id')) {
      context.handle(
        _bookIdMeta,
        bookId.isAcceptableOrUnknown(data['book_id']!, _bookIdMeta),
      );
    } else if (isInserting) {
      context.missing(_bookIdMeta);
    }
    if (data.containsKey('is_part')) {
      context.handle(
        _isPartMeta,
        isPart.isAcceptableOrUnknown(data['is_part']!, _isPartMeta),
      );
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('body')) {
      context.handle(
        _bodyMeta,
        body.isAcceptableOrUnknown(data['body']!, _bodyMeta),
      );
    }
    if (data.containsKey('notes')) {
      context.handle(
        _notesMeta,
        notes.isAcceptableOrUnknown(data['notes']!, _notesMeta),
      );
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    }
    if (data.containsKey('pov_entry_id')) {
      context.handle(
        _povEntryIdMeta,
        povEntryId.isAcceptableOrUnknown(
          data['pov_entry_id']!,
          _povEntryIdMeta,
        ),
      );
    }
    if (data.containsKey('word_goal')) {
      context.handle(
        _wordGoalMeta,
        wordGoal.isAcceptableOrUnknown(data['word_goal']!, _wordGoalMeta),
      );
    }
    if (data.containsKey('position')) {
      context.handle(
        _positionMeta,
        position.isAcceptableOrUnknown(data['position']!, _positionMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  StoryChapter map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return StoryChapter(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      bookId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}book_id'],
      )!,
      isPart: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_part'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      body: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}body'],
      )!,
      notes: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}notes'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      povEntryId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}pov_entry_id'],
      ),
      wordGoal: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}word_goal'],
      ),
      position: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}position'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $StoryChaptersTable createAlias(String alias) {
    return $StoryChaptersTable(attachedDatabase, alias);
  }
}

class StoryChapter extends DataClass implements Insertable<StoryChapter> {
  final int id;
  final int bookId;
  final bool isPart;
  final String title;
  final String body;
  final String notes;

  /// Chapter status: outline, draft, revised, done.
  final String status;
  final int? povEntryId;
  final int? wordGoal;
  final int position;
  final DateTime createdAt;
  final DateTime updatedAt;
  const StoryChapter({
    required this.id,
    required this.bookId,
    required this.isPart,
    required this.title,
    required this.body,
    required this.notes,
    required this.status,
    this.povEntryId,
    this.wordGoal,
    required this.position,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['book_id'] = Variable<int>(bookId);
    map['is_part'] = Variable<bool>(isPart);
    map['title'] = Variable<String>(title);
    map['body'] = Variable<String>(body);
    map['notes'] = Variable<String>(notes);
    map['status'] = Variable<String>(status);
    if (!nullToAbsent || povEntryId != null) {
      map['pov_entry_id'] = Variable<int>(povEntryId);
    }
    if (!nullToAbsent || wordGoal != null) {
      map['word_goal'] = Variable<int>(wordGoal);
    }
    map['position'] = Variable<int>(position);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  StoryChaptersCompanion toCompanion(bool nullToAbsent) {
    return StoryChaptersCompanion(
      id: Value(id),
      bookId: Value(bookId),
      isPart: Value(isPart),
      title: Value(title),
      body: Value(body),
      notes: Value(notes),
      status: Value(status),
      povEntryId: povEntryId == null && nullToAbsent
          ? const Value.absent()
          : Value(povEntryId),
      wordGoal: wordGoal == null && nullToAbsent
          ? const Value.absent()
          : Value(wordGoal),
      position: Value(position),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory StoryChapter.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return StoryChapter(
      id: serializer.fromJson<int>(json['id']),
      bookId: serializer.fromJson<int>(json['bookId']),
      isPart: serializer.fromJson<bool>(json['isPart']),
      title: serializer.fromJson<String>(json['title']),
      body: serializer.fromJson<String>(json['body']),
      notes: serializer.fromJson<String>(json['notes']),
      status: serializer.fromJson<String>(json['status']),
      povEntryId: serializer.fromJson<int?>(json['povEntryId']),
      wordGoal: serializer.fromJson<int?>(json['wordGoal']),
      position: serializer.fromJson<int>(json['position']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'bookId': serializer.toJson<int>(bookId),
      'isPart': serializer.toJson<bool>(isPart),
      'title': serializer.toJson<String>(title),
      'body': serializer.toJson<String>(body),
      'notes': serializer.toJson<String>(notes),
      'status': serializer.toJson<String>(status),
      'povEntryId': serializer.toJson<int?>(povEntryId),
      'wordGoal': serializer.toJson<int?>(wordGoal),
      'position': serializer.toJson<int>(position),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  StoryChapter copyWith({
    int? id,
    int? bookId,
    bool? isPart,
    String? title,
    String? body,
    String? notes,
    String? status,
    Value<int?> povEntryId = const Value.absent(),
    Value<int?> wordGoal = const Value.absent(),
    int? position,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => StoryChapter(
    id: id ?? this.id,
    bookId: bookId ?? this.bookId,
    isPart: isPart ?? this.isPart,
    title: title ?? this.title,
    body: body ?? this.body,
    notes: notes ?? this.notes,
    status: status ?? this.status,
    povEntryId: povEntryId.present ? povEntryId.value : this.povEntryId,
    wordGoal: wordGoal.present ? wordGoal.value : this.wordGoal,
    position: position ?? this.position,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  StoryChapter copyWithCompanion(StoryChaptersCompanion data) {
    return StoryChapter(
      id: data.id.present ? data.id.value : this.id,
      bookId: data.bookId.present ? data.bookId.value : this.bookId,
      isPart: data.isPart.present ? data.isPart.value : this.isPart,
      title: data.title.present ? data.title.value : this.title,
      body: data.body.present ? data.body.value : this.body,
      notes: data.notes.present ? data.notes.value : this.notes,
      status: data.status.present ? data.status.value : this.status,
      povEntryId: data.povEntryId.present
          ? data.povEntryId.value
          : this.povEntryId,
      wordGoal: data.wordGoal.present ? data.wordGoal.value : this.wordGoal,
      position: data.position.present ? data.position.value : this.position,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('StoryChapter(')
          ..write('id: $id, ')
          ..write('bookId: $bookId, ')
          ..write('isPart: $isPart, ')
          ..write('title: $title, ')
          ..write('body: $body, ')
          ..write('notes: $notes, ')
          ..write('status: $status, ')
          ..write('povEntryId: $povEntryId, ')
          ..write('wordGoal: $wordGoal, ')
          ..write('position: $position, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    bookId,
    isPart,
    title,
    body,
    notes,
    status,
    povEntryId,
    wordGoal,
    position,
    createdAt,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is StoryChapter &&
          other.id == this.id &&
          other.bookId == this.bookId &&
          other.isPart == this.isPart &&
          other.title == this.title &&
          other.body == this.body &&
          other.notes == this.notes &&
          other.status == this.status &&
          other.povEntryId == this.povEntryId &&
          other.wordGoal == this.wordGoal &&
          other.position == this.position &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class StoryChaptersCompanion extends UpdateCompanion<StoryChapter> {
  final Value<int> id;
  final Value<int> bookId;
  final Value<bool> isPart;
  final Value<String> title;
  final Value<String> body;
  final Value<String> notes;
  final Value<String> status;
  final Value<int?> povEntryId;
  final Value<int?> wordGoal;
  final Value<int> position;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  const StoryChaptersCompanion({
    this.id = const Value.absent(),
    this.bookId = const Value.absent(),
    this.isPart = const Value.absent(),
    this.title = const Value.absent(),
    this.body = const Value.absent(),
    this.notes = const Value.absent(),
    this.status = const Value.absent(),
    this.povEntryId = const Value.absent(),
    this.wordGoal = const Value.absent(),
    this.position = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  });
  StoryChaptersCompanion.insert({
    this.id = const Value.absent(),
    required int bookId,
    this.isPart = const Value.absent(),
    required String title,
    this.body = const Value.absent(),
    this.notes = const Value.absent(),
    this.status = const Value.absent(),
    this.povEntryId = const Value.absent(),
    this.wordGoal = const Value.absent(),
    this.position = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  }) : bookId = Value(bookId),
       title = Value(title);
  static Insertable<StoryChapter> custom({
    Expression<int>? id,
    Expression<int>? bookId,
    Expression<bool>? isPart,
    Expression<String>? title,
    Expression<String>? body,
    Expression<String>? notes,
    Expression<String>? status,
    Expression<int>? povEntryId,
    Expression<int>? wordGoal,
    Expression<int>? position,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (bookId != null) 'book_id': bookId,
      if (isPart != null) 'is_part': isPart,
      if (title != null) 'title': title,
      if (body != null) 'body': body,
      if (notes != null) 'notes': notes,
      if (status != null) 'status': status,
      if (povEntryId != null) 'pov_entry_id': povEntryId,
      if (wordGoal != null) 'word_goal': wordGoal,
      if (position != null) 'position': position,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
    });
  }

  StoryChaptersCompanion copyWith({
    Value<int>? id,
    Value<int>? bookId,
    Value<bool>? isPart,
    Value<String>? title,
    Value<String>? body,
    Value<String>? notes,
    Value<String>? status,
    Value<int?>? povEntryId,
    Value<int?>? wordGoal,
    Value<int>? position,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
  }) {
    return StoryChaptersCompanion(
      id: id ?? this.id,
      bookId: bookId ?? this.bookId,
      isPart: isPart ?? this.isPart,
      title: title ?? this.title,
      body: body ?? this.body,
      notes: notes ?? this.notes,
      status: status ?? this.status,
      povEntryId: povEntryId ?? this.povEntryId,
      wordGoal: wordGoal ?? this.wordGoal,
      position: position ?? this.position,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (bookId.present) {
      map['book_id'] = Variable<int>(bookId.value);
    }
    if (isPart.present) {
      map['is_part'] = Variable<bool>(isPart.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (body.present) {
      map['body'] = Variable<String>(body.value);
    }
    if (notes.present) {
      map['notes'] = Variable<String>(notes.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (povEntryId.present) {
      map['pov_entry_id'] = Variable<int>(povEntryId.value);
    }
    if (wordGoal.present) {
      map['word_goal'] = Variable<int>(wordGoal.value);
    }
    if (position.present) {
      map['position'] = Variable<int>(position.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('StoryChaptersCompanion(')
          ..write('id: $id, ')
          ..write('bookId: $bookId, ')
          ..write('isPart: $isPart, ')
          ..write('title: $title, ')
          ..write('body: $body, ')
          ..write('notes: $notes, ')
          ..write('status: $status, ')
          ..write('povEntryId: $povEntryId, ')
          ..write('wordGoal: $wordGoal, ')
          ..write('position: $position, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }
}

abstract class _$StorymakerDatabase extends GeneratedDatabase {
  _$StorymakerDatabase(QueryExecutor e) : super(e);
  $StorymakerDatabaseManager get managers => $StorymakerDatabaseManager(this);
  late final $StoriesTable stories = $StoriesTable(this);
  late final $StoryImagesTable storyImages = $StoryImagesTable(this);
  late final $StoryGroupsTable storyGroups = $StoryGroupsTable(this);
  late final $StoryEntriesTable storyEntries = $StoryEntriesTable(this);
  late final $StoryLinksTable storyLinks = $StoryLinksTable(this);
  late final $StoryMapsTable storyMaps = $StoryMapsTable(this);
  late final $StoryPinsTable storyPins = $StoryPinsTable(this);
  late final $StoryBooksTable storyBooks = $StoryBooksTable(this);
  late final $StoryChaptersTable storyChapters = $StoryChaptersTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    stories,
    storyImages,
    storyGroups,
    storyEntries,
    storyLinks,
    storyMaps,
    storyPins,
    storyBooks,
    storyChapters,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'stories',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('story_images', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'stories',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('story_groups', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'stories',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('story_entries', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'story_images',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('story_entries', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'story_entries',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('story_entries', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'story_groups',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('story_entries', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'stories',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('story_links', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'story_entries',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('story_links', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'story_entries',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('story_links', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'stories',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('story_maps', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'story_images',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('story_maps', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'story_maps',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('story_pins', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'story_entries',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('story_pins', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'stories',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('story_books', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'story_books',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('story_chapters', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'story_entries',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('story_chapters', kind: UpdateKind.update)],
    ),
  ]);
}

typedef $$StoriesTableCreateCompanionBuilder =
    StoriesCompanion Function({
      Value<int> id,
      required String title,
      Value<String> summary,
      Value<DateTime> createdAt,
      Value<DateTime> updatedAt,
    });
typedef $$StoriesTableUpdateCompanionBuilder =
    StoriesCompanion Function({
      Value<int> id,
      Value<String> title,
      Value<String> summary,
      Value<DateTime> createdAt,
      Value<DateTime> updatedAt,
    });

final class $$StoriesTableReferences
    extends BaseReferences<_$StorymakerDatabase, $StoriesTable, Story> {
  $$StoriesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$StoryImagesTable, List<StoryImage>>
  _storyImagesRefsTable(_$StorymakerDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.storyImages,
        aliasName: 'stories__id__story_images__story_id',
      );

  $$StoryImagesTableProcessedTableManager get storyImagesRefs {
    final manager = $$StoryImagesTableTableManager(
      $_db,
      $_db.storyImages,
    ).filter((f) => f.storyId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_storyImagesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$StoryGroupsTable, List<StoryGroup>>
  _storyGroupsRefsTable(_$StorymakerDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.storyGroups,
        aliasName: 'stories__id__story_groups__story_id',
      );

  $$StoryGroupsTableProcessedTableManager get storyGroupsRefs {
    final manager = $$StoryGroupsTableTableManager(
      $_db,
      $_db.storyGroups,
    ).filter((f) => f.storyId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_storyGroupsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$StoryEntriesTable, List<StoryEntry>>
  _storyEntriesRefsTable(_$StorymakerDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.storyEntries,
        aliasName: 'stories__id__story_entries__story_id',
      );

  $$StoryEntriesTableProcessedTableManager get storyEntriesRefs {
    final manager = $$StoryEntriesTableTableManager(
      $_db,
      $_db.storyEntries,
    ).filter((f) => f.storyId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_storyEntriesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$StoryLinksTable, List<StoryLink>>
  _storyLinksRefsTable(_$StorymakerDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.storyLinks,
        aliasName: 'stories__id__story_links__story_id',
      );

  $$StoryLinksTableProcessedTableManager get storyLinksRefs {
    final manager = $$StoryLinksTableTableManager(
      $_db,
      $_db.storyLinks,
    ).filter((f) => f.storyId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_storyLinksRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$StoryMapsTable, List<StoryMap>>
  _storyMapsRefsTable(_$StorymakerDatabase db) => MultiTypedResultKey.fromTable(
    db.storyMaps,
    aliasName: 'stories__id__story_maps__story_id',
  );

  $$StoryMapsTableProcessedTableManager get storyMapsRefs {
    final manager = $$StoryMapsTableTableManager(
      $_db,
      $_db.storyMaps,
    ).filter((f) => f.storyId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_storyMapsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$StoryBooksTable, List<StoryBook>>
  _storyBooksRefsTable(_$StorymakerDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.storyBooks,
        aliasName: 'stories__id__story_books__story_id',
      );

  $$StoryBooksTableProcessedTableManager get storyBooksRefs {
    final manager = $$StoryBooksTableTableManager(
      $_db,
      $_db.storyBooks,
    ).filter((f) => f.storyId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_storyBooksRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$StoriesTableFilterComposer
    extends Composer<_$StorymakerDatabase, $StoriesTable> {
  $$StoriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get summary => $composableBuilder(
    column: $table.summary,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> storyImagesRefs(
    Expression<bool> Function($$StoryImagesTableFilterComposer f) f,
  ) {
    final $$StoryImagesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.storyImages,
      getReferencedColumn: (t) => t.storyId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryImagesTableFilterComposer(
            $db: $db,
            $table: $db.storyImages,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> storyGroupsRefs(
    Expression<bool> Function($$StoryGroupsTableFilterComposer f) f,
  ) {
    final $$StoryGroupsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.storyGroups,
      getReferencedColumn: (t) => t.storyId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryGroupsTableFilterComposer(
            $db: $db,
            $table: $db.storyGroups,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> storyEntriesRefs(
    Expression<bool> Function($$StoryEntriesTableFilterComposer f) f,
  ) {
    final $$StoryEntriesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.storyEntries,
      getReferencedColumn: (t) => t.storyId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryEntriesTableFilterComposer(
            $db: $db,
            $table: $db.storyEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> storyLinksRefs(
    Expression<bool> Function($$StoryLinksTableFilterComposer f) f,
  ) {
    final $$StoryLinksTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.storyLinks,
      getReferencedColumn: (t) => t.storyId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryLinksTableFilterComposer(
            $db: $db,
            $table: $db.storyLinks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> storyMapsRefs(
    Expression<bool> Function($$StoryMapsTableFilterComposer f) f,
  ) {
    final $$StoryMapsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.storyMaps,
      getReferencedColumn: (t) => t.storyId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryMapsTableFilterComposer(
            $db: $db,
            $table: $db.storyMaps,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> storyBooksRefs(
    Expression<bool> Function($$StoryBooksTableFilterComposer f) f,
  ) {
    final $$StoryBooksTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.storyBooks,
      getReferencedColumn: (t) => t.storyId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryBooksTableFilterComposer(
            $db: $db,
            $table: $db.storyBooks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$StoriesTableOrderingComposer
    extends Composer<_$StorymakerDatabase, $StoriesTable> {
  $$StoriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get summary => $composableBuilder(
    column: $table.summary,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$StoriesTableAnnotationComposer
    extends Composer<_$StorymakerDatabase, $StoriesTable> {
  $$StoriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get summary =>
      $composableBuilder(column: $table.summary, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  Expression<T> storyImagesRefs<T extends Object>(
    Expression<T> Function($$StoryImagesTableAnnotationComposer a) f,
  ) {
    final $$StoryImagesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.storyImages,
      getReferencedColumn: (t) => t.storyId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryImagesTableAnnotationComposer(
            $db: $db,
            $table: $db.storyImages,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> storyGroupsRefs<T extends Object>(
    Expression<T> Function($$StoryGroupsTableAnnotationComposer a) f,
  ) {
    final $$StoryGroupsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.storyGroups,
      getReferencedColumn: (t) => t.storyId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryGroupsTableAnnotationComposer(
            $db: $db,
            $table: $db.storyGroups,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> storyEntriesRefs<T extends Object>(
    Expression<T> Function($$StoryEntriesTableAnnotationComposer a) f,
  ) {
    final $$StoryEntriesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.storyEntries,
      getReferencedColumn: (t) => t.storyId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryEntriesTableAnnotationComposer(
            $db: $db,
            $table: $db.storyEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> storyLinksRefs<T extends Object>(
    Expression<T> Function($$StoryLinksTableAnnotationComposer a) f,
  ) {
    final $$StoryLinksTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.storyLinks,
      getReferencedColumn: (t) => t.storyId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryLinksTableAnnotationComposer(
            $db: $db,
            $table: $db.storyLinks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> storyMapsRefs<T extends Object>(
    Expression<T> Function($$StoryMapsTableAnnotationComposer a) f,
  ) {
    final $$StoryMapsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.storyMaps,
      getReferencedColumn: (t) => t.storyId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryMapsTableAnnotationComposer(
            $db: $db,
            $table: $db.storyMaps,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> storyBooksRefs<T extends Object>(
    Expression<T> Function($$StoryBooksTableAnnotationComposer a) f,
  ) {
    final $$StoryBooksTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.storyBooks,
      getReferencedColumn: (t) => t.storyId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryBooksTableAnnotationComposer(
            $db: $db,
            $table: $db.storyBooks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$StoriesTableTableManager
    extends
        RootTableManager<
          _$StorymakerDatabase,
          $StoriesTable,
          Story,
          $$StoriesTableFilterComposer,
          $$StoriesTableOrderingComposer,
          $$StoriesTableAnnotationComposer,
          $$StoriesTableCreateCompanionBuilder,
          $$StoriesTableUpdateCompanionBuilder,
          (Story, $$StoriesTableReferences),
          Story,
          PrefetchHooks Function({
            bool storyImagesRefs,
            bool storyGroupsRefs,
            bool storyEntriesRefs,
            bool storyLinksRefs,
            bool storyMapsRefs,
            bool storyBooksRefs,
          })
        > {
  $$StoriesTableTableManager(_$StorymakerDatabase db, $StoriesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$StoriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$StoriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$StoriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> summary = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
              }) => StoriesCompanion(
                id: id,
                title: title,
                summary: summary,
                createdAt: createdAt,
                updatedAt: updatedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String title,
                Value<String> summary = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
              }) => StoriesCompanion.insert(
                id: id,
                title: title,
                summary: summary,
                createdAt: createdAt,
                updatedAt: updatedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable(table),
                  $$StoriesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                storyImagesRefs = false,
                storyGroupsRefs = false,
                storyEntriesRefs = false,
                storyLinksRefs = false,
                storyMapsRefs = false,
                storyBooksRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (storyImagesRefs) db.storyImages,
                    if (storyGroupsRefs) db.storyGroups,
                    if (storyEntriesRefs) db.storyEntries,
                    if (storyLinksRefs) db.storyLinks,
                    if (storyMapsRefs) db.storyMaps,
                    if (storyBooksRefs) db.storyBooks,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (storyImagesRefs)
                        await $_getPrefetchedData<
                          Story,
                          $StoriesTable,
                          StoryImage
                        >(
                          currentTable: table,
                          referencedTable: $$StoriesTableReferences
                              ._storyImagesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$StoriesTableReferences(
                                db,
                                table,
                                p0,
                              ).storyImagesRefs,
                          referencedItemsForCurrentItem:
                              (item, referencedItems) => referencedItems.where(
                                (e) => e.storyId == item.id,
                              ),
                          typedResults: items,
                        ),
                      if (storyGroupsRefs)
                        await $_getPrefetchedData<
                          Story,
                          $StoriesTable,
                          StoryGroup
                        >(
                          currentTable: table,
                          referencedTable: $$StoriesTableReferences
                              ._storyGroupsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$StoriesTableReferences(
                                db,
                                table,
                                p0,
                              ).storyGroupsRefs,
                          referencedItemsForCurrentItem:
                              (item, referencedItems) => referencedItems.where(
                                (e) => e.storyId == item.id,
                              ),
                          typedResults: items,
                        ),
                      if (storyEntriesRefs)
                        await $_getPrefetchedData<
                          Story,
                          $StoriesTable,
                          StoryEntry
                        >(
                          currentTable: table,
                          referencedTable: $$StoriesTableReferences
                              ._storyEntriesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$StoriesTableReferences(
                                db,
                                table,
                                p0,
                              ).storyEntriesRefs,
                          referencedItemsForCurrentItem:
                              (item, referencedItems) => referencedItems.where(
                                (e) => e.storyId == item.id,
                              ),
                          typedResults: items,
                        ),
                      if (storyLinksRefs)
                        await $_getPrefetchedData<
                          Story,
                          $StoriesTable,
                          StoryLink
                        >(
                          currentTable: table,
                          referencedTable: $$StoriesTableReferences
                              ._storyLinksRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$StoriesTableReferences(
                                db,
                                table,
                                p0,
                              ).storyLinksRefs,
                          referencedItemsForCurrentItem:
                              (item, referencedItems) => referencedItems.where(
                                (e) => e.storyId == item.id,
                              ),
                          typedResults: items,
                        ),
                      if (storyMapsRefs)
                        await $_getPrefetchedData<
                          Story,
                          $StoriesTable,
                          StoryMap
                        >(
                          currentTable: table,
                          referencedTable: $$StoriesTableReferences
                              ._storyMapsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$StoriesTableReferences(
                                db,
                                table,
                                p0,
                              ).storyMapsRefs,
                          referencedItemsForCurrentItem:
                              (item, referencedItems) => referencedItems.where(
                                (e) => e.storyId == item.id,
                              ),
                          typedResults: items,
                        ),
                      if (storyBooksRefs)
                        await $_getPrefetchedData<
                          Story,
                          $StoriesTable,
                          StoryBook
                        >(
                          currentTable: table,
                          referencedTable: $$StoriesTableReferences
                              ._storyBooksRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$StoriesTableReferences(
                                db,
                                table,
                                p0,
                              ).storyBooksRefs,
                          referencedItemsForCurrentItem:
                              (item, referencedItems) => referencedItems.where(
                                (e) => e.storyId == item.id,
                              ),
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$StoriesTableProcessedTableManager =
    ProcessedTableManager<
      _$StorymakerDatabase,
      $StoriesTable,
      Story,
      $$StoriesTableFilterComposer,
      $$StoriesTableOrderingComposer,
      $$StoriesTableAnnotationComposer,
      $$StoriesTableCreateCompanionBuilder,
      $$StoriesTableUpdateCompanionBuilder,
      (Story, $$StoriesTableReferences),
      Story,
      PrefetchHooks Function({
        bool storyImagesRefs,
        bool storyGroupsRefs,
        bool storyEntriesRefs,
        bool storyLinksRefs,
        bool storyMapsRefs,
        bool storyBooksRefs,
      })
    >;
typedef $$StoryImagesTableCreateCompanionBuilder =
    StoryImagesCompanion Function({
      Value<int> id,
      required int storyId,
      required Uint8List bytes,
    });
typedef $$StoryImagesTableUpdateCompanionBuilder =
    StoryImagesCompanion Function({
      Value<int> id,
      Value<int> storyId,
      Value<Uint8List> bytes,
    });

final class $$StoryImagesTableReferences
    extends
        BaseReferences<_$StorymakerDatabase, $StoryImagesTable, StoryImage> {
  $$StoryImagesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $StoriesTable _storyIdTable(_$StorymakerDatabase db) =>
      db.stories.createAlias('story_images__story_id__stories__id');

  $$StoriesTableProcessedTableManager get storyId {
    final $_column = $_itemColumn<int>('story_id')!;

    final manager = $$StoriesTableTableManager(
      $_db,
      $_db.stories,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_storyIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<$StoryEntriesTable, List<StoryEntry>>
  _storyEntriesRefsTable(_$StorymakerDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.storyEntries,
        aliasName: 'story_images__id__story_entries__image_id',
      );

  $$StoryEntriesTableProcessedTableManager get storyEntriesRefs {
    final manager = $$StoryEntriesTableTableManager(
      $_db,
      $_db.storyEntries,
    ).filter((f) => f.imageId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_storyEntriesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$StoryMapsTable, List<StoryMap>>
  _storyMapsRefsTable(_$StorymakerDatabase db) => MultiTypedResultKey.fromTable(
    db.storyMaps,
    aliasName: 'story_images__id__story_maps__image_id',
  );

  $$StoryMapsTableProcessedTableManager get storyMapsRefs {
    final manager = $$StoryMapsTableTableManager(
      $_db,
      $_db.storyMaps,
    ).filter((f) => f.imageId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_storyMapsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$StoryImagesTableFilterComposer
    extends Composer<_$StorymakerDatabase, $StoryImagesTable> {
  $$StoryImagesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<Uint8List> get bytes => $composableBuilder(
    column: $table.bytes,
    builder: (column) => ColumnFilters(column),
  );

  $$StoriesTableFilterComposer get storyId {
    final $$StoriesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.storyId,
      referencedTable: $db.stories,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoriesTableFilterComposer(
            $db: $db,
            $table: $db.stories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> storyEntriesRefs(
    Expression<bool> Function($$StoryEntriesTableFilterComposer f) f,
  ) {
    final $$StoryEntriesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.storyEntries,
      getReferencedColumn: (t) => t.imageId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryEntriesTableFilterComposer(
            $db: $db,
            $table: $db.storyEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> storyMapsRefs(
    Expression<bool> Function($$StoryMapsTableFilterComposer f) f,
  ) {
    final $$StoryMapsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.storyMaps,
      getReferencedColumn: (t) => t.imageId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryMapsTableFilterComposer(
            $db: $db,
            $table: $db.storyMaps,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$StoryImagesTableOrderingComposer
    extends Composer<_$StorymakerDatabase, $StoryImagesTable> {
  $$StoryImagesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<Uint8List> get bytes => $composableBuilder(
    column: $table.bytes,
    builder: (column) => ColumnOrderings(column),
  );

  $$StoriesTableOrderingComposer get storyId {
    final $$StoriesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.storyId,
      referencedTable: $db.stories,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoriesTableOrderingComposer(
            $db: $db,
            $table: $db.stories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$StoryImagesTableAnnotationComposer
    extends Composer<_$StorymakerDatabase, $StoryImagesTable> {
  $$StoryImagesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<Uint8List> get bytes =>
      $composableBuilder(column: $table.bytes, builder: (column) => column);

  $$StoriesTableAnnotationComposer get storyId {
    final $$StoriesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.storyId,
      referencedTable: $db.stories,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoriesTableAnnotationComposer(
            $db: $db,
            $table: $db.stories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> storyEntriesRefs<T extends Object>(
    Expression<T> Function($$StoryEntriesTableAnnotationComposer a) f,
  ) {
    final $$StoryEntriesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.storyEntries,
      getReferencedColumn: (t) => t.imageId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryEntriesTableAnnotationComposer(
            $db: $db,
            $table: $db.storyEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> storyMapsRefs<T extends Object>(
    Expression<T> Function($$StoryMapsTableAnnotationComposer a) f,
  ) {
    final $$StoryMapsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.storyMaps,
      getReferencedColumn: (t) => t.imageId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryMapsTableAnnotationComposer(
            $db: $db,
            $table: $db.storyMaps,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$StoryImagesTableTableManager
    extends
        RootTableManager<
          _$StorymakerDatabase,
          $StoryImagesTable,
          StoryImage,
          $$StoryImagesTableFilterComposer,
          $$StoryImagesTableOrderingComposer,
          $$StoryImagesTableAnnotationComposer,
          $$StoryImagesTableCreateCompanionBuilder,
          $$StoryImagesTableUpdateCompanionBuilder,
          (StoryImage, $$StoryImagesTableReferences),
          StoryImage,
          PrefetchHooks Function({
            bool storyId,
            bool storyEntriesRefs,
            bool storyMapsRefs,
          })
        > {
  $$StoryImagesTableTableManager(
    _$StorymakerDatabase db,
    $StoryImagesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$StoryImagesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$StoryImagesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$StoryImagesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> storyId = const Value.absent(),
                Value<Uint8List> bytes = const Value.absent(),
              }) =>
                  StoryImagesCompanion(id: id, storyId: storyId, bytes: bytes),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int storyId,
                required Uint8List bytes,
              }) => StoryImagesCompanion.insert(
                id: id,
                storyId: storyId,
                bytes: bytes,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable(table),
                  $$StoryImagesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                storyId = false,
                storyEntriesRefs = false,
                storyMapsRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (storyEntriesRefs) db.storyEntries,
                    if (storyMapsRefs) db.storyMaps,
                  ],
                  addJoins:
                      <
                        T extends TableManagerState<
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic
                        >
                      >(state) {
                        if (storyId) {
                          state =
                              state.withJoin(
                                    currentTable: table,
                                    currentColumn: table.storyId,
                                    referencedTable:
                                        $$StoryImagesTableReferences
                                            ._storyIdTable(db),
                                    referencedColumn:
                                        $$StoryImagesTableReferences
                                            ._storyIdTable(db)
                                            .id,
                                  )
                                  as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (storyEntriesRefs)
                        await $_getPrefetchedData<
                          StoryImage,
                          $StoryImagesTable,
                          StoryEntry
                        >(
                          currentTable: table,
                          referencedTable: $$StoryImagesTableReferences
                              ._storyEntriesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$StoryImagesTableReferences(
                                db,
                                table,
                                p0,
                              ).storyEntriesRefs,
                          referencedItemsForCurrentItem:
                              (item, referencedItems) => referencedItems.where(
                                (e) => e.imageId == item.id,
                              ),
                          typedResults: items,
                        ),
                      if (storyMapsRefs)
                        await $_getPrefetchedData<
                          StoryImage,
                          $StoryImagesTable,
                          StoryMap
                        >(
                          currentTable: table,
                          referencedTable: $$StoryImagesTableReferences
                              ._storyMapsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$StoryImagesTableReferences(
                                db,
                                table,
                                p0,
                              ).storyMapsRefs,
                          referencedItemsForCurrentItem:
                              (item, referencedItems) => referencedItems.where(
                                (e) => e.imageId == item.id,
                              ),
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$StoryImagesTableProcessedTableManager =
    ProcessedTableManager<
      _$StorymakerDatabase,
      $StoryImagesTable,
      StoryImage,
      $$StoryImagesTableFilterComposer,
      $$StoryImagesTableOrderingComposer,
      $$StoryImagesTableAnnotationComposer,
      $$StoryImagesTableCreateCompanionBuilder,
      $$StoryImagesTableUpdateCompanionBuilder,
      (StoryImage, $$StoryImagesTableReferences),
      StoryImage,
      PrefetchHooks Function({
        bool storyId,
        bool storyEntriesRefs,
        bool storyMapsRefs,
      })
    >;
typedef $$StoryGroupsTableCreateCompanionBuilder =
    StoryGroupsCompanion Function({
      Value<int> id,
      required int storyId,
      required String kind,
      required String name,
      Value<int> position,
      Value<String> calendar,
    });
typedef $$StoryGroupsTableUpdateCompanionBuilder =
    StoryGroupsCompanion Function({
      Value<int> id,
      Value<int> storyId,
      Value<String> kind,
      Value<String> name,
      Value<int> position,
      Value<String> calendar,
    });

final class $$StoryGroupsTableReferences
    extends
        BaseReferences<_$StorymakerDatabase, $StoryGroupsTable, StoryGroup> {
  $$StoryGroupsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $StoriesTable _storyIdTable(_$StorymakerDatabase db) =>
      db.stories.createAlias('story_groups__story_id__stories__id');

  $$StoriesTableProcessedTableManager get storyId {
    final $_column = $_itemColumn<int>('story_id')!;

    final manager = $$StoriesTableTableManager(
      $_db,
      $_db.stories,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_storyIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<$StoryEntriesTable, List<StoryEntry>>
  _storyEntriesRefsTable(_$StorymakerDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.storyEntries,
        aliasName: 'story_groups__id__story_entries__group_id',
      );

  $$StoryEntriesTableProcessedTableManager get storyEntriesRefs {
    final manager = $$StoryEntriesTableTableManager(
      $_db,
      $_db.storyEntries,
    ).filter((f) => f.groupId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_storyEntriesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$StoryGroupsTableFilterComposer
    extends Composer<_$StorymakerDatabase, $StoryGroupsTable> {
  $$StoryGroupsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get calendar => $composableBuilder(
    column: $table.calendar,
    builder: (column) => ColumnFilters(column),
  );

  $$StoriesTableFilterComposer get storyId {
    final $$StoriesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.storyId,
      referencedTable: $db.stories,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoriesTableFilterComposer(
            $db: $db,
            $table: $db.stories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> storyEntriesRefs(
    Expression<bool> Function($$StoryEntriesTableFilterComposer f) f,
  ) {
    final $$StoryEntriesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.storyEntries,
      getReferencedColumn: (t) => t.groupId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryEntriesTableFilterComposer(
            $db: $db,
            $table: $db.storyEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$StoryGroupsTableOrderingComposer
    extends Composer<_$StorymakerDatabase, $StoryGroupsTable> {
  $$StoryGroupsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get calendar => $composableBuilder(
    column: $table.calendar,
    builder: (column) => ColumnOrderings(column),
  );

  $$StoriesTableOrderingComposer get storyId {
    final $$StoriesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.storyId,
      referencedTable: $db.stories,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoriesTableOrderingComposer(
            $db: $db,
            $table: $db.stories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$StoryGroupsTableAnnotationComposer
    extends Composer<_$StorymakerDatabase, $StoryGroupsTable> {
  $$StoryGroupsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<int> get position =>
      $composableBuilder(column: $table.position, builder: (column) => column);

  GeneratedColumn<String> get calendar =>
      $composableBuilder(column: $table.calendar, builder: (column) => column);

  $$StoriesTableAnnotationComposer get storyId {
    final $$StoriesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.storyId,
      referencedTable: $db.stories,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoriesTableAnnotationComposer(
            $db: $db,
            $table: $db.stories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> storyEntriesRefs<T extends Object>(
    Expression<T> Function($$StoryEntriesTableAnnotationComposer a) f,
  ) {
    final $$StoryEntriesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.storyEntries,
      getReferencedColumn: (t) => t.groupId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryEntriesTableAnnotationComposer(
            $db: $db,
            $table: $db.storyEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$StoryGroupsTableTableManager
    extends
        RootTableManager<
          _$StorymakerDatabase,
          $StoryGroupsTable,
          StoryGroup,
          $$StoryGroupsTableFilterComposer,
          $$StoryGroupsTableOrderingComposer,
          $$StoryGroupsTableAnnotationComposer,
          $$StoryGroupsTableCreateCompanionBuilder,
          $$StoryGroupsTableUpdateCompanionBuilder,
          (StoryGroup, $$StoryGroupsTableReferences),
          StoryGroup,
          PrefetchHooks Function({bool storyId, bool storyEntriesRefs})
        > {
  $$StoryGroupsTableTableManager(
    _$StorymakerDatabase db,
    $StoryGroupsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$StoryGroupsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$StoryGroupsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$StoryGroupsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> storyId = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<int> position = const Value.absent(),
                Value<String> calendar = const Value.absent(),
              }) => StoryGroupsCompanion(
                id: id,
                storyId: storyId,
                kind: kind,
                name: name,
                position: position,
                calendar: calendar,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int storyId,
                required String kind,
                required String name,
                Value<int> position = const Value.absent(),
                Value<String> calendar = const Value.absent(),
              }) => StoryGroupsCompanion.insert(
                id: id,
                storyId: storyId,
                kind: kind,
                name: name,
                position: position,
                calendar: calendar,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable(table),
                  $$StoryGroupsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({storyId = false, storyEntriesRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (storyEntriesRefs) db.storyEntries],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (storyId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.storyId,
                                referencedTable: $$StoryGroupsTableReferences
                                    ._storyIdTable(db),
                                referencedColumn: $$StoryGroupsTableReferences
                                    ._storyIdTable(db)
                                    .id,
                              )
                              as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [
                  if (storyEntriesRefs)
                    await $_getPrefetchedData<
                      StoryGroup,
                      $StoryGroupsTable,
                      StoryEntry
                    >(
                      currentTable: table,
                      referencedTable: $$StoryGroupsTableReferences
                          ._storyEntriesRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$StoryGroupsTableReferences(
                            db,
                            table,
                            p0,
                          ).storyEntriesRefs,
                      referencedItemsForCurrentItem: (item, referencedItems) =>
                          referencedItems.where((e) => e.groupId == item.id),
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$StoryGroupsTableProcessedTableManager =
    ProcessedTableManager<
      _$StorymakerDatabase,
      $StoryGroupsTable,
      StoryGroup,
      $$StoryGroupsTableFilterComposer,
      $$StoryGroupsTableOrderingComposer,
      $$StoryGroupsTableAnnotationComposer,
      $$StoryGroupsTableCreateCompanionBuilder,
      $$StoryGroupsTableUpdateCompanionBuilder,
      (StoryGroup, $$StoryGroupsTableReferences),
      StoryGroup,
      PrefetchHooks Function({bool storyId, bool storyEntriesRefs})
    >;
typedef $$StoryEntriesTableCreateCompanionBuilder =
    StoryEntriesCompanion Function({
      Value<int> id,
      required int storyId,
      required String kind,
      required String name,
      Value<String> tagline,
      Value<String> body,
      Value<String> aliases,
      Value<String> tags,
      Value<String> fields,
      Value<String> stats,
      Value<int?> imageId,
      Value<int?> placeId,
      Value<int?> groupId,
      Value<int> position,
      Value<int> progress,
      Value<int?> year,
      Value<int?> month,
      Value<int?> day,
      Value<int?> endYear,
      Value<double?> graphX,
      Value<double?> graphY,
      Value<DateTime> createdAt,
      Value<DateTime> updatedAt,
    });
typedef $$StoryEntriesTableUpdateCompanionBuilder =
    StoryEntriesCompanion Function({
      Value<int> id,
      Value<int> storyId,
      Value<String> kind,
      Value<String> name,
      Value<String> tagline,
      Value<String> body,
      Value<String> aliases,
      Value<String> tags,
      Value<String> fields,
      Value<String> stats,
      Value<int?> imageId,
      Value<int?> placeId,
      Value<int?> groupId,
      Value<int> position,
      Value<int> progress,
      Value<int?> year,
      Value<int?> month,
      Value<int?> day,
      Value<int?> endYear,
      Value<double?> graphX,
      Value<double?> graphY,
      Value<DateTime> createdAt,
      Value<DateTime> updatedAt,
    });

final class $$StoryEntriesTableReferences
    extends
        BaseReferences<_$StorymakerDatabase, $StoryEntriesTable, StoryEntry> {
  $$StoryEntriesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $StoriesTable _storyIdTable(_$StorymakerDatabase db) =>
      db.stories.createAlias('story_entries__story_id__stories__id');

  $$StoriesTableProcessedTableManager get storyId {
    final $_column = $_itemColumn<int>('story_id')!;

    final manager = $$StoriesTableTableManager(
      $_db,
      $_db.stories,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_storyIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $StoryImagesTable _imageIdTable(_$StorymakerDatabase db) =>
      db.storyImages.createAlias('story_entries__image_id__story_images__id');

  $$StoryImagesTableProcessedTableManager? get imageId {
    final $_column = $_itemColumn<int>('image_id');
    if ($_column == null) return null;
    final manager = $$StoryImagesTableTableManager(
      $_db,
      $_db.storyImages,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_imageIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $StoryEntriesTable _placeIdTable(_$StorymakerDatabase db) =>
      db.storyEntries.createAlias('story_entries__place_id__story_entries__id');

  $$StoryEntriesTableProcessedTableManager? get placeId {
    final $_column = $_itemColumn<int>('place_id');
    if ($_column == null) return null;
    final manager = $$StoryEntriesTableTableManager(
      $_db,
      $_db.storyEntries,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_placeIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $StoryGroupsTable _groupIdTable(_$StorymakerDatabase db) =>
      db.storyGroups.createAlias('story_entries__group_id__story_groups__id');

  $$StoryGroupsTableProcessedTableManager? get groupId {
    final $_column = $_itemColumn<int>('group_id');
    if ($_column == null) return null;
    final manager = $$StoryGroupsTableTableManager(
      $_db,
      $_db.storyGroups,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_groupIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<$StoryPinsTable, List<StoryPin>>
  _storyPinsRefsTable(_$StorymakerDatabase db) => MultiTypedResultKey.fromTable(
    db.storyPins,
    aliasName: 'story_entries__id__story_pins__entry_id',
  );

  $$StoryPinsTableProcessedTableManager get storyPinsRefs {
    final manager = $$StoryPinsTableTableManager(
      $_db,
      $_db.storyPins,
    ).filter((f) => f.entryId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_storyPinsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$StoryChaptersTable, List<StoryChapter>>
  _storyChaptersRefsTable(_$StorymakerDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.storyChapters,
        aliasName: 'story_entries__id__story_chapters__pov_entry_id',
      );

  $$StoryChaptersTableProcessedTableManager get storyChaptersRefs {
    final manager = $$StoryChaptersTableTableManager(
      $_db,
      $_db.storyChapters,
    ).filter((f) => f.povEntryId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_storyChaptersRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$StoryEntriesTableFilterComposer
    extends Composer<_$StorymakerDatabase, $StoryEntriesTable> {
  $$StoryEntriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get tagline => $composableBuilder(
    column: $table.tagline,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get aliases => $composableBuilder(
    column: $table.aliases,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get tags => $composableBuilder(
    column: $table.tags,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get fields => $composableBuilder(
    column: $table.fields,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get stats => $composableBuilder(
    column: $table.stats,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get progress => $composableBuilder(
    column: $table.progress,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get year => $composableBuilder(
    column: $table.year,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get month => $composableBuilder(
    column: $table.month,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get day => $composableBuilder(
    column: $table.day,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get endYear => $composableBuilder(
    column: $table.endYear,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get graphX => $composableBuilder(
    column: $table.graphX,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get graphY => $composableBuilder(
    column: $table.graphY,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  $$StoriesTableFilterComposer get storyId {
    final $$StoriesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.storyId,
      referencedTable: $db.stories,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoriesTableFilterComposer(
            $db: $db,
            $table: $db.stories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$StoryImagesTableFilterComposer get imageId {
    final $$StoryImagesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.imageId,
      referencedTable: $db.storyImages,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryImagesTableFilterComposer(
            $db: $db,
            $table: $db.storyImages,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$StoryEntriesTableFilterComposer get placeId {
    final $$StoryEntriesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.placeId,
      referencedTable: $db.storyEntries,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryEntriesTableFilterComposer(
            $db: $db,
            $table: $db.storyEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$StoryGroupsTableFilterComposer get groupId {
    final $$StoryGroupsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.groupId,
      referencedTable: $db.storyGroups,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryGroupsTableFilterComposer(
            $db: $db,
            $table: $db.storyGroups,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> storyPinsRefs(
    Expression<bool> Function($$StoryPinsTableFilterComposer f) f,
  ) {
    final $$StoryPinsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.storyPins,
      getReferencedColumn: (t) => t.entryId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryPinsTableFilterComposer(
            $db: $db,
            $table: $db.storyPins,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> storyChaptersRefs(
    Expression<bool> Function($$StoryChaptersTableFilterComposer f) f,
  ) {
    final $$StoryChaptersTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.storyChapters,
      getReferencedColumn: (t) => t.povEntryId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryChaptersTableFilterComposer(
            $db: $db,
            $table: $db.storyChapters,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$StoryEntriesTableOrderingComposer
    extends Composer<_$StorymakerDatabase, $StoryEntriesTable> {
  $$StoryEntriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get tagline => $composableBuilder(
    column: $table.tagline,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get aliases => $composableBuilder(
    column: $table.aliases,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get tags => $composableBuilder(
    column: $table.tags,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get fields => $composableBuilder(
    column: $table.fields,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get stats => $composableBuilder(
    column: $table.stats,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get progress => $composableBuilder(
    column: $table.progress,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get year => $composableBuilder(
    column: $table.year,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get month => $composableBuilder(
    column: $table.month,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get day => $composableBuilder(
    column: $table.day,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get endYear => $composableBuilder(
    column: $table.endYear,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get graphX => $composableBuilder(
    column: $table.graphX,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get graphY => $composableBuilder(
    column: $table.graphY,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$StoriesTableOrderingComposer get storyId {
    final $$StoriesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.storyId,
      referencedTable: $db.stories,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoriesTableOrderingComposer(
            $db: $db,
            $table: $db.stories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$StoryImagesTableOrderingComposer get imageId {
    final $$StoryImagesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.imageId,
      referencedTable: $db.storyImages,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryImagesTableOrderingComposer(
            $db: $db,
            $table: $db.storyImages,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$StoryEntriesTableOrderingComposer get placeId {
    final $$StoryEntriesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.placeId,
      referencedTable: $db.storyEntries,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryEntriesTableOrderingComposer(
            $db: $db,
            $table: $db.storyEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$StoryGroupsTableOrderingComposer get groupId {
    final $$StoryGroupsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.groupId,
      referencedTable: $db.storyGroups,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryGroupsTableOrderingComposer(
            $db: $db,
            $table: $db.storyGroups,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$StoryEntriesTableAnnotationComposer
    extends Composer<_$StorymakerDatabase, $StoryEntriesTable> {
  $$StoryEntriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get tagline =>
      $composableBuilder(column: $table.tagline, builder: (column) => column);

  GeneratedColumn<String> get body =>
      $composableBuilder(column: $table.body, builder: (column) => column);

  GeneratedColumn<String> get aliases =>
      $composableBuilder(column: $table.aliases, builder: (column) => column);

  GeneratedColumn<String> get tags =>
      $composableBuilder(column: $table.tags, builder: (column) => column);

  GeneratedColumn<String> get fields =>
      $composableBuilder(column: $table.fields, builder: (column) => column);

  GeneratedColumn<String> get stats =>
      $composableBuilder(column: $table.stats, builder: (column) => column);

  GeneratedColumn<int> get position =>
      $composableBuilder(column: $table.position, builder: (column) => column);

  GeneratedColumn<int> get progress =>
      $composableBuilder(column: $table.progress, builder: (column) => column);

  GeneratedColumn<int> get year =>
      $composableBuilder(column: $table.year, builder: (column) => column);

  GeneratedColumn<int> get month =>
      $composableBuilder(column: $table.month, builder: (column) => column);

  GeneratedColumn<int> get day =>
      $composableBuilder(column: $table.day, builder: (column) => column);

  GeneratedColumn<int> get endYear =>
      $composableBuilder(column: $table.endYear, builder: (column) => column);

  GeneratedColumn<double> get graphX =>
      $composableBuilder(column: $table.graphX, builder: (column) => column);

  GeneratedColumn<double> get graphY =>
      $composableBuilder(column: $table.graphY, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  $$StoriesTableAnnotationComposer get storyId {
    final $$StoriesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.storyId,
      referencedTable: $db.stories,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoriesTableAnnotationComposer(
            $db: $db,
            $table: $db.stories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$StoryImagesTableAnnotationComposer get imageId {
    final $$StoryImagesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.imageId,
      referencedTable: $db.storyImages,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryImagesTableAnnotationComposer(
            $db: $db,
            $table: $db.storyImages,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$StoryEntriesTableAnnotationComposer get placeId {
    final $$StoryEntriesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.placeId,
      referencedTable: $db.storyEntries,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryEntriesTableAnnotationComposer(
            $db: $db,
            $table: $db.storyEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$StoryGroupsTableAnnotationComposer get groupId {
    final $$StoryGroupsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.groupId,
      referencedTable: $db.storyGroups,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryGroupsTableAnnotationComposer(
            $db: $db,
            $table: $db.storyGroups,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> storyPinsRefs<T extends Object>(
    Expression<T> Function($$StoryPinsTableAnnotationComposer a) f,
  ) {
    final $$StoryPinsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.storyPins,
      getReferencedColumn: (t) => t.entryId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryPinsTableAnnotationComposer(
            $db: $db,
            $table: $db.storyPins,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> storyChaptersRefs<T extends Object>(
    Expression<T> Function($$StoryChaptersTableAnnotationComposer a) f,
  ) {
    final $$StoryChaptersTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.storyChapters,
      getReferencedColumn: (t) => t.povEntryId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryChaptersTableAnnotationComposer(
            $db: $db,
            $table: $db.storyChapters,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$StoryEntriesTableTableManager
    extends
        RootTableManager<
          _$StorymakerDatabase,
          $StoryEntriesTable,
          StoryEntry,
          $$StoryEntriesTableFilterComposer,
          $$StoryEntriesTableOrderingComposer,
          $$StoryEntriesTableAnnotationComposer,
          $$StoryEntriesTableCreateCompanionBuilder,
          $$StoryEntriesTableUpdateCompanionBuilder,
          (StoryEntry, $$StoryEntriesTableReferences),
          StoryEntry,
          PrefetchHooks Function({
            bool storyId,
            bool imageId,
            bool placeId,
            bool groupId,
            bool storyPinsRefs,
            bool storyChaptersRefs,
          })
        > {
  $$StoryEntriesTableTableManager(
    _$StorymakerDatabase db,
    $StoryEntriesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$StoryEntriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$StoryEntriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$StoryEntriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> storyId = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> tagline = const Value.absent(),
                Value<String> body = const Value.absent(),
                Value<String> aliases = const Value.absent(),
                Value<String> tags = const Value.absent(),
                Value<String> fields = const Value.absent(),
                Value<String> stats = const Value.absent(),
                Value<int?> imageId = const Value.absent(),
                Value<int?> placeId = const Value.absent(),
                Value<int?> groupId = const Value.absent(),
                Value<int> position = const Value.absent(),
                Value<int> progress = const Value.absent(),
                Value<int?> year = const Value.absent(),
                Value<int?> month = const Value.absent(),
                Value<int?> day = const Value.absent(),
                Value<int?> endYear = const Value.absent(),
                Value<double?> graphX = const Value.absent(),
                Value<double?> graphY = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
              }) => StoryEntriesCompanion(
                id: id,
                storyId: storyId,
                kind: kind,
                name: name,
                tagline: tagline,
                body: body,
                aliases: aliases,
                tags: tags,
                fields: fields,
                stats: stats,
                imageId: imageId,
                placeId: placeId,
                groupId: groupId,
                position: position,
                progress: progress,
                year: year,
                month: month,
                day: day,
                endYear: endYear,
                graphX: graphX,
                graphY: graphY,
                createdAt: createdAt,
                updatedAt: updatedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int storyId,
                required String kind,
                required String name,
                Value<String> tagline = const Value.absent(),
                Value<String> body = const Value.absent(),
                Value<String> aliases = const Value.absent(),
                Value<String> tags = const Value.absent(),
                Value<String> fields = const Value.absent(),
                Value<String> stats = const Value.absent(),
                Value<int?> imageId = const Value.absent(),
                Value<int?> placeId = const Value.absent(),
                Value<int?> groupId = const Value.absent(),
                Value<int> position = const Value.absent(),
                Value<int> progress = const Value.absent(),
                Value<int?> year = const Value.absent(),
                Value<int?> month = const Value.absent(),
                Value<int?> day = const Value.absent(),
                Value<int?> endYear = const Value.absent(),
                Value<double?> graphX = const Value.absent(),
                Value<double?> graphY = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
              }) => StoryEntriesCompanion.insert(
                id: id,
                storyId: storyId,
                kind: kind,
                name: name,
                tagline: tagline,
                body: body,
                aliases: aliases,
                tags: tags,
                fields: fields,
                stats: stats,
                imageId: imageId,
                placeId: placeId,
                groupId: groupId,
                position: position,
                progress: progress,
                year: year,
                month: month,
                day: day,
                endYear: endYear,
                graphX: graphX,
                graphY: graphY,
                createdAt: createdAt,
                updatedAt: updatedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable(table),
                  $$StoryEntriesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                storyId = false,
                imageId = false,
                placeId = false,
                groupId = false,
                storyPinsRefs = false,
                storyChaptersRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (storyPinsRefs) db.storyPins,
                    if (storyChaptersRefs) db.storyChapters,
                  ],
                  addJoins:
                      <
                        T extends TableManagerState<
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic
                        >
                      >(state) {
                        if (storyId) {
                          state =
                              state.withJoin(
                                    currentTable: table,
                                    currentColumn: table.storyId,
                                    referencedTable:
                                        $$StoryEntriesTableReferences
                                            ._storyIdTable(db),
                                    referencedColumn:
                                        $$StoryEntriesTableReferences
                                            ._storyIdTable(db)
                                            .id,
                                  )
                                  as T;
                        }
                        if (imageId) {
                          state =
                              state.withJoin(
                                    currentTable: table,
                                    currentColumn: table.imageId,
                                    referencedTable:
                                        $$StoryEntriesTableReferences
                                            ._imageIdTable(db),
                                    referencedColumn:
                                        $$StoryEntriesTableReferences
                                            ._imageIdTable(db)
                                            .id,
                                  )
                                  as T;
                        }
                        if (placeId) {
                          state =
                              state.withJoin(
                                    currentTable: table,
                                    currentColumn: table.placeId,
                                    referencedTable:
                                        $$StoryEntriesTableReferences
                                            ._placeIdTable(db),
                                    referencedColumn:
                                        $$StoryEntriesTableReferences
                                            ._placeIdTable(db)
                                            .id,
                                  )
                                  as T;
                        }
                        if (groupId) {
                          state =
                              state.withJoin(
                                    currentTable: table,
                                    currentColumn: table.groupId,
                                    referencedTable:
                                        $$StoryEntriesTableReferences
                                            ._groupIdTable(db),
                                    referencedColumn:
                                        $$StoryEntriesTableReferences
                                            ._groupIdTable(db)
                                            .id,
                                  )
                                  as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (storyPinsRefs)
                        await $_getPrefetchedData<
                          StoryEntry,
                          $StoryEntriesTable,
                          StoryPin
                        >(
                          currentTable: table,
                          referencedTable: $$StoryEntriesTableReferences
                              ._storyPinsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$StoryEntriesTableReferences(
                                db,
                                table,
                                p0,
                              ).storyPinsRefs,
                          referencedItemsForCurrentItem:
                              (item, referencedItems) => referencedItems.where(
                                (e) => e.entryId == item.id,
                              ),
                          typedResults: items,
                        ),
                      if (storyChaptersRefs)
                        await $_getPrefetchedData<
                          StoryEntry,
                          $StoryEntriesTable,
                          StoryChapter
                        >(
                          currentTable: table,
                          referencedTable: $$StoryEntriesTableReferences
                              ._storyChaptersRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$StoryEntriesTableReferences(
                                db,
                                table,
                                p0,
                              ).storyChaptersRefs,
                          referencedItemsForCurrentItem:
                              (item, referencedItems) => referencedItems.where(
                                (e) => e.povEntryId == item.id,
                              ),
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$StoryEntriesTableProcessedTableManager =
    ProcessedTableManager<
      _$StorymakerDatabase,
      $StoryEntriesTable,
      StoryEntry,
      $$StoryEntriesTableFilterComposer,
      $$StoryEntriesTableOrderingComposer,
      $$StoryEntriesTableAnnotationComposer,
      $$StoryEntriesTableCreateCompanionBuilder,
      $$StoryEntriesTableUpdateCompanionBuilder,
      (StoryEntry, $$StoryEntriesTableReferences),
      StoryEntry,
      PrefetchHooks Function({
        bool storyId,
        bool imageId,
        bool placeId,
        bool groupId,
        bool storyPinsRefs,
        bool storyChaptersRefs,
      })
    >;
typedef $$StoryLinksTableCreateCompanionBuilder =
    StoryLinksCompanion Function({
      Value<int> id,
      required int storyId,
      required int fromId,
      required int toId,
      required String relation,
    });
typedef $$StoryLinksTableUpdateCompanionBuilder =
    StoryLinksCompanion Function({
      Value<int> id,
      Value<int> storyId,
      Value<int> fromId,
      Value<int> toId,
      Value<String> relation,
    });

final class $$StoryLinksTableReferences
    extends BaseReferences<_$StorymakerDatabase, $StoryLinksTable, StoryLink> {
  $$StoryLinksTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $StoriesTable _storyIdTable(_$StorymakerDatabase db) =>
      db.stories.createAlias('story_links__story_id__stories__id');

  $$StoriesTableProcessedTableManager get storyId {
    final $_column = $_itemColumn<int>('story_id')!;

    final manager = $$StoriesTableTableManager(
      $_db,
      $_db.stories,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_storyIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $StoryEntriesTable _fromIdTable(_$StorymakerDatabase db) =>
      db.storyEntries.createAlias('story_links__from_id__story_entries__id');

  $$StoryEntriesTableProcessedTableManager get fromId {
    final $_column = $_itemColumn<int>('from_id')!;

    final manager = $$StoryEntriesTableTableManager(
      $_db,
      $_db.storyEntries,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_fromIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $StoryEntriesTable _toIdTable(_$StorymakerDatabase db) =>
      db.storyEntries.createAlias('story_links__to_id__story_entries__id');

  $$StoryEntriesTableProcessedTableManager get toId {
    final $_column = $_itemColumn<int>('to_id')!;

    final manager = $$StoryEntriesTableTableManager(
      $_db,
      $_db.storyEntries,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_toIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$StoryLinksTableFilterComposer
    extends Composer<_$StorymakerDatabase, $StoryLinksTable> {
  $$StoryLinksTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get relation => $composableBuilder(
    column: $table.relation,
    builder: (column) => ColumnFilters(column),
  );

  $$StoriesTableFilterComposer get storyId {
    final $$StoriesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.storyId,
      referencedTable: $db.stories,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoriesTableFilterComposer(
            $db: $db,
            $table: $db.stories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$StoryEntriesTableFilterComposer get fromId {
    final $$StoryEntriesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.fromId,
      referencedTable: $db.storyEntries,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryEntriesTableFilterComposer(
            $db: $db,
            $table: $db.storyEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$StoryEntriesTableFilterComposer get toId {
    final $$StoryEntriesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.toId,
      referencedTable: $db.storyEntries,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryEntriesTableFilterComposer(
            $db: $db,
            $table: $db.storyEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$StoryLinksTableOrderingComposer
    extends Composer<_$StorymakerDatabase, $StoryLinksTable> {
  $$StoryLinksTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get relation => $composableBuilder(
    column: $table.relation,
    builder: (column) => ColumnOrderings(column),
  );

  $$StoriesTableOrderingComposer get storyId {
    final $$StoriesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.storyId,
      referencedTable: $db.stories,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoriesTableOrderingComposer(
            $db: $db,
            $table: $db.stories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$StoryEntriesTableOrderingComposer get fromId {
    final $$StoryEntriesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.fromId,
      referencedTable: $db.storyEntries,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryEntriesTableOrderingComposer(
            $db: $db,
            $table: $db.storyEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$StoryEntriesTableOrderingComposer get toId {
    final $$StoryEntriesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.toId,
      referencedTable: $db.storyEntries,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryEntriesTableOrderingComposer(
            $db: $db,
            $table: $db.storyEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$StoryLinksTableAnnotationComposer
    extends Composer<_$StorymakerDatabase, $StoryLinksTable> {
  $$StoryLinksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get relation =>
      $composableBuilder(column: $table.relation, builder: (column) => column);

  $$StoriesTableAnnotationComposer get storyId {
    final $$StoriesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.storyId,
      referencedTable: $db.stories,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoriesTableAnnotationComposer(
            $db: $db,
            $table: $db.stories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$StoryEntriesTableAnnotationComposer get fromId {
    final $$StoryEntriesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.fromId,
      referencedTable: $db.storyEntries,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryEntriesTableAnnotationComposer(
            $db: $db,
            $table: $db.storyEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$StoryEntriesTableAnnotationComposer get toId {
    final $$StoryEntriesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.toId,
      referencedTable: $db.storyEntries,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryEntriesTableAnnotationComposer(
            $db: $db,
            $table: $db.storyEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$StoryLinksTableTableManager
    extends
        RootTableManager<
          _$StorymakerDatabase,
          $StoryLinksTable,
          StoryLink,
          $$StoryLinksTableFilterComposer,
          $$StoryLinksTableOrderingComposer,
          $$StoryLinksTableAnnotationComposer,
          $$StoryLinksTableCreateCompanionBuilder,
          $$StoryLinksTableUpdateCompanionBuilder,
          (StoryLink, $$StoryLinksTableReferences),
          StoryLink,
          PrefetchHooks Function({bool storyId, bool fromId, bool toId})
        > {
  $$StoryLinksTableTableManager(_$StorymakerDatabase db, $StoryLinksTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$StoryLinksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$StoryLinksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$StoryLinksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> storyId = const Value.absent(),
                Value<int> fromId = const Value.absent(),
                Value<int> toId = const Value.absent(),
                Value<String> relation = const Value.absent(),
              }) => StoryLinksCompanion(
                id: id,
                storyId: storyId,
                fromId: fromId,
                toId: toId,
                relation: relation,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int storyId,
                required int fromId,
                required int toId,
                required String relation,
              }) => StoryLinksCompanion.insert(
                id: id,
                storyId: storyId,
                fromId: fromId,
                toId: toId,
                relation: relation,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable(table),
                  $$StoryLinksTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({storyId = false, fromId = false, toId = false}) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [],
                  addJoins:
                      <
                        T extends TableManagerState<
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic
                        >
                      >(state) {
                        if (storyId) {
                          state =
                              state.withJoin(
                                    currentTable: table,
                                    currentColumn: table.storyId,
                                    referencedTable: $$StoryLinksTableReferences
                                        ._storyIdTable(db),
                                    referencedColumn:
                                        $$StoryLinksTableReferences
                                            ._storyIdTable(db)
                                            .id,
                                  )
                                  as T;
                        }
                        if (fromId) {
                          state =
                              state.withJoin(
                                    currentTable: table,
                                    currentColumn: table.fromId,
                                    referencedTable: $$StoryLinksTableReferences
                                        ._fromIdTable(db),
                                    referencedColumn:
                                        $$StoryLinksTableReferences
                                            ._fromIdTable(db)
                                            .id,
                                  )
                                  as T;
                        }
                        if (toId) {
                          state =
                              state.withJoin(
                                    currentTable: table,
                                    currentColumn: table.toId,
                                    referencedTable: $$StoryLinksTableReferences
                                        ._toIdTable(db),
                                    referencedColumn:
                                        $$StoryLinksTableReferences
                                            ._toIdTable(db)
                                            .id,
                                  )
                                  as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [];
                  },
                );
              },
        ),
      );
}

typedef $$StoryLinksTableProcessedTableManager =
    ProcessedTableManager<
      _$StorymakerDatabase,
      $StoryLinksTable,
      StoryLink,
      $$StoryLinksTableFilterComposer,
      $$StoryLinksTableOrderingComposer,
      $$StoryLinksTableAnnotationComposer,
      $$StoryLinksTableCreateCompanionBuilder,
      $$StoryLinksTableUpdateCompanionBuilder,
      (StoryLink, $$StoryLinksTableReferences),
      StoryLink,
      PrefetchHooks Function({bool storyId, bool fromId, bool toId})
    >;
typedef $$StoryMapsTableCreateCompanionBuilder =
    StoryMapsCompanion Function({
      Value<int> id,
      required int storyId,
      required String name,
      Value<int?> imageId,
      Value<String> terrain,
    });
typedef $$StoryMapsTableUpdateCompanionBuilder =
    StoryMapsCompanion Function({
      Value<int> id,
      Value<int> storyId,
      Value<String> name,
      Value<int?> imageId,
      Value<String> terrain,
    });

final class $$StoryMapsTableReferences
    extends BaseReferences<_$StorymakerDatabase, $StoryMapsTable, StoryMap> {
  $$StoryMapsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $StoriesTable _storyIdTable(_$StorymakerDatabase db) =>
      db.stories.createAlias('story_maps__story_id__stories__id');

  $$StoriesTableProcessedTableManager get storyId {
    final $_column = $_itemColumn<int>('story_id')!;

    final manager = $$StoriesTableTableManager(
      $_db,
      $_db.stories,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_storyIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $StoryImagesTable _imageIdTable(_$StorymakerDatabase db) =>
      db.storyImages.createAlias('story_maps__image_id__story_images__id');

  $$StoryImagesTableProcessedTableManager? get imageId {
    final $_column = $_itemColumn<int>('image_id');
    if ($_column == null) return null;
    final manager = $$StoryImagesTableTableManager(
      $_db,
      $_db.storyImages,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_imageIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<$StoryPinsTable, List<StoryPin>>
  _storyPinsRefsTable(_$StorymakerDatabase db) => MultiTypedResultKey.fromTable(
    db.storyPins,
    aliasName: 'story_maps__id__story_pins__map_id',
  );

  $$StoryPinsTableProcessedTableManager get storyPinsRefs {
    final manager = $$StoryPinsTableTableManager(
      $_db,
      $_db.storyPins,
    ).filter((f) => f.mapId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_storyPinsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$StoryMapsTableFilterComposer
    extends Composer<_$StorymakerDatabase, $StoryMapsTable> {
  $$StoryMapsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get terrain => $composableBuilder(
    column: $table.terrain,
    builder: (column) => ColumnFilters(column),
  );

  $$StoriesTableFilterComposer get storyId {
    final $$StoriesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.storyId,
      referencedTable: $db.stories,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoriesTableFilterComposer(
            $db: $db,
            $table: $db.stories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$StoryImagesTableFilterComposer get imageId {
    final $$StoryImagesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.imageId,
      referencedTable: $db.storyImages,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryImagesTableFilterComposer(
            $db: $db,
            $table: $db.storyImages,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> storyPinsRefs(
    Expression<bool> Function($$StoryPinsTableFilterComposer f) f,
  ) {
    final $$StoryPinsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.storyPins,
      getReferencedColumn: (t) => t.mapId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryPinsTableFilterComposer(
            $db: $db,
            $table: $db.storyPins,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$StoryMapsTableOrderingComposer
    extends Composer<_$StorymakerDatabase, $StoryMapsTable> {
  $$StoryMapsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get terrain => $composableBuilder(
    column: $table.terrain,
    builder: (column) => ColumnOrderings(column),
  );

  $$StoriesTableOrderingComposer get storyId {
    final $$StoriesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.storyId,
      referencedTable: $db.stories,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoriesTableOrderingComposer(
            $db: $db,
            $table: $db.stories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$StoryImagesTableOrderingComposer get imageId {
    final $$StoryImagesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.imageId,
      referencedTable: $db.storyImages,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryImagesTableOrderingComposer(
            $db: $db,
            $table: $db.storyImages,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$StoryMapsTableAnnotationComposer
    extends Composer<_$StorymakerDatabase, $StoryMapsTable> {
  $$StoryMapsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get terrain =>
      $composableBuilder(column: $table.terrain, builder: (column) => column);

  $$StoriesTableAnnotationComposer get storyId {
    final $$StoriesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.storyId,
      referencedTable: $db.stories,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoriesTableAnnotationComposer(
            $db: $db,
            $table: $db.stories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$StoryImagesTableAnnotationComposer get imageId {
    final $$StoryImagesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.imageId,
      referencedTable: $db.storyImages,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryImagesTableAnnotationComposer(
            $db: $db,
            $table: $db.storyImages,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> storyPinsRefs<T extends Object>(
    Expression<T> Function($$StoryPinsTableAnnotationComposer a) f,
  ) {
    final $$StoryPinsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.storyPins,
      getReferencedColumn: (t) => t.mapId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryPinsTableAnnotationComposer(
            $db: $db,
            $table: $db.storyPins,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$StoryMapsTableTableManager
    extends
        RootTableManager<
          _$StorymakerDatabase,
          $StoryMapsTable,
          StoryMap,
          $$StoryMapsTableFilterComposer,
          $$StoryMapsTableOrderingComposer,
          $$StoryMapsTableAnnotationComposer,
          $$StoryMapsTableCreateCompanionBuilder,
          $$StoryMapsTableUpdateCompanionBuilder,
          (StoryMap, $$StoryMapsTableReferences),
          StoryMap,
          PrefetchHooks Function({
            bool storyId,
            bool imageId,
            bool storyPinsRefs,
          })
        > {
  $$StoryMapsTableTableManager(_$StorymakerDatabase db, $StoryMapsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$StoryMapsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$StoryMapsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$StoryMapsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> storyId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<int?> imageId = const Value.absent(),
                Value<String> terrain = const Value.absent(),
              }) => StoryMapsCompanion(
                id: id,
                storyId: storyId,
                name: name,
                imageId: imageId,
                terrain: terrain,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int storyId,
                required String name,
                Value<int?> imageId = const Value.absent(),
                Value<String> terrain = const Value.absent(),
              }) => StoryMapsCompanion.insert(
                id: id,
                storyId: storyId,
                name: name,
                imageId: imageId,
                terrain: terrain,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable(table),
                  $$StoryMapsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({storyId = false, imageId = false, storyPinsRefs = false}) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [if (storyPinsRefs) db.storyPins],
                  addJoins:
                      <
                        T extends TableManagerState<
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic
                        >
                      >(state) {
                        if (storyId) {
                          state =
                              state.withJoin(
                                    currentTable: table,
                                    currentColumn: table.storyId,
                                    referencedTable: $$StoryMapsTableReferences
                                        ._storyIdTable(db),
                                    referencedColumn: $$StoryMapsTableReferences
                                        ._storyIdTable(db)
                                        .id,
                                  )
                                  as T;
                        }
                        if (imageId) {
                          state =
                              state.withJoin(
                                    currentTable: table,
                                    currentColumn: table.imageId,
                                    referencedTable: $$StoryMapsTableReferences
                                        ._imageIdTable(db),
                                    referencedColumn: $$StoryMapsTableReferences
                                        ._imageIdTable(db)
                                        .id,
                                  )
                                  as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (storyPinsRefs)
                        await $_getPrefetchedData<
                          StoryMap,
                          $StoryMapsTable,
                          StoryPin
                        >(
                          currentTable: table,
                          referencedTable: $$StoryMapsTableReferences
                              ._storyPinsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$StoryMapsTableReferences(
                                db,
                                table,
                                p0,
                              ).storyPinsRefs,
                          referencedItemsForCurrentItem:
                              (item, referencedItems) => referencedItems.where(
                                (e) => e.mapId == item.id,
                              ),
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$StoryMapsTableProcessedTableManager =
    ProcessedTableManager<
      _$StorymakerDatabase,
      $StoryMapsTable,
      StoryMap,
      $$StoryMapsTableFilterComposer,
      $$StoryMapsTableOrderingComposer,
      $$StoryMapsTableAnnotationComposer,
      $$StoryMapsTableCreateCompanionBuilder,
      $$StoryMapsTableUpdateCompanionBuilder,
      (StoryMap, $$StoryMapsTableReferences),
      StoryMap,
      PrefetchHooks Function({bool storyId, bool imageId, bool storyPinsRefs})
    >;
typedef $$StoryPinsTableCreateCompanionBuilder =
    StoryPinsCompanion Function({
      Value<int> id,
      required int mapId,
      required int entryId,
      required double x,
      required double y,
      Value<String> outline,
    });
typedef $$StoryPinsTableUpdateCompanionBuilder =
    StoryPinsCompanion Function({
      Value<int> id,
      Value<int> mapId,
      Value<int> entryId,
      Value<double> x,
      Value<double> y,
      Value<String> outline,
    });

final class $$StoryPinsTableReferences
    extends BaseReferences<_$StorymakerDatabase, $StoryPinsTable, StoryPin> {
  $$StoryPinsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $StoryMapsTable _mapIdTable(_$StorymakerDatabase db) =>
      db.storyMaps.createAlias('story_pins__map_id__story_maps__id');

  $$StoryMapsTableProcessedTableManager get mapId {
    final $_column = $_itemColumn<int>('map_id')!;

    final manager = $$StoryMapsTableTableManager(
      $_db,
      $_db.storyMaps,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_mapIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $StoryEntriesTable _entryIdTable(_$StorymakerDatabase db) =>
      db.storyEntries.createAlias('story_pins__entry_id__story_entries__id');

  $$StoryEntriesTableProcessedTableManager get entryId {
    final $_column = $_itemColumn<int>('entry_id')!;

    final manager = $$StoryEntriesTableTableManager(
      $_db,
      $_db.storyEntries,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_entryIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$StoryPinsTableFilterComposer
    extends Composer<_$StorymakerDatabase, $StoryPinsTable> {
  $$StoryPinsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get x => $composableBuilder(
    column: $table.x,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get y => $composableBuilder(
    column: $table.y,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get outline => $composableBuilder(
    column: $table.outline,
    builder: (column) => ColumnFilters(column),
  );

  $$StoryMapsTableFilterComposer get mapId {
    final $$StoryMapsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.mapId,
      referencedTable: $db.storyMaps,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryMapsTableFilterComposer(
            $db: $db,
            $table: $db.storyMaps,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$StoryEntriesTableFilterComposer get entryId {
    final $$StoryEntriesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.entryId,
      referencedTable: $db.storyEntries,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryEntriesTableFilterComposer(
            $db: $db,
            $table: $db.storyEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$StoryPinsTableOrderingComposer
    extends Composer<_$StorymakerDatabase, $StoryPinsTable> {
  $$StoryPinsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get x => $composableBuilder(
    column: $table.x,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get y => $composableBuilder(
    column: $table.y,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get outline => $composableBuilder(
    column: $table.outline,
    builder: (column) => ColumnOrderings(column),
  );

  $$StoryMapsTableOrderingComposer get mapId {
    final $$StoryMapsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.mapId,
      referencedTable: $db.storyMaps,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryMapsTableOrderingComposer(
            $db: $db,
            $table: $db.storyMaps,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$StoryEntriesTableOrderingComposer get entryId {
    final $$StoryEntriesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.entryId,
      referencedTable: $db.storyEntries,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryEntriesTableOrderingComposer(
            $db: $db,
            $table: $db.storyEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$StoryPinsTableAnnotationComposer
    extends Composer<_$StorymakerDatabase, $StoryPinsTable> {
  $$StoryPinsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<double> get x =>
      $composableBuilder(column: $table.x, builder: (column) => column);

  GeneratedColumn<double> get y =>
      $composableBuilder(column: $table.y, builder: (column) => column);

  GeneratedColumn<String> get outline =>
      $composableBuilder(column: $table.outline, builder: (column) => column);

  $$StoryMapsTableAnnotationComposer get mapId {
    final $$StoryMapsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.mapId,
      referencedTable: $db.storyMaps,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryMapsTableAnnotationComposer(
            $db: $db,
            $table: $db.storyMaps,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$StoryEntriesTableAnnotationComposer get entryId {
    final $$StoryEntriesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.entryId,
      referencedTable: $db.storyEntries,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryEntriesTableAnnotationComposer(
            $db: $db,
            $table: $db.storyEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$StoryPinsTableTableManager
    extends
        RootTableManager<
          _$StorymakerDatabase,
          $StoryPinsTable,
          StoryPin,
          $$StoryPinsTableFilterComposer,
          $$StoryPinsTableOrderingComposer,
          $$StoryPinsTableAnnotationComposer,
          $$StoryPinsTableCreateCompanionBuilder,
          $$StoryPinsTableUpdateCompanionBuilder,
          (StoryPin, $$StoryPinsTableReferences),
          StoryPin,
          PrefetchHooks Function({bool mapId, bool entryId})
        > {
  $$StoryPinsTableTableManager(_$StorymakerDatabase db, $StoryPinsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$StoryPinsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$StoryPinsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$StoryPinsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> mapId = const Value.absent(),
                Value<int> entryId = const Value.absent(),
                Value<double> x = const Value.absent(),
                Value<double> y = const Value.absent(),
                Value<String> outline = const Value.absent(),
              }) => StoryPinsCompanion(
                id: id,
                mapId: mapId,
                entryId: entryId,
                x: x,
                y: y,
                outline: outline,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int mapId,
                required int entryId,
                required double x,
                required double y,
                Value<String> outline = const Value.absent(),
              }) => StoryPinsCompanion.insert(
                id: id,
                mapId: mapId,
                entryId: entryId,
                x: x,
                y: y,
                outline: outline,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable(table),
                  $$StoryPinsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({mapId = false, entryId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (mapId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.mapId,
                                referencedTable: $$StoryPinsTableReferences
                                    ._mapIdTable(db),
                                referencedColumn: $$StoryPinsTableReferences
                                    ._mapIdTable(db)
                                    .id,
                              )
                              as T;
                    }
                    if (entryId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.entryId,
                                referencedTable: $$StoryPinsTableReferences
                                    ._entryIdTable(db),
                                referencedColumn: $$StoryPinsTableReferences
                                    ._entryIdTable(db)
                                    .id,
                              )
                              as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$StoryPinsTableProcessedTableManager =
    ProcessedTableManager<
      _$StorymakerDatabase,
      $StoryPinsTable,
      StoryPin,
      $$StoryPinsTableFilterComposer,
      $$StoryPinsTableOrderingComposer,
      $$StoryPinsTableAnnotationComposer,
      $$StoryPinsTableCreateCompanionBuilder,
      $$StoryPinsTableUpdateCompanionBuilder,
      (StoryPin, $$StoryPinsTableReferences),
      StoryPin,
      PrefetchHooks Function({bool mapId, bool entryId})
    >;
typedef $$StoryBooksTableCreateCompanionBuilder =
    StoryBooksCompanion Function({
      Value<int> id,
      required int storyId,
      required String title,
      Value<String> subtitle,
      Value<int?> wordGoal,
      Value<String> font,
      Value<String> dailyWords,
      Value<DateTime> createdAt,
      Value<DateTime> updatedAt,
    });
typedef $$StoryBooksTableUpdateCompanionBuilder =
    StoryBooksCompanion Function({
      Value<int> id,
      Value<int> storyId,
      Value<String> title,
      Value<String> subtitle,
      Value<int?> wordGoal,
      Value<String> font,
      Value<String> dailyWords,
      Value<DateTime> createdAt,
      Value<DateTime> updatedAt,
    });

final class $$StoryBooksTableReferences
    extends BaseReferences<_$StorymakerDatabase, $StoryBooksTable, StoryBook> {
  $$StoryBooksTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $StoriesTable _storyIdTable(_$StorymakerDatabase db) =>
      db.stories.createAlias('story_books__story_id__stories__id');

  $$StoriesTableProcessedTableManager get storyId {
    final $_column = $_itemColumn<int>('story_id')!;

    final manager = $$StoriesTableTableManager(
      $_db,
      $_db.stories,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_storyIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<$StoryChaptersTable, List<StoryChapter>>
  _storyChaptersRefsTable(_$StorymakerDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.storyChapters,
        aliasName: 'story_books__id__story_chapters__book_id',
      );

  $$StoryChaptersTableProcessedTableManager get storyChaptersRefs {
    final manager = $$StoryChaptersTableTableManager(
      $_db,
      $_db.storyChapters,
    ).filter((f) => f.bookId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_storyChaptersRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$StoryBooksTableFilterComposer
    extends Composer<_$StorymakerDatabase, $StoryBooksTable> {
  $$StoryBooksTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get subtitle => $composableBuilder(
    column: $table.subtitle,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get wordGoal => $composableBuilder(
    column: $table.wordGoal,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get font => $composableBuilder(
    column: $table.font,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get dailyWords => $composableBuilder(
    column: $table.dailyWords,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  $$StoriesTableFilterComposer get storyId {
    final $$StoriesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.storyId,
      referencedTable: $db.stories,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoriesTableFilterComposer(
            $db: $db,
            $table: $db.stories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> storyChaptersRefs(
    Expression<bool> Function($$StoryChaptersTableFilterComposer f) f,
  ) {
    final $$StoryChaptersTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.storyChapters,
      getReferencedColumn: (t) => t.bookId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryChaptersTableFilterComposer(
            $db: $db,
            $table: $db.storyChapters,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$StoryBooksTableOrderingComposer
    extends Composer<_$StorymakerDatabase, $StoryBooksTable> {
  $$StoryBooksTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get subtitle => $composableBuilder(
    column: $table.subtitle,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get wordGoal => $composableBuilder(
    column: $table.wordGoal,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get font => $composableBuilder(
    column: $table.font,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dailyWords => $composableBuilder(
    column: $table.dailyWords,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$StoriesTableOrderingComposer get storyId {
    final $$StoriesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.storyId,
      referencedTable: $db.stories,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoriesTableOrderingComposer(
            $db: $db,
            $table: $db.stories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$StoryBooksTableAnnotationComposer
    extends Composer<_$StorymakerDatabase, $StoryBooksTable> {
  $$StoryBooksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get subtitle =>
      $composableBuilder(column: $table.subtitle, builder: (column) => column);

  GeneratedColumn<int> get wordGoal =>
      $composableBuilder(column: $table.wordGoal, builder: (column) => column);

  GeneratedColumn<String> get font =>
      $composableBuilder(column: $table.font, builder: (column) => column);

  GeneratedColumn<String> get dailyWords => $composableBuilder(
    column: $table.dailyWords,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  $$StoriesTableAnnotationComposer get storyId {
    final $$StoriesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.storyId,
      referencedTable: $db.stories,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoriesTableAnnotationComposer(
            $db: $db,
            $table: $db.stories,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> storyChaptersRefs<T extends Object>(
    Expression<T> Function($$StoryChaptersTableAnnotationComposer a) f,
  ) {
    final $$StoryChaptersTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.storyChapters,
      getReferencedColumn: (t) => t.bookId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryChaptersTableAnnotationComposer(
            $db: $db,
            $table: $db.storyChapters,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$StoryBooksTableTableManager
    extends
        RootTableManager<
          _$StorymakerDatabase,
          $StoryBooksTable,
          StoryBook,
          $$StoryBooksTableFilterComposer,
          $$StoryBooksTableOrderingComposer,
          $$StoryBooksTableAnnotationComposer,
          $$StoryBooksTableCreateCompanionBuilder,
          $$StoryBooksTableUpdateCompanionBuilder,
          (StoryBook, $$StoryBooksTableReferences),
          StoryBook,
          PrefetchHooks Function({bool storyId, bool storyChaptersRefs})
        > {
  $$StoryBooksTableTableManager(_$StorymakerDatabase db, $StoryBooksTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$StoryBooksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$StoryBooksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$StoryBooksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> storyId = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> subtitle = const Value.absent(),
                Value<int?> wordGoal = const Value.absent(),
                Value<String> font = const Value.absent(),
                Value<String> dailyWords = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
              }) => StoryBooksCompanion(
                id: id,
                storyId: storyId,
                title: title,
                subtitle: subtitle,
                wordGoal: wordGoal,
                font: font,
                dailyWords: dailyWords,
                createdAt: createdAt,
                updatedAt: updatedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int storyId,
                required String title,
                Value<String> subtitle = const Value.absent(),
                Value<int?> wordGoal = const Value.absent(),
                Value<String> font = const Value.absent(),
                Value<String> dailyWords = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
              }) => StoryBooksCompanion.insert(
                id: id,
                storyId: storyId,
                title: title,
                subtitle: subtitle,
                wordGoal: wordGoal,
                font: font,
                dailyWords: dailyWords,
                createdAt: createdAt,
                updatedAt: updatedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable(table),
                  $$StoryBooksTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({storyId = false, storyChaptersRefs = false}) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (storyChaptersRefs) db.storyChapters,
                  ],
                  addJoins:
                      <
                        T extends TableManagerState<
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic
                        >
                      >(state) {
                        if (storyId) {
                          state =
                              state.withJoin(
                                    currentTable: table,
                                    currentColumn: table.storyId,
                                    referencedTable: $$StoryBooksTableReferences
                                        ._storyIdTable(db),
                                    referencedColumn:
                                        $$StoryBooksTableReferences
                                            ._storyIdTable(db)
                                            .id,
                                  )
                                  as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (storyChaptersRefs)
                        await $_getPrefetchedData<
                          StoryBook,
                          $StoryBooksTable,
                          StoryChapter
                        >(
                          currentTable: table,
                          referencedTable: $$StoryBooksTableReferences
                              ._storyChaptersRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$StoryBooksTableReferences(
                                db,
                                table,
                                p0,
                              ).storyChaptersRefs,
                          referencedItemsForCurrentItem:
                              (item, referencedItems) => referencedItems.where(
                                (e) => e.bookId == item.id,
                              ),
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$StoryBooksTableProcessedTableManager =
    ProcessedTableManager<
      _$StorymakerDatabase,
      $StoryBooksTable,
      StoryBook,
      $$StoryBooksTableFilterComposer,
      $$StoryBooksTableOrderingComposer,
      $$StoryBooksTableAnnotationComposer,
      $$StoryBooksTableCreateCompanionBuilder,
      $$StoryBooksTableUpdateCompanionBuilder,
      (StoryBook, $$StoryBooksTableReferences),
      StoryBook,
      PrefetchHooks Function({bool storyId, bool storyChaptersRefs})
    >;
typedef $$StoryChaptersTableCreateCompanionBuilder =
    StoryChaptersCompanion Function({
      Value<int> id,
      required int bookId,
      Value<bool> isPart,
      required String title,
      Value<String> body,
      Value<String> notes,
      Value<String> status,
      Value<int?> povEntryId,
      Value<int?> wordGoal,
      Value<int> position,
      Value<DateTime> createdAt,
      Value<DateTime> updatedAt,
    });
typedef $$StoryChaptersTableUpdateCompanionBuilder =
    StoryChaptersCompanion Function({
      Value<int> id,
      Value<int> bookId,
      Value<bool> isPart,
      Value<String> title,
      Value<String> body,
      Value<String> notes,
      Value<String> status,
      Value<int?> povEntryId,
      Value<int?> wordGoal,
      Value<int> position,
      Value<DateTime> createdAt,
      Value<DateTime> updatedAt,
    });

final class $$StoryChaptersTableReferences
    extends
        BaseReferences<
          _$StorymakerDatabase,
          $StoryChaptersTable,
          StoryChapter
        > {
  $$StoryChaptersTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $StoryBooksTable _bookIdTable(_$StorymakerDatabase db) =>
      db.storyBooks.createAlias('story_chapters__book_id__story_books__id');

  $$StoryBooksTableProcessedTableManager get bookId {
    final $_column = $_itemColumn<int>('book_id')!;

    final manager = $$StoryBooksTableTableManager(
      $_db,
      $_db.storyBooks,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_bookIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $StoryEntriesTable _povEntryIdTable(_$StorymakerDatabase db) => db
      .storyEntries
      .createAlias('story_chapters__pov_entry_id__story_entries__id');

  $$StoryEntriesTableProcessedTableManager? get povEntryId {
    final $_column = $_itemColumn<int>('pov_entry_id');
    if ($_column == null) return null;
    final manager = $$StoryEntriesTableTableManager(
      $_db,
      $_db.storyEntries,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_povEntryIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$StoryChaptersTableFilterComposer
    extends Composer<_$StorymakerDatabase, $StoryChaptersTable> {
  $$StoryChaptersTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isPart => $composableBuilder(
    column: $table.isPart,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get notes => $composableBuilder(
    column: $table.notes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get wordGoal => $composableBuilder(
    column: $table.wordGoal,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  $$StoryBooksTableFilterComposer get bookId {
    final $$StoryBooksTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.bookId,
      referencedTable: $db.storyBooks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryBooksTableFilterComposer(
            $db: $db,
            $table: $db.storyBooks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$StoryEntriesTableFilterComposer get povEntryId {
    final $$StoryEntriesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.povEntryId,
      referencedTable: $db.storyEntries,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryEntriesTableFilterComposer(
            $db: $db,
            $table: $db.storyEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$StoryChaptersTableOrderingComposer
    extends Composer<_$StorymakerDatabase, $StoryChaptersTable> {
  $$StoryChaptersTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isPart => $composableBuilder(
    column: $table.isPart,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get notes => $composableBuilder(
    column: $table.notes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get wordGoal => $composableBuilder(
    column: $table.wordGoal,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get position => $composableBuilder(
    column: $table.position,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$StoryBooksTableOrderingComposer get bookId {
    final $$StoryBooksTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.bookId,
      referencedTable: $db.storyBooks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryBooksTableOrderingComposer(
            $db: $db,
            $table: $db.storyBooks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$StoryEntriesTableOrderingComposer get povEntryId {
    final $$StoryEntriesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.povEntryId,
      referencedTable: $db.storyEntries,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryEntriesTableOrderingComposer(
            $db: $db,
            $table: $db.storyEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$StoryChaptersTableAnnotationComposer
    extends Composer<_$StorymakerDatabase, $StoryChaptersTable> {
  $$StoryChaptersTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<bool> get isPart =>
      $composableBuilder(column: $table.isPart, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get body =>
      $composableBuilder(column: $table.body, builder: (column) => column);

  GeneratedColumn<String> get notes =>
      $composableBuilder(column: $table.notes, builder: (column) => column);

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<int> get wordGoal =>
      $composableBuilder(column: $table.wordGoal, builder: (column) => column);

  GeneratedColumn<int> get position =>
      $composableBuilder(column: $table.position, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  $$StoryBooksTableAnnotationComposer get bookId {
    final $$StoryBooksTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.bookId,
      referencedTable: $db.storyBooks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryBooksTableAnnotationComposer(
            $db: $db,
            $table: $db.storyBooks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$StoryEntriesTableAnnotationComposer get povEntryId {
    final $$StoryEntriesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.povEntryId,
      referencedTable: $db.storyEntries,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StoryEntriesTableAnnotationComposer(
            $db: $db,
            $table: $db.storyEntries,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$StoryChaptersTableTableManager
    extends
        RootTableManager<
          _$StorymakerDatabase,
          $StoryChaptersTable,
          StoryChapter,
          $$StoryChaptersTableFilterComposer,
          $$StoryChaptersTableOrderingComposer,
          $$StoryChaptersTableAnnotationComposer,
          $$StoryChaptersTableCreateCompanionBuilder,
          $$StoryChaptersTableUpdateCompanionBuilder,
          (StoryChapter, $$StoryChaptersTableReferences),
          StoryChapter,
          PrefetchHooks Function({bool bookId, bool povEntryId})
        > {
  $$StoryChaptersTableTableManager(
    _$StorymakerDatabase db,
    $StoryChaptersTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$StoryChaptersTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$StoryChaptersTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$StoryChaptersTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> bookId = const Value.absent(),
                Value<bool> isPart = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> body = const Value.absent(),
                Value<String> notes = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<int?> povEntryId = const Value.absent(),
                Value<int?> wordGoal = const Value.absent(),
                Value<int> position = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
              }) => StoryChaptersCompanion(
                id: id,
                bookId: bookId,
                isPart: isPart,
                title: title,
                body: body,
                notes: notes,
                status: status,
                povEntryId: povEntryId,
                wordGoal: wordGoal,
                position: position,
                createdAt: createdAt,
                updatedAt: updatedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int bookId,
                Value<bool> isPart = const Value.absent(),
                required String title,
                Value<String> body = const Value.absent(),
                Value<String> notes = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<int?> povEntryId = const Value.absent(),
                Value<int?> wordGoal = const Value.absent(),
                Value<int> position = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
              }) => StoryChaptersCompanion.insert(
                id: id,
                bookId: bookId,
                isPart: isPart,
                title: title,
                body: body,
                notes: notes,
                status: status,
                povEntryId: povEntryId,
                wordGoal: wordGoal,
                position: position,
                createdAt: createdAt,
                updatedAt: updatedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable(table),
                  $$StoryChaptersTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({bookId = false, povEntryId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (bookId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.bookId,
                                referencedTable: $$StoryChaptersTableReferences
                                    ._bookIdTable(db),
                                referencedColumn: $$StoryChaptersTableReferences
                                    ._bookIdTable(db)
                                    .id,
                              )
                              as T;
                    }
                    if (povEntryId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.povEntryId,
                                referencedTable: $$StoryChaptersTableReferences
                                    ._povEntryIdTable(db),
                                referencedColumn: $$StoryChaptersTableReferences
                                    ._povEntryIdTable(db)
                                    .id,
                              )
                              as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$StoryChaptersTableProcessedTableManager =
    ProcessedTableManager<
      _$StorymakerDatabase,
      $StoryChaptersTable,
      StoryChapter,
      $$StoryChaptersTableFilterComposer,
      $$StoryChaptersTableOrderingComposer,
      $$StoryChaptersTableAnnotationComposer,
      $$StoryChaptersTableCreateCompanionBuilder,
      $$StoryChaptersTableUpdateCompanionBuilder,
      (StoryChapter, $$StoryChaptersTableReferences),
      StoryChapter,
      PrefetchHooks Function({bool bookId, bool povEntryId})
    >;

class $StorymakerDatabaseManager {
  final _$StorymakerDatabase _db;
  $StorymakerDatabaseManager(this._db);
  $$StoriesTableTableManager get stories =>
      $$StoriesTableTableManager(_db, _db.stories);
  $$StoryImagesTableTableManager get storyImages =>
      $$StoryImagesTableTableManager(_db, _db.storyImages);
  $$StoryGroupsTableTableManager get storyGroups =>
      $$StoryGroupsTableTableManager(_db, _db.storyGroups);
  $$StoryEntriesTableTableManager get storyEntries =>
      $$StoryEntriesTableTableManager(_db, _db.storyEntries);
  $$StoryLinksTableTableManager get storyLinks =>
      $$StoryLinksTableTableManager(_db, _db.storyLinks);
  $$StoryMapsTableTableManager get storyMaps =>
      $$StoryMapsTableTableManager(_db, _db.storyMaps);
  $$StoryPinsTableTableManager get storyPins =>
      $$StoryPinsTableTableManager(_db, _db.storyPins);
  $$StoryBooksTableTableManager get storyBooks =>
      $$StoryBooksTableTableManager(_db, _db.storyBooks);
  $$StoryChaptersTableTableManager get storyChapters =>
      $$StoryChaptersTableTableManager(_db, _db.storyChapters);
}
