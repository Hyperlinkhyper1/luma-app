import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'homescreen_models.dart';
import 'native/homescreen_native.dart';

/// Something that is installed on this PC.
typedef InstalledApp = ({String name, String target});

/// The layout of the homescreen on this device, with undo. It holds paths of
/// this PC, so it stays here and is not synced.
class HomescreenRepository extends ChangeNotifier {
  HomescreenRepository({HomescreenNative? native, this._folder})
    : native = native ?? HomescreenNative.forThisDevice();

  final HomescreenNative? native;
  Directory? _folder;

  static const _maxUndo = 60;
  static const _saveDelay = Duration(milliseconds: 400);

  HomeLayout _layout = const HomeLayout();
  bool _enabled = false;
  bool _hideDesktopIcons = false;
  bool _hideTaskbar = false;
  bool _taskbarChanged = false;
  bool _loaded = false;
  bool _disposed = false;
  final _undo = <HomeLayout>[];
  final _redo = <HomeLayout>[];
  String? _lastEdit;
  Timer? _saveTimer;
  Future<void>? _loading;
  Future<void> _writing = Future.value();
  Future<List<InstalledApp>>? _apps;
  final _icons = <String, Future<String?>>{};

  bool get loaded => _loaded;
  HomeLayout get layout => _layout;

  /// Whether the layout is on the real desktop.
  bool get enabled => _enabled;
  bool get hideDesktopIcons => _hideDesktopIcons;
  bool get hideTaskbar => _hideTaskbar;

  /// Whether the Windows taskbar hides itself because luma asked it to.
  bool get taskbarChanged => _taskbarChanged;
  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  Future<void> load() => _loading ??= _load();

  Future<Directory> _home() async => _folder ??= Directory(
    p.join((await getApplicationSupportDirectory()).path, 'homescreen'),
  );

  Future<File> _file() async =>
      File(p.join((await _home()).path, 'layout.json'));

  Future<void> _load() async {
    final file = await _file();
    try {
      if (await file.exists()) {
        final json =
            jsonDecode(await file.readAsString()) as Map<String, dynamic>;
        _enabled = json['enabled'] == true;
        _hideDesktopIcons = json['hideDesktopIcons'] == true;
        _hideTaskbar = json['hideTaskbar'] == true;
        _taskbarChanged = json['taskbarChanged'] == true;
        _layout = HomeLayout.fromJson(
          Map<String, dynamic>.from(json['layout'] as Map? ?? const {}),
        );
      }
    } catch (error) {
      debugPrint('The homescreen layout could not be read: $error');
      // Kept for the user, because the next save replaces the original.
      try {
        await file.copy('${file.path}.unreadable');
      } catch (_) {}
    }
    _loaded = true;
    if (!_disposed) notifyListeners();
    unawaited(_removeUnusedPictures());
  }

  /// Changes the layout. Edits with the same [merge] that follow each other,
  /// such as the steps of one drag, are undone together.
  void edit(HomeLayout Function(HomeLayout layout) change, {String? merge}) {
    final next = change(_layout);
    if (merge == null || merge != _lastEdit) {
      _undo.add(_layout);
      if (_undo.length > _maxUndo) _undo.removeAt(0);
    }
    _lastEdit = merge;
    _redo.clear();
    _set(next);
  }

  /// Ends a drag, so the next one is undone by itself.
  void endEdit() => _lastEdit = null;

  void undo() => _step(_undo, _redo);
  void redo() => _step(_redo, _undo);

  void _step(List<HomeLayout> from, List<HomeLayout> to) {
    if (from.isEmpty) return;
    to.add(_layout);
    _lastEdit = null;
    _set(from.removeLast());
  }

  void _set(HomeLayout layout) {
    _layout = layout;
    _changed();
  }

  void updateItem(
    String id,
    HomeItem Function(HomeItem item) change, {
    String? merge,
  }) => edit(
    (layout) => layout.copyWith(
      items: [
        for (final item in layout.items) item.id == id ? change(item) : item,
      ],
    ),
    merge: merge,
  );

  void updateTaskbar(
    TaskbarConfig Function(TaskbarConfig taskbar) change, {
    String? merge,
  }) => edit(
    (layout) => layout.copyWith(taskbar: change(layout.taskbar)),
    merge: merge,
  );

  static int _lastId = 0;
  static String newId() =>
      '${DateTime.now().microsecondsSinceEpoch}-${_lastId++}';

  set enabled(bool value) {
    _enabled = value;
    _changed();
  }

  set hideDesktopIcons(bool value) {
    _hideDesktopIcons = value;
    _changed();
  }

  set hideTaskbar(bool value) {
    _hideTaskbar = value;
    _changed();
  }

  set taskbarChanged(bool value) {
    if (value == _taskbarChanged) return;
    _taskbarChanged = value;
    _changed();
  }

  void _changed() {
    notifyListeners();
    _saveTimer?.cancel();
    _saveTimer = Timer(_saveDelay, () => unawaited(save()));
  }

  /// Writes the layout next to the old one first, so a crash leaves one whole.
  Future<void> save() {
    _saveTimer?.cancel();
    _saveTimer = null;
    if (!_loaded) return Future.value();
    final text = jsonEncode({
      'version': 1,
      'enabled': _enabled,
      'hideDesktopIcons': _hideDesktopIcons,
      'hideTaskbar': _hideTaskbar,
      'taskbarChanged': _taskbarChanged,
      'layout': _layout.toJson(),
    });
    return _writing = _writing.then((_) async {
      try {
        final file = await _file();
        await file.parent.create(recursive: true);
        final next = File('${file.path}.new');
        await next.writeAsString(text, flush: true);
        await next.rename(file.path);
      } catch (error) {
        debugPrint('The homescreen layout could not be saved: $error');
      }
    });
  }

  /// Every app Windows lists in its Start menu.
  Future<List<InstalledApp>> apps() => _apps ??= _listApps();

  Future<List<InstalledApp>> _listApps() async {
    final found = await native?.apps() ?? const [];
    final apps = [
      for (final app in found)
        (name: app['name'] as String, target: app['target'] as String),
    ];
    apps.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    // Asked again next time, so a newly installed app shows up.
    _apps = null;
    return apps;
  }

  Future<Directory> _pictures() async {
    final folder = Directory(p.join((await _home()).path, 'pictures'));
    await folder.create(recursive: true);
    return folder;
  }

  /// A picture of the icon Windows shows for [target], as a path.
  Future<String?> iconOf(String target) =>
      _icons.putIfAbsent(target, () => _readIcon(target));

  Future<String?> _readIcon(String target) async {
    try {
      final icon = await native?.icon(target);
      if (icon == null) return null;
      final png = await compute(encodeIcon, (
        width: icon['width'] as int,
        height: icon['height'] as int,
        pixels: icon['pixels'] as Uint8List,
      ));
      return await _keep(png, '.png');
    } catch (error) {
      debugPrint('No icon for a shortcut: $error');
      return null;
    }
  }

  /// Copies a picture into luma's own folder, so the original can go.
  Future<String> keepPicture(String path) async =>
      _keep(await File(path).readAsBytes(), p.extension(path).toLowerCase());

  Future<String> _keep(Uint8List bytes, String extension) async {
    final name = sha256.convert(bytes).toString().substring(0, 24);
    final file = File(p.join((await _pictures()).path, '$name$extension'));
    if (!await file.exists()) await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  /// Only at startup, when there is nothing to undo that may need them.
  Future<void> _removeUnusedPictures() async {
    try {
      final used = _layout.pictures.map(p.normalize).toSet();
      final folder = Directory(p.join((await _home()).path, 'pictures'));
      if (!await folder.exists()) return;
      final old = DateTime.now().subtract(const Duration(days: 1));
      await for (final file in folder.list()) {
        if (file is File &&
            !used.contains(p.normalize(file.path)) &&
            (await file.lastModified()).isBefore(old)) {
          await file.delete();
        }
      }
    } catch (error) {
      debugPrint('Old homescreen pictures stay for now: $error');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    if (_saveTimer != null) unawaited(save());
    super.dispose();
  }
}

/// Turns the premultiplied BGRA of a Windows icon into a PNG.
Uint8List encodeIcon(({int width, int height, Uint8List pixels}) icon) {
  final pixels = Uint8List.fromList(icon.pixels);
  var transparent = true;
  for (var i = 3; i < pixels.length; i += 4) {
    if (pixels[i] != 0) {
      transparent = false;
      break;
    }
  }
  for (var i = 0; i < pixels.length; i += 4) {
    // Icons from before Windows XP have no alpha at all.
    final alpha = transparent ? 255 : pixels[i + 3];
    pixels[i + 3] = alpha;
    if (alpha == 0 || alpha == 255) continue;
    for (var channel = i; channel < i + 3; channel++) {
      pixels[channel] = (pixels[channel] * 255 ~/ alpha).clamp(0, 255);
    }
  }
  return img.encodePng(
    img.Image.fromBytes(
      width: icon.width,
      height: icon.height,
      bytes: pixels.buffer,
      numChannels: 4,
      order: img.ChannelOrder.bgra,
    ),
  );
}
