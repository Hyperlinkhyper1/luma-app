import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'util.dart';

/// Authenticated at-rest encryption for operational server secrets persisted
/// under `/data` (such as `admin_totp.json` and `team_board/discord.json`),
/// keyed from an environment-supplied master secret kept outside `/data`.
class ServerSecretBox {
  ServerSecretBox._();

  static const _prefix = 'enc:v1:';
  static const _nonceLen = 16;
  static const _macLen = 32;

  static bool isSealed(String value) => value.startsWith(_prefix);

  static String seal(
    String plaintext, {
    required String masterKey,
    required String purpose,
  }) {
    if (masterKey.isEmpty) {
      throw ArgumentError('masterKey must not be empty');
    }
    final keyBytes = utf8.encode(masterKey);
    final encKey =
        Hmac(sha256, keyBytes).convert(utf8.encode('luma-secret-enc-v1|$purpose')).bytes;
    final macKey =
        Hmac(sha256, keyBytes).convert(utf8.encode('luma-secret-mac-v1|$purpose')).bytes;
    final nonce = randomBytes(_nonceLen);
    final clear = utf8.encode(plaintext);
    final cipher = _ctrXor(clear, encKey, nonce);
    final mac = _computeMac(macKey, purpose, nonce, cipher);
    final payload = Uint8List(_nonceLen + cipher.length + _macLen)
      ..setRange(0, _nonceLen, nonce)
      ..setRange(_nonceLen, _nonceLen + cipher.length, cipher)
      ..setRange(_nonceLen + cipher.length, _nonceLen + cipher.length + _macLen, mac);
    return '$_prefix${base64Encode(payload)}';
  }

  /// Opens a sealed value or passes through legacy plaintext when [value] does
  /// not carry the `enc:v1:` prefix. Returns null if [value] is sealed and
  /// cannot be authenticated with [masterKey] and [purpose].
  static String? open(
    String value, {
    String? masterKey,
    required String purpose,
  }) {
    if (!isSealed(value)) return value;
    if (masterKey == null || masterKey.isEmpty) return null;
    try {
      final raw = base64Decode(value.substring(_prefix.length));
      if (raw.length < _nonceLen + _macLen) return null;
      final nonce = raw.sublist(0, _nonceLen);
      final cipher = raw.sublist(_nonceLen, raw.length - _macLen);
      final mac = raw.sublist(raw.length - _macLen);
      final keyBytes = utf8.encode(masterKey);
      final encKey = Hmac(sha256, keyBytes)
          .convert(utf8.encode('luma-secret-enc-v1|$purpose'))
          .bytes;
      final macKey = Hmac(sha256, keyBytes)
          .convert(utf8.encode('luma-secret-mac-v1|$purpose'))
          .bytes;
      final expectedMac = _computeMac(macKey, purpose, nonce, cipher);
      if (!constantTimeEquals(mac, expectedMac)) return null;
      return utf8.decode(_ctrXor(cipher, encKey, nonce));
    } catch (_) {
      return null;
    }
  }

  static List<int> _computeMac(
    List<int> macKey,
    String purpose,
    List<int> nonce,
    List<int> cipher,
  ) =>
      Hmac(sha256, macKey).convert([
        ...utf8.encode(_prefix),
        ...utf8.encode(purpose),
        0,
        ...nonce,
        ...cipher,
      ]).bytes;

  static Uint8List _ctrXor(List<int> input, List<int> encKey, List<int> nonce) {
    final out = Uint8List(input.length);
    final hmac = Hmac(sha256, encKey);
    var counter = 0;
    var offset = 0;
    while (offset < input.length) {
      final ctr = ByteData(4)..setUint32(0, counter, Endian.big);
      final block = hmac.convert([...nonce, ...ctr.buffer.asUint8List()]).bytes;
      for (var i = 0; i < block.length && offset < input.length; i++, offset++) {
        out[offset] = input[offset] ^ block[i];
      }
      counter++;
    }
    return out;
  }
}
