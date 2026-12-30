import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../../../../../app/widgets.dart';
import '../../../../../../l10n/app_localizations.dart';
import '../../../../../../theme/luma_theme.dart';
import '../../../_shared/windows_webview.dart';
import '../../leaderboard/vendor_logos.dart';
import '../ai_benchmark.dart';
import '../pagoda_test_page.dart' show pagodaVendorKey, pagodaVendorName;
import 'airline_match_server.dart';

typedef AirlinePageLoader = Future<File> Function(AiBenchmark benchmark);

/// The app bar button that opens [AirlineMatchPage].
class AirlineMatchAction extends StatelessWidget {
  const AirlineMatchAction({
    super.key,
    required this.contestants,
    required this.loadScene,
  });

  final List<AiBenchmark> contestants;
  final AirlinePageLoader loadScene;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 12),
    child: LumaGhostButton(
      label: L.of(context).airlineMatchAction,
      icon: Icons.flight_takeoff_rounded,
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              AirlineMatchPage(contestants: contestants, loadScene: loadScene),
        ),
      ),
    ),
  );
}

/// Pick four algorithms, the rules and the luck, then watch the match.
class AirlineMatchPage extends StatefulWidget {
  const AirlineMatchPage({
    super.key,
    required this.contestants,
    required this.loadScene,
  });

  static const seats = 4;

  final List<AiBenchmark> contestants;
  final AirlinePageLoader loadScene;

  @override
  State<AirlineMatchPage> createState() => _AirlineMatchPageState();
}

class _AirlineMatchPageState extends State<AirlineMatchPage> {
  final _luck = TextEditingController(text: '${1 + Random().nextInt(9999)}');

  /// Ids of benchmarks, or names of the engine's own strategies.
  final _picked = <String>[];
  AirlineRuleset _ruleset = AirlineRuleset.standard;
  AirlineMatchServer? _server;
  bool _preparing = false;
  String? _error;

  @override
  void dispose() {
    _luck.dispose();
    unawaited(_server?.close());
    super.dispose();
  }

  Map<String, String> _house(L t) => {
    'cautious': t.airlineHouseSaver,
    'expander': t.airlineHouseExpander,
    'discounter': t.airlineHouseDiscounter,
  };

  void _toggle(String id) {
    if (_preparing) return;
    setState(() {
      _error = null;
      if (_picked.remove(id)) return;
      if (_picked.length < AirlineMatchPage.seats) _picked.add(id);
    });
  }

  Future<void> _start() async {
    final t = L.of(context);
    setState(() {
      _preparing = true;
      _error = null;
    });
    try {
      final house = _house(t);
      final agents = await Future.wait([
        for (final id in _picked)
          if (house[id] case final label?)
            Future.value(AirlineAgent.house(label: label, house: id))
          else
            _load(widget.contestants.firstWhere((b) => b.id == id), t),
      ]);
      final server = await AirlineMatchServer.start(
        agents: agents,
        ruleset: _ruleset,
        luck: int.tryParse(_luck.text) ?? 1,
        t: t,
      );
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

  Future<AirlineAgent> _load(AiBenchmark benchmark, L t) async {
    final page = await (await widget.loadScene(benchmark)).readAsString();
    final source = AirlineAgent.sourceIn(page);
    if (source == null) {
      throw StateError(t.airlineNoAlgorithm(benchmark.model));
    }
    return AirlineAgent.model(label: benchmark.model, source: source);
  }

  void _leave() {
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
        if (!popped) _leave();
      },
      child: Scaffold(
        backgroundColor: luma.background,
        appBar: AppBar(
          backgroundColor: luma.background,
          elevation: 0,
          title: Text(t.airlineMatchTitle),
        ),
        body: server == null
            ? _picker(luma, t)
            : _MatchView(key: ValueKey(server.url), url: server.url),
      ),
    );
  }

  Widget _picker(LumaPalette luma, L t) {
    final house = _house(t).entries.toList();
    final full = _picked.length >= AirlineMatchPage.seats;
    final options = [
      for (final b in widget.contestants)
        (
          id: b.id,
          label: b.model,
          note: null as String?,
          logo:
              VendorLogo(
                    vendor: pagodaVendorKey(b.model, vendor: b.vendor) ?? '',
                    vendorName: pagodaVendorName(b.model, vendor: b.vendor),
                    size: 28,
                  )
                  as Widget,
        ),
      for (final e in house)
        (
          id: e.key,
          label: e.value,
          note: t.airlineHouse,
          logo:
              Icon(Icons.rule_rounded, size: 26, color: luma.textSecondary)
                  as Widget,
        ),
    ];
    return Column(
      children: [
        Expanded(
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
                sliver: SliverToBoxAdapter(
                  child: Text(
                    t.airlineMatchBlurb,
                    style: TextStyle(color: luma.textSecondary, fontSize: 13),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                sliver: SliverGrid.builder(
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 380,
                    mainAxisExtent: 64,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                  ),
                  itemCount: options.length,
                  itemBuilder: (context, i) {
                    final o = options[i];
                    final picked = _picked.contains(o.id);
                    return _AgentTile(
                      label: o.label,
                      note: o.note,
                      logo: o.logo,
                      picked: picked,
                      enabled: !_preparing && (!full || picked),
                      onTap: () => _toggle(o.id),
                    );
                  },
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
                          ? t.airlineLoading
                          : t.airlinePicked(
                              _picked.length,
                              AirlineMatchPage.seats,
                            ),
                      style: TextStyle(color: luma.textPrimary, fontSize: 13),
                    ),
                    DropdownButton<AirlineRuleset>(
                      value: _ruleset,
                      hint: Text(t.airlineRuleset),
                      onChanged: _preparing
                          ? null
                          : (r) => setState(() => _ruleset = r ?? _ruleset),
                      items: [
                        for (final r in AirlineRuleset.values)
                          DropdownMenuItem(value: r, child: Text(r.label(t))),
                      ],
                    ),
                    Tooltip(
                      message: t.airlineLuckHint,
                      child: SizedBox(
                        width: 130,
                        child: TextField(
                          controller: _luck,
                          enabled: !_preparing,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(6),
                          ],
                          decoration: InputDecoration(
                            labelText: t.airlineLuck,
                            isDense: true,
                          ),
                        ),
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: full && !_preparing ? _start : null,
                      icon: _preparing
                          ? const SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.play_arrow_rounded),
                      label: Text(t.airlineStart),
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

class _AgentTile extends StatelessWidget {
  const _AgentTile({
    required this.label,
    required this.note,
    required this.logo,
    required this.picked,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final String? note;
  final Widget logo;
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
                  SizedBox(width: 30, child: Center(child: logo)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          maxLines: note == null ? 2 : 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: luma.textPrimary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (note case final text?)
                          Text(
                            text,
                            style: TextStyle(
                              color: luma.textMuted,
                              fontSize: 12,
                            ),
                          ),
                      ],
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

class _MatchView extends StatelessWidget {
  const _MatchView({super.key, required this.url});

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
