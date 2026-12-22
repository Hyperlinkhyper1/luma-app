part of 'team_discord.dart';

/// The bot's honeypot: a channel nobody should post in. Spam bots and
/// hacked accounts post in every channel they can see, so whoever posts in
/// a trap gives themselves away. The message goes, and its author is put
/// in timeout, kicked or banned.
///
/// People who moderate the Discord server are never caught, so they can put
/// a "don't post here" notice in the channel.

const kDiscordHoneypotActions = ['timeout', 'kick', 'ban'];
const kDiscordMaxHoneypots = 5;

/// Discord clears at most a week of someone's messages along with a ban.
const kDiscordMaxClearHours = 7 * 24;

/// A spam bot sends several messages at once. After acting on someone the
/// bot only removes what else they had already sent, for this long.
const kDiscordHoneypotCooldown = Duration(seconds: 10);

/// Kick members, ban members, administrator, manage channels, manage
/// server, manage messages, manage roles and time out members: whoever has
/// one of these is a moderator.
const _moderatorPermissions =
    0x2 | 0x4 | 0x8 | 0x10 | 0x20 | 0x2000 | 0x10000000 | 0x10000000000;

/// Default messages and replies. Everything else is Discord's own notice,
/// such as "X joined the server", which has the member as its author
/// although they never wrote anything.
const _writtenMessageTypes = {0, 19};

class DiscordHoneypot {
  DiscordHoneypot({
    required this.id,
    required this.channelId,
    this.channelName = '',
    this.action = 'kick',
    this.timeoutMinutes = 1440,
    this.clearHours = 1,
    this.enabled = true,
  });

  final String id;
  final String channelId;

  /// The name as it was when the rule was saved, for while the bot is
  /// offline.
  final String channelName;

  /// One of [kDiscordHoneypotActions].
  final String action;

  /// Only used by `timeout`.
  final int timeoutMinutes;

  /// How many hours of the author's messages go from the whole server, 0
  /// for none. Only a ban can do that, so a `kick` that clears messages is
  /// a ban that is lifted right away. Unused by `timeout`.
  final int clearHours;
  final bool enabled;

  Map<String, dynamic> toJson() => {
        'id': id,
        'channelId': channelId,
        'channelName': channelName,
        'action': action,
        'timeoutMinutes': timeoutMinutes,
        'clearHours': clearHours,
        'enabled': enabled,
      };

  static DiscordHoneypot? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final channelId = raw['channelId'];
    final action = raw['action'];
    final timeout = raw['timeoutMinutes'] ?? 1440;
    final clear = raw['clearHours'] ?? 0;
    if (channelId is! String ||
        !_snowflake.hasMatch(channelId) ||
        action is! String ||
        !kDiscordHoneypotActions.contains(action) ||
        timeout is! int ||
        timeout < 1 ||
        timeout > kDiscordMaxTimeoutMinutes ||
        clear is! int ||
        clear < 0 ||
        clear > kDiscordMaxClearHours) {
      return null;
    }
    return DiscordHoneypot(
      id: _cleanId(raw['id']) ?? _newRuleId(),
      channelId: channelId,
      channelName: _cleanLabel(raw['channelName']),
      action: action,
      timeoutMinutes: timeout,
      clearHours: clear,
      enabled: raw['enabled'] != false,
    );
  }
}

/// Who runs a Discord server: its owner and what each role may do.
class DiscordGuildStaff {
  String? ownerId;
  final Map<String, int> _roles = {};

  void seeRole(Object? role) {
    if (role is! Map || role['id'] is! String) return;
    _roles[role['id'] as String] = int.tryParse('${role['permissions']}') ?? 0;
  }

  void forgetRole(Object? id) => _roles.remove(id);

  /// Whether a member with [roles] moderates the server. What everyone may
  /// do is not in [roles], so a server that hands out too much still has a
  /// working trap.
  bool moderates(String userId, List roles) =>
      userId == ownerId ||
      roles.any((r) => (_roles[r] ?? 0) & _moderatorPermissions != 0);
}

extension _DiscordHoneypots on TeamDiscordBot {
  /// Notes the owner and roles in [d], a server as the gateway sends it.
  void _seeStaff(Map d, String guildId) {
    final staff = _staff.putIfAbsent(guildId, DiscordGuildStaff.new);
    if (d['owner_id'] is String) staff.ownerId = d['owner_id'] as String;
    if (d['roles'] is List) {
      staff._roles.clear();
      (d['roles'] as List).forEach(staff.seeRole);
    }
  }

  /// Deals with a message in a trap. Returns whether it was one, so nothing
  /// else looks at it.
  Future<bool> _springHoneypot(Map d, String token) async {
    if (!honeypotOn) return false;
    final channelId = d['channel_id'];
    final trap = honeypots
        .where((h) => h.enabled && h.channelId == channelId)
        .firstOrNull;
    if (trap == null || !_writtenMessageTypes.contains(d['type'] ?? 0)) {
      return false;
    }
    final guildId = d['guild_id'] as String;
    final author = d['author'] as Map;
    final userId = author['id'] as String? ?? '';
    void note(String kind, String detail) => _note(DiscordLogEntry(kind, detail,
        guild: _guilds[guildId] ?? '',
        channel: _channels[channelId] ?? trap.channelName,
        user: author['username'] as String? ?? ''));

    final staff = _staff[guildId];
    final roles = (d['member'] as Map?)?['roles'];
    if (staff == null || roles is! List) {
      note('error',
          'Left a message in the honeypot: could not tell if its author is a moderator.');
      return true;
    }
    if (staff.moderates(userId, roles)) return false;

    final key = '$guildId:$userId';
    final now = DateTime.now();
    _trapped.removeWhere((_, until) => now.isAfter(until));
    final handled = _trapped.containsKey(key);
    _trapped[key] ??= now.add(kDiscordHoneypotCooldown);

    const reason = 'luma honeypot';
    final removed = await rest(
        token, 'DELETE', '/channels/$channelId/messages/${d['id']}',
        reason: reason);
    // A ban that clears messages may have beaten us to it.
    if (!removed.ok && removed.status != 404) {
      note('error', 'Could not remove a message: ${removed.describe()}');
    }
    if (handled) return true;

    final member = '/guilds/$guildId/members/$userId';
    final ban = '/guilds/$guildId/bans/$userId';
    final bans =
        trap.action == 'ban' || trap.action == 'kick' && trap.clearHours > 0;
    final done = trap.action == 'timeout'
        ? await rest(token, 'PATCH', member,
            body: {
              'communication_disabled_until': now
                  .toUtc()
                  .add(Duration(minutes: trap.timeoutMinutes))
                  .toIso8601String(),
            },
            reason: reason)
        : bans
            ? await rest(token, 'PUT', ban,
                body: {'delete_message_seconds': trap.clearHours * 3600},
                reason: reason)
            : await rest(token, 'DELETE', member, reason: reason);
    if (!done.ok) {
      _trapped.remove(key);
      final body = done.body;
      final why = body is Map && body['code'] == 50013
          ? 'the bot may not ${bans ? 'ban' : trap.action == 'kick' ? 'kick' : 'time out'} members, or their role is above its own'
          : done.describe();
      note('error', 'Could not act on someone in the honeypot: $why');
      return true;
    }
    note('honeypot', trap.action);
    if (bans && trap.action == 'kick') {
      final lifted = await rest(token, 'DELETE', ban, reason: reason);
      if (!lifted.ok) {
        note('error',
            'Kicked someone, but they are still banned: ${lifted.describe()}');
      }
    }
    return true;
  }
}
