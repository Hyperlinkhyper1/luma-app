import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../ai_key_store.dart';
import 'code_harness_manager.dart';
import 'code_models.dart';

/// Incremental event emitted while a headless coding CLI is running.
@immutable
class CodeRunEvent {
  const CodeRunEvent({
    this.textDelta,
    this.replaceText,
    this.toolEvent,
    this.toolResultId,
    this.toolResultOutput,
    this.toolResultError = false,
    this.sessionId,
    this.costUsd,
    this.inputTokens,
    this.outputTokens,
    this.statusMessage,
    this.downloadProgress,
    this.error,
  });

  final String? textDelta;
  final String? replaceText;
  final CodeToolEvent? toolEvent;
  final String? toolResultId;
  final String? toolResultOutput;
  final bool toolResultError;
  final String? sessionId;
  final double? costUsd;
  final int? inputTokens;
  final int? outputTokens;
  final String? statusMessage;
  final double? downloadProgress;
  final String? error;
}

/// Prepared invocation for a headless coding CLI process.
@immutable
class CodeCliCommand {
  const CodeCliCommand({
    required this.executable,
    required this.arguments,
    required this.environment,
    required this.workingDirectory,
    required this.runInShell,
  });

  final String executable;
  final List<String> arguments;
  final Map<String, String> environment;
  final String workingDirectory;
  final bool runInShell;
}

/// Runs coding prompts through headless Claude CLI, headless Codex CLI,
/// or the downloaded OpenCode open-source harness (for API keys).
class CodeRunner {
  CodeRunner({required this.harnessManager});

  final CodeHarnessManager harnessManager;
  Process? _activeProcess;

  bool get isRunning => _activeProcess != null;

  void cancel() {
    final proc = _activeProcess;
    if (proc != null) {
      proc.kill(ProcessSignal.sigterm);
      _activeProcess = null;
    }
  }

  static final _safeIdentifierPattern = RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9._:/@-]{0,159}$');

  static String _validateIdentifier(String value, String label) {
    final trimmed = value.trim();
    if (!_safeIdentifierPattern.hasMatch(trimmed)) {
      throw ArgumentError('Invalid $label: contains disallowed characters.');
    }
    return trimmed;
  }

  /// Builds the CLI command arguments and environment for [settings].
  @visibleForTesting
  static CodeCliCommand buildCommand({
    required CodeSettings settings,
    required String executable,
    required String workingDirectory,
    required String prompt,
    String? resumeSessionId,
    String? apiKey,
    String? openCodeConfigPath,
  }) {
    final safeSessionId = resumeSessionId != null && resumeSessionId.trim().isNotEmpty
        ? _validateIdentifier(resumeSessionId, 'session ID')
        : null;
    final env = <String, String>{
      'NO_COLOR': '1',
      'CI': '1',
    };
    final List<String> args;
    switch (settings.backend) {
      case CodeBackendKind.claudeCli:
        final claudeModel = settings.claudeModel.trim().isNotEmpty
            ? _validateIdentifier(settings.claudeModel, 'Claude model')
            : null;
        args = [
          '-p',
          '--output-format',
          'stream-json',
          '--verbose',
          if (settings.autoApproveEdits) ...[
            '--permission-mode',
            'acceptEdits',
          ],
          if (claudeModel != null) ...[
            '--model',
            claudeModel,
          ],
          if (safeSessionId != null) ...[
            '--resume',
            safeSessionId,
          ],
          '--',
          prompt,
        ];
      case CodeBackendKind.codexCli:
        final codexModel = settings.codexModel.trim().isNotEmpty
            ? _validateIdentifier(settings.codexModel, 'Codex model')
            : null;
        if (safeSessionId != null) {
          args = [
            'exec',
            'resume',
            safeSessionId,
            '--json',
            if (settings.autoApproveEdits) '--full-auto',
            if (codexModel != null) ...[
              '--model',
              codexModel,
            ],
            '--',
            prompt,
          ];
        } else {
          args = [
            'exec',
            '--json',
            if (settings.autoApproveEdits) '--full-auto',
            if (codexModel != null) ...[
              '--model',
              codexModel,
            ],
            '--',
            prompt,
          ];
        }
      case CodeBackendKind.apiKey:
        final provider = settings.apiProvider;
        final rawModel = settings.apiModel.trim().isEmpty
            ? provider.defaultModel
            : _validateIdentifier(settings.apiModel, 'API model');
        final fullModel = rawModel.contains('/') &&
                rawModel.startsWith('${provider.openCodeProviderId}/')
            ? rawModel
            : '${provider.openCodeProviderId}/$rawModel';
        if (apiKey != null && apiKey.isNotEmpty) {
          for (final envName in provider.envVarNames) {
            env[envName] = apiKey;
          }
        }
        env['OPENCODE_DISABLE_AUTOUPDATE'] = '1';
        if (openCodeConfigPath != null && openCodeConfigPath.isNotEmpty) {
          env['OPENCODE_CONFIG'] = openCodeConfigPath;
        }
        args = [
          'run',
          '--model',
          fullModel,
          '--format',
          'json',
          if (safeSessionId != null) ...[
            '--session',
            safeSessionId,
          ],
          '--',
          prompt,
        ];
    }
    final resolved = CodeHarnessManager.resolveDirectInvocation(
      executable,
      args,
    );
    return CodeCliCommand(
      executable: resolved.executable,
      arguments: resolved.arguments,
      environment: env,
      workingDirectory: workingDirectory,
      runInShell: false,
    );
  }

  /// Executes [prompt] in [projectPath] using [settings] and yields streaming
  /// [CodeRunEvent] updates.
  Stream<CodeRunEvent> run({
    required CodeSettings settings,
    required String projectPath,
    required String prompt,
    String? resumeSessionId,
  }) async* {
    if (!CodeHarnessManager.isDesktopSupported) {
      yield const CodeRunEvent(
        error: 'Code mode requires a desktop OS (Windows, macOS, or Linux).',
      );
      return;
    }

    if (!await Directory(projectPath).exists()) {
      yield CodeRunEvent(
        error: 'Project folder does not exist: $projectPath',
      );
      return;
    }

    String? apiKey;
    String? openCodeConfigPath;
    String? executable;

    if (settings.backend == CodeBackendKind.apiKey) {
      final keyStore = await AiKeyStore.load();
      apiKey = await keyStore.readKey(settings.apiProvider.keyStoreId);
      if (apiKey == null || apiKey.trim().isEmpty) {
        yield CodeRunEvent(
          error:
              'No ${settings.apiProvider.displayName} API key saved. Open Backend Setup to add your key.',
        );
        return;
      }
      executable = await harnessManager.resolveExecutable(
        CodeBackendKind.apiKey,
      );
      if (executable == null) {
        final progressController = StreamController<CodeRunEvent>();
        final downloadFuture = harnessManager
            .downloadOpenCode(
              onProgress: (progress, status) {
                if (!progressController.isClosed) {
                  progressController.add(
                    CodeRunEvent(
                      statusMessage: status,
                      downloadProgress: progress,
                    ),
                  );
                }
              },
            )
            .then((path) {
              executable = path;
              progressController.close();
            })
            .catchError((Object e) {
              if (!progressController.isClosed) {
                progressController.add(
                  CodeRunEvent(
                    error: 'Failed to download OpenCode harness: $e',
                  ),
                );
                progressController.close();
              }
            });
        await for (final ev in progressController.stream) {
          yield ev;
          if (ev.error != null) return;
        }
        await downloadFuture;
        if (executable == null) return;
      }
      final cfg = await harnessManager.ensureOpenCodeConfig(
        autoApproveEdits: settings.autoApproveEdits,
        autoApproveCommands: settings.autoApproveCommands,
      );
      openCodeConfigPath = cfg.path;
    } else {
      executable = await harnessManager.resolveExecutable(settings.backend);
      if (executable == null) {
        yield CodeRunEvent(
          error:
              '${settings.backend.label} is not installed. Open Backend Setup to install or sign in.',
        );
        return;
      }
    }

    final command = buildCommand(
      settings: settings,
      executable: executable!,
      workingDirectory: projectPath,
      prompt: prompt,
      resumeSessionId: resumeSessionId,
      apiKey: apiKey,
      openCodeConfigPath: openCodeConfigPath,
    );

    yield CodeRunEvent(statusMessage: 'Running ${settings.backend.label}…');

    late final Process process;
    try {
      process = await Process.start(
        command.executable,
        command.arguments,
        workingDirectory: command.workingDirectory,
        environment: command.environment,
        runInShell: command.runInShell,
      );
    } catch (e) {
      yield CodeRunEvent(
        error: 'Could not launch ${settings.backend.label}: $e',
      );
      return;
    }

    _activeProcess = process;
    final stderrBuffer = StringBuffer();
    final stderrSub = process.stderr
        .transform(utf8.decoder)
        .listen(stderrBuffer.write);

    var emittedAnyText = false;
    final rawLines = <String>[];

    try {
      await for (final line
          in process.stdout
              .transform(utf8.decoder)
              .transform(const LineSplitter())) {
        final trimmed = line.trim();
        if (trimmed.isEmpty) continue;
        final events = parseStreamLine(settings.backend, trimmed);
        if (events.isEmpty) {
          if (!trimmed.startsWith('{')) {
            rawLines.add(trimmed);
          }
          continue;
        }
        for (final ev in events) {
          if ((ev.textDelta != null && ev.textDelta!.isNotEmpty) ||
              (ev.replaceText != null && ev.replaceText!.isNotEmpty)) {
            emittedAnyText = true;
          }
          yield ev;
        }
      }

      final exitCode = await process.exitCode;
      await stderrSub.cancel();
      if (_activeProcess == process) {
        _activeProcess = null;
      }

      if (exitCode != 0 && !emittedAnyText) {
        final errText = stderrBuffer.toString().trim();
        final fallback = rawLines.join('\n').trim();
        final detail = errText.isNotEmpty
            ? errText
            : fallback.isNotEmpty
            ? fallback
            : '${settings.backend.label} exited with code $exitCode.';
        yield CodeRunEvent(error: detail);
      } else if (!emittedAnyText && rawLines.isNotEmpty) {
        yield CodeRunEvent(textDelta: rawLines.join('\n'));
      }
    } finally {
      await stderrSub.cancel();
      if (_activeProcess == process) {
        _activeProcess = null;
      }
    }
  }

  /// Parses one NDJSON line emitted by [backend].
  @visibleForTesting
  static List<CodeRunEvent> parseStreamLine(
    CodeBackendKind backend,
    String line,
  ) {
    final decoded = _tryJsonObject(line);
    if (decoded == null) return const [];
    return switch (backend) {
      CodeBackendKind.claudeCli => parseClaudeEvent(decoded),
      CodeBackendKind.codexCli => parseCodexEvent(decoded),
      CodeBackendKind.apiKey => parseOpenCodeEvent(decoded),
    };
  }

  /// Parses one Claude CLI `--output-format stream-json` object.
  @visibleForTesting
  static List<CodeRunEvent> parseClaudeEvent(Map<String, Object?> json) {
    final type = json['type'] as String? ?? '';
    final sessionId = json['session_id'] as String?;
    final out = <CodeRunEvent>[];

    if (type == 'system') {
      if (sessionId != null && sessionId.isNotEmpty) {
        out.add(CodeRunEvent(sessionId: sessionId));
      }
      return out;
    }

    if (type == 'assistant') {
      final message = json['message'];
      if (message is Map<String, Object?>) {
        final content = message['content'];
        if (content is List) {
          for (final block in content) {
            if (block is! Map<String, Object?>) continue;
            final bType = block['type'] as String? ?? '';
            if (bType == 'text') {
              final text = block['text'] as String? ?? '';
              if (text.isNotEmpty) {
                out.add(CodeRunEvent(textDelta: text, sessionId: sessionId));
              }
            } else if (bType == 'tool_use') {
              final id = block['id'] as String? ?? 'tool_${out.length}';
              final name = block['name'] as String? ?? 'Tool';
              final input = block['input'];
              out.add(
                CodeRunEvent(
                  sessionId: sessionId,
                  toolEvent: CodeToolEvent(
                    id: id,
                    name: name,
                    summary: _summarizeToolInput(name, input),
                    status: CodeToolStatus.running,
                  ),
                ),
              );
            }
          }
        }
      }
      return out;
    }

    if (type == 'user') {
      final message = json['message'];
      if (message is Map<String, Object?>) {
        final content = message['content'];
        if (content is List) {
          for (final block in content) {
            if (block is! Map<String, Object?>) continue;
            if (block['type'] == 'tool_result') {
              final id = block['tool_use_id'] as String?;
              if (id != null && id.isNotEmpty) {
                out.add(
                  CodeRunEvent(
                    toolResultId: id,
                    toolResultOutput: _stringifyOutput(block['content']),
                    toolResultError: block['is_error'] == true,
                  ),
                );
              }
            }
          }
        }
      }
      return out;
    }

    if (type == 'result') {
      final isError = json['is_error'] == true;
      final resultText = json['result'] as String? ?? '';
      final usage = json['usage'] is Map<String, Object?>
          ? json['usage'] as Map<String, Object?>
          : null;
      final cost = (json['total_cost_usd'] as num?)?.toDouble();
      final inTok = (usage?['input_tokens'] as num?)?.toInt();
      final outTok = (usage?['output_tokens'] as num?)?.toInt();
      if (isError) {
        out.add(
          CodeRunEvent(
            error: resultText.isNotEmpty ? resultText : 'Claude CLI failed.',
            sessionId: sessionId,
            costUsd: cost,
            inputTokens: inTok,
            outputTokens: outTok,
          ),
        );
      } else {
        out.add(
          CodeRunEvent(
            replaceText: resultText.isNotEmpty ? resultText : null,
            sessionId: sessionId,
            costUsd: cost,
            inputTokens: inTok,
            outputTokens: outTok,
          ),
        );
      }
      return out;
    }

    return out;
  }

  /// Parses one Codex CLI `exec --json` event object.
  @visibleForTesting
  static List<CodeRunEvent> parseCodexEvent(Map<String, Object?> json) {
    final type = json['type'] as String? ?? '';
    final out = <CodeRunEvent>[];

    if (type == 'thread.started') {
      final threadId = json['thread_id'] as String?;
      if (threadId != null && threadId.isNotEmpty) {
        out.add(CodeRunEvent(sessionId: threadId));
      }
      return out;
    }

    if (type == 'item.started' ||
        type == 'item.updated' ||
        type == 'item.completed') {
      final item = json['item'];
      if (item is! Map<String, Object?>) return out;
      final itemType = item['type'] as String? ?? '';
      final id = item['id'] as String? ?? 'codex_$itemType';
      final done = type == 'item.completed';

      if (itemType == 'agent_message') {
        final text = item['text'] as String? ?? '';
        if (done && text.isNotEmpty) {
          out.add(CodeRunEvent(textDelta: text));
        }
      } else if (itemType == 'command_execution') {
        final cmd = item['command'] as String? ?? 'command';
        final output = item['aggregated_output'] as String?;
        final exitCode = (item['exit_code'] as num?)?.toInt();
        out.add(
          CodeRunEvent(
            toolEvent: CodeToolEvent(
              id: id,
              name: 'Shell',
              summary: cmd,
              output: output == null ? null : _clip(output, 400),
              status: !done
                  ? CodeToolStatus.running
                  : (exitCode != null && exitCode != 0)
                  ? CodeToolStatus.error
                  : CodeToolStatus.done,
            ),
          ),
        );
      } else if (itemType == 'file_change') {
        final changes = item['changes'];
        final paths = <String>[];
        if (changes is List) {
          for (final c in changes) {
            if (c is Map<String, Object?> && c['path'] is String) {
              paths.add(c['path'] as String);
            }
          }
        }
        out.add(
          CodeRunEvent(
            toolEvent: CodeToolEvent(
              id: id,
              name: 'Edit',
              summary: paths.isEmpty ? 'File change' : paths.join(', '),
              status: done ? CodeToolStatus.done : CodeToolStatus.running,
            ),
          ),
        );
      }
      return out;
    }

    if (type == 'turn.completed') {
      final usage = json['usage'];
      if (usage is Map<String, Object?>) {
        out.add(
          CodeRunEvent(
            inputTokens: (usage['input_tokens'] as num?)?.toInt(),
            outputTokens: (usage['output_tokens'] as num?)?.toInt(),
          ),
        );
      }
      return out;
    }

    if (type == 'error' || type == 'turn.failed') {
      final errObj = json['error'];
      final msg = json['message'] as String? ??
          (errObj is Map<String, Object?> ? errObj['message'] as String? : null) ??
          'Codex CLI turn failed.';
      out.add(CodeRunEvent(error: msg));
      return out;
    }

    return out;
  }

  /// Parses one OpenCode CLI `run --format json` event object.
  @visibleForTesting
  static List<CodeRunEvent> parseOpenCodeEvent(Map<String, Object?> json) {
    final type = json['type'] as String? ?? '';
    final sessionId =
        json['sessionID'] as String? ?? json['session_id'] as String?;
    final part = json['part'] is Map<String, Object?>
        ? json['part'] as Map<String, Object?>
        : null;
    final out = <CodeRunEvent>[];

    if (type == 'text' && part != null) {
      final text = part['text'] as String? ?? '';
      if (text.isNotEmpty) {
        out.add(CodeRunEvent(textDelta: text, sessionId: sessionId));
      } else if (sessionId != null) {
        out.add(CodeRunEvent(sessionId: sessionId));
      }
      return out;
    }

    if (type == 'tool_use' && part != null) {
      final id =
          part['callID'] as String? ??
          part['id'] as String? ??
          'oc_tool';
      final name = part['tool'] as String? ?? 'tool';
      final state = part['state'] is Map<String, Object?>
          ? part['state'] as Map<String, Object?>
          : null;
      final stateStatus = state?['status'] as String? ?? 'completed';
      final status = switch (stateStatus) {
        'running' || 'pending' => CodeToolStatus.running,
        'error' => CodeToolStatus.error,
        _ => CodeToolStatus.done,
      };
      final summary =
          state?['title'] as String? ??
          _summarizeToolInput(name, state?['input']);
      final output = _stringifyOutput(state?['output']);
      out.add(
        CodeRunEvent(
          sessionId: sessionId,
          toolEvent: CodeToolEvent(
            id: id,
            name: name,
            summary: summary,
            output: output,
            status: status,
          ),
        ),
      );
      return out;
    }

    if (type == 'step_finish' && part != null) {
      final tokens = part['tokens'] is Map<String, Object?>
          ? part['tokens'] as Map<String, Object?>
          : null;
      out.add(
        CodeRunEvent(
          sessionId: sessionId,
          costUsd: (part['cost'] as num?)?.toDouble(),
          inputTokens: (tokens?['input'] as num?)?.toInt(),
          outputTokens: (tokens?['output'] as num?)?.toInt(),
        ),
      );
      return out;
    }

    if (type == 'error') {
      final errObj = json['error'];
      final msg = json['message'] as String? ??
          (errObj is Map<String, Object?>
              ? (errObj['message'] as String? ??
                  (errObj['data'] is Map<String, Object?>
                      ? (errObj['data'] as Map<String, Object?>)['message']
                          as String?
                      : null))
              : null) ??
          'OpenCode error.';
      out.add(CodeRunEvent(error: msg, sessionId: sessionId));
      return out;
    }

    return out;
  }

  static Map<String, Object?>? _tryJsonObject(String s) {
    if (s.isEmpty || s[0] != '{') return null;
    try {
      final v = jsonDecode(s);
      return v is Map<String, Object?> ? v : null;
    } catch (_) {
      return null;
    }
  }

  static String _summarizeToolInput(String name, Object? input) {
    if (input is Map<String, Object?>) {
      for (final key in const [
        'file_path',
        'filePath',
        'path',
        'command',
        'pattern',
        'query',
        'url',
      ]) {
        final v = input[key];
        if (v is String && v.trim().isNotEmpty) {
          return _clip(v.trim(), 120);
        }
      }
    }
    return name;
  }

  static String? _stringifyOutput(Object? raw) {
    if (raw == null) return null;
    if (raw is String) {
      final t = raw.trim();
      return t.isEmpty ? null : _clip(t, 400);
    }
    if (raw is List) {
      final parts = <String>[];
      for (final item in raw) {
        if (item is Map<String, Object?> && item['text'] is String) {
          parts.add(item['text'] as String);
        } else if (item is String) {
          parts.add(item);
        }
      }
      final joined = parts.join('\n').trim();
      return joined.isEmpty ? null : _clip(joined, 400);
    }
    return _clip(raw.toString(), 400);
  }

  static String _clip(String text, int max) {
    if (text.length <= max) return text;
    return '${text.substring(0, max - 1)}…';
  }
}
