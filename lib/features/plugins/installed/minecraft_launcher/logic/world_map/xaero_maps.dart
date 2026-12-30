import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import '../../minecraft_launcher_repository.dart';
import '../external_instance_import.dart';
import '../mc_paths.dart';
import 'world_map.dart';

/// One map of a world: a dimension, or a layer of caves in it.
class XaeroLayer {
  const XaeroLayer({
    required this.dimension,
    required this.files,
    this.name,
    this.cave,
    this.fromSave = false,
  });

  /// Such as `minecraft:the_nether`.
  final String dimension;

  /// The name Xaero's gave it when a server has several maps per dimension.
  final String? name;

  /// The height of a cave layer in steps of 16 blocks, null for the surface.
  final int? cave;

  /// The files of the 512×512 pieces that were explored.
  final Map<(int, int), String> files;

  /// Whether [files] are the world's own. Xaero's keeps no blocks of a
  /// singleplayer world, because it reads those from the world as well.
  final bool fromSave;
}

/// A world or server that was mapped with Xaero's World Map.
class XaeroMap {
  const XaeroMap({
    required this.world,
    required this.server,
    required this.source,
    required this.used,
    required this.layers,
  });

  final String world;
  final bool server;

  /// The instance it was found in.
  final String source;
  final DateTime used;

  /// The surface of the overworld first, when it is there.
  final List<XaeroLayer> layers;
}

/// Finds the maps that Xaero's World Map keeps in game folders. It only reads.
class XaeroMaps {
  const XaeroMaps._();

  static final _sep = Platform.pathSeparator;
  static final _region = RegExp(r'^(-?\d+)_(-?\d+)\.(zip|xaero)$');

  /// Everything in luma's own instances, in Mojang's launcher and in the other
  /// launchers luma knows. The last played comes first.
  static Future<List<XaeroMap>> findAll(
    MinecraftLauncherRepository? launcher,
  ) async {
    final games = <String, String>{};
    void add(Directory folder, String name) =>
        games.putIfAbsent(McPaths.normalizeFolder(folder), () => name);
    if (launcher != null) {
      for (final instance in await launcher.watchInstances().first) {
        try {
          add(await McPaths.instanceDir(instance.id), instance.name);
        } on Exception {
          // Linked to a folder that is gone.
        }
      }
    }
    if (_official case final official?) add(official, 'Minecraft Launcher');
    try {
      for (final each in await ExternalInstanceScanner.scanAll()) {
        add(each.gameDir, each.name);
      }
    } on Exception {
      // The other launchers are an extra.
    }
    return Isolate.run(() {
      final found = [
        for (final MapEntry(key: path, value: name) in games.entries)
          ..._inGame(path, name),
      ];
      return _sorted(found);
    });
  }

  /// The folder of Mojang's own launcher.
  static Directory? get _official {
    final env = Platform.environment;
    final base = env[Platform.isWindows ? 'APPDATA' : 'HOME'];
    if (base == null) return null;
    return Directory(
      Platform.isMacOS
          ? '$base/Library/Application Support/minecraft'
          : '$base$_sep.minecraft',
    );
  }

  /// What is in a folder the user picked: a game folder, a folder with
  /// instances, Xaero's own folder, or one world or dimension in it.
  static Future<List<XaeroMap>> findIn(String path) =>
      Isolate.run(() => _sorted(_inFolder(path)));

  static List<XaeroMap> _sorted(List<XaeroMap> maps) =>
      maps..sort((a, b) => b.used.compareTo(a.used));

  static List<XaeroMap> _inFolder(String picked) {
    final path = McPaths.normalizeFolder(Directory(picked));
    final name = _name(path);
    for (final look in [
      () => _inGame(path, name),
      () => [
        if (_folders(path).any(_isWorld)) ..._inRoot(path, _gameOf(path), name),
      ],
      () => [
        if (_isWorld(path))
          ?_world(path, _gameOf(Directory(path).parent.path), ''),
      ],
      () {
        final layers = _layers(path, _dimension(name), const {});
        return [
          if (layers.isNotEmpty)
            XaeroMap(
              world: _name(Directory(path).parent.path),
              server: true,
              source: '',
              used: _used(path),
              layers: layers,
            ),
        ];
      },
      () => [
        for (final child in _folders(path)) ...[
          ..._inGame(child, _name(child)),
          // Prism Launcher and MultiMC keep the game one folder deeper.
          for (final inner in const ['.minecraft', 'minecraft'])
            ..._inGame('$child$_sep$inner', _name(child)),
        ],
      ],
    ]) {
      final found = look();
      if (found.isNotEmpty) return found;
    }
    return [];
  }

  /// Whether this is a world in Xaero's folder, and not that folder itself or
  /// a dimension.
  static bool _isWorld(String folder) =>
      File('$folder${_sep}server_config.txt').existsSync() ||
      _folders(
        folder,
      ).any((child) => const {'null', 'DIM-1', 'DIM1'}.contains(_name(child)));

  static List<XaeroMap> _inGame(String game, String source) => [
    // The second is where it was until 2024.
    for (final root in ['xaero${_sep}world-map', 'XaeroWorldMap'])
      ..._inRoot('$game$_sep$root', game, source),
  ];

  /// The game folder that Xaero's folder [root] is in.
  static String? _gameOf(String root) => switch (_name(root)) {
    'world-map' => Directory(root).parent.parent.path,
    'XaeroWorldMap' => Directory(root).parent.path,
    _ => null,
  };

  static List<XaeroMap> _inRoot(String root, String? game, String source) => [
    for (final folder in _folders(root)) ?_world(folder, game, source),
  ];

  static XaeroMap? _world(String folder, String? game, String source) {
    final id = _name(folder);
    final names = <String, String>{..._mapNames(folder, 'server_config.txt')};
    final layers = [
      for (final dimension in _folders(folder))
        ..._layers(dimension, _dimension(_name(dimension)), names),
    ];
    final server = id.startsWith('Multiplayer_') || id.startsWith('Realms_');
    var world = id;
    for (final (code, character) in const [
      ('^us^', '_'),
      ('%us%', '_'),
      ('^fs^', '/'),
      ('^bs^', r'\'),
    ]) {
      world = world.replaceAll(code, character);
    }
    if (layers.isEmpty && !server && game != null && _isFileName(world)) {
      final save = '$game${_sep}saves$_sep$world';
      try {
        for (final each in WorldMap.readDimensions(save)) {
          layers.add(
            XaeroLayer(
              dimension: each.id,
              fromSave: true,
              files: {
                for (final (x, z) in each.regions.keys)
                  (x, z): '${each.folder}${_sep}r.$x.$z.mca',
              },
            ),
          );
        }
      } on FileSystemException {
        // The world is gone, and with it what the map was made of.
      }
    }
    if (layers.isEmpty) return null;
    const order = [
      WorldDimension.overworld,
      WorldDimension.nether,
      WorldDimension.end,
    ];
    int rank(XaeroLayer layer) {
      final at = order.indexOf(layer.dimension);
      return (at < 0 ? order.length : at) * 2 + (layer.cave == null ? 0 : 1);
    }

    layers.sort((a, b) {
      final byKind = rank(a).compareTo(rank(b));
      if (byKind != 0) return byKind;
      if (a.cave != null && b.cave != null) return b.cave!.compareTo(a.cave!);
      return b.files.length.compareTo(a.files.length);
    });
    return XaeroMap(
      world: server
          ? world.substring(world.indexOf('_') + 1).replaceAll('§', ':')
          : world,
      server: server,
      source: source,
      used: _used(folder),
      layers: layers,
    );
  }

  static bool _isFileName(String name) =>
      name.isNotEmpty &&
      name != '.' &&
      name != '..' &&
      !name.contains('/') &&
      !name.contains(r'\');

  static List<XaeroLayer> _layers(
    String folder,
    String dimension,
    Map<String, String> serverNames,
  ) {
    final names = {
      ...serverNames,
      ..._mapNames(folder, 'dimension_config.txt'),
    };
    final maps = [
      for (final child in _folders(folder))
        if (_name(child) case final name
            when name != 'caves' && !name.startsWith('cache'))
          child,
    ];
    List<XaeroLayer> read(String path, String? name) => [
      if (_files(path) case final files when files.isNotEmpty)
        XaeroLayer(dimension: dimension, name: name, files: files),
      for (final cave in _folders('$path${_sep}caves'))
        if (int.tryParse(_name(cave)) case final int height)
          if (_files(cave) case final files when files.isNotEmpty)
            XaeroLayer(
              dimension: dimension,
              name: name,
              cave: height,
              files: files,
            ),
    ];

    final found = [for (final map in maps) (map, read(map, null))]
      ..removeWhere((m) => m.$2.isEmpty);
    // Files next to those folders are leftovers from before Xaero's kept
    // several maps per dimension.
    if (found.isEmpty) return read(folder, null);
    if (found.length == 1) return found.single.$2;
    return [
      for (final (map, _) in found)
        ...read(map, names[_name(map)] ?? _name(map).split(r'$').last),
    ];
  }

  /// `MWName:mw$default:Map 1`
  static Map<String, String> _mapNames(String folder, String file) {
    final names = <String, String>{};
    try {
      for (final line in File('$folder$_sep$file').readAsLinesSync()) {
        final parts = line.split(':');
        if (parts.length < 3 || parts.first != 'MWName') continue;
        names[parts[1]] = parts.skip(2).join(':');
      }
    } on FileSystemException {
      // Only there once the user has opened the map.
    }
    return names;
  }

  static String _dimension(String folder) => switch (folder) {
    'null' || 'overworld' => WorldDimension.overworld,
    'DIM-1' || 'the_nether' => WorldDimension.nether,
    'DIM1' || 'the_end' => WorldDimension.end,
    _ => folder.replaceFirst(r'$', ':').replaceAll('%', '/'),
  };

  static Map<(int, int), String> _files(String folder) {
    final files = <(int, int), String>{};
    for (final entry in _list(folder)) {
      final match = _region.firstMatch(_name(entry.path));
      if (entry is! File || match == null) continue;
      final spot = (int.parse(match[1]!), int.parse(match[2]!));
      // When both are there, the zip is the newer one.
      if (match[3] == 'zip' || !files.containsKey(spot)) {
        files[spot] = entry.path;
      }
    }
    return files;
  }

  /// When the world was last played, from what Xaero's writes each time.
  static DateTime _used(String folder) {
    var used = DateTime.fromMillisecondsSinceEpoch(0);
    void look(String path, int deeper) {
      final time = FileStat.statSync(path).modified;
      if (time.isAfter(used)) used = time;
      if (deeper == 0) return;
      for (final child in _folders(path)) {
        look(child, deeper - 1);
      }
    }

    look(folder, 2);
    return used;
  }

  static String _name(String path) => path.substring(
    math.max(path.lastIndexOf(_sep), path.lastIndexOf('/')) + 1,
  );

  static List<String> _folders(String path) => [
    for (final entry in _list(path))
      if (entry is Directory) entry.path,
  ];

  static List<FileSystemEntity> _list(String path) {
    try {
      return Directory(path).listSync(followLinks: false);
    } on FileSystemException {
      return const [];
    }
  }
}
