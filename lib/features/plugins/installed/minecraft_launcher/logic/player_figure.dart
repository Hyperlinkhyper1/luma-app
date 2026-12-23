import 'package:flutter/foundation.dart';

import '../../game_tools/minecraft/data/skin_model.dart';
import '../../text_library/minecraft/player_skin.dart' show fetchSkinByName;
import '../minecraft_launcher_repository.dart';
import 'wardrobe/wardrobe_mannequin.dart';

/// The skin of the account the game starts with, for the little figure on the
/// playtime landscape. Looked up once per account while luma runs, the way
/// the Wardrobe does; without one the figure is the Wardrobe's mannequin.
class PlayerFigure {
  const PlayerFigure._();

  static final _skins = <String, McSkin>{};

  static Future<McSkin> of(MinecraftLauncherRepository repository) async {
    try {
      final account = await repository.watchActiveAccount().first;
      if (account != null) {
        final known = _skins[account.uuid];
        if (known != null) return known;
        final found = await fetchSkinByName(account.username);
        final skin = McSkin.fromPng(found.png);
        if (skin != null) return _skins[account.uuid] = skin;
      }
    } catch (e) {
      debugPrint('No skin for the playtime figure: $e');
    }
    await loadWardrobeMannequin();
    return wardrobeMannequin.value;
  }
}
