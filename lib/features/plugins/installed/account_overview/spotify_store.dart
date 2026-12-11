import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../../../security/authenticated_cipher.dart';
import '../../../../security/secure_secret_store.dart';

/// Encrypted files for the Spotify section. Listening history is far too big
/// for the operating system's keyring, so only its key lives there.
class SpotifyStore {
  SpotifyStore({SecureSecretStore? secrets, this._directory})
    : _secrets = secrets ?? SecureSecretStore.instance;

  static const _keyName = 'account_overview.spotify.files';

  final SecureSecretStore _secrets;
  final Directory? _directory;

  Future<File> _file(String name) async {
    final directory = _directory ?? await getApplicationSupportDirectory();
    return File('${directory.path}${Platform.pathSeparator}$name.dat');
  }

  Future<Uint8List> _key(List<File> encryptedData) =>
      _secrets.loadKey(_keyName, encryptedData: encryptedData);

  Future<Uint8List?> read(String name) async {
    final file = await _file(name);
    if (!await file.exists()) return null;
    final key = await _key([file]);
    if (!await file.exists()) return null;
    return compute(_open, (await file.readAsBytes(), key, name));
  }

  Future<void> write(String name, Uint8List data) async {
    final file = await _file(name);
    final sealed = await compute(_seal, (data, await _key(const []), name));
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsBytes(sealed, flush: true);
    await temporary.rename(file.path);
  }

  Future<void> delete(String name) async {
    final file = await _file(name);
    for (final stale in [file, File('${file.path}.tmp')]) {
      if (await stale.exists()) await stale.delete();
    }
  }

  static String _context(String name) => 'luma.account_overview.$name';

  static Uint8List _seal((Uint8List, Uint8List, String) input) =>
      AuthenticatedCipher.seal(input.$1, input.$2, _context(input.$3));

  static Uint8List _open((Uint8List, Uint8List, String) input) =>
      AuthenticatedCipher.open(input.$1, input.$2, _context(input.$3));
}
