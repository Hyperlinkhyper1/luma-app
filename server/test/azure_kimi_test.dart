import 'dart:convert';

import 'package:luma_sync_server/azure_continuation.dart';
import 'package:luma_sync_server/benchmark_generate.dart';
import 'package:test/test.dart';

String _chunk(String content, {String? finish, Map<String, int>? usage}) =>
    'data: ${jsonEncode({
          'choices': [
            {
              'delta': {'content': content},
              if (finish != null) 'finish_reason': finish,
            }
          ],
          if (usage != null) 'usage': usage,
        })}';

/// Streams [content] into [acc] as one piece ending with [finish].
void _stream(ChatStreamAccumulator acc, String content, String finish,
    {int output = 1000}) {
  acc.addLine(_chunk(content));
  acc.addLine(_chunk('', finish: finish, usage: {
    'prompt_tokens': 3000,
    'completion_tokens': output,
    'total_tokens': 3000 + output,
  }));
  acc.addLine('data: [DONE]');
}

String _lines(String prefix, int count) =>
    [for (var i = 0; i < count; i++) '  const $prefix$i = makeThing($i);']
        .join('\n');

void main() {
  group('reasoning effort on Azure', () {
    test('Kimi gets the nearest value it accepts, ties going up', () {
      expect(azureReasoningEffort('Kimi-K2.6', 'xhigh'), 'max');
      expect(azureReasoningEffort('kimi-k2.6', 'high'), 'high');
      expect(azureReasoningEffort('kimi-k2.6', 'medium'), 'medium');
      expect(azureReasoningEffort('kimi-k2.6', 'low'), 'low');
      expect(azureReasoningEffort('kimi-k2.6', 'minimal'), 'low');
      expect(azureReasoningEffort('kimi-k2.6', 'none'), 'none');
      expect(azureReasoningEffort('kimi-k2.6', null), isNull);
      expect(azureReasoningEffort('kimi-k2.6', ''), isNull);
    });

    test('other deployments keep the effort until a refusal says more', () {
      expect(azureReasoningEffort('gpt-5-mini', 'xhigh'), 'xhigh');
      expect(azureReasoningEffort('DeepSeek-V4', 'minimal'), 'minimal');
      expect(
          azureReasoningEffort('gpt-5-mini', 'xhigh',
              accepted: ['low', 'medium', 'high']),
          'high');
      expect(
          azureReasoningEffort('DeepSeek-V4', 'high', accepted: const []),
          isNull);
      expect(nearestReasoningEffort('auto', ['low', 'high']), isNull);
      expect(nearestReasoningEffort('High', ['low', 'high']), 'high');
    });

    test('reads the accepted values out of the sglang literal_error', () {
      final body = jsonEncode({
        'error': {
          'message': "1 validation error: {'type': 'literal_error', 'loc': "
              "('body', 'reasoning_effort'), 'msg': \"Input should be "
              "'none', 'low', 'medium', 'high' or 'max'\", 'input': 'xhigh', "
              "'ctx': {'expected': \"'none', 'low', 'medium', 'high' or "
              "'max'\"}}",
          'code': 400,
        }
      });
      final choices = reasoningEffortChoicesFromError(body);
      expect(choices, ['none', 'low', 'medium', 'high', 'max']);
      expect(azureReasoningEffort('some-model', 'xhigh', accepted: choices),
          'max');
    });

    test('reads OpenAI\'s wording, a refused field and unrelated errors', () {
      expect(
          reasoningEffortChoicesFromError(
              "Unsupported value: 'reasoning_effort' does not support 'xhigh' "
              "with this model. Supported values are: 'low', 'medium', and "
              "'high'."),
          ['low', 'medium', 'high']);
      expect(
          reasoningEffortChoicesFromError(
              'Unrecognized request argument supplied: reasoning_effort'),
          isEmpty);
      expect(
          reasoningEffortChoicesFromError(
              "{'type': 'extra_forbidden', 'loc': ('body', 'reasoning_effort'),"
              " 'msg': 'Extra inputs are not permitted'}"),
          isEmpty);
      expect(reasoningEffortChoicesFromError('max_tokens is too large'),
          isNull);
    });

    test('follow-up requests think at low at most', () {
      expect(azureContinuationEffort('xhigh'), 'low');
      expect(azureContinuationEffort('high'), 'low');
      expect(azureContinuationEffort(null), 'low');
      expect(azureContinuationEffort('minimal'), 'minimal');
      expect(azureContinuationEffort('none'), 'none');
      expect(azureReasoningEffort('kimi-k2.6', azureContinuationEffort(null)),
          'low');
    });
  });

  group('stitching a continuation', () {
    test('appends a clean continuation as is', () {
      final r = stitchBenchmarkContinuation(
          '<!doctype html><html><body>\n<p>one</p>\n', '<p>two</p>\n</html>');
      expect(r.text, '<!doctype html><html><body>\n<p>one</p>\n<p>two</p>\n</html>');
      expect(r.restarted, isFalse);
      expect(r.added, '<p>two</p>\n</html>'.length);
    });

    test('cuts an exact repeat of the tail', () {
      final before = '<!doctype html><html><script>\n${_lines('a', 6)}\n';
      final repeat = '${_lines('a', 6).split('\n').skip(4).join('\n')}\n';
      final r = stitchBenchmarkContinuation(
          before, '${repeat}  draw();\n</script></html>');
      expect(r.text, '$before  draw();\n</script></html>');
    });

    test('keeps a short overlap that is real code', () {
      const before = '<html><script>\nif (a) {\n  if (b) {\n    go();\n  }\n';
      final r = stitchBenchmarkContinuation(before, '  }\n}\n</script></html>');
      expect(r.text, '$before  }\n}\n</script></html>');
    });

    test('cuts a re-indented repeat and a cut-off last line', () {
      const before = '<html><script>\n'
          '    const tower = buildPagodaTower(levels, roofColor);\n'
          '    scene.add(tower); const lanterns = hangLant';
      const piece = 'const tower = buildPagodaTower(levels, roofColor);\n'
          'scene.add(tower); const lanterns = hangLanterns(tower);\n'
          '</script></html>';
      final r = stitchBenchmarkContinuation(before, piece);
      expect(r.text, '<html><script>\n$piece');
    });

    test('drops a code fence, a short preamble and leftover reasoning', () {
      const before = '```html\n<!doctype html><html><body>\n';
      final r = stitchBenchmarkContinuation(before,
          '<think>where was I</think>Continuing:\n```html\n<p>x</p></body></html>\n```');
      expect(r.text, '$before<p>x</p></body></html>\n```');
      expect(extractBenchmarkHtml(r.text),
          '<!doctype html><html><body>\n<p>x</p></body></html>');
    });

    test('a reply that starts over only counts when it is a whole page', () {
      const before = '<!doctype html><html><body><p>half';
      final partial =
          stitchBenchmarkContinuation(before, '<!doctype html><html><body>');
      expect(partial.restarted, isTrue);
      expect(partial.text, before);
      expect(partial.added, 0);
      const whole = '<!doctype html><html><body>done</body></html>';
      final full = stitchBenchmarkContinuation(before, whole);
      expect(full.restarted, isTrue);
      expect(full.text, whole);
    });
  });

  group('planning a continuation', () {
    final prompt = 'Build a pagoda. ' * 700;

    test('stays inside the quota and resumes on a whole line', () {
      final written = '<!doctype html><html><script>\n'
          'function buildRoof() {}\nclass Lantern {}\n'
          '<div id="hud"></div>\n${_lines('b', 1500)}\n  const half = ma';
      final plan = planAzureContinuation(
          prompt: prompt, written: written, tokensPerMinute: 20000)!;
      expect(plan.carried, written.substring(0, written.lastIndexOf('\n') + 1));
      expect(plan.quotaTokens, lessThanOrEqualTo(20000 - kAzureQuotaReserve));
      expect(plan.maxTokens, greaterThanOrEqualTo(kAzureMinContinuationTokens));
      expect(plan.tailChars, lessThanOrEqualTo(kAzureContinuationTailChars));
      expect(plan.prompt, startsWith(prompt));
      expect(plan.prompt, contains('starting with the next line'));
      expect(plan.prompt, contains('buildRoof, Lantern'));
      expect(plan.prompt, contains('#hud'));
      expect(plan.carried.endsWith(plan.prompt.split('<<<WRITTEN SO FAR\n')[1]
              .split('\nWRITTEN SO FAR>>>')[0]),
          isTrue);
    });

    test('shrinks the tail for a long brief and gives up when nothing fits',
        () {
      final written = '<html>\n${_lines('c', 1500)}\n';
      final long = planAzureContinuation(
          prompt: 'x' * 30000, written: written, tokensPerMinute: 20000)!;
      expect(long.tailChars, lessThan(kAzureContinuationTailChars));
      expect(long.quotaTokens, lessThanOrEqualTo(20000 - kAzureQuotaReserve));
      expect(
          planAzureContinuation(
              prompt: 'x' * 50000, written: written, tokensPerMinute: 20000),
          isNull);
    });

    test('a very long last line is continued mid-way', () {
      final written = '<html>\n<p>${'y' * 1000}';
      final plan = planAzureContinuation(
          prompt: 'p', written: written, tokensPerMinute: 20000)!;
      expect(plan.carried, written);
      expect(plan.prompt, contains('very next character'));
    });
  });

  group('the continuation chain', () {
    final prompt = 'Build a pagoda.';
    final pieces = [
      '<!doctype html><html><script>\n${_lines('d', 40)}\n  const cut = ',
      '${_lines('d', 40).split('\n').last}\n${_lines('e', 40)}\n',
      '  start();\n</script></html>',
    ];
    AzureContinuationPlan? plan(String written) => planAzureContinuation(
        prompt: prompt, written: written, tokensPerMinute: 20000);

    test('continues until the page closes and stitches every piece', () async {
      final acc = ContinuedStreamAccumulator();
      var sent = 0;
      final caps = <int>[];
      final result = await runBenchmarkContinuations<int>(
        acc,
        () async {
          final piece = pieces[sent];
          _stream(acc, piece, sent == pieces.length - 1 ? 'stop' : 'length');
          sent++;
          return 200;
        },
        succeeded: (r) => r == 200,
        canContinue: () => true,
        plan: plan,
        beforeContinue: (p, n) async {
          caps.add(p.maxTokens);
          return true;
        },
      );
      expect(result, 200);
      expect(sent, 3);
      expect(caps, hasLength(2));
      final page = extractBenchmarkHtml(acc.content)!;
      expect(benchmarkHtmlComplete(page), isTrue);
      expect(page, isNot(contains('const cut = ')));
      expect(page, contains('const d39 = makeThing(39);\n  const e0'));
      expect(acc.finishReason, 'stop');
      expect(acc.pieces, hasLength(3));
      expect(benchmarkGenerationResult(
              reply: acc.content, finishReason: acc.finishReason)
          .status, 'PASS');
    });

    test('stops after the most continuations and stays truncated', () async {
      final acc = ContinuedStreamAccumulator();
      var sent = 0;
      await runBenchmarkContinuations<int>(
        acc,
        () async {
          _stream(
              acc,
              sent == 0
                  ? '<!doctype html><html><script>\n'
                  : '${_lines('f$sent', 20)}\n',
              'length');
          sent++;
          return 200;
        },
        succeeded: (r) => r == 200,
        canContinue: () => true,
        plan: plan,
        beforeContinue: (_, __) async => true,
        maxContinuations: 2,
      );
      expect(sent, 3);
      expect(benchmarkWasTruncated(acc), isTrue);
      expect(benchmarkNeedsContinuation(acc), isTrue);
    });

    test('a failed follow-up leaves the truncated reply as it was', () async {
      final acc = ContinuedStreamAccumulator();
      var sent = 0;
      final failures = <int>[];
      final result = await runBenchmarkContinuations<int>(
        acc,
        () async {
          sent++;
          if (sent == 1) {
            _stream(acc, pieces[0], 'length');
            return 200;
          }
          return 429;
        },
        succeeded: (r) => r == 200,
        canContinue: () => true,
        plan: plan,
        beforeContinue: (_, __) async => true,
        onFailed: (r, n) => failures.add(r),
      );
      expect(result, 200);
      expect(failures, [429]);
      expect(acc.content, pieces[0]);
      expect(acc.finishReason, 'length');
      expect(benchmarkWasTruncated(acc), isTrue);
    });

    test('a reply with no page yet or a finished page is not continued',
        () async {
      final acc = ContinuedStreamAccumulator();
      _stream(acc, 'Let me think about the roof first...', 'length');
      expect(benchmarkNeedsContinuation(acc), isFalse);
      acc.restartChain();
      _stream(acc, '<html><body></body></html>', 'stop');
      expect(benchmarkNeedsContinuation(acc), isFalse);
      acc.restartChain();
      _stream(acc, '<html><body>', 'length');
      expect(benchmarkNeedsContinuation(acc), isTrue);
    });

    test('a follow-up that adds nothing ends the chain', () async {
      final acc = ContinuedStreamAccumulator();
      var sent = 0;
      await runBenchmarkContinuations<int>(
        acc,
        () async {
          _stream(acc, sent == 0 ? pieces[0] : '', 'length', output: 9000);
          sent++;
          return 200;
        },
        succeeded: (r) => r == 200,
        canContinue: () => true,
        plan: plan,
        beforeContinue: (_, __) async => true,
      );
      expect(sent, 2);
    });
  });

  group('the accumulator', () {
    test('keeps earlier pieces across a reset of the current one', () {
      final acc = ContinuedStreamAccumulator();
      acc.carry('<html>\n');
      acc.addLine(_chunk('<p>'));
      expect(acc.content, '<html>\n<p>');
      expect(acc.contentChars, 10);
      expect(acc.pieceContent, '<p>');
      acc.reset();
      expect(acc.content, '<html>\n');
      acc.restartChain();
      expect(acc.content, isEmpty);
    });
  });

  group('the per-minute window', () {
    final t0 = DateTime(2026, 12, 5, 12);

    test('lets requests through while they fit, then waits for the oldest',
        () {
      final w = AzureTokenWindow(20000);
      expect(w.waitFor(18600, t0), Duration.zero);
      w.charge(18600, t0);
      final later = t0.add(const Duration(seconds: 75));
      expect(w.waitFor(19000, t0.add(const Duration(seconds: 10))),
          const Duration(seconds: 52));
      expect(w.waitFor(19000, later), Duration.zero);
      expect(w.waitFor(1000, t0), Duration.zero);
    });

    test('waits only as long as needed for enough room', () {
      final w = AzureTokenWindow(20000)
        ..charge(5000, t0)
        ..charge(5000, t0.add(const Duration(seconds: 20)))
        ..charge(5000, t0.add(const Duration(seconds: 40)));
      final now = t0.add(const Duration(seconds: 45));
      expect(w.used(now), 15000);
      expect(w.waitFor(9000, now), const Duration(seconds: 17));
      expect(w.waitFor(14000, now), const Duration(seconds: 37));
      expect(w.waitFor(30000, now), const Duration(seconds: 57));
    });

    test('a charge can be raised to the real prompt size', () {
      final w = AzureTokenWindow(20000);
      w.charge(15000, t0).tokens = 19000;
      expect(w.used(t0), 19000);
      expect(azureTokenWindow('Kimi-K2.6'), same(azureTokenWindow('kimi-k2.6')));
      expect(azureTokenWindow('gpt-5-mini'), isNull);
    });
  });
}
