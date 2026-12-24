import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../../game_tools/minecraft/data/skin_model.dart';
import '../data/minecraft_launcher_database.dart';
import '../logic/active_launch_registry.dart';
import '../logic/mc_textures.dart';
import '../logic/player_figure.dart';
import '../logic/quick_play.dart';
import '../logic/server_list.dart';
import '../logic/server_pinger.dart';
import '../logic/session_stats.dart';
import '../logic/wardrobe/wardrobe_mannequin.dart';
import '../logic/world_season.dart';
import '../minecraft_launcher_repository.dart';
import 'launcher_kit.dart';
import 'pixel_kit.dart';
import 'playtime_landscape.dart';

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

/// An instance's Overview tab: quiet, flat panels with the game's own pictures
/// in them. Total playtime is an experience bar and playtime per day a
/// landscape; playtime by hour/day/month and the saved multiplayer servers
/// for quick join are below them.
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

  McSkin _figure = wardrobeMannequin.value;

  static DateTime _dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  @override
  void initState() {
    super.initState();
    _sessions = _watchInstanceSessions(widget.instance.id);
    _loadServers();
    unawaited(McTextures.instance.load());
    unawaited(_loadFigure());
  }

  Future<void> _loadFigure() async {
    final skin = await PlayerFigure.of(widget.repository);
    if (mounted) setState(() => _figure = skin);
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
          newStart = DateTime(today.year, today.month, today.day - (span - 1));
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
        DateTime(
          _windowEnd.year,
          _windowEnd.month,
          _windowEnd.day - _preset.days + 1,
        );
    final initialEnd = _customRange?.end ?? _windowEnd;
    final clampedStart = initialStart.isBefore(earliest)
        ? earliest
        : initialStart;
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
              style: mcHeading(context, size: 20),
            ),
            const SizedBox(height: 4),
            Text(
              t.mcOverviewSubtitle(widget.instance.name),
              style: TextStyle(color: luma.textMuted, fontSize: 12.5),
            ),
            const SizedBox(height: 16),
            _LevelPanel(
              playtime: totalPlaytime,
              sessionCount: stats.sessionCount,
            ),
            const SizedBox(height: 14),
            _StatsGrid(stats: stats),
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
      // A long range starts at the first day played, but never gets so short
      // that a single day fills the picture.
      final shortest = DateTime(
        rangeEnd.year,
        rangeEnd.month,
        rangeEnd.day - (_DailyPreset.twoWeeks.days - 1),
      );
      final first = stats.firstDay;
      if (rangeEnd == today && first != null && first.isAfter(rawStart)) {
        rangeStart = first.isAfter(shortest) ? shortest : first;
      } else {
        rangeStart = rawStart;
      }
    }

    final days = stats.daysInRange(rangeStart, rangeEnd);
    final rangeTotal = days.fold(Duration.zero, (sum, d) => sum + d.played);
    final fmt = DateFormat.MMMd(locale);
    final dateRangeText = '${fmt.format(rangeStart)} – ${fmt.format(rangeEnd)}';
    final canStepForward = rangeEnd.isBefore(today);

    int? bestIdx;
    for (var i = 0; i < days.length; i++) {
      final best = bestIdx == null ? Duration.zero : days[bestIdx].played;
      if (days[i].played > best) bestIdx = i;
    }
    final pixel = mcPixel(context);
    final landscape = McChartLayout(
      plotHeight: 150,
      headroom: pixel * 40,
      ground: pixel * 32,
    );

    final hoveredIdx = _hoveredDaily != null && _hoveredDaily! < days.length
        ? _hoveredDaily
        : null;
    final legendLabel = hoveredIdx != null
        ? fmt.format(days[hoveredIdx].day)
        : t.mcOverviewTotal;
    final legendValue = hoveredIdx != null
        ? formatCompactPlaytime(days[hoveredIdx].played)
        : formatCompactPlaytime(rangeTotal);

    return McPanel(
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
                    style: mcHeading(context),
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
                  _ToggleButton(
                    icon: Icons.calendar_today_outlined,
                    label: t.mcOverviewPickDates,
                    active: _customRange != null,
                    onTap: () => _pickDates(stats),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 20,
            runSpacing: 6,
            children: [
              _LegendChip(
                block:
                    WorldSeason.at(days[hoveredIdx ?? days.length - 1].day) ==
                        WorldSeason.winter
                    ? 'grass_block_snow'
                    : 'grass_block_side',
                label: legendLabel,
                value: legendValue,
              ),
              if (bestIdx != null)
                _LegendChip(
                  block: 'diamond_ore',
                  label:
                      '${t.mcOverviewBestDay} · ${fmt.format(days[bestIdx].day)}',
                  value: formatCompactPlaytime(days[bestIdx].played),
                ),
            ],
          ),
          const SizedBox(height: 12),
          McBlockChart(
            layout: landscape,
            format: formatCompactPlaytime,
            scene: PlaytimeLandscapePainter(
              layout: landscape,
              days: days,
              now: widget.now ?? DateTime.now(),
              pixel: pixel,
              figure: _figure,
              bestIndex: bestIdx,
            ),
            overlay: stats.sessions.isEmpty
                ? _SkyNote(
                    title: t.mcActivityEmpty,
                    subtitle: t.mcOverviewNoHistoryHint,
                  )
                : null,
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

    const bars = McChartLayout(plotHeight: 160, headroom: 8, ground: 1);

    int? peakIndex;
    var best = Duration.zero;
    for (var i = 0; i < values.length; i++) {
      if (values[i] > best) {
        best = values[i];
        peakIndex = i;
      }
    }

    final hoveredIdx = _hoveredBucket != null && _hoveredBucket! < values.length
        ? _hoveredBucket
        : null;
    final focusIdx = hoveredIdx ?? peakIndex;
    final onPeak = focusIdx != null && focusIdx == peakIndex;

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

    return McPanel(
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
                  Text(title, style: mcHeading(context)),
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
            child: _LegendChip(
              color: PlaytimeBarsPainter.colorOf(luma.accent, best: onPeak),
              label: legendLabel,
              value: legendValue,
            ),
          ),
          const SizedBox(height: 12),
          McBlockChart(
            layout: bars,
            format: formatCompactPlaytime,
            scene: PlaytimeBarsPainter(
              layout: bars,
              values: values,
              accent: luma.accent,
              line: luma.border,
              peakIndex: peakIndex,
            ),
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
    return McPanel(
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
                      style: mcHeading(context),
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
            SizedBox(
              height: 190,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.dns_outlined, size: 26, color: luma.textMuted),
                    const SizedBox(height: 12),
                    Text(
                      t.mcOverviewNoServers,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      t.mcOverviewNoServersHint,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: luma.textMuted, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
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

/// Total playtime as experience: a minute is a point, and the levels cost
/// what they cost in the game.
class _LevelPanel extends StatelessWidget {
  const _LevelPanel({required this.playtime, required this.sessionCount});

  final Duration playtime;
  final int sessionCount;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final level = PlaytimeLevel.of(playtime);
    final luma = context.luma;
    final small = TextStyle(color: luma.textMuted, fontSize: 12.5);
    return McPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const McItemPicture(
                item: 'experience_bottle',
                icon: Icons.auto_awesome_rounded,
                scale: 3,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.mcActivityTotal, style: small),
                    const SizedBox(height: 2),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.end,
                      spacing: 10,
                      children: [
                        Text(
                          formatCompactPlaytime(playtime),
                          style: mcFigure(context, size: 32),
                        ),
                        if (sessionCount > 0)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 5),
                            child: Text(
                              t.mcOverviewOverSessions(sessionCount),
                              style: small,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 12,
            children: [
              Text(
                t.mcOverviewLevel(level.level),
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                t.mcOverviewToLevel(
                  formatCompactPlaytime(level.toNext),
                  level.level + 1,
                ),
                style: small,
              ),
            ],
          ),
          const SizedBox(height: 8),
          McExperienceBar(progress: level.progress),
        ],
      ),
    );
  }
}

class _StatsGrid extends StatelessWidget {
  const _StatsGrid({required this.stats});

  final SessionStats stats;

  static const _gap = 12.0;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final cards = [
      _StatCard(
        item: 'oak_door',
        icon: Icons.door_front_door_rounded,
        label: t.mcOverviewSessions,
        value: '${stats.sessionCount}',
      ),
      _StatCard(
        item: 'clock_00',
        icon: Icons.schedule_rounded,
        label: t.mcOverviewAvgSession,
        value: formatCompactPlaytime(stats.average),
      ),
      _StatCard(
        item: 'diamond_pickaxe',
        icon: Icons.hardware_rounded,
        label: t.mcActivityLongest,
        value: formatCompactPlaytime(stats.longest),
      ),
      _StatCard(
        item: 'blaze_powder',
        icon: Icons.local_fire_department_rounded,
        label: t.mcOverviewDayStreak,
        value: '${stats.streak}d',
      ),
      _StatCard(
        item: 'nether_star',
        icon: Icons.star_rounded,
        label: t.mcOverviewBestStreak,
        value: '${stats.bestStreak}d',
      ),
      _StatCard(
        item: 'writable_book',
        icon: Icons.menu_book_rounded,
        label: t.mcOverviewDaysPlayed,
        value: '${stats.daysPlayed}',
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 1140
            ? 6
            : constraints.maxWidth >= 600
            ? 3
            : 2;
        return Column(
          children: [
            for (var i = 0; i < cards.length; i += columns) ...[
              if (i > 0) const SizedBox(height: _gap),
              Row(
                children: [
                  for (var j = i; j < i + columns; j++) ...[
                    if (j > i) const SizedBox(width: _gap),
                    Expanded(child: cards[j]),
                  ],
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.item,
    required this.icon,
    required this.label,
    required this.value,
  });

  final String item;
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return McPanel(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          McItemPicture(item: item, icon: icon),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(value, style: mcFigure(context)),
                ),
                const SizedBox(height: 1),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: luma.textMuted, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// What a block or a colour in a chart stands for.
class _LegendChip extends StatelessWidget {
  const _LegendChip({
    required this.label,
    required this.value,
    this.block,
    this.color,
  }) : assert(block != null || color != null);

  final String? block;
  final Color? color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (block case final String block)
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: ListenableBuilder(
              listenable: McTextures.instance,
              builder: (context, _) => RawImage(
                image: McTextures.instance.block(block),
                width: mcPixel(context) * 8,
                height: mcPixel(context) * 8,
                fit: BoxFit.fill,
                filterQuality: FilterQuality.none,
              ),
            ),
          )
        else
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: luma.textSecondary, fontSize: 12),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          value,
          style: TextStyle(
            color: luma.textPrimary,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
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
    return McFlatButton(
      tooltip: tooltip,
      onTap: onTap,
      padding: EdgeInsets.zero,
      minSize: const Size.square(30),
      child: Icon(
        icon,
        size: 16,
        color: onTap != null
            ? luma.textSecondary
            : luma.textMuted.withValues(alpha: 0.4),
      ),
    );
  }
}

/// Choices side by side on one track, with the chosen one filled in.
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
  Widget build(BuildContext context) => DecoratedBox(
    decoration: ShapeDecoration(
      color: context.luma.background,
      shape: context.lumaDecor.pillShape(),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (value, label) in items)
          _ToggleButton(
            label: label,
            active: selected == value,
            onTap: () => onSelect(value),
          ),
      ],
    ),
  );
}

class _ToggleButton extends StatelessWidget {
  const _ToggleButton({
    required this.label,
    required this.active,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final color = active ? luma.textPrimary : luma.textSecondary;
    return McFlatButton(
      onTap: onTap,
      fill: active ? luma.accentSubtle : null,
      minSize: const Size(0, 30),
      padding: const EdgeInsets.symmetric(horizontal: 11),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: active ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

/// Words in the sky of a landscape where nothing was played yet.
class _SkyNote extends StatelessWidget {
  const _SkyNote({required this.title, required this.subtitle});
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    decoration: BoxDecoration(
      color: const Color(0x99000000),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          textAlign: TextAlign.center,
          style: mcHeading(context).copyWith(color: Colors.white),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Color(0xFFE0E0E0), fontSize: 12.5),
        ),
      ],
    ),
  );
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
    final latency = online ? status!.latency ?? Duration.zero : null;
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
            size: 36,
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
                      Tooltip(
                        message: latency == null
                            ? statusText
                            : '${latency.inMilliseconds} ms',
                        child: McPingBars(latency: latency),
                      ),
                      const SizedBox(width: 6),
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
          McFlatButton(
            onTap: disabled ? null : onJoin,
            fill: disabled ? luma.surfaceHover : luma.accent,
            minSize: const Size(0, 30),
            child: Text(
              t.mcOverviewJoinServer,
              style: TextStyle(
                color: disabled ? luma.textMuted : luma.onAccent,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
