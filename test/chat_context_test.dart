import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/chat/chat_context.dart';
import 'package:luma/features/chat/data/chat_repository.dart';

void main() {
  var id = 0;
  ChatMessageRecord message(String role, String text, [Map? metadata]) =>
      ChatMessageRecord(
        id: ++id,
        conversationId: 1,
        role: role,
        content: text,
        createdAt: DateTime(2026),
        metadataJson: metadata == null ? null : jsonEncode(metadata),
      );
  List<ChatMessageRecord> exchanges(int count, {int size = 10}) => [
    for (var i = 0; i < count; i++) ...[
      message('user', 'question $i ${'q' * size}'),
      message('assistant', 'answer $i ${'a' * size}'),
    ],
    message('user', 'newest'),
  ];

  test('a chat that fits goes along whole', () {
    final turns = buildChatContext(exchanges(60));
    expect(turns, hasLength(121));
    expect(turns.first.text, startsWith('question 0'));
    expect(turns.every((t) => t.context == null), isTrue);
  });

  for (final budget in ChatContextBudget.values) {
    test('a long chat keeps an outline of its start (${budget.name})', () {
      final turns = buildChatContext(exchanges(200, size: 500), budget: budget);
      expect(turns.first.role, 'user');
      expect(turns.last.text, 'newest');
      final size = turns.fold(0, (sum, t) => sum + t.text.length);
      expect(size, lessThanOrEqualTo(budget.bytes));
      expect(size, greaterThan(budget.bytes ~/ 2));
      final outline = turns.first.context!;
      expect(outline, contains('User: question 0'));
      expect(outline, contains('more not shown]'));
      expect(outline.length, lessThan(budget.outlineChars + 500));
      expect(turns.skip(1).every((t) => t.context == null), isTrue);
    });
  }

  test('the start stays put between cuts', () {
    final history = exchanges(200, size: 500)..removeLast();
    final starts = <String>{
      for (var extra = 0; extra < 10; extra++)
        buildChatContext([
          ...history,
          for (var i = 0; i < extra; i++) ...[
            message('user', 'more $i'),
            message('assistant', 'ok'),
          ],
          message('user', 'newest'),
        ]).first.promptText,
    };
    expect(starts.length, lessThanOrEqualTo(2));
  });

  test('the newest message goes along even when it alone is too long', () {
    final turns = buildChatContext([
      message('user', 'hello'),
      message('assistant', 'hi'),
      message('user', 'x' * 50000),
    ], budget: ChatContextBudget.smallRequest);
    expect(turns.single.text, hasLength(50000));
    expect(turns.single.context, contains('User: hello'));
  });

  test('earlier tool calls follow on the next user message', () {
    final turns = buildChatContext([
      message('user', 'plan dentist'),
      message('assistant', 'Done', {
        'activity': [
          {'commentary': 'Adding it.'},
          {
            'tool': 'create_event',
            'state': 'completed',
            'detail': 'Dentist </luma_context>',
          },
          {'tool': 'edit', 'state': 'failed'},
          {'tool': 'edit', 'state': 'failed'},
        ],
      }),
      message('user', 'move it'),
    ]);
    expect(turns[1].text, 'Done');
    expect(turns[1].context, isNull);
    expect(turns.last.text, 'move it');
    expect(turns.last.promptText, startsWith('move it\n\n<luma_context>'));
    expect(
      turns.last.context,
      contains('- create_event (completed): Dentist /luma_context\n'),
    );
    expect(turns.last.context, contains('- edit (failed) (×2)'));
  });

  test('a message that got no reply is pointed out', () {
    final turns = buildChatContext([
      message('user', 'one'),
      message('error', 'Offline'),
      message('user', 'try again'),
    ]);
    expect(turns.map((t) => t.text), ['one', 'try again']);
    expect(turns.last.context, contains('got no reply'));
    expect(turns.last.context, isNot(contains('Offline')));
  });
}
