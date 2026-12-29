import 'dart:convert';

import 'package:flutter/material.dart';

/// What an entry is. The name is stored, so renaming a value loses entries.
enum StoryKind {
  character(Icons.person_rounded, Color(0xFFD98E4A)),
  country(Icons.flag_rounded, Color(0xFF4C93D9)),
  city(Icons.location_city_rounded, Color(0xFF3FA7B8)),
  place(Icons.terrain_rounded, Color(0xFF5D9E6B)),
  faction(Icons.groups_rounded, Color(0xFF9A78DB)),
  species(Icons.pets_rounded, Color(0xFF6FAE3D)),
  item(Icons.diamond_rounded, Color(0xFFC49A2C)),
  tech(Icons.memory_rounded, Color(0xFF3E9FD0)),
  event(Icons.event_rounded, Color(0xFFD9577A)),
  scene(Icons.movie_filter_rounded, Color(0xFFC0669F)),
  note(Icons.notes_rounded, Color(0xFF8A8799));

  const StoryKind(this.icon, this.color);

  final IconData icon;
  final Color color;

  /// Kinds something can be in.
  bool get isPlace => this == country || this == city || this == place;

  /// The details a new entry starts with. Keys of [StoryTerm].
  List<StoryTerm> get fields => switch (this) {
    character => const [
      StoryTerm.age,
      StoryTerm.occupation,
      StoryTerm.status,
      StoryTerm.goal,
    ],
    country => const [
      StoryTerm.capital,
      StoryTerm.government,
      StoryTerm.population,
      StoryTerm.language,
      StoryTerm.currency,
    ],
    city => const [StoryTerm.population, StoryTerm.leader, StoryTerm.trade],
    place => const [StoryTerm.climate, StoryTerm.dangers],
    faction => const [StoryTerm.leader, StoryTerm.founded, StoryTerm.goal],
    species => const [StoryTerm.lifespan, StoryTerm.habitat, StoryTerm.traits],
    item => const [StoryTerm.owner, StoryTerm.origin, StoryTerm.powers],
    tech => const [StoryTerm.inventor, StoryTerm.effect, StoryTerm.cost],
    event => const [StoryTerm.outcome],
    scene => const [StoryTerm.pointOfView, StoryTerm.goal],
    note => const [],
  };

  /// The stats offered with one tap.
  List<StoryTerm> get stats => switch (this) {
    character || species => const [
      StoryTerm.strength,
      StoryTerm.agility,
      StoryTerm.endurance,
      StoryTerm.intellect,
      StoryTerm.charisma,
      StoryTerm.magic,
    ],
    country || city || place || faction => const [
      StoryTerm.military,
      StoryTerm.economy,
      StoryTerm.stability,
      StoryTerm.culture,
      StoryTerm.science,
    ],
    item ||
    tech => const [StoryTerm.power, StoryTerm.rarity, StoryTerm.reliability],
    _ => const [],
  };

  static StoryKind parse(String name) =>
      values.asNameMap()[name] ?? StoryKind.note;
}

/// Names of details and stats luma knows, so they follow the app's language.
/// They are stored as `@name`; anything else is the user's own word.
enum StoryTerm {
  age,
  occupation,
  status,
  goal,
  capital,
  government,
  population,
  language,
  currency,
  leader,
  trade,
  climate,
  dangers,
  founded,
  lifespan,
  habitat,
  traits,
  owner,
  origin,
  powers,
  inventor,
  effect,
  cost,
  outcome,
  pointOfView,
  strength,
  agility,
  endurance,
  intellect,
  charisma,
  magic,
  military,
  economy,
  stability,
  culture,
  science,
  power,
  rarity,
  reliability;

  String get key => '@$name';

  static StoryTerm? parse(String key) =>
      key.startsWith('@') ? values.asNameMap()[key.substring(1)] : null;
}

/// How two entries belong together. Read from the other side, a relation is
/// its [inverse].
enum StoryRelation {
  friend,
  ally,
  enemy,
  rival,
  spouse,
  sibling,
  colleague,
  parent,
  child,
  mentor,
  student,
  ruler,
  subject,
  member,
  group,
  owner,
  property,
  takesPart,
  participant,
  requires,
  unlocks;

  StoryRelation get inverse => switch (this) {
    parent => child,
    child => parent,
    mentor => student,
    student => mentor,
    ruler => subject,
    subject => ruler,
    member => group,
    group => member,
    owner => property,
    property => owner,
    takesPart => participant,
    participant => takesPart,
    requires => unlocks,
    unlocks => requires,
    _ => this,
  };

  static StoryRelation? parse(String name) => values.asNameMap()[name];
}

enum StoryGroupKind { plot, timeline }

class StoryField {
  const StoryField(this.name, this.value);

  /// A [StoryTerm.key] or the user's own word.
  final String name;
  final String value;

  static List<StoryField> decode(String json) => [
    for (final item in _list(json))
      if (item case {'n': final String n, 'v': final String v})
        StoryField(n, v),
  ];

  static String encode(List<StoryField> fields) => jsonEncode([
    for (final f in fields) {'n': f.name, 'v': f.value},
  ]);
}

class StoryStat {
  const StoryStat(this.name, this.value);

  static const max = 100;

  final String name;

  /// From 0 to [max].
  final int value;

  static List<StoryStat> decode(String json) => [
    for (final item in _list(json))
      if (item case {'n': final String n, 'v': final num v})
        StoryStat(n, v.round().clamp(0, max)),
  ];

  static String encode(List<StoryStat> stats) => jsonEncode([
    for (final s in stats) {'n': s.name, 'v': s.value},
  ]);
}

List<Object?> _list(String json) {
  try {
    final value = jsonDecode(json);
    return value is List ? value : const [];
  } on FormatException {
    return const [];
  }
}

/// How a timeline names its years and months. Empty means the usual ones.
class StoryCalendar {
  const StoryCalendar({
    this.before = '',
    this.after = '',
    this.months = const [],
  });

  final String before;
  final String after;
  final List<String> months;

  int get monthCount => months.isEmpty ? 12 : months.length;

  static StoryCalendar decode(String json) {
    try {
      final value = jsonDecode(json);
      if (value is! Map) return const StoryCalendar();
      return StoryCalendar(
        before: value['before'] is String ? value['before'] as String : '',
        after: value['after'] is String ? value['after'] as String : '',
        months: [
          if (value['months'] case final List<Object?> months)
            ...months.whereType<String>(),
        ],
      );
    } on FormatException {
      return const StoryCalendar();
    }
  }

  String encode() =>
      jsonEncode({'before': before, 'after': after, 'months': months});
}
