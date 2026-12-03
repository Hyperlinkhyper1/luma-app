import 'dart:convert';
import 'dart:io';

import 'package:cs2_dataset/cs2_dataset.dart';

import 'util.dart';

/// Per-map heatmaps accumulated from every replay the admin stages.
class Cs2HeatmapStore {
  Cs2HeatmapStore(String root) : _file = File('$root/cs2-heatmaps.json') {
    if (!_file.existsSync()) return;
    final json = jsonDecode(_file.readAsStringSync()) as Map<String, dynamic>;
    if (json['version'] != 1 || json['cell'] != cs2HeatCellSize) return;
    for (final MapEntry(:key, :value)
        in (json['maps'] as Map<String, dynamic>).entries) {
      _maps[key] = Cs2Heatmap.fromJson(value as Map<String, dynamic>);
    }
  }

  final File _file;
  final _lock = AsyncLock();
  final _maps = <String, Cs2Heatmap>{};

  Cs2Heatmap? operator [](String map) => _maps[map];

  /// `map id → sample count`, for the dashboard's map picker.
  Map<String, int> get samplesByMap =>
      {for (final MapEntry(:key, :value) in _maps.entries) key: value.samples};

  Future<void> add(String map, Cs2Heatmap heatmap) =>
      _lock.synchronized(() async {
        if (heatmap.samples == 0) return;
        final merged = Cs2Heatmap()..add(_maps[map] ?? Cs2Heatmap());
        merged.add(heatmap);
        final next = {..._maps, map: merged};
        await atomicWriteString(
            _file.path,
            jsonEncode({
              'version': 1,
              'cell': cs2HeatCellSize,
              'maps': next.map((id, value) => MapEntry(id, value.toJson())),
            }));
        _maps[map] = merged;
      });

  Map<String, Object?> describe(String map) => {
        'map': map,
        'name': cs2MapName(map),
        ...(_maps[map] ?? Cs2Heatmap()).toJson(),
      };
}
