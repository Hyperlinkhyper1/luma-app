import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../../../app/widgets.dart';
import '../../../theme/luma_theme.dart';
import '../widgets/chat_markdown.dart';
import 'code_harness_manager.dart';
import 'code_models.dart';
import 'code_runner.dart';
import 'code_setup_dialog.dart';
import 'code_store.dart';

/// Main workspace view for the Code tab in the Assistant bar.
class CodeWorkspaceView extends StatefulWidget {
  const CodeWorkspaceView({
    super.key,
    required this.store,
    required this.harnessManager,
  });

  final CodeStore store;
  final CodeHarnessManager harnessManager;

  @override
  State<CodeWorkspaceView> createState() => _CodeWorkspaceViewState();
}

class _CodeWorkspaceViewState extends State<CodeWorkspaceView> {
  late final CodeRunner _runner = CodeRunner(
    harnessManager: widget.harnessManager,
  );
  final TextEditingController _composer = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final FocusNode _composerFocus = FocusNode();

  bool _running = false;
  String? _statusMessage;
  double? _downloadProgress;
  bool _filesOpen = false;
  int _filesRefreshTick = 0;
  StreamSubscription<CodeRunEvent>? _runSub;

  @override
  void dispose() {
    _runSub?.cancel();
    _runner.cancel();
    _composer.dispose();
    _scroll.dispose();
    _composerFocus.dispose();
    super.dispose();
  }

  Future<void> _pickFolder() async {
    final path = await FilePicker.getDirectoryPath(
      dialogTitle: 'Select coding project folder',
    );
    if (path == null || path.trim().isEmpty) return;
    await widget.store.addProject(path);
  }

  void _openSetup() {
    showCodeSetupDialog(
      context,
      store: widget.store,
      harnessManager: widget.harnessManager,
    );
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _send() async {
    final text = _composer.text.trim();
    if (text.isEmpty || _running) return;
    final project = widget.store.activeProject;
    if (project == null) return;

    _composer.clear();
    var session = widget.store.activeSession;
    if (session == null || session.projectId != project.id) {
      session = await widget.store.createSession(project.id, title: text);
    }
    final sessionId = session.id;
    final settings = widget.store.settings;

    final userMsg = CodeMessage(
      id: 'u_${DateTime.now().microsecondsSinceEpoch}',
      role: 'user',
      text: text,
      timestamp: DateTime.now(),
    );
    await widget.store.appendMessage(sessionId, userMsg, titleIfDefault: text);

    final assistantMsgId = 'a_${DateTime.now().microsecondsSinceEpoch}';
    var assistantMsg = CodeMessage(
      id: assistantMsgId,
      role: 'assistant',
      text: '',
      timestamp: DateTime.now(),
      backendLabel: settings.backend == CodeBackendKind.apiKey
          ? 'OpenCode · ${settings.apiProvider.displayName}'
          : settings.backend.label,
    );
    await widget.store.appendMessage(sessionId, assistantMsg);
    _scrollToBottom();

    final resumeId = session.externalSessionBackend == settings.backend
        ? session.externalSessionId
        : null;
    String? latestExternalSessionId = resumeId;

    setState(() {
      _running = true;
      _statusMessage = 'Starting ${settings.backend.label}…';
      _downloadProgress = null;
    });

    final textBuf = StringBuffer();
    final tools = <CodeToolEvent>[];

    _runSub = _runner
        .run(
          settings: settings,
          projectPath: project.path,
          prompt: text,
          resumeSessionId: resumeId,
        )
        .listen(
          (event) {
            if (!mounted) return;
            if (event.statusMessage != null) {
              setState(() {
                _statusMessage = event.statusMessage;
                _downloadProgress = event.downloadProgress;
              });
            }
            if (event.sessionId != null && event.sessionId!.isNotEmpty) {
              latestExternalSessionId = event.sessionId;
            }
            var changed = false;
            if (event.textDelta != null && event.textDelta!.isNotEmpty) {
              if (textBuf.isNotEmpty &&
                  !textBuf.toString().endsWith('\n') &&
                  !event.textDelta!.startsWith('\n')) {
                textBuf.write('\n');
              }
              textBuf.write(event.textDelta);
              changed = true;
            }
            if (event.replaceText != null && event.replaceText!.isNotEmpty) {
              textBuf
                ..clear()
                ..write(event.replaceText);
              changed = true;
            }
            if (event.toolEvent != null) {
              final incoming = event.toolEvent!;
              final idx = tools.indexWhere((t) => t.id == incoming.id);
              if (idx >= 0) {
                tools[idx] = incoming;
              } else {
                tools.add(incoming);
              }
              changed = true;
            }
            if (event.toolResultId != null) {
              final idx = tools.indexWhere((t) => t.id == event.toolResultId);
              if (idx >= 0) {
                tools[idx] = tools[idx].copyWith(
                  output: event.toolResultOutput ?? tools[idx].output,
                  status: event.toolResultError
                      ? CodeToolStatus.error
                      : CodeToolStatus.done,
                );
                changed = true;
              }
            }
            if (event.error != null) {
              if (textBuf.isNotEmpty) textBuf.write('\n\n');
              textBuf.write(event.error);
              assistantMsg = assistantMsg.copyWith(
                text: textBuf.toString(),
                toolCalls: List.of(tools),
                isError: true,
                costUsd: event.costUsd ?? assistantMsg.costUsd,
                inputTokens: event.inputTokens ?? assistantMsg.inputTokens,
                outputTokens: event.outputTokens ?? assistantMsg.outputTokens,
              );
              changed = true;
            } else if (changed ||
                event.costUsd != null ||
                event.inputTokens != null ||
                event.outputTokens != null) {
              assistantMsg = assistantMsg.copyWith(
                text: textBuf.toString(),
                toolCalls: List.of(tools),
                costUsd: event.costUsd ?? assistantMsg.costUsd,
                inputTokens: event.inputTokens ?? assistantMsg.inputTokens,
                outputTokens: event.outputTokens ?? assistantMsg.outputTokens,
              );
              changed = true;
            }
            if (changed) {
              widget.store.updateMessage(
                sessionId,
                assistantMsg,
                externalSessionId: latestExternalSessionId,
                externalSessionBackend: settings.backend,
              );
              _scrollToBottom();
            }
          },
          onError: (Object e) {
            if (!mounted) return;
            assistantMsg = assistantMsg.copyWith(
              text: textBuf.isEmpty ? '$e' : '${textBuf.toString()}\n\n$e',
              isError: true,
            );
            widget.store.updateMessage(
              sessionId,
              assistantMsg,
              externalSessionId: latestExternalSessionId,
              externalSessionBackend: settings.backend,
              persist: true,
            );
            setState(() {
              _running = false;
              _statusMessage = null;
              _downloadProgress = null;
            });
          },
          onDone: () {
            if (!mounted) return;
            final finalizedTools = [
              for (final t in tools)
                t.status == CodeToolStatus.running
                    ? t.copyWith(status: CodeToolStatus.done)
                    : t,
            ];
            assistantMsg = assistantMsg.copyWith(
              text: textBuf.isEmpty && !assistantMsg.isError
                  ? '(Completed with no text output)'
                  : textBuf.toString(),
              toolCalls: finalizedTools,
            );
            widget.store.updateMessage(
              sessionId,
              assistantMsg,
              externalSessionId: latestExternalSessionId,
              externalSessionBackend: settings.backend,
              persist: true,
            );
            setState(() {
              _running = false;
              _statusMessage = null;
              _downloadProgress = null;
              _filesRefreshTick++;
            });
          },
        );
  }

  void _stop() {
    _runner.cancel();
    _runSub?.cancel();
    setState(() {
      _running = false;
      _statusMessage = null;
      _downloadProgress = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!CodeHarnessManager.isDesktopSupported) {
      return const Center(
        child: LumaEmptyState(
          icon: Icons.terminal_rounded,
          title: 'Code runs on desktop',
          subtitle:
              'Headless Claude CLI, Codex CLI, and OpenCode run locally on Windows, macOS, and Linux.',
        ),
      );
    }

    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final project = widget.store.activeProject;
        if (project == null) {
          return _buildOnboarding(context);
        }
        return _buildProjectWorkspace(context, project);
      },
    );
  }

  Widget _buildOnboarding(BuildContext context) {
    final luma = context.luma;
    final settings = widget.store.settings;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: luma.accentSubtle,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: luma.accent.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Icon(
                    Icons.terminal_rounded,
                    color: luma.accent,
                    size: 26,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Code Workspace',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Add a local project folder and edit files using headless Claude CLI, headless Codex CLI, or your own API key via the OpenCode open-source harness.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: luma.textSecondary,
                  fontSize: 13.5,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 22),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 10,
                runSpacing: 10,
                children: [
                  FilledButton.icon(
                    onPressed: _pickFolder,
                    icon: const Icon(Icons.create_new_folder_outlined, size: 18),
                    label: const Text('Add project folder'),
                    style: FilledButton.styleFrom(
                      backgroundColor: luma.accent,
                      foregroundColor: luma.onAccent,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 12,
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _openSetup,
                    icon: const Icon(Icons.tune_rounded, size: 17),
                    label: Text(settings.backend.label),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: luma.textPrimary,
                      side: BorderSide(color: luma.border),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: luma.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: luma.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Supported Backends',
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final kind in CodeBackendKind.values)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          children: [
                            Icon(
                              settings.backend == kind
                                  ? Icons.radio_button_checked_rounded
                                  : Icons.radio_button_unchecked_rounded,
                              size: 15,
                              color: settings.backend == kind
                                  ? luma.accent
                                  : luma.textMuted,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${kind.label} — ${kind.subtitle}',
                                style: TextStyle(
                                  color: luma.textSecondary,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProjectWorkspace(BuildContext context, CodeProject project) {
    final luma = context.luma;
    final settings = widget.store.settings;
    final session = widget.store.activeSession;
    final messages = (session != null && session.projectId == project.id)
        ? session.messages
        : const <CodeMessage>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: luma.border)),
          ),
          child: LumaResponsiveRow(
            breakpoint: 520,
            primary: Row(
              children: [
                Icon(Icons.folder_open_rounded, size: 17, color: luma.accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        project.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: luma.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        project.path,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: luma.textMuted, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            trailing: Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: _openSetup,
                  icon: Icon(
                    Icons.terminal_rounded,
                    size: 14,
                    color: luma.accent,
                  ),
                  label: Text(
                    settings.backend == CodeBackendKind.apiKey
                        ? 'API Key · ${settings.apiProvider.displayName}'
                        : settings.backend.label,
                    style: TextStyle(color: luma.textPrimary, fontSize: 12),
                  ),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    side: BorderSide(color: luma.border),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'New session in ${project.name}',
                  visualDensity: VisualDensity.compact,
                  onPressed: _running
                      ? null
                      : () => widget.store.createSession(project.id),
                  icon: Icon(
                    Icons.add_comment_outlined,
                    size: 18,
                    color: luma.textSecondary,
                  ),
                ),
                IconButton(
                  tooltip: _filesOpen
                      ? 'Hide project files'
                      : 'Browse project files',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => _filesOpen = !_filesOpen),
                  icon: Icon(
                    Icons.account_tree_outlined,
                    size: 18,
                    color: _filesOpen ? luma.accent : luma.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: messages.isEmpty
                          ? _buildSessionEmpty(context, project, settings)
                          : ListView.builder(
                              controller: _scroll,
                              padding: const EdgeInsets.fromLTRB(
                                20,
                                16,
                                20,
                                20,
                              ),
                              itemCount: messages.length,
                              itemBuilder: (context, index) => _MessageTile(
                                message: messages[index],
                                running:
                                    _running && index == messages.length - 1,
                              ),
                            ),
                    ),
                    if (_running && _statusMessage != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: luma.surface,
                          border: Border(top: BorderSide(color: luma.border)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                SizedBox(
                                  width: 13,
                                  height: 13,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: luma.accent,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    _statusMessage!,
                                    style: TextStyle(
                                      color: luma.textSecondary,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (_downloadProgress != null) ...[
                              const SizedBox(height: 6),
                              LinearProgressIndicator(
                                value: _downloadProgress,
                                color: luma.accent,
                                backgroundColor: luma.background,
                              ),
                            ],
                          ],
                        ),
                      ),
                    _buildComposer(context, project, settings),
                  ],
                ),
              ),
              if (_filesOpen) ...[
                VerticalDivider(width: 1, color: luma.border),
                SizedBox(
                  width: 300,
                  child: _ProjectFilesPane(
                    key: ValueKey('${project.path}_$_filesRefreshTick'),
                    rootPath: project.path,
                    onRefresh: () => setState(() => _filesRefreshTick++),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSessionEmpty(
    BuildContext context,
    CodeProject project,
    CodeSettings settings,
  ) {
    final luma = context.luma;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.code_rounded, size: 32, color: luma.accent),
              const SizedBox(height: 12),
              Text(
                'Ready to code in ${project.name}',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Running via ${settings.backend.label}'
                '${settings.backend == CodeBackendKind.apiKey ? ' (${settings.apiProvider.displayName})' : ''}. '
                'Ask the agent to inspect, refactor, fix bugs, or add features directly in this folder.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: luma.textSecondary,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildComposer(
    BuildContext context,
    CodeProject project,
    CodeSettings settings,
  ) {
    final luma = context.luma;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
            decoration: BoxDecoration(
              color: luma.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: luma.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Focus(
                  onKeyEvent: (_, event) {
                    if (event is KeyDownEvent &&
                        event.logicalKey == LogicalKeyboardKey.enter &&
                        !HardwareKeyboard.instance.isShiftPressed) {
                      _send();
                      return KeyEventResult.handled;
                    }
                    return KeyEventResult.ignored;
                  },
                  child: TextField(
                    controller: _composer,
                    focusNode: _composerFocus,
                    minLines: 1,
                    maxLines: 6,
                    enabled: !_running,
                    style: TextStyle(
                      color: luma.textPrimary,
                      fontSize: 14,
                      height: 1.4,
                    ),
                    cursorColor: luma.accent,
                    decoration: InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      hintText: 'Ask ${settings.backend.shortLabel} to edit ${project.name}…',
                      hintStyle: TextStyle(color: luma.textMuted, fontSize: 14),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: _openSetup,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 3,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.terminal_rounded,
                              size: 13,
                              color: luma.textMuted,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              '${settings.backend.label} · ${settings.activeModelLabel}',
                              style: TextStyle(
                                color: luma.textMuted,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Spacer(),
                    if (_running)
                      FilledButton.icon(
                        onPressed: _stop,
                        icon: const Icon(Icons.stop_rounded, size: 16),
                        label: const Text('Stop'),
                        style: FilledButton.styleFrom(
                          backgroundColor: luma.danger,
                          foregroundColor: Colors.white,
                          visualDensity: VisualDensity.compact,
                        ),
                      )
                    else
                      FilledButton.icon(
                        onPressed: _send,
                        icon: const Icon(Icons.arrow_upward_rounded, size: 16),
                        label: const Text('Run'),
                        style: FilledButton.styleFrom(
                          backgroundColor: luma.accent,
                          foregroundColor: luma.onAccent,
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MessageTile extends StatelessWidget {
  const _MessageTile({required this.message, required this.running});

  final CodeMessage message;
  final bool running;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final isUser = message.role == 'user';

    if (isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 620),
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: luma.surfaceHover,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: luma.border),
          ),
          child: SelectableText(
            message.text,
            style: TextStyle(
              color: luma.textPrimary,
              fontSize: 14,
              height: 1.45,
            ),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (message.backendLabel != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Icon(Icons.terminal_rounded, size: 13, color: luma.accent),
                  const SizedBox(width: 6),
                  Text(
                    message.backendLabel!,
                    style: TextStyle(
                      color: luma.textMuted,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          if (message.toolCalls.isNotEmpty) ...[
            for (final tool in message.toolCalls) _ToolCallCard(tool: tool),
            const SizedBox(height: 8),
          ],
          if (message.text.isNotEmpty)
            ChatMarkdown(
              source: message.text,
              color: message.isError ? luma.danger : null,
            )
          else if (running)
            Text(
              'Working…',
              style: TextStyle(color: luma.textMuted, fontSize: 13),
            ),
          if (message.inputTokens != null ||
              message.outputTokens != null ||
              message.costUsd != null) ...[
            const SizedBox(height: 6),
            Text(
              [
                if (message.inputTokens != null)
                  '${message.inputTokens} in',
                if (message.outputTokens != null)
                  '${message.outputTokens} out',
                if (message.costUsd != null && message.costUsd! > 0)
                  '\$${message.costUsd!.toStringAsFixed(4)}',
              ].join(' · '),
              style: TextStyle(color: luma.textMuted, fontSize: 11.5),
            ),
          ],
        ],
      ),
    );
  }
}

class _ToolCallCard extends StatefulWidget {
  const _ToolCallCard({required this.tool});

  final CodeToolEvent tool;

  @override
  State<_ToolCallCard> createState() => _ToolCallCardState();
}

class _ToolCallCardState extends State<_ToolCallCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final tool = widget.tool;
    final hasOutput = tool.output != null && tool.output!.isNotEmpty;
    final iconColor = switch (tool.status) {
      CodeToolStatus.running => luma.accent,
      CodeToolStatus.done => luma.success,
      CodeToolStatus.error => luma.danger,
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: luma.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: luma.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: hasOutput
                ? () => setState(() => _expanded = !_expanded)
                : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              child: Row(
                children: [
                  if (tool.status == CodeToolStatus.running)
                    SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.8,
                        color: iconColor,
                      ),
                    )
                  else
                    Icon(
                      tool.status == CodeToolStatus.error
                          ? Icons.error_outline_rounded
                          : Icons.check_circle_outline_rounded,
                      size: 14,
                      color: iconColor,
                    ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: luma.background,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      tool.name,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        fontFamily: 'Consolas',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      tool.summary,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: luma.textSecondary,
                        fontSize: 12,
                        fontFamily: 'Consolas',
                      ),
                    ),
                  ),
                  if (hasOutput)
                    Icon(
                      _expanded
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      size: 16,
                      color: luma.textMuted,
                    ),
                ],
              ),
            ),
          ),
          if (_expanded && hasOutput)
            Container(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
              decoration: BoxDecoration(
                color: luma.background,
                border: Border(top: BorderSide(color: luma.border)),
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(8),
                ),
              ),
              child: SelectableText(
                tool.output!,
                style: TextStyle(
                  color: luma.textSecondary,
                  fontSize: 11.5,
                  fontFamily: 'Consolas',
                  height: 1.4,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ProjectFilesPane extends StatefulWidget {
  const _ProjectFilesPane({
    super.key,
    required this.rootPath,
    required this.onRefresh,
  });

  final String rootPath;
  final VoidCallback onRefresh;

  @override
  State<_ProjectFilesPane> createState() => _ProjectFilesPaneState();
}

class _ProjectFilesPaneState extends State<_ProjectFilesPane> {
  late String _currentDir = widget.rootPath;
  List<FileSystemEntity> _entries = const [];
  String? _selectedFilePath;
  String? _selectedFileContent;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadDir(_currentDir);
  }

  Future<void> _loadDir(String dirPath) async {
    setState(() {
      _loading = true;
      _currentDir = dirPath;
    });
    try {
      final list = await Directory(dirPath).list().toList();
      list.removeWhere((e) {
        final name = p.basename(e.path);
        return name == '.git' || name == 'node_modules' || name == '.dart_tool';
      });
      list.sort((a, b) {
        final aDir = a is Directory ? 0 : 1;
        final bDir = b is Directory ? 0 : 1;
        if (aDir != bDir) return aDir.compareTo(bDir);
        return p
            .basename(a.path)
            .toLowerCase()
            .compareTo(p.basename(b.path).toLowerCase());
      });
      if (!mounted) return;
      setState(() {
        _entries = list;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _entries = const [];
        _loading = false;
      });
    }
  }

  Future<void> _openFile(File file) async {
    try {
      final len = await file.length();
      if (len > 256 * 1024) {
        setState(() {
          _selectedFilePath = file.path;
          _selectedFileContent =
              'File too large to preview (${(len / 1024).toStringAsFixed(0)} KB).';
        });
        return;
      }
      final text = await file.readAsString();
      if (!mounted) return;
      setState(() {
        _selectedFilePath = file.path;
        _selectedFileContent = text;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _selectedFilePath = file.path;
        _selectedFileContent = 'Could not read file: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final canGoUp =
        p.normalize(_currentDir).toLowerCase() !=
        p.normalize(widget.rootPath).toLowerCase();

    return Container(
      color: luma.surface.withValues(alpha: 0.6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
            child: Row(
              children: [
                if (_selectedFilePath != null)
                  IconButton(
                    tooltip: 'Back to files',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => setState(() {
                      _selectedFilePath = null;
                      _selectedFileContent = null;
                    }),
                    icon: Icon(
                      Icons.arrow_back_rounded,
                      size: 16,
                      color: luma.textSecondary,
                    ),
                  )
                else if (canGoUp)
                  IconButton(
                    tooltip: 'Parent folder',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _loadDir(p.dirname(_currentDir)),
                    icon: Icon(
                      Icons.arrow_upward_rounded,
                      size: 16,
                      color: luma.textSecondary,
                    ),
                  ),
                Expanded(
                  child: Text(
                    _selectedFilePath != null
                        ? p.basename(_selectedFilePath!)
                        : p.relative(_currentDir, from: widget.rootPath) == '.'
                        ? 'Files'
                        : p.relative(_currentDir, from: widget.rootPath),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: luma.textPrimary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh',
                  visualDensity: VisualDensity.compact,
                  onPressed: widget.onRefresh,
                  icon: Icon(
                    Icons.refresh_rounded,
                    size: 16,
                    color: luma.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: luma.border),
          Expanded(
            child: _selectedFilePath != null
                ? SingleChildScrollView(
                    padding: const EdgeInsets.all(10),
                    child: SelectableText(
                      _selectedFileContent ?? '',
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 11.5,
                        fontFamily: 'Consolas',
                        height: 1.45,
                      ),
                    ),
                  )
                : _loading
                ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    itemCount: _entries.length,
                    itemBuilder: (context, index) {
                      final entry = _entries[index];
                      final isDir = entry is Directory;
                      return InkWell(
                        onTap: () {
                          if (isDir) {
                            _loadDir(entry.path);
                          } else if (entry is File) {
                            _openFile(entry);
                          }
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                isDir
                                    ? Icons.folder_outlined
                                    : Icons.description_outlined,
                                size: 15,
                                color: isDir ? luma.accent : luma.textMuted,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  p.basename(entry.path),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: luma.textSecondary,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
