import 'dart:convert';
import 'dart:typed_data';

import '../../../l10n/current_l.dart';
import '../../../security/authenticated_cipher.dart';
import '../../../security/secure_secret_store.dart';

/// The device's secure storage couldn't be reached, so nothing private may
/// be written: private text is never saved in the clear instead.
class PrivateChatUnavailable implements Exception {
  const PrivateChatUnavailable();

  @override
  String toString() => currentL.companionNoSecureStorage;
}

/// Encrypts what is said on the Assistant tab before it reaches the disk.
/// AES-256-GCM under a key that only lives in the device's secure storage;
/// every text is bound to the place it belongs in, so one can't be swapped
/// for another.
class ChatVault {
  ChatVault({Future<Uint8List> Function()? loadKey})
    : _loadKey = loadKey ?? _deviceKey;

  static const keyName = 'assistant.private';

  static Future<Uint8List> _deviceKey() =>
      SecureSecretStore.instance.loadKey(keyName);

  final Future<Uint8List> Function() _loadKey;
  Uint8List? _key;
  Future<void>? _opening;

  /// Fetches the key. Throws [PrivateChatUnavailable] without one; the next
  /// call tries again.
  Future<void> open() => _opening ??= () async {
    try {
      _key = await _loadKey();
    } catch (_) {
      _opening = null;
      throw const PrivateChatUnavailable();
    }
  }();

  String seal(String text, String context) {
    final key = _key;
    if (key == null) throw const PrivateChatUnavailable();
    return base64Encode(
      AuthenticatedCipher.seal(utf8.encode(text), key, 'luma-private:$context'),
    );
  }

  /// The text in [sealed], or null when it can't be opened: the key is gone,
  /// or the text was changed or moved.
  String? read(String sealed, String context) {
    final key = _key;
    if (key == null) return null;
    try {
      return utf8.decode(
        AuthenticatedCipher.open(
          base64Decode(sealed),
          key,
          'luma-private:$context',
        ),
      );
    } catch (_) {
      return null;
    }
  }
}
