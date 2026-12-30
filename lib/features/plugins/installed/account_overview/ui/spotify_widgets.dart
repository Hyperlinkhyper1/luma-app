import 'dart:math';

import 'package:flutter/material.dart';

import '../../../../../l10n/app_localizations.dart';
import '../../../../../theme/luma_theme.dart';
import '../spotify_models.dart';
import '../spotify_scope.dart';
import '../spotify_stats.dart';
import 'account_shared.dart';

/// "1,234 min", or "<1 min" for a few seconds.
String spotifyMinutes(L t, int milliseconds) {
  final minutes = milliseconds ~/ 60000;
  return t.spotifyMinutesValue(
    minutes == 0 && milliseconds > 0 ? '<1' : formatCount(minutes),
  );
}

String spotifyPlays(L t, int plays) =>
    t.spotifyPlaysValue(plays, formatCount(plays));

String spotifyPercent(double share) => '${(share * 100).round()}%';

/// Album art, or a round portrait for an artist. Looks the picture up when
/// the item came without one, and shows an icon until there is one.
class SpotifyCover extends StatelessWidget {
  const SpotifyCover({
    super.key,
    required this.item,
    required this.kind,
    this.size,
    this.radius = 6,
  });

  final SpotifyItem item;
  final SpotifyKind kind;

  /// Null fills the space it is given.
  final double? size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final artwork = SpotifyScope.of(context).artwork;
    final luma = context.luma;
    final round = kind == SpotifyKind.artist;
    final placeholder = ColoredBox(
      color: luma.accentSubtle,
      child: Center(
        child: Icon(
          switch (kind) {
            SpotifyKind.artist => Icons.person_rounded,
            SpotifyKind.track => Icons.music_note_rounded,
            SpotifyKind.album => Icons.album_rounded,
          },
          size: size == null ? 40 : size! * 0.46,
          color: luma.accent,
        ),
      ),
    );
    return SizedBox(
      width: size,
      height: size,
      child: ClipRRect(
        borderRadius: round
            ? BorderRadius.circular(1000)
            : BorderRadius.circular(radius),
        child: ListenableBuilder(
          listenable: artwork,
          builder: (context, _) {
            artwork.request(item, kind);
            final url = artwork.urlFor(item, kind);
            if (url == null) return placeholder;
            return Image.network(
              url,
              fit: BoxFit.cover,
              excludeFromSemantics: true,
              gaplessPlayback: true,
              frameBuilder: (_, child, frame, synchronous) => Stack(
                fit: StackFit.expand,
                children: [
                  placeholder,
                  AnimatedOpacity(
                    opacity: frame == null && !synchronous ? 0 : 1,
                    duration: const Duration(milliseconds: 220),
                    child: child,
                  ),
                ],
              ),
              errorBuilder: (_, _, _) => placeholder,
            );
          },
        ),
      ),
    );
  }
}

/// One place in a ranking, or one recent play.
class SpotifyRow extends StatelessWidget {
  const SpotifyRow({
    super.key,
    required this.item,
    required this.kind,
    this.rank,
    this.share,
    this.sort = SpotifySort.time,
    this.showChange = false,
    this.caption,
    this.leading,
    this.onTap,
  });

  final SpotifyItem item;
  final SpotifyKind kind;
  final int? rank;

  /// How this compares with the top of the list, from 0 to 1.
  final double? share;
  final SpotifySort sort;

  /// Whether to show how the rank moved since the period before.
  final bool showChange;

  /// Stands where the minutes and plays would.
  final String? caption;
  final Widget? leading;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final time = switch (item.milliseconds) {
      final ms? => spotifyMinutes(t, ms),
      null => null,
    };
    final plays = switch (item.plays) {
      final count? => spotifyPlays(t, count),
      null => null,
    };
    final (main, side) = sort == SpotifySort.time
        ? (time, plays)
        : (plays, time);
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        hoverColor: luma.surfaceHover,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          child: Row(
            children: [
              ?leading,
              if (rank case final rank?)
                SizedBox(
                  width: 34,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '$rank',
                        style: TextStyle(
                          color: rank <= 3 ? luma.textPrimary : luma.textMuted,
                          fontSize: rank <= 3 ? 15 : 13,
                          fontWeight: rank <= 3
                              ? FontWeight.w700
                              : FontWeight.w500,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      if (showChange)
                        _RankChange(rank: rank, previous: item.previousRank),
                    ],
                  ),
                ),
              const SizedBox(width: 4),
              SpotifyCover(item: item, kind: kind, size: 46),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (item.subtitle.isNotEmpty) ...[
                      const SizedBox(height: 1),
                      Text(
                        item.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: luma.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                    if (share case final share?) ...[
                      const SizedBox(height: 5),
                      _ShareBar(share),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              if (caption case final caption?)
                Text(
                  caption,
                  style: TextStyle(color: luma.textMuted, fontSize: 11.5),
                )
              else if (main != null)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      main,
                      style: TextStyle(
                        color: luma.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (side != null)
                      Text(
                        side,
                        style: TextStyle(
                          color: luma.textMuted,
                          fontSize: 11,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                  ],
                )
              else if (onTap != null)
                Icon(
                  Icons.open_in_new_rounded,
                  size: 15,
                  color: luma.textMuted,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ShareBar extends StatelessWidget {
  const _ShareBar(this.share);

  final double share;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    return ClipRRect(
      borderRadius: BorderRadius.circular(2),
      child: SizedBox(
        height: 3,
        child: ColoredBox(
          color: luma.border,
          child: FractionallySizedBox(
            alignment: AlignmentDirectional.centerStart,
            widthFactor: share.clamp(0.0, 1.0),
            child: ColoredBox(color: luma.accent),
          ),
        ),
      ),
    );
  }
}

class _RankChange extends StatelessWidget {
  const _RankChange({required this.rank, required this.previous});

  final int rank;
  final int? previous;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final previous = this.previous;
    if (previous == rank) return const SizedBox.shrink();
    final style = TextStyle(
      fontSize: 10,
      height: 1.2,
      fontWeight: FontWeight.w600,
      color: previous == null
          ? luma.accent
          : (previous > rank ? luma.success : luma.textMuted),
    );
    return Tooltip(
      message: previous == null
          ? t.spotifyNewEntryHint
          : t.spotifyRankBefore(previous),
      child: previous == null
          ? FittedBox(child: Text(t.spotifyNewEntry, style: style))
          : FittedBox(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    previous > rank
                        ? Icons.arrow_drop_up_rounded
                        : Icons.arrow_drop_down_rounded,
                    size: 14,
                    color: style.color,
                  ),
                  Text('${(previous - rank).abs()}', style: style),
                ],
              ),
            ),
    );
  }
}

/// A square album with its numbers underneath.
class SpotifyAlbumCard extends StatelessWidget {
  const SpotifyAlbumCard({
    super.key,
    required this.item,
    required this.rank,
    required this.sort,
    this.onTap,
  });

  final SpotifyItem item;
  final int rank;
  final SpotifySort sort;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final t = L.of(context);
    final time = spotifyMinutes(t, item.milliseconds ?? 0);
    final plays = spotifyPlays(t, item.plays ?? 0);
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        hoverColor: luma.surfaceHover,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              AspectRatio(
                aspectRatio: 1,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: SpotifyCover(
                        item: item,
                        kind: SpotifyKind.album,
                        radius: 9,
                      ),
                    ),
                    Positioned(
                      left: 7,
                      top: 7,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: luma.surface.withValues(alpha: 0.88),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          '$rank',
                          style: TextStyle(
                            color: luma.textPrimary,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                item.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: luma.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                item.subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: luma.textSecondary, fontSize: 12),
              ),
              const SizedBox(height: 2),
              Text(
                sort == SpotifySort.time ? '$time · $plays' : '$plays · $time',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: luma.textMuted,
                  fontSize: 11,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A bar of [SpotifyBarChart].
class SpotifyBar {
  const SpotifyBar({
    required this.label,
    required this.value,
    required this.tooltip,
  });

  final String label;
  final int value;
  final String tooltip;
}

/// Upright bars on one axis. Labels thin out until they fit, and every bar
/// tells its own numbers on hover.
class SpotifyBarChart extends StatefulWidget {
  const SpotifyBarChart({super.key, required this.bars, this.height = 170});

  final List<SpotifyBar> bars;
  final double height;

  @override
  State<SpotifyBarChart> createState() => _SpotifyBarChartState();
}

class _SpotifyBarChartState extends State<SpotifyBarChart> {
  static const _gutter = 44.0;
  static const _labelWidth = 66.0;
  int? _hovered;

  /// The next round number up, so the axis reads 200 rather than 187.
  static int _roundUp(int value) {
    if (value <= 4) return 4;
    final unit = pow(10, (log(value) / ln10).floor()).toInt();
    for (final step in const [1, 1.2, 1.6, 2, 2.4, 3, 4, 5, 6, 8, 10]) {
      final top = (unit * step).round();
      if (top >= value) return top;
    }
    return unit * 10;
  }

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final bars = widget.bars;
    final peak = bars.fold(0, (most, bar) => max(most, bar.value));
    final top = _roundUp(peak);
    final small = TextStyle(
      color: luma.textMuted,
      fontSize: 10.5,
      height: 1.2,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = max(1.0, constraints.maxWidth - _gutter);
        final slot = width / max(1, bars.length);
        final step = max(1, (_labelWidth / slot).ceil());
        final barWidth = (slot - 2).clamp(1.0, 30.0);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 6),
            SizedBox(
              height: widget.height,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  for (final part in const [0.0, 0.5, 1.0]) ...[
                    Positioned(
                      left: _gutter,
                      right: 0,
                      bottom: widget.height * part,
                      child: Container(height: 1, color: luma.border),
                    ),
                    Positioned(
                      left: 0,
                      width: _gutter - 8,
                      bottom: widget.height * part - 6,
                      child: Text(
                        formatCompact(
                          (top * part).round(),
                        ).replaceFirst('.0k', 'k'),
                        textAlign: TextAlign.right,
                        style: small,
                      ),
                    ),
                  ],
                  Positioned.fill(
                    left: _gutter,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (index, bar) in bars.indexed)
                          Expanded(
                            child: MouseRegion(
                              onEnter: (_) => setState(() => _hovered = index),
                              onExit: (_) => setState(() {
                                if (_hovered == index) _hovered = null;
                              }),
                              child: Tooltip(
                                message: bar.tooltip,
                                waitDuration: Duration.zero,
                                preferBelow: false,
                                child: Container(
                                  alignment: Alignment.bottomCenter,
                                  color: Colors.transparent,
                                  child: Container(
                                    width: barWidth,
                                    height: bar.value == 0
                                        ? 0
                                        : max(
                                            2,
                                            widget.height * bar.value / top,
                                          ),
                                    decoration: BoxDecoration(
                                      color:
                                          _hovered == index ||
                                              (_hovered == null &&
                                                  bar.value == peak)
                                          ? luma.accent
                                          : luma.accent.withValues(alpha: 0.5),
                                      borderRadius: BorderRadius.vertical(
                                        top: Radius.circular(
                                          min(4, barWidth / 2),
                                        ),
                                      ),
                                    ),
                                  ),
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
            const SizedBox(height: 6),
            SizedBox(
              height: 15,
              child: Stack(
                children: [
                  for (
                    var index = min(step ~/ 2, bars.length - 1);
                    index < bars.length;
                    index += step
                  )
                    Positioned(
                      left:
                          _gutter +
                          (slot * (index + 0.5) - _labelWidth / 2).clamp(
                            0.0,
                            max(0.0, width - _labelWidth),
                          ),
                      width: _labelWidth,
                      child: Text(
                        bars[index].label,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        style: small,
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Sideways bars, for a handful of names too long to stand under upright
/// ones.
class SpotifyNamedBars extends StatelessWidget {
  const SpotifyNamedBars({super.key, required this.bars});

  final List<SpotifyBar> bars;

  @override
  Widget build(BuildContext context) {
    final luma = context.luma;
    final peak = bars.fold(1, (most, bar) => max(most, bar.value));
    return Column(
      children: [
        for (final bar in bars)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: [
                SizedBox(
                  width: 92,
                  child: Text(
                    bar.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: luma.textSecondary, fontSize: 12),
                  ),
                ),
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: FractionallySizedBox(
                      widthFactor: max(0.004, bar.value / peak),
                      child: Container(
                        height: 14,
                        decoration: BoxDecoration(
                          color: bar.value == peak
                              ? luma.accent
                              : luma.accent.withValues(alpha: 0.5),
                          borderRadius: const BorderRadius.horizontal(
                            right: Radius.circular(4),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 96,
                  child: Text(
                    bar.tooltip,
                    textAlign: TextAlign.right,
                    maxLines: 1,
                    style: TextStyle(
                      color: luma.textMuted,
                      fontSize: 11.5,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// The bars for a run of days, weeks or months.
List<SpotifyBar> spotifyTimelineBars(
  L t,
  List<SpotifyBucket> buckets,
  SpotifyBucketSize size,
  SpotifySort sort,
) => [
  for (final bucket in buckets)
    SpotifyBar(
      label: size == SpotifyBucketSize.month
          ? (buckets.length > 12
                ? '${monthLabel(bucket.start.month)} ${bucket.start.year}'
                : monthLabel(bucket.start.month))
          : '${bucket.start.day} ${monthLabel(bucket.start.month)}',
      value: spotifyBarValue(bucket, sort),
      tooltip:
          '${switch (size) {
            SpotifyBucketSize.month => '${monthLabel(bucket.start.month)} ${bucket.start.year}',
            SpotifyBucketSize.day => formatDate(bucket.start),
            SpotifyBucketSize.week => '${formatDate(bucket.start)} – ${formatDate(DateTime(bucket.start.year, bucket.start.month, bucket.start.day + 6))}',
          }}\n${spotifyMinutes(t, bucket.milliseconds)} · '
          '${spotifyPlays(t, bucket.plays)}',
    ),
];

int spotifyBarValue(SpotifyBucket bucket, SpotifySort sort) =>
    sort == SpotifySort.time ? bucket.milliseconds ~/ 60000 : bucket.plays;
