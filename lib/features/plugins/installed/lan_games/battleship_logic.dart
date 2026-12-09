import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as pc;

/// Pure Battleship rules for LAN Games: fleet validation, shot evaluation and
/// the commitment scheme that stops either side lying about where its ships
/// are.
///
/// Fog of war works like this:
///
/// 1. Each side places its fleet, picks a random 16-byte nonce, and sends
///    only `SHA-256(layout ‖ nonce)` — the commitment. The layout itself
///    never crosses the wire while the game runs.
/// 2. Shots are coordinates; the owner answers hit, miss or sunk.
/// 3. At game over, both layouts and nonces are revealed. Each side
///    recomputes the commitment and replays every reported answer against
///    the revealed fleet. A mismatch — commitment or any answer — is proof
///    the answerer cheated.

/// Board edge length.
const int kBattleshipBoardSize = 10;

/// The fleet, by ship length. Five ships, 17 cells in all.
const List<int> kBattleshipFleet = [5, 4, 3, 3, 2];

/// Total ship cells in the fleet (5 + 4 + 3 + 3 + 2); sinking all of them
/// ends the game.
const int kBattleshipShipCells = 17;

enum BattleshipResult { miss, hit, sunk }

extension BattleshipResultWire on BattleshipResult {
  String get wire => switch (this) {
    BattleshipResult.miss => 'miss',
    BattleshipResult.hit => 'hit',
    BattleshipResult.sunk => 'sunk',
  };

  static BattleshipResult? fromWire(String? raw) => switch (raw) {
    'miss' => BattleshipResult.miss,
    'hit' => BattleshipResult.hit,
    'sunk' => BattleshipResult.sunk,
    _ => null,
  };
}

/// One placed ship: its length, its anchor cell and which way it extends.
class BattleshipShip {
  const BattleshipShip({
    required this.length,
    required this.row,
    required this.column,
    required this.horizontal,
  });

  final int length;
  final int row;
  final int column;
  final bool horizontal;

  /// Every cell this ship covers, anchor first.
  Iterable<({int row, int column})> get cells sync* {
    for (var i = 0; i < length; i++) {
      yield (
        row: horizontal ? row : row + i,
        column: horizontal ? column + i : column,
      );
    }
  }

  bool covers(int row, int column) =>
      cells.any((c) => c.row == row && c.column == column);

  BattleshipShip moved({required int row, required int column}) =>
      BattleshipShip(
        length: length,
        row: row,
        column: column,
        horizontal: horizontal,
      );

  BattleshipShip rotated() => BattleshipShip(
    length: length,
    row: row,
    column: column,
    horizontal: !horizontal,
  );

  Map<String, Object?> toJson() => {
    'l': length,
    'r': row,
    'c': column,
    'h': horizontal ? 1 : 0,
  };

  static BattleshipShip? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final length = (raw['l'] as num?)?.toInt();
    final row = (raw['r'] as num?)?.toInt();
    final column = (raw['c'] as num?)?.toInt();
    if (length == null || row == null || column == null) return null;
    return BattleshipShip(
      length: length,
      row: row,
      column: column,
      horizontal: raw['h'] == 1,
    );
  }
}

/// Whether [ships] is a legal complete fleet: exactly [kBattleshipFleet],
/// every ship in bounds, no two ships sharing a cell. Ships may touch —
/// only overlap is forbidden.
bool isValidBattleshipFleet(List<BattleshipShip> ships) {
  if (ships.length != kBattleshipFleet.length) return false;
  final lengths = ships.map((s) => s.length).toList()..sort();
  final fleet = [...kBattleshipFleet]..sort();
  for (var i = 0; i < lengths.length; i++) {
    if (lengths[i] != fleet[i]) return false;
  }
  final occupied = <String>{};
  for (final ship in ships) {
    for (final cell in ship.cells) {
      if (cell.row < 0 ||
          cell.column < 0 ||
          cell.row >= kBattleshipBoardSize ||
          cell.column >= kBattleshipBoardSize) {
        return false;
      }
      if (!occupied.add('${cell.row},${cell.column}')) return false;
    }
  }
  return true;
}

/// Whether [ship] could be added to [placed] without going out of bounds or
/// overlapping a placed ship. Touches are allowed.
bool canPlaceBattleshipShip(List<BattleshipShip> placed, BattleshipShip ship) {
  for (final cell in ship.cells) {
    if (cell.row < 0 ||
        cell.column < 0 ||
        cell.row >= kBattleshipBoardSize ||
        cell.column >= kBattleshipBoardSize) {
      return false;
    }
    if (placed.any((other) => other.covers(cell.row, cell.column))) {
      return false;
    }
  }
  return true;
}

/// The ship covering a cell, or null for open water.
BattleshipShip? battleshipShipAt(
  List<BattleshipShip> ships,
  int row,
  int column,
) {
  for (final ship in ships) {
    if (ship.covers(row, column)) return ship;
  }
  return null;
}

/// The canonical text form of a layout that the commitment covers: ships
/// ordered longest first (ties broken by position), so the same fleet always
/// produces the same string whatever order it was placed in.
String battleshipLayoutString(List<BattleshipShip> ships) {
  final sorted = [...ships]
    ..sort((a, b) {
      final byLength = b.length.compareTo(a.length);
      if (byLength != 0) return byLength;
      final byRow = a.row.compareTo(b.row);
      if (byRow != 0) return byRow;
      final byColumn = a.column.compareTo(b.column);
      if (byColumn != 0) return byColumn;
      return (a.horizontal ? 0 : 1).compareTo(b.horizontal ? 0 : 1);
    });
  return [
    for (final s in sorted)
      '${s.length}@${s.row},${s.column},${s.horizontal ? 'H' : 'V'}',
  ].join(';');
}

/// `SHA-256(layout ‖ nonce)` as lowercase hex — the value exchanged before
/// the first shot. [nonce] must be 16 bytes.
String battleshipCommitment(List<BattleshipShip> ships, Uint8List nonce) {
  final layout = utf8.encode(battleshipLayoutString(ships));
  final digest = pc.sha256.convert([...layout, ...nonce]);
  return digest.bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}

/// Decodes a hex nonce (16 bytes, 32 hex chars) or returns null.
Uint8List? battleshipNonceFromHex(String? hex) {
  if (hex == null || hex.length != 32) return null;
  final bytes = Uint8List(16);
  for (var i = 0; i < 16; i++) {
    final byte = int.tryParse(hex.substring(i * 2, i * 2 + 2), radix: 16);
    if (byte == null) return null;
    bytes[i] = byte;
  }
  return bytes;
}

/// Hex for [nonce] bytes.
String battleshipNonceToHex(Uint8List nonce) =>
    nonce.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

/// The honest answer to a shot at ([row], [column]) on [ships], given
/// [alreadyHit] cells. `sunk` comes back — with the ship's length — when
/// this shot completes a ship. A shot at an already-hit or already-missed
/// cell is the caller's problem (it is an illegal move); this only judges
/// fresh water.
({BattleshipResult result, BattleshipShip? sunkShip}) evaluateBattleshipShot(
  List<BattleshipShip> ships,
  Set<({int row, int column})> alreadyHit,
  int row,
  int column,
) {
  final ship = battleshipShipAt(ships, row, column);
  if (ship == null) return (result: BattleshipResult.miss, sunkShip: null);
  final completes = ship.cells.every(
    (c) =>
        (c.row == row && c.column == column) ||
        alreadyHit.contains((row: c.row, column: c.column)),
  );
  return (
    result: completes ? BattleshipResult.sunk : BattleshipResult.hit,
    sunkShip: completes ? ship : null,
  );
}

/// One shot and the answer it got, as exchanged on the wire.
class BattleshipShot {
  const BattleshipShot({
    required this.row,
    required this.column,
    required this.result,
    this.sunkLength,
  });

  final int row;
  final int column;
  final BattleshipResult result;
  final int? sunkLength;

  Map<String, Object?> toJson() => {
    'r': row,
    'c': column,
    'v': result.wire,
    if (sunkLength != null) 'l': sunkLength,
  };

  static BattleshipShot? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final row = (raw['r'] as num?)?.toInt();
    final column = (raw['c'] as num?)?.toInt();
    final result = BattleshipResultWire.fromWire(raw['v'] as String?);
    if (row == null || column == null || result == null) return null;
    if (row < 0 ||
        column < 0 ||
        row >= kBattleshipBoardSize ||
        column >= kBattleshipBoardSize) {
      return null;
    }
    return BattleshipShot(
      row: row,
      column: column,
      result: result,
      sunkLength: (raw['l'] as num?)?.toInt(),
    );
  }
}

/// Checks a revealed layout and nonce against the commitment exchanged
/// before the game, and replays every reported answer ([shots]: the shots
/// fired *at* this layout and what was reported back) against it. Returns
/// false on any mismatch — a wrong commitment, an invalid fleet, or a
/// single reported hit/miss/sunk that the revealed ships do not justify.
bool verifyBattleshipReveal({
  required String commitment,
  required List<BattleshipShip> layout,
  required Uint8List nonce,
  required List<BattleshipShot> shots,
}) {
  if (battleshipCommitment(layout, nonce) != commitment) return false;
  if (!isValidBattleshipFleet(layout)) return false;
  final hitCells = <({int row, int column})>{};
  final seen = <String>{};
  for (final shot in shots) {
    if (!seen.add('${shot.row},${shot.column}')) return false;
    final honest = evaluateBattleshipShot(
      layout,
      hitCells,
      shot.row,
      shot.column,
    );
    if (honest.result != shot.result) return false;
    if (honest.result == BattleshipResult.sunk &&
        honest.sunkShip!.length != shot.sunkLength) {
      return false;
    }
    if (shot.result != BattleshipResult.miss) {
      hitCells.add((row: shot.row, column: shot.column));
    }
  }
  return true;
}
