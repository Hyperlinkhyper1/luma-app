import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../../../../../lumina/lumina_repository.dart';
import '../mc_paths.dart';

/// Lets the shops in the Luma Client's village sell cosmetics for Lumina.
///
/// The game never gets anything to pay with, because every mod can read what
/// it has. It only leaves a request in `minecraft/lumina-shop/`, after the
/// player said yes there, and this pays with the account luma is signed in to.
/// `LuminaShop.java` is the game's side of it.
///
/// `wallet.json` holds the balance and the prices, and is only there while
/// someone is signed in. `request.json` is the game's and `answer.json` is
/// luma's.
class GameShop {
  GameShop({DateTime Function()? now}) : _now = now ?? DateTime.now;
  static final GameShop instance = GameShop();

  /// The game gives up on a request after six seconds and takes it away, so
  /// an older one was left by a game that crashed. Nobody waits for it.
  static const _freshFor = Duration(seconds: 20);

  final DateTime Function() _now;
  LuminaRepository? _lumina;
  StreamSubscription<FileSystemEvent>? _watching;
  String? _onDisk;
  Future<void> _pending = Future.value();
  Future<void> _serving = Future.value();

  /// Done once the wallet is on disk and every request so far is answered.
  Future<void> get settled => Future.wait([_pending, _serving]);

  static Future<Directory> folder() async {
    final root = await McPaths.root();
    return Directory('${root.path}${Platform.pathSeparator}lumina-shop');
  }

  static File _file(Directory folder, String name) =>
      File('${folder.path}${Platform.pathSeparator}$name');

  /// Without a game ever started with the client there is nothing to do.
  Future<void> attach(LuminaRepository lumina) async {
    if (!Platform.isWindows && !Platform.isLinux && !Platform.isMacOS) return;
    _lumina = lumina;
    lumina.addListener(_onLumina);
    if (await (await folder()).exists()) await _open();
  }

  void detach() {
    _lumina?.removeListener(_onLumina);
    _lumina = null;
    _watching?.cancel();
    _watching = null;
    _onDisk = null;
  }

  /// The folder for a game that is about to start.
  Future<Directory> forGame() async {
    final shop = await folder();
    await shop.create(recursive: true);
    await _open();
    return shop;
  }

  Future<void> _open() async {
    final lumina = _lumina;
    if (lumina == null) return;
    final shop = await folder();
    _watching ??= shop.watch().listen(
      (event) {
        // A file that is moved into place is named by where it went.
        final path = event is FileSystemMoveEvent
            ? event.destination ?? event.path
            : event.path;
        if (path.endsWith('request.json')) _onRequest();
      },
      onError: (_) {
        _watching?.cancel();
        _watching = null;
      },
      onDone: () => _watching = null,
    );
    await _saveWallet();
  }

  void _onLumina() {
    if (_watching != null) unawaited(_saveWallet());
  }

  Future<void> _saveWallet() => _pending = _pending.then((_) async {
    final wallet = _lumina?.wallet;
    final signedIn = _lumina?.signedIn ?? false;
    final json = signedIn && wallet != null
        ? jsonEncode({'balance': wallet.balance, 'prices': wallet.prices})
        : null;
    final target = _file(await folder(), 'wallet.json');
    try {
      if (json == null) {
        if (await target.exists()) await target.delete();
      } else if (json != _onDisk || !await target.exists()) {
        await _replace(target, json);
      }
      _onDisk = json;
    } on FileSystemException {
      // The game keeps showing the balance from before. It can't spend it.
    }
  });

  static Future<void> _replace(File target, String content) async {
    final fresh = File('${target.path}.tmp');
    await fresh.writeAsString(content, flush: true);
    await fresh.rename(target.path);
  }

  void _onRequest() {
    _serving = _serving.then((_) async {
      try {
        await _serve();
      } catch (_) {
        // The game says that it did not work, and the player can ask again.
      }
    });
  }

  Future<void> _serve() async {
    final shop = await folder();
    final request = _file(shop, 'request.json');
    final File taken;
    try {
      // The game takes back a request that nobody took, so only the one who
      // gets to move it may act on it.
      taken = await request.rename(_file(shop, 'request.taken').path);
    } on FileSystemException {
      return;
    }
    final json = jsonDecode(await taken.readAsString());
    await taken.delete();
    if (json case {
      'id': final String id,
      'at': final int at,
    } when id.length <= 64) {
      final age = _now().difference(DateTime.fromMillisecondsSinceEpoch(at));
      if (age.abs() > _freshFor) return;
      final result = await _handle(json);
      await _pending;
      await _replace(
        _file(shop, 'answer.json'),
        jsonEncode({'id': id, 'result': result}),
      );
    }
  }

  Future<String> _handle(Map<dynamic, dynamic> request) async {
    final lumina = _lumina;
    if (lumina == null) return 'failed';
    if (!request.containsKey('item')) {
      await lumina.refresh();
      return 'bought';
    }
    if (request case {
      'item': final String item,
      'price': final int price,
    } when lumina.signedIn && lumina.priceOf(item) != null) {
      return switch (await lumina.buy(item, price)) {
        LuminaPurchase.bought => 'bought',
        LuminaPurchase.tooLittle => 'too_little',
        LuminaPurchase.priceChanged => 'price_changed',
        LuminaPurchase.failed => 'failed',
      };
    }
    return 'failed';
  }
}
