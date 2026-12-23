import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../../app/smooth_scroll.dart';
import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../data/minecraft_launcher_database.dart';
import '../logic/external_instance_import.dart';
import '../logic/session_stats.dart';
import '../minecraft_launcher_repository.dart';
import 'launcher_kit.dart';
import 'stats_import_dialog.dart';

String playLength(L t, Duration d) =>
    t.mcLauncherHoursMinutes(d.inHours, d.inMinutes % 60);

String _locale(BuildContext context) =>
    Localizations.localeOf(context).toLanguageTag();

/// `Dec 12, 20:15 · 1h 12m`, for picking a session out of a list.
String sessionLabel(BuildContext context, McLaunchHistoryData session) {
  final locale = _locale(context);
  final start = session.startedAt;
  final end = session.endedAt;
  final when =
      '${DateFormat.MMMd(locale).format(start)}, ${DateFormat.Hm(locale).format(start)}';
  if (end == null) return when;
  return '$when · ${playLength(L.of(context), end.difference(start))}';
}

Future<void> openActivityPage(
  BuildContext context,
  MinecraftLauncherRepository repository,
) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    settings: RouteSettings(
      arguments: LauncherRouteInfo(title: L.of(context).mcActivityTitle),
    ),
    builder: (_) => ActivityPage(repository: repository),
  ),
);

/// Everything luma knows about time spent playing: totals, a month of days,
/// the instances it went to, the sessions themselves and what was imported
/// from other launchers.
class ActivityPage extends StatefulWidget {
  const ActivityPage({super.key, required this.repository});
  final MinecraftLauncherRepository repository;

  @override
  State<ActivityPage> createState() => _ActivityPageState();
}

class _ActivityPageState extends State<ActivityPage> {
  static const _days = 30;
  static const _recent = 20;

  late final _sessions = widget.repository.watchSessions();
  late final _instances = widget.repository.watchInstances();
  late final _imported = widget.repository.watchImportedStats();

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: StreamData<List<McInstance>>(
        stream: _instances,
        builder: (context, instances) => StreamData<List<McLaunchHistoryData>>(
          stream: _sessions,
          builder: (context, rows) => StreamData<List<McImportedStat>>(
            stream: _imported,
            builder: (context, imported) {
              final stats = SessionStats.fromHistory(rows);
              if (stats.sessions.isEmpty && imported.isEmpty) {
                return Center(
                  child: LumaEmptyState(
                    icon: Icons.bar_chart_rounded,
                    title: t.mcActivityEmpty,
                    subtitle: t.mcActivityEmptyHint,
                    action: _importButton(t),
                  ),
                );
              }
              return _content(context, stats, {
                for (final instance in instances) instance.id: instance,
              }, imported);
            },
          ),
        ),
      ),
    );
  }

  Widget _importButton(L t) => IntrinsicWidth(
    child: LumaGhostButton(
      label: t.mcStatsImport,
      icon: Icons.download_rounded,
      onTap: () => showStatsImportDialog(context, widget.repository),
    ),
  );

  Future<void> _removeImported(String launcher, String name) async {
    final t = L.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.mcStatsRemoveConfirm(name)),
        content: SizedBox(
          width: lumaDialogWidth(context, 400),
          child: Text(t.mcStatsRemoveBody(name)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(t.commonCancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(t.commonRemove),
          ),
        ],
      ),
    );
    if (confirmed ?? false) {
      await widget.repository.removeImportedStats(launcher);
    }
  }

  Widget _content(
    BuildContext context,
    SessionStats stats,
    Map<String, McInstance> instances,
    List<McImportedStat> imported,
  ) {
    final luma = context.luma;
    final t = L.of(context);
    final locale = _locale(context);
    final elsewhere = imported.fold<int>(0, (sum, i) => sum + i.playTimeSeconds);
    final total = instances.values.fold<int>(
      elsewhere,
      (sum, i) => sum + i.totalPlayTimeSeconds,
    );
    final byLauncher = <String, List<McImportedStat>>{};
    for (final item in imported) {
      byLauncher.putIfAbsent(item.launcher, () => []).add(item);
    }
    final played = [
      for (final entry in stats.byInstance)
        if (instances[entry.instanceId] case final McInstance instance)
          (instance: instance, played: entry.played),
    ];
    final recent = stats.sessions
        .where((s) => instances.containsKey(s.instanceId))
        .take(_recent)
        .toList();
    final heading = TextStyle(
      color: luma.textPrimary,
      fontSize: 16,
      fontWeight: FontWeight.w700,
    );
    return SmoothScroll(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
        children: [
          McSectionTitle(
            t.mcActivityTitle,
            trailing: Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: _importButton(t),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _StatTile(
                label: t.mcActivityTotal,
                value: playLength(t, Duration(seconds: total)),
              ),
              if (elsewhere > 0 && elsewhere < total)
                _StatTile(
                  label: t.mcStatsOtherLaunchers,
                  value: playLength(t, Duration(seconds: elsewhere)),
                ),
              if (stats.sessions.isNotEmpty) ...[
                _StatTile(
                  label: t.mcActivityLast7,
                  value: playLength(t, stats.playedInLastDays(7)),
                ),
                _StatTile(
                  label: t.mcActivityStreak,
                  value: t.mcActivityDays(stats.streak),
                ),
                _StatTile(
                  label: t.mcActivityLongest,
                  value: playLength(t, stats.longest),
                ),
                _StatTile(
                  label: t.mcActivityAverage,
                  value: playLength(t, stats.average),
                ),
              ],
            ],
          ),
          if (stats.sessions.isNotEmpty) ...[
            const SizedBox(height: 24),
            Text(t.mcActivityLast30, style: heading),
            const SizedBox(height: 10),
            LumaCard(
              child: PlaytimeBars(days: stats.lastDays(_days), height: 170),
            ),
          ],
          if (played.isNotEmpty) ...[
            const SizedBox(height: 24),
            Text(t.mcActivityByInstance, style: heading),
            const SizedBox(height: 10),
            LumaCard(
              child: Column(
                children: [
                  for (final entry in played.take(8))
                    _PlayedBar(
                      icon: McInstanceIcon(
                        instance: entry.instance,
                        size: 34,
                        radius: 9,
                      ),
                      name: entry.instance.name,
                      onTap: () => openInstancePage(context, entry.instance),
                      played: entry.played,
                      share:
                          entry.played.inSeconds /
                          played.first.played.inSeconds.clamp(1, 1 << 40),
                    ),
                ],
              ),
            ),
          ],
          for (final MapEntry(key: launcher, value: items)
              in byLauncher.entries)
            ..._launcherSection(context, launcher, items, heading),
          if (recent.isNotEmpty) ...[
            const SizedBox(height: 24),
            Text(t.mcActivityRecent, style: heading),
            const SizedBox(height: 10),
            LumaCard(
              child: Column(
                children: [
                  for (final session in recent)
                    _SessionRow(
                      instance: instances[session.instanceId]!,
                      session: session,
                      when:
                          '${DateFormat.yMMMd(locale).format(session.start)}, '
                          '${DateFormat.Hm(locale).format(session.start)}',
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// What one other launcher recorded, most played instance first.
  List<Widget> _launcherSection(
    BuildContext context,
    String launcher,
    List<McImportedStat> items,
    TextStyle heading,
  ) {
    final luma = context.luma;
    final t = L.of(context);
    final locale = _locale(context);
    final name =
        ExternalLauncher.values.asNameMap()[launcher]?.displayName ?? launcher;
    final seconds = items.fold<int>(0, (sum, i) => sum + i.playTimeSeconds);
    return [
      const SizedBox(height: 18),
      Row(
        children: [
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: heading,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  playLength(t, Duration(seconds: seconds)),
                  style: TextStyle(color: luma.textSecondary, fontSize: 13),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: t.mcStatsRemove,
            iconSize: 18,
            color: luma.textMuted,
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () => _removeImported(launcher, name),
          ),
        ],
      ),
      const SizedBox(height: 4),
      LumaCard(
        child: Column(
          children: [
            for (final item in items.take(8))
              _PlayedBar(
                icon: McSquareImage(size: 34, radius: 9, seed: item.sourceKey),
                name: item.name,
                detail: switch (item.lastPlayedAt) {
                  final DateTime last => t.mcLauncherLastPlayed(
                    DateFormat.yMMMd(locale).format(last),
                  ),
                  null => null,
                },
                played: Duration(seconds: item.playTimeSeconds),
                share:
                    item.playTimeSeconds /
                    items.first.playTimeSeconds.clamp(1, 1 << 40),
              ),
          ],
        ),
      ),
    ];
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Container(
      width: 172,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: luma.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: luma.border.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: luma.textSecondary, fontSize: 13),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: luma.textPrimary,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

/// Play time per day as one bar each, with the exact figure on hover. The
/// longest day is the only one labelled.
class PlaytimeBars extends StatelessWidget {
  const PlaytimeBars({super.key, required this.days, required this.height});
  final List<({DateTime day, Duration played})> days;
  final double height;

  static const _labelSpace = 18.0;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final locale = _locale(context);
    final brand = launcherBrand(luma);
    final week = days.length <= 7;
    final most = days.fold(
      Duration.zero,
      (best, d) => d.played > best ? d.played : best,
    );
    final peak = most == Duration.zero
        ? -1
        : days.lastIndexWhere((d) => d.played == most);
    final caption = TextStyle(color: luma.textMuted, fontSize: 11);
    final plot = height - _labelSpace * 2;
    return SizedBox(
      height: height,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final slot = constraints.maxWidth / days.length;
          final bar = (slot - 2).clamp(1.0, week ? 22.0 : 18.0);
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 0,
                right: 0,
                bottom: _labelSpace,
                child: Container(height: 1, color: luma.border),
              ),
              for (var i = 0; i < days.length; i++)
                Positioned(
                  left: slot * i,
                  width: slot,
                  top: _labelSpace,
                  bottom: _labelSpace,
                  child: Tooltip(
                    message:
                        '${DateFormat.MMMEd(locale).format(days[i].day)}\n'
                        '${playLength(t, days[i].played)}',
                    waitDuration: Duration.zero,
                    child: _Bar(
                      width: bar,
                      height: most == Duration.zero
                          ? 0
                          : plot *
                                days[i].played.inSeconds /
                                most.inSeconds.clamp(1, 1 << 40),
                      color: brand.fill,
                    ),
                  ),
                ),
              if (peak >= 0)
                Positioned(
                  top: 0,
                  left: (slot * (peak + 0.5) - 35).clamp(
                    0.0,
                    (constraints.maxWidth - 70).clamp(0.0, double.infinity),
                  ),
                  width: 70,
                  child: Text(
                    playLength(t, most),
                    textAlign: TextAlign.center,
                    style: caption.copyWith(
                      color: luma.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              for (var i = 0; i < days.length; i++)
                if (week || i % 7 == (days.length - 1) % 7)
                  Positioned(
                    bottom: 0,
                    left: slot * (i + 0.5) - 30,
                    width: 60,
                    child: Text(
                      week
                          ? DateFormat.E(locale).format(days[i].day)
                          : DateFormat.MMMd(locale).format(days[i].day),
                      maxLines: 1,
                      softWrap: false,
                      textAlign: TextAlign.center,
                      style: caption,
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}

class _Bar extends StatefulWidget {
  const _Bar({required this.width, required this.height, required this.color});
  final double width;
  final double height;
  final Color color;

  @override
  State<_Bar> createState() => _BarState();
}

class _BarState extends State<_Bar> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _hovering = true),
    onExit: (_) => setState(() => _hovering = false),
    child: ColoredBox(
      color: _hovering
          ? widget.color.withValues(alpha: 0.08)
          : Colors.transparent,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Container(
          width: widget.width,
          height: widget.height == 0 ? 0 : widget.height.clamp(2.0, 4000.0),
          decoration: BoxDecoration(
            color: widget.color,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
          ),
        ),
      ),
    ),
  );
}

/// One instance's playtime against the most played one.
class _PlayedBar extends StatelessWidget {
  const _PlayedBar({
    required this.icon,
    required this.name,
    required this.played,
    required this.share,
    this.detail,
    this.onTap,
  });
  final Widget icon;
  final String name;
  final String? detail;
  final Duration played;
  final double share;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
        child: Row(
          children: [
            icon,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: luma.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (detail case final detail?) ...[
                        const SizedBox(width: 12),
                        Text(
                          detail,
                          style: TextStyle(color: luma.textMuted, fontSize: 12),
                        ),
                      ],
                      const SizedBox(width: 12),
                      Text(
                        playLength(t, played),
                        style: TextStyle(
                          color: luma.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  FractionallySizedBox(
                    widthFactor: share.clamp(0.01, 1.0),
                    child: Container(
                      height: 6,
                      decoration: BoxDecoration(
                        color: launcherBrand(luma).fill,
                        borderRadius: const BorderRadius.horizontal(
                          right: Radius.circular(4),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SessionRow extends StatelessWidget {
  const _SessionRow({
    required this.instance,
    required this.session,
    required this.when,
  });
  final McInstance instance;
  final PlaySession session;
  final String when;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => Navigator.of(
        context,
      ).push(instancePageRoute(instance)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
        child: Row(
          children: [
            McInstanceIcon(instance: instance, size: 28, radius: 8),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                instance.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: luma.textPrimary),
              ),
            ),
            const SizedBox(width: 12),
            Text(when, style: TextStyle(color: luma.textMuted, fontSize: 13)),
            SizedBox(
              width: 88,
              child: Text(
                playLength(t, session.length),
                textAlign: TextAlign.end,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
