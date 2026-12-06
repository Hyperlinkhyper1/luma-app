part of 'team_discord.dart';

/// The bot's spam filter. Where automod looks for words, this looks at how
/// a message is sent: invite links, links to sites the team didn't allow,
/// a pile of mentions, shouting, a burst of messages or the same message
/// over and over. A hit is removed like an automod hit, and the author can
/// be warned and put in timeout.

const kDiscordSpamChecks = [
  'invites',
  'links',
  'mentions',
  'caps',
  'flood',
  'repeat',
];

const kDiscordMaxSpamRules = 12;
const kDiscordMaxAllowedDomains = 50;

/// How far back flood and repeat look.
const kDiscordFloodWindow = Duration(seconds: 10);
const kDiscordRepeatWindow = Duration(minutes: 1);

/// After warning or timing out someone for a rule, the bot keeps quiet
/// about it for this long, so a flood isn't answered with a flood.
const kDiscordSpamCooldown = Duration(minutes: 1);

/// A caps check only looks at messages with at least this many letters, so
/// "OK" or "GG" never count as shouting.
const kDiscordCapsMinLetters = 10;

/// The default, lowest and highest limit for each check that takes one.
const kDiscordSpamLimits = {
  'mentions': (5, 1, 50),
  'caps': (70, 50, 100),
  'flood': (5, 2, 30),
  'repeat': (3, 2, 10),
};

final _invitePattern = RegExp(
    r'(?:discord\.gg|discord(?:app)?\.com/invite)/[A-Za-z0-9-]+',
    caseSensitive: false);
final _linkPattern = RegExp(r'https?://([^/\s<>?#]+)', caseSensitive: false);
final _mentionPattern = RegExp(r'<@[!&]?\d+>|@everyone|@here');
final _domainPattern = RegExp(r'^[a-z0-9-]+(\.[a-z0-9-]+)+$');

/// `example.com` from whatever was typed: a bare domain, a URL or a
/// `*.example.com`. Null when it isn't a domain.
String? cleanDiscordDomain(Object? raw) {
  if (raw is! String) return null;
  var d = raw.trim().toLowerCase();
  d = d.replaceFirst(RegExp(r'^[a-z]+://'), '');
  d = d.replaceFirst(RegExp(r'^\*\.'), '');
  d = d.split(RegExp(r'[/?#:]')).first;
  if (d.startsWith('www.')) d = d.substring(4);
  if (d.isEmpty || d.length > kDiscordMaxWordChars) return null;
  return _domainPattern.hasMatch(d) ? d : null;
}

/// One message someone sent lately, for flood and repeat.
class DiscordSeen {
  const DiscordSeen(this.atMs, this.text);
  final int atMs;

  /// Lower-cased, with runs of spaces folded, so "hi  " repeats "HI".
  final String text;

  static String fold(String content) =>
      content.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
}

class DiscordSpamRule {
  DiscordSpamRule({
    required this.id,
    required this.check,
    int? limit,
    this.allow = const [],
    this.warn = '',
    this.timeoutMinutes = 0,
    this.enabled = true,
  }) : limit = limit ?? kDiscordSpamLimits[check]?.$1 ?? 0;

  final String id;

  /// One of [kDiscordSpamChecks].
  final String check;

  /// Mentions allowed in one message, the percentage of capitals that
  /// counts as shouting, messages allowed in [kDiscordFloodWindow], or how
  /// many times in a row the same message may be sent. Unused by invites
  /// and links.
  final int limit;

  /// Sites links may go to (links only), subdomains included.
  final List<String> allow;
  final String warn;
  final int timeoutMinutes;
  final bool enabled;

  /// Why [content] trips this rule, or null. [recent] is what its author
  /// sent lately, oldest first and ending with this message.
  String? hit(String content, List<DiscordSeen> recent, int nowMs) {
    switch (check) {
      case 'invites':
        final m = _invitePattern.firstMatch(content);
        return m?.group(0);
      case 'links':
        for (final m in _linkPattern.allMatches(content)) {
          var host = m.group(1)!.toLowerCase();
          final at = host.lastIndexOf('@');
          if (at >= 0) host = host.substring(at + 1);
          host = host.split(':').first;
          if (host.startsWith('www.')) host = host.substring(4);
          if (!allow.any((d) => host == d || host.endsWith('.$d'))) {
            return host;
          }
        }
        return null;
      case 'mentions':
        final count = _mentionPattern.allMatches(content).length;
        return count > limit ? '$count mentions' : null;
      case 'caps':
        var letters = 0, upper = 0;
        for (final rune in content.runes) {
          final ch = String.fromCharCode(rune);
          final lower = ch.toLowerCase(), up = ch.toUpperCase();
          if (lower == up) continue;
          letters++;
          if (ch == up) upper++;
        }
        return letters >= kDiscordCapsMinLetters &&
                upper * 100 > limit * letters
            ? 'caps'
            : null;
      case 'flood':
        final since = nowMs - kDiscordFloodWindow.inMilliseconds;
        final count = recent.where((s) => s.atMs > since).length;
        return count > limit ? '$count messages in 10 s' : null;
      case 'repeat':
        if (recent.isEmpty || recent.last.text.isEmpty) return null;
        final since = nowMs - kDiscordRepeatWindow.inMilliseconds;
        var same = 0;
        for (final s in recent.reversed) {
          if (s.atMs <= since || s.text != recent.last.text) break;
          same++;
        }
        return same > limit ? 'sent $same times' : null;
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'check': check,
        'limit': limit,
        'allow': allow,
        'warn': warn,
        'timeoutMinutes': timeoutMinutes,
        'enabled': enabled,
      };

  static DiscordSpamRule? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final check = raw['check'];
    final warn = raw['warn'] ?? '';
    final timeout = raw['timeoutMinutes'] ?? 0;
    final rawAllow = raw['allow'] ?? const [];
    if (check is! String ||
        !kDiscordSpamChecks.contains(check) ||
        warn is! String ||
        warn.trim().length > kDiscordMaxWarnChars ||
        timeout is! int ||
        timeout < 0 ||
        timeout > kDiscordMaxTimeoutMinutes ||
        rawAllow is! List ||
        rawAllow.length > kDiscordMaxAllowedDomains) {
      return null;
    }
    final bounds = kDiscordSpamLimits[check];
    final rawLimit = raw['limit'];
    int? limit;
    if (bounds != null) {
      limit = rawLimit is int ? rawLimit : bounds.$1;
      if (limit < bounds.$2 || limit > bounds.$3) return null;
    }
    final allow = <String>[];
    for (final d in rawAllow) {
      final domain = cleanDiscordDomain(d);
      if (domain == null) return null;
      if (!allow.contains(domain)) allow.add(domain);
    }
    return DiscordSpamRule(
      id: _cleanId(raw['id']) ?? _newRuleId(),
      check: check,
      limit: limit,
      allow: check == 'links' ? allow : const [],
      warn: warn.trim(),
      timeoutMinutes: timeout,
      enabled: raw['enabled'] != false,
    );
  }
}

class DiscordSpamRemove extends DiscordAction {
  DiscordSpamRemove(this.rule, this.reason);
  final DiscordSpamRule rule;
  final String reason;
}

/// What each member sent lately, per server, for flood and repeat. Kept
/// small: a minute of messages, at most 20 per member.
class DiscordSpamMemory {
  final Map<String, List<DiscordSeen>> _seen = {};

  /// Notes that [key] (guild and member) sent [content] and returns what
  /// they sent lately, ending with it.
  List<DiscordSeen> record(String key, String content, int nowMs) {
    final since = nowMs - kDiscordRepeatWindow.inMilliseconds;
    if (_seen.length > 2000) {
      _seen.removeWhere((_, list) => list.isEmpty || list.last.atMs <= since);
    }
    final list = _seen.putIfAbsent(key, () => []);
    list
      ..removeWhere((s) => s.atMs <= since)
      ..add(DiscordSeen(nowMs, DiscordSeen.fold(content)));
    if (list.length > 20) list.removeRange(0, list.length - 20);
    return List.unmodifiable(list);
  }

  void clear() => _seen.clear();

  int get approxBytes => discordApproxBytes([
        for (final e in _seen.entries) [e.key, for (final s in e.value) s.text],
      ]);
}
