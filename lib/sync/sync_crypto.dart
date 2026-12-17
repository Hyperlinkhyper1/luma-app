import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../l10n/current_l.dart';
import '../security/authenticated_cipher.dart';

/// Client-side snapshot encryption. New envelopes use AES-256-GCM; LS1
/// custom-cipher envelopes remain readable for migration. Account PBKDF2
/// and HKDF derivation is unchanged for existing account compatibility.
/// Password strength and endpoint integrity remain essential: the server
/// can test password guesses against the authentication verifier.
class SyncCrypto {
  SyncCrypto._();

  /// PBKDF2-HMAC-SHA256 iterations for new accounts. Stored per account so
  /// it can be raised later without breaking existing users.
  static const int defaultKdfIterations = 200000;
  static const int minServerKdfIterations = 50000;
  static const int maxServerKdfIterations = 5000000;
  static const int minKdfSaltBytes = 16;

  /// Validates server-supplied KDF parameters before running PBKDF2 to prevent
  /// CPU DoS or silent KDF downgrade by a compromised server.
  static void validateServerKdfParams({
    required Uint8List kdfSalt,
    required int iterations,
  }) {
    if (kdfSalt.length < minKdfSaltBytes || kdfSalt.length > 64) {
      throw SyncCryptoException('Invalid KDF salt length from server.');
    }
    if (iterations < minServerKdfIterations ||
        iterations > maxServerKdfIterations) {
      throw SyncCryptoException('Invalid KDF iteration count from server.');
    }
  }

  static const _magic = [0x4C, 0x53, 0x31]; // "LS1"
  static const _v3Magic = [0x4C, 0x53, 0x33]; // "LS3"
  static const _nonceLength = 12;
  static const _macLength = 32;

  static bool isV3Envelope(Uint8List blob) =>
      blob.length >= 3 &&
      blob[0] == _v3Magic[0] &&
      blob[1] == _v3Magic[1] &&
      blob[2] == _v3Magic[2];

  static Uint8List randomBytes(int length) {
    final rng = Random.secure();
    return Uint8List.fromList(
      List<int>.generate(length, (_) => rng.nextInt(256)),
    );
  }

  /// Derives the auth key (sent to the server) and encryption key (kept
  /// local) from the account password. Runs in a background isolate on
  /// native platforms because PBKDF2 is deliberately slow.
  static Future<DerivedKeys> deriveKeys({
    required String password,
    required Uint8List kdfSalt,
    required int iterations,
  }) async {
    if (kdfSalt.isEmpty ||
        iterations < 1 ||
        iterations > maxServerKdfIterations) {
      throw SyncCryptoException('Invalid KDF parameters.');
    }
    final result = await compute(_deriveKeysWorker, <String, Object>{
      'password': password,
      'salt': kdfSalt,
      'iterations': iterations,
    });
    return DerivedKeys(authKey: result['auth']!, encryptionKey: result['enc']!);
  }

  static Map<String, Uint8List> _deriveKeysWorker(Map<String, Object> args) {
    final master = pbkdf2Sha256(
      utf8.encode(args['password'] as String),
      args['salt'] as Uint8List,
      args['iterations'] as int,
      32,
    );
    return {
      'auth': hkdfExpand(master, utf8.encode('luma-sync auth v1'), 32),
      'enc': hkdfExpand(master, utf8.encode('luma-sync enc v1'), 32),
    };
  }

  /// Seals JSON as gzip inside a versioned AES-256-GCM envelope.
  /// When [context] is supplied, uses a v3 envelope whose AEAD AAD binds
  /// [context] so a server cannot swap blobs across collections or domains.
  static Future<Uint8List> sealPayload(
    Object payload,
    Uint8List encryptionKey, {
    String? context,
  }) async {
    final clear = Uint8List.fromList(
      const GZipEncoder().encodeBytes(utf8.encode(jsonEncode(payload))),
    );
    return sealRaw(clear, encryptionKey, context: context);
  }

  /// Reverses [sealPayload]. Throws [SyncCryptoException] when the blob is
  /// malformed, fails AAD binding for [context], or was encrypted under a
  /// different key (wrong password).
  static Future<Object?> openPayload(
    Uint8List blob,
    Uint8List encryptionKey, {
    String? context,
    bool allowLegacyV2 = true,
  }) async {
    final clear = openRaw(
      blob,
      encryptionKey,
      context: context,
      allowLegacyV2: allowLegacyV2,
    );
    try {
      return jsonDecode(utf8.decode(const GZipDecoder().decodeBytes(clear)));
    } catch (_) {
      throw SyncCryptoException(currentL.syncCryptoCorruptedSnapshot);
    }
  }

  /// Seals opaque bytes (no gzip/JSON) — used for file chunks. Runs in a
  /// background isolate so encrypting large chunks never freezes the UI.
  static Future<Uint8List> sealBytes(
    Uint8List data,
    Uint8List key, {
    String? context,
  }) =>
      compute(_sealWorker, (data, key, context));

  /// Reverses [sealBytes] in a background isolate.
  static Future<Uint8List> openBytes(
    Uint8List blob,
    Uint8List key, {
    String? context,
    bool allowLegacyV2 = true,
  }) =>
      compute(_openWorker, (blob, key, context, allowLegacyV2));

  static Uint8List _sealWorker((Uint8List, Uint8List, String?) args) =>
      sealRaw(args.$1, args.$2, context: args.$3);
  static Uint8List _openWorker((Uint8List, Uint8List, String?, bool) args) =>
      openRaw(args.$1, args.$2, context: args.$3, allowLegacyV2: args.$4);

  /// Authenticated encryption shared by payload and raw-byte sealing.
  static Uint8List sealRaw(
    Uint8List clear,
    Uint8List key, {
    String? context,
  }) {
    if (context != null) {
      final inner = AuthenticatedCipher.seal(
        clear,
        hkdfExpand(key, utf8.encode('luma-sync aes-gcm v3'), 32),
        'luma-sync-v3|$context',
      );
      return Uint8List.fromList([..._v3Magic, ...inner]);
    }
    return AuthenticatedCipher.seal(
      clear,
      hkdfExpand(key, utf8.encode('luma-sync aes-gcm v2'), 32),
      'luma-sync-v2',
    );
  }

  /// Verifies and decrypts a [sealRaw] blob, returning the plaintext bytes.
  /// Throws [SyncCryptoException] on a bad format, wrong key, or tampering.
  static Uint8List openRaw(
    Uint8List blob,
    Uint8List key, {
    String? context,
    bool allowLegacyV2 = true,
  }) {
    if (isV3Envelope(blob)) {
      if (context == null) {
        throw SyncCryptoException(currentL.syncCryptoAuthenticationFailed);
      }
      try {
        return AuthenticatedCipher.open(
          blob.sublist(_v3Magic.length),
          hkdfExpand(key, utf8.encode('luma-sync aes-gcm v3'), 32),
          'luma-sync-v3|$context',
        );
      } catch (_) {
        throw SyncCryptoException(currentL.syncCryptoAuthenticationFailed);
      }
    }
    if (!allowLegacyV2) {
      throw SyncCryptoException(currentL.syncCryptoAuthenticationFailed);
    }
    if (blob.length >= 2 && blob[0] == 0x4c && blob[1] == 0x41) {
      try {
        return AuthenticatedCipher.open(
          blob,
          hkdfExpand(key, utf8.encode('luma-sync aes-gcm v2'), 32),
          'luma-sync-v2',
        );
      } catch (_) {
        throw SyncCryptoException(currentL.syncCryptoAuthenticationFailed);
      }
    }
    if (blob.length < _magic.length + _nonceLength + _macLength ||
        blob[0] != _magic[0] ||
        blob[1] != _magic[1] ||
        blob[2] != _magic[2]) {
      throw SyncCryptoException(currentL.syncCryptoUnrecognizedEncryptedData);
    }
    final nonce = blob.sublist(_magic.length, _magic.length + _nonceLength);
    final cipher = blob.sublist(
      _magic.length + _nonceLength,
      blob.length - _macLength,
    );
    final mac = blob.sublist(blob.length - _macLength);

    final macKey = hkdfExpand(key, _macInfo, 32);
    if (!_constantTimeEquals(mac, _mac(macKey, nonce, cipher))) {
      throw SyncCryptoException(currentL.syncCryptoDifferentPassword);
    }
    final cipherKey = hkdfExpand(key, _cipherInfo, 32);
    return _xorKeystream(cipher, cipherKey, nonce);
  }

  static final Uint8List _cipherInfo = Uint8List.fromList(
    utf8.encode('luma-sync cipher'),
  );
  static final Uint8List _macInfo = Uint8List.fromList(
    utf8.encode('luma-sync mac'),
  );

  /// XORs [data] with an HMAC-SHA256 keystream in counter mode.
  static Uint8List _xorKeystream(
    List<int> data,
    Uint8List key,
    List<int> nonce,
  ) {
    final out = Uint8List(data.length);
    final hmac = Hmac(sha256, key);
    var counter = 0;
    var offset = 0;
    while (offset < data.length) {
      final block = hmac.convert([...nonce, ..._int32be(counter)]).bytes;
      for (var i = 0; i < block.length && offset < data.length; i++, offset++) {
        out[offset] = data[offset] ^ block[i];
      }
      counter++;
    }
    return out;
  }

  static Uint8List _mac(Uint8List key, List<int> nonce, List<int> cipher) =>
      Uint8List.fromList(
        Hmac(sha256, key).convert([...nonce, ...cipher]).bytes,
      );

  static bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}

/// PBKDF2-HMAC-SHA256 (RFC 2898). Top-level so it can run inside a
/// `compute` isolate.
Uint8List pbkdf2Sha256(
  List<int> password,
  List<int> salt,
  int iterations,
  int dkLen,
) {
  final hmac = Hmac(sha256, password);
  final out = BytesBuilder();
  var block = 1;
  while (out.length < dkLen) {
    var u = Uint8List.fromList(
      hmac.convert([...salt, ..._int32be(block)]).bytes,
    );
    final t = Uint8List.fromList(u);
    for (var i = 1; i < iterations; i++) {
      u = Uint8List.fromList(hmac.convert(u).bytes);
      for (var j = 0; j < t.length; j++) {
        t[j] ^= u[j];
      }
    }
    out.add(t);
    block++;
  }
  return Uint8List.fromList(out.takeBytes().sublist(0, dkLen));
}

/// HKDF-Expand (RFC 5869) with SHA-256. [prk] must already be a pseudo-random
/// key (our inputs are PBKDF2 or HKDF outputs, so extraction is not needed).
Uint8List hkdfExpand(List<int> prk, List<int> info, int length) {
  final hmac = Hmac(sha256, prk);
  final out = BytesBuilder();
  List<int> prev = const [];
  var counter = 1;
  while (out.length < length) {
    prev = hmac.convert([...prev, ...info, counter]).bytes;
    out.add(prev);
    counter++;
  }
  return Uint8List.fromList(out.takeBytes().sublist(0, length));
}

Uint8List _int32be(int value) {
  final b = ByteData(4)..setUint32(0, value, Endian.big);
  return b.buffer.asUint8List();
}

class DerivedKeys {
  const DerivedKeys({required this.authKey, required this.encryptionKey});

  /// Sent to the server as the login secret (password-equivalent, but the
  /// real password cannot be recovered from it).
  final Uint8List authKey;

  /// Encrypts all synced data. Never leaves the device.
  final Uint8List encryptionKey;
}

class SyncCryptoException implements Exception {
  const SyncCryptoException(this.message);
  final String message;

  @override
  String toString() => message;
}
