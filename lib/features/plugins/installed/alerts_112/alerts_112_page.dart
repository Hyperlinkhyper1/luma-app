import 'dart:async';
import 'dart:collection';

import 'package:flutter/material.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../theme/luma_theme.dart';
import 'alert_112.dart';
import 'alert_list.dart';
import 'alert_map.dart';
import 'alerts_112_repository.dart';
import 'alerts_112_scope.dart';

/// Live 112 (P2000) alerts from the Netherlands: a map with one dot per
/// alert, coloured by the kind of help it asks for, next to the feed itself.
class Alerts112Page extends StatefulWidget {
  const Alerts112Page({super.key});

  @override
  State<Alerts112Page> createState() => _Alerts112PageState();
}

class _Alerts112PageState extends State<Alerts112Page>
    with WidgetsBindingObserver {
  /// Between two arrivals, so a busy minute plays one after the other.
  static const _arrivalGap = Duration(milliseconds: 900);

  final _map = AlertMapController();
  final _mapKey = GlobalKey();
  final _queue = Queue<Alert112>();

  Alerts112Repository? _repository;
  StreamSubscription<Alert112>? _arrivals;
  Timer? _nextArrival;
  String? _selectedId;

  /// Whether the selected alert was tapped on the map. Its details are then
  /// shown there, since its row may be far down the list.
  bool _onMap = false;
  bool _mapReady = false;
  bool _mapFailed = false;
  bool _watching = false;
  bool _tickerEnabled = true;
  bool _appVisible = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    final repository = Alerts112Scope.of(context);
    if (repository != _repository) {
      _stopWatching();
      _repository?.removeListener(_onChanged);
      unawaited(_arrivals?.cancel());
      _repository = repository..addListener(_onChanged);
      _arrivals = repository.arrivals.listen(_onArrival);
    }
    _syncWatching();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appVisible =
        state != AppLifecycleState.hidden && state != AppLifecycleState.paused;
    _syncWatching();
  }

  /// The feed is only asked for news while somebody can see it.
  void _syncWatching() {
    if (!_tickerEnabled || !_appVisible) {
      _stopWatching();
    } else if (!_watching) {
      _watching = true;
      _repository?.attach();
    }
  }

  void _stopWatching() {
    if (!_watching) return;
    _watching = false;
    _nextArrival?.cancel();
    _nextArrival = null;
    _queue.clear();
    _repository?.detach();
  }

  void _onChanged() {
    if (!mounted) return;
    setState(() {});
    _pushAlerts();
  }

  void _pushAlerts() {
    if (!_mapReady) return;
    _map.setAlerts(_repository!.visibleAlerts, DateTime.now());
  }

  void _onArrival(Alert112 alert) {
    if (!_mapReady || !_watching || _repository!.isHidden(alert.service)) {
      return;
    }
    _queue.add(alert);
    if (_nextArrival == null) _playArrival();
  }

  void _playArrival() {
    if (_queue.isEmpty) {
      _nextArrival = null;
      return;
    }
    final alert = _queue.removeFirst();
    final t = L.of(context);
    _map.announce(
      alert,
      [
        serviceName(t, alert.service),
        ?priorityName(t, alert.priority),
      ].join(' · '),
    );
    if (_repository!.followNew) _map.focus(alert);
    _nextArrival = Timer(_arrivalGap, _playArrival);
  }

  void _onMapReady() {
    setState(() {
      _mapReady = true;
      _mapFailed = false;
    });
    _pushAlerts();
  }

  void _select(Alert112? alert, {bool focus = false}) {
    setState(() {
      _selectedId = alert?.id;
      _onMap = alert != null && !focus;
    });
    _map.select(alert);
    if (focus && alert != null) _map.focus(alert);
  }

  void _onRowTap(Alert112 alert) => _select(
    alert.id == _selectedId && !_onMap ? null : alert,
    focus: true,
  );

  void _onMapTap(String? id) => _select(
    _repository!.alerts.where((alert) => alert.id == id).firstOrNull,
  );

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopWatching();
    _repository?.removeListener(_onChanged);
    unawaited(_arrivals?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repository = _repository!;
    final panel = AlertPanel(
      repository: repository,
      selectedId: _onMap ? null : _selectedId,
      onSelect: _onRowTap,
    );
    if (!AlertMap.supported) return panel;
    final map = KeyedSubtree(key: _mapKey, child: _mapArea(context));
    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth >= 760
          ? Row(
              children: [
                Expanded(child: map),
                VerticalDivider(width: 1, color: context.luma.border),
                SizedBox(width: 360, child: panel),
              ],
            )
          : Column(
              children: [
                Expanded(flex: 5, child: map),
                Divider(height: 1, color: context.luma.border),
                Expanded(flex: 6, child: panel),
              ],
            ),
    );
  }

  Widget _mapArea(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final repository = _repository!;
    final tapped = _onMap
        ? repository.visibleAlerts
              .where((alert) => alert.id == _selectedId)
              .firstOrNull
        : null;
    return Stack(
      children: [
        Positioned.fill(
          child: AlertMap(
            controller: _map,
            light: Theme.of(context).brightness == Brightness.light,
            onReady: _onMapReady,
            onSelect: _onMapTap,
            onError: () {
              if (!_mapReady && !_mapFailed) setState(() => _mapFailed = true);
            },
          ),
        ),
        if (!_mapReady)
          Center(
            child: _mapFailed
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      t.alerts112MapFailed,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: luma.textSecondary),
                    ),
                  )
                : const CircularProgressIndicator(),
          )
        else
          Positioned(
            top: 12,
            left: 12,
            right: 12,
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _MapButton(
                  icon: repository.followNew
                      ? Icons.my_location_rounded
                      : Icons.location_searching_rounded,
                  label: t.alerts112FollowNew,
                  active: repository.followNew,
                  onTap: () => repository.setFollowNew(!repository.followNew),
                ),
                _MapButton(
                  icon: Icons.zoom_out_map_rounded,
                  label: t.alerts112ShowCountry,
                  onTap: _map.showCountry,
                ),
              ],
            ),
          ),
        // Leaves the zoom buttons and the map's attribution uncovered.
        if (tapped != null)
          Positioned(
            top: 64,
            left: 52,
            right: 12,
            bottom: 40,
            child: Align(
              alignment: Alignment.bottomRight,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380),
                child: AlertCard(
                  key: ValueKey(tapped.id),
                  alert: tapped,
                  onClose: () => _select(null),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _MapButton extends StatelessWidget {
  const _MapButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final ink = active ? luma.onAccent : luma.textPrimary;
    return Semantics(
      button: true,
      toggled: active,
      child: Material(
        color: active ? luma.accent : luma.surface,
        elevation: 3,
        shape: StadiumBorder(side: BorderSide(color: luma.border)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: ink),
                const SizedBox(width: 7),
                Text(
                  label,
                  style: TextStyle(
                    color: ink,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
