import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:luma_sync_server/ai_lab.dart';
import 'package:luma_sync_server/ai_lab_teacher.dart';
import 'package:luma_sync_server/ai_mode_routing.dart';
import 'package:luma_sync_server/ai_usage_store.dart';
import 'package:test/test.dart';

Map<String, Object> token(String text, Map<String, double> top) => {
      'token': text,
      'bytes': utf8.encode(text),
      'logprob': math.log(top[text] ?? 0.5),
      'top_logprobs': [
        for (final MapEntry(:key, :value) in top.entries)
          {
            'token': key,
            'bytes': utf8.encode(key),
            'logprob': value == 0 ? -9999 : math.log(value),
          },
      ],
    };

void main() {
  test('only models that answer at once, show odds and need no thinking', () {
    Map<String, Object?> model(String id,
            {List<String> can = const ['logprobs', 'top_logprobs'],
            Object? reasoning}) =>
        {
          'id': id,
          'name': id,
          'pricing': {'prompt': '0.000001', 'completion': '0.000002'},
          'supported_parameters': can,
          'reasoning': reasoning,
        };
    final models = aiLabTeacherModels({
      'data': [
        model('b/two', reasoning: {'mandatory': false}),
        model('a/one', can: ['logprobs', 'top_logprobs', 'reasoning']),
        model('a/one:batch'),
        model('~a/latest'),
        model('a/blind', can: ['logprobs']),
        model('a/thinker', reasoning: {'mandatory': true}),
        {'id': 'a/free-text'},
      ],
    });
    expect([for (final m in models) m['id']], ['a/one', 'b/two']);
    expect(models.first, containsPair('reasoning', true));
    expect(models.first, containsPair('output', 0.000002));
    expect(aiLabTeacherModels('nonsense'), isEmpty);
  });

  test('another key only offers what its maker lets others learn from', () {
    final mayTeach = aiLabMayTeach({
      'data': [
        {
          'id': 'meta-llama/llama-3.3-70b-instruct',
          'hugging_face_id': 'meta-llama/Llama-3.3-70B-Instruct',
        },
        {'id': 'deepseek/deepseek-chat-v3.1'},
        {'id': 'deepseek/deepseek-r1-0528'},
        {
          'id': 'qwen/qwen3-next-80b-a3b-instruct',
          'hugging_face_id': 'Qwen/Qwen3-Next-80B-A3B-Instruct',
        },
        {'id': 'qwen/qwen3-coder'},
        {
          'id': 'meta-llama/llama-4-maverick',
          'hugging_face_id': 'meta-llama/Llama-4-Maverick-17B-128E-Instruct',
        },
      ],
    });
    for (final name in [
      'llama-3.3-70b-versatile',
      '@cf/meta/llama-3.3-70b-instruct-fp8-fast',
      'deepseek-v3.1:671b',
      'qwen3-next:80b',
      'qwen3-coder:480b-cloud',
      'meta-llama/llama-4-maverick-17b-128e-instruct',
      'Llama-3.3-70B-Instruct',
    ]) {
      expect(mayTeach(name), isTrue, reason: name);
    }
    for (final name in [
      'gpt-5.2',
      'claude-opus-5-5',
      'gemini-3-pro',
      'deepseek-r1-distill-llama-70b',
      'nvidia/llama-3.3-nemotron-super-49b-v1.5',
      'qwen3',
      'my-deployment',
      '',
    ]) {
      expect(mayTeach(name), isFalse, reason: name);
    }
    expect(aiLabMayTeach(null)('llama-3.3-70b-versatile'), isFalse);
    for (final u in [AiUpstream.openai, AiUpstream.google, AiUpstream.zai]) {
      expect(kAiLabTeacherUpstreams, isNot(contains(u)));
    }
    final offered = aiLabOtherTeachers(
        AiUpstream.azure,
        [('mine', 'Llama-3.3-70B-Instruct'), ('x', 'gpt-5.2')],
        mayTeach,
        (_) => (1.0, 2.0));
    expect(offered.single, {
      'id': 'mine',
      'upstream': 'azure',
      'provider': 'Azure AI Foundry',
      'name': 'mine (Llama-3.3-70B-Instruct)',
      'odds': true,
      'input': 1.0,
      'output': 2.0,
      'estimate': true,
    });
  });

  test('free models are offered, answers only when they show no odds', () {
    final models = aiLabTeacherModels({
      'data': [
        {
          'id': 'nvidia/nemotron-3.5-super-vl:free',
          'pricing': {'prompt': '0', 'completion': '0'},
          'supported_parameters': ['reasoning', 'temperature'],
        },
      ],
    });
    expect(models.single, {
      'id': 'nvidia/nemotron-3.5-super-vl:free',
      'upstream': 'openrouter',
      'provider': 'OpenRouter',
      'odds': false,
      'name': 'nvidia/nemotron-3.5-super-vl:free',
      'free': true,
      'reasoning': true,
    });
  });

  test('another key is estimated at the closest model, the dearest of two', () {
    Map<String, Object> model(String id, String price) => {
          'id': id,
          'pricing': {'prompt': price, 'completion': price},
        };
    final priceOf = aiLabPriceOf({
      'data': [
        model('deepseek/deepseek-v4-pro-0813', '9'),
        model('deepseek/deepseek-v4-pro', '2'),
        model('other/deepseek-v4-pro', '3'),
        model('deepseek/deepseek-v4-pro:free', '0'),
      ],
    });
    expect(priceOf('deepseek-ai/DeepSeek-V4-Pro'), (3.0, 3.0));
    expect(priceOf('deepseek-v4-pro:0813'), (9.0, 9.0));
    expect(priceOf('deepseek-v4-pro:cloud'), (3.0, 3.0));
    expect(priceOf('qwen3-32b'), isNull);
  });

  test('is asked the question without the old answer, and may be distilled',
      () {
    final question = aiLabTeacherQuestion({
      'messages': [
        {'role': 'system', 'content': 'Old'},
        {'role': 'user', 'content': 'Hi'},
        {'role': 'assistant', 'content': 'Yo'},
      ],
    })!;
    expect(aiLabTeacherQuestion({'text': 'x'}), isNull);
    final body = aiLabTeacherRequest(
        {'model': 'a/b', 'maxTokens': 50, 'instructions': 'Be kind'}, question);
    expect(body['messages'], [
      {'role': 'system', 'content': 'Be kind\n\nOld'},
      {'role': 'user', 'content': 'Hi'},
    ]);
    expect(body['top_logprobs'], 20);
    expect(body['provider'],
        {'require_parameters': true, 'enforce_distillable_text': true});
    expect(body, isNot(contains('reasoning')));
  });

  test('its odds are kept for the answer and nothing around it', () {
    Map<String, Object> half(List<int> bytes) =>
        {'token': '�', 'bytes': bytes, 'logprob': 0, 'top_logprobs': []};
    final steps = aiLabTeacherSteps('Hi é', [
      token('<think>', {'<think>': 1}),
      token('\n', {'\n': 1}),
      token('Hi', {'Hi': 0.75, 'Yo': 0.25, 'No': 0}),
      // One character in two tokens.
      half([0x20, 0xc3]),
      half([0xa9]),
      token('<|im_end|>', {'<|im_end|>': 1}),
    ])!;
    expect(steps['from'], 0);
    expect(steps['steps'], [
      ['Hi', 'Hi', 0.75, 'Yo', 0.25],
      [
        [0x20, 0xc3],
        [0x20, 0xc3],
        1.0
      ],
      [
        [0xa9],
        [0xa9],
        1.0
      ],
    ]);
    final other = token('Hi', {'Hi': 0.5, 'Yo': 0.5});
    expect(aiLabTeacherSteps('Other', [other]), isNull);
    // Only the chosen token: nothing more than the answer itself.
    expect(
        aiLabTeacherSteps('Hi', [
          token('Hi', {'Hi': 1})
        ]),
        isNull);
    expect(aiLabTeacherSteps('Hi', null), isNull);
  });

  group('job', () {
    late Directory dir;
    late AiLabStore store;
    final models = [
      {
        'id': 'a/b',
        'upstream': 'openrouter',
        'input': 0.0,
        'output': 0.001,
        'reasoning': false,
      },
      {'id': 'a/b', 'upstream': 'huggingface', 'odds': true},
      {'id': 'a/b', 'upstream': 'groq', 'odds': false},
    ];
    final asked = <String>[];
    setUp(() async {
      asked.clear();
      dir = await Directory.systemTemp.createTemp('luma_ai_lab_teacher');
      store = AiLabStore(dir.path);
    });
    tearDown(() => dir.delete(recursive: true));

    (int, String) answer(Map<String, dynamic> body,
        {double cost = 0.01, bool odds = true}) {
      asked.add(body['messages'].last['content'] as String);
      return (
        200,
        jsonEncode({
          'choices': [
            {
              'finish_reason': 'stop',
              'message': {'role': 'assistant', 'content': 'Sure'},
              'logprobs': odds
                  ? {
                      'content': [
                        token('Sure', {'Sure': 0.75, 'No': 0.25})
                      ]
                    }
                  : null,
            }
          ],
          'usage': {'cost': cost, 'completion_tokens': 1},
        })
      );
    }

    AiLabTeachers teachers(AiLabAsk ask, {AiLabFetch? hub, AiLabBook? book}) =>
        AiLabTeachers(store,
            ask: ask,
            book: book,
            fetchHub: hub ?? (_) async => fail('no need for the hub'),
            retryDelay: Duration.zero);
    Map<String, dynamic> body(Map<String, dynamic> more) => {
          'name': 'Taught',
          'model': 'a/b',
          'maxTokens': 100,
          'maxUsd': 5,
          ...more,
        };
    List<String> questions(int n) => [for (var i = 0; i < n; i++) 'q$i'];

    test('answers typed questions, with the odds in the file only', () async {
      final job = teachers((_, b) async => answer(b));
      await expectLater(job.create(body({'model': 'x/y'}), models),
          throwsA(isA<AiLabProblem>()));
      final made = await job.create(body({'prompts': questions(30)}), models);
      await expectLater(
          store.createRun({
            'name': 'x',
            'kind': 'finetune',
            'baseModel': 'a/b',
            'datasetIds': [made.id],
          }),
          throwsA(isA<AiLabProblem>()));
      await job.finished(made.id);
      expect(made.teacher, containsPair('status', 'done'));
      expect(made.teacher!['costUsd'], closeTo(0.3, 1e-9));
      expect(made.examples, 30);
      expect(store.datasetFile(made.id).lengthSync(), made.bytes);
      final row = (await store.readExamples(made.id)).first;
      expect(row['teacher'], {
        'from': 0,
        'steps': [
          ['Sure', 'Sure', 0.75, 'No', 0.25]
        ],
      });
      final page = await store.readPage(made.id, 28, 20);
      expect(page, hasLength(2));
      expect(page.last, {
        'messages': [
          {'role': 'user', 'content': 'q29'},
          {'role': 'assistant', 'content': 'Sure'},
        ],
      });
    });

    test('stops near the limit, survives a restart and carries on', () async {
      var job = teachers((_, b) async => answer(b, cost: 0.1));
      final made = await job.create(
          body({'prompts': questions(30), 'maxUsd': 2}), models);
      await job.finished(made.id);
      expect(made.teacher, containsPair('status', 'stopped'));
      expect(made.examples, 12);
      expect(made.teacher!['costUsd'], lessThan(2));
      await expectLater(job.resume(made.id, 1), throwsA(isA<AiLabProblem>()));

      // As if the server died while it was writing.
      await store.updateTeacher(made.id, {'status': 'asking'});
      store
          .datasetFile(made.id)
          .writeAsStringSync('{"mess', mode: FileMode.append);
      store = AiLabStore(dir.path);
      expect(store.dataset(made.id).teacher!['status'], 'stopped');
      expect(await store.readExamples(made.id), hasLength(12));

      job = teachers((_, b) async => answer(b, cost: 0.1));
      await job.resume(made.id, 10);
      await job.finished(made.id);
      expect(store.dataset(made.id).teacher, containsPair('status', 'done'));
      expect(store.dataset(made.id).examples, 30);
      expect(asked.toSet(), hasLength(30));
      expect(asked, hasLength(30));
    });

    test('an outage keeps the questions, missing credit stops at once',
        () async {
      var status = 503;
      var calls = 0;
      final job = teachers((_, b) async {
        calls++;
        return status == 200
            ? answer(b)
            : (status, '{"error":{"message":"Nope","code":$status}}');
      });
      final made = await job.create(body({'prompts': questions(13)}), models);
      await job.finished(made.id);
      expect(calls, 36);
      expect(made.teacher, containsPair('status', 'failed'));
      expect(made.teacher!['note'], contains('Nope'));
      expect(made.teacher!['asked'], 0);

      status = 402;
      calls = 0;
      await job.resume(made.id, null);
      await job.finished(made.id);
      expect(calls, 12);
      expect(made.teacher, containsPair('status', 'failed'));

      status = 200;
      await job.resume(made.id, null);
      await job.finished(made.id);
      expect(made.examples, 13);
      expect(made.teacher, isNot(contains('note')));
    });

    test('a provider that takes fewer odds gets asked for fewer', () async {
      final job = teachers((_, b) async => b['top_logprobs'] == 20
          ? (400, '{"error":{"message":"top_logprobs must be <= 5"}}')
          : answer(b));
      final made = await job.create(body({'prompts': questions(3)}), models);
      await job.finished(made.id);
      expect(made.teacher, containsPair('status', 'done'));
      expect(made.teacher, containsPair('topTokens', 5));
    });

    test('a teacher without odds is refused after its first answers', () async {
      final job = teachers((_, b) async => answer(b, odds: false));
      final made = await job.create(body({'prompts': questions(30)}), models);
      await job.finished(made.id);
      expect(made.teacher, containsPair('status', 'failed'));
      expect(made.teacher!['note'], contains('no usable probabilities'));
      expect(asked, hasLength(12));
    });

    const freeModel = {
      'id': 'a/b:free',
      'upstream': 'openrouter',
      'odds': false,
      'free': true,
      'reasoning': true,
    };

    test('everything used is booked, a number of questions at a time',
        () async {
      final booked = <AiCallUsage>[];
      final job = teachers((_, b) async {
        expect(b['reasoning'], {'enabled': false});
        expect(b, isNot(contains('logprobs')));
        return (
          200,
          jsonEncode({
            'choices': [
              {
                'message': {'content': 'Sure'}
              }
            ],
            'usage': {'prompt_tokens': 3, 'completion_tokens': 2, 'cost': 0},
          })
        );
      }, book: (upstream, model, usage) async {
        expect((upstream, model), (AiUpstream.openrouter, 'a/b:free'));
        booked.add(usage);
      });
      final made = await job.create(
          body({
            'model': 'a/b:free',
            'answersOnly': true,
            'prompts': questions(70),
          }),
          [freeModel]);
      await job.finished(made.id);
      expect(made.teacher, containsPair('status', 'done'));
      expect(made.teacher, isNot(contains('maxUsd')));
      // The try-out, 52 questions, and the rest.
      expect([for (final u in booked) u.totalTokens], [5, 260, 90]);
      expect(booked.last.costUsd, 0);
    });

    test('the end of a free day stops it, and books that fail do not',
        () async {
      var calls = 0;
      final job = teachers((_, b) async {
        if (++calls > 5) {
          return (
            429,
            '{"error":{"message":"Rate limit exceeded: free-models-per-day"}}'
          );
        }
        return answer(b, odds: false, cost: 0);
      }, book: (_, __, ___) async => throw StateError('disk full'));
      final made = await job.create(
          body({
            'model': 'a/b:free',
            'answersOnly': true,
            'prompts': questions(20),
          }),
          [freeModel]);
      await job.finished(made.id);
      expect(calls, 9);
      expect(made.teacher, containsPair('status', 'failed'));
      expect(made.teacher, containsPair('asked', 4));
      expect(made.teacher!['note'], contains('per-day'));
    });

    test('an estimated price keeps another key under the limit', () async {
      final job = teachers((_, b) async => (
            200,
            jsonEncode({
              'choices': [
                {
                  'message': {'content': 'Sure'}
                }
              ],
              'usage': {'prompt_tokens': 10, 'completion_tokens': 10},
            })
          ));
      final made = await job.create(
          body({
            'upstream': 'groq',
            'answersOnly': true,
            'maxUsd': 1,
            'prompts': questions(40),
          }),
          [
            {
              'id': 'a/b',
              'upstream': 'groq',
              'odds': false,
              'input': 0.001,
              'output': 0.004,
              'estimate': true,
            }
          ]);
      await job.finished(made.id);
      expect(made.teacher, containsPair('status', 'stopped'));
      expect(made.teacher, containsPair('asked', 20));
      expect(made.teacher!['costUsd'], closeTo(1, 1e-9));
    });

    group('behind another key', () {
      test('is tried out until it finds settings that are taken', () async {
        final tried = <Object?>[];
        final job = teachers((upstream, b) async {
          expect(upstream, AiUpstream.huggingface);
          expect(b, isNot(contains('provider')));
          expect(b, isNot(contains('usage')));
          tried.add((b['reasoning_effort'], b['top_logprobs']));
          if (b.containsKey('reasoning_effort')) {
            return (422, '{"detail":"unknown field"}');
          }
          return b['top_logprobs'] == 20
              ? (400, '{"error":"at most 5"}')
              : answer(b);
        });
        final made = await job.create(
            body({'upstream': 'huggingface', 'prompts': questions(6)})
              ..remove('maxUsd'),
            models);
        expect(tried.take(5), [
          ('none', 20),
          ('none', 5),
          ('none', null),
          (null, 20),
          (null, 5),
        ]);
        await job.finished(made.id);
        expect(made.teacher, containsPair('status', 'done'));
        expect(made.teacher, isNot(contains('maxUsd')));
        expect(made.teacher!['plain'], 0);
        expect(made.examples, 6);
      });

      test('gives answers alone only when that was asked for', () async {
        final job = teachers((_, b) async {
          expect(b, isNot(contains('logprobs')));
          return answer(b, odds: false);
        });
        final ask = body({'upstream': 'groq', 'prompts': questions(30)});
        await expectLater(
            job.create(ask, models),
            throwsA(isA<AiLabProblem>().having(
                (e) => e.message, 'message', contains('only answers'))));
        expect(store.datasets, isEmpty);
        final made = await job.create({...ask, 'answersOnly': true}, models);
        await job.finished(made.id);
        expect(made.teacher, containsPair('status', 'done'));
        expect(made.examples, 30);
      });

      test('a refused key shows at once and makes nothing', () async {
        final job =
            teachers((_, b) async => (401, '{"error":{"message":"Bad key"}}'));
        await expectLater(
            job.create(
                body({
                  'upstream': 'huggingface',
                  'prompts': ['q']
                }),
                models),
            throwsA(isA<AiLabProblem>()
                .having((e) => e.message, 'message', contains('Bad key'))));
        expect(store.datasets, isEmpty);
      });

      test('waits out a full minute, and leaves thoughts out', () async {
        var calls = 0;
        final job = teachers((_, b) async {
          // The first call is the try-out.
          if (++calls > 1 && calls < 7) return (429, '{"error":"slow down"}');
          final (status, raw) = answer(b, odds: false);
          return (
            status,
            raw.replaceFirst('"Sure"', r'"<think>\nHm\n</think>\n\nSure"')
          );
        });
        final made = await job.create(
            body({
              'upstream': 'groq',
              'prompts': ['q'],
              'answersOnly': true,
            }),
            models);
        await job.finished(made.id);
        expect(made.teacher, containsPair('failed', 0));
        final row = (await store.readExamples(made.id)).single;
        expect(row['messages'].last['content'], 'Sure');
      });
    });

    test('takes questions from Hugging Face page by page', () async {
      final source = await store.addHub({
        'hubId': 'a/b',
        'hubConfig': 'main',
        'hubSplit': 'train',
      });
      final pages = <String>[];
      final job = teachers((_, b) async => answer(b), hub: (uri) async {
        pages.add(uri.queryParameters['offset']!);
        final offset = int.parse(pages.last);
        return {
          'rows': [
            for (var i = offset; i < offset + 100; i++)
              {
                // Every question comes twice.
                'row': {'question': 'q${i ~/ 2}', 'answer': 'a'},
                'truncated_cells': [if (i < 10) 'answer'],
              },
          ],
        };
      });
      final made = await job.create(
          body({'source': source.id, 'questions': 60}), models);
      await job.finished(made.id);
      expect(pages, ['0', '100']);
      expect(made.examples, 60);
      expect(asked.first, 'q5');
    });

    test('deleting it ends the job', () async {
      final gate = Completer<void>();
      final job = teachers((_, b) async {
        await gate.future;
        return answer(b);
      });
      final made = await job.create(body({'prompts': questions(30)}), models);
      final done = job.finished(made.id);
      await store.deleteDataset(made.id);
      gate.complete();
      await done;
      expect(store.datasets, isEmpty);
      expect(store.datasetFile(made.id).existsSync(), false);
      expect(store.questionsFile(made.id).existsSync(), false);
    });
  });
}
