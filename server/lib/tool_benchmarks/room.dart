part of '../tool_benchmarks.dart';

/// The conversation no longer fits the model. Sending it again can't work, but
/// a shorter one can.
class ToolContextFull implements Exception {
  const ToolContextFull(this.message, {this.shortenTo, this.atMost});
  final String message;

  /// How many characters of messages do fit, when that is known.
  final int? shortenTo;

  /// How many fit at the very most, when that is more than [shortenTo]. The
  /// newest message is only cut down to this.
  final int? atMost;
  @override
  String toString() => message;
}

final _contextWords = RegExp(
    r'context[ _-]?(length|window|size|limit)|maximum context|prompt is too long|'
    r'input (is |was )?too (long|large)|too many (input |prompt )?tokens|'
    r'(prompt|input|request|message)[^.]{0,60}(exceeds?|longer than|larger than)[^.]{0,60}(tokens|length)',
    caseSensitive: false);

/// Refusals that give no reason: nothing, a bare "Bad Request", or JSON
/// without a message in it.
final _noReason = RegExp(r'^\s*(|\{.*\}|(HTTP )?(400|422)?:?\s*(bad request|unprocessable entity)?\.?)\s*$',
    caseSensitive: false, dotAll: true);

/// Whether a refusal with [status] is about the length of the conversation.
/// [reason] is what the provider said. Some say nothing at all, and then a
/// conversation of [chars] characters is taken to be the reason once it is
/// long enough to fill a model.
bool toolContextFull(int status, String reason, {required int chars}) =>
    status == 413 ||
    (status == 400 || status == 422) &&
        (_contextWords.hasMatch(reason) || chars >= 300000 && _noReason.hasMatch(reason));

/// How long [messages] are together, in characters.
int toolConversationChars(List<Map<String, dynamic>> messages) =>
    messages.fold(0, (sum, m) => sum + _messageChars(m));

/// A picture takes a model a thousand tokens or two, however long its data is.
int _messageChars(Map<String, dynamic> message) {
  final parts = message['content'];
  if (parts is! List) return jsonEncode(message).length;
  return parts.fold(0, (sum, p) => sum + (p is Map && p['type'] == 'image_url' ? 6000 : jsonEncode(p).length));
}

extension ToolRoom on ToolBenchmarkRun {
  /// The last messages stay whole: the model is working on those. Only a known
  /// limit that still isn't met cuts into them and leaves out the oldest calls
  /// altogether, each with its answer. The newest message comes last of all:
  /// one reply can ask for more than fits, such as every source at once.
  static const _recent = 8;
  static const _longText = 600;
  static const _roomNote = 'The conversation became too long for you, so ';

  /// Shortens the oldest parts of the conversation until about 60% is left:
  /// first the thinking and what went into files, which the files still hold,
  /// then the answers. The job itself and every call with its answer stay, so
  /// the conversation remains valid. False when there was too little to gain.
  bool _makeRoom({int? shortenTo, int? atMost}) {
    _dropRoomNote();
    final before = toolConversationChars(messages);
    final note = '${_roomNote}${shortenTo == null ? 'its older parts were shortened' : 'parts of it were shortened or left out'}. '
        'Nothing in the files changed. Use your tools to read a source or look at a file again when you need it'
        '${shortenTo == null ? '' : ', one in each reply'}.\n$standing';
    // A limit counts the opening too, and the note that is added below.
    final target = shortenTo == null ? before * 6 ~/ 10 : shortenTo - jsonEncode(note).length - 50;
    var size = before;
    for (final recent in [_recent, if (shortenTo != null) ...[4, 2, 1]]) {
      for (final shorten in [_withoutWork, _withoutText]) {
        for (var i = 2; i < messages.length - recent && size > target; i++) {
          final old = messages[i];
          final short = shorten(old);
          size += jsonEncode(short).length - jsonEncode(old).length;
          messages[i] = short;
        }
      }
      while (shortenTo != null && size > target) {
        final from = messages.indexWhere((m) => m['role'] == 'assistant');
        final to = from < 0 ? -1 : messages.indexWhere((m) => m['role'] == 'assistant', from + 1);
        if (to < 0 || messages.length - to < recent) break;
        size -= toolConversationChars(messages.sublist(from, to));
        messages.removeRange(from, to);
      }
    }
    if (shortenTo != null) {
      final most = math.max(target, target + (atMost ?? shortenTo) - shortenTo);
      if (size > most) {
        final newest = messages.last;
        final rest = size - jsonEncode(newest).length;
        messages.last = _cutToFit(newest, most - rest);
        size = rest + jsonEncode(messages.last).length;
      }
    }
    if (shortenTo == null ? size > before * 95 ~/ 100 : size >= before) return false;
    if (messages.last['role'] == 'user') {
      messages.last = {...messages.last, 'content': '${messages.last['content']}\n\n$note'};
    } else {
      messages.add({'role': 'user', 'content': note});
    }
    return true;
  }

  /// Takes the note of an earlier [_makeRoom] off the end again, so a second
  /// one doesn't add to it.
  void _dropRoomNote() {
    final last = messages.last;
    final text = last['content'];
    if (last['role'] != 'user' || text is! String) return;
    if (text.startsWith(_roomNote)) {
      messages.removeLast();
    } else if (text.lastIndexOf('\n\n$_roomNote') case final at when at >= 0) {
      messages.last = {...last, 'content': text.substring(0, at)};
    }
  }

  /// [message] in at most [chars] characters, or as near as it gets. The
  /// answers to several steps share the room: short ones stay whole, and every
  /// long one keeps its start.
  static Map<String, dynamic> _cutToFit(Map<String, dynamic> message, int chars) {
    final text = message['content'];
    if (text is! String) return message;
    final parts = text.split(RegExp(r'\n\n(?=Step \d+( became |:| did nothing))'));
    Map<String, dynamic> cut(int each) => {
          ...message,
          'content': [for (final p in parts) _startOf(p, each)].join('\n\n'),
        };
    var low = 80, high = text.length;
    while (low < high) {
      final middle = (low + high + 1) ~/ 2;
      if (jsonEncode(cut(middle)).length <= chars) {
        low = middle;
      } else {
        high = middle - 1;
      }
    }
    final short = cut(low);
    return jsonEncode(short).length < jsonEncode(message).length ? short : message;
  }

  static String _startOf(String text, int length) {
    if (text.length <= length) return text;
    final start = text.substring(0, length).replaceAll(RegExp(r'[\uD800-\uDBFF]$'), '');
    return '$start\n… (${text.length - start.length} more characters left out to save room)';
  }

  static Map<String, dynamic> _withoutWork(Map<String, dynamic> message) {
    if (message['role'] != 'assistant') return message;
    final short = {...message}
      ..remove('reasoning_content')
      ..remove('response_items');
    // Encrypted thinking can be a signature the provider asks back.
    final details = message['reasoning_details'];
    if (details is List && !details.any((d) => d is Map && d['type'] == 'reasoning.encrypted')) {
      short.remove('reasoning_details');
    }
    if (message['tool_calls'] case final List calls) {
      short['tool_calls'] = [
        for (final call in calls.cast<Map<String, dynamic>>())
          {
            ...call,
            'function': {
              ...call['function'] as Map<String, dynamic>,
              'arguments': _shortArguments('${(call['function'] as Map)['arguments']}'),
            },
          },
      ];
    }
    return short;
  }

  static Map<String, dynamic> _withoutText(Map<String, dynamic> message) {
    final text = message['content'];
    if (text is! String || text.length <= _longText) return message;
    return {...message, 'content': _startOf(text, _longText ~/ 2)};
  }

  /// Still a JSON object with the same names, as servers parse it.
  static String _shortArguments(String raw) {
    if (raw.length <= _longText) return raw;
    final Object? args;
    try {
      args = jsonDecode(raw);
    } on FormatException {
      return '{}';
    }
    if (args is! Map<String, dynamic>) return '{}';
    return jsonEncode({
      for (final MapEntry(:key, :value) in args.entries)
        key: switch (jsonEncode(value).length) {
          <= 200 => value,
          final n => '($n characters left out to save room)',
        },
    });
  }
}
