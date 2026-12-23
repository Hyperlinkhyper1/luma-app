/// The time of year outside, which decides whether the playtime landscape has
/// snow or flowers on it. The same quarters as the Luma Client's village.
enum WorldSeason {
  winter(0xFFFFFFFF),
  spring(0xFFB4FF7E),
  summer(0xFF9CFA64),
  autumn(0xFFF2D268);

  const WorldSeason(this.grass);

  /// What the game's grey grass is coloured with.
  final int grass;

  /// Summer time in January means the device is south of the equator.
  static bool get _southern {
    final year = DateTime.now().year;
    return DateTime(year).timeZoneOffset > DateTime(year, 7).timeZoneOffset;
  }

  static WorldSeason at(DateTime day, {bool? southern}) {
    final quarter = day.month % 12 ~/ 3;
    return values[(southern ?? _southern) ? (quarter + 2) % 4 : quarter];
  }
}

/// How the sky looks at an hour of the day.
enum SkyPhase {
  night(0xFF0A0E26, 0xFF252E66, 0xFF97A3DC),
  dawn(0xFF4F6FB4, 0xFFF2B58C, 0xFFF4E2DA),
  day(0xFF6FA3F7, 0xFFBAD6FF, 0xFFFFFFFF),
  dusk(0xFF35306E, 0xFFE58C5C, 0xFFEFCDBE);

  const SkyPhase(this.zenith, this.horizon, this.light);
  final int zenith;
  final int horizon;

  /// The light this sky throws on the ground.
  final int light;

  static SkyPhase at(DateTime time) => switch (time.hour) {
    >= 6 && < 8 => dawn,
    >= 8 && < 17 => day,
    >= 17 && < 20 => dusk,
    _ => night,
  };
}
