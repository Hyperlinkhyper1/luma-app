import 'dart:convert';

import 'package:luma_sync_server/benchmark_generate.dart';
import 'package:test/test.dart';

void main() {
  test('automatic compression keeps the benchmark brief on every attempt', () {
    const brief = 'Make a complete interactive scene with a red roof.';
    expect(benchmarkAutoCompactPrompt(brief, 0), brief);
    for (final attempt in [1, 2]) {
      final prompt = benchmarkAutoCompactPrompt(brief, attempt);
      expect(prompt, contains(brief));
      expect(
          prompt.toLowerCase(), matches(RegExp(r'compact|compress|concise')));
    }
    expect(benchmarkAutoCompactPrompt(brief, 1),
        isNot(benchmarkAutoCompactPrompt(brief, 2)));
  });

  test('a retry after overthinking asks for brief planning', () {
    const brief = 'Build a pagoda.';
    final plain = benchmarkAutoCompactPrompt(brief, 1);
    final thought = benchmarkAutoCompactPrompt(brief, 1, overthought: true);
    expect(plain, isNot(contains('thinking')));
    expect(thought, contains(brief));
    expect(thought, contains('thinking'));
    expect(benchmarkAutoCompactPrompt(brief, 0, overthought: true), brief);
  });

  test('reasoning that ate the budget is told apart from a long page', () {
    expect(
        benchmarkReasoningAteBudget(
            contentChars: 0, reasoningChars: 173000, outputTokens: 65000),
        isTrue);
    expect(
        benchmarkReasoningAteBudget(
            contentChars: 7600, reasoningChars: 0, outputTokens: 65000),
        isTrue,
        reason: 'hidden reasoning: 7.6k chars cannot fill 65k tokens');
    expect(
        benchmarkReasoningAteBudget(
            contentChars: 200000, reasoningChars: 30000, outputTokens: 65000),
        isFalse,
        reason: 'the page itself filled the budget');
    expect(
        benchmarkReasoningAteBudget(
            contentChars: 200000, reasoningChars: 0, outputTokens: 0),
        isFalse);
  });

  test('compact retries step reasoning down to medium, then low', () {
    expect(benchmarkCompactRetryEffort('xhigh', 1), 'medium');
    expect(benchmarkCompactRetryEffort('medium', 2), 'low');
    expect(benchmarkCompactRetryEffort('xhigh', 2), 'low');
    expect(benchmarkCompactRetryEffort('high', 1), 'medium');
    expect(benchmarkCompactRetryEffort('medium', 1), 'low');
    expect(benchmarkCompactRetryEffort('low', 2), 'minimal');
    expect(benchmarkCompactRetryEffort('minimal', 1), isNull);
    expect(benchmarkCompactRetryEffort('none', 1), isNull);
    expect(benchmarkCompactRetryEffort(null, 1), isNull);
    expect(benchmarkCompactRetryEffort('xhigh', 0), isNull);
  });

  test('output-limit detection reads normalized and native finish reasons', () {
    for (final reason in ['length', 'MAX_TOKENS', 'max_output_tokens']) {
      for (final native in [false, true]) {
        final acc = ChatStreamAccumulator()
          ..addLine('data: ${jsonEncode({
                'choices': [
                  {
                    'delta': {'content': '<html>'},
                    'finish_reason': native ? 'stop' : reason,
                    if (native) 'native_finish_reason': reason,
                  }
                ]
              })}');
        expect(benchmarkWasTruncated(acc), isTrue,
            reason: '$reason, native=$native');
      }
    }
  });

  test('normal, filtered and unfinished replies are not output limits', () {
    for (final reason in [null, 'stop', 'content_filter', 'SAFETY']) {
      final acc = ChatStreamAccumulator()
        ..addLine('data: ${jsonEncode({
              'choices': [
                {
                  'delta': {'content': '<html>'},
                  if (reason != null) 'finish_reason': reason,
                }
              ]
            })}');
      expect(benchmarkWasTruncated(acc), isFalse, reason: '$reason');
    }
  });

  const partial = '<html>unfinished';
  const complete = '<html>complete</html>';
  String skin(String art) => '<html><body>'
      '<script type="application/json" id="weapon-skin">'
      '{"name":"Demo","materials":{"scope":{"art":$art}}}'
      '</script></body></html>';

  final cases = [
    (
      kind: 'pagoda',
      finish: 'length',
      first: partial,
      next: complete,
      feedback: null,
    ),
    (
      kind: 'pagoda',
      finish: 'stop',
      first: partial,
      next: complete,
      feedback: 'Missing closing </html>',
    ),
    (
      kind: 'weapon_skin',
      finish: 'stop',
      first: skin('[]'),
      next: skin('"<rect width=\\"8\\" height=\\"8\\"/>"'),
      feedback:
          'Use a nonempty SVG string of up to 30,000 characters for "scope.art".',
    ),
  ];
  for (final scenario in cases) {
    test('${scenario.kind} with finish reason ${scenario.finish} is retried',
        () async {
      final acc = ChatStreamAccumulator();
      var attempt = 0;
      String? feedback;
      final prompts = <String>[];
      final recorded = <String>[];
      final result = await retryBenchmarkCompacted<int>(
          acc,
          () async {
            prompts.add(benchmarkAutoCompactPrompt('Build a scene.', attempt,
                validationFeedback: feedback));
            acc.addCompletion({
              'choices': [
                {
                  'message': {
                    'content': attempt == 0 ? scenario.first : scenario.next,
                  },
                  'finish_reason': attempt == 0 ? scenario.finish : 'stop',
                }
              ]
            });
            return 200;
          },
          kind: scenario.kind,
          attempt: () => attempt,
          autoCompact: true,
          canRetry: () => true,
          isSuccess: (status) => status == 200,
          beforeRetry: (failure) async {
            expect(failure.status,
                scenario.finish == 'length' ? 'TRUNCATED' : 'INVALID_OUTPUT');
            if (failure.status == 'INVALID_OUTPUT') {
              feedback = scenario.kind == 'weapon_skin'
                  ? failure.reason
                  : failure.validation;
            }
            recorded.add(acc.content);
            attempt++;
            acc.reset();
            return true;
          });
      expect(result, 200);
      expect(prompts, hasLength(2));
      expect(prompts.first, 'Build a scene.');
      expect(prompts.last, contains('Build a scene.'));
      expect(prompts.last, contains(scenario.feedback ?? 'output limit'));
      if (scenario.feedback != null) {
        expect(prompts.last, isNot(contains('reached the model')));
      }
      expect(recorded, [scenario.first]);
      expect(acc.content, scenario.next);
    });
  }

  test('retries stop at the automatic attempt limit', () async {
    final acc = ChatStreamAccumulator();
    var attempt = 0;
    var requests = 0;
    await retryBenchmarkCompacted<int>(
        acc,
        () async {
          requests++;
          acc.addCompletion({
            'choices': [
              {
                'message': {'content': '<html>attempt $attempt'},
                'finish_reason': 'stop',
              }
            ]
          });
          return 200;
        },
        kind: 'pagoda',
        attempt: () => attempt,
        autoCompact: true,
        canRetry: () => true,
        isSuccess: (status) => status == 200,
        beforeRetry: (_) async {
          attempt++;
          acc.reset();
          return true;
        });
    expect(requests, 3);
    expect(acc.content, '<html>attempt 2');
  });

  test('only eligible, incomplete pages launch a validation retry', () async {
    for (final condition in [
      'explicit',
      'http',
      'error',
      'cancelled',
      'complete',
      'no page',
      'filtered',
    ]) {
      final acc = ChatStreamAccumulator();
      var requests = 0;
      final output = switch (condition) {
        'complete' => complete,
        'no page' => 'Sorry.',
        _ => partial,
      };
      await retryBenchmarkCompacted<int>(acc, () async {
        requests++;
        acc.addCompletion({
          if (condition == 'error') 'error': {'message': 'Provider failed'},
          'choices': [
            {
              'message': {'content': output},
              'finish_reason': 'stop',
              if (condition == 'filtered') 'native_finish_reason': 'SAFETY',
            }
          ]
        });
        return condition == 'http' ? 503 : 200;
      },
          kind: 'pagoda',
          attempt: () => 0,
          autoCompact: condition != 'explicit',
          canRetry: () => condition != 'cancelled',
          isSuccess: (status) => status == 200,
          beforeRetry: (_) async => fail('unexpected retry: $condition'));
      expect(requests, 1, reason: condition);
      expect(acc.content, output, reason: condition);
    }
  });
}
