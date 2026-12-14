import 'dart:convert';

/// Reading training data for the AI Lab: an uploaded JSONL, JSON, CSV or
/// text file becomes a list of examples in one of two shapes, a chat
/// (`{"messages": [...]}`) or plain text (`{"text": "..."}`).
///
/// `to_example` in `ai_lab/trainer.py` applies the same rules to datasets it
/// streams from Hugging Face; change one and the other must follow.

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

/// One row as an example, or null when it holds neither a chat nor text.
Map<String, dynamic>? aiLabExample(Object? row) {
  if (row is! Map) return null;
  final chat = row['messages'] ?? row['conversations'];
  if (chat is List) {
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
      if (role == null || content is! String || content.trim().isEmpty) {
        return null;
      }
      messages.add({'role': role, 'content': content.trim()});
    }
    if (!messages.any((m) => m['role'] == 'assistant')) return null;
    return {'messages': messages};
  }
  String? first(List<String> names) {
    for (final name in names) {
      final value = row[name];
      if (value is String && value.trim().isNotEmpty) return value.trim();
    }
    return null;
  }

  var prompt = first([
    'prompt',
    'instruction',
    'question',
    'query',
    'inputs',
    'problem',
    'user',
  ]);
  final answer = first([
    'response',
    'completion',
    'output',
    'answer',
    'targets',
    'solution',
    'generated_solution',
    'assistant',
  ]);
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

/// Why [aiLabExample] refused a row (`row_problem` in the trainer).
String aiLabRowProblem(Map row) {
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
