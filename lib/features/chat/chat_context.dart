import 'dart:convert';

import 'assistant_files.dart';
import 'chat_turn_activity.dart';
import 'data/chat_repository.dart';
import 'providers/ai_client.dart';

/// How much of a conversation goes along with each message, in UTF-8 bytes
/// of message text (about four per token in English). Attachments have their
/// own limits in [buildChatContext].
enum ChatContextBudget {
  /// The on-device model's 8k-token window also holds the system prompt, the
  /// tools and the reply.
  local(9000),

  /// Plans without file access, whose requests the luma server caps at 64 KB,
  /// tools and system prompt included.
  smallRequest(28000),

  full(120000);

  const ChatContextBudget(this.bytes);

  final int bytes;

  /// Room for the outline of messages that no longer fit, in characters.
  int get outlineChars => (bytes ~/ 8).clamp(0, 6000);
}

const _maxImages = 3;
const _maxAttachmentChars = 100000;
const _maxActions = 12;

/// The turns sent to the model for a conversation's [history], which ends
/// with the user's newest message.
///
/// The whole chat goes along while it fits [budget]. Once it doesn't, the
/// oldest messages are replaced by a short outline on the first turn that is
/// kept, so the model still knows what the chat started with. What replies
/// did with tools isn't part of their text, so it follows on the next user
/// turn's [AiTurn.context].
List<AiTurn> buildChatContext(
  List<ChatMessageRecord> history, {
  ChatContextBudget budget = ChatContextBudget.full,
  bool includeFiles = true,
  bool includeImages = true,
}) {
  final messages = <ChatMessageRecord>[];
  final notes = <int, String>{};
  final pending = <String>[];
  for (final (index, message) in history.indexed) {
    switch (message.role) {
      case 'user':
        if (pending.isNotEmpty) {
          notes[messages.length] = pending.join('\n');
          pending.clear();
        }
        messages.add(message);
      case 'assistant':
        pending.addAll(_actionsOf(message));
        messages.add(message);
      case 'error':
        pending.addAll(_actionsOf(message));
        if (index > 0 && history[index - 1].role == 'user') {
          pending.add(
            'The message before this one got no reply because of an error.',
          );
        }
    }
  }
  if (messages.isEmpty) return const [];

  final start = _firstKept(messages, notes, budget.bytes);
  final outline = start == 0
      ? null
      : _outline(messages.sublist(0, start), budget.outlineChars);

  var imageBudget = _maxImages;
  var textBudget = _maxAttachmentChars;
  final turns = <AiTurn>[];
  for (var i = messages.length - 1; i >= start; i--) {
    final message = messages[i];
    final extra = StringBuffer();
    final images = <AiInputImage>[];
    if (includeFiles) {
      for (final attachment in chatAttachmentsOf(message.metadataJson)) {
        if (attachment.isImage) {
          if (includeImages &&
              imageBudget > 0 &&
              attachment.base64Data != null) {
            images.add(
              AiInputImage(
                mimeType: attachment.mimeType,
                data: attachment.base64Data!,
              ),
            );
            extra.write('\n\n${attachment.promptText}');
            imageBudget--;
          } else {
            extra.write(
              '\n[Earlier image attachment ${attachment.name} is not available to this model on this turn.]',
            );
          }
        } else if ((attachment.text?.length ?? 0) <= textBudget) {
          extra.write('\n\n${attachment.promptText}');
          textBudget -= attachment.text?.length ?? 0;
        } else {
          extra.write(
            '\n[Earlier file attachment ${attachment.name} is outside the context budget on this turn.]',
          );
        }
      }
    }
    final note = [
      if (i == start) ?outline,
      ?notes[i],
    ].join('\n\n');
    turns.add(
      AiTurn(
        role: message.role,
        text: '${_contentOf(message)}$extra',
        images: images,
        context: note.isEmpty
            ? null
            : '<luma_context>\n'
                  'Added by Luma for you; the user did not write this and '
                  'does not see it.\n$note\n</luma_context>',
      ),
    );
  }
  return turns.reversed.toList();
}

String _contentOf(ChatMessageRecord message) =>
    message.content.trim().isEmpty && message.role == 'assistant'
    ? '[picture]'
    : message.content;

/// Index of the oldest message that still goes along in full: always a user
/// message, since some providers refuse a chat that opens with a reply.
///
/// Replays the conversation and cuts back to 60% each time it outgrows
/// [budget]. Trimming one message per turn instead would change the start of
/// every request, which loses the provider's prompt cache each time.
int _firstKept(
  List<ChatMessageRecord> messages,
  Map<int, String> notes,
  int budget,
) {
  final sizes = [
    for (final (i, message) in messages.indexed)
      utf8.encode(_contentOf(message)).length +
          utf8.encode(notes[i] ?? '').length,
  ];
  final last = messages.length - 1;
  var start = 0;
  var total = 0;
  for (var i = 0; i <= last; i++) {
    total += sizes[i];
    if (total <= budget) continue;
    while (start < i && total > budget * 0.6) {
      total -= sizes[start++];
    }
  }
  while (start < last && messages[start].role != 'user') {
    start++;
  }
  return start;
}

/// The messages that were left out, shortened: the opening request, then as
/// many of the newest as fit in [maxChars].
String _outline(List<ChatMessageRecord> dropped, int maxChars) {
  String line(ChatMessageRecord message, int maxLength) {
    final files = [
      for (final attachment in chatAttachmentsOf(message.metadataJson))
        _plain(attachment.name),
    ];
    final attached = files.isEmpty ? '' : ' (attached: ${files.join(', ')})';
    return '${message.role == 'user' ? 'User' : 'You'}: '
        '${_clip(_plain(_contentOf(message)), maxLength)}$attached';
  }

  final opening = line(dropped.first, 600);
  final recent = <String>[];
  var room = maxChars - opening.length;
  var i = dropped.length - 1;
  for (; i > 0; i--) {
    final text = line(dropped[i], 240);
    if (text.length > room) break;
    room -= text.length;
    recent.add(text);
  }
  return [
    dropped.every((message) => message.role == 'assistant')
        ? 'You started this conversation yourself, with:'
        : 'This chat is too long to send in full. Its earlier messages, '
              'shortened:',
    opening,
    if (i > 0) '[$i more not shown]',
    ...recent.reversed,
  ].join('\n');
}

/// One line per tool a reply called, with repeats counted.
List<String> _actionsOf(ChatMessageRecord message) {
  final counts = <String, int>{};
  for (final entry in ChatTurnActivity.fromMetadata(
    message.metadataJson,
  ).whereType<ChatToolActivity>()) {
    final detail = entry.detail == null ? '' : ': ${_plain(entry.detail!)}';
    final line = '${entry.name} (${entry.state.name})$detail';
    counts[line] = (counts[line] ?? 0) + 1;
  }
  if (counts.isEmpty) return const [];
  return [
    'Tools you used for the message before this one:',
    for (final MapEntry(:key, :value) in counts.entries.take(_maxActions))
      value == 1 ? '- $key' : '- $key (×$value)',
    if (counts.length > _maxActions)
      '- and ${counts.length - _maxActions} more',
  ];
}

/// [text] on one line and without angle brackets, so quoted content can't
/// close the block it sits in.
String _plain(String text) =>
    text.replaceAll(RegExp('[<>]'), '').replaceAll(RegExp(r'\s+'), ' ').trim();

String _clip(String text, int maxLength) {
  if (text.length <= maxLength) return text;
  final cut = text.substring(0, maxLength);
  final splitsPair = (cut.codeUnitAt(maxLength - 1) & 0xFC00) == 0xD800;
  return '${splitsPair ? cut.substring(0, maxLength - 1) : cut}…';
}
