import 'dart:convert';

import 'package:flutter/services.dart';

import 'cosmetics.dart';
import 'emotes.dart';

/// Everything there is to wear and do, read from
/// `assets/minecraft_cosmetics/`, which `tool/minecraft_cosmetics/` writes.
/// The Luma Client carries the same files.
class CosmeticCatalogue {
  CosmeticCatalogue(this.cosmetics, this.emotes, {AssetBundle? bundle})
    : _bundle = bundle ?? rootBundle;

  static const path = 'assets/minecraft_cosmetics/catalogue.json';
  static Future<CosmeticCatalogue>? _loading;

  static Future<CosmeticCatalogue> load() => _loading ??= () async {
    try {
      final json =
          jsonDecode(await rootBundle.loadString(path, cache: false))
              as Map<String, dynamic>;
      return CosmeticCatalogue(
        [
          for (final cosmetic in json['cosmetics'] as List)
            Cosmetic.fromJson(cosmetic as Map<String, dynamic>),
        ],
        [
          for (final emote in json['emotes'] as List)
            Emote.fromJson(emote as Map<String, dynamic>),
        ],
      );
    } catch (_) {
      _loading = null;
      rethrow;
    }
  }();

  final List<Cosmetic> cosmetics;
  final List<Emote> emotes;
  final AssetBundle _bundle;
  final _textures = <String, Future<AvatarTexture>>{};

  Cosmetic? cosmetic(String? id) =>
      cosmetics.where((c) => c.id == id).firstOrNull;

  Emote? emote(String? id) => emotes.where((e) => e.id == id).firstOrNull;

  Future<AvatarTexture> texture(Cosmetic cosmetic, String variant) {
    final path = Cosmetic.texturePath(cosmetic.id, cosmetic.variantOr(variant));
    return _textures[path] ??= _bundle
        .load(path)
        .then(
          (data) => AvatarTexture.fromPng(
            data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          )!,
        );
  }
}
