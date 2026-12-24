import 'dart:convert';

import 'package:luma_sync_server/ai_mode_routing.dart';
import 'package:luma_sync_server/api.dart';
import 'package:test/test.dart';

void main() {
  test('a queued streaming run survives restart with its request', () {
    final job = BenchmarkGenJob(
      id: 'queued',
      kind: 'pagoda',
      sceneId: 'pagoda_demo',
      name: 'Demo',
      vendor: '',
      route: const AiModeRoute(AiUpstream.openrouter, 'demo/model'),
      prompt: 'Build the scene.',
      maxTokens: 64000,
      startedAtMs: 100,
    );
    final restored = BenchmarkGenJob.fromState(
        jsonDecode(jsonEncode(job.toState())) as Map<String, dynamic>);
    expect(restored, isNotNull);
    expect(restored!.status, 'running');
    expect(restored.phase, 'queued');
    expect(restored.prompt, job.prompt);
    expect(restored.route.model, job.route.model);
  });

  test('a batch retry survives restart with its prompt and retry count', () {
    final job = BenchmarkGenJob(
      id: 'job',
      kind: 'pagoda',
      sceneId: 'pagoda_demo',
      name: 'Demo',
      vendor: '',
      route: const AiModeRoute(AiUpstream.openrouter, 'demo/model:batch'),
      prompt: 'Build the complete scene.',
      maxTokens: 64000,
      startedAtMs: 100,
      batchStartedAtMs: 200,
      batchId: 'batch2',
      autoCompact: true,
      compactAttempt: 1,
    );
    final restored = BenchmarkGenJob.fromState(
        jsonDecode(jsonEncode(job.toState())) as Map<String, dynamic>);
    expect(restored, isNotNull);
    expect(restored!.autoCompact, isTrue);
    expect(restored.prompt, 'Build the complete scene.');
    expect(restored.compactAttempt, 1);
    expect(restored.batchId, 'batch2');
    expect(restored.batchStartedAtMs, 200);
  });

  test('a retry waiting to submit a new batch survives restart', () {
    final job = BenchmarkGenJob(
      id: 'job',
      kind: 'pagoda',
      sceneId: 'pagoda_demo',
      name: 'Demo',
      vendor: '',
      route: const AiModeRoute(AiUpstream.openrouter, 'demo/model:batch'),
      prompt: 'Build the complete scene.',
      maxTokens: 64000,
      startedAtMs: 100,
      autoCompact: true,
      compactAttempt: 1,
    )..compactFeedback = 'Missing closing </html>';
    final restored = BenchmarkGenJob.fromState(
        jsonDecode(jsonEncode(job.toState())) as Map<String, dynamic>);
    expect(restored, isNotNull);
    expect(restored!.batchId, isNull);
    expect(restored.autoCompact, isTrue);
    expect(restored.compactAttempt, 1);
    expect(restored.compactFeedback, 'Missing closing </html>');
    expect(restored.prompt, job.prompt);
  });

  test('an active streaming run survives restart and resets in-flight counts', () {
    final job = BenchmarkGenJob(
      id: 'active1',
      kind: 'pagoda',
      sceneId: 'pagoda_demo',
      name: 'Demo',
      vendor: '',
      route: const AiModeRoute(AiUpstream.openrouter, 'demo/model'),
      prompt: 'Build the scene.',
      maxTokens: 64000,
      startedAtMs: 100,
      autoCompact: true,
      compactAttempt: 1,
      priorInputTokens: 1000,
      priorOutputTokens: 500,
      priorTotalTokens: 1500,
      priorCachedTokens: 200,
    )
      ..active = true
      ..phase = 'writing'
      ..chars = 9876
      ..tokens = 4200
      ..inputTokens = 2000
      ..outputTokens = 2200
      ..cachedTokens = 300
      ..resumeFrom = '<!doctype html><html><body>'
      ..keptChars = 27
      ..thoughtSummary = 'Keep scene minimal.'
      ..thoughtSummaries = 1
      ..responsesApi = true
      ..encryptedReasoning = false;
    final state = jsonDecode(jsonEncode(job.toState())) as Map<String, dynamic>;
    expect(state['waiting'], isFalse);
    expect(state['status'], 'running');

    final restored = BenchmarkGenJob.fromState(state);
    expect(restored, isNotNull);
    expect(restored!.status, 'running');
    expect(restored.active, isFalse);
    expect(restored.prompt, job.prompt);
    expect(restored.chars, 0);
    expect(restored.tokens, 1500);
    expect(restored.inputTokens, 1000);
    expect(restored.outputTokens, 500);
    expect(restored.cachedTokens, 200);
    expect(restored.resumeFrom, '<!doctype html><html><body>');
    expect(restored.keptChars, 27);
    expect(restored.thoughtSummary, 'Keep scene minimal.');
    expect(restored.thoughtSummaries, 1);
    expect(restored.responsesApi, isTrue);
    expect(restored.encryptedReasoning, isFalse);
  });

  test('a failed non-batch run without retry state is not restored', () {
    final job = BenchmarkGenJob(
      id: 'failed1',
      kind: 'pagoda',
      sceneId: 'pagoda_demo',
      name: 'Demo',
      vendor: '',
      route: const AiModeRoute(AiUpstream.openrouter, 'demo/model'),
      prompt: 'Build the scene.',
      maxTokens: 64000,
      startedAtMs: 100,
    )..status = 'failed';
    final restored = BenchmarkGenJob.fromState(
        jsonDecode(jsonEncode(job.toState())) as Map<String, dynamic>);
    expect(restored, isNull);
  });
}
