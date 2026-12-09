import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../../../p2p/peer_game.dart';
import '../small_games/arcade_games_logic.dart';
import 'battleship_logic.dart';

/// Which game a session is playing.
enum LanGameKind {
  connect4(kGameConnect4),
  battleship(kGameBattleship);

  const LanGameKind(this.wire);
  final String wire;

  static LanGameKind? fromWire(String? wire) => switch (wire) {
    kGameConnect4 => LanGameKind.connect4,
    kGameBattleship => LanGameKind.battleship,
    _ => null,
  };
}

/// Where a session has got to.
enum LanSessionPhase {
  /// Invite sent via ping, pong not yet back (local only, never sent).
  awaitingPong,

  /// We invited the peer and are waiting for accept/decline.
  inviting,

  /// The peer invited us and the user has not answered yet.
  incomingInvite,

  /// Battleship: fleets being placed/committed.
  placing,

  /// Moves are being exchanged.
  playing,

  /// The game is over; [LanGameSession.outcome] says how.
  finished,
}

/// How a finished session ended, from this device's point of view.
enum LanOutcome {
  none,
  won,
  lost,
  draw,
  resigned,
  peerResigned,
  peerLeft,
  peerDeclined,
  abandoned,

  /// The peer's revealed Battleship layout did not match its commitment
  /// (or a reported answer), so the peer cheated.
  cheated,

  /// Three illegal moves from the peer ended the session.
  illegalEnded,
  left,
}

/// One connected same-account device, as the lobby sees it.
class LanPeer {
  LanPeer({required this.deviceId, required this.deviceName});

  final String deviceId;
  String deviceName;
  bool connected = false;

  /// Null until a ping has been answered (true) or timed out (false).
  bool? supportsGames;
}

/// One in-memory game session. Sessions are never persisted and never
/// synced: closing the app abandons them.
class LanGameSession {
  LanGameSession({
    required this.id,
    required this.kind,
    required this.peerDeviceId,
    required this.peerName,
    required this.isHost,
  }) : mySeat = isHost ? FourInARowGame.player : FourInARowGame.computer;

  final String id;
  final LanGameKind kind;
  final String peerDeviceId;
  final String peerName;

  /// The inviter is the host: seat 1 in Connect 4, first shot in Battleship.
  final bool isHost;

  LanSessionPhase phase = LanSessionPhase.playing;
  LanOutcome outcome = LanOutcome.none;

  /// True while the peer's link is down mid-game. The session survives for
  /// the repository's abandon window, then is finished as abandoned.
  bool paused = false;
  DateTime? disconnectedAt;

  /// Illegal moves received from the peer in this session. Three end it.
  int illegalPeerMoves = 0;

  // ---- Four in a Row ----

  /// My disc value in [four] (1 for the host, 2 for the guest).
  final int mySeat;
  int get peerSeat => mySeat == FourInARowGame.player
      ? FourInARowGame.computer
      : FourInARowGame.player;

  final FourInARowGame four = FourInARowGame();
  final List<int> fourMoves = [];

  bool get isMyTurnConnect4 =>
      phase == LanSessionPhase.playing &&
      outcome == LanOutcome.none &&
      (fourMoves.length.isEven == (mySeat == FourInARowGame.player));

  // ---- Battleship ----

  List<BattleshipShip>? myLayout;
  Uint8List? myNonce;
  String? myCommitment;
  String? peerCommitment;
  List<BattleshipShip>? peerLayout;

  /// Shots I fired at the peer, in order, with the answers it reported.
  final List<BattleshipShot> shotsByMe = [];

  /// Shots the peer fired at me, in order, with the answers I reported.
  final List<BattleshipShot> shotsAtMe = [];

  /// The shot I sent and am waiting on a result for, if any.
  ({int row, int column})? pendingShot;

  bool myTurnBattleship = false;
  bool peerRevealVerified = false;
  bool cheated = false;

  bool get myCommitted => myCommitment != null;
  bool get peerCommitted => peerCommitment != null;

  bool get isMyTurnBattleship =>
      phase == LanSessionPhase.playing &&
      outcome == LanOutcome.none &&
      pendingShot == null &&
      myTurnBattleship;

  /// Cells of my fleet the peer has hit so far.
  Set<({int row, int column})> get hitsOnMe => {
    for (final s in shotsAtMe)
      if (s.result != BattleshipResult.miss) (row: s.row, column: s.column),
  };

  /// Cells of the peer's fleet I have hit, as reported to me.
  Set<({int row, int column})> get hitsOnPeer => {
    for (final s in shotsByMe)
      if (s.result != BattleshipResult.miss) (row: s.row, column: s.column),
  };

  bool get finished => phase == LanSessionPhase.finished;
}

/// Runs LAN games over the peer links [PeerSyncController] already keeps.
///
/// Everything here is in memory: no database, no sync collection, and no
/// luma-server traffic of any kind. The repository only ever sees
/// [PeerGameChannel]s (see peer_game.dart), and sending is gated on two
/// things — a ready peer link (a channel is only handed out after the
/// handshake completes) and the device being signed in ([isSignedIn]).
/// Two devices on the same account prove that with the peer handshake;
/// there is no cross-account play in v1.
///
/// Both sides keep their own authoritative copy and run the same rules. A
/// move from the peer is validated against the local copy before it lands;
/// three illegal moves end the session.
class LanGamesRepository extends ChangeNotifier implements PeerGameDelegate {
  LanGamesRepository({
    required bool Function() isSignedIn,
    Random? random,
    this.pingTimeout = const Duration(seconds: 5),
    this.abandonAfter = const Duration(minutes: 2),
  }) : _isSignedIn = isSignedIn,
       _random = random ?? Random.secure();

  /// Gate for sending anything: the account sign-in state. Injected so the
  /// repository does not depend on SyncService directly (and stays testable).
  final bool Function() _isSignedIn;
  final Random _random;

  /// How long an invite waits for a pong before the peer is shown as too
  /// old for games.
  final Duration pingTimeout;

  /// How long a session survives its peer being disconnected.
  final Duration abandonAfter;

  final Map<String, PeerGameChannel> _channels = {};
  final Map<String, LanPeer> _peers = {};
  final Map<String, LanGameSession> _sessions = {};
  final Map<String, Timer> _pingTimers = {};
  final Map<String, Timer> _abandonTimers = {};
  bool _disposed = false;

  /// Connected (and recently connected) devices, connected first.
  List<LanPeer> get peers {
    final list = _peers.values.toList();
    list.sort((a, b) {
      if (a.connected != b.connected) return a.connected ? -1 : 1;
      return a.deviceName.toLowerCase().compareTo(b.deviceName.toLowerCase());
    });
    return list;
  }

  List<LanGameSession> get sessions => _sessions.values.toList();

  /// Sessions still in play (not finished, not merely invited by us).
  LanGameSession? get activeSession {
    for (final s in _sessions.values) {
      if (!s.finished && s.phase != LanSessionPhase.inviting) return s;
    }
    return null;
  }

  /// Invitations waiting for the local user to answer.
  List<LanGameSession> get pendingInvites => [
    for (final s in _sessions.values)
      if (s.phase == LanSessionPhase.incomingInvite) s,
  ];

  /// The session (if any) involving [deviceId] that is not finished.
  LanGameSession? sessionWith(String deviceId) {
    for (final s in _sessions.values) {
      if (s.peerDeviceId == deviceId && !s.finished) return s;
    }
    return null;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  // ---- Delegate: peer presence -------------------------------------------

  @override
  void onPeerAvailable(
    String deviceId,
    String deviceName,
    PeerGameChannel channel,
  ) {
    _channels[deviceId] = channel;
    _peers
        .putIfAbsent(
          deviceId,
          () => LanPeer(deviceId: deviceId, deviceName: deviceName),
        )
        .deviceName = deviceName;
    _peers[deviceId]!
      ..connected = true
      ..supportsGames = null;
    // A reconnected peer resumes any paused session: exchange state with it
    // (it does the same from its side) so both copies reconverge.
    for (final session in _sessions.values.toList()) {
      if (session.peerDeviceId == deviceId &&
          session.paused &&
          !session.finished) {
        session.paused = false;
        session.disconnectedAt = null;
        _abandonTimers.remove(session.id)?.cancel();
        _sendState(session);
      }
    }
    _notify();
  }

  @override
  void onPeerGone(String deviceId) {
    _channels.remove(deviceId);
    _peers[deviceId]?.connected = false;
    for (final session in _sessions.values.toList()) {
      if (session.peerDeviceId != deviceId || session.finished) continue;
      switch (session.phase) {
        case LanSessionPhase.awaitingPong:
        case LanSessionPhase.inviting:
        case LanSessionPhase.incomingInvite:
          // An unanswered invitation does not survive the link dropping.
          _dropSession(session.id);
        case LanSessionPhase.placing:
        case LanSessionPhase.playing:
          session.paused = true;
          session.disconnectedAt = DateTime.now();
          _abandonTimers[session.id]?.cancel();
          _abandonTimers[session.id] = Timer(abandonAfter, () {
            if (_disposed) return;
            final current = _sessions[session.id];
            if (current != null && current.paused && !current.finished) {
              current
                ..phase = LanSessionPhase.finished
                ..outcome = LanOutcome.abandoned
                ..paused = false;
              _notify();
            }
          });
        case LanSessionPhase.finished:
          break;
      }
    }
    _notify();
  }

  // ---- Sending -------------------------------------------------------------

  bool _canSendTo(String deviceId) =>
      !_disposed && _isSignedIn() && _channels.containsKey(deviceId);

  bool _send(
    LanGameSession session,
    String op, [
    Map<String, dynamic> data = const {},
  ]) {
    if (!_canSendTo(session.peerDeviceId)) return false;
    _channels[session.peerDeviceId]!.sendGameMessage(
      PeerGameMessage(
        game: session.kind.wire,
        session: session.id,
        op: op,
        data: data,
      ),
    );
    return true;
  }

  bool _sendRawTo(
    String deviceId,
    LanGameKind kind,
    String sessionId,
    String op, [
    Map<String, dynamic> data = const {},
  ]) {
    if (!_canSendTo(deviceId)) return false;
    _channels[deviceId]!.sendGameMessage(
      PeerGameMessage(game: kind.wire, session: sessionId, op: op, data: data),
    );
    return true;
  }

  String _newSessionId() {
    while (true) {
      final id = [
        for (var i = 0; i < 8; i++)
          _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ].join();
      if (!_sessions.containsKey(id)) return id;
    }
  }

  // ---- Invites -------------------------------------------------------------

  /// Starts an invitation to [deviceId]: pings first, and only invites once
  /// the peer answers with a pong. No pong within [pingTimeout] marks the
  /// peer as too old for games (an older luma ignores `game` frames) and
  /// the outgoing session is dropped. Returns the session, or null when the
  /// invite cannot start (not signed in, peer unreachable, already in a
  /// game with this device).
  LanGameSession? invite(String deviceId, LanGameKind kind) {
    if (!_canSendTo(deviceId)) return null;
    final peer = _peers[deviceId];
    if (peer == null || !peer.connected) return null;
    if (sessionWith(deviceId) != null) return null;

    final session = LanGameSession(
      id: _newSessionId(),
      kind: kind,
      peerDeviceId: deviceId,
      peerName: peer.deviceName,
      isHost: true,
    )..phase = LanSessionPhase.awaitingPong;
    _sessions[session.id] = session;
    peer.supportsGames = null;

    _send(session, 'ping');
    _pingTimers[session.id]?.cancel();
    _pingTimers[session.id] = Timer(pingTimeout, () {
      if (_disposed) return;
      final current = _sessions[session.id];
      if (current == null || current.phase != LanSessionPhase.awaitingPong) {
        return;
      }
      _peers[deviceId]?.supportsGames = false;
      _dropSession(session.id);
      _notify();
    });
    _notify();
    return session;
  }

  /// Answers an incoming invitation.
  void acceptInvite(String sessionId) {
    final session = _sessions[sessionId];
    if (session == null ||
        session.phase != LanSessionPhase.incomingInvite ||
        session.paused) {
      return;
    }
    session.phase = session.kind == LanGameKind.battleship
        ? LanSessionPhase.placing
        : LanSessionPhase.playing;
    _send(session, 'accept');
    _notify();
  }

  /// Declines an incoming invitation.
  void declineInvite(String sessionId) {
    final session = _sessions[sessionId];
    if (session == null || session.phase != LanSessionPhase.incomingInvite) {
      return;
    }
    _send(session, 'decline');
    _dropSession(sessionId);
    _notify();
  }

  // ---- Local actions ---------------------------------------------------------

  /// Drops my Connect 4 disc in [column]. Returns false (sending nothing)
  /// when it is not my turn or the move is illegal.
  bool playConnect4(String sessionId, int column) {
    final session = _sessions[sessionId];
    if (session == null ||
        session.kind != LanGameKind.connect4 ||
        !session.isMyTurnConnect4 ||
        session.paused ||
        column < 0 ||
        column >= FourInARowGame.columns) {
      return false;
    }
    final moveIndex = session.fourMoves.length;
    if (!session.four.placeDisc(column, session.mySeat)) return false;
    session.fourMoves.add(column);
    _finishConnect4IfOver(session);
    _send(session, 'move', {'c': column, 'n': moveIndex});
    _notify();
    return true;
  }

  /// Commits my Battleship layout: stores it (and a fresh nonce) locally and
  /// sends only the commitment. Returns false for an invalid fleet.
  bool placeAndCommitBattleship(String sessionId, List<BattleshipShip> ships) {
    final session = _sessions[sessionId];
    if (session == null ||
        session.kind != LanGameKind.battleship ||
        session.phase != LanSessionPhase.placing ||
        session.paused ||
        !isValidBattleshipFleet(ships)) {
      return false;
    }
    final nonce = Uint8List.fromList([
      for (var i = 0; i < 16; i++) _random.nextInt(256),
    ]);
    session
      ..myLayout = List.unmodifiable(ships)
      ..myNonce = nonce
      ..myCommitment = battleshipCommitment(ships, nonce);
    final commitment = session.myCommitment!;
    _send(session, 'commit', {'commitment': commitment});
    if (session.peerCommitted) {
      session
        ..phase = LanSessionPhase.playing
        ..myTurnBattleship = session.isHost;
    }
    _notify();
    return true;
  }

  /// Fires at ([row], [column]) on the peer's fleet.
  bool fireBattleship(String sessionId, int row, int column) {
    final session = _sessions[sessionId];
    if (session == null ||
        session.kind != LanGameKind.battleship ||
        !session.isMyTurnBattleship ||
        session.paused ||
        row < 0 ||
        column < 0 ||
        row >= kBattleshipBoardSize ||
        column >= kBattleshipBoardSize ||
        session.shotsByMe.any((s) => s.row == row && s.column == column)) {
      return false;
    }
    session.pendingShot = (row: row, column: column);
    final sequence = session.shotsByMe.length + session.shotsAtMe.length;
    _send(session, 'shot', {'r': row, 'c': column, 'n': sequence});
    _notify();
    return true;
  }

  /// Resigns the current session.
  void resign(String sessionId) {
    final session = _sessions[sessionId];
    if (session == null || session.finished) return;
    session
      ..phase = LanSessionPhase.finished
      ..outcome = LanOutcome.resigned
      ..paused = false;
    _send(session, 'resign');
    _notify();
  }

  /// Leaves the current session (the way back to the lobby mid-game).
  void leave(String sessionId) {
    final session = _sessions[sessionId];
    if (session == null || session.finished) return;
    session
      ..phase = LanSessionPhase.finished
      ..outcome = LanOutcome.left
      ..paused = false;
    _send(session, 'leave', {'reason': 'left'});
    _notify();
  }

  /// Removes a finished session from the local list (Back to lobby).
  void clearFinished(String sessionId) {
    final session = _sessions[sessionId];
    if (session == null || !session.finished) return;
    _dropSession(sessionId);
    _notify();
  }

  void _dropSession(String sessionId) {
    _sessions.remove(sessionId);
    _pingTimers.remove(sessionId)?.cancel();
    _abandonTimers.remove(sessionId)?.cancel();
  }

  // ---- Incoming messages -----------------------------------------------------

  @override
  void onGameMessage(String deviceId, PeerGameMessage message) {
    if (_disposed) return;
    try {
      _handle(deviceId, message);
    } catch (_) {
      // A game message must never take the repository (or, through it, the
      // link's read loop) down.
    }
  }

  void _handle(String deviceId, PeerGameMessage message) {
    final kind = LanGameKind.fromWire(message.game);
    if (kind == null) return;
    switch (message.op) {
      case 'ping':
        _sendRawTo(deviceId, kind, message.session, 'pong');
        return;
      case 'pong':
        _handlePong(deviceId, kind, message);
        return;
      case 'invite':
        _handleInvite(deviceId, kind, message);
        return;
    }

    final session = _sessions[message.session];
    if (session == null ||
        session.peerDeviceId != deviceId ||
        session.kind != kind) {
      return;
    }
    switch (message.op) {
      case 'accept':
        if (session.isHost &&
            session.phase == LanSessionPhase.inviting &&
            !session.finished) {
          session.phase = kind == LanGameKind.battleship
              ? LanSessionPhase.placing
              : LanSessionPhase.playing;
          session.paused = false;
          _notify();
        }
      case 'decline':
        if (session.isHost && !session.finished) {
          session
            ..phase = LanSessionPhase.finished
            ..outcome = LanOutcome.peerDeclined;
          _notify();
        }
      case 'move':
        if (kind == LanGameKind.connect4) _handleConnect4Move(session, message);
      case 'commit':
        if (kind == LanGameKind.battleship) {
          _handleBattleshipCommit(session, message);
        }
      case 'shot':
        if (kind == LanGameKind.battleship) {
          _handleBattleshipShot(session, message);
        }
      case 'result':
        if (kind == LanGameKind.battleship) {
          _handleBattleshipResult(session, message);
        }
      case 'reveal':
        if (kind == LanGameKind.battleship) {
          _handleBattleshipReveal(session, message);
        }
      case 'resign':
        if (!session.finished) {
          session
            ..phase = LanSessionPhase.finished
            ..outcome = LanOutcome.peerResigned
            ..paused = false;
          _notify();
        }
      case 'leave':
        if (!session.finished) {
          session
            ..phase = LanSessionPhase.finished
            ..outcome = message.data['reason'] == 'illegal'
                ? LanOutcome.illegalEnded
                : LanOutcome.peerLeft
            ..paused = false;
          _notify();
        }
      case 'state':
        _handleState(session, message);
      default:
        break;
    }
  }

  void _handlePong(String deviceId, LanGameKind kind, PeerGameMessage message) {
    final peer = _peers[deviceId];
    if (!_canSendTo(deviceId)) return;
    if (peer != null) peer.supportsGames = true;
    final session = _sessions[message.session];
    if (session != null &&
        session.peerDeviceId == deviceId &&
        session.kind == kind &&
        session.phase == LanSessionPhase.awaitingPong) {
      _pingTimers.remove(session.id)?.cancel();
      session.phase = LanSessionPhase.inviting;
      _send(session, 'invite');
    }
    _notify();
  }

  void _handleInvite(
    String deviceId,
    LanGameKind kind,
    PeerGameMessage message,
  ) {
    if (!_canSendTo(deviceId)) return;
    if (_sessions.containsKey(message.session)) return;
    final peer = _peers[deviceId];
    if (peer != null) peer.supportsGames = true;
    // One game at a time per device: busy devices decline politely.
    if (sessionWith(deviceId) != null) {
      _sendRawTo(deviceId, kind, message.session, 'decline');
      return;
    }
    _sessions[message.session] = LanGameSession(
      id: message.session,
      kind: kind,
      peerDeviceId: deviceId,
      peerName: peer?.deviceName ?? deviceId,
      isHost: false,
    )..phase = LanSessionPhase.incomingInvite;
    _notify();
  }

  /// Counts an illegal peer move; the third ends the session as a forfeit.
  /// One or two are simply not applied (and the honest sender never sends
  /// them — the local rules engine rejects them before anything is sent).
  void _registerIllegal(LanGameSession session) {
    session.illegalPeerMoves++;
    if (session.illegalPeerMoves >= 3 && !session.finished) {
      session
        ..phase = LanSessionPhase.finished
        ..outcome = LanOutcome.illegalEnded
        ..paused = false;
      _send(session, 'leave', {'reason': 'illegal'});
    }
    _notify();
  }

  // ---- Connect 4 -------------------------------------------------------------

  void _finishConnect4IfOver(LanGameSession session) {
    switch (session.four.state) {
      case FourState.playing:
        return;
      case FourState.draw:
        session
          ..phase = LanSessionPhase.finished
          ..outcome = LanOutcome.draw;
      case FourState.playerWon:
        session
          ..phase = LanSessionPhase.finished
          ..outcome = session.mySeat == FourInARowGame.player
              ? LanOutcome.won
              : LanOutcome.lost;
      case FourState.computerWon:
        session
          ..phase = LanSessionPhase.finished
          ..outcome = session.mySeat == FourInARowGame.computer
              ? LanOutcome.won
              : LanOutcome.lost;
    }
  }

  void _handleConnect4Move(LanGameSession session, PeerGameMessage message) {
    if (session.phase != LanSessionPhase.playing ||
        session.outcome != LanOutcome.none) {
      // A stray move outside play (e.g. aimed at a finished game that has
      // already been cleared on this side): count it so the session that
      // may still exist here ends properly.
      if (!session.finished) _registerIllegal(session);
      return;
    }
    final column = (message.data['c'] as num?)?.toInt();
    final sequence = (message.data['n'] as num?)?.toInt();
    final peerIsSeatOne = session.peerSeat == FourInARowGame.player;
    final peerTurn = session.fourMoves.length.isEven == peerIsSeatOne;
    if (column == null ||
        column < 0 ||
        column >= FourInARowGame.columns ||
        sequence != session.fourMoves.length ||
        !peerTurn ||
        !session.four.canDrop(column)) {
      _registerIllegal(session);
      return;
    }
    if (!session.four.placeDisc(column, session.peerSeat)) {
      _registerIllegal(session);
      return;
    }
    session.fourMoves.add(column);
    _finishConnect4IfOver(session);
    _notify();
  }

  // ---- Battleship --------------------------------------------------------------

  void _handleBattleshipCommit(
    LanGameSession session,
    PeerGameMessage message,
  ) {
    if (session.phase != LanSessionPhase.placing && !session.peerCommitted) {
      return;
    }
    final commitment = message.data['commitment'] as String?;
    if (commitment == null || !RegExp(r'^[0-9a-f]{64}$').hasMatch(commitment)) {
      _registerIllegal(session);
      return;
    }
    if (session.peerCommitment != null &&
        session.peerCommitment != commitment) {
      _registerIllegal(session);
      return;
    }
    session.peerCommitment = commitment;
    if (session.myCommitted && session.phase == LanSessionPhase.placing) {
      session
        ..phase = LanSessionPhase.playing
        ..myTurnBattleship = session.isHost;
    }
    _notify();
  }

  Set<({int row, int column})> _hitCells(List<BattleshipShot> shots) => {
    for (final s in shots)
      if (s.result != BattleshipResult.miss) (row: s.row, column: s.column),
  };

  void _handleBattleshipShot(LanGameSession session, PeerGameMessage message) {
    final row = (message.data['r'] as num?)?.toInt();
    final column = (message.data['c'] as num?)?.toInt();
    final layout = session.myLayout;
    if (session.phase != LanSessionPhase.playing ||
        session.outcome != LanOutcome.none ||
        layout == null ||
        session.myTurnBattleship ||
        row == null ||
        column == null ||
        row < 0 ||
        column < 0 ||
        row >= kBattleshipBoardSize ||
        column >= kBattleshipBoardSize ||
        session.shotsAtMe.any((s) => s.row == row && s.column == column)) {
      if (!session.finished) _registerIllegal(session);
      return;
    }
    final judged = evaluateBattleshipShot(
      layout,
      _hitCells(session.shotsAtMe),
      row,
      column,
    );
    final shot = BattleshipShot(
      row: row,
      column: column,
      result: judged.result,
      sunkLength: judged.sunkShip?.length,
    );
    session.shotsAtMe.add(shot);
    session.myTurnBattleship = true;
    _send(session, 'result', {
      'r': row,
      'c': column,
      'v': shot.result.wire,
      if (shot.sunkLength != null) 'l': shot.sunkLength,
    });
    if (_hitCells(session.shotsAtMe).length >= kBattleshipShipCells) {
      session
        ..phase = LanSessionPhase.finished
        ..outcome = LanOutcome.lost;
      _sendReveal(session);
    }
    _notify();
  }

  void _handleBattleshipResult(
    LanGameSession session,
    PeerGameMessage message,
  ) {
    final pending = session.pendingShot;
    final row = (message.data['r'] as num?)?.toInt();
    final column = (message.data['c'] as num?)?.toInt();
    final result = BattleshipResultWire.fromWire(message.data['v'] as String?);
    final sunkLength = (message.data['l'] as num?)?.toInt();
    if (pending == null ||
        row == null ||
        column == null ||
        row != pending.row ||
        column != pending.column ||
        result == null ||
        (result == BattleshipResult.sunk &&
            (sunkLength == null ||
                sunkLength < 2 ||
                sunkLength > kBattleshipBoardSize))) {
      if (!session.finished) _registerIllegal(session);
      return;
    }
    session.pendingShot = null;
    session.myTurnBattleship = false;
    session.shotsByMe.add(
      BattleshipShot(
        row: row,
        column: column,
        result: result,
        sunkLength: result == BattleshipResult.sunk ? sunkLength : null,
      ),
    );
    if (_hitCells(session.shotsByMe).length >= kBattleshipShipCells) {
      session
        ..phase = LanSessionPhase.finished
        ..outcome = LanOutcome.won;
      _sendReveal(session);
    }
    _notify();
  }

  void _sendReveal(LanGameSession session) {
    final layout = session.myLayout;
    final nonce = session.myNonce;
    if (layout == null || nonce == null) return;
    _send(session, 'reveal', {
      'nonce': battleshipNonceToHex(nonce),
      'ships': [for (final s in layout) s.toJson()],
    });
  }

  void _handleBattleshipReveal(
    LanGameSession session,
    PeerGameMessage message,
  ) {
    final rawShips = message.data['ships'];
    final ships = <BattleshipShip>[];
    var wellFormed = rawShips is List;
    if (rawShips is List) {
      for (final raw in rawShips) {
        final ship = BattleshipShip.fromJson(raw);
        if (ship == null) {
          wellFormed = false;
          break;
        }
        ships.add(ship);
      }
    }
    final nonce = battleshipNonceFromHex(message.data['nonce'] as String?);
    final commitment = session.peerCommitment;
    final verified =
        wellFormed &&
        nonce != null &&
        commitment != null &&
        verifyBattleshipReveal(
          commitment: commitment,
          layout: ships,
          nonce: nonce,
          shots: session.shotsByMe,
        );
    if (!verified) {
      session
        ..cheated = true
        ..phase = LanSessionPhase.finished
        ..outcome = LanOutcome.cheated
        ..paused = false;
      _notify();
      return;
    }
    session
      ..peerLayout = ships
      ..peerRevealVerified = true;
    _notify();
  }

  // ---- State resync ------------------------------------------------------------

  void _sendState(LanGameSession session) {
    switch (session.kind) {
      case LanGameKind.connect4:
        _send(session, 'state', {
          'moves': [...session.fourMoves],
        });
      case LanGameKind.battleship:
        _send(session, 'state', {
          'commitment': session.myCommitment,
          'shots': [
            // Host fires first and turns strictly alternate, so the merged
            // log interleaves both sides' shots by index.
            for (
              var i = 0;
              i < session.shotsByMe.length + session.shotsAtMe.length;
              i++
            )
              _stateShot(session, i).toJson(),
          ],
        });
    }
  }

  BattleshipShot _stateShot(LanGameSession session, int index) {
    final mineFirst = session.isHost;
    final byHost = index.isEven == mineFirst;
    return byHost
        ? session.shotsByMe[index ~/ 2]
        : session.shotsAtMe[index ~/ 2];
  }

  void _handleState(LanGameSession session, PeerGameMessage message) {
    if (session.finished) return;
    switch (session.kind) {
      case LanGameKind.connect4:
        _handleConnect4State(session, message);
      case LanGameKind.battleship:
        _handleBattleshipState(session, message);
    }
  }

  void _handleConnect4State(LanGameSession session, PeerGameMessage message) {
    final raw = message.data['moves'];
    if (raw is! List || raw.length > 42) return;
    final rebuilt = FourInARowGame();
    final moves = <int>[];
    for (var i = 0; i < raw.length; i++) {
      final column = (raw[i] as num?)?.toInt();
      if (column == null ||
          column < 0 ||
          column >= FourInARowGame.columns ||
          !rebuilt.placeDisc(
            column,
            i.isEven ? FourInARowGame.player : FourInARowGame.computer,
          )) {
        return; // Invalid log: keep what we have.
      }
      moves.add(column);
    }
    session.four
      ..board = rebuilt.board
      ..state = rebuilt.state
      ..winningCells = rebuilt.winningCells
      ..lastMove = rebuilt.lastMove;
    session.fourMoves
      ..clear()
      ..addAll(moves);
    session.paused = false;
    session.disconnectedAt = null;
    _abandonTimers.remove(session.id)?.cancel();
    _finishConnect4IfOver(session);
    _notify();
  }

  void _handleBattleshipState(LanGameSession session, PeerGameMessage message) {
    final rawShots = message.data['shots'];
    if (rawShots is! List) return;
    final shots = <BattleshipShot>[];
    final seen = <String>{};
    for (var i = 0; i < rawShots.length; i++) {
      final shot = BattleshipShot.fromJson(rawShots[i]);
      // The same coordinate on both boards is legal (each side shoots at a
      // different fleet), so duplicates are judged per firing side.
      if (shot == null || !seen.add('${i.isEven}:${shot.row},${shot.column}')) {
        return;
      }
      shots.add(shot);
    }
    // One side's shots-at-peer and the other's shots-at-me are the same
    // merged log from both ends; split it back by perspective. Host first:
    // even entries are the host's shots, odd entries the guest's.
    final byMe = <BattleshipShot>[];
    final atMe = <BattleshipShot>[];
    for (var i = 0; i < shots.length; i++) {
      final mine = i.isEven == session.isHost;
      (mine ? byMe : atMe).add(shots[i]);
    }
    // I can judge every shot fired at me against my own layout: a state
    // dump that disagrees with what I reported is forged — ignore it.
    final layout = session.myLayout;
    if (layout != null) {
      final hits = <({int row, int column})>{};
      for (final shot in atMe) {
        final honest = evaluateBattleshipShot(
          layout,
          hits,
          shot.row,
          shot.column,
        );
        if (honest.result != shot.result) return;
        if (shot.result != BattleshipResult.miss) {
          hits.add((row: shot.row, column: shot.column));
        }
      }
    }
    final commitment = message.data['commitment'] as String?;
    if (commitment != null &&
        session.peerCommitment != null &&
        session.peerCommitment != commitment) {
      return;
    }
    if (commitment != null && RegExp(r'^[0-9a-f]{64}$').hasMatch(commitment)) {
      session.peerCommitment = commitment;
    }
    session.shotsByMe
      ..clear()
      ..addAll(byMe);
    session.shotsAtMe
      ..clear()
      ..addAll(atMe);
    session.pendingShot = null;
    session.paused = false;
    session.disconnectedAt = null;
    _abandonTimers.remove(session.id)?.cancel();
    if (session.myCommitted && session.peerCommitted) {
      session.phase = LanSessionPhase.playing;
      // The side to move is whoever fired fewer shots (host fired first).
      session.myTurnBattleship =
          (session.isHost && byMe.length == atMe.length) ||
          (!session.isHost && atMe.length == byMe.length + 1);
    }
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final timer in [..._pingTimers.values, ..._abandonTimers.values]) {
      timer.cancel();
    }
    _pingTimers.clear();
    _abandonTimers.clear();
    super.dispose();
  }
}
