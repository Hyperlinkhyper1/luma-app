import 'dart:convert';
import 'dart:io';

import 'package:luma_sync_server/document_benchmarks.dart';
import 'package:luma_sync_server/tool_benchmarks.dart';
import 'package:test/test.dart';

void main() {
  test('agentToolPrompt covers direct and ScaleDown Longitude runs', () {
    final direct = agentToolPrompt('Launch Longitude', scaleDown: false);
    expect(direct, contains('luma-tool <tool_name>'));
    expect(direct, contains('## list_sources'));
    expect(direct, contains('## finish'));
    expect(direct, contains('Launch Longitude'));

    final sd = agentToolPrompt('Launch Longitude', scaleDown: true);
    expect(sd, contains('luma-tool step'));
    expect(sd, contains('### Step'));
    expect(sd, contains('Launch Longitude'));
  });

  test('ToolBenchmarkRun executes bridged agent tool calls and records replay',
      () async {
    final dir = await Directory.systemTemp.createTemp('luma_agent_tools_');
    addTearDown(() => dir.delete(recursive: true));
    final run = ToolBenchmarkRun(
      kind: kTransitLaunch,
      prompt: 'Launch Longitude',
      workspace: ToolWorkspace(
        documents: DocumentRunner(dir.path),
        film: FilmRenderer(Uri.parse('http://127.0.0.1:1/film')),
        recorder: ReplayRecorder(),
      ),
      stopped: () => false,
      ask: (_, __, ___) async => throw StateError('API ask not used for agent'),
    );

    final list = await run.runAgentToolCall('list_sources', '{}');
    expect(list.ok, isTrue);
    expect(list.finished, isFalse);
    expect(list.answer, contains('company'));
    expect(list.answer, contains('late-changes'));

    final bad = await run.runAgentToolCall('read_source', '{not json');
    expect(bad.ok, isFalse);
    expect(bad.answer, contains('not valid JSON'));

    final created = await run.runAgentToolCall(
      'create_file',
      jsonEncode({
        'file': 'poster.svg',
        'title': 'Longitude Poster',
        'theme': {
          'colors': {'midnight': '#0B1D3A'},
          'heading_font': 'Cambria',
          'body_font': 'Calibri',
        },
      }),
    );
    expect(created.ok, isTrue);

    final wrote = await run.runAgentToolCall(
      'write_file',
      jsonEncode({
        'file': 'poster.svg',
        'content': '<svg xmlns="http://www.w3.org/2000/svg"></svg>',
      }),
    );
    expect(wrote.ok, isTrue);
    expect(run.workspace.files['poster.svg']?.empty, isFalse);
    expect(run.recorder.calls.length, 4);
    expect(run.transcript, contains('list_sources'));
    expect(run.transcript, contains('poster.svg'));
  });

  test('ToolBenchmarkRun executes bridged ScaleDown steps', () async {
    final dir = await Directory.systemTemp.createTemp('luma_agent_sd_');
    addTearDown(() => dir.delete(recursive: true));
    final run = ToolBenchmarkRun(
      kind: kScaleDownTransit,
      prompt: 'Launch Longitude',
      workspace: ToolWorkspace(
        documents: DocumentRunner(dir.path),
        film: FilmRenderer(Uri.parse('http://127.0.0.1:1/film')),
        recorder: ReplayRecorder(),
      ),
      stopped: () => false,
      ask: (_, __, ___) async => throw StateError('API ask not used for agent'),
      toolcall: (model, instruction, text, tools) async =>
          const ToolcallAnswer('list_sources', {}),
    );

    final bad = await run.runAgentStep('Just plain text with no step heading.');
    expect(bad.ok, isFalse);
    expect(bad.answer, contains('### Step'));

    final good = await run.runAgentStep('### Step\nList all available sources.');
    expect(good.ok, isTrue);
    expect(good.answer, contains('list_sources'));
    expect(good.answer, contains('company'));
  });
}
