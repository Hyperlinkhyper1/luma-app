import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../mc_paths.dart';

/// What [CosmeticsPass] needs from the account, which is `SyncService` in the
/// app.
abstract interface class CosmeticsAccount implements Listenable {
  bool get ready;
  bool get serverReady;
  String? get email;
  String? get serverUrl;
  Future<Map<String, dynamic>> minecraftCosmeticsPass();
}

/// Lets the game ask luma's server what other players wear.
///
/// The Luma Client talks to the server by itself, but it never gets the
/// account's token, which any mod could read there. It gets a pass that is
/// good for outfits only, in `minecraft/cosmetics-pass.json`. That file is the
/// server gate for the game: it is only there while this device has an
/// approved account, and a game that finds none sends nothing.
class CosmeticsPass {
  CosmeticsPass();
  static final CosmeticsPass instance = CosmeticsPass();

  CosmeticsAccount? _account;
  /// Whose pass the file holds, once [_known]. Null when signed out.
  String? _owner;
  bool _known = false;

  /// A game was started, so a pass is worth asking for.
  bool _wanted = false;
  Future<void> _pending = Future.value();

  /// Done once the file is as the account is now.
  Future<void> get settled => _pending;

  static Future<File> file() async {
    final root = await McPaths.root();
    return File('${root.path}${Platform.pathSeparator}cosmetics-pass.json');
  }

  void attach(CosmeticsAccount account) {
    detach();
    _account = account;
    account.addListener(_onAccount);
    if (account.ready) _onAccount();
  }

  void detach() {
    _account?.removeListener(_onAccount);
    _account = null;
    _owner = null;
    _known = false;
    _wanted = false;
  }

  String? get _signedIn {
    final account = _account;
    return account != null && account.serverReady
        ? '${account.serverUrl} ${account.email}'
        : null;
  }

  void _onAccount() {
    if (_account?.ready != true) return;
    final owner = _signedIn;
    if (_known && owner == _owner) return;
    // The first look finds the pass of an earlier run, which is still good.
    final gone = owner == null || _owner != null;
    _known = true;
    _owner = owner;
    if (gone) _then(_remove);
    if (owner != null && _wanted) unawaited(refresh());
  }

  /// Asks for a new pass. A game that already runs picks it up as well, so
  /// nothing has to wait for this.
  Future<void> refresh() {
    _wanted = true;
    return _then(() async {
      final owner = _signedIn;
      if (owner == null) return;
      final server = _account!.serverUrl;
      final answer = await _account!.minecraftCosmeticsPass();
      if (owner != _signedIn) return;
      final target = await file();
      final fresh = File('${target.path}.tmp');
      await fresh.writeAsString(
        jsonEncode({'server': server, 'pass': answer['pass']}),
        flush: true,
      );
      await fresh.rename(target.path);
    });
  }

  Future<void> _then(Future<void> Function() step) =>
      _pending = _pending.then((_) async {
        try {
          await step();
        } catch (_) {
          // Without a new pass the game keeps the old one, or shows no
          // outfits but the player's own.
        }
      });

  static Future<void> _remove() async {
    final pass = await file();
    if (await pass.exists()) await pass.delete();
  }
}
