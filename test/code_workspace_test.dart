import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/chat/code/code_harness_manager.dart';
import 'package:luma/features/chat/code/code_models.dart';
import 'package:luma/features/chat/code/code_runner.dart';
import 'package:luma/features/chat/code/code_sidebar.dart';
import 'package:luma/features/chat/code/code_store.dart';
import 'package:luma/features/chat/code/code_workspace_view.dart';
import 'package:luma/features/chat/widgets/assistant_mode_switch.dart';
import 'package:luma/l10n/app_localizations.dart';
import 'package:luma/theme/luma_theme.dart';
import 'package:path/path.dart' as p;

void main() {
  group('CodeRunner.buildCommand', () {
    test('builds headless Claude CLI args with acceptEdits and resume', () {
      final cmd = CodeRunner.buildCommand(
        settings: const CodeSettings(
          backend: CodeBackendKind.claudeCli,
          claudeModel: 'claude-sonnet-4-6',
          autoApproveEdits: true,
        ),
        executable: 'claude',
        workingDirectory: '/tmp/app',
        prompt: 'Fix tests',
        resumeSessionId: 'sess_123',
      );
      expect(cmd.executable, 'claude');
      expect(cmd.runInShell, isFalse);
      expect(
        cmd.arguments,
        containsAllInOrder([
          '-p',
          '--output-format',
          'stream-json',
          '--verbose',
          '--permission-mode',
          'acceptEdits',
          '--model',
          'claude-sonnet-4-6',
          '--resume',
          'sess_123',
          '--',
          'Fix tests',
        ]),
      );
    });

    test('builds headless Codex CLI exec and resume commands', () {
      final fresh = CodeRunner.buildCommand(
        settings: const CodeSettings(
          backend: CodeBackendKind.codexCli,
          codexModel: 'gpt-5.4',
          autoApproveEdits: true,
        ),
        executable: 'codex',
        workingDirectory: '/tmp/app',
        prompt: 'Add feature',
      );
      expect(fresh.arguments, [
        'exec',
        '--json',
        '--full-auto',
        '--model',
        'gpt-5.4',
        '--',
        'Add feature',
      ]);

      final resumed = CodeRunner.buildCommand(
        settings: const CodeSettings(
          backend: CodeBackendKind.codexCli,
          autoApproveEdits: true,
        ),
        executable: 'codex',
        workingDirectory: '/tmp/app',
        prompt: 'Continue',
        resumeSessionId: 'thr_99',
      );
      expect(resumed.arguments, [
        'exec',
        'resume',
        'thr_99',
        '--json',
        '--full-auto',
        '--',
        'Continue',
      ]);
    });

    test('builds OpenCode command with API key env and config path', () {
      final cmd = CodeRunner.buildCommand(
        settings: const CodeSettings(
          backend: CodeBackendKind.apiKey,
          apiProvider: CodeApiProvider.gemini,
          apiModel: 'gemini-2.5-pro',
        ),
        executable: '/app/opencode',
        workingDirectory: '/tmp/app',
        prompt: 'Refactor main.dart',
        resumeSessionId: 'oc_42',
        apiKey: 'AIza-secret',
        openCodeConfigPath: '/app/opencode.json',
      );
      expect(cmd.arguments, [
        'run',
        '--model',
        'google/gemini-2.5-pro',
        '--format',
        'json',
        '--session',
        'oc_42',
        '--',
        'Refactor main.dart',
      ]);
      expect(cmd.environment['GEMINI_API_KEY'], 'AIza-secret');
      expect(cmd.environment['GOOGLE_GENERATIVE_AI_API_KEY'], 'AIza-secret');
      expect(cmd.environment['OPENCODE_CONFIG'], '/app/opencode.json');
      expect(cmd.environment['OPENCODE_DISABLE_AUTOUPDATE'], '1');
      expect(cmd.runInShell, isFalse);
    });

    test('rejects invalid model IDs and refuses cmd.exe shell fallback', () {
      expect(
        () => CodeRunner.buildCommand(
          settings: const CodeSettings(
            backend: CodeBackendKind.claudeCli,
            claudeModel: 'bad model & calc',
          ),
          executable: 'claude',
          workingDirectory: '/tmp/app',
          prompt: 'hello',
        ),
        throwsArgumentError,
      );
      expect(
        () => CodeHarnessManager.resolveDirectInvocation(
          r'C:\nonexistent\codex.cmd',
          const ['exec'],
          isWindowsOverride: true,
        ),
        throwsStateError,
      );
    });
  });

  group('CodeRunner NDJSON stream parsers', () {
    test('parses Claude stream-json system, assistant, tool_result, result', () {
      final sys = CodeRunner.parseStreamLine(
        CodeBackendKind.claudeCli,
        jsonEncode({'type': 'system', 'session_id': 'c_sess_1'}),
      );
      expect(sys.single.sessionId, 'c_sess_1');

      final assistant = CodeRunner.parseStreamLine(
        CodeBackendKind.claudeCli,
        jsonEncode({
          'type': 'assistant',
          'session_id': 'c_sess_1',
          'message': {
            'content': [
              {'type': 'text', 'text': 'Editing file now.'},
              {
                'type': 'tool_use',
                'id': 'tu_1',
                'name': 'Edit',
                'input': {'file_path': 'lib/main.dart'},
              },
            ],
          },
        }),
      );
      expect(assistant.length, 2);
      expect(assistant[0].textDelta, 'Editing file now.');
      expect(assistant[1].toolEvent?.name, 'Edit');
      expect(assistant[1].toolEvent?.summary, 'lib/main.dart');
      expect(assistant[1].toolEvent?.status, CodeToolStatus.running);

      final toolRes = CodeRunner.parseStreamLine(
        CodeBackendKind.claudeCli,
        jsonEncode({
          'type': 'user',
          'message': {
            'content': [
              {
                'type': 'tool_result',
                'tool_use_id': 'tu_1',
                'content': 'Updated lib/main.dart',
                'is_error': false,
              },
            ],
          },
        }),
      );
      expect(toolRes.single.toolResultId, 'tu_1');
      expect(toolRes.single.toolResultOutput, 'Updated lib/main.dart');
      expect(toolRes.single.toolResultError, isFalse);

      final result = CodeRunner.parseStreamLine(
        CodeBackendKind.claudeCli,
        jsonEncode({
          'type': 'result',
          'is_error': false,
          'result': 'All done!',
          'session_id': 'c_sess_1',
          'total_cost_usd': 0.0125,
          'usage': {'input_tokens': 500, 'output_tokens': 120},
        }),
      );
      expect(result.single.replaceText, 'All done!');
      expect(result.single.costUsd, 0.0125);
      expect(result.single.inputTokens, 500);
      expect(result.single.outputTokens, 120);
    });

    test('parses Codex JSONL thread, command, file_change, message, usage', () {
      final started = CodeRunner.parseStreamLine(
        CodeBackendKind.codexCli,
        jsonEncode({'type': 'thread.started', 'thread_id': 'thr_abc'}),
      );
      expect(started.single.sessionId, 'thr_abc');

      final cmdDone = CodeRunner.parseStreamLine(
        CodeBackendKind.codexCli,
        jsonEncode({
          'type': 'item.completed',
          'item': {
            'id': 'item_1',
            'type': 'command_execution',
            'command': 'flutter test',
            'aggregated_output': 'All tests passed!',
            'exit_code': 0,
          },
        }),
      );
      expect(cmdDone.single.toolEvent?.name, 'Shell');
      expect(cmdDone.single.toolEvent?.summary, 'flutter test');
      expect(cmdDone.single.toolEvent?.status, CodeToolStatus.done);

      final edit = CodeRunner.parseStreamLine(
        CodeBackendKind.codexCli,
        jsonEncode({
          'type': 'item.completed',
          'item': {
            'id': 'item_2',
            'type': 'file_change',
            'changes': [
              {'path': 'lib/app.dart', 'kind': 'update'},
            ],
          },
        }),
      );
      expect(edit.single.toolEvent?.name, 'Edit');
      expect(edit.single.toolEvent?.summary, 'lib/app.dart');

      final msg = CodeRunner.parseStreamLine(
        CodeBackendKind.codexCli,
        jsonEncode({
          'type': 'item.completed',
          'item': {
            'id': 'item_3',
            'type': 'agent_message',
            'text': 'Fixed the bug.',
          },
        }),
      );
      expect(msg.single.textDelta, 'Fixed the bug.');

      final turn = CodeRunner.parseStreamLine(
        CodeBackendKind.codexCli,
        jsonEncode({
          'type': 'turn.completed',
          'usage': {'input_tokens': 300, 'output_tokens': 80},
        }),
      );
      expect(turn.single.inputTokens, 300);
      expect(turn.single.outputTokens, 80);
    });

    test('parses OpenCode JSONL text, tool_use, step_finish, error', () {
      final text = CodeRunner.parseStreamLine(
        CodeBackendKind.apiKey,
        jsonEncode({
          'type': 'text',
          'sessionID': 'ses_oc_1',
          'part': {'text': 'Checking files…'},
        }),
      );
      expect(text.single.sessionId, 'ses_oc_1');
      expect(text.single.textDelta, 'Checking files…');

      final tool = CodeRunner.parseStreamLine(
        CodeBackendKind.apiKey,
        jsonEncode({
          'type': 'tool_use',
          'sessionID': 'ses_oc_1',
          'part': {
            'callID': 'call_1',
            'tool': 'edit',
            'state': {
              'status': 'completed',
              'input': {'filePath': 'README.md'},
              'output': 'Edited README.md',
            },
          },
        }),
      );
      expect(tool.single.toolEvent?.id, 'call_1');
      expect(tool.single.toolEvent?.name, 'edit');
      expect(tool.single.toolEvent?.summary, 'README.md');
      expect(tool.single.toolEvent?.status, CodeToolStatus.done);

      final finish = CodeRunner.parseStreamLine(
        CodeBackendKind.apiKey,
        jsonEncode({
          'type': 'step_finish',
          'sessionID': 'ses_oc_1',
          'part': {
            'cost': 0.004,
            'tokens': {'input': 200, 'output': 50},
          },
        }),
      );
      expect(finish.single.costUsd, 0.004);
      expect(finish.single.inputTokens, 200);
      expect(finish.single.outputTokens, 50);
    });
  });

  group('CodeHarnessManager.pickOpenCodeAsset', () {
    const assets = [
      {'name': 'opencode-windows-x64.zip', 'browser_download_url': 'u1'},
      {'name': 'opencode-darwin-arm64.zip', 'browser_download_url': 'u2'},
      {'name': 'opencode-linux-x64.tar.gz', 'browser_download_url': 'u3'},
      {'name': 'opencode-linux-arm64.tar.gz', 'browser_download_url': 'u4'},
    ];

    test('selects matching asset for Windows, macOS, and Linux', () {
      expect(
        CodeHarnessManager.pickOpenCodeAsset(
          assets,
          isWindows: true,
          isMacOS: false,
          isLinux: false,
          isArm64: false,
        )?['name'],
        'opencode-windows-x64.zip',
      );
      expect(
        CodeHarnessManager.pickOpenCodeAsset(
          assets,
          isWindows: false,
          isMacOS: true,
          isLinux: false,
          isArm64: true,
        )?['name'],
        'opencode-darwin-arm64.zip',
      );
      expect(
        CodeHarnessManager.pickOpenCodeAsset(
          assets,
          isWindows: false,
          isMacOS: false,
          isLinux: true,
          isArm64: false,
        )?['name'],
        'opencode-linux-x64.tar.gz',
      );
    });
  });

  group('CodeStore persistence', () {
    test('persists projects, sessions, messages, and settings to disk', () async {
      final tmp = await Directory.systemTemp.createTemp('luma_code_store_');
      addTearDown(() => tmp.delete(recursive: true));
      final storeFile = File(p.join(tmp.path, 'workspace.json'));

      final store = await CodeStore.loadFromFile(storeFile);
      await store.updateSettings(
        const CodeSettings(
          backend: CodeBackendKind.apiKey,
          apiProvider: CodeApiProvider.openai,
          apiModel: 'gpt-5.4',
        ),
      );
      final proj = await store.addProject(tmp.path);
      final sess = await store.createSession(proj.id);
      await store.appendMessage(
        sess.id,
        CodeMessage(
          id: 'm1',
          role: 'user',
          text: 'Add unit tests for auth',
          timestamp: DateTime.now(),
        ),
        titleIfDefault: 'Add unit tests for auth',
      );

      final reloaded = await CodeStore.loadFromFile(storeFile);
      expect(reloaded.settings.backend, CodeBackendKind.apiKey);
      expect(reloaded.settings.apiProvider, CodeApiProvider.openai);
      expect(reloaded.projects.length, 1);
      expect(reloaded.projects.first.path, p.normalize(tmp.path));
      expect(reloaded.activeSession?.title, 'Add unit tests for auth');
      expect(reloaded.activeSession?.messages.length, 1);
    });
  });

  group('Code UI widgets', () {
    Widget host(Widget child) => MaterialApp(
      theme: LumaTheme.dark,
      localizationsDelegates: L.localizationsDelegates,
      supportedLocales: L.supportedLocales,
      home: Scaffold(body: child),
    );

    testWidgets('AssistantModeSwitch toggles between Chat, Assistant, and Code', (
      tester,
    ) async {
      var mode = AssistantMode.chat;
      await tester.pumpWidget(
        host(
          StatefulBuilder(
            builder: (context, setState) => AssistantModeSwitch(
              mode: mode,
              onChanged: (next) => setState(() => mode = next),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Chat'), findsOneWidget);
      expect(find.text('Assistant'), findsOneWidget);
      expect(find.text('Code'), findsOneWidget);

      await tester.tap(find.text('Code'));
      await tester.pumpAndSettle();
      expect(mode, AssistantMode.code);

      await tester.tap(find.text('Assistant'));
      await tester.pumpAndSettle();
      expect(mode, AssistantMode.assistant);
    });

    testWidgets('CodeWorkspaceView shows onboarding then project workspace', (
      tester,
    ) async {
      final store = await CodeStore.loadFromFile(null);
      final harness = CodeHarnessManager();
      addTearDown(() {
        store.dispose();
        harness.dispose();
      });

      await tester.pumpWidget(
        host(
          Row(
            children: [
              SizedBox(
                width: 240,
                child: CodeSidebar(store: store, harnessManager: harness),
              ),
              Expanded(
                child: CodeWorkspaceView(
                  store: store,
                  harnessManager: harness,
                ),
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Code Workspace'), findsOneWidget);
      expect(find.text('Add project folder'), findsOneWidget);

      await store.addProject('/tmp/luma_sample_proj');
      await tester.pumpAndSettle();

      expect(find.text('Ready to code in luma_sample_proj'), findsOneWidget);
      expect(find.text('Run'), findsOneWidget);
    });
  });
}
