import 'dart:io';

import 'package:flutter/material.dart';

import '../../../../app/widgets.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../theme/luma_theme.dart';
import 'music_player_repository.dart';
import 'music_player_scope.dart';
import 'music_store.dart';
import 'music_track.dart';

/// Square cover-art thumb for [track]: the embedded image when the tag
/// reader found one, otherwise a music-note placeholder on the accent
/// tint. Resolves the cached cover file asynchronously and paints the
/// placeholder until (unless) it appears.
class MusicCover extends StatefulWidget {
  const MusicCover({
    super.key,
    required this.track,
    required this.store,
    this.size = 48,
    this.radius = 8,
  });

  final MusicTrack track;
  final MusicStore store;
  final double size;
  final double radius;

  @override
  State<MusicCover> createState() => _MusicCoverState();
}

class _MusicCoverState extends State<MusicCover> {
  String? _path;
  bool _resolved = false;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(MusicCover oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.track.path != widget.track.path ||
        oldWidget.track.coverFile != widget.track.coverFile) {
      _path = null;
      _resolved = false;
      _resolve();
    }
  }

  Future<void> _resolve() async {
    final coverFile = widget.track.coverFile;
    if (coverFile == null || coverFile.isEmpty) {
      if (mounted) setState(() => _resolved = true);
      return;
    }
    try {
      final dir = await widget.store.coversDir();
      final file = File('${dir.path}${Platform.pathSeparator}$coverFile');
      final exists = file.existsSync();
      if (!mounted) return;
      setState(() {
        _path = exists ? file.path : null;
        _resolved = true;
      });
    } catch (_) {
      if (mounted) setState(() => _resolved = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final path = _resolved ? _path : null;
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: Container(
        width: widget.size,
        height: widget.size,
        color: luma.accentSubtle,
        child: path == null
            ? Icon(
                Icons.music_note_rounded,
                size: widget.size * 0.52,
                color: luma.accent,
              )
            : Image.file(
                File(path),
                width: widget.size,
                height: widget.size,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stack) => Icon(
                  Icons.music_note_rounded,
                  size: widget.size * 0.52,
                  color: luma.accent,
                ),
              ),
      ),
    );
  }
}

/// The bottom mini-player. Lives in the app shell (not in the plugin
/// page) so it stays visible on every other plugin page while the queue
/// plays. Self-hides when there is no current track, and when the music
/// page itself is open — that page shows its own controls instead.
class MusicMiniPlayer extends StatelessWidget {
  const MusicMiniPlayer({
    super.key,
    required this.repository,
    required this.store,
    required this.onOpenFullPlayer,
    this.hidden = false,
  });

  final MusicPlayerRepository repository;
  final MusicStore store;
  final VoidCallback onOpenFullPlayer;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: repository,
      builder: (context, _) {
        if (hidden || !repository.hasQueue) return const SizedBox.shrink();
        final luma = context.luma;
        final t = L.of(context);
        final track = repository.currentTrack!;
        final unplayable = repository.isUnplayable(track.path);
        return Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
          child: Material(
            color: luma.surface,
            elevation: 6,
            shadowColor: Colors.black.withValues(alpha: 0.25),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: luma.border),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => onOpenFullPlayer(),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Row(
                  children: [
                    MusicCover(track: track, store: store, size: 42),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            track.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: luma.textPrimary,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            unplayable
                                ? t.musicCannotPlay
                                : [
                                    if (track.artist.isNotEmpty) track.artist,
                                    if (track.album.isNotEmpty) track.album,
                                  ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: unplayable
                                  ? luma.danger
                                  : luma.textSecondary,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!context.isPhoneWidth)
                      IconButton(
                        tooltip: t.musicPreviousTrack,
                        onPressed: repository.previous,
                        icon: Icon(
                          Icons.skip_previous_rounded,
                          color: luma.textPrimary,
                        ),
                      ),
                    IconButton(
                      tooltip: repository.isPlaying
                          ? t.musicPause
                          : t.musicPlay,
                      visualDensity: context.isPhoneWidth
                          ? VisualDensity.compact
                          : VisualDensity.standard,
                      onPressed: repository.togglePlayPause,
                      icon: Icon(
                        repository.isPlaying
                            ? Icons.pause_circle_filled_rounded
                            : Icons.play_circle_filled_rounded,
                        color: luma.accent,
                        size: 34,
                      ),
                    ),
                    IconButton(
                      tooltip: t.musicNextTrack,
                      visualDensity: context.isPhoneWidth
                          ? VisualDensity.compact
                          : VisualDensity.standard,
                      onPressed: repository.next,
                      icon: Icon(
                        Icons.skip_next_rounded,
                        color: luma.textPrimary,
                      ),
                    ),
                    IconButton(
                      tooltip: t.musicClosePlayer,
                      visualDensity: context.isPhoneWidth
                          ? VisualDensity.compact
                          : VisualDensity.standard,
                      onPressed: repository.clearQueue,
                      icon: Icon(Icons.close_rounded, color: luma.textMuted),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Shell-side host for [MusicMiniPlayer]: resolves the app-level
/// repository without subscribing the shell itself to playback ticks,
/// and opens the now-playing sheet on tap.
class MusicMiniPlayerHost extends StatelessWidget {
  const MusicMiniPlayerHost({super.key, this.hidden = false});

  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final repo = MusicPlayerScope.maybeOf(context);
    if (repo == null) return const SizedBox.shrink();
    return MusicMiniPlayer(
      repository: repo,
      store: repo.store,
      hidden: hidden,
      onOpenFullPlayer: () => showMusicNowPlaying(context, repo, repo.store),
    );
  }
}

/// Opens the full now-playing sheet: big cover, seek bar, transport,
/// shuffle/repeat/volume and the queue.
Future<void> showMusicNowPlaying(
  BuildContext context,
  MusicPlayerRepository repository,
  MusicStore store,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (context) => _NowPlayingSheet(repository: repository, store: store),
  );
}

class _NowPlayingSheet extends StatefulWidget {
  const _NowPlayingSheet({required this.repository, required this.store});

  final MusicPlayerRepository repository;
  final MusicStore store;

  @override
  State<_NowPlayingSheet> createState() => _NowPlayingSheetState();
}

class _NowPlayingSheetState extends State<_NowPlayingSheet> {
  double? _scrubMs;

  MusicPlayerRepository get repo => widget.repository;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        final track = repo.currentTrack;
        final surface = luma.surface;
        return FractionallySizedBox(
          heightFactor: 0.94,
          child: Material(
            color: surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            child: SafeArea(
              top: false,
              child: track == null
                  ? Center(
                      child: Text(
                        t.musicQueueEmpty,
                        style: TextStyle(color: luma.textSecondary),
                      ),
                    )
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
                      child: Column(
                        children: [
                          Container(
                            width: 44,
                            height: 5,
                            decoration: BoxDecoration(
                              color: luma.border,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                          const SizedBox(height: 14),
                          MusicCover(track: track, store: widget.store, size: 208, radius: 16),
                          const SizedBox(height: 18),
                          Text(
                            t.musicNowPlaying,
                            style: TextStyle(
                              color: luma.accent,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.2,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            track.title,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: luma.textPrimary,
                              fontSize: 21,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            [
                              if (track.artist.isNotEmpty) track.artist,
                              if (track.album.isNotEmpty) track.album,
                            ].join(' · '),
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: luma.textSecondary,
                              fontSize: 14,
                            ),
                          ),
                          if (repo.isUnplayable(track.path)) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: luma.danger.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.error_outline_rounded,
                                    color: luma.danger,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      t.musicCannotPlayTrack(track.title),
                                      style: TextStyle(
                                        color: luma.danger,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),
                          _seekBar(context),
                          _transportRow(context),
                          _volumeRow(context),
                          const SizedBox(height: 8),
                          _queueHeader(context),
                          Expanded(child: _queueList(context)),
                        ],
                      ),
                    ),
            ),
          ),
        );
      },
    );
  }

  Widget _seekBar(BuildContext context) {
    final luma = context.luma;
    final durationMs = repo.duration.inMilliseconds;
    final hasDuration = durationMs > 0;
    final value = (_scrubMs ??
            repo.position.inMilliseconds.toDouble())
        .clamp(0.0, hasDuration ? durationMs.toDouble() : 0.0);
    final shownPosition = Duration(milliseconds: value.toInt());
    return Column(
      children: [
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: luma.accent,
            inactiveTrackColor: luma.surfaceHover,
            thumbColor: luma.accent,
            overlayColor: luma.accent.withValues(alpha: 0.12),
            trackHeight: 4,
          ),
          child: Slider(
            value: value,
            min: 0,
            max: hasDuration ? durationMs.toDouble() : 1,
            onChanged: hasDuration
                ? (v) => setState(() => _scrubMs = v)
                : null,
            onChangeEnd: hasDuration
                ? (v) {
                    setState(() => _scrubMs = null);
                    repo.seek(Duration(milliseconds: v.toInt()));
                  }
                : null,
          ),
        ),
        Row(
          children: [
            Text(
              formatMusicDuration(shownPosition),
              style: TextStyle(
                color: luma.textSecondary,
                fontSize: 12.5,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const Spacer(),
            Text(
              formatMusicDuration(repo.duration),
              style: TextStyle(
                color: luma.textSecondary,
                fontSize: 12.5,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _transportRow(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final repeatIcon = switch (repo.repeatMode) {
      MusicRepeatMode.off => Icons.repeat_rounded,
      MusicRepeatMode.all => Icons.repeat_rounded,
      MusicRepeatMode.one => Icons.repeat_one_rounded,
    };
    final repeatTooltip = switch (repo.repeatMode) {
      MusicRepeatMode.off => t.musicRepeatOff,
      MusicRepeatMode.all => t.musicRepeatAll,
      MusicRepeatMode.one => t.musicRepeatOne,
    };
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        IconButton(
          tooltip: t.musicShuffle,
          onPressed: repo.toggleShuffle,
          icon: Icon(
            Icons.shuffle_rounded,
            color: repo.shuffle ? luma.accent : luma.textMuted,
            size: 24,
          ),
        ),
        IconButton(
          tooltip: t.musicPreviousTrack,
          onPressed: repo.previous,
          icon: Icon(
            Icons.skip_previous_rounded,
            color: luma.textPrimary,
            size: 34,
          ),
        ),
        IconButton(
          tooltip: repo.isPlaying ? t.musicPause : t.musicPlay,
          onPressed: repo.togglePlayPause,
          icon: Icon(
            repo.isPlaying
                ? Icons.pause_circle_filled_rounded
                : Icons.play_circle_filled_rounded,
            color: luma.accent,
            size: 60,
          ),
        ),
        IconButton(
          tooltip: t.musicNextTrack,
          onPressed: repo.next,
          icon: Icon(
            Icons.skip_next_rounded,
            color: luma.textPrimary,
            size: 34,
          ),
        ),
        IconButton(
          tooltip: repeatTooltip,
          onPressed: repo.cycleRepeat,
          icon: Icon(
            repeatIcon,
            color: repo.repeatMode == MusicRepeatMode.off
                ? luma.textMuted
                : luma.accent,
            size: 24,
          ),
        ),
      ],
    );
  }

  Widget _volumeRow(BuildContext context) {
    final luma = context.luma;
    return Row(
      children: [
        Icon(Icons.volume_down_rounded, color: luma.textSecondary, size: 20),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: luma.accent,
              inactiveTrackColor: luma.surfaceHover,
              thumbColor: luma.accent,
              overlayColor: luma.accent.withValues(alpha: 0.12),
              trackHeight: 4,
            ),
            child: Slider(value: repo.volume, onChanged: repo.setVolume),
          ),
        ),
        Icon(Icons.volume_up_rounded, color: luma.textSecondary, size: 20),
      ],
    );
  }

  Widget _queueHeader(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    return Row(
      children: [
        Text(
          t.musicQueue,
          style: TextStyle(
            color: luma.textPrimary,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          t.musicSongsCount(repo.queue.length),
          style: TextStyle(color: luma.textMuted, fontSize: 12.5),
        ),
        const Spacer(),
        TextButton(
          onPressed: repo.queue.isEmpty ? null : repo.clearQueue,
          child: Text(t.musicClearQueue),
        ),
      ],
    );
  }

  Widget _queueList(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final queue = repo.queue;
    if (queue.isEmpty) {
      return Center(
        child: Text(
          t.musicQueueEmpty,
          style: TextStyle(color: luma.textSecondary),
        ),
      );
    }
    return ListView.builder(
      itemCount: queue.length,
      itemBuilder: (context, index) {
        final track = queue[index];
        final isCurrent = index == repo.currentIndex;
        final unplayable = repo.isUnplayable(track.path);
        return Container(
          decoration: BoxDecoration(
            color: isCurrent ? luma.accentSubtle : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: ListTile(
            leading: MusicCover(track: track, store: widget.store, size: 40),
            title: Text(
              track.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: unplayable ? luma.danger : luma.textPrimary,
                fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            subtitle: Text(
              unplayable
                  ? t.musicCannotPlay
                  : [
                      if (track.artist.isNotEmpty) track.artist,
                      if (track.album.isNotEmpty) track.album,
                    ].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: unplayable ? luma.danger : luma.textSecondary,
                fontSize: 12.5,
              ),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isCurrent && repo.isPlaying)
                  Icon(Icons.equalizer_rounded, color: luma.accent, size: 18),
                IconButton(
                  tooltip: t.musicRemoveFromQueue,
                  onPressed: () => repo.removeFromQueue(index),
                  icon: Icon(
                    Icons.remove_circle_outline_rounded,
                    color: luma.textMuted,
                  ),
                ),
              ],
            ),
            onTap: () => repo.jumpToQueueIndex(index),
          ),
        );
      },
    );
  }
}
