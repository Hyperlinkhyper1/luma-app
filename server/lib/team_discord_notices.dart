part of 'team_discord.dart';

/// Tells people that automod removed their message: in a direct message, and
/// in the channel itself.
///
/// Discord only lets a bot say something that one person can see in answer to
/// a click or a command, never out of the blue. So the channel gets a short
/// ping with a button and no reason; pressing it shows the author, and nobody
/// else, what happened. The ping goes once it is read, or after
/// [kDiscordNoticeStays].

const kDiscordNoticeStays = Duration(minutes: 1);

/// Someone whose messages keep being removed is told once in this time.
const kDiscordNoticeCooldown = Duration(seconds: 15);

const _noticeButton = 'automod_notice';

/// Discord's code for someone who takes no direct messages from the bot.
const _cannotDm = 50007;

/// What the author gets to read. [where] is the place, [warn] the team's own
/// words, and [timeoutMinutes] is 0 when there was no timeout.
String discordRemovalNotice(String where,
    {String warn = '', int timeoutMinutes = 0}) {
  String span(int count, String unit) => '$count $unit${count == 1 ? '' : 's'}';
  final length = timeoutMinutes % (24 * 60) == 0
      ? span(timeoutMinutes ~/ (24 * 60), 'day')
      : timeoutMinutes % 60 == 0
          ? span(timeoutMinutes ~/ 60, 'hour')
          : span(timeoutMinutes, 'minute');
  return [
    'Your message in $where was removed because it contains language that '
        'isn’t allowed there.',
    if (warn.isNotEmpty) warn,
    if (timeoutMinutes > 0) 'You are in timeout for $length.',
  ].join('\n');
}

extension _DiscordNotices on TeamDiscordBot {
  Future<void> _tellAuthor({
    required String token,
    required String guildId,
    required String channelId,
    required String userId,
    required String warn,
    required int timeoutMinutes,
    required void Function(String what, DiscordRestResult r) fail,
  }) async {
    final now = DateTime.now();
    final who = '$guildId:$userId';
    final quietUntil = _noticeCooldown[who];
    if (quietUntil != null && now.isBefore(quietUntil)) return;
    _noticeCooldown
      ..removeWhere((_, until) => now.isAfter(until))
      ..[who] = now.add(kDiscordNoticeCooldown);

    String text(String where) =>
        discordRemovalNotice(where, warn: warn, timeoutMinutes: timeoutMinutes);
    await _postNotice(token, channelId, userId, text('<#$channelId>'), fail);
    final guild = _guilds[guildId] ?? '';
    await _sendDm(
        token,
        userId,
        text(guild.isEmpty ? '<#$channelId>' : '<#$channelId> on $guild'),
        fail);
  }

  Future<void> _sendDm(String token, String userId, String text,
      void Function(String what, DiscordRestResult r) fail) async {
    bool refused(DiscordRestResult r) =>
        r.body is Map && (r.body as Map)['code'] == _cannotDm;
    final opened = await rest(token, 'POST', '/users/@me/channels',
        body: {'recipient_id': userId});
    final body = opened.body;
    if (!opened.ok) {
      if (!refused(opened)) fail('Could not open a direct message', opened);
      return;
    }
    if (body is! Map || body['id'] is! String) return;
    final sent =
        await rest(token, 'POST', '/channels/${body['id']}/messages', body: {
      'content': text,
      'allowed_mentions': {'parse': <String>[]},
    });
    if (!sent.ok && !refused(sent)) {
      fail('Could not send a direct message', sent);
    }
  }

  Future<void> _postNotice(String token, String channelId, String userId,
      String text, void Function(String what, DiscordRestResult r) fail) async {
    final key = _newRuleId();
    _privateNotices[key] = text;
    final posted =
        await rest(token, 'POST', '/channels/$channelId/messages', body: {
      'content': '<@$userId> There is a private notice for you.',
      'allowed_mentions': {
        'parse': <String>[],
        'users': [userId],
      },
      'components': [
        {
          'type': 1,
          'components': [
            {
              'type': 2,
              'style': 2,
              'label': 'Show notice',
              'custom_id': '$_noticeButton:$userId:$key',
            },
          ],
        },
      ],
    });
    if (!posted.ok) {
      _privateNotices.remove(key);
      return fail('Could not post the notice', posted);
    }
    final body = posted.body;
    final messageId = body is Map ? body['id'] : null;
    Timer(kDiscordNoticeStays, () {
      if (_privateNotices.remove(key) != null && messageId is String) {
        unawaited(
            rest(token, 'DELETE', '/channels/$channelId/messages/$messageId'));
      }
    });
  }

  /// Answers a press on a notice's button. Returns false when [d] is about
  /// something else.
  Future<bool> _onNoticeButton(Map d, String token) async {
    final data = d['data'];
    final customId = data is Map ? data['custom_id'] : null;
    if (d['type'] != 3 || customId is! String) return false;
    final parts = customId.split(':');
    if (parts.length != 3 || parts.first != _noticeButton) return false;
    final member = d['member'];
    final user = member is Map ? member['user'] : d['user'];
    final theirs = user is Map && user['id'] == parts[1];
    final text = theirs ? _privateNotices.remove(parts[2]) : null;
    final answered = await rest(
        token, 'POST', '/interactions/${d['id']}/${d['token']}/callback',
        body: {
          'type': 4,
          'data': {
            'content': !theirs
                ? 'This notice is for someone else.'
                : text ?? 'This notice has expired.',
            'flags': 64,
            'allowed_mentions': {'parse': <String>[]},
          },
        });
    if (!answered.ok) {
      _note(DiscordLogEntry(
          'error', 'Could not show a notice: ${answered.describe()}'));
    }
    final message = d['message'];
    if (theirs && message is Map && message['id'] is String) {
      await rest(token, 'DELETE',
          '/channels/${d['channel_id']}/messages/${message['id']}');
    }
    return true;
  }
}
