import 'dart:math' as math;
import 'dart:ui' show Offset;

/// Places the connections canvas and the tech tree.
abstract final class StoryLayout {
  /// Spreads [nodes] so connected ones sit together and none overlap. Nodes
  /// in [fixed] stay where they are. The same story always gives the same
  /// picture.
  static Map<int, Offset> connections(
    List<int> nodes,
    List<(int, int)> edges, {
    Map<int, Offset> fixed = const {},
    double spacing = 170,
  }) {
    final n = nodes.length;
    final index = {for (final (i, id) in nodes.indexed) id: i};
    final at = <Offset>[
      for (final (i, id) in nodes.indexed)
        // Sunflower order: evenly spread and never two on one spot.
        fixed[id] ??
            Offset.fromDirection(
              i * 2.399963,
              spacing * .6 * math.sqrt(i + .5),
            ),
    ];
    final pairs = [
      for (final (a, b) in edges)
        if (index[a] case final i?)
          if (index[b] case final j? when i != j) (i, j),
    ];
    final steps = n > 250 ? 60 : 220;
    for (var step = 0; step < steps; step++) {
      final push = List.filled(n, Offset.zero);
      for (var i = 0; i < n; i++) {
        for (var j = i + 1; j < n; j++) {
          var d = at[i] - at[j];
          if (d.distanceSquared < 1) d = Offset(1 + i * .1, 1);
          // Only neighbours push: groups that have nothing to do with each
          // other would otherwise drift far apart.
          if (d.distanceSquared > spacing * spacing * 7) continue;
          final force = d * (spacing * spacing / d.distanceSquared);
          push[i] += force;
          push[j] -= force;
        }
        push[i] -= at[i] * .12;
      }
      for (final (i, j) in pairs) {
        final d = at[i] - at[j];
        final force = d * (d.distance / spacing);
        push[i] -= force;
        push[j] += force;
      }
      final heat = spacing * .5 * (1 - step / steps) + 1;
      for (var i = 0; i < n; i++) {
        if (fixed.containsKey(nodes[i])) continue;
        final length = push[i].distance;
        if (length > 0) at[i] += push[i] / length * math.min(length, heat);
      }
    }
    return {for (final (i, id) in nodes.indexed) id: at[i]};
  }

  /// The column of every tech: one further than the last thing it needs.
  /// Techs that need each other don't count for one another.
  static Map<int, int> techColumns(Map<int, Set<int>> requirements) {
    final columns = <int, int>{};
    final open = <int>{};
    int column(int id) {
      if (columns[id] case final known?) return known;
      if (!open.add(id)) return -1;
      var at = 0;
      for (final need in requirements[id] ?? const <int>{}) {
        if (requirements.containsKey(need)) {
          at = math.max(at, column(need) + 1);
        }
      }
      open.remove(id);
      return columns[id] = at;
    }

    requirements.keys.forEach(column);
    return columns;
  }

  /// The order of each column from top to bottom, with every tech near what
  /// it needs so few lines cross.
  static List<List<int>> techTree(Map<int, Set<int>> requirements) {
    final columns = techColumns(requirements);
    final last = columns.values.fold(-1, math.max);
    final tree = [for (var i = 0; i <= last; i++) <int>[]];
    for (final id in requirements.keys) {
      tree[columns[id]!].add(id);
    }
    final row = <int, double>{};
    for (final (c, ids) in tree.indexed) {
      if (c > 0) {
        final wish = {
          for (final (i, id) in ids.indexed)
            id: () {
              final rows = [for (final need in requirements[id]!) ?row[need]];
              return rows.isEmpty
                  ? i.toDouble()
                  : rows.reduce((a, b) => a + b) / rows.length;
            }(),
        };
        ids.sort((a, b) => wish[a]!.compareTo(wish[b]!));
      }
      for (final (i, id) in ids.indexed) {
        row[id] = i - (ids.length - 1) / 2;
      }
    }
    return tree;
  }
}
