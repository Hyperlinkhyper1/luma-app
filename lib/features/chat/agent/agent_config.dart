import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'connections/luma_library.dart';

/// Something the agent keeps an eye on by itself, in the user's own words.
class AgentTask {
  const AgentTask({
    required this.id,
    required this.prompt,
    required this.everyMinutes,
    this.active = true,
    this.lastRun,
    this.lastFinding,
  });

  factory AgentTask.fromJson(Map<String, dynamic> json) => AgentTask(
    id: json['id'] as String,
    prompt: json['prompt'] as String,
    everyMinutes: (json['everyMinutes'] as num).toInt(),
    active: json['active'] != false,
    lastRun: DateTime.tryParse('${json['lastRun']}'),
    lastFinding: json['lastFinding'] as String?,
  );

  final String id;
  final String prompt;
  final int everyMinutes;
  final bool active;
  final DateTime? lastRun;

  /// What the agent last told the user about this, so it doesn't say the
  /// same thing again.
  final String? lastFinding;

  bool dueAt(DateTime now) =>
      active &&
      (lastRun == null ||
          now.difference(lastRun!) >= Duration(minutes: everyMinutes) ||
          lastRun!.isAfter(now));

  AgentTask copyWith({bool? active, DateTime? lastRun, String? lastFinding}) =>
      AgentTask(
        id: id,
        prompt: prompt,
        everyMinutes: everyMinutes,
        active: active ?? this.active,
        lastRun: lastRun ?? this.lastRun,
        lastFinding: lastFinding ?? this.lastFinding,
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'prompt': prompt,
    'everyMinutes': everyMinutes,
    'active': active,
    'lastRun': ?lastRun?.toIso8601String(),
    'lastFinding': ?lastFinding,
  };
}

/// A [checkIn] is only ever announced: what luma wants to ask is private and
/// never written into [AgentConfig].
enum AgentUpdateKind { screen, task, calendar, checkIn }

/// Something the agent told the user without being asked.
class AgentUpdate {
  const AgentUpdate({
    required this.id,
    required this.kind,
    required this.text,
    required this.at,
    this.title,
  });

  factory AgentUpdate.fromJson(Map<String, dynamic> json) => AgentUpdate(
    id: json['id'] as String,
    kind:
        AgentUpdateKind.values.asNameMap()[json['kind']] ??
        AgentUpdateKind.task,
    text: json['text'] as String,
    at: DateTime.parse(json['at'] as String),
    title: json['title'] as String?,
  );

  final String id;
  final AgentUpdateKind kind;
  final String text;
  final DateTime at;

  /// What it is about: the watched task, the app, or the event.
  final String? title;

  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind.name,
    'text': text,
    'at': at.toIso8601String(),
    'title': ?title,
  };
}

/// Everything the always-on agent remembers on this device. Kept out of
/// sync on purpose: what may be watched is a choice made per computer.
class AgentConfig {
  const AgentConfig({
    this.enabled = false,
    this.island = true,
    this.watching = false,
    this.watchExplained = false,
    this.wholeScreen = false,
    this.lookEveryMinutes = 5,
    this.checksPerDay = 60,
    this.calendarAlerts = true,
    this.hiddenWords = defaultHiddenWords,
    this.tasks = const [],
    this.updates = const [],
    this.islandX = 0.5,
    this.usageDay = '',
    this.usageToday = 0,
    this.readsMail = false,
    this.hiddenSources = const {},
  });

  factory AgentConfig.fromJson(Map<String, dynamic> json) {
    List<T> list<T>(String key, T Function(Map<String, dynamic>) read) => [
      for (final item in json[key] as List? ?? const [])
        if (item is Map) read(Map<String, dynamic>.from(item)),
    ];
    return AgentConfig(
      enabled: json['enabled'] == true,
      island: json['island'] != false,
      watching: json['watching'] == true,
      watchExplained: json['watchExplained'] == true,
      wholeScreen: json['wholeScreen'] == true,
      lookEveryMinutes: (json['lookEveryMinutes'] as num?)?.toInt() ?? 5,
      checksPerDay: (json['checksPerDay'] as num?)?.toInt() ?? 60,
      calendarAlerts: json['calendarAlerts'] != false,
      hiddenWords: switch (json['hiddenWords']) {
        final List<dynamic> words => words.whereType<String>().toList(),
        _ => defaultHiddenWords,
      },
      tasks: list('tasks', AgentTask.fromJson),
      updates: list('updates', AgentUpdate.fromJson),
      islandX: ((json['islandX'] as num?)?.toDouble() ?? 0.5).clamp(0.0, 1.0),
      usageDay: json['usageDay'] as String? ?? '',
      usageToday: (json['usageToday'] as num?)?.toInt() ?? 0,
      readsMail: json['readsMail'] == true,
      hiddenSources: {
        for (final name in json['hiddenSources'] as List? ?? const [])
          ?LumaSource.values.asNameMap()[name],
      },
    );
  }

  static const maxTasks = 10;
  static const maxUpdates = 40;
  static const lookIntervals = [2, 5, 10, 20];
  static const dailyLimits = [20, 60, 150];
  static const taskIntervals = [15, 60, 360, 1440];

  /// Windows with one of these in their title or program name are never
  /// looked at. The user can change the list.
  static const defaultHiddenWords = [
    'password',
    'wachtwoord',
    '1password',
    'bitwarden',
    'keepass',
    'lastpass',
    'dashlane',
    'proton pass',
    'incognito',
    'inprivate',
    'private browsing',
    'privénavigatie',
    'bank',
  ];

  final bool enabled;
  final bool island;
  final bool watching;

  /// Whether the user has read what watching the screen sends, and agreed.
  final bool watchExplained;
  final bool wholeScreen;
  final int lookEveryMinutes;

  /// How many times a day the agent may ask a model something by itself.
  final int checksPerDay;
  final bool calendarAlerts;
  final List<String> hiddenWords;
  final List<AgentTask> tasks;

  /// Newest first.
  final List<AgentUpdate> updates;

  /// Where the island sits along the top edge, 0 (left) to 1 (right).
  final double islandX;
  final String usageDay;
  final int usageToday;

  /// Whether the Assistant may look in the connected mail accounts.
  final bool readsMail;

  /// The parts of luma the Assistant may not look in.
  final Set<LumaSource> hiddenSources;

  AgentConfig copyWith({
    bool? enabled,
    bool? island,
    bool? watching,
    bool? watchExplained,
    bool? wholeScreen,
    int? lookEveryMinutes,
    int? checksPerDay,
    bool? calendarAlerts,
    List<String>? hiddenWords,
    List<AgentTask>? tasks,
    List<AgentUpdate>? updates,
    double? islandX,
    String? usageDay,
    int? usageToday,
    bool? readsMail,
    Set<LumaSource>? hiddenSources,
  }) => AgentConfig(
    enabled: enabled ?? this.enabled,
    island: island ?? this.island,
    watching: watching ?? this.watching,
    watchExplained: watchExplained ?? this.watchExplained,
    wholeScreen: wholeScreen ?? this.wholeScreen,
    lookEveryMinutes: lookEveryMinutes ?? this.lookEveryMinutes,
    checksPerDay: checksPerDay ?? this.checksPerDay,
    calendarAlerts: calendarAlerts ?? this.calendarAlerts,
    hiddenWords: hiddenWords ?? this.hiddenWords,
    tasks: tasks ?? this.tasks,
    updates: updates ?? this.updates,
    islandX: islandX ?? this.islandX,
    usageDay: usageDay ?? this.usageDay,
    usageToday: usageToday ?? this.usageToday,
    readsMail: readsMail ?? this.readsMail,
    hiddenSources: hiddenSources ?? this.hiddenSources,
  );

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'island': island,
    'watching': watching,
    'watchExplained': watchExplained,
    'wholeScreen': wholeScreen,
    'lookEveryMinutes': lookEveryMinutes,
    'checksPerDay': checksPerDay,
    'calendarAlerts': calendarAlerts,
    'hiddenWords': hiddenWords,
    'tasks': [for (final task in tasks) task.toJson()],
    'updates': [for (final update in updates) update.toJson()],
    'islandX': islandX,
    'usageDay': usageDay,
    'usageToday': usageToday,
    'readsMail': readsMail,
    'hiddenSources': [for (final source in hiddenSources) source.name],
  };
}

/// Where [AgentConfig] is kept; tests keep it in memory.
class AgentStore {
  AgentStore();

  File? _file;
  Future<void> _tail = Future.value();

  Future<File> _open() async => _file ??= File(
    '${(await getApplicationSupportDirectory()).path}'
    '${Platform.pathSeparator}assistant_agent.json',
  );

  Future<AgentConfig> load() async {
    try {
      final file = await _open();
      if (!await file.exists()) return const AgentConfig();
      return AgentConfig.fromJson(
        jsonDecode(await file.readAsString()) as Map<String, dynamic>,
      );
    } catch (_) {
      // An unreadable file means nothing is switched on, never the reverse.
      return const AgentConfig();
    }
  }

  Future<void> save(AgentConfig config) {
    final text = jsonEncode(config.toJson());
    return _tail = _tail.then((_) async {
      try {
        final file = await _open();
        final partial = File('${file.path}.tmp');
        await partial.writeAsString(text, flush: true);
        await partial.rename(file.path);
      } catch (_) {}
    });
  }
}
