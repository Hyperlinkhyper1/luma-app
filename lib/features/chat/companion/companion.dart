import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../../l10n/app_localizations.dart';
import '../data/chat_vault.dart';
import '../memory/assistant_memory_repository.dart';
import '../providers/ai_client.dart';

/// What luma asks about by itself, in the order it does.
enum CompanionTopic {
  name,
  occupation,
  interests,
  goals,
  project,
  help,
  rhythm,
  learning,
  lookingForward,
  replies;

  String question(L t) => switch (this) {
    name => t.companionAskName,
    occupation => t.companionAskOccupation,
    interests => t.companionAskInterests,
    goals => t.companionAskGoals,
    project => t.companionAskProject,
    help => t.companionAskHelp,
    rhythm => t.companionAskRhythm,
    learning => t.companionAskLearning,
    lookingForward => t.companionAskLookingForward,
    replies => t.companionAskReplies,
  };
}

/// Something luma wants to come back to: how the interview went, whether
/// the bike got fixed.
class CompanionCheckIn {
  const CompanionCheckIn({
    required this.id,
    required this.question,
    required this.due,
    this.announced = false,
  });

  factory CompanionCheckIn.fromJson(Map<String, dynamic> json) =>
      CompanionCheckIn(
        id: json['id'] as String,
        question: json['question'] as String,
        due: DateTime.parse(json['due'] as String),
        announced: json['announced'] == true,
      );

  final String id;
  final String question;
  final DateTime due;

  /// Whether the island already said that luma has a question.
  final bool announced;

  Map<String, Object> toJson() => {
    'id': id,
    'question': question,
    'due': due.toIso8601String(),
    'announced': announced,
  };
}

/// The question luma opens with: a [checkIn], or one about a [topic].
class CompanionOpener {
  const CompanionOpener.checkIn(CompanionCheckIn this.checkIn) : topic = null;
  const CompanionOpener.topic(CompanionTopic this.topic) : checkIn = null;

  final CompanionCheckIn? checkIn;
  final CompanionTopic? topic;

  String text(L t) => checkIn?.question ?? topic!.question(t);
}

/// Where the companion's state is kept; tests keep it in memory. The text is
/// encrypted, because the questions give away what was talked about.
class CompanionStore {
  CompanionStore({ChatVault? vault}) : _vault = vault ?? ChatVault();

  static const _context = 'companion';

  final ChatVault _vault;
  File? _file;
  Future<void> _tail = Future.value();

  Future<File> _open() async => _file ??= File(
    '${(await getApplicationSupportDirectory()).path}'
    '${Platform.pathSeparator}assistant_companion.dat',
  );

  /// Null when nothing was saved yet. Throws when it can't be read.
  Future<String?> load() async {
    final file = await _open();
    if (!await file.exists()) return null;
    await _vault.open();
    final text = _vault.read(await file.readAsString(), _context);
    return text ?? (throw const PrivateChatUnavailable());
  }

  Future<void> save(String state) => _tail = _tail.then((_) async {
    try {
      await _vault.open();
      final file = await _open();
      final partial = File('${file.path}.tmp');
      await partial.writeAsString(_vault.seal(state, _context), flush: true);
      await partial.rename(file.path);
    } catch (error) {
      debugPrint('The companion could not be saved: ${error.runtimeType}');
    }
  });
}

/// The side of luma that wants to get to know the user. It opens the
/// Assistant tab with a question, and comes back to things later.
///
/// Its own questions are written in the app and picked on the device, so
/// showing one asks no model anything: nothing leaves the device until the
/// user answers.
class Companion extends ChangeNotifier {
  Companion({
    required this.memory,
    CompanionStore? store,
    this.clock = DateTime.now,
  }) : _store = store ?? CompanionStore() {
    memory?.addListener(notifyListeners);
  }

  /// Where what it learns goes. Without memory there is nothing to get to
  /// know anyone for, so it stays quiet.
  final AssistantMemoryRepository? memory;
  final CompanionStore _store;
  final DateTime Function() clock;

  static const maxCheckIns = 12;
  static const maxQuestionLength = 240;

  /// A question nobody came back for in this long isn't worth asking.
  static const _stale = Duration(days: 14);
  static const _furthest = Duration(days: 180);

  bool _loaded = false;
  bool _enabled = true;
  bool _disposed = false;
  Set<CompanionTopic> _known = {};
  List<CompanionCheckIn> _checkIns = const [];
  DateTime? _askedOn;
  DateTime? _quietUntil;

  bool get enabled => _enabled;
  bool get memoryOn => memory?.memoryEnabled ?? false;
  bool get active => _loaded && _enabled && memoryOn;

  /// Soonest first.
  List<CompanionCheckIn> get checkIns => List.unmodifiable(_checkIns);

  Future<void> init() async {
    try {
      final text = await _store.load();
      if (text != null) _apply(jsonDecode(text) as Map<String, dynamic>);
    } catch (_) {
      // The user may have switched it off: unreadable never means on.
      _enabled = false;
    }
    await memory?.ready;
    if (_disposed) return;
    _loaded = true;
    notifyListeners();
  }

  void _apply(Map<String, dynamic> json) {
    _enabled = json['enabled'] != false;
    _known = {
      for (final name in json['known'] as List? ?? const [])
        ?CompanionTopic.values.asNameMap()[name],
    };
    _checkIns = [
      for (final item in json['checkIns'] as List? ?? const [])
        CompanionCheckIn.fromJson(Map<String, dynamic>.from(item as Map)),
    ];
    _askedOn = DateTime.tryParse('${json['askedOn']}');
    _quietUntil = DateTime.tryParse('${json['quietUntil']}');
  }

  void _save() {
    unawaited(
      _store.save(
        jsonEncode({
          'enabled': _enabled,
          'known': [for (final topic in _known) topic.name],
          'checkIns': [for (final checkIn in _checkIns) checkIn.toJson()],
          'askedOn': ?_askedOn?.toIso8601String(),
          'quietUntil': ?_quietUntil?.toIso8601String(),
        }),
      ),
    );
    if (!_disposed) notifyListeners();
  }

  /// Switching it off also drops what it still wanted to ask.
  void setEnabled(bool on) {
    _enabled = on;
    _quietUntil = null;
    if (!on) _checkIns = const [];
    _save();
  }

  /// What luma would like to ask right now, or null.
  CompanionOpener? get opener {
    if (!active) return null;
    final now = clock();
    if (_quietUntil?.isAfter(now) ?? false) return null;
    if (dueCheckIn case final checkIn?) return CompanionOpener.checkIn(checkIn);
    final asked = _askedOn;
    if (asked != null && _sameDay(asked, now)) return null;
    final topic = CompanionTopic.values
        .where((topic) => !_known.contains(topic) && !_inProfile(topic))
        .firstOrNull;
    return topic == null ? null : CompanionOpener.topic(topic);
  }

  CompanionCheckIn? get dueCheckIn {
    if (!active) return null;
    final now = clock();
    return _checkIns
        .where(
          (checkIn) =>
              !checkIn.due.isAfter(now) && now.difference(checkIn.due) < _stale,
        )
        .firstOrNull;
  }

  /// A check-in the island hasn't mentioned yet, once.
  bool takeAnnouncement() {
    final checkIn = dueCheckIn;
    if (checkIn == null || checkIn.announced) return false;
    if (_quietUntil?.isAfter(clock()) ?? false) return false;
    _checkIns = [
      for (final other in _checkIns)
        other.id == checkIn.id
            ? CompanionCheckIn(
                id: other.id,
                question: other.question,
                due: other.due,
                announced: true,
              )
            : other,
    ];
    _save();
    return true;
  }

  bool _inProfile(CompanionTopic topic) {
    final profile = memory?.profile;
    if (profile == null) return false;
    return switch (topic) {
      CompanionTopic.name => profile.callMe,
      CompanionTopic.occupation => profile.occupation,
      CompanionTopic.replies => profile.instructions,
      _ => '',
    }.trim().isNotEmpty;
  }

  /// The user said something after [opener] was put to them. It isn't asked
  /// again, whether or not they went into it.
  void answered(CompanionOpener opener) {
    if (opener.topic != null) _askedOn = clock();
    _drop(opener);
  }

  /// "Ask me something else": the next question may come right away.
  void skip(CompanionOpener opener) => _drop(opener);

  void _drop(CompanionOpener opener) {
    if (opener.topic case final topic?) _known = {..._known, topic};
    if (opener.checkIn case final checkIn?) {
      _checkIns = [
        for (final other in _checkIns)
          if (other.id != checkIn.id) other,
      ];
    }
    _save();
  }

  /// "Not now": no more questions until tomorrow morning.
  void notNow() {
    final now = clock();
    _quietUntil = DateTime(now.year, now.month, now.day + 1, 6);
    _save();
  }

  void removeCheckIn(String id) {
    _checkIns = [
      for (final checkIn in _checkIns)
        if (checkIn.id != id) checkIn,
    ];
    _save();
  }

  /// Forgets which questions were asked and what it wanted to come back to.
  void forget() {
    _known = {};
    _checkIns = const [];
    _askedOn = null;
    _quietUntil = null;
    _save();
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  // ---- In a conversation ----------------------------------------------------

  static const toolName = 'get_to_know';

  static final schema = AiToolDefinition(
    name: toolName,
    description:
        'Keep track of getting to know the user. Use "known" for topics they '
        'have now told you about, so luma does not ask again. Use "question" '
        'with "when" to come back to something later, such as how an event '
        'they mentioned went. This only plans a question; use remember for '
        'facts.',
    parameters: {
      'type': 'object',
      'properties': {
        'known': {
          'type': 'array',
          'items': {
            'type': 'string',
            'enum': [for (final topic in CompanionTopic.values) topic.name],
          },
        },
        'question': {
          'type': 'string',
          'description':
              'One short, warm question in the user’s language that makes '
              'sense on its own days later.',
        },
        'when': {
          'type': 'string',
          'description':
              'Local date and time to ask it, such as 2027-03-05T18:00.',
        },
      },
    },
  );

  Map<String, dynamic> execute(Map<String, dynamic> input) {
    if (!active) {
      return {'status': 'unavailable', 'message': 'This is switched off.'};
    }
    final known = {
      for (final name in input['known'] is List ? input['known'] as List : [])
        ?CompanionTopic.values.asNameMap()[name],
    };
    final question = input['question'] is String
        ? (input['question'] as String).trim().replaceAll(RegExp(r'\s+'), ' ')
        : '';
    if (known.isEmpty && question.isEmpty) {
      return {'status': 'invalid', 'message': 'Send known or a question.'};
    }
    if (question.isEmpty) {
      _known = {..._known, ...known};
      _save();
      return {'status': 'noted'};
    }
    final now = clock();
    final when = DateTime.tryParse('${input['when']}')?.toLocal();
    if (question.length > maxQuestionLength ||
        when == null ||
        !when.isAfter(now) ||
        when.difference(now) > _furthest) {
      return {
        'status': 'invalid',
        'message':
            'Send a question of at most $maxQuestionLength characters and a '
            'future time within ${_furthest.inDays} days.',
      };
    }
    final due = _daytime(when);
    final waiting = [
      for (final checkIn in _checkIns)
        if (now.difference(checkIn.due) < _stale &&
            checkIn.question.toLowerCase() != question.toLowerCase())
          checkIn,
    ];
    if (waiting.length >= maxCheckIns) {
      return {
        'status': 'invalid',
        'message': 'Enough questions are waiting already.',
      };
    }
    _known = {..._known, ...known};
    _checkIns = [
      ...waiting,
      CompanionCheckIn(
        id: '${now.microsecondsSinceEpoch}',
        question: question,
        due: due,
      ),
    ]..sort((a, b) => a.due.compareTo(b.due));
    _save();
    return {'status': 'planned', 'when': due.toIso8601String()};
  }

  /// Nobody wants to be asked anything at night.
  static DateTime _daytime(DateTime time) => switch (time.hour) {
    < 9 => DateTime(time.year, time.month, time.day, 9),
    >= 21 => DateTime(time.year, time.month, time.day + 1, 9),
    _ => time,
  };

  static const _weekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  /// Only the day, not the time, so the prompt stays the same all day and
  /// providers can keep it cached.
  String prompt({required bool canPlan}) {
    final now = clock();
    final day = now.toIso8601String().substring(0, 10);
    return [
      'This is the Assistant tab, where you are someone to talk to. You are '
          'curious about the user and want to get to know them, to be of more '
          'use to them. Today is ${_weekdays[now.weekday - 1]} $day.',
      'First answer what they said or asked. Then, when it fits, end with one '
          'short question that follows from it: about what they care about, '
          'are working on, or have coming up. Never ask more than one, and ask '
          'none when they want something done quickly, are upset, or show '
          'they don’t feel like talking. Offer help you can really give when '
          'you see a chance.',
      'Build on what you remember instead of asking for it again. When they '
          'share something lasting about themselves, save it with remember.',
      'Never ask about health, money, beliefs, politics, sexuality, exact '
          'locations, identity details or passwords, nor about private '
          'matters of other people. When they bring up something like that, '
          'be kind and help, but save it or plan to come back to it only if '
          'they ask you to. If they would rather not talk about something, '
          'drop it for good.',
      if (canPlan)
        'Use $toolName when they mention something you should come back to, '
            'such as an exam or a trip, and to mark topics they told you '
            'about. Do this without announcing it, but be open about it when '
            'they ask.',
    ].join('\n');
  }

  @override
  void dispose() {
    _disposed = true;
    memory?.removeListener(notifyListeners);
    super.dispose();
  }
}
