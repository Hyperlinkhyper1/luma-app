part of 'api.dart';

/// Seeing each other's cosmetics in Minecraft: what the Luma Client asks for
/// from inside the game. See [MinecraftCosmetics].
extension MinecraftCosmeticsApi on Api {
  /// The most players one game asks about at once.
  static const _mostPlayers = 200;

  /// Whether others may see [user] in [cosmeticId]: only what they bought.
  bool mayWearCosmetic(StoredUser user, String cosmeticId) =>
      lumina.owns(user.id, cosmeticId);

  /// Gives the launcher a pass to hand to the game it starts.
  Future<Response> _cosmeticsPass(Request request, StoredUser user) async {
    final pass = minecraftCosmetics.issuePass(user.id);
    return jsonResponse(
        200, {'pass': pass.token, 'expiresAtMs': pass.expiresAtMs});
  }

  /// Like [_requireAuth], for a pass. The account is looked at every time, so
  /// a pass stops working along with it.
  Handler _requireCosmeticsPass(
      FutureOr<Response> Function(Request, StoredUser) handler) {
    return (request) async {
      final auth = request.headers['authorization'] ?? '';
      final userId = auth.startsWith('Bearer ')
          ? minecraftCosmetics.passOwner(auth.substring(7).trim())
          : null;
      final user = userId == null ? null : store.usersById[userId];
      if (user == null) {
        return errorResponse(401, 'unauthorized', 'Missing or invalid pass.');
      }
      if (user.accessRevoked || user.isPending) {
        return errorResponse(
            403, 'account_not_approved', 'This account has no access.');
      }
      return handler(request, user);
    };
  }

  Response _cosmeticsChallenge(Request request, StoredUser user) =>
      jsonResponse(200, {'challenge': minecraftCosmetics.challenge(user.id)});

  Future<Response> _cosmeticsProve(Request request, StoredUser user) async {
    final body = await Api._readJson(request);
    final name = body['name'];
    final challenge = body['challenge'];
    if (!isMinecraftName(name) || challenge is! String) {
      return errorResponse(
          400, 'bad_request', 'name and challenge are required.');
    }
    if (!_cosmeticsProveLimiter.allow(user.id)) {
      return _tooManyRequests(_cosmeticsProveLimiter, user.id);
    }
    try {
      final wearer =
          await minecraftCosmetics.prove(user.id, name as String, challenge);
      if (wearer == null) {
        return errorResponse(403, 'not_that_player',
            'Mojang did not confirm this Minecraft account.');
      }
      return jsonResponse(200, {
        'wearer': wearer.token,
        'expiresAtMs': wearer.expiresAtMs,
        'player': wearer.minecraftId,
      });
    } on MojangUnreachable {
      return errorResponse(
          502, 'mojang_unreachable', 'Mojang could not be reached.');
    }
  }

  Future<Response> _cosmeticsWear(Request request, StoredUser user) async {
    final body = await Api._readJson(request);
    final player = minecraftCosmetics.wearerOf(user.id, body['wearer']);
    if (player == null) {
      return errorResponse(
          403, 'not_that_player', 'Prove the Minecraft account first.');
    }
    final worn = cleanWornCosmetics(body['worn']);
    if (worn == null) {
      return errorResponse(400, 'bad_request', 'worn is required.');
    }
    worn.removeWhere(
        (_, item) => !mayWearCosmetic(user, item['id']! as String));
    await minecraftCosmetics.wear(user.id, player, worn);
    return jsonResponse(200, {'worn': worn});
  }

  /// The connection emotes come and go over. The proof comes along as a
  /// header, so a game that has none never gets one.
  FutureOr<Response> _cosmeticsLive(Request request, StoredUser user) {
    final player =
        minecraftCosmetics.wearerOf(user.id, request.headers['x-luma-wearer']);
    if (player == null) {
      return errorResponse(
          403, 'not_that_player', 'Prove the Minecraft account first.');
    }
    return minecraftEmotes.connect(request, user.id, player);
  }

  Future<Response> _cosmeticsLookup(Request request, StoredUser user) async {
    final players = (await Api._readJson(request))['players'];
    if (players is! Map || players.length > _mostPlayers) {
      return errorResponse(400, 'bad_request',
          'players must hold at most $_mostPlayers players.');
    }
    final known = {
      for (final MapEntry(:key, :value) in players.entries)
        if (key is String && value is int) key: value,
    };
    return jsonResponse(
        200, {'players': minecraftCosmetics.changedSince(known)});
  }
}
