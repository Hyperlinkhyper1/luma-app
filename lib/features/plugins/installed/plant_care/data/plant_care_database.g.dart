// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'plant_care_database.dart';

// ignore_for_file: type=lint
class $PlantCarePlantsTable extends PlantCarePlants
    with TableInfo<$PlantCarePlantsTable, PlantCarePlant> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PlantCarePlantsTable(this.attachedDatabase, [this._alias]);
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
  static const VerificationMeta _nicknameMeta = const VerificationMeta(
    'nickname',
  );
  @override
  late final GeneratedColumn<String> nickname = GeneratedColumn<String>(
    'nickname',
    aliasedName,
    false,
    additionalChecks: GeneratedColumn.checkTextLength(
      minTextLength: 1,
      maxTextLength: 120,
    ),
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _speciesIdMeta = const VerificationMeta(
    'speciesId',
  );
  @override
  late final GeneratedColumn<String> speciesId = GeneratedColumn<String>(
    'species_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _barcodeMeta = const VerificationMeta(
    'barcode',
  );
  @override
  late final GeneratedColumn<String> barcode = GeneratedColumn<String>(
    'barcode',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  late final GeneratedColumnWithTypeConverter<PlantLocation, String> location =
      GeneratedColumn<String>(
        'location',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      ).withConverter<PlantLocation>($PlantCarePlantsTable.$converterlocation);
  @override
  late final GeneratedColumnWithTypeConverter<PlantPotSize, String> potSize =
      GeneratedColumn<String>(
        'pot_size',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      ).withConverter<PlantPotSize>($PlantCarePlantsTable.$converterpotSize);
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> acquiredOn =
      GeneratedColumn<int>(
        'acquired_on',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($PlantCarePlantsTable.$converteracquiredOn);
  static const VerificationMeta _adjustmentMeta = const VerificationMeta(
    'adjustment',
  );
  @override
  late final GeneratedColumn<int> adjustment = GeneratedColumn<int>(
    'adjustment',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _photoPathMeta = const VerificationMeta(
    'photoPath',
  );
  @override
  late final GeneratedColumn<String> photoPath = GeneratedColumn<String>(
    'photo_path',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    nickname,
    speciesId,
    barcode,
    location,
    potSize,
    acquiredOn,
    adjustment,
    photoPath,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'plant_care_plants';
  @override
  VerificationContext validateIntegrity(
    Insertable<PlantCarePlant> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('nickname')) {
      context.handle(
        _nicknameMeta,
        nickname.isAcceptableOrUnknown(data['nickname']!, _nicknameMeta),
      );
    } else if (isInserting) {
      context.missing(_nicknameMeta);
    }
    if (data.containsKey('species_id')) {
      context.handle(
        _speciesIdMeta,
        speciesId.isAcceptableOrUnknown(data['species_id']!, _speciesIdMeta),
      );
    } else if (isInserting) {
      context.missing(_speciesIdMeta);
    }
    if (data.containsKey('barcode')) {
      context.handle(
        _barcodeMeta,
        barcode.isAcceptableOrUnknown(data['barcode']!, _barcodeMeta),
      );
    }
    if (data.containsKey('adjustment')) {
      context.handle(
        _adjustmentMeta,
        adjustment.isAcceptableOrUnknown(data['adjustment']!, _adjustmentMeta),
      );
    }
    if (data.containsKey('photo_path')) {
      context.handle(
        _photoPathMeta,
        photoPath.isAcceptableOrUnknown(data['photo_path']!, _photoPathMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  PlantCarePlant map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PlantCarePlant(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      nickname: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}nickname'],
      )!,
      speciesId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}species_id'],
      )!,
      barcode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}barcode'],
      ),
      location: $PlantCarePlantsTable.$converterlocation.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}location'],
        )!,
      ),
      potSize: $PlantCarePlantsTable.$converterpotSize.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}pot_size'],
        )!,
      ),
      acquiredOn: $PlantCarePlantsTable.$converteracquiredOn.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}acquired_on'],
        )!,
      ),
      adjustment: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}adjustment'],
      )!,
      photoPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}photo_path'],
      ),
    );
  }

  @override
  $PlantCarePlantsTable createAlias(String alias) {
    return $PlantCarePlantsTable(attachedDatabase, alias);
  }

  static JsonTypeConverter2<PlantLocation, String, String> $converterlocation =
      const EnumNameConverter<PlantLocation>(PlantLocation.values);
  static JsonTypeConverter2<PlantPotSize, String, String> $converterpotSize =
      const EnumNameConverter<PlantPotSize>(PlantPotSize.values);
  static TypeConverter<DateTime, int> $converteracquiredOn =
      const PlantCalendarDateConverter();
}

class PlantCarePlant extends DataClass implements Insertable<PlantCarePlant> {
  final int id;
  final String nickname;
  final String speciesId;
  final String? barcode;
  final PlantLocation location;
  final PlantPotSize potSize;
  final DateTime acquiredOn;
  final int adjustment;
  final String? photoPath;
  const PlantCarePlant({
    required this.id,
    required this.nickname,
    required this.speciesId,
    this.barcode,
    required this.location,
    required this.potSize,
    required this.acquiredOn,
    required this.adjustment,
    this.photoPath,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['nickname'] = Variable<String>(nickname);
    map['species_id'] = Variable<String>(speciesId);
    if (!nullToAbsent || barcode != null) {
      map['barcode'] = Variable<String>(barcode);
    }
    {
      map['location'] = Variable<String>(
        $PlantCarePlantsTable.$converterlocation.toSql(location),
      );
    }
    {
      map['pot_size'] = Variable<String>(
        $PlantCarePlantsTable.$converterpotSize.toSql(potSize),
      );
    }
    {
      map['acquired_on'] = Variable<int>(
        $PlantCarePlantsTable.$converteracquiredOn.toSql(acquiredOn),
      );
    }
    map['adjustment'] = Variable<int>(adjustment);
    if (!nullToAbsent || photoPath != null) {
      map['photo_path'] = Variable<String>(photoPath);
    }
    return map;
  }

  PlantCarePlantsCompanion toCompanion(bool nullToAbsent) {
    return PlantCarePlantsCompanion(
      id: Value(id),
      nickname: Value(nickname),
      speciesId: Value(speciesId),
      barcode: barcode == null && nullToAbsent
          ? const Value.absent()
          : Value(barcode),
      location: Value(location),
      potSize: Value(potSize),
      acquiredOn: Value(acquiredOn),
      adjustment: Value(adjustment),
      photoPath: photoPath == null && nullToAbsent
          ? const Value.absent()
          : Value(photoPath),
    );
  }

  factory PlantCarePlant.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PlantCarePlant(
      id: serializer.fromJson<int>(json['id']),
      nickname: serializer.fromJson<String>(json['nickname']),
      speciesId: serializer.fromJson<String>(json['speciesId']),
      barcode: serializer.fromJson<String?>(json['barcode']),
      location: $PlantCarePlantsTable.$converterlocation.fromJson(
        serializer.fromJson<String>(json['location']),
      ),
      potSize: $PlantCarePlantsTable.$converterpotSize.fromJson(
        serializer.fromJson<String>(json['potSize']),
      ),
      acquiredOn: serializer.fromJson<DateTime>(json['acquiredOn']),
      adjustment: serializer.fromJson<int>(json['adjustment']),
      photoPath: serializer.fromJson<String?>(json['photoPath']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'nickname': serializer.toJson<String>(nickname),
      'speciesId': serializer.toJson<String>(speciesId),
      'barcode': serializer.toJson<String?>(barcode),
      'location': serializer.toJson<String>(
        $PlantCarePlantsTable.$converterlocation.toJson(location),
      ),
      'potSize': serializer.toJson<String>(
        $PlantCarePlantsTable.$converterpotSize.toJson(potSize),
      ),
      'acquiredOn': serializer.toJson<DateTime>(acquiredOn),
      'adjustment': serializer.toJson<int>(adjustment),
      'photoPath': serializer.toJson<String?>(photoPath),
    };
  }

  PlantCarePlant copyWith({
    int? id,
    String? nickname,
    String? speciesId,
    Value<String?> barcode = const Value.absent(),
    PlantLocation? location,
    PlantPotSize? potSize,
    DateTime? acquiredOn,
    int? adjustment,
    Value<String?> photoPath = const Value.absent(),
  }) => PlantCarePlant(
    id: id ?? this.id,
    nickname: nickname ?? this.nickname,
    speciesId: speciesId ?? this.speciesId,
    barcode: barcode.present ? barcode.value : this.barcode,
    location: location ?? this.location,
    potSize: potSize ?? this.potSize,
    acquiredOn: acquiredOn ?? this.acquiredOn,
    adjustment: adjustment ?? this.adjustment,
    photoPath: photoPath.present ? photoPath.value : this.photoPath,
  );
  PlantCarePlant copyWithCompanion(PlantCarePlantsCompanion data) {
    return PlantCarePlant(
      id: data.id.present ? data.id.value : this.id,
      nickname: data.nickname.present ? data.nickname.value : this.nickname,
      speciesId: data.speciesId.present ? data.speciesId.value : this.speciesId,
      barcode: data.barcode.present ? data.barcode.value : this.barcode,
      location: data.location.present ? data.location.value : this.location,
      potSize: data.potSize.present ? data.potSize.value : this.potSize,
      acquiredOn: data.acquiredOn.present
          ? data.acquiredOn.value
          : this.acquiredOn,
      adjustment: data.adjustment.present
          ? data.adjustment.value
          : this.adjustment,
      photoPath: data.photoPath.present ? data.photoPath.value : this.photoPath,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PlantCarePlant(')
          ..write('id: $id, ')
          ..write('nickname: $nickname, ')
          ..write('speciesId: $speciesId, ')
          ..write('barcode: $barcode, ')
          ..write('location: $location, ')
          ..write('potSize: $potSize, ')
          ..write('acquiredOn: $acquiredOn, ')
          ..write('adjustment: $adjustment, ')
          ..write('photoPath: $photoPath')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    nickname,
    speciesId,
    barcode,
    location,
    potSize,
    acquiredOn,
    adjustment,
    photoPath,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PlantCarePlant &&
          other.id == this.id &&
          other.nickname == this.nickname &&
          other.speciesId == this.speciesId &&
          other.barcode == this.barcode &&
          other.location == this.location &&
          other.potSize == this.potSize &&
          other.acquiredOn == this.acquiredOn &&
          other.adjustment == this.adjustment &&
          other.photoPath == this.photoPath);
}

class PlantCarePlantsCompanion extends UpdateCompanion<PlantCarePlant> {
  final Value<int> id;
  final Value<String> nickname;
  final Value<String> speciesId;
  final Value<String?> barcode;
  final Value<PlantLocation> location;
  final Value<PlantPotSize> potSize;
  final Value<DateTime> acquiredOn;
  final Value<int> adjustment;
  final Value<String?> photoPath;
  const PlantCarePlantsCompanion({
    this.id = const Value.absent(),
    this.nickname = const Value.absent(),
    this.speciesId = const Value.absent(),
    this.barcode = const Value.absent(),
    this.location = const Value.absent(),
    this.potSize = const Value.absent(),
    this.acquiredOn = const Value.absent(),
    this.adjustment = const Value.absent(),
    this.photoPath = const Value.absent(),
  });
  PlantCarePlantsCompanion.insert({
    this.id = const Value.absent(),
    required String nickname,
    required String speciesId,
    this.barcode = const Value.absent(),
    required PlantLocation location,
    required PlantPotSize potSize,
    required DateTime acquiredOn,
    this.adjustment = const Value.absent(),
    this.photoPath = const Value.absent(),
  }) : nickname = Value(nickname),
       speciesId = Value(speciesId),
       location = Value(location),
       potSize = Value(potSize),
       acquiredOn = Value(acquiredOn);
  static Insertable<PlantCarePlant> custom({
    Expression<int>? id,
    Expression<String>? nickname,
    Expression<String>? speciesId,
    Expression<String>? barcode,
    Expression<String>? location,
    Expression<String>? potSize,
    Expression<int>? acquiredOn,
    Expression<int>? adjustment,
    Expression<String>? photoPath,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (nickname != null) 'nickname': nickname,
      if (speciesId != null) 'species_id': speciesId,
      if (barcode != null) 'barcode': barcode,
      if (location != null) 'location': location,
      if (potSize != null) 'pot_size': potSize,
      if (acquiredOn != null) 'acquired_on': acquiredOn,
      if (adjustment != null) 'adjustment': adjustment,
      if (photoPath != null) 'photo_path': photoPath,
    });
  }

  PlantCarePlantsCompanion copyWith({
    Value<int>? id,
    Value<String>? nickname,
    Value<String>? speciesId,
    Value<String?>? barcode,
    Value<PlantLocation>? location,
    Value<PlantPotSize>? potSize,
    Value<DateTime>? acquiredOn,
    Value<int>? adjustment,
    Value<String?>? photoPath,
  }) {
    return PlantCarePlantsCompanion(
      id: id ?? this.id,
      nickname: nickname ?? this.nickname,
      speciesId: speciesId ?? this.speciesId,
      barcode: barcode ?? this.barcode,
      location: location ?? this.location,
      potSize: potSize ?? this.potSize,
      acquiredOn: acquiredOn ?? this.acquiredOn,
      adjustment: adjustment ?? this.adjustment,
      photoPath: photoPath ?? this.photoPath,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (nickname.present) {
      map['nickname'] = Variable<String>(nickname.value);
    }
    if (speciesId.present) {
      map['species_id'] = Variable<String>(speciesId.value);
    }
    if (barcode.present) {
      map['barcode'] = Variable<String>(barcode.value);
    }
    if (location.present) {
      map['location'] = Variable<String>(
        $PlantCarePlantsTable.$converterlocation.toSql(location.value),
      );
    }
    if (potSize.present) {
      map['pot_size'] = Variable<String>(
        $PlantCarePlantsTable.$converterpotSize.toSql(potSize.value),
      );
    }
    if (acquiredOn.present) {
      map['acquired_on'] = Variable<int>(
        $PlantCarePlantsTable.$converteracquiredOn.toSql(acquiredOn.value),
      );
    }
    if (adjustment.present) {
      map['adjustment'] = Variable<int>(adjustment.value);
    }
    if (photoPath.present) {
      map['photo_path'] = Variable<String>(photoPath.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PlantCarePlantsCompanion(')
          ..write('id: $id, ')
          ..write('nickname: $nickname, ')
          ..write('speciesId: $speciesId, ')
          ..write('barcode: $barcode, ')
          ..write('location: $location, ')
          ..write('potSize: $potSize, ')
          ..write('acquiredOn: $acquiredOn, ')
          ..write('adjustment: $adjustment, ')
          ..write('photoPath: $photoPath')
          ..write(')'))
        .toString();
  }
}

class $PlantCareEventsTable extends PlantCareEvents
    with TableInfo<$PlantCareEventsTable, PlantCareEvent> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PlantCareEventsTable(this.attachedDatabase, [this._alias]);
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
  static const VerificationMeta _plantIdMeta = const VerificationMeta(
    'plantId',
  );
  @override
  late final GeneratedColumn<int> plantId = GeneratedColumn<int>(
    'plant_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES plant_care_plants (id) ON DELETE CASCADE',
    ),
  );
  @override
  late final GeneratedColumnWithTypeConverter<PlantEventType, String> type =
      GeneratedColumn<String>(
        'type',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      ).withConverter<PlantEventType>($PlantCareEventsTable.$convertertype);
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, int> date =
      GeneratedColumn<int>(
        'date',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: true,
      ).withConverter<DateTime>($PlantCareEventsTable.$converterdate);
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  @override
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
    'note',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  late final GeneratedColumnWithTypeConverter<PlantSoilFeedback?, String>
  soilFeedback =
      GeneratedColumn<String>(
        'soil_feedback',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      ).withConverter<PlantSoilFeedback?>(
        $PlantCareEventsTable.$convertersoilFeedbackn,
      );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    plantId,
    type,
    date,
    note,
    soilFeedback,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'plant_care_events';
  @override
  VerificationContext validateIntegrity(
    Insertable<PlantCareEvent> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('plant_id')) {
      context.handle(
        _plantIdMeta,
        plantId.isAcceptableOrUnknown(data['plant_id']!, _plantIdMeta),
      );
    } else if (isInserting) {
      context.missing(_plantIdMeta);
    }
    if (data.containsKey('note')) {
      context.handle(
        _noteMeta,
        note.isAcceptableOrUnknown(data['note']!, _noteMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  PlantCareEvent map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PlantCareEvent(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      plantId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}plant_id'],
      )!,
      type: $PlantCareEventsTable.$convertertype.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}type'],
        )!,
      ),
      date: $PlantCareEventsTable.$converterdate.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.int,
          data['${effectivePrefix}date'],
        )!,
      ),
      note: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note'],
      ),
      soilFeedback: $PlantCareEventsTable.$convertersoilFeedbackn.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}soil_feedback'],
        ),
      ),
    );
  }

  @override
  $PlantCareEventsTable createAlias(String alias) {
    return $PlantCareEventsTable(attachedDatabase, alias);
  }

  static JsonTypeConverter2<PlantEventType, String, String> $convertertype =
      const EnumNameConverter<PlantEventType>(PlantEventType.values);
  static TypeConverter<DateTime, int> $converterdate =
      const PlantCalendarDateConverter();
  static JsonTypeConverter2<PlantSoilFeedback, String, String>
  $convertersoilFeedback = const EnumNameConverter<PlantSoilFeedback>(
    PlantSoilFeedback.values,
  );
  static JsonTypeConverter2<PlantSoilFeedback?, String?, String?>
  $convertersoilFeedbackn = JsonTypeConverter2.asNullable(
    $convertersoilFeedback,
  );
}

class PlantCareEvent extends DataClass implements Insertable<PlantCareEvent> {
  final int id;
  final int plantId;
  final PlantEventType type;
  final DateTime date;
  final String? note;
  final PlantSoilFeedback? soilFeedback;
  const PlantCareEvent({
    required this.id,
    required this.plantId,
    required this.type,
    required this.date,
    this.note,
    this.soilFeedback,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['plant_id'] = Variable<int>(plantId);
    {
      map['type'] = Variable<String>(
        $PlantCareEventsTable.$convertertype.toSql(type),
      );
    }
    {
      map['date'] = Variable<int>(
        $PlantCareEventsTable.$converterdate.toSql(date),
      );
    }
    if (!nullToAbsent || note != null) {
      map['note'] = Variable<String>(note);
    }
    if (!nullToAbsent || soilFeedback != null) {
      map['soil_feedback'] = Variable<String>(
        $PlantCareEventsTable.$convertersoilFeedbackn.toSql(soilFeedback),
      );
    }
    return map;
  }

  PlantCareEventsCompanion toCompanion(bool nullToAbsent) {
    return PlantCareEventsCompanion(
      id: Value(id),
      plantId: Value(plantId),
      type: Value(type),
      date: Value(date),
      note: note == null && nullToAbsent ? const Value.absent() : Value(note),
      soilFeedback: soilFeedback == null && nullToAbsent
          ? const Value.absent()
          : Value(soilFeedback),
    );
  }

  factory PlantCareEvent.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PlantCareEvent(
      id: serializer.fromJson<int>(json['id']),
      plantId: serializer.fromJson<int>(json['plantId']),
      type: $PlantCareEventsTable.$convertertype.fromJson(
        serializer.fromJson<String>(json['type']),
      ),
      date: serializer.fromJson<DateTime>(json['date']),
      note: serializer.fromJson<String?>(json['note']),
      soilFeedback: $PlantCareEventsTable.$convertersoilFeedbackn.fromJson(
        serializer.fromJson<String?>(json['soilFeedback']),
      ),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'plantId': serializer.toJson<int>(plantId),
      'type': serializer.toJson<String>(
        $PlantCareEventsTable.$convertertype.toJson(type),
      ),
      'date': serializer.toJson<DateTime>(date),
      'note': serializer.toJson<String?>(note),
      'soilFeedback': serializer.toJson<String?>(
        $PlantCareEventsTable.$convertersoilFeedbackn.toJson(soilFeedback),
      ),
    };
  }

  PlantCareEvent copyWith({
    int? id,
    int? plantId,
    PlantEventType? type,
    DateTime? date,
    Value<String?> note = const Value.absent(),
    Value<PlantSoilFeedback?> soilFeedback = const Value.absent(),
  }) => PlantCareEvent(
    id: id ?? this.id,
    plantId: plantId ?? this.plantId,
    type: type ?? this.type,
    date: date ?? this.date,
    note: note.present ? note.value : this.note,
    soilFeedback: soilFeedback.present ? soilFeedback.value : this.soilFeedback,
  );
  PlantCareEvent copyWithCompanion(PlantCareEventsCompanion data) {
    return PlantCareEvent(
      id: data.id.present ? data.id.value : this.id,
      plantId: data.plantId.present ? data.plantId.value : this.plantId,
      type: data.type.present ? data.type.value : this.type,
      date: data.date.present ? data.date.value : this.date,
      note: data.note.present ? data.note.value : this.note,
      soilFeedback: data.soilFeedback.present
          ? data.soilFeedback.value
          : this.soilFeedback,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PlantCareEvent(')
          ..write('id: $id, ')
          ..write('plantId: $plantId, ')
          ..write('type: $type, ')
          ..write('date: $date, ')
          ..write('note: $note, ')
          ..write('soilFeedback: $soilFeedback')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, plantId, type, date, note, soilFeedback);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PlantCareEvent &&
          other.id == this.id &&
          other.plantId == this.plantId &&
          other.type == this.type &&
          other.date == this.date &&
          other.note == this.note &&
          other.soilFeedback == this.soilFeedback);
}

class PlantCareEventsCompanion extends UpdateCompanion<PlantCareEvent> {
  final Value<int> id;
  final Value<int> plantId;
  final Value<PlantEventType> type;
  final Value<DateTime> date;
  final Value<String?> note;
  final Value<PlantSoilFeedback?> soilFeedback;
  const PlantCareEventsCompanion({
    this.id = const Value.absent(),
    this.plantId = const Value.absent(),
    this.type = const Value.absent(),
    this.date = const Value.absent(),
    this.note = const Value.absent(),
    this.soilFeedback = const Value.absent(),
  });
  PlantCareEventsCompanion.insert({
    this.id = const Value.absent(),
    required int plantId,
    required PlantEventType type,
    required DateTime date,
    this.note = const Value.absent(),
    this.soilFeedback = const Value.absent(),
  }) : plantId = Value(plantId),
       type = Value(type),
       date = Value(date);
  static Insertable<PlantCareEvent> custom({
    Expression<int>? id,
    Expression<int>? plantId,
    Expression<String>? type,
    Expression<int>? date,
    Expression<String>? note,
    Expression<String>? soilFeedback,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (plantId != null) 'plant_id': plantId,
      if (type != null) 'type': type,
      if (date != null) 'date': date,
      if (note != null) 'note': note,
      if (soilFeedback != null) 'soil_feedback': soilFeedback,
    });
  }

  PlantCareEventsCompanion copyWith({
    Value<int>? id,
    Value<int>? plantId,
    Value<PlantEventType>? type,
    Value<DateTime>? date,
    Value<String?>? note,
    Value<PlantSoilFeedback?>? soilFeedback,
  }) {
    return PlantCareEventsCompanion(
      id: id ?? this.id,
      plantId: plantId ?? this.plantId,
      type: type ?? this.type,
      date: date ?? this.date,
      note: note ?? this.note,
      soilFeedback: soilFeedback ?? this.soilFeedback,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (plantId.present) {
      map['plant_id'] = Variable<int>(plantId.value);
    }
    if (type.present) {
      map['type'] = Variable<String>(
        $PlantCareEventsTable.$convertertype.toSql(type.value),
      );
    }
    if (date.present) {
      map['date'] = Variable<int>(
        $PlantCareEventsTable.$converterdate.toSql(date.value),
      );
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (soilFeedback.present) {
      map['soil_feedback'] = Variable<String>(
        $PlantCareEventsTable.$convertersoilFeedbackn.toSql(soilFeedback.value),
      );
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PlantCareEventsCompanion(')
          ..write('id: $id, ')
          ..write('plantId: $plantId, ')
          ..write('type: $type, ')
          ..write('date: $date, ')
          ..write('note: $note, ')
          ..write('soilFeedback: $soilFeedback')
          ..write(')'))
        .toString();
  }
}

class $PlantBarcodeMappingsTable extends PlantBarcodeMappings
    with TableInfo<$PlantBarcodeMappingsTable, PlantBarcodeMapping> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PlantBarcodeMappingsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _barcodeMeta = const VerificationMeta(
    'barcode',
  );
  @override
  late final GeneratedColumn<String> barcode = GeneratedColumn<String>(
    'barcode',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _speciesIdMeta = const VerificationMeta(
    'speciesId',
  );
  @override
  late final GeneratedColumn<String> speciesId = GeneratedColumn<String>(
    'species_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<CardFormat?, String> format =
      GeneratedColumn<String>(
        'format',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      ).withConverter<CardFormat?>(
        $PlantBarcodeMappingsTable.$converterformatn,
      );
  @override
  List<GeneratedColumn> get $columns => [barcode, speciesId, format];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'plant_barcode_mappings';
  @override
  VerificationContext validateIntegrity(
    Insertable<PlantBarcodeMapping> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('barcode')) {
      context.handle(
        _barcodeMeta,
        barcode.isAcceptableOrUnknown(data['barcode']!, _barcodeMeta),
      );
    } else if (isInserting) {
      context.missing(_barcodeMeta);
    }
    if (data.containsKey('species_id')) {
      context.handle(
        _speciesIdMeta,
        speciesId.isAcceptableOrUnknown(data['species_id']!, _speciesIdMeta),
      );
    } else if (isInserting) {
      context.missing(_speciesIdMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {barcode};
  @override
  PlantBarcodeMapping map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PlantBarcodeMapping(
      barcode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}barcode'],
      )!,
      speciesId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}species_id'],
      )!,
      format: $PlantBarcodeMappingsTable.$converterformatn.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}format'],
        ),
      ),
    );
  }

  @override
  $PlantBarcodeMappingsTable createAlias(String alias) {
    return $PlantBarcodeMappingsTable(attachedDatabase, alias);
  }

  static JsonTypeConverter2<CardFormat, String, String> $converterformat =
      const EnumNameConverter<CardFormat>(CardFormat.values);
  static JsonTypeConverter2<CardFormat?, String?, String?> $converterformatn =
      JsonTypeConverter2.asNullable($converterformat);
}

class PlantBarcodeMapping extends DataClass
    implements Insertable<PlantBarcodeMapping> {
  final String barcode;
  final String speciesId;
  final CardFormat? format;
  const PlantBarcodeMapping({
    required this.barcode,
    required this.speciesId,
    this.format,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['barcode'] = Variable<String>(barcode);
    map['species_id'] = Variable<String>(speciesId);
    if (!nullToAbsent || format != null) {
      map['format'] = Variable<String>(
        $PlantBarcodeMappingsTable.$converterformatn.toSql(format),
      );
    }
    return map;
  }

  PlantBarcodeMappingsCompanion toCompanion(bool nullToAbsent) {
    return PlantBarcodeMappingsCompanion(
      barcode: Value(barcode),
      speciesId: Value(speciesId),
      format: format == null && nullToAbsent
          ? const Value.absent()
          : Value(format),
    );
  }

  factory PlantBarcodeMapping.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PlantBarcodeMapping(
      barcode: serializer.fromJson<String>(json['barcode']),
      speciesId: serializer.fromJson<String>(json['speciesId']),
      format: $PlantBarcodeMappingsTable.$converterformatn.fromJson(
        serializer.fromJson<String?>(json['format']),
      ),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'barcode': serializer.toJson<String>(barcode),
      'speciesId': serializer.toJson<String>(speciesId),
      'format': serializer.toJson<String?>(
        $PlantBarcodeMappingsTable.$converterformatn.toJson(format),
      ),
    };
  }

  PlantBarcodeMapping copyWith({
    String? barcode,
    String? speciesId,
    Value<CardFormat?> format = const Value.absent(),
  }) => PlantBarcodeMapping(
    barcode: barcode ?? this.barcode,
    speciesId: speciesId ?? this.speciesId,
    format: format.present ? format.value : this.format,
  );
  PlantBarcodeMapping copyWithCompanion(PlantBarcodeMappingsCompanion data) {
    return PlantBarcodeMapping(
      barcode: data.barcode.present ? data.barcode.value : this.barcode,
      speciesId: data.speciesId.present ? data.speciesId.value : this.speciesId,
      format: data.format.present ? data.format.value : this.format,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PlantBarcodeMapping(')
          ..write('barcode: $barcode, ')
          ..write('speciesId: $speciesId, ')
          ..write('format: $format')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(barcode, speciesId, format);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PlantBarcodeMapping &&
          other.barcode == this.barcode &&
          other.speciesId == this.speciesId &&
          other.format == this.format);
}

class PlantBarcodeMappingsCompanion
    extends UpdateCompanion<PlantBarcodeMapping> {
  final Value<String> barcode;
  final Value<String> speciesId;
  final Value<CardFormat?> format;
  final Value<int> rowid;
  const PlantBarcodeMappingsCompanion({
    this.barcode = const Value.absent(),
    this.speciesId = const Value.absent(),
    this.format = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PlantBarcodeMappingsCompanion.insert({
    required String barcode,
    required String speciesId,
    this.format = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : barcode = Value(barcode),
       speciesId = Value(speciesId);
  static Insertable<PlantBarcodeMapping> custom({
    Expression<String>? barcode,
    Expression<String>? speciesId,
    Expression<String>? format,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (barcode != null) 'barcode': barcode,
      if (speciesId != null) 'species_id': speciesId,
      if (format != null) 'format': format,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PlantBarcodeMappingsCompanion copyWith({
    Value<String>? barcode,
    Value<String>? speciesId,
    Value<CardFormat?>? format,
    Value<int>? rowid,
  }) {
    return PlantBarcodeMappingsCompanion(
      barcode: barcode ?? this.barcode,
      speciesId: speciesId ?? this.speciesId,
      format: format ?? this.format,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (barcode.present) {
      map['barcode'] = Variable<String>(barcode.value);
    }
    if (speciesId.present) {
      map['species_id'] = Variable<String>(speciesId.value);
    }
    if (format.present) {
      map['format'] = Variable<String>(
        $PlantBarcodeMappingsTable.$converterformatn.toSql(format.value),
      );
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PlantBarcodeMappingsCompanion(')
          ..write('barcode: $barcode, ')
          ..write('speciesId: $speciesId, ')
          ..write('format: $format, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$PlantCareDatabase extends GeneratedDatabase {
  _$PlantCareDatabase(QueryExecutor e) : super(e);
  $PlantCareDatabaseManager get managers => $PlantCareDatabaseManager(this);
  late final $PlantCarePlantsTable plantCarePlants = $PlantCarePlantsTable(
    this,
  );
  late final $PlantCareEventsTable plantCareEvents = $PlantCareEventsTable(
    this,
  );
  late final $PlantBarcodeMappingsTable plantBarcodeMappings =
      $PlantBarcodeMappingsTable(this);
  late final Index plantCareEventTimeline = Index(
    'plant_care_event_timeline',
    'CREATE INDEX plant_care_event_timeline ON plant_care_events (plant_id, date)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    plantCarePlants,
    plantCareEvents,
    plantBarcodeMappings,
    plantCareEventTimeline,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'plant_care_plants',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('plant_care_events', kind: UpdateKind.delete)],
    ),
  ]);
}

typedef $$PlantCarePlantsTableCreateCompanionBuilder =
    PlantCarePlantsCompanion Function({
      Value<int> id,
      required String nickname,
      required String speciesId,
      Value<String?> barcode,
      required PlantLocation location,
      required PlantPotSize potSize,
      required DateTime acquiredOn,
      Value<int> adjustment,
      Value<String?> photoPath,
    });
typedef $$PlantCarePlantsTableUpdateCompanionBuilder =
    PlantCarePlantsCompanion Function({
      Value<int> id,
      Value<String> nickname,
      Value<String> speciesId,
      Value<String?> barcode,
      Value<PlantLocation> location,
      Value<PlantPotSize> potSize,
      Value<DateTime> acquiredOn,
      Value<int> adjustment,
      Value<String?> photoPath,
    });

final class $$PlantCarePlantsTableReferences
    extends
        BaseReferences<
          _$PlantCareDatabase,
          $PlantCarePlantsTable,
          PlantCarePlant
        > {
  $$PlantCarePlantsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static MultiTypedResultKey<$PlantCareEventsTable, List<PlantCareEvent>>
  _plantCareEventsRefsTable(_$PlantCareDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.plantCareEvents,
        aliasName: 'plant_care_plants__id__plant_care_events__plant_id',
      );

  $$PlantCareEventsTableProcessedTableManager get plantCareEventsRefs {
    final manager = $$PlantCareEventsTableTableManager(
      $_db,
      $_db.plantCareEvents,
    ).filter((f) => f.plantId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _plantCareEventsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$PlantCarePlantsTableFilterComposer
    extends Composer<_$PlantCareDatabase, $PlantCarePlantsTable> {
  $$PlantCarePlantsTableFilterComposer({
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

  ColumnFilters<String> get nickname => $composableBuilder(
    column: $table.nickname,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get speciesId => $composableBuilder(
    column: $table.speciesId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get barcode => $composableBuilder(
    column: $table.barcode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<PlantLocation, PlantLocation, String>
  get location => $composableBuilder(
    column: $table.location,
    builder: (column) => ColumnWithTypeConverterFilters(column),
  );

  ColumnWithTypeConverterFilters<PlantPotSize, PlantPotSize, String>
  get potSize => $composableBuilder(
    column: $table.potSize,
    builder: (column) => ColumnWithTypeConverterFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get acquiredOn =>
      $composableBuilder(
        column: $table.acquiredOn,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnFilters<int> get adjustment => $composableBuilder(
    column: $table.adjustment,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get photoPath => $composableBuilder(
    column: $table.photoPath,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> plantCareEventsRefs(
    Expression<bool> Function($$PlantCareEventsTableFilterComposer f) f,
  ) {
    final $$PlantCareEventsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.plantCareEvents,
      getReferencedColumn: (t) => t.plantId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PlantCareEventsTableFilterComposer(
            $db: $db,
            $table: $db.plantCareEvents,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$PlantCarePlantsTableOrderingComposer
    extends Composer<_$PlantCareDatabase, $PlantCarePlantsTable> {
  $$PlantCarePlantsTableOrderingComposer({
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

  ColumnOrderings<String> get nickname => $composableBuilder(
    column: $table.nickname,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get speciesId => $composableBuilder(
    column: $table.speciesId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get barcode => $composableBuilder(
    column: $table.barcode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get location => $composableBuilder(
    column: $table.location,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get potSize => $composableBuilder(
    column: $table.potSize,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get acquiredOn => $composableBuilder(
    column: $table.acquiredOn,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get adjustment => $composableBuilder(
    column: $table.adjustment,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get photoPath => $composableBuilder(
    column: $table.photoPath,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PlantCarePlantsTableAnnotationComposer
    extends Composer<_$PlantCareDatabase, $PlantCarePlantsTable> {
  $$PlantCarePlantsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get nickname =>
      $composableBuilder(column: $table.nickname, builder: (column) => column);

  GeneratedColumn<String> get speciesId =>
      $composableBuilder(column: $table.speciesId, builder: (column) => column);

  GeneratedColumn<String> get barcode =>
      $composableBuilder(column: $table.barcode, builder: (column) => column);

  GeneratedColumnWithTypeConverter<PlantLocation, String> get location =>
      $composableBuilder(column: $table.location, builder: (column) => column);

  GeneratedColumnWithTypeConverter<PlantPotSize, String> get potSize =>
      $composableBuilder(column: $table.potSize, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get acquiredOn =>
      $composableBuilder(
        column: $table.acquiredOn,
        builder: (column) => column,
      );

  GeneratedColumn<int> get adjustment => $composableBuilder(
    column: $table.adjustment,
    builder: (column) => column,
  );

  GeneratedColumn<String> get photoPath =>
      $composableBuilder(column: $table.photoPath, builder: (column) => column);

  Expression<T> plantCareEventsRefs<T extends Object>(
    Expression<T> Function($$PlantCareEventsTableAnnotationComposer a) f,
  ) {
    final $$PlantCareEventsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.plantCareEvents,
      getReferencedColumn: (t) => t.plantId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PlantCareEventsTableAnnotationComposer(
            $db: $db,
            $table: $db.plantCareEvents,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$PlantCarePlantsTableTableManager
    extends
        RootTableManager<
          _$PlantCareDatabase,
          $PlantCarePlantsTable,
          PlantCarePlant,
          $$PlantCarePlantsTableFilterComposer,
          $$PlantCarePlantsTableOrderingComposer,
          $$PlantCarePlantsTableAnnotationComposer,
          $$PlantCarePlantsTableCreateCompanionBuilder,
          $$PlantCarePlantsTableUpdateCompanionBuilder,
          (PlantCarePlant, $$PlantCarePlantsTableReferences),
          PlantCarePlant,
          PrefetchHooks Function({bool plantCareEventsRefs})
        > {
  $$PlantCarePlantsTableTableManager(
    _$PlantCareDatabase db,
    $PlantCarePlantsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PlantCarePlantsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PlantCarePlantsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PlantCarePlantsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> nickname = const Value.absent(),
                Value<String> speciesId = const Value.absent(),
                Value<String?> barcode = const Value.absent(),
                Value<PlantLocation> location = const Value.absent(),
                Value<PlantPotSize> potSize = const Value.absent(),
                Value<DateTime> acquiredOn = const Value.absent(),
                Value<int> adjustment = const Value.absent(),
                Value<String?> photoPath = const Value.absent(),
              }) => PlantCarePlantsCompanion(
                id: id,
                nickname: nickname,
                speciesId: speciesId,
                barcode: barcode,
                location: location,
                potSize: potSize,
                acquiredOn: acquiredOn,
                adjustment: adjustment,
                photoPath: photoPath,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String nickname,
                required String speciesId,
                Value<String?> barcode = const Value.absent(),
                required PlantLocation location,
                required PlantPotSize potSize,
                required DateTime acquiredOn,
                Value<int> adjustment = const Value.absent(),
                Value<String?> photoPath = const Value.absent(),
              }) => PlantCarePlantsCompanion.insert(
                id: id,
                nickname: nickname,
                speciesId: speciesId,
                barcode: barcode,
                location: location,
                potSize: potSize,
                acquiredOn: acquiredOn,
                adjustment: adjustment,
                photoPath: photoPath,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable(table),
                  $$PlantCarePlantsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({plantCareEventsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (plantCareEventsRefs) db.plantCareEvents,
              ],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (plantCareEventsRefs)
                    await $_getPrefetchedData<
                      PlantCarePlant,
                      $PlantCarePlantsTable,
                      PlantCareEvent
                    >(
                      currentTable: table,
                      referencedTable: $$PlantCarePlantsTableReferences
                          ._plantCareEventsRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$PlantCarePlantsTableReferences(
                            db,
                            table,
                            p0,
                          ).plantCareEventsRefs,
                      referencedItemsForCurrentItem: (item, referencedItems) =>
                          referencedItems.where((e) => e.plantId == item.id),
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$PlantCarePlantsTableProcessedTableManager =
    ProcessedTableManager<
      _$PlantCareDatabase,
      $PlantCarePlantsTable,
      PlantCarePlant,
      $$PlantCarePlantsTableFilterComposer,
      $$PlantCarePlantsTableOrderingComposer,
      $$PlantCarePlantsTableAnnotationComposer,
      $$PlantCarePlantsTableCreateCompanionBuilder,
      $$PlantCarePlantsTableUpdateCompanionBuilder,
      (PlantCarePlant, $$PlantCarePlantsTableReferences),
      PlantCarePlant,
      PrefetchHooks Function({bool plantCareEventsRefs})
    >;
typedef $$PlantCareEventsTableCreateCompanionBuilder =
    PlantCareEventsCompanion Function({
      Value<int> id,
      required int plantId,
      required PlantEventType type,
      required DateTime date,
      Value<String?> note,
      Value<PlantSoilFeedback?> soilFeedback,
    });
typedef $$PlantCareEventsTableUpdateCompanionBuilder =
    PlantCareEventsCompanion Function({
      Value<int> id,
      Value<int> plantId,
      Value<PlantEventType> type,
      Value<DateTime> date,
      Value<String?> note,
      Value<PlantSoilFeedback?> soilFeedback,
    });

final class $$PlantCareEventsTableReferences
    extends
        BaseReferences<
          _$PlantCareDatabase,
          $PlantCareEventsTable,
          PlantCareEvent
        > {
  $$PlantCareEventsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $PlantCarePlantsTable _plantIdTable(_$PlantCareDatabase db) => db
      .plantCarePlants
      .createAlias('plant_care_events__plant_id__plant_care_plants__id');

  $$PlantCarePlantsTableProcessedTableManager get plantId {
    final $_column = $_itemColumn<int>('plant_id')!;

    final manager = $$PlantCarePlantsTableTableManager(
      $_db,
      $_db.plantCarePlants,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_plantIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$PlantCareEventsTableFilterComposer
    extends Composer<_$PlantCareDatabase, $PlantCareEventsTable> {
  $$PlantCareEventsTableFilterComposer({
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

  ColumnWithTypeConverterFilters<PlantEventType, PlantEventType, String>
  get type => $composableBuilder(
    column: $table.type,
    builder: (column) => ColumnWithTypeConverterFilters(column),
  );

  ColumnWithTypeConverterFilters<DateTime, DateTime, int> get date =>
      $composableBuilder(
        column: $table.date,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnFilters<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<PlantSoilFeedback?, PlantSoilFeedback, String>
  get soilFeedback => $composableBuilder(
    column: $table.soilFeedback,
    builder: (column) => ColumnWithTypeConverterFilters(column),
  );

  $$PlantCarePlantsTableFilterComposer get plantId {
    final $$PlantCarePlantsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.plantId,
      referencedTable: $db.plantCarePlants,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PlantCarePlantsTableFilterComposer(
            $db: $db,
            $table: $db.plantCarePlants,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PlantCareEventsTableOrderingComposer
    extends Composer<_$PlantCareDatabase, $PlantCareEventsTable> {
  $$PlantCareEventsTableOrderingComposer({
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

  ColumnOrderings<String> get type => $composableBuilder(
    column: $table.type,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get date => $composableBuilder(
    column: $table.date,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get soilFeedback => $composableBuilder(
    column: $table.soilFeedback,
    builder: (column) => ColumnOrderings(column),
  );

  $$PlantCarePlantsTableOrderingComposer get plantId {
    final $$PlantCarePlantsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.plantId,
      referencedTable: $db.plantCarePlants,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PlantCarePlantsTableOrderingComposer(
            $db: $db,
            $table: $db.plantCarePlants,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PlantCareEventsTableAnnotationComposer
    extends Composer<_$PlantCareDatabase, $PlantCareEventsTable> {
  $$PlantCareEventsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumnWithTypeConverter<PlantEventType, String> get type =>
      $composableBuilder(column: $table.type, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, int> get date =>
      $composableBuilder(column: $table.date, builder: (column) => column);

  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  GeneratedColumnWithTypeConverter<PlantSoilFeedback?, String>
  get soilFeedback => $composableBuilder(
    column: $table.soilFeedback,
    builder: (column) => column,
  );

  $$PlantCarePlantsTableAnnotationComposer get plantId {
    final $$PlantCarePlantsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.plantId,
      referencedTable: $db.plantCarePlants,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PlantCarePlantsTableAnnotationComposer(
            $db: $db,
            $table: $db.plantCarePlants,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PlantCareEventsTableTableManager
    extends
        RootTableManager<
          _$PlantCareDatabase,
          $PlantCareEventsTable,
          PlantCareEvent,
          $$PlantCareEventsTableFilterComposer,
          $$PlantCareEventsTableOrderingComposer,
          $$PlantCareEventsTableAnnotationComposer,
          $$PlantCareEventsTableCreateCompanionBuilder,
          $$PlantCareEventsTableUpdateCompanionBuilder,
          (PlantCareEvent, $$PlantCareEventsTableReferences),
          PlantCareEvent,
          PrefetchHooks Function({bool plantId})
        > {
  $$PlantCareEventsTableTableManager(
    _$PlantCareDatabase db,
    $PlantCareEventsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PlantCareEventsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PlantCareEventsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PlantCareEventsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> plantId = const Value.absent(),
                Value<PlantEventType> type = const Value.absent(),
                Value<DateTime> date = const Value.absent(),
                Value<String?> note = const Value.absent(),
                Value<PlantSoilFeedback?> soilFeedback = const Value.absent(),
              }) => PlantCareEventsCompanion(
                id: id,
                plantId: plantId,
                type: type,
                date: date,
                note: note,
                soilFeedback: soilFeedback,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int plantId,
                required PlantEventType type,
                required DateTime date,
                Value<String?> note = const Value.absent(),
                Value<PlantSoilFeedback?> soilFeedback = const Value.absent(),
              }) => PlantCareEventsCompanion.insert(
                id: id,
                plantId: plantId,
                type: type,
                date: date,
                note: note,
                soilFeedback: soilFeedback,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable(table),
                  $$PlantCareEventsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({plantId = false}) {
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
                    if (plantId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.plantId,
                                referencedTable:
                                    $$PlantCareEventsTableReferences
                                        ._plantIdTable(db),
                                referencedColumn:
                                    $$PlantCareEventsTableReferences
                                        ._plantIdTable(db)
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

typedef $$PlantCareEventsTableProcessedTableManager =
    ProcessedTableManager<
      _$PlantCareDatabase,
      $PlantCareEventsTable,
      PlantCareEvent,
      $$PlantCareEventsTableFilterComposer,
      $$PlantCareEventsTableOrderingComposer,
      $$PlantCareEventsTableAnnotationComposer,
      $$PlantCareEventsTableCreateCompanionBuilder,
      $$PlantCareEventsTableUpdateCompanionBuilder,
      (PlantCareEvent, $$PlantCareEventsTableReferences),
      PlantCareEvent,
      PrefetchHooks Function({bool plantId})
    >;
typedef $$PlantBarcodeMappingsTableCreateCompanionBuilder =
    PlantBarcodeMappingsCompanion Function({
      required String barcode,
      required String speciesId,
      Value<CardFormat?> format,
      Value<int> rowid,
    });
typedef $$PlantBarcodeMappingsTableUpdateCompanionBuilder =
    PlantBarcodeMappingsCompanion Function({
      Value<String> barcode,
      Value<String> speciesId,
      Value<CardFormat?> format,
      Value<int> rowid,
    });

class $$PlantBarcodeMappingsTableFilterComposer
    extends Composer<_$PlantCareDatabase, $PlantBarcodeMappingsTable> {
  $$PlantBarcodeMappingsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get barcode => $composableBuilder(
    column: $table.barcode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get speciesId => $composableBuilder(
    column: $table.speciesId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<CardFormat?, CardFormat, String> get format =>
      $composableBuilder(
        column: $table.format,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );
}

class $$PlantBarcodeMappingsTableOrderingComposer
    extends Composer<_$PlantCareDatabase, $PlantBarcodeMappingsTable> {
  $$PlantBarcodeMappingsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get barcode => $composableBuilder(
    column: $table.barcode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get speciesId => $composableBuilder(
    column: $table.speciesId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get format => $composableBuilder(
    column: $table.format,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PlantBarcodeMappingsTableAnnotationComposer
    extends Composer<_$PlantCareDatabase, $PlantBarcodeMappingsTable> {
  $$PlantBarcodeMappingsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get barcode =>
      $composableBuilder(column: $table.barcode, builder: (column) => column);

  GeneratedColumn<String> get speciesId =>
      $composableBuilder(column: $table.speciesId, builder: (column) => column);

  GeneratedColumnWithTypeConverter<CardFormat?, String> get format =>
      $composableBuilder(column: $table.format, builder: (column) => column);
}

class $$PlantBarcodeMappingsTableTableManager
    extends
        RootTableManager<
          _$PlantCareDatabase,
          $PlantBarcodeMappingsTable,
          PlantBarcodeMapping,
          $$PlantBarcodeMappingsTableFilterComposer,
          $$PlantBarcodeMappingsTableOrderingComposer,
          $$PlantBarcodeMappingsTableAnnotationComposer,
          $$PlantBarcodeMappingsTableCreateCompanionBuilder,
          $$PlantBarcodeMappingsTableUpdateCompanionBuilder,
          (
            PlantBarcodeMapping,
            BaseReferences<
              _$PlantCareDatabase,
              $PlantBarcodeMappingsTable,
              PlantBarcodeMapping
            >,
          ),
          PlantBarcodeMapping,
          PrefetchHooks Function()
        > {
  $$PlantBarcodeMappingsTableTableManager(
    _$PlantCareDatabase db,
    $PlantBarcodeMappingsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PlantBarcodeMappingsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PlantBarcodeMappingsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$PlantBarcodeMappingsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> barcode = const Value.absent(),
                Value<String> speciesId = const Value.absent(),
                Value<CardFormat?> format = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PlantBarcodeMappingsCompanion(
                barcode: barcode,
                speciesId: speciesId,
                format: format,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String barcode,
                required String speciesId,
                Value<CardFormat?> format = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PlantBarcodeMappingsCompanion.insert(
                barcode: barcode,
                speciesId: speciesId,
                format: format,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PlantBarcodeMappingsTableProcessedTableManager =
    ProcessedTableManager<
      _$PlantCareDatabase,
      $PlantBarcodeMappingsTable,
      PlantBarcodeMapping,
      $$PlantBarcodeMappingsTableFilterComposer,
      $$PlantBarcodeMappingsTableOrderingComposer,
      $$PlantBarcodeMappingsTableAnnotationComposer,
      $$PlantBarcodeMappingsTableCreateCompanionBuilder,
      $$PlantBarcodeMappingsTableUpdateCompanionBuilder,
      (
        PlantBarcodeMapping,
        BaseReferences<
          _$PlantCareDatabase,
          $PlantBarcodeMappingsTable,
          PlantBarcodeMapping
        >,
      ),
      PlantBarcodeMapping,
      PrefetchHooks Function()
    >;

class $PlantCareDatabaseManager {
  final _$PlantCareDatabase _db;
  $PlantCareDatabaseManager(this._db);
  $$PlantCarePlantsTableTableManager get plantCarePlants =>
      $$PlantCarePlantsTableTableManager(_db, _db.plantCarePlants);
  $$PlantCareEventsTableTableManager get plantCareEvents =>
      $$PlantCareEventsTableTableManager(_db, _db.plantCareEvents);
  $$PlantBarcodeMappingsTableTableManager get plantBarcodeMappings =>
      $$PlantBarcodeMappingsTableTableManager(_db, _db.plantBarcodeMappings);
}
