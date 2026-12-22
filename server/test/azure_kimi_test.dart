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

String _lines(String prefix, int count) => [
      for (var i = 0; i < count; i++) '  const $prefix$i = makeThing($i);'
    ].join('\n');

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
      expect(azureReasoningEffort('DeepSeek-V4', 'high', accepted: const []),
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
      expect(
          reasoningEffortChoicesFromError('max_tokens is too large'), isNull);
    });

    test('a 422 refusal falls back like a 400 one', () {
      const bare = '{"error":{"code":"Invalid input",'
          '"message":"invalid input error","status":422}}';
      expect(benchmarkRequestRefused(400), isTrue);
      expect(benchmarkRequestRefused(422), isTrue);
      expect(benchmarkRequestRefused(429), isFalse);
      expect(benchmarkRequestRefused(500), isFalse);
      expect(azureEffortFallback(422, bare, effortSent: true), isEmpty);
      expect(azureEffortFallback(422, bare, effortSent: false), isNull);
      expect(azureEffortFallback(400, bare, effortSent: true), isNull);
      expect(azureEffortFallback(429, bare, effortSent: true), isNull);
      expect(
          azureEffortFallback(
              422,
              "{'type': 'literal_error', 'loc': ('body', 'reasoning_effort'), "
              "'msg': \"Input should be 'low', 'medium' or 'high'\"}",
              effortSent: true),
          ['low', 'medium', 'high']);
      expect(
          azureReasoningEffort('Phi-4-mini-reasoning', 'xhigh',
              accepted: azureEffortFallback(422, bare, effortSent: true)),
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

    test('after planning was handed back, follow-ups run with reasoning off',
        () {
      expect(azureFollowUpEffort('low', reasoningOff: true), 'none');
      expect(azureFollowUpEffort(null, reasoningOff: true), 'none');
      expect(azureFollowUpEffort('high', reasoningOff: false), 'low');
      expect(
          azureReasoningEffort(
              'Kimi-K2.6', azureFollowUpEffort('low', reasoningOff: true)),
          'none');
      expect(
          azureReasoningEffort(
              'Kimi-K2.6', azureFollowUpEffort('low', reasoningOff: true),
              accepted: ['low', 'medium', 'high']),
          'low');
    });
  });

  group('stitching a continuation', () {
    test('appends a clean continuation as is', () {
      final r = stitchBenchmarkContinuation(
          '<!doctype html><html><body>\n<p>one</p>\n', '<p>two</p>\n</html>');
      expect(r.text,
          '<!doctype html><html><body>\n<p>one</p>\n<p>two</p>\n</html>');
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
      expect(
          plan.carried.endsWith(plan.prompt
              .split('<<<WRITTEN SO FAR\n')[1]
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
      expect(
          benchmarkGenerationResult(
                  reply: acc.content, finishReason: acc.finishReason)
              .status,
          'PASS');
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

    test('with stalls allowed, the chain carries on past one that adds nothing',
        () async {
      final acc = ContinuedStreamAccumulator();
      var sent = 0;
      final replies = [pieces[0], '', '', pieces[1], pieces[2]];
      await runBenchmarkContinuations<int>(
        acc,
        () async {
          _stream(acc, replies[sent],
              sent == replies.length - 1 ? 'stop' : 'length',
              output: 9000);
          sent++;
          return 200;
        },
        succeeded: (r) => r == 200,
        canContinue: () => true,
        plan: plan,
        beforeContinue: (_, __) async => true,
        maxContinuations: kAzureMaxContinuations,
        maxStalls: kAzureMaxStalls,
      );
      expect(sent, 5);
      expect(acc.finishReason, 'stop');
      expect(benchmarkHtmlComplete(extractBenchmarkHtml(acc.content)!), isTrue);
    });

    test('stalls in a row up to the limit end the chain', () async {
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
        maxContinuations: kAzureMaxContinuations,
        maxStalls: 3,
      );
      expect(sent, 4);
      expect(benchmarkNeedsContinuation(acc), isTrue);
    });
  });

  group('a page that closed before the output limit', () {
    const page = '<!doctype html><html><head><script>let a = 1;</script>'
        '</head><body><canvas></canvas><script>start();</script></body></html>';

    test('is kept when the reply ran on past it', () {
      final reply = '$page\n\nThis page draws a pagoda. This page draws a pagoda.';
      expect(benchmarkPageClosedBeforeLimit(reply), page);
      expect(benchmarkPageClosedBeforeLimit('```html\n$page\n```\nNotes: …'),
          page);
      expect(benchmarkPageClosedBeforeLimit(page), page);
    });

    test('is not trusted when a script never closed or there is no body', () {
      const cut = '<!doctype html><html><body><script>'
          'const tpl = "<p></p></body></html>";\nconst more = ';
      expect(benchmarkPageClosedBeforeLimit(cut), isNull);
      expect(
          benchmarkPageClosedBeforeLimit('<!doctype html><html><p>hi</html>'),
          isNull);
      expect(benchmarkPageClosedBeforeLimit('<!doctype html><html><body>'),
          isNull);
      expect(benchmarkPageClosedBeforeLimit('no page here'), isNull);
    });
  });

  group('handing planning back', () {
    const prompt = 'Build a sports car.';
    void think(ChatStreamAccumulator acc, String text) =>
        acc.addLine('data: ${jsonEncode({
              'choices': [
                {
                  'delta': {'reasoning_content': text}
                }
              ]
            })}');
    AzureContinuationPlan? handoff(String reasoning) =>
        planAzureReasoningHandoff(
            prompt: prompt, reasoning: reasoning, tokensPerMinute: 20000);

    test('a reply that only planned is recognised, a started page is not', () {
      final acc = ContinuedStreamAccumulator();
      think(acc, 'Body panels first, then the wheels.');
      _stream(acc, '', 'length', output: 17000);
      expect(benchmarkThoughtWithoutPage(acc), isTrue);
      expect(benchmarkNeedsContinuation(acc), isFalse);
      expect(acc.reasoning, 'Body panels first, then the wheels.');
      acc.restartChain();
      _stream(acc, '<html><body>', 'length');
      expect(benchmarkThoughtWithoutPage(acc), isFalse);
      acc.restartChain();
      think(acc, 'plan');
      _stream(acc, '<html></html>', 'stop');
      expect(benchmarkThoughtWithoutPage(acc), isFalse);
    });

    test('the accumulator keeps only the end of a long reasoning', () {
      final acc = ChatStreamAccumulator();
      think(acc, 'a' * 10000);
      think(acc, 'b' * 10000);
      expect(acc.reasoningChars, 20000);
      expect(acc.reasoning.length, ChatStreamAccumulator.reasoningTailChars);
      expect(acc.reasoning.endsWith('b' * 10000), isTrue);
      acc.reset();
      expect(acc.reasoning, isEmpty);
    });

    test('the handoff carries the notes and fits the quota', () {
      final p = handoff('x' * 20000)!;
      expect(p.carried, isEmpty);
      expect(p.handoff, isTrue);
      expect(
          planAzureContinuation(
                  prompt: prompt,
                  written: '<html>\n<body>\n',
                  tokensPerMinute: 20000)!
              .handoff,
          isFalse);
      expect(p.prompt, startsWith(prompt));
      expect(p.prompt, contains('<<<YOUR NOTES'));
      expect(p.prompt,
          contains('Start your reply immediately with <!DOCTYPE html>'));
      expect(p.tailChars, kAzureHandoffNotesChars);
      expect(p.quotaTokens, lessThanOrEqualTo(20000 - kAzureQuotaReserve));
      expect(p.maxTokens, greaterThanOrEqualTo(kAzureMinContinuationTokens));
      expect(
          planAzureReasoningHandoff(
              prompt: 'p' * 60000, reasoning: 'x', tokensPerMinute: 20000),
          isNull);
    });

    test('a handoff that writes the page ends the chain complete', () async {
      final acc = ContinuedStreamAccumulator();
      var sent = 0;
      final prompts = <String>[];
      await runBenchmarkContinuations<int>(
        acc,
        () async {
          if (sent == 0) {
            think(acc, 'Use a low wedge body and four torus wheels.');
            _stream(acc, '', 'length', output: 17000);
          } else {
            _stream(
                acc, '<!DOCTYPE html><html><body>car</body></html>', 'stop');
          }
          sent++;
          return 200;
        },
        succeeded: (r) => r == 200,
        canContinue: () => true,
        plan: (w) => null,
        handoff: handoff,
        beforeContinue: (p, n) async {
          prompts.add(p.prompt);
          return true;
        },
      );
      expect(sent, 2);
      expect(prompts.single, contains('four torus wheels'));
      expect(benchmarkHtmlComplete(extractBenchmarkHtml(acc.content)!), isTrue);
      expect(benchmarkThoughtWithoutPage(acc), isFalse);
    });

    test('the handoff starts the reply as the page', () {
      final p = handoff('plan')!;
      expect(p.prefill, kBenchmarkPagePrefill);
      expect(p.quotaTokens,
          azurePromptTokens(p.prompt.length + p.prefill.length) + p.maxTokens);
      expect(p.quotaTokens, lessThanOrEqualTo(20000 - kAzureQuotaReserve));
      expect(
          planAzureContinuation(
                  prompt: prompt,
                  written: '<html>\n<body>\n',
                  tokensPerMinute: 20000)!
              .prefill,
          isEmpty);
    });

    test('a handoff reply is joined onto the prefill only when it continues it',
        () {
      expect(
          stitchBenchmarkHandoff(
                  kBenchmarkPagePrefill, '<html lang="en"><body></body></html>')
              .text,
          '<!DOCTYPE html>\n<html lang="en"><body></body></html>');
      expect(
          stitchBenchmarkHandoff(
                  kBenchmarkPagePrefill, '<!DOCTYPE html><html></html>')
              .text,
          '<!DOCTYPE html><html></html>');
      expect(
          stitchBenchmarkHandoff(kBenchmarkPagePrefill,
                  'Here it is:\n```html\n<!DOCTYPE html><html></html>')
              .text,
          '<!DOCTYPE html><html></html>');
      expect(
          stitchBenchmarkHandoff(kBenchmarkPagePrefill,
                  '<think>more plans</think><html></html>')
              .text,
          '<!DOCTYPE html>\n<html></html>');
      final s = stitchBenchmarkHandoff('', '<html></html>');
      expect(s.text, '<html></html>');
      expect(s.restarted, isFalse);
    });

    test('a prefilled handoff that continues the page ends the chain complete',
        () async {
      final acc = ContinuedStreamAccumulator();
      var sent = 0;
      await runBenchmarkContinuations<int>(
        acc,
        () async {
          if (sent == 0) {
            think(acc, 'Tiered roofs, red pillars.');
            _stream(acc, '', 'length', output: 17000);
          } else {
            _stream(acc, '<html><body>pagoda</body></html>', 'stop');
          }
          sent++;
          return 200;
        },
        succeeded: (r) => r == 200,
        canContinue: () => true,
        plan: (w) => null,
        handoff: handoff,
        beforeContinue: (_, __) async => true,
      );
      expect(sent, 2);
      expect(acc.content, '<!DOCTYPE html>\n<html><body>pagoda</body></html>');
      expect(benchmarkHtmlComplete(extractBenchmarkHtml(acc.content)!), isTrue);
    });

    test('a prefilled page filed as reasoning is taken as the page', () {
      final acc = ChatStreamAccumulator()..reasoningMayBePage = true;
      think(acc, '\n');
      think(acc, '<html><body>');
      think(acc, 'pagoda</body></html>');
      expect(acc.content, '<html><body>pagoda</body></html>');
      expect(acc.reasoningChars, 1);

      final thinking = ChatStreamAccumulator()..reasoningMayBePage = true;
      think(thinking, 'Let me plan the roofs. <div> later.');
      expect(thinking.content, isEmpty);
      expect(thinking.reasoning, contains('plan the roofs'));

      final plain = ChatStreamAccumulator();
      think(plain, '<html>');
      expect(plain.content, isEmpty);
      expect(plain.reasoning, '<html>');

      acc.reset();
      think(acc, 'Thinking again.');
      expect(acc.content, isEmpty);
    });

    test('a model that keeps planning gets two handoffs, then stops', () async {
      final acc = ContinuedStreamAccumulator();
      var sent = 0;
      await runBenchmarkContinuations<int>(
        acc,
        () async {
          think(acc, 'still planning $sent');
          _stream(acc, '', 'length', output: 17000);
          sent++;
          return 200;
        },
        succeeded: (r) => r == 200,
        canContinue: () => true,
        plan: (w) => null,
        handoff: handoff,
        beforeContinue: (_, __) async => true,
      );
      expect(sent, 1 + kAzureMaxReasoningHandoffs);
      expect(benchmarkThoughtWithoutPage(acc), isTrue);
    });

    test('without a handoff a planning-only reply is left alone', () async {
      final acc = ContinuedStreamAccumulator();
      var sent = 0;
      await runBenchmarkContinuations<int>(
        acc,
        () async {
          think(acc, 'planning');
          _stream(acc, '', 'length');
          sent++;
          return 200;
        },
        succeeded: (r) => r == 200,
        canContinue: () => true,
        plan: (w) => null,
        beforeContinue: (_, __) async => true,
      );
      expect(sent, 1);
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

    test('carrying a piece keeps its reasoning for the summary', () {
      final acc = ContinuedStreamAccumulator();
      acc.addLine('data: ${jsonEncode({
            'choices': [
              {
                'delta': {'reasoning_content': 'Roof first, then lanterns.'}
              }
            ]
          })}');
      _stream(acc, '<html>\n', 'length');
      acc.carry(acc.content);
      expect(acc.reasoning, 'Roof first, then lanterns.');
      acc.reset();
      expect(acc.reasoning, isEmpty);
    });
  });

  group('compacting earlier thinking', () {
    test('the summary request carries the earlier summary and the reasoning',
        () {
      final prompt = benchmarkThoughtSummaryPrompt(
          '- five-tier pagoda', 'x' * 20000 + '\nUse instanced lanterns.');
      expect(prompt, contains('<<<EARLIER SUMMARY\n- five-tier pagoda'));
      expect(prompt, contains('Use instanced lanterns.'));
      expect(prompt.length, lessThan(kBenchmarkThoughtInputChars + 2000));
      expect(benchmarkThoughtSummaryPrompt('', 'plan'),
          isNot(contains('EARLIER SUMMARY')));
    });

    test('a written summary is cleaned and capped', () {
      expect(
          cleanBenchmarkThoughtSummary(
              '<think>hmm</think>```markdown\n- roof\n- lanterns\n```'),
          '- roof\n- lanterns');
      expect(cleanBenchmarkThoughtSummary('  '), isEmpty);
      expect(cleanBenchmarkThoughtSummary('y' * 9000).length,
          kBenchmarkThoughtSummaryChars);
    });

    test('without a summary the squeezed reasoning tail is kept', () {
      final notes = compactBenchmarkThoughts(
          '- earlier', 'old ' * 3000 + '\n\n\n   newest   decision');
      expect(notes, startsWith('- earlier\n'));
      expect(notes, endsWith('newest decision'));
      expect(notes.length, lessThanOrEqualTo(kBenchmarkThoughtSummaryChars));
      expect(compactBenchmarkThoughts('', ''), isEmpty);
    });

    test('compact attempts ask to finish shorter, not to start over', () {
      expect(benchmarkContinueGuidance(0), isEmpty);
      expect(benchmarkContinueGuidance(1), contains('compactly'));
      expect(benchmarkContinueGuidance(2), contains('last chance'));
      expect(benchmarkContinueGuidance(0, overthought: true),
          contains('planning brief'));
    });
  });

  group('continuing past the model\'s own output limit', () {
    final written = '<!doctype html><html><script>\n'
        'function buildRoof() {}\n${_lines('g', 2000)}\n';

    test('a plan with no quota keeps the page and carries the notes', () {
      final plan = planAzureContinuation(
        prompt: 'Build a pagoda.',
        written: written,
        maxTokens: 64000,
        notes: '- roof has five tiers',
        guidance: benchmarkContinueGuidance(1),
      )!;
      expect(plan.carried, written);
      expect(plan.maxTokens, 64000);
      expect(plan.tailChars, lessThanOrEqualTo(kAzureContinuationTailChars));
      expect(plan.prompt, contains('<<<YOUR PLAN\n- roof has five tiers'));
      expect(plan.prompt, contains('buildRoof'));
      expect(plan.prompt, contains('compactly'));
      expect(
          planAzureContinuation(prompt: 'p', written: written, maxTokens: 1)!
              .prompt,
          isNot(contains('YOUR PLAN')));
    });

    test('a handoff with no quota sends the notes as they are', () {
      final plan = planAzureReasoningHandoff(
          prompt: 'Build a car.', reasoning: '- wedge body', maxTokens: 32000)!;
      expect(plan.carried, isEmpty);
      expect(plan.maxTokens, 32000);
      expect(plan.prompt, contains('- wedge body'));
    });

    test('a follow-up thinks less even when the run was left at its default',
        () {
      const subq = ['max', 'xhigh', 'high', 'medium', 'low', 'minimal'];
      String? next(String? effort, List<String> supported,
              {bool thoughtAway = false}) =>
          openRouterFollowUpEffort(effort, supported, thoughtAway: thoughtAway);
      expect(next(null, subq), 'low');
      expect(next('max', subq), 'low');
      expect(next(null, subq, thoughtAway: true), 'minimal');
      expect(next('max', subq, thoughtAway: true), 'minimal');
      expect(next('high', ['high', 'medium']), 'medium');
      expect(next('none', subq, thoughtAway: true), 'none');
      expect(next(null, const []), isNull);
      expect(next(null, const [], thoughtAway: true), 'low');
      expect(next('high', const []), 'low');
    });

    test('a large context gets its whole planning back, not the end of it', () {
      final room = benchmarkPlanningChars(4194304, 64000);
      expect(room, kBenchmarkPlanningMaxChars);
      expect(benchmarkPlanningChars(null, 64000), 0);
      expect(benchmarkPlanningChars(65536, 64000), 0);
      expect(benchmarkPlanningChars(131072, 64000), lessThan(131072));

      final acc = ContinuedStreamAccumulator()..reasoningLimit = room;
      final thought = 'FIRST DECISION\n${_lines('p', 6000)}\nLAST DECISION';
      expect(thought.length, greaterThan(100000));
      for (var i = 0; i < thought.length; i += 5000) {
        acc.addLine('data: ${jsonEncode({
              'choices': [
                {
                  'delta': {
                    'reasoning': thought.substring(
                        i, i + 5000 > thought.length ? thought.length : i + 5000)
                  }
                }
              ]
            })}');
      }
      var planning = appendBenchmarkPlanning('', acc.reasoning, room);
      planning = appendBenchmarkPlanning(planning, 'SECOND ROUND', room);
      final plan = planAzureReasoningHandoff(
          prompt: 'Build a car.',
          reasoning: planning,
          maxTokens: 64000,
          notesLimit: room)!;
      expect(plan.prompt, contains('FIRST DECISION'));
      expect(plan.prompt, contains('LAST DECISION'));
      expect(plan.prompt, contains('SECOND ROUND'));
      expect(appendBenchmarkPlanning('a' * 50, 'b' * 50, 60).trim(), 'b' * 50);
    });

    test('a compact retry resumes from the kept page and finishes it',
        () async {
      final acc = ContinuedStreamAccumulator();
      final resume = planAzureContinuation(
          prompt: 'Build a pagoda.', written: written, maxTokens: 64000)!;
      final numbers = <int>[];
      var sent = 0;
      final result = await runBenchmarkContinuations<int>(
        acc,
        () async {
          sent++;
          _stream(acc, sent == 1 ? '${_lines('h', 30)}\n' : '</script></html>',
              sent == 1 ? 'length' : 'stop');
          return 200;
        },
        succeeded: (r) => r == 200,
        canContinue: () => true,
        resume: resume,
        plan: (w) async => planAzureContinuation(
            prompt: 'Build a pagoda.', written: w, maxTokens: 64000),
        beforeContinue: (p, n) async {
          numbers.add(n);
          return true;
        },
      );
      expect(result, 200);
      expect(sent, 2);
      expect(numbers, [1, 2]);
      final page = extractBenchmarkHtml(acc.content)!;
      expect(page, startsWith(written));
      expect(page, contains('const h29 = makeThing(29);'));
      expect(benchmarkHtmlComplete(page), isTrue);
      expect(acc.finishReason, 'stop');
    });

    test('a failed resume returns its failure', () async {
      final acc = ContinuedStreamAccumulator();
      final resume = planAzureContinuation(
          prompt: 'p', written: written, maxTokens: 1000)!;
      final result = await runBenchmarkContinuations<int>(
        acc,
        () async => 503,
        succeeded: (r) => r == 200,
        canContinue: () => true,
        resume: resume,
        plan: (w) => fail('no follow-up after a failed resume'),
        beforeContinue: (_, __) async => true,
      );
      expect(result, 503);
      expect(acc.content, written);
    });
  });

  group('a tool-calling turn on a small quota', () {
    test('asks for less output as the conversation grows', () {
      final first = azureToolTurn(20000,
          most: 17700, messageChars: 5400, toolChars: 0);
      expect(first.cap, 17700);
      final later = azureToolTurn(20000,
          most: 17700, messageChars: 35000, toolChars: 0);
      expect(later.cap, 9500);
      expect(later.tokens, lessThan(20000));
      expect(later.shortenTo, isNull);
    });

    test('has the conversation shortened once too little is left', () {
      final full = azureToolTurn(20000,
          most: 17700, messageChars: 60000, toolChars: 3000);
      expect(full.shortenTo, 47750);
      final after = azureToolTurn(20000,
          most: 17700, messageChars: full.shortenTo!, toolChars: 3000);
      expect(after.shortenTo, isNull);
      expect(after.cap, kAzureToolTurnRoom);
    });

    test('learns from the model how long its tokens are', () {
      expect(azureToolCharsPerToken(40000, 10000, 3.5), closeTo(3.88, 0.001));
      expect(azureToolCharsPerToken(40000, 0, 3.5), 3.5);
      expect(azureToolCharsPerToken(40000, 100, 3.5), 4.5);
    });
  });

  group('the per-minute window', () {
    final t0 = DateTime(2026, 12, 5, 12);

    test('lets requests through while they fit, then waits for the oldest', () {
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
      expect(
          azureTokenWindow('Kimi-K2.6'), same(azureTokenWindow('kimi-k2.6')));
      expect(azureTokenWindow('gpt-5-mini'), isNull);
    });
  });
}
