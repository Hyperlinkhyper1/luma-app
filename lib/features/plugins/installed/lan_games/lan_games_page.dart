import 'dart:math';

import 'package:flutter/material.dart';

import '../../../../app/server_account_gate.dart';
import '../../../../app/widgets.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../sync/sync_scope.dart';
import '../../../../theme/luma_theme.dart';
import '../small_games/arcade_games_logic.dart';
import 'battleship_logic.dart';
import 'lan_games_repository.dart';
import 'lan_games_scope.dart';

/// The LAN Games plugin page: a lobby of connected same-account devices,
/// invitations, and the two game boards.
///
/// Until this device is signed in it shows the same account prompt the
/// `requiresAccount` plugins show — LAN Games never talks to the luma
/// server, but the peer handshake that proves both devices share an account
/// is what makes play possible at all.
class LanGamesPage extends StatefulWidget {
  const LanGamesPage({super.key});

  @override
  State<LanGamesPage> createState() => _LanGamesPageState();
}

class _LanGamesPageState extends State<LanGamesPage> {
  String? _selectedSessionId;
  String? _inviteDialogFor;

  // Battleship placement (local until committed).
  final List<BattleshipShip> _placedShips = [];
  int _selectedShip = 0;
  bool _horizontal = true;
  final Random _random = Random();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      LanGamesScope.of(context).addListener(_onRepoChanged);
      _onRepoChanged();
    });
  }

  @override
  void dispose() {
    LanGamesScope.of(context).removeListener(_onRepoChanged);
    super.dispose();
  }

  void _onRepoChanged() {
    if (!mounted) return;
    final repo = LanGamesScope.of(context);
    final selectedStillThere =
        _selectedSessionId != null &&
        repo.sessions.any((s) => s.id == _selectedSessionId);
    final activeId =
        repo.activeSession?.id ??
        repo.sessions.where((s) => s.finished).lastOrNull?.id;
    if (!selectedStillThere && activeId != null) {
      setState(() {
        _selectedSessionId = activeId;
        _placedShips.clear();
        _selectedShip = 0;
      });
    }
    final invites = repo.pendingInvites;
    if (invites.isNotEmpty && _inviteDialogFor != invites.first.id) {
      _inviteDialogFor = invites.first.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showInviteDialog(invites.first);
      });
    }
  }

  void _showInviteDialog(LanGameSession session) {
    final t = L.of(context);
    final repo = LanGamesScope.of(context);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: Text(_gameName(t, session.kind)),
        content: SizedBox(
          width: lumaDialogWidth(dialogContext, 420),
          child: Text(
            t.lanGamesInvitedYou(session.peerName, _gameName(t, session.kind)),
          ),
        ),
        actions: [
          LumaGhostButton(
            label: t.lanGamesDecline,
            onTap: () {
              repo.declineInvite(session.id);
              Navigator.of(dialogContext).pop();
            },
          ),
          LumaPrimaryButton(
            label: t.lanGamesAccept,
            icon: Icons.check_rounded,
            onTap: () {
              repo.acceptInvite(session.id);
              Navigator.of(dialogContext).pop();
            },
          ),
        ],
      ),
    ).whenComplete(() {
      if (_inviteDialogFor == session.id) _inviteDialogFor = null;
    });
  }

  String _gameName(L t, LanGameKind kind) => switch (kind) {
    LanGameKind.connect4 => t.lanGamesFourName,
    LanGameKind.battleship => t.lanGamesBattleshipName,
  };

  String _statusText(L t, LanGameSession session) {
    if (session.paused) return t.lanGamesOpponentDisconnected;
    if (session.finished) return _outcomeText(t, session);
    final myTurn = session.kind == LanGameKind.connect4
        ? session.isMyTurnConnect4
        : session.isMyTurnBattleship;
    return myTurn
        ? t.lanGamesYourTurn
        : t.lanGamesOpponentTurn(session.peerName);
  }

  String _outcomeText(L t, LanGameSession session) => switch (session.outcome) {
    LanOutcome.won || LanOutcome.peerResigned => t.lanGamesYouWin,
    LanOutcome.lost => t.lanGamesOpponentWins(session.peerName),
    LanOutcome.draw => t.lanGamesDraw,
    LanOutcome.resigned => t.lanGamesYouResigned,
    LanOutcome.left => t.lanGamesYouLeft,
    LanOutcome.peerLeft => t.lanGamesOpponentLeft(session.peerName),
    LanOutcome.peerDeclined => t.lanGamesPeerDeclined(session.peerName),
    LanOutcome.abandoned => t.lanGamesAbandoned,
    LanOutcome.cheated => t.lanGamesCheated,
    LanOutcome.illegalEnded => t.lanGamesIllegalEnded,
    LanOutcome.none => '',
  };

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final sync = SyncScope.of(context);
    final repo = LanGamesScope.of(context);

    return ListenableBuilder(
      listenable: sync,
      builder: (context, _) {
        if (!sync.signedIn) {
          return ServerAccountRequired(
            title: t.lanGamesNeedsSignInTitle,
            description: t.lanGamesNeedsSignInDescription,
            icon: Icons.sports_esports_rounded,
          );
        }
        return ListenableBuilder(
          listenable: repo,
          builder: (context, _) {
            LanGameSession? shown;
            for (final s in repo.sessions) {
              if (s.id == _selectedSessionId) shown = s;
            }
            shown ??= repo.activeSession;
            if (shown != null &&
                (shown.phase == LanSessionPhase.playing ||
                    shown.phase == LanSessionPhase.placing ||
                    shown.finished)) {
              return _gameView(t, repo, shown);
            }
            return _lobby(t, repo);
          },
        );
      },
    );
  }

  // ---- Lobby ---------------------------------------------------------------

  Widget _lobby(L t, LanGamesRepository repo) {
    final luma = context.luma;
    final connected = repo.peers.where((p) => p.connected).toList();
    final outgoing = [
      for (final s in repo.sessions)
        if (s.phase == LanSessionPhase.inviting ||
            s.phase == LanSessionPhase.awaitingPong)
          s,
    ];
    final finished = [
      for (final s in repo.sessions)
        if (s.finished && s.id != _selectedSessionId) s,
    ];
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  LumaIconBadge(
                    icon: Icons.sports_esports_rounded,
                    color: luma.accent,
                    size: 48,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.lanGamesTitle,
                          style: TextStyle(
                            color: luma.textPrimary,
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          t.lanGamesSubtitle,
                          style: TextStyle(color: luma.textMuted, height: 1.4),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              if (connected.isEmpty)
                LumaEmptyState(
                  icon: Icons.devices_rounded,
                  title: t.lanGamesNoDevicesTitle,
                  subtitle: t.lanGamesNoDevicesHint,
                )
              else
                for (final peer in connected) ...[
                  _peerRow(t, repo, peer),
                  const SizedBox(height: 12),
                ],
              for (final session in outgoing) ...[
                const SizedBox(height: 4),
                LumaCard(
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          t.lanGamesWaiting(session.peerName),
                          style: TextStyle(color: luma.textPrimary),
                        ),
                      ),
                      LumaGhostButton(
                        label: t.lanGamesLeave,
                        onTap: () => repo.leave(session.id),
                      ),
                    ],
                  ),
                ),
              ],
              if (finished.isNotEmpty) ...[
                const SizedBox(height: 20),
                Text(
                  t.lanGamesRecentGames,
                  style: TextStyle(
                    color: luma.textSecondary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                for (final session in finished) ...[
                  LumaCard(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${_gameName(t, session.kind)} · ${_outcomeText(t, session)}',
                            style: TextStyle(color: luma.textPrimary),
                          ),
                        ),
                        LumaGhostButton(
                          label: t.lanGamesDismiss,
                          onTap: () => repo.clearFinished(session.id),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _peerRow(L t, LanGamesRepository repo, LanPeer peer) {
    final luma = context.luma;
    final busy = repo.sessionWith(peer.deviceId) != null;
    final tooOld = peer.supportsGames == false;
    final status = busy
        ? t.lanGamesInGame
        : tooOld
        ? t.lanGamesTooOld
        : peer.supportsGames == true
        ? t.lanGamesConnected
        : t.lanGamesAvailable;
    final info = Row(
      children: [
        LumaIconBadge(
          icon: Icons.devices_rounded,
          color: luma.accent,
          size: 44,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                peer.deviceName,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                status,
                style: TextStyle(
                  color: tooOld ? luma.warning : luma.textMuted,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ],
    );
    return LumaCard(
      padding: const EdgeInsets.all(16),
      child: (!busy && !tooOld)
          ? LumaResponsiveRow(
              breakpoint: 640,
              spacing: 12,
              runSpacing: 12,
              primary: info,
              trailing: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  LumaGhostButton(
                    label: t.lanGamesInviteFour,
                    icon: Icons.grid_view_rounded,
                    onTap: () =>
                        repo.invite(peer.deviceId, LanGameKind.connect4),
                  ),
                  LumaGhostButton(
                    label: t.lanGamesInviteBattleship,
                    icon: Icons.water_rounded,
                    onTap: () =>
                        repo.invite(peer.deviceId, LanGameKind.battleship),
                  ),
                ],
              ),
            )
          : info,
    );
  }

  // ---- Game view -------------------------------------------------------------

  Widget _gameView(L t, LanGamesRepository repo, LanGameSession session) {
    final luma = context.luma;
    final phone = context.isPhoneWidth;
    final titleRow = Row(
      children: [
        IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          color: luma.textSecondary,
          onPressed: () {
            if (session.finished) {
              repo.clearFinished(session.id);
            } else {
              repo.leave(session.id);
            }
            setState(() => _selectedSessionId = null);
          },
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _gameName(t, session.kind),
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: phone ? 18 : 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                session.peerName,
                style: TextStyle(color: luma.textMuted),
              ),
            ],
          ),
        ),
      ],
    );
    return SingleChildScrollView(
      padding: EdgeInsets.all(phone ? 16 : 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (session.finished)
                titleRow
              else
                LumaResponsiveRow(
                  breakpoint: 400,
                  spacing: 10,
                  runSpacing: 10,
                  primary: titleRow,
                  trailing: LumaGhostButton(
                    label: t.lanGamesResign,
                    icon: Icons.flag_outlined,
                    onTap: session.paused
                        ? null
                        : () => repo.resign(session.id),
                  ),
                ),
              const SizedBox(height: 16),
              if (session.paused && !session.finished) ...[
                _banner(
                  luma,
                  Icons.cloud_off_rounded,
                  '${t.lanGamesOpponentDisconnected}. ${t.lanGamesPausedHint}',
                ),
                const SizedBox(height: 16),
              ],
              Text(
                _statusText(t, session),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 16),
              if (session.kind == LanGameKind.connect4)
                _connect4Board(t, repo, session)
              else
                _battleshipView(t, repo, session),
              const SizedBox(height: 16),
              if (session.finished)
                LumaPrimaryButton(
                  label: t.lanGamesBackToLobby,
                  icon: Icons.arrow_back_rounded,
                  expand: true,
                  onTap: () {
                    repo.clearFinished(session.id);
                    setState(() => _selectedSessionId = null);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _banner(LumaPalette luma, IconData icon, String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    decoration: BoxDecoration(
      color: luma.accentSubtle,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      children: [
        Icon(icon, color: luma.accent, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: TextStyle(color: luma.textPrimary, fontSize: 14),
          ),
        ),
      ],
    ),
  );

  Widget _connect4Board(L t, LanGamesRepository repo, LanGameSession session) {
    final palette = context.luma;
    final game = session.four;
    final mine = palette.accent;
    final theirs = palette.warning;
    return Column(
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final width = min(constraints.maxWidth, 470.0);
            final cell = width / FourInARowGame.columns;
            return Center(
              child: Container(
                width: width,
                padding: const EdgeInsets.symmetric(vertical: 4),
                decoration: BoxDecoration(
                  color: palette.accentSubtle,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  children: [
                    for (var c = 0; c < FourInARowGame.columns; c++)
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: session.isMyTurnConnect4 && !session.paused
                            ? () => repo.playConnect4(session.id, c)
                            : null,
                        child: SizedBox(
                          width: cell,
                          child: Column(
                            children: [
                              for (var r = 0; r < FourInARowGame.rows; r++)
                                _disc(
                                  palette,
                                  game,
                                  r,
                                  c,
                                  cell,
                                  mine,
                                  theirs,
                                  session,
                                ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 14,
          children: [
            _legend(mine, t.lanGamesYou),
            _legend(theirs, session.peerName),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          t.lanGamesConnect4Hint,
          textAlign: TextAlign.center,
          style: TextStyle(color: palette.textMuted, fontSize: 13),
        ),
      ],
    );
  }

  Widget _legend(Color color, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 14,
        height: 14,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 6),
      Flexible(child: Text(label)),
    ],
  );

  Widget _disc(
    LumaPalette palette,
    FourInARowGame game,
    int r,
    int c,
    double cell,
    Color mine,
    Color theirs,
    LanGameSession session,
  ) {
    final value = game.board[r][c];
    final winning = game.winningCells.contains((r, c));
    final last = game.lastMove == (r, c);
    return Container(
      width: cell,
      height: cell,
      padding: EdgeInsets.all(cell * .1),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: switch (value) {
            FourInARowGame.player =>
              session.mySeat == FourInARowGame.player ? mine : theirs,
            FourInARowGame.computer =>
              session.mySeat == FourInARowGame.computer ? mine : theirs,
            _ => palette.surface,
          },
          border: Border.all(
            color: winning
                ? palette.textPrimary
                : last
                ? palette.textSecondary
                : palette.border,
            width: winning ? 3 : (last ? 2 : 1),
          ),
        ),
      ),
    );
  }

  // ---- Battleship ------------------------------------------------------------

  Widget _battleshipView(L t, LanGamesRepository repo, LanGameSession session) {
    if (session.phase == LanSessionPhase.placing && !session.myCommitted) {
      return _placementView(t, repo, session);
    }
    if (session.phase == LanSessionPhase.placing && session.myCommitted) {
      return Column(
        children: [
          _boardLabel(t.lanGamesYourFleet),
          _battleshipGrid(session: session, own: true, interactive: false),
          const SizedBox(height: 20),
          Text(
            t.lanGamesWaitingForOpponentShips(session.peerName),
            textAlign: TextAlign.center,
            style: TextStyle(color: context.luma.textMuted),
          ),
        ],
      );
    }
    final lastMine = session.shotsByMe.isEmpty ? null : session.shotsByMe.last;
    final lastTheirs = session.shotsAtMe.isEmpty
        ? null
        : session.shotsAtMe.last;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _boardLabel(t.lanGamesOpponentFleet),
        _battleshipGrid(
          session: session,
          own: false,
          interactive: session.isMyTurnBattleship && !session.paused,
          onTapCell: (r, c) => repo.fireBattleship(session.id, r, c),
        ),
        const SizedBox(height: 8),
        Text(
          t.lanGamesTapToShoot,
          textAlign: TextAlign.center,
          style: TextStyle(color: context.luma.textMuted, fontSize: 13),
        ),
        if (lastMine?.result == BattleshipResult.hit) ...[
          const SizedBox(height: 6),
          _shotFeedback(t.lanGamesHit),
        ],
        if (lastMine?.result == BattleshipResult.sunk) ...[
          const SizedBox(height: 6),
          _shotFeedback(t.lanGamesYouSunkShip),
        ],
        if (lastTheirs?.result == BattleshipResult.sunk) ...[
          const SizedBox(height: 6),
          _shotFeedback(t.lanGamesOpponentSunkShip(session.peerName)),
        ],
        const SizedBox(height: 20),
        _boardLabel(t.lanGamesYourFleet),
        _battleshipGrid(session: session, own: true, interactive: false),
        if (session.finished && session.peerLayout != null) ...[
          const SizedBox(height: 20),
          _boardLabel(t.lanGamesOpponentFleetRevealed),
          _revealedGrid(session),
        ],
      ],
    );
  }

  Widget _shotFeedback(String text) => Text(
    text,
    textAlign: TextAlign.center,
    style: TextStyle(color: context.luma.accent, fontWeight: FontWeight.w700),
  );

  Widget _boardLabel(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: TextStyle(
        color: context.luma.textSecondary,
        fontWeight: FontWeight.w700,
      ),
    ),
  );

  List<int> get _remainingShipLengths {
    final remaining = [...kBattleshipFleet];
    for (final ship in _placedShips) {
      remaining.remove(ship.length);
    }
    return remaining;
  }

  Widget _placementView(L t, LanGamesRepository repo, LanGameSession session) {
    final palette = context.luma;
    final remaining = _remainingShipLengths;
    if (_selectedShip >= remaining.length) _selectedShip = 0;
    final selectedLength = remaining.isEmpty
        ? null
        : remaining[_selectedShip % remaining.length];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          t.lanGamesPlaceShipsTitle,
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          t.lanGamesPlaceShipsHint,
          style: TextStyle(color: palette.textMuted, fontSize: 13),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < remaining.length; i++)
              ChoiceChip(
                label: Text(t.lanGamesShipLength(remaining[i])),
                selected: i == _selectedShip,
                onSelected: (_) => setState(() => _selectedShip = i),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            LumaGhostButton(
              label: t.lanGamesRotate,
              icon: Icons.rotate_90_degrees_cw_rounded,
              onTap: () => setState(() => _horizontal = !_horizontal),
            ),
            LumaGhostButton(
              label: t.lanGamesRandomFill,
              icon: Icons.casino_rounded,
              onTap: remaining.isEmpty ? null : _randomFill,
            ),
            LumaGhostButton(
              label: t.lanGamesClearShips,
              icon: Icons.clear_rounded,
              onTap: _placedShips.isEmpty
                  ? null
                  : () => setState(_placedShips.clear),
            ),
          ],
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = min(constraints.maxWidth, 440.0);
            final cell = width / kBattleshipBoardSize;
            return Center(
              child: SizedBox(
                width: width,
                child: Column(
                  children: [
                    for (var r = 0; r < kBattleshipBoardSize; r++)
                      Row(
                        children: [
                          for (var c = 0; c < kBattleshipBoardSize; c++)
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: selectedLength == null
                                  ? null
                                  : () => _tapPlaceCell(r, c, selectedLength),
                              child: _cellBox(
                                cell,
                                color:
                                    battleshipShipAt(_placedShips, r, c) != null
                                    ? palette.accent
                                    : palette.surfaceHover,
                                border: palette.border,
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 16),
        LumaPrimaryButton(
          label: t.lanGamesCommitLayout,
          icon: Icons.lock_rounded,
          expand: true,
          onTap: remaining.isEmpty && isValidBattleshipFleet(_placedShips)
              ? () => repo.placeAndCommitBattleship(session.id, _placedShips)
              : null,
        ),
      ],
    );
  }

  void _tapPlaceCell(int row, int column, int length) {
    setState(() {
      final covering = battleshipShipAt(_placedShips, row, column);
      if (covering != null) {
        _placedShips.remove(covering);
        return;
      }
      final ship = BattleshipShip(
        length: length,
        row: row,
        column: column,
        horizontal: _horizontal,
      );
      if (canPlaceBattleshipShip(_placedShips, ship)) {
        _placedShips.add(ship);
      }
    });
  }

  void _randomFill() {
    setState(() {
      _placedShips.clear();
      final lengths = [...kBattleshipFleet]..shuffle(_random);
      for (final length in lengths) {
        var placed = false;
        for (var attempt = 0; attempt < 200 && !placed; attempt++) {
          final ship = BattleshipShip(
            length: length,
            row: _random.nextInt(kBattleshipBoardSize),
            column: _random.nextInt(kBattleshipBoardSize),
            horizontal: _random.nextBool(),
          );
          if (canPlaceBattleshipShip(_placedShips, ship)) {
            _placedShips.add(ship);
            placed = true;
          }
        }
      }
    });
  }

  BattleshipShot? _shotAt(List<BattleshipShot> shots, int row, int column) {
    for (final s in shots) {
      if (s.row == row && s.column == column) return s;
    }
    return null;
  }

  Widget _battleshipGrid({
    required LanGameSession session,
    required bool own,
    required bool interactive,
    void Function(int row, int column)? onTapCell,
  }) {
    final palette = context.luma;
    final reported = own ? session.shotsAtMe : session.shotsByMe;
    final ships = own
        ? (session.myLayout ?? const [])
        : const <BattleshipShip>[];
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = min(constraints.maxWidth, 440.0);
        final cell = width / kBattleshipBoardSize;
        return Center(
          child: SizedBox(
            width: width,
            child: Column(
              children: [
                for (var r = 0; r < kBattleshipBoardSize; r++)
                  Row(
                    children: [
                      for (var c = 0; c < kBattleshipBoardSize; c++)
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: interactive
                              ? () => onTapCell?.call(r, c)
                              : null,
                          child: Builder(
                            builder: (context) {
                              final shot = _shotAt(reported, r, c);
                              final onShip =
                                  battleshipShipAt(ships, r, c) != null;
                              final color = switch (shot?.result) {
                                BattleshipResult.miss => palette.surfaceHover,
                                BattleshipResult.hit ||
                                BattleshipResult.sunk => palette.warning,
                                null =>
                                  onShip ? palette.accent : palette.surface,
                              };
                              return _cellBox(
                                cell,
                                color: color,
                                border: palette.border,
                                child: shot == null
                                    ? null
                                    : Icon(
                                        shot.result == BattleshipResult.miss
                                            ? Icons.circle
                                            : Icons.close_rounded,
                                        size: cell * 0.55,
                                        color:
                                            shot.result == BattleshipResult.miss
                                            ? palette.textMuted
                                            : palette.surface,
                                      ),
                              );
                            },
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _revealedGrid(LanGameSession session) {
    final palette = context.luma;
    final ships = session.peerLayout ?? const <BattleshipShip>[];
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = min(constraints.maxWidth, 440.0);
        final cell = width / kBattleshipBoardSize;
        return Center(
          child: SizedBox(
            width: width,
            child: Column(
              children: [
                for (var r = 0; r < kBattleshipBoardSize; r++)
                  Row(
                    children: [
                      for (var c = 0; c < kBattleshipBoardSize; c++)
                        _cellBox(
                          cell,
                          color: battleshipShipAt(ships, r, c) != null
                              ? palette.textMuted
                              : palette.surface,
                          border: palette.border,
                        ),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _cellBox(
    double cell, {
    required Color color,
    required Color border,
    Widget? child,
  }) => Container(
    width: cell,
    height: cell,
    decoration: BoxDecoration(
      color: color,
      border: Border.all(color: border, width: 0.7),
    ),
    child: child == null ? null : Center(child: child),
  );
}

extension<T> on Iterable<T> {
  T? get lastOrNull => isEmpty ? null : last;
}
