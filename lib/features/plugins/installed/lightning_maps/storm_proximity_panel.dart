import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../theme/luma_theme.dart';
import 'lightning_maps_repository.dart';
import 'lightning_models.dart';

/// Companion side/bottom panel with the animated thunder soundwave & proximity
/// scope, flash-to-bang timer, live session strike stats, Open-Meteo storm
/// potential, and saved places with alert radius controls.
class StormProximityPanel extends StatefulWidget {
  const StormProximityPanel({
    super.key,
    required this.repository,
    required this.onJumpToPlace,
  });

  final LightningMapsRepository repository;
  final ValueChanged<SavedLightningPlace> onJumpToPlace;

  @override
  State<StormProximityPanel> createState() => _StormProximityPanelState();
}

class _StormProximityPanelState extends State<StormProximityPanel>
    with SingleTickerProviderStateMixin {
  int _tab = 0;
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );
  Timer? _flashTicker;

  @override
  void initState() {
    super.initState();
    widget.repository.addListener(_onRepoChanged);
    _syncFlashTicker();
  }

  @override
  void didUpdateWidget(covariant StormProximityPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repository != widget.repository) {
      oldWidget.repository.removeListener(_onRepoChanged);
      widget.repository.addListener(_onRepoChanged);
      _syncFlashTicker();
    }
  }

  void _onRepoChanged() {
    if (!mounted) return;
    _syncFlashTicker();
    setState(() {});
  }

  void _syncFlashTicker() {
    final timing = widget.repository.isTimingFlash;
    if (timing && _flashTicker == null) {
      if (!_pulse.isAnimating) unawaited(_pulse.repeat());
      _flashTicker = Timer.periodic(const Duration(milliseconds: 60), (_) {
        if (mounted) setState(() {});
      });
    } else if (!timing && _flashTicker != null) {
      _flashTicker?.cancel();
      _flashTicker = null;
      _pulse.stop();
    }
  }

  Future<void> _openPlaceSearch() async {
    final locale = Localizations.localeOf(context).languageCode;
    final picked = await showDialog<PlaceSearchResult>(
      context: context,
      builder: (_) => _PlaceSearchDialog(
        search: (q) => widget.repository.searchPlaces(q, language: locale),
      ),
    );
    if (picked == null || !mounted) return;
    final saved = await widget.repository.addPlace(picked);
    if (!mounted) return;
    widget.onJumpToPlace(saved);
  }

  @override
  void dispose() {
    widget.repository.removeListener(_onRepoChanged);
    _flashTicker?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final repo = widget.repository;

    return ColoredBox(
      color: luma.background,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(
              color: luma.surface,
              border: Border(bottom: BorderSide(color: luma.border)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _PanelTabButton(
                    icon: Icons.radar_rounded,
                    label: t.lightningMapsTabTracker,
                    selected: _tab == 0,
                    onTap: () => setState(() => _tab = 0),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _PanelTabButton(
                    icon: Icons.place_rounded,
                    label: repo.places.isEmpty
                        ? t.lightningMapsTabPlaces
                        : '${t.lightningMapsTabPlaces} (${repo.places.length})',
                    selected: _tab == 1,
                    onTap: () => setState(() => _tab = 1),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _tab == 0
                ? _buildTrackerTab(context)
                : _buildPlacesTab(context),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: luma.surface,
              border: Border(top: BorderSide(color: luma.border)),
            ),
            child: Text(
              t.lightningMapsSourceAttribution,
              style: TextStyle(
                color: luma.textMuted,
                fontSize: 10.5,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTrackerTab(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final repo = widget.repository;
    final stats = repo.stats;
    final place = repo.activePlace;
    final conditions = repo.activeConditions;
    final alertStrike = repo.latestInsideAlertRadius;
    final radiusLabel = repo.alertRadiusKm.round().toString();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
          child: Column(
            children: [
              if (conditions != null &&
                  conditions.activeThunderstorm &&
                  place != null) ...[
                _StatusBanner(
                  color: luma.danger,
                  icon: Icons.thunderstorm_rounded,
                  text: t.lightningMapsActiveStormBanner(place.name),
                ),
                const SizedBox(height: 8),
              ],
              _StatusBanner(
                color: alertStrike != null ? luma.warning : luma.success,
                icon: alertStrike != null
                    ? Icons.warning_amber_rounded
                    : Icons.shield_outlined,
                text: alertStrike != null
                    ? t.lightningMapsAlertInsideRadius(
                        radiusLabel,
                        alertStrike.distanceKm!.toStringAsFixed(1),
                      )
                    : t.lightningMapsAlertClear(radiusLabel),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
            children: [
        _SectionCard(
          title: t.lightningMapsProximityTitle,
          trailing: Text(
            conditions != null
                ? t.lightningMapsSoundSpeedAtTemp(
                    repo.soundSpeedMs.round().toString(),
                    conditions.temperatureC.round().toString(),
                  )
                : t.lightningMapsSoundSpeed(
                    repo.soundSpeedMs.round().toString(),
                  ),
            style: TextStyle(
              color: luma.textMuted,
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
          child: Column(
            children: [
              SizedBox(
                height: 184,
                width: double.infinity,
                child: AnimatedBuilder(
                  animation: _pulse,
                  builder: (context, _) => CustomPaint(
                    painter: _StormRadarPainter(
                      luma: luma,
                      alertRadiusKm: repo.alertRadiusKm,
                      liveDistanceKm: repo.isTimingFlash
                          ? repo.liveFlashDistanceKm
                          : null,
                      pulsePhase: _pulse.value,
                      measurements: repo.measurements,
                      centerLabel: place?.name,
                      alertActive: alertStrike != null,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              if (repo.isTimingFlash) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: luma.accentSubtle,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: luma.accent.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Text(
                    t.lightningMapsTimingLive(
                      repo.liveFlashDelaySeconds.toStringAsFixed(1),
                      repo.liveFlashDistanceKm.toStringAsFixed(2),
                    ),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: luma.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: repo.completeFlashTimer,
                        icon: const Icon(Icons.graphic_eq_rounded, size: 18),
                        label: Text(t.lightningMapsHeardThunder),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: repo.cancelFlashTimer,
                      child: Text(t.lightningMapsCancelTimer),
                    ),
                  ],
                ),
              ] else ...[
                LayoutBuilder(
                  builder: (context, constraints) {
                    final sawFlash = FilledButton.icon(
                      onPressed: repo.startFlashTimer,
                      icon: const Icon(Icons.bolt_rounded, size: 18),
                      label: Text(
                        t.lightningMapsSawFlash,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                    final logStrike = OutlinedButton.icon(
                      onPressed: repo.logQuickStrike,
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: Text(
                        t.lightningMapsLogStrike,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                    if (constraints.maxWidth < 340) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          sawFlash,
                          const SizedBox(height: 8),
                          logStrike,
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: sawFlash),
                        const SizedBox(width: 8),
                        logStrike,
                      ],
                    );
                  },
                ),
                if (repo.measurements.isEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    t.lightningMapsTimerHint,
                    style: TextStyle(
                      color: luma.textMuted,
                      fontSize: 11.5,
                      height: 1.35,
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        _SectionCard(
          title: t.lightningMapsStatsTitle,
          trailing: repo.measurements.isEmpty
              ? null
              : TextButton(
                  onPressed: repo.clearMeasurements,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 28),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    t.lightningMapsClearLog,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _StatTile(
                      label: t.lightningMapsStatRate,
                      value: stats.strikesPerMinute.toStringAsFixed(1),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _StatTile(
                      label: t.lightningMapsStatTotal,
                      value: '${stats.totalStrikes}',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _StatTile(
                      label: t.lightningMapsStatClosest,
                      value: stats.closestKm == null
                          ? '—'
                          : '${stats.closestKm!.toStringAsFixed(1)} km',
                      accentColor:
                          stats.closestKm != null &&
                              stats.closestKm! <= repo.alertRadiusKm
                          ? luma.warning
                          : null,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _StatTile(
                      label: t.lightningMapsStatTrend,
                      value: _trendLabel(t, stats.trend),
                      accentColor: switch (stats.trend) {
                        StormTrend.approaching => luma.danger,
                        StormTrend.receding => luma.success,
                        _ => null,
                      },
                    ),
                  ),
                ],
              ),
              if (stats.etaMinutes != null) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: luma.danger.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: luma.danger.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.schedule_rounded,
                        size: 14,
                        color: luma.danger,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          t.lightningMapsEtaLabel('${stats.etaMinutes}'),
                          style: TextStyle(
                            color: luma.danger,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        if (place != null) ...[
          const SizedBox(height: 12),
          _ConditionsCard(
            place: place,
            conditions: conditions,
            loading: repo.loadingConditions,
            error: repo.conditionsError,
            onRefresh: () => unawaited(repo.refreshConditions(force: true)),
          ),
        ],
        const SizedBox(height: 12),
        _SectionCard(
          title: t.lightningMapsRecentStrikes,
          child: repo.measurements.isEmpty
              ? Text(
                  t.lightningMapsNoStrikesYet,
                  style: TextStyle(color: luma.textMuted, fontSize: 12),
                )
              : Column(
                  children: [
                    for (final m in repo.measurements.take(12))
                      _MeasurementRow(
                        measurement: m,
                        alertRadiusKm: repo.alertRadiusKm,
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

  Widget _buildPlacesTab(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final repo = widget.repository;
    final activeId = repo.activePlace?.id;

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        _SectionCard(
          title: t.lightningMapsAlertRadius,
          trailing: Text(
            t.lightningMapsRadiusKm(repo.alertRadiusKm.round().toString()),
            style: TextStyle(
              color: luma.accent,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final km in SavedLightningPlace.radiusChoicesKm)
                ChoiceChip(
                  label: Text(t.lightningMapsRadiusKm(km.round().toString())),
                  selected: (repo.alertRadiusKm - km).abs() < 0.5,
                  onSelected: (_) => unawaited(repo.setAlertRadiusKm(km)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Text(
                t.lightningMapsSavedPlaces,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            FilledButton.tonalIcon(
              onPressed: _openPlaceSearch,
              icon: const Icon(Icons.add_location_alt_rounded, size: 16),
              label: Text(t.lightningMapsAddPlace),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (repo.places.isEmpty)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: luma.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: luma.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.lightningMapsNoPlacesHint,
                  style: TextStyle(
                    color: luma.textSecondary,
                    fontSize: 12.5,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: _openPlaceSearch,
                  icon: const Icon(Icons.search_rounded, size: 16),
                  label: Text(t.lightningMapsAddPlace),
                ),
              ],
            ),
          )
        else
          for (final place in repo.places) ...[
            _SavedPlaceTile(
              place: place,
              selected: place.id == activeId,
              onTap: () {
                unawaited(repo.selectPlace(place.id));
                widget.onJumpToPlace(place);
              },
              onSetHome: () => unawaited(repo.setHomePlace(place.id)),
              onRemove: () => unawaited(repo.removePlace(place.id)),
            ),
            const SizedBox(height: 8),
          ],
      ],
    );
  }

  static String _trendLabel(L t, StormTrend trend) => switch (trend) {
    StormTrend.approaching => t.lightningMapsTrendApproaching,
    StormTrend.receding => t.lightningMapsTrendReceding,
    StormTrend.steady => t.lightningMapsTrendSteady,
    StormTrend.unknown => t.lightningMapsTrendUnknown,
  };
}

class _PanelTabButton extends StatelessWidget {
  const _PanelTabButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Material(
      color: selected ? luma.accentSubtle : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? luma.accent.withValues(alpha: 0.5) : luma.border,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? luma.accent : luma.textSecondary,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? luma.textPrimary : luma.textSecondary,
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({
    required this.color,
    required this.icon,
    required this.text,
  });

  final Color color;
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.child,
    this.trailing,
  });

  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: luma.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: luma.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    this.accentColor,
  });

  final String label;
  final String value;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: luma.background,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: luma.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: luma.textMuted, fontSize: 11),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: accentColor ?? luma.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _MeasurementRow extends StatelessWidget {
  const _MeasurementRow({
    required this.measurement,
    required this.alertRadiusKm,
  });

  final ThunderMeasurement measurement;
  final double alertRadiusKm;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    final local = measurement.timestamp.toLocal();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    final ss = local.second.toString().padLeft(2, '0');
    final inRadius =
        measurement.hasDistance && measurement.distanceKm! <= alertRadiusKm;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(
            Icons.bolt_rounded,
            size: 16,
            color: inRadius ? luma.warning : luma.accent,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              measurement.hasDistance
                  ? t.lightningMapsStrikeDistance(
                      measurement.distanceKm!.toStringAsFixed(1),
                      measurement.delaySeconds!.toStringAsFixed(1),
                    )
                  : t.lightningMapsStrikeQuickLabel,
              style: TextStyle(
                color: luma.textPrimary,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (inRadius) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: luma.warning.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                t.lightningMapsInRadiusTag,
                style: TextStyle(
                  color: luma.warning,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
          Text(
            '$hh:$mm:$ss',
            style: TextStyle(
              color: luma.textMuted,
              fontSize: 11.5,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _ConditionsCard extends StatelessWidget {
  const _ConditionsCard({
    required this.place,
    required this.conditions,
    required this.loading,
    required this.error,
    required this.onRefresh,
  });

  final SavedLightningPlace place;
  final StormConditions? conditions;
  final bool loading;
  final bool error;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;

    return _SectionCard(
      title: '${t.lightningMapsConditionsTitle} · ${place.name}',
      trailing: SizedBox(
        width: 28,
        height: 28,
        child: IconButton(
          padding: EdgeInsets.zero,
          iconSize: 16,
          tooltip: t.commonRefresh,
          onPressed: loading ? null : onRefresh,
          icon: loading
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.refresh_rounded),
        ),
      ),
      child: conditions == null
          ? Text(
              error
                  ? t.lightningMapsConditionsUnavailable
                  : t.lightningMapsConditionsLoading,
              style: TextStyle(color: luma.textMuted, fontSize: 12),
            )
          : _buildDetails(context, conditions!),
    );
  }

  Widget _buildDetails(BuildContext context, StormConditions c) {
    final t = L.of(context);
    final luma = context.luma;
    final (riskLabel, riskColor) = switch (c.riskLevel) {
      StormRiskLevel.calm => (t.lightningMapsRiskCalm, luma.success),
      StormRiskLevel.marginal => (t.lightningMapsRiskMarginal, luma.accent),
      StormRiskLevel.moderate => (t.lightningMapsRiskModerate, luma.warning),
      StormRiskLevel.high => (t.lightningMapsRiskHigh, luma.danger),
      StormRiskLevel.extreme => (t.lightningMapsRiskExtreme, luma.danger),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: riskColor.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: riskColor.withValues(alpha: 0.4)),
              ),
              child: Text(
                riskLabel,
                style: TextStyle(
                  color: riskColor,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              t.lightningMapsCapeLabel(c.cape.round().toString()),
              style: TextStyle(
                color: luma.textPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              t.lightningMapsWindGusts(c.windGustsKmh.round().toString()),
              style: TextStyle(color: luma.textSecondary, fontSize: 12),
            ),
          ],
        ),
        if (c.hourly.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            t.lightningMapsNext12Hours,
            style: TextStyle(color: luma.textMuted, fontSize: 11),
          ),
          const SizedBox(height: 6),
          _HourlyCapeStrip(hourly: c.hourly),
        ],
      ],
    );
  }
}

class _HourlyCapeStrip extends StatelessWidget {
  const _HourlyCapeStrip({required this.hourly});

  final List<HourlyStormRisk> hourly;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final maxCape = hourly.fold<double>(
      500,
      (prev, item) => math.max(prev, item.cape),
    );
    return Column(
      children: [
        SizedBox(
          height: 44,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final slot in hourly)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (slot.hasThunder)
                          Icon(
                            Icons.bolt_rounded,
                            size: 11,
                            color: luma.warning,
                          ),
                        Flexible(
                          child: FractionallySizedBox(
                            heightFactor: (slot.cape / maxCape).clamp(0.1, 1.0),
                            child: Container(
                              decoration: BoxDecoration(
                                color: slot.hasThunder
                                    ? luma.danger
                                    : slot.cape >= 500
                                    ? luma.warning
                                    : luma.accent.withValues(alpha: 0.65),
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              _hourLabel(hourly.first.time),
              style: TextStyle(color: luma.textMuted, fontSize: 10),
            ),
            if (hourly.length >= 6)
              Text(
                _hourLabel(hourly[hourly.length ~/ 2].time),
                style: TextStyle(color: luma.textMuted, fontSize: 10),
              ),
            Text(
              _hourLabel(hourly.last.time),
              style: TextStyle(color: luma.textMuted, fontSize: 10),
            ),
          ],
        ),
      ],
    );
  }

  static String _hourLabel(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}:00';
}

class _SavedPlaceTile extends StatelessWidget {
  const _SavedPlaceTile({
    required this.place,
    required this.selected,
    required this.onTap,
    required this.onSetHome,
    required this.onRemove,
  });

  final SavedLightningPlace place;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onSetHome;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    return Material(
      color: selected ? luma.accentSubtle : luma.surface,
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(11),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: selected ? luma.accent : luma.border,
            ),
          ),
          child: Row(
            children: [
              Icon(
                place.isHome ? Icons.home_rounded : Icons.place_rounded,
                size: 18,
                color: selected || place.isHome
                    ? luma.accent
                    : luma.textSecondary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            place.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: luma.textPrimary,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (place.isHome) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: luma.accent.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              t.lightningMapsHomeBadge,
                              style: TextStyle(
                                color: luma.accent,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (place.region.isNotEmpty)
                      Text(
                        place.region,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: luma.textSecondary,
                          fontSize: 11.5,
                        ),
                      ),
                    Text(
                      '${place.latitude.toStringAsFixed(2)}, '
                      '${place.longitude.toStringAsFixed(2)} · '
                      '${t.lightningMapsRadiusKm(place.alertRadiusKm.round().toString())}',
                      style: TextStyle(color: luma.textMuted, fontSize: 11),
                    ),
                  ],
                ),
              ),
              if (!place.isHome)
                IconButton(
                  tooltip: t.lightningMapsSetHome,
                  iconSize: 18,
                  onPressed: onSetHome,
                  icon: const Icon(Icons.star_border_rounded),
                ),
              IconButton(
                tooltip: t.lightningMapsRemovePlace,
                iconSize: 18,
                onPressed: onRemove,
                icon: Icon(Icons.delete_outline_rounded, color: luma.textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StormRadarPainter extends CustomPainter {
  const _StormRadarPainter({
    required this.luma,
    required this.alertRadiusKm,
    required this.liveDistanceKm,
    required this.pulsePhase,
    required this.measurements,
    required this.centerLabel,
    required this.alertActive,
  });

  final LumaPalette luma;
  final double alertRadiusKm;
  final double? liveDistanceKm;
  final double pulsePhase;
  final List<ThunderMeasurement> measurements;
  final String? centerLabel;
  final bool alertActive;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxPx = math.min(size.width, size.height) / 2 - 12;
    if (maxPx <= 16) return;

    var maxKm = alertRadiusKm * 1.35;
    if (liveDistanceKm != null && liveDistanceKm! > maxKm * 0.9) {
      maxKm = liveDistanceKm! * 1.15;
    }
    for (final m in measurements.take(8)) {
      if (m.hasDistance && m.distanceKm! > maxKm * 0.92) {
        maxKm = m.distanceKm! * 1.12;
      }
    }
    maxKm = math.max(maxKm, 10.0);

    final bgPaint = Paint()..color = luma.background;
    canvas.drawCircle(center, maxPx, bgPaint);

    final gridPaint = Paint()
      ..color = luma.border
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    for (var i = 1; i <= 3; i++) {
      canvas.drawCircle(center, maxPx * i / 3, gridPaint);
    }
    canvas.drawLine(
      Offset(center.dx - maxPx, center.dy),
      Offset(center.dx + maxPx, center.dy),
      gridPaint,
    );
    canvas.drawLine(
      Offset(center.dx, center.dy - maxPx),
      Offset(center.dx, center.dy + maxPx),
      gridPaint,
    );

    final alertPx = (alertRadiusKm / maxKm).clamp(0.12, 0.98) * maxPx;
    final alertColor = alertActive ? luma.warning : luma.accent;
    canvas.drawCircle(
      center,
      alertPx,
      Paint()..color = alertColor.withValues(alpha: alertActive ? 0.14 : 0.08),
    );
    canvas.drawCircle(
      center,
      alertPx,
      Paint()
        ..color = alertColor.withValues(alpha: alertActive ? 0.85 : 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );

    final timed = measurements.where((m) => m.hasDistance).take(6).toList();
    for (var i = timed.length - 1; i >= 0; i--) {
      final m = timed[i];
      final r = (m.distanceKm! / maxKm).clamp(0.05, 0.98) * maxPx;
      final freshness = 1.0 - (i / math.max(timed.length, 1)) * 0.65;
      final color = m.distanceKm! <= alertRadiusKm ? luma.warning : luma.accent;
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..color = color.withValues(alpha: 0.35 * freshness)
          ..style = PaintingStyle.stroke
          ..strokeWidth = i == 0 ? 1.8 : 1.1,
      );
      final angle = -math.pi / 4 + (m.id.hashCode % 360) * math.pi / 180.0;
      final dot = Offset(
        center.dx + math.cos(angle) * r,
        center.dy + math.sin(angle) * r,
      );
      canvas.drawCircle(
        dot,
        i == 0 ? 4.5 : 3.2,
        Paint()..color = color.withValues(alpha: freshness),
      );
    }

    if (liveDistanceKm != null) {
      final wavePx = (liveDistanceKm! / maxKm).clamp(0.04, 1.0) * maxPx;
      canvas.drawCircle(
        center,
        wavePx,
        Paint()
          ..color = luma.warning.withValues(alpha: 0.18)
          ..style = PaintingStyle.fill,
      );
      canvas.drawCircle(
        center,
        wavePx,
        Paint()
          ..color = luma.warning
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4,
      );
      final haloPx = (wavePx + pulsePhase * 18).clamp(0.0, maxPx);
      canvas.drawCircle(
        center,
        haloPx,
        Paint()
          ..color = luma.warning.withValues(alpha: (1 - pulsePhase) * 0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
    }

    canvas.drawCircle(center, 4, Paint()..color = luma.textPrimary);

    _paintLabel(
      canvas,
      '${alertRadiusKm.round()} km',
      Offset(center.dx + alertPx - 2, center.dy - 14),
      alertColor,
    );
    if (centerLabel != null && centerLabel!.isNotEmpty) {
      _paintLabel(
        canvas,
        centerLabel!,
        Offset(center.dx, center.dy + 12),
        luma.textSecondary,
        centered: true,
      );
    }
  }

  void _paintLabel(
    Canvas canvas,
    String text,
    Offset at,
    Color color, {
    bool centered = false,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout(maxWidth: 110);
    final dx = centered ? at.dx - painter.width / 2 : at.dx - painter.width;
    painter.paint(canvas, Offset(dx, at.dy));
  }

  @override
  bool shouldRepaint(covariant _StormRadarPainter oldDelegate) =>
      oldDelegate.luma != luma ||
      oldDelegate.alertRadiusKm != alertRadiusKm ||
      oldDelegate.liveDistanceKm != liveDistanceKm ||
      oldDelegate.pulsePhase != pulsePhase ||
      oldDelegate.measurements != measurements ||
      oldDelegate.centerLabel != centerLabel ||
      oldDelegate.alertActive != alertActive;
}

class _PlaceSearchDialog extends StatefulWidget {
  const _PlaceSearchDialog({required this.search});

  final Future<List<PlaceSearchResult>> Function(String query) search;

  @override
  State<_PlaceSearchDialog> createState() => _PlaceSearchDialogState();
}

class _PlaceSearchDialogState extends State<_PlaceSearchDialog> {
  final _controller = TextEditingController();
  Timer? _debounce;
  List<PlaceSearchResult> _results = const [];
  bool _searching = false;
  bool _failed = false;
  int _generation = 0;

  void _onChanged(String value) {
    _debounce?.cancel();
    if (value.trim().length < 2) {
      setState(() {
        _results = const [];
        _searching = false;
        _failed = false;
      });
      return;
    }
    _debounce = Timer(
      const Duration(milliseconds: 350),
      () => unawaited(_runSearch(value)),
    );
  }

  Future<void> _runSearch(String query) async {
    final gen = ++_generation;
    setState(() {
      _searching = true;
      _failed = false;
    });
    try {
      final results = await widget.search(query);
      if (!mounted || gen != _generation) return;
      setState(() {
        _results = results;
        _searching = false;
      });
    } catch (_) {
      if (!mounted || gen != _generation) return;
      setState(() {
        _searching = false;
        _failed = true;
      });
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    return AlertDialog(
      title: Text(t.lightningMapsSearchPlaceTitle),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _controller,
              autofocus: true,
              decoration: InputDecoration(
                hintText: t.lightningMapsSearchPlaceHint,
                prefixIcon: const Icon(Icons.search_rounded),
              ),
              onChanged: _onChanged,
              onSubmitted: (value) => unawaited(_runSearch(value)),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 240,
              child: _searching
                  ? const Center(child: CircularProgressIndicator())
                  : _failed
                  ? Center(
                      child: Text(
                        t.lightningMapsSearchPlaceFailed,
                        style: TextStyle(color: luma.textSecondary),
                      ),
                    )
                  : _results.isEmpty
                  ? Center(
                      child: Text(
                        _controller.text.trim().length < 2
                            ? t.lightningMapsNoPlacesHint
                            : t.lightningMapsSearchPlaceEmpty,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: luma.textMuted,
                          fontSize: 12.5,
                        ),
                      ),
                    )
                  : ListView.separated(
                      itemCount: _results.length,
                      separatorBuilder: (_, _) =>
                          Divider(height: 1, color: luma.border),
                      itemBuilder: (context, index) {
                        final place = _results[index];
                        return ListTile(
                          dense: true,
                          leading: Icon(
                            Icons.place_rounded,
                            color: luma.accent,
                          ),
                          title: Text(place.name),
                          subtitle: place.region.isEmpty
                              ? null
                              : Text(place.region),
                          onTap: () => Navigator.of(context).pop(place),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(t.commonClose),
        ),
      ],
    );
  }
}
