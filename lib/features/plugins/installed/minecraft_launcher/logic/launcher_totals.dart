/// What the whole launcher adds up to, for the Luma Client's stats of all
/// instances together. The game itself reads the worlds in [saves].
class LauncherTotals {
  const LauncherTotals({
    required this.playTimeSeconds,
    required this.launches,
    required this.instances,
    required this.saves,
    required this.players,
  });

  /// Every instance, and what was imported from other launchers.
  final int playTimeSeconds;
  final int launches;
  final int instances;

  /// The folder each instance keeps its worlds in.
  final List<String> saves;

  /// The ids of the launcher's accounts. A world also keeps the statistics of
  /// everyone who ever joined it, and those are not the user's.
  final List<String> players;

  Map<String, Object> toJson() => {
    'playTimeSeconds': playTimeSeconds,
    'launches': launches,
    'instances': instances,
    'saves': saves,
    'players': players,
  };
}
