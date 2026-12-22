import 'dart:io';

import 'package:luma_sync_server/decider_test.dart';
import 'package:test/test.dart';

void main() {
  group('built-in suite', () {
    final suite = DeciderSuite.parse(kStarterDeciderSuite);

    test('parses with every policy used', () {
      expect(suite.cases.length, greaterThanOrEqualTo(50));
      expect(suite.cases.map((c) => c.policy.id).toSet(),
          suite.policies.keys.toSet());
    });

    test('every case explains its answer', () {
      for (final c in suite.cases) {
        expect(c.why, isNotEmpty, reason: c.id);
      }
    });

    test('guessing scores well under the 50% ceiling', () {
      expect(suite.chancePercent, lessThan(25));
    });

    test('no single answer wins a policy by itself', () {
      // A model that always picks the same action must not pass a policy.
      for (final policy in suite.policies.values) {
        final picks = <String, int>{};
        final cases = suite.cases.where((c) =>
            c.policy == policy &&
            c.questions.length == 1 &&
            c.questions.single.type == 'choice');
        for (final c in cases) {
          final e = c.questions.single.expect as String;
          picks[e] = (picks[e] ?? 0) + 1;
        }
        if (cases.isEmpty) continue;
        final top = picks.values.reduce((a, b) => a > b ? a : b);
        expect(top / suite.cases.length, lessThan(0.12),
            reason: '${policy.id}: $picks');
      }
    });

    test('a case request carries the policy, context and post', () {
      final c = suite.cases.first;
      final body = c.request('perplexity/pplx-decider-flash-v1.2');
      expect(body['model'], 'perplexity/pplx-decider-flash-v1.2');
      // Plain text: Respan's models refuse an object state.
      final state = body['state'] as String;
      expect(state, startsWith('POLICY\n'));
      expect(state, contains('HARBOR COMMUNITY RULES'));
      expect(state, contains('"today": "2026-10-16"'));
      expect(state, endsWith('CONTENT\n${c.content}'));
      final q = (body['questions'] as Map)['action'] as Map;
      expect(q['type'], 'choice');
      expect((q['criteria'] as Map).keys, contains('ALLOW'));
    });

    test('Raven gets the same text as a one-message chat', () {
      final c = suite.cases.first;
      expect(c.request('langchain/raven-1')['state'], [
        {'role': 'user', 'content': c.stateText},
      ]);
    });

    test('every built-in question fits Raven\'s 16 options and 10 levels', () {
      for (final q in suite.cases.expand((c) => c.questions)) {
        expect(q.optionCount, lessThanOrEqualTo(q.type == 'score' ? 10 : 16));
      }
    });

    test('a yes/no-only model gets every question split into yes/no ones', () {
      for (final c in suite.cases) {
        final body = c.request('respan/span-01-lite:free');
        final questions = body['questions'] as Map;
        for (final q in questions.values) {
          expect(q['type'], 'noul');
          expect(q['instructions'], isA<String>());
          expect((q['criteria'] as Map).keys, ['true', 'false']);
          expect((q['criteria'] as Map).values, everyElement(isA<String>()));
        }
        final answers = {
          for (final e in questions.entries) e.key: {'noul': 0.1},
        };
        for (final q in c.questions) {
          final key = switch (q.type) {
            'choice' => '${q.name}__${q.expect}',
            'score' => '${q.name}__${q.expect}',
            _ => q.name,
          };
          answers[key] = {
            'noul': q.type == 'noul' && q.expect == false ? 0.1 : 0.9
          };
        }
        final folded = c.foldNoulAnswers(answers);
        for (final q in c.questions) {
          expect(scoreDeciderAnswer(q, folded[q.name]).right, isTrue,
              reason: '${c.id} ${q.name}');
        }
      }
    });
  });

  group('parse', () {
    test('rejects an expect that is not an action', () {
      expect(
          () => DeciderSuite.parse('{"policies":{"p":{"rules":"r","actions":'
              '{"A":"","B":""}}},"cases":[{"id":"x","policy":"p",'
              '"content":"c","expect":"C"}]}'),
          throwsA(isA<FormatException>()
              .having((e) => e.message, 'message', contains('"x"'))));
    });

    test('rejects a score expect outside the levels', () {
      expect(
          () => DeciderSuite.parse('{"policies":{"p":{"rules":"r"}},'
              '"cases":[{"id":"x","policy":"p","content":"c","questions":'
              '{"s":{"type":"score","instructions":"i","criteria":["a","b"]}},'
              '"expect":{"s":2}}]}'),
          throwsFormatException);
    });
  });

  group('scoring', () {
    const choice = DeciderQuestion(
        name: 'action',
        type: 'choice',
        instructions: 'i',
        criteria: {'ALLOW': '', 'REMOVE': ''},
        expect: 'REMOVE');
    const noul = DeciderQuestion(
        name: 'n',
        type: 'noul',
        instructions: 'i',
        criteria: null,
        expect: false);
    const score = DeciderQuestion(
        name: 's',
        type: 'score',
        instructions: 'i',
        criteria: ['0', '1', '2', '3'],
        expect: 2);

    test('choice is right on the top option', () {
      final a = scoreDeciderAnswer(choice, {
        'type': 'choice',
        'choice': 'REMOVE',
        'probabilities': {'ALLOW': 0.3, 'REMOVE': 0.7}
      });
      expect(a.right, isTrue);
      expect(a.pTrue, 0.7);
      final b = scoreDeciderAnswer(choice, {
        'type': 'choice',
        'choice': 'ALLOW',
        'probabilities': {'ALLOW': 0.6, 'REMOVE': 0.4}
      });
      expect(b.right, isFalse);
      expect(b.pTrue, 0.4);
    });

    test('noul splits at one half', () {
      expect(scoreDeciderAnswer(noul, {'noul': 0.49}).right, isTrue);
      expect(scoreDeciderAnswer(noul, {'noul': 0.5}).right, isFalse);
      expect(scoreDeciderAnswer(noul, {'noul': 0.2}).pTrue, closeTo(0.8, 1e-9));
    });

    test('score is right within half a level', () {
      expect(scoreDeciderAnswer(score, {'score': 2.4}).right, isTrue);
      expect(scoreDeciderAnswer(score, {'score': 1.5}).right, isFalse);
    });

    test('a missing answer is wrong', () {
      expect(scoreDeciderAnswer(choice, null).right, isFalse);
      expect(scoreDeciderAnswer(noul, {'type': 'noul'}).right, isFalse);
    });
  });

  group('run', () {
    final suite = DeciderSuite.parse(kStarterDeciderSuite);

    DeciderRun newRun() => DeciderRun(
        id: 'r',
        provider: DeciderProvider.openrouter,
        model: 'perplexity/pplx-decider-flash-v1.2',
        ownKey: false,
        startedAtMs: 0,
        total: suite.cases.length,
        chance: suite.chancePercent);

    test('a model that always answers right scores 100%, priced by tokens',
        () async {
      final byId = {for (final c in suite.cases) c.id: c};
      final run = newRun();
      await runDeciderSuite(run, suite, (body) async {
        final c = byId.values.firstWhere((c) =>
            body['state'] == c.stateText &&
            (body['questions'] as Map).keys.join() ==
                c.questions.map((q) => q.name).join());
        return DeciderReply(inputTokens: 1000, answers: {
          for (final q in c.questions)
            q.name: switch (q.type) {
              'noul' => {'noul': q.expect == true ? 0.9 : 0.1},
              'score' => {'score': (q.expect as int).toDouble()},
              _ => {
                  'choice': q.expect,
                  'probabilities': {q.expect: 1.0}
                },
            },
        });
      }, pricePerMInput: 0.01);
      expect(run.results.length, suite.cases.length);
      expect(run.accuracy, 100);
      expect(run.costPer1k, closeTo(0.01, 1e-12));
    });

    test('a refused key stops the run with its error', () async {
      final run = newRun();
      await runDeciderSuite(run, suite,
          (body) async => const DeciderReply(error: 'HTTP 401', fatal: true));
      expect(run.results, isEmpty);
      expect(run.note, 'HTTP 401');
    });

    test('a model that rejects every request stops after five cases', () async {
      final run = newRun();
      await runDeciderSuite(
          run,
          suite,
          (body) async =>
              const DeciderReply(error: 'HTTP 400: state must be a string'),
          parallel: 1);
      expect(run.results.length, kDeciderEarlyFailures);
      expect(run.note, contains('HTTP 400: state must be a string'));
    });

    test('a later error does not stop a run that was answering', () async {
      final run = newRun();
      var n = 0;
      await runDeciderSuite(run, suite, (body) async {
        n++;
        return n == 1
            ? const DeciderReply(answers: {})
            : const DeciderReply(error: 'HTTP 500');
      }, parallel: 1);
      expect(run.results.length, suite.cases.length);
      expect(run.note, isNull);
    });

    test('the suite fingerprint changes with any edit', () {
      final a = deciderSuiteHash(kStarterDeciderSuite);
      expect(a, hasLength(8));
      expect(deciderSuiteHash(kStarterDeciderSuite), a);
      expect(deciderSuiteHash('$kStarterDeciderSuite '), isNot(a));
    });

    test('runs survive a restart as interrupted', () async {
      final dir = await Directory.systemTemp.createTemp('decider');
      addTearDown(() => dir.delete(recursive: true));
      final store = DeciderTestStore(dir.path);
      final run = newRun()..status = 'running';
      await store.addAll([run]);
      final again = DeciderTestStore(dir.path);
      expect(again.runs.single.status, 'interrupted');
      expect(again.busy, isFalse);
    });
  });

  group('Google AI Studio', () {
    const google = DeciderProvider.google;

    test('takes the bare model name and stores the prefixed one', () {
      expect(google.storedModel('gemini-decision-2'), 'google/gemini-decision-2');
      expect(google.storedModel('google/gemini-decision-2'),
          'google/gemini-decision-2');
      expect(google.modelFor('google/gemini-decision-2'), 'gemini-decision-2');
      expect(DeciderProvider.openrouter.modelFor('google/gemini-decision-2'),
          'google/gemini-decision-2');
    });

    test('gets the state as input and the key in its own header', () {
      final c = DeciderSuite.parse(kStarterDeciderSuite).cases.first;
      final body = google.requestBody(c.request('gemini-decision-2'));
      expect(body.keys, unorderedEquals(['model', 'input', 'questions']));
      expect(body['input'], c.stateText);
      expect(google.authHeader('k').key, 'x-goog-api-key');
      expect(google.authHeader('k').value, 'k');
      final plain = c.request('x/y');
      expect(DeciderProvider.openrouter.requestBody(plain), plain);
    });

    test('every built-in question fits its key rules', () {
      for (final c in DeciderSuite.parse(kStarterDeciderSuite).cases) {
        for (final q in c.questions) {
          expect(q.name, matches(RegExp(r'^[A-Za-z0-9_-]{1,64}$')));
        }
      }
    });

    test('its token count and retry delay are read', () {
      expect(deciderInputTokens({'total_input_tokens': 324}), 324);
      expect(deciderInputTokens({'input_tokens': 12}), 12);
      expect(deciderInputTokens(null), 0);
      expect(
          deciderRetryDelay({
            'code': 429,
            'details': [
              {'@type': 'type.googleapis.com/google.rpc.Help'},
              {'retryDelay': '30.4s'},
            ],
          }),
          31);
      expect(deciderRetryDelay('rate limited'), isNull);
    });

    test('keys are checked and hinted without giving them away', () {
      const key = 'AIzaSyD-000000000000000000ijkl';
      expect(deciderKeyProblem(google, key), isNull);
      expect(deciderKeyProblem(google, 'sk-or-v1-0123456789abcdef'), isNotNull);
      expect(deciderKeyHint(key), 'AIza…ijkl');
    });
  });

  group('medical triage suite', () {
    final suite = DeciderSuite.parse(kStarterMedicalSuite);

    test('parses with every policy used and balanced classes', () {
      expect(DeciderTest.parse('medical'), DeciderTest.medical);
      expect(DeciderTest.medical.starterSuite, kStarterMedicalSuite);
      expect(suite.cases.length, 60);
      expect(suite.cases.map((c) => c.policy.id).toSet(),
          suite.policies.keys.toSet());
      final counts = <String, int>{};
      for (final c in suite.cases) {
        expect(c.why, isNotEmpty, reason: c.id);
        expect(c.questions.single.name, 'urgency');
        expect(c.questions.single.type, 'choice');
        final e = c.questions.single.expect as String;
        counts[e] = (counts[e] ?? 0) + 1;
      }
      expect(counts.keys, unorderedEquals(['LOW', 'MEDIUM', 'URGENT']));
      for (final e in counts.entries) {
        expect(e.value / suite.cases.length, lessThan(0.4),
            reason: 'class imbalance: $counts');
      }
      expect(suite.chancePercent, closeTo(100 / 3, 0.2));
    });

    test('fits Raven and Google limits and round-trips yes/no folding', () {
      for (final c in suite.cases) {
        for (final q in c.questions) {
          expect(q.optionCount, 3);
          expect(q.name, matches(RegExp(r'^[A-Za-z0-9_-]{1,64}$')));
        }
        final body = c.request('respan/span-01-lite:free');
        final questions = body['questions'] as Map;
        final answers = {
          for (final e in questions.entries) e.key: {'noul': 0.1},
        };
        final q = c.questions.single;
        answers['${q.name}__${q.expect}'] = {'noul': 0.9};
        final folded = c.foldNoulAnswers(answers);
        expect(scoreDeciderAnswer(q, folded[q.name]).right, isTrue,
            reason: c.id);
      }
    });

    test('a model that always answers right scores 100%', () async {
      final run = DeciderRun(
          id: 'med',
          provider: DeciderProvider.openrouter,
          model: 'perplexity/pplx-decider-flash-v1.2',
          ownKey: false,
          startedAtMs: 0,
          total: suite.cases.length,
          chance: suite.chancePercent,
          suite: deciderSuiteHash(kStarterMedicalSuite));
      await runDeciderSuite(run, suite, (body) async {
        final c = suite.cases.firstWhere((c) => body['state'] == c.stateText);
        final expectLabel = c.questions.single.expect as String;
        return DeciderReply(inputTokens: 1000, answers: {
          'urgency': {
            'choice': expectLabel,
            'probabilities': {expectLabel: 1.0},
          },
        });
      }, pricePerMInput: 0.01);
      expect(run.results.length, suite.cases.length);
      expect(run.accuracy, 100);
    });

    test('store persists runs in its own file', () async {
      final dir = await Directory.systemTemp.createTemp('decider_med');
      addTearDown(() => dir.delete(recursive: true));
      final store = DeciderTestStore(dir.path, DeciderTest.medical);
      expect(store.suiteText, kStarterMedicalSuite);
      final run = DeciderRun(
          id: 'm1',
          provider: DeciderProvider.openrouter,
          model: 'perplexity/pplx-decider-flash-v1.2',
          ownKey: false,
          startedAtMs: 0,
          total: suite.cases.length,
          chance: suite.chancePercent,
          suite: deciderSuiteHash(kStarterMedicalSuite));
      await store.addAll([run]);
      expect(File('${dir.path}/decider_medical_tests.json').existsSync(),
          isTrue);
      final again = DeciderTestStore(dir.path, DeciderTest.medical);
      expect(again.runs.single.id, 'm1');
    });
  });

  group('support email suite', () {
    final suite = DeciderSuite.parse(kStarterSupportSuite);

    test('every case asks for a department and an urgency', () {
      expect(suite.cases.length, 60);
      expect(suite.cases.map((c) => c.policy.id).toSet(),
          suite.policies.keys.toSet());
      for (final c in suite.cases) {
        expect(c.why, isNotEmpty, reason: c.id);
        expect(c.questions.map((q) => (q.name, q.type)),
            [('department', 'choice'), ('urgency', 'score')]);
        expect(c.questions.first.optionCount, lessThanOrEqualTo(16));
      }
    });

    test('every department is an answer and none wins by itself', () {
      for (final p in suite.policies.values) {
        final picks = <String, int>{};
        final cases = suite.cases.where((c) => c.policy == p);
        for (final c in cases) {
          final e = c.questions.first.expect as String;
          picks[e] = (picks[e] ?? 0) + 1;
        }
        expect(picks.keys.toSet(), p.actions.keys.toSet());
        expect(picks.values.reduce((a, b) => a > b ? a : b) / cases.length,
            lessThan(0.3),
            reason: '${p.id}: $picks');
      }
      final levels = <Object, int>{};
      for (final c in suite.cases) {
        final e = c.questions.last.expect;
        levels[e] = (levels[e] ?? 0) + 1;
      }
      expect(levels.keys.toSet(), {0, 1, 2, 3});
      expect(levels.values.every((n) => n / suite.cases.length < 0.4), isTrue,
          reason: '$levels');
      expect(suite.chancePercent, lessThan(5));
    });

    test('a model that only routes gets no case but shows its departments',
        () async {
      final run = DeciderRun(
          id: 's',
          provider: DeciderProvider.openrouter,
          model: 'x/y',
          ownKey: false,
          startedAtMs: 0,
          total: suite.cases.length,
          chance: suite.chancePercent);
      await runDeciderSuite(run, suite, (body) async {
        final c = suite.cases.firstWhere((c) => body['state'] == c.stateText);
        final q = c.questions.first;
        return DeciderReply(answers: {
          'department': {
            'choice': q.expect,
            'probabilities': {q.expect: 1.0},
          },
        });
      });
      expect(run.accuracy, 0);
      expect(run.byQuestion, {'department': 100.0, 'urgency': 0.0});
      final again = DeciderRun.fromJson(run.toJson())!;
      expect(again.summaryJson()['byQuestion'], run.byQuestion);
    });

    test('suites that ask one thing have no figures per question', () {
      final run = DeciderRun(
          id: 'm',
          provider: DeciderProvider.openrouter,
          model: 'x/y',
          ownKey: false,
          startedAtMs: 0,
          total: 1,
          chance: 0,
          results: [
            const DeciderCaseResult(
                id: 'c',
                skill: 's',
                policy: 'p',
                right: true,
                pTrue: 1,
                expected: 'A',
                got: 'A',
                ms: 1),
          ]);
      expect(run.summaryJson().containsKey('byQuestion'), isFalse);
    });

    test('its runs are kept apart from the moderation runs', () async {
      final dir = await Directory.systemTemp.createTemp('decider_support');
      addTearDown(() => dir.delete(recursive: true));
      final store = DeciderTestStore(dir.path, DeciderTest.support);
      expect(store.suiteText, kStarterSupportSuite);
      await store.persist();
      expect(File('${dir.path}/decider_support_tests.json').existsSync(),
          isTrue);
      expect(File('${dir.path}/decider_tests.json').existsSync(), isFalse);
    });
  });

  test('only Prism is ruled out for its fixed questions', () {
    expect(deciderFixedQuestions('morph/prism'), isTrue);
    expect(deciderFixedQuestions('morph/prism:free'), isTrue);
    expect(deciderFixedQuestions('morph/reflex'), isFalse);
    expect(deciderFixedQuestions('langchain/raven-1'), isFalse);
  });

  test('extraction-only catalog models are left out', () {
    expect(deciderServesDecisions({'endpoints': ['/api/alpha/extractions']}), isFalse);
    expect(
        deciderServesDecisions({
          'endpoints': ['/api/alpha/decisions', '/api/alpha/extractions']
        }),
        isTrue);
    expect(
        deciderServesDecisions({
          'endpoints': ['/api/v1/decisions', '/api/alpha/extractions']
        }),
        isTrue);
    expect(deciderServesDecisions({'id': 'x'}), isTrue);
  });
}
