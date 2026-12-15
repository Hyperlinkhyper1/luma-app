import 'dart:convert';
import 'dart:io';

import 'package:luma_sync_server/admin_ai_lab.dart';
import 'package:luma_sync_server/ai_benchmark_store.dart';
import 'package:luma_sync_server/ai_lab.dart';
import 'package:luma_sync_server/ai_lab_dataset.dart';
import 'package:luma_sync_server/ai_model_catalog.dart';
import 'package:luma_sync_server/ai_usage_store.dart';
import 'package:luma_sync_server/api.dart';
import 'package:luma_sync_server/chat_store.dart';
import 'package:luma_sync_server/family_store.dart';
import 'package:luma_sync_server/mail.dart';
import 'package:luma_sync_server/recipe_store.dart';
import 'package:luma_sync_server/store.dart';
import 'package:luma_sync_server/subway_store.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

void main() {
  group('reading data', () {
    List<Map<String, dynamic>> read(String name, String text) =>
        parseAiLabFile(name, utf8.encode(text)).examples;
    const hello = {
      'messages': [
        {'role': 'user', 'content': 'Hi'},
        {'role': 'assistant', 'content': 'Hello'},
      ],
    };

    test('every accepted shape becomes the same chat', () {
      expect(read('a.jsonl', '{"prompt":"Hi","response":"Hello"}\n\n'), [hello]);
      expect(read('a.json', '[{"question":" Hi ","answer":"Hello"}]'), [hello]);
      expect(
          read('a.json',
              '{"data":[{"conversations":[{"from":"human","value":"Hi"},{"from":"gpt","value":"Hello"}]}]}'),
          [hello]);
      expect(read('a.csv', '\uFEFFPrompt,Response\r\nHi,Hello\r\n'), [hello]);
      expect(read('a.csv', 'prompt;response\nHi;Hello'), [hello]);
      expect(read('a.json', '[{"input":"Hi","output":"Hello"}]'), [hello]);
      expect(read('a.json', '[{"problem":"Hi","solution":"Hello"}]'), [hello]);
      expect(
          read('a.json',
              '[{"messages":[{"role":"user","content":[{"type":"text","text":"Hi"}]},{"role":"assistant","content":"Hello"}]}]'),
          [hello]);
    });

    test('csv fields may hold quotes, separators and line breaks', () {
      final rows = read('a.csv', 'prompt,response\n"a, ""b""","one\ntwo"\n');
      expect(rows.single['messages'][0]['content'], 'a, "b"');
      expect(rows.single['messages'][1]['content'], 'one\ntwo');
      expect(() => read('a.csv', 'prompt,response\n"open,x'),
          throwsFormatException);
    });

    test('extra context and instructions are kept', () {
      final row = aiLabExample({
        'system': 'Be kind',
        'instruction': 'Sum up',
        'context': 'A text',
        'response': 'Short',
      })!;
      expect([for (final m in row['messages'] as List) m['role']],
          ['system', 'user', 'assistant']);
      expect(row['messages'][1]['content'], 'Sum up\n\nA text');
    });

    test('rows without data are skipped, files without data refused', () {
      final parsed = parseAiLabFile(
          'a.jsonl', utf8.encode('{"text":"x"}\n{"other":1}\n{"prompt":"q"}'));
      expect(parsed.examples, [
        {'text': 'x'}
      ]);
      expect(parsed.skipped, 2);
      expect(() => read('a.jsonl', '{"other":1}'), throwsFormatException);
      expect(() => read('a.jsonl', 'nope'), throwsFormatException);
      expect(() => read('a.exe', 'x'), throwsFormatException);
    });
  });

  group('rows with images or audio', () {
    const image = {'src': 'https://x/a.png', 'height': 2, 'width': 2};
    const audio = [
      {'src': 'https://x/a.wav', 'type': 'audio/wav'}
    ];
    List<String> read(Map row) => [
          for (final m in aiLabMediaExample(row)!['messages'] as List)
            m['content'] as String,
        ];

    test('every common shape becomes a chat about the file', () {
      expect(read({'image': image, 'question': 'What?', 'answers': ['A', 'B']}),
          ['What?', 'A']);
      expect(
          read({
            'images': [image],
            'texts': [
              {'user': 'One?', 'assistant': '1'},
              {'user': 'Two?', 'assistant': '2'},
            ],
          }),
          ['One?', '1', 'Two?', '2']);
      expect(
          read({
            'image': image,
            'conversations': [
              {'from': 'human', 'value': '<image>\nWhat?'},
              {'from': 'gpt', 'value': 'That'},
            ],
          }),
          ['What?', 'That']);
      expect(read({'image': image, 'caption': 'A cat'}),
          ['Describe this image.', 'A cat']);
      expect(read({'audio': audio, 'caption': 'Rain'}),
          ['Describe this sound.', 'Rain']);
      expect(read({'audio': audio, 'text': 'HELLO THERE'}),
          ['Write down what is said.', 'Hello there']);
      // The question is in the recording, so its text is left out.
      expect(read({'question_audio': audio, 'question': 'Who?', 'answer': 'Me'}),
          ['', 'Me']);
      expect(
          aiLabMediaExample({'image': image, 'caption': 'A cat'})!['media'], [
        {'kind': 'image', 'src': 'https://x/a.png'}
      ]);
    });

    test('rows without a file, without words or with too much are refused', () {
      expect(aiLabMediaExample({'question': 'q', 'answer': 'a'}), isNull);
      expect(aiLabMediaExample({'image': image, 'label': 3}), isNull);
      expect(
          aiLabMediaExample({
            'images': [image, image, image, image, image],
            'caption': 'x',
          }),
          isNull);
      final trainer = File('ai_lab/trainer.py').readAsStringSync();
      expect(trainer, contains(RegExp('MAX_MEDIA = $kAiLabMaxMedia\\b')));
      expect(trainer, contains('SENSES = ("${kAiLabSenses.join('", "')}")'));
    });

    test('a preview finds out what is in a dataset', () async {
      final seen = await aiLabPreviewDataset(
          {'id': 'a/b', 'config': 'default', 'split': 'train'},
          (_) async => {
                'rows': [
                  {
                    'row': {'image': image, 'caption': 'A cat'}
                  },
                ],
              });
      expect(seen['verdict'], 'ok');
      expect(seen['senses'], ['image']);
      expect(seen['examples'][0]['media'][0]['kind'], 'image');
    });

    test('only files of the dataset viewer are passed on', () {
      const host = 'https://datasets-server.huggingface.co';
      expect(aiLabHubMediaUrl('$host/assets/a/b.png?Expires=1').host,
          'datasets-server.huggingface.co');
      expect(aiLabHubMediaType(Uri.parse('$host/assets/a/b.png?Expires=1')),
          'image/png');
      expect(aiLabHubMediaType(Uri.parse('$host/assets/a/b.html')), isNull);
      for (final bad in [
        null,
        '',
        '$host/splits?dataset=x',
        '$host/assets/../splits',
        'http://datasets-server.huggingface.co/assets/a.png',
        'https://datasets-server.huggingface.co:8080/assets/a.png',
        'https://datasets-server.huggingface.co@evil.com/assets/a.png',
        'https://localhost/assets/a.png',
      ]) {
        expect(() => aiLabHubMediaUrl(bad), throwsA(isA<AiLabProblem>()),
            reason: '$bad');
      }
    });

    test('chat files are checked against what the model takes in', () {
      List<Map<String, dynamic>> chat(String kind, {String text = ''}) =>
          aiLabChatMessages([
            {
              'role': 'user',
              'content': text,
              'media': [
                {'kind': kind, 'data': 'AAAA'}
              ],
            },
          ], senses: ['image']);
      expect(chat('image').single['media'], [
        {'kind': 'image', 'data': 'AAAA'}
      ]);
      expect(() => chat('audio', text: 'Hi'), throwsA(isA<AiLabProblem>()));
      expect(
          () => aiLabChatMessages([
                {'role': 'user', 'content': ' '}
              ]),
          throwsA(isA<AiLabProblem>()));
    });

    test('images and audio each have recommended datasets', () {
      for (final sense in kAiLabSenses) {
        expect(kAiLabPickedDatasets.where((d) => d.senses.contains(sense)),
            isNotEmpty);
      }
    });
  });

  group('run settings', () {
    Map<String, dynamic> config(Map<String, dynamic> body) =>
        aiLabRunConfig({'name': 'Luma Één!', ...body}, 'abcdef0123456789');

    test('fills in defaults and a repo name Hugging Face accepts', () {
      final c = config({'kind': 'finetune', 'baseModel': 'Qwen/Qwen3-4B'});
      expect(c['repoName'], 'luma-luma-n-abcdef');
      expect(c['epochs'], 3);
      expect(c['loraRank'], 16);
      final s = config({'kind': 'scratch', 'size': 'small'});
      expect(s['maxSteps'], 5000);
      expect(s['checkpointSteps'], 250);
      expect(s['shape']['layers'], 8);
    });

    test('refuses what the trainer cannot run', () {
      for (final body in [
        {'kind': 'other'},
        {'kind': 'finetune', 'baseModel': '../../etc'},
        {'kind': 'finetune', 'baseModel': 'a/b', 'epochs': 0},
        {'kind': 'finetune', 'baseModel': 'a/b', 'contextLength': 777},
        {'kind': 'finetune', 'baseModel': 'a/b', 'learningRate': 5},
        {'kind': 'scratch', 'size': 'huge'},
        {'kind': 'scratch', 'size': 'tiny', 'maxSteps': 1},
        {'kind': 'scratch', 'size': 'tiny', 'name': '  '},
      ]) {
        expect(() => config(body), throwsA(isA<AiLabProblem>()), reason: '$body');
      }
    });

    test('a model can grow from every size to just under 3B', () {
      for (final start in kAiLabShapes) {
        final growth = aiLabGrowth(start.toJson());
        expect(growth.last.params, inInclusiveRange(2900000000, 3000000000));
        var last = start;
        for (final next in growth) {
          expect(next.params, greaterThan(last.params));
          expect(next.inner, greaterThanOrEqualTo(last.inner));
          expect(next.layers, greaterThanOrEqualTo(last.layers));
          expect(next.vocab, start.vocab);
          // Old attention heads only fit in when all are equally wide.
          expect(next.width, next.heads * (start.width ~/ start.heads));
          last = next;
        }
        expect(aiLabGrowth(last.toJson()), isEmpty);
      }
    });

    test('every base model on offer is within the limit', () {
      for (final m in kAiLabBaseModels) {
        expect(m.params, lessThanOrEqualTo(kAiLabMaxParams));
        expect(aiLabHubIdPattern.hasMatch(m.id), isTrue);
      }
      final trainer = File('ai_lab/trainer.py').readAsStringSync();
      expect(trainer, contains('MAX_PARAMS = 8_500_000_000'));
    });
  });

  test('hub lookups report size, licence and subsets', () async {
    final model = await aiLabHubLookup('model', 'a/b', (uri) async {
      expect('$uri', 'https://huggingface.co/api/models/a/b');
      return {
        'safetensors': {'total': 9000000000},
        'gated': 'manual',
        'cardData': {'license': 'mit'},
      };
    });
    expect(model, containsPair('tooBig', true));
    expect(model, containsPair('gated', true));
    final data = await aiLabHubLookup('dataset', 'a/b', (uri) async {
      expect(uri.host, 'datasets-server.huggingface.co');
      return {
        'splits': [
          {'config': 'default', 'split': 'train'}
        ]
      };
    });
    expect(data['splits'], hasLength(1));
    expect(() => aiLabHubLookup('model', 'a/b/c', (_) async => {}),
        throwsA(isA<AiLabProblem>()));
  });

  test('topics about images and audio are not limited to text', () async {
    late Uri asked;
    await aiLabBrowseDatasets({'topic': 'speech'}, (uri) async {
      asked = uri;
      return [];
    });
    expect(asked.queryParametersAll['filter'],
        ['library:datasets', 'task_categories:automatic-speech-recognition']);
  });

  test('browsing lists what Hugging Face returns and nothing odd', () async {
    late Uri asked;
    final page = await aiLabBrowseDatasets(
        {'q': 'tiny', 'topic': 'code', 'sort': 'trending', 'limit': '10'},
        (uri) async {
      asked = uri;
      return [
        {
          'id': 'a/b',
          'likes': 5,
          'downloads': 9,
          'gated': 'auto',
          'description': ' Some\n\ttext.… See the full description on x',
          'tags': ['license:mit', 'size_categories:n<1K', 'code'],
        },
        {'id': '../etc', 'likes': 1},
        for (var i = 0; i < 9; i++) {'id': 'x/$i'},
      ];
    });
    expect(asked.queryParametersAll['filter'],
        ['task_categories:text-generation', 'library:datasets', 'code']);
    expect(asked.queryParameters['sort'], 'trendingScore');
    expect(asked.queryParameters['search'], 'tiny');
    expect(page['more'], true);
    final list = page['datasets'] as List;
    expect(list, hasLength(9));
    expect(list.first, {
      'id': 'a/b',
      'downloads': 9,
      'likes': 5,
      'gated': true,
      'about': 'Some text.',
      'license': 'mit',
      'rows': 'n<1K',
    });
  });

  test('a preview says whether the trainer can read a dataset', () async {
    Future<Map<String, dynamic>> preview(List<Map> rows) => aiLabPreviewDataset(
        {'id': 'a/b', 'config': 'default', 'split': 'train'},
        (_) async => {'rows': rows});
    final good = await preview([
      {
        'row': {'question': 'q', 'answer': 'a'}
      },
      {
        'row': {'question': 'q'}
      },
    ]);
    expect(good['verdict'], 'ok');
    expect(good['format'], 'chat');
    expect([good['usable'], good['judged']], [1, 2]);

    final agent = await preview([
      {
        'row': {
          'messages': [
            {'role': 'user', 'content': 'q'},
            {'role': 'tool', 'content': 'x'},
          ],
          'tools': [],
        }
      },
      {
        'row': {'messages': '[{"role":'},
        'truncated_cells': ['messages'],
      },
    ]);
    expect(agent['verdict'], 'no');
    expect(agent['problem'], contains('tool calls'));

    final long = await preview([
      {
        'row': {'messages': '[{"role":'},
        'truncated_cells': ['messages'],
      },
    ]);
    expect(long['verdict'], 'unknown');

    // Hugging Face's own columns for agent sessions, whose cells are always
    // too long to arrive whole.
    final sessions = await preview([
      {
        'row': {
          for (final column in kAiLabSessionLogColumns) column: 'x',
          'messages': '[{"role":',
        },
        'truncated_cells': ['messages', 'trace'],
      },
    ]);
    expect(sessions['verdict'], 'no');
    expect(sessions['problem'], contains('coding agent'));
    final trainer = File('ai_lab/trainer.py').readAsStringSync();
    expect(
        trainer,
        contains('SESSION_LOG_COLUMNS = '
            '{"${kAiLabSessionLogColumns.join('", "')}"}'));
    expect(
        () => aiLabPreviewDataset(
            {'id': 'a/b', 'config': '../x', 'split': 'train'}, (_) async => {}),
        throwsA(isA<AiLabProblem>()));
  });

  test('the notebook has the lines the download fills in', () {
    final notebook = jsonDecode(
        File('ai_lab/luma_ai_lab.ipynb').readAsStringSync()) as Map;
    final source = [
      for (final cell in notebook['cells'] as List)
        (cell['source'] as List).join(),
    ].join('\n');
    expect(source, contains('RUN_CODE = ""'));
    expect(source, contains('"https://sync.luma-app.cc"'));
    expect(AdminAiLab.script, contains("'https://sync.luma-app.cc'"));
  });

  group('server', () {
    late Directory dir;
    late Handler handler;

    Future<Handler> open() async => Api(
          await Store.open(dir.path),
          ServerConfig(
            port: 0,
            dataDir: dir.path,
            allowRegistration: true,
            maxBlobBytes: 1024 * 1024,
            tokenTtl: const Duration(days: 30),
            corsOrigin: '*',
            trustProxy: false,
            verificationTtl: const Duration(hours: 24),
            maxVerificationEmailsPerHour: 50,
            approvalMode: ApprovalMode.open,
            adminKey: 'test-admin-key',
            mistralApiKey: null,
            googleApiKey: null,
            itadApiKey: null,
            groceriesUrl: '',
            groceriesAdminKey: null,
            artificialAnalysisKey: null,
            repoPath: null,
            wikiDir: null,
            publicUrl: 'https://sync.example.com',
            oauthProviders: const {},
          ),
          Mailer(MailConfig.fromEnvironment(const {})),
          await FamilyStore.open(dir.path),
          await ChatStore.open(dir.path),
          await AiUsageStore.open(dir.path),
          await SubwayStore.open(dir.path),
          await RecipeStore.open(dir.path),
          await AiModelCatalogStore.open(dir.path),
          await AiBenchmarkStore.open(dir.path),
        ).handler;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('luma_ai_lab_test');
      handler = await open();
    });
    tearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    Future<(int, dynamic)> send(String method, String path,
        {Object? json, Object? body, String? code, bool admin = true}) async {
      final response = await handler(Request(
        method,
        Uri.parse('http://localhost$path'),
        headers: {
          if (code != null) 'Authorization': 'Bearer $code',
          if (admin && code == null) 'x-admin-key': 'test-admin-key',
          if (path.startsWith('/admin/')) 'Origin': 'http://localhost',
        },
        body: json != null ? jsonEncode(json) : body,
      ));
      final text = await response.readAsString();
      try {
        return (response.statusCode, jsonDecode(text));
      } on FormatException {
        return (response.statusCode, text);
      }
    }

    Future<String> upload([String text = '{"prompt":"Hi","response":"Yo"}']) async {
      final (status, body) = await send(
          'POST', '/admin/ai-lab/datasets/upload?name=Mine&file=a.jsonl',
          body: text);
      expect(status, 200, reason: '$body');
      return body['dataset']['id'] as String;
    }

    Future<(String, String)> newRun(String dataset) async {
      final (status, body) = await send('POST', '/admin/ai-lab/runs', json: {
        'name': 'Mini',
        'kind': 'finetune',
        'baseModel': 'Qwen/Qwen3-0.6B',
        'datasetIds': [dataset],
      });
      expect(status, 200, reason: '$body');
      final id = body['run']['id'] as String;
      final (_, coded) =
          await send('POST', '/admin/ai-lab/runs/$id/code', json: {});
      return (id, coded['code'] as String);
    }

    final session = 'a' * 32;

    test('everything is closed without the right credential', () async {
      final dataset = await upload();
      final (id, code) = await newRun(dataset);
      for (final path in ['/admin/ai-lab', '/admin/ai-lab/runs/$id']) {
        expect((await send('GET', path, admin: false)).$1, 302);
      }
      for (final path in ['job', 'trainer.py', 'datasets/$dataset']) {
        final url = '/api/v1/ai-lab/$path';
        expect((await send('GET', url, admin: false)).$1, 401);
        expect((await send('GET', url, code: 'lab_wrong')).$1, 401);
        // The admin key is no run code.
        expect((await send('GET', url)).$1, 401);
      }
      final (_, state) = await send('GET', '/admin/ai-lab');
      expect(jsonEncode(state), isNot(contains('codeHash')));
      expect(
          File('${dir.path}/ai_lab/index.json').readAsStringSync(),
          isNot(contains(code)));
    });

    test('a run code only reaches its own datasets, and a new one replaces it',
        () async {
      final mine = await upload();
      final other = await upload();
      final (id, code) = await newRun(mine);
      final (ok, text) =
          await send('GET', '/api/v1/ai-lab/datasets/$mine', code: code);
      expect(ok, 200);
      expect(jsonEncode(text), contains('Yo'));
      expect(
          (await send('GET', '/api/v1/ai-lab/datasets/$other', code: code)).$1,
          404);
      await send('POST', '/admin/ai-lab/runs/$id/code', json: {});
      expect((await send('GET', '/api/v1/ai-lab/trainer.py', code: code)).$1,
          401);
    });

    test('a run goes from waiting to done, and survives a restart', () async {
      final (id, code) = await newRun(await upload());
      final (_, job) =
          await send('GET', '/api/v1/ai-lab/job?session=$session', code: code);
      expect(job['config']['baseModel'], 'Qwen/Qwen3-0.6B');
      expect(job['datasets'], hasLength(1));

      Future<dynamic> report(Map<String, dynamic> body) async {
        final (status, answer) = await send('POST', '/api/v1/ai-lab/report',
            code: code, json: {'session': session, ...body});
        expect(status, 200, reason: '$answer');
        return answer;
      }

      expect(
          await report({
            'status': 'training',
            'step': 0,
            'totalSteps': 10,
            'info': {'gpu': 'T4', 'repo': 'me/luma-mini', 'secret': 'x'},
          }),
          {'stop': false});
      await report({
        'step': 4,
        'metrics': [
          {'step': 2, 'loss': 2.5, 'junk': 'x'},
          {'step': 4, 'loss': 2.0},
          {'step': -1, 'loss': 1},
          'nonsense',
        ],
        'samples': [
          {'label': 'before', 'prompt': 'Hi', 'text': '<b>x</b>', 'step': 0}
        ],
        'logs': [
          {'at': 1, 'text': 'going'}
        ],
      });

      await send('POST', '/admin/ai-lab/runs/$id/stop', json: {});
      expect((await report({'step': 5}))['stop'], true);
      await report({'status': 'stopped'});

      // Resuming from step 2 drops the points that will be made again.
      await send('GET', '/api/v1/ai-lab/job?session=$session', code: code);
      expect((await report({'status': 'training', 'step': 2}))['stop'], false);
      await report({'status': 'done', 'step': 10});
      // Nothing moves a finished run back.
      await report({'status': 'failed', 'error': 'late'});

      handler = await open();
      final (_, detail) = await send('GET', '/admin/ai-lab/runs/$id');
      expect(detail['run']['status'], 'done');
      expect(detail['run']['info'], {'gpu': 'T4', 'repo': 'me/luma-mini'});
      expect(detail['metrics'], [
        {'step': 2, 'loss': 2.5}
      ]);
      expect(detail['samples'], hasLength(1));
      expect(detail['logs'].single['text'], 'going');
    });

    test('a second notebook takes over and the first is told to stop',
        () async {
      final (_, code) = await newRun(await upload());
      await send('GET', '/api/v1/ai-lab/job?session=$session', code: code);
      await send('GET', '/api/v1/ai-lab/job?session=${'b' * 32}', code: code);
      final (_, answer) = await send('POST', '/api/v1/ai-lab/report',
          code: code, json: {'session': session, 'status': 'training'});
      expect(answer['stop'], true);
      expect(answer['takenOver'], true);
    });

    test('a run that failed on bad data can drop it and try again', () async {
      final bad = await upload();
      final good = await upload();
      final (id, code) = await newRun(bad);
      Future<(int, dynamic)> report(String status, int step) =>
          send('POST', '/api/v1/ai-lab/report',
              code: code,
              json: {'session': session, 'status': status, 'step': step});
      Future<(int, dynamic)> job() =>
          send('GET', '/api/v1/ai-lab/job?session=$session', code: code);
      await job();
      await report('preparing', 0);
      final delete = '/admin/ai-lab/datasets/$bad/delete';
      expect((await send('POST', delete, json: {})).$1, 400);
      await report('failed', 0);

      expect((await send('POST', delete, json: {})).$1, 200);
      expect((await job()).$1, 409);
      final (status, _) = await send(
          'POST', '/admin/ai-lab/runs/$id/datasets',
          json: {'datasetIds': [good]});
      expect(status, 200);
      final (_, page) = await send('GET', '/admin/ai-lab/runs/$id');
      expect(page['run']['status'], 'waiting');
      final (_, fresh) = await job();
      expect((fresh['datasets'] as List).single['id'], good);

      await report('training', 5);
      await report('stopped', 5);
      final (late, _) = await send('POST', '/admin/ai-lab/runs/$id/datasets',
          json: {'datasetIds': [good]});
      expect(late, 400);
    });

    test('a finished model learns further, grows, and can be put back',
        () async {
      final first = await upload();
      final second = await upload();
      final (_, made) = await send('POST', '/admin/ai-lab/runs', json: {
        'name': 'Seed',
        'kind': 'scratch',
        'size': 'small',
        'datasetIds': [first],
      });
      final id = made['run']['id'] as String;
      final url = '/admin/ai-lab/runs/$id';
      final (_, coded) = await send('POST', '$url/code', json: {});
      final code = coded['code'] as String;
      Future<dynamic> job() async => (await send(
              'GET', '/api/v1/ai-lab/job?session=$session',
              code: code))
          .$2;
      Future<dynamic> report(Map<String, dynamic> body) async => (await send(
              'POST', '/api/v1/ai-lab/report',
              code: code, json: {'session': session, ...body}))
          .$2;
      Future<(int, dynamic)> further(Map<String, dynamic> body) =>
          send('POST', '$url/further', json: {
            'datasetIds': [second],
            ...body
          });
      Future<dynamic> page() async => (await send('GET', url)).$2;
      Future<void> train(int step) async {
        await job();
        await report({'status': 'preparing'});
        await report({
          'status': 'training',
          'step': step,
          'info': {'repo': 'me/luma-seed', 'params': 25000000 + step},
          'metrics': [
            {'step': step, 'loss': 1.5}
          ],
        });
      }

      expect((await further({})).$1, 400);
      await train(5);
      await report({'status': 'done', 'step': 5000});

      for (final bad in [
        {'size': 'tiny'},
        {'size': 'small'},
        {'size': '9xl'},
        {'maxSteps': 1},
        {'datasetIds': <String>[]},
      ]) {
        expect((await further(bad)).$1, 400, reason: '$bad');
      }
      expect((await page())['run']['status'], 'done');

      expect((await further({'size': '5xl', 'maxSteps': 800})).$1, 200);
      // The notebook that still has the test chat open lets go.
      expect((await report({'status': 'training'}))['stop'], true);
      // It can be changed for as long as nothing was trained.
      expect((await further({'size': 'xl', 'maxSteps': 900})).$1, 200);
      final waiting = await page();
      expect(waiting['run']['status'], 'waiting');
      expect((waiting['growth'] as List).first['id'], 'medium');
      expect(waiting['metrics'], hasLength(1));

      final next = await job();
      final config = next['config'];
      expect(config['shape']['width'], 1024);
      expect(config['maxSteps'], 900);
      expect(config['grownFrom'], 25000005);
      expect(config['repoName'], made['run']['config']['repoName']);
      expect(config['history'], [
        {
          'data': ['Mine'],
          'maxSteps': 5000,
          'params': 25000005,
        }
      ]);
      expect((next['datasets'] as List).single['id'], second);

      await train(7);
      expect((await page())['metrics'], [
        {'step': 7, 'loss': 1.5}
      ]);
      expect((await further({})).$1, 400);
      expect((await send('POST', '$url/further-cancel', json: {})).$1, 400);
      await report({'status': 'stopped'});
      handler = await open();
      expect((await send('POST', '$url/further-cancel', json: {})).$1, 200);
      final back = await page();
      expect(back['run']['status'], 'done');
      expect(back['run']['config'], made['run']['config']);
      expect(back['run']['datasetIds'], [first]);
      expect(back['run']['info']['params'], 25000005);
      expect(back['run'], isNot(contains('trained')));
      expect(back['metrics'], isEmpty);

      expect((await further({'size': 'xl'})).$1, 200);
      final again = (await job())['config']['training'];
      expect(again, isNot(config['training']));
      await train(9);
      await report({'status': 'done', 'step': 5000});
      final done = await page();
      expect(done['run'], isNot(contains('trained')));
      expect((done['growth'] as List).first['id'], '2xl');
      expect((await further({})).$1, 200);
      final third = (await job())['config'];
      expect(third['history'], hasLength(2));
      expect(third['shape']['width'], 1024);
      expect(third, isNot(contains('grownFrom')));
    });

    test('a fine-tuned model learns further but keeps its size', () async {
      final (id, code) = await newRun(await upload());
      final other = await upload();
      await send('GET', '/api/v1/ai-lab/job?session=$session', code: code);
      await send('POST', '/api/v1/ai-lab/report', code: code, json: {
        'session': session,
        'status': 'done',
        'info': {'repo': 'me/luma-mini'},
      });
      final url = '/admin/ai-lab/runs/$id/further';
      final body = {
        'datasetIds': [other],
        'epochs': 1.5,
      };
      expect((await send('POST', url, json: {...body, 'size': 'xl'})).$1, 400);
      expect((await send('POST', url, json: body)).$1, 200);
      final (_, job) =
          await send('GET', '/api/v1/ai-lab/job?session=$session', code: code);
      expect(job['config']['epochs'], 1.5);
      expect(job['config']['training'], isNotEmpty);
    });

    test('a model can take in images and audio, from the start or later',
        () async {
      Future<String> hub(List<String> senses) async {
        final (status, body) =
            await send('POST', '/admin/ai-lab/datasets/hub', json: {
          'hubId': 'a/b',
          'hubConfig': 'default',
          'hubSplit': 'train',
          'senses': senses,
        });
        expect(status, 200, reason: '$body');
        return body['dataset']['id'] as String;
      }

      final text = await upload();
      final images = await hub(['image', 'smell']);
      final audio = await hub(['audio']);
      Future<(int, dynamic)> make(List<String> senses, List<String> data,
              [Map<String, dynamic> more = const {}]) =>
          send('POST', '/admin/ai-lab/runs', json: {
            'name': 'Mini',
            'kind': 'finetune',
            'baseModel': 'Qwen/Qwen3-0.6B',
            'senses': senses,
            'datasetIds': data,
            ...more,
          });
      expect((await make(['image'], [text])).$2['message'],
          contains('dataset with images'));
      expect((await make([], [text, images])).$2['message'],
          contains('does not take in'));
      const scratch = {'kind': 'scratch', 'size': 'tiny'};
      expect((await make(['image'], [images], scratch)).$2['message'],
          contains('plain text'));
      expect(
          (await make(['image'], [text, images],
                  {...scratch, 'contextLength': 128}))
              .$1,
          400);
      expect((await make(['image'], [text, images], scratch)).$1, 200);

      final (status, made) = await make(['image'], [images]);
      expect(status, 200, reason: '$made');
      expect(made['run']['config']['senses'], ['image']);
      final id = made['run']['id'] as String;
      expect(
          (await send('POST', '/admin/ai-lab/runs/$id/datasets', json: {
            'senses': ['audio'],
            'datasetIds': [audio],
          }))
              .$1,
          200);
      final (_, coded) =
          await send('POST', '/admin/ai-lab/runs/$id/code', json: {});
      final code = coded['code'] as String;
      Future<dynamic> job() async => (await send(
              'GET', '/api/v1/ai-lab/job?session=$session',
              code: code))
          .$2;
      expect((await job())['config']['senses'], ['audio']);
      expect((await job())['datasets'][0]['senses'], ['audio']);
      await send('POST', '/api/v1/ai-lab/report', code: code, json: {
        'session': session,
        'status': 'done',
        'info': {'repo': 'me/luma-mini'},
      });

      // What it can already do stays, also without new data for it.
      final url = '/admin/ai-lab/runs/$id/further';
      expect(
          (await send('POST', url, json: {
            'datasetIds': [text],
            'senses': ['image'],
          }))
              .$1,
          400);
      expect(
          (await send('POST', url, json: {
            'datasetIds': [images],
            'senses': ['image'],
          }))
              .$1,
          200);
      expect((await job())['config']['senses'], ['image', 'audio']);
      await send('POST', '$url-cancel', json: {});
      final (_, page) = await send('GET', '/admin/ai-lab/runs/$id');
      expect(page['run']['config']['senses'], ['audio']);
    });

    test('examples can be added and removed, and an idle dataset can go',
        () async {
      final (_, made) = await send('POST', '/admin/ai-lab/datasets/new',
          json: {'name': 'Own'});
      final id = made['dataset']['id'] as String;
      final empty = await send('POST', '/admin/ai-lab/runs', json: {
        'name': 'x',
        'kind': 'scratch',
        'size': 'tiny',
        'datasetIds': [id],
      });
      expect(empty.$1, 400);
      for (final n in [1, 2]) {
        final (status, _) = await send(
            'POST', '/admin/ai-lab/datasets/$id/add', json: {
          'example': {'prompt': 'q$n', 'response': 'a$n'}
        });
        expect(status, 200);
      }
      await send('POST', '/admin/ai-lab/datasets/$id/remove',
          json: {'index': 0});
      final (_, page) = await send('GET', '/admin/ai-lab/datasets/$id');
      expect(page['dataset']['examples'], 1);
      expect(page['examples'].single['messages'][0]['content'], 'q2');

      final (run, _) = await newRun(id);
      final delete = '/admin/ai-lab/datasets/$id/delete';
      expect((await send('POST', delete, json: {})).$1, 200);
      final (_, left) = await send('GET', '/admin/ai-lab/runs/$run');
      expect(left['run']['datasetIds'], isEmpty);
      expect(File('${dir.path}/ai_lab/datasets/$id.jsonl').existsSync(), false);
    });

    test('the test chat passes questions on and answers back', () async {
      final (id, code) = await newRun(await upload());
      await send('GET', '/api/v1/ai-lab/job?session=$session', code: code);
      final ask = {
        'messages': [
          {'role': 'user', 'content': 'Hi'}
        ],
        'compare': true,
      };
      final url = '/admin/ai-lab/runs/$id/chat';
      expect((await send('POST', url, json: ask)).$1, 409);

      Future<dynamic> colab(String action, Map<String, dynamic> body) async =>
          (await send('POST', '/api/v1/ai-lab/chat/$action',
                  code: code, json: {'session': session, ...body}))
              .$2;
      final waiting = colab('next', {});
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final (_, asked) = await send('POST', url, json: ask);
      final ids = (asked['ids'] as List).cast<String>();
      expect(ids, hasLength(2));
      final first = (await waiting)['request'];
      expect(first['id'], ids[0]);
      expect(first['base'], false);
      expect((await colab('next', {}))['request']['base'], true);

      expect(await colab('reply', {'id': ids[0], 'text': 'Yo', 'done': false}),
          {'cancel': false});
      await send('POST', '$url-cancel', json: {'ids': ids});
      expect(await colab('reply', {'id': ids[0], 'text': 'Yo!', 'done': false}),
          {'cancel': true});
      await colab('reply', {'id': ids[0], 'text': 'Yo!', 'done': true});
      expect((await send('GET', '$url/${ids[0]}')).$2,
          {'text': 'Yo!', 'done': true});
      await colab('close', {});
      expect((await send('GET', '$url/${ids[1]}')).$2['done'], true);
      expect((await send('GET', '/admin/ai-lab/runs/$id')).$2['chatOpen'],
          false);
    });

    test('a teacher needs an admin and an AI key', () async {
      const url = '/admin/ai-lab/teachers';
      expect((await send('GET', url, admin: false)).$1, 302);
      final (status, answer) = await send('GET', url);
      expect(status, 400);
      expect(answer['message'], contains('AI keys'));
    });

    test('the dashboard has the tab', () async {
      final (status, page) = await send('GET', '/admin');
      expect(status, 200);
      expect(page, contains('data-tab="ailab"'));
      expect(page, contains('id="panel-ailab"'));
    });
  });
}
