import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../../../../../app/widgets.dart';
import '../../../../../../l10n/app_localizations.dart';
import '../../../../../../theme/luma_theme.dart';
import '../../../_shared/windows_webview.dart';
import '../../leaderboard/vendor_logos.dart';
import '../ai_benchmark.dart';
import '../model_search_field.dart';
import '../pagoda_test_page.dart' show pagodaVendorKey, pagodaVendorName;

import 'robot_arena_server.dart';

typedef RobotPageLoader = Future<File> Function(AiBenchmark benchmark);

/// The app bar button that opens [RobotArenaPage].
class RobotArenaAction extends StatelessWidget {
  const RobotArenaAction({
    super.key,
    required this.contestants,
    required this.loadScene,
  });

  final List<AiBenchmark> contestants;
  final RobotPageLoader loadScene;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: LumaGhostButton(
        label: L.of(context).robotArenaAction,
        icon: Icons.stadium_outlined,
        onTap: contestants.length < RobotArenaPage.minRobots
            ? null
            : () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => RobotArenaPage(
                    contestants: contestants,
                    loadScene: loadScene,
                  ),
                ),
              ),
      ),
    );
  }
}

/// Pick the models whose robots should fight, then watch them do it.
class RobotArenaPage extends StatefulWidget {
  const RobotArenaPage({
    super.key,
    required this.contestants,
    required this.loadScene,
  });

  static const minRobots = 2;

  /// The most `createMatch` in `assets/robot_battles/engine/match.js` takes.
  static const maxRobots = 6;

  final List<AiBenchmark> contestants;
  final RobotPageLoader loadScene;

  @override
  State<RobotArenaPage> createState() => _RobotArenaPageState();
}

class _RobotArenaPageState extends State<RobotArenaPage> {
  final _search = TextEditingController();
  final _picked = <String>[];
  RobotArenaFloor _floor = RobotArenaFloor.flat;
  RobotArenaServer? _server;
  bool _preparing = false;
  String? _error;

  @override
  void dispose() {
    _search.dispose();
    unawaited(_server?.close());
    super.dispose();
  }

  void _toggle(AiBenchmark benchmark) {
    if (_preparing) return;
    setState(() {
      _error = null;
      if (_picked.remove(benchmark.id)) return;
      if (_picked.length < RobotArenaPage.maxRobots) _picked.add(benchmark.id);
    });
  }

  Future<void> _fight() async {
    final t = L.of(context);
    setState(() {
      _preparing = true;
      _error = null;
    });
    try {
      final robots = await Future.wait([
        for (final id in _picked)
          _loadRobot(widget.contestants.firstWhere((b) => b.id == id), t),
      ]);
      final server = await RobotArenaServer.start(robots, _floor, t);
      if (!mounted) {
        await server.close();
        return;
      }
      setState(() => _server = server);
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is StateError
              ? e.message
              : t.aiTestLoadFailedBody('$e'),
        );
      }
    } finally {
      if (mounted) setState(() => _preparing = false);
    }
  }

  Future<ArenaRobot> _loadRobot(AiBenchmark benchmark, L t) async {
    final page = await (await widget.loadScene(benchmark)).readAsString();
    return ArenaRobot.fromPage(benchmark.model, page) ??
        (throw StateError(t.robotArenaNoRobot(benchmark.model)));
  }

  void _leaveFight() {
    unawaited(_server?.close());
    setState(() => _server = null);
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final server = _server;
    return PopScope(
      canPop: server == null,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _leaveFight();
      },
      child: Scaffold(
        backgroundColor: luma.background,
        appBar: AppBar(
          backgroundColor: luma.background,
          elevation: 0,
          title: Text(t.robotArenaTitle),
        ),
        body: server == null
            ? _picker(luma, t)
            : _ArenaView(key: ValueKey(server.url), url: server.url),
      ),
    );
  }

  Widget _picker(LumaPalette luma, L t) {
    final query = _search.text.trim().toLowerCase();
    final shown = [
      for (final b in widget.contestants)
        if (query.isEmpty || b.model.toLowerCase().contains(query)) b,
    ];
    final ready = _picked.length >= RobotArenaPage.minRobots && !_preparing;
    return Column(
      children: [
        Expanded(
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.robotArenaBlurb,
                        style: TextStyle(
                          color: luma.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 16),
                      ModelSearchField(
                        controller: _search,
                        onChanged: (_) => setState(() {}),
                      ),
                    ],
                  ),
                ),
              ),
              if (shown.isEmpty)
                SliverToBoxAdapter(
                  child: LumaEmptyState(
                    icon: Icons.search_off_rounded,
                    title: t.aiTestNoMatch(_search.text.trim()),
                    subtitle: t.aiTestTrySearchShorter,
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                  sliver: SliverGrid.builder(
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 380,
                          mainAxisExtent: 64,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 10,
                        ),
                    itemCount: shown.length,
                    itemBuilder: (context, i) => _FighterTile(
                      benchmark: shown[i],
                      picked: _picked.contains(shown[i].id),
                      enabled:
                          !_preparing &&
                          (_picked.length < RobotArenaPage.maxRobots ||
                              _picked.contains(shown[i].id)),
                      onTap: () => _toggle(shown[i]),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
          decoration: BoxDecoration(
            color: luma.surface,
            border: Border(top: BorderSide(color: luma.border)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_error case final error?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    error,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontSize: 13,
                    ),
                  ),
                ),
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 16,
                  runSpacing: 10,
                  children: [
                    Text(
                      _preparing
                          ? t.robotArenaPreparing
                          : t.robotArenaPick(
                              _picked.length,
                              RobotArenaPage.maxRobots,
                            ),
                      style: TextStyle(color: luma.textPrimary, fontSize: 13),
                    ),
                    LumaSegmentedTabs(
                      tabs: [
                        t.robotArenaFloorFlat,
                        t.robotArenaFloorRamp,
                        t.robotArenaFloorPit,
                      ],
                      selectedIndex: _floor.index,
                      onSelect: (i) =>
                          setState(() => _floor = RobotArenaFloor.values[i]),
                    ),
                    FilledButton.icon(
                      onPressed: ready ? _fight : null,
                      icon: _preparing
                          ? const SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.play_arrow_rounded),
                      label: Text(t.robotArenaFight),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FighterTile extends StatelessWidget {
  const _FighterTile({
    required this.benchmark,
    required this.picked,
    required this.enabled,
    required this.onTap,
  });

  final AiBenchmark benchmark;
  final bool picked;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Semantics(
      button: true,
      selected: picked,
      enabled: enabled,
      child: Opacity(
        opacity: enabled ? 1 : 0.5,
        child: Material(
          color: picked ? luma.accent.withValues(alpha: 0.16) : luma.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: picked ? luma.accent : luma.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: enabled ? onTap : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  VendorLogo(
                    vendor:
                        pagodaVendorKey(
                          benchmark.model,
                          vendor: benchmark.vendor,
                        ) ??
                        '',
                    vendorName: pagodaVendorName(
                      benchmark.model,
                      vendor: benchmark.vendor,
                    ),
                    size: 30,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      benchmark.model,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    picked
                        ? Icons.check_circle_rounded
                        : Icons.add_circle_outline_rounded,
                    size: 20,
                    color: picked ? luma.accent : luma.textMuted,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ArenaView extends StatelessWidget {
  const _ArenaView({super.key, required this.url});

  final Uri url;

  @override
  Widget build(BuildContext context) {
    if (defaultTargetPlatform == TargetPlatform.windows) {
      return WindowsWebview(fileUrl: url.toString());
    }
    return InAppWebView(
      initialUrlRequest: URLRequest(url: WebUri(url.toString())),
      initialSettings: InAppWebViewSettings(
        useShouldOverrideUrlLoading: true,
        supportMultipleWindows: false,
        supportZoom: false,
        allowFileAccess: false,
        allowContentAccess: false,
      ),
      gestureRecognizers: {
        Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
      },
      shouldOverrideUrlLoading: (_, action) async =>
          action.request.url?.toString() == url.toString()
          ? NavigationActionPolicy.ALLOW
          : NavigationActionPolicy.CANCEL,
    );
  }
}
