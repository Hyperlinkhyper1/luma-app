import 'dart:convert';

/// Wire shape for LAN game traffic, carried as a sealed `game` control
/// message on the existing peer link (see peer_link.dart). This layer only
/// knows the envelope — which game, which session, which op — and validates
/// it before anyone acts on it:
///
/// ```
/// {type:"game", game:"connect4"|"battleship", session:<16 hex>,
///  op:<string>, data:{...}}
/// ```
///
/// Unknown games, unknown ops, malformed session ids and oversize messages
/// are rejected by [PeerGameMessage.tryParse] returning null, and the link
/// then simply ignores the frame. That keeps an old build (which ignores the
/// whole `game` type) and a future build (which knows op names this one does
/// not, and drops them here) compatible without touching the protocol
/// version.

/// The largest game message accepted, in encoded JSON bytes. A Battleship
/// reveal (a layout plus a nonce) is a few hundred bytes and a full
/// reconnect `state` dump is a few KB, so 32 KiB is generous headroom while
/// still bounding what a peer can make us buffer for a game.
const int kMaxPeerGameMessageBytes = 32 * 1024;

const String kGameConnect4 = 'connect4';
const String kGameBattleship = 'battleship';

const Set<String> kPeerGameIds = {kGameConnect4, kGameBattleship};

/// Every op both games share, plus the Battleship-only ones (`commit`,
/// `shot`, `result`, `reveal`): the shared set (`invite`, `accept`,
/// `decline`, `move`, `resign`, `leave`, `state`) cannot express committing
/// to a concealed layout or answering a shot, so those four ride along.
const Set<String> kPeerGameOps = {
  'invite',
  'accept',
  'decline',
  'move',
  'resign',
  'leave',
  'state',
  'ping',
  'pong',
  'commit',
  'shot',
  'result',
  'reveal',
};

final RegExp _sessionIdPattern = RegExp(r'^[0-9a-fA-F]{16}$');

/// Whether [value] is a session id: exactly 16 hex characters.
bool isValidPeerGameSession(String? value) =>
    value != null && _sessionIdPattern.hasMatch(value);

/// One validated game message off the wire.
class PeerGameMessage {
  const PeerGameMessage({
    required this.game,
    required this.session,
    required this.op,
    this.data = const {},
  });

  /// "connect4" or "battleship" ([kPeerGameIds]).
  final String game;

  /// 16 hex characters identifying the session both sides agreed to play.
  final String session;

  /// The operation ([kPeerGameOps]).
  final String op;

  /// Op-specific payload. Always a JSON object; may be empty.
  final Map<String, dynamic> data;

  Map<String, Object?> toJson() => {
    'type': 'game',
    'game': game,
    'session': session,
    'op': op,
    'data': data,
  };

  /// Parses and validates a decoded control message, or returns null when it
  /// is not a well-formed game message. Never throws: a peer sending garbage
  /// gets silence, not a crashed link.
  static PeerGameMessage? tryParse(Map<String, dynamic> raw) {
    try {
      if (raw['type'] != 'game') return null;
      final game = raw['game'];
      if (game is! String || !kPeerGameIds.contains(game)) return null;
      final session = raw['session'];
      if (!isValidPeerGameSession(session)) return null;
      final op = raw['op'];
      if (op is! String || !kPeerGameOps.contains(op)) return null;
      final data = raw['data'];
      if (data is! Map<String, dynamic>) return null;
      if (utf8.encode(jsonEncode(raw)).length > kMaxPeerGameMessageBytes) {
        return null;
      }
      return PeerGameMessage(
        game: game,
        session: (session as String).toLowerCase(),
        op: op,
        data: data,
      );
    } catch (_) {
      return null;
    }
  }

  /// Encoded size, for enforcing [kMaxPeerGameMessageBytes] on the way out.
  int get encodedBytes => utf8.encode(jsonEncode(toJson())).length;
}

/// The send side of a game, as the game repository sees it. [PeerLink]
/// implements this, so the repository never touches a socket.
abstract class PeerGameChannel {
  /// Sends one sealed game message. A no-op until the link is ready.
  void sendGameMessage(PeerGameMessage message);
}

/// What [PeerSyncController] hands the LAN games repository: one call per
/// thing a peer can do to us, always tagged with which device did it.
///
/// This is the only seam between P2P transport and the LAN Games plugin,
/// mirroring [PeerShareDelegate]: the controller knows nothing about games,
/// and the repository knows nothing about sockets or handshakes.
abstract class PeerGameDelegate {
  /// A peer finished its handshake. [channel] stays valid until
  /// [onPeerGone] fires for the same device.
  void onPeerAvailable(
    String deviceId,
    String deviceName,
    PeerGameChannel channel,
  );

  /// The link to [deviceId] ended. Active sessions with it are paused, not
  /// failed — the device usually comes back.
  void onPeerGone(String deviceId);

  /// One validated game message from [deviceId].
  void onGameMessage(String deviceId, PeerGameMessage message);
}

/// Called when a peer sends us a validated game message.
typedef PeerGameMessageHandler = void Function(PeerGameMessage message);
