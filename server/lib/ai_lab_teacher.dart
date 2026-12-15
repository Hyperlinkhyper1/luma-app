import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'ai_lab.dart';
import 'ai_lab_dataset.dart';
import 'ai_mode_routing.dart';
import 'ai_usage_store.dart';

/// Distillation for the AI Lab: a bigger model answers a list of questions,
/// and its answers become a dataset. With every word of an answer comes how
/// likely the teacher found the alternatives, and the trainer teaches the
/// small model to weigh them the same way.
///
/// Providers pass on at most the 20 likeliest tokens per position, never the
/// whole distribution. `soft_targets` in `ai_lab/trainer.py` works with what
/// is there and treats the rest as one leftover lump. Some pass on nothing;
/// the operator can choose to learn from such a teacher's answers alone.
///
/// Only models whose makers allow training on their output can be picked.
/// OpenRouter keeps track of that: its list is filtered on it, its requests
/// carry `enforce_distillable_text`, and a model behind another key has to
/// be one of that same list ([aiLabMayTeach]).

const kAiLabMaxTeacherQuestions = 5000;

const _topTokens = 20;

/// The most some providers accept; tried when they refuse [_topTokens].
const _fewTokens = 5;

/// Alternatives less likely than this are left to the leftover lump.
const _leastLikely = 0.001;

const _questionsAtOnce = 12;

/// Keys other than OpenRouter's that can teach. The free plans among them
/// allow little at a time.
const _questionsAtOnceElsewhere = 4;

/// The server's other keys a teacher can sit behind. Left out on purpose:
/// OpenAI, Google and Z.ai forbid training models that compete with theirs
/// on what they return, and Cohere serves nothing that may be distilled.
const kAiLabTeacherUpstreams = [
  AiUpstream.huggingface,
  AiUpstream.azure,
  AiUpstream.nvidia,
  AiUpstream.cloudflare,
  AiUpstream.commandcode,
  AiUpstream.kado,
  AiUpstream.groq,
  AiUpstream.ollama,
];

/// These say in their documentation that they return no probabilities.
const kAiLabAnswersOnly = {AiUpstream.groq, AiUpstream.ollama};

typedef AiLabFetch = Future<Object?> Function(Uri);

/// Sends one chat completion to a provider: its status and raw answer.
typedef AiLabAsk = Future<(int, String)> Function(
    AiUpstream upstream, Map<String, dynamic> body);

/// Books what a teacher used, one entry for a number of questions together.
typedef AiLabBook = Future<void> Function(
    AiUpstream upstream, String model, AiCallUsage usage);

/// The AI usage log keeps an account's last 5000 calls, so a long list of
/// questions booked one by one would push out everything else.
const _questionsPerBooking = 50;

/// OpenRouter's models that may be distilled.
///
/// The `distillable` filter is what its own model page uses; the enforcement
/// is in the request itself (see [aiLabTeacherRequest]).
final Uri kAiLabTeacherModelsUrl =
    Uri.https('openrouter.ai', '/api/v1/models', {'distillable': 'true'});

/// Says nothing about which model it is: how it is stored or served.
const _servingWords = {
  'instruct', 'chat', 'it', 'hf', 'meta', 'versatile', 'instant', 'fast', //
  'turbo', 'fp8', 'fp16', 'bf16', 'awq', 'int4', 'int8', 'latest', 'cloud',
};

Set<String> _modelWords(String name) => {
      for (final word
          in name.toLowerCase().split('/').last.split(RegExp('[-_: ]')))
        if (word.isNotEmpty && !_servingWords.contains(word)) word,
    };

/// Whether a model another provider serves is one of the distillable models
/// in OpenRouter's [catalogue]. Names differ a little between providers, so
/// every word of the name has to be in that of one such model: `groq`'s
/// `llama-3.3-70b-versatile` passes, `deepseek-r1-distill-llama-70b` doesn't.
bool Function(String name) aiLabMayTeach(Object? catalogue) {
  final known = [
    if (catalogue case {'data': final List data})
      for (final m in data)
        if (m is Map)
          for (final name in [m['id'], m['hugging_face_id']])
            if (name is String && name.isNotEmpty) _modelWords(name),
  ];
  bool passes(String name) {
    final words = _modelWords(name);
    // One word is a family (`qwen3`), not a model.
    return words.length > 1 && known.any((k) => k.containsAll(words));
  }

  // Ollama puts the size behind a colon, which others may leave out.
  return (name) => passes(name) || passes(name.split(':').first);
}

double? _price(Object? model, String key) =>
    model is Map && model['pricing'] is Map
        ? double.tryParse('${model['pricing'][key]}')
        : null;

/// What OpenRouter asks per token for the model another provider calls by
/// this name, to estimate with. The closest name counts, and of two equally
/// close ones the dearest, so that a spending limit stops early, not late.
(double, double)? Function(String name) aiLabPriceOf(Object? catalogue) {
  final known = [
    if (catalogue case {'data': final List data})
      for (final m in data)
        if ((_price(m, 'prompt'), _price(m, 'completion'))
            case (final double input, final double output)
            when input >= 0 && output > 0)
          for (final name in [m['id'], m['hugging_face_id']])
            if (name is String && name.isNotEmpty)
              (words: _modelWords(name), price: (input, output)),
  ];
  (double, double)? priceOf(String name) {
    final words = _modelWords(name);
    if (words.length < 2) return null;
    final fits = known.where((k) => k.words.containsAll(words)).toList()
      ..sort((a, b) => a.words.length != b.words.length
          ? a.words.length.compareTo(b.words.length)
          : b.price.$2.compareTo(a.price.$2));
    return fits.firstOrNull?.price;
  }

  return (name) => priceOf(name) ?? priceOf(name.split(':').first);
}

/// Another provider's models as teachers, from `(id, model name)` pairs. What
/// it charges isn't known here, so [priceOf] gives an estimate.
List<Map<String, dynamic>> aiLabOtherTeachers(
        AiUpstream upstream,
        Iterable<(String, String)> models,
        bool Function(String) mayTeach,
        (double, double)? Function(String) priceOf) =>
    [
      for (final (id, name) in models)
        if (mayTeach(name))
          {
            'id': id,
            'upstream': upstream.name,
            'provider': upstream.label,
            'name': name == id ? id : '$id ($name)',
            'odds': !kAiLabAnswersOnly.contains(upstream),
            if (priceOf(name) case (final input, final output)) ...{
              'input': input,
              'output': output,
              'estimate': true,
            },
          },
    ];

/// OpenRouter's teachers from its [json] list: the ones that give token
/// probabilities, and the free ones, most of which only give answers.
List<Map<String, dynamic>> aiLabTeacherModels(Object? json) {
  bool odds(List supported) =>
      supported.contains('logprobs') && supported.contains('top_logprobs');
  final models = [
    if (json case {'data': final List data})
      for (final m in data)
        if (m
            case {
              'id': final String id,
              'supported_parameters': final List supported,
            }
            // Moving aliases (~) could change teacher halfway, and batch
            // variants don't answer right away.
            when !id.startsWith('~') &&
                !id.endsWith(':batch') &&
                // Hidden thinking costs money and can't be learned from.
                !(m['reasoning'] is Map && m['reasoning']['mandatory'] == true))
          if ((_price(m, 'prompt'), _price(m, 'completion'))
              case (final double input, final double output)
              when input >= 0 &&
                  output >= 0 &&
                  (odds(supported) || input + output == 0))
            {
              'id': id,
              'upstream': AiUpstream.openrouter.name,
              'provider': AiUpstream.openrouter.label,
              'odds': odds(supported),
              'name': m['name'] is String ? m['name'] : id,
              if (input + output == 0)
                'free': true
              else ...{
                'input': input,
                'output': output,
              },
              'reasoning': supported.contains('reasoning'),
            },
  ];
  return models
    ..sort((a, b) => (a['name'] as String)
        .toLowerCase()
        .compareTo((b['name'] as String).toLowerCase()));
}

/// The part of [example] the teacher is asked to answer: everything before
/// its last answer. Null for plain text, which asks nothing.
List<Map<String, dynamic>>? aiLabTeacherQuestion(Map<String, dynamic> example) {
  final chat = example['messages'];
  if (chat is! List) return null;
  final messages = [
    for (final m in chat) {'role': m['role'], 'content': m['content']}
  ];
  while (messages.isNotEmpty && messages.last['role'] != 'user') {
    messages.removeLast();
  }
  return messages.isEmpty ? null : messages;
}

Map<String, dynamic> aiLabTeacherRequest(
    Map<String, dynamic> teacher, List<Map<String, dynamic>> question) {
  final instructions = teacher['instructions'] as String? ?? '';
  final system = question.first['role'] == 'system'
      ? question.first['content'] as String
      : '';
  final lead = [
    if (instructions.isNotEmpty) instructions,
    if (system.isNotEmpty) system,
  ].join('\n\n');
  final openRouter = _upstreamOf(teacher) == AiUpstream.openrouter;
  final odds = teacher['topTokens'] ?? _topTokens;
  return {
    'model': teacher['model'],
    'messages': [
      if (lead.isNotEmpty) {'role': 'system', 'content': lead},
      ...question.skip(system.isEmpty ? 0 : 1),
    ],
    'max_tokens': teacher['maxTokens'],
    // Some providers report probabilities after applying the temperature, so
    // anything but 1 would bend what the small model learns.
    'temperature': 1,
    if (odds > 0) ...{'logprobs': true, 'top_logprobs': odds},
    if (openRouter) ...{
      if (teacher['reasoning'] == true) 'reasoning': {'enabled': false},
      'provider': {
        'require_parameters': true,
        'enforce_distillable_text': true,
      },
      'usage': {'include': true},
    } else if (teacher['reasoning'] == true)
      'reasoning_effort': 'none',
  };
}

AiUpstream _upstreamOf(Map<String, dynamic> teacher) =>
    AiUpstream.values.asNameMap()[teacher['upstream']] ?? AiUpstream.openrouter;

/// A thinking model without a switch for it writes its thoughts first.
final _thoughts = RegExp(r'^\s*<think>[\s\S]*?(</think>|$)');

List<int>? _tokenBytes(Object? entry) {
  if (entry is! Map) return null;
  final token = entry['token'];
  if (entry['bytes'] case final List bytes
      when bytes.isNotEmpty &&
          bytes.every((b) => b is int && b >= 0 && b < 256)) {
    return bytes.cast<int>();
  }
  // Half a character without its bytes can't be told from any other half.
  if (token is! String || token.isEmpty || token.contains('�')) return null;
  return utf8.encode(token);
}

/// A token as text, or as bytes when it is only part of a character.
Object _packed(List<int> bytes) {
  try {
    return utf8.decode(bytes);
  } on FormatException {
    return bytes;
  }
}

/// The teacher's probabilities for [answer], from a completion's
/// `logprobs.content`, or null when they don't belong to that text.
///
/// `from` is the byte of the answer the first step starts at. A step is
/// `[token, alternative, probability, alternative, probability, …]`.
Map<String, dynamic>? aiLabTeacherSteps(String answer, Object? content) {
  if (content is! List) return null;
  final wanted = utf8.encode(answer);
  final all = <int>[];
  final tokens = <List<int>>[];
  for (final entry in content) {
    final bytes = _tokenBytes(entry);
    if (bytes == null) return null;
    tokens.add(bytes);
    all.addAll(bytes);
  }
  // Thinking and end markers can come along around the answer, so it is
  // looked for from the back.
  var start = all.length - wanted.length;
  bool matches(int at) {
    for (var i = 0; i < wanted.length; i++) {
      if (all[at + i] != wanted[i]) return false;
    }
    return true;
  }

  while (start >= 0 && !matches(start)) {
    start--;
  }
  if (start < 0 || wanted.isEmpty) return null;

  final steps = <List<Object>>[];
  int? from;
  var at = 0;
  for (final (i, bytes) in tokens.indexed) {
    final begin = at - start;
    at += bytes.length;
    if (begin < 0) continue;
    if (begin + bytes.length > wanted.length) break;
    from ??= begin;
    final entry = content[i] as Map;
    final seen = <String>{};
    final step = <Object>[_packed(bytes)];
    final top = entry['top_logprobs'];
    for (final option in [if (top is List) ...top, entry]) {
      final optionBytes = _tokenBytes(option);
      final logprob = option is Map ? option['logprob'] : null;
      if (optionBytes == null || logprob is! num || logprob.isNaN) continue;
      final p = math.exp(math.min(0, logprob.toDouble()));
      if (p < _leastLikely || !seen.add(optionBytes.join(','))) continue;
      step
        ..add(_packed(optionBytes))
        ..add(double.parse(p.toStringAsFixed(4)));
    }
    steps.add(step);
  }
  // With only the chosen token there is nothing beyond the answer to learn.
  final informed = content.any((e) =>
      e is Map && e['top_logprobs'] is List && e['top_logprobs'].length > 1);
  return from == null || !informed ? null : {'from': from, 'steps': steps};
}

class _Answer {
  const _Answer(
      {this.row,
      this.cost = 0,
      this.problem,
      this.fatal = false,
      this.refused = false,
      this.usage});

  final Map<String, dynamic>? row;
  final AiCallUsage? usage;
  final double cost;
  final String? problem;

  /// Asking on makes no sense: no credit, no such model.
  final bool fatal;

  /// The request itself was turned down: a setting the provider won't take.
  final bool refused;
}

/// Runs the teachers. One job per dataset, working in the background; what
/// it did so far is in the dataset's `teacher` entry, so it can carry on
/// after a stop or a restart.
class AiLabTeachers {
  AiLabTeachers(this.store,
      {required this.ask,
      required this.fetchHub,
      this.book,
      this.retryDelay = const Duration(seconds: 6)});

  final AiLabStore store;
  final AiLabAsk ask;
  final AiLabFetch fetchHub;
  final AiLabBook? book;
  final Duration retryDelay;
  final _jobs = <String, Future<void>>{};

  /// Completes when the job of [id] has ended, for the tests.
  Future<void> finished(String id) => _jobs[id] ?? Future.value();

  /// Makes the dataset and starts on it. [models] is what may be picked.
  Future<AiLabDataset> create(
      Map<String, dynamic> body, List<Map<String, dynamic>> models) async {
    final model = models
        .where((m) =>
            m['id'] == body['model'] &&
            m['upstream'] == (body['upstream'] ?? AiUpstream.openrouter.name))
        .firstOrNull;
    if (model == null) throw const AiLabProblem('Choose a teacher model.');
    num within(String key, num min, num max, String label) {
      final value = body[key];
      if (value is! num || !value.isFinite || value < min || value > max) {
        throw AiLabProblem('$label must be between $min and $max.');
      }
      return value;
    }

    final instructions = body['instructions'];
    final teacher = <String, dynamic>{
      'model': model['id'],
      'upstream': model['upstream'],
      'reasoning': model['reasoning'],
      if (model['free'] == true) 'free': true,
      if (model['output'] != null) ...{
        if (model['estimate'] == true) 'estimate': true,
        'input': model['input'],
        'output': model['output'],
        'maxUsd': within('maxUsd', 0.01, 500, 'The spending limit').toDouble(),
      },
      'instructions': instructions is String
          ? instructions
              .trim()
              .substring(0, math.min(4000, instructions.trim().length))
          : '',
      'maxTokens': within('maxTokens', 32, 4096, 'The longest answer').round(),
      'status': 'reading',
      'asked': 0,
      'total': 0,
      'plain': 0,
      'failed': 0,
      'costUsd': 0.0,
    };
    final source = body['source'];
    if (source is String && source.isNotEmpty) {
      final from = store.dataset(source);
      if (from.teacherBusy) {
        throw AiLabProblem('"${from.name}" is still being made.');
      }
      if (from.senses.isNotEmpty) {
        throw AiLabProblem(
            '"${from.name}" is about images or audio, and a teacher only gets '
            'the text of a question.');
      }
      teacher['source'] = source;
      teacher['total'] = within('questions', 1, kAiLabMaxTeacherQuestions,
              'The number of questions')
          .round();
    } else {
      final typed = [
        if (body['prompts'] case final List list)
          for (final p in list)
            if (p is String && p.trim().isNotEmpty) p.trim(),
      ];
      if (typed.isEmpty) {
        throw const AiLabProblem('Pick a dataset or type some questions.');
      }
      if (typed.length > kAiLabMaxTeacherQuestions) {
        throw const AiLabProblem(
            'That is more than $kAiLabMaxTeacherQuestions questions.');
      }
      await _checkTeacher(
          teacher, model['odds'] != false, body['answersOnly'] == true);
      final dataset = await store.addTeacher(body['name'], teacher);
      await _keepQuestions(dataset, [
        for (final p in typed)
          [
            {'role': 'user', 'content': p}
          ],
      ]);
      _start(dataset.id);
      return dataset;
    }
    await _checkTeacher(
        teacher, model['odds'] != false, body['answersOnly'] == true);
    final dataset = await store.addTeacher(body['name'], teacher);
    _start(dataset.id);
    return dataset;
  }

  /// Adds up what [answers] used and books it. A failure to keep the books
  /// doesn't cost the answers.
  Future<void> _book(
      Map<String, dynamic> teacher, Iterable<_Answer> answers) async {
    final used = [
      for (final a in answers)
        if (a.usage case final usage?) usage,
    ];
    if (used.isEmpty) return;
    int sum(int Function(AiCallUsage) of) =>
        used.fold(0, (total, u) => total + of(u));
    final costs = [
      for (final u in used)
        if (u.costUsd case final cost?) cost,
    ];
    try {
      await book?.call(
          _upstreamOf(teacher),
          teacher['model'] as String,
          AiCallUsage(
            inputTokens: sum((u) => u.inputTokens),
            outputTokens: sum((u) => u.outputTokens),
            totalTokens: sum((u) => u.totalTokens),
            cacheReadTokens: sum((u) => u.cacheReadTokens),
            costUsd: costs.isEmpty ? null : costs.reduce((a, b) => a + b),
            model: used.last.model,
            servingProvider: used.last.servingProvider,
          ));
    } catch (e) {
      stderr.writeln('[luma] AI Lab teacher usage was not recorded: $e');
    }
  }

  /// [_tryOut], but over before a proxy would cut the page's request.
  Future<void> _checkTeacher(
          Map<String, dynamic> teacher, bool odds, bool answersOnly) =>
      _tryOut(teacher, odds, answersOnly).timeout(const Duration(seconds: 80),
          onTimeout: () => throw const AiLabProblem(
              'The teacher takes too long to answer. Try again later, or pick '
              'another one.',
              status: 503));

  /// Puts one small question to a teacher. Few providers say which settings
  /// they take or whether odds come back, so this finds out before a whole
  /// list of questions goes to it. OpenRouter does say, so only its teachers
  /// without [odds] are tried: the free ones, which are often too busy.
  Future<void> _tryOut(
      Map<String, dynamic> teacher, bool odds, bool answersOnly) async {
    final upstream = _upstreamOf(teacher);
    final openRouter = upstream == AiUpstream.openrouter;
    if (openRouter && odds) return;
    if (!odds && !answersOnly) {
      throw AiLabProblem(
          '${upstream.label} gives no odds with this model, only answers. '
          'Pick another teacher, or tick "Learn from the answers alone".');
    }
    const question = [
      {'role': 'user', 'content': 'What is the capital of France?'}
    ];
    _Answer? answer;
    search:
    for (final quiet in [
      if (!openRouter || teacher['reasoning'] == true) true,
      false,
    ]) {
      for (final top in [
        if (odds) ...[_topTokens, _fewTokens],
        0,
      ]) {
        teacher
          ..['reasoning'] = quiet
          ..['topTokens'] = top;
        answer = await _answer(teacher, question, adapt: false);
        await _book(teacher, [answer]);
        // Anything but a refused setting won't change with another one.
        if (!answer.refused) break search;
      }
    }
    if (answer!.row == null) throw AiLabProblem(answer.problem!);
    if (!answer.row!.containsKey('teacher')) {
      teacher['topTokens'] = 0;
      if (!answersOnly) {
        throw AiLabProblem(
            '${upstream.label} gives no odds with this model, only answers. '
            'Pick another teacher, or tick "Learn from the answers alone".');
      }
    }
  }

  Future<void> resume(String id, Object? maxUsd) async {
    final dataset = store.dataset(id);
    final teacher = dataset.teacher;
    if (teacher == null || teacher['status'] == 'done') {
      throw const AiLabProblem('There is nothing left to ask.');
    }
    if (dataset.teacherBusy || _jobs.containsKey(id)) {
      throw const AiLabProblem('The teacher is still working.');
    }
    final num? limit;
    if (teacher['maxUsd'] == null) {
      limit = null;
    } else {
      final wanted = maxUsd ?? teacher['maxUsd'];
      if (wanted is! num || !wanted.isFinite || wanted < 0.01 || wanted > 500) {
        throw const AiLabProblem(
            'The spending limit must be between 0.01 and 500.');
      }
      if (wanted <= (teacher['costUsd'] as num)) {
        throw const AiLabProblem('Raise the spending limit to carry on.');
      }
      limit = wanted;
    }
    store.checkNotLearning(id);
    await store.updateTeacher(
        id, {'maxUsd': limit?.toDouble(), 'status': 'asking', 'note': null});
    _start(id);
  }

  Future<void> stop(String id) async {
    if (!store.dataset(id).teacherBusy) {
      throw const AiLabProblem('The teacher is not working.');
    }
    await store.updateTeacher(
        id, {'status': 'stopped', 'note': 'Stopped from the dashboard.'});
  }

  void _start(String id) {
    _jobs[id] = _work(id).catchError((Object e) async {
      if (e is! AiLabProblem) stderr.writeln('[luma] AI Lab teacher: $e');
      await store.updateTeacher(id, {
        'status': 'failed',
        'note': e is AiLabProblem
            ? e.message
            : 'Something went wrong on the server. Try to carry on.',
      });
    }).whenComplete(() {
      // Not returned: it is this very future, which would wait for itself.
      _jobs.remove(id);
    });
  }

  bool _busy(String id) =>
      store.datasets.any((d) => d.id == id && d.teacherBusy);

  Future<void> _work(String id) async {
    final dataset = store.dataset(id);
    final teacher = dataset.teacher!;
    final file = store.questionsFile(id);
    if (!await file.exists()) {
      await _keepQuestions(dataset, await _questions(teacher));
    }
    final questions = [
      for (final line in await file.readAsLines())
        if (line.isNotEmpty)
          (jsonDecode(line) as List).cast<Map<String, dynamic>>(),
    ];
    if (!_busy(id)) return;
    await store.updateTeacher(id, {'status': 'asking'});
    final unbooked = <_Answer>[];
    try {
      await _ask(id, questions, unbooked);
    } finally {
      await _book(teacher, unbooked);
    }
  }

  Future<void> _ask(String id, List<List<Map<String, dynamic>>> questions,
      List<_Answer> unbooked) async {
    final dataset = store.dataset(id);
    final teacher = dataset.teacher!;
    final atOnce =
        _upstreamOf(teacher) == AiUpstream.openrouter && teacher['free'] != true
            ? _questionsAtOnce
            : _questionsAtOnceElsewhere;
    while (_busy(id)) {
      final asked = teacher['asked'] as int;
      if (asked >= questions.length) {
        await store.updateTeacher(id, {'status': 'done'});
        return;
      }
      final batch = questions.skip(asked).take(atOnce).toList();
      final answers =
          await Future.wait([for (final q in batch) _answer(teacher, q)]);
      unbooked.addAll(answers);
      if (unbooked.length >= _questionsPerBooking) {
        await _book(teacher, unbooked);
        unbooked.clear();
      }
      final rows = [
        for (final a in answers)
          if (a.row case final row?) row,
      ];
      final cost = answers.fold(0.0, (sum, a) => sum + a.cost);
      final trouble = answers.where((a) => a.problem != null).lastOrNull;
      final fatal = answers.where((a) => a.fatal).firstOrNull;
      // A whole batch going wrong is the provider, not the questions: those
      // stay in line for when the operator tries again.
      final outage =
          rows.isEmpty && (batch.length == atOnce || dataset.examples == 0);
      if (fatal != null || outage) {
        await store.updateTeacher(id, {
          'status': 'failed',
          'note': (fatal ?? trouble)?.problem,
          'costUsd': (teacher['costUsd'] as num) + cost,
        });
        return;
      }
      await store.appendTeacher(id, rows, {
        'asked': asked + batch.length,
        'failed': (teacher['failed'] as int) + batch.length - rows.length,
        'plain': (teacher['plain'] as int) +
            rows.where((r) => !r.containsKey('teacher')).length,
        'costUsd': (teacher['costUsd'] as num) + cost,
      });
      if (!_busy(id)) return;
      if (teacher['topTokens'] != 0 && teacher['plain'] == dataset.examples) {
        throw const AiLabProblem(
            'This teacher sends no usable probabilities, so there is nothing '
            'beyond its answers to learn. Pick another one. The answers so '
            'far are kept as ordinary examples.');
      }
      if (asked + batch.length >= questions.length) continue;
      if (dataset.bytes > kAiLabMaxTeacherBytes) {
        throw const AiLabProblem('The dataset is full. Use it as it is.');
      }
      final spent = teacher['costUsd'] as num;
      final next = spent / teacher['asked'] * atOnce;
      if (spent + next > (teacher['maxUsd'] as num? ?? double.infinity)) {
        await store.updateTeacher(id, {
          'status': 'stopped',
          'note': 'More questions would go over the spending limit.',
        });
        return;
      }
    }
  }

  Future<void> _keepQuestions(
      AiLabDataset dataset, List<List<Map<String, dynamic>>> questions) async {
    if (questions.isEmpty) {
      throw const AiLabProblem(
          'That dataset holds no questions, only plain text. Pick one with '
          'chats.');
    }
    final text = [for (final q in questions) '${jsonEncode(q)}\n'].join();
    await store.writeQuestions(dataset.id, text, questions.length);
  }

  Future<List<List<Map<String, dynamic>>>> _questions(
      Map<String, dynamic> teacher) async {
    final wanted = teacher['total'] as int;
    final source = store.dataset(teacher['source'] as String);
    final found = <String, List<Map<String, dynamic>>>{};
    void take(Map<String, dynamic>? example) {
      if (example == null || found.length >= wanted) return;
      if (aiLabTeacherQuestion(example) case final q?) found[jsonEncode(q)] = q;
    }

    if (source.kind == 'upload') {
      (await store.readExamples(source.id)).forEach(take);
      return found.values.toList();
    }
    var config = source.hubConfig;
    if (config == null) {
      final splits =
          (await aiLabHubLookup('dataset', source.hubId!, fetchHub))['splits']
              as List;
      config =
          (splits.where((s) => s['split'] == source.hubSplit).firstOrNull ??
              splits.first)['config'] as String;
    }
    const page = 100;
    final last = math.min(source.maxExamples ?? 1 << 30, wanted * 4 + page);
    for (var offset = 0;
        offset < last && found.length < wanted;
        offset += page) {
      final json =
          await fetchHub(Uri.https('datasets-server.huggingface.co', '/rows', {
        'dataset': source.hubId!,
        'config': config,
        'split': source.hubSplit!,
        'offset': '$offset',
        'length': '${math.min(page, last - offset)}',
      }));
      final rows =
          json is Map && json['rows'] is List ? json['rows'] as List : [];
      for (final entry in rows) {
        if (entry is! Map) continue;
        if (entry['truncated_cells'] case final List cut when cut.isNotEmpty) {
          continue;
        }
        take(aiLabExample(entry['row']));
      }
      if (rows.length < math.min(page, last - offset)) break;
    }
    return found.values.toList();
  }

  Future<_Answer> _answer(
      Map<String, dynamic> teacher, List<Map<String, dynamic>> question,
      {bool adapt = true}) async {
    final upstream = _upstreamOf(teacher);
    final site = upstream.label;
    var problem = '$site could not be reached.';
    var waits = 0;
    for (var attempt = 0; attempt < 3; attempt++) {
      if (attempt > 0) await Future<void>.delayed(retryDelay * attempt);
      final body = aiLabTeacherRequest(teacher, question);
      final int status;
      final String raw;
      try {
        (status, raw) = await ask(upstream, body);
      } on TimeoutException {
        problem = 'The teacher did not answer in time.';
        continue;
      } on IOException {
        continue;
      }
      Object? json;
      try {
        json = jsonDecode(raw);
      } on FormatException {
        problem = '$site sent something unreadable ($status).';
        continue;
      }
      final choice = switch (json) {
        {'choices': [final Map first, ...]} => first,
        _ => const {},
      };
      final error = (json is Map ? json['error'] ?? json['detail'] : null) ??
          choice['error'];
      if (status != 200 || error != null) {
        final code = status != 200
            ? status
            : (error is Map && error['code'] is int
                ? error['code'] as int
                : 500);
        final said = switch (error) {
          {'message': final String message} => message,
          final String message => message,
          _ => 'error $code',
        };
        problem =
            '$site says: ${said.length > 300 ? said.substring(0, 300) : said}';
        if (adapt &&
            code == 400 &&
            body['top_logprobs'] == _topTokens &&
            raw.contains('logprob')) {
          teacher['topTokens'] = _fewTokens;
          attempt--;
          continue;
        }
        if (code == 401 || code == 402 || code == 404) {
          return _Answer(problem: problem, fatal: true);
        }
        // OpenRouter's daily allowance for free models won't come back soon.
        if (code == 429 && raw.contains('per-day')) {
          return _Answer(problem: problem, fatal: true);
        }
        // Free plans count per minute, so a full minute is waited out rather
        // than the question given up on.
        if (code == 429 && adapt && waits < 6) {
          waits++;
          attempt--;
          await Future<void>.delayed(retryDelay * waits);
          continue;
        }
        if (code == 408 || code == 429 || code >= 500) continue;
        return _Answer(problem: problem, refused: code == 400 || code == 422);
      }
      final used = AiCallUsage.parse(raw);
      final usage = (json as Map)['usage'];
      num count(String key) =>
          usage is Map && usage[key] is num ? usage[key] as num : 0;
      final cost = usage is Map && usage['cost'] is num
          ? (usage['cost'] as num).toDouble()
          : count('prompt_tokens') * (teacher['input'] as num? ?? 0) +
              count('completion_tokens') *
                  (teacher['output'] as num? ?? 0).toDouble();
      final message = choice['message'];
      final text = message is Map ? message['content'] : null;
      final answer =
          text is String ? text.replaceFirst(_thoughts, '').trim() : '';
      if (answer.isEmpty) {
        return _Answer(
            cost: cost.toDouble(),
            usage: used,
            problem: choice['finish_reason'] == 'length'
                ? 'The teacher was still thinking when it reached the longest '
                    'answer you allow. Allow more, or pick another teacher.'
                : 'The teacher gave an empty answer.');
      }
      final logprobs = choice['logprobs'];
      final steps = aiLabTeacherSteps(
          answer, logprobs is Map ? logprobs['content'] : null);
      return _Answer(cost: cost.toDouble(), usage: used, row: {
        'messages': [
          ...question,
          {'role': 'assistant', 'content': answer},
        ],
        // Cut off at the length limit: the model must not learn to end there.
        if (choice['finish_reason'] == 'length') 'cut': true,
        if (steps != null) 'teacher': steps,
      });
    }
    return _Answer(problem: problem);
  }
}
