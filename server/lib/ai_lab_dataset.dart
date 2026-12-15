import 'dart:convert';

/// Reading training data for the AI Lab: an uploaded JSONL, JSON, CSV or
/// text file becomes a list of examples in one of two shapes, a chat
/// (`{"messages": [...]}`) or plain text (`{"text": "..."}`).
///
/// `to_example` in `ai_lab/trainer.py` applies the same rules to datasets it
/// streams from Hugging Face; change one and the other must follow. Rows with
/// images or audio ([aiLabMediaExample]) only come from Hugging Face.

const kAiLabMaxUploadBytes = 25 * 1024 * 1024;
const kAiLabMaxExamples = 200000;
const _maxExampleChars = 200000;

const _roleNames = {
  'system': 'system',
  'developer': 'system',
  'user': 'user',
  'human': 'user',
  'assistant': 'assistant',
  'gpt': 'assistant',
  'bot': 'assistant',
};

const _promptColumns = [
  'prompt',
  'instruction',
  'question',
  'query',
  'inputs',
  'problem',
  'user',
];
const _answerColumns = [
  'response',
  'completion',
  'output',
  'answer',
  'targets',
  'solution',
  'generated_solution',
  'assistant',
];

/// The turns of a chat, or null when they can't be used. With [clean], every
/// text goes through it and may come out empty.
List<Map<String, String>>? _chatMessages(List chat,
    [String Function(Object?)? clean]) {
  final messages = <Map<String, String>>[];
  for (final turn in chat) {
    if (turn is! Map) return null;
    final role = _roleNames[turn['role'] ?? turn['from']];
    var content = turn['content'] ?? turn['value'];
    if (content is List) {
      content = [
        for (final part in content)
          if (part is Map && part['text'] is String) part['text'],
      ].join('\n');
    }
    if (clean != null) content = clean(content);
    if (role == null ||
        content is! String ||
        (clean == null && content.trim().isEmpty)) {
      return null;
    }
    messages.add({'role': role, 'content': content.trim()});
  }
  return messages.any((m) => m['role'] == 'assistant') ? messages : null;
}

/// What a model can learn to take in besides text.
const kAiLabSenses = ['image', 'audio'];

/// The trainer's `MAX_MEDIA`.
const kAiLabMaxMedia = 4;

/// What one value is in the rows Hugging Face's dataset viewer sends:
/// `image`, `audio` or null.
String? _mediaKind(Object? file) {
  if (file is! Map || file['src'] is! String) return null;
  if (file['type'] case final String type when type.startsWith('audio/')) {
    return 'audio';
  }
  return file.containsKey('height') ? 'image' : null;
}

/// A row with images or audio as a chat about them, the way `media_example`
/// in the trainer reads it. The files are under `media`, as `kind` and `src`.
/// Null when there are none, or nothing is said about them.
Map<String, dynamic>? aiLabMediaExample(Object? row) {
  if (row is! Map) return null;
  final media = <Map<String, String>>[];
  var spoken = false;
  for (final kind in kAiLabSenses) {
    final columns = <String, List>{
      for (final MapEntry(:key, :value) in row.entries)
        if (value is List ? value : [value] case final List files
            when files.isNotEmpty && files.every((f) => _mediaKind(f) == kind))
          '$key': files,
    };
    if (columns.isEmpty) continue;
    final name = [kind, '${kind}s', ...columns.keys]
        .firstWhere(columns.containsKey);
    media.addAll([
      for (final file in columns[name]!)
        {'kind': kind, 'src': (file as Map)['src'] as String},
    ]);
    if (kind == 'audio') {
      spoken = name.toLowerCase().contains(
          RegExp('question|prompt|instruction|query'));
    }
  }
  if (media.isEmpty || media.length > kAiLabMaxMedia) return null;

  String clean(Object? text) => text is String
      ? text
          .replaceAll(RegExp(r'<\|?(image|audio)([ _]?\d+)?\|?>'), '')
          .trim()
      : '';
  String? first(List<String> names) {
    for (final name in names) {
      var value = row[name];
      if (value is List && value.isNotEmpty) value = value.first;
      if (clean(value) case final text when text.isNotEmpty) return text;
    }
    return null;
  }

  final sound = media.any((m) => m['kind'] == 'audio');
  var chat = row['messages'] ?? row['conversations'];
  if (chat == null) {
    if (row['texts'] case final List pairs when pairs.every((p) => p is Map)) {
      chat = [
        for (final pair in pairs)
          for (final role in ['user', 'assistant'])
            {'role': role, 'content': (pair as Map)[role]},
      ];
    }
  }
  List<Map<String, String>>? messages;
  if (chat is List && chat.isNotEmpty) {
    messages = _chatMessages(chat, clean);
  } else {
    var prompt = first(_promptColumns);
    var answer = first([..._answerColumns, 'answers']);
    final caption = first(['caption', 'captions', 'caption_0', 'description']);
    final words = first([
      'transcript',
      'transcription',
      'sentence',
      'normalized_text',
      'raw_transcription',
      'text',
    ]);
    if (answer != null && (prompt != null || spoken)) {
      if (spoken) prompt = '';
    } else if (caption != null) {
      prompt = sound ? 'Describe this sound.' : 'Describe this image.';
      answer = caption;
    } else if (words != null) {
      prompt = sound ? 'Write down what is said.' : 'Describe this image.';
      answer = words == words.toUpperCase() && words != words.toLowerCase()
          ? words[0] + words.substring(1).toLowerCase()
          : words;
    } else {
      return null;
    }
    messages = [
      {'role': 'user', 'content': prompt!},
      {'role': 'assistant', 'content': answer},
    ];
  }
  final question = messages?.where((m) => m['role'] == 'user').firstOrNull;
  if (messages == null ||
      question == null ||
      messages.any((m) => m['content']!.isEmpty && !identical(m, question))) {
    return null;
  }
  if (question['content']!.isEmpty && !sound) {
    question['content'] = 'Describe this image.';
  }
  return {'messages': messages, 'media': media};
}

/// One row as an example, or null when it holds neither a chat nor text.
Map<String, dynamic>? aiLabExample(Object? row) {
  if (row is! Map) return null;
  final chat = row['messages'] ?? row['conversations'];
  if (chat is List) {
    final messages = _chatMessages(chat);
    return messages == null ? null : {'messages': messages};
  }
  String? first(List<String> names) {
    for (final name in names) {
      final value = row[name];
      if (value is String && value.trim().isNotEmpty) return value.trim();
    }
    return null;
  }

  var prompt = first(_promptColumns);
  final answer = first(_answerColumns);
  var extra = first(['input', 'context']);
  if (prompt == null) {
    prompt = first(['input']);
    extra = null;
  }
  if (prompt != null && answer != null) {
    final system = first(['system']);
    return {
      'messages': [
        if (system != null) {'role': 'system', 'content': system},
        {
          'role': 'user',
          'content': extra == null ? prompt : '$prompt\n\n$extra',
        },
        {'role': 'assistant', 'content': answer},
      ],
    };
  }
  final text = first(['text', 'content', 'story']);
  return text == null ? null : {'text': text};
}

/// The columns Hugging Face gives the saved sessions of coding agents
/// (`SESSION_LOG_COLUMNS` in the trainer, which refuses them too).
const kAiLabSessionLogColumns = [
  'harness',
  'session_id',
  'num_tool_calls',
  'trace',
];

bool aiLabIsSessionLog(Map row) =>
    kAiLabSessionLogColumns.every(row.containsKey);

/// Why [aiLabExample] refused a row (`row_problem` in the trainer).
String aiLabRowProblem(Map row) {
  if (aiLabIsSessionLog(row)) {
    return "These are saved sessions of a coding agent, which can't be used "
        'as chats. Pick a dataset of plain conversations.';
  }
  final chat = row['messages'] ?? row['conversations'];
  if (chat is List) {
    const toolRoles = {'tool', 'function', 'observation', 'ipython'};
    if (chat.any((t) => t is Map && toolRoles.contains(t['role'] ?? t['from']))) {
      return "These are agent logs with tool calls, which can't be used as "
          'chats. Pick a dataset of plain conversations.';
    }
    return 'The chats are empty or use roles other than system, user and '
        'assistant.';
  }
  final columns = row.keys.join(', ');
  return 'No question and answer, chat or text columns found. It has: '
      '${columns.length > 200 ? '${columns.substring(0, 200)}…' : columns}.';
}

/// What a set of examples is made of: `chat`, `text` or `mixed`.
String aiLabFormat(Iterable<Map<String, dynamic>> examples) {
  final chat = examples.any((e) => e.containsKey('messages'));
  final text = examples.any((e) => e.containsKey('text'));
  return chat && text ? 'mixed' : (text ? 'text' : 'chat');
}

/// Reads an uploaded file. Throws a [FormatException] the operator can act
/// on when there is nothing usable in it.
({List<Map<String, dynamic>> examples, int skipped}) parseAiLabFile(
    String fileName, List<int> bytes) {
  final String text;
  try {
    text = utf8.decode(bytes).replaceFirst('﻿', '');
  } on FormatException {
    throw const FormatException('Save the file as UTF-8 text and try again.');
  }
  final dot = fileName.lastIndexOf('.');
  final extension = dot < 0 ? '' : fileName.substring(dot + 1).toLowerCase();
  final plain = extension == 'txt' || extension == 'md';
  final rows = switch (extension) {
    'jsonl' || 'ndjson' => _jsonLines(text),
    'json' => _jsonRows(text),
    'csv' => _csvRows(text),
    'txt' || 'md' => [
        {'text': text}
      ],
    _ => throw const FormatException(
        'Choose a .jsonl, .json, .csv, .txt or .md file.'),
  };
  final examples = <Map<String, dynamic>>[];
  var skipped = 0;
  for (final row in rows) {
    final example = aiLabExample(row);
    if (example == null ||
        (!plain && jsonEncode(example).length > _maxExampleChars)) {
      skipped++;
      continue;
    }
    examples.add(example);
    if (examples.length > kAiLabMaxExamples) {
      throw const FormatException(
          'That is more than $kAiLabMaxExamples examples. Split the file.');
    }
  }
  if (examples.isEmpty) {
    throw const FormatException(
        'No usable examples found. Use prompt and response columns, a '
        'messages list, or a text column.');
  }
  return (examples: examples, skipped: skipped);
}

Iterable<Object?> _jsonLines(String text) sync* {
  var number = 0;
  for (final line in const LineSplitter().convert(text)) {
    number++;
    if (line.trim().isEmpty) continue;
    try {
      yield jsonDecode(line);
    } on FormatException {
      throw FormatException('Line $number is not valid JSON.');
    }
  }
}

Iterable<Object?> _jsonRows(String text) {
  final Object? decoded;
  try {
    decoded = jsonDecode(text);
  } on FormatException {
    throw const FormatException('The file is not valid JSON.');
  }
  if (decoded is List) return decoded;
  if (decoded is Map) {
    for (final name in ['data', 'examples', 'rows', 'train']) {
      if (decoded[name] case final List rows) return rows;
    }
    return [decoded];
  }
  throw const FormatException('The JSON file must hold a list of examples.');
}

/// Comma or semicolon separated (Excel writes the latter in much of
/// Europe), with a header row and quoted fields that may span lines.
Iterable<Object?> _csvRows(String text) sync* {
  final headerLine = const LineSplitter().convert(text).firstOrNull ?? '';
  final separator =
      ';'.allMatches(headerLine).length > ','.allMatches(headerLine).length
          ? ';'
          : ',';
  List<String>? header;
  var fields = <String>[];
  final field = StringBuffer();
  var quoted = false;

  Map<String, String>? endRow() {
    fields.add(field.toString());
    field.clear();
    final done = fields;
    fields = [];
    if (done.length == 1 && done.single.trim().isEmpty) return null;
    final names = header;
    if (names == null) {
      header = [for (final name in done) name.trim().toLowerCase()];
      return null;
    }
    return {
      for (var i = 0; i < done.length && i < names.length; i++)
        names[i]: done[i],
    };
  }

  for (var i = 0; i < text.length; i++) {
    final char = text[i];
    if (quoted) {
      if (char != '"') {
        field.write(char);
      } else if (i + 1 < text.length && text[i + 1] == '"') {
        field.write('"');
        i++;
      } else {
        quoted = false;
      }
    } else if (char == '"' && field.isEmpty) {
      quoted = true;
    } else if (char == separator) {
      fields.add(field.toString());
      field.clear();
    } else if (char == '\n') {
      final row = endRow();
      if (row != null) yield row;
    } else if (char != '\r') {
      field.write(char);
    }
  }
  if (quoted) {
    throw const FormatException('A quoted field in the CSV is never closed.');
  }
  if (field.isNotEmpty || fields.isNotEmpty) {
    final row = endRow();
    if (row != null) yield row;
  }
}
