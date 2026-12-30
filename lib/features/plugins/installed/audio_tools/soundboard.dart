import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:hotkey_manager/hotkey_manager.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'audio_types.dart';
import 'sound_decoder.dart';

/// What the file picker and drag and drop take.
const kSoundExtensions = ['mp3', 'wav', 'm4a', 'aac', 'flac', 'wma'];

class SoundClip {
  const SoundClip({
    required this.id,
    required this.name,
    required this.file,
    this.volume = 1,
    this.hotKey,
  });

  final String id;
  final String name;

  /// The name of luma's own copy, so the original may be moved or deleted.
  final String file;
  final double volume;
  final HotKey? hotKey;

  SoundClip copyWith({String? name, double? volume}) => SoundClip(
    id: id,
    name: name ?? this.name,
    file: file,
    volume: volume ?? this.volume,
    hotKey: hotKey,
  );

  SoundClip withHotKey(HotKey? hotKey) =>
      SoundClip(id: id, name: name, file: file, volume: volume, hotKey: hotKey);

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'file': file,
    'volume': volume,
    if (hotKey != null) 'hotKey': hotKey!.toJson(),
  };

  static SoundClip? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final name = json['name'];
    final file = json['file'];
    if (id is! String || name is! String || file is! String) return null;
    if (p.basename(file) != file) return null;
    HotKey? hotKey;
    final key = json['hotKey'];
    if (key is Map) {
      try {
        hotKey = normalizedHotKey(HotKey.fromJson(key.cast<String, dynamic>()));
      } catch (_) {
        // The sound still works without its shortcut.
      }
    }
    return SoundClip(
      id: id,
      name: name,
      file: file,
      volume: ((json['volume'] as num?)?.toDouble() ?? 1).clamp(0.0, 1.0),
      hotKey: hotKey,
    );
  }
}

/// A null modifiers list crashes the native Windows plugin.
HotKey normalizedHotKey(HotKey key) => HotKey(
  identifier: key.identifier,
  key: key.key,
  modifiers: key.modifiers ?? const [],
  scope: HotKeyScope.system,
);

/// A global shortcut takes its key away from every other app, so a plain
/// letter or digit can't be one.
bool isUsableSoundShortcut(HotKey key) {
  final modifiers = key.modifiers ?? const <HotKeyModifier>[];
  if (modifiers.any((m) => m != HotKeyModifier.shift)) return true;
  // F1–F12, F13–F24 and the number pad, as USB key codes: the names of keys
  // only exist in debug builds.
  final code = key.physicalKey.usbHidUsage;
  return (code >= 0x7003a && code <= 0x70045) ||
      (code >= 0x70068 && code <= 0x70073) ||
      (code >= 0x70054 && code <= 0x70063);
}

bool _sameShortcut(HotKey a, HotKey b) =>
    a.physicalKey == b.physicalKey &&
    setEquals(a.modifiers?.toSet() ?? {}, b.modifiers?.toSet() ?? {});

/// Global shortcuts, replaceable in tests.
class SoundShortcuts {
  const SoundShortcuts();

  Future<void> register(HotKey key, void Function() onPressed) =>
      hotKeyManager.register(key, keyDownHandler: (_) => onPressed());

  Future<void> unregister(HotKey key) => hotKeyManager.unregister(key);
}

/// Plays on the speakers only, for when the microphone is off.
class SoundPreview {
  final _players = <String, AudioPlayer>{};

  Future<void> play(
    String id,
    String path,
    double volume,
    void Function() onEnded,
  ) async {
    await stop(id);
    final player = _players[id] = AudioPlayer();
    player.onPlayerComplete.listen((_) {
      if (_players[id] != player) return;
      unawaited(stop(id));
      onEnded();
    });
    await player.play(DeviceFileSource(path), volume: volume);
  }

  void setVolume(String id, double volume) =>
      unawaited(_players[id]?.setVolume(volume));

  Future<void> stop(String id) async => _players.remove(id)?.dispose();
}

/// The user's own sounds and the shortcuts that play them. They stay on this
/// device: the files can be large, and a shortcut that suits one keyboard may
/// not suit another.
class Soundboard extends ChangeNotifier {
  Soundboard({
    @visibleForTesting Future<Directory> Function()? folder,
    @visibleForTesting Future<Float32List> Function(String path)? decode,
    @visibleForTesting this._shortcuts = const SoundShortcuts(),
    @visibleForTesting SoundPreview? preview,
  }) : _findFolder = folder ?? _defaultFolder,
       _decode = decode ?? decodeSound,
       _preview = preview ?? SoundPreview();

  static Future<Directory> _defaultFolder() async => Directory(
    p.join((await getApplicationSupportDirectory()).path, 'soundboard'),
  );

  final Future<Directory> Function() _findFolder;
  final Future<Float32List> Function(String path) _decode;
  final SoundShortcuts _shortcuts;
  final SoundPreview _preview;

  /// Short sounds are kept decoded, so they start at once.
  static const _keptSamples = 48000 * 30;

  Directory? _folder;
  List<SoundClip> _clips = const [];
  double _volume = 0.8;
  bool _hear = true;
  bool _adding = false;
  final _decoded = <String, Float32List>{};

  /// Sound id → which press of play it is, so a sound that was stopped while
  /// it was still being read doesn't start after all.
  final _playing = <String, int>{};
  int _presses = 0;
  final _registered = <String, HotKey>{};
  Timer? _saveTimer;
  Future<void> _saving = Future.value();
  SoundOutput? _output;
  bool _disposed = false;

  List<SoundClip> get clips => _clips;
  double get volume => _volume;

  /// Whether the user hears the sounds too while others do.
  bool get hear => _hear;
  bool get adding => _adding;
  bool get live => _output != null;
  bool isPlaying(String id) => _playing.containsKey(id);
  bool get anyPlaying => _playing.isNotEmpty;

  SoundClip? _clip(String id) {
    for (final c in _clips) {
      if (c.id == id) return c;
    }
    return null;
  }

  Future<void> init() async {
    try {
      final folder = _folder = await _findFolder();
      final file = File(p.join(folder.path, 'soundboard.json'));
      if (await file.exists()) {
        final data = jsonDecode(await file.readAsString());
        if (data is Map) {
          _volume = ((data['volume'] as num?)?.toDouble() ?? _volume).clamp(
            0.0,
            1.0,
          );
          _hear = data['hear'] as bool? ?? _hear;
          _clips = [
            for (final json in data['clips'] as List? ?? const [])
              ?SoundClip.fromJson(json),
          ];
        }
      }
    } catch (_) {
      // Best-effort load; an unreadable list starts empty.
    }
    for (final clip in _clips) {
      await _register(clip);
    }
    _changed(save: false);
  }

  /// Copies [paths] into luma's folder. Returns the names of the files
  /// Windows can't play, which are left out.
  Future<List<String>> add(List<String> paths) async {
    if (_adding || paths.isEmpty) return const [];
    _adding = true;
    _changed(save: false);
    final refused = <String>[];
    for (final path in paths) {
      try {
        final samples = await _decode(path);
        final folder = _folder ??= await _findFolder();
        await folder.create(recursive: true);
        final id = _newId();
        final file = '$id${p.extension(path).toLowerCase()}';
        await File(path).copy(p.join(folder.path, file));
        _keep(id, samples);
        _clips = [
          ..._clips,
          SoundClip(id: id, name: p.basenameWithoutExtension(path), file: file),
        ];
        _changed();
      } catch (_) {
        refused.add(p.basename(path));
      }
    }
    _adding = false;
    _changed(save: false);
    return refused;
  }

  String _newId() {
    var n = DateTime.now().microsecondsSinceEpoch;
    while (_clip('$n') != null) {
      n++;
    }
    return '$n';
  }

  void _keep(String id, Float32List samples) {
    if (samples.length <= _keptSamples) _decoded[id] = samples;
  }

  String? pathOf(SoundClip clip) {
    final folder = _folder;
    return folder == null ? null : p.join(folder.path, clip.file);
  }

  /// Plays a sound, or stops it when it is playing. Returns false when its
  /// file can't be read any more.
  Future<bool> toggle(String id) async {
    if (isPlaying(id)) {
      stop(id);
      return true;
    }
    final clip = _clip(id);
    final path = clip == null ? null : pathOf(clip);
    if (path == null) return false;
    final press = _playing[id] = ++_presses;
    final output = _output;
    notifyListeners();
    try {
      if (output == null) {
        await _preview.play(id, path, _volumeOf(id), () => ended(id));
        if (_playing[id] != press && !isPlaying(id)) await _preview.stop(id);
        return true;
      }
      final samples = _decoded[id] ?? await _decode(path);
      if (_clip(id) != null) _keep(id, samples);
      if (_playing[id] != press || _output != output) return true;
      output.playSound(id, samples, _volumeOf(id));
      return true;
    } catch (_) {
      if (_playing[id] == press) ended(id);
      return false;
    }
  }

  double _volumeOf(String id) => (_clip(id)?.volume ?? 1) * _volume;

  void stop(String id) {
    if (_playing.remove(id) == null) return;
    _output?.stopSound(id);
    unawaited(_preview.stop(id));
    _changed(save: false);
  }

  void stopAll() => [..._playing.keys].forEach(stop);

  void ended(String id) {
    if (_playing.remove(id) != null) _changed(save: false);
  }

  /// Called as the microphone goes on and off.
  void attach(SoundOutput? output) {
    if (identical(output, _output)) return;
    stopAll();
    _output = output;
    _changed(save: false);
  }

  void setHear(bool value) {
    _hear = value;
    _changed();
  }

  void setVolume(double value) {
    _volume = value.clamp(0.0, 1.0);
    _playing.keys.forEach(_sendVolume);
    _changed();
  }

  void setClipVolume(String id, double value) {
    _replace(id, (c) => c.copyWith(volume: value.clamp(0.0, 1.0)));
    if (isPlaying(id)) _sendVolume(id);
  }

  void _sendVolume(String id) {
    _output?.setSoundVolume(id, _volumeOf(id));
    if (_output == null) _preview.setVolume(id, _volumeOf(id));
  }

  void rename(String id, String name) {
    final trimmed = name.trim();
    if (trimmed.isNotEmpty) _replace(id, (c) => c.copyWith(name: trimmed));
  }

  void _replace(String id, SoundClip Function(SoundClip) change) {
    _clips = [for (final c in _clips) c.id == id ? change(c) : c];
    _changed();
  }

  /// Removes the sound and luma's copy of it, never the original.
  Future<void> remove(String id) async {
    final clip = _clip(id);
    if (clip == null) return;
    stop(id);
    await _unregister(id);
    _clips = [
      for (final c in _clips)
        if (c.id != id) c,
    ];
    _decoded.remove(id);
    _changed();
    try {
      await File(pathOf(clip)!).delete();
    } catch (_) {
      // Already gone, or still open for a moment; it is no longer listed.
    }
  }

  /// A shortcut belongs to one sound, so it moves when another had it.
  /// Returns false when Windows wouldn't register it.
  Future<bool> setHotKey(String id, HotKey? key) async {
    final wanted = key == null ? null : normalizedHotKey(key);
    if (wanted != null) {
      for (final other in _clips) {
        final theirs = other.hotKey;
        if (other.id != id && theirs != null && _sameShortcut(theirs, wanted)) {
          await _unregister(other.id);
          _replace(other.id, (c) => c.withHotKey(null));
        }
      }
    }
    await _unregister(id);
    _replace(id, (c) => c.withHotKey(wanted));
    final clip = _clip(id);
    if (clip == null || await _register(clip)) return true;
    _replace(id, (c) => c.withHotKey(null));
    return false;
  }

  Future<bool> _register(SoundClip clip) async {
    final key = clip.hotKey;
    if (key == null) return true;
    try {
      await _shortcuts.register(key, () => unawaited(toggle(clip.id)));
      _registered[clip.id] = key;
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _unregister(String id) async {
    final key = _registered.remove(id);
    if (key == null) return;
    try {
      await _shortcuts.unregister(key);
    } catch (_) {}
  }

  void _changed({bool save = true}) {
    if (_disposed) return;
    notifyListeners();
    if (!save) return;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 400), _save);
  }

  Future<void> _save() {
    final folder = _folder;
    if (folder == null) return _saving;
    final text = jsonEncode({
      'volume': _volume,
      'hear': _hear,
      'clips': [for (final c in _clips) c.toJson()],
    });
    return _saving = _saving.then((_) async {
      try {
        await folder.create(recursive: true);
        final whole = File(p.join(folder.path, 'soundboard.json.new'));
        await whole.writeAsString(text, flush: true);
        await whole.rename(p.join(folder.path, 'soundboard.json'));
      } catch (_) {
        // Best-effort save; a failure here shouldn't crash the app.
      }
    });
  }

  @override
  void dispose() {
    stopAll();
    _disposed = true;
    if (_saveTimer?.isActive ?? false) {
      _saveTimer!.cancel();
      unawaited(_save());
    }
    super.dispose();
  }
}
