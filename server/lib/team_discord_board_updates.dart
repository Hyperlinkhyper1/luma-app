part of 'team_discord.dart';

/// The bot's board updates plugin: it tells a Discord channel when
/// something happens on the board, so players and the team can follow
/// along without opening luma. Each rule picks a text channel, which
/// events it hears about and, if it likes, only some kinds of entry.
///
/// The posts are public to the whole Discord server, so they name people
/// by their board name only, never by email, and never ping anyone.

const kDiscordBoardEvents = ['new', 'claimed', 'done', 'added', 'closed'];
const kDiscordMaxAnnouncers = 10;

/// Discord's text and announcement channels: the ones a bot can post in.
const _textChannelTypes = {0, 5};

/// A text channel the bot can see.
class DiscordChannel {
  const DiscordChannel(this.id, this.guildId, this.name);
  final String id;
  final String guildId;
  final String name;
}

/// One board updates rule: which events go to which channel.
class DiscordAnnouncer {
  DiscordAnnouncer({
    required this.id,
    required this.channelId,
    this.channelName = '',
    this.events = const ['new', 'added'],
    this.kinds = const [],
    this.enabled = true,
  });

  final String id;
  final String channelId;

  /// The name as it was when the rule was saved, for while the bot is
  /// offline.
  final String channelName;

  /// Some of [kDiscordBoardEvents].
  final List<String> events;

  /// Only entries of these kinds; every kind when empty.
  final List<String> kinds;
  final bool enabled;

  bool takes(String event, String kind) =>
      enabled &&
      events.contains(event) &&
      (kinds.isEmpty || kinds.contains(kind));

  Map<String, dynamic> toJson() => {
        'id': id,
        'channelId': channelId,
        'channelName': channelName,
        'events': events,
        'kinds': kinds,
        'enabled': enabled,
      };

  static DiscordAnnouncer? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final channelId = raw['channelId'];
    final rawEvents = raw['events'];
    final rawKinds = raw['kinds'] ?? const [];
    if (channelId is! String ||
        !_snowflake.hasMatch(channelId) ||
        rawEvents is! List ||
        rawKinds is! List) {
      return null;
    }
    final events = [
      for (final e in kDiscordBoardEvents)
        if (rawEvents.contains(e)) e,
    ];
    final kinds = [
      for (final k in kTeamBoardKinds)
        if (rawKinds.contains(k)) k,
    ];
    if (events.isEmpty ||
        rawEvents.any((e) => !kDiscordBoardEvents.contains(e)) ||
        rawKinds.any((k) => !kTeamBoardKinds.contains(k))) {
      return null;
    }
    return DiscordAnnouncer(
      id: _cleanId(raw['id']) ?? _newRuleId(),
      channelId: channelId,
      channelName: _cleanLabel(raw['channelName']),
      events: events,
      kinds: kinds.length == kTeamBoardKinds.length ? const [] : kinds,
      enabled: raw['enabled'] != false,
    );
  }
}

String _discordMarkdownSafe(String text) =>
    text.replaceAllMapped(RegExp(r'[\\*_~`|>\[\]]'), (m) => '\\${m[0]}');

/// What the bot posts when [event] happens to [entry]. [actorId] is who
/// did it, when that isn't plain from the entry.
String discordBoardUpdateText(
    String event, TeamBoardEntry entry, TeamBoardStore board,
    {String? actorId}) {
  String who(String? id) {
    if (id == null) return 'a team member';
    final name = board.nameOf(id) ??
        (id == entry.authorId ? entry.discord?.authorName : null) ??
        '';
    return name.isEmpty ? 'a team member' : _discordMarkdownSafe(name);
  }

  final rawTitle = entry.title.length > 200
      ? '${entry.title.substring(0, 199)}…'
      : entry.title;
  final title = '**#${entry.number} ${_discordMarkdownSafe(rawTitle)}**';
  final bug = entry.kind == 'bug';
  final line = switch (event) {
    'new' => '🆕 New ${entry.kind} $title, filed by ${who(entry.authorId)}',
    'claimed' =>
      '🛠️ ${who(actorId ?? entry.claimedById)} is working on $title',
    'done' =>
      '✅ ${who(actorId ?? entry.claimedById)} finished $title, waiting for a lead to check it',
    'added' => bug ? '🎉 $title was fixed' : '🎉 $title was added',
    _ => '🔒 $title was closed',
  };
  final url = entry.discord?.url;
  return url == null ? line : '$line\n<$url>';
}

extension _DiscordTextChannels on TeamDiscordBot {
  void _seeTextChannel(Map c, String guildId) {
    final id = c['id'];
    if (id is! String) return;
    if (!_textChannelTypes.contains(c['type'])) {
      _textChannels.remove(id);
      return;
    }
    _textChannels[id] = DiscordChannel(id, guildId, _cleanLabel(c['name']));
  }
}

extension DiscordBoardUpdates on TeamDiscordBot {
  /// Tells every channel that listens for [event] about [entry]. The API
  /// calls this after a change; it never throws.
  Future<void> announce(String event, TeamBoardEntry entry,
          {String? actorId}) =>
      meter.run(() => _announce(event, entry, actorId: actorId));

  Future<void> _announce(String event, TeamBoardEntry entry,
      {String? actorId}) async {
    final token = _token;
    final board = this.board;
    if (token == null || board == null || !enabled || !announceOn) return;
    final text = discordBoardUpdateText(event, entry, board, actorId: actorId);
    final told = <String>{};
    for (final rule in announcers) {
      if (!rule.takes(event, entry.kind) || !told.add(rule.channelId)) {
        continue;
      }
      final channel = _textChannels[rule.channelId];
      final where = (
        guild: channel == null ? '' : guildName(channel.guildId),
        channel: channel?.name ?? rule.channelName,
      );
      try {
        final sent = await rest(
            token, 'POST', '/channels/${rule.channelId}/messages',
            body: {
              'content': text,
              'allowed_mentions': {'parse': <String>[]},
            });
        if (!sent.ok) {
          _note(DiscordLogEntry(
              'error', 'Could not post a board update: ${sent.describe()}',
              guild: where.guild, channel: where.channel));
          continue;
        }
        _note(DiscordLogEntry('board', '#${entry.number} ${entry.title}',
            guild: where.guild, channel: where.channel, user: event));
      } catch (e) {
        _note(DiscordLogEntry('error', 'Could not post a board update: $e',
            guild: where.guild, channel: where.channel));
      }
    }
  }
}
