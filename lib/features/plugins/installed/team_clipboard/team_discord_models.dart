import 'team_clipboard_models.dart';

/// The team's Discord bot as the server reports it. The bot itself runs on
/// the luma server; the app only shows and edits its settings. The token is
/// never sent back, so nothing here holds it.
class TeamDiscordState {
  const TeamDiscordState({
    required this.canManage,
    this.canLink = false,
    this.canPickModel = false,
    this.modelReady = false,
    required this.linked,
    required this.enabled,
    this.automodOn = false,
    this.repliesOn = false,
    this.forumsOn = false,
    this.spamOn = false,
    this.honeypotOn = false,
    this.announceOn = false,
    this.scheduleOn = false,
    required this.status,
    this.statusReason,
    this.botName,
    this.botAvatarUrl,
    this.inviteUrl,
    this.guilds = const [],
    this.automod = const [],
    this.presets = const [],
    this.replies = const [],
    this.trackers = const [],
    this.spam = const [],
    this.honeypots = const [],
    this.announcers = const [],
    this.schedules = const [],
    this.channels = const [],
    this.forums = const [],
    this.log = const [],
    this.metrics,
  });

  /// May switch the bot and its plugins and change their rules.
  final bool canManage;

  /// May link, replace or unlink the bot's token.
  final bool canLink;

  /// May pick the decision model behind the swear filter: leads only.
  final bool canPickModel;

  /// Whether the server has a key to ask a decision model with.
  final bool modelReady;
  final bool linked;
  final bool enabled;

  /// Whether each plugin is switched on as a whole.
  final bool automodOn;
  final bool repliesOn;
  final bool forumsOn;
  final bool spamOn;
  final bool honeypotOn;
  final bool announceOn;
  final bool scheduleOn;
  final TeamDiscordStatus status;

  /// Why the bot is in [TeamDiscordStatus.error]: `bad_token`, `intents`,
  /// `network` or `other`.
  final String? statusReason;
  final String? botName;
  final String? botAvatarUrl;

  /// Adds the bot to a Discord server with the permissions its rules need.
  final String? inviteUrl;
  final List<String> guilds;
  final List<TeamAutomodRule> automod;

  /// Automod's ready-made filters. Empty from a server that has none yet.
  final List<TeamAutomodPreset> presets;
  final List<TeamReplyRule> replies;
  final List<TeamForumTracker> trackers;
  final List<TeamSpamRule> spam;
  final List<TeamHoneypot> honeypots;
  final List<TeamAnnouncer> announcers;
  final List<TeamSchedule> schedules;

  /// The text channels the bot can post in right now. Empty while it is
  /// offline.
  final List<TeamDiscordChannel> channels;

  /// The forum channels the bot can see right now. Empty while it is
  /// offline.
  final List<TeamDiscordForum> forums;
  final List<TeamDiscordLogEntry> log;

  /// What the bot itself costs the server. Null from a server that
  /// doesn't measure it yet.
  final TeamDiscordMetrics? metrics;

  factory TeamDiscordState.fromJson(Map<String, dynamic> json) =>
      TeamDiscordState(
        canManage: json['canManage'] == true,
        canLink: (json['canLink'] ?? json['canManage']) == true,
        canPickModel: json['canPickModel'] == true,
        modelReady: json['modelReady'] == true,
        linked: json['linked'] == true,
        enabled: json['enabled'] != false,
        automodOn: json['automodOn'] == true,
        repliesOn: json['repliesOn'] == true,
        forumsOn: json['forumsOn'] == true,
        spamOn: json['spamOn'] == true,
        honeypotOn: json['honeypotOn'] == true,
        announceOn: json['announceOn'] == true,
        scheduleOn: json['scheduleOn'] == true,
        status:
            TeamDiscordStatus.values.asNameMap()[json['status']] ??
            TeamDiscordStatus.off,
        statusReason: json['statusReason'] as String?,
        botName: (json['bot'] as Map?)?['name'] as String?,
        botAvatarUrl: (json['bot'] as Map?)?['avatarUrl'] as String?,
        inviteUrl: json['inviteUrl'] as String?,
        guilds: [
          for (final g in json['guilds'] as List? ?? const [])
            (g as Map)['name'] as String? ?? '',
        ],
        automod: [
          for (final r in json['automod'] as List? ?? const [])
            TeamAutomodRule.fromJson(r as Map<String, dynamic>),
        ],
        presets: [
          for (final r in json['presets'] as List? ?? const [])
            ?TeamAutomodPreset.tryParse(r as Map<String, dynamic>),
        ],
        replies: [
          for (final r in json['replies'] as List? ?? const [])
            TeamReplyRule.fromJson(r as Map<String, dynamic>),
        ],
        trackers: [
          for (final r in json['trackers'] as List? ?? const [])
            TeamForumTracker.fromJson(r as Map<String, dynamic>),
        ],
        spam: [
          for (final r in json['spam'] as List? ?? const [])
            TeamSpamRule.fromJson(r as Map<String, dynamic>),
        ],
        honeypots: [
          for (final r in json['honeypots'] as List? ?? const [])
            TeamHoneypot.fromJson(r as Map<String, dynamic>),
        ],
        announcers: [
          for (final r in json['announcers'] as List? ?? const [])
            TeamAnnouncer.fromJson(r as Map<String, dynamic>),
        ],
        schedules: [
          for (final r in json['schedules'] as List? ?? const [])
            TeamSchedule.fromJson(r as Map<String, dynamic>),
        ],
        channels: [
          for (final c in json['channels'] as List? ?? const [])
            TeamDiscordChannel.fromJson(c as Map<String, dynamic>),
        ],
        forums: [
          for (final f in json['forums'] as List? ?? const [])
            TeamDiscordForum.fromJson(f as Map<String, dynamic>),
        ],
        log: [
          for (final e in json['log'] as List? ?? const [])
            TeamDiscordLogEntry.fromJson(e as Map<String, dynamic>),
        ],
        metrics: json['metrics'] is Map<String, dynamic>
            ? TeamDiscordMetrics.fromJson(
                json['metrics'] as Map<String, dynamic>,
              )
            : null,
      );
}

/// The bot's own CPU, memory, disk and internet use, as the server meters
/// it. The bot shares the server's process, so the server counts only the
/// work done for the bot, not the process as a whole.
class TeamDiscordMetrics {
  const TeamDiscordMetrics({
    this.cores = 1,
    this.sinceMs = 0,
    this.everyMs = 10000,
    this.cpuMs = 0,
    this.cpuPercent = 0,
    this.memoryBytes = 0,
    this.settingsBytes = 0,
    this.attachmentBytes = 0,
    this.diskWrittenBytes = 0,
    this.diskWritePerSecond = 0,
    this.netInBytes = 0,
    this.netOutBytes = 0,
    this.netInPerSecond = 0,
    this.netOutPerSecond = 0,
    this.cpuHistory = const [],
    this.memoryHistory = const [],
    this.diskWriteHistory = const [],
    this.netInHistory = const [],
    this.netOutHistory = const [],
  });

  /// The server's CPU cores; [cpuPercent] is a share of all of them.
  final int cores;

  /// When the server started counting; the totals run from here.
  final int sinceMs;

  /// How far apart the history's samples are.
  final int everyMs;
  final int cpuMs;
  final double cpuPercent;

  /// An estimate of what the bot holds in memory.
  final int memoryBytes;
  final int settingsBytes;

  /// The attachments the bot copied from Discord onto the board.
  final int attachmentBytes;
  final int diskWrittenBytes;
  final int diskWritePerSecond;
  final int netInBytes;
  final int netOutBytes;
  final int netInPerSecond;
  final int netOutPerSecond;

  final List<double> cpuHistory;
  final List<double> memoryHistory;
  final List<double> diskWriteHistory;
  final List<double> netInHistory;
  final List<double> netOutHistory;

  int get storageBytes => settingsBytes + attachmentBytes;

  factory TeamDiscordMetrics.fromJson(Map<String, dynamic> json) {
    int whole(String key) => (json[key] as num?)?.toInt() ?? 0;
    final history = json['history'] as Map? ?? const {};
    List<double> series(String key) => [
      for (final v in history[key] as List? ?? const [])
        if (v is num) v.toDouble(),
    ];
    return TeamDiscordMetrics(
      cores: whole('cores').clamp(1, 1 << 16),
      sinceMs: whole('sinceMs'),
      everyMs: whole('everyMs') > 0 ? whole('everyMs') : 10000,
      cpuMs: whole('cpuMs'),
      cpuPercent: (json['cpuPercent'] as num?)?.toDouble() ?? 0,
      memoryBytes: whole('memoryBytes'),
      settingsBytes: whole('settingsBytes'),
      attachmentBytes: whole('attachmentBytes'),
      diskWrittenBytes: whole('diskWrittenBytes'),
      diskWritePerSecond: whole('diskWritePerSecond'),
      netInBytes: whole('netInBytes'),
      netOutBytes: whole('netOutBytes'),
      netInPerSecond: whole('netInPerSecond'),
      netOutPerSecond: whole('netOutPerSecond'),
      cpuHistory: series('cpu'),
      memoryHistory: series('memory'),
      diskWriteHistory: series('diskWrite'),
      netInHistory: series('netIn'),
      netOutHistory: series('netOut'),
    );
  }
}

enum TeamDiscordStatus { off, connecting, online, error }

/// Removes messages that use any of [words].
class TeamAutomodRule {
  const TeamAutomodRule({
    this.id,
    required this.words,
    this.wholeWord = true,
    this.warn = '',
    this.timeoutMinutes = 0,
    this.enabled = true,
  });

  /// Null until the server has saved it.
  final String? id;
  final List<String> words;
  final bool wholeWord;
  final String warn;
  final int timeoutMinutes;
  final bool enabled;

  factory TeamAutomodRule.fromJson(Map<String, dynamic> json) =>
      TeamAutomodRule(
        id: json['id'] as String?,
        words: [for (final w in json['words'] as List? ?? const []) '$w'],
        wholeWord: json['wholeWord'] != false,
        warn: json['warn'] as String? ?? '',
        timeoutMinutes: json['timeoutMinutes'] as int? ?? 0,
        enabled: json['enabled'] != false,
      );

  Map<String, dynamic> toJson() => {
    'id': ?id,
    'words': words,
    'wholeWord': wholeWord,
    'warn': warn,
    'timeoutMinutes': timeoutMinutes,
    'enabled': enabled,
  };

  TeamAutomodRule copyWith({bool? enabled}) => TeamAutomodRule(
    id: id,
    words: words,
    wholeWord: wholeWord,
    warn: warn,
    timeoutMinutes: timeoutMinutes,
    enabled: enabled ?? this.enabled,
  );
}

enum TeamPresetKind { slurs, swears }

/// One of automod's ready-made filters. The word lists live on the server.
class TeamAutomodPreset {
  const TeamAutomodPreset({
    required this.kind,
    this.enabled = false,
    this.warn = '',
    this.timeoutMinutes = 0,
    this.model = '',
  });

  final TeamPresetKind kind;
  final bool enabled;
  final String warn;
  final int timeoutMinutes;

  /// The decision model that has to call a message aimed at someone before
  /// it goes. Empty to remove every match; only used on
  /// [TeamPresetKind.swears].
  final String model;

  /// Null for a filter this version of the app doesn't know.
  static TeamAutomodPreset? tryParse(Map<String, dynamic> json) {
    final kind = TeamPresetKind.values.asNameMap()[json['kind']];
    if (kind == null) return null;
    return TeamAutomodPreset(
      kind: kind,
      enabled: json['enabled'] == true,
      warn: json['warn'] as String? ?? '',
      timeoutMinutes: json['timeoutMinutes'] as int? ?? 0,
      model: json['model'] as String? ?? '',
    );
  }

  /// The server only takes a model from a lead and keeps the current one
  /// when none is sent, so it goes along only [withModel].
  Map<String, dynamic> toJson({required bool withModel}) => {
    'kind': kind.name,
    'enabled': enabled,
    'warn': warn,
    'timeoutMinutes': timeoutMinutes,
    if (withModel && kind == TeamPresetKind.swears) 'model': model,
  };

  TeamAutomodPreset copyWith({
    bool? enabled,
    String? warn,
    int? timeoutMinutes,
    String? model,
  }) => TeamAutomodPreset(
    kind: kind,
    enabled: enabled ?? this.enabled,
    warn: warn ?? this.warn,
    timeoutMinutes: timeoutMinutes ?? this.timeoutMinutes,
    model: model ?? this.model,
  );
}

/// A model that answers yes/no questions, and its price in dollars per
/// million input tokens when known.
class TeamDecisionModel {
  const TeamDecisionModel({
    required this.id,
    required this.name,
    this.inputPerM,
  });

  final String id;
  final String name;
  final double? inputPerM;
}

/// How a reply rule's triggers have to appear in a message.
enum TeamReplyMatch { word, contains, exact }

/// Answers messages that mention any of [triggers] with [reply].
class TeamReplyRule {
  const TeamReplyRule({
    this.id,
    required this.triggers,
    required this.reply,
    this.match = TeamReplyMatch.word,
    this.enabled = true,
  });

  final String? id;
  final List<String> triggers;
  final String reply;
  final TeamReplyMatch match;
  final bool enabled;

  factory TeamReplyRule.fromJson(Map<String, dynamic> json) => TeamReplyRule(
    id: json['id'] as String?,
    triggers: [for (final t in json['triggers'] as List? ?? const []) '$t'],
    reply: json['reply'] as String? ?? '',
    match:
        TeamReplyMatch.values.asNameMap()[json['match']] ?? TeamReplyMatch.word,
    enabled: json['enabled'] != false,
  );

  Map<String, dynamic> toJson() => {
    'id': ?id,
    'triggers': triggers,
    'reply': reply,
    'match': match.name,
    'enabled': enabled,
  };

  TeamReplyRule copyWith({bool? enabled}) => TeamReplyRule(
    id: id,
    triggers: triggers,
    reply: reply,
    match: match,
    enabled: enabled ?? this.enabled,
  );
}

class TeamDiscordTag {
  const TeamDiscordTag(this.id, this.name);

  final String id;
  final String name;

  factory TeamDiscordTag.fromJson(Map<String, dynamic> json) => TeamDiscordTag(
    json['id'] as String? ?? '',
    json['name'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {'id': id, 'name': name};

  @override
  bool operator ==(Object other) => other is TeamDiscordTag && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// A forum channel in the bot's Discord server, with its post tags.
class TeamDiscordForum {
  const TeamDiscordForum({
    required this.id,
    required this.name,
    this.guild = '',
    this.tags = const [],
  });

  final String id;
  final String name;
  final String guild;
  final List<TeamDiscordTag> tags;

  factory TeamDiscordForum.fromJson(Map<String, dynamic> json) =>
      TeamDiscordForum(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '',
        guild: json['guild'] as String? ?? '',
        tags: [
          for (final t in json['tags'] as List? ?? const [])
            TeamDiscordTag.fromJson(t as Map<String, dynamic>),
        ],
      );
}

/// What a tracked forum's posts have to include.
enum TeamForumRequire { none, image, log, either, both }

/// One tracked forum: its new posts go on the board as [kind].
class TeamForumTracker {
  const TeamForumTracker({
    this.id,
    required this.forumId,
    this.forumName = '',
    this.tags = const [],
    this.kind = TeamEntryKind.bug,
    this.require = TeamForumRequire.none,
    this.missingMessage = '',
    this.doneMessage = '',
    this.enabled = true,
  });

  final String? id;
  final String forumId;
  final String forumName;

  /// Only posts with one of these tags; every post when empty.
  final List<TeamDiscordTag> tags;
  final TeamEntryKind kind;
  final TeamForumRequire require;

  /// What the bot answers a post that lacks what [require] asks for.
  final String missingMessage;

  /// What the bot posts when the entry is fixed or closed; `{status}`
  /// stands for which.
  final String doneMessage;
  final bool enabled;

  factory TeamForumTracker.fromJson(Map<String, dynamic> json) =>
      TeamForumTracker(
        id: json['id'] as String?,
        forumId: json['forumId'] as String? ?? '',
        forumName: json['forumName'] as String? ?? '',
        tags: [
          for (final t in json['tags'] as List? ?? const [])
            TeamDiscordTag.fromJson(t as Map<String, dynamic>),
        ],
        kind: TeamEntryKind.parse(json['kind']),
        require:
            TeamForumRequire.values.asNameMap()[json['require']] ??
            TeamForumRequire.none,
        missingMessage: json['missingMessage'] as String? ?? '',
        doneMessage: json['doneMessage'] as String? ?? '',
        enabled: json['enabled'] != false,
      );

  Map<String, dynamic> toJson() => {
    'id': ?id,
    'forumId': forumId,
    'forumName': forumName,
    'tags': [for (final t in tags) t.toJson()],
    'kind': kind.name,
    'require': require.name,
    'missingMessage': missingMessage,
    'doneMessage': doneMessage,
    'enabled': enabled,
  };

  TeamForumTracker copyWith({bool? enabled}) => TeamForumTracker(
    id: id,
    forumId: forumId,
    forumName: forumName,
    tags: tags,
    kind: kind,
    require: require,
    missingMessage: missingMessage,
    doneMessage: doneMessage,
    enabled: enabled ?? this.enabled,
  );
}

/// A text channel the bot can post in.
class TeamDiscordChannel {
  const TeamDiscordChannel({
    required this.id,
    required this.name,
    this.guild = '',
  });

  final String id;
  final String name;
  final String guild;

  factory TeamDiscordChannel.fromJson(Map<String, dynamic> json) =>
      TeamDiscordChannel(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '',
        guild: json['guild'] as String? ?? '',
      );
}

/// What a spam rule looks for.
enum TeamSpamCheck {
  invites,
  links,
  mentions,
  caps,
  flood,
  repeat;

  /// The default, lowest and highest limit, for the checks that take one.
  /// Mirrors `kDiscordSpamLimits` on the server.
  (int, int, int)? get limits => switch (this) {
    mentions => (5, 1, 50),
    caps => (70, 50, 100),
    flood => (5, 2, 30),
    repeat => (3, 2, 10),
    _ => null,
  };
}

/// Removes messages that look like spam, and maybe warns or times out the
/// author.
class TeamSpamRule {
  const TeamSpamRule({
    this.id,
    required this.check,
    this.limit = 0,
    this.allow = const [],
    this.warn = '',
    this.timeoutMinutes = 0,
    this.enabled = true,
  });

  final String? id;
  final TeamSpamCheck check;
  final int limit;

  /// Sites links may go to; links only.
  final List<String> allow;
  final String warn;
  final int timeoutMinutes;
  final bool enabled;

  factory TeamSpamRule.fromJson(Map<String, dynamic> json) {
    final check =
        TeamSpamCheck.values.asNameMap()[json['check']] ?? TeamSpamCheck.flood;
    return TeamSpamRule(
      id: json['id'] as String?,
      check: check,
      limit: json['limit'] as int? ?? check.limits?.$1 ?? 0,
      allow: [for (final d in json['allow'] as List? ?? const []) '$d'],
      warn: json['warn'] as String? ?? '',
      timeoutMinutes: json['timeoutMinutes'] as int? ?? 0,
      enabled: json['enabled'] != false,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': ?id,
    'check': check.name,
    if (check.limits != null) 'limit': limit,
    if (check == TeamSpamCheck.links) 'allow': allow,
    'warn': warn,
    'timeoutMinutes': timeoutMinutes,
    'enabled': enabled,
  };

  TeamSpamRule copyWith({bool? enabled}) => TeamSpamRule(
    id: id,
    check: check,
    limit: limit,
    allow: allow,
    warn: warn,
    timeoutMinutes: timeoutMinutes,
    enabled: enabled ?? this.enabled,
  );
}

/// What happens to someone who posts in a honeypot.
enum TeamHoneypotAction { timeout, kick, ban }

/// A channel nobody should post in: whoever does is caught, unless they
/// moderate the Discord server.
class TeamHoneypot {
  const TeamHoneypot({
    this.id,
    required this.channelId,
    this.channelName = '',
    this.action = TeamHoneypotAction.kick,
    this.timeoutMinutes = 1440,
    this.clearHours = 1,
    this.enabled = true,
    this.caught = 0,
  });

  final String? id;
  final String channelId;
  final String channelName;
  final TeamHoneypotAction action;

  /// Only used by [TeamHoneypotAction.timeout].
  final int timeoutMinutes;

  /// How many hours of their messages go from the whole server, 0 for none.
  /// Not used by [TeamHoneypotAction.timeout].
  final int clearHours;
  final bool enabled;

  /// How many people it caught. The server counts; this is never sent.
  final int caught;

  factory TeamHoneypot.fromJson(Map<String, dynamic> json) => TeamHoneypot(
    id: json['id'] as String?,
    channelId: json['channelId'] as String? ?? '',
    channelName: json['channelName'] as String? ?? '',
    action:
        TeamHoneypotAction.values.asNameMap()[json['action']] ??
        TeamHoneypotAction.kick,
    timeoutMinutes: json['timeoutMinutes'] as int? ?? 1440,
    clearHours: json['clearHours'] as int? ?? 0,
    enabled: json['enabled'] != false,
    caught: json['caught'] as int? ?? 0,
  );

  Map<String, dynamic> toJson() => {
    'id': ?id,
    'channelId': channelId,
    'channelName': channelName,
    'action': action.name,
    'timeoutMinutes': timeoutMinutes,
    'clearHours': clearHours,
    'enabled': enabled,
  };

  TeamHoneypot copyWith({bool? enabled}) => TeamHoneypot(
    id: id,
    channelId: channelId,
    channelName: channelName,
    action: action,
    timeoutMinutes: timeoutMinutes,
    clearHours: clearHours,
    enabled: enabled ?? this.enabled,
    caught: caught,
  );
}

/// Something that can happen to an entry, for board updates.
enum TeamBoardEvent { created, claimed, done, added, closed }

String _boardEventWire(TeamBoardEvent e) =>
    e == TeamBoardEvent.created ? 'new' : e.name;

TeamBoardEvent? _boardEventParse(Object? raw) => raw == 'new'
    ? TeamBoardEvent.created
    : TeamBoardEvent.values.asNameMap()[raw];

/// Tells a Discord channel when [events] happen to entries of [kinds].
class TeamAnnouncer {
  const TeamAnnouncer({
    this.id,
    required this.channelId,
    this.channelName = '',
    this.events = const {TeamBoardEvent.created, TeamBoardEvent.added},
    this.kinds = const {},
    this.enabled = true,
  });

  final String? id;
  final String channelId;
  final String channelName;
  final Set<TeamBoardEvent> events;

  /// Every kind when empty.
  final Set<TeamEntryKind> kinds;
  final bool enabled;

  factory TeamAnnouncer.fromJson(Map<String, dynamic> json) => TeamAnnouncer(
    id: json['id'] as String?,
    channelId: json['channelId'] as String? ?? '',
    channelName: json['channelName'] as String? ?? '',
    events: {
      for (final e in json['events'] as List? ?? const []) ?_boardEventParse(e),
    },
    kinds: {
      for (final k in json['kinds'] as List? ?? const [])
        TeamEntryKind.parse(k),
    },
    enabled: json['enabled'] != false,
  );

  Map<String, dynamic> toJson() => {
    'id': ?id,
    'channelId': channelId,
    'channelName': channelName,
    'events': [
      for (final e in TeamBoardEvent.values)
        if (events.contains(e)) _boardEventWire(e),
    ],
    'kinds': [
      for (final k in TeamEntryKind.values)
        if (kinds.contains(k)) k.name,
    ],
    'enabled': enabled,
  };

  TeamAnnouncer copyWith({bool? enabled}) => TeamAnnouncer(
    id: id,
    channelId: channelId,
    channelName: channelName,
    events: events,
    kinds: kinds,
    enabled: enabled ?? this.enabled,
  );
}

/// A message the bot posts every week on [days] (Monday 1 to Sunday 7) at
/// [minuteOfDay] on the clock of whoever saved it.
class TeamSchedule {
  const TeamSchedule({
    this.id,
    required this.channelId,
    this.channelName = '',
    required this.message,
    required this.days,
    required this.minuteOfDay,
    this.utcOffsetMinutes = 0,
    this.enabled = true,
  });

  final String? id;
  final String channelId;
  final String channelName;
  final String message;
  final Set<int> days;
  final int minuteOfDay;
  final int utcOffsetMinutes;
  final bool enabled;

  factory TeamSchedule.fromJson(Map<String, dynamic> json) => TeamSchedule(
    id: json['id'] as String?,
    channelId: json['channelId'] as String? ?? '',
    channelName: json['channelName'] as String? ?? '',
    message: json['message'] as String? ?? '',
    days: {
      for (final d in json['days'] as List? ?? const [])
        if (d is int) d,
    },
    minuteOfDay: json['minuteOfDay'] as int? ?? 0,
    utcOffsetMinutes: json['utcOffsetMinutes'] as int? ?? 0,
    enabled: json['enabled'] != false,
  );

  Map<String, dynamic> toJson() => {
    'id': ?id,
    'channelId': channelId,
    'channelName': channelName,
    'message': message,
    'days': [...days]..sort(),
    'minuteOfDay': minuteOfDay,
    'utcOffsetMinutes': utcOffsetMinutes,
    'enabled': enabled,
  };

  TeamSchedule copyWith({bool? enabled}) => TeamSchedule(
    id: id,
    channelId: channelId,
    channelName: channelName,
    message: message,
    days: days,
    minuteOfDay: minuteOfDay,
    utcOffsetMinutes: utcOffsetMinutes,
    enabled: enabled ?? this.enabled,
  );

  /// [minuteOfDay] on the viewer's clock, when it was saved on a clock
  /// [utcOffsetMinutes] ahead of UTC and the viewer's is [viewerOffset]
  /// ahead. Rolls over midnight; the days are not shifted.
  int minuteOn(int viewerOffset) =>
      (minuteOfDay - utcOffsetMinutes + viewerOffset) % (24 * 60);
}

/// Cleans what was typed into an allow list the way the server keeps it:
/// one domain per comma, space or line, without scheme, path or `www.`.
List<String> splitTeamDomains(String text) {
  final out = <String>[];
  for (final part in text.split(RegExp(r'[,\s]+'))) {
    var d = part.trim().toLowerCase();
    d = d.replaceFirst(RegExp(r'^[a-z]+://'), '');
    d = d.replaceFirst(RegExp(r'^\*\.'), '');
    d = d.split(RegExp(r'[/?#:]')).first;
    if (d.startsWith('www.')) d = d.substring(4);
    if (RegExp(r'^[a-z0-9-]+(\.[a-z0-9-]+)+$').hasMatch(d) &&
        !out.contains(d)) {
      out.add(d);
    }
  }
  return out;
}

/// One thing the bot did. [detail] is the matched word for `automod` and
/// `reply`, and a sentence from the server for `error` and `info`.
class TeamDiscordLogEntry {
  const TeamDiscordLogEntry({
    required this.kind,
    required this.detail,
    required this.atMs,
    this.guild = '',
    this.channel = '',
    this.user = '',
  });

  final String kind;
  final String detail;
  final int atMs;
  final String guild;
  final String channel;
  final String user;

  factory TeamDiscordLogEntry.fromJson(Map<String, dynamic> json) =>
      TeamDiscordLogEntry(
        kind: json['kind'] as String? ?? 'info',
        detail: json['detail'] as String? ?? '',
        atMs: json['atMs'] as int? ?? 0,
        guild: json['guild'] as String? ?? '',
        channel: json['channel'] as String? ?? '',
        user: json['user'] as String? ?? '',
      );
}

/// Splits what was typed into a word list the way the server will keep it:
/// one per comma or line, trimmed, lower-cased, no repeats.
List<String> splitTeamDiscordWords(String text) {
  final out = <String>[];
  for (final part in text.split(RegExp(r'[,\n]'))) {
    final word = part.trim().toLowerCase();
    if (word.isNotEmpty && !out.contains(word)) out.add(word);
  }
  return out;
}
