import 'dart:convert';

enum ChatToolState {
  running,
  completed,
  needsInfo,
  unavailable,
  failed;

  static ChatToolState fromResult(Map<String, dynamic> result) =>
      switch (result['status']) {
        'needs_info' => needsInfo,
        'unavailable' || 'rate_limited' => unavailable,
        'error' || 'invalid' => failed,
        _ => completed,
      };
}

sealed class ChatTurnActivity {
  const ChatTurnActivity();

  Map<String, String> toJson();

  static List<ChatTurnActivity> fromMetadata(String? metadataJson) {
    if (metadataJson == null) return const [];
    try {
      final metadata = jsonDecode(metadataJson);
      if (metadata is! Map || metadata['activity'] is! List) return const [];
      final states = ChatToolState.values.asNameMap();
      return [
        for (final entry in metadata['activity'] as List)
          if (entry case {
            'commentary': final String text,
          } when text.trim().isNotEmpty)
            ChatCommentary(text)
          else if (entry case {
            'tool': final String name,
            'state': final String state,
          })
            if (states[state] case final value?
                when value != ChatToolState.running)
              ChatToolActivity(
                name,
                value,
                memoryScope: entry['memoryScope'] is String
                    ? entry['memoryScope'] as String
                    : null,
                memoryTitle: entry['memoryTitle'] is String
                    ? entry['memoryTitle'] as String
                    : null,
                detail: entry['detail'] is String
                    ? entry['detail'] as String
                    : null,
              ),
      ];
    } on FormatException {
      return const [];
    }
  }
}

final class ChatCommentary extends ChatTurnActivity {
  const ChatCommentary(this.text);

  final String text;

  @override
  Map<String, String> toJson() => {'commentary': text};
}

final class ChatToolActivity extends ChatTurnActivity {
  const ChatToolActivity(
    this.name,
    this.state, {
    this.memoryScope,
    this.memoryTitle,
    this.detail,
    this.startedAt,
  });

  final String name;
  final ChatToolState state;
  final String? memoryScope;
  final String? memoryTitle;

  /// What the call acted on, such as a search query or a file name, shown
  /// beside the tool's label.
  final String? detail;

  /// When a running call began, for the live elapsed time. Not persisted.
  final DateTime? startedAt;

  static const _detailKeys = [
    'query',
    'title',
    'file_name',
    'name',
    'plugin_id',
    'destination',
    'url',
  ];

  static const _maxDetailLength = 80;

  /// A one-line description of what a call acted on: a readable name from
  /// the result when the tool reports one, otherwise the first telling
  /// input field.
  static String? detailOf(
    Map<String, dynamic> input, [
    Map<String, dynamic>? result,
  ]) {
    for (final source in [?result, input]) {
      final keys = identical(source, result)
          ? const ['file_name', 'name']
          : _detailKeys;
      for (final key in keys) {
        final value = source[key];
        if (value is! String) continue;
        final line = value.trim().split(RegExp(r'\s*\n\s*')).first;
        if (line.isEmpty) continue;
        return line.length <= _maxDetailLength
            ? line
            : '${line.substring(0, _maxDetailLength - 1)}…';
      }
    }
    return null;
  }

  @override
  Map<String, String> toJson() => {
    'tool': name,
    'state': state.name,
    'memoryScope': ?memoryScope,
    'memoryTitle': ?memoryTitle,
    'detail': ?detail,
  };
}
