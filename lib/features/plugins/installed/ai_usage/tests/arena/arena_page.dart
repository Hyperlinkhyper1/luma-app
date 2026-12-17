import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../../../app/widgets.dart';
import '../../../../../../l10n/app_localizations.dart';
import '../../../../../../theme/luma_theme.dart';
import '../../leaderboard/vendor_logos.dart';
import '../ai_benchmark.dart';
import '../benchmark_webview.dart';
import '../pagoda_test_page.dart' show pagodaVendorKey, pagodaVendorName;
import '../ai_benchmark_api.dart'
    show
        ArenaReportDuplicateException,
        ArenaSceneHiddenException,
        ArenaVoteLimitException;
import '../ai_benchmark_scope.dart';
import 'arena_leaderboard.dart';
import 'arena_source.dart';
import 'arena_votes.dart';

/// Where one contestant's scene comes from: a downloaded file or a bundled
/// asset, the two sources [BenchmarkWebview] can open.
@immutable
class ArenaScene {
  const ArenaScene.file(String this.path, {this.workshopGun})
    : assetPath = null;
  const ArenaScene.asset(String this.assetPath)
    : path = null,
      workshopGun = null;

  final String? path;
  final String? assetPath;

  /// The Weapon Skin test kind whose Workshop gun the scene is shown on.
  final String? workshopGun;
}

typedef ArenaSceneLoader = Future<ArenaScene> Function(AiBenchmark benchmark);

/// The app-bar button every model test shows: opens [BenchmarkArenaPage]
/// for that test's contestants.
class ArenaVoteAction extends StatelessWidget {
  const ArenaVoteAction({
    super.key,
    required this.kind,
    required this.title,
    required this.contestants,
    required this.loadScene,
  });

  final String kind;
  final String title;
  final List<AiBenchmark> contestants;
  final ArenaSceneLoader loadScene;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: LumaGhostButton(
        label: t.aiArenaVoteAction,
        icon: Icons.how_to_vote_rounded,
        // On a phone the arena turns the screen sideways, so it goes over
        // the shell's bottom bar instead of sharing the short side with it.
        onTap: () =>
            Navigator.of(context, rootNavigator: context.isPhoneForm).push(
              MaterialPageRoute<void>(
                builder: (_) => BenchmarkArenaPage(
                  kind: kind,
                  title: title,
                  contestants: contestants,
                  loadScene: loadScene,
                ),
              ),
            ),
      ),
    );
  }
}

/// Blind head-to-head voting for one test: two contestants' scenes side by
/// side, the voter picks the better one, and once enough votes are in the
/// Leaderboard tab ranks every model on an arena-style index.
class BenchmarkArenaPage extends StatefulWidget {
  const BenchmarkArenaPage({
    super.key,
    required this.kind,
    required this.title,
    required this.contestants,
    required this.loadScene,
    this.source,
    this.random,
  });

  final String kind;
  final String title;
  final List<AiBenchmark> contestants;
  final ArenaSceneLoader loadScene;

  /// Where votes go. Defaults to the shared server board when this device
  /// holds an approved account, and to this device alone otherwise.
  final ArenaVoteSource? source;
  final math.Random? random;

  @override
  State<BenchmarkArenaPage> createState() => _BenchmarkArenaPageState();
}

class _BenchmarkArenaPageState extends State<BenchmarkArenaPage> {
  late final math.Random _rng = widget.random ?? math.Random();
  final Map<String, Future<ArenaScene>> _scenes = {};
  late ArenaVoteSource _source;
  bool _started = false;

  ArenaBoard _board = ArenaBoard.empty;
  int _boardVersion = 0;
  bool _loaded = false;
  String? _loadError;
  int _tab = 0;
  (String, String)? _pair;
  ArenaOutcome? _voted;
  int _round = 0;

  /// The pair after this one, picked when this one is shown so its scenes
  /// download while the voter is still judging.
  (String, String)? _upcoming;

  /// Pairs shown before the current one, oldest first, so the random pick
  /// doesn't bring one straight back after a skip.
  final ListQueue<(String, String)> _recent = ListQueue();
  final _keysFocus = FocusNode(debugLabel: 'arena keys', skipTraversal: true);
  static const _recentLimit = 6;

  /// Scenes reported from this screen; they leave this voter's rotation
  /// right away instead of waiting for the next board from the server.
  final Set<String> _reportedHere = {};
  bool _reporting = false;

  int _countedVotes = 0;
  int _myVotes = 0;

  Future<ArenaRanking>? _ranking;
  int _rankedVersion = -1;

  late final Map<String, AiBenchmark> _byId = {
    for (final b in widget.contestants) b.id: b,
  };

  /// Contestants on the leaderboard: everyone but the scenes the luma team
  /// took out of the arena.
  List<String> get _rankedIds => [
    for (final id in _byId.keys)
      if (!_board.hidden.contains(id)) id,
  ];

  /// Contestants this voter can be shown: also leaves out the scenes they
  /// have reported.
  List<String> get _showableIds => [
    for (final id in _rankedIds)
      if (!_board.reported.contains(id) && !_reportedHere.contains(id)) id,
  ];

  bool _counts(ArenaVote v) =>
      _byId.containsKey(v.left) &&
      _byId.containsKey(v.right) &&
      !_board.hidden.contains(v.left) &&
      !_board.hidden.contains(v.right);

  int get _needed => arenaVotesNeeded(_rankedIds.length);

  bool get _unlocked => _countedVotes >= _needed;

  /// Whether this page locked a phone to landscape, so [dispose] knows to
  /// hand the orientation and system bars back.
  bool _rotated = false;

  bool get _mobile {
    final platform = Theme.of(context).platform;
    return platform == TargetPlatform.android || platform == TargetPlatform.iOS;
  }

  /// A phone held sideways: two big scenes next to each other and the vote
  /// buttons stacked in a column on the right.
  bool _landscapePhone(BuildContext context) =>
      _mobile &&
      context.isPhoneForm &&
      MediaQuery.orientationOf(context) == Orientation.landscape;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    HardwareKeyboard.instance.addHandler(_onHardwareKey);
    if (_mobile && context.isPhoneForm) {
      _rotated = true;
      SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    }
    _source = widget.source ?? _defaultSource();
    _load(first: true);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onHardwareKey);
    _keysFocus.dispose();
    if (_rotated) {
      SystemChrome.setPreferredOrientations(DeviceOrientation.values);
      SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.manual,
        overlays: SystemUiOverlay.values,
      );
    }
    super.dispose();
  }

  ArenaVoteSource _defaultSource() {
    final repo = AiBenchmarkScope.of(context);
    return repo.canRefresh
        ? ServerArenaVoteSource(repo)
        : LocalArenaVoteSource();
  }

  /// Swaps in [board] and recounts once, rather than on every build: the
  /// shared board holds one entry per vote cast by anyone.
  void _setBoard(ArenaBoard board) {
    _board = board;
    _boardVersion++;
    _countedVotes = board.all.where(_counts).length;
    _myVotes = board.mine.where(_counts).length;
  }

  Future<void> _load({bool first = false}) async {
    try {
      final board = await _source.load(widget.kind);
      if (!mounted) return;
      setState(() {
        _setBoard(board);
        _loaded = true;
        _loadError = null;
        if (first && _unlocked) _tab = 1;
      });
      final pair = _pair;
      if (first || pair == null || (_voted == null && !_canShow(pair))) {
        _nextPair();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loaded = true;
        if (first || _board.all.isEmpty) _loadError = '$e';
      });
    }
  }

  Future<ArenaScene> _scene(String id) => _scenes.putIfAbsent(id, () {
    final future = widget.loadScene(_byId[id]!);
    future.then((_) {}, onError: (Object _) => _scenes.remove(id));
    return future;
  });

  void _prefetch((String, String)? pair) {
    if (pair == null) return;
    unawaited(_scene(pair.$1).then((_) {}, onError: (_) {}));
    unawaited(_scene(pair.$2).then((_) {}, onError: (_) {}));
  }

  List<String>? _pickOrder;
  int _pickOrderVersion = -1;

  /// The shared ranking, best first, that half of the picks pair close
  /// rivals on; null until any vote counted. A single fit with no
  /// bootstrap, so it is cheap enough to redo per board.
  List<String>? _rankOrder() {
    if (_pickOrderVersion != _boardVersion) {
      _pickOrderVersion = _boardVersion;
      final ranking = rankArena(_rankedIds, _board.all, bootstrap: 0);
      _pickOrder = ranking.votes == 0
          ? null
          : [for (final s in ranking.standings) s.id];
    }
    return _pickOrder;
  }

  (String, String)? _pick({(String, String)? avoid}) => nextArenaPair(
    _showableIds,
    _board.mine,
    _rng,
    avoid: avoid,
    recent: _recent,
    maxPerPair: _board.maxPerPair,
    ranking: _rankOrder(),
  );

  static bool _samePair((String, String)? a, (String, String)? b) =>
      a != null &&
      b != null &&
      ((a.$1 == b.$1 && a.$2 == b.$2) || (a.$1 == b.$2 && a.$2 == b.$1));

  /// Whether [pair] may still be shown: both scenes are in this voter's
  /// rotation and the pair is under the server's per-pair cap.
  bool _canShow((String, String) pair) {
    final showable = _showableIds.toSet();
    if (!showable.contains(pair.$1) || !showable.contains(pair.$2)) {
      return false;
    }
    final cap = _board.maxPerPair;
    if (cap == null) return true;
    final judged = _board.mine
        .where((v) => _samePair((v.left, v.right), pair))
        .length;
    return judged < cap;
  }

  void _nextPair() {
    final current = _pair;
    if (current != null) {
      _recent.addLast(current);
      while (_recent.length > _recentLimit) {
        _recent.removeFirst();
      }
    }
    var pair = _upcoming;
    if (pair == null || _samePair(pair, current) || !_canShow(pair)) {
      pair = _pick(avoid: current);
    }
    final upcoming = pair == null ? null : _pick(avoid: pair);
    setState(() {
      _pair = pair;
      _upcoming = upcoming;
      _voted = null;
      _round++;
    });
    _prefetch(pair);
    _prefetch(upcoming);
  }

  void _toast(String message, {SnackBarAction? action}) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message), action: action));
  }

  void _vote(ArenaOutcome outcome) {
    final pair = _pair;
    if (pair == null || _voted != null) return;
    final t = L.of(context);
    final before = _board;
    final wasUnlocked = _unlocked;
    final vote = ArenaVote(
      left: pair.$1,
      right: pair.$2,
      outcome: outcome,
      at: DateTime.now(),
    );
    setState(() {
      _setBoard(_board.withVote(vote));
      _voted = outcome;
    });
    if (!wasUnlocked && _unlocked) {
      _toast(
        t.aiArenaUnlocked,
        action: SnackBarAction(
          label: t.aiArenaView,
          onPressed: () {
            if (mounted) _selectTab(1);
          },
        ),
      );
    }
    _source
        .vote(widget.kind, vote)
        .then(
          (board) {
            if (mounted) setState(() => _setBoard(board));
          },
          onError: (Object error) {
            if (!mounted) return;
            setState(() {
              _setBoard(before);
              if (_pair == pair) _voted = null;
            });
            _toast(switch (error) {
              ArenaVoteLimitException() => t.aiArenaPairLimit,
              ArenaSceneHiddenException() => t.aiArenaSceneHidden,
              _ => t.aiArenaVoteFailed('$error'),
            });
            if (error is ArenaSceneHiddenException) {
              _upcoming = null;
              unawaited(_load());
            } else if (error is ArenaVoteLimitException && _pair == pair) {
              _nextPair();
            }
          },
        );
  }

  Future<void> _report(String id, String label) async {
    if (_reporting || _reportedHere.contains(id)) return;
    final t = L.of(context);
    if (!_source.shared) {
      _toast(t.aiArenaReportNeedsAccount);
      return;
    }
    setState(() => _reporting = true);
    try {
      final draft = await showDialog<_ReportDraft>(
        context: context,
        builder: (_) => _ReportDialog(label: label),
      );
      if (draft == null || !mounted) return;
      await _source.report(
        widget.kind,
        contestant: id,
        model: _byId[id]!.model,
        reason: draft.reason,
        note: draft.note,
      );
      if (!mounted) return;
      _toast(t.aiArenaReportSent);
    } on ArenaReportDuplicateException {
      if (!mounted) return;
      _toast(t.aiArenaReportDuplicate);
    } on ArenaReportUnavailableException {
      if (mounted) _toast(t.aiArenaReportNeedsAccount);
      return;
    } catch (e) {
      if (mounted) _toast(t.aiArenaReportFailed('$e'));
      return;
    } finally {
      if (mounted) setState(() => _reporting = false);
    }
    setState(() => _reportedHere.add(id));
    final pair = _pair;
    if (pair != null && _voted == null && (pair.$1 == id || pair.$2 == id)) {
      _nextPair();
    }
  }

  Future<void> _undo() async {
    final t = L.of(context);
    final last = _board.mine.isEmpty ? null : _board.mine.last;
    try {
      final board = await _source.undo(widget.kind);
      if (!mounted) return;
      setState(() {
        _setBoard(board);
        final pair = _pair;
        if (pair != null &&
            _voted != null &&
            last != null &&
            last.left == pair.$1 &&
            last.right == pair.$2) {
          _voted = null;
        }
      });
    } catch (e) {
      if (mounted) _toast(t.aiArenaVoteFailed('$e'));
    }
  }

  Future<void> _reset() async {
    final t = L.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.aiArenaResetTitle(widget.title)),
        content: Text(
          _source.shared ? t.aiArenaResetBodyShared : t.aiArenaResetBody,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(t.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(t.aiArenaReset),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final board = await _source.reset(widget.kind);
      if (!mounted) return;
      setState(() {
        _setBoard(board);
        if (!_unlocked) _tab = 0;
      });
      _nextPair();
    } catch (e) {
      if (mounted) _toast(t.aiArenaVoteFailed('$e'));
    }
  }

  void _selectTab(int tab) {
    setState(() => _tab = tab);
    if (tab == 1 && _source.shared) _load();
  }

  Future<ArenaRanking> _currentRanking() {
    if (_ranking == null || _rankedVersion != _boardVersion) {
      _rankedVersion = _boardVersion;
      _ranking = compute(
        rankArenaRequest,
        ArenaRankingRequest(_rankedIds, List.of(_board.all)),
      );
    }
    return _ranking!;
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final hasMine = _board.mine.isNotEmpty;
    final landscape = _landscapePhone(context);
    final tabs = LumaSegmentedTabs(
      tabs: [t.aiArenaTabVote, t.aiArenaTabLeaderboard],
      selectedIndex: _tab,
      onSelect: _selectTab,
    );
    final progress = _ProgressPill(
      done: _countedVotes,
      needed: _needed,
      unlocked: _unlocked,
      mine: _source.shared ? _myVotes : null,
    );
    final showHeader = _loaded && _loadError == null;
    final page = Scaffold(
      backgroundColor: luma.background,
      appBar: AppBar(
        backgroundColor: luma.background,
        elevation: 0,
        toolbarHeight: landscape ? 50 : null,
        titleSpacing: landscape ? 0 : null,
        // Sideways the screen is short, so the tabs and the vote count move
        // up into the bar instead of taking a row of their own.
        title: landscape && showHeader
            ? Row(
                children: [
                  Flexible(
                    child: Text(
                      t.aiArenaTitle(widget.title),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16),
                    ),
                  ),
                  const SizedBox(width: 16),
                  tabs,
                  const SizedBox(width: 16),
                  Flexible(child: progress),
                ],
              )
            : Text(t.aiArenaTitle(widget.title)),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (value) => switch (value) {
              'undo' => _undo(),
              'reset' => _reset(),
              _ => null,
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'undo',
                enabled: hasMine,
                child: Text(t.aiArenaUndo),
              ),
              PopupMenuItem(
                value: 'reset',
                enabled: hasMine,
                child: Text(t.aiArenaReset),
              ),
            ],
          ),
        ],
      ),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
          ? Padding(
              padding: const EdgeInsets.all(24),
              child: LumaEmptyState(
                icon: Icons.cloud_off_rounded,
                title: t.aiArenaLoadFailed,
                subtitle: _loadError,
                action: LumaGhostButton(
                  label: t.commonRetry,
                  icon: Icons.refresh_rounded,
                  onTap: () {
                    setState(() => _loaded = false);
                    _load(first: true);
                  },
                ),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!landscape)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 16,
                      runSpacing: 8,
                      children: [tabs, progress],
                    ),
                  ),
                if (!_source.shared)
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      landscape ? 12 : 20,
                      0,
                      landscape ? 12 : 20,
                      landscape ? 6 : 12,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.cloud_off_rounded,
                          size: 16,
                          color: luma.textMuted,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            t.aiArenaLocalOnly,
                            style: TextStyle(
                              color: luma.textMuted,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: _tab == 0
                      ? _voteView(context)
                      : _leaderboardView(context),
                ),
              ],
            ),
    );
    return Focus(
      focusNode: _keysFocus,
      onKeyEvent: _swallowShortcutKey,
      child: page,
    );
  }

  Widget _voteView(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final pair = _pair;
    if (pair == null) {
      final needTwo = _showableIds.length < 2;
      return Padding(
        padding: const EdgeInsets.all(24),
        child: LumaEmptyState(
          icon: needTwo ? Icons.how_to_vote_outlined : Icons.task_alt_rounded,
          title: needTwo ? t.aiArenaNeedTwo : t.aiArenaAllJudgedTitle,
          subtitle: needTwo ? null : t.aiArenaAllJudgedBody,
          action: needTwo
              ? null
              : LumaPrimaryButton(
                  label: t.aiArenaTabLeaderboard,
                  icon: Icons.leaderboard_rounded,
                  onTap: () => _selectTab(1),
                ),
        ),
      );
    }
    if (!BenchmarkWebview.supported) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: LumaEmptyState(
          icon: Icons.computer_rounded,
          title: t.aiTestNotAvailablePlatform,
          subtitle: t.aiTestScenePlatformBody(widget.title),
        ),
      );
    }
    final landscape = _landscapePhone(context);
    final phone = context.isPhoneWidth && !landscape;
    final voted = _voted;
    final labels = [t.aiArenaModelA, t.aiArenaModelB];
    final sides = [
      for (final (index, id) in [pair.$1, pair.$2].indexed)
        Expanded(
          child: _ArenaSide(
            key: ValueKey('$_round-$index'),
            label: labels[index],
            benchmark: _byId[id]!,
            loadScene: () => _scene(id),
            onKey: _onSceneKey,
            onReport: _reporting || _reportedHere.contains(id)
                ? null
                : () => _report(
                    id,
                    voted == null ? labels[index] : _byId[id]!.model,
                  ),
            revealed: voted != null,
            won: switch (voted) {
              null => null,
              ArenaOutcome.tie => null,
              ArenaOutcome.left => index == 0,
              ArenaOutcome.right => index == 1,
            },
            tie: voted == ArenaOutcome.tie,
            compact: landscape,
          ),
        ),
    ];
    final Widget body = landscape
        ? Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                sides[0],
                const SizedBox(width: 10),
                sides[1],
                const SizedBox(width: 10),
                SizedBox(width: 156, child: _voteColumn(context)),
              ],
            ),
          )
        : Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  t.aiArenaBlindHint,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: luma.textSecondary, fontSize: 13),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: Flex(
                    direction: phone ? Axis.vertical : Axis.horizontal,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      sides[0],
                      const SizedBox.square(dimension: 14),
                      sides[1],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _voteBar(context),
              ],
            ),
          );
    return body;
  }

  /// The vote shortcuts. Heard through [HardwareKeyboard] rather than a
  /// focused [CallbackShortcuts], which went deaf whenever Flutter focus
  /// moved elsewhere (the tabs, the menu, a closed dialog); presses made
  /// while a scene holds the keyboard arrive through [_onSceneKey].
  ///
  /// Every [HardwareKeyboard] handler runs, whatever the others return, and
  /// before the focused widget hears the key; so this only acts on it, and
  /// [_swallowShortcutKey] keeps it from that widget. Focus is first pulled
  /// into the page: left anywhere else, the arrows walked it through the
  /// shell's rail and tab strip, and the next Enter pressed whatever it
  /// landed on, closing the arena.
  bool _onHardwareKey(KeyEvent event) {
    if (event is KeyUpEvent) return false;
    final key = _shortcutKey(event);
    if (key == null || !_shortcutsLive) return false;
    if (!_keysFocus.hasFocus) {
      _keysFocus.requestFocus();
      FocusManager.instance.applyFocusChangesIfNeeded();
    }
    return event is KeyDownEvent && _shortcut(key);
  }

  /// Keeps the vote keys from the focused widget: without it Enter before a
  /// vote opened the ⋮ menu, or pressed whichever button was clicked last.
  KeyEventResult _swallowShortcutKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    return _shortcutKey(event) != null && _shortcutsLive
        ? KeyEventResult.handled
        : KeyEventResult.ignored;
  }

  String? _shortcutKey(KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isShiftPressed ||
        keyboard.isControlPressed ||
        keyboard.isAltPressed ||
        keyboard.isMetaPressed) {
      return null;
    }
    final key = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowLeft => 'ArrowLeft',
      LogicalKeyboardKey.arrowRight => 'ArrowRight',
      LogicalKeyboardKey.arrowDown => 'ArrowDown',
      LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter => 'Enter',
      _ => null,
    };
    if (key == null) return null;
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused != null &&
        focused.findAncestorWidgetOfExactType<EditableText>() != null) {
      return null;
    }
    return key;
  }

  bool get _shortcutsLive {
    if (!mounted || !_loaded || _loadError != null || _tab != 0) return false;
    if (_pair == null || !BenchmarkWebview.supported) return false;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return false;
    return TickerMode.valuesOf(context).enabled;
  }

  void _onSceneKey(String key) => _shortcut(key);

  bool _shortcut(String key) {
    if (!_shortcutsLive) return false;
    switch (key) {
      case 'ArrowLeft':
        _vote(ArenaOutcome.left);
      case 'ArrowRight':
        _vote(ArenaOutcome.right);
      case 'ArrowDown':
        _vote(ArenaOutcome.tie);
      case 'Enter':
        if (_voted != null) _nextPair();
      default:
        return false;
    }
    return true;
  }

  /// The vote buttons for a phone held sideways: stacked on top of each
  /// other beside the scenes, centred in the height the scenes take. The
  /// blind hint sits above them, since there's no room over the scenes.
  Widget _voteColumn(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    const gap = SizedBox(height: 8);
    final buttons = _voted != null
        ? [
            LumaPrimaryButton(
              label: t.aiArenaNextPair,
              icon: Icons.arrow_forward_rounded,
              expand: true,
              onTap: _nextPair,
            ),
            gap,
            LumaGhostButton(
              label: t.aiArenaUndo,
              icon: Icons.undo_rounded,
              expand: true,
              onTap: _undo,
            ),
          ]
        : [
            LumaPrimaryButton(
              label: t.aiArenaLeftBetter,
              icon: Icons.arrow_back_rounded,
              expand: true,
              onTap: () => _vote(ArenaOutcome.left),
            ),
            gap,
            LumaPrimaryButton(
              label: t.aiArenaRightBetter,
              icon: Icons.arrow_forward_rounded,
              expand: true,
              onTap: () => _vote(ArenaOutcome.right),
            ),
            gap,
            LumaGhostButton(
              label: t.aiArenaTie,
              icon: Icons.drag_handle_rounded,
              expand: true,
              onTap: () => _vote(ArenaOutcome.tie),
            ),
            gap,
            LumaGhostButton(
              label: t.aiArenaSkip,
              icon: Icons.skip_next_rounded,
              expand: true,
              onTap: _nextPair,
            ),
          ];
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                t.aiArenaBlindHint,
                textAlign: TextAlign.center,
                style: TextStyle(color: luma.textSecondary, fontSize: 11.5),
              ),
              const SizedBox(height: 12),
              ...buttons,
            ],
          ),
        ),
      ),
    );
  }

  /// The buttons under the scenes, on a single row. Luma's buttons fill the
  /// width they are given, so in a [Wrap] each took a row of its own and the
  /// bar ate a quarter of the screen the scenes needed.
  ///
  /// Both states keep the same height, shortcut line included, so voting
  /// never resizes the scenes above.
  Widget _voteBar(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final phone = context.isPhoneWidth;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _voteButtons(context),
        if (!phone) ...[
          const SizedBox(height: 6),
          Text(
            t.aiArenaShortcuts,
            style: TextStyle(color: luma.textMuted, fontSize: 11.5),
          ),
        ],
      ],
    );
  }

  Widget _voteButtons(BuildContext context) {
    final t = L.of(context);
    final phone = context.isPhoneWidth;
    Widget cell(int flex, Widget child) => Expanded(flex: flex, child: child);
    const gap = SizedBox(width: 10);
    if (_voted != null) {
      return Row(
        children: [
          const Spacer(),
          cell(
            2,
            LumaGhostButton(
              label: t.aiArenaUndo,
              icon: Icons.undo_rounded,
              onTap: _undo,
            ),
          ),
          gap,
          cell(
            3,
            LumaPrimaryButton(
              label: t.aiArenaNextPair,
              icon: Icons.arrow_forward_rounded,
              onTap: _nextPair,
            ),
          ),
          const Spacer(),
        ],
      );
    }
    return Row(
      children: [
        cell(
          3,
          LumaPrimaryButton(
            label: t.aiArenaLeftBetter,
            icon: phone ? Icons.arrow_upward_rounded : Icons.arrow_back_rounded,
            onTap: () => _vote(ArenaOutcome.left),
          ),
        ),
        gap,
        cell(
          2,
          LumaGhostButton(
            label: t.aiArenaTie,
            icon: Icons.drag_handle_rounded,
            onTap: () => _vote(ArenaOutcome.tie),
          ),
        ),
        gap,
        cell(
          3,
          LumaPrimaryButton(
            label: t.aiArenaRightBetter,
            icon: phone
                ? Icons.arrow_downward_rounded
                : Icons.arrow_forward_rounded,
            onTap: () => _vote(ArenaOutcome.right),
          ),
        ),
        gap,
        cell(
          2,
          LumaGhostButton(
            label: t.aiArenaSkip,
            icon: Icons.skip_next_rounded,
            onTap: _nextPair,
          ),
        ),
      ],
    );
  }

  Widget _leaderboardView(BuildContext context) {
    final t = L.of(context);
    if (!_unlocked) {
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        child: _LockedLeaderboard(
          done: _countedVotes,
          needed: _needed,
          onVote: () => _selectTab(0),
        ),
      );
    }
    return FutureBuilder<ArenaRanking>(
      future: _currentRanking(),
      builder: (context, snapshot) {
        final ranking = snapshot.data;
        if (ranking == null) {
          if (snapshot.hasError) {
            return LumaEmptyState(
              icon: Icons.error_outline_rounded,
              title: t.commonError,
              subtitle: t.commonErrorDetail('${snapshot.error}'),
            );
          }
          return const Center(child: CircularProgressIndicator());
        }
        return ArenaLeaderboard(ranking: ranking, contestants: _byId);
      },
    );
  }
}

class _ProgressPill extends StatelessWidget {
  const _ProgressPill({
    required this.done,
    required this.needed,
    required this.unlocked,
    this.mine,
  });

  final int done;
  final int needed;
  final bool unlocked;

  /// This account's share of [done] on the shared board; null when votes
  /// stay on this device and every one is theirs.
  final int? mine;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final count = unlocked
        ? t.aiArenaVoteCount(done)
        : t.aiArenaProgress(done, needed);
    final label = mine == null ? count : '$count · ${t.aiArenaYours(mine!)}';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!unlocked) ...[
          SizedBox(
            width: 120,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: needed == 0 ? 0 : (done / needed).clamp(0.0, 1.0),
                minHeight: 6,
                backgroundColor: luma.border,
                valueColor: AlwaysStoppedAnimation<Color>(luma.accent),
              ),
            ),
          ),
          const SizedBox(width: 10),
        ] else ...[
          Icon(Icons.leaderboard_rounded, size: 16, color: luma.accent),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: luma.textSecondary,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

/// One half of the head-to-head: a header that stays anonymous until the
/// vote, and the contestant's scene below it.
class _ArenaSide extends StatefulWidget {
  const _ArenaSide({
    super.key,
    required this.label,
    required this.benchmark,
    required this.loadScene,
    required this.onReport,
    this.onKey,
    required this.revealed,
    required this.won,
    required this.tie,
    this.compact = false,
  });

  final String label;
  final AiBenchmark benchmark;
  final Future<ArenaScene> Function() loadScene;
  final VoidCallback? onReport;

  /// An arrow or Enter pressed while this scene had the keyboard.
  final ValueChanged<String>? onKey;
  final bool revealed;
  final bool? won;
  final bool tie;

  /// A phone held sideways: a slimmer header and an icon-only report
  /// button, so the scene keeps as much of the short side as it can.
  final bool compact;

  @override
  State<_ArenaSide> createState() => _ArenaSideState();
}

class _ArenaSideState extends State<_ArenaSide> {
  bool _loading = true;
  int _attempt = 0;
  late Future<ArenaScene> _scene = widget.loadScene();

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final b = widget.benchmark;
    final won = widget.won == true;
    // The winner's thicker ring is painted over the card rather than as a
    // wider border, so the scene inside keeps its exact size after a vote.
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      decoration: BoxDecoration(
        color: luma.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: luma.border),
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: won ? luma.accent : Colors.transparent,
          width: 2,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: widget.compact ? 38 : 46,
            padding: EdgeInsets.only(left: widget.compact ? 10 : 14, right: 6),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: luma.border)),
            ),
            child: Row(
              children: [
                if (widget.revealed) ...[
                  VendorLogo(
                    vendor: pagodaVendorKey(b.model, vendor: b.vendor) ?? '',
                    vendorName: pagodaVendorName(b.model, vendor: b.vendor),
                    size: 24,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      b.model,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (won || widget.tie) ...[
                    _Badge(
                      label: won ? t.aiArenaWinner : t.aiArenaTie,
                      strong: won,
                    ),
                    const SizedBox(width: 4),
                  ],
                ] else ...[
                  Icon(
                    Icons.visibility_off_rounded,
                    size: 16,
                    color: luma.textMuted,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.label,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
                if (widget.compact)
                  IconButton(
                    icon: const Icon(Icons.outlined_flag_rounded, size: 18),
                    tooltip: t.aiArenaReport,
                    visualDensity: VisualDensity.compact,
                    color: luma.accent,
                    onPressed: widget.onReport,
                  )
                else
                  TextButton.icon(
                    icon: const Icon(Icons.outlined_flag_rounded, size: 18),
                    label: Text(t.aiArenaReport),
                    onPressed: widget.onReport,
                  ),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<ArenaScene>(
              key: ValueKey(_attempt),
              future: _scene,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return Center(
                    child: CircularProgressIndicator(
                      valueColor: AlwaysStoppedAnimation<Color>(luma.accent),
                    ),
                  );
                }
                final scene = snapshot.data;
                if (snapshot.hasError || scene == null) {
                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: LumaEmptyState(
                      icon: Icons.cloud_off_rounded,
                      title: t.aiTestDownloadFailed,
                      subtitle: snapshot.error == null
                          ? null
                          : '${snapshot.error}',
                      action: LumaGhostButton(
                        label: t.commonRetry,
                        icon: Icons.refresh_rounded,
                        onTap: () => setState(() {
                          _attempt++;
                          _scene = widget.loadScene();
                        }),
                      ),
                    ),
                  );
                }
                return Stack(
                  children: [
                    Positioned.fill(
                      child: BenchmarkWebview(
                        key: ValueKey(scene.path ?? scene.assetPath),
                        path: scene.path,
                        assetPath: scene.assetPath,
                        workshopGun: scene.workshopGun,
                        // A website is its text and buttons: with a canvas
                        // as its backdrop, all of them would be hidden.
                        hideOverlays: !b.kind.startsWith('website_'),
                        onKey: widget.onKey,
                        onLoaded: () {
                          if (mounted) setState(() => _loading = false);
                        },
                      ),
                    ),
                    if (_loading)
                      Center(
                        child: CircularProgressIndicator(
                          valueColor: AlwaysStoppedAnimation<Color>(
                            luma.accent,
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label, required this.strong});

  final String label;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: strong ? luma.accent : luma.accentSubtle,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: strong ? luma.onAccent : luma.textPrimary,
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _LockedLeaderboard extends StatelessWidget {
  const _LockedLeaderboard({
    required this.done,
    required this.needed,
    required this.onVote,
  });

  final int done;
  final int needed;
  final VoidCallback onVote;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final left = math.max(0, needed - done);
    return LumaCard(
      child: Column(
        children: [
          const SizedBox(height: 12),
          SizedBox(
            width: 96,
            height: 96,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CircularProgressIndicator(
                  value: needed == 0 ? 0 : (done / needed).clamp(0.0, 1.0),
                  strokeWidth: 7,
                  backgroundColor: luma.border,
                  valueColor: AlwaysStoppedAnimation<Color>(luma.accent),
                ),
                Center(
                  child: Icon(
                    Icons.lock_outline_rounded,
                    size: 32,
                    color: luma.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text(
            t.aiArenaLockedTitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: luma.textPrimary,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            t.aiArenaLockedBody(needed, left),
            textAlign: TextAlign.center,
            style: TextStyle(color: luma.textSecondary, fontSize: 13),
          ),
          const SizedBox(height: 18),
          LumaPrimaryButton(
            label: t.aiArenaKeepVoting,
            icon: Icons.how_to_vote_rounded,
            onTap: onVote,
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}

/// What the voter filled in on the report dialog.
@immutable
class _ReportDraft {
  const _ReportDraft(this.reason, this.note);

  final ArenaReportReason reason;
  final String note;
}

/// Asks why a scene is being reported, using the current arena label.
class _ReportDialog extends StatefulWidget {
  const _ReportDialog({required this.label});

  final String label;

  @override
  State<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<_ReportDialog> {
  ArenaReportReason? _reason;
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final reason = _reason;
    String label(ArenaReportReason r) => switch (r) {
      ArenaReportReason.broken => t.aiArenaReportReasonBroken,
      ArenaReportReason.blank => t.aiArenaReportReasonBlank,
      ArenaReportReason.offensive => t.aiArenaReportReasonOffensive,
      ArenaReportReason.offPrompt => t.aiArenaReportReasonOffPrompt,
      ArenaReportReason.other => t.aiArenaReportReasonOther,
    };
    return AlertDialog(
      title: Text(t.aiArenaReportTitle),
      scrollable: true,
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.label, style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            Text(
              t.aiArenaReportBody,
              style: TextStyle(color: luma.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final r in ArenaReportReason.values)
                  ChoiceChip(
                    label: Text(label(r)),
                    selected: r == reason,
                    onSelected: (_) => setState(() => _reason = r),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _note,
              maxLength: 500,
              minLines: 2,
              maxLines: 4,
              decoration: InputDecoration(hintText: t.aiArenaReportNoteHint),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(t.commonCancel),
        ),
        FilledButton(
          onPressed: reason == null
              ? null
              : () => Navigator.of(
                  context,
                ).pop(_ReportDraft(reason, _note.text.trim())),
          child: Text(t.aiArenaReportSend),
        ),
      ],
    );
  }
}
