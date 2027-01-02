import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../theme/luma_theme.dart';
import 'lightning_map_url.dart';
import 'lightning_maps_repository.dart';
import 'lightning_maps_scope.dart';
import 'lightning_models.dart';
import 'lightning_webview.dart';
import 'storm_proximity_panel.dart';

/// Worldwide real-time lightning maps powered by Blitzortung.org and
/// LightningMaps.org, wrapped with region presets, saved places, theme sync,
/// and a native storm proximity & soundwave tracker.
class LightningMapsPage extends StatefulWidget {
  const LightningMapsPage({super.key});

  @override
  State<LightningMapsPage> createState() => _LightningMapsPageState();
}

class _LightningMapsPageState extends State<LightningMapsPage>
    with WidgetsBindingObserver {
  final _webviewController = LightningWebviewController();

  LightningMapsRepository? _repository;
  bool _showPanel = true;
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
    final repo = LightningMapsScope.of(context);
    if (!identical(repo, _repository)) {
      _stopWatching();
      _repository?.removeListener(_onChanged);
      _repository = repo..addListener(_onChanged);
    }
    _syncWatching();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appVisible =
        state != AppLifecycleState.hidden && state != AppLifecycleState.paused;
    _syncWatching();
  }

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
    _repository?.detach();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _openExternal(Uri uri) async {
    if (!const {'http', 'https'}.contains(uri.scheme)) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _openOptions() async {
    final repo = _repository;
    if (repo == null) return;
    await showDialog<void>(
      context: context,
      builder: (_) => _MapOptionsDialog(repository: repo),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopWatching();
    _repository?.removeListener(_onChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final repo = _repository!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final language = Localizations.localeOf(context).languageCode;

    final mapUri = buildLightningMapUri(
      source: repo.source,
      latitude: repo.viewportLatitude,
      longitude: repo.viewportLongitude,
      zoom: repo.viewportZoom,
      isDarkTheme: isDark,
      style: repo.style,
      options: repo.options,
      languageCode: language,
    );

    final mapView = LightningWebview(
      uri: mapUri,
      controller: _webviewController,
      onOpenExternal: (uri) => unawaited(_openExternal(uri)),
    );

    final panel = StormProximityPanel(
      repository: repo,
      onJumpToPlace: (_) {},
    );

    return Column(
      children: [
        _Toolbar(
          repository: repo,
          showPanel: _showPanel,
          onSelectSource: (source) => unawaited(repo.setSource(source)),
          onSelectRegion: (region) => unawaited(repo.selectRegion(region)),
          onJumpHome: () {
            final home = repo.homePlace;
            if (home != null) unawaited(repo.selectPlace(home.id));
          },
          onOpenOptions: _openOptions,
          onReload: () {
            unawaited(_webviewController.reload());
            unawaited(repo.refreshConditions(force: true));
          },
          onOpenBrowser: () => unawaited(_openExternal(mapUri)),
          onTogglePanel: () => setState(() => _showPanel = !_showPanel),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 840;
              if (!_showPanel) return mapView;
              if (wide) {
                return Row(
                  children: [
                    Expanded(child: mapView),
                    VerticalDivider(width: 1, color: luma.border),
                    SizedBox(width: 376, child: panel),
                  ],
                );
              }
              return Column(
                children: [
                  Expanded(flex: 5, child: mapView),
                  Divider(height: 1, color: luma.border),
                  Expanded(flex: 5, child: panel),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _Toolbar extends StatelessWidget {
  const _Toolbar({
    required this.repository,
    required this.showPanel,
    required this.onSelectSource,
    required this.onSelectRegion,
    required this.onJumpHome,
    required this.onOpenOptions,
    required this.onReload,
    required this.onOpenBrowser,
    required this.onTogglePanel,
  });

  final LightningMapsRepository repository;
  final bool showPanel;
  final ValueChanged<LightningMapSource> onSelectSource;
  final ValueChanged<LightningRegion> onSelectRegion;
  final VoidCallback onJumpHome;
  final VoidCallback onOpenOptions;
  final VoidCallback onReload;
  final VoidCallback onOpenBrowser;
  final VoidCallback onTogglePanel;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final home = repository.homePlace;
    final activePlace = repository.activePlace;
    final onHome =
        home != null &&
        repository.selectedRegionId == null &&
        activePlace?.id == home.id;

    final regionChips = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          if (home != null) ...[
            _RegionChip(
              icon: Icons.home_rounded,
              label: home.name,
              selected: onHome,
              onTap: onJumpHome,
            ),
            const SizedBox(width: 6),
          ],
          for (final region in LightningRegion.all) ...[
            _RegionChip(
              label: _regionLabel(t, region.id),
              selected: repository.selectedRegionId == region.id,
              onTap: () => onSelectRegion(region),
            ),
            const SizedBox(width: 6),
          ],
        ],
      ),
    );

    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _ToolbarIconButton(
          tooltip: t.lightningMapsOptions,
          onPressed: onOpenOptions,
          icon: Icons.tune_rounded,
        ),
        _ToolbarIconButton(
          tooltip: t.commonRefresh,
          onPressed: onReload,
          icon: Icons.refresh_rounded,
        ),
        _ToolbarIconButton(
          tooltip: t.lightningMapsOpenBrowser,
          onPressed: onOpenBrowser,
          icon: Icons.open_in_new_rounded,
        ),
        _ToolbarIconButton(
          tooltip: showPanel
              ? t.lightningMapsHidePanel
              : t.lightningMapsShowPanel,
          onPressed: onTogglePanel,
          icon: showPanel
              ? Icons.view_sidebar_rounded
              : Icons.view_sidebar_outlined,
          color: showPanel ? luma.accent : luma.textSecondary,
        ),
      ],
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: luma.surface,
        border: Border(bottom: BorderSide(color: luma.border)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= 680) {
            return Row(
              children: [
                _SourceSwitcher(
                  source: repository.source,
                  onSelect: onSelectSource,
                ),
                const SizedBox(width: 10),
                Expanded(child: regionChips),
                const SizedBox(width: 6),
                actions,
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: _SourceSwitcher(
                      source: repository.source,
                      onSelect: onSelectSource,
                    ),
                  ),
                  const SizedBox(width: 4),
                  actions,
                ],
              ),
              const SizedBox(height: 6),
              regionChips,
            ],
          );
        },
      ),
    );
  }

  static String _regionLabel(L t, String id) => switch (id) {
    'world' => t.lightningMapsRegionWorld,
    'europe' => t.lightningMapsRegionEurope,
    'netherlands' => t.lightningMapsRegionNetherlands,
    'americas' => t.lightningMapsRegionAmericas,
    'asia' => t.lightningMapsRegionAsia,
    'oceania' => t.lightningMapsRegionOceania,
    _ => id,
  };
}

class _ToolbarIconButton extends StatelessWidget {
  const _ToolbarIconButton({
    required this.tooltip,
    required this.onPressed,
    required this.icon,
    this.color,
  });

  final String tooltip;
  final VoidCallback onPressed;
  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.all(6),
      constraints: const BoxConstraints.tightFor(width: 34, height: 34),
      icon: Icon(icon, size: 19, color: color),
    );
  }
}

class _SourceSwitcher extends StatelessWidget {
  const _SourceSwitcher({
    required this.source,
    required this.onSelect,
  });

  final LightningMapSource source;
  final ValueChanged<LightningMapSource> onSelect;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: luma.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: luma.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: _SourcePill(
              label: t.lightningMapsSourceBlitzortung,
              selected: source == LightningMapSource.blitzortung,
              onTap: () => onSelect(LightningMapSource.blitzortung),
            ),
          ),
          Flexible(
            child: _SourcePill(
              label: t.lightningMapsSourceLightningMaps,
              selected: source == LightningMapSource.lightningMaps,
              onTap: () => onSelect(LightningMapSource.lightningMaps),
            ),
          ),
        ],
      ),
    );
  }
}

class _SourcePill extends StatelessWidget {
  const _SourcePill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Material(
      color: selected ? luma.accent : Colors.transparent,
      borderRadius: BorderRadius.circular(7),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(7),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: selected ? luma.onAccent : luma.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _RegionChip extends StatelessWidget {
  const _RegionChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Material(
      color: selected ? luma.accentSubtle : luma.background,
      shape: StadiumBorder(
        side: BorderSide(
          color: selected ? luma.accent : luma.border,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 14,
                  color: selected ? luma.accent : luma.textSecondary,
                ),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: TextStyle(
                  color: selected ? luma.textPrimary : luma.textSecondary,
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MapOptionsDialog extends StatefulWidget {
  const _MapOptionsDialog({required this.repository});

  final LightningMapsRepository repository;

  @override
  State<_MapOptionsDialog> createState() => _MapOptionsDialogState();
}

class _MapOptionsDialogState extends State<_MapOptionsDialog> {
  late LightningMapStyle _style = widget.repository.style;
  late LightningMapOptions _options = widget.repository.options;

  void _updateOptions(LightningMapOptions next) {
    setState(() => _options = next);
    unawaited(widget.repository.setOptions(next));
  }

  void _updateStyle(LightningMapStyle next) {
    setState(() => _style = next);
    unawaited(widget.repository.setStyle(next));
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    return AlertDialog(
      title: Text(t.lightningMapsOptions),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                t.lightningMapsStyleLabel,
                style: TextStyle(
                  color: luma.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (style, label) in [
                    (LightningMapStyle.auto, t.lightningMapsStyleAuto),
                    (LightningMapStyle.dark, t.lightningMapsStyleDark),
                    (LightningMapStyle.light, t.lightningMapsStyleLight),
                    (LightningMapStyle.satellite, t.lightningMapsStyleSatellite),
                  ])
                    ChoiceChip(
                      label: Text(label),
                      selected: _style == style,
                      onSelected: (_) => _updateStyle(style),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                t.lightningMapsHistoryWindow,
                style: TextStyle(
                  color: luma.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (minutes, label) in [
                    (20, t.lightningMapsHistory20m),
                    (60, t.lightningMapsHistory60m),
                    (120, t.lightningMapsHistory120m),
                  ])
                    ChoiceChip(
                      label: Text(label),
                      selected: _options.historyMinutes == minutes,
                      onSelected: (_) => _updateOptions(
                        _options.copyWith(historyMinutes: minutes),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(t.lightningMapsOptionThunderRings),
                subtitle: Text(
                  t.lightningMapsOptionThunderRingsHint,
                  style: TextStyle(color: luma.textMuted, fontSize: 11.5),
                ),
                value: _options.thunderRings,
                onChanged: (v) =>
                    _updateOptions(_options.copyWith(thunderRings: v)),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(t.lightningMapsOptionCounters),
                subtitle: Text(
                  t.lightningMapsOptionCountersHint,
                  style: TextStyle(color: luma.textMuted, fontSize: 11.5),
                ),
                value: _options.strikeCounters,
                onChanged: (v) =>
                    _updateOptions(_options.copyWith(strikeCounters: v)),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(t.lightningMapsOptionDetectorLinks),
                value: _options.detectorLinks,
                onChanged: (v) =>
                    _updateOptions(_options.copyWith(detectorLinks: v)),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(t.lightningMapsOptionDetectors),
                value: _options.detectors,
                onChanged: (v) =>
                    _updateOptions(_options.copyWith(detectors: v)),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(t.lightningMapsOptionDayNight),
                value: _options.dayNight,
                onChanged: (v) => _updateOptions(_options.copyWith(dayNight: v)),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(t.lightningMapsOptionSound),
                value: _options.sound,
                onChanged: (v) => _updateOptions(_options.copyWith(sound: v)),
              ),
            ],
          ),
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(t.commonClose),
        ),
      ],
    );
  }
}
