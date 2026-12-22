import 'package:flutter/foundation.dart';

/// Which execution backend drives coding turns in the Code workspace.
enum CodeBackendKind {
  claudeCli,
  codexCli,
  apiKey;

  String get label => switch (this) {
    CodeBackendKind.claudeCli => 'Claude CLI',
    CodeBackendKind.codexCli => 'Codex CLI',
    CodeBackendKind.apiKey => 'API Key (OpenCode)',
  };

  String get shortLabel => switch (this) {
    CodeBackendKind.claudeCli => 'Claude',
    CodeBackendKind.codexCli => 'Codex',
    CodeBackendKind.apiKey => 'API Key',
  };

  String get subtitle => switch (this) {
    CodeBackendKind.claudeCli => 'Claude account via headless Claude CLI',
    CodeBackendKind.codexCli => 'Codex account via headless Codex CLI',
    CodeBackendKind.apiKey => 'Your API key via open-source OpenCode harness',
  };

  static CodeBackendKind fromName(String? name) => switch (name) {
    'claudeCli' => CodeBackendKind.claudeCli,
    'codexCli' => CodeBackendKind.codexCli,
    'apiKey' => CodeBackendKind.apiKey,
    _ => CodeBackendKind.claudeCli,
  };
}

/// Supported API key providers when running through the OpenCode harness.
enum CodeApiProvider {
  anthropic,
  openai,
  openrouter,
  gemini;

  String get displayName => switch (this) {
    CodeApiProvider.anthropic => 'Anthropic',
    CodeApiProvider.openai => 'OpenAI',
    CodeApiProvider.openrouter => 'OpenRouter',
    CodeApiProvider.gemini => 'Google Gemini',
  };

  /// Provider key used in [AiKeyStore].
  String get keyStoreId => name;

  /// Provider prefix expected by OpenCode (`provider/model`).
  String get openCodeProviderId => switch (this) {
    CodeApiProvider.anthropic => 'anthropic',
    CodeApiProvider.openai => 'openai',
    CodeApiProvider.openrouter => 'openrouter',
    CodeApiProvider.gemini => 'google',
  };

  /// Environment variables passed to the OpenCode child process.
  List<String> get envVarNames => switch (this) {
    CodeApiProvider.anthropic => const ['ANTHROPIC_API_KEY'],
    CodeApiProvider.openai => const ['OPENAI_API_KEY'],
    CodeApiProvider.openrouter => const ['OPENROUTER_API_KEY'],
    CodeApiProvider.gemini => const [
      'GOOGLE_GENERATIVE_AI_API_KEY',
      'GEMINI_API_KEY',
    ],
  };

  String get defaultModel => switch (this) {
    CodeApiProvider.anthropic => 'claude-sonnet-4-6',
    CodeApiProvider.openai => 'gpt-5.4',
    CodeApiProvider.openrouter => 'anthropic/claude-sonnet-4-6',
    CodeApiProvider.gemini => 'gemini-2.5-pro',
  };

  String get keyHint => switch (this) {
    CodeApiProvider.anthropic => 'sk-ant-...',
    CodeApiProvider.openai => 'sk-...',
    CodeApiProvider.openrouter => 'sk-or-...',
    CodeApiProvider.gemini => 'AIza...',
  };

  static CodeApiProvider fromName(String? raw) => switch (raw) {
    'anthropic' => CodeApiProvider.anthropic,
    'openai' => CodeApiProvider.openai,
    'openrouter' => CodeApiProvider.openrouter,
    'gemini' => CodeApiProvider.gemini,
    _ => CodeApiProvider.anthropic,
  };
}

/// Persisted user configuration for the Code workspace.
@immutable
class CodeSettings {
  const CodeSettings({
    this.backend = CodeBackendKind.claudeCli,
    this.claudeModel = '',
    this.codexModel = '',
    this.apiProvider = CodeApiProvider.anthropic,
    this.apiModel = '',
    this.autoApproveEdits = true,
    this.autoApproveCommands = false,
  });

  final CodeBackendKind backend;
  final String claudeModel;
  final String codexModel;
  final CodeApiProvider apiProvider;
  final String apiModel;
  final bool autoApproveEdits;

  /// Lets OpenCode run commands and open web pages without asking. Off unless
  /// the user turns it on: text in a project's files can steer the model.
  final bool autoApproveCommands;

  String get activeModelLabel => switch (backend) {
    CodeBackendKind.claudeCli =>
      claudeModel.trim().isEmpty ? 'Default' : claudeModel.trim(),
    CodeBackendKind.codexCli =>
      codexModel.trim().isEmpty ? 'Default' : codexModel.trim(),
    CodeBackendKind.apiKey =>
      apiModel.trim().isEmpty ? apiProvider.defaultModel : apiModel.trim(),
  };

  CodeSettings copyWith({
    CodeBackendKind? backend,
    String? claudeModel,
    String? codexModel,
    CodeApiProvider? apiProvider,
    String? apiModel,
    bool? autoApproveEdits,
    bool? autoApproveCommands,
  }) {
    return CodeSettings(
      backend: backend ?? this.backend,
      claudeModel: claudeModel ?? this.claudeModel,
      codexModel: codexModel ?? this.codexModel,
      apiProvider: apiProvider ?? this.apiProvider,
      apiModel: apiModel ?? this.apiModel,
      autoApproveEdits: autoApproveEdits ?? this.autoApproveEdits,
      autoApproveCommands: autoApproveCommands ?? this.autoApproveCommands,
    );
  }

  Map<String, Object?> toJson() => {
    'backend': backend.name,
    'claudeModel': claudeModel,
    'codexModel': codexModel,
    'apiProvider': apiProvider.name,
    'apiModel': apiModel,
    'autoApproveEdits': autoApproveEdits,
    'autoApproveCommands': autoApproveCommands,
  };

  factory CodeSettings.fromJson(Map<String, Object?> json) => CodeSettings(
    backend: CodeBackendKind.fromName(json['backend'] as String?),
    claudeModel: json['claudeModel'] as String? ?? '',
    codexModel: json['codexModel'] as String? ?? '',
    apiProvider: CodeApiProvider.fromName(json['apiProvider'] as String?),
    apiModel: json['apiModel'] as String? ?? '',
    autoApproveEdits: json['autoApproveEdits'] as bool? ?? true,
    autoApproveCommands: json['autoApproveCommands'] as bool? ?? false,
  );
}

/// A local folder registered as a coding project.
@immutable
class CodeProject {
  const CodeProject({
    required this.id,
    required this.name,
    required this.path,
    required this.addedAt,
  });

  final String id;
  final String name;
  final String path;
  final DateTime addedAt;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'path': path,
    'addedAt': addedAt.toUtc().toIso8601String(),
  };

  factory CodeProject.fromJson(Map<String, Object?> json) => CodeProject(
    id: json['id'] as String? ?? '',
    name: json['name'] as String? ?? 'Project',
    path: json['path'] as String? ?? '',
    addedAt:
        DateTime.tryParse(json['addedAt'] as String? ?? '') ?? DateTime.now(),
  );
}

enum CodeToolStatus { running, done, error }

/// One tool action emitted by a coding harness (file edit, command, read, ...).
@immutable
class CodeToolEvent {
  const CodeToolEvent({
    required this.id,
    required this.name,
    required this.summary,
    this.output,
    this.status = CodeToolStatus.done,
  });

  final String id;
  final String name;
  final String summary;
  final String? output;
  final CodeToolStatus status;

  CodeToolEvent copyWith({
    String? name,
    String? summary,
    String? output,
    CodeToolStatus? status,
  }) {
    return CodeToolEvent(
      id: id,
      name: name ?? this.name,
      summary: summary ?? this.summary,
      output: output ?? this.output,
      status: status ?? this.status,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'summary': summary,
    if (output != null) 'output': output,
    'status': status.name,
  };

  factory CodeToolEvent.fromJson(Map<String, Object?> json) => CodeToolEvent(
    id: json['id'] as String? ?? '',
    name: json['name'] as String? ?? 'tool',
    summary: json['summary'] as String? ?? '',
    output: json['output'] as String?,
    status: switch (json['status'] as String?) {
      'running' => CodeToolStatus.running,
      'error' => CodeToolStatus.error,
      _ => CodeToolStatus.done,
    },
  );
}

/// One message in a coding session.
@immutable
class CodeMessage {
  const CodeMessage({
    required this.id,
    required this.role,
    required this.text,
    required this.timestamp,
    this.toolCalls = const [],
    this.isError = false,
    this.costUsd,
    this.inputTokens,
    this.outputTokens,
    this.backendLabel,
  });

  final String id;
  final String role;
  final String text;
  final DateTime timestamp;
  final List<CodeToolEvent> toolCalls;
  final bool isError;
  final double? costUsd;
  final int? inputTokens;
  final int? outputTokens;
  final String? backendLabel;

  CodeMessage copyWith({
    String? text,
    List<CodeToolEvent>? toolCalls,
    bool? isError,
    double? costUsd,
    int? inputTokens,
    int? outputTokens,
    String? backendLabel,
  }) {
    return CodeMessage(
      id: id,
      role: role,
      text: text ?? this.text,
      timestamp: timestamp,
      toolCalls: toolCalls ?? this.toolCalls,
      isError: isError ?? this.isError,
      costUsd: costUsd ?? this.costUsd,
      inputTokens: inputTokens ?? this.inputTokens,
      outputTokens: outputTokens ?? this.outputTokens,
      backendLabel: backendLabel ?? this.backendLabel,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'role': role,
    'text': text,
    'timestamp': timestamp.toUtc().toIso8601String(),
    if (toolCalls.isNotEmpty)
      'toolCalls': [for (final t in toolCalls) t.toJson()],
    if (isError) 'isError': true,
    if (costUsd != null) 'costUsd': costUsd,
    if (inputTokens != null) 'inputTokens': inputTokens,
    if (outputTokens != null) 'outputTokens': outputTokens,
    if (backendLabel != null) 'backendLabel': backendLabel,
  };

  factory CodeMessage.fromJson(Map<String, Object?> json) => CodeMessage(
    id: json['id'] as String? ?? '',
    role: json['role'] as String? ?? 'assistant',
    text: json['text'] as String? ?? '',
    timestamp:
        DateTime.tryParse(json['timestamp'] as String? ?? '') ?? DateTime.now(),
    toolCalls: [
      for (final raw in (json['toolCalls'] as List?) ?? const [])
        if (raw is Map<String, Object?>) CodeToolEvent.fromJson(raw),
    ],
    isError: json['isError'] as bool? ?? false,
    costUsd: (json['costUsd'] as num?)?.toDouble(),
    inputTokens: (json['inputTokens'] as num?)?.toInt(),
    outputTokens: (json['outputTokens'] as num?)?.toInt(),
    backendLabel: json['backendLabel'] as String?,
  );
}

/// A coding conversation scoped to a single [CodeProject].
@immutable
class CodeSession {
  const CodeSession({
    required this.id,
    required this.projectId,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
    this.externalSessionId,
    this.externalSessionBackend,
    this.messages = const [],
  });

  final String id;
  final String projectId;
  final String title;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? externalSessionId;
  final CodeBackendKind? externalSessionBackend;
  final List<CodeMessage> messages;

  CodeSession copyWith({
    String? title,
    DateTime? updatedAt,
    String? externalSessionId,
    CodeBackendKind? externalSessionBackend,
    List<CodeMessage>? messages,
  }) {
    return CodeSession(
      id: id,
      projectId: projectId,
      title: title ?? this.title,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      externalSessionId: externalSessionId ?? this.externalSessionId,
      externalSessionBackend:
          externalSessionBackend ?? this.externalSessionBackend,
      messages: messages ?? this.messages,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'projectId': projectId,
    'title': title,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    if (externalSessionId != null) 'externalSessionId': externalSessionId,
    if (externalSessionBackend != null)
      'externalSessionBackend': externalSessionBackend!.name,
    'messages': [for (final m in messages) m.toJson()],
  };

  factory CodeSession.fromJson(Map<String, Object?> json) => CodeSession(
    id: json['id'] as String? ?? '',
    projectId: json['projectId'] as String? ?? '',
    title: json['title'] as String? ?? 'New session',
    createdAt:
        DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now(),
    updatedAt:
        DateTime.tryParse(json['updatedAt'] as String? ?? '') ?? DateTime.now(),
    externalSessionId: json['externalSessionId'] as String?,
    externalSessionBackend: json['externalSessionBackend'] == null
        ? null
        : CodeBackendKind.fromName(json['externalSessionBackend'] as String?),
    messages: [
      for (final raw in (json['messages'] as List?) ?? const [])
        if (raw is Map<String, Object?>) CodeMessage.fromJson(raw),
    ],
  );
}
