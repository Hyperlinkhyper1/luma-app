import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../../app/widgets.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../spotify_history.dart';
import '../spotify_models.dart';
import '../spotify_repository.dart';
import '../spotify_scope.dart';
import '../spotify_stats.dart';
import 'account_shared.dart';
import 'spotify_connect_dialog.dart';
import 'spotify_dialogs.dart';
import 'spotify_widgets.dart';

/// Everything about the user's listening on one page: the imported history,
/// carried on by the connected account. Either one is enough on its own.
class SpotifyTab extends StatefulWidget {
  const SpotifyTab({super.key});

  @override
  State<SpotifyTab> createState() => _SpotifyTabState();
}

class _SpotifyTabState extends State<SpotifyTab> {
  static const _gap = 16.0;

  bool _picking = false;
  String _period = SpotifyPeriod.all;
  SpotifySort _sort = SpotifySort.time;

  /// The stats on screen, which stay there while the next ones load.
  SpotifyStats? _stats;

  SpotifyHistory? _rememberedFor;
  DateTime? _rememberedOn;
  List<SpotifyMemory> _memories = const [];

  Future<void> _importHistory(
    SpotifyRepository repository, {
    bool replace = true,
  }) async {
    final t = L.of(context);
    setState(() => _picking = true);
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['zip', 'json'],
        allowMultiple: true,
      );
      if (result == null || result.files.isEmpty || !mounted) return;
      final files = <({Uint8List bytes, bool zip})>[];
      for (final file in result.files) {
        if (file.size > SpotifyHistory.maxFileBytes) {
          throw const FormatException();
        }
        files.add((
          bytes: await file.xFile.readAsBytes(),
          zip: file.extension?.toLowerCase() == 'zip',
        ));
      }
      await repository.importHistoryFiles(files, replace: replace);
    } on FormatException {
      _showMessage(t.spotifyHistoryInvalid);
    } catch (_) {
      _showMessage(t.spotifyHistoryImportFailed);
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _removeHistory(SpotifyRepository repository) async {
    final t = L.of(context);
    try {
      await repository.clearHistory();
    } catch (_) {
      _showMessage(t.spotifyHistoryRemoveFailed);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  List<SpotifyMemory> _onThisDay(SpotifyHistory history) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (!identical(history, _rememberedFor) || today != _rememberedOn) {
      _rememberedFor = history;
      _rememberedOn = today;
      _memories = history.onThisDay(today);
    }
    return _memories;
  }

  @override
  Widget build(BuildContext context) {
    final repository = SpotifyScope.of(context);
    final luma = context.luma;
    if (!repository.loaded) {
      return Center(child: CircularProgressIndicator(color: luma.accent));
    }
    if (!repository.connected && !repository.hasHistory) {
      return _empty(repository);
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final side = max(
          context.isPhoneWidth ? 14.0 : 20.0,
          (constraints.maxWidth - 1480) / 2,
        );
        return ListView(
          key: const PageStorageKey('spotify-stats'),
          padding: EdgeInsets.fromLTRB(side, 18, side, 32),
          children: _sections(repository, constraints.maxWidth - side * 2),
        );
      },
    );
  }

  Widget _empty(SpotifyRepository repository) {
    final luma = context.luma;
    final t = L.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (repository.error case final error?) ...[
                AccountNotice(message: error, tone: luma.danger),
                const SizedBox(height: 16),
              ],
              LumaEmptyState(
                icon: Icons.music_note_rounded,
                title: t.spotifyEmptyTitle,
                subtitle: t.spotifyEmptySubtitle,
                action: LumaPrimaryButton(
                  label: t.spotifyConnectTitle,
                  icon: Icons.link_rounded,
                  onTap: () => showSpotifyConnectDialog(context),
                ),
              ),
              const SizedBox(height: 16),
              _importButton(repository),
              const SizedBox(height: 8),
              Text(t.spotifyHistoryPrivacy, textAlign: TextAlign.center),
              if (_busy(repository)) const LinearProgressIndicator(),
            ],
          ),
        ),
      ),
    );
  }

  bool _busy(SpotifyRepository repository) =>
      _picking || repository.updatingHistory;

  Widget _importButton(SpotifyRepository repository) {
    final t = L.of(context);
    return OutlinedButton.icon(
      onPressed: _busy(repository) ? null : () => _importHistory(repository),
      icon: const Icon(Icons.file_upload_outlined),
      label: Text(
        repository.hasHistory
            ? t.spotifyHistoryReplace
            : t.spotifyHistoryImport,
      ),
    );
  }

  Widget _addImportButton(SpotifyRepository repository) {
    final t = L.of(context);
    return OutlinedButton.icon(
      onPressed: _busy(repository)
          ? null
          : () => _importHistory(repository, replace: false),
      icon: const Icon(Icons.add_rounded),
      label: Text(t.spotifyHistoryAdd),
    );
  }

  List<Widget> _sections(SpotifyRepository repository, double width) {
    final luma = context.luma;
    final t = L.of(context);
    final history = repository.history;
    final snapshot = repository.snapshot;

    final periods = [
      (SpotifyPeriod.fourWeeks, t.spotifyRangeShort),
      (SpotifyPeriod.sixMonths, t.spotifyRangeMedium),
      if (history != null) (SpotifyPeriod.twelveMonths, t.spotifyRangeYear),
      (
        SpotifyPeriod.all,
        repository.hasHistory ? t.spotifyRangeAll : t.spotifyRangeLong,
      ),
      if (history != null)
        for (final year in history.years) ('$year', '$year'),
    ];
    if (!periods.any((period) => period.$1 == _period)) {
      _period = SpotifyPeriod.all;
    }

    final stats = _stats = repository.hasHistory
        ? repository.statsFor(_period, _sort) ?? _stats
        : null;

    // Spotify's own rankings stand in until there is a history to rank.
    final liveReady =
        snapshot != null && snapshot.timeRange == repository.timeRange;
    final artists = stats?.artists ?? snapshot?.topArtists ?? const [];
    final tracks = stats?.tracks ?? snapshot?.topTracks ?? const [];
    final albums = stats?.albums ?? const <SpotifyItem>[];
    final recent =
        history?.recent(10) ?? stats?.recent ?? snapshot?.recentTracks;
    final memories = history == null
        ? const <SpotifyMemory>[]
        : _onThisDay(history);
    final ready = repository.hasHistory ? stats != null : liveReady;
    final wide = width >= 820;
    final showChange = stats?.comparable ?? false;

    Widget pair(Widget first, Widget? second, {int flex = 1}) {
      if (second == null) return first;
      if (!wide) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            first,
            const SizedBox(height: _gap),
            second,
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: flex, child: first),
          const SizedBox(width: _gap),
          Expanded(child: second),
        ],
      );
    }

    Widget ranking(
      String title,
      IconData icon,
      SpotifyKind kind,
      List<SpotifyItem> items,
      String empty,
    ) => _RankingPanel(
      title: title,
      icon: icon,
      kind: kind,
      items: items,
      empty: empty,
      sort: _sort,
      showChange: showChange,
    );

    return [
      if (repository.error case final error?) ...[
        AccountNotice(
          message: error,
          icon: Icons.error_outline_rounded,
          tone: luma.danger,
          onDismiss: repository.clearError,
        ),
        const SizedBox(height: 14),
      ],
      if (repository.warnings.isNotEmpty && !repository.loading) ...[
        AccountNotice(message: repository.warnings.join('\n')),
        const SizedBox(height: 14),
      ],
      if (repository.historyIsOutdated) ...[
        AccountNotice(
          message: t.spotifyReimportNotice,
          icon: Icons.auto_awesome_rounded,
          tone: luma.accent,
        ),
        const SizedBox(height: 14),
      ],
      _Hero(
        stats: stats,
        wide: wide,
        addImportButton: repository.hasHistory
            ? _addImportButton(repository)
            : null,
        importButton: _importButton(repository),
        onRemove: !repository.hasHistory || _busy(repository)
            ? null
            : () => _removeHistory(repository),
      ),
      if (_busy(repository) || repository.loading) ...[
        const SizedBox(height: 10),
        LinearProgressIndicator(color: luma.accent),
      ],
      const SizedBox(height: _gap),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final (period, label) in periods)
            ChoiceChip(
              label: Text(label),
              showCheckmark: false,
              selected: repository.hasHistory
                  ? _period == period
                  : repository.timeRange == period,
              onSelected: (_) {
                if (repository.hasHistory) {
                  setState(() => _period = period);
                } else {
                  repository.setTimeRange(period);
                }
              },
            ),
          if (history != null) ...[
            const SizedBox(width: 4),
            LumaSegmentedTabs(
              tabs: [t.spotifySortTime, t.spotifySortPlays],
              selectedIndex: _sort.index,
              onSelect: (index) =>
                  setState(() => _sort = SpotifySort.values[index]),
            ),
          ],
        ],
      ),
      const SizedBox(height: _gap),
      ..._tiles(repository, stats),
      if (!ready)
        Padding(
          padding: const EdgeInsets.all(32),
          child: Center(
            child: repository.hasHistory || repository.loading
                ? const CircularProgressIndicator()
                : Text(
                    t.spotifyRefreshToLoad,
                    style: TextStyle(color: luma.textSecondary),
                  ),
          ),
        )
      else ...[
        if (stats != null && stats.timeline.length > 1) ...[
          AccountPanel(
            title: t.spotifyTimelineTitle,
            icon: Icons.bar_chart_rounded,
            subtitle: _sort == SpotifySort.time
                ? t.spotifyHistoryMinutes
                : t.spotifyHistoryPlays,
            child: SpotifyBarChart(
              bars: spotifyTimelineBars(
                t,
                stats.timeline,
                stats.bucketSize,
                _sort,
              ),
            ),
          ),
          const SizedBox(height: _gap),
        ],
        pair(
          ranking(
            t.spotifyTopArtists,
            Icons.person_outline_rounded,
            SpotifyKind.artist,
            artists,
            t.spotifyNoTopArtists,
          ),
          ranking(
            t.spotifyTopTracks,
            Icons.multitrack_audio_rounded,
            SpotifyKind.track,
            tracks,
            t.spotifyNoTopTracks,
          ),
        ),
        const SizedBox(height: _gap),
        if (albums.isNotEmpty) ...[
          _AlbumPanel(items: albums, sort: _sort, showChange: showChange),
          const SizedBox(height: _gap),
        ],
        if (stats != null && stats.plays > 0 && stats.hours.isNotEmpty) ...[
          pair(_hoursPanel(stats), _weekdaysPanel(stats)),
          const SizedBox(height: _gap),
          _Highlights(stats: stats, sort: _sort),
          const SizedBox(height: _gap),
        ],
        pair(
          _RecentPanel(items: recent ?? const []),
          memories.isEmpty ? null : _MemoriesPanel(memories: memories),
        ),
      ],
      const SizedBox(height: 18),
      _Footnotes(history: history),
    ];
  }

  List<Widget> _tiles(SpotifyRepository repository, SpotifyStats? stats) {
    final t = L.of(context);
    final snapshot = repository.snapshot;
    final detailed = stats != null && stats.artistCount > 0;
    final tiles = [
      if (stats != null)
        AccountStatTile(
          icon: Icons.play_arrow_rounded,
          label: t.spotifyHistoryPlays,
          value: formatCount(stats.plays),
        ),
      if (detailed) ...[
        AccountStatTile(
          icon: Icons.person_outline_rounded,
          label: t.spotifyStatArtists,
          value: formatCount(stats.artistCount),
          caption: stats.newArtists == stats.artistCount
              ? null
              : t.spotifyNewArtists(formatCount(stats.newArtists)),
        ),
        AccountStatTile(
          icon: Icons.multitrack_audio_rounded,
          label: t.spotifyStatTracks,
          value: formatCount(stats.trackCount),
        ),
        if (stats.albumCount > 0)
          AccountStatTile(
            icon: Icons.album_outlined,
            label: t.spotifyStatAlbums,
            value: formatCount(stats.albumCount),
          ),
        if (stats.totalDays > 0) ...[
          AccountStatTile(
            icon: Icons.today_rounded,
            label: t.spotifyStatDailyAverage,
            value: spotifyMinutes(t, stats.milliseconds ~/ stats.totalDays),
          ),
          AccountStatTile(
            icon: Icons.event_available_rounded,
            label: t.spotifyStatActiveDays,
            value: formatCount(stats.activeDays),
            caption: t.spotifyOutOfDays(formatCount(stats.totalDays)),
          ),
        ],
        if (stats.longestStreak case final streak?)
          AccountStatTile(
            icon: Icons.local_fire_department_rounded,
            label: t.spotifyLongestStreak,
            value: t.spotifyDaysValue(streak.value),
            caption: formatDate(streak.start),
          ),
        if (stats.skipRate case final skipRate?)
          AccountStatTile(
            icon: Icons.skip_next_rounded,
            label: t.spotifyStatSkipRate,
            value: spotifyPercent(skipRate),
            caption: t.spotifyShuffleShare(
              spotifyPercent(stats.shuffleRate ?? 0),
            ),
          ),
      ],
      if (snapshot != null) ...[
        if (snapshot.followers case final followers?)
          AccountStatTile(
            icon: Icons.people_outline_rounded,
            label: t.spotifyStatFollowers,
            value: formatCount(followers),
          ),
        if (snapshot.savedTracks case final saved?)
          AccountStatTile(
            icon: Icons.favorite_outline_rounded,
            label: t.spotifyStatSavedTracks,
            value: formatCount(saved),
          ),
        if (snapshot.playlists case final playlists?)
          AccountStatTile(
            icon: Icons.queue_music_rounded,
            label: t.spotifyStatPlaylists,
            value: formatCount(playlists),
          ),
      ],
      if (!repository.hasHistory)
        AccountStatTile(
          icon: Icons.timer_outlined,
          label: t.spotifyStatTrackedMinutes,
          value: t.spotifyMinutesValue(
            formatCount(repository.listeningTotal.minutes),
          ),
          caption: switch (repository.listeningTotal.firstPlayedAt) {
            null => t.spotifyWaitingForPlays,
            final first => t.spotifyFromDate(formatDate(first.toLocal())),
          },
        ),
    ];
    return [
      if (tiles.isNotEmpty) ...[
        SpotifyTileGrid(children: tiles),
        const SizedBox(height: _gap),
      ],
      if (!repository.hasHistory) ...[
        AccountNotice(
          message: t.spotifyImportPrompt,
          icon: Icons.insights_rounded,
          tone: context.luma.accent,
        ),
        const SizedBox(height: _gap),
      ],
    ];
  }

  Widget _hoursPanel(SpotifyStats stats) {
    final t = L.of(context);
    return AccountPanel(
      title: t.spotifyHoursTitle,
      icon: Icons.schedule_rounded,
      child: SpotifyBarChart(
        height: 168,
        bars: [
          for (final bucket in stats.hours)
            SpotifyBar(
              label: _hour(bucket.start.hour),
              value: spotifyBarValue(bucket, _sort),
              tooltip:
                  '${_hour(bucket.start.hour)} – '
                  '${_hour((bucket.start.hour + 1) % 24)}\n'
                  '${spotifyMinutes(t, bucket.milliseconds)} · '
                  '${spotifyPlays(t, bucket.plays)}',
            ),
        ],
      ),
    );
  }

  Widget _weekdaysPanel(SpotifyStats stats) {
    final t = L.of(context);
    final names = [
      t.weekdayMon,
      t.weekdayTue,
      t.weekdayWed,
      t.weekdayThu,
      t.weekdayFri,
      t.weekdaySat,
      t.weekdaySun,
    ];
    return AccountPanel(
      title: t.spotifyWeekdaysTitle,
      icon: Icons.calendar_view_week_rounded,
      child: SpotifyNamedBars(
        bars: [
          for (final (index, bucket) in stats.weekdays.indexed)
            SpotifyBar(
              label: names[index],
              value: spotifyBarValue(bucket, _sort),
              tooltip: _sort == SpotifySort.time
                  ? spotifyMinutes(t, bucket.milliseconds)
                  : spotifyPlays(t, bucket.plays),
            ),
        ],
      ),
    );
  }
}

String _hour(int hour) => '${'$hour'.padLeft(2, '0')}:00';

/// Who this is, how long they listened, and what feeds the page.
class _Hero extends StatelessWidget {
  const _Hero({
    required this.stats,
    required this.wide,
    required this.addImportButton,
    required this.importButton,
    required this.onRemove,
  });

  final SpotifyStats? stats;
  final bool wide;
  final Widget? addImportButton;
  final Widget importButton;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final repository = SpotifyScope.of(context);
    final luma = context.luma;
    final decor = context.lumaDecor;
    final t = L.of(context);
    final stats = this.stats;
    final snapshot = repository.snapshot;
    final topAlbum = stats?.albums.firstOrNull;
    final topTrack =
        stats?.tracks.firstOrNull ?? snapshot?.topTracks.firstOrNull;
    final (backdrop, backdropKind) = topAlbum != null
        ? (topAlbum, SpotifyKind.album)
        : (topTrack, SpotifyKind.track);
    final name =
        snapshot?.displayName ?? repository.credentials?.displayName ?? '';
    final portrait =
        snapshot?.imageUrl != null || stats?.artists.firstOrNull == null
        ? SpotifyItem(name: name, subtitle: '', imageUrl: snapshot?.imageUrl)
        : stats!.artists.first;
    final change = stats == null || (stats.previousMilliseconds ?? 0) == 0
        ? null
        : stats.milliseconds / stats.previousMilliseconds! - 1;

    final who = Row(
      children: [
        SpotifyCover(
          item: portrait,
          kind: SpotifyKind.artist,
          size: wide ? 92 : 64,
        ),
        const SizedBox(width: 18),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                name.isEmpty ? t.accountOverviewSectionStats : name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: wide ? 26 : 21,
                  height: 1.2,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (stats != null) ...[
                const SizedBox(height: 4),
                Text(
                  t.spotifyHistoryDates(
                    formatDate(stats.first.toLocal()),
                    formatDate(stats.last.toLocal()),
                  ),
                  style: TextStyle(color: luma.textSecondary, fontSize: 13),
                ),
              ],
              if (snapshot != null) ...[
                const SizedBox(height: 4),
                Text(
                  t.spotifyUpdatedAgo(formatRelative(snapshot.fetchedAt)),
                  style: TextStyle(color: luma.textMuted, fontSize: 11.5),
                ),
              ],
            ],
          ),
        ),
      ],
    );

    final total = stats == null
        ? null
        : Column(
            crossAxisAlignment: wide
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                t.spotifyHistoryMinutes,
                style: TextStyle(color: luma.textSecondary, fontSize: 12.5),
              ),
              const SizedBox(height: 2),
              Text(
                spotifyMinutes(t, stats.milliseconds),
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: wide ? 40 : 32,
                  height: 1.15,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                t.spotifyTotalTime(
                  formatCount(stats.milliseconds ~/ 3600000),
                  formatDecimal((stats.milliseconds / 8640000).round() / 10),
                ),
                style: TextStyle(color: luma.textSecondary, fontSize: 12.5),
              ),
              if (change != null) ...[
                const SizedBox(height: 6),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      change >= 0
                          ? Icons.trending_up_rounded
                          : Icons.trending_down_rounded,
                      size: 15,
                      color: change >= 0 ? luma.success : luma.textSecondary,
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        t.spotifyChange(
                          '${change >= 0 ? '+' : '−'}'
                          '${spotifyPercent(change.abs())}',
                        ),
                        style: TextStyle(
                          color: change >= 0
                              ? luma.success
                              : luma.textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          );

    return Container(
      decoration: BoxDecoration(
        color: luma.surface,
        borderRadius: decor.cardBorderRadius,
        border: Border.all(color: luma.border, width: decor.borderWidth),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          if (backdrop != null)
            Positioned.fill(
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: Opacity(
                    opacity: 0.45,
                    child: ImageFiltered(
                      imageFilter: ImageFilter.blur(
                        sigmaX: 48,
                        sigmaY: 48,
                        tileMode: TileMode.clamp,
                      ),
                      child: SpotifyCover(
                        item: backdrop,
                        kind: backdropKind,
                        radius: 0,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    luma.surface.withValues(alpha: 0.55),
                    luma.surface.withValues(alpha: 0.9),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.all(wide ? 24 : 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (wide)
                  Row(
                    children: [
                      Expanded(child: who),
                      if (total != null) ...[
                        const SizedBox(width: 24),
                        Expanded(
                          child: Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: total,
                          ),
                        ),
                      ],
                    ],
                  )
                else ...[
                  who,
                  if (total != null) ...[const SizedBox(height: 16), total],
                ],
                const SizedBox(height: 18),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ?addImportButton,
                    importButton,
                    if (!repository.connected)
                      OutlinedButton.icon(
                        onPressed: () => showSpotifyConnectDialog(context),
                        icon: const Icon(Icons.link_rounded),
                        label: Text(t.spotifyConnectTitle),
                      ),
                    if (snapshot?.profileUrl case final url?)
                      TextButton.icon(
                        onPressed: () => openExternal(url),
                        icon: const Icon(Icons.open_in_new_rounded, size: 17),
                        label: Text(t.accountTabProfile),
                      ),
                    if (onRemove case final onRemove?)
                      TextButton(
                        onPressed: onRemove,
                        style: TextButton.styleFrom(
                          foregroundColor: luma.textSecondary,
                        ),
                        child: Text(t.spotifyHistoryRemove),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RankingPanel extends StatelessWidget {
  const _RankingPanel({
    required this.title,
    required this.icon,
    required this.kind,
    required this.items,
    required this.empty,
    required this.sort,
    required this.showChange,
  });

  static const _shown = 10;

  final String title;
  final IconData icon;
  final SpotifyKind kind;
  final List<SpotifyItem> items;
  final String empty;
  final SpotifySort sort;
  final bool showChange;

  @override
  Widget build(BuildContext context) => AccountPanel(
    title: title,
    icon: icon,
    trailing: items.length <= _shown
        ? null
        : _ShowAllButton(
            title: title,
            kind: kind,
            items: items,
            sort: sort,
            showChange: showChange,
          ),
    padding: const EdgeInsets.all(8),
    child: items.isEmpty
        ? _PanelMessage(empty)
        : Column(
            children: [
              for (final (index, item) in items.take(_shown).indexed)
                SpotifyRow(
                  item: item,
                  kind: kind,
                  rank: index + 1,
                  sort: sort,
                  showChange: showChange,
                  share: spotifyShare(item, items.first, sort),
                  onTap: () => showSpotifyDetail(context, kind, item),
                ),
            ],
          ),
  );
}

class _ShowAllButton extends StatelessWidget {
  const _ShowAllButton({
    required this.title,
    required this.kind,
    required this.items,
    required this.sort,
    required this.showChange,
  });

  final String title;
  final SpotifyKind kind;
  final List<SpotifyItem> items;
  final SpotifySort sort;
  final bool showChange;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => showSpotifyRanking(
      context,
      title: title,
      kind: kind,
      items: items,
      sort: sort,
      showChange: showChange,
    ),
    style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
    child: Text(L.of(context).spotifyShowAll),
  );
}

class _PanelMessage extends StatelessWidget {
  const _PanelMessage(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(12),
    child: Text(
      message,
      style: TextStyle(color: context.luma.textMuted, fontSize: 12),
    ),
  );
}

class _AlbumPanel extends StatelessWidget {
  const _AlbumPanel({
    required this.items,
    required this.sort,
    required this.showChange,
  });

  final List<SpotifyItem> items;
  final SpotifySort sort;
  final bool showChange;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return AccountPanel(
      title: t.spotifyTopAlbums,
      icon: Icons.album_outlined,
      padding: const EdgeInsets.all(8),
      trailing: items.length <= 6
          ? null
          : _ShowAllButton(
              title: t.spotifyTopAlbums,
              kind: SpotifyKind.album,
              items: items,
              sort: sort,
              showChange: showChange,
            ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final columns = (constraints.maxWidth / 170).floor().clamp(2, 8);
          final rows = columns < 4 ? 3 : 2;
          return Wrap(
            children: [
              for (final (index, item) in items.take(columns * rows).indexed)
                SizedBox(
                  width: (constraints.maxWidth / columns).floorToDouble(),
                  child: SpotifyAlbumCard(
                    item: item,
                    rank: index + 1,
                    sort: sort,
                    onTap: () =>
                        showSpotifyDetail(context, SpotifyKind.album, item),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _Highlights extends StatelessWidget {
  const _Highlights({required this.stats, required this.sort});

  final SpotifyStats stats;
  final SpotifySort sort;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final peak = stats.hours.reduce(
      (a, b) => spotifyBarValue(b, sort) > spotifyBarValue(a, sort) ? b : a,
    );
    return AccountPanel(
      title: t.spotifyHighlights,
      icon: Icons.auto_awesome_rounded,
      child: SpotifyTileGrid(
        minWidth: 190,
        maxColumns: 5,
        children: [
          if (stats.biggestDay case final day?)
            _Highlight(
              icon: Icons.emoji_events_outlined,
              label: t.spotifyBiggestDay,
              value: spotifyMinutes(t, day.value),
              caption: formatDate(day.start),
            ),
          if (stats.longestSession case final session?)
            _Highlight(
              icon: Icons.hourglass_bottom_rounded,
              label: t.spotifyLongestSession,
              value: formatDuration(Duration(milliseconds: session.value)),
              caption: formatDate(session.start.toLocal()),
            ),
          if (stats.longestStreak case final streak?)
            _Highlight(
              icon: Icons.local_fire_department_outlined,
              label: t.spotifyLongestStreak,
              value: t.spotifyDaysValue(streak.value),
              caption: t.spotifyHistoryDates(
                formatDate(streak.start),
                formatDate(streak.end),
              ),
            ),
          if (stats.onRepeat case final track?)
            _Highlight(
              icon: Icons.repeat_rounded,
              label: t.spotifyOnRepeat,
              value: track.name,
              caption: t.spotifyOnDate(
                spotifyPlays(t, track.plays!),
                formatDate(track.playedAt!),
              ),
            ),
          _Highlight(
            icon: Icons.schedule_rounded,
            label: t.spotifyPeakHour,
            value:
                '${_hour(peak.start.hour)} – '
                '${_hour((peak.start.hour + 1) % 24)}',
            caption: sort == SpotifySort.time
                ? spotifyMinutes(t, peak.milliseconds)
                : spotifyPlays(t, peak.plays),
          ),
        ],
      ),
    );
  }
}

class _Highlight extends StatelessWidget {
  const _Highlight({
    required this.icon,
    required this.label,
    required this.value,
    required this.caption,
  });

  final IconData icon;
  final String label;
  final String value;
  final String caption;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 19, color: luma.accent),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(color: luma.textSecondary, fontSize: 12),
              ),
              const SizedBox(height: 3),
              Text(
                value,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 16,
                  height: 1.25,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                caption,
                style: TextStyle(color: luma.textMuted, fontSize: 11.5),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RecentPanel extends StatelessWidget {
  const _RecentPanel({required this.items});

  final List<SpotifyItem> items;

  static String? _when(DateTime? playedAt) {
    if (playedAt == null) return null;
    return DateTime.now().difference(playedAt).inDays < 7
        ? formatRelative(playedAt)
        : formatDate(playedAt.toLocal());
  }

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    return AccountPanel(
      title: t.spotifyRecentlyPlayed,
      icon: Icons.history_rounded,
      padding: const EdgeInsets.all(8),
      child: items.isEmpty
          ? _PanelMessage(t.spotifyNoRecentTracks)
          : Column(
              children: [
                for (final item in items)
                  SpotifyRow(
                    item: item,
                    kind: SpotifyKind.track,
                    caption: _when(item.playedAt),
                    onTap: () =>
                        showSpotifyDetail(context, SpotifyKind.track, item),
                  ),
              ],
            ),
    );
  }
}

class _MemoriesPanel extends StatelessWidget {
  const _MemoriesPanel({required this.memories});

  final List<SpotifyMemory> memories;

  @override
  Widget build(BuildContext context) {
    final t = L.of(context);
    final luma = context.luma;
    return AccountPanel(
      title: t.spotifyOnThisDay,
      subtitle: t.spotifyOnThisDaySubtitle,
      icon: Icons.calendar_today_rounded,
      padding: const EdgeInsets.all(8),
      child: Column(
        children: [
          for (final memory in memories)
            SpotifyRow(
              item: memory.track,
              kind: SpotifyKind.track,
              leading: SizedBox(
                width: 46,
                child: Text(
                  '${memory.year}',
                  style: TextStyle(
                    color: luma.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              onTap: () =>
                  showSpotifyDetail(context, SpotifyKind.track, memory.track),
            ),
        ],
      ),
    );
  }
}

class _Footnotes extends StatelessWidget {
  const _Footnotes({required this.history});

  final SpotifyHistory? history;

  @override
  Widget build(BuildContext context) {
    final repository = SpotifyScope.of(context);
    final t = L.of(context);
    final history = this.history;
    return Text(
      [
        if (history != null && history.hasLivePlays)
          t.spotifyLiveEstimate(formatDate(history.lastImported.toLocal())),
        if (!repository.hasHistory) t.spotifyEstimateNote,
        t.spotifyHistoryPrivacy,
      ].join('\n'),
      textAlign: TextAlign.center,
      style: TextStyle(
        color: context.luma.textMuted,
        fontSize: 11,
        height: 1.5,
      ),
    );
  }
}
