// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'ai_usage_database.dart';

// ignore_for_file: type=lint
class $AiUsageTurnsTable extends AiUsageTurns
    with TableInfo<$AiUsageTurnsTable, AiUsageTurn> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AiUsageTurnsTable(this.attachedDatabase, [this._alias]);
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
  static const VerificationMeta _sessionIdMeta = const VerificationMeta(
    'sessionId',
  );
  @override
  late final GeneratedColumn<String> sessionId = GeneratedColumn<String>(
    'session_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _timestampMeta = const VerificationMeta(
    'timestamp',
  );
  @override
  late final GeneratedColumn<DateTime> timestamp = GeneratedColumn<DateTime>(
    'timestamp',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _modelMeta = const VerificationMeta('model');
  @override
  late final GeneratedColumn<String> model = GeneratedColumn<String>(
    'model',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _inputTokensMeta = const VerificationMeta(
    'inputTokens',
  );
  @override
  late final GeneratedColumn<int> inputTokens = GeneratedColumn<int>(
    'input_tokens',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _outputTokensMeta = const VerificationMeta(
    'outputTokens',
  );
  @override
  late final GeneratedColumn<int> outputTokens = GeneratedColumn<int>(
    'output_tokens',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _cacheReadTokensMeta = const VerificationMeta(
    'cacheReadTokens',
  );
  @override
  late final GeneratedColumn<int> cacheReadTokens = GeneratedColumn<int>(
    'cache_read_tokens',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _cacheCreationTokensMeta =
      const VerificationMeta('cacheCreationTokens');
  @override
  late final GeneratedColumn<int> cacheCreationTokens = GeneratedColumn<int>(
    'cache_creation_tokens',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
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
  static const VerificationMeta _projectMeta = const VerificationMeta(
    'project',
  );
  @override
  late final GeneratedColumn<String> project = GeneratedColumn<String>(
    'project',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  late final GeneratedColumnWithTypeConverter<AiUsageSource, String> source =
      GeneratedColumn<String>(
        'source',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      ).withConverter<AiUsageSource>($AiUsageTurnsTable.$convertersource);
  @override
  late final GeneratedColumnWithTypeConverter<AiEffort?, String> effort =
      GeneratedColumn<String>(
        'effort',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      ).withConverter<AiEffort?>($AiUsageTurnsTable.$convertereffortn);
  static const VerificationMeta _reportedCostMeta = const VerificationMeta(
    'reportedCost',
  );
  @override
  late final GeneratedColumn<double> reportedCost = GeneratedColumn<double>(
    'reported_cost',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _deviceIdMeta = const VerificationMeta(
    'deviceId',
  );
  @override
  late final GeneratedColumn<String> deviceId = GeneratedColumn<String>(
    'device_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _servingProviderMeta = const VerificationMeta(
    'servingProvider',
  );
  @override
  late final GeneratedColumn<String> servingProvider = GeneratedColumn<String>(
    'serving_provider',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    sessionId,
    timestamp,
    model,
    inputTokens,
    outputTokens,
    cacheReadTokens,
    cacheCreationTokens,
    messageId,
    project,
    source,
    effort,
    reportedCost,
    deviceId,
    servingProvider,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'ai_usage_turns';
  @override
  VerificationContext validateIntegrity(
    Insertable<AiUsageTurn> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('session_id')) {
      context.handle(
        _sessionIdMeta,
        sessionId.isAcceptableOrUnknown(data['session_id']!, _sessionIdMeta),
      );
    } else if (isInserting) {
      context.missing(_sessionIdMeta);
    }
    if (data.containsKey('timestamp')) {
      context.handle(
        _timestampMeta,
        timestamp.isAcceptableOrUnknown(data['timestamp']!, _timestampMeta),
      );
    } else if (isInserting) {
      context.missing(_timestampMeta);
    }
    if (data.containsKey('model')) {
      context.handle(
        _modelMeta,
        model.isAcceptableOrUnknown(data['model']!, _modelMeta),
      );
    } else if (isInserting) {
      context.missing(_modelMeta);
    }
    if (data.containsKey('input_tokens')) {
      context.handle(
        _inputTokensMeta,
        inputTokens.isAcceptableOrUnknown(
          data['input_tokens']!,
          _inputTokensMeta,
        ),
      );
    }
    if (data.containsKey('output_tokens')) {
      context.handle(
        _outputTokensMeta,
        outputTokens.isAcceptableOrUnknown(
          data['output_tokens']!,
          _outputTokensMeta,
        ),
      );
    }
    if (data.containsKey('cache_read_tokens')) {
      context.handle(
        _cacheReadTokensMeta,
        cacheReadTokens.isAcceptableOrUnknown(
          data['cache_read_tokens']!,
          _cacheReadTokensMeta,
        ),
      );
    }
    if (data.containsKey('cache_creation_tokens')) {
      context.handle(
        _cacheCreationTokensMeta,
        cacheCreationTokens.isAcceptableOrUnknown(
          data['cache_creation_tokens']!,
          _cacheCreationTokensMeta,
        ),
      );
    }
    if (data.containsKey('message_id')) {
      context.handle(
        _messageIdMeta,
        messageId.isAcceptableOrUnknown(data['message_id']!, _messageIdMeta),
      );
    }
    if (data.containsKey('project')) {
      context.handle(
        _projectMeta,
        project.isAcceptableOrUnknown(data['project']!, _projectMeta),
      );
    }
    if (data.containsKey('reported_cost')) {
      context.handle(
        _reportedCostMeta,
        reportedCost.isAcceptableOrUnknown(
          data['reported_cost']!,
          _reportedCostMeta,
        ),
      );
    }
    if (data.containsKey('device_id')) {
      context.handle(
        _deviceIdMeta,
        deviceId.isAcceptableOrUnknown(data['device_id']!, _deviceIdMeta),
      );
    }
    if (data.containsKey('serving_provider')) {
      context.handle(
        _servingProviderMeta,
        servingProvider.isAcceptableOrUnknown(
          data['serving_provider']!,
          _servingProviderMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AiUsageTurn map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AiUsageTurn(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      sessionId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}session_id'],
      )!,
      timestamp: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}timestamp'],
      )!,
      model: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}model'],
      )!,
      inputTokens: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}input_tokens'],
      )!,
      outputTokens: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}output_tokens'],
      )!,
      cacheReadTokens: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}cache_read_tokens'],
      )!,
      cacheCreationTokens: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}cache_creation_tokens'],
      )!,
      messageId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}message_id'],
      ),
      project: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}project'],
      ),
      source: $AiUsageTurnsTable.$convertersource.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}source'],
        )!,
      ),
      effort: $AiUsageTurnsTable.$convertereffortn.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}effort'],
        ),
      ),
      reportedCost: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}reported_cost'],
      ),
      deviceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}device_id'],
      ),
      servingProvider: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}serving_provider'],
      ),
    );
  }

  @override
  $AiUsageTurnsTable createAlias(String alias) {
    return $AiUsageTurnsTable(attachedDatabase, alias);
  }

  static JsonTypeConverter2<AiUsageSource, String, String> $convertersource =
      const EnumNameConverter<AiUsageSource>(AiUsageSource.values);
  static JsonTypeConverter2<AiEffort, String, String> $convertereffort =
      const EnumNameConverter<AiEffort>(AiEffort.values);
  static JsonTypeConverter2<AiEffort?, String?, String?> $convertereffortn =
      JsonTypeConverter2.asNullable($convertereffort);
}

class AiUsageTurn extends DataClass implements Insertable<AiUsageTurn> {
  final int id;
  final String sessionId;
  final DateTime timestamp;
  final String model;
  final int inputTokens;
  final int outputTokens;
  final int cacheReadTokens;
  final int cacheCreationTokens;
  final String? messageId;
  final String? project;
  final AiUsageSource source;
  final AiEffort? effort;
  final double? reportedCost;
  final String? deviceId;
  final String? servingProvider;
  const AiUsageTurn({
    required this.id,
    required this.sessionId,
    required this.timestamp,
    required this.model,
    required this.inputTokens,
    required this.outputTokens,
    required this.cacheReadTokens,
    required this.cacheCreationTokens,
    this.messageId,
    this.project,
    required this.source,
    this.effort,
    this.reportedCost,
    this.deviceId,
    this.servingProvider,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['session_id'] = Variable<String>(sessionId);
    map['timestamp'] = Variable<DateTime>(timestamp);
    map['model'] = Variable<String>(model);
    map['input_tokens'] = Variable<int>(inputTokens);
    map['output_tokens'] = Variable<int>(outputTokens);
    map['cache_read_tokens'] = Variable<int>(cacheReadTokens);
    map['cache_creation_tokens'] = Variable<int>(cacheCreationTokens);
    if (!nullToAbsent || messageId != null) {
      map['message_id'] = Variable<String>(messageId);
    }
    if (!nullToAbsent || project != null) {
      map['project'] = Variable<String>(project);
    }
    {
      map['source'] = Variable<String>(
        $AiUsageTurnsTable.$convertersource.toSql(source),
      );
    }
    if (!nullToAbsent || effort != null) {
      map['effort'] = Variable<String>(
        $AiUsageTurnsTable.$convertereffortn.toSql(effort),
      );
    }
    if (!nullToAbsent || reportedCost != null) {
      map['reported_cost'] = Variable<double>(reportedCost);
    }
    if (!nullToAbsent || deviceId != null) {
      map['device_id'] = Variable<String>(deviceId);
    }
    if (!nullToAbsent || servingProvider != null) {
      map['serving_provider'] = Variable<String>(servingProvider);
    }
    return map;
  }

  AiUsageTurnsCompanion toCompanion(bool nullToAbsent) {
    return AiUsageTurnsCompanion(
      id: Value(id),
      sessionId: Value(sessionId),
      timestamp: Value(timestamp),
      model: Value(model),
      inputTokens: Value(inputTokens),
      outputTokens: Value(outputTokens),
      cacheReadTokens: Value(cacheReadTokens),
      cacheCreationTokens: Value(cacheCreationTokens),
      messageId: messageId == null && nullToAbsent
          ? const Value.absent()
          : Value(messageId),
      project: project == null && nullToAbsent
          ? const Value.absent()
          : Value(project),
      source: Value(source),
      effort: effort == null && nullToAbsent
          ? const Value.absent()
          : Value(effort),
      reportedCost: reportedCost == null && nullToAbsent
          ? const Value.absent()
          : Value(reportedCost),
      deviceId: deviceId == null && nullToAbsent
          ? const Value.absent()
          : Value(deviceId),
      servingProvider: servingProvider == null && nullToAbsent
          ? const Value.absent()
          : Value(servingProvider),
    );
  }

  factory AiUsageTurn.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AiUsageTurn(
      id: serializer.fromJson<int>(json['id']),
      sessionId: serializer.fromJson<String>(json['sessionId']),
      timestamp: serializer.fromJson<DateTime>(json['timestamp']),
      model: serializer.fromJson<String>(json['model']),
      inputTokens: serializer.fromJson<int>(json['inputTokens']),
      outputTokens: serializer.fromJson<int>(json['outputTokens']),
      cacheReadTokens: serializer.fromJson<int>(json['cacheReadTokens']),
      cacheCreationTokens: serializer.fromJson<int>(
        json['cacheCreationTokens'],
      ),
      messageId: serializer.fromJson<String?>(json['messageId']),
      project: serializer.fromJson<String?>(json['project']),
      source: $AiUsageTurnsTable.$convertersource.fromJson(
        serializer.fromJson<String>(json['source']),
      ),
      effort: $AiUsageTurnsTable.$convertereffortn.fromJson(
        serializer.fromJson<String?>(json['effort']),
      ),
      reportedCost: serializer.fromJson<double?>(json['reportedCost']),
      deviceId: serializer.fromJson<String?>(json['deviceId']),
      servingProvider: serializer.fromJson<String?>(json['servingProvider']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'sessionId': serializer.toJson<String>(sessionId),
      'timestamp': serializer.toJson<DateTime>(timestamp),
      'model': serializer.toJson<String>(model),
      'inputTokens': serializer.toJson<int>(inputTokens),
      'outputTokens': serializer.toJson<int>(outputTokens),
      'cacheReadTokens': serializer.toJson<int>(cacheReadTokens),
      'cacheCreationTokens': serializer.toJson<int>(cacheCreationTokens),
      'messageId': serializer.toJson<String?>(messageId),
      'project': serializer.toJson<String?>(project),
      'source': serializer.toJson<String>(
        $AiUsageTurnsTable.$convertersource.toJson(source),
      ),
      'effort': serializer.toJson<String?>(
        $AiUsageTurnsTable.$convertereffortn.toJson(effort),
      ),
      'reportedCost': serializer.toJson<double?>(reportedCost),
      'deviceId': serializer.toJson<String?>(deviceId),
      'servingProvider': serializer.toJson<String?>(servingProvider),
    };
  }

  AiUsageTurn copyWith({
    int? id,
    String? sessionId,
    DateTime? timestamp,
    String? model,
    int? inputTokens,
    int? outputTokens,
    int? cacheReadTokens,
    int? cacheCreationTokens,
    Value<String?> messageId = const Value.absent(),
    Value<String?> project = const Value.absent(),
    AiUsageSource? source,
    Value<AiEffort?> effort = const Value.absent(),
    Value<double?> reportedCost = const Value.absent(),
    Value<String?> deviceId = const Value.absent(),
    Value<String?> servingProvider = const Value.absent(),
  }) => AiUsageTurn(
    id: id ?? this.id,
    sessionId: sessionId ?? this.sessionId,
    timestamp: timestamp ?? this.timestamp,
    model: model ?? this.model,
    inputTokens: inputTokens ?? this.inputTokens,
    outputTokens: outputTokens ?? this.outputTokens,
    cacheReadTokens: cacheReadTokens ?? this.cacheReadTokens,
    cacheCreationTokens: cacheCreationTokens ?? this.cacheCreationTokens,
    messageId: messageId.present ? messageId.value : this.messageId,
    project: project.present ? project.value : this.project,
    source: source ?? this.source,
    effort: effort.present ? effort.value : this.effort,
    reportedCost: reportedCost.present ? reportedCost.value : this.reportedCost,
    deviceId: deviceId.present ? deviceId.value : this.deviceId,
    servingProvider: servingProvider.present
        ? servingProvider.value
        : this.servingProvider,
  );
  AiUsageTurn copyWithCompanion(AiUsageTurnsCompanion data) {
    return AiUsageTurn(
      id: data.id.present ? data.id.value : this.id,
      sessionId: data.sessionId.present ? data.sessionId.value : this.sessionId,
      timestamp: data.timestamp.present ? data.timestamp.value : this.timestamp,
      model: data.model.present ? data.model.value : this.model,
      inputTokens: data.inputTokens.present
          ? data.inputTokens.value
          : this.inputTokens,
      outputTokens: data.outputTokens.present
          ? data.outputTokens.value
          : this.outputTokens,
      cacheReadTokens: data.cacheReadTokens.present
          ? data.cacheReadTokens.value
          : this.cacheReadTokens,
      cacheCreationTokens: data.cacheCreationTokens.present
          ? data.cacheCreationTokens.value
          : this.cacheCreationTokens,
      messageId: data.messageId.present ? data.messageId.value : this.messageId,
      project: data.project.present ? data.project.value : this.project,
      source: data.source.present ? data.source.value : this.source,
      effort: data.effort.present ? data.effort.value : this.effort,
      reportedCost: data.reportedCost.present
          ? data.reportedCost.value
          : this.reportedCost,
      deviceId: data.deviceId.present ? data.deviceId.value : this.deviceId,
      servingProvider: data.servingProvider.present
          ? data.servingProvider.value
          : this.servingProvider,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AiUsageTurn(')
          ..write('id: $id, ')
          ..write('sessionId: $sessionId, ')
          ..write('timestamp: $timestamp, ')
          ..write('model: $model, ')
          ..write('inputTokens: $inputTokens, ')
          ..write('outputTokens: $outputTokens, ')
          ..write('cacheReadTokens: $cacheReadTokens, ')
          ..write('cacheCreationTokens: $cacheCreationTokens, ')
          ..write('messageId: $messageId, ')
          ..write('project: $project, ')
          ..write('source: $source, ')
          ..write('effort: $effort, ')
          ..write('reportedCost: $reportedCost, ')
          ..write('deviceId: $deviceId, ')
          ..write('servingProvider: $servingProvider')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    sessionId,
    timestamp,
    model,
    inputTokens,
    outputTokens,
    cacheReadTokens,
    cacheCreationTokens,
    messageId,
    project,
    source,
    effort,
    reportedCost,
    deviceId,
    servingProvider,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AiUsageTurn &&
          other.id == this.id &&
          other.sessionId == this.sessionId &&
          other.timestamp == this.timestamp &&
          other.model == this.model &&
          other.inputTokens == this.inputTokens &&
          other.outputTokens == this.outputTokens &&
          other.cacheReadTokens == this.cacheReadTokens &&
          other.cacheCreationTokens == this.cacheCreationTokens &&
          other.messageId == this.messageId &&
          other.project == this.project &&
          other.source == this.source &&
          other.effort == this.effort &&
          other.reportedCost == this.reportedCost &&
          other.deviceId == this.deviceId &&
          other.servingProvider == this.servingProvider);
}

class AiUsageTurnsCompanion extends UpdateCompanion<AiUsageTurn> {
  final Value<int> id;
  final Value<String> sessionId;
  final Value<DateTime> timestamp;
  final Value<String> model;
  final Value<int> inputTokens;
  final Value<int> outputTokens;
  final Value<int> cacheReadTokens;
  final Value<int> cacheCreationTokens;
  final Value<String?> messageId;
  final Value<String?> project;
  final Value<AiUsageSource> source;
  final Value<AiEffort?> effort;
  final Value<double?> reportedCost;
  final Value<String?> deviceId;
  final Value<String?> servingProvider;
  const AiUsageTurnsCompanion({
    this.id = const Value.absent(),
    this.sessionId = const Value.absent(),
    this.timestamp = const Value.absent(),
    this.model = const Value.absent(),
    this.inputTokens = const Value.absent(),
    this.outputTokens = const Value.absent(),
    this.cacheReadTokens = const Value.absent(),
    this.cacheCreationTokens = const Value.absent(),
    this.messageId = const Value.absent(),
    this.project = const Value.absent(),
    this.source = const Value.absent(),
    this.effort = const Value.absent(),
    this.reportedCost = const Value.absent(),
    this.deviceId = const Value.absent(),
    this.servingProvider = const Value.absent(),
  });
  AiUsageTurnsCompanion.insert({
    this.id = const Value.absent(),
    required String sessionId,
    required DateTime timestamp,
    required String model,
    this.inputTokens = const Value.absent(),
    this.outputTokens = const Value.absent(),
    this.cacheReadTokens = const Value.absent(),
    this.cacheCreationTokens = const Value.absent(),
    this.messageId = const Value.absent(),
    this.project = const Value.absent(),
    required AiUsageSource source,
    this.effort = const Value.absent(),
    this.reportedCost = const Value.absent(),
    this.deviceId = const Value.absent(),
    this.servingProvider = const Value.absent(),
  }) : sessionId = Value(sessionId),
       timestamp = Value(timestamp),
       model = Value(model),
       source = Value(source);
  static Insertable<AiUsageTurn> custom({
    Expression<int>? id,
    Expression<String>? sessionId,
    Expression<DateTime>? timestamp,
    Expression<String>? model,
    Expression<int>? inputTokens,
    Expression<int>? outputTokens,
    Expression<int>? cacheReadTokens,
    Expression<int>? cacheCreationTokens,
    Expression<String>? messageId,
    Expression<String>? project,
    Expression<String>? source,
    Expression<String>? effort,
    Expression<double>? reportedCost,
    Expression<String>? deviceId,
    Expression<String>? servingProvider,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (sessionId != null) 'session_id': sessionId,
      if (timestamp != null) 'timestamp': timestamp,
      if (model != null) 'model': model,
      if (inputTokens != null) 'input_tokens': inputTokens,
      if (outputTokens != null) 'output_tokens': outputTokens,
      if (cacheReadTokens != null) 'cache_read_tokens': cacheReadTokens,
      if (cacheCreationTokens != null)
        'cache_creation_tokens': cacheCreationTokens,
      if (messageId != null) 'message_id': messageId,
      if (project != null) 'project': project,
      if (source != null) 'source': source,
      if (effort != null) 'effort': effort,
      if (reportedCost != null) 'reported_cost': reportedCost,
      if (deviceId != null) 'device_id': deviceId,
      if (servingProvider != null) 'serving_provider': servingProvider,
    });
  }

  AiUsageTurnsCompanion copyWith({
    Value<int>? id,
    Value<String>? sessionId,
    Value<DateTime>? timestamp,
    Value<String>? model,
    Value<int>? inputTokens,
    Value<int>? outputTokens,
    Value<int>? cacheReadTokens,
    Value<int>? cacheCreationTokens,
    Value<String?>? messageId,
    Value<String?>? project,
    Value<AiUsageSource>? source,
    Value<AiEffort?>? effort,
    Value<double?>? reportedCost,
    Value<String?>? deviceId,
    Value<String?>? servingProvider,
  }) {
    return AiUsageTurnsCompanion(
      id: id ?? this.id,
      sessionId: sessionId ?? this.sessionId,
      timestamp: timestamp ?? this.timestamp,
      model: model ?? this.model,
      inputTokens: inputTokens ?? this.inputTokens,
      outputTokens: outputTokens ?? this.outputTokens,
      cacheReadTokens: cacheReadTokens ?? this.cacheReadTokens,
      cacheCreationTokens: cacheCreationTokens ?? this.cacheCreationTokens,
      messageId: messageId ?? this.messageId,
      project: project ?? this.project,
      source: source ?? this.source,
      effort: effort ?? this.effort,
      reportedCost: reportedCost ?? this.reportedCost,
      deviceId: deviceId ?? this.deviceId,
      servingProvider: servingProvider ?? this.servingProvider,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (sessionId.present) {
      map['session_id'] = Variable<String>(sessionId.value);
    }
    if (timestamp.present) {
      map['timestamp'] = Variable<DateTime>(timestamp.value);
    }
    if (model.present) {
      map['model'] = Variable<String>(model.value);
    }
    if (inputTokens.present) {
      map['input_tokens'] = Variable<int>(inputTokens.value);
    }
    if (outputTokens.present) {
      map['output_tokens'] = Variable<int>(outputTokens.value);
    }
    if (cacheReadTokens.present) {
      map['cache_read_tokens'] = Variable<int>(cacheReadTokens.value);
    }
    if (cacheCreationTokens.present) {
      map['cache_creation_tokens'] = Variable<int>(cacheCreationTokens.value);
    }
    if (messageId.present) {
      map['message_id'] = Variable<String>(messageId.value);
    }
    if (project.present) {
      map['project'] = Variable<String>(project.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(
        $AiUsageTurnsTable.$convertersource.toSql(source.value),
      );
    }
    if (effort.present) {
      map['effort'] = Variable<String>(
        $AiUsageTurnsTable.$convertereffortn.toSql(effort.value),
      );
    }
    if (reportedCost.present) {
      map['reported_cost'] = Variable<double>(reportedCost.value);
    }
    if (deviceId.present) {
      map['device_id'] = Variable<String>(deviceId.value);
    }
    if (servingProvider.present) {
      map['serving_provider'] = Variable<String>(servingProvider.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AiUsageTurnsCompanion(')
          ..write('id: $id, ')
          ..write('sessionId: $sessionId, ')
          ..write('timestamp: $timestamp, ')
          ..write('model: $model, ')
          ..write('inputTokens: $inputTokens, ')
          ..write('outputTokens: $outputTokens, ')
          ..write('cacheReadTokens: $cacheReadTokens, ')
          ..write('cacheCreationTokens: $cacheCreationTokens, ')
          ..write('messageId: $messageId, ')
          ..write('project: $project, ')
          ..write('source: $source, ')
          ..write('effort: $effort, ')
          ..write('reportedCost: $reportedCost, ')
          ..write('deviceId: $deviceId, ')
          ..write('servingProvider: $servingProvider')
          ..write(')'))
        .toString();
  }
}

class $AiUsageScanFilesTable extends AiUsageScanFiles
    with TableInfo<$AiUsageScanFilesTable, AiUsageScanFile> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AiUsageScanFilesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _pathMeta = const VerificationMeta('path');
  @override
  late final GeneratedColumn<String> path = GeneratedColumn<String>(
    'path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _mtimeMsMeta = const VerificationMeta(
    'mtimeMs',
  );
  @override
  late final GeneratedColumn<double> mtimeMs = GeneratedColumn<double>(
    'mtime_ms',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lineCountMeta = const VerificationMeta(
    'lineCount',
  );
  @override
  late final GeneratedColumn<int> lineCount = GeneratedColumn<int>(
    'line_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [path, mtimeMs, lineCount];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'ai_usage_scan_files';
  @override
  VerificationContext validateIntegrity(
    Insertable<AiUsageScanFile> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('path')) {
      context.handle(
        _pathMeta,
        path.isAcceptableOrUnknown(data['path']!, _pathMeta),
      );
    } else if (isInserting) {
      context.missing(_pathMeta);
    }
    if (data.containsKey('mtime_ms')) {
      context.handle(
        _mtimeMsMeta,
        mtimeMs.isAcceptableOrUnknown(data['mtime_ms']!, _mtimeMsMeta),
      );
    } else if (isInserting) {
      context.missing(_mtimeMsMeta);
    }
    if (data.containsKey('line_count')) {
      context.handle(
        _lineCountMeta,
        lineCount.isAcceptableOrUnknown(data['line_count']!, _lineCountMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {path};
  @override
  AiUsageScanFile map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AiUsageScanFile(
      path: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}path'],
      )!,
      mtimeMs: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}mtime_ms'],
      )!,
      lineCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}line_count'],
      )!,
    );
  }

  @override
  $AiUsageScanFilesTable createAlias(String alias) {
    return $AiUsageScanFilesTable(attachedDatabase, alias);
  }
}

class AiUsageScanFile extends DataClass implements Insertable<AiUsageScanFile> {
  final String path;
  final double mtimeMs;
  final int lineCount;
  const AiUsageScanFile({
    required this.path,
    required this.mtimeMs,
    required this.lineCount,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['path'] = Variable<String>(path);
    map['mtime_ms'] = Variable<double>(mtimeMs);
    map['line_count'] = Variable<int>(lineCount);
    return map;
  }

  AiUsageScanFilesCompanion toCompanion(bool nullToAbsent) {
    return AiUsageScanFilesCompanion(
      path: Value(path),
      mtimeMs: Value(mtimeMs),
      lineCount: Value(lineCount),
    );
  }

  factory AiUsageScanFile.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AiUsageScanFile(
      path: serializer.fromJson<String>(json['path']),
      mtimeMs: serializer.fromJson<double>(json['mtimeMs']),
      lineCount: serializer.fromJson<int>(json['lineCount']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'path': serializer.toJson<String>(path),
      'mtimeMs': serializer.toJson<double>(mtimeMs),
      'lineCount': serializer.toJson<int>(lineCount),
    };
  }

  AiUsageScanFile copyWith({String? path, double? mtimeMs, int? lineCount}) =>
      AiUsageScanFile(
        path: path ?? this.path,
        mtimeMs: mtimeMs ?? this.mtimeMs,
        lineCount: lineCount ?? this.lineCount,
      );
  AiUsageScanFile copyWithCompanion(AiUsageScanFilesCompanion data) {
    return AiUsageScanFile(
      path: data.path.present ? data.path.value : this.path,
      mtimeMs: data.mtimeMs.present ? data.mtimeMs.value : this.mtimeMs,
      lineCount: data.lineCount.present ? data.lineCount.value : this.lineCount,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AiUsageScanFile(')
          ..write('path: $path, ')
          ..write('mtimeMs: $mtimeMs, ')
          ..write('lineCount: $lineCount')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(path, mtimeMs, lineCount);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AiUsageScanFile &&
          other.path == this.path &&
          other.mtimeMs == this.mtimeMs &&
          other.lineCount == this.lineCount);
}

class AiUsageScanFilesCompanion extends UpdateCompanion<AiUsageScanFile> {
  final Value<String> path;
  final Value<double> mtimeMs;
  final Value<int> lineCount;
  final Value<int> rowid;
  const AiUsageScanFilesCompanion({
    this.path = const Value.absent(),
    this.mtimeMs = const Value.absent(),
    this.lineCount = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AiUsageScanFilesCompanion.insert({
    required String path,
    required double mtimeMs,
    this.lineCount = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : path = Value(path),
       mtimeMs = Value(mtimeMs);
  static Insertable<AiUsageScanFile> custom({
    Expression<String>? path,
    Expression<double>? mtimeMs,
    Expression<int>? lineCount,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (path != null) 'path': path,
      if (mtimeMs != null) 'mtime_ms': mtimeMs,
      if (lineCount != null) 'line_count': lineCount,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AiUsageScanFilesCompanion copyWith({
    Value<String>? path,
    Value<double>? mtimeMs,
    Value<int>? lineCount,
    Value<int>? rowid,
  }) {
    return AiUsageScanFilesCompanion(
      path: path ?? this.path,
      mtimeMs: mtimeMs ?? this.mtimeMs,
      lineCount: lineCount ?? this.lineCount,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (path.present) {
      map['path'] = Variable<String>(path.value);
    }
    if (mtimeMs.present) {
      map['mtime_ms'] = Variable<double>(mtimeMs.value);
    }
    if (lineCount.present) {
      map['line_count'] = Variable<int>(lineCount.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AiUsageScanFilesCompanion(')
          ..write('path: $path, ')
          ..write('mtimeMs: $mtimeMs, ')
          ..write('lineCount: $lineCount, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AiUsageRemoteDevicesTable extends AiUsageRemoteDevices
    with TableInfo<$AiUsageRemoteDevicesTable, AiUsageRemoteDevice> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AiUsageRemoteDevicesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _deviceIdMeta = const VerificationMeta(
    'deviceId',
  );
  @override
  late final GeneratedColumn<String> deviceId = GeneratedColumn<String>(
    'device_id',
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
  static const VerificationMeta _versionMeta = const VerificationMeta(
    'version',
  );
  @override
  late final GeneratedColumn<int> version = GeneratedColumn<int>(
    'version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _turnCountMeta = const VerificationMeta(
    'turnCount',
  );
  @override
  late final GeneratedColumn<int> turnCount = GeneratedColumn<int>(
    'turn_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _uploadedAtMeta = const VerificationMeta(
    'uploadedAt',
  );
  @override
  late final GeneratedColumn<DateTime> uploadedAt = GeneratedColumn<DateTime>(
    'uploaded_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    deviceId,
    name,
    version,
    turnCount,
    uploadedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'ai_usage_remote_devices';
  @override
  VerificationContext validateIntegrity(
    Insertable<AiUsageRemoteDevice> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('device_id')) {
      context.handle(
        _deviceIdMeta,
        deviceId.isAcceptableOrUnknown(data['device_id']!, _deviceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_deviceIdMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('version')) {
      context.handle(
        _versionMeta,
        version.isAcceptableOrUnknown(data['version']!, _versionMeta),
      );
    }
    if (data.containsKey('turn_count')) {
      context.handle(
        _turnCountMeta,
        turnCount.isAcceptableOrUnknown(data['turn_count']!, _turnCountMeta),
      );
    }
    if (data.containsKey('uploaded_at')) {
      context.handle(
        _uploadedAtMeta,
        uploadedAt.isAcceptableOrUnknown(data['uploaded_at']!, _uploadedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_uploadedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {deviceId};
  @override
  AiUsageRemoteDevice map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AiUsageRemoteDevice(
      deviceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}device_id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      version: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}version'],
      )!,
      turnCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}turn_count'],
      )!,
      uploadedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}uploaded_at'],
      )!,
    );
  }

  @override
  $AiUsageRemoteDevicesTable createAlias(String alias) {
    return $AiUsageRemoteDevicesTable(attachedDatabase, alias);
  }
}

class AiUsageRemoteDevice extends DataClass
    implements Insertable<AiUsageRemoteDevice> {
  final String deviceId;
  final String name;
  final int version;
  final int turnCount;
  final DateTime uploadedAt;
  const AiUsageRemoteDevice({
    required this.deviceId,
    required this.name,
    required this.version,
    required this.turnCount,
    required this.uploadedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['device_id'] = Variable<String>(deviceId);
    map['name'] = Variable<String>(name);
    map['version'] = Variable<int>(version);
    map['turn_count'] = Variable<int>(turnCount);
    map['uploaded_at'] = Variable<DateTime>(uploadedAt);
    return map;
  }

  AiUsageRemoteDevicesCompanion toCompanion(bool nullToAbsent) {
    return AiUsageRemoteDevicesCompanion(
      deviceId: Value(deviceId),
      name: Value(name),
      version: Value(version),
      turnCount: Value(turnCount),
      uploadedAt: Value(uploadedAt),
    );
  }

  factory AiUsageRemoteDevice.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AiUsageRemoteDevice(
      deviceId: serializer.fromJson<String>(json['deviceId']),
      name: serializer.fromJson<String>(json['name']),
      version: serializer.fromJson<int>(json['version']),
      turnCount: serializer.fromJson<int>(json['turnCount']),
      uploadedAt: serializer.fromJson<DateTime>(json['uploadedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'deviceId': serializer.toJson<String>(deviceId),
      'name': serializer.toJson<String>(name),
      'version': serializer.toJson<int>(version),
      'turnCount': serializer.toJson<int>(turnCount),
      'uploadedAt': serializer.toJson<DateTime>(uploadedAt),
    };
  }

  AiUsageRemoteDevice copyWith({
    String? deviceId,
    String? name,
    int? version,
    int? turnCount,
    DateTime? uploadedAt,
  }) => AiUsageRemoteDevice(
    deviceId: deviceId ?? this.deviceId,
    name: name ?? this.name,
    version: version ?? this.version,
    turnCount: turnCount ?? this.turnCount,
    uploadedAt: uploadedAt ?? this.uploadedAt,
  );
  AiUsageRemoteDevice copyWithCompanion(AiUsageRemoteDevicesCompanion data) {
    return AiUsageRemoteDevice(
      deviceId: data.deviceId.present ? data.deviceId.value : this.deviceId,
      name: data.name.present ? data.name.value : this.name,
      version: data.version.present ? data.version.value : this.version,
      turnCount: data.turnCount.present ? data.turnCount.value : this.turnCount,
      uploadedAt: data.uploadedAt.present
          ? data.uploadedAt.value
          : this.uploadedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AiUsageRemoteDevice(')
          ..write('deviceId: $deviceId, ')
          ..write('name: $name, ')
          ..write('version: $version, ')
          ..write('turnCount: $turnCount, ')
          ..write('uploadedAt: $uploadedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(deviceId, name, version, turnCount, uploadedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AiUsageRemoteDevice &&
          other.deviceId == this.deviceId &&
          other.name == this.name &&
          other.version == this.version &&
          other.turnCount == this.turnCount &&
          other.uploadedAt == this.uploadedAt);
}

class AiUsageRemoteDevicesCompanion
    extends UpdateCompanion<AiUsageRemoteDevice> {
  final Value<String> deviceId;
  final Value<String> name;
  final Value<int> version;
  final Value<int> turnCount;
  final Value<DateTime> uploadedAt;
  final Value<int> rowid;
  const AiUsageRemoteDevicesCompanion({
    this.deviceId = const Value.absent(),
    this.name = const Value.absent(),
    this.version = const Value.absent(),
    this.turnCount = const Value.absent(),
    this.uploadedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AiUsageRemoteDevicesCompanion.insert({
    required String deviceId,
    required String name,
    this.version = const Value.absent(),
    this.turnCount = const Value.absent(),
    required DateTime uploadedAt,
    this.rowid = const Value.absent(),
  }) : deviceId = Value(deviceId),
       name = Value(name),
       uploadedAt = Value(uploadedAt);
  static Insertable<AiUsageRemoteDevice> custom({
    Expression<String>? deviceId,
    Expression<String>? name,
    Expression<int>? version,
    Expression<int>? turnCount,
    Expression<DateTime>? uploadedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (deviceId != null) 'device_id': deviceId,
      if (name != null) 'name': name,
      if (version != null) 'version': version,
      if (turnCount != null) 'turn_count': turnCount,
      if (uploadedAt != null) 'uploaded_at': uploadedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AiUsageRemoteDevicesCompanion copyWith({
    Value<String>? deviceId,
    Value<String>? name,
    Value<int>? version,
    Value<int>? turnCount,
    Value<DateTime>? uploadedAt,
    Value<int>? rowid,
  }) {
    return AiUsageRemoteDevicesCompanion(
      deviceId: deviceId ?? this.deviceId,
      name: name ?? this.name,
      version: version ?? this.version,
      turnCount: turnCount ?? this.turnCount,
      uploadedAt: uploadedAt ?? this.uploadedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (deviceId.present) {
      map['device_id'] = Variable<String>(deviceId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (version.present) {
      map['version'] = Variable<int>(version.value);
    }
    if (turnCount.present) {
      map['turn_count'] = Variable<int>(turnCount.value);
    }
    if (uploadedAt.present) {
      map['uploaded_at'] = Variable<DateTime>(uploadedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AiUsageRemoteDevicesCompanion(')
          ..write('deviceId: $deviceId, ')
          ..write('name: $name, ')
          ..write('version: $version, ')
          ..write('turnCount: $turnCount, ')
          ..write('uploadedAt: $uploadedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AiUsageDatabase extends GeneratedDatabase {
  _$AiUsageDatabase(QueryExecutor e) : super(e);
  $AiUsageDatabaseManager get managers => $AiUsageDatabaseManager(this);
  late final $AiUsageTurnsTable aiUsageTurns = $AiUsageTurnsTable(this);
  late final $AiUsageScanFilesTable aiUsageScanFiles = $AiUsageScanFilesTable(
    this,
  );
  late final $AiUsageRemoteDevicesTable aiUsageRemoteDevices =
      $AiUsageRemoteDevicesTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    aiUsageTurns,
    aiUsageScanFiles,
    aiUsageRemoteDevices,
  ];
}

typedef $$AiUsageTurnsTableCreateCompanionBuilder =
    AiUsageTurnsCompanion Function({
      Value<int> id,
      required String sessionId,
      required DateTime timestamp,
      required String model,
      Value<int> inputTokens,
      Value<int> outputTokens,
      Value<int> cacheReadTokens,
      Value<int> cacheCreationTokens,
      Value<String?> messageId,
      Value<String?> project,
      required AiUsageSource source,
      Value<AiEffort?> effort,
      Value<double?> reportedCost,
      Value<String?> deviceId,
      Value<String?> servingProvider,
    });
typedef $$AiUsageTurnsTableUpdateCompanionBuilder =
    AiUsageTurnsCompanion Function({
      Value<int> id,
      Value<String> sessionId,
      Value<DateTime> timestamp,
      Value<String> model,
      Value<int> inputTokens,
      Value<int> outputTokens,
      Value<int> cacheReadTokens,
      Value<int> cacheCreationTokens,
      Value<String?> messageId,
      Value<String?> project,
      Value<AiUsageSource> source,
      Value<AiEffort?> effort,
      Value<double?> reportedCost,
      Value<String?> deviceId,
      Value<String?> servingProvider,
    });

class $$AiUsageTurnsTableFilterComposer
    extends Composer<_$AiUsageDatabase, $AiUsageTurnsTable> {
  $$AiUsageTurnsTableFilterComposer({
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

  ColumnFilters<String> get sessionId => $composableBuilder(
    column: $table.sessionId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get timestamp => $composableBuilder(
    column: $table.timestamp,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get model => $composableBuilder(
    column: $table.model,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get inputTokens => $composableBuilder(
    column: $table.inputTokens,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get outputTokens => $composableBuilder(
    column: $table.outputTokens,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get cacheReadTokens => $composableBuilder(
    column: $table.cacheReadTokens,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get cacheCreationTokens => $composableBuilder(
    column: $table.cacheCreationTokens,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get messageId => $composableBuilder(
    column: $table.messageId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get project => $composableBuilder(
    column: $table.project,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<AiUsageSource, AiUsageSource, String>
  get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnWithTypeConverterFilters(column),
  );

  ColumnWithTypeConverterFilters<AiEffort?, AiEffort, String> get effort =>
      $composableBuilder(
        column: $table.effort,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnFilters<double> get reportedCost => $composableBuilder(
    column: $table.reportedCost,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get deviceId => $composableBuilder(
    column: $table.deviceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get servingProvider => $composableBuilder(
    column: $table.servingProvider,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AiUsageTurnsTableOrderingComposer
    extends Composer<_$AiUsageDatabase, $AiUsageTurnsTable> {
  $$AiUsageTurnsTableOrderingComposer({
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

  ColumnOrderings<String> get sessionId => $composableBuilder(
    column: $table.sessionId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get timestamp => $composableBuilder(
    column: $table.timestamp,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get model => $composableBuilder(
    column: $table.model,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get inputTokens => $composableBuilder(
    column: $table.inputTokens,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get outputTokens => $composableBuilder(
    column: $table.outputTokens,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get cacheReadTokens => $composableBuilder(
    column: $table.cacheReadTokens,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get cacheCreationTokens => $composableBuilder(
    column: $table.cacheCreationTokens,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get messageId => $composableBuilder(
    column: $table.messageId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get project => $composableBuilder(
    column: $table.project,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get effort => $composableBuilder(
    column: $table.effort,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get reportedCost => $composableBuilder(
    column: $table.reportedCost,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get deviceId => $composableBuilder(
    column: $table.deviceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get servingProvider => $composableBuilder(
    column: $table.servingProvider,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AiUsageTurnsTableAnnotationComposer
    extends Composer<_$AiUsageDatabase, $AiUsageTurnsTable> {
  $$AiUsageTurnsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get sessionId =>
      $composableBuilder(column: $table.sessionId, builder: (column) => column);

  GeneratedColumn<DateTime> get timestamp =>
      $composableBuilder(column: $table.timestamp, builder: (column) => column);

  GeneratedColumn<String> get model =>
      $composableBuilder(column: $table.model, builder: (column) => column);

  GeneratedColumn<int> get inputTokens => $composableBuilder(
    column: $table.inputTokens,
    builder: (column) => column,
  );

  GeneratedColumn<int> get outputTokens => $composableBuilder(
    column: $table.outputTokens,
    builder: (column) => column,
  );

  GeneratedColumn<int> get cacheReadTokens => $composableBuilder(
    column: $table.cacheReadTokens,
    builder: (column) => column,
  );

  GeneratedColumn<int> get cacheCreationTokens => $composableBuilder(
    column: $table.cacheCreationTokens,
    builder: (column) => column,
  );

  GeneratedColumn<String> get messageId =>
      $composableBuilder(column: $table.messageId, builder: (column) => column);

  GeneratedColumn<String> get project =>
      $composableBuilder(column: $table.project, builder: (column) => column);

  GeneratedColumnWithTypeConverter<AiUsageSource, String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumnWithTypeConverter<AiEffort?, String> get effort =>
      $composableBuilder(column: $table.effort, builder: (column) => column);

  GeneratedColumn<double> get reportedCost => $composableBuilder(
    column: $table.reportedCost,
    builder: (column) => column,
  );

  GeneratedColumn<String> get deviceId =>
      $composableBuilder(column: $table.deviceId, builder: (column) => column);

  GeneratedColumn<String> get servingProvider => $composableBuilder(
    column: $table.servingProvider,
    builder: (column) => column,
  );
}

class $$AiUsageTurnsTableTableManager
    extends
        RootTableManager<
          _$AiUsageDatabase,
          $AiUsageTurnsTable,
          AiUsageTurn,
          $$AiUsageTurnsTableFilterComposer,
          $$AiUsageTurnsTableOrderingComposer,
          $$AiUsageTurnsTableAnnotationComposer,
          $$AiUsageTurnsTableCreateCompanionBuilder,
          $$AiUsageTurnsTableUpdateCompanionBuilder,
          (
            AiUsageTurn,
            BaseReferences<_$AiUsageDatabase, $AiUsageTurnsTable, AiUsageTurn>,
          ),
          AiUsageTurn,
          PrefetchHooks Function()
        > {
  $$AiUsageTurnsTableTableManager(
    _$AiUsageDatabase db,
    $AiUsageTurnsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AiUsageTurnsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AiUsageTurnsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AiUsageTurnsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> sessionId = const Value.absent(),
                Value<DateTime> timestamp = const Value.absent(),
                Value<String> model = const Value.absent(),
                Value<int> inputTokens = const Value.absent(),
                Value<int> outputTokens = const Value.absent(),
                Value<int> cacheReadTokens = const Value.absent(),
                Value<int> cacheCreationTokens = const Value.absent(),
                Value<String?> messageId = const Value.absent(),
                Value<String?> project = const Value.absent(),
                Value<AiUsageSource> source = const Value.absent(),
                Value<AiEffort?> effort = const Value.absent(),
                Value<double?> reportedCost = const Value.absent(),
                Value<String?> deviceId = const Value.absent(),
                Value<String?> servingProvider = const Value.absent(),
              }) => AiUsageTurnsCompanion(
                id: id,
                sessionId: sessionId,
                timestamp: timestamp,
                model: model,
                inputTokens: inputTokens,
                outputTokens: outputTokens,
                cacheReadTokens: cacheReadTokens,
                cacheCreationTokens: cacheCreationTokens,
                messageId: messageId,
                project: project,
                source: source,
                effort: effort,
                reportedCost: reportedCost,
                deviceId: deviceId,
                servingProvider: servingProvider,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String sessionId,
                required DateTime timestamp,
                required String model,
                Value<int> inputTokens = const Value.absent(),
                Value<int> outputTokens = const Value.absent(),
                Value<int> cacheReadTokens = const Value.absent(),
                Value<int> cacheCreationTokens = const Value.absent(),
                Value<String?> messageId = const Value.absent(),
                Value<String?> project = const Value.absent(),
                required AiUsageSource source,
                Value<AiEffort?> effort = const Value.absent(),
                Value<double?> reportedCost = const Value.absent(),
                Value<String?> deviceId = const Value.absent(),
                Value<String?> servingProvider = const Value.absent(),
              }) => AiUsageTurnsCompanion.insert(
                id: id,
                sessionId: sessionId,
                timestamp: timestamp,
                model: model,
                inputTokens: inputTokens,
                outputTokens: outputTokens,
                cacheReadTokens: cacheReadTokens,
                cacheCreationTokens: cacheCreationTokens,
                messageId: messageId,
                project: project,
                source: source,
                effort: effort,
                reportedCost: reportedCost,
                deviceId: deviceId,
                servingProvider: servingProvider,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AiUsageTurnsTableProcessedTableManager =
    ProcessedTableManager<
      _$AiUsageDatabase,
      $AiUsageTurnsTable,
      AiUsageTurn,
      $$AiUsageTurnsTableFilterComposer,
      $$AiUsageTurnsTableOrderingComposer,
      $$AiUsageTurnsTableAnnotationComposer,
      $$AiUsageTurnsTableCreateCompanionBuilder,
      $$AiUsageTurnsTableUpdateCompanionBuilder,
      (
        AiUsageTurn,
        BaseReferences<_$AiUsageDatabase, $AiUsageTurnsTable, AiUsageTurn>,
      ),
      AiUsageTurn,
      PrefetchHooks Function()
    >;
typedef $$AiUsageScanFilesTableCreateCompanionBuilder =
    AiUsageScanFilesCompanion Function({
      required String path,
      required double mtimeMs,
      Value<int> lineCount,
      Value<int> rowid,
    });
typedef $$AiUsageScanFilesTableUpdateCompanionBuilder =
    AiUsageScanFilesCompanion Function({
      Value<String> path,
      Value<double> mtimeMs,
      Value<int> lineCount,
      Value<int> rowid,
    });

class $$AiUsageScanFilesTableFilterComposer
    extends Composer<_$AiUsageDatabase, $AiUsageScanFilesTable> {
  $$AiUsageScanFilesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get path => $composableBuilder(
    column: $table.path,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get mtimeMs => $composableBuilder(
    column: $table.mtimeMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lineCount => $composableBuilder(
    column: $table.lineCount,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AiUsageScanFilesTableOrderingComposer
    extends Composer<_$AiUsageDatabase, $AiUsageScanFilesTable> {
  $$AiUsageScanFilesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get path => $composableBuilder(
    column: $table.path,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get mtimeMs => $composableBuilder(
    column: $table.mtimeMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lineCount => $composableBuilder(
    column: $table.lineCount,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AiUsageScanFilesTableAnnotationComposer
    extends Composer<_$AiUsageDatabase, $AiUsageScanFilesTable> {
  $$AiUsageScanFilesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get path =>
      $composableBuilder(column: $table.path, builder: (column) => column);

  GeneratedColumn<double> get mtimeMs =>
      $composableBuilder(column: $table.mtimeMs, builder: (column) => column);

  GeneratedColumn<int> get lineCount =>
      $composableBuilder(column: $table.lineCount, builder: (column) => column);
}

class $$AiUsageScanFilesTableTableManager
    extends
        RootTableManager<
          _$AiUsageDatabase,
          $AiUsageScanFilesTable,
          AiUsageScanFile,
          $$AiUsageScanFilesTableFilterComposer,
          $$AiUsageScanFilesTableOrderingComposer,
          $$AiUsageScanFilesTableAnnotationComposer,
          $$AiUsageScanFilesTableCreateCompanionBuilder,
          $$AiUsageScanFilesTableUpdateCompanionBuilder,
          (
            AiUsageScanFile,
            BaseReferences<
              _$AiUsageDatabase,
              $AiUsageScanFilesTable,
              AiUsageScanFile
            >,
          ),
          AiUsageScanFile,
          PrefetchHooks Function()
        > {
  $$AiUsageScanFilesTableTableManager(
    _$AiUsageDatabase db,
    $AiUsageScanFilesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AiUsageScanFilesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AiUsageScanFilesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AiUsageScanFilesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> path = const Value.absent(),
                Value<double> mtimeMs = const Value.absent(),
                Value<int> lineCount = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AiUsageScanFilesCompanion(
                path: path,
                mtimeMs: mtimeMs,
                lineCount: lineCount,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String path,
                required double mtimeMs,
                Value<int> lineCount = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AiUsageScanFilesCompanion.insert(
                path: path,
                mtimeMs: mtimeMs,
                lineCount: lineCount,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AiUsageScanFilesTableProcessedTableManager =
    ProcessedTableManager<
      _$AiUsageDatabase,
      $AiUsageScanFilesTable,
      AiUsageScanFile,
      $$AiUsageScanFilesTableFilterComposer,
      $$AiUsageScanFilesTableOrderingComposer,
      $$AiUsageScanFilesTableAnnotationComposer,
      $$AiUsageScanFilesTableCreateCompanionBuilder,
      $$AiUsageScanFilesTableUpdateCompanionBuilder,
      (
        AiUsageScanFile,
        BaseReferences<
          _$AiUsageDatabase,
          $AiUsageScanFilesTable,
          AiUsageScanFile
        >,
      ),
      AiUsageScanFile,
      PrefetchHooks Function()
    >;
typedef $$AiUsageRemoteDevicesTableCreateCompanionBuilder =
    AiUsageRemoteDevicesCompanion Function({
      required String deviceId,
      required String name,
      Value<int> version,
      Value<int> turnCount,
      required DateTime uploadedAt,
      Value<int> rowid,
    });
typedef $$AiUsageRemoteDevicesTableUpdateCompanionBuilder =
    AiUsageRemoteDevicesCompanion Function({
      Value<String> deviceId,
      Value<String> name,
      Value<int> version,
      Value<int> turnCount,
      Value<DateTime> uploadedAt,
      Value<int> rowid,
    });

class $$AiUsageRemoteDevicesTableFilterComposer
    extends Composer<_$AiUsageDatabase, $AiUsageRemoteDevicesTable> {
  $$AiUsageRemoteDevicesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get deviceId => $composableBuilder(
    column: $table.deviceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get turnCount => $composableBuilder(
    column: $table.turnCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get uploadedAt => $composableBuilder(
    column: $table.uploadedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AiUsageRemoteDevicesTableOrderingComposer
    extends Composer<_$AiUsageDatabase, $AiUsageRemoteDevicesTable> {
  $$AiUsageRemoteDevicesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get deviceId => $composableBuilder(
    column: $table.deviceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get turnCount => $composableBuilder(
    column: $table.turnCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get uploadedAt => $composableBuilder(
    column: $table.uploadedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AiUsageRemoteDevicesTableAnnotationComposer
    extends Composer<_$AiUsageDatabase, $AiUsageRemoteDevicesTable> {
  $$AiUsageRemoteDevicesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get deviceId =>
      $composableBuilder(column: $table.deviceId, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<int> get version =>
      $composableBuilder(column: $table.version, builder: (column) => column);

  GeneratedColumn<int> get turnCount =>
      $composableBuilder(column: $table.turnCount, builder: (column) => column);

  GeneratedColumn<DateTime> get uploadedAt => $composableBuilder(
    column: $table.uploadedAt,
    builder: (column) => column,
  );
}

class $$AiUsageRemoteDevicesTableTableManager
    extends
        RootTableManager<
          _$AiUsageDatabase,
          $AiUsageRemoteDevicesTable,
          AiUsageRemoteDevice,
          $$AiUsageRemoteDevicesTableFilterComposer,
          $$AiUsageRemoteDevicesTableOrderingComposer,
          $$AiUsageRemoteDevicesTableAnnotationComposer,
          $$AiUsageRemoteDevicesTableCreateCompanionBuilder,
          $$AiUsageRemoteDevicesTableUpdateCompanionBuilder,
          (
            AiUsageRemoteDevice,
            BaseReferences<
              _$AiUsageDatabase,
              $AiUsageRemoteDevicesTable,
              AiUsageRemoteDevice
            >,
          ),
          AiUsageRemoteDevice,
          PrefetchHooks Function()
        > {
  $$AiUsageRemoteDevicesTableTableManager(
    _$AiUsageDatabase db,
    $AiUsageRemoteDevicesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AiUsageRemoteDevicesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AiUsageRemoteDevicesTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$AiUsageRemoteDevicesTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> deviceId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<int> version = const Value.absent(),
                Value<int> turnCount = const Value.absent(),
                Value<DateTime> uploadedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AiUsageRemoteDevicesCompanion(
                deviceId: deviceId,
                name: name,
                version: version,
                turnCount: turnCount,
                uploadedAt: uploadedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String deviceId,
                required String name,
                Value<int> version = const Value.absent(),
                Value<int> turnCount = const Value.absent(),
                required DateTime uploadedAt,
                Value<int> rowid = const Value.absent(),
              }) => AiUsageRemoteDevicesCompanion.insert(
                deviceId: deviceId,
                name: name,
                version: version,
                turnCount: turnCount,
                uploadedAt: uploadedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AiUsageRemoteDevicesTableProcessedTableManager =
    ProcessedTableManager<
      _$AiUsageDatabase,
      $AiUsageRemoteDevicesTable,
      AiUsageRemoteDevice,
      $$AiUsageRemoteDevicesTableFilterComposer,
      $$AiUsageRemoteDevicesTableOrderingComposer,
      $$AiUsageRemoteDevicesTableAnnotationComposer,
      $$AiUsageRemoteDevicesTableCreateCompanionBuilder,
      $$AiUsageRemoteDevicesTableUpdateCompanionBuilder,
      (
        AiUsageRemoteDevice,
        BaseReferences<
          _$AiUsageDatabase,
          $AiUsageRemoteDevicesTable,
          AiUsageRemoteDevice
        >,
      ),
      AiUsageRemoteDevice,
      PrefetchHooks Function()
    >;

class $AiUsageDatabaseManager {
  final _$AiUsageDatabase _db;
  $AiUsageDatabaseManager(this._db);
  $$AiUsageTurnsTableTableManager get aiUsageTurns =>
      $$AiUsageTurnsTableTableManager(_db, _db.aiUsageTurns);
  $$AiUsageScanFilesTableTableManager get aiUsageScanFiles =>
      $$AiUsageScanFilesTableTableManager(_db, _db.aiUsageScanFiles);
  $$AiUsageRemoteDevicesTableTableManager get aiUsageRemoteDevices =>
      $$AiUsageRemoteDevicesTableTableManager(_db, _db.aiUsageRemoteDevices);
}
