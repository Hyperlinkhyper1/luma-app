import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'decider_test.dart';
import 'private_directory.dart';
import 'secret_box.dart';
import 'team_board.dart';
import 'util.dart';

part 'team_discord_board_updates.dart';
part 'team_discord_forums.dart';
part 'team_discord_honeypot.dart';
part 'team_discord_metrics.dart';
part 'team_discord_notices.dart';
part 'team_discord_presets.dart';
part 'team_discord_schedules.dart';
part 'team_discord_spam.dart';

/// The Team Clipboard's Discord bot: a bot the team's leads link from the
/// app, which then sits in the team's Discord server and
///
///  * removes messages that use a banned word (automod), tells the author
///    privately (`team_discord_notices.dart`) and can put them in timeout,
///    with ready-made filters for slurs and swearing
///    (`team_discord_presets.dart`),
///  * removes spam: invite links, unwanted links, mass mentions, shouting,
///    floods and repeats (`team_discord_spam.dart`),
///  * times out, kicks or bans whoever posts in a honeypot channel
///    (`team_discord_honeypot.dart`),
///  * answers messages that mention a trigger word with a canned reply,
///  * puts every new post in the forums it tracks on the board (see
///    `team_discord_forums.dart`),
///  * tells a channel when something happens on the board
///    (`team_discord_board_updates.dart`), and
///  * posts scheduled messages every week (`team_discord_schedules.dart`).
///
/// The bot has to be online while every app is closed, so it runs here on
/// the server, over Discord's gateway. The app only edits its settings. The
/// token is a secret: it is stored here and never sent back to any client.

const kDiscordMaxRules = 50;
const kDiscordMaxWordsPerRule = 50;
const kDiscordMaxWordChars = 100;

/// Discord's own limit on a message's length.
const kDiscordMaxReplyChars = 2000;
const kDiscordMaxWarnChars = 500;

/// Discord's longest timeout is 28 days.
const kDiscordMaxTimeoutMinutes = 28 * 24 * 60;

/// How long a reply rule stays quiet in a channel after it answered, so a
/// busy conversation about the trigger doesn't turn into bot spam.
const kDiscordReplyCooldown = Duration(seconds: 15);

const kDiscordReplyMatches = ['contains', 'word', 'exact'];

/// Guilds, guild messages and message content. The last is privileged: it
/// has to be switched on in the developer portal, or Discord closes the
/// connection with 4014.
const kDiscordIntents = 1 | (1 << 9) | (1 << 15);

/// View channels, send messages, manage messages, read message history,
/// moderate members, send messages in threads, manage threads (to close a
/// forum post), and kick and ban members and embed links (the honeypot and
/// its notice): everything the rules can do, nothing more.
const kDiscordInvitePermissions = 1024 +
    2048 +
    8192 +
    65536 +
    1099511627776 +
    274877906944 +
    17179869184 +
    2 +
    4 +
    16384;

const _api = 'https://discord.com/api/v10';
const _gateway = 'wss://gateway.discord.gg/?v=10&encoding=json';
const _userAgent = 'DiscordBot (luma, 1.0)';

String _newRuleId() =>
    randomBytes(8).map((b) => b.toRadixString(16).padLeft(2, '0')).join();

final _ruleIdPattern = RegExp(r'^[a-f0-9]{16}$');

String? _cleanId(Object? raw) =>
    raw is String && _ruleIdPattern.hasMatch(raw) ? raw : null;

/// Trimmed, lower-cased, de-duplicated words, or null when any is too long
/// or there are too many.
List<String>? _cleanWords(Object? raw) {
  if (raw is! List) return null;
  final out = <String>[];
  for (final w in raw) {
    if (w is! String) return null;
    final word = w.trim().toLowerCase();
    if (word.isEmpty) continue;
    if (word.length > kDiscordMaxWordChars) return null;
    if (!out.contains(word)) out.add(word);
  }
  if (out.isEmpty || out.length > kDiscordMaxWordsPerRule) return null;
  return out;
}

/// Whether [word] appears in [text] (both already lower-case): anywhere, or
/// with [whole] only as a word of its own, so "class" doesn't trip "ass".
bool discordTextHas(String text, String word, {required bool whole}) {
  if (!whole) return text.contains(word);
  return RegExp(
    '(?<![\\p{L}\\p{N}_])${RegExp.escape(word)}(?![\\p{L}\\p{N}_])',
    unicode: true,
  ).hasMatch(text);
}

/// Removes messages that use any of [words].
class DiscordAutomodRule {
  DiscordAutomodRule({
    required this.id,
    required this.words,
    this.wholeWord = true,
    this.warn = '',
    this.timeoutMinutes = 0,
    this.enabled = true,
  });

  final String id;
  final List<String> words;
  final bool wholeWord;

  /// Added to the private notice the author gets after a removal.
  final String warn;

  /// 0 for none.
  final int timeoutMinutes;
  final bool enabled;

  /// The first of [words] in [text], or null.
  String? match(String text) {
    for (final w in words) {
      if (discordTextHas(text, w, whole: wholeWord)) return w;
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'words': words,
        'wholeWord': wholeWord,
        'warn': warn,
        'timeoutMinutes': timeoutMinutes,
        'enabled': enabled,
      };

  /// A rule from the app or from disk, or null when it doesn't hold up.
  static DiscordAutomodRule? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final words = _cleanWords(raw['words']);
    final warn = raw['warn'] ?? '';
    final timeout = raw['timeoutMinutes'] ?? 0;
    if (words == null ||
        warn is! String ||
        warn.trim().length > kDiscordMaxWarnChars ||
        timeout is! int ||
        timeout < 0 ||
        timeout > kDiscordMaxTimeoutMinutes) {
      return null;
    }
    return DiscordAutomodRule(
      id: _cleanId(raw['id']) ?? _newRuleId(),
      words: words,
      wholeWord: raw['wholeWord'] != false,
      warn: warn.trim(),
      timeoutMinutes: timeout,
      enabled: raw['enabled'] != false,
    );
  }
}

/// Answers messages that mention any of [triggers] with [reply].
class DiscordReplyRule {
  DiscordReplyRule({
    required this.id,
    required this.triggers,
    required this.reply,
    this.match = 'word',
    this.enabled = true,
  });

  final String id;
  final List<String> triggers;
  final String reply;

  /// `contains` anywhere, as a `word` of its own, or the `exact` message.
  final String match;
  final bool enabled;

  /// The first of [triggers] that [text] answers to, or null.
  String? matchIn(String text) {
    final trimmed = text.trim();
    for (final t in triggers) {
      final hit = switch (match) {
        'exact' => trimmed == t,
        'contains' => discordTextHas(text, t, whole: false),
        _ => discordTextHas(text, t, whole: true),
      };
      if (hit) return t;
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'triggers': triggers,
        'reply': reply,
        'match': match,
        'enabled': enabled,
      };

  static DiscordReplyRule? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final triggers = _cleanWords(raw['triggers']);
    final reply = raw['reply'];
    final match = raw['match'] ?? 'word';
    if (triggers == null ||
        reply is! String ||
        reply.trim().isEmpty ||
        reply.trim().length > kDiscordMaxReplyChars ||
        !kDiscordReplyMatches.contains(match)) {
      return null;
    }
    return DiscordReplyRule(
      id: _cleanId(raw['id']) ?? _newRuleId(),
      triggers: triggers,
      reply: reply.trim(),
      match: match as String,
      enabled: raw['enabled'] != false,
    );
  }
}

/// What the bot does about one message.
sealed class DiscordAction {}

class DiscordRemove extends DiscordAction {
  DiscordRemove(this.rule, this.word);
  final DiscordAutomodRule rule;
  final String word;
}

class DiscordAnswer extends DiscordAction {
  DiscordAnswer(this.rule, this.trigger);
  final DiscordReplyRule rule;
  final String trigger;
}

/// The bot's answer to a message saying [content]: automod goes first
/// (its rules, then its [presets]), then the spam filter, and a removed message gets no reply. [recent] is
/// what the author sent lately, ending with this message, at [nowMs].
/// [replyReady] says whether a reply rule is off cooldown.
DiscordAction? decideDiscordAction(
  String content, {
  required List<DiscordAutomodRule> automod,
  required List<DiscordReplyRule> replies,
  List<DiscordAutomodPreset> presets = const [],
  List<DiscordSpamRule> spam = const [],
  List<DiscordSeen> recent = const [],
  int? nowMs,
  bool Function(DiscordReplyRule rule)? replyReady,
}) {
  final text = content.toLowerCase();
  final blank = text.trim().isEmpty;
  if (!blank) {
    for (final rule in automod) {
      if (!rule.enabled) continue;
      final word = rule.match(text);
      if (word != null) return DiscordRemove(rule, word);
    }
    for (final preset in presets) {
      if (!preset.enabled) continue;
      final word = preset.match(content);
      if (word != null) return DiscordPresetRemove(preset, word);
    }
  }
  final at = nowMs ?? DateTime.now().millisecondsSinceEpoch;
  for (final rule in spam) {
    if (!rule.enabled) continue;
    final why = rule.hit(content, recent, at);
    if (why != null) return DiscordSpamRemove(rule, why);
  }
  if (blank) return null;
  for (final rule in replies) {
    if (!rule.enabled) continue;
    final trigger = rule.matchIn(text);
    if (trigger != null && (replyReady?.call(rule) ?? true)) {
      return DiscordAnswer(rule, trigger);
    }
  }
  return null;
}

/// One line of the bot's recent activity, shown to the team.
class DiscordLogEntry {
  DiscordLogEntry(this.kind, this.detail,
      {this.guild = '', this.channel = '', this.user = ''})
      : atMs = DateTime.now().millisecondsSinceEpoch;

  /// `automod`, `automod_kept`, `spam`, `honeypot`, `reply`, `forum`,
  /// `forum_done`, `board`, `schedule`, `error` or `info`.
  final String kind;
  final String detail;
  final String guild;
  final String channel;
  final String user;
  final int atMs;

  Map<String, dynamic> toJson() => {
        'kind': kind,
        'detail': detail,
        'guild': guild,
        'channel': channel,
        'user': user,
        'atMs': atMs,
      };
}

/// Who a token belongs to.
class DiscordIdentity {
  const DiscordIdentity(this.id, this.name, [this.avatar]);
  final String id;
  final String name;

  /// Discord's avatar hash; null when the bot never set one.
  final String? avatar;

  String? get avatarUrl => avatar == null
      ? null
      : 'https://cdn.discordapp.com/avatars/$id/$avatar.png?size=128';
}

/// Why a token was refused.
class DiscordTokenRejected implements Exception {
  const DiscordTokenRejected(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Runs the bot and keeps its settings in `team_board/discord.json`.
///
/// Nothing connects until [start] is called (the server's `main` does), so
/// tests and tools that construct the API never reach Discord.
class TeamDiscordBot {
  TeamDiscordBot(String dataDir, {String? storageKey})
      : _path = '$dataDir/team_board/discord.json',
        _storageKey =
            storageKey == null || storageKey.isEmpty ? null : storageKey {
    try {
      final file = File(_path);
      if (!file.existsSync()) return;
      _settingsBytes = file.lengthSync();
      final raw = jsonDecode(file.readAsStringSync());
      if (raw is! Map) return;
      final token = raw['token'];
      if (token is String && token.isNotEmpty) {
        final opened = ServerSecretBox.open(
          token,
          masterKey: _storageKey,
          purpose: 'team_discord_token',
        );
        if (opened != null && opened.isNotEmpty) _token = opened;
      }
      _identity = raw['botId'] is String && raw['botName'] is String
          ? DiscordIdentity(raw['botId'] as String, raw['botName'] as String,
              raw['botAvatar'] as String?)
          : null;
      enabled = raw['enabled'] != false;
      automodOn = raw['automodOn'] == true;
      repliesOn = raw['repliesOn'] == true;
      forumsOn = raw['forumsOn'] == true;
      spamOn = raw['spamOn'] == true;
      honeypotOn = raw['honeypotOn'] == true;
      announceOn = raw['announceOn'] == true;
      scheduleOn = raw['scheduleOn'] == true;
      spam = (raw['spam'] as List? ?? const [])
          .map(DiscordSpamRule.fromJson)
          .whereType<DiscordSpamRule>()
          .toList();
      honeypots = (raw['honeypots'] as List? ?? const [])
          .map(DiscordHoneypot.fromJson)
          .whereType<DiscordHoneypot>()
          .toList();
      final notices = raw['honeypotNotices'];
      if (notices is Map) {
        for (final e in notices.entries) {
          final notice = DiscordHoneypotNotice.fromJson(e.value);
          if (e.key is String && notice != null) {
            _notices[e.key as String] = notice;
          }
        }
      }
      announcers = (raw['announcers'] as List? ?? const [])
          .map(DiscordAnnouncer.fromJson)
          .whereType<DiscordAnnouncer>()
          .toList();
      schedules = (raw['schedules'] as List? ?? const [])
          .map(DiscordSchedule.fromJson)
          .whereType<DiscordSchedule>()
          .toList();
      final sent = raw['scheduleSent'];
      if (sent is Map) {
        for (final e in sent.entries) {
          if (e.key is String && e.value is int) {
            _scheduleSent[e.key as String] = e.value as int;
          }
        }
      }
      trackers = (raw['trackers'] as List? ?? const [])
          .map(DiscordForumTracker.fromJson)
          .whereType<DiscordForumTracker>()
          .toList();
      automod = (raw['automod'] as List? ?? const [])
          .map(DiscordAutomodRule.fromJson)
          .whereType<DiscordAutomodRule>()
          .toList();
      presets = discordPresets((raw['presets'] as List? ?? const [])
          .map(DiscordAutomodPreset.fromJson)
          .whereType<DiscordAutomodPreset>());
      replies = (raw['replies'] as List? ?? const [])
          .map(DiscordReplyRule.fromJson)
          .whereType<DiscordReplyRule>()
          .toList();
    } catch (e) {
      stderr.writeln('[luma] could not read $_path: $e');
    }
  }

  final String _path;
  final String? _storageKey;
  final AsyncLock _lock = AsyncLock();

  /// Counts what the bot alone costs: everything below runs in its zone.
  final DiscordBotMeter meter = DiscordBotMeter();
  Timer? _sampler;
  Timer? _scheduler;
  int _settingsBytes = 0;

  String? _token;
  DiscordIdentity? _identity;
  bool enabled = true;

  /// Whether each plugin is switched on. Both start off: a lead enables
  /// a plugin from its card, the way a bot dashboard does.
  bool automodOn = false;
  bool repliesOn = false;
  bool forumsOn = false;
  bool spamOn = false;
  bool honeypotOn = false;
  bool announceOn = false;
  bool scheduleOn = false;
  List<DiscordAutomodRule> automod = [];
  List<DiscordAutomodPreset> presets = discordPresets();
  List<DiscordReplyRule> replies = [];
  List<DiscordForumTracker> trackers = [];
  List<DiscordSpamRule> spam = [];
  List<DiscordHoneypot> honeypots = [];
  List<DiscordAnnouncer> announcers = [];
  List<DiscordSchedule> schedules = [];

  /// When each schedule last posted (the occurrence it posted for), so a
  /// restart never posts it twice.
  final Map<String, int> _scheduleSent = {};

  /// Where tracked forum posts go. Set by the API; without it the forum
  /// plugin does nothing.
  TeamBoardStore? board;

  /// Checks a token with Discord. Swapped out by tests.
  Future<DiscordIdentity> Function(String token) whoAmI = _restWhoAmI;

  /// Calls Discord's REST API. Swapped out by tests.
  Future<DiscordRestResult> Function(String token, String method, String path,
      {Object? body, String? reason}) rest = _rest;

  /// Fetches an attachment from Discord's CDN, or null when it can't or it
  /// is over the byte limit. Swapped out by tests.
  Future<Uint8List?> Function(String url, int maxBytes) download =
      _downloadAttachment;

  /// Puts a request to a decision model. Set by the API when the server
  /// has a key for one; swapped out by tests.
  DeciderCall? judge;

  /// When the last minute's model checks were made.
  final List<DateTime> _judgedAt = [];

  bool get linked => _token != null;
  DiscordIdentity? get identity => _identity;

  /// `off`, `connecting`, `online` or `error`.
  String status = 'off';

  /// Why the bot is in `error`: `bad_token`, `intents`, `network` or
  /// `other`.
  String? statusReason;

  final Map<String, String> _guilds = {};
  final Map<String, String> _channels = {};
  final Map<String, DiscordForum> _forums = {};
  final Map<String, DiscordChannel> _textChannels = {};
  final List<DiscordLogEntry> _log = [];
  final Map<String, DateTime> _replyCooldown = {};
  final Map<String, DateTime> _spamCooldown = {};

  /// Who automod just told about a removal, and until when it stays quiet.
  final Map<String, DateTime> _noticeCooldown = {};

  /// Removal notices nobody read yet, by the key in their button.
  final Map<String, String> _privateNotices = {};
  final DiscordSpamMemory _spamMemory = DiscordSpamMemory();
  final Map<String, DiscordGuildStaff> _staff = {};

  /// Who a honeypot just dealt with, and until when.
  final Map<String, DateTime> _trapped = {};

  /// The notice in each trap, by the trap's id.
  final Map<String, DiscordHoneypotNotice> _notices = {};
  final AsyncLock _noticeLock = AsyncLock();
  Future<void>? _noticesWaiting;

  /// How many people honeypot [id] caught.
  int honeypotCaught(String id) => _notices[id]?.caught ?? 0;

  /// Forum posts are handled one at a time, so a reply that arrives while
  /// its post is still being put on the board waits for the entry.
  final AsyncLock _forumLock = AsyncLock();

  Map<String, String> get guilds => Map.unmodifiable(_guilds);

  /// The forum channels the bot can see right now, by name.
  List<DiscordForum> get forums => _forums.values.toList()
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  /// The text channels the bot can post in right now, by server and name.
  List<DiscordChannel> get textChannels => _textChannels.values.toList()
    ..sort((a, b) {
      final g = guildName(a.guildId)
          .toLowerCase()
          .compareTo(guildName(b.guildId).toLowerCase());
      return g != 0 ? g : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

  /// The name of guild [id], once the bot has seen it.
  String guildName(String id) => _guilds[id] ?? '';
  List<DiscordLogEntry> get log => List.unmodifiable(_log.reversed);

  String? get inviteUrl => _identity == null
      ? null
      : 'https://discord.com/oauth2/authorize?client_id=${_identity!.id}'
          '&scope=bot&permissions=$kDiscordInvitePermissions';

  bool _started = false;
  int _generation = 0;
  WebSocket? _socket;

  void _note(DiscordLogEntry entry) {
    _log.add(entry);
    if (_log.length > 100) _log.removeAt(0);
  }

  Future<void> _save() async {
    await Directory(File(_path).parent.path).create(recursive: true);
    final storedToken = _token == null
        ? null
        : (_storageKey != null
            ? ServerSecretBox.seal(
                _token!,
                masterKey: _storageKey!,
                purpose: 'team_discord_token',
              )
            : _token);
    final text = jsonEncode({
      'token': storedToken,
      'botId': _identity?.id,
      'botName': _identity?.name,
      'botAvatar': _identity?.avatar,
      'enabled': enabled,
      'automodOn': automodOn,
      'repliesOn': repliesOn,
      'forumsOn': forumsOn,
      'spamOn': spamOn,
      'honeypotOn': honeypotOn,
      'announceOn': announceOn,
      'scheduleOn': scheduleOn,
      'automod': [for (final r in automod) r.toJson()],
      'presets': [for (final p in presets) p.toJson()],
      'replies': [for (final r in replies) r.toJson()],
      'trackers': [for (final t in trackers) t.toJson()],
      'spam': [for (final r in spam) r.toJson()],
      'honeypots': [for (final h in honeypots) h.toJson()],
      'honeypotNotices': {
        for (final e in _notices.entries) e.key: e.value.toJson(),
      },
      'announcers': [for (final a in announcers) a.toJson()],
      'schedules': [for (final s in schedules) s.toJson()],
      'scheduleSent': _scheduleSent,
    });
    await atomicWriteString(_path, text);
    await restrictPrivateFile(File(_path));
    _settingsBytes = discordUtf8Length(text);
  }

  /// Links the bot behind [token], once Discord confirms it is a bot
  /// token. Throws [DiscordTokenRejected] when it isn't.
  Future<DiscordIdentity> link(String token) => meter.run(() async {
        final who = await whoAmI(token);
        await _lock.synchronized(() async {
          if (_identity?.id != who.id) {
            for (final notice in _notices.values) {
              notice.forget();
            }
          }
          _token = token;
          _identity = who;
          _guilds.clear();
          _channels.clear();
          _forums.clear();
          _textChannels.clear();
          _note(DiscordLogEntry('info', 'Linked ${who.name}.'));
          await _save();
        });
        _restart();
        return who;
      });

  Future<void> unlink() => meter.run(() async {
        await _noticeLock.synchronized(() => _syncNotices(takeDown: true));
        await _lock.synchronized(() async {
          _token = null;
          _identity = null;
          _guilds.clear();
          _channels.clear();
          _forums.clear();
          _textChannels.clear();
          _note(DiscordLogEntry('info', 'Unlinked the bot.'));
          await _save();
        });
        _restart();
      });

  /// Saves new settings; any left null stay as they are.
  Future<void> configure({
    bool? enabled,
    bool? automodOn,
    bool? repliesOn,
    bool? forumsOn,
    bool? spamOn,
    bool? honeypotOn,
    bool? announceOn,
    bool? scheduleOn,
    List<DiscordAutomodRule>? automod,
    List<DiscordAutomodPreset>? presets,
    List<DiscordReplyRule>? replies,
    List<DiscordForumTracker>? trackers,
    List<DiscordSpamRule>? spam,
    List<DiscordHoneypot>? honeypots,
    List<DiscordAnnouncer>? announcers,
    List<DiscordSchedule>? schedules,
  }) =>
      meter.run(() async {
        final wasOn = this.enabled;
        await _lock.synchronized(() async {
          if (enabled != null) this.enabled = enabled;
          if (automodOn != null) this.automodOn = automodOn;
          if (repliesOn != null) this.repliesOn = repliesOn;
          if (forumsOn != null) this.forumsOn = forumsOn;
          if (automod != null) this.automod = automod;
          if (presets != null) {
            this.presets = discordPresets([...this.presets, ...presets]);
          }
          if (replies != null) this.replies = replies;
          if (trackers != null) this.trackers = trackers;
          if (spamOn != null) this.spamOn = spamOn;
          if (announceOn != null) this.announceOn = announceOn;
          if (spam != null) this.spam = spam;
          if (honeypotOn != null) this.honeypotOn = honeypotOn;
          if (honeypots != null) this.honeypots = honeypots;
          if (announcers != null) this.announcers = announcers;
          final now = DateTime.now().millisecondsSinceEpoch;
          if (schedules != null) {
            // A new schedule, or one moved to another time, waits for its
            // next time instead of posting for one that just went by.
            final before = {for (final s in this.schedules) s.id: s};
            _scheduleSent
                .removeWhere((id, _) => !schedules.any((s) => s.id == id));
            for (final s in schedules) {
              final old = before[s.id];
              if (old == null || !old.sameTiming(s)) _scheduleSent[s.id] = now;
            }
            this.schedules = schedules;
          }
          if (scheduleOn == true && !this.scheduleOn) {
            // Switching the plugin on never posts what it missed while off.
            for (final s in this.schedules) {
              _scheduleSent[s.id] = max(_scheduleSent[s.id] ?? 0, now);
            }
          }
          if (scheduleOn != null) this.scheduleOn = scheduleOn;
          await _save();
        });
        if (wasOn != this.enabled) _restart();
        if (enabled != null || honeypotOn != null || honeypots != null) {
          unawaited(_refreshNotices());
        }
      });

  bool get _shouldRun => _started && _token != null && enabled;

  /// Connects, and keeps reconnecting until [stop]. Also starts sampling
  /// what the bot costs, every [kDiscordMeterEvery].
  void start() {
    _started = true;
    _sampler ??= Timer.periodic(kDiscordMeterEvery, (_) => takeSample());
    _scheduler ??=
        Timer.periodic(kDiscordScheduleEvery, (_) => unawaited(runSchedules()));
    meter.runSync(_restart);
  }

  Future<void> stop() async {
    _started = false;
    _sampler?.cancel();
    _sampler = null;
    _scheduler?.cancel();
    _scheduler = null;
    _restart();
  }

  /// Bytes the bot holds in memory right now, estimated.
  int get memoryBytes =>
      meter.inFlightBytes +
      discordApproxBytes([
        _token,
        _identity?.id,
        _identity?.name,
        _identity?.avatar,
        _guilds,
        _channels,
        for (final f in _forums.values)
          [f.id, f.guildId, f.name, for (final t in f.tags) t.toJson()],
        for (final c in _textChannels.values) [c.id, c.guildId, c.name],
        for (final e in _log) e.toJson(),
        _replyCooldown,
        _spamCooldown,
        _noticeCooldown,
        _privateNotices,
        _scheduleSent,
        for (final r in automod) r.toJson(),
        for (final r in replies) r.toJson(),
        for (final t in trackers) t.toJson(),
        for (final r in spam) r.toJson(),
        for (final h in honeypots) h.toJson(),
        for (final s in _staff.values) [s.ownerId, s._roles],
        _trapped,
        for (final n in _notices.values) n.toJson(),
        for (final a in announcers) a.toJson(),
        for (final s in schedules) s.toJson(),
      ]) +
      _spamMemory.approxBytes;

  /// Bytes of the attachments the bot copied onto the board.
  int get attachmentBytes => (board?.board() ?? const <TeamBoardEntry>[])
      .expand((e) => e.files)
      .where((f) => f.uploaderId.startsWith(kTeamBoardDiscordIdPrefix))
      .fold(0, (sum, f) => sum + f.sizeBytes);

  DiscordMeterSample takeSample() => meter.sample(
      memoryBytes: memoryBytes, storageBytes: _settingsBytes + attachmentBytes);

  /// What the bot costs, for the app: totals since the server started,
  /// the last window's rates and the last ten minutes of samples.
  Map<String, dynamic> metricsJson() {
    final samples = meter.samples;
    final last = samples.lastOrNull;
    double rounded(double v) => (v * 10000).roundToDouble() / 10000;
    return {
      'cores': Platform.numberOfProcessors,
      'sinceMs': meter.sinceMs,
      'everyMs': kDiscordMeterEvery.inMilliseconds,
      'cpuMs': meter.cpuMicros ~/ 1000,
      'cpuPercent': rounded(last?.cpuPercent ?? 0),
      'memoryBytes': memoryBytes,
      'settingsBytes': _settingsBytes,
      'attachmentBytes': attachmentBytes,
      'diskWrittenBytes': meter.diskWrittenBytes,
      'diskWritePerSecond': last?.diskWritePerSecond ?? 0,
      'netInBytes': meter.netInBytes,
      'netOutBytes': meter.netOutBytes,
      'netInPerSecond': last?.netInPerSecond ?? 0,
      'netOutPerSecond': last?.netOutPerSecond ?? 0,
      'history': {
        'cpu': [for (final s in samples) rounded(s.cpuPercent)],
        'memory': [for (final s in samples) s.memoryBytes],
        'diskWrite': [for (final s in samples) s.diskWritePerSecond],
        'netIn': [for (final s in samples) s.netInPerSecond],
        'netOut': [for (final s in samples) s.netOutPerSecond],
      },
    };
  }

  void _restart() {
    _generation++;
    final socket = _socket;
    _socket = null;
    if (socket != null) unawaited(socket.close(1000));
    _guilds.clear();
    _channels.clear();
    _forums.clear();
    _textChannels.clear();
    _staff.clear();
    _spamMemory.clear();
    if (!_shouldRun) {
      status = 'off';
      statusReason = null;
      return;
    }
    unawaited(_run(_generation));
  }

  Future<void> _run(int generation) async {
    var backoff = const Duration(seconds: 2);
    while (generation == _generation && _shouldRun) {
      status = 'connecting';
      final began = DateTime.now();
      final fatal = await _session(generation);
      if (generation != _generation) return;
      if (fatal != null) {
        status = 'error';
        statusReason = fatal;
        _note(DiscordLogEntry(
            'error',
            switch (fatal) {
              'bad_token' => 'Discord refused the token. Link the bot again.',
              'intents' => 'Message Content Intent is off for this bot.',
              _ => 'Discord closed the connection for good.',
            }));
        return;
      }
      if (DateTime.now().difference(began) > const Duration(minutes: 2)) {
        backoff = const Duration(seconds: 2);
      }
      await Future<void>.delayed(backoff);
      backoff = Duration(seconds: min(backoff.inSeconds * 2, 60));
    }
  }

  /// One gateway connection, from hello to close. Returns why the bot
  /// should give up, or null to reconnect.
  Future<String?> _session(int generation) async {
    final token = _token!;
    final WebSocket ws;
    try {
      ws =
          await WebSocket.connect(_gateway, headers: {'User-Agent': _userAgent})
              .timeout(const Duration(seconds: 20));
    } catch (e) {
      status = 'error';
      statusReason = 'network';
      return null;
    }
    if (generation != _generation) {
      unawaited(ws.close(1000));
      return null;
    }
    _socket = ws;
    int? seq;
    var acked = true;
    Timer? beat;
    void send(Map<String, dynamic> payload) {
      if (ws.readyState != WebSocket.open) return;
      final text = jsonEncode(payload);
      meter.netOutBytes +=
          discordWsFrameBytes(discordUtf8Length(text), masked: true);
      ws.add(text);
    }

    void heartbeat() {
      if (!acked) {
        unawaited(ws.close(4000));
        return;
      }
      acked = false;
      send({'op': 1, 'd': seq});
    }

    final done = Completer<void>();
    ws.listen(
      (raw) {
        meter.netInBytes += discordWsFrameBytes(
            raw is String ? discordUtf8Length(raw) : (raw as List).length,
            masked: false);
        if (raw is! String) return;
        final Map<String, dynamic> payload;
        try {
          payload = jsonDecode(raw) as Map<String, dynamic>;
        } catch (_) {
          return;
        }
        final d = payload['d'];
        switch (payload['op']) {
          case 10:
            final every =
                Duration(milliseconds: (d as Map)['heartbeat_interval'] as int);
            beat = Timer(every * Random().nextDouble(), () {
              heartbeat();
              beat = Timer.periodic(every, (_) => heartbeat());
            });
            send({
              'op': 2,
              'd': {
                'token': token,
                'intents': kDiscordIntents,
                'properties': {
                  'os': Platform.operatingSystem,
                  'browser': 'luma',
                  'device': 'luma',
                },
              },
            });
          case 1:
            send({'op': 1, 'd': seq});
          case 11:
            acked = true;
          case 7 || 9:
            unawaited(ws.close(4000));
          case 0:
            seq = payload['s'] as int? ?? seq;
            if (generation == _generation) {
              unawaited(_dispatch(payload['t'] as String?, d, token));
            }
        }
      },
      onDone: () {
        beat?.cancel();
        if (!done.isCompleted) done.complete();
      },
      onError: (_) {
        beat?.cancel();
        if (!done.isCompleted) done.complete();
      },
      cancelOnError: true,
    );
    await done.future;
    if (identical(_socket, ws)) _socket = null;
    return switch (ws.closeCode) {
      4004 => 'bad_token',
      4013 || 4014 => 'intents',
      4010 || 4011 || 4012 => 'other',
      _ => null,
    };
  }

  /// Handles one gateway event as if it had just come in. The gateway
  /// calls this; tests feed it events directly.
  Future<void> handleGatewayEvent(String type, Map d) => meter.run(() async {
        final token = _token;
        if (token != null) await _dispatch(type, d, token);
      });

  Future<void> _dispatch(String? type, Object? d, String token) async {
    if (d is! Map) return;
    switch (type) {
      case 'READY':
        final user = d['user'];
        if (user is Map && user['id'] is String) {
          _identity = DiscordIdentity(user['id'] as String,
              user['username'] as String? ?? 'bot', user['avatar'] as String?);
        }
        status = 'online';
        statusReason = null;
        _note(DiscordLogEntry('info', 'Connected to Discord.'));
        final app = d['application'];
        if (app is Map && app['id'] is String) {
          await _registerCommands(app['id'] as String, token);
        }
      case 'INTERACTION_CREATE':
        try {
          await _onInteraction(d, token);
        } catch (e) {
          _note(DiscordLogEntry('error', 'Handling a command failed: $e'));
        }
      case 'GUILD_CREATE':
        final id = d['id'];
        if (id is! String) return;
        _guilds[id] = d['name'] as String? ?? id;
        _seeStaff(d, id);
        for (final c in d['channels'] as List? ?? const []) {
          if (c is Map && c['id'] is String) {
            _channels[c['id'] as String] = c['name'] as String? ?? '';
            _seeForum(c, id);
            _seeTextChannel(c, id);
          }
        }
        if (honeypots.any((h) => _channels.containsKey(h.channelId))) {
          await _refreshNotices();
        }
      case 'GUILD_DELETE':
        if (d['unavailable'] != true) {
          _guilds.remove(d['id']);
          _forums.removeWhere((_, f) => f.guildId == d['id']);
          _textChannels.removeWhere((_, c) => c.guildId == d['id']);
          _staff.remove(d['id']);
        }
      case 'GUILD_UPDATE':
        if (d['id'] is String) _seeStaff(d, d['id'] as String);
      case 'GUILD_ROLE_CREATE' || 'GUILD_ROLE_UPDATE':
        _staff[d['guild_id']]?.seeRole(d['role']);
      case 'GUILD_ROLE_DELETE':
        _staff[d['guild_id']]?.forgetRole(d['role_id']);
      case 'CHANNEL_CREATE' || 'CHANNEL_UPDATE':
        if (d['id'] is String && d['name'] is String) {
          _channels[d['id'] as String] = d['name'] as String;
          if (d['guild_id'] is String) {
            _seeForum(d, d['guild_id'] as String);
            _seeTextChannel(d, d['guild_id'] as String);
          }
        }
      case 'CHANNEL_DELETE':
        _forums.remove(d['id']);
        _textChannels.remove(d['id']);
      case 'MESSAGE_DELETE':
        _noticeDeleted(d['id']);
      case 'THREAD_CREATE':
        try {
          await _onThreadCreate(d, token);
        } catch (e) {
          _note(DiscordLogEntry('error', 'Handling a forum post failed: $e'));
        }
      case 'MESSAGE_CREATE':
        try {
          await _onMessage(d, token);
        } catch (e) {
          _note(DiscordLogEntry('error', 'Handling a message failed: $e'));
        }
    }
  }

  Future<void> _onMessage(Map d, String token) async {
    final guildId = d['guild_id'];
    final author = d['author'];
    if (guildId is! String || author is! Map) return;
    if (author['bot'] == true || d['webhook_id'] != null) return;
    if (await _springHoneypot(d, token)) return;
    final channelId = d['channel_id'] as String? ?? '';
    final messageId = d['id'] as String? ?? '';
    final userId = author['id'] as String? ?? '';
    final now = DateTime.now();
    final content = d['content'] as String? ?? '';
    final checksSpam = spamOn && spam.any((r) => r.enabled);
    final recent = checksSpam
        ? _spamMemory.record(
            '$guildId:$userId', content, now.millisecondsSinceEpoch)
        : const <DiscordSeen>[];
    DiscordAction? decide(List<DiscordAutomodPreset> presets) =>
        decideDiscordAction(
          content,
          automod: automodOn ? automod : const [],
          presets: presets,
          replies: repliesOn ? replies : const [],
          spam: checksSpam ? spam : const [],
          recent: recent,
          nowMs: now.millisecondsSinceEpoch,
          replyReady: (rule) {
            final until = _replyCooldown['${rule.id}:$channelId'];
            return until == null || now.isAfter(until);
          },
        );
    final where = (
      guild: _guilds[guildId] ?? '',
      channel: _channels[channelId] ?? '',
      user: author['username'] as String? ?? '',
    );
    void note(String kind, String detail) => _note(DiscordLogEntry(kind, detail,
        guild: where.guild, channel: where.channel, user: where.user));
    void fail(String what, DiscordRestResult r) =>
        note('error', '$what: ${r.describe()}');

    final active = automodOn ? presets : const <DiscordAutomodPreset>[];
    var action = decide(active);
    if (action case DiscordPresetRemove(:final preset, :final word)
        when preset.model.isNotEmpty) {
      final targeted = await _swearsAtSomeone(
          preset.model,
          d,
          token,
          (why) =>
              note('error', 'Could not check a message, so it stays: $why'));
      if (targeted != true) {
        if (targeted == false) note('automod_kept', word);
        action = decide([
          for (final p in active)
            if (p.kind != preset.kind) p
        ]);
      }
    }
    if (action is! DiscordRemove &&
        action is! DiscordPresetRemove &&
        action is! DiscordSpamRemove) {
      await _onThreadMessage(d);
    }
    if (action == null) return;

    Future<void> removeForWord(
        String word, String warn, int timeoutMinutes) async {
      final removed = await rest(
          token, 'DELETE', '/channels/$channelId/messages/$messageId',
          reason: 'luma automod');
      if (!removed.ok) return fail('Could not remove a message', removed);
      note('automod', word);
      var timedOutFor = 0;
      if (timeoutMinutes > 0) {
        final until = now.toUtc().add(Duration(minutes: timeoutMinutes));
        final timedOut = await rest(
            token, 'PATCH', '/guilds/$guildId/members/$userId',
            body: {'communication_disabled_until': until.toIso8601String()},
            reason: 'luma automod');
        if (timedOut.ok) {
          timedOutFor = timeoutMinutes;
        } else {
          fail('Could not time out the author', timedOut);
        }
      }
      await _tellAuthor(
          token: token,
          guildId: guildId,
          channelId: channelId,
          userId: userId,
          warn: warn,
          timeoutMinutes: timedOutFor,
          fail: fail);
    }

    switch (action) {
      case DiscordRemove(:final rule, :final word):
        await removeForWord(word, rule.warn, rule.timeoutMinutes);
      case DiscordPresetRemove(:final preset, :final word):
        await removeForWord(word, preset.warn, preset.timeoutMinutes);
      case DiscordSpamRemove(:final rule, :final reason):
        final removed = await rest(
            token, 'DELETE', '/channels/$channelId/messages/$messageId',
            reason: 'luma spam filter');
        if (!removed.ok) return fail('Could not remove a message', removed);
        _note(DiscordLogEntry('spam', reason,
            guild: where.guild, channel: where.channel, user: where.user));
        final key = '${rule.id}:$guildId:$userId';
        final quietUntil = _spamCooldown[key];
        if (quietUntil != null && now.isBefore(quietUntil)) return;
        _spamCooldown
          ..removeWhere((_, until) => now.isAfter(until))
          ..[key] = now.add(kDiscordSpamCooldown);
        if (rule.warn.isNotEmpty) {
          final warned =
              await rest(token, 'POST', '/channels/$channelId/messages', body: {
            'content': '<@$userId> ${rule.warn}',
            'allowed_mentions': {
              'parse': <String>[],
              'users': [userId],
            },
          });
          if (!warned.ok) fail('Could not post the warning', warned);
        }
        if (rule.timeoutMinutes > 0) {
          final until = now.toUtc().add(Duration(minutes: rule.timeoutMinutes));
          final timedOut = await rest(
              token, 'PATCH', '/guilds/$guildId/members/$userId',
              body: {'communication_disabled_until': until.toIso8601String()},
              reason: 'luma spam filter');
          if (!timedOut.ok) fail('Could not time out the author', timedOut);
        }
      case DiscordAnswer(:final rule, :final trigger):
        _replyCooldown['${rule.id}:$channelId'] =
            now.add(kDiscordReplyCooldown);
        final sent =
            await rest(token, 'POST', '/channels/$channelId/messages', body: {
          'content': rule.reply,
          'message_reference': {
            'message_id': messageId,
            'fail_if_not_exists': false,
          },
          'allowed_mentions': {'parse': <String>[], 'replied_user': true},
        });
        if (!sent.ok) return fail('Could not send a reply', sent);
        _note(DiscordLogEntry('reply', trigger,
            guild: where.guild, channel: where.channel, user: where.user));
    }
  }

  /// Creates or updates the bot's slash commands. Posting a command with a
  /// name that already exists overwrites it, so this is safe on every
  /// connect.
  Future<void> _registerCommands(String appId, String token) async {
    final r = await rest(token, 'POST', '/applications/$appId/commands', body: {
      'name': 'mentiontask',
      'type': 1,
      'description': 'Show a Team Clipboard entry by its number',
      'options': [
        {
          'type': 4,
          'name': 'id',
          'description': 'The entry number, like 12 for #12',
          'required': true,
          'min_value': 1,
        },
      ],
    });
    if (!r.ok) {
      _note(DiscordLogEntry(
          'error', 'Could not register /mentiontask: ${r.describe()}'));
    }
  }

  Future<void> _onInteraction(Map d, String token) async {
    if (await _onNoticeButton(d, token)) return;
    final id = d['id'], interactionToken = d['token'];
    final data = d['data'];
    if (id is! String || interactionToken is! String || data is! Map) return;
    if (d['type'] != 2 || data['name'] != 'mentiontask') return;
    int? number;
    for (final o in data['options'] as List? ?? const []) {
      if (o is Map && o['name'] == 'id' && o['value'] is int) {
        number = o['value'] as int;
      }
    }
    final entry = number == null ? null : board?.entryByNumber(number);
    if (entry != null) {
      final acknowledged = await rest(
          token, 'POST', '/interactions/$id/$interactionToken/callback',
          body: {'type': 5});
      if (!acknowledged.ok) {
        _note(DiscordLogEntry('error',
            'Could not acknowledge /mentiontask: ${acknowledged.describe()}'));
        return;
      }
      final appId = d['application_id'];
      if (appId is! String) return;
      final embed = discordEntryEmbed(entry, board!);
      final batches = <List<DiscordUpload>>[[]];
      final unavailable = <String>[];
      final limit = d['attachment_size_limit'] as int? ?? 10 * 1024 * 1024;
      var batchBytes = 0;
      for (final file in entry.files) {
        Uint8List? bytes;
        if (file.sizeBytes <= limit) {
          try {
            bytes = await board!.readFile(file.id);
          } on FileSystemException {
            bytes = null;
          }
        }
        if (bytes == null || bytes.length > limit) {
          unavailable.add(file.name);
          continue;
        }
        if (batches.last.length == 10 ||
            batchBytes + bytes.length > 20 * 1024 * 1024) {
          batches.add([]);
          batchBytes = 0;
        }
        final index = batches.last.length;
        final safeName = file.name.replaceAll(RegExp(r'[^a-zA-Z0-9_.-]'), '_');
        batches.last.add(DiscordUpload('${index}_$safeName', bytes));
        batchBytes += bytes.length;
      }
      for (var i = 0; i < batches.length; i++) {
        final files = batches[i];
        final data = <String, dynamic>{
          if (i == 0) 'embeds': [embed],
          if (i > 0) 'content': 'More files for #${entry.number}',
          'allowed_mentions': {'parse': <String>[]},
          'attachments': [
            for (var j = 0; j < files.length; j++)
              {'id': j, 'filename': files[j].name},
          ],
        };
        final pngs = files.where((f) => f.name.toLowerCase().endsWith('.png'));
        if (pngs.isNotEmpty) {
          final images = [
            for (final png in pngs)
              {
                'image': {'url': 'attachment://${png.name}'}
              },
          ];
          if (i == 0) {
            embed['image'] = images.first['image'];
            data['embeds'] = [embed, ...images.skip(1)];
          } else {
            data['embeds'] = images;
          }
        }
        if (i == 0 && unavailable.isNotEmpty) {
          final names = unavailable.join(', ');
          data['content'] = 'Could not attach ${unavailable.length} file(s) '
              '(missing or over Discord’s upload limit): '
              '${names.length > 1700 ? '${names.substring(0, 1699)}…' : names}';
        }
        final result = await rest(token, i == 0 ? 'PATCH' : 'POST',
            '/webhooks/$appId/$interactionToken${i == 0 ? '/messages/@original' : ''}',
            body: files.isEmpty ? data : DiscordMultipart(data, files));
        if (!result.ok) {
          _note(DiscordLogEntry('error',
              'Could not send /mentiontask files: ${result.describe()}'));
          await rest(token, 'POST', '/webhooks/$appId/$interactionToken',
              body: {
                'content':
                    'Could not send the details or files for #${entry.number}. '
                        'Please try /mentiontask again.',
                'allowed_mentions': {'parse': <String>[]},
              });
          break;
        }
      }
      return;
    }
    final reply = {
      'content': 'There is no task #${number ?? '?'} on the board.',
      'flags': 64,
    };
    final r = await rest(
        token, 'POST', '/interactions/$id/$interactionToken/callback',
        body: {'type': 4, 'data': reply});
    if (!r.ok) {
      _note(DiscordLogEntry(
          'error', 'Could not answer /mentiontask: ${r.describe()}'));
    }
  }

  static Future<DiscordIdentity> _restWhoAmI(String token) async {
    final r = await _rest(token, 'GET', '/users/@me');
    if (r.status == 401) {
      throw const DiscordTokenRejected('Discord did not accept that token.');
    }
    final body = r.body;
    if (!r.ok || body is! Map || body['id'] is! String) {
      throw DiscordTokenRejected('Could not reach Discord (${r.describe()}).');
    }
    if (body['bot'] != true) {
      throw const DiscordTokenRejected(
          'That is not a bot token. Copy it from the Bot page.');
    }
    return DiscordIdentity(body['id'] as String,
        body['username'] as String? ?? 'bot', body['avatar'] as String?);
  }

  /// One REST call, retried once if Discord asks us to slow down.
  static Future<DiscordRestResult> _rest(
      String token, String method, String path,
      {Object? body, String? reason}) async {
    final meter = _currentMeter;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15)
      ..autoUncompress = false;
    try {
      for (var attempt = 0;; attempt++) {
        final uri = Uri.parse('$_api$path');
        final request = await client.openUrl(method, uri);
        request.headers
          ..set('Authorization', 'Bot $token')
          ..set('User-Agent', _userAgent);
        if (reason != null) {
          request.headers
              .set('X-Audit-Log-Reason', Uri.encodeComponent(reason));
        }
        final payload = body == null
            ? null
            : body is DiscordMultipart
                ? body.encode()
                : utf8.encode(jsonEncode(body));
        if (payload != null) {
          request.headers.contentType = body is DiscordMultipart
              ? ContentType('multipart', 'form-data',
                  parameters: {'boundary': body.boundary})
              : ContentType.json;
          request.add(payload);
        }
        meter?.netOutBytes += discordUtf8Length(
                '$method $uri HTTP/1.1\r\n${request.headers}\r\n') +
            (payload?.length ?? 0);
        final response =
            await request.close().timeout(const Duration(seconds: 20));
        final wire = (await response.fold(BytesBuilder(copy: false),
                (BytesBuilder b, List<int> chunk) => b..add(chunk)))
            .takeBytes();
        meter?.netInBytes += discordUtf8Length(
                'HTTP/1.1 ${response.statusCode} ${response.reasonPhrase}\r\n'
                '${response.headers}\r\n') +
            wire.length;
        final gzipped =
            response.headers.value('content-encoding')?.toLowerCase() == 'gzip';
        final text = utf8.decode(gzipped ? gzip.decode(wire) : wire);
        Object? decoded;
        try {
          decoded = text.isEmpty ? null : jsonDecode(text);
        } catch (_) {}
        if (response.statusCode == 429 && attempt == 0) {
          final wait = decoded is Map ? decoded['retry_after'] : null;
          final seconds = wait is num ? wait.toDouble().clamp(0.5, 10) : 2.0;
          await Future<void>.delayed(
              Duration(milliseconds: (seconds * 1000).round()));
          continue;
        }
        return DiscordRestResult(response.statusCode, decoded);
      }
    } catch (e) {
      return DiscordRestResult(0, null, e.toString());
    } finally {
      client.close();
    }
  }

  /// Only Discord's own CDN, over HTTPS: the URL comes from a message, so
  /// the server never fetches anything else on its say-so.
  static Future<Uint8List?> _downloadAttachment(
      String url, int maxBytes) async {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.port != 443 ||
        uri.userInfo.isNotEmpty ||
        !const {'cdn.discordapp.com', 'media.discordapp.net'}
            .contains(uri.host)) {
      return null;
    }
    final meter = _currentMeter;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    var held = 0;
    try {
      final request = await client.getUrl(uri);
      request.followRedirects = false;
      request.headers.set('User-Agent', _userAgent);
      meter?.netOutBytes +=
          discordUtf8Length('GET $uri HTTP/1.1\r\n${request.headers}\r\n');
      final response =
          await request.close().timeout(const Duration(seconds: 30));
      meter?.netInBytes += discordUtf8Length(
          'HTTP/1.1 ${response.statusCode} ${response.reasonPhrase}\r\n'
          '${response.headers}\r\n');
      if (response.statusCode != 200) return null;
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(const Duration(seconds: 60))) {
        bytes.add(chunk);
        held += chunk.length;
        meter?.netInBytes += chunk.length;
        meter?.inFlightBytes += chunk.length;
        if (bytes.length > maxBytes) return null;
      }
      return bytes.takeBytes();
    } catch (_) {
      return null;
    } finally {
      meter?.inFlightBytes -= held;
      client.close(force: true);
    }
  }
}

/// The embed /mentiontask posts for [entry]. Names only, never emails:
/// the embed is public to the whole Discord server.
Map<String, dynamic> discordEntryEmbed(
    TeamBoardEntry entry, TeamBoardStore board) {
  String clip(String text, int max) =>
      text.length > max ? '${text.substring(0, max - 1)}…' : text;
  String who(String userId) {
    final discordName =
        userId == entry.authorId ? entry.discord?.authorName ?? '' : '';
    return clip(
        board.nameOf(userId) ??
            (discordName.isEmpty ? 'a team member' : discordName),
        128);
  }

  final bug = entry.kind == 'bug';
  final stage = switch (entry.stage) {
    'idea' => bug ? 'Open' : 'Idea',
    'claimed' => 'Claimed',
    'done' => 'Done',
    _ => bug ? 'Fixed' : 'Added',
  };
  final parent = entry.parentId == null ? null : board.entry(entry.parentId!);
  final children = board.childrenOf(entry.id);
  final fileNames = [
    ...entry.files.map((f) => f.name),
    for (final file
        in entry.discord?.attachments ?? const <TeamBoardDiscordAttachment>[])
      '[${file.name}](${file.messageUrl}) (original Discord post)',
  ];
  return {
    'title': clip('#${entry.number} ${entry.title}', 256),
    'description': entry.brief.trim().isEmpty
        ? 'No description added.'
        : clip(entry.brief.trim(), 4096),
    if (entry.discord?.url case final url?) 'url': url,
    'color': switch (entry.kind) {
      'bug' => 0xE5484D,
      'model' => 0x8E4EC6,
      _ => 0x3E8ED0,
    },
    'fields': [
      {
        'name': 'Kind',
        'value': '${entry.kind[0].toUpperCase()}${entry.kind.substring(1)}',
        'inline': true,
      },
      {
        'name': 'Stage',
        'value': entry.closed ? '$stage (closed)' : stage,
        'inline': true,
      },
      if (entry.claimedById != null)
        {
          'name': 'Claimed by',
          'value': who(entry.claimedById!),
          'inline': true
        },
      if (parent != null)
        {
          'name': 'Part of',
          'value': clip('#${parent.number} ${parent.title}', 150),
        },
      {
        'name': 'Files (${fileNames.length})',
        'value': fileNames.isEmpty
            ? 'No files attached.'
            : clip(fileNames.join('\n'), 600),
      },
      {
        'name': 'Subentries (${children.length})',
        'value': children.isEmpty
            ? 'No subentries.'
            : clip(
                children
                    .map((e) => '#${e.number} ${e.title} '
                        '(${e.closed ? 'closed' : e.stage})')
                    .join('\n'),
                600),
      },
    ],
    'footer': {'text': 'Filed by ${who(entry.authorId)} · Team Clipboard'},
    'timestamp':
        DateTime.fromMillisecondsSinceEpoch(entry.createdAtMs, isUtc: true)
            .toIso8601String(),
  };
}

class DiscordUpload {
  DiscordUpload(this.name, this.bytes);
  final String name;
  final Uint8List bytes;
}

class DiscordMultipart {
  DiscordMultipart(this.data, this.files);
  final Map<String, dynamic> data;
  final List<DiscordUpload> files;
  final String boundary = 'luma_${base64UrlEncode(randomBytes(18))}';

  Uint8List encode() {
    final buffer = BytesBuilder(copy: false);
    void text(String value) => buffer.add(utf8.encode(value));
    text('--$boundary\r\n'
        'Content-Disposition: form-data; name="payload_json"\r\n'
        'Content-Type: application/json\r\n\r\n${jsonEncode(data)}\r\n');
    for (var i = 0; i < files.length; i++) {
      final file = files[i];
      text('--$boundary\r\n'
          'Content-Disposition: form-data; name="files[$i]"; '
          'filename="${file.name}"\r\n'
          'Content-Type: application/octet-stream\r\n\r\n');
      buffer.add(file.bytes);
      text('\r\n');
    }
    text('--$boundary--\r\n');
    return buffer.takeBytes();
  }
}

class DiscordRestResult {
  DiscordRestResult(this.status, this.body, [this.failure]);
  final int status;
  final Object? body;
  final String? failure;

  bool get ok => status >= 200 && status < 300;

  String describe() {
    if (failure != null) return failure!;
    final b = body;
    if (b is Map && b['code'] == 50013) {
      return 'the bot is missing a permission in that channel';
    }
    if (b is Map && b['message'] is String) return '${b['message']} ($status)';
    return 'HTTP $status';
  }
}
