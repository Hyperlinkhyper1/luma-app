enum Cs2Outcome { a, b, other }

const cs2Maps = {
  'ar_baggage': 'Baggage',
  'ar_pool_day': 'Pool Day',
  'ar_shoots': 'Shoots',
  'ar_shoots_night': 'Shoots (Night)',
  'cs_agency': 'Agency',
  'cs_assembly': 'Assembly',
  'cs_italy': 'Italy',
  'cs_office': 'Office',
  'de_ancient': 'Ancient',
  'de_ancient_night': 'Ancient (Night)',
  'de_anubis': 'Anubis',
  'de_basalt': 'Basalt',
  'de_boulder': 'Boulder',
  'de_brewery': 'Brewery',
  'de_cache': 'Cache',
  'de_cbble': 'Cobblestone',
  'de_debris': 'Debris',
  'de_dogtown': 'Dogtown',
  'de_dust2': 'Dust II',
  'de_edin': 'Edin',
  'de_eldorado': 'El Dorado',
  'de_fachwerk': 'Fachwerk',
  'de_grail': 'Grail',
  'de_inferno': 'Inferno',
  'de_jura': 'Jura',
  'de_memento': 'Memento',
  'de_mills': 'Mills',
  'de_mirage': 'Mirage',
  'de_nuke': 'Nuke',
  'de_overpass': 'Overpass',
  'de_palais': 'Palais',
  'de_poseidon': 'Poseidon',
  'de_sanctum': 'Sanctum',
  'de_shelter': 'Shelter',
  'de_thera': 'Thera',
  'de_train': 'Train',
  'de_transit': 'Transit',
  'de_vertigo': 'Vertigo',
  'de_whistle': 'Whistle',
  'rush_001': 'Warehouse',
};

const cs2MaxManualRounds = 500;

/// Largest replay the server accepts. Replays go up in [cs2ReplayChunkBytes]
/// pieces because Cloudflare refuses any single request body over 100 MB.
const cs2MaxReplayBytes = 1024 * 1024 * 1024;
const cs2ReplayChunkBytes = 64 * 1024 * 1024;
final _mapId = RegExp(r'^de_[a-z0-9_]{1,60}$');

String? cs2BombMapId(String raw) {
  final id = raw.trim().toLowerCase().split('/').last;
  if (!_mapId.hasMatch(id)) return null;
  return id == 'de_cobblestone' ? 'de_cbble' : id;
}

String cs2MapName(String id) =>
    cs2Maps[id] ??
    id
        .substring(3)
        .split('_')
        .where((word) => word.isNotEmpty)
        .map((word) => word[0].toUpperCase() + word.substring(1))
        .join(' ');

/// Consecutive rounds are grouped by match and uninterrupted T-side stint.
class Cs2Match {
  Cs2Match(this.map, Iterable<Iterable<Cs2Outcome>> blocks)
      : blocks = List.unmodifiable(blocks.map(List<Cs2Outcome>.unmodifiable));

  factory Cs2Match.fromJson(Map<String, dynamic> json) {
    final map = cs2BombMapId(json['map'] as String);
    final blocks = (json['blocks'] as List)
        .map((block) => (block as String).split('').map(_readOutcome))
        .map((block) => block.toList())
        .toList();
    if (map == null ||
        blocks.isEmpty ||
        blocks.any((block) => block.isEmpty) ||
        blocks.fold(0, (int sum, block) => sum + block.length) >
            cs2MaxManualRounds) {
      throw const FormatException('Invalid CS2 round data.');
    }
    return Cs2Match(map, blocks);
  }

  final String map;
  final List<List<Cs2Outcome>> blocks;

  int get roundCount => blocks.fold(0, (sum, block) => sum + block.length);

  Map<String, Object> toJson() => {
        'map': map,
        'blocks': blocks
            .map((block) => block.map((outcome) => 'abo'[outcome.index]).join())
            .toList(),
      };
}

Cs2Outcome _readOutcome(String value) => switch (value) {
      'a' => Cs2Outcome.a,
      'b' => Cs2Outcome.b,
      'o' => Cs2Outcome.other,
      _ => throw const FormatException('Invalid CS2 outcome.'),
    };

class Cs2Prediction {
  Cs2Prediction(List<int> counts, {required this.conditioned})
      : counts = List.unmodifiable(counts);

  final List<int> counts;
  final bool conditioned;

  int get sampleSize => counts.fold(0, (sum, count) => sum + count);

  List<Cs2Outcome> get ranking => [...Cs2Outcome.values]..sort((a, b) {
      final byCount = counts[b.index].compareTo(counts[a.index]);
      return byCount == 0 ? a.index.compareTo(b.index) : byCount;
    });
}

/// Four rows per map: overall, then the next outcome after A, B and Other.
class Cs2Dataset {
  Cs2Dataset._(this._maps);

  factory Cs2Dataset.empty() => Cs2Dataset._({});

  factory Cs2Dataset.fromJson(Map<String, dynamic> json) {
    if (json['version'] != 1) {
      throw const FormatException('Unsupported CS2 dataset version.');
    }
    final maps = <String, List<int>>{};
    for (final entry in (json['maps'] as Map<String, dynamic>).entries) {
      final counts = (entry.value as List).cast<int>().toList();
      if (cs2BombMapId(entry.key) != entry.key ||
          counts.length != 12 ||
          counts.any((count) => count < 0)) {
        throw const FormatException('Invalid CS2 dataset counts.');
      }
      maps[entry.key] = counts;
    }
    return Cs2Dataset._(maps);
  }

  final Map<String, List<int>> _maps;

  Iterable<String> get maps => _maps.keys;

  int get roundCount => _maps.values
      .fold(0, (sum, counts) => sum + counts[0] + counts[1] + counts[2]);

  void add(Cs2Match match, {int skip = 0}) {
    final counts = _maps.putIfAbsent(match.map, () => List.filled(12, 0));
    for (final block in match.blocks) {
      Cs2Outcome? previous;
      for (final outcome in block.skip(skip)) {
        counts[outcome.index]++;
        if (previous != null) {
          counts[(previous.index + 1) * 3 + outcome.index]++;
        }
        previous = outcome;
      }
      skip = skip > block.length ? skip - block.length : 0;
    }
  }

  Cs2Prediction predict(String map, [Cs2Outcome? previous]) {
    final counts = _maps[map];
    if (counts == null) {
      return Cs2Prediction(const [0, 0, 0], conditioned: false);
    }
    if (previous != null) {
      final offset = (previous.index + 1) * 3;
      final row = counts.sublist(offset, offset + 3);
      if (row.any((count) => count > 0)) {
        return Cs2Prediction(row, conditioned: true);
      }
    }
    return Cs2Prediction(counts.sublist(0, 3), conditioned: false);
  }

  Map<String, Object> toJson() => {
        'version': 1,
        'maps': _maps.map((id, counts) => MapEntry(id, List<int>.of(counts))),
      };
}

/// World units per heatmap cell. CS2 maps span a few thousand units, so a
/// map comes out at roughly 60–120 cells a side.
const cs2HeatCellSize = 64;
const cs2HeatMaxSamples = 200000;
const cs2PathMaxMoves = 200000;

/// A move longer than this many cells in one second is a respawn or a
/// teleport, not a walk, and is left out of the paths.
const cs2PathMaxCellStep = 10;
const _worldLimit = 65536;

/// Player positions sampled every 5 seconds of live round time, binned into
/// [cs2HeatCellSize] cells. Each cell counts T and CT samples separately.
///
/// [paths] joins the cells a player walked between in one second, so the
/// map can draw where people actually go and not just where they stand.
class Cs2Heatmap {
  Cs2Heatmap({
    this.replays = 0,
    this.samples = 0,
    Map<int, List<int>>? cells,
    Map<int, List<int>>? paths,
  })  : cells = cells ?? {},
        paths = paths ?? {};

  /// Reads the parser's `heat` list of `[x, y, team]` samples (team 2 = T,
  /// 3 = CT) and its `moves` list of `[x1, y1, x2, y2, team]` steps.
  factory Cs2Heatmap.fromSamples(Object? raw, [Object? moves]) {
    if (raw is! List || raw.length > cs2HeatMaxSamples) {
      throw const FormatException('Invalid replay positions.');
    }
    final heatmap = Cs2Heatmap(replays: 1);
    for (final sample in raw) {
      if (sample is! List || sample.length != 3) {
        throw const FormatException('Invalid replay position.');
      }
      final [x, y, team] = sample;
      if (!_inWorld(x) || !_inWorld(y) || (team != 2 && team != 3)) {
        throw const FormatException('Invalid replay position.');
      }
      heatmap._count(
          _cellOf(x as int), _cellOf(y as int), team == 2 ? 0 : 1, 1);
    }
    if (moves == null) return heatmap;
    if (moves is! List || moves.length > cs2PathMaxMoves) {
      throw const FormatException('Invalid replay moves.');
    }
    for (final move in moves) {
      if (move is! List || move.length != 5) {
        throw const FormatException('Invalid replay move.');
      }
      final [x1, y1, x2, y2, team] = move;
      if (!_inWorld(x1) ||
          !_inWorld(y1) ||
          !_inWorld(x2) ||
          !_inWorld(y2) ||
          (team != 2 && team != 3)) {
        throw const FormatException('Invalid replay move.');
      }
      heatmap._step(
        _cellOf(x1 as int),
        _cellOf(y1 as int),
        _cellOf(x2 as int),
        _cellOf(y2 as int),
        team == 2 ? 0 : 1,
        1,
      );
    }
    return heatmap;
  }

  static bool _inWorld(Object? value) =>
      value is int && value.abs() <= _worldLimit;

  factory Cs2Heatmap.fromJson(Map<String, dynamic> json) {
    final cell = json['cell'];
    if (cell != null && cell != cs2HeatCellSize) {
      throw const FormatException('Unsupported heatmap cell size.');
    }
    final heatmap = Cs2Heatmap(
      replays: json['replays'] as int,
      samples: json['samples'] as int,
    );
    const limit = _worldLimit ~/ cs2HeatCellSize;
    for (final cell in json['cells'] as List) {
      final [cx, cy, t, ct] = (cell as List).cast<int>();
      if (cx.abs() > limit || cy.abs() > limit || t < 0 || ct < 0) {
        throw const FormatException('Invalid heatmap cell.');
      }
      heatmap.cells[_key(cx, cy)] = [t, ct];
    }
    for (final path in json['paths'] as List? ?? const []) {
      final [ax, ay, bx, by, t, ct] = (path as List).cast<int>();
      if ([ax, ay, bx, by].any((c) => c.abs() > limit) || t < 0 || ct < 0) {
        throw const FormatException('Invalid heatmap path.');
      }
      heatmap._step(ax, ay, bx, by, 0, t);
      heatmap._step(ax, ay, bx, by, 1, ct);
    }
    return heatmap;
  }

  int replays;
  int samples;

  /// Keyed by [_key]; values are `[t, ct]` sample counts.
  final Map<int, List<int>> cells;

  /// Keyed by [_pairKey], one entry per pair of cells whichever way the
  /// players walked; values are `[t, ct]` move counts.
  final Map<int, List<int>> paths;

  /// Every non-empty cell as `(cx, cy, t, ct)`. Cell `cx` covers world x
  /// from `cx * cs2HeatCellSize` up to the next cell.
  Iterable<(int, int, int, int)> get entries => cells.entries.map((entry) {
        final (cx, cy) = _unkey(entry.key);
        return (cx, cy, entry.value[0], entry.value[1]);
      });

  /// Every walked pair of cells as `(ax, ay, bx, by, t, ct)`.
  Iterable<(int, int, int, int, int, int)> get pathEntries =>
      paths.entries.map((entry) {
        final (a, b) = _unpair(entry.key);
        final (ax, ay) = _unkey(a);
        final (bx, by) = _unkey(b);
        return (ax, ay, bx, by, entry.value[0], entry.value[1]);
      });

  /// Total one-second moves recorded in [paths].
  int get moves =>
      paths.values.fold(0, (sum, counts) => sum + counts[0] + counts[1]);

  void add(Cs2Heatmap other) {
    replays += other.replays;
    for (final MapEntry(:key, :value) in other.cells.entries) {
      final (cx, cy) = _unkey(key);
      _count(cx, cy, 0, value[0]);
      _count(cx, cy, 1, value[1]);
    }
    for (final MapEntry(:key, :value) in other.paths.entries) {
      final counts = paths[key] ??= [0, 0];
      counts[0] += value[0];
      counts[1] += value[1];
    }
  }

  void _count(int cx, int cy, int side, int amount) {
    if (amount == 0) return;
    (cells[_key(cx, cy)] ??= [0, 0])[side] += amount;
    samples += amount;
  }

  void _step(int ax, int ay, int bx, int by, int side, int amount) {
    if (amount == 0 || (ax == bx && ay == by)) return;
    if ((ax - bx).abs() > cs2PathMaxCellStep ||
        (ay - by).abs() > cs2PathMaxCellStep) {
      return;
    }
    (paths[_pairKey(_key(ax, ay), _key(bx, by))] ??= [0, 0])[side] += amount;
  }

  Map<String, Object> toJson() => {
        'cell': cs2HeatCellSize,
        'replays': replays,
        'samples': samples,
        'cells': [
          for (final MapEntry(:key, :value) in cells.entries)
            [..._unkeyList(key), value[0], value[1]],
        ],
        if (paths.isNotEmpty)
          'paths': [
            for (final (ax, ay, bx, by, t, ct) in pathEntries)
              [ax, ay, bx, by, t, ct],
          ],
      };

  static int _cellOf(int coordinate) => (coordinate / cs2HeatCellSize).floor();

  static const _offset = 1 << 12;
  static int _key(int cx, int cy) => (cx + _offset) << 13 | (cy + _offset);
  static (int, int) _unkey(int key) =>
      ((key >> 13) - _offset, (key & 0x1fff) - _offset);
  static List<int> _unkeyList(int key) {
    final (cx, cy) = _unkey(key);
    return [cx, cy];
  }

  /// Cell keys fit in 26 bits, so two of them fit in 52 — still exact as a
  /// JavaScript number. Arithmetic, not shifts, keeps it that way on the web.
  static const _pairBase = 1 << 26;
  static int _pairKey(int a, int b) =>
      a < b ? a * _pairBase + b : b * _pairBase + a;
  static (int, int) _unpair(int key) => (key ~/ _pairBase, key % _pairBase);
}
