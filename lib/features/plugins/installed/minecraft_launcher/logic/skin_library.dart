import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../../game_tools/minecraft/data/skin_model.dart';
import '../../text_library/minecraft/player_skin.dart' show skinFromPng;
import 'mc_paths.dart';

class SavedSkin {
  const SavedSkin({
    required this.id,
    required this.name,
    required this.slim,
    required this.addedAt,
  });

  static SavedSkin? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    if (id is! String || !RegExp(r'^[0-9a-f]{40}$').hasMatch(id)) return null;
    return SavedSkin(
      id: id,
      name: json['name'] is String ? json['name'] as String : '',
      slim: json['slim'] == true,
      addedAt: DateTime.fromMillisecondsSinceEpoch(
        json['addedAt'] is int ? json['addedAt'] as int : 0,
      ),
    );
  }

  /// SHA-1 of the stored PNG, also its file name, so the same skin is only
  /// kept once.
  final String id;
  final String name;

  /// Three-pixel arms instead of four.
  final bool slim;
  final DateTime addedAt;

  SavedSkin copyWith({String? name, bool? slim}) => SavedSkin(
    id: id,
    name: name ?? this.name,
    slim: slim ?? this.slim,
    addedAt: addedAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'slim': slim,
    'addedAt': addedAt.millisecondsSinceEpoch,
  };
}

/// Whether [skin] was drawn for three-pixel arms: the fourth column of the
/// right arm's sheet is empty then.
bool skinLooksSlim(McSkin skin) {
  for (var y = 20; y < 32; y++) {
    for (var x = 54; x < 56; x++) {
      if (skin.at(x, y) >> 24 & 0xFF != 0) return false;
    }
  }
  return true;
}

/// The skins kept in `minecraft/skins/`, newest first.
class SkinLibrary {
  SkinLibrary._(this._dir, this._skins);

  final Directory _dir;
  final List<SavedSkin> _skins;

  List<SavedSkin> get skins => List.unmodifiable(_skins);

  static Future<SkinLibrary> open() async {
    final root = await McPaths.root();
    final dir = Directory('${root.path}${Platform.pathSeparator}skins');
    await dir.create(recursive: true);
    final skins = <SavedSkin>[];
    try {
      final index = File('${dir.path}${Platform.pathSeparator}index.json');
      if (await index.exists()) {
        final decoded = jsonDecode(await index.readAsString());
        if (decoded is List) {
          for (final entry in decoded) {
            final skin = SavedSkin.fromJson(entry);
            if (skin != null && _png(dir, skin.id).existsSync()) {
              skins.add(skin);
            }
          }
        }
      }
    } catch (_) {
      // A damaged index starts over; the PNGs stay on disk.
    }
    return SkinLibrary._(dir, skins);
  }

  static File _png(Directory dir, String id) =>
      File('${dir.path}${Platform.pathSeparator}$id.png');

  Future<Uint8List> bytesOf(SavedSkin skin) => _png(_dir, skin.id).readAsBytes();

  /// Adds a skin PNG and returns it, or null when [bytes] is not one. HD
  /// skins are brought down to 64 × 64, the only size the game accepts.
  Future<SavedSkin?> add(
    Uint8List bytes, {
    required String name,
    bool? slim,
  }) async {
    if (skinFromPng(bytes) == null) return null;
    final model = McSkin.fromPng(bytes);
    if (model == null) return null;
    final width = ByteData.sublistView(bytes, 16, 20).getUint32(0);
    final png = width == 64 ? bytes : model.toPng();
    final id = sha1.convert(png).toString();
    final known = _skins.where((s) => s.id == id).firstOrNull;
    if (known != null) return known;
    final saved = SavedSkin(
      id: id,
      name: name.trim(),
      slim: slim ?? skinLooksSlim(model),
      addedAt: DateTime.now(),
    );
    await _png(_dir, id).writeAsBytes(png, flush: true);
    _skins.insert(0, saved);
    await _save();
    return saved;
  }

  Future<void> update(SavedSkin skin) async {
    final index = _skins.indexWhere((s) => s.id == skin.id);
    if (index < 0) return;
    _skins[index] = skin;
    await _save();
  }

  Future<void> remove(SavedSkin skin) async {
    _skins.removeWhere((s) => s.id == skin.id);
    await _save();
    final file = _png(_dir, skin.id);
    if (await file.exists()) await file.delete();
  }

  Future<void> _save() => File(
    '${_dir.path}${Platform.pathSeparator}index.json',
  ).writeAsString(jsonEncode([for (final skin in _skins) skin.toJson()]));
}
