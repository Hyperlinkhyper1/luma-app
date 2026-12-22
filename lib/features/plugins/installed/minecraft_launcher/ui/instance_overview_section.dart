import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/minecraft_launcher_database.dart';
import '../logic/active_launch_registry.dart';
import '../logic/quick_play.dart';
import '../logic/server_list.dart';
import '../logic/server_pinger.dart';
import '../logic/session_stats.dart';
import '../minecraft_launcher_repository.dart';
import 'launcher_kit.dart';

/// Compact duration label like `0m`, `45s`, `5m`, `1h 20m`, `2h`.
String formatCompactPlaytime(Duration duration) {
  if (duration <= Duration.zero) return '0m';
  if (duration.inMinutes < 1) return '${duration.inSeconds}s';
  final hours = duration.inHours;
  final minutes = duration.inMinutes % 60;
  if (hours == 0) return '${minutes}m';
  if (minutes == 0) return '${hours}h';
  return '${hours}h ${minutes}m';
}

enum _DailyPreset {
  twoWeeks(14),
  oneMonth(30),
  threeMonths(90);

  const _DailyPreset(this.days);
  final int days;
}

enum _BucketMode { hour, day, month }

/// An instance's Overview tab: summary stat cards, interactive Daily playtime
/// chart with range/date controls, Playtime by hour/day/month breakdown, and
/// saved multiplayer servers for quick join.
class InstanceOverviewSection extends StatefulWidget {
  const InstanceOverviewSection({
    super.key,
    required this.instance,
    required this.repository,
    this.now,
  });

  final McInstance instance;
  final MinecraftLauncherRepository repository;

  /// Clock override for deterministic tests.
  final DateTime? now;

  @override
  State<InstanceOverviewSection> createState() =>
      _InstanceOverviewSectionState();
}

class _InstanceOverviewSectionState extends State<InstanceOverviewSection> {
  late Stream<List<McLaunchHistoryData>> _sessions;

  _DailyPreset _preset = _DailyPreset.twoWeeks;
  late DateTime _windowEnd = _dayOnly(widget.now ?? DateTime.now());
  DateTimeRange? _customRange;
  int? _hoveredDaily;

  _BucketMode _bucketMode = _BucketMode.day;
  int? _hoveredBucket;

  List<McSavedServer> _servers = const [];
  final Map<String, McServerStatus?> _serverStatus = {};
  final Set<String> _pinging = {};
  bool _serversLoaded = false;
  int _serverLoadToken = 0;

  static DateTime _dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  @override
  void initState() {
    super.initState();
    _sessions = _watchInstanceSessions(widget.instance.id);
    _loadServers();
  }

  @override
  void didUpdateWidget(InstanceOverviewSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.instance.id != widget.instance.id ||
        oldWidget.repository != widget.repository) {
      _sessions = _watchInstanceSessions(widget.instance.id);
      _hoveredDaily = null;
      _hoveredBucket = null;
      _loadServers();
    }
  }

  Stream<List<McLaunchHistoryData>> _watchInstanceSessions(String instanceId) =>
      widget.repository.watchSessions().map(
        (rows) => [
          for (final row in rows)
            if (row.instanceId == instanceId) row,
        ],
      );

  Future<void> _loadServers({bool forcePing = false}) async {
    final token = ++_serverLoadToken;
    List<McSavedServer> servers;
    try {
      servers = await ServerListReader.read(widget.instance.id);
    } catch (_) {
      servers = const [];
    }
    if (!mounted || token != _serverLoadToken) return;
    setState(() {
      _servers = servers;
      _serversLoaded = true;
      if (forcePing) _serverStatus.clear();
    });
    for (final server in servers) {
      unawaited(_pingServer(server.address, token, force: forcePing));
    }
  }

  Future<void> _pingServer(
    String address,
    int token, {
    bool force = false,
  }) async {
    if (_pinging.contains(address)) return;
    _pinging.add(address);
    try {
      final status = force
          ? await ServerPinger.ping(address)
          : await ServerPinger.cached(address);
      if (!mounted || token != _serverLoadToken) return;
      setState(() => _serverStatus[address] = status);
    } catch (_) {
      if (!mounted || token != _serverLoadToken) return;
      setState(() => _serverStatus[address] = null);
    } finally {
      _pinging.remove(address);
    }
  }

  DateTime get _today => _dayOnly(widget.now ?? DateTime.now());

  void _selectPreset(_DailyPreset preset) {
    setState(() {
      _preset = preset;
      _customRange = null;
      _windowEnd = _today;
      _hoveredDaily = null;
    });
  }

  void _stepPeriod(int direction) {
    final today = _today;
    setState(() {
      _hoveredDaily = null;
      if (_customRange case final range?) {
        final span = range.end.difference(range.start).inDays + 1;
        var newStart = DateTime(
          range.start.year,
          range.start.month,
          range.start.day + direction * span,
        );
        var newEnd = DateTime(
          range.end.year,
          range.end.month,
          range.end.day + direction * span,
        );
        if (newEnd.isAfter(today)) {
          newEnd = today;
          newStart = DateTime(
            today.year,
            today.month,
            today.day - (span - 1),
          );
        }
        _customRange = DateTimeRange(start: newStart, end: newEnd);
      } else {
        final shifted = DateTime(
          _windowEnd.year,
          _windowEnd.month,
          _windowEnd.day + direction * _preset.days,
        );
        _windowEnd = shifted.isAfter(today) ? today : shifted;
      }
    });
  }

  Future<void> _pickDates(SessionStats stats) async {
    final today = _today;
    final first = stats.firstDay;
    final earliest = first != null && first.isBefore(DateTime(today.year - 2))
        ? first
        : DateTime(today.year - 2, today.month, today.day);
    final initialStart =
        _customRange?.start ??
        DateTime(_windowEnd.year, _windowEnd.month, _windowEnd.day - _preset.days + 1);
    final initialEnd = _customRange?.end ?? _windowEnd;
    final clampedStart = initialStart.isBefore(earliest) ? earliest : initialStart;
    final clampedEnd = initialEnd.isAfter(today) ? today : initialEnd;
    final picked = await showDateRangePicker(
      context: context,
      firstDate: earliest,
      lastDate: today,
      initialDateRange: DateTimeRange(
        start: clampedStart.isAfter(clampedEnd) ? clampedEnd : clampedStart,
        end: clampedEnd,
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _customRange = DateTimeRange(
        start: _dayOnly(picked.start),
        end: _dayOnly(picked.end),
      );
      _hoveredDaily = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return StreamData<List<McLaunchHistoryData>>(
      stream: _sessions,
      builder: (context, rows) {
        final stats = SessionStats.fromHistory(rows, now: widget.now);
        final totalPlaytime = stats.total > Duration.zero
            ? stats.total
            : Duration(seconds: widget.instance.totalPlayTimeSeconds);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              t.mcLauncherTabOverview,
              style: TextStyle(
                color: luma.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              t.mcOverviewSubtitle(widget.instance.name),
              style: TextStyle(color: luma.textMuted, fontSize: 12.5),
            ),
            const SizedBox(height: 16),
            _StatsGrid(stats: stats, totalPlaytime: totalPlaytime),
            const SizedBox(height: 14),
            _buildDailyCard(context, stats),
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, constraints) {
                final bucketCard = _buildBucketCard(context, stats);
                final serversCard = _buildServersCard(context);
                if (constraints.maxWidth < 820) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      bucketCard,
                      const SizedBox(height: 14),
                      serversCard,
                    ],
                  );
                }
                return IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: bucketCard),
                      const SizedBox(width: 14),
                      Expanded(child: serversCard),
                    ],
                  ),
                );
              },
            ),
          ],
        );
      },
    );
  }

  Widget _buildDailyCard(BuildContext context, SessionStats stats) {
    final luma = context.luma;
    final t = L.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final today = _today;

    late final DateTime rangeStart;
    late final DateTime rangeEnd;
    if (_customRange case final custom?) {
      rangeStart = _dayOnly(custom.start);
      rangeEnd = _dayOnly(custom.end);
    } else {
      rangeEnd = _windowEnd;
      final rawStart = DateTime(
        rangeEnd.year,
        rangeEnd.month,
        rangeEnd.day - (_preset.days - 1),
      );
      final first = stats.firstDay;
      if (rangeEnd == today &&
          first != null &&
          first.isAfter(rawStart) &&
          !first.isAfter(today)) {
        rangeStart = first;
      } else {
        rangeStart = rawStart;
      }
    }

    final days = stats.daysInRange(rangeStart, rangeEnd);
    final rangeTotal = days.fold(Duration.zero, (sum, d) => sum + d.played);
    final fmt = DateFormat.MMMd(locale);
    final dateRangeText = '${fmt.format(rangeStart)} – ${fmt.format(rangeEnd)}';
    final canStepForward = rangeEnd.isBefore(today);

    final hoveredIdx =
        _hoveredDaily != null && _hoveredDaily! < days.length
        ? _hoveredDaily
        : null;
    final legendLabel = hoveredIdx != null
        ? fmt.format(days[hoveredIdx].day)
        : t.mcOverviewTotal;
    final legendValue = hoveredIdx != null
        ? formatCompactPlaytime(days[hoveredIdx].played)
        : formatCompactPlaytime(rangeTotal);

    return _OverviewCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.mcOverviewDailyPlaytime,
                    style: TextStyle(
                      color: luma.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${formatCompactPlaytime(rangeTotal)} · $dateRangeText',
                    style: TextStyle(color: luma.textMuted, fontSize: 12),
                  ),
                ],
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _MiniIconButton(
                    icon: Icons.keyboard_double_arrow_left_rounded,
                    tooltip: t.mcOverviewPrevPeriod,
                    onTap: () => _stepPeriod(-1),
                  ),
                  _MiniIconButton(
                    icon: Icons.keyboard_double_arrow_right_rounded,
                    tooltip: t.mcOverviewNextPeriod,
                    onTap: canStepForward ? () => _stepPeriod(1) : null,
                  ),
                  _SegmentedPill<_DailyPreset>(
                    selected: _customRange == null ? _preset : null,
                    items: [
                      (_DailyPreset.twoWeeks, t.mcOverviewRange2w),
                      (_DailyPreset.oneMonth, t.mcOverviewRange1m),
                      (_DailyPreset.threeMonths, t.mcOverviewRange3m),
                    ],
                    onSelect: _selectPreset,
                  ),
                  _DateRangeButton(
                    label: t.mcOverviewPickDates,
                    active: _customRange != null,
                    onTap: () => _pickDates(stats),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: _LegendChip(label: legendLabel, value: legendValue),
          ),
          const SizedBox(height: 12),
          if (stats.sessions.isEmpty)
            _EmptyChartArea(
              height: 175,
              title: t.mcActivityEmpty,
              subtitle: t.mcOverviewNoHistoryHint,
            )
          else
            _OverviewBarChart(
              height: 185,
              values: [for (final d in days) d.played],
              labels: [for (final d in days) fmt.format(d.day)],
              tooltips: [
                for (final d in days)
                  '${DateFormat.MMMEd(locale).format(d.day)}\n'
                  '${formatCompactPlaytime(d.played)}',
              ],
              labelStep: _dailyLabelStep(days.length),
              hoveredIndex: hoveredIdx,
              onHover: (i) {
                if (_hoveredDaily != i) setState(() => _hoveredDaily = i);
              },
            ),
        ],
      ),
    );
  }

  static int _dailyLabelStep(int count) {
    if (count <= 7) return 1;
    if (count <= 16) return 2;
    if (count <= 35) return 5;
    return 14;
  }

  Widget _buildBucketCard(BuildContext context, SessionStats stats) {
    final luma = context.luma;
    final t = L.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();

    final List<Duration> values;
    final List<String> shortLabels;
    final List<String> fullLabels;
    final int labelStep;
    final String title;
    final String emptySubtitle;

    switch (_bucketMode) {
      case _BucketMode.hour:
        values = stats.byHour;
        shortLabels = [for (var h = 0; h < 24; h++) '$h'];
        fullLabels = [
          for (var h = 0; h < 24; h++) '${h.toString().padLeft(2, '0')}:00',
        ];
        labelStep = 4;
        title = t.mcOverviewPlaytimeByHour;
        emptySubtitle = t.mcOverviewPlaytimeByHourHint;
      case _BucketMode.day:
        values = stats.byWeekday;
        // 2026-01-05 is a Monday.
        shortLabels = [
          for (var i = 0; i < 7; i++)
            DateFormat.E(locale).format(DateTime(2026, 1, 5 + i)),
        ];
        fullLabels = [
          for (var i = 0; i < 7; i++)
            DateFormat.EEEE(locale).format(DateTime(2026, 1, 5 + i)),
        ];
        labelStep = 1;
        title = t.mcOverviewPlaytimeByDay;
        emptySubtitle = t.mcOverviewPlaytimeByDayHint;
      case _BucketMode.month:
        values = stats.byMonth;
        shortLabels = [
          for (var m = 1; m <= 12; m++)
            DateFormat.MMM(locale).format(DateTime(2026, m)),
        ];
        fullLabels = [
          for (var m = 1; m <= 12; m++)
            DateFormat.MMMM(locale).format(DateTime(2026, m)),
        ];
        labelStep = 2;
        title = t.mcOverviewPlaytimeByMonth;
        emptySubtitle = t.mcOverviewPlaytimeByMonthHint;
    }

    int? peakIndex;
    var best = Duration.zero;
    for (var i = 0; i < values.length; i++) {
      if (values[i] > best) {
        best = values[i];
        peakIndex = i;
      }
    }

    final hoveredIdx =
        _hoveredBucket != null && _hoveredBucket! < values.length
        ? _hoveredBucket
        : null;
    final focusIdx = hoveredIdx ?? peakIndex;

    final String subtitle;
    final String legendLabel;
    final String legendValue;
    if (focusIdx != null) {
      final full = fullLabels[focusIdx];
      subtitle = t.mcOverviewEveryPeriodAdded(full);
      legendLabel = _bucketMode == _BucketMode.day
          ? t.mcOverviewAllWeekdays(full)
          : full;
      legendValue = formatCompactPlaytime(values[focusIdx]);
    } else {
      subtitle = emptySubtitle;
      legendLabel = t.mcOverviewTotal;
      legendValue = '0m';
    }

    return _OverviewCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: luma.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(color: luma.textMuted, fontSize: 12),
                  ),
                ],
              ),
              _SegmentedPill<_BucketMode>(
                selected: _bucketMode,
                items: [
                  (_BucketMode.hour, t.mcOverviewBucketHour),
                  (_BucketMode.day, t.mcOverviewBucketDay),
                  (_BucketMode.month, t.mcOverviewBucketMonth),
                ],
                onSelect: (mode) => setState(() {
                  _bucketMode = mode;
                  _hoveredBucket = null;
                }),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: _LegendChip(label: legendLabel, value: legendValue),
          ),
          const SizedBox(height: 12),
          if (stats.sessions.isEmpty)
            _EmptyChartArea(
              height: 155,
              title: t.mcActivityEmpty,
              subtitle: emptySubtitle,
            )
          else
            _OverviewBarChart(
              height: 155,
              values: values,
              labels: shortLabels,
              tooltips: [
                for (var i = 0; i < values.length; i++)
                  '${fullLabels[i]}\n${formatCompactPlaytime(values[i])}',
              ],
              labelStep: labelStep,
              hoveredIndex: hoveredIdx,
              onHover: (i) {
                if (_hoveredBucket != i) setState(() => _hoveredBucket = i);
              },
            ),
        ],
      ),
    );
  }

  Widget _buildServersCard(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return _OverviewCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.minecraftLauncherTabServers,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      t.mcOverviewServersSubtitle(_servers.length),
                      style: TextStyle(color: luma.textMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              _MiniIconButton(
                icon: Icons.refresh_rounded,
                tooltip: t.commonTryAgain,
                onTap: () => _loadServers(forcePing: true),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (!_serversLoaded || _servers.isEmpty)
            _EmptyChartArea(
              height: 190,
              title: t.mcOverviewNoServers,
              subtitle: t.mcOverviewNoServersHint,
            )
          else
            ListenableBuilder(
              listenable: ActiveLaunchRegistry.instance,
              builder: (context, _) {
                final running = ActiveLaunchRegistry.instance.isRunning(
                  widget.instance.id,
                );
                return Column(
                  children: [
                    for (var i = 0; i < math.min(_servers.length, 6); i++) ...[
                      if (i > 0)
                        Divider(
                          height: 1,
                          color: luma.border.withValues(alpha: 0.6),
                        ),
                      _ServerRow(
                        server: _servers[i],
                        status: _serverStatus[_servers[i].address],
                        hasStatus: _serverStatus.containsKey(
                          _servers[i].address,
                        ),
                        disabled: running,
                        onJoin: () => playInstance(
                          context,
                          widget.repository,
                          widget.instance,
                          quickPlay: QuickPlayServer(_servers[i].address),
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}

class _StatsGrid extends StatelessWidget {
  const _StatsGrid({required this.stats, required this.totalPlaytime});

  final SessionStats stats;
  final Duration totalPlaytime;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    const gap = 12.0;

    final totalCard = _StatCard(
      label: t.mcActivityTotal,
      value: formatCompactPlaytime(totalPlaytime),
      inlineNote: stats.sessionCount > 0
          ? t.mcOverviewOverSessions(stats.sessionCount)
          : null,
      highlighted: true,
    );
    final sessionsCard = _StatCard(
      label: t.mcOverviewSessions,
      value: '${stats.sessionCount}',
    );
    final avgCard = _StatCard(
      label: t.mcOverviewAvgSession,
      value: formatCompactPlaytime(stats.average),
    );
    final longestCard = _StatCard(
      label: t.mcActivityLongest,
      value: formatCompactPlaytime(stats.longest),
    );
    final streakCard = _StatCard(
      label: t.mcOverviewDayStreak,
      value: '${stats.streak}d',
    );
    final bestStreakCard = _StatCard(
      label: t.mcOverviewBestStreak,
      value: '${stats.bestStreak}d',
    );
    final daysPlayedCard = _StatCard(
      label: t.mcOverviewDaysPlayed,
      value: '${stats.daysPlayed}',
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 720) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              totalCard,
              const SizedBox(height: gap),
              Row(
                children: [
                  Expanded(child: sessionsCard),
                  const SizedBox(width: gap),
                  Expanded(child: avgCard),
                ],
              ),
              const SizedBox(height: gap),
              Row(
                children: [
                  Expanded(child: longestCard),
                  const SizedBox(width: gap),
                  Expanded(child: streakCard),
                ],
              ),
              const SizedBox(height: gap),
              Row(
                children: [
                  Expanded(child: bestStreakCard),
                  const SizedBox(width: gap),
                  Expanded(child: daysPlayedCard),
                ],
              ),
            ],
          );
        }

        final colWidth = (constraints.maxWidth - gap * 3) / 4;
        final spanTwoWidth = colWidth * 2 + gap;
        return Column(
          children: [
            Row(
              children: [
                SizedBox(width: spanTwoWidth, child: totalCard),
                const SizedBox(width: gap),
                SizedBox(width: colWidth, child: sessionsCard),
                const SizedBox(width: gap),
                SizedBox(width: colWidth, child: avgCard),
              ],
            ),
            const SizedBox(height: gap),
            Row(
              children: [
                SizedBox(width: colWidth, child: longestCard),
                const SizedBox(width: gap),
                SizedBox(width: colWidth, child: streakCard),
                const SizedBox(width: gap),
                SizedBox(width: colWidth, child: bestStreakCard),
                const SizedBox(width: gap),
                SizedBox(width: colWidth, child: daysPlayedCard),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    this.inlineNote,
    this.highlighted = false,
  });

  final String label;
  final String value;
  final String? inlineNote;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final fill = highlighted
        ? Color.alphaBlend(luma.accent.withValues(alpha: 0.08), luma.surface)
        : luma.surface;
    final borderColor = highlighted
        ? luma.accent.withValues(alpha: 0.48)
        : luma.border;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: luma.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
              if (inlineNote != null) ...[
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    inlineNote!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: luma.textMuted, fontSize: 12),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _OverviewCard extends StatelessWidget {
  const _OverviewCard({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: luma.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: luma.border),
      ),
      child: child,
    );
  }
}

class _LegendChip extends StatelessWidget {
  const _LegendChip({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: luma.background,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: luma.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: luma.accent,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 7),
          Text(
            label,
            style: TextStyle(color: luma.textSecondary, fontSize: 11.5),
          ),
          const SizedBox(width: 6),
          Text(
            value,
            style: TextStyle(
              color: luma.textPrimary,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniIconButton extends StatelessWidget {
  const _MiniIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final enabled = onTap != null;
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 350),
      child: Material(
        color: luma.background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(7),
          side: BorderSide(color: luma.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 28,
            height: 28,
            child: Icon(
              icon,
              size: 16,
              color: enabled
                  ? luma.textSecondary
                  : luma.textMuted.withValues(alpha: 0.4),
            ),
          ),
        ),
      ),
    );
  }
}

class _SegmentedPill<T> extends StatelessWidget {
  const _SegmentedPill({
    required this.selected,
    required this.items,
    required this.onSelect,
  });

  final T? selected;
  final List<(T, String)> items;
  final ValueChanged<T> onSelect;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: luma.background,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: luma.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (value, label) in items)
            _SegmentedItem(
              label: label,
              selected: selected == value,
              onTap: () => onSelect(value),
            ),
        ],
      ),
    );
  }
}

class _SegmentedItem extends StatelessWidget {
  const _SegmentedItem({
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
      color: selected ? luma.surfaceHover : Colors.transparent,
      borderRadius: BorderRadius.circular(6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? luma.textPrimary : luma.textMuted,
              fontSize: 12,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

class _DateRangeButton extends StatelessWidget {
  const _DateRangeButton({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Material(
      color: active
          ? Color.alphaBlend(luma.accent.withValues(alpha: 0.12), luma.background)
          : luma.background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(
          color: active ? luma.accent.withValues(alpha: 0.6) : luma.border,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.calendar_today_outlined,
                size: 13,
                color: active ? luma.textPrimary : luma.textSecondary,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: active ? luma.textPrimary : luma.textSecondary,
                  fontSize: 12,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyChartArea extends StatelessWidget {
  const _EmptyChartArea({
    required this.height,
    required this.title,
    required this.subtitle,
  });

  final double height;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return SizedBox(
      height: height,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              style: TextStyle(
                color: luma.textSecondary,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(color: luma.textMuted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

/// Interactive bar chart with Y-axis duration ticks, horizontal gridlines,
/// hover highlighting, and auto-spaced X-axis labels.
class _OverviewBarChart extends StatelessWidget {
  const _OverviewBarChart({
    required this.height,
    required this.values,
    required this.labels,
    required this.tooltips,
    required this.labelStep,
    required this.hoveredIndex,
    required this.onHover,
  });

  final double height;
  final List<Duration> values;
  final List<String> labels;
  final List<String> tooltips;
  final int labelStep;
  final int? hoveredIndex;
  final ValueChanged<int?> onHover;

  static const _yAxisWidth = 42.0;
  static const _xAxisHeight = 24.0;
  static const _topPad = 6.0;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final maxDuration = values.fold(
      Duration.zero,
      (best, d) => d > best ? d : best,
    );
    final midDuration = Duration(seconds: maxDuration.inSeconds ~/ 2);
    final plotHeight = height - _xAxisHeight - _topPad;
    final tickStyle = TextStyle(color: luma.textMuted, fontSize: 10.5);
    final gridColor = luma.border.withValues(alpha: 0.45);

    return SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: _yAxisWidth,
            child: Padding(
              padding: const EdgeInsets.only(
                top: _topPad,
                bottom: _xAxisHeight,
                right: 8,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    formatCompactPlaytime(maxDuration),
                    maxLines: 1,
                    overflow: TextOverflow.fade,
                    softWrap: false,
                    style: tickStyle,
                  ),
                  Text(
                    formatCompactPlaytime(midDuration),
                    maxLines: 1,
                    overflow: TextOverflow.fade,
                    softWrap: false,
                    style: tickStyle,
                  ),
                  Text('0m', style: tickStyle),
                ],
              ),
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final count = values.length;
                if (count == 0) return const SizedBox.shrink();
                final width = constraints.maxWidth;
                final slot = width / count;
                final gap = count == 1
                    ? 0.0
                    : (slot * 0.18).clamp(2.0, 12.0);
                final barWidth = math.max(1.0, slot - gap);

                return MouseRegion(
                  onExit: (_) => onHover(null),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      for (final frac in const [0.0, 0.5, 1.0])
                        Positioned(
                          left: 0,
                          right: 0,
                          top: _topPad + plotHeight * frac,
                          child: Container(height: 1, color: gridColor),
                        ),
                      for (var i = 0; i < count; i++)
                        Positioned(
                          left: slot * i,
                          width: slot,
                          top: _topPad,
                          height: plotHeight,
                          child: MouseRegion(
                            onEnter: (_) => onHover(i),
                            child: Tooltip(
                              message: tooltips[i],
                              waitDuration: const Duration(milliseconds: 120),
                              child: _ChartBarSlot(
                                barWidth: barWidth,
                                heightFraction: maxDuration <= Duration.zero
                                    ? 0
                                    : values[i].inSeconds /
                                        maxDuration.inSeconds,
                                plotHeight: plotHeight,
                                hovered: hoveredIndex == i,
                                dimmed:
                                    hoveredIndex != null && hoveredIndex != i,
                                accent: luma.accent,
                              ),
                            ),
                          ),
                        ),
                      for (var i = 0; i < count; i++)
                        if (_showLabel(i, count, labelStep))
                          Positioned(
                            bottom: 0,
                            left: (slot * (i + 0.5) - 32).clamp(
                              0.0,
                              math.max(0.0, width - 64),
                            ),
                            width: 64,
                            child: Text(
                              labels[i],
                              maxLines: 1,
                              softWrap: false,
                              overflow: TextOverflow.fade,
                              textAlign: TextAlign.center,
                              style: tickStyle.copyWith(
                                color: hoveredIndex == i
                                    ? luma.textPrimary
                                    : luma.textMuted,
                              ),
                            ),
                          ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  static bool _showLabel(int i, int count, int step) {
    if (count == 1) return true;
    if (step <= 1) return true;
    return i % step == 0;
  }
}

class _ChartBarSlot extends StatelessWidget {
  const _ChartBarSlot({
    required this.barWidth,
    required this.heightFraction,
    required this.plotHeight,
    required this.hovered,
    required this.dimmed,
    required this.accent,
  });

  final double barWidth;
  final double heightFraction;
  final double plotHeight;
  final bool hovered;
  final bool dimmed;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final barHeight = heightFraction <= 0
        ? 0.0
        : (plotHeight * heightFraction).clamp(3.0, plotHeight);
    final fill = hovered
        ? Color.lerp(accent, Colors.white, 0.14)!
        : dimmed
        ? accent.withValues(alpha: 0.55)
        : accent;
    return ColoredBox(
      color: hovered ? accent.withValues(alpha: 0.06) : Colors.transparent,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          width: barWidth,
          height: barHeight,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
          ),
        ),
      ),
    );
  }
}

class _ServerRow extends StatelessWidget {
  const _ServerRow({
    required this.server,
    required this.status,
    required this.hasStatus,
    required this.disabled,
    required this.onJoin,
  });

  final McSavedServer server;
  final McServerStatus? status;
  final bool hasStatus;
  final bool disabled;
  final VoidCallback onJoin;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final online = status != null;
    final statusText = !hasStatus
        ? null
        : online
        ? (status!.online != null && status!.max != null
              ? '${status!.online}/${status!.max}'
              : t.mcLauncherServerOnline)
        : t.mcLauncherServerOffline;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          McSquareImage(
            size: 34,
            radius: 8,
            seed: server.address,
            bytes: server.icon ?? status?.favicon,
            fallbackIcon: Icons.dns_rounded,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  server.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 1),
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        server.address,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: luma.textMuted, fontSize: 11.5),
                      ),
                    ),
                    if (statusText != null) ...[
                      const SizedBox(width: 8),
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: online ? luma.success : luma.textMuted,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        statusText,
                        style: TextStyle(
                          color: online ? luma.textSecondary : luma.textMuted,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Material(
            color: disabled
                ? luma.border.withValues(alpha: 0.4)
                : luma.accent.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(7),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: disabled ? null : onJoin,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 6,
                ),
                child: Text(
                  t.mcOverviewJoinServer,
                  style: TextStyle(
                    color: disabled ? luma.textMuted : luma.accent,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
