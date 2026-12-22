import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../../../../l10n/current_l.dart';

class SkinProfileException implements Exception {
  SkinProfileException(this.message, {this.signInAgain = false});
  final String message;

  /// Minecraft turned the account's token away; only a new sign-in helps.
  final bool signInAgain;
  @override
  String toString() => message;
}

class McProfileSkin {
  const McProfileSkin({
    required this.id,
    required this.url,
    required this.slim,
    required this.active,
  });
  final String id;
  final String url;
  final bool slim;
  final bool active;
}

class McProfileCape {
  const McProfileCape({
    required this.id,
    required this.url,
    required this.name,
    required this.active,
  });
  final String id;
  final String url;
  final String name;
  final bool active;
}

/// The skin and capes of a signed-in Minecraft account.
class McSkinProfile {
  const McSkinProfile({required this.skins, required this.capes});

  factory McSkinProfile.fromJson(Map<String, dynamic> json) {
    Iterable<Map<String, dynamic>> entries(String key) =>
        (json[key] as List? ?? const []).whereType<Map<String, dynamic>>();
    return McSkinProfile(
      skins: [
        for (final s in entries('skins'))
          if (s['url'] is String)
            McProfileSkin(
              id: s['id'] as String? ?? '',
              url: s['url'] as String,
              slim: (s['variant'] as String? ?? '').toUpperCase() == 'SLIM',
              active: s['state'] == 'ACTIVE',
            ),
      ],
      capes: [
        for (final c in entries('capes'))
          if (c['id'] is String && c['url'] is String)
            McProfileCape(
              id: c['id'] as String,
              url: c['url'] as String,
              name: c['alias'] as String? ?? '',
              active: c['state'] == 'ACTIVE',
            ),
      ],
    );
  }

  final List<McProfileSkin> skins;
  final List<McProfileCape> capes;

  McProfileSkin? get activeSkin => skins.where((s) => s.active).firstOrNull;
  McProfileCape? get activeCape => capes.where((c) => c.active).firstOrNull;
}

/// Reads and changes the account's look through Minecraft's own profile
/// service, the one the official launcher uses.
class SkinProfileClient {
  SkinProfileClient({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const _host = 'api.minecraftservices.com';
  static const _textureHost = 'textures.minecraft.net';
  static const _timeout = Duration(seconds: 25);

  Map<String, String> _auth(String token) => {
    'Authorization': 'Bearer $token',
  };

  Future<McSkinProfile> fetch(String token) async => _profile(
    await _run(
      () => _client.get(
        Uri.https(_host, '/minecraft/profile'),
        headers: _auth(token),
      ),
    ),
  );

  Future<McSkinProfile> uploadSkin(
    String token,
    Uint8List png, {
    required bool slim,
  }) async {
    final response = await _run(() async {
      final request =
          http.MultipartRequest(
              'POST',
              Uri.https(_host, '/minecraft/profile/skins'),
            )
            ..headers.addAll(_auth(token))
            ..fields['variant'] = slim ? 'slim' : 'classic'
            ..files.add(
              http.MultipartFile.fromBytes('file', png, filename: 'skin.png'),
            );
      return http.Response.fromStream(await _client.send(request));
    });
    return _profile(response);
  }

  /// Wears the cape with [capeId], or none.
  Future<McSkinProfile> setCape(String token, String? capeId) async {
    final uri = Uri.https(_host, '/minecraft/profile/capes/active');
    final response = await _run(
      () => capeId == null
          ? _client.delete(uri, headers: _auth(token))
          : _client.put(
              uri,
              headers: {..._auth(token), 'Content-Type': 'application/json'},
              body: jsonEncode({'capeId': capeId}),
            ),
    );
    return _profile(response);
  }

  Future<Uint8List> downloadTexture(String url) async {
    final uri = Uri.parse(url).replace(scheme: 'https');
    if (uri.host != _textureHost) {
      throw SkinProfileException(currentL.mcSkinUnavailable);
    }
    return (await _run(() => _client.get(uri))).bodyBytes;
  }

  Future<http.Response> _run(Future<http.Response> Function() send) async {
    final http.Response response;
    try {
      response = await send().timeout(_timeout);
    } catch (_) {
      throw SkinProfileException(currentL.mcSkinServiceUnreachable);
    }
    if (response.statusCode == 200) return response;
    if (response.statusCode case 401 || 403) {
      throw SkinProfileException(currentL.mcSkinSignInAgain, signInAgain: true);
    }
    throw SkinProfileException(switch (response.statusCode) {
      429 => currentL.mcSkinTooManyChanges,
      _ => currentL.mcSkinServiceError('${response.statusCode}'),
    });
  }

  McSkinProfile _profile(http.Response response) {
    try {
      return McSkinProfile.fromJson(
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>,
      );
    } catch (_) {
      throw SkinProfileException(currentL.mcSkinUnavailable);
    }
  }
}
