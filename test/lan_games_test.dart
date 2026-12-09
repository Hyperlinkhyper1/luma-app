import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:luma/features/plugins/installed/lan_games/battleship_logic.dart';
import 'package:luma/features/plugins/installed/lan_games/lan_games_repository.dart';
import 'package:luma/features/plugins/installed/small_games/arcade_games_logic.dart';
import 'package:luma/p2p/peer_crypto.dart';
import 'package:luma/p2p/peer_game.dart';
import 'package:luma/p2p/peer_link.dart';
import 'package:luma/p2p/peer_listener.dart';
import 'package:luma/p2p/peer_protocol.dart';

const _session = '0123456789abcdef';

PeerGameMessage _msg({
  String game = kGameConnect4,
  String session = _session,
  String op = 'move',
  Map<String, dynamic> data = const {},
}) => PeerGameMessage(game: game, session: session, op: op, data: data);

List<BattleshipShip> _fleetA() => const [
  BattleshipShip(length: 5, row: 0, column: 0, horizontal: true),
  BattleshipShip(length: 4, row: 1, column: 0, horizontal: true),
  BattleshipShip(length: 3, row: 2, column: 0, horizontal: true),
  BattleshipShip(length: 3, row: 3, column: 0, horizontal: true),
  BattleshipShip(length: 2, row: 4, column: 0, horizontal: true),
];

List<BattleshipShip> _fleetB() => const [
  BattleshipShip(length: 5, row: 5, column: 5, horizontal: true),
  BattleshipShip(length: 4, row: 6, column: 5, horizontal: true),
  BattleshipShip(length: 3, row: 7, column: 5, horizontal: true),
  BattleshipShip(length: 3, row: 8, column: 5, horizontal: true),
  BattleshipShip(length: 2, row: 9, column: 5, horizontal: true),
];

class _FakeChannel implements PeerGameChannel {
  final List<PeerGameMessage> sent = [];
  void Function(PeerGameMessage message)? deliver;
  PeerGameMessage Function(PeerGameMessage message)? transform;

  @override
  void sendGameMessage(PeerGameMessage message) {
    final out = transform?.call(message) ?? message;
    sent.add(out);
    deliver?.call(out);
  }
}

class _RepoPair {
  _RepoPair({
    Duration pingTimeout = const Duration(seconds: 5),
    Duration abandonAfter = const Duration(minutes: 2),
    bool tamperReveal = false,
  }) {
    a = LanGamesRepository(
      isSignedIn: () => true,
      random: Random(11),
      pingTimeout: pingTimeout,
      abandonAfter: abandonAfter,
    );
    b = LanGamesRepository(
      isSignedIn: () => true,
      random: Random(22),
      pingTimeout: pingTimeout,
      abandonAfter: abandonAfter,
    );
    channelA.deliver = (m) => b.onGameMessage('devA', m);
    channelB.deliver = (m) => a.onGameMessage('devB', m);
    if (tamperReveal) {
      channelB.transform = (m) {
        if (m.op != 'reveal') return m;
        final ships = [
          for (final raw in (m.data['ships'] as List).cast<Map>())
            Map<String, dynamic>.from(raw.cast<String, dynamic>()),
        ];
        // Same fleet length, different place: the commitment cannot match.
        ships.last = {'l': 2, 'r': 9, 'c': 8, 'h': 1};
        return PeerGameMessage(
          game: m.game,
          session: m.session,
          op: m.op,
          data: {...m.data, 'ships': ships},
        );
      };
    }
    a.onPeerAvailable('devB', 'Device B', channelA);
    b.onPeerAvailable('devA', 'Device A', channelB);
  }

  late final LanGamesRepository a;
  late final LanGamesRepository b;
  final channelA = _FakeChannel();
  final channelB = _FakeChannel();

  LanGameSession startConnect4() {
    final invited = a.invite('devB', LanGameKind.connect4)!;
    final incoming = b.pendingInvites.single;
    expect(incoming.id, invited.id);
    b.acceptInvite(incoming.id);
    return a.sessions.singleWhere((s) => s.id == invited.id);
  }

  (LanGameSession, LanGameSession) startBattleship({
    List<BattleshipShip>? fleetForA,
    List<BattleshipShip>? fleetForB,
  }) {
    final invited = a.invite('devB', LanGameKind.battleship)!;
    b.acceptInvite(b.pendingInvites.single.id);
    final sa = a.sessions.singleWhere((s) => s.id == invited.id);
    final sb = b.sessions.singleWhere((s) => s.id == invited.id);
    expect(a.placeAndCommitBattleship(sa.id, fleetForA ?? _fleetA()), isTrue);
    expect(b.placeAndCommitBattleship(sb.id, fleetForB ?? _fleetB()), isTrue);
    expect(sa.phase, LanSessionPhase.playing);
    expect(sb.phase, LanSessionPhase.playing);
    return (sa, sb);
  }

  void dispose() {
    a.dispose();
    b.dispose();
  }
}

Future<void> _waitUntil(
  bool Function() condition,
  String reason, {
  Duration timeout = const Duration(seconds: 5),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) fail('timed out: $reason');
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  group('game message validation', () {
    test('a well-formed message parses', () {
      final parsed = PeerGameMessage.tryParse({
        'type': 'game',
        'game': 'connect4',
        'session': _session,
        'op': 'move',
        'data': {'c': 3},
      });
      expect(parsed, isNotNull);
      expect(parsed!.game, 'connect4');
      expect(parsed.session, _session);
      expect(parsed.op, 'move');
      expect(parsed.data['c'], 3);
    });

    test('non-hex and malformed session ids are rejected', () {
      for (final bad in ['xyz', '0123456789abcde', '0123456789abcdef0', '']) {
        expect(
          PeerGameMessage.tryParse({
            'type': 'game',
            'game': 'connect4',
            'session': bad,
            'op': 'move',
            'data': {},
          }),
          isNull,
          reason: bad,
        );
      }
    });

    test('unknown games and ops are rejected', () {
      expect(
        PeerGameMessage.tryParse({
          'type': 'game',
          'game': 'chess',
          'session': _session,
          'op': 'move',
          'data': {},
        }),
        isNull,
      );
      expect(
        PeerGameMessage.tryParse({
          'type': 'game',
          'game': 'battleship',
          'session': _session,
          'op': 'teleport',
          'data': {},
        }),
        isNull,
      );
    });

    test('missing or non-object data is rejected', () {
      expect(
        PeerGameMessage.tryParse({
          'type': 'game',
          'game': 'connect4',
          'session': _session,
          'op': 'move',
        }),
        isNull,
      );
      expect(
        PeerGameMessage.tryParse({
          'type': 'game',
          'game': 'connect4',
          'session': _session,
          'op': 'move',
          'data': ['not', 'a', 'map'],
        }),
        isNull,
      );
    });

    test('oversize messages are rejected', () {
      expect(
        PeerGameMessage.tryParse({
          'type': 'game',
          'game': 'battleship',
          'session': _session,
          'op': 'state',
          'data': {'blob': 'x' * (kMaxPeerGameMessageBytes + 1)},
        }),
        isNull,
      );
    });

    test('garbage types never throw', () {
      expect(
        PeerGameMessage.tryParse({
          'type': 'game',
          'game': 42,
          'session': [],
          'op': true,
          'data': {},
        }),
        isNull,
      );
      expect(PeerGameMessage.tryParse({'type': 'blob'}), isNull);
      expect(PeerGameMessage.tryParse({}), isNull);
    });
  });

  group('Four in a Row engine (shared with Small Games)', () {
    test('a horizontal four wins for the first seat', () {
      final game = FourInARowGame(random: Random(1));
      const moves = [0, 0, 1, 1, 2, 2, 3];
      for (var i = 0; i < moves.length; i++) {
        expect(
          game.placeDisc(
            moves[i],
            i.isEven ? FourInARowGame.player : FourInARowGame.computer,
          ),
          isTrue,
        );
      }
      expect(game.state, FourState.playerWon);
      expect(game.winningCells.length, greaterThanOrEqualTo(4));
    });

    test('a diagonal four is detected', () {
      final game = FourInARowGame(random: Random(1));
      // Bottom-left diagonal: player discs at (5,0),(4,1),(3,2),(2,3),
      // built up with opponent filler underneath each step.
      const p = FourInARowGame.player;
      const c = FourInARowGame.computer;
      const script = [
        (0, p),
        (1, c),
        (1, p),
        (2, c),
        (6, p),
        (2, c),
        (2, p),
        (3, c),
        (6, p),
        (3, c),
        (6, p),
        (3, c),
        (3, p),
      ];
      for (final (column, who) in script) {
        expect(game.placeDisc(column, who), isTrue, reason: '$column/$who');
      }
      expect(game.state, FourState.playerWon);
    });

    test('a full board with no four is a draw', () {
      final game = FourInARowGame(random: Random(1));
      const evenRow = [1, 1, 2, 2, 1, 1, 2];
      const oddRow = [2, 2, 1, 1, 2, 2, 1];
      game.board = [
        for (var r = 0; r < FourInARowGame.rows; r++)
          [...(r.isEven ? evenRow : oddRow)],
      ];
      game.board[0][0] = 0;
      expect(game.placeDisc(0, FourInARowGame.player), isTrue);
      expect(game.state, FourState.draw);
    });

    test('full columns and out-of-range columns are illegal', () {
      final game = FourInARowGame(random: Random(1));
      for (var i = 0; i < FourInARowGame.rows; i++) {
        expect(
          game.placeDisc(
            0,
            i.isEven ? FourInARowGame.player : FourInARowGame.computer,
          ),
          isTrue,
        );
      }
      expect(game.canDrop(0), isFalse);
      expect(game.placeDisc(0, FourInARowGame.player), isFalse);
      expect(game.placeDisc(-1, FourInARowGame.player), isFalse);
      expect(game.placeDisc(7, FourInARowGame.player), isFalse);
      expect(game.placeDisc(1, 99), isFalse);
    });
  });

  group('Battleship logic', () {
    test('the standard fleet validates; overlaps and overflow do not', () {
      expect(isValidBattleshipFleet(_fleetA()), isTrue);
      final overlapping = [
        ..._fleetA().take(4),
        const BattleshipShip(length: 2, row: 0, column: 0, horizontal: true),
      ];
      expect(isValidBattleshipFleet(overlapping), isFalse);
      final overflowing = [
        ..._fleetA().take(4),
        const BattleshipShip(length: 2, row: 9, column: 9, horizontal: true),
      ];
      expect(isValidBattleshipFleet(overflowing), isFalse);
      final wrongFleet = [
        ..._fleetA().take(4),
        const BattleshipShip(length: 6, row: 9, column: 0, horizontal: true),
      ];
      expect(isValidBattleshipFleet(wrongFleet), isFalse);
    });

    test('shots judge miss, hit and sunk', () {
      final ships = _fleetA();
      expect(
        evaluateBattleshipShot(ships, const {}, 9, 9).result,
        BattleshipResult.miss,
      );
      expect(
        evaluateBattleshipShot(ships, const {}, 0, 0).result,
        BattleshipResult.hit,
      );
      final almostSunk = {(row: 4, column: 0)};
      final sunk = evaluateBattleshipShot(ships, almostSunk, 4, 1);
      expect(sunk.result, BattleshipResult.sunk);
      expect(sunk.sunkShip!.length, 2);
    });

    test('a commitment verifies against its reveal', () {
      final ships = _fleetA();
      final nonce = Uint8List.fromList(List.generate(16, (i) => i * 7 % 256));
      final commitment = battleshipCommitment(ships, nonce);
      expect(battleshipNonceFromHex(battleshipNonceToHex(nonce)), nonce);
      expect(
        verifyBattleshipReveal(
          commitment: commitment,
          layout: ships,
          nonce: nonce,
          shots: const [
            BattleshipShot(row: 9, column: 9, result: BattleshipResult.miss),
            BattleshipShot(row: 0, column: 0, result: BattleshipResult.hit),
          ],
        ),
        isTrue,
      );
    });

    test('a moved ship breaks the commitment', () {
      final ships = _fleetA();
      final nonce = Uint8List.fromList(List.generate(16, (i) => 255 - i));
      final commitment = battleshipCommitment(ships, nonce);
      final moved = [
        ...ships.take(4),
        const BattleshipShip(length: 2, row: 9, column: 8, horizontal: true),
      ];
      expect(
        verifyBattleshipReveal(
          commitment: commitment,
          layout: moved,
          nonce: nonce,
          shots: const [],
        ),
        isFalse,
      );
    });

    test('a lying answer breaks verification even with the right layout', () {
      final ships = _fleetA();
      final nonce = Uint8List.fromList(List.generate(16, (i) => i));
      final commitment = battleshipCommitment(ships, nonce);
      // (0,0) is a ship cell, but the answer exchanged says "miss".
      expect(
        verifyBattleshipReveal(
          commitment: commitment,
          layout: ships,
          nonce: nonce,
          shots: const [
            BattleshipShot(row: 0, column: 0, result: BattleshipResult.miss),
          ],
        ),
        isFalse,
      );
      // And a "sunk" with the wrong ship length is a lie too.
      expect(
        verifyBattleshipReveal(
          commitment: commitment,
          layout: ships,
          nonce: nonce,
          shots: const [
            BattleshipShot(row: 4, column: 0, result: BattleshipResult.hit),
            BattleshipShot(
              row: 4,
              column: 1,
              result: BattleshipResult.sunk,
              sunkLength: 5,
            ),
          ],
        ),
        isFalse,
      );
    });
  });

  group('repositories over fake channels', () {
    test('ping timeout marks the peer too old and drops the invite', () async {
      final repo = LanGamesRepository(
        isSignedIn: () => true,
        random: Random(3),
        pingTimeout: const Duration(milliseconds: 60),
      );
      addTearDown(repo.dispose);
      final silent = _FakeChannel(); // never answers: an old luma.
      repo.onPeerAvailable('old-device', 'Old Laptop', silent);
      final session = repo.invite('old-device', LanGameKind.connect4);
      expect(session, isNotNull);
      expect(silent.sent.single.op, 'ping');
      await _waitUntil(
        () => repo.peers.single.supportsGames == false,
        'peer marked too old',
      );
      expect(repo.sessions, isEmpty);
    });

    test('nothing is sent while signed out', () {
      final repo = LanGamesRepository(isSignedIn: () => false);
      addTearDown(repo.dispose);
      final channel = _FakeChannel();
      repo.onPeerAvailable('devB', 'Device B', channel);
      expect(repo.invite('devB', LanGameKind.connect4), isNull);
      repo.onGameMessage('devB', _msg(op: 'ping', game: kGameConnect4));
      expect(channel.sent, isEmpty);
    });

    test('connect4: invite, accept, alternating moves, win', () {
      final pair = _RepoPair();
      addTearDown(pair.dispose);
      final sa = pair.startConnect4();
      final sb = pair.b.sessions.single;
      const script = [0, 1, 0, 1, 0, 1, 0];
      for (var i = 0; i < script.length; i++) {
        if (i.isEven) {
          expect(sa.isMyTurnConnect4, isTrue);
          expect(pair.a.playConnect4(sa.id, script[i]), isTrue);
        } else {
          expect(sb.isMyTurnConnect4, isTrue);
          expect(pair.b.playConnect4(sb.id, script[i]), isTrue);
        }
      }
      expect(sa.outcome, LanOutcome.won);
      expect(sb.outcome, LanOutcome.lost);
      expect(sa.four.state, FourState.playerWon);
      expect(sb.four.board[5][0], FourInARowGame.player);
      expect(sb.four.board[2][0], FourInARowGame.player);
    });

    test('connect4: an out-of-turn local move is refused before sending', () {
      final pair = _RepoPair();
      addTearDown(pair.dispose);
      final sa = pair.startConnect4();
      final sb = pair.b.sessions.single;
      expect(pair.b.playConnect4(sb.id, 3), isFalse); // host moves first
      expect(pair.a.playConnect4(sa.id, 3), isTrue);
      expect(pair.b.playConnect4(sb.id, 3), isTrue);
      expect(pair.b.playConnect4(sb.id, 4), isFalse); // not B's turn again
      expect(sa.fourMoves, [3, 3]);
    });

    test('connect4: three illegal peer moves end the session', () {
      final pair = _RepoPair();
      addTearDown(pair.dispose);
      final sa = pair.startConnect4();
      final sb = pair.b.sessions.single;
      expect(pair.a.playConnect4(sa.id, 0), isTrue);
      expect(pair.b.playConnect4(sb.id, 1), isTrue);
      // Now it is A's turn. A forged move "from B" is illegal every time:
      // the sequence number is right but it is not B's turn.
      for (var attempt = 0; attempt < 3; attempt++) {
        pair.a.onGameMessage(
          'devB',
          _msg(
            session: sa.id,
            op: 'move',
            data: {'c': 2, 'n': sa.fourMoves.length},
          ),
        );
      }
      expect(sa.illegalPeerMoves, 3);
      expect(sa.phase, LanSessionPhase.finished);
      expect(sa.outcome, LanOutcome.illegalEnded);
      expect(sa.fourMoves, [0, 1]); // illegal discs never landed
      // B was told, via the leave, that the session ended over illegals.
      expect(sb.outcome, LanOutcome.illegalEnded);
    });

    test('battleship: commit, shoot, sink, reveal verifies', () {
      final pair = _RepoPair();
      addTearDown(pair.dispose);
      final (sa, sb) = pair.startBattleship();
      expect(sa.isHost, isTrue);
      expect(sb.isHost, isFalse);
      expect(sa.myTurnBattleship, isTrue); // inviter shoots first

      final targets = [for (final s in _fleetB()) ...s.cells];
      final water = [
        for (var r = 0; r < kBattleshipBoardSize; r++)
          for (var c = 0; c < kBattleshipBoardSize; c++)
            if (battleshipShipAt(_fleetA(), r, c) == null) (row: r, column: c),
      ].take(16).toList();
      for (var i = 0; i < water.length; i++) {
        expect(
          pair.a.fireBattleship(sa.id, targets[i].row, targets[i].column),
          isTrue,
          reason: 'A shot $i',
        );
        expect(
          pair.b.fireBattleship(sb.id, water[i].row, water[i].column),
          isTrue,
          reason: 'B shot $i',
        );
      }
      final last = targets.last;
      expect(pair.a.fireBattleship(sa.id, last.row, last.column), isTrue);
      expect(sa.outcome, LanOutcome.won);
      expect(sb.outcome, LanOutcome.lost);
      expect(sa.peerRevealVerified, isTrue);
      expect(sb.peerRevealVerified, isTrue);
      expect(sa.cheated, isFalse);
      expect(
        sa.shotsByMe.where((s) => s.result != BattleshipResult.miss).length,
        kBattleshipShipCells,
      );
    });

    test('battleship: duplicate shots are refused locally', () {
      final pair = _RepoPair();
      addTearDown(pair.dispose);
      final (sa, sb) = pair.startBattleship();
      expect(pair.a.fireBattleship(sa.id, 9, 9), isTrue);
      expect(pair.b.fireBattleship(sb.id, 9, 9), isTrue);
      expect(pair.a.fireBattleship(sa.id, 9, 9), isFalse);
      expect(sa.shotsByMe.single.row, 9);
    });

    test('battleship: a tampered reveal is caught as cheating', () {
      final pair = _RepoPair(tamperReveal: true);
      addTearDown(pair.dispose);
      final (sa, sb) = pair.startBattleship();
      final targets = [for (final s in _fleetB()) ...s.cells];
      final water = [
        for (var r = 0; r < kBattleshipBoardSize; r++)
          for (var c = 0; c < kBattleshipBoardSize; c++)
            if (battleshipShipAt(_fleetA(), r, c) == null)
              (row: r, column: c),
      ].take(16).toList();
      for (var i = 0; i < water.length; i++) {
        pair.a.fireBattleship(sa.id, targets[i].row, targets[i].column);
        pair.b.fireBattleship(sb.id, water[i].row, water[i].column);
      }
      final last = targets.last;
      pair.a.fireBattleship(sa.id, last.row, last.column);
      expect(sa.outcome, LanOutcome.cheated);
      expect(sa.cheated, isTrue);
      expect(sa.peerRevealVerified, isFalse);
      // B's own receipt of A's honest reveal still verifies.
      expect(sb.peerRevealVerified, isTrue);
    });

    test('a dropped link pauses the session; reconnecting resyncs it', () {
      final pair = _RepoPair();
      addTearDown(pair.dispose);
      final sa = pair.startConnect4();
      final sb = pair.b.sessions.single;
      expect(pair.a.playConnect4(sa.id, 2), isTrue);
      expect(pair.b.playConnect4(sb.id, 3), isTrue);

      pair.a.onPeerGone('devB');
      expect(sa.paused, isTrue);
      pair.a.onPeerAvailable('devB', 'Device B', pair.channelA);
      expect(sa.paused, isFalse);
      // B received A's state dump on reconnect and rebuilt the same board.
      expect(sb.fourMoves, [2, 3]);
      expect(sa.fourMoves, [2, 3]);
    });

    test('a session is abandoned after the disconnect window', () async {
      final pair = _RepoPair(abandonAfter: const Duration(milliseconds: 80));
      addTearDown(pair.dispose);
      final sa = pair.startConnect4();
      pair.a.onPeerGone('devB');
      expect(sa.paused, isTrue);
      await _waitUntil(() => sa.outcome == LanOutcome.abandoned, 'abandoned');
      expect(sa.phase, LanSessionPhase.finished);
    });

    test('declined and resigned sessions land on the right outcomes', () {
      final pair = _RepoPair();
      addTearDown(pair.dispose);
      final invited = pair.a.invite('devB', LanGameKind.connect4)!;
      pair.b.declineInvite(pair.b.pendingInvites.single.id);
      final sa = pair.a.sessions.singleWhere((s) => s.id == invited.id);
      expect(sa.outcome, LanOutcome.peerDeclined);

      final pair2 = _RepoPair();
      addTearDown(pair2.dispose);
      final sa2 = pair2.startConnect4();
      final sb2 = pair2.b.sessions.single;
      pair2.b.resign(sb2.id);
      expect(sa2.outcome, LanOutcome.peerResigned);
      expect(sb2.outcome, LanOutcome.resigned);
    });
  });

  group('over real TCP loopback (p2p_test pattern)', () {
    test('game frames are dropped before the link is ready', () async {
      final listener = PeerListener();
      addTearDown(listener.stop);
      const token = 'lan-games-token';
      final ping = _msg(game: kGameConnect4, op: 'ping');
      final serverGames = <PeerGameMessage>[];
      final clientGames = <PeerGameMessage>[];
      late PeerLink serverLink;
      final serverLinkReady = Completer<PeerLink>();
      listener.factory = (socket) {
        serverLink = PeerLink(
          socket: socket,
          localHello: _hello('server-device'),
          handshakeKey: token,
          isInitiator: false,
          onReady: (_) {},
          onSnapshot: (_, _, _) async => false,
          provideSnapshot: (_) async => null,
          onClose: (_) {},
          onGameMessage: serverGames.add,
        );
        // Sent synchronously at construction, while still handshaking.
        serverLink.sendGameMessage(ping);
        if (!serverLinkReady.isCompleted) serverLinkReady.complete(serverLink);
        return serverLink;
      };
      final port = await listener.start();
      final clientSocket = await Socket.connect('127.0.0.1', port);
      final clientReady = Completer<void>();
      final clientLink = PeerLink(
        socket: clientSocket,
        localHello: _hello('client-device'),
        handshakeKey: token,
        isInitiator: true,
        onReady: (_) {
          if (!clientReady.isCompleted) clientReady.complete();
        },
        onSnapshot: (_, _, _) async => false,
        provideSnapshot: (_) async => null,
        onClose: (_) {},
        onGameMessage: clientGames.add,
      );
      addTearDown(clientLink.close);
      // Also sent synchronously, before the handshake can have completed.
      expect(clientLink.state, isNot(PeerLinkState.ready));
      clientLink.sendGameMessage(ping);

      serverLink = await serverLinkReady.future.timeout(
        const Duration(seconds: 5),
      );
      await clientReady.future.timeout(const Duration(seconds: 5));
      await _waitUntil(() => serverLink.state == PeerLinkState.ready, 'ready');
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(serverGames, isEmpty);
      expect(clientGames, isEmpty);

      // Once ready, the same message goes through.
      clientLink.sendGameMessage(ping);
      await _waitUntil(() => serverGames.isNotEmpty, 'ping delivered');
      expect(serverGames.single.op, 'ping');
      expect(serverGames.single.game, kGameConnect4);
    });

    test('two repositories play connect4 over two real links', () async {
      final listener = PeerListener();
      addTearDown(listener.stop);
      const token = 'lan-games-two-link-token';

      final repoA = LanGamesRepository(
        isSignedIn: () => true,
        random: Random(5),
      );
      final repoB = LanGamesRepository(
        isSignedIn: () => true,
        random: Random(6),
      );
      addTearDown(repoA.dispose);
      addTearDown(repoB.dispose);

      late PeerLink serverLink;
      listener.factory = (socket) {
        serverLink = PeerLink(
          socket: socket,
          localHello: _hello('server-device'),
          handshakeKey: token,
          isInitiator: false,
          onReady: (hello) => repoB.onPeerAvailable(
            hello.deviceId,
            hello.deviceName,
            serverLink,
          ),
          onSnapshot: (_, _, _) async => false,
          provideSnapshot: (_) async => null,
          onClose: (_) {},
          onGameMessage: (m) => repoB.onGameMessage('client-device', m),
        );
        return serverLink;
      };
      final port = await listener.start();
      final clientSocket = await Socket.connect('127.0.0.1', port);
      late PeerLink clientLink;
      clientLink = PeerLink(
        socket: clientSocket,
        localHello: _hello('client-device'),
        handshakeKey: token,
        isInitiator: true,
        onReady: (hello) =>
            repoA.onPeerAvailable(hello.deviceId, hello.deviceName, clientLink),
        onSnapshot: (_, _, _) async => false,
        provideSnapshot: (_) async => null,
        onClose: (_) {},
        onGameMessage: (m) => repoA.onGameMessage('server-device', m),
      );
      addTearDown(clientLink.close);

      await _waitUntil(
        () =>
            repoA.peers.any((p) => p.connected) &&
            repoB.peers.any((p) => p.connected),
        'both repositories see their peer',
      );

      final invited = repoA.invite('server-device', LanGameKind.connect4);
      expect(invited, isNotNull);
      await _waitUntil(() => repoB.pendingInvites.isNotEmpty, 'invite arrived');
      final incoming = repoB.pendingInvites.single;
      expect(incoming.id, invited!.id);
      repoB.acceptInvite(incoming.id);
      await _waitUntil(
        () => repoA.activeSession?.phase == LanSessionPhase.playing,
        'game started on A',
      );

      final sa = repoA.activeSession!;
      expect(repoA.playConnect4(sa.id, 3), isTrue);
      await _waitUntil(
        () => repoB.sessions.single.fourMoves.length == 1,
        'move 1 crossed',
      );
      final sb = repoB.sessions.single;
      expect(sb.four.board[5][3], FourInARowGame.player);
      expect(repoB.playConnect4(sb.id, 3), isTrue);
      await _waitUntil(
        () => repoA.activeSession!.fourMoves.length == 2,
        'move 2 crossed',
      );
      expect(repoA.activeSession!.four.board[4][3], FourInARowGame.computer);
    });
  });
}

/// Same helper shape as p2p_test.dart.
PeerHello _hello(String deviceId) => PeerHello(
  deviceId: deviceId,
  deviceName: deviceId,
  platform: 'test',
  nonce: newPeerNonce(),
  collections: const {},
);
